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
UI.activeTab = 1 -- tab currently shown (1 Buffear, 2 Plan, 3 Raid, 4 Credits)


local castHost
local main = CreateFrame("Frame", "BuffBlessMainFrame", UIParent)
main:SetWidth(680)
main:SetHeight(540)
main:SetPoint("CENTER")
main:SetFrameStrata("DIALOG")
main:SetMovable(true)
main:EnableMouse(true)
main:SetClampedToScreen(true)
main:Hide()

local function AddCloseButton(frame)
    local button = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    button:SetPoint("TOPRIGHT", -2, -2)
    button:SetScale(0.8)
    button:SetFrameLevel(frame:GetFrameLevel() + 3)
    button:SetScript("OnClick", function()
        frame:Hide()
    end)
    frame.closeButton = button
    return button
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

main:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
main:SetBackdropColor(1, 1, 1, 1)

main.solidBg = main:CreateTexture(nil, "BACKGROUND")
main.solidBg:SetPoint("TOPLEFT", 12, -12)
main.solidBg:SetPoint("BOTTOMRIGHT", -12, 12)
main.solidBg:SetTexture(0.012, 0.012, 0.018, 1)

local mainHeader = main:CreateTexture(nil, "ARTWORK")
mainHeader:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
mainHeader:SetWidth(425)
mainHeader:SetHeight(64)
mainHeader:SetPoint("TOP", 0, 12)

-- Flat dark box with the tooltip border; shared by panels, cells and buttons.
local function ApplyBox(frame, tileSize, edgeSize, inset, bg, border)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = tileSize,
        edgeSize = edgeSize,
        insets = { left = inset, right = inset, top = inset, bottom = inset },
    })
    frame:SetBackdropColor(unpack(bg))
    frame:SetBackdropBorderColor(unpack(border))
end

local COLOR_GOLD = { 0.85, 0.65, 0.2, 1 }      -- selected / active border
local COLOR_IDLE = { 0.3, 0.3, 0.35, 1 }       -- unselected / inactive border
local COLOR_NAME_DEFAULT = { 0.95, 0.86, 0.6 } -- player name when its class has no color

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
    ApplyBox(cell, 8, 12, 2, { 0.05, 0.05, 0.07, 1 }, COLOR_IDLE)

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

local contentPanel = CreateFrame("Frame", nil, main)
contentPanel:SetPoint("TOPLEFT", 16, -88)
contentPanel:SetPoint("BOTTOMRIGHT", -16, 16)
contentPanel:SetFrameLevel(main:GetFrameLevel())
ApplyBox(contentPanel, 16, 12, 4, { 0, 0, 0, 0.5 }, { 0.15, 0.15, 0.18, 1 })

-- Solo se arrastra desde la barra de título, no desde las celdas.
local dragBar = CreateFrame("Frame", nil, main)
dragBar:SetPoint("TOPLEFT", 0, 0)
dragBar:SetPoint("TOPRIGHT", 0, 0)
dragBar:SetHeight(34)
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
    if BuffBlessUI then
        if BuffBlessUI.positionCast then
            AfterFrame(function()
                BuffBlessUI.positionCast()
            end)
        end
    end
end

dragBar:SetScript("OnDragStart", function()
    main:StartMoving()
    dragBar:SetScript("OnUpdate", function()
        if not InCombatLockdown() and BuffBlessUI and BuffBlessUI.positionCast then
            BuffBlessUI.positionCast()
        end
    end)
end)
dragBar:SetScript("OnDragStop", FinishWindowMove)
dragBar:SetScript("OnMouseUp", FinishWindowMove)

main:SetScript("OnHide", function()
    main:StopMovingOrSizing()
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

local title = main:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -2)
title:SetText("BuffBless " .. ADDON_VERSION)

local pageHost = CreateFrame("Frame", nil, main)
pageHost:SetPoint("TOPLEFT", 12, -96)
pageHost:SetPoint("BOTTOMRIGHT", -12, 16)
pageHost:SetFrameLevel(main:GetFrameLevel() + 1)
pageHost:Hide()

castHost = CreateFrame("Frame", "BuffBlessCastHost", UIParent, "SecureHandlerStateTemplate")
castHost:SetPoint("CENTER")
castHost:SetWidth(1)
castHost:SetHeight(1)
castHost:SetFrameStrata("DIALOG")
castHost:EnableMouse(false)
if RegisterStateDriver then
    RegisterStateDriver(castHost, "visibility", "[combat] hide; [nocombat] show")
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
NS.COLOR_GOLD = COLOR_GOLD
NS.COLOR_IDLE = COLOR_IDLE
NS.MakeCell = MakeCell
NS.NewPage = NewPage
NS.SetCellSelected = SetCellSelected
NS.SetClassColor = SetClassColor
NS.SetClassIcon = SetClassIcon
NS.ShowFrame = ShowFrame
NS.castHost = castHost
NS.main = main
NS.pageHost = pageHost
-- wired-exports-end
