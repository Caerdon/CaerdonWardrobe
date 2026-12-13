-- QuestieDB's library, for the modules that read it (CaerdonQuestItems.lua,
-- CaerdonVendorGoods.lua).
--
-- QuestieDB hands its library to an addon that asks for it with the contract it was written
-- for and its own name (GetLibQuestieDB, there from QuestieDB's contract 6 on). The global
-- table the library was read from before (LibQuestieDB) is going away: a later QuestieDB
-- tells the player to update every addon that still reads it, and one after that has no such
-- global. So where the function is there it alone is asked, and the global is never read; the
-- global is for a QuestieDB from before the function.
--
-- A contract QuestieDB refuses leaves the library out for the session, and is not asked
-- again: QuestieDB itself tells the player which of the two addons to update. Its warnings
-- are for the player to see, so no function of the addon's is given to it to take them.
--
-- The test addon's recorder reads the library from here too (CaerdonQuestieDB:Get): the
-- table one addon is handed need not be the table another is.

local ADDON_NAME = ...

CaerdonQuestieDB = {}

-- The contract the addon is written for: the first that has GetLibQuestieDB. Of what the
-- contracts before it added, the quest module reads Enum.raceMaskById (3) and Enum.classKeys (4).
local CONTRACT = 6
-- What is asked of a QuestieDB from before the function: the first contract with WoW Forever
-- data. The two tables above may be missing there, and the quest module does without them.
local CONTRACT_BEFORE = 2

-- Kept once it is known. "missing" is not kept: QuestieDB loads after this addon.
local library, refusal, refusalDetail
-- How the library was reached, and with which contract (for the export).
local way, asked

local function Ask()
    -- Read as a field of _G on purpose: a missing global is nothing to report.
    local ask = _G.GetLibQuestieDB
    if type(ask) == "function" then
        way, asked = "GetLibQuestieDB", CONTRACT
        local ok, lib, message = pcall(ask, CONTRACT, ADDON_NAME)
        if ok and type(lib) == "table" then
            return lib
        end
        -- Refused (nil and why), or an error, which is then what the call returned first.
        return nil, "unsupported", tostring(ok and message or lib)
    end

    local lib = _G.LibQuestieDB
    if type(lib) ~= "table" then
        return nil, "missing"
    end
    way, asked = "the LibQuestieDB global", CONTRACT_BEFORE
    if type(lib.RequireContract) ~= "function" then
        return nil, "unsupported", "it has no RequireContract"
    end
    local ok, compatible, message = pcall(lib.RequireContract, CONTRACT_BEFORE)
    if not (ok and compatible) then
        return nil, "unsupported", tostring(ok and message or compatible)
    end
    return lib
end

-- The library, or nil and why not: "missing" (no QuestieDB, or not yet) or "unsupported" (one
-- that does not take the addon's contract), with QuestieDB's own words for the second.
function CaerdonQuestieDB:Get()
    if library then
        return library
    elseif refusal then
        return nil, refusal, refusalDetail
    end
    local lib, reason, detail = Ask()
    if lib then
        library = lib
        return lib
    end
    if reason ~= "missing" then
        refusal, refusalDetail = reason, detail
    end
    return nil, reason, detail
end

-- For the Debug Frame export. Does not ask: what the last lookup found.
function CaerdonQuestieDB:GetDebugState()
    local lib = library
    return {
        way = way,
        asked = asked,
        refusal = refusal,
        refusalDetail = refusalDetail,
        contractVersion = lib and lib.contractVersion,
        readMode = lib and lib.readMode,
        -- The lowest contract QuestieDB takes, and the one an upcoming release will: an addon
        -- that asks for less than the second is one its players are told to update.
        minContract = lib and lib.minSupportedContract,
        plannedMinContract = lib and lib.plannedMinSupportedContract,
    }
end
