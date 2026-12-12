-- Minimal WoW 3.3.5a API mock harness to load BuffBless.lua under real Lua 5.1
-- and exercise the slash-command handler end to end.

local printed = {}
DEFAULT_CHAT_FRAME = {
    AddMessage = function(self, msg)
        printed[#printed + 1] = msg
        if STRING_LOG then STRING_LOG[#STRING_LOG + 1] = "C: " .. tostring(msg) end
        print("[CHAT] " .. tostring(msg))
    end,
}

SlashCmdList = {}
REPORTED_ERRORS = {}
geterrorhandler = function()
    return function(err) REPORTED_ERRORS[#REPORTED_ERRORS + 1] = tostring(err) end
end
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
UISpecialFrames = {}
tinsert = table.insert
GetLocale = GetLocale or function() return MOCK_LOCALE or "enUS" end
GetAddOnMetadata = function(name, field)
    if name == "BuffBless" and field == "Version" then
        return "9.9.9-test"
    end
    return nil
end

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
    local f = setmetatable({ _scripts = {}, _shown = false, _events = {}, _attrs = {}, _clearCount = 0 }, MockFrame)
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
    SetPoint = function(self, ...)
        self._point = { ... }
        return self
    end,
    GetPoint = function(self)
        local p = rawget(self, "_point")
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end,
    SetBackdrop = function(self, bd) self._backdrop = bd; return self end,
    SetBackdropColor = function(self, ...) self._bdColor = { ... }; return self end,
    SetBackdropBorderColor = function(self, ...) self._bdBorder = { ... }; return self end,
    SetTexture = function(self, tex) self._texture = tex; return self end,
    SetWidth = function(self, w) self._w = w; return self end,
    SetTexCoord = function(self, ...) self._texCoord = { ... }; return self end,
    SetTextColor = function(self, ...) self._textColor = { ... }; return self end,
    SetAlpha = function(self, a) self._alpha = a; return self end,
    GetLeft = function() return 0 end,
    GetRight = function() return 200 end,
    GetTop = function() return 300 end,
    GetBottom = function() return 100 end,
    GetWidth = function() return 150 end,
    SetText = function(self, text)
        self._text = text
        if STRING_LOG then STRING_LOG[#STRING_LOG + 1] = "T: " .. tostring(text) end
        return self
    end,
    GetText = function(self) return self._text end,
    RegisterEvent = function(self, event)
        self._events = self._events or {}
        self._events[event] = true
        return self
    end,
    ClearAllPoints = function(self)
        self._clearCount = (self._clearCount or 0) + 1
        return self
    end,
    SetAttribute = function(self, key, value)
        self._attrs[key] = value
        return self
    end,
    GetAttribute = function(self, key)
        return self._attrs[key]
    end,
    SetScript = function(self, event, fn)
        self._scripts = self._scripts or {}
        self._scripts[event] = fn
        return self
    end,
    HookScript = function(self, event, fn)
        local hooks = rawget(self, "_hooks")
        if not hooks then hooks = {}; rawset(self, "_hooks", hooks) end
        hooks[event] = hooks[event] or {}
        table.insert(hooks[event], fn)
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
MOCK_RAID_SIZE = 0 -- tests can bump this (up to 40) to exercise large-raid code paths
GetNumRaidMembers = function() return MOCK_RAID_SIZE end
GetNumPartyMembers = function() return 0 end
UnitName = function(unit) return "TestPlayer" end
GetRealmName = function() return "TestRealm" end
MOCK_PLAYER_CLASS_TOKEN = "WARRIOR" -- tests can flip this (e.g. to "PALADIN") to reach paladin-only code paths
UnitClass = function(unit) return MOCK_PLAYER_CLASS_TOKEN, MOCK_PLAYER_CLASS_TOKEN end
UnitIsConnected = function(unit) return true end
UnitIsDeadOrGhost = function(unit) return false end
GetRaidRosterInfo = function(i)
    if i > MOCK_RAID_SIZE then
        return nil
    end
    local name = "Raider" .. i
    local class = (MOCK_RAID_CLASS_OVERRIDE and MOCK_RAID_CLASS_OVERRIDE[i]) or ((i <= (MOCK_RAID_PALADINS or 0)) and "PALADIN" or "WARRIOR")
    return name, nil, 1, 80, class, class, nil, true, false
end

-- Spell / item API
GET_SPELL_INFO_CALLS = 0
GetSpellInfo = function(spellID)
    GET_SPELL_INFO_CALLS = GET_SPELL_INFO_CALLS + 1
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
GET_ITEM_COUNT_CALLS = 0
GetItemCount = function(itemID)
    GET_ITEM_COUNT_CALLS = GET_ITEM_COUNT_CALLS + 1
    return 0
end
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
SENT_MESSAGES = {}
MOCK_IN_BATTLEGROUND = false
SendAddonMessage = function(prefix, message, channel)
    SENT_MESSAGES[#SENT_MESSAGES + 1] = { prefix = prefix, message = message, channel = channel }
end
UnitInBattleground = function() return MOCK_IN_BATTLEGROUND and 1 or nil end
GetTime = function() return MOCK_TIME end
InCombatLockdown = function() return false end

-- Globals referenced but not relevant to slash-command logic
BINDING_HEADER_BUFFBLESS = nil

-- Needed so the addon's `if Minimap then ... end` minimap-button setup actually runs.
Minimap = NewMockFrame("Frame")

----------------------------------------------------------------------
-- Load the real addon files, in the order BuffBless.toc lists them (the
-- same order the client uses; each file gets the addon name as `...`).
----------------------------------------------------------------------
local function loadAddon(afterFile)
    local toc = assert(io.open("BuffBless.toc", "rb"))
    local text = toc:read("*a")
    toc:close()
    for line in text:gmatch("[^\r\n]+") do
        if not line:find("^##") and line:find("%.lua$") then
            local chunk, err = loadfile(line)
            if not chunk then
                return false, "LOAD FAILED: " .. tostring(err)
            end
            local ok, runErr = pcall(chunk, "BuffBless")
            if not ok then
                return false, "RUNTIME ERROR WHILE LOADING " .. line .. ": " .. tostring(runErr)
            end
            if afterFile and afterFile[line] then
                afterFile[line]() -- test hook, e.g. to sabotage a page builder
            end
        end
    end
    return true
end

local ok, runErr = loadAddon()
if not ok then
    print(runErr)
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
    "clear confirm",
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

print("\n=== BuffBlessCharDB.assign after tests ===")
for class, id in pairs(BuffBlessCharDB.assign) do
    print(class .. " = " .. tostring(id))
end

print("\n=== BuffBlessCharDB.normal after tests ===")
for name, id in pairs(BuffBlessCharDB.normal) do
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

----------------------------------------------------------------------
-- IsOutOfRange / GetItemCount redundant-call fixes (#4, #5): neither
-- should hit the real API more than once per relevant code path.
----------------------------------------------------------------------
print("\n=== IsOutOfRange / GetItemCount call counts ===")
local perfFail = false

MOCK_TIME = 50000
MOCK_PLAYER_HAS_KINGS = false
pcall(handler, "assign kings warrior") -- our mock roster player is a WARRIOR

printed = {}
local spellInfoCallsBefore = GET_SPELL_INFO_CALLS
pcall(handler, "missingchat") -- BuildMissing -> MissingReason -> IsOutOfRange
local spellInfoCallsAfter = GET_SPELL_INFO_CALLS

local sawMissingPlayer = false
for _, line in ipairs(printed) do
    if string.find(line, "TestPlayer") then
        sawMissingPlayer = true
    end
end

if not sawMissingPlayer then
    perfFail = true
    print("FAIL: test setup didn't actually exercise MissingReason/IsOutOfRange (no missing entry for TestPlayer)")
elseif spellInfoCallsAfter == spellInfoCallsBefore then
    print("IsOutOfRange made 0 GetSpellInfo calls (uses BLESSINGS[id].greaterName/.normalName cached at load) -- OK")
else
    perfFail = true
    print(string.format(
        "FAIL: IsOutOfRange should not call GetSpellInfo at all; saw %d call(s)",
        spellInfoCallsAfter - spellInfoCallsBefore
    ))
end

-- #5: UpdatePart used to call GetItemCount(21177) twice per update (once for the
-- symbol counter, once more inside the paladin cast-resolution branch). Reaching
-- that second branch requires the player to actually be a castable paladin, so
-- reconfigure the mock roster player accordingly.
MOCK_PLAYER_CLASS_TOKEN = "PALADIN"
MOCK_TIME = 999999 -- force a fresh (non-cached) scan under the new class
pcall(handler, "assign kings paladin")

if not BuffBlessMainFrame._shown then
    pcall(handler, "") -- make sure the window (and tab 1 / part) is shown
end

local itemCountCallsBefore = GET_ITEM_COUNT_CALLS
if BuffBlessUI and BuffBlessUI.updatePart then
    pcall(BuffBlessUI.updatePart)
end
local itemCountCallsAfter = GET_ITEM_COUNT_CALLS
local itemCountDelta = itemCountCallsAfter - itemCountCallsBefore

if itemCountDelta == 0 then
    perfFail = true
    print("FAIL: test setup didn't actually reach the paladin cast-resolution branch (0 GetItemCount calls)")
elseif itemCountDelta == 1 then
    print("UpdatePart made 1 GetItemCount call for this pass (was 2 before the fix) -- OK")
else
    perfFail = true
    print("FAIL: expected exactly 1 GetItemCount call per UpdatePart pass, saw " .. itemCountDelta)
end

if perfFail then
    print("\nRESULT (IsOutOfRange/GetItemCount perf): FAIL")
    anyError = true
else
    print("\nRESULT (IsOutOfRange/GetItemCount perf): PASS")
end

----------------------------------------------------------------------
-- #7: BuffBlessCharDB.mine was removed as a duplicate of BuffBlessCharDB.assign.
-- Confirm the plan-cell click path writes only .assign, and that .mine
-- never comes back (e.g. via EnsureDB on a fresh load).
----------------------------------------------------------------------
print("\n=== BuffBlessCharDB.mine/.assign consolidation ===")
local mineFail = false

if BuffBlessCharDB.mine ~= nil then
    mineFail = true
    print("FAIL: BuffBlessCharDB.mine should no longer exist, found: " .. tostring(BuffBlessCharDB.mine))
else
    print("BuffBlessCharDB.mine is nil -- OK")
end

local paladinRow = BuffBlessUI and BuffBlessUI.plan and BuffBlessUI.plan.rows and BuffBlessUI.plan.rows.PALADIN
local kingsCell = paladinRow and paladinRow.cells and paladinRow.cells[KINGS_ID]
if not kingsCell or not kingsCell._scripts.OnClick then
    mineFail = true
    print("FAIL: could not find the Paladin/Kings plan cell to click-test")
else
    -- "assign kings paladin" above already set BuffBlessCharDB.assign.PALADIN = KINGS_ID.
    -- Clicking the same cell again should toggle it off (and only touch .assign).
    kingsCell._scripts.OnClick()
    if BuffBlessCharDB.assign.PALADIN ~= nil then
        mineFail = true
        print("FAIL: expected clicking the already-selected cell to clear the assignment, got " .. tostring(BuffBlessCharDB.assign.PALADIN))
    elseif BuffBlessCharDB.mine ~= nil then
        mineFail = true
        print("FAIL: plan-cell click resurrected BuffBlessCharDB.mine")
    else
        print("plan-cell click toggled BuffBlessCharDB.assign.PALADIN off, .mine still absent -- OK")
    end

    kingsCell._scripts.OnClick() -- click again: re-select it
    if BuffBlessCharDB.assign.PALADIN == KINGS_ID and BuffBlessCharDB.mine == nil then
        print("plan-cell click toggled BuffBlessCharDB.assign.PALADIN back on, .mine still absent -- OK")
    else
        mineFail = true
        print("FAIL: re-clicking the cell didn't restore the assignment correctly")
    end
end

if mineFail then
    print("\nRESULT (mine/assign consolidation): FAIL")
    anyError = true
else
    print("\nRESULT (mine/assign consolidation): PASS")
end

----------------------------------------------------------------------
-- #8: ADDON_VERSION must come from the .toc via GetAddOnMetadata, not
-- a hand-maintained literal that can drift out of sync.
-- #9: GROUP_ROSTER_UPDATE (doesn't exist in 3.3.5a) must not be registered.
----------------------------------------------------------------------
print("\n=== Version metadata / dead event registration ===")
local miscFail = false

local sawMockVersion = false
for _, entry in ipairs(ALL_FRAMES) do
    if type(entry.frame._text) == "string" and string.find(entry.frame._text, "9.9.9-test", 1, true) then
        sawMockVersion = true
    end
end
if sawMockVersion then
    print("ADDON_VERSION reflects GetAddOnMetadata(\"BuffBless\", \"Version\") -- OK")
else
    miscFail = true
    print("FAIL: no displayed text reflects the mocked GetAddOnMetadata version; ADDON_VERSION may still be a hardcoded literal")
end

if BuffBlessSyncEvents and BuffBlessSyncEvents._events then
    if BuffBlessSyncEvents._events["GROUP_ROSTER_UPDATE"] then
        miscFail = true
        print("FAIL: GROUP_ROSTER_UPDATE is still registered (doesn't exist in 3.3.5a)")
    elseif BuffBlessSyncEvents._events["RAID_ROSTER_UPDATE"] then
        print("GROUP_ROSTER_UPDATE not registered, RAID_ROSTER_UPDATE still is -- OK")
    else
        miscFail = true
        print("FAIL: RAID_ROSTER_UPDATE isn't registered either; event setup looks broken")
    end
else
    miscFail = true
    print("FAIL: could not inspect BuffBlessSyncEvents registered events")
end

if miscFail then
    print("\nRESULT (version metadata / dead event): FAIL")
    anyError = true
else
    print("\nRESULT (version metadata / dead event): PASS")
end

----------------------------------------------------------------------
-- #2: the secure cast button's spell/unit attributes must stay fresh
-- even while the main window is closed, since the keybinding fires
-- regardless of visibility.
----------------------------------------------------------------------
print("\n=== Cast attributes refresh while window closed (#2) ===")
local castAttrFail = false

MOCK_PLAYER_CLASS_TOKEN = "PALADIN"
MOCK_PLAYER_HAS_KINGS = false
MOCK_TIME = 2000000
pcall(handler, "assign kings paladin")

if BuffBlessMainFrame._shown then
    pcall(handler, "") -- close the window
end

if BuffBlessMainFrame._shown then
    castAttrFail = true
    print("FAIL: test setup couldn't get the main window into a closed state")
else
    BuffBlessPartCast._attrs.spell = nil
    BuffBlessPartCast._attrs.unit = nil

    if not BuffBlessUI.refreshCastAttributes then
        castAttrFail = true
        print("FAIL: BuffBlessUI.refreshCastAttributes is not exposed")
    else
        BuffBlessUI.refreshCastAttributes()
        if BuffBlessPartCast._attrs.spell == "Blessing of Kings" and BuffBlessPartCast._attrs.unit == "player" then
            print("cast attributes refreshed correctly while the window was closed -- OK")
        else
            castAttrFail = true
            print(string.format(
                "FAIL: expected spell=Blessing of Kings unit=player while closed, got spell=%s unit=%s",
                tostring(BuffBlessPartCast._attrs.spell), tostring(BuffBlessPartCast._attrs.unit)
            ))
        end
    end
end

if castAttrFail then
    print("\nRESULT (cast attributes while closed): FAIL")
    anyError = true
else
    print("\nRESULT (cast attributes while closed): PASS")
end

----------------------------------------------------------------------
-- #4: a player who only has the MINOR version of an assigned (greater)
-- blessing must still show up as missing in BuildMissing/PrintMissing,
-- matching what BuildPartTasks already considered "still needs it".
----------------------------------------------------------------------
print("\n=== BuildMissing minor-vs-greater coverage (#4) ===")
local minorCoverageFail = false

MOCK_PLAYER_CLASS_TOKEN = "WARRIOR"
MOCK_PLAYER_HAS_KINGS = true -- the mock UnitBuff reports the MINOR "Blessing of Kings", not the greater
MOCK_TIME = 2000100
pcall(handler, "assign kings warrior")

printed = {}
pcall(handler, "missingchat")

local sawMinorAsMissing = false
for _, line in ipairs(printed) do
    if string.find(line, "TestPlayer") then
        sawMinorAsMissing = true
    end
end

if sawMinorAsMissing then
    print("player with only the minor blessing still counted as missing the greater -- OK")
else
    minorCoverageFail = true
    print("FAIL: a player with only the minor blessing was treated as covered (tabs disagree)")
end

if minorCoverageFail then
    print("\nRESULT (minor-vs-greater coverage): FAIL")
    anyError = true
else
    print("\nRESULT (minor-vs-greater coverage): PASS")
end

----------------------------------------------------------------------
-- #3: "Usar último plan" must restore the plan from BEFORE the whole
-- editing session (captured once on plan:OnShow), not get clobbered by
-- every subsequent "A todas" click.
----------------------------------------------------------------------
print("\n=== \"Usar ultimo plan\" undo (#3) ===")
local undoFail = false

local WISDOM_ID, MIGHT_ID = 1, 2
BuffBlessCharDB.assign = { WARRIOR = WISDOM_ID } -- the "original" plan before this session
BuffBlessUI.plan.session = false
BuffBlessUI.plan._scripts.OnShow() -- simulate opening the Plan tab: snapshots prevMine once

BuffBlessUI.plan.allButtons[KINGS_ID]._scripts.OnClick() -- first "A todas" click
BuffBlessUI.plan.allButtons[MIGHT_ID]._scripts.OnClick() -- second "A todas" click, different buff

BuffBlessUI.plan.lastButton._scripts.OnClick() -- "Usar ultimo plan"

if BuffBlessCharDB.assign.WARRIOR == WISDOM_ID and BuffBlessCharDB.assign.PALADIN == nil then
    print("undo restored the pre-session plan, not the state before the last click -- OK")
else
    undoFail = true
    print(string.format(
        "FAIL: expected WARRIOR=%d (original) and PALADIN=nil after undo, got WARRIOR=%s PALADIN=%s",
        WISDOM_ID, tostring(BuffBlessCharDB.assign.WARRIOR), tostring(BuffBlessCharDB.assign.PALADIN)
    ))
end

if undoFail then
    print("\nRESULT (\"Usar ultimo plan\" undo): FAIL")
    anyError = true
else
    print("\nRESULT (\"Usar ultimo plan\" undo): PASS")
end

----------------------------------------------------------------------
-- #5: the exceptions panel must have one row per possible raid slot
-- (up to MAX_RAID_MEMBERS=40), not a fixed 30, and must actually bind
-- players beyond slot 30 to a row.
----------------------------------------------------------------------
print("\n=== Exceptions panel row cap (#5) ===")
local rowCapFail = false

local rowCount = #BuffBlessUI.plan.normalPanel.rows
if rowCount >= 40 then
    print("exceptions panel has " .. rowCount .. " rows (>= 40) -- OK")
else
    rowCapFail = true
    print("FAIL: exceptions panel only has " .. rowCount .. " rows, expected at least 40")
end

MOCK_RAID_SIZE = 35
MOCK_TIME = MOCK_TIME + 10
BuffBlessUI.plan.normalPanel.Update()

local row35 = BuffBlessUI.plan.normalPanel.rows[35]
if row35 and row35._shown and row35.playerName == "Raider35" then
    print("roster slot 35 (beyond the old 30-row cap) is bound to a visible row -- OK")
else
    rowCapFail = true
    print(string.format(
        "FAIL: expected row 35 shown and bound to Raider35, got shown=%s playerName=%s",
        tostring(row35 and row35._shown), tostring(row35 and row35.playerName)
    ))
end
MOCK_RAID_SIZE = 0 -- restore solo-roster default for anything running after this

if rowCapFail then
    print("\nRESULT (exceptions panel row cap): FAIL")
    anyError = true
else
    print("\nRESULT (exceptions panel row cap): PASS")
end

----------------------------------------------------------------------
-- #6: /buffbless range must not report "error" for a legitimate
-- boolean false result (classic `ok and value or "error"` idiom bug).
----------------------------------------------------------------------
print("\n=== /buffbless range false-vs-error (#6) ===")
local rangeFail = false

local origUnitInRange, origIsSpellInRange, origUnitIsVisible = UnitInRange, IsSpellInRange, UnitIsVisible
UnitInRange = function(...) return false end
IsSpellInRange = function(...) return 0 end
UnitIsVisible = function(...) return false end

printed = {}
pcall(handler, "range")

local rangeLine = nil
for _, line in ipairs(printed) do
    if string.find(line, "UnitInRange=", 1, true) then
        rangeLine = line
    end
end

UnitInRange, IsSpellInRange, UnitIsVisible = origUnitInRange, origIsSpellInRange, origUnitIsVisible

if not rangeLine then
    rangeFail = true
    print("FAIL: /buffbless range produced no UnitInRange= line to check")
elseif string.find(rangeLine, "error", 1, true) then
    rangeFail = true
    print("FAIL: a legitimate false/0 result was reported as \"error\": " .. rangeLine)
else
    print("legitimate false results are no longer misreported as \"error\": " .. rangeLine)
end

if rangeFail then
    print("\nRESULT (range false-vs-error): FAIL")
    anyError = true
else
    print("\nRESULT (range false-vs-error): PASS")
end

----------------------------------------------------------------------
-- #1: the minimap button's position must be restored on PLAYER_LOGIN,
-- same as the HUD already does, not just once at file-load time
-- (before SavedVariables are populated).
----------------------------------------------------------------------
print("\n=== Minimap position restored on login (#1) ===")
local minimapLoginFail = false

local hudEventsFrame = nil
for _, entry in ipairs(ALL_FRAMES) do
    local events = entry.frame._events
    if events and events["ADDON_LOADED"] and events["PLAYER_LOGIN"] and events["PLAYER_REGEN_ENABLED"] then
        hudEventsFrame = entry.frame
    end
end

if not hudEventsFrame or not hudEventsFrame._scripts.OnEvent then
    minimapLoginFail = true
    print("FAIL: could not find the ADDON_LOADED/PLAYER_LOGIN event frame")
elseif not BuffBlessMinimapButton then
    minimapLoginFail = true
    print("FAIL: BuffBlessMinimapButton doesn't exist (Minimap mock missing?)")
else
    local before = BuffBlessMinimapButton._clearCount or 0
    hudEventsFrame._scripts.OnEvent(hudEventsFrame, "PLAYER_LOGIN")
    local after = BuffBlessMinimapButton._clearCount or 0
    if after > before then
        print("PLAYER_LOGIN re-applies the minimap button position -- OK")
    else
        minimapLoginFail = true
        print("FAIL: PLAYER_LOGIN did not reposition the minimap button")
    end
end

if minimapLoginFail then
    print("\nRESULT (minimap position on login): FAIL")
    anyError = true
else
    print("\nRESULT (minimap position on login): PASS")
end

----------------------------------------------------------------------
-- #7: BuffBlessCharDB.normal exceptions must be pruned once their player
-- hasn't been seen in the roster for a long time, not kept forever.
----------------------------------------------------------------------
print("\n=== BuffBlessCharDB.normal pruning (#7) ===")
local normalPruneFail = false

MOCK_RAID_SIZE = 2 -- roster: Raider1, Raider2
BuffBlessCharDB.normal["Raider1"] = KINGS_ID
BuffBlessCharDB.normalLastSeen["Raider1"] = nil -- simulate a pre-existing entry with no tracked timestamp yet

if not BuffBlessMainFrame._shown then
    pcall(handler, "")
end
MOCK_TIME = 3000000
pcall(handler, "scan")

if BuffBlessCharDB.normal["Raider1"] == KINGS_ID and BuffBlessCharDB.normalLastSeen["Raider1"] == MOCK_TIME then
    print("new/untracked exception got stamped instead of deleted -- OK")
else
    normalPruneFail = true
    print(string.format(
        "FAIL: expected normal.Raider1=%s and normalLastSeen.Raider1=%s, got normal=%s lastSeen=%s",
        tostring(KINGS_ID), tostring(MOCK_TIME), tostring(BuffBlessCharDB.normal["Raider1"]), tostring(BuffBlessCharDB.normalLastSeen["Raider1"])
    ))
end

MOCK_RAID_SIZE = 0 -- Raider1 leaves the group entirely (and never comes back)
MOCK_TIME = MOCK_TIME + 90000 -- past the 86400s TTL since Raider1 was last stamped
pcall(handler, "scan")

if BuffBlessCharDB.normal["Raider1"] == nil and BuffBlessCharDB.normalLastSeen["Raider1"] == nil then
    print("stale exception pruned after exceeding the TTL -- OK")
else
    normalPruneFail = true
    print("FAIL: BuffBlessCharDB.normal.Raider1 was not pruned after exceeding the TTL")
end

if normalPruneFail then
    print("\nRESULT (BuffBlessCharDB.normal pruning): FAIL")
    anyError = true
else
    print("\nRESULT (BuffBlessCharDB.normal pruning): PASS")
end

----------------------------------------------------------------------
-- #10: cross-paladin sync must (a) not persist in SavedVariables and
-- (b) reject messages from a sender who isn't in the current group.
----------------------------------------------------------------------
print("\n=== Sync validation / non-persistence (#10) ===")
local syncFail = false

if BuffBlessCharDB.others ~= nil then
    syncFail = true
    print("FAIL: BuffBlessCharDB.others still exists (should be a separate non-persisted table)")
elseif type(BuffBlessOthers) ~= "table" then
    syncFail = true
    print("FAIL: BuffBlessOthers global doesn't exist")
else
    print("others-cache lives outside BuffBlessCharDB/SavedVariables -- OK")
end

MOCK_RAID_SIZE = 2 -- roster: Raider1, Raider2 (Raider1 is a legitimate in-group sender)
BuffBlessOthers["FakeSender"] = nil
BuffBlessOthers["Raider1"] = nil

BuffBlessSyncEvents:GetScript("OnEvent")(BuffBlessSyncEvents, "CHAT_MSG_ADDON", "BuffBless", "v1;1;PALADIN=3;0", "RAID", "FakeSender")
BuffBlessSyncEvents:GetScript("OnEvent")(BuffBlessSyncEvents, "CHAT_MSG_ADDON", "BuffBless", "v1;1;PALADIN=3;0", "RAID", "Raider1")

if BuffBlessOthers["FakeSender"] ~= nil then
    syncFail = true
    print("FAIL: accepted a sync message from a sender not in the current group")
else
    print("message from a non-group sender was rejected -- OK")
end

if BuffBlessOthers["Raider1"] and BuffBlessOthers["Raider1"].assign and BuffBlessOthers["Raider1"].assign.PALADIN == 3 then
    print("message from a legitimate in-group sender was accepted -- OK")
else
    syncFail = true
    print("FAIL: a message from a real group member (Raider1) was not accepted")
end
MOCK_RAID_SIZE = 0

if syncFail then
    print("\nRESULT (sync validation / non-persistence): FAIL")
    anyError = true
else
    print("\nRESULT (sync validation / non-persistence): PASS")
end


----------------------------------------------------------------------
-- Credits page is text-only: no music player and no image/media assets.
----------------------------------------------------------------------
print("\n=== Credits is text-only (no music/media) ===")
local creditsFail = false
local cr = BuffBlessUI and BuffBlessUI.credits
if not cr or not cr.title or not cr.author then
    creditsFail = true
    print("FAIL: credits page missing its text fields")
elseif rawget(cr, "playButton") or rawget(cr, "stopButton") or rawget(cr, "image") or BuffBlessUI.stopChiptune then
    creditsFail = true
    print("FAIL: credits still has music/image widgets")
else
    print("credits has only title/version/author text -- OK")
end
for _, e in ipairs(ALL_FRAMES) do
    if e.frame._text == "Reproducir" or e.frame._text == "Detener" then
        creditsFail = true
        print("FAIL: found a leftover music button: " .. e.frame._text)
    end
end
if creditsFail then
    print("\nRESULT (credits text-only): FAIL")
    anyError = true
else
    print("\nRESULT (credits text-only): PASS")
end


----------------------------------------------------------------------
-- "Cheap fixes" batch: Raid tab scroll, confirmations, ESC, window
-- position, minimap default angle, slash aliases.
----------------------------------------------------------------------
print("\n=== Raid tab / safety / window cheap fixes ===")
local cheapFail = false
local function check(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else cheapFail = true; print("FAIL: " .. failmsg) end
end

-- Paladins panel (Mi plan): ten paladins in a 40-player raid must all get rows (no cap).
MOCK_PLAYER_CLASS_TOKEN = "WARRIOR"
MOCK_RAID_SIZE = 40
MOCK_RAID_PALADINS = 10
MOCK_PLAYER_HAS_KINGS = false
MOCK_TIME = 4000000
pcall(handler, "assign kings warrior")
pcall(handler, "assign wisdom paladin")
local palPanel = BuffBlessUI.plan.paladinPanel
palPanel.Update()
local pal10 = rawget(palPanel.rows, 10)
check(pal10 and pal10._shown, "paladin row 10 is shown", "the paladins panel doesn't show a 10th paladin")
check(not palPanel.empty._shown, "the empty message is hidden when there are paladins", "empty message shown with paladins present")
MOCK_RAID_SIZE = 0
MOCK_RAID_PALADINS = 0
pcall(handler, "clear confirm")
BuffBlessScanCache = nil
palPanel.Update()
check(palPanel.empty._shown and not palPanel.rows[1]._shown, "no paladins: the panel says so and the old rows are hidden", "stale paladin rows or no empty message")
BuffBlessUI.plan.ShowPaladins()
check(palPanel._shown, "ShowPaladins opens the panel", "panel did not open")
BuffBlessUI.plan:GetScript("OnHide")()
check(not palPanel._shown, "closing the plan page closes the panel", "panel stayed open")

-- /clear and /reset need confirmation; /reset keeps UI settings.
pcall(handler, "assign kings warrior")
BuffBlessCharDB.hud.point = "TOPLEFT"
BuffBlessCharDB.minimapAngle = 1.5
BuffBlessCharDB.window = { point = "TOP", x = 5, y = -5 }
pcall(handler, "clear")
check(BuffBlessCharDB.assign.WARRIOR ~= nil, "/clear without 'confirm' keeps the plan", "/clear erased the plan without confirmation")
pcall(handler, "reset")
check(BuffBlessCharDB.assign.WARRIOR ~= nil, "/reset without 'confirm' keeps the plan", "/reset erased the plan without confirmation")
pcall(handler, "reset confirm")
check(BuffBlessCharDB.assign.WARRIOR == nil, "/reset confirm wipes the plan", "/reset confirm didn't wipe the plan")
check(BuffBlessCharDB.hud.point == "TOPLEFT" and BuffBlessCharDB.minimapAngle == 1.5 and BuffBlessCharDB.window and BuffBlessCharDB.window.point == "TOP",
      "/reset keeps HUD, minimap and window positions", "/reset lost the HUD/minimap/window settings")

-- ESC closes the window.
local esc = false
for _, name in ipairs(UISpecialFrames) do
    if name == "BuffBlessMainFrame" then esc = true end
end
check(esc, "BuffBlessMainFrame is registered in UISpecialFrames", "ESC won't close the window")

-- Window position persists and is restored on login; resetpos clears it.
local moveFrame = BuffBlessMainFrame
moveFrame:SetPoint("BOTTOM", nil, "BOTTOM", 12, 34)
local dragBarFrame
for _, e in ipairs(ALL_FRAMES) do
    if e.frame._scripts.OnDragStop and e.frame._scripts.OnMouseUp and e.frame._scripts.OnDragStart and e.frameType == "Frame" then
        dragBarFrame = e.frame
        break
    end
end
if dragBarFrame then
    BuffBlessCharDB.window = nil
    dragBarFrame._scripts.OnDragStop()
    check(BuffBlessCharDB.window and BuffBlessCharDB.window.point == "BOTTOM" and BuffBlessCharDB.window.x == 12 and BuffBlessCharDB.window.y == 34,
          "moving the window saves its position", "window position wasn't saved after a move")
else
    cheapFail = true; print("FAIL: couldn't find the title drag bar")
end
moveFrame:SetPoint("CENTER")
local loginFrame
for _, e in ipairs(ALL_FRAMES) do
    local ev = e.frame._events
    if ev and ev["ADDON_LOADED"] and ev["PLAYER_LOGIN"] and ev["PLAYER_REGEN_ENABLED"] then loginFrame = e.frame end
end
loginFrame._scripts.OnEvent(loginFrame, "PLAYER_LOGIN")
local p = rawget(moveFrame, "_point")
check(p and p[1] == "BOTTOM" and p[4] == 12 and p[5] == 34, "PLAYER_LOGIN restores the saved window position", "saved window position wasn't restored on login")
pcall(handler, "resetpos")
check(BuffBlessCharDB.window == nil, "/resetpos forgets the saved position", "/resetpos left a saved position behind")

-- Minimap default angle is 220 degrees expressed in radians.
BuffBlessCharDB.minimapAngle = nil
loginFrame._scripts.OnEvent(loginFrame, "PLAYER_LOGIN")
local mp = rawget(BuffBlessMinimapButton, "_point")
local expectX = math.cos(math.rad(220)) * 80
check(mp and math.abs(mp[4] - expectX) < 0.001, "minimap default angle is 220 degrees (in radians)", "minimap default angle is still raw 220 radians")

-- /bb belongs to another addon (dungeon finder); BuffBless must only use /buffbless and /bbl.
check(SLASH_BUFFBLESS3 == nil and SLASH_BUFFBLESS1 == "/buffbless" and SLASH_BUFFBLESS2 == "/bbl", "only /buffbless and /bbl are registered", "BuffBless registers a slash command it should not (e.g. /bb)")

if cheapFail then
    print("\nRESULT (cheap fixes): FAIL")
    anyError = true
else
    print("\nRESULT (cheap fixes): PASS")
end

----------------------------------------------------------------------
-- Sync: battleground channel, optional normalCount, restart detection.
----------------------------------------------------------------------
print("\n=== Sync protocol fixes ===")
local syncFail2 = false
local function check2(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else syncFail2 = true; print("FAIL: " .. failmsg) end
end
local function lastChannel() return SENT_MESSAGES[#SENT_MESSAGES] and SENT_MESSAGES[#SENT_MESSAGES].channel end
local function onSync(sender, msg)
    BuffBlessSyncEvents:GetScript("OnEvent")(BuffBlessSyncEvents, "CHAT_MSG_ADDON", "BuffBless", msg, "RAID", sender)
end

-- channel selection
MOCK_RAID_SIZE = 2
MOCK_IN_BATTLEGROUND = false
SENT_MESSAGES = {}
pcall(handler, "assign kings warrior")
check2(lastChannel() == "RAID", "in a raid the plan goes to RAID", "expected RAID, got " .. tostring(lastChannel()))
MOCK_IN_BATTLEGROUND = true
SENT_MESSAGES = {}
pcall(handler, "assign might warrior")
check2(lastChannel() == "BATTLEGROUND", "in a battleground the plan goes to BATTLEGROUND", "expected BATTLEGROUND, got " .. tostring(lastChannel()))
MOCK_IN_BATTLEGROUND = false

-- we still send the trailing normalCount so older clients accept our messages
local sent = SENT_MESSAGES[#SENT_MESSAGES]
check2(sent and string.match(sent.message, "^v1;%d+;[^;]*;%d+$") ~= nil, "outgoing message keeps the legacy normalCount field", "outgoing message format changed: " .. tostring(sent and sent.message))

-- receiving: with and without the trailing count; not stored
BuffBlessOthers["Raider1"], BuffBlessOthers["Raider2"] = nil, nil
onSync("Raider1", "v1;1;PALADIN=3;5")
onSync("Raider2", "v1;1;PALADIN=2")
check2(BuffBlessOthers["Raider1"] and BuffBlessOthers["Raider1"].assign.PALADIN == 3, "message with normalCount accepted", "message with normalCount rejected")
check2(BuffBlessOthers["Raider2"] and BuffBlessOthers["Raider2"].assign.PALADIN == 2, "message without normalCount accepted", "message without normalCount rejected")
check2(BuffBlessOthers["Raider1"] and BuffBlessOthers["Raider1"].normalCount == nil, "normalCount isn't stored", "unused normalCount is still being stored")

-- restarted sender (seq goes back down) must not be ignored forever
MOCK_TIME = 5000000
BuffBlessOthers["Raider1"] = nil
onSync("Raider1", "v1;500;PALADIN=3;0")
MOCK_TIME = MOCK_TIME + 5
onSync("Raider1", "v1;1;PALADIN=1;0") -- lower seq, entry is fresh: stale/out-of-order, ignore
check2(BuffBlessOthers["Raider1"].assign.PALADIN == 3, "out-of-order lower seq is still ignored while the sender is live", "a fresh lower seq overwrote newer data")
MOCK_TIME = MOCK_TIME + 40
onSync("Raider1", "v1;1;PALADIN=1;0") -- sender went quiet, then reappears with seq=1: restart
check2(BuffBlessOthers["Raider1"].assign.PALADIN == 1 and BuffBlessOthers["Raider1"].seq == 1, "a restarted sender (seq reset) is accepted again", "restarted sender is still ignored")

-- PruneOthers runs without anyone opening the Raid tab
MOCK_TIME = MOCK_TIME + 1000
onSync("Raider2", "v1;9;PALADIN=4;0")
check2(BuffBlessOthers["Raider1"] == nil, "stale entries are pruned on incoming traffic, not only from the Raid tab", "stale entry survived without the Raid tab open")
MOCK_RAID_SIZE = 0

if syncFail2 then
    print("\nRESULT (sync protocol fixes): FAIL")
    anyError = true
else
    print("\nRESULT (sync protocol fixes): PASS")
end

----------------------------------------------------------------------
-- Real client load order: the file runs with NO BuffBlessCharDB, THEN the
-- client assigns the saved variables, THEN ADDON_LOADED fires. Defaults
-- must be applied to the saved table, saved values kept, and obsolete
-- keys dropped.
----------------------------------------------------------------------
print("\n=== EnsureDB / ADDON_LOADED load order ===")
local loadFail = false
local function check3(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else loadFail = true; print("FAIL: " .. failmsg) end
end

BuffBlessCharDB = nil
local framesBefore = #ALL_FRAMES
local okReload, errReload = loadAddon()
check3(okReload, "file loads with no BuffBlessCharDB present", "reloading with BuffBlessCharDB=nil errored: " .. tostring(errReload))
check3(BuffBlessCharDB ~= nil and BuffBlessCharDB.__temp == true, "loading the file only creates a marked stand-in table (the client replaces it)", "load-time DB is not a marked stand-in: " .. tostring(BuffBlessCharDB))

-- the client now assigns the saved variables (an old-format save)
local savedAssign = { WARRIOR = 3 }
BuffBlessCharDB = {
    version = 1, assign = savedAssign, normal = {}, mine = { WARRIOR = 3 }, prevMine = {},
    others = { Someone = { seq = 1 } }, mineMigrated = true, syncSeq = 7, minimapAngle = 2,
    hud = { point = "TOP", x = 11, y = -22, shown = false },
}

local loginFrame3
for i = framesBefore + 1, #ALL_FRAMES do
    local ev = ALL_FRAMES[i].frame._events
    if ev and ev["ADDON_LOADED"] and ev["PLAYER_LOGIN"] and ev["PLAYER_REGEN_ENABLED"] then
        loginFrame3 = ALL_FRAMES[i].frame
    end
end
if not loginFrame3 then
    loadFail = true; print("FAIL: couldn't find the ADDON_LOADED frame of the reloaded addon")
else
    -- another addon loading must not touch our DB
    loginFrame3._scripts.OnEvent(loginFrame3, "ADDON_LOADED", "SomeOtherAddon")
    check3(BuffBlessCharDB.normalLastSeen == nil, "another addon's ADDON_LOADED is ignored", "initialised on someone else's ADDON_LOADED")

    loginFrame3._scripts.OnEvent(loginFrame3, "ADDON_LOADED", "BuffBless")
    check3(type(BuffBlessCharDB.normalLastSeen) == "table", "defaults added to the saved table", "normalLastSeen default missing after ADDON_LOADED")
    check3(BuffBlessCharDB.assign == savedAssign and BuffBlessCharDB.assign.WARRIOR == 3 and BuffBlessCharDB.syncSeq == 7,
           "saved values preserved", "saved plan/syncSeq were replaced")
    check3(BuffBlessCharDB.hud.point == "TOP" and BuffBlessCharDB.hud.shown == false, "saved HUD settings preserved", "saved HUD settings lost")
    check3(BuffBlessCharDB.mine == nil and BuffBlessCharDB.others == nil and BuffBlessCharDB.mineMigrated == nil,
           "obsolete keys (mine/others/mineMigrated) dropped from the save", "obsolete keys still in the save")
    local mp = rawget(BuffBlessMinimapButton, "_point")
    check3(mp and math.abs(mp[4] - math.cos(2) * 80) < 0.001, "minimap button uses the SAVED angle", "minimap button ignored the saved angle")

    local okScan = pcall(SlashCmdList["BUFFBLESS"], "scan")
    local okMissing = pcall(SlashCmdList["BUFFBLESS"], "missingchat")
    check3(okScan and okMissing, "commands work right after ADDON_LOADED", "a command errored right after ADDON_LOADED")
end

if loadFail then
    print("\nRESULT (EnsureDB load order): FAIL")
    anyError = true
else
    print("\nRESULT (EnsureDB load order): PASS")
end

----------------------------------------------------------------------
-- ApplyBox helper: the cast button keeps its exact flat-dark/tooltip-border
-- look (verified identical to the previous inline SetBackdrop blocks).
----------------------------------------------------------------------
print("\n=== ApplyBox backdrop helper ===")
local boxFail = false
local cast = BuffBlessPartCast
local bd, col, border = rawget(cast, "_backdrop"), rawget(cast, "_bdColor"), rawget(cast, "_bdBorder")
local okBox = bd and bd.tile == true and bd.tileSize == 8 and bd.edgeSize == 1
    and bd.insets and bd.insets.left == 1 and bd.insets.right == 1 and bd.insets.top == 1 and bd.insets.bottom == 1
    and col and col[1] == 0.2 and col[4] == 1
    and border and border[1] == 0.85 and border[2] == 0.65 and border[3] == 0.2
    and type(bd.bgFile) == "string" and type(bd.edgeFile) == "string"
if okBox then
    print("cast button backdrop has the expected size/insets/colors -- OK")
else
    boxFail = true
    print("FAIL: cast button backdrop doesn't match the expected values")
end
if boxFail then
    print("\nRESULT (ApplyBox backdrop helper): FAIL")
    anyError = true
else
    print("\nRESULT (ApplyBox backdrop helper): PASS")
end

----------------------------------------------------------------------
-- Shared row helpers: class icon/color, blessing cells, selection style.
----------------------------------------------------------------------
print("\n=== Row helpers (class icon/color, cells) ===")
local helperFail = false
local function check5(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else helperFail = true; print("FAIL: " .. failmsg) end
end

MOCK_RAID_SIZE = 3
MOCK_RAID_CLASS_OVERRIDE = { [3] = "NOTACLASS" }
MOCK_TIME = MOCK_TIME + 100
BuffBlessCharDB.assign, BuffBlessCharDB.normal = {}, { Raider1 = 3 } -- Raider1 has a Kings exception
BuffBlessUI.plan.normalPanel.Update()
local rows = BuffBlessUI.plan.normalPanel.rows
local r1, r3 = rows[1], rows[3]

check5(string.find(tostring(rawget(r1.classIcon, "_texture")), "CharacterCreate", 1, true) ~= nil
       and rawget(r1.classIcon, "_texCoord")[2] == 0.25, "known class gets its class icon", "known class didn't get its class icon")
check5(string.find(tostring(rawget(r3.classIcon, "_texture")), "QuestionMark", 1, true) ~= nil
       and rawget(r3.classIcon, "_texCoord")[2] == 1, "unknown class falls back to the question mark (with a valid texture path)",
       "unknown class icon is wrong: " .. tostring(rawget(r3.classIcon, "_texture")))
check5(r1.classIcon._shown and r3.classIcon._shown, "class icons are shown", "a class icon was left hidden")
check5(math.abs(rawget(r1.name, "_textColor")[1] - 0.78) < 0.001, "known class tints the name with its class color", "class color not applied")
local c3 = rawget(r3.name, "_textColor")
check5(c3[1] == 0.95 and c3[2] == 0.86 and c3[3] == 0.6, "unknown class uses the default name color", "default name color wrong")

local kingsCell, wisdomCell = r1.cells[3], r1.cells[1]
check5(rawget(kingsCell, "_bdBorder")[1] == 0.85 and rawget(kingsCell.icon, "_alpha") == 1,
       "selected cell gets the gold border and full opacity", "selected cell styling wrong")
check5(rawget(wisdomCell, "_bdBorder")[1] == 0.3 and rawget(wisdomCell.icon, "_alpha") == 0.35,
       "unselected cell gets the idle border and dim icon", "unselected cell styling wrong")

-- both cell types carry the same tooltip scripts and a size from the factory
check5(kingsCell._scripts.OnClick and kingsCell._scripts.OnEnter and kingsCell._scripts.OnLeave,
       "exception cells have click/enter/leave handlers", "exception cell is missing a handler")
local planCell = BuffBlessUI.plan.rows.PALADIN.cells[3]
check5(planCell._scripts.OnClick and planCell._scripts.OnEnter and planCell._scripts.OnLeave,
       "plan cells have click/enter/leave handlers", "plan cell is missing a handler")

MOCK_RAID_SIZE = 0
MOCK_RAID_CLASS_OVERRIDE = nil
if helperFail then
    print("\nRESULT (row helpers): FAIL")
    anyError = true
else
    print("\nRESULT (row helpers): PASS")
end

----------------------------------------------------------------------
-- Tab switching goes through shared state now that the UI is split across
-- files (UI.activeTab / UI.SelectTab): commands, tab buttons and the
-- pages' own visibility checks must all agree.
----------------------------------------------------------------------
print("\n=== Tab switching across files ===")
local tabFail = false
local function check7(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else tabFail = true; print("FAIL: " .. failmsg) end
end
local ui = BuffBlessUI
local function pagesShown()
    return (ui.part._shown and 1 or 0) + (ui.plan._shown and 1 or 0) + (ui.credits._shown and 1 or 0)
end
local cases = {
    { "plan", "plan" }, { "missing", "part" }, { "rebuff", "part" },
    { "normals", "plan" }, { "paladins", "plan" }, { "board", "part" },
}
for _, c in ipairs(cases) do
    pcall(SlashCmdList["BUFFBLESS"], c[1]) -- the addon was reloaded above, so use the current handler
    check7(ui[c[2]]._shown and pagesShown() == 1 and BuffBlessMainFrame._shown,
           "/buffbless " .. c[1] .. " shows only the " .. c[2] .. " page and opens the window",
           "/buffbless " .. c[1] .. " didn't show exactly the " .. c[2] .. " page")
end

-- the tab buttons the window created switch pages the same way
local tabButtons = {}
for _, e in ipairs(ALL_FRAMES) do
    local fr = e.frame
    local TL = BuffBless.L
    local tabIndex = { [TL["Buff"]] = 1, [TL["My plan"]] = 2, [TL["Credits"]] = 3 }
    if rawget(fr, "_text") and tabIndex[fr._text] and fr._scripts.OnClick then
        tabButtons[tabIndex[fr._text]] = fr
    end
end
check7(tabButtons[1] and tabButtons[2] and tabButtons[3], "the three tab buttons exist", "a tab button is missing")
if tabButtons[3] then
    tabButtons[3]._scripts.OnClick()
    check7(ui.credits._shown and pagesShown() == 1, "the Créditos tab button shows the credits page", "Créditos button didn't switch pages")
    tabButtons[2]._scripts.OnClick()
    check7(ui.plan._shown and not ui.credits._shown, "the Mi plan tab button switches away from credits", "Mi plan button didn't switch pages")
    tabButtons[1]._scripts.OnClick()
    check7(ui.part._shown and pagesShown() == 1, "the Buffear tab button returns to the main page", "Buffear button didn't switch pages")
end

if tabFail then
    print("\nRESULT (tab switching): FAIL")
    anyError = true
else
    print("\nRESULT (tab switching): PASS")
end

----------------------------------------------------------------------
-- A failure while building the window must be loud and contained: the
-- error is reported with its message, the rest of the addon still loads,
-- window commands explain instead of opening an empty window, and the
-- non-window commands keep working.
----------------------------------------------------------------------
print("\n=== Window build failure handling ===")
local failFail = false
local function check9(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else failFail = true; print("FAIL: " .. failmsg) end
end


BuffBlessCharDB = nil
BuffBlessUIError = nil
REPORTED_ERRORS = {}
printed = {}
local okLoad = loadAddon({ ["PageCredits.lua"] = function()
    BuffBless.BuildPlanPage = function() error("plan page exploded") end
end })
check9(okLoad, "the rest of the addon still loads after a page fails to build", "a page failure aborted loading")
check9(BuffBlessUIError and string.find(BuffBlessUIError, "plan page exploded", 1, true), "the error is kept with its message", "BuffBlessUIError wasn't set: " .. tostring(BuffBlessUIError))
check9(#REPORTED_ERRORS >= 1 and string.find(REPORTED_ERRORS[1], "plan page exploded", 1, true), "the client's error handler is told", "the error handler wasn't called")
local announced = false
for _, line in ipairs(printed) do
    if string.find(line, "could not build its window", 1, true) then announced = true end
end
check9(announced, "the player gets a chat message", "no chat message about the failure")
check9(BuffBless.UI.SelectTab ~= nil and BuffBlessLoaded == true, "tab switching and the loaded flag are still set up", "later start-up code was skipped")

local cmd = SlashCmdList["BUFFBLESS"]
for _, c in ipairs({ "", "plan", "missing", "rebuff" }) do
    printed = {}
    BuffBlessMainFrame._shown = false
    pcall(cmd, c)
    local explained = false
    for _, line in ipairs(printed) do
        if string.find(line, "plan page exploded", 1, true) then explained = true end
    end
    check9(explained and not BuffBlessMainFrame._shown, "/buffbless " .. c .. " explains the failure instead of opening an empty window",
           "/buffbless " .. c .. " silently did something with a broken window")
end
printed = {}
pcall(cmd, "help")
check9(#printed > 5, "/buffbless help still works", "non-window commands broke")
printed = {}
pcall(cmd, "assign kings warrior")
local assigned = false
for _, line in ipairs(printed) do
    if string.find(line, "Assigned", 1, true) then assigned = true end
end
check9(assigned, "/buffbless assign still works", "assign broke when the window failed")

if failFail then
    print("\nRESULT (window build failure handling): FAIL")
    anyError = true
else
    print("\nRESULT (window build failure handling): PASS")
end
----------------------------------------------------------------------
-- Dirty scanning: UNIT_AURA marks only the changed player for a rescan;
-- a full scan runs every 10s and on roster events as a safety net.
----------------------------------------------------------------------
print("\n=== Dirty (UNIT_AURA) scanning ===")
local dirtyFail = false
local function check10(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else dirtyFail = true; print("FAIL: " .. failmsg) end
end

local origUnitBuff, origUnitName, origRaidSize, origTime = UnitBuff, UnitName, MOCK_RAID_SIZE, MOCK_TIME
local scanCalls, buffsOf = {}, {}
UnitName = function(unit)
    local n = unit:match("^raid(%d+)$")
    return n and ("Raider" .. n) or "TestPlayer"
end
UnitBuff = function(unit, index)
    scanCalls[unit] = (scanCalls[unit] or 0) + 1
    if index == 1 and buffsOf[unit] then
        return "Blessing of Kings", nil, "Interface\\Icons\\Spell_Holy_Test", 1, nil, 600, MOCK_TIME + 600, "Raider1"
    end
    return nil
end
local function scanned() local n = 0 for _, c in pairs(scanCalls) do if c > 0 then n = n + 1 end end return n end
local function resetCalls() scanCalls = {} end

local auraFrame
for _, e in ipairs(ALL_FRAMES) do
    if e.frame._events and e.frame._events.UNIT_AURA then auraFrame = e.frame end
end
check10(auraFrame ~= nil, "the scan module listens for UNIT_AURA", "no frame registered UNIT_AURA")
local fire = function(event, unit) auraFrame._scripts.OnEvent(auraFrame, event, unit) end

MOCK_RAID_SIZE = 10
BuffBlessScanCache = nil

MOCK_TIME = 5000
resetCalls()
local scan = BuffBless.GetScan()
check10(scanned() == 10, "first scan covers all 10 raiders", "first scan touched " .. scanned() .. " units")

-- A buff appears on raid3 but no event fires: the cached result is reused.
buffsOf["raid3"] = true
MOCK_TIME = 5003
resetCalls()
scan = BuffBless.GetScan()
check10(scanned() == 0, "no event -> no UnitBuff calls at all", "scan touched " .. scanned() .. " units with nothing dirty")
check10(scan.byName["Raider3"] and next(scan.byName["Raider3"]) == nil, "the silent change is not seen yet (cache in use)", "cache was not used")

-- UNIT_AURA for raid3: only raid3 is rescanned, and the change shows up.
fire("UNIT_AURA", "raid3")
MOCK_TIME = 5005
resetCalls()
scan = BuffBless.GetScan()
check10(scanned() == 1 and scanCalls["raid3"], "UNIT_AURA raid3 -> only raid3 rescanned", "rescanned " .. scanned() .. " units")
check10(scan.byName["Raider3"] and scan.byName["Raider3"][3], "the new buff is visible after the targeted rescan", "buff not picked up")
check10(scan.byName["Raider4"] ~= nil, "other players keep their cached result", "other players lost their entries")

-- Events for non-group units are ignored.
for _, u in ipairs({ "target", "focus", "mouseover", "pet", "raidpet3", "party1pet" }) do fire("UNIT_AURA", u) end
MOCK_TIME = 5007
resetCalls()
BuffBless.GetScan()
check10(scanned() == 0, "UNIT_AURA for target/pet/etc. does not trigger scans", "non-group aura event caused " .. scanned() .. " scans")

-- Safety net: a change with no event is only caught by the 10s full scan.
buffsOf["raid7"] = true
MOCK_TIME = 5009 -- 9s after the last full scan (5000)
resetCalls()
scan = BuffBless.GetScan()
check10(scanned() == 0 and not scan.byName["Raider7"][3], "inside the 10s window nothing is rescanned", "rescanned too early: " .. scanned())
MOCK_TIME = 5011 -- 11s after the last full scan
resetCalls()
scan = BuffBless.GetScan()
check10(scanned() == 10 and scan.byName["Raider7"][3], "full scan after 10s catches a change that had no event", "safety-net scan missed the change")

-- Roster events force a full scan.
buffsOf["raid9"] = true
fire("RAID_ROSTER_UPDATE")
MOCK_TIME = 5013
resetCalls()
scan = BuffBless.GetScan()
check10(scanned() == 10 and scan.byName["Raider9"][3], "RAID_ROSTER_UPDATE -> full rescan", "roster event did not force a full scan")

-- A newcomer to the roster is scanned even without an event.
MOCK_RAID_SIZE = 11
MOCK_TIME = 5015
resetCalls()
scan = BuffBless.GetScan()
check10(scanCalls["raid11"] and scanned() == 1 and scan.byName["Raider11"], "a new roster member is scanned; the rest reuse their cache", "newcomer handling wrong (scanned " .. scanned() .. ")")

-- force=true always does a full scan.
MOCK_TIME = 5016.5
resetCalls()
BuffBless.GetScan(true)
check10(scanned() == 11, "GetScan(true) forces a full scan", "force scanned " .. scanned())

UnitBuff, UnitName, MOCK_RAID_SIZE, MOCK_TIME = origUnitBuff, origUnitName, origRaidSize, origTime
BuffBlessScanCache = nil
if dirtyFail then
    print("\nRESULT (dirty scanning): FAIL")
    anyError = true
else
    print("\nRESULT (dirty scanning): PASS")
end

----------------------------------------------------------------------
-- Roster cache: rebuilt only on roster events / count changes / a 5s max age;
-- offline is picked up from those events, not polled.
----------------------------------------------------------------------
print("\n=== Roster cache ===")
local rosterFail = false
local function check11(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else rosterFail = true; print("FAIL: " .. failmsg) end
end

local origRosterInfo, origConnected = GetRaidRosterInfo, UnitIsConnected
local origRaid2, origTime2, origOverride = MOCK_RAID_SIZE, MOCK_TIME, MOCK_RAID_CLASS_OVERRIDE
local rosterCalls = 0
GetRaidRosterInfo = function(...) rosterCalls = rosterCalls + 1; return origRosterInfo(...) end
local offline = {}
UnitIsConnected = function(unit) return not offline[unit] end

local rosterFrame
for _, e in ipairs(ALL_FRAMES) do
    if e.frame._events and e.frame._events.UNIT_AURA then rosterFrame = e.frame end
end

MOCK_RAID_SIZE = 8
MOCK_RAID_CLASS_OVERRIDE = nil
MOCK_TIME = 9000
BuffBlessScanCache = nil
local r1 = BuffBless.GetRoster()
check11(rosterCalls == 8 and #r1 == 8, "first GetRoster reads all 8 members", "first read made " .. rosterCalls .. " roster calls")

rosterCalls = 0
local r2 = BuffBless.GetRoster()
check11(rosterCalls == 0 and #r2 == 8, "second call reuses the cache (no GetRaidRosterInfo)", "cache not used: " .. rosterCalls .. " calls")

-- Offline is event-driven: nothing changes until an event (or the max age) says so.
offline["raid3"] = true
r2 = BuffBless.GetRoster()
check11(r2[3].isOffline == false, "no event -> the cached offline flag is not re-read", "offline was re-polled")
rosterFrame._scripts.OnEvent(rosterFrame, "RAID_ROSTER_UPDATE")
r2 = BuffBless.GetRoster()
check11(r2[3].isOffline == true and r2[4].isOffline == false, "RAID_ROSTER_UPDATE picks up a member going offline", "offline not detected after the roster event")
offline["raid3"] = nil
MOCK_TIME = 9003 -- under the 5s max age: still cached
r2 = BuffBless.GetRoster()
check11(r2[3].isOffline == true, "inside the max age the roster is not re-read", "re-read too early")
MOCK_TIME = 9006 -- past the 5s max age, with no event at all
rosterCalls = 0
r2 = BuffBless.GetRoster()
check11(r2[3].isOffline == false and rosterCalls == 8, "the max age is a safety net for a missed offline/online event", "safety-net refresh did not happen")
check11(r2[5].isDead == nil, "isDead is gone (nothing used it)", "isDead still present")

-- Party-of-5: PARTY_MEMBER_DISABLE refreshes the roster but needs no buff rescan.
rosterFrame._scripts.OnEvent(rosterFrame, "PARTY_MEMBER_DISABLE", "party2")
rosterCalls = 0
BuffBless.GetRoster()
check11(rosterCalls == 8, "PARTY_MEMBER_DISABLE invalidates the roster", "party offline event ignored")
check11(rosterFrame._events.PARTY_MEMBER_DISABLE and rosterFrame._events.PARTY_MEMBER_ENABLE, "both party offline/online events are registered", "party events not registered")
check11(not rosterFrame._events.UNIT_HEALTH, "UNIT_HEALTH is deliberately not listened to", "UNIT_HEALTH registered")

-- A swap with the same head count is only seen through the roster event.
MOCK_RAID_CLASS_OVERRIDE = { [2] = "PALADIN" }
rosterCalls = 0
r2 = BuffBless.GetRoster()
check11(r2[2].fileName == "WARRIOR" and rosterCalls == 0, "without an event the cached structure is kept", "structure rebuilt without cause")
rosterFrame._scripts.OnEvent(rosterFrame, "RAID_ROSTER_UPDATE")
r2 = BuffBless.GetRoster()
check11(r2[2].fileName == "PALADIN", "RAID_ROSTER_UPDATE rebuilds the roster", "roster event did not rebuild")

-- Member count change rebuilds on its own.
MOCK_RAID_SIZE = 9
rosterCalls = 0
r2 = BuffBless.GetRoster()
check11(#r2 == 9 and rosterCalls == 9, "a changed member count rebuilds the roster", "count change ignored")

-- The Sync frame invalidates the cache itself (no dependence on handler order).
MOCK_RAID_CLASS_OVERRIDE = { [2] = "PALADIN", [4] = "PALADIN" }
BuffBlessSyncEvents._scripts.OnEvent(BuffBlessSyncEvents, "RAID_ROSTER_UPDATE")
r2 = BuffBless.GetRoster()
check11(r2[4].fileName == "PALADIN", "Sync's roster handler invalidates the cache too", "Sync handler left a stale roster")

-- A full scan is the safety net for a missed roster event.
MOCK_RAID_CLASS_OVERRIDE = { [2] = "PALADIN", [4] = "PALADIN", [6] = "PALADIN" }
r2 = BuffBless.GetRoster()
check11(r2[6].fileName == "WARRIOR", "missed event: still stale before the full scan", "unexpected rebuild")
BuffBlessScanCache = nil
BuffBless.GetScan()
r2 = BuffBless.GetRoster()
check11(r2[6].fileName == "PALADIN", "a full scan rebuilds the roster (safety net)", "full scan did not refresh the roster")

-- Cached scan results stay consistent with the roster.
local sc = BuffBless.GetScan()
check11(sc.roster == BuffBless.GetRoster() and sc.byName["Raider9"] ~= nil, "scan.roster is the cached roster and covers everyone", "scan/roster mismatch")

GetRaidRosterInfo, UnitIsConnected = origRosterInfo, origConnected
MOCK_RAID_SIZE, MOCK_TIME, MOCK_RAID_CLASS_OVERRIDE = origRaid2, origTime2, origOverride
BuffBlessScanCache = nil
if rosterFail then
    print("\nRESULT (roster cache): FAIL")
    anyError = true
else
    print("\nRESULT (roster cache): PASS")
end

----------------------------------------------------------------------
-- Per-character saved variables: BuffBlessCharDB is the live table; the old
-- account-wide BuffBlessDB is only read, once, to seed a character.
----------------------------------------------------------------------
print("\n=== Per-character saved variables ===")
local charFail = false
local function check12(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else charFail = true; print("FAIL: " .. failmsg) end
end

local function legacyTable()
    return { version = 1, assign = { WARRIOR = 3 }, normal = { Bob = { [1] = 2 } }, normalLastSeen = { Bob = 1 },
             prevMine = {}, hud = { point = "CENTER", x = 5, y = 6, shown = false }, minimapAngle = 1.5,
             window = { point = "TOP", x = 1, y = 2 }, syncSeq = 7, mine = { stale = true } }
end

-- 1. First login of a character that has no data yet: seeded from the legacy table.
BuffBless.MarkVariablesLoaded() -- as ADDON_LOADED does once the client has assigned the saved variables
BuffBlessDB = legacyTable()
BuffBlessCharDB = nil
BuffBless.EnsureDB()
check12(BuffBlessCharDB and BuffBlessCharDB.assign.WARRIOR == 3 and BuffBlessCharDB.hud.x == 5
        and BuffBlessCharDB.minimapAngle == 1.5 and BuffBlessCharDB.window.y == 2 and BuffBlessCharDB.syncSeq == 7,
        "a new character inherits the old account-wide plan, HUD and positions", "legacy data was not migrated")
check12(BuffBlessCharDB.hud.shown == false and BuffBlessCharDB.normal.Bob[1] == 2, "exceptions and HUD visibility migrate too", "exceptions/hud.shown lost")
check12(BuffBlessCharDB.mine == nil, "stale legacy keys are cleaned from the character's copy", "stale key survived")

-- 2. The copy is independent, and the legacy table is never touched.
BuffBlessCharDB.assign.WARRIOR = 99
BuffBlessCharDB.hud.x = 500
BuffBlessCharDB.normal.Bob[1] = 42
check12(BuffBlessDB.assign.WARRIOR == 3 and BuffBlessDB.hud.x == 5 and BuffBlessDB.normal.Bob[1] == 2,
        "editing the character's data does not change the legacy table (deep copy)", "legacy table was modified through the copy")
check12(BuffBlessDB.mine and BuffBlessDB.mine.stale, "EnsureDB never cleans or writes the legacy table", "legacy table was modified by EnsureDB")

-- 3. A second character seeds from the ORIGINAL legacy data, not from the first one's edits.
BuffBlessCharDB = nil
BuffBless.EnsureDB()
check12(BuffBlessCharDB.assign.WARRIOR == 3 and BuffBlessCharDB.hud.x == 5, "another character also migrates from the original data", "second character got the first one's edits")

-- 4. A character that already has data never re-reads the legacy table.
BuffBlessCharDB.assign.WARRIOR = 8
BuffBlessDB.assign.WARRIOR = 1
BuffBless.EnsureDB()
check12(BuffBlessCharDB.assign.WARRIOR == 8, "existing per-character data wins over the legacy table", "legacy overwrote character data")

-- 5. Fresh install: no legacy at all.
BuffBlessDB = nil
BuffBlessCharDB = nil
BuffBless.EnsureDB()
check12(BuffBlessCharDB and BuffBlessCharDB.version == 1 and next(BuffBlessCharDB.assign) == nil and BuffBlessCharDB.hud.shown == true,
        "a fresh install starts with clean defaults", "fresh defaults wrong")
check12(BuffBlessDB == nil, "a fresh install does not create the legacy table", "legacy table was created")

-- 6. /buffbless reset only touches the character's table.
BuffBlessDB = legacyTable()
BuffBlessCharDB = nil
BuffBless.EnsureDB()
BuffBlessCharDB.assign.PRIEST = 4
SlashCmdList["BUFFBLESS"]("reset confirm")
check12(next(BuffBlessCharDB.assign) == nil and BuffBlessCharDB.hud.x == 5, "reset clears this character's plan and keeps its positions", "reset result wrong")
check12(BuffBlessDB.assign.WARRIOR == 3, "reset leaves the legacy table alone", "reset modified the legacy table")

BuffBlessDB = nil
BuffBlessCharDB = nil
if charFail then
    print("\nRESULT (per-character saved variables): FAIL")
    anyError = true
else
    print("\nRESULT (per-character saved variables): PASS")
end

----------------------------------------------------------------------
-- Localization: English keys, Spanish for esES/esMX, English fallback.
----------------------------------------------------------------------
print("\n=== Localization ===")
local locFail = false
local function check13(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else locFail = true; print("FAIL: " .. failmsg) end
end

local function readFile(path)
    local f = assert(io.open(path, "rb")); local t = f:read("*a"); f:close(); return t
end

local origLocale = MOCK_LOCALE
for _, case in ipairs({ { "enUS", "Kings", "Warrior", "Next" }, { "deDE", "Kings", "Warrior", "Next" },
                        { "esES", "Reyes", "Guerrero", "Siguiente" }, { "esMX", "Reyes", "Guerrero", "Siguiente" } }) do
    MOCK_LOCALE = case[1]
    BuffBlessUIError = nil
    local okL = loadAddon()
    local Lk = BuffBless.L
    check13(BuffBlessUIError == nil, case[1] .. ": the window builds without errors", case[1] .. ": window build failed: " .. tostring(BuffBlessUIError))
    check13(okL and Lk["Kings"] == case[2] and Lk["Warrior"] == case[3] and Lk["Next"] == case[4],
            case[1] .. ": strings resolve to " .. case[2] .. "/" .. case[3] .. "/" .. case[4],
            case[1] .. ": wrong strings: " .. tostring(Lk["Kings"]) .. "/" .. tostring(Lk["Warrior"]) .. "/" .. tostring(Lk["Next"]))
    check13(BuffBless.BLESSINGS[3].label == case[2] and BuffBless.PLAN_LABELS.WARRIOR == case[3],
            case[1] .. ": blessing and class labels follow the language", case[1] .. ": labels not localized")
    check13(Lk["a key nobody translated"] == "a key nobody translated", case[1] .. ": a missing key falls back to its English text", "missing key did not fall back")
end

-- Plural helper pairs read naturally in both languages.
MOCK_LOCALE = "enUS"; loadAddon()
check13(BuffBless.L["%s is offline"] == "%s is offline", "English plural keys are real English", "plural key not English")
MOCK_LOCALE = "esES"; loadAddon()
check13(string.format(BuffBless.L["%s are offline"], "A y B") == "A y B desconectados", "Spanish plural form", "bad Spanish plural")

-- Audit: every L["..."] used in the code has a Spanish entry and vice versa; placeholders match.
local used = {}
for line in readFile("BuffBless.toc"):gmatch("[^\r\n]+") do
    if not line:find("^##") and line:find("%.lua$") and line ~= "Locales.lua" then
        local src = readFile(line)
        for key in src:gmatch('L%["(.-[^\\])"%]') do used[key:gsub('\\"', '"')] = line end
        for one, other in src:gmatch('Plural%([^,]+,%s*"(.-)",%s*"(.-)"%)') do used[one] = line; used[other] = line end
    end
end
local esKeys = {}
local locSrc = readFile("Locales.lua")
for key, text in locSrc:gmatch('\n%s*%["(.-[^\\])"%] = "(.-[^\\])",') do
    esKeys[key:gsub('\\"', '"')] = text:gsub('\\"', '"')
end
local missing, orphan, badFmt = {}, {}, {}
for key, file in pairs(used) do if esKeys[key] == nil then missing[#missing + 1] = file .. ": " .. key end end
for key in pairs(esKeys) do if not used[key] then orphan[#orphan + 1] = key end end
local function specs(s) local t = {} for p in s:gmatch("%%[%-%d%.]*[sdf]") do t[#t + 1] = p end return table.concat(t, ",") end
for key, text in pairs(esKeys) do if specs(key) ~= specs(text) then badFmt[#badFmt + 1] = key end end
check13(#missing == 0, "every key used in the code has a Spanish translation", "untranslated keys: " .. table.concat(missing, " | "))
check13(#orphan == 0, "no orphan translations", "unused translations: " .. table.concat(orphan, " | "))
check13(#badFmt == 0, "format placeholders match between English and Spanish", "placeholder mismatch: " .. table.concat(badFmt, " | "))
check13(next(used) ~= nil and next(esKeys) ~= nil, "the audit actually found keys", "audit found nothing")

MOCK_LOCALE = origLocale
loadAddon()
if locFail then
    print("\nRESULT (localization): FAIL")
    anyError = true
else
    print("\nRESULT (localization): PASS")
end

----------------------------------------------------------------------
-- Combat log: SPELL_AURA_REMOVED / APPLIED of a tracked blessing record the
-- exact time it came off, so "lost" vs "expired" is no longer a guess.
----------------------------------------------------------------------
print("\n=== Combat log blessing events ===")
local clFail = false
local function check14(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else clFail = true; print("FAIL: " .. failmsg) end
end

local clOrigBuff, clOrigName, clOrigRaid, clOrigTime = UnitBuff, UnitName, MOCK_RAID_SIZE, MOCK_TIME
local clCalls, clHas, clExp = {}, {}, {}
UnitName = function(unit)
    local n = unit:match("^raid(%d+)$")
    return n and ("Raider" .. n) or "TestPlayer"
end
UnitBuff = function(unit, index)
    clCalls[unit] = (clCalls[unit] or 0) + 1
    if index == 1 and clHas[unit] then
        return "Blessing of Kings", nil, "Interface\\Icons\\Spell_Holy_Test", 1, nil, 1800, clExp[unit], "Raider1"
    end
    return nil
end

local clFrame
for _, e in ipairs(ALL_FRAMES) do
    if e.frame._events and e.frame._events.COMBAT_LOG_EVENT_UNFILTERED then clFrame = e.frame end
end
check14(clFrame ~= nil, "the combat log event is registered", "COMBAT_LOG_EVENT_UNFILTERED not registered")
local function combat(subevent, destName, spellName)
    clFrame._scripts.OnEvent(clFrame, "COMBAT_LOG_EVENT_UNFILTERED", MOCK_TIME, subevent, "0x1", "Raider1", 0x514, "0x2", destName, 0x514, 20217, spellName)
end

BuffBless.EnsureDB()
BuffBlessCharDB.assign = { WARRIOR = 3 }
MOCK_RAID_SIZE = 3
BuffBlessScanCache = nil
BuffBlessLastSeen = {}

-- Raider2 and Raider3 both have Kings; Raider1 never did.
MOCK_TIME = 7000
clHas["raid2"], clExp["raid2"] = true, 7000 + 1800
clHas["raid3"], clExp["raid3"] = true, 7000 + 100
BuffBless.GetScan(true)
check14(BuffBlessLastSeen["Raider2:3"] and BuffBlessLastSeen["Raider3:3"], "both buffed players are tracked", "LastSeen not populated")

-- Removed early (dispel/cancel): 'lost', with how long ago.
clHas["raid2"] = nil
MOCK_TIME = 7030
combat("SPELL_AURA_REMOVED", "Raider2", "Blessing of Kings")
check14(BuffBlessLastSeen["Raider2:3"].removedAt == 7030, "REMOVED records the exact time", "removedAt not recorded")
MOCK_TIME = 7075
local function reasonFor(name)
    BuffBlessScanCache = nil
    for _, entry in ipairs(BuffBless.BuildMissing()) do
        if entry.player.name == name then return entry.code, entry.text end
    end
end
local code2, text2 = reasonFor("Raider2")
check14(code2 == "lost" and text2 == "lost 45s ago", "an early removal is 'lost 45s ago'", "got " .. tostring(code2) .. " / " .. tostring(text2))

-- Removed right at its expiry time: 'expired', not 'lost'.
clHas["raid3"] = nil
MOCK_TIME = 7099
combat("SPELL_AURA_REMOVED", "Raider3", "Blessing of Kings")
MOCK_TIME = 7102
local code3, text3 = reasonFor("Raider3")
check14(code3 == "expired" and text3 == "expired", "a removal at the expiry time is 'expired'", "got " .. tostring(code3) .. " / " .. tostring(text3))

-- Longer ago shows m:ss.
MOCK_TIME = 7030 + 125
local _, text2b = reasonFor("Raider2")
check14(text2b == "lost 2:05 ago", "longer spans show m:ss", "got " .. tostring(text2b))

-- Re-applied: the removal mark is cleared.
combat("SPELL_AURA_APPLIED", "Raider2", "Blessing of Kings")
check14(BuffBlessLastSeen["Raider2:3"].removedAt == nil, "APPLIED clears the removal mark", "removedAt survived a re-apply")

-- An event for a tracked blessing marks the player for a rescan; unrelated events don't.
clHas["raid2"], clExp["raid2"] = true, MOCK_TIME + 1800
MOCK_TIME = 7300
BuffBless.GetScan(true) -- settle: fresh full scan
clCalls = {}
combat("SPELL_DAMAGE", "Raider1", "Blessing of Kings")
combat("SPELL_AURA_APPLIED", "Raider1", "Some Other Spell")
combat("SPELL_AURA_APPLIED", nil, "Blessing of Kings")
MOCK_TIME = 7302
BuffBless.GetScan()
local scannedAny = next(clCalls) ~= nil
check14(not scannedAny, "other subevents / spells / nil targets cause no rescans", "an irrelevant combat event triggered a rescan")
combat("SPELL_AURA_APPLIED", "Raider1", "Blessing of Kings")
MOCK_TIME = 7304
clCalls = {}
BuffBless.GetScan()
check14(clCalls["raid1"] and clCalls["raid2"] == nil and clCalls["raid3"] == nil, "a tracked blessing event rescans just that player", "wrong rescan set after a tracked event")

-- No combat log info at all: the old inference still applies.
BuffBlessLastSeen["Raider1:3"] = { expiration = MOCK_TIME + 500, at = MOCK_TIME }
BuffBlessScanCache = nil
local code1, text1 = reasonFor("Raider1")
check14(code1 == "lost" and text1 == "lost", "without events, 'lost' keeps its old meaning (no 'ago')", "got " .. tostring(code1) .. " / " .. tostring(text1))

UnitBuff, UnitName, MOCK_RAID_SIZE, MOCK_TIME = clOrigBuff, clOrigName, clOrigRaid, clOrigTime
BuffBlessScanCache = nil
BuffBlessLastSeen = {}
if clFail then
    print("\nRESULT (combat log): FAIL")
    anyError = true
else
    print("\nRESULT (combat log): PASS")
end

----------------------------------------------------------------------
-- Saved variables arrive AFTER the files run: early timers/window build must
-- not crash, and ADDON_LOADED must adopt (or migrate) the real data.
----------------------------------------------------------------------
print("\n=== Early DB access / saved-variable arrival ===")
local earlyFail = false
local function check15(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else earlyFail = true; print("FAIL: " .. failmsg) end
end
local function fireEarlyScripts(fromIndex)
    local errs = {}
    for i = fromIndex, #ALL_FRAMES do
        local sc = ALL_FRAMES[i].frame._scripts or {}
        for _, name in ipairs({ "OnShow", "OnUpdate" }) do
            if sc[name] then
                local ok, err = pcall(sc[name], ALL_FRAMES[i].frame, 5)
                if not ok then errs[#errs + 1] = tostring(err) end
            end
        end
    end
    return errs
end
local function loadedFrame(fromIndex)
    for i = fromIndex, #ALL_FRAMES do
        local ev = ALL_FRAMES[i].frame._events
        if ev and ev.ADDON_LOADED and ev.PLAYER_LOGIN then return ALL_FRAMES[i].frame end
    end
end

-- (a) Right after load: no saved table yet. HUD/page timers fire anyway.
BuffBlessCharDB, BuffBlessDB = nil, nil
BuffBlessUIError = nil
local from = #ALL_FRAMES + 1
loadAddon()
local early = fireEarlyScripts(from)
check15(#early == 0, "timers firing before ADDON_LOADED don't error", "early timers errored: " .. table.concat(early, " | "))
check15(BuffBlessUIError == nil, "the window builds fine before the saved variables exist", "window build failed: " .. tostring(BuffBlessUIError))

-- (b) The client assigns this character's saved table, then ADDON_LOADED fires.
local saved = { version = 1, assign = { WARRIOR = 3 }, normal = {}, normalLastSeen = {}, prevMine = {}, hud = { shown = true }, syncSeq = 2 }
BuffBlessCharDB = saved
BuffBlessDB = { assign = { WARRIOR = 1 }, hud = {}, normal = {} } -- stale account data must not win
loadedFrame(from)._scripts.OnEvent(loadedFrame(from), "ADDON_LOADED", "BuffBless")
check15(BuffBlessCharDB == saved and saved.assign.WARRIOR == 3 and saved.__temp == nil, "ADDON_LOADED keeps the character's saved table untouched", "saved data was replaced or tagged")

-- (c) New character: no saved table, the stand-in is dropped and the old account data seeds it.
BuffBlessCharDB, BuffBlessDB = nil, nil
from = #ALL_FRAMES + 1
loadAddon()
BuffBlessDB = { version = 1, assign = { PRIEST = 4 }, normal = {}, normalLastSeen = {}, prevMine = {}, hud = { x = 9 }, syncSeq = 1 }
fireEarlyScripts(from) -- the stand-in was in use meanwhile
local standIn = BuffBlessCharDB
loadedFrame(from)._scripts.OnEvent(loadedFrame(from), "ADDON_LOADED", "BuffBless")
check15(BuffBlessCharDB ~= standIn and BuffBlessCharDB.__temp == nil and BuffBlessCharDB.assign.PRIEST == 4 and BuffBlessCharDB.hud.x == 9,
        "no saved table: the stand-in is dropped and the account data migrates", "migration after a stand-in failed")
check15(BuffBlessDB.assign.PRIEST == 4, "the account table stays untouched", "account table modified")

-- (d) The client's own error handler failing must not hide the real build error.
BuffBlessCharDB, BuffBlessDB, BuffBlessUIError = nil, nil, nil
local realGetHandler = geterrorhandler
geterrorhandler = function() return function() error("bad argument #6 to 'format' (string expected, got nil)") end end
local okFail = loadAddon({ ["PageCredits.lua"] = function() BuffBless.BuildPlanPage = function() error("plan page exploded") end end })
geterrorhandler = realGetHandler
check15(okFail, "a failing client error handler doesn't abort loading", "load aborted by the handler failure")
check15(BuffBlessUIError and string.find(BuffBlessUIError, "plan page exploded", 1, true) and not string.find(BuffBlessUIError, "bad argument", 1, true),
        "the real build error is kept, not the handler's own failure", "UIError was: " .. tostring(BuffBlessUIError))

BuffBlessCharDB, BuffBlessDB, BuffBlessUIError = nil, nil, nil
loadAddon()
if earlyFail then
    print("\nRESULT (early DB access): FAIL")
    anyError = true
else
    print("\nRESULT (early DB access): PASS")
end

----------------------------------------------------------------------
-- Buffear flow: the Cast button moves on class by class, a second press
-- doesn't recast the same class, and running out of symbols doesn't hide
-- the classes that can still be done.
----------------------------------------------------------------------
print("\n=== Buffear cast flow ===")
local flowFail = false
local function check16(cond, okmsg, failmsg)
    if cond then print(okmsg .. " -- OK") else flowFail = true; print("FAIL: " .. failmsg) end
end

local fl = {
    token = MOCK_PLAYER_CLASS_TOKEN, raid = MOCK_RAID_SIZE, over = MOCK_RAID_CLASS_OVERRIDE, time = MOCK_TIME,
    count = GetItemCount, name = UnitName, conn = UnitIsConnected, buff = UnitBuff, range = IsSpellInRange,
    assign = BuffBlessCharDB and BuffBlessCharDB.assign, mainShown = BuffBlessMainFrame._shown, tab = BuffBless.UI.activeTab,
    power = UnitPower, gsi = GetSpellInfo,
}
local flClasses = { [1]="WARRIOR",[2]="WARRIOR",[3]="MAGE",[4]="MAGE",[5]="WARLOCK",[6]="PRIEST",[7]="PRIEST",[8]="HUNTER",[9]="ROGUE",[10]="DRUID" }
local flSymbols, flBuffs, flOffline = 30, {}, {}
MOCK_PLAYER_CLASS_TOKEN = "PALADIN"
MOCK_RAID_SIZE = 10
MOCK_RAID_CLASS_OVERRIDE = flClasses
GetItemCount = function(id) if id == 21177 then return flSymbols end return 0 end
UnitName = function(u) local n = u:match("^raid(%d+)$"); return n and ("Raider" .. n) or "TestPlayer" end
UnitIsConnected = function(u) return not flOffline[u] end
local flMana -- nil = the client reports no mana (feature inert); set per scenario below
UnitPower = function(_, kind) if kind == 0 then return flMana end end
local FL_COSTS = { [25894] = 1000, [25782] = 1000, [25898] = 1000, [25899] = 1000, [19742] = 400, [19740] = 400, [20217] = 400, [20911] = 400 }
GetSpellInfo = function(id)
    local name, rank, icon = fl.gsi(id)
    return name, rank, icon, FL_COSTS[id], nil, 0
end
IsSpellInRange = function() return 1 end
UnitBuff = function(unit, index)
    local list = {}
    for name, exp in pairs(flBuffs[unit] or {}) do list[#list + 1] = { name, exp } end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    local b = list[index]
    if not b then return nil end
    return b[1], nil, "Interface\\Icons\\Spell_Holy_Test", 1, nil, 1800, b[2], "player"
end
local flAura
for _, e in ipairs(ALL_FRAMES) do if e.frame._events and e.frame._events.UNIT_AURA then flAura = e.frame end end
local flPart = BuffBlessUI.part
local TL = BuffBless.L

BuffBless.MarkVariablesLoaded()
BuffBless.EnsureDB()
BuffBlessMainFrame:Show(); flPart:Show(); BuffBless.UI.activeTab = 1

local function flReset(assign, symbols)
    BuffBlessCharDB.assign = assign
    BuffBlessCharDB.normal = {}
    flBuffs, flOffline, flSymbols = {}, {}, symbols
    BuffBlessScanCache, BuffBlessLastSeen = nil, {}
    MOCK_TIME = MOCK_TIME + 100
    flAura._scripts.OnEvent(flAura, "RAID_ROSTER_UPDATE")
    BuffBlessUI.updatePart(); BuffBlessUI.refreshCastAttributes()
end
local function flClassOf(unit) return flClasses[tonumber(unit:match("^raid(%d+)$"))] end
-- What the game does on a click: cast, apply the buff (greater = whole class), then PostClick fires.
local function flPress(applyBuff)
    local spell, unit = BuffBlessPartCast._attrs.spell, BuffBlessPartCast._attrs.unit
    if not spell or not unit then return nil end
    local class, greater = flClassOf(unit), spell:find("^Greater") ~= nil
    if applyBuff ~= false then
        for i = 1, MOCK_RAID_SIZE do
            local u = "raid" .. i
            if flClasses[i] == class and (greater or u == unit) then
                flBuffs[u] = flBuffs[u] or {}
                flBuffs[u][spell] = MOCK_TIME + (greater and 1800 or 600)
                flAura._scripts.OnEvent(flAura, "UNIT_AURA", u)
            end
        end
    end
    if greater then flSymbols = flSymbols - 1 end
    if flMana then flMana = flMana - (greater and 1000 or 400) end
    BuffBlessUI.onCastClicked()
    return class, spell
end
-- A refresh, plus the "next frame" tick that actually shows the Cast button (AfterFrame).
-- AfterFrame's internal frame is found once, by queueing a probe callback and seeing
-- which unnamed frame runs it.
fl.update = function()
    BuffBlessUI.updatePart(); BuffBlessUI.refreshCastAttributes()
    if not fl.tickFrame then
        local probed = false
        BuffBless.AfterFrame(function() probed = true end)
        for _, e in ipairs(ALL_FRAMES) do
            local f = e.frame
            if not probed and e.frameType == "Frame" and e.name == nil and f._shown and f._scripts.OnUpdate then
                pcall(f._scripts.OnUpdate, f)
                if probed then fl.tickFrame = f end
            end
        end
    else
        fl.tickFrame._scripts.OnUpdate(fl.tickFrame)
    end
end
local function flSecond() MOCK_TIME = MOCK_TIME + 1.1; fl.update() end
local plan5 = { WARRIOR = 3, MAGE = 2, WARLOCK = 1, PRIEST = 3, HUNTER = 2 }

-- S1: five classes, everything available: one cast per class, then "All covered".
flReset(plan5, 30)
local seen, order = {}, {}
for _ = 1, 8 do
    local class = flPress()
    if not class then break end
    order[#order + 1] = class
    seen[class] = (seen[class] or 0) + 1
    flSecond()
end
local repeated = false
for _, n in pairs(seen) do if n > 1 then repeated = true end end
check16(#order == 5 and not repeated, "five classes take five casts, none repeated (" .. table.concat(order, ",") .. ")", "bad cast order: " .. table.concat(order, ","))
check16(flPart.primary.title._text == TL["All covered"] and BuffBlessPartCast._attrs.spell == nil, "afterwards it says all covered and the button is empty", "end state wrong: " .. tostring(flPart.primary.title._text))

-- S2: pressing Cast again right away does NOT recast the same class.
flReset(plan5, 30)
local firstClass = flPress()
local nextUnit = BuffBlessPartCast._attrs.unit
check16(nextUnit and flClassOf(nextUnit) ~= firstClass, "right after a press the button already points at the next class", "second press would target " .. tostring(nextUnit and flClassOf(nextUnit)) .. " again")

-- S3: only one class in the plan: shows 'Casting...', not 'All covered'; the lock expires if nothing landed.
flReset({ WARRIOR = 3 }, 30)
flPress(false) -- the cast didn't land yet (buff not applied)
check16(BuffBlessPartCast._attrs.spell == nil and flPart.primary.status.text._text == TL["Casting..."], "while the cast is in progress: button idle and 'Casting...'", "in-progress state wrong: " .. tostring(flPart.primary.detail._text))
check16(flPart.primary.title._text ~= TL["All covered"], "it does not claim everything is covered", "showed 'All covered' too early")
MOCK_TIME = MOCK_TIME + 3
BuffBlessUI.updatePart(); BuffBlessUI.refreshCastAttributes()
check16(BuffBlessPartCast._attrs.spell ~= nil and flClassOf(BuffBlessPartCast._attrs.unit) == "WARRIOR", "if the cast never landed, the button comes back after 2.5s", "button did not return after the lock expired")

-- S4: running out of symbols keeps the doable classes reachable.
flReset(plan5, 2)
local casts4, classes4 = 0, {}
for _ = 1, 8 do
    local class, spell = flPress()
    if not class then break end
    casts4 = casts4 + 1
    classes4[class] = (classes4[class] or 0) + 1
    flSecond()
end
local dup4 = false
for _, n in pairs(classes4) do if n > 1 then dup4 = true end end
check16(classes4.WARLOCK and classes4.HUNTER and not dup4 and casts4 == 4,
        "with 2 symbols: 2 greater, then the single-member classes get the minor, no class twice", "wrong sequence with scarce symbols (casts=" .. casts4 .. ", dup=" .. tostring(dup4) .. ")")
check16(string.find(flPart.primary.status.text._text or "", TL["No Symbol of Kings"], 1, true), "only then does it say there are no symbols left", "final message: " .. tostring(flPart.primary.detail._text))

-- S5: no symbols at all and three classes waiting: one clear summary.
flReset({ WARRIOR = 3, MAGE = 2, PRIEST = 3 }, 0)
check16(flPart.primary.status.text._text == string.format(TL["No Symbol of Kings · %d classes waiting"], 3), "no symbols: a summary of how many classes are waiting", "summary text: " .. tostring(flPart.primary.detail._text))

-- S6: mana. Five greater blessings cost 5000; the paladin starts with 2500.
flMana = 2500
flReset(plan5, 30)
check16(flPart.manaText._text == string.format(TL["Mana: %d / needs ~%d"], 2500, 5000), "the page shows mana against what it takes to finish", "mana text: " .. tostring(flPart.manaText._text))
flPress(); flSecond()
flPress(); flSecond()
check16(flMana == 500 and BuffBlessPartCast._attrs.spell == nil, "with 500 mana left the button is empty instead of failing to cast", "button still armed with " .. tostring(BuffBlessPartCast._attrs.spell))
check16(string.find(flPart.primary.status.text._text or "", string.format(TL["not enough mana (%d/%d)"], 500, 1000), 1, true), "it says why: not enough mana (500/1000)", "detail: " .. tostring(flPart.primary.detail._text))
check16(flPart.manaText._text == string.format(TL["Mana: %d / needs ~%d"], 500, 3000), "the mana line now shows 500 / ~3000", "mana text: " .. tostring(flPart.manaText._text))
flMana = 5000
flSecond()
check16(BuffBlessPartCast._attrs.spell ~= nil and flClassOf(BuffBlessPartCast._attrs.unit) == "PRIEST", "once mana is back it continues with the next class", "did not resume: " .. tostring(BuffBlessPartCast._attrs.spell))
-- The cheaper spell still goes first when only that one is affordable.
flReset({ WARRIOR = 3, WARLOCK = 1 }, 0) -- no symbols: warrior can't be done, warlock gets the 400-mana minor
flMana = 450
flSecond()
check16(BuffBlessPartCast._attrs.spell == "Blessing of Wisdom", "with scarce mana and no symbols the affordable cast is still offered", "offered: " .. tostring(BuffBlessPartCast._attrs.spell))
flMana = nil

-- S7: the status pill and the always-visible Cast button.
do
local function pillText() return flPart.primary.status.text._text end
local function dim() return BuffBlessPartCast._shown and BuffBlessPartCast._attrs.spell == nil and BuffBlessPartCast._alpha == 0.55 end
flMana = nil
flReset(plan5, 30)
fl.update()
check16(not flPart.primary.status._shown and BuffBlessPartCast._shown and BuffBlessPartCast._alpha == 1, "a castable task needs no pill: just an armed 'Next' button", "ready state: pill shown=" .. tostring(flPart.primary.status._shown) .. " button shown=" .. tostring(BuffBlessPartCast._shown))
check16(flPart.primary.title._text == TL["Choose who to bless"] and string.find(flPart.primary.detail._text or "", "pick one", 1, true), "the card asks you to choose and counts who is missing", "card: " .. tostring(flPart.primary.title._text) .. " / " .. tostring(flPart.primary.detail._text))

-- a druid (or any non-paladin) only reads the group: no "pick one", and no pill covering the detail line
MOCK_PLAYER_CLASS_TOKEN = "DRUID"
BuffBlessScanCache = nil
fl.update()
check16(flPart.primary.title._text == TL["Group coverage"] and not string.find(flPart.primary.detail._text or "", "elige", 1, true),
    "a non-paladin's card reads 'Group coverage' and never asks to pick", "card: " .. tostring(flPart.primary.title._text) .. " / " .. tostring(flPart.primary.detail._text))
check16(not flPart.primary.status._shown and flPart.primary.detail._shown, "and nothing is drawn over its detail line", "pill shown=" .. tostring(flPart.primary.status._shown) .. " detail shown=" .. tostring(flPart.primary.detail._shown))
check16(flPart.coverageHeader._text == "", "the 'click a player to cast' header is hidden for a non-paladin", "header: " .. tostring(flPart.coverageHeader._text))
MOCK_PLAYER_CLASS_TOKEN = "PALADIN"
BuffBlessScanCache = nil
fl.update()

flReset({ WARRIOR = 3 }, 30)
flPress(false); fl.update()
check16(pillText() == TL["Casting..."] and dim(), "while casting: gold pill, button still on screen but dimmed", "casting state: pill=" .. tostring(pillText()) .. " dim=" .. tostring(dim()))
check16(BuffBlessPartCast.label._text == TL["Next"], "the dimmed button keeps its 'Cast' label", "label: " .. tostring(BuffBlessPartCast.label._text))

flReset({ WARRIOR = 3, MAGE = 2, PRIEST = 3 }, 0)
fl.update()
check16(string.find(pillText() or "", TL["No Symbol of Kings"], 1, true) and dim(), "no symbols: warning pill and a dimmed button", "no-symbol state: pill=" .. tostring(pillText()))
check16(not flPart.primary.detail._shown, "while the pill has a warning it takes the detail line's place", "detail still shown under the pill")

flMana = 100
flReset({ WARRIOR = 3 }, 30)
fl.update()
check16(string.find(pillText() or "", string.format(TL["not enough mana (%d/%d)"], 100, 1000), 1, true) and dim(), "no mana: red pill with the numbers and a dimmed button", "no-mana state: pill=" .. tostring(pillText()))
flMana = nil

flReset({ WARRIOR = 3 }, 30)
flOffline.raid1, flOffline.raid2 = true, true
BuffBlessScanCache = nil
flAura._scripts.OnEvent(flAura, "RAID_ROSTER_UPDATE")
fl.update()
check16(string.find(pillText() or "", "Can't cast", 1, true) or string.find(pillText() or "", TL["Can't cast: %s"]:gsub("%%s.*", ""), 1, true), "blocked (everyone offline): a 'can't cast' pill", "blocked state: pill=" .. tostring(pillText()))
flOffline = {}

flReset({ WARRIOR = 3 }, 30)
flPress(); flSecond()
check16(BuffBlessPartCast._shown and BuffBlessPartCast.label._text == TL["Nothing to cast"] and BuffBlessPartCast._attrs.spell == nil, "all covered: the button stays, dimmed, saying 'Nothing to cast'", "covered state: label=" .. tostring(BuffBlessPartCast.label._text))
check16(not flPart.primary.status._shown and flPart.primary.detail._shown, "and the pill is hidden, with the detail line back", "pill still visible: " .. tostring(pillText()))
check16(not flPart.idleButton._shown, "the old disabled placeholder button is not shown at the same time", "idle button visible")

-- The monitor grid: with a plan it always shows (even one class), with no plan there is no header.
flReset({ WARRIOR = 3 }, 30)
fl.update()
check16(flPart.coverageHeader._shown and flPart.gridRows[1]._shown and not flPart.gridRows[2]._shown, "one class only: the grid header and a single class row", "grid with one class: header=" .. tostring(flPart.coverageHeader._shown))
flReset({}, 30)
fl.update()
check16(not flPart.coverageHeader._shown and not flPart.gridRows[1]._shown, "no plan: no grid header and no rows", "grid shown with no plan")
flReset(plan5, 30)
fl.update()
check16(flPart.coverageHeader._shown, "several classes: the grid header is shown", "grid header missing with several classes")

-- Footer resource bar: symbol icon + count, mana bar that is always there while mana is known.
flMana = 2500
flReset(plan5, 30)
fl.update()
check16(flPart.manaBar._shown and flPart.manaText._text == string.format(TL["Mana: %d / needs ~%d"], 2500, 5000), "the mana bar shows mana against what is needed", "mana bar: shown=" .. tostring(flPart.manaBar._shown) .. " text=" .. tostring(flPart.manaText._text))
check16(flPart.manaBar.fill._w == 118 and flPart.manaBar.marker._shown, "its fill is half full (2500 of 5000) and the marker is on", "fill width=" .. tostring(flPart.manaBar.fill._w) .. " marker=" .. tostring(flPart.manaBar.marker._shown))
flMana = 100
fl.update()
check16(flPart.manaBar.fill._w < 20, "with 100 mana the fill is nearly empty", "fill width=" .. tostring(flPart.manaBar.fill._w))
flMana = 2500
flReset({ WARRIOR = 3 }, 30)
flPress(); flSecond(); flSecond()
check16(flPart.manaBar._shown and flPart.manaText._text == string.format(TL["Mana: %d"], flMana), "with everything covered the mana bar stays, showing just your mana", "covered mana text: " .. tostring(flPart.manaText._text))
flMana = nil
fl.update()
check16(not flPart.manaBar._shown, "if the client reports no mana, the bar is hidden", "bar still shown without mana")
check16(string.find(flPart.symbolText._text or "", "30", 1, true) or string.find(flPart.symbolText._text or "", "29", 1, true), "the symbol counter keeps its number next to the icon", "symbol text: " .. tostring(flPart.symbolText._text))

-- Status pill icons, and the mana maximum shown when nothing is pending.
flMana = nil
flReset(plan5, 30)
fl.update()
check16(not flPart.primary.status._shown, "a ready task shows no pill, so no check mark either", "ready pill shown")
flMana = 100
fl.update()
check16(flPart.primary.status.icon._shown and string.find(flPart.primary.status.icon._texture or "", "ReadyCheck-NotReady", 1, true), "a blocked pill (no mana) carries a cross", "blocked icon: " .. tostring(flPart.primary.status.icon._texture))
flMana = 2500
flReset({ WARRIOR = 3 }, 30)
flPress(); flSecond(); flSecond()
check16(not flPart.primary.status._shown, "all covered: no pill, so no icon either", "pill visible when covered")
UnitPowerMax = function() return 6000 end
flMana = 316
fl.update()
check16(flPart.manaText._text == string.format(TL["Mana: %d / %d"], 316, 6000), "nothing pending: the mana bar shows your mana and the maximum", "mana text: " .. tostring(flPart.manaText._text))
UnitPowerMax = nil
flMana = nil

-- Monitor grid: a row per plan class, a cell per player, a secure button over each cell.
;(function()
local function shownCells()
    local n = 0
    for _, c in ipairs(flPart.cells) do if c._shown then n = n + 1 end end
    return n
end
local function cellOf(unit) -- the visible cell whose button targets this unit
    for i, b in ipairs(flPart.cellButtons) do
        if b._attrs.unit == unit and b.active then return flPart.cells[i], b end
    end
end
flReset(plan5, 30)
fl.update()
local rowsShown = 0
for _, r in ipairs(flPart.gridRows) do if r._shown then rowsShown = rowsShown + 1 end end
check16(rowsShown == 5 and shownCells() == 8, "plan5 on a 10-player group: 5 class rows and 8 player cells (classes without a plan are left out)", "rows=" .. rowsShown .. " cells=" .. shownCells())
check16(flPart.cells[1].status._text == TL["Missing"], "an unbuffed player's cell says 'Missing'", "status: " .. tostring(flPart.cells[1].status._text))
local whyLine
for _, line in ipairs(flPart.cells[1].tipLines or {}) do if line.text:find(TL["Why: %s"]:gsub("%%s.*", ""), 1, true) then whyLine = line.text end end
check16(whyLine and whyLine:find(TL["never had it"], 1, true), "the tooltip of a missing cell says why (never had it)", "tooltip: " .. tostring(whyLine))
check16(flPart.cells[1]._w == 104, "a group of 10 or fewer gets the large cells", "cell width " .. tostring(flPart.cells[1]._w))

-- who gets what: left click is the greater blessing on that player, right click the minor one
local cell1, btn1 = cellOf("raid1")
check16(btn1 and btn1._attrs.spell1 == "Greater Blessing of Kings" and btn1._attrs.spell2 == "Blessing of Kings" and btn1._attrs.type1 == "spell" and btn1._shown,
    "raid1's button: left = Greater Kings, right = Kings, on screen", "raid1 button: " .. tostring(btn1 and btn1._attrs.spell1) .. "/" .. tostring(btn1 and btn1._attrs.spell2))
local _, btn2 = cellOf("raid2")
check16(btn2 and btn2 ~= btn1 and btn2._attrs.unit == "raid2", "another warrior has its own button, so the player is the user's choice", "no separate button for raid2")

-- a click on a greater blessing is "in progress" for the whole class; once it lands, the cells show the time
flPress(false) -- the cast did not land yet
BuffBlessUI.onCellClicked(btn1, "LeftButton")
check16(flPart.cells[1].status._text == TL["Casting..."], "after a greater click the class cells show 'Casting...'", "status: " .. tostring(flPart.cells[1].status._text))
MOCK_TIME = MOCK_TIME + 3
fl.update()
check16(flPart.cells[1].status._text == TL["Missing"], "if it never lands the cell goes back to 'Missing'", "status: " .. tostring(flPart.cells[1].status._text))
flBuffs.raid1 = { ["Greater Blessing of Kings"] = MOCK_TIME + 1800 }
flBuffs.raid2 = { ["Greater Blessing of Kings"] = MOCK_TIME + 1800 }
BuffBlessScanCache = nil
flAura._scripts.OnEvent(flAura, "UNIT_AURA", "raid1")
fl.update()
check16(flPart.cells[1].status._text:match("^%d+:%d%d$") ~= nil, "a player with the greater blessing shows the time left", "status: " .. tostring(flPart.cells[1].status._text))
local _, btn1b = cellOf("raid1")
check16(btn1b ~= nil, "and can still be clicked (to rebuff early)", "covered player has no button")

-- a dead or offline player gets no button; out of range keeps one but is marked
flReset(plan5, 30)
flOffline.raid3 = true
BuffBlessScanCache = nil
flAura._scripts.OnEvent(flAura, "RAID_ROSTER_UPDATE")
fl.update()
local offCell, offBtn = cellOf("raid3")
check16(not offBtn, "an offline player's cell has no cast button", "offline player has a button")
local sawOffline = false
for _, c in ipairs(flPart.cells) do if c._shown and c.status._text == TL["Offline"] then sawOffline = true end end
check16(sawOffline, "and says 'Offline'", "no cell says Offline")
flOffline = {}

-- no symbols: the left click falls back to the minor blessing
flReset(plan5, 0)
fl.update()
local _, noSym = cellOf("raid1")
check16(noSym and noSym._attrs.spell1 == "Blessing of Kings", "without symbols the left click is the minor blessing", "spell1: " .. tostring(noSym and noSym._attrs.spell1))

-- exceptions get their own row, with both clicks on the minor blessing
flReset(plan5, 30)
BuffBlessCharDB.normal = { Raider5 = 2 }
BuffBlessScanCache = nil
fl.update()
local excRow
for _, r in ipairs(flPart.gridRows) do if r._shown and r.className._text == TL["Exceptions"] then excRow = r end end
check16(excRow ~= nil and shownCells() == 9, "an exception adds a row and a cell", "exception row: " .. tostring(excRow) .. " cells=" .. shownCells())
local lastBtn
for i, b in ipairs(flPart.cellButtons) do if b.active and flPart.cells[i].icon._shown then lastBtn = b end end
check16(lastBtn and lastBtn._attrs.unit == "raid5" and lastBtn._attrs.spell1 == lastBtn._attrs.spell2 and lastBtn._attrs.spell1:find("^Blessing"), "its button casts the minor blessing on that player with either click", "exception button: " .. tostring(lastBtn and lastBtn._attrs.spell1))
BuffBlessCharDB.normal = {}

-- a raid gets compact cells and every player still has one
local savedSize = MOCK_RAID_SIZE
MOCK_RAID_SIZE = 25
flReset(plan5, 30)
fl.update()
check16(flPart.cells[1]._w == 62 and shownCells() > 8, "a raid of 25 switches to compact cells", "cell width " .. tostring(flPart.cells[1]._w) .. " cells=" .. shownCells())
MOCK_RAID_SIZE = savedSize
flReset(plan5, 30)
fl.update()

-- Mi plan lists the classes in the group first, with their head count
BuffBlessUI.updatePlan()
local planRows = BuffBlessUI.plan.rows
local function planY(class) return rawget(planRows[class], "_point")[3] end
check16(planY("DRUID") > planY("PALADIN"), "Mi plan: a class in the group (Druid) is listed above one that is not (Paladin)", "druid y=" .. tostring(planY("DRUID")) .. " paladin y=" .. tostring(planY("PALADIN")))
check16(planRows.WARRIOR.name._text:find("2", 1, true) and planRows.WARRIOR.name._text:find("·", 1, true), "and shows how many there are ('Warrior · 2')", "name: " .. tostring(planRows.WARRIOR.name._text))
check16(planRows.PALADIN.name._text == BuffBless.PLAN_LABELS.PALADIN, "a class with nobody in the group keeps just its name", "name: " .. tostring(planRows.PALADIN.name._text))

-- OPENING AND CLOSING IN COMBAT. The window is an ordinary frame; only the cast buttons are secure, and
-- only secure code can show or hide them in combat. So the "x" and a key binding are secure toggles.
local function runPostClick(button) for _, fn in ipairs((rawget(button, "_hooks") or {}).PostClick or {}) do fn(button) end end
local secureClose, secureToggle = BuffBlessSecureClose, BuffBlessToggleSecure
check16(secureClose and tostring(secureClose._attrs._onclick):find(":Hide()", 1, true), "the window has a secure 'x' whose snippet hides the cast host", "secure close: " .. tostring(secureClose and secureClose._attrs._onclick))
check16(secureToggle and tostring(secureToggle._attrs._onclick):find("IsShown", 1, true), "and a secure toggle for the key binding", "secure toggle: " .. tostring(secureToggle and secureToggle._attrs._onclick))
BuffBlessMainFrame:Show(); BuffBlessCastHost:Hide() -- the snippet has just hidden the host
runPostClick(secureClose)
check16(not BuffBlessMainFrame._shown, "clicking the secure 'x' closes the window to match", "window still open")
BuffBlessCastHost:Hide(); BuffBlessMainFrame:Show()
runPostClick(secureToggle) -- the snippet left the host hidden: the toggle means "close"
check16(not BuffBlessMainFrame._shown, "the key binding closes the window when the host went down", "window still open")
BuffBlessCastHost:Show() -- the snippet has just shown the host: the toggle means "open"
runPostClick(secureToggle)
check16(BuffBlessMainFrame._shown, "and opens it when the host came up", "window still closed")
BuffBlessCastHost:Show(); BuffBlessMainFrame:Show()

-- an ordinary close (Esc, slash, HUD) in combat with the cast buttons up is refused and explained
local realCombat = InCombatLockdown
InCombatLockdown = function() return true end
local printedBefore = #printed
BuffBlessMainFrame._scripts.OnHide()
check16(printed[#printed] and #printed > printedBefore and printed[#printed]:find(TL["In combat, close the window with its x or with the BuffBless key"], 1, true), "in combat an ordinary close with the cast buttons up is refused with a hint", "last chat line: " .. tostring(printed[#printed]))
BuffBless.UI.closingSecure = true
printedBefore = #printed
BuffBlessMainFrame._scripts.OnHide()
check16(#printed == printedBefore, "but the secure 'x' path closes without complaint", "complained: " .. tostring(printed[#printed]))
BuffBless.UI.closingSecure = false
BuffBlessCastHost:Hide()
printedBefore = #printed
BuffBlessMainFrame._scripts.OnHide()
check16(#printed == printedBefore, "and with the host already down any close is fine", "complained: " .. tostring(printed[#printed]))
BuffBlessCastHost:Show()
-- tabs: the cast buttons stay over Buffear in combat, so the window doesn't switch away
BuffBless.UI.activeTab = 1
BuffBless.UI.SelectTab(2)
check16(BuffBless.UI.activeTab == 1, "in combat the window stays on Buffear", "tab switched to " .. tostring(BuffBless.UI.activeTab))
InCombatLockdown = realCombat
BuffBless.UI.SelectTab(1)

-- IN COMBAT THE GRID KEEPS ITS LAYOUT: nothing is shown, hidden, moved, resized or re-aimed (the secure
-- buttons over the cells couldn't follow), only colors and texts are repainted.
flReset(plan5, 30)
fl.update()
local snap = {}
for i, c in ipairs(flPart.cells) do snap[i] = { shown = c._shown, unit = flPart.cellButtons[i]._attrs.unit, spell1 = flPart.cellButtons[i]._attrs.spell1 } end
local touched = 0
local function trap(frame)
    for _, name in ipairs({ "Show", "Hide", "SetPoint", "ClearAllPoints", "SetWidth", "SetHeight", "SetAttribute" }) do
        local original = frame[name]
        rawset(frame, name, function(self, ...) touched = touched + 1; return original(self, ...) end)
    end
end
for _, c in ipairs(flPart.cells) do trap(c) end
for _, b in ipairs(flPart.cellButtons) do trap(b) end
InCombatLockdown = function() return true end
local realDead = UnitIsDeadOrGhost
UnitIsDeadOrGhost = function(u) return u == "raid1" end
BuffBlessScanCache = nil
fl.update(); fl.update()
check16(touched == 0, "in combat the update never shows, hides, moves, resizes or re-aims a cell or its button", "protected-style calls in combat: " .. tostring(touched))
local deadCell = cellOf("raid1")
check16(deadCell and deadCell.status._text == TL["Dead"], "but the cell still repaints: raid1 is now 'Dead'", "status: " .. tostring(deadCell and deadCell.status._text))
local same = true
for i, c in ipairs(flPart.cells) do
    if c._shown ~= snap[i].shown or flPart.cellButtons[i]._attrs.unit ~= snap[i].unit or flPart.cellButtons[i]._attrs.spell1 ~= snap[i].spell1 then same = false end
end
check16(same, "and every cell keeps its player and spell, so a click still casts on the right unit", "a cell or button changed in combat")
check16(flPart.combat._text == TL["In combat"], "the footer says 'In combat' while the group is the same", "footer: " .. tostring(flPart.combat._text))
MOCK_RAID_SIZE = MOCK_RAID_SIZE - 5
BuffBlessScanCache = nil
flAura._scripts.OnEvent(flAura, "RAID_ROSTER_UPDATE")
fl.update()
check16(touched == 0 and flPart.combat._text == TL["In combat · list updates after"], "if the group changes mid-fight nothing moves and the footer says the list updates after", "touched=" .. touched .. " footer=" .. tostring(flPart.combat._text))
InCombatLockdown = realCombat
UnitIsDeadOrGhost = realDead
MOCK_RAID_SIZE = MOCK_RAID_SIZE + 5
for _, c in ipairs(flPart.cells) do for _, n in ipairs({ "Show", "Hide", "SetPoint", "ClearAllPoints", "SetWidth", "SetHeight", "SetAttribute" }) do rawset(c, n, nil) end end
for _, b in ipairs(flPart.cellButtons) do for _, n in ipairs({ "Show", "Hide", "SetPoint", "ClearAllPoints", "SetWidth", "SetHeight", "SetAttribute" }) do rawset(b, n, nil) end end
BuffBlessScanCache = nil
flAura._scripts.OnEvent(flAura, "RAID_ROSTER_UPDATE")
fl.update()
check16(shownCells() == 8 and flPart.combat._text == TL["Out of combat"], "out of combat the grid is rebuilt for the current group", "cells=" .. shownCells() .. " footer=" .. tostring(flPart.combat._text))

-- closing the window on Buffear leaves the cell buttons shown (castHost hides them in bulk), so a
-- window opened during combat through the secure toggle comes up with buttons to click
local shownBefore = 0
for _, b in ipairs(flPart.cellButtons) do if b._shown then shownBefore = shownBefore + 1 end end
BuffBless.UI.HideAllCastButtons()
local shownAfter = 0
for _, b in ipairs(flPart.cellButtons) do if b._shown then shownAfter = shownAfter + 1 end end
check16(shownBefore > 0 and shownAfter == shownBefore, "closing on Buffear keeps the cell buttons for a combat reopen", "before=" .. shownBefore .. " after=" .. shownAfter)
-- leaving the tab does hide them: they would sit over another page
local savedTab = BuffBless.UI.activeTab
BuffBless.UI.activeTab = 2
BuffBless.UI.HideAllCastButtons()
local anyShown = false
for _, b in ipairs(flPart.cellButtons) do if b._shown then anyShown = true end end
check16(not anyShown, "leaving the tab hides the cell buttons", "a cell button stayed on screen")
BuffBless.UI.activeTab = savedTab
BuffBlessUI.updatePart()
end)()

end

flMana = nil

MOCK_PLAYER_CLASS_TOKEN, MOCK_RAID_SIZE, MOCK_RAID_CLASS_OVERRIDE, MOCK_TIME = fl.token, fl.raid, fl.over, fl.time
UnitPower, GetSpellInfo = fl.power, fl.gsi
GetItemCount, UnitName, UnitIsConnected, UnitBuff, IsSpellInRange = fl.count, fl.name, fl.conn, fl.buff, fl.range
BuffBlessCharDB.assign = fl.assign or {}
BuffBlessMainFrame._shown, BuffBless.UI.activeTab = fl.mainShown, fl.tab
BuffBlessScanCache, BuffBlessLastSeen = nil, {}
if flowFail then
    print("\nRESULT (buffear cast flow): FAIL")
    anyError = true
else
    print("\nRESULT (buffear cast flow): PASS")
end

if anyError then
    print("\n=== OVERALL: FAIL ===")
    os.exit(1)
else
    print("\n=== OVERALL: PASS ===")
end
