-- Minimal WoW 3.3.5a API mock harness to load BuffBless.lua under real Lua 5.1
-- and exercise the slash-command handler end to end.

local printed = {}
DEFAULT_CHAT_FRAME = {
    AddMessage = function(self, msg)
        printed[#printed + 1] = msg
        print("[CHAT] " .. tostring(msg))
    end,
}

SlashCmdList = {}

-- Generic mock UI frame: any method call that isn't explicitly handled
-- just returns the frame itself, so chained setter calls are harmless no-ops.
local MockFrame = {}
MockFrame.__index = function(t, k)
    return function(self, ...)
        return self
    end
end

ALL_FRAMES = {} -- records every mock frame created, so tests can locate anonymous internal frames
local function NewMockFrame(frameType, name)
    local f = setmetatable({ _scripts = {}, _shown = false }, MockFrame)
    if name then
        _G[name] = f
    end
    ALL_FRAMES[#ALL_FRAMES + 1] = { frame = f, frameType = frameType, name = name }
    return f
end

-- Explicit overrides needed because the addon relies on their actual return values.
local frameOverrides
frameOverrides = {
    CreateFrame = function(self, ...)
        return NewMockFrame(...)
    end,
    CreateFontString = function(self, ...)
        return NewMockFrame(...)
    end,
    CreateTexture = function(self, ...)
        return NewMockFrame(...)
    end,
    IsShown = function(self) return self._shown == true end,
    Show = function(self) self._shown = true; return self end,
    Hide = function(self) self._shown = false; return self end,
    GetFrameLevel = function(self) return 1 end,
    SetScript = function(self, event, fn)
        self._scripts = self._scripts or {}
        self._scripts[event] = fn
        return self
    end,
    GetScript = function(self, event)
        return self._scripts and self._scripts[event]
    end,
}
for k, v in pairs(frameOverrides) do
    MockFrame[k] = v
end
-- route explicit overrides through __index too, since __index is a function not a table
local baseIndex = MockFrame.__index
MockFrame.__index = function(t, k)
    if frameOverrides[k] then
        return frameOverrides[k]
    end
    return baseIndex(t, k)
end

CreateFrame = function(...)
    return NewMockFrame(...)
end

-- Roster / unit API
GetNumRaidMembers = function() return 0 end
GetNumPartyMembers = function() return 0 end
UnitName = function(unit) return "TestPlayer" end
GetRealmName = function() return "TestRealm" end
UnitClass = function(unit) return "Warrior", "WARRIOR" end
UnitIsConnected = function(unit) return true end
UnitIsDeadOrGhost = function(unit) return false end
GetRaidRosterInfo = function(i) return nil end

-- Spell / item API
GetSpellInfo = function(spellID)
    local names = {
        [19742] = "Blessing of Wisdom", [25894] = "Greater Blessing of Wisdom",
        [19740] = "Blessing of Might", [25782] = "Greater Blessing of Might",
        [20217] = "Blessing of Kings", [25898] = "Greater Blessing of Kings",
        [20911] = "Blessing of Sanctuary", [25899] = "Greater Blessing of Sanctuary",
    }
    local name = names[spellID]
    if not name then return nil end
    return name, nil, "Interface\\Icons\\Spell_Holy_Test"
end
GetItemCount = function(itemID) return 0 end
IsSpellInRange = function(...) return nil end
UnitInRange = function(...) return nil end
UnitIsVisible = function(...) return true end

-- Controllable: tests flip these to simulate time passing and buffs appearing/falling off.
MOCK_TIME = 0
MOCK_PLAYER_HAS_KINGS = false
UnitBuff = function(unit, index)
    if unit == "player" and index == 1 and MOCK_PLAYER_HAS_KINGS then
        return "Blessing of Kings", nil, "Interface\\Icons\\Spell_Holy_Test", 1, nil, 600, MOCK_TIME + 600, "player"
    end
    return nil
end

-- Comms / misc
RegisterAddonMessagePrefix = function(...) end
SendAddonMessage = function(...) end
GetTime = function() return MOCK_TIME end
InCombatLockdown = function() return false end

-- Globals referenced but not relevant to slash-command logic
BINDING_HEADER_BUFFBLESS = nil

-- Needed so the addon's `if Minimap then ... end` minimap-button setup actually runs.
Minimap = NewMockFrame("Frame")

----------------------------------------------------------------------
-- Load the real addon file
----------------------------------------------------------------------
local chunk, err = loadfile("BuffBless.lua")
if not chunk then
    print("LOAD FAILED: " .. tostring(err))
    os.exit(1)
end

local ok, runErr = pcall(chunk)
if not ok then
    print("RUNTIME ERROR WHILE LOADING FILE: " .. tostring(runErr))
    os.exit(1)
end

print("=== File loaded successfully, BuffBlessLoaded = " .. tostring(BuffBlessLoaded) .. " ===")

local handler = SlashCmdList["BUFFBLESS"]
if not handler then
    print("FAIL: SlashCmdList[\"BUFFBLESS\"] was not registered")
    os.exit(1)
end

----------------------------------------------------------------------
-- Exercise the previously-broken commands
----------------------------------------------------------------------
local tests = {
    "",                              -- toggle open/close
    "help",
    "assign kings paladin",
    "assign PALADIN Kings",          -- reversed order, mixed case
    "assign bogus warrior",          -- invalid buff
    "assign kings bogus",            -- invalid class
    "normal kings TestPlayer",
    "normal kings NoSuchPlayer",     -- player not found
    "clear",
    "dump",
    "unknownsubcommand",
}

local anyError = false
for _, input in ipairs(tests) do
    printed = {}
    print("\n--- /buffbless " .. input .. " ---")
    local callOk, callErr = pcall(handler, input)
    if not callOk then
        anyError = true
        print("ERROR running '" .. input .. "': " .. tostring(callErr))
    end
end

print("\n=== BuffBlessDB.assign after tests ===")
for class, id in pairs(BuffBlessDB.assign) do
    print(class .. " = " .. tostring(id))
end

print("\n=== BuffBlessDB.normal after tests ===")
for name, id in pairs(BuffBlessDB.normal) do
    print(name .. " = " .. tostring(id))
end

if anyError then
    print("\nRESULT (slash commands): FAIL (one or more commands raised a Lua error)")
else
    print("\nRESULT (slash commands): PASS (all commands executed without raising a Lua error)")
end

----------------------------------------------------------------------
-- BuffBlessLastSeen pruning (memory-leak fix): entries must survive
-- while fresh, and must eventually be reclaimed once stale.
----------------------------------------------------------------------
print("\n=== BuffBlessLastSeen pruning ===")
local KINGS_ID = 3 -- BLESSINGS[3].key == "KINGS"
local lastSeenFail = false

-- Baseline time chosen well past whatever the earlier "clear"/"scan" calls already
-- cached (GetScan has a 1s cache window keyed on GetTime()), so this is a real fresh scan.
local T0 = 1000
MOCK_TIME = T0
MOCK_PLAYER_HAS_KINGS = true
pcall(handler, "scan")
local entry = BuffBlessLastSeen["TestPlayer:" .. KINGS_ID]
if entry then
    print("t=" .. T0 .. ", buffed: entry recorded (at=" .. tostring(entry.at) .. ") -- OK")
else
    lastSeenFail = true
    print("FAIL: expected BuffBlessLastSeen entry after a scan while buffed, got none")
end

MOCK_TIME = T0 + 10
MOCK_PLAYER_HAS_KINGS = false -- buff fell off; ScanUnitBuffs stops writing this key
pcall(handler, "scan")
entry = BuffBlessLastSeen["TestPlayer:" .. KINGS_ID]
if entry then
    print("t=" .. MOCK_TIME .. ", buff gone: entry still present (within TTL) -- OK")
else
    lastSeenFail = true
    print("FAIL: entry was pruned too early (at t=" .. MOCK_TIME .. ", well inside the TTL window)")
end

MOCK_TIME = T0 + 10000 -- past LAST_SEEN_TTL (7200s) since the entry's last write at T0
pcall(handler, "scan")
entry = BuffBlessLastSeen["TestPlayer:" .. KINGS_ID]
if not entry then
    print("t=" .. MOCK_TIME .. ", past TTL: entry pruned -- OK")
else
    lastSeenFail = true
    print("FAIL: stale entry was not pruned after exceeding LAST_SEEN_TTL")
end

if lastSeenFail then
    print("\nRESULT (lastSeen pruning): FAIL")
    anyError = true
else
    print("\nRESULT (lastSeen pruning): PASS")
end

----------------------------------------------------------------------
-- AfterFrame shared-slot bug: two independent "run next frame" requests
-- queued in the same tick must BOTH run, not just the last one queued.
----------------------------------------------------------------------
print("\n=== AfterFrame queueing (two concurrent deferred callbacks) ===")
local afterFrameFail = false

if not BuffBlessHud or not BuffBlessHud.button or not BuffBlessHud.button._scripts.OnDragStop then
    afterFrameFail = true
    print("FAIL: could not find BuffBlessHud.button OnDragStop handler")
end
if not BuffBlessMinimapButton or not BuffBlessMinimapButton._scripts.OnDragStop then
    afterFrameFail = true
    print("FAIL: could not find BuffBlessMinimapButton OnDragStop handler")
end

if not afterFrameFail then
    local framesBefore = #ALL_FRAMES

    -- Simulate: hud drag ends, then (same tick) minimap button drag ends too.
    BuffBlessHud.button._scripts.OnDragStop()
    BuffBlessMinimapButton.justMoved = true -- OnDragStart's OnUpdate would have set this while dragging
    BuffBlessMinimapButton._scripts.OnDragStop(BuffBlessMinimapButton)

    if BuffBlessHud.justMoved ~= true or BuffBlessMinimapButton.justMoved ~= true then
        afterFrameFail = true
        print("FAIL: justMoved flags should still be true before the deferred frame runs")
    else
        print("before deferred tick: both justMoved flags still true -- OK")
    end

    -- Locate the lazily-created internal "run next frame" frame among the new ones.
    local afterFrameMock = nil
    for i = framesBefore + 1, #ALL_FRAMES do
        local entry = ALL_FRAMES[i]
        if entry.frameType == "Frame" and entry.name == nil and entry.frame._scripts.OnUpdate then
            afterFrameMock = entry.frame
        end
    end

    if not afterFrameMock then
        afterFrameFail = true
        print("FAIL: could not locate AfterFrame's internal frame")
    else
        afterFrameMock._scripts.OnUpdate(afterFrameMock) -- simulate the next frame tick

        if BuffBlessHud.justMoved == false and BuffBlessMinimapButton.justMoved == false then
            print("after deferred tick: both justMoved flags reset to false -- OK (both callbacks ran)")
        else
            afterFrameFail = true
            print(string.format(
                "FAIL: expected both callbacks to run; hud.justMoved=%s minimap.justMoved=%s",
                tostring(BuffBlessHud.justMoved), tostring(BuffBlessMinimapButton.justMoved)
            ))
        end
    end
end

if afterFrameFail then
    print("\nRESULT (AfterFrame queueing): FAIL")
    anyError = true
else
    print("\nRESULT (AfterFrame queueing): PASS")
end

if anyError then
    print("\n=== OVERALL: FAIL ===")
    os.exit(1)
else
    print("\n=== OVERALL: PASS ===")
end
