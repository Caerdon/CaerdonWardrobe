-- The locked icon of a copy in the bags: a lockbox, and a lock with nothing behind it.
--
-- The game is hand-made. The practice lock's tooltip lines are those of a Forever rogue's
-- export, and a picked copy loses the "Locked" line in its slot as seen there. The red line of a toon that cannot pick (type 41) is a lockbox's.
--
-- Real code: the addon's item side, Blizzard's base files from the mirror.

return function(H, S)
    local Equal = S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Rogue", classFile = "ROGUE", race = "Human",
        faction = "Alliance", level = 20 }
    local PRACTICE, RED, BOX, PEBBLE = 6712, 993001, 993002, 993003

    local function Thing(name, lineType)
        return { name = name, quality = 1, level = 20, minLevel = 0, type = "Miscellaneous", subType = "Junk",
            stack = 1, price = 12, classID = 15, subClassID = 0,
            tooltip = lineType and { { text = "Locked", type = lineType, r = 1, g = lineType == 41 and 0.125 or 1,
                b = lineType == 41 and 0.125 or 0 }, { text = "Requires Pick Lock (1)", type = lineType } } or nil }
    end
    local ITEMS = { [PRACTICE] = Thing("Practice Lock", 0), [RED] = Thing("Stiff Lock", 41),
        [BOX] = Thing("Small Lockbox", 0), [PEBBLE] = Thing("Pebble") }

    -- slot -> { id, loot, picked }
    local BAG = { { PRACTICE }, { PRACTICE, picked = true }, { RED }, { BOX, loot = true },
        { BOX, loot = true, picked = true }, { PEBBLE } }

    local game = H.StockGame(TOON, ITEMS)
    local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
    local read = {}
    game:Set("C_TooltipInfo.GetBagItem", function(_, slot)
        read[slot] = (read[slot] or 0) + 1
        if BAG[slot].picked then
            return { lines = { { type = 22, leftText = ITEMS[BAG[slot][1]].name } } }
        end
        return hyperlink(game.Link(BAG[slot][1]))
    end)
    game:Set("C_Container.GetContainerItemInfo", function(_, slot)
        local copy = BAG[slot]
        return copy and { itemID = copy[1], stackCount = 1, hyperlink = game.Link(copy[1]), isLocked = false,
            quality = 1, isReadable = false, hasLoot = copy.loot == true } or nil
    end)
    game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
    game:Set("C_Item.GetStackCount", function() return 1 end)

    local client = H.Client.New({ flavor = "forever", provider = game })
    game.client = client
    H.LoadBlizzardBase(client)
    local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
    client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
    rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
    -- The game's bag frames, which the bags feature hooks: none of them is open here.
    rawset(client.env, "NUM_TOTAL_BAG_FRAMES", -1) -- the feature counts to one more
    local combined = client:NewFrame("Frame", "ContainerFrameCombinedBags")
    combined:Hide()
    function combined:UpdateItems() end
    function combined:UpdateSearchResults() end
    rawset(client.env, "ContainerFrameCombinedBags", combined)
    rawset(client.env, "EventRegistry", { RegisterCallback = function() end })
    client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Bags.lua", namespace)
    local Window = {}
    function Window:GetName() return "Other Bags" end
    function Window:Init() end
    function Window:GetTooltipData() end
    function Window:GetDisplayInfo() return {} end
    client.env.CaerdonWardrobe:RegisterFeature(Window)
    client:Fire("ADDON_LOADED", "CaerdonWardrobe")
    client:Fire("VARIABLES_LOADED")
    client:Fire("PLAYER_LOGIN")
    client:Fire("PLAYER_ENTERING_WORLD", true, false)
    client:Tick(40)

    local function InBags(slot)
        local item = client.env.CaerdonItem:CreateFromItemID(BAG[slot][1])
        local loaded = false
        item:ContinueOnItemLoad(function() loaded = true end)
        client:TickUntil(function() return loaded end, 10)
        local location = {
            GetBagAndSlot = function() return 0, slot end,
            HasAnyLocation = function() return true end,
            IsBagAndSlot = function() return true end,
        }
        function item:HasItemLocationBankOrBags() return true end
        function item:GetItemLocation() return location end
        return item
    end
    local function Status(item)
        local ready, status
        client:TickUntil(function()
            ready, status = item:GetCaerdonStatus()
            return ready
        end, 10)
        return ready and (status or "") or "<not ready>"
    end

    local lock = InBags(1)
    Equal(Status(lock), "locked", "practice lock: locked while its slot says so")
    Equal(Status(InBags(2)), "sellable", "practice lock: one that is picked is to sell, by the same link")
    Equal(Status(lock), "locked", "practice lock: and the first is still locked")
    BAG[1].picked = true
    Equal(Status(lock), "sellable", "practice lock: picked where it lies, it is to sell with no refresh")
    BAG[1].picked = nil
    Equal(Status(InBags(3)), "locked", "practice lock: locked too where the line is an error line")
    BAG[3].picked = true
    Equal(Status(InBags(3)), "", "another lock with no loot: no icon once picked, never one to sell")
    BAG[3].picked = nil
    Equal(Status(InBags(4)), "locked", "lockbox: locked")
    Equal(Status(InBags(5)), "openable", "lockbox: openable once picked")
    read = {}
    Equal(Status(InBags(6)), "", "pebble: no icon")
    Equal(read[6], nil, "pebble: and its slot's tooltip is not read for a lock")

    -- Another addon's bags, which hear nothing of a picked lock: Pick Lock itself has the
    -- locked icons asked for again, and again where the slot still says "Locked" at first.
    local core = client.env.CaerdonWardrobe
    local window = core:GetFeature("Other Bags")
    -- The drawing is noted and not made (scenarios/draw-path.lua has the real one).
    function core:SetItemButtonStatus(button, _, _, _, _, status)
        if status ~= "waiting" then
            self:GetCaerdonButton(button).caerdonDrawnStatus = status
        end
    end
    function core:SetItemButtonBindType() end
    function core:SetItemButtonMogStatusFilter() end
    local buttons = {}
    for slot = 1, 3 do
        buttons[slot] = client:NewFrame("Button")
        core:UpdateButton(buttons[slot], InBags(slot), window, { bag = 0, slot = slot }, {})
    end
    client:Tick(40)
    local function Drawn(slot) return core:GetCaerdonButton(buttons[slot]).caerdonDrawnStatus or "" end
    Equal(Drawn(1) .. "/" .. Drawn(2) .. "/" .. Drawn(3), "locked/sellable/locked", "window: the two locked ones show it")
    client:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1804)
    BAG[1].picked = true
    client:TickUntil(function() return Drawn(1) == "sellable" end, 5)
    Equal(Drawn(1), "sellable", "window: the picked one is to sell with no word from the bags")
    Equal(Drawn(3), "locked", "window: the other keeps it")
    client:Tick(200)
    BAG[1].picked = nil
    core:UpdateButton(buttons[1], InBags(1), window, { bag = 0, slot = 1 }, {})
    client:Tick(40)
    Equal(Drawn(1), "locked", "window: a new lock in its place")
    client:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 1804)
    client.env.C_Timer.After(0.8, function() BAG[1].picked = true end)
    client:TickUntil(function() return Drawn(1) == "sellable" end, 5)
    Equal(Drawn(1), "sellable", "window: so is one whose slot says so late")
    BAG[1].picked = nil

    -- Of a lock its quests take one of, one copy has the quest icon and the picked ones beyond
    -- it are to sell. The quest's word is hand-made; the plan for the piles is the addon's.
    game:Set("C_Container.GetContainerNumSlots", function(bag) return bag == 0 and #BAG or 0 end)
    game:Set("C_Container.GetContainerItemID", function(bag, slot) return bag == 0 and BAG[slot] and BAG[slot][1] or nil end)
    core:RefreshItems("test")
    local function Wanted(slot)
        local item = InBags(slot)
        function item:GetQuestItemInfo() return { hasQuestValue = true, needed = 1, quests = {} } end
        return item
    end
    BAG[1].picked = true
    Equal(Status(Wanted(1)) .. "/" .. Status(Wanted(2)), "quest/sellable", "writ: one picked lock is kept, the other is to sell")
    BAG[2].picked = nil
    Equal(Status(Wanted(1)) .. "/" .. Status(Wanted(2)), "quest/locked", "writ: a spare that is still locked says so")
    BAG[1].picked, BAG[2].picked = nil, true
    core:RefreshItems("test")

    -- The auction house's price is for a lock still to pick, and the player's rule keeps one.
    local picked = InBags(2)
    function picked:GetAuctionValueInfo() return { shouldAuction = true } end
    rawset(client.env.CaerdonWardrobeConfig.Icon, "ShowAuctionValue", true)
    core:RefreshItems("test")
    Equal(Status(picked), "sellable", "picked: a vendor's, whatever the auction house pays")
    local _, _, _, result = picked:GetCaerdonStatus()
    Equal(result.spareRule, "pickedLock", "picked: by its own rule")
    Equal((client.env.CaerdonItem:GetSpareRuleText(result.spareRule)), "Already picked", "picked: which has its words")
    core:RefreshItems("test")
    local kept = InBags(2)
    function kept:GetItemRuleInfo() return { isKept = true } end
    Equal(Status(kept), "", "picked: nothing on one the player's rule keeps")
    core:RefreshItems("test")

    -- What else the item is keeps its icon.
    local binding = { hasLockLine = true }
    for status, expected in pairs({ collected = "locked", oldexpansion = "locked", quest = "quest",
        sellable = "sellable", auction = "auction", send = "send", own = "own" }) do
        Equal((lock:GetCopyStatus(status, binding)), expected, "a lock with nothing in it over " .. status)
    end
    Equal(#client.errors, 0, "no error reached the error handler (" .. tostring(client.errors[1]) .. ")")
end
