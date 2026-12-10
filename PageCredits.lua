-- Credits tab.
local NS = BuffBless
local L = NS.L
-- wired-imports-begin
local ADDON_VERSION = NS.ADDON_VERSION
local NewPage = NS.NewPage
-- wired-imports-end

local function BuildCreditsPage()
    local credits = NewPage()
    BuffBlessUI.credits = credits

    credits.title = credits:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    credits.title:SetPoint("TOPLEFT", 18, -18)
    credits.title:SetText(L["Credits"])

    credits.version = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    credits.version:SetPoint("TOPLEFT", 18, -50)
    credits.version:SetText("BuffBless " .. ADDON_VERSION)

    credits.author = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    credits.author:SetPoint("TOPLEFT", 18, -78)
    credits.author:SetText(L["Made by Felposo"])
end
NS.BuildCreditsPage = BuildCreditsPage
