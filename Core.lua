-- Core: constants, saved-variable defaults and small shared helpers.
-- Loads first. Everything other files need is exported on the BuffBless table.
BuffBless = BuffBless or {}
local NS = BuffBless
local L = NS.L

local ADDON_NAME = "BuffBless"
local ADDON_VERSION = GetAddOnMetadata(ADDON_NAME, "Version") or "?"

BINDING_HEADER_BUFFBLESS = "BuffBless"
_G["BINDING_NAME_CLICK BuffBlessPartCast:LeftButton"] = L["Cast Buff"]
_G["BINDING_NAME_CLICK BuffBlessToggleSecure:LeftButton"] = L["Open or close the window"]

local BUFF_ORDER = { 3, 2, 1, 4 } -- Reyes, Poder, Sabiduría, Salvaguardia

local BLESSINGS = {
    [1] = { key = "WISDOM", label = L["Wisdom"], short = L["Wis."], en = "Wisdom", spells = { 19742, 25894 } },
    [2] = { key = "MIGHT", label = L["Might"], short = L["Might"], en = "Might", spells = { 19740, 25782 } },
    [3] = { key = "KINGS", label = L["Kings"], short = L["Kings"], en = "Kings", spells = { 20217, 25898 } },
    [4] = { key = "SANCTUARY", label = L["Sanctuary"], short = L["Sanct."], en = "Sanctuary", spells = { 20911, 25899 } },
}

local CLASS_ORDER = {
    "WARRIOR", "PALADIN", "PRIEST", "DRUID", "DEATHKNIGHT",
    "HUNTER", "MAGE", "WARLOCK", "SHAMAN", "ROGUE",
}

local PLAN_LABELS = {
    WARRIOR = L["Warrior"],
    PALADIN = L["Paladin"],
    PRIEST = L["Priest"],
    DRUID = L["Druid"],
    DEATHKNIGHT = L["Death Knight"],
    HUNTER = L["Hunter"],
    MAGE = L["Mage"],
    WARLOCK = L["Warlock"],
    SHAMAN = L["Shaman"],
    ROGUE = L["Rogue"],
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

local function DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for k, v in pairs(value) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

-- Saved data is per character (BuffBlessCharDB, SavedVariablesPerCharacter).
-- BuffBlessDB is the old account-wide table from versions before 0.32.0; it is
-- only ever READ, to seed a character that has no data of its own yet. It is
-- never written, so every other character can still migrate from it later.
--
-- The client assigns the saved variables only AFTER the files have run, but timers
-- (the HUD's OnUpdate) and the window build can read the DB before that. So until
-- ADDON_LOADED a throwaway table (marked __temp) stands in for it; the client's saved
-- table simply replaces it, and if there is none, the stand-in is dropped and the
-- character is seeded from the old account-wide data instead.
local varsLoaded = false

local function MarkVariablesLoaded()
    varsLoaded = true
end

local function EnsureDB()
    if BuffBlessCharDB == nil or (varsLoaded and BuffBlessCharDB.__temp) then
        if varsLoaded then
            BuffBlessCharDB = type(BuffBlessDB) == "table" and DeepCopy(BuffBlessDB) or {}
        else
            BuffBlessCharDB = { __temp = true }
        end
    end
    BuffBlessCharDB.version = BuffBlessCharDB.version or 1
    BuffBlessCharDB.assign = BuffBlessCharDB.assign or {}
    BuffBlessCharDB.normal = BuffBlessCharDB.normal or {}
    BuffBlessCharDB.normalLastSeen = BuffBlessCharDB.normalLastSeen or {}
    BuffBlessCharDB.prevMine = BuffBlessCharDB.prevMine or {}
    BuffBlessCharDB.hud = BuffBlessCharDB.hud or {}
    BuffBlessCharDB.syncSeq = BuffBlessCharDB.syncSeq or 0
    if BuffBlessCharDB.hud.shown == nil then
        BuffBlessCharDB.hud.shown = true
    end
    -- Keys written by older versions that nothing reads anymore.
    BuffBlessCharDB.mine = nil
    BuffBlessCharDB.mineMigrated = nil
    BuffBlessCharDB.others = nil
end

-- Stand-in table for anything that reads the DB before the saved variables arrive.
EnsureDB()

-- Note: EnsureDB() must NOT run while the file loads. The client assigns the
-- saved BuffBlessCharDB after the file has executed (and before ADDON_LOADED), so a
-- table created at load time is just thrown away, and code that read it would
-- see defaults instead of the player's saved data. Initialisation happens in
-- the ADDON_LOADED/PLAYER_LOGIN handler (and defensively in the entry points).

local CLASS_SET = {}
for _, class in ipairs(CLASS_ORDER) do
    CLASS_SET[class] = true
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

local function CasterName(caster)
    if not caster or caster == "" then
        return L["unknown"]
    end

    if caster == "player" then
        return UnitName("player") or L["you"]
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

    return L["unknown"]
end

local function IsPlayerPaladin()
    local _, class = UnitClass("player")
    return class == "PALADIN"
end

-- Shared with the files loaded after this one.
NS.ADDON_NAME = ADDON_NAME
NS.ADDON_VERSION = ADDON_VERSION
NS.BLESSINGS = BLESSINGS
NS.BUFF_ORDER = BUFF_ORDER
NS.CLASS_ICON_TCOORDS = CLASS_ICON_TCOORDS
NS.CLASS_ICON_TEXTURE = CLASS_ICON_TEXTURE
NS.CLASS_ORDER = CLASS_ORDER
NS.CLASS_SET = CLASS_SET
NS.CasterName = CasterName
NS.EnsureDB = EnsureDB
NS.MarkVariablesLoaded = MarkVariablesLoaded
NS.FormatTime = FormatTime
NS.IsPlayerPaladin = IsPlayerPaladin
NS.PLAN_LABELS = PLAN_LABELS
NS.Print = Print

-- wired-exports-begin
NS.ADDON_NAME = ADDON_NAME
NS.ADDON_VERSION = ADDON_VERSION
NS.BLESSINGS = BLESSINGS
NS.BUFF_ORDER = BUFF_ORDER
NS.CLASS_ICON_TCOORDS = CLASS_ICON_TCOORDS
NS.CLASS_ICON_TEXTURE = CLASS_ICON_TEXTURE
NS.CLASS_ORDER = CLASS_ORDER
NS.CLASS_SET = CLASS_SET
NS.CasterName = CasterName
NS.EnsureDB = EnsureDB
NS.MarkVariablesLoaded = MarkVariablesLoaded
NS.FormatTime = FormatTime
NS.IsPlayerPaladin = IsPlayerPaladin
NS.PLAN_LABELS = PLAN_LABELS
NS.Print = Print
-- wired-exports-end
