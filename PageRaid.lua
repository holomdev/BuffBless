-- Raid tab: pending blessings and the paladins in the group.
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local BLESSINGS = NS.BLESSINGS
local BUFF_ORDER = NS.BUFF_ORDER
local BuildMissing = NS.BuildMissing
local CasterName = NS.CasterName
local GetScan = NS.GetScan
local NewPage = NS.NewPage
local PruneOthers = NS.PruneOthers
local SetClassColor = NS.SetClassColor
local SetClassIcon = NS.SetClassIcon
-- wired-imports-end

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

local function BuildRaidPage()
    local raid = NewPage()
    BuffBlessUI.raid = raid

    raid.header = raid:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    raid.header:SetPoint("TOPLEFT", 10, -4)
    raid.header:SetText(L["Real coverage · paladins without the addon are detected by their buffs."])

    raid.more = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.more:SetPoint("TOPRIGHT", -10, -4)
    raid.more:SetJustifyH("RIGHT")
    raid.more:SetText("")

    raid.colPlayer = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.colPlayer:SetPoint("TOPLEFT", 10, -28)
    raid.colPlayer:SetText(L["Player"])

    raid.colBuff = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.colBuff:SetPoint("TOPLEFT", 180, -28)
    raid.colBuff:SetText(L["Blessing"])

    raid.colReason = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.colReason:SetPoint("TOPLEFT", 310, -28)
    raid.colReason:SetText(L["Reason"])

    -- Both lists live in one scroll frame and rows are created on demand, so a
    -- 40-player raid is never truncated.
    raid.scroll = CreateFrame("ScrollFrame", nil, raid, "UIPanelScrollFrameTemplate")
    raid.scroll:SetPoint("TOPLEFT", 8, -42)
    raid.scroll:SetPoint("BOTTOMRIGHT", -30, 8)

    raid.content = CreateFrame("Frame", nil, raid.scroll)
    raid.content:SetWidth(596)
    raid.content:SetHeight(1)
    raid.scroll:SetScrollChild(raid.content)

    local PENDING_ROW_H = 26
    local PALADIN_ROW_H = 24

    raid.rows = {}
    local function GetPendingRow(index)
        local row = raid.rows[index]
        if row then
            return row
        end
        row = CreateFrame("Frame", nil, raid.content)
        row:SetPoint("TOPLEFT", 0, -(index - 1) * PENDING_ROW_H)
        row:SetWidth(596)
        row:SetHeight(24)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, (index % 2 == 0) and 0.03 or 0.055)

        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetWidth(18)
        row.classIcon:SetHeight(18)
        row.classIcon:SetPoint("LEFT", 6, 0)

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetPoint("LEFT", 28, 0)
        row.name:SetWidth(140)

        row.buffIcon = row:CreateTexture(nil, "ARTWORK")
        row.buffIcon:SetWidth(18)
        row.buffIcon:SetHeight(18)
        row.buffIcon:SetPoint("LEFT", 174, 0)

        row.buff = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.buff:SetPoint("LEFT", 196, 0)
        row.buff:SetWidth(96)

        row.reason = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.reason:SetPoint("LEFT", 304, 0)
        row.reason:SetWidth(280)

        raid.rows[index] = row
        return row
    end

    raid.paladinTitle = raid.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    raid.paladinTitle:SetText(L["Paladins detected"])

    raid.paladinMore = raid.content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.paladinMore:SetJustifyH("RIGHT")
    raid.paladinMore:SetText("")

    raid.paladinRows = {}
    local function GetPaladinRow(index)
        local row = raid.paladinRows[index]
        if row then
            return row
        end
        row = CreateFrame("Frame", nil, raid.content)
        row:SetWidth(596)
        row:SetHeight(22)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, 0.04)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 6, 0)
        row.text:SetWidth(580)
        row.text:SetJustifyH("LEFT")
        raid.paladinRows[index] = row
        return row
    end

    local function UpdateRaid()
        local missing = BuildMissing()
        if #missing == 0 then
            raid.header:SetText(L["Real coverage · nothing pending."])
            raid.more:SetText("")
        else
            raid.header:SetText(L["Real coverage · paladins without the addon are detected by their buffs."])
            raid.more:SetText(#missing == 1 and L["1 pending"] or string.format(L["%d pending"], #missing))
        end

        local pendingShown = math.max(#missing, 1) -- the "Nada pendiente" row counts as one
        for index = 1, pendingShown do
            local row = GetPendingRow(index)
            local entry = missing[index]
            row:Show()
            if entry then
                row.name:SetText(tostring(entry.player.name or "?"))
                SetClassColor(row.name, entry.player.fileName)
                SetClassIcon(row.classIcon, entry.player.fileName)

                row.buffIcon:SetTexture(BLESSINGS[entry.buffId].icon)
                row.buffIcon:Show()
                row.buff:SetText(BLESSINGS[entry.buffId].label)
                row.reason:SetText(tostring(entry.text or ""))
            else
                row.name:SetText(L["Nothing pending"])
                row.name:SetTextColor(0.6, 0.9, 0.6)
                row.classIcon:Hide()
                row.buffIcon:Hide()
                row.buff:SetText("")
                row.reason:SetText("")
            end
        end
        for index = pendingShown + 1, #raid.rows do
            raid.rows[index]:Hide()
        end

        local paladins = BuildPaladinRows()
        local titleY = -(pendingShown * PENDING_ROW_H) - 10
        raid.paladinTitle:ClearAllPoints()
        raid.paladinTitle:SetPoint("TOPLEFT", 2, titleY)
        raid.paladinMore:ClearAllPoints()
        raid.paladinMore:SetPoint("TOPRIGHT", 0, titleY)
        raid.paladinMore:SetText(string.format(L["%d in raid"], #paladins))

        for index = 1, #paladins do
            local row = GetPaladinRow(index)
            local paladin = paladins[index]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, titleY - 20 - (index - 1) * PALADIN_ROW_H)
            row:Show()
            local summary = FormatPaladinSummary(paladin)
            if paladin.isSelf then
                row.text:SetText(L["You"] .. " · " .. summary)
            else
                row.text:SetText(tostring(paladin.name) .. " · " .. summary)
            end
        end
        for index = #paladins + 1, #raid.paladinRows do
            raid.paladinRows[index]:Hide()
        end

        raid.content:SetHeight(math.max(1, -titleY + 20 + #paladins * PALADIN_ROW_H + 8))
    end
    BuffBlessUI.updateRaid = UpdateRaid

    raid:SetScript("OnShow", UpdateRaid)
    raid.elapsed = 0
    raid:SetScript("OnUpdate", function(_, elapsed)
        if not raid:IsShown() then
            return
        end
        raid.elapsed = raid.elapsed + elapsed
        if raid.elapsed >= 2 then
            raid.elapsed = 0
            UpdateRaid()
        end
    end)
end
NS.BuildRaidPage = BuildRaidPage
