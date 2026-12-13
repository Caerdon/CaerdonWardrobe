-- The auction icon on consumables, and the option that keeps it off them
-- (Icon.AuctionConsumables).
--
-- A consumable gets the auction icon by one way only: a rule calls it one to sell (food the
-- toon has outgrown here) and the auction house pays enough more than a vendor. With the option
-- off it stays one to sell, with the sell icon. Nothing else changes: a trade good keeps its
-- auction icon, and so would gear or a recipe.
--
-- The game is hand-made: a warrior with two breads and a raw meat, and an auction addon with
-- one price for everything.
--
-- Real code: the addon's item side and core, the export, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Warrior", classFile = "WARRIOR", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local ON_USE = 44
    local function Food(name, level, minLevel, amount)
        return { name = name, quality = 1, level = level, minLevel = minLevel, type = "Consumable",
            subType = "Food & Drink", stack = 20, price = 25, classID = 0, subClassID = 5,
            tooltip = { { text = ("Use: Restores %d health over 27 sec.  Must remain seated while eating."):format(amount),
                type = ON_USE, r = 0, g = 1, b = 0 } } }
    end
    local BREAD, OLD_BREAD, MEAT = 970001, 970002, 970003
    local ITEMS = {
        [BREAD] = Food("Spice Bread", 35, 25, 841),
        [OLD_BREAD] = Food("Old Bread", 15, 5, 243),
        [MEAT] = { name = "Chunk of Test Meat", quality = 1, level = 1, minLevel = 0, type = "Tradeskill", subType = "Meat",
            stack = 20, price = 10, classID = 7, subClassID = 8 },
    }
    -- At 4s apiece four of either clear the bar of a toon of 33 (8s 25c) with room to spare.
    local PRICE = 400
    local BAGS = { { BREAD, 11 }, { OLD_BREAD, 4 }, { MEAT, 4 } }

    for _, flavor in ipairs({ "forever", "retail" }) do
        local bags = {}
        local game = H.StockGame(TOON, ITEMS)
        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                local bag, slot = location:GetBagAndSlot()
                return bag == 0 and bags[slot] and bags[slot].id or nil
            end
        end
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)].name end)
        game:Set("C_Item.IsBound", function() return false end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return bag == 0 and #bags or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return bag == 0 and bags[slot] and bags[slot].id or nil end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return bag == 0 and bags[slot] and game.Link(bags[slot].id) or nil
        end)
        game:Set("C_Item.GetItemCount", function(itemID)
            local count = 0
            for _, stack in ipairs(bags) do
                count = count + (stack.id == itemID and stack.count or 0)
            end
            return count
        end)
        game:Set("Auctionator.API.v1.GetAuctionPriceByItemLink", function() return PRICE end)
        game:Set("Auctionator.API.v1.GetAuctionAgeByItemLink", function() return 0 end)
        game:Set("Auctionator.API.v1.RegisterForDBUpdate", function() end)
        -- What the rest of the export asks for and this client has no answer to.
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
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")

        local env = client.env
        local core, config = env.CaerdonWardrobe, env.CaerdonWardrobeConfig
        local function Item(itemID)
            local item = env.CaerdonItem:CreateFromItemID(itemID)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        local function Status(itemID)
            local item = Item(itemID)
            local ready, status
            client:TickUntil(function()
                ready, status = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status
        end
        local function Refresh()
            core:RefreshItems("test")
            client:Tick(5)
        end
        -- The export's auction section, its lines joined.
        local function Section(itemID)
            local payload = core:GetFeature("DebugFrame"):BuildClipboardPayload(Item(itemID))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Auction Value]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside then
                    section[#section + 1] = (line:gsub("^%s+", ""))
                end
            end
            return table.concat(section, "; ")
        end
        local function Has(text, part) return text:find(part, 1, true) ~= nil end

        for index, stack in ipairs(BAGS) do
            bags[index] = { id = stack[1], count = stack[2] }
        end
        client:Fire("BAG_UPDATE_DELAYED")
        client:Tick(5)

        -- As it was: outgrown food that pays is one to list.
        Equal(config.Icon.AuctionConsumables, true, flavor .. ": the option is on by default")
        Equal(Status(OLD_BREAD), "auction", flavor .. ": outgrown food that pays has the auction icon")
        Equal(Status(BREAD), "collected", flavor .. ": the food that is kept has none")
        Equal(Status(MEAT), "auctionGoods", flavor .. ": a trade good that pays has it")
        local section = Section(OLD_BREAD)
        Check(Has(section, "On Consumables Setting: true"), flavor .. ": the export has the setting (" .. section .. ")")
        Check(Has(section, "Kept From The Icon As A Consumable: false"), flavor .. ": and that the food is not kept from it")

        -- Off: the food is still one to sell, at a vendor.
        config.Icon.AuctionConsumables = false
        Refresh()
        Equal(Status(OLD_BREAD), "sellable", flavor .. ": option off: outgrown food keeps the sell icon")
        Equal(Status(BREAD), "collected", flavor .. ": option off: the food that is kept is as it was")
        Equal(Status(MEAT), "auctionGoods", flavor .. ": option off: a trade good is no consumable")
        section = Section(OLD_BREAD)
        Check(Has(section, "On Consumables Setting: false"), flavor .. ": option off: the export has the setting")
        Check(Has(section, "Kept From The Icon As A Consumable: true"), flavor .. ": option off: and that the food is kept from it")
        Check(Has(section, "Should Auction: true"), flavor .. ": option off: with the verdict it would have had")
        Check(Has(Section(MEAT), "Kept From The Icon As A Consumable: false"), flavor .. ": option off: the meat is not kept from it")

        -- Settings saved before the option was there read as on.
        config.Icon.AuctionConsumables = nil
        Refresh()
        Equal(Status(OLD_BREAD), "auction", flavor .. ": no value: as with the option on")

        -- The whole auction icon off: the option decides nothing.
        config.Icon.AuctionConsumables = false
        config.Icon.ShowAuctionValue = false
        Refresh()
        Equal(Status(OLD_BREAD), "sellable", flavor .. ": auction icon off: the food is one to sell")
        Equal(Status(MEAT), "", flavor .. ": auction icon off: and the meat has nothing")

        Equal(#client.errors, 0, flavor .. ": no error reached the error handler")
        for _, message in ipairs(client.errors) do
            print("        error: " .. tostring(message))
        end
    end
end
