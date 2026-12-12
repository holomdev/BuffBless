-- Wires the window together: builds the tabs, tab switching, tab buttons.
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local AddCloseButton = NS.AddCloseButton
local Print = NS.Print
local MakeTab = NS.MakeTab
local ShowFrame = NS.ShowFrame
local UpdateHUD = NS.UpdateHUD
local castHost = NS.castHost
local main = NS.main
local pageHost = NS.pageHost
-- wired-imports-end
local UI = NS.UI

local function BuildNewUI()
    BuffBlessUI = {}
    NS.BuildPartPage()
    NS.BuildPlanPage()
    NS.BuildCreditsPage()
end

local tabButtons = {}

-- Run a start-up step so that a failure can't abort the rest of the file (the
-- tab buttons and BuffBlessLoaded below). On failure the error is kept for the
-- HUD and the commands to show, handed to the client's error handler (so it
-- shows with file and line like any Lua error), and announced in chat.
local function Guarded(label, fn)
    local failure
    local ok = xpcall(fn, function(err)
        failure = tostring(err) -- only record here: nothing in this handler may throw
        return err
    end)
    if not ok then
        BuffBlessUIError = label .. ": " .. failure
        -- Hand it to the client's handler only now that xpcall has returned. Called from
        -- inside the xpcall message handler, Blizzard_DebugTools itself fails (no stack
        -- or locals to format) and that failure replaced the real error.
        local report = geterrorhandler and geterrorhandler()
        if report then
            pcall(report, failure)
        end
        Print("|cffff5555BuffBless could not build its window|r (" .. BuffBlessUIError .. "). "
            .. "Window commands are disabled; please report it at github.com/holomdev/BuffBless/issues")
    end
    return ok
end

if Guarded("UI", BuildNewUI) then
    Guarded("HUD", UpdateHUD)
end

UI.HideAllCastButtons = function()
    if InCombatLockdown() then
        return
    end
    if BuffBlessUI and BuffBlessUI.part and BuffBlessUI.part.cast then
        BuffBlessUI.part.cast:Hide()
    end
    if BuffBlessUI and BuffBlessUI.hideCellButtons then
        BuffBlessUI.hideCellButtons()
    end
end

UI.SelectTab = function(index, showMain)
    if not BuffBlessUI or not BuffBlessUI.part or not BuffBlessUI.plan or not BuffBlessUI.credits then
        -- A half-built window is worse than none: say why instead of showing it.
        Print("The window is not available" .. (BuffBlessUIError and (": " .. BuffBlessUIError) or "."))
        return
    end
    if InCombatLockdown() and index ~= 1 and UI.activeTab == 1 and castHost:IsShown() then
        -- The cast buttons stay over the Buffear page in combat, so the other tabs would sit under them.
        Print(L["In combat the window stays on Buffear"])
        return
    end
    UI.activeTab = index
    if showMain then
        main:Show()
    end
    UI.HideAllCastButtons()
    if not InCombatLockdown() then
        castHost:Show()
    end
    if UI.PositionClose then
        UI.PositionClose()
    end
    pageHost:Show()
    ShowFrame(BuffBlessUI.part, index == 1)
    ShowFrame(BuffBlessUI.plan, index == 2)
    ShowFrame(BuffBlessUI.credits, index == 3)

    if index == 1 then
        main:SetHeight((BuffBlessUI.part.pageHeight or 424) + UI.CHROME)
        if BuffBlessUI.positionCast then
            BuffBlessUI.positionCast()
        end
    else
        main:SetHeight(424 + UI.CHROME)
    end

    if index == 1 and BuffBlessUI.updatePart then
        BuffBlessUI.updatePart()
    elseif index == 2 and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
    end

    for i, tab in ipairs(tabButtons) do
        local selected = (i == index)
        tab.button:SetSelected(selected)
    end
end

main:SetScript("OnShow", function()
    if not InCombatLockdown() and castHost then
        castHost:Show()
        NS.AfterFrame(function()
            if UI.PositionClose then
                UI.PositionClose()
            end
        end)
    end
    if not BuffBlessUI then
        return
    end
    if UI.activeTab == 1 and BuffBlessUI.updatePart then
        BuffBlessUI.updatePart()
    elseif UI.activeTab == 2 and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
    end
end)

AddCloseButton(main)
if main.closeButton then
    main.closeButton:SetPoint("TOPRIGHT", -6, -5)
end

local mainTabs = {
    { L["Buff"], function() UI.SelectTab(1) end, 84 },
    { L["My plan"], function() UI.SelectTab(2) end, 84 },
    { L["Credits"], function() UI.SelectTab(3) end, 84 },
}

local tabX = 10
for index, tab in ipairs(mainTabs) do
    local action = tab[2]
    local width = tab[3]

    local button = MakeTab(main, tab[1], width)
    button:SetPoint("TOPLEFT", tabX, -30)
    button:SetFrameLevel(main:GetFrameLevel() + 2)
    button:SetSelected(index == 1)

    if action then
        button:SetScript("OnClick", action)
    end

    tabButtons[#tabButtons + 1] = { button = button }
    tabX = tabX + width + 2
end

UI.SelectTab(1)

BuffBlessLoaded = true
