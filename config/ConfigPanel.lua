CaerdonWardrobeConfigPanelMixin = {}

local ADDON_NAME, NS = ...
local L = NS.L

-- Layout, in pixels. The settings canvas is about 640 wide at the default panel size and the
-- pages are built before it has a size, so the widths are fixed.
local LEFT_MARGIN = 16
local ICON_SIZE = 24
local ICON_BODY_X = LEFT_MARGIN + ICON_SIZE + 10 -- where an icon block's text and options start
local SECTION_BODY_X = LEFT_MARGIN + 4
local CONTENT_RIGHT = 610
local INDENT_STEP = 20
local ROW_HEIGHT = 26
local DROPDOWN_ROW_HEIGHT = 34
local BLOCK_GAP = 16
local GRID_COLUMN_WIDTH = 185
local LIST_ICON_SIZE = 18
local LIST_NAME_WIDTH = 150
local CHECKBOX_INSET = 4 -- the template's box art starts a few pixels inside its frame

local defaultConfig

-- The saved table can be replaced wholesale (old settings version) and can lack newer sections,
-- so every read and write resolves it again instead of holding on to a sub-table.
-- Saved data that is not a table where one belongs reads as nothing and is replaced on a write.
local function GetSection(root, info, create)
    if type(root) ~= "table" or not info.configSection then
        return nil
    end
    local section = root[info.configSection]
    if type(section) ~= "table" then
        section = nil
    end
    if section == nil and create then
        section = {}
        root[info.configSection] = section
    end
    if section and info.configSubsection then
        local subsection = section[info.configSubsection]
        if type(subsection) ~= "table" then
            subsection = nil
        end
        if subsection == nil and create then
            subsection = {}
            section[info.configSubsection] = subsection
        end
        section = subsection
    end
    return section
end

-- Where an option's value is kept. The player's settings are one table for every toon
-- (CaerdonWardrobeConfig). An option that describes the toon and not the player's taste
-- (info.perCharacter: which of its specs it plays) is kept with the toon
-- (CaerdonWardrobeCharacterConfig, saved per character). That table has no defaults and is
-- not there until the toon's first choice: a value it does not hold reads as info.default.
-- A click writes what the control then shows, so a default that was only shown becomes a choice
-- with the first click on that control and on no other.
local function GetValue(info)
    local value
    if info.perCharacter then
        local section = GetSection(CaerdonWardrobeCharacterConfig, info)
        value = section and section[info.configValue]
    else
        local section = GetSection(CaerdonWardrobeConfig, info)
        value = section and section[info.configValue]
        if value == nil then
            defaultConfig = defaultConfig or NS:GetDefaultConfig()
            local defaults = GetSection(defaultConfig, info)
            value = defaults and defaults[info.configValue]
        end
    end
    -- info.default: for a key made at run time (one per spec of the toon's class), which the
    -- defaults cannot list. A function where the default follows the game: it is asked each
    -- time the page shows, and the control shows what is in effect until the player clicks.
    if value == nil then
        value = info.default
        if type(value) == "function" then
            value = value()
        end
    end
    return value
end

local written = { count = 0, last = nil }

local function SetValue(info, value)
    local root
    if info.perCharacter then
        if type(CaerdonWardrobeCharacterConfig) ~= "table" then
            CaerdonWardrobeCharacterConfig = {}
        end
        root = CaerdonWardrobeCharacterConfig
    else
        CaerdonWardrobeConfig = CaerdonWardrobeConfig or {}
        root = CaerdonWardrobeConfig
    end
    GetSection(root, info, true)[info.configValue] = value
    -- For the refresh's reason: which value the click wrote, and how many more with it.
    local name = tostring(info.configSection)
    if info.configSubsection ~= nil then
        name = name .. "." .. tostring(info.configSubsection)
    end
    written.count = written.count + 1
    written.last = string.format("%s.%s = %s%s", name, tostring(info.configValue), tostring(value),
        info.perCharacter and ", this toon's" or "")
end

-- The player changed something on a page: the icons follow at once, with the windows that are
-- open behind the settings. Once per click, whatever number of values the click wrote. (The
-- settings window's own "commit" comes only as it closes.) The refresh names the value
-- written, so that a session's record says which option was clicked and when.
local function Changed()
    local detail = written.last
    if detail and written.count > 1 then
        detail = string.format("%s, and %d more", detail, written.count - 1)
    end
    written.count, written.last = 0, nil
    if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
        CaerdonWardrobe:RefreshItems("settings", detail)
    end
end

-- The store's gold ring a mark with no ring of its own stands in, as the addon draws it on a
-- button (the numbers are CaerdonWardrobe.lua's: GOLD_RING_SHARE, GOLD_RING_ART, RING_CUT,
-- RING_DISC with its share and shift, and the ring's cut of its file for a client without
-- the atlas).
local GOLD_RING = {
    atlas = "category-icon-ring",
    texture = "Interface\\Store\\Shop",
    coords = { 0.291015625, 0.435546875, 0.48046875, 0.76953125 },
    share = 0.9, art = 0.76, cut = 0.88,
    disc = {
        texture = "Interface\\HUD\\UIUnitFrameBoss2x",
        coords = { (512 - 46 - 31) / 512, (512 - 31) / 512, 5 / 512, (5 + 46) / 512 },
    },
    discShare = 0.95, discShift = { -0.015, -0.015 },
}

local function ApplyTexture(texture, spec)
    if spec.atlas and texture.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(spec.atlas) then
        texture:SetAtlas(spec.atlas, false)
    else
        texture:SetTexture(spec.texture)
        if spec.coords then
            texture:SetTexCoord(unpack(spec.coords))
        end
    end
    if spec.color then
        texture:SetVertexColor(unpack(spec.color))
    end
end

local function ShowOptionTooltip(owner, title, text)
    -- A text that depends on what the page shows now is a function.
    if type(text) == "function" then
        text = text()
    end
    if not text then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    GameTooltip:AddLine(text, nil, nil, nil, true)
    GameTooltip:Show()
end

local function HideOptionTooltip(owner)
    if GameTooltip:GetOwner() == owner then
        GameTooltip:Hide()
    end
end

-- The game's tooltip for a link in a line of text, beside the pointer: the frame that owns
-- the line is as wide as the page.
local function ShowLinkTooltip(owner, link)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT")
    GameTooltip:SetHyperlink(link)
    GameTooltip:Show()
end

function CaerdonWardrobeConfigPanelMixin:GetTitle()
    error("GetTitle not implemented")
end

function CaerdonWardrobeConfigPanelMixin:Init()
    self.nextPoint = -16
    self.controls = {}
    self.hasBlock = false
    self.bodyX = SECTION_BODY_X
    -- A page is laid out once, from the top down, at fixed places. Where a part of it changes
    -- its height while the game runs (AddDropdownList), what comes after is laid out on a
    -- frame that hangs below that part (self.flow) and moves with it: nextPoint counts from
    -- that frame's top, heightAbove is what was laid out before it.
    self.heightAbove = 0
    self.flexible = {}

    local frame = CreateFrame("Frame")
    local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT")
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 0)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetPoint("TOPLEFT")
    scrollChild:SetWidth(1)
    scrollChild:SetHeight(1)
    scrollFrame:SetScrollChild(scrollChild)
    scrollFrame:HookScript("OnSizeChanged", function(_, width)
        scrollChild:SetWidth(width)
    end)
    scrollChild:SetWidth(scrollFrame:GetWidth())

    -- The controls are built once; what they show is read again every time the page opens.
    -- OnRefresh is what the settings window calls each time it displays a page. OnShow alone
    -- misses the first time: the frame starts out shown, so putting it on screen is not a "show".
    frame.OnRefresh = function()
        self:RefreshControls()
    end
    frame:SetScript("OnShow", function()
        self:RefreshControls()
    end)

    self.frame = frame
    self.scrollChild = scrollChild
    self.flow = scrollChild
    self.scrollFrame = scrollFrame

    -- The main page's category, registered by CaerdonWardrobeConfigMixin:OnLoad before any page.
    local category = NS.SettingsCategory
    local subcategory, layout = Settings.RegisterCanvasLayoutSubcategory(category, frame, self:GetTitle());
    -- Kept for a page that is opened from outside the settings (the Items page's window).
    self.category = subcategory
end

-- A place on the page that can be scrolled to from outside (ScrollTo): where the layout is
-- now. A marker and not a number: parts above it may change their height while the game runs.
function CaerdonWardrobeConfigPanelMixin:AddAnchor(name)
    local marker = self.flow:CreateTexture(nil, "BACKGROUND")
    marker:SetSize(1, 1)
    marker:SetPoint("TOPLEFT", self.flow, "TOPLEFT", 0, self.nextPoint)
    self.anchors = self.anchors or {}
    self.anchors[name] = marker
end

-- Scrolls the page so that the place is at its top, as far as the page scrolls. False while
-- the page has no place on screen yet.
function CaerdonWardrobeConfigPanelMixin:ScrollTo(name)
    local marker = self.anchors and self.anchors[name]
    local top, at = self.scrollChild:GetTop(), marker and marker:GetTop()
    if not (top and at) then
        return false
    end
    local range = self.scrollFrame:GetVerticalScrollRange() or 0
    self.scrollFrame:SetVerticalScroll(math.max(0, math.min(top - at, range)))
    return true
end

-- Call after the last control: loads the values and gives the scroll child its real height.
function CaerdonWardrobeConfigPanelMixin:FinishLayout()
    self:RefreshControls()
end

function CaerdonWardrobeConfigPanelMixin:RefreshControls()
    for _, control in ipairs(self.controls) do
        control.caerdonRefresh()
    end
    self:UpdateDependents()
    self:UpdateHeight()
end

-- The scroll child's height: what was laid out, and each part whose height changes as it is
-- now.
function CaerdonWardrobeConfigPanelMixin:UpdateHeight()
    local height = self.heightAbove - self.nextPoint + 24
    for _, part in ipairs(self.flexible) do
        height = height + part:GetHeight()
    end
    self.scrollChild:SetHeight(height)
end

-- A control with dependsOn is only usable while that checkbox is checked and usable itself.
-- Controls are kept in creation order, so a parent is always settled before its children.
-- One with usable (a function) is not while that says no: an option that does nothing right
-- now for a reason outside the page (another addon does the same), asked each time the page
-- opens.
function CaerdonWardrobeConfigPanelMixin:UpdateDependents()
    for _, control in ipairs(self.controls) do
        if control.caerdonDependsOn or control.caerdonUsable then
            local usable = not control.caerdonDependsOn or control.caerdonDependsOn.caerdonIsOn()
            if usable and control.caerdonUsable then
                usable = control.caerdonUsable() == true
            end
            control.caerdonSetEnabled(usable)
        end
    end
    self:UpdateIconStates()
end

function CaerdonWardrobeConfigPanelMixin:RegisterControl(control)
    table.insert(self.controls, control)
    if control.key then
        self.controlsByKey = self.controlsByKey or {}
        self.controlsByKey[control.key] = control
    end
    control.caerdonRefresh()
end

function CaerdonWardrobeConfigPanelMixin:CreateText(font, text, x, y, width)
    local parent = self.flow
    local fontString = parent:CreateFontString(nil, "OVERLAY", font)
    fontString:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fontString:SetJustifyH("LEFT")
    fontString:SetJustifyV("TOP")
    if width then
        fontString:SetWidth(width)
        fontString:SetWordWrap(true)
    end
    fontString:SetText(text)
    return fontString
end

local function TextHeight(fontString, minimum)
    local height = fontString:GetStringHeight()
    if not height or height < minimum then
        height = minimum
    end
    return height
end

-- Page title with a line of explanation under it.
function CaerdonWardrobeConfigPanelMixin:AddTitle(title, intro)
    self:CreateText("GameFontNormalLarge", title, LEFT_MARGIN, self.nextPoint)
    self.nextPoint = self.nextPoint - 22
    if intro then
        local introText = self:CreateText("GameFontHighlightSmall", intro, LEFT_MARGIN, self.nextPoint,
            CONTENT_RIGHT - LEFT_MARGIN)
        self.nextPoint = self.nextPoint - TextHeight(introText, 10) - 6
    end
end

function CaerdonWardrobeConfigPanelMixin:StartBlock()
    local parent = self.flow
    if self.hasBlock then
        self.nextPoint = self.nextPoint - BLOCK_GAP / 2
        local line = parent:CreateTexture(nil, "BACKGROUND")
        line:SetColorTexture(1, 1, 1, 0.12)
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", LEFT_MARGIN, self.nextPoint)
        line:SetSize(CONTENT_RIGHT - LEFT_MARGIN, 1)
        self.nextPoint = self.nextPoint - BLOCK_GAP / 2
    else
        self.nextPoint = self.nextPoint - 6
    end
    self.hasBlock = true
end

-- One of the addon's icons on a page, as it is drawn on a button, with its middle at a place:
-- the game's art in pieces, and with another icon theme chosen one picture of the theme's in
-- their place, which follows the player's choice of theme.
--   spec = { texture | atlas (texture is the fallback), coords, color,
--            inset (pixels of a 24 px icon that it is smaller than its background),
--            background = { same fields },
--            goldRing (the icon stands in the store's gold ring, as on a button, and is this
--            share of the ring: STATUS_ICONS' `ringed` in CaerdonWardrobe.lua),
--            art (the picture's name in CaerdonIconThemes.lua; without one the icon is the
--            game's in every theme),
--            mark = { the same fields } (a second icon, small, on this one's lower right
--            corner: an item that is two things at once) }
--   small  the theme's small picture, for an icon under about 20 px
--   above  drawn over an icon made without it (a mark on that icon's corner)
--   on     for such a mark: the name of the theme's picture of the icon it is on
-- Returns the icon's regions, to dim it by (DimIcon).
function CaerdonWardrobeConfigPanelMixin:CreateIcon(spec, centerX, centerY, size, small, above, on)
    local parent = self.flow
    local classic = {}
    local regions = {}
    -- Three levels of the layer an icon: what is under it, the icon, its ring. A mark's are
    -- the three above those, so that it lies on the icon whichever was made first.
    local level = above and 3 or 0
    if spec.background then
        local background = parent:CreateTexture(nil, "ARTWORK", nil, level + 1)
        background:SetSize(size, size)
        background:SetPoint("CENTER", parent, "TOPLEFT", centerX, centerY)
        ApplyTexture(background, spec.background)
        classic[#classic + 1] = background
    end
    local icon = parent:CreateTexture(nil, "ARTWORK", nil, level + 2)
    classic[#classic + 1] = icon
    local iconSize = size - (spec.inset or 0) * size / ICON_SIZE
    if spec.goldRing then
        -- As SetItemButtonStatus draws it: a dark disc (round itself, moved so that its
        -- circle is in the middle), the mark cut by the ring, and the ring over both.
        local ringSize = size * GOLD_RING.share
        iconSize = ringSize * spec.goldRing
        local discSize = ringSize * GOLD_RING.discShare
        local disc = parent:CreateTexture(nil, "ARTWORK", nil, level + 1)
        disc:SetSize(discSize, discSize)
        disc:SetPoint("CENTER", parent, "TOPLEFT", centerX + GOLD_RING.discShift[1] * discSize,
            centerY + GOLD_RING.discShift[2] * discSize)
        ApplyTexture(disc, GOLD_RING.disc)
        classic[#classic + 1] = disc
        local mask = parent:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE")
        mask:SetSize(ringSize * GOLD_RING.cut, ringSize * GOLD_RING.cut)
        mask:SetPoint("CENTER", parent, "TOPLEFT", centerX, centerY)
        icon:AddMaskTexture(mask)
        local ring = parent:CreateTexture(nil, "ARTWORK", nil, level + 3)
        ring:SetSize(ringSize / GOLD_RING.art, ringSize / GOLD_RING.art)
        ring:SetPoint("CENTER", parent, "TOPLEFT", centerX, centerY)
        ApplyTexture(ring, GOLD_RING)
        classic[#classic + 1] = ring
    end
    icon:SetSize(iconSize, iconSize)
    icon:SetPoint("CENTER", parent, "TOPLEFT", centerX, centerY)
    ApplyTexture(icon, spec)
    for _, region in ipairs(classic) do
        regions[#regions + 1] = region
    end
    if spec.art and NS.IconThemes then
        local themed = parent:CreateTexture(nil, "ARTWORK", nil, level + 2)
        regions[#regions + 1] = themed
        themed:SetSize(size, size)
        themed:SetPoint("CENTER", parent, "TOPLEFT", centerX, centerY)
        local function Follow()
            local theme = NS.IconThemes:GetActive()
            local file = theme and (small and theme.small[spec.art] or theme.big[spec.art])
            -- With its mark the icon is one picture where the theme has one for the two, as
            -- on a button, and the mark, which is in that picture, is not drawn.
            file = NS.IconThemes:GetPair(spec.art, spec.mark and spec.mark.art) or file
            if file then
                themed:SetTexture(file)
            end
            themed:SetShown(file ~= nil and not NS.IconThemes:GetPair(on, spec.art))
            for _, region in ipairs(classic) do
                region:SetShown(file == nil)
            end
        end
        Follow()
        NS.IconThemes:OnChange(Follow)
    end
    if spec.mark then
        -- The small mark: over the icon's lower right corner, as on a button.
        local markSize = size * 0.6
        for _, region in ipairs(self:CreateIcon(spec.mark, centerX + size * 0.32, centerY - size * 0.3, markSize, true, true,
            spec.art)) do
            regions[#regions + 1] = region
        end
    end
    return regions
end

-- An icon the addon does not draw as the options are now: gray and faint, as an option that
-- cannot be used is.
local function DimIcon(regions, dim)
    for _, region in ipairs(regions) do
        if region.SetDesaturated then
            region:SetDesaturated(dim)
        end
        region:SetAlpha(dim and 0.45 or 1)
    end
end

-- Whether what an option switches is on: it is checked, and so is every option it hangs on.
-- Not whether it can be clicked: one that is on whatever was chosen is on.
local function OptionCounts(control)
    if not (control.GetChecked and control:GetChecked()) then
        return false
    end
    if control.caerdonUsable and control.caerdonUsable() ~= true then
        return false
    end
    return control.caerdonDependsOn == nil or OptionCounts(control.caerdonDependsOn)
end

-- What an icon on a page needs to be drawn by the addon at all: nil where it is drawn, and
-- otherwise why not, in a sentence.
--   needs = { an option's key (a checkbox of this page, wherever on it), or a function that
--             returns whether it is met and, where not, why not, ... }
function CaerdonWardrobeConfigPanelMixin:GetUnmetNeed(needs)
    for _, need in ipairs(needs or {}) do
        if type(need) == "function" then
            local met, why = need()
            if not met then
                return why or "It is switched off."
            end
        else
            local control = self.controlsByKey and self.controlsByKey[need]
            if control and not OptionCounts(control) then
                return "\"" .. tostring(control.caerdonInfo and control.caerdonInfo.text or need) .. "\" is off."
            end
        end
    end
    return nil
end

-- The hover text of an icon: what it is, and while the addon does not draw it why not.
local function NeedsTooltip(panel, tooltip, needs)
    return function()
        local unmet = panel:GetUnmetNeed(needs)
        if not unmet then
            return tooltip
        end
        return (tooltip and tooltip .. "\n\n" or "") .. "|cffff8040Not shown now:|r " .. unmet
    end
end

-- Every icon of the page that has needs is shown as the options are now: after the page's
-- values are read, and after each click.
function CaerdonWardrobeConfigPanelMixin:UpdateIconStates()
    for _, state in ipairs(self.iconStates or {}) do
        local dim = self:GetUnmetNeed(state.needs) ~= nil
        DimIcon(state.regions, dim)
        if state.caption then
            if dim then
                state.caption:SetTextColor(0.5, 0.5, 0.5)
            else
                state.caption:SetTextColor(1, 1, 1)
            end
        end
    end
end

function CaerdonWardrobeConfigPanelMixin:WatchIconState(regions, needs, caption)
    self.iconStates = self.iconStates or {}
    self.iconStates[#self.iconStates + 1] = { regions = regions, needs = needs, caption = caption }
end

-- A frame over a part of the page that shows a text while the pointer is on it.
function CaerdonWardrobeConfigPanelMixin:AddHover(x, y, width, height, title, text)
    local hover = CreateFrame("Frame", nil, self.flow)
    hover:SetPoint("TOPLEFT", self.flow, "TOPLEFT", x, y)
    hover:SetSize(width, height)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(owner) ShowOptionTooltip(owner, title, text) end)
    hover:SetScript("OnLeave", HideOptionTooltip)
    return hover
end

-- Starts a block for one icon: the icon as the addon draws it, its name, and what it means.
--   spec = { title, description, the icon's fields (CreateIcon),
--            tooltip (what there is to know of the icon beyond its line of description: shown
--            while the pointer is on the icon or its name),
--            needs (what the icon needs to be drawn anywhere: GetUnmetNeed. Without it the
--            icon is gray here and its hover text says why),
--            label (text in the icon's place, for things that are drawn as text) }
function CaerdonWardrobeConfigPanelMixin:AddIconHeader(spec)
    local parent = self.flow
    self:StartBlock()

    local top = self.nextPoint
    local centerX, centerY = LEFT_MARGIN + ICON_SIZE / 2, top - ICON_SIZE / 2

    if spec.label then
        local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("CENTER", parent, "TOPLEFT", centerX, centerY)
        label:SetText(spec.label)
        if spec.color then
            label:SetTextColor(unpack(spec.color))
        end
    else
        local regions = self:CreateIcon(spec, centerX, centerY, ICON_SIZE)
        if spec.needs then
            self:WatchIconState(regions, spec.needs)
        end
    end

    local title = self:CreateText("GameFontNormal", spec.title, ICON_BODY_X, top - 1)
    local height = 16
    if spec.description then
        local description = self:CreateText("GameFontHighlightSmall", spec.description, ICON_BODY_X, top - 17,
            CONTENT_RIGHT - ICON_BODY_X)
        height = 17 + TextHeight(description, 10)
    end
    if spec.tooltip or spec.needs then
        local width = ICON_BODY_X - LEFT_MARGIN + math.max(title:GetStringWidth() or 0, 60)
        self:AddHover(LEFT_MARGIN, top, width, math.max(ICON_SIZE, 16), spec.title,
            NeedsTooltip(self, spec.tooltip, spec.needs))
    end

    self.nextPoint = top - math.max(ICON_SIZE, height) - 6
    self.bodyX = ICON_BODY_X
end

-- Pictures with a few words each, in columns: the forms an icon has, or icons that have no
-- block of their own. What a form looks like is shown and not said, so the words hold in
-- every icon theme.
--   entries = { { text, tooltip (what the form stands for, while the pointer is on the
--               entry: every entry has one), needs (what the form needs to be drawn anywhere:
--               GetUnmetNeed. Without it the entry is gray and its hover text says why),
--               the icon's fields (CreateIcon) }, ... }
--   opts = { indent = levels, columnWidth = a column's }
local LEGEND_ICON_SIZE = 18
local LEGEND_ROW_HEIGHT = 22
function CaerdonWardrobeConfigPanelMixin:AddLegend(entries, opts)
    opts = opts or {}
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local columnWidth = opts.columnWidth or GRID_COLUMN_WIDTH
    local columns = math.max(1, math.floor((CONTENT_RIGHT - x) / columnWidth))
    local top = self.nextPoint - 2
    for index, entry in ipairs(entries) do
        local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
        local left, y = x + column * columnWidth, top - row * LEGEND_ROW_HEIGHT
        local regions = self:CreateIcon(entry, left + LEGEND_ICON_SIZE / 2, y - LEGEND_ROW_HEIGHT / 2, LEGEND_ICON_SIZE,
            true)
        local caption = self:CreateText("GameFontHighlightSmall", entry.text, left + LEGEND_ICON_SIZE + 5, y - 5,
            columnWidth - LEGEND_ICON_SIZE - 9)
        caption:SetWordWrap(false)
        if entry.needs then
            self:WatchIconState(regions, entry.needs, caption)
        end
        self:AddHover(left, y, columnWidth - 4, LEGEND_ROW_HEIGHT, entry.text,
            NeedsTooltip(self, entry.tooltip, entry.needs))
    end
    self.nextPoint = top - math.ceil(#entries / columns) * LEGEND_ROW_HEIGHT - 2
end

-- Starts a block with a plain heading, for pages that are not about one icon.
function CaerdonWardrobeConfigPanelMixin:AddSection(title)
    self:StartBlock()
    self:CreateText("GameFontNormal", title, LEFT_MARGIN, self.nextPoint)
    self.nextPoint = self.nextPoint - 20
    self.bodyX = SECTION_BODY_X
end

-- A small line such as "Show in:", white like the descriptions: the gray "disabled" font was too
-- faint on the see-through settings panel. Returns the y it was placed at, for AddAllNoneButtons.
--   opts = { indent = levels, tooltip = what the line leaves out, shown while the pointer is on
--            it: the line then ends in a gold (?) }
function CaerdonWardrobeConfigPanelMixin:AddLabel(text, opts)
    opts = opts or {}
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local y = self.nextPoint - 3
    local shown = opts.tooltip and (text .. " |cffffd100(?)|r") or text
    local label = self:CreateText("GameFontHighlightSmall", shown, x, y, CONTENT_RIGHT - x)
    local height = TextHeight(label, 10)
    if opts.tooltip then
        self:AddHover(x, y + 2, CONTENT_RIGHT - x, height + 4, text, opts.tooltip)
    end
    self.nextPoint = y - height - 3
    return y
end

function CaerdonWardrobeConfigPanelMixin:CreateCheckbox(info, x, y, opts)
    opts = opts or {}
    local parent = self.flow

    local checkbox = CreateFrame("CheckButton", "CaerdonWardrobe" .. info.key, parent,
        "InterfaceOptionsCheckButtonTemplate")
    checkbox.key = info.key
    checkbox.caerdonInfo = info
    checkbox:SetPoint("TOPLEFT", parent, "TOPLEFT", x - CHECKBOX_INSET, y)

    checkbox.label = checkbox.Text or _G[checkbox:GetName() .. "Text"]
    checkbox.label:SetText(info.text)
    local labelR, labelG, labelB = checkbox.label:GetTextColor()
    -- Let a click on the label count too, without reaching into the next grid column.
    local labelWidth = checkbox.label:GetStringWidth()
    if labelWidth and labelWidth > 0 then
        checkbox:SetHitRectInsets(0, -math.min(labelWidth, opts.maxLabelWidth or labelWidth), 0, 0)
    end

    checkbox:SetScript("OnClick", function(button)
        local checked = button:GetChecked() and true or false
        SetValue(info, checked)
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        self:UpdateDependents()
        Changed()
    end)
    -- opts.forcedOn(): the option is on whatever was chosen, because the choice does not exist
    -- right now (an option about another addon that is not loaded). It is then shown checked
    -- and not to be changed, with info.forcedTooltip as its explanation; the stored value stays.
    local function Forced()
        return opts.forcedOn ~= nil and opts.forcedOn() and true or false
    end
    -- info.tooltip can be a function, for a text that depends on what the option shows now.
    checkbox:SetScript("OnEnter", function(button)
        local tooltip = Forced() and info.forcedTooltip or info.tooltip
        if type(tooltip) == "function" then
            tooltip = tooltip()
        end
        ShowOptionTooltip(button, info.text, tooltip)
    end)
    checkbox:SetScript("OnLeave", HideOptionTooltip)
    if opts.forcedOn and checkbox.SetMotionScriptsWhileDisabled then
        checkbox:SetMotionScriptsWhileDisabled(true)
    end

    checkbox.caerdonDependsOn = opts.dependsOn
    checkbox.caerdonUsable = opts.usable
    checkbox.caerdonRefresh = function()
        checkbox:SetChecked(Forced() or (GetValue(info) and true or false))
    end
    checkbox.caerdonSetEnabled = function(enabled)
        enabled = enabled and not Forced()
        checkbox:SetEnabled(enabled)
        if enabled then
            checkbox.label:SetTextColor(labelR or 1, labelG or 1, labelB or 1)
        else
            checkbox.label:SetTextColor(0.5, 0.5, 0.5)
        end
    end
    checkbox.caerdonIsOn = function()
        return (checkbox:GetChecked() and checkbox:IsEnabled()) and true or false
    end

    self:RegisterControl(checkbox)
    return checkbox
end

-- A label whose text is asked for each time the page opens: getText() returns the text, or
-- nil for none, and whether it is a warning (drawn in orange). The room is that of
-- opts.longest, the longest text it can have, so that nothing below it moves.
function CaerdonWardrobeConfigPanelMixin:AddNotice(getText, opts)
    opts = opts or {}
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local y = self.nextPoint - 3
    local label = self:CreateText("GameFontHighlightSmall", opts.longest or " ", x, y, CONTENT_RIGHT - x)
    self.nextPoint = y - TextHeight(label, 10) - 3
    label.caerdonRefresh = function()
        local text, warning = getText()
        label:SetText(text or "")
        if warning then
            label:SetTextColor(1, 0.5, 0.1)
        else
            label:SetTextColor(1, 1, 1)
        end
    end
    self:RegisterControl(label)
    return label
end

-- One checkbox on its own row. opts = { indent = levels, dependsOn = checkbox, usable = function }
function CaerdonWardrobeConfigPanelMixin:AddCheckbox(info, opts)
    opts = opts or {}
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local checkbox = self:CreateCheckbox(info, x, self.nextPoint, opts)
    self.nextPoint = self.nextPoint - ROW_HEIGHT
    return checkbox
end

-- Several short checkboxes in columns. opts = { indent = levels, columns = count, dependsOn = checkbox }
function CaerdonWardrobeConfigPanelMixin:AddCheckboxGrid(infos, opts)
    opts = opts or {}
    local columns = opts.columns or 3
    local baseX = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local checkboxes = {}
    for index, info in ipairs(infos) do
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)
        checkboxes[index] = self:CreateCheckbox(info, baseX + column * GRID_COLUMN_WIDTH,
            self.nextPoint - row * ROW_HEIGHT, {
                dependsOn = opts.dependsOn,
                maxLabelWidth = GRID_COLUMN_WIDTH - 32
            })
    end
    self.nextPoint = self.nextPoint - math.ceil(#infos / columns) * ROW_HEIGHT
    return checkboxes
end

-- A few short checkboxes on one row behind a lead text that says what they are about: for
-- switches that are set once and stand above what the page is for.
-- opts = { indent = levels, leadWidth = the lead's room in pixels, columnWidth = a checkbox's,
--          dependsOn = checkbox }
function CaerdonWardrobeConfigPanelMixin:AddCheckboxRow(lead, infos, opts)
    opts = opts or {}
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local leadWidth = opts.leadWidth or 150
    local columnWidth = opts.columnWidth or GRID_COLUMN_WIDTH
    self:CreateText("GameFontHighlightSmall", lead, x, self.nextPoint - 8)
    local checkboxes = {}
    for index, info in ipairs(infos) do
        checkboxes[index] = self:CreateCheckbox(info, x + leadWidth + (index - 1) * columnWidth, self.nextPoint, {
            dependsOn = opts.dependsOn,
            maxLabelWidth = columnWidth - 32
        })
    end
    self.nextPoint = self.nextPoint - ROW_HEIGHT
    return checkboxes
end

-- "All" and "None" at the right end of a label row, for a grid that is one decision per window.
function CaerdonWardrobeConfigPanelMixin:AddAllNoneButtons(y, checkboxes)
    local parent = self.flow

    local function createButton(text, value, right)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(54, 20)
        button:SetPoint("TOPRIGHT", parent, "TOPLEFT", right, y + 5)
        button:SetText(text)
        button:SetScript("OnClick", function()
            for _, checkbox in ipairs(checkboxes) do
                SetValue(checkbox.caerdonInfo, value)
                checkbox:SetChecked(value)
            end
            PlaySound(value and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
            self:UpdateDependents()
            Changed()
        end)
        return button
    end

    createButton("None", false, CONTENT_RIGHT)
    createButton("All", true, CONTENT_RIGHT - 58)
end

-- A label with a dropdown to its right. values = { { title, value, tooltip } ... }
-- opts = { indent = levels, dependsOn = checkbox }; info.width sets the dropdown's width,
-- info.tooltip is shown while the pointer is on the label, and info.formatUnknown(value)
-- gives the text for a saved value that is not one of the entries.
function CaerdonWardrobeConfigPanelMixin:AddDropdown(info, values, opts)
    opts = opts or {}
    local parent = self.flow
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP

    local label = self:CreateText("GameFontHighlight", info.text, x, self.nextPoint - 9)
    if info.tooltip then
        -- What the option is for, while the pointer is on its name: a line of text has no
        -- pointer of its own, so a frame lies over it.
        local hover = CreateFrame("Frame", nil, parent)
        hover:SetAllPoints(label)
        hover:EnableMouse(true)
        hover:SetScript("OnEnter", function(owner)
            ShowOptionTooltip(owner, info.text, info.tooltip)
        end)
        hover:SetScript("OnLeave", HideOptionTooltip)
        label.caerdonHover = hover
    end

    local dropdown = CreateFrame("Frame", "CaerdonWardrobe" .. info.key, parent, "UIDropDownMenuTemplate")
    dropdown.caerdonLabel = label
    dropdown.key = info.key
    dropdown.caerdonInfo = info
    dropdown:SetPoint("LEFT", label, "RIGHT", -8, -2)
    if UIDropDownMenu_SetWidth then
        UIDropDownMenu_SetWidth(dropdown, info.width or 150)
    end

    local text = dropdown.Text or _G[dropdown:GetName() .. "Text"]

    dropdown.initialize = function()
        local current = GetValue(info)
        for _, entry in ipairs(values) do
            local menuInfo = UIDropDownMenu_CreateInfo and UIDropDownMenu_CreateInfo() or {}
            menuInfo.text = entry.title
            menuInfo.value = entry.value
            menuInfo.checked = entry.value == current
            if entry.tooltip then
                menuInfo.tooltipTitle = entry.title
                menuInfo.tooltipText = entry.tooltip
                menuInfo.tooltipOnButton = true
            end
            menuInfo.func = function()
                SetValue(info, entry.value)
                text:SetText(entry.title)
                if info.onChange then
                    -- The option's owner asks for the refresh itself, after what it has to
                    -- drop first.
                    written.count, written.last = 0, nil
                    info.onChange(entry.value)
                else
                    Changed()
                end
                self:UpdateIconStates()
            end
            UIDropDownMenu_AddButton(menuInfo)
        end
    end

    dropdown.caerdonDependsOn = opts.dependsOn
    dropdown.caerdonRefresh = function()
        local current = GetValue(info)
        local title
        for _, entry in ipairs(values) do
            if entry.value == current then
                title = entry.title
            end
        end
        -- A value that is not in the list (set by something other than this dropdown) still shows.
        if not title and current ~= nil and info.formatUnknown then
            title = info.formatUnknown(current)
        end
        text:SetText(title or "")
    end
    dropdown.caerdonSetEnabled = function(enabled)
        if enabled then
            if UIDropDownMenu_EnableDropDown then
                UIDropDownMenu_EnableDropDown(dropdown)
            end
            label:SetTextColor(1, 1, 1)
        else
            if UIDropDownMenu_DisableDropDown then
                UIDropDownMenu_DisableDropDown(dropdown)
            end
            label:SetTextColor(0.5, 0.5, 0.5)
        end
    end
    dropdown.caerdonIsOn = function()
        return true
    end

    self:RegisterControl(dropdown)
    self.nextPoint = self.nextPoint - DROPDOWN_ROW_HEIGHT
    return dropdown
end

-- A list that is not known until the page shows and changes while the game runs (a row per
-- gear set of the toon): one small line of text, then a row per entry with its icon, its name
-- and a dropdown. What comes after it on the page hangs below it and moves as it grows.
--   spec = { key, width (of the dropdowns),
--            rows = function() -> { { icon, text, value, title (what the dropdown shows),
--                   note (a line of text in the dropdown's place, for a row with nothing to
--                   choose) } ... },
--                   or nil where there is nothing to choose from: the list then takes no room
--            header = function(count, rows) -> the line above the rows; with no rows, what the
--                   list is for
--            choices = function(row) -> { { title, value, tooltip, disabled } ... }, as a
--                   dropdown opens. disabled: greyed and not to be clicked, and its tooltip,
--                   which says why, still shows
--            choose = function(row, value): the player's click
--            check = a switch at the head of each row (optional):
--                   { get = function(row) -> true, false, or nil for a row whose switch is not
--                           to be clicked (shown empty and greyed; its tooltip still shows),
--                     set = function(row, checked): the player's click,
--                     tooltip = function(row) -> text } }
--            mark = a second, labelled switch at the end of a row (optional), which hangs on
--                   nothing: { text, get = function(row) -> true, false, or nil for a row that
--                   has none, set = function(row, checked), tooltip = function(row) -> text } }
-- opts = { indent = levels, dependsOn = checkbox (for the rows' switches alone: a dropdown is
--          usable whatever that checkbox says) }
function CaerdonWardrobeConfigPanelMixin:AddDropdownList(spec, opts)
    opts = opts or {}
    local parent = self.flow
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local width = CONTENT_RIGHT - x

    local list = CreateFrame("Frame", "CaerdonWardrobe" .. spec.key, parent)
    list.key = spec.key
    list:SetPoint("TOPLEFT", parent, "TOPLEFT", x, self.nextPoint)
    list:SetSize(width, 1)

    local header = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    header:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -3)
    header:SetJustifyH("LEFT")
    header:SetJustifyV("TOP")
    header:SetWidth(width)
    header:SetWordWrap(true)
    list.header = header
    list.rows = {}

    local function Row(index)
        local row = list.rows[index]
        if row then
            return row
        end
        row = CreateFrame("Frame", nil, list)
        row:SetSize(width, DROPDOWN_ROW_HEIGHT)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(LIST_ICON_SIZE, LIST_ICON_SIZE)
        if spec.check then
            local check = CreateFrame("CheckButton", "CaerdonWardrobe" .. spec.key .. "Check" .. index, row,
                "InterfaceOptionsCheckButtonTemplate")
            check:SetPoint("LEFT", row, "LEFT", -CHECKBOX_INSET, 0)
            -- The template's text is not used: the row has its name beside the icon.
            local label = check.Text or (check:GetName() and _G[check:GetName() .. "Text"])
            if label then
                label:SetText("")
            end
            check:SetScript("OnClick", function(button)
                local checked = button:GetChecked() and true or false
                PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
                if row.entry then
                    spec.check.set(row.entry, checked)
                end
            end)
            check:SetScript("OnEnter", function(button)
                if row.entry and spec.check.tooltip then
                    ShowOptionTooltip(button, row.entry.text, spec.check.tooltip(row.entry))
                end
            end)
            check:SetScript("OnLeave", HideOptionTooltip)
            if check.SetMotionScriptsWhileDisabled then
                check:SetMotionScriptsWhileDisabled(true)
            end
            row.check = check
            row.icon:SetPoint("LEFT", row, "LEFT", ROW_HEIGHT + 2, 0)
        else
            row.icon:SetPoint("LEFT", row, "LEFT", INDENT_STEP, 0)
        end
        -- One width for every name, so that the dropdowns stand in a column.
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetWidth(LIST_NAME_WIDTH)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        local dropdown = CreateFrame("Frame", "CaerdonWardrobe" .. spec.key .. index, row, "UIDropDownMenuTemplate")
        dropdown:SetPoint("LEFT", row.name, "RIGHT", -8, -2)
        if UIDropDownMenu_SetWidth then
            UIDropDownMenu_SetWidth(dropdown, spec.width or 150)
        end
        row.dropdown = dropdown
        row.text = dropdown.Text or _G[dropdown:GetName() .. "Text"]
        if spec.mark then
            local mark = CreateFrame("CheckButton", "CaerdonWardrobe" .. spec.key .. "Mark" .. index, row,
                "InterfaceOptionsCheckButtonTemplate")
            mark:SetPoint("LEFT", dropdown, "RIGHT", -14, 2)
            local label = mark.Text or (mark:GetName() and _G[mark:GetName() .. "Text"])
            if label then
                label:SetText(spec.mark.text)
            end
            mark:SetScript("OnClick", function(button)
                local checked = button:GetChecked() and true or false
                PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
                if row.entry then
                    spec.mark.set(row.entry, checked)
                end
            end)
            mark:SetScript("OnEnter", function(button)
                if row.entry and spec.mark.tooltip then
                    ShowOptionTooltip(button, spec.mark.text, spec.mark.tooltip(row.entry))
                end
            end)
            mark:SetScript("OnLeave", HideOptionTooltip)
            row.mark = mark
        end
        -- In the dropdown's place, for a row with nothing to choose.
        row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.note:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
        row.note:SetJustifyH("LEFT")
        row.note:SetWordWrap(false)
        dropdown.initialize = function()
            local entry = row.entry
            for _, choice in ipairs(entry and spec.choices(entry) or {}) do
                local menuInfo = UIDropDownMenu_CreateInfo and UIDropDownMenu_CreateInfo() or {}
                menuInfo.text = choice.title
                menuInfo.value = choice.value
                menuInfo.checked = choice.value == entry.value
                if choice.tooltip then
                    menuInfo.tooltipTitle = choice.title
                    menuInfo.tooltipText = choice.tooltip
                    menuInfo.tooltipOnButton = true
                end
                if choice.disabled then
                    menuInfo.disabled = true
                    menuInfo.tooltipWhileDisabled = true
                else
                    menuInfo.func = function()
                        spec.choose(entry, choice.value)
                        -- A choice can change the rows themselves (a spec is listed until a
                        -- gear set is given its scale), and with them the page's height.
                        list.caerdonRefresh()
                        self:UpdateHeight()
                    end
                end
                UIDropDownMenu_AddButton(menuInfo)
            end
        end
        list.rows[index] = row
        return row
    end

    -- A row's switch is usable where the option above the list is on and the row has one to
    -- click.
    local function EnableChecks()
        for _, row in ipairs(list.rows) do
            if row.check then
                row.check:SetEnabled(list.checksEnabled ~= false and row.checkUsable == true)
            end
        end
    end

    list.caerdonRefresh = function()
        local entries = spec.rows()
        local y = 0
        if entries then
            header:SetText(spec.header(#entries, entries))
            header:Show()
            y = -3 - TextHeight(header, 10) - 3
        else
            header:Hide()
        end
        local count = entries and #entries or 0
        for index = 1, count do
            local entry = entries[index]
            local row = Row(index)
            row.entry = entry
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, y)
            row.icon:SetTexture(entry.icon)
            row.name:SetText(entry.text)
            row.text:SetText(entry.title or "")
            row.dropdown:SetShown(entry.note == nil)
            row.note:SetText(entry.note or "")
            row.note:SetShown(entry.note ~= nil)
            if row.check then
                local checked = spec.check.get(entry)
                row.checkUsable = checked ~= nil
                row.check:SetChecked(checked == true)
            end
            if row.mark then
                local marked = spec.mark.get(entry)
                row.mark:SetShown(marked ~= nil)
                row.mark:SetChecked(marked == true)
            end
            row:Show()
            y = y - DROPDOWN_ROW_HEIGHT
        end
        for index = count + 1, #list.rows do
            list.rows[index].entry = nil
            list.rows[index]:Hide()
        end
        -- Never no height at all: a frame without one has no place, and what hangs below
        -- is placed by this one's lower edge.
        list:SetHeight(math.max(1, -y))
        EnableChecks()
    end
    if spec.check then
        list.caerdonDependsOn = opts.dependsOn
        list.caerdonSetEnabled = function(enabled)
            list.checksEnabled = enabled and true or false
            EnableChecks()
        end
    end

    self:HangBelow(list, x)

    self:RegisterControl(list)
    return list
end

-- What comes after a part whose height changes is laid out on a frame that hangs from that
-- part's lower edge. x: where the part stands, so that the frame starts at the page's edge.
function CaerdonWardrobeConfigPanelMixin:HangBelow(part, x)
    local rest = CreateFrame("Frame", nil, self.flow)
    rest:SetPoint("TOPLEFT", part, "BOTTOMLEFT", -x, 0)
    rest:SetSize(CONTENT_RIGHT, 1)
    self.heightAbove = self.heightAbove - self.nextPoint
    table.insert(self.flexible, part)
    self.flow = rest
    self.nextPoint = 0
end

-- A list of blocks that is not known until the page shows and changes while the game runs (a
-- block per toon of the realm): a heading, a line of text under it, a row per thing to choose
-- (a name, a dropdown and a line of small text under them), and a button at the heading's
-- right end. What comes after it hangs below it and moves as it grows. The choices are not
-- options of the settings tables: the page reads and writes them.
--   spec = { key, width (of the dropdowns),
--            blocks = function() -> { { title, tooltip (while the pointer is on the title,
--                     optional), note (a line under the title, optional),
--                     rows = { { text, value, title (what the dropdown shows),
--                                note (the line under the row, optional; a link of the
--                                game's in it shows its tooltip and can be clicked) } ... },
--                     button = { text, tooltip } or nil } ... }
--            choices = function(block, row) -> { { title, value, tooltip } ... }, as a
--                     dropdown opens
--            choose = function(block, row, value): the player's click on a choice; the list
--                     is shown anew after it
--            press = function(block): the player's click on a block's button
--            icons = the rows have a picture before their name: a row's `art` (a picture's
--            name in an icon theme) and `icon` (the game's, for Classic and for a row the
--            theme has no picture of)
--            empty = the text where there are no blocks }
-- After a press the page asks for list.caerdonRefresh() where it changed the blocks.
-- opts = { indent = levels }
function CaerdonWardrobeConfigPanelMixin:AddBlockList(spec, opts)
    opts = opts or {}
    local parent = self.flow
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    local width = CONTENT_RIGHT - x
    local BUTTON_WIDTH = 100

    local list = CreateFrame("Frame", "CaerdonWardrobe" .. spec.key, parent)
    list.key = spec.key
    list:SetPoint("TOPLEFT", parent, "TOPLEFT", x, self.nextPoint)
    list:SetSize(width, 1)
    list.blocks = {}

    local empty = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -3)
    empty:SetJustifyH("LEFT")
    empty:SetJustifyV("TOP")
    empty:SetWidth(width)
    empty:SetWordWrap(true)
    list.empty = empty

    local function Block(index)
        local block = list.blocks[index]
        if block then
            return block
        end
        block = CreateFrame("Frame", nil, list)
        block:SetSize(width, 1)
        block.line = block:CreateTexture(nil, "BACKGROUND")
        block.line:SetColorTexture(1, 1, 1, 0.12)
        block.line:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
        block.line:SetSize(width, 1)
        block.title = block:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        block.title:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -9)
        block.title:SetJustifyH("LEFT")
        -- A block's tooltip, while the pointer is on its heading.
        block.titleHover = CreateFrame("Frame", nil, block)
        block.titleHover:SetAllPoints(block.title)
        block.titleHover:SetScript("OnEnter", function(owner)
            local entry = block.entry
            if entry and entry.tooltip then
                ShowOptionTooltip(owner, entry.title, entry.tooltip)
            end
        end)
        block.titleHover:SetScript("OnLeave", HideOptionTooltip)
        block.note = block:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        block.note:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -28)
        block.note:SetJustifyH("LEFT")
        block.note:SetJustifyV("TOP")
        block.note:SetWidth(width)
        block.note:SetWordWrap(true)

        local button = CreateFrame("Button", "CaerdonWardrobe" .. spec.key .. "Button" .. index, block,
            "UIPanelButtonTemplate")
        button:SetSize(BUTTON_WIDTH, 20)
        button:SetPoint("TOPRIGHT", block, "TOPRIGHT", 0, -6)
        button:SetScript("OnClick", function()
            if block.entry and block.entry.button then
                spec.press(block.entry)
            end
        end)
        button:SetScript("OnEnter", function(owner)
            local entry = block.entry
            if entry and entry.button then
                ShowOptionTooltip(owner, entry.button.text, entry.button.tooltip)
            end
        end)
        button:SetScript("OnLeave", HideOptionTooltip)
        block.button = button
        block.rows = {}
        list.blocks[index] = block
        return block
    end

    local function BlockRow(block, blockIndex, index)
        local row = block.rows[index]
        if row then
            return row
        end
        row = CreateFrame("Frame", nil, block)
        row:SetSize(width, DROPDOWN_ROW_HEIGHT)
        -- The name and the dropdown share a line of the dropdown's height; the note has the
        -- row's width under it.
        row.head = CreateFrame("Frame", nil, row)
        row.head:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        row.head:SetSize(width, DROPDOWN_ROW_HEIGHT)
        -- One width for every name, so that the dropdowns stand in a column.
        -- A list whose rows have a picture (spec.icons) keeps its room in every row, so
        -- that the names stand in a column whether or not a row has one.
        local nameX = spec.icons and LIST_ICON_SIZE + 6 or 0
        if spec.icons then
            row.icon = row.head:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(LIST_ICON_SIZE, LIST_ICON_SIZE)
            row.icon:SetPoint("LEFT", row.head, "LEFT", 0, 0)
        end
        row.name = row.head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("LEFT", row.head, "LEFT", nameX, 0)
        row.name:SetWidth(LIST_NAME_WIDTH - nameX)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        local dropdown = CreateFrame("Frame", "CaerdonWardrobe" .. spec.key .. blockIndex .. "Row" .. index, row.head,
            "UIDropDownMenuTemplate")
        dropdown:SetPoint("LEFT", row.name, "RIGHT", -8, -2)
        if UIDropDownMenu_SetWidth then
            UIDropDownMenu_SetWidth(dropdown, spec.width or 150)
        end
        row.dropdown = dropdown
        row.text = dropdown.Text or _G[dropdown:GetName() .. "Text"]
        row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.note:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -DROPDOWN_ROW_HEIGHT + 2)
        row.note:SetJustifyH("LEFT")
        row.note:SetJustifyV("TOP")
        row.note:SetWidth(width)
        row.note:SetWordWrap(true)
        row.note:SetTextColor(0.7, 0.7, 0.7)
        -- A link in the note is one of the game's own and does here what it does in chat:
        -- its tooltip while the pointer is on it, and a click is the client's to answer
        -- (the tooltip that stays, or the link into the chat line with shift).
        row:SetHyperlinksEnabled(true)
        row:SetScript("OnHyperlinkEnter", ShowLinkTooltip)
        row:SetScript("OnHyperlinkLeave", HideOptionTooltip)
        row:SetScript("OnHyperlinkClick", function(_, link, text, button)
            SetItemRef(link, text, button)
        end)
        dropdown.initialize = function()
            local entry = row.entry
            for _, choice in ipairs(entry and block.entry and spec.choices(block.entry, entry) or {}) do
                local menuInfo = UIDropDownMenu_CreateInfo and UIDropDownMenu_CreateInfo() or {}
                menuInfo.text = choice.title
                menuInfo.value = choice.value
                menuInfo.checked = choice.value == entry.value
                if choice.tooltip then
                    menuInfo.tooltipTitle = choice.title
                    menuInfo.tooltipText = choice.tooltip
                    menuInfo.tooltipOnButton = true
                end
                menuInfo.func = function()
                    spec.choose(block.entry, entry, choice.value)
                    -- A choice changes what the rows say, and may change their height.
                    list.caerdonRefresh()
                    self:UpdateHeight()
                end
                UIDropDownMenu_AddButton(menuInfo)
            end
        end
        block.rows[index] = row
        return row
    end

    list.caerdonRefresh = function()
        local entries = spec.blocks() or {}
        local y = 0
        empty:SetShown(#entries == 0)
        if #entries == 0 then
            empty:SetText(spec.empty or "")
            y = -3 - TextHeight(empty, 10) - 3
        end
        for blockIndex, entry in ipairs(entries) do
            local block = Block(blockIndex)
            block.entry = entry
            block:ClearAllPoints()
            block:SetPoint("TOPLEFT", list, "TOPLEFT", 0, y)
            block.line:SetShown(blockIndex > 1)
            block.title:SetText(entry.title)
            block.titleHover:EnableMouse(entry.tooltip ~= nil)
            block.button:SetShown(entry.button ~= nil)
            if entry.button then
                block.button:SetText(entry.button.text)
            end
            local height = 28
            block.note:SetShown(entry.note ~= nil)
            if entry.note then
                block.note:SetText(entry.note)
                height = height + TextHeight(block.note, 10) + 4
            end
            local rows = entry.rows or {}
            for index, rowEntry in ipairs(rows) do
                local row = BlockRow(block, blockIndex, index)
                row.entry = rowEntry
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -height)
                row.name:SetText(rowEntry.text)
                row.text:SetText(rowEntry.title or "")
                if row.icon then
                    -- The icon theme's small picture where it has one of that name, the
                    -- game's icon otherwise, without the border the client draws into its
                    -- square icons.
                    local theme = NS.IconThemes and NS.IconThemes:GetActive()
                    local themed = theme and rowEntry.art and theme.small[rowEntry.art] or nil
                    if themed then
                        row.icon:SetTexture(themed)
                        row.icon:SetTexCoord(0, 1, 0, 1)
                    elseif rowEntry.icon then
                        row.icon:SetTexture(rowEntry.icon)
                        row.icon:SetTexCoord(4 / 64, 60 / 64, 4 / 64, 60 / 64)
                    end
                    row.icon:SetShown(themed ~= nil or rowEntry.icon ~= nil)
                end
                local rowHeight = DROPDOWN_ROW_HEIGHT
                row.note:SetShown(rowEntry.note ~= nil)
                if rowEntry.note then
                    row.note:SetText(rowEntry.note)
                    rowHeight = rowHeight + TextHeight(row.note, 10) + 2
                end
                row:SetHeight(rowHeight)
                row:Show()
                height = height + rowHeight
            end
            for index = #rows + 1, #block.rows do
                block.rows[index].entry = nil
                block.rows[index]:Hide()
            end
            height = height + 8
            block:SetHeight(height)
            block:Show()
            y = y - height
        end
        for index = #entries + 1, #list.blocks do
            list.blocks[index].entry = nil
            list.blocks[index]:Hide()
        end
        -- Never no height at all, as with AddDropdownList.
        list:SetHeight(math.max(1, -y))
    end

    self:HangBelow(list, x)

    self:RegisterControl(list)
    return list
end

-- For a control a page builds from parts of its own: the player's click on it, written as a
-- checkbox's or a dropdown's is, with the one refresh a click brings.
function CaerdonWardrobeConfigPanelMixin:SetOption(info, value)
    SetValue(info, value)
    Changed()
end

-- A frame built elsewhere, placed in the flow of the page. opts = { indent = levels }
function CaerdonWardrobeConfigPanelMixin:AddFrame(frame, height, opts)
    opts = opts or {}
    local parent = self.flow
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP
    frame:SetParent(parent)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, self.nextPoint - 2)
    self.nextPoint = self.nextPoint - height - 6
    return frame
end

-- A button on its own row. opts = { indent = levels, width = pixels, tooltip = text }
function CaerdonWardrobeConfigPanelMixin:AddButton(text, onClick, opts)
    opts = opts or {}
    local parent = self.flow
    local x = self.bodyX + (opts.indent or 0) * INDENT_STEP

    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(opts.width or 140, 22)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, self.nextPoint - 2)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    if opts.tooltip then
        button:SetScript("OnEnter", function(owner)
            ShowOptionTooltip(owner, text, opts.tooltip)
        end)
        button:SetScript("OnLeave", HideOptionTooltip)
    end

    self.nextPoint = self.nextPoint - ROW_HEIGHT - 2
    return button
end
