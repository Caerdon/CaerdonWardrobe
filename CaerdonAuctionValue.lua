-- Auction value for items the addon would otherwise call "sellable".
--
-- Answers one question: is listing this on the auction house worth more than vendoring it?
-- Prices come from Auctionator and from Daylight UI's Auction House (both optional, detected at
-- runtime; "Price sources" below says which of the two is taken). Nothing here knows how often
-- an item actually sells: both record listings (the lowest price seen), never sales. The
-- verdict therefore leans on three things instead:
--
--   1. A cautious price: the lower of the last seen price and the source's usual one (for
--      Auctionator the median of the recent daily lows), so one silly listing on a thin
--      market does not decide it.
--   2. The deposit counted more than once (DEPOSIT_RISK_MULTIPLIER), which is the same as
--      assuming most listings of this kind need more than one attempt.
--   3. A required profit that scales with the vendor value and the toon's level.
--
--   profit   = quantity * (price * (1 - AH cut) - vendor price) - deposit * risk multiplier
--   required = clamp(vendor value * margin, floor, MAX_REQUIRED_PROFIT)
--   auction when profit >= required
--
-- Two rule sets (RULES): single items such as gear are slow, one-off sales, so the deposit
-- counts twice and the profit has to match the vendor value. Stackable goods are fungible and
-- trade at a well-defined price, so the deposit counts once, a quarter of the vendor value is
-- margin enough, and the whole quantity owned is judged as one trip. A pile that is spare while
-- other piles of its item are kept is judged on the spare piles alone
-- (CaerdonItemMixin:GetAuctionQuantity).
--
-- CaerdonItemMixin:GetAuctionValueInfo() is the entry point for callers; the Debug Frame export
-- prints every number behind a verdict ("[Auction Value]").

local ADDON_NAME, NS = ...

CaerdonAuctionValue = {}

local CALLER_ID = "CaerdonWardrobe"

-- The auction house keeps this share of a successful sale.
local AH_CUT = 0.05
-- A price older than this many days is ignored.
local MAX_PRICE_AGE_DAYS = 7
-- Daily lows from this many days back feed the median, once at least MIN_HISTORY_DAYS exist.
local HISTORY_WINDOW_DAYS = 14
local MIN_HISTORY_DAYS = 3

-- Deposit model until the auction house has shown a real one (see RecordDepositSample):
-- the larger of a flat minimum and a share of the vendor price.
local DEFAULT_MIN_DEPOSIT = 100 -- 1s
local DEFAULT_DEPOSIT_RATE = 0.15
-- depositRisk: a deposit is only lost when the listing expires; counting it twice assumes
--   roughly one listing in three sells.
-- margin: share of the vendor value the profit has to reach (before the floor and the cap).
local RULES = {
    single = { name = "single item", depositRisk = 2, margin = 1 },
    stack = { name = "stackable", depositRisk = 1, margin = 0.25 }
}

-- "Worth the trip" floor in copper for the automatic setting: FLOOR_PER_LEVEL a level.
local FLOOR_PER_LEVEL = 25
local MIN_FLOOR = 100
-- Past this profit the "at least double the vendor value" rule stops growing.
local MAX_REQUIRED_PROFIT = 10000 -- 1g

-- Scans report prices in bursts; one refresh covers them.
local REFRESH_DELAY = 1

-- The price sources, in the order the export lists them.
local AUCTIONATOR, DAYLIGHT = "Auctionator", "Daylight UI"
local SOURCES = { AUCTIONATOR, DAYLIGHT }

local providerState = {
    [AUCTIONATOR] = { registered = false, error = nil, lastUpdate = nil, updateCount = 0 },
    [DAYLIGHT] = { registered = false, error = nil, lastUpdate = nil, updateCount = 0 }
}

-- Stackable items judged since the last full refresh (see OnBagsChanged): by item ID where the
-- verdict is for everything owned, by item ID and "|spare" where it is for the spare piles.
local trackedStacks = {}

local function GetAuctionatorAPI()
    local auctionator = _G.Auctionator
    local api = auctionator and auctionator.API and auctionator.API.v1
    if api and api.GetAuctionPriceByItemLink then
        return api
    end
    return nil
end

-- What Daylight UI's Auction House knows, as it publishes it for other addons
-- (DaylightUI.AuctionPrices, its API.md; promised within a major version of its API, so with
-- another one it is left alone). The table is not there while that module is off or another
-- addon of Daylight's owns the auction house, and is put there at login, so it is looked for
-- at each call.
local function GetDaylightPrices()
    local daylight = _G.DaylightUI
    if type(daylight) ~= "table" then
        return nil
    end
    local api, prices = daylight.API, daylight.AuctionPrices
    if type(api) == "table" and api.major == 1 and type(prices) == "table" and type(prices.Item) == "function" then
        return prices
    end
    return nil
end

-- The addons whose own price lines are on item tooltips now, by name (SOURCES' names), an
-- empty list where none are. The rows the addon would add of the same prices are left out
-- then (features/Tooltip.lua: AddPrices, and the prices in a Waylaid Crate's rows for Daylight
-- UI, which prices a crate's bundles under its tooltip), and the settings page says so.
--   Daylight UI   AuctionPrices.Shown's third value (its API.md, 1.18): whether the player has
--                 its price lines switched on, answered for an item never seen too
--   Auctionator   its own settings for the auction and the vendor line. Not part of the API
--                 it promises (Auctionator.API.v1), so read behind checks and a pcall: where
--                 the names are gone it counts as off.
local PRICE_LINES_PROBE_ITEM = 6948
function CaerdonAuctionValue:GetOtherPriceLines()
    local list = {}
    local auctionator = _G.Auctionator
    local config = type(auctionator) == "table" and auctionator.Config or nil
    if type(config) == "table" and type(config.Get) == "function" and type(config.Options) == "table" then
        local ok, on = pcall(function()
            return config.Get(config.Options.AUCTION_TOOLTIPS) == true or config.Get(config.Options.VENDOR_TOOLTIPS) == true
        end)
        if ok and on then
            list[#list + 1] = AUCTIONATOR
        end
    end
    local prices = GetDaylightPrices()
    if prices and type(prices.Shown) == "function" then
        local ok, _, _, on = pcall(prices.Shown, PRICE_LINES_PROBE_ITEM)
        if ok and on == true then
            list[#list + 1] = DAYLIGHT
        end
    end
    return list
end

-- Whether one of them is on: "Auctionator" or "Daylight UI".
function CaerdonAuctionValue:HasOtherPriceLines(source)
    for _, name in ipairs(self:GetOtherPriceLines()) do
        if name == source then
            return true
        end
    end
    return false
end

function CaerdonAuctionValue:IsAvailable()
    return GetAuctionatorAPI() ~= nil or GetDaylightPrices() ~= nil
end

local function GetSavedData()
    if type(CaerdonAuctionData) ~= "table" then
        CaerdonAuctionData = {}
    end
    return CaerdonAuctionData
end

-- Estimated deposit for one listing of an item with this vendor price.
-- Returns the deposit and "measured" / "default" for where the model came from.
function CaerdonAuctionValue:EstimateDeposit(vendorPrice)
    local data = GetSavedData()
    local rate = data.depositRate or DEFAULT_DEPOSIT_RATE
    local minDeposit = data.minDeposit or DEFAULT_MIN_DEPOSIT
    local deposit = math.max(minDeposit, math.floor(rate * (vendorPrice or 0) + 0.5))
    return deposit, (data.depositRate and "measured" or "default")
end

-- Called with the item placed in the auction house sell slot: the one moment the client will
-- tell us a real deposit. Keeps the deposit-to-vendor-price ratio and the smallest deposit seen.
function CaerdonAuctionValue:RecordDepositSample(itemLocation)
    if not (C_AuctionHouse and C_AuctionHouse.CalculateItemDeposit) then
        return
    end
    if not itemLocation or not C_Item.DoesItemExist(itemLocation) then
        return
    end

    local itemLink = C_Item.GetItemLink(itemLocation)
    local vendorPrice = itemLink and select(11, C_Item.GetItemInfo(itemLink))
    if type(vendorPrice) ~= "number" then
        return
    end

    -- Duration 2 is the middle option (8h on WoW Forever, 24h on retail).
    local ok, deposit = pcall(C_AuctionHouse.CalculateItemDeposit, itemLocation, 2, 1)
    if not ok or type(deposit) ~= "number" or deposit <= 0 then
        return
    end

    local data = GetSavedData()
    data.minDeposit = math.min(data.minDeposit or DEFAULT_MIN_DEPOSIT, deposit)

    -- A deposit sitting on the minimum says nothing about the rate.
    if vendorPrice > 0 and (deposit > data.minDeposit or deposit < DEFAULT_MIN_DEPOSIT) then
        local rate = deposit / vendorPrice
        if rate >= 0.01 and rate <= 5 then
            local changed = data.depositRate == nil or math.abs(data.depositRate - rate) > 0.005
            data.depositRate = rate
            if changed and CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
                CaerdonWardrobe:RefreshItems("auction deposit")
            end
        end
    end

    data.lastSample = {
        itemID = C_Item.GetItemID(itemLocation),
        vendorPrice = vendorPrice,
        deposit = deposit,
        time = time()
    }
end

-- The floor in copper and whether it came from the level ("auto") or the setting ("fixed").
function CaerdonAuctionValue:GetProfitFloor()
    local setting = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon and
        CaerdonWardrobeConfig.Icon.AuctionMinProfit
    local fixed = tonumber(setting)
    if fixed then
        return fixed, "fixed"
    end
    local level = UnitLevel("player") or 1
    return math.max(MIN_FLOOR, level * FLOOR_PER_LEVEL), "auto"
end

local function Median(values)
    table.sort(values)
    local count = #values
    if count == 0 then
        return nil
    end
    if count % 2 == 1 then
        return values[(count + 1) / 2]
    end
    return math.floor((values[count / 2] + values[count / 2 + 1]) / 2)
end

-- Daily listing history. Not part of Auctionator's public API, so every step is checked and
-- pcall'd; when it is missing the verdict simply runs on the last seen price.
local function GetHistory(itemLink)
    local auctionator = _G.Auctionator
    local database = auctionator and auctionator.Database
    local utilities = auctionator and auctionator.Utilities
    if not (database and database.GetPriceHistory and utilities and utilities.DBKeyFromLink) then
        return nil
    end

    -- The callback runs immediately when the item is cached, which it is by the time an item
    -- has a status.
    local dbKeys
    pcall(utilities.DBKeyFromLink, itemLink, function(keys)
        dbKeys = keys
    end)
    if type(dbKeys) ~= "table" then
        return nil
    end

    for _, dbKey in ipairs(dbKeys) do
        local ok, history = pcall(database.GetPriceHistory, database, dbKey)
        if ok and type(history) == "table" and #history > 0 then
            return history, dbKey
        end
    end
    return nil
end

local function SummarizeHistory(history)
    local newestDay
    for _, entry in ipairs(history) do
        local day = tonumber(entry.rawDay)
        if day and (not newestDay or day > newestDay) then
            newestDay = day
        end
    end
    if not newestDay then
        return nil
    end

    local lows = {}
    local maxAvailable
    for _, entry in ipairs(history) do
        local day = tonumber(entry.rawDay)
        if day and day > newestDay - HISTORY_WINDOW_DAYS and type(entry.minSeen) == "number" then
            lows[#lows + 1] = entry.minSeen
            if type(entry.available) == "number" and (not maxAvailable or entry.available > maxAvailable) then
                maxAvailable = entry.available
            end
        end
    end

    return {
        daysSeen = #lows,
        medianLow = #lows >= MIN_HISTORY_DAYS and Median(lows) or nil,
        maxAvailable = maxAvailable
    }
end

-- Whether the link is of one variant of its item: it names a random suffix (its seventh
-- field, the classic way) or carries bonus IDs (the count in its thirteenth, which is how a
-- Forever link says "of the Bear"). Such a piece has a price of its own in both sources.
local function IsVariantLink(itemLink)
    local fields = itemLink:match("item:([%-%d:]*)")
    if not fields then
        return false
    end
    local suffix = tonumber((select(7, strsplit(":", fields))))
    local bonusCount = tonumber((select(13, strsplit(":", fields))))
    return (suffix ~= nil and suffix ~= 0) or (bonusCount ~= nil and bonusCount > 0)
end

-- Price sources
--
-- A reading is one source's word on one item, nil when the source is not there:
--   source: its name
--   lastPrice: the lowest price at its newest sighting
--   usualPrice: what it takes the item to go for over the last days, where it has that
--   ageDays: whole days since that sighting; seenAt and ageSeconds where it knows the moment
--   price: the price to judge by, when the sighting is recent enough to judge by at all
--   reason: why there is none
--
-- Where both sources have the item, the newer sighting is judged by. Auctionator keeps the day
-- of a sighting and Daylight UI the moment, so two sightings of one day cannot be told apart:
-- Daylight UI's is taken then.

local function Limit(reading)
    if not reading.ageDays then
        reading.reason = "price has no recent scan behind it"
    elseif reading.ageDays > MAX_PRICE_AGE_DAYS then
        reading.reason = string.format("price is %d days old (limit %d)", reading.ageDays, MAX_PRICE_AGE_DAYS)
    else
        reading.price = reading.usualPrice and math.min(reading.lastPrice, reading.usualPrice) or reading.lastPrice
    end
    return reading
end

-- Auctionator: its public API for the last seen price and its age in days, its listing history
-- for the median of the daily lows.
local function ReadAuctionator(itemLink)
    local api = GetAuctionatorAPI()
    if not api then
        return nil
    end
    local reading = { source = AUCTIONATOR }

    local ok, lastPrice = pcall(api.GetAuctionPriceByItemLink, CALLER_ID, itemLink)
    if not ok then
        reading.reason = "price lookup failed: " .. tostring(lastPrice)
        return reading
    end
    if type(lastPrice) ~= "number" or lastPrice <= 0 then
        reading.reason = "never seen on the auction house"
        return reading
    end
    reading.lastPrice = lastPrice

    if api.GetAuctionAgeByItemLink then
        local ageOk, age = pcall(api.GetAuctionAgeByItemLink, CALLER_ID, itemLink)
        if ageOk and type(age) == "number" then
            reading.ageDays = age
        end
    end

    local history, dbKey = GetHistory(itemLink)
    if history then
        reading.dbKey = dbKey
        local summary = SummarizeHistory(history)
        if summary then
            reading.daysSeen = summary.daysSeen
            reading.usualPrice = summary.medianLow
            reading.maxAvailable = summary.maxAvailable
        end
    end
    return Limit(reading)
end

-- Daylight UI: three calls of its published table.
--   Shown: the lowest buyout of the newest sighting, however old (since its API 1.18)
--   Item: the same while the sighting is under twelve hours old, its usual market value after
--   Offer: how many were for sale at that sighting
-- So a sighting of the last twelve hours has no usual price to be held against: Daylight UI
-- takes it for the market as it is.
--
-- Its documentation names the item's ID to ask by, and by ID a piece with a random suffix is
-- answered with the cheapest of every suffix. Its calls take the piece's link as well, and
-- answer with the price of that suffix, so a link of one variant is asked by link. Then only
-- Shown's price counts: for a suffix Daylight UI cannot place yet Shown answers nothing,
-- where Item answers with the price of the cheapest.
local function ReadDaylight(itemLink)
    local prices = GetDaylightPrices()
    if not prices then
        return nil
    end
    local reading = { source = DAYLIGHT }

    local itemID = tonumber(itemLink:match("item:(%d+)"))
    if not itemID then
        reading.reason = "not an item it keeps a price for"
        return reading
    end
    local byLink = IsVariantLink(itemLink)
    local asked = byLink and itemLink or itemID
    reading.dbKey = byLink and (itemID .. ", asked by link") or tostring(itemID)

    local ok, itemPrice, itemSeenAt = pcall(prices.Item, asked)
    if not ok then
        reading.reason = "price lookup failed: " .. tostring(itemPrice)
        return reading
    end
    local lastPrice, seenAt
    if type(prices.Shown) == "function" then
        local shownOk, shownPrice, shownAt = pcall(prices.Shown, asked)
        if shownOk then
            lastPrice, seenAt = shownPrice, shownAt
        end
    end
    if not byLink and (type(lastPrice) ~= "number" or lastPrice <= 0) then
        lastPrice, seenAt = itemPrice, itemSeenAt
    end
    if type(lastPrice) ~= "number" or lastPrice <= 0 then
        reading.reason = "never seen on the auction house"
        return reading
    end
    reading.lastPrice = lastPrice
    if type(itemPrice) == "number" and itemPrice > 0 then
        reading.usualPrice = itemPrice
    end

    if type(seenAt) == "number" then
        reading.seenAt = seenAt
        reading.ageSeconds = math.max(0, GetServerTime() - seenAt)
        reading.ageDays = math.floor(reading.ageSeconds / 86400)
    end
    if type(prices.Offer) == "function" then
        local offerOk, _, _, quantity = pcall(prices.Offer, asked)
        if offerOk and type(quantity) == "number" then
            reading.maxAvailable = quantity
        end
    end
    return Limit(reading)
end

-- Which of two sightings is the newer: 1 for Auctionator's, -1 for Daylight UI's, 0 where that
-- cannot be told. Auctionator's days begin at a moment of its own (Constants.SCAN_DAY_0, no part
-- of its API), and with it the question is on which of those days Daylight UI's moment lies.
-- Without it Auctionator's sighting is anywhere within a day of its age.
local function CompareSightings(auctionator, daylight)
    local constants = _G.Auctionator and _G.Auctionator.Constants
    local dayZero = type(constants) == "table" and constants.SCAN_DAY_0
    if type(dayZero) == "number" then
        local auctionatorDay = math.floor((time() - dayZero) / 86400) - auctionator.ageDays
        local daylightDay = math.floor((daylight.seenAt - dayZero) / 86400)
        return auctionatorDay > daylightDay and 1 or auctionatorDay < daylightDay and -1 or 0
    end
    if daylight.ageSeconds >= (auctionator.ageDays + 1) * 86400 then
        return 1
    elseif daylight.ageSeconds <= (auctionator.ageDays - 1) * 86400 then
        return -1
    end
    return 0
end

-- How much a reading has to go on: a price to judge by, a price with an age, a price, nothing.
local function Standing(reading)
    return reading.price and 3 or (reading.lastPrice and reading.ageDays) and 2 or reading.lastPrice and 1 or 0
end

-- The reading to judge by, and why that one. The one that has more to go on comes first; with
-- as much on both sides, the newer sighting.
local function ChooseReading(auctionator, daylight)
    if not (auctionator and daylight) then
        return auctionator or daylight, "the only source loaded"
    end
    local a, d = Standing(auctionator), Standing(daylight)
    if a ~= d then
        local chosen = a > d and auctionator or daylight
        if math.min(a, d) == 0 then
            return chosen, "the only one that has seen it"
        end
        return chosen, chosen.price and "the only one with a price recent enough" or "the only one with an age"
    end
    if a < 2 then
        return daylight, "neither has an age to compare"
    end
    local newer = CompareSightings(auctionator, daylight)
    if newer == 0 then
        return daylight, "sightings too close to tell which is newer"
    end
    return newer > 0 and auctionator or daylight, "the newer sighting"
end

-- Everything behind the verdict for one item. Always returns a table; `shouldAuction` is the
-- verdict and `reason` says why in words (used by the Debug Frame export).
--   vendorPrice: copper a vendor pays (nil / 0 when it cannot be vendored)
--   blockedReason: set by the caller when the item cannot be listed at all (soulbound, ...)
--   options.stackable: judge by the stackable rules
--   options.quantity: how many would be listed (stackable items; defaults to 1): what the
--     toon owns, or its spare piles
--   options.quantityOf: which of the two, in words, for the export
--   options.itemID: lets a later change in that quantity refresh the icons
--   options.countAgain: a function that counts the spare piles again, where the quantity is
--     theirs; without it the quantity is what the toon owns
-- `readings` holds what each source said, `source` and `sourceReason` which was taken and why;
-- the price fields beside them are the taken one's.
function CaerdonAuctionValue:GetItemAuctionInfo(itemLink, vendorPrice, blockedReason, options)
    vendorPrice = vendorPrice or 0
    local rule = options and options.stackable and RULES.stack or RULES.single
    local quantity = math.max(1, options and options.quantity or 1)
    local vendorValue = vendorPrice * quantity

    local info = {
        shouldAuction = false,
        vendorPrice = vendorPrice,
        quantity = quantity,
        quantityOf = options and options.quantityOf or nil,
        vendorValue = vendorValue,
        rule = rule.name,
        margin = rule.margin,
        cut = AH_CUT,
        depositRiskMultiplier = rule.depositRisk,
        maxPriceAgeDays = MAX_PRICE_AGE_DAYS
    }

    info.floor, info.floorSource = self:GetProfitFloor()
    info.deposit, info.depositSource = self:EstimateDeposit(vendorValue)
    info.required = math.min(math.max(math.floor(vendorValue * rule.margin), info.floor),
        math.max(MAX_REQUIRED_PROFIT, info.floor))

    if blockedReason then
        info.reason = blockedReason
        return info
    end

    local auctionator, daylight = ReadAuctionator(itemLink), ReadDaylight(itemLink)
    local reading, why = ChooseReading(auctionator, daylight)
    if not reading then
        info.reason = "no price source (neither Auctionator nor Daylight UI's Auction House is loaded)"
        return info
    end
    info.readings = {}
    info.readings[#info.readings + 1] = auctionator
    info.readings[#info.readings + 1] = daylight
    info.source, info.sourceReason = reading.source, why
    info.lastPrice = reading.lastPrice
    info.ageDays = reading.ageDays
    info.dbKey = reading.dbKey
    info.daysSeen = reading.daysSeen
    info.medianLow = reading.usualPrice
    info.maxAvailable = reading.maxAvailable
    if reading.lastPrice then
        info.variantLink = IsVariantLink(itemLink)
    end

    if not reading.price then
        info.reason = reading.reason
        return info
    end

    info.price = reading.price
    info.net = math.floor(info.price * (1 - AH_CUT))
    info.profit = quantity * (info.net - vendorPrice) - info.deposit * rule.depositRisk

    if info.profit >= info.required then
        info.shouldAuction = true
        info.reason = "profit meets the requirement"
    else
        info.reason = "profit below the requirement"
    end

    if options and options.stackable and options.itemID and not options.untracked then
        trackedStacks[options.countAgain and (options.itemID .. "|spare") or options.itemID] = {
            itemID = options.itemID,
            itemLink = itemLink,
            vendorPrice = vendorPrice,
            quantity = quantity,
            countAgain = options.countAgain,
            shouldAuction = info.shouldAuction
        }
    end
    return info
end

-- What one of an item goes for at auction: the price a verdict would judge it by, of the source
-- it would take. For a module that weighs items against each other (CaerdonCrates). nil where
-- no source has a price recent enough, or the client has no link for the item yet; second
-- value: the source, or why there is none.
function CaerdonAuctionValue:GetUnitPrice(itemID)
    local _, itemLink = C_Item.GetItemInfo(itemID)
    if not itemLink then
        return nil, "the item's data is not loaded"
    end
    local reading = ChooseReading(ReadAuctionator(itemLink), ReadDaylight(itemLink))
    if not reading then
        return nil, "no price source"
    end
    if not reading.price then
        return nil, reading.reason
    end
    return reading.price, reading.source
end

-- How many of an item the toon owns, bank included: what one trip to the auction house lists.
function CaerdonAuctionValue:GetOwnedQuantity(itemID)
    local getItemCount = C_Item and C_Item.GetItemCount or GetItemCount
    local count = getItemCount and itemID and getItemCount(itemID, true)
    if type(count) ~= "number" or count < 1 then
        return 1
    end
    return count
end

-- A full refresh has thrown every verdict away (CaerdonWardrobe:RefreshItems), and the stacks
-- watched for those verdicts go with them. Each one that is drawn again is judged and watched
-- again; one that is not (a stack in a bag that stays closed, an item since sold) needs no
-- watching, because its next draw judges it on what is owned then. Kept past the refresh, the
-- list only grew, and every change in the bags asked the client about all of it.
function CaerdonAuctionValue:InvalidateCaches()
    wipe(trackedStacks)
end

-- A stack's verdict depends on how many are owned, or how many lie in its spare piles. Looting
-- one more only redraws the slot it landed in, so when the new total flips a verdict every icon
-- is refreshed. A method, so that the counters can time it (CaerdonCounters.lua, Attach).
function CaerdonAuctionValue:OnBagsChanged()
    if not next(trackedStacks) then
        return
    end
    for _, tracked in pairs(trackedStacks) do
        local quantity
        if tracked.countAgain then
            quantity = tracked.countAgain()
        else
            quantity = CaerdonAuctionValue:GetOwnedQuantity(tracked.itemID)
        end
        if quantity ~= tracked.quantity then
            local info = CaerdonAuctionValue:GetItemAuctionInfo(tracked.itemLink, tracked.vendorPrice, nil,
                { stackable = true, quantity = quantity, untracked = true })
            if info.shouldAuction ~= tracked.shouldAuction then
                wipe(trackedStacks)
                if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
                    CaerdonWardrobe:RefreshItems("auction stacks")
                end
                return
            end
            tracked.quantity = quantity
        end
    end
end

function CaerdonAuctionValue:GetDebugState()
    local data = GetSavedData()
    local sources = {}
    for _, name in ipairs(SOURCES) do
        local state = providerState[name]
        local available
        if name == AUCTIONATOR then
            available = GetAuctionatorAPI() ~= nil
        else
            available = GetDaylightPrices() ~= nil
        end
        sources[#sources + 1] = {
            name = name,
            available = available,
            registered = state.registered,
            error = state.error,
            lastUpdate = state.lastUpdate,
            updateCount = state.updateCount
        }
    end
    return {
        available = self:IsAvailable(),
        sources = sources,
        depositRate = data.depositRate,
        minDeposit = data.minDeposit,
        lastSample = data.lastSample,
        defaultDepositRate = DEFAULT_DEPOSIT_RATE,
        defaultMinDeposit = DEFAULT_MIN_DEPOSIT
    }
end

-- New prices change verdicts, so a finished scan refreshes the icons. Both sources say so in
-- bursts and, where both are there, of the same visit to the auction house: one wait for all.
local refreshTimer
local refreshFor = {}
local function OnPricesUpdated(source)
    local state = providerState[source]
    state.lastUpdate = GetTime()
    state.updateCount = state.updateCount + 1

    if not (CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon and CaerdonWardrobeConfig.Icon.ShowAuctionValue) then
        return
    end
    refreshFor[source] = true
    if refreshTimer then
        refreshTimer:Cancel()
    end
    refreshTimer = C_Timer.NewTimer(REFRESH_DELAY, function()
        refreshTimer = nil
        local names = {}
        for _, name in ipairs(SOURCES) do
            if refreshFor[name] then
                names[#names + 1] = name
            end
        end
        wipe(refreshFor)
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("auction prices", table.concat(names, ", "))
        end
    end)
end

local function RegisterAuctionator()
    local state = providerState[AUCTIONATOR]
    if state.registered then
        return
    end
    local api = GetAuctionatorAPI()
    if not (api and api.RegisterForDBUpdate) then
        return
    end
    local ok, err = pcall(api.RegisterForDBUpdate, CALLER_ID, function() OnPricesUpdated(AUCTIONATOR) end)
    if ok then
        state.registered = true
        state.error = nil
    else
        state.error = tostring(err)
    end
end

-- Daylight UI says "AuctionPricesChanged" after a scan, a search or a browse, when its table of
-- prices is put there at login, and when it has learned what a merchant sells for, which no
-- price read here follows from. The event names nothing, and no call of the table tells the
-- cases apart (its ScannedAt stays where it is after a scan whose list was asked for before the
-- last search), so each one is a refresh.
local function RegisterDaylight()
    local state = providerState[DAYLIGHT]
    if state.registered then
        return
    end
    local daylight = _G.DaylightUI
    if not (type(daylight) == "table" and type(daylight.On) == "function") then
        return
    end
    local ok, err = pcall(daylight.On, "AuctionPricesChanged", function() OnPricesUpdated(DAYLIGHT) end)
    if ok then
        state.registered = true
        state.error = nil
    else
        state.error = tostring(err)
    end
end

-- The stacks are looked at on the frame after a change in the bags, once for however many
-- changes that frame had. The spare piles are counted by the modules that plan them
-- (CaerdonQuestPiles, CaerdonFoodDrink), which plan again on the same event, and the client
-- calls the three in no order to go by: looked at within the event, a spare pile was counted as
-- it lay before the change. Where one of them refreshes everything for the change, the stacks
-- watched are gone by then and nothing is looked at twice.
local bagsChanged = false
local function OnBagEvent()
    if bagsChanged then
        return
    end
    bagsChanged = true
    C_Timer.After(0, function()
        bagsChanged = false
        CaerdonAuctionValue:OnBagsChanged()
    end)
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:SetScript("OnEvent", function(self, event, addonName)
    if event == "BAG_UPDATE_DELAYED" then
        OnBagEvent()
    elseif event == "PLAYER_LOGIN" or addonName == "Auctionator" or addonName == "DaylightUI" then
        RegisterAuctionator()
        RegisterDaylight()
        if providerState[AUCTIONATOR].registered and providerState[DAYLIGHT].registered then
            self:UnregisterEvent("ADDON_LOADED")
        end
    end
end)
