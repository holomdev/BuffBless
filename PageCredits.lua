-- Credits tab.
local NS = BuffBless
-- wired-imports-begin
local ADDON_VERSION = NS.ADDON_VERSION
local NewPage = NS.NewPage
-- wired-imports-end

local function BuildCreditsPage()
    local credits = NewPage()
    BuffBlessUI.credits = credits

    credits.title = credits:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    credits.title:SetPoint("TOPLEFT", 18, -18)
    credits.title:SetText("Créditos")

    credits.version = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    credits.version:SetPoint("TOPLEFT", 18, -50)
    credits.version:SetText("BuffBless " .. ADDON_VERSION)

    credits.author = credits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    credits.author:SetPoint("TOPLEFT", 18, -78)
    credits.author:SetText("Hecho por Felposo")
end
NS.BuildCreditsPage = BuildCreditsPage
