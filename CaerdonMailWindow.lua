-- The mail list's window (CaerdonMailList.lua): what is to be mailed, to whom, and the button
-- that mails it.
--
-- It comes with a mailbox where the list has a row, and goes with it. It is a window of its
-- own and no part of the game's mail window, and nothing of it is on that window's Send tab:
-- an addon that draws the mailbox itself (Daylight UI) holds the game's window aside.
--
-- A tool, laid out as one (author decision: icons and one fact a row, no prose). The piles
-- are grouped by the toon they go to: a line for the toon with how much it gets and a button
-- that sends its piles alone, then a row per pile with the item's icon and count, its name in
-- the colour of its quality, under it why it is one to send (the rule's words, with the pin
-- where the rule is the player's own), the toon it goes to where the rule names several,
-- which can be changed there, and a button that keeps the item from now on. A toon no mail
-- can go to has its piles listed all the same, with why in the place of its button.
--
-- "Keep" on a row is the item rules' keep (CaerdonItemRules:KeepAll): the item is never one to
-- sell or to mail again, on any toon. It asks nothing; the line that says so has a button
-- that takes it back, as on the sell list.
--
-- What went during the visit stays, under its toon and after the piles still to go: the same
-- row, gray, with a check mark where its button was (author decision). It has no button: a
-- mail cannot be taken back. The rows are gone with the next mailbox.
--
-- Above the list: the switch for the automatic mailing (the Icons page has the same one), and
-- the way to the settings. An automatic mailing with no window on screen says in the chat
-- what it came to.

local ADDON_NAME, NS = ...
local L = NS.L

local Window = {}
NS.MailWindow = Window

local MESSAGE_PREFIX = "|cffffd100Caerdon Wardrobe:|r "
local WIDTH, HEIGHT = 460, 430
local ROW_HEIGHT, HEADER_HEIGHT, ICON_SIZE = 38, 26, 30
local ACTION_WIDTH, TOON_WIDTH = 64, 130
-- The room the game's scroll bar takes beside a scroll frame.
local SCROLL_BAR_ROOM = 22
local LIST_TOP, LIST_BOTTOM = 54, 42
local NOTICE_HEIGHT = 40
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local PIN_SIZE = 12
-- The mark of a pile that went: the game's own check mark (in both clients' code).
local SENT_MARK = "|A:common-icon-checkmark:14:14|a "

local function SetHover(frame, titleOf, textOf)
    frame:SetScript("OnEnter", function(owner)
        local title = type(titleOf) == "function" and titleOf() or titleOf
        local text = type(textOf) == "function" and textOf() or textOf
        if not title or title == "" then
            return
        end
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

-- Why no mail goes to a toon, in a few words for its line and in full for the hover text.
local function BlockedText(group)
    if group.blocked == "notListed" then
        return L["Not one of your characters"],
            "The game lists characters of yours by this first name, and this toon is not among them. It may have been deleted or renamed: forget it on the Toons page of the settings, or log it in once."
    elseif group.blocked == "unseen" then
        return L["Log it in once"],
            "The game does not list this toon among your characters, and it was not played with the addon lately. Nothing is mailed to a name that may be a stranger's by now: log the toon in once, or forget it on the Toons page of the settings."
    elseif group.blocked then
        return L["Log it in once"],
            "The addon knows this toon by its first name alone, which the game does not take as a mail's recipient. Log the toon in once, so that both of its names are known."
    end
    return nil
end

-- What went wrong with a toon's mail, in a few words.
local function StoppedText(stopped)
    if stopped.text and stopped.text ~= "" then
        return stopped.text
    elseif stopped.reason == "cancelled" then
        return L["Not confirmed"]
    elseif stopped.reason == "timeout" then
        return L["The game did not answer"]
    end
    return L["The mail failed"]
end

-- What came of the mails, in a line: what stopped them, where something did, and how much
-- went. Second value: whether it is one to notice.
local function ResultText(result)
    local reason = result.reason
    local head, warning = nil, true
    if reason == "asked" then
        head = string.format(L["The game asks about %s first."], tostring(result.name))
    elseif reason == "confirm" then
        head = L["The game asks about this recipient first."]
    elseif reason == "timeout" then
        head = L["The game did not answer."]
    elseif reason == "busy" then
        head = L["The mailbox stayed busy."]
    elseif reason == "refused" then
        head = L["The game refused the mailing."]
    elseif reason == "cursor" then
        head = L["Something is on your pointer."]
    elseif reason == "attached" then
        head = L["The mail on the Send tab holds something."]
    elseif reason == "money" then
        head = L["Not enough money for the postage."]
    elseif reason == "combat" then
        head = L["Not in combat."]
    elseif reason == "stopped" then
        head, warning = L["Stopped."], false
    elseif result.failed and #result.failed > 0 then
        local first = result.failed[1]
        head = string.format(L["Not sent to %s: %s"], tostring(first.toon), StoppedText(first))
    elseif result.skipped > 0 and result.skippedText then
        head = string.format(L["%d not sent: %s"], result.skipped, result.skippedText)
    else
        warning = false
    end
    local sent = nil
    if result.sent > 0 then
        -- "Mailing" for a mail that went (author's word): "1 mailing", "3 mailings".
        sent = string.format(result.mails == 1 and L["Sent %d in %d mailing, postage %s"] or L["Sent %d in %d mailings, postage %s"],
            result.sent, result.mails, Money(result.postage))
    end
    if head and sent then
        return head .. " " .. sent, warning, head, sent
    end
    return head or sent or "", warning, head, sent
end

-- Why the visit's automatic mailing did not begin: its postage against the toon's money.
local function HeldText(held)
    return string.format(L["Not mailed automatically: the postage (%s) is more than %d%% of your money."],
        Money(held.postage), math.floor(held.share * 100 + 0.5))
end

-- A dropdown of the game's own kind. Its menu is made each time it opens (choicesOf, with
-- valueOf's answer marked), and its text is the owner's to set (OverrideText).
local function CreateDropdown(parent, width, choicesOf, valueOf, choose)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(width)
    dropdown:SetupMenu(function(_, root)
        local current = valueOf()
        for _, choice in ipairs(choicesOf() or {}) do
            root:CreateRadio(choice.title, function(value)
                return value == current
            end, function(value)
                choose(value)
            end, choice.value)
        end
    end)
    return dropdown
end

-- Where the player put the window, kept with the settings: { point, the screen's point, x, y }.
-- None while it stands where this code puts it.
local function SavedPlace()
    local saved = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Mail or nil
    local place = type(saved) == "table" and saved.WindowPlace or nil
    if type(place) == "table" and type(place[1]) == "string" and type(place[2]) == "string" and
        type(place[3]) == "number" and type(place[4]) == "number" then
        return place
    end
    return nil
end

-- The window was dragged: where it is now is where it comes back, after a reload too.
local function SavePlace(frame)
    local saved = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Mail or nil
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    if type(saved) == "table" and type(point) == "string" and type(x) == "number" and type(y) == "number" then
        saved.WindowPlace = { point, type(relativePoint) == "string" and relativePoint or point, x, y }
    end
end

-- The window stands by itself again.
local function ForgetPlace()
    local saved = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Mail or nil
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
    local frame = CreateFrame("Frame", "CaerdonWardrobeMailList", UIParent, "BasicFrameTemplateWithInset")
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
        -- Let go close to its own place beside the mailbox, it stands there by itself again.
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
    -- Escape closes it, as it does the mailbox with it.
    if UISpecialFrames then
        table.insert(UISpecialFrames, frame:GetName())
    end
    if frame.TitleText then
        frame.TitleText:SetText("Caerdon Wardrobe: Mail")
    end
    -- Its own button and Escape hide it with no word to this code. Where it is only off the
    -- screen with everything else (the whole interface hidden), it was not closed.
    frame:SetScript("OnHide", function(hidden)
        if not hidden:IsShown() then
            self:OnHidden()
        end
    end)

    -- The automatic mailing's switch, and the way to the settings.
    local auto = CreateFrame("CheckButton", "CaerdonWardrobeMailListAuto", frame, "InterfaceOptionsCheckButtonTemplate")
    auto:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -25)
    auto.label = auto.Text or _G[auto:GetName() .. "Text"]
    if auto.label then
        auto.label:SetText(L["Send automatically"])
        local labelWidth = auto.label:GetStringWidth()
        if labelWidth and labelWidth > 0 then
            auto:SetHitRectInsets(0, -labelWidth, 0, 0)
        end
    end
    auto:SetScript("OnClick", function(button)
        CaerdonMailList:SetAutomatic(button:GetChecked() and true or false)
    end)
    auto:SetScript("OnEnter", function(owner)
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip, L["Send automatically"])
        GameTooltip_AddNormalLine(GameTooltip, "From your next visit to a mailbox on, the list is mailed as the mailbox opens, with no click: what \"Send all\" would send then, once a visit.", true)
        GameTooltip_AddNormalLine(GameTooltip, "Only to a toon the game lists among your characters. A toon whose automatic mail fails gets none again until you log out or reload; its \"Send\" button still works.", true)
        GameTooltip_AddNormalLine(GameTooltip, "Not where the postage would come to more than 5% of this toon's money: then the list waits for a click.", true)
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
        "Opens the settings at the mail icon's rules: which items get the icon is what this list sends.")

    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -LIST_TOP)
    list:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, LIST_BOTTOM)
    local shade = list:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(list)
    shade:SetColorTexture(0, 0, 0, 0.3)
    local scroll = CreateFrame("ScrollFrame", "CaerdonWardrobeMailListScroll", list, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 2, -3)
    scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -SCROLL_BAR_ROOM, 3)
    local contentWidth = WIDTH - 20 - SCROLL_BAR_ROOM - 2
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(contentWidth, 1)
    scroll:SetScrollChild(content)
    local empty = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER", list, "CENTER", 0, 0)

    -- The foot's line: mails under way, or what the last ones came to. It ends where the
    -- count of what goes begins, and is cut there.
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 16)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)

    -- What the player did last, or what went wrong: an item kept with the way back, a mail
    -- that did not go. A strip at the foot of the list, which makes room for it.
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
    local noticeClose = CreateFrame("Button", nil, notice, "UIPanelCloseButtonNoScripts")
    noticeClose:SetSize(22, 22)
    noticeClose:SetPoint("RIGHT", notice, "RIGHT", -2, 0)
    noticeClose:SetScript("OnClick", function()
        self:CloseNotice()
    end)
    local noteButton = CreateFrame("Button", nil, notice, "UIPanelButtonTemplate")
    noteButton:SetSize(64, 22)
    noteButton:SetPoint("RIGHT", noticeClose, "LEFT", -2, 0)
    noteButton:SetText(L["Undo"])
    local noticeText = notice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noticeText:SetPoint("LEFT", notice, "LEFT", 10, 0)
    noticeText:SetPoint("RIGHT", noteButton, "LEFT", -8, 0)
    noticeText:SetJustifyH("LEFT")
    noticeText:SetWordWrap(true)
    noticeText:SetMaxLines(2)
    noteButton:Hide()
    noteButton:SetScript("OnClick", function()
        self:Undo()
    end)
    SetHover(noteButton, L["Undo"], "Gives the item the rule it had before, or none.")

    local send = CreateFrame("Button", "CaerdonWardrobeMailListSend", frame, "UIPanelButtonTemplate")
    send:SetSize(96, 24)
    send:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 10)
    send:SetScript("OnClick", function()
        self:OnSendClicked()
    end)
    SetHover(send, function()
        return send:GetText() or ""
    end, function()
        if CaerdonMailList:IsSending() then
            return "Ends the mailing after the mail that is under way."
        end
        return "Mails every pile of the list to its toon, one mail after another: " .. (ATTACHMENTS_MAX_SEND or 12) ..
            " piles a mail at the most, each for the game's postage. A toon whose mail fails gets nothing more until you open the mailbox again."
    end)
    -- How much goes, beside its button.
    local amount = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    amount:SetPoint("RIGHT", send, "LEFT", -8, 0)
    amount:SetJustifyH("RIGHT")
    status:SetPoint("RIGHT", amount, "LEFT", -8, 0)

    self.frame, self.list, self.scroll, self.content, self.contentWidth = frame, list, scroll, content, contentWidth
    self.empty, self.status, self.noteButton, self.send, self.amount = empty, status, noteButton, send, amount
    self.settings, self.auto = settings, auto
    self.notice, self.noticeText, self.noticeClose = notice, noticeText, noticeClose
    self.rows, self.headers = {}, {}

    -- Its look and its place are the window module's: an interface addon with a window of its
    -- own in the game's place has this one hung on that, and dressed as its windows are.
    NS.Windows:Add(frame, "mail")
    NS.Windows:Follow(frame, "mail", function(withoutHost)
        return self:PlaceByItself(withoutHost)
    end, function()
        return self.moved or SavedPlace() ~= nil
    end)

    -- A letter that is read opens where this window stands: it makes room, and comes back.
    if OpenMailFrame and OpenMailFrame.HookScript then
        local function Again()
            if frame:IsShown() then
                self:Place()
            end
        end
        OpenMailFrame:HookScript("OnShow", Again)
        OpenMailFrame:HookScript("OnHide", Again)
    end
end

-- A toon's line: its name, how much it gets or why it gets nothing, and the button that
-- sends its piles alone.
function Window:Header(index)
    local header = self.headers[index]
    if header then
        return header
    end
    header = CreateFrame("Frame", nil, self.content)
    header:SetSize(self.contentWidth, HEADER_HEIGHT)
    local back = header:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(header)
    back:SetColorTexture(1, 0.82, 0, 0.08)

    local action = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
    action:SetSize(ACTION_WIDTH, 20)
    action:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    action:SetText(L["Send"])
    action:SetScript("OnClick", function()
        if header.group then
            self:SendTo(header.group.toon)
        end
    end)
    SetHover(action, L["Send"], function()
        local group = header.group
        return group and string.format("Mails this toon's piles alone, as %s.", tostring(group.recipient)) or nil
    end)
    header.action = action

    -- The name and the fact, with what is behind the fact under the pointer.
    local words = CreateFrame("Frame", nil, header)
    words:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
    words:SetPoint("BOTTOMRIGHT", action, "BOTTOMLEFT", -6, 0)
    header.name = words:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header.name:SetPoint("LEFT", words, "LEFT", 6, 0)
    header.name:SetJustifyH("LEFT")
    header.fact = words:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    header.fact:SetPoint("RIGHT", words, "RIGHT", 0, 0)
    header.fact:SetPoint("LEFT", header.name, "RIGHT", 8, 0)
    header.fact:SetJustifyH("RIGHT")
    header.fact:SetWordWrap(false)
    SetHover(words, function()
        return header.section and header.section.toon or nil
    end, function()
        local group = header.group
        if not group then
            local section = header.section
            return section and string.format("Mailed as %s during this visit.", tostring(section.recipient)) or nil
        elseif group.stopped then
            return string.format("A mail to this toon did not go (%s). Nothing more is sent to it until you open the mailbox again.",
                StoppedText(group.stopped))
        elseif group.blocked then
            return select(2, BlockedText(group))
        elseif group.how == "record" then
            return "The game lists no character of yours by this name; the addon saw the toon played lately, and mails to the name its records have. An automatic mailing leaves this toon to its button."
        elseif CaerdonMailList:HasAutomaticFailed(group.toon) then
            return string.format("Mailed as %s, which is how the game lists the toon among your characters. An automatic mail to it did not go, so until you log out or reload it is left to this button.",
                tostring(group.recipient))
        end
        return string.format("Mailed as %s, which is how the game lists the toon among your characters.", tostring(group.recipient))
    end)
    header.words = words

    self.headers[index] = header
    NS.Windows:AddPart(header, self.frame)
    return header
end

function Window:Row(index)
    local row = self.rows[index]
    if row then
        return row
    end
    local content = self.content
    row = CreateFrame("Frame", nil, content)
    row:SetSize(self.contentWidth, ROW_HEIGHT)
    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints(row)
    stripe:SetColorTexture(1, 1, 1, 0.04)
    row.stripe = stripe

    local action = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    action:SetSize(ACTION_WIDTH, 22)
    action:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    action:SetText(L["Keep"])
    action:SetScript("OnClick", function()
        if row.entry then
            self:Keep(row.entry)
        end
    end)
    SetHover(action, L["Keep"],
        "Never marked to sell or to mail again, on any toon. It goes on your list of item rules (Items, in the settings), where this can be changed.")
    row.action = action
    -- In the button's place on a pile that went.
    row.done = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.done:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.done:SetJustifyH("RIGHT")
    row.done:SetText(SENT_MARK .. L["Sent"])
    row.done:Hide()

    -- The toon the pile goes to, where its rule names more than one: the others are in the menu.
    local toon = CreateDropdown(row, TOON_WIDTH, function()
        local choices = {}
        for _, candidate in ipairs(row.entry and row.entry.candidates or {}) do
            choices[#choices + 1] = { value = candidate.toon,
                title = candidate.fact and string.format("%s  |cff808080%s|r", candidate.toon, candidate.fact) or candidate.toon }
        end
        return choices
    end, function()
        return row.entry and row.entry.toon or nil
    end, function(value)
        if row.entry then
            self:GiveTo(row.entry, value)
        end
    end)
    toon:SetPoint("RIGHT", action, "LEFT", -6, 0)
    row.toon = toon

    -- The pile: its icon with the count, its name, and under it why it is one to send. The
    -- slot's own tooltip under the pointer, and the item's copies lit in the bags meanwhile.
    local item = CreateFrame("Button", nil, row)
    item:SetPoint("LEFT", row, "LEFT", 4, 0)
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
    row.reason:SetTextColor(0.5, 0.5, 0.5)
    item:SetScript("OnEnter", function(owner)
        local entry = row.entry
        if entry and entry.sent then
            -- It lies in no slot any more: the item's own tooltip.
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

-- The line at the foot: mails under way, else what the last ones came to. The strip above
-- it: what the player did last, else what went wrong. While mails are sent there is none.
function Window:ShowStatus(state)
    local foot, text, warning, action = "", nil, false, nil
    local result, bad, head, sent
    if state.last then
        result, bad, head, sent = ResultText(state.last)
    end
    if state.sending then
        foot = string.format(L["Sending to %s: %d of %d"], tostring(state.sending.toon or ""),
            math.min(state.sending.sent + 1, state.sending.total), state.sending.total)
    else
        if state.last then
            -- What went wrong is the strip's; the foot has what was sent all the same.
            foot = bad and (sent or "") or result
        end
        if self.note then
            text, warning, action = self.note.text, self.note.warning == true, self.note.action
        elseif bad and head and state.last ~= self.closedResult then
            text, warning = head, true
        elseif state.held and state.held ~= self.closedHeld then
            -- The visit's automatic mailing did not begin: the buttons are there for it.
            text, warning = HeldText(state.held), true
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
    self.noteButton:SetShown(action ~= nil)
    self.noticeText:SetPoint("RIGHT", action and self.noteButton or self.noticeClose, "LEFT", -8, 0)
    self.notice:SetShown(shown)
    -- The rows end where the strip begins.
    self.scroll:SetPoint("BOTTOMRIGHT", self.list, "BOTTOMRIGHT", -SCROLL_BAR_ROOM, shown and (NOTICE_HEIGHT + 3) or 3)
end

-- The strip's own close button: the line was read.
function Window:CloseNotice()
    if self.note then
        self.note = nil
    else
        local state = CaerdonMailList:GetState()
        self.closedResult, self.closedHeld = state.last, state.held
    end
    self:Refresh()
end

function Window:Refresh()
    if not self.frame then
        return
    end
    local state = CaerdonMailList:GetState()
    local sending = state.sending ~= nil
    local pin = nil
    local y, headers, rows = 0, 0, 0
    -- A toon's piles still to go, then what went to it during this visit; a toon everything
    -- went to has its line all the same.
    local sections, byToon = {}, {}
    for _, group in ipairs(state.groups) do
        local section = { toon = group.toon, group = group, recipient = group.recipient, rows = group.rows, sent = {} }
        sections[#sections + 1] = section
        byToon[group.toon] = section
    end
    for _, went in ipairs(state.sent) do
        local section = byToon[went.toon]
        if section then
            section.sent = went.rows
        else
            sections[#sections + 1] = { toon = went.toon, recipient = went.recipient, rows = {}, sent = went.rows }
        end
    end
    table.sort(sections, function(a, b) return a.toon < b.toon end)
    for _, section in ipairs(sections) do
        local group = section.group
        headers = headers + 1
        local header = self:Header(headers)
        header.group, header.section = group, section
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
        y = y + HEADER_HEIGHT
        header.name:SetText(section.toon)
        local fact, warning
        if not group then
            fact = SENT_MARK .. string.format(L["%d sent"], #section.sent)
        elseif group.stopped then
            fact, warning = StoppedText(group.stopped), true
        elseif group.blocked then
            fact, warning = BlockedText(group), true
        elseif group.mails > 1 then
            fact = string.format(L["%d piles, %d mailings"], #group.rows, group.mails)
        else
            fact = string.format(#group.rows == 1 and L["%d pile"] or L["%d piles"], #group.rows)
        end
        header.fact:SetText(fact or "")
        if warning then
            header.fact:SetTextColor(1, 0.5, 0.1)
        else
            header.fact:SetTextColor(0.5, 0.5, 0.5)
        end
        -- A toon no mail goes to has no button: its line says why.
        header.action:SetShown(group ~= nil and group.sendable == true)
        header.action:SetEnabled(not sending)
        header:Show()

        local entries = {}
        for _, entry in ipairs(section.rows) do
            entries[#entries + 1] = entry
        end
        for _, entry in ipairs(section.sent) do
            entries[#entries + 1] = entry
        end
        for index, entry in ipairs(entries) do
            rows = rows + 1
            local row = self:Row(rows)
            local sent = entry.sent == true
            row.entry = entry
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
            y = y + ROW_HEIGHT
            row.stripe:SetShown(index % 2 == 0)
            row.icon:SetTexture(entry.icon or UNKNOWN_ICON)
            row.icon:SetDesaturated(sent)
            row.count:SetText(entry.count > 1 and tostring(entry.count) or "")
            row.name:SetText(entry.name)
            local color = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality] or nil
            if sent then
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
            row.reason:SetText(reason)
            -- The toon's menu where there is a choice; the pile's words end where it begins.
            -- A pile that went has neither menu nor button: the check mark in their place.
            local choice = not sent and #entry.candidates > 1
            row.toon:SetShown(choice)
            if choice then
                row.toon:OverrideText(entry.toon)
                row.toon:SetEnabled(not sending)
            end
            row.action:SetShown(not sent)
            row.done:SetShown(sent)
            row.item:SetPoint("RIGHT", sent and row.done or (choice and row.toon or row.action), "LEFT", -8, 0)
            -- Nothing is kept from under mails that are being sent.
            row.action:SetEnabled(not sending)
            row:SetAlpha((sent or (group and group.sendable)) and 1 or 0.6)
            -- For the debug key: the pile's slot, or the link of one that lies in none.
            row.item.bagID, row.item.slotID = not sent and entry.bag or nil, not sent and entry.slot or nil
            row.item.caerdonDebugItemLink = sent and entry.link or nil
            row:Show()
        end
    end
    for index = headers + 1, #self.headers do
        self.headers[index].group, self.headers[index].section = nil, nil
        self.headers[index]:Hide()
    end
    for index = rows + 1, #self.rows do
        self.rows[index].entry = nil
        self.rows[index]:Hide()
    end
    self.content:SetHeight(math.max(1, y))
    self.empty:SetText(state.waiting > 0 and L["Looking through your bags..."] or L["Nothing to mail."])
    self.empty:SetShown(rows == 0)
    self.auto:SetChecked(state.automatic)

    if sending then
        self.send:SetText(L["Stop"])
        self.send:SetEnabled(true)
        self.amount:SetText("")
    else
        self.send:SetText(L["Send all"])
        self.send:SetEnabled(state.sendable > 0)
        self.amount:SetText(state.sendable > 0 and string.format(state.toons == 1 and L["%d to %d toon"] or L["%d to %d toons"],
            state.sendable, state.toons) or "")
    end
    self:ShowStatus(state)
end

-- Where it stands by itself: beside the mailbox, the game's (beside the letter that is read
-- where one is) or the one an interface addon has in its place, else left of the middle
-- (NS.Windows). Returns what it stands beside.
function Window:PlaceByItself(withoutHost)
    return NS.Windows:PlaceBeside(self.frame, "mail", function()
        return OpenMailFrame, MailFrame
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
    CaerdonMailList:SetWatched(true)
    self:Refresh()
end

-- The window is off the screen, whoever took it there. Closed while the mailbox is open it
-- was the player who did, and it stays away until the next mailbox.
function Window:OnHidden()
    CaerdonMailList:SetWatched(false)
    CaerdonWardrobe:LightItem(nil)
    self.note = nil
    if CaerdonMailList:GetState().open then
        CaerdonMailList:Dismiss()
    end
end

function Window:Close()
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
        self:OnHidden()
    end
end

-- For the Debug Frame export: the window, and the game's two that it stands beside.
function Window:GetDebugState()
    return { window = FrameFacts(self.frame), moved = self.moved == true, saved = SavedPlace(),
        mailFrame = FrameFacts(MailFrame), letter = FrameFacts(OpenMailFrame) }
end

-- The list changed, the mails moved on, or a mailbox opened or closed.
function Window:OnListChanged()
    local state = CaerdonMailList:GetState()
    -- An automatic mailing with no window on screen says in the chat what it came to: nothing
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
    -- So does one that did not begin for its postage, once while the game runs: with the list
    -- switched off nothing else says why the piles are still there.
    if state.held and not self.heldSaid and not (self.frame and self.frame:IsShown()) and not state.opensItself then
        self.heldSaid = true
        print(MESSAGE_PREFIX .. HeldText(state.held) .. " " .. L["/caerdon mail opens the list."])
    end
    if not state.open then
        self:Close()
    elseif self.frame and self.frame:IsShown() then
        self:Refresh()
    elseif state.opensItself then
        self:Show()
    end
end

-- "/caerdon mail": the list, at a mailbox, whether or not it opens by itself.
function Window:Open()
    if not CaerdonMailList:GetState().open then
        print(MESSAGE_PREFIX .. L["Open a mailbox first: the list is of what you can mail from there."])
        return false
    end
    self:Show()
    CaerdonMailList:Look()
    self:Refresh()
    return true
end

-- Why the mails did not begin, where the player should know.
local BEGIN_TEXT = {
    combat = L["Not in combat."],
    cursor = L["Something is on your pointer."],
    attached = L["The mail on the Send tab holds something."],
}

function Window:Begin(toon)
    self.note = nil
    local began, why = CaerdonMailList:Send(toon)
    if not began and BEGIN_TEXT[why] then
        self.note = { text = BEGIN_TEXT[why], warning = true }
    end
    self:Refresh()
end

function Window:OnSendClicked()
    if CaerdonMailList:IsSending() then
        CaerdonMailList:Stop()
        return
    end
    self:Begin(nil)
end

-- A toon's own button.
function Window:SendTo(toon)
    if not CaerdonMailList:IsSending() then
        self:Begin(toon)
    end
end

-- A row's menu: the pile goes to another of the toons its rule names.
function Window:GiveTo(entry, toon)
    if CaerdonMailList:IsSending() or entry.toon == toon then
        return
    end
    self.note = nil
    CaerdonMailList:SetToon(entry, toon)
    self:Refresh()
end

-- A row's button: the item is kept from now on, and the line says so with the way back.
function Window:Keep(entry)
    if CaerdonMailList:IsSending() then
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

-- To the page that has the mail icon's rules, at that icon's block.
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
    -- Down to the mail icon's block, once the page is on screen and has its places; a second
    -- time where it had none yet.
    C_Timer.After(0, function()
        if not page:ScrollTo("send") then
            C_Timer.After(0.2, function()
                page:ScrollTo("send")
            end)
        end
    end)
end

CaerdonMailList:OnChanged(function()
    Window:OnListChanged()
end)
