-- HUD and minimap button.
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local ADDON_NAME = NS.ADDON_NAME
local AfterFrame = NS.AfterFrame
local COLOR_IDLE = NS.COLOR_IDLE
local EnsureDB = NS.EnsureDB
local FormatTime = NS.FormatTime
local IsPlayerPaladin = NS.IsPlayerPaladin
local castHost = NS.castHost
local main = NS.main
-- wired-imports-end
local UI = NS.UI

local hud = CreateFrame("Frame", "BuffBlessHud", UIParent)
hud:SetWidth(196)
hud:SetHeight(24)
hud:SetFrameStrata("MEDIUM")
hud:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
})
hud:SetBackdropColor(0.02, 0.02, 0.03, 0.92)
hud:SetBackdropBorderColor(0.42, 0.36, 0.20, 1)
hud:SetMovable(true)
hud:SetClampedToScreen(true)
hud:Hide()

local function SetHudShown(shown)
    EnsureDB()
    BuffBlessCharDB.hud.shown = shown and true or false
    if shown then
        hud:Show()
    else
        hud:Hide()
    end
end

local OpenMyPart

hud.button = CreateFrame("Button", nil, hud)
hud.button:SetAllPoints(hud)
hud.button:SetFrameLevel(hud:GetFrameLevel() + 1)
hud.button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

hud.text = hud:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
hud.text:SetPoint("LEFT", 10, 0)
hud.text:SetWidth(155)
hud.text:SetJustifyH("LEFT")
hud.text:SetText("Buffs")

hud.close = CreateFrame("Button", nil, hud, "UIPanelCloseButton")
hud.close:SetScale(0.55)
hud.close:SetPoint("TOPRIGHT", -2, 0)
hud.close:SetFrameLevel(hud:GetFrameLevel() + 3)
hud.close:SetScript("OnClick", function()
    SetHudShown(false)
end)

hud.button:SetScript("OnClick", function(_, mouseButton)
    if hud.justMoved then
        hud.justMoved = false
        return
    end
    if mouseButton == "RightButton" then
        SetHudShown(false)
    elseif main:IsShown() then
        main:Hide()
    else
        OpenMyPart()
    end
end)

hud.button:RegisterForDrag("LeftButton")

hud.button:SetScript("OnDragStart", function()
    hud:StartMoving()
end)

hud.button:SetScript("OnDragStop", function()
    hud:StopMovingOrSizing()
    hud.justMoved = true
    AfterFrame(function()
        hud.justMoved = false
    end)
    local point, _, _, x, y = hud:GetPoint(1)
    if point then
        BuffBlessCharDB.hud.point = point
        BuffBlessCharDB.hud.x = x
        BuffBlessCharDB.hud.y = y
    end
end)

hud.button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("BuffBless")
    GameTooltip:AddLine(L["Click: open Buff"], 0.9, 0.85, 0.7)
    GameTooltip:AddLine(L["Right click: hide"], 0.8, 0.8, 0.75)
    GameTooltip:AddLine(L["Drag: move"], 0.8, 0.8, 0.75)
    GameTooltip:Show()
end)
hud.button:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

OpenMyPart = function()
    UI.SelectTab(1, true)
end

local function UpdateHUD()
    if BuffBlessUIError then
        hud.text:SetText(L["Buffs · error"])
        hud.text:SetTextColor(0.95, 0.55, 0.5)
        hud:SetBackdropBorderColor(0.55, 0.2, 0.2, 1)
        return
    end
    if not IsPlayerPaladin() then
        hud.text:SetText(L["Buffs · view only"])
        hud.text:SetTextColor(0.7, 0.7, 0.65)
        hud:SetBackdropBorderColor(unpack(COLOR_IDLE))
        return
    end
    if not BuffBlessUI or not BuffBlessUI.getTasks then
        hud.text:SetText("Buffs")
        hud.text:SetTextColor(0.7, 0.7, 0.65)
        hud:SetBackdropBorderColor(unpack(COLOR_IDLE))
        return
    end

    local tasks = BuffBlessUI.getTasks()
    local actionable = {}
    local covered = 0
    local missingPlayers = 0
    local nextExpiry = 0
    for _, task in ipairs(tasks) do
        if task.covered then
            covered = covered + 1
            if task.minExpiry > 0 and (nextExpiry == 0 or task.minExpiry < nextExpiry) then
                nextExpiry = task.minExpiry
            end
        else
            actionable[#actionable + 1] = task
            missingPlayers = missingPlayers + (task.missing or 0)
        end
    end

    if InCombatLockdown() then
        hud.text:SetText("Buffs")
        hud.text:SetTextColor(0.8, 0.8, 0.75)
        hud:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
        return
    end

    if #actionable > 0 then
        hud.text:SetText(string.format(L["Buffs · %d missing"], missingPlayers > 0 and missingPlayers or #actionable))
        hud.text:SetTextColor(1, 0.55, 0.45)
        hud:SetBackdropBorderColor(0.7, 0.25, 0.22, 1)
        return
    end

    if covered > 0 then
        local remaining = nextExpiry > 0 and (nextExpiry - GetTime()) or 9999
        if nextExpiry > 0 and remaining <= 300 then
            hud.text:SetText("Buffs · " .. FormatTime(nextExpiry))
            hud.text:SetTextColor(0.95, 0.75, 0.35)
            hud:SetBackdropBorderColor(0.65, 0.5, 0.2, 1)
        else
            hud.text:SetText("Buffs · OK")
            hud.text:SetTextColor(0.62, 0.88, 0.62)
            hud:SetBackdropBorderColor(0.25, 0.5, 0.28, 1)
        end
        return
    end

    hud.text:SetText(L["Buffs · no plan"])
    hud.text:SetTextColor(0.75, 0.75, 0.7)
    hud:SetBackdropBorderColor(unpack(COLOR_IDLE))
end

hud:SetScript("OnShow", function()
    UpdateHUD()
end)

local hudElapsed = 0
hud:SetScript("OnUpdate", function(_, elapsed)
    hudElapsed = hudElapsed + elapsed
    if hudElapsed >= 1 then
        hudElapsed = 0
        UpdateHUD()
    end
end)

local function ApplyHudPosition()
    EnsureDB()
    local data = BuffBlessCharDB.hud
    hud:ClearAllPoints()
    hud:SetPoint(data.point or "TOPLEFT", UIParent, data.point or "TOPLEFT", data.x or 20, data.y or -200)
end

local UpdateMinimapButton

local hudEvents = CreateFrame("Frame")
hudEvents:RegisterEvent("ADDON_LOADED")
hudEvents:RegisterEvent("PLAYER_LOGIN")
hudEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
hudEvents:SetScript("OnEvent", function(_, event, arg1)
    if (event == "ADDON_LOADED" and arg1 == ADDON_NAME) or event == "PLAYER_LOGIN" then
        NS.MarkVariablesLoaded() -- the client has assigned the saved variables by now
        EnsureDB()
        ApplyHudPosition()
        if BuffBlessCharDB.hud.shown ~= false then
            hud:Show()
        else
            hud:Hide()
        end
        UpdateMinimapButton()
        local win = BuffBlessCharDB.window
        if win and win.point then
            main:ClearAllPoints()
            main:SetPoint(win.point, UIParent, win.point, win.x or 0, win.y or 0)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if not main:IsShown() then
            UI.HideAllCastButtons()
            if castHost then
                castHost:Hide()
            end
        elseif castHost and not castHost:IsShown() then
            castHost:Show() -- the window was opened during the fight: bring its cast buttons up now
        end
    end
end)

local minimapButton
UpdateMinimapButton = function()
    if not minimapButton then
        return
    end
    local angle = BuffBlessCharDB.minimapAngle or math.rad(220)
    local radius = 80
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

if Minimap then
    minimapButton = CreateFrame("Button", "BuffBlessMinimapButton", Minimap)
    minimapButton:SetWidth(32)
    minimapButton:SetHeight(32)
    minimapButton:SetFrameStrata("MEDIUM")
    minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimapButton:RegisterForDrag("LeftButton")

    local border = minimapButton:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(54)
    border:SetHeight(54)
    border:SetPoint("TOPLEFT", 0, 0)

    local icon = minimapButton:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\Spell_Holy_GreaterBlessingofKings")
    icon:SetPoint("TOPLEFT", 5, -5)
    icon:SetPoint("BOTTOMRIGHT", -5, 5)

    minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    minimapButton:SetScript("OnDragStart", function(self)
        self.justMoved = false
        self:SetScript("OnUpdate", function()
            self.justMoved = true
            local mx, my = Minimap:GetCenter()
            if not mx then
                return
            end
            local scale = UIParent:GetEffectiveScale()
            local px, py = GetCursorPosition()
            local angle = math.atan2((py / scale) - my, (px / scale) - mx)
            BuffBlessCharDB.minimapAngle = angle
            UpdateMinimapButton()
        end)
    end)
    minimapButton:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        AfterFrame(function()
            if minimapButton then
                minimapButton.justMoved = false
            end
        end)
    end)

    minimapButton:SetScript("OnClick", function(self, mouseButton)
        if self.justMoved then
            self.justMoved = false
            return
        end
        if mouseButton == "RightButton" then
            SetHudShown(not hud:IsShown())
        else
            OpenMyPart()
        end
    end)

    minimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("BuffBless")
        GameTooltip:AddLine(L["Click: open Buff"], 0.9, 0.85, 0.7)
        GameTooltip:AddLine(L["Right click: show/hide HUD"], 0.8, 0.8, 0.75)
        GameTooltip:AddLine(L["Drag: move the icon"], 0.8, 0.8, 0.75)
        GameTooltip:Show()
    end)
    minimapButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- wired-exports-begin
NS.UpdateHUD = UpdateHUD
NS.hud = hud
-- wired-exports-end
