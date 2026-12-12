-- Credits tab.
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local ADDON_VERSION = NS.ADDON_VERSION
local COLOR_ACCENT = NS.COLOR_ACCENT
local COLOR_MUTED = NS.COLOR_MUTED
local NewPage = NS.NewPage
-- wired-imports-end

local function BuildCreditsPage()
    local credits = NewPage()
    BuffBlessUI.credits = credits

    credits.title = credits:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    credits.title:SetPoint("TOPLEFT", 10, -6)
    credits.title:SetTextColor(unpack(COLOR_MUTED))
    credits.title:SetText(L["Credits"])

    credits.version = credits:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    credits.version:SetPoint("TOP", 0, -110)
    credits.version:SetWidth(600)
    credits.version:SetJustifyH("CENTER")
    credits.version:SetTextColor(unpack(COLOR_ACCENT))
    credits.version:SetText("BuffBless " .. ADDON_VERSION)

    credits.author = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    credits.author:SetPoint("TOP", credits.version, "BOTTOM", 0, -10)
    credits.author:SetWidth(600)
    credits.author:SetJustifyH("CENTER")
    credits.author:SetTextColor(unpack(COLOR_MUTED))
    credits.author:SetText(L["Made by Felposo"])
end
NS.BuildCreditsPage = BuildCreditsPage
