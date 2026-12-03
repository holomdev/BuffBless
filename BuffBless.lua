local ADDON_NAME = "BuffBless"
local ADDON_VERSION = "0.13.2"

BuffBlessMaxRows = 40
BuffBlessRowHeight = 28
local BUFF_ORDER = { 3, 2, 1, 4 } -- Reyes, Poder, Sabiduria, Santuario

local BLESSINGS = {
    [1] = { key = "WISDOM", label = "Sabiduria", short = "Sab.", en = "Wisdom", spells = { 19742, 25894 } },
    [2] = { key = "MIGHT", label = "Poder", short = "Poder", en = "Might", spells = { 19740, 25782 } },
    [3] = { key = "KINGS", label = "Reyes", short = "Reyes", en = "Kings", spells = { 20217, 25898 } },
    [4] = { key = "SANCTUARY", label = "Santuario", short = "Sant.", en = "Sanctuary", spells = { 20911, 25899 } },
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

    return caster
end

local function GetUnitRole(unit)
    if not UnitGroupRolesAssigned then
        return nil
    end

    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    if ok and role and role ~= "NONE" then
        return role
    end
    return nil
end

local function GetRoster()
    local roster = {}
    local numRaid = GetNumRaidMembers()
    local numParty = GetNumPartyMembers()

    if numRaid > 0 then
        for i = 1, numRaid do
            local name, _, subgroup, level, class, fileName, zone, online, isDead, raidRole, isML, combatRole = GetRaidRosterInfo(i)
            if name then
                local unit = "raid" .. i
                local role = GetUnitRole(unit)
                if not role and combatRole and combatRole ~= "NONE" then
                    role = combatRole
                end
                if not role and raidRole == "maintank" then
                    role = "TANK"
                end
                roster[#roster + 1] = {
                    name = name,
                    class = class,
                    fileName = fileName,
                    subgroup = subgroup,
                    level = level,
                    online = online,
                    isDead = isDead,
                    unit = unit,
                    role = role,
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
            role = GetUnitRole("player"),
        }

        for i = 1, numParty do
            local unit = "party" .. i
            local _, class = UnitClass(unit)
            roster[#roster + 1] = {
                name = UnitName(unit),
                class = class,
                fileName = class,
                unit = unit,
                role = GetUnitRole(unit),
            }
        end
    else
        local _, class = UnitClass("player")
        roster[#roster + 1] = {
            name = UnitName("player"),
            class = class,
            fileName = class,
            unit = "player",
            role = GetUnitRole("player"),
        }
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

local main = CreateFrame("Frame", "BuffBlessMainFrame", UIParent)
main:SetWidth(680)
main:SetHeight(470)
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

ApplySolidBackground(main)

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

local headerRole = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
headerRole:SetPoint("TOPLEFT", 138, -58)
headerRole:SetText("Spec")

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
for i = 1, BuffBlessMaxRows do
    local row = CreateFrame("Frame", nil, content)
    row:SetWidth(620)
    row:SetHeight(BuffBlessRowHeight)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * BuffBlessRowHeight)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0.06)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(130)
    row.name:SetJustifyH("LEFT")

    row.role = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.role:SetPoint("LEFT", 138, 0)
    row.role:SetWidth(58)
    row.role:SetJustifyH("LEFT")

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

local function RoleInfo(role)
    if role == "TANK" then
        return "Tanque", 0.45, 0.7, 1
    elseif role == "HEALER" then
        return "Healer", 0.45, 1, 0.45
    elseif role == "DAMAGER" or role == "DPS" then
        return "DPS", 1, 0.5, 0.5
    end
    return "-", 0.45, 0.45, 0.45
end

local SPEC_INFO = {
    WARRIOR = {
        [1] = { label = "Arms", role = "DAMAGER" },
        [2] = { label = "Fury", role = "DAMAGER" },
        [3] = { label = "Prot", role = "TANK" },
    },
    PALADIN = {
        [1] = { label = "Holy", role = "HEALER" },
        [2] = { label = "Prot", role = "TANK" },
        [3] = { label = "Retri", role = "DAMAGER" },
    },
    HUNTER = {
        [1] = { label = "BM", role = "DAMAGER" },
        [2] = { label = "Marks", role = "DAMAGER" },
        [3] = { label = "Surv", role = "DAMAGER" },
    },
    ROGUE = {
        [1] = { label = "Assa", role = "DAMAGER" },
        [2] = { label = "Combat", role = "DAMAGER" },
        [3] = { label = "Sub", role = "DAMAGER" },
    },
    PRIEST = {
        [1] = { label = "Disc", role = "HEALER" },
        [2] = { label = "Holy", role = "HEALER" },
        [3] = { label = "Shadow", role = "DAMAGER" },
    },
    DEATHKNIGHT = {
        [1] = { label = "Blood", role = "TANK" },
        [2] = { label = "Frost", role = "DAMAGER" },
        [3] = { label = "Unholy", role = "DAMAGER" },
    },
    SHAMAN = {
        [1] = { label = "Ele", role = "DAMAGER" },
        [2] = { label = "Enh", role = "DAMAGER" },
        [3] = { label = "Resto", role = "HEALER" },
    },
    MAGE = {
        [1] = { label = "Arcane", role = "DAMAGER" },
        [2] = { label = "Fire", role = "DAMAGER" },
        [3] = { label = "Frost", role = "DAMAGER" },
    },
    WARLOCK = {
        [1] = { label = "Affli", role = "DAMAGER" },
        [2] = { label = "Demo", role = "DAMAGER" },
        [3] = { label = "Destro", role = "DAMAGER" },
    },
    DRUID = {
        [1] = { label = "Balance", role = "DAMAGER" },
        [2] = { label = "Feral", role = "DAMAGER" },
        [3] = { label = "Resto", role = "HEALER" },
    },
}

BuffBlessSpecCache = {}
BuffBlessPendingInspect = nil
BuffBlessLastInspectAt = 0

local function ScanTalents(class)
    local okTabs, numTabs = pcall(GetNumTalentTabs)
    if not okTabs or not numTabs or numTabs <= 0 then
        return nil
    end

    local bestTab = 0
    local bestPoints = 0

    for tab = 1, numTabs do
        local points = 0
        local okCount, numTalents = pcall(GetNumTalents, tab)
        if okCount and numTalents then
            for i = 1, numTalents do
                local ok, name, icon, tier, column, rank = pcall(GetTalentInfo, tab, i)
                if ok then
                    points = points + (rank or 0)
                end
            end
        end
        if points > bestPoints then
            bestPoints = points
            bestTab = tab
        end
    end

    if bestTab == 0 then
        return nil
    end

    local specs = SPEC_INFO[class]
    return specs and specs[bestTab] or nil
end

local function RequestInspect(player)
    if not NotifyInspect or not player or not player.unit or not player.name then
        return
    end

    local now = GetTime()
    local cached = BuffBlessSpecCache[player.name]
    if cached then
        local ttl = cached.failed and 30 or 600
        if (now - (cached.at or 0)) < ttl then
            return
        end
    end

    if not UnitIsConnected(player.unit) then
        return
    end

    if player.name == UnitName("player") then
        local ok, spec = pcall(ScanTalents, player.fileName)
        if ok and spec then
            BuffBlessSpecCache[player.name] = {
                label = spec.label,
                role = spec.role,
                at = GetTime(),
            }
        end
        return
    end

    if BuffBlessPendingInspect then
        if (now - BuffBlessPendingInspect.at) > 4 then
            BuffBlessSpecCache[BuffBlessPendingInspect.name] = { label = "-", failed = true, at = now }
            BuffBlessPendingInspect = nil
        else
            return
        end
    end

    if (now - BuffBlessLastInspectAt) < 1 then
        return
    end

    BuffBlessPendingInspect = {
        unit = player.unit,
        name = player.name,
        class = player.fileName,
        at = now,
    }
    BuffBlessLastInspectAt = now
    pcall(NotifyInspect, player.unit)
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
        pcall(RequestInspect, player)
    end

    summary:SetText(string.format(
        "%d jugadores  |  Reyes %d  |  Poder %d  |  Sabiduria %d  |  Santuario %d",
        #roster, counts[3], counts[2], counts[1], counts[4]
    ))

    content:SetHeight(math.max(#roster * BuffBlessRowHeight, BuffBlessRowHeight))

    for i = 1, BuffBlessMaxRows do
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

            local roleText, roleR, roleG, roleB
            local spec = BuffBlessSpecCache[player.name]
            if spec and spec.label and spec.label ~= "-" then
                roleText = spec.label
                local _, r, g, b = RoleInfo(spec.role)
                roleR, roleG, roleB = r, g, b
            else
                roleText, roleR, roleG, roleB = RoleInfo(player.role)
            end

            row.role:SetText(roleText)
            if dead or offline then
                row.role:SetTextColor(0.45, 0.45, 0.45)
            else
                row.role:SetTextColor(roleR, roleG, roleB)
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

local inspectEvents = CreateFrame("Frame")
pcall(inspectEvents.RegisterEvent, inspectEvents, "INSPECT_TALENT_READY")
inspectEvents:SetScript("OnEvent", function()
    if not BuffBlessPendingInspect then
        return
    end

    local inspected = BuffBlessPendingInspect
    BuffBlessPendingInspect = nil

    local ok, spec = pcall(ScanTalents, inspected.class)
    if ok and spec then
        BuffBlessSpecCache[inspected.name] = {
            label = spec.label,
            role = spec.role,
            at = GetTime(),
        }
    else
        BuffBlessSpecCache[inspected.name] = {
            label = "-",
            failed = true,
            at = GetTime(),
        }
    end

    if main:IsShown() then
        Refresh()
    end
end)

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

local closeButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
closeButton:SetWidth(100)
closeButton:SetHeight(24)
closeButton:SetPoint("BOTTOMRIGHT", -16, 12)
closeButton:SetText("Cerrar")
closeButton:SetScript("OnClick", function()
    main:Hide()
end)

local PLAN_LABELS = {
    WARRIOR = "Guerrero",
    PALADIN = "Paladin",
    PRIEST = "Sacerdote",
    DRUID = "Druida",
    DEATHKNIGHT = "Caballero de la Muerte",
    HUNTER = "Cazador",
    MAGE = "Mago",
    WARLOCK = "Brujo",
    SHAMAN = "Chaman",
    ROGUE = "Picaro",
}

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
    if restoreMainOnPlanClose then
        restoreMainOnPlanClose = false
        main:Show()
    end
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
allRow:SetWidth(428)
allRow:SetHeight(32)

local allLabel = allRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
allLabel:SetPoint("LEFT", 4, 0)
allLabel:SetText("Todos:")

for index, id in ipairs(BUFF_ORDER) do
    local buffId = id
    local slot = CreateFrame("Button", nil, allRow)
    slot:SetWidth(32)
    slot:SetHeight(32)
    slot:SetPoint("LEFT", 80 + (index - 1) * 40, 0)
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

local function CyclePlanBuff(class)
    EnsureDB()
    local current = BuffBlessDB.assign[class]
    local nextId

    if not current then
        nextId = 3
    elseif current == 3 then
        nextId = 2
    elseif current == 2 then
        nextId = 1
    elseif current == 1 then
        nextId = 4
    else
        nextId = nil
    end

    BuffBlessDB.assign[class] = nextId
    BroadcastPlan(true)
    UpdatePlanRows()
end

for index, class in ipairs(CLASS_ORDER) do
    local classToken = class
    local row = CreateFrame("Frame", nil, planFrame)
    row:SetPoint("TOPLEFT", 16, -92 - (index - 1) * 38)
    row:SetWidth(428)
    row:SetHeight(36)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetText(PLAN_LABELS[class])

    row.button = CreateFrame("Button", nil, row)
    row.button:SetWidth(32)
    row.button:SetHeight(32)
    row.button:SetPoint("LEFT", 320, 0)
    row.button:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    row.button:SetBackdropColor(0.055, 0.055, 0.07, 1)
    row.button:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)

    row.button.icon = row.button:CreateTexture(nil, "ARTWORK")
    row.button.icon:SetWidth(24)
    row.button.icon:SetHeight(24)
    row.button.icon:SetPoint("CENTER")
    row.button.icon:Hide()

    row.button.plus = row.button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    row.button.plus:SetPoint("CENTER")
    row.button.plus:SetText("+")
    row.button.plus:SetTextColor(0.45, 0.45, 0.5)

    row.button:SetScript("OnClick", function()
        CyclePlanBuff(classToken)
    end)

    row.button:SetScript("OnEnter", function(self)
        EnsureDB()
        local id = BuffBlessDB.assign[classToken]
        self:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(id and BLESSINGS[id].label or "Sin asignar")
        GameTooltip:AddLine("Click para ciclar")
        GameTooltip:Show()
    end)

    row.button:SetScript("OnLeave", function(self)
        EnsureDB()
        local id = BuffBlessDB.assign[classToken]
        if id then
            self:SetBackdropBorderColor(0.55, 0.5, 0.2, 1)
        else
            self:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        end
        GameTooltip:Hide()
    end)

    planRows[class] = row
end

UpdatePlanRows = function()
    EnsureDB()
    for _, class in ipairs(CLASS_ORDER) do
        local id = BuffBlessDB.assign[class]
        local button = planRows[class].button
        if id then
            button.icon:SetTexture(BLESSINGS[id].icon)
            button.icon:Show()
            button.plus:Hide()
            button:SetBackdropBorderColor(0.55, 0.5, 0.2, 1)
        else
            button.icon:Hide()
            button.plus:Show()
            button:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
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

local planCloseButton = CreateFrame("Button", nil, planFrame, "UIPanelButtonTemplate")
planCloseButton:SetWidth(90)
planCloseButton:SetHeight(24)
planCloseButton:SetPoint("BOTTOMRIGHT", -16, 12)
planCloseButton:SetText("Cerrar")
planCloseButton:SetScript("OnClick", function()
    planFrame:Hide()
end)

local planButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
planButton:SetWidth(80)
planButton:SetHeight(24)
planButton:SetPoint("BOTTOMLEFT", 228, 12)
planButton:SetText("Plan")
planButton:SetScript("OnClick", function()
    if not planFrame:IsShown() then
        restoreMainOnPlanClose = main:IsShown()
        main:Hide()
        planFrame:Show()
    end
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

    if UnitInRange then
        local ok, inRange, checked = pcall(UnitInRange, player.unit)
        if ok and checked and not inRange then
            return "range", "out of range"
        end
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
    local roster = GetRoster()
    local buffsByName = {}
    local playersByClass = {}

    for _, player in ipairs(roster) do
        buffsByName[player.name] = ScanUnitBuffs(player.unit)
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
    if restoreMainOnMissingClose then
        restoreMainOnMissingClose = false
        main:Show()
    end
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

local missingScroll = CreateFrame("ScrollFrame", nil, missingFrame, "UIPanelScrollFrameTemplate")
missingScroll:SetPoint("TOPLEFT", 12, -82)
missingScroll:SetPoint("BOTTOMRIGHT", -34, 44)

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

    row.cast = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
    row.cast:SetWidth(22)
    row.cast:SetHeight(22)
    row.cast:SetPoint("LEFT", 400, 0)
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
    if InCombatLockdown() or not entry or not entry.player.unit then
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
            row.cast:Hide()
            row:Hide()
        end
    end
end

missingFrame:SetScript("OnShow", function()
    UpdateMissingWindow()
end)

local missingElapsed = 0
missingFrame:SetScript("OnUpdate", function(_, elapsed)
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

local missingCloseButton = CreateFrame("Button", nil, missingFrame, "UIPanelButtonTemplate")
missingCloseButton:SetWidth(100)
missingCloseButton:SetHeight(24)
missingCloseButton:SetPoint("BOTTOMRIGHT", -16, 12)
missingCloseButton:SetText("Cerrar")
missingCloseButton:SetScript("OnClick", function()
    missingFrame:Hide()
end)

local function OpenMissing()
    if missingFrame:IsShown() then
        return
    end
    if planFrame:IsShown() then
        planFrame:Hide()
    end
    restoreMainOnMissingClose = main:IsShown()
    main:Hide()
    missingFrame:Show()
end

local missingButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
missingButton:SetWidth(100)
missingButton:SetHeight(24)
missingButton:SetPoint("BOTTOMLEFT", 314, 12)
missingButton:SetText("Faltantes")
missingButton:SetScript("OnClick", function()
    OpenMissing()
end)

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
    if restoreMainOnNormalClose then
        restoreMainOnNormalClose = false
        main:Show()
    end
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

local normalClearButton = CreateFrame("Button", nil, normalFrame, "UIPanelButtonTemplate")
normalClearButton:SetWidth(100)
normalClearButton:SetHeight(24)
normalClearButton:SetPoint("BOTTOMLEFT", 16, 12)
normalClearButton:SetText("Limpiar")
normalClearButton:SetScript("OnClick", function()
    EnsureDB()
    BuffBlessDB.normal = {}
    BroadcastPlan(true)
    UpdateNormalsWindow()
end)

local normalCloseButton = CreateFrame("Button", nil, normalFrame, "UIPanelButtonTemplate")
normalCloseButton:SetWidth(100)
normalCloseButton:SetHeight(24)
normalCloseButton:SetPoint("BOTTOMRIGHT", -16, 12)
normalCloseButton:SetText("Cerrar")
normalCloseButton:SetScript("OnClick", function()
    normalFrame:Hide()
end)

local function OpenNormals()
    if normalFrame:IsShown() then
        return
    end
    if planFrame:IsShown() then
        planFrame:Hide()
    end
    if missingFrame:IsShown() then
        missingFrame:Hide()
    end
    restoreMainOnNormalClose = main:IsShown()
    main:Hide()
    normalFrame:Show()
end

local normalButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
normalButton:SetWidth(100)
normalButton:SetHeight(24)
normalButton:SetPoint("BOTTOMLEFT", 420, 12)
normalButton:SetText("Normales")
normalButton:SetScript("OnClick", function()
    OpenNormals()
end)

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
    if restoreMainOnRebuffClose then
        restoreMainOnRebuffClose = false
        main:Show()
    end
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

    row.cast = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
    row.cast:SetWidth(22)
    row.cast:SetHeight(22)
    row.cast:SetPoint("LEFT", 400, 0)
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
            row.cast:Hide()
            row:Hide()
        end
    end
end

rebuffFrame:SetScript("OnShow", function()
    UpdateRebuffWindow()
end)

local rebuffElapsed = 0
rebuffFrame:SetScript("OnUpdate", function(_, elapsed)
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

local rebuffCloseButton = CreateFrame("Button", nil, rebuffFrame, "UIPanelButtonTemplate")
rebuffCloseButton:SetWidth(100)
rebuffCloseButton:SetHeight(24)
rebuffCloseButton:SetPoint("BOTTOMRIGHT", -16, 12)
rebuffCloseButton:SetText("Cerrar")
rebuffCloseButton:SetScript("OnClick", function()
    rebuffFrame:Hide()
end)

local closeAuxWindows

local function OpenRebuff()
    if rebuffFrame:IsShown() then
        return
    end
    if closeAuxWindows then
        closeAuxWindows()
    end
    if planFrame:IsShown() then
        planFrame:Hide()
    end
    if missingFrame:IsShown() then
        missingFrame:Hide()
    end
    if normalFrame:IsShown() then
        normalFrame:Hide()
    end
    restoreMainOnRebuffClose = main:IsShown()
    main:Hide()
    rebuffFrame:Show()
end

local hud = CreateFrame("Frame", "BuffBlessHud", UIParent)
hud:SetWidth(280)
hud:SetHeight(82)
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
    OpenRebuff()
end)

local hudTitle = hud:CreateFontString(nil, "OVERLAY", "GameFontNormal")
hudTitle:SetPoint("TOPLEFT", 12, -8)
hudTitle:SetText("BuffBless")

local hudSummary = hud:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hudSummary:SetPoint("TOPLEFT", 12, -26)
hudSummary:SetWidth(256)
hudSummary:SetJustifyH("LEFT")
hudSummary:SetText("Sin datos")

local hudRebuffButton = CreateFrame("Button", nil, hud)
hudRebuffButton:SetWidth(256)
hudRebuffButton:SetHeight(20)
hudRebuffButton:SetPoint("BOTTOMLEFT", 12, 10)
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
hudRebuffLabel:SetText("Rebuffear")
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
    OpenRebuff()
end)

local function UpdateHUD()
    local missing = BuildMissing()
    local urgent = 0
    local classes = {}

    for _, entry in ipairs(missing) do
        if entry.code == "dead" or entry.code == "offline" or entry.code == "range" then
            urgent = urgent + 1
        end
        if entry.player.fileName then
            classes[entry.player.fileName] = true
        end
    end

    local classCount = 0
    for _ in pairs(classes) do
        classCount = classCount + 1
    end

    if #missing == 0 then
        hudSummary:SetText("Todo cubierto.")
    else
        local buffWord = (#missing == 1) and "buff faltante" or "buffs faltantes"
        local classWord = (classCount == 1) and "clase" or "clases"
        local urgentWord = (urgent == 1) and "urgente" or "urgentes"
        hudSummary:SetText(string.format("%d %s | %d %s | %d %s", #missing, buffWord, classCount, classWord, urgent, urgentWord))
    end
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
    if restorePlanOnPaladinsClose then
        restorePlanOnPaladinsClose = false
        planFrame:Show()
    elseif restoreMainOnPaladinsClose then
        restoreMainOnPaladinsClose = false
        main:Show()
    end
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

local paladinsScroll = CreateFrame("ScrollFrame", nil, paladinsFrame, "UIPanelScrollFrameTemplate")
paladinsScroll:SetPoint("TOPLEFT", 12, -82)
paladinsScroll:SetPoint("BOTTOMRIGHT", -34, 44)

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

local paladinsCloseButton = CreateFrame("Button", nil, paladinsFrame, "UIPanelButtonTemplate")
paladinsCloseButton:SetWidth(100)
paladinsCloseButton:SetHeight(24)
paladinsCloseButton:SetPoint("BOTTOMRIGHT", -16, 12)
paladinsCloseButton:SetText("Cerrar")
paladinsCloseButton:SetScript("OnClick", function()
    paladinsFrame:Hide()
end)

local function OpenPaladins()
    if paladinsFrame:IsShown() then
        return
    end

    restorePlanOnPaladinsClose = false
    restoreMainOnPaladinsClose = false

    if planFrame:IsShown() then
        restorePlanOnPaladinsClose = true
        restoreMainOnPlanClose = false
        planFrame:Hide()
    else
        restoreMainOnPaladinsClose = true
        main:Hide()
    end

    if missingFrame:IsShown() then
        missingFrame:Hide()
    end
    if normalFrame:IsShown() then
        normalFrame:Hide()
    end
    if rebuffFrame:IsShown() then
        rebuffFrame:Hide()
    end

    paladinsFrame:Show()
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

    for _, player in ipairs(GetRoster()) do
        local buffs = ScanUnitBuffs(player.unit)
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
    if restorePlanOnCastersClose then
        restorePlanOnCastersClose = false
        planFrame:Show()
    elseif restoreMainOnCastersClose then
        restoreMainOnCastersClose = false
        main:Show()
    end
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

local castersScroll = CreateFrame("ScrollFrame", nil, castersFrame, "UIPanelScrollFrameTemplate")
castersScroll:SetPoint("TOPLEFT", 12, -82)
castersScroll:SetPoint("BOTTOMRIGHT", -34, 44)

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

BuffBlessCastersCloseButton = CreateFrame("Button", nil, castersFrame, "UIPanelButtonTemplate")
BuffBlessCastersCloseButton:SetWidth(100)
BuffBlessCastersCloseButton:SetHeight(24)
BuffBlessCastersCloseButton:SetPoint("BOTTOMRIGHT", -16, 12)
BuffBlessCastersCloseButton:SetText("Cerrar")
BuffBlessCastersCloseButton:SetScript("OnClick", function()
    castersFrame:Hide()
end)

local function OpenCasters()
    if castersFrame:IsShown() then
        return
    end

    restorePlanOnCastersClose = false
    restoreMainOnCastersClose = false

    if paladinsFrame:IsShown() then
        paladinsFrame:Hide()
    end

    if planFrame:IsShown() then
        restorePlanOnCastersClose = true
        restoreMainOnPlanClose = false
        planFrame:Hide()
    else
        restoreMainOnCastersClose = true
        main:Hide()
    end

    if missingFrame:IsShown() then
        missingFrame:Hide()
    end
    if normalFrame:IsShown() then
        normalFrame:Hide()
    end
    if rebuffFrame:IsShown() then
        rebuffFrame:Hide()
    end

    castersFrame:Show()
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
        if castersFrame:IsShown() then
            castersFrame:Hide()
            return
        end
        if paladinsFrame:IsShown() then
            paladinsFrame:Hide()
            return
        end
        if rebuffFrame:IsShown() then
            rebuffFrame:Hide()
            return
        end
        if normalFrame:IsShown() then
            normalFrame:Hide()
            return
        end
        if missingFrame:IsShown() then
            missingFrame:Hide()
            return
        end
        if planFrame:IsShown() then
            planFrame:Hide()
            return
        end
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
        if normalFrame:IsShown() then
            normalFrame:Hide()
        else
            if rebuffFrame:IsShown() then
                rebuffFrame:Hide()
            end
            if paladinsFrame:IsShown() then
                paladinsFrame:Hide()
            end
            if castersFrame:IsShown() then
                castersFrame:Hide()
            end
            OpenNormals()
        end
    elseif cmd == "paladins" then
        if paladinsFrame:IsShown() then
            paladinsFrame:Hide()
        else
            if castersFrame:IsShown() then
                castersFrame:Hide()
            end
            OpenPaladins()
        end
    elseif cmd == "buffers" or cmd == "casters" then
        if castersFrame:IsShown() then
            castersFrame:Hide()
        else
            if paladinsFrame:IsShown() then
                paladinsFrame:Hide()
            end
            OpenCasters()
        end
    elseif cmd == "rebuff" then
        if rebuffFrame:IsShown() then
            rebuffFrame:Hide()
        else
            if paladinsFrame:IsShown() then
                paladinsFrame:Hide()
            end
            if castersFrame:IsShown() then
                castersFrame:Hide()
            end
            OpenRebuff()
        end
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
    elseif cmd == "plan" then
        if planFrame:IsShown() then
            planFrame:Hide()
        else
            if missingFrame:IsShown() then
                missingFrame:Hide()
            end
            if normalFrame:IsShown() then
                normalFrame:Hide()
            end
            if rebuffFrame:IsShown() then
                rebuffFrame:Hide()
            end
            if paladinsFrame:IsShown() then
                paladinsFrame:Hide()
            end
            if castersFrame:IsShown() then
                castersFrame:Hide()
            end
            restoreMainOnPlanClose = main:IsShown()
            main:Hide()
            planFrame:Show()
        end
    elseif cmd == "planchat" then
        PrintPlan()
    elseif cmd == "missing" then
        if missingFrame:IsShown() then
            missingFrame:Hide()
        else
            if normalFrame:IsShown() then
                normalFrame:Hide()
            end
            if rebuffFrame:IsShown() then
                rebuffFrame:Hide()
            end
            if paladinsFrame:IsShown() then
                paladinsFrame:Hide()
            end
            if castersFrame:IsShown() then
                castersFrame:Hide()
            end
            OpenMissing()
        end
    elseif cmd == "missingchat" then
        PrintMissing()
    elseif cmd == "clear" then
        BuffBlessDB.assign = {}
        BuffBlessDB.normal = {}
        BroadcastPlan(true)
        UpdatePlanRows()
        if normalFrame:IsShown() then
            UpdateNormalsWindow()
        end
        Print("Plan cleared.")
    elseif cmd == "scan" then
        Refresh()
        Print("scan updated.")
    elseif cmd == "specreset" then
        BuffBlessSpecCache = {}
        BuffBlessPendingInspect = nil
        BuffBlessLastInspectAt = 0
        Print("spec cache reset.")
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
        Print("  /buffbless planchat")
        Print("  /buffbless missing")
        Print("  /buffbless missingchat")
        Print("  /buffbless clear")
        Print("  /buffbless scan")
        Print("  /buffbless specreset")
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
