local CaerdonWardrobeConfigItems = CreateFromMixins(CaerdonWardrobeConfigPanelMixin)

local ADDON_NAME, NS = ...
local L = NS.L

-- The player's item rules (CaerdonItemRules.lua): the list, in two places.
--
-- The list is what both are for (author decision): a row per item with its icon, its name in
-- the colour of its quality, the item's tooltip under the pointer and its copies in the bags
-- lit meanwhile (CaerdonWardrobe:LightItem), what is to happen with it
-- (keep, sell or auction, mail to one of the realm's toons), how much stays at hand where it
-- stacks, and a button that takes it off. What a choice does is said where the pointer rests
-- on it, not in text above the list: it is read once, and the list is used every time.
--
-- The settings page has the list with a box for an item's ID or a link. It is a page of its
-- own and not a part of an icon's block: a rule keeps an item from three icons or gives it
-- one of them, and the list grows as the game is played.
--
-- The window has such a list beside the bags, of the items dropped on it since it was opened
-- and of no other (author decision): what was not brought there cannot be changed there by a
-- click that went wrong. It is there because
-- the game shuts its bags while the settings are open and refuses to open them (the settings
-- are a panel of the "center" area, and ContainerFrame_AllowedToOpenBags asks CanOpenPanels):
-- that rule is the panel manager's own state, which an addon does not change. So the page's
-- button closes the settings, opens the bags and shows a window that is no panel. Everything
-- the page does with an item the window does too (author decision): nobody goes back to the
-- settings to say what a dropped item is for.
--
-- A row's button takes its item off at once and asks nothing; the line that says so has a
-- button that puts it back as it was (author decision: no question at every removal).

local MESSAGE_PREFIX = "|cffffd100Caerdon Wardrobe:|r "
local KEEP_ALL = "all"
local KEEP_STACKS = 5
-- A rule as a dropdown's value: "keep", "sell", "mail" and the toon after this mark, or the
-- last for a mail this realm's toons cannot be chosen for (another realm's, a toon unknown).
local MAIL_VALUE = "mail\n"
local MAIL_AS_IT_IS = "as it is"

local ROW_HEIGHT = 28
local ICON_SIZE = 22
local RULE_WIDTH, AMOUNT_WIDTH = 150, 140
-- The room the game's scroll bar takes beside a scroll frame.
local SCROLL_BAR_ROOM = 22
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local PAGE_LIST_WIDTH, PAGE_LIST_HEIGHT = 588, 320
local WINDOW_WIDTH, WINDOW_HEIGHT = 600, 440

function CaerdonWardrobeConfigItems:GetTitle()
    return "Items"
end

-- A title and a line or two under the pointer, for a control that has no text of its own to
-- say what it does.
local function ShowHover(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip, title)
    if text then
        GameTooltip_AddNormalLine(GameTooltip, text, true)
    end
    GameTooltip:Show()
end

local function HideHover()
    GameTooltip:Hide()
end

local function SetHover(frame, title, text)
    frame:SetScript("OnEnter", function(owner)
        ShowHover(owner, title, text)
    end)
    frame:SetScript("OnLeave", HideHover)
end

-------------------------------------------------------------------------------------------------
-- What a row's two dropdowns offer
-------------------------------------------------------------------------------------------------

-- An entry's rule as its dropdown shows it, and as the dropdown's value.
local function RuleTitle(entry)
    if entry.standing == "elsewhere" then
        return entry.ruleText .. " (another realm)"
    elseif entry.standing == "noToon" then
        return entry.ruleText .. " (not a toon here)"
    end
    return entry.ruleText
end

local function RuleValue(entry)
    if entry.rule == "sell" then
        return "sell"
    elseif entry.rule == "mail" then
        return (entry.standing == "elsewhere" or entry.standing == "noToon") and MAIL_AS_IT_IS or (MAIL_VALUE .. entry.toon)
    end
    return "keep"
end

-- A dropdown's value as a rule and, for a mail, its toon.
local function SplitRule(value)
    if type(value) == "string" and value:sub(1, #MAIL_VALUE) == MAIL_VALUE then
        return "mail", value:sub(#MAIL_VALUE + 1)
    end
    return value
end

-- The rules to choose from: { { title, value, tooltip } ... }. entry: the item's, for a mail
-- of its own that is none of the realm's toons; nil where a rule is chosen for items to come.
local function RuleChoices(entry)
    local choices = {
        { title = CaerdonItemRules:GetRuleText("keep"), value = "keep",
            tooltip = "Never marked to sell, to auction or to mail, on any toon." },
        { title = CaerdonItemRules:GetRuleText("sell"), value = "sell",
            tooltip = "Always marked to sell, or to auction where that pays enough more, on every toon and whatever else the item would show. A copy that no vendor buys and no auction pays for is left as it is." },
    }
    -- An item this toon can mail no copy of has its mails grayed, with why.
    local bar = entry and CaerdonItemRules:GetMailBar(entry.itemID) or nil
    for _, toon in ipairs(CaerdonItemRules:GetMailToons()) do
        choices[#choices + 1] = {
            title = CaerdonItemRules:GetRuleText("mail", toon.name) .. (toon.isPlayer and " (this toon)" or ""),
            value = MAIL_VALUE .. toon.name,
            disabled = bar ~= nil,
            tooltip = bar == "pickup" and "Binds when picked up: it can't be mailed." or
                bar == "bound" and "Your copies are soulbound: they can't be mailed." or
                (toon.name .. " keeps it. Your other toons on this realm get the mail icon on it, whatever else it would show. A bound copy is left as it is."),
        }
    end
    if entry and RuleValue(entry) == MAIL_AS_IT_IS then
        choices[#choices + 1] = { title = RuleTitle(entry), value = MAIL_AS_IT_IS,
            tooltip = entry.standing == "elsewhere" and
                "A rule made on another realm. It does nothing on this one." or
                "The addon has no record of this toon here, so the item is kept. Choose a toon, or take the item off the list." }
    end
    return choices
end

local function ChooseRule(entry, value)
    if value == MAIL_AS_IT_IS then
        return
    end
    local rule, toon = SplitRule(value)
    -- The icons follow at once: the module asks for the refresh itself.
    CaerdonItemRules:SetRule(entry.itemID, rule, toon)
end

-- How much of an item stays at hand: all of it, one to five stacks, and an amount that is
-- none of those as it is (kept before the item stacked as it does now).
local function AmountChoices(entry)
    local keeps = entry.rule == "keep"
    local choices = { { title = CaerdonItemRules:GetAmountText(nil), value = KEEP_ALL,
        tooltip = keeps and "Every one of it is kept, wherever it lies." or "Every one of it goes. None is kept back." } }
    local listed = entry.amount == nil
    if entry.stackSize and entry.stackSize > 1 then
        for stacks = 1, KEEP_STACKS do
            local amount = stacks * entry.stackSize
            listed = listed or amount == entry.amount
            choices[#choices + 1] = {
                title = CaerdonItemRules:GetAmountText(amount, entry.stackSize, entry.rule), value = amount,
                tooltip = "The largest piles in your bags that hold " .. amount .. " stay with you. " ..
                    (keeps and "Any other pile is judged as though the item had no rule." or "Every other pile goes.") ..
                    " Each toon counts its own bags, not the bank.",
            }
        end
    end
    if not listed then
        choices[#choices + 1] = { title = entry.text, value = entry.amount }
    end
    return choices
end

local function ChooseAmount(entry, value)
    CaerdonItemRules:Set(entry.itemID, value ~= KEEP_ALL and value or nil)
end

-- A menu's choices, one to be marked: a radio each, grayed where the choice is not to be had,
-- with what it does as its hover text. root: a menu of the game's, or a part of one.
local function AddChoices(root, choices, current, choose)
    for _, choice in ipairs(choices or {}) do
        local radio = root:CreateRadio(choice.title, function(value)
            return value == current
        end, function(value)
            choose(value)
        end, choice.value)
        if choice.disabled and radio and radio.SetEnabled then
            radio:SetEnabled(false)
        end
        if choice.tooltip and radio and radio.SetTooltip then
            radio:SetTooltip(function(tooltip)
                GameTooltip_SetTitle(tooltip, choice.title)
                GameTooltip_AddNormalLine(tooltip, choice.tooltip, true)
            end)
        end
    end
end

-- A dropdown of the game's own kind. Its menu is made each time it opens (choicesOf, with
-- valueOf's answer marked), and its text is the owner's to set (OverrideText): a row is
-- given another item as the list changes.
local function CreateDropdown(parent, width, choicesOf, valueOf, choose)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(width)
    dropdown:SetupMenu(function(_, root)
        AddChoices(root, choicesOf(), valueOf(), choose)
    end)
    return dropdown
end

-------------------------------------------------------------------------------------------------
-- The key's menu
-------------------------------------------------------------------------------------------------
-- What a row of the list offers, at the pointer, for the item the key binding was pressed on
-- (CaerdonItemRules:ChooseHovered; author decision: the key chooses a rule). The game's own
-- context menu: the item's name, the rules with the one it has marked (none for an item that
-- has no rule), and for an item on the list the amounts where it has any to choose, in a menu
-- of their own, and the way back to no rule ("Set it back to the default": at a bag item
-- nobody thinks of a list). A click on a choice closes the menu, which is the
-- game's answer to a choice that says nothing else. Each choice is made as the row's is, so
-- the icons follow at once, and is said by the module (SayChosen).
local ItemMenu = {}
NS.ItemRuleMenu = ItemMenu

-- Returns the menu, nil where the game has none to give.
function ItemMenu.Open(itemID)
    if type(itemID) ~= "number" or not (MenuUtil and MenuUtil.CreateContextMenu) then
        return nil
    end
    return MenuUtil.CreateContextMenu(UIParent, function(_, root)
        local entry = CaerdonItemRules:GetListRow(itemID)
        local function Chosen()
            CaerdonItemRules:SayChosen(itemID)
        end
        root:CreateTitle(CaerdonItemRules:GetItemName(itemID))
        AddChoices(root, RuleChoices(entry or { itemID = itemID }), entry and RuleValue(entry) or nil, function(value)
            ChooseRule({ itemID = itemID }, value)
            Chosen()
        end)
        if not entry then
            return
        end
        local amounts = AmountChoices(entry)
        if #amounts > 1 then
            local amount = root:CreateButton(string.format(L["Amount: %s"], entry.text))
            AddChoices(amount, amounts, entry.amount or KEEP_ALL, function(value)
                ChooseAmount(entry, value)
                Chosen()
            end)
        end
        root:CreateDivider()
        root:CreateButton(L["Set it back to the default"], function()
            CaerdonItemRules:Remove(itemID)
            Chosen()
        end)
    end)
end

-------------------------------------------------------------------------------------------------
-- The list
-------------------------------------------------------------------------------------------------
local ItemList = {}
NS.ItemRuleList = ItemList

-- Every list there is, to be shown anew when the rules change or an item's data comes.
local lists = {}

-- A scrolling list of items that have a rule. options:
--   onDrop     called when an item is dropped on the list or on a row (nil: nothing is)
--   onRemove   called with the item's ID and the entry it had when a row's button took it off
--   itemsOf    returns the IDs of the items to list, in their order (nil: every item, by name)
--   emptyText  what the list says while it has no row
-- The frame has Refresh() and ShowItem(itemID), which marks an item's row and scrolls to it.
function ItemList.Create(parent, name, width, height, options)
    local onDrop, onRemove, itemsOf = options.onDrop, options.onRemove, options.itemsOf
    local list = CreateFrame("Frame", name, parent)
    list:SetSize(width, height)
    local shade = list:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(list)
    shade:SetColorTexture(0, 0, 0, 0.3)

    local scroll = CreateFrame("ScrollFrame", name .. "Scroll", list, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 2, -3)
    scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -SCROLL_BAR_ROOM, 3)
    local contentWidth = width - SCROLL_BAR_ROOM - 2
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(contentWidth, 1)
    scroll:SetScrollChild(content)

    local empty = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER", list, "CENTER", 0, 0)
    empty:SetWidth(width - 80)
    empty:SetText(options.emptyText or "No items yet.")

    list.scroll, list.content, list.empty, list.rows = scroll, content, empty, {}

    local function Drop()
        if onDrop and GetCursorInfo() == "item" then
            onDrop()
        end
    end
    list:EnableMouse(true)
    list:SetScript("OnReceiveDrag", Drop)
    list:SetScript("OnMouseUp", Drop)

    local function Row(index)
        local row = list.rows[index]
        if row then
            return row
        end
        row = CreateFrame("Frame", nil, content)
        row:SetSize(contentWidth, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
        -- Every other row a shade lighter, and the row of the item added last in gold.
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints(row)
        stripe:SetColorTexture(1, 1, 1, 0.04)
        stripe:SetShown(index % 2 == 0)
        row.added = row:CreateTexture(nil, "BORDER")
        row.added:SetAllPoints(row)
        row.added:SetColorTexture(1, 0.82, 0, 0.14)
        row.added:Hide()

        local remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
        remove:SetSize(22, 22)
        remove:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        remove:SetScript("OnClick", function()
            if row.entry then
                local itemID = row.entry.itemID
                local removed, entry = CaerdonItemRules:Remove(itemID)
                if removed and onRemove then
                    onRemove(itemID, entry)
                end
            end
        end)
        SetHover(remove, "Remove", "Takes the item off your list: it is judged like any other item again.")
        row.remove = remove

        row.amount = CreateDropdown(row, AMOUNT_WIDTH, function()
            return row.entry and AmountChoices(row.entry)
        end, function()
            return row.entry and (row.entry.amount or KEEP_ALL)
        end, function(value)
            if row.entry then
                ChooseAmount(row.entry, value)
            end
        end)
        row.amount:SetPoint("RIGHT", remove, "LEFT", -8, 0)
        -- In one column on every row: a row with no amount hides that dropdown, which keeps
        -- its place.
        row.rule = CreateDropdown(row, RULE_WIDTH, function()
            return row.entry and RuleChoices(row.entry)
        end, function()
            return row.entry and RuleValue(row.entry)
        end, function(value)
            if row.entry then
                ChooseRule(row.entry, value)
            end
        end)
        row.rule:SetPoint("RIGHT", row.amount, "LEFT", -8, 0)

        -- The item: its icon and name, with its tooltip under the pointer.
        local item = CreateFrame("Button", nil, row)
        item:SetPoint("LEFT", row, "LEFT", 4, 0)
        item:SetPoint("RIGHT", row.rule, "LEFT", -8, 0)
        item:SetHeight(ROW_HEIGHT - 2)
        row.icon = item:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ICON_SIZE, ICON_SIZE)
        row.icon:SetPoint("LEFT", item, "LEFT", 0, 0)
        row.name = item:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetPoint("RIGHT", item, "RIGHT", 0, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        -- And its copies lit wherever the addon draws on them: the bags beside the window.
        item:SetScript("OnEnter", function(owner)
            if row.entry then
                GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(row.entry.itemID)
                GameTooltip:Show()
                CaerdonWardrobe:LightItem(row.entry.itemID)
            end
        end)
        item:SetScript("OnLeave", function()
            HideHover()
            CaerdonWardrobe:LightItem(nil)
        end)
        -- A row that goes while the pointer is on it gets no OnLeave.
        item:SetScript("OnHide", function()
            CaerdonWardrobe:LightItem(nil)
        end)
        item:SetScript("OnReceiveDrag", Drop)
        item:SetScript("OnClick", Drop)
        row.item = item

        list.rows[index] = row
        -- A list in a window of the addon's own: its rows are dressed as the window is.
        if options.window then
            NS.Windows:AddPart(row, options.window)
        end
        return row
    end

    function list:Refresh()
        local entries = CaerdonItemRules:GetList()
        if itemsOf then
            local listed, chosen = {}, {}
            for _, entry in ipairs(entries) do
                listed[entry.itemID] = entry
            end
            for _, itemID in ipairs(itemsOf()) do
                chosen[#chosen + 1] = listed[itemID]
            end
            entries = chosen
        end
        for index, entry in ipairs(entries) do
            local row = Row(index)
            row.entry = entry
            row.icon:SetTexture(entry.icon or UNKNOWN_ICON)
            row.name:SetText(entry.name)
            local color = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality] or nil
            if color then
                row.name:SetTextColor(color.r, color.g, color.b)
            else
                row.name:SetTextColor(1, 1, 1)
            end
            row.rule:OverrideText(RuleTitle(entry))
            -- No amount to choose for an item that does not stack, or whose data the client
            -- has not yet.
            local hasAmount = entry.amount ~= nil or (entry.stackSize ~= nil and entry.stackSize > 1)
            row.amount:SetShown(hasAmount)
            if hasAmount then
                row.amount:OverrideText(entry.text)
            end
            row.added:SetShown(entry.itemID == self.lastAdded)
            row:Show()
        end
        for index = #entries + 1, #self.rows do
            self.rows[index].entry = nil
            self.rows[index]:Hide()
        end
        content:SetHeight(math.max(1, #entries * ROW_HEIGHT))
        empty:SetShown(#entries == 0)
    end

    -- Marks an item's row as the one added last and brings it into view.
    function list:ShowItem(itemID)
        self.lastAdded = itemID
        self:Refresh()
        for index, row in ipairs(self.rows) do
            if row.entry and row.entry.itemID == itemID then
                local top = (index - 1) * ROW_HEIGHT
                -- On the next frame: the scroll frame knows its new range by then.
                C_Timer.After(0, function()
                    local view = scroll:GetHeight() or 0
                    local at = scroll:GetVerticalScroll() or 0
                    if top < at or top + ROW_HEIGHT > at + view then
                        local range = scroll:GetVerticalScrollRange() or 0
                        scroll:SetVerticalScroll(math.max(0, math.min(range, top - (view - ROW_HEIGHT) / 2)))
                    end
                end)
                return
            end
        end
    end

    list:SetScript("OnShow", function(shown)
        shown:Refresh()
    end)
    lists[#lists + 1] = list
    return list
end

-- The lists on screen as they are now, whoever changed a rule (a row, the key, a drop), and
-- with the name of an item whose data came.
local function RefreshLists()
    for _, list in ipairs(lists) do
        if list:IsVisible() then
            list:Refresh()
        end
    end
end
CaerdonItemRules:OnListChanged(RefreshLists)
local watcher = CreateFrame("Frame")
watcher:SetScript("OnEvent", function(_, _, itemID)
    if CaerdonItemRules:IsListed(itemID) then
        RefreshLists()
    end
end)
watcher:RegisterEvent("GET_ITEM_INFO_RECEIVED")

-- The line that says what came of the last thing done to a list, and beside it, after a
-- removal, the button that takes the removal back. One removal: whatever is said next is of
-- something else, and the button goes with the line it belonged to. It says nothing of what
-- the list shows by itself (an item added).
--   status.list: the list whose rows it speaks of, set by its owner.
local function CreateStatus(parent)
    local status = {}
    status.text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status.text:SetJustifyH("LEFT")
    status.undo = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    status.undo:SetSize(60, 20)
    status.undo:SetPoint("LEFT", status.text, "RIGHT", 8, 0)
    status.undo:SetText("Undo")
    status.undo:Hide()

    function status:Say(text, warning)
        self.removed = nil
        self.undo:Hide()
        self.text:SetText(text or "")
        if warning then
            self.text:SetTextColor(1, 0.5, 0.1)
        else
            self.text:SetTextColor(1, 1, 1)
        end
    end

    -- A row's button took an item off: said, with the way back.
    function status:Removed(itemID, entry)
        self:Say(string.format(L["%s is off your list"], (entry and entry.name) or CaerdonItemRules:GetItemName(itemID)))
        if entry then
            self.removed = { itemID = itemID, entry = entry }
            self.undo:Show()
        end
    end

    status.undo:SetScript("OnClick", function()
        local removed = status.removed
        if not removed then
            return
        end
        if CaerdonItemRules:Restore(removed.itemID, removed.entry) then
            status:Say(string.format("%s is back on your list", CaerdonItemRules:GetItemName(removed.itemID)))
            status.list:ShowItem(removed.itemID)
        else
            -- It has a rule again by now (the key, the other list): that one stays.
            status:Say("")
        end
    end)
    SetHover(status.undo, "Undo", "Puts the item back on your list as it was.")
    return status
end

-- What came of adding an item: its row in view and marked, for one that was added and for
-- one that was on the list already. The line says only what the row does not (author
-- decision): nothing of an item that was added, which leaves a removal's way back where it
-- is; that an item was on the list already, and so is as it was; that there is no such item.
local function ShowAdded(list, status, result, itemID)
    if result ~= "added" then
        status:Say(CaerdonItemRules:GetAddText(result, itemID))
    elseif not status.removed then
        status:Say("")
    end
    if result == "added" or result == "listed" then
        list:ShowItem(itemID)
    end
    return result == "added"
end

-------------------------------------------------------------------------------------------------
-- The settings page
-------------------------------------------------------------------------------------------------

-- Says what came of adding an item, under the box, and shows its row.
function CaerdonWardrobeConfigItems:Report(result, itemID)
    return ShowAdded(self.list, self.status, result, itemID)
end

-- One row: "Item ID or link:" with a box and its button, and at the right end the button
-- that opens the list beside the bags. A link the player shift-clicks while the box has the
-- keyboard is added at once.
function CaerdonWardrobeConfigItems:AddItemRow()
    local parent = self.flow
    local x = self.bodyX
    local y = self.nextPoint - 4

    self:CreateText("GameFontHighlightSmall", "Item ID or link:", x, y - 6)
    local box = CreateFrame("EditBox", "CaerdonWardrobeItemRuleBox", parent, "InputBoxTemplate")
    box:SetAutoFocus(false)
    box:SetSize(200, 22)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 104, y)
    local add = CreateFrame("Button", "CaerdonWardrobeItemRuleAdd", parent, "UIPanelButtonTemplate")
    add:SetSize(60, 22)
    add:SetPoint("LEFT", box, "RIGHT", 8, 0)
    add:SetText("Add")
    local pick = CreateFrame("Button", "CaerdonWardrobeItemRulePick", parent, "UIPanelButtonTemplate")
    pick:SetSize(150, 22)
    pick:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + PAGE_LIST_WIDTH, y)
    pick:SetText("Pick from my bags")

    local function Add()
        if self:Report(CaerdonItemRules:AddFromText(box:GetText())) then
            box:SetText("")
        end
    end
    box:SetScript("OnEnterPressed", Add)
    box:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)
    box:SetScript("OnHide", function(edit) edit:ClearFocus() end)
    SetHover(box, "Item ID or link",
        "Type an item's ID and press Enter, or click here and Shift-click a link of the item in chat.")
    add:SetScript("OnClick", Add)
    pick:SetScript("OnClick", function()
        NS.ItemPicker:Open()
    end)
    SetHover(pick, "Pick from my bags",
        "The game shuts its bags while the settings are open. This closes the settings and opens this list in a window beside your bags, to drop items on. /caerdon items opens it too.")
    -- The client hands a shift-clicked link to this function, which puts it into the chat
    -- line or one of its own boxes; with this box holding the keyboard none of those does.
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
            if type(link) == "string" and box:IsVisible() and box:HasFocus() then
                self:Report(CaerdonItemRules:AddFromText(link))
            end
        end)
    end

    self.itemBox, self.itemAdd, self.pick = box, add, pick
    self.nextPoint = y - 26
end

function CaerdonWardrobeConfigItems:Register()
    self:Init()

    self:AddTitle("Items",
        "Your own rule for an item, on every toon: keep it, sell it, or mail it to one of your toons. Point at a choice to see what it does.")

    self:AddItemRow()
    -- What came of the last item added or taken off, with the way back for one taken off.
    local status = CreateStatus(self.flow)
    status.text:SetPoint("TOPLEFT", self.flow, "TOPLEFT", self.bodyX, self.nextPoint - 6)
    self.nextPoint = self.nextPoint - 22
    self.status = status

    -- An item dropped on the list is added, where a bag window stays open beside the settings.
    local list = ItemList.Create(self.flow, "CaerdonWardrobeItemRuleList", PAGE_LIST_WIDTH, PAGE_LIST_HEIGHT, {
        emptyText = "No items yet.",
        onDrop = function()
            self:Report(CaerdonItemRules:AddFromCursor())
        end,
        onRemove = function(itemID, entry)
            status:Removed(itemID, entry)
        end,
    })
    self:AddFrame(list, PAGE_LIST_HEIGHT)
    self.list, status.list = list, list
    -- Filled each time the settings display the page (RefreshControls), not by the list's
    -- OnShow alone: the page's frame starts out shown, so the first time it comes on screen
    -- is no "show" for what is on it (Init in ConfigPanel.lua). Not before the settings have
    -- taken the page in, though: at login nobody sees the rows, and they are not made.
    list.caerdonRefresh = function()
        if self.frame:GetParent() and self.frame:IsShown() then
            list:Refresh()
        end
    end
    self:RegisterControl(list)

    self:AddCheckbox({ key = "showItemRule", text = "|A:Waypoint-MapPin-ChatIcon:13:13|a Show my rule in an item's tooltip", tooltip = "A row with this pin: what your rule does with the copy you point at.", configSection = "Tooltip", configValue = "ShowItemRule" })
    self:AddLabel("|cff999999Key: \"Choose Item Rule\" in the game's key bindings opens these choices for the item under the pointer.|r")

    -- What was said last is not said again the next time the page opens (a removal is not
    -- taken back then either), and no row is marked as the one added last.
    self.frame:HookScript("OnHide", function()
        status:Say("")
        list.lastAdded = nil
    end)

    self:FinishLayout()
    NS.ItemsPage = self
end

-------------------------------------------------------------------------------------------------
-- The window with the list, beside the bags: no panel of the game's, so the bags stay.
-------------------------------------------------------------------------------------------------
-- sitting: the items dropped on it since it was opened, the last first.
local Picker = { newRule = "keep", sitting = {} }
NS.ItemPicker = Picker

-- A rule's value in words, for the dropdown of what items to come are given.
local function NewRuleTitle(value)
    for _, choice in ipairs(RuleChoices(nil)) do
        if choice.value == value then
            return choice.title
        end
    end
    return CaerdonItemRules:GetRuleText("keep")
end

function Picker:Build()
    local frame = CreateFrame("Frame", "CaerdonWardrobeItemPicker", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    -- Left of center, so bags on the right of the screen stay in view.
    frame:SetPoint("CENTER", UIParent, "CENTER", -220, 40)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(dragged) dragged:StartMoving() end)
    frame:SetScript("OnDragStop", function(dragged) dragged:StopMovingOrSizing() end)
    frame:Hide()
    -- Escape closes it, as it does the game's own windows.
    if UISpecialFrames then
        table.insert(UISpecialFrames, frame:GetName())
    end
    if frame.TitleText then
        frame.TitleText:SetText("Caerdon Wardrobe: Items")
    end

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -36)
    hint:SetJustifyH("LEFT")
    hint:SetText("Drop items from your bags anywhere on this window.")

    -- What an item dropped here is given: chosen once for a run of items, and changed on
    -- its row like any other.
    local newRule = CreateDropdown(frame, RULE_WIDTH, function()
        return RuleChoices(nil)
    end, function()
        return self.newRule
    end, function(value)
        self.newRule = value
        self.newRuleDropdown:OverrideText(NewRuleTitle(value))
    end)
    newRule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -30)
    local newLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    newLabel:SetPoint("RIGHT", newRule, "LEFT", -8, 0)
    newLabel:SetText("New items:")
    self.newRuleDropdown = newRule

    local function Drop()
        self:Drop()
    end
    local status = CreateStatus(frame)
    status.text:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 14)

    local list = ItemList.Create(frame, "CaerdonWardrobeItemPickerList", WINDOW_WIDTH - 20, WINDOW_HEIGHT - 62 - 38, {
        emptyText = "Items you drop here are listed here, to say what happens with each.\nYour whole list is in the settings.",
        onDrop = Drop,
        onRemove = function(itemID, entry)
            status:Removed(itemID, entry)
        end,
        itemsOf = function()
            return self.sitting
        end,
        window = frame,
    })
    list:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -62)
    status.list = list

    local back = CreateFrame("Button", "CaerdonWardrobeItemPickerBack", frame, "UIPanelButtonTemplate")
    back:SetSize(100, 22)
    back:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 8)
    back:SetText("Settings")
    back:SetScript("OnClick", function()
        self:Back()
    end)
    SetHover(back, "Settings", "Closes this window and opens your whole list in the settings.")

    frame:SetScript("OnReceiveDrag", Drop)
    frame:SetScript("OnMouseUp", Drop)

    self.frame, self.list, self.status, self.back = frame, list, status, back
    -- Dressed as the windows of an interface addon are, where one says how (NS.Windows).
    NS.Windows:Add(frame, "items")
end

-- The item on the pointer goes on the list by the rule chosen for new items, and is the
-- window's first row. So is one that was on the list already, as it is: dropping it is how
-- it is brought here to be changed.
function Picker:Drop()
    if GetCursorInfo() ~= "item" then
        return
    end
    local rule, toon = SplitRule(self.newRule)
    local result, itemID = CaerdonItemRules:AddFromCursor(rule, toon)
    if result == "added" or result == "listed" then
        for index = #self.sitting, 1, -1 do
            if self.sitting[index] == itemID then
                table.remove(self.sitting, index)
            end
        end
        table.insert(self.sitting, 1, itemID)
    end
    ShowAdded(self.list, self.status, result, itemID)
end

-- Closes the settings, where they are open, and shows the window with the bags. Not in
-- combat: closing the settings saves what was changed in them, which the game refuses then.
function Picker:Open()
    if InCombatLockdown and InCombatLockdown() then
        print(MESSAGE_PREFIX .. L["The settings can't be opened in combat."])
        return false
    end
    if SettingsPanel and SettingsPanel:IsShown() then
        -- As the window's own Close button does it. Where the game has a question about
        -- settings that were not applied it asks it and stays open: the player answers first.
        SettingsPanel:Close(true)
        if SettingsPanel:IsShown() then
            return false
        end
    end
    if not self.frame then
        self:Build()
    end
    -- Opened anew it starts empty; asked for while it is on screen it stays as it is.
    if not self.frame:IsShown() then
        wipe(self.sitting)
        self.status:Say("")
        self.list.lastAdded = nil
    end
    self.newRuleDropdown:OverrideText(NewRuleTitle(self.newRule))
    self.frame:Show()
    self.list:Refresh()
    -- On the next frame: the settings are gone by then, and with them what kept the bags shut.
    C_Timer.After(0, function()
        if OpenAllBags then
            OpenAllBags()
        end
    end)
    return true
end

-- To the page with the list.
function Picker:Back()
    if InCombatLockdown and InCombatLockdown() then
        print(MESSAGE_PREFIX .. L["The settings can't be opened in combat."])
        return
    end
    self.frame:Hide()
    local category = NS.ItemsPage and NS.ItemsPage.category
    local id = category and ((category.GetID and category:GetID()) or category.ID)
    if type(id) == "number" then
        Settings.OpenToCategory(id)
    else
        NS:OpenSettings()
    end
end

SettingsRegistrar:AddRegistrant(function() CaerdonWardrobeConfigItems:Register() end)
