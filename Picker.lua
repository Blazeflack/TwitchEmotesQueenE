local _, addon = ...
local CELL = 48
local isSecret = issecretvalue or function() return false end

function addon.FilterEmotes(query)
    local result = {}
    query = query:lower():match("^%s*(.-)%s*$")
    for _, emote in ipairs(addon.pickerEmotes) do
        if emote.name:lower():find(query, 1, true) then result[#result + 1] = emote end
    end
    return result
end

function addon.GridLayout(width, height, count)
    local columns = math.max(1, math.floor(width / CELL))
    local rows = math.max(1, math.floor(height / CELL))
    return columns, rows, math.max(0, math.ceil(count / columns) - rows)
end

-- Insert text only from a user click. Never send messages or read chat contents.
function addon.InsertEmote(name)
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return false, "Chat insertion is unavailable while chat is restricted."
    end
    if not ChatEdit_GetActiveWindow or not ChatEdit_ChooseBoxForSend or not ChatEdit_ActivateChat then
        return false, "Open a chat field before choosing an emote."
    end
    local editBox = ChatEdit_GetActiveWindow() or ChatEdit_ChooseBoxForSend()
    if not editBox then return false, "No chat field is available." end
    ChatEdit_ActivateChat(editBox)
    -- Leading/trailing spaces separate the token even when inserted mid-draft.
    editBox:Insert(" " .. name .. " ")
    return true
end

function addon.Fill(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetAllPoints(parent)
    texture:SetColorTexture(r, g, b, a or 1)
    return texture
end

function addon.Label(parent, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetText(text)
    label:SetJustifyH("LEFT")
    return label
end

local function paintFrame(button, now)
    local data = button.emote.animation
    if not data then return end
    local frame = math.floor((now * data.framerate) % data.nFrames)
    if frame == button.lastFrame then return end
    button.lastFrame = frame
    button.image:SetTexCoord(TwitchEmotes_GetTexCoordsForFrame(data, frame))
end

-- The same widget is instantiated in the popup and in Blizzard's canvas panel.
-- Recycled buttons cover only the visible grid, not all 115 emotes.
function addon.CreatePicker(parent)
    local picker = CreateFrame("Frame", nil, parent)
    picker.buttons, picker.filtered, picker.row = {}, addon.FilterEmotes(""), 0

    local search = CreateFrame("EditBox", nil, picker)
    picker.search = search
    search:SetPoint("TOPLEFT", picker, "TOPLEFT", 0, 0)
    search:SetPoint("TOPRIGHT", picker, "TOPRIGHT", 0, 0)
    search:SetHeight(30)
    search:SetAutoFocus(false)
    search:SetFontObject(GameFontHighlight)
    search:SetMaxLetters(80)
    search:SetTextInsets(10, 10, 0, 0)
    addon.Fill(search, "BACKGROUND", 0.08, 0.08, 0.10)
    local placeholder = addon.Label(search, "Search QueenE emotes...", "GameFontDisable")
    placeholder:SetPoint("LEFT", search, "LEFT", 10, 0)

    local grid = CreateFrame("Frame", nil, picker)
    picker.grid = grid
    grid:SetPoint("TOPLEFT", picker, "TOPLEFT", 0, -40)
    grid:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -24, 28)
    grid:EnableMouseWheel(true)

    local scrollbar = CreateFrame("Slider", nil, picker)
    picker.scrollbar = scrollbar
    scrollbar:SetPoint("TOPRIGHT", grid, "TOPRIGHT", 20, -4)
    scrollbar:SetPoint("BOTTOMRIGHT", grid, "BOTTOMRIGHT", 20, 4)
    scrollbar:SetWidth(12)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetValueStep(1)
    scrollbar:SetObeyStepOnDrag(true)
    addon.Fill(scrollbar, "BACKGROUND", 0.08, 0.08, 0.10)
    local thumb = scrollbar:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(12, 28)
    thumb:SetColorTexture(0.75, 0.60, 0.25, 1)
    scrollbar:SetThumbTexture(thumb)
    scrollbar:SetMinMaxValues(0, 0)
    scrollbar:SetValue(0)

    local status = addon.Label(picker, "Click an emote to insert its name.", "GameFontHighlightSmall")
    picker.status = status
    status:SetPoint("BOTTOMLEFT", picker, "BOTTOMLEFT", 0, 4)
    status:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", 0, 4)
    local empty = addon.Label(grid, "No matching emotes.")
    empty:SetPoint("CENTER", grid, "CENTER", 0, 0)
    empty:Hide()

    local function hideTooltip()
        if picker.hovered then GameTooltip:Hide(); picker.hovered = nil end
    end

    local function animate(self, elapsed)
        self.elapsed = (self.elapsed or 0) + elapsed
        if self.elapsed < 1 / 30 then return end
        self.elapsed = 0
        local now = GetTime()
        for _, button in ipairs(self.buttons) do
            if button.emote and button:IsShown() then paintFrame(button, now) end
        end
    end

    local function newButton()
        local button = CreateFrame("Button", nil, grid)
        button:SetSize(44, 44)
        addon.Fill(button, "BACKGROUND", 0.11, 0.11, 0.14)
        local highlight = addon.Fill(button, "HIGHLIGHT", 0.8, 0.65, 0.3, 0.25)
        button:SetHighlightTexture(highlight)
        button.image = button:CreateTexture(nil, "ARTWORK")
        button.image:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.image:SetSize(36, 36)
        button:SetScript("OnEnter", function(self)
            if not self.emote then return end
            picker.hovered = self
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.emote.name, 1, 0.82, 0)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", hideTooltip)
        button:SetScript("OnClick", function(self)
            if not self.emote then return end
            search:ClearFocus()
            local ok, reason = addon.InsertEmote(self.emote.name)
            status:SetText(ok and (self.emote.name .. " inserted into chat.") or reason)
        end)
        button:EnableMouseWheel(true)
        button:SetScript("OnMouseWheel", function(_, delta)
            scrollbar:SetValue(picker.row - delta)
        end)
        return button
    end

    function picker:Refresh()
        if not self:IsVisible() or grid:GetWidth() < CELL or grid:GetHeight() < CELL then return end
        hideTooltip()
        local columns, rows, maxRow = addon.GridLayout(grid:GetWidth(), grid:GetHeight(), #self.filtered)
        self.row = math.min(self.row, maxRow)
        self.updatingScroll = true
        scrollbar:SetMinMaxValues(0, maxRow)
        scrollbar:SetValue(self.row)
        self.updatingScroll = false
        if maxRow > 0 then scrollbar:Show() else scrollbar:Hide() end
        local start = self.row * columns
        local count = math.min(columns * rows, #self.filtered - start)
        local animated = false
        local now = GetTime()
        for i = 1, count do
            local button = self.buttons[i]
            if not button then button = newButton(); self.buttons[i] = button end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", grid, "TOPLEFT", ((i - 1) % columns) * CELL, -math.floor((i - 1) / columns) * CELL)
            button.emote, button.lastFrame = self.filtered[start + i], nil
            button.image:SetTexture(button.emote.path)
            if button.emote.animation then
                animated = true
                paintFrame(button, now)
            else
                button.image:SetTexCoord(0, 1, 0, 1)
            end
            button:Show()
        end
        for i = count + 1, #self.buttons do self.buttons[i].emote = nil; self.buttons[i]:Hide() end
        if count == 0 then empty:Show() else empty:Hide() end
        status:SetText(string.format("%d emotes  |  Click to insert into chat.", #self.filtered))
        self:SetScript("OnUpdate", animated and animate or nil)
    end

    scrollbar:SetScript("OnValueChanged", function(_, value)
        if picker.updatingScroll then return end
        picker.row = math.max(0, math.floor(value + 0.5))
        picker:Refresh()
    end)
    grid:SetScript("OnMouseWheel", function(_, delta) scrollbar:SetValue(picker.row - delta) end)
    grid:SetScript("OnSizeChanged", function() picker:Refresh() end)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        if isSecret(text) then return end
        if text == "" then placeholder:Show() else placeholder:Hide() end
        picker.filtered, picker.row = addon.FilterEmotes(text), 0
        picker:Refresh()
    end)
    picker:SetScript("OnShow", function(self) self:Refresh() end)
    picker:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        self.elapsed = 0
        search:ClearFocus()
        hideTooltip()
    end)
    return picker
end
