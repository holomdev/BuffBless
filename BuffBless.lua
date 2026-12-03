local ADDON_NAME = "BuffBless"
local ADDON_VERSION = "0.2.3"

local MAX_ROWS = 40
local ROW_HEIGHT = 28
local BUFF_ORDER = { 3, 2, 1, 4 } -- Reyes, Poder, Sabiduria, Santuario

local BLESSINGS = {
    [1] = { key = "WISDOM", label = "Sabiduria", short = "Sab.", spells = { 19742, 25894 } },
    [2] = { key = "MIGHT", label = "Poder", short = "Poder", spells = { 19740, 25782 } },
    [3] = { key = "KINGS", label = "Reyes", short = "Reyes", spells = { 20217, 25898 } },
    [4] = { key = "SANCTUARY", label = "Santuario", short = "Sant.", spells = { 20911, 25899 } },
}

BuffBlessDB = BuffBlessDB or {}
BuffBlessDB.version = BuffBlessDB.version or 1
if BuffBlessDB.solidBackground == nil then
    BuffBlessDB.solidBackground = true
end

local spellNameToBuff = {}

for id, data in pairs(BLESSINGS) do
    local greaterName, _, greaterIcon = GetSpellInfo(data.spells[2])
    data.icon = greaterIcon or "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings"

    for index, spellID in ipairs(data.spells) do
        local name = GetSpellInfo(spellID)
        if name then
            spellNameToBuff[name] = { id = id, greater = (index == 2) }
        end
    end
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99BuffBless|r " .. tostring(msg))
end

local function FormatTime(expiration)
    if not expiration or expiration == 0 then
        return "inf"
    end

    local left = expiration - GetTime()
    if left <= 0 then
        return "0:00"
    end

    local minutes = math.floor(left / 60)
    local seconds = math.floor(left % 60)
    return string.format("%d:%02d", minutes, seconds)
end

local function GetRoster()
    local roster = {}
    local numRaid = GetNumRaidMembers()
    local numParty = GetNumPartyMembers()

    if numRaid > 0 then
        for i = 1, numRaid do
            local name, _, subgroup, level, class, fileName, zone, online, isDead = GetRaidRosterInfo(i)
            if name then
                roster[#roster + 1] = {
                    name = name,
                    class = class,
                    fileName = fileName,
                    subgroup = subgroup,
                    level = level,
                    online = online,
                    isDead = isDead,
                    unit = "raid" .. i,
                }
            end
        end
    elseif numParty > 0 then
        local _, playerClass = UnitClass("player")
        roster[#roster + 1] = {
            name = UnitName("player"),
            class = playerClass,
            fileName = playerClass,
            unit = "player",
        }

        for i = 1, numParty do
            local unit = "party" .. i
            local _, class = UnitClass(unit)
            roster[#roster + 1] = {
                name = UnitName(unit),
                class = class,
                fileName = class,
                unit = unit,
            }
        end
    else
        local _, class = UnitClass("player")
        roster[#roster + 1] = {
            name = UnitName("player"),
            class = class,
            fileName = class,
            unit = "player",
        }
    end

    return roster
end

local function ScanUnitBuffs(unit)
    local result = {}

    for i = 1, 40 do
        local name, rank, icon, count, debuffType, duration, expirationTime, unitCaster = UnitBuff(unit, i)
        if not name then
            break
        end

        local info = spellNameToBuff[name]
        if info then
            result[info.id] = {
                greater = info.greater,
                caster = unitCaster,
                expiration = expirationTime,
                duration = duration,
                icon = icon,
            }
        end
    end

    return result
end

local main = CreateFrame("Frame", "BuffBlessMainFrame", UIParent)
main:SetWidth(680)
main:SetHeight(470)
main:SetPoint("CENTER")
main:SetFrameStrata("DIALOG")
main:SetMovable(true)
main:EnableMouse(true)
main:SetClampedToScreen(true)
main:Hide()

local function ApplyBackground()
    local solid = BuffBlessDB.solidBackground ~= false

    main:SetBackdrop({
        bgFile = solid and "Interface\\Buttons\\WHITE8X8" or "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })

    if solid then
        main:SetBackdropColor(0.025, 0.025, 0.035, 1)
    else
        main:SetBackdropColor(1, 1, 1, 1)
    end
end

ApplyBackground()

-- Solo se arrastra desde la barra de título, no desde las celdas.
local dragBar = CreateFrame("Frame", nil, main)
dragBar:SetPoint("TOPLEFT", 0, 0)
dragBar:SetPoint("TOPRIGHT", 0, 0)
dragBar:SetHeight(34)
dragBar:SetFrameLevel(main:GetFrameLevel() + 1)
dragBar:EnableMouse(true)
dragBar:RegisterForDrag("LeftButton")
dragBar:SetScript("OnDragStart", function()
    main:StartMoving()
end)
dragBar:SetScript("OnDragStop", function()
    main:StopMovingOrSizing()
end)
dragBar:SetScript("OnMouseUp", function()
    main:StopMovingOrSizing()
end)

main:SetScript("OnHide", function()
    main:StopMovingOrSizing()
end)

local title = main:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -14)
title:SetText("BuffBless " .. ADDON_VERSION .. " - Buffs")

local summary = main:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
summary:SetPoint("TOPLEFT", 16, -36)
summary:SetWidth(640)
summary:SetJustifyH("LEFT")
summary:SetText("Sin datos")

local headerName = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
headerName:SetPoint("TOPLEFT", 16, -58)
headerName:SetText("Jugador")

for index, id in ipairs(BUFF_ORDER) do
    local header = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("TOPLEFT", 212 + (index - 1) * 80, -58)
    header:SetText(BLESSINGS[id].short)
end

local scroll = CreateFrame("ScrollFrame", nil, main, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 12, -74)
scroll:SetPoint("BOTTOMRIGHT", -34, 44)

local content = CreateFrame("Frame", nil, scroll)
content:SetWidth(620)
content:SetHeight(1)
scroll:SetScrollChild(content)

local rows = {}
for i = 1, MAX_ROWS do
    local row = CreateFrame("Frame", nil, content)
    row:SetWidth(620)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(180)
    row.name:SetJustifyH("LEFT")

    row.cells = {}
    for index, id in ipairs(BUFF_ORDER) do
        local cell = CreateFrame("Frame", nil, row)
        cell:SetWidth(72)
        cell:SetHeight(24)
        cell:SetPoint("LEFT", 200 + (index - 1) * 80, 0)
        cell.id = id
        cell:EnableMouse(true)

        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetWidth(18)
        cell.icon:SetHeight(18)
        cell.icon:SetPoint("LEFT", 0, 0)
        cell.icon:Hide()

        cell.time = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell.time:SetPoint("LEFT", 22, 0)
        cell.time:SetText("-")

        cell.badge = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell.badge:SetPoint("LEFT", 54, 0)
        cell.badge:SetText("")

        cell:SetScript("OnEnter", function(self)
            if self.buff then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(BLESSINGS[self.id].label)
                GameTooltip:AddLine("Casteado por: " .. tostring(self.buff.caster or "?"))
                GameTooltip:AddLine("Queda: " .. FormatTime(self.buff.expiration))
                GameTooltip:Show()
            end
        end)
        cell:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        row.cells[id] = cell
    end

    rows[i] = row
end

local function ClassColor(fileName)
    local color = fileName and RAID_CLASS_COLORS and RAID_CLASS_COLORS[fileName]
    if color then
        return color.r, color.g, color.b
    end
    return 1, 1, 1
end

local function Refresh()
    local roster = GetRoster()
    local counts = { [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
    local buffsByRow = {}

    for i, player in ipairs(roster) do
        local buffs = ScanUnitBuffs(player.unit)
        buffsByRow[i] = buffs
        for id in pairs(buffs) do
            counts[id] = counts[id] + 1
        end
    end

    summary:SetText(string.format(
        "%d jugadores  |  Reyes %d  |  Poder %d  |  Sabiduria %d  |  Santuario %d",
        #roster, counts[3], counts[2], counts[1], counts[4]
    ))

    content:SetHeight(math.max(#roster * ROW_HEIGHT, ROW_HEIGHT))

    for i = 1, MAX_ROWS do
        local row = rows[i]
        local player = roster[i]

        if player then
            local buffs = buffsByRow[i]
            local dead = UnitIsDeadOrGhost(player.unit)
            local offline = not UnitIsConnected(player.unit)
            local suffix = ""

            if dead then
                suffix = " (muerto)"
            elseif offline then
                suffix = " (off)"
            end

            row.name:SetText(tostring(player.name or "?") .. suffix)
            if dead or offline then
                row.name:SetTextColor(0.6, 0.6, 0.6)
            else
                row.name:SetTextColor(ClassColor(player.fileName))
            end

            for _, id in ipairs(BUFF_ORDER) do
                local cell = row.cells[id]
                local buff = buffs[id]

                if buff then
                    cell.icon:SetTexture(buff.icon)
                    cell.icon:Show()
                    cell.time:SetText(FormatTime(buff.expiration))
                    cell.time:SetTextColor(1, 1, 1)
                    cell.badge:SetText(buff.greater and "S" or "N")
                    if buff.greater then
                        cell.badge:SetTextColor(1, 0.82, 0.2)
                    else
                        cell.badge:SetTextColor(0.7, 0.7, 0.7)
                    end
                    cell.buff = buff
                else
                    cell.icon:Hide()
                    cell.time:SetText("-")
                    cell.time:SetTextColor(0.45, 0.45, 0.45)
                    cell.badge:SetText("")
                    cell.buff = nil
                end
            end

            row:Show()
        else
            row:Hide()
        end
    end
end

local refreshButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
refreshButton:SetWidth(110)
refreshButton:SetHeight(24)
refreshButton:SetPoint("BOTTOMLEFT", 16, 12)
refreshButton:SetText("Actualizar")
refreshButton:SetScript("OnClick", function()
    Refresh()
end)

local centerButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
centerButton:SetWidth(90)
centerButton:SetHeight(24)
centerButton:SetPoint("BOTTOMLEFT", 132, 12)
centerButton:SetText("Centrar")
centerButton:SetScript("OnClick", function()
    main:ClearAllPoints()
    main:SetPoint("CENTER")
end)

local backgroundButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
backgroundButton:SetWidth(140)
backgroundButton:SetHeight(24)
backgroundButton:SetPoint("BOTTOMLEFT", 228, 12)

local function UpdateBackgroundButton()
    if backgroundButton then
        backgroundButton:SetText((BuffBlessDB.solidBackground ~= false) and "Fondo: solido" or "Fondo: translucido")
    end
end

backgroundButton:SetScript("OnClick", function()
    BuffBlessDB.solidBackground = not (BuffBlessDB.solidBackground ~= false)
    ApplyBackground()
    UpdateBackgroundButton()
end)

UpdateBackgroundButton()

local closeButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
closeButton:SetWidth(100)
closeButton:SetHeight(24)
closeButton:SetPoint("BOTTOMRIGHT", -16, 12)
closeButton:SetText("Cerrar")
closeButton:SetScript("OnClick", function()
    main:Hide()
end)

main:SetScript("OnShow", function()
    Refresh()
end)

local elapsedSinceRefresh = 0
main:SetScript("OnUpdate", function(_, elapsed)
    elapsedSinceRefresh = elapsedSinceRefresh + elapsed
    if elapsedSinceRefresh >= 1 then
        elapsedSinceRefresh = 0
        Refresh()
    end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("RAID_ROSTER_UPDATE")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UNIT_AURA")

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        ApplyBackground()
        UpdateBackgroundButton()
        Print("cargado v" .. ADDON_VERSION)
    elseif event == "PLAYER_LOGIN" then
        Print("cargado v" .. ADDON_VERSION .. ". Comando: /buffbless (o /bbl).")
    elseif event == "RAID_ROSTER_UPDATE" or event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if main:IsShown() then
            Refresh()
        end
    elseif event == "UNIT_AURA" then
        -- El OnUpdate de 1 s coalesce los cambios; no redibujamos por evento.
    end
end)

SLASH_BUFFBLESS1 = "/buffbless"
SLASH_BUFFBLESS2 = "/bbl"
SlashCmdList["BUFFBLESS"] = function(msg)
    msg = string.lower(msg or "")
    msg = string.gsub(msg, "^%s+", "")
    msg = string.gsub(msg, "%s+$", "")

    if msg == "scan" then
        Refresh()
        Print("escaneo actualizado.")
    elseif msg == "debug" then
        local found = false
        for i = 1, 40 do
            local name, rank, icon, count, debuffType, duration, expirationTime, caster = UnitBuff("player", i)
            if not name then
                break
            end
            found = true
            local mapped = spellNameToBuff[name]
            Print(string.format("%s | %s | %s", name, tostring(caster or "?"), mapped and ("buff " .. mapped.id) or "SIN MAPEAR"))
        end
        if not found then
            Print("no hay buffs en el jugador.")
        end
    elseif msg == "reset" then
        BuffBlessDB = { version = 1, solidBackground = true }
        ApplyBackground()
        UpdateBackgroundButton()
        Print("DB reseteada.")
    elseif msg == "solid" then
        BuffBlessDB.solidBackground = not (BuffBlessDB.solidBackground ~= false)
        ApplyBackground()
        UpdateBackgroundButton()
        Print("fondo: " .. ((BuffBlessDB.solidBackground ~= false) and "solido" or "translucido"))
    elseif msg == "resetpos" then
        main:ClearAllPoints()
        main:SetPoint("CENTER")
        Print("ventana centrada.")
    else
        if main:IsShown() then
            main:Hide()
        else
            main:Show()
        end
    end
end

BuffBlessLoaded = true
