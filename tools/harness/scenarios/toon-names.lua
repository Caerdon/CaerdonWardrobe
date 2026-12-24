-- What a toon's saved data is filed under below the realm's key: its name, and both names
-- where it has two (CaerdonAPI:GetToonKey).
--
-- On WoW Forever a toon has a name and a second name, and UnitName returns both. The first
-- alone names no toon there: two toons of an account may share it, and the game refuses it
-- as a mail's recipient. Everything was filed under the first name alone before, so two such
-- toons would have had one record of each kind between them and never been "another toon"
-- to each other.
--
-- The game is hand-made, so this checks the logic. That UnitName returns the two names is
-- read in Blizzard's code (Blizzard_FrameXMLUtil/Camelot/NameUtil.lua) and was seen in a
-- client's saved data (two toons of one account with different second values, and no realm
-- name); neither is shown here.
--
-- Real code: the whole addon, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 31 }
    local RECIPE = 900100
    local CLOTH, ORE = 900200, 900201
    local SERVER = "server 6928"
    local FULL = "Zzyxa Farname"

    local function Items()
        return {
            [RECIPE] = { name = "Recipe: Zz Stew", quality = 1, level = 10, minLevel = 0, type = "Recipe",
                subType = "Cooking", stack = 1, price = 10, classID = 9, subClassID = 5 },
        }
    end

    -- A client, with what was saved before it started and the toon's second name (nil for a
    -- toon with one name, in a client that names its realm). Returns the client's globals,
    -- the client and the hand-made world.
    local function Start(saved, second)
        local world = { attached = {}, sent = {} }
        local game = H.StockGame(TOON, Items())
        if second then
            game:Set("UnitName", function() return TOON.name, second end)
            game:Set("GetRealmName", function() return "" end)
            game:Set("UnitGUID", function() return "Player-6928-0000ABCD" end)
        end
        game:Set("C_Reputation.GetNumFactions", function() return 1 end)
        game:Set("C_Reputation.GetFactionDataByIndex", function(index)
            return index == 1 and { factionID = 72, name = "Stormwind", reaction = 6, isHeader = false } or nil
        end)
        game:Set("GetSendMailItem", function(slot)
            local entry = world.attached[slot]
            if entry then return "an item", entry[1], 134400, entry[2] end
        end)
        game:Set("SendMail", function(recipient) world.sent[#world.sent + 1] = recipient end)
        local client = H.Client.New({ flavor = second and "forever" or "retail", provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        for name, value in pairs(saved or {}) do
            rawset(client.env, name, H.DeepCopy(value))
        end
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        Equal(#client.errors, 0, "start: no error reached the error handler (" .. tostring(client.errors[1]) .. ")")
        return client.env, client, world, namespace
    end

    local function Names(toons)
        local names = {}
        for index, toon in ipairs(toons) do
            names[index] = toon.name
        end
        return table.concat(names, ", ")
    end

    -- One name: filed under it, as it always was, and nothing is moved.
    do
        local env = Start({ CaerdonRecipeData = { Farrealm = { Zzyxa = { knownRecipes = { Bolt = 7 } }, Zzalt = { knownRecipes = { Ore = 3 } } } } })
        local key, from = env.CaerdonAPI:GetToonKey()
        Equal(key, "Zzyxa", "one name: a toon with one name is filed under it")
        Equal(from, "the toon's name", "one name: and says so")
        Equal(env.CaerdonAPI:GetToonTakeOver(), nil, "one name: nothing is taken over")
        Equal(env.CaerdonRecipeData.Farrealm.Zzyxa.knownRecipes.Bolt, 7, "one name: the toon's record is where it was")
        local toons = env.CaerdonToons:GetToons()
        Check(toons[1].name == "Zzyxa" and toons[1].isPlayer == true and toons[2].name == "Zzalt",
            "one name: the realm's toons are the two: " .. Names(toons))
    end

    -- Two names, and records from before under the first alone, in every table that is
    -- filed by realm and toon: each is taken over, and the other toons stay as they are.
    do
        local saved = {
            CaerdonRecipeData = { [SERVER] = {
                Zzyxa = { knownRecipes = { Bolt = 7 }, scannedProfessions = { Tailoring = true }, tools = {},
                    recipes = { Tailoring = { rank = 80, line = "Tailoring", recipes = { [5001] = { name = "Zz Robe", reagents = { [CLOTH] = 2 } } } } } },
                Zzalt = { knownRecipes = { Ore = 3 },
                    recipes = { Mining = { rank = 150, line = "Mining", recipes = { [5002] = { name = "Zz Bar", reagents = { [ORE] = 1 } } } } } },
            } },
            CaerdonProfessionData = { [SERVER] = { Zzyxa = { Tailoring = { skillLevel = 80 } }, Zzalt = { Mining = { skillLevel = 150 } } } },
            CaerdonRefreshData = { [SERVER] = { Zzyxa = { standings = { [72] = 4, [47] = 5 }, chosenGearSet = 3 },
                Zzalt = { standings = { [47] = 5 }, values = { [47] = 100 }, level = 20 } } },
            CaerdonLearnerData = { [SERVER] = { Zzyxa = { answers = { [RECIPE] = "known" }, spells = {} }, Zzalt = { answers = {}, spells = {} } } },
            CaerdonClassReagentData = { [SERVER] = { Zzyxa = { class = "HUNTER", spells = {}, trainer = {} },
                Zzalt = { class = "SHAMAN", spells = { [131] = { name = "Water Breathing", reagents = "Shiny Fish Scales" } }, trainer = {} } } },
            CaerdonLedgerData = { [SERVER] = { Zzyxa = { bags = { [RECIPE] = 1 } }, Zzalt = { bags = {} } } },
            CaerdonToonData = { [SERVER] = { Zzyxa = { keeps = { Tailoring = "known" } } } },
        }
        local env, client, world, namespace = Start(saved, "Farname")
        local key, from = env.CaerdonAPI:GetToonKey()
        Equal(key, FULL, "two names: the key is both names")
        Equal(from, "the toon's two names", "two names: and says so")
        for _, name in ipairs(env.CaerdonAPI:GetToonTables()) do
            local records = env[name] and env[name][SERVER]
            Check(type(records) == "table" and type(records[FULL]) == "table" and records.Zzyxa == nil,
                "two names: " .. name .. " has the toon's record under both names and none under the first")
        end
        Equal(#env.CaerdonAPI:GetToonTables(), 7, "two names: which is every table filed by realm and toon")
        local mine = env.CaerdonRecipeData[SERVER][FULL]
        Check(mine.knownRecipes.Bolt == 7 and mine.recipes.Tailoring.recipes[5001] ~= nil and mine.scannedProfessions.Tailoring == true,
            "two names: the recorded recipes came along, with nothing recorded again")
        Equal(env.CaerdonRefreshData[SERVER][FULL].chosenGearSet, 3, "two names: so did the gear set last put on")
        Equal(env.CaerdonLearnerData[SERVER][FULL].answers[RECIPE], "known", "two names: and what the toon said it can learn")
        Equal(env.CaerdonToons:GetOwnProfessionChoice("Tailoring"), "known", "two names: and what the player chose for its profession")
        local taken = env.CaerdonAPI:GetToonTakeOver()
        Check(taken ~= nil and taken.from == "Zzyxa" and taken.tables == 7, "two names: the export has what was taken over: " ..
            tostring(taken and taken.tables))
        -- The other toon is under the name it was filed under, until it is played.
        Check(env.CaerdonRecipeData[SERVER].Zzalt ~= nil, "two names: another toon's record stays under its first name")
        Equal(env.CaerdonRecipe:GetToonRank("Zzalt", "Mining"), 150, "two names: and is read there")
        -- The played toon is no other toon to itself: not for what its recipes take, and not
        -- for who could learn a recipe.
        local cloth, ore = env.CaerdonIngredients:GetRecordedUses(CLOTH), env.CaerdonIngredients:GetRecordedUses(ORE)
        Check(cloth == nil or #cloth.others == 0, "two names: what the played toon's recipe takes is not another toon's use: " ..
            tostring(cloth and cloth.others[1] and cloth.others[1].toon))
        Check(ore ~= nil and #ore.others == 1 and ore.others[1].toon == "Zzalt", "two names: what the other toon's recipe takes is")
        local learners = env.CaerdonRecipe:GetOtherToonRecipeInfo({
            GetItemSubType = function() return "Tailoring" end,
            GetItemName = function() return "Pattern: Zz Robe" end,
        })
        local listed = {}
        for _, list in pairs(type(learners) == "table" and learners or {}) do
            for _, toon in ipairs(type(list) == "table" and list or {}) do
                if type(toon) == "table" and toon.name then
                    listed[#listed + 1] = toon.name
                end
            end
        end
        Equal(table.concat(listed, ", "), "", "two names: and the played toon is not asked whether it could learn a recipe")
        local toons = env.CaerdonToons:GetToons()
        Check(#toons == 2 and toons[1].name == FULL and toons[1].isPlayer == true and toons[2].name == "Zzalt" and toons[2].isPlayer == false,
            "two names: the realm's toons are the two, the played one by both names: " .. Names(toons))
        local others = namespace.Refresh:GetOtherToons()
        Check(#others == 1 and others[1].name == "Zzalt", "two names: the standings' other toons are the other one alone")
        -- What is written from here on goes under both names.
        client:Fire("PLAYER_ENTERING_WORLD", false, true)
        client:Fire("UPDATE_FACTION")
        client:Tick(40)
        env.CaerdonEquipment:NoteGearSetPutOn(true, 5)
        env.CaerdonToons:SetProfessionMode(FULL, "Tailoring", "favorites")
        for _, name in ipairs(env.CaerdonAPI:GetToonTables()) do
            Check(env[name][SERVER].Zzyxa == nil, "two names: nothing is written to " .. name .. " under the first name again")
        end
        Equal(env.CaerdonRefreshData[SERVER][FULL].chosenGearSet, 5, "two names: the gear set put on is kept under both")
        Equal(env.CaerdonRefreshData[SERVER][FULL].standings[72], 6, "two names: and the standings read now")
        Equal(env.CaerdonToonData[SERVER][FULL].keeps.Tailoring, "favorites", "two names: and the player's choice")
        Equal(env.CaerdonToons:Forget(FULL), 0, "two names: the played toon is not forgotten by its key")
        Check(env.CaerdonToons:Forget("Zzalt") > 0 and env.CaerdonRecipeData[SERVER].Zzalt == nil,
            "two names: another toon is, by the name it is filed under")
        Equal(#client.errors, 0, "two names: no error by then (" .. tostring(client.errors[1]) .. ")")
    end

    -- Two toons of one first name: two records, each the other's "another toon", named
    -- by both names. A record from before under the first name alone goes to the one that
    -- is played first, and fills what its own record has not.
    do
        local saved = {
            CaerdonRecipeData = { [SERVER] = {
                ["Zzyxa Othername"] = { knownRecipes = { Ore = 3 }, recipes = { Mining = { 3 } } },
                [FULL] = { knownRecipes = { Bolt = 8 } },
                Zzyxa = { knownRecipes = { Bolt = 7, Stew = 11 } },
            } },
            CaerdonProfessionData = { [SERVER] = { ["Zzyxa Othername"] = { Mining = { skillLevel = 150 } }, [FULL] = { Tailoring = { skillLevel = 80 } } } },
            CaerdonRefreshData = { [SERVER] = { ["Zzyxa Othername"] = { standings = { [47] = 5 }, values = { [47] = 100 }, level = 20 } } },
            CaerdonLedgerData = { [SERVER] = { ["Zzyxa Othername"] = { bags = {} }, ["Zzalt Elsename"] = { bags = {} }, Zzbank = { bags = {} },
                ["Zzdup Aname"] = { bags = {} }, ["Zzdup Bname"] = { bags = {} } } },
        }
        local env, client, world, namespace = Start(saved, "Farname")
        local recipes = env.CaerdonRecipeData[SERVER]
        Check(recipes[FULL] ~= nil and recipes["Zzyxa Othername"] ~= nil and recipes.Zzyxa == nil,
            "shared: the two toons of one first name have a record each")
        Equal(recipes[FULL].knownRecipes.Bolt, 8, "shared: where the record under both names says something it stands")
        Equal(recipes[FULL].knownRecipes.Stew, 11, "shared: and the one under the first name fills what it has not")
        Equal(recipes["Zzyxa Othername"].knownRecipes.Ore, 3, "shared: the other toon's record is untouched")
        Equal(env.CaerdonRecipe:GetToonRank("Zzyxa Othername", "Mining"), 150, "shared: the other is read as another toon")
        local toons = env.CaerdonToons:GetToons()
        local byName = {}
        for _, toon in ipairs(toons) do
            byName[toon.name] = toon
        end
        Check(byName[FULL] ~= nil and byName[FULL].isPlayer == true and byName["Zzyxa Othername"] ~= nil and
            byName["Zzyxa Othername"].isPlayer == false, "shared: the played one is one of them and not the other: " .. Names(toons))
        local others = namespace.Refresh:GetOtherToons()
        Check(#others == 1 and others[1].name == "Zzyxa Othername", "shared: the standings' other toons have the other one")

        -- A mail's recipient: the toon of both names typed, in either way the game joins them;
        -- the one toon of a first name; nobody where the second name is another's.
        local ledger = env.CaerdonLedgerData[SERVER]
        local function Send(recipient)
            for _, record in pairs(ledger) do
                record.sent = nil
            end
            world.attached = { { RECIPE, 1 } }
            env.SendMail(recipient, "subject", "")
            client:Fire("MAIL_SEND_SUCCESS")
            local got = {}
            for name, record in pairs(ledger) do
                if type(record.sent) == "table" and record.sent[RECIPE] then
                    got[#got + 1] = name
                end
            end
            table.sort(got)
            return table.concat(got, ", ")
        end
        Equal(Send("Zzyxa Othername"), "Zzyxa Othername", "mail: both names typed are that toon")
        Equal(Send("zzyxa-othername"), "Zzyxa Othername", "mail: also joined as a link joins them, in any case")
        Equal(Send("Zzalt Elsename"), "Zzalt Elsename", "mail: another toon by both names")
        Equal(Send("Zzalt"), "Zzalt Elsename", "mail: the one toon of a first name is found by it")
        Equal(Send("Zzalt Strangername"), "", "mail: a second name that is not the toon's is somebody else")
        Equal(Send("Zzdup"), "", "mail: of two toons of one first name neither is picked by it")
        Equal(Send("Zzdup Bname"), "Zzdup Bname", "mail: and each is found by both names")
        Equal(Send("Zzbank Anyname"), "Zzbank", "mail: a toon filed under one name is found whatever follows it")
        Equal(Send("Zzyxa"), "Zzyxa Othername", "mail: the first name of the played toon is the other toon of it")
        Equal(Send(FULL), "", "mail: the played toon is nobody to send to")
        Equal(Send("Stranger Othername"), "", "mail: a stranger is not noted")
        local note = ledger["Zzalt Elsename"]
        Send("Zzalt Elsename")
        Equal(note.sent[RECIPE][1].from, FULL, "mail: the note says who sent it, by both names")
        Equal(#client.errors, 0, "shared: no error by then (" .. tostring(client.errors[1]) .. ")")
    end

    -- The realm's take-over and the name's in one login: what was filed under the realm's old
    -- name and under the empty key, by the first name, ends under the server's number and
    -- both names.
    do
        local saved = {
            CaerdonRecipeData = {
                ["Old Realm Name"] = { Zzyxa = { knownRecipes = { Bolt = 7 } }, Zzalt = { knownRecipes = { Ore = 3 } } },
                [""] = { Zzyxa = { knownRecipes = { Stew = 11 } }, [FULL] = { knownRecipes = { Fish = 9 } } },
            },
        }
        local env = Start(saved, "Farname")
        local recipes = env.CaerdonRecipeData
        local mine = recipes[SERVER] and recipes[SERVER][FULL]
        Check(mine ~= nil and mine.knownRecipes.Bolt == 7 and mine.knownRecipes.Stew == 11 and mine.knownRecipes.Fish == 9,
            "both take-overs: the old realm's record, the empty key's and one filed there under both names are one")
        Check(recipes[SERVER].Zzyxa == nil and recipes["Old Realm Name"] == nil and recipes[""] == nil,
            "both take-overs: and nothing is left where they were")
        Check(recipes[SERVER].Zzalt ~= nil, "both take-overs: the realm's other toon came along under its name")
    end

    -- A toon with two names and nothing saved: a record under both, and none under the first.
    do
        local env = Start({}, "Farname")
        local recipes = env.CaerdonRecipeData[SERVER]
        Check(type(recipes) == "table" and type(recipes[FULL]) == "table" and recipes.Zzyxa == nil,
            "new toon: filed under both names from the start")
        local taken = env.CaerdonAPI:GetToonTakeOver()
        Check(taken ~= nil and taken.tables == 0, "new toon: and the export says there was nothing to take over")
    end
end
