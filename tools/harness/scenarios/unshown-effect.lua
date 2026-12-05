-- An effect the tooltip does not show keeps a learned piece (CaerdonItem.lua,
-- GetUnshownSpellID and the equipment branch of GetCaerdonStatus).
--
-- The Argent Dawn Commission 12846 has to be worn to loot Scourgestones, and its tooltip says
-- nothing of it: no use, no "Equip:" line. With two better trinkets worn it was "sellable".
-- The client names a spell for an item whatever its tooltip shows
-- (C_Item.GetFirstTriggeredSpellForItem); one that is not the use and is on no line of the
-- tooltip is such an effect, and keeps the piece against a better one worn too.
--
-- A trinket with a use or an effect it shows is kept against better ones worn as well (Carrot
-- on a Stick 11122): item level alone does not outdo it. Another slot's piece is outdone as
-- before, and so is a trinket whose "Equip:" line is a stat.
--
-- The game is hand-made. What is a Forever client's (build 1.60.1.71309, two exports): the
-- Commission's quality, level, price, its lines and its spell 17670, which is no use and has
-- no line; Luffa 19141, for which the client names the spell of its use line; and the line of
-- the Carrot's effect as a comparison quoted it. Not seen: a spell named for a piece that has
-- it on an "Equip:" line, the type and spell of the Carrot's line, and anything on retail.
--
-- Real code: the addon's item side, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 54 }

    local SLOT, FLAVOR, ON_USE, ON_EQUIP = 21, 37, 44, 45
    local GREEN = { r = 0, g = 1, b = 0 }
    local function Spell(text, lineType, spellID)
        return { text = text, type = lineType, r = GREEN.r, g = GREEN.g, b = GREEN.b, spellID = spellID }
    end
    local BADGE_LINES = { { text = "Unique" }, { text = "Trinket", type = SLOT },
        { text = "\"Equipping this badge is an indication of service to the Argent Dawn.\"", type = FLAVOR,
            r = 1, g = 0.82, b = 0 } }
    local LUFFA_LINE = Spell("Use: Removes 1 Bleed effect. While in or on Water, removes all Bleed, Disease, " ..
        "and Poison effects. (5 Min Cooldown)", ON_USE, 23595)

    local function Trinket(name, more)
        local item = { name = name, quality = 2, level = 50, minLevel = 0, type = "Armor", subType = "Miscellaneous",
            stack = 1, equipLoc = "INVTYPE_TRINKET", price = 9347, classID = 4, subClassID = 0, bindType = 1,
            tooltip = { { text = "Trinket", type = SLOT } } }
        for key, value in pairs(more or {}) do
            item[key] = value
        end
        return item
    end

    local ITEMS = {
        -- The Commission: the client's spell for it is no use and on no line.
        [12846] = Trinket("Argent Dawn Commission", { quality = 1, level = 1, price = 0, triggered = 17670,
            tooltip = BADGE_LINES }),
        -- The same badge with no spell: what the rule is not asked to keep.
        [981001] = Trinket("Plain Badge", { quality = 1, level = 1, price = 0, tooltip = BADGE_LINES }),
        -- Luffa: the spell is its use's, on its use line.
        [19141] = Trinket("Luffa", { spell = { name = "Luffa", id = 23595, friendly = true },
            tooltip = { { text = "Unique-Equipped" }, { text = "Trinket", type = SLOT }, LUFFA_LINE } }),
        -- A spell on an "Equip:" line: shown, so an effect like any other. The Carrot's line.
        [981002] = Trinket("Riding Charm", { triggered = 48776,
            tooltip = { { text = "Trinket", type = SLOT }, Spell("Equip: Increases mount speed by 3%.", ON_EQUIP, 48776) } }),
        -- A use that is shown and a spell beside it that is not.
        [981003] = Trinket("Odd Charm", { spell = { name = "Glow", id = 90003 }, triggered = 90004,
            tooltip = { { text = "Trinket", type = SLOT }, Spell("Use: You glow for 10 min.", ON_USE, 90003) } }),
        -- A ring with such a spell that vendors pay for, and one that is kept for another
        -- reason before the question is reached (an effect it shows, and it ties what is worn).
        [981004] = { name = "Quiet Band", quality = 2, level = 30, minLevel = 0, type = "Armor",
            subType = "Miscellaneous", stack = 1, equipLoc = "INVTYPE_FINGER", price = 4000, classID = 4,
            subClassID = 0, bindType = 1, triggered = 90005, tooltip = { { text = "+5 Spirit" } } },
        [981005] = { name = "Swift Band", quality = 2, level = 55, minLevel = 0, type = "Armor",
            subType = "Miscellaneous", stack = 1, equipLoc = "INVTYPE_FINGER", price = 4000, classID = 4,
            subClassID = 0, bindType = 1, triggered = 90006,
            tooltip = { Spell("Equip: Increases ranged attack speed by 10%.", ON_EQUIP, 90007) } },
        -- The same line and spell on a ring, and a trinket whose "Equip:" line is a stat.
        [981006] = { name = "Riding Band", quality = 2, level = 30, minLevel = 0, type = "Armor",
            subType = "Miscellaneous", stack = 1, equipLoc = "INVTYPE_FINGER", price = 4000, classID = 4,
            subClassID = 0, bindType = 1, triggered = 48776,
            tooltip = { Spell("Equip: Increases mount speed by 3%.", ON_EQUIP, 48776) } },
        [981007] = Trinket("Battle Charm", { tooltip = { { text = "Trinket", type = SLOT },
            { text = "Equip: +12 Attack Power.", r = 0, g = 1, b = 0 } } }),
        -- Luffa a second time, to be worn while the first lies in the bags.
        [981008] = Trinket("Luffa", { spell = { name = "Luffa", id = 23595, friendly = true },
            tooltip = { { text = "Unique-Equipped" }, { text = "Trinket", type = SLOT }, LUFFA_LINE } }),
        -- Worn: trinkets and rings above every candidate but the last, which ties them.
        [981900] = Trinket("Worn Charm", { level = 55, tooltip = { { text = "+4 Stamina" } } }),
        [981901] = { name = "Worn Band", quality = 2, level = 55, minLevel = 0, type = "Armor",
            subType = "Miscellaneous", stack = 1, equipLoc = "INVTYPE_FINGER", price = 4000, classID = 4,
            subClassID = 0, bindType = 1, tooltip = { { text = "+4 Stamina" } } },
    }
    local WORN = { [13] = 981900, [14] = 981900, [11] = 981901, [12] = 981901 }

    local function Start(flavor)
        local game = H.StockGame(TOON, ITEMS)
        local function Worn(location)
            return type(location) == "table" and location.IsEquipmentSlot and location:IsEquipmentSlot()
                and WORN[location:GetEquipmentSlot()] or nil
        end
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("GetInventoryItemID", function(_, slot) return WORN[slot] end)
        game:Set("GetInventoryItemLink", function(_, slot) return WORN[slot] and game.Link(WORN[slot]) or nil end)
        game:Set("C_Item.DoesItemExist", function(location) return Worn(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Worn(location) and game.Link(Worn(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Worn(location) end)
        game:Set("C_Item.GetItemQuality", function(location) return Worn(location) and ITEMS[Worn(location)].quality end)
        game:Set("C_Item.GetItemName", function(location) return Worn(location) and ITEMS[Worn(location)].name end)
        game:Set("C_Item.IsBound", function() return false end)
        game:Set("C_Item.GetCurrentItemLevel", function(location) return Worn(location) and ITEMS[Worn(location)].level end)
        game:Set("C_TooltipInfo.GetInventoryItem", function(_, slot)
            return WORN[slot] and hyperlink(game.Link(WORN[slot])) or nil
        end)
        game:Set("GetInstanceInfo", function() return "Elsewhere", "none" end)
        -- How often the client is asked for an item's spell, and with which quality.
        local asked, qualities = {}, {}
        local triggered = game.names["C_Item.GetFirstTriggeredSpellForItem"]
        game:Set("C_Item.GetFirstTriggeredSpellForItem", function(itemID, quality)
            asked[itemID] = (asked[itemID] or 0) + 1
            qualities[itemID] = quality
            return triggered(itemID, quality)
        end)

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
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")
        return client, asked, qualities
    end

    local function Judge(client, itemID)
        local item = client.env.CaerdonItem:CreateFromItemID(itemID)
        local loaded = false
        item:ContinueOnItemLoad(function() loaded = true end)
        client:TickUntil(function() return loaded end, 10)
        local ready, status, transmogInfo
        client:TickUntil(function()
            local _
            ready, status, _, _, transmogInfo = item:GetCaerdonStatus()
            return ready
        end, 10)
        return status, item, transmogInfo or {}
    end

    -- The client has the function on both flavors, and the rule is the same on both.
    for _, flavor in ipairs({ "forever", "retail" }) do
        local client, asked, qualities = Start(flavor)
        local label = flavor .. ", "

        local status, badge, info = Judge(client, 12846)
        Equal(info.betterItemEquipped, true, label .. "commission: both worn trinkets are of a higher level")
        Equal(badge:GetHasUse(), false, label .. "commission: it has no use")
        Equal(badge:GetUnshownSpellID(), 17670, label .. "commission: its spell is on no line of its tooltip")
        Equal(status, "collected", label .. "commission: and that keeps it")
        Equal(qualities[12846], 1, label .. "commission: the client is asked with the item's quality")

        local plainStatus, plain = Judge(client, 981001)
        Equal(plain:GetUnshownSpellID(), nil, label .. "the same badge with no spell: nothing unshown")
        Equal(plainStatus, "sellable", label .. "the same badge with no spell: sellable, as before")

        local luffaStatus, luffa = Judge(client, 19141)
        Equal(luffa:GetUnshownSpellID(), nil, label .. "luffa: the spell the client names is its use")
        Equal(luffaStatus, "collected", label .. "luffa: a trinket with a use is not outdone by item level")

        local ridingStatus, riding = Judge(client, 981002)
        Equal(riding:GetUnshownSpellID(), nil, label .. "a spell on an equip line is shown")
        Equal(ridingStatus, "collected", label .. "a trinket with an effect it shows is not outdone by item level")
        Equal((Judge(client, 981006)), "sellable", label .. "the same effect on a ring: outdone, as before")
        -- Only Forever has stat equip lines; on retail the line is an effect (equip-stat-lines.lua).
        Equal((Judge(client, 981007)), flavor == "forever" and "sellable" or "collected",
            label .. "a trinket whose equip line is a stat is outdone as a stat is")

        local oddStatus, odd = Judge(client, 981003)
        Equal(odd:GetUnshownSpellID(), 90004, label .. "a spell beside a use that is another: unshown")
        Equal(oddStatus, "collected", label .. "a spell beside a use that is another keeps the piece")

        Equal((Judge(client, 981004)), "collected", label .. "ring: kept where a vendor pays for it too")

        asked[981005] = nil
        Equal((Judge(client, 981005)), "collected", label .. "a piece kept for an effect it shows")
        Equal(asked[981005], nil, label .. "a piece kept for an effect it shows: the client is not asked")

        -- Without the item's tooltip nothing says the spell is not on it.
        local hyperlink = client.env.C_TooltipInfo.GetHyperlink
        client.env.C_TooltipInfo.GetHyperlink = function() return nil end
        Equal(badge:GetUnshownSpellID(), nil, label .. "no tooltip: no answer")
        client.env.C_TooltipInfo.GetHyperlink = hyperlink
        Equal(badge:GetUnshownSpellID({ lines = {} }), 17670, label .. "a tooltip handed over is the one read")

        -- With a Luffa worn, the one in the bags does nothing the worn one does not.
        WORN[14] = 981008
        client:Fire("PLAYER_EQUIPMENT_CHANGED", 14, false)
        client:Tick(40)
        local twinStatus, _, twinInfo = Judge(client, 19141)
        Equal(twinInfo.identicalToEquipped, true, label .. "luffa beside a worn one: a duplicate")
        Equal(twinStatus, "sellable", label .. "luffa beside a worn one: a duplicate is not kept")
        WORN[14] = 981900

        Equal(#client.errors, 0, label .. "no error reached the error handler")
        for _, message in ipairs(client.errors) do
            print("        error: " .. tostring(message))
        end
    end
end
