local ADDON_NAME, NS = ...
local L = NS.L

local TooltipMixin, Tooltip = {}

local SpecMap = {
    [250] = "Blood Death Knight",
    [251] = "Frost Death Knight",
    [252] = "Unholy Death Knight",

    [577] = "Havoc Demon Hunter",
    [581] = "Vengeance Demon Hunter",

    [102] = "Balance Druid",
    [103] = "Feral Druid",
    [104] = "Guardian Druid",
    [105] = "Restoration Druid",

    [253] = "Beast Mastery Hunter",
    [254] = "Marksmanship Hunter",
    [255] = "Survival Hunter",

    [62] = "Arcane Mage",
    [63] = "Fire Mage",
    [64] = "Frost Mage",

    [268] = "Brewmaster Monk",
    [270] = "Mistweaver Monk",
    [269] = "Windwalker Monk",

    [65] = "Holy Paladin",
    [66] = "Protection Paladin",
    [70] = "Retribution Paladin",

    [256] = "Discipline Priest",
    [257] = "Holy Priest",
    [258] = "Shadow Priest",

    [259] = "Assassination Rogue",
    [260] = "Outlaw Rogue",
    [261] = "Subtlety Rogue",

    [262] = "Elemental Shaman",
    [263] = "Enhancement Shaman",
    [264] = "Restoration Shamana",

    [265] = "Affliction Warlock",
    [266] = "Demonology Warlock",
    [267] = "Destruction Warlock",

    [71] = "Arms Warrior",
    [72] = "Fury Warrior",
    [73] = "Protection Warrior"
}

function TooltipMixin:OnLoad()
    -- TODO: Add Debug enable option setting
    -- TODO: Figure out how to get Pet/Toy/Mount links working
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(...) Tooltip:OnTooltipSetItem(...) end)
    -- For the "Already known" line of an ensemble that still teaches something
    -- (OnRequirementLine): asked before the client adds a requirement line to any tooltip.
    TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.UsageRequirement,
        function(...) return Tooltip:OnRequirementLine(...) end)
    -- For the price rows (AddPrices): the client's own sell price line is kept off where they
    -- stand in its place, and they are added after everything else.
    TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice,
        function(...) return Tooltip:OnSellPriceLine(...) end)
    self:WatchForPrices()
    -- For the upgrade lines (OweUpgradeLines): the tooltips of the item looked at, and the
    -- comparison tooltips the client puts beside each of them.
    self:PlaceUpgradeLines(GameTooltip, ItemRefTooltip)
    self:NoteComparisonTooltips(ShoppingTooltip1, ShoppingTooltip2, ItemRefShoppingTooltip1, ItemRefShoppingTooltip2)
    -- For a host that takes the comparison line as chips (TakeComparisonChips): which
    -- comparison tooltip the client is filling, before any handler of that filling runs.
    TooltipDataProcessor.AddTooltipPreCall(Enum.TooltipDataType.Item, function(tooltip) Tooltip:OnItemTooltipFilling(tooltip) end)
end

local tooltipItem
-- The comparison tooltips the client puts beside an item's tooltip (NoteComparisonTooltips).
local comparisonTooltips = {}

-- The item level of the piece a tooltip shows, where its link is not the piece's own: a
-- tooltip the auction house fills by item key (item, level, suffix) has the plain item's link.
-- The item made for the tooltip is told (extraData.overrideItemLevel), as the auction feature
-- tells the item of a row, so that nothing is scored off that link
-- (types/EquipmentMixin.lua, IsKnownByAnotherLink).
local function PieceLevelOf(tooltip)
    local info = tooltip.GetPrimaryTooltipInfo and tooltip:GetPrimaryTooltipInfo()
    if type(info) == "table" and info.getterName == "GetItemKey" and type(info.getterArgs) == "table" then
        return tonumber(info.getterArgs[2])
    end
    return nil
end

-- The suffix the key of such a tooltip names, where it names one, and the name the piece has
-- with it: the auction house's own for the key. The link the tooltip shows is the item's
-- without the suffix, and the item is told that as well (extraData.keySuffix, keyName).
local function PieceSuffixOf(tooltip)
    local info = tooltip.GetPrimaryTooltipInfo and tooltip:GetPrimaryTooltipInfo()
    if type(info) ~= "table" or info.getterName ~= "GetItemKey" or type(info.getterArgs) ~= "table" then
        return nil
    end
    local suffix = tonumber(info.getterArgs[3])
    if not suffix or suffix == 0 then
        return nil
    end
    local keyInfo = C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo({
        itemID = info.getterArgs[1], itemLevel = info.getterArgs[2], itemSuffix = suffix })
    return suffix, keyInfo and keyInfo.itemName or nil
end

-- An item for the link a tooltip shows: the one it had where the link and what its key says
-- of the piece are the same.
local function ItemForTooltip(tooltip, link, had)
    local level = PieceLevelOf(tooltip)
    local suffix, name = PieceSuffixOf(tooltip)
    local hadData = had and had.extraData
    if had and had:GetItemLink() == link and (hadData and hadData.overrideItemLevel or nil) == level and
        (hadData and hadData.keySuffix or nil) == suffix and (hadData and hadData.keyName or nil) == name then
        return had
    end
    local extraData = (level or suffix) and { overrideItemLevel = level, keySuffix = suffix, keyName = name } or nil
    return CaerdonItem:CreateFromItemLink(link, extraData)
end

-- The copy a tooltip was filled from, where that is one in a slot of the toon's bags or
-- bank: the tooltip's data names the copy (guid), and the client says where it lies. An item
-- made from the tooltip's link is no copy, and what the addon says of one copy and not of the
-- item has to be asked of this one: an ingredient is one to send as a pile its quests leave
-- over and not as a pile they take, and not as a copy bound to the toon
-- (CaerdonItemMixin:GetIngredientStatus). Without it the button had the mail icon and its
-- tooltip named nobody.
-- nil for a tooltip of a link (a vendor's, an auction's, chat), for a copy that lies in no
-- bag slot (worn), and where the slot holds another item than the one the lines are for.
-- Second value, for the export: what was found.
local tooltipCopy, tooltipCopyKey
function TooltipMixin:GetCopyItem(tooltip, item)
    local data = tooltip.GetPrimaryTooltipData and tooltip:GetPrimaryTooltipData()
    local guid = type(data) == "table" and data.guid or nil
    if type(guid) ~= "string" or guid == "" then
        return nil, "its data names no copy"
    end
    local location = C_Item.GetItemLocation(guid)
    if not (location and location:IsBagAndSlot() and C_Item.DoesItemExist(location)) then
        return nil, "a copy that lies in no bag slot"
    end
    local bag, slot = location:GetBagAndSlot()
    if not item or C_Item.GetItemID(location) ~= item:GetItemID() then
        return nil, ("the copy in bag %s slot %s, another item than the one shown"):format(tostring(bag), tostring(slot))
    end
    local key = ("%s:%s:%s"):format(guid, tostring(bag), tostring(slot))
    if tooltipCopyKey ~= key then
        tooltipCopy, tooltipCopyKey = CaerdonItem:CreateFromBagAndSlot(bag, slot), key
    end
    return tooltipCopy, ("the copy in bag %s slot %s"):format(tostring(bag), tostring(slot))
end

local function ShowItemTooltip(tooltip)
    local itemName, itemLink, tooltipDataId = TooltipUtil.GetDisplayedItem(tooltip)
    if itemLink and itemName then
        tooltipItem = ItemForTooltip(tooltip, itemLink, tooltipItem)

        -- For merchant recipes (not sure if others), GetDisplayedItem returns the item created from the recipe rather than the recipe itself,
        -- so we compare to see if the ID from the tooltip data is the same as the item ID from the link.  If it's not, indicate it's an embedded item.
        local tooltipData = tooltip:GetPrimaryTooltipData()
        local shownItem = tooltipItem
        if tooltipData.id ~= tooltipItem:GetItemID() then
            shownItem = CaerdonItem:CreateFromItemID(tooltipData.id)
            -- Tooltip:ProcessTooltip(tooltip, tooltipItem, true)
        end

        -- Reported rather than raised, so the item's own lines below are still added.
        xpcall(function() Tooltip:AddRecipeLearners(tooltip, shownItem) end, geterrorhandler())
        -- The ingredient lines are of the copy where the tooltip is of one (GetCopyItem).
        local copyItem, copyNote
        xpcall(function()
            copyItem, copyNote = Tooltip:GetCopyItem(tooltip, shownItem)
            Tooltip:AddIngredientUsers(tooltip, copyItem or shownItem)
        end, geterrorhandler())
        -- The recipes a pile is kept for are of the copy alone: they say what its profession's
        -- icon is for, or why the pile has no icon.
        xpcall(function() Tooltip:AddIngredientKeptFor(tooltip, copyItem) end, geterrorhandler())
        xpcall(function() Tooltip:AddTaughtLearners(tooltip, shownItem) end, geterrorhandler())
        xpcall(function() Tooltip:AddQuestSendToons(tooltip, copyItem or shownItem) end, geterrorhandler())
        xpcall(function() Tooltip:AddOwnCopies(tooltip, shownItem) end, geterrorhandler())
        -- The quest lines are of the copy too: a pile its quests leave over has none.
        xpcall(function() Tooltip:AddQuestNames(tooltip, copyItem or shownItem) end, geterrorhandler())
        -- And a Waylaid Crate's bundles, or the crates a pile is kept for: of the copy as well.
        xpcall(function() Tooltip:AddCrateRows(tooltip, copyItem or shownItem) end, geterrorhandler())
        -- The weapon line is of the copy alone: one weapon is kept for a skill.
        xpcall(function() Tooltip:AddWeaponToTrain(tooltip, copyItem) end, geterrorhandler())
        -- Why an upgrade has no arrow: of the copy alone, which is what the bags' ranking is of.
        xpcall(function() Tooltip:AddBetterUpgrade(tooltip, copyItem) end, geterrorhandler())
        -- The auction line is of the copy too: the icon is one of the bags and the bank, and
        -- a spare pile has a verdict of its own.
        -- Why the copy has the sell icon, or the auction icon in its place: of the copy as well.
        xpcall(function() Tooltip:AddSellReason(tooltip, copyItem) end, geterrorhandler())
        local iconRow = false
        xpcall(function() iconRow = Tooltip:AddAuctionValue(tooltip, copyItem) == true end, geterrorhandler())
        -- The item rule's line is of the copy where the rule keeps an amount of the item, and
        -- is the auction line where the rule gave the copy that icon.
        xpcall(function() Tooltip:AddItemRule(tooltip, copyItem, shownItem, iconRow) end, geterrorhandler())
        -- The plain prices, where the player asked for them on every item: added last
        -- (OnPricesDue), of this item.
        local build = Tooltip:GetPriceBuild(tooltip)
        build.item, build.iconRow = copyItem or shownItem, iconRow
        Tooltip:OweUpgradeLines(tooltip, shownItem, copyNote)

        Tooltip:ProcessTooltip(tooltip, shownItem, false)
    end
end

function TooltipMixin:OnTooltipSetItem(tooltip)
    if tooltip.caerdonProcessing then
        return
    end

    -- Reported rather than raised: an error anywhere in there would leave caerdonProcessing
    -- set and silence every later tooltip.
    tooltip.caerdonProcessing = true
    xpcall(ShowItemTooltip, geterrorhandler(), tooltip)
    tooltip.caerdonProcessing = false
    -- The price rows, until the call that adds them after every other addon's is registered.
    if not Tooltip:PricesComeLate() then
        Tooltip:OnPricesDue(tooltip)
    end
end

-- Whether an item is an ensemble that still has something to teach: a consumable that teaches
-- a transmog set with a source the account has not collected. The set's own "collected" is
-- not the answer: it says the looks are known, from whichever source, and an ensemble
-- teaches sources (notes: Ensembles). Asked of the client each time, since the item's own
-- data may not have come yet when its tooltip is filled.
local function TeachesUncollectedSource(itemID)
    local transmogSetID = C_Item.GetItemLearnTransmogSet(itemID)
    if not transmogSetID then
        return false
    end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID)
    if classID ~= Enum.ItemClass.Consumable then
        return false
    end
    local setInfo = C_TransmogSets.GetSetInfo(transmogSetID)
    if not setInfo then
        return false
    end
    if not setInfo.collected then
        return true
    end
    local sourceIDs = C_TransmogSets.GetAllSourceIDs(transmogSetID)
    if sourceIDs then
        for _, sourceID in ipairs(sourceIDs) do
            local sourceInfo = C_TransmogCollection.GetSourceInfo(sourceID)
            if sourceInfo and not sourceInfo.isCollected then
                return true
            end
        end
    end
    return false
end

-- The client's "Already known" line is kept off the tooltip of an ensemble that still has a
-- source to teach: the toon has used one like it, and using this one teaches the rest.
--
-- Asked by the client before it adds a requirement line to a tooltip, whichever tooltip it is
-- filling (TooltipDataProcessor.AddLinePreCall). True keeps the line off; the tooltip's data
-- still holds it. The line is known by its requirement type, and by the data line's words
-- only where a requirement line names no type; the item by the data the tooltip is being
-- filled from. No font string is read. A value the client keeps secret is left alone.
function TooltipMixin:OnRequirementLine(tooltip, lineData)
    if type(lineData) ~= "table" then
        return nil
    end
    local requirementTypes = Enum.TooltipDataUsageRequirementType
    local requirementType = lineData.requirementType
    if issecretvalue(requirementType) then
        return nil
    elseif requirementType == nil then
        local text = lineData.leftText
        if text == nil or issecretvalue(text) or text ~= ITEM_SPELL_KNOWN then
            return nil
        end
    elseif not requirementTypes or requirementType ~= requirementTypes.NotAlreadyKnown then
        return nil
    end
    local info = tooltip and tooltip.GetProcessingTooltipInfo and tooltip:GetProcessingTooltipInfo()
    local data = info and info.tooltipData
    if type(data) ~= "table" or issecretvalue(data.type) or data.type ~= Enum.TooltipDataType.Item then
        return nil
    end
    local itemID = data.id
    if issecretvalue(itemID) or type(itemID) ~= "number" then
        return nil
    end
    return TeachesUncollectedSource(itemID) or nil
end

-- Whether the tooltip carries the client's "Already known" line.
local function TooltipSaysAlreadyKnown(tooltip)
    local data = tooltip.GetPrimaryTooltipData and tooltip:GetPrimaryTooltipData()
    local requirementTypes = Enum.TooltipDataUsageRequirementType
    for _, line in ipairs(data and data.lines or {}) do
        if line.type == Enum.TooltipDataLineType.UsageRequirement and requirementTypes and
            line.requirementType == requirementTypes.NotAlreadyKnown then
            return true
        end
        if line.leftText == ITEM_SPELL_KNOWN then
            return true
        end
    end
    return false
end

-- The rows that name the player's toons (below): a row a toon, with few words, as the quest
-- rows have it (AddQuestNames; author decision: a tooltip full of words is not read). In front
-- an icon that says what the toon is to the item, as large as the tooltip's text
-- (GetQuestRowIconSize); then the toon's name; on the right the one fact that goes with it.
--   send     the addon's mail icon, as on the button: the item is one to send to this toon.
--            The name green where it has its use of it now, gray where the use is a lesser one.
--   later    the addon's gray gear, its mark for "not yet of the level or the skill": the toon
--            could use it later. Gray.
--   has      the client's mark of someone ready: the toon has a copy already. Gray.
--   unknown  the client's mark of someone waited for: nothing is recorded of the toon. Gray.
-- Every row has two sides, the right one a blank of one pixel where there is no fact
-- (ROW_BLANK): Daylight UI draws a line with one side as a sentence that wraps, in which an
-- icon sat above its text (AddQuestNames). No more than TOON_ROWS rows from one list, then
-- how many more toons.
-- The rows of the toons that have a copy already have a switch of their own, off as the
-- settings start (Tooltip.ShowToonsWithCopy; author decision): they say why an item has no
-- mail icon, which is of use only to someone who does not take the icon's word, and with
-- many toons they are many rows that ask for nothing to be done.
local TOON_ROWS = 5
local ROW_BLANK = "|TInterface\\Common\\spacer:1:1|t"
local ROW_NO_ICON = "Interface\\Common\\spacer"
local TOON_GREEN = { 0.4, 1, 0 }
local TOON_GRAY = { 0.6, 0.6, 0.6 }
-- file, from, to: the part of a square file the icon is, as the button draws the gear. coords:
-- the part where it is not the same both ways (left, right, top, bottom).
local ROW_ICONS = {
    -- The swords of a weapon to train a skill with, as on the button (STATUS_ICONS.train).
    train = { atlas = "UI-HUD-UnitFrame-Player-CombatIcon", texture = "Interface\\CharacterFrame\\UI-StateIcon",
        file = 64, coords = { 32, 64, 0, 31 } },
    send = { atlas = "ui-hud-minimap-mail-up", texture = "Interface\\MailFrame\\Mail-Icon" },
    -- The auction icon, as on the button (STATUS_ICONS.auctionGoods).
    auction = { atlas = "Auctioneer", texture = "Interface\\MoneyFrame\\UI-GoldIcon" },
    -- The sellable icon's bag, as on the button (STATUS_ICONS.sellable): the ring in the
    -- middle half of the store's file.
    sellable = { texture = "Interface\\Store\\category-icon-bag", file = 64, from = 16, to = 48 },
    later = { texture = "Interface\\WorldMap\\Gear_64Grey", file = 64, from = 6, to = 58 },
    has = { atlas = "UI-LFG-ReadyMark", texture = "Interface\\RaidFrame\\ReadyCheck-Ready" },
    unknown = { atlas = "UI-LFG-PendingMark", texture = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
    -- The player's own rule for an item (AddItemRule): the pin the client writes before a map
    -- pin's link in chat (MAP_PIN_HYPERLINK), which is drawn for a line of text.
    rule = { atlas = "Waypoint-MapPin-ChatIcon", texture = "Interface\\Buttons\\UI-CheckBox-Check" },
}

-- One of the row icons as text, with the space after it.
function TooltipMixin:GetRowIcon(kind, size)
    local icon = ROW_ICONS[kind]
    if not icon then
        return format("|T%s:%d:%d|t ", ROW_NO_ICON, size, size)
    end
    -- The player's icon theme has a picture of its own for each.
    local themed = NS.IconThemes and NS.IconThemes:GetInline(kind, size)
    if themed then
        return themed .. " "
    end
    if icon.atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(icon.atlas) then
        return format("|A:%s:%d:%d|a ", icon.atlas, size, size)
    elseif icon.coords then
        return format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t ", icon.texture, size, size, icon.file, icon.file,
            icon.coords[1], icon.coords[2], icon.coords[3], icon.coords[4])
    elseif icon.file then
        return format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t ", icon.texture, size, size, icon.file, icon.file, icon.from,
            icon.to, icon.from, icon.to)
    end
    return format("|T%s:%d:%d|t ", icon.texture, size, size)
end

-- Adds rows to a tooltip. rows: a list of { icon = a kind of ROW_ICONS, left = text,
-- right = text or nil, colour = the left text's }. capped: no more than TOON_ROWS of them.
function TooltipMixin:AddRows(tooltip, rows, capped)
    if #rows == 0 then
        return
    end
    local size = self:GetQuestRowIconSize(tooltip)
    local shown = capped and math.min(#rows, TOON_ROWS) or #rows
    for index = 1, shown do
        local row = rows[index]
        local colour = row.colour or TOON_GRAY
        local right = (row.right ~= nil and row.right ~= "") and row.right or ROW_BLANK
        if colour == TOON_GREEN then
            tooltip:AddDoubleLine(self:GetRowIcon(row.icon, size) .. row.left, right, colour[1], colour[2], colour[3], 1, 1, 1)
        else
            tooltip:AddDoubleLine(self:GetRowIcon(row.icon, size) .. row.left, right, colour[1], colour[2], colour[3],
                colour[1], colour[2], colour[3])
        end
    end
    if #rows > shown then
        tooltip:AddLine(self:GetRowIcon(nil, size) .. format(L["and %d more of your toons"], #rows - shown),
            TOON_GRAY[1], TOON_GRAY[2], TOON_GRAY[3])
    end
end

-- Recipe items that can still be handed over: which of the player's other toons on this realm
-- could learn the recipe, from the saved per-toon profession data. A row a toon (AddRows), on
-- the right its rank in the profession, to hold against the "Requires" line:
--   send, green   has the profession at the rank the item asks for, lacks this recipe and has
--                 no copy of the item: "Cooking 125"
--   later         lacks it and its rank is below what the item asks for (a reason for the mail
--                 icon too): its rank of the rank asked for, "Cooking 100/125"
--   has           lacks it and has a copy already, by the ledger: "has one". Only with
--                 Tooltip.ShowToonsWithCopy.
--   unknown       has the profession but its recipes were never recorded: "Cooking not
--                 recorded". Only on a recipe this toon already knows, where it explains why
--                 there is no sellable icon; anywhere else it would nag on every recipe of
--                 that profession.
-- With AddIngredientUsers and AddTaughtLearners the tooltip text that names the toons the
-- mail icon is for; Tooltip.ShowRecipeLearners turns all three off.
function TooltipMixin:AddRecipeLearners(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowRecipeLearners == false then
        return
    end
    if not item or item:IsItemEmpty() or item:GetCaerdonItemType() ~= CaerdonItemType.Recipe then
        return
    end

    local otherToons = item:GetRecipeOtherToonInfo()
    if not otherToons then
        return
    end

    local profession = tostring(otherToons.professionName)
    local rows = {}
    for _, toon in ipairs(otherToons.missing) do
        if not toon.covered then
            rows[#rows + 1] = { icon = "send", left = toon.name, right = format("%s %d", profession, toon.rank),
                colour = TOON_GREEN }
        end
    end
    if otherToons.requirement then
        for _, toon in ipairs(otherToons.tooLow) do
            if not toon.covered then
                rows[#rows + 1] = { icon = "later", left = toon.name,
                    right = format("%s %d/%d", profession, toon.rank, otherToons.requirement.rank) }
            end
        end
    end
    local withCopy = tooltipConfig and tooltipConfig.ShowToonsWithCopy == true
    for _, list in ipairs({ otherToons.missing, otherToons.tooLow }) do
        for _, toon in ipairs(list) do
            if withCopy and toon.covered == true then
                rows[#rows + 1] = { icon = "has", left = toon.name, right = L["has one"] }
            end
        end
    end
    if #otherToons.unknown > 0 and TooltipSaysAlreadyKnown(tooltip) then
        for _, toon in ipairs(otherToons.unknown) do
            rows[#rows + 1] = { icon = "unknown", left = toon.name, right = format(L["%s not recorded"], profession) }
        end
    end
    self:AddRows(tooltip, rows, true)
end

-- An ingredient this toon has no use for: which of the player's other toons on this realm
-- have a recipe that takes it and counts for them, from their saved recordings
-- (CaerdonIngredients; the Toons page says which recipes count). The names behind the mail
-- icon, a row a toon and profession (AddRows), on the right the profession with the toon's
-- rank as its last session left it:
--   send, green  a recipe still gives the toon skill: "Cooking 100"
--   send, gray   the recipes that count for it give it none (one it knows at its cap, a
--                favorite): "Cooking 300, no skill"
-- Only where the rule gives the mail icon (CaerdonItemMixin:GetIngredientStatus), so nothing
-- while this toon has a use for the item itself. Tooltip.ShowRecipeLearners turns it off with
-- the recipe lines.
function TooltipMixin:AddIngredientUsers(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowRecipeLearners == false then
        return
    end
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    if not iconConfig or not item or item:IsItemEmpty() or not item.GetIngredientStatus then
        return
    end

    local status, info = item:GetIngredientStatus()
    if status ~= "send" or not info then
        return
    end
    -- Nor for a copy the player's item rules keep: it has no mail icon to name toons for. Nor
    -- for one they say to sell or to mail: its icon is the rule's, which has a row of its own.
    local keepInfo = item.GetItemRuleInfo and item:GetItemRuleInfo() or nil
    if keepInfo and (keepInfo.isKept or keepInfo.forced) then
        return
    end

    -- The toons it gives skill first, as the rows were before every toon said which of its
    -- recipes count.
    local rows = {}
    for _, toon in ipairs(info.wantedBy) do
        if toon.givesSkill then
            rows[#rows + 1] = { icon = "send", left = toon.name,
                right = format("%s %s", toon.professionName, tostring(toon.rank)), colour = TOON_GREEN }
        end
    end
    for _, toon in ipairs(info.wantedBy) do
        if not toon.givesSkill then
            rows[#rows + 1] = { icon = "send", left = toon.name,
                right = format(L["%s %s, no skill"], toon.professionName, tostring(toon.rank)) }
        end
    end
    self:AddRows(tooltip, rows, true)
end

-- An ingredient this toon keeps for a recipe of its own: which recipe. Such a pile has the
-- icon of a profession where the player asked for that mark (the status "ingredient"), and
-- otherwise no icon, neither one to sell nor one to mail; either way nothing on screen said
-- which recipe: which recipes a toon keeps materials for is chosen on the Toons page, and at
-- a glance a kept pile with no icon looks like one the addon knows nothing of. A row for
-- each profession of the toon's with a recipe that counts (author decisions: a row a
-- profession, where an item is used in more than one; few words, since a tooltip full of
-- them is not read), from the ingredient info's keptFor
-- (CaerdonItemMixin:GetIngredientKeptFor), the profession with the most such recipes first,
-- which is the one whose icon the slot has:
--   the icon   the profession's own, as the client's professions book has it
--              (CaerdonIngredients:GetProfessionIcon), which says the profession without a
--              word; a blank as wide where the client names none
--   the left   "Kept for Truffle Pie", and "Kept for Truffle Pie and 3 more" where more of
--              the profession's recipes that count take it. The one named is one the toon can
--              make before one still to learn: a favorite, then one that gives skill, then any
--              other, then one that only counts for what it makes. In white, as the row of a
--              weapon kept to train with.
--   the right  the one fact that goes with the recipe named, in gray: "for Truffle Pie" where
--              it counts only because it makes an ingredient of that recipe; "not learned"
--              where it is one the toon has yet to learn, which is then true of every recipe
--              of the profession that counts; otherwise a blank of one pixel (ROW_BLANK), so
--              that the row has two sides all the same (AddRows).
-- Only for a copy in a slot of the toon's that has that mark or no icon: the verdict is the
-- copy's (a pile a quest takes has the quest icon and the quest's rows), and "kept" is said
-- of what the toon holds, so a tooltip of a link (a vendor's, an auction's, chat) has no row.
-- Tooltip.ShowIngredientKeptFor turns it off.
function TooltipMixin:AddIngredientKeptFor(tooltip, copyItem)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowIngredientKeptFor == false then
        return
    end
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    if not iconConfig or not copyItem or copyItem:IsItemEmpty() or not copyItem.GetIngredientKeptFor then
        return
    end
    local keptFor = copyItem:GetIngredientKeptFor()
    if not keptFor then
        return
    end
    local isReady, status = copyItem:GetCaerdonStatus()
    if not isReady or (status ~= nil and status ~= "" and status ~= "ingredient") then
        return
    end

    local size = self:GetQuestRowIconSize(tooltip)
    for _, kept in ipairs(keptFor) do
        local name = tostring(kept.name)
        local left = kept.more > 0 and format(L["Kept for %s and %d more"], name, kept.more) or
            format(L["Kept for %s"], name)
        local right = ROW_BLANK
        if kept.feeds then
            right = format(L["for %s"], tostring(kept.feeds))
        elseif not kept.learned then
            right = L["not learned"]
        end
        local icon = CaerdonIngredients:GetProfessionIcon(kept.professionName)
        -- An icon theme's own picture of the profession, where it has one.
        local themed = NS.IconThemes and NS.IconThemes:GetInline(
            NS.IconThemes:GetProfessionArt(CaerdonIngredients:GetProfessionSkillLine(kept.professionName)), size)
        -- Without the border the client draws into its square icons, as an icon in a line
        -- of text is drawn.
        local mark = (themed and themed .. " ") or
            (icon and format("|T%s:%d:%d:0:0:64:64:4:60:4:60|t ", tostring(icon), size, size)) or
            self:GetRowIcon(nil, size)
        tooltip:AddDoubleLine(mark .. left, right, 1, 1, 1, TOON_GRAY[1], TOON_GRAY[2], TOON_GRAY[3])
    end
end

-- A quest's item this toon has given up with its factions, which has the mail icon: the
-- player's other toons that would still hand it in (CaerdonItemMixin:GetQuestSendInfo), a row
-- a toon (AddRows): send, green, with the faction it is working on on the right; later, for
-- a toon below the level the quest asks for, with the level it had when last played, as a
-- book's rows have it (AddTaughtLearners). Only where the verdict is the mail icon. Tooltip.ShowRecipeLearners turns it off with the other rows
-- that name a toon.
function TooltipMixin:AddQuestSendToons(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowRecipeLearners == false then
        return
    end
    if not item or item:IsItemEmpty() or not item.GetQuestSendInfo then
        return
    end
    local toons = item:GetQuestSendInfo()
    if not toons then
        return
    end
    local isReady, status = item:GetCaerdonStatus()
    if not isReady or status ~= "send" then
        return
    end

    local rows = {}
    for _, toon in ipairs(toons) do
        if toon.later then
            rows[#rows + 1] = { icon = "later", left = toon.name,
                right = toon.level and format(L["level %d"], toon.level) or nil }
        else
            local faction = toon.factionID and C_Reputation.GetFactionDataByID(toon.factionID)
            rows[#rows + 1] = { icon = "send", left = toon.name, right = type(faction) == "table" and faction.name or nil,
                colour = TOON_GREEN }
        end
    end
    self:AddRows(tooltip, rows, true)
end

-- A class's spell book or a rune that can be handed over: which of the player's other toons
-- on this realm could learn it, each by its own saved answer (CaerdonLearners), a row a toon
-- (AddRows), in the order the learner info has them:
--   send, green  can learn it now and has no copy; nothing on the right
--   later        can learn it at a later level: the level it had when last played, "level 11"
--   has          could learn it and has a copy already: where the ledger last saw it, "in its
--                mailbox". Only with Tooltip.ShowToonsWithCopy.
-- A toon of another class, one that has learned it and one that has not answered get no
-- row. No more than TOON_ROWS toons, then how many more (author decision: five).
-- Tooltip.ShowRecipeLearners turns it off with the recipe and the ingredient lines.
function TooltipMixin:AddTaughtLearners(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowRecipeLearners == false then
        return
    end
    -- An item no toon has answered for has nothing to say, and its tooltip is not read for it.
    if not item or item:IsItemEmpty() or not item.GetLearnerInfo or not CaerdonLearners:IsListed(item:GetItemID()) then
        return
    end
    local info = item:GetLearnerInfo()
    if not info then
        return
    end

    local withCopy = tooltipConfig and tooltipConfig.ShowToonsWithCopy == true
    local rows = {}
    for _, entry in ipairs(info.toons) do
        if (entry.answer == "own" or entry.answer == "lowSkill") and entry.covered and not withCopy then
            -- No row: the toon wants for nothing.
        elseif entry.answer == "own" or entry.answer == "lowSkill" then
            if entry.covered then
                local where = ((entry.bags or 0) > 0 and L["in its bags"]) or
                    ((entry.bank or 0) > 0 and L["in its bank"]) or
                    ((entry.mail or 0) > 0 and L["in its mailbox"]) or L["on its way to it"]
                rows[#rows + 1] = { icon = "has", left = entry.toon, right = where }
            elseif entry.answer == "own" then
                rows[#rows + 1] = { icon = "send", left = entry.toon, colour = TOON_GREEN }
            else
                rows[#rows + 1] = { icon = "later", left = entry.toon,
                    right = entry.level and format(L["level %d"], entry.level) or nil }
            end
        end
    end
    self:AddRows(tooltip, rows, true)
end

-- A copy the toon does not hold of something it could learn and already has a copy of: why
-- it has no star (CaerdonItem.lua, GetCaerdonStatus: bindingResult.ownCopies), and where the
-- copy is. And of something its other toons could learn, once it has a copy for each of them:
-- why it has no mail icon (bindingResult.spareCopies). A row each, with the mark of a toon that
-- has a copy (AddRows): "You have one to learn" and on the right where, "in your bank". Not on
-- the copy it holds: a tooltip filled from a copy of the toon's own names it (the data's
-- guid), and then nothing is asked. Tooltip.ShowRecipeLearners turns it off with the rows that
-- name other toons.
function TooltipMixin:AddOwnCopies(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowRecipeLearners == false then
        return
    end
    if not item or item:IsItemEmpty() or not item.GetItemID or not CaerdonLedger:IsTracked(item:GetItemID()) then
        return
    end
    local data = tooltip.GetPrimaryTooltipData and tooltip:GetPrimaryTooltipData()
    if type(data) == "table" and data.guid ~= nil then
        return
    end
    local isReady, _, _, bindingResult = item:GetCaerdonStatus()
    if not (isReady and bindingResult) then
        return
    end
    local function Where(copies)
        return (copies.bags > 0 and L["in your bags"]) or (copies.bank > 0 and L["in your bank"]) or
            (copies.mail > 0 and L["in your mailbox"]) or L["on its way to your mailbox"]
    end
    local rows = {}
    local copies = bindingResult.ownCopies
    if copies then
        rows[#rows + 1] = { icon = "has", left = L["You have one to learn"], right = Where(copies) }
    end
    local spare = bindingResult.spareCopies
    if spare and spare.spare == 1 and not copies then
        rows[#rows + 1] = { icon = "has", left = L["You have one to send"], right = Where(spare) }
    elseif spare then
        rows[#rows + 1] = { icon = "has", left = format(L["You have %d to send"], spare.spare) }
    end
    self:AddRows(tooltip, rows)
end

-- A weapon with the swords (status "train"): why it is marked. The icon does not say which
-- skill, nor how far it is. One row, with the swords as on the button: "Kept to train Polearms", and on the right the skill's rank against
-- its cap, "250/300", as the client's own damage tooltip writes it. The skill's name is the
-- client's. White, as the row that counts what is collected for quests is.
-- Only for the copy that has the mark: the verdict is a copy's in its slot
-- (CaerdonWeaponSkills.lua), so a tooltip of a link, or of another copy, has no row. None
-- where the weapon is kept with no icon: there is no mark to explain. Tooltip.ShowWeaponToTrain
-- turns it off.
function TooltipMixin:AddWeaponToTrain(tooltip, copyItem)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowWeaponToTrain == false then
        return
    end
    if not copyItem or copyItem:IsItemEmpty() or not copyItem.GetWeaponSkillInfo or not CaerdonWeaponSkills:IsAvailable() then
        return
    end
    local info = copyItem:GetWeaponSkillInfo()
    if not (info and info.isKept) then
        return
    end
    local isReady, status = copyItem:GetCaerdonStatus()
    if not isReady or status ~= "train" then
        return
    end
    local size = self:GetQuestRowIconSize(tooltip)
    tooltip:AddDoubleLine(self:GetRowIcon("train", size) .. format(L["Kept to train %s"], tostring(info.skillName)),
        format("%d/%d", info.rank, info.maxRank), 1, 1, 1, 1, 1, 1)
end

-- An upgrade that lost its arrow to a better piece (Icon.BestUpgradeOnly, CaerdonBestUpgrades):
-- one row that says which, as the arrow is gone and the player would look for it. The arrow,
-- yellow as on the button, and "Better in your bags" or "...bank"; on the right the better
-- piece's name in its quality's colour (the best of them, where two keep theirs). Only for the
-- copy in its slot: the ranking is of the bags and the bank. Tooltip.ShowBetterUpgrade turns
-- it off.
local BETTER_ARROW = "|TInterface\\Buttons\\JumpUpArrow:%d:%d:0:0:32:32:0:32:0:32:255:255:0|t "

function TooltipMixin:AddBetterUpgrade(tooltip, copyItem)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowBetterUpgrade == false then
        return
    end
    if not copyItem or copyItem:IsItemEmpty() or not copyItem.GetBestUpgradeInfo then
        return
    end
    local info = copyItem:GetBestUpgradeInfo()
    local better = info and info.outdone and info.better[1]
    if not better then
        return
    end
    local size = self:GetQuestRowIconSize(tooltip)
    local icon = NS.IconThemes and NS.IconThemes:GetInline("upgrade", size)
    icon = icon and (icon .. " ") or format(BETTER_ARROW, size, size)
    local name = C_Item.GetItemNameByID(better.itemID) or (better.link and better.link:match("|h%[(.-)%]|h")) or
        tostring(better.itemID)
    local quality = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(better.itemID)
    local r, g, b = 1, 1, 1
    if quality then
        r, g, b = C_Item.GetItemQualityColor(quality)
    end
    tooltip:AddDoubleLine(icon .. (better.stored and L["Better in your bank"] or L["Better in your bags"]), name,
        1, 1, 1, r, g, b)
end

-- An item the player has a rule for (the Items page, CaerdonItemRules): one row that shows
-- what the rule does with this copy, in the form every other row has (author decision: the
-- icon the button shows, a word, and on the right the one fact; no sentence). The rule's own
-- mark is a pin (ROW_ICONS.rule), which says "by your rule" wherever it stands:
--   a copy the rule     the icon the rule gave it, as on the button, and at the right end the
--   gives an icon       pin: the mail icon with the toon's name, green as a toon to send to;
--                       the sellable icon's bag with "Sell". Before the pin what the rule
--                       keeps back, where it keeps an amount: "All but 2 stacks (40)". A copy
--                       with the auction icon has that icon's own row (AddAuctionValue), which
--                       then ends in the pin, and no row here (hasAuctionRow).
--   a copy the rule     no icon on the button, so the pin is the row's icon: pin, "Keep", and
--   keeps               on the right, in gray, the amount it is part of ("2 stacks (40)").
--   a copy the rule     the row the rule would have given it, all in gray, with why before
--   does not reach      the pin: "bound" for a mail, "no buyer" for a sale. It is judged as
--                       any item, and has its own icon and rows.
--   a pile beyond the   the same row in gray, with ", not this pile" after the amount: it is
--   amount under keep   judged as any item, and has its own icon and rows.
--   a mail for a toon   the mark of a toon nothing is recorded of, with its name, in gray, and
--   that is not known   the pin: the copy is kept.
--   a mail's rule of    no row: it does nothing here
--   another realm
-- A tooltip of a link (a vendor's, an auction's, chat) has no row under keep with an amount,
-- which is said of what the toon carries; under the others such a copy goes.
-- Tooltip.ShowItemRule turns it off, and the pin on the auction icon's row with it.
function TooltipMixin:ShowsItemRule()
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    return not (tooltipConfig and tooltipConfig.ShowItemRule == false)
end

-- The pin as text, for the right end of a row: with no space after it.
function TooltipMixin:GetRuleMark(size)
    return (self:GetRowIcon("rule", size):gsub(" $", ""))
end

function TooltipMixin:AddItemRule(tooltip, copyItem, shownItem, hasAuctionRow)
    if not self:ShowsItemRule() then
        return
    end
    local item = copyItem or shownItem
    if not item or item:IsItemEmpty() or not item.GetItemRuleInfo then
        return
    end
    local info = item:GetItemRuleInfo()
    if not info or info.standing == "elsewhere" then
        return
    end
    -- What is kept of an amount is said of what the toon carries: a link's tooltip has no
    -- row under "keep", which changes nothing for it. Under the others it is one that goes.
    if info.amount and info.standing == "keep" and not copyItem then
        return
    end
    local size = self:GetQuestRowIconSize(tooltip)
    local gray = TOON_GRAY
    local stackSize = info.amount and select(8, C_Item.GetItemInfo(item:GetItemID())) or nil

    -- A copy that stays: the pin, "Keep", and the one fact in gray.
    local function Kept(fact, dim)
        tooltip:AddDoubleLine(self:GetRowIcon("rule", size) .. L["Keep"], fact or ROW_BLANK,
            dim and gray[1] or 1, dim and gray[2] or 1, dim and gray[3] or 1, gray[1], gray[2], gray[3])
    end
    -- A copy the rule gave an icon: that icon, a word, and at the right end the pin, after
    -- what the rule keeps back.
    local function Goes(icon, word, colour)
        local right = self:GetRuleMark(size)
        if info.amount then
            right = CaerdonItemRules:GetAmountText(info.amount, stackSize, info.rule) .. " " .. right
        end
        tooltip:AddDoubleLine(self:GetRowIcon(icon, size) .. word, right, colour[1], colour[2], colour[3],
            gray[1], gray[2], gray[3])
    end

    if info.standing == "noToon" then
        Goes("unknown", tostring(info.toon), gray)
    elseif info.blocked then
        local why = (info.blocked == "bound" and L["bound"] or L["no buyer"]) .. " " .. self:GetRuleMark(size)
        local left = info.rule == "mail" and (self:GetRowIcon("send", size) .. tostring(info.toon)) or
            (self:GetRowIcon("sellable", size) .. L["Sell"])
        tooltip:AddDoubleLine(left, why, gray[1], gray[2], gray[3], gray[1], gray[2], gray[3])
    elseif info.forced == "mail" then
        Goes("send", tostring(info.toon), TOON_GREEN)
    elseif info.forced == "sell" then
        if hasAuctionRow then
            return
        end
        local _, status = item:GetCaerdonStatus()
        Goes((status == "auction" or status == "auctionGoods") and "auction" or "sellable", L["Sell"], { 1, 1, 1 })
    elseif info.isKept then
        -- Kept whole, or one of the piles that make up the amount that stays.
        Kept(info.amount and CaerdonItemRules:GetAmountText(info.amount, stackSize, "keep") or nil)
    else
        -- A pile beyond the amount that is kept.
        Kept(format(L["%s, not this pile"], CaerdonItemRules:GetAmountText(info.amount, stackSize, "keep")), true)
    end
end

-- A copy that has the sell icon, or the auction icon in its place, by one of the addon's
-- rules: which rule, in its words, as the sell list at a vendor says it (the verdict's
-- spareRule; CaerdonItem:GetSpareRuleText). One row, in the form of the others: the icon as on
-- the button, "Sell", and on the right why: "Not an upgrade". With the
-- auction icon it stands above that icon's own row, which says the price.
-- Not for a copy the player's own rule makes one to sell, whose row is the rule's (the pin:
-- AddItemRule), nor for a trade good that has the auction icon for its price alone, which no
-- rule makes spare and whose row is the auction one. Of the copy alone, as the auction row:
-- the icon is one of the bags and the bank. Tooltip.ShowSellReason turns it off.
function TooltipMixin:AddSellReason(tooltip, copyItem)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowSellReason == false then
        return
    end
    if not copyItem or copyItem:IsItemEmpty() then
        return
    end
    local isReady, status, _, result = copyItem:GetCaerdonStatus()
    if not isReady or not (status == "sellable" or status == "auction") or type(result) ~= "table" then
        return
    end
    local rule = result.spareRule
    if not rule or rule == "itemRuleSell" then
        return
    end
    local text, ruleStatus = CaerdonItem:GetSpareRuleText(rule)
    if not text or ruleStatus ~= "sellable" then
        return
    end
    local size = self:GetQuestRowIconSize(tooltip)
    local gray = TOON_GRAY
    tooltip:AddDoubleLine(self:GetRowIcon(status == "auction" and "auction" or "sellable", size) .. L["Sell"], text,
        1, 1, 1, gray[1], gray[2], gray[3])
    return true
end

-- An item with the auction icon: what the icon goes by. The icon says the auction house pays
-- enough more than a vendor, and not at what price, for how many, or how much more; all of
-- that was in the export alone. One row, with the auction icon as on the button:
--   the left   "Auction at 2g 50s" for one; "Auction 6 at 4s 50c each" for a stackable item
--              there is more than one of, with the number the verdict is for (everything
--              owned, or the spare piles: CaerdonItemMixin:GetAuctionQuantity). The price is
--              the one judged by: the lower of the last seen and the source's usual one.
--   the right  "+18s 20c over vendor": the verdict's profit, which is what is left of that
--              price after the auction house's cut and the deposit allowance, less what a
--              vendor pays. "+18s 20c profit" for an item a vendor pays nothing for.
-- Money as the client writes it, with its coins; from a gold up without the copper.
-- Only for the copy that has the icon (the status "auction" or "auctionGoods", or a quest's
-- icon with the auction icon as its small mark), which is one in the bags or the bank: the
-- icon is drawn nowhere else, and a tooltip of a link has no row. Tooltip.ShowAuctionValue
-- turns it off.
local function MoneyText(copper)
    if copper >= 10000 then
        copper = math.floor(copper / 100 + 0.5) * 100
    end
    return GetMoneyString(copper)
end

function TooltipMixin:AddAuctionValue(tooltip, copyItem)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowAuctionValue == false then
        return
    end
    if not copyItem or copyItem:IsItemEmpty() or not copyItem.GetAuctionValueInfo then
        return
    end
    local isReady, status, _, _, _, mark = copyItem:GetCaerdonStatus()
    if not isReady or not (status == "auction" or status == "auctionGoods" or (status == "quest" and mark == "auction")) then
        return
    end
    local info = copyItem:GetAuctionValueInfo()
    if not (info and info.shouldAuction and type(info.price) == "number" and type(info.profit) == "number") then
        return
    end
    local left
    if info.quantity > 1 then
        left = format(L["Auction %d at %s each"], info.quantity, MoneyText(info.price))
    else
        left = format(L["Auction at %s"], MoneyText(info.price))
    end
    local gain = "+" .. MoneyText(info.profit)
    local right = info.vendorValue > 0 and format(L["%s over vendor"], gain) or format(L["%s profit"], gain)
    local size = self:GetQuestRowIconSize(tooltip)
    -- A copy that has the icon by the player's own rule: this is the rule's row too, with
    -- its pin at the right end (AddItemRule).
    local rule = self:ShowsItemRule() and copyItem.GetItemRuleInfo and copyItem:GetItemRuleInfo() or nil
    if rule and rule.forced == "sell" then
        right = right .. " " .. self:GetRuleMark(size)
    end
    tooltip:AddDoubleLine(self:GetRowIcon("auction", size) .. left, right, 1, 1, 1, 0.1, 1, 0.1)
    return true
end

-- The auction and the vendor price of any item, icon or none (Tooltip.ShowPrices, off unless
-- the player switches it on: Auctionator and Daylight UI have lines of their own for this, and
-- these are for a player who would have the addon's in their place):
--   "Auction"  with the auction icon: what the pile shown goes for, by the price a verdict
--              judges by (CaerdonAuctionValue:GetUnitPrice). Not for a copy that is bound, nor
--              an item that binds when picked up or is a quest's; and not on a copy that has
--              the icon's own row (AddAuctionValue), which says that price.
--   "Vendor"   with the sellable icon's bag: what a vendor pays for the pile shown.
-- Both are of the whole pile, and of one of it, "12s each", while Shift is held (author
-- decision: the total is what is looked for, as the client's own line has it). A row only
-- where there is a price. Left out altogether while another addon's own price lines are on
-- (GetOtherPriceLines), and on a comparison tooltip.
--
-- The client has a line of its own for what a vendor pays (a tooltip data line of the type
-- SellPrice, for which its rule adds the coins; Daylight UI's tooltip draws it as "Vendor"),
-- so with these rows there were two. It is kept off before the client adds it
-- (OnSellPriceLine, a line pre-call), and what it would have said is the "Vendor" row's
-- total: the client's word for the pile shown, which for a tooltip of no slot of the toon's
-- (mail, loot, a quest's reward) is also how the pile's size is known. Where the row is then
-- not added after all, the client's coins are (OnPricesDue): nothing is lost for a line kept
-- off. A line that has a range of prices is left to the client, with no "Vendor" row.
--
-- The rows are the last thing on the tooltip as far as that can be had (author decision: they
-- are looked for at the bottom): they are added by a call of their own that is registered a
-- frame after login (RegisterPricesLate), so after the calls other addons registered as they
-- loaded and logged in, where the rest of the addon's rows are added as the addon loads.
-- What another addon adds later than that (when the tooltip is shown, a frame on) is below.
--
-- priceBuilds: per tooltip, what one filling of it has for the rows: the build it is of (the
-- client's data for it, so that what is left of a filling that never ended is not taken for
-- the next), the item, whether the icon's row is on, the price of a client's line kept off.
local priceBuilds = setmetatable({}, { __mode = "k" })
-- The tooltips whose rows are of a pile, by the item: asked to fill again when Shift changes.
local pricedPiles = setmetatable({}, { __mode = "k" })
-- The same for a Waylaid Crate's rows where the toon holds more than one (AddCrateRows).
local cratePiles = setmetatable({}, { __mode = "k" })
local pricesRegisteredLate = false

local function WantsPrices()
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    return tooltipConfig ~= nil and tooltipConfig.ShowPrices == true and CaerdonAuctionValue ~= nil and
        #CaerdonAuctionValue:GetOtherPriceLines() == 0
end

local function BuildOf(tooltip)
    local info = tooltip and tooltip.GetProcessingTooltipInfo and tooltip:GetProcessingTooltipInfo() or nil
    return type(info) == "table" and info.tooltipData or nil
end

local function PriceBuild(tooltip)
    local data = BuildOf(tooltip)
    local build = priceBuilds[tooltip]
    if not build or build.data ~= data then
        build = { data = data }
        priceBuilds[tooltip] = build
    end
    return build
end

-- Asked by the client before it adds its sell price line to a tooltip. True keeps the line
-- off; the tooltip's data still holds it. Only where the rows will be there in its place.
function TooltipMixin:OnSellPriceLine(tooltip, lineData)
    if type(lineData) ~= "table" or type(tooltip) ~= "table" or tooltip.isShopping or comparisonTooltips[tooltip] then
        return nil
    end
    local price, maxPrice = lineData.price, lineData.maxPrice
    if price == nil or issecretvalue(price) or type(price) ~= "number" or price <= 0 then
        return nil
    end
    local data = BuildOf(tooltip)
    if type(data) ~= "table" or issecretvalue(data.type) or data.type ~= Enum.TooltipDataType.Item then
        return nil
    end
    if not WantsPrices() then
        return nil
    end
    local build = PriceBuild(tooltip)
    if maxPrice ~= nil and (issecretvalue(maxPrice) or (type(maxPrice) == "number" and maxPrice > price)) then
        build.clientSells = true
        return nil
    end
    build.sell = price
    return true
end

function TooltipMixin:AddPrices(tooltip, build)
    local item = build.item
    if not WantsPrices() or tooltip.isShopping or comparisonTooltips[tooltip] then
        return false
    end
    if not item or item:IsItemEmpty() then
        return false
    end
    local itemID = item:GetItemID()
    if not itemID then
        return false
    end
    local _, _, _, _, _, _, _, _, _, _, vendorPrice, _, _, bindType = C_Item.GetItemInfo(itemID)
    local bindTypes = Enum.ItemBind or {}
    local bound = bindType ~= nil and (bindType == bindTypes.OnAcquire or bindType == bindTypes.Quest)
    local count = 1
    local location = item.GetItemLocation and item:GetItemLocation() or nil
    if location and location.IsBagAndSlot and location:IsBagAndSlot() and C_Item.DoesItemExist(location) then
        count = C_Item.GetStackCount(location) or 1
        bound = bound or C_Item.IsBound(location) == true
    end
    local vendorEach = type(vendorPrice) == "number" and vendorPrice > 0 and vendorPrice or nil
    local vendorTotal
    if build.sell then
        -- The client's own word for the pile shown.
        vendorTotal = build.sell
        if count == 1 and vendorEach and vendorTotal > vendorEach and vendorTotal % vendorEach == 0 then
            count = vendorTotal / vendorEach
        end
        vendorEach = count > 1 and math.floor(vendorTotal / count + 0.5) or vendorTotal
    elseif vendorEach and not build.clientSells then
        vendorTotal = vendorEach * count
    end
    local auctionEach = not bound and not build.iconRow and CaerdonAuctionValue:GetUnitPrice(itemID) or nil
    if not (type(auctionEach) == "number" and auctionEach > 0) then
        auctionEach = nil
    end
    if not auctionEach and not vendorTotal then
        return false
    end
    local one = count > 1 and IsShiftKeyDown ~= nil and IsShiftKeyDown() == true
    local size = self:GetQuestRowIconSize(tooltip)
    local function Row(icon, label, each, total)
        local text = one and format(L["%s each"], MoneyText(each)) or MoneyText(total)
        tooltip:AddDoubleLine(self:GetRowIcon(icon, size) .. label, text, 1, 0.82, 0, 1, 1, 1)
    end
    if auctionEach then
        Row("auction", L["Auction"], auctionEach, auctionEach * count)
    end
    if vendorTotal then
        Row("sellable", L["Vendor"], vendorEach, vendorTotal)
    end
    pricedPiles[tooltip] = count > 1 and itemID or nil
    return vendorTotal ~= nil
end

-- After everything else was added to an item's tooltip (RegisterPricesLate; by OnTooltipSetItem
-- itself until that is registered): the rows, or the client's coins for a line kept off that
-- has no row after all.
function TooltipMixin:OnPricesDue(tooltip)
    local build = priceBuilds[tooltip]
    priceBuilds[tooltip] = nil
    pricedPiles[tooltip] = nil
    if not build or build.data ~= BuildOf(tooltip) then
        return
    end
    local vendorRow = false
    if build.item then
        xpcall(function() vendorRow = Tooltip:AddPrices(tooltip, build) == true end, geterrorhandler())
    end
    if build.sell and not vendorRow and GameTooltip_OnTooltipAddMoney then
        GameTooltip_OnTooltipAddMoney(tooltip, build.sell)
    end
end

function TooltipMixin:GetPriceBuild(tooltip)
    return PriceBuild(tooltip)
end

function TooltipMixin:PricesComeLate()
    return pricesRegisteredLate
end

local function RegisterPricesLate()
    if pricesRegisteredLate then
        return
    end
    pricesRegisteredLate = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip) Tooltip:OnPricesDue(tooltip) end)
end

-- Shift pressed or let go: a tooltip whose rows are of a pile is filled again, so that they
-- change with the key and not at the tooltip's next filling.
local function OnShiftChanged()
    local shown, seen = {}, {}
    for _, piles in ipairs({ pricedPiles, cratePiles }) do
        for tooltip, itemID in pairs(piles) do
            local data = tooltip.IsShown and tooltip:IsShown() and tooltip.GetPrimaryTooltipData and tooltip:GetPrimaryTooltipData() or nil
            if not seen[tooltip] and type(data) == "table" and not issecretvalue(data.type) and
                data.type == Enum.TooltipDataType.Item and not issecretvalue(data.id) and data.id == itemID and tooltip.RefreshData then
                seen[tooltip] = true
                shown[#shown + 1] = tooltip
            end
        end
        wipe(piles)
    end
    for _, tooltip in ipairs(shown) do
        xpcall(tooltip.RefreshData, geterrorhandler(), tooltip)
    end
end

function TooltipMixin:WatchForPrices()
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("MODIFIER_STATE_CHANGED")
    watcher:SetScript("OnEvent", function(_, event, key)
        if event == "PLAYER_LOGIN" then
            C_Timer.After(0, RegisterPricesLate)
        elseif key == "LSHIFT" or key == "RSHIFT" then
            OnShiftChanged()
        end
    end)
    if IsLoggedIn and IsLoggedIn() then
        C_Timer.After(0, RegisterPricesLate)
    else
        watcher:RegisterEvent("PLAYER_LOGIN")
    end
end

-- An item a quest takes, or one that starts a quest: which quest, and how many. The quest icon
-- does not say, and the client's tooltip names no quest for an item that is not a quest's by
-- its class: a trade good with the icon for a gray quest of another race's first zone, counted
-- because the player's options count gray quests, looked like an icon for nothing.
--
-- From the item's quest info (CaerdonItemMixin:GetQuestItemInfo), a row a quest, in its order
-- (the log first): the quests that give it quest value, and the quest it would start (the
-- quest info's starts). Few words, since a tooltip full of them is not read (author decision):
--   the icon   the addon's quest icon for a quest not taken, as on the button; the client's
--              mark of a quest in progress for one in the log
--   the name   as the quest log of WoW Forever writes it, "[53] Chasing A-Me 01", in the
--              colour the client gives a quest of that level (gray for a trivial one). A quest
--              with no level known has no bracket and the quest log's yellow.
--   the right  how many the quest takes, "x2", where a source says so; "x20+" where the
--              item is what the quest's own items are made of and that many go into them at
--              the least (the entry's countAtLeast); where neither, a
--              blank of one pixel (QUEST_NO_COUNT), so that the row has two sides all the same
--   the last   "Collected for quests 1/3", with the addon's quest icon: what the toon holds
--              in its bags and banks against what the quests take all told (the quest info's
--              needed), green once that is made up. In white and of some length: a short gray
--              "You have" was lost under the names above it. With one quest the row itself
--              has it in place of "x2", and there is no last row. Where a quest does not
--              say how many, or can be done again, the row is "7/25+": what the quests that
--              do say take between them (the quest info's neededAtLeast), never green, and
--              only where there is more than the one quest's row to add up.
-- The quests' rows and the last row have a switch each (author decision: the last row is a
-- line more; AllTheThings names the quests too, and its rows may be the ones wanted beside
-- this count; and the count alone says how many to keep). So the last row stands by itself
-- with the quests' rows off, which is why it has the icon and names quests in its words; a
-- lone quest's row has "x2" again with the last row off.
-- The addon's quest icon fills its file to the edge, and drawn from edge to edge it came out
-- cut off on the left, above and below, at the text's height and smaller alike. So it is
-- drawn as the button draws it (STATUS_ICONS' FULL_COORDS in CaerdonWardrobe.lua): from
-- beyond the file's edges, here by QUEST_ICON_MARGIN of its 32 pixels on each side. The
-- icons' size is that of the tooltip's own text (GetQuestRowIconSize).
-- Every quest's row has two sides, with or without a count. Daylight UI draws the lines of a
-- tooltip itself (its Rich look hides the game's own): a line with two sides as a row, a line
-- with one as a sentence that wraps, with room between its lines. In such a sentence the mark
-- of a quest in the log sat above its text, where the same mark in a row was in line (WoW
-- Forever: a necklace that starts its quest, whose row has no count, against a quest's item
-- with "1/1"). The game's own tooltip draws both alike.
-- Nothing for a pile the quests leave over, which has no quest icon (as GetCaerdonStatus:
-- never so for a quest's item by its class); nothing while the client's word on a quest is
-- waited for, and nothing with the quest icon switched off. No more than QUEST_LINES quests,
-- then how many more. Tooltip.ShowQuestNames turns the quests' rows off, Tooltip.ShowQuestTotal
-- the last row.
--
-- A quest's item by its class has the quest icon without any of that: no quest takes it that is
-- still to come, and the icon is its class's, kept by a quest that is not behind the toon (one
-- that can be done again, an event's, one that asks for a standing with a faction). An icon
-- with no quest named looked like an icon for nothing there too (WoW Forever: the plumes of a
-- fair's turn-in). So those quests are named the same way, with the addon's quest icon and no
-- count, and under each what it has to do with reputation, which is what such a quest is
-- nearly always for (author decision): a row a faction, no more than REPUTATION_LINES,
--   the left   the faction's name, under the quest's name
--   the right  where the toon stands, as the reputation window writes it, "Neutral 1700/3000";
--              then the standing the quest is offered up to, ", until 2500" (a number of the
--              toon's own standing, or a standing's name), or the one it is offered from and
--              that the toon has not reached, ", from Friendly"
-- The factions are the ones the quest is offered up to or from a standing with, or is a way to
-- gain reputation with up to one, by QuestieDB and by AllTheThings, then the ones it gives
-- reputation with (CaerdonQuestItems:GetQuestReputation). Under the switch of the quests' rows:
-- the rows are a quest's.
--
-- A row cannot be a link: the client's item tooltip takes no clicks and leaves with the mouse.
local QUEST_LINES = 3
local REPUTATION_LINES = 2
-- The points each standing begins at, Hated to Exalted, for naming a mark that lies beyond the
-- standing the toon has (the client gives the bounds of that one alone). They are the marks of
-- the quest data itself: QuestieDB's quests "Friend of the Dawn", "Honored Amongst the Dawn"
-- and "Revered Amongst the Dawn" are offered from 3000, 9000 and 21000.
local STANDING_FLOORS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }
local QUEST_ICON = "Interface\\MINIMAP\\MapQuestHub_Icon32"
local QUEST_IN_LOG_ICON = "Interface\\GossipFrame\\ActiveQuestIcon"
-- As wide as an icon, for a row that is no quest's.
local QUEST_NO_ICON = ROW_NO_ICON
-- The quest icon as text for a row, with the space after it: the game's, cut as below, or the
-- one of the player's icon theme.
local function QuestIconText(size)
    local themed = NS.IconThemes and NS.IconThemes:GetInline("quest", size)
    if themed then
        return themed .. " "
    end
    return nil
end
-- The right side of a quest's row that has no count: nothing to see, and not nothing.
local QUEST_NO_COUNT = ROW_BLANK
-- An icon's height as a share of the text's, and the least it is.
local QUEST_ICON_SHARE = 1
local QUEST_ICON_LEAST = 8
-- The quest icon's file is 32 pixels a side; how far beyond each edge it is drawn from.
local QUEST_ICON_FILE = 32
local QUEST_ICON_MARGIN = 2

-- How large the quest rows' icons are in a tooltip, and the height of its text that follows
-- from: of its second line, where it has its lines by the client's names (the first is the
-- larger header), or else of the game tooltip's second line. Third value: where the height
-- is from.
function TooltipMixin:GetQuestRowIconSize(tooltip)
    local height, from
    local function Of(tooltipName)
        local line = type(tooltipName) == "string" and _G[tooltipName .. "TextLeft2"] or nil
        local size = type(line) == "table" and line.GetFont and select(2, line:GetFont()) or nil
        return type(size) == "number" and size > 0 and size or nil
    end
    height, from = Of(tooltip and tooltip.GetName and tooltip:GetName()), "its second line"
    if not height then
        height, from = Of("GameTooltip"), "the game tooltip's second line"
    end
    if type(height) ~= "number" or height <= 0 then
        height, from = 12, "nothing that says it"
    end
    return math.max(QUEST_ICON_LEAST, math.floor(height * QUEST_ICON_SHARE + 0.5)), height, from
end

-- For the export: the quest rows last added to each tooltip, by the number of the line each
-- became, so that the export can measure those lines as they lie (GetQuestRowsReport).
local questRowsAdded = {}

-- One of a tooltip's texts as it lies now: its font, how high its text and its region are,
-- and how far below the tooltip's top it begins. No text is read.
local function MeasureText(tooltip, text)
    if type(text) ~= "table" or not text.GetFont then
        return "not found"
    end
    local function Number(value)
        return type(value) == "number" and format("%.1f", value) or "?"
    end
    local top = tooltip.GetTop and tooltip:GetTop()
    local own = text.GetTop and text:GetTop()
    return format("font %s, text %s high, region %s high, line height %s, spacing %s, justified %s, begins %s below the tooltip's top, %s",
        Number(select(2, text:GetFont())), Number(text.GetStringHeight and text:GetStringHeight()),
        Number(text.GetHeight and text:GetHeight()), Number(text.GetLineHeight and text:GetLineHeight()),
        Number(text.GetSpacing and text:GetSpacing()), tostring(text.GetJustifyV and text:GetJustifyV()),
        Number(type(top) == "number" and type(own) == "number" and top - own or nil),
        (text.IsShown and text:IsShown()) and "shown" or "hidden")
end

-- For the export: which of its two looks Daylight UI's tooltips have, by its public API
-- (API.TooltipStyle), or nil where it is not loaded or has no such call. With the Rich look
-- the game's own lines are hidden, and measuring them says nothing of what is on screen.
function TooltipMixin:GetTooltipHostLook()
    local host = _G["DaylightUI"]
    local API = type(host) == "table" and host.API or nil
    if type(API) ~= "table" or type(API.TooltipStyle) ~= "function" then
        return nil
    end
    local ok, style = pcall(API.TooltipStyle)
    if not ok then
        return "not said (its call raised an error)"
    elseif style == "rich" then
        return "rich (it draws the lines itself and hides the game's, so the game's lines measure nothing on screen)"
    elseif style == "simple" then
        return "simple (the game's tooltip in its look)"
    end
    return "off (its tooltips are switched off, or another addon draws them)"
end

-- The quest rows last added to each tooltip, measured now: lines for the export.
function TooltipMixin:GetQuestRowsReport()
    local seen = {}
    for tooltip, noted in pairs(questRowsAdded) do
        seen[#seen + 1] = { name = tostring(tooltip.GetName and tooltip:GetName() or tooltip), tooltip = tooltip,
            noted = noted }
    end
    table.sort(seen, function(left, right)
        if left.name ~= right.name then
            return left.name < right.name
        end
        return left.noted.at > right.noted.at
    end)
    local lines = {}
    for _, entry in ipairs(seen) do
        local name, tooltip, noted = entry.name, entry.tooltip, entry.noted
        lines[#lines + 1] = format("%s: item %s, %.1f s ago, icons of %d for text of %s (%s); %s, %s lines now",
            name, tostring(noted.itemID), GetTime() - noted.at, noted.size, tostring(noted.textHeight),
            tostring(noted.from), (tooltip.IsShown and tooltip:IsShown()) and "shown now" or "not shown now",
            tostring(tooltip.NumLines and tooltip:NumLines()))
        for _, row in ipairs(noted.rows) do
            if not row.line then
                lines[#lines + 1] = format("  %s, %s: the tooltip does not say which line it became", row.kind, row.sides)
            else
                lines[#lines + 1] = format("  line %d, %s, %s", row.line, row.kind, row.sides)
                lines[#lines + 1] = "    left: " .. MeasureText(tooltip, _G[name .. "TextLeft" .. row.line])
                if row.sides ~= "one side" then
                    lines[#lines + 1] = "    right: " .. MeasureText(tooltip, _G[name .. "TextRight" .. row.line])
                end
                if row.line > 1 then
                    lines[#lines + 1] = "    the line before, left: " ..
                        MeasureText(tooltip, _G[name .. "TextLeft" .. (row.line - 1)])
                end
            end
        end
    end
    return lines
end

-- A standing's name, as the client writes it for the toon.
local function StandingLabel(index)
    local label = GetText("FACTION_STANDING_LABEL" .. index, UnitSex("player"))
    return type(label) == "string" and label ~= "" and label or tostring(index)
end

-- A mark in points, in words: a number of the toon's own standing where it lies inside that
-- ("2500" of Neutral's 3000), or else the standing it lies in, alone where it is that
-- standing's first point or the last one before it ("Friendly" for 3000 and for 2999), with
-- its number otherwise ("Friendly 2500").
local function MarkWords(mark, standing)
    local floor, ceiling = standing.floor, standing.ceiling
    if type(floor) == "number" and type(ceiling) == "number" and mark > floor and mark < ceiling - 1 then
        return tostring(mark - floor)
    end
    local index = 1
    for position, begins in ipairs(STANDING_FLOORS) do
        if mark + 1 >= begins then
            index = position
        end
    end
    local within = mark - STANDING_FLOORS[index]
    if within <= 0 then
        return StandingLabel(index)
    end
    return StandingLabel(index) .. " " .. within
end

-- Where the toon stands with a faction a quest is about (GetQuestReputation's entry), as the
-- right side of its row. A friendship has its rank's name and number, "Good Friend 4/6", and a
-- faction with renown its level, "Renown 12"; a mark of either is the rank or level alone.
local function StandingWords(standing)
    local words, Mark
    if standing.kind == "renown" then
        words = format(RENOWN_LEVEL_LABEL or L["Renown %d"], standing.value)
        Mark = tostring
    elseif standing.kind == "rank" then
        local rank = standing.top and format("%d/%d", standing.value, standing.top) or tostring(standing.value)
        words = type(standing.rankName) == "string" and standing.rankName ~= "" and
            (standing.rankName .. " " .. rank) or rank
        Mark = tostring
    else
        words = type(standing.reaction) == "number" and StandingLabel(standing.reaction) or nil
        local floor, ceiling = standing.floor, standing.ceiling
        if type(floor) == "number" and type(ceiling) == "number" and ceiling > floor then
            local bar = format("%d/%d", standing.points - floor, ceiling - floor)
            words = words and (words .. " " .. bar) or bar
        end
        words = words or tostring(standing.points)
        Mark = function(mark)
            return MarkWords(mark, standing)
        end
    end
    -- A mark the quest is offered below and one it is a way to gain reputation up to read the
    -- same: either way the quest is for this faction until then.
    local untilMark = standing.below or standing.upTo
    if standing.from and standing.value < standing.from then
        return format(L["%s, from %s"], words, Mark(standing.from))
    elseif untilMark and standing.value < untilMark then
        return format(L["%s, until %s"], words, Mark(untilMark))
    end
    return words
end

function TooltipMixin:AddQuestNames(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    local showNames = not (tooltipConfig and tooltipConfig.ShowQuestNames == false)
    local showTotal = not (tooltipConfig and tooltipConfig.ShowQuestTotal == false)
    if not (showNames or showTotal) then
        return
    end
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    if not iconConfig or not iconConfig.ShowQuestItems or not item or item:IsItemEmpty() or not item.GetQuestItemInfo then
        return
    end
    local info = item:GetQuestItemInfo()
    -- A quest's item by its class that no quest is known for, with the quest icon all the
    -- same (GetCaerdonStatus): a row that says so, where there is quest data to have asked.
    -- An icon for a quest with no quest named looked like a fault, and it leaves to the
    -- player what to make of an item the game may have a hidden use for.
    if not info then
        if showNames and item:GetItemTypeID() == Enum.ItemClass.Questitem and CaerdonQuestItems.HasQuestData and
            CaerdonQuestItems:HasQuestData() then
            local isReady, status = item:GetCaerdonStatus()
            if isReady and status == "quest" then
                local size = self:GetQuestRowIconSize(tooltip)
                tooltip:AddDoubleLine((QuestIconText(size) or format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t ", QUEST_ICON, size, size, QUEST_ICON_FILE,
                    QUEST_ICON_FILE, -QUEST_ICON_MARGIN, QUEST_ICON_FILE + QUEST_ICON_MARGIN, -QUEST_ICON_MARGIN,
                    QUEST_ICON_FILE + QUEST_ICON_MARGIN)) .. L["Quest unknown"], QUEST_NO_COUNT,
                    0.6, 0.6, 0.6, 1, 1, 1)
            end
        end
        return
    end
    if info.waitingFor then
        return
    end
    local starter = info.starts and info.starts.questID or nil
    -- The quest icon by the item's class alone, as GetCaerdonStatus gives it: kept by the
    -- quests that are not behind the toon, unless the player's options keep all of those out.
    local byClass = not (info.hasQuestValue or starter) and item:GetItemTypeID() == Enum.ItemClass.Questitem and
        (not info.isOver or info.repeatableLeft == true) and not info.keptOutByOptions
    if not (info.hasQuestValue or starter or byClass) then
        return
    end
    local leftOver = info.hasQuestValue and item:GetItemTypeID() ~= Enum.ItemClass.Questitem and
        item:GetQuestPileInfo(info)

    local rows = {}
    for _, entry in ipairs(info.quests) do
        if not entry.pending and (entry.questID == starter or (entry.counts and not leftOver) or
            (byClass and not entry.over and not entry.optedOut)) then
            rows[#rows + 1] = entry
        end
    end
    if #rows == 0 then
        return
    end

    -- What the toon holds against what the quests take, where every one of them says how many;
    -- and where one does not, against what the others take at the least.
    local needed = showTotal and not leftOver and info.needed or nil
    local atLeast = showTotal and not leftOver and not needed and info.neededAtLeast or nil
    if atLeast and showNames and #rows < 2 then
        atLeast = nil
    end
    local have = (needed or atLeast) and CaerdonQuestItems:GetHeldCount(item:GetItemID()) or nil
    local function Held()
        if not needed then
            return format("%d/%d+", have, atLeast), 1, 1, 1
        elseif have >= needed then
            return format("%d/%d", have, needed), 0.1, 1, 0.1
        end
        return format("%d/%d", have, needed), 1, 1, 1
    end
    local single = showNames and #rows == 1 and needed ~= nil and rows[1].count == needed

    local size, textHeight, heightFrom = self:GetQuestRowIconSize(tooltip)
    local noted = { itemID = item:GetItemID(), at = GetTime(), size = size, textHeight = textHeight, from = heightFrom,
        rows = {} }
    questRowsAdded[tooltip] = noted
    local function Note(kind, sides)
        noted.rows[#noted.rows + 1] = { line = tooltip.NumLines and tooltip:NumLines() or nil, kind = kind, sides = sides }
    end
    local function Icon(texture)
        if texture == QUEST_ICON then
            return QuestIconText(size) or format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t ", texture, size, size, QUEST_ICON_FILE, QUEST_ICON_FILE,
                -QUEST_ICON_MARGIN, QUEST_ICON_FILE + QUEST_ICON_MARGIN, -QUEST_ICON_MARGIN,
                QUEST_ICON_FILE + QUEST_ICON_MARGIN)
        end
        return format("|T%s:%d:%d|t ", texture, size, size)
    end

    for index = 1, showNames and math.min(#rows, QUEST_LINES) or 0 do
        local entry = rows[index]
        local name = entry.name
        if type(name) ~= "string" or name == "" then
            name = format(L["quest %d"], entry.questID)
        end
        local level = entry.questLevel
        if entry.isActive then
            level = CaerdonQuestItems:GetLogQuestLevel(entry.questID)
        end
        local r, g, b = 1, 0.82, 0
        if type(level) == "number" and level > 0 then
            name = format("[%d] %s", level, name)
            local colour = GetQuestDifficultyColor(level)
            if type(colour) == "table" then
                r, g, b = colour.r, colour.g, colour.b
            end
        end
        local left = Icon(entry.isActive and QUEST_IN_LOG_ICON or QUEST_ICON) .. name
        local kind = entry.isActive and "a quest in the log" or byClass and "a quest that keeps the class's icon" or
            "a quest not taken"
        if single then
            local text, hr, hg, hb = Held()
            tooltip:AddDoubleLine(left, text, r, g, b, hr, hg, hb)
            Note(kind, "two sides")
        elseif entry.counts and type(entry.count) == "number" then
            tooltip:AddDoubleLine(left, format(L["x%d"], entry.count), r, g, b, 1, 1, 1)
            Note(kind, "two sides")
        elseif entry.counts and type(entry.countAtLeast) == "number" then
            tooltip:AddDoubleLine(left, format(L["x%d+"], entry.countAtLeast), r, g, b, 1, 1, 1)
            Note(kind, "two sides")
        else
            tooltip:AddDoubleLine(left, QUEST_NO_COUNT, r, g, b, 1, 1, 1)
            Note(kind, "two sides, the right one blank")
        end
        if byClass then
            local reputation = CaerdonQuestItems:GetQuestReputation(entry.questID)
            for position = 1, math.min(reputation and #reputation or 0, REPUTATION_LINES) do
                local standing = reputation[position]
                tooltip:AddDoubleLine(Icon(QUEST_NO_ICON) .. tostring(standing.name or format(L["faction %d"], standing.factionID)),
                    StandingWords(standing), 1, 1, 1, 1, 1, 1)
                Note("a quest's reputation", "two sides")
            end
        end
    end
    if not showNames then
        -- The last row alone.
    elseif #rows == QUEST_LINES + 1 then
        tooltip:AddLine(Icon(QUEST_NO_ICON) .. L["and 1 more quest"], 0.6, 0.6, 0.6)
        Note("how many more quests", "one side")
    elseif #rows > QUEST_LINES then
        tooltip:AddLine(Icon(QUEST_NO_ICON) .. format(L["and %d more quests"], #rows - QUEST_LINES), 0.6, 0.6, 0.6)
        Note("how many more quests", "one side")
    end
    if (needed and not single) or atLeast then
        local text, hr, hg, hb = Held()
        tooltip:AddDoubleLine(Icon(QUEST_ICON) .. L["Collected for quests"], text, 1, 1, 1, hr, hg, hb)
        Note("collected for quests", "two sides")
    end
end

-- Waylaid Crates (CaerdonCrates.lua). The quest icon on a crate, and on the goods kept to
-- fill one, is explained as a quest's is, in rows of the same build:
--   on a crate      a row for each bundle of its list: the goods' name, with the quest icon in
--                   front of the bundle the crate keeps and the others grey; on the right what
--                   the toon has for the crates of what those of this kind take of it, "34/20",
--                   green once that is enough, and before it what the bundle costs at auction
--                   where a price is known (not while Daylight UI's own price lines are on,
--                   which price each bundle under the tooltip). What the toon has for the crates is what it owns
--                   less what the item's quests take, which come first: sixty silk a quest
--                   takes all of is "0/40" here, and the silk's own rows name the quest. The
--                   crate's own text lists the bundles already; the rows say which one and
--                   how far along it is.
--   on the goods    a row for each kind of crate that keeps some of this pile's item: the
--                   crate's name, and what is kept for it of what it takes. Not on a pile the
--                   crates leave over, which has no quest icon.
-- Under the switch of the quests' rows (Tooltip.ShowQuestNames): the rows explain the same
-- icon. Nothing for a crate that is not wanted, or whose list is not known.
local CRATE_LINES = 3

local function CrateRowIcon(texture, size)
    if texture == QUEST_ICON then
        return QuestIconText(size) or format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t ", texture, size, size, QUEST_ICON_FILE, QUEST_ICON_FILE,
            -QUEST_ICON_MARGIN, QUEST_ICON_FILE + QUEST_ICON_MARGIN, -QUEST_ICON_MARGIN,
            QUEST_ICON_FILE + QUEST_ICON_MARGIN)
    end
    return format("|T%s:%d:%d|t ", texture, size, size)
end

local function CrateItemName(itemID)
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID) or nil
    return type(name) == "string" and name ~= "" and name or format(L["item %d"], itemID)
end

function TooltipMixin:AddCrateRows(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowQuestNames == false then
        return
    end
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    if not iconConfig or not iconConfig.ShowQuestItems or not item or item:IsItemEmpty() or not item.GetCrateInfo then
        return
    end

    local crate = item:GetCrateInfo()
    if crate then
        cratePiles[tooltip] = nil
        if not crate.wanted or crate.listHolds == false then
            return
        end
        local size = self:GetQuestRowIconSize(tooltip)
        local daylightPrices = CaerdonAuctionValue ~= nil and CaerdonAuctionValue.HasOtherPriceLines ~= nil and
            CaerdonAuctionValue:HasOtherPriceLines("Daylight UI")
        -- With more than one crate, as a pile's prices are: what the crates take, and with Shift
        -- held what one takes, as the use line above has it. A kept bundle counts the crates it
        -- is kept for, any other every crate held, so that the rows are of the same crates.
        local copies = math.max(1, crate.copies or 0)
        local one = copies > 1 and IsShiftKeyDown ~= nil and IsShiftKeyDown() == true
        cratePiles[tooltip] = copies > 1 and item:GetItemID() or nil
        for _, bundle in ipairs(crate.bundles) do
            local chosen = bundle.crates > 0
            local crates = one and 1 or chosen and bundle.crates or copies
            local need = bundle.amount * crates
            local free = bundle.free or bundle.owned
            local held = format("%d/%d", free, need)
            -- Not while Daylight UI's own price lines are on: it prices each bundle below.
            if bundle.worthFrom == "auction" and bundle.value and not daylightPrices then
                held = MoneyText(bundle.value * crates) .. "  " .. held
            end
            local enough = free >= need
            local shade = chosen and 1 or 0.6
            tooltip:AddDoubleLine(CrateRowIcon(chosen and QUEST_ICON or QUEST_NO_ICON, size) .. CrateItemName(bundle.item),
                held, shade, chosen and 0.82 or 0.6, chosen and 0 or 0.6,
                enough and 0.1 or shade, enough and 1 or shade, enough and 0.1 or shade)
        end
        return
    end

    local info = item.GetQuestItemInfo and item:GetQuestItemInfo() or nil
    if not (info and info.crateNeed and info.crates) or info.waitingFor then
        return
    end
    if item:GetItemTypeID() ~= Enum.ItemClass.Questitem and item:GetQuestPileInfo(info) then
        return
    end
    local rows = {}
    for _, by in pairs(info.crates.by) do
        rows[#rows + 1] = by
    end
    table.sort(rows, function(left, right)
        return left.crateID < right.crateID
    end)
    local size = self:GetQuestRowIconSize(tooltip)
    for index = 1, math.min(#rows, CRATE_LINES) do
        local by = rows[index]
        local need = by.amount * by.crates
        local enough = by.missing == 0
        tooltip:AddDoubleLine(CrateRowIcon(QUEST_ICON, size) .. CrateItemName(by.crateID), format("%d/%d", by.take, need),
            1, 0.82, 0, enough and 0.1 or 1, 1, enough and 0.1 or 1)
    end
    if #rows > CRATE_LINES then
        tooltip:AddLine(CrateRowIcon(QUEST_NO_ICON, size) .. format(L["and %d more"], #rows - CRATE_LINES), 0.6, 0.6, 0.6)
    end
end

-- A piece of equipment that would be an upgrade: for what is worn (the yellow arrow), and for
-- gear the toon keeps beside it (the red arrow: another spec, or the played spec's gear set
-- where its piece is not the one worn; types/EquipmentMixin.lua). One line for each, saying
-- which and by how much on that spec's Pawn scale. The comparison is the addon's own in every
-- case (author decision: it is the one that knows the gear sets, and the one to be taught
-- more), and Pawn's note for the same scale gives way to it (below).
--
-- The line is a row with two sides, as the addon's other rows are (author decision): the
-- icon and the name on the left, an arrow and "+16% upgrade" on the right, the percentage a
-- whole number. The icon and the name are the gear set's where its piece was the one to
-- beat, the spec's otherwise; the name is in the scale's colour as Pawn has it. The arrow and
-- the gain are the arrow the addon draws on the piece's button, in the button's colour for
-- that kind of upgrade (yellow for what is worn, red for other gear; the upgrade arrow in
-- CaerdonWardrobe.lua), so that the line and the icon read as one thing.
-- It was one text once, built like the line Pawn adds for a scale. A host that draws
-- tooltips itself and repaints other addons' lines (Daylight UI's cards) takes a short
-- coloured text with no right side that has lines under it for an addon's title: of two
-- upgrade lines the first stood there small, in capitals, with neither icon nor arrow. A
-- line with a right side is a row there. What a note says follows the gain, on the right.
-- Tooltip.ShowLoadoutUpgrades turns the lines off; those for other gear are not said where
-- their arrows are off (Icon.ShowOtherSpecUpgrades).
local LOADOUT_ARROW = "|TInterface\\Buttons\\JumpUpArrow:0:0:0:0:32:32:0:32:0:32:255:89:89|t"
local LOADOUT_GAIN_COLOUR = "ff5959"
local WORN_ARROW = "|TInterface\\Buttons\\JumpUpArrow:0:0:0:0:32:32:0:32:0:32:255:255:0|t"
local WORN_GAIN_COLOUR = "ffff00"
-- Pawn's colour for a scale that has none of its own.
local LOADOUT_NAME_COLOUR = "8ec3e6"

-- Tooltip.KeepPawnUpgradeNotes: Pawn's own upgrade notes and marks stay as Pawn makes them,
-- beside the addon's lines (author decision: off by default, a tooltip gives one answer; on
-- for the player who wants to see both and judge the addon's numbers by Pawn's).
local function KeepsPawnNotes()
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    return tooltipConfig ~= nil and tooltipConfig.KeepPawnUpgradeNotes == true
end

local function WantsLoadoutLines(item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowLoadoutUpgrades == false then
        return false
    end
    return item ~= nil and not item:IsItemEmpty() and item:GetCaerdonItemType() == CaerdonItemType.Equipment and
        CaerdonEquipment.GetLoadoutUpgradeList ~= nil
end

-- Gear for another loot spec that the played spec's scale calls an upgrade for what is worn
-- all the same (the stat that does nothing for the spec weighs nothing on it; otherSpecs on
-- the entry): the worn gear's line, in the red its arrow has on the button and not in yellow,
-- and after the gain whose gear the piece is, "(Balance / Restoration gear)" (author
-- decision: the player is to know of the upgrade, and to know before a roll that it is the
-- kind the client calls off-spec). The note is grey, as the client greys that stat's line.
local NOTE_COLOUR = "808080"
local function OtherSpecNote(upgrade)
    if type(upgrade.otherSpecs) ~= "table" or #upgrade.otherSpecs == 0 then
        return ""
    end
    return format("  |cff%s%s|r", NOTE_COLOUR, format(L["(%s gear)"], table.concat(upgrade.otherSpecs, " / ")))
end

-- The yellow of what is worn: not for gear of another loot spec.
local function IsWornGain(upgrade)
    return upgrade.worn == true and upgrade.otherSpecs == nil
end

-- A piece the toon has not the level for yet (atLevel on the entry) is an upgrade to come.
-- Its line stands, so that Pawn's own note for the scale does not stand in its place, with
-- the mark the addon has for "usable later" where the arrow would be and the level after the
-- gain (author decision).
local LATER_MARK = "|TInterface\\WorldMap\\Gear_64Grey:0:0:0:0:64:64:6:58:6:58|t"
local function GainMark(upgrade)
    -- The player's icon theme has its own: the mark for "not yet", the arrow in the colour
    -- of an upgrade by a scale and of one for another spec.
    local themes = NS.IconThemes
    if type(upgrade.atLevel) == "number" then
        return themes and themes:GetInline("lowSkill", 0) or LATER_MARK
    end
    if IsWornGain(upgrade) then
        return themes and themes:GetInline("upgradePawn", 0) or WORN_ARROW
    end
    return themes and themes:GetInline("upgradeOtherSpec", 0) or LOADOUT_ARROW
end
local function LaterNote(upgrade)
    if type(upgrade.atLevel) ~= "number" then
        return ""
    end
    return format("  |cff%s%s|r", NOTE_COLOUR, format(L["(at level %d)"], upgrade.atLevel))
end

-- A weapon weighed for both hands (pair on the entry; author decision: a pair of one-handers
-- is weighed against a two-hander, which Pawn does not do). The note says what the gain is
-- over or with: a two-hander against both the pieces it would replace, a one-hander together
-- with the best piece carried for the other hand, by its name.
local function PairNote(upgrade)
    local text
    if upgrade.pair == "both" then
        text = L["(for both hands)"]
    elseif upgrade.pair == "alone" then
        text = L["(with the other hand empty)"]
    elseif upgrade.pair == "partner" and type(upgrade.partner) == "string" then
        text = format(L["(with %s)"], upgrade.partner:match("%[(.-)%]") or upgrade.partner)
    end
    return text and format("  |cff%s%s|r", NOTE_COLOUR, text) or ""
end

-- A gear set marked for PVP (pvp on the entry): the gain is at the levels the pieces' PVP floors
-- raise them to, which is not what Pawn's own note or the pieces' tooltips show.
local function PvpNote(upgrade)
    return upgrade.pvp and format("  |cff%s%s|r", NOTE_COLOUR, L["(at PvP levels)"]) or ""
end

-- A weapon whose hands are judged apart (hand on the entry; author decision: where the
-- class's scale has a half for the off hand's weapon, a one-hander has a verdict for each
-- hand): the note says which hand the gain is in.
local function HandNote(upgrade)
    local text
    if upgrade.hand == "off" then
        text = L["(in the off hand)"]
    elseif upgrade.hand == "main" then
        text = L["(in the main hand)"]
    end
    return text and format("  |cff%s%s|r", NOTE_COLOUR, text) or ""
end

-- The left side of a row about one scale: the spec's or the gear set's icon and its name.
local function ScaleName(entry)
    local icon = entry.icon and format("|T%s:0|t ", tostring(entry.icon)) or ""
    return format("|cff%s%s%s|r", entry.colour or LOADOUT_NAME_COLOUR, icon, tostring(entry.name))
end

-- A row about one scale, and what its number is by on a row of its own under it, at the right
-- (notes: the notes above, each with the two spaces it begins with; "" for none). On one row
-- a long note (a weapon's name) made the row too wide for Daylight UI's Rich card, which then
-- puts the scale's name on a line of its own and the whole right side under it.
local function AddScaleRow(tooltip, entry, value, notes)
    tooltip:AddDoubleLine(ScaleName(entry), value, 1, 1, 1, 1, 1, 1)
    if notes ~= "" then
        tooltip:AddDoubleLine(" ", (notes:gsub("^%s+", "")), 1, 1, 1, 1, 1, 1)
    end
end

local function AddUpgradeLine(tooltip, upgrade)
    -- No percentage against a piece the scale gives no value.
    local gain = upgrade.percent and format(L["+%d%% upgrade"], upgrade.percent) or L["upgrade"]
    local worn = IsWornGain(upgrade)
    AddScaleRow(tooltip, upgrade, format("%s|cff%s%s|r", GainMark(upgrade),
        worn and WORN_GAIN_COLOUR or LOADOUT_GAIN_COLOUR, gain),
        PairNote(upgrade) .. HandNote(upgrade) .. PvpNote(upgrade) .. OtherSpecNote(upgrade) .. LaterNote(upgrade))
end

-- The lines by themselves, with Pawn's own lines left as they are: one is left out where
-- Pawn's line for the scale says the same percentage (saidByPawn).
-- withoutPawns: the tooltip has no lines of Pawn's (one Pawn does not fill), so a line Pawn
-- would have said the same of is the addon's to say.
function TooltipMixin:AddLoadoutUpgrades(tooltip, item, withoutPawns)
    if not WantsLoadoutLines(item) then
        return
    end
    for _, upgrade in ipairs(CaerdonEquipment:GetLoadoutUpgradeList(item) or {}) do
        if withoutPawns or not upgrade.saidByPawn then
            AddUpgradeLine(tooltip, upgrade)
        end
    end
end

-- What wearing the piece would do to the bonuses of the item sets the toon wears pieces of (a
-- tier set's and the like; CaerdonSetBonuses): a line for each bonus it would bring or end
-- (author decision: a warning in both directions, the upgrade's arrow is not held back for
-- it). A row with two sides, as an upgrade's line is and for its reason (AddUpgradeLine): the
-- set's name in the colour the client writes it in, and on the right what happens: green for a
-- bonus gained, the client's red for one lost, and "may lose" where the pieces a bonus begins
-- at are not yet known. A piece that can go in two places and would not do the same in both
-- says for each line which worn piece it is about.
-- The lines stand with the upgrade lines (below), for a piece that is an upgrade and for one
-- that is not: a piece that only completes a bonus is worth knowing of too. None for a piece
-- that is being worn, none in a comparison tooltip. Tooltip.ShowSetBonusChanges turns them off.
local SET_NAME_COLOUR = "ffd100"
local SET_GAIN_COLOUR = "00ff00"
local SET_LOSS_COLOUR = "ff2020"

function TooltipMixin:AddSetBonusChanges(tooltip, item)
    local tooltipConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Tooltip
    if tooltipConfig and tooltipConfig.ShowSetBonusChanges == false then
        return
    end
    if item == nil or item:IsItemEmpty() or item:GetCaerdonItemType() ~= CaerdonItemType.Equipment then
        return
    end
    for _, change in ipairs(item:GetSetBonusChanges() or {}) do
        local text, colour
        if change.kind == "gain" then
            text, colour = format(L["gains the %d-piece set bonus"], change.pieces), SET_GAIN_COLOUR
        elseif change.kind == "loss" then
            text, colour = format(L["loses the %d-piece set bonus"], change.pieces), SET_LOSS_COLOUR
        else
            text, colour = L["may lose a set bonus"], SET_LOSS_COLOUR
        end
        local note = change.inPlaceOf and format(L["(in place of %s)"], change.inPlaceOf) or
            change.emptySlot and L["(in the empty slot)"] or nil
        tooltip:AddDoubleLine(format("|cff%s%s|r", SET_NAME_COLOUR, tostring(change.set)),
            format("|cff%s%s|r%s", colour, text, note and format("  |cff%s%s|r", NOTE_COLOUR, note) or ""),
            1, 1, 1, 1, 1, 1)
    end
end

-- Where the lines go, and what becomes of Pawn's (author decisions: at the bottom, as Pawn's
-- are; and no line of Pawn's that contradicts ours).
--
-- Pawn adds its lines after the client has filled the tooltip, in one function,
-- PawnAddValuesToTooltip(tooltip, itemValues, upgradeInfo, ...): a line per scale it shows,
-- with "+N% upgrade" for each scale upgradeInfo names (read in Pawn 2.14.4). The addon's own
-- handler runs earlier, among every addon's handlers for the item, so a line added there
-- lands in the middle of the tooltip. So the handler only notes the item, and the lines are
-- added from that function of Pawn's, which the addon wraps: after Pawn's own, at the bottom.
--
-- The same wrap takes out of upgradeInfo every scale the addon has a line for that is the same
-- comparison or a better one (what is worn; another spec), and the scales whose gear set
-- decides in Pawn's place whether it has a line or not
-- (CaerdonEquipment:GetPawnScalesGivenToSets): Pawn's note for such a scale is against the
-- worn gear, ours against the set's piece, and the two side by side read as one fact with two
-- numbers (seen: 6% and 2% for one cloak). Pawn then prints the scale's line without an
-- upgrade note, or none where it shows upgrades only. A note of Pawn's for a scale the addon
-- says nothing about stays.
--
-- Pawn's note for the scale the worn gear is judged on gives way too where the addon calls
-- the piece no upgrade, and for the spec's other scales (CaerdonEquipment:
-- GetWornScalesJudged; author decision: no line of Pawn's that contradicts the addon's
-- verdict): the icon and the comparison are the addon's there, and Pawn's "+35% upgrade"
-- stood under a piece both called worse.
--
-- All of it is the default and not the only way: with Tooltip.KeepPawnUpgradeNotes on, Pawn
-- is told what it said itself, notes and marks, and the addon's lines are added as ever.
-- Where Pawn then names an upgrade on a scale and the addon calls the piece none, the addon
-- adds its own number in grey (AddLossLine, CaerdonEquipment:GetLoadoutLossList), so that the
-- two views stand side by side and Pawn's is not read as both.
--
-- Pawn's "your best" and "your second best" marks (its next two arguments, scale name ->
-- true) go the same way for every scale the addon judges itself
-- (CaerdonEquipment:GetPawnScalesJudged) and every scale it has a line for: Pawn takes them
-- from the pieces it has seen worn, and "second best" beside the addon's "+14% upgrade" for
-- the same name was seen. Pawn has no setting that hides them alone: its three tooltip modes
-- are values and upgrades, upgrades only (with these marks), and values only.
--
-- Nothing of Pawn's is touched with Tooltip.ShowLoadoutUpgrades off or
-- Tooltip.KeepPawnUpgradeNotes on, for an item the handler did not note, or where reading
-- fails.
--
-- Not done: a hook on the tooltip's ProcessInfo to add the lines once it is filled. Pawn's
-- item data comes from a tooltip of its own, filled like any other, so such a hook ran inside
-- the reading it had started and never came back.
--
-- Without that function (another Pawn) the lines are added in the handler, to the client's
-- own item tooltips alone, and Pawn's stay as they are.
--
-- A comparison tooltip (the worn piece shown beside the item looked at) gets none of those
-- lines (author decision): what the worn piece would be for another gear set, right beside
-- the lines of the piece in question, reads as being about that piece. Pawn's notes and marks
-- are left out there by the same rules as anywhere. What it gets is what the client's own
-- "If you replace this item" is about: what the piece looked at would do in the place of this
-- worn one, by the addon's scoring (CaerdonEquipment:GetReplacementGains; author decision).
-- A ring's own line says it is an upgrade and not for which of the two rings; here each ring
-- has its number, a gain with the arrow and the colour of the line it belongs to, a loss in
-- grey. One line, for the gear that is on: another gear set that has the worn piece too has
-- its line in the item's own tooltip, not here (author decision).
--
-- Those lines go under the client's stat changes, as the last of them (author decision), and
-- not with Pawn's. The client builds a comparison tooltip in
-- TooltipComparisonManager:SetItemTooltip: it clears the tooltip, fills it with the worn
-- piece (ProcessInfo, where the addon's handler and Pawn's step run), then adds "If you
-- replace this item" and the changes (TooltipComparisonManager.lua, the same in both
-- flavors). Nothing of the addon's is called after those lines, so its handler only counts
-- the building (OweUpgradeLines), and the lines are added when a tooltip's OnUpdate next
-- runs: a comparison tooltip's own, and that of the client's item tooltips, whose OnUpdate
-- is where a bag button's tooltip is set again five times a second (GameTooltip_OnUpdate),
-- so the lines are back right after the building that cleared them and before the frame is
-- drawn. The piece looked at is the one in the tooltip that owns the comparison tooltip (the
-- manager makes it the owner); both pieces are read off their tooltips
-- (TooltipUtil.GetDisplayedItem).
--
-- Not done: a secure hook after TooltipComparisonManager:SetItemTooltip. Retail client
-- (12.1.5.70961): each time a bag button set its tooltip, each comparison tooltip was built
-- twice, and the hook ran after the first building and not after the second, which cleared
-- the line it had added. Why it did not run is not known. The addon's handler ran in both.
--
-- What the addon last made of each comparison tooltip is kept for the Debug Frame export
-- (NoteComparison): none of this can be seen offline, and an export is made after the
-- pointer has left the item, when the comparison is gone.
local upgradeItems = {}
local clientTooltips = {}
-- Comparison tooltip -> how often the client has filled it since the addon last looked.
local pendingBuilds = {}
local pawnAddsValues = nil

-- A host addon that draws tooltips itself (Daylight UI's cards) has the client's stat changes
-- in a form of its own, and this addon's line among the lines of other addons, apart from
-- them. A host that takes the line's gains as its own kind of piece (Daylight UI's chips) asks
-- for them while the client fills the comparison tooltip with the worn piece, which is before
-- the client's stat changes and before this addon's line is added (TakeComparisonChips); the
-- gains it took are left out of that building's line (AddReplacementLines).
--
-- The comparison tooltip being filled is noted before any handler of the filling runs
-- (OnItemTooltipFilling, a pre-call of the client's tooltip data processor), and what a host
-- took is kept per tooltip until the client fills it again: { [tooltip] = { [plain words] =
-- true } }.
local fillingComparison
local chipsTaken = {}
-- For the export: how many fillings of a comparison tooltip were noted, and what came of a
-- host's last few askings for chips (NoteChipAsking), each { at, text }.
local comparisonFillings, chipAskings = 0, {}

function TooltipMixin:NoteChipAsking(text, ...)
    if select("#", ...) > 0 then
        text = format(text, ...)
    end
    chipAskings[#chipAskings + 1] = { at = GetTime(), text = text }
    if #chipAskings > 8 then
        table.remove(chipAskings, 1)
    end
end

-- For the export: { fillings, askings = { { ago, text } ... } }, the oldest first.
function TooltipMixin:GetChipReport()
    local now, askings = GetTime(), {}
    for index, asking in ipairs(chipAskings) do
        askings[index] = { ago = now - asking.at, text = asking.text }
    end
    return { fillings = comparisonFillings, askings = askings }
end

local LOSS_COLOUR = "808080"
-- A row as an upgrade's is in the tooltip of the piece itself (AddUpgradeLine).
local function AddReplacementLine(tooltip, gain)
    if gain.upgrade then
        local worn = IsWornGain(gain)
        AddScaleRow(tooltip, gain, format("%s|cff%s%s|r", GainMark(gain),
            worn and WORN_GAIN_COLOUR or LOADOUT_GAIN_COLOUR,
            gain.percent and format(L["+%d%% upgrade"], gain.percent) or L["upgrade"]),
            PairNote(gain) .. PvpNote(gain) .. OtherSpecNote(gain) .. LaterNote(gain))
    else
        AddScaleRow(tooltip, gain, format("|cff%s%s|r", LOSS_COLOUR,
            gain.percent and format("%+d%%", gain.percent) or L["no upgrade"]), PairNote(gain) .. PvpNote(gain))
    end
end

-- What a chip says the number is by, where its line says it at length (PairNote and the
-- rest): a word or two each, in the order the line has them. A loss's line has the pair's and
-- PvP's notes alone, and so has its chip.
local function ChipNotes(gain)
    local notes = {}
    if gain.pair == "partner" then
        notes[#notes + 1] = L["(dual)"]
    elseif gain.pair == "both" then
        notes[#notes + 1] = L["(vs both)"]
    elseif gain.pair == "alone" then
        notes[#notes + 1] = L["(other hand empty)"]
    end
    if gain.pvp then
        notes[#notes + 1] = L["(PvP)"]
    end
    if gain.upgrade then
        if type(gain.otherSpecs) == "table" and #gain.otherSpecs > 0 then
            notes[#notes + 1] = format(L["(%s gear)"], table.concat(gain.otherSpecs, " / "))
        end
        if type(gain.atLevel) == "number" then
            notes[#notes + 1] = format(L["(at level %d)"], gain.atLevel)
        end
    end
    return #notes > 0 and " " .. table.concat(notes, " ") or ""
end

-- A gain in plain words, with no colour or icon in them: "+12% Main" (or "Main: upgrade"
-- against a piece the scale gives no value), with what its line says the number is by in a
-- word or two ("+12% Main (dual)", ChipNotes), and what it is: "gain" for an upgrade, "loss"
-- for a piece that is worse, "even" for one that is neither. Nothing where there is no number
-- and no upgrade.
function TooltipMixin:GetPlainGain(gain)
    if type(gain) ~= "table" or gain.name == nil then
        return nil
    end
    if type(gain.percent) ~= "number" then
        if not gain.upgrade then
            return nil
        end
        return format("%s: %s%s", tostring(gain.name), L["upgrade"], ChipNotes(gain)), "gain"
    end
    return format("%+d%% %s%s", gain.percent, tostring(gain.name), ChipNotes(gain)),
        gain.upgrade and "gain" or (gain.percent < 0 and "loss" or "even")
end

-- With Pawn's own notes kept (Tooltip.KeepPawnUpgradeNotes): the addon's number for a piece
-- it calls no upgrade on a scale Pawn calls it one on, in the grey a loss has above, with the
-- notes that say what the number is by. Without it Pawn's "+35% upgrade" stood there alone
-- and read as the addon's view too.
local function AddLossLine(tooltip, loss)
    -- A row as an upgrade's is (AddUpgradeLine), among which it stands.
    AddScaleRow(tooltip, loss, format("|cff%s%s|r", LOSS_COLOUR,
        loss.percent and format("%+d%%", loss.percent) or L["no upgrade"]),
        PairNote(loss) .. HandNote(loss) .. PvpNote(loss))
end

-- For a list a window draws itself (the auction house's listings of one item): a gain as the
-- lines above have it, without the name and the word: the arrow and "+12%" in the arrow's
-- colour. Nothing for a piece that is no upgrade.
function TooltipMixin:GetShortGainText(gain)
    if type(gain) ~= "table" or not gain.upgrade then
        return nil
    end
    local worn = IsWornGain(gain)
    return format("%s|cff%s%s|r", GainMark(gain), worn and WORN_GAIN_COLOUR or LOADOUT_GAIN_COLOUR,
        gain.percent and format("%+d%%", gain.percent) or L["upgrade"])
end

-- The piece a tooltip shows, as an item: made from its link, and kept for that tooltip while
-- it shows the same link. Nothing for an owner that is no tooltip.
local shownItems = {}
local function ItemShownIn(tooltip)
    if type(tooltip) ~= "table" or type(tooltip.IsTooltipType) ~= "function" then
        return nil
    end
    local _, link = TooltipUtil.GetDisplayedItem(tooltip)
    if not link then
        return nil
    end
    local item = ItemForTooltip(tooltip, link, shownItems[tooltip])
    shownItems[tooltip] = item
    return item
end

local function TooltipName(tooltip)
    return tostring(tooltip and tooltip.GetName and tooltip:GetName() or "a tooltip")
end

-- What the addon last made of a comparison tooltip, for the export: { time, text, count (the
-- same thing that many times in a row), lastTime, sample }. One for a tooltip: the next thing
-- that is not the same takes its place.
local comparisonNotes = {}
local function NoteComparison(tooltip, text, ...)
    if select("#", ...) > 0 then
        text = format(text, ...)
    end
    local now = GetTime()
    local note = comparisonNotes[tooltip]
    if note and note.text == text then
        note.count = note.count + 1
        note.lastTime = now
        return note
    end
    note = { time = now, text = text, count = 1, lastTime = now }
    comparisonNotes[tooltip] = note
    return note
end

-- A comparison tooltip as it stands: whether it is shown, how many lines it has against how
-- many it had when the addon last added to it (fewer: it was built again since), and whether
-- its last line lies inside its frame (below it: the tooltip was not sized for the line).
-- Geometry and counts alone; no line's text is read.
local lastBuilt = {}
local function DescribeComparisonTooltip(tooltip)
    local count = tooltip.NumLines and tooltip:NumLines() or 0
    local built = lastBuilt[tooltip]
    local parts = { format("%s, %d lines", tooltip.IsShown and tooltip:IsShown() and "shown" or "hidden", count) }
    if built then
        parts[#parts + 1] = format("%d when the addon last added to it (%d its own)", built.lines, built.added)
    else
        parts[#parts + 1] = "the addon has added nothing to it"
    end
    local lastLine = count > 0 and _G[TooltipName(tooltip) .. "TextLeft" .. count] or nil
    if lastLine and lastLine.GetBottom and tooltip.GetBottom then
        local lineBottom, frameBottom = lastLine:GetBottom(), tooltip:GetBottom()
        if lineBottom and frameBottom then
            parts[#parts + 1] = format("last line ends %.1f %s the frame's bottom edge (%s)", math.abs(lineBottom - frameBottom),
                lineBottom >= frameBottom and "above" or "BELOW", lastLine:IsShown() and "line shown" or "line hidden")
        end
    end
    return table.concat(parts, "; ")
end

-- How a comparison tooltip stands a moment after the addon added to it, while it is still on
-- screen and between two of the client's buildings: read once for a note. Fewer lines than the
-- addon left it with says something built it again after the addon's turn, which is how the
-- lines were once added and never seen.
local SAMPLE_DELAY = 0.1
local function SampleComparisonTooltip(tooltip, note)
    if note.sampled or not (C_Timer and C_Timer.After) then
        return
    end
    note.sampled = true
    C_Timer.After(SAMPLE_DELAY, function()
        note.sample = DescribeComparisonTooltip(tooltip)
    end)
end

-- For the Debug Frame export: each comparison tooltip as it stands now, by name, with what the
-- addon last made of it: { { state, last (or nil), sample (or nil) } ... }.
function TooltipMixin:GetComparisonReport()
    local now = GetTime()
    local report = {}
    for tooltip in pairs(comparisonTooltips) do
        local entry = { state = TooltipName(tooltip) .. ": " .. DescribeComparisonTooltip(tooltip) }
        local note = comparisonNotes[tooltip]
        if note then
            entry.last = format("%.1f s ago: %s%s", now - note.lastTime, note.text,
                note.count > 1 and format(" (%d times in a row, over %.1f s)", note.count, note.lastTime - note.time) or "")
            if note.sample then
                entry.sample = format("%.1f s after its lines were first added: %s", SAMPLE_DELAY, note.sample)
            end
        end
        report[#report + 1] = entry
    end
    table.sort(report, function(a, b) return a.state < b.state end)
    return report
end

-- Before any handler of an item tooltip's filling: a comparison tooltip filled anew has had
-- nothing taken of it yet. A comparison tooltip this addon does not know (one with the
-- client's compare header) ends the note, so nothing is taken for it; another tooltip's
-- filling leaves the note alone, as a handler of the comparison tooltip's filling may fill a
-- tooltip of its own before the host asks.
function TooltipMixin:OnItemTooltipFilling(tooltip)
    if comparisonTooltips[tooltip] then
        fillingComparison = tooltip
        chipsTaken[tooltip] = nil
        comparisonFillings = comparisonFillings + 1
    elseif type(tooltip) == "table" and tooltip.CompareHeader ~= nil then
        fillingComparison = nil
    end
end

-- For a host that draws a comparison tooltip's stat changes as chips of its own (Daylight
-- UI's card), from a handler of the client's filling of that tooltip with the worn piece: the
-- gains of the line this addon would add to it, each in plain words (GetPlainGain) with what
-- it is, handed to `take(text, kind)`, which answers true for one it took. A gain `take` did
-- not take stays a line. The
-- filling is the client's latest of a comparison tooltip, so it is answered once, and only
-- where that tooltip shows the worn piece the host names (`wornItemID`, nil where it names
-- none). Returns how many were taken.
function TooltipMixin:TakeComparisonChips(wornItemID, take)
    local tooltip = fillingComparison
    fillingComparison = nil
    if not tooltip or type(take) ~= "function" then
        self:NoteChipAsking("worn %s: no comparison tooltip of the client's was being filled (%d fillings of one so far)",
            tostring(wornItemID), comparisonFillings)
        return 0
    end
    local name = TooltipName(tooltip)
    local worn = ItemShownIn(tooltip)
    if worn and wornItemID ~= nil and worn:GetItemID() ~= wornItemID then
        self:NoteChipAsking("%s: it shows item %s, the host named %s", name, tostring(worn:GetItemID()), tostring(wornItemID))
        return 0
    end
    local looked = worn and ItemShownIn(tooltip:GetOwner()) or nil
    if not looked then
        self:NoteChipAsking("%s: %s", name, worn and "the tooltip it stands beside names no item" or "it shows no item")
        return 0
    elseif not WantsLoadoutLines(looked) or not CaerdonEquipment.GetReplacementGains then
        self:NoteChipAsking("%s: no lines wanted (the setting, or no equipment)", name)
        return 0
    end
    local taken, count, offered = {}, 0, {}
    local gains, why = CaerdonEquipment:GetReplacementGains(looked, worn)
    for _, gain in ipairs(gains or {}) do
        local text, kind = self:GetPlainGain(gain)
        if not text then
            offered[#offered + 1] = "a gain with no number that is no upgrade: not offered"
        elseif not taken[text] then
            local answer = take(text, kind)
            offered[#offered + 1] = format("%s (%s): %s", text, tostring(kind), answer == true and "taken" or "not taken")
            if answer == true then
                taken[text] = true
                count = count + 1
            end
        end
    end
    self:NoteChipAsking("%s: looked at %s, worn %s: %d gains%s; %s", name, tostring(looked:GetItemLink()),
        tostring(worn:GetItemLink()), #(gains or {}), #(gains or {}) == 0 and format(" (%s)", tostring(why or "no reason given")) or "",
        #offered > 0 and table.concat(offered, ", ") or "nothing offered")
    chipsTaken[tooltip] = count > 0 and taken or nil
    return count
end

-- A comparison tooltip the client has built since the addon last looked: its lines are gone
-- with the building, and are added again under the client's, but for the gains a host took
-- as chips while the client filled it.
local function AddReplacementLines(tooltip)
    local builds = pendingBuilds[tooltip]
    pendingBuilds[tooltip] = nil
    -- Hidden: the client shows it again only by building it again.
    if not tooltip:IsShown() then
        return
    end
    local worn = ItemShownIn(tooltip)
    local looked = worn and ItemShownIn(tooltip:GetOwner()) or nil
    if not looked then
        NoteComparison(tooltip, "built %d times; %s", builds,
            worn and "the tooltip it stands beside names no item" or "it shows no item")
        return
    end
    local wornLink, lookedLink = worn:GetItemLink(), looked:GetItemLink()
    if not WantsLoadoutLines(looked) or not CaerdonEquipment.GetReplacementGains then
        NoteComparison(tooltip, "looked at %s, worn %s: built %d times; no lines wanted (the setting, or no equipment)",
            lookedLink, wornLink, builds)
        return
    end
    local before = tooltip:NumLines()
    local gains, why = CaerdonEquipment:GetReplacementGains(looked, worn)
    local taken, asChips = chipsTaken[tooltip], 0
    for _, gain in ipairs(gains or {}) do
        local plain = taken and Tooltip:GetPlainGain(gain)
        if plain and taken[plain] then
            asChips = asChips + 1
        else
            AddReplacementLine(tooltip, gain)
        end
    end
    local after = tooltip:NumLines()
    lastBuilt[tooltip] = { lines = after, added = after - before }
    if after == before then
        if asChips > 0 then
            NoteComparison(tooltip, "looked at %s, worn %s: built %d times, %d taken as chips by the host, no line added",
                lookedLink, wornLink, builds, asChips)
        else
            NoteComparison(tooltip, "looked at %s, worn %s: built %d times, nothing added (%s)",
                lookedLink, wornLink, builds, tostring(why or "no reason given"))
        end
        return
    end
    -- The tooltip took its size before these lines.
    tooltip:Show()
    SampleComparisonTooltip(tooltip, NoteComparison(tooltip,
        "looked at %s, worn %s: built %d times, added %d (the tooltip had %d lines, has %d)%s",
        lookedLink, wornLink, builds, after - before, before, after,
        asChips > 0 and format("; %d taken as chips by the host", asChips) or ""))
end

-- From a tooltip's OnUpdate (see above): every comparison tooltip built since the last time.
-- A filling is over by then, so what was noted of one for a host's chips ends here too.
function TooltipMixin:CatchUpComparisons()
    fillingComparison = nil
    if next(pendingBuilds) == nil then
        return
    end
    for tooltip in pairs(comparisonTooltips) do
        if pendingBuilds[tooltip] then
            xpcall(AddReplacementLines, geterrorhandler(), tooltip)
        end
    end
end

-- Every tooltip frame the addon was shown an item in, by its name, and what became of the
-- upgrade lines there (the export's [Item Tooltips Seen]). The lines go on with Pawn's own
-- where Pawn is loaded, so a tooltip Pawn never fills has none, and without Pawn only the
-- client's two item tooltips get them: this says which of those a window's tooltip is.
local tooltipsSeen, tooltipsSeenOrder = {}, {}

local function NameOf(frame)
    if type(frame) ~= "table" then
        return "none"
    end
    local name = frame.GetName and frame:GetName()
    if not name and frame.GetDebugName then
        name = frame:GetDebugName()
    end
    return name or "unnamed"
end

local function SeenOf(tooltip)
    local name = NameOf(tooltip)
    local seen = tooltipsSeen[name]
    if not seen then
        seen = { name = name, items = 0, leftToPawn = 0, pawnCame = 0, pawnHadItem = 0, linesAdded = 0, addedAlone = 0,
            noPlace = 0, embeddedAlone = 0 }
        tooltipsSeen[name] = seen
        tooltipsSeenOrder[#tooltipsSeenOrder + 1] = name
    end
    return seen
end

-- The comparison tooltips of a tooltip are the ones it names (shoppingTooltips: the client's
-- comparison manager fills those and makes the tooltip their owner). The client's own pairs
-- are noted at load; a tooltip of another addon's names a pair of its own (World Quest Tab's
-- WQT_ShoppingTooltip1 and 2), known here from the first item that tooltip is shown, which is
-- before the client builds the pair for it.
local function NoteNamedComparisonTooltips(tooltip)
    local named = tooltip.shoppingTooltips
    if type(named) ~= "table" then
        return
    end
    for _, beside in ipairs(named) do
        if type(beside) == "table" and beside ~= tooltip and not comparisonTooltips[beside] and not clientTooltips[beside] then
            Tooltip:NoteComparisonTooltips(beside)
        end
    end
end

-- copyNote: what the tooltip's data said of the copy it shows (GetCopyItem), for the export.
function TooltipMixin:OweUpgradeLines(tooltip, item, copyNote)
    if not comparisonTooltips[tooltip] then
        NoteNamedComparisonTooltips(tooltip)
    end
    local seen = SeenOf(tooltip)
    seen.items = seen.items + 1
    seen.lastLink = item and item.GetItemLink and item:GetItemLink() or nil
    seen.lastCopy = copyNote
    seen.lastOwner = NameOf(tooltip.GetOwner and tooltip:GetOwner() or nil)
    seen.kind = comparisonTooltips[tooltip] and "a comparison tooltip" or clientTooltips[tooltip] and "one of the client's two item tooltips" or
        "another tooltip"
    if comparisonTooltips[tooltip] then
        pendingBuilds[tooltip] = (pendingBuilds[tooltip] or 0) + 1
    end
    -- An item's tooltip set into another tooltip (a quest's reward: the frame that holds it
    -- names it as its Tooltip). Pawn fills the tooltips it knows, and such a one of another
    -- addon's own tooltip is none of them (World Quest Tab's: 241 items shown, Pawn never
    -- came; retail 12.1.5, Pawn 2.14.8). Once one has been shown an item with Pawn not
    -- coming, the lines go on here, while the client still fills it, so its size has them.
    local holder = tooltip.GetParent and tooltip:GetParent() or nil
    local embedded = type(holder) == "table" and holder.Tooltip == tooltip
    local pawnLeavesIt = embedded and seen.items > 1 and seen.pawnCame == 0
    if pawnAddsValues and not pawnLeavesIt then
        upgradeItems[tooltip] = item
        seen.leftToPawn = seen.leftToPawn + 1
    elseif clientTooltips[tooltip] or embedded then
        if pawnAddsValues then
            seen.embeddedAlone = seen.embeddedAlone + 1
        else
            seen.addedAlone = seen.addedAlone + 1
        end
        xpcall(function() Tooltip:AddLoadoutUpgrades(tooltip, item, pawnAddsValues ~= nil) end, geterrorhandler())
        xpcall(function() Tooltip:AddSetBonusChanges(tooltip, item) end, geterrorhandler())
    else
        seen.noPlace = seen.noPlace + 1
    end
end

-- For the Debug Frame export: one line per tooltip frame, in the order they were first seen.
function TooltipMixin:GetTooltipsSeenReport()
    local lines = {}
    for _, name in ipairs(tooltipsSeenOrder) do
        local seen = tooltipsSeen[name]
        local fate
        if pawnAddsValues then
            fate = ("left to go on with Pawn's lines %d times; Pawn filled it %d times, %d of them with an item of ours waiting, and %d upgrade lines went on; the lines were asked for without Pawn %d times (a tooltip set into another that Pawn leaves alone)")
                :format(seen.leftToPawn, seen.pawnCame, seen.pawnHadItem, seen.linesAdded, seen.embeddedAlone)
        else
            fate = ("no Pawn: the lines were asked for %d times, and %d times it was no tooltip they are put on")
                :format(seen.addedAlone, seen.noPlace)
        end
        lines[#lines + 1] = ("%s (%s): an item %d times, the last %s (%s), owned by %s; %s"):format(seen.name,
            tostring(seen.kind), seen.items, tostring(seen.lastLink), tostring(seen.lastCopy or "nothing asked of its copy"),
            tostring(seen.lastOwner), fate)
    end
    return lines
end

-- upgradeInfo without the scales named: a table of its own, and the one given where it names
-- none of them. Never nil for a table: without upgradeInfo Pawn says other things.
local function WithoutScales(upgradeInfo, scales)
    local kept, dropped = {}, false
    for _, upgrade in ipairs(upgradeInfo) do
        if scales[upgrade.ScaleName] then
            dropped = true
        else
            kept[#kept + 1] = upgrade
        end
    end
    return dropped and kept or upgradeInfo
end

-- A table of marks (scale name -> true) without the scales named: one of its own, and the one
-- given where it names none of them or is no table.
local function WithoutMarks(marks, scales)
    if type(marks) ~= "table" then
        return marks
    end
    local kept, dropped = {}, false
    for scaleName, mark in pairs(marks) do
        if scales[scaleName] then
            dropped = true
        else
            kept[scaleName] = mark
        end
    end
    return dropped and kept or marks
end

function TooltipMixin:PawnAddsValues(tooltip, itemValues, upgradeInfo, bestFor, secondBestFor, ...)
    local item = upgradeItems[tooltip]
    upgradeItems[tooltip] = nil
    local seen = SeenOf(tooltip)
    seen.pawnCame = seen.pawnCame + 1
    if item then
        seen.pawnHadItem = seen.pawnHadItem + 1
    end
    local upgrades, setScales, judgedScales, offHandScale, notWeighed, wornScales, losses
    local keepsNotes = KeepsPawnNotes()
    if item then
        local ok, list, scales, judged, offHand, unlike, worn = pcall(function()
            if not WantsLoadoutLines(item) then
                return nil, nil, nil, nil, nil, nil
            end
            if keepsNotes then
                -- Nothing of Pawn's gives way: the lists that say what would are not asked.
                return CaerdonEquipment:GetLoadoutUpgradeList(item), nil, nil, nil, nil, nil
            end
            return CaerdonEquipment:GetLoadoutUpgradeList(item), CaerdonEquipment:GetPawnScalesGivenToSets(),
                CaerdonEquipment:GetPawnScalesJudged(),
                CaerdonEquipment.GetOffHandScaleJudged and CaerdonEquipment:GetOffHandScaleJudged(item) or nil,
                CaerdonEquipment.GetScalesNotWeighed and CaerdonEquipment:GetScalesNotWeighed(item) or nil,
                CaerdonEquipment.GetWornScalesJudged and CaerdonEquipment:GetWornScalesJudged(item) or nil
        end)
        if ok then
            upgrades, setScales, judgedScales, offHandScale, notWeighed, wornScales = list, scales, judged, offHand, unlike, worn
        end
    end
    if keepsNotes and item and type(upgradeInfo) == "table" and #upgradeInfo > 0 and not comparisonTooltips[tooltip] then
        local ok, list = pcall(function()
            return WantsLoadoutLines(item) and CaerdonEquipment.GetLoadoutLossList and
                CaerdonEquipment:GetLoadoutLossList(item) or nil
        end)
        losses = ok and list or nil
    end
    if (upgrades or setScales or judgedScales or offHandScale or notWeighed or wornScales) and not keepsNotes then
        local ours = {}
        for scaleName in pairs(setScales or ours) do
            ours[scaleName] = true
        end
        -- The scale the worn gear is judged on, where the addon calls the piece no upgrade
        -- (an upgrade has its line, below), and the spec's other scales.
        for scaleName in pairs(wornScales or {}) do
            ours[scaleName] = true
        end
        -- A thrown weapon for a toon that shoots, or the other way round: not weighed on a
        -- scale that weighs ranged damage, so Pawn's note for such a scale gives way.
        for scaleName in pairs(notWeighed or {}) do
            ours[scaleName] = true
        end
        -- The scale for the off hand's weapon, where the addon has judged that hand itself:
        -- Pawn's note for it is against the weaker of both weapons, and gives way whether the
        -- addon's verdict is an upgrade, with its line, or none.
        if offHandScale then
            ours[offHandScale] = true
        end
        -- Not for the played spec's own set: that line is against the set's saved piece,
        -- and Pawn's note for the scale is against the worn one. Where the addon has a
        -- verdict on the worn one the note has given way already (the yellow line's entry,
        -- or wornScales above); this leaves it where the addon has none.
        for _, upgrade in ipairs(upgrades or {}) do
            if not upgrade.own then
                ours[upgrade.scale] = true
            end
        end
        if type(upgradeInfo) == "table" then
            upgradeInfo = WithoutScales(upgradeInfo, ours)
        end
        for scaleName in pairs(judgedScales or {}) do
            ours[scaleName] = true
        end
        bestFor, secondBestFor = WithoutMarks(bestFor, ours), WithoutMarks(secondBestFor, ours)
    end

    pawnAddsValues(tooltip, itemValues, upgradeInfo, bestFor, secondBestFor, ...)

    -- None of these in a comparison tooltip: what it gets comes after the client's own lines
    -- (CatchUpComparisons).
    if upgrades and not comparisonTooltips[tooltip] then
        seen.linesAdded = seen.linesAdded + #upgrades
        xpcall(function()
            for _, upgrade in ipairs(upgrades) do
                AddUpgradeLine(tooltip, upgrade)
            end
        end, geterrorhandler())
    end
    -- Pawn's notes kept: the addon's number for the gear it calls the piece no upgrade for,
    -- where Pawn names an upgrade on that gear's scale. Whatever line the addon has for other
    -- gear on the same scale (two gear sets can be scored on one): Pawn's note is one, and
    -- reads as being about each.
    if losses then
        xpcall(function()
            local pawnNamed = {}
            for _, upgrade in ipairs(upgradeInfo) do
                pawnNamed[upgrade.ScaleName] = true
            end
            for _, loss in ipairs(losses) do
                if pawnNamed[loss.scale] then
                    AddLossLine(tooltip, loss)
                end
            end
        end, geterrorhandler())
    end
    -- The set bonuses the piece would bring or end: under the upgrade lines, whether it has
    -- any of those or not.
    if item and not comparisonTooltips[tooltip] then
        xpcall(function() Tooltip:AddSetBonusChanges(tooltip, item) end, geterrorhandler())
    end
end

-- A tooltip whose OnUpdate adds the comparison lines that are owed: once for a tooltip.
local updateWatched = {}
local function WatchUpdates(tooltip)
    if updateWatched[tooltip] or not tooltip.HookScript then
        return
    end
    updateWatched[tooltip] = true
    tooltip:HookScript("OnUpdate", function()
        Tooltip:CatchUpComparisons()
    end)
end

-- At load: the comparison tooltips the client puts beside its item tooltips.
function TooltipMixin:NoteComparisonTooltips(...)
    for index = 1, select("#", ...) do
        local tooltip = select(index, ...)
        if tooltip and not comparisonTooltips[tooltip] then
            comparisonTooltips[tooltip] = true
            WatchUpdates(tooltip)
        end
    end
end

-- At load: the client's own item tooltips, and the wrap of Pawn's function where Pawn has it.
function TooltipMixin:PlaceUpgradeLines(...)
    for index = 1, select("#", ...) do
        local tooltip = select(index, ...)
        if tooltip then
            clientTooltips[tooltip] = true
            WatchUpdates(tooltip)
        end
    end
    if type(PawnAddValuesToTooltip) == "function" then
        pawnAddsValues = PawnAddValuesToTooltip
        PawnAddValuesToTooltip = function(...) return Tooltip:PawnAddsValues(...) end
    end
end

function TooltipMixin:AddTooltipData(tooltip, item, title, value, valueColor)
    local noWrap = false;
    local wrap = true;

    local identifiedType = item:GetCaerdonItemType()

    valueColor = valueColor or HIGHLIGHT_FONT_COLOR

    if not title then
        GameTooltip_AddErrorLine(tooltip, format("Dev Error", "Missing Title"));
        return
    end

    if title and value == nil then
        GameTooltip_AddErrorLine(tooltip, format("Missing %s", title));
    elseif tooltip == BattlePetTooltip or tooltip == FloatingBattlePetTooltip or identifiedType == CaerdonItemType.Currency then -- assuming this for now
        tooltip:ProcessLineData({
            type = 'Caerdon',
            leftText = format("%s: %s", title, value),
            leftColor = HIGHLIGHT_FONT_COLOR,
            wrapText = wrap,
            leftOffset = 0
        })
    else
        tooltip:ProcessLineData({
            type = 'Caerdon',
            leftText = format("%s:", title),
            leftColor = HIGHLIGHT_FONT_COLOR,
            rightText = tostring(value),
            rightColor = valueColor,
            wrapText = wrap,
            leftOffset = 0
        })
    end
end

function TooltipMixin:AddTooltipDoubleData(tooltip, item, title, value, title2, value2, valueColor)
    local noWrap = false;
    local wrap = true;

    local identifiedType = item:GetCaerdonItemType()

    valueColor = valueColor or HIGHLIGHT_FONT_COLOR

    if not title or not title2 then
        GameTooltip_AddErrorLine(tooltip, format("Dev Error", "Missing Title"));
        return
    end

    if value == nil then
        GameTooltip_AddErrorLine(tooltip, format("Missing %s", title));
    end

    if value2 == nil then
        GameTooltip_AddErrorLine(tooltip, format("Missing %s", title2));
    end

    if value ~= nil and value2 ~= nil then
        if tooltip == BattlePetTooltip or tooltip == FloatingBattlePetTooltip or identifiedType == CaerdonItemType.Currency then -- assuming this for now
            GameTooltip_AddColoredLine(tooltip, format("%s: %s", title, value), HIGHLIGHT_FONT_COLOR, wrap)
            GameTooltip_AddColoredLine(tooltip, format("%s: %s", title2, value2), HIGHLIGHT_FONT_COLOR, wrap)
        else
            GameTooltip_AddColoredDoubleLine(tooltip, format("%s / %s:", title, title2), format("%s / %s", value, value2),
                HIGHLIGHT_FONT_COLOR, valueColor, wrap);
        end
    elseif value ~= nil then
        if tooltip == BattlePetTooltip or tooltip == FloatingBattlePetTooltip then -- assuming this for now
            GameTooltip_AddColoredLine(tooltip, format("%s: %s", title, value), HIGHLIGHT_FONT_COLOR, wrap)
        else
            GameTooltip_AddColoredDoubleLine(tooltip, format("%s:", title), tostring(value), HIGHLIGHT_FONT_COLOR,
                valueColor, wrap);
        end
    elseif value2 ~= nil then
        if tooltip == BattlePetTooltip or tooltip == FloatingBattlePetTooltip then -- assuming this for now
            GameTooltip_AddColoredLine(tooltip, format("%s: %s", title, value2), HIGHLIGHT_FONT_COLOR, wrap)
        else
            GameTooltip_AddColoredDoubleLine(tooltip, format("%s:", title), tostring(value2), HIGHLIGHT_FONT_COLOR,
                valueColor, wrap);
        end
    end
end

local cancelFuncs = {}
function TooltipMixin:ProcessTooltip(tooltip, item, isEmbedded)
    -- if not tooltip.info then return end -- tooltip needs access to tooltipInfo or things just break

    if not CaerdonWardrobeConfig.Debug.Enabled then
        -- Not doing anything other than debug for tooltips right now
        return
    end

    if cancelFuncs[tooltip] then
        cancelFuncs[tooltip]()
        cancelFuncs[tooltip] = nil
    end

    local function continueLoad()
        GameTooltip_AddBlankLineToTooltip(tooltip);
        GameTooltip_AddColoredLine(tooltip, "Caerdon Wardrobe " .. (isEmbedded and "Associated Item" or ""),
            LIGHTBLUE_FONT_COLOR);

        local forDebugUse = item:GetForDebugUse()
        local identifiedType = item:GetCaerdonItemType()

        local identifiedColor = GREEN_FONT_COLOR
        if identifiedType == CaerdonItemType.Unknown then
            identifiedColor = RED_FONT_COLOR
        end

        if not isEmbedded and identifiedType ~= CaerdonItemType.Currency then
            local specIndex = CaerdonAPI:GetPlayerSpecializationIndex()
            local specID
            if specIndex then
                specID = CaerdonAPI:GetSpecializationInfo(specIndex)
            end
            self:AddTooltipData(tooltip, item, "Spec", SpecMap[specID] or specID or "None")
            self:AddTooltipData(tooltip, item, "Level", UnitLevel("player"))

            local englishFaction = UnitFactionGroup("player")
            self:AddTooltipData(tooltip, item, "Faction", englishFaction)

            GameTooltip_AddBlankLineToTooltip(tooltip);
        end

        self:AddTooltipData(tooltip, item, "Identified Type", identifiedType, identifiedColor)
        if forDebugUse then
            local optionsLength = strlen(forDebugUse.linkOptions or "")
            local optionsEnd = ""
            if optionsLength > 30 then
                optionsEnd = "..."
            end

            self:AddTooltipDoubleData(tooltip, item, "Link Type", forDebugUse.linkType or "Missing", "Options",
                (strsub(forDebugUse.linkOptions or "", 1, 30) .. optionsEnd) or "Missing")
        end

        if item:GetItemQuality() then
            self:AddTooltipData(tooltip, item, "Quality", _G[format("ITEM_QUALITY%d_DESC", item:GetItemQuality())],
                item:GetItemQualityColor().color)
        end

        local itemLocation = item:GetItemLocation()
        if itemLocation and itemLocation:HasAnyLocation() then
            if itemLocation:IsEquipmentSlot() then
                self:AddTooltipData(tooltip, item, "Equipment Slot", tostring(itemLocation:GetEquipmentSlot()))
            end

            if itemLocation:IsBagAndSlot() and not item:IsItemEmpty() then
                local bag, slot = itemLocation:GetBagAndSlot();
                self:AddTooltipDoubleData(tooltip, item, "Bag", bag, "Slot", slot)

                local canTransmog, error = C_Item.CanItemTransmogAppearance(itemLocation)
                self:AddTooltipData(tooltip, item, "Can Item Transmog Appearance", tostring(canTransmog))
            end
        end

        if identifiedType ~= CaerdonItemType.BattlePet and identifiedType ~= CaerdonItemType.Quest and identifiedType ~= CaerdonItemType.Currency then
            GameTooltip_AddBlankLineToTooltip(tooltip);

            self:AddTooltipData(tooltip, item, "Item ID", item:GetItemID())
            self:AddTooltipDoubleData(tooltip, item, "Item Type", item:GetItemType(), "SubType", item:GetItemSubType())
            self:AddTooltipDoubleData(tooltip, item, "Item Type ID", item:GetItemTypeID(), "SubType ID",
                item:GetItemSubTypeID())
            self:AddTooltipData(tooltip, item, "Binding", item:GetBinding())

            GameTooltip_AddBlankLineToTooltip(tooltip);

            self:AddTooltipData(tooltip, item, "Expansion ID", item:GetExpansionID())
            self:AddTooltipData(tooltip, item, "Is Crafting Reagent", tostring(item:GetIsCraftingReagent()))
        end


        -- All data from here on out should come from the API
        -- TODO: Add additional option to show item link since it's so large?
        -- self:AddTooltipData(tooltip, item, "Item Link", gsub(item:GetItemLink(), "\124", "\124\124"))

        if identifiedType == CaerdonItemType.BattlePet or identifiedType == CaerdonItemType.CompanionPet then
            self:AddPetInfoToTooltip(tooltip, item)
        elseif identifiedType == CaerdonItemType.Equipment then
            self:AddTransmogInfoToTooltip(tooltip, item)
        end

        GameTooltip_CalculatePadding(tooltip)
    end

    if not item:IsItemEmpty() and not item:IsItemDataCached() then
        cancelFuncs[tooltip] = item:ContinueWithCancelOnItemLoad(continueLoad)
    else
        continueLoad()
    end
end

function TooltipMixin:AddPetInfoToTooltip(tooltip, item)
    local itemType = item:GetCaerdonItemType()

    if itemType ~= CaerdonItemType.BattlePet and itemType ~= CaerdonItemType.CompanionPet then
        return
    end

    local itemData = item:GetItemData()

    if itemType == CaerdonItemType.CompanionPet then
        GameTooltip_AddBlankLineToTooltip(tooltip);

        local petInfo = itemData:GetCompanionPetInfo()
        local speciesID = petInfo.speciesID
        self:AddTooltipData(tooltip, item, "Species ID", speciesID)
        self:AddTooltipData(tooltip, item, "Num Collected", petInfo.numCollected or 0)
        self:AddTooltipData(tooltip, item, "Pet Type", petInfo.petType)
        self:AddTooltipData(tooltip, item, "Source", petInfo.sourceText)
    elseif itemType == CaerdonItemType.BattlePet then
        local petInfo = itemData:GetBattlePetInfo()
        local speciesID = petInfo.speciesID
        self:AddTooltipData(tooltip, item, "Species ID", petInfo.speciesID)
        self:AddTooltipData(tooltip, item, "Num Collected", petInfo.numCollected or 0)
    end
end

function TooltipMixin:AddTransmogInfoToTooltip(tooltip, item)
    local itemData = item:GetItemData()
    local transmogInfo = itemData:GetTransmogInfo()

    self:AddTooltipData(tooltip, item, "Item Equip Location", item:GetEquipLocation())

    if item:GetSetID() then
        self:AddTooltipData(tooltip, item, "Item Set ID", item:GetSetID())
    end

    local equipmentSets = itemData:GetEquipmentSets()
    if equipmentSets then
        local setNames = equipmentSets[1]
        for setIndex = 2, #equipmentSets do
            setNames = setNames .. ", " .. equipmentSets[setIndex]
        end

        self:AddTooltipData(tooltip, item, "Equipment Sets", setNames)
    end

    if transmogInfo.isTransmog then
        self:AddTooltipData(tooltip, item, "Appearance ID", transmogInfo.appearanceID)
        self:AddTooltipData(tooltip, item, "Source ID", transmogInfo.sourceID)

        GameTooltip_AddBlankLineToTooltip(tooltip);

        self:AddTooltipData(tooltip, item, "Needs Item", transmogInfo.needsItem)
        self:AddTooltipData(tooltip, item, "Other Needs Item", transmogInfo.otherNeedsItem)
        self:AddTooltipData(tooltip, item, "Is Completionist Item", transmogInfo.isCompletionistItem)
        self:AddTooltipData(tooltip, item, "Matches Loot Spec", transmogInfo.matchesLootSpec)

        local requirementsColor = (transmogInfo.hasMetRequirements == false and RED_FONT_COLOR) or nil
        self:AddTooltipData(tooltip, item, "Has Met Requirements", transmogInfo.hasMetRequirements, requirementsColor)
        self:AddTooltipData(tooltip, item, "Item Min Level", item:GetMinLevel())
        self:AddTooltipData(tooltip, item, "Can Equip", transmogInfo.canEquip)

        local matchedSources = transmogInfo.forDebugUseOnly.matchedSources
        if matchedSources and #matchedSources > 0 then
            for k, v in pairs(matchedSources) do
                self:AddTooltipData(tooltip, item, "Matched Source", v.name)
            end
        else
            self:AddTooltipData(tooltip, item, "Matched Source", false)
        end

        local appearanceInfo = transmogInfo.forDebugUseOnly.appearanceInfo
        if appearanceInfo then
            GameTooltip_AddBlankLineToTooltip(tooltip);

            self:AddTooltipData(tooltip, item, "Appearance Collected", appearanceInfo.appearanceIsCollected)
            self:AddTooltipData(tooltip, item, "Source Collected", appearanceInfo.sourceIsCollected)
            self:AddTooltipData(tooltip, item, "Is Conditionally Known", appearanceInfo.sourceIsCollectedConditional)
            self:AddTooltipData(tooltip, item, "Is Permanently Known", appearanceInfo.sourceIsCollectedPermanent)
            self:AddTooltipData(tooltip, item, "Has Non-level Reqs", appearanceInfo.appearanceHasAnyNonLevelRequirements)
            self:AddTooltipData(tooltip, item, "Meets Non-level Reqs", appearanceInfo
                .appearanceMeetsNonLevelRequirements)
            self:AddTooltipData(tooltip, item, "Appearance Is Usable", appearanceInfo.appearanceIsUsable)
            self:AddTooltipData(tooltip, item, "Meets Condition", appearanceInfo.meetsTransmogPlayerCondition)
        else
        end
    end
end

Tooltip = CreateFromMixins(TooltipMixin)
-- For the counters, which time OnTooltipSetItem (CaerdonCounters.lua, Attach).
NS.Tooltip = Tooltip
Tooltip:OnLoad()
