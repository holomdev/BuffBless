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
local COLOR_BUTTON_BORDER = NS.COLOR_BUTTON_BORDER
local COLOR_GOLD = NS.COLOR_GOLD
local CasterName = NS.CasterName
local GetScan = NS.GetScan
local MakeButton = NS.MakeButton
local MakeCell = NS.MakeCell
local NewPage = NS.NewPage
local PLAN_LABELS = NS.PLAN_LABELS
local PruneOthers = NS.PruneOthers
local SetCellSelected = NS.SetCellSelected
local SetClassColor = NS.SetClassColor
local SetClassIcon = NS.SetClassIcon
-- wired-imports-end
local UI = NS.UI

local function FormatBuffCounts(counts)
    local parts = {}
    for _, id in ipairs(BUFF_ORDER) do
        local n = counts and counts[id] or 0
        if n > 0 then
            parts[#parts + 1] = BLESSINGS[id].label .. " " .. n
        end
    end
    return table.concat(parts, " · ")
end

-- The paladins in the group: you, those who share their plan through the addon, and
-- those only seen through the blessings they cast.
local function BuildPaladinRows()
    PruneOthers()
    local scan = GetScan()
    local selfName = UnitName("player") or L["You"]
    local rows = {}
    local byName = {}

    for _, player in ipairs(scan.roster or {}) do
        if player.fileName == "PALADIN" then
            local row = {
                name = player.name,
                unit = player.unit,
                isSelf = (player.name == selfName),
                castCounts = {},
                assign = nil,
                hasAddon = false,
            }
            if row.isSelf then
                row.assign = BuffBlessCharDB.assign or {}
            else
                local other = BuffBlessOthers[player.name]
                if other then
                    row.assign = other.assign or {}
                    row.hasAddon = true
                end
            end
            rows[#rows + 1] = row
            byName[player.name] = row
        end
    end

    for _, player in ipairs(scan.roster or {}) do
        local buffs = scan.byName[player.name] or {}
        for id, data in pairs(buffs) do
            local casterName = data.caster and CasterName(data.caster)
            local casterRow = casterName and byName[casterName]
            if casterRow then
                casterRow.castCounts[id] = (casterRow.castCounts[id] or 0) + 1
            end
        end
    end

    table.sort(rows, function(a, b)
        if a.isSelf ~= b.isSelf then
            return a.isSelf
        end
        return tostring(a.name) < tostring(b.name)
    end)

    return rows
end

local function FormatPaladinSummary(row)
    if row.isSelf then
        local counts = {}
        for _, id in pairs(row.assign or {}) do
            counts[id] = (counts[id] or 0) + 1
        end
        local text = FormatBuffCounts(counts)
        return text ~= "" and string.format(L["Plan: %s"], text) or L["No plan"]
    end

    if row.hasAddon then
        local counts = {}
        for _, id in pairs(row.assign or {}) do
            counts[id] = (counts[id] or 0) + 1
        end
        local text = FormatBuffCounts(counts)
        return text ~= "" and string.format(L["Addon: %s"], text) or L["Addon · no assignments"]
    end

    local text = FormatBuffCounts(row.castCounts)
    return text ~= "" and string.format(L["No addon · %s"], text) or L["No addon · no buffs seen"]
end

local CLASS_RANK = {}
for index, class in ipairs(CLASS_ORDER) do
    CLASS_RANK[class] = index
end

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
        local button = MakeButton(plan, BLESSINGS[buffId].label, 82, 22)
        button:SetPoint("TOPLEFT", 78 + (index - 1) * 86, -24)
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

    -- One column per blessing, headed by its full name, with the icon cell centered under it.
    local COLUMN_LEFT, COLUMN_WIDTH = 250, 92
    plan.colHeaders = {}
    for slotIndex, id in ipairs(BUFF_ORDER) do
        local header = plan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPLEFT", 8 + COLUMN_LEFT + (slotIndex - 1) * COLUMN_WIDTH, -54)
        header:SetWidth(COLUMN_WIDTH)
        header:SetJustifyH("CENTER")
        header:SetText(BLESSINGS[id].label)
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
        row.name:SetWidth(200)
        row.name:SetText(PLAN_LABELS[class])
        SetClassColor(row.name, class)

        row.cells = {}
        for slotIndex, id in ipairs(BUFF_ORDER) do
            local buffId = id
            row.cells[buffId] = MakeCell(row, buffId, 28, 26, 20, COLUMN_LEFT + (slotIndex - 1) * COLUMN_WIDTH + (COLUMN_WIDTH - 28) / 2, function()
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

    plan.lastButton = MakeButton(plan, L["Use last plan"], 130, 24)
    plan.lastButton:SetPoint("BOTTOMLEFT", 10, 8)
    plan.lastButton:SetScript("OnClick", function()
        BuffBlessCharDB.assign = {}
        for class, value in pairs(BuffBlessCharDB.prevMine or {}) do
            BuffBlessCharDB.assign[class] = value
        end
        BroadcastPlan(true)
        UpdatePlan()
    end)

    plan.doneButton = MakeButton(plan, L["Go to Buffear"], 130, 26, true)
    plan.doneButton:SetPoint("BOTTOMRIGHT", -10, 7)
    plan.doneButton:SetScript("OnClick", function()
        UI.SelectTab(1)
    end)

    local normalPanel = CreateFrame("Frame", nil, plan)
    normalPanel:SetAllPoints(plan)
    normalPanel:SetFrameLevel(plan:GetFrameLevel() + 5)
    ApplyBox(normalPanel, { 0.063, 0.063, 0.082, 0.98 }, { 0.23, 0.23, 0.28, 1 })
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

    normalPanel.backButton = MakeButton(normalPanel, L["Back"], 100, 24)
    normalPanel.backButton:SetPoint("BOTTOMRIGHT", -10, 8)
    normalPanel.backButton:SetScript("OnClick", function()
        normalPanel:Hide()
    end)

    normalPanel.clearButton = MakeButton(normalPanel, L["Clear"], 100, 24)
    normalPanel.clearButton:SetPoint("BOTTOMLEFT", 10, 8)
    normalPanel.clearButton:SetScript("OnClick", function()
        BuffBlessCharDB.normal = {}
        BroadcastPlan(true)
        UpdateNormalPanel()
    end)

    -- Paladins in the group: who else is buffing and what each one covers.
    local paladinPanel = CreateFrame("Frame", nil, plan)
    paladinPanel:SetAllPoints(plan)
    paladinPanel:SetFrameLevel(plan:GetFrameLevel() + 5)
    ApplyBox(paladinPanel, { 0.063, 0.063, 0.082, 0.98 }, { 0.23, 0.23, 0.28, 1 })
    paladinPanel:Hide()
    plan.paladinPanel = paladinPanel

    paladinPanel.title = paladinPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    paladinPanel.title:SetPoint("TOPLEFT", 12, -10)
    paladinPanel.title:SetText(L["Paladins in the group"])

    paladinPanel.subtitle = paladinPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    paladinPanel.subtitle:SetPoint("TOPLEFT", 12, -32)
    paladinPanel.subtitle:SetWidth(600)
    paladinPanel.subtitle:SetJustifyH("LEFT")
    paladinPanel.subtitle:SetText(L["Paladins with the addon share their plan; the others are guessed from the blessings they cast."])

    paladinPanel.empty = paladinPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    paladinPanel.empty:SetPoint("TOPLEFT", 12, -64)
    paladinPanel.empty:SetText(L["No paladins in the group"])

    paladinPanel.rows = {}
    local function GetPaladinRow(index)
        local row = paladinPanel.rows[index]
        if row then
            return row
        end
        row = CreateFrame("Frame", nil, paladinPanel)
        row:SetPoint("TOPLEFT", 8, -60 - (index - 1) * 26)
        row:SetWidth(610)
        row:SetHeight(24)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, (index % 2 == 0) and 0.03 or 0.055)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetWidth(594)
        row.text:SetJustifyH("LEFT")
        paladinPanel.rows[index] = row
        return row
    end

    local function UpdatePaladinPanel()
        local paladins = BuildPaladinRows()
        for index, paladin in ipairs(paladins) do
            local row = GetPaladinRow(index)
            row:Show()
            local summary = FormatPaladinSummary(paladin)
            if paladin.isSelf then
                row.text:SetText(L["You"] .. " · " .. summary)
            else
                row.text:SetText(tostring(paladin.name) .. " · " .. summary)
            end
        end
        for index = #paladins + 1, #paladinPanel.rows do
            paladinPanel.rows[index]:Hide()
        end
        if #paladins == 0 then
            paladinPanel.empty:Show()
        else
            paladinPanel.empty:Hide()
        end
    end
    paladinPanel.Update = UpdatePaladinPanel
    paladinPanel.elapsed = 0
    paladinPanel:SetScript("OnShow", UpdatePaladinPanel)
    paladinPanel:SetScript("OnUpdate", function(_, elapsed)
        paladinPanel.elapsed = paladinPanel.elapsed + elapsed
        if paladinPanel.elapsed >= 2 then
            paladinPanel.elapsed = 0
            UpdatePaladinPanel()
        end
    end)

    paladinPanel.backButton = MakeButton(paladinPanel, L["Back"], 100, 24)
    paladinPanel.backButton:SetPoint("BOTTOMRIGHT", -10, 8)
    paladinPanel.backButton:SetScript("OnClick", function()
        paladinPanel:Hide()
    end)

    plan.ShowPaladins = function()
        paladinPanel:Show()
        UpdatePaladinPanel()
    end

    plan.paladinButton = MakeButton(plan, L["Paladins"], 100, 24)
    plan.paladinButton:SetPoint("BOTTOMLEFT", 252, 8)
    plan.paladinButton:SetScript("OnClick", plan.ShowPaladins)

    plan.normalButton = MakeButton(plan, L["Exceptions"], 100, 24)
    plan.normalButton:SetPoint("BOTTOMLEFT", 146, 8)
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

        local counts = {}
        for _, player in ipairs(scan.roster or {}) do
            if player.fileName then
                counts[player.fileName] = (counts[player.fileName] or 0) + 1
            end
        end

        -- Classes that are in the group come first (the rest stay available, dimmed, at the end).
        local order = {}
        for index, class in ipairs(CLASS_ORDER) do
            order[index] = class
        end
        table.sort(order, function(a, b)
            local pa, pb = present[a] and true or false, present[b] and true or false
            if pa ~= pb then
                return pa
            end
            return CLASS_RANK[a] < CLASS_RANK[b]
        end)

        for position, class in ipairs(order) do
            local selectedId = BuffBlessCharDB.assign[class]
            local row = plan.rows[class]
            local hasPlayers = present[class]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 8, -74 - (position - 1) * 27)
            row.baseAlpha = (position % 2 == 0) and 0.03 or 0.055
            row:SetAlpha(hasPlayers and 1 or 0.45)
            row.bg:SetTexture(1, 1, 1, selectedId and 0.09 or row.baseAlpha)
            if counts[class] then
                row.name:SetText(string.format("%s · %d", PLAN_LABELS[class], counts[class]))
            else
                row.name:SetText(PLAN_LABELS[class])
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
            button.borderColor = isLast and COLOR_GOLD or COLOR_BUTTON_BORDER
            button:SetBackdropBorderColor(unpack(button.borderColor))
            local font = button:GetFontString()
            if font then
                if isLast then
                    font:SetTextColor(0.95, 0.82, 0.45)
                else
                    font:SetTextColor(1, 1, 1)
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
        paladinPanel:Hide()
    end)
end
NS.BuildPlanPage = BuildPlanPage
