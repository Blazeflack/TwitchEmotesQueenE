local _, addon = ...
local owned = {}
local categories = {}
local names = {}
addon.pickerEmotes = {}

-- Use the public registration API; only our own paths get animation overrides.
for _, emote in ipairs(addon.emotes) do
    local path = "Interface\\AddOns\\TwitchEmotesQueenE\\Emotes\\" .. emote.name .. ".tga"
    if not TwitchEmotes_emoticons[emote.name] and not TwitchEmotes_defaultpack[emote.name] then
        if emote.animation then
            owned[path] = emote.animation
            TwitchEmotes_animation_metadata[path] = emote.animation
            TwitchEmotes:AddEmote(emote.name, emote.name, path)
        else
            TwitchEmotes:AddEmote(emote.name, emote.name, path .. ":28:28")
        end
        names[#names + 1] = emote.name
        addon.pickerEmotes[#addon.pickerEmotes + 1] = {
            name = emote.name, path = path, animation = emote.animation,
        }
    end
end

for start = 1, #names, 40 do
    local group = {}
    for i = start, math.min(start + 39, #names) do group[#group + 1] = names[i] end
    local index = #TwitchEmotes_dropdown_options + 1
    local previous = Emoticons_Settings.FAVEMOTES[index]
    TwitchEmotes:AddCategory("QueenE " .. math.floor((start - 1) / 40 + 1), group)
    if previous ~= nil then Emoticons_Settings.FAVEMOTES[index] = previous end
    categories[index] = true
end

-- Existing edit boxes retain this table by reference. When autocomplete is
-- disabled, TwitchEmotes builds the list itself when it is first enabled.
if AllTwitchEmoteNames then
    local present = {}
    for _, name in ipairs(AllTwitchEmoteNames) do present[name] = true end
    for _, name in ipairs(names) do
        if not present[name] then AllTwitchEmoteNames[#AllTwitchEmoteNames + 1] = name end
    end
    table.sort(AllTwitchEmoteNames)
end

local function bounds(data, frame)
    local left = (frame % data.columns) * data.frameWidth
    local top = math.floor(frame / data.columns) * data.frameHeight
    return left, left + data.frameWidth, top, top + data.frameHeight
end

local originalDimensions = TwitchEmotes_BuildEmoteFrameStringWithDimensions
function TwitchEmotes_BuildEmoteFrameStringWithDimensions(path, data, frame, width, height)
    if owned[path] ~= data then return originalDimensions(path, data, frame, width, height) end
    local left, right, top, bottom = bounds(data, frame)
    return string.format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t",
        path, width or 28, height or 28, data.imageWidth, data.imageHeight,
        left, right, top, bottom)
end

local originalBuild = TwitchEmotes_BuildEmoteFrameString
function TwitchEmotes_BuildEmoteFrameString(path, data, frame)
    if owned[path] ~= data then return originalBuild(path, data, frame) end
    return TwitchEmotes_BuildEmoteFrameStringWithDimensions(path, data, frame, 28, 28)
end

local originalCoords = TwitchEmotes_GetTexCoordsForFrame
local ownedMetadata = {}
for _, data in pairs(owned) do ownedMetadata[data] = true end
function TwitchEmotes_GetTexCoordsForFrame(data, frame)
    if not ownedMetadata[data] then return originalCoords(data, frame) end
    local left, right, top, bottom = bounds(data, frame)
    return left / data.imageWidth, right / data.imageWidth,
        top / data.imageHeight, bottom / data.imageHeight
end

local originalUpdate = TwitchEmotesAnimator_UpdateEmoteInFontString
local isSecret = issecretvalue or function() return false end
local function updateQueenE(font, width, height)
    if font.IsForbidden and font:IsForbidden() then return end
    local text = font:GetText()
    if isSecret(text) then return end
    if not text then return end
    local updated = text:gsub("|T([^|]+)|t", function(texture)
        local path = texture:match("^([^:]+)")
        local data = owned[path]
        if not data then return "|T" .. texture .. "|t" end
        local frame = TwitchEmotes_GetCurrentFrameNum(data)
        if width ~= nil or height ~= nil then
            return TwitchEmotes_BuildEmoteFrameStringWithDimensions(path, data, frame, width, height)
        end
        -- Mirrored chat can alter display size/offsets. Retain those and any
        -- color suffix, replacing only the sheet dimensions and frame crop.
        local args = texture:sub(#path + 1)
        local prefix, suffix = args:match("^(:[^:]*:[^:]*:[^:]*:[^:]*:)[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*(.*)$")
        if not prefix then return "|T" .. texture .. "|t" end
        local left, right, top, bottom = bounds(data, frame)
        return string.format("|T%s%s%d:%d:%d:%d:%d:%d%s|t", path, prefix,
            data.imageWidth, data.imageHeight, left, right, top, bottom, suffix)
    end)
    if updated ~= text then
        font:SetText(updated)
    end
end

function TwitchEmotesAnimator_UpdateEmoteInFontString(font, width, height)
    originalUpdate(font, width, height)
    updateQueenE(font, width, height)
end

-- Christmas 2026 caches animated chat lines with a private filter that only
-- recognises its own asset folder. Add QueenE after its public chat updater.
-- The original owns the clock, window discovery and redraw callbacks, whose
-- global UpdateChatFrame call also comes through this wrapper.
local originalChatUpdate = TwitchEmotesAnimator_UpdateChatFrame
if type(originalChatUpdate) == "function" then
    function TwitchEmotesAnimator_UpdateChatFrame(source)
        originalChatUpdate(source)
        if not Emoticons_Settings.ENABLE_ANIMATEDEMOTES then return end
        if not source or (source.IsForbidden and source:IsForbidden()) then return end
        local modules = EllesmereUI and EllesmereUI._ModuleNS
        local module = type(modules) == "table" and modules.EllesmereUIChat
        local windows = type(module) == "table" and module._chatWins
        local window = type(windows) == "table" and windows[source]
        local mirror = type(window) == "table" and window.smf
        local frame = source
        if type(mirror) == "table" and type(mirror.IsShown) == "function"
            and not (mirror.IsForbidden and mirror:IsForbidden())
            and mirror:IsShown() and type(mirror.visibleLines) == "table" then
            frame = mirror
        end
        if not frame:IsShown() or type(frame.visibleLines) ~= "table" then return end
        if frame ~= source and TwitchEmotes_HoverChatFrame == source then return end
        for _, line in ipairs(frame.visibleLines) do
            if not TwitchEmotes_HoverMessageInfo or line.messageInfo ~= TwitchEmotes_HoverMessageInfo then
                if frame == source then updateQueenE(line, 28, 28)
                else updateQueenE(line) end
            end
        end
    end
end

-- The upstream statistics animation also hardcodes its own asset folder.
-- Reuse its existing OnUpdate caller and clock; no extra frame or timer.
local originalOnUpdate = TwitchEmotesAnimator_OnUpdate
local elapsedSinceStats = 0
local function updateTop(texture, keys)
    local path = keys and TwitchEmotes_defaultpack[keys[1]]
    local data = path and owned[path]
    if texture and data then
        texture:SetTexCoord(TwitchEmotes_GetTexCoordsForFrame(data, TwitchEmotes_GetCurrentFrameNum(data)))
    end
end
function TwitchEmotesAnimator_OnUpdate(self, elapsed)
    originalOnUpdate(self, elapsed)
    elapsedSinceStats = elapsedSinceStats + elapsed
    if elapsedSinceStats < 0.033 then return end
    elapsedSinceStats = 0
    if TwitchStatsScreen and TwitchStatsScreen:IsVisible() then
        updateTop(TwitchStatsScreen.topSentEmoteTexture, TwitchEmoteSentStatKeys)
        updateTop(TwitchStatsScreen.topSeenEmoteTexture, TwitchEmoteRecievedStatKeys)
    end
end

-- Upstream dropdown entries otherwise display the entire spritesheet.
-- Like its built-in menu, our menu uses a still preview; chat animates it.
local dropdown = Emoticons_LoadMiniMapDropdown
local lib = LibStub:GetLibrary("LibUIDropDownMenu-4.0")
local function loadDropdown(self, level, menuList)
    if (level or 1) == 1 or not categories[menuList] then
        return dropdown(self, level, menuList)
    end
    local category = TwitchEmotes_dropdown_options[menuList]
    for i = 2, #category do
        local name = category[i]
        local path = TwitchEmotes_defaultpack[name]
        local data = owned[path]
        local preview = data and TwitchEmotes_BuildEmoteFrameStringWithDimensions(path, data, 0, 28, 28)
            or ("|T" .. path .. "|t")
        local info = lib:UIDropDownMenu_CreateInfo()
        info.isNotRadio, info.notCheckable, info.notClickable = true, true, false
        info.text, info.value, info.func = preview .. " " .. name, name, Emoticons_Dropdown_OnClick
        lib:UIDropDownMenu_AddButton(info, level)
    end
end
lib:UIDropDownMenu_Initialize(EmoticonMiniMapDropDown, loadDropdown, "MENU", 1)
