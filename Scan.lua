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

local function GetRoster()
    local roster = {}
    local numRaid = GetNumRaidMembers()
    local numParty = GetNumPartyMembers()

    if numRaid > 0 then
        for i = 1, numRaid do
            local name, _, subgroup, level, class, fileName, _, online, isDead = GetRaidRosterInfo(i)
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

-- Shared with the files loaded after this one.
NS.GetRoster = GetRoster
NS.GetScan = GetScan

-- wired-exports-begin
NS.GetRoster = GetRoster
NS.GetScan = GetScan
-- wired-exports-end
