local CaerdonWardrobeConfigIcons = CreateFromMixins(CaerdonWardrobeConfigPanelMixin)

local ADDON_NAME, NS = ...
local L = NS.L

-- One block per icon the addon draws: what it means, where it shows, and its rules. A window
-- only gets a checkbox where the choice is real: the icon can occur there and someone could
-- reasonably not want it.
--
-- A block says what its icon means in one line. The forms an icon has are shown as pictures
-- with a few words each (AddLegend), never described: what is said of a colour or a shape is
-- true of one icon theme and not of the next. What there is to know beyond that is hover
-- text: on the block's icon and name, on a legend's entry, on an option, and on a line that
-- ends in (?). The icons with no options of their own are a legend at the page's end.
--
-- A line the addon adds to an item's tooltip explains one of these icons, and its switch is in
-- that icon's block: someone who sees the line and wants it gone looks beside the icon's own
-- switches (seen: the upgrade arrow and the level gain were switched off in search of it).

local STORE_ICON_COORDS = { 16 / 64, 48 / 64, 16 / 64, 48 / 64 }
local ARROW_COORDS = { -1 / 32, 33 / 32, -1 / 32, 33 / 32 }
local CIRCLE = {
    texture = "Interface\\HUD\\UIUnitFrameBoss2x",
    coords = { (512 - 46 - 31) / 512, (512 - 31) / 512, 5 / 512, (5 + 46) / 512 },
    color = { 0, 1, 1 }
}
-- The icons as the page shows them (CreateIcon in ConfigPanel.lua): the game's art for
-- Classic, as CaerdonWardrobe.lua's STATUS_ICONS draws each, and `art`, the picture's name
-- in an icon theme.
local PLUS_GREEN = { 0.4, 1, 0 }
local PLAIN_RING = { texture = CIRCLE.texture, coords = CIRCLE.coords }
local function StoreIcon(art, name, color)
    return { art = art, texture = "Interface\\Store\\category-icon-" .. name, coords = STORE_ICON_COORDS, color = color }
end
local function Arrow(art, color)
    return { art = art, texture = "Interface\\Buttons\\JumpUpArrow", coords = ARROW_COORDS, color = color, inset = 4,
        background = CIRCLE }
end
local ICONS = {
    own = StoreIcon("own", "featured"),
    ownPlus = StoreIcon("ownPlus", "featured", PLUS_GREEN),
    other = StoreIcon("other", "placeholder"),
    otherPlus = StoreIcon("otherPlus", "placeholder", PLUS_GREEN),
    -- A look to learn on a piece of another loot spec, as a window that offers items draws
    -- it (FeatureMixin.lua's status rules).
    otherSpec = { art = "otherSpec", texture = "Interface\\COMMON\\icon-noloot" },
    otherSpecPlus = { art = "otherSpecPlus", texture = "Interface\\COMMON\\icon-noloot", color = PLUS_GREEN },
    -- An owned housing item: in Classic the item's own picture from the housing catalogue,
    -- and the star where it has none, which is what stands here.
    housing = StoreIcon("housing", "featured"),
    otherPlusNoLoot = { art = "otherPlusNoLoot", texture = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", color = { 1, 1, 0 },
        background = { texture = CIRCLE.texture, coords = CIRCLE.coords, color = PLUS_GREEN } },
    otherNoLoot = { art = "otherNoLoot", texture = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", color = { 1, 1, 0 },
        background = PLAIN_RING },
    lowSkill = { art = "lowSkill", texture = "Interface\\WorldMap\\Gear_64Grey", coords = { 6 / 64, 58 / 64, 6 / 64, 58 / 64 } },
    catalyst = { art = "transformCatalyst", atlas = "CreationCatalyst-32x32", texture = "Interface\\Buttons\\UI-RefreshButton" },
    upgradeVendor = { art = "transformUpgrade", atlas = "Crosshair_Reforge_32", texture = "Interface\\Icons\\Trade_BlackSmithing" },
    upgrade = Arrow("upgrade", { 0.4, 1, 0.2 }),
    upgradePawn = Arrow("upgradePawn", { 1, 1, 0 }),
    upgradeOtherSpec = Arrow("upgradeOtherSpec", { 1, 0.35, 0.35 }),
    equal = { art = "equal", texture = "Interface\\PaperDollInfoFrame\\StatSortArrows", coords = { 0.08, 0.92, 0.08, 0.92 },
        color = { 1, 0.95, 0.75 }, inset = 6,
        background = { texture = CIRCLE.texture, coords = CIRCLE.coords, color = { 0.85, 0.85, 0.85 } } },
    gearSet = StoreIcon("gearSet", "clothes"),
    quest = { art = "quest", texture = "Interface\\MINIMAP\\MapQuestHub_Icon32", coords = ARROW_COORDS },
    send = { art = "send", atlas = "ui-hud-minimap-mail-up", texture = "Interface\\MailFrame\\Mail-Icon" },
    sellable = StoreIcon("sellable", "bag"),
    auction = { art = "auction", atlas = "Auctioneer", texture = "Interface\\MoneyFrame\\UI-GoldIcon", goldRing = 0.86 },
    openable = StoreIcon("openable", "free"),
    locked = StoreIcon("locked", "key"),
    readable = StoreIcon("readable", "services"),
    refundable = { art = "refundable", texture = "Interface\\COMMON\\mini-hourglass" },
    canCombine = { art = "canCombine", texture = "Interface\\Store\\ServicesAtlas",
        coords = { 91 / 1024, (91 + 30) / 1024, 987 / 1024, (987 + 30) / 1024 } },
    readyToCombine = { art = "readyToCombine", texture = "Interface\\Animations\\PowerSwirlAnimation",
        coords = { 305 / 512, (305 + 116) / 512, 141 / 512, (141 + 116) / 512 }, color = { 0.31, 0.98, 0.31 }, inset = 4,
        background = { texture = CIRCLE.texture, coords = CIRCLE.coords, color = { 0.31, 0.98, 0.31 } } },
    waiting = { art = "waiting", texture = "Interface\\Common\\StreamCircle", coords = STORE_ICON_COORDS },
}
-- An icon with a few words beside it, for a legend. Every entry says on hover what it stands
-- for.
--   mark    another icon small on its corner
--   needs   what the addon needs to draw this form at all (the panel's GetUnmetNeed: options'
--           keys, functions). Without it the entry is gray, and its hover text says why.
local function Entry(icon, text, tooltip, mark, needs)
    local entry = {}
    for key, value in pairs(ICONS[icon]) do
        entry[key] = value
    end
    entry.text, entry.tooltip, entry.mark, entry.needs = text, tooltip, mark and ICONS[mark] or nil, needs
    return entry
end

-- Needs that are no option of this page's.
local function NeedsPawn()
    return PawnShouldItemLinkHaveUpgradeArrowUnbudgeted ~= nil, "It needs the Pawn addon."
end
local function NeedsNeutralSameLevel()
    return CaerdonWardrobeConfig.Icon.SameLevelBehavior == "neutral",
        "\"Same item level as equipped\" is not set to \"Neutral Balance\"."
end
local function NeedsWeaponMark()
    return CaerdonWardrobeConfig.Icon.WeaponToTrain == "mark", "\"Such a weapon\" is not set to \"Mark it with this icon\"."
end

-- Windows that load on demand are missing on some clients (the dungeon journal on WoW Forever).
-- The guild bank exists on every client this addon supports, so it tells whether the answers
-- can be trusted at all; when they cannot, every window is offered.
local function IsWindowAddOnAvailable(addOnName)
    if not (C_AddOns and C_AddOns.GetAddOnInfo) then
        return true
    end
    local function available(name)
        local ok, _, _, _, loadable, reason = pcall(C_AddOns.GetAddOnInfo, name)
        if not ok then
            return nil
        end
        return (loadable or reason == "DEMAND_LOADED" or reason == "DEP_DEMAND_LOADED") and true or false
    end
    if not available("Blizzard_GuildBankUI") then
        return true
    end
    return available(addOnName) ~= false
end

-- Every window with its own "learning for another toon" choice. The world map, missions, the
-- Great Vault and item conversion only show items picked for this toon, so they have none.
local OTHER_TOON_WINDOWS = {
    { value = "BankAndBags",      text = "Bags and bank" },
    { value = "GuildBank",        text = "Guild bank" },
    { value = "Merchant",         text = "Vendor" },
    { value = "Auction",          text = "Auction house" },
    { value = "BlackMarket",      text = "Black Market",    addOn = "Blizzard_BlackMarketUI" },
    { value = "CustomerOrders",   text = "Crafting orders", addOn = "Blizzard_ProfessionsCustomerOrders" },
    { value = "Loot",             text = "Loot window" },
    { value = "GroupLoot",        text = "Loot rolls" },
    { value = "QuestLog",         text = "Quest rewards" },
    { value = "Mail",             text = "Mail" },
    { value = "TradeSkill",       text = "Professions",     addOn = "Blizzard_Professions" },
    { value = "DressingRoom",     text = "Dressing room" },
    { value = "EncounterJournal", text = "Dungeon journal", addOn = "Blizzard_EncounterJournal" },
}

function CaerdonWardrobeConfigIcons:GetTitle()
    return "Icons"
end

-- What the toon keeps beside what it wears, one list in the upgrade block under "Also for gear
-- I am not wearing": a row per gear set, then (on a client with specs) one per spec of its
-- class that no gear set speaks for. A row has a switch (its upgrades are shown, with the arrow of another spec or gear set, while
-- something else is worn) and, for a gear set, the Pawn scale the set is scored on. Both
-- clients have gear sets, and neither lets a set say which weights it is for. Which gear a
-- toon keeps and which specs it plays are facts about the toon, so all of it is kept per
-- character and the line above the rows says so. With Pawn alone: without it there is no
-- scale to score on, and the list takes no room.

-- A spec's switch: what it does, why it is on or off right now, and where it is kept.
-- reason: what CaerdonEquipment:GetOtherSpecChoice says (the equipment code's names).
local FOLLOWS = " Until you click it, it follows the gear sets you assign and the scales you have Pawn show."
local function OtherSpecTooltip(specName, wanted, reason)
    local why
    if reason == "chosen" then
        why = (wanted and "On" or "Off") .. " by your choice."
    elseif reason == "gearSet" then
        why = "On because a gear set is assigned to " .. specName .. "." .. FOLLOWS
    elseif reason == "pawnShown" then
        why = "On because Pawn is set to show the " .. specName .. " scale." .. FOLLOWS
    elseif reason == "pawnHidden" then
        why = "Off because no gear set is assigned to " .. specName .. " and Pawn is not set to show its scale." .. FOLLOWS
    else
        -- No gear set, and Pawn is not loaded or picks the scale it shows by itself.
        why = "Off because no gear set is assigned to " .. specName .. "." .. FOLLOWS
    end
    return "Show upgrades for " .. specName .. " while you play another specialization.\n\n" .. why ..
        "\n\nKept for this character only."
end

-- The switch of a gear set that has a scale of its own and no spec, and of one with neither.
local SET_TOOLTIP = "Show upgrades for this gear set while you wear another, with the arrow for another spec or gear set.\n\nKept for this character only."
local NO_SCALE_TOOLTIP = "This gear set is not scored on its own. Choose a Pawn scale for it first."

local TIED_TOOLTIP = "While you wear this gear set, upgrades are scored on this scale, whether Pawn shows it or not. " ..
    "While you wear another, an upgrade for this set gets the arrow for another spec or gear set (with the set ticked, and \"Also for gear I am not wearing\" on)." ..
    "\n\nKept for this character only."

-- What a set nobody tied goes by: the dropdown's first entry, and its tooltip.
local function UntiedChoice(set, byTree)
    if set.byName then
        return "By its name (" .. set.byName .. ")",
            "This gear set is named as " .. (byTree and "the talent tree " or "the specialization ") .. set.byName ..
            " is and no scale was chosen for it, so it is scored on the scale Pawn has for " .. set.byName ..
            (byTree and "." or ". Assigning a gear set to that specialization in the character window comes first.") ..
            "\n\nChoose a scale below to score it on another."
    end
    if set.specName then
        return "By its specialization (" .. set.specName .. ")",
            "This gear set is assigned to " .. set.specName .. " in the character window, so it is scored on the scale Pawn has for " ..
            set.specName .. "."
    end
    return "Not tied", "This gear set is not scored on its own. While you wear it, your gear is scored for " ..
        (byTree and "the talent tree you have the most points in." or "the specialization you are playing.")
end

-- A scale another gear set is scored on is not offered: a scale is one set's, as a spec is one
-- set's in the character window. Its entry is greyed, names the set, and says what to do.
-- Two sets can have one scale where one of them is marked for PvP (below): the mark tells
-- them apart, and the toon needs no scale of its own for PvP.
local ONE_SET = "A scale is for one gear set, or for two where one of them is marked PvP, and "
local function TakenTooltip(scale)
    if scale.takenBySpec then
        return ONE_SET .. scale.takenBy .. " is scored on this one as the set assigned to " ..
            scale.takenBySpec .. " in the character window. Choose another scale for " .. scale.takenBy ..
            " first, or take the specialization from it there."
    end
    return ONE_SET .. scale.takenBy .. " is scored on this one. Choose another scale for " ..
        scale.takenBy .. " first."
end

-- A scale that a set of the other kind is scored on: offered, with whose it is as well.
local function SharedTooltip(scale)
    return scale.sharedWith .. " is scored on this scale too. One of the two is marked PvP and scored at PvP levels, " ..
        "the other at the levels its pieces have in the open world, so the same weights serve both.\n\n" .. TIED_TOOLTIP
end

-- The mark at the end of a gear set's row: the set is one for PVP, and is scored at the levels
-- its pieces' PVP floors raise them to, wherever the toon is. Offered for a set that holds a
-- piece with a floor, scored yet or not: the mark is what lets it take the scale another set
-- has, so it has to be there before the scale is chosen.
local PVP_TOOLTIP = "Score this gear set as it is in PvP. Its pieces, and a piece you compare with them, count at the item level " ..
    "their PvP floor raises them to in arenas, battlegrounds and War Mode, wherever you are. " ..
    "Without it a piece is scored at the level it has in the open world." ..
    "\n\nA set marked PvP can use the scale another gear set is scored on, such as your specialization's: " ..
    "you need no Pawn scale of its own for PvP." ..
    "\n\nKept for this character only."

-- Where a row's switch is kept: a spec's (its own row, or the row of the gear set the client
-- ties to it) by class file and spec index, as before the rows were one list; a gear set's own
-- by the set's ID. nil for a row with no switch to click.
local function RowSwitch(row)
    local specIndex = row.spec and row.spec.index or (row.set and row.set.specIndex)
    if specIndex then
        local _, classFile = UnitClass("player")
        return { perCharacter = true, configSection = "Icon", configSubsection = "OtherSpecs",
            configValue = tostring(classFile) .. specIndex }, specIndex
    elseif row.set and row.set.tied then
        return { perCharacter = true, configSection = "Icon", configSubsection = "OtherSets", configValue = row.set.id }
    end
    return nil
end

function CaerdonWardrobeConfigIcons:AddLoadoutList(dependsOn)
    self:AddDropdownList({
        key = "gearSetScale",
        width = 210,
        rows = function()
            local sets, byTree = CaerdonEquipment:GetGearSets()
            if not sets or not CaerdonEquipment:GetGearSetScaleChoices() then
                return nil
            end
            local rows = {}
            for _, set in ipairs(sets) do
                local row = { icon = set.icon, text = set.name, set = set, byTree = byTree }
                if set.tied and not set.byName then
                    row.value, row.title = set.tied, set.tiedLabel
                elseif set.byName then
                    -- Scored by its name: the first entry is the one chosen, and says so.
                    row.title = UntiedChoice(set, byTree)
                elseif set.lost then
                    -- Tied to a scale that is gone from Pawn: in effect not tied, and no entry
                    -- of the list is the one chosen.
                    row.value, row.title = false, set.lost .. " (no longer in Pawn)"
                else
                    row.title = UntiedChoice(set, byTree)
                end
                rows[#rows + 1] = row
            end
            for _, spec in ipairs(CaerdonEquipment:GetSpecsWithoutGearSet() or {}) do
                rows[#rows + 1] = { icon = spec.icon, text = spec.name, spec = spec,
                    note = "No gear set: what you wear, on " .. spec.scaleLabel }
            end
            return rows
        end,
        header = function(count, rows)
            local name = CaerdonAPI:GetToonKey()
            local known = name ~= nil
            if count == 0 then
                return (known and name or "This character") ..
                    " has no gear sets. One you save in the character window can be scored on a Pawn scale of its own here."
            end
            local sets, specs = false, false
            for _, row in ipairs(rows) do
                sets = sets or row.set ~= nil
                specs = specs or row.spec ~= nil
            end
            local whose = known and (name .. "'s") or "This character's"
            local what = sets and specs and "gear sets and specs" or (sets and "gear sets" or "specs")
            local text = whose .. " " .. what .. " (kept per character). Ticked: its upgrades show while you wear something else."
            if sets then
                text = text .. " The scale is what a gear set is scored on."
            else
                text = text .. " A gear set you save in the character window gets a row here, and can be scored on a Pawn scale of its own."
            end
            return text
        end,
        choices = function(row)
            local title, tooltip = UntiedChoice(row.set, row.byTree)
            local choices = { { title = title, tooltip = tooltip } }
            for _, scale in ipairs(CaerdonEquipment:GetGearSetScaleChoices(row.set.id) or {}) do
                -- The set's own scale is never greyed: two sets can have come by one all the
                -- same (a spec assigned in the character window since).
                if scale.takenBy and scale.name ~= row.value then
                    choices[#choices + 1] = { title = scale.label .. " (used by " .. scale.takenBy .. ")",
                        value = scale.name, disabled = true, tooltip = TakenTooltip(scale) }
                elseif scale.sharedWith then
                    choices[#choices + 1] = { title = scale.label .. " (also used by " .. scale.sharedWith .. ")",
                        value = scale.name, tooltip = SharedTooltip(scale) }
                else
                    choices[#choices + 1] = { title = scale.label, value = scale.name, tooltip = TIED_TOOLTIP }
                end
            end
            return choices
        end,
        choose = function(row, value)
            self:SetOption({ perCharacter = true, configSection = "Icon", configSubsection = "GearSetScales",
                configValue = row.set.id }, value)
        end,
        mark = {
            text = "PvP",
            get = function(row)
                local set = row.set
                if not set then
                    return nil
                end
                local marked = CaerdonEquipment:IsPvpGearSet(set.id)
                if marked or CaerdonEquipment:GearSetHasPvpFloor(set.id) then
                    return marked
                end
                return nil
            end,
            set = function(row, checked)
                self:SetOption({ perCharacter = true, configSection = "Icon", configSubsection = "PvpSets",
                    configValue = row.set.id }, checked)
            end,
            tooltip = function()
                return PVP_TOOLTIP
            end,
        },
        check = {
            -- A spec's switch shows what the equipment code takes the spec as until it is
            -- clicked; the click writes that switch alone.
            get = function(row)
                local info, specIndex = RowSwitch(row)
                if not info then
                    return nil
                elseif specIndex then
                    return (CaerdonEquipment:GetOtherSpecChoice(specIndex)) and true or false
                end
                return CaerdonEquipment:IsGearSetWanted(row.set.id)
            end,
            set = function(row, checked)
                local info = RowSwitch(row)
                if info then
                    self:SetOption(info, checked)
                end
            end,
            tooltip = function(row)
                local info, specIndex = RowSwitch(row)
                if not info then
                    return NO_SCALE_TOOLTIP
                elseif specIndex then
                    local specName = row.spec and row.spec.name or row.set.specName
                    return OtherSpecTooltip(specName, CaerdonEquipment:GetOtherSpecChoice(specIndex))
                end
                return SET_TOOLTIP
            end,
        },
    }, { indent = 2, dependsOn = dependsOn })
end

-- The weapon skills the toon has, each with a switch: whether a weapon is kept to train it on
-- this toon (kept with the toon: CaerdonWardrobeCharacterConfig.Icon.TrainWeaponSkills). The
-- rank against the cap stands where a row of the list has its dropdown.
local function WeaponSkillTooltip(skillName)
    return "Keep the best weapon of " .. skillName .. " you have, to train the skill with. " ..
        "Unticked, weapons of " .. skillName .. " are judged like any other weapon on this character." ..
        "\n\nKept for this character only."
end

function CaerdonWardrobeConfigIcons:AddWeaponSkillList()
    self:AddDropdownList({
        key = "weaponSkillsToTrain",
        rows = function()
            local skills = CaerdonWeaponSkills:GetSkills()
            if not skills or #skills == 0 then
                return nil
            end
            local rows = {}
            for _, skill in ipairs(skills) do
                rows[#rows + 1] = { text = skill.name, skill = skill,
                    note = string.format("%d/%d", skill.rank, skill.maxRank) }
            end
            return rows
        end,
        header = function()
            local name = CaerdonAPI:GetToonKey()
            return (name and (name .. "'s") or "This character's") ..
                " weapon skills (kept per character). Ticked: a weapon is kept to train it."
        end,
        choices = function()
            return {}
        end,
        choose = function()
        end,
        check = {
            get = function(row)
                return CaerdonWeaponSkills:IsWanted(row.skill.skillID)
            end,
            set = function(row, checked)
                self:SetOption({ perCharacter = true, configSection = "Icon", configSubsection = "TrainWeaponSkills",
                    configValue = row.skill.skillID }, checked)
            end,
            tooltip = function(row)
                return WeaponSkillTooltip(row.skill.name)
            end,
        },
    })
end

function CaerdonWardrobeConfigIcons:Register()
    self:Init()

    self:AddTitle("Icons",
        "What each icon means and where it shows. Point at an icon, an option or a (?) for more.")

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "Learnable by this toon",
        art = "own",
        description = "A look, recipe, pet, mount or toy this toon can learn.",
        texture = "Interface\\Store\\category-icon-featured",
        coords = STORE_ICON_COORDS
    })
    self:AddLegend({
        Entry("ownPlus", "Known look, new source", "You already have this appearance, but not from this item: learning it adds the item as one more source of the look. Shown where \"Also items that share a look I already have\" below is on.\n\nAn ensemble with only a few pieces for this toon has this form too, whatever that option says.", nil, { "sameLookDifferentItem" }),
        Entry("own", "Starts a quest", "An item that starts a quest you have not taken yet is one to use: this icon, with the quest icon small on it. While the quest is above your level it is the \"Learnable later\" icon. Once the quest is in your log the item has the quest icon.", "quest", { "showQuestItems" }),
    })
    self:AddLabel("Show in:")
    self:AddCheckboxGrid({
        { key = "learnableInBankAndBags", text = "Bags and bank", tooltip = "Show the icon on items in your bags and bank.", configSection = "Icon", configSubsection = "ShowLearnable", configValue = "BankAndBags" },
        { key = "learnableInGuildBank", text = "Guild bank", tooltip = "Show the icon on items in the guild bank.", configSection = "Icon", configSubsection = "ShowLearnable", configValue = "GuildBank" },
        { key = "learnableInMerchant", text = "Vendor", tooltip = "Show the icon on items a vendor sells. An item you already carry a copy of is not marked.", configSection = "Icon", configSubsection = "ShowLearnable", configValue = "Merchant" },
        { key = "learnableInAuction", text = "Auction house", tooltip = "Show the icon on auction house listings. The list of auctions has a narrow column for this addon's icons while any of them is switched on for the auction house.", configSection = "Icon", configSubsection = "ShowLearnable", configValue = "Auction" },
    })
    self:AddLabel("Always shown in loot, rolls, mail and quest rewards.")
    local sameLook = self:AddCheckbox({ key = "sameLookDifferentItem", text = "Also items that share a look I already have", tooltip = "Marks every item that gives an appearance you already know from a different item, for collecting each source of a look. These get the icon's second form, shown above.", configSection = "Icon", configSubsection = "ShowLearnable", configValue = "SameLookDifferentItem" })
    self:AddCheckbox({ key = "sameLookDifferentLevel", text = "Including when a lower-level toon could use this one", tooltip = "Also marks an item whose look you know when its level requirement is lower than the item you learned it from, so a lower-level toon could use it for transmog.", configSection = "Icon", configSubsection = "ShowLearnable", configValue = "SameLookDifferentLevel" },
        { indent = 1, dependsOn = sameLook })
    self:AddCheckbox({ key = "showBagUpgrades", text = "Bags that fill or improve one of my bag slots", tooltip = "Marks a bag that fits one of your bag slots when that slot is empty or holds a bag it improves on: a smaller bag of the same kind, a profession bag no bigger than an ordinary bag, or a profession bag smaller than a reagent bag. A profession bag is only marked for an empty slot when you have a profession that uses it, a quiver or ammo pouch when you have a bow, crossbow or gun equipped. Quivers are only compared with their own kind. Where the bank has bag slots of its own, an ordinary bag is marked for those as well: for a slot you bought there that is empty or holds a smaller bag.", configSection = "Icon", configValue = "ShowBagUpgrades" })

    ---------------------------------------------------------------------------------------------
    -- The star's stand-in. No switch: it is shown where the star is.
    self:AddIconHeader({
        title = "Learnable later",
        art = "lowSkill",
        description = "Learnable once this toon has the level or the skill it asks for. Shown wherever the icon above is.",
        tooltip = "It stands in for \"Learnable by this toon\" until the toon has the level or the skill, in that icon's second form where the look is known from another item. On gear it also stands for an upgrade the toon is not yet of the level for.",
        texture = "Interface\\WorldMap\\Gear_64Grey",
        coords = { 6 / 64, 58 / 64, 6 / 64, 58 / 64 }
    })

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "A look to gain later",
        art = "transformCatalyst",
        description = "A piece whose look you know that would gain one you do not. Kept, never offered for sale.",
        needs = { "showLooksAfterChange" },
        atlas = "CreationCatalyst-32x32",
        texture = "Interface\\Buttons\\UI-RefreshButton"
    })
    self:AddLegend({
        Entry("catalyst", "Convert it at the Catalyst", "Converted at the Catalyst the piece has a look you have not learned.", nil, { "showLooksAfterChange" }),
        Entry("upgradeVendor", "Raise it at the upgrade vendor", "Raised on its upgrade track the piece has a look you have not learned.", nil, { "showLooksAfterChange" }),
        Entry("upgradeVendor", "Both", "Where both have a part: the upgrade vendor's mark with the Catalyst's small on it.", "catalyst", { "showLooksAfterChange" }),
    })
    self:AddCheckbox({ key = "showLooksAfterChange", text = "Mark gear that can become a look I do not have", tooltip = "Marks a piece of this season's gear whose own look you know when raising it on its upgrade track, or converting it at the Catalyst, would give a look you have not learned. The icon says where to take it: the Catalyst's mark, or the upgrade vendor's for a piece that has to be raised. The vendor's mark with a small Catalyst's mark on it means both have a part. An upgrade keeps its arrow, and shows the mark where the arrow is switched off. Not shown on a gear set's piece. Shown wherever the learnable icon is. With this off such a piece is judged like any other whose look you know, so it can get the sellable or auction icon.", configSection = "Icon", configValue = "ShowLooksAfterChange" })

    ---------------------------------------------------------------------------------------------
    -- Only on a client whose weapon skills are trained by use: elsewhere there is no choice.
    if CaerdonWeaponSkills:IsAvailable() then
        self:AddIconHeader({
            title = "A weapon to train with",
            art = "train",
            needs = { NeedsWeaponMark },
            description = "The best weapon you have for a weapon skill you still have to train and wear no weapon of. Kept, never offered for sale.",
            tooltip = "The best weapon of the skill in your bags and your bank, while the skill is short of where you stop training it and you wear no weapon of it. Other weapons of the skill are judged as before. An upgrade, a look to learn and a weapon in a gear set keep their own icon. The bank counts as it was when you last had it open. Shown wherever the sellable icon is.",
            atlas = "UI-HUD-UnitFrame-Player-CombatIcon",
            texture = "Interface\\CharacterFrame\\UI-StateIcon",
            coords = { 0.5, 1, 0, 0.484375 },
            goldRing = 0.76
        })
        self:AddDropdown({ key = "weaponToTrain", text = "Such a weapon:", configSection = "Icon", configValue = "WeaponToTrain", width = 190 }, {
            { title = "Mark it with this icon",  value = "mark", tooltip = "Shows this icon on the weapon: in place of the sellable or auction icon, or where it would have none." },
            { title = "Keep it, with no icon",   value = "keep", tooltip = "The weapon is not marked for sale, and has no icon of its own." },
            { title = "Like any other weapon",   value = "sell", tooltip = "Weapon skills are left out of it: the weapon is marked for sale where you have no other use for it." }
        })
        self:AddDropdown({ key = "weaponTrainMargin", text = "Stop training:", configSection = "Icon", configValue = "WeaponTrainMargin", width = 190,
            tooltip = "The last points of a weapon skill come slowest, and they come by themselves once you wear a weapon of it that you want. " ..
                "Once the skill is this close to its cap, its weapon is no longer kept: at a cap of 300, \"5 points short\" stops at 295. " ..
                "The cap rises with your level, and training stops as many points short of it at every level." }, {
            { title = "At the cap",       value = "0" },
            { title = "1 point short",    value = "1" },
            { title = "2 points short",   value = "2" },
            { title = "3 points short",   value = "3" },
            { title = "5 points short",   value = "5" },
            { title = "10 points short",  value = "10" },
        })
        self:AddWeaponSkillList()
        self:AddCheckbox({ key = "showWeaponToTrain", text = "Say in its tooltip which skill it is kept for", tooltip = "Adds a row to the tooltip of a weapon that has this icon: the weapon skill it is kept to train, and that skill's rank against its cap, such as 250/300.", configSection = "Tooltip", configValue = "ShowWeaponToTrain" })
    end

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "Learning for another toon",
        art = "other",
        description = "This toon cannot use it, but your collection or another toon can learn it.",
        texture = "Interface\\Store\\category-icon-placeholder",
        coords = STORE_ICON_COORDS
    })
    -- The two icons of a window that offers what the toon does not hold. Where they show is
    -- said by the windows this client has: WoW Forever has no dungeon journal, and no loot
    -- specialization, so nothing there is ever another loot spec's.
    local hasJournal = IsWindowAddOnAvailable("Blizzard_EncounterJournal")
    local hasOrders = IsWindowAddOnAvailable("Blizzard_ProfessionsCustomerOrders")
    local offers = { "what a vendor sells" }
    if hasJournal then
        offers[#offers + 1] = "the dungeon journal's loot"
    end
    if hasOrders then
        offers[#offers + 1] = "crafting orders"
    end
    local offered = #offers > 1 and (table.concat(offers, ", ", 1, #offers - 1) .. " and " .. offers[#offers]) or offers[1]
    local otherToonLegend = {
        Entry("otherPlus", "Known look, new source", "One of your toons has this appearance, but not from this item: learning it adds the item as one more source of the look. Shown where \"Also items that share a look I already have\" under \"Learnable by this toon\" is on.", nil, { "sameLookDifferentItem" }),
        Entry("otherNoLoot", "Not from here", "Something to learn for your collection, but not by this toon: what is left to learn needs another class, race or faction, so it takes another of your toons.\n\nShown on " .. offered .. ", in place of this block's icon." ..
            (hasJournal and " In the dungeon journal also on a piece that binds when picked up: this toon could loot it, but neither learn its look nor hand it on." or "") ..
            "\n\nAn ensemble has it wherever it is, once every look left in it is out of this toon's reach."),
        Entry("otherPlusNoLoot", "Not from here, known look", "One of your toons already has this look from another item. This piece would add one more source of it, but not through this toon: learning it from this piece needs another class, race or faction, so it takes another of your toons.\n\nShown on " .. offered .. ", where a piece whose look is new to you has \"Not from here\"."),
    }
    if hasJournal then
        otherToonLegend[#otherToonLegend + 1] = Entry("otherSpec", "Not for your loot spec",
            "A look this toon can learn, on a piece that is not for its loot specialization: in a dungeon or a raid it drops for you only with your loot spec set to one the piece is for.\n\nShown in the dungeon journal" ..
            (hasOrders and " and in crafting orders" or "") .. ", in place of \"Learnable by this toon\".")
        otherToonLegend[#otherToonLegend + 1] = Entry("otherSpecPlus", "Other loot spec, known look",
            "One of your toons already has this look from another item, and this toon can learn it from this piece as one more source. The piece is not for this toon's loot specialization: in a dungeon or a raid it drops for you only with your loot spec set to one the piece is for.\n\nShown in the dungeon journal" ..
            (hasOrders and " and in crafting orders" or "") .. ", where \"Also items that share a look I already have\" under \"Learnable by this toon\" is on.",
            nil, { "sameLookDifferentItem" })
    end
    self:AddLegend(otherToonLegend)
    local otherToonWindows = {}
    for _, window in ipairs(OTHER_TOON_WINDOWS) do
        if not window.addOn or IsWindowAddOnAvailable(window.addOn) then
            table.insert(otherToonWindows, {
                key = "otherToonIn" .. window.value,
                text = window.text,
                tooltip = "Show the icon in this window.",
                configSection = "Icon",
                configSubsection = "ShowLearnableByOther",
                configValue = window.value
            })
        end
    end
    local otherToonLabelY = self:AddLabel("Show in:")
    self:AddAllNoneButtons(otherToonLabelY, self:AddCheckboxGrid(otherToonWindows))
    ---------------------------------------------------------------------------------------------
    -- The mail list's window opens the page here.
    self:AddAnchor("send")
    self:AddIconHeader({
        title = "For another toon to use",
        art = "send",
        description = "Another of your toons on this realm has a use for it and this one does not: mail it. Its tooltip names the toon.",
        tooltip = "Shown in the windows chosen above for \"Learning for another toon\".\n\nWhat the other toon must have done first: for a recipe or an ingredient, opened its profession window once, so that its recipes are recorded. For a spell book or a rune, been played once since any of your toons first came across the item. For a quest item of a faction this toon has set to Inactive, been played once since its reputation is recorded.",
        atlas = "ui-hud-minimap-mail-up",
        texture = "Interface\\MailFrame\\Mail-Icon"
    })
    -- What is done with them, before which of them are marked: neither depends on the other.
    self:AddLabel("Actions:")
    self:AddCheckbox({ key = "showMailList", text = "List them at a mailbox, with buttons that mail them", tooltip = "Opens a list of the items in your bags that this icon is for whenever you open a mailbox, whether or not the icon is shown on them, each under the toon it goes to.\n\nA click mails them, up to 12 to a mail, each mail for the game's postage. Only to a toon the game lists among your characters, or one that was played with the addon in the last 30 days; a toon whose mail fails gets nothing more until you open the mailbox again.\n\nWhere several toons have a use for something, it goes to the one named first in its tooltip, and its row has a menu to pick another. \"Keep\" on a row puts the item on your Items page, and it is never marked to mail again.\n\nWith this off, /caerdon mail opens the list at a mailbox.", configSection = "Mail", configValue = "ShowMailList" })
    self:AddCheckbox({ key = "autoSend", text = "Mail them at a mailbox automatically", tooltip = "Mails the items in your bags that this icon is for as you open a mailbox, with no click: everything the list's \"Send all\" would send then, once on each visit. What reaches your bags later in the visit waits for a click or the next mailbox.\n\nOnly to a toon the game lists among your characters. A toon whose automatic mail fails gets none again until you log out or reload; the list's button for it still works. Not where the postage of all of it would come to more than 5% of the toon's money: a toon with little money keeps it, and its list waits for a click.\n\nWith the list above on, it shows what went to whom. With it off, a chat line says what was mailed. A mail cannot be taken back: \"Keep\" an item on the list, or give it a rule on the Items page, before you switch this on.", configSection = "Mail", configValue = "AutoSend" })
    self:AddLabel("Marked:")
    self:AddCheckbox({ key = "showRecipesForOtherToons", text = "Recipes, spell books and runes they have not learned", tooltip = "Marks a recipe this toon already knows or cannot learn when another of your toons on this realm has the profession and has not learned it. Marks a spell book or a rune this toon cannot learn or has learned when another of your toons can learn it, now or at a later level, and has no copy in its bags or its mailbox and none on its way. With this off, other toons are ignored: a recipe this toon knows and a rune of another class show as sellable.", configSection = "Icon", configValue = "ShowRecipesForOtherToons" })
    self:AddCheckbox({ key = "showIngredientsForOtherToons", text = "Ingredients this toon has no use for", tooltip = "Marks an ingredient that a recipe of another of your toons takes, when this toon keeps it for no recipe of its own. Which recipes a toon keeps materials for is chosen per profession on the Toons page. Never on something soulbound, something a quest of this toon's takes, or food kept for a hunter's pet.", configSection = "Icon", configValue = "ShowIngredientsForOtherToons" })
    self:AddCheckbox({ key = "showQuestItemsForOtherToons", text = "Quest items of a faction this toon is not working on", tooltip = "Marks a quest item whose only quests left are turn-ins for the reputation of factions this toon has moved to Inactive, when another of your toons on this realm is still working on one of those factions: it has met the faction and has not set it to Inactive, and it stands where the quest is still offered. A toon below the level the quest asks for counts too, as one it is for later. Never on something soulbound. With this off such an item shows as sellable.", configSection = "Icon", configValue = "ShowQuestItemsForOtherToons" })
    self:AddLabel("Which toons and professions count: the Toons page. Your own rule for an item: the Items page.",
        { tooltip = "On the Toons page a profession a toon is not working on can be set aside, and a toon you deleted removed. A rule of your own for an item (keep it, sell it, mail it to one toon) comes before everything here." })
    -- The tooltip lines that name the toon the mail icon is for.
    local showLearners = self:AddCheckbox({ key = "showRecipeLearners", text = "Name the toons something is for in its tooltip", tooltip = "Adds a row for each of your other toons on this realm to the tooltip of a recipe that toon has the profession for and has not learned, of a spell book or a rune it can learn, now or at a later level, of an ingredient this toon has no use for and its recipes take, and of a quest item it would still hand in for a faction this toon is not working on. Also says when this toon already has a copy of something it could learn, which is why a second copy has no icon.", configSection = "Tooltip", configValue = "ShowRecipeLearners" })
    self:AddCheckbox({ key = "showToonsWithCopy", text = "Also the toons that already have a copy", tooltip = "Adds a row for each toon that could learn the recipe, book or rune and already has one, in its bags, bank or mailbox or on its way there. Those toons are why an item has no mail icon, or is not for them, so the rows are only of use to see what the icon went by.", configSection = "Tooltip", configValue = "ShowToonsWithCopy" }, { indent = 1, dependsOn = showLearners })

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "Upgrade",
        art = "upgrade",
        description = "Gear better than what is equipped.",
        needs = { "showUpgradeIcon" },
        texture = "Interface\\Buttons\\JumpUpArrow",
        coords = ARROW_COORDS,
        color = { 0.4, 1, 0.2 },
        inset = 4,
        background = CIRCLE
    })
    self:AddLegend({
        Entry("upgrade", "Higher item level", "Its item level is higher than that of what you have equipped in its slot. Without Pawn this is what every arrow goes by. With Pawn it is for gear Pawn has no verdict on, where \"Also higher item level gear\" below is on.", nil, { "showUpgradeIcon", "showItemLevelUpgrades" }),
        Entry("upgradePawn", "Pawn says so", "The Pawn addon rates the piece an upgrade over what you have equipped, by the stat weights of your scale.", nil, { "showUpgradeIcon", NeedsPawn }),
        Entry("upgradeOtherSpec", "Another spec or gear set", "An upgrade for a gear set you are not wearing or for another of your specializations. Shown with \"Also for gear I am not wearing\" below.", nil, { "showUpgradeIcon", "showOtherSpecUpgrades" }),
        Entry("lowSkill", "Not until its level", "An upgrade the toon is not yet of the level to wear.", nil, { "showUpgradeIcon" }),
        Entry("own", "Also a look to learn", "On an item that has a look to learn as well, the arrow is small on that icon.", "upgrade", { "showUpgradeIcon" }),
        Entry("equal", "Same item level", "A piece of the item level you have equipped. Shown where \"Same item level as equipped\" below is set to the neutral icon.", nil, { NeedsNeutralSameLevel }),
    })
    local showUpgrade = self:AddCheckbox({ key = "showUpgradeIcon", text = "Show the upgrade arrow", tooltip = "Shows the arrow when Pawn calls an item an upgrade or, without a Pawn verdict, when its item level is higher than what is equipped.", configSection = "Icon", configValue = "ShowUpgradeIcon" })
    local inBags = self:AddCheckbox({ key = "showUpgradeInBankAndBags", text = "In bags and bank", tooltip = "Show the arrow on items in your bags and bank. Everywhere else it follows the option above.", configSection = "Icon", configSubsection = "ShowUpgrades", configValue = "BankAndBags" },
        { indent = 1, dependsOn = showUpgrade })
    -- Which of the bags' upgrades get the arrow (CaerdonBestUpgrades.lua), with the row that
    -- says why a piece has none.
    local bestOnly = self:AddCheckbox({ key = "bestUpgradeOnly", text = "Only on the best one for each slot", tooltip = "Of several upgrades for the same slot, only the one you would put on keeps the arrow: the best in your bags, and a piece in your bank only where it beats those. Two rings or two trinkets keep theirs where both are worth wearing. The arrow stays on every piece where the pieces cannot be ranked on one measure: Pawn's verdict without numbers, gear you are not wearing, a weapon weighed together with another.", configSection = "Icon", configValue = "BestUpgradeOnly" },
        { indent = 2, dependsOn = inBags })
    self:AddCheckbox({ key = "showBetterUpgrade", text = "Say in its tooltip which piece is better", tooltip = "Adds a row to the tooltip of an upgrade that has no arrow because another piece is better: that piece, and whether it is in your bags or your bank.", configSection = "Tooltip", configValue = "ShowBetterUpgrade" },
        { indent = 3, dependsOn = bestOnly })
    -- The auction house's column for the arrow: one more place the arrow shows, so its switch
    -- is here under the arrow's, which it needs, and named as the place above it is. What the
    -- column is, is the tooltip's to say.
    self:AddCheckbox({ key = "auctionUpgradeColumn", text = "In the auction house", tooltip = "Adds a column for the upgrade arrow and the item level gain while you browse weapons or armor you could wear, and one for each auction's upgrade percentage on the page of such a piece. Off: the auction house shows neither. The list of auctions has the column only while your settings leave something to put in it.", configSection = "Auction", configValue = "UpgradeColumn" },
        { indent = 1, dependsOn = showUpgrade })
    -- One more place of the arrow's: a piece that is saved in a gear set. Not about what a
    -- piece is measured against, which is the list further down.
    self:AddCheckbox({ key = "showUpgradeOnGearSets", text = "On pieces saved in a gear set", tooltip = "Show the arrow on items that belong to a saved gear set. With the gear set icon on, it sits on that icon as a small badge. Off: a gear set piece never shows the arrow.", configSection = "Icon", configValue = "ShowUpgradeOnGearSets" },
        { indent = 1, dependsOn = showUpgrade })
    -- Without Pawn the item level is all the arrow goes by: both are shown as they then are, on.
    local function WithoutPawn()
        return PawnShouldItemLinkHaveUpgradeArrowUnbudgeted == nil
    end
    local WITHOUT_PAWN = "Without the Pawn addon the arrow always goes by item level."
    local showItemLevel = self:AddCheckbox({ key = "showItemLevelUpgrades", text = "Also higher item level gear", tooltip = "With Pawn: also shows the arrow, in its form for a higher item level, on gear with a higher item level than what is equipped when Pawn has no verdict on it (a trinket, a piece Pawn has no values for, a row of the auction house's list, whose stats the game does not give until it is opened).", forcedTooltip = WITHOUT_PAWN, configSection = "Icon", configValue = "ShowItemLevelUpgrades" },
        { indent = 1, dependsOn = showUpgrade, forcedOn = WithoutPawn })
    self:AddCheckbox({ key = "itemLevelOverPawn", text = "Even when Pawn rates the equipped piece higher", tooltip = "For when item level is what counts (a gear score to reach, a game mode that goes by item level): a higher item level is then always an upgrade.", forcedTooltip = WITHOUT_PAWN, configSection = "Icon", configValue = "ItemLevelOverPawn" },
        { indent = 2, dependsOn = showItemLevel, forcedOn = WithoutPawn })
    -- What the toon keeps beside what it wears: the switch, and under it the gear sets and
    -- specs it is for (AddLoadoutList).
    local showOtherSpecs = self:AddCheckbox({ key = "showOtherSpecUpgrades", text = "Also for gear I am not wearing", tooltip = "Shows the arrow, in its form for another spec or gear set, on gear that is an upgrade for a gear set you are not wearing or for another of your specializations: the ones ticked below. With Pawn a piece is scored on the scale of the gear set or spec, against that set's pieces, or against what you are wearing for a spec with no gear set. The gear set of the spec you are playing counts the same way for a slot where you are not wearing its piece.", configSection = "Icon", configValue = "ShowOtherSpecUpgrades" },
        { indent = 1, dependsOn = showUpgrade })
    self:AddLoadoutList(showOtherSpecs)
    self:AddCheckbox({ key = "showUpgradeLevelDelta", text = "Show the item level gain", tooltip = "Displays the item level difference, such as +5, on an upgrade.", configSection = "Icon", configValue = "ShowUpgradeLevelDelta" })
    -- The tooltip lines that say what the arrow is for. A switch of their own, not one under the
    -- arrow's: they are shown whether the arrow is or not.
    local showLoadoutUpgrades = self:AddCheckbox({ key = "showLoadoutUpgrades", text = "Say what an upgrade is for, and by how much, in its tooltip", tooltip = "Adds a line to the tooltip of gear that is an upgrade: for what you are wearing, for one of your gear sets, or for another specialization. It names the gear set or spec and how much better the piece is on that spec's Pawn scale, with the arrow the piece has in your bags. Shown at the bottom with Pawn's lines, in place of Pawn's own upgrade note and its \"your best\" marks for the same spec. The lines for other gear follow \"Also for gear I am not wearing\" above.", configSection = "Tooltip", configValue = "ShowLoadoutUpgrades" })
    -- Pawn's own notes for the same gear are left out by default, which nothing on this page
    -- said in so many words: the switch says it, and the text under it why (author decision:
    -- the player is to be able to see both, to judge the addon's numbers by, and is to be told
    -- on the page, not in a text that shows on hover, why the two can differ).
    self:AddCheckbox({ key = "keepPawnUpgradeNotes", text = "Keep Pawn's own upgrade notes beside them", tooltip = "Off: Pawn's own upgrade notes and \"your best\" marks are hidden wherever this addon has a verdict of its own, and this addon's lines are shown in their place. Those lines use your Pawn weights, but compare with different gear (see below), so their percentages will often differ from the ones Pawn would show.\n\nOn: Pawn's notes are shown as well, above this addon's lines. Expect different numbers for the same scale; the arrow on the item follows this addon's. A piece Pawn calls an upgrade and this addon does not has this addon's number beneath, in grey.", configSection = "Tooltip", configValue = "KeepPawnUpgradeNotes" },
        { indent = 1, dependsOn = showLoadoutUpgrades })
    self:AddLabel("Pawn's notes are left out because the two do not measure the same thing, and the arrow on an item goes by this addon's numbers. Pawn compares a piece with what you are wearing, at its own item level. This addon compares it:\n" ..
        "- with the gear set of that spec, or the set you tied to the scale, where that is not what you have on\n" ..
        "- at PvP levels, where you marked the set for PvP\n" ..
        "- by what both hands would hold: a one-hander together with the best one-hander in your bags against a two-hander, and a two-hander against both weapons it would replace, which Pawn does not compare",
        { indent = 2 })
    -- A set's bonus (a tier set's and the like) is what an upgrade's arrow does not weigh: the
    -- tooltip says what wearing the piece would do to one. A switch of its own: the lines are
    -- there for a piece that is no upgrade too, and without Pawn.
    self:AddCheckbox({ key = "showSetBonusChanges", text = "Say in its tooltip when wearing a piece would gain or lose a set bonus", tooltip = "Adds a line to the tooltip of gear that would complete a set bonus of what you are wearing, or break one by taking the place of a set piece. The upgrade arrow does not weigh set bonuses, so a piece can have the arrow and this warning.\n\n\"May lose\" is shown where the game has not yet said at how many pieces the bonus begins: its tooltips only give that number while you do not have the bonus. It is remembered the first time a piece of the set is seen with fewer pieces on.", configSection = "Tooltip", configValue = "ShowSetBonusChanges" })
    self:AddDropdown({ key = "sameLevelItems", text = "Same item level as equipped:", configSection = "Icon", configValue = "SameLevelBehavior" }, {
        { title = "No Icon", value = "none", tooltip = "Keep same-level pieces quiet (no neutral or sellable icons)." },
        { title = "Sellable", value = "sellable", tooltip = "Treat same-level pieces as sellable duplicates." },
        { title = "Neutral Balance", value = "neutral", tooltip = "Show the neutral balance icon so you can evaluate them manually." }
    })

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "Needed for a quest",
        art = "quest",
        description = "A quest item, or anything a quest will ask you to hand in.",
        needs = { "showQuestItems" },
        texture = "Interface\\MINIMAP\\MapQuestHub_Icon32",
        coords = ARROW_COORDS
    })
    self:AddLegend({
        Entry("quest", "A quest you can do again", "A quest item that only a quest you can do again still takes, and that has nothing else to it: the quest icon with the sellable or the auction icon small on it.", "sellable", { "showQuestItems" }),
        Entry("quest", "Can be read", "A copy in your bags that can be read: the quest icon with that icon small on it.", "readable", { "showQuestItems" }),
    })
    local showQuest = self:AddCheckbox({ key = "showQuestItems", text = "Show the quest icon", tooltip = "Marks quest items and items that a quest in your log takes. It comes before the learnable icons, because the item has to be in your bags when you hand the quest in. One switch for every window.", configSection = "Icon", configValue = "ShowQuestItems" })
    local showUpcoming = self:AddCheckbox({ key = "showUpcomingQuestItems", text = "Also for quests I have not picked up yet (needs QuestieDB or AllTheThings)", tooltip = "Also marks items that a quest you have not picked up yet will ask for. Uses the data of the QuestieDB or the AllTheThings addon, whichever is installed; without either only the quests in your log are checked.", configSection = "Icon", configValue = "ShowUpcomingQuestItems" },
        { indent = 1, dependsOn = showQuest })
    self:AddDropdown({ key = "upcomingQuestLevels", text = "Quests ahead of my level, within:", configSection = "Icon", configValue = "UpcomingQuestLevels", width = 150 }, {
        { title = "2 levels",  value = "2",   tooltip = "Only quests you can take almost now." },
        { title = "5 levels",  value = "5",   tooltip = "Quests you can take within the next five levels." },
        { title = "10 levels", value = "10",  tooltip = "Quests you can take within the next ten levels." },
        { title = "20 levels", value = "20",  tooltip = "Quests you can take within the next twenty levels." },
        { title = "Any number of levels", value = "any", tooltip = "Every quest you will be able to take later, however far off. Quests you have outgrown are the option below." }
    }, { indent = 2, dependsOn = showUpcoming })
    self:AddCheckbox({ key = "includeTrivialQuests", text = "Also quests that have turned gray for this character", tooltip = "A quest turns gray once it is so far below your level that it gives almost no experience. Quests below your level that are not gray yet always count; this adds the gray ones, for those who do every quest.", configSection = "Icon", configValue = "IncludeTrivialQuests" },
        { indent = 2, dependsOn = showUpcoming })
    self:AddLabel("A later quest of a chain you are on always counts.", { indent = 2,
        tooltip = "Whatever its level. Quests below your level count until they turn gray; the option above adds the gray ones." })
    -- Two switches: the count is a row more, another addon may name the quests already, and the
    -- count alone says how many to keep.
    self:AddCheckbox({ key = "showQuestNames", text = "List the quests in the item's tooltip", tooltip = "Adds a row for each quest to the tooltip of an item a quest takes or starts: the quest's level and name, in the color your quest log gives a quest of that level, and how many of the item it takes. A quest in your log has a question mark in front, one you have not picked up this icon. With more than three quests, the first three. A quest item that keeps this icon for a quest you can do again, an event's quest or one that asks for a reputation has that quest listed too, with the faction it is for and where you stand with it below.", configSection = "Tooltip", configValue = "ShowQuestNames" },
        { indent = 1, dependsOn = showQuest })
    self:AddCheckbox({ key = "showQuestTotal", text = "Show in the item's tooltip how many you have collected for quests", tooltip = "Adds a row to the tooltip of an item your quests take: how many you have in your bags and bank of how many the quests take in all, green once you have enough. Only where every one of those quests says how many it takes.\n\nWith the list of quests on and a single quest, that quest's row has the count and no row is added.", configSection = "Tooltip", configValue = "ShowQuestTotal" },
        { indent = 1, dependsOn = showQuest })
    -- Only on a client that has the crates (WoW Forever): elsewhere there is no choice.
    if CaerdonCrates:IsAvailable() then
        self:AddCheckbox({ key = "showCrates", text = "Waylaid Crates, and the goods that fill them", tooltip = "A Waylaid Crate has this icon, and once you own a whole bundle of the goods that fill it the \"Learnable by this toon\" star with this icon small on it: fill it and hand it in.\n\nOf the bundles on its list one is kept for it: a bundle you have whole, the cheapest at auction where you have several, or else the one that costs least to finish. The piles that make that bundle up have this icon; the rest of your cloth, ore and herbs is judged as before. Several crates each keep a bundle of their own. Bags and bank are counted, the mailbox is not.\n\nThe tooltip of a crate lists its bundles with what you have of each, and the tooltip of the goods says which crate they are kept for (with the list of quests in the tooltip on).", configSection = "Icon", configValue = "ShowCrates" },
            { indent = 1, dependsOn = showQuest })
    end
    self:AddCheckbox({ key = "showQuestItemsInAuction", text = "Show in the auction house", tooltip = "Also show the icon on auction house listings: an item one of your quests takes is one to buy.", configSection = "Icon", configValue = "ShowQuestItemsInAuction" },
        { indent = 1, dependsOn = showQuest })
    -- No switch: the choice is made in the game's own window, per character and per faction.
    -- Said here, since an icon that is missing for it has no other explanation on screen.
    self:AddLabel("Factions you set to Inactive in the reputation window do not count.", { indent = 1,
        tooltip = "A faction you have moved to Inactive in the game's reputation window counts as one this character is not working on. A quest that is only a way to gain that faction's reputation (one offered up to a standing, or one you can do again for it) then gives its items no quest icon" ..
        (CaerdonCrates:IsAvailable() and ", and Waylaid Crates and their goods have none while the faction you hand the crates in for is inactive" or "") ..
        ". A quest item that no other quest is left for is then marked to sell, or to mail where another of your toons is still working on that faction. Quests you do once and quests in your log are not affected. Make the faction active again to have the icons back." })

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "Worth auctioning",
        art = "auction",
        needs = { "showAuctionValue" },
        description = "Sells for enough more at auction than at a vendor to be worth the trip. Needs Auctionator or Daylight UI's Auction House.",
        tooltip = "The prices are Auctionator's or Daylight UI's Auction House's; with both, the one that saw the item last. At the auction house this icon is as large as \"Learnable by this toon\" and is the one that moves.",
        atlas = "Auctioneer",
        texture = "Interface\\MoneyFrame\\UI-GoldIcon",
        goldRing = 0.86
    })
    local showAuction = self:AddCheckbox({ key = "showAuctionValue", text = "Show in bags and bank", tooltip = "Shows an auction icon in place of the sellable icon, and on trade goods with no other icon, when its auction price, after the auction house cut and a deposit allowance, beats the vendor price by enough to be worth the trip. Stackable goods are judged on everything you own, or on your spare piles where you keep the others. Learnable, upgrade and quest icons always come first.", configSection = "Icon", configValue = "ShowAuctionValue" })
    self:AddDropdown({ key = "auctionMinProfit", text = "Minimum profit:", configSection = "Icon", configValue = "AuctionMinProfit", width = 190 }, {
        { title = "Automatic (25c per level)", value = "auto",  tooltip = "Scales with your level: 2s 50c at level 10, 15s at level 60." },
        { title = "1 silver",                  value = "100",   tooltip = "List anything that clears 1 silver over vendoring." },
        { title = "5 silver",                  value = "500",   tooltip = "Require 5 silver over vendoring." },
        { title = "10 silver",                 value = "1000",  tooltip = "Require 10 silver over vendoring." },
        { title = "50 silver",                 value = "5000",  tooltip = "Require 50 silver over vendoring." },
        { title = "1 gold",                    value = "10000", tooltip = "Require 1 gold over vendoring." },
        { title = "5 gold",                    value = "50000", tooltip = "Require 5 gold over vendoring." }
    }, { indent = 1, dependsOn = showAuction })
    self:AddDropdown({ key = "auctionTradeGoods", text = "On trade goods:", configSection = "Icon", configValue = "AuctionTradeGoods", width = 230 }, {
        { title = "Any worth listing",              value = "all",         tooltip = "Every trade good with no other icon that is worth listing." },
        { title = "Not ones I keep for my recipes", value = "skill",       tooltip = "Leaves out an ingredient this toon keeps for one of its recipes. Which recipes it keeps materials for is chosen per profession on the Toons page." },
        { title = "Never",                          value = "none",        tooltip = "No auction icon on trade goods. It still replaces the sellable icon where the auction house pays more." }
    }, { indent = 1, dependsOn = showAuction })
    self:AddCheckbox({ key = "auctionConsumables", text = "On food, potions and other consumables", tooltip = "Shows the auction icon on a consumable you have no more use for, where the auction house pays enough more: food, drink, potions and bandages you have outgrown, and consumables only another class can use. Off: these keep the sellable icon.", configSection = "Icon", configValue = "AuctionConsumables" },
        { indent = 1, dependsOn = showAuction })
    self:AddCheckbox({ key = "showAuctionValueInTooltip", text = "Say in its tooltip what it would bring", tooltip = "Adds a row to the tooltip of an item that has this icon: the price for one that the icon goes by, how many of them it counts, and how much more than a vendor that pays after the auction house's cut and a deposit allowance.", configSection = "Tooltip", configValue = "ShowAuctionValue" },
        { indent = 1, dependsOn = showAuction })
    -- Not under the icon's switch: these rows are on every item, icon or none. Off unless the
    -- player asks for them, since the auction addons have price lines of their own; and not
    -- to be switched on while one of those has its lines on, which the notice below says.
    local function OtherPriceLines()
        return CaerdonAuctionValue and CaerdonAuctionValue.GetOtherPriceLines and CaerdonAuctionValue:GetOtherPriceLines() or {}
    end
    local PRICE_LINE_SWITCH = {
        ["Daylight UI"] = "\"Auction prices on item tooltips\" in Daylight UI's Auction House settings",
        ["Auctionator"] = "the auction and vendor tooltips in Auctionator's settings",
    }
    local function PriceLinesNotice(others)
        if #others == 0 then
            return nil
        end
        local switches = {}
        for _, name in ipairs(others) do
            switches[#switches + 1] = PRICE_LINE_SWITCH[name] or name
        end
        return table.concat(others, " and ") .. (#others > 1 and " are" or " is") ..
            " adding price lines to item tooltips already, so the rows of the option above are left out" ..
            (CaerdonCrates:IsAvailable() and ", and with Daylight UI's on so are the prices in a Waylaid Crate's rows" or "") ..
            ". To have the ones here instead, switch off " .. table.concat(switches, " and ") .. "."
    end
    self:AddCheckbox({ key = "showPricesInTooltip", text = "Show the auction and vendor price in every item's tooltip", tooltip = "Adds two rows at the bottom of every item's tooltip, each with its icon: what the pile goes for at auction, by the same prices this icon goes by, and what a vendor pays for it. A bound item has the vendor's alone. An item with this icon has the icon's own row for the auction price.\n\nBoth are for the whole pile; hold Shift for the price of one. The vendor row takes the place of the game's own sell price line.\n\nOff unless you switch it on: Auctionator and Daylight UI add price lines of their own. While theirs are on these rows are left out, and this option cannot be changed.", configSection = "Tooltip", configValue = "ShowPrices" },
        { usable = function() return #OtherPriceLines() == 0 end })
    self:AddNotice(function()
        local text = PriceLinesNotice(OtherPriceLines())
        return text, text ~= nil
    end, { indent = 1, longest = PriceLinesNotice({ "Auctionator", "Daylight UI" }) })

    ---------------------------------------------------------------------------------------------
    -- The sell list's window opens the page here.
    self:AddAnchor("sellable")
    self:AddIconHeader({
        title = "Sellable",
        art = "sellable",
        description = "Something this toon has no further use for and can sell to a vendor.",
        tooltip = "At a vendor this icon is as large as \"Learnable by this toon\" and is the one that moves.",
        texture = "Interface\\Store\\category-icon-bag",
        coords = STORE_ICON_COORDS
    })
    -- What is done with them, before where they are shown: neither depends on the other.
    self:AddLabel("Actions:")
    self:AddCheckbox({ key = "showSellList", text = "List them at a vendor, with a button that sells them", tooltip = "Opens a list of the items in your bags that this icon is for whenever you open a vendor's window, whether or not the icon is shown on them. Only this icon: nothing that is worth auctioning, and no quest item.\n\nA click sells up to 12 of them, as many as the vendor's buyback holds, so a sale can be taken back there. \"Keep\" on a row puts the item on your Items page, and it is never marked to sell again.\n\nWith this off, /caerdon sell opens the list at a vendor.", configSection = "Merchant", configValue = "ShowSellList" })
    self:AddCheckbox({ key = "autoSell", text = "Sell them at a vendor automatically", tooltip = "Sells the items in your bags that this icon is for as you open a vendor's window, with no click: 12 at the most on each visit, as many as the vendor's buyback holds, so each can be bought back.\n\nWith the list above on, it shows what was sold, each with a button that buys it back. With it off, a chat line says what was sold, and the items are on the vendor's buyback tab.\n\nAn item you buy back is not sold automatically again until you log out or reload, and you are asked once whether to keep it from now on.", configSection = "Merchant", configValue = "AutoSell" })
    self:AddLabel("Show in:")
    self:AddCheckboxGrid({
        { key = "sellableInBankAndBags", text = "Bags and bank", tooltip = "Show the icon on items in your bags and bank.", configSection = "Icon", configSubsection = "ShowSellable", configValue = "BankAndBags" },
        { key = "sellableInGuildBank", text = "Guild bank", tooltip = "Show the icon on items in the guild bank.", configSection = "Icon", configSubsection = "ShowSellable", configValue = "GuildBank" },
    })
    self:AddCheckbox({ key = "showSellReason", text = "Say in its tooltip why it is one to sell", tooltip = "Adds a row to the tooltip of an item in your bags or bank that has this icon, or the auction icon in its place: which of the choices below made it one to sell, such as \"Not an upgrade\" or \"Outgrown food or drink\". An item you have a rule for on the Items page has the rule's own row instead.", configSection = "Tooltip", configValue = "ShowSellReason" })
    self:AddCheckbox({ key = "showOutdatedFood", text = "Food and drink I have outgrown", tooltip = "Shows the sellable icon on food or drink when you carry a better one of the same kind that you can use. Your best food and best drink are never marked; of several that are equally good, the one you carry the most of is kept. Hunters keep food their pet still eats.", configSection = "Icon", configValue = "ShowOutdatedFood" })
    self:AddCheckbox({ key = "showOutgrownPotions", text = "Healing and mana potions I have outgrown", tooltip = "Keeps a full stack of your best healing potions and of your best mana potions that you carry and can use, and shows the sellable icon on the stacks after those. Your best potion of each is always kept, however many you carry. Below it whole stacks are kept, the largest first, until they make up a full stack: with a few of your best potion, a full stack of the next one is kept and a partial stack beside it is marked. Never on a potion that restores both health and mana or does anything else, and never on elixirs or flasks.", configSection = "Icon", configValue = "ShowOutgrownPotions" })
    self:AddCheckbox({ key = "showOutgrownBandages", text = "Bandages I have outgrown", tooltip = "Keeps a full stack of your best bandages that you carry and can use, and shows the sellable icon on the stacks after those. The best is the bandage that asks for the highest rank of its skill. Your best bandage is always kept, however many you carry. Below it whole stacks are kept, the largest first, until they make up a full stack. Never on a bandage you cannot use yet, and never on one that binds to you, such as a battleground's.", configSection = "Icon", configValue = "ShowOutgrownBandages" })
    self:AddCheckbox({ key = "showOutgrownIngredients", text = "Ingredients my recipes have outgrown", tooltip = "Shows the sellable icon on an ingredient that recipes of this toon's take when it keeps it for none of them. Which recipes it keeps materials for is chosen per profession on the Toons page; left alone, that is every recipe that would still give skill, and at the profession's highest rank the recipes it knows that are not gray. Each profession has to have been opened once so its recipes are recorded. Never on an ingredient no recipe of yours takes, one that another toon gets the mail icon for, or food kept for a hunter's pet.", configSection = "Icon", configValue = "ShowOutgrownIngredients" })
    -- What the option below waits for: the professions whose recipes are not all known
    -- here, a toon a part ("Name: Alchemy, Cooking; Other: Mining"), and how many they are.
    -- nil and 0 where nothing is missing. It is said on the option's own row and in its
    -- hover text, which take no room while there is nothing to say: a line of its own under
    -- the option kept the room of its longest text, a gap once everything was read.
    local function UnreadProfessions()
        local unread = CaerdonIngredients and CaerdonIngredients.GetUnreadProfessions and
            CaerdonIngredients:GetUnreadProfessions() or {}
        if #unread == 0 then
            return nil, 0
        end
        local parts, byToon = {}, {}
        for _, entry in ipairs(unread) do
            local part = byToon[entry.toon]
            if not part then
                part = { toon = entry.toon, names = {} }
                byToon[entry.toon] = part
                parts[#parts + 1] = part
            end
            part.names[#part.names + 1] = entry.professionName
        end
        local shown = {}
        for index = 1, math.min(#parts, 8) do
            shown[index] = parts[index].toon .. ": " .. table.concat(parts[index].names, ", ")
        end
        return table.concat(shown, "; ") ..
            (#parts > 8 and string.format("; and %d more toons", #parts - 8) or ""), #unread
    end
    local UNUSED_TEXT = "Trade goods none of my toons have a use for"
    local UNUSED_TOOLTIP = "Shows the sellable icon on a crafting material that none of your toons on this realm keeps for a recipe: no recipe of this toon's takes it, and no recipe that another toon keeps materials for does. Which recipes a toon keeps materials for is chosen per profession on the Toons page.\n\nA spell reagent (Shiny Fish Scales, an Ankh) counts here too while no spell any of your toons has seen takes it. One a class's spell takes is kept by that class's toons and sold by the others, with or without this option.\n\nOnly once the recipes of every profession of every toon are known here, so a material is not marked because a profession was never looked at. Until then this option's row says how many professions it waits for, and this text names them at its end. For each of them, open the profession's window on that toon once with no filter on its list, or choose \"Nothing\" for it on the Toons page.\n\nNever on an item with a use of its own, one a quest takes, one a recipe can take as an optional reagent, or food kept for a hunter's pet. The addon knows recipes and quests, and nothing else a material may be good for: an item you want to keep all the same gets a rule on the Items page."
    local unusedBox = self:AddCheckbox({ key = "showUnusedTradeGoods", text = UNUSED_TEXT, tooltip = function()
        local waiting = UnreadProfessions()
        if not waiting then
            return UNUSED_TOOLTIP
        end
        return UNUSED_TOOLTIP .. "\n\n|cffff8040Not in effect yet.|r It waits for the recipes of " .. waiting .. "."
    end, configSection = "Icon", configValue = "ShowUnusedTradeGoods" })
    local refreshUnusedBox = unusedBox.caerdonRefresh
    unusedBox.caerdonRefresh = function()
        refreshUnusedBox()
        local _, count = UnreadProfessions()
        unusedBox.label:SetText(UNUSED_TEXT .. (count > 0 and string.format("  |cff999999(waits for %d %s)|r", count,
            count == 1 and "profession" or "professions") or ""))
    end
    unusedBox.caerdonRefresh()
    self:AddCheckbox({ key = "showUnlearnableRecipes", text = "Soulbound recipes of a profession I do not have", tooltip = "Shows the sellable icon on a recipe that is bound to this toon and belongs to a profession it has not learned, once both of its primary profession slots are taken. Never while a slot is free, and never for cooking, first aid or fishing, which can always be learned. Switch this off if you keep such recipes for a change of profession.", configSection = "Icon", configValue = "ShowUnlearnableRecipes" })
    self:AddCheckbox({ key = "showSpareBags", text = "Bags no bigger than the ones I have equipped", tooltip = "Shows the sellable icon on a bag when every bag slot it fits is filled and it would improve none of them. Never while such a slot is empty, and never when the comparison is unclear, such as a herb bag against a reagent bag. A quiver is only marked when you have one of its kind equipped that is at least as big. Where the bank has bag slots of its own, an ordinary bag is never marked while there is a place for it there: a slot you bought that is empty or holds a smaller bag, or a slot you have not bought yet when the bag is as big as the smallest bag you wear.", configSection = "Icon", configValue = "ShowSpareBags" })
    self:AddLabel("Your own rule for an item: the Items page.",
        { tooltip = "A rule of your own for an item (keep it, sell it, mail it to one toon) comes before everything here." })

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "From an older expansion",
        art = "oldexpansion",
        description = "Left over from an earlier expansion, to help clear out the bags.",
        texture = "Interface\\Store\\category-icon-wow",
        coords = STORE_ICON_COORDS
    })
    self:AddLabel("Mark:")
    self:AddCheckboxGrid({
        { key = "showOldExpansionReagents", text = "Reagents", tooltip = "Add the icon to reagents from older expansions.", configSection = "Icon", configSubsection = "ShowOldExpansion", configValue = "Reagents" },
        { key = "showOldExpansionUsable", text = "Usable items", tooltip = "Add the icon to usable items from older expansions.", configSection = "Icon", configSubsection = "ShowOldExpansion", configValue = "Usable" },
        { key = "showOldExpansionOther", text = "Other items", tooltip = "Add the icon to any other items from older expansions.", configSection = "Icon", configSubsection = "ShowOldExpansion", configValue = "Other" },
        { key = "showOldExpansionUnknown", text = "Unknown expansion", tooltip = "Add the icon to items that do not say which expansion they are from. This happens more often than it should and is rarely useful.", configSection = "Icon", configSubsection = "ShowOldExpansion", configValue = "Unknown" },
    })
    self:AddCheckbox({ key = "showOldExpansionInAuction", text = "Show in the auction house", tooltip = "Also show the icon on auction house listings, for the kinds of item chosen above.", configSection = "Icon", configSubsection = "ShowOldExpansion", configValue = "Auction" })

    ---------------------------------------------------------------------------------------------
    self:AddIconHeader({
        title = "Binding text",
        description = "Text on the item saying how it binds or which gear set it belongs to.",
        label = "BoE"
    })
    self:AddLabel("Show in:")
    self:AddCheckboxGrid({
        { key = "bindingInBankAndBags", text = "Bags and bank", tooltip = "Show binding text on items in your bags and bank.", configSection = "Binding", configSubsection = "ShowStatus", configValue = "BankAndBags" },
        { key = "bindingInGuildBank", text = "Guild bank", tooltip = "Show binding text on items in the guild bank.", configSection = "Binding", configSubsection = "ShowStatus", configValue = "GuildBank" },
        { key = "bindingInMerchant", text = "Vendor", tooltip = "Show binding text on items a vendor sells.", configSection = "Binding", configSubsection = "ShowStatus", configValue = "Merchant" },
    })
    self:AddLabel("Show:")
    self:AddCheckboxGrid({
        { key = "showBoE", text = "Bind on equip", tooltip = "Shows BoE on items that bind when equipped.", configSection = "Binding", configValue = "ShowBoE" },
        { key = "showWuE", text = "Warbound until equipped", tooltip = "Shows WuE on items you can send to your other characters until one of them equips it (\"Account bound until equipped\" on WoW Forever).", configSection = "Binding", configValue = "ShowWuE" },
        { key = "showBoA", text = "Bind on account", tooltip = "Shows BoA on items that are bound to your account.", configSection = "Binding", configValue = "ShowBoA" },
        { key = "showBoARepItems", text = "Reputation items (BoA)", tooltip = "Shows BoA on account-bound reputation items.", configSection = "Binding", configValue = "ShowBoARepItems" },
        { key = "showGearSets", text = "Gear set names", tooltip = "Shows the gear set's name on items that belong to a saved gear set.", configSection = "Binding", configValue = "ShowGearSets" },
        { key = "showGearSetsAsIcon", text = "Gear set icon", tooltip = "Shows an icon on items that belong to a saved gear set.", configSection = "Binding", configValue = "ShowGearSetsAsIcon" },
    })

    ---------------------------------------------------------------------------------------------
    -- The icons with no options of their own: what each is, and nothing to choose.
    self:AddSection("Other icons")
    local otherIcons = {
        Entry("openable", "Can be opened", "Something in your bags that opens to give what is inside it: a bag of loot, a clam, a crate."),
        Entry("locked", "Locked", "A lockbox or a practice lock that has not been unlocked yet."),
        Entry("readable", "Can be read", "Something in your bags that can be read: a book, a letter, a note."),
        Entry("refundable", "Can still be refunded", "Bought from a vendor that still takes it back for what it cost."),
        Entry("canCombine", "A pile to combine", "Pieces that combine into something once you have enough of them."),
        Entry("readyToCombine", "Ready to combine", "You have enough of these: use one to combine them."),
        Entry("gearSet", "In a gear set", "A piece of a gear set you saved. Shown with \"Gear set icon\" under \"Binding text\" above.", nil, { "showGearSetsAsIcon" }),
        Entry("waiting", "Still loading", "The game has not said yet what the item is."),
    }
    -- Only on a client that has housing.
    if CaerdonHousingMixin and CaerdonHousingMixin.IsSupported() then
        table.insert(otherIcons, #otherIcons, Entry("housing", "Housing item you own",
            "A housing item you already own and can still hold more of. One you do not own yet has \"Learnable by this toon\".\n\nIn the Classic theme it is the item's own picture from the housing catalogue."))
    end
    self:AddLegend(otherIcons)
    self:AddLabel("An ingredient kept for a recipe has its profession's icon: the Toons page.",
        { tooltip = "Whether a kept ingredient is marked at all, and which recipes a toon keeps materials for, is chosen on the Toons page." })

    self:FinishLayout()
    -- For the sell list's window, whose Settings button opens this page.
    NS.IconsPage = self
end

SettingsRegistrar:AddRegistrant(function() CaerdonWardrobeConfigIcons:Register() end)
