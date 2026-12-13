-- The player's toons on the realm (CaerdonToons.lua) and their settings page (config/Toons.lua).
--
-- Which recipes of a toon's profession count is the player's choice, and a toon is kept until
-- the player has it forgotten. Both are said on the Toons page, of any toon, from any toon,
-- and saved for the account by realm and toon (CaerdonToonData). Here:
--   1. The list: every toon some saved table has a record of, the played one first, each with
--      the professions its saved ranks name. One it dropped is not listed, one of several
--      skill lines has no rank of its own, and a toon with a recording and no saved rank has
--      the rank of its recording.
--   2. The page has a block per toon: its name, a row per profession with a dropdown and
--      the profession's favorites under it, and a button to forget it. The played toon has
--      no button.
--   3. A choice in a dropdown is written for that toon and refreshes the icons once. It does
--      not touch the player's settings or the played toon's own. What was saved before there
--      were choices (a profession set aside) reads as "Nothing".
--   4. The button asks first. Only the answer removes the toon, from every table and from
--      the page, which is then as much shorter.
--
-- What the choice does to an ingredient and to a recipe is scenarios/ingredients.lua.
--
-- The frames are the harness's, with a dropdown's text added and its menu kept as in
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

    -- version: 2 for a recording that says which recipes are favorites.
    local function Recording(rank, version, recipes)
        return { skillLine = COOKING, rank = rank, maxRank = 225, line = "Cooking", complete = true, build = "70938",
            version = version, recipes = recipes or {} }
    end
    local function Recipes(recipes)
        return { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = recipes or {} }
    end

    local function Start(flavor)
        local game = H.StockGame(TOON, {})
        local world = { game = game, refreshes = {}, details = {}, registrants = {}, popups = {}, menu = {} }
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
        -- The client's name and icon for a profession by its skill line, the toon's or not.
        local LINE_NAMES = { [185] = "Cooking", [129] = "First Aid", [197] = "Tailoring", [182] = "Herbalism" }
        game:Set("C_TradeSkillUI.GetTradeSkillDisplayName", function(skillLine) return LINE_NAMES[skillLine] or "" end)
        game:Set("C_TradeSkillUI.GetTradeSkillTexture", function(skillLine) return LINE_NAMES[skillLine] and 136000 + skillLine or nil end)
        game:Set("UIDropDownMenu_SetWidth", function() end)
        game:Set("UIDropDownMenu_CreateInfo", function() return {} end)
        game:Set("UIDropDownMenu_AddButton", function(info) world.menu[#world.menu + 1] = info end)
        world.tooltip = { lines = {} }
        game:Set("GameTooltip", {
            SetOwner = function(_, owner) world.tooltip.owner, world.tooltip.lines = owner, {} end,
            GetOwner = function() return world.tooltip.owner end,
            SetText = function(_, text) world.tooltip.title = text end,
            SetHyperlink = function(_, link) world.tooltip.link = link end,
            AddLine = function(_, text) table.insert(world.tooltip.lines, text) end,
            Show = function() end,
            Hide = function() world.tooltip.owner = nil end,
        })
        -- The client's answer to a click on a link, as far as being handed one.
        world.clicks = {}
        game:Set("SetItemRef", function(link, text, button)
            world.clicks[#world.clicks + 1] = { link = link, text = text, button = button }
        end)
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
        -- The order the page's named widgets were made in: it is laid out from the top.
        world.made, world.madeCount = {}, 0
        rawset(env, "CreateFrame", function(frameType, name, parent, template)
            local frame = newFrame(frameType, name, parent, template)
            if name then
                world.madeCount = world.madeCount + 1
                world.made[name] = world.madeCount
            end
            if template == "UIDropDownMenuTemplate" or template == "InterfaceOptionsCheckButtonTemplate" then
                rawset(frame, "Text", newFrame("FontString", nil, frame))
            end
            -- A picture that is kept, with its cut.
            local newTexture = frame.CreateTexture
            rawset(frame, "CreateTexture", function(self, ...)
                local texture = newTexture(self, ...)
                local file, cut
                rawset(texture, "SetTexture", function(_, value) file = value end)
                rawset(texture, "GetTexture", function() return file end)
                rawset(texture, "SetTexCoord", function(_, ...) cut = table.concat({ ... }, " ") end)
                rawset(texture, "GetCut", function() return cut end)
                return texture
            end)
            if frameType == "CheckButton" then
                -- A tick that is kept, as the page sets and reads it.
                local checked = false
                rawset(frame, "SetChecked", function(_, value) checked = value and true or false end)
                rawset(frame, "GetChecked", function() return checked end)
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
            Dorn = Recipes({ Cooking = Recording(90, 2, {
                [9001] = { name = "Wolf Steak", learned = true, favorite = true, reagents = {} },
                [9002] = { name = "Boar Ribs", learned = true, reagents = {} },
                [9003] = { name = "Clam Bake", learned = false, favorite = true, reagents = {} },
            }) }),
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
                        (profession.mode ~= "auto" and (" " .. profession.mode) or "") .. (profession.counts and "" or " aside")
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
        local function Rows(block)
            local parts = {}
            for _, row in ipairs(block.rows) do
                if row:IsShown() then
                    parts[#parts + 1] = tostring(row.name:GetText()) .. ": " .. tostring(row.text:GetText())
                end
            end
            return table.concat(parts, ", ")
        end
        local function Row(block, text)
            for _, row in ipairs(block.rows) do
                if row:IsShown() and row.name:GetText() == text then
                    return row
                end
            end
            return nil
        end
        local function Note(row)
            return row.note:IsShown() and row.note:GetText() or nil
        end
        -- The dropdown's menu as it opens, and a click on one of its entries.
        local function Menu(row)
            world.menu = {}
            row.dropdown.initialize()
            return world.menu
        end
        local function Titles(menu)
            local parts = {}
            for _, entry in ipairs(menu) do
                parts[#parts + 1] = entry.text .. (entry.checked and "*" or "")
            end
            return table.concat(parts, " | ")
        end
        local function Choose(row, title)
            world.refreshes, world.details = {}, {}
            for _, entry in ipairs(Menu(row)) do
                if entry.text == title then
                    entry.func()
                    return true
                end
            end
            return false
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
        Equal(Rows(own), "Cooking (150): Default: Leveling, then its best, First Aid (225): Default: Leveling, then its best",
            Label("page: a row per profession with its rank, and nothing chosen"))
        Equal(Rows(dorn), "Cooking (100): Default: Leveling, then its best, Tailoring (80): Default: Leveling, then its best",
            Label("page: another toon's, without the one it dropped"))
        Equal(Rows(mira), "Tailoring: Default: Leveling, then its best", Label("page: no rank where the profession has none of its own"))
        Equal(Rows(vex), "Cooking (40): Default: Leveling, then its best", Label("page: the rank of its recording where no rank is saved"))
        Equal(Rows(olaf), "", Label("page: no row for a toon without a profession"))

        -- A profession's picture before its name: which profession a saved name is, by the
        -- recording's skill line or by the name the client has for each profession.
        local function Lines()
            local parts = {}
            for _, toon in ipairs(toons:GetToons()) do
                for _, profession in ipairs(toon.professions) do
                    parts[#parts + 1] = toon.name .. " " .. profession.name .. "=" .. tostring(profession.skillLine) .. "/" ..
                        tostring(profession.icon)
                end
            end
            return table.concat(parts, ", ")
        end
        Equal(Lines(), "Zzyxa Cooking=185/136185, Zzyxa First Aid=129/136129, Dorn Cooking=185/136185, Dorn Tailoring=197/136197, " ..
            "Mira Tailoring=197/136197, Vex Cooking=185/136185", Label("icons: each profession's skill line and the game's icon of it"))
        -- What was saved with the toon's records says it before the name does: a name is in
        -- the language the toon was last played in.
        local vexCooking = env.CaerdonRecipeData.Farrealm.Vex.recipes.Cooking
        local dornTailoring = env.CaerdonProfessionData.Farrealm.Dorn.Tailoring
        vexCooking.skillLine, dornTailoring.skillLineID = 129, 182
        Check(Lines():find("Vex Cooking=129/136129", 1, true) ~= nil, Label("icons: the recording's skill line comes before the name"))
        Check(Lines():find("Dorn Tailoring=182/136182", 1, true) ~= nil, Label("icons: and so does the saved rank's"))
        vexCooking.skillLine, dornTailoring.skillLineID = COOKING, nil
        local function Icon(block, text)
            local row = Row(block, text)
            return row and row.icon:IsShown() and (tostring(row.icon:GetTexture()) .. " " .. tostring(row.icon:GetCut())) or nil
        end
        local TRIMMED = table.concat({ 4 / 64, 60 / 64, 4 / 64, 60 / 64 }, " ")
        Equal(Icon(own, "Cooking (150)"), "136185 " .. TRIMMED, Label("icons: Classic: the game's icon before the name, without its border"))
        Equal(Icon(dorn, "Tailoring (80)"), "136197 " .. TRIMMED, Label("icons: another toon's profession, which this toon has not"))
        Equal(Icon(mira, "Tailoring"), "136197 " .. TRIMMED, Label("icons: one with no rank of its own"))
        env.CaerdonWardrobeConfig.Icon.Theme = "emblem"
        list.caerdonRefresh()
        Equal(Icon(own, "Cooking (150)"), "Interface\\AddOns\\CaerdonWardrobe\\art\\emblem\\profCooking-s.tga 0 1 0 1",
            Label("icons: an icon theme: its small picture of the profession, whole"))
        Equal(Icon(dorn, "Tailoring (80)"), "Interface\\AddOns\\CaerdonWardrobe\\art\\emblem\\profTailoring-s.tga 0 1 0 1",
            Label("icons: another toon's too"))
        env.CaerdonWardrobeConfig.Icon.Theme = "classic"
        list.caerdonRefresh()
        Equal(Icon(own, "Cooking (150)"), "136185 " .. TRIMMED, Label("icons: Classic again: the game's again"))
        Check(olaf.note:IsShown() and olaf.note:GetText() == "No professions recorded.", Label("page: which the block says"))
        Check(not dorn.note:IsShown(), Label("page: and no such line where there are some"))
        Check(not own.button:IsShown(), Label("page: the played toon cannot be forgotten"))
        Check(dorn.button:IsShown() and olaf.button:IsShown() and dorn.button:GetText() == "Forget",
            Label("page: every other toon has the button"))
        Check(not Blocks()[1].line:IsShown() and Blocks()[2].line:IsShown(), Label("page: a line between the blocks"))
        -- A profession's favorites, as its recording has them.
        local cooking = Row(dorn, "Cooking (100)")
        Equal(Note(cooking), "Favorites: |cffffd000|Henchant:9003|h[Clam Bake]|h|r, |cffffd000|Henchant:9001|h[Wolf Steak]|h|r",
            Label("page: a profession's favorites are named under it, learned or not, each a link to its recipe"))
        Equal(Same(toons:GetToons()[2].professions[1].favorites,
            { { name = "Clam Bake", recipeID = 9003 }, { name = "Wolf Steak", recipeID = 9001 } }), true,
            Label("page: from the names and recipe IDs of the recording, by name"))
        -- A link is the game's: its tooltip while the pointer is on it, a click the client's.
        cooking:GetScript("OnHyperlinkEnter")(cooking, "enchant:9003", "|Henchant:9003|h[Clam Bake]|h")
        Check(world.tooltip.owner == cooking and world.tooltip.link == "enchant:9003",
            Label("page: the pointer on a favorite shows that recipe's tooltip"))
        cooking:GetScript("OnHyperlinkLeave")(cooking)
        Equal(world.tooltip.owner, nil, Label("page: which goes when the pointer leaves it"))
        cooking:GetScript("OnHyperlinkClick")(cooking, "enchant:9003", "|Henchant:9003|h[Clam Bake]|h", "LeftButton")
        Equal(#world.clicks, 1, Label("page: a click on a favorite is handed to the client once"))
        Check(Same(world.clicks[1], { link = "enchant:9003", text = "|Henchant:9003|h[Clam Bake]|h", button = "LeftButton" }),
            Label("page: as the link, its text and the button"))
        Equal(Note(Row(dorn, "Tailoring (80)")), "Open its Tailoring window once on Dorn to read its recipes and favorites.",
            Label("page: a profession never recorded says how its recipes get read"))
        Equal(Note(Row(vex, "Cooking (40)")), "Open its Cooking window once on Vex to read its recipes and favorites.",
            Label("page: and so does one recorded before favorites were"))
        Equal(Note(Row(own, "Cooking (150)")), "Open the Cooking window once to read its recipes and favorites.",
            Label("page: the played toon's in its own words"))
        Equal(Titles(Menu(cooking)), "Default: Leveling, then its best* | Leveling, then its best | Leveling, then its favorites | " ..
            "Every recipe it knows | Every recipe, known or not | Only its favorites | Nothing",
            Label("page: the dropdown has the default and every choice, the one in use ticked"))
        Check(Says(world.menu[7].tooltipText, "It counts for nothing"), Label("page: each with what it means"))
        Check(Says(world.menu[2].tooltipText, "counts as still leveling") and Says(world.menu[2].tooltipText, "the bolt keeps the cloth") and
            Says(world.menu[6].tooltipText, "choose Set Favorite"),
            Label("page: in full, since the page says it nowhere else"))
        Check(Says(world.menu[1].tooltipText, "Follows the default above the list"), Label("page: the first being no choice of its own"))
        Check(Says(Hover(dorn.titleHover), "as of its last session") and dorn.titleHover:IsMouseEnabled(),
            Label("page: another toon's heading says how old its record is"))
        Check(not own.titleHover:IsMouseEnabled(), Label("page: the played toon's has nothing to say"))
        Check(Says(Hover(olaf.button), "Removes everything this addon has saved about Olaf"),
            Label("page: and the button's tooltip says what is removed"))

        -- 3. A choice in a dropdown.
        local configBefore = H.DeepCopy(env.CaerdonWardrobeConfig)
        Check(Choose(cooking, "Nothing"), Label("choice: the menu has it"))
        Equal(env.CaerdonToonData.Farrealm.Dorn.keeps.Cooking, "none", Label("choice: it is saved for that toon, by realm"))
        Equal(table.concat(world.refreshes, ","), "toons", Label("choice: with one refresh"))
        Equal(world.details[1], "Dorn's Cooking: none", Label("choice: that names it"))
        Check(Same(configBefore, env.CaerdonWardrobeConfig), Label("choice: the player's settings are as they were"))
        Equal(env.CaerdonWardrobeCharacterConfig, nil, Label("choice: and nothing is written for the played toon alone"))
        Equal(toons:CountsProfession("Dorn", "Cooking"), false, Label("choice: the profession no longer counts"))
        Equal(toons:CountsProfession("Dorn", "Tailoring"), true, Label("choice: its other one does"))
        Equal(toons:CountsProfession("Vex", "Cooking"), true, Label("choice: and so does another toon's of that name"))
        Equal(table.concat(toons:GetToonsSettingAside("Cooking"), ","), "Dorn", Label("choice: the toons it counts for nothing for are named"))
        Equal(table.concat(toons:GetSetAside("Dorn"), ","), "Cooking", Label("choice: and a toon's such professions"))
        -- The page shows it at once, and again each time it is displayed.
        Equal(Rows(Block("Dorn")), "Cooking (100): Nothing, Tailoring (80): Default: Leveling, then its best", Label("choice: the page shows it"))
        Equal(Note(Row(Block("Dorn"), "Cooking (100)")), nil, Label("choice: no favorites are named for a profession that counts for nothing"))
        world.page.OnRefresh()
        Equal(Rows(Block("Dorn")), "Cooking (100): Nothing, Tailoring (80): Default: Leveling, then its best",
            Label("choice: and when it is next displayed"))
        Equal(Titles(Menu(Row(Block("Dorn"), "Cooking (100)"))):find("Nothing*", 1, true) ~= nil, true, Label("choice: ticked in the menu"))
        Check(Choose(Row(Block("Dorn"), "Cooking (100)"), "Only its favorites"), Label("choice: another one"))
        Equal(env.CaerdonToonData.Farrealm.Dorn.keeps.Cooking, "favorites", Label("choice: replaces the one before"))
        Equal(toons:GetProfessionMode("Dorn", "Cooking"), "favorites", Label("choice: and is read as that"))
        Equal(toons:CountsProfession("Dorn", "Cooking"), true, Label("choice: a profession with any other choice counts"))
        Equal(world.details[1], "Dorn's Cooking: favorites", Label("choice: the refresh names it"))
        Check(Choose(Row(Block("Vex"), "Cooking (40)"), "Only its favorites"), Label("choice: for a toon whose favorites are not read"))
        Equal(Note(Row(Block("Vex"), "Cooking (40)")), "Open its Cooking window once on Vex to read its recipes and favorites.",
            Label("choice: the page still says how they get read"))
        Check(Choose(Row(Block("Vex"), "Cooking (40)"), "Default: Leveling, then its best"), Label("choice: back to the first"))
        Equal(env.CaerdonToonData.Farrealm.Vex, nil, Label("choice: the first choice leaves nothing saved"))
        -- The played toon's own profession, from its own block.
        Check(Choose(Row(own, "First Aid (225)"), "Nothing"), Label("choice: the played toon's"))
        Equal(env.CaerdonToonData.Farrealm.Zzyxa.keeps["First Aid"], "none", Label("choice: is saved the same way"))
        Equal(toons:CountsOwnProfession("First Aid"), false, Label("choice: and read as its own"))
        Equal(toons:GetOwnProfessionMode("First Aid"), "none", Label("choice: by its mode too"))
        Equal(table.concat(toons:GetToonsSettingAside("First Aid"), ","), "", Label("choice: it is not one of the other toons"))
        Check(Choose(Row(own, "First Aid (225)"), "Default: Leveling, then its best"), Label("choice: taken back"))
        Equal(env.CaerdonToonData.Farrealm.Zzyxa, nil, Label("choice: nothing is left of it"))
        Check(Choose(Row(Block("Dorn"), "Cooking (100)"), "Default: Leveling, then its best"), Label("choice: the other toon's taken back"))
        Equal(next(env.CaerdonToonData.Farrealm), nil, Label("choice: for either toon"))
        Equal(table.concat(world.refreshes, ","), "toons", Label("choice: each with its one refresh"))
        Equal(toons:SetProfessionMode("Dorn", "Cooking", "everything"), false, Label("choice: a mode that is none is not taken"))
        -- What was saved before there were choices: a profession set aside is "Nothing", and
        -- the first choice after takes its place.
        rawset(env, "CaerdonToonData", { Farrealm = { Dorn = { setAside = { Cooking = true } } } })
        Equal(toons:GetProfessionMode("Dorn", "Cooking"), "none", Label("saved before: a profession set aside reads as nothing"))
        Equal(toons:CountsProfession("Dorn", "Cooking"), false, Label("saved before: and does not count"))
        world.page.OnRefresh()
        Equal(Rows(Block("Dorn")), "Cooking (100): Nothing, Tailoring (80): Default: Leveling, then its best", Label("saved before: the page shows it"))
        Check(Choose(Row(Block("Dorn"), "Cooking (100)"), "Every recipe it knows"), Label("saved before: a choice after"))
        Check(env.CaerdonToonData.Farrealm.Dorn.setAside == nil and env.CaerdonToonData.Farrealm.Dorn.keeps.Cooking == "known",
            Label("saved before: takes its place"))
        -- Saved data that is no table reads as nothing chosen and is replaced by the first choice.
        rawset(env, "CaerdonToonData", 7)
        Equal(toons:CountsProfession("Dorn", "Cooking"), true, Label("saved: data that is no table reads as nothing chosen"))
        Check(Choose(Row(Block("Dorn"), "Cooking (100)"), "Nothing"), Label("saved: the first choice"))
        Equal(env.CaerdonToonData.Farrealm.Dorn.keeps.Cooking, "none", Label("saved: replaces it"))

        -- A choice that is the default's own mode is still a choice, and is saved as one.
        rawset(env, "CaerdonToonData", nil)
        world.page.OnRefresh()
        Check(Choose(Row(Block("Dorn"), "Cooking (100)"), "Leveling, then its best"), Label("default: the default's own mode can be chosen"))
        Equal(env.CaerdonToonData.Farrealm.Dorn.keeps.Cooking, "auto", Label("default: and is saved as a choice"))
        Equal(toons:GetProfessionChoice("Dorn", "Cooking"), "auto", Label("default: which the toon's profession has"))
        Equal(toons:GetProfessionChoice("Dorn", "Tailoring"), nil, Label("default: where its other one has none"))
        Equal(Rows(Block("Dorn")), "Cooking (100): Leveling, then its best, Tailoring (80): Default: Leveling, then its best",
            Label("default: the page tells the two apart"))
        -- A mode there was once: saved, it is the one it was at the cap.
        env.CaerdonToonData.Farrealm.Dorn.keeps.Tailoring = "best"
        Equal(toons:GetProfessionMode("Dorn", "Tailoring"), "auto", Label("default: a saved choice of the best recipes reads as leveling, then its best"))
        Equal(toons:GetProfessionChoice("Dorn", "Tailoring"), "auto", Label("default: as a choice"))
        env.CaerdonToonData.Farrealm.Dorn.keeps.Tailoring = nil

        -- The default: a setting of the player's, at the top of the page.
        local defaultDropdown = env.CaerdonWardrobetoonsDefaultMode
        Check(defaultDropdown ~= nil, Label("default: the page has its dropdown"))
        world.menu = {}
        defaultDropdown.initialize()
        Equal(Titles(world.menu), "Leveling, then its best* | Leveling, then its favorites | Every recipe it knows | " ..
            "Every recipe, known or not | Only its favorites", Label("default: every mode but nothing, the one in use ticked"))
        Equal(toons:GetDefaultMode(), "auto", Label("default: the first mode until the player says otherwise"))
        world.refreshes, world.details = {}, {}
        world.menu[2].func()
        Equal(env.CaerdonWardrobeConfig.Toons.DefaultMode, "autoFavorites", Label("default: a choice is saved with the settings"))
        Equal(toons:GetDefaultMode(), "autoFavorites", Label("default: and read"))
        Equal(table.concat(world.refreshes, ","), "toons", Label("default: with one refresh"))
        Equal(world.details[1], "default: autoFavorites", Label("default: that names it"))
        Equal(toons:GetProfessionMode("Dorn", "Tailoring"), "autoFavorites", Label("default: a profession nothing was chosen for goes by it"))
        Equal(toons:GetProfessionMode("Vex", "Cooking"), "autoFavorites", Label("default: on every toon"))
        Equal(toons:GetOwnProfessionMode("Cooking"), "autoFavorites", Label("default: the played one too"))
        Equal(toons:GetProfessionMode("Dorn", "Cooking"), "auto", Label("default: one with a choice keeps it"))
        Equal(Rows(Block("Dorn")), "Cooking (100): Leveling, then its best, Tailoring (80): Default: Leveling, then its favorites",
            Label("default: the rows that follow it name it at once"))
        Equal(Titles(Menu(Row(Block("Dorn"), "Tailoring (80)"))):find("Default: Leveling, then its favorites*", 1, true), 1,
            Label("default: and so does their menu"))
        Equal(env.CaerdonToonData.Farrealm.Dorn.keeps.Tailoring, nil, Label("default: nothing is written for a toon by it"))
        -- A setting that is no mode, or the one a profession alone can have, reads as the first.
        env.CaerdonWardrobeConfig.Toons.DefaultMode = "none"
        Equal(toons:GetDefaultMode(), "auto", Label("default: nothing is no default"))
        env.CaerdonWardrobeConfig.Toons.DefaultMode = "best"
        Equal(toons:GetDefaultMode(), "auto", Label("default: a mode there was once reads as the one it was at the cap"))
        env.CaerdonWardrobeConfig.Toons = nil
        Equal(toons:GetDefaultMode(), "auto", Label("default: and so do settings without it"))
        env.CaerdonWardrobeConfig.Toons = { DefaultMode = "auto" }
        Check(Choose(Row(Block("Dorn"), "Cooking (100)"), "Nothing"), Label("default: Dorn's Cooking as it was"))
        world.page.OnRefresh()

        -- What a kept ingredient shows: two switches above everything else on the page, one
        -- question each for every toon and profession. The mark on the item is off as the
        -- addon comes, the tooltip's rows are on.
        local markBox, rowsBox = env.CaerdonWardrobeshowKeptIngredients, env.CaerdonWardrobeshowIngredientKeptFor
        Check(markBox ~= nil and rowsBox ~= nil, Label("kept: the page has a switch for the mark and one for the tooltip"))
        local made = world.made
        Check(made.CaerdonWardrobeshowKeptIngredients < made.CaerdonWardrobeshowIngredientKeptFor and
            made.CaerdonWardrobeshowIngredientKeptFor < made.CaerdonWardrobetoonsDefaultMode,
            Label("kept: both above the default and the list of toons"))
        -- The default's name says what it is while the pointer is on it.
        local defaultHover = defaultDropdown.caerdonLabel and defaultDropdown.caerdonLabel.caerdonHover
        Check(defaultHover ~= nil and Says(Hover(defaultHover), "Every profession follows this until you choose something for it"),
            Label("default: its name's hover text says what it does"))
        Check(Says(Hover(markBox), "the icon of the profession it is kept for") and Says(Hover(rowsBox), "A row in the ingredient's tooltip"),
            Label("kept: each switch says what it shows while the pointer is on it"))
        Equal(markBox:GetChecked() and true or false, false, Label("kept: the mark is off as the addon comes"))
        Equal(rowsBox:GetChecked() and true or false, true, Label("kept: the tooltip's rows are on"))
        world.refreshes, world.details = {}, {}
        markBox:SetChecked(true)
        markBox:GetScript("OnClick")(markBox)
        Equal(env.CaerdonWardrobeConfig.Icon.ShowKeptIngredients, true, Label("kept: the mark's switch writes its setting"))
        Equal(table.concat(world.refreshes, ","), "settings", Label("kept: with one refresh, so the icons follow at once"))
        world.refreshes, world.details = {}, {}
        rowsBox:SetChecked(false)
        rowsBox:GetScript("OnClick")(rowsBox)
        Equal(env.CaerdonWardrobeConfig.Tooltip.ShowIngredientKeptFor, false, Label("kept: the tooltip's switch writes its setting"))
        env.CaerdonWardrobeConfig.Icon.ShowKeptIngredients = false
        env.CaerdonWardrobeConfig.Tooltip.ShowIngredientKeptFor = true
        world.page.OnRefresh()
        Equal(markBox:GetChecked() and true or false, false, Label("kept: the page shows the settings as they are when it opens"))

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
        Equal(Rows(Blocks()[2]), "Tailoring: Default: Leveling, then its best", Label("forget: with its own rows and no more"))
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
