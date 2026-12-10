local addonName, addon = ...
local icon = LibStub:GetLibrary("LibDBIcon-1.0")
local broker = LibStub:GetLibrary("LibDataBroker-1.1")
local db, popup, settingsPanel, category

local function togglePicker()
    if not popup then
        popup = CreateFrame("Frame", "QueenEEmotePicker", UIParent)
        popup:Hide()
        popup:SetSize(440, 460)
        popup:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        popup:SetFrameStrata("DIALOG")
        popup:SetClampedToScreen(true)
        popup:EnableMouse(true)
        popup:SetMovable(true)
        addon.Fill(popup, "BACKGROUND", 0.05, 0.05, 0.07, 0.98)
        local titleBar = CreateFrame("Frame", nil, popup)
        titleBar:SetPoint("TOPLEFT", popup, "TOPLEFT", 0, 0)
        titleBar:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -36, 0)
        titleBar:SetHeight(36)
        titleBar:EnableMouse(true)
        titleBar:RegisterForDrag("LeftButton")
        titleBar:SetScript("OnDragStart", function() popup:StartMoving() end)
        titleBar:SetScript("OnDragStop", function() popup:StopMovingOrSizing() end)
        local title = addon.Label(titleBar, "QueenE Emotes", "GameFontNormalLarge")
        title:SetPoint("LEFT", titleBar, "LEFT", 14, 0)
        local close = CreateFrame("Button", nil, popup)
        close:SetSize(28, 28)
        close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -5, -4)
        addon.Fill(close, "BACKGROUND", 0.35, 0.12, 0.12)
        local cross = addon.Label(close, "X", "GameFontNormal")
        cross:SetPoint("CENTER", close, "CENTER", 0, 0)
        close:SetScript("OnClick", function() popup:Hide() end)
        local picker = addon.CreatePicker(popup)
        picker:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -42)
        picker:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -14, 12)
        popup.picker = picker
        popup:SetScript("OnHide", function() popup:StopMovingOrSizing() end)
        UISpecialFrames[#UISpecialFrames + 1] = "QueenEEmotePicker"
    end
    if popup:IsShown() then popup:Hide() else popup:Show() end
end

local function setMinimapVisible(visible)
    db.minimap.hide = not visible
    if visible then icon:Show(addonName) else icon:Hide(addonName) end
    if settingsPanel then settingsPanel.minimapToggle:SetChecked(visible) end
end

local function registerSettings()
    if category then return true end
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return false end
    settingsPanel = CreateFrame("Frame", "QueenEEmoteSettings", UIParent)
    settingsPanel:Hide()
    local title = addon.Label(settingsPanel, "QueenE Emotes", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", settingsPanel, "TOPLEFT", 16, -16)
    local toggle = CreateFrame("CheckButton", nil, settingsPanel)
    settingsPanel.minimapToggle = toggle
    toggle:SetSize(22, 22)
    toggle:SetPoint("TOPLEFT", settingsPanel, "TOPLEFT", 16, -48)
    addon.Fill(toggle, "BACKGROUND", 0.16, 0.16, 0.19)
    local checked = toggle:CreateTexture(nil, "ARTWORK")
    checked:SetPoint("TOPLEFT", toggle, "TOPLEFT", 4, -4)
    checked:SetPoint("BOTTOMRIGHT", toggle, "BOTTOMRIGHT", -4, 4)
    checked:SetColorTexture(0.95, 0.77, 0.25, 1)
    toggle:SetCheckedTexture(checked)
    local label = addon.Label(toggle, "Show minimap button")
    label:SetPoint("LEFT", toggle, "RIGHT", 8, 0)
    toggle:SetScript("OnClick", function(self) setMinimapVisible(self:GetChecked()) end)
    local hint = addon.Label(settingsPanel, "Browse QueenE emotes below. /qne opens the separate picker.", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", settingsPanel, "TOPLEFT", 16, -82)
    hint:SetPoint("TOPRIGHT", settingsPanel, "TOPRIGHT", -16, -82)
    local picker = addon.CreatePicker(settingsPanel)
    picker:SetPoint("TOPLEFT", settingsPanel, "TOPLEFT", 16, -110)
    picker:SetPoint("BOTTOMRIGHT", settingsPanel, "BOTTOMRIGHT", -16, 16)
    settingsPanel.picker = picker
    settingsPanel:SetScript("OnShow", function() toggle:SetChecked(not db.minimap.hide) end)
    category = Settings.RegisterCanvasLayoutCategory(settingsPanel, "QueenE Emotes")
    Settings.RegisterAddOnCategory(category)
    return true
end

local function openSettings()
    if InCombatLockdown() then
        print("QueenE: Open Settings after combat.")
        return
    end
    if registerSettings() and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    else
        print("QueenE: Settings is not available yet. Open Settings > AddOns, or use /qne for the picker.")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        if type(TwitchEmotesQueenEDB) ~= "table" then TwitchEmotesQueenEDB = {} end
        db = TwitchEmotesQueenEDB
        if type(db.minimap) ~= "table" then db.minimap = { hide = false, minimapPos = 225 } end
        local emote = addon.pickerEmotes[1]
        for _, candidate in ipairs(addon.pickerEmotes) do
            if candidate.name == "qneWheeze" then
                emote = candidate
                break
            end
        end
        local dataObject = broker:NewDataObject(addonName, {
            type = "launcher", text = "QueenE Emotes",
            icon = emote and emote.path or "Interface\\Icons\\INV_Misc_QuestionMark",
            iconCoords = emote and emote.animation and { TwitchEmotes_GetTexCoordsForFrame(emote.animation, 0) } or {0, 1, 0, 1},
            OnClick = function(_, button)
                if button == "RightButton" then openSettings() else togglePicker() end
            end,
            OnTooltipShow = function(tooltip)
                tooltip:SetText("QueenE Emotes\nLeft-click: picker\nRight-click: settings\nDrag: move button", 1, 0.82, 0)
            end,
        })
        icon:Register(addonName, dataObject, db.minimap)
        SLASH_QUEENEEMOTES1 = "/qne"
        SlashCmdList.QUEENEEMOTES = function(message)
            if message:lower():match("^%s*settings%s*$") then openSettings() else togglePicker() end
        end
    end
    -- Also retry when Blizzard loads Settings on demand. No polling required.
    if db and registerSettings() then self:UnregisterEvent("ADDON_LOADED") end
    if event == "PLAYER_LOGIN" then self:UnregisterEvent("PLAYER_LOGIN") end
end)
