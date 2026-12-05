-- The player's toons on the realm (CaerdonToons.lua) and their settings page (config/Toons.lua).
--
-- A toon's profession counts until the player sets it aside, and a toon is kept until the
-- player has it forgotten. Both are said on the Toons page, of any toon, from any toon, and
-- saved for the account by realm and toon (CaerdonToonData). Here:
--   1. The list: every toon some saved table has a record of, the played one first, each with
--      the professions its saved ranks name. One it dropped is not listed, one of several
--      skill lines has no rank of its own, and a toon with a recording and no saved rank has
--      the rank of its recording.
--   2. The page has a block per toon: its name, a switch per profession, and a button to
--      forget it. The played toon has no button.
--   3. A click on a switch writes the choice for that toon and refreshes the icons once. It
--      does not touch the player's settings or the played toon's own.
--   4. The button asks first. Only the answer removes the toon, from every table and from
--      the page, which is then as much shorter.
--
-- What the choice does to an ingredient and to a recipe is scenarios/ingredients.lua.
--
-- The frames are the harness's, with a checkbox's state and text added as in
-- scenarios/character-settings.lua. Real text widths, wrapping and the page's look are not
-- in it, and neither is the client's dialog: the scenario answers it.
--
-- Real code: the whole addon's item side, config/Config.lua, ConfigPanel.lua and Toons.lua,
-- Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 40 }
    local COOKING, FIRST_AID = 185, 129
    -- A book one of the toons said it can learn (CaerdonLearners).
    local BOOK = 970012

    local function Same(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then
            return a == b
        end
        for key, value in pairs(a) do
            if not Same(value, b[key]) then
                return false
            end
        end
        for key in pairs(b) do
            if a[key] == nil then
                return false
            end
        end
        return true
    end

    local function Recording(rank)
        return { skillLine = COOKING, rank = rank, maxRank = 225, line = "Cooking", complete = true, build = "70938",
            recipes = {} }
    end
    local function Recipes(recipes)
        return { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = recipes or {} }
    end

    local function Start(flavor)
        local game = H.StockGame(TOON, {})
        local world = { game = game, refreshes = {}, details = {}, registrants = {}, popups = {} }
        local professions = { { "Cooking", COOKING, 150 }, { "First Aid", FIRST_AID, 225 } }
        game:Set("GetProfessions", function() return 1, 2 end)
        game:Set("GetProfessionInfo", function(index)
            local profession = professions[index]
            if profession then
                return profession[1], 134400, profession[3], 300, 0, 0, profession[2]
            end
        end)
        game:Set("Settings.RegisterCanvasLayoutSubcategory", function() return {}, {} end)
        game:Set("SettingsRegistrar.AddRegistrant", function(_, registrant)
            world.registrants[#world.registrants + 1] = registrant
        end)
        game:Set("PlaySound", function() end)
        world.tooltip = { lines = {} }
        game:Set("GameTooltip", {
            SetOwner = function(_, owner) world.tooltip.owner, world.tooltip.lines = owner, {} end,
            GetOwner = function() return world.tooltip.owner end,
            SetText = function(_, text) world.tooltip.title = text end,
            AddLine = function(_, text) table.insert(world.tooltip.lines, text) end,
            Show = function() end,
            Hide = function() world.tooltip.owner = nil end,
        })
        game:Set("SOUNDKIT", { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 })
        -- The client's dialog, as far as being asked: the scenario gives the answer.
        game:Set("StaticPopup_Show", function(which, text, _, data)
            world.popups[#world.popups + 1] = { which = which, text = text, data = data }
        end)

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        local env = client.env
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)

        local newFrame = env.CreateFrame
        rawset(env, "CreateFrame", function(frameType, name, parent, template)
            local frame = newFrame(frameType, name, parent, template)
            if frameType == "CheckButton" then
                local checked, enabled = false, true
                rawset(frame, "SetChecked", function(_, value) checked = value and true or false end)
                rawset(frame, "GetChecked", function() return checked end)
                rawset(frame, "SetEnabled", function(_, value) enabled = value and true or false end)
                rawset(frame, "IsEnabled", function() return enabled end)
                rawset(frame, "Text", newFrame("FontString", nil, frame))
            end
            return frame
        end)

        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/ConfigPanel.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Toons.lua", namespace)
        rawset(env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        -- What earlier sessions saved. The played toon's ranks; a toon with a profession of
        -- one line as WoW Forever has it, one on its base line, and one it dropped; a toon
        -- whose profession is several lines; a toon known to the ledger and the learners
        -- alone; a toon with a recording and no saved rank.
        rawset(env, "CaerdonProfessionData", { Farrealm = {
            Zzyxa = { Cooking = { skillLevel = 150 }, ["First Aid"] = { skillLevel = 225 } },
            Dorn = {
                Cooking = { childSkillLines = { Cooking = { skillLevel = 100 } } },
                Tailoring = { skillLevel = 80 },
                Herbalism = { skillLevel = 0, childSkillLines = { Herbalism = { skillLevel = 0 } } },
            },
            Mira = { Tailoring = { skillLevel = 0, childSkillLines = { ["Outland Tailoring"] = { skillLevel = 30 } } } },
        } })
        rawset(env, "CaerdonRecipeData", { globalRecipeNameToID = {}, Farrealm = {
            Dorn = Recipes({ Cooking = Recording(90) }),
            Vex = Recipes({ Cooking = Recording(40) }),
        } })
        rawset(env, "CaerdonLedgerData", { Farrealm = { Olaf = { bags = {}, bank = {}, mail = {}, sent = {}, asked = {} } } })
        rawset(env, "CaerdonLearnerData", { Farrealm = { Olaf = { answers = { [BOOK] = "own" }, spells = {} } } })
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        world.client, world.env, world.namespace = client, env, namespace

        local core = env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(reason, detail, changed)
            world.refreshes[#world.refreshes + 1] = reason
            world.details[#world.details + 1] = detail
            return refreshItems(self, reason, detail, changed)
        end

        namespace.SettingsCategory = namespace.SettingsCategory or {}
        local framesBefore = #client.frames
        for _, registrant in ipairs(world.registrants) do
            registrant()
        end
        for index = framesBefore + 1, #client.frames do
            if rawget(client.frames[index], "OnRefresh") then
                world.page = client.frames[index]
            end
        end
        return world
    end

    for _, flavor in ipairs({ "forever", "retail" }) do
        local function Label(text) return flavor .. ": " .. text end
        local world = Start(flavor)
        local env = world.env
        local toons = env.CaerdonToons
        Equal(#world.client.errors, 0, Label("start: no error reached the error handler"))
        for _, message in ipairs(world.client.errors) do
            Check(false, Label("start: " .. tostring(message)))
        end
        Equal(#world.registrants, 1, Label("start: the Toons page asked to be built"))
        Check(world.page ~= nil, Label("start: and its frame is there to be refreshed"))

        -- 1. The list.
        local function Describe()
            local parts = {}
            for _, toon in ipairs(toons:GetToons()) do
                local professions = {}
                for _, profession in ipairs(toon.professions) do
                    professions[#professions + 1] = profession.name .. "=" .. tostring(profession.rank) ..
                        (profession.counts and "" or " aside")
                end
                parts[#parts + 1] = toon.name .. (toon.isPlayer and "*" or "") .. "[" .. table.concat(professions, ",") .. "]"
            end
            return table.concat(parts, " ")
        end
        Equal(Describe(), "Zzyxa*[Cooking=150,First Aid=225] Dorn[Cooking=100,Tailoring=80] Mira[Tailoring=nil] Olaf[] Vex[Cooking=40]",
            Label("list: the played toon first, the others by name, each with the professions it has"))

        -- 2. The page.
        local list = env.CaerdonWardrobetoonList
        Check(list ~= nil, Label("page: the Toons page has the list"))
        local function Blocks()
            local shown = {}
            for _, block in ipairs(list.blocks) do
                if block:IsShown() then
                    shown[#shown + 1] = block
                end
            end
            return shown
        end
        local function Block(title)
            for _, block in ipairs(Blocks()) do
                if block.title:GetText() == title then
                    return block
                end
            end
            return nil
        end
        local function Switches(block)
            local parts = {}
            for _, check in ipairs(block.checks) do
                if check:IsShown() then
                    parts[#parts + 1] = tostring(check.label:GetText()) .. (check:GetChecked() and " on" or " off")
                end
            end
            return table.concat(parts, ", ")
        end
        local function Switch(block, text)
            for _, check in ipairs(block.checks) do
                if check:IsShown() and check.label:GetText() == text then
                    return check
                end
            end
            return nil
        end
        local function Click(check, checked)
            world.refreshes, world.details = {}, {}
            check:SetChecked(checked)
            check:GetScript("OnClick")(check)
        end
        local function Hover(control)
            control:GetScript("OnEnter")(control)
            local text = table.concat(world.tooltip.lines, "\n")
            control:GetScript("OnLeave")(control)
            return text
        end
        local function Says(text, part)
            return type(text) == "string" and text:find(part, 1, true) ~= nil
        end

        Equal(#Blocks(), 5, Label("page: a block per toon"))
        Equal(Blocks()[1].title:GetText(), "Zzyxa  (this toon)", Label("page: the played toon first, and named as that"))
        local own, dorn, mira, olaf, vex = Block("Zzyxa  (this toon)"), Block("Dorn"), Block("Mira"), Block("Olaf"), Block("Vex")
        Check(own and dorn and mira and olaf and vex, Label("page: each toon by its name"))
        Equal(Switches(own), "Cooking (150) on, First Aid (225) on", Label("page: a switch per profession with its rank, on"))
        Equal(Switches(dorn), "Cooking (100) on, Tailoring (80) on", Label("page: another toon's, without the one it dropped"))
        Equal(Switches(mira), "Tailoring on", Label("page: no rank where the profession has none of its own"))
        Equal(Switches(vex), "Cooking (40) on", Label("page: the rank of its recording where no rank is saved"))
        Equal(Switches(olaf), "", Label("page: no switch for a toon without a profession"))
        Check(olaf.note:IsShown() and olaf.note:GetText() == "No professions recorded.", Label("page: which the block says"))
        Check(not dorn.note:IsShown(), Label("page: and no such line where there are some"))
        Check(not own.button:IsShown(), Label("page: the played toon cannot be forgotten"))
        Check(dorn.button:IsShown() and olaf.button:IsShown() and dorn.button:GetText() == "Forget",
            Label("page: every other toon has the button"))
        Check(not Blocks()[1].line:IsShown() and Blocks()[2].line:IsShown(), Label("page: a line between the blocks"))
        local cooking = Switch(dorn, "Cooking (100)")
        Check(Says(Hover(cooking), "Unticked: Cooking counts for nothing for Dorn."),
            Label("page: a switch's tooltip says what it does, for that toon"))
        Check(Says(Hover(olaf.button), "Removes everything this addon has saved about Olaf"),
            Label("page: and the button's what is removed"))

        -- 3. A click on a switch.
        local configBefore = H.DeepCopy(env.CaerdonWardrobeConfig)
        Click(cooking, false)
        Equal(env.CaerdonToonData.Farrealm.Dorn.setAside.Cooking, true, Label("click: the choice is saved for that toon, by realm"))
        Equal(table.concat(world.refreshes, ","), "toons", Label("click: with one refresh"))
        Equal(world.details[1], "Dorn's Cooking set aside", Label("click: that names the choice"))
        Check(Same(configBefore, env.CaerdonWardrobeConfig), Label("click: the player's settings are as they were"))
        Equal(env.CaerdonWardrobeCharacterConfig, nil, Label("click: and nothing is written for the played toon alone"))
        Equal(toons:CountsProfession("Dorn", "Cooking"), false, Label("click: the profession no longer counts"))
        Equal(toons:CountsProfession("Dorn", "Tailoring"), true, Label("click: its other one does"))
        Equal(toons:CountsProfession("Vex", "Cooking"), true, Label("click: and so does another toon's of that name"))
        Equal(table.concat(toons:GetToonsSettingAside("Cooking"), ","), "Dorn", Label("click: the toons that set it aside are named"))
        -- The page shows what is saved each time it is displayed.
        world.page.OnRefresh()
        Equal(Switches(Block("Dorn")), "Cooking (100) off, Tailoring (80) on", Label("click: the page shows the choice when it is next displayed"))
        -- The played toon's own profession, from its own block.
        Click(Switch(own, "First Aid (225)"), false)
        Equal(env.CaerdonToonData.Farrealm.Zzyxa.setAside["First Aid"], true, Label("click: the played toon's is saved the same way"))
        Equal(toons:CountsOwnProfession("First Aid"), false, Label("click: and read as its own"))
        Equal(table.concat(toons:GetToonsSettingAside("First Aid"), ","), "", Label("click: it is not one of the other toons"))
        Click(Switch(own, "First Aid (225)"), true)
        Equal(env.CaerdonToonData.Farrealm.Zzyxa, nil, Label("click: switched on again, nothing is left of the choice"))
        Click(Switch(Block("Dorn"), "Cooking (100)"), true)
        Equal(next(env.CaerdonToonData.Farrealm), nil, Label("click: for either toon"))
        Equal(table.concat(world.refreshes, ","), "toons", Label("click: each with its one refresh"))
        -- Saved data that is no table reads as "counts" and is replaced by the first choice.
        rawset(env, "CaerdonToonData", 7)
        Equal(toons:CountsProfession("Dorn", "Cooking"), true, Label("saved: data that is no table reads as nothing chosen"))
        Click(Switch(Block("Dorn"), "Cooking (100)"), false)
        Equal(env.CaerdonToonData.Farrealm.Dorn.setAside.Cooking, true, Label("saved: and the first choice replaces it"))

        -- 4. Forgetting a toon: asked first, and only the answer removes it.
        local heightBefore = list:GetHeight()
        world.refreshes, world.details = {}, {}
        dorn = Block("Dorn")
        dorn.button:GetScript("OnClick")(dorn.button)
        Equal(#world.popups, 1, Label("forget: the button asks"))
        Equal(world.popups[1].text, "Dorn", Label("forget: naming the toon"))
        Check(env.CaerdonProfessionData.Farrealm.Dorn ~= nil and #world.refreshes == 0, Label("forget: and nothing is removed by the question"))
        local dialog = env.StaticPopupDialogs[world.popups[1].which]
        Check(dialog ~= nil and Says(dialog.text, "Forget everything Caerdon Wardrobe has saved about %s on this realm?") and
            dialog.button1 == "Forget", Label("forget: the dialog says what it is about to do"))
        dialog.OnAccept({}, world.popups[1].data)
        for _, name in ipairs({ "CaerdonProfessionData", "CaerdonRecipeData", "CaerdonToonData" }) do
            Equal(env[name].Farrealm.Dorn, nil, Label("forget: the answer removes the toon from " .. name))
        end
        Equal(table.concat(world.refreshes, ","), "toons", Label("forget: with one refresh"))
        Equal(world.details[1], "Dorn forgotten (3 records)", Label("forget: that says how much was removed"))
        Equal(#Blocks(), 4, Label("forget: its block is gone from the page"))
        Equal(Block("Dorn"), nil, Label("forget: by its name"))
        Equal(Blocks()[2].title:GetText(), "Mira", Label("forget: and the next toon has its place"))
        Equal(Switches(Blocks()[2]), "Tailoring on", Label("forget: with its own switches and no more"))
        Check(list:GetHeight() < heightBefore, Label("forget: the list is shorter"))
        -- A toon known to the ledger and the learners alone. What it said it can learn was
        -- read this session, and is not kept past the toon.
        local answers = env.CaerdonLearners:GetSavedAnswers(BOOK)
        Check(answers ~= nil and #answers == 1 and answers[1].toon == "Olaf" and env.CaerdonLearners:IsListed(BOOK),
            Label("forget: before, a toon's answer for a book is known"))
        olaf = Block("Olaf")
        olaf.button:GetScript("OnClick")(olaf.button)
        dialog.OnAccept({}, world.popups[2].data)
        Check(env.CaerdonLedgerData.Farrealm.Olaf == nil and env.CaerdonLearnerData.Farrealm.Olaf == nil,
            Label("forget: a toon with no profession is removed from the tables that had it"))
        Equal(#Blocks(), 3, Label("forget: and from the page"))
        Equal(env.CaerdonLearners:GetSavedAnswers(BOOK), nil, Label("forget: what it said it can learn is no longer read"))
        Equal(env.CaerdonLearners:IsListed(BOOK), false, Label("forget: and the book is on nobody's list"))
        Equal(toons:Forget("Zzyxa"), 0, Label("forget: the played toon is never removed"))
        Check(env.CaerdonProfessionData.Farrealm.Zzyxa ~= nil, Label("forget: and its ranks stay"))

        Equal(#world.client.errors, 0, Label("end: no error reached the error handler"))
        for _, message in ipairs(world.client.errors) do
            Check(false, Label("end: " .. tostring(message)))
        end
    end
end
