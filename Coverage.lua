-- Coverage: who is missing which blessing, and why.
local NS = BuffBless
-- Shared names exported by the files loaded before this one.
local BLESSINGS = NS.BLESSINGS
local EnsureDB = NS.EnsureDB
local GetScan = NS.GetScan
local Print = NS.Print

local REASON_ORDER = { dead = 1, offline = 2, range = 3, expired = 4, lost = 5, never = 6, notgroup = 7 }

local function IsOutOfRange(player, id)
    local buff = BLESSINGS and BLESSINGS[id]

    if buff and IsSpellInRange then
        local spellNames = { buff.greaterName, buff.normalName }
        for _, spellName in ipairs(spellNames) do
            if spellName then
                local ok, inRange = pcall(IsSpellInRange, spellName, player.unit)
                if ok and inRange == 0 then
                    return true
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

-- Shared with the files loaded after this one.
NS.BuildMissing = BuildMissing
NS.IsOutOfRange = IsOutOfRange
NS.PrintMissing = PrintMissing

-- wired-exports-begin
NS.BuildMissing = BuildMissing
NS.IsOutOfRange = IsOutOfRange
NS.PrintMissing = PrintMissing
-- wired-exports-end
