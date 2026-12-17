local ADDON_NAME, NS = ...

local addonName = "DaylightUI"

-- Daylight UI (WoW Forever) has windows of its own in the place of several of the game's. The
-- features here attach through its public API (DaylightUI.API, its API.md), which is promised
-- to keep working within a major version; with another one they stay quiet. Where the API has
-- no word of a window, a feature hooks a function of Daylight UI's own through that API, which
-- the API allows and makes no promise for (AttachAndNote): the auction house's Sell page.
local function GetAPI()
    local API = DaylightUI.API
    if type(API) == "table" and API.major == 1 then
        return API
    end
end

-- A function of Daylight UI's own, hooked through its API (API.For(addon).Hook, which its API
-- allows and does not promise the functions for). Daylight UI runs the hook contained, under
-- the name given to API.For, and refuses a table that is not its own. That it took the hook is
-- noted as a hook point of its own (`label`), so a Daylight UI that refuses it reads as a
-- missing hook point in the integration report and raises no error: it hands back a handle
-- where it took it, and the function in the table is another one after the first hook.
local function AttachAndNote(feature, attach, owner, key, label, fn)
    local before = owner[key]
    local handle = attach(owner, key, fn)
    local inPlace = owner[key]
    local attached = type(handle) == "table" or inPlace ~= before
    feature:NoteHookPoint(label, { attached = attached and inPlace or nil }, "attached")
    return attached
end

-- An icon of Daylight UI's is a bag slot in miniature: a row's or a line's is 28 across, a
-- tile's 34, against a bag slot's 37. The status icon is sized to it (GetSlotStatusSize) and the
-- texts with it (GetSlotScale), so the player's layout holds there as it does in the bags; with
-- the texts at a bag slot's size the level gain lay across the star on a row and "BoE" across
-- the icon on a line (both seen in the Forever client). A list cuts off what hangs over its
-- edge, so the icon moves inside where there is no room. `sized` is the frame or the texture
-- whose size is the icon's, `madeSize` the size Daylight UI made the icon with, for one that is
-- not laid out yet.
--
-- Daylight UI's pages put an icon 4.5 to 5 from the edge of their list (5 measured on a line
-- of the profession list), which is what the status icon hangs over a corner by, give or take
-- one: 4.5 on a line, 5.5 at its full size on a tile. A tenth of the icon may be cut off
-- there before it moves inside, where it is a fifth smaller and lies on the item: it then
-- hangs over its corner as the player's layout has it, and still moves inside when the
-- player makes it much larger.
local ICON_CUT_ALLOWED = 0.1

local function GetIconOptions(sized, madeSize)
    local width, height = sized:GetSize()
    if (width or 0) < 1 or (height or 0) < 1 then
        width = tonumber(madeSize) or 0
        height = width
    end
    return {
        statusProminentSize = CaerdonWardrobe:GetSlotStatusSize(width, height),
        slotScale = CaerdonWardrobe:GetSlotScale(width, height),
        keepInsideWhenClipped = true,
        clipCutAllowed = ICON_CUT_ALLOWED,
    }
end

-- The size Daylight UI makes a line's icon with, for one that is not laid out yet.
local function GetLineIconSize()
    local parts = type(DaylightUI.Win) == "table" and DaylightUI.Win.Parts or nil
    return type(parts) == "table" and parts.LINE_ICON or nil
end

-- A line of a list: Daylight UI puts the line's spec on it.
local function IsLine(piece)
    return type(piece) == "table" and type(piece.lineSpec) == "table" and type(piece.icon) == "table"
end

-- A frame of Daylight UI's that its API hands no holder for (a line of the auction house's Sell
-- page) gets a frame of this addon's on it, over its icon: the button the core is asked for. Kept
-- per feature as `entries[frame] = { holder = that frame, key = what was last asked for it }`.
-- Daylight UI's frame owns the tooltip; the Debug Frame finds what was asked of it through the
-- note.
local function GetEntry(entries, frame)
    local entry = entries[frame]
    if not entry then
        local holder = CreateFrame("Frame", nil, frame)
        holder:SetAllPoints(frame.icon)
        entry = { holder = holder }
        entries[frame] = entry
        CaerdonWardrobe:NoteButtonOn(frame, holder)
    end
    return entry
end

-- Such a frame shows no item any more.
local function ReleaseEntry(entry)
    if entry and entry.key then
        entry.key = nil
        CaerdonWardrobe:ClearButton(entry.holder)
        -- Without the key, a request still on its way for this frame is dropped instead of
        -- drawn on a pooled one.
        CaerdonWardrobe:ClearButtonState(entry.holder)
    end
end

-- Daylight UI shows a vendor's goods on tiles of its own, in its NPC window, and holds the
-- game's MerchantFrame aside while it does: the Merchant feature's icons land on buttons
-- nobody sees. This feature decorates Daylight UI's tiles instead, by the vendor's rules:
--   * API.On("FrameStyled", ...) comes for each tile on show after every fill of the shelf
--     (a vendor opened, a search, money or the bags changed), API.On("FrameRemoved", ...) when
--     a tile is hidden or the window closes. Tiles are pooled.
--   * API.ShopItem(tile) says what a tile holds: the tab ("buy" or "buyback"), the game's
--     index there, and the item's link.
--   * API.Attach(tile) is a plain frame of Daylight UI's over the tile, for another addon to
--     draw on: the overlay is made on that, never on the tile. API.GetPart(tile, "icon") is
--     the tile's icon, which the overlay is laid over.
-- A vendor window that stands in for Daylight UI's own hands its tiles over the same way.
local VendorMixin = {}

-- Tiles on show: [tile] = what was last asked for it (its tab, index, link and whether it has
-- a count) and whether it is a sample's. With no link it is asked for whatever it holds: the
-- game had none yet, or a refresh forgot it. Weak keys: the tiles are Daylight UI's.
local shownTiles = setmetatable({}, { __mode = "k" })

function VendorMixin:GetName()
    return "DaylightUIVendor"
end

-- The vendor's own rules, asked of its feature so the two cannot drift apart.
function VendorMixin:GetStatusRules()
    local merchant = CaerdonWardrobe:GetFeature("Merchant")
    return merchant and merchant:GetStatusRules()
end

-- Its display rules go by whether a copy is carried, so they are asked for at each draw. The
-- vendor has no GetDisplayInfo; one it gained would have to be passed on here as well.
function VendorMixin:GetDisplayRules(...)
    local merchant = CaerdonWardrobe:GetFeature("Merchant")
    return merchant and merchant:GetDisplayRules(...)
end

VendorMixin.integration = {
    addon = addonName,
    hookPoints = {
        "DaylightUI.API.On", "DaylightUI.API.ShopItem", "DaylightUI.API.Attach", "DaylightUI.API.GetPart",
    },
}

function VendorMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    local found = self:NoteHookPoint("DaylightUI.API.On", API, "On")
    found = self:NoteHookPoint("DaylightUI.API.ShopItem", API, "ShopItem") and found
    found = self:NoteHookPoint("DaylightUI.API.Attach", API, "Attach") and found
    found = self:NoteHookPoint("DaylightUI.API.GetPart", API, "GetPart") and found
    if not found then
        return
    end
    self.API = API

    -- Daylight UI runs a listener contained and names its owner where it raises an error.
    API.On("FrameStyled", function(kind, tile, _, isSample)
        if kind == "shoptile" then
            self:UpdateTile(tile, isSample)
        end
    end, ADDON_NAME)
    API.On("FrameRemoved", function(kind, tile)
        if kind == "shoptile" then
            self:ReleaseTile(tile)
        end
    end, ADDON_NAME)

    -- The learnable icons are hidden while a copy sits in the bags (the vendor's rules).
    return { "BAG_UPDATE_DELAYED" }
end

function VendorMixin:BAG_UPDATE_DELAYED()
    self:Refresh()
end

-- Whether the tile shows a count on its icon, which the binding text then sits above. A
-- sample tile (Daylight UI's options preview) is no vendor's, so the game is not asked.
local function HasCount(tab, index, isSample)
    if isSample then
        return false
    end
    local count
    if tab == "buyback" then
        count = select(4, GetBuybackItemInfo(index))
    else
        local info = C_MerchantFrame.GetItemInfo(index)
        count = info and info.stackCount
    end
    return (tonumber(count) or 0) > 1
end

-- A bag slot in miniature, over the tile's icon (GetIconOptions).
local function GetTileOptions(icon, hasCount)
    local options = GetIconOptions(icon)
    options.relativeFrame = icon
    options.hasCount = hasCount
    return options
end

function VendorMixin:UpdateTile(tile, isSample)
    local API = self.API
    local holder = API.Attach(tile)
    if not holder then
        return
    end

    local asked = shownTiles[tile]
    if not asked then
        asked = {}
        shownTiles[tile] = asked
    end
    asked.isSample = isSample and true or false

    local tab, index, _, link = API.ShopItem(tile)
    local icon = API.GetPart(tile, "icon")
    if not (tab and index and link and icon) then
        -- No link yet: Daylight UI fills the shelf again when the game has it.
        asked.link = nil
        CaerdonWardrobe:ClearButton(holder)
        return
    end

    -- A shelf is filled again whenever money or the bags change. What a tile was last asked
    -- for stands until it holds something else; Refresh() forgets it.
    local hasCount = HasCount(tab, index, isSample)
    if asked.link == link and asked.tab == tab and asked.index == index and asked.hasCount == hasCount then
        return
    end
    asked.tab, asked.index, asked.link, asked.hasCount = tab, index, link, hasCount
    -- The tile owns the tooltip; the Debug Frame finds what was asked of it through this.
    CaerdonWardrobe:NoteButtonOn(tile, holder)

    self:Decorate(holder, link, {
        locationKey = format("%s%s-%d", isSample and "sample-" or "", tab, index),
        slot = index,
        isBuyback = tab == "buyback",
        isSample = asked.isSample,
    }, GetTileOptions(icon, hasCount))
end

function VendorMixin:ReleaseTile(tile)
    if not shownTiles[tile] then
        return
    end
    shownTiles[tile] = nil
    local holder = self.API.Attach(tile)
    if holder then
        CaerdonWardrobe:ClearButton(holder)
        -- Without the key, a request still on its way for this tile is dropped instead of
        -- drawn on a pooled one.
        CaerdonWardrobe:ClearButtonState(holder)
    end
end

function VendorMixin:GetTooltipData(item, locationInfo)
    if locationInfo.isSample then
        return nil
    end
    if locationInfo.isBuyback then
        return C_TooltipInfo.GetBuybackItem(locationInfo.slot)
    end
    return C_TooltipInfo.GetMerchantItem(locationInfo.slot)
end

function VendorMixin:Refresh()
    CaerdonWardrobeFeatureMixin:Refresh(self)

    -- A tile is asked for again while it is on screen. One that is not is asked for at the
    -- shelf's next fill, which every showing of the shelf brings, so nothing is owed to it.
    for tile, asked in pairs(shownTiles) do
        asked.link = nil
        if tile:IsVisible() then
            self:UpdateTile(tile, asked.isSample)
        end
    end
end

-- Daylight UI's bag slots. Its Bags module asks this addon for a slot that holds an item
-- itself (a feature of its own named "Daylight UI", registered once both addons are loaded),
-- and shows and hides the status icon and the binding text as two widgets of its corners. For
-- a slot that holds nothing it asks for nothing: what else was on the slot, the level gain,
-- stayed there when the item left. This feature draws nothing; it clears such a slot.
--
-- A painter of "bagslot" (API.For(addon).Paint) is called after each fill of a slot, with what
-- the slot holds: a table whose item is nil for an empty slot. It is the API's one word of a
-- slot that has emptied, and it comes after Daylight UI's own ask for the slot.
--
-- Where the icon is in a slot is Daylight UI's own word: its Bags module pins the icon in the
-- top right corner of each slot, once, when it makes its widget for the slot, and asks for
-- every slot with options that say so (a fixed place, 16 across). The player can choose their
-- own layout there too (the layout editor's box, off unless ticked): this feature then
-- answers for the placement of that window's requests (CaerdonWardrobe:AnswerOptionsFor) with
-- a bag slot's own, and the core places the icon as it does in any other bag. With the box
-- off again the icon is pinned back where Daylight UI had it, which is remembered per slot:
-- Daylight UI does not pin it a second time.
--
-- One upgrade arrow in a slot. Daylight UI draws Pawn's arrow in its bags itself, as a widget
-- of a slot's top left corner, and has no setting for it; this addon's arrow (or its badge, or
-- its mark of an upgrade to come) was on the same slot, which was two arrows for one verdict.
-- Daylight UI's bags answer the calls Baganator's plugins make (a `Baganator` table of its
-- own while Baganator is off, marked `DaylightUI`), and show one widget per corner, the one
-- with the lowest priority number that says it shows. This feature registers a widget there
-- that draws nothing, in Pawn's corner and ahead of it, which says it shows where the slot's
-- arrow is this addon's to say: it has drawn an upgrade on the slot, or the slot holds a piece
-- of equipment it has drawn with its arrow switched on and no upgrade, which is its verdict
-- that the piece is none. Pawn's arrow is then not shown. It was, where the verdicts differed,
-- and stood on a piece the addon had just called no upgrade (a gear set's own piece that beats
-- what is worn in its place). Pawn's arrow stays with this addon's arrow switched off, and on
-- a slot this addon has not drawn. What is on a slot is known
-- once it is drawn (CaerdonWardrobe:NoteDrawsFor), so a draw that changes the answer asks
-- Daylight UI to go over its slots again. Which corner Pawn's arrow has there is Daylight
-- UI's code and not its API: moved, both arrows show again, and nothing else follows.
local BagSlotsMixin = {}

-- The name of the feature Daylight UI's Bags module registers with this addon.
local DAYLIGHT_BAGS_FEATURE = "Daylight UI"

-- [slot] = this addon's options for it, which carry Daylight UI's (`daylightOptions`), and
-- [slot] = where Daylight UI pinned the icon. Weak keys: the slots are Daylight UI's.
local ownSlotOptions = setmetatable({}, { __mode = "k" })
local pinnedIcons = setmetatable({}, { __mode = "k" })

-- The widget that takes Pawn's corner, and the slot's part of it (weak keys throughout: the
-- slots are Daylight UI's): [the widget's frame] = its slot, [slot] = { itemID, upgrade } as
-- this addon last drew it, [slot] = what Daylight UI was last told.
local UPGRADE_CLAIM = "caerdon_wardrobe_upgrade"
local PAWN_CORNER = { corner = "top_left", priority = 0 }
local claimSlots = setmetatable({}, { __mode = "k" })
local drawnOnSlots = setmetatable({}, { __mode = "k" })
local toldOfSlots = setmetatable({}, { __mode = "k" })

local function WantsOwnLayoutInBags()
    local config = CaerdonWardrobeConfig and CaerdonWardrobeConfig.DaylightUI
    return type(config) == "table" and config.OwnLayoutInBags == true
end

local function SetOwnLayoutInBags(chosen)
    if type(CaerdonWardrobeConfig.DaylightUI) ~= "table" then
        CaerdonWardrobeConfig.DaylightUI = {}
    end
    CaerdonWardrobeConfig.DaylightUI.OwnLayoutInBags = chosen and true or false
end

-- Shown in the layout editor's callout while Daylight UI's bags are in use: what does not
-- follow the player's layout there, with the box that makes it follow.
function BagSlotsMixin:GetLayoutNote()
    if not CaerdonWardrobe:GetFeature(DAYLIGHT_BAGS_FEATURE) then
        return nil
    end
    local own = WantsOwnLayoutInBags()
    local text
    if own then
        text = "Daylight UI: its bags and bank follow this layout, by the box below. Daylight UI has marks of " ..
            "its own in a slot's corners there (its binding text at the top left, an equipment set's dot at the " ..
            "top right, the item level at the bottom left), which the icon can lie across."
    else
        text = "Daylight UI: Position, Size and Nudge of the icon do not apply in Daylight UI's bags and bank. " ..
            "Daylight UI puts the icon in the top right corner of a slot there, at a size of its own. Its " ..
            "other windows follow all of this."
    end
    return text, "Use my layout in Daylight UI's bags and bank", SetOwnLayoutInBags, own
end

-- The options a request of Daylight UI's bags is drawn with. `options` is what Daylight UI
-- handed, or what this answered before (the core asks again with what it remembered).
function BagSlotsMixin:AnswerOptions(slot, item, locationInfo, options)
    local theirs = type(options) == "table" and options.daylightOptions or options
    local overlay = slot and CaerdonWardrobe:GetCaerdonButton(slot)
    local icon = overlay and overlay.mogStatus

    if not WantsOwnLayoutInBags() then
        -- Back where Daylight UI pinned it, where the layout has moved it since, and in the
        -- frame Daylight UI put it in.
        local pinned = icon and pinnedIcons[slot]
        if pinned then
            if pinned.parent and icon:GetParent() ~= pinned.parent then
                icon:SetParent(pinned.parent)
            end
            local _, relativeTo = icon:GetPoint(1)
            if relativeTo ~= pinned.relativeTo then
                icon:ClearAllPoints()
                icon:SetPoint(pinned.point, pinned.relativeTo, pinned.relativePoint, pinned.x, pinned.y)
            end
        end
        return theirs
    end
    if not slot then
        return theirs
    end

    -- Daylight UI pins the icon to the slot itself; the core anchors it to its own overlay.
    if icon then
        local point, relativeTo, relativePoint, x, y = icon:GetPoint(1)
        if point and relativeTo == slot then
            -- The frame it was in is the one it was found in first: a second request can come
            -- before the core has placed the icon, which is in the overlay by then.
            local before = pinnedIcons[slot]
            local parent = before and before.parent
            if not parent and icon:GetParent() ~= overlay then
                parent = icon:GetParent()
            end
            pinnedIcons[slot] = { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x, y = y,
                parent = parent }
        end
    end

    -- Daylight UI keeps the icon in a frame of its own just over the slot, which is under the
    -- pieces that round the corners of a slot's border: where the layout puts the icon on a
    -- corner, the slot's own piece and its neighbours' were drawn across it. The frame the API
    -- has for another addon to draw on is over all of a slot's art, so the overlay is laid on
    -- that and the icon goes back into the overlay, which the core's other parts follow.
    local holder = self.Attach and self.Attach(slot) or nil
    if type(holder) ~= "table" or type(holder.GetFrameLevel) ~= "function" then
        holder = nil
    end
    if holder and icon and icon:GetParent() ~= overlay then
        icon:SetParent(overlay)
    end

    -- A bag slot of whatever size the player gave it there, in a list that scrolls. The stack's
    -- count is Daylight UI's own text, at the slot's foot.
    local width, height = slot:GetSize()
    local hasCount = false
    if type(locationInfo) == "table" and locationInfo.bag and locationInfo.slot then
        local held = C_Container.GetContainerItemInfo(locationInfo.bag, locationInfo.slot)
        hasCount = (held and tonumber(held.stackCount) or 0) > 1
    end
    local ours = ownSlotOptions[slot]
    if not ours or ours.daylightOptions ~= theirs or ours.forWidth ~= width or ours.forHeight ~= height or
        ours.hasCount ~= hasCount or ours.relativeFrame ~= holder then
        ours = {
            statusProminentSize = CaerdonWardrobe:GetSlotStatusSize(width, height, true),
            slotScale = CaerdonWardrobe:GetSlotScale(width, height),
            keepInsideWhenClipped = true,
            hasCount = hasCount,
            relativeFrame = holder,
            daylightOptions = theirs,
            forWidth = width,
            forHeight = height,
        }
        ownSlotOptions[slot] = ours
    end
    return ours
end

-- Slots cleared since they last held an item (weak keys: the slots are Daylight UI's). An
-- empty slot is filled again at every layout of its window, and is cleared once.
local emptySlots = setmetatable({}, { __mode = "k" })

function BagSlotsMixin:GetName()
    return "DaylightUIBagSlots"
end

BagSlotsMixin.integration = {
    addon = addonName,
    hookPoints = { "DaylightUI.API.For", "DaylightUI.API.For(addon).Paint" },
    -- Daylight UI's bags are a module of their own, which the player can leave off.
    -- And without the frame to draw on the player's layout holds as it did, under the pieces
    -- at a slot's corners.
    optionalHookPoints = {
        "DaylightUI_Bags Baganator.API.RegisterCornerWidget", "DaylightUI_Bags Baganator.API.RequestItemButtonsRefresh",
        "DaylightUI.API.Attach",
    },
}

function BagSlotsMixin:Init()
    -- Whatever the API is: Daylight UI's bags ask this addon without it.
    CaerdonWardrobe:AnswerOptionsFor(DAYLIGHT_BAGS_FEATURE, function(...)
        return self:AnswerOptions(...)
    end)
    CaerdonWardrobe:NoteDrawsFor(DAYLIGHT_BAGS_FEATURE, function(slot, item)
        self:OnSlotDrawn(slot, item)
    end)
    self:WhenAddOnLoaded("DaylightUI_Bags", self.ClaimPawnCorner)

    local API = GetAPI()
    if not API then
        return
    end
    if self:NoteHookPoint("DaylightUI.API.Attach", API, "Attach") then
        self.Attach = API.Attach
    end
    if not self:NoteHookPoint("DaylightUI.API.For", API, "For") then
        return
    end
    local me = API.For(ADDON_NAME)
    if not self:NoteHookPoint("DaylightUI.API.For(addon).Paint", me, "Paint") then
        return
    end
    -- Daylight UI runs a painter contained, under the name given to API.For.
    me.Paint("bagslot", function(slot, _, held)
        self:OnSlotFilled(slot, held)
    end)
end

-- Daylight UI's own stand-in for Baganator's plugin calls, and not Baganator's.
function BagSlotsMixin:ClaimPawnCorner()
    local shim = Baganator
    local plugins = type(shim) == "table" and shim.DaylightUI == true and type(shim.API) == "table" and shim.API or nil
    local canClaim = self:NoteHookPoint("DaylightUI_Bags Baganator.API.RegisterCornerWidget", plugins, "RegisterCornerWidget")
    canClaim = self:NoteHookPoint("DaylightUI_Bags Baganator.API.RequestItemButtonsRefresh", plugins,
        "RequestItemButtonsRefresh") and canClaim
    if not canClaim then
        return
    end
    self.plugins = plugins
    -- Daylight UI calls both contained, and drops a widget for good after one error.
    plugins.RegisterCornerWidget("Caerdon Wardrobe: upgrade", UPGRADE_CLAIM, function(claim, details)
        local slot = claimSlots[claim]
        local drawn = slot and drawnOnSlots[slot]
        local upgrade = (drawn ~= nil and type(details) == "table" and drawn.itemID ~= nil and
            drawn.itemID == details.itemID and drawn.upgrade) and true or false
        if slot then
            toldOfSlots[slot] = upgrade
        end
        return upgrade
    end, function(slot)
        local claim = CreateFrame("Frame", nil, slot)
        claim:SetSize(1, 1)
        claimSlots[claim] = slot
        return claim
    end, PAWN_CORNER)
end

-- A slot of Daylight UI's bags was drawn. Where that changes whether an upgrade is on it from
-- what Daylight UI was told, its slots are gone over again (one pass for a burst of them, on
-- the next frame). The pass asks for every slot again, and its draws tell nothing new.
function BagSlotsMixin:OnSlotDrawn(slot, item)
    if not self.plugins or not slot then
        return
    end
    local _, _, _, upgrade = CaerdonWardrobe:GetDrawnParts(slot)
    -- A piece of equipment this addon drew no upgrade on, with its arrow switched on, is one it
    -- calls no upgrade: Pawn's arrow there would say the opposite (a piece that beats what is
    -- worn on a scale whose gear set has it already).
    if not upgrade and item and CaerdonWardrobeConfig.Icon.ShowUpgradeIcon ~= false and
        item:GetCaerdonItemType() == CaerdonItemType.Equipment then
        upgrade = true
    end
    local drawn = drawnOnSlots[slot]
    if not drawn then
        drawn = {}
        drawnOnSlots[slot] = drawn
    end
    drawn.itemID, drawn.upgrade = item and item:GetItemID() or nil, upgrade
    local told = toldOfSlots[slot]
    if told ~= nil and told ~= upgrade then
        -- Noted as told at once, so that a second draw before the pass does not ask for another.
        toldOfSlots[slot] = upgrade
        self.plugins.RequestItemButtonsRefresh()
    end
end

function BagSlotsMixin:OnSlotFilled(slot, held)
    -- A painter can be called before Daylight UI has said what a frame holds.
    if type(held) ~= "table" then
        return
    end
    if held.itemID or held.link then
        emptySlots[slot] = nil
        return
    end
    if not emptySlots[slot] then
        emptySlots[slot] = true
        -- Also what was asked for the slot and has not been drawn: the item left meanwhile.
        CaerdonWardrobe:ClearButton(slot, "Daylight UI said the slot holds nothing")
    end
end

-- Item frames of Daylight UI's windows that its API hands over (API 1.31): the auction house's
-- rows, the mailbox's letters and items, a quest's items and the picked recipe's result. They
-- work as the vendor's tiles do: pooled, API.On("FrameStyled", ...) for each one on show after
-- every fill of its list (a frame that shows another unit or another item included),
-- API.On("FrameRemoved", ...) when one is hidden, its window closes or it shows something with
-- no item. API.Attach(frame) is the frame the overlay is made on, laid over the frame's icon
-- (API.GetPart(frame, "icon")). Daylight UI works none of it out until an addon listens, and
-- tells the first one what is on show already. Every one is a plain frame, never a secure one.
local FRAME_KINDS_MINOR = 31
local FRAME_KINDS_POINT = "DaylightUI.API 1.31 item frames"

-- Whether the API is one of 1.31 or later, which hands these frames over and has the compare
-- tooltip's chips: noted as a hook point of its own (`label`), so an older Daylight UI reads as
-- a missing one in the integration report. (The point is a field that holds a function where
-- the API is new enough; which function does not matter.)
local function NoteMinor(feature, API, label)
    local isNew = (tonumber(API.minor) or 0) >= FRAME_KINDS_MINOR
    return feature:NoteHookPoint(label, { isNew = isNew and GetAPI or nil }, "isNew")
end

local function NoteFrameKinds(feature, API)
    return NoteMinor(feature, API, FRAME_KINDS_POINT)
end

-- feature:ShowFrame(kind, frame, unit, isPreview) after each fill for a frame of one of `kinds`
-- ({ [kind] = true }), feature:ReleaseFrame(frame) when it lets go. Daylight UI runs a listener
-- contained and names its owner where it raises an error.
local function ListenForFrames(feature, API, kinds)
    API.On("FrameStyled", function(kind, frame, unit, isPreview)
        if kinds[kind] then
            feature:ShowFrame(kind, frame, unit, isPreview)
        end
    end, ADDON_NAME)
    API.On("FrameRemoved", function(kind, frame)
        if kinds[kind] then
            feature:ReleaseFrame(frame)
        end
    end, ADDON_NAME)
end

-- Asks for a frame's item, unless it was last asked for `key` (`asked[frame]`): a list is
-- filled again with every change to it, and what a frame was last asked for stands until it
-- shows something else. `source` is what Decorate takes, or a function that makes it. A tile's
-- count is at the foot of its icon (`hasCount`); `madeSize` is the size Daylight UI makes the
-- icon with, for one that is not laid out yet.
local function AskOnFrame(feature, asked, frame, key, source, locationInfo, hasCount, madeSize)
    local API = feature.API
    local holder, icon = API.Attach(frame), API.GetPart(frame, "icon")
    if not (holder and icon) then
        return
    end
    if asked[frame] == key then
        return
    end
    asked[frame] = key
    -- Daylight UI's frame owns the tooltip; the Debug Frame finds what was asked of it through
    -- this.
    CaerdonWardrobe:NoteButtonOn(frame, holder)
    local options = GetIconOptions(icon, madeSize)
    options.relativeFrame = icon
    options.hasCount = hasCount
    if type(source) == "function" then
        source = source()
    end
    feature:Decorate(holder, source, locationInfo, options)
end

-- A frame that shows no item any more, or none this addon draws.
local function ReleaseOnFrame(feature, asked, frame)
    if asked[frame] == nil then
        return
    end
    asked[frame] = nil
    local holder = feature.API.Attach(frame)
    if holder then
        CaerdonWardrobe:ClearButton(holder)
        -- Without the key, a request still on its way for this frame is dropped instead of
        -- drawn on a pooled one.
        CaerdonWardrobe:ClearButtonState(holder)
    end
end

-- Daylight UI's auction house: the rows of its Buy page and of My auctions. The game's
-- AuctionHouseFrame is not what the player sees there, so the Auction feature's columns are
-- not either. This feature puts the item's status on the icon of each row, by the Auction
-- feature's rules, through the API (API 1.31, ListenForFrames): the kind "auctionrow", and
-- API.AuctionItem(row) for the page, the auction house's key for the item (its level and
-- suffix with it) and the item's ID. A row is drawn as the key's item, which the Auction
-- feature makes as it does for its own rows.
--
-- Its Sell page lists what the bags hold that the auction house takes, a line for each item
-- ("From your bags"). The API has no word of those lines. The page's parts are the auction
-- module's own, reached as the API's documentation says a module's parts are
-- (DaylightUI:GetModule("AuctionHouse").ns), once its addon is loaded, and its fill is hooked
-- through the API (API.For(addon).Hook), which the API allows and does not promise to keep:
--   * SellPage.FillList() fills the list. After it the lines are in the pieces of the list's
--     stack (SellPage.page.left.stack.pieces), each with its spec (`lineSpec`), whose `row`
--     has the key the module prices the item by.
--   * Bags.Slot(key) is the bag and the slot of the pile of that key the page would put up.
-- A line is drawn as that pile in its bag slot is, by the rules of what the toon holds: the
-- auction icon says which lines are worth putting up, as on another auction addon's list of
-- the bags. The module is one the player can leave off, so these hook points are optional.
local AuctionMixin = {}

-- What each row was last asked for. Weak keys: the rows are Daylight UI's, and pooled.
local auctionRows = setmetatable({}, { __mode = "k" })

-- The Sell page's lines: [line] = { holder = this addon's frame over the line's icon, key =
-- what was last asked for it }, and the ones its list had an item on at its last fill:
-- { [line] = true }.
local sellLines = setmetatable({}, { __mode = "k" })
local sellShown

function AuctionMixin:GetName()
    return "DaylightUIAuction"
end

-- A line of the Sell page stands for a pile in the bags.
local function IsSellLine(locationInfo)
    return type(locationInfo) == "table" and locationInfo.type == "sell"
end

-- The auction house's own rules and its answer for a draw (its switches on the Icons page).
function AuctionMixin:GetStatusRules()
    local auction = CaerdonWardrobe:GetFeature("Auction")
    return auction and auction:GetStatusRules()
end

-- What is for sale in the auction house is shown by its switches. A pile of the toon's own on
-- the Sell page is shown as what the toon holds, which is what a feature that declares nothing
-- shows (the settings for the bags, the auction icon with them).
function AuctionMixin:GetDisplayRules(button, item, feature, locationInfo, ...)
    if IsSellLine(locationInfo) then
        return nil
    end
    local auction = CaerdonWardrobe:GetFeature("Auction")
    return auction and auction:GetDisplayRules(button, item, feature, locationInfo, ...)
end

function AuctionMixin:GetDisplayInfo(button, item, feature, locationInfo, ...)
    if IsSellLine(locationInfo) then
        return nil
    end
    local auction = CaerdonWardrobe:GetFeature("Auction")
    return auction and auction:GetDisplayInfo(button, item, feature, locationInfo, ...)
end

function AuctionMixin:GetTooltipData(item, locationInfo)
    if IsSellLine(locationInfo) then
        return C_TooltipInfo.GetBagItem(locationInfo.bag, locationInfo.slot)
    end
    local auction = CaerdonWardrobe:GetFeature("Auction")
    return auction and auction:GetTooltipData(item, locationInfo)
end

AuctionMixin.integration = {
    addon = addonName,
    hookPoints = {
        "DaylightUI.API.On", "DaylightUI.API.Attach", "DaylightUI.API.GetPart", "DaylightUI.API.AuctionItem",
        FRAME_KINDS_POINT,
    },
    -- Daylight UI's auction house is a module of its own, which the player can leave off.
    optionalHookPoints = {
        "DaylightUI.API.For", "DaylightUI.API.For(addon).Hook",
        "DaylightUI_AuctionHouse SellPage.FillList", "DaylightUI_AuctionHouse Bags.Slot",
        "DaylightUI_AuctionHouse SellPage.FillList hooked",
    },
}

local AUCTION_KINDS = { auctionrow = true }

function AuctionMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    -- The rows and the Sell page's lines stand apart: each is looked for whatever the other is,
    -- and one that is gone leaves the other drawn.
    local found = NoteFrameKinds(self, API)
    found = self:NoteHookPoint("DaylightUI.API.On", API, "On") and found
    found = self:NoteHookPoint("DaylightUI.API.Attach", API, "Attach") and found
    found = self:NoteHookPoint("DaylightUI.API.GetPart", API, "GetPart") and found
    found = self:NoteHookPoint("DaylightUI.API.AuctionItem", API, "AuctionItem") and found
    self.API = API
    if found then
        ListenForFrames(self, API, AUCTION_KINDS)
    end

    local me = self:NoteHookPoint("DaylightUI.API.For", API, "For") and API.For(ADDON_NAME) or nil
    if self:NoteHookPoint("DaylightUI.API.For(addon).Hook", me, "Hook") then
        self.me = me
        self:WhenAddOnLoaded("DaylightUI_AuctionHouse", self.AttachSellPage)
    end
end

-- A row of the Buy page or of My auctions.
function AuctionMixin:ShowFrame(kind, row, unit, isPreview)
    local _, itemKey, itemID = self.API.AuctionItem(row)
    if type(itemID) ~= "number" then
        ReleaseOnFrame(self, auctionRows, row)
        return
    end
    if type(itemKey) ~= "table" or type(itemKey.itemID) ~= "number" then
        itemKey = nil
    end
    local key = format("%s|%s|%d|%s|%s", tostring(unit), tostring(isPreview), itemID,
        tostring(itemKey and itemKey.itemLevel or 0), tostring(itemKey and itemKey.itemSuffix or 0))
    AskOnFrame(self, auctionRows, row, key, function()
        local auction = CaerdonWardrobe:GetFeature("Auction")
        if itemKey and auction then
            return auction:MakeItemForKey(itemKey)
        end
        return itemID
    end, { locationKey = "row-" .. tostring(unit), itemKey = itemKey }, false, GetLineIconSize())
end

function AuctionMixin:ReleaseFrame(row)
    ReleaseOnFrame(self, auctionRows, row)
end

function AuctionMixin:AttachSellPage()
    local module = type(DaylightUI.GetModule) == "function" and DaylightUI:GetModule("AuctionHouse") or nil
    local parts = type(module) == "table" and type(module.ns) == "table" and module.ns or nil
    local page = parts and type(parts.SellPage) == "table" and parts.SellPage or nil
    local bags = parts and type(parts.Bags) == "table" and parts.Bags or nil
    local hasFill = self:NoteHookPoint("DaylightUI_AuctionHouse SellPage.FillList", page, "FillList")
    local hasSlot = self:NoteHookPoint("DaylightUI_AuctionHouse Bags.Slot", bags, "Slot")
    if not (hasFill and hasSlot) then
        return
    end
    self.sellPage, self.sellBags = page, bags
    AttachAndNote(self, self.me.Hook, page, "FillList", "DaylightUI_AuctionHouse SellPage.FillList hooked", function()
        self:OnSellListFilled()
    end)
end

-- The lines of the Sell page's list as of its last fill, or nothing where the page is not
-- built yet or is built another way.
function AuctionMixin:GetSellLines()
    local page = self.sellPage and self.sellPage.page
    local left = type(page) == "table" and page.left or nil
    local stack = type(left) == "table" and left.stack or nil
    local lines = type(stack) == "table" and stack.pieces or nil
    return type(lines) == "table" and lines or nil
end

-- One fill of the list. A line that held an item before and holds none now is cleared:
-- Daylight UI hides it, its lines being pooled.
function AuctionMixin:OnSellListFilled()
    local lines = self:GetSellLines()
    if not lines then
        return
    end
    local before = sellShown
    local shown = setmetatable({}, { __mode = "k" })
    sellShown = shown
    local madeSize = GetLineIconSize()
    for _, line in ipairs(lines) do
        self:AskSellLine(shown, line, madeSize)
    end
    if before then
        for line in pairs(before) do
            if not shown[line] then
                ReleaseEntry(sellLines[line])
            end
        end
    end
end

-- A line's item is the pile the page would put up for its key: that copy, in its bag slot.
-- A heading of the list is no line, and a line whose pile the module has no slot for (it
-- left the bags since) is drawn at the list's next fill, which the change brings.
function AuctionMixin:AskSellLine(shown, line, madeSize)
    local row = IsLine(line) and line.lineSpec.row or nil
    local key = type(row) == "table" and row.key or nil
    if key == nil then
        return
    end
    local bag, slot = self.sellBags.Slot(key)
    local link = type(bag) == "number" and type(slot) == "number" and C_Container.GetContainerItemLink(bag, slot) or nil
    if type(link) ~= "string" then
        return
    end
    local entry = GetEntry(sellLines, line)
    shown[line] = true
    -- The list is filled again with every change to the bags and to a price. What a line was
    -- last asked for stands until it shows something else; Refresh() forgets it.
    local asked = format("%s|%d|%d|%s", tostring(key), bag, slot, link)
    if entry.key == asked then
        return
    end
    entry.key = asked
    self:Decorate(entry.holder, CaerdonItem:CreateFromBagAndSlot(bag, slot),
        { locationKey = "sell-" .. tostring(key), type = "sell", bag = bag, slot = slot },
        GetIconOptions(entry.holder, madeSize))
end

-- A row is asked for again as it was last asked for, by the default (a row that is not on
-- screen is owed its draw). The Sell page's list is not filled again as its page comes back,
-- and a line is asked for again by its key, whose pile may lie elsewhere now.
function AuctionMixin:Refresh()
    CaerdonWardrobeFeatureMixin:Refresh(self)

    for row in pairs(auctionRows) do
        local holder = self.API.Attach(row)
        if holder and not CaerdonWardrobe:AskWhenOnScreen(holder, self, holder) then
            CaerdonWardrobe:AskAgainFor(holder, self)
        end
    end
    for line, entry in pairs(sellLines) do
        if entry.key then
            entry.key = nil
            if not CaerdonWardrobe:AskWhenOnScreen(entry.holder, self, line) then
                self:AskSellLineAgain(line)
            end
        end
    end
end

-- A line of the Sell page that is still one of its list's.
function AuctionMixin:AskSellLineAgain(line)
    if sellShown and sellShown[line] and self.sellBags then
        self:AskSellLine(sellShown, line, GetLineIconSize())
    end
end

function AuctionMixin:OnButtonOnScreen(frame)
    local entry = sellLines[frame]
    if entry then
        entry.key = nil
        self:AskSellLineAgain(frame)
        return
    end
    -- A row's holder.
    CaerdonWardrobe:AskAgainFor(frame, self)
end

-- Daylight UI's mailbox: the list of letters, the items of the letter that is open and the
-- items of the Send page. The game's MailFrame is held aside while it shows, so the Mail
-- feature's icons are on buttons nobody sees. This feature puts them on Daylight UI's frames, by
-- the Mail feature's rules, through the API alone (API 1.31, ListenForFrames):
--   * "mailrow": a letter of the list that holds an item; its unit is the letter's index, as
--     GetInboxHeaderInfo takes it. The line shows its first item's icon, and so its first
--     item's status, as on the game's inbox.
--   * "mailitem": an item of the open letter; its unit is "<letter>:<attachment>", the two
--     numbers GetInboxItemLink takes.
--   * "senditem": an item on the Send page; its unit is the send slot.
-- A letter's index moves when one above it is taken or deleted; Daylight UI then fills the
-- list again and each line comes with its new index, so what a frame shows is read again at
-- every fill and is drawn again only where it changed. A refresh asks again by the default (a
-- frame that is not on screen is owed its draw).
local MailMixin = {}

-- What each frame was last asked for. Weak keys: the frames are Daylight UI's, and pooled.
local mailFrames = setmetatable({}, { __mode = "k" })

function MailMixin:GetName()
    return "DaylightUIMail"
end

-- The mailbox's own rules, asked of its feature so the two cannot drift apart.
function MailMixin:GetStatusRules()
    local mail = CaerdonWardrobe:GetFeature("Mail")
    return mail and mail:GetStatusRules()
end

function MailMixin:GetDisplayRules(...)
    local mail = CaerdonWardrobe:GetFeature("Mail")
    return mail and mail:GetDisplayRules(...)
end

function MailMixin:GetDisplayInfo(...)
    local mail = CaerdonWardrobe:GetFeature("Mail")
    return mail and mail:GetDisplayInfo(...)
end

-- The Mail feature's own goes by the letter the game's window has open, which is none here.
function MailMixin:GetTooltipData(item, locationInfo)
    if locationInfo.type == "send" then
        return C_TooltipInfo.GetSendMailItem(locationInfo.index)
    elseif locationInfo.type == "open" then
        return C_TooltipInfo.GetInboxItem(locationInfo.letter, locationInfo.index)
    end
    -- A letter's line: its first item.
    return C_TooltipInfo.GetInboxItem(locationInfo.letter)
end

MailMixin.integration = {
    addon = addonName,
    hookPoints = {
        "DaylightUI.API.On", "DaylightUI.API.Attach", "DaylightUI.API.GetPart", FRAME_KINDS_POINT,
    },
}

local MAIL_KINDS = { mailrow = true, mailitem = true, senditem = true }

function MailMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    -- Each is looked for whatever the others are, so the report names every one that is gone.
    local found = NoteFrameKinds(self, API)
    found = self:NoteHookPoint("DaylightUI.API.On", API, "On") and found
    found = self:NoteHookPoint("DaylightUI.API.Attach", API, "Attach") and found
    found = self:NoteHookPoint("DaylightUI.API.GetPart", API, "GetPart") and found
    if not found then
        return
    end
    self.API = API
    ListenForFrames(self, API, MAIL_KINDS)
end

-- A copy in the toon's own mailbox, or one it is about to send, is one it holds
-- (CaerdonItemMixin:IsOwnCopy).
local function OwnCopy(link)
    return function()
        return CaerdonItem:CreateFromItemLink(link, { ownCopy = true })
    end
end

-- Whether a count shows on the item's icon, which the binding text then sits above.
local function ShowsCount(count)
    return (tonumber(count) or 0) > 1
end

function MailMixin:ShowFrame(kind, frame, unit)
    if kind == "mailrow" then
        local letter = tonumber(unit)
        local link = letter and select(15, GetInboxHeaderInfo(letter)) or nil
        if type(link) == "string" then
            AskOnFrame(self, mailFrames, frame, format("inbox|%d|%s", letter, link), OwnCopy(link),
                { locationKey = "inbox-" .. letter, type = "inbox", letter = letter }, false, GetLineIconSize())
            return
        end
    elseif kind == "mailitem" then
        local letter, place = tostring(unit):match("^(%d+):(%d+)$")
        letter, place = tonumber(letter), tonumber(place)
        local link = letter and GetInboxItemLink(letter, place) or nil
        if type(link) == "string" then
            local hasCount = ShowsCount(select(4, GetInboxItem(letter, place)))
            AskOnFrame(self, mailFrames, frame, format("open|%d|%d|%s|%s", letter, place, link, tostring(hasCount)),
                OwnCopy(link), { locationKey = format("open-%d-%d", letter, place), type = "open", letter = letter, index = place },
                hasCount)
            return
        end
    elseif kind == "senditem" then
        local place = tonumber(unit)
        local link = place and GetSendMailItemLink(place) or nil
        if type(link) == "string" then
            local hasCount = ShowsCount(select(4, GetSendMailItem(place)))
            AskOnFrame(self, mailFrames, frame, format("send|%d|%s|%s", place, link, tostring(hasCount)), OwnCopy(link),
                { locationKey = "send-" .. place, type = "send", index = place }, hasCount)
            return
        end
    end
    -- The game has no item there (yet): Daylight UI fills the list again when it has.
    ReleaseOnFrame(self, mailFrames, frame)
end

function MailMixin:ReleaseFrame(frame)
    ReleaseOnFrame(self, mailFrames, frame)
end

-- Daylight UI's quest items: what a quest asks for, gives or lets the toon choose, on a quest's
-- page of its NPC window and of its quest journal (which lists no asked-for items). The game's
-- QuestFrame is held aside while the NPC window shows, and the journal is a window of Daylight
-- UI's own, so the QuestLog feature's icons are not seen there. This feature puts them on
-- Daylight UI's tiles, by the QuestLog feature's rules, through the API alone (API 1.31,
-- ListenForFrames): the kind "questitem", and API.QuestItem(tile) for the quest's ID, the
-- game's word for which of the quest's lists (`required`, `choice`, `reward`), the index there
-- and the item's link, which is nil until the game has the item (Daylight UI fills the page
-- again when it has). A spell or a currency is no such tile. The sample talk of Daylight UI's
-- options comes as a preview, with its link.
--
-- The tooltip is the link's. A refresh asks again by the default.
local QuestsMixin = {}

-- What each tile was last asked for. Weak keys: the tiles are Daylight UI's, and pooled.
local questTiles = setmetatable({}, { __mode = "k" })

function QuestsMixin:GetName()
    return "DaylightUIQuests"
end

-- The quest windows' own rules, asked of their feature so the two cannot drift apart.
function QuestsMixin:GetStatusRules()
    local quests = CaerdonWardrobe:GetFeature("QuestLog")
    return quests and quests:GetStatusRules()
end

function QuestsMixin:GetDisplayRules(...)
    local quests = CaerdonWardrobe:GetFeature("QuestLog")
    return quests and quests:GetDisplayRules(...)
end

function QuestsMixin:GetDisplayInfo(...)
    local quests = CaerdonWardrobe:GetFeature("QuestLog")
    return quests and quests:GetDisplayInfo(...)
end

QuestsMixin.integration = {
    addon = addonName,
    hookPoints = {
        "DaylightUI.API.On", "DaylightUI.API.Attach", "DaylightUI.API.GetPart", "DaylightUI.API.QuestItem",
        FRAME_KINDS_POINT,
    },
}

local QUEST_KINDS = { questitem = true }

function QuestsMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    -- Each is looked for whatever the others are, so the report names every one that is gone.
    local found = NoteFrameKinds(self, API)
    found = self:NoteHookPoint("DaylightUI.API.On", API, "On") and found
    found = self:NoteHookPoint("DaylightUI.API.Attach", API, "Attach") and found
    found = self:NoteHookPoint("DaylightUI.API.GetPart", API, "GetPart") and found
    found = self:NoteHookPoint("DaylightUI.API.QuestItem", API, "QuestItem") and found
    if not found then
        return
    end
    self.API = API
    ListenForFrames(self, API, QUEST_KINDS)
end

-- How many of the item the quest names at that place: the NPC's word while the quest is the one
-- an NPC has open, the quest log's otherwise (the journal lists no asked-for items).
local function GetQuestItemCount(questID, list, index)
    if type(questID) ~= "number" or type(index) ~= "number" then
        return nil
    end
    if GetQuestID() == questID then
        return select(3, GetQuestItemInfo(list, index))
    elseif list == "choice" then
        return select(3, GetQuestLogChoiceInfo(index, questID))
    elseif list == "reward" then
        return select(3, GetQuestLogRewardInfo(index, questID))
    end
end

function QuestsMixin:ShowFrame(kind, tile, unit, isPreview)
    local questID, list, index, link = self.API.QuestItem(tile)
    if type(link) ~= "string" or not link:find("|Hitem:", 1, true) then
        ReleaseOnFrame(self, questTiles, tile)
        return
    end
    -- A sample's quest is none of the game's.
    local hasCount = not isPreview and ShowsCount(GetQuestItemCount(questID, list, index))
    local place = format("%s%s", isPreview and "sample-" or "", tostring(unit))
    AskOnFrame(self, questTiles, tile, format("%s|%s|%s", place, link, tostring(hasCount)), link,
        { locationKey = "quest-" .. place, link = link }, hasCount)
end

function QuestsMixin:ReleaseFrame(tile)
    ReleaseOnFrame(self, questTiles, tile)
end

-- Daylight UI's loot roll cards, which stand in for the game's roll popups (GroupLootFrame1-4,
-- which the GroupLoot feature draws on). This feature puts the item's status on a card's icon,
-- by the GroupLoot feature's rules, through the API alone:
--   * A painter of "rollcard" (API.For(addon).Paint) is called with the card, its parts (`icon`,
--     a texture) and what it shows (`rollID`, `link`, `done`, `sample`) for a new roll on a card
--     and at each pick, roll and winner.
--   * API.On("FrameRemoved", ...) comes when a card's roll leaves. Cards are reused.
--   * API.Attach(card) is the frame the overlay is made on, laid over the card's icon.
-- A sample card of the options page and a roll rebuilt from the loot history are no rolls of
-- the game's: their tooltip is the link's.
local RollsMixin = {}

-- What each card was last asked for. Weak keys: the cards are Daylight UI's.
local rollCards = setmetatable({}, { __mode = "k" })

function RollsMixin:GetName()
    return "DaylightUIRolls"
end

function RollsMixin:GetStatusRules()
    local rolls = CaerdonWardrobe:GetFeature("GroupLoot")
    return rolls and rolls:GetStatusRules()
end

function RollsMixin:GetDisplayRules(...)
    local rolls = CaerdonWardrobe:GetFeature("GroupLoot")
    return rolls and rolls:GetDisplayRules(...)
end

function RollsMixin:GetDisplayInfo(...)
    local rolls = CaerdonWardrobe:GetFeature("GroupLoot")
    return rolls and rolls:GetDisplayInfo(...)
end

function RollsMixin:GetTooltipData(item, locationInfo)
    if locationInfo.isGameRoll then
        return C_TooltipInfo.GetLootRollItem(locationInfo.index)
    end
    return nil
end

RollsMixin.integration = {
    addon = addonName,
    hookPoints = {
        "DaylightUI.API.For", "DaylightUI.API.For(addon).Paint", "DaylightUI.API.On", "DaylightUI.API.Attach",
    },
}

function RollsMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    local found = self:NoteHookPoint("DaylightUI.API.For", API, "For")
    found = self:NoteHookPoint("DaylightUI.API.On", API, "On") and found
    found = self:NoteHookPoint("DaylightUI.API.Attach", API, "Attach") and found
    if not found then
        return
    end
    local me = API.For(ADDON_NAME)
    if not self:NoteHookPoint("DaylightUI.API.For(addon).Paint", me, "Paint") then
        return
    end
    self.API = API
    -- Daylight UI runs a painter and a listener contained, under this addon's name.
    me.Paint("rollcard", function(card, parts, shown)
        self:OnCardPainted(card, parts, shown)
    end)
    API.On("FrameRemoved", function(kind, card)
        if kind == "rollcard" then
            self:ReleaseCard(card)
        end
    end, ADDON_NAME)
end

function RollsMixin:OnCardPainted(card, parts, shown)
    local holder = self.API.Attach(card)
    if not holder then
        return
    end
    local icon = type(parts) == "table" and parts.icon or nil
    local link = type(shown) == "table" and shown.link or nil
    if type(link) ~= "string" or type(icon) ~= "table" then
        -- A painter can be called before Daylight UI has said what a card shows.
        if rollCards[card] then
            rollCards[card] = nil
            CaerdonWardrobe:ClearButton(holder)
        end
        return
    end

    -- The game's own rolls have an id above zero; the tooltip of a roll that is over is the
    -- link's, as Daylight UI's own is.
    local rollID = shown.rollID
    local isGameRoll = type(rollID) == "number" and rollID > 0 and not shown.done and not shown.sample
    local key = format("%s|%s|%s", tostring(rollID), link, tostring(isGameRoll))
    if rollCards[card] == key then
        return
    end
    rollCards[card] = key
    -- The icon's own button owns the tooltip; the Debug Frame finds what was asked of it
    -- through this.
    CaerdonWardrobe:NoteButtonOn(type(icon.GetParent) == "function" and icon:GetParent() or card, holder)

    self:Decorate(holder, link, {
        locationKey = "roll-" .. tostring(rollID),
        index = rollID,
        link = link,
        isGameRoll = isGameRoll,
    }, {
        relativeFrame = icon,
        statusProminentSize = CaerdonWardrobe:GetSlotStatusSize(icon:GetSize()),
        slotScale = CaerdonWardrobe:GetSlotScale(icon:GetSize()),
    })
end

function RollsMixin:ReleaseCard(card)
    if not rollCards[card] then
        return
    end
    rollCards[card] = nil
    local holder = self.API.Attach(card)
    if holder then
        CaerdonWardrobe:ClearButton(holder)
        -- Without the key, a request still on its way for this card is dropped instead of
        -- drawn on the next roll's.
        CaerdonWardrobe:ClearButtonState(holder)
    end
end

-- Daylight UI's profession window: the list of recipes and the recipe that is picked, on the
-- icon of what it makes. The game's ProfessionsFrame is not what the player sees there, so the
-- TradeSkill feature's icons are not either. This feature puts them on Daylight UI's frames, by
-- the TradeSkill feature's rules, through the API alone:
--   * The list's lines have the kind "craftrow": API.On("FrameStyled", ...) comes with the line
--     and the recipe's ID for each line on show after every fill of the list, API.On(
--     "FrameRemoved", ...) when a line is hidden. API.Attach(line) is the frame the overlay is
--     made on, laid over the line's icon (API.GetPart(line, "icon")).
--   * The line of what the picked recipe makes has the kind "craftresult" (API 1.31), with the
--     recipe's ID as its unit, and comes the same way (ListenForFrames). An enchantment makes
--     no item and has none.
-- What a recipe makes is the client's word for the profession that is open (the recipe info's
-- hyperlink), as in the game's own window.
local CraftMixin = {}

-- What each line of the list and the picked recipe's line was last asked for. Weak keys: the
-- lines are Daylight UI's.
local craftRows = setmetatable({}, { __mode = "k" })
local craftResults = setmetatable({}, { __mode = "k" })

function CraftMixin:GetName()
    return "DaylightUICraft"
end

-- The profession window's own rules, asked of its feature so the two cannot drift apart.
function CraftMixin:GetStatusRules()
    local tradeSkill = CaerdonWardrobe:GetFeature("TradeSkill")
    return tradeSkill and tradeSkill:GetStatusRules()
end

function CraftMixin:GetDisplayRules(...)
    local tradeSkill = CaerdonWardrobe:GetFeature("TradeSkill")
    return tradeSkill and tradeSkill:GetDisplayRules(...)
end

function CraftMixin:GetDisplayInfo(...)
    local tradeSkill = CaerdonWardrobe:GetFeature("TradeSkill")
    return tradeSkill and tradeSkill:GetDisplayInfo(...)
end

CraftMixin.integration = {
    addon = addonName,
    hookPoints = {
        "DaylightUI.API.On", "DaylightUI.API.Attach", "DaylightUI.API.GetPart", FRAME_KINDS_POINT,
    },
}

local CRAFT_RESULT_KINDS = { craftresult = true }

function CraftMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    -- The list and the picked recipe stand apart: an older Daylight UI has the list alone.
    local canList = self:NoteHookPoint("DaylightUI.API.On", API, "On")
    canList = self:NoteHookPoint("DaylightUI.API.Attach", API, "Attach") and canList
    canList = self:NoteHookPoint("DaylightUI.API.GetPart", API, "GetPart") and canList
    local hasResult = NoteFrameKinds(self, API)
    if not canList then
        return
    end
    self.API = API

    -- Daylight UI runs a listener contained and names its owner where it raises an error.
    API.On("FrameStyled", function(kind, line, recipeID)
        if kind == "craftrow" then
            self:UpdateRow(line, recipeID)
        end
    end, ADDON_NAME)
    API.On("FrameRemoved", function(kind, line)
        if kind == "craftrow" then
            self:ReleaseRow(line)
        end
    end, ADDON_NAME)
    if hasResult then
        ListenForFrames(self, API, CRAFT_RESULT_KINDS)
    end
end

-- The item a recipe makes, by the client's word, or nil for a recipe it names nothing made for.
local function GetMadeLink(recipeID)
    local recipeInfo = type(recipeID) == "number" and C_TradeSkillUI.GetRecipeInfo(recipeID) or nil
    local link = recipeInfo and recipeInfo.hyperlink
    if type(link) ~= "string" or link == "" then
        return nil
    end
    return link
end

function CraftMixin:UpdateRow(line, recipeID)
    local API = self.API
    local holder = API.Attach(line)
    if not holder then
        return
    end
    local icon = API.GetPart(line, "icon")
    local link = GetMadeLink(recipeID)
    if not icon or not link then
        -- A recipe the client names nothing made for.
        if craftRows[line] then
            craftRows[line] = nil
            CaerdonWardrobe:ClearButton(holder)
        end
        return
    end

    -- The list is filled again at every skill-up and whenever the bags change. What a line
    -- was last asked for stands until it shows another recipe.
    local key = format("%d|%s", recipeID, link)
    if craftRows[line] == key then
        return
    end
    craftRows[line] = key
    -- The line owns the tooltip; the Debug Frame finds what was asked of it through this.
    CaerdonWardrobe:NoteButtonOn(line, holder)

    local options = GetIconOptions(icon, GetLineIconSize())
    options.relativeFrame = icon
    self:Decorate(holder, link, { locationKey = format("recipe%d", recipeID), selectedRecipeID = recipeID }, options)
end

function CraftMixin:ReleaseRow(line)
    if not craftRows[line] then
        return
    end
    craftRows[line] = nil
    local holder = self.API.Attach(line)
    if holder then
        CaerdonWardrobe:ClearButton(holder)
        -- Without the key, a request still on its way for this line is dropped instead of
        -- drawn on a pooled one.
        CaerdonWardrobe:ClearButtonState(holder)
    end
end

-- The picked recipe's line ("craftresult"): its unit is the recipe's ID.
function CraftMixin:ShowFrame(kind, line, recipeID, isPreview)
    local link = GetMadeLink(recipeID)
    if not link then
        ReleaseOnFrame(self, craftResults, line)
        return
    end
    AskOnFrame(self, craftResults, line, format("%d|%s|%s", recipeID, link, tostring(isPreview)), link, {
        locationKey = format("selectedrecipe%d", recipeID),
        selectedRecipeID = recipeID,
        isSelectedRecipe = true,
    }, false, GetLineIconSize())
end

function CraftMixin:ReleaseFrame(line)
    ReleaseOnFrame(self, craftResults, line)
end

-- The comparison tooltip's chips.
--
-- With its Rich tooltips Daylight UI draws a card of its own over a tooltip. On the card of a
-- worn piece shown beside the piece looked at, the client's stat changes are chips at the foot
-- under a heading ("If you swap"), and a line of another addon's is among the addons' lines
-- above them. This addon's line there is of the changes' kind (what the piece looked at would do
-- in the worn one's place; features/Tooltip.lua), so its gains are made chips too, after the
-- client's, through the API alone (API 1.31, Daylight UI issue 245):
--   * API.For(addon).AddTooltipLines("compare", fn) calls fn(lines, data) while the client
--     fills a comparison tooltip with the worn piece (before its stat changes), data.style
--     "rich" on the card and "simple" on the game's tooltip in Daylight UI's look.
--   * lines.Chip(text, colour) is a chip in that row on the card; Daylight UI keeps the line it
--     adds for it out of the addons' lines. In the simple look it is a plain line, so nothing is
--     handed over there and the row stays as it is anywhere else.
-- The gains are the tooltip feature's (Tooltip:TakeComparisonChips), which then leaves them out
-- of the line it adds after the client's changes. A gain whose line says more than a name and a
-- number keeps its line (GetPlainGain). The colours are the stat changes' own (API.Colors: GOOD
-- for an upgrade, DAMAGE for a loss, LABEL for neither); a gain whose colour is not there is
-- not handed over and keeps its line.
local SwapChipsMixin = {}

function SwapChipsMixin:GetName()
    return "DaylightUITooltip"
end

local CHIPS_POINT = "DaylightUI.API 1.31 compare chips"

SwapChipsMixin.integration = {
    addon = addonName,
    hookPoints = {
        "DaylightUI.API.For", "DaylightUI.API.For(addon).AddTooltipLines", "DaylightUI.API.Colors", CHIPS_POINT,
    },
}

function SwapChipsMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    -- Each is looked for whatever the others are, so the report names every one that is gone.
    local found = NoteMinor(self, API, CHIPS_POINT)
    local me = self:NoteHookPoint("DaylightUI.API.For", API, "For") and API.For(ADDON_NAME) or nil
    found = self:NoteHookPoint("DaylightUI.API.For(addon).AddTooltipLines", me, "AddTooltipLines") and found
    found = self:NoteHookPoint("DaylightUI.API.Colors", API, "Colors") and found
    if not found then
        return
    end
    self.API = API
    -- Daylight UI runs the function contained, under this addon's name.
    me.AddTooltipLines("compare", function(lines, data)
        self:AddChips(lines, data)
    end)
end

local CHIP_INKS = { gain = "GOOD", loss = "DAMAGE", even = "LABEL" }

function SwapChipsMixin:AddChips(lines, data)
    local tooltip = NS.Tooltip
    if not tooltip then
        return
    elseif type(lines) ~= "table" or type(data) ~= "table" then
        tooltip:NoteChipAsking("Daylight UI asked with no lines or no data")
        return
    elseif data.style ~= "rich" then
        tooltip:NoteChipAsking("Daylight UI asked for item %s in its %s look: no chips there", tostring(data.itemID), tostring(data.style))
        return
    elseif type(lines.Chip) ~= "function" then
        tooltip:NoteChipAsking("Daylight UI asked for item %s with no chip in its lines", tostring(data.itemID))
        return
    end
    local colours
    tooltip:TakeComparisonChips(type(data.itemID) == "number" and data.itemID or nil, function(text, kind)
        colours = colours or self.API.Colors()
        local colour = type(colours) == "table" and colours[CHIP_INKS[kind]] or nil
        if type(colour) ~= "table" then
            return false
        end
        lines.Chip(text, colour)
        return true
    end)
end

-- This addon's own windows beside Daylight UI's (NS.Windows): the sell list, the mail list and
-- the window to drop items on. No item buttons are drawn here.
--
-- Where they stand. Daylight UI has a vendor's goods in its NPC window and the mailbox in a
-- window of its own, and holds the game's MerchantFrame and MailFrame aside under a frame of
-- its own while it does (shown, and not seen). The sell list and the mail list are hung on
-- Daylight UI's window in the game's place: the NPC window is one the API names for another
-- addon to dock to (API.GetFrame("npc")); the mailbox has no name there, and is found by the
-- name Daylight UI makes its window with. Daylight UI opens its window a moment after the game
-- shows its own: while the game's window is shown and held aside, Daylight UI's is the host
-- already, so a list does not stand somewhere else first.
--
-- How they look. API.For(addon).RegisterSkin hands a skin its Kit once Daylight UI's Skins
-- module is there, with a switch of the skin's own for the player (Extras > Game window skins
-- > Other addons). The windows are the game's templates, which is what the Kit dresses:
-- Kit.Window for the window and Kit.Auto for what is in it, and for each row made later. With
-- the module or the switch off there is no Kit, and the windows stay the game's.
local WindowsMixin = {}

-- Between Daylight UI's window and the one hung on it.
local WINDOW_GAP = 8
local MAIL_WINDOW_NAME = "DaylightUIMail"

function WindowsMixin:GetName()
    return "DaylightUIWindows"
end

WindowsMixin.integration = {
    addon = addonName,
    hookPoints = { "DaylightUI.API.GetFrame", "DaylightUI.API.For" },
    -- The Skins module is one the player can leave off, and the mail window is made when
    -- the mailbox is first opened.
    optionalHookPoints = {
        "DaylightUI.API.For(addon).RegisterSkin", "DaylightUI.API.For(addon).RegisterSkin taken",
        "DaylightUI_Skins Kit.Window", "DaylightUI_Skins Kit.Auto", "DaylightUIMail window",
    },
}

function WindowsMixin:Init()
    local API = GetAPI()
    if not API then
        return
    end
    self.API = API
    if self:NoteHookPoint("DaylightUI.API.GetFrame", API, "GetFrame") then
        NS.Windows:SetHostFinder(function(kind)
            return self:FindHost(kind)
        end)
    end
    local me = self:NoteHookPoint("DaylightUI.API.For", API, "For") and API.For(ADDON_NAME) or nil
    if self:NoteHookPoint("DaylightUI.API.For(addon).RegisterSkin", me, "RegisterSkin") then
        local function OnKit(Kit)
            self:OnKit(Kit)
        end
        -- False where the Skins module is off: the windows stay the game's.
        local taken = me.RegisterSkin(ADDON_NAME, OnKit)
        self:NoteHookPoint("DaylightUI.API.For(addon).RegisterSkin taken", { taken = taken == true and OnKit or nil }, "taken")
    end
end

-- Daylight UI's window in the place of the game's vendor window or mailbox, while it is on
-- screen or about to be, and the gap beside it.
function WindowsMixin:FindHost(kind)
    local host, game
    if kind == "sell" then
        host, game = self.API.GetFrame("npc"), MerchantFrame
    elseif kind == "mail" then
        host, game = _G[MAIL_WINDOW_NAME], MailFrame
        if type(host) == "table" and not self.mailWindowNoted then
            self.mailWindowNoted = true
            self:NoteHookCalled("DaylightUIMail window")
        end
    end
    if type(host) ~= "table" or type(host.IsVisible) ~= "function" then
        return nil
    end
    if host:IsVisible() then
        return host, WINDOW_GAP
    end
    if type(game) == "table" and game:IsShown() and game:GetParent() ~= UIParent then
        return host, WINDOW_GAP
    end
    return nil
end

function WindowsMixin:OnKit(Kit)
    local hasWindow = self:NoteHookPoint("DaylightUI_Skins Kit.Window", Kit, "Window")
    local hasAuto = self:NoteHookPoint("DaylightUI_Skins Kit.Auto", Kit, "Auto")
    if not (hasWindow and hasAuto) then
        return
    end
    NS.Windows:SetLook({
        Window = function(frame)
            Kit.Window(frame)
            Kit.Auto(frame)
        end,
        -- A row made after its window: what is in it, the row itself being a plain frame.
        Part = function(part)
            Kit.Auto(part)
        end,
    })
end

if select(4, C_AddOns.GetAddOnInfo(addonName)) then
    if C_AddOns.IsAddOnLoaded(addonName) then
        CaerdonWardrobe:RegisterFeature(WindowsMixin)
        CaerdonWardrobe:RegisterFeature(VendorMixin)
        CaerdonWardrobe:RegisterFeature(BagSlotsMixin)
        CaerdonWardrobe:RegisterFeature(AuctionMixin)
        CaerdonWardrobe:RegisterFeature(MailMixin)
        CaerdonWardrobe:RegisterFeature(QuestsMixin)
        CaerdonWardrobe:RegisterFeature(RollsMixin)
        CaerdonWardrobe:RegisterFeature(CraftMixin)
        CaerdonWardrobe:RegisterFeature(SwapChipsMixin)
    end
end
