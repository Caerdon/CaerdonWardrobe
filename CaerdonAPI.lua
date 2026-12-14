local CaerdonAPIMixin = {}
CaerdonAPI = {}

local function SafeCallMethod(target, method, ...)
    if not target then
        return
    end

    local func = target[method]
    if type(func) ~= "function" then
        return
    end

    local ok, result, extra = pcall(func, target, ...)
    if ok then
        return result, extra
    end
end

local function IsItemLink(link)
    return type(link) == "string" and link ~= "" and link:find("item:")
end

local function GetItemIDFromLink(link)
    if not IsItemLink(link) then
        return
    end

    local itemID = tonumber(link:match("item:(%d+)"))
    if itemID and itemID > 0 then
        return itemID
    end
end

local function ExtractItemLocationBagAndSlot(itemLocation)
    if not itemLocation then
        return
    end

    if type(itemLocation.GetBagAndSlot) == "function" then
        local ok, bag, slot = pcall(itemLocation.GetBagAndSlot, itemLocation)
        if ok and bag ~= nil and slot ~= nil then
            return bag, slot
        end
    end
end

local function ExtractBagAndSlot(frame)
    if not frame then
        return
    end

    local originalFrame = frame
    local bag = frame.bagID or frame.bagId or frame.BagID or frame.BagId or frame.bag or frame.Bag
    local slot = frame.slot or frame.slotID or frame.slotId or frame.Slot or frame.SlotID or frame.slotIndex or frame.SlotIndex

    local function tryContainer(container)
        if type(container) ~= "table" then
            return
        end

        if bag == nil then
            local containerBag = container.bagID or container.bagId or container.BagID or container.BagId or container.bag or container.Bag or container.bagIndex or container.BagIndex
            if type(containerBag) == "number" then
                bag = containerBag
            else
                local value = SafeCallMethod(container, "GetBagID") or SafeCallMethod(container, "GetBag") or SafeCallMethod(container, "GetBagIndex")
                if type(value) == "number" then
                    bag = value
                end
            end
        end

        if slot == nil then
            local containerSlot = container.slot or container.slotID or container.slotId or container.Slot or container.SlotID or container.slotIndex or container.SlotIndex or container.index or container.itemIndex or container.itemSlot
            if type(containerSlot) == "number" then
                slot = containerSlot
            else
                local value = SafeCallMethod(container, "GetSlotIndex") or SafeCallMethod(container, "GetID") or SafeCallMethod(container, "GetSlot")
                if type(value) == "number" then
                    slot = value
                end
            end
        end

        if (bag == nil or slot == nil) and type(container.GetBagAndSlot) == "function" then
            local ok, containerBag, containerSlot = pcall(container.GetBagAndSlot, container)
            if ok then
                if bag == nil and type(containerBag) == "number" then
                    bag = containerBag
                end
                if slot == nil and type(containerSlot) == "number" then
                    slot = containerSlot
                end
            end
        end

        if bag ~= nil and slot ~= nil then
            return
        end

        local itemLocation = container.itemLocation
        if not itemLocation then
            itemLocation = SafeCallMethod(container, "GetItemLocation")
        end
        if itemLocation then
            local bagFromLocation, slotFromLocation = ExtractItemLocationBagAndSlot(itemLocation)
            if bag == nil and type(bagFromLocation) == "number" then
                bag = bagFromLocation
            end
            if slot == nil and type(slotFromLocation) == "number" then
                slot = slotFromLocation
            end
        end
    end

    if type(bag) ~= "number" then
        bag = nil
    end
    if type(slot) ~= "number" then
        slot = nil
    end

    if bag == nil or slot == nil then
        tryContainer(frame.elementData)
        tryContainer(frame.data)
        tryContainer(frame.info)
        tryContainer(frame.result)
    end

    if not bag then
        bag = SafeCallMethod(frame, "GetBagID") or SafeCallMethod(frame, "GetBag")
    end

    if not slot then
        slot = SafeCallMethod(frame, "GetSlotIndex")
    end

    if not slot then
        local id = SafeCallMethod(frame, "GetID")
        if type(id) == "number" then
            slot = id
        end
    end

    if bag ~= nil and slot ~= nil then
        return bag, slot
    end

    local location = frame.itemLocation
    if not location then
        location = SafeCallMethod(frame, "GetItemLocation")
    end

    if location and type(location.IsBagAndSlot) == "function" and location:IsBagAndSlot() then
        local bagFromLocation, slotFromLocation = ExtractItemLocationBagAndSlot(location)
        if bagFromLocation ~= nil and slotFromLocation ~= nil then
            return bagFromLocation, slotFromLocation
        end
    end

    if location then
        local bagFromLocation, slotFromLocation = ExtractItemLocationBagAndSlot(location)
        if bagFromLocation ~= nil and slotFromLocation ~= nil then
            return bagFromLocation, slotFromLocation
        end
    end

    if bag == nil and originalFrame and type(originalFrame.GetParent) == "function" then
        local parent = originalFrame:GetParent()
        local depth = 0
        while parent and depth < 3 do
            local parentBag = parent.bagID or parent.bagId or parent.BagID or parent.BagId or parent.bag or parent.Bag
            if type(parentBag) == "number" then
                bag = parentBag
                break
            end

            local parentID = SafeCallMethod(parent, "GetID")
            if type(parentID) == "number" then
                local name = type(parent.GetName) == "function" and parent:GetName() or ""
                if name and type(name) == "string" and name:find("ContainerFrame") then
                    bag = parentID - 1
                    break
                elseif name and type(name) == "string" and name:find("BankFrame") then
                    bag = parentID
                    break
                elseif name and type(name) == "string" and name:find("ReagentBankFrame") then
                    bag = parentID
                    break
                end
            end

            parent = SafeCallMethod(parent, "GetParent")
            depth = depth + 1
        end
    end

    if type(bag) == "number" and type(slot) == "number" then
        return bag, slot
    end

    if type(bag) == "number" then
        return bag, nil
    end

    if type(slot) == "number" then
        return nil, slot
    end
end

local function ExtractItemLinkFromFrame(frame)
    if not frame then
        return
    end

    if IsItemLink(frame.caerdonDebugItemLink) then
        return frame.caerdonDebugItemLink
    end

    local _, link = SafeCallMethod(frame, "GetItem")
    if IsItemLink(link) then
        return link
    end

    link = SafeCallMethod(frame, "GetItemLink")
    if IsItemLink(link) then
        return link
    end

    link = SafeCallMethod(frame, "GetHyperlink")
    if IsItemLink(link) then
        return link
    end

    local directFields = { "itemLink", "hyperlink", "link" }
    for _, field in ipairs(directFields) do
        if IsItemLink(frame[field]) then
            return frame[field]
        end
    end

    local containers = { frame.result, frame.info, frame.data, frame.elementData }
    for _, container in ipairs(containers) do
        if type(container) == "table" then
            if IsItemLink(container.caerdonDebugItemLink) then
                return container.caerdonDebugItemLink
            end
            for _, field in ipairs(directFields) do
                if IsItemLink(container[field]) then
                    return container[field]
                end
                if field == "result" and type(container[field]) == "table" then
                    local link = ExtractItemLinkFromFrame(container[field])
                    if IsItemLink(link) then
                        return link
                    end
                end
            end
        end
    end

    if type(frame.item) == "table" then
        local itemLink = SafeCallMethod(frame.item, "GetItemLink")
        if IsItemLink(itemLink) then
            return itemLink
        end
    end
end

local function ExtractItemIDFromFrame(frame)
    if not frame then
        return
    end

    if type(frame.caerdonDebugItemID) == "number" and frame.caerdonDebugItemID > 0 then
        return frame.caerdonDebugItemID
    end

    local idFields = { "itemID", "itemId", "ItemID", "itemid" }
    for _, field in ipairs(idFields) do
        local value = frame[field]
        if type(value) == "number" and value > 0 then
            return value
        end
    end

    local containers = { frame.result, frame.info, frame.data, frame.elementData }
    for _, container in ipairs(containers) do
        if type(container) == "table" then
            if type(container.caerdonDebugItemID) == "number" and container.caerdonDebugItemID > 0 then
                return container.caerdonDebugItemID
            end
            for _, field in ipairs(idFields) do
                local value = container[field]
                if type(value) == "number" and value > 0 then
                    return value
                end
            end
            if type(container.result) == "table" then
                local nestedID = ExtractItemIDFromFrame(container.result)
                if type(nestedID) == "number" and nestedID > 0 then
                    return nestedID
                end
            end
        end
    end

    if type(frame.item) == "table" then
        local itemID = SafeCallMethod(frame.item, "GetItemID")
        if type(itemID) == "number" and itemID > 0 then
            return itemID
        end

        local itemLink = SafeCallMethod(frame.item, "GetItemLink")
        local itemIDFromLink = GetItemIDFromLink(itemLink)
        if itemIDFromLink then
            return itemIDFromLink
        end
    end

    local frameItemID = SafeCallMethod(frame, "GetItemID")
    if type(frameItemID) == "number" and frameItemID > 0 then
        return frameItemID
    end
end

local function ExtractTransmogSourceID(frame)
    if not frame then
        return
    end

    local sourceFields = { "itemModifiedAppearanceID", "secondaryAppearanceID", "transmogID", "itemSourceID" }
    if type(frame.caerdonDebugTransmogID) == "number" and frame.caerdonDebugTransmogID > 0 then
        return frame.caerdonDebugTransmogID
    end
    if type(frame.transmogID) == "number" and frame.transmogID > 0 then
        return frame.transmogID
    end
    for _, field in ipairs(sourceFields) do
        local value = frame[field]
        if type(value) == "number" and value > 0 then
            return value
        end
    end

    if type(frame.elementData) == "table" then
        if type(frame.elementData.caerdonDebugTransmogID) == "number" and frame.elementData.caerdonDebugTransmogID > 0 then
            return frame.elementData.caerdonDebugTransmogID
        end
        if type(frame.elementData.transmogID) == "number" and frame.elementData.transmogID > 0 then
            return frame.elementData.transmogID
        end
        for _, field in ipairs(sourceFields) do
            local value = frame.elementData[field]
            if type(value) == "number" and value > 0 then
                return value
            end
        end
    end
end

local function GetTooltipFrames(focus)
    local frames = {}

    if not focus then
        local foci = GetMouseFoci()
        if foci and #foci > 0 then
            focus = foci[1]
        end
    end

    -- No name in this list may be missing in a client: a nil ends the list for ipairs, and
    -- with two names neither client has in it, it used to end before GameTooltip.
    local tooltipCandidates = {
        ItemRefTooltip,
        ItemRefShoppingTooltip1,
        ItemRefShoppingTooltip2,
        GameTooltip,
        ShoppingTooltip1,
        ShoppingTooltip2,
    }

    local tooltipLookup = {}
    for _, tooltip in ipairs(tooltipCandidates) do
        if tooltip then
            tooltipLookup[tooltip] = true
        end
    end

    if focus then
        table.insert(frames, { frame = focus, isTooltip = tooltipLookup[focus] == true })
    end

    for _, tooltip in ipairs(tooltipCandidates) do
        if tooltip then
            table.insert(frames, { frame = tooltip, isTooltip = true })
        end
    end

    return frames
end

local function CopyTooltipContext(context)
    if not context then
        return
    end

    local copy = {}
    for k, v in pairs(context) do
        copy[k] = v
    end
    return copy
end

local function HasContextData(context)
    if not context then
        return false
    end

    if context.itemLink then
        return true
    end

    if type(context.itemID) == "number" and context.itemID > 0 then
        return true
    end

    if context.transmogSourceID then
        return true
    end

    if context.bag ~= nil and context.slot ~= nil then
        return true
    end

    return false
end

-- WoW Forever ships as the "Camelot" game type: a mainline-family client (12.x UI
-- architecture, secrets, modern Collections/Auction/Professions frames) running
-- classic-era content. It reports WOW_PROJECT_ID 18 and interface 16001.
local WOW_PROJECT_FOREVER_ID = WOW_PROJECT_CAMELOT or 18

-- Whether a sale to a vendor teaches a piece's look, whatever the toon's class. A rule of
-- the game server's that no API tells: seen on WoW Forever (notes: Transmog on Forever), and
-- taken for true nowhere else.
function CaerdonAPIMixin:IsLookLearnedBySale()
    return self:IsForeverClient()
end

function CaerdonAPIMixin:IsForeverClient()
    if WOW_PROJECT_ID == WOW_PROJECT_FOREVER_ID then
        return true
    end

    -- Pre-70170 Forever builds reported WOW_PROJECT_MAINLINE; fall back to the
    -- interface version range Blizzard reserves for Forever.
    local tocVersion = select(4, GetBuildInfo())
    return type(tocVersion) == "number" and tocVersion >= 16000 and tocVersion < 20000
end

-- The realm a toon's saved data is filed under, with the toon's name (CaerdonRecipeData,
-- CaerdonProfessionData, CaerdonRefreshData: [realm][toon]). The realm's name where the client
-- gives it. WoW Forever stopped giving it (GetRealmName is an empty text there since a hotfix
-- of November 2026): everything was then filed under "", every toon's records began again
-- (its recorded recipes, its standings, the gear set it last put on), and all of an
-- account's toons there were one realm. So where there is no name the realm is the server
-- number in the toon's GUID ("Player-6928-..."), as "server 6928".
--
-- The first time a toon is filed under such a key, what was saved for it before is taken
-- over (TakeOverRealmData), so that nothing has to be recorded again.
-- Returns the key and where it is from; nil while the client has neither a name nor a GUID.
local REALM_TABLES = { "CaerdonProfessionData", "CaerdonRecipeData", "CaerdonRefreshData" }
local SERVER_KEY = "^server %d+$"
local realmKey, realmKeyFrom, realmTakeOver

-- What `into` lacks is taken from `from`: a field it has not, and within a field that is a
-- table in both, each entry it has not. So of two records of one toon the newer keeps what it
-- says and the older adds what the newer does not have: a profession recorded before and not
-- opened since, a recipe known, a faction's standing, the gear set last put on.
local function FillFrom(into, from)
    for field, value in pairs(from) do
        local mine = into[field]
        if mine == nil then
            into[field] = value
        elseif type(mine) == "table" and type(value) == "table" then
            for entry, old in pairs(value) do
                if mine[entry] == nil then
                    mine[entry] = old
                end
            end
        end
    end
end

-- A toon's record goes under `key`: as it is where there is none, else filling what is missing.
local function Adopt(saved, key, toon, record)
    local mine = saved[key]
    if type(mine) ~= "table" then
        mine = {}
        saved[key] = mine
    end
    if type(mine[toon]) == "table" then
        FillFrom(mine[toon], record)
    else
        mine[toon] = record
    end
end

-- What was saved before the realm had this key, taken over into it. Two places hold it:
--   The key "", where everything was filed while the realm had no name: this toon's record
--   there alone, since the other toons under it may be another server's (each takes its own
--   when it is played).
--   The realm's old name. Which name that was is not known, so it is the one old key that
--   holds a toon of this toon's name, where exactly one does: that key is then this server's,
--   and every toon under it comes along, so that what the toon's other toons can use is
--   known at once and not after each has been played. With none or several nothing is taken:
--   a toon that is new, or a name the account has on two realms.
-- A toon that has a record in more than one of them has them made one (FillFrom), and what
-- is newer wins where both say something: the record under the new key, then the one under
-- "", then the old realm's.
-- Not safe against one case: a toon made since, with the name of an older toon on another
-- realm that is the only one of that name in the saved data. That realm's records are then
-- taken for this server's.
-- toon: the name the old records are under, which is the first; full: what the toon is filed
-- under now where that is more (both names), for what was filed under "" since.
local function TakeOverRealmData(key, toon, full)
    local report = { toons = 0, fromEmpty = false, candidates = 0 }
    local oldKeys = {}
    for _, name in ipairs(REALM_TABLES) do
        local saved = _G[name]
        for realm, toons in pairs(type(saved) == "table" and saved or {}) do
            if type(realm) == "string" and realm ~= "" and realm ~= key and not realm:find(SERVER_KEY) and
                type(toons) == "table" and type(toons[toon]) == "table" and not oldKeys[realm] then
                oldKeys[realm] = true
                report.candidates = report.candidates + 1
            end
        end
    end
    local old = report.candidates == 1 and next(oldKeys) or nil
    report.from = old
    for _, name in ipairs(REALM_TABLES) do
        local saved = _G[name]
        if type(saved) == "table" then
            local unnamed = saved[""]
            if type(unnamed) == "table" and type(unnamed[toon]) == "table" then
                Adopt(saved, key, toon, unnamed[toon])
                unnamed[toon] = nil
                if next(unnamed) == nil then
                    saved[""] = nil
                end
                report.fromEmpty = true
            end
            if full and full ~= toon and type(saved[""]) == "table" and type(saved[""][full]) == "table" then
                Adopt(saved, key, full, saved[""][full])
                saved[""][full] = nil
                if next(saved[""]) == nil then
                    saved[""] = nil
                end
                report.fromEmpty = true
            end
            local before = old and saved[old]
            if type(before) == "table" then
                local counted = {}
                for otherToon, record in pairs(before) do
                    if type(record) == "table" then
                        Adopt(saved, key, otherToon, record)
                        counted[#counted + 1] = otherToon
                    end
                end
                for _, otherToon in ipairs(counted) do
                    before[otherToon] = nil
                end
                report.toons = math.max(report.toons, #counted)
                if next(before) == nil then
                    saved[old] = nil
                end
            end
        end
    end
    return report
end

function CaerdonAPIMixin:GetRealmKey()
    if realmKey then
        return realmKey, realmKeyFrom
    end
    local name = GetRealmName()
    if type(name) == "string" and name ~= "" then
        realmKey, realmKeyFrom = name, "the realm's name"
        return realmKey, realmKeyFrom
    end
    local guid = UnitGUID and UnitGUID("player")
    local server = type(guid) == "string" and guid:match("^Player%-(%d+)%-")
    if not server then
        return nil, "the client gives no realm name, and no GUID of the toon's yet"
    end
    local key = "server " .. server
    local from = "the server number in the toon's GUID (the client gives no realm name)"
    local toon, second = UnitName("player")
    if toon and toon ~= UNKNOWNOBJECT then
        -- Kept from here on, and what was saved before is taken over, once.
        realmKey, realmKeyFrom = key, from
        local full = type(second) == "string" and second ~= "" and (toon .. " " .. second) or nil
        local ok, report = pcall(TakeOverRealmData, key, toon, full)
        realmTakeOver = ok and report or { problem = tostring(report) }
    end
    return key, from
end

-- For the export: what the realm key's first use took over this session, or nil.
function CaerdonAPIMixin:GetRealmTakeOver()
    return realmTakeOver
end

-- The name a toon's saved data is filed under, below the realm's key.
--
-- On WoW Forever a toon has two names, and UnitName returns both (on retail the second value
-- is a realm, and nil for the toon that is played). The first alone names no toon there: two
-- toons of an account may share it, and the game refuses it as a mail's recipient. So where
-- the client gives the played toon a second name the key is both, with a space between; with
-- one name it is that name, as it always was. The space is written here and not read from
-- the client's separator: a key must not change with a constant.
--
-- Everything was filed under the first name alone before. What a toon finds under its first
-- name the first time it is filed under both is taken over (TakeOverToonName): of two toons
-- of one first name, the first to be played keeps what both had written there.
local TOON_TABLES = {
    "CaerdonProfessionData",
    "CaerdonRecipeData",
    "CaerdonRefreshData",
    "CaerdonLearnerData",
    "CaerdonClassReagentData",
    "CaerdonLedgerData",
    "CaerdonToonData",
}
local TOON_KEY_SEPARATOR = " " -- GetRealmKey above writes the same
local toonTakeOver, toonTakeOverFor

-- Every saved table that is filed by realm and toon. A new table of that kind belongs in the
-- list: forgetting a toon walks it, and so does the take-over of a toon's name.
function CaerdonAPIMixin:GetToonTables()
    return TOON_TABLES
end

-- A toon's key in its two parts: the first name, and the second or nil.
function CaerdonAPIMixin:SplitToonKey(key)
    if type(key) ~= "string" then
        return nil, nil
    end
    local first, second = key:match("^(%S+)%s+(.+)$")
    if first then
        return first, second
    end
    return key, nil
end

local function TakeOverToonName(realm, first, key)
    local report = { from = first, tables = 0 }
    for _, name in ipairs(TOON_TABLES) do
        local saved = _G[name]
        local records = type(saved) == "table" and saved[realm] or nil
        if type(records) == "table" and type(records[first]) == "table" then
            Adopt(saved, realm, key, records[first])
            records[first] = nil
            report.tables = report.tables + 1
        end
    end
    return report
end

-- Returns the key and where it is from; nil while the client has no name for the toon.
function CaerdonAPIMixin:GetToonKey()
    local first, second = UnitName("player")
    if type(first) ~= "string" or first == "" or first == UNKNOWNOBJECT then
        return nil, "the client has no name for the toon yet"
    end
    if type(second) ~= "string" or second == "" then
        return first, "the toon's name"
    end
    local key = first .. TOON_KEY_SEPARATOR .. second
    if toonTakeOverFor ~= key then
        -- Under the realm's key, which has by then taken in what was filed elsewhere under
        -- the first name. Once a session from the login on; before it on every call, since
        -- the saved tables may not be in yet (it is cheap, and moves nothing twice).
        local realm = self:GetRealmKey()
        if realm then
            local ok, report = pcall(TakeOverToonName, realm, first, key)
            if not ok then
                toonTakeOver = { problem = tostring(report) }
            elseif report.tables > 0 or not toonTakeOver then
                toonTakeOver = report
            end
            if not IsLoggedIn or IsLoggedIn() then
                toonTakeOverFor = key
            end
        end
    end
    return key, "the toon's two names"
end

-- For the export: what the toon key's first use took over this session, or nil.
function CaerdonAPIMixin:GetToonTakeOver()
    return toonTakeOver
end

function CaerdonAPIMixin:GetClientFlavor()
    if self:IsForeverClient() then
        return "Forever", WOW_PROJECT_ID
    elseif WOW_PROJECT_ID == WOW_PROJECT_MAINLINE then
        return "Retail", WOW_PROJECT_ID
    end

    return "Other", WOW_PROJECT_ID
end

-- Specialization lookups. Retail still exposes the legacy globals, but WoW Forever
-- only provides the C_SpecializationInfo namespace (and has no specializations at
-- all, so the index is nil there). Always go through these helpers.
local function ResolveSpecFunction(name)
    if C_SpecializationInfo and type(C_SpecializationInfo[name]) == "function" then
        return C_SpecializationInfo[name]
    end

    local globalFunc = _G[name]
    if type(globalFunc) == "function" then
        return globalFunc
    end
end

-- How many specializations the toon's class has: retail's three or four, and on WoW Forever 1
-- (a Forever client, 1.60.1: its one is the class itself, with the class's name). nil where
-- the client does not say.
function CaerdonAPIMixin:GetNumClassSpecializations()
    local countSpecs = ResolveSpecFunction("GetNumSpecializationsForClassID")
    local classID = select(3, UnitClass("player"))
    if not countSpecs or type(classID) ~= "number" then
        return nil
    end
    local count = countSpecs(classID)
    return type(count) == "number" and count or nil
end

-- Returns the player's active specialization index, or nil when the client has no
-- specialization system (WoW Forever) or none is selected.
function CaerdonAPIMixin:GetPlayerSpecializationIndex()
    local getSpecialization = ResolveSpecFunction("GetSpecialization")
    if not getSpecialization then
        return nil
    end

    local specIndex = getSpecialization()
    if type(specIndex) ~= "number" then
        return nil
    end

    return specIndex
end

-- Mirrors GetSpecializationInfo(specIndex, isInspect, isPet, inspectTarget, sex);
-- returns nothing when the index is nil or the API is unavailable.
function CaerdonAPIMixin:GetSpecializationInfo(specIndex, ...)
    if type(specIndex) ~= "number" then
        return nil
    end

    local getSpecializationInfo = ResolveSpecFunction("GetSpecializationInfo")
    if not getSpecializationInfo then
        return nil
    end

    return getSpecializationInfo(specIndex, ...)
end

-- Returns id, name, description, icon, role, primaryStat for a spec ID, or nil.
function CaerdonAPIMixin:GetSpecializationInfoByID(specID)
    if type(specID) ~= "number" then
        return nil
    end

    -- Prefer the legacy global (retail) so callers keep its return shape; Forever
    -- only documents GetSpecializationInfoForSpecID.
    local getInfoForSpecID = ResolveSpecFunction("GetSpecializationInfoByID")
        or ResolveSpecFunction("GetSpecializationInfoForSpecID")
    if not getInfoForSpecID then
        return nil
    end

    return getInfoForSpecID(specID)
end

-- Returns the loot specialization ID (0 = current spec), or nil when unavailable.
function CaerdonAPIMixin:GetLootSpecializationID()
    local getLootSpecialization = ResolveSpecFunction("GetLootSpecialization")
    if not getLootSpecialization then
        return nil
    end

    return getLootSpecialization()
end

-- Talent trees. WoW Forever has no specializations: each class has one trait tree split
-- into three groups (hunter: Beast Mastery / Marksmanship / Survival), which Blizzard's
-- talent pane draws left to right with the points spent in each (Camelot
-- ClassTalentsFrameMixin:RefreshTreeHeaders). The tree holding the most points is the
-- closest thing the toon has to a spec. Retail has had C_Traits.GetGroupDisplayInfoByTreeID and
-- GetGroupCurrencyInfo since 12.1.7, but its trees are not split into groups that way (a
-- retail export: "talent tree has no groups"), so everything here returns nil there too.
local TALENT_TREE_RETRY_SECONDS = 5
local talentTreeCache        -- { trees = {...} or nil, reason = string or nil, time = number }

local function ReadTalentTrees()
    if not (C_Traits and C_Traits.GetGroupDisplayInfoByTreeID and C_Traits.GetGroupCurrencyInfo and
        C_Traits.GetConfigInfo) then
        return nil, "client has no talent tree groups"
    end

    local configID
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup and
        C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local specGroup = C_SpecializationInfo.GetActiveSpecGroup()
        if specGroup then
            configID = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(specGroup)
        end
    end
    if not configID and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        configID = C_ClassTalents.GetActiveConfigID()
    end
    if not configID then
        return nil, "no active talent config"
    end

    local configInfo = C_Traits.GetConfigInfo(configID)
    local treeID = configInfo and configInfo.treeIDs and configInfo.treeIDs[1]
    if not treeID then
        return nil, "talent config has no tree"
    end

    local displayInfos = C_Traits.GetGroupDisplayInfoByTreeID(treeID)
    if type(displayInfos) ~= "table" or #displayInfos < 2 then
        return nil, "talent tree has no groups"
    end

    local groupIDs = {}
    for index, displayInfo in ipairs(displayInfos) do
        groupIDs[index] = displayInfo.groupID
    end

    local spentByGroup = {}
    local groupInfos = C_Traits.GetGroupCurrencyInfo(configID, groupIDs)
    if type(groupInfos) == "table" then
        for _, groupInfo in ipairs(groupInfos) do
            local currencyInfo = groupInfo.currencyInfos and groupInfo.currencyInfos[1]
            spentByGroup[groupInfo.traitNodeGroupID] = currencyInfo and currencyInfo.spent or 0
        end
    end

    -- Same order as the talent pane's headers (array order), which is what the player sees.
    local trees = {}
    for index, displayInfo in ipairs(displayInfos) do
        trees[index] = {
            index = index,
            name = displayInfo.displayName,
            groupID = displayInfo.groupID,
            spent = spentByGroup[displayInfo.groupID] or 0,
        }
    end
    return trees
end

-- Returns the class's talent trees in talent pane order, each { index, name, groupID, spent },
-- or nil plus the reason when the client has none (retail) or they are not loaded yet.
function CaerdonAPIMixin:GetTalentTrees()
    local now = GetTime()
    local cache = talentTreeCache
    if cache and (cache.trees or now - cache.time < TALENT_TREE_RETRY_SECONDS) then
        return cache.trees, cache.reason
    end

    local ok, trees, reason = pcall(ReadTalentTrees)
    if not ok then
        trees, reason = nil, "error: " .. tostring(trees)
    end
    talentTreeCache = { trees = trees, reason = reason, time = now }
    return trees, reason
end

-- Returns index, name, pointsSpent, treeCount for the talent tree holding the most points.
-- Nil when there are no trees, no points are spent, or two trees tie for the lead.
function CaerdonAPIMixin:GetPrimaryTalentTree()
    local trees = self:GetTalentTrees()
    if not trees then
        return nil
    end

    local best, tied
    for _, tree in ipairs(trees) do
        if not best or tree.spent > best.spent then
            best, tied = tree, false
        elseif tree.spent == best.spent then
            tied = true
        end
    end
    if not best or best.spent <= 0 or tied then
        return nil
    end

    return best.index, best.name, best.spent, #trees
end

-- Talent points moved; the next lookup reads the client again.
function CaerdonAPIMixin:InvalidateTalentTrees()
    talentTreeCache = nil
end

function CaerdonAPIMixin:SetManualHoverContext(frame, context)
    if not frame then
        return
    end

    local finalContext = context or self:GetFrameItemContext(frame)
    if not HasContextData(finalContext) then
        if self.manualHoverContext and self.manualHoverContext.owner == frame then
            self.manualHoverContext = nil
        end
        return
    end

    local newContext = {}
    for k, v in pairs(finalContext) do
        if k ~= "owner" and k ~= "timestamp" then
            newContext[k] = v
        end
    end
    newContext.owner = frame
    newContext.timestamp = GetTime()
    self.manualHoverContext = newContext
end

function CaerdonAPIMixin:ClearManualHoverContext(frame)
    if not self.manualHoverContext then
        return
    end

    if frame == nil or self.manualHoverContext.owner == frame then
        self.manualHoverContext = nil
    end
end

function CaerdonAPIMixin:UpdateManualHoverContext(frame)
    if not self.manualHoverContext then
        return
    end

    frame = frame or self.manualHoverContext.owner
    if not frame or self.manualHoverContext.owner ~= frame then
        return
    end

    self:SetManualHoverContext(frame)
end

function CaerdonAPIMixin:InitTooltipTracking()
    if self.tooltipHooked then
        return
    end

    if not TooltipDataProcessor or not Enum or not Enum.TooltipDataType or not Enum.TooltipDataType.Item then
        return
    end

    self.tooltipHooked = true
    local api = self
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, tooltipData)
        api:OnTooltipItem(tooltip, tooltipData)
    end)
end

-- The names tooltip data has been seen to use for an item's ID, its bag and its slot, in the
-- order they are tried. Up here because the handler below runs on every item tooltip anyone
-- fills, a held one several times a second.
local TOOLTIP_ID_KEYS = { "itemID", "id", "itemId" }
local TOOLTIP_BAG_KEYS = { "bagID", "bagIndex", "containerID", "containerIndex", "bag" }
local TOOLTIP_SLOT_KEYS = { "slotIndex", "slot", "slotID", "containerSlot" }

function CaerdonAPIMixin:OnTooltipItem(tooltip, tooltipData)
    if not tooltipData then
        return
    end

    local context = self.lastTooltipContext or {}
    wipe(context)

    if tooltipData.hyperlink and IsItemLink(tooltipData.hyperlink) then
        context.itemLink = tooltipData.hyperlink
        context.itemID = context.itemID or GetItemIDFromLink(tooltipData.hyperlink)
    end

    for _, key in ipairs(TOOLTIP_ID_KEYS) do
        local value = tooltipData[key]
        if type(value) == "number" and value > 0 then
            context.itemID = value
            break
        end
    end

    for _, key in ipairs(TOOLTIP_BAG_KEYS) do
        local value = tooltipData[key]
        if type(value) == "number" then
            context.bag = value
            break
        end
    end

    for _, key in ipairs(TOOLTIP_SLOT_KEYS) do
        local value = tooltipData[key]
        if type(value) == "number" then
            context.slot = value
            break
        end
    end

    if tooltipData.guid and ItemLocation and ItemLocation.CreateFromGUID then
        local ok, itemLocation = pcall(ItemLocation.CreateFromGUID, ItemLocation, tooltipData.guid)
        if ok and itemLocation and itemLocation:IsValid() and itemLocation:IsBagAndSlot() then
            local bag, slot = itemLocation:GetBagAndSlot()
            context.bag = context.bag or bag
            context.slot = context.slot or slot
            context.itemLocation = itemLocation
        end
    end

    if tooltipData.guid then
        context.guid = tooltipData.guid
    end

    if not (context.itemLink or context.itemID or (context.bag ~= nil and context.slot ~= nil)) then
        return
    end

    context.tooltip = tooltip
    context.timestamp = GetTime()
    self.lastTooltipContext = context
end

StaticPopupDialogs.CopyLinkPopup = {
    text = "Item Link String",
	button1 = OKAY,
    OnAccept = function(self)
        local linkText = self:GetEditBox():GetText()
        local selectedLink = gsub(linkText, "\124\124", "\124")
        print(selectedLink)
    end,
    hasEditBox = true,
    enterClicksFirstButton = true,  -- TODO: Not sure why these aren't working ... might need OnKeyDown?
	whileDead = true,
	hideOnEscape = true
}

function CaerdonAPIMixin:OnLoad()
    self:InitTooltipTracking()
end

function CaerdonAPIMixin:CopyMouseoverLink()
    local link = select(2, GameTooltip:GetItem())
    self:CopyLink(link)
end

function CaerdonAPIMixin:DumpLinkDetails(link)
    if link then
        local originalValue = CaerdonWardrobeConfig.Debug.Enabled
        CaerdonWardrobeConfig.Debug.Enabled = true

        local originalMax = DEVTOOLS_MAX_ENTRY_CUTOFF
        DEVTOOLS_MAX_ENTRY_CUTOFF = 300

        SlashCmdList.DUMP(format("CaerdonAPI:GetItemDetails(CaerdonItem:CreateFromItemLink(\"%s\"))", link))

        DEVTOOLS_MAX_ENTRY_CUTOFF = originalMax
        CaerdonWardrobeConfig.Debug.Enabled = originalValue
    end
end

function CaerdonAPIMixin:GetItemDetails(item)
    local itemData = item:GetItemData()
    local itemResults
    local caerdonType = item:GetCaerdonItemType()

    if caerdonType == CaerdonItemType.BattlePet then
        itemResults = itemData:GetBattlePetInfo()
    elseif caerdonType == CaerdonItemType.CompanionPet then
        itemResults = itemData:GetCompanionPetInfo()
    elseif caerdonType == CaerdonItemType.Conduit then
        itemResults = itemData:GetConduitInfo()
    elseif caerdonType == CaerdonItemType.Consumable then
        itemResults = itemData:GetConsumableInfo()
    elseif caerdonType == CaerdonItemType.Currency then
        itemResults = itemData:GetCurrencyInfo()
    elseif caerdonType == CaerdonItemType.Equipment then
        itemResults = itemData:GetTransmogInfo()
    elseif caerdonType == CaerdonItemType.Mount then
        itemResults = itemData:GetMountInfo()
    elseif caerdonType == CaerdonItemType.Profession then
        itemResults = itemData:GetProfessionInfo()
    elseif caerdonType == CaerdonItemType.Quest then
        itemResults = itemData:GetQuestInfo()
    elseif caerdonType == CaerdonItemType.Recipe then
        itemResults = itemData:GetRecipeInfo()
    elseif caerdonType == CaerdonItemType.Toy then
        itemResults = itemData:GetToyInfo()
    end

    return {
        caerdonType = caerdonType,
        forDebugUse = item:GetForDebugUse(),
        itemResults = itemResults
    }
end

function CaerdonAPIMixin:DumpMouseoverLinkDetails()
    local tooltipData = GameTooltip:GetPrimaryTooltipData()
    if tooltipData then
        if tooltipData.hyperlink then
            self:DumpLinkDetails(tooltipData.hyperlink)
        end

        if tooltipData.additionalHyperlink then
            self:DumpLinkDetails(tooltipData.additionalHyperlink)
        end
    end
end

function CaerdonAPIMixin:GetDebugFeature()
    if not CaerdonWardrobe or type(CaerdonWardrobe.GetFeature) ~= "function" then
        return
    end

    local feature = CaerdonWardrobe:GetFeature("DebugFrame")
    if feature and feature.frame then
        return feature
    end
end

function CaerdonAPIMixin:GetFrameItemContext(frame, isTooltipFrame)
    local visited = {}
    local bagCandidate, slotCandidate
    while frame and type(frame) == "table" and not visited[frame] do
        visited[frame] = true

        local bag, slot = ExtractBagAndSlot(frame)
        if bag ~= nil and bagCandidate == nil then
            bagCandidate = bag
        end
        if slot ~= nil and slotCandidate == nil then
            slotCandidate = slot
        end
        if bagCandidate ~= nil and slotCandidate ~= nil then
            local context = { bag = bagCandidate, slot = slotCandidate }
            if isTooltipFrame then
                context.fromTooltip = true
            end
            return context
        end

        local itemLink = ExtractItemLinkFromFrame(frame)
        if IsItemLink(itemLink) then
            local context = { itemLink = itemLink }
            if isTooltipFrame then
                context.fromTooltip = true
            end
            return context
        end

        local itemID = ExtractItemIDFromFrame(frame)
        if itemID then
            local context = { itemID = itemID }
            if isTooltipFrame then
                context.fromTooltip = true
            end
            return context
        end

        local sourceID = ExtractTransmogSourceID(frame)
        if sourceID and C_TransmogCollection and C_TransmogCollection.GetSourceItemID then
            local sourceItemID = C_TransmogCollection.GetSourceItemID(sourceID)
            if sourceItemID and sourceItemID > 0 then
                local context = { itemID = sourceItemID }
                if isTooltipFrame then
                    context.fromTooltip = true
                end
                return context
            end
        end

        frame = SafeCallMethod(frame, "GetParent")
    end

    if bagCandidate ~= nil and slotCandidate ~= nil then
        local context = { bag = bagCandidate, slot = slotCandidate }
        if isTooltipFrame then
            context.fromTooltip = true
        end
        return context
    end
end

function CaerdonAPIMixin:GetHoveredItemContext()
    self:InitTooltipTracking()

    local focus = nil
    do
        local foci = GetMouseFoci()
        if foci and #foci > 0 then
            focus = foci[1]
        end
    end

    if self.manualHoverContext then
        local ctx = self.manualHoverContext
        if ctx.timestamp and (GetTime() - ctx.timestamp > 10) then
            self.manualHoverContext = nil
        else
            local owner = ctx.owner
            local ownerMatches = not owner
            if owner then
                local isMouseOver = SafeCallMethod(owner, "IsMouseOver")
                if isMouseOver == true then
                    ownerMatches = true
                else
                    ownerMatches = focus == nil
                    if not ownerMatches and focus then
                        local ancestor = focus
                        local depth = 0
                        while ancestor and depth < 6 do
                            if ancestor == owner then
                                ownerMatches = true
                                break
                            end
                            ancestor = SafeCallMethod(ancestor, "GetParent")
                            depth = depth + 1
                        end
                    end
                end
            end

            if ownerMatches then
                local result = {}
                for k, v in pairs(ctx) do
                    if k ~= "owner" and k ~= "timestamp" then
                        result[k] = v
                    end
                end
                if HasContextData(result) then
                    return result
                end
            end
        end
    end

    for _, frameInfo in ipairs(GetTooltipFrames(focus)) do
        local frame = frameInfo.frame
        if frame and (type(frame.IsShown) ~= "function" or frame:IsShown()) then
            local context = self:GetFrameItemContext(frame, frameInfo.isTooltip)
            if context then
                return context
            end
        end
    end

    if GameTooltip and type(GameTooltip.GetPrimaryTooltipData) == "function" then
        local tooltip = GameTooltip
        local tooltipIsShown = type(tooltip.IsShown) ~= "function" or tooltip:IsShown()
        if tooltipIsShown then
            local tooltipData = tooltip:GetPrimaryTooltipData()
            if tooltipData then
                local tooltipLink = tooltipData.hyperlink
                local tooltipGuid = tooltipData.guid
                local currentTooltipLink = select(2, SafeCallMethod(tooltip, "GetItem"))

                if IsItemLink(tooltipLink) and IsItemLink(currentTooltipLink) and currentTooltipLink == tooltipLink then
                    return {
                        itemLink = tooltipLink,
                        fromTooltip = true
                    }
                end

                if tooltipGuid and tooltipGuid ~= "" then
                    return {
                        guid = tooltipGuid,
                        itemLink = IsItemLink(currentTooltipLink) and currentTooltipLink or (IsItemLink(tooltipLink) and tooltipLink or nil),
                        fromTooltip = true
                    }
                end
            end
        end
    end

    -- Check the tooltip owner frame for caerdonDebugItemLink. This handles cases
    -- where GetMouseFocus/GetMouseFoci return nil but the tooltip owner (e.g. a
    -- merchant button) has the correct item link tagged on it.
    if GameTooltip and type(GameTooltip.GetOwner) == "function" then
        local owner = GameTooltip:GetOwner()
        if owner and IsItemLink(owner.caerdonDebugItemLink) then
            return {
                itemLink = owner.caerdonDebugItemLink,
                fromTooltip = false
            }
        end
    end

    if self.lastTooltipContext then
        local context = self.lastTooltipContext
        local tooltip = context.tooltip

        if tooltip and type(tooltip.IsShown) == "function" and tooltip:IsShown() then
            local ageValid = not context.timestamp or (GetTime() - context.timestamp) <= 10
            if ageValid then
                local tooltipData = SafeCallMethod(tooltip, "GetPrimaryTooltipData")
                local tooltipLink = tooltipData and tooltipData.hyperlink
                local tooltipGuid = tooltipData and tooltipData.guid
                local tooltipHasItem = (tooltipGuid and tooltipGuid ~= "") or IsItemLink(tooltipLink)

                if not tooltipHasItem then
                    return
                end

                local currentTooltipLink = select(2, SafeCallMethod(tooltip, "GetItem"))
                if IsItemLink(context.itemLink) then
                    if IsItemLink(tooltipLink) then
                        if tooltipLink ~= context.itemLink then
                            return
                        end
                    elseif tooltipGuid and context.guid and tooltipGuid == context.guid then
                        -- ok, guid matches even if hyperlink missing
                    elseif IsItemLink(currentTooltipLink) and currentTooltipLink == context.itemLink then
                        -- ok, GetItem still matches
                    else
                        return
                    end
                elseif IsItemLink(currentTooltipLink) then
                    context.itemLink = currentTooltipLink
                elseif context.guid then
                    if not tooltipGuid or tooltipGuid ~= context.guid then
                        return
                    end
                    context.guid = tooltipGuid
                else
                    return
                end

                local copy = CopyTooltipContext(context)
                if copy then
                    if (copy.bag == nil or copy.slot == nil) and copy.itemLocation and type(copy.itemLocation.IsValid) == "function" then
                        if copy.itemLocation:IsValid() and copy.itemLocation:IsBagAndSlot() then
                            local bag, slot = copy.itemLocation:GetBagAndSlot()
                            copy.bag = copy.bag or bag
                            copy.slot = copy.slot or slot
                        end
                    end

                    copy.tooltip = nil
                    copy.itemLocation = nil
                    copy.fromTooltip = true
                    return copy
                end
            end
        end
    end
end

local function OpenDebugFrameWithItem(debugFeature, item)
    if not debugFeature or not debugFeature.frame or not item then
        return false
    end

    debugFeature.frame:Show()

    local function onItemReady()
        local link = item:GetItemLink()
        if IsItemLink(link) then
            debugFeature:SetCurrentItem(link)
            debugFeature.frame:Show()
        end
    end

    if item:IsItemDataCached() then
        onItemReady()
        return true
    else
        item:ContinueWithCancelOnItemLoad(onItemReady)
        return true
    end
end

function CaerdonAPIMixin:OpenDebugFrameWithItemID(debugFeature, itemID)
    if not debugFeature or not itemID or itemID <= 0 then
        return false
    end

    if not Item or type(Item.CreateFromItemID) ~= "function" then
        return false
    end

    local item = Item:CreateFromItemID(itemID)
    if item then
        return OpenDebugFrameWithItem(debugFeature, item)
    end

    return false
end

function CaerdonAPIMixin:OpenDebugFrameWithItemGUID(debugFeature, itemGUID)
    if not debugFeature or not itemGUID or itemGUID == "" then
        return false
    end

    if not Item or type(Item.CreateFromItemGUID) ~= "function" then
        return false
    end

    local item = Item:CreateFromItemGUID(itemGUID)
    if item then
        return OpenDebugFrameWithItem(debugFeature, item)
    end

    return false
end

function CaerdonAPIMixin:OpenDebugForHoveredItem()
    local debugFeature = self:GetDebugFeature()
    if not debugFeature then
        print("Caerdon Wardrobe: Debug frame is not ready yet.")
        return
    end

    local context = self:GetHoveredItemContext()
    if context and context.fromTooltip then
        local tooltipLink = select(2, SafeCallMethod(GameTooltip, "GetItem"))
        local tooltipData = nil
        if GameTooltip and type(GameTooltip.GetPrimaryTooltipData) == "function" then
            tooltipData = GameTooltip:GetPrimaryTooltipData()
        end
        local tooltipGuid = tooltipData and tooltipData.guid
        local linkMatches = IsItemLink(context.itemLink) and IsItemLink(tooltipLink) and tooltipLink == context.itemLink
        local guidMatches = context.guid and tooltipGuid and tooltipGuid ~= "" and tooltipGuid == context.guid

        -- Prefer GameTooltip:GetItem() when it differs from context.itemLink.
        -- This handles recipe tooltips where the tooltip data hyperlink points to
        -- the created item but GetItem() correctly returns the recipe itself.
        if not linkMatches and IsItemLink(tooltipLink) then
            context.itemLink = tooltipLink
            linkMatches = true
        end

        if not linkMatches and not guidMatches and context.bag == nil and context.slot == nil and not context.itemID and not context.transmogSourceID then
            context = nil
        end
    end

    if not context then
        print("Caerdon Wardrobe: No hovered item found to debug.")
        return
    end

    -- A bag and slot worked out from the frame under the mouse is a guess: any frame with an
    -- ID, a parent with an ID or a field of a likely name passes for a bag button
    -- (ExtractBagAndSlot). It is taken only where the slot holds an item, and the item the
    -- tooltip shows where it shows one; otherwise the tooltip's own copy or link is. What was
    -- found is kept for the export (debugFeature.openedFrom), so that a wrong guess can be read.
    local shownLink, shownGuid
    do
        local _, link = SafeCallMethod(GameTooltip, "GetItem")
        shownLink = IsItemLink(link) and link or nil
        local data = GameTooltip and type(GameTooltip.GetPrimaryTooltipData) == "function" and GameTooltip:IsShown() and
            GameTooltip:GetPrimaryTooltipData() or nil
        shownGuid = data and data.guid ~= "" and data.guid or nil
    end
    local focus = (GetMouseFoci() or {})[1]
    local openedFrom = ("the frame under the mouse: %s"):format(
        focus and tostring(SafeCallMethod(focus, "GetDebugName") or SafeCallMethod(focus, "GetName") or "unnamed") or "none")
    if context.bag ~= nil and context.slot ~= nil then
        local held = C_Container.GetContainerItemID(context.bag, context.slot)
        local shownID = shownLink and GetItemIDFromLink(shownLink) or nil
        openedFrom = ("%s; it named bag %s slot %s, which holds %s; the tooltip shows %s"):format(openedFrom, tostring(context.bag),
            tostring(context.slot), held and ("item " .. held) or "nothing", shownID and ("item " .. shownID) or "no item")
        if held and (not shownID or shownID == held) then
            debugFeature.openedFrom = openedFrom .. "; the slot was taken"
            debugFeature.frame:Show()
            debugFeature:SetCurrentItemFromBagAndSlot(context.bag, context.slot)
            return
        end
        openedFrom = openedFrom .. "; the slot was not taken"
        context.bag, context.slot = nil, nil
        context.guid = context.guid or shownGuid
        if not IsItemLink(context.itemLink) then
            context.itemLink = shownLink
        end
    end
    debugFeature.openedFrom = openedFrom

    if context.guid then
        local handled = false

        if C_Item and type(C_Item.GetItemLinkByGUID) == "function" then
            local guidLink = C_Item.GetItemLinkByGUID(context.guid)
            if IsItemLink(guidLink) then
                debugFeature.frame:Show()
                debugFeature:SetCurrentItem(guidLink)
                handled = true
            end
        end

        if not handled then
            handled = self:OpenDebugFrameWithItemGUID(debugFeature, context.guid)
        end

        if handled then
            return
        end
    end

    if IsItemLink(context.itemLink) then
        debugFeature.frame:Show()
        debugFeature:SetCurrentItem(context.itemLink)
        return
    end

    if context.itemID then
        local _, tooltipLink = SafeCallMethod(GameTooltip, "GetItem")
        local tooltipItemID = GetItemIDFromLink(tooltipLink)
        if IsItemLink(tooltipLink) and tooltipItemID and tooltipItemID ~= context.itemID then
            debugFeature.frame:Show()
            debugFeature:SetCurrentItem(tooltipLink)
            return
        end

        self:OpenDebugFrameWithItemID(debugFeature, context.itemID)
        return
    end

    if context.transmogSourceID then
        local sourceID = context.transmogSourceID
        if C_TransmogCollection then
            if C_TransmogCollection.GetSourceItemID then
                local sourceItemID = C_TransmogCollection.GetSourceItemID(sourceID)
                if sourceItemID and sourceItemID > 0 then
                    self:OpenDebugFrameWithItemID(debugFeature, sourceItemID)
                    return
                end
            end

            local sourceInfo = self:GetAppearanceSourceInfo(sourceID)
            if sourceInfo then
                local infoItemID = sourceInfo.itemID or sourceInfo.itemId
                if infoItemID and infoItemID > 0 then
                    self:OpenDebugFrameWithItemID(debugFeature, infoItemID)
                    return
                end

                local infoLink = sourceInfo.hyperlink or sourceInfo.link or sourceInfo.itemLink
                if IsItemLink(infoLink) then
                    debugFeature.frame:Show()
                    debugFeature:SetCurrentItem(infoLink)
                    return
                end
            end

            if C_TransmogCollection.GetSourceInfo then
                local sourceInfo = C_TransmogCollection.GetSourceInfo(sourceID)
                if sourceInfo then
                    local infoItemID = sourceInfo.itemID or sourceInfo.itemId
                    if infoItemID and infoItemID > 0 then
                        self:OpenDebugFrameWithItemID(debugFeature, infoItemID)
                        return
                    end
                end
            end
        end
    end

    print("Caerdon Wardrobe: Unable to determine an item link for the hovered element.")
end

function CaerdonAPIMixin:CopyLink(itemLink)
    if not itemLink then return end

    local dialog = StaticPopup_Show("CopyLinkPopup")
    local editBox = dialog:GetEditBox()
    editBox:SetText(gsub(itemLink, "\124", "\124\124"))
    editBox:HighlightText()
end

function CaerdonAPIMixin:GetAppearanceSourceInfo(sourceID)
    if not (sourceID and C_TransmogCollection and C_TransmogCollection.GetAppearanceSourceInfo) then
        return nil
    end

    local categoryID, itemAppearanceID, canHaveIllusion, icon, isCollected, itemLink, transmogLink, sourceType, itemSubClass =
        C_TransmogCollection.GetAppearanceSourceInfo(sourceID)
    if not categoryID then
        return nil
    end

    return {
        category = categoryID,
        categoryID = categoryID,
        appearanceID = itemAppearanceID,
        itemAppearanceID = itemAppearanceID,
        canHaveIllusion = canHaveIllusion,
        icon = icon,
        isCollected = isCollected,
        itemLink = itemLink,
        link = itemLink,
        transmoglink = transmogLink,
        hyperlink = transmogLink,
        sourceType = sourceType,
        itemSubClass = itemSubClass,
        sourceID = sourceID
    }
end

function CaerdonAPIMixin:MergeTable(destination, source)
    for k,v in pairs(source) do destination[k] = v end
    return destination
end

-- Leveraging canEquip for now
-- function CaerdonAPIMixin:GetClassArmor()
--     local playerClass, englishClass = UnitClass("player");
--     if (englishClass == "ROGUE" or englishClass == "DRUID" or englishClass == "MONK" or englishClass == "DEMONHUNTER") then
--         classArmor = Enum.ItemArmorSubclass.Leather;
--     elseif (englishClass == "WARRIOR" or englishClass == "PALADIN" or englishClass == "DEATHKNIGHT") then
--         classArmor = Enum.ItemArmorSubclass.Plate;
--     elseif (englishClass == "MAGE" or englishClass == "PRIEST" or englishClass == "WARLOCK") then
--         classArmor = Enum.ItemArmorSubclass.Cloth;
--     elseif (englishClass == "SHAMAN" or englishClass == "HUNTER") then
--         classArmor = Enum.ItemArmorSubclass.Mail;
--     end

--     return classArmor
-- end

function CaerdonAPIMixin:CompareCIMI(feature, item, bag, slot)
    if CaerdonWardrobeConfig.Debug.Enabled and CanIMogIt and not item:IsItemEmpty() and item:GetCaerdonItemType() == CaerdonItemType.Equipment then
        item:ContinueOnItemLoad(function ()
            local itemData = item:GetItemData()
            local transmogInfo = itemData:GetTransmogInfo()
            local isReady, mogStatus, bindingStatus, bindingResult = item:GetCaerdonStatus(feature, { bag = bag, slot = slot })

            local mismatch = true

            local modifiedText, compareText = CanIMogIt:GetTooltipText(item:GetItemLink(), bag, slot)
            if compareText == CanIMogIt.KNOWN or compareText == CanIMogIt.KNOWN_BOE or compareText == CanIMogIt.KNOWN_BY_ANOTHER_CHARACTER or compareText == CanIMogIt.KNOWN_BY_ANOTHER_CHARACTER_BOE or
            compareText == CanIMogIt.KNOWN_BUT_TOO_LOW_LEVEL or compareText == CanIMogIt.KNOWN_BUT_TOO_LOW_LEVEL_BOE then
                if mogStatus == "collected" or mogStatus == "sellable" or mogStatus == "auction" or mogStatus == "upgrade" or mogStatus == "" then
                    mismatch = false
                end
            elseif compareText == CanIMogIt.KNOWN_FROM_ANOTHER_ITEM_BUT_TOO_LOW_LEVEL or compareText == CanIMogIt.KNOWN_FROM_ANOTHER_ITEM_BUT_TOO_LOW_LEVEL_BOE then
                if mogStatus == "lowSkillPlus" then
                    mismatch = false
                end
            elseif compareText == CanIMogIt.NOT_TRANSMOGABLE or compareText == CanIMogIt.NOT_TRANSMOGABLE_BOE then
                if mogStatus == "collected" or mogStatus == "sellable" or mogStatus == "auction" or mogStatus == "upgrade" then
                    mismatch = false
                end
            elseif compareText == CanIMogIt.UNKNOWABLE_SOULBOUND then
                if not transmogInfo.needsItem and transmogInfo.otherNeedsItem then
                    if mogStatus == "collected" or mogStatus == "sellable" or mogStatus == "auction" or mogStatus == "upgrade" then
                        mismatch = false
                    end
                end
            elseif compareText == CanIMogIt.UNKNOWABLE_BY_CHARACTER then
                if mogStatus == "other" or mogStatus == "otherPlus" then
                    mismatch = false
                end
            elseif compareText == CanIMogIt.KNOWN_FROM_ANOTHER_ITEM_AND_CHARACTER or compareText == CanIMogIt.KNOWN_FROM_ANOTHER_ITEM_AND_CHARACTER_BOE then
                if mogStatus == "otherPlus" then
                    mismatch = false
                end
            elseif compareText == CanIMogIt.KNOWN_FROM_ANOTHER_ITEM or compareText == CanIMogIt.KNOWN_FROM_ANOTHER_ITEM_BOE then
                if mogStatus == "ownPlus" or mogStatus == "lowSkill" then
                    mismatch = false
                end
            elseif compareText == CanIMogIt.UNKNOWN then
                if mogStatus == "lowSkill" or mogStatus == "own" then
                    mismatch = false
                end
            elseif compareText == nil then
                print("Caerdon (Debug Mode): Close and reopen bags. CIMI data not yet ready: " .. item:GetItemLink())
                mismatch = false
            else
                print("Caerdon (Debug Mode): CIMI Unknown - " .. item:GetItemLink() .. ": " .. tostring(compareText) .. " vs. " .. mogStatus)
            end

            if mismatch then
                print("Caerdon (Debug Mode): CIMI Mismatch - " .. item:GetItemLink() .. " " .. tostring(compareText) .. " vs. " .. mogStatus)
            end
        end)
    end
end

CaerdonAPI = CreateFromMixins(CaerdonAPIMixin)
CaerdonAPI:OnLoad()
