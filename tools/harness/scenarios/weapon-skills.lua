-- A weapon kept to train a weapon skill with (CaerdonWeaponSkills.lua, and the equipment
-- branch of GetCaerdonStatus).
--
-- On WoW Forever a weapon skill goes up by use. A weapon that would be "sellable", or that
-- has no icon, is the one to train with
-- where the toon has its skill below where its training stops (the cap, or the points short of
-- it the player chose), the player wants the skill trained on this toon (a choice kept with the
-- toon), wears no weapon of that skill, is of its level,
-- and it is the best of that skill in the bags and the bank: "train", or by the player's
-- choice "collected" (kept with no icon) or "sellable" as before. The bank is read while it
-- is open and remembered after, less what the client no longer counts there. A copy in no
-- slot of the toon's is never one.
--
-- The game is hand-made. What is a Forever client's (build 1.60.1.71346, one export of a
-- hunter of 60): the Frenzied Striker's item values and its link's tooltip lines with their
-- types, that it read "sellable" there, and that the hunter wore a dagger in the main hand
-- and a bow. Not the client's: every rank and cap of a skill (the export did not have them),
-- what the client answers for a skill the toon has not, the worn pieces' levels, and every
-- other weapon. The skill IDs are Blizzard's own (Camelot/PaperDollFrameStats.lua). That the
-- bank's containers answer with no slots while it is closed is from an export of the same
-- hunter; that the client counts an item with the bank in it then is the ledger's finding.
--
-- Retail has no skill list: the run there says that nothing is asked and nothing is kept.
--
-- Real code: the addon's item side, core, refresh watcher, features/DebugFrame.lua and
-- features/Tooltip.lua, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 60 }

    local NONE, BINDING, SLOT, REQUIREMENT = 0, 20, 21, 43
    local GREEN = { r = 0, g = 1, b = 0 }
    local POLEARMS, DAGGERS, BOWS, SWORDS, GREAT_SWORDS, MACES = 229, 173, 45, 43, 55, 54
    local ON_USE = 44

    local nextSource = 8800
    local function Weapon(name, level, minLevel, subType, subClassID, equipLoc, more)
        nextSource = nextSource + 1
        local item = { name = name, quality = 2, level = level, minLevel = minLevel, type = "Weapon", subType = subType,
            stack = 1, equipLoc = equipLoc, price = 900, classID = 2, subClassID = subClassID, bindType = 2,
            tooltip = { { text = "Binds when equipped", type = BINDING, bonding = 7 },
                { text = equipLoc == "INVTYPE_2HWEAPON" and "Two-Hand" or "One-Hand", type = SLOT,
                    isValidInvSlot = true, isValidItemType = true },
                { text = "Requires Level " .. minLevel, type = REQUIREMENT, level = minLevel, requirementType = 5,
                    usable = minLevel <= TOON.level } },
            appearance = { appearanceID = nextSource - 2000, sourceID = nextSource, collected = true } }
        for key, value in pairs(more or {}) do
            item[key] = value
        end
        return item
    end

    local STRIKER, HALBERD, PIKE, GLAIVE, SABRE = 13056, 983001, 983002, 983003, 983004
    local PROPELLER, SPANNER = 275729, 983005
    local WORN_DAGGER, WORN_OFF_DAGGER, WORN_BOW, WORN_POLEARM = 983900, 983901, 983902, 983903
    local LESSER_DAGGER, LESSER_OFF_DAGGER = 983904, 983905
    local ITEMS = {
        -- The polearm of the export.
        [STRIKER] = Weapon("Frenzied Striker", 56, 51, "Polearms", 6, "INVTYPE_2HWEAPON", { quality = 3, price = 48330,
            tooltip = { { text = "Binds when equipped", type = BINDING, bonding = 7 },
                { text = "Two-Hand", type = SLOT, isValidInvSlot = true, isValidItemType = true },
                { text = "108 - 162 Damage", type = NONE },
                { text = "(48.2 damage per second)", type = NONE },
                { text = "Equip: Increases your chance to Parry an attack by 1.0%.", type = NONE, r = GREEN.r, g = GREEN.g, b = GREEN.b },
                { text = "Equip: Improves your chance to hit by 2.0%.", type = NONE, r = GREEN.r, g = GREEN.g, b = GREEN.b },
                { text = "Equip: Increased Polearms +1.", type = NONE, r = GREEN.r, g = GREEN.g, b = GREEN.b },
                { text = "Requires Level 51", type = REQUIREMENT, level = 51, requirementType = 5, usable = true } } }),
        -- Made up from here on.
        [HALBERD] = Weapon("Test Halberd", 58, 53, "Polearms", 6, "INVTYPE_2HWEAPON"),
        [PIKE] = Weapon("Test Pike", 40, 35, "Polearms", 6, "INVTYPE_2HWEAPON"),
        -- One the toon is not of a level for.
        [GLAIVE] = Weapon("Test Glaive", 70, 65, "Polearms", 6, "INVTYPE_2HWEAPON"),
        -- A weapon of a skill the toon has not.
        [SABRE] = Weapon("Test Sabre", 50, 45, "One-Handed Swords", 7, "INVTYPE_WEAPON"),
        -- A second export of that client: a two-handed sword that is kept for its use, which
        -- is aimed at no enemy, so it has no icon to begin with.
        [PROPELLER] = Weapon("Rusty Propeller Blade", 57, 0, "Two-Handed Swords", 8, "INVTYPE_2HWEAPON", { price = 42998,
            bindType = 1, spell = { name = "Propellerstorm", id = 1297762, friendly = true },
            tooltip = { { text = "Binds when picked up", type = BINDING, bonding = 6 },
                { text = "Two-Hand", type = SLOT, isValidInvSlot = true, isValidItemType = true },
                { text = "127 - 191 Damage", type = NONE },
                { text = "(44.2 damage per second)", type = NONE },
                { text = "+21 Strength", type = NONE },
                { text = "+5 Spirit", type = NONE },
                { text = "Use: Perform a Propellerstorm, reducing your fall speed for 15 sec and dealing 100% weapon damage to nearby enemies when you land. (15 Min Cooldown)",
                    type = ON_USE, r = GREEN.r, g = GREEN.g, b = GREEN.b } } }),
        -- A profession's tool that is a mace (made up, after Arclight Spanner 6219).
        [SPANNER] = Weapon("Test Spanner", 10, 0, "One-Handed Maces", 4, "INVTYPE_WEAPON", {
            tooltip = { { text = "Main Hand", type = SLOT, isValidInvSlot = true, isValidItemType = true },
                { text = "Requires Engineering (50)", type = REQUIREMENT, requirementType = 2, usable = true } } }),
        [WORN_DAGGER] = Weapon("Worn Dagger", 63, 58, "Daggers", 15, "INVTYPE_WEAPON"),
        [WORN_OFF_DAGGER] = Weapon("Worn Off Dagger", 63, 58, "Daggers", 15, "INVTYPE_WEAPON"),
        [WORN_BOW] = Weapon("Worn Bow", 63, 58, "Bows", 2, "INVTYPE_RANGED"),
        [WORN_POLEARM] = Weapon("Worn Polearm", 63, 58, "Polearms", 6, "INVTYPE_2HWEAPON"),
        -- Of the sword's level, as the daggers worn in its export were.
        [LESSER_DAGGER] = Weapon("Lesser Dagger", 57, 52, "Daggers", 15, "INVTYPE_WEAPON"),
        [LESSER_OFF_DAGGER] = Weapon("Lesser Off Dagger", 57, 52, "Daggers", 15, "INVTYPE_WEAPON"),
    }

    -- The first tab of the toon's bank (Enum.BagIndex.CharacterBankTab_1, checked below).
    local BANK_BAG = 6

    local function Start(flavor, hasSkills)
        -- stored: what the bank holds, which the client only shows while the bank is open.
        local carried, stored, bankOpen = {}, {}, false
        local worn = { [16] = WORN_DAGGER, [17] = WORN_OFF_DAGGER, [18] = WORN_BOW }
        -- The toon's skills, as the client is taken to answer by ID.
        local skills = {
            [POLEARMS] = { skillID = POLEARMS, name = "Polearms", rank = 250, maxRank = 300, modifier = 0 },
            [DAGGERS] = { skillID = DAGGERS, name = "Daggers", rank = 300, maxRank = 300, modifier = 0 },
            [BOWS] = { skillID = BOWS, name = "Bows", rank = 300, maxRank = 300, modifier = 0 },
        }
        local game = H.StockGame(TOON, ITEMS)
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]

        local function Place(location)
            if type(location) ~= "table" then
                return nil
            end
            if location.IsEquipmentSlot and location:IsEquipmentSlot() then
                return worn[location:GetEquipmentSlot()]
            elseif location.IsBagAndSlot and location:IsBagAndSlot() then
                local bag, slot = location:GetBagAndSlot()
                return bag == 0 and carried[slot] or bag == BANK_BAG and bankOpen and stored[slot] or nil
            end
        end
        local function InBag(bag, slot)
            return bag == 0 and carried[slot] or bag == BANK_BAG and bankOpen and stored[slot] or nil
        end
        local inventoryTypes = { INVTYPE_2HWEAPON = "Index2HweaponType", INVTYPE_WEAPON = "IndexWeaponType",
            INVTYPE_RANGED = "IndexRangedType" }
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
        -- The client counts what is in the bank, open or not.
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
        game:Set("GetInstanceInfo", function() return "Elsewhere", "none" end)
        if hasSkills then
            game:Set("C_SkillInfo.GetSkillLineInfoByID", function(skillID) return skills[skillID] end)
            -- The list is not what the rule reads: empty, as with every header folded.
            game:Set("C_SkillInfo.GetNumSkillLines", function() return 0 end)
            game:Set("C_SkillInfo.GetSkillLineInfo", function() return nil end)
        end
        -- The one use spell there is: the sword's.
        game:Set("C_Spell.GetSpellDescription", function()
            return "Perform a Propellerstorm, reducing your fall speed for 15 sec and dealing 100% weapon damage to nearby enemies when you land."
        end)
        -- features/Tooltip.lua registers with it as it loads.
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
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
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")
        Equal(client.env.Enum.BagIndex.CharacterBankTab_1, BANK_BAG, flavor .. ": the container of the bank's first tab")

        local world = { client = client, refreshes = 0, config = client.env.CaerdonWardrobeConfig, skills = skills }
        local core = client.env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(...)
            world.refreshes = world.refreshes + 1
            return refreshItems(self, ...)
        end

        local function Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        local function Judge(item)
            local ready, status
            client:TickUntil(function()
                ready, status = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status, item:GetWeaponSkillInfo(), item:GetStatusCacheKey()
        end
        function world.Carry(ids)
            carried = ids
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        -- What the bank holds. With the bank closed nothing says that it changed.
        function world.Bank(ids)
            stored = ids
            if bankOpen then
                client:Fire("PLAYERBANKSLOTS_CHANGED", 1)
                client:Tick(5)
            end
        end
        function world.OpenBank()
            bankOpen = true
            client:Fire("BANKFRAME_OPENED")
            client:Tick(5)
        end
        function world.CloseBank()
            bankOpen = false
            client:Fire("BANKFRAME_CLOSED")
            client:Tick(5)
            world.Refresh()
        end
        function world.Wear(slots)
            worn = slots
            world.Refresh()
        end
        -- A skill line event, the check after its burst and the refresh that may follow.
        function world.SkillEvent()
            client:Fire("SKILL_LINES_CHANGED")
            client:Tick(60)
        end
        function world.Status(itemID)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromItemID(itemID)))
        end
        function world.Slot(slot, bag)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag or 0, slot)))
        end
        function world.Refresh()
            core:RefreshItems("test")
            client:Tick(5)
        end
        function world.Set(value)
            world.config.Icon.WeaponToTrain = value
            world.Refresh()
        end
        -- The export's [Weapon Skills] section of the item in a slot, its lines joined.
        function world.Export(slot)
            local feature = core:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(0, slot)))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Weapon Skills]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside then
                    section[#section + 1] = (line:gsub("^%s+", ""))
                end
            end
            return table.concat(section, "; ")
        end
        -- The row the tooltip of the copy in a slot gets, or of the bare link with no slot.
        function world.TooltipRows(slot, itemID)
            local item = slot and client.env.CaerdonItem:CreateFromBagAndSlot(0, slot) or
                client.env.CaerdonItem:CreateFromItemID(itemID)
            Judge(Loaded(item))
            local rows = {}
            local tooltip = { AddLine = function(_, text) rows[#rows + 1] = H.PlainRowIcons(text) end,
                AddDoubleLine = function(_, left, right)
                    rows[#rows + 1] = H.PlainRowIcons(left) .. " => " .. H.PlainRowIcons(right)
                end,
                GetPrimaryTooltipData = function() return { lines = {} } end }
            namespace.Tooltip:AddWeaponToTrain(tooltip, slot and item or nil)
            return table.concat(rows, "; ")
        end
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. ": no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    ------------------------------------------------------------------------------------------
    -- WoW Forever
    ------------------------------------------------------------------------------------------
    do
        local world = Start("forever", true)
        Equal(world.config.Icon.WeaponToTrain, "mark", "default: such a weapon is kept and marked")

        -- The export's case: the polearm in the bags, daggers and a bow worn, Polearms short.
        world.Carry({ STRIKER })
        local status, info, key = world.Slot(1)
        Equal(info.skillID, POLEARMS, "striker: it trains Polearms")
        Equal(info.short, true, "striker: the skill is below its cap")
        Equal(info.worn, false, "striker: no polearm is worn")
        Equal(info.isKept, true, "striker: the best of its skill in the bags")
        Equal(status, "train", "striker: kept and marked, where it was sellable")
        Check(key:find("|w", 1, true) ~= nil, "striker: the kept copy has an entry of its own")

        -- A copy in no slot of the toon's: a vendor's, an auction.
        local bareStatus, bareInfo, bareKey = world.Status(STRIKER)
        Equal(bareInfo.isKept, false, "bare link: nothing to keep")
        Equal(bareStatus, "sellable", "bare link: judged as before")
        Check(bareKey:find("|w", 1, true) == nil, "bare link: and does not share the kept copy's entry")

        -- The export's section.
        local export = world.Export(1)
        Check(export:find("skill 229 Polearms: rank 250 of 300", 1, true) ~= nil, "export: the skill with its rank and cap")
        Check(export:find("The One To Train With: true", 1, true) ~= nil, "export: the verdict")
        Check(export:find("the one to train with", 1, true) ~= nil, "export: the weapon named among those held")
        Check(export:find("never read for this toon", 1, true) ~= nil, "export: the bank was never read")
        Check(export:find("skill 43: the client answers nil", 1, true) ~= nil, "export: a skill the toon has not, as answered")

        -- The tooltip of the marked copy says what it is kept for.
        Equal(world.TooltipRows(1), "(swords) Kept to train Polearms => 250/300", "tooltip: the skill, and its rank against its cap")
        Equal(world.TooltipRows(nil, STRIKER), "", "tooltip: nothing for a link that is no copy")
        world.config.Tooltip.ShowWeaponToTrain = false
        Equal(world.TooltipRows(1), "", "tooltip: switched off, no row")
        world.config.Tooltip.ShowWeaponToTrain = true

        -- The player's choice.
        world.Set("keep")
        Equal((world.Slot(1)), "collected", "keep: kept with no icon")
        Equal(world.TooltipRows(1), "", "keep: and with no row, there being no mark to explain")
        world.Set("sell")
        local sellStatus, _, sellKey = world.Slot(1)
        Equal(sellStatus, "sellable", "sell: weapon skills are left out of it")
        Check(sellKey:find("|w", 1, true) == nil, "sell: and no entry of its own")
        world.Set("mark")
        Equal((world.Slot(1)), "train", "mark: back to the mark")

        -- A point of the skill below its cap changes nothing; reaching the cap does.
        world.SkillEvent()
        local before = world.refreshes
        world.skills[POLEARMS].rank = 251
        world.SkillEvent()
        Equal(world.refreshes - before, 0, "a point below the cap: no refresh")
        world.skills[POLEARMS].rank = 300
        world.SkillEvent()
        Equal(world.refreshes - before, 1, "the cap reached: one refresh")
        Equal((world.Slot(1)), "sellable", "the cap reached: nothing left to train, sellable")
        -- A level gained raises the cap.
        world.skills[POLEARMS].maxRank = 305
        world.SkillEvent()
        Equal(world.refreshes - before, 2, "the cap raised: one refresh")
        Equal((world.Slot(1)), "train", "the cap raised: kept again")
        world.skills[POLEARMS].rank, world.skills[POLEARMS].maxRank = 250, 300
        world.SkillEvent()

        -- Training stops short of the cap, by the player's choice.
        Equal(world.config.Icon.WeaponTrainMargin, "0", "default: training stops at the cap")
        world.config.Icon.WeaponTrainMargin = "5"
        world.Refresh()
        local marginStatus, marginInfo = world.Slot(1)
        Equal(marginInfo.stopAt, 295, "5 points short: training stops at 295 of 300")
        Equal(marginStatus, "train", "5 points short: at 250 still kept")
        world.SkillEvent()
        before = world.refreshes
        world.skills[POLEARMS].rank = 294
        world.SkillEvent()
        Equal(world.refreshes - before, 0, "5 points short: a point below 295, no refresh")
        world.skills[POLEARMS].rank = 295
        world.SkillEvent()
        Equal(world.refreshes - before, 1, "5 points short: 295 reached, one refresh")
        local stoppedStatus, stoppedInfo = world.Slot(1)
        Equal(stoppedStatus, "sellable", "5 points short: at 295 nothing left to train, sellable")
        Check(stoppedInfo.reason:find("short of its cap", 1, true) ~= nil, "5 points short: and says why")
        Check(world.Export(1):find("training stops at 295, reached", 1, true) ~= nil, "5 points short: the export says where it stops")
        -- Points short of the cap at any level: a cap of 150 stops at 145.
        world.skills[POLEARMS].rank, world.skills[POLEARMS].maxRank = 144, 150
        world.SkillEvent()
        Equal((world.Slot(1)), "train", "a cap of 150: kept at 144")
        world.skills[POLEARMS].rank = 145
        world.SkillEvent()
        Equal((world.Slot(1)), "sellable", "a cap of 150: not at 145")
        -- Nonsense saved is the cap.
        world.config.Icon.WeaponTrainMargin = "many"
        world.Refresh()
        Equal((world.Slot(1)), "train", "a margin that is no number: training stops at the cap")
        world.config.Icon.WeaponTrainMargin = "0"
        world.skills[POLEARMS].rank, world.skills[POLEARMS].maxRank = 250, 300
        world.Refresh()
        world.SkillEvent()

        -- A skill the player does not want trained on this toon (kept with the toon).
        local env = world.client.env
        local listed = env.CaerdonWeaponSkills:GetSkills()
        Equal(#listed, 3, "the page's list: the toon's three weapon skills")
        Equal(listed[1].name, "Bows", "the page's list: by name")
        Equal(listed[3].wanted, true, "the page's list: wanted, never chosen")
        Equal(env.CaerdonWardrobeCharacterConfig, nil, "never chosen: the toon has no table")
        rawset(env, "CaerdonWardrobeCharacterConfig", { Icon = { TrainWeaponSkills = { [POLEARMS] = false } } })
        world.Refresh()
        local unwantedStatus, unwantedInfo, unwantedKey = world.Slot(1)
        Equal(unwantedInfo.wanted, false, "Polearms unticked: seen")
        Equal(unwantedStatus, "sellable", "Polearms unticked: judged like any other weapon")
        Check(unwantedKey:find("|w", 1, true) == nil, "Polearms unticked: no entry of its own")
        Check(world.Export(1):find("not to be trained on this toon", 1, true) ~= nil, "Polearms unticked: the export says so")
        Equal(world.TooltipRows(1), "", "Polearms unticked: no row in the tooltip")
        Equal(env.CaerdonWeaponSkills:GetSkills()[3].wanted, false, "Polearms unticked: and the page's list says so")
        -- The choice left the reading, which the next skill event finds once.
        before = world.refreshes
        world.SkillEvent()
        Equal(world.refreshes - before, 1, "Polearms unticked: the reading changed with the choice, one refresh once")
        before = world.refreshes
        world.skills[POLEARMS].rank = 300
        world.SkillEvent()
        Equal(world.refreshes - before, 0, "Polearms unticked: its cap is no part of the reading")
        world.skills[POLEARMS].rank = 250
        world.SkillEvent()
        env.CaerdonWardrobeCharacterConfig.Icon.TrainWeaponSkills[POLEARMS] = true
        world.Refresh()
        Equal((world.Slot(1)), "train", "Polearms ticked again: kept")
        rawset(env, "CaerdonWardrobeCharacterConfig", nil)
        world.Refresh()
        Equal((world.Slot(1)), "train", "no choice for the toon: every skill trained")

        -- One weapon for a skill: the best in the bags, and of two alike the first.
        before = world.refreshes
        world.Carry({ STRIKER, HALBERD })
        Equal(world.refreshes - before, 1, "a better polearm looted: one refresh")
        Equal((world.Slot(2)), "train", "two polearms: the better one is kept")
        Equal(world.TooltipRows(1), "", "two polearms: no row for the one that is not kept")
        local lesserStatus, lesserInfo = world.Slot(1)
        Equal(lesserStatus, "sellable", "two polearms: the other is sellable")
        Equal(lesserInfo.isKept, false, "two polearms: and says so")
        world.Carry({ STRIKER, STRIKER })
        local firstStatus, _, firstKey = world.Slot(1)
        local secondStatus, _, secondKey = world.Slot(2)
        Equal(firstStatus, "train", "two of one link: the first is kept")
        Equal(secondStatus, "sellable", "two of one link: the second is sellable")
        Check(firstKey ~= secondKey, "two of one link: they do not share an entry")
        before = world.refreshes
        world.Carry({ STRIKER, STRIKER })
        Equal(world.refreshes - before, 0, "a bag event with the same weapons: no refresh")

        -- One the toon is not of a level for is no weapon to train with, and no measure.
        world.Carry({ GLAIVE, STRIKER, PIKE })
        Equal((world.Slot(2)), "train", "a better one above the toon's level: the striker is still the one")
        Equal((world.Slot(3)), "sellable", "a lesser one beside it: sellable")
        Check((world.Slot(1)) ~= "train", "the one above the toon's level: not marked")

        -- A weapon of the skill worn is the one it is trained with.
        world.Carry({ STRIKER })
        world.Wear({ [16] = WORN_POLEARM, [18] = WORN_BOW })
        local wornStatus, wornInfo = world.Slot(1)
        Equal(wornInfo.worn, true, "a polearm worn: seen")
        Equal(wornStatus, "sellable", "a polearm worn: the one in the bags is sellable")
        world.Wear({ [16] = WORN_DAGGER, [17] = WORN_OFF_DAGGER, [18] = WORN_BOW })
        Equal((world.Slot(1)), "train", "daggers worn again: kept again")

        -- A skill the toon has not: nothing answered, and a cap of none.
        world.Carry({ SABRE })
        local sabreStatus, sabreInfo = world.Slot(1)
        Equal(sabreInfo.learned, false, "a sword, no Swords skill: not one the toon has")
        Check(sabreStatus ~= "train", "a sword, no Swords skill: not marked")
        world.skills[SWORDS] = { skillID = SWORDS, name = "Swords", rank = 0, maxRank = 0, modifier = 0 }
        world.Refresh()
        Check((world.Slot(1)) ~= "train", "a sword, Swords answered with a cap of none: not marked")
        world.skills[SWORDS] = nil

        -- A weapon with no icon: kept for its use, and the one two-handed sword there is. What
        -- is worn is of its level, so nothing better is.
        world.Wear({ [16] = LESSER_DAGGER, [17] = LESSER_OFF_DAGGER, [18] = WORN_BOW })
        world.skills[GREAT_SWORDS] = { skillID = GREAT_SWORDS, name = "Two-Handed Swords", rank = 160, maxRank = 300, modifier = 0 }
        world.Carry({ PROPELLER })
        world.Set("sell")
        Equal((world.Slot(1)), "collected", "a sword kept for its use: no icon where weapon skills are left out")
        world.Set("mark")
        Equal((world.Slot(1)), "train", "a sword kept for its use: marked as the one to train with")
        Equal(world.TooltipRows(1), "(swords) Kept to train Two-Handed Swords => 160/300", "a sword kept for its use: and its tooltip says so")
        world.Set("keep")
        Equal((world.Slot(1)), "collected", "a sword kept for its use: no icon where none is wanted")
        world.Set("mark")
        world.skills[GREAT_SWORDS].rank = 300
        world.SkillEvent()
        Equal((world.Slot(1)), "collected", "a sword kept for its use: at the cap it has no icon again")
        world.skills[GREAT_SWORDS] = nil
        world.Wear({ [16] = WORN_DAGGER, [17] = WORN_OFF_DAGGER, [18] = WORN_BOW })

        -- A profession's tool is carried for the profession.
        world.skills[MACES] = { skillID = MACES, name = "Maces", rank = 20, maxRank = 300, modifier = 0 }
        world.Carry({ SPANNER })
        world.Refresh()
        local spannerStatus, spannerInfo = world.Slot(1)
        Equal(spannerInfo and spannerInfo.isKept, true, "a tool: the best mace there is")
        Equal(spannerStatus, "collected", "a tool: not marked")
        world.skills[MACES] = nil
        world.Refresh()

        -- The bank counts. Never read, it counts for nothing.
        world.Carry({ PIKE })
        world.Bank({ STRIKER })
        Equal((world.Slot(1)), "train", "bank never read: the one in the bags is the best known")
        -- Read while it is open: a better one put away there is the one to train with.
        before = world.refreshes
        world.OpenBank()
        Check(world.refreshes - before >= 1, "bank opened: what it holds changes the answer, a refresh")
        Equal((world.Slot(1, BANK_BAG)), "train", "bank open: the better one in the bank is kept")
        local bagStatus, bagInfo = world.Slot(1)
        Equal(bagStatus, "sellable", "bank open: the lesser one in the bags is sellable")
        Check(bagInfo.reason:find("bank", 1, true) ~= nil, "bank open: and says where the better one is")
        -- Remembered once it is closed.
        world.CloseBank()
        Equal((world.Slot(1)), "sellable", "bank closed: what it held is remembered")
        Check(world.Export(1):find("as written down while it was open", 1, true) ~= nil, "bank closed: the export says so")
        -- A better one than the bank's comes into the bags.
        world.Carry({ HALBERD })
        Equal((world.Slot(1)), "train", "bank closed: a better one looted is the one")
        world.OpenBank()
        Equal((world.Slot(1, BANK_BAG)), "sellable", "bank open: and the bank's is sellable")
        -- Of two as good the one put away is kept.
        world.Carry({ STRIKER })
        Equal((world.Slot(1, BANK_BAG)), "train", "as good in both: the bank's is kept")
        Equal((world.Slot(1)), "sellable", "as good in both: the bags' is sellable")
        -- A weapon moved into the bank while it is open.
        world.Carry({})
        world.Bank({ STRIKER, HALBERD })
        Equal((world.Slot(2, BANK_BAG)), "train", "two in the bank: the better one")
        Equal((world.Slot(1, BANK_BAG)), "sellable", "two in the bank: the other is sellable")
        -- What the client no longer counts in the bank is left out of what is remembered.
        world.Carry({ PIKE })
        world.CloseBank()
        Equal((world.Slot(1)), "sellable", "bank closed: two better ones remembered")
        world.Bank({})
        world.Refresh()
        Equal((world.Slot(1)), "train", "bank emptied unseen: the client counts none there, and the bags' is the one")

        world.NoErrors("forever")
    end

    ------------------------------------------------------------------------------------------
    -- Retail: no skill list, nothing asked, nothing kept
    ------------------------------------------------------------------------------------------
    do
        local world = Start("retail", false)
        world.Carry({ PIKE })
        local status, info, key = world.Slot(1)
        Equal(info, nil, "retail: no weapon skill to answer for")
        Equal(status, "sellable", "retail: the weapon is judged as before")
        Check(key:find("|w", 1, true) == nil, "retail: no entry of its own")
        Check(world.Export(1):find("none on this client", 1, true) ~= nil, "retail: the export says so")
        Equal(world.TooltipRows(1), "", "retail: no row in the tooltip")
        Equal(world.client.env.CaerdonWeaponSkills:IsAvailable(), false, "retail: the setting is not offered")
        world.NoErrors("retail")
    end

    ------------------------------------------------------------------------------------------
    -- Retail since 12.1.7: the skill functions are there, and each weapon skill answers at 1
    -- of 1 (a retail export). Nothing to train, so nothing kept and no setting.
    ------------------------------------------------------------------------------------------
    do
        local world = Start("retail", true)
        for skillID in pairs(world.skills) do
            world.skills[skillID] = nil
        end
        world.skills[POLEARMS] = { skillID = POLEARMS, name = "Polearms", rank = 1, maxRank = 1, modifier = 0 }
        world.skills[DAGGERS] = { skillID = DAGGERS, name = "Daggers", rank = 1, maxRank = 1, modifier = 0 }
        Equal(world.client.env.CaerdonWeaponSkills:IsAvailable(), false, "retail 12.1.7: skills at 1 of 1 are none to train")
        world.Carry({ PIKE })
        local status, _, key = world.Slot(1)
        Equal(status, "sellable", "retail 12.1.7: the weapon is judged as before")
        Check(key:find("|w", 1, true) == nil, "retail 12.1.7: no entry of its own")
        Equal(world.TooltipRows(1), "", "retail 12.1.7: no row in the tooltip")
        -- A skill that comes to answer later changes nothing: the answer was kept.
        world.skills[POLEARMS].maxRank = 300
        Equal(world.client.env.CaerdonWeaponSkills:IsAvailable(), false, "retail 12.1.7: the answer is kept")
        world.NoErrors("retail 12.1.7")
    end

    ------------------------------------------------------------------------------------------
    -- WoW Forever before the skills load: no answer yet says no and is asked again.
    ------------------------------------------------------------------------------------------
    do
        local world = Start("forever", true)
        local kept = {}
        for skillID, skill in pairs(world.skills) do
            kept[skillID] = skill
            world.skills[skillID] = nil
        end
        Equal(world.client.env.CaerdonWeaponSkills:IsAvailable(), false, "forever: no skill has answered yet")
        for skillID, skill in pairs(kept) do
            world.skills[skillID] = skill
        end
        Equal(world.client.env.CaerdonWeaponSkills:IsAvailable(), true, "forever: asked again once they answer")
        world.NoErrors("forever, skills late")
    end
end
