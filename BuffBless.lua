local ADDON_NAME = "BuffBless"
local ADDON_VERSION = "0.1.0"

BuffBlessDB = BuffBlessDB or {}
BuffBlessDB.version = BuffBlessDB.version or 1

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99BuffBless|r " .. tostring(msg))
end

local function GetRoster()
    local roster = {}
    local numRaid = GetNumRaidMembers()
    local numParty = GetNumPartyMembers()

    if numRaid > 0 then
        for i = 1, numRaid do
            local name, _, subgroup, level, class, fileName, zone, online, isDead = GetRaidRosterInfo(i)
            if name then
                roster[#roster + 1] = {
                    name = name,
                    class = class,
                    fileName = fileName,
                    subgroup = subgroup,
                    level = level,
                    online = online,
                    isDead = isDead,
                    unit = "raid" .. i,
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
        }
        for i = 1, numParty do
            local unit = "party" .. i
            local _, class = UnitClass(unit)
            roster[#roster + 1] = {
                name = UnitName(unit),
                class = class,
                fileName = class,
                unit = unit,
            }
        end
    else
        local _, class = UnitClass("player")
        roster[#roster + 1] = {
            name = UnitName("player"),
            class = class,
            fileName = class,
            unit = "player",
        }
    end

    return roster
end

local main = CreateFrame("Frame", "BuffBlessMainFrame", UIParent)
main:SetWidth(380)
main:SetHeight(230)
main:SetPoint("CENTER")
main:SetFrameStrata("DIALOG")
main:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
main:SetMovable(true)
main:EnableMouse(true)
main:RegisterForDrag("LeftButton")
main:SetScript("OnDragStart", main.StartMoving)
main:SetScript("OnDragStop", main.StopMoving)
main:SetClampedToScreen(true)
main:Hide()

local title = main:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -16)
title:SetText("BuffBless " .. ADDON_VERSION)

local subtitle = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
subtitle:SetPoint("TOP", title, "BOTTOM", 0, -6)
subtitle:SetText("Paladin buffs for 3.3.5a")

main.count = main:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
main.count:SetPoint("TOP", subtitle, "BOTTOM", 0, -16)
main.count:SetWidth(330)
main.count:SetJustifyH("CENTER")
main.count:SetText("Pulsa 'Escanear raid' o usa /bb scan")

local function ScanRaid()
    local roster = GetRoster()
    local paladins = {}
    for _, p in ipairs(roster) do
        if p.fileName == "PALADIN" then
            paladins[#paladins + 1] = p.name
        end
    end

    local text = string.format("%d jugadores | %d paladines", #roster, #paladins)
    if #paladins > 0 then
        text = text .. ": " .. table.concat(paladins, ", ")
    end

    main.count:SetText(text)
    Print(text)
end

local scanButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
scanButton:SetWidth(150)
scanButton:SetHeight(24)
scanButton:SetPoint("BOTTOM", 0, 48)
scanButton:SetText("Escanear raid")
scanButton:SetScript("OnClick", ScanRaid)

local closeButton = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
closeButton:SetWidth(100)
closeButton:SetHeight(24)
closeButton:SetPoint("BOTTOM", 0, 16)
closeButton:SetText("Cerrar")
closeButton:SetScript("OnClick", function()
    main:Hide()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        Print("cargado v" .. ADDON_VERSION)
    elseif event == "PLAYER_LOGIN" then
        Print("listo. /bb para abrir, /bb scan para escanear.")
    end
end)

SLASH_BUFFBLESS1 = "/bb"
SlashCmdList["BUFFBLESS"] = function(msg)
    msg = string.lower(msg or "")
    msg = string.gsub(msg, "^%s+", "")
    msg = string.gsub(msg, "%s+$", "")

    if msg == "scan" then
        ScanRaid()
    elseif msg == "reset" then
        BuffBlessDB = { version = 1 }
        Print("DB reseteada.")
    else
        if main:IsShown() then
            main:Hide()
        else
            main:Show()
        end
    end
end
