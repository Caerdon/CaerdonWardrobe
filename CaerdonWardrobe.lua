-- EQUIPPED_LAST=500 -- TODO: Temp fix for bag opening

local DEBUG_ENABLED = false
-- local DEBUG_ITEM = 82800
local ADDON_NAME, NS = ...
local L = NS.L

BINDING_HEADER_CAERDON = L["Caerdon Addons"]
BINDING_NAME_COPYMOUSEOVERLINK = L["Copy Mouseover Link"]
BINDING_NAME_PRINTMOUSEOVERLINKDETAILS = L["Print Mouseover Link Details"]
BINDING_NAME_CAERDONDEBUGHOVER = L["Open Debug for Hovered Item"]
BINDING_NAME_CAERDONITEMRULE = L["Choose Item Rule"]

-- Counters for the Debug Frame export and the test addon (CaerdonCounters.lua).
local Counters = CaerdonCounters
local milestones = Counters.milestones

local availableFeatures = {}
local registeredFeatures = {}
local eventFeatureHandlers = {} -- event name -> list of {instance, handler}

-- One failure must not take its neighbours with it: a feature's Init, Refresh and event
-- handlers and the draw of each item run through this. The error still goes to the game's
-- error handler, so it is reported like any other. Returns false when the call raised one.
local function Contained(func, ...)
    return xpcall(func, geterrorhandler(), ...)
end

CaerdonWardrobeMixin = {}

local buttonState = setmetatable({}, { __mode = "k" })

local function GetButtonState(originalButton, create)
    if not originalButton then
        return nil
    end

    local state = buttonState[originalButton]
    if not state and create then
        state = {}
        buttonState[originalButton] = state
    end

    return state
end

-- For the export: what was said of each button and when (GetButtonRecord). A button with no
-- icon was never asked for with its item, was asked and then cleared, or was asked and not
-- drawn, and on screen the three are one. Kept apart from the button's state, which a window
-- that pools its rows gives up with the row (ClearButtonState). Weak keys: the buttons are
-- their windows'.
local buttonRecords = setmetatable({}, { __mode = "k" })

local function NoteOnRecord(button, what, detail, by)
    if not button then
        return
    end
    local record = buttonRecords[button]
    if not record then
        record = {}
        buttonRecords[button] = record
    end
    record[what] = (record[what] or 0) + 1
    record[what .. "At"], record[what .. "Detail"], record[what .. "By"] = GetTime(), detail, by
end

-- What each button was last asked to show: the request as UpdateButton got it, kept under the
-- window that made it. A window with no Refresh() of its own is asked again from here after a
-- full refresh (AskAgain). The record is the button's until it is cleared or another window
-- asks for it; it holds no reference to the button. A window's buttons are weak keys, like
-- buttonState's: the buttons are their windows'.
local askedByFeature = {} -- [feature] = { [button] = { feature, item, locationInfo, options } }

local function ForgetRequest(button)
    local state = GetButtonState(button)
    local asked = state and state.asked
    if asked then
        state.asked = nil
        askedByFeature[asked.feature][button] = nil
    end
end

local function RememberRequest(button, item, feature, locationInfo, options)
    local state = GetButtonState(button, true)
    local asked = state.asked
    if asked and asked.feature ~= feature then
        ForgetRequest(button)
        asked = nil
    end
    if not asked then
        asked = { feature = feature }
        state.asked = asked
        local ofFeature = askedByFeature[feature]
        if not ofFeature then
            ofFeature = setmetatable({}, { __mode = "k" })
            askedByFeature[feature] = ofFeature
        end
        ofFeature[button] = asked
    end
    asked.item, asked.locationInfo, asked.options = item, locationInfo, options
end

function CaerdonWardrobeMixin:GetCaerdonButton(originalButton)
    local state = GetButtonState(originalButton)
    return state and state.caerdonButton
end

-- The buttons on screen that show one item, lit: for a list elsewhere to point at the item's
-- copies (the item rules' list, the row under the pointer). One item at a time; nil puts the
-- lights out. It goes by what each button was last asked to show, so it reaches every window
-- and bag addon the addon draws on. A light is no part of a status: nothing is asked of the
-- item and nothing is drawn again for it. Returns how many buttons are lit.
local litButtons = setmetatable({}, { __mode = "k" })

function CaerdonWardrobeMixin:LightItem(itemID)
    for caerdonButton in pairs(litButtons) do
        caerdonButton.caerdonLightPulse:Stop()
        caerdonButton.caerdonLight:Hide()
        litButtons[caerdonButton] = nil
    end
    local count = 0
    if type(itemID) ~= "number" then
        return count
    end
    for _, ofFeature in pairs(askedByFeature) do
        for button, asked in pairs(ofFeature) do
            if asked.item and asked.item:GetItemID() == itemID and button:IsVisible() then
                local caerdonButton = self:EnsureCaerdonButton(button)
                local light = caerdonButton.caerdonLight
                if not light then
                    -- The glow the game's bags give a new item, in gold, fading and coming back.
                    light = caerdonButton:CreateTexture(nil, "OVERLAY", nil, 7)
                    light:SetAllPoints(caerdonButton)
                    light:SetAtlas("bags-glow-white")
                    light:SetBlendMode("ADD")
                    light:SetVertexColor(1, 0.82, 0)
                    local pulse = light:CreateAnimationGroup()
                    pulse:SetLooping("BOUNCE")
                    local fade = pulse:CreateAnimation("Alpha")
                    fade:SetFromAlpha(1)
                    fade:SetToAlpha(0.35)
                    fade:SetDuration(0.45)
                    caerdonButton.caerdonLight, caerdonButton.caerdonLightPulse = light, pulse
                end
                light:Show()
                caerdonButton.caerdonLightPulse:Play()
                litButtons[caerdonButton] = true
                count = count + 1
            end
        end
    end
    return count
end

function CaerdonWardrobeMixin:EnsureCaerdonButton(originalButton)
    local state = GetButtonState(originalButton, true)
    if not state.caerdonButton then
        local frame = CreateFrame("Frame", nil, originalButton)
        frame:SetAllPoints(originalButton)
        frame.searchOverlay = originalButton.searchOverlay
        state.caerdonButton = frame
    end

    return state.caerdonButton
end

function CaerdonWardrobeMixin:SetButtonLocationKey(originalButton, locationKey)
    local state = GetButtonState(originalButton, locationKey ~= nil)
    if state then
        state.locationKey = locationKey
    end
end

function CaerdonWardrobeMixin:GetButtonLocationKey(originalButton)
    local state = GetButtonState(originalButton)
    return state and state.locationKey
end

function CaerdonWardrobeMixin:SetButtonItemID(originalButton, itemID)
    local state = GetButtonState(originalButton, itemID ~= nil)
    if state then
        state.itemID = itemID
    end
end

function CaerdonWardrobeMixin:GetButtonItemID(originalButton)
    local state = GetButtonState(originalButton)
    return state and state.itemID
end

function CaerdonWardrobeMixin:SetButtonStackCount(originalButton, stackCount)
    local state = GetButtonState(originalButton, stackCount ~= nil)
    if state then
        state.stackCount = stackCount
    end
end

function CaerdonWardrobeMixin:GetButtonStackCount(originalButton)
    local state = GetButtonState(originalButton)
    return state and state.stackCount
end

function CaerdonWardrobeMixin:ClearButtonState(originalButton)
    local state = GetButtonState(originalButton)
    if state then
        ForgetRequest(originalButton)
        state.locationKey = nil
        state.itemID = nil
        state.stackCount = nil
        state.refreshGeneration = nil
        state.notReadyRetries = nil
        state.retryingNotReady = nil
    end
end

function CaerdonWardrobeMixin:SetButtonRefreshGeneration(originalButton, generation)
    local state = GetButtonState(originalButton, generation ~= nil)
    if state then
        state.refreshGeneration = generation
    end
end

function CaerdonWardrobeMixin:GetButtonRefreshGeneration(originalButton)
    local state = GetButtonState(originalButton)
    return state and state.refreshGeneration
end

function CaerdonWardrobeMixin:GetRefreshGeneration()
    return self.refreshGeneration
end

function CaerdonWardrobeMixin:OnLoad()
    -- AddonCompartmentFrame:RegisterAddon({
    -- 	text = 'Caerdon Wardrobe',
    -- 	func = function ()
    -- 		print("Do your thing here")
    -- 	end,
    -- 	icon = "Interface\\Store\\category-icon-featured"
    -- })

    self.waitingToProcess = {}
    self.processQueue = {}
    self.featureProcessContinuables = {}
    self.featureProcessItems = {}
    self.refreshGeneration = 0

    self:RegisterEvent "ADDON_LOADED"
    self:RegisterEvent "PLAYER_LOGOUT"
    self:RegisterEvent "PLAYER_ENTERING_WORLD"
    self:RegisterEvent "TRANSMOG_COLLECTION_UPDATED"
    -- The per-source events are the direct "this source was just learned / lost" signal,
    -- so refresh on them too rather than depending on TRANSMOG_COLLECTION_UPDATED always
    -- accompanying them (on WoW Forever an appearance is also learned by selling the item).
    self:RegisterEvent "TRANSMOG_COLLECTION_SOURCE_ADDED"
    self:RegisterEvent "TRANSMOG_COLLECTION_SOURCE_REMOVED"
    self:RegisterEvent "TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED"
    self:RegisterEvent "EQUIPMENT_SETS_CHANGED"
    -- UPDATE_EXPANSION_LEVEL is undocumented and only used by retail-only Blizzard
    -- code; WoW Forever (Camelot) may not know it, and registering an unknown
    -- event raises an error that would abort OnLoad.
    pcall(self.RegisterEvent, self, "UPDATE_EXPANSION_LEVEL")
    self:RegisterEvent "VARIABLES_LOADED"
    self:RegisterEvent "NEW_RECIPE_LEARNED"
    self:RegisterEvent "LEARNED_SPELL_IN_SKILL_LINE"
    -- Skill lines, the player's flags and the housing events are not here: each also comes
    -- when nothing changed, so the watcher compares before it refreshes (CaerdonRefresh.lua).
    self:RegisterEvent "PLAYER_EQUIPMENT_CHANGED"
    self:RegisterEvent "EQUIPMENT_SWAP_FINISHED"
    self:RegisterEvent "NEW_MOUNT_ADDED"
    self:RegisterEvent "NEW_TOY_ADDED"
    self:RegisterEvent "NEW_PET_ADDED"
    self:RegisterEvent "PLAYER_REGEN_ENABLED"
    -- Talent points decide which Pawn scale counts as the toon's own on clients without
    -- specializations; with them it is the spec, and the loot spec decides which gear is the
    -- toon's (see OnTalentsChanged, which compares before it refreshes). pcall: not every client
    -- knows every event.
    for _, talentEvent in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED",
        "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
        "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "PLAYER_LOOT_SPEC_UPDATED" }) do
        if pcall(self.RegisterEvent, self, talentEvent) then
            self[talentEvent] = self.OnTalentsChanged
        end
    end

    hooksecurefunc("EquipPendingItem", function(...) self:OnEquipPendingItem(...) end)
end

-- The binding text is one of these labels or an equipment set's name; anything else is a set.
-- Every label has to be listed: one that is missing is drawn with the gear set's layout, colour
-- and switches instead of the binding text's.
local BINDING_LABELS = {
    [L["BoA"]] = true,
    [L["BoE"]] = true,
    [L["WuE"]] = true,
}
local function IsGearSetStatus(status, item)
    return status and status ~= "" and not BINDING_LABELS[status]
end

local ICON_PROMINENT_SIZE = 20
local ICON_SIZE_DIFFERENTIAL = 0.8
-- A piece that would have an unknown look after a change, by where it is taken for it: the
-- Catalyst's own mark, and the one the client shows over an item upgrade vendor. Each with a
-- plain texture for a client that has no such atlas.
local TRANSFORM_ICONS = {
    catalyst = { atlas = "CreationCatalyst-32x32", texture = "Interface\\Buttons\\UI-RefreshButton" },
    upgrade = { atlas = "Crosshair_Reforge_32", texture = "Interface\\Icons\\Trade_BlackSmithing" },
}
-- theme: the player's icon theme where it is not Classic, which has a picture of its own for
-- each (small: the one for a mark on another icon's corner).
local function SetTransformIcon(texture, route, theme, small)
    if theme then
        local art = NS.IconThemes:GetTransformArt(route)
        texture:SetTexture(small and theme.small[art] or theme.big[art])
        return
    end
    local icon = TRANSFORM_ICONS[route] or TRANSFORM_ICONS.catalyst
    if texture.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(icon.atlas) then
        texture:SetAtlas(icon.atlas, false)
    else
        texture:SetTexture(icon.texture)
    end
end
-- The small upgrade arrow on another icon (an upgrade that also has a look to learn): its ring
-- as a share of that icon's size, the arrow as a share of the ring, and how far the ring's
-- center sits inside the icon's corner, as a share of the ring.
local UPGRADE_BADGE_SCALE = 0.65
local UPGRADE_BADGE_ARROW = 0.7
local UPGRADE_BADGE_OVERLAP = 0.4
-- The circle a ring icon is clipped to where its shadow would show (options.roundStatusIcon), as
-- a share of the icon's size. The ring measures 0.88 of it. Nothing of the shadow may be left:
-- it is a drop shadow, heavier below, and a rim of it swings around as the icon turns.
local RING_ICON_CLIP = 0.9
-- The gold ring that lies over a mark (GOLD_RING_ATLAS, below): the ring's share of its own
-- texture, gold edge to gold edge, 56 of 74 px. The rest is its shadow.
local GOLD_RING_ART = 0.76
-- What is under the mark in that ring (RING_DISC, below): the disc's texture as a share of
-- the ring, and how far its circle is from the middle of its texture, as shares of the
-- texture (0.7 px to the right and 0.7 above, of 46).
local RING_DISC_SHARE = 0.95
local RING_DISC_SHIFT = { -0.015, -0.015 }
-- The slot the default sizes were made for: a Blizzard bag slot.
local REFERENCE_SLOT_SIZE = 37
-- Below the first the icon stops being readable (the 20 px rows of the auction and profession
-- lists), above the second it only gets in the way (the 54 px auction sell slot). Both are the
-- sizes that had been picked by eye for those windows.
local SLOT_STATUS_MIN_SIZE = 13
local SLOT_STATUS_MAX_SIZE = 24

-- The statusProminentSize that gives a square frame of this size the look of a default Blizzard
-- bag slot (a 20 px icon on 37 px), kept between the smallest readable and the largest useful
-- size. nil when the frame has no size yet, which leaves the default in place. For windows whose
-- slots are not 37 px; pass the size of the frame the overlay sits on.
--
-- noMaximum is for bag slots whose size the player sets in the bag addon: someone who asks for
-- big slots gets an icon to match, however big.
function CaerdonWardrobeMixin:GetSlotStatusSize(width, height, noMaximum)
    local side = math.min(width or 0, height or 0)
    if side < 1 then
        return nil
    end
    local size = ICON_PROMINENT_SIZE * side / REFERENCE_SLOT_SIZE
    if not noMaximum then
        size = math.min(SLOT_STATUS_MAX_SIZE, size)
    end
    return math.max(SLOT_STATUS_MIN_SIZE, size)
end

-- The options.slotScale of a square frame of this size: how much smaller than a default bag slot
-- it is. GetSlotStatusSize makes the status icon smaller with the slot; this does the same for
-- the two texts (the binding text, the level gain), their space from the slot's edge and the
-- player's nudges, so that a small slot is a bag slot in miniature and the player's layout holds
-- on it as it does in the bags. Without it the texts are a bag slot's size on any slot: on a
-- 28 px icon "BoE" at its full width lay across the status icon (seen in the Forever client,
-- 1.60.1.71139, Daylight UI's profession window). Never larger than a bag slot's, and no
-- smaller than text can still be read at. nil when the frame has no size yet.
local SLOT_SCALE_MIN = 0.75

function CaerdonWardrobeMixin:GetSlotScale(width, height)
    local side = math.min(width or 0, height or 0)
    if side < 1 then
        return nil
    end
    return math.max(SLOT_SCALE_MIN, math.min(1, side / REFERENCE_SLOT_SIZE))
end

-- Clip-aware placement, for callers that pass options.keepInsideWhenClipped.
--
-- The default placement hangs the status icon over the slot's corner. In a scrolling grid with
-- no padding (the classic BetterBags bags) the first column's icons get that part cut off by the
-- scroll frame. Whether that happens cannot be known while the button is drawn: frames often have
-- no layout yet, and the answer has to be the same for every slot of the grid. So the button is
-- drawn as usual, a pass shortly after measures how much room its grid leaves to the left and
-- right, and when that is less than the overhang every icon in that grid is placed inside its
-- slot instead. Inside, the icon would cover more of the item than it does hanging over the
-- corner, so it is also drawn smaller (CLIP_INSIDE_SCALE).
--
-- Only horizontal room is used: in a list that scrolls vertically it does not change with the
-- scroll position, while a row passing the top edge has no room above it in any list.
local CLIP_PASS_DELAY = 0.1
local CLIP_MAX_PARENT_DEPTH = 40
local CLIP_INSIDE_MARGIN = 0.5
-- Size of an icon that had to move inside, as a fraction of its usual size. Covering exactly what
-- the overhanging icon covers would be 0.7 with the default inset (14 px for a 20 px icon), which
-- read as too small in game; 0.8 gives the 16 px that the BetterBags integration used for years.
local CLIP_INSIDE_SCALE = 0.8
-- [clipping frame] = { left = least room seen, right = least room seen, buttons = weak set of overlay frames }
local clipRoom = setmetatable({}, { __mode = "k" })
local clipPending = {}
local clipPassScheduled = false

-- The closest frame, starting with the button itself, that cuts off what is drawn outside it.
local function FindClippingParent(frame)
    local depth = 0
    while frame and depth < CLIP_MAX_PARENT_DEPTH do
        if (frame.DoesClipChildren and frame:DoesClipChildren()) or
            (frame.GetObjectType and frame:GetObjectType() == "ScrollFrame") then
            return frame
        end
        frame = frame.GetParent and frame:GetParent()
        depth = depth + 1
    end
    return nil
end

local function GetScreenEdges(region)
    local left, bottom, width, height = region:GetScaledRect()
    if not (left and bottom and width and height) or width <= 0 or height <= 0 then
        return nil
    end
    return left, left + width
end

-- Measures the room around one drawn button and files it under its clipping frame. Marks the
-- frame in "changed" when its least room went down.
local function MeasureClipRoom(caerdonButton, button, changed)
    caerdonButton.caerdonClipMeasured = true
    local clipper = FindClippingParent(button)
    caerdonButton.caerdonClipper = clipper
    if not clipper then
        return
    end

    local scale = caerdonButton:GetEffectiveScale()
    local overlayLeft, overlayRight = GetScreenEdges(caerdonButton)
    local clipLeft, clipRight = GetScreenEdges(clipper)
    if not (overlayLeft and clipLeft and scale and scale > 0) then
        caerdonButton.caerdonClipMeasured = nil -- no layout yet: measure on a later draw
        return
    end

    local info = clipRoom[clipper]
    if not info then
        info = { buttons = setmetatable({}, { __mode = "k" }) }
        clipRoom[clipper] = info
    end
    info.buttons[caerdonButton] = true

    local left = (overlayLeft - clipLeft) / scale
    local right = (clipRight - overlayRight) / scale
    if left < -0.5 or right < -0.5 then
        -- Partly outside the grid: caught mid-move or mid-resize, and cut off itself. The least
        -- room is remembered for the session, so a position like this must not set it.
        caerdonButton.caerdonClipMeasured = nil
        return
    end
    -- The least room stands for the session, so what it was seen on is kept for the export
    -- (GetClipNote): when, how wide the slot and the list were then, and at what scale.
    if info.left == nil or left < info.left - 0.25 then
        info.left = left
        info.leftSeen = { at = GetTime(), slot = (overlayRight - overlayLeft) / scale,
            list = (clipRight - clipLeft) / scale, scale = scale }
        changed[clipper] = true
    end
    if info.right == nil or right < info.right - 0.25 then
        info.right = right
        info.rightSeen = { at = GetTime(), slot = (overlayRight - overlayLeft) / scale,
            list = (clipRight - clipLeft) / scale, scale = scale }
        changed[clipper] = true
    end
end

local function RepositionForClip(caerdonButton)
    local args = caerdonButton.caerdonPositionArgs
    if args and args.icon then
        CaerdonWardrobe:SetStatusIconPosition(args.icon, args.button, args.item, args.feature, args.locationInfo,
            args.options, args.mogStatus, args.bindingStatus)
    end
end

local function RunClipPass()
    clipPassScheduled = false
    local batch = clipPending
    clipPending = {}

    local changed, reposition = {}, {}
    for caerdonButton in pairs(batch) do
        local args = caerdonButton.caerdonPositionArgs
        local button = args and args.button
        -- A hidden button can sit anywhere (pooled frames); it is measured when it is drawn visible.
        if button and button.IsVisible and button:IsVisible() then
            local ok, err = pcall(MeasureClipRoom, caerdonButton, button, changed)
            if not ok then
                caerdonButton.caerdonClipMeasured = nil
                geterrorhandler()(err)
            elseif caerdonButton.caerdonClipper then
                reposition[caerdonButton] = true
            end
        end
    end

    -- Less room than before changes the answer for every icon already placed in that grid.
    for clipper in pairs(changed) do
        for caerdonButton in pairs(clipRoom[clipper].buttons) do
            if caerdonButton.caerdonClipper == clipper then
                reposition[caerdonButton] = true
            end
        end
    end
    for caerdonButton in pairs(reposition) do
        local ok, err = pcall(RepositionForClip, caerdonButton)
        if not ok then
            geterrorhandler()(err)
        end
    end
end

-- Keeps what is needed to place this icon again, and has the button measured unless it already
-- was under this clipping frame. The frame is looked up on every draw: buttons are pooled, and a
-- bag addon can move a whole grid's worth of them under another frame without touching the
-- button's own parent.
local function QueueClipPass(caerdonButton, clipper, icon, button, item, feature, locationInfo, options, mogStatus,
                             bindingStatus)
    local args = caerdonButton.caerdonPositionArgs
    if not args then
        args = {}
        caerdonButton.caerdonPositionArgs = args
    end
    args.icon, args.button, args.item, args.feature = icon, button, item, feature
    args.locationInfo, args.options, args.mogStatus, args.bindingStatus = locationInfo, options, mogStatus, bindingStatus

    if caerdonButton.caerdonClipMeasured and caerdonButton.caerdonClipper == clipper then
        return
    end

    clipPending[caerdonButton] = true
    if not clipPassScheduled then
        clipPassScheduled = true
        C_Timer.After(CLIP_PASS_DELAY, RunClipPass)
    end
end

-- nil while this icon can hang over its corner (the grid leaves room, has not been measured, or
-- the icon does not overhang). Otherwise the icon goes inside the slot, and this is the fraction
-- of its size to draw it at.
--
-- Half a pixel cut off is let pass. A window whose lists leave nearly the room the icon needs
-- can let more pass (options.clipCutAllowed, a share of the icon's size): inside, the icon is a
-- fifth smaller and lies on the item, which is the worse look where the list would only shave
-- its edge. Daylight UI's pages leave 4.5 to 5 where a full-size icon on one of their tiles
-- overhangs 5.5 (by its code and one measured line; not seen to decide a draw).
local function GetClipInsideScale(clipper, statusPosition, extent, xOffset, cutAllowed)
    local info = clipper and clipRoom[clipper]
    if not info then
        return nil
    end

    local room
    if string.find(statusPosition, "LEFT") then
        room = info.left
    elseif string.find(statusPosition, "RIGHT") then
        room = info.right
    end
    if not room then
        return nil
    end

    local overhang = extent / 2 - xOffset
    local tolerance = math.max(0.5, extent * (tonumber(cutAllowed) or 0))
    if overhang > 0.5 and room < overhang - tolerance then
        return CLIP_INSIDE_SCALE
    end
    return nil
end

-- The player's own layout (Display settings): where the status icon and the texts sit on a slot,
-- how big they are, and a nudge. It applies on top of each window's own values, and not at all
-- where a window fits them by hand into a row: options.fixedLayout, or an overridden position.
local function PercentToScale(value)
    local percent = tonumber(value)
    if not percent or percent <= 0 then
        return 1
    end
    return percent / 100
end

-- Returns the anchor, the size factor, the nudge to the right and upwards (in pixels on a slot
-- with a 20 px icon), and whether the window fits the icon by hand.
local function GetIconLayout(options)
    local config = CaerdonWardrobeConfig.Icon
    if options.fixedLayout or options.overrideStatusPosition then
        return options.overrideStatusPosition or config.Position or "TOPLEFT", 1, 0, 0, true
    end
    return config.Position or "TOPLEFT", PercentToScale(config.Scale), tonumber(config.OffsetX) or 0,
        tonumber(config.OffsetY) or 0, false
end

-- The same for the text on a slot. A slot shows either the binding text or a gear set's name,
-- never both, and each has its own layout (Binding and Binding.GearSet).
local function GetTextLayout(options, isGearSet)
    local config = CaerdonWardrobeConfig.Binding
    if options.fixedLayout or options.overrideBindingPosition then
        return options.overrideBindingPosition or config.Position or "BOTTOM", 1, 0, 0, true
    end
    local layout = config
    if isGearSet and type(config.GearSet) == "table" then
        layout = config.GearSet
    end
    return layout.Position or config.Position or "BOTTOM", PercentToScale(layout.Scale),
        tonumber(layout.OffsetX) or 0, tonumber(layout.OffsetY) or 0, false
end

-- The status icon's size before a minor icon is reduced: the window's own, times the player's.
function CaerdonWardrobeMixin:GetStatusBaseSize(options)
    local _, scale = GetIconLayout(options)
    return (options.statusProminentSize or ICON_PROMINENT_SIZE) * scale
end

function CaerdonWardrobeMixin:SetStatusIconPosition(icon, button, item, feature, locationInfo, options, mogStatus,
                                                    bindingStatus)
    if not item then return end

    local caerdonButton = self:GetCaerdonButton(button)
    if not caerdonButton then
        return
    end

    local statusScale = options.statusScale or 1
    local statusPosition, _, nudgeX, nudgeY, handFitted = GetIconLayout(options)
    local onSide = string.find(statusPosition, "LEFT") or string.find(statusPosition, "RIGHT")
    local onTopOrBottom = string.find(statusPosition, "TOP") or string.find(statusPosition, "BOTTOM")

    -- Clip-aware callers: decide from the icon's full size whether it has to go inside the slot,
    -- and size it for that before anything below reads its size. The full size is kept on the
    -- icon so placing it again (the pass after drawing) never shrinks it twice.
    local clipInsideScale
    if options.keepInsideWhenClipped and not options.fixedStatusPosition then
        local clipBackground = icon.mogStatusBackground
        local baseSize = icon.caerdonBaseSize or icon:GetSize()
        local baseBackgroundSize = icon.caerdonBaseBackgroundSize or (clipBackground and clipBackground:GetSize()) or baseSize
        icon.caerdonBaseSize, icon.caerdonBaseBackgroundSize = baseSize, baseBackgroundSize

        local clipper = FindClippingParent(button)
        local baseXOffset = options.statusOffsetX or (4 * baseSize / ICON_PROMINENT_SIZE)
        clipInsideScale = GetClipInsideScale(clipper, statusPosition, math.max(baseSize, baseBackgroundSize), baseXOffset,
            options.clipCutAllowed)

        local sizeScale = clipInsideScale or 1
        icon:SetSize(baseSize * sizeScale, baseSize * sizeScale)
        if clipBackground then
            clipBackground:SetSize(baseBackgroundSize * sizeScale, baseBackgroundSize * sizeScale)
        end

        QueueClipPass(caerdonButton, clipper, icon, button, item, feature, locationInfo, options, mogStatus, bindingStatus)
    end

    -- Scaling values if the icon is different than prominent-sized
    local iconWidth, iconHeight = icon:GetSize()

    -- Only while the icon is cut by it: a button keeps its mask once it had one, and every
    -- button that ever showed a mark in the gold ring has had one.
    if icon.caerdonRingMask and icon.caerdonRingMaskOn then
        local share = icon.caerdonMaskShare or RING_ICON_CLIP
        icon.caerdonRingMask:SetSize(iconWidth * share, iconHeight * share)
    end
    local xAdjust = iconWidth / ICON_PROMINENT_SIZE
    local yAdjust = iconHeight / ICON_PROMINENT_SIZE

    -- The inset from the anchor's edge: none along an axis the anchor is centered on. A window's
    -- own inset is made for a corner, so it follows the same rule, except where the window also
    -- chose the anchor itself and its numbers mean exactly what they say.
    local xOffset = onSide and 4 * xAdjust or 0
    if options.statusOffsetX ~= nil and (onSide or handFitted) then
        xOffset = options.statusOffsetX
    end

    local yOffset = onTopOrBottom and 4 * yAdjust or 0
    if options.statusOffsetY ~= nil and (onTopOrBottom or handFitted) then
        yOffset = options.statusOffsetY
    end

    if clipInsideScale then
        -- Fully inside: the (now smaller) icon and its background end just short of the slot's edges.
        local insideWidth, insideHeight = iconWidth, iconHeight
        local clipBackground = icon.mogStatusBackground
        if clipBackground then
            local backgroundWidth, backgroundHeight = clipBackground:GetSize()
            insideWidth = math.max(insideWidth, backgroundWidth or 0)
            insideHeight = math.max(insideHeight, backgroundHeight or 0)
        end
        xOffset = insideWidth / 2 + CLIP_INSIDE_MARGIN
        if string.find(statusPosition, "TOP") or string.find(statusPosition, "BOTTOM") then
            yOffset = insideHeight / 2 + CLIP_INSIDE_MARGIN
        end
    end

    if string.find(statusPosition, "TOP") then
        yOffset = yOffset * -1
    end

    if string.find(statusPosition, "RIGHT") then
        xOffset = xOffset * -1
    end

    -- The player's nudge: in the directions of the screen, and in step with the icon's size so
    -- it is the same share of a small slot as of a large one.
    xOffset = xOffset + nudgeX * xAdjust
    yOffset = yOffset + nudgeY * yAdjust

    local xBackgroundOffset = icon.caerdonBackgroundNudge or 0
    if options.statusBackgroundOffsetX ~= nil then
        xBackgroundOffset = options.statusBackgroundOffsetX
    end

    local yBackgroundOffset = icon.caerdonBackgroundNudge or 0
    if options.statusBackgroundOffsetY ~= nil then
        yBackgroundOffset = options.statusBackgroundOffsetY
    end

    local background = icon.mogStatusBackground
    -- A ring whose circle is not in the middle of its cut: moved by shares of its size as it
    -- is now, in every window, a host addon's fixed place included.
    local shift = background and icon.caerdonBackgroundShift
    local xShift, yShift = 0, 0
    if shift then
        local ringSize = background:GetWidth() or 0
        xShift, yShift = shift[1] * ringSize, shift[2] * ringSize
        xBackgroundOffset, yBackgroundOffset = xBackgroundOffset + xShift, yBackgroundOffset + yShift
    end
    if background then
        local parent = icon:GetParent()
        if parent and background:GetParent() ~= parent then
            background:SetParent(parent)
        end

    end
    if not options.fixedStatusPosition then
        if background then
            background:ClearAllPoints()
            background:SetPoint("CENTER", caerdonButton, statusPosition, xOffset + xBackgroundOffset,
                yOffset + yBackgroundOffset)
        end

        icon:ClearAllPoints()
        icon:SetPoint("CENTER", caerdonButton, statusPosition, xOffset, yOffset)
    elseif background then
        background:ClearAllPoints()
        if shift then
            background:SetPoint("CENTER", icon, "CENTER", xShift, yShift)
        else
            background:SetPoint("CENTER", icon)
        end
    end

    -- The gold ring over the mark is as large as the disc under the mark says the ring is,
    -- which the placement above may have made smaller. It is anchored to the disc, around the
    -- disc's circle and not its texture's middle.
    local ringOver = background and background.caerdonRingOverOn and background.caerdonRingOver
    if ringOver then
        local discSize = background:GetWidth() or 0
        local ringSize = discSize / RING_DISC_SHARE / GOLD_RING_ART
        ringOver:SetSize(ringSize, ringSize)
        ringOver:ClearAllPoints()
        if ringOver.caerdonArt then
            -- A theme's disc has its circle in the middle of its file.
            ringOver:SetPoint("CENTER", background, "CENTER", 0, 0)
        else
            ringOver:SetPoint("CENTER", background, "CENTER", -RING_DISC_SHIFT[1] * discSize, -RING_DISC_SHIFT[2] * discSize)
        end
        local parent = background:GetParent()
        if parent and ringOver:GetParent() ~= parent then
            ringOver:SetParent(parent)
        end
    end

    -- The upgrade badge sits on the icon's corner that points into the slot, overlapping it a
    -- little, and is sized from the icon as it is now (smaller where the icon was moved inside).
    -- The corner comes from where the icon is really anchored, which in a host addon's bags is
    -- the host's choice, not the player's setting.
    local badge, ring = icon.upgradeBadge, icon.upgradeBadgeRing
    if badge and ring and icon.caerdonBadgeActive then
        local parent = icon:GetParent()
        if parent and badge:GetParent() ~= parent then
            ring:SetParent(parent)
            badge:SetParent(parent)
        end
        local _, _, anchoredTo = icon:GetPoint(1)
        anchoredTo = anchoredTo or statusPosition
        local size = (icon:GetWidth() or 0) * UPGRADE_BADGE_SCALE
        local towardsRight = not string.find(anchoredTo, "RIGHT")
        local towardsBottom = not string.find(anchoredTo, "BOTTOM")
        local overlap = size * UPGRADE_BADGE_OVERLAP
        ring:SetSize(size, size)
        -- An arrow sits inside its ring; a mark without a ring has the ring's size.
        local inner = icon.caerdonBadgePlain and 1 or UPGRADE_BADGE_ARROW
        badge:SetSize(size * inner, size * inner)
        ring:ClearAllPoints()
        ring:SetPoint("CENTER", icon, (towardsBottom and "BOTTOM" or "TOP") .. (towardsRight and "RIGHT" or "LEFT"),
            towardsRight and -overlap or overlap, towardsBottom and overlap or -overlap)
        badge:ClearAllPoints()
        badge:SetPoint("CENTER", ring, "CENTER", 0, 0)
    end
end

function CaerdonWardrobeMixin:AddRotation(group, order, degrees, duration, smoothing, startDelay, endDelay)
    local anim = group:CreateAnimation("Rotation")
    group["anim" .. order] = anim
    anim:SetDegrees(degrees)
    anim:SetDuration(duration)
    anim:SetOrder(order)
    anim:SetSmoothing(smoothing)

    if startDelay then
        anim:SetStartDelay(startDelay)
    end

    if endDelay then
        anim:SetEndDelay(endDelay)
    end
end

-- For the export: who gave a status icon its alpha. An icon that is drawn and cannot be seen
-- has an alpha this addon did not give it, and the region alone does not say whose it is: a
-- host addon that shows and hides the icon can fade it too. Every alpha this addon sets goes
-- through SetOwnAlpha; any other call of the icon's SetAlpha is counted, with the line that
-- made it for the first few (a line costs a stack read). An alpha that differs from both was
-- set by no call at all: an animation's.
--
-- The icon's last changes are kept beside that, two dozen of them (LogIcon): each alpha with its
-- cause, and each time the region came on screen or went off it. An icon that was invisible
-- for two seconds and is drawn again by the time the export is taken still has what made it
-- so. Nothing here reads the icon or the stack at a draw: what it costs is a few fields.
local ownAlphaCall = false
local ALPHA_LINES_KEPT = 20
local ICON_LOG_SIZE = 24

local function LogIcon(icon, what, value, by)
    local log = icon.caerdonLog
    if not log then
        log = { at = 0 }
        icon.caerdonLog = log
    end
    local at = log.at % ICON_LOG_SIZE + 1
    log.at = at
    local entry = log[at]
    if not entry then
        entry = {}
        log[at] = entry
    end
    entry.what, entry.value, entry.by, entry.time = what, value, by, GetTime()
end

local function SetOwnAlpha(icon, alpha, why)
    ownAlphaCall = true
    icon:SetAlpha(alpha)
    ownAlphaCall = false
    LogIcon(icon, why, alpha)
end

local function NoteIconAlpha(icon, alpha)
    icon.caerdonAlphaSet = alpha
    if ownAlphaCall then
        icon.caerdonAlphaOwn, icon.caerdonAlphaOwnAt = alpha, GetTime()
        return
    end
    local count = (icon.caerdonAlphaOther or 0) + 1
    icon.caerdonAlphaOther, icon.caerdonAlphaOtherValue, icon.caerdonAlphaOtherAt = count, alpha, GetTime()
    if count <= ALPHA_LINES_KEPT then
        local line = debugstack(3, 1, 0) or ""
        icon.caerdonAlphaOtherBy = line:gsub("%s+$", "")
    end
    LogIcon(icon, "alpha by another's call", alpha, icon.caerdonAlphaOtherBy)
end

-- An alpha the client changes without a call.
--
-- A window can fade in with an animation on its own frame (Daylight UI's windows do: an Alpha
-- animation of 0.2 s on the window, played when it is shown). A part of a button that is given
-- its alpha while such an animation runs has, once it is over, the alpha it had before: the
-- client puts it back, and no SetAlpha is called for it. Seen in the Forever client
-- (1.60.1.71139) in Daylight UI's bank: a slot's icon is made at alpha 0 in the frame the
-- bank opens, drawn at 1 a fifth of a second later, and read 0 again from then on with no
-- call between, by this addon or another. It stayed unseen until the slot was next drawn,
-- which was whenever something made Daylight UI go over its slots. What exactly the client's
-- rule is has not been worked out, and this does not rest on it.
--
-- Each part remembers the last alpha a call gave it, whoever called (NoteAlphaSet). For a
-- second after a draw the button's parts are looked at every frame, and one whose alpha is
-- not what the last call gave it is given that again.
local ALPHA_WATCH_SECONDS = 1
local alphaWatched = {} -- [overlay] = the time its watch ends
local alphaWatcher

local function NoteAlphaSet(region, alpha)
    region.caerdonAlphaSet = alpha
end

local function PutAlphaBack(caerdonButton, region, isIcon)
    local want = region and region.caerdonAlphaSet
    if not want then
        return
    end
    local has = region:GetAlpha()
    if has and math.abs(has - want) > 0.005 then
        caerdonButton.caerdonAlphaPutBack = (caerdonButton.caerdonAlphaPutBack or 0) + 1
        if isIcon then
            SetOwnAlpha(region, want, format("alpha: put back, the client had made it %.2f without a call:", has))
        else
            region:SetAlpha(want)
        end
    end
end

local function WatchPartsOf(caerdonButton)
    local icon = caerdonButton.mogStatus
    if icon then
        PutAlphaBack(caerdonButton, icon, true)
        PutAlphaBack(caerdonButton, icon.mogStatusBackground)
        PutAlphaBack(caerdonButton, icon.mogStatusBackground and icon.mogStatusBackground.caerdonRingOver)
        PutAlphaBack(caerdonButton, icon.upgradeBadge)
        PutAlphaBack(caerdonButton, icon.upgradeBadgeRing)
    end
    PutAlphaBack(caerdonButton, caerdonButton.bindsOnText)
    PutAlphaBack(caerdonButton, caerdonButton.upgradeDeltaText)
end

local function RunAlphaWatch()
    local now = GetTime()
    for caerdonButton, untilTime in pairs(alphaWatched) do
        -- One that fails is let go of, and the rest are looked at.
        local ok, problem = pcall(WatchPartsOf, caerdonButton)
        if not ok or now >= untilTime then
            alphaWatched[caerdonButton] = nil
        end
        if not ok then
            geterrorhandler()(problem)
        end
    end
    if next(alphaWatched) == nil then
        alphaWatcher:SetScript("OnUpdate", nil)
    end
end

-- A button was drawn: its parts are watched for a while (see above).
function CaerdonWardrobeMixin:WatchDrawnAlphas(button)
    local caerdonButton = self:GetCaerdonButton(button)
    if not caerdonButton then
        return
    end
    alphaWatched[caerdonButton] = GetTime() + ALPHA_WATCH_SECONDS
    if not alphaWatcher then
        alphaWatcher = CreateFrame("Frame")
    end
    if not alphaWatcher:GetScript("OnUpdate") then
        alphaWatcher:SetScript("OnUpdate", RunAlphaWatch)
    end
end

function CaerdonWardrobeMixin:SetItemButtonMogStatusFilter(originalButton, isFiltered)
    local caerdonButton = self:GetCaerdonButton(originalButton)
    if caerdonButton then
        local mogStatus = caerdonButton.mogStatus
        if mogStatus then
            local mogStatusBackground = mogStatus.mogStatusBackground
            -- A hidden icon has nothing to show, except where a host addon shows it later: there
            -- it is always hidden while it is drawn (Baganator shows it once it has heard that
            -- there is something to show), and it must keep the alpha it was drawn with. Clearing
            -- it here left the upgrade arrow invisible on a visible ring.
            if not mogStatus:IsShown() and not caerdonButton.caerdonHostPlacesParts then
                if mogStatusBackground then
                    mogStatusBackground:SetAlpha(0)
                end
                SetOwnAlpha(mogStatus, 0, "alpha: the icon was not shown when its draw ended")
                mogStatus:SetDesaturated(false)
                return
            end

            local assignedAlpha = mogStatus.assignedAlpha or 1.0

            if isFiltered then
                mogStatusBackground:SetAlpha(0.3)
                SetOwnAlpha(mogStatus, 0.3, "alpha: dimmed, its item is filtered out")
            else
                mogStatusBackground:SetAlpha(assignedAlpha)
                SetOwnAlpha(mogStatus, assignedAlpha, "alpha: as it was drawn (no filter)")
            end
            if mogStatus.upgradeBadge then
                mogStatus.upgradeBadge:SetAlpha(isFiltered and 0.3 or assignedAlpha)
                mogStatus.upgradeBadgeRing:SetAlpha(isFiltered and 0.3 or assignedAlpha)
            end
        end

        local bindsOnText = caerdonButton.bindsOnText
        if bindsOnText then
            if isFiltered then
                bindsOnText:SetAlpha(0.3)
            else
                bindsOnText:SetAlpha(1.0)
            end
        end

        local upgradeDeltaText = caerdonButton.upgradeDeltaText
        if upgradeDeltaText then
            if isFiltered then
                upgradeDeltaText:SetAlpha(0.3)
            else
                upgradeDeltaText:SetAlpha(1.0)
            end
        end
    end
end

-- A slot that a bag search has dimmed gets its icon dimmed with it. The bag's own code can put
-- the search overlay on after the draw, in the same frame, so the overlay is looked at a frame
-- later: by one timer for every button drawn in that frame, where each draw used to start a
-- timer of its own. Only buttons that have a search overlay are noted.
local searchDimPending = {}
local searchDimScheduled = false

local function RunSearchDimPass()
    searchDimScheduled = false
    for caerdonButton in pairs(searchDimPending) do
        local mogStatus = caerdonButton.mogStatus
        if mogStatus and caerdonButton.searchOverlay:IsShown() then
            mogStatus.mogStatusBackground:SetAlpha(0.3)
            SetOwnAlpha(mogStatus, 0.3, "alpha: dimmed, a search has dimmed its slot")
            if mogStatus.upgradeBadge then
                mogStatus.upgradeBadge:SetAlpha(0.3)
                mogStatus.upgradeBadgeRing:SetAlpha(0.3)
            end
        end
    end
    wipe(searchDimPending)
end

local function QueueSearchDim(caerdonButton)
    searchDimPending[caerdonButton] = true
    if not searchDimScheduled then
        searchDimScheduled = true
        C_Timer.After(0, RunSearchDimPass)
    end
end

-- options.hostPlacesParts: the addon whose buttons these are anchors the status icon, the binding
-- text and the level gain itself and decides which of them is visible (Baganator's corner
-- widgets). The drawing code then only fills them and sets their size: it never anchors, shows
-- or hides them. Noted on the overlay because a button is also cleared without options.
local function SetPartShown(caerdonButton, region, shown)
    if region and not (caerdonButton and caerdonButton.caerdonHostPlacesParts) then
        region:SetShown(shown)
    end
end

-- The gold ring that lies over a mark, as the store's lies over a category's icon. It goes
-- where the icon's background goes: it is anchored to it (SetStatusIconPosition sizes it),
-- and what the background is told of its alpha and of being shown, the ring is told too,
-- whoever tells the background: a draw, a filter, a search, the icon going off screen, a host
-- addon that shows the parts itself. A button has one from its first mark in the ring on.
local GOLD_RING_ATLAS = "category-icon-ring"
local GOLD_RING_FILE = "Interface\\Store\\Shop"
local GOLD_RING_FILE_COORDS = { 0.291015625, 0.435546875, 0.48046875, 0.76953125 }

local function RingOverFollowsShown(background)
    if background.caerdonRingOverOn then
        background.caerdonRingOver:SetShown(background:IsShown())
    end
end

local function RingOverFollowsAlpha(background, alpha)
    if background.caerdonRingOverOn then
        background.caerdonRingOver:SetAlpha(alpha)
    end
end

local function SetGoldRingArt(ringOver)
    if ringOver.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(GOLD_RING_ATLAS) then
        ringOver:SetAtlas(GOLD_RING_ATLAS, false)
    else
        ringOver:SetTexCoord(unpack(GOLD_RING_FILE_COORDS))
        ringOver:SetTexture(GOLD_RING_FILE)
    end
end

-- themeRing: the ring of the player's icon theme where it is not Classic. A theme's ring is
-- as much of its file as the store's is of its own, so it is sized the same way; it is in the
-- middle of its disc (caerdonArt on the ring says which it has).
local function SetRingOver(caerdonButton, background, on, themeRing)
    local ringOver = background.caerdonRingOver
    if not ringOver then
        if not on then
            return
        end
        -- Over the icon (sublevel 2), as the store's ring is over its icon: the ring's inner
        -- shadow falls on what stands in it.
        ringOver = caerdonButton:CreateTexture(nil, "ARTWORK", nil, 3)
        SetGoldRingArt(ringOver)
        ringOver:SetPoint("CENTER", background, "CENTER", 0, 0)
        hooksecurefunc(ringOver, "SetAlpha", NoteAlphaSet)
        ringOver:Hide()
        background.caerdonRingOver = ringOver
        hooksecurefunc(background, "Show", RingOverFollowsShown)
        hooksecurefunc(background, "Hide", RingOverFollowsShown)
        hooksecurefunc(background, "SetShown", RingOverFollowsShown)
        hooksecurefunc(background, "SetAlpha", RingOverFollowsAlpha)
    end
    if on and ringOver.caerdonArt ~= themeRing then
        if themeRing then
            ringOver:SetTexCoord(0, 1, 0, 1)
            ringOver:SetTexture(themeRing)
        else
            SetGoldRingArt(ringOver)
        end
        ringOver.caerdonArt = themeRing
    end
    if on ~= (background.caerdonRingOverOn or false) then
        background.caerdonRingOverOn = on
        if on then
            ringOver:SetAlpha(background:GetAlpha() or 0)
            ringOver:SetShown(background:IsShown())
        else
            ringOver:Hide()
        end
    end
end

-- The helpers of SetItemButtonStatus. They are plain functions that are handed what they
-- need: as functions made inside it they were four new closures for every draw.

-- The store's category icons: a ring in the middle half of a 64 px texture. The crop is the
-- ring's square, which also cuts the shadow around it off square (see roundStatusIcon).
-- Returns true, for the caller's "this is a ring icon".
local function SetRingIcon(mogStatus, texture)
    mogStatus:SetTexCoord(16 / 64, 48 / 64, 16 / 64, 48 / 64)
    mogStatus:SetTexture(texture)
    return true
end

-- The icon of each status that has a plain one: SetItemButtonStatus draws from this. The
-- statuses with more to them are drawn by its own code: an upgrade, a piece kept for a look
-- ("transform"), an ingredient kept for a recipe ("ingredient", whose icon is a profession's),
-- "collected" (the equal-level icon, a gear set's), an owned housing item.
--   shownBy           the window's display rule that has to allow the icon
--                     (displayInfo[shownBy].shouldShow); with none it is always drawn
--   otherwise         the status it is drawn as where the window does not show this one
--   prominent         at the full size, where the others are a little smaller; it holds for the
--                     button whether or not the window shows the icon. An icon that is not
--                     has the full size and alpha while the toon stands where it is acted on
--                     (the coin at a vendor, the gavel at the auction house, the envelope at
--                     a mailbox: NS.Place)
--   motion            "bounce" or "spin": the icon moves (Icon.EnableAnimation). At such a
--                     place it is that place's icon that moves on the toon's own items, and
--                     these stand still there
--   alpha
--   ring              the texture of one of the store's ring icons (SetRingIcon)
--   atlas, texture    the icon, an atlas where the client has it and the texture where not
--   texCoord, color   of the icon
--   background        { texCoord, texture, color } behind the icon
--   backgroundAdjust  how much smaller than its background the icon is
--   nudge             moves the background against the icon (SetStatusIconPosition)
--   ringShift         the same as { x, y } in shares of the background's size, so that it holds
--                     on a slot of any size
--   ringed            the icon stands in the gold ring, which is then GOLD_RING_SHARE of a
--                     minor icon's size, and is this share of the ring. The background is the
--                     dark disc under the icon (RING_DISC, with its ringShift); the ring
--                     itself lies over the icon (SetRingOver)
local PLUS_GREEN = { 0.4, 1, 0 }
-- The ring an arrow stands on, and the square an arrow or the quest icon is cut from.
local RING_COORDS = { (512 - 46 - 31) / 512, (512 - 31) / 512, 5 / 512, (5 + 46) / 512 }
local RING_TEXTURE = "Interface\\HUD\\UIUnitFrameBoss2x"
local FULL_COORDS = { -1 / 32, 33 / 32, -1 / 32, 33 / 32 }
local COMBINE_GREEN = { 80 / 256, 252 / 256, 80 / 256, 253 / 256 }
-- The gold ring a mark stands in that has no ring of its own (a weapon to train with, an
-- ingredient's profession, the coins): the store's own ring, which is the one the sell
-- icon's bag has drawn in, with its shading (author decision: a ring that is a line of one
-- colour, as the ring of what cannot be looted is, read as no ring at all beside it).
-- Blizzard lays it over a category's icon that has none drawn in, and so it lies here, over
-- the mark (SetRingOver). Under the mark is a dark disc, as the bag has, under every mark:
-- a picture that fills the ring still leaves pixels of it open (author's word). Measured
-- in the textures of both clients:
--   GOLD_RING_SHARE  the ring's size, gold edge to gold edge, as a share of a minor icon's:
--                    the bag's ring is 29 of the 32 px its icon is cut to (30 px beside a
--                    minor icon's 33.75 on a WoW Forever client's screen).
--   GOLD_RING_ART    (above, for the placement) the ring's share of its own texture.
--   RING_CUT         what stands in the ring is cut to this share of it, around the ring's
--                    middle. The gold is opaque from 0.75 of the ring to its edge and lies
--                    over the mark, so the cut is under the gold: it only keeps a mark from
--                    reaching past the ring. How much of its texture the round mask's
--                    circle fills is not known, so the cut is not at the gold's inner edge.
--   RING_DISC        the disc: the ring of what cannot be looted, whose inside is dark and
--                    opaque, at RING_DISC_SHARE of the gold ring (above), where its own
--                    gold line (0.83 to 1 of it) lies under the gold of the store's ring
--                    and its dark inside reaches under that gold all around. Nothing cuts
--                    it: it is round itself. Its circle is not in the middle of its
--                    texture (RING_DISC_SHIFT), so the ring is placed against it.
-- A status's `ringed` is its mark's size as a share of the ring's. A mark is as large as
-- leaves about a pixel between the outermost of its picture and the gold, as the sell
-- icon's bag has (author's rule): more room than that and the mark is small for nothing.
-- What matters is the picture, not its texture: the coins take up 0.7 of theirs, the swords
-- reach the corners of theirs.
-- The ring clips what stands in it (author's rule): a mark is cut to RING_CUT, so a picture
-- may be larger than fits and is never drawn over the ring. The swords are: their tips and
-- hilts end at the ring.
local GOLD_RING_SHARE = 0.9
local RING_CUT = 0.88
local RING_DISC = { texCoord = RING_COORDS, texture = RING_TEXTURE }
-- An ingredient's profession: a square icon whose sides are under the gold all around (the
-- gold's inner edge is 0.75 of the ring) and whose corners the ring's cut takes off.
local RINGED_ROUND_ICON = 0.82

local STATUS_ICONS = {
    -- To learn. The Plus forms follow below.
    own = { shownBy = "ownIcon", prominent = true, motion = "bounce", ring = "Interface\\Store\\category-icon-featured" },
    other = { shownBy = "otherIcon", prominent = true, ring = "Interface\\Store\\category-icon-placeholder" },
    otherSpec = { shownBy = "otherIcon", prominent = true, motion = "bounce", texture = "Interface\\COMMON\\icon-noloot" },
    otherNoLoot = { shownBy = "otherIcon", backgroundAdjust = 0, nudge = -0.5,
        background = { texCoord = RING_COORDS, texture = RING_TEXTURE },
        texture = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", color = { 1, 1, 0 } },
    -- Something this toon can learn once it has the level or the skill: the star's stand-in
    -- until then, so it is shown where the star is and has no switch of its own (author
    -- decision).
    lowSkill = { shownBy = "ownIcon", texCoord = { 6 / 64, 58 / 64, 6 / 64, 58 / 64 }, texture = "Interface\\WorldMap\\Gear_64Grey" },
    -- TODO: Need to improve to pass data for icon determination.
    needForProfession = { shownBy = "ownIcon", prominent = true, ring = "Interface\\Store\\category-icon-featured" },
    -- Something for another toon of the player's: a recipe it can learn, an ingredient its
    -- recipes take. Shown where the icon for another toon is. The envelope fills its square,
    -- where a ring icon has a margin around the ring, so it is drawn at the smaller size the
    -- auction icon has: at the full one it read as larger than the icons beside it.
    -- Not in the gold ring, where the coins and the swords are: the envelope is a square
    -- that fills its texture and has a gold frame of its own, and a square inside the ring's
    -- circle with its corners is half as wide as it is here (tried).
    send = { shownBy = "otherIcon", atlas = "ui-hud-minimap-mail-up", texture = "Interface\\MailFrame\\Mail-Icon" },

    upgradeNonEquipment = { motion = "bounce", backgroundAdjust = 4,
        background = { texCoord = RING_COORDS, texture = RING_TEXTURE, color = { 0, 1, 1 } },
        texCoord = FULL_COORDS, texture = "Interface\\Buttons\\JumpUpArrow" },
    quest = { shownBy = "questIcon", texCoord = FULL_COORDS, texture = "Interface\\MINIMAP\\MapQuestHub_Icon32" },
    oldexpansion = { shownBy = "oldExpansionIcon", alpha = 0.9, ring = "Interface\\Store\\category-icon-wow" },
    -- It is known and can be sold.
    sellable = { shownBy = "sellableIcon", alpha = 0.9, ring = "Interface\\Store\\category-icon-bag" },
    -- The auction house pays enough more than a vendor to list it instead. "auction" follows
    -- below: it is a thing to sell where its own icon is off (anything but bags and bank).
    -- In the gold ring too: the coins alone read as part of an item's picture.
    auctionGoods = { shownBy = "auctionIcon", alpha = 0.9, ringed = 0.86, background = RING_DISC,
        ringShift = RING_DISC_SHIFT, atlas = "Auctioneer", texture = "Interface\\MoneyFrame\\UI-GoldIcon" },

    -- A weapon to train a weapon skill with: the toon has the skill still to train and wears
    -- none of it. The crossed swords the client's own player frame has in combat: not the
    -- arrow, which says "wear this", and not the plus, which is a pile to combine. It often
    -- stands where the sell icon would, so it is shown where that is; whether such a weapon
    -- is marked at all is part of the verdict (CaerdonWeaponSkills.lua). The file is the
    -- same swords for a client without the atlas, and the cut is that file's. On the gold
    -- ring, as most icons have one (author decision): the swords alone read as part of the
    -- item's picture. Larger than fits the circle with the tips and the hilts, which the ring
    -- cuts off (author decision: just inside it the swords were small), by as much of the
    -- ring's hole as he saw and liked (0.8 of a ring whose hole was 0.83), and the ring moved
    -- a little against them: the swords are not quite in the middle of their own picture
    -- (a WoW Forever client's screen; the disc's own shift and 0.007 of the ring).
    train = { shownBy = "sellableIcon", alpha = 0.9, ringed = 0.76,
        background = RING_DISC, ringShift = { -0.0224, -0.015 },
        atlas = "UI-HUD-UnitFrame-Player-CombatIcon",
        texCoord = { 0.5, 1, 0, 0.484375 }, texture = "Interface\\CharacterFrame\\UI-StateIcon" },

    -- A copy in a bag slot.
    openable = { prominent = true, motion = "bounce", ring = "Interface\\Store\\category-icon-free" },
    locked = { prominent = true, motion = "bounce", ring = "Interface\\Store\\category-icon-key" },
    readable = { ring = "Interface\\Store\\category-icon-services" },
    refundable = { motion = "bounce", alpha = 0.9, texture = "Interface\\COMMON\\mini-hourglass" },
    -- TODO: Add separate config for combine icon
    canCombine = { shownBy = "ownIcon", texCoord = { 91 / 1024, (91 + 30) / 1024, 987 / 1024, (987 + 30) / 1024 },
        texture = "Interface\\Store\\ServicesAtlas" },
    readyToCombine = { shownBy = "ownIcon", motion = "spin", backgroundAdjust = 4,
        background = { texCoord = RING_COORDS, texture = RING_TEXTURE, color = COMBINE_GREEN },
        texCoord = { 305 / 512, (305 + 116) / 512, 141 / 512, (141 + 116) / 512 },
        texture = "Interface\\Animations\\PowerSwirlAnimation", color = COMBINE_GREEN },

    waiting = { alpha = 0.5, ring = "Interface\\Common\\StreamCircle" },
}

-- A copy of an entry with some fields of its own.
local function StatusIconLike(entry, fields)
    local copy = {}
    for key, value in pairs(entry) do
        copy[key] = value
    end
    for key, value in pairs(fields) do
        copy[key] = value
    end
    return copy
end

-- The Plus forms: the same icon in green.
STATUS_ICONS.ownPlus = StatusIconLike(STATUS_ICONS.own, { color = PLUS_GREEN })
STATUS_ICONS.otherPlus = StatusIconLike(STATUS_ICONS.other, { color = PLUS_GREEN })
STATUS_ICONS.otherSpecPlus = StatusIconLike(STATUS_ICONS.otherSpec, { color = PLUS_GREEN })
STATUS_ICONS.lowSkillPlus = StatusIconLike(STATUS_ICONS.lowSkill, { color = PLUS_GREEN })
-- Its icon is yellow already, so the green is the background's.
STATUS_ICONS.otherPlusNoLoot = StatusIconLike(STATUS_ICONS.otherNoLoot,
    { background = StatusIconLike(STATUS_ICONS.otherNoLoot.background, { color = PLUS_GREEN }) })
STATUS_ICONS.auction = StatusIconLike(STATUS_ICONS.auctionGoods, { otherwise = "sellable" })

-- The player's icon theme (CaerdonIconThemes.lua), or nil with Classic: the table above and
-- the game's own art, drawn as it always was.
local function ActiveTheme()
    return NS.IconThemes and NS.IconThemes:GetActive() or nil
end

-- The table of icons in a theme: each status's entry with the theme's picture of it. Where an
-- icon is shown, how large it is and whether it moves is the same in every theme; a picture of
-- the addon's own fills its file, so it needs no cut, no ring and no background.
local themedStatusIcons = {}
local function StatusIconsOf(theme)
    if not theme then
        return STATUS_ICONS
    end
    local icons = themedStatusIcons[theme.key]
    if not icons then
        icons = {}
        for status, entry in pairs(STATUS_ICONS) do
            icons[status] = { shownBy = entry.shownBy, otherwise = entry.otherwise, prominent = entry.prominent,
                motion = entry.motion, alpha = entry.alpha, texture = theme.status[status],
                art = NS.IconThemes:GetStatusArt(status) }
        end
        themedStatusIcons[theme.key] = icons
    end
    return icons
end

local function IsStatusIconShown(entry, displayInfo)
    local rule = entry.shownBy
    if not rule then
        return true
    end
    local shown = displayInfo and displayInfo[rule]
    return shown and shown.shouldShow
end

-- Puts an entry's icon on a texture. Returns whether it is a ring icon.
local function SetStatusIcon(texture, entry)
    local isRingIcon = false
    if entry.ring then
        isRingIcon = SetRingIcon(texture, entry.ring)
    else
        if entry.atlas and texture.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(entry.atlas) then
            -- The cut is the file's. An atlas has its own, and a cut set on the texture is
            -- laid over that: the swords of a weapon to train with were one blade's tip (WoW
            -- Forever).
            texture:SetAtlas(entry.atlas, false)
        else
            if entry.texCoord then
                texture:SetTexCoord(unpack(entry.texCoord))
            end
            texture:SetTexture(entry.texture)
        end
    end
    if entry.color then
        texture:SetVertexColor(unpack(entry.color))
    end
    return isRingIcon
end

-- The small mark on an icon: the icon of the status the item also has, as that status draws
-- it. On a quest's icon "readable" for a copy that can be read, "sellable" and "auction" for
-- an item a quest that can be done again still takes and that has nothing else to it. On the
-- star or the grey gear "quest", for an item that starts a quest. In an icon theme
-- "firstCraft" as well, on a recipe whose first craft gives a bonus.
local SMALL_MARKS = { quest = STATUS_ICONS.quest, auction = STATUS_ICONS.auction, sellable = STATUS_ICONS.sellable }

-- The name of a small mark's picture in a theme.
local function SmallMarkArt(mark)
    return (SMALL_MARKS[mark] or mark == "firstCraft") and mark or "readable"
end

local function SetSmallMark(texture, mark, theme)
    if theme then
        -- The texture has had another mark's cut before.
        texture:SetTexCoord(0, 1, 0, 1)
        texture:SetTexture(theme.small[SmallMarkArt(mark)])
        return
    end
    local entry = SMALL_MARKS[mark] or STATUS_ICONS.readable
    if entry.atlas then
        -- The texture has had another mark's cut before.
        texture:SetTexCoord(0, 1, 0, 1)
    end
    SetStatusIcon(texture, entry)
end

-- Whose upgrade an arrow is: "otherSpec", "pawn", or nil for the plain one.
local function GetUpgradeArrowKind(transmogInfo, allowMismatchedSpecUpgrades)
    if transmogInfo and transmogInfo.pawnOffTreeUpgrade then
        -- Pawn only rates it higher for another talent tree's scale: same "usable but
        -- off-spec" red as a loot spec mismatch. Hiding that scale in Pawn removes the arrow.
        return "otherSpec"
    elseif transmogInfo and transmogInfo.upgradeMatchesSpec == false and
        (allowMismatchedSpecUpgrades or transmogInfo.pawnIdentifiedUpgrade) then
        -- Gear for another loot spec. Red also where the played spec's scale calls it an
        -- upgrade for what is worn (author decision): the icon is all a loot roll shows, and
        -- the client itself calls a Need for such a piece "Need (Off-Spec)".
        return "otherSpec"
    elseif transmogInfo and transmogInfo.pawnIdentifiedUpgrade then
        return "pawn"
    end
    return nil
end

local function ApplyUpgradeArrowColor(arrow, transmogInfo, allowMismatchedSpecUpgrades, defaultR, defaultG, defaultB)
    local kind = GetUpgradeArrowKind(transmogInfo, allowMismatchedSpecUpgrades)
    if kind == "otherSpec" then
        arrow:SetVertexColor(1, 0.35, 0.35)
    elseif kind == "pawn" then
        arrow:SetVertexColor(1, 1, 0)
    else
        arrow:SetVertexColor(defaultR, defaultG, defaultB)
    end
end

-- A theme's picture of an upgrade: the arrow in its colour, large or small.
local function SetThemedUpgrade(texture, theme, small, transmogInfo, allowMismatchedSpecUpgrades)
    local art = NS.IconThemes:GetUpgradeArt(GetUpgradeArrowKind(transmogInfo, allowMismatchedSpecUpgrades))
    texture:SetTexture(small and theme.small[art] or theme.big[art])
end

-- The level gain a piece's transmog info holds, when the setting and the window show one.
local function GetShownLevelGain(transmogInfo, levelGainAllowed)
    if not transmogInfo or not levelGainAllowed or not CaerdonWardrobeConfig.Icon.ShowUpgradeLevelDelta then
        return nil
    end
    local delta = transmogInfo.upgradeItemLevelDelta
    if delta and delta > 0 then
        return delta
    end
    return nil
end

-- Puts a gain ("+5") on the button, in this colour.
local function ShowLevelGain(core, originalButton, caerdonButton, anchorFrame, gain, r, g, b)
    local upgradeDeltaText = caerdonButton.upgradeDeltaText
    caerdonButton.upgradeDeltaAnchor = anchorFrame
    upgradeDeltaText:SetFormattedText("+%d", gain)
    upgradeDeltaText:SetTextColor(r, g, b)
    upgradeDeltaText:SetAlpha(1.0)
    SetPartShown(caerdonButton, upgradeDeltaText, true)
    core:UpdateUpgradeDeltaPosition(originalButton)
end

-- The mark the addon has for what the toon is not yet of a level for: the grey gear of the
-- "lowSkill" status. An upgrade to come has it too, in the arrow's place and with no ring
-- (author decision: one mark for "not yet", wherever it is said). Seen (WoW Forever
-- 1.60.1.70959): a helm 38 levels off had Pawn's yellow arrow on a ring a shade greener than
-- an upgrade's, and read as one to take now.
local function SetLaterMark(texture, theme, small)
    if theme then
        texture:SetTexCoord(0, 1, 0, 1)
        texture:SetTexture(small and theme.small.lowSkill or theme.big.lowSkill)
        return
    end
    SetStatusIcon(texture, STATUS_ICONS.lowSkill)
end

-- The upgrade icon: an arrow on a ring, with the level gain when there is one to show (gain).
-- lowSkill: the toon's level is not there yet, and the mark for that stands in the arrow's
-- place (SetLaterMark); the caller leaves it the size that mark has as a status's icon.
-- Returns whether the gain went on the button.
local function DrawUpgradeIcon(core, originalButton, caerdonButton, anchorFrame, lowSkill, transmogInfo,
                               allowMismatchedSpecUpgrades, gain, theme)
    local mogStatus = caerdonButton.mogStatus
    local mogStatusBackground = mogStatus.mogStatusBackground
    -- For GetDrawnParts: the icon is the upgrade's, as the arrow or as the mark of one to come.
    caerdonButton.caerdonHasUpgradeIcon = true
    if lowSkill then
        SetLaterMark(mogStatus, theme)
    elseif theme then
        SetThemedUpgrade(mogStatus, theme, false, transmogInfo, allowMismatchedSpecUpgrades)
    else
        mogStatusBackground:SetTexCoord((512 - 46 - 31) / 512, (512 - 31) / 512, 5 / 512, (5 + 46) / 512)
        mogStatusBackground:SetTexture("Interface\\HUD\\UIUnitFrameBoss2x")
        mogStatusBackground:SetVertexColor(0, 1, 1)

        mogStatus:SetTexCoord(-1 / 32, 33 / 32, -1 / 32, 33 / 32)
        mogStatus:SetTexture("Interface\\Buttons\\JumpUpArrow")
        ApplyUpgradeArrowColor(mogStatus, transmogInfo, allowMismatchedSpecUpgrades, 0.4, 1, 0.2)
    end
    if not gain then
        return false
    end
    if lowSkill then
        ShowLevelGain(core, originalButton, caerdonButton, anchorFrame, gain, 0.9, 0.82, 0.1)
    else
        ShowLevelGain(core, originalButton, caerdonButton, anchorFrame, gain, 0.2, 1.0, 0.2)
    end
    return true
end

function CaerdonWardrobeMixin:SetupCaerdonButton(originalButton, item, feature, locationInfo, options)
    if not originalButton then
        return
    end

    local button = self:GetCaerdonButton(originalButton)
    local createdNew = false
    if not button then
        button = self:EnsureCaerdonButton(originalButton)
        createdNew = true
    end
    if options then
        button.caerdonHostPlacesParts = options.hostPlacesParts and true or false
    end

    if not button.mogStatus then
        local mogStatusBackground = button:CreateTexture(nil, "ARTWORK", nil, 1)
        local mogStatus = button:CreateTexture(nil, "ARTWORK", nil, 2)
        mogStatus.mogStatusBackground = mogStatusBackground
        button.mogStatus = mogStatus

        hooksecurefunc(mogStatusBackground, "SetAlpha", NoteAlphaSet)
        mogStatusBackground:SetAlpha(0)
        mogStatusBackground:Hide()
        hooksecurefunc(mogStatus, "SetAlpha", NoteIconAlpha)
        SetOwnAlpha(mogStatus, 0, "alpha: the icon was made")
        mogStatus:Hide()

        if not mogStatus._caerdonBackgroundHooked then
            mogStatus:HookScript("OnHide", function(statusTexture)
                LogIcon(statusTexture, statusTexture:IsShown() and "off screen with a parent" or "hidden")
                local background = statusTexture.mogStatusBackground
                if background then
                    background._caerdonPrevAlpha = background:GetAlpha()
                    background:SetAlpha(0)
                    background:Hide()
                end
                if statusTexture.upgradeBadge then
                    statusTexture.upgradeBadge:Hide()
                    statusTexture.upgradeBadgeRing:Hide()
                end
            end)
            mogStatus:HookScript("OnShow", function(statusTexture)
                LogIcon(statusTexture, "on screen")
                local background = statusTexture.mogStatusBackground
                if background then
                    background:Show()
                    local alpha = background._caerdonPrevAlpha
                    if alpha == nil or alpha == 0 then
                        alpha = statusTexture:GetAlpha()
                    end
                    if (alpha == nil or alpha == 0) then
                        alpha = statusTexture.assignedAlpha or 1
                    end
                    background:SetAlpha(alpha)
                    background._caerdonPrevAlpha = nil
                end
                if statusTexture.upgradeBadge and statusTexture.caerdonBadgeActive then
                    statusTexture.upgradeBadge:Show()
                    statusTexture.upgradeBadgeRing:Show()
                end
            end)
            mogStatus._caerdonBackgroundHooked = true
        end
    end

    if not button.bindsOnText then
        button.bindsOnText = button:CreateFontString(nil, "ARTWORK", "SystemFont_Outline_Small") -- TODO: Note: placing directly on button to enable search fade - need to check on other addons
        hooksecurefunc(button.bindsOnText, "SetAlpha", NoteAlphaSet)
    end

    if not button.upgradeDeltaText then
        button.upgradeDeltaText = button:CreateFontString(nil, "ARTWORK", "NumberFontNormalSmall")
        hooksecurefunc(button.upgradeDeltaText, "SetAlpha", NoteAlphaSet)
        button.upgradeDeltaText:SetPoint("BOTTOMRIGHT", originalButton, "BOTTOMRIGHT", -2, 2)
        button.upgradeDeltaText:SetText("")
        button.upgradeDeltaText:Hide()
    end

    return button, createdNew
end

-- displayInfo: the feature's display rules when the caller already has them (ProcessItem asks
-- once for both this and SetItemButtonBindType); asked for here otherwise.
-- smallMark: what the item is beside its status (the sixth value of GetCaerdonStatus). On a
-- quest's item: "readable" on a copy that can be read, "sellable" or "auction" on one a quest
-- that can be done again still takes and that has nothing else to it. On the star or the grey
-- gear ("own", "lowSkill"): "quest", for an item that starts a quest.
-- keptIcon: the icon of the profession an ingredient is kept for (the status "ingredient"),
-- as the verdict has it (bindingResult.keptIcon): the client's file for it.
-- keptLine: that profession's skill line (bindingResult.keptLine), by which an icon theme has
-- a picture of its own for it.
function CaerdonWardrobeMixin:SetItemButtonStatus(originalButton, item, feature, locationInfo, options, status,
                                                  bindingStatus, transmogInfo, displayInfo, smallMark, keptIcon, keptLine)
    local caerdonButton = self:GetCaerdonButton(originalButton)
    if not caerdonButton then
        return
    end

    -- Make sure it's sitting in front of the frame it's going to overlay
    local levelCheckFrame = originalButton
    if options and options.relativeFrame then
        if options.relativeFrame:GetObjectType() == "Texture" then
            levelCheckFrame = options.relativeFrame:GetParent()
        else
            levelCheckFrame = options.relativeFrame
        end
    end
    if levelCheckFrame then
        caerdonButton:SetFrameStrata(levelCheckFrame:GetFrameStrata())
        caerdonButton:SetFrameLevel(levelCheckFrame:GetFrameLevel() + 1)
    end

    caerdonButton:ClearAllPoints()
    caerdonButton:SetSize(0, 0)

    if options and options.relativeFrame then
        caerdonButton:SetAllPoints(options.relativeFrame)
    else
        caerdonButton:SetAllPoints(originalButton)
    end

    -- Had some addons messing with frame level resulting in this getting covered by the parent button.
    -- Haven't seen any negative issues with bumping it up, yet, but keep an eye on it if
    -- the status icon overlaps something it shouldn't.
    -- NOTE: Added logic above that hopefully addresses this more sanely...
    -- button:SetFrameLevel(originalButton:GetFrameLevel() + 100)

    local iconBackgroundAdjustment = 0
    local mogStatus = caerdonButton.mogStatus
    local mogStatusBackground
    if mogStatus then
        mogStatusBackground = mogStatus.mogStatusBackground
    end
    local mogAnim = caerdonButton.mogAnim
    local upgradeDeltaText = caerdonButton.upgradeDeltaText
    if upgradeDeltaText then
        upgradeDeltaText:SetText("")
        SetPartShown(caerdonButton, upgradeDeltaText, false)
    end
    if not options then
        options = {}
    end
    -- What ends up on the button, for GetDrawnParts.
    caerdonButton.caerdonHasIcon = false
    caerdonButton.caerdonHasGain = false
    caerdonButton.caerdonHasUpgradeIcon = false
    -- The status the button is drawn for, for a change in how one is drawn (AskAgainShowing).
    caerdonButton.caerdonDrawnStatus = nil

    if not status then
        -- Nothing is placed on it now, so the room it was to be measured for (the clip pass,
        -- a moment after a draw) is no longer there to measure. A clear lays the overlay over
        -- the whole button, and for a window that draws on a part of its row
        -- (options.relativeFrame) that is the row from edge to edge: measured so, the list had
        -- no room at all, which stands for the session and moved every icon of it inside
        -- (seen in the Forever client, 1.60.1.71139, in Daylight UI's profession list and at
        -- its vendor, whose lists fill, clear and fill again as they open). The next draw has
        -- it measured as it is then.
        clipPending[caerdonButton] = nil
        caerdonButton.caerdonClipMeasured = nil
        if mogAnim and mogAnim:IsPlaying() then
            mogAnim:Stop()
        end
        if mogStatusBackground then
            mogStatusBackground:SetVertexColor(1, 1, 1)
            mogStatusBackground:SetTexture(nil)
            mogStatusBackground:SetAlpha(0)
            SetPartShown(caerdonButton, mogStatusBackground, false)
            SetRingOver(caerdonButton, mogStatusBackground, false)
        end
        if mogStatus then
            mogStatus:SetVertexColor(1, 1, 1)
            mogStatus:SetTexture(nil)
            SetOwnAlpha(mogStatus, 0, "alpha: the button was cleared")
            mogStatus:SetDesaturated(false)
            mogStatus.assignedAlpha = 0
            SetPartShown(caerdonButton, mogStatus, false)
        end
        SetPartShown(caerdonButton, upgradeDeltaText, false)
        if mogStatus and mogStatus.upgradeBadge then
            mogStatus.caerdonBadgeActive = false
            mogStatus.upgradeBadge:Hide()
            mogStatus.upgradeBadgeRing:Hide()
        end
        caerdonButton.caerdonHasUpgradeBadge = false
        caerdonButton.caerdonPairFile = nil
        return
    end

    local itemData = item and item.GetItemData and item:GetItemData()
    local sameLevelBehavior = CaerdonWardrobeConfig.Icon.SameLevelBehavior or "none"
    local showNeutralSameLevel = sameLevelBehavior == "neutral"
    local allowMismatchedSpecUpgrades = CaerdonWardrobeConfig.Icon.ShowOtherSpecUpgrades == true
    local equipmentSets = itemData and itemData.GetEquipmentSets and itemData:GetEquipmentSets()
    local isEquipmentSetItem = equipmentSets and #equipmentSets > 0
    local showGearSetText = isEquipmentSetItem and bindingStatus and IsGearSetStatus(bindingStatus, item) and
        CaerdonWardrobeConfig.Binding.ShowGearSets
    local bindingAnchor = (options and options.overrideBindingPosition) or CaerdonWardrobeConfig.Binding.Position
    caerdonButton.bindingTextMovedFor = nil
    caerdonButton.caerdonFixedLayout = (options and options.fixedLayout) and true or false
    caerdonButton.caerdonSlotScale = options and tonumber(options.slotScale) or 1
    -- A window that fits the number by hand too (options.levelGainAnchor = { point, x, y }):
    -- a row of text has no corner for it, and its bottom right is the window's own text.
    caerdonButton.caerdonLevelGainAnchor = options and options.levelGainAnchor or nil
    caerdonButton.caerdonSample = (options and options.sample) and true or false
    local deltaAnchorFrame = (options and options.relativeFrame) or originalButton

    -- local mogFlash = caerdonButton.mogFlash
    -- if not mogFlash then
    -- 	mogFlash = caerdonButton:CreateTexture(nil, "OVERLAY")
    -- 	mogFlash:SetAlpha(0)
    -- 	mogFlash:SetBlendMode("ADD")
    -- 	mogFlash:SetAtlas("bags-glow-flash", true)
    -- 	mogFlash:SetPoint("CENTER")

    -- 	caerdonButton.mogFlash = mogFlash
    -- end

    local upgradeDeltaShown = false
    -- The player's icon theme, or nil with Classic.
    local theme = ActiveTheme()

    -- An item that starts a quest (smallMark "quest" on the star or the grey gear): the quest
    -- icon rides on that icon as the small mark. Where the window shows no star the item is
    -- drawn with the quest icon alone, and where it shows no quest icon with the star alone.
    -- Before the animation is chosen, which goes by the status that is drawn.
    local starterMark = false
    if smallMark == "quest" then
        if status == "own" or status == "lowSkill" then
            if not displayInfo and feature then
                displayInfo = feature:GetDisplayInfoInternal(originalButton, item, feature, locationInfo, options,
                    status, bindingStatus)
            end
            if displayInfo and displayInfo.questIcon.shouldShow then
                if displayInfo.ownIcon.shouldShow then
                    starterMark = true
                else
                    status = "quest"
                end
            end
        end
        smallMark = nil
    end

    local showAnim = false
    if status == "waiting" then
        showAnim = true

        if mogAnim and not caerdonButton.isWaitingIcon then
            if mogAnim:IsPlaying() then
                mogAnim:Finish()
            end

            mogAnim = nil
            caerdonButton.mogAnim = nil
            caerdonButton.isWaitingIcon = false
        end

        if not mogAnim or not caerdonButton.isWaitingIcon then
            mogAnim = mogStatus:CreateAnimationGroup()

            self:AddRotation(mogAnim, 1, 360, 0.5, "IN_OUT")

            mogAnim:SetLooping("REPEAT")
            caerdonButton.mogAnim = mogAnim
            caerdonButton.isWaitingIcon = true
        end
    else
        local motion = STATUS_ICONS[status] and STATUS_ICONS[status].motion
        -- At a vendor, the auction house or a mailbox (NS.Place) what moves among the toon's
        -- own items is what it came there for: the place's icon, as a star moves elsewhere,
        -- and the icons that move elsewhere stand still. What the place itself offers (a
        -- vendor's goods, the auctions) moves as ever: a look to learn there is one to buy.
        if NS.Place ~= nil and NS.Place:IsOpen() and item and item.HasItemLocationBankOrBags and
            item:HasItemLocationBankOrBags() then
            motion = NS.Place:IsFor(status) and "bounce" or nil
        end
        if motion then
            showAnim = true

            if mogAnim and caerdonButton.isWaitingIcon then
                if mogAnim:IsPlaying() then
                    mogAnim:Finish()
                end

                mogAnim = nil
                caerdonButton.mogAnim = nil
                caerdonButton.isWaitingIcon = false
            end

            if not mogAnim then
                mogAnim = mogStatus:CreateAnimationGroup()

                if motion == "spin" then
                    self:AddRotation(mogAnim, 1, 360, 0.75, "NONE")
                else
                    self:AddRotation(mogAnim, 1, 110, 0.2, "OUT")
                    self:AddRotation(mogAnim, 2, -155, 0.2, "OUT")
                    self:AddRotation(mogAnim, 3, 60, 0.2, "OUT")
                    self:AddRotation(mogAnim, 4, -15, 0.1, "OUT", 0, 2)
                end

                mogAnim:SetLooping("REPEAT")
                caerdonButton.mogAnim = mogAnim
                caerdonButton.isWaitingIcon = false
            end
        else
            showAnim = false
        end
    end

    -- 	if not mogAnim then
    -- 		mogAnim = button:CreateAnimationGroup()
    -- 		mogAnim:SetToFinalAlpha(true)
    -- 		mogAnim.alpha1 = mogAnim:CreateAnimation("Alpha")
    -- 		mogAnim.alpha1:SetChildKey("mogFlash")
    -- 		mogAnim.alpha1:SetSmoothing("OUT");
    -- 		mogAnim.alpha1:SetDuration(0.6)
    -- 		mogAnim.alpha1:SetOrder(1)
    -- 		mogAnim.alpha1:SetFromAlpha(1);
    -- 		mogAnim.alpha1:SetToAlpha(0);

    -- 		caerdonButton.mogAnim = mogAnim
    -- 	end

    SetPartShown(caerdonButton, mogStatusBackground, true)
    SetPartShown(caerdonButton, mogStatus, true)

    if not displayInfo and feature then
        displayInfo = feature:GetDisplayInfoInternal(originalButton, item, feature, locationInfo, options, status,
            bindingStatus)
    end
    -- A quest's item that is something else as well (smallMark): the quest icon, with the
    -- other status's icon on it as the small badge, so it is seen to be both. Where the window
    -- draws no quest icon the item is drawn as the other thing it is. The small mark goes by
    -- the window's rules for that icon, as the icon itself does.
    local markBadge = starterMark and "quest" or nil
    if status == "quest" and smallMark then
        if displayInfo and displayInfo.questIcon.shouldShow then
            markBadge = smallMark
            if markBadge == "auction" and not (displayInfo.auctionIcon and displayInfo.auctionIcon.shouldShow) then
                markBadge = "sellable"
            end
            if markBadge == "sellable" and not displayInfo.sellableIcon.shouldShow then
                markBadge = nil
            end
        else
            status = smallMark
        end
    end
    caerdonButton.caerdonDrawnStatus = status
    -- The icon of the place the toon is at (NS.Place): what it came there for, so as large and
    -- as plain as a star while it stands there. By the status, whichever icon the window draws
    -- it with.
    local atHand = NS.Place ~= nil and NS.Place:IsFor(status)
    -- A feature can leave the level gain out (levelGain = { shouldShow = false }), for a window
    -- that already shows the upgrade its own way. No other feature sets it.
    local levelGainAllowed = not (displayInfo and displayInfo.levelGain and displayInfo.levelGain.shouldShow == false)
    -- The piece's level gain, when one is to be shown at all.
    local levelGain = upgradeDeltaText and GetShownLevelGain(transmogInfo, levelGainAllowed) or nil
    local equipLocation = item and item.GetEquipLocation and item:GetEquipLocation()
    local isTabard = equipLocation == "INVTYPE_TABARD"
    local isShirt = equipLocation == "INVTYPE_BODY"
    local globalUpgradeEnabled = CaerdonWardrobeConfig.Icon.ShowUpgradeIcon ~= false
    -- A gear set's piece was picked for its slot, so whether it still gets the arrow is the
    -- player's choice (Icon.ShowUpgradeOnGearSets). Its level gain is drawn either way.
    local arrowOnPiece = not isEquipmentSetItem or CaerdonWardrobeConfig.Icon.ShowUpgradeOnGearSets ~= false
    -- An upgrade for another spec only (another spec's Pawn scale, or another loot spec's gear)
    -- is no news on a set's piece: the set is where the player put it for that spec. Not
    -- another loot spec's gear that the played spec's scale calls an upgrade: that is one for
    -- what is worn (author decision), shown as any such upgrade is, in the other spec's red.
    local otherSpec = transmogInfo and
        (transmogInfo.pawnOffTreeUpgrade or
            (transmogInfo.upgradeMatchesSpec == false and not transmogInfo.pawnIdentifiedUpgrade))
    if isEquipmentSetItem and otherSpec then
        arrowOnPiece = false
    end
    -- An upgrade for another spec is shown only where the player asked for those
    -- (Icon.ShowOtherSpecUpgrades): neither arrow nor level gain otherwise. Every kind of it:
    -- gear for another loot spec, another spec's visible Pawn scale, another spec's gear set.
    if otherSpec and not allowMismatchedSpecUpgrades then
        arrowOnPiece = false
        levelGain = nil
    end
    -- Only the best upgrade in the bags and the bank keeps its arrow, where the player asked
    -- for that (Icon.BestUpgradeOnly, CaerdonBestUpgrades.lua): neither arrow nor level gain
    -- on a copy another piece is better than. Its status stays the upgrade it is.
    if transmogInfo and transmogInfo.isUpgrade and CaerdonBestUpgrades:IsOutdone(item) then
        arrowOnPiece = false
        levelGain = nil
    end
    local upgradeSlotAvailable = displayInfo and displayInfo.upgradeIcon.shouldShow and arrowOnPiece and
        not isTabard
    local shouldShowUpgradeIcon = globalUpgradeEnabled and upgradeSlotAvailable
    -- The gear set's own icon. A piece keeps it when it is an upgrade: the arrow then rides on
    -- it as the small badge (upgradeOnSetIcon), or is left out where set pieces get none.
    local gearSetIcon = isEquipmentSetItem and IsGearSetStatus(bindingStatus, item) and
        CaerdonWardrobeConfig.Binding.ShowGearSetsAsIcon
    local upgradeOnSetIcon = nil
    -- A second place a piece is taken for a look ("transform"): drawn in the badge's place.
    local routeBadge = nil
    -- In a theme: the name of the picture the icon is, where a mark on it may make the two one
    -- picture (a theme's pairs).
    local mainArt = nil
    -- unusableNow: the tooltip's red text says the toon cannot wear the piece now, so it gets no
    -- equal-level icon (the status code sets it, and gives such a piece no protection either).
    local canEquipForNeutral = transmogInfo and not transmogInfo.unusableNow and
        ((transmogInfo.canEquipForPlayer ~= nil and transmogInfo.canEquipForPlayer) or transmogInfo.canEquip)

    local alpha = 1

    -- The mark of a piece kept for a look it would gain. Small and still, where "own" is
    -- neither: the look may be a while off. Shown where the icon for a look this toon can
    -- learn is.
    --
    -- The icon says where the piece is taken: the Catalyst's mark, or the upgrade vendor's for
    -- a piece that has to be raised. Where both have a part, the Catalyst's mark rides on the
    -- vendor's as the small badge: it is the plainer and brighter of the two, and the vendor's
    -- was lost at that size.
    local function DrawLookMark()
        if displayInfo and displayInfo.ownIcon.shouldShow then
            local transformLook = transmogInfo and transmogInfo.transformLook
            alpha = 0.9
            SetTransformIcon(mogStatus, transformLook and transformLook.route, theme)
            mainArt = theme and NS.IconThemes:GetTransformArt(transformLook and transformLook.route) or nil
            routeBadge = transformLook and transformLook.secondRoute or nil
        end
    end
    -- The same piece is an upgrade whose arrow is not drawn: the mark stands in its place.
    local hasLookToGain = transmogInfo and transmogInfo.transformLook and transmogInfo.transformLook.route

    mogStatusBackground:SetVertexColor(1, 1, 1)
    mogStatusBackground:SetTexCoord(0, 1, 0, 1)
    mogStatusBackground:SetTexture("")

    mogStatus:SetVertexColor(1, 1, 1)
    mogStatus:SetTexCoord(0, 1, 0, 1)
    mogStatus:SetTexture("")
    -- Set again below by the statuses that need them.
    mogStatus.caerdonBackgroundNudge = nil
    mogStatus.caerdonBackgroundShift = nil

    local isProminent = false

    -- Whether the icon is one of the store's ring icons (SetRingIcon).
    local isRingIcon = false
    -- Whether the icon is a square one of the game's that is cut round to stand in a ring.
    -- The icon's size as a share of the gold ring it stands in, where it stands in one.
    local ringedShare = nil
    local caerdonType = item and item.GetCaerdonItemType and item:GetCaerdonItemType()
    local housingInfo = (caerdonType == CaerdonItemType.Housing and item:GetItemData() and item:GetItemData():GetHousingInfo()) or
        nil

    -- TODO: Possible gear set indicators
    -- MINIMAP / TempleofKotmogu_ball_cyan.PNG
    -- TempleofKotmogu_ball_green.PNG
    -- TempleofKotmogu_ball_orange.PNG
    -- TempleofKotmogu_ball_purple.PNG
    -- MINIMAP/TRACKING/OBJECTICONS.PNG

    if item and item.extraData and item.extraData.recipeInfo then
        -- TODO: Marking recipe skill ups here for now... need to figure out how to refactor
        -- A recipe whose first craft gives a bonus: the game's plus behind the icon. A theme's
        -- picture fills its square, with nothing to be seen behind it, so there the plus is
        -- the theme's own, small on the icon's corner (the small mark's place; a quest's
        -- mark, which a row of recipes does not have, comes first).
        if item.extraData.recipeInfo.firstCraft and not theme then
            iconBackgroundAdjustment = 2
            mogStatusBackground:SetTexCoord(91 / 1024, (91 + 30) / 1024, 987 / 1024, (987 + 30) / 1024)
            mogStatusBackground:SetTexture("Interface\\Store\\ServicesAtlas")
        elseif item.extraData.recipeInfo.firstCraft and markBadge == nil then
            markBadge = "firstCraft"
        end
    end

    -- The status's icon: a plain one from the table, and the four that have more to them.
    local statusIcons = StatusIconsOf(theme)
    local statusIcon = statusIcons[status]
    if statusIcon and statusIcon.otherwise and not IsStatusIconShown(statusIcon, displayInfo) then
        statusIcon = statusIcons[statusIcon.otherwise]
    end
    if statusIcon then
        if statusIcon.prominent then
            isProminent = true
        end
        if IsStatusIconShown(statusIcon, displayInfo) then
            alpha = statusIcon.alpha or alpha
            if atHand then
                alpha = 1
            end
            iconBackgroundAdjustment = statusIcon.backgroundAdjust or iconBackgroundAdjustment
            -- Kept on the icon, not written into options: callers reuse one options table for a
            -- whole window, and the nudge used to leak onto every button drawn after this one.
            mogStatus.caerdonBackgroundNudge = statusIcon.nudge
            mogStatus.caerdonBackgroundShift = statusIcon.ringShift
            ringedShare = statusIcon.ringed
            local background = statusIcon.background
            if background then
                mogStatusBackground:SetTexCoord(unpack(background.texCoord))
                mogStatusBackground:SetTexture(background.texture)
                if background.color then
                    mogStatusBackground:SetVertexColor(unpack(background.color))
                end
            end
            isRingIcon = SetStatusIcon(mogStatus, statusIcon)
            mainArt = statusIcon.art
        end
    elseif status == "upgrade" or status == "upgradeLowSkill" then
        if gearSetIcon then
            if theme then
                mogStatus:SetTexture(theme.big.gearSet)
                mainArt = "gearSet"
            else
                isRingIcon = SetRingIcon(mogStatus, "Interface\\Store\\category-icon-clothes")
            end
            upgradeOnSetIcon = status
        elseif shouldShowUpgradeIcon then
            -- The arrow sits inside its ring; the mark of an upgrade to come has none, and
            -- neither has a theme's arrow.
            local later = status == "upgradeLowSkill"
            if not later and not theme then
                iconBackgroundAdjustment = 4
            end
            upgradeDeltaShown = DrawUpgradeIcon(self, originalButton, caerdonButton, deltaAnchorFrame, later,
                transmogInfo, allowMismatchedSpecUpgrades, levelGain, theme)
        elseif hasLookToGain then
            DrawLookMark()
        end
    elseif status == "transform" then
        -- A piece to keep: raised on its upgrade track or converted at the Catalyst it has a
        -- look that is not known.
        DrawLookMark()
    elseif status == "ingredient" then
        -- An ingredient the toon keeps for a recipe of its own: the icon of the profession
        -- most of those recipes are of, under the gold ring, which cuts its corners off (author
        -- decision: a square icon of the game's on an item's own read as too large, and as no
        -- mark of the addon's). Small and still, as the other marks of something kept are.
        -- Only on what the toon holds (the window's rule), and nothing where the client names
        -- no icon.
        if keptIcon and displayInfo and displayInfo.ingredientIcon and displayInfo.ingredientIcon.shouldShow then
            alpha = 0.9
            local picture = theme and keptLine and theme.profession[keptLine]
            if picture then
                -- The theme's own picture of the profession: one picture that fills its file,
                -- as the theme's other icons are, with no ring around it.
                mogStatus:SetTexture(picture)
            else
                ringedShare = RINGED_ROUND_ICON
                if theme then
                    -- A profession the theme has no picture of: the game's, in the theme's
                    -- ring and on its disc.
                    mogStatusBackground:SetTexture(theme.disc)
                else
                    mogStatus.caerdonBackgroundShift = RING_DISC_SHIFT
                    mogStatusBackground:SetTexCoord(unpack(RING_DISC.texCoord))
                    mogStatusBackground:SetTexture(RING_DISC.texture)
                end
                mogStatus:SetTexCoord(4 / 64, 60 / 64, 4 / 64, 60 / 64)
                mogStatus:SetTexture(keptIcon)
            end
        end
    elseif status == "housingOwned" and theme then
        isProminent = true
        mogStatus:SetTexture(theme.big.housing)
    elseif status == "housingOwned" then
        isProminent = true
        iconBackgroundAdjustment = 2

        local housingIconSet = false
        if housingInfo then
            if housingInfo.iconAtlas and mogStatus.SetAtlas then
                mogStatus:SetAtlas(housingInfo.iconAtlas, false)
                mogStatus:SetTexCoord(0, 1, 0, 1)
                housingIconSet = true
            elseif housingInfo.iconTexture then
                mogStatus:SetTexture(housingInfo.iconTexture)
                housingIconSet = true
            end
        end

        if not housingIconSet then
            isRingIcon = SetRingIcon(mogStatus, "Interface\\Store\\category-icon-featured")
        end
    elseif status == "collected" then
        local matchesCurrentSpec = transmogInfo and (transmogInfo.matchesLootSpec ~= false)
        if shouldShowUpgradeIcon and transmogInfo and transmogInfo.upgradeMatchesSpec == false and
            not transmogInfo.pawnIdentifiedUpgrade and not allowMismatchedSpecUpgrades then
            shouldShowUpgradeIcon = false
        end
        local showEqualLevel = transmogInfo and
            showNeutralSameLevel and
            transmogInfo.equalItemLevelEquipped and
            not transmogInfo.identicalToEquipped and
            canEquipForNeutral and
            matchesCurrentSpec and
            transmogInfo.hasMetRequirements and
            not transmogInfo.isUpgrade and
            upgradeSlotAvailable and
            not isShirt

        if showEqualLevel and not isEquipmentSetItem and theme then
            mogStatus:SetTexture(theme.big.equal)
        elseif showEqualLevel and not isEquipmentSetItem then
            iconBackgroundAdjustment = 6
            mogStatusBackground:SetTexCoord((512 - 46 - 31) / 512, (512 - 31) / 512, 5 / 512, (5 + 46) / 512)
            mogStatusBackground:SetTexture("Interface\\HUD\\UIUnitFrameBoss2x")
            mogStatusBackground:SetVertexColor(0.85, 0.85, 0.85)

            mogStatus:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            mogStatus:SetTexture("Interface\\PaperDollInfoFrame\\StatSortArrows")
            mogStatus:SetVertexColor(1, 0.95, 0.75)
        elseif IsGearSetStatus(bindingStatus, item) and CaerdonWardrobeConfig.Binding.ShowGearSetsAsIcon then
            if theme then
                mogStatus:SetTexture(theme.big.gearSet)
            else
                isRingIcon = SetRingIcon(mogStatus, "Interface\\Store\\category-icon-clothes")
            end
        end
    end

    -- A button that is there for the upgrade alone (displayInfo.statusIcon.shouldShow == false:
    -- a list's column for it, beside another for the icon): the icon of any other status is
    -- taken off again. An upgrade is then drawn as the upgrade it is, just below, and anything
    -- else leaves the button without an icon.
    if displayInfo and displayInfo.statusIcon and displayInfo.statusIcon.shouldShow == false and
        status ~= "upgrade" and status ~= "upgradeLowSkill" then
        mogStatusBackground:SetTexture("")
        mogStatus:SetTexture("")
        isProminent = false
        isRingIcon = false
        ringedShare = nil
        mogStatus.caerdonBackgroundShift = nil
        showAnim = false
    end

    -- An upgrade whose status went to something else, in practice a look to learn
    -- (transmogInfo.upgradeStatus is the status logic's own verdict): the arrow rides on that
    -- icon as a small badge, so an upgrade always reads as one. Where the window does not show
    -- that icon at all, the item is drawn as the upgrade it is.
    --
    -- A gear set's piece that is an upgrade and shows the set's icon is the same case: its status
    -- is the upgrade, and the icon it kept carries the badge.
    local badgeStatus = upgradeOnSetIcon or (transmogInfo and transmogInfo.upgradeStatus)
    local showBadge = false
    if badgeStatus and shouldShowUpgradeIcon and status ~= "waiting" and
        (upgradeOnSetIcon or (status ~= "upgrade" and status ~= "upgradeLowSkill")) then
        local statusTexture = (mogStatus.GetAtlas and mogStatus:GetAtlas()) or mogStatus:GetTexture()
        if statusTexture == nil or statusTexture == "" or statusTexture == 0 then
            isProminent = false
            -- The arrow sits inside its ring; the mark of an upgrade to come has none, and
            -- neither has a theme's arrow.
            if badgeStatus ~= "upgradeLowSkill" and not theme then
                iconBackgroundAdjustment = 4
            end
            -- The arrow stands still, as it does under its own status: the status it is drawn
            -- for here (a look to learn, whose icon the window does not show) is one that moves.
            showAnim = false
            upgradeDeltaShown = DrawUpgradeIcon(self, originalButton, caerdonButton, deltaAnchorFrame,
                badgeStatus == "upgradeLowSkill", transmogInfo, allowMismatchedSpecUpgrades, levelGain, theme)
        else
            showBadge = true
        end
    end

    -- The second place of a piece kept for a look uses the badge's textures and corner: its
    -- mark alone, without the ring, at the ring's size. An upgrade's arrow comes first; the two
    -- do not meet, since an upgrade is not marked for a look to gain. The small mark of a
    -- quest's item is drawn the same way, and gives way to an upgrade's arrow too; so is the
    -- quest icon on the star of an item that starts a quest.
    local plainBadge = false
    if (routeBadge or markBadge) and not showBadge then
        local statusTexture = (mogStatus.GetAtlas and mogStatus:GetAtlas()) or mogStatus:GetTexture()
        if statusTexture ~= nil and statusTexture ~= "" and statusTexture ~= 0 then
            showBadge, plainBadge = true, true
        end
    end

    local upgradeBadge, upgradeBadgeRing = mogStatus.upgradeBadge, mogStatus.upgradeBadgeRing
    if showBadge and not upgradeBadge then
        upgradeBadgeRing = caerdonButton:CreateTexture(nil, "ARTWORK", nil, 3)
        upgradeBadge = caerdonButton:CreateTexture(nil, "ARTWORK", nil, 4)
        hooksecurefunc(upgradeBadgeRing, "SetAlpha", NoteAlphaSet)
        hooksecurefunc(upgradeBadge, "SetAlpha", NoteAlphaSet)
        upgradeBadgeRing:Hide()
        upgradeBadge:Hide()
        mogStatus.upgradeBadge, mogStatus.upgradeBadgeRing = upgradeBadge, upgradeBadgeRing
    end
    -- The badge of an upgrade to come is the mark for "not yet" alone (SetLaterMark), with no
    -- ring, at the ring's size.
    local laterBadge = showBadge and not plainBadge and badgeStatus == "upgradeLowSkill"
    -- A theme has one picture for some icons with their mark, each drawn for itself: the icon
    -- is then that picture, and nothing is on its corner. What the button is noted to have is
    -- the same, however it is drawn.
    local pairFile = nil
    if theme and showBadge and mainArt then
        local markArt
        if plainBadge and markBadge then
            markArt = SmallMarkArt(markBadge)
        elseif plainBadge then
            markArt = NS.IconThemes:GetTransformArt(routeBadge)
        elseif laterBadge then
            markArt = "lowSkill"
        else
            markArt = NS.IconThemes:GetUpgradeArt(GetUpgradeArrowKind(transmogInfo, allowMismatchedSpecUpgrades))
        end
        pairFile = theme.pair[mainArt] and theme.pair[mainArt][markArt]
    end
    caerdonButton.caerdonPairFile = pairFile
    mogStatus.caerdonBadgeActive = showBadge and not pairFile
    -- A theme's small arrow is one picture, with no ring of the game's around it.
    mogStatus.caerdonBadgePlain = plainBadge or laterBadge or (theme ~= nil and showBadge)
    caerdonButton.caerdonHasUpgradeBadge = showBadge and not plainBadge
    caerdonButton.caerdonHasRouteBadge = plainBadge and not markBadge
    -- Which small mark is on the icon, if one is: "readable", "sellable" or "auction" on the
    -- quest icon, "quest" on the star or the grey gear.
    caerdonButton.caerdonSmallMark = plainBadge and markBadge or nil
    if pairFile then
        mogStatus:SetTexture(pairFile)
    elseif plainBadge and markBadge then
        upgradeBadgeRing:SetTexture("")
        upgradeBadge:SetVertexColor(1, 1, 1)
        SetSmallMark(upgradeBadge, markBadge, theme)
    elseif plainBadge then
        upgradeBadgeRing:SetTexture("")
        upgradeBadge:SetTexCoord(0, 1, 0, 1)
        upgradeBadge:SetVertexColor(1, 1, 1)
        SetTransformIcon(upgradeBadge, routeBadge, theme, true)
    elseif laterBadge then
        upgradeBadgeRing:SetTexture("")
        upgradeBadge:SetVertexColor(1, 1, 1)
        SetLaterMark(upgradeBadge, theme, true)
    elseif showBadge and theme then
        upgradeBadgeRing:SetTexture("")
        upgradeBadge:SetTexCoord(0, 1, 0, 1)
        upgradeBadge:SetVertexColor(1, 1, 1)
        SetThemedUpgrade(upgradeBadge, theme, true, transmogInfo, allowMismatchedSpecUpgrades)
    elseif showBadge then
        upgradeBadgeRing:SetTexCoord((512 - 46 - 31) / 512, (512 - 31) / 512, 5 / 512, (5 + 46) / 512)
        upgradeBadgeRing:SetTexture("Interface\\HUD\\UIUnitFrameBoss2x")
        upgradeBadgeRing:SetVertexColor(0, 1, 1)
        upgradeBadge:SetTexCoord(-1 / 32, 33 / 32, -1 / 32, 33 / 32)
        upgradeBadge:SetTexture("Interface\\Buttons\\JumpUpArrow")
        ApplyUpgradeArrowColor(upgradeBadge, transmogInfo, allowMismatchedSpecUpgrades, 0.4, 1, 0.2)
    end

    if not upgradeDeltaShown and levelGain then
        -- Beside the badge of an upgrade to come the gain has the colour it has beside that
        -- mark as the icon.
        if laterBadge then
            ShowLevelGain(self, originalButton, caerdonButton, deltaAnchorFrame, levelGain, 0.9, 0.82, 0.1)
        else
            ShowLevelGain(self, originalButton, caerdonButton, deltaAnchorFrame, levelGain, 0.2, 1.0, 0.2)
        end
        upgradeDeltaShown = true
    end

    -- Show house XP bonus as a delta indicator for unowned housing items
    if not upgradeDeltaShown and upgradeDeltaText and housingInfo and
        housingInfo.firstAcquisitionBonus and housingInfo.firstAcquisitionBonus > 0 and
        (status == "own") then
        -- Gold for house XP
        ShowLevelGain(self, originalButton, caerdonButton, deltaAnchorFrame, housingInfo.firstAcquisitionBonus, 1, 0.82, 0)
        upgradeDeltaShown = true
    end

    local iconSize = self:GetStatusBaseSize(options)
    -- How much smaller an icon is that is not prominent: not at all where the toon stands at
    -- the place it is acted on.
    local minorShare = atHand and 1 or ICON_SIZE_DIFFERENTIAL

    if isProminent then
        mogStatusBackground:SetSize(iconSize, iconSize)
        mogStatus:SetSize(iconSize - iconBackgroundAdjustment, iconSize - iconBackgroundAdjustment)
    elseif ringedShare then
        -- A mark in the gold ring: the ring as large as the rings of the icons beside it, the
        -- mark a share of it, and so is the disc under the mark (the background).
        local ringSize = iconSize * minorShare * GOLD_RING_SHARE
        iconSize = ringSize * RING_DISC_SHARE
        iconBackgroundAdjustment = iconSize - ringSize * ringedShare
        mogStatusBackground:SetSize(iconSize, iconSize)
        mogStatus:SetSize(iconSize - iconBackgroundAdjustment, iconSize - iconBackgroundAdjustment)
    else
        iconSize = iconSize * minorShare
        mogStatusBackground:SetSize(iconSize, iconSize)
        mogStatus:SetSize(iconSize - iconBackgroundAdjustment, iconSize - iconBackgroundAdjustment)
    end

    -- The full size, for the clip-aware placement to shrink from and return to.
    mogStatus.caerdonBaseSize = iconSize - iconBackgroundAdjustment
    mogStatus.caerdonBaseBackgroundSize = iconSize

    -- options.roundStatusIcon, for a window with a light background (parchment): a ring icon's
    -- square holds a piece of its shadow, which is lost on a dark slot but shows there and turns
    -- with the animation. The icon is clipped to the ring; SetStatusIconPosition sizes the mask.
    -- A mark in the gold ring is cut to the ring, around the ring's middle, which need not
    -- be the mark's: the ring over it is what the mask is anchored to.
    SetRingOver(caerdonButton, mogStatusBackground, ringedShare ~= nil, theme and theme.ring or nil)
    local clipToRing = ringedShare ~= nil
    local ringMask = mogStatus.caerdonRingMask
    local wantRingMask = (clipToRing or (isRingIcon and options.roundStatusIcon)) and true or false
    mogStatus.caerdonMaskShare = clipToRing and RING_CUT / ringedShare or nil
    if wantRingMask and not ringMask then
        ringMask = caerdonButton:CreateMaskTexture()
        ringMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        ringMask:SetPoint("CENTER", mogStatus, "CENTER", 0, 0)
        mogStatus.caerdonRingMask = ringMask
    end
    if ringMask and wantRingMask then
        if clipToRing ~= (mogStatus.caerdonMaskOnRing or false) then
            ringMask:ClearAllPoints()
            ringMask:SetPoint("CENTER", clipToRing and mogStatusBackground.caerdonRingOver or mogStatus, "CENTER", 0, 0)
            mogStatus.caerdonMaskOnRing = clipToRing
        end
    end
    if ringMask and wantRingMask ~= (mogStatus.caerdonRingMaskOn or false) then
        if wantRingMask then
            mogStatus:AddMaskTexture(ringMask)
        else
            mogStatus:RemoveMaskTexture(ringMask)
        end
        mogStatus.caerdonRingMaskOn = wantRingMask
    end

    self:SetStatusIconPosition(mogStatus, originalButton, item, feature, locationInfo, options, status, bindingStatus)

    mogStatusBackground:SetAlpha(alpha)

    SetOwnAlpha(mogStatus, alpha, "alpha: drawn")
    mogStatus.assignedAlpha = alpha

    -- A status with no icon of its own (or one this window does not show) leaves the texture empty.
    local drawnTexture = (mogStatus.GetAtlas and mogStatus:GetAtlas()) or mogStatus:GetTexture()
    caerdonButton.caerdonHasIcon = (drawnTexture ~= nil and drawnTexture ~= "" and drawnTexture ~= 0 and alpha > 0) and
        true or false
    caerdonButton.caerdonHasGain = upgradeDeltaShown

    -- The badge is on screen with its icon. Where a host addon shows the icon later, the icon's
    -- OnShow brings the badge along.
    if upgradeBadge then
        local badgeShown = showBadge and not pairFile and mogStatus:IsShown() and true or false
        upgradeBadge:SetShown(badgeShown)
        upgradeBadgeRing:SetShown(badgeShown)
        upgradeBadge:SetAlpha(alpha)
        upgradeBadgeRing:SetAlpha(alpha)
    end

    if caerdonButton.searchOverlay then
        QueueSearchDim(caerdonButton)
    end

    if options.isFiltered then
        if options.filterColor then
            mogStatus:SetDesaturated(true)
            mogStatus:SetVertexColor(options.filterColor:GetRGB())
        else
            mogStatusBackground:SetAlpha(0.3)
            SetOwnAlpha(mogStatus, 0.3, "alpha: drawn dimmed, its item is filtered out")
        end
    else
        mogStatus:SetDesaturated(false)
    end

    if showAnim and CaerdonWardrobeConfig.Icon.EnableAnimation then
        if mogAnim and not mogAnim:IsPlaying() then
            mogAnim:Play()
        end
    else
        if mogAnim and mogAnim:IsPlaying() then
            mogAnim:Finish()
        end
    end
end

-- Text and the level gain ("+5") on one slot.
--
-- The level gain goes where it is put and stays there. Text on the same row moves clear of it,
-- away from the row's edge, but only when the two would really run into each other: BoE in the
-- bottom left and "+5" in the bottom right fit side by side and are left alone. This is the same
-- thing text does for a stack count, so a number in a corner always keeps its corner. (Until
-- 2026-11-14 it was the level gain that moved, above any text on the bottom edge, which left it
-- part-way up the slot when the player had asked for the corner.)
-- How far the level gain stays from any edge of the slot it is anchored to. It was 2, which
-- left the digits crammed against the edge once it sat in a corner by itself.
local LEVEL_GAIN_INSET = 4

-- The player's layout for the level gain; hand-fitted windows keep the bottom right. The fifth
-- value is the space from the slot's edge. On a slot smaller than a bag's (options.slotScale)
-- the number, that space and the player's nudge are smaller by as much.
local function GetLevelGainLayout(caerdonButton)
    local point, scale, nudgeX, nudgeY = "BOTTOMRIGHT", 1, 0, 0
    local layout = CaerdonWardrobeConfig.Icon.UpgradeDelta
    if layout and not caerdonButton.caerdonFixedLayout then
        point = layout.Position or point
        scale = PercentToScale(layout.Scale)
        nudgeX, nudgeY = tonumber(layout.OffsetX) or 0, tonumber(layout.OffsetY) or 0
    end
    local slotScale = caerdonButton.caerdonSlotScale or 1
    return point, scale * slotScale, nudgeX * slotScale, nudgeY * slotScale, LEVEL_GAIN_INSET * slotScale
end

local function RowOf(anchor)
    return (string.find(anchor, "TOP") and "TOP") or (string.find(anchor, "BOTTOM") and "BOTTOM") or "MIDDLE"
end

-- A string's width, in its own units, depends on the scale it is drawn at: letters are fitted to
-- whole pixels, so small text comes out wider for its size than large text. The layout editor's
-- large slot is a normal slot scaled up four times, where "BoE" measured about 19 units against
-- about 22 at normal size, and so it showed two parts fitting side by side that collide on a
-- real slot. A sample therefore measures its text on a string at normal scale instead.
local measureString
local function MeasureStringWidth(fontString, atNormalScale)
    if not atNormalScale then
        return fontString:GetStringWidth() or 0
    end
    if not measureString then
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetSize(1, 1)
        frame:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -100, 100) -- off screen
        frame:SetAlpha(0)
        measureString = frame:CreateFontString(nil, "ARTWORK")
    end
    local file, height, flags = fontString:GetFont()
    if not file then
        return fontString:GetStringWidth() or 0
    end
    measureString:SetFont(file, height, flags)
    measureString:SetText(fontString:GetText() or "")
    return measureString:GetStringWidth() or 0
end

-- Where something of this width ends up across the slot, as left and right edge from the
-- slot's left. offset is what SetPoint gets: positive to the right.
local function HorizontalSpan(anchor, width, offset, slotWidth)
    if string.find(anchor, "LEFT") then
        return offset, offset + width
    elseif string.find(anchor, "RIGHT") then
        return slotWidth - width + offset, slotWidth + offset
    end
    return (slotWidth - width) / 2 + offset, (slotWidth + width) / 2 + offset
end

-- How far from its row's edge text has to stay to clear a level gain on that row, or nil when
-- no level gain is showing there or the two do not meet sideways. On the middle row it is how
-- far up the text has to go.
local function GetLevelGainClearance(caerdonButton, slotWidth, textAnchor, textLeft, textRight, textHeight)
    local deltaText = caerdonButton.upgradeDeltaText
    if not (deltaText and deltaText:IsShown()) then
        return nil
    end
    local gain = deltaText:GetText()
    if not gain or gain == "" then
        return nil
    end

    local point, scale, nudgeX, nudgeY, edge = GetLevelGainLayout(caerdonButton)
    local row = RowOf(point)
    if row ~= RowOf(textAnchor) then
        return nil
    end

    local inset = (string.find(point, "RIGHT") and -edge) or
        (string.find(point, "LEFT") and edge) or 0
    local gainWidth = MeasureStringWidth(deltaText, caerdonButton.caerdonSample) * scale
    local gainLeft, gainRight = HorizontalSpan(point, gainWidth, inset + nudgeX, slotWidth)
    if textRight <= gainLeft + 1 or textLeft >= gainRight - 1 then
        return nil -- side by side, with a pixel to spare
    end

    local _, fontHeight = deltaText:GetFont()
    local height = (fontHeight or 12) * scale
    if row == "BOTTOM" then
        return edge + nudgeY + height + 1
    elseif row == "TOP" then
        return edge - nudgeY + height + 1
    end
    return (height + textHeight) / 2 + 1
end

function CaerdonWardrobeMixin:UpdateUpgradeDeltaPosition(originalButton)
    if not originalButton then return end
    local caerdonButton = self:GetCaerdonButton(originalButton)
    if not caerdonButton then return end

    local deltaText = caerdonButton.upgradeDeltaText
    if caerdonButton.caerdonHostPlacesParts then
        -- The host addon anchors and shows it; only its size is the player's setting here.
        if deltaText then
            local _, hostScale = GetLevelGainLayout(caerdonButton)
            deltaText:SetScale(hostScale)
        end
        return
    end
    if not (deltaText and deltaText:IsShown()) then
        return
    end

    local anchorFrame = caerdonButton.upgradeDeltaAnchor or originalButton
    if not anchorFrame then
        anchorFrame = originalButton
    end
    local fitted = caerdonButton.caerdonLevelGainAnchor
    if fitted then
        local _, fittedScale = GetLevelGainLayout(caerdonButton)
        deltaText:ClearAllPoints()
        deltaText:SetScale(fittedScale)
        deltaText:SetPoint(fitted.point, anchorFrame, fitted.point, (fitted.x or 0) / fittedScale, (fitted.y or 0) / fittedScale)
        return
    end
    -- The same space from every edge it touches; none along an axis it is centered on.
    local point, scale, nudgeX, nudgeY, edge = GetLevelGainLayout(caerdonButton)
    local xOffset = (string.find(point, "RIGHT") and -edge) or
        (string.find(point, "LEFT") and edge) or 0
    local yOffset = (string.find(point, "BOTTOM") and edge) or
        (string.find(point, "TOP") and -edge) or 0

    deltaText:ClearAllPoints()
    deltaText:SetScale(scale)
    -- Offsets of a scaled region are in its own units; keep them the same size on screen.
    deltaText:SetPoint(point, anchorFrame, point, (xOffset + nudgeX) / scale, (yOffset + nudgeY) / scale)
end

function CaerdonWardrobeMixin:SetItemButtonBindType(button, item, feature, locationInfo, options, mogStatus,
                                                    bindingStatus, displayInfo)
    local caerdonButton = self:GetCaerdonButton(button)

    local bindsOnText = caerdonButton and caerdonButton.bindsOnText
    if bindsOnText then
        bindsOnText:SetText("")
    end
    if caerdonButton then
        caerdonButton.caerdonHasText = false
    end

    if not feature or not bindingStatus then return end

    if not displayInfo then
        displayInfo = feature:GetDisplayInfoInternal(button, item, feature, locationInfo, options, mogStatus,
            bindingStatus)
    end

    if not displayInfo.bindingStatus.shouldShow then
        return
    end

    local bindingText = ""
    if IsGearSetStatus(bindingStatus, item) then -- is gear set
        if CaerdonWardrobeConfig.Binding.ShowGearSets then
            bindingText = "|cFFFFFFFF" .. bindingStatus .. "|r"
        end
    else
        if mogStatus == "own" then
            if bindingStatus == L["BoA"] then
                local color = BAG_ITEM_QUALITY_COLORS[Enum.ItemQuality.Heirloom]
                bindsOnText:SetTextColor(color.r, color.g, color.b, 1)
                bindingText = bindingStatus
            elseif bindingStatus then
                bindingText = "|cFF00FF00" .. bindingStatus .. "|r"
            end
        elseif mogStatus == "other" then
            bindingText = "|cFFFF0000" .. bindingStatus .. "|r"
        elseif mogStatus == "collected" then
            if bindingStatus == L["BoA"] then
                local color = BAG_ITEM_QUALITY_COLORS[Enum.ItemQuality.Heirloom]
                bindsOnText:SetTextColor(color.r, color.g, color.b, 1)
                bindingText = bindingStatus
            elseif bindingStatus == L["BoE"] or bindingStatus == L["WuE"] then
                bindingText = "|cFF00FF00" .. bindingStatus .. "|r"
            else
                bindingText = bindingStatus
            end
        else
            if bindingStatus == L["BoA"] then
                local color = BAG_ITEM_QUALITY_COLORS[Enum.ItemQuality.Heirloom]
                bindsOnText:SetTextColor(color.r, color.g, color.b, 1)
                bindingText = bindingStatus
            elseif bindingStatus then
                bindingText = "|cFF00FF00" .. bindingStatus .. "|r"
            end
        end
    end

    bindsOnText:SetText(bindingText)
    bindsOnText:SetJustifyV("BOTTOM")
    if caerdonButton then
        caerdonButton.bindingTextMovedFor = nil
    end

    if caerdonButton then
        caerdonButton.caerdonHasText = bindingText ~= ""
    end

    if options and options.hostPlacesParts then
        -- The host addon anchors the text and shows it; here it only gets its size. Measured on a
        -- string of its own, because measuring in place would mean taking its anchors away.
        local _, hostUserScale = GetTextLayout(options, IsGearSetStatus(bindingStatus, item))
        local hostScale = (options.bindingScale or 1) * (tonumber(options.slotScale) or 1) * hostUserScale
        local _, hostFontHeight = bindsOnText:GetFont()
        local hostWidth = math.min(MeasureStringWidth(bindsOnText, true) + 1, button:GetWidth() / hostScale)
        bindsOnText:SetSize(hostWidth, hostFontHeight or bindsOnText:GetStringHeight() or 0)
        bindsOnText:SetScale(hostScale)
        if caerdonButton then
            self:UpdateUpgradeDeltaPosition(button)
        end
        return
    end

    -- Measure text and resize accordingly
    bindsOnText:ClearAllPoints()
    bindsOnText:SetScale(1) -- Reset scale before measuring so GetStringWidth is accurate
    bindsOnText:SetSize(0, 0)
    bindsOnText:SetPoint("LEFT")
    bindsOnText:SetPoint("RIGHT")

    local newWidth = MeasureStringWidth(bindsOnText, options and options.sample)
    if newWidth > button:GetWidth() then
        newWidth = button:GetWidth()
    end
    local _, fontHeight = bindsOnText:GetFont()
    local newHeight = fontHeight or bindsOnText:GetStringHeight() or bindsOnText:GetHeight()

    -- When bindingScale < 1, the font string needs extra logical width to prevent
    -- text truncation after SetScale shrinks the effective render area.
    local isGearSet = IsGearSetStatus(bindingStatus, item)
    local bindingPosition, userScale, nudgeX, nudgeY, handFitted = GetTextLayout(options, isGearSet)
    -- On a slot smaller than a bag's (options.slotScale) the text is smaller by as much, and so
    -- are its space from the edge, which follows the window's own scale, and the player's nudge.
    local slotScale = tonumber(options.slotScale) or 1
    local bindingScale = (options.bindingScale or 1) * slotScale * userScale
    local scaledWidth = (bindingScale < 1) and (newWidth / bindingScale) or newWidth
    if bindingScale > 1 then
        -- Enlarged text: what it covers on screen still has to fit the button.
        scaledWidth = math.min(newWidth, button:GetWidth() / bindingScale)
    end

    bindsOnText:ClearAllPoints()
    bindsOnText:SetSize(scaledWidth, newHeight)

    local xOffset = 1
    if options.bindingOffsetX ~= nil then
        xOffset = options.bindingOffsetX
    end

    -- Space from the top or bottom edge. None in the middle row, where there is no edge and the
    -- text should line up with a level gain beside it; it used to sit 2 higher there. Hand-fitted
    -- windows keep the 2, which their look was tuned with.
    local yOffset = 2
    if not handFitted and RowOf(bindingPosition) == "MIDDLE" then
        yOffset = 0
    end
    if options.bindingOffsetY ~= nil then
        yOffset = options.bindingOffsetY
    end

    local hasCount = (button.count and button.count > 1) or options.hasCount

    if string.find(bindingPosition, "BOTTOM") then
        bindsOnText:SetJustifyV("BOTTOM")
    elseif string.find(bindingPosition, "TOP") then
        bindsOnText:SetJustifyV("TOP")
    else
        bindsOnText:SetJustifyV("MIDDLE")
    end

    -- Text the player put on a side sits against that side. A hand-fitted window keeps it centered
    -- in its box, the way its offsets were tuned.
    if not handFitted and string.find(bindingPosition, "LEFT") then
        bindsOnText:SetJustifyH("LEFT")
    elseif not handFitted and string.find(bindingPosition, "RIGHT") then
        bindsOnText:SetJustifyH("RIGHT")
    else
        bindsOnText:SetJustifyH("CENTER")
    end

    if string.find(bindingPosition, "BOTTOM") then
        if hasCount then
            yOffset = options.itemCountOffset or 15
        else
            yOffset = yOffset - 2
        end
    end

    if string.find(bindingPosition, "TOP") then
        yOffset = yOffset * -1
    end

    if string.find(bindingPosition, "RIGHT") then
        xOffset = xOffset * -1
    end

    -- Offsets of a scaled font string are in its own units. Keep the usual spacing the same on
    -- screen whatever size the player picked, then add the player's nudge.
    if userScale ~= 1 then
        xOffset = xOffset / userScale
        yOffset = yOffset / userScale
    end
    xOffset = xOffset + nudgeX * slotScale / bindingScale
    yOffset = yOffset + nudgeY * slotScale / bindingScale

    -- A level gain on the same row keeps its place and the text moves clear of it, the way it
    -- already sits above a stack count. Hand-fitted windows stay as they were tuned. What moved
    -- the text is noted on the overlay, for the layout editor to explain.
    local movedFor = (hasCount and string.find(bindingPosition, "BOTTOM")) and "count" or nil
    if not handFitted and caerdonButton then
        local slotWidth = ((options and options.relativeFrame) or button):GetWidth()
        local textLeft, textRight = HorizontalSpan(bindingPosition, math.min(newWidth * bindingScale, slotWidth),
            xOffset * bindingScale, slotWidth)
        local clearance = GetLevelGainClearance(caerdonButton, slotWidth, bindingPosition, textLeft, textRight,
            newHeight * bindingScale)
        if clearance then
            local row = RowOf(bindingPosition)
            local onScreen = yOffset * bindingScale
            if row == "BOTTOM" then
                if onScreen < clearance then
                    onScreen = clearance
                    movedFor = "gain"
                end
            elseif row == "TOP" then
                if onScreen > -clearance then
                    onScreen = -clearance
                    movedFor = "gain"
                end
            else
                -- From the middle there are two ways out; take the one away from the status icon.
                local iconAnchor = GetIconLayout(options)
                onScreen = onScreen + ((RowOf(iconAnchor) == "TOP") and -clearance or clearance)
                movedFor = "gain"
            end
            yOffset = onScreen / bindingScale
        end
    end
    if caerdonButton then
        caerdonButton.bindingTextMovedFor = movedFor
    end

    if options and options.relativeFrame then
        bindsOnText:SetPoint(bindingPosition, options.relativeFrame, bindingPosition, xOffset, yOffset)
    else
        bindsOnText:SetPoint(bindingPosition, xOffset, yOffset)
    end

    if bindingScale ~= 1 then
        bindsOnText:SetScale(bindingScale)
    end

    if caerdonButton then
        self:UpdateUpgradeDeltaPosition(button)
    end
end

-- How often a window has asked for each button or cleared it. A window's item that is still
-- loading (WhenItemLoaded, Decorate) is drawn only if the window said nothing about its button
-- in the meantime.
local askSerials = setmetatable({}, { __mode = "k" })

local function NextAskSerial(button)
    local serial = (askSerials[button] or 0) + 1
    askSerials[button] = serial
    return serial
end

-- The core's own word about a button is not its window's. Asking again for what a button was
-- last asked for (a refresh, a retry, a draw that was owed) and clearing what the queue could
-- not draw say nothing new about what the button shows, so a wait of the window's for the
-- button stays its own: the item it waits for is still the one the row shows.
local function AskAsCore(self, button, item, feature, locationInfo, options)
    local serial = button and askSerials[button]
    self:UpdateButton(button, item, feature, locationInfo, options)
    if button then
        askSerials[button] = serial
    end
end

local function ClearAsCore(self, button, why)
    local serial = button and askSerials[button]
    self:ClearButton(button, why)
    if button then
        askSerials[button] = serial
    end
end

-- How often one request is tried again while its tooltip still says "Retrieving item information".
local NOT_READY_MAX_RETRIES = 10
-- How long the requests that were not ready wait to be tried again where nothing says sooner.
local NOT_READY_RETRY_SECONDS = 1.0
-- And how long after the data a verdict was put off for has come (RetryWhenLoaded): long
-- enough for the items asked for together to arrive together, short enough not to be seen.
local NOT_READY_SOON_SECONDS = 0.05

-- Asks again for the buttons whose verdict was not ready.
-- early: the data a verdict was put off for has come. Such a try is not counted against the
-- limit: the limit is for a tooltip that never loads, and a verdict that waits for several
-- items in turn (the worn gear, then a set's piece) is tried once for each.
-- keys: what has come (wait key -> true): the buttons that wait for one of these alone, and
-- the others go on waiting. Without it every button that waits.
--
-- What comes is matched to what waits for it (author decision): each verdict that is put off
-- says what for (the status's third value: a tooltip's instance, a set piece's item, the
-- client's word on a copy, the compared gear), and the client's event names the same thing.
-- Asking every waiting button at each arrival was work for nothing, a window's sixty for one
-- item's data, and it made one kind of wait short by another kind's arrivals, which hid for
-- weeks that tooltips were waited for by the clock alone.
function CaerdonWardrobeMixin:RunNotReadyRetries(early, keys)
    local pending = self.pendingTooltipRetries
    if not pending then
        return
    end
    if keys then
        local matched
        for key, info in pairs(pending) do
            if info.waitsFor and keys[info.waitsFor] then
                matched = matched or {}
                matched[key] = info
            end
        end
        if not matched then
            return
        end
        for key in pairs(matched) do
            pending[key] = nil
        end
        pending = matched
    else
        self.pendingTooltipRetries = nil
        -- Every button that waits is asked anew, and one whose tooltip is still not there says
        -- so again with the instance it then has: the ones awaited are done with.
        if self.awaitedTooltips then
            self.awaitedTooltips = nil
            self:UnregisterEvent("TOOLTIP_DATA_UPDATE")
        end
    end
    for key, info in pairs(pending) do
        -- Only while the button still shows this item: the same key can stand for
        -- another item by now (the next vendor page), and running the old request
        -- again would clear that item's icon.
        local itemID = not info.item:IsItemEmpty() and info.item:GetItemID() or nil
        if self:GetButtonLocationKey(info.button) == info.expectedKey and
            (itemID == nil or self:GetButtonItemID(info.button) == itemID) then
            -- Tells UpdateButton this is the same request again, not a new one.
            local retryState = GetButtonState(info.button)
            if retryState then
                retryState.retryingNotReady = true
                if early and retryState.notReadyRetries and retryState.notReadyRetries > 0 then
                    retryState.notReadyRetries = retryState.notReadyRetries - 1
                end
            end
            AskAsCore(self, info.button, info.item, info.feature, info.locationInfo, info.options)
        end
    end
end

-- What a verdict was put off for has come: the buttons that wait for it are asked again in a
-- moment, and not after the second the timer would take. key: what it is, as the status named
-- it ("item:255423", "tooltip:163957", "conversion:<guid>", "gear"). Called by whoever asked
-- the client for it, when it came. With no key, every waiting button (RetryNotReadySoon).
function CaerdonWardrobeMixin:RetryWaitingFor(key)
    if not key then
        return self:RetryNotReadySoon()
    end
    self.keysCome = self.keysCome or {}
    self.keysCome[key] = true
    if self.keyedRetrySoon then
        return
    end
    self.keyedRetrySoon = true
    C_Timer.After(NOT_READY_SOON_SECONDS, function()
        self.keyedRetrySoon = nil
        local keys = self.keysCome
        self.keysCome = nil
        if keys then
            self:RunNotReadyRetries(true, keys)
        end
    end)
end

-- Every button that waits is asked again in a moment: for an arrival that names nothing to
-- match (a tooltip update with no instance), and for a caller that has no key to give.
function CaerdonWardrobeMixin:RetryNotReadySoon()
    if self.notReadySoon then
        return
    end
    self.notReadySoon = true
    C_Timer.After(NOT_READY_SOON_SECONDS, function()
        self.notReadySoon = nil
        if self.tooltipRetryTimer then
            self.tooltipRetryTimer:Cancel()
            self.tooltipRetryTimer = nil
        end
        self:RunNotReadyRetries(true)
    end)
end

-- A verdict was put off for this item's data, which has been asked for: when the client has
-- it, the buttons that wait for it are asked again. key: what those buttons' verdicts said
-- they wait for (RetryWaitingFor); without one, every waiting button. The event is listened
-- to only while something is waited for: it comes for every item anybody loads.
function CaerdonWardrobeMixin:RetryWhenLoaded(itemID, key)
    if not itemID then
        return
    end
    if not self.awaitedItemData then
        self.awaitedItemData = {}
    end
    if next(self.awaitedItemData) == nil then
        self:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    end
    self.awaitedItemData[itemID] = key or true
end

function CaerdonWardrobeMixin:ITEM_DATA_LOAD_RESULT(itemID)
    local awaited = self.awaitedItemData
    local key = awaited and awaited[itemID]
    if not key then
        return
    end
    awaited[itemID] = nil
    if next(awaited) == nil then
        self:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    end
    -- Loaded or refused, the verdict that waited can be made now.
    self:RetryWaitingFor(key ~= true and key or nil)
end

-- A verdict was put off for a tooltip the client is still looking something up for
-- ("Retrieving item information"). The client says when such a lookup is through, by the
-- tooltip's instance (TOOLTIP_DATA_UPDATE: "a sparse or cache lookup has resolved"; with no
-- instance, any): the buttons that wait are then asked again in a moment, and not after the
-- timer's second. The same in both clients (Blizzard's own tooltips fill themselves again by
-- it, GameTooltipDataMixin:OnEvent). Listened to only while a tooltip is waited for.
-- Before, such a button was asked again early only where something else had data coming (a
-- worn piece, the Catalyst's set piece), and once the Catalyst's answers were kept nothing
-- had: a bank's sixty buttons then waited 1.2 s on average where it had been 0.4 to 0.6
-- (retail 12.1.5.70961).
function CaerdonWardrobeMixin:RetryWhenTooltipComes(dataInstanceID)
    if not dataInstanceID then
        return
    end
    if not self.awaitedTooltips then
        self.awaitedTooltips = {}
        self:RegisterEvent("TOOLTIP_DATA_UPDATE")
    end
    self.awaitedTooltips[dataInstanceID] = true
end

function CaerdonWardrobeMixin:TOOLTIP_DATA_UPDATE(dataInstanceID)
    local awaited = self.awaitedTooltips
    if not awaited then
        return
    end
    if dataInstanceID == nil then
        -- It names no tooltip: any may be the one, so every waiting button is asked.
        Counters:NoteTooltipUpdate("unnamed")
        self:RetryNotReadySoon()
        return
    end
    if not awaited[dataInstanceID] then
        Counters:NoteTooltipUpdate("other")
        return
    end
    Counters:NoteTooltipUpdate("waitedFor")
    awaited[dataInstanceID] = nil
    if next(awaited) == nil then
        self.awaitedTooltips = nil
        self:UnregisterEvent("TOOLTIP_DATA_UPDATE")
    end
    -- The button whose tooltip this is, and no other.
    self:RetryWaitingFor("tooltip:" .. dataInstanceID)
end

-- The key a button is filed under while a request for it is being worked on: the feature's name
-- plus the bag slot, or the key the feature passed. nil when the feature passed none. UpdateButton
-- stores it on the button and the retry compares against it, so both must build it here.
local function GetRequestKey(item, feature, locationInfo)
    if item:HasItemLocationBankOrBags() then
        local bag, slot = item:GetItemLocation():GetBagAndSlot()
        return format("%s-bag%d-slot%d", feature:GetName(), bag, slot)
    end
    local locationKey = locationInfo.locationKey
    if not locationKey then
        return nil
    end
    return format("%s-%s", feature:GetName(), locationKey)
end

function CaerdonWardrobeMixin:ProcessItem(button, item, feature, locationInfo, options)
    local mogStatus = nil
    local bindingStatus = nil
    local bindingResult = nil

    if not options then
        options = {}
    end

    -- The transmog info comes with the status: it is the table the verdict was made from, kept
    -- with it, so a draw never computes it again.
    local isReady, transmogInfo, smallMark
    isReady, mogStatus, bindingStatus, bindingResult, transmogInfo, smallMark = item:GetCaerdonStatus(feature,
        locationInfo)
    if not isReady then
        -- Tooltip data shows "Retrieving item information". Instead of
        -- polling through the queue, stash the item and let a single
        -- deferred timer batch-retry all pending items once.
        local locationKey = GetRequestKey(item, feature, locationInfo)

        -- Counted per button. It used to be kept in the caller's options table, which a window
        -- shares between its buttons (and some integrations keep for the whole session), so the
        -- limit was used up by other items.
        local state = GetButtonState(button, true)
        local retries = ((state and state.notReadyRetries) or 0) + 1
        if state then
            state.notReadyRetries = retries
        end
        if state and locationKey and retries <= NOT_READY_MAX_RETRIES then
            self.pendingTooltipRetries = self.pendingTooltipRetries or {}
            -- Per button, like the queue (see UpdateButton).
            -- What the verdict waits for, where the status says (in the binding's place): a
            -- tooltip's instance as a number, anything else by its key.
            local waitsFor = (type(bindingStatus) == "number" and ("tooltip:" .. bindingStatus)) or
                (type(bindingStatus) == "string" and bindingStatus) or nil
            self.pendingTooltipRetries[button or locationKey] = {
                button = button,
                item = item,
                feature = feature,
                locationInfo = locationInfo,
                options = options,
                expectedKey = locationKey,
                waitsFor = waitsFor,
            }
            -- Since when this button waits and for what (the status says, in the status's
            -- place), for the counters: the draw says how long it was.
            state.notReadySince = state.notReadySince or GetTime()
            state.notReadyWhy = state.notReadyWhy or (type(mogStatus) == "string" and mogStatus) or "something it does not name"
            -- A tooltip that is not there yet comes with its instance in the binding's place.
            if mogStatus == "its tooltip" and type(bindingStatus) == "number" then
                self:RetryWhenTooltipComes(bindingStatus)
            end
            if not self.tooltipRetryTimer then
                self.tooltipRetryTimer = C_Timer.NewTimer(NOT_READY_RETRY_SECONDS, function()
                    self.tooltipRetryTimer = nil
                    self:RunNotReadyRetries(false)
                end)
            end
        end
        return
    end

    do
        local state = GetButtonState(button)
        if state and state.notReadySince then
            Counters:NoteLateDraw(GetTime() - state.notReadySince, state.notReadyWhy)
            state.notReadySince, state.notReadyWhy = nil, nil
        end
    end

    -- A window that offers items shows some looks otherwise than the verdict has them (the
    -- feature's statusRules). Per window, so it is done here and not kept with the verdict.
    if feature then
        mogStatus = feature:ApplyStatusRules(item, mogStatus, smallMark, transmogInfo, bindingResult)
    end

    -- The status logic's own upgrade verdict, for the badge on an icon that is not the arrow.
    if transmogInfo and bindingResult then
        transmogInfo.upgradeStatus = bindingResult.upgradeStatus
    end

    if button then
        -- The window's display rules, asked for once and handed to both halves of the draw.
        -- With no status and no text neither half reads them.
        local displayInfo
        if feature and (mogStatus or bindingStatus) then
            displayInfo = feature:GetDisplayInfoInternal(button, item, feature, locationInfo, options, mogStatus,
                bindingStatus)
        end
        self:SetItemButtonStatus(button, item, feature, locationInfo, options, mogStatus, bindingStatus, transmogInfo,
            displayInfo, smallMark, bindingResult and bindingResult.keptIcon, bindingResult and bindingResult.keptLine)
        self:SetItemButtonMogStatusFilter(button, options.isFiltered)
        self:SetItemButtonBindType(button, item, feature, locationInfo, options, mogStatus, bindingStatus,
            displayInfo)
        self:SetButtonRefreshGeneration(button, self.refreshGeneration)
        self:WatchDrawnAlphas(button)
        if not milestones.firstDraw then
            Counters:Milestone("firstDraw")
        end

        -- For a feature that has to know when its button was drawn and what is on it (Baganator
        -- decides per corner which widget shows). An error there must not stop the other items.
        NoteOnRecord(button, "drawn", mogStatus or "no status")
        if feature and feature.OnButtonDrawn then
            Contained(feature.OnButtonDrawn, feature, button, item, locationInfo, options)
        end
        -- The same for a window another addon registered, told to the integration that knows
        -- it (NoteDrawsFor).
        if feature and feature.caerdonDrawnListener then
            Contained(feature.caerdonDrawnListener, button, item, locationInfo, options)
        end

        -- Debug only: remember what was drawn where, for the export's [Button Geometry] section.
        if CaerdonWardrobeConfig.Debug.Enabled and CaerdonButtonGeometry then
            CaerdonButtonGeometry:Note(feature, button, options, mogStatus, bindingStatus)
        end
    end
end

-- Whether the last draw left a status icon, a binding text (or gear set name) and a level gain
-- on the button.
function CaerdonWardrobeMixin:GetDrawnParts(originalButton)
    local caerdonButton = self:GetCaerdonButton(originalButton)
    if not caerdonButton then
        return false, false, false
    end
    -- The fourth: an upgrade is on it in any of its forms (the arrow or the mark of one to come
    -- as the icon, the arrow as the badge on another icon).
    return caerdonButton.caerdonHasIcon == true, caerdonButton.caerdonHasText == true,
        caerdonButton.caerdonHasGain == true,
        caerdonButton.caerdonHasUpgradeIcon == true or caerdonButton.caerdonHasUpgradeBadge == true
end

-- A window whose button is a frame laid on another addon's (a holder that addon attaches to its
-- tile, a frame of this addon's on a row) says which frame it stands on: the tooltip's owner is
-- that frame, and its parents do not lead to the button. Kept here and not on the other
-- addon's frame, by weak references: both frames are their windows'.
local buttonsOn = setmetatable({}, { __mode = "kv" })

function CaerdonWardrobeMixin:NoteButtonOn(frame, button)
    if type(frame) == "table" then
        buttonsOn[frame] = button
    end
end

-- For the Debug Frame: why a button's icon hangs over its corner or was moved inside its slot,
-- in the numbers the decision is made from (GetClipInsideScale). A list's least room stands
-- for the session, so the note says when each side's was seen and on what. nil where the
-- window does not ask for clip-aware placement.
function CaerdonWardrobeMixin:GetClipNote(button)
    local caerdonButton = self:GetCaerdonButton(button)
    local args = caerdonButton and caerdonButton.caerdonPositionArgs
    local options, icon = args and args.options, args and args.icon
    if not (options and icon and options.keepInsideWhenClipped) or options.fixedStatusPosition then
        return nil
    end

    local statusPosition = GetIconLayout(options)
    local baseSize = icon.caerdonBaseSize or icon:GetSize()
    local extent = math.max(baseSize, icon.caerdonBaseBackgroundSize or baseSize)
    local xOffset = options.statusOffsetX or (4 * baseSize / ICON_PROMINENT_SIZE)
    local parts = { format("%s, %.2f across and drawn %.2f, over the slot's edge by %.2f of which %.2f may be cut off",
        statusPosition, extent, (icon:GetSize()), extent / 2 - xOffset,
        math.max(0.5, extent * (tonumber(options.clipCutAllowed) or 0))) }

    local clipper = FindClippingParent(button)
    if not clipper then
        parts[#parts + 1] = "no frame above it cuts anything off"
        return table.concat(parts, "; ")
    end
    local depth, frame = 0, button
    while frame and frame ~= clipper do
        frame = frame:GetParent()
        depth = depth + 1
    end
    parts[#parts + 1] = format("cut off by a %s %d above its button (%s), which %s", clipper:GetObjectType(), depth,
        tostring(clipper.GetDebugName and clipper:GetDebugName() or "no name"),
        GetClipInsideScale(clipper, statusPosition, extent, xOffset, options.clipCutAllowed) and "moves it inside" or
        "leaves it over the corner")

    local scale = caerdonButton:GetEffectiveScale()
    local overlayLeft, overlayRight = GetScreenEdges(caerdonButton)
    local clipLeft, clipRight = GetScreenEdges(clipper)
    if overlayLeft and clipLeft and scale and scale > 0 then
        parts[#parts + 1] = format("room now %.2f left and %.2f right (slot %.2f wide, list %.2f wide, scale %.3f)",
            (overlayLeft - clipLeft) / scale, (clipRight - overlayRight) / scale, (overlayRight - overlayLeft) / scale,
            (clipRight - clipLeft) / scale, scale)
    else
        parts[#parts + 1] = "room now: not laid out"
    end

    local info = clipRoom[clipper]
    if not info then
        parts[#parts + 1] = "least room: never measured"
    else
        for _, side in ipairs({ "left", "right" }) do
            local seen = info[side .. "Seen"]
            parts[#parts + 1] = format("least room %s %s%s", side, info[side] and format("%.2f", info[side]) or "none",
                seen and format(" (%.0f s ago, slot %.2f wide, list %.2f wide, scale %.3f)", GetTime() - seen.at,
                    seen.slot, seen.list, seen.scale) or "")
        end
    end
    return table.concat(parts, "; ")
end

-- For the Debug Frame: a button's record as a line. `frame` is the button or a part of it, as
-- for GetAskedOf. nil for a frame nothing was ever said of.
function CaerdonWardrobeMixin:GetButtonRecord(frame)
    for _ = 1, 4 do
        if type(frame) ~= "table" then
            return nil
        end
        local record = buttonRecords[frame] or (buttonsOn[frame] and buttonRecords[buttonsOn[frame]])
        if record then
            local now, parts = GetTime(), {}
            local function Part(what, said, with)
                if record[what] then
                    parts[#parts + 1] = format("%s %d times, last %.1f s ago%s%s", said, record[what], now - record[what .. "At"],
                        record[what .. "Detail"] and format(with, tostring(record[what .. "Detail"])) or "",
                        record[what .. "By"] and (" by " .. tostring(record[what .. "By"])) or "")
                else
                    parts[#parts + 1] = said .. " never"
                end
            end
            Part("asked", "asked for", " with %s")
            Part("cleared", "cleared", " (%s)")
            Part("drawn", "drawn", " as %s")
            Part("dropped", "a request dropped undrawn", " (%s)")
            return table.concat(parts, "; ")
        end
        frame = type(frame.GetParent) == "function" and frame:GetParent() or nil
    end
    return nil
end

-- For the Debug Frame: where a button's request stands, and whether the icon's region can be
-- seen. A button with no icon has one of four reasons, which look the same on screen: its
-- request is still in the queue, it is held until its item's data is here (with every other
-- request of its window's that was unloaded in the same pass, until the last of them has
-- answered), it is owed a draw for when it comes on screen, or it was drawn and the region is
-- hidden or faded (a host addon shows and hides the icon itself).
function CaerdonWardrobeMixin:GetRequestNote(button, feature)
    local note
    local held = feature and self.featureProcessItems[feature]
    local request = held and held[button]
    if request then
        local count = 0
        for _ in pairs(held) do
            count = count + 1
        end
        note = format("held until its item's data is here, for %.0f s, %d of its window's held in all",
            GetTime() - (request.heldAt or GetTime()), count)
    elseif self.waitingToProcess[button] or self.processQueue[button] then
        note = "in the queue"
    else
        note = "none waiting"
    end
    local caerdonButton = self:GetCaerdonButton(button)
    if caerdonButton and caerdonButton.caerdonOwedTo then
        note = note .. ", owed a draw for when it is on screen"
    end
    local icon = caerdonButton and caerdonButton.mogStatus
    if icon then
        local now = GetTime()
        note = note .. format("; the icon's region: shown %s, on screen %s, alpha %.2f", icon:IsShown() and "yes" or "no",
            icon:IsVisible() and "yes" or "no", icon:GetAlpha() or 0)
        note = note .. format("; the client's silent changes of an alpha put back on this button: %d",
            caerdonButton.caerdonAlphaPutBack or 0)
        note = note .. format("; this addon last set its alpha to %s%s; others set it %d times%s",
            icon.caerdonAlphaOwn and format("%.2f", icon.caerdonAlphaOwn) or "nothing",
            icon.caerdonAlphaOwnAt and format(", %.1f s ago", now - icon.caerdonAlphaOwnAt) or "",
            icon.caerdonAlphaOther or 0,
            icon.caerdonAlphaOther and format(", last to %.2f, %.1f s ago, from %s", icon.caerdonAlphaOtherValue or 0,
                now - icon.caerdonAlphaOtherAt, tostring(icon.caerdonAlphaOtherBy)) or "")
        -- Daylight UI fades a mark in with an animation of its own on the region, kept there.
        local motion = rawget(icon, "__duiMotion")
        local fade = type(motion) == "table" and motion.fade or nil
        if type(fade) == "table" then
            local step = rawget(fade, "__alpha")
            note = note .. format("; Daylight UI's fade on it: playing %s, done %s, keeps its end %s, from %s to %s over %s s",
                tostring(fade.IsPlaying and fade:IsPlaying()), tostring(fade.IsDone and fade:IsDone()),
                tostring(fade.IsSetToFinalAlpha and fade:IsSetToFinalAlpha()),
                tostring(step and step.GetFromAlpha and step:GetFromAlpha()),
                tostring(step and step.GetToAlpha and step:GetToAlpha()),
                tostring(step and step.GetDuration and step:GetDuration()))
        else
            note = note .. "; no fade of Daylight UI's on it"
        end
        local log = icon.caerdonLog
        if log then
            local parts = {}
            for step = 1, ICON_LOG_SIZE do
                local entry = log[(log.at + step - 1) % ICON_LOG_SIZE + 1]
                if entry and entry.what then
                    parts[#parts + 1] = format("%.2f s ago %s%s%s", now - entry.time, entry.what,
                        entry.value and format(" %.2f", entry.value) or "", entry.by and (" [" .. entry.by .. "]") or "")
                end
            end
            note = note .. "; its last changes, oldest first: " .. table.concat(parts, " | ")
        end
    end
    return note
end

-- For the Debug Frame: what a button was last asked to show, and what is on it now. `frame` is
-- the button or a part of it (a tooltip's owner is often a cell of a row), so its parents are
-- asked too, a few levels up. Returns the item the window gave, with what it passed beside the
-- link (item.extraData: an auction row's item level, a set entry's source), a line for the
-- export, and one on where its icon was placed in a list that cuts icons off (GetClipNote).
-- nil for a frame no window asked for.
function CaerdonWardrobeMixin:GetAskedOf(frame)
    for _ = 1, 4 do
        if type(frame) ~= "table" then
            return nil
        end
        -- The button is the frame itself, or one that stands on it (NoteButtonOn).
        local button = frame
        local state = GetButtonState(button)
        local asked = state and state.asked
        if not asked and buttonsOn[frame] then
            button = buttonsOn[frame]
            state = GetButtonState(button)
            asked = state and state.asked
        end
        if asked then
            local hasIcon, hasText, hasGain = self:GetDrawnParts(button)
            local caerdonButton = self:GetCaerdonButton(button)
            local feature = asked.feature
            -- The note is for the export alone: one that fails leaves the rest of it.
            local noted, placed = pcall(self.GetClipNote, self, button)
            local _, requestNote = pcall(self.GetRequestNote, self, button, feature)
            return asked.item, format("asked for by %s; on it now: icon %s, upgrade badge %s, small mark %s%s, level gain %s, text %s; its request: %s",
                tostring(feature and feature.GetName and feature:GetName() or "a window"),
                hasIcon and "yes" or "no",
                caerdonButton and caerdonButton.caerdonHasUpgradeBadge and "yes" or "no",
                caerdonButton and caerdonButton.caerdonSmallMark or "none",
                caerdonButton and caerdonButton.caerdonPairFile and " (one picture with the icon)" or "",
                hasGain and "yes" or "no", hasText and "yes" or "no", tostring(requestNote)),
                noted and placed or (not noted and "not known: " .. tostring(placed)) or nil
        end
        frame = type(frame.GetParent) == "function" and frame:GetParent() or nil
    end
    return nil
end

-- A window another addon registers with this one hands its own placement with each of its
-- requests (Daylight UI's bags: a corner and a size of their own, whatever the player's layout
-- says). An integration of this addon's that knows that window can answer for its placement:
-- answer(button, item, locationInfo, options) is asked at every request made for the window's
-- feature, and what it returns is what the button is drawn with; nil leaves the window's
-- options. The request that is remembered holds the answer, so at a refresh the function is
-- handed what it answered before and has to know it from the window's own. An answer that
-- raises an error is reported and the request goes on with the window's options: the caller is
-- the other addon's code.
local optionsAnswers = {}

function CaerdonWardrobeMixin:AnswerOptionsFor(featureName, answer)
    optionsAnswers[featureName] = answer
    local feature = availableFeatures[featureName]
    if feature then
        feature.caerdonOptionsAnswer = answer
    end
end

-- The same integration can be told of each draw made for that window's feature, as a feature
-- of this addon's is by its OnButtonDrawn: listener(button, item, locationInfo, options),
-- after the button is drawn, with what is on it to be had from GetDrawnParts. Kept beside the
-- answers, under a key no feature's name is.
function CaerdonWardrobeMixin:NoteDrawsFor(featureName, listener)
    optionsAnswers[featureName .. "\0drawn"] = listener
    local feature = availableFeatures[featureName]
    if feature then
        feature.caerdonDrawnListener = listener
    end
end

function CaerdonWardrobeMixin:RegisterFeature(mixin)
    local instance = CreateFromMixins(CaerdonWardrobeFeatureMixin, mixin)
    local name = instance:GetName()
    if not availableFeatures[name] then
        availableFeatures[name] = instance
        instance.caerdonOptionsAnswer = optionsAnswers[name]
        instance.caerdonDrawnListener = optionsAnswers[name .. "\0drawn"]
    else
        error(format("Caerdon Wardrobe: Feature name collision: %s already exists", name))
    end
end

function CaerdonWardrobeMixin:GetRegisteredFeatures()
    return availableFeatures
end

function CaerdonWardrobeMixin:GetFeature(name)
    return registeredFeatures[name] or availableFeatures[name]
end

-- A draw owed to a button that is not on screen.
--
-- For a window that does not ask for its buttons again when it comes on screen (BetterBags'
-- bags: an unchanged button is not drawn again when its bag opens). Such a window's Refresh()
-- cannot simply skip what nobody sees, and asking for it anyway makes every full refresh cost
-- the whole closed bag. So it hands the button over here: the icon drawn before stays, and
-- feature:OnButtonOnScreen(context) is called once when the button next comes on screen, from
-- where the feature asks for it. The overlay is a shown child of the button, so the client
-- runs its OnShow whenever the button comes on screen, whichever parent was hidden.
--
-- A request or a clear for the button in between settles the debt. The script is only set
-- while something is owed, so a window that opens with nothing owed runs no code here.
local function SettleOwedDraw(caerdonButton)
    caerdonButton.caerdonOwedTo, caerdonButton.caerdonOwedContext = nil, nil
    caerdonButton:SetScript("OnShow", nil)
end

local function PayOwedDraw(caerdonButton)
    local feature, context = caerdonButton.caerdonOwedTo, caerdonButton.caerdonOwedContext
    SettleOwedDraw(caerdonButton)
    if feature then
        Contained(feature.OnButtonOnScreen, feature, context)
    end
end

-- Returns false when nothing was noted, and the caller asks for the button as usual: it is on
-- screen after all, or it has never been asked for and so has no overlay to tell of its coming.
function CaerdonWardrobeMixin:AskWhenOnScreen(button, feature, context)
    local caerdonButton = self:GetCaerdonButton(button)
    if not caerdonButton or caerdonButton:IsVisible() then
        return false
    end
    caerdonButton.caerdonOwedTo, caerdonButton.caerdonOwedContext = feature, context
    caerdonButton:SetScript("OnShow", PayOwedDraw)
    return true
end

-- why: for the button's record in the export; a window's own clear needs none.
function CaerdonWardrobeMixin:ClearButton(button, why)
    if button then
        NextAskSerial(button)
        NoteOnRecord(button, "cleared", why or "its window cleared it")
    end
    local caerdonButton = self:GetCaerdonButton(button)
    if caerdonButton then
        if caerdonButton.caerdonOwedTo then
            SettleOwedDraw(caerdonButton)
        end
        -- Nothing is shown on it now, so there is nothing to ask for again (AskAgain).
        ForgetRequest(button)

        -- Every list of requests is kept by button (see UpdateButton), so nothing is searched.
        self.waitingToProcess[button] = nil
        self.processQueue[button] = nil
        for _, items in pairs(self.featureProcessItems) do
            items[button] = nil
        end

        self:SetItemButtonStatus(button)
        self:SetItemButtonBindType(button)
    end
end

-- One button asked for again as it was last asked for, when that was `feature`'s doing.
-- Returns whether it was.
function CaerdonWardrobeMixin:AskAgainFor(button, feature)
    local state = GetButtonState(button)
    local asked = state and state.asked
    if not asked or asked.feature ~= feature then
        return false
    end
    AskAsCore(self, button, asked.item, feature, asked.locationInfo, asked.options)
    return true
end

local function AskButtonAgain(self, button, feature)
    if not self:AskWhenOnScreen(button, feature, button) then
        self:AskAgainFor(button, feature)
    end
end

-- The Refresh() of a window that has none of its own (CaerdonWardrobeFeatureMixin:Refresh):
-- every button the window last asked for is asked for again, with the item, the place and the
-- options it gave. A window asks for a button whenever what the button shows changes and
-- clears it when it shows nothing, so what is remembered is what is on the button.
--
-- A button that is not on screen keeps its icon and is owed the draw for when it is
-- (AskWhenOnScreen): a window that is shown again as it was need not ask for its buttons
-- again, and the core cannot tell which do. One that does ask replaces the request before it
-- is drawn, so that is still one draw.
function CaerdonWardrobeMixin:AskAgain(feature)
    local asked = askedByFeature[feature]
    if not asked or next(asked) == nil then
        return
    end
    -- A request can clear its button and remember it anew, which must not happen to a table
    -- that is being walked.
    local buttons = {}
    for button in pairs(asked) do
        buttons[#buttons + 1] = button
    end
    for index = 1, #buttons do
        Contained(AskButtonAgain, self, buttons[index], feature)
    end
end

-- Every button that shows one of these statuses is asked for again as it was last asked for:
-- for a change in how a status is drawn that leaves every verdict as it was (the place the
-- toon is at, NS.Place). Nothing is judged again: the draws are from the verdicts in hand. A
-- button that is not on screen is owed its draw, as after a refresh. Returns how many buttons
-- it was.
--   statuses   { [status] = true }
--   moving     also every button of an item in the bags or the bank whose icon moves: at a
--              place those stand still
function CaerdonWardrobeMixin:AskAgainShowing(statuses, moving)
    local found = {}
    for feature, asked in pairs(askedByFeature) do
        for button, request in pairs(asked) do
            local caerdonButton = self:GetCaerdonButton(button)
            local drawn = caerdonButton and caerdonButton.caerdonDrawnStatus
            local wanted = drawn ~= nil and statuses[drawn]
            if not wanted and moving and drawn ~= nil and STATUS_ICONS[drawn] and STATUS_ICONS[drawn].motion then
                local item = request.item
                wanted = item ~= nil and item.HasItemLocationBankOrBags ~= nil and item:HasItemLocationBankOrBags()
            end
            if wanted then
                found[#found + 1] = button
                found[#found + 1] = feature
            end
        end
    end
    for index = 1, #found, 2 do
        Contained(AskButtonAgain, self, found[index], found[index + 1])
    end
    return #found / 2
end

-- Every button of a copy in one of these slots of the bags or the bank is asked for again as
-- it was last asked for: for a change in how a copy is drawn that leaves every verdict as it
-- was (the best upgrade, CaerdonBestUpgrades.lua). Nothing is judged again. Returns how many
-- buttons it was.
--   slots   { ["bag:slot"] = true }
--   why     for the counters, what changed
function CaerdonWardrobeMixin:AskAgainAtSlots(slots, why)
    local found = {}
    for feature, asked in pairs(askedByFeature) do
        for button, request in pairs(asked) do
            local item = request.item
            if item and item.HasItemLocationBankOrBags and item:HasItemLocationBankOrBags() then
                local bag, slot = item:GetItemLocation():GetBagAndSlot()
                if slots[tostring(bag) .. ":" .. tostring(slot)] then
                    found[#found + 1] = button
                    found[#found + 1] = feature
                end
            end
        end
    end
    if CaerdonCounters.on and why then CaerdonCounters:Mark("asked again: " .. why) end
    for index = 1, #found, 2 do
        Contained(AskButtonAgain, self, found[index], found[index + 1])
    end
    return #found / 2
end

function CaerdonWardrobeMixin:CancelPending(feature)
    for queueKey, request in pairs(self.waitingToProcess) do
        if request.feature == feature then
            self.waitingToProcess[queueKey] = nil
        end
    end
    for queueKey, request in pairs(self.processQueue) do
        if request.feature == feature then
            self.processQueue[queueKey] = nil
        end
    end
    if self.featureProcessContinuables[feature] then
        self.featureProcessContinuables[feature]:Cancel()
    end
    self.featureProcessItems[feature] = nil
end

function CaerdonWardrobeMixin:UpdateButton(button, item, feature, locationInfo, options)
    local answer = feature and feature.caerdonOptionsAnswer
    if answer then
        local ok, answered = Contained(answer, button, item, locationInfo, options)
        if ok and answered ~= nil then
            options = answered
        end
    end
    if button then
        NextAskSerial(button)
    end
    local caerdonButton, createdNew = self:SetupCaerdonButton(button, item, feature, locationInfo, options)

    -- Whatever was owed to the button (AskWhenOnScreen) is asked for now.
    if caerdonButton and caerdonButton.caerdonOwedTo then
        SettleOwedDraw(caerdonButton)
    end

    -- A new request gets its own set of "not ready yet" retries; a retry keeps counting.
    local retryState = GetButtonState(button)
    if retryState then
        if retryState.retryingNotReady then
            retryState.retryingNotReady = nil
        else
            retryState.notReadyRetries = nil
            retryState.notReadySince, retryState.notReadyWhy = nil, nil
        end
    end

    local askedBy = feature and feature.GetName and feature:GetName() or nil
    if item == nil then
        NoteOnRecord(button, "asked", "nothing", askedBy)
        self:ClearButton(button, "asked for with nothing to show")
        return
    elseif item:IsItemEmpty() and item:GetCaerdonItemType() == CaerdonItemType.Empty then
        NoteOnRecord(button, "asked", "an item the client says is not there", askedBy)
        self:ClearButton(button, "asked for with an item the client says is not there")
        return
    end
    NoteOnRecord(button, "asked", item:IsItemEmpty() and "an item with no item ID" or ("item " .. tostring(item:GetItemID())), askedBy)

    if createdNew then
        self:SetItemButtonStatus(button, item, feature, locationInfo, options, "waiting", nil, nil)
    end

    local locationKey = GetRequestKey(item, feature, locationInfo)

    if locationKey then -- a request with no place of its own is not queued
        self:SetButtonLocationKey(button, locationKey)

        if not item:IsItemEmpty() then
            local itemID = item:GetItemID()
            if self:GetButtonItemID(button) ~= itemID then
                self:SetButtonItemID(button, itemID)
                self:ClearButton(button, "asked for with another item than it showed (the request follows)")
            end
        end

        -- One pending request per button, not per location. Two buttons of a feature can show
        -- the same slot (BetterBags' food and drink bar beside its bag), and kept per location
        -- the later request replaced the earlier one, whose button was then not drawn.
        -- A window often asks for a button more than once before it is drawn; the request that
        -- is still waiting is the one that gets the new answer.
        local queueKey = button or locationKey
        local request = self.waitingToProcess[queueKey]
        if not request then
            request = {}
            self.waitingToProcess[queueKey] = request
        end
        request.button, request.item, request.feature = button, item, feature
        request.locationInfo, request.options, request.locationKey = locationInfo, options, locationKey
        if button then
            RememberRequest(button, item, feature, locationInfo, options)
        end
        if not milestones.firstRequest then
            Counters:Milestone("firstRequest")
        end

        self:WakeQueue()

        return
    end
end

-- `callback` once `item` has its data: at once where it has, when it comes where it has not.
-- For a window that does more with the answer than ask for one button (a row that is two of
-- the core's buttons, something of its own that goes with the ask); a window with one button
-- to ask for uses Decorate.
--
-- The wait belongs to `button` (the row, where the row is more than one button) as it was when
-- the window asked: an answer that comes after the window asked for the button again or
-- cleared it is dropped. A window that waited itself and then asked drew a row's old item over
-- what the row had come to show (a vendor's page turned while its items loaded).
--
-- An item can answer more than once: a piece of equipment does at once and again when the
-- other items of its look have loaded (LoadSources), and the later answer asks with those
-- there. Every answer of one wait is its own, so what the callback itself says about the
-- button does not end the wait; what the window says does. An answer that comes late runs
-- contained.
function CaerdonWardrobeMixin:WhenItemLoaded(button, item, callback)
    if item:IsItemDataCached() then
        callback()
        return
    end

    local serial = NextAskSerial(button)
    item:ContinueOnItemLoad(function()
        if askSerials[button] == serial then
            Contained(callback)
            serial = askSerials[button]
        end
    end)
end

-- One button of a window, from what the window has for it: an item link, an item ID, an item
-- the window made itself (CaerdonItem), or nothing, which clears the button. Returns the item.
--
-- The item's data is waited for here, before the button is asked for (UpdateButton), as
-- WhenItemLoaded waits: a row that was cleared or asked for again while its item loaded is not
-- drawn by the answer that comes late.
function CaerdonWardrobeMixin:Decorate(feature, button, source, locationInfo, options)
    local item = source
    if type(source) == "string" then
        item = CaerdonItem:CreateFromItemLink(source)
    elseif type(source) == "number" then
        item = CaerdonItem:CreateFromItemID(source)
    end
    if not item then
        self:ClearButton(button, "its window handed over nothing to show")
        return nil
    end

    if item:IsItemDataCached() then
        self:UpdateButton(button, item, feature, locationInfo, options)
        return item
    end

    self:WhenItemLoaded(button, item, function()
        self:UpdateButton(button, item, feature, locationInfo, options)
    end)
    return item
end

-- How long one frame's pass over the queue may take, in seconds. The queue used to draw twenty
-- items a frame whatever they cost: where a draw is cheap (a status already worked out) that
-- spread a window over more frames than it needed, and where it is dear (a first look at a bag
-- of equipment) twenty were a frame of 35 ms and more. One item is always drawn, however long
-- it takes.
local QUEUE_FRAME_BUDGET = 0.008

-- Starts the queue's passes when it was idle. The first pass is in a later frame than the
-- request, never the same one: a window asks for its buttons from inside its own update, and
-- what it does to them after that call is then done. GetTime() is the frame's time, the same
-- for every call in a frame.
function CaerdonWardrobeMixin:WakeQueue()
    if not self:GetScript("OnUpdate") then
        self.queueWokenAt = GetTime()
        self:SetScript("OnUpdate", self.OnUpdate)
    end
end

-- Whether nothing is asked for that has not been drawn: nothing in the queue, nothing waiting
-- for an item to load or for its tooltip.
function CaerdonWardrobeMixin:IsQueueIdle()
    if next(self.waitingToProcess) ~= nil or next(self.processQueue) ~= nil then
        return false
    end
    if self.pendingTooltipRetries and next(self.pendingTooltipRetries) ~= nil then
        return false
    end
    for _, items in pairs(self.featureProcessItems) do
        if next(items) ~= nil then
            return false
        end
    end
    return true
end

-- The draw of one queued item. An error in it costs this button its icon (none is better than
-- a stale one) and the rest of the batch goes on.
function CaerdonWardrobeMixin:ProcessQueuedItem(button, item, feature, locationInfo, options)
    if not Contained(self.ProcessItem, self, button, item, feature, locationInfo, options) then
        Counters:Unwound()
        Contained(ClearAsCore, self, button, "its draw raised an error")
    end
end

-- One request off the queue: drawn, set aside until its item has loaded, or dropped.
function CaerdonWardrobeMixin:ProcessRequest(queueKey, request)
    local button, item, feature = request.button, request.item, request.feature
    local locationInfo = request.locationInfo

    -- The button has since been asked for another place, or was given up (ClearButtonState).
    -- Whatever was asked last stands: this request is not drawn, and it clears nothing either,
    -- since a newer request for the button may be waiting.
    if self:GetButtonLocationKey(button) ~= request.locationKey then
        NoteOnRecord(button, "dropped", "asked for another place since, or given up")
        return
    end
    if not feature:IsSameItem(button, item, locationInfo) then
        ClearAsCore(self, button, "its window said the button shows another item by now")
        return
    end

    -- An empty item is a battle pet or the like: nothing to load.
    if item:IsItemEmpty() or item:IsItemDataCached() then
        self:ProcessQueuedItem(button, item, feature, locationInfo, request.options)
        return
    end

    -- Its data has to come from the client first. A feature's items wait together in one
    -- container, which DrainQueue sends off once the batch is through.
    local container = self.featureProcessContinuables[feature]
    if not container then
        container = ContinuableContainer:Create()
        self.featureProcessContinuables[feature] = container
    end
    -- The container asks the client for the item here; the counters file the question under
    -- the feature.
    Counters.requester = feature:GetName()
    container:AddContinuable(item)
    Counters.requester = nil
    local items = self.featureProcessItems[feature]
    if not items then
        items = {}
        self.featureProcessItems[feature] = items
    end
    -- For the export (GetRequestNote): since when it is held.
    request.heldAt = request.heldAt or GetTime()
    items[queueKey] = request
end

-- One frame's work on the queue, until the time is up. Returns true when nothing is left to
-- draw (items still loading are not the queue's: they wake it when they arrive).
function CaerdonWardrobeMixin:DrainQueue(deadline)
    -- What was asked for before a batch is started is that batch. A request made while it is
    -- worked on (a draw that makes its window ask again, an item that came back unloaded)
    -- waits for the next batch, a frame later at the earliest, so nothing can keep one pass
    -- going in circles.
    local queue = self.processQueue
    if next(queue) == nil then
        queue = self.waitingToProcess
        self.waitingToProcess = self.processQueue
        self.processQueue = queue
    end

    local queueKey, request = next(queue)
    while queueKey ~= nil do
        queue[queueKey] = nil
        self:ProcessRequest(queueKey, request)
        if GetTimePreciseSec() >= deadline then
            break
        end
        queueKey, request = next(queue)
    end
    if next(queue) ~= nil then
        return false
    end

    -- The batch is through: what it found unloaded is asked for now. The requests come back
    -- through waitingToProcess, so they are picked up whenever the answer arrives.
    for feature, container in pairs(self.featureProcessContinuables) do
        self.featureProcessContinuables[feature] = nil
        container:ContinueOnLoad(function()
            local items = self.featureProcessItems[feature]
            if items then
                self.featureProcessItems[feature] = nil
                for itemKey, itemRequest in pairs(items) do
                    -- A newer request for the same button stands: this one is the older.
                    if self.waitingToProcess[itemKey] == nil then
                        self.waitingToProcess[itemKey] = itemRequest
                    end
                end
                self:WakeQueue()
            end
        end)
    end

    return next(self.waitingToProcess) == nil
end

function CaerdonWardrobeMixin:OnEvent(event, ...)
    -- For the counters: a full refresh asked for from inside a handler is this event's.
    local outerEvent = Counters.event
    Counters.event = event

    local handler = self[event]
    if (handler) then
        handler(self, ...)
    end

    local handlers = eventFeatureHandlers[event]
    if handlers then
        for i = 1, #handlers do
            local entry = handlers[i]
            Contained(entry.handler, entry.instance, ...)
        end
    end

    Counters.event = outerEvent
end

function CaerdonWardrobeMixin:OnUpdate()
    -- Pause processing during combat to avoid tainting Blizzard's secure
    -- frame operations (GetWidth, etc.) which cause errors in 12.0.1+.
    if InCombatLockdown() then
        return
    end

    -- Not in the frame the work arrived in (see WakeQueue).
    if self.queueWokenAt == GetTime() then
        return
    end
    self.queueWokenAt = nil

    if Counters.on then
        Counters:BeginPass()
    end
    local finished = self:DrainQueue(GetTimePreciseSec() + QUEUE_FRAME_BUDGET)
    if Counters.on then
        Counters:EndPass(finished)
    end

    if finished then
        -- Nothing to process - unregister until new work arrives
        self:SetScript("OnUpdate", nil)
        if milestones.firstDraw and not milestones.queueIdle then
            Counters:Milestone("queueIdle")
        end
    end
end

-- The spec being played and the loot spec chosen (0: the played one), which pick the toon's own
-- Pawn scale and the gear an upgrade is matched with. nil, nil on a client without specs.
local function ReadSpec()
    local specIndex = CaerdonAPI:GetPlayerSpecializationIndex()
    if not specIndex then
        return nil, nil
    end
    return specIndex, CaerdonAPI:GetLootSpecializationID() or 0
end

function CaerdonWardrobeMixin:PLAYER_ENTERING_WORLD()
    -- Noted here so that the first change of either in a session is seen as one.
    if self.knownSpecIndex == nil then
        self.knownSpecIndex, self.knownLootSpec = ReadSpec()
    end
end

function CaerdonWardrobeMixin:PLAYER_LOGOUT()
end

function CaerdonWardrobeMixin:VARIABLES_LOADED()
end

-- A window's addon is loaded on demand, and another addon can have loaded it before this
-- one's features begin: a feature that waits for its ADDON_LOADED alone then never hooks.
-- `callback` runs at once where the addon is loaded and once when it is otherwise, as the
-- feature's method, and contained like its other handlers.
function CaerdonWardrobeMixin:WhenAddOnLoaded(addonName, feature, callback)
    EventUtil.ContinueOnAddOnLoaded(addonName, function()
        Contained(callback, feature, addonName)
    end)
end

function CaerdonWardrobeMixin:ADDON_LOADED(name)
    if name == ADDON_NAME then
        local name, instance
        for name, instance in pairs(availableFeatures) do
            registeredFeatures[name] = instance
            local startedAt, startedKB = Counters:BeginStart()
            local finished, instanceEvents = Contained(instance.Init, instance, self)
            Counters:EndStart(name, startedAt, startedKB)
            -- Read by the integration report: false for an Init that raised an error. Such a
            -- feature gets no events; the features after it start as usual.
            instance.initFinished = finished
            if finished and instanceEvents then
                for i = 1, #instanceEvents do
                    -- An event name, or { name, unit } for a unit event wanted for one unit only.
                    local eventName, unit = instanceEvents[i], nil
                    if type(eventName) == "table" then
                        eventName, unit = eventName[1], eventName[2]
                    end
                    if unit then
                        self:RegisterUnitEvent(eventName, unit)
                    else
                        self:RegisterEvent(eventName)
                    end
                    if not eventFeatureHandlers[eventName] then
                        eventFeatureHandlers[eventName] = {}
                    end
                    local handler = instance[eventName]
                    if handler then
                        eventFeatureHandlers[eventName][#eventFeatureHandlers[eventName] + 1] = {
                            instance = instance,
                            handler = handler,
                        }
                    end
                end
            end
        end
        -- elseif name == "TradeSkillMaster" then
        -- 	print("HOOKING TSM")
        -- 	hooksecurefunc (TSM.UI.AuctionScrollingTable, "_SetRowData", function (self, row, data)
        -- 		print("Row: " .. row:GetField("auctionId"))
        -- 	end)
    end
end

-- What a refresh can be about (`changed`). Every verdict is made again whatever it is; what is
-- kept is what a module holds behind its verdicts and can show does not follow from the thing
-- that changed (docs/dev-notes.md, Refresh). Each module says what it keeps where it is told
-- (its InvalidateCaches).
--   "worn":       what the toon wears, its equipment sets, whether item levels count as PVP's
--   "collection": something was learned: an appearance, a mount, a toy, a pet, a recipe
local REFRESH_ABOUT = { worn = true, collection = true }
-- Several refreshes put off by a fight that were not about the same thing.
local ABOUT_EVERYTHING = "everything"

-- Every verdict is thrown away and every window asked to draw again. `reason` is the refresh's
-- name in the counters ("skills", "quests") and `detail` what changed, in words; without a
-- reason it is filed under the event the frame is handling, or the line that asked. `changed`
-- is one of REFRESH_ABOUT's names, from a caller that knows nothing else has changed; without
-- it anything may have, and nothing is kept.
function CaerdonWardrobeMixin:RefreshItems(reason, detail, changed)
    if not REFRESH_ABOUT[changed] then
        changed = nil
    end
    Counters:NoteRefresh(type(reason) == "string" and reason or nil, type(detail) == "string" and detail or nil, changed)

    if self.refreshTimer then
        self.refreshTimer:Cancel()
    end

    -- Invalidate cached status results since game state has changed
    CaerdonItem:InvalidateStatusCache()
    CaerdonEquipment:InvalidateCaches(changed)
    CaerdonQuestItems:InvalidateCaches(changed)
    CaerdonQuestPiles:InvalidateCaches()
    CaerdonItemRules:InvalidateCaches()
    CaerdonSellList:InvalidateCaches()
    CaerdonMailList:InvalidateCaches()
    CaerdonCrates:InvalidateCaches()
    CaerdonFoodDrink:InvalidateCaches()
    CaerdonProfessionTools:InvalidateCaches()
    CaerdonBagSlots:InvalidateCaches()
    CaerdonWeaponSkills:InvalidateCaches()
    CaerdonBestUpgrades:InvalidateCaches()
    CaerdonIngredients:InvalidateCaches(changed)
    CaerdonAuctionValue:InvalidateCaches()
    self.refreshGeneration = self.refreshGeneration + 1
    self.lastRefreshTime = GetTime()

    -- Defer the actual feature refresh during combat to avoid tainting
    -- Blizzard's secure frame operations. The cache invalidation above
    -- still happens immediately so stale data is cleared.
    if InCombatLockdown() then
        -- What the refresh after the fight is about: what this one was, unless another that
        -- was put off before it was about something else.
        local pending, about = self.refreshPendingAfterCombat, changed or ABOUT_EVERYTHING
        self.refreshPendingAfterCombat = (pending == nil or pending == about) and about or ABOUT_EVERYTHING
        return
    end

    -- A tenth of a second, started over by every refresh: the events of one change come in a
    -- run (a quest turned in with three looks is four), and the windows draw once for it.
    self.refreshTimer = C_Timer.NewTimer(0.1, function()
        Counters:NoteRedraw()
        local name, instance
        for name, instance in pairs(registeredFeatures) do
            Contained(instance.Refresh, instance)
        end
        -- A feature registered after the features were started is another addon's own (its
        -- addon loads after this one). It was never started, so its Refresh() is not this
        -- list's to call: the core asks again for the buttons it asked for, as for a window
        -- with no Refresh() of its own, which leaves a button that is not on screen for when
        -- it is.
        for name, instance in pairs(availableFeatures) do
            if not registeredFeatures[name] then
                Contained(CaerdonWardrobeFeatureMixin.Refresh, instance)
            end
        end
    end, 1)
end

-- Talent points were spent, reset or swapped. Only a change of the leading talent tree matters
-- (it picks which Pawn scales count as the toon's own), so the icons are refreshed only then.
-- Retail has no talent tree groups: there it is the specialization that picks the scales, and
-- the loot spec that says which gear is the toon's. Both are compared with what was last noted
-- (at the world's arrival, or else at the first of these events).
function CaerdonWardrobeMixin:OnTalentsChanged()
    if self.talentChangeTimer then
        return
    end

    self.talentChangeTimer = C_Timer.NewTimer(0.5, function()
        self.talentChangeTimer = nil
        local before = CaerdonAPI:GetPrimaryTalentTree()
        CaerdonAPI:InvalidateTalentTrees()
        local after = CaerdonAPI:GetPrimaryTalentTree()
        local specBefore, lootBefore = self.knownSpecIndex, self.knownLootSpec
        local specAfter, lootAfter = ReadSpec()
        self.knownSpecIndex, self.knownLootSpec = specAfter, lootAfter
        if before ~= after then
            self:RefreshItems("talents", ("leading tree: %s -> %s"):format(tostring(before), tostring(after)))
        elseif specBefore ~= nil and specBefore ~= specAfter then
            self:RefreshItems("talents", ("specialization: %s -> %s"):format(tostring(specBefore), tostring(specAfter)))
        elseif specBefore ~= nil and lootBefore ~= lootAfter then
            self:RefreshItems("loot spec", ("loot specialization: %s -> %s"):format(tostring(lootBefore), tostring(lootAfter)))
        end
    end)
end

function CaerdonWardrobeMixin:OnEquipPendingItem()
    -- TODO: Bit of a hack... wait a bit and then update...
    --       Need to figure out a better way.  Otherwise,
    --		 you end up with BoE markers on things you've put on.
    C_Timer.After(1, function() self:RefreshItems("equip pending", nil, "worn") end)
end

-- Session log of the transmog collection events this frame received (oldest first).
-- Surfaced by the Debug Frame "Copy Details" export so "which events fired when that
-- appearance was learned, and did we refresh afterwards" can be answered from a paste.
local TRANSMOG_EVENT_LOG_MAX = 25
local transmogEventLog = {}

local function LogTransmogEvent(event, ...)
    local argCount = select("#", ...)
    local args = {}
    for index = 1, argCount do
        args[index] = tostring((select(index, ...)))
    end

    transmogEventLog[#transmogEventLog + 1] = {
        time = GetTime(),
        event = event,
        args = table.concat(args, ", "),
    }
    if #transmogEventLog > TRANSMOG_EVENT_LOG_MAX then
        table.remove(transmogEventLog, 1)
    end
end

-- Returns the event log (entries: time, event, args) and the GetTime() of the last RefreshItems.
function CaerdonWardrobeMixin:GetTransmogEventLog()
    return transmogEventLog, self.lastRefreshTime
end

-- The four collection events also tell the equipment code that what is collected changed, so the
-- refresh keeps nothing it was told about a source before (CaerdonEquipment:InvalidateCaches).
-- Like every refresh about something learned, they leave the quest module what it holds.
function CaerdonWardrobeMixin:TRANSMOG_COLLECTION_UPDATED(...)
    LogTransmogEvent("TRANSMOG_COLLECTION_UPDATED", ...)
    CaerdonEquipment:NoteCollectionChanged()
    self:RefreshItems(nil, nil, "collection")
end

function CaerdonWardrobeMixin:TRANSMOG_COLLECTION_SOURCE_ADDED(...)
    LogTransmogEvent("TRANSMOG_COLLECTION_SOURCE_ADDED", ...)
    CaerdonEquipment:NoteCollectionChanged()
    self:RefreshItems(nil, nil, "collection")
end

function CaerdonWardrobeMixin:TRANSMOG_COLLECTION_SOURCE_REMOVED(...)
    LogTransmogEvent("TRANSMOG_COLLECTION_SOURCE_REMOVED", ...)
    CaerdonEquipment:NoteCollectionChanged()
    self:RefreshItems(nil, nil, "collection")
end

function CaerdonWardrobeMixin:TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED(...)
    LogTransmogEvent("TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED", ...)
    CaerdonEquipment:NoteCollectionChanged()
    self:RefreshItems(nil, nil, "collection")
end

-- A piece put on or taken off, a set saved or changed: the worn gear and the sets are read
-- again, and what the client said about the sources of a look stands. A piece that is learned
-- by being put on sends a collection event of its own.
function CaerdonWardrobeMixin:EQUIPMENT_SETS_CHANGED()
    self:RefreshItems(nil, nil, "worn")
end

function CaerdonWardrobeMixin:PLAYER_EQUIPMENT_CHANGED()
    self:RefreshItems(nil, nil, "worn")
end

function CaerdonWardrobeMixin:EQUIPMENT_SWAP_FINISHED(succeeded, setID)
    -- The set the player chose, for the equipment code's "which set is being worn".
    CaerdonEquipment:NoteGearSetPutOn(succeeded, setID)
    self:RefreshItems(nil, nil, "worn")
end

function CaerdonWardrobeMixin:UPDATE_EXPANSION_LEVEL()
    -- Can change while logged in!
    self:RefreshItems()
end

function CaerdonWardrobeMixin:NEW_RECIPE_LEARNED()
    self:RefreshItems(nil, nil, "collection")
end

-- A spell was learned. Only one that a kept verdict rests on is a reason to judge again: the
-- star on a second copy of the book or rune that taught it. The event comes for every spell a
-- toon gains.
function CaerdonWardrobeMixin:LEARNED_SPELL_IN_SKILL_LINE(spellID)
    if CaerdonItem:IsTaughtSpellJudged(spellID) then
        self:RefreshItems("spell learned", tostring(spellID))
    end
end

function CaerdonWardrobeMixin:PLAYER_REGEN_ENABLED()
    -- Combat ended: process any deferred refresh. The queue's passes go on by themselves.
    local pending = self.refreshPendingAfterCombat
    if pending then
        self.refreshPendingAfterCombat = nil
        self:RefreshItems("after combat", nil, pending ~= ABOUT_EVERYTHING and pending or nil)
    end
end

function CaerdonWardrobeMixin:NEW_MOUNT_ADDED()
    self:RefreshItems(nil, nil, "collection")
end

function CaerdonWardrobeMixin:NEW_TOY_ADDED()
    self:RefreshItems(nil, nil, "collection")
end

function CaerdonWardrobeMixin:NEW_PET_ADDED()
    self:RefreshItems(nil, nil, "collection")
end
