-- Only the best upgrade in the bags and the bank keeps its arrow (CaerdonBestUpgrades.lua,
-- Icon.BestUpgradeOnly, and the ranks the equipment code gives each arrow, UpgradeRanks).
--
-- Of the upgrades for one slot the one the toon would put on keeps the arrow: the best in the
-- bags whatever the bank holds, and a piece in the bank only where it beats those. Two-slot
-- kinds fill both slots in order. The statuses stay the upgrades they are; only the drawing
-- changes. Off by default, which draws every upgrade as before.
--
-- The game is hand-made, without Pawn, so every arrow is one for a higher item level. The
-- items' fields follow the weapon-skills scenario's, whose polearm is a Forever export's; the
-- helms and rings and their levels are made up.
--
-- Real code: the addon's item side, core, features/DebugFrame.lua and features/Tooltip.lua,
-- Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 60 }

    local BINDING, SLOT, REQUIREMENT = 20, 21, 43

    local nextSource = 9900
    local function Helm(name, level, minLevel)
        nextSource = nextSource + 1
        return { name = name, quality = 2, level = level, minLevel = minLevel, type = "Armor", subType = "Leather",
            stack = 1, equipLoc = "INVTYPE_HEAD", price = 900, classID = 4, subClassID = 2, bindType = 2,
            tooltip = { { text = "Binds when equipped", type = BINDING, bonding = 7 },
                { text = "Head", type = SLOT, isValidInvSlot = true, isValidItemType = true },
                { text = "Requires Level " .. minLevel, type = REQUIREMENT, level = minLevel, requirementType = 5,
                    usable = minLevel <= TOON.level } },
            appearance = { appearanceID = nextSource - 2000, sourceID = nextSource, collected = true } }
    end
    local function Ring(name, level, minLevel)
        return { name = name, quality = 2, level = level, minLevel = minLevel, type = "Armor", subType = "Miscellaneous",
            stack = 1, equipLoc = "INVTYPE_FINGER", price = 900, classID = 4, subClassID = 0, bindType = 2,
            tooltip = { { text = "Binds when equipped", type = BINDING, bonding = 7 },
                { text = "Finger", type = SLOT, isValidInvSlot = true, isValidItemType = true },
                { text = "Requires Level " .. minLevel, type = REQUIREMENT, level = minLevel, requirementType = 5,
                    usable = minLevel <= TOON.level } } }
    end

    local WORN_HELM, HELM_60, HELM_55, HELM_70, HELM_SOON = 984001, 984002, 984003, 984004, 984005
    local WORN_RING_50, WORN_RING_52, RING_60, RING_58, RING_51 = 984101, 984102, 984103, 984104, 984105
    local ITEMS = {
        [WORN_HELM] = Helm("Worn Helm", 50, 45),
        [HELM_60] = Helm("Helm of Sixty", 60, 55),
        [HELM_55] = Helm("Helm of Fifty-Five", 55, 50),
        [HELM_70] = Helm("Banked Helm", 70, 58),
        -- An upgrade the toon is not of the level for: ranked among such pieces alone.
        [HELM_SOON] = Helm("Helm To Come", 80, 65),
        [WORN_RING_50] = Ring("Worn Ring Fifty", 50, 45),
        [WORN_RING_52] = Ring("Worn Ring Fifty-Two", 52, 47),
        [RING_60] = Ring("Ring of Sixty", 60, 55),
        [RING_58] = Ring("Ring of Fifty-Eight", 58, 53),
        [RING_51] = Ring("Ring of Fifty-One", 51, 46),
    }

    -- The first tab of the toon's bank (Enum.BagIndex.CharacterBankTab_1).
    local BANK_BAG = 6

    local function Start(flavor)
        local carried, stored, bankOpen = {}, {}, false
        local worn = { [1] = WORN_HELM, [11] = WORN_RING_50, [12] = WORN_RING_52 }
        local game = H.StockGame(TOON, ITEMS)
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]

        local function InBag(bag, slot)
            return bag == 0 and carried[slot] or bag == BANK_BAG and bankOpen and stored[slot] or nil
        end
        local function Place(location)
            if type(location) ~= "table" then
                return nil
            end
            if location.IsEquipmentSlot and location:IsEquipmentSlot() then
                return worn[location:GetEquipmentSlot()]
            elseif location.IsBagAndSlot and location:IsBagAndSlot() then
                return InBag(location:GetBagAndSlot())
            end
        end
        local inventoryTypes = { INVTYPE_HEAD = "IndexHeadType", INVTYPE_FINGER = "IndexFingerType" }
        game:Set("GetInventoryItemID", function(_, slot) return worn[slot] end)
        game:Set("GetInventoryItemLink", function(_, slot) return worn[slot] and game.Link(worn[slot]) or nil end)
        game:Set("C_TooltipInfo.GetInventoryItem", function(_, slot)
            return worn[slot] and hyperlink(game.Link(worn[slot])) or nil
        end)
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) end)
        game:Set("C_Item.GetItemQuality", function(location) return Place(location) and ITEMS[Place(location)].quality end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)].name end)
        game:Set("C_Item.IsBound", function() return false end)
        game:Set("C_Item.GetCurrentItemLevel", function(location) return Place(location) and ITEMS[Place(location)].level end)
        game:Set("C_Item.GetItemInventoryType", function(location)
            local id = Place(location)
            return id and game.client.env.Enum.InventoryType[inventoryTypes[ITEMS[id].equipLoc]] or 0
        end)
        game:Set("C_Item.GetItemGUID", function(location)
            if not (location.IsBagAndSlot and location:IsBagAndSlot()) then
                return nil
            end
            local bag, slot = location:GetBagAndSlot()
            return Place(location) and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil
        end)
        game:Set("C_Container.GetContainerNumSlots", function(bag)
            return (bag == 0 or (bag == BANK_BAG and bankOpen)) and 16 or 0
        end)
        game:Set("C_Container.GetContainerNumFreeSlots", function() return 0, 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return InBag(bag, slot) end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return InBag(bag, slot) and game.Link(InBag(bag, slot)) or nil
        end)
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            local id = InBag(bag, slot)
            return id and { itemID = id, stackCount = 1, hyperlink = game.Link(id), isLocked = false,
                quality = ITEMS[id].quality, isReadable = false, hasLoot = false, isBound = false } or nil
        end)
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        game:Set("C_Container.GetContainerItemQuestInfo", function() return { isQuestItem = false, isActive = false } end)
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
            return InBag(bag, slot) and hyperlink(game.Link(InBag(bag, slot))) or nil
        end)
        game:Set("C_Item.GetItemCount", function(itemID, includeBank)
            local count = 0
            for _, id in pairs(carried) do
                count = count + (id == itemID and 1 or 0)
            end
            for _, id in pairs(includeBank and stored or {}) do
                count = count + (id == itemID and 1 or 0)
            end
            return count
        end)
        game:Set("C_Item.GetItemQualityByID", function(itemID) return ITEMS[itemID] and ITEMS[itemID].quality end)
        game:Set("C_Item.GetItemQualityColor", function() return 0.12, 1, 0, "ff1eff00" end)
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")
        Equal(client.env.Enum.BagIndex.CharacterBankTab_1, BANK_BAG, flavor .. ": the container of the bank's first tab")

        local world = { client = client, config = client.env.CaerdonWardrobeConfig, asked = 0 }
        local core = client.env.CaerdonWardrobe
        local askAgainAtSlots = core.AskAgainAtSlots
        function core:AskAgainAtSlots(slots, ...)
            for _ in pairs(slots) do
                world.asked = world.asked + 1
            end
            return askAgainAtSlots(self, slots, ...)
        end

        local function Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        local function Copy(bag, slot)
            return Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
        end
        -- The copy in a slot: its status, and whether it keeps its arrow (nil where it is not
        -- ranked at all), with the module's word on it.
        function world.Slot(slot, bag)
            local item = Copy(bag or 0, slot)
            local ready, status
            client:TickUntil(function()
                ready, status = item:GetCaerdonStatus()
                return ready
            end, 10)
            -- The ranking waits for every piece's verdict and asks again shortly.
            client:Tick(20)
            local info = item:GetBestUpgradeInfo()
            return status, not client.env.CaerdonBestUpgrades:IsOutdone(item), info
        end
        function world.Carry(ids)
            carried = ids
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(20)
        end
        function world.Bank(ids)
            stored = ids
        end
        function world.OpenBank()
            bankOpen = true
            client:Fire("BANKFRAME_OPENED")
            client:Tick(20)
        end
        function world.CloseBank()
            bankOpen = false
            client:Fire("BANKFRAME_CLOSED")
            client:Tick(5)
        end
        function world.Refresh()
            core:RefreshItems("test")
            client:Tick(5)
        end
        function world.Set(on)
            world.config.Icon.BestUpgradeOnly = on
            world.Refresh()
        end
        -- A button that the core was asked to draw a slot's copy on, through a window that shows
        -- the arrow (the Debug Frame's; the bags' feature is not loaded on the item side):
        -- whether it shows it (the upgrade's own picture as the icon, Classic's or a theme's).
        function world.Button(slot, bag)
            local button = client.env.CreateFrame("Button", nil, client.env.UIParent)
            rawset(button, "GetFrameLevel", function() return 3 end)
            local item, feature, locationInfo = Copy(bag or 0, slot), core:GetFeature("DebugFrame"), { bag = bag or 0, slot = slot }
            core:SetupCaerdonButton(button, item, feature, locationInfo, {})
            -- A mock texture keeps nothing: the last picture set on the icon is noted.
            local icon = core:GetCaerdonButton(button).mogStatus
            rawset(icon, "SetTexture", function(self, texture) rawset(self, "caerdonPicture", texture) end)
            core:ProcessItem(button, item, feature, locationInfo, {})
            client:Tick(5)
            return button
        end
        function world.ShowsArrow(button)
            local overlay = core:GetCaerdonButton(button)
            local texture = overlay and rawget(overlay.mogStatus, "caerdonPicture")
            return type(texture) == "string" and (texture:find("JumpUpArrow", 1, true) ~= nil or
                texture:find("upgrade", 1, true) ~= nil)
        end
        function world.Tooltip(slot, bag)
            local rows = {}
            local tooltip = { AddLine = function(_, text) rows[#rows + 1] = H.PlainRowIcons(text) end,
                AddDoubleLine = function(_, left, right)
                    -- The arrow is the button's, yellow (no row icon of the harness's names it).
                    left = left:gsub("|TInterface\\Buttons\\JumpUpArrow:[%d:]+:255:255:0|t", "(arrow)")
                    rows[#rows + 1] = H.PlainRowIcons(left) .. " => " .. H.PlainRowIcons(right)
                end,
                GetPrimaryTooltipData = function() return { lines = {} } end }
            namespace.Tooltip:AddBetterUpgrade(tooltip, Copy(bag or 0, slot))
            return table.concat(rows, "; ")
        end
        function world.Export(slot, bag)
            local feature = core:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(Copy(bag or 0, slot))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Best Upgrade]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside then
                    section[#section + 1] = (line:gsub("^%s+", ""))
                end
            end
            return table.concat(section, "; ")
        end
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. ": no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    for _, flavor in ipairs({ "forever", "retail" }) do
        local world = Start(flavor)
        local function Label(text)
            return flavor .. ": " .. text
        end
        Equal(world.config.Icon.BestUpgradeOnly, false, Label("default: off, every upgrade keeps its arrow"))
        Equal(world.config.Tooltip.ShowBetterUpgrade, true, Label("default: the tooltip row is on, for when it is switched on"))

        world.Carry({ HELM_60, HELM_55, RING_60, RING_58, RING_51, HELM_SOON })

        -- Off: every upgrade has its arrow, as before.
        local status, keeps, info = world.Slot(2)
        Equal(status, "upgrade", Label("off: the lesser helm is an upgrade"))
        Equal(keeps, true, Label("off: and keeps its arrow"))
        Equal(info, nil, Label("off: and the ranking says nothing"))
        Check(world.ShowsArrow(world.Button(2)), Label("off: its button has the arrow"))

        world.Set(true)
        -- One slot: the better helm keeps it, the lesser loses it and stays an upgrade.
        status, keeps = world.Slot(1)
        Equal(status, "upgrade", Label("on: the best helm is an upgrade"))
        Equal(keeps, true, Label("on: and keeps its arrow"))
        status, keeps, info = world.Slot(2)
        Equal(status, "upgrade", Label("on: the lesser helm is still an upgrade (its status is not touched)"))
        Equal(keeps, false, Label("on: and loses its arrow"))
        Equal(info and info.better[1] and info.better[1].itemID, HELM_60, Label("on: to the better helm"))
        Check(world.ShowsArrow(world.Button(1)), Label("on: the best helm's button has the arrow"))
        Check(not world.ShowsArrow(world.Button(2)), Label("on: the lesser helm's button has none"))

        -- Two slots: the two rings worth wearing keep theirs; the one that would replace
        -- nothing once they are on loses it.
        status, keeps = world.Slot(3)
        Equal(keeps, true, Label("rings: the best keeps its arrow"))
        status, keeps = world.Slot(4)
        Equal(keeps, true, Label("rings: the second best too, for the other slot"))
        status, keeps, info = world.Slot(5)
        Equal(status, "upgrade", Label("rings: the third is an upgrade over the weaker worn ring"))
        Equal(keeps, false, Label("rings: but loses its arrow, both slots taken by better ones"))

        -- An upgrade to come is ranked among such pieces alone: it does not take the arrow from
        -- the helm the toon can wear now, and keeps its own.
        status, keeps = world.Slot(6)
        Equal(status, "upgradeLowSkill", Label("to come: an upgrade the toon is not of the level for"))
        Equal(keeps, true, Label("to come: keeps its mark"))
        Equal((select(2, world.Slot(1))), true, Label("to come: the helm of now keeps its arrow beside it"))

        -- The tooltip says which piece is better, and the export what was ranked.
        Equal(world.Tooltip(2), "(arrow) Better in your bags => Helm of Sixty", Label("tooltip: the better piece, in the bags"))
        Equal(world.Tooltip(1), "", Label("tooltip: nothing on the piece that keeps its arrow"))
        world.config.Tooltip.ShowBetterUpgrade = false
        Equal(world.Tooltip(2), "", Label("tooltip: switched off, no row"))
        world.config.Tooltip.ShowBetterUpgrade = true
        local export = world.Export(2)
        Check(export:find("Arrow Given For: level", 1, true) ~= nil, Label("export: what the arrow was given for"))
        Check(export:find("level: 55.00 against 50.00 in slots 1", 1, true) ~= nil, Label("export: its numbers"))
        Check(export:find("This Copy Keeps Its Arrow: false", 1, true) ~= nil, Label("export: the verdict"))
        Check(export:find("Helm of Sixty", 1, true) ~= nil, Label("export: the piece that keeps it"))

        -- The best helm leaves the bags: the lesser one is now the best, and its button is asked
        -- for again by the ranking, as no window redraws a slot that did not change.
        local before = world.asked
        world.Carry({ [2] = HELM_55, [3] = RING_60, [4] = RING_58, [5] = RING_51, [6] = HELM_SOON })
        Check(world.asked > before, Label("a piece leaves: the slots whose arrow changes are asked for again"))
        Equal((select(2, world.Slot(2))), true, Label("a piece leaves: the lesser helm is the best now"))
        before = world.asked
        world.Carry({ [2] = HELM_55, [3] = RING_60, [4] = RING_58, [5] = RING_51, [6] = HELM_SOON })
        Equal(world.asked, before, Label("the same pieces: nothing asked again"))
        world.Carry({ HELM_60, HELM_55, RING_60, RING_58, RING_51, HELM_SOON })

        -- The bank: closed, it counts for nothing. Open, its better helm keeps its arrow, and
        -- the bags' best keeps its own, as the bank is not always at hand.
        world.Bank({ HELM_70, HELM_55 })
        world.OpenBank()
        status, keeps = world.Slot(1, BANK_BAG)
        Equal(status, "upgrade", Label("bank: the banked helm is an upgrade"))
        Equal(keeps, true, Label("bank: it beats the bags' best and keeps its arrow"))
        Equal((select(2, world.Slot(1))), true, Label("bank: the bags' best keeps its arrow too"))
        Equal((select(2, world.Slot(2, BANK_BAG))), false, Label("bank: a lesser helm in the bank has none"))
        Equal(world.Tooltip(2), "(arrow) Better in your bank => Banked Helm",
            Label("bank: the bags' lesser helm names the best, in the bank"))
        world.Bank({ HELM_55 })
        world.client:Fire("PLAYERBANKSLOTS_CHANGED", 1)
        world.client:Tick(20)
        Equal((select(2, world.Slot(1, BANK_BAG))), false,
            Label("bank: a banked helm worse than the bags' best has no arrow"))
        world.CloseBank()
        world.Refresh()
        Equal((select(2, world.Slot(1))), true, Label("bank closed: the bags' best as before"))

        world.Set(false)
        Equal((select(2, world.Slot(2))), true, Label("off again: the lesser helm has its arrow back"))
        world.NoErrors(flavor)
    end
end
