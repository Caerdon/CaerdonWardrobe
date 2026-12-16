-- The icon themes (CaerdonIconThemes.lua, NS.IconThemes): which pictures the addon's icons are.
--
-- "Classic" is the game's own art and the default. Any other theme is a folder of pictures of
-- the addon's own, made by tools/icons/make.lua: each picture large and small, a ring and a
-- disc. What a button is drawn with in a theme is in scenarios/draw-path.lua, with the proof
-- that Classic draws as before; here is what is around it.
--
--   1. The files: every picture a theme names is in the addon's folder, large (64 px) and
--      small (32 px), as an uncompressed 32 bit TGA, which is what the client loads; and the
--      folder holds nothing the addon does not name. A profession's picture is found by its
--      skill line.
--   2. The setting: Classic out of the box and for saved settings from before it; a value that
--      names no theme is Classic; a theme is the one chosen.
--   3. A row's icon in a tooltip is the theme's small picture, and the game's with Classic;
--      a kind of row the themes have no picture for keeps the game's.
--   4. The settings: the Display page offers every theme, and a choice tells who listens,
--      refreshes the buttons and draws the page's example slots again; the Icons page's
--      headings are the theme's pictures, and the game's again with Classic.
--
-- Logic only: that the client draws these files, and what they look like on a slot, is for a
-- client to show.
--
-- Real code: the whole addon's item side, CaerdonIconThemes.lua, config/Config.lua,
-- ConfigPanel.lua, LayoutEditor.lua, Display.lua and Icons.lua, features/Tooltip.lua.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 30 }
    local THEMES = { "emblem", "sticker", "rune", "neon", "ink", "minted", "jelly", "contrast" }

    -- saved(config): what was saved before; setup(game): what this client has.
    local function Start(saved, setup)
        local game = H.StockGame(TOON, {})
        local world = { game = game, refreshes = {}, registrants = {}, menu = {} }
        game:Set("UIDropDownMenu_CreateInfo", function() return {} end)
        game:Set("UIDropDownMenu_AddButton", function(info) world.menu[#world.menu + 1] = info end)
        game:Set("Settings.RegisterCanvasLayoutSubcategory", function() return {}, {} end)
        game:Set("SettingsRegistrar.AddRegistrant", function(_, registrant)
            world.registrants[#world.registrants + 1] = registrant
        end)
        game:Set("PlaySound", function() end)
        game:Set("SOUNDKIT", { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 })
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        if setup then
            setup(game)
        end

        local client = H.Client.New({ flavor = "forever", provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)

        -- A texture knows its picture and whether it is shown, a checkbox whether it is
        -- checked, and both templates bring a text.
        local newFrame = client.env.CreateFrame
        rawset(client.env, "CreateFrame", function(frameType, name, parent, template)
            local frame = newFrame(frameType, name, parent, template)
            if frameType == "CheckButton" then
                local checked = false
                rawset(frame, "SetChecked", function(_, value) checked = value and true or false end)
                rawset(frame, "GetChecked", function() return checked end)
            end
            if frameType == "CheckButton" or template == "UIDropDownMenuTemplate" then
                rawset(frame, "Text", newFrame("FontString", nil, frame))
            end
            return frame
        end)

        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/ConfigPanel.lua", namespace)
        -- What the pages hand to a legend and what each hover text is, kept to be read (a
        -- page takes the panel's functions as it is loaded, so before the pages are).
        world.legend, world.hovers = {}, {}
        local panel = client.env.CaerdonWardrobeConfigPanelMixin
        local addLegend, addHover = panel.AddLegend, panel.AddHover
        function panel:AddLegend(entries, ...)
            for _, entry in ipairs(entries) do
                world.legend[#world.legend + 1] = entry
            end
            return addLegend(self, entries, ...)
        end
        function panel:AddHover(x, y, width, height, title, text)
            world.hovers[title] = text
            return addHover(self, x, y, width, height, title, text)
        end
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/LayoutEditor.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Display.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Icons.lua", namespace)
        local config = H.DeepCopy(namespace:GetDefaultConfig())
        rawset(client.env, "CaerdonWardrobeConfig", saved and saved(config) or config)
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        world.client, world.env, world.namespace = client, client.env, namespace
        world.themes = namespace.IconThemes
        world.config = client.env.CaerdonWardrobeConfig
        local core = client.env.CaerdonWardrobe
        world.core = core
        local refreshItems = core.RefreshItems
        function core:RefreshItems(reason, detail, changed)
            world.refreshes[#world.refreshes + 1] = tostring(reason) .. ": " .. tostring(detail)
            return refreshItems(self, reason, detail, changed)
        end
        return world
    end

    local world = Start()
    local themes = world.themes
    Check(themes ~= nil, "the theme module is loaded with the addon")
    Equal(#world.client.errors, 0, "start: no error reached the error handler (" .. tostring(world.client.errors[1]) .. ")")

    -- 1. The files.
    do
        local names = themes:GetArtNames()
        Check(#names >= 30, "files: the themes have their pictures (" .. #names .. ")")
        local prefix = "Interface\\AddOns\\CaerdonWardrobe\\"
        local function Header(file)
            local path = H.addonDir .. "/" .. file:sub(#prefix + 1):gsub("\\", "/")
            -- As bytes: read as text, a file ends at the first byte that says so.
            local handle = io.open(path, "rb")
            if not handle then
                return nil
            end
            local data = handle:read("*a")
            handle:close()
            local b = { data:byte(1, 18) }
            return { size = #data, idLength = b[1], colorMap = b[2], kind = b[3], width = b[13] + b[14] * 256,
                height = b[15] + b[16] * 256, bits = b[17], descriptor = b[18] }
        end
        for _, key in ipairs(THEMES) do
            local theme = themes:Get(key)
            Check(theme ~= nil, "files: the theme " .. key .. " is there")
            local wrong, count = {}, 0
            local function File(file, side)
                count = count + 1
                Check(file:sub(1, #prefix) == prefix, "files: " .. key .. ": a picture is in the addon's folder (" .. file .. ")")
                local header = Header(file)
                if not header then
                    wrong[#wrong + 1] = file .. " is not there"
                elseif header.kind ~= 2 or header.bits ~= 32 or header.descriptor ~= 8 or header.idLength ~= 0 or
                    header.colorMap ~= 0 then
                    wrong[#wrong + 1] = file .. " is not an uncompressed 32 bit TGA"
                elseif header.width ~= side or header.height ~= side or header.size ~= 18 + side * side * 4 then
                    wrong[#wrong + 1] = ("%s is %d by %d"):format(file, header.width, header.height)
                end
            end
            for _, name in ipairs(names) do
                File(theme.big[name], 64)
                File(theme.small[name], 32)
            end
            -- The pairs: an icon and its mark as one picture, large only.
            local pairsSeen = 0
            for main, marks in pairs(themes:GetPairs()) do
                Check(theme.big[main] ~= nil, "files: " .. key .. ": a pair's icon is a picture of the themes (" .. main .. ")")
                for _, mark in ipairs(marks) do
                    Check(theme.small[mark] ~= nil, "files: " .. key .. ": a pair's mark is a picture of the themes (" .. mark .. ")")
                    File(theme.pair[main][mark], 64)
                    pairsSeen = pairsSeen + 1
                end
            end
            Check(pairsSeen >= 30, "files: " .. key .. ": the pairs are there (" .. pairsSeen .. ")")
            File(theme.ring, 64)
            File(theme.disc, 32)
            Equal(#wrong, 0, "files: " .. key .. ": every picture is a file the client loads, large and small ("
                .. table.concat(wrong, "; ", 1, math.min(#wrong, 4)) .. ")")
            local onDisk = H.ListDir(H.addonDir .. "/art/" .. key)
            Equal(#onDisk, count, "files: " .. key .. ": and the folder holds nothing else")
            -- A status that shares a picture.
            Equal(theme.status.auctionGoods, theme.big.auction, "files: " .. key .. ": trade goods to auction have the auction's picture")
            Equal(theme.status.needForProfession, theme.big.own, "files: " .. key .. ": (and the star is shared too)")
            Equal(theme.status.own, theme.big.own, "files: " .. key .. ": a status's picture is the one of its name")
            Equal(theme.status.collected, nil, "files: " .. key .. ": a status with no icon has no picture")
            -- A profession's picture, by its skill line.
            Equal(theme.profession[197], theme.big.profTailoring, "files: " .. key .. ": a profession's picture by its skill line")
            Equal(theme.professionSmall[185], theme.small.profCooking, "files: " .. key .. ": and its small one")
            Equal(theme.profession[99999], nil, "files: " .. key .. ": none for a profession the themes do not know")
        end
        -- Every profession both clients have, and no folder that is no theme.
        local lines = { 171, 164, 333, 202, 182, 773, 755, 165, 186, 393, 197, 185, 356, 129, 794 }
        local seen, count = {}, 0
        for _, line in ipairs(lines) do
            local name = themes:GetProfessionArt(line)
            Check(type(name) == "string" and themes:Get("emblem").big[name] ~= nil, "files: the profession " .. line .. " has a picture")
            if name and not seen[name] then
                seen[name], count = true, count + 1
            end
        end
        Equal(count, #lines, "files: each profession a picture of its own")
        Equal(themes:GetProfessionArt(nil), nil, "files: no profession, no picture")
        local folders = H.ListDir(H.addonDir .. "/art", true)
        table.sort(folders)
        local expected = H.DeepCopy(THEMES)
        table.sort(expected)
        Equal(table.concat(folders, " "), table.concat(expected, " "), "files: the art folder holds the themes and nothing else")
        Equal(themes:Get("classic"), nil, "files: Classic has none: it is the game's art")
    end

    -- 2. The setting.
    do
        Equal(world.config.Icon.Theme, "classic", "setting: Classic out of the box")
        Equal(themes:GetKey(), "classic", "setting: which the module says too")
        Equal(themes:GetActive(), nil, "setting: with Classic no theme is active")
        world.config.Icon.Theme = "sticker"
        Equal(themes:GetKey(), "sticker", "setting: a theme chosen is the one")
        Check(themes:GetActive() == themes:Get("sticker"), "setting: and is active")
        world.config.Icon.Theme = "a theme that is not there"
        Equal(themes:GetKey(), "classic", "setting: a value that names no theme is Classic")
        Equal(themes:GetActive(), nil, "setting: with no theme active")
        world.config.Icon.Theme = "classic"

        local list = themes:GetList()
        Equal(list[1].key, "classic", "setting: Classic is the first in the list")
        Equal(#list, 1 + #THEMES, "setting: with every theme after it")

        -- Settings saved before the themes.
        local old = Start(function(config)
            config.Icon.Theme = nil
            return config
        end)
        Equal(old.themes:GetKey(), "classic", "setting: saved settings from before it read as Classic")
        Equal(old.themes:GetActive(), nil, "setting: with no theme active")
        -- And have the value once the settings' own load has been through them.
        rawset(old.env, "IsLoggedIn", function() return false end)
        local loader = old.env.Mixin({ UnregisterEvent = function() end, RegisterEvent = function() end },
            old.env.CaerdonWardrobeConfigMixin)
        loader:OnEvent("VARIABLES_LOADED")
        Equal(old.env.CaerdonWardrobeConfig.Icon.Theme, "classic", "setting: and are given the value as they are loaded")
        old.env.CaerdonWardrobeConfig.Icon.Theme = "rune"
        loader:OnEvent("VARIABLES_LOADED")
        Equal(old.env.CaerdonWardrobeConfig.Icon.Theme, "rune", "setting: a theme that was chosen stays")
        Equal(#old.client.errors, 0, "setting: no error")
    end

    -- 3. A row's icon in a tooltip.
    do
        local tooltip = world.namespace.Tooltip
        Check(tooltip ~= nil, "rows: the tooltip feature is there")
        local classic = {}
        for _, kind in ipairs({ "train", "send", "auction", "sellable", "later", "has", "unknown", "rule" }) do
            classic[kind] = tooltip:GetRowIcon(kind, 12)
            Check(not classic[kind]:find("AddOns", 1, true), "rows: Classic: " .. kind .. " is the game's picture")
        end
        Equal(themes:GetInline("send", 12), nil, "rows: Classic: the module has no picture to give")
        world.config.Icon.Theme = "rune"
        local folder = "Interface\\AddOns\\CaerdonWardrobe\\art\\rune\\"
        Equal(tooltip:GetRowIcon("send", 12), "|T" .. folder .. "send-s.tga:12:12:0:0:32:32:0:32:0:32|t ", "rows: a theme: the small letter, and the space after it")
        Equal(tooltip:GetRowIcon("later", 14), "|T" .. folder .. "lowSkill-s.tga:14:14:0:0:32:32:0:32:0:32|t ", "rows: a toon not yet of the rank has the mark for not yet")
        Equal(tooltip:GetRowIcon("rule", 12), "|T" .. folder .. "rule-s.tga:12:12:0:0:32:32:0:32:0:32|t ", "rows: the pin of the player's rule")
        for kind in pairs(classic) do
            Check(tooltip:GetRowIcon(kind, 12):find(folder, 1, true) ~= nil, "rows: a theme: " .. kind .. " is the theme's picture")
        end
        Equal(tooltip:GetRuleMark(12), "|T" .. folder .. "rule-s.tga:12:12:0:0:32:32:0:32:0:32|t", "rows: the pin at a row's end has no space after it")
        Equal(tooltip:GetRowIcon(nil, 12), "|TInterface\\Common\\spacer:12:12|t ", "rows: a row with no icon keeps its space")
        Equal(themes:GetInline("no such picture", 12), nil, "rows: a picture the themes do not have is none")
        Equal(themes:GetInline("quest", 0), "|T" .. folder .. "quest-s.tga:0:0:0:0:32:32:0:32:0:32|t", "rows: a picture as tall as its line of text")
        world.config.Icon.Theme = "classic"
        Equal(tooltip:GetRowIcon("send", 12), classic.send, "rows: Classic again: the game's picture again")
    end

    -- 4. The settings pages.
    do
        world.namespace.SettingsCategory = world.namespace.SettingsCategory or {}
        -- A texture made from here on knows its picture and whether it is shown.
        local textures = {}
        local lines = {}
        local function Watch(texture)
            local state = { shown = true }
            textures[#textures + 1] = state
            rawset(texture, "SetTexture", function(_, file) state.file = file end)
            rawset(texture, "GetTexture", function() return state.file end)
            rawset(texture, "SetShown", function(_, shown) state.shown = shown and true or false end)
            rawset(texture, "Show", function() state.shown = true end)
            rawset(texture, "Hide", function() state.shown = false end)
            rawset(texture, "IsShown", function() return state.shown end)
            rawset(texture, "SetAlpha", function(_, alpha) state.alpha = alpha end)
            rawset(texture, "SetDesaturated", function(_, gray) state.gray = gray and true or false end)
            return texture
        end
        local newFrame = world.env.CreateFrame
        rawset(world.env, "CreateFrame", function(...)
            local frame = newFrame(...)
            -- What the drawing code asks a frame for before it lays its overlay on it.
            rawset(frame, "GetFrameLevel", function() return 1 end)
            rawset(frame, "GetFrameStrata", function() return "MEDIUM" end)
            local own = frame.CreateTexture
            rawset(frame, "CreateTexture", function(self, ...)
                local texture = Watch(own(self, ...))
                -- Its level within its layer: what lies on what.
                textures[#textures].level = select(4, ...)
                return texture
            end)
            -- And every line of text a page has is kept, to be read.
            local ownText = frame.CreateFontString
            rawset(frame, "CreateFontString", function(self, ...)
                local line = ownText(self, ...)
                lines[#lines + 1] = line
                return line
            end)
            return frame
        end)

        local redraws = 0
        local editor = world.env.CaerdonWardrobeLayoutEditor
        local redrawSamples = editor.RedrawSamples
        function editor:RedrawSamples(...)
            redraws = redraws + 1
            return redrawSamples(self, ...)
        end

        for _, registrant in ipairs(world.registrants) do
            registrant()
        end
        Equal(#world.client.errors, 0, "pages: the pages are built without an error (" .. tostring(world.client.errors[1]) .. ")")

        -- The Display page's choice.
        local dropdown = world.env.CaerdonWardrobeiconTheme
        Check(dropdown ~= nil, "pages: the Display page has the theme's dropdown")
        world.menu = {}
        dropdown.initialize()
        local titles = {}
        for _, entry in ipairs(world.menu) do
            titles[#titles + 1] = entry.text .. (entry.checked and "*" or "")
            Check(type(entry.tooltipText) == "string" and #entry.tooltipText > 10, "pages: " .. entry.text .. " says what it is on hover")
        end
        Equal(table.concat(titles, " "), "Classic* Emblem Sticker Rune Neon Ink Minted Jelly High Contrast",
            "pages: it offers every theme, the chosen one checked")

        local heard = 0
        themes:OnChange(function() heard = heard + 1 end)
        themes:OnChange(function() error("a listener broke") end)
        local refreshesBefore, redrawsBefore = #world.refreshes, redraws
        world.menu[2].func()
        Equal(world.config.Icon.Theme, "emblem", "pages: a choice is saved")
        Equal(heard, 1, "pages: who listens is told")
        Equal(#world.client.errors, 1, "pages: a listener's error goes to the error handler")
        Equal(#world.refreshes, refreshesBefore + 1, "pages: the buttons are refreshed, once")
        Equal(world.refreshes[#world.refreshes], "settings: Icon.Theme = emblem", "pages: with the reason")
        Equal(redraws, redrawsBefore + 1, "pages: and the page's example slots are drawn again")

        -- The Icons page's headings.
        local folder = "Interface\\AddOns\\CaerdonWardrobe\\art\\emblem\\"
        local function Shown(file)
            local shown, hidden = 0, 0
            for _, texture in ipairs(textures) do
                if texture.file == file then
                    shown, hidden = shown + (texture.shown and 1 or 0), hidden + (texture.shown and 0 or 1)
                end
            end
            return shown, hidden
        end
        local STAR = "Interface\\Store\\category-icon-featured"
        -- The star is on the page's example slots too, which are drawn by the core.
        Check(Shown(folder .. "own.tga") >= 1, "headings: the star's block has the theme's star")
        Equal(Shown(STAR), 0, "headings: and the game's is shown nowhere")
        -- These have a block and no example slot: the heading alone.
        for _, name in ipairs({ "transformCatalyst", "oldexpansion" }) do
            Equal(Shown(folder .. name .. ".tga"), 1, "headings: the theme's picture: " .. name)
        end
        for _, name in ipairs({ "lowSkill", "other", "send", "upgrade", "quest", "auction", "sellable" }) do
            Check(Shown(folder .. name .. ".tga") >= 1, "headings: the theme's picture: " .. name)
        end
        -- These have no block: the row of example slots under the choice alone, drawn again.
        for _, name in ipairs({ "ownPlus", "openable", "profTailoring" }) do
            Equal(Shown(folder .. name .. ".tga"), 1, "examples: a slot under the choice shows the theme's " .. name)
        end
        Equal(Shown("Interface\\Icons\\Trade_Tailoring"), 0, "examples: the ingredient's slot has no picture of the game's")

        -- The forms an icon has, and the icons with no block, are pictures with a few words
        -- (a legend): the theme's small ones, and none of the game's beside them.
        for _, name in ipairs({ "ownPlus", "transformCatalyst", "transformUpgrade", "otherPlus", "otherNoLoot", "otherPlusNoLoot",
            "otherSpecPlus", "upgradePawn",
            "otherSpec", "upgradeOtherSpec", "equal", "locked", "readable", "refundable", "canCombine", "readyToCombine", "gearSet",
            "waiting" }) do
            Check(Shown(folder .. name .. "-s.tga") >= 1, "legends: the theme's small picture: " .. name)
        end
        for _, file in ipairs({ "Interface\\Store\\category-icon-key", "Interface\\COMMON\\mini-hourglass",
            "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Interface\\Common\\StreamCircle" }) do
            Equal(Shown(file), 0, "legends: the game's is shown nowhere: " .. file)
        end
        -- No line of a page draws one of the game's pictures within its text, and none says
        -- what an icon looks like: both are true of Classic alone.
        local read = 0
        for _, line in ipairs(lines) do
            local words = line.GetText and line:GetText()
            if type(words) == "string" then
                read = read + 1
                for _, wrong in ipairs({ "CreationCatalyst", "Crosshair_Reforge", "category-icon", "Green:", "Yellow:", "Red:",
                    "green star", "grey gear", "in red", "in green" }) do
                    Check(words:find(wrong, 1, true) == nil, "texts: no line has \"" .. wrong .. "\": " .. words:sub(1, 60))
                end
            end
        end
        Check(read > 100, "texts: the pages' lines were read (" .. read .. ")")

        -- Every entry of a legend says on hover what it stands for.
        Check(#world.legend > 20, "legends: the page's entries were read (" .. #world.legend .. ")")
        for _, entry in ipairs(world.legend) do
            Check(type(entry.tooltip) == "string" and #entry.tooltip > 30, "legends: on hover, what it stands for: " .. entry.text)
            -- By itself: a hover text is read alone, so it does not begin by pointing at the
            -- entry beside it.
            local first = type(entry.tooltip) == "string" and entry.tooltip:sub(1, 12):lower() or ""
            Check(first:find("^the same") == nil and first:find("^same as") == nil and first:find("^as above") == nil and
                first:find("^likewise") == nil, "legends: a hover text stands alone: " .. entry.text)
        end
        -- The option for trade goods no toon has a use for says on its own row how many
        -- professions it waits for, and names them on hover; with none, nothing, and no line
        -- under it keeps room for a text it does not have.
        do
            local box = rawget(world.env, "CaerdonWardrobeshowUnusedTradeGoods")
            Check(box ~= nil, "unused: the option is on the page")
            local ingredients = world.env.CaerdonIngredients
            local unreadOf = ingredients.GetUnreadProfessions
            ingredients.GetUnreadProfessions = function()
                return { { toon = "Dorn", professionName = "Mining" }, { toon = "Dorn", professionName = "Skinning" },
                    { toon = "Mira", professionName = "Tailoring" } }
            end
            box.caerdonRefresh()
            Equal(box.label:GetText(), "Trade goods none of my toons have a use for  |cff999999(waits for 3 professions)|r",
                "unused: the row says how many it waits for")
            local hover = box.caerdonInfo.tooltip()
            Check(hover:find("It waits for the recipes of Dorn: Mining, Skinning; Mira: Tailoring.", 1, true) ~= nil,
                "unused: and the hover text names them (" .. hover:sub(-90) .. ")")
            ingredients.GetUnreadProfessions = function() return {} end
            box.caerdonRefresh()
            Equal(box.label:GetText(), "Trade goods none of my toons have a use for", "unused: with nothing to wait for, the plain row")
            Check(box.caerdonInfo.tooltip():find("Not in effect yet", 1, true) == nil, "unused: and no word of waiting on hover")
            ingredients.GetUnreadProfessions = unreadOf
            for _, line in ipairs(lines) do
                local words = line.GetText and line:GetText()
                Check(type(words) ~= "string" or words:find("^Waits for the recipes of") == nil,
                    "unused: no line of its own under the option")
            end
        end

        -- A small mark lies on its icon, not under it.
        local function Levels(file)
            local levels = {}
            for _, texture in ipairs(textures) do
                if texture.file == file then
                    levels[#levels + 1] = tostring(texture.level)
                end
            end
            table.sort(levels)
            return table.concat(levels, " ")
        end
        Equal(Levels(folder .. "transformCatalyst-s.tga"), "2 5", "marks: the Catalyst's is an icon, and a mark above the vendor's")
        Equal(Levels(folder .. "quest-s.tga"), "5", "marks: the quest's is a mark above the star")
        Equal(Levels(folder .. "readable-s.tga"), "2 5", "marks: what can be read is an icon, and a mark above the quest's")
        -- Where the theme has one picture for an icon and its mark, the legend has that
        -- picture, as a button has, and the mark is not drawn.
        local function ShownAndHidden(file)
            local shown, hidden = Shown(file)
            return shown .. " shown, " .. hidden .. " hidden"
        end
        for _, pair in ipairs({ "transformUpgrade-transformCatalyst", "own-quest", "quest-readable", "quest-sellable" }) do
            Equal(ShownAndHidden(folder .. "pair-" .. pair .. ".tga"), "1 shown, 0 hidden", "marks: one picture for the two: " .. pair)
        end
        local arrowOnStar = ShownAndHidden(folder .. "pair-own-upgrade.tga")
        local starsWithArrow = Shown(folder .. "pair-own-upgrade.tga")
        Check(Shown(folder .. "pair-own-upgrade.tga") >= 1, "marks: one picture for the two: own-upgrade (" .. arrowOnStar .. ")")
        Equal(ShownAndHidden(folder .. "transformCatalyst-s.tga"), "1 shown, 1 hidden", "marks: the Catalyst's small mark is in that picture, and not on it")
        Equal(ShownAndHidden(folder .. "quest-s.tga"), "0 shown, 1 hidden", "marks: so is the quest's on the star")
        Equal(Shown(folder .. "quest.tga") >= 1, true, "marks: the quest icon alone is still its own picture")
        -- With the game's art the mark is on its icon again.
        world.config.Icon.Theme = "classic"
        themes:Changed()
        -- (The layout editor's sample button has the picture too; it follows by the refresh.)
        Equal(Shown(folder .. "pair-own-upgrade.tga"), Shown(folder .. "pair-own-quest.tga") + (starsWithArrow - 1),
            "marks: Classic: the legend's picture of a theme's is gone")
        Equal(Shown(folder .. "pair-own-quest.tga"), 0, "marks: Classic: (the star with the quest's mark too)")
        world.config.Icon.Theme = "emblem"
        themes:Changed()
        Equal(ShownAndHidden(folder .. "pair-own-upgrade.tga"), arrowOnStar, "marks: and back in the theme, the one picture again")
        Equal(ShownAndHidden(folder .. "quest-s.tga"), "0 shown, 1 hidden", "marks: with no mark on it")

        -- An icon the addon does not draw as the options are is gray, and says why on hover.
        -- How many of the textures with a picture are gray and faint. The pictures are on the
        -- Display page's example slots too, which the core draws and never are.
        local function Gray(file)
            local gray = 0
            for _, texture in ipairs(textures) do
                if texture.file == file and (texture.gray or (texture.alpha or 1) < 1) then
                    Check(texture.gray == true and texture.alpha == 0.45, "needs: gray and faint together: " .. file)
                    gray = gray + 1
                end
            end
            return gray
        end
        local function Tick(key, on)
            local box = world.env["CaerdonWardrobe" .. key]
            if box:GetChecked() ~= on then
                box:SetChecked(on)
                box:GetScript("OnClick")(box)
            end
        end
        local function Hover(title)
            local text = world.hovers[title]
            return type(text) == "function" and text() or text
        end
        local icons = world.namespace.IconsPage
        Tick("showUpgradeIcon", true)
        Tick("showOtherSpecUpgrades", true)
        Equal(Gray(folder .. "upgrade.tga"), 0, "needs: the arrow's heading with the arrow on")
        Equal(Gray(folder .. "upgrade-s.tga"), 0, "needs: the arrow for a higher item level: without Pawn it is on whatever was chosen")
        Equal(Gray(folder .. "upgradeOtherSpec-s.tga"), 0, "needs: the arrow for another spec with its option on")
        Equal(Gray(folder .. "upgradePawn-s.tga"), 1, "needs: Pawn's arrow without Pawn")
        Check(Hover("Pawn says so"):find("Not shown now:|r It needs the Pawn addon.", 1, true) ~= nil, "needs: which its hover text says")
        Check(Hover("Higher item level"):find("Not shown now", 1, true) == nil, "needs: an icon that is drawn says nothing of the kind")
        Equal(icons:GetUnmetNeed({ "showUpgradeIcon" }), nil, "needs: an option that is on is met")
        Tick("showOtherSpecUpgrades", false)
        Equal(Gray(folder .. "upgradeOtherSpec-s.tga"), 1, "needs: its option off: the arrow for another spec is gray")
        Equal(Gray(folder .. "upgrade-s.tga"), 0, "needs: and no other arrow")
        Check(Hover("Another spec or gear set"):find("Not shown now:|r \"Also for gear I am not wearing\" is off.", 1, true) ~= nil,
            "needs: its hover text names the option")
        Tick("showOtherSpecUpgrades", true)
        Tick("showUpgradeIcon", false)
        Equal(Gray(folder .. "upgrade.tga"), 1, "needs: the arrow off: its heading is gray")
        Equal(Gray(folder .. "upgrade-s.tga"), 2, "needs: and the arrow of the legend, as an icon and as the mark on the star")
        Equal(Gray(folder .. "upgradeOtherSpec-s.tga"), 1, "needs: the one whose own option is on too: that hangs on the arrow's")
        Equal(icons:GetUnmetNeed({ "showOtherSpecUpgrades" }), "\"Also for gear I am not wearing\" is off.",
            "needs: an option under one that is off counts as off")
        Check(Hover("Upgrade"):find("Not shown now:|r \"Show the upgrade arrow\" is off.", 1, true) ~= nil, "needs: the heading's hover text says why")
        Equal(Gray(folder .. "quest.tga"), 0, "needs: another block's icon is as it was")
        Tick("showUpgradeIcon", true)
        Equal(Gray(folder .. "upgrade.tga"), 0, "needs: on again: the heading as it was")
        Equal(Gray(folder .. "upgradeOtherSpec-s.tga"), 0, "needs: and the legend")
        -- A need that is a dropdown's choice follows the choice.
        Equal(Gray(folder .. "equal-s.tga"), 1, "needs: the neutral icon while it is not chosen")
        local themeMenu = world.menu
        world.menu = {}
        world.env.CaerdonWardrobesameLevelItems.initialize()
        world.menu[3].func()
        Equal(world.config.Icon.SameLevelBehavior, "neutral", "needs: the neutral icon is chosen")
        Equal(Gray(folder .. "equal-s.tga"), 0, "needs: and its legend entry is no longer gray")
        world.menu[1].func()
        Equal(Gray(folder .. "equal-s.tga"), 1, "needs: gray again with another choice")
        world.menu = themeMenu
        -- An icon with nothing to need is never gray.
        Equal(Gray(folder .. "openable-s.tga"), 0, "needs: an icon with no option is as it is")
        world.menu[4].func()
        world.client:Tick(5)
        local rune = "Interface\\AddOns\\CaerdonWardrobe\\art\\rune\\"
        Check(Shown(rune .. "own.tga") >= 1, "headings: another theme: its star")
        Equal(Shown(rune .. "oldexpansion.tga"), 1, "headings: and its heading for what is old")
        Equal(Shown(rune .. "openable.tga"), 1, "examples: and its present on the example slot")
        Equal(Shown(rune .. "profTailoring.tga"), 1, "examples: and its scissors")
        Equal(Shown(folder .. "own.tga"), 0, "headings: no longer the last one's")
        Equal(Shown(folder .. "openable.tga"), 0, "examples: nor on the example slot")
        world.menu[1].func()
        world.client:Tick(5)
        Equal(world.config.Icon.Theme, "classic", "headings: Classic chosen again")
        Check(Shown(STAR) >= 1, "headings: the game's star is back")
        local shown, hidden = Shown(rune .. "oldexpansion.tga")
        Equal(shown, 0, "headings: and the theme's pictures are hidden")
        Equal(hidden, 1, "headings: (kept for the next choice)")
        Equal(Shown(rune .. "openable.tga"), 0, "examples: and the example slots are Classic's again")
        Equal(Shown(rune .. "profTailoring.tga"), 0, "examples: the ingredient's too")
        Equal(Shown(rune .. "locked-s.tga"), 0, "legends: Classic again: no picture of a theme's")
        Check(Shown("Interface\\Store\\category-icon-key") >= 1, "legends: and the game's key is back")
        Check(Shown("Interface\\COMMON\\mini-hourglass") >= 1, "legends: and its hourglass")
        Equal(Shown("Interface\\Icons\\Trade_Tailoring"), 1, "examples: which has the game's picture of its profession")
        -- (Twice more above, where the legends were looked at with Classic and back.)
        Equal(#world.client.errors, 5, "pages: no error but the listener's, once a choice")

        -- The icon of another loot spec's piece is on the page of a client that has the
        -- dungeon journal, and the icon beside it says where it shows by the windows there are.
        local function Entry(of, text)
            for _, entry in ipairs(of.legend) do
                if entry.text == text then
                    return entry
                end
            end
            return nil
        end
        local spec, notHere = Entry(world, "Not for your loot spec"), Entry(world, "Not from here")
        Check(spec ~= nil and spec.art == "otherSpec", "loot spec: a client with the journal has the icon, in the form a look to learn has")
        local known = Entry(world, "Other loot spec, known look")
        Check(known ~= nil and known.art == "otherSpecPlus" and known.needs[1] == "sameLookDifferentItem",
            "loot spec: and its second form, which hangs on the option for known looks")
        Check(Entry(world, "Housing item you own") == nil, "housing: no entry on a client without housing")
        Check(spec ~= nil and spec.tooltip:find("in the dungeon journal and in crafting orders", 1, true) ~= nil, "loot spec: and where it shows")
        Check(notHere.tooltip:find("Shown on what a vendor sells, the dungeon journal's loot and crafting orders", 1, true) ~= nil,
            "not from here: the windows it shows in")
        Check(notHere.tooltip:find("binds when picked up", 1, true) ~= nil, "not from here: and the journal's pieces that bind")
    end

    -- 5. A client without the dungeon journal and without crafting orders (WoW Forever has no
    --    journal): the page names neither, and has no icon of a loot spec.
    do
        local bare = Start(nil, function(game)
            -- This one has housing: the catalog, the item class, and a build that has it.
            game:Set("C_HousingCatalog.GetCatalogEntryInfoByItem", function() return nil end)
            game:Set("Enum.ItemClass.Housing", 20)
            game:Set("GetBuildInfo", function() return "12.0.1", "65000", "Nov 1 2026", 120001 end)
            game:Set("C_AddOns.GetAddOnInfo", function(name)
                local there = name ~= "Blizzard_EncounterJournal" and name ~= "Blizzard_ProfessionsCustomerOrders"
                return name, name, "", there, there and "DEMAND_LOADED" or "MISSING"
            end)
        end)
        bare.namespace.SettingsCategory = bare.namespace.SettingsCategory or {}
        local newFrame = bare.env.CreateFrame
        rawset(bare.env, "CreateFrame", function(...)
            local frame = newFrame(...)
            rawset(frame, "GetFrameLevel", function() return 1 end)
            rawset(frame, "GetFrameStrata", function() return "MEDIUM" end)
            return frame
        end)
        for _, registrant in ipairs(bare.registrants) do
            registrant()
        end
        Equal(#bare.client.errors, 0, "no journal: the pages are built without an error (" .. tostring(bare.client.errors[1]) .. ")")
        local notHere, housing
        for index, entry in ipairs(bare.legend) do
            Check(entry.text ~= "Not for your loot spec" and entry.text ~= "Other loot spec, known look",
                "no journal: no icon of a loot spec: " .. entry.text)
            if entry.text == "Housing item you own" then
                housing = entry
                Equal(bare.legend[index + 1] and bare.legend[index + 1].text, "Still loading", "housing: before the last of the other icons")
            end
            if entry.text == "Not from here" then
                notHere = entry
            end
        end
        Check(notHere ~= nil and notHere.tooltip:find("Shown on what a vendor sells, in place", 1, true) ~= nil,
            "no journal: the icon beside it shows on a vendor's goods alone")
        Check(notHere ~= nil and notHere.tooltip:find("journal", 1, true) == nil and notHere.tooltip:find("crafting", 1, true) == nil,
            "no journal: and names neither window")
        Check(housing ~= nil and housing.art == "housing", "housing: a client with housing has its icon among the other icons")
    end

    -- 6. WoW Forever as it is: the catalog's namespace and the item class's number are there,
    --    and no housing (seen in the client: the entry was on its page). No entry.
    do
        local forever = Start(nil, function(game)
            game:Set("C_HousingCatalog.GetCatalogEntryInfoByItem", function() return nil end)
            game:Set("Enum.ItemClass.Housing", 20)
        end)
        forever.namespace.SettingsCategory = forever.namespace.SettingsCategory or {}
        local newFrame = forever.env.CreateFrame
        rawset(forever.env, "CreateFrame", function(...)
            local frame = newFrame(...)
            rawset(frame, "GetFrameLevel", function() return 1 end)
            rawset(frame, "GetFrameStrata", function() return "MEDIUM" end)
            return frame
        end)
        for _, registrant in ipairs(forever.registrants) do
            registrant()
        end
        Equal(#forever.client.errors, 0, "housing: WoW Forever: the pages are built without an error (" .. tostring(forever.client.errors[1]) .. ")")
        Check(#forever.legend > 10, "housing: WoW Forever: the legends are there")
        for _, entry in ipairs(forever.legend) do
            Check(entry.text ~= "Housing item you own", "housing: WoW Forever has the names and no housing: no entry (" .. entry.text .. ")")
        end
    end
end
