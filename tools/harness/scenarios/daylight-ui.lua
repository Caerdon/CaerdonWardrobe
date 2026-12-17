-- Daylight UI's vendor tiles, bag slots, auction rows, mailbox, quest rewards, loot roll cards
-- and profession window (external/DaylightUI/Core.DaylightUI.lua).
--
-- Daylight UI hands the tiles of its vendor window to other addons through DaylightUI.API (its
-- API.md, API version 1.16): a listener of "FrameStyled" is called with ("shoptile", tile, unit,
-- isPreview) for each tile on show after every fill of the shelf, one of "FrameRemoved" when a
-- tile is hidden; API.ShopItem(tile) returns tab, index, itemID, link; API.Attach(tile) a plain
-- frame over the tile, the same one each time and nil for a frame that is not Daylight UI's;
-- API.GetPart(tile, "icon") the tile's icon. The stand-in below has those in the shapes of its
-- installed source (DaylightUI 2.4.0: API.lua, Npc/Shop.lua).
--
--   1. The feature registers beside Daylight UI, finds its four hook points and listens to the
--      two events under this addon's name.
--   2. A tile on show is asked for with its item, on the frame Daylight UI attaches to it and
--      over its icon, as the vendor feature's rules have it.
--   3. A shelf filled again with the same goods asks for nothing; a refresh asks again.
--   4. A tile that keeps its index and holds another item is asked for with that item.
--   5. A buyback tile, and whose tooltip is asked of the game for which tile.
--   6. A tile that is hidden is cleared, and asked for when it shows again.
--   7. A tile the game has no link for yet is cleared and asked for when the link is there.
--   8. A tile that is not on screen at a refresh is left for the shelf's next fill.
--   9. Another kind's frames are not touched; a frame that is not Daylight UI's is not drawn on.
--  10. Another major version of the API, and one that lacks a call: nothing is attached.
--
-- Its bag slots are asked for by Daylight UI itself (DaylightUI_Bags/Plugins.lua: a feature
-- named "Daylight UI" that it registers with this addon once both are loaded, and UpdateButton
-- for a slot that holds an item). A painter of "bagslot" (API.For(addon).Paint(kind, fn)) is
-- called as fn(slot, parts, info) after each fill of a slot, info.itemID and info.link nil for
-- an empty one.
--
--  11. The bag slots' feature finds its two hook points and paints "bagslot" under this
--      addon's name. A slot that empties is cleared, once, with what was asked for it and not
--      drawn; one that holds an item, and one nothing is known of, is left alone.
--  12. A feature registered after the start: a refresh asks again for the buttons it asked
--      for, leaves one that is not on screen for when it is, and does not call its Refresh().
--
-- Since API 1.31 its auction rows, its mailbox's letters and items, a quest's items and the
-- picked recipe's result are frames the API hands over as it does the vendor's tiles
-- (API.md, "Items at the Auction House, in the mail, on quests and recipes"; Windows/Parts.lua,
-- Parts.ForPlugins, and API.lua, Report.Shelf, in 3.0.1): after each fill of a list, a frame the
-- fill no longer has lets go ("FrameRemoved"), then "FrameStyled" comes for each frame on show
-- with its unit. API.AuctionItem(row) is page, a copy of the item key, itemID, auctionID;
-- API.QuestItem(tile) is questID, type, index, link (nil until the game has the item). A
-- "mailrow"'s unit is the letter's index, a "mailitem"'s "<letter>:<attachment>", a
-- "senditem"'s the send slot, a "questitem"'s "<quest>:<type>:<index>", a "craftresult"'s the
-- recipe's ID. world.Shelf below tells a fill so.
--
--  13. The auction rows' feature finds its hook points and listens for "auctionrow". A
--      search result's row is asked for with the item of its key, on the frame Daylight UI
--      attaches to the row, over its icon; a row of the toon's own auctions with its item. A
--      row filled again as it was asks for nothing; one with another item or another level is
--      asked for again; one with no item, and one let go, is cleared.
--  14. A refresh asks again for a row on screen and leaves one that is not for when it is.
--  15. A hook Daylight UI does not take (the Sell page's), an API without AuctionItem or
--      QuestItem: noted, nothing of theirs asked, the rest drawn all the same.
--  16. The mailbox's feature finds its hook points.
--  17. An open letter's tiles are asked for with the attachments at their places, as copies
--      the toon holds; a fill as it was asks for nothing; a tile let go, and one whose place
--      holds nothing in the game, is cleared.
--  18. A letter's line is asked for with the letter's first item, by its index, and again at
--      its new index after the inbox has moved up; a letter with no item has nothing on it.
--  19. The Send page's tiles are asked for with the items attached, by their slots.
--  20. A refresh asks again for what is on screen and leaves what is not for when it is.
--  21. A Daylight UI older than 1.31: the four features note it, nothing of theirs is asked.
--  22. The quests' feature listens for "questitem". A tile is asked for with its item's link,
--      by the QuestLog feature's rules, with the count the NPC names while it has the quest open
--      and the quest log's otherwise; a link that is no item's, or none yet, is not; a sample's
--      tile is, under a place of its own, and no count is asked of the game for it.
--
-- A loot roll's card has a frame kind in the API ("rollcard", API 1.13): a painter is called as
-- fn(card, parts, info) with parts.icon a texture and info = { rollID, link, done, sample }, and
-- "FrameRemoved" comes when a card's roll leaves (DaylightUI_Skins/Rolls/Card.lua).
--
--  23. The rolls' feature paints "rollcard" and listens for a card's roll leaving. A card is
--      asked for with the item rolled for, over its icon, by the GroupLoot feature's rules; the
--      game is asked for the tooltip of a roll of its own that is not over.
--
-- The profession window's list has a frame kind too ("craftrow": "FrameStyled" comes with the
-- line and the recipe's ID after each fill, Craft/List.lua), and the picked recipe's result line
-- ("craftresult", 1.31) as above.
--
--  24. The profession window's feature listens for both. A line, and the picked recipe's
--      result, is asked for with what the client says its recipe makes, by the TradeSkill
--      feature's rules.
--
-- Daylight UI's bags ask with options of their own for every slot (DaylightUI_Bags/Plugins.lua:
-- a fixed place, 16 across) and pin the icon to the slot once, when they make its widget.
--
--  25. With the setting off a slot is drawn with what Daylight UI handed. With it on, with a
--      bag slot's options of this addon's, which carry Daylight UI's: a refresh hands them
--      back, and off again the icon is pinned where Daylight UI had it. An answer that raises
--      an error leaves the request to the window's own options.
--
-- Daylight UI's Rich tooltips: on a comparison tooltip's card the client's stat changes are
-- chips at the foot. A plugin adds its own with lines.Chip(text, colour) from a function it
-- registered with API.For(addon).AddTooltipLines("compare", fn), which Daylight UI calls with
-- (lines, { link, itemID, style }) while the client fills the tooltip; API.Colors() has the
-- colours (API 1.31).
--
--  27. The tooltip's feature registers one such function. In the rich look it hands each gain
--      the tooltip feature offers (TakeComparisonChips, stood in for here) over as a chip in
--      the colour of what it is, and answers whether it took it; in the simple look, or with no
--      chip in the lines, it asks nothing. An older API, or one without a part, registers
--      nothing and is noted.
--
-- The auction module's Sell page (DaylightUI_AuctionHouse/SellPage.lua, 2.8.4) lists what the
-- bags hold that the auction house takes. Its parts are reached by
-- DaylightUI:GetModule("AuctionHouse").ns: SellPage.FillList() fills the list, whose lines are
-- then in SellPage.page.left.stack.pieces after a heading for each of the game's item classes
-- (a line's spec has `row`, with the `key` the module prices the item by), and Bags.Slot(key)
-- is the bag and the slot of the pile it would put up (Bags.lua).
--
--  28. The auction feature looks for the Sell page once the module's addon is loaded and hooks
--      its fill. A line is asked for with the pile in its bag slot, on a frame of this addon's
--      over the line's icon, shown as what the toon holds (the auction icon with it) and with
--      the bag slot's tooltip; a heading is left alone. A fill as it was asks for nothing; a
--      pile that moved is asked for again; a line whose pile is gone, and one the list no
--      longer has, is cleared.
--  29. A refresh asks again for a line on screen and leaves one that is not for when it is.
--  30. A module without the fill or without the bags' word, no module, a hook Daylight UI does
--      not take, a page that is not built: noted, nothing asked, no error; without the icon's
--      function the Sell page's lines are drawn all the same.
--
-- This addon's own windows (NS.Windows, CaerdonWindows.lua) beside Daylight UI's. API.GetFrame(
-- "npc") is its NPC window, which has a vendor's goods; its mailbox is a window named
-- "DaylightUIMail" (Mail/Window.lua), made when a mailbox is first opened. It holds the game's
-- MerchantFrame and MailFrame aside under a frame of its own while its windows stand in for
-- them (Windows/Follow.lua). API.For(addon).RegisterSkin(addon, fn) calls fn(Kit) once the
-- Skins module is there and returns false where it is not; Kit.Window(frame) and
-- Kit.Auto(root) dress a window of the game's templates and what is in it.
--
--  31. The windows' feature names Daylight UI's windows as the hosts of the sell list and the
--      mail list, on screen or about to be (the game's window shown and held aside), and
--      registers a skin under this addon's name. The Kit it is handed is the look of this
--      addon's windows: Kit.Window and Kit.Auto for a window, Kit.Auto for a row made later.
--      With the Skins module off, or a Kit that lacks a call, there is no look; with another
--      major version of the API, neither a look nor a host.
--
-- Logic only: where the icon lies on a tile has not been seen in a client.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 29 }

    local ARROWS, BREAD, KNIFE = 952001, 952002, 952003
    local ITEMS = {}
    for _, id in ipairs({ ARROWS, BREAD, KNIFE }) do
        ITEMS[id] = { name = "Sold Thing " .. id, quality = 1, level = 5, minLevel = 0, type = "Miscellaneous",
            subType = "Junk", stack = 20, price = 5, classID = 15, subClassID = 0 }
    end

    local function Start(flavor, apiIs)
        local game = H.StockGame(TOON, ITEMS)
        local world = { game = game, asked = {}, cleared = {}, listeners = {}, info = {}, holders = {}, icons = {},
            stacks = {}, tooltipsAsked = {}, painters = {}, lateRefreshes = 0, iconsSet = 0, hookOwners = {},
            mailbox = {}, sending = {}, ours = {}, tooltipLines = {} }

        local api = { major = apiIs == "another major version" and 2 or 1, minor = apiIs == "an older API" and 30 or 31 }
        world.modules = {}
        if apiIs ~= "without Colors" then
            function api.Colors()
                world.coloursAsked = (world.coloursAsked or 0) + 1
                return { GOOD = { 0.5, 0.8, 0.5 }, DAMAGE = { 0.9, 0.4, 0.4 }, LABEL = apiIs ~= "without a colour" and
                    { 0.7, 0.7, 0.6 } or nil }
            end
        end
        function api.On(event, fn, owner)
            world.listeners[#world.listeners + 1] = { event = event, fn = fn, owner = owner }
            return world.listeners[#world.listeners]
        end
        function api.ShopItem(tile)
            local info = world.info[tile]
            if not info then
                return nil
            end
            return info.tab, info.index, info.id, info.link
        end
        function api.Attach(tile)
            return world.holders[tile]
        end
        if apiIs ~= "without GetPart" then
            function api.GetPart(tile, part)
                return part == "icon" and world.icons[tile] or nil
            end
        end
        -- What an item frame of 1.31 shows (world.itemInfo[frame]), as API.AuctionItem and
        -- API.QuestItem answer for it (the item key a copy, as Daylight UI hands it).
        world.itemInfo = {}
        if apiIs ~= "without AuctionItem" then
            function api.AuctionItem(frame)
                local info = world.itemInfo[frame]
                if not (info and info.page) then
                    return nil
                end
                local key = info.itemKey and H.DeepCopy(info.itemKey) or nil
                return info.page, key, info.id, info.auctionID
            end
        end
        if apiIs ~= "without QuestItem" then
            function api.QuestItem(frame)
                local info = world.itemInfo[frame]
                if not (info and info.questID) then
                    return nil
                end
                return info.questID, info.type, info.index, info.link
            end
        end
        local parts = {}
        parts.LINE_ICON = 28
        world.parts = parts
        function api.For(name)
            return {
                Paint = function(kind, fn)
                    world.painters[#world.painters + 1] = { kind = kind, fn = fn, owner = name }
                    return world.painters[#world.painters]
                end,
                Hook = function(tbl, key, fn)
                    local original = rawget(tbl, key)
                    if apiIs == "the hook refused" or not world.ours[tbl] or type(original) ~= "function" then
                        return false
                    end
                    world.hookOwner = name
                    world.hookOwners[original] = name
                    tbl[key] = function(...)
                        local r, g, b = original(...)
                        fn(...)
                        return r, g, b
                    end
                    return {}
                end,
                RegisterSkin = function(addon, fn)
                    if apiIs == "the skins off" then
                        return false
                    end
                    world.skins[#world.skins + 1] = { addon = addon, fn = fn, owner = name }
                    return true
                end,
                -- A plugin's tooltip lines (world.tooltipLines[kind]).
                AddTooltipLines = apiIs ~= "without tooltip lines" and function(kind, fn)
                    world.tooltipLines[kind] = world.tooltipLines[kind] or {}
                    local entry = { fn = fn, owner = name }
                    table.insert(world.tooltipLines[kind], entry)
                    return entry
                end or nil,
            }
        end
        -- The frames the API names for another addon to dock to (world.frames[name]), and the
        -- skins registered (world.skins).
        world.frames, world.skins = {}, {}
        function api.GetFrame(name)
            return world.frames[name]
        end
        world.api = api
        game:Set("DaylightUI", { API = api, Win = { Parts = parts },
            GetModule = function(_, name) return world.modules[name] end })
        -- The quest an NPC has open (world.npcQuest), and how many of an item each of the game's
        -- lists of a quest names: world.questCounts["<quest>:<list>:<index>"], by the NPC's word
        -- or the quest log's.
        world.questCounts, world.questCountsAsked = {}, {}
        game:Set("GetQuestID", function() return world.npcQuest or 0 end)
        local function QuestCount(how, questID, list, index)
            world.questCountsAsked[#world.questCountsAsked + 1] = string.format("%s %s:%s:%s", how, tostring(questID), list, tostring(index))
            return "Sold Thing", 134400, world.questCounts[string.format("%s:%s:%s", tostring(questID), list, tostring(index))] or 1, 1, true
        end
        game:Set("GetQuestItemInfo", function(list, index) return QuestCount("npc", world.npcQuest, list, index) end)
        game:Set("GetQuestLogChoiceInfo", function(index, questID) return QuestCount("log", questID, "choice", index) end)
        game:Set("GetQuestLogRewardInfo", function(index, questID) return QuestCount("log", questID, "reward", index) end)
        game:Set("C_TradeSkillUI.GetRecipeInfo", function(recipeID)
            return world.recipes and world.recipes[recipeID] or nil
        end)
        -- The game's mailbox: world.mailbox[letter] = { [place] = { id, count } }, and
        -- world.sending[slot] the same for the letter being written.
        local function Held(list, place)
            local held = list and list[place]
            if not held then
                return nil
            end
            return ITEMS[held[1]].name, held[1], 134400, held[2] or 1, 1
        end
        game:Set("ATTACHMENTS_MAX_RECEIVE", 16)
        game:Set("ATTACHMENTS_MAX_SEND", 12)
        game:Set("GetInboxItem", function(letter, place) return Held(world.mailbox[letter], place) end)
        game:Set("GetInboxItemLink", function(letter, place)
            local held = world.mailbox[letter] and world.mailbox[letter][place]
            return held and game.Link(held[1]) or nil
        end)
        game:Set("GetInboxHeaderInfo", function(letter)
            local list = world.mailbox[letter]
            if not list then
                return nil
            end
            local first
            for place = 1, 16 do
                first = first or list[place]
            end
            return nil, 134939, "Sender", "Letter", 0, 0, 30, first and 1 or 0, false, false, nil, true, false,
                first and (first[2] or 1) or nil, first and game.Link(first[1]) or nil
        end)
        game:Set("GetSendMailItem", function(slot) return Held(world.sending, slot) end)
        game:Set("GetSendMailItemLink", function(slot)
            local held = world.sending[slot]
            return held and game.Link(held[1]) or nil
        end)
        game:Set("C_TooltipInfo.GetInboxItem", function(letter, place)
            world.tooltipsAsked[#world.tooltipsAsked + 1] = "inbox:" .. letter .. ":" .. tostring(place)
            return { lines = {} }
        end)
        game:Set("C_TooltipInfo.GetLootRollItem", function(rollID)
            world.tooltipsAsked[#world.tooltipsAsked + 1] = "roll:" .. rollID
            return { lines = {} }
        end)
        game:Set("C_TooltipInfo.GetSendMailItem", function(slot)
            world.tooltipsAsked[#world.tooltipsAsked + 1] = "send:" .. slot
            return { lines = {} }
        end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", name == "DaylightUI" end)
        game:Set("C_AddOns.IsAddOnLoaded", function(name) return name == "DaylightUI" end)
        game:Set("C_AddOns.GetAddOnMetadata", function() return "2.4.0" end)
        game:Set("C_MerchantFrame.GetItemInfo", function(index)
            return { stackCount = world.stacks["buy:" .. index] or 1 }
        end)
        game:Set("GetBuybackItemInfo", function(index)
            return "Sold Thing", 134400, 5, world.stacks["buyback:" .. index] or 1
        end)
        game:Set("C_TooltipInfo.GetMerchantItem", function(index)
            world.tooltipsAsked[#world.tooltipsAsked + 1] = "buy:" .. index
            return { lines = {} }
        end)
        -- The auction house's word on a key: the name the list shows for it, and, on WoW
        -- Forever alone, a real piece among its results.
        game:Set("C_AuctionHouse.GetItemKeyInfo", function(itemKey)
            return { itemName = world.keyNames and world.keyNames[itemKey.itemSuffix] or nil }
        end)
        -- A real piece's link is another text than the item's plain one.
        function world.SampleLink(id)
            return (game.Link(id):gsub("|h%[", ":12722|h[", 1))
        end
        if flavor == "forever" then
            game:Set("C_AuctionHouse.GetItemKeySampleLink", function(itemKey)
                world.samplesAsked = (world.samplesAsked or 0) + 1
                local id = world.samples and world.samples[itemKey.itemSuffix]
                return id and world.SampleLink(id) or nil
            end)
        end
        game:Set("C_TooltipInfo.GetBuybackItem", function(index)
            world.tooltipsAsked[#world.tooltipsAsked + 1] = "buyback:" .. index
            return { lines = {} }
        end)
        -- The bags, as far as a pile of the Sell page is asked of them: world.piles[bag][slot]
        -- is the item there. A slot with none answers as the stock game does.
        world.piles = {}
        local function PileIn(bag, slot)
            return world.piles[bag] and world.piles[bag][slot] or nil
        end
        local function PileAt(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                return PileIn(location:GetBagAndSlot())
            end
        end
        local function ForPile(name, answer)
            local stock = game.names[name]
            game:Set(name, function(location, ...)
                local id = PileAt(location)
                if id then
                    return answer(id, location)
                end
                if stock then
                    return stock(location, ...)
                end
            end)
        end
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        ForPile("C_Item.DoesItemExist", function() return true end)
        ForPile("C_Item.GetItemLink", function(id) return game.Link(id) end)
        ForPile("C_Item.GetItemID", function(id) return id end)
        ForPile("C_Item.GetItemName", function(id) return ITEMS[id].name end)
        ForPile("C_Item.GetItemQuality", function() return 1 end)
        ForPile("C_Item.IsBound", function() return false end)
        ForPile("C_Item.GetStackCount", function() return 1 end)
        ForPile("C_Item.GetItemGUID", function(_, location)
            local bag, slot = location:GetBagAndSlot()
            return "Item-1-0-0000" .. bag .. "00" .. slot
        end)
        do
            local stockLink = game.names["C_Container.GetContainerItemLink"]
            game:Set("C_Container.GetContainerItemLink", function(bag, slot)
                local id = PileIn(bag, slot)
                if id then
                    return game.Link(id)
                end
                return stockLink and stockLink(bag, slot) or nil
            end)
            local stockTip = game.names["C_TooltipInfo.GetBagItem"]
            game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
                if PileIn(bag, slot) then
                    world.tooltipsAsked[#world.tooltipsAsked + 1] = "bag:" .. bag .. ":" .. slot
                    return { lines = {} }
                end
                return stockTip and stockTip(bag, slot) or nil
            end)
        end

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        local core = client.env.CaerdonWardrobe
        if not core:GetFeature("DaylightUIVendor") then
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "external/DaylightUI/Core.DaylightUI.lua", namespace)
        end

        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(10)

        -- The vendor's own feature, for its rules, and the auction house's. Loaded after the
        -- start, so they hook nothing of windows the mocked client does not have.
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Merchant.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Auction.lua", namespace)
        for name, file in pairs({ Mail = "features/Mail.lua", QuestLog = "features/QuestLog.lua", GroupLoot = "features/GroupLoot.lua",
            TradeSkill = "features/TradeSkill.lua" }) do
            if not core:GetFeature(name) then
                client:LoadAddonFile("CaerdonWardrobe", H.addonDir, file, namespace)
            end
        end

        world.client, world.env, world.namespace, world.core = client, client.env, namespace, core
        world.feature = core:GetFeature("DaylightUIVendor")

        local realUpdate, realClear = core.UpdateButton, core.ClearButton
        function core:UpdateButton(button, item, feature, locationInfo, options)
            world.asked[#world.asked + 1] = { button = button, id = item and item:GetItemID(), feature = feature,
                key = locationInfo and locationInfo.locationKey, options = options, locationInfo = locationInfo,
                item = item }
            return realUpdate(self, button, item, feature, locationInfo, options)
        end
        function core:ClearButton(button, ...)
            world.cleared[button] = (world.cleared[button] or 0) + 1
            return realClear(self, button, ...)
        end
        function core:SetItemButtonStatus() end
        -- What each button was last set up with: the options after anything answered for them.
        world.drawnWith = {}
        local realSetup = core.SetupCaerdonButton
        function core:SetupCaerdonButton(button, item, feature, locationInfo, options)
            if button then
                world.drawnWith[button] = options
            end
            return realSetup(self, button, item, feature, locationInfo, options)
        end
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            return { stackCount = world.bagCounts and world.bagCounts[slot] or 1 }
        end)
        function core:SetItemButtonMogStatusFilter() end
        function core:SetItemButtonBindType() end

        -- A tile as Daylight UI makes it: a button with an icon, and the frame it attaches for
        -- other addons once it has reported the tile.
        function world.Tile(isDaylights)
            local tile = client:NewFrame("Button")
            tile:SetSize(250, 40)
            local icon = client:NewFrame("Texture", nil, tile)
            icon:SetSize(30, 30)
            world.icons[tile] = icon
            if isDaylights ~= false then
                world.holders[tile] = client:NewFrame("Frame", nil, tile)
            end
            return tile
        end
        function world.Send(event, kind, tile, unit, isPreview)
            for _, listener in ipairs(world.listeners) do
                if listener.event == event then
                    listener.fn(kind, tile, unit, isPreview)
                end
            end
        end
        -- One fill of the shelf, as Daylight UI reports it: what each tile holds, then
        -- FrameStyled for each. entries: { tile, tab, index, itemID or nil for no link yet }.
        function world.Fill(entries, isPreview)
            for _, entry in ipairs(entries) do
                local tile, tab, index, id = entry[1], entry[2], entry[3], entry[4]
                world.info[tile] = { tab = tab, index = index, id = id, link = id and game.Link(id) or nil }
            end
            for _, entry in ipairs(entries) do
                world.Send("FrameStyled", "shoptile", entry[1], entry[2] .. ":" .. entry[3], isPreview or false)
            end
            client:Tick(3)
        end
        function world.Remove(tile)
            local info = world.info[tile]
            world.info[tile] = nil
            world.Send("FrameRemoved", "shoptile", tile, info and (info.tab .. ":" .. info.index) or nil, false)
            client:Tick(3)
        end
        -- How many listen to an event, and who paints a kind (the names, in a line).
        function world.Listening(event)
            local count = 0
            for _, listener in ipairs(world.listeners) do
                if listener.event == event then
                    count = count + 1
                end
            end
            return count
        end
        function world.PaintersOf(kind)
            local owners = {}
            for _, painter in ipairs(world.painters) do
                if painter.kind == kind then
                    owners[#owners + 1] = tostring(painter.owner)
                end
            end
            return table.concat(owners, ", ")
        end
        -- One painting of a loot roll's card, as Daylight UI reports it to a painter.
        function world.PaintCard(card, info)
            for _, painter in ipairs(world.painters) do
                if painter.kind == "rollcard" then
                    painter.fn(card, { icon = world.icons[card] }, info)
                end
            end
            client:Tick(3)
        end
        -- One fill of a bag slot, as Daylight UI reports it to a painter. Returns how often
        -- the slot was cleared by it (the core clears a button itself when it is first asked
        -- for an item, which is not the painter's doing).
        function world.FillSlot(slot, info)
            local before = world.cleared[slot] or 0
            for _, painter in ipairs(world.painters) do
                if painter.kind == "bagslot" then
                    painter.fn(slot, {}, info)
                end
            end
            return (world.cleared[slot] or 0) - before
        end
        -- An item in a bag slot whose verdict is at hand, and a request for it as Daylight UI's
        -- own feature makes it.
        function world.AskSlot(feature, slot, index)
            local item = client.env.CaerdonItem:CreateFromBagAndSlot(0, index)
            function item:GetCaerdonItemType() return "Miscellaneous" end
            function item:IsItemEmpty() return false end
            function item:IsItemDataCached() return true end
            function item:GetItemID() return ARROWS end
            function item:GetCaerdonStatus() return true, "own", nil, {}, nil end
            core:UpdateButton(slot, item, feature, { bag = 0, slot = index }, { fixedStatusPosition = true })
        end
        -- An item frame of 1.31 as Daylight UI makes it: a button with an icon of the size its
        -- list makes (a row's or a line's 28, a tile's 34), on a page, and the frame it attaches
        -- for other addons. `page` is the list's frame; one is made where none is given.
        function world.ItemFrame(iconSize, page, isDaylights)
            local frame = client:NewFrame("Button", nil, page or client:NewFrame("Frame"))
            frame:SetSize(280, 36)
            local icon = client:NewFrame("Texture", nil, frame)
            icon:SetSize(iconSize, iconSize)
            world.icons[frame] = icon
            if isDaylights ~= false then
                world.holders[frame] = client:NewFrame("Frame", nil, frame)
            end
            return frame
        end
        -- One fill of a list of 1.31's frames of one kind, as Daylight UI tells it: each frame
        -- the last fill had and this one has not lets go ("FrameRemoved"), then what each frame
        -- shows is set (world.itemInfo) and "FrameStyled" comes for each, in order. entries:
        -- { { frame, unit, info, isPreview }, ... }. `list` names the list (a kind can have two);
        -- by default the kind.
        world.told = {}
        function world.Shelf(kind, entries, list)
            list = list or kind
            local now = {}
            for _, entry in ipairs(entries) do
                now[entry[1]] = true
            end
            for frame, unit in pairs(world.told[list] or {}) do
                if not now[frame] then
                    world.itemInfo[frame] = nil
                    world.Send("FrameRemoved", kind, frame, unit, false)
                end
            end
            local told = {}
            for _, entry in ipairs(entries) do
                world.itemInfo[entry[1]] = entry[3]
                told[entry[1]] = entry[2]
            end
            world.told[list] = told
            for _, entry in ipairs(entries) do
                world.Send("FrameStyled", kind, entry[1], entry[2], entry[4] or false)
            end
            client:Tick(3)
        end
        -- The Sell page's pooled pieces, as a stack of Daylight UI's hands them out: the n-th
        -- piece of a kind is the same frame at every fill, and one a fill does not use is
        -- hidden.
        local pools, pages = {}, {}
        -- The page a pool's pieces are on (a stack's scroll child).
        function world.ListPage(pool)
            pages[pool] = pages[pool] or client:NewFrame("Frame")
            return pages[pool]
        end
        local function Take(pool, at, make)
            pools[pool] = pools[pool] or {}
            local piece = pools[pool][at]
            if not piece then
                piece = make(world.ListPage(pool))
                pools[pool][at] = piece
            end
            piece:Show()
            return piece
        end
        local function HideAll(pool)
            for _, piece in ipairs(pools[pool] or {}) do
                piece:Hide()
            end
        end
        local function Line(pool, at, lineSpec)
            local line = Take(pool, at, function(page)
                local made = client:NewFrame("Button", nil, page)
                made:SetSize(280, 36)
                made.icon = client:NewFrame("Texture", nil, made)
                return made
            end)
            line.lineSpec = lineSpec
            return line
        end
        -- The auction module, which the world gets as its addon is loaded: the Sell page and
        -- the module's word on the bags, as far as the feature reads them. `what` leaves a
        -- part out. world.sellSlots[key] = { bag, slot } is the pile the page would put up.
        function world.WithAuctionHouse(what)
            local sellPage = {}
            if what ~= "a page that is not built" then
                sellPage.page = { left = { stack = { pieces = {} } } }
            end
            if what ~= "without FillList" then
                function sellPage.FillList()
                    world.sellFills = (world.sellFills or 0) + 1
                end
            end
            local bags = {}
            if what ~= "without Slot" then
                function bags.Slot(key)
                    local at = world.sellSlots and world.sellSlots[key]
                    if at then
                        return at[1], at[2]
                    end
                end
            end
            world.ours[sellPage], world.ours[bags] = true, true
            world.sellPage = sellPage
            if what ~= "no module" then
                world.modules.AuctionHouse = { ns = { SellPage = sellPage, Bags = bags } }
            end
            client:Fire("ADDON_LOADED", "DaylightUI_AuctionHouse")
            return sellPage
        end
        function world.SellLine(at) return pools.sellLines and pools.sellLines[at] end
        function world.SellHeading() return pools.sellHeads and pools.sellHeads[1] end
        -- One fill of the Sell page's list: a heading, then a line for each key.
        function world.FillSellList(keys)
            HideAll("sellLines")
            HideAll("sellHeads")
            local pieces = {}
            pieces[1] = Take("sellHeads", 1, function(page) return client:NewFrame("Frame", nil, page) end)
            for index, key in ipairs(keys) do
                pieces[#pieces + 1] = Line("sellLines", index, { id = key, text = "Sold Thing",
                    row = { key = key, itemID = tonumber(tostring(key):match("^%d+")) } })
            end
            if world.sellPage.page then
                world.sellPage.page.left.stack.pieces = pieces
            end
            world.sellPage.FillList()
            client:Tick(3)
        end
        -- What was last asked for on a frame of this addon's on the row, and how often.
        function world.LastOn(row)
            for index = #world.asked, 1, -1 do
                local button = world.asked[index].button
                if type(button) == "table" and button ~= row and button.GetParent and button:GetParent() == row then
                    return world.asked[index]
                end
            end
            return {}
        end
        function world.TimesAskedOn(row)
            local count = 0
            for _, ask in ipairs(world.asked) do
                local button = ask.button
                if type(button) == "table" and (button == row or (button.GetParent and button:GetParent() == row)) then
                    count = count + 1
                end
            end
            return count
        end
        function world.Last(button)
            for index = #world.asked, 1, -1 do
                if world.asked[index].button == button then
                    return world.asked[index]
                end
            end
            return {}
        end
        function world.TimesAsked(button)
            local count = 0
            for _, ask in ipairs(world.asked) do
                if ask.button == button then
                    count = count + 1
                end
            end
            return count
        end
        return world
    end

    for _, flavor in ipairs({ "forever", "retail" }) do
        local label = flavor .. ": "
        local world = Start(flavor)
        local feature, core = world.feature, world.core

        -- 1.
        Check(feature ~= nil, label .. "the file registers its feature beside Daylight UI")
        local noted = feature and feature.hookPointsNoted or {}
        for _, point in ipairs({ "DaylightUI.API.On", "DaylightUI.API.ShopItem", "DaylightUI.API.Attach",
            "DaylightUI.API.GetPart" }) do
            Equal(noted[point] and noted[point].found, 1, label .. "the hook point " .. point .. " is noted as found")
        end
        local events = {}
        for _, listener in ipairs(world.listeners) do
            events[#events + 1] = listener.event .. " as " .. tostring(listener.owner)
        end
        table.sort(events)
        Equal(table.concat(events, ", "), string.rep("FrameRemoved as CaerdonWardrobe, ", 7) ..
            string.rep("FrameStyled as CaerdonWardrobe", 6, ", "),
            label .. "it listens to the two frame events under this addon's name (as do the profession window's list and its " ..
            "picked recipe, the auction rows, the mailbox and the quests' items, and the roll cards to one)")
        Equal(#world.client.errors, 0, label .. "no error at the start")

        -- 2.
        local first, second = world.Tile(), world.Tile()
        local firstHolder, secondHolder = world.holders[first], world.holders[second]
        world.stacks["buy:2"] = 5
        world.Fill({ { first, "buy", 1, ARROWS }, { second, "buy", 2, BREAD } })
        Equal(world.Last(firstHolder).id, ARROWS, label .. "a tile is asked for with the item it holds")
        Equal(world.TimesAsked(first), 0, label .. "on the frame Daylight UI attaches, not on the tile itself")
        Check(core:GetAskedOf(first) ~= nil and core:GetAskedOf(first) == core:GetAskedOf(firstHolder),
            label .. "the Debug Frame finds what was asked of the tile from the tile itself")
        Equal(world.Last(firstHolder).key, "buy-1", label .. "under its tab and the game's index")
        Check(world.Last(firstHolder).feature == feature, label .. "as this feature's button")
        local options = world.Last(firstHolder).options or {}
        Check(options.relativeFrame == world.icons[first], label .. "placement: over the tile's icon")
        Equal(options.statusProminentSize, core:GetSlotStatusSize(30, 30), label .. "placement: sized to that icon")
        Equal(options.keepInsideWhenClipped, true, label .. "placement: inside where the shelf leaves no room")
        Equal(options.slotScale, core:GetSlotScale(30, 30), label .. "placement: the texts sized to the icon too")
        Equal(options.clipCutAllowed, 0.1, label .. "placement: a tenth of the icon may be cut off before it moves inside")
        Equal(core:GetSlotScale(37, 37), 1, label .. "(a bag slot's scale is 1)")
        Equal(core:GetSlotScale(54, 54), 1, label .. "(a larger slot's too)")
        Check(core:GetSlotScale(28, 28) < 0.76 and core:GetSlotScale(28, 28) > 0.75, label .. "(a 28 px icon's is its part of a bag slot)")
        Equal(core:GetSlotScale(12, 12), 0.75, label .. "(never below what can be read)")
        Equal(core:GetSlotScale(0, 0), nil, label .. "(none for a frame with no size)")
        Equal(options.hasCount, false, label .. "placement: one of an item has no count")
        Equal((world.Last(secondHolder).options or {}).hasCount, true, label .. "placement: a stack has one")
        local merchant = core:GetFeature("Merchant")
        Check(feature:GetStatusRules() ~= nil and feature:GetStatusRules() == merchant:GetStatusRules(),
            label .. "rules: the vendor feature's status rules")
        local askedItem = core:GetAskedOf(firstHolder)
        Check(feature:GetDisplayRules(firstHolder, askedItem) == merchant:GetDisplayRules(firstHolder, askedItem),
            label .. "rules: and its display rules for the draw")

        -- 3.
        world.Fill({ { first, "buy", 1, ARROWS }, { second, "buy", 2, BREAD } })
        Equal(world.TimesAsked(firstHolder), 1, label .. "a shelf filled again with the same goods asks for nothing")
        feature:Refresh()
        world.client:Tick(3)
        Equal(world.TimesAsked(firstHolder), 2, label .. "a refresh asks for a tile on show again")
        Equal(world.Last(firstHolder).id, ARROWS, label .. "with the item it holds")
        world.Fill({ { first, "buy", 1, ARROWS }, { second, "buy", 2, BREAD } })
        Equal(world.TimesAsked(firstHolder), 2, label .. "and the fill after it asks for nothing")
        world.stacks["buy:1"] = 20
        world.Fill({ { first, "buy", 1, ARROWS }, { second, "buy", 2, BREAD } })
        Equal(world.TimesAsked(firstHolder), 3, label .. "a tile that gained a count is asked for again")
        Equal((world.Last(firstHolder).options or {}).hasCount, true, label .. "with the count")
        world.stacks["buy:1"] = nil

        -- 4.
        world.Fill({ { first, "buy", 1, KNIFE }, { second, "buy", 2, BREAD } })
        Equal(world.Last(firstHolder).id, KNIFE, label .. "a tile that holds another item at its index is asked for with it")
        Equal(world.Last(firstHolder).key, "buy-1", label .. "under the same key")

        -- 5.
        local back = world.Tile()
        local backHolder = world.holders[back]
        world.Fill({ { back, "buyback", 1, BREAD } })
        Equal(world.Last(backHolder).id, BREAD, label .. "a buyback tile is asked for with its item")
        Equal(world.Last(backHolder).key, "buyback-1", label .. "under a key apart from the shop's first tile")
        feature:GetTooltipData(nil, world.Last(backHolder).locationInfo)
        feature:GetTooltipData(nil, world.Last(secondHolder).locationInfo)
        Equal(table.concat(world.tooltipsAsked, ", "), "buyback:1, buy:2",
            label .. "the tooltip of a tile's copy is the game's for its tab and index")
        local sample = world.Tile()
        local sampleHolder = world.holders[sample]
        world.Fill({ { sample, "buy", 1, BREAD } }, true)
        Equal(world.Last(sampleHolder).id, BREAD, label .. "a sample tile is asked for with its item")
        Equal(world.Last(sampleHolder).key, "sample-buy-1", label .. "under a key that is no vendor's")
        Equal(feature:GetTooltipData(nil, world.Last(sampleHolder).locationInfo), nil,
            label .. "and its tooltip is the link's: no vendor is asked")
        Equal(#world.tooltipsAsked, 2, label .. "(the game was not asked for it)")

        -- 6.
        local clearedBefore = world.cleared[firstHolder] or 0
        world.Remove(first)
        Check((world.cleared[firstHolder] or 0) > clearedBefore, label .. "a tile that is hidden is cleared")
        Equal(core:GetAskedOf(firstHolder), nil, label .. "and nothing is remembered as asked of it")
        local askedBefore = world.TimesAsked(firstHolder)
        world.Fill({ { first, "buy", 1, KNIFE } })
        Equal(world.TimesAsked(firstHolder), askedBefore + 1, label .. "shown again with what it held, it is asked for again")

        -- 7.
        local late = world.Tile()
        local lateHolder = world.holders[late]
        world.Fill({ { late, "buy", 7, nil } })
        Equal(world.TimesAsked(lateHolder), 0, label .. "a tile the game has no link for is not asked for")
        Equal(world.cleared[lateHolder], 1, label .. "and is cleared")
        world.Fill({ { late, "buy", 7, ARROWS } })
        Equal(world.Last(lateHolder).id, ARROWS, label .. "the link there, it is asked for")

        -- 8.
        second:Hide()
        askedBefore = world.TimesAsked(secondHolder)
        feature:Refresh()
        world.client:Tick(3)
        Equal(world.TimesAsked(secondHolder), askedBefore, label .. "a tile that is not on screen is not asked for at a refresh")
        second:Show()
        world.Fill({ { second, "buy", 2, BREAD } })
        Equal(world.TimesAsked(secondHolder), askedBefore + 1, label .. "the shelf's next fill asks for it")

        -- 9.
        local slot = world.Tile()
        world.info[slot] = { tab = "buy", index = 9, id = BREAD, link = world.game.Link(BREAD) }
        world.Send("FrameStyled", "bagslot", slot, "0:1", false)
        world.Send("FrameRemoved", "bagslot", slot, "0:1", false)
        world.client:Tick(3)
        Equal(world.TimesAsked(world.holders[slot]), 0, label .. "another kind's frame is not asked for")
        Equal(world.cleared[world.holders[slot]], nil, label .. "nor cleared")
        local foreign = world.Tile(false)
        world.Fill({ { foreign, "buy", 4, BREAD } })
        local drawnOnForeign = 0
        for _, ask in ipairs(world.asked) do
            if ask.button == foreign or ask.button == world.icons[foreign] then
                drawnOnForeign = drawnOnForeign + 1
            end
        end
        Equal(drawnOnForeign, 0, label .. "a frame Daylight UI attaches nothing to is not drawn on")

        Equal(#world.client.errors, 0, label .. "no error reached the error handler")

        -- 11.
        local bagSlots = core:GetFeature("DaylightUIBagSlots")
        Check(bagSlots ~= nil, label .. "bag slots: the file registers its feature")
        local slotNoted = bagSlots and bagSlots.hookPointsNoted or {}
        for _, point in ipairs({ "DaylightUI.API.For", "DaylightUI.API.For(addon).Paint", "DaylightUI.API.Attach" }) do
            Equal(slotNoted[point] and slotNoted[point].found, 1, label .. "bag slots: the hook point " .. point .. " is noted as found")
        end
        Equal(world.PaintersOf("bagslot"), "CaerdonWardrobe", label .. "bag slots: one painter of the bag slots, under this addon's name")

        -- Daylight UI's own feature, as its Bags module registers it: after the start.
        local LateMixin = {}
        function LateMixin:GetName() return "Daylight UI" end
        function LateMixin:GetDisplayInfo() return {} end
        function LateMixin:GetTooltipData() end
        function LateMixin:Refresh() world.lateRefreshes = world.lateRefreshes + 1 end
        function LateMixin:Init() world.lateInits = (world.lateInits or 0) + 1 end
        core:RegisterFeature(LateMixin)
        local late = core:GetFeature("Daylight UI")

        local bagSlot = world.client:NewFrame("Button")
        bagSlot:SetSize(37, 37)
        local held = { bag = 0, slot = 1, itemID = ARROWS, link = world.game.Link(ARROWS), quality = 1, count = 1 }
        world.AskSlot(late, bagSlot, 1)
        Equal(world.FillSlot(bagSlot, held), 0, label .. "bag slots: a slot that holds an item is not cleared")
        world.client:Tick(3)
        Check(core:GetAskedOf(bagSlot) ~= nil, label .. "bag slots: and what was asked for it stands")
        Equal(world.FillSlot(bagSlot, { bag = 0, slot = 1 }), 1, label .. "bag slots: a slot that empties is cleared")
        Equal(core:GetAskedOf(bagSlot), nil, label .. "bag slots: and nothing is remembered as asked of it")
        -- The slot's record, which the export has for a button that shows nothing too.
        do
            local record = core:GetButtonRecord(bagSlot)
            Check(type(record) == "string" and record:find("^asked for 1 times, last [%d.]+ s ago with item " .. ARROWS .. " by Daylight UI; ") ~= nil,
                label .. "record: what the slot was asked for, how often, and by which window (" .. tostring(record) .. ")")
            Check(type(record) == "string" and record:find(" s ago (Daylight UI said the slot holds nothing); drawn 1 times, last ", 1, true) ~= nil and
                record:find(" as own; a request dropped undrawn never", 1, true) ~= nil,
                label .. "record: why it was last cleared, and what it was drawn as (" .. tostring(record) .. ")")
            Equal(core:GetButtonRecord(world.client:NewFrame("Button")), nil, label .. "record: none for a frame nothing was said of")
            local child = world.client:NewFrame("Frame", nil, bagSlot)
            Equal(core:GetButtonRecord(child), record, label .. "record: found from a part of the button too")
            local bare = world.client:NewFrame("Button")
            core:UpdateButton(bare, nil, late, nil, {})
            local said = core:GetButtonRecord(bare)
            Check(type(said) == "string" and said:find("with nothing by Daylight UI; cleared 1 times, last ", 1, true) ~= nil and
                said:find(" s ago (asked for with nothing to show); drawn never", 1, true) ~= nil,
                label .. "record: a button asked for with nothing says so (" .. tostring(said) .. ")")
        end
        Equal(world.FillSlot(bagSlot, { bag = 0, slot = 1 }), 0,
            label .. "bag slots: an empty slot filled again is not cleared a second time")
        world.AskSlot(late, bagSlot, 1)
        Equal(world.FillSlot(bagSlot, { bag = 0, slot = 1, link = world.game.Link(ARROWS) }), 0,
            label .. "bag slots: an item named by its link alone is an item")
        -- The item leaves before its draw.
        local askedBefore11 = world.TimesAsked(bagSlot)
        world.AskSlot(late, bagSlot, 1)
        Equal(world.FillSlot(bagSlot, { bag = 0, slot = 1 }), 1, label .. "bag slots: emptied again, it is cleared again")
        world.client:Tick(3)
        Equal(core:GetAskedOf(bagSlot), nil, label .. "bag slots: what was asked and not drawn is dropped with it")
        Equal(world.TimesAsked(bagSlot), askedBefore11 + 1, label .. "bag slots: (nothing asked for it since)")
        local unknown = world.client:NewFrame("Button")
        unknown:SetSize(37, 37)
        world.AskSlot(late, unknown, 2)
        Equal(world.FillSlot(unknown, nil), 0, label .. "bag slots: a slot nothing is known of is left alone")

        -- 12.
        world.client:Tick(3)
        local shown = world.client:NewFrame("Button")
        shown:SetSize(37, 37)
        world.AskSlot(late, shown, 11)
        local hiddenBag = world.client:NewFrame("Frame")
        local hiddenSlot = world.client:NewFrame("Button", nil, hiddenBag)
        hiddenSlot:SetSize(37, 37)
        world.AskSlot(late, hiddenSlot, 13)
        world.client:Tick(3)
        world.client:SetFrameShown(hiddenBag, false)
        local shownBefore, hiddenBefore = world.TimesAsked(shown), world.TimesAsked(hiddenSlot)
        local unknownBefore, emptyBefore = world.TimesAsked(unknown), world.TimesAsked(bagSlot)
        core:RefreshItems("scenario")
        world.client:Tick(4)
        Equal(world.TimesAsked(shown), shownBefore + 1, label .. "late feature: a refresh asks again for a button it asked for")
        Equal(world.TimesAsked(unknown), unknownBefore + 1, label .. "late feature: for each of them")
        Equal(world.TimesAsked(bagSlot), emptyBefore, label .. "late feature: not for a slot that was cleared")
        Equal(world.TimesAsked(hiddenSlot), hiddenBefore, label .. "late feature: a button that is not on screen is not asked for")
        world.client:SetFrameShown(hiddenBag, true)
        world.client:Tick(3)
        Equal(world.TimesAsked(hiddenSlot), hiddenBefore + 1, label .. "late feature: and is asked for when it comes on screen")
        Check(world.Last(hiddenSlot).feature == late, label .. "late feature: as that feature's button")
        Equal(world.lateRefreshes, 0, label .. "late feature: its own Refresh() is not called")
        Equal(world.lateInits, nil, label .. "late feature: nor its Init()")
        Equal(#world.client.errors, 0, label .. "bag slots and the late feature: no error")

        -- 13.
        local auctionRows = core:GetFeature("DaylightUIAuction")
        Check(auctionRows ~= nil, label .. "auction: the file registers its feature")
        local rowNoted = auctionRows and auctionRows.hookPointsNoted or {}
        for _, point in ipairs({ "DaylightUI.API.On", "DaylightUI.API.Attach", "DaylightUI.API.GetPart",
            "DaylightUI.API.AuctionItem", "DaylightUI.API 1.31 item frames" }) do
            Equal(rowNoted[point] and rowNoted[point].found, 1, label .. "auction: the hook point " .. point .. " is noted as found")
        end
        Equal(next(world.hookOwners), nil, label .. "auction: nothing of Daylight UI's is hooked for the rows")

        local function AuctionRow(page)
            return world.ItemFrame(28, page)
        end
        local resultKey = { itemID = ARROWS, itemLevel = 16, itemSuffix = 0, battlePetSpeciesID = 0 }
        local result = AuctionRow()
        local resultHolder = world.holders[result]
        local resultUnit = "buy:" .. ARROWS
        world.Shelf("auctionrow", { { result, resultUnit, { page = "buy", itemKey = resultKey, id = ARROWS } } })
        local asked = world.LastOn(result)
        Equal(asked.id, ARROWS, label .. "auction: a search result's row is asked for with its item")
        Check(asked.button == resultHolder, label .. "auction: on the frame Daylight UI attaches to the row")
        Check(asked.feature == auctionRows, label .. "auction: as this feature's button")
        Equal(asked.key, "row-" .. resultUnit, label .. "auction: under the row's unit")
        Check(asked.locationInfo and asked.locationInfo.itemKey and asked.locationInfo.itemKey.itemLevel == 16,
            label .. "auction: with the auction house's key, for its tooltip")
        Equal(asked.item and asked.item.extraData and asked.item.extraData.overrideItemLevel, 16,
            label .. "auction: the item is the Auction feature's for that key (the listing's level beside it)")
        Check((asked.options or {}).relativeFrame == world.icons[result], label .. "auction: placement: over the row's icon")
        Equal((asked.options or {}).statusProminentSize, core:GetSlotStatusSize(28, 28), label .. "auction: placement: sized to the row's icon")
        Equal((asked.options or {}).keepInsideWhenClipped, true, label .. "auction: placement: inside where the row leaves no room")
        Equal((asked.options or {}).slotScale, core:GetSlotScale(28, 28), label .. "auction: placement: the texts sized to the row's icon too")
        Equal((asked.options or {}).clipCutAllowed, 0.1, label .. "auction: placement: a tenth of the icon may be cut off before it moves inside")
        Equal((asked.options or {}).fixedLayout, nil, label .. "auction: placement: by the player's layout")
        Equal((asked.options or {}).overrideStatusPosition, nil, label .. "auction: placement: the icon where the player put it")
        Equal(auctionRows.GetLayoutNote, nil, label .. "auction: the layout editor has nothing to say of the rows")
        local askedItem13, askedLine13 = core:GetAskedOf(result)
        Check(askedItem13 ~= nil and askedItem13 == asked.item, label .. "auction: the Debug Frame finds what was asked of the row from the row itself")
        Check(type(askedLine13) == "string" and askedLine13:find("DaylightUIAuction", 1, true) ~= nil,
            label .. "auction: and by which window")
        local shown = auctionRows:GetDisplayInfo(asked.button, asked.item, auctionRows, asked.locationInfo, asked.options, "own")
        Equal(shown and shown.bindingStatus and shown.bindingStatus.shouldShow, false, label .. "auction: rules: the Auction feature's answer (no binding text)")
        Equal(shown and shown.statusIcon, nil, label .. "auction: rules: and the whole of a draw on the one button")

        world.Shelf("auctionrow", { { result, resultUnit, { page = "buy", itemKey = resultKey, id = ARROWS } } })
        Equal(world.TimesAskedOn(result), 1, label .. "auction: a row filled again as it was asks for nothing")
        local breadUnit = "buy:" .. BREAD
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy", id = BREAD,
            itemKey = { itemID = BREAD, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } } } })
        Equal(world.LastOn(result).id, BREAD, label .. "auction: a row that shows another result is asked for with it")
        Equal(world.LastOn(result).key, "row-" .. breadUnit, label .. "auction: under its unit")
        Check(world.LastOn(result).button == resultHolder, label .. "auction: on the same frame")
        -- The same unit with another listing's level (a refill of the same search).
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy", id = BREAD,
            itemKey = { itemID = BREAD, itemLevel = 12, itemSuffix = 0, battlePetSpeciesID = 0 } } } })
        Equal(world.LastOn(result).item and world.LastOn(result).item.extraData and world.LastOn(result).item.extraData.overrideItemLevel, 12,
            label .. "auction: a row whose listing has another level is asked for with it")
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy", id = BREAD,
            itemKey = { itemID = BREAD, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } } } })
        -- The same unit holding another item (Daylight UI's new occupant of a key), and back.
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy", id = KNIFE,
            itemKey = { itemID = KNIFE, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } } } })
        Equal(world.LastOn(result).id, KNIFE, label .. "auction: a row whose unit holds another item is asked for with it")
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy", id = BREAD,
            itemKey = { itemID = BREAD, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } } } })

        -- A result that names a suffix. The client's link for the key is the item's without
        -- it; on WoW Forever the client also has a real piece of the key's, and the row is
        -- that piece where it is the key's item.
        Equal(world.samplesAsked, nil, label .. "auction: no sample is asked for a key with no suffix")
        world.keyNames = { [301] = "Sold Thing " .. KNIFE, [302] = "Sold Thing " .. KNIFE .. " of the Bear" }
        world.samples = { [301] = KNIFE, [302] = KNIFE, [303] = BREAD }
        local function Suffixed(suffix)
            local row = AuctionRow()
            world.Shelf("auctionrow", { { row, "buy:" .. KNIFE .. ":" .. suffix, { page = "buy", id = KNIFE,
                itemKey = { itemID = KNIFE, itemLevel = 5, itemSuffix = suffix, battlePetSpeciesID = 0 } } } }, "suffixed" .. suffix)
            local item = world.LastOn(row).item
            return item, item and item.extraData or {}
        end
        local equipment = world.env.CaerdonEquipment
        local ownItem, ownExtra = Suffixed(301)
        Equal(ownExtra.keySuffix, 301, label .. "auction: a suffixed result: the key's suffix goes beside the item")
        Equal(ownExtra.overrideItemLevel, 5, label .. "auction: a suffixed result: and the listing's level")
        if flavor == "forever" then
            Check(world.SampleLink(KNIFE) ~= world.game.Link(KNIFE), label .. "(the scenario's sample link is a text of its own)")
            Equal(ownItem and ownItem:GetItemLink(), world.SampleLink(KNIFE), label .. "auction: a suffixed result is the real piece the client has for its key")
            Equal(equipment:IsKnownByItsOwnLink(ownItem), true, label .. "auction: which is the row's own piece: its name is the key's")
            local otherName = Suffixed(302)
            Equal(equipment:IsKnownByItsOwnLink(otherName), false, label .. "auction: a sample of another name is not the row's own piece")
            local otherItem = Suffixed(303)
            Check(otherItem and otherItem:GetItemID() == KNIFE and otherItem:GetItemLink() ~= world.SampleLink(BREAD),
                label .. "auction: a sample that is another item is not used")
            local noSample = Suffixed(304)
            Check(noSample and noSample:GetItemID() == KNIFE, label .. "auction: with no sample the row is the item of its key, as before")
            Equal(equipment:IsKnownByItsOwnLink(noSample), false, label .. "auction: and not known by its own link")
        else
            Equal(world.samplesAsked, nil, label .. "auction: a client without the call is not asked")
            Equal(equipment:IsKnownByItsOwnLink((Suffixed(302))), false, label .. "auction: a result named with a suffix is known by the key's link there, as before")
            Equal(world.samplesAsked, nil, label .. "auction: (and still nothing asked)")
        end

        -- My auctions: the key and the auction's ID.
        local mine = AuctionRow()
        world.Shelf("auctionrow", { { mine, "mine:77", { page = "mine", auctionID = 77, id = KNIFE,
            itemKey = { itemID = KNIFE, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } } } }, "mine")
        Equal(world.LastOn(mine).id, KNIFE, label .. "auction: a row of the toon's own auctions is asked for with its item")
        Equal(world.LastOn(mine).key, "row-mine:77", label .. "auction: under its unit")

        -- A row the API has no item for, another kind's frame with an item's info, a frame that
        -- is not Daylight UI's.
        local noItem, otherKind, foreign = AuctionRow(), AuctionRow(), world.ItemFrame(28, nil, false)
        world.Shelf("auctionrow", { { noItem, "buy:0", { page = "buy" } }, { foreign, "buy:1", { page = "buy", id = ARROWS } } }, "others")
        world.itemInfo[otherKind] = { page = "buy", id = ARROWS }
        world.Send("FrameStyled", "shoptile", otherKind, "buy:1", false)
        world.client:Tick(3)
        Equal(world.TimesAskedOn(noItem) + world.TimesAskedOn(otherKind) + world.TimesAskedOn(foreign), 0,
            label .. "auction: a row with no item, another kind's frame and one Daylight UI attaches nothing to are not asked for")
        -- A row that showed an item and has none now, and a row that is let go.
        local clearedBefore13 = world.cleared[resultHolder] or 0
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy" } } })
        Equal(core:GetAskedOf(result), nil, label .. "auction: a row that shows no item any more is cleared")
        Equal((world.cleared[resultHolder] or 0) - clearedBefore13, 1, label .. "auction: what was drawn on it with it")
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy", id = BREAD,
            itemKey = { itemID = BREAD, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } } } })
        Equal(world.LastOn(result).id, BREAD, label .. "auction: with its item again, it is asked for again")
        local mineHolder = world.holders[mine]
        world.Shelf("auctionrow", {}, "mine")
        Equal(core:GetAskedOf(mineHolder), nil, label .. "auction: a row that is let go is cleared")
        Equal(#world.client.errors, 0, label .. "auction: no error")

        -- 14.
        local page = world.client:NewFrame("Frame")
        local hiddenRow = AuctionRow(page)
        world.Shelf("auctionrow", { { hiddenRow, "buy:" .. ARROWS, { page = "buy", id = ARROWS } } }, "hidden")
        world.client:SetFrameShown(page, false)
        local resultBefore, hiddenRowBefore = world.TimesAskedOn(result), world.TimesAskedOn(hiddenRow)
        auctionRows:Refresh()
        world.client:Tick(3)
        Equal(world.TimesAskedOn(result), resultBefore + 1, label .. "auction: a refresh asks again for a row on screen")
        Equal(world.LastOn(result).id, BREAD, label .. "auction: with what it shows")
        Equal(world.TimesAskedOn(hiddenRow), hiddenRowBefore, label .. "auction: a row that is not on screen is not asked for")
        world.client:SetFrameShown(page, true)
        world.client:Tick(3)
        Equal(world.TimesAskedOn(hiddenRow), hiddenRowBefore + 1, label .. "auction: and is asked for when its page comes back")
        world.Shelf("auctionrow", { { result, breadUnit, { page = "buy", id = BREAD,
            itemKey = { itemID = BREAD, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } } } })
        Equal(world.TimesAskedOn(result), resultBefore + 1, label .. "auction: the fill after a refresh's ask asks for nothing")
        Equal(#world.client.errors, 0, label .. "auction: no error at a refresh")

        -- 16.
        local mail = core:GetFeature("DaylightUIMail")
        Check(mail ~= nil, label .. "mail: the file registers its feature")
        local mailNoted = mail and mail.hookPointsNoted or {}
        local declared = mail and mail.integration and mail.integration.hookPoints or {}
        Equal(#declared, 4, label .. "mail: four hook points are declared")
        for _, point in ipairs(declared) do
            Equal(mailNoted[point] and mailNoted[point].found, 1, label .. "mail: the hook point " .. point .. " is noted as found")
        end
        local gameMail = core:GetFeature("Mail")
        Check(mail:GetDisplayRules() ~= nil and mail:GetDisplayRules() == gameMail:GetDisplayRules(),
            label .. "mail: rules: the Mail feature's display rules")
        Equal(mail:GetStatusRules(), gameMail:GetStatusRules(), label .. "mail: rules: and its status rules")

        -- 17. Three letters: arrows and a knife with an empty place between, nothing, bread.
        -- Daylight UI hands over the open letter's items by their places in the letter.
        world.mailbox = { { [1] = { ARROWS, 20 }, [3] = { KNIFE } }, {}, { [2] = { BREAD } } }
        local letterPage = world.client:NewFrame("Frame")
        local firstTile, secondTile = world.ItemFrame(34, letterPage), world.ItemFrame(34, letterPage)
        local function OpenLetter(entries)
            world.Shelf("mailitem", entries)
        end
        OpenLetter({ { firstTile, "1:1" }, { secondTile, "1:3" } })
        local onFirst, onSecond = world.LastOn(firstTile), world.LastOn(secondTile)
        Equal(onFirst.id, ARROWS, label .. "mail: a letter's tile is asked for with its attachment")
        Check(onFirst.button == world.holders[firstTile], label .. "mail: on the frame Daylight UI attaches to the tile")
        Check(onFirst.feature == mail, label .. "mail: as this feature's button")
        Equal(onFirst.key, "open-1-1", label .. "mail: under the letter and the attachment's place")
        Equal(onFirst.item and onFirst.item.extraData and onFirst.item.extraData.ownCopy, true,
            label .. "mail: as a copy the toon holds")
        Equal(onSecond.id, KNIFE, label .. "mail: each tile by its own place in the letter")
        Equal(onSecond.key, "open-1-3", label .. "mail: under that attachment's place")
        Check((onFirst.options or {}).relativeFrame == world.icons[firstTile], label .. "mail: placement: over the tile's icon")
        Equal((onFirst.options or {}).statusProminentSize, core:GetSlotStatusSize(34, 34), label .. "mail: placement: sized to the tile's icon")
        Equal((onFirst.options or {}).keepInsideWhenClipped, true, label .. "mail: placement: inside where the letter leaves no room")
        Equal((onFirst.options or {}).fixedLayout, nil, label .. "mail: placement: a tile follows the player's layout")
        Equal((onFirst.options or {}).slotScale, core:GetSlotScale(34, 34), label .. "mail: placement: the texts sized to the tile's icon too")
        Equal((onFirst.options or {}).clipCutAllowed, 0.1, label .. "mail: placement: a tenth of the icon may be cut off before it moves inside")
        Equal((onFirst.options or {}).hasCount, true, label .. "mail: placement: a stack has a count")
        Equal((onSecond.options or {}).hasCount, false, label .. "mail: placement: one of an item has none")
        local tooltipsBefore = #world.tooltipsAsked
        mail:GetTooltipData(nil, onSecond.locationInfo)
        Equal(world.tooltipsAsked[tooltipsBefore + 1], "inbox:1:3", label .. "mail: the tooltip of a tile's copy is the game's for the letter and the place")
        Check(core:GetAskedOf(firstTile) ~= nil and core:GetAskedOf(firstTile) == onFirst.item,
            label .. "mail: the Debug Frame finds what was asked of the tile from the tile itself")

        OpenLetter({ { firstTile, "1:1" }, { secondTile, "1:3" } })
        Equal(world.TimesAskedOn(firstTile) + world.TimesAskedOn(secondTile), 2, label .. "mail: a letter filled again as it was asks for nothing")
        -- The arrows are taken: the knife moves to the first tile, the second is let go.
        world.mailbox[1][1] = nil
        local secondHolder17 = world.holders[secondTile]
        local clearedBefore17 = world.cleared[secondHolder17] or 0
        OpenLetter({ { firstTile, "1:3" } })
        Equal(world.LastOn(firstTile).id, KNIFE, label .. "mail: a tile that holds another attachment is asked for with it")
        Equal(world.LastOn(firstTile).key, "open-1-3", label .. "mail: under its place in the letter")
        Check(world.LastOn(firstTile).button == onFirst.button, label .. "mail: on the same frame")
        Check((world.cleared[secondHolder17] or 0) > clearedBefore17, label .. "mail: a tile that is let go is cleared")
        Equal(core:GetAskedOf(secondTile), nil, label .. "mail: and nothing is remembered as asked of it")
        OpenLetter({ { firstTile, "3:2" } })
        Equal(world.LastOn(firstTile).id, BREAD, label .. "mail: another letter open, the tile is asked for with its attachment")
        Equal(world.LastOn(firstTile).key, "open-3-2", label .. "mail: under that letter")
        -- A place the game has nothing at (an attachment just taken), and a unit that is no place.
        local askedBefore17 = world.TimesAskedOn(firstTile)
        OpenLetter({ { firstTile, "3:5" } })
        Equal(world.TimesAskedOn(firstTile), askedBefore17, label .. "mail: a tile whose place holds nothing in the game is not asked for")
        Equal(core:GetAskedOf(firstTile), nil, label .. "mail: and is cleared")
        OpenLetter({ { firstTile, "a word" } })
        Equal(world.TimesAskedOn(firstTile), askedBefore17, label .. "mail: a unit that is no place is not asked for")
        OpenLetter({ { firstTile, "3:2" } })
        Equal(world.TimesAskedOn(firstTile), askedBefore17 + 1, label .. "mail: at its place again, it is asked for")
        OpenLetter({})
        Equal(core:GetAskedOf(firstTile), nil, label .. "mail: no letter open, the tile is cleared")
        Equal(#world.client.errors, 0, label .. "mail: no error at a letter")

        -- 18. A line of the list for each letter that holds an item, by the letter's index.
        local listPage = world.client:NewFrame("Frame")
        local firstLine, secondLine = world.ItemFrame(28, listPage), world.ItemFrame(28, listPage)
        local function List(entries)
            world.Shelf("mailrow", entries)
        end
        List({ { firstLine, 1 }, { secondLine, 3 } })
        local onLine = world.LastOn(firstLine)
        Equal(onLine.id, KNIFE, label .. "mail: a letter's line is asked for with the letter's first item")
        Check(onLine.button == world.holders[firstLine], label .. "mail: on the frame Daylight UI attaches to the line")
        Equal(onLine.key, "inbox-1", label .. "mail: under the letter's place in the inbox")
        Equal(onLine.item and onLine.item.extraData and onLine.item.extraData.ownCopy, true, label .. "mail: a line's item is a copy the toon holds")
        Check((onLine.options or {}).relativeFrame == world.icons[firstLine], label .. "mail: placement: over the line's icon")
        Equal((onLine.options or {}).statusProminentSize, core:GetSlotStatusSize(28, 28), label .. "mail: placement: a line's icon is sized to the line's")
        Equal((onLine.options or {}).slotScale, core:GetSlotScale(28, 28), label .. "mail: placement: the texts sized to it too")
        Equal((onLine.options or {}).fixedLayout, nil, label .. "mail: placement: by the player's layout")
        Equal((onLine.options or {}).keepInsideWhenClipped, true, label .. "mail: placement: inside where the list leaves no room")
        Equal(world.LastOn(secondLine).id, BREAD, label .. "mail: each line by its own letter")
        Equal(world.LastOn(secondLine).key, "inbox-3", label .. "mail: under that letter's place")
        tooltipsBefore = #world.tooltipsAsked
        mail:GetTooltipData(nil, world.LastOn(secondLine).locationInfo)
        Equal(world.tooltipsAsked[tooltipsBefore + 1], "inbox:3:nil", label .. "mail: a line's tooltip is the game's for the letter's first item")
        Check(core:GetAskedOf(secondLine) == world.LastOn(secondLine).item, label .. "mail: the Debug Frame finds what was asked of the line")
        local linesAsked = world.TimesAskedOn(firstLine) + world.TimesAskedOn(secondLine)
        List({ { firstLine, 1 }, { secondLine, 3 } })
        Equal(world.TimesAskedOn(firstLine) + world.TimesAskedOn(secondLine), linesAsked, label .. "mail: a list filled again as it was asks for nothing")
        -- A letter the game says holds nothing: its line is cleared.
        List({ { firstLine, 2 }, { secondLine, 3 } })
        Equal(core:GetAskedOf(firstLine), nil, label .. "mail: a line that shows a letter with no item is cleared")
        -- The letter with nothing is deleted: the bread's moves up in the inbox, and Daylight UI
        -- hands its line over with the new index.
        world.mailbox = { { [3] = { KNIFE } }, { [2] = { BREAD } } }
        List({ { firstLine, 1 }, { secondLine, 2 } })
        Equal(world.LastOn(secondLine).key, "inbox-2", label .. "mail: a letter that has moved up is asked for at its new place")
        Equal(world.LastOn(firstLine).id, KNIFE, label .. "mail: and the line above it with its own letter again")
        Equal(mail.GetLayoutNote, nil, label .. "mail: the layout editor has nothing to say of the mailbox")
        Equal(#world.client.errors, 0, label .. "mail: no error at the list")

        -- 19.
        world.sending = { [1] = { ARROWS, 5 }, [4] = { BREAD } }
        local sendPage = world.client:NewFrame("Frame")
        local sendFirst, sendSecond = world.ItemFrame(34, sendPage), world.ItemFrame(34, sendPage)
        local function Sending(entries)
            world.Shelf("senditem", entries)
        end
        Sending({ { sendFirst, 1 }, { sendSecond, 4 } })
        Equal(world.LastOn(sendFirst).id, ARROWS, label .. "mail: a tile of the Send page is asked for with the item attached")
        Equal(world.LastOn(sendFirst).key, "send-1", label .. "mail: under its slot")
        Equal((world.LastOn(sendFirst).options or {}).hasCount, true, label .. "mail: with its count")
        Equal(world.LastOn(sendSecond).id, BREAD, label .. "mail: each tile by its own slot")
        Equal(world.LastOn(sendSecond).key, "send-4", label .. "mail: under that slot")
        Equal((world.LastOn(sendSecond).options or {}).hasCount, false, label .. "mail: one of an item has no count")
        Equal(world.LastOn(sendSecond).item and world.LastOn(sendSecond).item.extraData.ownCopy, true, label .. "mail: an item being sent is a copy the toon holds")
        tooltipsBefore = #world.tooltipsAsked
        mail:GetTooltipData(nil, world.LastOn(sendSecond).locationInfo)
        Equal(world.tooltipsAsked[tooltipsBefore + 1], "send:4", label .. "mail: its tooltip is the game's for the slot")
        Sending({ { sendFirst, 1 }, { sendSecond, 4 } })
        Equal(world.TimesAskedOn(sendFirst) + world.TimesAskedOn(sendSecond), 2, label .. "mail: a Send page filled again as it was asks for nothing")
        -- The arrows are taken back: the bread is on the first tile, the second is let go.
        world.sending[1] = nil
        Sending({ { sendFirst, 4 } })
        Equal(world.LastOn(sendFirst).id, BREAD, label .. "mail: a tile that holds another item is asked for with it")
        Equal(core:GetAskedOf(sendSecond), nil, label .. "mail: the tile that is let go is cleared")
        Equal(#world.client.errors, 0, label .. "mail: no error at the Send page")

        -- 20. The default refresh: what the feature asked for is asked for again by the core.
        OpenLetter({ { firstTile, "2:2" } })
        Equal(world.LastOn(firstTile).id, BREAD, label .. "mail: (the bread's letter is open)")
        world.client:SetFrameShown(sendPage, false)
        local tileBefore, lineBefore, sendBefore = world.TimesAskedOn(firstTile), world.TimesAskedOn(secondLine), world.TimesAskedOn(sendFirst)
        mail:Refresh()
        world.client:Tick(3)
        Equal(world.TimesAskedOn(firstTile), tileBefore + 1, label .. "mail: a refresh asks again for a tile on screen")
        Equal(world.TimesAskedOn(secondLine), lineBefore + 1, label .. "mail: and for a line")
        Equal(world.LastOn(firstTile).id, BREAD, label .. "mail: with what it shows")
        Equal(world.TimesAskedOn(sendFirst), sendBefore, label .. "mail: a tile that is not on screen is not asked for")
        world.client:SetFrameShown(sendPage, true)
        world.client:Tick(3)
        Equal(world.TimesAskedOn(sendFirst), sendBefore + 1, label .. "mail: and is asked for when its page comes back")
        OpenLetter({ { firstTile, "2:2" } })
        Equal(world.TimesAskedOn(firstTile), tileBefore + 1, label .. "mail: the fill after a refresh asks for nothing")
        Equal(#world.client.errors, 0, label .. "mail: no error at a refresh")

        -- 21. A Daylight UI older than 1.31 hands none of these frames over: noted, nothing
        -- listened for, and the vendor's tiles and the recipes' lines are attached all the same.
        local older = Start(flavor, "an older API")
        for _, name in ipairs({ "DaylightUIAuction", "DaylightUIMail", "DaylightUIQuests", "DaylightUICraft" }) do
            local noted = older.core:GetFeature(name).hookPointsNoted or {}
            Equal(noted["DaylightUI.API 1.31 item frames"] and noted["DaylightUI.API 1.31 item frames"].missing, 1,
                label .. "an older API: " .. name .. " notes the item frames as missing")
        end
        Equal(older.Listening("FrameStyled"), 2, label .. "an older API: only the vendor's tiles and the recipes' lines are listened for")
        local olderLetter = older.ItemFrame(34)
        older.mailbox = { { [1] = { ARROWS } } }
        older.Send("FrameStyled", "mailitem", olderLetter, "1:1", false)
        older.client:Tick(3)
        Equal(older.TimesAskedOn(olderLetter), 0, label .. "an older API: nothing of the mailbox is asked for")
        Equal(#older.client.errors, 0, label .. "an older API: no error")

        -- 22.
        local quests = core:GetFeature("DaylightUIQuests")
        Check(quests ~= nil, label .. "quests: the file registers its feature")
        local questNoted = quests and quests.hookPointsNoted or {}
        for _, point in ipairs({ "DaylightUI.API.On", "DaylightUI.API.Attach", "DaylightUI.API.GetPart",
            "DaylightUI.API.QuestItem", "DaylightUI.API 1.31 item frames" }) do
            Equal(questNoted[point] and questNoted[point].found, 1, label .. "quests: the hook point " .. point .. " is noted as found")
        end
        local questLog = core:GetFeature("QuestLog")
        Check(quests:GetDisplayRules() ~= nil and quests:GetDisplayRules() == questLog:GetDisplayRules(),
            label .. "quests: rules: the QuestLog feature's display rules")
        Equal(quests:GetStatusRules(), questLog:GetStatusRules(), label .. "quests: rules: and its status rules")

        local questPage = world.client:NewFrame("Frame")
        local reward = world.ItemFrame(34, questPage)
        local function QuestTile(tile, questID, list, index, id, isPreview)
            world.Shelf("questitem", { { tile, string.format("%d:%s:%d", questID, list, index), { questID = questID, type = list,
                index = index, link = id and world.game.Link(id) or nil }, isPreview } }, tostring(tile))
        end
        -- The quest journal: no NPC has the quest open.
        QuestTile(reward, 601, "reward", 1, KNIFE)
        local onReward = world.LastOn(reward)
        Equal(onReward.id, KNIFE, label .. "quests: a quest's item is asked for with its link")
        Check(onReward.button == world.holders[reward], label .. "quests: on the frame Daylight UI attaches to the tile")
        Check(onReward.feature == quests, label .. "quests: as this feature's button")
        Equal(onReward.key, "quest-601:reward:1", label .. "quests: under the quest and the item's place among its rewards")
        Check((onReward.options or {}).relativeFrame == world.icons[reward], label .. "quests: placement: over the tile's icon")
        Equal((onReward.options or {}).statusProminentSize, core:GetSlotStatusSize(34, 34), label .. "quests: placement: sized to the tile's icon")
        Equal((onReward.options or {}).keepInsideWhenClipped, true, label .. "quests: placement: inside where the page leaves no room")
        Equal((onReward.options or {}).fixedLayout, nil, label .. "quests: placement: a tile follows the player's layout")
        Equal((onReward.options or {}).slotScale, core:GetSlotScale(34, 34), label .. "quests: placement: the texts sized to the tile's icon too")
        Equal((onReward.options or {}).hasCount, false, label .. "quests: placement: one of an item has no count")
        Equal(world.questCountsAsked[#world.questCountsAsked], "log 601:reward:1", label .. "quests: the count is the quest log's where no NPC has the quest open")
        Check(core:GetAskedOf(reward) ~= nil and core:GetAskedOf(reward) == onReward.item,
            label .. "quests: the Debug Frame finds what was asked of the tile from the tile itself")
        Equal(quests:GetTooltipData(onReward.item, onReward.locationInfo), nil, label .. "quests: the tooltip is the link's")
        QuestTile(reward, 601, "reward", 1, KNIFE)
        Equal(world.TimesAskedOn(reward), 1, label .. "quests: a tile filled again as it was asks for nothing")
        world.questCounts["601:choice:2"] = 5
        QuestTile(reward, 601, "choice", 2, BREAD)
        Equal(world.LastOn(reward).id, BREAD, label .. "quests: a tile that holds another item is asked for with it")
        Equal(world.questCountsAsked[#world.questCountsAsked], "log 601:choice:2", label .. "quests: a choice's count is the quest log's for the choices")
        Equal((world.LastOn(reward).options or {}).hasCount, true, label .. "quests: placement: a stack has a count")
        Check(world.LastOn(reward).button == onReward.button, label .. "quests: on the same frame")
        -- The NPC window: an NPC has the quest open, and its word is the count.
        world.npcQuest = 602
        world.questCounts["602:required:1"] = 4
        QuestTile(reward, 602, "required", 1, BREAD)
        Equal(world.questCountsAsked[#world.questCountsAsked], "npc 602:required:1", label .. "quests: the count is the NPC's while it has the quest open")
        Equal((world.LastOn(reward).options or {}).hasCount, true, label .. "quests: what a quest asks for has its count")
        world.questCounts["602:required:1"] = 1
        local countBefore = world.TimesAskedOn(reward)
        QuestTile(reward, 602, "required", 1, BREAD)
        Equal(world.TimesAskedOn(reward), countBefore + 1, label .. "quests: a tile that lost its count is asked for again")
        Equal((world.LastOn(reward).options or {}).hasCount, false, label .. "quests: without the count")
        world.npcQuest = nil
        -- A link that is no item's, and none yet; then there is one.
        local rewardAsked = world.TimesAskedOn(reward)
        world.Shelf("questitem", { { reward, "602:reward:1", { questID = 602, type = "reward", index = 1,
            link = "|cff71d5ff|Hspell:2061:0|h[A Spell]|h|r" } } }, tostring(reward))
        Equal(world.TimesAskedOn(reward), rewardAsked, label .. "quests: a tile whose link is no item's is not asked for")
        Equal(core:GetAskedOf(reward), nil, label .. "quests: and what was on it is cleared")
        local late22 = world.ItemFrame(34, questPage)
        QuestTile(late22, 603, "reward", 1, nil)
        Equal(world.TimesAskedOn(late22), 0, label .. "quests: a tile the game has no link for yet is not asked for")
        QuestTile(late22, 603, "reward", 1, ARROWS)
        Equal(world.LastOn(late22).id, ARROWS, label .. "quests: the link there, it is asked for")
        -- The sample talk of Daylight UI's options: a preview, which no quest of the game's is.
        local sampleTile = world.ItemFrame(34)
        local askedCounts = #world.questCountsAsked
        QuestTile(sampleTile, 1, "reward", 1, KNIFE, true)
        Equal(world.LastOn(sampleTile).id, KNIFE, label .. "quests: a sample's tile is asked for with its link")
        Equal(world.LastOn(sampleTile).key, "quest-sample-1:reward:1", label .. "quests: under a place of the sample's")
        Equal(#world.questCountsAsked, askedCounts, label .. "quests: and the game is not asked for a count of the sample's")
        local lateBefore = world.TimesAskedOn(late22)
        quests:Refresh()
        world.client:Tick(3)
        Equal(world.TimesAskedOn(late22), lateBefore + 1, label .. "quests: a refresh asks again for a tile on screen")
        QuestTile(late22, 603, "reward", 1, ARROWS)
        Equal(world.TimesAskedOn(late22), lateBefore + 1, label .. "quests: the fill after a refresh asks for nothing")
        local lateHolder = world.holders[late22]
        world.Shelf("questitem", {}, tostring(late22))
        Equal(core:GetAskedOf(lateHolder), nil, label .. "quests: a tile that is let go is cleared")
        Equal(#world.client.errors, 0, label .. "quests: no error")

        -- 23.
        local rolls = core:GetFeature("DaylightUIRolls")
        Check(rolls ~= nil, label .. "rolls: the file registers its feature")
        local rollNoted = rolls and rolls.hookPointsNoted or {}
        for _, point in ipairs({ "DaylightUI.API.For", "DaylightUI.API.For(addon).Paint", "DaylightUI.API.On", "DaylightUI.API.Attach" }) do
            Equal(rollNoted[point] and rollNoted[point].found, 1, label .. "rolls: the hook point " .. point .. " is noted as found")
        end
        Equal(world.PaintersOf("rollcard"), "CaerdonWardrobe", label .. "rolls: one painter of the roll cards, under this addon's name")
        local groupLoot = core:GetFeature("GroupLoot")
        Check(rolls:GetDisplayRules() ~= nil and rolls:GetDisplayRules() == groupLoot:GetDisplayRules(),
            label .. "rolls: rules: the GroupLoot feature's display rules")

        local card = world.Tile()
        local cardHolder = world.holders[card]
        world.PaintCard(card, { rollID = 7, link = world.game.Link(KNIFE), done = false, sample = false })
        local onCard = world.Last(cardHolder)
        Equal(onCard.id, KNIFE, label .. "rolls: a card is asked for with the item rolled for")
        Check(onCard.feature == rolls, label .. "rolls: as this feature's button")
        Equal(world.TimesAsked(card), 0, label .. "rolls: on the frame Daylight UI attaches, not on the card itself")
        Equal(onCard.key, "roll-7", label .. "rolls: under the roll's id")
        Check((onCard.options or {}).relativeFrame == world.icons[card], label .. "rolls: placement: over the card's icon")
        Equal((onCard.options or {}).statusProminentSize, core:GetSlotStatusSize(30, 30), label .. "rolls: placement: sized to that icon")
        Equal((onCard.options or {}).slotScale, core:GetSlotScale(30, 30), label .. "rolls: placement: the texts sized to it too")
        Check(core:GetAskedOf(card) ~= nil and core:GetAskedOf(card) == onCard.item,
            label .. "rolls: the Debug Frame finds what was asked of the card from the frame its icon is on")
        local tooltipsBefore23 = #world.tooltipsAsked
        rolls:GetTooltipData(nil, onCard.locationInfo)
        Equal(world.tooltipsAsked[tooltipsBefore23 + 1], "roll:7", label .. "rolls: the tooltip of a roll of the game's is the game's for it")
        -- A pick, a roll: the card is painted again as it was.
        world.PaintCard(card, { rollID = 7, link = world.game.Link(KNIFE), done = false, sample = false })
        Equal(world.TimesAsked(cardHolder), 1, label .. "rolls: a card painted again as it was asks for nothing")
        world.PaintCard(card, { rollID = 7, link = world.game.Link(KNIFE), done = true, sample = false })
        Equal(world.TimesAsked(cardHolder), 2, label .. "rolls: a roll that is over is asked for again")
        Equal(rolls:GetTooltipData(nil, world.Last(cardHolder).locationInfo), nil, label .. "rolls: and its tooltip is the link's")
        Equal(#world.tooltipsAsked, tooltipsBefore23 + 1, label .. "rolls: (the game was not asked for it)")
        world.PaintCard(card, { rollID = 8, link = world.game.Link(BREAD), done = false, sample = false })
        Equal(world.Last(cardHolder).id, BREAD, label .. "rolls: the next roll on a card is asked for with its item")
        Equal(world.Last(cardHolder).key, "roll-8", label .. "rolls: under its own id")
        world.Send("FrameRemoved", "bagslot", card, "0:1", false)
        world.client:Tick(3)
        Check(core:GetAskedOf(cardHolder) ~= nil, label .. "rolls: another kind's frame leaving clears nothing")
        local cardCleared = world.cleared[cardHolder] or 0
        world.Send("FrameRemoved", "rollcard", card, 8, false)
        world.client:Tick(3)
        Equal(core:GetAskedOf(cardHolder), nil, label .. "rolls: a card whose roll has left is cleared")
        Equal((world.cleared[cardHolder] or 0) - cardCleared, 1, label .. "rolls: what was drawn on it with it")
        world.PaintCard(card, { rollID = 8, link = world.game.Link(BREAD), done = false, sample = false })
        Equal(world.TimesAsked(cardHolder), 4, label .. "rolls: shown again with the roll it had, it is asked for again")
        world.PaintCard(card, nil)
        Equal(core:GetAskedOf(cardHolder), nil, label .. "rolls: a card nothing is said of is cleared")
        local sampleCard = world.Tile()
        world.PaintCard(sampleCard, { rollID = -1, link = world.game.Link(ARROWS), done = false, sample = true })
        Equal(world.Last(world.holders[sampleCard]).id, ARROWS, label .. "rolls: a sample card is asked for with its item")
        Equal(world.Last(world.holders[sampleCard]).locationInfo.isGameRoll, false, label .. "rolls: as no roll of the game's")
        local rebuilt = world.Tile()
        world.PaintCard(rebuilt, { rollID = -4, link = world.game.Link(ARROWS), done = false, sample = false })
        Equal(world.Last(world.holders[rebuilt]).locationInfo.isGameRoll, false, label .. "rolls: nor is one with no id of the game's")
        local foreignCard = world.Tile(false)
        world.PaintCard(foreignCard, { rollID = 9, link = world.game.Link(KNIFE), done = false, sample = false })
        Equal(world.TimesAsked(foreignCard) + world.TimesAsked(world.icons[foreignCard]), 0,
            label .. "rolls: a frame Daylight UI attaches nothing to is not drawn on")
        Equal(#world.client.errors, 0, label .. "rolls: no error")

        -- 24.
        local craft = core:GetFeature("DaylightUICraft")
        Check(craft ~= nil, label .. "craft: the file registers its feature")
        local craftNoted = craft and craft.hookPointsNoted or {}
        local craftDeclared = craft and craft.integration and craft.integration.hookPoints or {}
        Equal(#craftDeclared, 4, label .. "craft: four hook points are declared")
        for _, point in ipairs(craftDeclared) do
            Equal(craftNoted[point] and craftNoted[point].found, 1, label .. "craft: the hook point " .. point .. " is noted as found")
        end
        local tradeSkill = core:GetFeature("TradeSkill")
        Check(craft:GetDisplayRules() ~= nil and craft:GetDisplayRules() == tradeSkill:GetDisplayRules(),
            label .. "craft: rules: the TradeSkill feature's display rules")

        world.recipes = { [501] = { recipeID = 501, hyperlink = world.game.Link(KNIFE) },
            [502] = { recipeID = 502, hyperlink = world.game.Link(BREAD) }, [503] = { recipeID = 503 } }
        local recipeLine = world.Tile()
        local recipeHolder = world.holders[recipeLine]
        world.Send("FrameStyled", "craftrow", recipeLine, 501, false)
        world.client:Tick(3)
        local onRecipe = world.Last(recipeHolder)
        Equal(onRecipe.id, KNIFE, label .. "craft: a line of the list is asked for with what its recipe makes")
        Check(onRecipe.feature == craft, label .. "craft: as this feature's button")
        Equal(world.TimesAsked(recipeLine), 0, label .. "craft: on the frame Daylight UI attaches, not on the line itself")
        Equal(onRecipe.key, "recipe501", label .. "craft: under the recipe's ID")
        Equal(onRecipe.locationInfo and onRecipe.locationInfo.selectedRecipeID, 501, label .. "craft: with the recipe beside it")
        Check((onRecipe.options or {}).relativeFrame == world.icons[recipeLine], label .. "craft: placement: over the line's icon")
        Equal((onRecipe.options or {}).statusProminentSize, core:GetSlotStatusSize(30, 30), label .. "craft: placement: sized to that icon")
        Equal((onRecipe.options or {}).slotScale, core:GetSlotScale(30, 30), label .. "craft: placement: the texts sized to it too")
        Equal((onRecipe.options or {}).clipCutAllowed, 0.1, label .. "craft: placement: a tenth of the icon may be cut off before it moves inside")
        Equal((onRecipe.options or {}).fixedLayout, nil, label .. "craft: placement: by the player's layout")
        Equal((onRecipe.options or {}).keepInsideWhenClipped, true, label .. "craft: placement: inside where the list leaves no room")
        Check(core:GetAskedOf(recipeLine) ~= nil and core:GetAskedOf(recipeLine) == onRecipe.item,
            label .. "craft: the Debug Frame finds what was asked of the line from the line itself")
        world.Send("FrameStyled", "craftrow", recipeLine, 501, false)
        world.client:Tick(3)
        Equal(world.TimesAsked(recipeHolder), 1, label .. "craft: a list filled again as it was asks for nothing")
        world.Send("FrameStyled", "craftrow", recipeLine, 502, false)
        world.client:Tick(3)
        Equal(world.Last(recipeHolder).id, BREAD, label .. "craft: a line that shows another recipe is asked for with what that makes")
        Equal(world.Last(recipeHolder).key, "recipe502", label .. "craft: under that recipe's ID")
        world.Send("FrameStyled", "craftrow", recipeLine, 503, false)
        world.client:Tick(3)
        Equal(core:GetAskedOf(recipeHolder), nil, label .. "craft: a line whose recipe names nothing made is cleared")
        world.Send("FrameStyled", "craftrow", recipeLine, 501, false)
        world.client:Tick(3)
        local recipeCleared = world.cleared[recipeHolder] or 0
        world.Send("FrameRemoved", "rollcard", recipeLine, 501, false)
        world.client:Tick(3)
        Check(core:GetAskedOf(recipeHolder) ~= nil, label .. "craft: another kind's frame leaving clears nothing")
        world.Send("FrameRemoved", "craftrow", recipeLine, 501, false)
        world.client:Tick(3)
        Equal(core:GetAskedOf(recipeHolder), nil, label .. "craft: a line that is hidden is cleared")
        Equal((world.cleared[recipeHolder] or 0) - recipeCleared, 1, label .. "craft: what was drawn on it with it")
        local askedBeforeShown = world.TimesAsked(recipeHolder)
        world.Send("FrameStyled", "craftrow", recipeLine, 501, false)
        world.client:Tick(3)
        Equal(world.TimesAsked(recipeHolder), askedBeforeShown + 1, label .. "craft: shown again with the recipe it had, it is asked for again")
        local askedAsRecipe = world.TimesAsked(recipeHolder)
        world.Send("FrameStyled", "bagslot", recipeLine, 502, false)
        world.client:Tick(3)
        Equal(world.TimesAsked(recipeHolder), askedAsRecipe, label .. "craft: another kind's frame is not asked for")

        -- The recipe that is picked: its result's line ("craftresult"), by the recipe's ID.
        local resultLine = world.ItemFrame(28)
        local resultHolder = world.holders[resultLine]
        local function Picked(recipeID)
            world.Shelf("craftresult", recipeID and { { resultLine, recipeID } } or {})
        end
        Picked(501)
        local onResult = world.LastOn(resultLine)
        Equal(onResult.id, KNIFE, label .. "craft: the picked recipe's line is asked for with what it makes")
        Check(onResult.button == resultHolder, label .. "craft: on the frame Daylight UI attaches to the line")
        Equal(onResult.key, "selectedrecipe501", label .. "craft: under the recipe's ID, apart from its line in the list")
        Equal(onResult.locationInfo and onResult.locationInfo.isSelectedRecipe, true, label .. "craft: as the recipe that is picked")
        Check((onResult.options or {}).relativeFrame == world.icons[resultLine], label .. "craft: placement: over the line's icon")
        Equal((onResult.options or {}).statusProminentSize, core:GetSlotStatusSize(28, 28), label .. "craft: placement: sized to the line's icon")
        Equal((onResult.options or {}).slotScale, core:GetSlotScale(28, 28), label .. "craft: placement: the texts sized to it too")
        Equal((onResult.options or {}).fixedLayout, nil, label .. "craft: placement: by the player's layout")
        Check(core:GetAskedOf(resultLine) == onResult.item, label .. "craft: the Debug Frame finds what was asked of the line")
        Picked(501)
        Equal(world.TimesAskedOn(resultLine), 1, label .. "craft: a pane filled again as it was asks for nothing")
        Picked(502)
        Equal(world.LastOn(resultLine).id, BREAD, label .. "craft: another recipe picked, its line is asked for with what that makes")
        Equal(world.LastOn(resultLine).key, "selectedrecipe502", label .. "craft: under that recipe's ID")
        Picked(503)
        Equal(core:GetAskedOf(resultHolder), nil, label .. "craft: a recipe the client names nothing made for has nothing on its line")
        Picked(501)
        Equal(world.LastOn(resultLine).id, KNIFE, label .. "craft: (the knife's recipe is picked again)")
        Picked(nil)
        Equal(core:GetAskedOf(resultHolder), nil, label .. "craft: no recipe picked (or one that makes no item), the line is let go and cleared")
        Equal(craft.GetLayoutNote, nil, label .. "craft: the layout editor has nothing to say of the profession window")
        Equal(#world.client.errors, 0, label .. "craft: no error")

        -- 25. Daylight UI's bags hand a corner and a size of their own with every request; the
        -- player's layout in their place is a setting, off unless it is chosen.
        do
            local config = world.env.CaerdonWardrobeConfig
            Equal(type(config.DaylightUI) == "table" and config.DaylightUI.OwnLayoutInBags, false,
                label .. "bags' layout: the default is Daylight UI's own placement")
            local theirs = { fixedStatusPosition = true, statusProminentSize = 16 }
            local function Ask(slot, index)
                local item = world.env.CaerdonItem:CreateFromBagAndSlot(0, index)
                function item:GetCaerdonItemType() return "Miscellaneous" end
                function item:IsItemEmpty() return false end
                function item:IsItemDataCached() return true end
                function item:GetItemID() return ARROWS end
                function item:GetCaerdonStatus() return true, "own", nil, {}, nil end
                core:UpdateButton(slot, item, late, { bag = 0, slot = index }, theirs)
                world.client:Tick(3)
                return world.drawnWith[slot]
            end
            local slot25 = world.client:NewFrame("Button")
            slot25:SetSize(37, 37)
            Check(Ask(slot25, 21) == theirs, label .. "bags' layout: off, a slot is drawn with what Daylight UI handed")

            local text, boxLabel, choose, chosen = bagSlots:GetLayoutNote()
            Check(type(text) == "string" and text:find("^Daylight UI: ") ~= nil and text:find("do not apply", 1, true) ~= nil,
                label .. "bags' layout: the layout editor is told the icon's layout does not apply in its bags")
            Check(type(boxLabel) == "string" and boxLabel ~= "", label .. "bags' layout: with a box to choose otherwise")
            Equal(chosen, false, label .. "bags' layout: which is not ticked")

            -- The icon as Daylight UI pins it: once, in its corner of the slot.
            local icon = core:GetCaerdonButton(slot25).mogStatus
            rawset(icon, "ClearAllPoints", function(self) rawset(self, "points", nil) end)
            rawset(icon, "SetPoint", function(self, ...) rawset(self, "points", { ... }) end)
            rawset(icon, "GetPoint", function(self)
                local points = rawget(self, "points")
                if points then
                    return points[1], points[2], points[3], points[4], points[5]
                end
            end)
            icon:SetPoint("TOPRIGHT", slot25, "TOPRIGHT", -3, -3)
            -- And in a frame of its own just over the slot, which is under the pieces that
            -- round the corners of a slot's border. The frame the API has to draw on is over
            -- those.
            local overlay25 = core:GetCaerdonButton(slot25)
            local box = world.client:NewFrame("Frame")
            icon:SetParent(box)
            local holder25 = world.client:NewFrame("Frame")
            world.holders[slot25] = holder25
            Check(Ask(slot25, 21) == theirs and icon:GetParent() == box,
                label .. "bags' layout: off, the icon stays in the frame Daylight UI put it in")

            choose(true)
            Equal(config.DaylightUI.OwnLayoutInBags, true, label .. "bags' layout: ticking the box is kept in the settings")
            Equal(select(4, bagSlots:GetLayoutNote()), true, label .. "bags' layout: and the box says so")
            Check(not select(1, bagSlots:GetLayoutNote()):find("do not apply", 1, true), label .. "bags' layout: as does the note")
            local ours = Ask(slot25, 21)
            Check(ours ~= nil and ours ~= theirs, label .. "bags' layout: on, a slot is drawn with options of this addon's")
            Equal(ours.fixedStatusPosition, nil, label .. "bags' layout: the icon is the player's layout's to place")
            Equal(ours.statusProminentSize, core:GetSlotStatusSize(37, 37, true), label .. "bags' layout: at a bag slot's size")
            Equal(ours.slotScale, 1, label .. "bags' layout: the texts at a bag slot's size")
            Equal(ours.keepInsideWhenClipped, true, label .. "bags' layout: inside where the bag leaves no room")
            Equal(ours.hasCount, false, label .. "bags' layout: one of an item has no count")
            -- (That the overlay is then a level over that frame is the core's, and checked with
            -- its drawing: scenarios/draw-path.lua.)
            Check(ours.relativeFrame == holder25, label .. "bags' layout: the overlay is laid on the frame the API has to draw on")
            Check(icon:GetParent() == overlay25, label .. "bags' layout: and the icon is in the overlay again, not under the corners' pieces")
            Check(Ask(slot25, 21) == ours, label .. "bags' layout: the same options at the next request")
            Check(theirs.fixedStatusPosition == true and theirs.statusProminentSize == 16 and theirs.slotScale == nil,
                label .. "bags' layout: nothing is written into Daylight UI's options")
            world.bagCounts = { [21] = 5 }
            Equal(Ask(slot25, 21).hasCount, true, label .. "bags' layout: a stack has a count")
            world.bagCounts = nil
            local big = world.client:NewFrame("Button")
            big:SetSize(48, 48)
            Equal(Ask(big, 22).statusProminentSize, core:GetSlotStatusSize(48, 48, true), label .. "bags' layout: a larger slot has a larger icon")
            -- A slot the API has no such frame for is drawn as before, its icon where it is.
            local bigIcon = core:GetCaerdonButton(big).mogStatus
            bigIcon:SetParent(box)
            local bigOptions = Ask(big, 22)
            Check(bigOptions.relativeFrame == nil and bigIcon:GetParent() == box,
                label .. "bags' layout: without that frame the icon is left in Daylight UI's")
            -- The slot's first request comes before it holds anything (Daylight UI makes its
            -- widget with it).
            local fresh = world.client:NewFrame("Button")
            fresh:SetSize(37, 37)
            core:UpdateButton(fresh, nil, late, nil, theirs)
            Equal(#world.client.errors, 0, label .. "bags' layout: a request for nothing raises no error")

            -- The core's own asks at a refresh hand the answer back what it answered.
            core:RefreshItems("scenario")
            world.client:Tick(4)
            Check(world.drawnWith[slot25] ~= theirs and world.drawnWith[slot25].daylightOptions == theirs,
                label .. "bags' layout: a refresh asks again with this addon's options, which carry Daylight UI's")
            -- The core has placed the icon by the layout meanwhile.
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", core:GetCaerdonButton(slot25), "TOPLEFT", 4, -4)
            Ask(slot25, 21)
            choose(false)
            core:RefreshItems("scenario")
            world.client:Tick(4)
            Check(world.drawnWith[slot25] == theirs, label .. "bags' layout: off again, a refresh draws with what Daylight UI handed")
            local point, relativeTo, relativePoint, x, y = icon:GetPoint(1)
            Check(point == "TOPRIGHT" and relativeTo == slot25 and relativePoint == "TOPRIGHT" and x == -3 and y == -3,
                label .. "bags' layout: and the icon is back where Daylight UI pinned it")
            Check(icon:GetParent() == box, label .. "bags' layout: in the frame Daylight UI put it in")
            world.holders[slot25] = nil
            Equal(#world.client.errors, 0, label .. "bags' layout: no error")

            -- An answer that raises an error: the request goes on with the window's options.
            local Raising = {}
            function Raising:GetName() return "Raising" end
            function Raising:Init() end
            core:RegisterFeature(Raising)
            core:AnswerOptionsFor("Raising", function() error("an answer that fails") end)
            local raisingSlot = world.client:NewFrame("Button")
            raisingSlot:SetSize(37, 37)
            local item = world.env.CaerdonItem:CreateFromBagAndSlot(0, 23)
            function item:GetCaerdonItemType() return "Miscellaneous" end
            function item:IsItemEmpty() return false end
            function item:IsItemDataCached() return true end
            function item:GetItemID() return ARROWS end
            function item:GetCaerdonStatus() return true, "own", nil, {}, nil end
            core:UpdateButton(raisingSlot, item, core:GetFeature("Raising"), { bag = 0, slot = 23 }, theirs)
            world.client:Tick(3)
            Check(world.drawnWith[raisingSlot] == theirs, label .. "an answer that fails: the button is drawn with the window's own options")
            Equal(#world.client.errors, 1, label .. "an answer that fails: the error is reported once")
            core:AnswerOptionsFor("Raising", function() return nil end)
            core:UpdateButton(raisingSlot, item, core:GetFeature("Raising"), { bag = 0, slot = 23 }, theirs)
            world.client:Tick(3)
            Check(world.drawnWith[raisingSlot] == theirs, label .. "an answer that says nothing: the button is drawn with the window's own options")
            for index = #world.client.errors, 1, -1 do
                world.client.errors[index] = nil
            end
        end

        -- 26. One upgrade arrow in a bag slot: Daylight UI draws Pawn's in a corner of its own,
        -- and this addon takes that corner where it has drawn an upgrade itself.
        do
            local bagNoted = bagSlots.hookPointsNoted or {}
            Equal(bagNoted["DaylightUI_Bags Baganator.API.RegisterCornerWidget"], nil,
                label .. "one arrow: nothing is looked for before Daylight UI's bags are loaded")
            local widgets, passes = {}, 0
            rawset(world.env, "Baganator", { DaylightUI = true, API = {
                RegisterCornerWidget = function(name, id, onUpdate, onInit, position)
                    widgets[#widgets + 1] = { name = name, id = id, onUpdate = onUpdate, onInit = onInit, position = position }
                end,
                RequestItemButtonsRefresh = function() passes = passes + 1 end,
            } })
            world.client:Fire("ADDON_LOADED", "DaylightUI_Bags")
            for _, point in ipairs({ "DaylightUI_Bags Baganator.API.RegisterCornerWidget",
                "DaylightUI_Bags Baganator.API.RequestItemButtonsRefresh" }) do
                Equal(bagNoted[point] and bagNoted[point].found, 1, label .. "one arrow: the hook point " .. point .. " is noted as found")
            end
            Equal(#widgets, 1, label .. "one arrow: one widget is registered with Daylight UI's bags")
            local widget = widgets[1] or {}
            Equal(widget.id, "caerdon_wardrobe_upgrade", label .. "one arrow: under a name of this addon's")
            Equal(type(widget.position) == "table" and widget.position.corner, "top_left", label .. "one arrow: in the corner Pawn's arrow has there")
            Check(type(widget.position) == "table" and widget.position.priority < 1, label .. "one arrow: ahead of Pawn's, which has priority 1")
            world.client:Fire("ADDON_LOADED", "DaylightUI_Bags")
            Equal(#widgets, 1, label .. "one arrow: a second word of the addon registers nothing twice")

            local function AskAs(slot, index, status)
                local item = world.env.CaerdonItem:CreateFromBagAndSlot(0, index)
                function item:GetCaerdonItemType() return "Miscellaneous" end
                function item:IsItemEmpty() return false end
                function item:IsItemDataCached() return true end
                function item:GetItemID() return ARROWS end
                function item:GetCaerdonStatus() return true, status, nil, {}, nil end
                core:UpdateButton(slot, item, late, { bag = 0, slot = index }, { fixedStatusPosition = true, statusProminentSize = 16 })
                -- The drawing itself is not part of this scenario (scenarios/draw-path.lua has
                -- what an upgrade leaves on a button): what it would leave is put there.
                local overlay = core:GetCaerdonButton(slot)
                overlay.caerdonHasUpgradeIcon = status == "upgrade"
                world.client:Tick(3)
            end
            local slot26 = world.client:NewFrame("Button")
            slot26:SetSize(37, 37)
            local claim = widget.onInit(slot26)
            Check(type(claim) == "table" and type(claim.SetParent) == "function" and claim:GetParent() == slot26,
                label .. "one arrow: the widget is a frame of this addon's on the slot")
            Equal(widget.onUpdate(claim, { itemID = ARROWS }), false, label .. "one arrow: a slot not drawn yet leaves the corner to Pawn's")
            AskAs(slot26, 31, "own")
            Equal(select(4, core:GetDrawnParts(slot26)), false, label .. "one arrow: (a star is no upgrade)")
            Equal(passes, 0, label .. "one arrow: a draw with no upgrade asks for no pass")
            AskAs(slot26, 31, "upgrade")
            Equal(select(4, core:GetDrawnParts(slot26)), true, label .. "one arrow: (the arrow is drawn)")
            Equal(passes, 1, label .. "one arrow: a draw that puts an upgrade on the slot asks Daylight UI to go over its slots")
            Equal(widget.onUpdate(claim, { itemID = ARROWS }), true, label .. "one arrow: and the corner is taken, so Pawn's is not shown")
            AskAs(slot26, 31, "upgrade")
            AskAs(slot26, 31, "upgrade")
            Equal(passes, 1, label .. "one arrow: the pass's own draws ask for no other")
            Equal(widget.onUpdate(claim, { itemID = KNIFE }), false, label .. "one arrow: another item in the slot is not answered for by the last draw")
            Equal(widget.onUpdate(claim, { itemID = ARROWS }), true, label .. "one arrow: (the same item is)")
            Equal(widget.onUpdate(claim, nil), false, label .. "one arrow: nor is a slot nothing is said of")
            Equal(widget.onUpdate(claim, { itemID = ARROWS }), true, label .. "one arrow: (told again)")
            AskAs(slot26, 31, "own")
            Equal(passes, 2, label .. "one arrow: an upgrade that is gone asks for a pass too")
            Equal(widget.onUpdate(claim, { itemID = ARROWS }), false, label .. "one arrow: and the corner is Pawn's again")
            -- The export's word on where a slot's request stands.
            Check(select(2, core:GetAskedOf(slot26)):find("; its request: none waiting; the icon's region: shown ", 1, true) ~= nil,
                label .. "request note: a drawn slot has none waiting, and the icon's region is described (" ..
                tostring(select(2, core:GetAskedOf(slot26))) .. ")")
            do
                local queued = world.client:NewFrame("Button")
                queued:SetSize(37, 37)
                local item = world.env.CaerdonItem:CreateFromBagAndSlot(0, 33)
                function item:GetCaerdonItemType() return "Miscellaneous" end
                function item:IsItemEmpty() return false end
                function item:GetItemID() return ARROWS end
                function item:GetCaerdonStatus() return true, "own", nil, {}, nil end
                -- Its data never comes.
                function item:IsItemDataCached() return false end
                function item:IsDataEvictable() return false end
                function item:ContinueWithCancelOnRecordLoad() return function() end end
                core:UpdateButton(queued, item, late, { bag = 0, slot = 33 }, { fixedStatusPosition = true })
                Check(select(2, core:GetAskedOf(queued)):find("; its request: in the queue", 1, true) ~= nil,
                    label .. "request note: a slot just asked for is in the queue")
                world.client:Tick(3)
                local note = select(2, core:GetAskedOf(queued))
                Check(note:find("; its request: held until its item's data is here, for ", 1, true) ~= nil and
                    note:find(" s, 1 of its window's held in all", 1, true) ~= nil,
                    label .. "request note: a slot whose item has not loaded is held, and says with how many (" .. tostring(note) .. ")")
                core:ClearButton(queued)
                core:ClearButtonState(queued)
            end
            -- Two draws before the pass has come.
            AskAs(slot26, 31, "upgrade")
            AskAs(slot26, 31, "upgrade")
            Equal(passes, 3, label .. "one arrow: two draws before the pass ask for one")
            -- A slot Daylight UI has made no widget for.
            local bare = world.client:NewFrame("Button")
            bare:SetSize(37, 37)
            AskAs(bare, 32, "upgrade")
            Equal(passes, 3, label .. "one arrow: a slot Daylight UI has not asked the widget for asks for no pass")
            -- A piece of equipment drawn with no upgrade is one this addon calls none: Pawn's
            -- arrow would say the opposite there, so the corner is taken as for an upgrade.
            do
                local function AskPiece(slot, index, status)
                    local item = world.env.CaerdonItem:CreateFromBagAndSlot(0, index)
                    function item:GetCaerdonItemType() return world.env.CaerdonItemType.Equipment end
                    function item:IsItemEmpty() return false end
                    function item:IsItemDataCached() return true end
                    function item:GetItemID() return KNIFE end
                    function item:GetCaerdonStatus() return true, status, nil, {}, nil end
                    core:UpdateButton(slot, item, late, { bag = 0, slot = index }, { fixedStatusPosition = true, statusProminentSize = 16 })
                    core:GetCaerdonButton(slot).caerdonHasUpgradeIcon = status == "upgrade"
                    world.client:Tick(3)
                end
                local iconConfig = world.env.CaerdonWardrobeConfig.Icon
                local slot27 = world.client:NewFrame("Button")
                slot27:SetSize(37, 37)
                local claim27 = widget.onInit(slot27)
                Equal(widget.onUpdate(claim27, { itemID = KNIFE }), false, label .. "one arrow, a piece: not drawn yet, the corner is Pawn's")
                local before = passes
                AskPiece(slot27, 34, "collected")
                Equal(select(4, core:GetDrawnParts(slot27)), false, label .. "one arrow, a piece: (no upgrade is drawn on it)")
                Equal(passes, before + 1, label .. "one arrow, a piece: drawn with no upgrade, Daylight UI is asked to go over its slots")
                Equal(widget.onUpdate(claim27, { itemID = KNIFE }), true, label .. "one arrow, a piece: and Pawn's arrow is not shown on a piece this addon calls no upgrade")
                AskPiece(slot27, 34, "upgrade")
                Equal(passes, before + 1, label .. "one arrow, a piece: an upgrade on it changes nothing about the corner")
                Equal(widget.onUpdate(claim27, { itemID = KNIFE }), true, label .. "one arrow, a piece: (still taken)")
                -- This addon's arrow switched off: it says nothing of upgrades, and Pawn's stays.
                iconConfig.ShowUpgradeIcon = false
                AskPiece(slot27, 34, "collected")
                Equal(passes, before + 2, label .. "one arrow, a piece: with this addon's arrow switched off the slots are gone over again")
                Equal(widget.onUpdate(claim27, { itemID = KNIFE }), false, label .. "one arrow, a piece: and the corner is Pawn's")
                iconConfig.ShowUpgradeIcon = true
                core:ClearButton(slot27)
                core:ClearButtonState(slot27)
            end
            Equal(#world.client.errors, 0, label .. "one arrow: no error")
        end

        -- 27. The comparison tooltip's chips.
        do
            local CHIP_POINTS = { "DaylightUI.API.For", "DaylightUI.API.For(addon).AddTooltipLines", "DaylightUI.API.Colors",
                "DaylightUI.API 1.31 compare chips" }
            local tips = core:GetFeature("DaylightUITooltip")
            Check(tips ~= nil, label .. "chips: the feature is registered")
            local tipNoted = tips and tips.hookPointsNoted or {}
            for _, point in ipairs(CHIP_POINTS) do
                Equal(tipNoted[point] and tipNoted[point].found, 1, label .. "chips: the hook point " .. point .. " is noted as found")
            end
            local registered = world.tooltipLines.compare or {}
            Equal(#registered, 1, label .. "chips: one function for the compare tooltips")
            Equal(registered[1] and registered[1].owner, "CaerdonWardrobe", label .. "chips: under this addon's name")
            local others = 0
            for kind, list in pairs(world.tooltipLines) do
                if kind ~= "compare" then
                    others = others + #list
                end
            end
            Equal(others, 0, label .. "chips: and none for another kind of tooltip")

            -- The tooltip feature standing in: the gains it would hand over, each { text, kind },
            -- the worn piece it was asked for and what each offer was answered.
            local function StandIn(inWorld)
                local stand = { gains = {}, asked = {}, answers = {}, notes = {} }
                inWorld.namespace.Tooltip = {
                    NoteChipAsking = function(_, text, ...)
                        stand.notes[#stand.notes + 1] = select("#", ...) > 0 and string.format(text, ...) or text
                    end,
                    TakeComparisonChips = function(_, wornItemID, take)
                        stand.asked[#stand.asked + 1] = tostring(wornItemID)
                        local count = 0
                        for _, gain in ipairs(stand.gains) do
                            local answer = take(gain[1], gain[2])
                            stand.answers[#stand.answers + 1] = tostring(answer)
                            if answer == true then
                                count = count + 1
                            end
                        end
                        return count
                    end,
                }
                return stand
            end
            -- Daylight UI's lines for a plugin, as far as a chip goes, and one filling of a
            -- compare tooltip: the chips made, each "text=colour".
            local function Fill(inWorld, style, itemID, withoutChip)
                local chips = {}
                local lines = { Line = function() end, Text = function() end }
                if not withoutChip then
                    lines.Chip = function(text, colour)
                        chips[#chips + 1] = tostring(text) .. "=" .. table.concat(type(colour) == "table" and colour or {}, ",")
                    end
                end
                local list = inWorld.tooltipLines.compare or {}
                for _, entry in ipairs(list) do
                    entry.fn(lines, { link = "a link", itemID = itemID, style = style })
                end
                return table.concat(chips, " | ")
            end

            local stand = StandIn(world)
            stand.gains = { { "+25% Guardian", "gain" }, { "-17% Feral", "loss" }, { "+2% Balance", "even" } }
            Equal(Fill(world, "rich", 4711), "+25% Guardian=0.5,0.8,0.5 | -17% Feral=0.9,0.4,0.4 | +2% Balance=0.7,0.7,0.6",
                label .. "chips: each gain a chip, in the colour of what it is, in its order")
            Equal(table.concat(stand.asked, " "), "4711", label .. "chips: asked for the worn piece Daylight UI names")
            Equal(table.concat(stand.answers, " "), "true true true", label .. "chips: and each one made is answered as taken")
            local asked = world.coloursAsked
            Fill(world, "rich", 4711)
            Equal(world.coloursAsked, asked + 1, label .. "chips: the colours are asked for once for a filling")
            stand.gains = {}
            asked = world.coloursAsked
            Equal(Fill(world, "rich", 4711), "", label .. "chips: nothing where no gain is handed over")
            Equal(world.coloursAsked, asked, label .. "chips: and no colours are asked for")
            stand.gains = { { "+25% Guardian", "gain" } }
            stand.asked = {}
            Equal(Fill(world, "rich", nil), "+25% Guardian=0.5,0.8,0.5", label .. "chips: a worn piece with no ID")
            Equal(table.concat(stand.asked, " "), "nil", label .. "chips: is asked for with none")
            stand.asked = {}
            Equal(Fill(world, "simple", 4711), "", label .. "chips: none in the simple look, where a chip is a plain line")
            Equal(#stand.asked, 0, label .. "chips: and the tooltip feature is not asked, so its line stays")
            Equal(stand.notes[#stand.notes], "Daylight UI asked for item 4711 in its simple look: no chips there",
                label .. "chips: which the export is told")
            Equal(Fill(world, "rich", 4711, true), "", label .. "chips: none where Daylight UI's lines have no chip")
            Equal(#stand.asked, 0, label .. "chips: and the tooltip feature is not asked then either")
            Equal(stand.notes[#stand.notes], "Daylight UI asked for item 4711 with no chip in its lines",
                label .. "chips: which the export is told too")
            stand.answers = {}
            stand.gains = { { "+25% Guardian", "gain" }, { "what", "something else" } }
            Equal(Fill(world, "rich", 4711), "+25% Guardian=0.5,0.8,0.5", label .. "chips: a gain of no known kind is no chip")
            Equal(table.concat(stand.answers, " "), "true false", label .. "chips: and is answered as not taken, so it stays a line")
            local kept = world.namespace.Tooltip
            world.namespace.Tooltip = nil
            Equal(Fill(world, "rich", 4711), "", label .. "chips: nothing without the tooltip feature")
            world.namespace.Tooltip = kept
            Equal(#world.client.errors, 0, label .. "chips: no error")

            -- A colour the API does not name: that gain is not taken.
            local pale = Start(flavor, "without a colour")
            local paleStand = StandIn(pale)
            paleStand.gains = { { "+2% Balance", "even" }, { "+25% Guardian", "gain" } }
            Equal(Fill(pale, "rich", 4711), "+25% Guardian=0.5,0.8,0.5", label .. "chips: a colour the API does not name makes no chip")
            Equal(table.concat(paleStand.answers, " "), "false true", label .. "chips: and that gain stays a line")
            Equal(#pale.client.errors, 0, label .. "chips: a colour not named: no error")

            -- An older API, one without the colours, one without tooltip lines: nothing is
            -- registered, and the report names what is missing.
            for _, case in ipairs({ { "an older API", "DaylightUI.API 1.31 compare chips" }, { "without Colors", "DaylightUI.API.Colors" },
                { "without tooltip lines", "DaylightUI.API.For(addon).AddTooltipLines" } }) do
                local other = Start(flavor, case[1])
                local otherNoted = other.core:GetFeature("DaylightUITooltip").hookPointsNoted or {}
                Equal(otherNoted[case[2]] and otherNoted[case[2]].missing, 1, label .. "chips: " .. case[1] .. ": " .. case[2] .. " is noted as missing")
                Equal(#(other.tooltipLines.compare or {}), 0, label .. "chips: " .. case[1] .. ": nothing is registered")
                Equal(#other.client.errors, 0, label .. "chips: " .. case[1] .. ": no error")
            end
        end

        -- 28. The Sell page's lines. (A function of its own: the loop's body is at Lua's limit
        -- of local variables.)
        ;(function()
            local SELL_POINTS = { "DaylightUI_AuctionHouse SellPage.FillList", "DaylightUI_AuctionHouse Bags.Slot",
                "DaylightUI_AuctionHouse SellPage.FillList hooked" }
            local sellNoted = auctionRows.hookPointsNoted or {}
            Equal(sellNoted[SELL_POINTS[1]], nil, label .. "sell page: nothing is looked for before the auction module is loaded")
            local declared = {}
            for _, point in ipairs(auctionRows.integration.optionalHookPoints or {}) do
                declared[point] = true
            end
            local sellPage = world.WithAuctionHouse()
            for _, point in ipairs(SELL_POINTS) do
                Equal(sellNoted[point] and sellNoted[point].found, 1, label .. "sell page: the hook point " .. point .. " is noted as found")
                Equal(declared[point], true, label .. "sell page: and is declared, as one the player can leave off")
            end
            local hookedFill = sellPage.FillList
            world.client:Fire("ADDON_LOADED", "DaylightUI_AuctionHouse")
            Check(sellPage.FillList == hookedFill, label .. "sell page: a second word of the addon hooks nothing twice")

            local ARROW_KEY, BREAD_KEY, KNIFE_KEY = tostring(ARROWS), tostring(BREAD), KNIFE .. ":-15"
            world.piles = { [0] = { [3] = ARROWS }, [1] = { [2] = BREAD, [7] = KNIFE } }
            world.sellSlots = { [ARROW_KEY] = { 0, 3 }, [BREAD_KEY] = { 1, 2 }, [KNIFE_KEY] = { 1, 7 } }
            local fillsBefore = world.sellFills or 0
            world.FillSellList({ ARROW_KEY, BREAD_KEY, KNIFE_KEY })
            Equal(world.sellFills, fillsBefore + 1, label .. "sell page: Daylight UI's own fill still runs")
            local first, second, third = world.SellLine(1), world.SellLine(2), world.SellLine(3)
            local asked = world.LastOn(first)
            Equal(asked.id, ARROWS, label .. "sell page: a line is asked for with its item")
            Check(asked.button ~= nil and asked.button ~= first, label .. "sell page: on a frame of this addon's, not on the line")
            Check(asked.feature == auctionRows, label .. "sell page: as the auction feature's button")
            Equal(asked.key, "sell-" .. ARROW_KEY, label .. "sell page: under the key of the line")
            local location = asked.item and asked.item:GetItemLocation()
            local bag, slot
            if location and location:IsBagAndSlot() then
                bag, slot = location:GetBagAndSlot()
            end
            Equal(tostring(bag) .. " " .. tostring(slot), "0 3", label .. "sell page: the item is the pile in its bag slot")
            Equal(asked.item and asked.item:HasItemLocationBankOrBags(), true, label .. "sell page: which is one the toon holds")
            Equal((asked.options or {}).statusProminentSize, core:GetSlotStatusSize(28, 28), label .. "sell page: placement: sized to the line's icon")
            Equal((asked.options or {}).slotScale, core:GetSlotScale(28, 28), label .. "sell page: placement: the texts sized to it too")
            Equal((asked.options or {}).keepInsideWhenClipped, true, label .. "sell page: placement: inside where the list leaves no room")
            Equal(world.LastOn(second).id, BREAD, label .. "sell page: each line with its own")
            Equal(world.LastOn(third).id, KNIFE, label .. "sell page: a suffixed key's line with the pile of that key")
            Equal(world.LastOn(third).key, "sell-" .. KNIFE_KEY, label .. "sell page: under its key")
            Equal(world.SellHeading():GetNumChildren(), 0, label .. "sell page: a heading of the list is left alone")

            -- Shown as what the toon holds: nothing of the auction house's switches.
            Equal(auctionRows:GetDisplayRules(asked.button, asked.item, auctionRows, asked.locationInfo, asked.options, "auction"), nil,
                label .. "sell page: rules: no declaration, as for what the toon holds")
            Equal(auctionRows:GetDisplayInfo(asked.button, asked.item, auctionRows, asked.locationInfo, asked.options, "auction"), nil,
                label .. "sell page: rules: and none of the auction house's answers")
            local config = world.env.CaerdonWardrobeConfig
            local auctionBefore, sellableBefore = config.Icon.ShowAuctionValue, config.Icon.ShowSellable.BankAndBags
            config.Icon.ShowAuctionValue, config.Icon.ShowSellable.BankAndBags = true, true
            local shown = auctionRows:GetDisplayInfoInternal(asked.button, asked.item, auctionRows, asked.locationInfo, asked.options, "auction")
            Equal(shown.auctionIcon.shouldShow, true, label .. "sell page: rules: the auction icon is shown")
            Equal(shown.sellableIcon.shouldShow, true, label .. "sell page: rules: and the sell icon by the bags' setting")
            config.Icon.ShowAuctionValue = false
            shown = auctionRows:GetDisplayInfoInternal(asked.button, asked.item, auctionRows, asked.locationInfo, asked.options, "auction")
            Equal(shown.auctionIcon.shouldShow, false, label .. "sell page: rules: the auction icon follows its switch")
            config.Icon.ShowAuctionValue, config.Icon.ShowSellable.BankAndBags = auctionBefore, sellableBefore
            -- A row of the auction house itself is still the Auction feature's.
            local rowShown = auctionRows:GetDisplayInfo(asked.button, asked.item, auctionRows, { locationKey = "row-1" }, asked.options, "own")
            Equal(rowShown and rowShown.sellableIcon and rowShown.sellableIcon.shouldShow, false,
                label .. "sell page: rules: a row of the results keeps the Auction feature's answer")
            world.tooltipsAsked = {}
            auctionRows:GetTooltipData(asked.item, asked.locationInfo)
            Equal(table.concat(world.tooltipsAsked, " "), "bag:0:3", label .. "sell page: the tooltip is the bag slot's")

            local firstBefore, secondBefore = world.TimesAskedOn(first), world.TimesAskedOn(second)
            world.FillSellList({ ARROW_KEY, BREAD_KEY, KNIFE_KEY })
            Equal(world.TimesAskedOn(first) + world.TimesAskedOn(second), firstBefore + secondBefore,
                label .. "sell page: a fill as it was asks for nothing")
            -- The pile moved to another slot.
            world.piles[0] = { [5] = ARROWS }
            world.sellSlots[ARROW_KEY] = { 0, 5 }
            world.FillSellList({ ARROW_KEY, BREAD_KEY, KNIFE_KEY })
            Equal(world.TimesAskedOn(first), firstBefore + 1, label .. "sell page: a pile that moved is asked for again")
            location = world.LastOn(first).item:GetItemLocation()
            Equal(select(2, location:GetBagAndSlot()), 5, label .. "sell page: in its new slot")
            Equal(world.TimesAskedOn(second), secondBefore, label .. "sell page: the other lines are not")
            -- The module has no slot for a key any more: the line shows nothing of this addon's.
            local secondHolder = world.LastOn(second).button
            local clearedBefore = world.cleared[secondHolder] or 0
            world.sellSlots[BREAD_KEY] = nil
            world.FillSellList({ ARROW_KEY, BREAD_KEY, KNIFE_KEY })
            Equal((world.cleared[secondHolder] or 0), clearedBefore + 1, label .. "sell page: a line whose pile is gone is cleared")
            world.sellSlots[BREAD_KEY] = { 1, 2 }
            world.FillSellList({ ARROW_KEY, BREAD_KEY, KNIFE_KEY })
            Equal(world.TimesAskedOn(second), secondBefore + 1, label .. "sell page: and asked for when it is back")
            -- A shorter list: the third line is hidden by Daylight UI, and cleared here.
            local thirdHolder = world.LastOn(third).button
            clearedBefore = world.cleared[thirdHolder] or 0
            world.FillSellList({ ARROW_KEY, BREAD_KEY })
            Equal((world.cleared[thirdHolder] or 0), clearedBefore + 1, label .. "sell page: a line the list no longer has is cleared")
            -- A line that shows another item.
            world.FillSellList({ BREAD_KEY, ARROW_KEY })
            Equal(world.LastOn(first).id, BREAD, label .. "sell page: a line that shows another item is asked for with it")
            Check(world.LastOn(first).button == asked.button, label .. "sell page: on the same frame")
            Equal(#world.client.errors, 0, label .. "sell page: no error")

            -- 29.
            firstBefore, secondBefore = world.TimesAskedOn(first), world.TimesAskedOn(second)
            auctionRows:Refresh()
            world.client:Tick(3)
            Equal(world.TimesAskedOn(first), firstBefore + 1, label .. "sell page: a refresh asks again for a line on screen")
            Equal(world.LastOn(first).id, BREAD, label .. "sell page: with what it shows")
            Equal(world.TimesAskedOn(second), secondBefore + 1, label .. "sell page: for each of them")
            world.client:SetFrameShown(world.ListPage("sellLines"), false)
            firstBefore = world.TimesAskedOn(first)
            auctionRows:Refresh()
            world.client:Tick(3)
            Equal(world.TimesAskedOn(first), firstBefore, label .. "sell page: a line that is not on screen is not asked for")
            world.client:SetFrameShown(world.ListPage("sellLines"), true)
            world.client:Tick(3)
            Equal(world.TimesAskedOn(first), firstBefore + 1, label .. "sell page: and is asked for when its page comes back")
            world.FillSellList({ BREAD_KEY, ARROW_KEY })
            Equal(world.TimesAskedOn(first), firstBefore + 1, label .. "sell page: the fill after a refresh's ask asks for nothing")
            Equal(#world.client.errors, 0, label .. "sell page: no error at a refresh")

            -- 30.
            for _, what in ipairs({ "without FillList", "without Slot", "no module", "a page that is not built" }) do
                local faulty = Start(flavor)
                faulty.piles = { [0] = { [3] = ARROWS } }
                faulty.sellSlots = { [ARROW_KEY] = { 0, 3 } }
                local faultyPage = faulty.WithAuctionHouse(what)
                local noted = faulty.core:GetFeature("DaylightUIAuction").hookPointsNoted or {}
                local missing = {}
                for _, point in ipairs(SELL_POINTS) do
                    if noted[point] and noted[point].missing == 1 then
                        missing[#missing + 1] = point
                    end
                end
                local expected = ({
                    ["without FillList"] = SELL_POINTS[1],
                    ["without Slot"] = SELL_POINTS[2],
                    ["no module"] = SELL_POINTS[1] .. ", " .. SELL_POINTS[2],
                    ["a page that is not built"] = "",
                })[what]
                Equal(table.concat(missing, ", "), expected, label .. "sell page: " .. what .. ": what is missing is noted")
                if what ~= "a page that is not built" then
                    Equal(noted[SELL_POINTS[3]], nil, label .. "sell page: " .. what .. ": no hook is tried")
                end
                if faultyPage.FillList then
                    faulty.FillSellList({ ARROW_KEY })
                    Equal(#faulty.asked, 0, label .. "sell page: " .. what .. ": nothing is asked for")
                end
                Equal(#faulty.client.errors, 0, label .. "sell page: " .. what .. ": no error")
            end
        end)()

        -- 31. This addon's own windows.
        ;(function()
            local POINTS = { "DaylightUI.API.GetFrame", "DaylightUI.API.For", "DaylightUI.API.For(addon).RegisterSkin",
                "DaylightUI.API.For(addon).RegisterSkin taken" }
            -- A world's windows feature, its window module, and a Kit that says what it was
            -- asked to dress.
            local function Parts(inWorld)
                local calls = {}
                local kit = {
                    Window = function(frame) calls[#calls + 1] = "Window:" .. tostring(frame.caerdonTestName) end,
                    Auto = function(frame) calls[#calls + 1] = "Auto:" .. tostring(frame.caerdonTestName) end,
                }
                local function Said()
                    local said = table.concat(calls, " ")
                    for index = #calls, 1, -1 do
                        calls[index] = nil
                    end
                    return said
                end
                local function Named(name, parent)
                    local frame = inWorld.client:NewFrame("Frame", nil, parent)
                    frame.caerdonTestName = name
                    return frame
                end
                return inWorld.core:GetFeature("DaylightUIWindows"), inWorld.namespace.Windows, kit, Said, Named
            end

            local feature, windows, kit, Said, Named = Parts(world)
            Check(feature ~= nil, label .. "windows: the file registers its feature")
            local noted = feature and feature.hookPointsNoted or {}
            for _, point in ipairs(POINTS) do
                Equal(noted[point] and noted[point].found, 1, label .. "windows: the hook point " .. point .. " is noted as found")
            end
            Equal(#world.skins, 1, label .. "windows: one skin is registered")
            Equal(world.skins[1].addon .. " by " .. world.skins[1].owner, "CaerdonWardrobe by CaerdonWardrobe",
                label .. "windows: for this addon, under its name")

            -- The look.
            local sell, row = Named("sell"), Named("row")
            windows:Add(sell, "sell")
            Equal(windows:HasLook(), false, label .. "windows: no look before the Kit is handed over")
            world.skins[1].fn(kit)
            Equal(noted["DaylightUI_Skins Kit.Window"] and noted["DaylightUI_Skins Kit.Window"].found, 1,
                label .. "windows: the Kit's calls are noted as found")
            Equal(windows:HasLook(), true, label .. "windows: the Kit is the look of this addon's windows")
            Equal(Said(), "Window:sell Auto:sell", label .. "windows: a window made before is dressed as a window, and what is in it")
            windows:AddPart(row, sell)
            Equal(Said(), "Auto:row", label .. "windows: a row made later, what is in it")
            windows:Add(Named("mail"), "mail")
            Equal(Said(), "Window:mail Auto:mail", label .. "windows: a window made later as it is made")

            -- The hosts.
            local env = world.env
            local npc, holder = Named("npc"), Named("holder")
            world.frames.npc = npc
            local host, gap, visible = windows:GetHost("sell")
            Check(host == npc and gap == 8 and visible == true, label .. "windows: Daylight UI's NPC window on screen is the sell list's host")
            npc:Hide()
            Equal(windows:GetHost("sell"), nil, label .. "windows: not while it is hidden and the game's vendor window is not shown")
            local merchant = Named("merchant", holder)
            rawset(env, "MerchantFrame", merchant)
            host, gap, visible = windows:GetHost("sell")
            Check(host == npc and visible == false,
                label .. "windows: with the game's window shown and held aside, the NPC window is the host already")
            merchant:SetParent(env.UIParent)
            Equal(windows:GetHost("sell"), nil, label .. "windows: a vendor window that is the game's own to show has no host")
            world.frames.npc = nil
            merchant:SetParent(holder)
            Equal(windows:GetHost("sell"), nil, label .. "windows: nor is there one without Daylight UI's NPC window")
            Equal(windows:GetHost("mail"), nil, label .. "windows: no mailbox of Daylight UI's made yet, no host")
            Equal(noted["DaylightUIMail window"], nil, label .. "windows: and nothing is noted of it")
            local mailbox = Named("mailbox")
            rawset(env, "DaylightUIMail", mailbox)
            host, gap, visible = windows:GetHost("mail")
            Check(host == mailbox and gap == 8 and visible == true, label .. "windows: Daylight UI's mailbox on screen is the mail list's host")
            windows:GetHost("mail")
            Equal(noted["DaylightUIMail window"] and noted["DaylightUIMail window"].found, 1, label .. "windows: found once, noted once")
            mailbox:Hide()
            Equal(windows:GetHost("mail"), nil, label .. "windows: not while it is hidden")
            rawset(env, "MailFrame", Named("mail frame", holder))
            host, gap, visible = windows:GetHost("mail")
            Check(host == mailbox and visible == false, label .. "windows: with the game's mailbox shown and held aside, it is the host already")
            Equal(windows:GetHost("items"), nil, label .. "windows: the window to drop items on has no host")
            Equal(#world.client.errors, 0, label .. "windows: no error")

            -- The Skins module off.
            local off = Start(flavor, "the skins off")
            local offFeature, offWindows, _, _, OffNamed = Parts(off)
            local offNoted = offFeature.hookPointsNoted or {}
            Equal(offNoted["DaylightUI.API.For(addon).RegisterSkin taken"] and
                offNoted["DaylightUI.API.For(addon).RegisterSkin taken"].missing, 1,
                label .. "windows: the skins off: the skin that was not taken is noted as missing")
            offWindows:Add(OffNamed("sell"), "sell")
            Equal(offWindows:HasLook(), false, label .. "windows: the skins off: the windows stay the game's")
            off.frames.npc = OffNamed("npc")
            Check(offWindows:GetHost("sell") == off.frames.npc, label .. "windows: the skins off: the hosts are found all the same")
            Equal(#off.client.errors, 0, label .. "windows: the skins off: no error")

            -- A Kit that lacks a call.
            local lacking = Start(flavor)
            local lackingFeature, lackingWindows, lackingKit = Parts(lacking)
            lackingKit.Auto = nil
            lacking.skins[1].fn(lackingKit)
            Equal(lackingWindows:HasLook(), false, label .. "windows: a Kit without Auto: no look")
            local lackingNoted = lackingFeature.hookPointsNoted or {}
            Equal(lackingNoted["DaylightUI_Skins Kit.Auto"] and lackingNoted["DaylightUI_Skins Kit.Auto"].missing, 1,
                label .. "windows: a Kit without Auto: noted as missing")
            Equal(#lacking.client.errors, 0, label .. "windows: a Kit without Auto: no error")

            -- Another major version: nothing of Daylight UI's is asked.
            local newer = Start(flavor, "another major version")
            local _, newerWindows, _, _, NewerNamed = Parts(newer)
            newer.frames.npc = NewerNamed("npc")
            Equal(newerWindows:GetHost("sell"), nil, label .. "windows: another major version: no host")
            Equal(#newer.skins, 0, label .. "windows: another major version: no skin")
        end)()

        -- 15.
        local refused = Start(flavor, "the hook refused")
        -- Baganator itself, which answers its own plugins: nothing of this is done there.
        do
            local registered = 0
            rawset(refused.env, "Baganator", { API = {
                RegisterCornerWidget = function() registered = registered + 1 end,
                RequestItemButtonsRefresh = function() end,
            } })
            refused.client:Fire("ADDON_LOADED", "DaylightUI_Bags")
            Equal(registered, 0, label .. "one arrow: no widget is registered with Baganator's own table")
            local refusedBags = refused.core:GetFeature("DaylightUIBagSlots").hookPointsNoted or {}
            Equal(refusedBags["DaylightUI_Bags Baganator.API.RegisterCornerWidget"] and
                refusedBags["DaylightUI_Bags Baganator.API.RegisterCornerWidget"].missing, 1,
                label .. "one arrow: and the hook point is noted as missing")
        end
        local refusedNoted = refused.feature and refused.core:GetFeature("DaylightUIAuction").hookPointsNoted or {}
        refused.WithAuctionHouse()
        Equal(refusedNoted["DaylightUI_AuctionHouse SellPage.FillList hooked"] and
            refusedNoted["DaylightUI_AuctionHouse SellPage.FillList hooked"].missing, 1,
            label .. "a hook Daylight UI does not take: the Sell page's is noted as missing")
        refused.piles = { [0] = { [3] = ARROWS } }
        refused.sellSlots = { [tostring(ARROWS)] = { 0, 3 } }
        refused.FillSellList({ tostring(ARROWS) })
        Equal(#refused.asked, 0, label .. "a hook Daylight UI does not take: no line of the Sell page is asked for")
        local refusedRow = refused.ItemFrame(28)
        refused.Shelf("auctionrow", { { refusedRow, "buy:" .. ARROWS, { page = "buy", id = ARROWS } } })
        Equal(refused.TimesAskedOn(refusedRow), 1, label .. "a hook Daylight UI does not take: the auction rows are asked for all the same")
        Equal(#refused.client.errors, 0, label .. "a hook Daylight UI does not take: no error")
        Equal(refused.core:GetFeature("DaylightUIBagSlots"):GetLayoutNote(), nil,
            label .. "bags' layout: no note while Daylight UI's bags have not registered with this addon")

        -- The API without its call for a row's item, and without the one for a quest's.
        local noRows = Start(flavor, "without AuctionItem")
        local noRowsNoted = noRows.core:GetFeature("DaylightUIAuction").hookPointsNoted or {}
        Equal(noRowsNoted["DaylightUI.API.AuctionItem"] and noRowsNoted["DaylightUI.API.AuctionItem"].missing, 1,
            label .. "without AuctionItem: noted as missing")
        local noRowsRow = noRows.ItemFrame(28)
        noRows.Shelf("auctionrow", { { noRowsRow, "buy:" .. ARROWS, { page = "buy", id = ARROWS } } })
        Equal(noRows.TimesAskedOn(noRowsRow), 0, label .. "without AuctionItem: no row is asked for")
        noRows.WithAuctionHouse()
        noRows.piles = { [0] = { [3] = ARROWS } }
        noRows.sellSlots = { [tostring(ARROWS)] = { 0, 3 } }
        noRows.FillSellList({ tostring(ARROWS) })
        Equal(noRows.LastOn(noRows.SellLine(1)).id, ARROWS, label .. "without AuctionItem: the Sell page's lines are asked for all the same")
        Equal(#noRows.client.errors, 0, label .. "without AuctionItem: no error")
        local noQuests = Start(flavor, "without QuestItem")
        local noQuestsNoted = noQuests.core:GetFeature("DaylightUIQuests").hookPointsNoted or {}
        Equal(noQuestsNoted["DaylightUI.API.QuestItem"] and noQuestsNoted["DaylightUI.API.QuestItem"].missing, 1,
            label .. "without QuestItem: noted as missing")
        local noQuestsTile = noQuests.ItemFrame(34)
        noQuests.Shelf("questitem", { { noQuestsTile, "601:reward:1", { questID = 601, type = "reward", index = 1,
            link = noQuests.game.Link(KNIFE) } } })
        Equal(noQuests.TimesAskedOn(noQuestsTile), 0, label .. "without QuestItem: no quest's tile is asked for")
        Equal(noQuests.PaintersOf("rollcard"), "CaerdonWardrobe", label .. "without QuestItem: the roll cards are painted all the same")
        Equal(#noQuests.client.errors, 0, label .. "without QuestItem: no error")

        -- 10.
        local newer = Start(flavor, "another major version")
        Check(newer.feature ~= nil, label .. "another major version: the feature registers")
        Equal(#newer.listeners, 0, label .. "another major version: nothing is attached")
        Equal(#newer.painters, 0, label .. "another major version: nothing is painted")
        Equal(next(newer.hookOwners), nil, label .. "another major version: nothing is hooked")
        Equal(#newer.client.errors, 0, label .. "another major version: no error")
        local lacking = Start(flavor, "without GetPart")
        Equal(lacking.Listening("FrameStyled"), 0, label .. "an API without GetPart: no frame of Daylight UI's with an icon is attached")
        local lackingNoted = lacking.feature and lacking.feature.hookPointsNoted or {}
        Equal(lackingNoted["DaylightUI.API.GetPart"] and lackingNoted["DaylightUI.API.GetPart"].missing, 1,
            label .. "an API without GetPart: the call is noted as missing")
        Equal(lackingNoted["DaylightUI.API.On"] and lackingNoted["DaylightUI.API.On"].found, 1,
            label .. "an API without GetPart: the others as found")
        Equal(#lacking.client.errors, 0, label .. "an API without GetPart: no error")
    end
end
