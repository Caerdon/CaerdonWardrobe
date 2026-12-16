-- AllTheThings as a source of quest data (CaerdonQuestSourceATT.lua): which quests take an
-- item, and whether the toon can still take them, read from AllTheThings' own tables while it
-- is loaded. Alone, as on retail, and beside QuestieDB, as on WoW Forever.
--
-- The game and AllTheThings are hand-made. The stand-in for AllTheThings has the functions and
-- the shapes its source has (5.4.16, src/Cache.lua and src/Classes/Quests.lua): GetRawField and
-- GetRawFieldContainer over its caches "questID", "itemIDAsCost" and "qItemID",
-- GetRelativeValue up the parents, AddEventHandler, and quests as tables with key = "questID"
-- and the raw fields cost, qis, qss, qgs, providers, lvl, races, r, c, u, e, sourceQuests,
-- altQuests, lc, isBreadcrumb and nextQuests, the repeating flags, minReputation and
-- maxReputation. It proves what the addon does with such data, and nothing about AllTheThings
-- itself: no client has run this.
--
-- Real code: the addon's item side, features/DebugFrame.lua and features/Tooltip.lua, Blizzard's
-- base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local QUEST_LINE = { text = "Quest Item", type = 20, bonding = 0 }
    local function QuestItem(name)
        return { name = name, quality = 1, level = 1, minLevel = 0, type = "Quest", subType = "Quest", stack = 1,
            equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 0, classID = 12, subClassID = 0, bindType = 4,
            tooltip = { QUEST_LINE } }
    end

    local CLOTH, FANG, BANNER, LATER, GONE, DAILY, NOTE, HIDDEN, EAR, PSALM, DONE, FAR, YOUNG, ELVEN, EITHER, SEAL =
        994001, 994002, 994003, 994004, 994005, 994006, 994007, 994008, 994009, 994010, 994011, 994012, 994013,
        994014, 994015, 994016
    local SLIP, SUMMONS = 994017, 994018
    -- The items of quests with a mark of reputation, and the factions: two ordinary ones, a
    -- friendship and one with renown.
    local FEATHER, SIGIL, BADGE, GIFT, CHARM, RELIC = 994019, 994020, 994021, 994022, 994023, 994024
    -- Handed in for a quest AllTheThings has no level for.
    local TRINKET = 994025
    -- Handed in for a quest that can be done again, whose chain the toon is past.
    local ELIXIR = 994026
    -- For a quest that is no longer offered, and for one the toon has outleveled, by QuestieDB.
    local VIAL, RIBBON = 994027, 994028
    -- Handed in for a quest AllTheThings lists inside another quest.
    local FLASK = 994029
    -- AllTheThings' own word on what ends a quest and on what starts it: handed in for a quest
    -- locked once another is done, for one locked by a spell, for one locked by both of two,
    -- for one locked at a standing, and for a breadcrumb that leads to the first.
    local PASS, SCROLL, PAIR, PEACE, LETTER = 994030, 994031, 994032, 994033, 994034
    -- A quest only a map starts, which takes a draught that is no quest item; one a key starts
    -- that an object provides as well, which takes an oil; and one a tome starts that names
    -- who it is turned in to, which takes a tonic.
    local MAP, DRAUGHT, KEY, OIL = 994035, 994036, 994037, 994038
    local TOME, TONIC = 994044, 994045
    -- Handed in for a quest under a header of level 60, and for one listed inside a quest of
    -- other races.
    local MEDAL, LEAF = 994039, 994040
    -- Handed in for a quest locked by a toy collected.
    local WHISTLE = 994041
    -- A scrip one quest hands over and one that can be done again takes; a stamp one quest is
    -- paid with and one that can be done again is paid with too.
    local SCRIP, STAMP = 994042, 994043
    local FURBOLGS, CLAN, FARMER, COUNCIL = 576, 471, 1273, 2507
    local FLOORS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000, 43000 }
    local STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
    local FACTION_NAMES = { [FURBOLGS] = "The Furbolgs", [CLAN] = "The Clan" }
    local ITEMS = {
        -- Starts a quest that can be done again, and one of the other faction.
        [SLIP] = QuestItem("Daily Slip"),
        [SUMMONS] = QuestItem("Horde Summons"),
        -- No quest item by its class: only a quest that takes it gives it the quest icon.
        [CLOTH] = { name = "Bolt of Cloth", quality = 1, level = 20, minLevel = 0, type = "Miscellaneous",
            subType = "Other", stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 100, classID = 15,
            subClassID = 4, bindType = 0, tooltip = {} },
        [FANG] = QuestItem("Wolf Fang"),
        [BANNER] = QuestItem("Horde Banner"),
        [LATER] = QuestItem("Later Token"),
        [GONE] = QuestItem("Token of a Removed Quest"),
        [DAILY] = QuestItem("Daily Token"),
        [NOTE] = QuestItem("Strange Note"),
        [HIDDEN] = QuestItem("Trigger Token"),
        [EAR] = QuestItem("Gnoll Ear"),
        [PSALM] = QuestItem("Priest's Psalm"),
        [DONE] = QuestItem("Token of a Finished Quest"),
        [FAR] = QuestItem("Far Token"),
        [YOUNG] = QuestItem("Token of Youth"),
        [ELVEN] = QuestItem("Elven Token"),
        [EITHER] = QuestItem("Token of Two Paths"),
        -- Handed in at the fifth step of a chain.
        [SEAL] = QuestItem("Seal for the Fifth Step"),
        [FEATHER] = QuestItem("Feather for the Furbolgs"),
        -- Taken by a turn-in for the furbolgs and by a quest beyond the range of levels.
        [994046] = QuestItem("Quill for the Furbolgs"),
        [SIGIL] = QuestItem("Sigil for the Furbolgs"),
        [BADGE] = QuestItem("Badge of the Clan"),
        [GIFT] = QuestItem("Gift for the Farmer"),
        [CHARM] = QuestItem("Charm for the Farmer"),
        [RELIC] = QuestItem("Relic for the Council"),
        [TRINKET] = QuestItem("Trinket for the Child"),
        [ELIXIR] = QuestItem("Elixir for the Grave"),
        [VIAL] = QuestItem("Vial for the Road"),
        [RIBBON] = QuestItem("Ribbon of Youth"),
        [FLASK] = QuestItem("Flask for the Seer"),
        [PASS] = QuestItem("Pass for the Gate"),
        [SCROLL] = QuestItem("Scroll of a Lesson"),
        [PAIR] = QuestItem("Token of Two Locks"),
        [PEACE] = QuestItem("Offering of Peace"),
        [LETTER] = QuestItem("Letter to the Gate"),
        [MAP] = QuestItem("Torn Map"),
        [DRAUGHT] = { name = "Draught for the Diver", quality = 1, level = 20, minLevel = 0, type = "Miscellaneous",
            subType = "Other", stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 100, classID = 15,
            subClassID = 4, bindType = 0, tooltip = {} },
        [KEY] = QuestItem("Rusty Key"),
        [OIL] = { name = "Oil for the Lock", quality = 1, level = 20, minLevel = 0, type = "Miscellaneous",
            subType = "Other", stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 100, classID = 15,
            subClassID = 4, bindType = 0, tooltip = {} },
        [MEDAL] = QuestItem("Medal of the Valley"),
        [LEAF] = QuestItem("Leaf of the Grove"),
        [WHISTLE] = QuestItem("Whistle for the Fair"),
        [TOME] = QuestItem("Old Tome"),
        [TONIC] = { name = "Tonic for the Reader", quality = 1, level = 20, minLevel = 0, type = "Miscellaneous",
            subType = "Other", stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 100, classID = 15,
            subClassID = 4, bindType = 0, tooltip = {} },
        [SCRIP] = QuestItem("Library Scrip"),
        [STAMP] = QuestItem("Stamp of the Guild"),
    }

    -- AllTheThings' data, as its caches hold it.
    local function Quest(questID, fields)
        fields.questID = questID
        fields.key = "questID"
        return fields
    end
    local hiddenHeader = { key = "headerID", _hqt = true }
    local eventHeader = { key = "headerID", e = 7 }
    local valleyHeader = { key = "mapID", lvl = 60 }
    local QUESTS = {
        [9101] = Quest(9101, { cost = { { "i", CLOTH, 20 } }, lvl = 30 }),
        [9102] = Quest(9102, { qis = { FANG }, lvl = 30 }),
        [9103] = Quest(9103, { cost = { { "i", BANNER, 1 } }, r = 1 }),
        [9104] = Quest(9104, { cost = { { "i", LATER, 1 } }, sourceQuests = { 9199, -5 } }),
        [9105] = Quest(9105, { cost = { { "i", GONE, 1 } }, u = 2 }),
        [9106] = Quest(9106, { cost = { { "i", DAILY, 1 } }, isDaily = 1 }),
        [9107] = Quest(9107, { providers = { { "i", NOTE }, { "n", 77 } } }),
        [9108] = Quest(9108, { cost = { { "i", HIDDEN, 1 } }, parent = hiddenHeader }),
        [9109] = Quest(9109, { lvl = 30 }),
        [9110] = Quest(9110, { cost = { { "i", PSALM, 1 } }, c = { 5 } }),
        [9111] = Quest(9111, { cost = { { "i", DONE, 1 } } }),
        [9112] = Quest(9112, { cost = { { "i", FAR, 1 } }, lvl = 60 }),
        [9113] = Quest(9113, { cost = { { "i", YOUNG, 1 } }, lvl = { 10, 20 } }),
        [9114] = Quest(9114, { cost = { { "i", ELVEN, 1 } }, races = { 4, 10 } }),
        [9115] = Quest(9115, { cost = { { "i", EITHER, 1 } }, altQuests = { 9116 } }),
        [9116] = Quest(9116, {}),
        [9117] = Quest(9117, { providers = { { "i", SLIP } }, isDaily = 1 }),
        [9118] = Quest(9118, { providers = { { "i", SUMMONS } }, r = 1, isDaily = 1 }),
        [9199] = Quest(9199, {}),
        -- A chain of five; the last takes the seal. Its fourth step asks for one of two.
        [9131] = Quest(9131, {}),
        [9132] = Quest(9132, { sourceQuests = { 9131 } }),
        [9133] = Quest(9133, { sourceQuests = { 9132 } }),
        [9134] = Quest(9134, { sourceQuests = { 9133, 9139 }, sqreq = 1 }),
        [9135] = Quest(9135, { cost = { { "i", SEAL, 1 } }, sourceQuests = { 9134 }, lvl = 60 }),
        [9139] = Quest(9139, {}),
        -- An event's quest that takes the cloth too.
        [9120] = Quest(9120, { cost = { { "i", CLOTH, 5 } }, parent = eventHeader }),
        -- Marks of reputation. A turn-in that is a way to gain reputation up to Revered, and one
        -- up to Exalted; a quest that asks for Friendly; a daily for a friendship up to its
        -- last rank, and one up to its third; a quest that asks for a renown level.
        [9141] = Quest(9141, { cost = { { "i", FEATHER, 5 } }, repeatable = 1, maxReputation = { FURBOLGS, 21000 } }),
        [9142] = Quest(9142, { cost = { { "i", SIGIL, 1 } }, repeatable = 1, maxReputation = { FURBOLGS, 42000 } }),
        [9147] = Quest(9147, { cost = { { "i", 994046, 5 } }, repeatable = 1, maxReputation = { FURBOLGS, 21000 } }),
        [9148] = Quest(9148, { cost = { { "i", 994046, 1 } }, lvl = 60 }),
        [9143] = Quest(9143, { cost = { { "i", BADGE, 1 } }, lvl = 30, minReputation = { CLAN, 3000 } }),
        [9144] = Quest(9144, { cost = { { "i", GIFT, 1 } }, isDaily = 1, maxReputation = { FARMER, 6 } }),
        [9145] = Quest(9145, { cost = { { "i", CHARM, 1 } }, isDaily = 1, maxReputation = { FARMER, 3 } }),
        [9146] = Quest(9146, { cost = { { "i", RELIC, 1 } }, lvl = 30, minReputation = { COUNCIL, 12 } }),
        -- No level it asks for: the other source of quest data has one.
        [9150] = Quest(9150, { cost = { { "i", TRINKET, 1 } } }),
        -- One that can be done again, with nothing here that says its chain has gone on.
        [9160] = Quest(9160, { cost = { { "i", ELIXIR, 1 } }, repeatable = 1, lvl = 28 }),
        [9162] = Quest(9162, { cost = { { "i", VIAL, 1 } }, lvl = 30 }),
        [9163] = Quest(9163, { cost = { { "i", RIBBON, 1 } }, repeatable = 1, lvl = 28 }),
        -- A quest and the one listed inside it, which can be done again while it lasts.
        [9170] = Quest(9170, { lvl = 30 }),
        [9171] = Quest(9171, { cost = { { "i", FLASK, 1 } }, repeatable = 1 }),
        -- Lock criteria: one of one, two of two, a standing (Friendly with the clan), and a
        -- breadcrumb whose next quest is the first of them.
        [9180] = Quest(9180, { cost = { { "i", PASS, 1 } }, lvl = 30, lc = { 1, "questID", 9181 } }),
        [9181] = Quest(9181, {}),
        [9182] = Quest(9182, { cost = { { "i", SCROLL, 1 } }, lvl = 30, lc = { 1, "spellID", 4242 } }),
        [9183] = Quest(9183, { cost = { { "i", PAIR, 1 } }, lvl = 30, lc = { 2, "questID", 9181, "spellID", 4242 } }),
        [9184] = Quest(9184, { cost = { { "i", PEACE, 1 } }, lvl = 30, lc = { 1, "factionID", CLAN + 0.5 } }),
        [9185] = Quest(9185, { cost = { { "i", LETTER, 1 } }, lvl = 30, isBreadcrumb = 1, nextQuests = { 9180 } }),
        -- What starts a quest: an item alone, an item beside an object that provides it, and
        -- an item beside a quest giver, who on such a quest is where it is turned in.
        [9186] = Quest(9186, { cost = { { "i", DRAUGHT, 1 } }, lvl = 30, qss = { MAP } }),
        [9187] = Quest(9187, { cost = { { "i", OIL, 1 } }, lvl = 30, qss = { KEY }, providers = { { "o", 77 } } }),
        [9196] = Quest(9196, { cost = { { "i", TONIC, 1 } }, lvl = 30, qss = { TOME }, qgs = { 78 } }),
        -- What a header above a quest asks: a level, and the races of the quest it is inside.
        [9188] = Quest(9188, { cost = { { "i", MEDAL, 1 } }, parent = valleyHeader }),
        [9189] = Quest(9189, { lvl = 30, races = { 4, 10 } }),
        [9190] = Quest(9190, { cost = { { "i", LEAF, 1 } } }),
        [9191] = Quest(9191, { cost = { { "i", WHISTLE, 1 } }, lvl = 30, lc = { 1, "toyID", 995500 } }),
        -- A quest's own item, in two quests' lists; and an item two quests are paid with.
        [9192] = Quest(9192, { qis = { SCRIP }, lvl = 30 }),
        [9193] = Quest(9193, { qis = { SCRIP }, repeatable = 1, lvl = 30 }),
        [9194] = Quest(9194, { cost = { { "i", STAMP, 1 } }, lvl = 30 }),
        [9195] = Quest(9195, { cost = { { "i", STAMP, 1 } }, repeatable = 1, lvl = 30 }),
    }
    QUESTS[9171].parent = QUESTS[9170]
    QUESTS[9190].parent = QUESTS[9189]
    -- A quest's objective names the item, and its parent is the quest (WoW Forever's data).
    local earObjective = { key = "objectiveID", objectiveID = 1, parent = QUESTS[9109], providers = { { "i", EAR } } }
    -- A vendor's ware costs the cloth as well, and is no quest.
    local vendorWare = { key = "itemID", itemID = 995000, cost = { { "i", CLOTH, 2 } } }

    local function Caches()
        local caches = { questID = {}, itemIDAsCost = {}, qItemID = {} }
        for questID, quest in pairs(QUESTS) do
            caches.questID[questID] = { quest }
            for _, entry in pairs(type(quest.cost) == "table" and quest.cost or {}) do
                if entry[1] == "i" then
                    caches.itemIDAsCost[entry[2]] = caches.itemIDAsCost[entry[2]] or {}
                    table.insert(caches.itemIDAsCost[entry[2]], quest)
                end
            end
            for _, entry in pairs(quest.providers or {}) do
                if entry[1] == "i" then
                    caches.itemIDAsCost[entry[2]] = caches.itemIDAsCost[entry[2]] or {}
                    table.insert(caches.itemIDAsCost[entry[2]], quest)
                end
            end
            for _, itemID in pairs(quest.qis or {}) do
                caches.qItemID[itemID] = caches.qItemID[itemID] or {}
                table.insert(caches.qItemID[itemID], quest)
            end
            -- An item that starts a quest is filed under both (its cacheQuestStarterItem).
            for _, itemID in pairs(quest.qss or {}) do
                for _, field in ipairs({ "itemIDAsCost", "qItemID" }) do
                    caches[field][itemID] = caches[field][itemID] or {}
                    table.insert(caches[field][itemID], quest)
                end
            end
        end
        caches.itemIDAsCost[EAR] = { earObjective }
        table.insert(caches.itemIDAsCost[CLOTH], 1, vendorWare)
        return caches
    end

    -- A world: the game, AllTheThings in it, and the addon. questie: the quests QuestieDB has.
    local function World(flavor, questie)
        local world = { ready = true, handlers = {}, completed = {}, onQuest = {}, trivial = {}, haveData = {}, levels = {},
            caches = Caches(), walks = {},
            -- What the toon holds of an item, and the spells it knows.
            held = {}, spells = {}, toys = {},
            -- Where the toon stands: the points with an ordinary faction, the rank of a
            -- friendship (of six), the level with a faction that has renown (of 25).
            points = { [FURBOLGS] = 9000, [CLAN] = 0 }, ranks = { [FARMER] = 4 }, renown = { [COUNCIL] = 10 } }
        local game = H.StockGame(TOON, ITEMS)
        local app = {}
        function app.GetRawField(field, id)
            local walk = field .. ":" .. tostring(id)
            world.walks[walk] = (world.walks[walk] or 0) + 1
            local cache = world.ready and world.caches[field]
            return cache and cache[id] or nil
        end
        function app.GetRawFieldContainer(field)
            return world.ready and world.caches[field] or nil
        end
        function app.GetRelativeValue(group, field)
            while type(group) == "table" do
                local value = rawget(group, field)
                if value ~= nil then
                    return value
                end
                group = rawget(group, "parent")
            end
        end
        function app.AddEventHandler(name, handler)
            world.handlers[#world.handlers + 1] = { name = name, handler = handler }
        end
        world.app = app
        game:Set("AllTheThings", app)
        if questie then
            local ids = {}
            for questID in pairs(questie) do
                ids[#ids + 1] = questID
            end
            table.sort(ids)
            game:Set("LibQuestieDB.RequireContract", function() return true end)
            game:Set("LibQuestieDB.Quest.GetAllIds", function() return ids end)
            game:Set("LibQuestieDB.Quest.Get", function(questID, field) return questie[questID] and questie[questID][field] end)
            game:Set("LibQuestieDB.Enum", { classKeys = { HUNTER = 4 }, raceMaskById = { [3] = 4 } })
        end
        game:Set("C_QuestLog.IsOnQuest", function(questID) return world.onQuest[questID] == true end)
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function(questID) return world.completed[questID] == true end)
        -- The client has a quest's title while it holds the quest's data. Alone it holds every
        -- quest's here; beside QuestieDB it holds none of the quests that one names, until
        -- it is said to (haveData), as on WoW Forever where few quests' data is held.
        game:Set("C_QuestLog.GetTitleForQuestID", function(questID)
            if questie and questie[questID] and not world.haveData[questID] then
                return nil
            end
            return "Quest " .. tostring(questID)
        end)
        game:Set("C_Item.GetItemCount", function(itemID) return world.held[itemID] or 0 end)
        game:Set("C_SpellBook.IsSpellKnown", function(spellID) return world.spells[spellID] == true end)
        game:Set("PlayerHasToy", function(itemID) return world.toys[itemID] == true end)
        game:Set("C_QuestLog.IsQuestTrivial", function(questID) return world.trivial[questID] == true end)
        -- The client on factions. Of a friendship and of a faction with renown the reputation
        -- list's own data is left out here: neither is read from it.
        game:Set("C_Reputation.GetFactionDataByID", function(factionID)
            local has = world.points[factionID]
            if not has then
                return nil
            end
            local reaction = 1
            for index = 1, #STANDINGS do
                if has >= FLOORS[index] then
                    reaction = index
                end
            end
            return { factionID = factionID, name = FACTION_NAMES[factionID], currentStanding = has, reaction = reaction,
                currentReactionThreshold = FLOORS[reaction], nextReactionThreshold = FLOORS[reaction + 1] }
        end)
        game:Set("C_Reputation.IsMajorFaction", function(factionID) return world.renown[factionID] ~= nil end)
        game:Set("C_MajorFactions.GetMajorFactionData", function(factionID)
            local level = world.renown[factionID]
            return level and { factionID = factionID, name = "The Council", renownLevel = level, maxLevel = 25,
                renownReputationEarned = 700, renownLevelThreshold = 2500 } or nil
        end)
        game:Set("C_GossipInfo.GetFriendshipReputation", function(factionID)
            local rank = world.ranks[factionID]
            if not rank then
                return { friendshipFactionID = 0, standing = 0, maxRep = 0, text = "", texture = 0, reaction = "",
                    reactionThreshold = 0, reversedColor = false }
            end
            return { friendshipFactionID = factionID, name = "The Old Farmer", reaction = rank >= 6 and "Best Friend" or "Good Friend",
                standing = 8400 * (rank - 1), maxRep = 42000, reactionThreshold = 8400 * (rank - 1),
                nextThreshold = rank < 6 and 8400 * rank or nil, text = "", texture = 0, reversedColor = false }
        end)
        game:Set("C_GossipInfo.GetFriendshipReputationRanks", function(factionID)
            return { currentLevel = world.ranks[factionID] or 0, maxLevel = world.ranks[factionID] and 6 or 0 }
        end)
        game:Set("GetText", function(key)
            local index = tonumber(tostring(key):match("^FACTION_STANDING_LABEL(%d)$"))
            return index and STANDINGS[index] or nil
        end)
        game:Set("UnitSex", function() return 2 end)
        -- What the tooltip feature hooks as its file loads; the rows are asked for directly.
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("GetQuestDifficultyColor", function(level) return { r = level / 100, g = 0.5, b = 0.5 } end)
        game:Set("HaveQuestData", function(questID) return world.haveData[questID] == true end)
        -- The client names a level only for a quest it holds, and not for every one of those.
        game:Set("C_QuestLog.GetQuestDifficultyLevel", function(questID)
            return world.haveData[questID] == true and world.levels[questID] or 0
        end)
        -- What an item of the Quest type asks as it loads (types/QuestMixin.lua).
        game:Set("C_QuestLog.IsWorldQuest", function() return false end)
        game:Set("QuestInfoFrame", {})
        game:Set("GetNumQuestRewards", function() return 0 end)
        game:Set("GetNumQuestChoices", function() return 0 end)
        game:Set("GetInstanceInfo", function() return "Elsewhere", "none" end)
        -- What the whole export asks beyond the item.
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
        world.client, world.env, world.namespace = client, client.env, namespace

        function world.Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        function world.Info(id)
            return world.Loaded(world.env.CaerdonItem:CreateFromItemID(id)):GetQuestItemInfo()
        end
        function world.Status(id)
            local item = world.Loaded(world.env.CaerdonItem:CreateFromItemID(id))
            local ready, status
            client:TickUntil(function()
                ready, status = item:GetCaerdonStatus()
                return ready
            end, 10)
            return ready and (status or "") or "<not ready>"
        end
        -- The one quest named for an item, and its verdict.
        function world.Only(id)
            local info = world.Info(id)
            return info and #info.quests == 1 and info.quests[1] or {}, info
        end
        function world.After(event)
            client:Fire(event)
            client:Tick(60)
        end
        -- The quest rows the tooltip code adds for an item, a row "left => right": (!) for the
        -- addon's quest icon, ( ) for the blank as wide as one, (nothing) for the blank of one
        -- pixel on the right of a row with no count.
        function world.Rows(id)
            local lines = {}
            local function Plain(line)
                line = tostring(line):gsub("|TInterface\\MINIMAP\\MapQuestHub_Icon32:[^|]*|t", "(!)")
                line = line:gsub("|TInterface\\Common\\spacer:1:1|t", "(nothing)")
                line = line:gsub("|TInterface\\Common\\spacer:%d+:%d+|t", "( )")
                return (line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            end
            local tooltip = {}
            function tooltip:AddLine(line) lines[#lines + 1] = Plain(line) end
            function tooltip:AddDoubleLine(left, right) lines[#lines + 1] = Plain(left) .. " => " .. Plain(right) end
            function tooltip:GetName() return "ScenarioTooltip" end
            local item = world.Loaded(world.env.CaerdonItem:CreateFromItemID(id))
            client:TickUntil(function() return (item:GetCaerdonStatus()) end, 10)
            namespace.Tooltip:AddQuestNames(tooltip, item)
            return table.concat(lines, " | ")
        end
        -- The rows that name the toons a quest's item is one to send to, icons left out.
        function world.SendRows(id)
            local lines = {}
            local function Plain(line)
                line = tostring(line):gsub("|T[^|]*|t ?", "")
                return (line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            end
            local tooltip = {}
            function tooltip:AddLine(line) lines[#lines + 1] = Plain(line) end
            function tooltip:AddDoubleLine(left, right) lines[#lines + 1] = Plain(left) .. " => " .. Plain(right) end
            function tooltip:GetName() return "ScenarioTooltip" end
            local item = world.Loaded(world.env.CaerdonItem:CreateFromItemID(id))
            client:TickUntil(function() return (item:GetCaerdonStatus()) end, 10)
            namespace.Tooltip:AddQuestSendToons(tooltip, item)
            return table.concat(lines, " | ")
        end
        function world.Row(id, label)
            local feature = world.env.CaerdonWardrobe:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(world.Loaded(world.env.CaerdonItem:CreateFromItemID(id)))
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line:find(label, 1, true) then
                    return line
                end
            end
        end
        return world
    end

    -- Alone, as on retail.
    do
        local world = World("retail")
        local Info, Only, Status = world.Info, world.Only, world.Status
        Equal(#world.client.errors, 0, "start: no error reached the error handler")
        Equal(world.namespace.QuestSourceATT:GetDebugState().state, "ready", "start: AllTheThings is read")
        Equal(#world.handlers, 1, "start: its ready call is listened for, once")

        -- An item handed in at a quest that is still to come: the quest icon on an item that
        -- is no quest item, and a vendor's ware that costs it is no quest.
        local quest
        local info = Info(CLOTH)
        Equal(info and #info.quests, 2, "cost: both quests that take the cloth are listed, and the vendor's ware is not")
        Check(info and info.hasQuestValue and info.isUpcoming and not info.isActive, "cost: one of them is still to come")
        for _, entry in ipairs(info and info.quests or {}) do
            Equal(entry.source, "AllTheThings", "cost: quest " .. entry.questID .. " is judged from AllTheThings")
            if entry.questID == 9101 then
                Equal(entry.reason, "upcoming", "cost: the plain one is still to come")
                Equal(entry.role, "turned in", "cost: as one it is turned in for")
                Equal(entry.requiredLevel, 30, "cost: with the level it asks for")
            else
                Equal(entry.reason, "event quest", "cost: the one under an event's header is the event's")
                Equal(entry.over, false, "cost: which is not behind the toon")
            end
        end
        Equal(Status(CLOTH), "quest", "cost: the cloth has the quest icon")

        -- What is listed under an item is read once and kept over a refresh: an item that
        -- pays for thousands of things is not walked at each one. Whether a quest found
        -- there is hidden is still asked each time, and the ready call has the list read anew.
        local walk = "itemIDAsCost:" .. CLOTH
        local walked = world.walks[walk]
        Check((walked or 0) >= 1, "kept: the cloth's list was read")
        world.env.CaerdonWardrobe:RefreshItems()
        Equal(#Info(CLOTH).quests, 2, "kept: after a refresh the cloth's quests are both named")
        Equal(world.walks[walk], walked, "kept: and its list was not read again for that")
        QUESTS[9101].parent = hiddenHeader
        world.env.CaerdonWardrobe:RefreshItems()
        Equal(#Info(CLOTH).quests, 1, "kept: a quest that is in a hidden list by now is not named")
        QUESTS[9101].parent = nil
        world.env.CaerdonWardrobe:RefreshItems()
        Equal(#Info(CLOTH).quests, 2, "kept: and is again when it is out of it")
        Equal(world.walks[walk], walked, "kept: still by the list as it was read")
        for _, entry in ipairs(world.handlers) do
            entry.handler()
        end
        world.client:Tick(10)
        Equal(#Info(CLOTH).quests, 2, "kept: after AllTheThings' ready call the quests are named as before")
        Equal(world.walks[walk], walked + 1, "kept: from the list read anew")

        -- An item a quest has collected, and one named by a quest's objective.
        quest = Only(FANG)
        Check(quest.questID == 9102 and quest.eligible == true, "collected: the quest that has the fang collected is still to come")
        Equal(quest.role, "quest item", "collected: as one of the quest's items, handed over or taken, which the data does not say")
        quest = Only(EAR)
        Check(quest.questID == 9109 and quest.eligible == true, "objective: an objective's item names the quest above it")
        Equal(quest.role, "objective", "objective: as its objective")

        -- An item that starts a quest.
        quest = Only(NOTE)
        Check(quest.questID == 9107 and quest.role == "starts quest" and quest.eligible == true,
            "starter: the note starts a quest still to come (" .. tostring(quest.role) .. ")")
        -- Which makes it one to act on: the star in the quest icon's place.
        info = Info(NOTE)
        Check(info and info.starts and info.starts.questID == 9107, "starter: the note is one that starts a quest not taken yet")
        Equal(Status(NOTE), "own", "starter: so it has the star")
        -- A quest that can be done again is none still to come, and one an item starts.
        quest, info = Only(SLIP)
        Check(quest.reason == "repeatable" and quest.eligible == false and quest.startable == true,
            "starter: a quest that can be done again is one its item can start (" .. tostring(quest.reason) .. ")")
        Check(info and info.starts and info.starts.questID == 9117, "starter: so the slip is one to act on")
        Equal(Status(SLIP), "own", "starter: with the star")
        -- Not where something else keeps the quest from the toon as well.
        quest, info = Only(SUMMONS)
        Check(quest.startable == false and quest.over == true and info.starts == nil,
            "starter: one of the other faction that can be done again is none to start (" .. tostring(quest.reason) .. ")")

        -- A quest in one of AllTheThings' hidden lists is not the quest as it is offered.
        Equal(Info(HIDDEN), nil, "hidden: a hidden trigger's quest is not named")

        -- What the toon can never take is behind it.
        for _, case in ipairs({
            { BANNER, "other faction" }, { GONE, "removed from the game" }, { PSALM, "other class" },
            { YOUNG, "outleveled" }, { ELVEN, "other race" },
        }) do
            quest = Only(case[1])
            Equal(quest.reason, case[2], "for good: " .. case[2])
            Check(quest.eligible == false and quest.over == true, "for good: and behind the toon (" .. case[2] .. ")")
            Equal(Status(case[1]), "sellable", "for good: its item is one to get rid of (" .. case[2] .. ")")
        end

        -- What is only out of reach for now is not.
        -- A quest the player's range keeps out gives its item no icon; one that is out of
        -- reach for another reason keeps the icon its class gives.
        for _, case in ipairs({
            { DAILY, "repeatable", "quest" }, { FAR, "needs level 60", "" },
        }) do
            quest = Only(case[1])
            Equal(quest.reason, case[2], "for now: " .. case[2])
            Check(quest.eligible == false and quest.over == false, "for now: not behind the toon (" .. case[2] .. ")")
            Equal(Status(case[1]), case[3], "for now: its item's icon, and it is not one to get rid of (" .. case[2] .. ")")
        end

        -- A chain: its fifth step is not coming while the chain is not begun, and is from the
        -- moment the toon is on a step of it, however far back.
        quest = Only(SEAL)
        Equal(quest.reason, "needs level 60", "chain: not begun, its fifth step is not coming, by its level first")
        Equal(quest.over, false, "chain: and not behind the toon")
        world.completed[9131], world.onQuest[9132] = true, true
        world.After("QUEST_ACCEPTED")
        quest = Only(SEAL)
        Check(quest.eligible == true and quest.reason == "upcoming",
            "chain: on its second step, the fifth is still to come, whatever its level (" .. tostring(quest.reason) .. ")")
        Equal(Status(SEAL), "quest", "chain: and its item has the quest icon")
        world.onQuest[9132] = nil
        world.After("QUEST_REMOVED")
        quest = Only(SEAL)
        Check(quest.eligible == true, "chain: the second step dropped, the first is done and the chain still begun")
        world.completed[9131] = nil
        world.After("QUEST_REMOVED")

        -- The player's settings: how far ahead a quest counts, and whether a trivial one does.
        do
            local config = world.env.CaerdonWardrobeConfig.Icon
            config.UpcomingQuestLevels = "any"
            world.env.CaerdonWardrobe:RefreshItems()
            Check(Only(FAR).eligible == true, "settings: a quest of level 60 is still to come within any level")
            config.UpcomingQuestLevels = "5"
            world.trivial[9102] = true
            world.env.CaerdonWardrobe:RefreshItems()
            Equal(Only(FAR).reason, "needs level 60", "settings: and not within five")
            -- The client's word counts only where it has the quest's data.
            Check(Only(FANG).eligible == true, "settings: trivial by a client that has no data of the quest is no word on it")
            world.haveData[9102] = true
            world.env.CaerdonWardrobe:RefreshItems()
            Equal(Only(FANG).reason, "trivial at this level", "settings: a quest the client has and calls trivial does not count")
            config.IncludeTrivialQuests = true
            world.env.CaerdonWardrobe:RefreshItems()
            Check(Only(FANG).eligible == true, "settings: and does where the player asks for those")
            config.IncludeTrivialQuests = false
            world.trivial[9102], world.haveData[9102] = nil, nil
            world.env.CaerdonWardrobe:RefreshItems()
        end

        -- A quest whose chain is not begun counts where its level is within the range.
        quest = Only(LATER)
        Check(quest.eligible == true and quest.reason == "upcoming",
            "chain: a quest within the range is still to come though the quest before it is not begun (" ..
            tostring(quest.reason) .. ")")

        -- A finished quest.
        world.completed[9111] = true
        world.env.CaerdonWardrobe:RefreshItems()
        quest = Only(DONE)
        Check(quest.reason == "completed" and quest.over == true, "done: a finished quest is behind the toon")
        Equal(Status(DONE), "sellable", "done: its item is one to get rid of")

        -- The quest before it done: the quest is still to come, and the icons follow.
        Equal(Status(EITHER), "quest", "events: a quest another one would lock is still to come")
        world.completed[9199], world.completed[9116] = true, true
        world.After("QUEST_TURNED_IN")
        quest = Only(EITHER)
        Equal(quest.reason, "exclusive with quest 9116", "events: the other quest done locks this one")
        Equal(quest.over, true, "events: for good")
        Equal(Status(EITHER), "sellable", "events: and its item is one to get rid of")

        -- Marks of reputation: what AllTheThings says a quest asks for with a faction, and how
        -- far it is a way to gain reputation with one.
        do
            local Rows = world.Rows
            -- A turn-in up to a mark below Exalted is offered below that mark.
            quest = Only(FEATHER)
            Check(quest.reason == "repeatable" and quest.over == false,
                "reputation: below its mark a turn-in is one to do again (" .. tostring(quest.reason) .. ")")
            local mark = quest.reputation and quest.reputation[1] or {}
            Check(mark.below == 21000 and mark.have == 9000 and mark.kind == "points" and mark.source == "AllTheThings",
                "reputation: the mark is one the quest is offered below, in points, by AllTheThings")
            Equal(Status(FEATHER), "quest", "reputation: its item keeps the quest icon")
            Equal(Rows(FEATHER), "(!) Quest 9141 => (nothing) | ( ) The Furbolgs => Honored 0/12000, until Revered",
                "rows: the turn-in and where the toon stands with its faction")
            -- A faction the toon has moved to Inactive in the reputation window is one it is
            -- not working on: a turn-in for that faction's reputation is not wanted, by the
            -- player's own choice, and is not behind the toon.
            local inactive = {}
            local readInactive = world.env.CaerdonQuestItems.IsFactionInactive
            world.env.CaerdonQuestItems.IsFactionInactive = function(_, factionID) return inactive[factionID] == true end
            inactive[FURBOLGS] = true
            world.env.CaerdonWardrobe:RefreshItems()
            local info
            quest, info = Only(FEATHER)
            Check(quest.reason == "repeatable" and quest.optedOut == true and quest.over == false and quest.startable == false,
                "inactive: a turn-in for an inactive faction's reputation is kept out as the player's choice (" .. tostring(quest.reason) .. ")")
            Check(quest.inactiveFactions and #quest.inactiveFactions == 1 and quest.inactiveFactions[1] == FURBOLGS and
                quest.factionsFilled == false, "inactive: the faction is named, and is AllTheThings' own")
            Check(table.concat(quest.reasons or {}, "; "):find("its faction is set to inactive", 1, true) ~= nil,
                "inactive: and the reason is among the quest's reasons")
            Equal(info and info.keptOutByOptions, true, "inactive: so the item's quests are all kept out by the player")
            Check(Status(FEATHER) ~= "quest", "inactive: and its item has no quest icon (" .. tostring(Status(FEATHER)) .. ")")
            -- That every quest left is for a faction the toon gave up is the player's word
            -- that the toon is done with the item: it is judged as a quest's item whose
            -- quests are behind the toon, so it is one to sell where nothing else is to it.
            Equal(info and info.givenUp, true, "inactive: every quest left for it is for a faction set to inactive")
            Equal(Status(FEATHER), "sellable", "inactive: so the quest's item is one to sell")
            Check(info.otherToons ~= nil and #info.otherToons == 0 and info.wantedBy == nil,
                "other toons: with nothing kept of another toon none is asked")
            -- Another of the player's toons that is still working on the faction: the item is
            -- one to send to it. Each toon is judged by what was kept of it when it was
            -- last played: its side, its level, the factions it has inactive, and where it
            -- stands with the faction in the mark's own count.
            local others = {}
            local readOthers = world.env.CaerdonQuestItems.GetOtherToons
            world.env.CaerdonQuestItems.GetOtherToons = function() return others end
            local function Other(fields)
                local toon = { name = "Altone", level = 40, side = "Alliance", values = { [FURBOLGS] = 5000 },
                    kinds = {}, inactive = {} }
                for key, value in pairs(fields or {}) do
                    toon[key] = value
                end
                return toon
            end
            local function With(...)
                others = { ... }
                world.env.CaerdonWardrobe:RefreshItems()
                local _, asked = Only(FEATHER)
                return Status(FEATHER), asked and asked.otherToons and asked.otherToons[1] or {}, asked
            end
            local SendRows = world.SendRows
            local status, row, asked = With(Other())
            Equal(status, "send", "other toons: one below the mark, of the level and the side, makes the item one to send")
            Check(row.takes == true and row.questID == 9141 and row.factionID == FURBOLGS and
                asked.wantedBy and #asked.wantedBy == 1 and asked.wantedBy[1].name == "Altone",
                "other toons: and is named with the quest and the faction it is working on")
            Equal(SendRows(FEATHER), "Altone => The Furbolgs", "other toons: the tooltip names it, with the faction")
            local sendLine = world.Row(FEATHER, "- Altone") or ""
            Check(sendLine:find("would hand it in for quest 9141, working on faction " .. FURBOLGS, 1, true) ~= nil,
                "other toons: and the export says so (" .. sendLine .. ")")
            status, row = With(Other({ values = { [FURBOLGS] = 21000 } }))
            Check(status == "sellable" and row.takes == false and tostring(row.reason):find("past 21000", 1, true) ~= nil,
                "other toons: one at the mark the quest is offered below is past it (" .. tostring(row.reason) .. ")")
            Equal(SendRows(FEATHER), "", "other toons: and no row is added for an item to sell")
            status, row = With(Other({ inactive = { [FURBOLGS] = true } }))
            Check(status == "sellable" and row.reason == "has the faction set to inactive too",
                "other toons: nor one that has the faction inactive itself (" .. tostring(row.reason) .. ")")
            status, row = With(Other({ values = {} }))
            Check(status == "sellable" and row.reason == "has not met the faction",
                "other toons: nor one that never met the faction, of which nothing is known (" .. tostring(row.reason) .. ")")
            status, row = With(Other({ side = "Horde" }))
            Check(status == "sellable" and row.reason == "of the other side",
                "other toons: nor one of the other side (" .. tostring(row.reason) .. ")")
            status, row = With(Other({ kinds = { [FURBOLGS] = "rank" }, values = { [FURBOLGS] = 3 } }))
            Check(status == "sellable" and tostring(row.reason):find("nothing kept of where it stands", 1, true) ~= nil,
                "other toons: nor one whose standing was kept in another count than the mark's (" .. tostring(row.reason) .. ")")
            -- A toon below the level the quest asks for is one the item is for later: one
            -- to send all the same, named after those of the level, with the level it had.
            QUESTS[9141].lvl = 30
            world.env.CaerdonWardrobe:RefreshItems()
            status, row, asked = With(Other({ level = 20 }), Other({ name = "Alttwo" }))
            Check(status == "send" and row.takes == true and row.later == true and row.requiredLevel == 30 and
                asked.wantedBy and #asked.wantedBy == 2 and asked.wantedBy[1].name == "Alttwo" and asked.wantedBy[2].name == "Altone",
                "other toons: one below the quest's level takes it later, and is named after the one of the level (" ..
                tostring(row.later) .. ", " .. tostring(row.requiredLevel) .. ")")
            Equal(SendRows(FEATHER), "Alttwo => The Furbolgs | Altone => level 20", "other toons: its row has the level it had")
            sendLine = world.Row(FEATHER, "- Altone") or ""
            Check(sendLine:find("once it is level 30", 1, true) ~= nil, "other toons: and the export says from which level (" .. sendLine .. ")")
            Equal((With(Other({ level = 20 }))), "send", "other toons: with no other toon it alone makes the item one to send")
            -- Of the toons of the level the highest comes first: it is the one a mail goes
            -- to (the mail list), and the tooltip's rows are in that order. By name where
            -- they are of one level.
            status, row, asked = With(Other({ level = 35 }), Other({ name = "Alttwo", level = 50 }), Other({ name = "Altsix", level = 20 }),
                Other({ name = "Altabc", level = 50 }))
            local order = {}
            for index, toon in ipairs(asked.wantedBy or {}) do
                order[index] = toon.name
            end
            Equal(table.concat(order, ","), "Altabc,Alttwo,Altone,Altsix",
                "other toons: those of the level by their level, the highest first, then the one below it")
            Equal(SendRows(FEATHER), "Altabc => The Furbolgs | Alttwo => The Furbolgs | Altone => The Furbolgs | Altsix => level 20",
                "other toons: and the tooltip's rows are in that order")
            QUESTS[9141].lvl = nil
            status, row, asked = With(Other({ values = { [FURBOLGS] = 21000 } }), Other({ name = "Alttwo", values = { [FURBOLGS] = -100 } }))
            Check(status == "send" and asked.wantedBy and #asked.wantedBy == 1 and asked.wantedBy[1].name == "Alttwo",
                "other toons: of two, the one that still takes it is the one named")
            -- The mail icon for them has a switch of its own, and the rows the one of the
            -- other rows that name a toon.
            world.env.CaerdonWardrobeConfig.Icon.ShowQuestItemsForOtherToons = false
            Equal((With(Other())), "sellable", "other toons: with the option off the item is one to sell")
            world.env.CaerdonWardrobeConfig.Icon.ShowQuestItemsForOtherToons = true
            Equal((With(Other())), "send", "other toons: and one to send again with it on")
            world.env.CaerdonWardrobeConfig.Tooltip.ShowRecipeLearners = false
            Equal(SendRows(FEATHER), "", "other toons: the rows that name a toon switched off, none is added")
            world.env.CaerdonWardrobeConfig.Tooltip.ShowRecipeLearners = true
            world.env.CaerdonQuestItems.GetOtherToons = readOthers
            others = {}
            world.env.CaerdonWardrobe:RefreshItems()
            Equal(Status(FEATHER), "sellable", "other toons: with none asked it is one to sell as before")
            -- Not where the range of levels keeps out another quest left for it: that one
            -- comes within reach.
            local QUILL = 994046
            local mixed = Info(QUILL)
            Check(mixed and #mixed.quests == 2 and mixed.keptOutByOptions == true and mixed.givenUp == false,
                "inactive: with a quest beyond the range left as well, the item is not given up (" ..
                tostring(mixed and #mixed.quests) .. ", " .. tostring(mixed and mixed.keptOutByOptions) .. ", " ..
                tostring(mixed and mixed.givenUp) .. ")")
            Equal(Status(QUILL), "", "inactive: and is kept, with no icon")
            Equal(Rows(FEATHER), "", "inactive: with no quest named in its tooltip")
            local inactiveRow = world.Row(FEATHER, "9141 Quest 9141") or ""
            Check(inactiveRow:find("done for the reputation of faction 576, set to inactive in the reputation window", 1, true) ~= nil,
                "inactive: the export says why (" .. inactiveRow .. ")")
            -- A quest that asks for a standing with the faction is no turn-in for it.
            inactive[CLAN] = true
            world.env.CaerdonWardrobe:RefreshItems()
            Check(Only(BADGE).reason == "needs reputation" and Only(BADGE).optedOut ~= true and Only(BADGE).inactiveFactions == nil,
                "inactive: a quest that asks for a standing with an inactive faction is judged as before")
            -- A mark that is no bound names the faction all the same.
            Check(Only(SIGIL).optedOut == true and Status(SIGIL) ~= "quest",
                "inactive: a turn-in up to Exalted is one for that faction's reputation too")
            inactive[FURBOLGS], inactive[CLAN] = nil, nil
            world.env.CaerdonWardrobe:RefreshItems()
            Check(Only(FEATHER).optedOut ~= true and Status(FEATHER) == "quest", "inactive: active again, the turn-in is wanted as before")
            world.env.CaerdonQuestItems.IsFactionInactive = readInactive
            Check(readInactive(world.env.CaerdonQuestItems, FURBOLGS) == false, "inactive: with nothing read of the reputation window no faction is")

            world.points[FURBOLGS] = 20999
            world.After("UPDATE_FACTION")
            Equal(Status(FEATHER), "quest", "reputation: a point below the mark the icon stays")
            world.points[FURBOLGS] = 21000
            world.After("UPDATE_FACTION")
            quest = Only(FEATHER)
            Check(quest.reason == "repeatable" and quest.over == true,
                "reputation: at the mark the quest is behind the toon, the reason shown being the first found")
            Equal(Status(FEATHER), "sellable", "reputation: and its item is one to get rid of")
            Equal(Rows(FEATHER), "", "rows: with no quest named")

            -- A mark at Exalted says how far the quest pays reputation, and not that it ends there.
            world.points[FURBOLGS] = 41000
            world.After("UPDATE_FACTION")
            quest = Only(SIGIL)
            mark = quest.reputation and quest.reputation[1] or {}
            Check(mark.upTo == 42000 and mark.below == nil, "reputation: a mark at Exalted is no bound")
            Equal(Rows(SIGIL), "(!) Quest 9142 => (nothing) | ( ) The Furbolgs => Revered 20000/21000, until Exalted",
                "rows: it is named as how far the quest is for the faction")
            world.points[FURBOLGS] = 42000
            world.After("UPDATE_FACTION")
            quest = Only(SIGIL)
            Check(quest.reason == "repeatable" and quest.over == false, "reputation: at Exalted that quest is not behind the toon")
            Equal(Status(SIGIL), "quest", "reputation: and its item keeps the quest icon")
            Equal(Rows(SIGIL), "(!) Quest 9142 => (nothing) | ( ) The Furbolgs => Exalted 0/1000",
                "rows: with the standing alone")

            -- A standing a quest asks for.
            quest = Only(BADGE)
            Check(quest.reason == "needs reputation" and quest.eligible == false and quest.over == false and
                quest.optedOut ~= true, "reputation: a standing not reached keeps a quest out for now (" .. tostring(quest.reason) .. ")")
            Equal(Status(BADGE), "quest", "reputation: its item has the quest icon by its class")
            Equal(Rows(BADGE), "(!) Quest 9143 => (nothing) | ( ) The Clan => Neutral 0/3000, from Friendly",
                "rows: with the standing it asks for")
            world.points[CLAN] = 3000
            world.After("UPDATE_FACTION")
            Check(Only(BADGE).eligible == true, "reputation: the standing reached, the quest is still to come")

            -- A friendship is counted in ranks. A mark at its last rank is no bound either.
            quest = Only(GIFT)
            mark = quest.reputation and quest.reputation[1] or {}
            Check(mark.upTo == 6 and mark.have == 4 and mark.kind == "rank",
                "reputation: a friendship's mark is a rank, and the toon's standing its rank")
            Equal(Rows(GIFT), "(!) Quest 9144 => (nothing) | ( ) The Old Farmer => Good Friend 4/6, until 6",
                "rows: a friendship by its rank")
            -- One below it is: the toon is past the third rank.
            quest = Only(CHARM)
            Check(quest.over == true and quest.reputation and quest.reputation[1].below == 3,
                "reputation: a daily offered below a rank the toon has is behind it")
            Equal(Status(CHARM), "sellable", "reputation: and its item one to get rid of")
            world.ranks[FARMER] = 2
            world.After("UPDATE_FACTION")
            Equal(Status(CHARM), "quest", "reputation: below that rank the daily keeps its item's icon")
            -- A daily done today is flagged as done, and is behind the toon at its mark all the same.
            world.completed[9145] = true
            world.After("QUEST_TURNED_IN")
            quest = Only(CHARM)
            Check(quest.reason == "completed" and quest.over == false, "reputation: a daily done below its mark is one to do again")
            world.ranks[FARMER] = 3
            world.After("UPDATE_FACTION")
            quest = Only(CHARM)
            Check(quest.reason == "completed" and quest.over == true, "reputation: and behind the toon once the mark is reached")
            Equal(Status(CHARM), "sellable", "reputation: its item then one to get rid of")
            world.completed[9145] = nil
            world.After("QUEST_REMOVED")

            -- A faction with renown is counted in levels.
            quest = Only(RELIC)
            mark = quest.reputation and quest.reputation[1] or {}
            Check(quest.reason == "needs reputation" and mark.from == 12 and mark.have == 10 and mark.kind == "renown",
                "reputation: a renown level not reached keeps a quest out for now (" .. tostring(quest.reason) .. ")")
            Equal(Rows(RELIC), "(!) Quest 9146 => (nothing) | ( ) The Council => Renown 10, from 12", "rows: renown by its level")
            world.renown[COUNCIL] = 12
            world.After("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
            Check(Only(RELIC).eligible == true, "reputation: the level reached, the quest is still to come")

            local row = world.Row(RELIC, "9146 Quest 9146") or ""
            Check(row:find("offered from renown 12 with The Council (faction 2507) by AllTheThings, where the toon has renown 12", 1, true) ~= nil,
                "export: a mark, what it is counted in, who said so and where the toon stands (" .. row .. ")")
            row = world.Row(SIGIL, "9142 Quest 9142") or ""
            Check(row:find("a way to gain reputation up to 42000 with The Furbolgs (faction 576) by AllTheThings, where the toon has 42000", 1, true) ~= nil,
                "export: a mark that is no bound is said as what it is (" .. row .. ")")
        end

        -- A quest listed inside another quest goes with that one.
        do
            local flask = world.Only(FLASK)
            Check(flask.reason == "repeatable" and flask.over ~= true,
                "inside: a quest listed inside one not done can be done again (" .. tostring(flask.reason) .. ")")
            Equal(world.Status(FLASK), "quest", "inside: and its item keeps the quest icon")
            world.completed[9170] = true
            world.After("QUEST_TURNED_IN")
            flask = world.Only(FLASK)
            Check(flask.over == true and table.concat(flask.reasons or {}, "; ") == "repeatable; parent quest completed, for good",
                "inside: with the outer quest done it is behind the toon (" .. table.concat(flask.reasons or {}, "; ") .. ")")
            Check(world.Status(FLASK) ~= "quest", "inside: and its item has no quest icon (" .. world.Status(FLASK) .. ")")
            world.completed[9170] = nil
            world.After("QUEST_REMOVED")
        end

        -- Its lock criteria: a quest that ends this one once done, a spell learned, a standing.
        do
            Check(Only(PASS).eligible == true, "locked: a quest whose lock is not met is still to come")
            Check(Only(LETTER).eligible == true, "locked: and so is the breadcrumb that leads to it")
            world.completed[9181] = true
            world.After("QUEST_TURNED_IN")
            quest = Only(PASS)
            Check(quest.reason == "locked: quest 9181 done" and quest.over == true,
                "locked: with the other quest done it is behind the toon (" .. tostring(quest.reason) .. ")")
            Equal(Status(PASS), "sellable", "locked: and its item one to get rid of")
            -- A breadcrumb leads nowhere once the quest it leads to can no longer be taken.
            quest = Only(LETTER)
            Check(quest.reason == "leads to quest 9180, which is locked" and quest.over == true,
                "locked: a breadcrumb to a locked quest is behind the toon too (" .. tostring(quest.reason) .. ")")
            -- Two of two: one criterion met is no lock.
            Check(Only(PAIR).eligible == true, "locked: one of the two criteria a quest asks for is no lock")
            Check(Only(SCROLL).eligible == true, "locked: a spell not known is no lock")
            Equal(Status(SCROLL), "quest", "locked: its item with the quest icon")
            -- The spell learned: the quests whose verdict rests on a spell are judged again
            -- for the event, and the icons follow.
            world.spells[4242] = true
            world.After("LEARNED_SPELL_IN_SKILL_LINE")
            quest = Only(SCROLL)
            Check(quest.reason == "locked: spell 4242 known" and quest.over == true,
                "locked: a spell learned locks its quest (" .. tostring(quest.reason) .. ")")
            Equal(Status(SCROLL), "sellable", "locked: and its item is one to get rid of, for the event alone")
            quest = Only(PAIR)
            Check(quest.reason == "locked: quest 9181 done, spell 4242 known" and quest.over == true,
                "locked: both criteria met, the quest is locked (" .. tostring(quest.reason) .. ")")
            world.completed[9181], world.spells[4242] = nil, nil
            world.After("QUEST_REMOVED")
            Check(Only(PASS).eligible == true and Only(LETTER).eligible == true, "locked: nothing of it is kept")
            -- A standing with a faction: Friendly with the clan locks the offering.
            local stood = world.points[CLAN]
            world.points[CLAN] = 0
            world.After("UPDATE_FACTION")
            world.env.CaerdonWardrobe:RefreshItems()
            Check(Only(PEACE).eligible == true, "locked: below the standing the quest is still to come (" .. tostring(Only(PEACE).reason) .. ")")
            Equal(Status(PEACE), "quest", "locked: its item with the quest icon")
            world.points[CLAN] = 3000
            world.After("UPDATE_FACTION")
            quest = Only(PEACE)
            Check(quest.reason == "locked: standing 5 with faction 471" and quest.over == true,
                "locked: at the standing it is behind the toon (" .. tostring(quest.reason) .. ")")
            Equal(Status(PEACE), "sellable", "locked: and its item follows the change of reputation")
            world.points[CLAN] = stood
            world.After("UPDATE_FACTION")
            world.env.CaerdonWardrobe:RefreshItems()
        end

        -- Locked by a toy collected: a refresh about the collection, which keeps what was
        -- answered about quests, keeps nothing where an answer rests on the collection.
        do
            -- The client holds the quest's data, so its verdict is one that is kept.
            world.haveData[9191] = true
            world.env.CaerdonWardrobe:RefreshItems()
            Check(Only(WHISTLE).eligible == true, "locked: a toy not collected is no lock")
            world.toys[995500] = true
            world.env.CaerdonWardrobe:RefreshItems(nil, nil, "collection")
            quest = Only(WHISTLE)
            Check(quest.reason == "locked: toy 995500 collected" and quest.over == true,
                "locked: a toy collected locks its quest at the refresh for it (" .. tostring(quest.reason) .. ")")
            world.toys[995500], world.haveData[9191] = nil, nil
            world.env.CaerdonWardrobe:RefreshItems()
        end

        -- An item a quest handed over, that quest done: a quest that can be done again and
        -- takes it is set aside. A quest's own item (qis) is read as handed over; an item a
        -- quest is paid with (cost) is not.
        do
            local info = Info(SCRIP)
            Check(info and info.isOver == false and info.repeatableLeft ~= true, "handed over: with its first quest to come the scrip is a quest's item")
            world.completed[9192], world.completed[9194] = true, true
            world.After("QUEST_TURNED_IN")
            info = Info(SCRIP)
            local again
            for _, entry in ipairs(info and info.quests or {}) do
                if entry.questID == 9193 then
                    again = entry
                end
            end
            Check(info and info.isOver == true and info.repeatableLeft == true and again and again.setAside == true,
                "handed over: the quest that handed it over done, the one that can be done again is set aside")
            info = Info(STAMP)
            Check(info and info.isOver == false and info.repeatableLeft ~= true,
                "handed over: an item its done quest was paid with is still one the other quest takes")
            world.completed[9192], world.completed[9194] = nil, nil
            world.After("QUEST_REMOVED")
        end

        -- A quest only an item starts is one to come once the toon has that item.
        do
            local info
            quest, info = Only(DRAUGHT)
            Check(quest.reason == "starter item not owned" and quest.eligible == false and quest.over == false and
                quest.startable == true, "starter only: without the map its quest is none to come (" .. tostring(quest.reason) .. ")")
            Check(Status(DRAUGHT) ~= "quest", "starter only: so what it takes has no quest icon (" .. Status(DRAUGHT) .. ")")
            -- The map itself is one to act on: it starts the quest.
            info = Info(MAP)
            Check(info and info.starts and info.starts.questID == 9186, "starter only: the map is one that starts a quest")
            world.held[MAP] = 1
            quest = Only(DRAUGHT)
            Check(quest.eligible == true and quest.reason == "upcoming",
                "starter only: with the map held the quest is still to come, the verdict not being one that is kept (" .. tostring(quest.reason) .. ")")
            world.env.CaerdonWardrobe:RefreshItems()
            Equal(Status(DRAUGHT), "quest", "starter only: and what it takes has the quest icon")
            world.held[MAP] = nil
            world.env.CaerdonWardrobe:RefreshItems()
            -- Where an object provides the quest as well, the item is not needed for it.
            quest = Only(OIL)
            Check(quest.eligible == true, "starter only: a quest an object provides too is to come without its item (" .. tostring(quest.reason) .. ")")
            -- A quest giver named beside the item that starts it is where the quest is turned
            -- in, as AllTheThings reads its own data: the quest is the item's alone.
            quest = Only(TONIC)
            Check(quest.reason == "starter item not owned" and quest.eligible == false and quest.over == false and
                quest.startable == true, "starter only: a quest giver beside the item gives it to nobody (" .. tostring(quest.reason) .. ")")
            Check(Status(TONIC) ~= "quest", "starter only: so what that quest takes has no quest icon (" .. Status(TONIC) .. ")")
            info = Info(TOME)
            Check(info and info.starts and info.starts.questID == 9196, "starter only: the tome is one that starts a quest")
            world.held[TOME] = 1
            quest = Only(TONIC)
            Check(quest.eligible == true and quest.reason == "upcoming",
                "starter only: with the tome held its quest is still to come (" .. tostring(quest.reason) .. ")")
            world.held[TOME] = nil
            world.env.CaerdonWardrobe:RefreshItems()
        end

        -- What the headers above a quest ask, where the quest says nothing itself.
        do
            quest = Only(MEDAL)
            Check(quest.reason == "needs level 60" and quest.requiredLevel == 60,
                "above: a quest with no level is of the level of the header above it (" .. tostring(quest.reason) .. ")")
            quest = Only(LEAF)
            Check(quest.reason == "other race" and quest.over == true and quest.requiredLevel == 30,
                "above: a quest listed inside one of other races is theirs, and of its level (" .. tostring(quest.reason) .. ")")
        end

        -- A quest done that can be done again has its level from AllTheThings too.
        do
            world.completed[9160] = true
            world.env.CaerdonWardrobe:RefreshItems()
            quest = Only(ELIXIR)
            Check(quest.reason == "completed" and quest.repeating == true and quest.requiredLevel == 28 and
                quest.levelFilled ~= true, "done again: the level it asks for is AllTheThings' own (" .. tostring(quest.requiredLevel) .. ")")
            world.completed[9160] = nil
            world.env.CaerdonWardrobe:RefreshItems()
        end

        -- The export.
        local row = world.Row(CLOTH, "AllTheThings:") or ""
        Check(row:find("ready", 1, true) ~= nil, "export: the source's state (" .. row .. ")")
        row = world.Row(CLOTH, "9101 Quest 9101") or ""
        Check(row:find("judged from AllTheThings", 1, true) ~= nil, "export: the quest's line says where it was judged from (" .. row .. ")")
        row = world.Row(SUMMONS, "9118 Quest 9118") or ""
        Check(row:find("judged from AllTheThings (every reason: other faction, for good; repeatable)", 1, true) ~= nil,
            "export: and every reason it has, where there is more than the one named (" .. row .. ")")
        -- One source alone has nothing to be compared with.
        Equal(world.env.CaerdonQuestItems:CompareSources(9101), nil, "alone: no quest is compared")
        Equal(world.env.CaerdonQuestItems:CompareItemSources(CLOTH, "Bolt of Cloth"), nil, "alone: and no item")
        row = world.Row(CLOTH, "Both Sources Compared") or ""
        Check(row:find("no (QuestieDB is missing)", 1, true) ~= nil, "alone: the export says why (" .. row .. ")")
        Equal(#world.client.errors, 0, "end: no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            Check(false, "error: " .. message)
        end
    end

    -- Data that comes after the first question: answered without it, then drawn again.
    do
        local world = World("retail")
        world.ready = false
        world.env.CaerdonWardrobe:RefreshItems()
        Equal(world.Info(CLOTH), nil, "late: nothing is known while AllTheThings has no data")
        Equal(world.namespace.QuestSourceATT:GetDebugState().state, "not ready", "late: and the source says so")
        Check(world.Status(CLOTH) ~= "quest", "late: no quest icon then")
        world.ready = true
        for _, entry in ipairs(world.handlers) do
            if entry.name == "OnReady" then
                entry.handler()
            end
        end
        world.client:Tick(60)
        Check(world.Info(CLOTH) ~= nil, "late: its ready call brings the quests")
        Equal(world.Status(CLOTH), "quest", "late: and the icon")
        Equal(world.namespace.QuestSourceATT:GetDebugState().readySeen, true, "late: the call is noted")

        -- Another AllTheThings than this was written for: nothing is read, and the export says what is gone.
        world.app.GetRawField = nil
        world.env.CaerdonWardrobe:RefreshItems()
        Equal(world.Info(CLOTH), nil, "changed: with a function gone nothing is read")
        local state = world.namespace.QuestSourceATT:GetDebugState()
        Equal(state.state, "unsupported", "changed: the source is unsupported")
        Equal(state.missingFunctions, "GetRawField", "changed: and names the function")
        local row = world.Row(CLOTH, "AllTheThings Functions Not Found") or ""
        Check(row:find("GetRawField", 1, true) ~= nil, "changed: the export says so (" .. row .. ")")
        Equal(#world.client.errors, 0, "changed: no error reached the error handler")
    end

    -- Beside QuestieDB, as on WoW Forever: a quest both have is judged from AllTheThings by
    -- its own data, QuestieDB being asked last and for what AllTheThings has no word on, and a
    -- quest one of them has is judged from that one.
    do
        local world = World("forever", {
            [9101] = { name = "Cloth for the Quartermaster", requiredLevel = 60, questLevel = 60, startedBy = { { 5 } } },
            [9300] = { name = "Fangs for the Hunter", requiredLevel = 30, questLevel = 33, startedBy = { { 5 } },
                objectives = { [3] = { { FANG } } } },
            -- Quests AllTheThings has marks of reputation for: one QuestieDB has no mark for,
            -- one it has another mark for, one it has the same for.
            [9141] = { name = "Feathers Again", requiredLevel = 28, questLevel = 33, specialFlags = 1, startedBy = { { 5 } } },
            [9143] = { name = "A Badge for the Clan", requiredLevel = 28, questLevel = 33, startedBy = { { 5 } },
                requiredMinRep = { CLAN, 1500 } },
            [9142] = { name = "Sigils Again", requiredLevel = 28, questLevel = 33, specialFlags = 1, startedBy = { { 5 } },
                requiredMaxRep = { FURBOLGS, 42000 } },
            -- The other faction's by both.
            [9103] = { name = "A Banner for the Horde", requiredLevel = 30, questLevel = 32, requiredRaces = 178,
                startedBy = { { 5 } } },
            -- A quest AllTheThings has no level for, long trivial for a toon of 33. QuestieDB
            -- has its trinket as an objective.
            [9150] = { name = "A Trinket for the Child", requiredLevel = 10, questLevel = 12, startedBy = { { 5 } },
                objectives = { [3] = { { TRINKET } } } },
            -- Ties both sources have, each in its own form: exclusive with another quest, and
            -- no longer offered once another is done (AllTheThings: a lock criterion).
            [9115] = { name = "One of Two Paths", requiredLevel = 28, questLevel = 33, startedBy = { { 5 } },
                exclusiveTo = { 9116 } },
            [9180] = { name = "A Pass for the Gate", requiredLevel = 30, questLevel = 33, startedBy = { { 5 } },
                availableUntilCompleted = 9181 },
            -- A quest only an item starts by both, and one QuestieDB alone has it that way.
            [9186] = { name = "A Draught for the Diver", requiredLevel = 30, questLevel = 33, startedBy = { nil, nil, { MAP } } },
            [9187] = { name = "Oil for the Lock", requiredLevel = 30, questLevel = 33, startedBy = { nil, nil, { KEY } } },
            -- One that can be done again, and whose parent quest is done: behind the toon by
            -- QuestieDB, for a reason that is not the first it has (the Videre Elixir's
            -- quest 4041 on WoW Forever). One no longer offered once another is done.
            [9160] = { name = "The Elixir Again", requiredLevel = 28, questLevel = 33, specialFlags = 1,
                startedBy = { { 5 } }, parentQuest = 9161 },
            [9162] = { name = "A Vial for the Road", requiredLevel = 30, questLevel = 33, startedBy = { { 5 } },
                availableUntilCompleted = 9161 },
            -- One the toon has outleveled by QuestieDB, which nothing fills in.
            [9163] = { name = "A Ribbon Again", requiredLevel = 10, questLevel = 33, requiredMaxLevel = 20,
                specialFlags = 1, startedBy = { { 5 } } },
        })
        world.completed[9161] = true
        -- The index is built after the first question, over the next frames.
        world.Info(FANG)
        world.client:Tick(20)
        world.env.CaerdonWardrobe:RefreshItems()

        -- The two sources side by side: a quest both have judged from each, with the other
        -- filling in, beside the verdict the icons are made from and without a trace.
        do
            local Q = world.env.CaerdonQuestItems
            local questClient = world.namespace.QuestClient
            Equal((Q:AreSourcesComparable()), true, "compare: both sources are there to be compared")
            Equal((Q:GetJudgingSources()), "AllTheThings", "compare: AllTheThings judges a quest both have")
            local before = questClient:GetDebugState()
            local answeredBefore = Q:GetDebugState().answeredCount

            local compared = Q:CompareSources(9101) or { QuestieDB = {}, AllTheThings = {} }
            Equal(compared.differs, true, "compare: a quest the two judge another way is said to differ")
            Equal(compared.QuestieDB.reason, "needs level 60", "compare: QuestieDB by its level for the quest")
            Equal(compared.QuestieDB.state, "kept out by the options", "compare: which keeps it out")
            Equal(compared.AllTheThings.reason, "upcoming", "compare: AllTheThings by its own")
            Equal(compared.AllTheThings.state, "upcoming", "compare: which lets it in")
            Equal(compared.AllTheThings.requiredLevel, 30, "compare: the level it asks for is AllTheThings' own where it has one")
            Equal(compared.AllTheThings.levelFilled, nil, "compare: and not said to be QuestieDB's")
            Equal(Q:CompareSources(9300), nil, "compare: a quest QuestieDB alone has is not compared")
            Equal(Q:CompareSources(9102), nil, "compare: nor one AllTheThings alone has")

            -- What AllTheThings has not for a quest, QuestieDB fills in: the level it asks
            -- for, and the quest's own level until the client has said it. Without the
            -- second nothing would say the quest is trivial, and it would count.
            compared = Q:CompareSources(9150) or { QuestieDB = {}, AllTheThings = {} }
            Equal(compared.AllTheThings.reason, "trivial at this level", "fill: trivial by QuestieDB's level for the quest")
            Equal(compared.AllTheThings.requiredLevel, 10, "fill: the level it asks for is QuestieDB's")
            Equal(compared.AllTheThings.levelFilled, true, "fill: and said to be")
            Equal(compared.AllTheThings.questLevel, 12, "fill: the quest's level is QuestieDB's")
            Equal(compared.AllTheThings.levelStoodIn, true, "fill: standing in for the client's")
            Equal(compared.differs, false, "fill: so the two say the same of it")

            -- A quest behind the toon whatever its level: the client is not asked about
            -- it, and its level is QuestieDB's all the same.
            compared = Q:CompareSources(9103) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.differs == false and compared.AllTheThings.reason == "other faction" and
                compared.QuestieDB.reason == "other faction", "fill: a quest of the other faction is that by both")
            Equal(compared.AllTheThings.questLevel, 32, "fill: with QuestieDB's level for showing it")

            -- An item: what its quests come to for its icon with each source judging first.
            local item = Q:CompareItemSources(CLOTH, "Bolt of Cloth") or {}
            Equal(item.differs, true, "compare: the cloth would come out another way")
            Equal(item.shared, 1, "compare: by the one quest of it both have")
            Equal(item.QuestieDB, "its quests are out of reach for now", "compare: no quest icon by QuestieDB")
            Equal(item.AllTheThings, "a quest still to come takes it, its quests take 20", "compare: the quest icon by AllTheThings")
            Check(item.quests and item.quests[9101] and item.quests[9101].differs == true and item.quests[9120] == nil,
                "compare: the quest both have is listed, the one AllTheThings alone has is not")
            item = Q:CompareItemSources(FANG, "Wolf Fang") or {}
            Check(item.shared == 0 and item.differs == false, "compare: an item whose quests each have one source comes out the same")
            Equal(Q:CompareItemSources(995999, "Nothing"), nil, "compare: an item no quest is known for is not compared")

            local after = questClient:GetDebugState()
            Equal(after.asked + after.queued, before.asked + before.queued, "compare: the client was asked for nothing")
            Equal(Q:GetDebugState().answeredCount, answeredBefore, "compare: and no verdict was kept")

            -- The export has both, on the item and on each of its quests.
            local row = world.Row(CLOTH, "Both Sources Compared") or ""
            Check(row:find("a quest both have is judged from AllTheThings, and QuestieDB is asked last, for what that one has no word on; 1 of its quests are in both, and judged from QuestieDB first the item would come out another way: its quests are out of reach for now; where judged from AllTheThings first: a quest still to come takes it, its quests take 20", 1, true) ~= nil,
                "export: the item with each source first (" .. row .. ")")
            row = world.Row(CLOTH, "9101 Cloth for the Quartermaster") or ""
            Check(row:find("judged from AllTheThings, its level being QuestieDB's until the client has said it; QuestieDB says otherwise: needs level 60 (for the icon: upcoming by AllTheThings, kept out by the options by QuestieDB)", 1, true) ~= nil,
                "export: a quest the other source judges another way (" .. row .. ")")
            row = world.Row(CLOTH, "9120 Quest 9120") or ""
            Check(row:find("judged from AllTheThings; the other source does not have the quest", 1, true) ~= nil,
                "export: a quest one source has (" .. row .. ")")
            Equal(world.Only(TRINKET).source, "AllTheThings", "export: the trinket's quest is judged from AllTheThings")
            row = world.Row(TRINKET, "9150 A Trinket for the Child") or ""
            Check(row:find("trivial at this level", 1, true) ~= nil and
                row:find("judged from AllTheThings, the level it asks for being QuestieDB's, its level being QuestieDB's until the client has said it; QuestieDB says the same", 1, true) ~= nil,
                "export: a quest both judge alike (" .. row .. ")")
            -- Every reason a source has, where the one named is not the one that decides.
            compared = Q:CompareSources(9163) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.differs == true and compared.QuestieDB.state == "behind it" and
                compared.QuestieDB.reason == "repeatable", "reasons: a quest QuestieDB has behind the toon under another reason's name")
            Equal(table.concat(compared.QuestieDB.reasons or {}, "; "), "repeatable; outleveled, for good",
                "reasons: QuestieDB's, each with whether it is for good")
            Equal(table.concat(compared.AllTheThings.reasons or {}, "; "), "repeatable", "reasons: AllTheThings' one")
            row = world.Row(RIBBON, "9163 A Ribbon Again") or ""
            Check(row:find("QuestieDB says otherwise: repeatable; outleveled, for good (for the icon:", 1, true) ~= nil,
                "reasons: the export has every one of the other source's (" .. row .. ")")

            -- What other quests taken or done mean for a quest is AllTheThings' own word
            -- where it has one, in its own form, and QuestieDB is not asked then.
            world.completed[9116], world.completed[9181] = true, true
            compared = Q:CompareSources(9115) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.differs == false and compared.AllTheThings.reason == "exclusive with quest 9116" and
                compared.AllTheThings.state == "behind it", "ties: exclusive with a quest that is done, by AllTheThings' own alternatives")
            Equal(compared.AllTheThings.otherQuestsFilled, nil, "ties: with nothing of QuestieDB's used for it")
            compared = Q:CompareSources(9180) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.differs == false and compared.AllTheThings.reason == "locked: quest 9181 done" and
                compared.QuestieDB.reason == "no longer offered", "ties: no longer offered, by AllTheThings' own lock criteria")
            Equal(compared.AllTheThings.otherQuestsFilled, nil, "ties: again with nothing of QuestieDB's")
            world.completed[9116], world.completed[9181] = nil, nil

            -- Last, where nothing of AllTheThings' own has the quest behind the toon,
            -- QuestieDB's ties are asked, and the verdict says so.
            compared = Q:CompareSources(9160) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.differs == false and compared.AllTheThings.state == "behind it",
                "ties: a quest whose parent quest is done by QuestieDB alone is behind the toon judged from AllTheThings too")
            Equal(table.concat(compared.AllTheThings.reasons or {}, "; "), "repeatable; parent quest completed, for good",
                "ties: AllTheThings' reason first, QuestieDB's after it")
            Equal(compared.AllTheThings.otherQuestsFilled, "parent quest completed", "ties: and said to be QuestieDB's")
            compared = Q:CompareSources(9162) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.differs == false and compared.AllTheThings.reason == "no longer offered" and
                compared.AllTheThings.state == "behind it", "ties: a quest no longer offered is that where AllTheThings has no reason of its own")
            Equal(Q:CompareSources(9101).AllTheThings.otherQuestsFilled, nil, "ties: a quest with none has nothing filled in")

            -- A quest only an item starts: each source by its own word.
            compared = Q:CompareSources(9186) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.differs == false and compared.AllTheThings.reason == "starter item not owned" and
                compared.QuestieDB.reason == "starter item not owned", "starter only: said by both, each from its own data")
            compared = Q:CompareSources(9187) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.AllTheThings.reason == "upcoming" and compared.QuestieDB.reason == "starter item not owned",
                "starter only: where AllTheThings names an object that provides the quest, its word stands")
            local elixir, elixirInfo = world.Only(ELIXIR)
            Check(elixir.source == "AllTheThings" and elixir.over == true and elixirInfo.isOver == true,
                "ties: the elixir's one quest is behind the toon")
            Check(elixir.clientState == nil and elixir.pending == false, "ties: and the client is not asked about it")
            Check(world.Status(ELIXIR) ~= "quest", "ties: so the elixir has no quest icon (" .. world.Status(ELIXIR) .. ")")
            Check(world.Status(VIAL) ~= "quest", "ties: nor the vial (" .. world.Status(VIAL) .. ")")
            row = world.Row(ELIXIR, "9160 The Elixir Again") or ""
            Check(row:find("judged from AllTheThings (every reason: repeatable; parent quest completed, for good), QuestieDB's ties to other quests asked last (parent quest completed); QuestieDB says the same", 1, true) ~= nil,
                "ties: the export says whose word it is (" .. row .. ")")
            row = world.Row(BANNER, "9103 A Banner for the Horde") or ""
            Check(row:find("every reason", 1, true) == nil, "reasons: a quest with one reason has no list (" .. row .. ")")
            row = world.Row(TRINKET, "Both Sources Compared") or ""
            Check(row:find("judged from QuestieDB first the item comes out the same", 1, true) ~= nil,
                "export: and its item (" .. row .. ")")
        end

        local info = world.Info(CLOTH)
        local byQuest = {}
        for _, entry in ipairs(info and info.quests or {}) do
            byQuest[entry.questID] = entry
        end
        Check(byQuest[9101] ~= nil, "both: AllTheThings ties the cloth to a quest QuestieDB has")
        local cloth = byQuest[9101] or {}
        Equal(cloth.source, "AllTheThings", "both: which is judged from AllTheThings")
        Equal(cloth.reason, "upcoming", "both: by AllTheThings' level for it, which lets it in")
        Equal(cloth.requiredLevel, 30, "both: that level being its own")
        Equal(cloth.name, "Cloth for the Quartermaster", "both: under QuestieDB's name, the client holding no title for it")
        Equal(cloth.role, "turned in", "both: the cloth being what AllTheThings says it is to the quest")
        -- The quest's own level is QuestieDB's until the client has said it, so the verdict
        -- is one to draw at once: the item does not wait for the client.
        Check(cloth.questLevel == 60 and cloth.levelStoodIn == true and cloth.levelFromClient ~= true,
            "both: its level is QuestieDB's meanwhile")
        Equal(cloth.pending, false, "both: and does not wait for the client")
        -- The cloth's other quest is AllTheThings' alone: nothing stands in for it, and it
        -- is the one that may be waited for, as it was.
        Check(info.waitingFor ~= 9101, "both: so the item waits for no quest QuestieDB has a level for")
        Equal(world.Status(CLOTH), "quest", "both: so the cloth has the quest icon at once")

        -- Trivial by that level meanwhile, as a quest judged from QuestieDB is.
        local trinket, trinketInfo = world.Only(TRINKET)
        Check(trinket.reason == "trivial at this level" and trinket.levelStoodIn == true and trinket.levelFilled == true,
            "both: a quest AllTheThings has no level for is trivial by QuestieDB's (" .. tostring(trinket.reason) .. ")")
        Check(trinket.pending == false and trinketInfo and trinketInfo.waitingFor == nil, "both: with no wait either")
        Equal(trinket.role, "turned in, objective", "both: what the item is to the quest by AllTheThings first, QuestieDB's word after it")
        -- The client's word, once it holds the quest's data, comes before QuestieDB's.
        -- Its answer is matched to the quest, which is judged again (CompareWithClient).
        world.haveData[9150] = true
        local what = world.env.CaerdonQuestItems:CompareWithClient({ 9150 })
        Check(what ~= nil and tostring(what):find("quest 9150", 1, true) ~= nil,
            "both: the answer for that quest is another one for its icon (" .. tostring(what) .. ")")
        trinket = world.Only(TRINKET)
        Check(trinket.eligible == true,
            "both: the client holding the quest and not calling it trivial, it is still to come (" .. tostring(trinket.reason) .. ")")
        Equal(trinket.name, "Quest 9150", "both: and under the client's title for it, once it holds one")
        Check(trinket.questLevel == 12 and trinket.levelStoodIn == true,
            "both: its level still QuestieDB's where the client names none")
        world.levels[9150] = 31
        world.env.CaerdonWardrobe:RefreshItems()
        trinket = world.Only(TRINKET)
        Check(trinket.questLevel == 31 and trinket.levelFromClient == true and trinket.levelStoodIn ~= true,
            "both: and the client's once it names one (" .. tostring(trinket.questLevel) .. ")")
        Equal(trinket.levelFilled, true, "both: the level it asks for staying QuestieDB's, which no client says")
        world.haveData[9150], world.levels[9150] = nil, nil
        world.namespace.QuestClient:Forget()
        world.env.CaerdonWardrobe:RefreshItems()

        info = world.Info(FANG)
        byQuest = {}
        for _, entry in ipairs(info and info.quests or {}) do
            byQuest[entry.questID] = entry
        end
        Check(byQuest[9300] ~= nil and byQuest[9300].source == "QuestieDB" and byQuest[9300].eligible == true,
            "both: QuestieDB's own quest for the fang is still to come")
        Check(byQuest[9102] ~= nil and byQuest[9102].source == "AllTheThings" and byQuest[9102].eligible == true,
            "both: and the one only AllTheThings has is judged from it")

        -- Marks of reputation beside QuestieDB: the marks of the source a quest is judged from
        -- are the ones judged by, and the other's stand where that one has none of the kind.
        local quest = world.Only(FEATHER)
        local mark = quest.reputation and quest.reputation[1] or {}
        Check(quest.source == "AllTheThings" and mark.below == 21000 and mark.source == "AllTheThings",
            "both: a quest QuestieDB has no mark for has AllTheThings' mark")
        world.points[FURBOLGS] = 21000
        world.After("UPDATE_FACTION")
        Check(world.Only(FEATHER).over == true, "both: and is behind the toon at it")
        Equal(world.Status(FEATHER), "sellable", "both: its item then one to get rid of")
        local row = world.Row(FEATHER, "9141 Feathers Again") or ""
        Check(row:find("offered below 21000 with The Furbolgs (faction 576) by AllTheThings, where the toon has 21000", 1, true) ~= nil,
            "both: the export says whose mark it is (" .. row .. ")")
        -- Where the two differ the judging source's mark stands, and the export has the other.
        world.points[CLAN] = 2000
        world.After("UPDATE_FACTION")
        quest = world.Only(BADGE)
        mark = quest.reputation and quest.reputation[1] or {}
        Check(mark.from == 3000 and mark.source == "AllTheThings" and quest.reason == "needs reputation",
            "both: where both have a mark AllTheThings' is the one judged by (" .. tostring(quest.reason) .. ")")
        row = world.Row(BADGE, "9143 A Badge for the Clan") or ""
        Check(row:find("offered from 3000 with The Clan (faction 471) by AllTheThings, where the toon has 2000 (QuestieDB has 1500 with faction 471)", 1, true) ~= nil,
            "both: and the export has QuestieDB's beside it (" .. row .. ")")
        do
            local compared = world.env.CaerdonQuestItems:CompareSources(9143) or { QuestieDB = {}, AllTheThings = {} }
            Check(compared.QuestieDB.reason == "upcoming" and compared.AllTheThings.reason == "needs reputation" and
                compared.AllTheThings.marksFilled == nil,
                "both: judged from QuestieDB its own mark is the one, as the comparison has it")
        end
        -- AllTheThings' upper mark at Exalted is no word on where a quest stops being offered,
        -- so QuestieDB's bound stands there, and is said to be QuestieDB's.
        world.points[FURBOLGS] = 42000
        world.After("UPDATE_FACTION")
        quest = world.Only(SIGIL)
        Check(quest.over == true and quest.reputation and quest.reputation[1].below == 42000 and
            quest.reputation[1].source == "QuestieDB" and quest.reputation[1].other == nil,
            "both: QuestieDB's mark at Exalted is a bound, where AllTheThings has none")
        row = world.Row(SIGIL, "9142 Sigils Again") or ""
        Check(row:find("offered below 42000 with The Furbolgs (faction 576) by QuestieDB (AllTheThings has no bound of that kind)", 1, true) ~= nil,
            "both: and the export says whose it is (" .. row .. ")")

        -- The test addon's run over every quest and item (/cwtest questsources): its real
        -- code against this world, as it stands by now.
        do
            local wanted = { ["Core.lua"] = true, ["QuestSources.lua"] = true }
            local T = H.LoadAddon(world.client, "CaerdonWardrobe_Tests", H.addonDir .. "/CaerdonWardrobe_Tests",
                function(relative) return not wanted[relative] end)
            world.client:Fire("ADDON_LOADED", "CaerdonWardrobe_Tests")
            T.CompareQuestSources()
            Check(world.client:TickUntil(function() return not T.IsBusy() end, 120), "run: the job ends")
            local record = select(2, next(T.db.questSources or {})) or {}
            local quests, items = record.quests or {}, record.items or {}
            Equal(record.note, nil, "run: the sources were compared")
            Equal(record.judging, "AllTheThings", "run: it says which source judges")
            Equal(quests.inQuestieDB, 14, "run: every quest of QuestieDB's is asked about")
            Equal(quests.inBoth, 13, "run: those AllTheThings has too are compared")
            -- The cloth's by its level, the ribbon's outleveled by QuestieDB alone, the badge's
            -- by the two marks of reputation, the oil's by the object that provides it.
            Equal(quests.differ, 4, "run: four of them are another answer for an icon")
            local given = quests.states and quests.states["to be started -> upcoming"] or {}
            Check(given.count == 1 and given.reasons and given.reasons["starter item not owned -> upcoming"] ~= nil,
                "run: one of them a quest only an item starts by QuestieDB, and an object provides by AllTheThings")
            local past = quests.states and quests.states["behind it -> to be started"] or {}
            Check(past.count == 1 and past.reasons and past.reasons["repeatable -> repeatable"] ~= nil,
                "run: one of them under the same reason's name by both")
            local states = quests.states and quests.states["kept out by the options -> upcoming"] or {}
            local reasons = states.reasons and states.reasons["needs level N -> upcoming"] or {}
            Check(states.count == 1 and reasons.count == 1 and reasons.examples[1] == 9101,
                "run: counted by what it goes from and to, with the quest")
            Equal(quests.same, 9, "run: the others are the same, for the same reason")
            Check(quests.levelFilled >= 1 and quests.levelStoodIn >= 1, "run: what QuestieDB filled in is counted")
            -- What of QuestieDB's was used for a quest judged from AllTheThings, each asked
            -- last: its ties for the two quests AllTheThings has no tie of its own for, its
            -- bound at Exalted for the one AllTheThings has none for.
            Check(quests.tiesFilled == 2 and quests.tiesDecided == 2 and quests.ties and
                quests.ties["parent quest completed"] ~= nil and quests.ties["no longer offered"] ~= nil,
                "run: QuestieDB's ties are counted where they were used, by what they said (" .. tostring(quests.tiesFilled) .. ")")
            Equal(quests.marksFilled, 1, "run: and a mark of reputation that was QuestieDB's")
            -- The cloth and the oil, the key that starts the oil's quest, the badge and the ribbon.
            Equal(items.differ, 5, "run: five items would come out another way")
            local kind = items.kinds and items.kinds["its quests are out of reach for now -> a quest still to come takes it, its quests take N"] or {}
            Check(kind.count == 2 and kind.examples[1] == CLOTH, "run: the cloth, by what it goes from and to")
            Check(items.withShared >= 4 and items.withQuests > items.withShared, "run: items whose quests one source has are not compared")
            Equal(#T.db.errors, 0, "run: no error of the tests' own")
            for _, entry in ipairs(T.db.errors) do
                Check(false, "run: " .. tostring(entry.message))
            end
        end
        Equal(#world.client.errors, 0, "both: no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            Check(false, "error: " .. message)
        end
    end
end
