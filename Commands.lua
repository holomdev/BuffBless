-- Slash commands (/buffbless, /bbl).
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local BLESSINGS = NS.BLESSINGS
local BroadcastPlan = NS.BroadcastPlan
local CLASS_SET = NS.CLASS_SET
local CasterName = NS.CasterName
local EnsureDB = NS.EnsureDB
local GetRoster = NS.GetRoster
local Print = NS.Print
local PrintMissing = NS.PrintMissing
local hud = NS.hud
local main = NS.main
-- wired-imports-end
local UI = NS.UI

local function NormalizeToken(token)
    token = token or ""
    token = string.lower(token)
    token = string.gsub(token, "^%s+", "")
    token = string.gsub(token, "%s+$", "")
    return token
end

local function ResolveBuff(token)
    if not token then
        return nil
    end
    local needle = string.lower(token)
    for id, data in pairs(BLESSINGS) do
        if string.lower(data.key) == needle or string.lower(data.en) == needle then
            return id
        end
    end
    return nil
end

local function ResolveClass(token)
    if not token then
        return nil
    end
    local needle = string.upper(token)
    if CLASS_SET[needle] then
        return needle
    end
    return nil
end

local function FindPlayer(playerName)
    if not playerName or playerName == "" then
        return nil
    end
    local needle = string.lower(playerName)
    for _, player in ipairs(GetRoster()) do
        local candidate = string.lower(player.name)
        if candidate == needle then
            return player
        end
        local shortName = string.match(candidate, "^([^%-]+)")
        if shortName == needle then
            return player
        end
    end
    return nil
end

local function HandleAssign(rest)
    local first, second = string.match(rest or "", "^(%S+)%s+(%S+)")
    if not first then
        Print(L["usage: /buffbless assign <buff> <class>"])
        return
    end

    local id = ResolveBuff(first)
    local class = ResolveClass(second)
    if not id then
        id = ResolveBuff(second)
        class = ResolveClass(first)
    end

    if not id then
        Print(L["invalid buff. Use: kings, might, wisdom, sanctuary."])
        return
    end
    if not class then
        Print(L["invalid class. Use: warrior, paladin, priest, druid, deathknight, hunter, mage, warlock, shaman, rogue."])
        return
    end

    BuffBlessCharDB.assign[class] = id
    BroadcastPlan(true)
    if BuffBlessUI and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
    end
    Print(string.format(L["Assigned: %s -> %s (greater)."], class, BLESSINGS[id].label))
end

local function HandleNormal(rest)
    local buffToken, playerName = string.match(rest or "", "^(%S+)%s+(.+)$")
    if not buffToken or not playerName then
        Print(L["usage: /buffbless normal <buff> <player>"])
        return
    end

    local id = ResolveBuff(buffToken)
    if not id then
        Print(L["invalid buff. Use: kings, might, wisdom, sanctuary."])
        return
    end

    playerName = string.gsub(playerName, "^%s+", "")
    playerName = string.gsub(playerName, "%s+$", "")

    local player = FindPlayer(playerName)
    if not player then
        Print(string.format(L["player '%s' not found in party/raid."], playerName))
        return
    end

    BuffBlessCharDB.normal[player.name] = id
    BroadcastPlan(true)
    Print(string.format(L["Normal: %s -> %s (10 min)."], player.name, BLESSINGS[id].label))
    if BuffBlessUI and BuffBlessUI.updatePlan then
        BuffBlessUI.updatePlan()
    end
end

-- Commands that open or switch the window; they can't work if it failed to build.
local NEEDS_WINDOW = {
    [""] = true, normals = true, paladins = true, buffers = true, casters = true,
    rebuff = true, board = true, plan = true, missing = true,
}

local function HandleCommand(raw)
    EnsureDB()
    local cmd, rest = string.match(raw or "", "^(%S*)%s*(.*)$")
    cmd = NormalizeToken(cmd)
    rest = rest or ""

    if BuffBlessUIError and NEEDS_WINDOW[cmd] then
        Print("The window failed to load, so this command is unavailable: " .. BuffBlessUIError)
        return
    end

    if cmd == "" then
        if main:IsShown() then
            main:Hide()
        else
            main:Show()
        end
    elseif cmd == "assign" then
        HandleAssign(rest)
    elseif cmd == "normal" then
        HandleNormal(rest)
    elseif cmd == "normals" then
        UI.SelectTab(2, true)
    elseif cmd == "paladins" then
        UI.SelectTab(3, true)
    elseif cmd == "buffers" or cmd == "casters" then
        UI.SelectTab(3, true)
    elseif cmd == "rebuff" then
        UI.SelectTab(1, true)
    elseif cmd == "hud" then
        EnsureDB()
        BuffBlessCharDB.hud.shown = (BuffBlessCharDB.hud.shown == false)
        if BuffBlessCharDB.hud.shown ~= false then
            hud:Show()
            Print(L["HUD on."])
        else
            hud:Hide()
            Print(L["HUD off."])
        end
    elseif cmd == "board" then
        UI.SelectTab(1, true)
    elseif cmd == "plan" then
        UI.SelectTab(2, true)
    elseif cmd == "missing" then
        UI.SelectTab(3, true)
    elseif cmd == "missingchat" then
        PrintMissing()
    elseif cmd == "clear" and NormalizeToken(rest) ~= "confirm" then
        Print(L["This erases your whole plan and every exception. Type /buffbless clear confirm to proceed."])
    elseif cmd == "clear" then
        BuffBlessCharDB.assign = {}
        BuffBlessCharDB.normal = {}
        BroadcastPlan(true)
        if BuffBlessUI then
            if BuffBlessUI.updatePlan then BuffBlessUI.updatePlan() end
            if BuffBlessUI.updatePart then BuffBlessUI.updatePart() end
            if BuffBlessUI.updateRaid then BuffBlessUI.updateRaid() end
        end
        Print(L["Plan cleared."])
    elseif cmd == "scan" then
        if BuffBlessUI then
            if BuffBlessUI.updatePart then BuffBlessUI.updatePart() end
            if BuffBlessUI.updatePlan then BuffBlessUI.updatePlan() end
            if BuffBlessUI.updateRaid then BuffBlessUI.updateRaid() end
        end
        Print(L["scan updated."])
    elseif cmd == "range" then
        local spellName = GetSpellInfo(20217)
        for _, player in ipairs(GetRoster()) do
            local inRange, checked = UnitInRange(player.unit)
            Print(string.format(
                "%s: UnitInRange=%s checked=%s spell=%s visible=%s",
                player.name,
                tostring(inRange),
                tostring(checked),
                tostring(IsSpellInRange(spellName, player.unit)),
                tostring(UnitIsVisible(player.unit))
            ))
        end
    elseif cmd == "debug" then
        local found = false
        for i = 1, 40 do
            local name, _, _, _, _, _, _, caster = UnitBuff("player", i)
            if not name then
                break
            end
            found = true
            local mapped = BuffBlessSpellNameToBuff[name]
            Print(string.format("%s | %s | %s", name, CasterName(caster), mapped and ("buff " .. mapped.id) or "UNMAPPED"))
        end
        if not found then
            Print("no buffs on player.")
        end
    elseif cmd == "dump" then
        local count = 0
        for class, id in pairs(BuffBlessCharDB.assign or {}) do
            Print(string.format("%s = %s", class, tostring(id)))
            count = count + 1
        end
        Print("assign entries: " .. count)
    elseif cmd == "reset" and NormalizeToken(rest) ~= "confirm" then
        Print(L["This erases your plan and exceptions (HUD, minimap and window positions are kept). Type /buffbless reset confirm to proceed."])
    elseif cmd == "reset" then
        local old = BuffBlessCharDB
        BuffBlessCharDB = {
            version = 1, assign = {}, normal = {}, prevMine = {},
            syncSeq = old.syncSeq or 0,
            hud = old.hud, minimapAngle = old.minimapAngle, window = old.window,
        }
        EnsureDB()
        BroadcastPlan(true)
        if BuffBlessUI then
            if BuffBlessUI.updatePlan then BuffBlessUI.updatePlan() end
            if BuffBlessUI.updatePart then BuffBlessUI.updatePart() end
            if BuffBlessUI.updateRaid then BuffBlessUI.updateRaid() end
        end
        Print(L["DB reset."])
    elseif cmd == "resetpos" then
        BuffBlessCharDB.window = nil
        main:ClearAllPoints()
        main:SetPoint("CENTER")
        Print(L["window centered."])
    elseif cmd == "help" then
        Print(L["Commands:"])
        Print("  /buffbless                      " .. L["open/close"])
        Print("  /buffbless assign <buff> <class>")
        Print("  /buffbless normal <buff> <player>")
        Print("  /buffbless normals")
        Print("  /buffbless paladins")
        Print("  /buffbless buffers")
        Print("  /buffbless hud")
        Print("  /buffbless rebuff")
        Print("  /buffbless plan")
        Print("  /buffbless board")
        Print("  /buffbless missing")
        Print("  /buffbless missingchat")
        Print("  /buffbless clear confirm")
        Print("  /buffbless scan")
        Print("  /buffbless range")
        Print("  /buffbless debug")
        Print("  /buffbless dump")
        Print("  /buffbless resetpos")
        Print("  /buffbless reset confirm")
        Print(L["Buffs:"] .. " kings, might, wisdom, sanctuary")
        Print(L["Classes:"] .. " warrior, paladin, priest, druid, deathknight, hunter, mage, warlock, shaman, rogue")
    else
        Print(L["unknown command. Use /buffbless help."])
    end
end

SLASH_BUFFBLESS1 = "/buffbless"
SLASH_BUFFBLESS2 = "/bbl"
SlashCmdList["BUFFBLESS"] = HandleCommand
