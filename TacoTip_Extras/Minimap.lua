local addonName, namespace = ...

if type(namespace) ~= "table" then
    return
end

local MinimapButton = {}
rawset(namespace, "Minimap", MinimapButton)

local Core = namespace.Core

-- Bound at file scope. TacoExtrasApplyLocale MUTATES this table rather than
-- replacing it, so the reference stays live across a language change.
local L = _G.TACOEXTRAS_LOCALE or {}

local ICON_PATH = "Interface\\AddOns\\TacoTip_Extras\\tt-2"
local BORDER_PATH = "Interface\\Minimap\\MiniMap-TrackingBorder"
local HIGHLIGHT_PATH = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"
local BACKGROUND_PATH = "Interface\\Minimap\\UI-Minimap-Background"
local DEFAULT_ANGLE = 225
local MAX_RADIUS = 140

local settings
local button
local initialized = false
local dragging = false

---@param value TacoTipExtrasValue?
---@return boolean
local function isFinite(value)
    if Core and type(Core.IsSecretValue) == "function" and Core.IsSecretValue(value) then
        return false
    end
    return type(value) == "number"
        and value == value
        and value ~= math.huge
        and value ~= -math.huge
end

---@param value number?
---@return number
local function normalizeAngle(value)
    if type(value) ~= "number" or not isFinite(value) then
        return DEFAULT_ANGLE
    end
    value = value % 360
    if value < 0 then
        value = value + 360
    end
    return value
end

---@return table?
local function minimapSettings()
    if type(settings) == "table" and type(settings.minimap) == "table" then
        return settings.minimap --[[@as table]]
    end
    return nil
end

local function minimapRadius()
    local minimap = _G.Minimap
    if type(minimap) ~= "table" then
        return math.max(0, math.min(MAX_RADIUS, 140 * 0.5 + 4))
    end
    local width = 140
    if type(minimap.GetWidth) == "function" then
        local okW, rawW = pcall(minimap.GetWidth, minimap)
        if okW and isFinite(rawW) and type(rawW) == "number" and rawW >= 0 then
            width = rawW
        end
    end
    local height = 140
    if type(minimap.GetHeight) == "function" then
        local okH, rawH = pcall(minimap.GetHeight, minimap)
        if okH and isFinite(rawH) and type(rawH) == "number" and rawH >= 0 then
            height = rawH
        end
    end
    return math.max(0, math.min(MAX_RADIUS, math.min(width, height) * 0.5 + 4))
end

---@param y number
---@param x number
---@return number?
local function quadrantAngle(y, x)
    if x > 0 then
        return math.atan(y / x)
    elseif x < 0 and y >= 0 then
        return math.atan(y / x) + math.pi
    elseif x < 0 and y < 0 then
        return math.atan(y / x) - math.pi
    elseif y > 0 then
        return math.pi * 0.5
    elseif y < 0 then
        return -math.pi * 0.5
    end
    return nil
end

local function updateAngleFromCursor()
    local config = minimapSettings()
    local minimap = _G.Minimap
    if not config
        or type(_G.GetCursorPosition) ~= "function"
        or type(minimap) ~= "table"
        or type(minimap.GetEffectiveScale) ~= "function"
        or type(minimap.GetCenter) ~= "function" then
        return false
    end

    local okS, scale = pcall(minimap.GetEffectiveScale, minimap)
    local okC, centerX, centerY = pcall(minimap.GetCenter, minimap)
    local okP, cursorX, cursorY = pcall(_G.GetCursorPosition)
    if not okS or not okC or not okP
        or type(scale) ~= "number" or not isFinite(scale) or scale <= 0
        or type(centerX) ~= "number" or not isFinite(centerX)
        or type(centerY) ~= "number" or not isFinite(centerY)
        or type(cursorX) ~= "number" or not isFinite(cursorX)
        or type(cursorY) ~= "number" or not isFinite(cursorY) then
        return false
    end

    local x = cursorX / scale - centerX
    local y = cursorY / scale - centerY
    local radians = quadrantAngle(y, x)
    if not radians then
        return false
    end
    config.angle = normalizeAngle(radians * 180 / math.pi)
    MinimapButton.RefreshPosition()
    return true
end

local function onDragUpdate()
    if dragging then
        updateAngleFromCursor()
    end
end

---@param self Button
local function onDragStart(self)
    dragging = true
    self:SetScript("OnUpdate", onDragUpdate)
    updateAngleFromCursor()
end

---@param self Button
local function onDragStop(self)
    updateAngleFromCursor()
    dragging = false
    self:SetScript("OnUpdate", nil)
end

---@param ... TacoTipExtrasValue?
---@return boolean?
local function onClick(...)
    local mouseButton = select(2, ...) --[[@as string?]]
    -- Left opens the leaderboard, right opens settings. Both are guarded: either
    -- module can be absent if its file failed to load, and a click must never
    -- raise just because the other half of the addon is missing.
    if mouseButton == "RightButton" then
        local options = namespace.Options
        if type(options) == "table" and type(options.Toggle) == "function" then
            return options.Toggle()
        end
        return false
    end
    if mouseButton ~= nil and mouseButton ~= "LeftButton" then
        return false
    end
    local browser = namespace.RankBrowser
    if type(browser) == "table" and type(browser.Toggle) == "function" then
        return browser.Toggle()
    end
    return false
end

---@param self Button
local function onEnter(self)
    local tooltip = _G.GameTooltip
    if type(tooltip) ~= "table"
        or type(tooltip.SetOwner) ~= "function"
        or type(tooltip.SetText) ~= "function"
        or type(tooltip.AddLine) ~= "function" then
        return
    end
    tooltip:SetOwner(self, "ANCHOR_LEFT")
    tooltip:SetText(L["MINIMAP_HINT"] or "TacoTip Extras", 1, 1, 1)
    tooltip:AddLine(L["MINIMAP_HINT_LEFT"] or "Left-click: leaderboard")
    tooltip:AddLine(L["MINIMAP_HINT_RIGHT"] or "Right-click: settings")
    tooltip:AddLine(L["MINIMAP_HINT_DRAG"] or "Drag to move")
    if type(tooltip.Show) == "function" then
        tooltip:Show()
    end
end

local function onLeave()
    local tooltip = _G.GameTooltip
    if type(tooltip) == "table" and type(tooltip.Hide) == "function" then
        tooltip:Hide()
    end
end

local function createButton()
    if button then
        return button
    end

    local minimap = _G.Minimap
    if type(_G.CreateFrame) ~= "function" or type(minimap) ~= "table" then
        return nil
    end

    -- Named, so the button is reachable as a global for users who want to move
    -- or hide it themselves. Phase 1 rebranded the folder, the TOC and the
    -- saved variables, but this name is a bare global rather than a path, so no
    -- automatic rename reached it and it still advertised the old add-on.
    button = CreateFrame(
        "Button",
        addonName .. "MinimapButton",
        minimap
    )
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    if type(button.SetFrameLevel) == "function"
        and type(minimap.GetFrameLevel) == "function" then
        local okLvl, lvl = pcall(minimap.GetFrameLevel, minimap)
        if okLvl and isFinite(lvl) then
            button:SetFrameLevel(lvl + 5)
        end
    end
    -- BOTH buttons, or the right-click branch in onClick() is unreachable: WoW
    -- only delivers the mouse buttons a frame has registered for, so a button
    -- registered for LeftButtonUp alone receives no right-click event at all.
    -- That is a silent failure -- the handler is correct and simply never runs.
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture(BACKGROUND_PATH)
    background:SetSize(24, 24)
    background:SetPoint("CENTER", button, "CENTER", 0, 0)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON_PATH)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture(BORDER_PATH)
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

    button:SetHighlightTexture(HIGHLIGHT_PATH, "ADD")
    button:SetScript("OnClick", onClick)
    button:SetScript("OnDragStart", onDragStart)
    button:SetScript("OnDragStop", onDragStop)
    button:SetScript("OnEnter", onEnter)
    button:SetScript("OnLeave", onLeave)
    button:SetScript("OnHide", function(self)
        if dragging then
            dragging = false
            self:SetScript("OnUpdate", nil)
        end
    end)
    return button
end

---@param runtimeSettings table?
---@return boolean
function MinimapButton.Initialize(runtimeSettings)
    if type(runtimeSettings) ~= "table" then
        return false
    end
    settings = runtimeSettings
    if initialized then
        MinimapButton.ApplySettings()
        return true
    end
    if not createButton() then
        return false
    end
    initialized = true
    MinimapButton.ApplySettings()
    return true
end

---@return boolean
function MinimapButton.ApplySettings()
    if not initialized or not button then
        return false
    end
    MinimapButton.RefreshPosition()
    local config = minimapSettings()
    local shown = type(settings) == "table"
        and settings.enabled == true
        and config ~= nil
        and config.show == true
    if shown then
        button:Show()
    else
        button:Hide()
    end
    return shown
end

---@return boolean
function MinimapButton.RefreshPosition()
    local config = minimapSettings()
    if not button or not config or type(_G.Minimap) ~= "table" then
        return false
    end
    config.angle = normalizeAngle(config.angle)
    local radians = config.angle * math.pi / 180
    local radius = minimapRadius()
    button:ClearAllPoints()
    button:SetPoint(
        "CENTER",
        _G.Minimap,
        "CENTER",
        math.cos(radians) * radius,
        math.sin(radians) * radius
    )
    return true
end
