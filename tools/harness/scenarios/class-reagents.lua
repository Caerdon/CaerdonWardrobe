-- Class reagents (CaerdonClassReagents.lua; CaerdonItemMixin:GetClassReagentInfo and
-- GetClassReagentStatus, and the ingredient rule's material check in CaerdonItem.lua).
--
-- An item of the client's reagent classes that a class's spell takes is kept by a toon of
-- that class and is one to sell for every other. Which spells take what is read off the
-- spells' tooltips: a line that begins with SPELL_REAGENTS ("Reagents: |n") and then names
-- the item, typed None, in red where the toon carries none (a WoW Forever client, 1.60.1.71346:
-- Water Breathing, "Reagents: |n|cffff2020Shiny Fish Scales|r"). Each toon writes down its own
-- spellbook's, and its class trainer's list, for the others to read.
--
-- The tooltips here are made after that client's; the trainer's entries are not: no client has
-- shown what an entry's tooltip carries, and the made one here has the spell's own line.
--
-- Real code: the addon, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local REALM = "Farrealm"
    local SHAMAN = { name = "Tidey", realm = REALM, class = "Shaman", classFile = "SHAMAN", race = "Orc",
        faction = "Horde", level = 40 }
    local HUNTER = { name = "Zzyxa", realm = REALM, class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 60 }
    local PRIEST = { name = "Jan", realm = REALM, class = "Priest", classFile = "PRIEST", race = "Human",
        faction = "Alliance", level = 7 }

    local NONE_LINE, NAME_LINE, DESCRIPTION_LINE = 0, 13, 34
    local function Reagent(name, carried)
        return "Reagents: |n" .. (carried and name or ("|cffff2020" .. name .. "|r"))
    end
    local function Spell(name, ...)
        local lines = { { leftText = name, rightText = "", type = NAME_LINE }, { leftText = "50 Mana", type = NONE_LINE } }
        for _, text in ipairs({ ... }) do
            lines[#lines + 1] = { leftText = text, type = NONE_LINE, wrapText = true }
        end
        lines[#lines + 1] = { leftText = "Does a thing.", type = DESCRIPTION_LINE, wrapText = true }
        return { lines = lines }
    end

    local MISC, MISC_REAGENT, REAGENT_CLASS, REAGENT_SUB, TRADE_GOODS = 15, 1, 5, 0, 7
    local function Item(name, classID, subClassID, price)
        return { name = name, quality = 1, level = 1, minLevel = 0, type = "Miscellaneous", subType = "Reagent", stack = 20,
            price = price or 7, classID = classID, subClassID = subClassID, bindType = 0, tooltip = {} }
    end
    local SCALES, OIL, FEATHER, ANKH, CANDLE, HOLY_CANDLE, FREE, CLOTH = 994001, 994002, 994003, 994004, 994005, 994006, 994007, 994008
    local ITEMS = {
        [SCALES] = Item("Shiny Fish Scales", MISC, MISC_REAGENT),
        [OIL] = Item("Fish Oil", MISC, MISC_REAGENT),
        -- A crafting reagent to the client as well (a Forever export of 17056).
        [FEATHER] = (function() local item = Item("Light Feather", MISC, MISC_REAGENT); item.craftingReagent = true; return item end)(),
        [ANKH] = Item("Ankh", REAGENT_CLASS, REAGENT_SUB, 25),
        -- "Candle" is no reagent of a spell that takes "Holy Candle".
        [CANDLE] = Item("Candle", REAGENT_CLASS, REAGENT_SUB),
        [HOLY_CANDLE] = Item("Holy Candle", REAGENT_CLASS, REAGENT_SUB),
        -- One a spell takes that no vendor pays for.
        [FREE] = Item("Soul Shard", REAGENT_CLASS, REAGENT_SUB, 0),
        -- No reagent at all.
        [CLOTH] = Item("Linen Cloth", TRADE_GOODS, 5),
    }

    local WATER_BREATHING, REINCARNATION, LIGHTNING, LEVITATE, FORTITUDE, SUMMON = 131, 20608, 403, 1706, 21562, 698
    local SPELLS = {
        [WATER_BREATHING] = Spell("Water Breathing", Reagent("Shiny Fish Scales")),
        [REINCARNATION] = Spell("Reincarnation", Reagent("Ankh", true)),
        [LIGHTNING] = Spell("Lightning Bolt"),
        [LEVITATE] = Spell("Levitate", Reagent("Light Feather")),
        [FORTITUDE] = Spell("Prayer of Fortitude", Reagent("Holy Candle")),
        [SUMMON] = Spell("Ritual of Summoning", Reagent("Soul Shard")),
    }
    local SPELL_NAMES = { [WATER_BREATHING] = "Water Breathing", [REINCARNATION] = "Reincarnation", [LIGHTNING] = "Lightning Bolt",
        [LEVITATE] = "Levitate", [FORTITUDE] = "Prayer of Fortitude", [SUMMON] = "Ritual of Summoning" }

    -- options: toon, spellbook (spell IDs it knows), saved (CaerdonClassReagentData), trainer
    -- ({ { name, rank, category, level, spell } }), flavor
    local function Start(options)
        local world = { spellbook = options.spellbook or {}, trainer = options.trainer or {}, tooltipsAsked = 0 }
        local game = H.StockGame(options.toon, H.DeepCopy(ITEMS))
        game:Set("C_Spell.GetSpellName", function(spellID) return SPELL_NAMES[spellID] end)
        game:Set("C_SpellBook.IsSpellKnown", function() return false end)
        game:Set("C_SpellBook.GetNumSpellBookSkillLines", function() return 1 end)
        game:Set("C_SpellBook.GetSpellBookSkillLineInfo", function(index)
            if index == 1 then
                return { name = options.toon.class, itemIndexOffset = 0, numSpellBookItems = #world.spellbook, isGuild = false }
            end
        end)
        game:Set("C_SpellBook.GetSpellBookItemInfo", function(slot)
            local spellID = world.spellbook[slot]
            if spellID then
                return { itemType = 1, spellID = spellID, name = SPELL_NAMES[spellID] }
            end
        end)
        game:Set("C_TooltipInfo.GetSpellByID", function(spellID)
            world.tooltipsAsked = world.tooltipsAsked + 1
            return H.DeepCopy(SPELLS[spellID])
        end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("IsTradeskillTrainer", function() return world.tradeskill == true end)
        game:Set("GetNumTrainerServices", function() return #world.trainer end)
        game:Set("GetTrainerServiceInfo", function(index)
            local service = world.trainer[index]
            if service then
                -- The order Blizzard_TrainerUI reads, in both flavors: name, kind, texture,
                -- level, rank.
                return service.name, service.category, 136000 + index, service.level, service.rank
            end
        end)
        game:Set("GetTrainerServiceLevelReq", function(index) return world.trainer[index] and world.trainer[index].level end)
        game:Set("C_TooltipInfo.GetTrainerService", function(index)
            local service = world.trainer[index]
            return service and service.spell and H.DeepCopy(SPELLS[service.spell]) or nil
        end)

        local client = H.Client.New({ flavor = options.flavor, provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        if options.saved then
            rawset(client.env, "CaerdonClassReagentData", H.DeepCopy(options.saved))
        end
        world.refreshes = {}
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        local core = client.env.CaerdonWardrobe
        local refresh = core.RefreshItems
        core.RefreshItems = function(self, reason, detail, ...)
            world.refreshes[#world.refreshes + 1] = tostring(reason) .. ": " .. tostring(detail)
            return refresh(self, reason, detail, ...)
        end
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        -- Six seconds: the spellbook is read five after the world is there.
        client:Tick(120)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        world.client, world.env = client, client.env
        Equal(#client.errors, 0, options.flavor .. ": no error reached the error handler at the start (" .. tostring(client.errors[1]) .. ")")
        function world.Status(itemID)
            local item = client.env.CaerdonItem:CreateFromItemID(itemID)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            local ready, status, result
            client:TickUntil(function()
                ready, status, _, result = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status, result or {}, item
        end
        -- One section of the export, without its title.
        function world.Section(itemID, title)
            local feature = client.env.CaerdonWardrobe:GetFeature("DebugFrame")
            local item = client.env.CaerdonItem:CreateFromItemID(itemID)
            local payload = feature:BuildClipboardPayload(item)
            local rows, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == title then
                    inside = true
                elseif inside and line == "" then
                    break
                elseif inside then
                    rows[#rows + 1] = line
                end
            end
            return inside and table.concat(rows, "\n") or nil
        end
        function world.Saved()
            local saved = rawget(client.env, "CaerdonClassReagentData")
            return saved and saved[REALM] and saved[REALM][options.toon.name]
        end
        return world
    end

    for _, flavor in ipairs({ "forever", "retail" }) do
        local function Label(text) return flavor .. ": " .. text end

        -- How a line is read: the client's prefix, a name whole and nothing that only holds it.
        do
            local world = Start({ flavor = flavor, toon = HUNTER })
            local reagents = world.env.CaerdonClassReagents
            local read = reagents.ReadLines(SPELLS[WATER_BREATHING])
            Equal(read, "Shiny Fish Scales", Label("the reagent line's names, with the prefix and the colour out"))
            Equal(reagents.ReadLines(SPELLS[LIGHTNING]), nil, Label("a spell that takes nothing has none"))
            Check(reagents.Names("Shiny Fish Scales", "Shiny Fish Scales"), Label("a name is named by itself"))
            Check(not reagents.Names("Holy Candle", "Candle"), Label("a name inside another is not named"))
            Check(reagents.Names("Ankh, Holy Candle (2)", "Holy Candle"), Label("one of two, with a count after it"))
            Check(reagents.Names("Ankh, Holy Candle", "Ankh"), Label("and the first of two"))
            Check(not reagents.Names("Ankhs", "Ankh"), Label("a longer word is another name"))
            local tools = reagents.ReadLines({ lines = { { leftText = "Tools: Thieves' Tools", type = NONE_LINE } } })
            Equal(select(2, reagents.ReadLines({ lines = { { leftText = "Tools: Thieves' Tools", type = NONE_LINE } } })),
                "Thieves' Tools", Label("a tools line is read as the tools"))
            Equal(tools, nil, Label("and not as reagents"))
        end

        -- The shaman's own spellbook: what it takes is kept, and written down for the others.
        local shamanSaved
        do
            local world = Start({ flavor = flavor, toon = SHAMAN, spellbook = { LIGHTNING, WATER_BREATHING, REINCARNATION } })
            local saved = world.Saved()
            Check(saved ~= nil and saved.class == "SHAMAN", Label("the shaman's record is written, with its class"))
            Equal(saved and saved.spells[WATER_BREATHING] and saved.spells[WATER_BREATHING].reagents, "Shiny Fish Scales",
                Label("with what Water Breathing takes"))
            Equal(saved and saved.spells[LIGHTNING], nil, Label("and nothing for a spell that takes nothing"))
            Equal(world.refreshes[#world.refreshes], "class reagents: spellbook: first reading", Label("the first reading refreshes, and says why"))
            local status, _, item = world.Status(SCALES)
            Equal(status, "", Label("the shaman keeps its Shiny Fish Scales: no icon"))
            local info = item:GetClassReagentInfo()
            Check(info and info.keptByClass and info.known, Label("kept by its class"))
            Equal(world.Status(ANKH), "", Label("and its Ankh"))
            Equal(world.Status(OIL), "", Label("an item no spell is seen to take has nothing from this rule"))
            Equal(world.Status(CLOTH), "", Label("and an item of no reagent class is not one"))
            -- Its spells read again with no change: nothing is asked again, nothing refreshes.
            local asked, refreshes = world.tooltipsAsked, #world.refreshes
            world.client:Fire("SPELLS_CHANGED")
            world.client:Tick(60)
            Equal(world.tooltipsAsked, asked, Label("the same spells are not read again"))
            Equal(#world.refreshes, refreshes, Label("and refresh nothing"))
            -- A spell learned that takes something: read, and judged again.
            world.spellbook[#world.spellbook + 1] = SUMMON
            world.client:Fire("SPELLS_CHANGED")
            world.client:Tick(60)
            Equal(world.refreshes[#world.refreshes], "class reagents: spellbook: its spells take other items",
                Label("a new spell that takes something refreshes"))
            Equal(#world.client.errors, 0, Label("no error reached the error handler (" .. tostring(world.client.errors[1]) .. ")"))
            shamanSaved = H.DeepCopy(rawget(world.env, "CaerdonClassReagentData"))
        end

        -- The hunter, with the shaman's record: the shaman's reagents are another class's.
        do
            local world = Start({ flavor = flavor, toon = HUNTER, saved = shamanSaved })
            local status, result, item = world.Status(SCALES)
            Equal(status, "sellable", Label("the hunter's Shiny Fish Scales are one to sell"))
            Equal(result.spareRule, "otherClass", Label("as another class's"))
            Equal((world.env.CaerdonItem:GetSpareRuleText(result.spareRule)), "For another class", Label("which has its words"))
            local info = item:GetClassReagentInfo()
            Check(info and info.known and not info.keptByClass and info.classes[1] == "SHAMAN",
                Label("the shaman's spell takes it, and no hunter's"))
            Equal(world.Status(ANKH), "sellable", Label("so is an Ankh, a reagent of the class Reagent"))
            Equal(world.Status(FREE), "", Label("one no vendor pays for is not"))
            -- Fish Oil: no spell is seen to take it. Off, the rule for what no toon has a use
            -- for says nothing; on, it is that rule's.
            Equal(world.Status(OIL), "", Label("one no spell is seen to take has no status"))
            world.env.CaerdonWardrobeConfig.Icon.ShowUnusedTradeGoods = true
            world.env.CaerdonWardrobe:RefreshItems("test")
            local oilStatus, oilResult = world.Status(OIL)
            Equal(oilStatus, "sellable", Label("and is one no toon has a use for, where the player asked for those"))
            Equal(oilResult.spareRule, "ingredientUnused", Label("by that rule"))
            Equal(select(2, world.Status(SCALES)).spareRule, "otherClass", Label("one a spell is seen to take stays another class's"))
            world.env.CaerdonWardrobeConfig.Icon.ShowUnusedTradeGoods = false
            world.env.CaerdonWardrobe:RefreshItems("test")
            Equal(world.Status(CLOTH), "", Label("a trade good is as before"))

            -- The export.
            local section = world.Section(SCALES, "[Class Reagent]")
            Check(section ~= nil and section:find("Kept By This Toon's Class: false", 1, true) and
                section:find("SHAMAN: Water Breathing (reagent, its spellbook), by Tidey", 1, true) and
                section:find("Status From This Rule: sellable", 1, true),
                Label("the export says whose spell takes it and what comes of it (" .. tostring(section) .. ")"))
            Equal(world.Section(CLOTH, "[Class Reagent]"), nil, Label("and has no such section for an item of no reagent class"))
            Equal(#world.client.errors, 0, Label("no error reached the error handler (" .. tostring(world.client.errors[1]) .. ")"))
        end

        -- A forgotten shaman's record is no longer read.
        do
            local world = Start({ flavor = flavor, toon = HUNTER, saved = shamanSaved })
            Equal(world.Status(SCALES), "sellable", Label("forget: before"))
            world.env.CaerdonToons:Forget(SHAMAN.name)
            Equal(world.Status(SCALES), "", Label("forget: the shaman's reagents are no other class's once it is forgotten"))
        end

        -- A priest of level 7 at its trainer: Levitate is still to come, and its list says what
        -- it takes. The trainer's reading keeps the Light Feather; the Holy Candle the list
        -- names too. A profession's trainer is not read.
        do
            local trainer = {
                { name = "Lesser Heal", rank = "Rank 2", category = "available", level = 4, spell = LIGHTNING },
                { name = "Levitate", rank = "", category = "unavailable", level = 34, spell = LEVITATE },
                { name = "Prayer of Fortitude", rank = "Rank 1", category = "unavailable", level = 48, spell = FORTITUDE },
            }
            local world = Start({ flavor = flavor, toon = PRIEST, saved = shamanSaved })
            Equal(world.Status(FEATHER), "", Label("trainer: before the list, nothing is known of the Light Feather"))
            world.trainer = trainer
            world.tradeskill = true
            world.client:Fire("TRAINER_SHOW")
            world.client:Tick(20)
            Equal(next(world.Saved().trainer), nil, Label("trainer: a profession's trainer is not read"))
            world.tradeskill = false
            world.client:Fire("TRAINER_SHOW")
            world.client:Tick(20)
            local saved = world.Saved().trainer
            Equal(saved.Levitate and saved.Levitate.level, 34, Label("trainer: a spell still to come is written down, with its level"))
            Equal(saved["Lesser Heal Rank 2"], nil, Label("trainer: one that takes nothing is not"))
            Equal(world.refreshes[#world.refreshes], "class reagents: trainer: its spells take other items", Label("trainer: and it refreshes"))
            local status, _, item = world.Status(FEATHER)
            Equal(status, "", Label("trainer: the priest keeps its Light Feathers"))
            Check(item:GetClassReagentInfo().keptByClass, Label("trainer: kept by its class"))
            Equal(world.Status(HOLY_CANDLE), "", Label("trainer: and its Holy Candles"))
            Equal(world.Status(CANDLE), "", Label("trainer: a Candle no spell takes is nothing of the kind"))
            Equal(world.Status(SCALES), "sellable", Label("trainer: the shaman's Shiny Fish Scales are another class's to it"))
            -- The client calls a Light Feather a crafting reagent, which the auction step takes
            -- for a trade good to list: not one its class keeps.
            local mixin = world.env.CaerdonItemMixin
            local getAuctionValueInfo = mixin.GetAuctionValueInfo
            mixin.GetAuctionValueInfo = function() return { shouldAuction = true } end
            world.env.CaerdonWardrobeConfig.Icon.ShowAuctionValue = true
            world.env.CaerdonWardrobe:RefreshItems("scenario", "the auction house pays")
            Equal(world.Status(FEATHER), "", Label("trainer: no auction icon on a reagent its class keeps"))
            Equal(world.Status(SCALES), "auction", Label("trainer: the auction icon on another class's, where that pays"))
            mixin.GetAuctionValueInfo = getAuctionValueInfo
            -- A record filed before the trainer's entries were filed by name and rank is
            -- dropped; the next visit files them again.
            world.Saved().trainerShape = nil
            world.Saved().trainer["Levitate unavailable"] = { name = "Levitate", level = 34, reagents = "Light Feather" }
            world.client:Fire("TRAINER_SHOW")
            world.client:Tick(20)
            Equal(world.Saved().trainer["Levitate unavailable"], nil, Label("trainer: an entry of the old shape is dropped"))
            Check(world.Saved().trainer.Levitate ~= nil, Label("trainer: and the visit files it again"))
            local state = world.env.CaerdonClassReagents:GetDebugState()
            Check(type(state.lastTrainer) == "string" and state.lastTrainer:find("unavailable 2", 1, true) and
                state.lastTrainer:find("Levitate", 1, true), Label("trainer: the export has the last reading (" .. tostring(state.lastTrainer) .. ")"))
            Equal(#world.client.errors, 0, Label("trainer: no error reached the error handler (" .. tostring(world.client.errors[1]) .. ")"))
        end
    end
end
