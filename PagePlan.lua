-- Mi plan tab: pick a blessing per class, plus the per-player exceptions panel.
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local AddRowHover = NS.AddRowHover
local ApplyBox = NS.ApplyBox
local BLESSINGS = NS.BLESSINGS
local BUFF_ORDER = NS.BUFF_ORDER
local BroadcastPlan = NS.BroadcastPlan
local CLASS_ORDER = NS.CLASS_ORDER
local COLOR_GOLD = NS.COLOR_GOLD
local GetScan = NS.GetScan
local MakeCell = NS.MakeCell
local NewPage = NS.NewPage
local PLAN_LABELS = NS.PLAN_LABELS
local SetCellSelected = NS.SetCellSelected
local SetClassColor = NS.SetClassColor
local SetClassIcon = NS.SetClassIcon
-- wired-imports-end
local UI = NS.UI

local function BuildPlanPage()
    local plan = NewPage()
    BuffBlessUI.plan = plan

    plan.header = plan:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    plan.header:SetPoint("TOPLEFT", 10, -4)
    plan.header:SetText(L["Load what the raid leader asked for. One blessing per class."])

    plan.allLabel = plan:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    plan.allLabel:SetPoint("TOPLEFT", 10, -28)
    plan.allLabel:SetText(L["All classes:"])

    plan.allButtons = {}
    local UpdatePlan
    for index, id in ipairs(BUFF_ORDER) do
        local buffId = id
        local button = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
        button:SetWidth(82)
        button:SetHeight(22)
        button:SetPoint("TOPLEFT", 70 + (index - 1) * 86, -24)
        button:SetText(BLESSINGS[buffId].label)
        button:SetScript("OnClick", function()
            for _, class in ipairs(CLASS_ORDER) do
                BuffBlessCharDB.assign[class] = buffId
            end
            plan.lastAllId = buffId
            BroadcastPlan(true)
            UpdatePlan()
        end)
        plan.allButtons[buffId] = button
    end

    plan.colClass = plan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    plan.colClass:SetPoint("TOPLEFT", 8, -54)
    plan.colClass:SetText(L["Class"])

    plan.colChosen = plan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    plan.colChosen:SetPoint("TOPLEFT", 200, -54)
    plan.colChosen:SetText(L["Chosen"])

    local columnLabels = { L["Kings"], L["Might"], L["Wisd."], L["Sanc."] }
    plan.colHeaders = {}
    for slotIndex = 1, 4 do
        local header = plan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPLEFT", 396 + (slotIndex - 1) * 50, -54)
        header:SetWidth(50)
        header:SetJustifyH("CENTER")
        header:SetText(columnLabels[slotIndex])
        plan.colHeaders[slotIndex] = header
    end

    plan.rows = {}
    for index, class in ipairs(CLASS_ORDER) do
        local classToken = class
        local row = CreateFrame("Frame", nil, plan)
        row:SetPoint("TOPLEFT", 8, -74 - (index - 1) * 27)
        row:SetWidth(624)
        row:SetHeight(26)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.baseAlpha = (index % 2 == 0) and 0.03 or 0.055
        row.bg:SetTexture(1, 1, 1, row.baseAlpha)
        AddRowHover(row)

        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetWidth(20)
        row.classIcon:SetHeight(20)
        row.classIcon:SetPoint("LEFT", 6, 0)
        SetClassIcon(row.classIcon, class)

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetPoint("LEFT", 32, 0)
        row.name:SetWidth(160)
        row.name:SetText(PLAN_LABELS[class])
        SetClassColor(row.name, class)

        row.chosen = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.chosen:SetPoint("LEFT", 200, 0)
        row.chosen:SetWidth(160)
        row.chosen:SetText("")

        row.cells = {}
        for slotIndex, id in ipairs(BUFF_ORDER) do
            local buffId = id
            row.cells[buffId] = MakeCell(row, buffId, 28, 26, 20, 396 + (slotIndex - 1) * 50, function()
                if BuffBlessCharDB.assign[classToken] == buffId then
                    BuffBlessCharDB.assign[classToken] = nil
                else
                    BuffBlessCharDB.assign[classToken] = buffId
                end
                BroadcastPlan(true)
                UpdatePlan()
            end, PLAN_LABELS[classToken])
        end

        plan.rows[class] = row
    end

    plan.lastButton = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
    plan.lastButton:SetWidth(150)
    plan.lastButton:SetHeight(24)
    plan.lastButton:SetPoint("BOTTOMLEFT", 10, 8)
    plan.lastButton:SetText(L["Use last plan"])
    plan.lastButton:SetScript("OnClick", function()
        BuffBlessCharDB.assign = {}
        for class, value in pairs(BuffBlessCharDB.prevMine or {}) do
            BuffBlessCharDB.assign[class] = value
        end
        BroadcastPlan(true)
        UpdatePlan()
    end)

    plan.doneButton = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
    plan.doneButton:SetWidth(120)
    plan.doneButton:SetHeight(28)
    plan.doneButton:SetPoint("BOTTOMRIGHT", -10, 6)
    plan.doneButton:SetText(L["Done"])
    plan.doneButton:SetBackdropColor(0.2, 0.16, 0.06, 1)
    plan.doneButton:SetBackdropBorderColor(unpack(COLOR_GOLD))
    if plan.doneButton:GetFontString() then
        plan.doneButton:GetFontString():SetTextColor(0.95, 0.82, 0.45)
    end
    plan.doneButton:SetScript("OnClick", function()
        UI.SelectTab(1)
    end)

    local normalPanel = CreateFrame("Frame", nil, plan)
    normalPanel:SetAllPoints(plan)
    normalPanel:SetFrameLevel(plan:GetFrameLevel() + 5)
    ApplyBox(normalPanel, 16, 12, 4, { 0.05, 0.05, 0.06, 0.97 }, { 0.4, 0.35, 0.2, 1 })
    normalPanel:Hide()
    plan.normalPanel = normalPanel

    normalPanel.title = normalPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    normalPanel.title:SetPoint("TOPLEFT", 12, -10)
    normalPanel.title:SetText(L["Minor blessings (10 min)"])

    normalPanel.subtitle = normalPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    normalPanel.subtitle:SetPoint("TOPLEFT", 12, -32)
    normalPanel.subtitle:SetText(L["One exception per player. They apply after the greater ones; a greater one overrides the minor."])

    local normalScroll = CreateFrame("ScrollFrame", nil, normalPanel, "UIPanelScrollFrameTemplate")
    normalScroll:SetPoint("TOPLEFT", 8, -54)
    normalScroll:SetPoint("BOTTOMRIGHT", -30, 44)

    local normalContent = CreateFrame("Frame", nil, normalScroll)
    normalContent:SetWidth(580)
    normalContent:SetHeight(1)
    normalScroll:SetScrollChild(normalContent)

    normalPanel.rows = {}
    local UpdateNormalPanel
    for index = 1, (MAX_RAID_MEMBERS or 40) do
        local row = CreateFrame("Frame", nil, normalContent)
        row:SetPoint("TOPLEFT", 0, -(index - 1) * 28)
        row:SetWidth(580)
        row:SetHeight(26)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, (index % 2 == 0) and 0.03 or 0.055)

        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetWidth(18)
        row.classIcon:SetHeight(18)
        row.classIcon:SetPoint("LEFT", 6, 0)

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetPoint("LEFT", 28, 0)
        row.name:SetWidth(240)

        row.cells = {}
        for slotIndex, id in ipairs(BUFF_ORDER) do
            local buffId = id
            row.cells[buffId] = MakeCell(row, buffId, 24, 24, 18, 380 + (slotIndex - 1) * 32, function()
                local playerName = row.playerName
                if not playerName then
                    return
                end
                if BuffBlessCharDB.normal[playerName] == buffId then
                    BuffBlessCharDB.normal[playerName] = nil
                else
                    BuffBlessCharDB.normal[playerName] = buffId
                end
                BroadcastPlan(true)
                UpdateNormalPanel()
            end, L["Minor blessing, 10 min"])
        end

        normalPanel.rows[index] = row
    end

    UpdateNormalPanel = function()
        local roster = GetScan().roster
        normalContent:SetHeight(math.max(1, #roster * 28))

        for index, row in ipairs(normalPanel.rows) do
            local player = roster[index]
            if player then
                row:Show()
                row.playerName = player.name
                row.name:SetText(player.name)
                SetClassIcon(row.classIcon, player.fileName)
                SetClassColor(row.name, player.fileName)

                local selectedId = BuffBlessCharDB.normal[player.name]
                for _, id in ipairs(BUFF_ORDER) do
                    local cell = row.cells[id]
                    local selected = (selectedId == id)
                    SetCellSelected(cell, selected)
                end
            else
                row.playerName = nil
                row:Hide()
            end
        end
    end
    normalPanel.Update = UpdateNormalPanel

    normalPanel.backButton = CreateFrame("Button", nil, normalPanel, "OptionsButtonTemplate")
    normalPanel.backButton:SetWidth(100)
    normalPanel.backButton:SetHeight(24)
    normalPanel.backButton:SetPoint("BOTTOMRIGHT", -10, 8)
    normalPanel.backButton:SetText(L["Back"])
    normalPanel.backButton:SetScript("OnClick", function()
        normalPanel:Hide()
    end)

    normalPanel.clearButton = CreateFrame("Button", nil, normalPanel, "OptionsButtonTemplate")
    normalPanel.clearButton:SetWidth(100)
    normalPanel.clearButton:SetHeight(24)
    normalPanel.clearButton:SetPoint("BOTTOMLEFT", 10, 8)
    normalPanel.clearButton:SetText(L["Clear"])
    normalPanel.clearButton:SetScript("OnClick", function()
        BuffBlessCharDB.normal = {}
        BroadcastPlan(true)
        UpdateNormalPanel()
    end)

    plan.normalButton = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
    plan.normalButton:SetWidth(120)
    plan.normalButton:SetHeight(24)
    plan.normalButton:SetPoint("BOTTOM", 0, 8)
    plan.normalButton:SetText(L["Exceptions"])
    plan.normalButton:SetScript("OnClick", function()
        normalPanel:Show()
        UpdateNormalPanel()
    end)

    UpdatePlan = function()
        local scan = GetScan()
        local present = {}
        for _, player in ipairs(scan.roster or {}) do
            if player.fileName then
                present[player.fileName] = true
            end
        end

        for _, class in ipairs(CLASS_ORDER) do
            local selectedId = BuffBlessCharDB.assign[class]
            local row = plan.rows[class]
            local hasPlayers = present[class]
            row:SetAlpha(hasPlayers and 1 or 0.45)
            row.bg:SetTexture(1, 1, 1, selectedId and 0.09 or row.baseAlpha)
            row.chosen:SetText(selectedId and BLESSINGS[selectedId].label or "-")
            if selectedId then
                row.chosen:SetTextColor(0.95, 0.82, 0.45)
            else
                row.chosen:SetTextColor(0.55, 0.55, 0.55)
            end
            for _, id in ipairs(BUFF_ORDER) do
                local cell = row.cells[id]
                local selected = (selectedId == id)
                SetCellSelected(cell, selected)
            end
        end

        for _, id in ipairs(BUFF_ORDER) do
            local button = plan.allButtons[id]
            local isLast = (plan.lastAllId == id)
            button:SetBackdropBorderColor(isLast and 0.85 or 0.3, isLast and 0.65 or 0.3, isLast and 0.2 or 0.35, 1)
            local font = button:GetFontString()
            if font then
                if isLast then
                    font:SetTextColor(0.95, 0.82, 0.45)
                else
                    font:SetTextColor(0.95, 0.85, 0.6)
                end
            end
        end
    end
    BuffBlessUI.updatePlan = UpdatePlan

    plan:SetScript("OnShow", function()
        if not plan.session then
            BuffBlessCharDB.prevMine = {}
            for class, value in pairs(BuffBlessCharDB.assign) do
                BuffBlessCharDB.prevMine[class] = value
            end
            plan.session = true
        end
        UpdatePlan()
    end)
    plan:SetScript("OnHide", function()
        plan.session = false
        normalPanel:Hide()
    end)
end
NS.BuildPlanPage = BuildPlanPage
