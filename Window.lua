-- Window: the main frame, its shared widgets/helpers, AfterFrame and the page factory.
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local ADDON_VERSION = NS.ADDON_VERSION
local BLESSINGS = NS.BLESSINGS
local CLASS_ICON_TCOORDS = NS.CLASS_ICON_TCOORDS
local CLASS_ICON_TEXTURE = NS.CLASS_ICON_TEXTURE
-- wired-imports-end
local UI = {}
NS.UI = UI
UI.activeTab = 1 -- tab currently shown (1 Buffear, 2 Plan, 3 Credits)
-- Height the window adds around a page: title and tab strip above, a margin below.
UI.CHROME = 72

local castHost
local main = CreateFrame("Frame", "BuffBlessMainFrame", UIParent)
main:SetWidth(680)
main:SetHeight(500)
main:SetPoint("CENTER")
main:SetFrameStrata("DIALOG")
main:SetMovable(true)
main:EnableMouse(true)
main:SetClampedToScreen(true)
main:Hide()

-- Flat dark box with a 1px border; shared by the window, panels, cells and buttons.
local FLAT_TEXTURE = "Interface\\Buttons\\WHITE8X8"
local function ApplyBox(frame, bg, border)
    frame:SetBackdrop({
        bgFile = FLAT_TEXTURE,
        edgeFile = FLAT_TEXTURE,
        tile = true,
        tileSize = 8,
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(unpack(bg))
    frame:SetBackdropBorderColor(unpack(border))
end

local COLOR_GOLD = { 0.85, 0.65, 0.2, 1 }      -- selected / active border
local COLOR_IDLE = { 0.3, 0.3, 0.35, 1 }       -- unselected / inactive border
local COLOR_NAME_DEFAULT = { 0.95, 0.86, 0.6 } -- player name when its class has no color
local COLOR_WINDOW = { 0.063, 0.063, 0.082, 0.97 }
local COLOR_BUTTON = { 0.09, 0.09, 0.118, 1 }
local COLOR_BUTTON_BORDER = { 0.23, 0.23, 0.28, 1 }
local COLOR_PRIMARY = { 0.14, 0.115, 0.05, 1 }
local COLOR_ACCENT = { 0.9, 0.76, 0.35 }       -- gold text: active tab, titles, primary buttons
local COLOR_MUTED = { 0.5, 0.5, 0.56 }
local COLOR_LINE = { 0.17, 0.17, 0.21, 1 }

ApplyBox(main, COLOR_WINDOW, { 0.29, 0.29, 0.34, 1 })

-- Flat close button: a plain "x" that lights up on hover.
local function AddCloseButton(frame)
    local button = CreateFrame("Button", nil, frame)
    button:SetWidth(22)
    button:SetHeight(20)
    button:SetPoint("TOPRIGHT", -6, -5)
    button:SetFrameLevel(frame:GetFrameLevel() + 3)
    local font = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    font:SetPoint("CENTER")
    font:SetTextColor(unpack(COLOR_MUTED))
    button:SetFontString(font)
    button:SetText("x")
    button:SetScript("OnEnter", function()
        font:SetTextColor(1, 0.45, 0.35)
    end)
    button:SetScript("OnLeave", function()
        font:SetTextColor(unpack(COLOR_MUTED))
    end)
    button:SetScript("OnClick", function()
        frame:Hide()
    end)
    frame.closeButton = button
    return button
end

-- Flat button: dark fill and a thin border that turns gold on hover. `primary` gives the
-- gold-tinted look used for the one main action of a page.
local function MakeButton(parent, text, width, height, primary)
    local button = CreateFrame("Button", nil, parent)
    button:SetWidth(width)
    button:SetHeight(height)
    local border = primary and COLOR_GOLD or COLOR_BUTTON_BORDER
    ApplyBox(button, primary and COLOR_PRIMARY or COLOR_BUTTON, border)
    local font = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    font:SetPoint("CENTER")
    button:SetFontString(font)
    button:SetText(text or "")
    if primary then
        font:SetTextColor(unpack(COLOR_ACCENT))
    end
    button:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropBorderColor(unpack(COLOR_GOLD))
        end
    end)
    button.borderColor = border
    button:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(unpack(self.borderColor))
    end)
    return button
end

-- Flat tab: grey text, with a gold underline when it is the active one.
local function MakeTab(parent, text, width)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetWidth(width)
    tab:SetHeight(26)
    local font = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    font:SetPoint("CENTER", 0, 1)
    tab:SetFontString(font)
    tab:SetText(text)
    tab.underline = tab:CreateTexture(nil, "OVERLAY")
    tab.underline:SetHeight(2)
    tab.underline:SetPoint("BOTTOMLEFT", 4, 0)
    tab.underline:SetPoint("BOTTOMRIGHT", -4, 0)
    tab.underline:SetTexture(COLOR_ACCENT[1], COLOR_ACCENT[2], COLOR_ACCENT[3], 1)
    tab.selected = false
    local function Paint(hover)
        if tab.selected then
            font:SetTextColor(unpack(COLOR_ACCENT))
        elseif hover then
            font:SetTextColor(0.9, 0.88, 0.8)
        else
            font:SetTextColor(unpack(COLOR_MUTED))
        end
    end
    tab.SetSelected = function(self, selected)
        self.selected = selected and true or false
        if self.selected then
            self.underline:Show()
        else
            self.underline:Hide()
        end
        Paint(false)
    end
    tab:SetScript("OnEnter", function() Paint(true) end)
    tab:SetScript("OnLeave", function() Paint(false) end)
    tab:SetSelected(false)
    return tab
end

local function ShowFrame(frame, shown)
    if shown then
        frame:Show()
    else
        frame:Hide()
    end
end

local function AddRowHover(row)
    row:EnableMouse(true)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row)
    hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hover:SetBlendMode("ADD")
    hover:SetAlpha(0.25)
end

local AfterFrame

-- Class icon (or a question mark when the class is unknown) on a texture.
local function SetClassIcon(texture, fileName)
    local coords = CLASS_ICON_TCOORDS[fileName or ""]
    if coords then
        texture:SetTexture(CLASS_ICON_TEXTURE)
        texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        texture:SetTexCoord(0, 1, 0, 1)
    end
    texture:Show()
end

-- Tint a name with its class color.
local function SetClassColor(fontString, fileName)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[fileName or ""]
    if color then
        fontString:SetTextColor(color.r, color.g, color.b)
    else
        fontString:SetTextColor(unpack(COLOR_NAME_DEFAULT))
    end
end

-- A clickable blessing icon inside a plan/exception row.
local function MakeCell(row, buffId, width, height, iconSize, x, onClick, tooltipLine)
    local cell = CreateFrame("Button", nil, row)
    cell:SetWidth(width)
    cell:SetHeight(height)
    cell:SetPoint("LEFT", x, 0)
    ApplyBox(cell, { 0.05, 0.05, 0.07, 1 }, COLOR_IDLE)

    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetWidth(iconSize)
    cell.icon:SetHeight(iconSize)
    cell.icon:SetPoint("CENTER")
    cell.icon:SetTexture(BLESSINGS[buffId].icon)

    cell:SetScript("OnClick", onClick)
    cell:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(BLESSINGS[buffId].label)
        GameTooltip:AddLine(tooltipLine)
        GameTooltip:AddLine(L["Click to assign; click again to remove"])
        GameTooltip:Show()
    end)
    cell:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return cell
end

-- Highlight a cell when it is the chosen blessing, dim it otherwise.
local function SetCellSelected(cell, selected)
    cell.icon:SetAlpha(selected and 1 or 0.35)
    cell:SetBackdropBorderColor(unpack(selected and COLOR_GOLD or COLOR_IDLE))
end

-- Solo se arrastra desde la barra de título, no desde las celdas.
local dragBar = CreateFrame("Frame", nil, main)
dragBar:SetPoint("TOPLEFT", 0, 0)
dragBar:SetPoint("TOPRIGHT", 0, 0)
dragBar:SetHeight(28)
dragBar:SetFrameLevel(main:GetFrameLevel() + 1)
dragBar:EnableMouse(true)
dragBar:RegisterForDrag("LeftButton")
local function FinishWindowMove()
    main:StopMovingOrSizing()
    dragBar:SetScript("OnUpdate", nil)
    local point, _, _, x, y = main:GetPoint(1)
    if point then
        BuffBlessCharDB.window = { point = point, x = x, y = y }
    end
    if not InCombatLockdown() and castHost then
        castHost:Show()
    end
    if UI.PositionClose then
        UI.PositionClose()
    end
    if BuffBlessUI then
        if BuffBlessUI.positionCast then
            AfterFrame(function()
                BuffBlessUI.positionCast()
            end)
        end
    end
end

dragBar:SetScript("OnDragStart", function()
    if InCombatLockdown() then
        return -- the secure buttons over the window can't follow it in combat
    end
    main:StartMoving()
    dragBar:SetScript("OnUpdate", function()
        if not InCombatLockdown() then
            if UI.PositionClose then
                UI.PositionClose()
            end
            if BuffBlessUI and BuffBlessUI.positionCast then
                BuffBlessUI.positionCast()
            end
        end
    end)
end)
dragBar:SetScript("OnDragStop", FinishWindowMove)
dragBar:SetScript("OnMouseUp", FinishWindowMove)

main:SetScript("OnHide", function()
    main:StopMovingOrSizing()
    if InCombatLockdown() and castHost and castHost:IsShown() and not UI.closingSecure then
        -- Only secure code can take the cast buttons away in combat, so an ordinary close (Esc, the
        -- slash command, the HUD) would leave them floating: put the window back and say how.
        if NS.Print then
            NS.Print(L["In combat, close the window with its x or with the BuffBless key"])
        end
        AfterFrame(function()
            if InCombatLockdown() and castHost:IsShown() and not UI.closingSecure and not main:IsShown() then
                main:Show()
            end
        end)
        return
    end
    if not InCombatLockdown() then
        if UI.HideAllCastButtons then
            UI.HideAllCastButtons()
        end
        if castHost then
            castHost:Hide()
        end
    end
end)

tinsert(UISpecialFrames, "BuffBlessMainFrame")

local title = main:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", 12, -8)
title:SetTextColor(0.9, 0.88, 0.8)
title:SetText("BuffBless " .. ADDON_VERSION)

local titleLine = main:CreateTexture(nil, "ARTWORK")
titleLine:SetPoint("TOPLEFT", 1, -28)
titleLine:SetPoint("TOPRIGHT", -1, -28)
titleLine:SetHeight(1)
titleLine:SetTexture(unpack(COLOR_LINE))

local tabLine = main:CreateTexture(nil, "ARTWORK")
tabLine:SetPoint("TOPLEFT", 1, -56)
tabLine:SetPoint("TOPRIGHT", -1, -56)
tabLine:SetHeight(1)
tabLine:SetTexture(unpack(COLOR_LINE))

local pageHost = CreateFrame("Frame", nil, main)
pageHost:SetPoint("TOPLEFT", 12, -62)
pageHost:SetPoint("BOTTOMRIGHT", -12, 10)
pageHost:SetFrameLevel(main:GetFrameLevel() + 1)
pageHost:Hide()

castHost = CreateFrame("Frame", "BuffBlessCastHost", UIParent, "SecureHandlerStateTemplate")
castHost:SetPoint("CENTER")
castHost:SetWidth(1)
castHost:SetHeight(1)
castHost:SetFrameStrata("DIALOG")
castHost:EnableMouse(false)
castHost:Hide()

-- The window itself is an ordinary frame (opens and closes in combat like any other), but the
-- spell-casting buttons are secure and only secure code can show or hide them in combat. So the
-- close "x" and a key binding are secure buttons whose snippet toggles castHost; their PostClick
-- (ordinary code) then opens or closes the window to match.
local function MakeSecureToggle(name, parent, snippet)
    local ok, button = pcall(CreateFrame, "Button", name, parent, "SecureHandlerClickTemplate")
    if not ok or not button then
        return nil
    end
    button:RegisterForClicks("LeftButtonUp")
    if SecureHandlerSetFrameRef then
        pcall(SecureHandlerSetFrameRef, button, "host", castHost)
    end
    button:SetAttribute("_onclick", snippet)
    return button
end

local CLOSE_SNIPPET = [[ local host = self:GetFrameRef("host") or self:GetParent() host:Hide() ]]
local TOGGLE_SNIPPET = [[ local host = self:GetFrameRef("host") if host:IsShown() then host:Hide() else host:Show() end ]]

UI.secureClose = MakeSecureToggle("BuffBlessSecureClose", castHost, CLOSE_SNIPPET)
if UI.secureClose then
    local close = UI.secureClose
    close:SetWidth(22)
    close:SetHeight(20)
    close:SetFrameStrata("DIALOG")
    close:SetFrameLevel(120)
    close.font = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    close.font:SetPoint("CENTER")
    close.font:SetTextColor(unpack(COLOR_MUTED))
    close.font:SetText("x")
    close:SetScript("OnEnter", function()
        close.font:SetTextColor(1, 0.45, 0.35)
    end)
    close:SetScript("OnLeave", function()
        close.font:SetTextColor(unpack(COLOR_MUTED))
    end)
    close:HookScript("PostClick", function()
        UI.closingSecure = true
        main:Hide()
        UI.closingSecure = false
    end)
end

UI.secureToggle = MakeSecureToggle("BuffBlessToggleSecure", UIParent, TOGGLE_SNIPPET)
if UI.secureToggle then
    UI.secureToggle:HookScript("PostClick", function()
        if castHost:IsShown() then
            if UI.SelectTab then
                UI.SelectTab(UI.activeTab or 1, true)
            else
                main:Show()
            end
        else
            UI.closingSecure = true
            main:Hide()
            UI.closingSecure = false
        end
    end)
end

-- The secure "x" sits over the window's own: absolute coordinates, only outside combat.
function UI.PositionClose()
    if InCombatLockdown() or not UI.secureClose then
        return
    end
    local right, top = main:GetRight(), main:GetTop()
    if not right or not top then
        return
    end
    UI.secureClose:ClearAllPoints()
    UI.secureClose:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right - 6, top - 5)
end

local afterFrame
local afterFrameQueue = {}
AfterFrame = function(callback)
    afterFrameQueue[#afterFrameQueue + 1] = callback
    if not afterFrame then
        afterFrame = CreateFrame("Frame")
        afterFrame:Hide()
        afterFrame:SetScript("OnUpdate", function(self)
            self:Hide()
            local pending = afterFrameQueue
            afterFrameQueue = {}
            for _, fn in ipairs(pending) do
                fn()
            end
        end)
    end
    afterFrame:Show()
end

local function NewPage(width, height)
    local frame = CreateFrame("Frame", nil, pageHost)
    frame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 8, 0)
    frame:SetWidth(width or 640)
    frame:SetHeight(height or 424)
    frame:Hide()
    return frame
end

-- wired-exports-begin
NS.AddCloseButton = AddCloseButton
NS.AddRowHover = AddRowHover
NS.AfterFrame = AfterFrame
NS.ApplyBox = ApplyBox
NS.COLOR_ACCENT = COLOR_ACCENT
NS.COLOR_BUTTON_BORDER = COLOR_BUTTON_BORDER
NS.COLOR_GOLD = COLOR_GOLD
NS.COLOR_IDLE = COLOR_IDLE
NS.COLOR_LINE = COLOR_LINE
NS.COLOR_MUTED = COLOR_MUTED
NS.MakeButton = MakeButton
NS.MakeCell = MakeCell
NS.MakeTab = MakeTab
NS.NewPage = NewPage
NS.SetCellSelected = SetCellSelected
NS.SetClassColor = SetClassColor
NS.SetClassIcon = SetClassIcon
NS.ShowFrame = ShowFrame
NS.castHost = castHost
NS.main = main
NS.pageHost = pageHost
-- wired-exports-end
