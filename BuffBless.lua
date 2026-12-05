local ADDON_NAME = "BuffBless"
local ADDON_VERSION = "0.25.15"

BINDING_HEADER_BUFFBLESS = "BuffBless"
_G["BINDING_NAME_CLICK BuffBlessPartCast:LeftButton"] = "Castear Mi parte"

BuffBlessMaxRows = 40
BuffBlessRowHeight = 32
local BUFF_ORDER = { 3, 2, 1, 4 } -- Reyes, Poder, Sabiduria, Salvaguardia

local BLESSINGS = {
    [1] = { key = "WISDOM", label = "Sabiduria", short = "Sab.", en = "Wisdom", spells = { 19742, 25894 } },
    [2] = { key = "MIGHT", label = "Poder", short = "Poder", en = "Might", spells = { 19740, 25782 } },
    [3] = { key = "KINGS", label = "Reyes", short = "Reyes", en = "Kings", spells = { 20217, 25898 } },
    [4] = { key = "SANCTUARY", label = "Salvaguardia", short = "Salv.", en = "Sanctuary", spells = { 20911, 25899 } },
}

local CLASS_ORDER = {
    "WARRIOR", "PALADIN", "PRIEST", "DRUID", "DEATHKNIGHT",
    "HUNTER", "MAGE", "WARLOCK", "SHAMAN", "ROGUE",
}

local function EnsureDB()
    BuffBlessDB = BuffBlessDB or {}
    BuffBlessDB.version = BuffBlessDB.version or 1
    BuffBlessDB.assign = BuffBlessDB.assign or {}
    BuffBlessDB.normal = BuffBlessDB.normal or {}
    BuffBlessDB.mine = BuffBlessDB.mine or {}
    BuffBlessDB.prevMine = BuffBlessDB.prevMine or {}
    if not BuffBlessDB.mineMigrated then
        local hasMine = false
        for _ in pairs(BuffBlessDB.mine) do
            hasMine = true
            break
        end
        if not hasMine then
            for class, id in pairs(BuffBlessDB.assign or {}) do
                BuffBlessDB.mine[class] = id
            end
        end
        BuffBlessDB.mineMigrated = true
    end
    BuffBlessDB.hud = BuffBlessDB.hud or {}
    BuffBlessDB.others = BuffBlessDB.others or {}
    BuffBlessDB.syncSeq = BuffBlessDB.syncSeq or 0
    if BuffBlessDB.hud.shown == nil then
        BuffBlessDB.hud.shown = true
    end
end

EnsureDB()

local CLASS_SET = {}
for _, class in ipairs(CLASS_ORDER) do
    CLASS_SET[class] = true
end

local SYNC_PREFIX = "BuffBless"
BuffBlessLastBroadcast = 0

if RegisterAddonMessagePrefix then
    pcall(RegisterAddonMessagePrefix, SYNC_PREFIX)
end

local function BroadcastPlan(force)
    EnsureDB()

    local channel
    if GetNumRaidMembers() > 0 then
        channel = "RAID"
    elseif GetNumPartyMembers() > 0 then
        channel = "PARTY"
    end

    if not channel or not SendAddonMessage then
        return
    end

    local now = GetTime()
    if not force and (now - BuffBlessLastBroadcast) < 2 then
        return
    end
    BuffBlessLastBroadcast = now

    local parts = {}
    for _, class in ipairs(CLASS_ORDER) do
        local id = BuffBlessDB.assign[class]
        if id then
            parts[#parts + 1] = class .. "=" .. id
        end
    end

    local normalCount = 0
    for _ in pairs(BuffBlessDB.normal or {}) do
        normalCount = normalCount + 1
    end

    BuffBlessDB.syncSeq = (BuffBlessDB.syncSeq or 0) + 1
    local message = string.format("v1;%d;%s;%d", BuffBlessDB.syncSeq, table.concat(parts, ","), normalCount)
    pcall(SendAddonMessage, SYNC_PREFIX, message, channel)
end

local function HandleSyncMessage(message, sender)
    EnsureDB()
    local selfName = UnitName("player")
    local selfRealm = GetRealmName and GetRealmName() or ""
    if not sender or sender == selfName or sender == (selfName .. "-" .. selfRealm) then
        return
    end

    local version, seq, assignText, normalCount = string.match(message or "", "^(v%d+);(%d+);([^;]*);(%d+)$")
    if version ~= "v1" then
        return
    end

    seq = tonumber(seq)
    if not seq then
        return
    end

    local existing = BuffBlessDB.others[sender]
    if existing and existing.seq and seq <= existing.seq then
        return
    end

    local assign = {}
    for pair in string.gmatch(assignText, "([^,]+)") do
        local class, id = string.match(pair, "^(%u+)=(%d+)$")
        id = tonumber(id)
        if class and CLASS_SET[class] and id and BLESSINGS[id] then
            assign[class] = id
        end
    end

    normalCount = math.max(0, math.min(40, tonumber(normalCount) or 0))

    BuffBlessDB.others[sender] = {
        seq = seq,
        assign = assign,
        normalCount = normalCount,
        updated = GetTime(),
        version = version,
    }
end

local function PruneOthers()
    EnsureDB()
    local now = GetTime()
    for name, data in pairs(BuffBlessDB.others) do
        if not data.updated or (now - data.updated) > 180 then
            BuffBlessDB.others[name] = nil
        end
    end
end

BuffBlessSyncEvents = CreateFrame("Frame")
BuffBlessSyncEvents:RegisterEvent("CHAT_MSG_ADDON")
BuffBlessSyncEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
BuffBlessSyncEvents:RegisterEvent("RAID_ROSTER_UPDATE")
BuffBlessSyncEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
BuffBlessSyncEvents:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "CHAT_MSG_ADDON" then
        if arg1 == SYNC_PREFIX then
            HandleSyncMessage(arg2, arg4)
        end
    else
        BroadcastPlan()
    end
end)

BuffBlessSyncTicker = CreateFrame("Frame")
BuffBlessSyncElapsed = 0
BuffBlessSyncTicker:SetScript("OnUpdate", function(_, elapsed)
    BuffBlessSyncElapsed = BuffBlessSyncElapsed + elapsed
    if BuffBlessSyncElapsed >= 30 then
        BuffBlessSyncElapsed = 0
        BroadcastPlan(true)
    end
end)

BuffBlessSpellNameToBuff = {}

for id, data in pairs(BLESSINGS) do
    local greaterName, _, greaterIcon = GetSpellInfo(data.spells[2])
    local normalName, _, normalIcon = GetSpellInfo(data.spells[1])
    data.icon = greaterIcon or "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings"
    data.normalIcon = normalIcon or data.icon

    for index, spellID in ipairs(data.spells) do
        local name = GetSpellInfo(spellID)
        if name then
            BuffBlessSpellNameToBuff[name] = { id = id, greater = (index == 2) }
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

local function FormatDuration(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local minutes = math.floor(seconds / 60)
    local remainder = seconds % 60
    return string.format("%d:%02d", minutes, remainder)
end

local function CasterName(caster)
    if not caster or caster == "" then
        return "desconocido"
    end

    if caster == "player" then
        return UnitName("player") or "vos"
    end

    local name = UnitName(caster)
    if name then
        return name
    end

    if BuffBlessUnitNames and BuffBlessUnitNames[caster] then
        return BuffBlessUnitNames[caster]
    end

    if type(caster) == "string" then
        if caster:sub(1, 2) == "0x" and GetPlayerInfoByGUID then
            local ok, guidName = pcall(GetPlayerInfoByGUID, caster)
            if ok and guidName then
                return guidName
            end
        end
        return caster
    end

    return "desconocido"
end

local function GetRoster()
    local roster = {}
    local numRaid = GetNumRaidMembers()
    local numParty = GetNumPartyMembers()

    if numRaid > 0 then
        for i = 1, numRaid do
            local name, _, subgroup, level, class, fileName, zone, online, isDead = GetRaidRosterInfo(i)
            local unit = "raid" .. i
            if name then
                local connected = UnitIsConnected(unit)
                roster[#roster + 1] = {
                    name = name,
                    class = class,
                    fileName = fileName,
                    subgroup = subgroup,
                    level = level,
                    online = online,
                    isDead = isDead or UnitIsDeadOrGhost(unit),
                    isOffline = (online == false or online == 0 or not connected),
                    unit = unit,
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
            isOffline = false,
        }

        for i = 1, numParty do
            local unit = "party" .. i
            local name = UnitName(unit)
            if name then
                local _, class = UnitClass(unit)
                roster[#roster + 1] = {
                    name = name,
                    class = class,
                    fileName = class,
                    unit = unit,
                    isOffline = not UnitIsConnected(unit),
                }
            end
        end
    else
        local _, class = UnitClass("player")
        roster[#roster + 1] = {
            name = UnitName("player"),
            class = class,
            fileName = class,
            unit = "player",
            isOffline = false,
        }
    end

    BuffBlessUnitNames = {}
    for _, player in ipairs(roster) do
        BuffBlessUnitNames[player.unit] = player.name
    end

    return roster
end

BuffBlessLastSeen = {}

local function ScanUnitBuffs(unit)
    local result = {}
    local playerName = UnitName(unit)

    for i = 1, 40 do
        local name, rank, icon, count, debuffType, duration, expirationTime, unitCaster = UnitBuff(unit, i)
        if not name then
            break
        end

        local info = BuffBlessSpellNameToBuff[name]
        if info then
            result[info.id] = {
                greater = info.greater,
                caster = unitCaster,
                expiration = expirationTime,
                duration = duration,
                icon = icon,
            }
            if playerName then
                BuffBlessLastSeen[playerName .. ":" .. info.id] = {
                    expiration = expirationTime,
                    caster = unitCaster,
                    at = GetTime(),
                }
            end
        end
    end

    return result
end

local function GetScan(force)
    local now = GetTime()
    local cache = BuffBlessScanCache
    if not force and cache and cache.at and (now - cache.at) < 1 then
        return cache
    end

    local roster = GetRoster()
    local byName = {}
    for _, player in ipairs(roster) do
        byName[player.name] = ScanUnitBuffs(player.unit)
    end

    BuffBlessScanCache = {
        at = now,
        roster = roster,
        byName = byName,
    }
    return BuffBlessScanCache
end

local main = CreateFrame("Frame", "BuffBlessMainFrame", UIParent)
main:SetWidth(680)
main:SetHeight(540)
main:SetPoint("CENTER")
main:SetFrameStrata("DIALOG")
main:SetMovable(true)
main:EnableMouse(true)
main:SetClampedToScreen(true)
main:Hide()

local function ApplySolidBackground(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame:SetBackdropColor(0.025, 0.025, 0.035, 1)
end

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

local function AddHeaderBar(parent, top, left, right, height)
    local bar = parent:CreateTexture(nil, "BACKGROUND")
    bar:SetTexture(1, 1, 1, 0.035)
    bar:SetPoint("TOPLEFT", left, top)
    bar:SetPoint("TOPRIGHT", right, top)
    bar:SetHeight(height or 20)
end

local castHost
local HideAllCastButtons

ApplySolidBackground(main)
main:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
main:SetBackdropColor(1, 1, 1, 1)

local mainHeader = main:CreateTexture(nil, "ARTWORK")
mainHeader:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
mainHeader:SetWidth(425)
mainHeader:SetHeight(64)
mainHeader:SetPoint("TOP", 0, 12)

local contentPanel = CreateFrame("Frame", nil, main)
contentPanel:SetPoint("TOPLEFT", 16, -88)
contentPanel:SetPoint("BOTTOMRIGHT", -16, 16)
contentPanel:SetFrameLevel(main:GetFrameLevel())
contentPanel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = 12,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
contentPanel:SetBackdropColor(0, 0, 0, 0.5)
contentPanel:SetBackdropBorderColor(0.15, 0.15, 0.18, 1)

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
    if not InCombatLockdown() then
        if HideAllCastButtons then
            HideAllCastButtons()
        end
        if castHost then
            castHost:Hide()
        end
    end
end)

local title = main:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -2)
title:SetText("BuffBless " .. ADDON_VERSION)

local headerName = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
headerName:SetPoint("TOPLEFT", 80, -96)
headerName:SetText("Jugador")

local headerCounts = {}
local headerFrames = {}

for index, id in ipairs(BUFF_ORDER) do
    local buffId = id
    local header = CreateFrame("Frame", nil, main)
    header:SetWidth(18)
    header:SetHeight(18)
    header:SetPoint("TOPLEFT", 260 + (index - 1) * 80, -94)
    header:EnableMouse(true)

    header.icon = header:CreateTexture(nil, "ARTWORK")
    header.icon:SetAllPoints(header)
    header.icon:SetTexture(BLESSINGS[buffId].icon)

    header.count = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header.count:SetPoint("LEFT", 20, 0)
    header.count:SetText("0")
    header.count:SetTextColor(0.8, 0.8, 0.8)

    header:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(BLESSINGS[buffId].label)
        GameTooltip:AddLine(tostring(header.count:GetText()) .. " jugadores", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    header:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    headerCounts[buffId] = header.count
    headerFrames[#headerFrames + 1] = header
end

AddHeaderBar(main, -88, 80, -80, 22)

local scroll = CreateFrame("ScrollFrame", nil, main, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 80, -112)
scroll:SetPoint("BOTTOMRIGHT", -80, 16)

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

local activeTab = 1
local tabButtons = {}
local tabDescription
local SelectTab

local tabDescriptions = {
    "Tu tarea: qué castear ahora, qué sigue y qué está cubierto.",
    "Cargá lo que pidió el raid leader. Una bendición por clase.",
    "Consulta: quién tiene algo pendiente y qué cubre cada paladín.",
}

local content = CreateFrame("Frame", nil, scroll)
content:SetWidth(520)
content:SetHeight(1)
scroll:SetScrollChild(content)

local rows = {}
for i = 1, BuffBlessMaxRows do
    local row = CreateFrame("Frame", nil, content)
    row:SetWidth(520)
    row:SetHeight(BuffBlessRowHeight)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * BuffBlessRowHeight)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)
    AddRowHover(row)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(160)
    row.name:SetJustifyH("LEFT")

    row.cells = {}
    for index, id in ipairs(BUFF_ORDER) do
        local cell = CreateFrame("Frame", nil, row)
        cell:SetWidth(76)
        cell:SetHeight(24)
        cell:SetPoint("LEFT", 180 + (index - 1) * 80, 0)
        cell.id = id
        cell:EnableMouse(true)

        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetWidth(18)
        cell.icon:SetHeight(18)
        cell.icon:SetPoint("LEFT", 0, 0)
        cell.icon:Hide()

        cell.time = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell.time:SetPoint("LEFT", 22, 0)
        cell.time:SetWidth(36)
        cell.time:SetText("-")

        cell.badge = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell.badge:SetPoint("LEFT", 60, 0)
        cell.badge:SetText("")

        cell:SetScript("OnEnter", function(self)
            if self.buff then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(BLESSINGS[self.id].label)
                GameTooltip:AddLine("Casteado por: " .. CasterName(self.buff.caster))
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

local function Refresh(force)
    local scan = GetScan(force)
    local roster = scan.roster
    local counts = { [1] = 0, [2] = 0, [3] = 0, [4] = 0 }

    for _, player in ipairs(roster) do
        local buffs = scan.byName[player.name] or {}
        for id in pairs(buffs) do
            counts[id] = counts[id] + 1
        end
    end

    title:SetText("BuffBless " .. ADDON_VERSION)
    headerName:SetText(string.format("Jugador (%d)", #roster))

    for id, count in pairs(counts) do
        local font = headerCounts[id]
        font:SetText(tostring(count))
        if count > 0 then
            font:SetTextColor(1, 0.82, 0.2)
        else
            font:SetTextColor(0.45, 0.45, 0.45)
        end
    end

    content:SetHeight(math.max(#roster * BuffBlessRowHeight, BuffBlessRowHeight))

    for i = 1, BuffBlessMaxRows do
        local row = rows[i]
        local player = roster[i]

        if player then
            local buffs = scan.byName[player.name] or {}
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

local PLAN_LABELS = {
    WARRIOR = "Guerrero",
    PALADIN = "Paladín",
    PRIEST = "Sacerdote",
    DRUID = "Druida",
    DEATHKNIGHT = "Caballero de la Muerte",
    HUNTER = "Cazador",
    MAGE = "Mago",
    WARLOCK = "Brujo",
    SHAMAN = "Chamán",
    ROGUE = "Pícaro",
}

local CLASS_ICON_TEXTURE = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"

local planFrame = CreateFrame("Frame", "BuffBlessPlanFrame", UIParent)
local restoreMainOnPlanClose = false
planFrame:SetWidth(460)
planFrame:SetHeight(540)
planFrame:SetPoint("CENTER", 30, 0)
planFrame:SetFrameStrata("DIALOG")
ApplySolidBackground(planFrame)
planFrame:SetMovable(true)
planFrame:EnableMouse(true)
planFrame:SetClampedToScreen(true)
planFrame:Hide()
AddCloseButton(planFrame)

local planDrag = CreateFrame("Frame", nil, planFrame)
planDrag:SetPoint("TOPLEFT", 0, 0)
planDrag:SetPoint("TOPRIGHT", 0, 0)
planDrag:SetHeight(34)
planDrag:SetFrameLevel(planFrame:GetFrameLevel() + 1)
planDrag:EnableMouse(true)
planDrag:RegisterForDrag("LeftButton")
planDrag:SetScript("OnDragStart", function()
    planFrame:StartMoving()
end)
planDrag:SetScript("OnDragStop", function()
    planFrame:StopMovingOrSizing()
end)
planDrag:SetScript("OnMouseUp", function()
    planFrame:StopMovingOrSizing()
end)
planFrame:SetScript("OnHide", function()
    planFrame:StopMovingOrSizing()
end)

local planTitle = planFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
planTitle:SetPoint("TOP", 0, -14)
planTitle:SetText("BuffBless - Plan")

local planSubtitle = planFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
planSubtitle:SetPoint("TOP", planTitle, "BOTTOM", 0, -6)
planSubtitle:SetText("Superior (30 min) para toda la clase. Click para ciclar.")

local function IsAllSet(id)
    for _, class in ipairs(CLASS_ORDER) do
        if BuffBlessDB.assign[class] ~= id then
            return false
        end
    end
    return true
end

local allSlots = {}
local SetAllAssignments

local allRow = CreateFrame("Frame", nil, planFrame)
allRow:SetPoint("TOPLEFT", 16, -54)
allRow:SetWidth(480)
allRow:SetHeight(32)
allRow.bg = allRow:CreateTexture(nil, "BACKGROUND")
allRow.bg:SetAllPoints(allRow)
allRow.bg:SetTexture(1, 1, 1, 0.06)
AddRowHover(allRow)

local allLabel = allRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
allLabel:SetPoint("LEFT", 4, 0)
allLabel:SetText("Todos:")
allLabel:SetTextColor(0.95, 0.86, 0.6)

for index, id in ipairs(BUFF_ORDER) do
    local buffId = id
    local slot = CreateFrame("Button", nil, allRow)
    slot:SetWidth(32)
    slot:SetHeight(32)
    slot:SetPoint("LEFT", 300 + (index - 1) * 40, 0)
    slot:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    slot:SetBackdropColor(0.055, 0.055, 0.07, 1)
    slot:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetWidth(24)
    slot.icon:SetHeight(24)
    slot.icon:SetPoint("CENTER")
    slot.icon:SetTexture(BLESSINGS[buffId].icon)

    slot:SetScript("OnClick", function()
        SetAllAssignments(buffId)
    end)

    slot:SetScript("OnEnter", function(self)
        EnsureDB()
        self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(BLESSINGS[buffId].label)
        GameTooltip:AddLine(IsAllSet(buffId) and "Click para quitar de todas" or "Click para poner a todas")
        GameTooltip:Show()
    end)

    slot:SetScript("OnLeave", function(self)
        EnsureDB()
        if IsAllSet(buffId) then
            self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
        else
            self:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        end
        GameTooltip:Hide()
    end)

    allSlots[buffId] = slot
end

local planRows = {}
local UpdatePlanRows

local function SetPlanBuff(class, id)
    EnsureDB()
    if BuffBlessDB.assign[class] == id then
        BuffBlessDB.assign[class] = nil
    else
        BuffBlessDB.assign[class] = id
    end
    BroadcastPlan(true)
    UpdatePlanRows()
end

for index, class in ipairs(CLASS_ORDER) do
    local classToken = class
    local row = CreateFrame("Frame", nil, planFrame)
    row:SetPoint("TOPLEFT", 16, -92 - (index - 1) * 38)
    row:SetWidth(480)
    row:SetHeight(36)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (index % 2 == 0) and 0.03 or 0.055)
    AddRowHover(row)

    row.classIcon = row:CreateTexture(nil, "ARTWORK")
    row.classIcon:SetWidth(22)
    row.classIcon:SetHeight(22)
    row.classIcon:SetPoint("LEFT", 12, 0)
    local classCoords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if classCoords then
        row.classIcon:SetTexture(CLASS_ICON_TEXTURE)
        row.classIcon:SetTexCoord(classCoords[1], classCoords[2], classCoords[3], classCoords[4])
    else
        row.classIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("LEFT", 42, 0)
    row.name:SetWidth(248)
    row.name:SetText(PLAN_LABELS[class])
    row.name:SetTextColor(0.95, 0.86, 0.6)

    row.slots = {}
    for slotIndex, id in ipairs(BUFF_ORDER) do
        local buffId = id
        local slot = CreateFrame("Button", nil, row)
        slot:SetWidth(32)
        slot:SetHeight(32)
        slot:SetPoint("LEFT", 300 + (slotIndex - 1) * 40, 0)
        slot:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 8,
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        slot:SetBackdropColor(0.055, 0.055, 0.07, 1)
        slot:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

        slot.icon = slot:CreateTexture(nil, "ARTWORK")
        slot.icon:SetWidth(24)
        slot.icon:SetHeight(24)
        slot.icon:SetPoint("CENTER")
        slot.icon:SetTexture(BLESSINGS[buffId].icon)

        slot:SetScript("OnClick", function()
            SetPlanBuff(classToken, buffId)
        end)

        slot:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(BLESSINGS[buffId].label)
            GameTooltip:AddLine("Click para asignar; click de nuevo para quitar")
            GameTooltip:Show()
        end)

        slot:SetScript("OnLeave", function(self)
            EnsureDB()
            if BuffBlessDB.assign[classToken] == buffId then
                self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
            else
                self:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
            end
            GameTooltip:Hide()
        end)

        row.slots[buffId] = slot
    end

    planRows[class] = row
end

UpdatePlanRows = function()
    EnsureDB()
    for _, class in ipairs(CLASS_ORDER) do
        local selectedId = BuffBlessDB.assign[class]
        local row = planRows[class]
        for _, id in ipairs(BUFF_ORDER) do
            local slot = row.slots[id]
            local selected = (selectedId == id)
            slot.icon:SetAlpha(selected and 1 or 0.45)
            if selected then
                slot:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
            else
                slot:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
            end
        end
    end

    for _, id in ipairs(BUFF_ORDER) do
        local slot = allSlots[id]
        local allSet = IsAllSet(id)
        slot.icon:SetAlpha(allSet and 1 or 0.55)
        if allSet then
            slot:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
        else
            slot:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        end
    end
end

SetAllAssignments = function(id)
    EnsureDB()
    local allSet = IsAllSet(id)
    for _, class in ipairs(CLASS_ORDER) do
        BuffBlessDB.assign[class] = allSet and nil or id
    end
    BroadcastPlan(true)
    UpdatePlanRows()
end

planFrame:SetScript("OnShow", function()
    UpdatePlanRows()
end)

local planClearButton = CreateFrame("Button", nil, planFrame, "UIPanelButtonTemplate")
planClearButton:SetWidth(90)
planClearButton:SetHeight(24)
planClearButton:SetPoint("BOTTOMLEFT", 16, 12)
planClearButton:SetText("Limpiar")
planClearButton:SetScript("OnClick", function()
    EnsureDB()
    BuffBlessDB.assign = {}
    BroadcastPlan(true)
    UpdatePlanRows()
end)

main:SetScript("OnShow", function()
    Refresh(true)
    if not InCombatLockdown() and castHost then
        castHost:Show()
    end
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
        EnsureDB()
        Print("loaded v" .. ADDON_VERSION)
    elseif event == "PLAYER_LOGIN" then
        EnsureDB()
        Print("loaded v" .. ADDON_VERSION .. ". Command: /buffbless (or /bbl).")
    elseif event == "RAID_ROSTER_UPDATE" or event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if main:IsShown() then
            Refresh()
        end
    elseif event == "UNIT_AURA" then
        -- El OnUpdate de 1 s coalesce los cambios; no redibujamos por evento.
    end
end)

local CLASS_ALIASES = {
    warrior = "WARRIOR",
    paladin = "PALADIN",
    priest = "PRIEST",
    druid = "DRUID",
    deathknight = "DEATHKNIGHT", dk = "DEATHKNIGHT",
    hunter = "HUNTER",
    mage = "MAGE",
    warlock = "WARLOCK",
    shaman = "SHAMAN",
    rogue = "ROGUE",
}

local BUFF_ALIASES = {
    kings = 3, king = 3,
    might = 2,
    wisdom = 1,
    sanctuary = 4, sanc = 4,
}

local function NormalizeToken(value)
    local text = string.lower(value or "")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    text = string.gsub(text, "á", "a")
    text = string.gsub(text, "é", "e")
    text = string.gsub(text, "í", "i")
    text = string.gsub(text, "ó", "o")
    text = string.gsub(text, "ú", "u")
    text = string.gsub(text, "ñ", "n")
    text = string.gsub(text, "Á", "a")
    text = string.gsub(text, "É", "e")
    text = string.gsub(text, "Í", "i")
    text = string.gsub(text, "Ó", "o")
    text = string.gsub(text, "Ú", "u")
    text = string.gsub(text, "Ñ", "n")
    return text
end

local function ResolveBuff(value)
    return BUFF_ALIASES[NormalizeToken(value)]
end

local function ResolveClass(value)
    return CLASS_ALIASES[NormalizeToken(value)]
end

local function FindPlayer(value)
    local wanted = string.lower(value or "")
    if wanted == "" then
        return nil
    end
    for _, player in ipairs(GetRoster()) do
        if player.name == value or string.lower(player.name or "") == wanted then
            return player
        end
    end
    return nil
end

local function PrintPlan()
    EnsureDB()
    local assign = BuffBlessDB.assign or {}
    local normal = BuffBlessDB.normal or {}
    local lines = {}

    for _, class in ipairs(CLASS_ORDER) do
        local id = assign[class]
        if id then
            lines[#lines + 1] = string.format("  %s: %s (G)", class, BLESSINGS[id].en)
        end
    end

    local normals = {}
    for player, id in pairs(normal) do
        normals[#normals + 1] = string.format("  %s: %s (N)", player, BLESSINGS[id].en)
    end
    table.sort(normals)

    Print("Plan:")
    if #lines == 0 and #normals == 0 then
        Print("  (empty) Use /buffbless assign kings warrior")
        return
    end

    for _, line in ipairs(lines) do
        Print(line)
    end
    if #normals > 0 then
        Print("Normals:")
        for _, line in ipairs(normals) do
            Print(line)
        end
    end
end

local REASON_ORDER = { dead = 1, offline = 2, range = 3, expired = 4, lost = 5, never = 6, notgroup = 7 }

local function IsOutOfRange(player, id)
    local buff = BLESSINGS and BLESSINGS[id]
    local spellInRange = nil

    if buff and IsSpellInRange then
        local spellIDs = { buff.spells[2], buff.spells[1] }
        for _, spellID in ipairs(spellIDs) do
            local spellName = GetSpellInfo(spellID)
            if spellName then
                local ok, inRange = pcall(IsSpellInRange, spellName, player.unit)
                if ok and inRange == 0 then
                    return true
                elseif ok and inRange == 1 then
                    spellInRange = true
                end
            end
        end
    end

    if UnitInRange then
        local ok, inRange = pcall(UnitInRange, player.unit)
        if ok and inRange == false then
            return true
        end
    end

    if UnitIsVisible then
        local ok, visible = pcall(UnitIsVisible, player.unit)
        if ok and not visible then
            return true
        end
    end

    return false
end

local function MissingReason(player, id)
    if not player.unit then
        return "notgroup", "not in group"
    end
    if not UnitIsConnected(player.unit) then
        return "offline", "offline"
    end
    if UnitIsDeadOrGhost(player.unit) then
        return "dead", "dead"
    end

    if IsOutOfRange(player, id) then
        return "range", "fuera de rango"
    end

    local seen = BuffBlessLastSeen[player.name .. ":" .. id]
    if seen then
        if seen.expiration and seen.expiration > 0 then
            local left = seen.expiration - GetTime()
            if left <= 0 then
                return "expired", "expired " .. FormatDuration(-left) .. " ago"
            end
        end
        return "lost", "lost"
    end

    return "never", "never"
end

local function BuildMissing()
    EnsureDB()
    local scan = GetScan()
    local roster = scan.roster
    local buffsByName = scan.byName
    local playersByClass = {}

    for _, player in ipairs(roster) do
        playersByClass[player.fileName] = playersByClass[player.fileName] or {}
        table.insert(playersByClass[player.fileName], player)
    end

    local missing = {}
    local seen = {}

    local function add(player, id, kind)
        local key = tostring(player.name) .. ":" .. id
        if seen[key] then
            return
        end
        seen[key] = true
        local code, text = MissingReason(player, id)
        missing[#missing + 1] = {
            player = player,
            buffId = id,
            kind = kind,
            code = code,
            text = text,
        }
    end

    for class, id in pairs(BuffBlessDB.assign or {}) do
        for _, player in ipairs(playersByClass[class] or {}) do
            if not buffsByName[player.name][id] then
                add(player, id, "greater")
            end
        end
    end

    for playerName, id in pairs(BuffBlessDB.normal or {}) do
        local player = nil
        for _, candidate in ipairs(roster) do
            if string.lower(candidate.name or "") == string.lower(playerName) then
                player = candidate
                break
            end
        end

        if player then
            if not buffsByName[player.name][id] then
                add(player, id, "normal")
            end
        else
            add({ name = playerName, unit = nil }, id, "normal")
        end
    end

    table.sort(missing, function(a, b)
        local oa = REASON_ORDER[a.code] or 99
        local ob = REASON_ORDER[b.code] or 99
        if oa ~= ob then
            return oa < ob
        end
        return tostring(a.player.name) < tostring(b.player.name)
    end)

    return missing
end

local function PrintMissing()
    local missing = BuildMissing()
    Print("Missing (" .. #missing .. "):")
    if #missing == 0 then
        Print("  none")
        return
    end
    for _, entry in ipairs(missing) do
        Print(string.format("  %s: %s (%s)", tostring(entry.player.name), BLESSINGS[entry.buffId].en, entry.text))
    end
end

local MISSING_ROW_HEIGHT = 30
local MAX_MISSING_ROWS = 40

local REASON_COLORS = {
    dead = { 1, 0.35, 0.35 },
    offline = { 0.6, 0.6, 0.6 },
    range = { 0.45, 0.65, 1 },
    expired = { 1, 0.75, 0.3 },
    lost = { 1, 0.6, 0.3 },
    never = { 0.9, 0.5, 0.3 },
    notgroup = { 0.7, 0.7, 0.7 },
}

local missingFrame = CreateFrame("Frame", "BuffBlessMissingFrame", UIParent)
local restoreMainOnMissingClose = false
missingFrame:SetWidth(520)
missingFrame:SetHeight(460)
missingFrame:SetPoint("CENTER", -30, 0)
missingFrame:SetFrameStrata("DIALOG")
ApplySolidBackground(missingFrame)
missingFrame:SetMovable(true)
missingFrame:EnableMouse(true)
missingFrame:SetClampedToScreen(true)
missingFrame:Hide()
AddCloseButton(missingFrame)

local missingDrag = CreateFrame("Frame", nil, missingFrame)
missingDrag:SetPoint("TOPLEFT", 0, 0)
missingDrag:SetPoint("TOPRIGHT", 0, 0)
missingDrag:SetHeight(34)
missingDrag:SetFrameLevel(missingFrame:GetFrameLevel() + 1)
missingDrag:EnableMouse(true)
missingDrag:RegisterForDrag("LeftButton")
missingDrag:SetScript("OnDragStart", function()
    missingFrame:StartMoving()
end)
missingDrag:SetScript("OnDragStop", function()
    missingFrame:StopMovingOrSizing()
end)
missingDrag:SetScript("OnMouseUp", function()
    missingFrame:StopMovingOrSizing()
end)

missingFrame:SetScript("OnHide", function()
    missingFrame:StopMovingOrSizing()
end)

local missingTitle = missingFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
missingTitle:SetPoint("TOP", 0, -14)
missingTitle:SetText("BuffBless - Faltantes")

local missingHelp = missingFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
missingHelp:SetPoint("TOP", missingTitle, "BOTTOM", 0, -6)
missingHelp:SetText("Tu plan contra la realidad: qué falta y por qué.")

local missingSummary = missingFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
missingSummary:SetPoint("TOP", missingHelp, "BOTTOM", 0, -2)
missingSummary:SetText("Sin datos")

local missingHeaderName = missingFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
missingHeaderName:SetPoint("TOPLEFT", 16, -66)
missingHeaderName:SetText("Jugador")

local missingHeaderReason = missingFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
missingHeaderReason:SetPoint("TOPLEFT", 252, -66)
missingHeaderReason:SetText("Motivo")

local missingHeaderCast = missingFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
missingHeaderCast:SetPoint("TOPLEFT", 400, -66)
missingHeaderCast:SetText("Castear")

AddHeaderBar(missingFrame, -62, 16, -16, 20)

local missingScroll = CreateFrame("ScrollFrame", nil, missingFrame, "UIPanelScrollFrameTemplate")
missingScroll:SetPoint("TOPLEFT", 12, -82)
missingScroll:SetPoint("BOTTOMRIGHT", -34, 8)

local missingContent = CreateFrame("Frame", nil, missingScroll)
missingContent:SetWidth(460)
missingContent:SetHeight(1)
missingScroll:SetScrollChild(missingContent)

local missingRows = {}
for i = 1, MAX_MISSING_ROWS do
    local row = CreateFrame("Frame", nil, missingContent)
    row:SetWidth(460)
    row:SetHeight(MISSING_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * MISSING_ROW_HEIGHT)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)
    AddRowHover(row)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(120)
    row.name:SetJustifyH("LEFT")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(18)
    row.icon:SetHeight(18)
    row.icon:SetPoint("LEFT", 130, 0)

    row.buff = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.buff:SetPoint("LEFT", 152, 0)
    row.buff:SetWidth(90)
    row.buff:SetJustifyH("LEFT")

    row.reason = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.reason:SetPoint("LEFT", 252, 0)
    row.reason:SetWidth(140)
    row.reason:SetJustifyH("LEFT")

    row.castAnchor = CreateFrame("Frame", nil, row)
    row.castAnchor:SetWidth(22)
    row.castAnchor:SetHeight(22)
    row.castAnchor:SetPoint("LEFT", 400, 0)

    row.cast = CreateFrame("Button", nil, castHost, "SecureActionButtonTemplate")
    row.cast:SetWidth(22)
    row.cast:SetHeight(22)
    row.cast:SetPoint("CENTER", row.castAnchor, "CENTER")
    row.cast:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    row.cast:SetBackdropColor(0.05, 0.05, 0.07, 1)
    row.cast:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
    row.cast:RegisterForClicks("LeftButtonUp")
    row.cast:SetAttribute("type", "spell")

    row.cast.icon = row.cast:CreateTexture(nil, "ARTWORK")
    row.cast.icon:SetWidth(18)
    row.cast.icon:SetHeight(18)
    row.cast.icon:SetPoint("CENTER")

    row.cast:SetScript("OnEnter", function(self)
        if self.spellName then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Castear " .. self.spellName)
            GameTooltip:AddLine("en " .. tostring(self.unitName or "?"))
            GameTooltip:AddLine("Click para buffear", 0.75, 0.75, 0.75)
            GameTooltip:Show()
        end
    end)
    row.cast:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row.cast:Hide()

    missingRows[i] = row
end

local function UpdateCastButton(cast, entry)
    if InCombatLockdown() then
        return
    end
    if not main:IsShown() then
        cast:Hide()
        return
    end
    if not entry or not entry.player.unit then
        cast:Hide()
        return
    end

    if entry.code == "dead" or entry.code == "offline" or entry.code == "range" or entry.code == "notgroup" then
        cast:Hide()
        return
    end

    local id = entry.buffId
    local spellID = (entry.kind == "normal") and BLESSINGS[id].spells[1] or BLESSINGS[id].spells[2]
    local spellName = GetSpellInfo(spellID)
    if not spellName then
        cast:Hide()
        return
    end
    if IsSpellKnown and not IsSpellKnown(spellID) then
        cast:Hide()
        return
    end

    cast:SetAttribute("spell", spellName)
    cast:SetAttribute("unit", entry.player.unit)
    cast.spellName = spellName
    cast.unitName = entry.player.name
    cast.icon:SetTexture((entry.kind == "normal") and BLESSINGS[id].normalIcon or BLESSINGS[id].icon)
    cast:Show()
end

local function UpdateMissingWindow()
    local missing = BuildMissing()
    local urgent = 0
    for _, entry in ipairs(missing) do
        if entry.code == "dead" or entry.code == "offline" or entry.code == "range" then
            urgent = urgent + 1
        end
    end

    if #missing == 0 then
        missingSummary:SetText("Sin faltantes.")
    else
        missingSummary:SetText(string.format("%d faltantes | %d urgente(s)", #missing, urgent))
    end

    missingContent:SetHeight(math.max(#missing * MISSING_ROW_HEIGHT, MISSING_ROW_HEIGHT))

    for i = 1, MAX_MISSING_ROWS do
        local row = missingRows[i]
        local entry = missing[i]

        if entry then
            row.name:SetText(tostring(entry.player.name or "?"))
            local className = entry.player.fileName
            local color = className and RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
            if color then
                row.name:SetTextColor(color.r, color.g, color.b)
            else
                row.name:SetTextColor(0.7, 0.7, 0.7)
            end

            row.icon:SetTexture(entry.kind == "normal" and BLESSINGS[entry.buffId].normalIcon or BLESSINGS[entry.buffId].icon)
            row.buff:SetText(BLESSINGS[entry.buffId].label .. (entry.kind == "normal" and " (N)" or ""))

            row.reason:SetText(entry.text)
            local reasonColor = REASON_COLORS[entry.code] or { 1, 1, 1 }
            row.reason:SetTextColor(reasonColor[1], reasonColor[2], reasonColor[3])

            UpdateCastButton(row.cast, entry)
            row:Show()
        else
            if not InCombatLockdown() then
                row.cast:Hide()
            end
            row:Hide()
        end
    end
end

missingFrame:SetScript("OnShow", function()
    UpdateMissingWindow()
end)

local missingElapsed = 0
missingFrame:SetScript("OnUpdate", function(_, elapsed)
    if not main:IsShown() then
        return
    end
    missingElapsed = missingElapsed + elapsed
    if missingElapsed >= 1 then
        missingElapsed = 0
        UpdateMissingWindow()
    end
end)

local combatEvents = CreateFrame("Frame")
combatEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
combatEvents:SetScript("OnEvent", function()
    if InCombatLockdown() then
        return
    end
    HideAllCastButtons()
    if main:IsShown() then
        castHost:Show()
    else
        castHost:Hide()
    end
    if missingFrame:IsShown() then
        UpdateMissingWindow()
    end
end)

local missingRefreshButton = CreateFrame("Button", nil, missingFrame, "UIPanelButtonTemplate")
missingRefreshButton:SetWidth(110)
missingRefreshButton:SetHeight(24)
missingRefreshButton:SetPoint("BOTTOMLEFT", 16, 12)
missingRefreshButton:SetText("Actualizar")
missingRefreshButton:SetScript("OnClick", function()
    UpdateMissingWindow()
end)

local function OpenMissing()
    if SelectTab then
        SelectTab(3, true)
    end
end

local NORMAL_ROW_HEIGHT = 36
local MAX_NORMAL_ROWS = 40

local normalFrame = CreateFrame("Frame", "BuffBlessNormalFrame", UIParent)
local restoreMainOnNormalClose = false
normalFrame:SetWidth(520)
normalFrame:SetHeight(500)
normalFrame:SetPoint("CENTER")
normalFrame:SetFrameStrata("DIALOG")
ApplySolidBackground(normalFrame)
normalFrame:SetMovable(true)
normalFrame:EnableMouse(true)
normalFrame:SetClampedToScreen(true)
normalFrame:Hide()
AddCloseButton(normalFrame)

local normalDrag = CreateFrame("Frame", nil, normalFrame)
normalDrag:SetPoint("TOPLEFT", 0, 0)
normalDrag:SetPoint("TOPRIGHT", 0, 0)
normalDrag:SetHeight(34)
normalDrag:SetFrameLevel(normalFrame:GetFrameLevel() + 1)
normalDrag:EnableMouse(true)
normalDrag:RegisterForDrag("LeftButton")
normalDrag:SetScript("OnDragStart", function()
    normalFrame:StartMoving()
end)
normalDrag:SetScript("OnDragStop", function()
    normalFrame:StopMovingOrSizing()
end)
normalDrag:SetScript("OnMouseUp", function()
    normalFrame:StopMovingOrSizing()
end)

normalFrame:SetScript("OnHide", function()
    normalFrame:StopMovingOrSizing()
end)

local normalTitle = normalFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
normalTitle:SetPoint("TOP", 0, -14)
normalTitle:SetText("BuffBless - Normales")

local normalSubtitle = normalFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
normalSubtitle:SetPoint("TOP", normalTitle, "BOTTOM", 0, -6)
normalSubtitle:SetText("Normal (10 min) por jugador; útil en clases mixtas. Click para asignar.")

local normalHeaderName = normalFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
normalHeaderName:SetPoint("TOPLEFT", 16, -58)
normalHeaderName:SetText("Jugador")

for index, id in ipairs(BUFF_ORDER) do
    local header = normalFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("TOPLEFT", 140 + (index - 1) * 40, -58)
    header:SetText(BLESSINGS[id].short)
end

AddHeaderBar(normalFrame, -54, 16, -16, 20)

local normalScroll = CreateFrame("ScrollFrame", nil, normalFrame, "UIPanelScrollFrameTemplate")
normalScroll:SetPoint("TOPLEFT", 12, -74)
normalScroll:SetPoint("BOTTOMRIGHT", -34, 44)

local normalContent = CreateFrame("Frame", nil, normalScroll)
normalContent:SetWidth(460)
normalContent:SetHeight(1)
normalScroll:SetScrollChild(normalContent)

local normalRows = {}
local UpdateNormalsWindow

local function ToggleNormal(playerName, id)
    EnsureDB()
    if BuffBlessDB.normal[playerName] == id then
        BuffBlessDB.normal[playerName] = nil
    else
        BuffBlessDB.normal[playerName] = id
    end
    BroadcastPlan(true)
    if UpdateNormalsWindow then
        UpdateNormalsWindow()
    end
end

for i = 1, MAX_NORMAL_ROWS do
    local row = CreateFrame("Frame", nil, normalContent)
    row:SetWidth(460)
    row:SetHeight(NORMAL_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * NORMAL_ROW_HEIGHT)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)
    AddRowHover(row)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(120)
    row.name:SetJustifyH("LEFT")

    row.slots = {}
    for index, id in ipairs(BUFF_ORDER) do
        local buffId = id
        local slot = CreateFrame("Button", nil, row)
        slot:SetWidth(30)
        slot:SetHeight(30)
        slot:SetPoint("LEFT", 140 + (index - 1) * 40, 0)
        slot:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 8,
            edgeSize = 12,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        slot:SetBackdropColor(0.05, 0.05, 0.07, 1)
        slot:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

        slot.icon = slot:CreateTexture(nil, "ARTWORK")
        slot.icon:SetWidth(22)
        slot.icon:SetHeight(22)
        slot.icon:SetPoint("CENTER")
        slot.icon:SetTexture(BLESSINGS[buffId].normalIcon)

        slot:SetScript("OnClick", function()
            if row.playerName then
                ToggleNormal(row.playerName, buffId)
            end
        end)

        slot:SetScript("OnEnter", function(self)
            EnsureDB()
            local selected = row.playerName and BuffBlessDB.normal[row.playerName] == buffId
            self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Normal: " .. BLESSINGS[buffId].label)
            GameTooltip:AddLine("10 min", 0.75, 0.75, 0.75)
            GameTooltip:AddLine(selected and "Click para quitar" or "Click para asignar")
            GameTooltip:Show()
        end)

        slot:SetScript("OnLeave", function(self)
            EnsureDB()
            local selected = row.playerName and BuffBlessDB.normal[row.playerName] == buffId
            if selected then
                self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
            else
                self:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
            end
            GameTooltip:Hide()
        end)

        row.slots[buffId] = slot
    end

    normalRows[i] = row
end

UpdateNormalsWindow = function()
    EnsureDB()
    local roster = GetRoster()
    normalContent:SetHeight(math.max(#roster * NORMAL_ROW_HEIGHT, NORMAL_ROW_HEIGHT))

    for i = 1, MAX_NORMAL_ROWS do
        local row = normalRows[i]
        local player = roster[i]

        if player then
            row.playerName = player.name
            row.name:SetText(player.name)

            local color = player.fileName and RAID_CLASS_COLORS and RAID_CLASS_COLORS[player.fileName]
            if color then
                row.name:SetTextColor(color.r, color.g, color.b)
            else
                row.name:SetTextColor(1, 1, 1)
            end

            for _, id in ipairs(BUFF_ORDER) do
                local slot = row.slots[id]
                local selected = BuffBlessDB.normal[player.name] == id
                slot.icon:SetAlpha(selected and 1 or 0.35)
                if selected then
                    slot:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
                else
                    slot:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
                end
            end

            row:Show()
        else
            row.playerName = nil
            row:Hide()
        end
    end
end

normalFrame:SetScript("OnShow", function()
    UpdateNormalsWindow()
end)

local normalElapsed = 0
normalFrame:SetScript("OnUpdate", function(_, elapsed)
    normalElapsed = normalElapsed + elapsed
    if normalElapsed >= 1 then
        normalElapsed = 0
        UpdateNormalsWindow()
    end
end)

local normalClearButton = CreateFrame("Button", nil, normalFrame, "OptionsButtonTemplate")
normalClearButton:SetWidth(90)
normalClearButton:SetHeight(22)
normalClearButton:SetPoint("BOTTOMLEFT", 16, 12)
normalClearButton:SetText("Limpiar")
normalClearButton:SetScript("OnClick", function()
    EnsureDB()
    BuffBlessDB.normal = {}
    BroadcastPlan(true)
    UpdateNormalsWindow()
end)

local function OpenNormals()
    if SelectTab then
        SelectTab(4, true)
    end
end

local REBUFF_ROW_HEIGHT = 30
local MAX_REBUFF_ROWS = 60

local CLASS_INDEX = {}
for index, class in ipairs(CLASS_ORDER) do
    CLASS_INDEX[class] = index
end

local BUFF_INDEX = {}
for index, id in ipairs(BUFF_ORDER) do
    BUFF_INDEX[id] = index
end

local function BuildRebuffGroups()
    local groups = {}
    local greater = {}
    local normals = {}

    for _, entry in ipairs(BuildMissing()) do
        if entry.kind == "greater" and entry.player.fileName then
            local key = entry.player.fileName .. ":" .. entry.buffId
            local group = greater[key]
            if not group then
                group = {
                    kind = "greater",
                    class = entry.player.fileName,
                    buffId = entry.buffId,
                    entries = {},
                    castEntry = nil,
                }
                greater[key] = group
            end

            table.insert(group.entries, entry)
            if not group.castEntry and entry.code ~= "dead" and entry.code ~= "offline" and entry.code ~= "range" and entry.code ~= "notgroup" then
                group.castEntry = entry
            end
        else
            table.insert(normals, { kind = "normal", entry = entry })
        end
    end

    for _, group in pairs(greater) do
        table.insert(groups, group)
    end

    table.sort(groups, function(a, b)
        local classA = CLASS_INDEX[a.class] or 99
        local classB = CLASS_INDEX[b.class] or 99
        if classA ~= classB then
            return classA < classB
        end
        return (BUFF_INDEX[a.buffId] or 99) < (BUFF_INDEX[b.buffId] or 99)
    end)

    table.sort(normals, function(a, b)
        return tostring(a.entry.player.name) < tostring(b.entry.player.name)
    end)

    for _, item in ipairs(normals) do
        table.insert(groups, item)
    end

    return groups
end

local rebuffFrame = CreateFrame("Frame", "BuffBlessRebuffFrame", UIParent)
local restoreMainOnRebuffClose = false
rebuffFrame:SetWidth(520)
rebuffFrame:SetHeight(500)
rebuffFrame:SetPoint("CENTER", 20, 0)
rebuffFrame:SetFrameStrata("DIALOG")
ApplySolidBackground(rebuffFrame)
rebuffFrame:SetMovable(true)
rebuffFrame:EnableMouse(true)
rebuffFrame:SetClampedToScreen(true)
rebuffFrame:Hide()
AddCloseButton(rebuffFrame)

local rebuffDrag = CreateFrame("Frame", nil, rebuffFrame)
rebuffDrag:SetPoint("TOPLEFT", 0, 0)
rebuffDrag:SetPoint("TOPRIGHT", 0, 0)
rebuffDrag:SetHeight(34)
rebuffDrag:SetFrameLevel(rebuffFrame:GetFrameLevel() + 1)
rebuffDrag:EnableMouse(true)
rebuffDrag:RegisterForDrag("LeftButton")
rebuffDrag:SetScript("OnDragStart", function()
    rebuffFrame:StartMoving()
end)
rebuffDrag:SetScript("OnDragStop", function()
    rebuffFrame:StopMovingOrSizing()
end)
rebuffDrag:SetScript("OnMouseUp", function()
    rebuffFrame:StopMovingOrSizing()
end)

rebuffFrame:SetScript("OnHide", function()
    rebuffFrame:StopMovingOrSizing()
end)

local rebuffTitle = rebuffFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
rebuffTitle:SetPoint("TOP", 0, -14)
rebuffTitle:SetText("BuffBless - Rebuff")

local rebuffSubtitle = rebuffFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
rebuffSubtitle:SetPoint("TOP", rebuffTitle, "BOTTOM", 0, -6)
rebuffSubtitle:SetText("Superior: 1 casteo por clase. Normal: 1 casteo por jugador.")

local rebuffSummary = rebuffFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
rebuffSummary:SetPoint("TOP", rebuffSubtitle, "BOTTOM", 0, -4)
rebuffSummary:SetText("Sin datos")

local rebuffHeaderName = rebuffFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
rebuffHeaderName:SetPoint("TOPLEFT", 16, -66)
rebuffHeaderName:SetText("Clase / jugador")

local rebuffHeaderBuff = rebuffFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
rebuffHeaderBuff:SetPoint("TOPLEFT", 162, -66)
rebuffHeaderBuff:SetText("Buff")

local rebuffHeaderInfo = rebuffFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
rebuffHeaderInfo:SetPoint("TOPLEFT", 252, -66)
rebuffHeaderInfo:SetText("Detalle")

local rebuffHeaderCast = rebuffFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
rebuffHeaderCast:SetPoint("TOPLEFT", 400, -66)
rebuffHeaderCast:SetText("Castear")

AddHeaderBar(rebuffFrame, -62, 16, -16, 20)

local rebuffScroll = CreateFrame("ScrollFrame", nil, rebuffFrame, "UIPanelScrollFrameTemplate")
rebuffScroll:SetPoint("TOPLEFT", 12, -82)
rebuffScroll:SetPoint("BOTTOMRIGHT", -34, 44)

local rebuffContent = CreateFrame("Frame", nil, rebuffScroll)
rebuffContent:SetWidth(460)
rebuffContent:SetHeight(1)
rebuffScroll:SetScrollChild(rebuffContent)

local rebuffRows = {}
for i = 1, MAX_REBUFF_ROWS do
    local row = CreateFrame("Frame", nil, rebuffContent)
    row:SetWidth(460)
    row:SetHeight(REBUFF_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * REBUFF_ROW_HEIGHT)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)
    AddRowHover(row)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(130)
    row.name:SetJustifyH("LEFT")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(18)
    row.icon:SetHeight(18)
    row.icon:SetPoint("LEFT", 140, 0)

    row.buff = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.buff:SetPoint("LEFT", 162, 0)
    row.buff:SetWidth(80)
    row.buff:SetJustifyH("LEFT")

    row.info = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.info:SetPoint("LEFT", 252, 0)
    row.info:SetWidth(140)
    row.info:SetJustifyH("LEFT")

    row.castAnchor = CreateFrame("Frame", nil, row)
    row.castAnchor:SetWidth(22)
    row.castAnchor:SetHeight(22)
    row.castAnchor:SetPoint("LEFT", 400, 0)

    row.cast = CreateFrame("Button", nil, castHost, "SecureActionButtonTemplate")
    row.cast:SetWidth(22)
    row.cast:SetHeight(22)
    row.cast:SetPoint("CENTER", row.castAnchor, "CENTER")
    row.cast:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    row.cast:SetBackdropColor(0.05, 0.05, 0.07, 1)
    row.cast:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
    row.cast:RegisterForClicks("LeftButtonUp")
    row.cast:SetAttribute("type", "spell")

    row.cast.icon = row.cast:CreateTexture(nil, "ARTWORK")
    row.cast.icon:SetWidth(18)
    row.cast.icon:SetHeight(18)
    row.cast.icon:SetPoint("CENTER")

    row.cast:SetScript("OnEnter", function(self)
        if self.spellName then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Castear " .. self.spellName)
            GameTooltip:AddLine("en " .. tostring(self.unitName or "?"))
            GameTooltip:AddLine("Click para buffear", 0.75, 0.75, 0.75)
            GameTooltip:Show()
        end
    end)
    row.cast:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row.cast:Hide()

    rebuffRows[i] = row
end

local function GroupInfo(group)
    local total = #group.entries
    local offline, dead, range = 0, 0, 0

    for _, entry in ipairs(group.entries) do
        if entry.code == "offline" then
            offline = offline + 1
        elseif entry.code == "dead" then
            dead = dead + 1
        elseif entry.code == "range" then
            range = range + 1
        end
    end

    if group.castEntry then
        if total == 1 then
            return "1 jugador"
        end
        local blocked = offline + dead + range
        if blocked > 0 then
            return string.format("%d jugadores · %d sin casteo", total, blocked)
        end
        return string.format("%d jugadores", total)
    end

    if total == 1 then
        if offline == 1 then
            return "único offline"
        end
        if dead == 1 then
            return "único muerto"
        end
        if range == 1 then
            return "único fuera de rango"
        end
    end

    if offline == total then
        return "todos offline"
    end
    if dead == total then
        return "todos muertos"
    end
    if range == total then
        return "todos fuera de rango"
    end

    return "sin objetivo"
end

local function UpdateRebuffWindow()
    local groups = BuildRebuffGroups()
    local casts = 0

    for _, group in ipairs(groups) do
        if group.kind == "greater" then
            if group.castEntry then
                casts = casts + 1
            end
        elseif group.entry.player.unit and group.entry.code ~= "dead" and group.entry.code ~= "offline" and group.entry.code ~= "range" and group.entry.code ~= "notgroup" then
            casts = casts + 1
        end
    end

    if #groups == 0 then
        rebuffSummary:SetText("Sin faltantes.")
    else
        rebuffSummary:SetText(string.format("%d grupos | %d casteos", #groups, casts))
    end

    rebuffContent:SetHeight(math.max(#groups * REBUFF_ROW_HEIGHT, REBUFF_ROW_HEIGHT))

    for i = 1, MAX_REBUFF_ROWS do
        local row = rebuffRows[i]
        local group = groups[i]

        if group then
            if group.kind == "greater" then
                row.name:SetText(string.format("%s (%d)", PLAN_LABELS[group.class] or group.class, #group.entries))
                local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[group.class]
                if color then
                    row.name:SetTextColor(color.r, color.g, color.b)
                else
                    row.name:SetTextColor(1, 1, 1)
                end

                row.icon:SetTexture(BLESSINGS[group.buffId].icon)
                row.buff:SetText(BLESSINGS[group.buffId].label)
                row.info:SetText(GroupInfo(group))
                if group.castEntry then
                    row.info:SetTextColor(0.8, 0.8, 0.8)
                else
                    row.info:SetTextColor(1, 0.45, 0.45)
                end
                UpdateCastButton(row.cast, group.castEntry)
            else
                local entry = group.entry
                row.name:SetText(tostring(entry.player.name or "?"))
                local color = entry.player.fileName and RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.player.fileName]
                if color then
                    row.name:SetTextColor(color.r, color.g, color.b)
                else
                    row.name:SetTextColor(0.75, 0.75, 0.75)
                end

                row.icon:SetTexture(BLESSINGS[entry.buffId].normalIcon)
                row.buff:SetText(BLESSINGS[entry.buffId].label)
                row.info:SetText("normal: " .. entry.code)
                local reasonColor = REASON_COLORS[entry.code] or { 1, 1, 1 }
                row.info:SetTextColor(reasonColor[1], reasonColor[2], reasonColor[3])
                UpdateCastButton(row.cast, entry)
            end

            row:Show()
        else
            if not InCombatLockdown() then
                row.cast:Hide()
            end
            row:Hide()
        end
    end
end

rebuffFrame:SetScript("OnShow", function()
    UpdateRebuffWindow()
end)

local rebuffElapsed = 0
rebuffFrame:SetScript("OnUpdate", function(_, elapsed)
    if not main:IsShown() then
        return
    end
    rebuffElapsed = rebuffElapsed + elapsed
    if rebuffElapsed >= 1 then
        rebuffElapsed = 0
        UpdateRebuffWindow()
    end
end)

local rebuffCombatEvents = CreateFrame("Frame")
rebuffCombatEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
rebuffCombatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
rebuffCombatEvents:SetScript("OnEvent", function()
    if InCombatLockdown() then
        return
    end
    HideAllCastButtons()
    if main:IsShown() then
        castHost:Show()
    else
        castHost:Hide()
    end
    if rebuffFrame:IsShown() then
        UpdateRebuffWindow()
    end
end)

local rebuffRefreshButton = CreateFrame("Button", nil, rebuffFrame, "UIPanelButtonTemplate")
rebuffRefreshButton:SetWidth(110)
rebuffRefreshButton:SetHeight(24)
rebuffRefreshButton:SetPoint("BOTTOMLEFT", 16, 12)
rebuffRefreshButton:SetText("Actualizar")
rebuffRefreshButton:SetScript("OnClick", function()
    UpdateRebuffWindow()
end)

local closeAuxWindows

local function OpenRebuff()
    if closeAuxWindows then
        closeAuxWindows()
    end
    if SelectTab then
        SelectTab(5, true)
    end
end

local hud = CreateFrame("Frame", "BuffBlessHud", UIParent)
hud:SetWidth(300)
hud:SetHeight(58)
hud:SetFrameStrata("MEDIUM")
ApplySolidBackground(hud)
hud:SetMovable(true)
hud:EnableMouse(true)
hud:SetClampedToScreen(true)
hud:Hide()

local hudDrag = CreateFrame("Frame", nil, hud)
hudDrag:SetPoint("TOPLEFT", 0, 0)
hudDrag:SetPoint("TOPRIGHT", 0, 0)
hudDrag:SetHeight(24)
hudDrag:SetFrameLevel(hud:GetFrameLevel() + 2)
hudDrag:EnableMouse(true)
hudDrag:RegisterForDrag("LeftButton")
hudDrag:SetScript("OnDragStart", function()
    hud:StartMoving()
end)
hudDrag:SetScript("OnDragStop", function()
    hud:StopMovingOrSizing()
    local point, _, _, x, y = hud:GetPoint(1)
    if point then
        BuffBlessDB.hud.point = point
        BuffBlessDB.hud.x = x
        BuffBlessDB.hud.y = y
    end
end)
hudDrag:SetScript("OnMouseUp", function()
    hud:StopMovingOrSizing()
end)

local hudOpen = CreateFrame("Button", nil, hud)
hudOpen:SetPoint("TOPLEFT", 0, -24)
hudOpen:SetPoint("BOTTOMRIGHT", 0, 0)
hudOpen:SetFrameLevel(hud:GetFrameLevel() + 1)
hudOpen:SetScript("OnClick", function()
    SelectTab(1, true)
end)

local hudTitle = hud:CreateFontString(nil, "OVERLAY", "GameFontNormal")
hudTitle:SetPoint("TOPLEFT", 12, -8)
hudTitle:SetText("BuffBless")
hudTitle:Hide()

local hudSummary = hud:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hudSummary:SetPoint("TOPLEFT", 12, -8)
hudSummary:SetWidth(276)
hudSummary:SetJustifyH("LEFT")
hudSummary:SetText("Sin datos")

local hudRebuffButton = CreateFrame("Button", nil, hud)
hudRebuffButton:SetWidth(276)
hudRebuffButton:SetHeight(18)
hudRebuffButton:SetPoint("BOTTOMLEFT", 12, 6)
hudRebuffButton:SetFrameLevel(hud:GetFrameLevel() + 3)
hudRebuffButton:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 8,
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
hudRebuffButton:SetBackdropColor(0.10, 0.10, 0.12, 1)
hudRebuffButton:SetBackdropBorderColor(0.42, 0.36, 0.20, 1)

local hudRebuffLabel = hudRebuffButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
hudRebuffLabel:SetPoint("CENTER")
hudRebuffLabel:SetText("Abrir Mi parte")
hudRebuffLabel:SetTextColor(0.95, 0.85, 0.55)

hudRebuffButton:SetScript("OnEnter", function(self)
    self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
    self:SetBackdropColor(0.14, 0.14, 0.16, 1)
end)
hudRebuffButton:SetScript("OnLeave", function(self)
    self:SetBackdropBorderColor(0.42, 0.36, 0.20, 1)
    self:SetBackdropColor(0.10, 0.10, 0.12, 1)
end)
hudRebuffButton:SetScript("OnClick", function()
    SelectTab(1, true)
end)

local function UpdateHUD()
    if not BuffBlessUI or not BuffBlessUI.getTasks then
        hudSummary:SetText("Sin datos")
        return
    end

    local tasks = BuffBlessUI.getTasks()
    local actionable = {}
    local covered = 0
    local nextExpiry = 0

    for _, task in ipairs(tasks) do
        if task.covered then
            covered = covered + 1
            if task.minExpiry > 0 and (nextExpiry == 0 or task.minExpiry < nextExpiry) then
                nextExpiry = task.minExpiry
            end
        else
            actionable[#actionable + 1] = task
        end
    end

    if #actionable == 0 then
        if covered > 0 then
            local nextText = nextExpiry > 0 and (" · próxima " .. FormatTime(nextExpiry)) or ""
            hudSummary:SetText("✓ Todo cubierto" .. nextText)
            hudSummary:SetTextColor(0.62, 0.88, 0.62)
            hud:SetBackdropBorderColor(0.25, 0.5, 0.28, 1)
        else
            hudSummary:SetText("Sin plan personal")
            hudSummary:SetTextColor(0.75, 0.75, 0.7)
            hud:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        end
        return
    end

    local primary = actionable[1]
    local line1
    if primary.normal then
        line1 = BLESSINGS[primary.id].label .. " (normal) a " .. primary.playerName
    else
        line1 = BLESSINGS[primary.id].label .. " a " .. PLAN_LABELS[primary.class]
    end
    local line2

    if InCombatLockdown() then
        line2 = string.format("En combate · %d pendiente%s al salir", #actionable, #actionable == 1 and "" or "s")
        hud:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
        hudSummary:SetTextColor(0.8, 0.8, 0.75)
    elseif primary.castable then
        if primary.normal then
            line2 = "Buff menor de 10 min · objetivo " .. primary.candidate.name
        else
            line2 = string.format("Faltan %d · objetivo %s", primary.missing, primary.candidate.name)
        end
        hud:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
        hudSummary:SetTextColor(0.95, 0.9, 0.8)
    else
        line2 = "No se puede: " .. (primary.reason or "sin objetivo")
        hud:SetBackdropBorderColor(0.5, 0.25, 0.22, 1)
        hudSummary:SetTextColor(0.85, 0.7, 0.65)
    end

    if primary.minExpiry > 0 then
        line2 = line2 .. " · " .. FormatTime(primary.minExpiry)
    end

    hudSummary:SetText(line1 .. "\n" .. line2)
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
    local data = BuffBlessDB.hud
    hud:ClearAllPoints()
    hud:SetPoint(data.point or "TOPLEFT", UIParent, data.point or "TOPLEFT", data.x or 20, data.y or -200)
end

local hudEvents = CreateFrame("Frame")
hudEvents:RegisterEvent("ADDON_LOADED")
hudEvents:RegisterEvent("PLAYER_LOGIN")
hudEvents:SetScript("OnEvent", function(_, event, arg1)
    if (event == "ADDON_LOADED" and arg1 == ADDON_NAME) or event == "PLAYER_LOGIN" then
        EnsureDB()
        ApplyHudPosition()
        if BuffBlessDB.hud.shown ~= false then
            hud:Show()
        else
            hud:Hide()
        end
    end
end)

local CLASS_SHORT = {
    WARRIOR = "Gue",
    PALADIN = "Pal",
    PRIEST = "Sac",
    DRUID = "Dru",
    DEATHKNIGHT = "DK",
    HUNTER = "Caz",
    MAGE = "Mag",
    WARLOCK = "Bru",
    SHAMAN = "Cha",
    ROGUE = "Pic",
}

local function FormatAssignments(assign)
    local parts = {}
    for _, class in ipairs(CLASS_ORDER) do
        local id = assign and assign[class]
        if id then
            parts[#parts + 1] = (CLASS_SHORT[class] or class) .. ":" .. BLESSINGS[id].label
        end
    end
    if #parts == 0 then
        return "sin superiores"
    end
    return table.concat(parts, " · ")
end

local function BuildPaladinRows()
    PruneOthers()
    local rows = {}
    local selfName = UnitName("player") or "Tú"

    local normalCount = 0
    for _ in pairs(BuffBlessDB.normal or {}) do
        normalCount = normalCount + 1
    end

    rows[#rows + 1] = {
        name = selfName,
        assign = BuffBlessDB.assign or {},
        normalCount = normalCount,
        updated = GetTime(),
        isSelf = true,
    }

    for name, data in pairs(BuffBlessDB.others or {}) do
        rows[#rows + 1] = {
            name = name,
            assign = data.assign or {},
            normalCount = data.normalCount or 0,
            updated = data.updated or 0,
            isSelf = false,
        }
    end

    table.sort(rows, function(a, b)
        if a.isSelf ~= b.isSelf then
            return a.isSelf
        end
        return tostring(a.name) < tostring(b.name)
    end)

    return rows
end

local function CountConflicts(rows)
    local counts = {}
    for _, row in ipairs(rows) do
        for class, id in pairs(row.assign or {}) do
            local key = class .. ":" .. id
            counts[key] = (counts[key] or 0) + 1
        end
    end

    local conflicts = 0
    for _, count in pairs(counts) do
        if count > 1 then
            conflicts = conflicts + 1
        end
    end
    return conflicts
end

local paladinsFrame = CreateFrame("Frame", "BuffBlessPaladinsFrame", UIParent)
local restorePlanOnPaladinsClose = false
local restoreMainOnPaladinsClose = false
paladinsFrame:SetWidth(520)
paladinsFrame:SetHeight(420)
paladinsFrame:SetPoint("CENTER")
paladinsFrame:SetFrameStrata("DIALOG")
ApplySolidBackground(paladinsFrame)
paladinsFrame:SetMovable(true)
paladinsFrame:EnableMouse(true)
paladinsFrame:SetClampedToScreen(true)
paladinsFrame:Hide()
AddCloseButton(paladinsFrame)

local paladinsDrag = CreateFrame("Frame", nil, paladinsFrame)
paladinsDrag:SetPoint("TOPLEFT", 0, 0)
paladinsDrag:SetPoint("TOPRIGHT", 0, 0)
paladinsDrag:SetHeight(34)
paladinsDrag:SetFrameLevel(paladinsFrame:GetFrameLevel() + 1)
paladinsDrag:EnableMouse(true)
paladinsDrag:RegisterForDrag("LeftButton")
paladinsDrag:SetScript("OnDragStart", function()
    paladinsFrame:StartMoving()
end)
paladinsDrag:SetScript("OnDragStop", function()
    paladinsFrame:StopMovingOrSizing()
end)
paladinsDrag:SetScript("OnMouseUp", function()
    paladinsFrame:StopMovingOrSizing()
end)

paladinsFrame:SetScript("OnHide", function()
    paladinsFrame:StopMovingOrSizing()
end)

local paladinsTitle = paladinsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
paladinsTitle:SetPoint("TOP", 0, -14)
paladinsTitle:SetText("BuffBless - Paladines")

local paladinsSubtitle = paladinsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
paladinsSubtitle:SetPoint("TOP", paladinsTitle, "BOTTOM", 0, -6)
paladinsSubtitle:SetText("Superiores de cada paladin y cantidad de normales.")

local paladinsSummary = paladinsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
paladinsSummary:SetPoint("TOP", paladinsSubtitle, "BOTTOM", 0, -4)
paladinsSummary:SetText("Sin datos")

local paladinsHeaderName = paladinsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
paladinsHeaderName:SetPoint("TOPLEFT", 16, -66)
paladinsHeaderName:SetText("Paladin")

local paladinsHeaderPlan = paladinsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
paladinsHeaderPlan:SetPoint("TOPLEFT", 120, -66)
paladinsHeaderPlan:SetText("Plan")

local paladinsHeaderNorm = paladinsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
paladinsHeaderNorm:SetPoint("TOPLEFT", 380, -66)
paladinsHeaderNorm:SetText("Norm.")

local paladinsHeaderSeen = paladinsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
paladinsHeaderSeen:SetPoint("TOPLEFT", 426, -66)
paladinsHeaderSeen:SetText("Visto")

AddHeaderBar(paladinsFrame, -62, 16, -16, 20)

local paladinsScroll = CreateFrame("ScrollFrame", nil, paladinsFrame, "UIPanelScrollFrameTemplate")
paladinsScroll:SetPoint("TOPLEFT", 12, -82)
paladinsScroll:SetPoint("BOTTOMRIGHT", -34, 8)

local paladinsContent = CreateFrame("Frame", nil, paladinsScroll)
paladinsContent:SetWidth(460)
paladinsContent:SetHeight(1)
paladinsScroll:SetScrollChild(paladinsContent)

local paladinsRows = {}
for i = 1, 40 do
    local row = CreateFrame("Frame", nil, paladinsContent)
    row:SetWidth(460)
    row:SetHeight(30)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * 30)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)
    AddRowHover(row)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(110)
    row.name:SetJustifyH("LEFT")

    row.plan = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.plan:SetPoint("LEFT", 120, 0)
    row.plan:SetWidth(250)
    row.plan:SetJustifyH("LEFT")

    row.norm = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.norm:SetPoint("LEFT", 380, 0)
    row.norm:SetWidth(40)
    row.norm:SetJustifyH("LEFT")
    row.norm:SetTextColor(0.75, 0.75, 0.75)

    row.seen = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.seen:SetPoint("LEFT", 426, 0)
    row.seen:SetWidth(30)
    row.seen:SetJustifyH("LEFT")
    row.seen:SetTextColor(0.6, 0.6, 0.6)

    paladinsRows[i] = row
end

local function UpdatePaladinsWindow()
    local rows = BuildPaladinRows()
    local conflicts = CountConflicts(rows)

    if #rows == 1 then
        paladinsSummary:SetText("Solo tú")
    else
        local paladinWord = "paladines"
        local conflictWord = (conflicts == 1) and "conflicto" or "conflictos"
        paladinsSummary:SetText(string.format("%d %s | %d %s", #rows, paladinWord, conflicts, conflictWord))
    end

    paladinsContent:SetHeight(math.max(#rows * 30, 30))

    for i = 1, #paladinsRows do
        local row = paladinsRows[i]
        local data = rows[i]

        if data then
            local label = data.isSelf and ("Tú (" .. data.name .. ")") or data.name
            row.name:SetText(label)

            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS.PALADIN
            if color then
                row.name:SetTextColor(color.r, color.g, color.b)
            else
                row.name:SetTextColor(0.96, 0.55, 0.73)
            end

            row.plan:SetText(FormatAssignments(data.assign))
            row.norm:SetText("N:" .. tostring(data.normalCount))

            local age = math.max(0, GetTime() - (data.updated or GetTime()))
            if data.isSelf or age < 60 then
                row.seen:SetText("ahora")
            elseif age < 180 then
                row.seen:SetText(string.format("%dm", math.floor(age / 60)))
            else
                row.seen:SetText("viejo")
            end

            row:Show()
        else
            row:Hide()
        end
    end
end

paladinsFrame:SetScript("OnShow", function()
    UpdatePaladinsWindow()
end)

local paladinsElapsed = 0
paladinsFrame:SetScript("OnUpdate", function(_, elapsed)
    paladinsElapsed = paladinsElapsed + elapsed
    if paladinsElapsed >= 1 then
        paladinsElapsed = 0
        UpdatePaladinsWindow()
    end
end)

local paladinsRefreshButton = CreateFrame("Button", nil, paladinsFrame, "UIPanelButtonTemplate")
paladinsRefreshButton:SetWidth(110)
paladinsRefreshButton:SetHeight(24)
paladinsRefreshButton:SetPoint("BOTTOMLEFT", 16, 12)
paladinsRefreshButton:SetText("Actualizar")
paladinsRefreshButton:SetScript("OnClick", function()
    BroadcastPlan(true)
    UpdatePaladinsWindow()
end)

local function OpenPaladins()
    if SelectTab then
        SelectTab(6, true)
    end
end

local planPaladinsButton = CreateFrame("Button", nil, planFrame, "UIPanelButtonTemplate")
planPaladinsButton:SetWidth(100)
planPaladinsButton:SetHeight(24)
planPaladinsButton:SetPoint("BOTTOMLEFT", 112, 12)
planPaladinsButton:SetText("Paladines")
planPaladinsButton:SetScript("OnClick", function()
    OpenPaladins()
end)

local function BuildCasterRows()
    local grouped = {}
    local total = 0
    local selfName = UnitName("player")
    local scan = GetScan()

    for _, player in ipairs(scan.roster) do
        local buffs = scan.byName[player.name] or {}
        for id, data in pairs(buffs) do
            local caster = CasterName(data.caster)
            local kind = data.greater and "greater" or "normal"
            local key = caster .. ":" .. id .. ":" .. kind
            local row = grouped[key]

            if not row then
                row = {
                    caster = caster,
                    buffId = id,
                    kind = kind,
                    count = 0,
                    isSelf = (caster == selfName),
                }
                grouped[key] = row
            end

            row.count = row.count + 1
            total = total + 1
        end
    end

    local rows = {}
    for _, row in pairs(grouped) do
        rows[#rows + 1] = row
    end

    table.sort(rows, function(a, b)
        if a.isSelf ~= b.isSelf then
            return a.isSelf
        end
        if a.caster ~= b.caster then
            return tostring(a.caster) < tostring(b.caster)
        end
        if (BUFF_INDEX[a.buffId] or 99) ~= (BUFF_INDEX[b.buffId] or 99) then
            return (BUFF_INDEX[a.buffId] or 99) < (BUFF_INDEX[b.buffId] or 99)
        end
        return a.kind < b.kind
    end)

    return rows, total
end

local castersFrame = CreateFrame("Frame", "BuffBlessCastersFrame", UIParent)
local restorePlanOnCastersClose = false
local restoreMainOnCastersClose = false
castersFrame:SetWidth(520)
castersFrame:SetHeight(420)
castersFrame:SetPoint("CENTER", -20, 0)
castersFrame:SetFrameStrata("DIALOG")
ApplySolidBackground(castersFrame)
castersFrame:SetMovable(true)
castersFrame:EnableMouse(true)
castersFrame:SetClampedToScreen(true)
castersFrame:Hide()
AddCloseButton(castersFrame)

local castersDrag = CreateFrame("Frame", nil, castersFrame)
castersDrag:SetPoint("TOPLEFT", 0, 0)
castersDrag:SetPoint("TOPRIGHT", 0, 0)
castersDrag:SetHeight(34)
castersDrag:SetFrameLevel(castersFrame:GetFrameLevel() + 1)
castersDrag:EnableMouse(true)
castersDrag:RegisterForDrag("LeftButton")
castersDrag:SetScript("OnDragStart", function()
    castersFrame:StartMoving()
end)
castersDrag:SetScript("OnDragStop", function()
    castersFrame:StopMovingOrSizing()
end)
castersDrag:SetScript("OnMouseUp", function()
    castersFrame:StopMovingOrSizing()
end)

castersFrame:SetScript("OnHide", function()
    castersFrame:StopMovingOrSizing()
end)

local castersTitle = castersFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
castersTitle:SetPoint("TOP", 0, -14)
castersTitle:SetText("BuffBless - Buffeadores")

local castersSubtitle = castersFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
castersSubtitle:SetPoint("TOP", castersTitle, "BOTTOM", 0, -6)
castersSubtitle:SetText("Quién tiene puesto cada buff ahora. No requiere su addon.")

local castersSummary = castersFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
castersSummary:SetPoint("TOP", castersSubtitle, "BOTTOM", 0, -4)
castersSummary:SetText("Sin datos")

local castersHeaderName = castersFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
castersHeaderName:SetPoint("TOPLEFT", 16, -66)
castersHeaderName:SetText("Buffeador")

local castersHeaderBuff = castersFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
castersHeaderBuff:SetPoint("TOPLEFT", 170, -66)
castersHeaderBuff:SetText("Buff")

local castersHeaderCount = castersFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
castersHeaderCount:SetPoint("TOPLEFT", 360, -66)
castersHeaderCount:SetText("Jugadores")

AddHeaderBar(castersFrame, -62, 16, -16, 20)

local castersScroll = CreateFrame("ScrollFrame", nil, castersFrame, "UIPanelScrollFrameTemplate")
castersScroll:SetPoint("TOPLEFT", 12, -82)
castersScroll:SetPoint("BOTTOMRIGHT", -34, 8)

local castersContent = CreateFrame("Frame", nil, castersScroll)
castersContent:SetWidth(460)
castersContent:SetHeight(1)
castersScroll:SetScrollChild(castersContent)

BuffBlessCastersRows = {}
for i = 1, 40 do
    local row = CreateFrame("Frame", nil, castersContent)
    row:SetWidth(460)
    row:SetHeight(30)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * 30)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)
    AddRowHover(row)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(150)
    row.name:SetJustifyH("LEFT")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(18)
    row.icon:SetHeight(18)
    row.icon:SetPoint("LEFT", 170, 0)

    row.buff = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.buff:SetPoint("LEFT", 194, 0)
    row.buff:SetWidth(130)
    row.buff:SetJustifyH("LEFT")

    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.count:SetPoint("LEFT", 360, 0)
    row.count:SetWidth(50)
    row.count:SetJustifyH("LEFT")
    row.count:SetTextColor(0.8, 0.8, 0.8)

    BuffBlessCastersRows[i] = row
end

local function UpdateCastersWindow()
    local rows, total = BuildCasterRows()
    local word = (#rows == 1) and "buffeador" or "buffeadores"
    castersSummary:SetText(string.format("%d %s | %d auras", #rows, word, total))
    castersContent:SetHeight(math.max(#rows * 30, 30))

    for i = 1, #BuffBlessCastersRows do
        local row = BuffBlessCastersRows[i]
        local data = rows[i]

        if data then
            row.name:SetText(data.isSelf and "Tú" or tostring(data.caster))

            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS.PALADIN
            if color then
                row.name:SetTextColor(color.r, color.g, color.b)
            else
                row.name:SetTextColor(0.96, 0.55, 0.73)
            end

            row.icon:SetTexture(data.kind == "normal" and BLESSINGS[data.buffId].normalIcon or BLESSINGS[data.buffId].icon)
            row.buff:SetText(BLESSINGS[data.buffId].label .. (data.kind == "normal" and " (N)" or ""))
            row.count:SetText(tostring(data.count))
            row:Show()
        else
            row:Hide()
        end
    end
end

castersFrame:SetScript("OnShow", function()
    UpdateCastersWindow()
end)

BuffBlessCastersElapsed = 0
castersFrame:SetScript("OnUpdate", function(_, elapsed)
    BuffBlessCastersElapsed = BuffBlessCastersElapsed + elapsed
    if BuffBlessCastersElapsed >= 1 then
        BuffBlessCastersElapsed = 0
        UpdateCastersWindow()
    end
end)

BuffBlessCastersRefreshButton = CreateFrame("Button", nil, castersFrame, "UIPanelButtonTemplate")
BuffBlessCastersRefreshButton:SetWidth(110)
BuffBlessCastersRefreshButton:SetHeight(24)
BuffBlessCastersRefreshButton:SetPoint("BOTTOMLEFT", 16, 12)
BuffBlessCastersRefreshButton:SetText("Actualizar")
BuffBlessCastersRefreshButton:SetScript("OnClick", function()
    UpdateCastersWindow()
end)

local function OpenCasters()
    if SelectTab then
        SelectTab(7, true)
    end
end

BuffBlessPlanCastersButton = CreateFrame("Button", nil, planFrame, "UIPanelButtonTemplate")
BuffBlessPlanCastersButton:SetWidth(100)
BuffBlessPlanCastersButton:SetHeight(24)
BuffBlessPlanCastersButton:SetPoint("BOTTOMLEFT", 218, 12)
BuffBlessPlanCastersButton:SetText("Buffeadores")
BuffBlessPlanCastersButton:SetScript("OnClick", function()
    OpenCasters()
end)

closeAuxWindows = function()
    if paladinsFrame:IsShown() then
        paladinsFrame:Hide()
    end
    if castersFrame:IsShown() then
        castersFrame:Hide()
    end
end

local function BuildBoard()
local boardFrame = CreateFrame("Frame", nil, pageHost)
boardFrame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 68, 0)
boardFrame:SetWidth(520)
boardFrame:SetHeight(424)
boardFrame:Hide()

local UpdateBoard

boardFrame.headerName = boardFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
boardFrame.headerName:SetPoint("TOPLEFT", 16, -8)
boardFrame.headerName:SetText("Clase")

boardFrame.headerIcons = {}
for index, id in ipairs(BUFF_ORDER) do
    local buffId = id
    local icon = CreateFrame("Frame", nil, boardFrame)
    icon:SetWidth(30)
    icon:SetHeight(30)
    icon:SetPoint("TOPLEFT", 290 + (index - 1) * 52, -3)
    icon:EnableMouse(true)
    icon:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    icon:SetBackdropColor(0.05, 0.05, 0.07, 1)
    icon:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetWidth(24)
    icon.texture:SetHeight(24)
    icon.texture:SetPoint("CENTER")
    icon.texture:SetTexture(BLESSINGS[buffId].icon)

    icon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(BLESSINGS[buffId].label)
        GameTooltip:AddLine("Bendición")
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    boardFrame.headerIcons[buffId] = icon
end

local boardRows = {}
local boardNext
local boardElapsed = 0

for index, class in ipairs(CLASS_ORDER) do
    local classToken = class
    local row = CreateFrame("Frame", nil, boardFrame)
    row:SetPoint("TOPLEFT", 10, -34 - (index - 1) * 34)
    row:SetWidth(500)
    row:SetHeight(32)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.baseAlpha = (index % 2 == 0) and 0.03 or 0.055
    row.bg:SetTexture(1, 1, 1, row.baseAlpha)
    AddRowHover(row)

    row.classIcon = row:CreateTexture(nil, "ARTWORK")
    row.classIcon:SetWidth(20)
    row.classIcon:SetHeight(20)
    row.classIcon:SetPoint("LEFT", 6, 0)
    local classCoords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if classCoords then
        row.classIcon:SetTexture(CLASS_ICON_TEXTURE)
        row.classIcon:SetTexCoord(classCoords[1], classCoords[2], classCoords[3], classCoords[4])
    else
        row.classIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("LEFT", 32, 0)
    row.name:SetWidth(230)
    row.name:SetText(PLAN_LABELS[class])
    row.name:SetTextColor(0.95, 0.86, 0.6)

    row.cells = {}
    for slotIndex, id in ipairs(BUFF_ORDER) do
        local buffId = id
        local cell = CreateFrame("Button", nil, row)
        cell:SetWidth(50)
        cell:SetHeight(30)
        cell:SetPoint("LEFT", 280 + (slotIndex - 1) * 52, 0)
        cell:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 8,
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        cell:SetBackdropColor(0.05, 0.05, 0.07, 1)
        cell:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetWidth(22)
        cell.icon:SetHeight(22)
        cell.icon:SetPoint("LEFT", 4, 0)
        cell.icon:SetTexture(BLESSINGS[buffId].icon)

        cell.glow = cell:CreateTexture(nil, "OVERLAY")
        cell.glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        cell.glow:SetAllPoints(cell)
        cell.glow:SetBlendMode("ADD")
        cell.glow:SetAlpha(0)

        cell.time = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell.time:SetPoint("TOPRIGHT", -2, -1)
        cell.time:SetText("")
        cell.time:SetTextColor(0.7, 0.7, 0.65)

        cell.count = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell.count:SetPoint("BOTTOMRIGHT", -2, 1)
        cell.count:SetText("")
        cell.count:SetTextColor(0.9, 0.9, 0.9)

        cell:SetScript("OnClick", function()
            EnsureDB()
            if BuffBlessDB.mine[classToken] == buffId then
                BuffBlessDB.mine[classToken] = nil
            else
                BuffBlessDB.mine[classToken] = buffId
            end
            UpdateBoard()
        end)

        cell:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(BLESSINGS[buffId].label)
            GameTooltip:AddLine(PLAN_LABELS[classToken])
            GameTooltip:AddLine("Click para asignarte esta bendición")
            GameTooltip:Show()
        end)

        cell:SetScript("OnLeave", function(self)
            UpdateBoard()
            GameTooltip:Hide()
        end)

        row.cells[buffId] = cell
    end

    boardRows[class] = row
end

boardNext = boardFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
boardNext:SetPoint("BOTTOM", 0, 42)
boardNext:SetWidth(480)
boardNext:SetJustifyH("CENTER")
boardNext:SetText("Click en una bendición de una clase")

local boardCast = CreateFrame("Button", nil, castHost, "SecureActionButtonTemplate")
boardCast:SetWidth(120)
boardCast:SetHeight(22)
boardCast:SetPoint("BOTTOM", boardFrame, "BOTTOM", 0, 10)
boardCast:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 8,
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
boardCast:SetBackdropColor(0.08, 0.08, 0.1, 1)
boardCast:SetBackdropBorderColor(0.55, 0.5, 0.2, 1)
boardCast:RegisterForClicks("LeftButtonUp")
boardCast:SetAttribute("type", "spell")

boardCast.label = boardCast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
boardCast.label:SetPoint("CENTER")
boardCast.label:SetText("Castear")

boardCast:SetScript("OnEnter", function(self)
    if self.spellName then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Castear " .. self.spellName)
        GameTooltip:AddLine("en " .. tostring(self.unitName or "?"))
        GameTooltip:AddLine("Click para buffear", 0.75, 0.75, 0.75)
        GameTooltip:Show()
    end
end)
boardCast:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)
boardCast:Hide()

UpdateBoard = function()
    if not main:IsShown() then
        return
    end

    local scan = GetScan()
    local members = {}
    local covered = {}
    local expiry = {}

    for _, player in ipairs(scan.roster) do
        local class = player.fileName
        members[class] = (members[class] or 0) + 1
        covered[class] = covered[class] or {}
        expiry[class] = expiry[class] or {}
        local buffs = scan.byName[player.name] or {}
        for id, data in pairs(buffs) do
            covered[class][id] = (covered[class][id] or 0) + 1
            local exp = data.expiration or 0
            if exp > 0 and (not expiry[class][id] or exp < expiry[class][id]) then
                expiry[class][id] = exp
            end
        end
    end

    local nextText = "Click en el icono de una bendición dentro de la fila de la clase."
    local nextEntry
    local bestMissing = 0

    for _, class in ipairs(CLASS_ORDER) do
        local total = members[class] or 0
        local selectedId = BuffBlessDB.mine[class]
        local row = boardRows[class]
        row.bg:SetTexture(1, 1, 1, selectedId and 0.09 or row.baseAlpha)
        for _, id in ipairs(BUFF_ORDER) do
            local cell = boardRows[class].cells[id]
            local count = (covered[class] and covered[class][id]) or 0
            local selected = (selectedId == id)
            local minExpiry = (expiry[class] and expiry[class][id]) or 0
            local seconds = 0
            if minExpiry > 0 then
                seconds = minExpiry - GetTime()
            end

            cell.icon:SetAlpha(selected and 1 or (count > 0 and 1 or 0.3))
            cell.glow:SetAlpha(selected and 0.7 or 0)
            cell.count:SetText(total > 0 and (count .. "/" .. total) or "0")
            if count > 0 and minExpiry > 0 then
                cell.time:SetText(FormatTime(minExpiry))
                if seconds <= 60 then
                    cell.time:SetTextColor(1, 0.3, 0.3)
                elseif seconds <= 300 then
                    cell.time:SetTextColor(1, 0.75, 0.25)
                else
                    cell.time:SetTextColor(0.8, 0.8, 0.75)
                end
            else
                cell.time:SetText("")
            end

            if selected then
                cell:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
            elseif count > 0 and seconds > 0 and seconds <= 300 then
                cell:SetBackdropBorderColor(0.65, 0.45, 0.15, 1)
            elseif count > 0 then
                cell:SetBackdropBorderColor(0.2, 0.45, 0.2, 1)
            else
                cell:SetBackdropBorderColor(0.35, 0.2, 0.2, 1)
            end

            if selected and total > 0 and count < total then
                local missing = total - count
                if missing > bestMissing then
                    bestMissing = missing
                    local candidate
                    for _, player in ipairs(scan.roster) do
                        if player.fileName == class and not UnitIsDeadOrGhost(player.unit) then
                            local playerBuffs = scan.byName[player.name] or {}
                            if not playerBuffs[id] and not IsOutOfRange(player, id) then
                                candidate = player
                                break
                            end
                        end
                    end
                    nextEntry = candidate and { player = candidate, id = id } or nil
                    nextText = string.format(
                        "Mi próxima acción: %s a %s (%d/%d)%s%s",
                        BLESSINGS[id].label,
                        PLAN_LABELS[class],
                        count,
                        total,
                        minExpiry > 0 and (" · vence " .. FormatTime(minExpiry)) or "",
                        candidate and "" or " · sin objetivo en rango"
                    )
                end
            end
        end
    end

    if bestMissing == 0 then
        local hasPlan = false
        for _, class in ipairs(CLASS_ORDER) do
            if BuffBlessDB.mine[class] then
                hasPlan = true
                break
            end
        end
        if hasPlan then
            nextText = "Mi plan está cubierto."
        end
    end

    if boardCast then
        if not nextEntry or InCombatLockdown() then
            boardCast:Hide()
        else
            local spellID = BLESSINGS[nextEntry.id].spells[2]
            local spellName = GetSpellInfo(spellID)
            if spellName and (not IsSpellKnown or IsSpellKnown(spellID)) then
                boardCast:SetAttribute("spell", spellName)
                boardCast:SetAttribute("unit", nextEntry.player.unit)
                boardCast.spellName = spellName
                boardCast.unitName = nextEntry.player.name
                boardCast:Show()
            else
                boardCast:Hide()
            end
        end
    end

    boardNext:SetText(nextText)
end

boardFrame:SetScript("OnShow", function()
    UpdateBoard()
end)
boardFrame:SetScript("OnHide", function()
    boardCast:Hide()
end)
boardFrame:SetScript("OnUpdate", function(_, elapsed)
    if not main:IsShown() then
        return
    end
    boardElapsed = boardElapsed + elapsed
    if boardElapsed >= 1 then
        boardElapsed = 0
        UpdateBoard()
    end
end)

BuffBlessBoard = { frame = boardFrame, cast = boardCast }
end

BuildBoard()

local function BuildNewUI()
    BuffBlessUI = {}

    local function NewPage(width, height)
        local frame = CreateFrame("Frame", nil, pageHost)
        frame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 8, 0)
        frame:SetWidth(width or 640)
        frame:SetHeight(height or 424)
        frame:Hide()
        return frame
    end

    local part = NewPage()
    BuffBlessUI.part = part

    part.primary = CreateFrame("Frame", nil, part)
    part.primary:SetPoint("TOPLEFT", 6, -4)
    part.primary:SetPoint("TOPRIGHT", -6, -4)
    part.primary:SetHeight(96)
    part.primary:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    part.primary:SetBackdropColor(0.08, 0.07, 0.05, 1)
    part.primary:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)

    part.primary.icon = part.primary:CreateTexture(nil, "ARTWORK")
    part.primary.icon:SetWidth(44)
    part.primary.icon:SetHeight(44)
    part.primary.icon:SetPoint("LEFT", 14, 0)

    part.primary.title = part.primary:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    part.primary.title:SetPoint("TOPLEFT", 72, -14)
    part.primary.title:SetText("")

    part.primary.detail = part.primary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.primary.detail:SetPoint("TOPLEFT", 72, -38)
    part.primary.detail:SetText("")

    part.primary.time = part.primary:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    part.primary.time:SetPoint("TOPRIGHT", -14, -14)
    part.primary.time:SetText("")

    part.cast = CreateFrame("Button", "BuffBlessPartCast", castHost, "SecureActionButtonTemplate")
    part.cast:SetWidth(150)
    part.cast:SetHeight(30)
    part.cast:SetPoint("BOTTOMRIGHT", part.primary, "BOTTOMRIGHT", -12, 10)
    part.cast:SetFrameStrata("DIALOG")
    part.cast:SetFrameLevel(100)
    part.cast:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    part.cast:SetBackdropColor(0.2, 0.16, 0.06, 1)
    part.cast:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
    part.cast:RegisterForClicks("LeftButtonUp")
    part.cast:SetAttribute("type", "spell")
    part.cast.label = part.cast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    part.cast.label:SetPoint("CENTER")
    part.cast.label:SetText("Castear")
    part.cast:SetScript("OnEnter", function(self)
        if self.spellName then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Castear " .. self.spellName)
            GameTooltip:AddLine("en " .. tostring(self.unitName or "?"))
            GameTooltip:AddLine("También podés asignarle una tecla en Key Bindings > BuffBless.", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
    end)
    part.cast:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    part.cast:Hide()

    part.rows = {}
    for index = 1, 4 do
        local row = CreateFrame("Frame", nil, part)
        row:SetPoint("TOPLEFT", 6, -108 - (index - 1) * 44)
        row:SetWidth(628)
        row:SetHeight(38)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, 0.04)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetWidth(24)
        row.icon:SetHeight(24)
        row.icon:SetPoint("LEFT", 8, 0)

        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.title:SetPoint("LEFT", 40, 0)
        row.title:SetWidth(250)

        row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.detail:SetPoint("LEFT", 292, 0)
        row.detail:SetWidth(230)

        row.time = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.time:SetPoint("RIGHT", -8, 0)
        row.time:SetWidth(64)
        row.time:SetJustifyH("RIGHT")

        part.rows[index] = row
    end

    part.empty = part:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    part.empty:SetPoint("CENTER", 0, 40)
    part.empty:SetWidth(520)
    part.empty:SetJustifyH("CENTER")
    part.empty:SetText("No tenés un plan personal todavía.")

    part.emptyButton = CreateFrame("Button", nil, part, "OptionsButtonTemplate")
    part.emptyButton:SetWidth(140)
    part.emptyButton:SetHeight(24)
    part.emptyButton:SetPoint("TOP", part.empty, "BOTTOM", 0, -14)
    part.emptyButton:SetText("Cargar plan")
    part.emptyButton:SetScript("OnClick", function()
        SelectTab(2)
    end)

    part.covered = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.covered:SetPoint("BOTTOMLEFT", 10, 10)
    part.covered:SetText("")

    part.combat = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.combat:SetPoint("BOTTOMRIGHT", -10, 10)
    part.combat:SetText("")

    local function ListNames(names)
        if #names == 0 then
            return ""
        elseif #names == 1 then
            return names[1]
        elseif #names == 2 then
            return names[1] .. " y " .. names[2]
        end
        return names[1] .. ", " .. names[2] .. " y " .. (#names - 2) .. " más"
    end

    local function BuildPartTasks()
        local scan = GetScan()
        local tasks = {}

        for _, class in ipairs(CLASS_ORDER) do
            local id = BuffBlessDB.mine[class]
            if id then
                local total = 0
                local count = 0
                local minExpiry = 0
                local candidate = nil
                local dead = 0
                local out = 0
                local offline = 0
                local deadNames = {}
                local outNames = {}
                local offlineNames = {}

                for _, player in ipairs(scan.roster) do
                    if player.fileName == class then
                        total = total + 1
                        local buffs = scan.byName[player.name] or {}
                        local data = buffs[id]
                        if data then
                            count = count + 1
                            local exp = data.expiration or 0
                            if exp > 0 and (minExpiry == 0 or exp < minExpiry) then
                                minExpiry = exp
                            end
                        elseif player.isOffline then
                            offline = offline + 1
                            offlineNames[#offlineNames + 1] = player.name
                        elseif UnitIsDeadOrGhost(player.unit) then
                            dead = dead + 1
                            deadNames[#deadNames + 1] = player.name
                        elseif IsOutOfRange(player, id) then
                            out = out + 1
                            outNames[#outNames + 1] = player.name
                        elseif not candidate then
                            candidate = player
                        end
                    end
                end

                if total > 0 then
                    local missing = total - count
                    local task = {
                        class = class,
                        id = id,
                        total = total,
                        count = count,
                        missing = missing,
                        minExpiry = minExpiry,
                        candidate = candidate,
                        dead = dead,
                        out = out,
                        offline = offline,
                        deadNames = deadNames,
                        outNames = outNames,
                        offlineNames = offlineNames,
                        covered = (missing == 0),
                    }

                    if not task.covered then
                        if candidate then
                            task.castable = true
                        else
                            if offline >= missing then
                                task.reason = ListNames(offlineNames) .. " desconectado" .. (offline == 1 and "" or "s")
                            elseif dead >= missing then
                                task.reason = "todos muertos"
                            elseif out >= missing then
                                task.reason = "nadie en rango"
                            elseif offline > 0 and dead > 0 then
                                task.reason = "desconectados y muertos"
                            elseif offline > 0 and out > 0 then
                                task.reason = "desconectados y fuera de rango"
                            elseif dead > 0 and out > 0 then
                                task.reason = "muertos y fuera de rango"
                            elseif offline > 0 then
                                task.reason = "hay desconectados"
                            elseif dead > 0 then
                                task.reason = "hay muertos"
                            elseif out > 0 then
                                task.reason = "hay gente fuera de rango"
                            else
                                task.reason = "sin objetivo disponible"
                            end
                        end
                    end

                    tasks[#tasks + 1] = task
                end
            end
        end

        for playerName, id in pairs(BuffBlessDB.normal or {}) do
            local player = nil
            for _, candidate in ipairs(scan.roster) do
                if string.lower(candidate.name or "") == string.lower(playerName) then
                    player = candidate
                    break
                end
            end

            if player then
                local buffs = scan.byName[player.name] or {}
                if not buffs[id] then
                    local task = {
                        class = player.fileName,
                        id = id,
                        total = 1,
                        count = 0,
                        missing = 1,
                        minExpiry = 0,
                        normal = true,
                        playerName = player.name,
                        covered = false,
                    }
                    if player.isOffline then
                        task.reason = tostring(player.name) .. " desconectado"
                    elseif UnitIsDeadOrGhost(player.unit) then
                        task.reason = "muerto"
                    elseif IsOutOfRange(player, id) then
                        task.reason = "fuera de rango"
                    else
                        task.candidate = player
                        task.castable = true
                    end
                    tasks[#tasks + 1] = task
                end
            end
        end

        table.sort(tasks, function(a, b)
            if a.covered ~= b.covered then
                return not a.covered
            end
            if a.castable ~= b.castable then
                return a.castable and true or false
            end
            local sa = a.minExpiry > 0 and (a.minExpiry - GetTime()) or 9999
            local sb = b.minExpiry > 0 and (b.minExpiry - GetTime()) or 9999
            if sa ~= sb then
                return sa < sb
            end
            return a.missing > b.missing
        end)

        return tasks
    end

    BuffBlessUI.getTasks = BuildPartTasks

    local function UpdatePart()
        if not main:IsShown() then
            part.cast:Hide()
            return
        end

        local tasks = BuildPartTasks()
        local actionable = {}
        local coveredCount = 0
        local nextExpiry = 0

        for _, task in ipairs(tasks) do
            if task.covered then
                coveredCount = coveredCount + 1
                if task.minExpiry > 0 and (nextExpiry == 0 or task.minExpiry < nextExpiry) then
                    nextExpiry = task.minExpiry
                end
            else
                actionable[#actionable + 1] = task
            end
        end

        part.primary:Hide()
        for _, row in ipairs(part.rows) do
            row:Hide()
        end
        part.cast:Hide()

        if #actionable == 0 then
            part.empty:Show()
            if coveredCount == 0 then
                part.emptyButton:Show()
            else
                part.emptyButton:Hide()
            end
            part.empty:SetText(coveredCount > 0 and "Todo cubierto." or "No tenés un plan personal todavía.")
            part.covered:SetText("")
        else
            part.empty:Hide()
            part.emptyButton:Hide()

            local primary = actionable[1]
            part.primary:Show()
            part.primary.icon:SetTexture(BLESSINGS[primary.id].icon)
            if primary.normal then
                part.primary.title:SetText(BLESSINGS[primary.id].label .. " (normal) a " .. primary.playerName)
            else
                part.primary.title:SetText(BLESSINGS[primary.id].label .. " a " .. PLAN_LABELS[primary.class])
            end
            part.primary.time:SetText(primary.minExpiry > 0 and FormatTime(primary.minExpiry) or "")

            if primary.castable then
                local extra = ""
                if (primary.offline or 0) > 0 then
                    extra = extra .. " · " .. ListNames(primary.offlineNames or {}) .. " desconectado" .. (primary.offline == 1 and "" or "s")
                end
                if (primary.dead or 0) > 0 then
                    extra = extra .. " · " .. ListNames(primary.deadNames or {}) .. " muerto" .. (primary.dead == 1 and "" or "s")
                end
                if (primary.out or 0) > 0 then
                    extra = extra .. " · " .. ListNames(primary.outNames or {}) .. " fuera de rango"
                end

                if primary.normal then
                    part.primary.detail:SetText("Buff menor de 10 min · objetivo " .. primary.candidate.name .. extra)
                else
                    part.primary.detail:SetText(string.format("%d de %s sin buff · objetivo %s%s", primary.missing, PLAN_LABELS[primary.class], primary.candidate.name, extra))
                end
                part.primary.detail:SetTextColor(0.95, 0.8, 0.55)
                part.primary:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
                part.primary.icon:SetAlpha(1)

                if not InCombatLockdown() then
                    local normalID = BLESSINGS[primary.id].spells[1]
                    local greaterID = BLESSINGS[primary.id].spells[2]
                    local normalKnown = not IsSpellKnown or IsSpellKnown(normalID)
                    local greaterKnown = not IsSpellKnown or IsSpellKnown(greaterID)
                    local castID
                    local castMenor = false

                    if primary.normal then
                        if normalKnown then
                            castID = normalID
                            castMenor = true
                        end
                    elseif greaterKnown then
                        castID = greaterID
                    elseif normalKnown then
                        castID = normalID
                        castMenor = true
                        part.primary.detail:SetText("No tenés la mayor; se usará la menor de 10 min · objetivo " .. primary.candidate.name)
                    end

                    local spellName = castID and GetSpellInfo(castID) or nil
                    if spellName then
                        part.cast:SetAttribute("spell", spellName)
                        part.cast:SetAttribute("unit", primary.candidate.unit)
                        part.cast.spellName = spellName
                        part.cast.unitName = primary.candidate.name
                        part.cast.label:SetText(castMenor and "Castear menor" or "Castear")
                        part.cast:Show()
                    else
                        part.primary.detail:SetText("No conocés " .. BLESSINGS[primary.id].label .. " mayor ni menor.")
                        part.primary.detail:SetTextColor(0.85, 0.65, 0.6)
                    end
                end
            else
                local blocked = primary.reason or "sin objetivo"
                if (primary.out or 0) >= (primary.missing or 0) and (primary.outNames or {})[1] then
                    blocked = ListNames(primary.outNames) .. " fuera de rango"
                elseif (primary.dead or 0) >= (primary.missing or 0) and (primary.deadNames or {})[1] then
                    blocked = ListNames(primary.deadNames) .. " muerto" .. (primary.dead == 1 and "" or "s")
                elseif (primary.outNames or {})[1] then
                    blocked = ListNames(primary.outNames) .. " fuera de rango"
                elseif (primary.deadNames or {})[1] then
                    blocked = ListNames(primary.deadNames) .. " muerto" .. (primary.dead == 1 and "" or "s")
                end
                part.primary.detail:SetText("No se puede: " .. blocked)
                part.primary.detail:SetTextColor(0.8, 0.65, 0.6)
                part.primary:SetBackdropBorderColor(0.5, 0.25, 0.22, 1)
                part.primary.icon:SetAlpha(0.45)
            end

            for index = 2, math.min(#actionable, 5) do
                local task = actionable[index]
                local row = part.rows[index - 1]
                row:Show()
                row.icon:SetTexture(BLESSINGS[task.id].icon)
                if task.normal then
                    row.title:SetText(BLESSINGS[task.id].label .. " (normal) a " .. task.playerName)
                else
                    row.title:SetText(BLESSINGS[task.id].label .. " a " .. PLAN_LABELS[task.class])
                end
                local extra = ""
                if (task.offline or 0) > 0 then
                    extra = extra .. " · " .. ListNames(task.offlineNames or {}) .. " desconectado" .. (task.offline == 1 and "" or "s")
                end
                if (task.dead or 0) > 0 then
                    extra = extra .. " · " .. ListNames(task.deadNames or {}) .. " muerto" .. (task.dead == 1 and "" or "s")
                end
                if (task.out or 0) > 0 then
                    extra = extra .. " · " .. ListNames(task.outNames or {}) .. " fuera de rango"
                end

                if task.castable then
                    row.detail:SetText(task.normal and ("Buff menor de 10 min" .. extra) or (string.format("%d sin buff", task.missing) .. extra))
                else
                    local blocked = task.reason or "sin objetivo"
                    if (task.outNames or {})[1] then
                        blocked = ListNames(task.outNames) .. " fuera de rango"
                    elseif (task.deadNames or {})[1] then
                        blocked = ListNames(task.deadNames) .. " muerto" .. (task.dead == 1 and "" or "s")
                    end
                    row.detail:SetText("Bloqueado: " .. blocked)
                end
                row.time:SetText(task.minExpiry > 0 and FormatTime(task.minExpiry) or "")
                row.icon:SetAlpha(task.castable and 1 or 0.45)
                row.title:SetTextColor(task.castable and 0.95 or 0.6, task.castable and 0.86 or 0.55, task.castable and 0.6 or 0.5)
                row.detail:SetTextColor(task.castable and 0.8 or 0.65, task.castable and 0.8 or 0.6, task.castable and 0.7 or 0.55)
                row.time:SetTextColor(0.8, 0.8, 0.75)
            end

            if coveredCount > 0 then
                local nextText = nextExpiry > 0 and (" · próximo vencimiento " .. FormatTime(nextExpiry)) or ""
                part.covered:SetText(string.format("%d clases cubiertas%s", coveredCount, nextText))
            else
                part.covered:SetText("")
            end
        end

        if InCombatLockdown() then
            part.combat:SetText("En combate")
            part.combat:SetTextColor(1, 0.6, 0.5)
        else
            part.combat:SetText("Fuera de combate")
            part.combat:SetTextColor(0.7, 0.75, 0.65)
        end
    end

    part:SetScript("OnShow", UpdatePart)
    part:SetScript("OnHide", function()
        part.cast:Hide()
    end)
    part.elapsed = 0
    part:SetScript("OnUpdate", function(_, elapsed)
        if not part:IsShown() then
            return
        end
        part.elapsed = part.elapsed + elapsed
        if part.elapsed >= 1 then
            part.elapsed = 0
            UpdatePart()
        end
    end)
    BuffBlessUI.updatePart = UpdatePart

    local plan = NewPage()
    BuffBlessUI.plan = plan

    plan.header = plan:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    plan.header:SetPoint("TOPLEFT", 10, -4)
    plan.header:SetText("Cargá lo que pidió el raid leader. Una bendición por clase.")

    plan.allLabel = plan:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    plan.allLabel:SetPoint("TOPLEFT", 10, -28)
    plan.allLabel:SetText("A todas:")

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
            local current = BuffBlessDB.mine
            BuffBlessDB.prevMine = {}
            for class, value in pairs(current) do
                BuffBlessDB.prevMine[class] = value
            end
            for _, class in ipairs(CLASS_ORDER) do
                BuffBlessDB.mine[class] = buffId
                BuffBlessDB.assign[class] = buffId
            end
            BroadcastPlan(true)
            UpdatePlan()
        end)
        plan.allButtons[buffId] = button
    end

    plan.rows = {}
    for index, class in ipairs(CLASS_ORDER) do
        local classToken = class
        local row = CreateFrame("Frame", nil, plan)
        row:SetPoint("TOPLEFT", 8, -54 - (index - 1) * 32)
        row:SetWidth(624)
        row:SetHeight(30)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.baseAlpha = (index % 2 == 0) and 0.03 or 0.055
        row.bg:SetTexture(1, 1, 1, row.baseAlpha)
        AddRowHover(row)

        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetWidth(20)
        row.classIcon:SetHeight(20)
        row.classIcon:SetPoint("LEFT", 6, 0)
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if coords then
            row.classIcon:SetTexture(CLASS_ICON_TEXTURE)
            row.classIcon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        else
            row.classIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetPoint("LEFT", 34, 0)
        row.name:SetWidth(250)
        row.name:SetText(PLAN_LABELS[class])
        row.name:SetTextColor(0.95, 0.86, 0.6)

        row.cells = {}
        for slotIndex, id in ipairs(BUFF_ORDER) do
            local buffId = id
            local cell = CreateFrame("Button", nil, row)
            cell:SetWidth(26)
            cell:SetHeight(26)
            cell:SetPoint("LEFT", 420 + (slotIndex - 1) * 34, 0)
            cell:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 8,
                edgeSize = 12,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            cell:SetBackdropColor(0.05, 0.05, 0.07, 1)
            cell:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

            cell.icon = cell:CreateTexture(nil, "ARTWORK")
            cell.icon:SetWidth(20)
            cell.icon:SetHeight(20)
            cell.icon:SetPoint("CENTER")
            cell.icon:SetTexture(BLESSINGS[buffId].icon)

            cell:SetScript("OnClick", function()
                if BuffBlessDB.mine[classToken] == buffId then
                    BuffBlessDB.mine[classToken] = nil
                    BuffBlessDB.assign[classToken] = nil
                else
                    BuffBlessDB.mine[classToken] = buffId
                    BuffBlessDB.assign[classToken] = buffId
                end
                BroadcastPlan(true)
                UpdatePlan()
            end)

            cell:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(BLESSINGS[buffId].label)
                GameTooltip:AddLine(PLAN_LABELS[classToken])
                GameTooltip:AddLine("Click para asignar; click de nuevo para quitar")
                GameTooltip:Show()
            end)
            cell:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)

            row.cells[buffId] = cell
        end

        plan.rows[class] = row
    end

    plan.lastButton = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
    plan.lastButton:SetWidth(150)
    plan.lastButton:SetHeight(24)
    plan.lastButton:SetPoint("BOTTOMLEFT", 10, 8)
    plan.lastButton:SetText("Usar último plan")
    plan.lastButton:SetScript("OnClick", function()
        BuffBlessDB.mine = {}
        for class, value in pairs(BuffBlessDB.prevMine or {}) do
            BuffBlessDB.mine[class] = value
        end
        BuffBlessDB.assign = {}
        for class, value in pairs(BuffBlessDB.mine) do
            BuffBlessDB.assign[class] = value
        end
        BroadcastPlan(true)
        UpdatePlan()
    end)

    plan.doneButton = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
    plan.doneButton:SetWidth(100)
    plan.doneButton:SetHeight(24)
    plan.doneButton:SetPoint("BOTTOMRIGHT", -10, 8)
    plan.doneButton:SetText("Listo")
    plan.doneButton:SetScript("OnClick", function()
        SelectTab(1)
    end)

    local normalPanel = CreateFrame("Frame", nil, plan)
    normalPanel:SetAllPoints(plan)
    normalPanel:SetFrameLevel(plan:GetFrameLevel() + 5)
    normalPanel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    normalPanel:SetBackdropColor(0.05, 0.05, 0.06, 0.97)
    normalPanel:SetBackdropBorderColor(0.4, 0.35, 0.2, 1)
    normalPanel:Hide()
    plan.normalPanel = normalPanel

    normalPanel.title = normalPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    normalPanel.title:SetPoint("TOPLEFT", 12, -10)
    normalPanel.title:SetText("Buffs menores (10 min)")

    normalPanel.subtitle = normalPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    normalPanel.subtitle:SetPoint("TOPLEFT", 12, -32)
    normalPanel.subtitle:SetText("Una excepción por jugador. Se aplican después de los mayores; un mayor pisa el menor.")

    local normalScroll = CreateFrame("ScrollFrame", nil, normalPanel, "UIPanelScrollFrameTemplate")
    normalScroll:SetPoint("TOPLEFT", 8, -54)
    normalScroll:SetPoint("BOTTOMRIGHT", -30, 44)

    local normalContent = CreateFrame("Frame", nil, normalScroll)
    normalContent:SetWidth(580)
    normalContent:SetHeight(1)
    normalScroll:SetScrollChild(normalContent)

    normalPanel.rows = {}
    local UpdateNormalPanel
    for index = 1, 30 do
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
            local cell = CreateFrame("Button", nil, row)
            cell:SetWidth(24)
            cell:SetHeight(24)
            cell:SetPoint("LEFT", 380 + (slotIndex - 1) * 32, 0)
            cell:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 8,
                edgeSize = 12,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            cell:SetBackdropColor(0.05, 0.05, 0.07, 1)
            cell:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

            cell.icon = cell:CreateTexture(nil, "ARTWORK")
            cell.icon:SetWidth(18)
            cell.icon:SetHeight(18)
            cell.icon:SetPoint("CENTER")
            cell.icon:SetTexture(BLESSINGS[buffId].icon)

            cell:SetScript("OnClick", function()
                local playerName = row.playerName
                if not playerName then
                    return
                end
                if BuffBlessDB.normal[playerName] == buffId then
                    BuffBlessDB.normal[playerName] = nil
                else
                    BuffBlessDB.normal[playerName] = buffId
                end
                BroadcastPlan(true)
                UpdateNormalPanel()
            end)

            cell:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(BLESSINGS[buffId].label)
                GameTooltip:AddLine("Buff menor de 10 min")
                GameTooltip:AddLine("Click para asignar; click de nuevo para quitar")
                GameTooltip:Show()
            end)
            cell:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)

            row.cells[buffId] = cell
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
                local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[player.fileName or ""]
                if coords then
                    row.classIcon:SetTexture(CLASS_ICON_TEXTURE)
                    row.classIcon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
                    row.classIcon:Show()
                else
                    row.classIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                    row.classIcon:SetTexCoord(0, 1, 0, 1)
                    row.classIcon:Show()
                end
                local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[player.fileName or ""]
                if color then
                    row.name:SetTextColor(color.r, color.g, color.b)
                else
                    row.name:SetTextColor(0.95, 0.86, 0.6)
                end

                local selectedId = BuffBlessDB.normal[player.name]
                for _, id in ipairs(BUFF_ORDER) do
                    local cell = row.cells[id]
                    local selected = (selectedId == id)
                    cell.icon:SetAlpha(selected and 1 or 0.35)
                    if selected then
                        cell:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
                    else
                        cell:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
                    end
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
    normalPanel.backButton:SetText("Volver")
    normalPanel.backButton:SetScript("OnClick", function()
        normalPanel:Hide()
    end)

    normalPanel.clearButton = CreateFrame("Button", nil, normalPanel, "OptionsButtonTemplate")
    normalPanel.clearButton:SetWidth(100)
    normalPanel.clearButton:SetHeight(24)
    normalPanel.clearButton:SetPoint("BOTTOMLEFT", 10, 8)
    normalPanel.clearButton:SetText("Limpiar")
    normalPanel.clearButton:SetScript("OnClick", function()
        BuffBlessDB.normal = {}
        BroadcastPlan(true)
        UpdateNormalPanel()
    end)

    plan.normalButton = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
    plan.normalButton:SetWidth(110)
    plan.normalButton:SetHeight(24)
    plan.normalButton:SetPoint("BOTTOM", 0, 8)
    plan.normalButton:SetText("Menores")
    plan.normalButton:SetScript("OnClick", function()
        normalPanel:Show()
        UpdateNormalPanel()
    end)

    UpdatePlan = function()
        for _, class in ipairs(CLASS_ORDER) do
            local selectedId = BuffBlessDB.mine[class]
            local row = plan.rows[class]
            row.bg:SetTexture(1, 1, 1, selectedId and 0.09 or row.baseAlpha)
            for _, id in ipairs(BUFF_ORDER) do
                local cell = row.cells[id]
                local selected = (selectedId == id)
                cell.icon:SetAlpha(selected and 1 or 0.35)
                if selected then
                    cell:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
                else
                    cell:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
                end
            end
        end
    end
    BuffBlessUI.updatePlan = UpdatePlan

    plan:SetScript("OnShow", function()
        if not plan.session then
            BuffBlessDB.prevMine = {}
            for class, value in pairs(BuffBlessDB.mine) do
                BuffBlessDB.prevMine[class] = value
            end
            plan.session = true
        end
        UpdatePlan()
    end)
    plan:SetScript("OnHide", function()
        plan.session = false
        normalPanel:Hide()
    end)

    local raid = NewPage()
    BuffBlessUI.raid = raid

    raid.header = raid:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    raid.header:SetPoint("TOPLEFT", 10, -4)
    raid.header:SetText("Solo consulta: jugadores con algo pendiente.")

    raid.more = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.more:SetPoint("TOPRIGHT", -10, -4)
    raid.more:SetJustifyH("RIGHT")
    raid.more:SetText("")

    raid.colPlayer = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.colPlayer:SetPoint("TOPLEFT", 10, -28)
    raid.colPlayer:SetText("Jugador")

    raid.colBuff = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.colBuff:SetPoint("TOPLEFT", 180, -28)
    raid.colBuff:SetText("Bendición")

    raid.colReason = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.colReason:SetPoint("TOPLEFT", 310, -28)
    raid.colReason:SetText("Motivo")

    raid.rows = {}
    for index = 1, 8 do
        local row = CreateFrame("Frame", nil, raid)
        row:SetPoint("TOPLEFT", 8, -42 - (index - 1) * 26)
        row:SetWidth(624)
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
        row.reason:SetWidth(300)

        raid.rows[index] = row
    end

    raid.paladinTitle = raid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    raid.paladinTitle:SetPoint("TOPLEFT", 10, -258)
    raid.paladinTitle:SetText("Paladines")

    raid.paladinRows = {}
    for index = 1, 3 do
        local row = CreateFrame("Frame", nil, raid)
        row:SetPoint("TOPLEFT", 8, -276 - (index - 1) * 30)
        row:SetWidth(624)
        row:SetHeight(28)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, 0.04)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 6, 0)
        row.text:SetWidth(610)
        row.text:SetJustifyH("LEFT")
        raid.paladinRows[index] = row
    end

    local function UpdateRaid()
        local missing = BuildMissing()
        if #missing == 0 then
            raid.header:SetText("Solo consulta · sin pendientes")
            raid.more:SetText("")
        else
            raid.header:SetText(string.format("Solo consulta · %d pendiente%s", #missing, #missing == 1 and "" or "s"))
            if #missing > #raid.rows then
                raid.more:SetText(string.format("Mostrando %d de %d", #raid.rows, #missing))
            else
                raid.more:SetText("")
            end
        end

        for index, row in ipairs(raid.rows) do
            local entry = missing[index]
            if entry then
                row:Show()
                row.name:SetText(tostring(entry.player.name or "?"))
                local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.player.fileName or ""]
                if color then
                    row.name:SetTextColor(color.r, color.g, color.b)
                else
                    row.name:SetTextColor(0.95, 0.86, 0.6)
                end

                local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[entry.player.fileName or ""]
                if coords then
                    row.classIcon:SetTexture(CLASS_ICON_TEXTURE)
                    row.classIcon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
                else
                    row.classIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                    row.classIcon:SetTexCoord(0, 1, 0, 1)
                end
                row.classIcon:Show()

                row.buffIcon:SetTexture(BLESSINGS[entry.buffId].icon)
                row.buffIcon:Show()
                row.buff:SetText(BLESSINGS[entry.buffId].label)
                row.reason:SetText(tostring(entry.text or ""))
            else
                row:Hide()
            end
        end

        if #missing == 0 then
            raid.rows[1]:Show()
            raid.rows[1].name:SetText("Nada pendiente")
            raid.rows[1].name:SetTextColor(0.6, 0.9, 0.6)
            raid.rows[1].classIcon:Hide()
            raid.rows[1].buffIcon:Hide()
            raid.rows[1].buff:SetText("")
            raid.rows[1].reason:SetText("")
            for index = 2, #raid.rows do
                raid.rows[index]:Hide()
            end
        end

        local paladins = BuildPaladinRows()
        for index, row in ipairs(raid.paladinRows) do
            local paladin = paladins[index]
            if paladin then
                row:Show()
                local summary = FormatAssignments(paladin.assign)
                if summary == "" then
                    summary = "sin asignaciones"
                end
                if paladin.isSelf then
                    row.text:SetText("Tú · " .. summary)
                else
                    row.text:SetText(tostring(paladin.name) .. " · " .. summary)
                end
            else
                row:Hide()
            end
        end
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

BuildNewUI()

HideAllCastButtons = function()
    if InCombatLockdown() then
        return
    end
    for _, row in ipairs(missingRows) do
        if row.cast then
            row.cast:Hide()
        end
    end
    for _, row in ipairs(rebuffRows) do
        if row.cast then
            row.cast:Hide()
        end
    end
    if BuffBlessBoard and BuffBlessBoard.cast then
        BuffBlessBoard.cast:Hide()
    end
    if BuffBlessUI and BuffBlessUI.part and BuffBlessUI.part.cast then
        BuffBlessUI.part.cast:Hide()
    end
end

planFrame:SetParent(pageHost)
planFrame:SetBackdrop(nil)
planFrame:SetMovable(false)
planFrame:EnableMouse(false)
planFrame:ClearAllPoints()
planFrame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 68, 54)
planFrame:SetWidth(520)
planFrame:SetHeight(470)
planFrame:Hide()
planDrag:Hide()
planTitle:Hide()
planSubtitle:Hide()
planClearButton:Hide()
planPaladinsButton:Hide()
BuffBlessPlanCastersButton:Hide()
if planFrame.closeButton then
    planFrame.closeButton:Hide()
end

missingFrame:SetParent(pageHost)
missingFrame:SetBackdrop(nil)
missingFrame:SetMovable(false)
missingFrame:EnableMouse(false)
missingFrame:ClearAllPoints()
missingFrame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 68, 66)
missingFrame:SetWidth(520)
missingFrame:SetHeight(424)
missingFrame:Hide()
missingDrag:Hide()
missingTitle:Hide()
missingHelp:Hide()
missingSummary:Hide()
missingRefreshButton:Hide()
if missingFrame.closeButton then
    missingFrame.closeButton:Hide()
end

normalFrame:SetParent(pageHost)
normalFrame:SetBackdrop(nil)
normalFrame:SetMovable(false)
normalFrame:EnableMouse(false)
normalFrame:ClearAllPoints()
normalFrame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 68, 58)
normalFrame:SetWidth(520)
normalFrame:SetHeight(424)
normalFrame:Hide()
normalDrag:Hide()
normalTitle:Hide()
normalSubtitle:Hide()
if normalFrame.closeButton then
    normalFrame.closeButton:Hide()
end

rebuffFrame:SetParent(pageHost)
rebuffFrame:SetBackdrop(nil)
rebuffFrame:SetMovable(false)
rebuffFrame:EnableMouse(false)
rebuffFrame:ClearAllPoints()
rebuffFrame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 68, 66)
rebuffFrame:SetWidth(520)
rebuffFrame:SetHeight(424)
rebuffFrame:Hide()
rebuffDrag:Hide()
rebuffTitle:Hide()
rebuffSubtitle:Hide()
rebuffSummary:Hide()
rebuffRefreshButton:Hide()
if rebuffFrame.closeButton then
    rebuffFrame.closeButton:Hide()
end

paladinsFrame:SetParent(pageHost)
paladinsFrame:SetBackdrop(nil)
paladinsFrame:SetMovable(false)
paladinsFrame:EnableMouse(false)
paladinsFrame:ClearAllPoints()
paladinsFrame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 68, 66)
paladinsFrame:SetWidth(520)
paladinsFrame:SetHeight(424)
paladinsFrame:Hide()
paladinsDrag:Hide()
paladinsTitle:Hide()
paladinsSubtitle:Hide()
paladinsSummary:Hide()
paladinsRefreshButton:Hide()
if paladinsFrame.closeButton then
    paladinsFrame.closeButton:Hide()
end

castersFrame:SetParent(pageHost)
castersFrame:SetBackdrop(nil)
castersFrame:SetMovable(false)
castersFrame:EnableMouse(false)
castersFrame:ClearAllPoints()
castersFrame:SetPoint("TOPLEFT", pageHost, "TOPLEFT", 68, 66)
castersFrame:SetWidth(520)
castersFrame:SetHeight(424)
castersFrame:Hide()
castersDrag:Hide()
castersTitle:Hide()
castersSubtitle:Hide()
castersSummary:Hide()
BuffBlessCastersRefreshButton:Hide()
if castersFrame.closeButton then
    castersFrame.closeButton:Hide()
end

SelectTab = function(index, showMain)
    activeTab = index
    if showMain then
        main:Show()
    end
    HideAllCastButtons()
    if not InCombatLockdown() then
        castHost:Show()
    end
    if tabDescription then
        tabDescription:SetText(tabDescriptions[index] or "")
    end

    ShowFrame(headerName, false)
    for _, header in ipairs(headerFrames) do
        ShowFrame(header, false)
    end
    ShowFrame(scroll, false)

    pageHost:Show()
    ShowFrame(BuffBlessUI.part, index == 1)
    ShowFrame(BuffBlessUI.plan, index == 2)
    ShowFrame(BuffBlessUI.raid, index == 3)

    if index == 1 and BuffBlessUI.updatePart then
        BuffBlessUI.updatePart()
    elseif index == 2 and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
    elseif index == 3 and BuffBlessUI.updateRaid then
        BuffBlessUI.updateRaid()
    end

    for i, tab in ipairs(tabButtons) do
        local selected = (i == index)
        tab.button:SetButtonState(selected and "PUSHED" or "NORMAL", selected)
    end
end

AddCloseButton(main)
if main.closeButton then
    main.closeButton:SetPoint("TOPRIGHT", -8, -8)
end

local mainTabs = {
    { "Mi parte", function() SelectTab(1) end, 96, true },
    { "Mi plan", function() SelectTab(2) end, 96 },
    { "Raid", function() SelectTab(3) end, 78 },
}

local tabX = 16
for index, tab in ipairs(mainTabs) do
    local action = tab[2]
    local width = tab[3]
    local active = (index == 1)

    local button = CreateFrame("Button", nil, main, "OptionsButtonTemplate")
    button:SetWidth(width)
    button:SetHeight(22)
    button:SetPoint("TOPLEFT", tabX, -46)
    button:SetFrameLevel(main:GetFrameLevel() + 2)
    button:SetText(tab[1])
    button:SetButtonState("PUSHED", active)

    if action then
        button:SetScript("OnClick", action)
    end

    tabButtons[#tabButtons + 1] = { button = button }
    tabX = tabX + width + 3
end

tabDescription = main:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
tabDescription:SetPoint("TOP", 0, -72)
tabDescription:SetWidth(640)
tabDescription:SetJustifyH("CENTER")
tabDescription:SetTextColor(0.95, 0.9, 0.8)
tabDescription:SetText(tabDescriptions[1])

SelectTab(1)

local function HandleAssign(rest)
    local first, second = string.match(rest or "", "^(%S+)%s+(%S+)")
    if not first then
        Print("usage: /buffbless assign <buff> <class>")
        return
    end

    local id = ResolveBuff(first)
    local class = ResolveClass(second)
    if not id then
        id = ResolveBuff(second)
        class = ResolveClass(first)
    end

    if not id then
        Print("invalid buff. Use: kings, might, wisdom, sanctuary.")
        return
    end
    if not class then
        Print("invalid class. Use: warrior, paladin, priest, druid, deathknight, hunter, mage, warlock, shaman, rogue.")
        return
    end

    BuffBlessDB.assign[class] = id
    BuffBlessDB.mine[class] = id
    BroadcastPlan(true)
    Print(string.format("Assigned: %s -> %s (greater).", class, BLESSINGS[id].en))
end

local function HandleNormal(rest)
    local buffToken, playerName = string.match(rest or "", "^(%S+)%s+(.+)$")
    if not buffToken or not playerName then
        Print("usage: /buffbless normal <buff> <player>")
        return
    end

    local id = ResolveBuff(buffToken)
    if not id then
        Print("invalid buff. Use: kings, might, wisdom, sanctuary.")
        return
    end

    playerName = string.gsub(playerName, "^%s+", "")
    playerName = string.gsub(playerName, "%s+$", "")

    local player = FindPlayer(playerName)
    if not player then
        Print("player '" .. playerName .. "' not found in party/raid.")
        return
    end

    BuffBlessDB.normal[player.name] = id
    BroadcastPlan(true)
    Print(string.format("Normal: %s -> %s (10 min).", player.name, BLESSINGS[id].en))
    if normalFrame:IsShown() then
        UpdateNormalsWindow()
    end
end

local function HandleCommand(raw)
    EnsureDB()
    local cmd, rest = string.match(raw or "", "^(%S*)%s*(.*)$")
    cmd = NormalizeToken(cmd)
    rest = rest or ""

    if cmd == "" then
        if main:IsShown() then
            main:Hide()
        else
            main:Show()
        end
    elseif cmd == "assign" then
        HandleAssign(rest)
    elseif cmd == "normal" then
        HandleNormal(rest)
    elseif cmd == "normals" then
        SelectTab(2, true)
    elseif cmd == "paladins" then
        SelectTab(3, true)
    elseif cmd == "buffers" or cmd == "casters" then
        SelectTab(3, true)
    elseif cmd == "rebuff" then
        SelectTab(1, true)
    elseif cmd == "hud" then
        EnsureDB()
        BuffBlessDB.hud.shown = not (BuffBlessDB.hud.shown ~= false)
        if BuffBlessDB.hud.shown ~= false then
            hud:Show()
            Print("HUD on.")
        else
            hud:Hide()
            Print("HUD off.")
        end
    elseif cmd == "board" then
        SelectTab(1, true)
    elseif cmd == "plan" then
        SelectTab(2, true)
    elseif cmd == "planchat" then
        PrintPlan()
    elseif cmd == "missing" then
        SelectTab(3, true)
    elseif cmd == "missingchat" then
        PrintMissing()
    elseif cmd == "clear" then
        BuffBlessDB.assign = {}
        BuffBlessDB.mine = {}
        BuffBlessDB.normal = {}
        BroadcastPlan(true)
        UpdatePlanRows()
        if normalFrame:IsShown() then
            UpdateNormalsWindow()
        end
        Print("Plan cleared.")
    elseif cmd == "scan" then
        Refresh(true)
        Print("scan updated.")
    elseif cmd == "range" then
        local spellName = GetSpellInfo(20217)
        for _, player in ipairs(GetRoster()) do
            local ok, inRange, checked = pcall(UnitInRange, player.unit)
            local okSpell, spellRange = pcall(IsSpellInRange, spellName, player.unit)
            local okVisible, visible = pcall(UnitIsVisible, player.unit)
            Print(string.format(
                "%s: UnitInRange=%s checked=%s spell=%s visible=%s",
                player.name,
                tostring(ok and inRange or "error"),
                tostring(checked),
                tostring(okSpell and spellRange or "error"),
                tostring(okVisible and visible or "error")
            ))
        end
    elseif cmd == "debug" then
        local found = false
        for i = 1, 40 do
            local name, rank, icon, count, debuffType, duration, expirationTime, caster = UnitBuff("player", i)
            if not name then
                break
            end
            found = true
            local mapped = BuffBlessSpellNameToBuff[name]
            Print(string.format("%s | %s | %s", name, CasterName(caster), mapped and ("buff " .. mapped.id) or "UNMAPPED"))
        end
        if not found then
            Print("no buffs on player.")
        end
    elseif cmd == "dump" then
        local count = 0
        for class, id in pairs(BuffBlessDB.assign or {}) do
            Print(string.format("%s = %s", class, tostring(id)))
            count = count + 1
        end
        Print("assign entries: " .. count)
    elseif cmd == "reset" then
        local oldSeq = BuffBlessDB.syncSeq or 0
        BuffBlessDB = { version = 1, assign = {}, normal = {}, syncSeq = oldSeq }
        BroadcastPlan(true)
        UpdatePlanRows()
        if normalFrame:IsShown() then
            UpdateNormalsWindow()
        end
        Print("DB reset.")
    elseif cmd == "resetpos" then
        main:ClearAllPoints()
        main:SetPoint("CENTER")
        Print("window centered.")
    elseif cmd == "help" then
        Print("Commands:")
        Print("  /buffbless                      open/close")
        Print("  /buffbless assign <buff> <class>")
        Print("  /buffbless normal <buff> <player>")
        Print("  /buffbless normals")
        Print("  /buffbless paladins")
        Print("  /buffbless buffers")
        Print("  /buffbless hud")
        Print("  /buffbless rebuff")
        Print("  /buffbless plan")
        Print("  /buffbless board")
        Print("  /buffbless planchat")
        Print("  /buffbless missing")
        Print("  /buffbless missingchat")
        Print("  /buffbless clear")
        Print("  /buffbless scan")
        Print("  /buffbless range")
        Print("  /buffbless debug")
        Print("  /buffbless dump")
        Print("  /buffbless resetpos")
        Print("  /buffbless reset")
        Print("Buffs: kings, might, wisdom, sanctuary")
        Print("Classes: warrior, paladin, priest, druid, deathknight, hunter, mage, warlock, shaman, rogue")
    else
        Print("unknown command. Use /buffbless help.")
    end
end

SLASH_BUFFBLESS1 = "/buffbless"
SLASH_BUFFBLESS2 = "/bbl"
SlashCmdList["BUFFBLESS"] = HandleCommand

BuffBlessLoaded = true
