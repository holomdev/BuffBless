-- Scan: group roster, buff scanning (with caching and pruning).
local NS = BuffBless
-- Shared names exported by the files loaded before this one.
local BLESSINGS = NS.BLESSINGS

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

-- The roster is cached and rebuilt only when a roster event says it changed
-- (this includes a member going offline/online), when the member counts differ,
-- or every ROSTER_MAX_AGE seconds as a safety net for events that never came.
-- No UNIT_HEALTH listening: it fires constantly in combat and nothing here
-- needs to know who is dead.
local ROSTER_MAX_AGE = 5
local rosterCache, rosterNumRaid, rosterNumParty, rosterAt
local rosterDirty = true

local function BuildRoster(numRaid, numParty)
    local roster = {}

    if numRaid > 0 then
        for i = 1, numRaid do
            local name, _, subgroup, level, class, fileName, _, online = GetRaidRosterInfo(i)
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

local function GetRoster()
    local numRaid, numParty = GetNumRaidMembers(), GetNumPartyMembers()
    local now = GetTime()
    if rosterDirty or not rosterCache or numRaid ~= rosterNumRaid or numParty ~= rosterNumParty
        or (now - rosterAt) >= ROSTER_MAX_AGE then
        rosterCache = BuildRoster(numRaid, numParty)
        rosterNumRaid, rosterNumParty, rosterAt = numRaid, numParty, now
        rosterDirty = false
    end
    return rosterCache
end

local function InvalidateRoster()
    rosterDirty = true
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
    if not BuffBlessCharDB then
        return -- saved variables aren't loaded yet (HUD timers can fire before ADDON_LOADED)
    end
    local now = GetTime()
    for name in pairs(BuffBlessCharDB.normal) do
        local seenAt = BuffBlessCharDB.normalLastSeen[name]
        if not seenAt then
            -- first time we've tracked this entry (new, or pre-existing from an
            -- older save) -- stamp it as seen now rather than discarding it.
            BuffBlessCharDB.normalLastSeen[name] = now
        elseif (now - seenAt) > NORMAL_TTL then
            BuffBlessCharDB.normal[name] = nil
            BuffBlessCharDB.normalLastSeen[name] = nil
        end
    end
    for name in pairs(BuffBlessCharDB.normalLastSeen) do
        if not BuffBlessCharDB.normal[name] then
            BuffBlessCharDB.normalLastSeen[name] = nil
        end
    end
end

local function ScanUnitBuffs(unit)
    local result = {}
    local playerName = UnitName(unit)

    for i = 1, 40 do
        local name, _, icon, _, _, duration, expirationTime, unitCaster = UnitBuff(unit, i)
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

-- Dirty scanning: UNIT_AURA tells us which player's buffs changed, so only
-- those players are rescanned. A full scan still runs every FULL_SCAN_INTERVAL
-- seconds (and on roster changes) as a safety net for anything an event missed.
local FULL_SCAN_INTERVAL = 10
local dirty = {}        -- [unit token or player name] = true
local needFullScan = true

local function MarkAuraChanged(unit)
    if type(unit) ~= "string" then return end
    if unit == "player" or unit:find("^party%d+$") or unit:find("^raid%d+$") then
        dirty[unit] = true
        local name = UnitName(unit)
        if name then
            dirty[name] = true
        end
    end
end

local scanEvents = CreateFrame("Frame")
scanEvents:RegisterEvent("UNIT_AURA")
scanEvents:RegisterEvent("RAID_ROSTER_UPDATE")
scanEvents:RegisterEvent("PARTY_MEMBERS_CHANGED")
scanEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
scanEvents:RegisterEvent("PARTY_MEMBER_DISABLE") -- a party member went offline
scanEvents:RegisterEvent("PARTY_MEMBER_ENABLE")  -- ...and came back
scanEvents:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" then
        MarkAuraChanged(unit)
    elseif event == "PARTY_MEMBER_DISABLE" or event == "PARTY_MEMBER_ENABLE" then
        rosterDirty = true -- only the offline flag changed: no buff rescan needed
    else
        rosterDirty = true
        needFullScan = true
    end
end)

-- Combat log: exact moments a tracked blessing is applied or removed. This only
-- adds detail (when it was lost); who has what still comes from the buff scan,
-- since the combat log only reaches players near us.
local TRACKED_SUBEVENTS = { SPELL_AURA_APPLIED = true, SPELL_AURA_REFRESH = true, SPELL_AURA_REMOVED = true }

local combatEvents = CreateFrame("Frame")
combatEvents:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
-- 3.3.5a args: timestamp, subevent, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, spellID, spellName
combatEvents:SetScript("OnEvent", function(_, _, _, subevent, _, _, _, _, destName, _, _, spellName)
    if not TRACKED_SUBEVENTS[subevent] then
        return
    end
    local info = BuffBlessSpellNameToBuff[spellName]
    if not info or not destName then
        return
    end

    local seen = BuffBlessLastSeen[destName .. ":" .. info.id]
    if seen then
        seen.removedAt = (subevent == "SPELL_AURA_REMOVED") and GetTime() or nil
    end
    dirty[destName] = true
end)

local function GetScan(force)
    local now = GetTime()
    local prev = BuffBlessScanCache
    if not force and prev and prev.at and (now - prev.at) < 1 then
        return prev
    end

    PruneLastSeen()
    PruneNormal()

    local full = force or needFullScan or not prev or not prev.fullAt
        or (now - prev.fullAt) >= FULL_SCAN_INTERVAL

    if full then
        rosterDirty = true
    end
    local roster = GetRoster()
    local byName = {}
    for _, player in ipairs(roster) do
        local buffs = not full and prev.byName[player.name]
        if not buffs or dirty[player.unit] or dirty[player.name] then
            buffs = ScanUnitBuffs(player.unit)
        end
        byName[player.name] = buffs
        if BuffBlessCharDB and BuffBlessCharDB.normal[player.name] then
            BuffBlessCharDB.normalLastSeen[player.name] = now
        end
    end
    dirty = {}
    needFullScan = false

    BuffBlessScanCache = {
        at = now,
        fullAt = full and now or prev.fullAt,
        roster = roster,
        byName = byName,
    }
    return BuffBlessScanCache
end

-- Shared with the files loaded after this one.
NS.GetRoster = GetRoster
NS.GetScan = GetScan
NS.InvalidateRoster = InvalidateRoster

-- wired-exports-begin
NS.GetRoster = GetRoster
NS.GetScan = GetScan
NS.InvalidateRoster = InvalidateRoster
-- wired-exports-end
