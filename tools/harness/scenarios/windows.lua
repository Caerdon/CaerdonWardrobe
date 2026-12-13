-- The addon's own windows: where one stands by itself and whose look it has (CaerdonWindows.lua,
-- NS.Windows).
--
-- A window that belongs to one of the game's (the sell list to the vendor's, the mail list to
-- the mailbox) stands beside it. An interface addon with a window of its own in the game's place
-- names that window through a host finder, and the addon's window is hung on it; one that
-- dresses windows hands over a look.
--
--   1. Without a host: beside the first of the game's windows that is on screen, 12 right of
--      it and 12 down, as before; one the game shows that nobody sees (see-through, shrunk to
--      nothing) is not taken; with none, left of the middle. The window has its own height.
--   2. With a host: flush with its top on its right, the gap the finder names between them, as
--      tall as the host (in the window's own scale, within limits); on its left where the
--      screen has no room on the right, and on the right where it has none on either side.
--   3. A host that is about to open is the host already. Followed while on screen: placed
--      again when the host changes its height, comes or goes; one that has not come after half
--      a second is not coming, and the window stands as it would without it until it does. A
--      window the player has placed is left alone.
--   4. A window let go close to its own place beside a window snaps back to it; one let go
--      further away stays where it was let go; with nothing to stand beside there is no snap.
--   5. A look dresses the windows and the pieces added before it came and after, each once per
--      call; a look that raises an error is contained, and so is a finder that does.
--
-- Logic only: the frames are stand-ins that keep their points and work out their place from
-- them. Nothing here was seen in a client.
--
-- Real code: CaerdonWindows.lua, alone.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local SCREEN_WIDTH, SCREEN_HEIGHT = 1600, 900

    local function Start()
        local game = H.StockGame({ name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER",
            race = "Dwarf", faction = "Alliance", level = 30 }, {})
        local client = H.Client.New({ flavor = "forever", provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local env = client.env
        rawset(env, "GetScreenWidth", function() return SCREEN_WIDTH end)
        local namespace = {}
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "CaerdonWindows.lua", namespace)

        -- A frame that keeps its points and works out where it is from them. The screen is
        -- the client's UIParent, whose bottom left corner is 0, 0.
        local Frame = {}
        Frame.__index = Frame
        local function New(width, height, scale)
            return setmetatable({ width = width, height = height, scale = scale or 1, alpha = 1, shown = true, points = {} },
                Frame)
        end
        function Frame:ClearAllPoints() self.points = {} end
        function Frame:SetPoint(point, relativeTo, relativePoint, x, y)
            self.points[#self.points + 1] = { point, relativeTo, relativePoint, x or 0, y or 0 }
        end
        function Frame:GetPoint(index)
            local point = self.points[index]
            if point then
                return point[1], point[2], point[3], point[4], point[5]
            end
        end
        function Frame:GetNumPoints() return #self.points end
        function Frame:GetWidth() return self.width end
        function Frame:GetHeight() return self.height end
        function Frame:SetHeight(height) self.height = height end
        function Frame:GetEffectiveScale() return self.scale end
        function Frame:GetEffectiveAlpha() return self.alpha end
        function Frame:IsVisible() return self.shown end
        function Frame:IsShown() return self.shown end
        function Frame:GetParent() return self.parent or env.UIParent end
        -- The corner of the screen or of a frame a point names, in screen pixels.
        local function CornerOf(target, corner)
            local left, top, width, height
            if target == env.UIParent then
                left, top, width, height = 0, SCREEN_HEIGHT, SCREEN_WIDTH, SCREEN_HEIGHT
            else
                left, top = target:GetLeft() * target.scale, target:GetTop() * target.scale
                width, height = target.width * target.scale, target.height * target.scale
            end
            local x = corner:find("LEFT") and left or corner:find("RIGHT") and left + width or left + width / 2
            local y = corner:find("TOP") and top or corner:find("BOTTOM") and top - height or top - height / 2
            return x, y
        end
        function Frame:Corner()
            local point = self.points[1]
            if not point then
                return nil
            end
            local x, y = CornerOf(point[2], point[3])
            x, y = x + point[4] * self.scale, y + point[5] * self.scale
            local width, height = self.width * self.scale, self.height * self.scale
            local left = point[1]:find("LEFT") and x or point[1]:find("RIGHT") and x - width or x - width / 2
            local top = point[1]:find("TOP") and y or point[1]:find("BOTTOM") and y + height or y + height / 2
            return left, top
        end
        function Frame:GetLeft()
            local left = self:Corner()
            return left and left / self.scale
        end
        function Frame:GetTop()
            local _, top = self:Corner()
            return top and top / self.scale
        end
        function Frame:GetRight()
            local left = self:GetLeft()
            return left and left + self.width
        end
        -- Its first point, in words.
        function Frame:Says()
            local point = self.points[1]
            if not point then
                return "nowhere"
            end
            return table.concat({ point[1], point[2] == env.UIParent and "screen" or point[2].name or "?", point[3],
                tostring(point[4]), tostring(point[5]) }, " ")
        end

        -- The mocked client has no UIParent: the screen is a frame of this kind.
        rawset(env, "UIParent", New(SCREEN_WIDTH, SCREEN_HEIGHT))

        return { windows = namespace.Windows, New = New, env = env, client = client }
    end

    -- 1. Without a host.
    do
        local world = Start()
        local windows = world.windows
        local list = world.New(420, 430)
        local vendor = world.New(340, 500)
        vendor.name = "vendor"
        vendor:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 16, -116)
        local letter = world.New(340, 500)
        letter.name = "letter"
        letter:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 400, -116)

        local beside = windows:PlaceBeside(list, "sell", function() return vendor end, 430)
        Equal(list:Says(), "TOPLEFT vendor TOPRIGHT 12 -12", "no host: beside the game's window, 12 right of it and 12 down")
        Check(beside == vendor, "no host: and says what it stands beside")
        Equal(list.height, 430, "no host: at its own height")
        beside = windows:PlaceBeside(list, "mail", function() return letter, vendor end, 430)
        Equal(list:Says(), "TOPLEFT letter TOPRIGHT 12 -12", "no host: the first of the game's windows on screen is taken")
        letter.shown = false
        windows:PlaceBeside(list, "mail", function() return letter, vendor end, 430)
        Equal(list:Says(), "TOPLEFT vendor TOPRIGHT 12 -12", "no host: one that is not on screen is passed over")
        windows:PlaceBeside(list, "mail", function() return nil, vendor end, 430)
        Equal(list:Says(), "TOPLEFT vendor TOPRIGHT 12 -12", "no host: and one the client does not have")
        vendor.alpha = 0
        beside = windows:PlaceBeside(list, "sell", function() return vendor end, 430)
        Equal(list:Says(), "CENTER screen CENTER -120 60", "no host: a window that is shown see-through is not one to stand beside")
        Equal(beside, nil, "no host: and nothing is what it stands beside")
        vendor.alpha, vendor.scale = 1, 0.001
        windows:PlaceBeside(list, "sell", function() return vendor end, 430)
        Equal(list:Says(), "CENTER screen CENTER -120 60", "no host: nor one shrunk to nothing")
        vendor.scale = 1
        windows:PlaceBeside(list, "sell", nil, 430)
        Equal(list:Says(), "CENTER screen CENTER -120 60", "no host: with no window of the game's, left of the middle")
        Equal(#list.points, 1, "no host: one point at a time")
        Equal(windows:GetHost("sell"), nil, "no host: no finder, no host")
        Equal(#world.client.errors, 0, "no host: no error")
    end

    -- 2. With a host.
    do
        local world = Start()
        local windows = world.windows
        local list = world.New(420, 430)
        local vendor = world.New(340, 500)
        vendor.name = "vendor"
        local host = world.New(400, 540)
        host.name = "host"
        host:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 16, -116)
        local asked = {}
        windows:SetHostFinder(function(kind)
            asked[#asked + 1] = kind
            if kind == "sell" then
                return host, 8
            end
        end)

        local beside = windows:PlaceBeside(list, "sell", function() return vendor end, 430)
        Equal(list:Says(), "TOPLEFT host TOPRIGHT 8 0", "host: hung on the host's right, flush with its top, the finder's gap between")
        Check(beside == host, "host: and says so")
        Equal(asked[#asked], "sell", "host: the finder is asked for the window's kind")
        Equal(list.height, 540, "host: as tall as the host")
        windows:PlaceBeside(list, "mail", function() return vendor end, 430)
        Equal(list:Says(), "TOPLEFT vendor TOPRIGHT 12 -12", "host: a kind the finder has no host for stands beside the game's window")
        Equal(list.height, 430, "host: at its own height again")

        -- Scales: the host half as large as the window.
        host.scale = 0.5
        windows:PlaceBeside(list, "sell", nil, 430)
        Equal(list.height, 300, "host: the host's height is taken in the window's own scale, and not under the least")
        host.scale, host.height = 1, 2000
        windows:PlaceBeside(list, "sell", nil, 430)
        Equal(list.height, 760, "host: nor over the most")
        host.height = 540

        -- No room on the right: 16 + 400 + 8 + 420 fits; a host at 1100 does not.
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 1100, -116)
        windows:PlaceBeside(list, "sell", nil, 430)
        Equal(list:Says(), "TOPRIGHT host TOPLEFT -8 0", "host: on its left where the screen has no room on the right")
        -- Nor on the left: a host as wide as the screen nearly.
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 200, -116)
        host.width = 1300
        windows:PlaceBeside(list, "sell", nil, 430)
        Equal(list:Says(), "TOPLEFT host TOPRIGHT 8 0", "host: on its right where there is room on neither side")
        host.width = 400

        -- A host with no place yet.
        host:ClearAllPoints()
        windows:PlaceBeside(list, "sell", nil, 430)
        Equal(list:Says(), "TOPLEFT host TOPRIGHT 8 0", "host: one that has no place yet is hung on all the same")

        -- Left out on request.
        windows:PlaceBeside(list, "sell", function() return vendor end, 430, true)
        Equal(list:Says(), "TOPLEFT vendor TOPRIGHT 12 -12", "host: left out where the caller says it did not come")

        -- A finder that raises an error, or answers with something that is no frame.
        windows:SetHostFinder(function() error("finder broke") end)
        local errorsBefore = #world.client.errors
        windows:PlaceBeside(list, "sell", function() return vendor end, 430)
        Equal(list:Says(), "TOPLEFT vendor TOPRIGHT 12 -12", "host: a finder that raises an error leaves the window beside the game's")
        Equal(#world.client.errors, errorsBefore + 1, "host: and its error goes to the error handler")
        windows:SetHostFinder(function() return "a word" end)
        windows:PlaceBeside(list, "sell", function() return vendor end, 430)
        Equal(list:Says(), "TOPLEFT vendor TOPRIGHT 12 -12", "host: an answer that is no frame is no host")
    end

    -- 3. Followed.
    do
        local world = Start()
        local windows = world.windows
        local list = world.client:NewFrame("Frame")
        local host = world.New(400, 540)
        host.shown = false
        local hostNow = host
        windows:SetHostFinder(function() return hostNow, 8 end)
        local placed, own = {}, false
        local watcher = windows:Follow(list, "sell", function(withoutHost)
            placed[#placed + 1] = withoutHost and "without" or "with"
        end, function() return own end)
        local function Frame(elapsed)
            watcher:GetScript("OnUpdate")(watcher, elapsed or 0.1)
        end
        local hostFound, _, visible = windows:GetHost("sell")
        Check(hostFound == host and visible == false, "followed: a host that is about to open is the host already, and not on screen")

        watcher:GetScript("OnShow")(watcher)
        Frame()
        Equal(#placed, 0, "followed: nothing is placed again while nothing changed")
        host.shown = true
        Frame()
        Equal(#placed, 0, "followed: a host that came on screen where it was expected changes nothing")
        host.height = 600
        Frame()
        Equal(table.concat(placed, " "), "with", "followed: a host that changed its height has the window placed again")
        Frame()
        Equal(#placed, 1, "followed: once")

        -- The host does not come.
        host.shown = false
        placed = {}
        watcher:GetScript("OnShow")(watcher)
        Frame(0.2)
        Frame(0.2)
        Equal(#placed, 0, "followed: a host that is about to open is waited for")
        Frame(0.2)
        Equal(table.concat(placed, " "), "without", "followed: after half a second it is not coming, and the window stands without it")
        Frame(0.2)
        Equal(#placed, 1, "followed: once")
        host.shown = true
        Frame()
        Equal(table.concat(placed, " "), "without with", "followed: and is hung on it when it comes after all")

        -- The host goes.
        hostNow = nil
        Frame()
        Equal(table.concat(placed, " "), "without with without", "followed: a host that is gone has the window placed without it")

        -- The player's own place.
        own = true
        hostNow = host
        Frame()
        Equal(#placed, 3, "followed: a window the player has placed is left alone")
        own = false
        Frame()
        Equal(#placed, 4, "followed: and followed again once it stands by itself")

        -- No finder at all: nothing to follow, nothing placed.
        local plain = Start()
        local plainPlaced = 0
        local plainWatcher = plain.windows:Follow(plain.client:NewFrame("Frame"), "sell", function()
            plainPlaced = plainPlaced + 1
        end, function() return false end)
        plainWatcher:GetScript("OnShow")(plainWatcher)
        plainWatcher:GetScript("OnUpdate")(plainWatcher, 0.1)
        plainWatcher:GetScript("OnUpdate")(plainWatcher, 1)
        Equal(plainPlaced, 0, "followed: without a finder nothing is ever placed again")
        Equal(#world.client.errors + #plain.client.errors, 0, "followed: no error")
    end

    -- 4. Let go after a drag.
    do
        local world = Start()
        local windows = world.windows
        local list = world.New(420, 430)
        local host = world.New(400, 540)
        host.name = "host"
        host:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 16, -116)
        windows:SetHostFinder(function() return host, 8 end)
        local function Place()
            return windows:PlaceBeside(list, "sell", nil, 430)
        end
        -- Its own place is 424 from the left, 116 from the top.
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 440, -100)
        Equal(windows:SnapsBack(list, Place), true, "let go: close to its own place, the window snaps back")
        Equal(list:Says(), "TOPLEFT host TOPRIGHT 8 0", "let go: and is hung on its host again")
        list:ClearAllPoints()
        list:SetHeight(430)
        list:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 700, -300)
        Equal(windows:SnapsBack(list, Place), false, "let go: further away, it does not")
        Equal(list:Says(), "TOPLEFT screen TOPLEFT 700 -300", "let go: and stays where it was let go")
        Equal(list.height, 430, "let go: at the height it had")
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 424, -200)
        Equal(windows:SnapsBack(list, Place), false, "let go: close across and far down is not close")
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 500, -116)
        Equal(windows:SnapsBack(list, Place), false, "let go: nor is far across and level with it")
        Equal(list:Says(), "TOPLEFT screen TOPLEFT 500 -116", "let go: it stays there")
        -- How close: 32 either way.
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 424 + 33, -116)
        Equal(windows:SnapsBack(list, Place), false, "let go: 33 across is too far")
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", world.env.UIParent, "TOPLEFT", 424 + 32, -116 - 32)
        Equal(windows:SnapsBack(list, Place), true, "let go: 32 across and 32 down is close")
        Equal(list:Says(), "TOPLEFT host TOPRIGHT 8 0", "let go: and the window is on its host")
        -- Nothing to stand beside: left of the middle is no place to snap to.
        windows:SetHostFinder(nil)
        list:ClearAllPoints()
        list:SetPoint("CENTER", world.env.UIParent, "CENTER", -118, 62)
        Equal(windows:SnapsBack(list, Place), false, "let go: with nothing to stand beside there is no snap")
        Equal(list:Says(), "CENTER screen CENTER -118 62", "let go: and the window stays")
        Equal(#world.client.errors, 0, "let go: no error")
    end

    -- 5. The look.
    do
        local world = Start()
        local windows = world.windows
        local sell, mail, row, later = world.New(420, 430), world.New(460, 430), world.New(380, 38), world.New(380, 38)
        local dressed = {}
        local function Said()
            local said = table.concat(dressed, " ")
            dressed = {}
            return said
        end
        windows:Add(sell, "sell")
        windows:AddPart(row, sell)
        Equal(windows:HasLook(), false, "look: none by itself")
        Equal(Said(), "", "look: and nothing is dressed")
        windows:SetLook({
            Window = function(frame, kind)
                dressed[#dressed + 1] = "window:" .. kind
                Check(frame == sell or frame == mail, "look: the window is handed over")
            end,
            Part = function(part, frame)
                dressed[#dressed + 1] = "part:" .. ((part == row and "row") or (part == later and "later") or "?") ..
                    (frame == sell and ":sell" or ":?")
            end,
        })
        Equal(windows:HasLook(), true, "look: one handed over is there")
        Equal(Said(), "window:sell part:row:sell", "look: the windows and pieces made before it are dressed, the windows first")
        windows:Add(mail, "mail")
        windows:AddPart(later, sell)
        Equal(Said(), "window:mail part:later:sell", "look: and those made after it as they are made")
        local described = windows:Describe()
        Equal(table.concat(described.windows, " ") .. " " .. described.parts .. " " .. tostring(described.look) .. " " ..
            tostring(described.hostFinder), "sell mail 2 true false", "look: the export has the windows, the pieces and what was handed over")

        -- A look that raises an error.
        local broken = Start()
        broken.windows:SetLook({ Window = function() error("look broke") end })
        broken.windows:Add(broken.New(1, 1), "sell")
        broken.windows:AddPart(broken.New(1, 1), nil)
        Equal(#broken.client.errors, 1, "look: an error in a look goes to the error handler, and the window is still added")
        Equal(#broken.windows:Describe().windows, 1, "look: (it is)")
        Equal(#world.client.errors, 0, "look: no error otherwise")
    end
end
