-- Buffear tab: next blessing to cast, coverage per class, cast button.
local NS = BuffBless
local L = NS.L

-- Picks the singular or plural phrase (both are English keys) for a count.
local function Plural(n, one, other)
    return L[n == 1 and one or other]
end
-- wired-imports-begin
local AfterFrame = NS.AfterFrame
local ApplyBox = NS.ApplyBox
local BLESSINGS = NS.BLESSINGS
local CLASS_ORDER = NS.CLASS_ORDER
local COLOR_GOLD = NS.COLOR_GOLD
local COLOR_IDLE = NS.COLOR_IDLE
local FormatTime = NS.FormatTime
local GetScan = NS.GetScan
local IsOutOfRange = NS.IsOutOfRange
local IsPlayerPaladin = NS.IsPlayerPaladin
local NewPage = NS.NewPage
local PLAN_LABELS = NS.PLAN_LABELS
local castHost = NS.castHost
local main = NS.main
-- wired-imports-end
local UI = NS.UI

local COVERAGE_BAR_WIDTH = 190
local MANA_BAR_WIDTH = 240
local SYMBOL_ICON_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"
local SYMBOL_ITEM = 21177 -- Symbol of Kings

local function BuildPartPage()
    local part = NewPage()
    part.pageHeight = 424
    BuffBlessUI.part = part

    part.primary = CreateFrame("Frame", nil, part)
    part.primary:SetPoint("TOPLEFT", 6, -4)
    part.primary:SetPoint("TOPRIGHT", -6, -4)
    part.primary:SetHeight(96)
    ApplyBox(part.primary, 16, 14, 4, { 0.08, 0.07, 0.05, 1 }, COLOR_GOLD)

    part.primary.icon = part.primary:CreateTexture(nil, "ARTWORK")
    part.primary.icon:SetWidth(44)
    part.primary.icon:SetHeight(44)
    part.primary.icon:SetPoint("LEFT", 14, 0)

    part.primary.title = part.primary:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    part.primary.title:SetPoint("TOPLEFT", 72, -14)
    part.primary.title:SetWidth(360)
    part.primary.title:SetText("")

    part.primary.detail = part.primary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.primary.detail:SetPoint("TOPLEFT", 72, -38)
    part.primary.detail:SetWidth(360)
    part.primary.detail:SetText("")

    part.primary.time = part.primary:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    part.primary.time:SetPoint("TOPRIGHT", -14, -14)
    part.primary.time:SetText("")

    part.primary.warning = part.primary:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    part.primary.warning:SetPoint("BOTTOMRIGHT", -14, 44)
    part.primary.warning:SetText(L["NO SYMBOL"])
    part.primary.warning:SetTextColor(1, 0.4, 0.3)
    part.primary.warning:Hide()

    -- Status pill: one short, colored label that says what state the task is in
    -- (ready / casting / waiting on symbols or mana / blocked). The detail line is
    -- left for the target and the numbers.
    part.primary.status = CreateFrame("Frame", nil, part.primary)
    part.primary.status:SetHeight(20)
    part.primary.status:SetPoint("TOP", part.primary.detail, "BOTTOM", 0, -8) -- centered under the detail line
    ApplyBox(part.primary.status, 6, 10, 2, { 0.1, 0.1, 0.1, 1 }, COLOR_IDLE)
    part.primary.status.text = part.primary.status:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    part.primary.status.text:SetPoint("CENTER")
    part.primary.status.icon = part.primary.status:CreateTexture(nil, "OVERLAY")
    part.primary.status.icon:SetWidth(14)
    part.primary.status.icon:SetHeight(14)
    part.primary.status.icon:SetPoint("LEFT", 7, 0)
    part.primary.status.icon:Hide()
    part.primary.status:Hide()

    part.cast = CreateFrame("Button", "BuffBlessPartCast", castHost, "SecureActionButtonTemplate")
    part.cast:SetWidth(170)
    part.cast:SetHeight(34)
    part.cast:SetPoint("CENTER", castHost, "CENTER")
    part.cast:SetFrameStrata("DIALOG")
    part.cast:SetFrameLevel(100)
    ApplyBox(part.cast, 8, 12, 3, { 0.2, 0.16, 0.06, 1 }, COLOR_GOLD)
    part.cast:RegisterForClicks("LeftButtonUp")
    part.cast:SetAttribute("type", "spell")
    part.cast.label = part.cast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    part.cast.label:SetPoint("CENTER")
    part.cast.label:SetText(L["Cast"])
    part.cast:SetScript("OnEnter", function(self)
        if self.spellName then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(string.format(L["Cast %s"], self.spellName))
            GameTooltip:AddLine(string.format(L["on %s"], tostring(self.unitName or "?")))
            GameTooltip:AddLine(L["You can also bind a key in Key Bindings > BuffBless."], 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
    end)
    part.cast:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    part.cast:Hide()

    local function PositionPartCast()
        if UI.activeTab ~= 1 or not part:IsShown() or not part.primary:IsShown() then
            return
        end
        local left = part.primary:GetLeft()
        local right = part.primary:GetRight()
        local top = part.primary:GetTop()
        local bottom = part.primary:GetBottom()
        if not left or not right or not top or not bottom then
            return
        end
        local width = part.cast:GetWidth() or 170
        castHost:ClearAllPoints()
        castHost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", right - 12 - width / 2, (top + bottom) / 2)
    end
    BuffBlessUI.positionCast = PositionPartCast

    part.idleButton = CreateFrame("Button", nil, part, "OptionsButtonTemplate")
    part.idleButton:SetWidth(150)
    part.idleButton:SetHeight(30)
    part.idleButton:SetPoint("RIGHT", part.primary, "RIGHT", -12, 0)
    part.idleButton:SetFrameLevel(part:GetFrameLevel() + 3)
    part.idleButton:SetText(L["Nothing to cast"])
    part.idleButton:Disable()
    part.idleButton:Hide()

    part.rows = {}
    for index = 1, 4 do
        local row = CreateFrame("Frame", nil, part)
        row:SetPoint("TOPLEFT", 6, -108 - (index - 1) * 44)
        row:SetWidth(628)
        row:SetHeight(38)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, 0.04)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetWidth(24)
        row.icon:SetHeight(24)
        row.icon:SetPoint("LEFT", 8, 0)

        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.title:SetPoint("LEFT", 40, 0)
        row.title:SetWidth(250)

        row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.detail:SetPoint("LEFT", 292, 0)
        row.detail:SetWidth(230)

        row.time = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.time:SetPoint("RIGHT", -8, 0)
        row.time:SetWidth(64)
        row.time:SetJustifyH("RIGHT")

        part.rows[index] = row
    end

    part.coverageHeader = part:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    part.coverageHeader:SetText(L["Buff coverage"])

    part.coverageCount = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.coverageCount:SetJustifyH("RIGHT")
    part.coverageCount:SetText("")

    part.coverageDivider = part:CreateTexture(nil, "BACKGROUND")
    part.coverageDivider:SetHeight(1)
    part.coverageDivider:SetTexture(0.55, 0.48, 0.3, 0.45)

    part.coverageRows = {}
    for index = 1, 10 do
        local row = CreateFrame("Frame", nil, part)
        row:SetWidth(628)
        row:SetHeight(24)
        row:Hide()

        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture(1, 1, 1, (index % 2 == 0) and 0.03 or 0.055)

        row.className = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.className:SetPoint("LEFT", 8, 0)
        row.className:SetWidth(110)
        row.className:SetJustifyH("LEFT")

        row.buffIcon = row:CreateTexture(nil, "ARTWORK")
        row.buffIcon:SetWidth(18)
        row.buffIcon:SetHeight(18)
        row.buffIcon:SetPoint("LEFT", 122, 0)

        row.buffName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.buffName:SetPoint("LEFT", 146, 0)
        row.buffName:SetWidth(90)
        row.buffName:SetJustifyH("LEFT")

        -- Progress bar: how many of the class have the buff. Same layout in every state.
        row.barBg = row:CreateTexture(nil, "ARTWORK")
        row.barBg:SetPoint("LEFT", 246, 0)
        row.barBg:SetWidth(COVERAGE_BAR_WIDTH)
        row.barBg:SetHeight(8)
        row.barBg:SetTexture(0.16, 0.16, 0.18, 0.9)

        row.barFill = row:CreateTexture(nil, "OVERLAY")
        row.barFill:SetPoint("LEFT", 246, 0)
        row.barFill:SetHeight(8)
        row.barFill:SetWidth(1)
        row.barFill:SetTexture(0.3, 0.8, 0.35, 1)

        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.count:SetPoint("LEFT", 246 + COVERAGE_BAR_WIDTH + 8, 0)
        row.count:SetWidth(50)
        row.count:SetJustifyH("LEFT")

        row.status = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.status:SetPoint("RIGHT", -8, 0)
        row.status:SetWidth(120)
        row.status:SetJustifyH("RIGHT")

        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            for _, line in ipairs(self.tooltipLines or {}) do
                GameTooltip:AddLine(line.text, line.r or 1, line.g or 1, line.b or 1, true)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        part.coverageRows[index] = row
    end

    part.empty = part:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    part.empty:SetPoint("CENTER", 0, 40)
    part.empty:SetWidth(520)
    part.empty:SetJustifyH("CENTER")
    part.empty:SetText(L["You don't have a personal plan yet."])

    part.emptyButton = CreateFrame("Button", nil, part, "OptionsButtonTemplate")
    part.emptyButton:SetWidth(140)
    part.emptyButton:SetHeight(24)
    part.emptyButton:SetPoint("TOP", part.empty, "BOTTOM", 0, -14)
    part.emptyButton:SetText(L["Load plan"])
    part.emptyButton:SetScript("OnClick", function()
        UI.SelectTab(2)
    end)

    part.covered = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.covered:SetPoint("BOTTOM", 0, 8)
    part.covered:SetWidth(340)
    part.covered:SetJustifyH("CENTER")
    part.covered:SetText("")

    part.combat = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.combat:SetPoint("BOTTOMRIGHT", -14, 8)
    part.combat:SetText("")

    part.symbolFrame = CreateFrame("Frame", nil, part)
    part.symbolFrame:SetWidth(120)
    part.symbolFrame:SetHeight(18)
    part.symbolFrame:SetPoint("BOTTOMLEFT", 10, 4)
    part.symbolFrame:EnableMouse(true)

    part.symbolIcon = part:CreateTexture(nil, "ARTWORK")
    part.symbolIcon:SetWidth(16)
    part.symbolIcon:SetHeight(16)
    part.symbolIcon:SetPoint("BOTTOMLEFT", 14, 6)
    part.symbolIcon:SetTexture(SYMBOL_ICON_FALLBACK)

    part.symbolText = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.symbolText:SetPoint("LEFT", part.symbolIcon, "RIGHT", 6, 0)
    part.symbolText:SetText(string.format(L["Symbols: %d"], 0))

    -- Mana bar, centered (the combat label owns the bottom-right corner): the fill is
    -- your mana, the marker is roughly what finishing the plan needs.
    part.manaBar = CreateFrame("Frame", nil, part)
    part.manaBar:SetWidth(MANA_BAR_WIDTH)
    part.manaBar:SetHeight(16)
    part.manaBar:SetPoint("BOTTOM", 0, 6)
    ApplyBox(part.manaBar, 4, 8, 2, { 0.05, 0.05, 0.08, 1 }, COLOR_IDLE)
    part.manaBar.fill = part.manaBar:CreateTexture(nil, "ARTWORK")
    part.manaBar.fill:SetPoint("LEFT", part.manaBar, "LEFT", 2, 0)
    part.manaBar.fill:SetHeight(10)
    part.manaBar.fill:SetWidth(1)
    part.manaBar.fill:SetTexture(0.2, 0.4, 0.85, 0.9)
    part.manaBar.marker = part.manaBar:CreateTexture(nil, "OVERLAY")
    part.manaBar.marker:SetWidth(2)
    part.manaBar.marker:SetHeight(14)
    part.manaBar.marker:SetTexture(1, 0.85, 0.3, 1)
    part.manaBar.marker:Hide()
    part.manaText = part.manaBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.manaText:SetPoint("CENTER")
    part.manaText:SetText("")
    part.manaBar:Hide()

    part.symbolFrame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Symbol of Kings"])
        GameTooltip:AddLine(L["Each greater blessing consumes 1."], 0.8, 0.8, 0.75)
        GameTooltip:Show()
    end)
    part.symbolFrame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local function MakeSectionDivider(y)
        local line = part:CreateTexture(nil, "BACKGROUND")
        line:SetPoint("BOTTOMLEFT", 12, y)
        line:SetPoint("BOTTOMRIGHT", -12, y)
        line:SetHeight(1)
        line:SetTexture(0.55, 0.48, 0.3, 0.45)
        return line
    end

    part.dividerFooter = MakeSectionDivider(28)

    local function ListNames(names)
        if #names == 0 then
            return ""
        elseif #names == 1 then
            return names[1]
        elseif #names == 2 then
            return string.format(L["%s and %s"], names[1], names[2])
        end
        return string.format(L["%s, %s and %d more"], names[1], names[2], #names - 2)
    end

    -- After the Cast button is pressed, that task is "in progress" for a moment: the
    -- buff takes a while to show up, and without this the button keeps pointing at
    -- the same class, so pressing it again recasts (and wastes a symbol).
    local PENDING_SECONDS = 2.5
    local pendingUntil = {}

    -- Mana cost of a spell (cached: GetSpellInfo is cheap but this runs every second).
    local costCache = {}
    local function SpellCost(spellID)
        local now = GetTime()
        local entry = costCache[spellID]
        if not entry or (now - entry.at) > 30 then
            local _, _, _, cost, _, powerType = GetSpellInfo(spellID)
            if powerType ~= nil and powerType ~= 0 then
                cost = 0 -- not a mana cost
            end
            entry = { cost = cost or 0, at = now }
            costCache[spellID] = entry
        end
        return entry.cost
    end

    local function TaskKey(task)
        if task.normal then
            return "N:" .. tostring(task.playerName) .. ":" .. task.id
        end
        return tostring(task.class) .. ":" .. task.id
    end

    local function BuildPartTasks()
        local scan = GetScan()
        local tasks = {}

        for _, class in ipairs(CLASS_ORDER) do
            local id = BuffBlessCharDB.assign[class]
            if id then
                local total = 0
                local count = 0
                local minExpiry = 0
                local candidate = nil
                local fallbackCandidate = nil -- first player lacking the greater one, if all have a minor
                local dead = 0
                local out = 0
                local offline = 0
                local minorCount = 0
                local deadNames = {}
                local outNames = {}
                local offlineNames = {}
                local minorNames = {}
                local coveredNames = {}

                for _, player in ipairs(scan.roster) do
                    if player.fileName == class then
                        total = total + 1
                        local buffs = scan.byName[player.name] or {}
                        local data = buffs[id]
                        if data and data.greater then
                            count = count + 1
                            coveredNames[#coveredNames + 1] = player.name
                            local exp = data.expiration or 0
                            if exp > 0 and (minExpiry == 0 or exp < minExpiry) then
                                minExpiry = exp
                            end
                        else
                            if data then
                                minorCount = minorCount + 1
                                minorNames[#minorNames + 1] = player.name
                            end
                            if player.isOffline then
                                offline = offline + 1
                                offlineNames[#offlineNames + 1] = player.name
                            elseif UnitIsDeadOrGhost(player.unit) then
                                dead = dead + 1
                                deadNames[#deadNames + 1] = player.name
                            elseif IsOutOfRange(player, id) then
                                out = out + 1
                                outNames[#outNames + 1] = player.name
                            elseif not data and not candidate then
                                candidate = player -- prefer someone with no blessing of this kind at all
                            elseif not fallbackCandidate then
                                fallbackCandidate = player
                            end
                        end
                    end
                end

                candidate = candidate or fallbackCandidate

                if total > 0 then
                    local missing = total - count
                    local task = {
                        class = class,
                        id = id,
                        total = total,
                        count = count,
                        missing = missing,
                        minExpiry = minExpiry,
                        candidate = candidate,
                        dead = dead,
                        out = out,
                        offline = offline,
                        minorCount = minorCount,
                        deadNames = deadNames,
                        outNames = outNames,
                        offlineNames = offlineNames,
                        minorNames = minorNames,
                        coveredNames = coveredNames,
                        covered = (missing == 0),
                    }

                    if not task.covered then
                        if candidate then
                            task.castable = true
                        else
                            if offline >= missing then
                                task.reason = string.format(Plural(offline, "%s is offline", "%s are offline"), ListNames(offlineNames))
                            elseif dead >= missing then
                                task.reason = L["all dead"]
                            elseif out >= missing then
                                task.reason = L["nobody in range"]
                            elseif offline > 0 and dead > 0 then
                                task.reason = L["offline and dead"]
                            elseif offline > 0 and out > 0 then
                                task.reason = L["offline and out of range"]
                            elseif dead > 0 and out > 0 then
                                task.reason = L["dead and out of range"]
                            elseif offline > 0 then
                                task.reason = L["some are offline"]
                            elseif dead > 0 then
                                task.reason = L["some are dead"]
                            elseif out > 0 then
                                task.reason = L["some are out of range"]
                            elseif minorCount > 0 then
                                task.reason = L["they only have the minor"]
                            else
                                task.reason = L["no target available"]
                            end
                        end
                    end

                    tasks[#tasks + 1] = task
                end
            end
        end

        for playerName, id in pairs(BuffBlessCharDB.normal or {}) do
            local player = nil
            for _, candidate in ipairs(scan.roster) do
                if string.lower(candidate.name or "") == string.lower(playerName) then
                    player = candidate
                    break
                end
            end

            if player then
                local buffs = scan.byName[player.name] or {}
                if not buffs[id] then
                    local task = {
                        class = player.fileName,
                        id = id,
                        total = 1,
                        count = 0,
                        missing = 1,
                        minExpiry = 0,
                        normal = true,
                        playerName = player.name,
                        covered = false,
                    }
                    if player.isOffline then
                        task.reason = string.format(L["%s is offline"], tostring(player.name))
                    elseif UnitIsDeadOrGhost(player.unit) then
                        task.reason = L["dead"]
                    elseif IsOutOfRange(player, id) then
                        task.reason = L["out of range"]
                    else
                        task.candidate = player
                        task.castable = true
                    end
                    tasks[#tasks + 1] = task
                end
            end
        end

        local now = GetTime()
        local paladin = IsPlayerPaladin()
        -- One read per pass; UpdatePart reuses it (part.symbols) for the symbol counter.
        local symbols = GetItemCount and (GetItemCount(21177) or 0) or 0
        part.symbols = symbols
        local mana = (paladin and UnitPower) and UnitPower("player", 0) or nil
        local neededMana = 0 -- rough mana to finish everything that can still be cast
        for _, task in ipairs(tasks) do
            if not task.covered and task.castable then
                local key = TaskKey(task)
                local expiresAt = pendingUntil[key]
                if expiresAt and expiresAt > now then
                    task.castable = false
                    task.pending = true
                    task.reason = L["Casting..."]
                else
                    pendingUntil[key] = nil
                    if paladin and not task.normal then
                        local spells = BLESSINGS[task.id].spells
                        local greaterKnown = not IsSpellKnown or IsSpellKnown(spells[2])
                        local normalKnown = not IsSpellKnown or IsSpellKnown(spells[1])
                        -- Same rule UpdatePart uses to pick the spell: with no symbols, only a
                        -- single missing player can still get the (minor) blessing.
                        local greaterCastable = greaterKnown and symbols > 0
                        local minorCast = not greaterCastable and normalKnown and (not greaterKnown or task.missing == 1)
                        task.noSymbol = greaterKnown and symbols == 0 and not minorCast
                        if minorCast and task.candidate and (scan.byName[task.candidate.name] or {})[task.id] then
                            -- Everyone left already has the minor, and a minor never completes a
                            -- greater plan: recasting it would loop forever on the same player.
                            task.castable = false
                            task.reason = L["they only have the minor"]
                        end
                    end

                    if paladin and task.castable and not task.noSymbol then
                        local spells = BLESSINGS[task.id].spells
                        local greaterKnown = not IsSpellKnown or IsSpellKnown(spells[2])
                        local normalKnown = not IsSpellKnown or IsSpellKnown(spells[1])
                        local spellID, casts
                        if task.normal then
                            spellID, casts = normalKnown and spells[1] or nil, 1
                        elseif greaterKnown and symbols > 0 then
                            spellID, casts = spells[2], 1
                        elseif normalKnown then
                            spellID, casts = spells[1], task.missing
                        end
                        local cost = spellID and SpellCost(spellID) or 0
                        if cost > 0 then
                            neededMana = neededMana + cost * casts
                            if mana and mana < cost then
                                task.castable = false
                                task.noMana = true
                                task.reason = string.format(L["not enough mana (%d/%d)"], mana, cost)
                            end
                        end
                    end
                end
            end
        end
        part.mana, part.manaNeeded = mana or false, neededMana -- false, never nil: a stored nil reads back as 'unset'

        table.sort(tasks, function(a, b)
            if a.covered ~= b.covered then
                return not a.covered
            end
            -- Anything that can actually be cast right now comes before what is
            -- waiting on symbols, so running out never hides the classes still doable.
            local doableA = (a.castable and not a.noSymbol) and true or false
            local doableB = (b.castable and not b.noSymbol) and true or false
            if doableA ~= doableB then
                return doableA
            end
            if a.castable ~= b.castable then
                return a.castable and true or false
            end
            local sa = a.minExpiry > 0 and (a.minExpiry - GetTime()) or 9999
            local sb = b.minExpiry > 0 and (b.minExpiry - GetTime()) or 9999
            if sa ~= sb then
                return sa < sb
            end
            return a.missing > b.missing
        end)

        return tasks
    end

    BuffBlessUI.getTasks = BuildPartTasks

    local STATUS_COLORS = {
        ready = { 0.4, 0.75, 0.4 },
        casting = { 0.85, 0.65, 0.2 },
        warn = { 0.95, 0.55, 0.25 },
        bad = { 0.85, 0.35, 0.3 },
        idle = { 0.55, 0.55, 0.6 },
    }
    local STATUS_MAX_WIDTH = 340
    local STATUS_ICON_WIDTH = 18
    -- Stock game textures (ready check marks and the alert triangle).
    local STATUS_ICONS = {
        ready = "Interface\\RAIDFRAME\\ReadyCheck-Ready",
        casting = "Interface\\RAIDFRAME\\ReadyCheck-Waiting",
        warn = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew",
        bad = "Interface\\RAIDFRAME\\ReadyCheck-NotReady",
    }

    local function SetStatus(kind, text)
        local pill = part.primary.status
        if not text or text == "" then
            pill:Hide()
            pill.kind = nil
            return
        end
        local c = STATUS_COLORS[kind] or STATUS_COLORS.idle
        pill.kind = kind
        pill:SetBackdropColor(c[1] * 0.22, c[2] * 0.22, c[3] * 0.22, 1)
        pill:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        local iconPath = STATUS_ICONS[kind]
        if iconPath then
            pill.icon:SetTexture(iconPath)
            pill.icon:Show()
        else
            pill.icon:Hide()
        end
        local iconSpace = iconPath and STATUS_ICON_WIDTH or 0
        pill.text:ClearAllPoints()
        pill.text:SetPoint("CENTER", pill, "CENTER", iconSpace / 2, 0)
        pill.text:SetText(text)
        pill.text:SetTextColor(math.min(1, c[1] * 1.25), math.min(1, c[2] * 1.25), math.min(1, c[3] * 1.25))
        local width = pill.text.GetStringWidth and pill.text:GetStringWidth() or 0
        if type(width) ~= "number" or width <= 0 then
            width = #text * 6 -- no font metrics available (test harness)
        end
        width = math.min(STATUS_MAX_WIDTH, width + 20 + iconSpace)
        pill:SetWidth(width)
        pill.text:SetWidth(width - 8 - iconSpace)
        pill:Show()
    end

    -- One line about what the task is, so the pill can carry the state.
    local function TaskSummary(task)
        if task.normal then
            return string.format(L["Minor blessing, 10 min · target %s%s"], task.playerName or "?", "")
        end
        return string.format(L["%d of %s without buff"], task.missing or 0, PLAN_LABELS[task.class] or "?")
    end

    -- The Cast button stays on screen even when there is nothing to cast: dimmed and
    -- with no spell, so the card doesn't change shape from one second to the next.
    -- Only outside combat: a secure button can't be touched in combat.
    local function ShowIdleCast(label)
        if InCombatLockdown() or not IsPlayerPaladin() then
            return
        end
        part.cast:SetAttribute("spell", nil)
        part.cast:SetAttribute("unit", nil)
        part.cast.taskKey = nil
        part.cast.spellName = nil
        part.cast.label:SetText(label)
        part.cast.label:SetTextColor(0.6, 0.6, 0.58)
        part.cast:SetBackdropBorderColor(unpack(COLOR_IDLE))
        part.cast:SetAlpha(0.55)
        part.castWanted = true
        if part.castWasShown then
            PositionPartCast()
            part.cast:Show()
        else
            AfterFrame(function()
                if part.castWanted and UI.activeTab == 1 and part:IsShown()
                    and part.primary:IsShown() and not InCombatLockdown() then
                    PositionPartCast()
                    part.cast:Show()
                end
            end)
        end
    end

    local function UpdatePart()
        if not main:IsShown() or UI.activeTab ~= 1 or not part:IsShown() then
            if not InCombatLockdown() then
                part.cast:Hide()
            end
            return
        end

        local tasks = BuildPartTasks()
        local actionable = {}
        local coveredCount = 0
        local nextExpiry = 0

        for _, task in ipairs(tasks) do
            if task.covered then
                coveredCount = coveredCount + 1
                if task.minExpiry > 0 and (nextExpiry == 0 or task.minExpiry < nextExpiry) then
                    nextExpiry = task.minExpiry
                end
            else
                actionable[#actionable + 1] = task
            end
        end

        part.primary:Hide()
        for _, row in ipairs(part.rows) do
            row:Hide()
        end
        local castWasShown = part.cast:IsShown()
        part.castWasShown = castWasShown
        if not InCombatLockdown() then
            part.cast:Hide()
        end
        part.castWanted = false
        part.primary.warning:Hide()
        part.idleButton:Hide()

        local symbols = part.symbols or 0 -- read by the BuildPartTasks call above
        local mana, manaNeeded = part.mana, part.manaNeeded or 0
        if mana then
            local bar = part.manaBar
            local maxMana = UnitPowerMax and UnitPowerMax("player", 0)
            if type(maxMana) ~= "number" or maxMana <= 0 then
                maxMana = math.max(mana, manaNeeded, 1)
            end
            local inner = MANA_BAR_WIDTH - 4
            local short = manaNeeded > mana
            bar.fill:SetWidth(math.max(1, inner * math.min(1, mana / maxMana)))
            if short then
                bar.fill:SetTexture(0.75, 0.3, 0.25, 0.9)
            else
                bar.fill:SetTexture(0.2, 0.4, 0.85, 0.9)
            end
            if manaNeeded > 0 then
                bar.marker:ClearAllPoints()
                bar.marker:SetPoint("LEFT", bar, "LEFT", 2 + inner * math.min(1, manaNeeded / maxMana), 0)
                bar.marker:Show()
                part.manaText:SetText(string.format(L["Mana: %d / needs ~%d"], mana, manaNeeded))
            else
                bar.marker:Hide()
                if type(UnitPowerMax and UnitPowerMax("player", 0)) == "number" then
                    part.manaText:SetText(string.format(L["Mana: %d / %d"], mana, maxMana))
                else
                    part.manaText:SetText(string.format(L["Mana: %d"], mana))
                end
            end
            part.manaText:SetTextColor(1, 1, 1)
            bar:Show()
        else
            part.manaBar:Hide()
            part.manaText:SetText("")
        end
        part.symbolIcon:SetTexture((GetItemIcon and GetItemIcon(SYMBOL_ITEM)) or SYMBOL_ICON_FALLBACK)
        part.symbolText:SetText(string.format(L["Symbols: %d"], symbols))
        if symbols == 0 then
            part.symbolText:SetTextColor(1, 0.4, 0.3)
        elseif symbols < 5 then
            part.symbolText:SetTextColor(0.95, 0.7, 0.35)
        else
            part.symbolText:SetTextColor(0.7, 0.85, 0.65)
        end

        local scan = GetScan()
        local present = {}
        for _, player in ipairs(scan.roster or {}) do
            if player.fileName then
                present[player.fileName] = true
            end
        end

        local primaryTask = actionable[1]
        local allEntries = {}
        for _, task in ipairs(tasks) do
            if task.class and not task.normal and present[task.class] then
                allEntries[#allEntries + 1] = task
            end
        end

        table.sort(allEntries, function(a, b)
            if a.covered ~= b.covered then
                return not a.covered
            end
            if not a.covered then
                if a.castable ~= b.castable then
                    return a.castable and true or false
                end
                if a.missing ~= b.missing then
                    return a.missing > b.missing
                end
            end
            local ea = a.minExpiry > 0 and a.minExpiry or 999999
            local eb = b.minExpiry > 0 and b.minExpiry or 999999
            return ea < eb
        end)

        local entries = {}
        local allCovered = (#actionable == 0 and #allEntries > 0)
        if allCovered then
            entries = allEntries
        else
            for _, task in ipairs(allEntries) do
                if not (primaryTask and not primaryTask.normal and task.class == primaryTask.class) then
                    entries[#entries + 1] = task
                end
            end
        end

        local coveredPlayers = 0
        local totalPlayers = 0
        for _, task in ipairs(allEntries) do
            coveredPlayers = coveredPlayers + task.count
            totalPlayers = totalPlayers + task.total
        end

        for _, row in ipairs(part.coverageRows) do
            row:Hide()
        end

        for index, task in ipairs(entries) do
            local row = part.coverageRows[index]
            if row then
                row:Show()
                local id = task.id
                local class = task.class
                local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
                row.className:SetText(PLAN_LABELS[class] or class)
                if color then
                    row.className:SetTextColor(color.r, color.g, color.b)
                else
                    row.className:SetTextColor(0.95, 0.86, 0.6)
                end

                row.buffIcon:SetTexture(BLESSINGS[id].icon)
                row.buffName:SetText(BLESSINGS[id].label)
                row.count:SetText(string.format("%d/%d", task.count, task.total))
                local fraction = task.total > 0 and (task.count / task.total) or 0
                row.barFill:SetWidth(math.max(1, COVERAGE_BAR_WIDTH * math.min(1, fraction)))
                if task.covered then
                    row.barFill:SetTexture(0.3, 0.8, 0.35, 1)
                elseif task.count == 0 or not task.castable then
                    row.barFill:SetTexture(0.8, 0.35, 0.3, 1)
                else
                    row.barFill:SetTexture(0.9, 0.7, 0.25, 1)
                end

                local lines = {
                    { text = (PLAN_LABELS[class] or class) .. " · " .. BLESSINGS[id].label, r = 1, g = 0.9, b = 0.7 },
                }

                if task.covered then
                    local timeText = task.minExpiry > 0 and FormatTime(task.minExpiry) or L["Covered"]
                    row.status:SetText(timeText)
                    local remaining = task.minExpiry > 0 and (task.minExpiry - GetTime()) or 9999
                    if remaining <= 60 then
                        row.status:SetTextColor(1, 0.45, 0.35)
                    elseif remaining <= 300 then
                        row.status:SetTextColor(0.95, 0.75, 0.35)
                    else
                        row.status:SetTextColor(0.65, 0.9, 0.65)
                    end
                    lines[#lines + 1] = { text = string.format(L["Covered %d/%d"], task.count, task.total), r = 0.65, g = 0.9, b = 0.65 }
                    if (task.coveredNames or {})[1] then
                        lines[#lines + 1] = { text = string.format(L["With buff: %s"], ListNames(task.coveredNames)), r = 0.65, g = 0.85, b = 0.65 }
                    end
                elseif task.castable then
                    row.status:SetText(string.format(L["Missing %d"], task.missing))
                    row.status:SetTextColor(1, 0.75, 0.35)
                    lines[#lines + 1] = { text = string.format(L["%d missing"], task.missing), r = 1, g = 0.75, b = 0.35 }
                else
                    row.status:SetText(L["Blocked"])
                    row.status:SetTextColor(0.85, 0.55, 0.5)
                    lines[#lines + 1] = { text = task.reason or L["No target"], r = 0.85, g = 0.55, b = 0.5 }
                end

                if (task.outNames or {})[1] then
                    lines[#lines + 1] = { text = string.format(L["Out of range: %s"], ListNames(task.outNames)), r = 0.85, g = 0.7, b = 0.55 }
                end
                if (task.deadNames or {})[1] then
                    lines[#lines + 1] = { text = string.format(L["Dead: %s"], ListNames(task.deadNames)), r = 0.85, g = 0.55, b = 0.5 }
                end
                if (task.offlineNames or {})[1] then
                    lines[#lines + 1] = { text = string.format(L["Offline: %s"], ListNames(task.offlineNames)), r = 0.7, g = 0.7, b = 0.7 }
                end
                if (task.minorNames or {})[1] then
                    lines[#lines + 1] = { text = string.format(L["With minor: %s"], ListNames(task.minorNames)), r = 0.85, g = 0.7, b = 0.45 }
                end

                row.tooltipLines = lines
            end
        end

        if totalPlayers > 0 then
            part.coverageCount:SetText(string.format(L["%d of %d players"], coveredPlayers, totalPlayers))
        else
            part.coverageCount:SetText("")
        end

        local contentBottom = (allCovered or primaryTask) and 100 or 40
        local headerY = contentBottom + 16
        local rowsTop = (not allCovered and #allEntries > 0) and (headerY + 22) or (contentBottom + 16)
        local pageHeight = rowsTop + #entries * 24 + 58
        if pageHeight < 260 then
            pageHeight = 260
        end

        part:SetHeight(pageHeight)
        part.pageHeight = pageHeight
        part.coverageHeader:ClearAllPoints()
        part.coverageHeader:SetPoint("TOPLEFT", 10, -headerY)
        part.coverageCount:ClearAllPoints()
        part.coverageCount:SetPoint("TOPRIGHT", -10, -headerY)
        part.coverageDivider:ClearAllPoints()
        part.coverageDivider:SetPoint("TOPLEFT", 12, -(headerY - 10))
        part.coverageDivider:SetPoint("TOPRIGHT", -12, -(headerY - 10))
        if not allCovered and #entries > 0 then
            part.coverageHeader:Show()
            part.coverageCount:Show()
            part.coverageDivider:Show()
        else
            part.coverageHeader:Hide()
            part.coverageCount:Hide()
            part.coverageDivider:Hide()
        end

        for index, row in ipairs(part.coverageRows) do
            if index <= #entries then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 6, -(rowsTop + (index - 1) * 24))
            end
        end



        if #actionable == 0 then
            if allCovered then
                local first = allEntries[1]
                part.empty:Hide()
                part.emptyButton:Hide()
                part.primary:Show()
                part.primary.icon:SetTexture(BLESSINGS[first.id].icon)
                part.primary.title:SetText(L["All covered"])
                part.primary.title:SetTextColor(0.62, 0.9, 0.62)
                part.primary.detail:SetText(string.format(L["%d of %d players · Next expires in %s"],
                    coveredPlayers, totalPlayers,
                    first.minExpiry > 0 and FormatTime(first.minExpiry) or "??:??"))
                part.primary.detail:SetTextColor(0.72, 0.88, 0.7)
                part.primary.time:SetText("")
                part.primary:SetBackdropBorderColor(0.3, 0.6, 0.32, 1)
                part.primary.icon:SetAlpha(1)
                SetStatus(nil)
                if IsPlayerPaladin() then
                    ShowIdleCast(L["Nothing to cast"])
                end
                if not part.cast:IsShown() and not part.castWanted then
                    part.idleButton:Show()
                end
            elseif #allEntries > 0 then
                part.empty:Hide()
                part.emptyButton:Hide()
                part.primary:Hide()
                part.idleButton:Hide()
            else
                part.primary:Hide()
                part.idleButton:Hide()
                part.empty:Show()
                part.emptyButton:Show()
                part.empty:SetText(L["You don't have a personal plan yet."])
            end
            part.covered:SetText("")
        else
            part.empty:Hide()
            part.emptyButton:Hide()

            local primary = actionable[1]
            part.primary:Show()
            if not InCombatLockdown() then
                SetStatus(nil)
            end
            part.primary.title:SetTextColor(0.95, 0.85, 0.6)
            part.primary.icon:SetTexture(BLESSINGS[primary.id].icon)
            if primary.normal then
                part.primary.title:SetText(string.format(L["%s (normal) to %s"], BLESSINGS[primary.id].label, primary.playerName))
            else
                part.primary.title:SetText(string.format(L["%s to %s"], BLESSINGS[primary.id].label, PLAN_LABELS[primary.class]))
            end
            part.primary.time:SetText(primary.minExpiry > 0 and FormatTime(primary.minExpiry) or "")

            if primary.castable then
                local extra = ""
                if (primary.offline or 0) > 0 then
                    extra = extra .. " · " .. string.format(Plural(primary.offline, "%s is offline", "%s are offline"), ListNames(primary.offlineNames or {}))
                end
                if (primary.dead or 0) > 0 then
                    extra = extra .. " · " .. string.format(Plural(primary.dead, "%s is dead", "%s are dead"), ListNames(primary.deadNames or {}))
                end
                if (primary.out or 0) > 0 then
                    extra = extra .. " · " .. string.format(L["%s out of range"], ListNames(primary.outNames or {}))
                end
                if (primary.minorCount or 0) > 0 then
                    extra = extra .. " · " .. string.format(L["%s with the minor"], ListNames(primary.minorNames or {}))
                end

                if primary.normal then
                    part.primary.detail:SetText(string.format(L["Minor blessing, 10 min · target %s%s"], primary.candidate.name, extra))
                else
                    part.primary.detail:SetText(string.format(L["%d of %s without buff · target %s%s"], primary.missing, PLAN_LABELS[primary.class], primary.candidate.name, extra))
                end
                part.primary.detail:SetTextColor(0.95, 0.8, 0.55)
                part.primary:SetBackdropBorderColor(unpack(COLOR_GOLD))
                part.primary.icon:SetAlpha(1)

                if not InCombatLockdown() and IsPlayerPaladin() then
                    local normalID = BLESSINGS[primary.id].spells[1]
                    local greaterID = BLESSINGS[primary.id].spells[2]
                    local normalKnown = not IsSpellKnown or IsSpellKnown(normalID)
                    local greaterKnown = not IsSpellKnown or IsSpellKnown(greaterID)
                    local castID
                    local castMenor = false
                    local noSymbolFallback = false

                    if primary.normal then
                        if normalKnown then
                            castID = normalID
                            castMenor = true
                        end
                    elseif greaterKnown and symbols > 0 then
                        castID = greaterID
                    elseif normalKnown and (not greaterKnown or primary.missing == 1) then
                        castID = normalID
                        castMenor = true
                        if greaterKnown then
                            noSymbolFallback = true
                            part.primary.detail:SetTextColor(1, 0.7, 0.5)
                        else
                            part.primary.detail:SetText(string.format(L["You don't have the greater one; the 10 min minor will be used · target %s"], primary.candidate.name))
                        end
                    end

                    local spellName = castID and GetSpellInfo(castID) or nil
                    if spellName then
                        part.cast:SetAttribute("spell", spellName)
                        part.cast:SetAttribute("unit", primary.candidate.unit)
                        part.cast.taskKey = TaskKey(primary)
                        part.cast.spellName = spellName
                        part.cast.unitName = primary.candidate.name
                        local bindingKey = GetBindingKey and GetBindingKey("CLICK BuffBlessPartCast:LeftButton") or nil
                        if castMenor then
                            part.cast.label:SetText(L["Cast minor"])
                        elseif bindingKey then
                            part.cast.label:SetText(string.format(L["Cast · %s"], bindingKey))
                        else
                            part.cast.label:SetText(L["Cast"])
                        end
                        part.cast.label:SetTextColor(1, 0.82, 0)
                        part.cast:SetAlpha(1)
                        if noSymbolFallback then
                            part.cast:SetBackdropBorderColor(0.8, 0.3, 0.2, 1)
                            SetStatus("warn", L["No Symbol · minor blessing"])
                        else
                            part.cast:SetBackdropBorderColor(unpack(COLOR_GOLD))
                            SetStatus("ready", L["Ready"])
                        end
                        part.castWanted = true
                        if castWasShown then
                            PositionPartCast()
                            part.cast:Show()
                        else
                            AfterFrame(function()
                                if part.castWanted and UI.activeTab == 1 and part:IsShown()
                                    and part.primary:IsShown() and not InCombatLockdown() then
                                    PositionPartCast()
                                    part.cast:Show()
                                end
                            end)
                        end
                    elseif greaterKnown and symbols == 0 then
                        local waiting = 0
                        for _, other in ipairs(actionable) do
                            if other.noSymbol then
                                waiting = waiting + 1
                            end
                        end
                        if waiting > 1 then
                            SetStatus("warn", string.format(L["No Symbol of Kings · %d classes waiting"], waiting))
                        else
                            SetStatus("warn", L["No Symbol of Kings"])
                        end
                        part.primary:SetBackdropBorderColor(0.55, 0.3, 0.2, 1)
                        part.primary.icon:SetAlpha(0.55)
                        ShowIdleCast(L["Cast"])
                    else
                        SetStatus("bad", string.format(L["You don't know %s greater or minor."], BLESSINGS[primary.id].label))
                        part.primary.detail:SetText(TaskSummary(primary))
                        part.primary.detail:SetTextColor(0.85, 0.7, 0.65)
                        part.primary:SetBackdropBorderColor(0.55, 0.3, 0.2, 1)
                        part.primary.icon:SetAlpha(0.55)
                        ShowIdleCast(L["Cast"])
                    end
                end
            elseif primary.pending then
                SetStatus("casting", L["Casting..."])
                part.primary.detail:SetText(TaskSummary(primary))
                part.primary.detail:SetTextColor(0.95, 0.8, 0.55)
                part.primary:SetBackdropBorderColor(unpack(COLOR_GOLD))
                part.primary.icon:SetAlpha(1)
                ShowIdleCast(L["Cast"])
            elseif primary.noMana then
                SetStatus("bad", primary.reason)
                part.primary.detail:SetText(TaskSummary(primary))
                part.primary.detail:SetTextColor(0.9, 0.75, 0.65)
                part.primary:SetBackdropBorderColor(0.55, 0.3, 0.2, 1)
                part.primary.icon:SetAlpha(0.55)
                ShowIdleCast(L["Cast"])
            else
                local blocked = primary.reason or L["no target"]
                if (primary.out or 0) >= (primary.missing or 0) and (primary.outNames or {})[1] then
                    blocked = string.format(L["%s out of range"], ListNames(primary.outNames))
                elseif (primary.dead or 0) >= (primary.missing or 0) and (primary.deadNames or {})[1] then
                    blocked = string.format(Plural(primary.dead, "%s is dead", "%s are dead"), ListNames(primary.deadNames))
                elseif (primary.outNames or {})[1] then
                    blocked = string.format(L["%s out of range"], ListNames(primary.outNames))
                elseif (primary.deadNames or {})[1] then
                    blocked = string.format(Plural(primary.dead, "%s is dead", "%s are dead"), ListNames(primary.deadNames))
                end
                SetStatus("bad", string.format(L["Can't cast: %s"], blocked))
                part.primary.detail:SetText(TaskSummary(primary))
                part.primary.detail:SetTextColor(0.8, 0.68, 0.62)
                part.primary:SetBackdropBorderColor(0.5, 0.25, 0.22, 1)
                part.primary.icon:SetAlpha(0.45)
                ShowIdleCast(L["Cast"])
            end

            if not IsPlayerPaladin() then
                SetStatus("idle", L["View only"])
            end

            part.covered:SetText("")
        end

        if not IsPlayerPaladin() then
            part.combat:SetText(L["View only"])
            part.combat:SetTextColor(0.7, 0.7, 0.65)
        elseif InCombatLockdown() then
            part.combat:SetText(L["In combat"])
            part.combat:SetTextColor(1, 0.6, 0.5)
        else
            part.combat:SetText(L["Out of combat"])
            part.combat:SetTextColor(0.7, 0.75, 0.65)
        end
    end

    part:SetScript("OnShow", UpdatePart)
    part:SetScript("OnHide", function()
        part.cast:Hide()
    end)
    part.elapsed = 0
    part:SetScript("OnUpdate", function(_, elapsed)
        if not part:IsShown() then
            return
        end
        part.elapsed = part.elapsed + elapsed
        if part.elapsed >= 1 then
            part.elapsed = 0
            UpdatePart()
        end
    end)
    BuffBlessUI.updatePart = UpdatePart

    -- The cast button's spell/unit attributes drive the keybinding (CLICK
    -- BuffBlessPartCast:LeftButton), which fires whether or not the window is
    -- open. UpdatePart() only refreshes them while the Buffear tab is visible,
    -- so without this they'd otherwise stay stale (pointing at an old unit
    -- token or a spell that's no longer the right one to cast) while the
    -- window is closed. Runs independently of UI visibility.
    local function RefreshCastAttributes()
        if InCombatLockdown() then
            return
        end
        if not IsPlayerPaladin() then
            part.cast:SetAttribute("spell", nil)
            part.cast:SetAttribute("unit", nil)
            return
        end

        part.cast.taskKey = nil
        local primary = BuildPartTasks()[1]
        if not primary or primary.covered or not primary.castable then
            part.cast:SetAttribute("spell", nil)
            part.cast:SetAttribute("unit", nil)
            return
        end

        local normalID = BLESSINGS[primary.id].spells[1]
        local greaterID = BLESSINGS[primary.id].spells[2]
        local normalKnown = not IsSpellKnown or IsSpellKnown(normalID)
        local greaterKnown = not IsSpellKnown or IsSpellKnown(greaterID)
        local symbols = GetItemCount and (GetItemCount(21177) or 0) or 0
        local castID

        if primary.normal then
            if normalKnown then
                castID = normalID
            end
        elseif greaterKnown and symbols > 0 then
            castID = greaterID
        elseif normalKnown and (not greaterKnown or primary.missing == 1) then
            castID = normalID
        end

        local spellName = castID and GetSpellInfo(castID) or nil
        if spellName then
            part.cast:SetAttribute("spell", spellName)
            part.cast:SetAttribute("unit", primary.candidate.unit)
            part.cast.taskKey = TaskKey(primary)
        else
            part.cast:SetAttribute("spell", nil)
            part.cast:SetAttribute("unit", nil)
        end
    end

    -- Runs after the secure click (button or keybinding) has already fired the spell:
    -- mark that task in progress and move the button on to the next class at once.
    local function OnCastClicked()
        local key = part.cast.taskKey
        if not key then
            return
        end
        pendingUntil[key] = GetTime() + PENDING_SECONDS
        BuffBlessScanCache = nil
        UpdatePart()
        RefreshCastAttributes()
    end
    part.cast:HookScript("PostClick", OnCastClicked)
    BuffBlessUI.onCastClicked = OnCastClicked

    local castAttrTicker = CreateFrame("Frame")
    local castAttrElapsed = 0
    castAttrTicker:SetScript("OnUpdate", function(_, elapsed)
        castAttrElapsed = castAttrElapsed + elapsed
        if castAttrElapsed >= 1 then
            castAttrElapsed = 0
            RefreshCastAttributes()
        end
    end)
    RefreshCastAttributes()
    BuffBlessUI.refreshCastAttributes = RefreshCastAttributes
end
NS.BuildPartPage = BuildPartPage
