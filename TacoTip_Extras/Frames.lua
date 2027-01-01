local addonName, namespace = ...

if type(namespace) ~= "table"
    or type(namespace.Scanner) ~= "table"
    or type(namespace.Cache) ~= "table"
    or type(namespace.TacoTipAdapter) ~= "table" then
    return
end

local Scanner = namespace.Scanner
local Cache = namespace.Cache
local Adapter = namespace.TacoTipAdapter
local Core = namespace.Core

-- Bound at file scope. TacoExtrasApplyLocale MUTATES this table rather than
-- replacing it, so the reference stays live across a language change.
local L = (_G.TACOEXTRAS_LOCALE or {}) --[[@as table<string, string>]]
local Frames = {}
namespace.Frames = Frames

local MODES = {
    Disabled = true,
    Basic = true,
    Detailed = true,
}

local ROW_SPACING = 14
local MINIMUM_WIDTH = 150
local MAXIMUM_WIDTH = 210
local HANDLE_HEIGHT = 14
local POSITION_LIMIT = 4096

-- WoW Forever's character window is TACOTIP'S OWN layout: a
-- `foreverStatsFooter` parented to `CharacterStatsPaneScrollBox` that draws
-- GearScore / iLvl at the top of the stats pane (main.lua
-- RefreshForeverCharacterStatsFooter). The Extras character summary is a
-- PAPER-DOLL block -- the Classic/Retail overlay style -- so on Forever it is
-- the wrong surface: enabling it used to lease/hide TacoTip's stats-pane
-- footer and replace it with the Classic-looking overlay, which is why the
-- Forever character screen lost its native header and "looked like Classic".
--
-- So on Forever the character window is left entirely to TacoTip: no paper-doll
-- block, no view lease, no footer hide. The inspect window keeps the Extras
-- summary (TacoTip's inspect display is the same overlay on every client).
-- Client identity is delegated like everywhere else here (Core ->
-- LibForeverInspector), never derived from WOW_PROJECT_ID.
local function characterUsesTacoTipForeverDisplay()
    local core = namespace.Core
    if type(core) ~= "table" or type(core.IsForeverClient) ~= "function" then
        return false
    end
    local ok, isForever = pcall(core.IsForeverClient)
    if not ok then
        -- Fail closed: an identity probe that RAISES must not proceed to
        -- lease/hide on Forever (the native footer is TacoTip's there).
        return true
    end
    return isForever == true
end

local BRAND_RED, BRAND_GREEN, BRAND_BLUE = 0.60, 0.46, 0.82
local GOLD_RED, GOLD_GREEN, GOLD_BLUE = 0.83, 0.66, 0.29
local POSITIVE_RED, POSITIVE_GREEN, POSITIVE_BLUE = 0.35, 0.82, 0.48
local NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE = 0.82, 0.82, 0.82
local MUTED_RED, MUTED_GREEN, MUTED_BLUE = 0.58, 0.56, 0.64

local settings
local initialized = false
local eventFrame
local localListener
local remoteListener
local secureHooks = {}

-- ---------------------------------------------------------------------------
-- The bounded-callback boundary
-- ---------------------------------------------------------------------------
--
-- EVERY callback this add-on registers on a Blizzard frame or on a Blizzard
-- function is wrapped by boundedCallback below. A raise inside a HookScript
-- handler or inside a hooksecurefunc post-hook does NOT stay inside this
-- add-on: it unwinds through the client's own frame script, so the rest of
-- Blizzard's handler for that frame never runs. The player sees a broken
-- character pane or a broken inspect pane -- and the add-on has no idea why.
--
-- So every registered callback is bounded: the raise is caught HERE, counted,
-- and named. The counter and the last message are surfaced by /ex debug
-- (Core.lua's surfaces block), so a broken surface is diagnosable instead of
-- merely broken.
--
-- The wrapper returns NOTHING. That is deliberate and safe: the four script
-- types registered below (OnShow, OnHide, OnSizeChanged and the three
-- hooksecurefunc post-hooks) all ignore the handler's return value, and the
-- hooks themselves return nothing today. Forcing a return arity here would
-- be a behaviour change for no gain.
local hookCallbackErrors = 0
local lastHookCallbackError = nil
local hookSkipped = 0
local hookFailed = 0
local lastHookFailure = nil

--- Hook a Blizzard frame's script ONLY when that frame declares it.
---
--- `Frame:HookScript` raises "bad argument #2 to 'HookScript' (Usage:
--- self:HookScript(scriptTypeName, script))" when the frame does not declare
--- the script. That is the failure that aborted the MAIN add-on's whole
--- Retail load in 0.7.8 (main.lua:2918-2929: the unguarded hook "threw at
--- FILE SCOPE on Retail, which aborted the remainder of main.lua").
---
--- The paper-doll frames declare NO `OnSizeChanged` on any of the five
--- clients (the classic chain declares OnLoad / OnEvent / OnShow / OnHide and
--- nothing else), so an unguarded hook on it raises, the raise unwinds the
--- whole bind, and the equipment window is left unbound with nothing but a
--- line in the initialization ledger to say so.
---
--- Every skip and every failure is counted, so /ex debug can say what was
--- not hooked instead of leaving it silent.
---@param frame Frame?
---@param scriptName string
---@param handler function
---@param label string?
---@return boolean
local function hookIfDeclared(frame, scriptName, handler, label)
    if (not frame or type(frame) ~= "table" or type(frame.HasScript) ~= "function"
        or type(frame.HookScript) ~= "function") then
        hookSkipped = hookSkipped + 1
        lastHookFailure = tostring(label or scriptName) .. ": frame cannot be hooked"
        return false
    end
    if (not frame:HasScript(scriptName)) then
        hookSkipped = hookSkipped + 1
        lastHookFailure = tostring(label or scriptName) .. ": the frame does not declare " .. tostring(scriptName)
        return false
    end
    local ok, err = pcall(frame.HookScript, frame, scriptName, handler)
    if (not ok) then
        hookFailed = hookFailed + 1
        lastHookFailure = tostring(label or scriptName) .. ": " .. tostring(err)
        return false
    end
    return true
end

---@param label string
---@param fn function
---@return function
local function boundedCallback(label, fn)
    -- The bounded body is a vararg function on purpose: it forwards the
    -- callback's arguments to `fn` unchanged.
    local function bounded(...)
        local ok, err = pcall(fn, ...)
        if not ok then
            hookCallbackErrors = hookCallbackErrors + 1
            lastHookCallbackError = label .. ": " .. tostring(err)
        end
    end
    return function(...)
        -- runUntainted: this callback is addon code inside a Blizzard frame's
        -- script chain (the character pane, the inspect pane, and the
        -- InspectFrame_Show / InspectFrame_UnitChanged / InspectSwitchTabs
        -- post-hooks). Uncontained, the client taints that frame; the taint
        -- reaches the game menu and the Logout/Quit button is refused
        -- (ADDON_ACTION_FORBIDDEN) -- the player cannot log out.
        --
        -- The pcall is INSIDE the containment on purpose: securecall swallows
        -- a raise and returns nil, so a pcall outside it would report the
        -- callback as having succeeded and the error counter would never
        -- move.
        return Core.RunUntainted(bounded, ...)
    end
end

-- The diagnostic snapshot /ex debug reads. Same shape as the other modules'
-- GetDebugState accessors.
---@return table
function Frames.GetDebugState()
    return {
        hookCallbackErrors = hookCallbackErrors,
        lastHookCallbackError = lastHookCallbackError,
        hookSkipped = hookSkipped,
        hookFailed = hookFailed,
        lastHookFailure = lastHookFailure,
    }
end

local CONTEXTS = {
    character = {
        key = "character",
        hostName = "PaperDollFrame",
        modelName = "CharacterModelFrame",
        positionKey = "characterPosition",
        defaultX = 72,
        defaultY = 320,
        fallbackBounds = { left = 72, right = 270, bottom = 220, top = 420 },
        leftSlots = {
            "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot",
            "CharacterBackSlot", "CharacterChestSlot", "CharacterShirtSlot",
            "CharacterTabardSlot", "CharacterWristSlot",
        },
        rightSlots = {
            "CharacterHandsSlot", "CharacterWaistSlot", "CharacterLegsSlot",
            "CharacterFeetSlot", "CharacterFinger0Slot", "CharacterFinger1Slot",
            "CharacterTrinket0Slot", "CharacterTrinket1Slot",
        },
        bottomSlots = {
            "CharacterMainHandSlot", "CharacterSecondaryHandSlot",
            "CharacterRangedSlot",
        },
    },
    inspect = {
        key = "inspect",
        hostName = "InspectPaperDollFrame",
        modelName = "InspectModelFrame",
        positionKey = "inspectPosition",
        defaultX = 72,
        defaultY = 180,
        fallbackBounds = { left = 62, right = 270, bottom = 92, top = 350 },
        leftSlots = {
            "InspectHeadSlot", "InspectNeckSlot", "InspectShoulderSlot",
            "InspectBackSlot", "InspectChestSlot", "InspectShirtSlot",
            "InspectTabardSlot", "InspectWristSlot",
        },
        rightSlots = {
            "InspectHandsSlot", "InspectWaistSlot", "InspectLegsSlot",
            "InspectFeetSlot", "InspectFinger0Slot", "InspectFinger1Slot",
            "InspectTrinket0Slot", "InspectTrinket1Slot",
        },
        bottomSlots = {
            "InspectMainHandSlot", "InspectSecondaryHandSlot", "InspectRangedSlot",
        },
    },
}

---@param value TacoTipExtrasValue?
---@return boolean
local function isFiniteNumber(value)
    if Core and type(Core.IsSecretValue) == "function" and Core.IsSecretValue(value) then
        return false
    end
    return type(value) == "number"
        and value == value
        and value ~= math.huge
        and value ~= -math.huge
end

---@param value TacoTipExtrasValue?
---@return boolean
local function validOffset(value)
    return isFiniteNumber(value) and math.abs(value --[[@as number]]) <= POSITION_LIMIT
end

---@return table?
local function equipmentSettings()
    local value = (type(settings) == "table" and settings.equipmentDisplay or nil) --[[@as table?]]
    if type(value) == "table" then
        return value
    end
    return nil
end

---@return string
local function currentMode()
    local equipment = equipmentSettings()
    local mode = (equipment and equipment.mode) --[[@as string?]]
    if type(mode) == "string" and MODES[mode] then
        return mode
    end
    return "Disabled"
end

---@return boolean
local function featureRequested()
    return type(settings) == "table"
        and settings.enabled == true
        and currentMode() ~= "Disabled"
end

---@param frame table?
---@return boolean
local function frameVisible(frame)
    if type(frame) ~= "table" then
        return false
    end
    if type(frame.IsVisible) == "function" then
        local ok, visible = pcall(frame.IsVisible, frame)
        if ok and not Core.IsSecretValue(visible) then
            return visible == true
        end
    end
    if type(frame.IsShown) == "function" then
        local ok, shown = pcall(frame.IsShown, frame)
        return ok and not Core.IsSecretValue(shown) and shown == true
    end
    return false
end

---@param context table
local function cancelDrag(context)
    context.drag = nil
    if context.handle and type(context.handle.SetScript) == "function" then
        context.handle:SetScript("OnUpdate", nil)
    end
end

---@param context table
local function cancelInspectExpiry(context)
    if context.key == "inspect" then
        context.expiryToken = nil
    end
end

local scheduleInspectExpiry

---@param guid TacoTipExtrasValue?
---@return boolean
local function validPlayerGUID(guid)
    -- Secret test first: `== ""` is a comparison on a secret string (raises), and
    -- the string.match fallback below would run a pattern match over a secret
    -- value. type() cannot tell a secret string from a plain one.
    if Core and type(Core.IsSecretValue) == "function" and Core.IsSecretValue(guid) then
        return false
    end
    if type(guid) ~= "string" or guid == "" then
        return false
    end
    if type(_G.GUIDIsPlayer) == "function" then
        local ok, player = pcall(_G.GUIDIsPlayer, guid)
        if not ok or player ~= true then
            return false
        end
    elseif not string.match(guid, "^Player%-%d+%-%x+$") then
        return false
    end
    return true
end

---@param unit string?
---@return string?
local function validateUnit(unit)
    if type(unit) ~= "string"
        or Core.IsSecretValue(unit)
        or unit == ""
        or type(_G.UnitExists) ~= "function"
        or type(_G.UnitIsPlayer) ~= "function"
        or type(_G.UnitGUID) ~= "function" then
        return nil
    end
    local existsOK, exists = pcall(_G.UnitExists, unit)
    local playerOK, player = pcall(_G.UnitIsPlayer, unit)
    local guidOK, guid = pcall(_G.UnitGUID, unit)
    if not existsOK or Core.IsSecretValue(exists) or exists ~= true
        or not playerOK or Core.IsSecretValue(player) or player ~= true
        or not guidOK or Core.IsSecretValue(guid) or not validPlayerGUID(guid) then
        return nil
    end
    local confirmOK, confirmed = pcall(_G.UnitGUID, unit)
    if not confirmOK or Core.IsSecretValue(confirmed) or not Core.SafeEquals(confirmed, guid) then
        return nil
    end
    return guid
end

---@param context table
---@return Frame|table?, Frame|table?, string?
local function validHostIdentity(context)
    local host = _G[context.hostName] --[[@as Frame|table?]]
    local model = _G[context.modelName] --[[@as Frame|table?]]
    if not model and context.key == "character" then
        model = _G.CharacterModelScene
    end
    if type(host) ~= "table" or type(model) ~= "table" then
        return nil, nil, "blizzard-equipment-frame-mismatch"
    end
    ---@cast host Frame|table
    ---@cast model Frame|table
    if type(host.HookScript) ~= "function"
        or type(host.CreateFontString) ~= "function"
        or type(host.GetRect) ~= "function"
        or type(model.GetParent) ~= "function" then
        return nil, nil, "blizzard-equipment-frame-mismatch"
    end
    local parentOK, parent = pcall(model.GetParent, model)
    if not parentOK or parent ~= host then
        return nil, nil, "blizzard-equipment-parent-mismatch"
    end
    return host, model, nil
end

---@param context table
---@return boolean, string?
local function boundContextIdentityValid(context)
    local host, model, reason = validHostIdentity(context)
    if not host or host ~= context.host or model ~= context.model then
        return false, reason or "blizzard-equipment-identity-changed"
    end
    if context.key == "inspect"
        and (_G.InspectFrame ~= context.inspectFrame
            or type(context.inspectFrame) ~= "table"
            or type(context.inspectFrame.HookScript) ~= "function") then
        return false, "blizzard-inspect-frame-identity-changed"
    end
    return true, nil
end

---@param text string
---@param red number?
---@param green number?
---@param blue number?
---@return string
local function colorText(text, red, green, blue)
    if type(text) ~= "string" then
        return ""
    end
    if type(red) ~= "number"
        or type(green) ~= "number"
        or type(blue) ~= "number"
        or not isFiniteNumber(red)
        or not isFiniteNumber(green)
        or not isFiniteNumber(blue) then
        return text
    end
    local r = math.floor(math.max(0, math.min(1, red)) * 255 + 0.5)
    local g = math.floor(math.max(0, math.min(1, green)) * 255 + 0.5)
    local b = math.floor(math.max(0, math.min(1, blue)) * 255 + 0.5)
    return string.format("|cff%02x%02x%02x%s|r", r, g, b, tostring(text))
end

---@param text string
---@return string
local function labelText(text)
    return colorText(text, BRAND_RED, BRAND_GREEN, BRAND_BLUE)
end

---@param value TacoTipExtrasValue?
---@return string?
local function displayNumber(value)
    if not isFiniteNumber(value) then
        return nil
    end
    ---@cast value number
    if value % 1 == 0 then
        return string.format("%d", value)
    end
    return string.format("%.2f", value)
end

---@param value TacoTipExtrasValue?
---@return string?
local function signedNumber(value)
    local displayed = displayNumber(value)
    if not displayed then
        return nil
    end
    if (value --[[@as number]]) >= 0 then
        return "+" .. displayed
    end
    return displayed
end

---@param red TacoTipExtrasValue?
---@param green TacoTipExtrasValue?
---@param blue TacoTipExtrasValue?
---@return boolean
local function validColor(red, green, blue)
    return isFiniteNumber(red) and (red --[[@as number]]) >= 0 and (red --[[@as number]]) <= 1
        and isFiniteNumber(green) and (green --[[@as number]]) >= 0 and (green --[[@as number]]) <= 1
        and isFiniteNumber(blue) and (blue --[[@as number]]) >= 0 and (blue --[[@as number]]) <= 1
end

---@param unit string?
---@return number, number, number
local function classColor(unit)
    if type(unit) == "string" and not Core.IsSecretValue(unit) and type(_G.UnitClass) == "function" then
        local ok, _, classToken = pcall(_G.UnitClass, unit)
        if ok and type(classToken) == "string" and not Core.IsSecretValue(classToken) then
            -- The CHAIN lives in Core (Core.GetClassColor), so this frame, the
            -- unit tooltip and the leaderboard row cannot drift apart. What
            -- stays here is this surface's own two rules: the colour must be
            -- three finite numbers in 0..1 (an out-of-range community colour
            -- is refused, not painted), and the fallback is neutral grey.
            --
            -- Core owns WHERE a colour comes from; this surface owns whether
            -- it is acceptable and what to draw when nothing is.
            local core = namespace.Core
            if type(core) == "table"
                and type(core.GetClassColor) == "function" then
                local red, green, blue = core.GetClassColor(classToken, {
                    accept = validColor,
                })
                if type(red) == "number" and type(green) == "number" and type(blue) == "number"
                    and validColor(red, green, blue) then
                    return red, green, blue
                end
            end
        end
    end
    return NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
end

---@param value TacoTipExtrasValue?
---@return number, number, number
local function currentScoreColor(value)
    local reader = Adapter.GetEquipmentScoreColor
    if type(reader) ~= "function" then
        reader = Adapter.GetCurrentScoreColor
    end
    if type(reader) == "function" then
        ---@type boolean, number?, number?, number?
        local ok, red, green, blue = pcall(reader, value)
        if ok and type(red) == "number" and type(green) == "number" and type(blue) == "number"
            and validColor(red, green, blue) then
            return red --[[@as number]], green --[[@as number]], blue --[[@as number]]
        end
    end
    return NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
end

---@param metrics table?
---@param name string
---@return TacoTipExtrasValue?, table?
local function completeMetric(metrics, name)
    local metric = (type(metrics) == "table" and metrics[name] or nil) --[[@as table?]]
    if type(metric) == "table" and metric.status == "complete" then
        return metric.value --[[@as TacoTipExtrasValue?]], metric
    end
    return nil, metric
end

---@param label string
---@param value TacoTipExtrasValue?
---@param formatter (fun(v: TacoTipExtrasValue?): string?)?
---@param red number?
---@param green number?
---@param blue number?
---@return string?
local function metricRow(label, value, formatter, red, green, blue)
    local text = formatter and formatter(value) or displayNumber(value)
    if not text then
        return nil
    end
    return labelText(label .. ":") .. " " .. colorText(text, red, green, blue)
end

---@param value table?
---@return string?
local function completionRow(value)
    if type(value) ~= "table" then
        return nil
    end
    if not isFiniteNumber(value.filled)
        or not isFiniteNumber(value.opportunities) then
        return nil
    end
    if value.opportunities == 0 then
        return labelText(L["COMPLETION"] .. ":") .. " "
            .. colorText(
                L["GEAR_NO_OPPORTUNITIES"],
                NEUTRAL_RED,
                NEUTRAL_GREEN,
                NEUTRAL_BLUE
            )
    end
    if not isFiniteNumber(value.displayPercent) or not isFiniteNumber(value.ratio) then
        return nil
    end
    local red, green, blue = NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
    local warningColors = (settings
        and settings.tooltip
        and settings.tooltip.warningColors == true) == true
    if warningColors then
        if value.ratio == 1 then
            red, green, blue = 0.2, 1, 0.2
        elseif value.ratio >= 0.9 then
            red, green, blue = 1, 1, 0.2
        elseif value.ratio >= 0.7 then
            red, green, blue = 1, 0.55, 0.1
        else
            red, green, blue = 1, 0.2, 0.2
        end
    end
    local text = string.format(
        "%d%% (%d/%d)",
        value.displayPercent,
        value.filled,
        value.opportunities
    )
    return labelText(L["COMPLETION"] .. ":") .. " " .. colorText(text, red, green, blue)
end

---@param metrics table?
---@return boolean
local function enhancementSuppressed(metrics)
    if type(metrics) ~= "table" then
        return false
    end
    for _, name in ipairs({ "potentialGS", "delta", "completion" }) do
        local metric = rawget(metrics, name) --[[@as table?]]
        if type(metric) ~= "table" then
            return false
        end
        if metric.status ~= "suppressed" then
            return false
        end
    end
    return true
end

---@param mode string
---@param result table?
---@param unit string?
---@return string[]
local function makeRows(mode, result, unit)
    local rows = {}
    local metrics = (type(result) == "table" and result.metrics or nil) --[[@as table?]]
    if type(metrics) ~= "table" then
        return rows
    end

    local current = completeMetric(metrics, "gearScore") --[[@as number?]]
    local average = completeMetric(metrics, "averageItemLevel") --[[@as table?]]
    local averageDisplay = (type(average) == "table" and average.display or nil) --[[@as string?]]
    local classRed, classGreen, classBlue = classColor(unit)

    if type(current) == "number" then
        local red, green, blue = currentScoreColor(current)
        local _metric = metricRow(
            L["CURRENT_GS"],
            current,
            nil,
            red,
            green,
            blue
        )
        if _metric then rows[#rows + 1] = _metric end
    end

    if mode == "Detailed" then
        local potential, potentialMetric = completeMetric(metrics, "potentialGS")
        ---@cast potential number?
        local delta, deltaMetric = completeMetric(metrics, "delta")
        ---@cast delta number?
        local completion, completionMetric = completeMetric(metrics, "completion")
        ---@cast completion table?
        local completionText = completionRow(completion)
        local suppressed = enhancementSuppressed(metrics)
        local analysisComplete = type(potential) == "number"
            and type(delta) == "number"
            and type(completionText) == "string"
        if not suppressed and analysisComplete then
            local _potential = metricRow(
                L["POTENTIAL_GS"],
                potential,
                nil,
                GOLD_RED,
                GOLD_GREEN,
                GOLD_BLUE
            )
            if _potential then rows[#rows + 1] = _potential end
            local deltaRed, deltaGreen, deltaBlue = NEUTRAL_RED,
                NEUTRAL_GREEN,
                NEUTRAL_BLUE
            if (delta --[[@as number]]) > 0 then
                deltaRed, deltaGreen, deltaBlue = POSITIVE_RED,
                    POSITIVE_GREEN,
                    POSITIVE_BLUE
            end
            local _delta = metricRow(
                "Delta",
                delta,
                signedNumber,
                deltaRed,
                deltaGreen,
                deltaBlue
            )
            if _delta then rows[#rows + 1] = _delta end
            rows[#rows + 1] = completionText
        elseif not suppressed then
            local hasEvidence = type(potentialMetric) == "table"
                or type(deltaMetric) == "table"
                or type(completionMetric) == "table"
            if hasEvidence then
                rows[#rows + 1] = labelText(L["ENHANCEMENT_ANALYSIS"] .. ":") .. " "
                    .. colorText(
                        "Unavailable",
                        MUTED_RED,
                        MUTED_GREEN,
                        MUTED_BLUE
                    )
            end
        end
    end

    if type(averageDisplay) == "number" then
        local avgRed, avgGreen, avgBlue = currentScoreColor(current)
        if not validColor(avgRed, avgGreen, avgBlue) then
            avgRed, avgGreen, avgBlue = NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
        end
        local _average = metricRow(
            L["AVERAGE_ILVL"],
            averageDisplay,
            nil,
            avgRed,
            avgGreen,
            avgBlue
        )
        if _average then rows[#rows + 1] = _average end
    end

    local equipment = equipmentSettings()
    if mode == "Detailed" and equipment and equipment.showUnenhanced == true then
        local base = completeMetric(metrics, "baseGS") --[[@as number?]]
        if type(base) == "number" then
            local _base = metricRow(
                L["UNENHANCED_GS"],
                base,
                nil,
                classRed,
                classGreen,
                classBlue
            )
            if _base then rows[#rows + 1] = _base end
        end
    end
    return rows
end

---@param region Region?
local function hideRegion(region)
    if type(region) == "table" and type(region.Hide) == "function" then
        pcall(region.Hide, region)
    end
end

---@param region Region?
local function showRegion(region)
    if type(region) == "table" and type(region.Show) == "function" then
        pcall(region.Show, region)
    end

end

---@param context table
local function hideRows(context)
    for _, row in ipairs((context.rows or {}) --[[@as FontString[] ]]) do
        if type(row.SetText) == "function" then
            row:SetText("")
        end
        hideRegion(row)
    end
    context.rowCount = 0
end

---@param context table
---@param visible boolean?
local function setOutlineVisible(context, visible)
    for _, texture in ipairs((context.outline or {}) --[[@as Texture[] ]]) do
        if visible then
            showRegion(texture)
        else
            hideRegion(texture)
        end
    end
end

---@param context table
---@return number, number
local function positionValue(context)
    local equipment = equipmentSettings()
    local saved = (equipment and equipment[context.positionKey]) --[[@as { x: number, y: number }?]]
    if type(saved) == "table" and validOffset(saved.x) and validOffset(saved.y) then
        return saved.x --[[@as number]], saved.y --[[@as number]]
    end
    return context.defaultX --[[@as number]], context.defaultY --[[@as number]]
end

---@param frame Region?
---@return number?, number?, number?, number?
local function readRect(frame)
    if not frame or type(frame) ~= "table" or type(frame.GetRect) ~= "function" then
        return nil
    end
    local ok, left, bottom, width, height = pcall(frame.GetRect, frame)
    if not ok or type(left) ~= "number" or not isFiniteNumber(left)
        or type(bottom) ~= "number" or not isFiniteNumber(bottom)
        or type(width) ~= "number" or not width or not isFiniteNumber(width) or width <= 0
        or type(height) ~= "number" or not height or not isFiniteNumber(height) or height <= 0 then
        return nil
    end
    return left, bottom, width, height
end

---@param frame Region?
---@param method string
---@return number?
local function frameEdge(frame, method)
    local reader = (type(frame) == "table" and frame[method] or nil) --[[@as function?]]
    if type(reader) ~= "function" then
        return nil
    end
    local ok, value = pcall(reader, frame)
    if ok and isFiniteNumber(value) then
        return value --[[@as number]]
    end
    return nil
end

---@param context table
---@return { left: number, right: number, bottom: number, top: number }
local function safeBounds(context)
    local fallback = context.fallbackBounds --[[@as { left: number, right: number, bottom: number, top: number }]]
    local bounds = {
        left = fallback.left,
        right = fallback.right,
        bottom = fallback.bottom,
        top = fallback.top,
    }
    local hostLeft, hostBottom = readRect(context.host)
    if not hostLeft or not hostBottom then
        return bounds
    end

    local modelLeft = frameEdge(context.model, "GetLeft")
    local modelRight = frameEdge(context.model, "GetRight")
    local modelBottom = frameEdge(context.model, "GetBottom")
    local modelTop = frameEdge(context.model, "GetTop")
    if modelLeft and modelRight and modelBottom and modelTop then
        bounds.left = modelLeft - hostLeft + 8
        bounds.right = modelRight - hostLeft - 8
        bounds.bottom = modelBottom - hostBottom + 8
        bounds.top = modelTop - hostBottom - 8
    end

    for _, name in ipairs(context.leftSlots --[[@as string[] ]]) do
        local right = frameEdge(_G[name], "GetRight")
        if right then
            bounds.left = math.max(bounds.left, right - hostLeft + 8)
        end
    end
    for _, name in ipairs(context.rightSlots --[[@as string[] ]]) do
        local left = frameEdge(_G[name], "GetLeft")
        if left then
            bounds.right = math.min(bounds.right, left - hostLeft - 8)
        end
    end
    for _, name in ipairs(context.bottomSlots --[[@as string[] ]]) do
        local top = frameEdge(_G[name], "GetTop")
        if top then
            bounds.bottom = math.max(bounds.bottom, top - hostBottom + 8)
        end
    end
    if bounds.right <= bounds.left or bounds.top <= bounds.bottom then
        return {
            left = fallback.left,
            right = fallback.right,
            bottom = fallback.bottom,
            top = fallback.top,
        }
    end
    return bounds
end

---@param context table
---@param x number
---@param y number
---@return number, number
local function clampPosition(context, x, y)
    local bounds = safeBounds(context)
    local width = context.width or MINIMUM_WIDTH
    local height = context.height or ROW_SPACING
    local maximumX = bounds.right - width
    local minimumY = bounds.bottom + height
    local equipment = equipmentSettings()
    local maximumY = bounds.top
    if equipment and equipment.locked == false then
        maximumY = maximumY - HANDLE_HEIGHT - 2
    end
    if maximumX < bounds.left then
        maximumX = bounds.left
    end
    if minimumY > maximumY then
        minimumY = maximumY
    end
    x = math.max(bounds.left, math.min(maximumX, x))
    y = math.max(minimumY, math.min(maximumY, y))
    return x, y
end

---@param context table
---@param x number
---@param y number
---@return boolean
local function applyPosition(context, x, y)
    if not context.block then
        return false
    end
    x, y = clampPosition(context, x, y)
    context.currentX = x
    context.currentY = y
    context.block:ClearAllPoints()
    context.block:SetPoint("TOPLEFT", context.host, "BOTTOMLEFT", x, y)
    return true
end

---@param context table
---@param rows string[]
---@return number, number
local function measureRows(context, rows)
    local width = MINIMUM_WIDTH
    for index, text in ipairs(rows) do
        local row = context.rows[index] --[[@as FontString?]]
        if row then
            row:SetText(text)
            if type(row.GetStringWidth) == "function" then
                local ok, measured = pcall(row.GetStringWidth, row)
                if ok and isFiniteNumber(measured) then
                    width = math.max(width, measured + 4)
                end
            end
        end
    end
    local bounds = safeBounds(context)
    local availableWidth = bounds.right - bounds.left
    if availableWidth > 0 then
        width = math.min(width, MAXIMUM_WIDTH, availableWidth)
    else
        width = MINIMUM_WIDTH
    end
    return width, math.max(ROW_SPACING, #rows * ROW_SPACING)
end

---@param context table
---@param rows string[]
---@return boolean
local function setRows(context, rows)
    hideRows(context)
    if #rows == 0 then
        return false
    end
    local width, height = measureRows(context, rows)
    context.width = width
    context.height = height
    context.block:SetSize(width, height)
    for index, text in ipairs(rows) do
        local row = context.rows[index] --[[@as FontString]]
        row:SetWidth(width)
        row:SetText(text)
        showRegion(row)
    end
    context.rowCount = #rows
    applyPosition(context, context.currentX or context.defaultX, context.currentY or context.defaultY)
    return true
end

---@param context table
---@param text string
---@return boolean
local function setStateRow(context, text)
    return setRows(context, {
        colorText(text, MUTED_RED, MUTED_GREEN, MUTED_BLUE),
    })
end

---@param context table
local function setInteractiveState(context)
    local equipment = equipmentSettings()
    local unlocked = equipment and equipment.locked == false
    local active = (unlocked and context.block ~= nil and frameVisible(context.block) == true) and true or false
    if context.block and type(context.block.EnableMouse) == "function" then
        context.block:EnableMouse(false)
    end
    if context.handle then
        if active then
            showRegion(context.handle)
        else
            cancelDrag(context)
            hideRegion(context.handle)
        end
    end
    setOutlineVisible(context, active)
end

---@param context table
---@return boolean
local function equipmentContextActive(context)
    if type(Adapter.IsEquipmentContextActive) == "function" then
        local ok, active = pcall(Adapter.IsEquipmentContextActive, context.key)
        return ok and active == true
    end
    if type(Adapter.IsEquipmentSurfaceActive) == "function" then
        local ok, active = pcall(Adapter.IsEquipmentSurfaceActive, context.key)
        return ok and active == true
    end
    return false
end

---@param context table
---@return boolean
local function acquireEquipmentContext(context)
    -- The Forever character window belongs to TacoTip (see the helper above).
    -- Refuse the lease even if a caller reaches this function a different way;
    -- the footer must never be hidden on that client.
    if context.key == "character" and characterUsesTacoTipForeverDisplay() then
        return false
    end
    if type(Adapter.AcquireEquipmentContext) == "function" then
        local ok, active = pcall(Adapter.AcquireEquipmentContext, context.key)
        return ok and active == true
    end
    if type(Adapter.SetEquipmentSurfaceEnabled) == "function" then
        local ok, active = pcall(Adapter.SetEquipmentSurfaceEnabled, context.key, true)
        if ok and active == true then
            return true
        end
    end
    return equipmentContextActive(context)
end

---@param context table
---@param reason string?
local function releaseEquipmentContext(context, reason)
    if type(Adapter.ReleaseEquipmentContext) == "function" then
        pcall(Adapter.ReleaseEquipmentContext, context.key, reason)
        return
    end
    if type(Adapter.SetEquipmentSurfaceEnabled) == "function" then
        pcall(Adapter.SetEquipmentSurfaceEnabled, context.key, false)
    end
end

---@param context table
---@param reason string?
---@param preserveIdentity boolean?
---@param retainLeaseRequest boolean?
local function hideContext(context, reason, preserveIdentity, retainLeaseRequest)
    cancelDrag(context)
    cancelInspectExpiry(context)
    hideRows(context)
    hideRegion(context.handle)
    setOutlineVisible(context, false)
    hideRegion(context.block)
    context.visible = false
    context.state = reason or "hidden"
    if context.key == "character" and not retainLeaseRequest then
        context.guid = nil
        context.generation = nil
        context.revisionID = nil
        context.localScanNeeded = nil
    end
    if context.key == "inspect" and not preserveIdentity then
        context.guid = nil
        context.unit = nil
        context.minimumGeneration = nil
        context.generation = nil
        context.revisionID = nil
    end
    if not retainLeaseRequest then
        releaseEquipmentContext(context, reason or "context-hidden")
    end
end

---@param context table
---@param fallback string?
---@return string
local function equipmentFailureReason(context, fallback)
    local reader = Adapter.GetEquipmentSurfaceReason
    if type(reader) == "function" then
        local ok, reason = pcall(reader, context.key)
        if ok and type(reason) == "string" and reason ~= "" then
            return reason
        end
    end
    return fallback or "equipment-compatibility-unsupported"
end

---@param context table
---@param fallback string?
---@return boolean
local function hideForEquipmentFailure(context, fallback)
    local reason = equipmentFailureReason(context, fallback)
    local deferred = reason == context.key .. "-combat-deferred"
    hideContext(
        context,
        reason,
        deferred and context.key == "inspect",
        deferred
    )
    return false
end

local function showContextBlock(context)
    showRegion(context.block)
    context.visible = true
    setInteractiveState(context)
end

---@param context table
---@param result table?
---@param unit string?
local function renderComplete(context, result, unit)
    local rows = makeRows(currentMode(), result, unit)
    if #rows == 0 then
        setStateRow(context, L["GEAR_UNAVAILABLE"])
        context.state = "unavailable"
    else
        setRows(context, rows)
        context.state = "complete"
    end
    showContextBlock(context)
end

---@param context table
---@param state string?
local function renderState(context, state)
    cancelInspectExpiry(context)
    if state == "pending" or state == "idle" then
        setStateRow(context, L["GEAR_SCANNING"])
        context.state = "pending"
    else
        setStateRow(context, L["GEAR_UNAVAILABLE"])
        context.state = "unavailable"
    end
    showContextBlock(context)
    if context.key == "inspect" and context.state == "pending" and scheduleInspectExpiry then
        scheduleInspectExpiry(context)
    end
end

---@param state table?
---@return boolean
local function renderLocal(state)
    local context = CONTEXTS.character
    if characterUsesTacoTipForeverDisplay() then
        hideContext(context, "tacotip-native-character-display")
        return false
    end
    if not context.bound or not frameVisible(context.host) or not featureRequested() then
        return false
    end
    local identityValid, identityReason = boundContextIdentityValid(context)
    if not identityValid then
        hideContext(context, identityReason)
        return false
    end
    local guid = validateUnit("player")
    if not guid or guid ~= context.guid then
        hideContext(context, "invalid-player")
        return false
    end
    if not equipmentContextActive(context) and not acquireEquipmentContext(context) then
        return hideForEquipmentFailure(context, "equipment-compatibility-unsupported")
    end
    state = type(state) == "table" and state or Scanner.GetCurrent()
    if type(state) ~= "table" then
        renderState(context, "unavailable")
        return false
    end
    local generation = isFiniteNumber(state.generation) and state.generation or 0
    if context.generation and generation < context.generation then
        return false
    end
    context.generation = generation
    if state.status == "complete"
        and type(state.revision) == "table"
        and type(state.result) == "table" then
        context.revisionID = generation
        renderComplete(context, state.result, "player")
        return true
    end
    context.revisionID = nil
    renderState(context, state.status)
    return true
end

---@return string?, string?
local function inspectUnit()
    local frame = _G.InspectFrame
    local unit = (type(frame) == "table" and frame.unit or nil) --[[@as string?]]
    if type(unit) ~= "string" or Core.IsSecretValue(unit) or unit == "" then
        return nil, nil
    end
    return unit, validateUnit(unit)
end

---@param context table
---@return boolean
local function inspectPaperDollActive(context)
    if not frameVisible(context.host) then
        return false
    end
    ---@type integer?
    local selected
    if type(_G.PanelTemplates_GetSelectedTab) == "function"
        and type(_G.InspectFrame) == "table" then
        local ok, value = pcall(_G.PanelTemplates_GetSelectedTab, _G.InspectFrame)
        if ok then
            selected = value --[[@as integer?]]
        end
    end
    return selected == nil or selected == 1
end

---@param context table
---@param snapshot table?
---@return boolean
local function remoteSnapshotAllowed(context, snapshot)
    if type(snapshot) ~= "table" then
        return false
    end
    local generation = snapshot.generation --[[@as number?]]
    if not isFiniteNumber(generation) then
        return false
    end
    if context.minimumGeneration and generation < context.minimumGeneration then
        return false
    end
    if context.generation and generation < context.generation then
        return false
    end
    if context.generation and generation == context.generation
        and context.revisionID and isFiniteNumber(snapshot.revisionID)
        and snapshot.revisionID < context.revisionID then
        return false
    end
    return true
end

local renderRemote

---@param context table
---@param snapshot table?
---@return boolean
local function keepVisibleCompletedSnapshot(context, snapshot)
    return context.state == "complete"
        and type(snapshot) == "table"
        and snapshot.state == "stale"
        and snapshot.reason == "freshness-expired"
        and snapshot.generation == context.generation
        and snapshot.revisionID == context.revisionID
end

---@param snapshot table?
---@return boolean
renderRemote = function(snapshot)
    local context = CONTEXTS.inspect
    if not context then
        return false
    end
    if not context.bound or not inspectPaperDollActive(context) or not featureRequested() then
        return false
    end
    local identityValid, identityReason = boundContextIdentityValid(context)
    if not identityValid then
        hideContext(context, identityReason)
        return false
    end
    local unit, guid = inspectUnit()
    if not unit or not guid or guid ~= context.guid then
        hideContext(context, "invalid-inspect-player")
        return false
    end
    if not equipmentContextActive(context) and not acquireEquipmentContext(context) then
        return hideForEquipmentFailure(context, "equipment-compatibility-unsupported")
    end
    snapshot = (type(snapshot) == "table" and snapshot or (Cache.Peek or Cache.Get)(guid)) --[[@as table?]]
    -- Cache freshness limits whether a result may be reused for a later
    -- inspection. They must not erase an already-rendered, identity-matched
    -- snapshot while the same Inspect PaperDoll remains continuously open.
    if keepVisibleCompletedSnapshot(context, snapshot) then
        cancelInspectExpiry(context)
        return true
    end
    if not remoteSnapshotAllowed(context, snapshot) then
        if not context.generation then
            renderState(context, "pending")
        end
        return false
    end
    if type(snapshot) ~= "table" then
        return false
    end
    context.generation = snapshot.generation
    context.minimumGeneration = nil
    context.revisionID = snapshot.revisionID
    if snapshot.state == "complete"
        and isFiniteNumber(snapshot.revisionID)
        and type(snapshot.revision) == "table"
        and type(snapshot.result) == "table" then
        cancelInspectExpiry(context)
        renderComplete(context, snapshot.result, unit)
        return true
    end
    renderState(context, snapshot.state)
    return true
end

-- Align inspect panel pending expiry with Scanner's REMOTE_CONTEXT_TTL
-- (5s Modern, 8s Classic) + bounded item retry window so pending tooltips do not
-- prematurely flash "unavailable" while item data is still arriving.
local INSPECT_PENDING_TIMEOUT_MODERN = 6
local INSPECT_PENDING_TIMEOUT_CLASSIC = 8

local function inspectPendingTimeout()
    if type(Core) == "table" then
        if (type(Core.IsForeverClient) == "function" and Core.IsForeverClient())
            or (type(Core.IsRetailClient) == "function" and Core.IsRetailClient()) then
            return INSPECT_PENDING_TIMEOUT_MODERN
        end
    end
    return INSPECT_PENDING_TIMEOUT_CLASSIC
end

scheduleInspectExpiry = function(context)
    if not context or context.key ~= "inspect" or context.state ~= "pending" then
        return false
    end
    local expectedGuid = context.guid --[[@as string?]]
    if type(expectedGuid) ~= "string" or expectedGuid == "" then
        return false
    end
    if type(Core) ~= "table" or type(Core.ScheduleEquipmentExpiry) ~= "function" then
        return false
    end
    local token = {}
    context.expiryToken = token
    return Core.ScheduleEquipmentExpiry(inspectPendingTimeout(), function()
        if context.expiryToken ~= token then
            return
        end
        context.expiryToken = nil
        if not context.bound or not context.visible or context.state ~= "pending"
            or context.guid ~= expectedGuid or not inspectPaperDollActive(context) then
            return
        end
        local snapshot = (Cache.Peek or Cache.Get)(expectedGuid) --[[@as TacoTipExtrasCacheEntry?]]
        if type(snapshot) == "table" and snapshot.state == "complete" then
            renderRemote(snapshot)
            return
        end
        renderState(context, "unavailable")
    end)
end

local function requestLocalScan()
    local core = namespace.Core
    if type(core) == "table" and type(core.RequestLocalScan) == "function" then
        local ok = pcall(core.RequestLocalScan, "character-shown")
        return ok
    end
    return false
end

local function onCharacterShow()
    local context = CONTEXTS.character
    if characterUsesTacoTipForeverDisplay() then
        -- Leave TacoTip's stats-pane GearScore / iLvl footer in place. This
        -- also releases any stale view lease so the footer is restored.
        hideContext(context, "tacotip-native-character-display")
        return
    end
    local host, model, reason = validHostIdentity(context)
    if not host or host ~= context.host or model ~= context.model then
        hideContext(context, reason or "blizzard-equipment-identity-changed")
        return
    end
    local guid = validateUnit("player")
    if not guid then
        hideContext(context, "invalid-player")
        return
    end
    if not featureRequested() then
        hideContext(context, "equipment-summary-disabled")
        return
    end
    context.guid = guid
    context.generation = nil
    context.revisionID = nil
    context.localScanNeeded = true
    if not acquireEquipmentContext(context) then
        hideForEquipmentFailure(context, "equipment-compatibility-unsupported")
        return
    end
    renderState(context, "pending")
    if requestLocalScan() then
        context.localScanNeeded = false
    end
end

---@param expectNewGeneration boolean?
---@param acceptedSnapshot table?
---@return boolean
local function bindInspectUnit(expectNewGeneration, acceptedSnapshot)
    local context = CONTEXTS.inspect
    local identityValid, identityReason = boundContextIdentityValid(context)
    if not identityValid then
        hideContext(context, identityReason)
        return false
    end

    local unit, guid = inspectUnit()
    if not unit or not guid then
        hideContext(context, "invalid-inspect-player")
        return false
    end

    -- InspectFrame_Show and InspectFrame_UnitChanged can both run for one
    -- inspection. Rebinding the same GUID must be idempotent; otherwise each
    -- post-hook can discard a result that completed between the two hooks and
    -- demand a generation that will never arrive.
    if context.guid == guid then
        context.unit = unit
        if inspectPaperDollActive(context) and featureRequested() then
            if not equipmentContextActive(context)
                and not acquireEquipmentContext(context) then
                return hideForEquipmentFailure(
                    context,
                    "equipment-compatibility-unsupported"
                )
            end
            renderRemote(
                type(acceptedSnapshot) == "table"
                    and acceptedSnapshot
                    or (Cache.Peek or Cache.Get)(guid)
            )
        end
        return true
    end

    hideRows(context)
    hideRegion(context.block)
    cancelInspectExpiry(context)
    context.visible = false
    releaseEquipmentContext(context, "inspect-unit-changing")
    context.unit = unit
    context.guid = guid
    context.generation = nil
    context.revisionID = nil
    context.minimumGeneration = nil

    if type(acceptedSnapshot) == "table"
        and isFiniteNumber(acceptedSnapshot.generation) then
        context.minimumGeneration = acceptedSnapshot.generation
    elseif expectNewGeneration then
        local prior = (Cache.Peek or Cache.Get)(guid) --[[@as TacoTipExtrasCacheEntry?]]
        local priorGeneration = type(prior) == "table" and prior.generation or 0
        if isFiniteNumber(priorGeneration) then
            context.minimumGeneration = priorGeneration + 1
        end
    end

    if inspectPaperDollActive(context) and featureRequested() then
        if not acquireEquipmentContext(context) then
            return hideForEquipmentFailure(
                context,
                "equipment-compatibility-unsupported"
            )
        end
        if type(acceptedSnapshot) == "table" then
            renderRemote(acceptedSnapshot)
        elseif expectNewGeneration then
            renderState(context, "pending")
        else
            renderRemote((Cache.Peek or Cache.Get)(guid))
        end
    end
    return true
end

local function onInspectShow()
    local context = CONTEXTS.inspect
    local host, model, reason = validHostIdentity(context)
    if not host or host ~= context.host or model ~= context.model
        or _G.InspectFrame ~= context.inspectFrame then
        hideContext(context, reason or "blizzard-equipment-identity-changed")
        return
    end
    local unit, guid = inspectUnit()
    if not unit or not guid then
        hideContext(context, "invalid-inspect-player")
        return
    end
    if context.guid ~= guid then
        bindInspectUnit(true)
        return
    end
    if not featureRequested() then
        hideContext(context, "equipment-summary-disabled")
    elseif not equipmentContextActive(context)
        and not acquireEquipmentContext(context) then
        hideForEquipmentFailure(context, "equipment-compatibility-unsupported")
    else
        -- Always re-check the exact-GUID cache. A publication can complete
        -- between Blizzard's Inspect hooks; minimumGeneration is enforced by
        -- renderRemote rather than by blindly forcing the pending row here.
        renderRemote((Cache.Peek or Cache.Get)(guid))
    end
end

---@param context table
local function createOutline(context)
    if type(context.block.CreateTexture) ~= "function" then
        return
    end
    local definitions = {
        { "TOPLEFT", "TOPRIGHT", 1 },
        { "BOTTOMLEFT", "BOTTOMRIGHT", 1 },
        { "TOPLEFT", "BOTTOMLEFT", 1 },
        { "TOPRIGHT", "BOTTOMRIGHT", 1 },
    }
    context.outline = {}
    for index, definition in ipairs(definitions) do
        local texture = context.block:CreateTexture(nil, "OVERLAY") --[[@as Texture]]
        if type(texture.SetColorTexture) == "function" then
            texture:SetColorTexture(BRAND_RED, BRAND_GREEN, BRAND_BLUE, 0.55)
        elseif type(texture.SetTexture) == "function" then
            (texture.SetTexture --[[@as function]])(texture, BRAND_RED, BRAND_GREEN, BRAND_BLUE, 0.55)
        end
        local startPoint, endPoint, thickness = definition[1], definition[2], definition[3]
        texture:SetPoint(startPoint, context.block, startPoint, 0, 0)
        texture:SetPoint(endPoint, context.block, endPoint, 0, 0)
        if index <= 2 then
            texture:SetHeight(thickness)
        else
            texture:SetWidth(thickness)
        end
        hideRegion(texture)
        context.outline[#context.outline + 1] = texture
    end
end

---@param context table
---@return number?, number?
local function cursorInParentUnits(context)
    if type(_G.GetCursorPosition) ~= "function" then
        return nil, nil
    end
    local ok, x, y = pcall(_G.GetCursorPosition)
    if not ok or not isFiniteNumber(x) or not isFiniteNumber(y) then
        return nil, nil
    end
    local scale = 1 --[[@as number]]
    if type(context.host.GetEffectiveScale) == "function" then
        local scaleOK, value = pcall(context.host.GetEffectiveScale, context.host)
        if scaleOK and isFiniteNumber(value) and (value --[[@as number]]) > 0 then
            scale = value --[[@as number]]
        end
    end
    return x / scale, y / scale
end

local function updateDrag(context)
    local x, y = cursorInParentUnits(context)
    if not x or not context.drag then
        return
    end
    applyPosition(
        context,
        context.drag.startX + (x - context.drag.cursorX),
        context.drag.startY + (y - context.drag.cursorY)
    )
end

local function stopDrag(context)
    if not context.drag then
        return
    end
    cancelDrag(context)
    local equipment = equipmentSettings()
    if equipment and validOffset(context.currentX) and validOffset(context.currentY) then
        equipment[context.positionKey] = {
            x = context.currentX,
            y = context.currentY,
        }
    end
end

local function startDrag(context)
    local equipment = equipmentSettings()
    if not equipment or equipment.locked ~= false
        or not frameVisible(context.host)
        or not frameVisible(context.block) then
        return
    end
    local identityValid = boundContextIdentityValid(context)
    if not identityValid then
        hideContext(context, "blizzard-equipment-identity-changed")
        return
    end
    local cursorX, cursorY = cursorInParentUnits(context)
    if not cursorX then
        return
    end
    context.drag = {
        cursorX = cursorX,
        cursorY = cursorY,
        startX = context.currentX,
        startY = context.currentY,
    }
    context.handle:SetScript("OnUpdate", function()
        updateDrag(context)
    end)
end

local function createContextFrames(context)
    local block = CreateFrame(
        "Frame",
        addonName .. (context.key == "character" and "CharacterSummary" or "InspectSummary"),
        context.host
    )
    block:SetSize(MINIMUM_WIDTH, ROW_SPACING)
    block:EnableMouse(false)
    if context.model and type(context.model.GetFrameLevel) == "function"
        and type(block.SetFrameLevel) == "function" then
        local okLvl, modelLvl = pcall(context.model.GetFrameLevel, context.model)
        if okLvl and isFiniteNumber(modelLvl) then
            pcall(block.SetFrameLevel, block, modelLvl + 5)
        end
    end
    context.block = block
    context.rows = {}
    for index = 1, 6 do
        local row = block:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row:SetJustifyH("LEFT")
        row:SetWidth(MINIMUM_WIDTH)
        if type(row.SetWordWrap) == "function" then
            row:SetWordWrap(false)
        end
        row:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -(index - 1) * ROW_SPACING)
        hideRegion(row)
        context.rows[index] = row
    end
    createOutline(context)

    local handle = CreateFrame(
        "Button",
        addonName .. (context.key == "character" and "CharacterSummaryHandle" or "InspectSummaryHandle"),
        block,
        "UIPanelButtonTemplate"
    )
    handle:SetSize(42, HANDLE_HEIGHT)
    handle:SetPoint("BOTTOMRIGHT", block, "TOPRIGHT", 0, 2)
    handle:SetText("Drag")
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        startDrag(context)
    end)
    handle:SetScript("OnDragStop", function()
        stopDrag(context)
    end)
    hideRegion(handle)
    context.handle = handle

    context.width = MINIMUM_WIDTH
    context.height = ROW_SPACING
    local x, y = positionValue(context)
    context.currentX, context.currentY = x, y
    applyPosition(context, x, y)
    hideRegion(block)
end

local function bindCharacter()
    local context = CONTEXTS.character
    if context.bound then
        return true
    end
    local host, model, reason = validHostIdentity(context)
    if not host then
        context.state = reason
        return false
    end
    context.host = host
    context.model = model
    if not context.block then
        local okCreate = pcall(createContextFrames, context)
        if not okCreate then
            if context.block then
                hideRegion(context.block)
                context.block = nil
                context.rows = nil
                context.handle = nil
            end
            context.state = "frame-create-failed"
            return false
        end
    end
    -- The LIVE trigger is the character PANE, not the paper doll.
    --
    -- The paper doll carries NO `hidden` attribute, so it is shown from the
    -- moment it is created, its OnShow fired long before this add-on loaded,
    -- and a hook on it can never fire again -- the same fact the main add-on
    -- used in 0.8.4 (main.lua:3782-3799). The character PANE is hidden at
    -- creation on every client, so ITS OnShow fires once per pane open, which
    -- is the refresh the equipment window needs.
    local characterFrame = _G.CharacterFrame
    -- Per-hook installed flags: bound latches only once the LIVE OnShow
    -- trigger is actually hooked; a failed hook retries on the next bind
    -- instead of leaving a permanently dead summary surface.
    if not context.hookOnShow then
        context.hookOnShow = hookIfDeclared(characterFrame, "OnShow",
            boundedCallback("characterFrame.OnShow", onCharacterShow), "characterFrame.OnShow") == true
    end
    if not context.hookOnHide then
        context.hookOnHide = hookIfDeclared(characterFrame, "OnHide", boundedCallback("characterFrame.OnHide", function()
            hideContext(context, "character-hidden")
        end), "characterFrame.OnHide") == true
    end
    -- The paper doll's OnSizeChanged is a POSITION refresh. It is hooked only
    -- when the frame declares it -- it declares none on any client, and an
    -- unguarded HookScript raises.
    if not context.hookOnSize then
        context.hookOnSize = hookIfDeclared(host, "OnSizeChanged", boundedCallback("character.OnSizeChanged", function()
            if context.block then
                applyPosition(context, context.currentX, context.currentY)
            end
        end), "character.OnSizeChanged") == true
    end
    if not context.hookOnShow then
        context.state = "onshow-hook-missing"
        return false
    end
    context.bound = true
    context.state = "bound"
    if frameVisible(host) then
        onCharacterShow()
    end
    return true
end

---@param target table?
---@param method string
---@param callback function
---@param key string?
---@return boolean
local function safeSecureHook(target, method, callback, key)
    local hookKey = key or method
    local hookFn = _G.hooksecurefunc --[[@as function?]]
    if secureHooks[hookKey] or type(hookFn) ~= "function" then
        return secureHooks[hookKey] == true
    end
    local ok
    if type(target) == "table" then
        ok = pcall(hookFn, target, method, callback)
    else
        ok = pcall(hookFn, method, callback)
    end
    if ok then
        secureHooks[hookKey] = true
    end
    return ok
end

local function bindInspect()
    local context = CONTEXTS.inspect
    if context.bound then
        return true
    end
    local host, model, reason = validHostIdentity(context)
    local inspectFrame = _G.InspectFrame
    if not host or type(inspectFrame) ~= "table"
        or type(inspectFrame.HookScript) ~= "function" then
        context.state = reason or "blizzard-inspect-frame-mismatch"
        return false
    end
    context.host = host
    context.model = model
    context.inspectFrame = inspectFrame
    if not context.block then
        local okCreate = pcall(createContextFrames, context)
        if not okCreate then
            if context.block then
                hideRegion(context.block)
                context.block = nil
                context.rows = nil
                context.handle = nil
            end
            context.state = "frame-create-failed"
            return false
        end
    end
    -- The LIVE trigger is the inspect PANE (it is hidden at creation on every
    -- client, so its OnShow fires once per inspect). The inspect paper doll's
    -- own OnShow fired before this add-on loaded -- it carries no `hidden`
    -- attribute -- so a hook on it could never fire. Bound latches only
    -- once that OnShow hook is actually installed (see bindCharacter).
    if not context.hookOnShow then
        context.hookOnShow = hookIfDeclared(inspectFrame, "OnShow", boundedCallback("inspectFrame.OnShow", function()
            if inspectPaperDollActive(context) then
                onInspectShow()
            end
        end), "inspectFrame.OnShow") == true
    end
    if not context.hookOnHide then
        context.hookOnHide = hookIfDeclared(inspectFrame, "OnHide", boundedCallback("inspectFrame.OnHide", function()
            hideContext(context, "inspect-hidden")
        end), "inspectFrame.OnHide") == true
    end
    -- The paper doll's OnSizeChanged is a POSITION refresh, hooked only when
    -- the frame declares it -- it declares none on any client.
    if not context.hookOnSize then
        context.hookOnSize = hookIfDeclared(host, "OnSizeChanged", boundedCallback("inspect.OnSizeChanged", function()
            if context.block then
                applyPosition(context, context.currentX, context.currentY)
            end
        end), "inspect.OnSizeChanged") == true
    end
    if not context.hookOnShow then
        context.state = "onshow-hook-missing"
        return false
    end
    safeSecureHook(nil, "InspectFrame_Show", boundedCallback("InspectFrame_Show", function()
        bindInspectUnit(true)
    end), "InspectFrame_Show")
    safeSecureHook(nil, "InspectFrame_UnitChanged", boundedCallback("InspectFrame_UnitChanged", function()
        bindInspectUnit(true)
    end), "InspectFrame_UnitChanged")
    local unitChangedFn = rawget(context.inspectFrame, "UnitChanged") --[[@as function?]]
    if type(unitChangedFn) == "function" then
        safeSecureHook(context.inspectFrame, "UnitChanged", boundedCallback("InspectFrame.UnitChanged", function()
            bindInspectUnit(true)
        end), "InspectFrame.UnitChanged")
    end
    safeSecureHook(nil, "InspectSwitchTabs", boundedCallback("InspectSwitchTabs",
        ---@param newID integer?
        function(newID)
        if newID == 1 then
            onInspectShow()
        else
            hideContext(context, "inspect-tab-hidden", true)
        end
    end), "InspectSwitchTabs")
    context.bound = true
    context.state = "bound"
    if inspectPaperDollActive(context) then
        bindInspectUnit(false)
    end
    return true
end

---@param state table?
local function localPublished(state)
    renderLocal(state)
end

---@param guid string
---@param snapshot table?
local function remotePublished(guid, snapshot)
    local context = CONTEXTS.inspect
    if not context.bound then
        return
    end

    local unit, currentGUID = inspectUnit()
    if not unit then
        return
    end
    if currentGUID ~= guid then
        if context.guid == guid then
            hideContext(context, "inspect-identity-changed")
        end
        return
    end

    -- LibClassicInspector can publish after InspectFrame.unit changes but
    -- before Blizzard's outer InspectFrame_Show post-hook runs. Adopt that
    -- exact-GUID publication now so the later duplicate hook is harmless.
    if context.guid ~= guid then
        bindInspectUnit(false, snapshot)
        return
    end

    renderRemote(snapshot)
end

local function reapplyPositions()
    for _, context in pairs(CONTEXTS) do
        if context.bound and context.block then
            applyPosition(context, context.currentX, context.currentY)
            setInteractiveState(context)
        end
    end
end

---@param _ Frame
---@param event string
---@param ... TacoTipExtrasValue?
local function onEvent(_, event, ...)
    if event == "ADDON_LOADED" then
        local loaded = ... --[[@as string?]]
        if loaded == "Blizzard_CharacterUI" then
            bindCharacter()
            Frames.ApplySettings()
        elseif loaded == "Blizzard_InspectUI" then
            bindInspect()
            Frames.ApplySettings()
        end
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        reapplyPositions()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if type(Adapter.HandlePlayerRegenEnabled) == "function" then
            pcall(Adapter.HandlePlayerRegenEnabled)
        end
        Frames.ApplySettings()
    end
end

---@param runtimeSettings table?
---@return boolean
function Frames.Initialize(runtimeSettings)
    if type(runtimeSettings) ~= "table" then
        return false
    end
    settings = runtimeSettings
    if initialized then
        Frames.ApplySettings()
        return true
    end
    initialized = true
    localListener = localPublished
    remoteListener = remotePublished
    Scanner.Subscribe(localListener)
    if type(Scanner.SubscribeRemote) == "function" then
        Scanner.SubscribeRemote(remoteListener, true)
    else
        Cache.Subscribe(remoteListener, true)
    end
    eventFrame = CreateFrame("Frame")
    eventFrame:SetScript("OnEvent", onEvent)
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:RegisterEvent("UI_SCALE_CHANGED")
    eventFrame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    bindCharacter()
    local addOns = _G.C_AddOns
    local inspectLoaded = false
    if type(addOns) == "table" and type(addOns.IsAddOnLoaded) == "function" then
        local ok, first, second = pcall(addOns.IsAddOnLoaded, "Blizzard_InspectUI")
        if ok then
            local loaded = (type(second) == "boolean") and second or first
            inspectLoaded = (loaded == true)
        end
    elseif type(_G.IsAddOnLoaded) == "function" then
        local ok, first, second = pcall(_G.IsAddOnLoaded, "Blizzard_InspectUI")
        if ok then
            local loaded = (type(second) == "boolean") and second or first
            inspectLoaded = (loaded == true)
        end
    end
    if inspectLoaded or type(_G.InspectFrame) == "table" then
        bindInspect()
    end
    Frames.ApplySettings()
    return true
end

---@return boolean
function Frames.ApplySettings()
    if not initialized then
        return false
    end
    local requested = featureRequested()
    if not requested then
        hideContext(CONTEXTS.character, "equipment-summary-disabled")
        hideContext(CONTEXTS.inspect, "equipment-summary-disabled")
        return false
    end
    bindCharacter()
    if frameVisible(CONTEXTS.character.host) then
        local context = CONTEXTS.character
        local x, y = positionValue(context)
        if not context.visible then
            context.currentX, context.currentY = x, y
        end
        if context.guid ~= validateUnit("player") or context.localScanNeeded then
            onCharacterShow()
        else
            renderLocal(Scanner.GetCurrent())
        end
    end
    if CONTEXTS.inspect.bound and inspectPaperDollActive(CONTEXTS.inspect) then
        local context = CONTEXTS.inspect
        local x, y = positionValue(context)
        if not context.visible then
            context.currentX, context.currentY = x, y
        end
        local _, guid = inspectUnit()
        if guid ~= context.guid then
            bindInspectUnit(false)
        else
            renderRemote((Cache.Peek or Cache.Get)(guid))
        end
    end
    reapplyPositions()
    return true
end

---@return boolean
function Frames.ResetPositions()
    local equipment = equipmentSettings()
    if not equipment then
        return false
    end
    equipment.characterPosition = nil
    equipment.inspectPosition = nil
    for _, context in pairs(CONTEXTS) do
        cancelDrag(context)
        context.currentX = context.defaultX
        context.currentY = context.defaultY
        if context.block then
            applyPosition(context, context.currentX, context.currentY)
        end
    end
    return true
end

---@param contextKey string?
---@return boolean
function Frames.HandleCompatibilityChanged(contextKey)
    local context = contextKey and CONTEXTS[contextKey] or nil
    if not context then
        return false
    end
    hideForEquipmentFailure(context, "equipment-compatibility-changed")
    return true
end

function Frames.Shutdown()
    if type(eventFrame) == "table" and type(eventFrame.UnregisterAllEvents) == "function" then
        pcall(eventFrame.UnregisterAllEvents, eventFrame)
    end
    if localListener then
        Scanner.Unsubscribe(localListener)
    end
    if remoteListener then
        if type(Scanner.UnsubscribeRemote) == "function" then
            Scanner.UnsubscribeRemote(remoteListener)
        else
            Cache.Unsubscribe(remoteListener)
        end
    end
    localListener = nil
    remoteListener = nil
    hideContext(CONTEXTS.character, "addon-shutdown")
    hideContext(CONTEXTS.inspect, "addon-shutdown")
    initialized = false
end
