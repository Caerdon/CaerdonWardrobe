-- The place the toon is at (CaerdonPlace.lua, NS.Place): at a vendor the coin, at the auction
-- house the gavel and at a mailbox the envelope are drawn at the size and the alpha a star
-- has and move as one does, and are the small, still marks they are everywhere else. On the
-- toon's own items nothing else moves there.
--
--   1. The drawing: each of the three icons at its place and away from it, in Classic and in
--      a theme; a star, and the icon of another place, are as they were; an item for the
--      auction house that a window draws with the coin is at the full size there too.
--   2. The place: open by its window's event or by the interaction manager's, closed by
--      either, and a word of what is so already changes nothing; a loading screen closes a
--      place the game says the toon is not at.
--   3. The buttons: a place that opens or closes has the buttons that show its icon drawn
--      again, and those of the toon's own items whose icon moves, and no other: the place's
--      icon moves, a star in the bags stands still, and a star on what the place offers moves
--      as ever; nothing is refreshed for it; a button that is not on screen is
--      owed its draw, and one whose item has come to have no status is not asked for;
--      during a fight the draws wait for its end, as every draw does.
--
-- Logic only: how large an icon reads on a slot beside a star is for a client to show.
--
-- Real code: the whole addon's item side, CaerdonPlace.lua, the core's drawing and queue.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 29 }
    local ITEMS = {
        [930001] = { name = "Linen Scrap", quality = 1, level = 5, minLevel = 0, type = "Miscellaneous", subType = "Junk",
            stack = 20, price = 5, classID = 15, subClassID = 0 },
    }
    local ART = "Interface\\AddOns\\CaerdonWardrobe\\art\\"

    local function Start()
        local game = H.StockGame(TOON, H.DeepCopy(ITEMS))
        local world = { game = game, at = {}, fighting = false }
        game:Set("C_Item.DoesItemExist", function() return true end)
        game:Set("C_Item.GetItemLink", function() return game.Link(930001) end)
        game:Set("C_Item.GetItemID", function() return 930001 end)
        game:Set("C_Item.IsBound", function() return false end)
        -- The bags hold nothing for the lists a vendor and a mailbox bring to walk: the slots
        -- are asked for one by one below.
        game:Set("C_Container.GetContainerNumSlots", function() return 0 end)
        game:Set("C_Container.GetContainerItemID", function() return nil end)
        game:Set("C_PlayerInteractionManager.IsInteractingWithNpcOfType", function(kind) return world.at[kind] == true end)
        game:Set("InCombatLockdown", function() return world.fighting end)

        local client = H.Client.New({ flavor = "forever", provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        world.defaults = namespace:GetDefaultConfig()
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(world.defaults))

        local TestMixin = {}
        function TestMixin:GetName() return "Test" end
        function TestMixin:Init() end
        function TestMixin:GetTooltipData() return nil end
        function TestMixin:GetDisplayInfo()
            local info = { bindingStatus = { shouldShow = true } }
            for _, key in ipairs(world.hide or {}) do
                info[key] = { shouldShow = false }
            end
            return info
        end
        client.env.CaerdonWardrobe:RegisterFeature(TestMixin)

        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        world.client, world.env, world.place = client, client.env, namespace.Place
        world.core = client.env.CaerdonWardrobe
        world.feature = world.core:GetFeature("Test")
        world.kinds = client.env.Enum.PlayerInteractionType

        -- Widgets made from here on remember what the drawing reads back off them.
        local base = client.frameMeta
        local values = setmetatable({}, { __mode = "k" })
        local function Value(frame)
            local value = values[frame]
            if not value then
                value = {}
                values[frame] = value
            end
            return value
        end
        local stateful = {}
        function stateful:SetTexture(texture) Value(self).texture, Value(self).atlas = texture, nil end
        function stateful:GetTexture() return Value(self).texture end
        function stateful:SetAtlas(atlas) Value(self).atlas, Value(self).texture = atlas, nil end
        function stateful:GetAtlas() return Value(self).atlas end
        function stateful:SetAlpha(alpha) Value(self).alpha = alpha end
        function stateful:GetAlpha() return Value(self).alpha or 1 end
        function stateful:Play() Value(self).playing = true end
        function stateful:Stop() Value(self).playing = false end
        function stateful:Finish() Value(self).playing = false end
        function stateful:IsPlaying() return Value(self).playing == true end
        function stateful:SetPoint(...) Value(self).point = { ... } end
        function stateful:GetPoint()
            local point = Value(self).point
            if point then
                return point[1], point[2], point[3], point[4], point[5]
            end
        end
        function stateful:ClearAllPoints() Value(self).point = nil end
        function stateful:GetFrameStrata() return "MEDIUM" end
        function stateful:SetFrameLevel(level) Value(self).level = level end
        function stateful:GetFrameLevel() return Value(self).level or 3 end
        client.frameMeta = {
            __index = function(frame, key)
                return stateful[key] or base.__index(frame, key)
            end,
        }
        return world
    end

    local function NoErrors(world, label)
        Equal(#world.client.errors, 0, label .. ": no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            Check(false, label .. ": " .. message)
        end
    end

    local function Near(got, wanted, label)
        Check(type(got) == "number" and math.abs(got - wanted) < 1e-6, ("%s (%s, wanted %s)"):format(label, tostring(got), tostring(wanted)))
    end

    -- What the drawing reads off an item, as a plain table.
    local function DrawnItem()
        local data = {}
        function data:GetEquipmentSets() return nil end
        function data:GetHousingInfo() return nil end
        local item = {}
        function item:GetItemData() return data end
        function item:GetEquipLocation() return "INVTYPE_CHEST" end
        function item:GetCaerdonItemType() return "Equipment" end
        function item:HasItemLocationBankOrBags() return true end
        return item
    end

    local function NewButton(world)
        local button = world.client:NewFrame("Button")
        button:SetSize(37, 37)
        button.icon = button:CreateTexture()
        button.icon:SetSize(37, 37)
        return button
    end

    --------------------------------------------------------------------------------------
    -- 1. The drawing
    --------------------------------------------------------------------------------------

    do
        local world = Start()
        local core, client, place = world.core, world.client, world.place
        NoErrors(world, "start")
        Check(place ~= nil, "the place module is loaded with the addon")

        local button, item = NewButton(world), DrawnItem()
        -- The icon's width, its background's, its alpha and its picture.
        local function Draw(status)
            core:SetupCaerdonButton(button, item, world.feature, nil, {})
            core:SetItemButtonStatus(button, item, world.feature, nil, {}, status)
            client:Tick(3)
            local icon = core:GetCaerdonButton(button).mogStatus
            return icon:GetWidth(), icon.mogStatusBackground:GetWidth(), icon:GetAlpha(), icon:GetAtlas() or icon:GetTexture()
        end
        local function At(event)
            client:Fire(event)
        end

        for _, theme in ipairs({ "classic", "sticker" }) do
            world.env.CaerdonWardrobeConfig.Icon.Theme = theme
            local label = theme .. ": "
            local star = Draw("own")
            Equal(star, 20, label .. "a star is at the full size")

            local cases = {
                { status = "sellable", shown = "MERCHANT_SHOW", closed = "MERCHANT_CLOSED", name = "the coin at a vendor" },
                { status = "auction", shown = "AUCTION_HOUSE_SHOW", closed = "AUCTION_HOUSE_CLOSED", name = "the gavel at the auction house" },
                { status = "auctionGoods", shown = "AUCTION_HOUSE_SHOW", closed = "AUCTION_HOUSE_CLOSED",
                    name = "the gavel of trade goods at the auction house" },
                { status = "send", shown = "MAIL_SHOW", closed = "MAIL_CLOSED", name = "the envelope at a mailbox" },
            }
            for _, case in ipairs(cases) do
                local width, background, alpha, picture = Draw(case.status)
                Check(picture ~= nil and picture ~= "", label .. case.name .. ": it is drawn")
                Check(background < 20 and width < 20, label .. case.name .. ": away from there it is smaller than a star")
                At(case.shown)
                Check(place:IsFor(case.status), label .. case.name .. ": the place is for it")
                local widthAt, backgroundAt, alphaAt, pictureAt = Draw(case.status)
                Near(backgroundAt / background, 1.25, label .. case.name .. ": there it is as large as it would be were it prominent")
                Near(widthAt / width, 1.25, label .. case.name .. ": and so is what stands in it")
                Equal(alphaAt, 1, label .. case.name .. ": at the full alpha")
                Equal(pictureAt, picture, label .. case.name .. ": the same picture")
                if theme == "sticker" then
                    Equal(widthAt, star, label .. case.name .. ": which is a star's size")
                end
                -- What the place is not for is as it was.
                Equal(Draw("own"), star, label .. case.name .. ": a star is no larger there")
                for _, other in ipairs(cases) do
                    if other.shown ~= case.shown then
                        Check(not place:IsFor(other.status), label .. case.name .. ": the place is not for " .. other.status)
                    end
                end
                At(case.closed)
                Check(not place:IsFor(case.status), label .. case.name .. ": the place closed, it is for nothing")
                local widthAfter, backgroundAfter, alphaAfter = Draw(case.status)
                Equal(widthAfter, width, label .. case.name .. ": away again it is small again")
                Equal(backgroundAfter, background, label .. case.name .. ": with its background")
                Equal(alphaAfter, alpha, label .. case.name .. ": at the alpha it had")
            end

            -- The icon of another place stays small.
            local coin = Draw("sellable")
            At("MAIL_SHOW")
            Equal(Draw("sellable"), coin, label .. "the coin at a mailbox is as small as anywhere")
            At("MAIL_CLOSED")
            At("AUCTION_HOUSE_SHOW")
            Equal(Draw("sellable"), coin, label .. "and at the auction house")
            -- An item for the auction house in a window that has no auction icon is drawn
            -- with the coin, and is still what the toon came for.
            world.hide = { "auctionIcon" }
            local _, _, _, asCoin = Draw("auction")
            Equal(asCoin, select(4, Draw("sellable")), label .. "an auction item in a window without that icon has the coin")
            local wide = Draw("auction")
            Near(wide / coin, 1.25, label .. "which is at the full size at the auction house")
            world.hide = nil
            At("AUCTION_HOUSE_CLOSED")
        end
        world.env.CaerdonWardrobeConfig.Icon.Theme = "sticker"
        local _, _, _, themed = Draw("auction")
        Equal(themed, ART .. "sticker\\auction.tga", "sticker: the gavel is the theme's picture")
        NoErrors(world, "drawing")
    end

    --------------------------------------------------------------------------------------
    -- 2. The place
    --------------------------------------------------------------------------------------

    do
        local world = Start()
        local client, place, kinds = world.client, world.place, world.kinds
        local function Changes() return place:Describe().changes end
        local function Open() return table.concat(place:Describe().open, ", ") end

        Equal(Open(), "", "place: nowhere at the start")
        Check(not place:IsFor("sellable") and not place:IsFor(nil), "place: and for no status")

        client:Fire("MERCHANT_SHOW")
        Equal(Open(), "a vendor", "place: a vendor by its window's event")
        Equal(Changes(), 1, "place: one change")
        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", kinds.Merchant)
        Equal(Changes(), 1, "place: the interaction manager's word of the same vendor changes nothing")
        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kinds.Merchant)
        Equal(Open(), "", "place: closed by the interaction manager's word")
        client:Fire("MERCHANT_CLOSED")
        Equal(Changes(), 2, "place: the window's event after it changes nothing")

        -- A mailbox on WoW Forever: the interaction manager's word alone closes it.
        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", kinds.MailInfo)
        Equal(Open(), "a mailbox", "place: a mailbox by the interaction manager's word")
        Check(place:IsFor("send"), "place: which is for the envelope")
        client:Fire("MAIL_SHOW")
        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kinds.MailInfo)
        Equal(Open(), "", "place: and closed by it, with no MAIL_CLOSED")

        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", kinds.Auctioneer)
        Equal(Open(), "the auction house", "place: the auction house by the interaction manager's word")
        Check(place:IsFor("auction") and place:IsFor("auctionGoods"), "place: which is for both auction statuses")
        client:Fire("AUCTION_HOUSE_CLOSED")
        Equal(Open(), "", "place: closed by its window's event")

        -- A kind that is no place of these, and no kind at all.
        local before = Changes()
        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", kinds.Banker)
        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", nil)
        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", nil)
        Equal(Changes(), before, "place: another kind of window is none of these")
        Equal(Open(), "", "place: and opens nothing")

        -- A loading screen: the closing word did not come.
        client:Fire("MERCHANT_SHOW")
        world.at[kinds.Merchant] = true
        client:Fire("PLAYER_ENTERING_WORLD", false, false)
        Equal(Open(), "a vendor", "place: a loading screen with the toon still at the vendor leaves it")
        world.at[kinds.Merchant] = false
        client:Fire("PLAYER_ENTERING_WORLD", false, false)
        Equal(Open(), "", "place: one the game says the toon is not at is closed")
        Check(not place:IsFor("sellable"), "place: and is for nothing")
        NoErrors(world, "place")
    end

    --------------------------------------------------------------------------------------
    -- 3. The buttons
    --------------------------------------------------------------------------------------

    do
        local world = Start()
        local core, client, place, env = world.core, world.client, world.place, world.env

        -- A slot whose item has a given status; how often it was judged is how often it was
        -- drawn.
        local function Slot(slot, status)
            local button = NewButton(world)
            local item = env.CaerdonItem:CreateFromBagAndSlot(0, slot)
            item.judged = 0
            function item:GetCaerdonItemType() return "Miscellaneous" end
            function item:IsItemDataCached() return true end
            function item:GetCaerdonStatus()
                self.judged = self.judged + 1
                return true, status, nil, {}, nil
            end
            core:UpdateButton(button, item, world.feature, { bag = 0, slot = slot }, {})
            return { button = button, item = item }
        end
        local function Width(entry)
            return core:GetCaerdonButton(entry.button).mogStatus:GetWidth()
        end
        local function Moves(entry)
            local group = core:GetCaerdonButton(entry.button).mogAnim
            return group ~= nil and group:IsPlaying()
        end
        -- What a place has on offer: an item in no slot of the toon's.
        local function Offer(key, status)
            local button = NewButton(world)
            local item = env.CaerdonItem:CreateFromItemID(930001)
            item.judged = 0
            function item:GetCaerdonItemType() return "Miscellaneous" end
            function item:IsItemDataCached() return true end
            function item:GetCaerdonStatus()
                self.judged = self.judged + 1
                return true, status, nil, {}, nil
            end
            core:UpdateButton(button, item, world.feature, { locationKey = key }, {})
            return { button = button, item = item }
        end
        env.CaerdonWardrobeConfig.Icon.EnableAnimation = true

        local coin, other, star, gavel, letter = Slot(1, "sellable"), Slot(2, "sellable"), Slot(3, "own"),
            Slot(4, "auction"), Slot(5, "send")
        local later, offered = Slot(8, "lowSkill"), Offer("offer-1", "own")
        client:Tick(10)
        Equal(coin.item.judged, 1, "buttons: each slot is drawn once")
        local small = Width(coin)
        Check(small < Width(star), "buttons: the coin is smaller than the star")
        Check(Moves(star) and Moves(offered), "buttons: with the bags alone a star moves, in the bags and on an offer")
        Check(not Moves(coin) and not Moves(gavel) and not Moves(letter), "buttons: and the coin, the gavel and the envelope stand still")
        local generation = core:GetRefreshGeneration()

        client:Fire("MERCHANT_SHOW")
        Equal(coin.item.judged, 1, "buttons: a vendor opens: nothing is drawn within the event")
        client:Tick(10)
        Equal(coin.item.judged, 2, "buttons: the coin is drawn again")
        Equal(other.item.judged, 2, "buttons: and the other coin")
        Equal(Width(coin), Width(star), "buttons: at the star's size")
        Check(Moves(coin) and Moves(other), "buttons: and they move")
        Equal(star.item.judged, 2, "buttons: the star in the bags is drawn again")
        Check(not Moves(star), "buttons: and stands still")
        Equal(Width(star), 20, "buttons: at the size it has")
        Equal(offered.item.judged, 1, "buttons: the star on what the vendor offers is not drawn again")
        Check(Moves(offered), "buttons: and moves as ever")
        Equal(later.item.judged, 1, "buttons: an icon that never moves is not drawn again")
        Equal(gavel.item.judged, 1, "buttons: nor the gavel")
        Equal(letter.item.judged, 1, "buttons: nor the envelope")
        Check(not Moves(gavel) and not Moves(letter), "buttons: which stand still at a vendor")
        Equal(core:GetRefreshGeneration(), generation, "buttons: and nothing was refreshed")
        Equal(place:Describe().asked, 3, "buttons: three buttons were asked for again")

        -- The vendor's goods are drawn once its window is open, and a star among them moves;
        -- one that comes into the bags there stands still.
        local goods, bought = Offer("offer-2", "own"), Slot(9, "own")
        client:Tick(10)
        Check(Moves(goods), "buttons: a star drawn on the vendor's goods while it is open moves")
        Check(not Moves(bought), "buttons: one drawn in the bags meanwhile stands still")

        -- With the animation switched off nothing moves at a place either.
        env.CaerdonWardrobeConfig.Icon.EnableAnimation = false
        core:UpdateButton(coin.button, coin.item, world.feature, { bag = 0, slot = 1 }, {})
        client:Tick(10)
        Check(not Moves(coin), "buttons: with the animation off the coin stands still at the vendor")
        env.CaerdonWardrobeConfig.Icon.EnableAnimation = true
        core:UpdateButton(coin.button, coin.item, world.feature, { bag = 0, slot = 1 }, {})
        client:Tick(10)
        coin.item.judged = 2

        client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", world.kinds.Merchant)
        client:Tick(10)
        Equal(coin.item.judged, 2, "buttons: a second word of the vendor draws nothing")

        client:Fire("MERCHANT_CLOSED")
        client:Tick(10)
        Equal(coin.item.judged, 3, "buttons: the vendor closes: the coin is drawn again")
        Equal(Width(coin), small, "buttons: small again")
        Check(not Moves(coin), "buttons: and still again")
        Equal(star.item.judged, 3, "buttons: the star is drawn again")
        Check(Moves(star), "buttons: and moves again")
        Equal(offered.item.judged, 1, "buttons: the offer still once")
        star.item.judged = 1

        -- The auction house, for both of its statuses and no other.
        local goods = Slot(6, "auctionGoods")
        client:Tick(10)
        client:Fire("AUCTION_HOUSE_SHOW")
        client:Tick(10)
        Equal(gavel.item.judged, 2, "buttons: the auction house opens: the gavel is drawn again")
        Equal(goods.item.judged, 2, "buttons: and the trade goods' gavel")
        Check(Moves(gavel) and Moves(goods), "buttons: and both move")
        Equal(coin.item.judged, 3, "buttons: not the coin")
        Check(not Moves(coin) and not Moves(star), "buttons: the coin and the star stand still there")
        client:Fire("AUCTION_HOUSE_CLOSED")
        client:Tick(10)

        -- A button that was cleared shows nothing and is not asked for.
        core:ClearButton(other.button)
        client:Fire("MERCHANT_SHOW")
        client:Tick(10)
        Equal(other.item.judged, 3, "buttons: a cleared button is not drawn again")
        Equal(coin.item.judged, 4, "buttons: the one that still shows the coin is")
        client:Fire("MERCHANT_CLOSED")
        client:Tick(10)

        -- A button that is not on screen is owed its draw.
        client:SetFrameShown(coin.button, false)
        local judged = coin.item.judged
        client:Fire("MERCHANT_SHOW")
        client:Tick(10)
        Equal(coin.item.judged, judged, "buttons: a button that is not on screen is not drawn")
        client:SetFrameShown(coin.button, true)
        client:Tick(10)
        Equal(coin.item.judged, judged + 1, "buttons: it is as it comes on screen")
        Equal(Width(coin), Width(star), "buttons: at the full size, the toon being at the vendor still")
        client:Fire("MERCHANT_CLOSED")
        client:Tick(10)

        -- A slot whose item has come to have no status shows no coin: it is not asked for.
        local spent = Slot(7, "sellable")
        client:Tick(10)
        function spent.item:GetCaerdonStatus()
            self.judged = self.judged + 1
            return true, nil, nil, {}, nil
        end
        core:UpdateButton(spent.button, spent.item, world.feature, { bag = 0, slot = 7 }, {})
        client:Tick(10)
        judged = spent.item.judged
        local asked = place:Describe().asked
        client:Fire("MERCHANT_SHOW")
        client:Tick(10)
        Equal(spent.item.judged, judged, "buttons: a slot that no longer has the coin is not drawn again")
        Equal(place:Describe().asked, asked + 3, "buttons: the one coin left and the two stars in the bags are all that was asked for")
        client:Fire("MERCHANT_CLOSED")
        client:Tick(10)

        -- In a fight the queue draws nothing: the draws come at its end.
        judged = letter.item.judged
        world.fighting = true
        client:Fire("MAIL_SHOW")
        client:Tick(10)
        Check(place:IsFor("send"), "buttons: in a fight the place is open all the same")
        Equal(letter.item.judged, judged, "buttons: and nothing is drawn while it lasts")
        world.fighting = false
        client:Fire("PLAYER_REGEN_ENABLED")
        client:Tick(10)
        Equal(letter.item.judged, judged + 1, "buttons: the envelope is drawn again as the fight ends, once")
        Equal(Width(letter), Width(star), "buttons: at the star's size")
        Check(Moves(letter) and not Moves(star), "buttons: the envelope moves at the mailbox and the star does not")
        NoErrors(world, "buttons")
    end
end
