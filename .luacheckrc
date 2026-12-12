-- luacheck config for a WoW 3.3.5a (Lua 5.1) addon.
std = "lua51"
max_line_length = false -- UI code has long SetBackdrop/SetText lines

-- Globals this addon defines on purpose (SavedVariables, slash commands,
-- cross-file/debug handles).
globals = {
    "BuffBless", "BuffBlessCharDB",
    "BuffBlessUI", "BuffBlessUIError", "BuffBlessLoaded",
    "BuffBlessLastSeen", "BuffBlessOthers", "BuffBlessScanCache",
    "BuffBlessSpellNameToBuff", "BuffBlessUnitNames",
    "BuffBlessLastBroadcast", "BuffBlessSyncElapsed",
    "BuffBlessSyncEvents", "BuffBlessSyncTicker",
    "BINDING_HEADER_BUFFBLESS",
    "SLASH_BUFFBLESS1", "SLASH_BUFFBLESS2",
    "SlashCmdList", -- we add an entry to Blizzard's table
    "UISpecialFrames", -- we append to Blizzard's table
}

-- Blizzard API / UI globals the addon only reads (3.3.5a client).
read_globals = {
    "BuffBlessDB", -- legacy account-wide saved variables: read once to migrate, never written
    "CreateFrame", "UIParent", "Minimap", "GameTooltip", "DEFAULT_CHAT_FRAME",
    "RAID_CLASS_COLORS", "MAX_RAID_MEMBERS", "tinsert",
    "GetTime", "InCombatLockdown", "GetCursorPosition", "GetAddOnMetadata",
    "UnitName", "UnitClass", "UnitIsDeadOrGhost", "UnitIsConnected",
    "UnitIsVisible", "UnitInRange", "UnitBuff", "GetPlayerInfoByGUID",
    "GetLocale", "UnitPower", "UnitPowerMax", "GetItemIcon", "GetRealmName", "GetNumRaidMembers", "GetNumPartyMembers", "GetRaidRosterInfo",
    "GetSpellInfo", "IsSpellKnown", "IsSpellInRange", "GetItemCount", "GetBindingKey",
    "SendAddonMessage", "RegisterAddonMessagePrefix", "RegisterStateDriver", "SecureHandlerSetFrameRef",
    "SetCVar", "GetCVar", "UnitInBattleground", "geterrorhandler",
}

-- The harness mocks the whole WoW API and pokes at addon internals; it is run,
-- not linted.
exclude_files = { "test_harness.lua" }
