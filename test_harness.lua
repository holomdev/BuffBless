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

local function NewMockFrame(frameType, name)
    local f = setmetatable({ _scripts = {}, _shown = false }, MockFrame)
    if name then
        _G[name] = f
    end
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
UnitBuff = function(...) return nil end

-- Comms / misc
RegisterAddonMessagePrefix = function(...) end
SendAddonMessage = function(...) end
GetTime = function() return 0 end
InCombatLockdown = function() return false end

-- Globals referenced but not relevant to slash-command logic
BINDING_HEADER_BUFFBLESS = nil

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
    print("\nRESULT: FAIL (one or more commands raised a Lua error)")
    os.exit(1)
else
    print("\nRESULT: PASS (all commands executed without raising a Lua error)")
end
