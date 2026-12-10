-- Sync: share the paladin plan with other BuffBless users over addon messages.
local NS = BuffBless
-- Shared names exported by the files loaded before this one.
local BLESSINGS = NS.BLESSINGS
local CLASS_ORDER = NS.CLASS_ORDER
local CLASS_SET = NS.CLASS_SET
local EnsureDB = NS.EnsureDB
local GetRoster = NS.GetRoster

-- Cross-paladin sync cache: rebuilt entirely from live CHAT_MSG_ADDON traffic
-- each session, so it's deliberately NOT part of BuffBlessCharDB/SavedVariables.
-- Persisting it previously meant "updated" (a GetTime() timestamp, which
-- resets near zero every session) could end up larger than the new session's
-- current time, making PruneOthers' age check go negative and never expire it.
BuffBlessOthers = {}

local SYNC_PREFIX = "BuffBless"
BuffBlessLastBroadcast = 0

if RegisterAddonMessagePrefix then
    pcall(RegisterAddonMessagePrefix, SYNC_PREFIX)
end

local function BroadcastPlan(force)
    EnsureDB()

    local channel
    if UnitInBattleground and UnitInBattleground("player") then
        channel = "BATTLEGROUND" -- in a BG, RAID addon messages aren't delivered
    elseif GetNumRaidMembers() > 0 then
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
        local id = BuffBlessCharDB.assign[class]
        if id then
            parts[#parts + 1] = class .. "=" .. id
        end
    end

    local normalCount = 0
    for _ in pairs(BuffBlessCharDB.normal or {}) do
        normalCount = normalCount + 1
    end

    BuffBlessCharDB.syncSeq = (BuffBlessCharDB.syncSeq or 0) + 1
    local message = string.format("v1;%d;%s;%d", BuffBlessCharDB.syncSeq, table.concat(parts, ","), normalCount)
    pcall(SendAddonMessage, SYNC_PREFIX, message, channel)
end

local function PruneOthers()
    local now = GetTime()
    for name, data in pairs(BuffBlessOthers) do
        if not data.updated or (now - data.updated) > 180 then
            BuffBlessOthers[name] = nil
        end
    end
end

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

    -- The trailing ";<normalCount>" is still sent so older clients (which
    -- require it) keep accepting our messages, but nothing reads it, so it's
    -- optional here and not stored.
    local version, seq, assignText = string.match(message or "", "^(v%d+);(%d+);([^;]*);?%d*$")
    if version ~= "v1" then
        return
    end

    seq = tonumber(seq)
    if not seq then
        return
    end

    PruneOthers()

    -- A live sender refreshes at least every 30s (heartbeat), so a lower seq
    -- arriving after the stored entry has gone quiet means the sender
    -- restarted (e.g. reinstalled, so syncSeq began again from 1) -- accept it
    -- instead of ignoring them until the old entry expires.
    local existing = BuffBlessOthers[sender]
    if existing and existing.seq and seq <= existing.seq
        and (GetTime() - (existing.updated or 0)) < 35 then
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

    BuffBlessOthers[sender] = {
        seq = seq,
        assign = assign,
        updated = GetTime(),
        version = version,
    }
end


BuffBlessSyncEvents = CreateFrame("Frame")
BuffBlessSyncEvents:RegisterEvent("CHAT_MSG_ADDON")
BuffBlessSyncEvents:RegisterEvent("RAID_ROSTER_UPDATE")
BuffBlessSyncEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
BuffBlessSyncEvents:SetScript("OnEvent", function(_, event, arg1, arg2, _, arg4)
    if event == "CHAT_MSG_ADDON" then
        if arg1 == SYNC_PREFIX then
            HandleSyncMessage(arg2, arg4)
        end
    else
        -- Don't rely on Scan.lua's own handler having run first.
        NS.InvalidateRoster()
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

-- Shared with the files loaded after this one.
NS.BroadcastPlan = BroadcastPlan
NS.PruneOthers = PruneOthers

-- wired-exports-begin
NS.BroadcastPlan = BroadcastPlan
NS.PruneOthers = PruneOthers
-- wired-exports-end
