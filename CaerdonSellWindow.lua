-- The sell list's window (CaerdonSellList.lua): what is to be sold, and the button that sells it.
--
-- It comes with a vendor's window where the list has a row, and goes with it. It is a window
-- of its own and no part of the game's vendor window: an addon that draws the vendor itself
-- (Daylight UI) holds that one aside. It is no panel of the game's either, so the bags and the
-- vendor stay where they are.
--
-- A tool, laid out as one (author decision: icons and one fact a row, no prose): a row per
-- pile with the item's icon and count, its name in the colour of its quality, under it why it
-- is one to sell (the rule's words, with the pin where the rule is the player's own), what the
-- vendor pays, and a button that keeps the item from now on. The rows a click sells are the
-- ones at the top; the rest are dimmed and wait for the next click.
--
-- "Keep" on a row is the item rules' keep (CaerdonItemRules:KeepAll): the item is never one to
-- sell or to mail again, on any toon. It asks nothing; the line that says so has a button
-- that takes it back, as a removal on the Items page has.
--
-- What was sold during the visit stays, under the rows still to sell: the same row, gray, with
-- "Buy back" where "Keep" was (author decision), until it is bought back or has left the
-- vendor's buyback. A pile that comes back is asked about once an item: whether to keep it
-- from now on. In the window that is the foot's line with a "Keep" button; with no window on
-- screen it is a dialog of the game's.
--
-- Above the list: the switch for the automatic sale (the Icons page has the same one), so that
-- it can be switched on from the list it is about, and a button to the settings.

local ADDON_NAME, NS = ...
local L = NS.L

local Window = {}
NS.SellWindow = Window

local MESSAGE_PREFIX = "|cffffd100Caerdon Wardrobe:|r "
local WIDTH, HEIGHT = 420, 430
local ROW_HEIGHT, ICON_SIZE = 38, 30
local ACTION_WIDTH, PRICE_WIDTH = 72, 96
-- The room the game's scroll bar takes beside a scroll frame.
local SCROLL_BAR_ROOM = 22
local LIST_TOP, LIST_BOTTOM = 54, 42
local NOTICE_HEIGHT = 40
local KEEP_DIALOG = "CAERDONWARDROBE_KEEP_BOUGHT_BACK"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- A row that waits for the next batch.
local WAITING_ALPHA = 0.45
local PIN_SIZE = 12

local function SetHover(frame, titleOf, textOf)
    frame:SetScript("OnEnter", function(owner)
        local title = type(titleOf) == "function" and titleOf() or titleOf
        local text = type(textOf) == "function" and textOf() or textOf
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip, title)
        if text then
            GameTooltip_AddNormalLine(GameTooltip, text, true)
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- The mark of the player's own rule, as the tooltip's rows have it.
local function Pin()
    local tooltip = NS.Tooltip
    if tooltip and tooltip.GetRowIcon then
        return tooltip:GetRowIcon("rule", PIN_SIZE)
    end
    return string.format("|A:Waypoint-MapPin-ChatIcon:%d:%d|a ", PIN_SIZE, PIN_SIZE)
end

local function Money(copper)
    return GetMoneyString(math.max(0, copper or 0))
end

-- What came of a batch, in a line: what stopped it, where something did, and what it brought.
-- Second value: whether it is one to notice.
local function ResultText(result)
    local reason = result.reason
    local head, warning = nil, true
    if reason == "confirm" then
        head = string.format(L["The game asks about %s first."], tostring(result.name))
    elseif reason == "timeout" then
        head = string.format(L["%s did not sell."], tostring(result.name))
    elseif reason == "refused" then
        head = L["The game refused the sale."]
    elseif reason == "cursor" then
        head = L["Something is on your pointer."]
    elseif reason == "combat" then
        head = L["Not in combat."]
    elseif reason == "stopped" then
        head, warning = L["Stopped."], false
    else
        warning = false
    end
    local sold = result.sold > 0 and string.format(L["Sold %d for %s"], result.sold, Money(result.earned)) or nil
    if head and sold then
        return head .. " " .. sold, warning, head, sold
    end
    return head or sold or "", warning, head, sold
end

-- Where the player put the window, kept with the settings: { point, the screen's point, x, y }.
-- None while it stands where this code puts it.
local function SavedPlace()
    local saved = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Merchant or nil
    local place = type(saved) == "table" and saved.WindowPlace or nil
    if type(place) == "table" and type(place[1]) == "string" and type(place[2]) == "string" and
        type(place[3]) == "number" and type(place[4]) == "number" then
        return place
    end
    return nil
end

-- The window was dragged: where it is now is where it comes back, after a reload too.
local function SavePlace(frame)
    local saved = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Merchant or nil
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    if type(saved) == "table" and type(point) == "string" and type(x) == "number" and type(y) == "number" then
        saved.WindowPlace = { point, type(relativePoint) == "string" and relativePoint or point, x, y }
    end
end

-- The window stands by itself again.
local function ForgetPlace()
    local saved = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Merchant or nil
    if type(saved) == "table" then
        saved.WindowPlace = nil
    end
end

-- For the Debug Frame export: whether a frame is on screen, and where.
local function FrameFacts(frame)
    if type(frame) ~= "table" then
        return nil
    end
    local function Ask(method)
        local call = frame[method]
        if type(call) == "function" then
            return call(frame)
        end
        return nil
    end
    return { shown = Ask("IsShown") == true, visible = Ask("IsVisible") == true, strata = Ask("GetFrameStrata"),
        level = Ask("GetFrameLevel"), left = Ask("GetLeft"), top = Ask("GetTop"), width = Ask("GetWidth"),
        height = Ask("GetHeight"), alpha = Ask("GetAlpha"), scale = Ask("GetEffectiveScale") }
end

function Window:Build()
    local frame = CreateFrame("Frame", "CaerdonWardrobeSellList", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(dragged) dragged:StartMoving() end)
    frame:SetScript("OnDragStop", function(dragged)
        dragged:StopMovingOrSizing()
        -- Let go close to its own place beside the vendor's window, it stands there by itself again.
        -- Else where the player put it is where it comes back, after a reload too.
        if NS.Windows:SnapsBack(dragged, function() return self:PlaceByItself() end) then
            self.moved = false
            ForgetPlace()
        else
            dragged:SetHeight(HEIGHT)
            self.moved = true
            SavePlace(dragged)
        end
    end)
    frame:Hide()
    -- Escape closes it, as it does the vendor's window with it.
    if UISpecialFrames then
        table.insert(UISpecialFrames, frame:GetName())
    end
    if frame.TitleText then
        frame.TitleText:SetText("Caerdon Wardrobe: Sell")
    end
    -- Its own button and Escape hide it with no word to this code. Where it is only off the
    -- screen with everything else (the whole interface hidden), it was not closed.
    frame:SetScript("OnHide", function(hidden)
        if not hidden:IsShown() then
            self:OnHidden()
        end
    end)

    -- The automatic sale's switch, and the way to the settings.
    local auto = CreateFrame("CheckButton", "CaerdonWardrobeSellListAuto", frame, "InterfaceOptionsCheckButtonTemplate")
    auto:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -25)
    auto.label = auto.Text or _G[auto:GetName() .. "Text"]
    if auto.label then
        auto.label:SetText(L["Sell automatically"])
        local labelWidth = auto.label:GetStringWidth()
        if labelWidth and labelWidth > 0 then
            auto:SetHitRectInsets(0, -labelWidth, 0, 0)
        end
    end
    auto:SetScript("OnClick", function(button)
        CaerdonSellList:SetAutomatic(button:GetChecked() and true or false)
    end)
    auto:SetScript("OnEnter", function(owner)
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip, L["Sell automatically"])
        GameTooltip_AddNormalLine(GameTooltip, "From your next visit to a vendor on, the rows at the top are sold as the vendor's window opens, with no click: " ..
            (BUYBACK_ITEMS_PER_PAGE or 12) .. " at the most, as many as the buyback holds, so each can be bought back.", true)
        GameTooltip_AddNormalLine(GameTooltip, "An item you buy back is not sold automatically again until you log out or reload.", true)
        GameTooltip:Show()
    end)
    auto:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    local settings = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    settings:SetSize(76, 20)
    settings:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -28)
    settings:SetText(L["Settings"])
    settings:SetScript("OnClick", function()
        self:OpenSettings()
    end)
    SetHover(settings, L["Settings"],
        "Opens the settings at the sell icon's rules: which items get the icon is what this list sells.")

    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -LIST_TOP)
    list:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, LIST_BOTTOM)
    local shade = list:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(list)
    shade:SetColorTexture(0, 0, 0, 0.3)
    local scroll = CreateFrame("ScrollFrame", "CaerdonWardrobeSellListScroll", list, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 2, -3)
    scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -SCROLL_BAR_ROOM, 3)
    local contentWidth = WIDTH - 20 - SCROLL_BAR_ROOM - 2
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(contentWidth, 1)
    scroll:SetScrollChild(content)
    local empty = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER", list, "CENTER", 0, 0)

    -- The foot's line: a batch under way, or what the last one came to. It ends where the
    -- batch's worth begins, and is cut there.
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 16)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)

    -- What the player did last or is asked: an item kept with the way back, a pile that is
    -- back with the question whether to keep it, a sale that went wrong. A strip at the foot
    -- of the list, which makes room for it: a sentence with a button has no place in the
    -- foot's line beside what the batch brings and its button.
    local notice = CreateFrame("Frame", nil, list)
    notice:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 0, 0)
    notice:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)
    notice:SetHeight(NOTICE_HEIGHT)
    notice:Hide()
    local noticeBack = notice:CreateTexture(nil, "BACKGROUND")
    noticeBack:SetAllPoints(notice)
    noticeBack:SetColorTexture(0.1, 0.08, 0.04, 0.95)
    local noticeEdge = notice:CreateTexture(nil, "BORDER")
    noticeEdge:SetPoint("TOPLEFT", notice, "TOPLEFT", 0, 0)
    noticeEdge:SetPoint("TOPRIGHT", notice, "TOPRIGHT", 0, 0)
    noticeEdge:SetHeight(1)
    noticeEdge:SetColorTexture(1, 0.82, 0, 0.6)
    -- Away with it: "no" to a question, read for anything else.
    local noticeClose = CreateFrame("Button", nil, notice, "UIPanelCloseButtonNoScripts")
    noticeClose:SetSize(22, 22)
    noticeClose:SetPoint("RIGHT", notice, "RIGHT", -2, 0)
    noticeClose:SetScript("OnClick", function()
        self:CloseNotice()
    end)
    local noteButton = CreateFrame("Button", nil, notice, "UIPanelButtonTemplate")
    noteButton:SetSize(64, 22)
    noteButton:SetPoint("RIGHT", noticeClose, "LEFT", -2, 0)
    local noticeText = notice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noticeText:SetPoint("LEFT", notice, "LEFT", 10, 0)
    noticeText:SetPoint("RIGHT", noteButton, "LEFT", -8, 0)
    noticeText:SetJustifyH("LEFT")
    noticeText:SetWordWrap(true)
    noticeText:SetMaxLines(2)
    noteButton:Hide()
    noteButton:SetScript("OnClick", function()
        local note = self.note
        if note and note.action == "undo" then
            self:Undo()
        elseif note and note.action == "keep" then
            self:KeepNoted()
        end
    end)
    SetHover(noteButton, function()
        return noteButton:GetText() or ""
    end, function()
        if self.note and self.note.action == "keep" then
            return "Never marked to sell or to mail again, on any toon. It goes on your list of item rules (Items, in the settings)."
        end
        return "Gives the item the rule it had before, or none."
    end)

    local sell = CreateFrame("Button", "CaerdonWardrobeSellListSell", frame, "UIPanelButtonTemplate")
    sell:SetSize(96, 24)
    sell:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 10)
    sell:SetScript("OnClick", function()
        self:OnSellClicked()
    end)
    SetHover(sell, function()
        return sell:GetText() or "Sell"
    end, function()
        local state = CaerdonSellList:GetState()
        if state.selling then
            return "Ends the batch after the sale that is under way."
        end
        local text = "Sells the rows at the top to this vendor, one after another. " ..
            "A vendor's buyback holds " .. (BUYBACK_ITEMS_PER_PAGE or 12) ..
            " piles: everything of one batch can be bought back, and a batch pushes out what was there before."
        if #state.rows > state.batch then
            text = text .. " The dimmed rows wait for the next batch."
        end
        if state.lastChance > 0 then
            text = text .. string.format(" This batch pushes %d of the piles sold before out of the buyback: the rows marked \"Last chance\".", state.lastChance)
        end
        return text
    end)
    -- What the batch brings, beside its button.
    local worth = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    worth:SetPoint("RIGHT", sell, "LEFT", -8, 0)
    worth:SetJustifyH("RIGHT")
    status:SetPoint("RIGHT", worth, "LEFT", -8, 0)

    self.frame, self.list, self.scroll, self.content, self.contentWidth = frame, list, scroll, content, contentWidth
    self.empty, self.status, self.noteButton, self.sell, self.worth = empty, status, noteButton, sell, worth
    self.auto, self.settings = auto, settings
    self.notice, self.noticeText, self.noticeClose = notice, noticeText, noticeClose
    self.rows = {}

    -- Its look and its place are the window module's: an interface addon with a window of its
    -- own in the game's place has this one hung on that, and dressed as its windows are.
    NS.Windows:Add(frame, "sell")
    NS.Windows:Follow(frame, "sell", function(withoutHost)
        return self:PlaceByItself(withoutHost)
    end, function()
        return self.moved or SavedPlace() ~= nil
    end)
end

function Window:Row(index)
    local row = self.rows[index]
    if row then
        return row
    end
    local content = self.content
    row = CreateFrame("Frame", nil, content)
    row:SetSize(self.contentWidth, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints(row)
    stripe:SetColorTexture(1, 1, 1, 0.04)
    stripe:SetShown(index % 2 == 0)

    -- The row's one button: "Keep" on a pile to sell, "Buy back" on one that was sold.
    local action = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    action:SetSize(ACTION_WIDTH, 22)
    action:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    action:SetText(L["Keep"])
    action:SetScript("OnClick", function()
        local entry = row.entry
        if entry and entry.sold then
            self:BuyBack(entry)
        elseif entry then
            self:Keep(entry)
        end
    end)
    SetHover(action, function()
        return action:GetText() or ""
    end, function()
        if row.entry and row.entry.sold and row.entry.lastChance then
            return "Buys the pile back from this vendor for what it was sold for. The buyback is full: the next sale pushes this pile out of it, and then it cannot be bought back."
        elseif row.entry and row.entry.sold then
            return "Buys the pile back from this vendor for what it was sold for."
        end
        return "Never marked to sell or to mail again, on any toon. It goes on your list of item rules (Items, in the settings), where this can be changed."
    end)
    row.action = action

    row.price = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.price:SetPoint("RIGHT", action, "LEFT", -8, 0)
    row.price:SetWidth(PRICE_WIDTH)
    row.price:SetJustifyH("RIGHT")

    -- The pile: its icon with the count, its name, and under it why it is one to sell. The
    -- slot's own tooltip under the pointer, and the item's copies lit in the bags meanwhile.
    local item = CreateFrame("Button", nil, row)
    item:SetPoint("LEFT", row, "LEFT", 4, 0)
    item:SetPoint("RIGHT", row.price, "LEFT", -8, 0)
    item:SetHeight(ROW_HEIGHT - 2)
    row.icon = item:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.icon:SetPoint("LEFT", item, "LEFT", 0, 0)
    row.count = item:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -1, 1)
    row.name = item:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -2)
    row.name:SetPoint("RIGHT", item, "RIGHT", 0, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.reason = item:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.reason:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 2)
    row.reason:SetPoint("RIGHT", item, "RIGHT", 0, 0)
    row.reason:SetJustifyH("LEFT")
    row.reason:SetWordWrap(false)
    item:SetScript("OnEnter", function(owner)
        local entry = row.entry
        if entry and entry.sold then
            -- It lies in no slot now: the item's tooltip, by its link.
            if entry.link then
                GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(entry.link)
                GameTooltip:Show()
            end
        elseif entry then
            GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
            GameTooltip:SetBagItem(entry.bag, entry.slot)
            GameTooltip:Show()
            CaerdonWardrobe:LightItem(entry.itemID)
        end
    end)
    item:SetScript("OnLeave", function()
        GameTooltip:Hide()
        CaerdonWardrobe:LightItem(nil)
    end)
    -- A row that goes while the pointer is on it gets no OnLeave.
    item:SetScript("OnHide", function()
        CaerdonWardrobe:LightItem(nil)
    end)
    row.item = item

    self.rows[index] = row
    NS.Windows:AddPart(row, self.frame)
    return row
end

-- The line at the foot: a batch under way, else what the last batch came to. The strip above
-- it: what the player did last or is asked, else what went wrong with the last batch. While a
-- batch runs there is none.
function Window:ShowStatus(state)
    local foot, text, warning, action = "", nil, false, nil
    local result, bad, head, sold
    if state.last then
        result, bad, head, sold = ResultText(state.last)
    end
    if state.selling then
        foot = string.format(L["Selling %d of %d"], math.min(state.selling.sold + 1, state.selling.total), state.selling.total)
    else
        if state.last then
            -- What went wrong is the strip's; the foot has what was sold all the same.
            foot = bad and (sold or "") or result
        end
        if self.note then
            text, warning, action = self.note.text, self.note.warning == true, self.note.action
        elseif bad and head and state.last ~= self.closedResult then
            text, warning = head, true
        end
    end
    self.status:SetText(foot)

    local shown = text ~= nil
    self.noticeText:SetText(text or "")
    if warning then
        self.noticeText:SetTextColor(1, 0.5, 0.1)
    else
        self.noticeText:SetTextColor(1, 1, 1)
    end
    if action then
        self.noteButton:SetText(action == "keep" and L["Keep"] or L["Undo"])
    end
    self.noteButton:SetShown(action ~= nil)
    self.noticeText:SetPoint("RIGHT", action and self.noteButton or self.noticeClose, "LEFT", -8, 0)
    self.notice:SetShown(shown)
    -- The rows end where the strip begins.
    self.scroll:SetPoint("BOTTOMRIGHT", self.list, "BOTTOMRIGHT", -SCROLL_BAR_ROOM, shown and (NOTICE_HEIGHT + 3) or 3)
end

-- The strip's own close button: the question is answered with no, the line was read.
function Window:CloseNotice()
    if self.note then
        self.note = nil
    else
        self.closedResult = CaerdonSellList:GetState().last
    end
    self:Refresh()
end

function Window:Refresh()
    if not self.frame then
        return
    end
    local state = CaerdonSellList:GetState()
    local selling = state.selling ~= nil
    local pin = nil
    -- The piles to sell, then what was sold during this visit.
    local entries = {}
    for _, entry in ipairs(state.rows) do
        entries[#entries + 1] = entry
    end
    for _, record in ipairs(state.sold) do
        entries[#entries + 1] = record
    end
    for index, entry in ipairs(entries) do
        local row = self:Row(index)
        local sold = entry.sold == true
        row.entry = entry
        row.icon:SetTexture(entry.icon or UNKNOWN_ICON)
        row.icon:SetDesaturated(sold)
        row.count:SetText(entry.count > 1 and tostring(entry.count) or "")
        row.name:SetText(entry.name)
        local color = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality] or nil
        if sold then
            row.name:SetTextColor(0.6, 0.6, 0.6)
        elseif color then
            row.name:SetTextColor(color.r, color.g, color.b)
        else
            row.name:SetTextColor(1, 1, 1)
        end
        local reason = entry.ruleText or ""
        if entry.byRule then
            pin = pin or Pin()
            reason = pin .. reason
        end
        if sold and entry.lastChance then
            -- The next click's sales push it out of the buyback.
            reason = reason ~= "" and string.format(L["Last chance: %s"], reason) or L["Last chance"]
            row.reason:SetTextColor(1, 0.5, 0.1)
        else
            if sold then
                reason = reason ~= "" and string.format(L["Sold: %s"], reason) or L["Sold"]
            end
            row.reason:SetTextColor(0.5, 0.5, 0.5)
        end
        row.reason:SetText(reason)
        row.price:SetText(Money(entry.worth))
        row.action:SetText(sold and L["Buy back"] or L["Keep"])
        -- Nothing is kept from under a batch that is being sold, and nothing bought back
        -- beside one; a pile that was asked back is waited for.
        row.action:SetEnabled(not selling and not (sold and entry.buying ~= nil))
        row:SetAlpha((selling or sold or entry.inBatch) and 1 or WAITING_ALPHA)
        -- For the debug key: the pile's slot, or the link of one that lies in none.
        row.item.bagID, row.item.slotID = not sold and entry.bag or nil, not sold and entry.slot or nil
        row.item.caerdonDebugItemLink = sold and entry.link or nil
        row:Show()
    end
    for index = #entries + 1, #self.rows do
        self.rows[index].entry = nil
        self.rows[index]:Hide()
    end
    self.content:SetHeight(math.max(1, #entries * ROW_HEIGHT))
    self.empty:SetText(state.waiting > 0 and L["Looking through your bags..."] or L["Nothing to sell."])
    self.empty:SetShown(#entries == 0)
    self.auto:SetChecked(state.automatic)

    if selling then
        self.sell:SetText(L["Stop"])
        self.sell:SetEnabled(true)
    else
        self.sell:SetText(string.format(L["Sell %d"], state.batch))
        self.sell:SetEnabled(state.batch > 0)
    end
    self.worth:SetText(state.batch > 0 and Money(state.worth) or "")
    self:ShowStatus(state)
end

-- Where it stands by itself: beside the vendor's window, the game's or the one an interface
-- addon has in its place, else left of the middle (NS.Windows). Returns what it stands beside.
function Window:PlaceByItself(withoutHost)
    return NS.Windows:PlaceBeside(self.frame, "sell", function()
        return MerchantFrame
    end, HEIGHT, withoutHost)
end

-- Where the player has put it, there. Else where it stands by itself.
function Window:Place()
    if self.moved then
        return
    end
    local frame = self.frame
    local place = SavedPlace()
    if place then
        frame:ClearAllPoints()
        frame:SetHeight(HEIGHT)
        frame:SetPoint(place[1], UIParent, place[2], place[3], place[4])
    else
        self:PlaceByItself()
    end
end

function Window:Show()
    if not self.frame then
        self:Build()
    end
    if not self.frame:IsShown() then
        self.note = nil
        self:Place()
        self.frame:Show()
    end
    CaerdonSellList:SetWatched(true)
    self:Refresh()
end

-- The window is off the screen, whoever took it there. Closed during a visit it was the
-- player who did, and it stays away until the next vendor.
function Window:OnHidden()
    CaerdonSellList:SetWatched(false)
    CaerdonWardrobe:LightItem(nil)
    self.note = nil
    if CaerdonSellList:GetState().open then
        CaerdonSellList:Dismiss()
    end
end

function Window:Close()
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
        self:OnHidden()
    end
end

-- The list changed, a batch moved on, or a vendor's window opened or closed.
function Window:OnListChanged()
    local state = CaerdonSellList:GetState()
    -- An automatic sale with no window on screen says in the chat what it came to: nothing
    -- else would.
    local last = state.last
    if last and last.automatic and self.announced ~= last then
        self.announced = last
        if not (self.frame and self.frame:IsShown()) then
            local text = ResultText(last)
            if text ~= "" then
                print(MESSAGE_PREFIX .. text)
            end
        end
    end
    if not state.open then
        self:Close()
    elseif self.frame and self.frame:IsShown() then
        self:Refresh()
    elseif state.opensItself then
        self:Show()
    end
end

-- "/caerdon sell": the list, at a vendor, whether or not it opens by itself.
function Window:Open()
    if not CaerdonSellList:GetState().open then
        print(MESSAGE_PREFIX .. L["Open a vendor's window first: the list is of what you can sell there."])
        return false
    end
    self:Show()
    CaerdonSellList:Look()
    self:Refresh()
    return true
end

function Window:OnSellClicked()
    if CaerdonSellList:IsSelling() then
        CaerdonSellList:Stop()
        return
    end
    self.note = nil
    local began, why = CaerdonSellList:SellBatch()
    if not began and why == "combat" then
        self.note = { text = L["Not in combat."], warning = true }
    end
    self:Refresh()
end

-- A row's button: the item is kept from now on, and the line says so with the way back.
function Window:Keep(entry)
    if CaerdonSellList:IsSelling() then
        return
    end
    local changed, before = CaerdonItemRules:KeepAll(entry.itemID)
    if changed then
        self.note = { text = string.format(L["%s is kept"], tostring(entry.name)), action = "undo",
            itemID = entry.itemID, before = before }
        self:Refresh()
    end
end

function Window:Undo()
    local note = self.note
    if not (note and note.action == "undo") then
        return
    end
    self.note = nil
    CaerdonItemRules:Replace(note.itemID, note.before)
    self:Refresh()
end

-- The line's "Keep": the item that came back is kept from now on.
function Window:KeepNoted()
    local note = self.note
    if not (note and note.action == "keep") then
        return
    end
    self.note = nil
    self:Keep({ itemID = note.itemID, name = note.name })
    self:Refresh()
end

-- A sold row's button.
function Window:BuyBack(entry)
    local asked, why = CaerdonSellList:BuyBack(entry)
    if not asked and why == "gone" then
        self.note = { text = string.format(L["%s is no longer in the buyback."], tostring(entry.name)), warning = true }
    end
    self:Refresh()
end

-- A pile the list sold is back in the bags. The first time for an item the player is asked
-- whether to keep it from now on: by the strip at the list's foot where the window is on
-- screen, else by a dialog of the game's.
function Window:OnBoughtBack(info)
    if self.frame and self.frame:IsShown() then
        if info.ask then
            self.note = { text = string.format(L["%s is back. Keep it from now on?"], tostring(info.name)), action = "keep",
                itemID = info.itemID, name = info.name }
        elseif self.note and self.note.action ~= "undo" then
            self.note = nil
        end
        self:Refresh()
    elseif info.ask and StaticPopupDialogs and StaticPopup_Show then
        if not StaticPopupDialogs[KEEP_DIALOG] then
            StaticPopupDialogs[KEEP_DIALOG] = {
                text = "|cffffd100Caerdon Wardrobe|r\n\n" .. L["You bought back %s, which was sold from your sell list. Keep it from now on?"],
                button1 = L["Keep"],
                button2 = L["No"],
                OnAccept = function(_, itemID)
                    if type(itemID) == "number" then
                        CaerdonItemRules:KeepAll(itemID)
                    end
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
                preferredIndex = 3,
            }
        end
        StaticPopup_Show(KEEP_DIALOG, info.link or info.name, nil, info.itemID)
    end
end

-- To the page that has the sell icon's rules, at that icon's block.
function Window:OpenSettings()
    if InCombatLockdown and InCombatLockdown() then
        print(MESSAGE_PREFIX .. L["The settings can't be opened in combat."])
        return
    end
    local page = NS.IconsPage
    local category = page and page.category
    local id = category and ((category.GetID and category:GetID()) or category.ID)
    if type(id) ~= "number" then
        NS:OpenSettings()
        return
    end
    Settings.OpenToCategory(id)
    -- Down to the sell icon's block, once the page is on screen and has its places; a second
    -- time where it had none yet.
    C_Timer.After(0, function()
        if not page:ScrollTo("sellable") then
            C_Timer.After(0.2, function()
                page:ScrollTo("sellable")
            end)
        end
    end)
end

CaerdonSellList:OnChanged(function()
    Window:OnListChanged()
end)
CaerdonSellList:OnBoughtBack(function(info)
    Window:OnBoughtBack(info)
end)
