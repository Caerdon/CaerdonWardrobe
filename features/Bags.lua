local BagsMixin = {}

function BagsMixin:GetName()
    return "Bags"
end

-- Every slot of an open bag is looked at on every bag update, to see whether its button has
-- to be drawn again. One location serves all of those looks (it is only ever handed to the
-- client's functions, never kept), and a slot's key is made once.
local checkLocation = ItemLocation:CreateEmpty()
local slotKeys = {}

-- The key the core files a button of this feature under (GetRequestKey in CaerdonWardrobe.lua).
local function SlotKey(bag, slot)
    local keys = slotKeys[bag]
    if not keys then
        keys = {}
        slotKeys[bag] = keys
    end
    local key = keys[slot]
    if not key then
        key = format("Bags-bag%d-slot%d", bag, slot)
        keys[slot] = key
    end
    return key
end

-- Seconds after a lock was picked at which the locked icons are asked for again: the slot's
-- tooltip was seen to change 0.2 to 0.4 seconds after the cast, and the second is for a slow
-- connection.
local UNLOCK_ASK_DELAYS = { 0.5, 1.5 }
local LOCKED_STATUS = { locked = true }

function BagsMixin:Init()
    for i = 1, NUM_TOTAL_BAG_FRAMES + 1 do
        local frame = _G["ContainerFrame" .. i]
        if frame then
            hooksecurefunc(frame, "UpdateItems", function(...) self:OnUpdateItems(...) end)
            hooksecurefunc(frame, "UpdateSearchResults", function(...) self:OnUpdateSearchResults(...) end)
        end
    end
    hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", function(...) self:OnUpdateItems(...) end)
    hooksecurefunc(ContainerFrameCombinedBags, "UpdateSearchResults", function(...) self:OnUpdateSearchResults(...) end)

    EventRegistry:RegisterCallback("ContainerFrame.OpenBag", self.BagOpened, self)

    -- The toon's own casts only: asked for plainly, the event comes for every unit around.
    return { { "UNIT_SPELLCAST_SUCCEEDED", "player" } }
end

function BagsMixin:BagOpened(frame, too)
    for i, button in frame:EnumerateValidItems() do
        CaerdonWardrobe:SetItemButtonMogStatusFilter(button, false)
    end
end

function BagsMixin:UNIT_SPELLCAST_SUCCEEDED(unitTarget, castGUID, spellID)
    if unitTarget == "player" then
        -- Pick Lock. No event names the picked copy, and none comes when its slot stops saying
        -- "Locked" (every event around a pick was recorded on WoW Forever: no BAG_UPDATE, no
        -- ITEM_LOCK_CHANGED, no ITEM_UNLOCKED). So the cast is what is heard, and every button
        -- that shows the locked icon is asked for again a moment later, in whichever window.
        -- May have to add some other abilities but this is a good place to start.
        if spellID == 1804 then
            for _, delay in ipairs(UNLOCK_ASK_DELAYS) do
                C_Timer.After(delay, function()
                    CaerdonWardrobe:AskAgainShowing(LOCKED_STATUS)
                end)
            end
        end
    end
end


function BagsMixin:GetTooltipData(item, locationInfo)
    local tooltipInfo = C_TooltipInfo.GetBagItem(locationInfo.bag, locationInfo.slot)
    return tooltipInfo
end

function BagsMixin:Refresh()
    CaerdonWardrobeFeatureMixin:Refresh(self)
    self.forceFullUpdate = true
    for i = 1, NUM_TOTAL_BAG_FRAMES + 1, 1 do
        local frame = _G["ContainerFrame" .. i]
        if (frame:IsShown()) then
            self:OnUpdateItems(frame)
        end
    end

    if ContainerFrameCombinedBags:IsShown() then
        self:OnUpdateItems(ContainerFrameCombinedBags)
    end
    self.forceFullUpdate = false
end

function BagsMixin:OnUpdateSearchResults(frame)
    for i, button in frame:EnumerateValidItems() do
        local isFiltered
        local itemInfo = C_Container.GetContainerItemInfo(button:GetBagID(), button:GetID())
        if itemInfo then
            isFiltered = itemInfo.isFiltered
        end

        CaerdonWardrobe:SetItemButtonMogStatusFilter(button, isFiltered)
    end
end

function BagsMixin:OnUpdateItems(frame)
    for i, button in frame:EnumerateValidItems() do
        local slot, bag = button:GetSlotAndBagID()
        local shouldUpdate = true

        -- Skip slots whose item hasn't changed since last processing,
        -- unless a full refresh was requested (e.g. transmog collection update)
        -- or caches were invalidated since this button was last processed
        -- (e.g. equipped gear changed via gear set swap).
        if not self.forceFullUpdate then
            local itemID = C_Container.GetContainerItemID(bag, slot)
            local cachedID = CaerdonWardrobe:GetButtonItemID(button)
            if itemID == nil and cachedID ~= nil then
                -- Slot was emptied — clear cached state so the item is
                -- properly re-processed if it returns to this slot.
                CaerdonWardrobe:ClearButtonState(button)
            elseif itemID == cachedID and itemID ~= nil then
                checkLocation:SetBagAndSlot(bag, slot)
                local stackCount = C_Item.GetStackCount(checkLocation)
                if CaerdonWardrobe:GetButtonLocationKey(button) == SlotKey(bag, slot)
                    and CaerdonWardrobe:GetButtonStackCount(button) == stackCount
                    and CaerdonWardrobe:GetButtonRefreshGeneration(button) == CaerdonWardrobe:GetRefreshGeneration() then
                    shouldUpdate = false
                end
            end
        end

        if shouldUpdate then
            checkLocation:SetBagAndSlot(bag, slot)
            if C_Item.DoesItemExist(checkLocation) then
                CaerdonWardrobe:SetButtonStackCount(button, C_Item.GetStackCount(checkLocation))
            end
            local item = CaerdonItem:CreateFromBagAndSlot(bag, slot)
            CaerdonWardrobe:UpdateButton(button, item, self, {
                bag = bag,
                slot = slot
            }, {
            })
        end
    end
end

CaerdonWardrobe:RegisterFeature(BagsMixin)
