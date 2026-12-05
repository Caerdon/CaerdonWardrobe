-- A piece of equipment that binds as a quest's item is never "sellable" as gear
-- (CaerdonItem.lua, IsQuestBound and the equipment branch of GetCaerdonStatus).
--
-- Torch of Retribution 10515 is used on the Sentry Braziers. The client has it as Armor that
-- goes in the two-hand slot, at item level 1, so the equipment branch judged it: a better
-- weapon worn made it redundant, which outranks its use, and both quests the quest data
-- knows for it were done, so no quest icon stood in the way. It was "sellable" while a quest
-- line the data does not name still asked for it. That it binds as a quest's item is the
-- client's own word that it is a quest's tool and no gear.
--
-- The game is hand-made. What is a Forever client's (build 1.60.1.71309, one export): the
-- torch's quality, level, class, slot, price, bind type, its lines with their types and its
-- use spell, which the client calls neither harmful nor helpful. Not the client's: its
-- appearance, which is made up as a known one, and every other piece. Not seen: retail.
--
-- Real code: the addon's item side, Blizzard's base files from the mirror.

return function(H, S)
    local Equal = S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 54 }

    local BINDING, SLOT, FLAVOR, ON_USE = 20, 21, 37, 44
    local QUEST_BOUND, ON_ACQUIRE = 4, 1
    local QUEST_LINE = { text = "Quest Item", type = BINDING, bonding = 0 }
    local USE_LINE = { text = "Use: Use on a Sentry Brazier.", type = ON_USE, r = 0, g = 1, b = 0, spellID = 12534 }
    local HOSTILE_LINE = { text = "Use: Decrease the armor of target by 50 for 1 min.", type = ON_USE,
        r = 0, g = 1, b = 0, spellID = 9176 }
    local FLAVOR_LINE = { text = "\"The flame never falters\"", type = FLAVOR, r = 1, g = 0.82, b = 0 }
    local TWO_HAND = { text = "Two-Hand", type = SLOT }

    local nextSource = 7700
    local function Piece(name, more)
        nextSource = nextSource + 1
        local item = { name = name, quality = 1, level = 1, minLevel = 0, type = "Armor", subType = "Miscellaneous",
            stack = 1, equipLoc = "INVTYPE_2HWEAPON", price = 0, classID = 4, subClassID = 0, bindType = QUEST_BOUND,
            appearance = { appearanceID = nextSource - 2000, sourceID = nextSource, collected = true } }
        for key, value in pairs(more or {}) do
            item[key] = value
        end
        return item
    end

    local ITEMS = {
        -- The torch of the export.
        [10515] = Piece("Torch of Retribution", { spell = { name = "Flames of Retribution", id = 12534 },
            tooltip = { QUEST_LINE, { text = "Unique" }, TWO_HAND, USE_LINE, FLAVOR_LINE } }),
        -- The same piece bound as gear is: what the rule is not asked to keep.
        [982001] = Piece("Plain Torch", { bindType = ON_ACQUIRE, spell = { name = "Flames", id = 12534 },
            tooltip = { { text = "Unique" }, TWO_HAND, USE_LINE, FLAVOR_LINE } }),
        -- A quest's piece with nothing on it: no use, no effect.
        [982002] = Piece("Quest Banner", { tooltip = { QUEST_LINE, TWO_HAND } }),
        -- And one that a vendor pays for, with a use aimed at an enemy: nothing else keeps it.
        [982003] = Piece("Quest Brand", { price = 500, spell = { name = "Holy Flame", id = 9176, hostile = true },
            tooltip = { QUEST_LINE, TWO_HAND, HOSTILE_LINE } }),
        -- Worn: a two-handed sword far above them all.
        [982900] = { name = "Worn Greatsword", quality = 2, level = 50, minLevel = 45, type = "Weapon",
            subType = "Two-Handed Swords", stack = 1, equipLoc = "INVTYPE_2HWEAPON", price = 900, classID = 2,
            subClassID = 8, bindType = 1, tooltip = { { text = "+9 Stamina" } },
            appearance = { appearanceID = 5698, sourceID = 7698, collected = true } },
    }
    local WORN = { [16] = 982900 }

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
        game:Set("C_Item.GetItemInventoryType", function(location)
            return Worn(location) and game.client.env.Enum.InventoryType.Index2HweaponType or 0
        end)
        game:Set("GetInstanceInfo", function() return "Elsewhere", "none" end)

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
        Equal(client.env.Enum.ItemBind.Quest, QUEST_BOUND, flavor .. ": the client's bind type of a quest's item")
        return client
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

    -- The bind type is the same number on both flavors, and the rule is the same on both.
    for _, flavor in ipairs({ "forever", "retail" }) do
        local client = Start(flavor)
        local label = flavor .. ", "

        local status, torch, info = Judge(client, 10515)
        Equal(info.betterItemEquipped, true, label .. "torch: the worn weapon is of a higher level")
        Equal(torch:GetHasUse(), true, label .. "torch: it has a use")
        Equal(torch:HasHostileUse(), false, label .. "torch: which is not aimed at an enemy")
        Equal(torch:IsQuestBound(), true, label .. "torch: it binds as a quest's item")
        Equal(status, "collected", label .. "torch: a quest's piece is not outdone by a better one worn")

        local plainStatus, plain, plainInfo = Judge(client, 982001)
        Equal(plain:IsQuestBound(), false, label .. "the same piece bound as gear: no quest's piece")
        Equal(plainInfo.betterItemEquipped, true, label .. "the same piece bound as gear: outdone as well")
        Equal(plainStatus, "sellable", label .. "the same piece bound as gear: sellable, as before")

        Equal((Judge(client, 982002)), "collected", label .. "a quest's piece with no use and no effect is kept")
        Equal((Judge(client, 982003)), "collected",
            label .. "a quest's piece a vendor pays for, its use aimed at an enemy, is kept")

        Equal(#client.errors, 0, label .. "no error reached the error handler")
        for _, message in ipairs(client.errors) do
            print("        error: " .. tostring(message))
        end
    end
end
