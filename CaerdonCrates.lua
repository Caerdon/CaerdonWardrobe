-- Waylaid Crates (WoW Forever), and what fills them.
--
-- A Waylaid Crate is used with one bundle of goods out of a list of its own ("20 Wool Cloth,
-- 40 Silk Cloth or 20 Medium Leather": one of them fills it, and the game lets the player
-- click the pile to use). That makes it a sealed crate, which a quest that can be done again
-- takes, for reputation and a currency. So a crate is a quest's thing, and so is the bundle
-- that goes into it:
--   the crate          the quest icon, or once a whole bundle for it is owned the star with the
--                      quest icon as its small mark, as an item that starts a quest has it: one
--                      to act on (CaerdonItemMixin:GetCrateInfo, GetCaerdonStatus)
--   the bundle chosen  what the toon owns of it, up to what the crates take, is its quests'
--                      to keep as what a quest takes is: the piles that make the number up have
--                      the quest icon, a pile beyond it is judged as though there were no
--                      crate (CaerdonItemMixin:GetQuestItemInfo, CaerdonQuestPiles)
--
-- Which bundle (author decision):
--   - Every crate the toon owns takes one, and two crates of a kind take two, so the crates are
--     planned together: what one takes is gone for the next.
--   - A bundle the toon has whole comes first, and of several the cheapest at auction: the
--     dearer ones are better sold. Over all the crates the cheapest whole bundle is given out
--     first, then the next, until no crate that is left has one whole.
--   - A crate left without a whole bundle keeps the one that costs least to finish (what is
--     missing, at its auction price), and what the toon has of it. Its other bundles are not
--     kept: with every list held back, most cloth, ore and herbs would have the quest icon
--     for as long as a crate lies in the bags.
--   - Without a price (no auction addon, an item nobody listed) what a vendor pays stands in,
--     and without that the bundle the toon has the larger share of.
--   - What an item's quests in the log take comes off first. A quest takes that item and no
--     other, and a crate has a list to choose from, so the crates are planned with what those
--     quests leave: forty silk a quest takes sixty of is no bundle, and a hundred is one. Their
--     part is the count the quest module has for each of them, or where it has none the least
--     it knows of (one turn of a quest that can be done again); a quest that names no number
--     takes nothing off. It comes off whole, also where the toon has less than the quests
--     take: the silk is theirs until they have theirs. A quest not taken comes after the
--     crates: a crate is held now, and a quest may never be taken (ClaimOf).
--
-- What the toon owns is what the client counts in its bags and its bank (C_Item.GetItemCount,
-- which counts the bank while it is closed). The mailbox is not counted: a crate or a pile in
-- a mail is judged as a copy the toon does not hold, which has the quest icon while a crate
-- still lacks some of it.
--
-- Whether a crate is wanted at all is the quest module's word on the sealed crate it becomes
-- (CaerdonQuestItems:GetItemQuestInfo): not once every quest for that one is behind the toon
-- (a standing it is offered up to and that is reached), nor where the player's own options
-- keep its quests out. With no quest data loaded nothing says so, and the crate is wanted.
-- Nor where the toon has moved the faction the crates are handed in for to Inactive in the
-- reputation window (TRADE_FACTION): that is the player's word that this toon is not working
-- on it, and the crates and their goods are then judged as though there were no crates.
--
-- No data names what fills a crate: not the client's, and neither AllTheThings nor QuestieDB.
-- It is in the text of the crate's use spell alone, as amounts and item names in the client's
-- language. So the lists are written down here (CRATES), and held against the numbers in that
-- text where the client has it: a list whose amounts are not in the text, in their order, is
-- not gone by (a hotfix changed the crate), and the crate has the quest icon and no bundle.
--
-- A plan is made when a verdict first asks for one and kept until the next full refresh. When
-- the bags or the bank change it is made again, and where it comes out another way every icon
-- is drawn again; where it does not (cloth looted beyond a bundle that was whole) nothing is.
-- The same when the client answers for a quest the plan waited for (how many of the goods it
-- takes; OnQuestAnswered). A quest taken or handed in is a full refresh of the quest module's.

local ADDON_NAME, NS = ...

CaerdonCrates = {}

-- crate item -> { spell = its use spell, sealed = the item it becomes, bundles }
-- bundles: { { item, amount }, ... } in the order the spell's text lists them, each of the 30
-- as a WoW Forever client had its text (1.60.1.71346). A crate written down with none has the
-- quest icon and nothing more. No two lists name the same item, and the plan has no rule for
-- two kinds of crate after the same goods: a list added or changed is looked at for that.
-- The use spell is the item's ID and 998744 for every one of them.
local SPELL_OFFSET = 998744
local CRATES = {}
local function Crate(itemID, sealed, bundles)
    CRATES[itemID] = { spell = itemID + SPELL_OFFSET, sealed = sealed, bundles = bundles }
end

-- Gathered goods.
Crate(248682, 248765, { { 2447, 20 }, { 765, 20 }, { 2449, 10 }, { 785, 10 }, { 2450, 10 } }) -- Apprentice Herbs: Peacebloom, Silverleaf, Earthroot, Mageroyal, Briarthorn
Crate(248683, 248765, { { 2770, 20 }, { 2771, 20 } }) -- Apprentice Ore: Copper Ore, Tin Ore
Crate(248684, 248765, { { 2589, 40 }, { 2318, 20 } }) -- Apprentice Textiles: Linen Cloth, Light Leather
Crate(248685, 248765, { { 10940, 20 }, { 10939, 4 }, { 10978, 6 }, { 11084, 2 } }) -- Apprentice Curiosities: Strange Dust, Greater Magic Essence, Small Glimmering Shard, Large Glimmering Shard
Crate(248686, 248766, { { 3820, 10 }, { 2453, 10 }, { 3355, 10 }, { 3369, 10 }, { 3356, 10 } }) -- Journeyman Herbs: Stranglekelp, Bruiseweed, Wild Steelbloom, Grave Moss, Kingsblood
Crate(248687, 248766, { { 2775, 10 }, { 2772, 20 } }) -- Journeyman Ore: Silver Ore, Iron Ore
Crate(248688, 248766, { { 2592, 20 }, { 4306, 40 }, { 2319, 20 } }) -- Journeyman Textiles: Wool Cloth, Silk Cloth, Medium Leather
Crate(248689, 248766, { { 11083, 20 }, { 11082, 4 }, { 11138, 6 }, { 11139, 2 } }) -- Journeyman Curiosities: Soul Dust, Greater Astral Essence, Small Glowing Shard, Large Glowing Shard
Crate(248690, 248767, { { 3357, 20 }, { 3818, 10 }, { 3821, 10 }, { 3358, 10 } }) -- Earthly Expert Herbs: Liferoot, Fadeleaf, Goldthorn, Khadgar's Whisker
Crate(248691, 248767, { { 3819, 10 }, { 4625, 10 }, { 8831, 20 }, { 8836, 10 } }) -- Flowering Expert Herbs: Wintersbite, Firebloom, Purple Lotus, Arthas' Tears
Crate(248692, 248767, { { 2776, 10 }, { 3858, 20 } }) -- Expert Ore: Gold Ore, Mithril Ore
Crate(248693, 248767, { { 4338, 40 }, { 4234, 20 } }) -- Expert Textiles: Mageweave Cloth, Heavy Leather
Crate(248694, 248767, { { 11137, 20 }, { 11135, 4 }, { 11177, 6 }, { 11178, 2 } }) -- Expert Curiosities: Vision Dust, Greater Mystic Essence, Small Radiant Shard, Large Radiant Shard
Crate(248695, 248768, { { 13464, 10 }, { 8838, 20 }, { 8839, 10 }, { 8845, 10 }, { 8846, 10 } }) -- Earthly Artisan Herbs: Golden Sansam, Sungrass, Blindweed, Ghost Mushroom, Gromsblood
Crate(248696, 248768, { { 13463, 20 }, { 13465, 20 }, { 13466, 20 }, { 13467, 20 } }) -- Flowering Artisan Herbs: Dreamfoil, Mountain Silversage, Plaguebloom, Icecap
Crate(248697, 248768, { { 7911, 10 }, { 10620, 20 }, { 11370, 20 } }) -- Artisan Ore: Truesilver Ore, Thorium Ore, Dark Iron Ore
Crate(248698, 248768, { { 14047, 40 }, { 4304, 20 }, { 8170, 20 } }) -- Artisan Textiles: Runecloth, Thick Leather, Rugged Leather
Crate(248699, 248768, { { 11176, 20 }, { 11175, 4 }, { 14343, 6 }, { 14344, 2 } }) -- Artisan Curiosities: Dream Dust, Greater Nether Essence, Small Brilliant Shard, Large Brilliant Shard
-- The second list of crates, whose sealed crates are other items.
Crate(248702, 248770, { { 4231, 2 }, { 2996, 20 } }) -- Apprentice Fabrics: Cured Light Hide, Bolt of Linen Cloth
Crate(248703, 248770, { { 2840, 20 }, { 3576, 20 }, { 2841, 10 } }) -- Apprentice Ingots: Copper Bar, Tin Bar, Bronze Bar
Crate(248704, 248770, { { 4359, 16 }, { 4361, 16 }, { 4363, 4 } }) -- Apprentice Parts: Handful of Copper Bolts, Copper Tube, Copper Modulator
Crate(248705, 248771, { { 2997, 6 }, { 4305, 10 }, { 4233, 2 } }) -- Journeyman Fabrics: Bolt of Woolen Cloth, Bolt of Silk Cloth, Cured Medium Hide
Crate(248706, 248771, { { 2842, 10 }, { 3575, 20 } }) -- Journeyman Ingots: Silver Bar, Iron Bar
Crate(248707, 248771, { { 4371, 8 }, { 4375, 7 }, { 4382, 4 }, { 10558, 45 } }) -- Journeyman Parts: Bronze Tube, Whirring Bronze Gizmo, Bronze Framework, Gold Power Core
Crate(248708, 248772, { { 4339, 8 }, { 4236, 2 } }) -- Expert Fabrics: Bolt of Mageweave, Cured Heavy Hide
Crate(248709, 248772, { { 3860, 20 }, { 3859, 15 }, { 3577, 10 } }) -- Expert Ingots: Mithril Bar, Steel Bar, Gold Bar
Crate(248710, 248772, { { 4387, 8 }, { 10559, 5 }, { 10560, 12 }, { 10561, 5 } }) -- Expert Parts: Iron Strut, Mithril Tube, Unstable Trigger, Mithril Casing
Crate(248711, 248773, { { 14048, 8 }, { 8172, 2 } }) -- Artisan Fabrics: Bolt of Runecloth, Cured Thick Hide
Crate(248712, 248773, { { 11371, 2 }, { 6037, 10 }, { 12359, 20 } }) -- Artisan Ingots: Dark Iron Bar, Truesilver Bar, Thorium Bar
Crate(248713, 248773, { { 15994, 5 }, { 18631, 5 }, { 16000, 2 } }) -- Artisan Parts: Thorium Widget, Truesilver Transformer, Thorium Tube

-- The faction a toon's sealed crates are handed in for: Azeroth Commerce Authority, Durotar
-- Supply and Logistics. Written down here: neither source of quest data names a faction for
-- "A Sealed Crate" (AllTheThings has the two on "Crate Return" alone, as the standing it is
-- offered up to; QuestieDB has them as what the Craftsman's Writs give reputation with).
local TRADE_FACTION = { Alliance = 2586, Horde = 2587 }

-- The plan as it stands, nil until a verdict asks since the last full refresh.
local plan
-- Items whose data the client was asked for, so that a price can be read: itemID -> true.
local pendingItems = {}
-- For the export.
local history = { builds = 0, refreshes = 0, lastChange = nil }

local eventFrame = CreateFrame("Frame")

-- Whether this client has the crates: the item IDs are WoW Forever's, and another client may
-- have other items under them. Asked of the client's own item table, which answers at once and
-- for an item never seen: one crate's class, subclass and icon, as a WoW Forever client has
-- them (1.60.1.71346: Consumable, Other, 236994). Asked once a plan and not kept for the
-- session: a recorded verdict has to hold the answer (the test addon's recorder empties the
-- plan as a refresh does).
local PROBE_CRATE, PROBE_ICON = 248688, 236994
function CaerdonCrates:IsAvailable()
    local itemID, _, _, _, icon, classID, subclassID = C_Item.GetItemInfoInstant(PROBE_CRATE)
    return itemID == PROBE_CRATE and icon == PROBE_ICON and classID == Enum.ItemClass.Consumable and subclassID == 8
end

-- The player's side of it: the quest icon and the crates switched on.
local function Enabled()
    local icon = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    return icon ~= nil and icon.ShowQuestItems == true and icon.ShowCrates ~= false
end

-- What the toon owns of an item: its bags and its bank, the reagent bank and the account's.
local function Owned(itemID)
    local count = C_Item.GetItemCount(itemID, true, false, true, true)
    return type(count) == "number" and count > 0 and count or 0
end

-- The amounts in a use spell's text, in their order. The text has colour codes, one of which
-- ends in a digit ("|cnIQ1:").
local function AmountsIn(text)
    text = text:gsub("|cn[^:|]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local amounts = {}
    for digits in text:gmatch("%d+") do
        amounts[#amounts + 1] = tonumber(digits)
    end
    return amounts
end

-- Whether the crate's list is the one its use spell's text has: true, false, or nil while the
-- client has no text for the spell. The list's amounts are in the text in their order; other
-- numbers may stand between them (an item's name with one in it).
local function ListHolds(crate)
    local text = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(crate.spell) or nil
    if type(text) ~= "string" or text == "" then
        return nil, nil
    end
    local amounts = AmountsIn(text)
    local at = 1
    for _, bundle in ipairs(crate.bundles) do
        while at <= #amounts and amounts[at] ~= bundle[2] do
            at = at + 1
        end
        if at > #amounts then
            return false, text
        end
        at = at + 1
    end
    return true, text
end

-- What one of an item is worth: its auction price where a source has one recent enough, or
-- else what a vendor pays. nil where neither is known. Second value: which of the two.
local function WorthOf(itemID, built)
    local name, _, _, _, _, _, _, _, _, _, vendorPrice = C_Item.GetItemInfo(itemID)
    if not name then
        -- Asked for, and the plan is made again when it is there.
        if not pendingItems[itemID] then
            pendingItems[itemID] = true
            eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
            if C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(itemID)
            end
        end
        built.waiting = true
        return nil, nil
    end
    local price = CaerdonAuctionValue and CaerdonAuctionValue.GetUnitPrice and CaerdonAuctionValue:GetUnitPrice(itemID)
    if type(price) == "number" and price > 0 then
        return price, "auction"
    end
    if type(vendorPrice) == "number" and vendorPrice > 0 then
        return vendorPrice, "vendor"
    end
    return nil, nil
end

-- Whether the crates that become a sealed crate are wanted, and why not: the quest module's
-- word on that item, asked once a plan.
local function IsWanted(built, sealed)
    local known = built.wanted[sealed]
    if known then
        return known.wanted, known.why
    end
    local wanted, why = true, "no quest is known for the sealed crate"
    local factionID = TRADE_FACTION[UnitFactionGroup and UnitFactionGroup("player") or ""]
    local inactive = factionID ~= nil and CaerdonQuestItems ~= nil and CaerdonQuestItems.IsFactionInactive ~= nil and
        CaerdonQuestItems:IsFactionInactive(factionID) == true
    local info = not inactive and CaerdonQuestItems and CaerdonQuestItems.GetItemQuestInfo and
        CaerdonQuestItems:GetItemQuestInfo(sealed, C_Item.GetItemNameByID and C_Item.GetItemNameByID(sealed) or nil)
    if inactive then
        wanted, why = false, "the faction the crates are handed in for is set to inactive in the reputation window"
    elseif info then
        if info.isOver and not info.repeatableLeft then
            wanted, why = false, "every quest for the sealed crate is behind the toon"
        elseif info.keptOutByOptions then
            wanted, why = false, "the player's options keep the sealed crate's quests out"
        else
            why = "a quest for the sealed crate is not behind the toon"
        end
    end
    built.wanted[sealed] = { wanted = wanted, why = why }
    return wanted, why
end

-- What an item's quests in the log take of what the toon owns, before any crate plans with it:
-- the quest module's word on the item itself, its quests' entries (the crates' own need is
-- added to it later, on the item's side: CaerdonItemMixin:GetQuestItemInfo). Asked once a plan.
-- A quest not taken comes after the crates (author decision): a crate in the bags is there
-- now, and rare goods (shards, essences) are taken by many quests the toon may never take,
-- which would keep those crates from a bundle for good. Their piles keep the quest icon all
-- the same, as what the item's quests take all told is added up on the item's side.
--   amount  what comes off: the number the quests in the log take, or the least known, up to
--           what is owned
--   need    that number; known: whether it is their whole number
-- A quest in the log the client has not answered for is noted, and the plan is made again
-- when it has.
local function ClaimOf(built, itemID, owned)
    local claim = built.claims[itemID]
    if claim then
        return claim
    end
    claim = { amount = 0, need = 0, known = true }
    local info = CaerdonQuestItems and CaerdonQuestItems.GetItemQuestInfo and
        CaerdonQuestItems:GetItemQuestInfo(itemID, C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID) or nil)
    if info and info.hasQuestValue then
        for _, entry in ipairs(info.quests or {}) do
            if entry.counts and entry.isActive then
                if entry.countPending then
                    built.waitingQuests[entry.questID] = true
                end
                local count = entry.count
                if not count or entry.takesForEver then
                    claim.known = false
                end
                claim.need = claim.need + (count or entry.countAtLeast or 0)
            end
        end
        claim.amount = math.min(owned, claim.need)
    end
    built.claims[itemID] = claim
    return claim
end

-- A crate kind as the plan has it, before any bundle is given out.
--   copies: how many the toon owns; wanted, why
--   listHolds: ListHolds' word; planned: wanted, with a list that is not known to be wrong
--   bundles: { item, amount, owned, claimed (what the item's quests take of that first), free
--              (what that leaves for the crates), worth, worthFrom, value (of the whole
--              bundle), crates (how many of the copies take it), take (what they take of what
--              is free), missing (what they lack) }
--   fillable: how many of the copies have a whole bundle
local function NewKind(built, crateID, copies, stock)
    local crate = CRATES[crateID]
    local kind = { crateID = crateID, sealed = crate.sealed, spell = crate.spell, copies = copies, fillable = 0,
        bundles = {} }
    kind.wanted, kind.why = IsWanted(built, crate.sealed)
    if crate.bundles then
        kind.listHolds, kind.text = ListHolds(crate)
        for index, bundle in ipairs(crate.bundles) do
            local itemID, amount = bundle[1], bundle[2]
            if stock[itemID] == nil then
                stock[itemID] = Owned(itemID)
            end
            local worth, worthFrom = WorthOf(itemID, built)
            local claim = ClaimOf(built, itemID, stock[itemID])
            kind.bundles[index] = { item = itemID, amount = amount, owned = stock[itemID], claimed = claim.amount,
                free = stock[itemID] - claim.amount, worth = worth, worthFrom = worthFrom,
                value = worth and worth * amount or nil, crates = 0, take = 0, missing = 0 }
        end
    end
    kind.planned = kind.wanted and #kind.bundles > 0 and kind.listHolds ~= false
    return kind
end

local function Give(kind, index, left, materials)
    local bundle = kind.bundles[index]
    local take = math.min(left[bundle.item], bundle.amount)
    left[bundle.item] = left[bundle.item] - take
    bundle.crates = bundle.crates + 1
    bundle.take = bundle.take + take
    bundle.missing = bundle.missing + (bundle.amount - take)
    if take == bundle.amount then
        kind.fillable = kind.fillable + 1
    end
    local material = materials[bundle.item]
    if not material then
        material = { reserved = 0, short = 0, by = {} }
        materials[bundle.item] = material
    end
    material.reserved = material.reserved + take
    material.short = material.short + (bundle.amount - take)
    local by = material.by[kind.crateID]
    if not by then
        by = { crateID = kind.crateID, amount = bundle.amount, crates = 0, take = 0, missing = 0 }
        material.by[kind.crateID] = by
    end
    by.crates = by.crates + 1
    by.take = by.take + take
    by.missing = by.missing + (bundle.amount - take)
end

local function Build()
    history.builds = history.builds + 1
    local built = { kinds = {}, materials = {}, wanted = {}, stock = {}, claims = {}, waitingQuests = {},
        enabled = Enabled() and CaerdonCrates:IsAvailable() }
    if not built.enabled then
        built.signature = "off"
        return built
    end

    local held = {}
    for crateID in pairs(CRATES) do
        local copies = Owned(crateID)
        if copies > 0 then
            local kind = NewKind(built, crateID, copies, built.stock)
            built.kinds[crateID] = kind
            held[#held + 1] = kind
        end
    end
    table.sort(held, function(left, right)
        return left.crateID < right.crateID
    end)

    -- What the crates are planned with: what is owned, less what the item's quests take.
    local left = {}
    for itemID, count in pairs(built.stock) do
        local claim = built.claims[itemID]
        left[itemID] = count - (claim and claim.amount or 0)
    end
    local open = {}
    for _, kind in ipairs(held) do
        open[kind] = kind.planned and kind.copies or 0
    end

    -- The whole bundles, the cheapest first over all the crates. One with no worth known comes
    -- after every one with it.
    while true do
        local bestKind, bestIndex, bestValue
        for _, kind in ipairs(held) do
            if open[kind] > 0 then
                for index, bundle in ipairs(kind.bundles) do
                    if left[bundle.item] >= bundle.amount then
                        local value = bundle.value or math.huge
                        if bestValue == nil or value < bestValue then
                            bestKind, bestIndex, bestValue = kind, index, value
                        end
                    end
                end
            end
        end
        if not bestKind then
            break
        end
        Give(bestKind, bestIndex, left, built.materials)
        open[bestKind] = open[bestKind] - 1
    end

    -- The crates left: the bundle that costs least to finish; with no worth to say so, the one
    -- the toon has the larger share of.
    for _, kind in ipairs(held) do
        while open[kind] > 0 do
            local bestIndex, bestCost, bestShare
            for index, bundle in ipairs(kind.bundles) do
                local have = math.min(left[bundle.item], bundle.amount)
                local cost = bundle.worth and bundle.worth * (bundle.amount - have) or math.huge
                local share = have / bundle.amount
                if bestIndex == nil or cost < bestCost or (cost == bestCost and share > bestShare) then
                    bestIndex, bestCost, bestShare = index, cost, share
                end
            end
            Give(kind, bestIndex, left, built.materials)
            open[kind] = open[kind] - 1
        end
    end

    local parts = {}
    for _, kind in ipairs(held) do
        local chosen = {}
        for index, bundle in ipairs(kind.bundles) do
            if bundle.crates > 0 then
                chosen[#chosen + 1] = string.format("%d=%d/%d", index, bundle.crates, bundle.take)
            end
        end
        parts[#parts + 1] = string.format("%d:%d:%s:%s:%d:%s", kind.crateID, kind.copies, tostring(kind.wanted),
            tostring(kind.listHolds), kind.fillable, table.concat(chosen, ","))
    end
    built.signature = table.concat(parts, ";")
    return built
end

local function EnsurePlan()
    if not plan then
        plan = Build()
    end
    return plan
end

function CaerdonCrates:IsCrate(itemID)
    return CRATES[itemID] ~= nil
end

-- A Waylaid Crate as the plan has it (NewKind's fields), nil for any other item and with the
-- quest icon or the crates switched off. A kind the toon owns none of is answered too, with
-- no bundle given out: a copy on an auction or in a mail.
function CaerdonCrates:GetCrateInfo(itemID)
    if not CRATES[itemID] or not Enabled() then
        return nil
    end
    local current = EnsurePlan()
    if not current.enabled then
        return nil
    end
    local kind = current.kinds[itemID]
    if not kind then
        kind = NewKind(current, itemID, 0, current.stock)
        kind.planned = false
        current.kinds[itemID] = kind
    end
    return kind
end

-- What the crates take of an item, nil for one no crate's chosen bundle is of:
--   reserved  how many of what the toon owns the crates take
--   short     how many they lack
--   by        crate item -> { crateID, amount (a bundle), crates (how many take it), take, missing }
function CaerdonCrates:GetMaterialInfo(itemID)
    if not Enabled() then
        return nil
    end
    local current = EnsurePlan()
    return current.enabled and current.materials[itemID] or nil
end

-- For the status cache's key: "|y" for a copy that lies in no slot of the toon's and is
-- judged another way than one that does:
--   a crate of a kind whose copies in the bags have a whole bundle (the star is theirs)
--   what the crates take, where they lack none of it (a copy elsewhere is not wanted)
function CaerdonCrates:KeyPart(itemID, inSlot)
    if inSlot or not itemID or not Enabled() then
        return nil
    end
    local current = EnsurePlan()
    if not current.enabled then
        return nil
    end
    if CRATES[itemID] then
        local kind = current.kinds[itemID]
        return kind and kind.copies > 0 and kind.fillable > 0 and "|y" or nil
    end
    local material = current.materials[itemID]
    return material and material.short == 0 and "|y" or nil
end

-- A full refresh has thrown every verdict away (CaerdonWardrobe:RefreshItems), and the plan
-- goes with them: the next verdict that asks makes it from what is owned then.
function CaerdonCrates:InvalidateCaches()
    plan = nil
end

-- The bags or the bank changed, or an item's data came that a price waited for: the plan is
-- made again, and where it is not the one the icons were drawn from they are drawn again.
-- A method, so that the counters can time it (CaerdonCounters.lua, Attach).
function CaerdonCrates:OnStockChanged()
    if not plan then
        return
    end
    local now = Build()
    if now.signature == plan.signature then
        plan = now
        return
    end
    history.refreshes = history.refreshes + 1
    history.lastChange = string.format("\"%s\" became \"%s\"", plan.signature, now.signature)
    plan = nil
    if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
        CaerdonWardrobe:RefreshItems("crates", "what the Waylaid Crates take is not what it was")
    end
end

-- The client has answered for a quest (CaerdonQuestClient.lua, before the buttons that waited
-- for it are asked again): where the plan was made without the answer, it is made again as
-- for a change in the bags, at once.
function CaerdonCrates:OnQuestAnswered(questID)
    if plan and plan.waitingQuests and plan.waitingQuests[questID] then
        self:OnStockChanged()
    end
end

-- For the Debug Frame export: the module's state, and the crate or the crates' goods an item
-- is. Reads the plan as it stands and makes none.
function CaerdonCrates:GetDebugState(itemID)
    local state = { enabled = Enabled(), planned = plan ~= nil, builds = history.builds,
        refreshes = history.refreshes, lastChange = history.lastChange, kinds = {} }
    for crateID, crate in pairs(CRATES) do
        state.known = (state.known or 0) + 1
        if crate.bundles then
            state.listed = (state.listed or 0) + 1
        end
    end
    if plan then
        state.waiting = plan.waiting == true
        state.waitingQuests = {}
        for questID in pairs(plan.waitingQuests or {}) do
            state.waitingQuests[#state.waitingQuests + 1] = questID
        end
        table.sort(state.waitingQuests)
        state.claim = itemID and plan.claims and plan.claims[itemID] or nil
        for _, kind in pairs(plan.kinds) do
            if kind.copies > 0 then
                state.kinds[#state.kinds + 1] = kind
            end
        end
        table.sort(state.kinds, function(left, right)
            return left.crateID < right.crateID
        end)
        state.crate = itemID and plan.kinds[itemID] or nil
        state.material = itemID and plan.materials[itemID] or nil
    end
    state.isCrate = itemID ~= nil and CRATES[itemID] ~= nil
    return state
end

local changed = false
local function OnChange()
    if changed then
        return
    end
    -- Once for a frame's changes, and after the client has its counts.
    changed = true
    C_Timer.After(0, function()
        changed = false
        CaerdonCrates:OnStockChanged()
    end)
end

eventFrame:SetScript("OnEvent", function(self, event, itemID)
    if event == "GET_ITEM_INFO_RECEIVED" then
        if not pendingItems[itemID] then
            return
        end
        pendingItems[itemID] = nil
        if not next(pendingItems) then
            self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        end
    end
    OnChange()
end)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED" }) do
    pcall(eventFrame.RegisterEvent, eventFrame, event)
end
