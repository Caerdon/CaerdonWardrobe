-- Loads the addon's own files into a mocked client, in the order the game does: the TOC's
-- lines top to bottom, an XML file's <Script> tags in place, and a <Frame> with a mixin
-- created where it stands with its OnLoad run.
--
-- The whole addon is not loaded by default. The features and integrations hook Blizzard's
-- windows and other addons, which a mocked client does not have; the settings pages build
-- widgets. What is loaded is the item side: everything that decides a status. A scenario that
-- needs more passes its own `skip`.

local H = ...

-- Folders of the addon that the item side does not need.
H.ITEM_SIDE_SKIP = { "^libs/", "^config/", "^features/", "^external/", "^localization/" }

-- Blizzard's Lua that the item side runs on (see the file for why it is a list of its own).
H.BLIZZARD_BASE = dofile(H.dir .. "/blizzard-base.lua")

function H.LoadBlizzardBase(client)
    for _, relative in ipairs(H.BLIZZARD_BASE) do
        client:LoadBlizzard(relative)
    end
end

local function Skipped(relative, skip)
    if type(skip) == "function" then
        return skip(relative)
    end
    for _, pattern in ipairs(skip) do
        if relative:find(pattern) then
            return true
        end
    end
    return false
end

local function DirOf(relative)
    return relative:match("^(.*)/[^/]*$") or ""
end

local function Join(dir, file)
    file = file:gsub("\\", "/")
    return dir == "" and file or (dir .. "/" .. file)
end

-- A <Frame name="X" mixin="M"> ... <OnLoad method="OnLoad"/> ... </Frame> of the addon's XML.
local function CreateXmlFrame(client, attributes, body)
    local name = attributes:match('%f[%w]name%s*=%s*"([^"]+)"')
    local mixin = attributes:match('[mM]ixin%s*=%s*"([^"]+)"')
    local frame = client:NewFrame("Frame", name)
    if attributes:find('hidden%s*=%s*"true"') then
        frame:Hide()
    end
    if mixin then
        for mixinName in mixin:gmatch("[%w_]+") do
            local source = client.env[mixinName]
            if type(source) ~= "table" then
                error(("the frame %s names the mixin %s, which is not there"):format(tostring(name), mixinName), 0)
            end
            for key, value in pairs(source) do
                frame[key] = value
            end
        end
    end
    local onLoad
    for script, method in body:gmatch('<(On%a+)%s+method%s*=%s*"([^"]+)"') do
        if script == "OnLoad" then
            onLoad = frame[method]
        else
            frame:SetScript(script, frame[method])
        end
    end
    if onLoad then
        onLoad(frame)
    end
    return frame
end

local function LoadXml(client, addonName, folder, relative, namespace, skip, loaded)
    local text = H.ReadFile(folder .. "/" .. relative)
    if not text then
        error("the addon names " .. relative .. ", which is missing", 0)
    end
    text = text:gsub("<!%-%-.-%-%->", "")
    local dir = DirOf(relative)
    local position = 1
    while true do
        local scriptAt, scriptEnd, file = text:find('<Script%s+file%s*=%s*"([^"]+)"%s*/>', position)
        local frameAt, frameEnd, attributes, body = text:find("<Frame%s+([^>]-)>(.-)</Frame>", position)
        if not scriptAt and not frameAt then
            break
        end
        if scriptAt and (not frameAt or scriptAt < frameAt) then
            local target = Join(dir, file)
            if not Skipped(target, skip) then
                client:LoadAddonFile(addonName, folder, target, namespace)
                loaded[#loaded + 1] = target
            end
            position = scriptEnd + 1
        else
            -- A virtual frame is a template: nothing is made of it as the file loads.
            if not Skipped(relative, skip) and attributes:find("[mM]ixin%s*=") and
                not attributes:find('virtual%s*=%s*"true"') then
                CreateXmlFrame(client, attributes, body)
            end
            position = frameEnd + 1
        end
    end
end

-- A tooltip row of the addon's as a scenario reads it: its icons as words. (mail) the mail
-- icon, (gear) the gray gear, (has) the mark of a toon that has a copy, (unknown) the mark of
-- one nothing is recorded of, (sellable) the sellable icon's bag, ( ) the blank as wide as an icon, (nothing) the blank of one
-- pixel on the right of a row with no fact, (profession 134400) an icon named by its file's
-- number, as a profession's is.
function H.PlainRowIcons(text)
    text = tostring(text)
    local function Either(atlas, file, word)
        if atlas then
            text = text:gsub("|A:" .. atlas .. ":%d+:%d+|a", word)
        end
        text = text:gsub("|T" .. file .. ":%d+:%d+[:%d]*|t", word)
    end
    Either("ui%-hud%-minimap%-mail%-up", "Interface\\MailFrame\\Mail%-Icon", "(mail)")
    Either(nil, "Interface\\WorldMap\\Gear_64Grey", "(gear)")
    Either("UI%-LFG%-ReadyMark", "Interface\\RaidFrame\\ReadyCheck%-Ready", "(has)")
    Either("UI%-LFG%-PendingMark", "Interface\\RaidFrame\\ReadyCheck%-Waiting", "(unknown)")
    Either("UI%-HUD%-UnitFrame%-Player%-CombatIcon", "Interface\\CharacterFrame\\UI%-StateIcon", "(swords)")
    Either("Auctioneer", "Interface\\MoneyFrame\\UI%-GoldIcon", "(auction)")
    Either(nil, "Interface\\Store\\category%-icon%-bag", "(sellable)")
    Either("Waypoint%-MapPin%-ChatIcon", "Interface\\Buttons\\UI%-CheckBox%-Check", "(pin)")
    -- An icon the client names by a file's number: a profession's (profession 134400).
    text = text:gsub("|T(%d+):%d+:%d+[:%d]*|t", "(profession %1)")
    text = text:gsub("|TInterface\\Common\\spacer:1:1|t", "(nothing)")
    return (text:gsub("|TInterface\\Common\\spacer:%d+:%d+|t", "( )"))
end

-- Loads an addon of the repository. folder is where its TOC is; skip is a list of patterns
-- for paths (relative to the folder, forward slashes) to leave out, or a function that says
-- so for a path. Returns the addon's private table and the files loaded.
function H.LoadAddon(client, addonName, folder, skip)
    skip = skip or H.ITEM_SIDE_SKIP
    local toc = H.ReadFile(folder .. "/" .. addonName .. ".toc")
    if not toc then
        error("no TOC file in " .. folder, 0)
    end
    local namespace, loaded = {}, {}
    for line in toc:gmatch("[^\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local relative = line:gsub("\\", "/")
            if not Skipped(relative, skip) then
                if relative:lower():find("%.xml$") then
                    LoadXml(client, addonName, folder, relative, namespace, skip, loaded)
                elseif H.ReadFile(folder .. "/" .. relative) then
                    client:LoadAddonFile(addonName, folder, relative, namespace)
                    loaded[#loaded + 1] = relative
                end
                -- A TOC line for a file that is not there (an untracked *.local.lua) is passed
                -- over, as the client does.
            end
        end
    end
    if addonName == "CaerdonWardrobe" then
        H.WatchVerdicts(client)
    end
    return namespace, loaded
end

-- Every verdict the addon makes in a mocked client, in any scenario or fixture, is held
-- against what it says of itself: one that is to sell or to send names the rule that made it
-- so (the binding result's spareRule, one of CaerdonItem.lua's SPARE_RULES, whose status is
-- the verdict's), and no other verdict names one. A verdict that does not is an error of the
-- client's, which a scenario and a replay both report. So a new rule that makes an item one
-- to sell is found by whichever scenario has such an item, without a check of its own.
--
-- The statuses a copy has for where it lies (GetCopyStatus) stand in front of the verdict
-- that was made, which may have been one to sell: nothing is said of those.
local COPY_STATUSES = { openable = true, locked = true, readable = true, refundable = true, canCombine = true,
    readyToCombine = true, own = true }
function H.WatchVerdicts(client)
    local mixin = rawget(client.env, "CaerdonItemMixin")
    local items = rawget(client.env, "CaerdonItem")
    if type(mixin) ~= "table" or type(mixin.GetCaerdonStatus) ~= "function" or type(items) ~= "table" or
        type(items.GetSpareRuleText) ~= "function" then
        return
    end
    local said = {}
    local function Hold(item, isReady, status, bindingStatus, bindingResult, transmogInfo, smallMark, ...)
        if isReady and type(bindingResult) == "table" then
            local rule = bindingResult.spareRule
            local _, gives = items:GetSpareRuleText(rule)
            local wants = nil
            if status == "sellable" or status == "auction" or
                (status == "quest" and (smallMark == "sellable" or smallMark == "auction")) then
                wants = "sellable"
            elseif status == "send" then
                wants = "send"
            end
            local problem
            if wants and gives ~= wants then
                problem = ("a verdict to %s names %s as its rule"):format(wants,
                    rule == nil and "nothing" or ("\"" .. tostring(rule) .. "\""))
            elseif not wants and rule ~= nil and not COPY_STATUSES[status] then
                problem = ("a verdict of \"%s\" names the rule \"%s\""):format(tostring(status), tostring(rule))
            end
            if problem then
                problem = ("harness: item %s: %s"):format(tostring(item.GetItemID and item:GetItemID()), problem)
                if not said[problem] then
                    said[problem] = true
                    client.errors[#client.errors + 1] = problem
                end
            end
        end
        return isReady, status, bindingStatus, bindingResult, transmogInfo, smallMark, ...
    end
    local original = mixin.GetCaerdonStatus
    mixin.GetCaerdonStatus = function(item, ...)
        return Hold(item, original(item, ...))
    end
end
