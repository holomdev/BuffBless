local ADDON_NAME = "BuffBless"
local ADDON_VERSION = GetAddOnMetadata(ADDON_NAME, "Version") or "?"

BINDING_HEADER_BUFFBLESS = "BuffBless"
_G["BINDING_NAME_CLICK BuffBlessPartCast:LeftButton"] = "Castear Buffear"

local BUFF_ORDER = { 3, 2, 1, 4 } -- Reyes, Poder, Sabiduría, Salvaguardia

local BLESSINGS = {
    [1] = { key = "WISDOM", label = "Sabiduría", short = "Sab.", en = "Wisdom", spells = { 19742, 25894 } },
    [2] = { key = "MIGHT", label = "Poder", short = "Poder", en = "Might", spells = { 19740, 25782 } },
    [3] = { key = "KINGS", label = "Reyes", short = "Reyes", en = "Kings", spells = { 20217, 25898 } },
    [4] = { key = "SANCTUARY", label = "Salvaguardia", short = "Salv.", en = "Sanctuary", spells = { 20911, 25899 } },
}

local CLASS_ORDER = {
    "WARRIOR", "PALADIN", "PRIEST", "DRUID", "DEATHKNIGHT",
    "HUNTER", "MAGE", "WARLOCK", "SHAMAN", "ROGUE",
}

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
local CLASS_ICON_TCOORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 },
    MAGE = { 0.25, 0.5, 0, 0.25 },
    ROGUE = { 0.5, 0.75, 0, 0.25 },
    DRUID = { 0.75, 1, 0, 0.25 },
    HUNTER = { 0, 0.25, 0.25, 0.5 },
    SHAMAN = { 0.25, 0.5, 0.25, 0.5 },
    PRIEST = { 0.5, 0.75, 0.25, 0.5 },
    WARLOCK = { 0.75, 1, 0.25, 0.5 },
    PALADIN = { 0, 0.25, 0.5, 0.75 },
    DEATHKNIGHT = { 0.25, 0.5, 0.5, 0.75 },
}

local function EnsureDB()
    BuffBlessDB = BuffBlessDB or {}
    BuffBlessDB.version = BuffBlessDB.version or 1
    BuffBlessDB.assign = BuffBlessDB.assign or {}
    BuffBlessDB.normal = BuffBlessDB.normal or {}
    BuffBlessDB.normalLastSeen = BuffBlessDB.normalLastSeen or {}
    BuffBlessDB.prevMine = BuffBlessDB.prevMine or {}
    BuffBlessDB.hud = BuffBlessDB.hud or {}
    BuffBlessDB.syncSeq = BuffBlessDB.syncSeq or 0
    if BuffBlessDB.hud.shown == nil then
        BuffBlessDB.hud.shown = true
    end
end

EnsureDB()

-- Cross-paladin sync cache: rebuilt entirely from live CHAT_MSG_ADDON traffic
-- each session, so it's deliberately NOT part of BuffBlessDB/SavedVariables.
-- Persisting it previously meant "updated" (a GetTime() timestamp, which
-- resets near zero every session) could end up larger than the new session's
-- current time, making PruneOthers' age check go negative and never expire it.
BuffBlessOthers = {}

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

local GetRoster

local function HandleSyncMessage(message, sender)
    EnsureDB()
    local selfName = UnitName("player")
    local selfRealm = GetRealmName and GetRealmName() or ""
    if not sender or sender == selfName or sender == (selfName .. "-" .. selfRealm) then
        return
    end

    local senderInGroup = false
    local needle = string.lower(sender)
    for _, player in ipairs(GetRoster()) do
        local candidate = string.lower(player.name or "")
        if candidate == needle or string.match(candidate, "^([^%-]+)") == needle then
            senderInGroup = true
            break
        end
    end
    if not senderInGroup then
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

    local existing = BuffBlessOthers[sender]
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

    BuffBlessOthers[sender] = {
        seq = seq,
        assign = assign,
        normalCount = normalCount,
        updated = GetTime(),
        version = version,
    }
end

local function PruneOthers()
    local now = GetTime()
    for name, data in pairs(BuffBlessOthers) do
        if not data.updated or (now - data.updated) > 180 then
            BuffBlessOthers[name] = nil
        end
    end
end

BuffBlessSyncEvents = CreateFrame("Frame")
BuffBlessSyncEvents:RegisterEvent("CHAT_MSG_ADDON")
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
    data.greaterName = greaterName
    data.normalName = normalName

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

local function IsPlayerPaladin()
    local _, class = UnitClass("player")
    return class == "PALADIN"
end

GetRoster = function()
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
local LAST_SEEN_TTL = 7200 -- comfortably above Greater Blessing duration (1h) so lost/expired detection still works

local function PruneLastSeen()
    local now = GetTime()
    for key, data in pairs(BuffBlessLastSeen) do
        if not data.at or (now - data.at) > LAST_SEEN_TTL then
            BuffBlessLastSeen[key] = nil
        end
    end
end

local NORMAL_TTL = 86400 -- drop a normal-blessing exception once its player hasn't been seen in a day

local function PruneNormal()
    local now = GetTime()
    for name in pairs(BuffBlessDB.normal) do
        local seenAt = BuffBlessDB.normalLastSeen[name]
        if not seenAt then
            -- first time we've tracked this entry (new, or pre-existing from an
            -- older save) -- stamp it as seen now rather than discarding it.
            BuffBlessDB.normalLastSeen[name] = now
        elseif (now - seenAt) > NORMAL_TTL then
            BuffBlessDB.normal[name] = nil
            BuffBlessDB.normalLastSeen[name] = nil
        end
    end
    for name in pairs(BuffBlessDB.normalLastSeen) do
        if not BuffBlessDB.normal[name] then
            BuffBlessDB.normalLastSeen[name] = nil
        end
    end
end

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

    PruneLastSeen()
    PruneNormal()

    local roster = GetRoster()
    local byName = {}
    for _, player in ipairs(roster) do
        byName[player.name] = ScanUnitBuffs(player.unit)
        if BuffBlessDB.normal[player.name] then
            BuffBlessDB.normalLastSeen[player.name] = now
        end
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

local castHost
local HideAllCastButtons
local AfterFrame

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

main.solidBg = main:CreateTexture(nil, "BACKGROUND")
main.solidBg:SetPoint("TOPLEFT", 12, -12)
main.solidBg:SetPoint("BOTTOMRIGHT", -12, 12)
main.solidBg:SetTexture(0.012, 0.012, 0.018, 1)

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
local function FinishWindowMove()
    main:StopMovingOrSizing()
    dragBar:SetScript("OnUpdate", nil)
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
    if BuffBlessUI and BuffBlessUI.stopChiptune then
        BuffBlessUI.stopChiptune()
    end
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

local activeTab = 1
local tabButtons = {}
local tabDescription
local SelectTab

local tabDescriptions = {
    "",
    "",
    "Consulta: quién tiene algo pendiente y qué cubre cada paladín.",
    "",
}

local REASON_ORDER = { dead = 1, offline = 2, range = 3, expired = 4, lost = 5, never = 6, notgroup = 7 }

local function IsOutOfRange(player, id)
    local buff = BLESSINGS and BLESSINGS[id]
    local spellInRange = nil

    if buff and IsSpellInRange then
        local spellNames = { buff.greaterName, buff.normalName }
        for _, spellName in ipairs(spellNames) do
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
        if seen.expiration and seen.expiration > GetTime() then
            return "lost", "se perdió"
        end
        return "expired", "vencido"
    end

    return "never", "nunca tuvo"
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
            local data = buffsByName[player.name][id]
            if not (data and data.greater) then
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
    BuffBlessDB.hud.shown = shown and true or false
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
    hud.moving = true
    hud:StartMoving()
end)

hud.button:SetScript("OnDragStop", function()
    hud:StopMovingOrSizing()
    hud.moving = false
    hud.justMoved = true
    AfterFrame(function()
        hud.justMoved = false
    end)
    local point, _, _, x, y = hud:GetPoint(1)
    if point then
        BuffBlessDB.hud.point = point
        BuffBlessDB.hud.x = x
        BuffBlessDB.hud.y = y
    end
end)

hud.button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("BuffBless")
    GameTooltip:AddLine("Click: abrir Buffear", 0.9, 0.85, 0.7)
    GameTooltip:AddLine("Click derecho: ocultar", 0.8, 0.8, 0.75)
    GameTooltip:AddLine("Arrastrar: mover", 0.8, 0.8, 0.75)
    GameTooltip:Show()
end)
hud.button:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

OpenMyPart = function()
    if SelectTab then
        local ok = pcall(SelectTab, 1, true)
        if ok then
            return
        end
    end
    main:Show()
end

local function UpdateHUD()
    if BuffBlessUIError then
        hud.text:SetText("Buffs · error")
        hud.text:SetTextColor(0.95, 0.55, 0.5)
        hud:SetBackdropBorderColor(0.55, 0.2, 0.2, 1)
        return
    end
    if not IsPlayerPaladin() then
        hud.text:SetText("Buffs · consulta")
        hud.text:SetTextColor(0.7, 0.7, 0.65)
        hud:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        return
    end
    if not BuffBlessUI or not BuffBlessUI.getTasks then
        hud.text:SetText("Buffs")
        hud.text:SetTextColor(0.7, 0.7, 0.65)
        hud:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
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
        hud.text:SetText("Buffs · falta " .. (missingPlayers > 0 and missingPlayers or #actionable))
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

    hud.text:SetText("Buffs · sin plan")
    hud.text:SetTextColor(0.75, 0.75, 0.7)
    hud:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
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

local UpdateMinimapButton

local hudEvents = CreateFrame("Frame")
hudEvents:RegisterEvent("ADDON_LOADED")
hudEvents:RegisterEvent("PLAYER_LOGIN")
hudEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
hudEvents:SetScript("OnEvent", function(_, event, arg1)
    if (event == "ADDON_LOADED" and arg1 == ADDON_NAME) or event == "PLAYER_LOGIN" then
        EnsureDB()
        ApplyHudPosition()
        if BuffBlessDB.hud.shown ~= false then
            hud:Show()
        else
            hud:Hide()
        end
        UpdateMinimapButton()
    elseif event == "PLAYER_REGEN_ENABLED" and not main:IsShown() then
        HideAllCastButtons()
        if castHost then
            castHost:Hide()
        end
    end
end)

local minimapButton
UpdateMinimapButton = function()
    if not minimapButton then
        return
    end
    local angle = BuffBlessDB.minimapAngle or 220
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
            BuffBlessDB.minimapAngle = angle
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
        GameTooltip:AddLine("Click: abrir Buffear", 0.9, 0.85, 0.7)
        GameTooltip:AddLine("Click derecho: mostrar/ocultar HUD", 0.8, 0.8, 0.75)
        GameTooltip:AddLine("Arrastrar: mover el icono", 0.8, 0.8, 0.75)
        GameTooltip:Show()
    end)
    minimapButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    UpdateMinimapButton()
end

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
    local selfName = UnitName("player") or "Tú"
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
                row.assign = BuffBlessDB.assign or {}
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
        return text ~= "" and ("Plan: " .. text) or "Sin plan"
    end

    if row.hasAddon then
        local counts = {}
        for _, id in pairs(row.assign or {}) do
            counts[id] = (counts[id] or 0) + 1
        end
        local text = FormatBuffCounts(counts)
        return text ~= "" and ("Addon: " .. text) or "Addon · sin asignaciones"
    end

    local text = FormatBuffCounts(row.castCounts)
    return text ~= "" and ("Sin addon · " .. text) or "Sin addon · sin buffs vistos"
end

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
    part.pageHeight = 424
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
    part.primary.title:SetWidth(360)
    part.primary.title:SetText("")

    part.primary.detail = part.primary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.primary.detail:SetPoint("TOPLEFT", 72, -38)
    part.primary.detail:SetWidth(360)
    part.primary.detail:SetText("")

    part.primary.time = part.primary:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    part.primary.time:SetPoint("TOPRIGHT", -14, -14)
    part.primary.time:SetText("")

    part.primary.warning = part.primary:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    part.primary.warning:SetPoint("BOTTOMRIGHT", -14, 44)
    part.primary.warning:SetText("SIN SÍMBOLO")
    part.primary.warning:SetTextColor(1, 0.4, 0.3)
    part.primary.warning:Hide()

    part.cast = CreateFrame("Button", "BuffBlessPartCast", castHost, "SecureActionButtonTemplate")
    part.cast:SetWidth(150)
    part.cast:SetHeight(30)
    part.cast:SetPoint("CENTER", castHost, "CENTER")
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

    local function PositionPartCast()
        if activeTab ~= 1 or not part:IsShown() or not part.primary:IsShown() then
            return
        end
        local left = part.primary:GetLeft()
        local right = part.primary:GetRight()
        local top = part.primary:GetTop()
        local bottom = part.primary:GetBottom()
        if not left or not right or not top or not bottom then
            return
        end
        local width = part.cast:GetWidth() or 150
        castHost:ClearAllPoints()
        castHost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", right - 12 - width / 2, (top + bottom) / 2)
    end
    BuffBlessUI.positionCast = PositionPartCast

    part.idleButton = CreateFrame("Button", nil, part, "OptionsButtonTemplate")
    part.idleButton:SetWidth(150)
    part.idleButton:SetHeight(30)
    part.idleButton:SetPoint("RIGHT", part.primary, "RIGHT", -12, 0)
    part.idleButton:SetFrameLevel(part:GetFrameLevel() + 3)
    part.idleButton:SetText("Nada que castear")
    part.idleButton:Disable()
    part.idleButton:Hide()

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

    part.coverageHeader = part:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    part.coverageHeader:SetText("Cobertura de Buffear")

    part.coverageCount = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.coverageCount:SetJustifyH("RIGHT")
    part.coverageCount:SetText("")

    part.coverageDivider = part:CreateTexture(nil, "BACKGROUND")
    part.coverageDivider:SetHeight(1)
    part.coverageDivider:SetTexture(0.55, 0.48, 0.3, 0.45)

    part.coverageSummary = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.coverageSummary:SetJustifyH("LEFT")
    part.coverageSummary:SetWidth(600)
    part.coverageSummary:SetText("")
    part.coverageSummary:Hide()

    part.coverageRows = {}
    for index = 1, 10 do
        local row = CreateFrame("Frame", nil, part)
        row:SetWidth(628)
        row:SetHeight(24)
        row:Hide()

        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, (index % 2 == 0) and 0.03 or 0.055)

        row.className = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.className:SetPoint("LEFT", 8, 0)
        row.className:SetWidth(140)

        row.buffIcon = row:CreateTexture(nil, "ARTWORK")
        row.buffIcon:SetWidth(18)
        row.buffIcon:SetHeight(18)
        row.buffIcon:SetPoint("LEFT", 152, 0)

        row.buffName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.buffName:SetPoint("LEFT", 174, 0)
        row.buffName:SetWidth(100)

        row.barBg = row:CreateTexture(nil, "ARTWORK")
        row.barBg:SetPoint("LEFT", 235, 0)
        row.barBg:SetWidth(180)
        row.barBg:SetHeight(7)
        row.barBg:SetTexture(0.16, 0.16, 0.18, 0.9)
        row.barBg:Hide()

        row.barFill = row:CreateTexture(nil, "OVERLAY")
        row.barFill:SetPoint("LEFT", 235, 0)
        row.barFill:SetHeight(7)
        row.barFill:SetWidth(1)
        row.barFill:SetTexture(0.3, 0.8, 0.35, 1)
        row.barFill:Hide()

        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.count:SetPoint("RIGHT", -170, 0)
        row.count:SetWidth(40)
        row.count:SetJustifyH("RIGHT")

        row.status = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.status:SetPoint("RIGHT", -8, 0)
        row.status:SetWidth(150)
        row.status:SetJustifyH("RIGHT")

        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            for _, line in ipairs(self.tooltipLines or {}) do
                GameTooltip:AddLine(line.text, line.r or 1, line.g or 1, line.b or 1, true)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        part.coverageRows[index] = row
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
    part.covered:SetPoint("BOTTOM", 0, 8)
    part.covered:SetWidth(340)
    part.covered:SetJustifyH("CENTER")
    part.covered:SetText("")

    part.combat = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.combat:SetPoint("BOTTOMRIGHT", -14, 8)
    part.combat:SetText("")

    part.symbolFrame = CreateFrame("Frame", nil, part)
    part.symbolFrame:SetWidth(120)
    part.symbolFrame:SetHeight(18)
    part.symbolFrame:SetPoint("BOTTOMLEFT", 10, 4)
    part.symbolFrame:EnableMouse(true)

    part.symbolText = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.symbolText:SetPoint("BOTTOMLEFT", 14, 8)
    part.symbolText:SetText("Símbolos: 0")

    part.symbolFrame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Símbolo de Reyes")
        GameTooltip:AddLine("Cada bendición mayor consume 1.", 0.8, 0.8, 0.75)
        GameTooltip:Show()
    end)
    part.symbolFrame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local function MakeSectionDivider(y)
        local line = part:CreateTexture(nil, "BACKGROUND")
        line:SetPoint("BOTTOMLEFT", 12, y)
        line:SetPoint("BOTTOMRIGHT", -12, y)
        line:SetHeight(1)
        line:SetTexture(0.55, 0.48, 0.3, 0.45)
        return line
    end

    part.dividerFooter = MakeSectionDivider(28)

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
            local id = BuffBlessDB.assign[class]
            if id then
                local total = 0
                local count = 0
                local minExpiry = 0
                local candidate = nil
                local dead = 0
                local out = 0
                local offline = 0
                local minorCount = 0
                local deadNames = {}
                local outNames = {}
                local offlineNames = {}
                local minorNames = {}
                local coveredNames = {}

                for _, player in ipairs(scan.roster) do
                    if player.fileName == class then
                        total = total + 1
                        local buffs = scan.byName[player.name] or {}
                        local data = buffs[id]
                        if data and data.greater then
                            count = count + 1
                            coveredNames[#coveredNames + 1] = player.name
                            local exp = data.expiration or 0
                            if exp > 0 and (minExpiry == 0 or exp < minExpiry) then
                                minExpiry = exp
                            end
                        else
                            if data then
                                minorCount = minorCount + 1
                                minorNames[#minorNames + 1] = player.name
                            end
                            if player.isOffline then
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
                        minorCount = minorCount,
                        deadNames = deadNames,
                        outNames = outNames,
                        offlineNames = offlineNames,
                        minorNames = minorNames,
                        coveredNames = coveredNames,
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
                            elseif minorCount > 0 then
                                task.reason = "solo tienen la menor"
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
        if not main:IsShown() or activeTab ~= 1 or not part:IsShown() then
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
        local castWasShown = part.cast:IsShown()
        part.cast:Hide()
        part.castWanted = false
        part.primary.warning:Hide()
        part.idleButton:Hide()

        local symbols = GetItemCount and (GetItemCount(21177) or 0) or 0
        part.symbolText:SetText("Símbolos: " .. symbols)
        if symbols == 0 then
            part.symbolText:SetTextColor(1, 0.4, 0.3)
        elseif symbols < 5 then
            part.symbolText:SetTextColor(0.95, 0.7, 0.35)
        else
            part.symbolText:SetTextColor(0.7, 0.85, 0.65)
        end

        local scan = GetScan()
        local present = {}
        for _, player in ipairs(scan.roster or {}) do
            if player.fileName then
                present[player.fileName] = true
            end
        end

        local primaryTask = actionable[1]
        local allEntries = {}
        for _, task in ipairs(tasks) do
            if task.class and not task.normal and present[task.class] then
                allEntries[#allEntries + 1] = task
            end
        end

        table.sort(allEntries, function(a, b)
            if a.covered ~= b.covered then
                return not a.covered
            end
            if not a.covered then
                if a.castable ~= b.castable then
                    return a.castable and true or false
                end
                if a.missing ~= b.missing then
                    return a.missing > b.missing
                end
            end
            local ea = a.minExpiry > 0 and a.minExpiry or 999999
            local eb = b.minExpiry > 0 and b.minExpiry or 999999
            return ea < eb
        end)

        local entries = {}
        local allCovered = (#actionable == 0 and #allEntries > 0)
        if allCovered then
            entries = allEntries
        else
            for _, task in ipairs(allEntries) do
                if not (primaryTask and not primaryTask.normal and task.class == primaryTask.class) then
                    entries[#entries + 1] = task
                end
            end
        end

        local coveredPlayers = 0
        local totalPlayers = 0
        for _, task in ipairs(allEntries) do
            coveredPlayers = coveredPlayers + task.count
            totalPlayers = totalPlayers + task.total
        end

        for _, row in ipairs(part.coverageRows) do
            row:Hide()
        end

        for index, task in ipairs(entries) do
            local row = part.coverageRows[index]
            if row then
                row:Show()
                local id = task.id
                local class = task.class
                local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
                row.className:SetText(PLAN_LABELS[class] or class)
                if color then
                    row.className:SetTextColor(color.r, color.g, color.b)
                else
                    row.className:SetTextColor(0.95, 0.86, 0.6)
                end

                row.buffIcon:SetTexture(BLESSINGS[id].icon)
                row.buffName:SetText(BLESSINGS[id].label)
                row.count:SetText(task.covered and "" or string.format("%d/%d", task.count, task.total))

                local lines = {
                    { text = (PLAN_LABELS[class] or class) .. " · " .. BLESSINGS[id].label, r = 1, g = 0.9, b = 0.7 },
                }

                if task.covered then
                    local timeText = task.minExpiry > 0 and FormatTime(task.minExpiry) or "Cubierto"
                    row.status:SetText(timeText)
                    local remaining = task.minExpiry > 0 and (task.minExpiry - GetTime()) or 9999
                    if remaining <= 60 then
                        row.status:SetTextColor(1, 0.45, 0.35)
                    elseif remaining <= 300 then
                        row.status:SetTextColor(0.95, 0.75, 0.35)
                    else
                        row.status:SetTextColor(0.65, 0.9, 0.65)
                    end
                    lines[#lines + 1] = { text = "Cubierto " .. task.count .. "/" .. task.total, r = 0.65, g = 0.9, b = 0.65 }
                    if (task.coveredNames or {})[1] then
                        lines[#lines + 1] = { text = "Con buff: " .. ListNames(task.coveredNames), r = 0.65, g = 0.85, b = 0.65 }
                    end
                elseif task.castable then
                    row.status:SetText("Falta " .. task.missing)
                    row.status:SetTextColor(1, 0.75, 0.35)
                    lines[#lines + 1] = { text = "Faltan " .. task.missing, r = 1, g = 0.75, b = 0.35 }
                else
                    row.status:SetText("Bloqueado")
                    row.status:SetTextColor(0.85, 0.55, 0.5)
                    lines[#lines + 1] = { text = task.reason or "Sin objetivo", r = 0.85, g = 0.55, b = 0.5 }
                end

                if (task.outNames or {})[1] then
                    lines[#lines + 1] = { text = "Fuera de rango: " .. ListNames(task.outNames), r = 0.85, g = 0.7, b = 0.55 }
                end
                if (task.deadNames or {})[1] then
                    lines[#lines + 1] = { text = "Muertos: " .. ListNames(task.deadNames), r = 0.85, g = 0.55, b = 0.5 }
                end
                if (task.offlineNames or {})[1] then
                    lines[#lines + 1] = { text = "Desconectados: " .. ListNames(task.offlineNames), r = 0.7, g = 0.7, b = 0.7 }
                end
                if (task.minorNames or {})[1] then
                    lines[#lines + 1] = { text = "Con menor: " .. ListNames(task.minorNames), r = 0.85, g = 0.7, b = 0.45 }
                end

                row.tooltipLines = lines
            end
        end

        if totalPlayers > 0 then
            part.coverageCount:SetText(string.format("%d de %d jugadores", coveredPlayers, totalPlayers))
        else
            part.coverageCount:SetText("")
        end

        local contentBottom = (allCovered or primaryTask) and 100 or 40
        local headerY = contentBottom + 16
        local rowsTop = (not allCovered and #allEntries > 0) and (headerY + 22) or (contentBottom + 16)
        local pageHeight = rowsTop + #entries * 24 + 58
        if pageHeight < 260 then
            pageHeight = 260
        end

        part:SetHeight(pageHeight)
        part.pageHeight = pageHeight
        part.coverageHeader:ClearAllPoints()
        part.coverageHeader:SetPoint("TOPLEFT", 10, -headerY)
        part.coverageCount:ClearAllPoints()
        part.coverageCount:SetPoint("TOPRIGHT", -10, -headerY)
        part.coverageDivider:ClearAllPoints()
        part.coverageDivider:SetPoint("TOPLEFT", 12, -(headerY - 10))
        part.coverageDivider:SetPoint("TOPRIGHT", -12, -(headerY - 10))
        if not allCovered and #allEntries > 0 then
            part.coverageHeader:Show()
            part.coverageCount:Show()
            part.coverageDivider:Show()
        else
            part.coverageHeader:Hide()
            part.coverageCount:Hide()
            part.coverageDivider:Hide()
        end

        for index, row in ipairs(part.coverageRows) do
            if index <= #entries then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 6, -(rowsTop + (index - 1) * 24))
            end
        end

        part.coverageSummary:Hide()
        part.coverageSummary:SetText("")


        if #actionable == 0 then
            if allCovered then
                local first = allEntries[1]
                part.empty:Hide()
                part.emptyButton:Hide()
                part.primary:Show()
                part.primary.icon:SetTexture(BLESSINGS[first.id].icon)
                part.primary.title:SetText("Todo cubierto")
                part.primary.title:SetTextColor(0.62, 0.9, 0.62)
                part.primary.detail:SetText(string.format("%d de %d jugadores · La próxima vence en %s",
                    coveredPlayers, totalPlayers,
                    first.minExpiry > 0 and FormatTime(first.minExpiry) or "??:??"))
                part.primary.detail:SetTextColor(0.72, 0.88, 0.7)
                part.primary.time:SetText("")
                part.primary:SetBackdropBorderColor(0.3, 0.6, 0.32, 1)
                part.primary.icon:SetAlpha(1)
                part.cast:Hide()
                part.idleButton:Show()
            elseif #allEntries > 0 then
                part.empty:Hide()
                part.emptyButton:Hide()
                part.primary:Hide()
                part.idleButton:Hide()
            else
                part.primary:Hide()
                part.idleButton:Hide()
                part.empty:Show()
                part.emptyButton:Show()
                part.empty:SetText("No tenés un plan personal todavía.")
            end
            part.covered:SetText("")
        else
            part.empty:Hide()
            part.emptyButton:Hide()

            local primary = actionable[1]
            part.primary:Show()
            part.primary.title:SetTextColor(0.95, 0.85, 0.6)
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
                if (primary.minorCount or 0) > 0 then
                    extra = extra .. " · " .. ListNames(primary.minorNames or {}) .. " con menor"
                end

                if primary.normal then
                    part.primary.detail:SetText("Buff menor de 10 min · objetivo " .. primary.candidate.name .. extra)
                else
                    part.primary.detail:SetText(string.format("%d de %s sin buff · objetivo %s%s", primary.missing, PLAN_LABELS[primary.class], primary.candidate.name, extra))
                end
                part.primary.detail:SetTextColor(0.95, 0.8, 0.55)
                part.primary:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
                part.primary.icon:SetAlpha(1)

                if not InCombatLockdown() and IsPlayerPaladin() then
                    local normalID = BLESSINGS[primary.id].spells[1]
                    local greaterID = BLESSINGS[primary.id].spells[2]
                    local normalKnown = not IsSpellKnown or IsSpellKnown(normalID)
                    local greaterKnown = not IsSpellKnown or IsSpellKnown(greaterID)
                    local castID
                    local castMenor = false
                    local noSymbolFallback = false
                    local noSymbol = greaterKnown and symbols == 0 and not primary.normal

                    if noSymbol then
                        part.primary.warning:Show()
                    end

                    if primary.normal then
                        if normalKnown then
                            castID = normalID
                            castMenor = true
                        end
                    elseif greaterKnown and symbols > 0 then
                        castID = greaterID
                    elseif normalKnown and (not greaterKnown or primary.missing == 1) then
                        castID = normalID
                        castMenor = true
                        if greaterKnown then
                            noSymbolFallback = true
                            part.primary.detail:SetText("Sin Símbolo de Reyes; se usará la menor de 10 min · objetivo " .. primary.candidate.name)
                            part.primary.detail:SetTextColor(1, 0.55, 0.35)
                        else
                            part.primary.detail:SetText("No tenés la mayor; se usará la menor de 10 min · objetivo " .. primary.candidate.name)
                        end
                    end

                    local spellName = castID and GetSpellInfo(castID) or nil
                    if spellName then
                        part.cast:SetAttribute("spell", spellName)
                        part.cast:SetAttribute("unit", primary.candidate.unit)
                        part.cast.spellName = spellName
                        part.cast.unitName = primary.candidate.name
                        local bindingKey = GetBindingKey and GetBindingKey("CLICK BuffBlessPartCast:LeftButton") or nil
                        if castMenor then
                            part.cast.label:SetText("Castear menor")
                        elseif bindingKey then
                            part.cast.label:SetText("Castear · " .. bindingKey)
                        else
                            part.cast.label:SetText("Castear")
                        end
                        if noSymbolFallback then
                            part.cast:SetBackdropBorderColor(0.8, 0.3, 0.2, 1)
                        else
                            part.cast:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
                        end
                        part.castWanted = true
                        if castWasShown then
                            PositionPartCast()
                            part.cast:Show()
                        else
                            AfterFrame(function()
                                if part.castWanted and activeTab == 1 and part:IsShown()
                                    and part.primary:IsShown() and not InCombatLockdown() then
                                    PositionPartCast()
                                    part.cast:Show()
                                end
                            end)
                        end
                    elseif greaterKnown and symbols == 0 then
                        local missingText = primary.missing > 1 and (" · faltan " .. primary.missing) or ""
                        part.primary.detail:SetText("Sin Símbolo de Reyes" .. missingText)
                        part.primary.detail:SetTextColor(1, 0.55, 0.35)
                        part.primary.warning:Show()
                        part.primary:SetBackdropBorderColor(0.55, 0.3, 0.2, 1)
                        part.primary.icon:SetAlpha(0.55)
                    else
                        part.primary.detail:SetText("No conocés " .. BLESSINGS[primary.id].label .. " mayor ni menor.")
                        part.primary.detail:SetTextColor(0.85, 0.65, 0.6)
                        part.primary:SetBackdropBorderColor(0.55, 0.3, 0.2, 1)
                        part.primary.icon:SetAlpha(0.55)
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

            if not IsPlayerPaladin() then
                part.primary.detail:SetText((part.primary.detail:GetText() or "") .. " · Solo consulta")
            end

            part.covered:SetText("")
        end

        if not IsPlayerPaladin() then
            part.combat:SetText("Solo consulta")
            part.combat:SetTextColor(0.7, 0.7, 0.65)
        elseif InCombatLockdown() then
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

    -- The cast button's spell/unit attributes drive the keybinding (CLICK
    -- BuffBlessPartCast:LeftButton), which fires whether or not the window is
    -- open. UpdatePart() only refreshes them while the Buffear tab is visible,
    -- so without this they'd otherwise stay stale (pointing at an old unit
    -- token or a spell that's no longer the right one to cast) while the
    -- window is closed. Runs independently of UI visibility.
    local function RefreshCastAttributes()
        if InCombatLockdown() then
            return
        end
        if not IsPlayerPaladin() then
            part.cast:SetAttribute("spell", nil)
            part.cast:SetAttribute("unit", nil)
            return
        end

        local primary = BuildPartTasks()[1]
        if not primary or primary.covered or not primary.castable then
            part.cast:SetAttribute("spell", nil)
            part.cast:SetAttribute("unit", nil)
            return
        end

        local normalID = BLESSINGS[primary.id].spells[1]
        local greaterID = BLESSINGS[primary.id].spells[2]
        local normalKnown = not IsSpellKnown or IsSpellKnown(normalID)
        local greaterKnown = not IsSpellKnown or IsSpellKnown(greaterID)
        local symbols = GetItemCount and (GetItemCount(21177) or 0) or 0
        local castID

        if primary.normal then
            if normalKnown then
                castID = normalID
            end
        elseif greaterKnown and symbols > 0 then
            castID = greaterID
        elseif normalKnown and (not greaterKnown or primary.missing == 1) then
            castID = normalID
        end

        local spellName = castID and GetSpellInfo(castID) or nil
        if spellName then
            part.cast:SetAttribute("spell", spellName)
            part.cast:SetAttribute("unit", primary.candidate.unit)
        else
            part.cast:SetAttribute("spell", nil)
            part.cast:SetAttribute("unit", nil)
        end
    end

    local castAttrTicker = CreateFrame("Frame")
    local castAttrElapsed = 0
    castAttrTicker:SetScript("OnUpdate", function(_, elapsed)
        castAttrElapsed = castAttrElapsed + elapsed
        if castAttrElapsed >= 1 then
            castAttrElapsed = 0
            RefreshCastAttributes()
        end
    end)
    RefreshCastAttributes()
    BuffBlessUI.refreshCastAttributes = RefreshCastAttributes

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
            for _, class in ipairs(CLASS_ORDER) do
                BuffBlessDB.assign[class] = buffId
            end
            plan.lastAllId = buffId
            BroadcastPlan(true)
            UpdatePlan()
        end)
        plan.allButtons[buffId] = button
    end

    plan.colClass = plan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    plan.colClass:SetPoint("TOPLEFT", 8, -54)
    plan.colClass:SetText("Clase")

    plan.colChosen = plan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    plan.colChosen:SetPoint("TOPLEFT", 200, -54)
    plan.colChosen:SetText("Elegida")

    local columnLabels = { "Reyes", "Poder", "Sabid.", "Salvag." }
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

        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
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
        row.name:SetPoint("LEFT", 32, 0)
        row.name:SetWidth(160)
        row.name:SetText(PLAN_LABELS[class])
        if color then
            row.name:SetTextColor(color.r, color.g, color.b)
        else
            row.name:SetTextColor(0.95, 0.86, 0.6)
        end

        row.chosen = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.chosen:SetPoint("LEFT", 200, 0)
        row.chosen:SetWidth(160)
        row.chosen:SetText("")

        row.cells = {}
        for slotIndex, id in ipairs(BUFF_ORDER) do
            local buffId = id
            local cell = CreateFrame("Button", nil, row)
            cell:SetWidth(28)
            cell:SetHeight(26)
            cell:SetPoint("LEFT", 396 + (slotIndex - 1) * 50, 0)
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
                if BuffBlessDB.assign[classToken] == buffId then
                    BuffBlessDB.assign[classToken] = nil
                else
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
        BuffBlessDB.assign = {}
        for class, value in pairs(BuffBlessDB.prevMine or {}) do
            BuffBlessDB.assign[class] = value
        end
        BroadcastPlan(true)
        UpdatePlan()
    end)

    plan.doneButton = CreateFrame("Button", nil, plan, "OptionsButtonTemplate")
    plan.doneButton:SetWidth(120)
    plan.doneButton:SetHeight(28)
    plan.doneButton:SetPoint("BOTTOMRIGHT", -10, 6)
    plan.doneButton:SetText("Listo")
    plan.doneButton:SetBackdropColor(0.2, 0.16, 0.06, 1)
    plan.doneButton:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
    if plan.doneButton:GetFontString() then
        plan.doneButton:GetFontString():SetTextColor(0.95, 0.82, 0.45)
    end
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
    plan.normalButton:SetWidth(120)
    plan.normalButton:SetHeight(24)
    plan.normalButton:SetPoint("BOTTOM", 0, 8)
    plan.normalButton:SetText("Excepciones")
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
            local selectedId = BuffBlessDB.assign[class]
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
                cell.icon:SetAlpha(selected and 1 or 0.35)
                if selected then
                    cell:SetBackdropBorderColor(0.85, 0.65, 0.2, 1)
                else
                    cell:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
                end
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
            BuffBlessDB.prevMine = {}
            for class, value in pairs(BuffBlessDB.assign) do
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
    raid.header:SetText("Cobertura real · paladines sin addon se detectan por sus buffs.")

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
    raid.paladinTitle:SetText("Paladines detectados")

    raid.paladinMore = raid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    raid.paladinMore:SetPoint("TOPRIGHT", -10, -258)
    raid.paladinMore:SetJustifyH("RIGHT")
    raid.paladinMore:SetText("")

    raid.paladinRows = {}
    for index = 1, 6 do
        local row = CreateFrame("Frame", nil, raid)
        row:SetPoint("TOPLEFT", 8, -276 - (index - 1) * 24)
        row:SetWidth(624)
        row:SetHeight(24)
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
            raid.header:SetText("Cobertura real · sin pendientes.")
            raid.more:SetText("")
        else
            raid.header:SetText("Cobertura real · paladines sin addon se detectan por sus buffs.")
            raid.more:SetText(string.format("%d pendiente%s", #missing, #missing == 1 and "" or "s"))
            if #missing > #raid.rows then
                raid.more:SetText(string.format("Mostrando %d de %d", #raid.rows, #missing))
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
        if #paladins > #raid.paladinRows then
            raid.paladinMore:SetText(string.format("Mostrando %d de %d", #raid.paladinRows, #paladins))
        else
            raid.paladinMore:SetText(string.format("%d en raid", #paladins))
        end
        for index, row in ipairs(raid.paladinRows) do
            local paladin = paladins[index]
            if paladin then
                row:Show()
                local summary = FormatPaladinSummary(paladin)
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

    local credits = NewPage()
    BuffBlessUI.credits = credits

    credits.imageFrame = CreateFrame("Frame", nil, credits)
    credits.imageFrame:SetWidth(236)
    credits.imageFrame:SetHeight(236)
    credits.imageFrame:SetPoint("TOPLEFT", 18, -14)
    credits.imageFrame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    credits.imageFrame:SetBackdropColor(0.03, 0.03, 0.04, 0.9)
    credits.imageFrame:SetBackdropBorderColor(0.55, 0.45, 0.22, 1)

    credits.image = credits.imageFrame:CreateTexture(nil, "ARTWORK")
    credits.image:SetPoint("TOPLEFT", 7, -7)
    credits.image:SetPoint("BOTTOMRIGHT", -7, 7)
    credits.imageLoaded = false

    credits.title = credits:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    credits.title:SetPoint("TOPLEFT", 278, -18)
    credits.title:SetText("Créditos")

    credits.version = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    credits.version:SetPoint("TOPLEFT", 278, -50)
    credits.version:SetText("BuffBless " .. ADDON_VERSION)

    credits.author = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    credits.author:SetPoint("TOPLEFT", 278, -78)
    credits.author:SetText("Hecho por Felposo")

    credits.status = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    credits.status:SetPoint("TOPLEFT", 278, -146)
    credits.status:SetText("Detenida")

    local function StopChiptune()
        if credits.playing or credits.soundHandle then
            if StopSound and credits.soundHandle then
                pcall(StopSound, credits.soundHandle)
            end
            if StopMusic then
                StopMusic()
            end
        end
        if credits.boostedMusic and SetCVar then
            SetCVar("Sound_MusicVolume", credits.savedMusicVolume or "0.4")
        end
        credits.boostedMusic = false
        credits.savedMusicVolume = nil
        credits.soundHandle = nil
        credits.playing = false
        credits.status:SetText("Detenida")
    end

    local function PlayChiptune()
        StopChiptune()
        local path = "Interface\\AddOns\\BuffBless\\Media\\chiptune.mp3"
        if PlayMusic then
            if GetCVar and SetCVar then
                local volume = tonumber(GetCVar("Sound_MusicVolume") or "")
                if volume and volume <= 0.001 then
                    credits.savedMusicVolume = GetCVar("Sound_MusicVolume")
                    credits.boostedMusic = true
                    SetCVar("Sound_MusicVolume", "0.4")
                end
            end
            PlayMusic(path)
            credits.playing = true
            credits.status:SetText("Reproduciendo...")
        else
            credits.status:SetText("No se pudo reproducir")
        end
    end

    credits.playButton = CreateFrame("Button", nil, credits, "OptionsButtonTemplate")
    credits.playButton:SetWidth(120)
    credits.playButton:SetHeight(26)
    credits.playButton:SetPoint("TOPLEFT", 278, -110)
    credits.playButton:SetText("Reproducir")
    credits.playButton:SetScript("OnClick", PlayChiptune)

    credits.stopButton = CreateFrame("Button", nil, credits, "OptionsButtonTemplate")
    credits.stopButton:SetWidth(100)
    credits.stopButton:SetHeight(26)
    credits.stopButton:SetPoint("LEFT", credits.playButton, "RIGHT", 8, 0)
    credits.stopButton:SetText("Detener")
    credits.stopButton:SetScript("OnClick", StopChiptune)

    BuffBlessUI.stopChiptune = StopChiptune
    credits:SetScript("OnHide", StopChiptune)
    credits:SetScript("OnShow", function()
        if not credits.imageLoaded then
            credits.image:SetTexture("Interface\\AddOns\\BuffBless\\Media\\credits.tga")
            credits.imageLoaded = true
        end
        credits.version:SetText("BuffBless " .. ADDON_VERSION)
    end)
end

local ok, err = pcall(BuildNewUI)
if not ok then
    BuffBlessUIError = tostring(err)
    Print("|cffff5555BuffBless UI error:|r " .. BuffBlessUIError)
else
    local okHud, errHud = pcall(UpdateHUD)
    if not okHud then
        BuffBlessUIError = tostring(errHud)
        Print("|cffff5555BuffBless HUD error:|r " .. BuffBlessUIError)
    end
end

HideAllCastButtons = function()
    if InCombatLockdown() then
        return
    end
    if BuffBlessUI and BuffBlessUI.part and BuffBlessUI.part.cast then
        BuffBlessUI.part.cast:Hide()
    end
end

SelectTab = function(index, showMain)
    if not BuffBlessUI or not BuffBlessUI.part or not BuffBlessUI.plan or not BuffBlessUI.raid or not BuffBlessUI.credits then
        if showMain then
            main:Show()
        end
        return
    end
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

    pageHost:Show()
    ShowFrame(BuffBlessUI.part, index == 1)
    ShowFrame(BuffBlessUI.plan, index == 2)
    ShowFrame(BuffBlessUI.raid, index == 3)
    ShowFrame(BuffBlessUI.credits, index == 4)

    if index == 1 then
        main:SetHeight((BuffBlessUI.part.pageHeight or 424) + 112)
        if BuffBlessUI.positionCast then
            BuffBlessUI.positionCast()
        end
    else
        main:SetHeight(540)
    end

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

main:SetScript("OnShow", function()
    if not BuffBlessUI then
        return
    end
    if activeTab == 1 and BuffBlessUI.updatePart then
        BuffBlessUI.updatePart()
    elseif activeTab == 2 and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
    elseif activeTab == 3 and BuffBlessUI.updateRaid then
        BuffBlessUI.updateRaid()
    end
end)

AddCloseButton(main)
if main.closeButton then
    main.closeButton:SetPoint("TOPRIGHT", -8, -8)
end

local mainTabs = {
    { "Buffear", function() SelectTab(1) end, 96, true },
    { "Mi plan", function() SelectTab(2) end, 96 },
    { "Raid", function() SelectTab(3) end, 78 },
    { "Créditos", function() SelectTab(4) end, 96 },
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

local function NormalizeToken(token)
    token = token or ""
    token = string.lower(token)
    token = string.gsub(token, "^%s+", "")
    token = string.gsub(token, "%s+$", "")
    return token
end

local function ResolveBuff(token)
    if not token then
        return nil
    end
    local needle = string.lower(token)
    for id, data in pairs(BLESSINGS) do
        if string.lower(data.key) == needle or string.lower(data.en) == needle then
            return id
        end
    end
    return nil
end

local function ResolveClass(token)
    if not token then
        return nil
    end
    local needle = string.upper(token)
    if CLASS_SET[needle] then
        return needle
    end
    return nil
end

local function FindPlayer(playerName)
    if not playerName or playerName == "" then
        return nil
    end
    local needle = string.lower(playerName)
    for _, player in ipairs(GetRoster()) do
        local candidate = string.lower(player.name)
        if candidate == needle then
            return player
        end
        local shortName = string.match(candidate, "^([^%-]+)")
        if shortName == needle then
            return player
        end
    end
    return nil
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
    if BuffBlessUI and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
    end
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
    if BuffBlessUI and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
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
    elseif cmd == "missing" then
        SelectTab(3, true)
    elseif cmd == "missingchat" then
        PrintMissing()
    elseif cmd == "clear" then
        BuffBlessDB.assign = {}
        BuffBlessDB.normal = {}
        BroadcastPlan(true)
        if BuffBlessUI then
            if BuffBlessUI.updatePlan then BuffBlessUI.updatePlan() end
            if BuffBlessUI.updatePart then BuffBlessUI.updatePart() end
            if BuffBlessUI.updateRaid then BuffBlessUI.updateRaid() end
        end
        Print("Plan cleared.")
    elseif cmd == "scan" then
        if BuffBlessUI then
            if BuffBlessUI.updatePart then BuffBlessUI.updatePart() end
            if BuffBlessUI.updatePlan then BuffBlessUI.updatePlan() end
            if BuffBlessUI.updateRaid then BuffBlessUI.updateRaid() end
        end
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
                ok and tostring(inRange) or "error",
                tostring(checked),
                okSpell and tostring(spellRange) or "error",
                okVisible and tostring(visible) or "error"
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
        BuffBlessDB = { version = 1, assign = {}, normal = {}, prevMine = {}, syncSeq = oldSeq }
        BroadcastPlan(true)
        if BuffBlessUI then
            if BuffBlessUI.updatePlan then BuffBlessUI.updatePlan() end
            if BuffBlessUI.updatePart then BuffBlessUI.updatePart() end
            if BuffBlessUI.updateRaid then BuffBlessUI.updateRaid() end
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
