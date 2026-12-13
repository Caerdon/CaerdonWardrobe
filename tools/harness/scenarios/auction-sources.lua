-- Where the auction module takes a price from: Auctionator, Daylight UI's Auction House, or
-- both, and then the one whose sighting of the item is the newer.
--
-- Auctionator keeps the day of a sighting and Daylight UI the moment. So the scenario sets the
-- clock six hours into one of Auctionator's days and moves Daylight UI's moment about it: the
-- same day (which cannot be told apart, and is Daylight UI's), the day before, the day after;
-- then the same without the moment Auctionator's days begin at, where only a full day's
-- distance is certain. Then what each source's reading is worth when the other has less to go
-- on, the price that is judged by (a piece with a random suffix has one of its own, which
-- Daylight UI is asked for by the piece's link), and the refresh each source's news asks for.
--
-- The game is hand-made: one trade good, and two price addons that answer what the scenario
-- sets, in the shape their own code has (Auctionator's API table and its Constants;
-- DaylightUI.AuctionPrices with Item, Shown and Offer by item ID, and DaylightUI.On).
--
-- Real code: the addon's item side and core, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Rogue", classFile = "ROGUE", race = "Human",
        faction = "Alliance", level = 10 }
    local MEAT = 950001
    local ITEMS = { [MEAT] = { name = "Chunk of Test Meat", quality = 1, level = 1, minLevel = 0, type = "Tradeskill",
        subType = "Meat", stack = 20, price = 10, classID = 7, subClassID = 8 } }

    local HOUR, DAY = 3600, 86400
    local NOW = 1700000000
    -- Auctionator's days begin here: the clock is six hours into its day 100.
    local DAY_ZERO = NOW - 100 * DAY - 6 * HOUR

    -- A world: a client with the price addons asked for, and what they answer.
    local function World(withAuctionator, withDaylight)
        local world = {
            auctionator = { price = 300, age = 0 },
            daylight = { item = 300, shown = 300, ago = 2 * HOUR, quantity = 7, asked = {}, byLink = {} },
            listeners = {}, refreshes = {},
        }
        local game = H.StockGame(TOON, ITEMS)
        game:Set("C_Item.GetItemCount", function() return 2 end)
        if withAuctionator then
            game:Set("Auctionator.API.v1.GetAuctionPriceByItemLink", function() return world.auctionator.price end)
            game:Set("Auctionator.API.v1.GetAuctionAgeByItemLink", function() return world.auctionator.age end)
            game:Set("Auctionator.API.v1.RegisterForDBUpdate", function(_, callback) world.listeners.auctionator = callback end)
            game:Set("Auctionator.Constants.SCAN_DAY_0", DAY_ZERO)
        end
        if withDaylight then
            local function SeenAt()
                return world.client.env.GetServerTime() - world.daylight.ago
            end
            game:Set("DaylightUI.API.major", 1)
            -- Asked by a link, each call answers with what the scenario set for links
            -- (byLink), and by an ID with the rest.
            local function Answers(asked)
                return type(asked) == "string" and world.daylight.byLink or world.daylight
            end
            game:Set("DaylightUI.AuctionPrices.Item", function(asked)
                world.daylight.asked[#world.daylight.asked + 1] = asked
                if world.daylight.fails then
                    error("no prices today")
                end
                if Answers(asked).item then
                    return Answers(asked).item, SeenAt()
                end
            end)
            game:Set("DaylightUI.AuctionPrices.Shown", function(asked)
                if Answers(asked).shown then
                    return Answers(asked).shown, SeenAt(), true
                end
                return nil, nil, true
            end)
            game:Set("DaylightUI.AuctionPrices.Offer", function(asked)
                if Answers(asked).item then
                    return Answers(asked).item, SeenAt(), world.daylight.quantity
                end
            end)
            game:Set("DaylightUI.On", function(name, callback) world.listeners[name] = callback end)
        end

        local client = H.Client.New({ flavor = "forever", provider = game, serverTime = NOW })
        game.client = client
        world.client, world.game = client, game
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        Equal(#client.errors, 0, "start: no error reached the error handler")

        local env = client.env
        world.env, world.auction = env, env.CaerdonAuctionValue
        local core = env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(reason, detail, ...)
            world.refreshes[#world.refreshes + 1] = tostring(reason) .. ": " .. tostring(detail)
            return refreshItems(self, reason, detail, ...)
        end

        -- The module's word on two of the meat, or on two of what another link names.
        function world.Info(link)
            return world.auction:GetItemAuctionInfo(link or game.Link(MEAT), 10, nil, { stackable = true, quantity = 2 })
        end
        function world.Status()
            local item = env.CaerdonItem:CreateFromItemID(MEAT)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            local ready, status = item:GetCaerdonStatus()
            return ready and (status or "") or "<not ready>"
        end
        return world
    end

    local function Reading(info, source)
        for _, reading in ipairs(info.readings or {}) do
            if reading.source == source then
                return reading
            end
        end
    end

    --------------------------------------------------------------------------------------
    -- Both sources: the newer sighting
    --------------------------------------------------------------------------------------

    local both = World(true, true)
    local a, d = both.auctionator, both.daylight

    -- Told apart by price: Auctionator's 300 is worth listing two of, Daylight UI's 20 is not.
    local function Taken(auctionatorAge, daylightAgo)
        a.price, a.age = 300, auctionatorAge
        d.item, d.shown, d.ago = 20, 20, daylightAgo
        local info = both.Info()
        return info.source .. " / " .. tostring(info.sourceReason), info
    end
    local CLOSE = "Daylight UI / sightings too close to tell which is newer"

    local taken, info = Taken(0, 2 * HOUR)
    Equal(taken, CLOSE, "same day: both seen today is Daylight UI's")
    Equal(info.shouldAuction, false, "same day: and its price is the one judged by")
    Equal(info.lastPrice, 20, "same day: with its price as the last seen")
    Equal(#info.readings, 2, "same day: both readings are kept for the export")
    Equal(Reading(info, "Auctionator").price, 300, "same day: Auctionator's with its own price")
    Equal(d.asked[#d.asked], MEAT, "same day: Daylight UI is asked by the item's ID")

    taken, info = Taken(0, 8 * HOUR)
    Equal(taken, "Auctionator / the newer sighting", "day before: Daylight UI saw it yesterday, Auctionator today")
    Equal(info.shouldAuction, true, "day before: and Auctionator's price is the one judged by")
    Equal(Taken(1, 2 * HOUR), "Daylight UI / the newer sighting", "day after: Daylight UI saw it today, Auctionator yesterday")
    Equal(Taken(1, 20 * HOUR), CLOSE, "yesterday: both seen yesterday is Daylight UI's")
    Equal(Taken(1, 50 * HOUR), "Auctionator / the newer sighting", "two days: Daylight UI's from two days back is the older")
    Equal(Taken(3, 50 * HOUR), "Daylight UI / the newer sighting", "two days: and the newer against Auctionator's of three days back")

    -- Without the moment Auctionator's days begin at, its sighting may lie anywhere within a
    -- day of its age.
    both.game:Set("Auctionator.Constants.SCAN_DAY_0", nil)
    Equal(Taken(0, 8 * HOUR), CLOSE, "no day start: eight hours against today cannot be told")
    Equal(Taken(0, 25 * HOUR), "Auctionator / the newer sighting", "no day start: more than a day against today can")
    Equal(Taken(2, 20 * HOUR), "Daylight UI / the newer sighting", "no day start: under a day against two days can")
    Equal(Taken(2, 30 * HOUR), CLOSE, "no day start: thirty hours against two days cannot")
    both.game:Set("Auctionator.Constants.SCAN_DAY_0", DAY_ZERO)

    --------------------------------------------------------------------------------------
    -- Both sources: one has less to go on
    --------------------------------------------------------------------------------------

    a.price, a.age, d.item, d.shown, d.ago = nil, 0, 300, 300, 2 * HOUR
    info = both.Info()
    Equal(info.source .. " / " .. info.sourceReason, "Daylight UI / the only one that has seen it", "unseen: Auctionator has never seen it")
    Equal(info.shouldAuction, true, "unseen: Daylight UI's price is judged by")

    a.price, a.age, d.item, d.shown = 300, 5, nil, nil
    info = both.Info()
    Equal(info.source .. " / " .. info.sourceReason, "Auctionator / the only one that has seen it", "unseen: Daylight UI has never seen it")
    Equal(info.shouldAuction, true, "unseen: Auctionator's price is judged by")
    Equal(Reading(info, "Daylight UI").reason, "never seen on the auction house", "unseen: and Daylight UI's reading says so")

    -- A newer sighting that is past the limit of days is no price to judge by.
    a.price, a.age, d.item, d.shown, d.ago = 300, 9, 20, 20, 3 * DAY
    Equal(both.Info().source .. " / " .. both.Info().sourceReason, "Daylight UI / the only one with a price recent enough",
        "too old: Auctionator's of nine days back is passed over")
    a.age, d.ago = 3, 9 * DAY
    Equal(both.Info().source .. " / " .. both.Info().sourceReason, "Auctionator / the only one with a price recent enough",
        "too old: so is Daylight UI's")
    a.age, d.ago = 12, 9 * DAY
    info = both.Info()
    Equal(info.source, "Daylight UI", "too old: with both past the limit the newer one speaks")
    Equal(info.reason, "price is 9 days old (limit 7)", "too old: and says how old")
    Equal(info.shouldAuction, false, "too old: nothing is listed on it")

    a.price, a.age = 300, nil
    d.item, d.shown, d.ago = nil, nil, 2 * HOUR
    info = both.Info()
    Equal(info.reason, "price has no recent scan behind it", "no age: Auctionator's price without an age is none to judge by")

    -- An error in the other addon is that source's and nobody else's.
    a.price, a.age, d.item, d.shown, d.ago = 300, 0, 20, 20, 2 * HOUR
    d.fails = true
    info = both.Info()
    Equal(info.source, "Auctionator", "error: Auctionator is taken when Daylight UI's call fails")
    Check(tostring(Reading(info, "Daylight UI").reason):find("price lookup failed", 1, true) ~= nil, "error: and the reading says that it did")
    d.fails = nil

    --------------------------------------------------------------------------------------
    -- Daylight UI's price
    --------------------------------------------------------------------------------------

    -- The lower of what was last seen and what it takes the item to go for.
    a.price = nil
    d.shown, d.item, d.ago = 500, 300, 2 * DAY
    info = both.Info()
    Equal(info.lastPrice, 500, "price: the last seen price is the one its tooltip shows")
    Equal(info.price, 300, "price: its usual price is taken where that is lower")
    d.shown, d.item = 300, 500
    Equal(both.Info().price, 300, "price: and the last seen where that is")
    Equal(both.Info().maxAvailable, 7, "price: how many were for sale is kept for the export")
    Equal(both.Info().ageDays, 2, "price: with its age in whole days")

    -- A piece with a random suffix has a price of its own, which Daylight UI gives for the
    -- piece's link; by the item's ID it gives the cheapest of every suffix. A Forever link
    -- names the suffix as a bonus ID, a classic one in a field of its own.
    -- The count of bonus IDs is the link's thirteenth field, as in the link Auctionator builds
    -- to ask the client for a suffix's name ("item:<id>" and twelve colons, then "1:<bonus>").
    local BONUS_LINK = "|cnIQ2:|Hitem:950001::::::::10::::1:1234:::|h[Chunk of Test Meat of the Bear]|h|r"
    local SUFFIX_LINK = "|cnIQ2:|Hitem:950001::::::-15::10:::::::::|h[Chunk of Test Meat of the Bear]|h|r"
    d.shown, d.item, d.ago = 20, 20, 2 * HOUR
    d.byLink.shown, d.byLink.item = 300, 300
    info = both.Info(BONUS_LINK)
    Equal(d.asked[#d.asked], BONUS_LINK, "suffix: a link with a bonus ID is asked by link")
    Equal(info.price, 300, "suffix: and the price is that suffix's")
    Equal(info.variantLink, true, "suffix: the export says the link is of one variant")
    Equal(both.Info(SUFFIX_LINK).price, 300, "suffix: so is a link with a suffix of the classic kind")
    info = both.Info()
    Equal(d.asked[#d.asked], MEAT, "suffix: a link with neither is asked by ID")
    Equal(info.price, 20, "suffix: and has the item's price")

    -- A suffix Daylight UI cannot place yet: Shown answers nothing, Item the cheapest of all.
    d.byLink.shown, d.byLink.item = nil, 20
    info = both.Info(BONUS_LINK)
    Equal(info.price, nil, "unplaced: the cheapest of every suffix is not this piece's price")
    Equal(info.reason, "never seen on the auction house", "unplaced: it has not been seen")
    d.byLink.shown, d.byLink.item = nil, nil

    -- Its API before 1.18 has no Shown.
    both.game:Set("DaylightUI.AuctionPrices.Shown", nil)
    d.item = 420
    info = both.Info()
    Equal(info.lastPrice, 420, "no Shown: Item's price is the last seen")
    Equal(info.price, 420, "no Shown: and the one judged by")
    d.byLink.item = 300
    Equal(both.Info(BONUS_LINK).price, nil, "no Shown: a piece with a suffix has no price then")
    d.byLink.item = nil

    -- Another major version of its API is left alone.
    a.price, a.age = 300, 0
    both.game:Set("DaylightUI.API.major", 2)
    info = both.Info()
    Equal(info.source .. " / " .. info.sourceReason, "Auctionator / the only source loaded", "major: Daylight UI is not read")
    Equal(#info.readings, 1, "major: and has no reading")
    both.game:Set("DaylightUI.API.major", 1)

    --------------------------------------------------------------------------------------
    -- News of prices
    --------------------------------------------------------------------------------------

    local sources = {}
    for _, source in ipairs(both.auction:GetDebugState().sources) do
        sources[#sources + 1] = source.name .. (source.registered and " registered" or " not registered")
    end
    Equal(table.concat(sources, ", "), "Auctionator registered, Daylight UI registered", "news: both sources are listened to")
    Check(type(both.listeners.AuctionPricesChanged) == "function", "news: Daylight UI by its event for changed prices")

    both.refreshes = {}
    both.listeners.AuctionPricesChanged()
    Equal(#both.refreshes, 0, "news: nothing is refreshed at once")
    both.client:Tick(30)
    Equal(table.concat(both.refreshes, " | "), "auction prices: Daylight UI", "news: Daylight UI's is one refresh that names it")

    -- One visit to the auction house is news from both, several times over.
    both.refreshes = {}
    both.listeners.auctionator()
    both.listeners.AuctionPricesChanged()
    both.listeners.auctionator()
    both.client:Tick(30)
    Equal(table.concat(both.refreshes, " | "), "auction prices: Auctionator, Daylight UI", "news: both in one burst are one refresh")

    both.refreshes = {}
    both.env.CaerdonWardrobeConfig.Icon.ShowAuctionValue = false
    both.listeners.AuctionPricesChanged()
    both.client:Tick(30)
    Equal(#both.refreshes, 0, "news: none with the auction icon switched off")
    Equal(#both.client.errors, 0, "both: no error reached the error handler")

    --------------------------------------------------------------------------------------
    -- One source, or none
    --------------------------------------------------------------------------------------

    local daylightOnly = World(false, true)
    Equal(daylightOnly.auction:IsAvailable(), true, "Daylight UI alone: there is a price source")
    info = daylightOnly.Info()
    Equal(info.source .. " / " .. info.sourceReason, "Daylight UI / the only source loaded", "Daylight UI alone: it is the source")
    Equal(daylightOnly.Status(), "auctionGoods", "Daylight UI alone: two of the meat get the auction icon")
    daylightOnly.daylight.item, daylightOnly.daylight.shown = 20, 20
    daylightOnly.listeners.AuctionPricesChanged()
    daylightOnly.client:Tick(30)
    Equal(daylightOnly.Status(), "", "Daylight UI alone: and lose it when its price falls")
    Equal(#daylightOnly.client.errors, 0, "Daylight UI alone: no error reached the error handler")

    local neither = World(false, false)
    Equal(neither.auction:IsAvailable(), false, "neither: there is no price source")
    info = neither.Info()
    Check(info.shouldAuction == false and info.source == nil and tostring(info.reason):find("no price source", 1, true) ~= nil,
        "neither: and the verdict says so")
    Equal(neither.Status(), "", "neither: the meat gets no icon")
    Equal(#neither.client.errors, 0, "neither: no error reached the error handler")
end
