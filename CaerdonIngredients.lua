-- Ingredients.
--
-- What an item is still good for as an ingredient of a recipe: of the toon's own, and of the
-- other toons of the realm. An ingredient has a use while a recipe that counts takes it.
-- Which recipes of a profession count for a toon is the player's choice on the Toons page
-- (CaerdonToons, MODES there), the same for the toon itself and for every other toon that
-- looks at it; where the player chose nothing, the default of that page, which is the first
-- mode until the player changes it: the recipes that would give a skill point, learned or
-- not, and at the profession's last cap, where none gives one, the recipes it knows that are
-- not gray. A recipe the player marked as a favorite counts in any case, and so does
-- one the toon knows that makes an ingredient of a recipe that counts (the bolt a pattern
-- takes keeps the cloth).
--
-- Three statuses come of it (CaerdonItemMixin:GetIngredientStatus, in CaerdonItem.lua):
--   "send":       this toon has no use for it and another toon's recipes do: mail it. Not what
--                 vendors everywhere sell (CaerdonVendorGoods.lua).
--   "sellable":   this toon's recipes take it, none of them counts, and nobody else wants it.
--   "ingredient": a recipe of this toon's counts for it, and the player asked for a mark on
--                 what is kept: the icon of the profession most of those recipes are of.
-- Without that option an ingredient a recipe of this toon's counts for is kept with no icon.
-- One no recorded recipe of this toon's takes is not called sellable: nothing says what else
-- it is good for. But where the player asked for that (off by default): a trade good that no
-- recipe of this toon's takes and none of another toon's counts for is "sellable" too, once
-- every profession of every toon of the realm has a recording that says so (GetUnusedFacts,
-- GetUnreadProfessions): until then "no recipe takes it" is only what was not read.
--
-- The data is types/RecipeMixin.lua's: every recipe of a profession with what it takes and
-- what the client said about it, written down whenever that profession's window is open (the
-- client only says how hard a recipe is while it is). A profession that was never opened has
-- nothing here: "no recipe takes it" is only ever said about the professions that were
-- recorded. Every toon's recording is saved, which is how another toon's use is known; what
-- is known of it is as old as that toon's last session.
--
-- CaerdonItemMixin:GetIngredientInfo() is the entry point for callers; the Debug Frame export
-- prints all of it ("[Ingredients]").

local ADDON_NAME, NS = ...

CaerdonIngredients = {}

local Difficulty = Enum.TradeskillRelativeDifficulty or {}
local TRIVIAL = Difficulty.Trivial or 3
-- The colours of the classic recipe list, which is how players name these.
local DIFFICULTY_NAMES = {
    [Difficulty.Optimal or 0] = "orange",
    [Difficulty.Medium or 1] = "yellow",
    [Difficulty.Easy or 2] = "green",
    [TRIVIAL] = "gray",
}

-- This toon: { byItem = { [itemID] = { { professionName, recipeID, recipe, entry, quantity,
--   rank, maxRank, mode, counts, feeds } ... } }, recorded = { [profession name now] = entry },
--   notRecorded = { names }, dropped = { names }, setAside = { names },
--   modes = { [profession name now] = mode }, icons = { [profession name now] = its icon } }
-- mode: which recipes of the profession count (CaerdonToons, the Toons settings page). With
-- "none" its recipes are in the list, marked, and count for nothing (setAside names those).
-- feeds: the recipe does not count by itself and makes an ingredient of one that does, named.
local index
-- A refresh came since the index was last used: it is held against what it was made from
-- before it is used again (GetIndex), and built anew only where that changed.
local indexUnchecked = false
local indexBuilds, indexKept = 0, 0
-- The other toons of the realm: { [itemID] = { { toon, professionName, recipeID, recipe,
--   quantity, toonRank, rank, maxRank, mode, counts, feeds } ... } }. Built once a session: another toon's saved
-- data does not change while this one is played. What the player says of a toon on the Toons
-- page does, and that drops it (OnToonsChanged).
local othersIndex
-- The professions that keep "no recipe takes it" from being said (GetUnreadProfessions), and
-- the items an optional slot of a recorded recipe takes ({ [itemID] = true }). Both made when
-- first asked for and dropped with what they are made from.
local unread, optionalItems

-- A profession with no list of recipes, so never one to open for a recording: Archaeology
-- (skill line 794), whose window is its digsites and finds. It is a line of the game, not of a
-- client: retail has it, WoW Forever has none. Not found by the slot GetProfessions gives it,
-- which is first aid's on WoW Forever.
local NO_RECIPE_LIST = { [794] = true }

-- The toon's professions right now: { [name] = true }, { [skill line] = name },
-- { [name] = rank }, { [name] = the rank's cap }, { [name] = the profession's icon },
-- { [name] = skill line }
local function ReadProfessions()
    local names, skillLines, ranks, caps, icons, lines = {}, {}, {}, {}, {}, {}
    if GetProfessions and GetProfessionInfo then
        for _, professionIndex in pairs({ GetProfessions() }) do
            local name, icon, rank, cap, _, _, skillLine = GetProfessionInfo(professionIndex)
            if name and name ~= "" then
                names[name] = true
                ranks[name] = rank
                caps[name] = cap
                icons[name] = icon
                if skillLine then
                    skillLines[skillLine] = name
                    lines[name] = skillLine
                end
            end
        end
    end
    return names, skillLines, ranks, caps, icons, lines
end

local function SortUses(a, b)
    if (a.toon or "") ~= (b.toon or "") then
        return (a.toon or "") < (b.toon or "")
    end
    if a.professionName ~= b.professionName then
        return a.professionName < b.professionName
    end
    local aName, bName = tostring(a.recipe.name), tostring(b.recipe.name)
    if aName ~= bName then
        return aName < bName
    end
    return a.recipeID < b.recipeID
end

local function AddUse(byItem, itemID, use)
    local uses = byItem[itemID]
    if not uses then
        uses = {}
        byItem[itemID] = uses
    end
    uses[#uses + 1] = use
end

-- Which recipes of one of this toon's professions count (CaerdonToons).
local function OwnMode(professionName)
    return CaerdonToons ~= nil and CaerdonToons:GetOwnProfessionMode(professionName) or "auto"
end

-- The toon's professions, their skill lines, their ranks and caps as one text, with which
-- recipes of each count: with the recordings, all the index is made from.
local function ProfessionSignature(names, skillLines, ranks, caps)
    local parts = {}
    for name in pairs(names) do
        parts[#parts + 1] = name .. "=" .. tostring(ranks[name]) .. "/" .. tostring(caps[name]) .. " " .. OwnMode(name)
    end
    for skillLine, name in pairs(skillLines) do
        parts[#parts + 1] = tostring(skillLine) .. ">" .. name
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- What a recorded recipe is to the toon, the colour of its difficulty when it was recorded,
-- and the reading in words:
--   "skill":  it gives skill, or would once learned
--   "capped": it is not gray, and gives none because its skill line is at its cap
--   "gray":   it is gray
--   nil:      the client gave no difficulty for it
--
-- rank: the toon's rank in the recipe's skill line, where that is known (BuildIndex), and
-- maxRank the cap of that rank. The client's maxTrivialLevel is the rank a recipe is gray from
-- (WoW Forever: every gray recipe of three exports had one at or below the toon's rank, every
-- other one above it), so with a rank the reading does not age with the recording. A rank at
-- its cap gains nothing, whatever the recipe: the client's canSkillUp is false for every
-- recipe of such a line and true for every one of a line below its cap, the gray ones
-- included (WoW Forever, thirteen recordings of three toons).
-- Without a rank the recorded colour decides, and canSkillUp whether a recipe that is not
-- gray can give a point (retail, where a profession is a skill line per expansion and the
-- recording has the rank of one of them).
-- capOpen: the cap is one the toon can still have raised (CapIsOpen). A recipe that is not
-- gray gives skill again as soon as it is, so such a toon is read as one that is leveling.
local function ReadRecipe(recipe, rank, maxRank, capOpen)
    local difficultyName = DIFFICULTY_NAMES[recipe.difficulty]
    local known = recipe.learned and "known" or "not learned"
    local grayFrom = recipe.maxTrivialLevel
    if type(rank) == "number" and rank > 0 and type(grayFrom) == "number" and grayFrom > 0 then
        if rank >= grayFrom then
            return "gray", difficultyName, string.format("%s, gray from rank %d", known, grayFrom)
        end
        if type(maxRank) == "number" and maxRank > 0 and rank >= maxRank and capOpen then
            return "skill", difficultyName, string.format("%s, %s skill until rank %d once the cap of %d is raised",
                known, recipe.learned and "gives" or "would give", grayFrom, maxRank)
        end
        if type(maxRank) == "number" and maxRank > 0 and rank >= maxRank then
            return "capped", difficultyName, string.format("%s, gray from rank %d, no skill at the cap of %d",
                known, grayFrom, maxRank)
        end
        return "skill", difficultyName, string.format("%s, %s skill until rank %d", known,
            recipe.learned and "gives" or "would give", grayFrom)
    end
    if not difficultyName then
        return nil, nil, known .. ", the client gave no difficulty"
    end
    if recipe.difficulty == TRIVIAL then
        return "gray", difficultyName, known .. ", gray"
    end
    if recipe.canSkillUp == false then
        return "capped", difficultyName, string.format("%s, %s, no skill at its line's cap", known, difficultyName)
    end
    return "skill", difficultyName,
        string.format("%s, %s skill (%s)", known, recipe.learned and "gives" or "would give", difficultyName)
end

-- Whether a cap is one the toon can still have raised, by the recorded list of the profession:
-- it has a recipe that turns gray a whole step of the ranks or more above the cap, which is a
-- recipe for a rank the cap does not reach. The client names no last cap and no rank a recipe
-- asks for; it names the rank a recipe is gray from, and that runs past the last cap as well
-- (WoW Forever, the lists of eight professions: the highest is 30 to 65 above the cap of 300 and 105 or
-- more above the one of 225 in every profession with recipes that take something). The step
-- is the one WoW Forever's ranks are trained by (75, 150, 225, 300). A list that says no such
-- thing, a filtered one included, leaves the cap the last one.
local CAP_STEP = 75
local function CapIsOpen(entry, maxRank)
    if type(maxRank) ~= "number" or maxRank <= 0 then
        return false
    end
    for _, recipe in pairs(entry.recipes) do
        if type(recipe) == "table" and type(recipe.maxTrivialLevel) == "number" and
            recipe.maxTrivialLevel >= maxRank + CAP_STEP then
            return true
        end
    end
    return false
end

-- Whether a recipe counts for its toon by the mode of its profession (CaerdonToons, MODES).
-- true or false; nil where the mode goes by the difficulty and the client gave none.
local function Counts(mode, learned, favorite, state)
    if mode == "none" then
        return false
    elseif favorite or mode == "all" then
        return true
    elseif mode == "known" then
        return learned
    elseif mode == "favorites" then
        return false
    end
    if state == nil then
        return nil
    end
    -- What gives skill, learned or not; at the last cap nothing does, and only a favorite is
    -- left (which counted above).
    if mode == "autoFavorites" then
        return state == "skill"
    end
    -- "auto", and anything else that was saved (a mode of a newer version, or "best" of an
    -- older one): what gives skill, learned or not, and at the last cap what it knows that is
    -- not gray.
    return state == "skill" or (state == "capped" and learned)
end

-- The same for one use as GetRecordedUses hands it on (Flatten), with the recipe that makes
-- an ingredient of one that counts. Then the reading's state, its colour, its words and the
-- mode. A use recorded before there were modes has setAside in the mode's place.
local function Judge(fact)
    local mode = fact.mode or (fact.setAside and "none") or "auto"
    local state, difficultyName, reading = ReadRecipe(fact, fact.rank, fact.maxRank, fact.capOpen)
    local counts = Counts(mode, fact.learned == true, fact.favorite == true, state)
    if fact.favorite == true and mode ~= "none" then
        reading = reading .. "; a favorite"
    end
    if counts ~= true and mode ~= "none" and fact.feeds then
        counts = true
        reading = reading .. "; makes an ingredient of " .. tostring(fact.feeds)
    end
    return counts, state, difficultyName, reading, mode
end

-- One toon's recipes, each { recipe, mode, rank, maxRank, ... }: which of them count is
-- written to each (counts), and to one that does not count by itself and makes an ingredient
-- of one that does, the name of that one (feeds). Only a recipe the toon knows is such a
-- maker: it cannot make the ingredient with another. A maker's own ingredients are followed
-- the same way (ore, bar, part), each recipe once.
local function MarkCounted(list)
    local makers, queue = {}, {}
    for _, item in ipairs(list) do
        local recipe = item.recipe
        local state = ReadRecipe(recipe, item.rank, item.maxRank, item.capOpen)
        item.counts = Counts(item.mode, recipe.learned == true, recipe.favorite == true, state)
        if item.counts == true then
            queue[#queue + 1] = item
        elseif item.mode ~= "none" and recipe.learned and type(recipe.output) == "number" then
            local made = makers[recipe.output]
            if not made then
                made = {}
                makers[recipe.output] = made
            end
            made[#made + 1] = item
        end
    end
    local at = 1
    while queue[at] do
        local item = queue[at]
        at = at + 1
        for itemID in pairs(item.recipe.reagents) do
            for _, maker in ipairs(makers[itemID] or {}) do
                if not maker.feeds then
                    maker.feeds = tostring(item.recipe.name)
                    queue[#queue + 1] = maker
                end
            end
        end
    end
end

-- The uses of one toon's recipes, by item: one per item a recipe takes, each with what the
-- list says of the recipe.
local function AddUses(byItem, list)
    MarkCounted(list)
    for _, item in ipairs(list) do
        for itemID, quantity in pairs(item.recipe.reagents) do
            local use = {}
            for key, value in pairs(item) do
                use[key] = value
            end
            use.quantity = quantity
            AddUse(byItem, itemID, use)
        end
    end
end

local function RecordedRecipes()
    return CaerdonRecipe and CaerdonRecipe.GetRecordedRecipes and CaerdonRecipe:GetRecordedRecipes() or nil
end

local function BuildIndex()
    local names, skillLines, ranks, caps, icons, lines = ReadProfessions()
    local built = { byItem = {}, recorded = {}, notRecorded = {}, dropped = {}, setAside = {}, modes = {}, atCap = {},
        icons = icons, lines = lines }

    -- A profession the toon dropped keeps its saved recording, so it only counts while the toon
    -- still has that profession.
    local recorded = RecordedRecipes()
    built.signature, built.source = ProfessionSignature(names, skillLines, ranks, caps), recorded
    -- Every profession's recipes in one list: a recipe of one makes what a recipe of another
    -- takes (the bar a miner smelts for its engineering).
    local list = {}
    if type(recorded) == "table" then
        for professionName, entry in pairs(recorded) do
            if type(entry) == "table" and type(entry.recipes) == "table" then
                local currentName = (names[professionName] and professionName) or
                    (entry.skillLine and skillLines[entry.skillLine]) or nil
                if currentName then
                    built.recorded[currentName] = entry
                    -- The rank to hold a recipe's gray rank against, and its cap: the toon's
                    -- now, where the profession is one skill line (WoW Forever: the open line
                    -- has the profession's name). Where it has a line per expansion (retail)
                    -- the rank of the profession is not the rank of a recipe's line, and nil
                    -- leaves the reading to what was recorded.
                    local oneLine = entry.line == professionName
                    local rank = oneLine and ranks[currentName] or nil
                    local maxRank = oneLine and caps[currentName] or nil
                    local capOpen = CapIsOpen(entry, maxRank) or nil
                    if rank and maxRank and maxRank > 0 and rank >= maxRank then
                        built.atCap[currentName] = { cap = maxRank, open = capOpen == true }
                    end
                    local mode = OwnMode(currentName)
                    for recipeID, recipe in pairs(entry.recipes) do
                        if type(recipe) == "table" and type(recipe.reagents) == "table" then
                            list[#list + 1] = { professionName = currentName, recipeID = recipeID, recipe = recipe,
                                entry = entry, rank = rank, maxRank = maxRank, capOpen = capOpen, mode = mode }
                        end
                    end
                else
                    built.dropped[#built.dropped + 1] = professionName
                end
            end
        end
    end
    AddUses(built.byItem, list)

    for _, uses in pairs(built.byItem) do
        table.sort(uses, SortUses)
    end
    -- A profession that counts for nothing is not one to open for a recording: nothing is
    -- asked of it.
    for name in pairs(names) do
        built.modes[name] = OwnMode(name)
        if built.modes[name] == "none" then
            built.setAside[#built.setAside + 1] = name
        elseif not built.recorded[name] and not NO_RECIPE_LIST[lines[name]] then
            built.notRecorded[#built.notRecorded + 1] = name
        end
    end
    table.sort(built.notRecorded)
    table.sort(built.setAside)
    table.sort(built.dropped)
    return built
end

-- The index is kept over a refresh where nothing it is made from has changed: the toon's
-- professions and ranks are read again, which is a handful of calls, where building it walks
-- every recorded recipe (four professions with some 700 recipes: 4.5 ms of each full refresh,
-- retail 12.1.5). A recording drops it by itself (OnRecipesRecorded).
local function GetIndex()
    if index and indexUnchecked then
        if index.source ~= RecordedRecipes() or index.signature ~= ProfessionSignature(ReadProfessions()) then
            index = nil
        else
            indexKept = indexKept + 1
        end
    end
    indexUnchecked = false
    if not index then
        index = BuildIndex()
        indexBuilds = indexBuilds + 1
        -- The toon's professions are part of what is still to read.
        unread = nil
    end
    return index
end

local function BuildOthersIndex()
    local byItem = {}
    local playerName = CaerdonAPI:GetToonKey()
    local realm = CaerdonRecipe and CaerdonRecipe.GetRealmRecordedRecipes and CaerdonRecipe:GetRealmRecordedRecipes() or {}
    for toonName, professions in pairs(realm) do
        if toonName ~= playerName then
            local list = {}
            for professionName, entry in pairs(professions) do
                if type(entry) == "table" and type(entry.recipes) == "table" then
                    -- The rank its last session saved with its cap, else the ones of its
                    -- recording. A cap is only ever the rank's own: a session from before
                    -- caps were saved has the recording's where the rank has not moved since.
                    -- A profession it dropped reads 0 and counts for nothing.
                    local toonRank, toonCap
                    if CaerdonRecipe.GetToonRank then
                        toonRank, toonCap = CaerdonRecipe:GetToonRank(toonName, professionName)
                    end
                    if not toonRank then
                        toonRank, toonCap = entry.rank, entry.maxRank
                    elseif not toonCap and toonRank == entry.rank then
                        toonCap = entry.maxRank
                    end
                    if type(toonRank) == "number" and toonRank > 0 then
                        local oneLine = entry.line == professionName
                        local mode = CaerdonToons ~= nil and CaerdonToons:GetProfessionMode(toonName, professionName) or "auto"
                        local capOpen = oneLine and CapIsOpen(entry, toonCap) or nil
                        for recipeID, recipe in pairs(entry.recipes) do
                            if type(recipe) == "table" and type(recipe.reagents) == "table" then
                                list[#list + 1] = { toon = toonName, professionName = professionName,
                                    recipeID = recipeID, recipe = recipe, toonRank = toonRank,
                                    rank = oneLine and toonRank or nil, maxRank = oneLine and toonCap or nil,
                                    capOpen = capOpen, mode = mode }
                            end
                        end
                    end
                end
            end
            AddUses(byItem, list)
        end
    end
    for _, uses in pairs(byItem) do
        table.sort(uses, SortUses)
    end
    return byItem
end

local function GetOthersIndex()
    if not othersIndex then
        othersIndex = BuildOthersIndex()
    end
    return othersIndex
end

-- One recorded recipe that takes an item, as plain facts.
local function Flatten(use)
    local recipe = use.recipe
    return {
        toon = use.toon,
        toonRank = use.toonRank,
        professionName = use.professionName,
        recipeID = use.recipeID,
        name = recipe.name,
        quantity = use.quantity,
        learned = recipe.learned == true,
        favorite = recipe.favorite == true or nil,
        difficulty = recipe.difficulty,
        canSkillUp = recipe.canSkillUp,
        skillUps = recipe.skillUps,
        maxTrivialLevel = recipe.maxTrivialLevel,
        sourceType = recipe.sourceType,
        recordedRank = use.entry and use.entry.rank or nil,
        -- The rank the reading is by and its cap; nil where what was recorded decides.
        rank = use.rank,
        maxRank = use.maxRank,
        -- That cap is one the toon can still have raised (CapIsOpen).
        capOpen = use.capOpen,
        -- Which recipes of the toon's profession count (CaerdonToons), and the recipe that
        -- counts and takes what this one makes, where it does not count by itself.
        mode = use.mode,
        feeds = use.feeds,
    }
end

-- What the saved recordings say about one item, with nothing judged: nil when no recorded
-- recipe takes it, otherwise { own = { facts ... }, others = { facts ... } } (Flatten).
--
-- The test addon's recorder keeps this function's answer and a replay puts it in its place
-- (CaerdonWardrobe_Tests/RecordKeys.lua, SEAMS): the recordings are saved variables, which no
-- recording of a client's answers holds. So everything read from them goes through here, and
-- GetItemInfo judges from the answer alone.
function CaerdonIngredients:GetRecordedUses(itemID)
    local own = GetIndex().byItem[itemID]
    local others = GetOthersIndex()[itemID]
    if not own and not others then
        return nil
    end
    local uses = { own = {}, others = {} }
    for _, use in ipairs(own or {}) do
        uses.own[#uses.own + 1] = Flatten(use)
    end
    for _, use in ipairs(others or {}) do
        uses.others[#uses.others + 1] = Flatten(use)
    end
    return uses
end

-- Why a recording is no word on every recipe of its profession, nil where it is one:
--   "filtered": it was made from a list with a filter on, which leaves recipes out,
--   "old":      it is from before a recipe's optional slots were written down.
local function RecordingGap(entry)
    if entry.complete ~= true then
        return "filtered"
    end
    local version = CaerdonRecipe.GetOptionalSlotsVersion and CaerdonRecipe:GetOptionalSlotsVersion() or 0
    if type(entry.version) ~= "number" or entry.version < version then
        return "old"
    end
    return nil
end

local function SortUnread(a, b)
    if a.isPlayer ~= b.isPlayer then
        return a.isPlayer
    elseif a.toon ~= b.toon then
        return a.toon < b.toon
    end
    return a.professionName < b.professionName
end

-- The professions of the realm's toons whose recipes are not all known here, which is what
-- keeps a trade good from being called one that no recipe takes:
--   { { toon, isPlayer, professionName, why = "never" | "filtered" | "old" } ... }
-- the played toon first, then by name. "never": the toon has the profession and no recording
-- of it; the other two are RecordingGap's. A profession the player chose "nothing" for counts
-- for nothing and is not asked for. A toon's professions are the ones its saved ranks name
-- (CaerdonToons:GetToons), and the played toon's also the ones the client names now.
-- Names toons, so it is for the settings page and the export; a verdict reads the number
-- alone (GetUnusedFacts).
function CaerdonIngredients:GetUnreadProfessions()
    -- The played toon's professions as they are now, which drops the list where they are
    -- no longer what it was made from.
    local built = GetIndex()
    if unread then
        return unread
    end
    local found, seen = {}, {}
    local realm = CaerdonRecipe and CaerdonRecipe.GetRealmRecordedRecipes and CaerdonRecipe:GetRealmRecordedRecipes() or {}
    local function Consider(toonName, isPlayer, professionName)
        local key = tostring(toonName) .. "\n" .. tostring(professionName)
        if seen[key] then
            return
        end
        seen[key] = true
        local recordings = realm[toonName]
        local entry = type(recordings) == "table" and recordings[professionName] or nil
        local why = "never"
        if type(entry) == "table" and type(entry.recipes) == "table" then
            why = RecordingGap(entry)
        end
        if why then
            found[#found + 1] = { toon = toonName, isPlayer = isPlayer == true, professionName = professionName, why = why }
        end
    end
    local playerName = CaerdonAPI:GetToonKey()
    if CaerdonToons and CaerdonToons.GetToons then
        for _, toon in ipairs(CaerdonToons:GetToons()) do
            for _, profession in ipairs(toon.professions) do
                if profession.counts and not NO_RECIPE_LIST[profession.skillLine] then
                    Consider(toon.name, toon.isPlayer, profession.name)
                end
            end
        end
    end
    -- The played toon as the client has it now: a profession learned this session, and one
    -- whose recording is filed under the name it has now.
    if playerName then
        for _, professionName in ipairs(built.notRecorded) do
            Consider(playerName, true, professionName)
        end
        for professionName, entry in pairs(built.recorded) do
            local key = playerName .. "\n" .. professionName
            if built.modes[professionName] ~= "none" and not seen[key] then
                seen[key] = true
                local why = RecordingGap(entry)
                if why then
                    found[#found + 1] = { toon = playerName, isPlayer = true, professionName = professionName, why = why }
                end
            end
        end
    end
    table.sort(found, SortUnread)
    unread = found
    return unread
end

local function GetOptionalItems()
    if not optionalItems then
        optionalItems = {}
        local realm = CaerdonRecipe and CaerdonRecipe.GetRealmRecordedRecipes and CaerdonRecipe:GetRealmRecordedRecipes() or {}
        for _, professions in pairs(realm) do
            for _, entry in pairs(professions) do
                if type(entry) == "table" and type(entry.recipes) == "table" then
                    for _, recipe in pairs(entry.recipes) do
                        if type(recipe) == "table" and type(recipe.optional) == "table" then
                            for itemID in pairs(recipe.optional) do
                                optionalItems[itemID] = true
                            end
                        end
                    end
                end
            end
        end
    end
    return optionalItems
end

-- What the saved recordings say of whether an item is one no recipe has a place for, beyond
-- the recipes that need it (GetRecordedUses):
--   { heldBack = how many professions are still to read (GetUnreadProfessions): above 0
--                nothing is said of any item,
--     optional = an optional slot of a recorded recipe takes it, whichever toon's and
--                whether or not its profession counts: no recipe needs it, and it is not an
--                item that no recipe has a place for }
-- Read from saved variables like GetRecordedUses, and kept by the recorder the same way
-- (CaerdonWardrobe_Tests/RecordKeys.lua, SEAMS): it names no toon.
function CaerdonIngredients:GetUnusedFacts(itemID)
    return { heldBack = #self:GetUnreadProfessions(), optional = GetOptionalItems()[itemID] == true }
end

-- The toons an ingredient is for, the one it would be sent to first (author decision): those
-- a recipe that takes it would give skill, the highest rank of the profession first; then
-- those it merely counts for, the same way. Ties by name. The tooltip's rows and the mail
-- list both read the list in this order.
local function SortToons(a, b)
    if a.givesSkill ~= b.givesSkill then
        return a.givesSkill
    end
    local aRank, bRank = tonumber(a.rank) or 0, tonumber(b.rank) or 0
    if aRank ~= bRank then
        return aRank > bRank
    elseif a.name ~= b.name then
        return a.name < b.name
    end
    return a.professionName < b.professionName
end

-- Which of this toon's recipes that count is the one to name as what an ingredient is kept
-- for (GetItemInfo's keptFor): the lower the better, and of two alike the first in the list's
-- order (profession, then name). One the toon can make now before one still to learn; of
-- those a favorite, which the player picked; then one that gives skill; then any other that
-- counts by itself; last a recipe that only counts for what it makes (feeds).
local function NameOrder(recipe)
    if not recipe.learned then
        return recipe.favorite and 4 or 5
    elseif recipe.favorite then
        return 0
    elseif recipe.feeds then
        return 3
    end
    return recipe.state == "skill" and 1 or 2
end

-- nil when no recorded recipe takes the item, otherwise
--   { recipes = { this toon's: { professionName, recipeID, name, quantity, learned, favorite,
--                   difficulty, difficultyName, canSkillUp, skillUps, maxTrivialLevel, sourceType,
--                   recordedRank = the toon's rank when the difficulty was said,
--                   rankNow = its rank now, where the reading is by rank (ReadRecipe), maxRank,
--                   mode = which recipes of its profession count,
--                   state = "skill" / "capped" / "gray" / nil (ReadRecipe),
--                   feeds = the recipe that counts and takes what it makes,
--                   isUse = it counts: true / false / nil (Judge), reading = the same in words } ... },
--     hasUse = one of them counts,
--     keptFor = { { professionName, recipeID, name, learned, favorite, feeds, count, more } ... }
--                   per profession of the toon's with a recipe that counts: the one of them
--                   to name as what the item is kept for (NameOrder), how many of the
--                   profession's count and how many more than the one named that is. The
--                   profession with the most first, then the one with the better recipe to
--                   name, then by name; nil where none counts,
--     undecided = how many nothing says of whether they count,
--     isOutgrown = this toon's recipes take it and none of them counts,
--     isUnused = no recipe of this toon's takes it and none of another toon's counts for it
--                   or is undecided: only recipes that count for nothing take it,
--     others = { other toons': { toon, toonRank, professionName, recipeID, name, quantity,
--                   learned, favorite, mode, state, isUse, reading } ... },
--     wantedBy = { { name, professionName, rank, recipe = the first of its recipes that counts,
--                   givesSkill = one of them gives it skill } ... } the toons a recipe that
--                   takes it counts for,
--     setAside = { this toon's recipes of a profession that counts for nothing, as in
--                   recipes: they are in none of the counts above },
--     othersSetAside = { the same of the other toons', as in others } }
-- Where every recipe that takes the item is of a profession that counts for nothing, the
-- lists are empty and the item is judged as one no recorded recipe takes.
function CaerdonIngredients:GetItemInfo(itemID)
    if not itemID then
        return nil
    end
    local uses = self:GetRecordedUses(itemID)
    if type(uses) ~= "table" then
        return nil
    end

    local info = { recipes = {}, hasUse = false, undecided = 0, others = {}, wantedBy = {},
        setAside = {}, othersSetAside = {} }
    for _, fact in ipairs(uses.own or {}) do
        local isUse, state, difficultyName, reading, mode = Judge(fact)
        local list = mode == "none" and info.setAside or info.recipes
        list[#list + 1] = {
            professionName = fact.professionName,
            recipeID = fact.recipeID,
            name = fact.name,
            quantity = fact.quantity,
            learned = fact.learned,
            favorite = fact.favorite == true,
            difficulty = fact.difficulty,
            difficultyName = difficultyName,
            canSkillUp = fact.canSkillUp,
            skillUps = fact.skillUps,
            maxTrivialLevel = fact.maxTrivialLevel,
            sourceType = fact.sourceType,
            recordedRank = fact.recordedRank,
            rankNow = fact.rank,
            maxRank = fact.maxRank,
            mode = mode,
            state = state,
            feeds = fact.feeds,
            isUse = isUse,
            reading = reading,
        }
        if mode == "none" then
            -- Counted nowhere.
        elseif isUse then
            info.hasUse = true
        elseif isUse == nil then
            info.undecided = info.undecided + 1
        end
    end
    info.isOutgrown = #info.recipes > 0 and not info.hasUse and info.undecided == 0

    local byProfession = {}
    for _, recipe in ipairs(info.recipes) do
        if recipe.isUse == true then
            local kept = byProfession[recipe.professionName]
            if not kept then
                kept = { professionName = recipe.professionName, count = 0 }
                byProfession[recipe.professionName] = kept
                info.keptFor = info.keptFor or {}
                info.keptFor[#info.keptFor + 1] = kept
            end
            kept.count = kept.count + 1
            local order = NameOrder(recipe)
            if not kept.order or order < kept.order then
                kept.order, kept.recipeID, kept.name = order, recipe.recipeID, recipe.name
                kept.learned, kept.favorite, kept.feeds = recipe.learned == true, recipe.favorite == true, recipe.feeds
            end
        end
    end
    if info.keptFor then
        -- The profession with the most recipes that count first; of two with as many, the one
        -- whose named recipe is the better reason (one the toon can make before one still to
        -- learn), then by name.
        table.sort(info.keptFor, function(a, b)
            if a.count ~= b.count then
                return a.count > b.count
            elseif a.order ~= b.order then
                return a.order < b.order
            end
            return tostring(a.professionName) < tostring(b.professionName)
        end)
        for _, kept in ipairs(info.keptFor) do
            kept.more, kept.order = kept.count - 1, nil
        end
    end

    local wanted = {}
    local othersUndecided = 0
    for _, fact in ipairs(uses.others or {}) do
        local isUse, state, _, reading, mode = Judge(fact)
        if mode ~= "none" and isUse == nil then
            othersUndecided = othersUndecided + 1
        end
        local list = mode == "none" and info.othersSetAside or info.others
        list[#list + 1] = {
            toon = fact.toon,
            toonRank = fact.toonRank,
            professionName = fact.professionName,
            recipeID = fact.recipeID,
            name = fact.name,
            quantity = fact.quantity,
            learned = fact.learned,
            favorite = fact.favorite == true,
            mode = mode,
            state = state,
            isUse = isUse,
            reading = reading,
        }
        if isUse then
            local key = tostring(fact.toon) .. "\n" .. tostring(fact.professionName)
            local who = wanted[key]
            if not who then
                who = { name = tostring(fact.toon), professionName = tostring(fact.professionName),
                    rank = fact.toonRank, recipe = fact.name, givesSkill = false }
                wanted[key] = who
                info.wantedBy[#info.wantedBy + 1] = who
            end
            if state == "skill" then
                who.givesSkill = true
            end
        end
    end
    table.sort(info.wantedBy, SortToons)
    info.isUnused = #info.recipes == 0 and #info.wantedBy == 0 and othersUndecided == 0
    return info
end

-- The icon of one of this toon's professions, by the name it has now: the client's own, as
-- its professions book shows it (GetProfessionInfo's second value, in both flavors' book).
-- nil for a name that is not a profession of the toon's. For the mark on an ingredient the
-- toon keeps and the tooltip rows that name what it is kept for; no verdict is made from it.
function CaerdonIngredients:GetProfessionIcon(professionName)
    return professionName and GetIndex().icons[professionName] or nil
end

-- The skill line of one of this toon's professions, by the name it has now: the number that
-- says which profession it is in any language, for an icon theme's own picture of it
-- (NS.IconThemes). nil for a name that is not a profession of the toon's.
function CaerdonIngredients:GetProfessionSkillLine(professionName)
    return professionName and GetIndex().lines[professionName] or nil
end

-- changed: what the refresh is about (CaerdonWardrobe:RefreshItems), nil for anything. The
-- index follows from the recordings and from the toon's professions and their ranks. A
-- recording drops it by itself (OnRecipesRecorded), and neither a change of clothes nor
-- something learned changes a profession or a rank, so a refresh about one of those keeps it
-- unasked. After any other it is held against the professions and ranks as they are when it
-- is next used (GetIndex), and kept where they are what it was made from.
-- The other toons' index is kept for the session whatever the refresh.
function CaerdonIngredients:InvalidateCaches(changed)
    if changed == "worn" or changed == "collection" then
        return
    end
    indexUnchecked = index ~= nil
end

-- itemID -> "use" | "gray" | "undecided", for every item this toon's recorded recipes take.
-- One that only recipes of a profession that counts for nothing take is none of them, and
-- not in it.
local function Summarize(built)
    local summary = {}
    for itemID, uses in pairs(built.byItem) do
        local state
        for _, use in ipairs(uses) do
            if use.mode ~= "none" then
                local isUse = use.counts
                if isUse ~= true and use.feeds then
                    isUse = true
                end
                if isUse then
                    state = "use"
                    break
                elseif isUse == nil then
                    state = "undecided"
                else
                    state = state or "gray"
                end
            end
        end
        summary[itemID] = state
    end
    return summary
end

-- The player chose which recipes of a toon's profession count, or had a toon forgotten
-- (CaerdonToons, which asks for the refresh itself). Both lists are made again when next
-- asked: this toon's holds which of its recipes count, and the other toons' is otherwise
-- kept for the session.
function CaerdonIngredients:OnToonsChanged()
    index, indexUnchecked, othersIndex = nil, false, nil
    unread, optionalItems = nil, nil
end

-- types/RecipeMixin.lua wrote a recording, or marked a recorded recipe as learned or as a
-- favorite. A verdict
-- is kept per item link, so the items are judged again when what a recording says about one
-- of them is no longer what the last one said: in practice a profession's first recording.
-- With no index there is nothing to compare, and neither with one no item was asked of since
-- the last refresh: no verdict on screen was made from it.
-- The same for what is still to read (GetUnreadProfessions), where that was asked for: the
-- recording that leaves nothing to read is what lets a trade good be called unused, and one
-- that names an item in an optional slot takes that from it.
function CaerdonIngredients:OnRecipesRecorded()
    local before = not indexUnchecked and index or nil
    local unreadBefore, optionalBefore = unread, optionalItems
    index, indexUnchecked = nil, false
    unread, optionalItems = nil, nil
    if unreadBefore then
        local detail
        local left = #self:GetUnreadProfessions()
        if (#unreadBefore > 0) ~= (left > 0) then
            detail = string.format("professions still to read: %d -> %d", #unreadBefore, left)
        elseif optionalBefore and left == 0 then
            for itemID in pairs(GetOptionalItems()) do
                if not optionalBefore[itemID] then
                    detail = string.format("item %s: in an optional slot", tostring(itemID))
                    break
                end
            end
        end
        if detail and CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("recipes recorded", detail)
            return
        end
    end
    if not before then
        return
    end
    local was, is = Summarize(before), Summarize(GetIndex())
    local changed
    for itemID, state in pairs(is) do
        if was[itemID] ~= state then
            changed = itemID
            break
        end
    end
    if not changed then
        for itemID in pairs(was) do
            if is[itemID] == nil then
                changed = itemID
                break
            end
        end
    end
    if changed and CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
        CaerdonWardrobe:RefreshItems("recipes recorded",
            string.format("item %s: %s -> %s", tostring(changed), tostring(was[changed]), tostring(is[changed])))
    end
end

-- For the Debug Frame export: what is recorded for this toon, and what the client says right
-- now about each of this toon's recipes that take the item (it answers for one profession at a
-- time, which is why the recordings exist).
function CaerdonIngredients:GetDebugState(itemID)
    local built = GetIndex()
    local state = { recorded = {}, notRecorded = built.notRecorded, dropped = built.dropped,
        setAside = built.setAside, modes = built.modes, clientNow = {}, indexBuilds = indexBuilds,
        indexKept = indexKept }

    local stats = CaerdonRecipe and CaerdonRecipe.GetRecordingStats and CaerdonRecipe:GetRecordingStats() or {}
    for professionName, entry in pairs(built.recorded) do
        local count, learned, favorites = 0, 0, 0
        for _, recipe in pairs(entry.recipes) do
            count = count + 1
            if type(recipe) == "table" and recipe.learned then
                learned = learned + 1
            end
            if type(recipe) == "table" and recipe.favorite == true then
                favorites = favorites + 1
            end
        end
        local rankNow = CaerdonRecipe.GetSavedRank and
            (CaerdonRecipe:GetSavedRank(entry.line) or CaerdonRecipe:GetSavedRank(professionName))
        local line = string.format("%s: %d recipes, %d known, %s, %s list, said at rank %s of %s (%s), rank now %s",
            professionName, count, learned,
            type(entry.version) == "number" and entry.version >= 2 and (favorites .. " favorites") or
                "favorites and products not read yet",
            entry.complete and "the whole" or "a filtered",
            tostring(entry.rank), tostring(entry.maxRank), tostring(entry.line), tostring(rankNow))
        local cap = built.atCap[professionName]
        if cap then
            line = line .. string.format(cap.open and ", at a cap of %d that can still be raised (a recipe is gray from %d or above)" or
                ", at a cap of %d, the last by its list (no recipe is gray from %d or above)", cap.cap, cap.cap + CAP_STEP)
        end
        local session = stats[professionName]
        if session then
            line = line .. string.format("; this session: %d recipes and %d schematics read in %.1f ms",
                session.recipes, session.schematics, session.ms)
        else
            line = line .. "; not opened this session"
        end
        state.recorded[#state.recorded + 1] = line
    end
    table.sort(state.recorded)

    if itemID then
        for _, use in ipairs(built.byItem[itemID] or {}) do
            local now = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(use.recipeID)
            if type(now) == "table" then
                state.clientNow[use.recipeID] = string.format(
                    "learned %s, favorite %s, difficulty %s, canSkillUp %s, numSkillUps %s, maxTrivialLevel %s, sourceType %s, disabled %s (%s)",
                    tostring(now.learned), tostring(now.favorite), tostring(now.relativeDifficulty),
                    tostring(now.canSkillUp), tostring(now.numSkillUps), tostring(now.maxTrivialLevel),
                    tostring(now.sourceType), tostring(now.disabled), tostring(now.disabledReason))
                -- The skill line the recipe belongs to and the toon's rank in it: one line per
                -- profession on WoW Forever, one per expansion on retail, where a line the toon
                -- never trained is the case nothing has shown yet.
                if C_TradeSkillUI.GetProfessionInfoByRecipeID then
                    local ok, line = pcall(C_TradeSkillUI.GetProfessionInfoByRecipeID, use.recipeID)
                    state.clientNow[use.recipeID] = state.clientNow[use.recipeID] .. "; line: " ..
                        (ok and type(line) == "table" and string.format("%s (%s) rank %s of %s", tostring(line.professionName),
                            tostring(line.professionID), tostring(line.skillLevel), tostring(line.maxSkillLevel)) or "no answer")
                end
                -- Where a recipe that is not learned comes from, which Blizzard's recipe form
                -- shows for one. Whether a toon can ever learn a recipe is not in its info.
                if not use.recipe.learned and C_TradeSkillUI.GetRecipeSourceText then
                    local ok, source = pcall(C_TradeSkillUI.GetRecipeSourceText, use.recipeID)
                    state.clientNow[use.recipeID] = state.clientNow[use.recipeID] .. "; source: " ..
                        (ok and type(source) == "string" and source ~= "" and source:gsub("%s+", " ") or "no answer")
                end
            else
                state.clientNow[use.recipeID] = "no answer"
            end
        end
    end

    return state
end
