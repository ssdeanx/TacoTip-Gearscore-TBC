local _, namespace = ...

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
local Tooltips = {}
namespace.Tooltips = Tooltips

-- Bound at file scope. TacoExtrasApplyLocale MUTATES this table rather than
-- replacing it, so the reference stays live across a language change.
local L = (_G.TACOEXTRAS_LOCALE or {}) --[[@as table<string, string>]]

local MODES = {
    Disabled = true,
    Minimal = true,
    Compact = true,
    Detailed = true,
}

local REQUIRED_SLOTS = {
    1, 2, 3, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18,
}

local PARTY_UNITS = { "party1", "party2", "party3", "party4" }
local RAID_UNITS = {}
for i = 1, 40 do
    RAID_UNITS[i] = "raid" .. i
end

local settings
local tooltip
local binding
local initialized = false
local rendering = false
local refreshing = false
local localListener
local remoteListener
local isFadingOut = false
local hookedFadeTooltip = nil

-- Trailing debounce state for binding refreshes (v1.4.4; see
-- scheduleBindingRefresh below). refreshTimerPending is the source of
-- truth; the C_Timer handle is best-effort cancellation only, because a
-- returned handle's shape is not part of the contract used here.
local REFRESH_DEBOUNCE_SECONDS = 0.25
---@type table?
local refreshTimerHandle = nil
local refreshTimerPending = false
local refreshTimerGeneration = 0
local lastBindingRefreshAt = nil

-- ---------------------------------------------------------------------------
-- Tooltip driver state
-- ---------------------------------------------------------------------------
--
-- driverMode records WHICH hook point this client actually took, so "supported"
-- and "the right branch ran" are two different, separately checkable claims:
--
--   "unit-hook"   GameTooltip declares OnTooltipSetUnit. That script drives
--                 renderPlayerTooltip. This is the Classic family.
--   "poll"        GameTooltip does NOT declare it, so the OnUpdate poll drives
--                 renderPlayerTooltip instead. Mainline: Retail, WoW Forever.
--   "none"        Neither hook point existed, the surface was refused, and
--                 the adapter was released.
--
-- The counters exist so "idempotent" is a measurement and not a claim:
--
--   renders        renderPlayerTooltip calls that got PAST the change gate
--   rows           of those, the ones that actually appended lines
--   pollTicks      times the poll script ran
--   pollWorkTicks  of those, the ones that got past the armed gate
local driverMode = "none"
local pollArmed = false
local postCallRenderedThisShow = false
local postCallHooked = false
local renderAttempts = 0
local renderRows = 0
local pollTicks = 0
local pollWorkTicks = 0
-- The OnUpdate poll is throttled to the client's own TOOLTIP_UPDATE_TIME (0.2s)
-- so an armed poll does not run the change-gate chain every frame. The first
-- tick after arming still runs immediately, and a tick with no `elapsed`
-- argument (harness driver) bypasses the throttle.
local pollThrottleAccum = 0
local pollAwaitFirstTick = true
local POLL_THROTTLE_SECONDS = 0.2

-- Stage 5 tooltip session clock (epoch, guarded server-clock read). The
-- freshness line mirrors the browser's W7 ticks: it renders only for rank
-- rows older than the session. 0 means "no session yet" and renders nothing.
-- Hunter L-NEW5: this clock and the browser's browserSessionStart
-- (RankBrowser.lua) are INDEPENDENT module locals, deliberately: each
-- surface defines "this session" as its own first successful
-- GetServerTime-guarded read -- here once at tooltip-surface Initialize
-- (below), there at browser open (markSessionStart). Both derive from the
-- same server epoch and both treat 0 as "no session", so staleness is
-- always relative to the surface that renders it.
local tooltipSessionStart = 0

-- Hunter M-NEW5: RankDB.GetRecord raises swallowed by pcall (display-only
-- suppression is INTENTIONAL -- a rank-store failure must never break the
-- unit tooltip -- but it was invisible). Counted here, surfaced in
-- GetDebugState below; no display change.
local rankRecordErrors = 0
local lastRankRecordError = nil
---@param err TacoTipExtrasValue?
local function noteRankRecordError(err)
    rankRecordErrors = rankRecordErrors + 1
    lastRankRecordError = tostring(err)
end

-- ---------------------------------------------------------------------------
-- Render error boundary
-- ---------------------------------------------------------------------------
--
-- `rendering` is a LATCH, not a flag: while it is true every later render is
-- refused. It used to be set on entry to renderPlayerTooltip and cleared only
-- on four NORMAL returns, so ANY raise between the set and the clear left it
-- true for the rest of the session: the Extras tooltip surface stopped
-- rendering, with no error, no counter, and no way back short of /reload.
-- The trigger paths are real -- makeRows -> RankDB.GetPlayerRank ->
-- table.sort on a non-numeric timestamp, string.format on a bad field,
-- target:AddLine, Cache.Get's recursive clone.
--
-- The boundary below has the same shape as the main add-on's
-- handlePipelineError (main.lua): the FIRST report of a distinct message goes
-- out in full, a repeat is counted as suppressed, the per-message counts live
-- in a bounded map, and the last few suppressed messages live in a bounded
-- ring. What is ADDED here -- and what the main add-on does not need, because
-- it owns no latch -- is that the latch is cleared on EVERY path out of the
-- render, including the raising one. That is the whole point of it.
--
-- The counters survive a Shutdown on purpose, exactly like the driver
-- counters above: they measure what the driver did, and zeroing them would
-- make a shutdown look like a driver that never ran.
local renderErrors = 0
local renderErrorsSuppressed = 0
local lastRenderError = nil
local reportedRenderErrors = {}
local renderErrorSeen = {}
local renderErrorRing = {}
local RENDER_ERROR_RING_MAX = 5
local RENDER_ERROR_DISTINCT_MAX = 50

---@param message TacoTipExtrasValue?
---@return string
local function noteRenderError(message)
    renderErrors = renderErrors + 1
    local text = tostring(message)
    lastRenderError = text

    if reportedRenderErrors[text] then
        -- A repeat of a message already reported. Counted, and the last few
        -- repeats kept in a bounded ring so a wedging surface stays
        -- diagnosable without an unbounded log.
        renderErrorsSuppressed = renderErrorsSuppressed + 1
        renderErrorSeen[text] = (renderErrorSeen[text] or 1) + 1
        if #renderErrorRing < RENDER_ERROR_RING_MAX then
            renderErrorRing[#renderErrorRing + 1] = text
        else
            table.remove(renderErrorRing, 1)
            renderErrorRing[#renderErrorRing + 1] = text
        end
        return text
    end

    -- The FIRST report of a distinct message goes out in full. The set of
    -- reported messages is bounded: past the cap a new distinct message is
    -- still counted and still named in /ex debug, it just does not get its
    -- own chat line every single time.
    local distinct = 0
    for _ in pairs(reportedRenderErrors) do distinct = distinct + 1 end
    if distinct < RENDER_ERROR_DISTINCT_MAX then
        reportedRenderErrors[text] = true
    end
    if type(_G.DEFAULT_CHAT_FRAME) == "table"
        and type(_G.DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        pcall(_G.DEFAULT_CHAT_FRAME.AddMessage, _G.DEFAULT_CHAT_FRAME,
            "|cffff5555TacoTip Extras:|r tooltip render failed: " .. text)
    end
    return text
end

local lastEnhancementStatus = {
    status = "not-observed",
    reason = nil,
    scope = nil,
}

---@param nextStatus table
local function setEnhancementStatus(nextStatus)
    lastEnhancementStatus = nextStatus
    local options = namespace.Options
    -- This runs on every tooltip render and clear. Refresh() re-measures
    -- every checkbox label, which is a dozen font calls per hover with the
    -- panel closed -- and a closed panel refreshes itself on OnShow, so the
    -- status is never stale there. Skip the publish while no panel is shown;
    -- a direct Refresh() from the settings paths is unaffected.
    if type(options) == "table" and type(options.Refresh) == "function"
        and type(options.IsPanelVisible) == "function" then
        local okVis, isVisible = pcall(options.IsPanelVisible)
        if okVis and isVisible == true then
            pcall(options.Refresh)
        end
    end
end

local function resetEnhancementStatus()
    setEnhancementStatus({
        status = "not-observed",
        reason = nil,
        scope = nil,
    })
end

local BRAND_RED, BRAND_GREEN, BRAND_BLUE = 0.60, 0.46, 0.82
local GOLD_RED, GOLD_GREEN, GOLD_BLUE = 0.83, 0.66, 0.29
local POSITIVE_RED, POSITIVE_GREEN, POSITIVE_BLUE = 0.35, 0.82, 0.48
local NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE = 0.82, 0.82, 0.82
local COMPACT_DELTA_LABEL = "\206\148"

---@param guid string?
---@return boolean
local function validPlayerGUID(guid)
    if type(guid) ~= "string" then
        return false
    end
    if Core.IsSecretValue(guid) then
        return false
    end
    if not string.match(guid, "^Player%-%d+%-%x+$") then
        return false
    end
    if type(_G.GUIDIsPlayer) == "function" then
        local ok, player = pcall(_G.GUIDIsPlayer, guid)
        if not ok or not player then
            return false
        end
    end
    return true
end

---@return string
local function currentMode()
    local mode = (settings and settings.tooltip and settings.tooltip.mode) --[[@as string?]]
    if mode and MODES[mode] then
        return mode
    end
    return "Disabled"
end

---@return boolean
local function shiftIsDown()
    if type(_G.IsShiftKeyDown) ~= "function" then
        return false
    end
    local ok, down = pcall(_G.IsShiftKeyDown)
    return ok and down == true
end

---@return boolean
local function isShiftDetailedSuppressed()
    local cfg = rawget(_G, "TacoTipConfig") --[[@as TacoTipConfig?]]
    return type(cfg) == "table"
        and cfg.hide_in_combat == true
        and (cfg.combat_modifier or "NONE") == "SHIFT"
end

---@return boolean
local function shiftExpandActive()
    return shiftIsDown() and not isShiftDetailedSuppressed()
end

---@return integer?
local function mainTipStyle()
    local cfg = rawget(_G, "TacoTipConfig") --[[@as TacoTipConfig?]]
    if type(cfg) == "table" and type(cfg.tip_style) == "number" then
        return cfg.tip_style
    end
    return nil
end

---@return boolean
local function isMainWideStyle()
    local style = mainTipStyle()
    if style == 1 then
        return true
    end
    if (style == 2 or style == 4) and shiftExpandActive() then
        return true
    end
    return false
end

---@return string
local function effectiveMode()
    local mode = currentMode()
    local tooltipSettings = (settings and settings.tooltip) --[[@as TacoTipExtrasTooltipSettings?]]
    if tooltipSettings
        and tooltipSettings.shiftToDetailed == true
        and shiftExpandActive()
        and (mode == "Minimal" or mode == "Compact") then
        return "Detailed"
    end
    return mode
end

---@param name string
---@return boolean
local function fieldEnabled(name)
    local fields = (settings
        and settings.tooltip
        and settings.tooltip.fields) --[[@as table<string, boolean>?]]
    return type(fields) == "table" and fields[name] == true
end

-- Cancels a pending trailing binding refresh. The generation bump is
-- the invalidation that matters: handle Cancel() covers the real client,
-- and a superseded callback (mock handles, already-queued fires) also
-- recognises itself by generation mismatch and returns untouched.
local function cancelPendingBindingRefresh()
    refreshTimerGeneration = refreshTimerGeneration + 1
    refreshTimerPending = false
    local handle = refreshTimerHandle --[[@as table?]]
    refreshTimerHandle = nil
    if type(handle) == "table" and type(handle.Cancel) == "function" then
        pcall(handle.Cancel, handle)
    end
end

local function clearBinding()
    cancelPendingBindingRefresh()
    binding = nil
    -- Disarm the poll along with the binding. A tick with no binding must not
    -- build a new one for a tooltip nobody is looking at: that per-frame cost
    -- is the exact thing the poll driver must not have.
    pollArmed = false
    postCallRenderedThisShow = false
    isFadingOut = false
    resetEnhancementStatus()
end

---@param data table?
---@return boolean
local function tooltipDataReadable(data)
    if type(data) ~= "table" or Core.IsSecretValue(data) then
        return false
    end
    local canAccessTbl = rawget(_G, "canaccesstable") --[[@as function?]]
    if type(canAccessTbl) == "function" then
        local ok, accessible = pcall(canAccessTbl, data)
        if not ok or accessible == false then
            return false
        end
    end
    return true
end

local RESOLVE_PRIORITY_UNITS = { "mouseover", "target", "player", "focus" }

---@param guid string?
---@return string?
local function resolveUnitFromGUID(guid)
    if type(guid) ~= "string" or Core.IsSecretValue(guid) or guid == "" then
        return nil
    end
    if type(_G.UnitGUID) == "function" then
        for _, u in ipairs(RESOLVE_PRIORITY_UNITS) do
            local okUG, ug = pcall(_G.UnitGUID, u)
            if okUG and ug and not Core.IsSecretValue(ug) and Core.SafeEquals(ug, guid) then
                return u
            end
        end
    end
    local unitTokenFromGUID = rawget(_G, "UnitTokenFromGUID") --[[@as function?]]
    if type(unitTokenFromGUID) == "function" and type(_G.UnitExists) == "function" then
        local okTok, tok = pcall(unitTokenFromGUID, guid)
        if okTok and not Core.IsSecretValue(tok) and type(tok) == "string" and tok ~= "" then
            local okE, exists = pcall(_G.UnitExists, tok)
            if okE and not Core.IsSecretValue(exists) and exists == true then
                return tok
            end
        end
    end
    if type(_G.UnitGUID) == "function" and type(_G.UnitExists) == "function" then
        local isInRaid = rawget(_G, "IsInRaid") --[[@as function?]]
        local isInGroup = rawget(_G, "IsInGroup") --[[@as function?]]
        local inRaid = false
        if type(isInRaid) == "function" then
            local okR, rVal = pcall(isInRaid)
            inRaid = okR and rVal == true
        end
        local inGroup = false
        if not inRaid and type(isInGroup) == "function" then
            local okG, gVal = pcall(isInGroup)
            inGroup = okG and gVal == true
        end
        local groupList = inRaid and RAID_UNITS or (inGroup and PARTY_UNITS) or nil
        if groupList then
            for i = 1, #groupList do
                local u = groupList[i]
                local okE, exists = pcall(_G.UnitExists, u)
                if okE and not Core.IsSecretValue(exists) and exists == true then
                    local okUG, ug = pcall(_G.UnitGUID, u)
                    if okUG and ug and not Core.IsSecretValue(ug) and Core.SafeEquals(ug, guid) then
                        return u
                    end
                end
            end
        end
    end
    return nil
end

---@param target GameTooltip?
---@param data table?
---@return string?
local function tooltipUnit(target, data)
    if type(target) ~= "table" then
        return nil
    end

    local unitDataType = (type(_G.Enum) == "table" and type(_G.Enum.TooltipDataType) == "table")
        and _G.Enum.TooltipDataType.Unit or nil
    if tooltipDataReadable(data) and data then
        if unitDataType ~= nil and data.type ~= nil and data.type ~= unitDataType then
            return nil
        end
        local dataGUID = data.guid --[[@as string?]]
        if type(dataGUID) == "string" and not Core.IsSecretValue(dataGUID) and dataGUID ~= "" then
            local resolvedFromData = resolveUnitFromGUID(dataGUID)
            if resolvedFromData then
                return resolvedFromData
            end
        end
    end

    local tooltipTypeConfirmedUnit = false
    if unitDataType ~= nil and type(target.IsTooltipType) == "function" then
        local okType, isUnitType = pcall(target.IsTooltipType, target, unitDataType)
        if not okType or Core.IsSecretValue(isUnitType) or isUnitType ~= true then
            return nil
        end
        tooltipTypeConfirmedUnit = true
    end

    local tooltipUtil = _G.TooltipUtil
    if type(tooltipUtil) == "table" and type(tooltipUtil.GetDisplayedUnit) == "function" then
        ---@type boolean, TacoTipExtrasValue?, string?, string?
        local ok, _, dispUnit, dispGUID = pcall(tooltipUtil.GetDisplayedUnit, target)
        if ok then
            if type(dispUnit) == "string" and not Core.IsSecretValue(dispUnit) and dispUnit ~= "" and type(_G.UnitExists) == "function" then
                local okE, exists = pcall(_G.UnitExists, dispUnit)
                if okE and not Core.IsSecretValue(exists) and exists == true then
                    return dispUnit
                end
            end
            local resolvedDisp = resolveUnitFromGUID(dispGUID)
            if resolvedDisp then
                return resolvedDisp
            end
        end
    end

    local getUnit = target.GetUnit --[[@as function?]]
    if type(getUnit) == "function" then
        ---@type boolean, string?, string?, string?
        local ok, name, unit, guid = pcall(getUnit, target)
        if ok then
            -- In WoW API, GetUnit() returns (name, unit) on Classic and (name, unit, guid) on modern.
            -- When called via pcall(target.GetUnit, target), the return values are: ok, name, unit, guid.
            if type(unit) == "string" and not Core.IsSecretValue(unit) and unit ~= "" and type(_G.UnitExists) == "function" then
                local okU, exists = pcall(_G.UnitExists, unit)
                if okU and not Core.IsSecretValue(exists) and exists == true then
                    return unit
                end
            end
            -- If a mock or test returns the unit token as the single/first return value:
            if type(name) == "string" and not Core.IsSecretValue(name) and name ~= "" and type(_G.UnitExists) == "function" then
                local okN, exists = pcall(_G.UnitExists, name)
                if okN and not Core.IsSecretValue(exists) and exists == true then
                    return name
                end
            end
            local resolvedUnit = resolveUnitFromGUID(guid)
            if resolvedUnit then
                return resolvedUnit
            end
        end
    end

    if type(target.GetOwner) == "function" and type(_G.UnitExists) == "function" then
        local okOwner, owner = pcall(target.GetOwner, target)
        if okOwner and type(owner) == "table" and not Core.IsSecretValue(owner) then
            local forbidden = false
            if type(owner.IsForbidden) == "function" then
                local okForb, isForb = pcall(owner.IsForbidden, owner)
                forbidden = (not okForb) or (isForb == true)
            end
            if not forbidden then
                local ownerUnit = (owner.unit or owner.displayedUnit) --[[@as string?]]
                if not ownerUnit and type(owner.GetAttribute) == "function" then
                    ---@type boolean, string?
                    local okAttr, attrUnit = pcall(owner.GetAttribute, owner, "unit")
                    if okAttr then
                        ownerUnit = attrUnit --[[@as string?]]
                    end
                end
                if type(ownerUnit) == "string" and not Core.IsSecretValue(ownerUnit) and ownerUnit ~= "" then
                    local okO, exists = pcall(_G.UnitExists, ownerUnit)
                    if okO and not Core.IsSecretValue(exists) and exists == true then
                        -- type() answers "is nil" without comparing: data can be
                        -- a secret-flagged tooltip payload table, and ~= on one
                        -- is harmless while the field reads below are gated.
                        if type(data) ~= "nil" or tooltipTypeConfirmedUnit then
                            return ownerUnit
                        end
                        if type(target.IsUnit) == "function" then
                            local okIsU, isU = pcall(target.IsUnit, target, ownerUnit)
                            if okIsU and not Core.IsSecretValue(isU) and isU == true then
                                return ownerUnit
                            end
                        end
                    end
                end
            end
        end
    end

    if type(target.IsUnit) == "function" and type(_G.UnitExists) == "function" then
        local okE, exists = pcall(_G.UnitExists, "mouseover")
        if okE and not Core.IsSecretValue(exists) and exists == true then
            local ok, isMouseover = pcall(target.IsUnit, target, "mouseover")
            if ok and not Core.IsSecretValue(isMouseover) and isMouseover == true then
                return "mouseover"
            end
        end
    end

    return nil
end

---@param target GameTooltip?
---@param data table?
---@return string?, string?
local function validatePlayerUnit(target, data)
    local unit = tooltipUnit(target, data)
    if not unit
        or Core.IsSecretValue(unit)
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

    local confirmOK, confirmedGUID = pcall(_G.UnitGUID, unit)
    if not confirmOK or not Core.SafeEquals(confirmedGUID, guid) then
        return nil
    end
    return unit, guid
end

---@param guid string?
---@return boolean
local function isLocalGUID(guid)
    if type(_G.UnitGUID) ~= "function" or Core.IsSecretValue(guid) then
        return false
    end
    local ok, playerGUID = pcall(_G.UnitGUID, "player")
    if not ok or Core.IsSecretValue(playerGUID) then
        return false
    end
    return Core.SafeEquals(playerGUID, guid)
end

-- One reused table. This used to allocate a fresh eight-field table on every
-- call, and the Mainline poll calls it once per frame -- in an add-on whose
-- stated rule is a zero-allocation tooltip pipeline. Same data, no garbage.
--
-- The contract is that callers consume it SYNCHRONOUSLY: nothing here is
-- retained past the call. The fields that outlive a call are copied into the
-- binding as scalars, and source.revision / source.result are read during the
-- render that immediately follows.
local sourceState = {
    source = nil,
    state = nil,
    generation = 0,
    revisionID = nil,
    revision = nil,
    result = nil,
}

---@param guid string?
---@param unit string?
---@return table
local function readSourceMeta(guid, unit)
    if isLocalGUID(guid) then
        local entry = Scanner.GetCurrent()
        if type(entry) ~= "table" then
            sourceState.source = "local"
            sourceState.state = "unavailable"
            sourceState.generation = 0
            sourceState.revisionID = nil
            sourceState.revision = nil
            sourceState.result = nil
            return sourceState
        end
        local complete = entry.status == "complete"
            and type(entry.revision) == "table"
            and type(entry.result) == "table"
        sourceState.source = "local"
        sourceState.state = entry.status or "unavailable"
        sourceState.generation = entry.generation or 0
        sourceState.revisionID = complete and entry.generation or nil
        sourceState.revision = complete and entry.revision or nil
        sourceState.result = complete and entry.result or nil
        return sourceState
    end

    if type(Cache.GetMeta) == "function" then
        local state, gen, revID, reason = Cache.GetMeta(guid)
        if state == "pending" and type(Scanner.PromotePendingRemote) == "function" then
            if Scanner.PromotePendingRemote(guid, unit) then
                state, gen, revID = Cache.GetMeta(guid)
            end
        elseif type(Scanner.RetryUnavailableRemote) == "function"
            and (state == nil
                or state == "stale"
                or (state == "unavailable" and reason ~= "blocked")) then
            if Scanner.RetryUnavailableRemote(guid, unit, state == "stale") then
                state, gen, revID = Cache.GetMeta(guid)
            end
        end
        sourceState.source = "remote"
        sourceState.state = state or "unavailable"
        sourceState.generation = gen or 0
        sourceState.revisionID = (state == "complete") and revID or nil
        sourceState.revision = nil
        sourceState.result = nil
        return sourceState
    end

    local entry = (Cache.Peek or Cache.Get)(guid) --[[@as TacoTipExtrasCacheEntry?]]
    if type(entry) ~= "table" then
        sourceState.source = "remote"
        sourceState.state = "unavailable"
        sourceState.generation = 0
        sourceState.revisionID = nil
        sourceState.revision = nil
        sourceState.result = nil
        return sourceState
    end
    local complete = entry.state == "complete"
        and type(entry.revision) == "table"
        and type(entry.result) == "table"
    sourceState.source = "remote"
    sourceState.state = entry.state or "unavailable"
    sourceState.generation = entry.generation or 0
    sourceState.revisionID = complete and entry.revisionID or nil
    sourceState.revision = complete and entry.revision or nil
    sourceState.result = complete and entry.result or nil
    return sourceState
end

---@param guid string?
---@param unit string?
---@return table
local function readSource(guid, unit)
    local meta = readSourceMeta(guid, unit)
    if meta.source == "remote" and meta.state == "complete" and meta.revision == nil then
        local entry = (Cache.Peek or Cache.Get)(guid) --[[@as TacoTipExtrasCacheEntry?]]
        if type(entry) == "table"
            and entry.state == "complete"
            and type(entry.revision) == "table"
            and type(entry.result) == "table" then
            meta.generation = entry.generation or 0
            meta.revisionID = entry.revisionID
            meta.revision = entry.revision
            meta.result = entry.result
        else
            meta.state = (type(entry) == "table" and entry.state) or "unavailable"
            meta.revisionID = nil
            meta.revision = nil
            meta.result = nil
        end
    end
    return meta
end

---@param metrics table?
---@param name string
---@return number|table|string|boolean?, table?
local function completeMetric(metrics, name)
    local metric = (type(metrics) == "table" and metrics[name] or nil) --[[@as table?]]
    if type(metric) == "table" and metric.status == "complete" then
        return metric.value --[[@as number|table|string|boolean?]], metric
    end
    return nil, metric
end

---@param value TacoTipExtrasValue?
---@return string?
local function displayNumber(value)
    if type(value) ~= "number" then
        return nil
    end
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
    if (value --[[@as number]]) > 0 then
        return "+" .. displayed
    end
    return displayed
end

---@param text string?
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
        or type(blue) ~= "number" then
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

---@param red TacoTipExtrasValue?
---@param green TacoTipExtrasValue?
---@param blue TacoTipExtrasValue?
---@return boolean
local function validColor(red, green, blue)
    return type(red) == "number"
        and type(green) == "number"
        and type(blue) == "number"
        and red == red and green == green and blue == blue
        and red >= 0 and red <= 1
        and green >= 0 and green <= 1
        and blue >= 0 and blue <= 1
end

local CLASS_COLOR_OPTIONS = { accept = validColor }

---@param unit string?
---@return number, number, number, string
local function playerClassColor(unit)
    if type(unit) == "string" and not Core.IsSecretValue(unit) and type(_G.UnitClass) == "function" then
        local ok, _, classToken = pcall(_G.UnitClass, unit)
        if ok and type(classToken) == "string" and not Core.IsSecretValue(classToken) then
            -- The CHAIN lives in Core (Core.GetClassColor), so the tooltip,
            -- the character/inspect frame and the leaderboard row cannot drift
            -- apart. What stays here is this surface's own two rules: the
            -- colour must be three finite numbers in 0..1 (an out-of-range
            -- community colour is refused, not painted), and the fallback is
            -- neutral grey.
            --
            -- Core owns WHERE a colour comes from; this surface owns whether
            -- it is acceptable and what to draw when nothing is.
            local core = namespace.Core
            if type(core) == "table"
                and type(core.GetClassColor) == "function" then
                local red, green, blue = core.GetClassColor(classToken, CLASS_COLOR_OPTIONS)
                if validColor(red, green, blue) then
                    return red, green, blue, classToken
                end
            end
            return NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE, classToken
        end
    end
    return NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE, "unknown"
end

---@param value TacoTipExtrasValue?
---@param label string?
---@return string?
local function currentText(value, label)
    local displayed = displayNumber(value)
    if not displayed then
        return nil
    end
    ---@type number?, number?, number?
    local red, green, blue
    if type(Adapter.GetCurrentScoreColor) == "function" then
        local ok, r, g, b = pcall(Adapter.GetCurrentScoreColor, value --[[@as number]])
        if ok then
            red, green, blue = r --[[@as number?]], g --[[@as number?]], b --[[@as number?]]
        end
    end
    if not validColor(red, green, blue) then
        red, green, blue = NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
    end
    local valueText = colorText(displayed, red, green, blue)
    return labelText(label or "Current GS") .. " " .. valueText
end

---@param revision table?
---@return number?
local function readLevel(revision)
    local cell = (type(revision) == "table" and revision.level or nil) --[[@as table?]]
    if type(cell) == "table"
        and cell.status == "complete"
        and type(cell.value) == "number" then
        return cell.value --[[@as number]]
    end
    return nil
end

---@return boolean
local function isForeverClient()
    local core = namespace.Core
    if type(core) == "table" and type(core.IsForeverClient) == "function" then
        local ok, val = pcall(core.IsForeverClient)
        if ok and type(val) == "boolean" then
            return val --[[@as boolean]]
        end
    end
    if type(_G.GetBuildInfo) == "function" then
        local _, _, _, ret4, _, ret6 = _G.GetBuildInfo()
        local iface = (type(ret4) == "number" and ret4) or (type(ret6) == "number" and ret6) or 0
        if iface >= 16000 and iface < 20000 then
            return true
        end
    end
    return false
end

-- Is the level-70 rule in force?
--
-- ONE source of truth: the same accessor the scorer is handed
-- (Core.GetEnhancementPolicy). The render gate used to read the settings
-- table directly while the scorer read a policy, which is how the two could
-- disagree -- the scorer restricted the metrics to level 70 while the render
-- gate believed the user had switched the restriction off, and the three
-- metrics then read "Unavailable" instead of showing a value.
---@return boolean
local function level70RestrictionEnabled()
    local core = namespace.Core
    if type(core) == "table" and type(core.GetEnhancementPolicy) == "function" then
        local ok, policy = pcall(core.GetEnhancementPolicy)
        if ok and type(policy) == "table"
            and type(policy.restrictEnhancementMetricsToLevel70) == "boolean" then
            return policy.restrictEnhancementMetricsToLevel70
        end
    end
    return ((settings
        and settings.tooltip
        and settings.tooltip.restrictEnhancementMetricsToLevel70 == true) and true or false) --[[@as boolean]]
end

---@param revision table?
---@return boolean
local function enhancementMetricsSuppressed(revision)
    if not level70RestrictionEnabled() then
        return false
    end
    local lvl = readLevel(revision)
    if type(lvl) ~= "number" then
        return false
    end
    if isForeverClient() then
        return lvl < 60
    end
    return lvl ~= 70
end

---@param metrics table?
---@return { detailedText: string, compactText: string, ratio: number }?, table?
local function completionParts(metrics)
    local value, metric = completeMetric(metrics, "completion")
    if type(value) ~= "table" then
        return nil, metric
    end
    ---@cast value table
    if type(value.opportunities) ~= "number"
        or value.opportunities <= 0
        or type(value.displayPercent) ~= "number"
        or type(value.ratio) ~= "number" then
        return nil, metric
    end
    return {
        detailedText = string.format(
            "%d%% (%d/%d)",
            value.displayPercent,
            value.filled,
            value.opportunities
        ),
        compactText = string.format("%d%%", value.displayPercent),
        ratio = value.ratio,
    }, metric
end

---@param ratio number
---@return number, number, number
local function completionColor(ratio)
    if not (settings
        and settings.tooltip
        and settings.tooltip.warningColors == true) then
        return NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
    end
    if ratio == 1 then
        return 0.2, 1, 0.2
    end
    if ratio >= 0.9 then
        return 1, 1, 0.2
    end
    if ratio >= 0.7 then
        return 1, 0.55, 0.1
    end
    return 1, 0.2, 0.2
end

---@param metric table?
---@return string?
local function metricReason(metric)
    if not metric or type(metric) ~= "table" or metric.status == "complete" then
        return nil
    end
    if type(metric.reason) == "string"
        and string.match(metric.reason, "^[a-z0-9%-]+$") then
        return metric.reason --[[@as string]]
    end
    return "unavailable"
end

---@param revision table?
---@param slotID integer
---@return integer?
local function completeItemID(revision, slotID)
    local slot = (type(revision) == "table"
        and type(revision.slots) == "table"
        and revision.slots[slotID]
        or nil) --[[@as table?]]
    local cell = (type(slot) == "table" and slot.itemID or nil) --[[@as table?]]
    local value = (type(cell) == "table" and cell.status == "complete" and cell.value or nil) --[[@as number?]]
    if type(value) == "number" and value > 0 and value % 1 == 0 then
        return value --[[@as integer]]
    end
    return nil
end

---@param cell table?
---@param label string
---@param status string
---@param reason string?
---@return boolean
local function cellMatchesBlocker(cell, label, status, reason)
    if type(cell) ~= "table" then
        return status == "unknown" and reason == label .. "-missing"
    end
    if cell.status == "complete" then
        return false
    end
    return cell.status == status and (cell.reason or label) == reason
end

---@param revision table?
---@param status string
---@param reason string?
---@return boolean
local function revisionWideBlocker(revision, status, reason)
    if type(revision) ~= "table" then
        return true
    end
    if cellMatchesBlocker(revision.classToken, "class-token", status, reason)
        or cellMatchesBlocker(revision.level, "player-level", status, reason)
        or cellMatchesBlocker(
            revision.socketCapability,
            "socket-capability",
            status,
            reason
        ) then
        return true
    end
    local socketCapability = revision.socketCapability --[[@as table?]]
    return type(socketCapability) == "table"
        and socketCapability.status == "complete"
        and socketCapability.value == false
        and status == "unavailable"
        and reason == "socket-capability"
end

---@param revision table?
---@param result table?
---@param status string
---@param reason string?
---@return integer?, integer?
local function findItemBlocker(revision, result, status, reason)
    if revisionWideBlocker(revision, status, reason) then
        return nil, nil
    end
    local items = (type(result) == "table" and result.items or nil) --[[@as table?]]
    for _, slotID in ipairs(REQUIRED_SLOTS) do
        local item = (type(items) == "table" and items[slotID] or nil) --[[@as table?]]
        if type(item) == "table" and item.state == "occupied" then
            for _, field in ipairs({
                "potentialDelta", "completion", "missingEnchant",
                "emptyScoreBearingSockets",
            }) do
                local metric = item[field] --[[@as table?]]
                if type(metric) == "table"
                    and metric.status == status
                    and metricReason(metric) == reason then
                    return slotID, completeItemID(revision, slotID)
                end
            end
        end
    end
    return nil, nil
end

---@param scope string
---@param revision table?
---@param result table?
---@param suppressed boolean?
local function updateEnhancementStatus(scope, revision, result, suppressed)
    local metrics = (type(result) == "table" and result.metrics or nil) --[[@as table?]]
    if suppressed then
        setEnhancementStatus({
            status = "suppressed",
            reason = "level-policy",
            scope = scope,
        })
        return
    end
    for _, name in ipairs({ "potentialGS", "delta", "completion" }) do
        local metric = (type(metrics) == "table" and metrics[name] or nil) --[[@as table?]]
        local reason = metricReason(metric)
        if reason then
            local slotID, itemID
            if scope == "remote" then
                slotID, itemID = findItemBlocker(
                    revision,
                    result,
                    type(metric) == "table" and metric.status or "missing",
                    reason
                )
            end
            setEnhancementStatus({
                status = "unavailable",
                reason = reason,
                scope = scope,
                slotID = slotID,
                itemID = itemID,
            })
            return
        end
    end
    setEnhancementStatus({
        status = "complete",
        reason = nil,
        scope = scope,
    })
end

---@param label string
---@param value string?
---@param red number?
---@param green number?
---@param blue number?
---@return string
local function inlineMetric(label, value, red, green, blue)
    return labelText(label) .. " " .. colorText(value, red, green, blue)
end

local function serverRankEnabled()
    if type(settings) == "table" and type(settings.tooltip) == "table" then
        if settings.tooltip.show_server_rank == false
            or settings.tooltip.showServerRank == false then
            return false
        end
    end
    local g = _G
    local legacyCfg = rawget(g, "TacoTipExtrasConfig") --[[@as table?]]
    if type(legacyCfg) == "table" and legacyCfg.show_server_rank == false then
        return false
    end
    return true
end

---@param guid string?
---@param unit string?
---@param mode string?
---@param wide boolean?
---@return table?
local function getRankRow(guid, unit, mode, wide)
    if not serverRankEnabled() then
        return nil
    end
    local rankDB = namespace.RankDB
    if type(rankDB) ~= "table" or type(rankDB.GetPlayerRank) ~= "function" then
        return nil
    end
    local targetGUID = guid
    if not targetGUID and unit then
        local g = _G
        local uGUID = rawget(g, "UnitGUID") --[[@as function?]]
        if type(uGUID) == "function" then
            local ok, id = pcall(uGUID, unit)
            if ok and type(id) == "string" and not Core.IsSecretValue(id) then
                targetGUID = id
            end
        end
    end
    if not targetGUID then
        return nil
    end

    local overall, _, classRank, totalRanked = rankDB.GetPlayerRank(targetGUID)
    if not overall then
        return nil
    end

    local className
    local classFile
    local g = _G
    local uClass = rawget(g, "UnitClass") --[[@as function?]]
    if type(uClass) == "function" and unit then
        ---@type boolean, string?, string?
        local ok, locClass, token = pcall(uClass, unit)
        if ok then
            if type(locClass) == "string" and not Core.IsSecretValue(locClass) then
                if locClass ~= "" then
                    className = locClass
                end
            end
            if type(token) == "string" and not Core.IsSecretValue(token) then
                classFile = token
            end
        end
    end
    if (not className or not classFile or classFile == "") and type(rankDB.GetRecord) == "function" then
        local okRec, rec = pcall(rankDB.GetRecord, targetGUID)
        if okRec and type(rec) == "table" then
            if (not classFile or classFile == "") and type(rec.class) == "string" and not Core.IsSecretValue(rec.class)
                    and rec.class ~= "" and rec.class ~= "UNKNOWN" then
                classFile = rec.class --[[@as string]]
            end
            if (not className or className == "") and classFile and classFile ~= "" and classFile ~= "UNKNOWN" then
                local clsLocal = L["CLASS_" .. classFile]
                local male = rawget(g, "LOCALIZED_CLASS_NAMES_MALE") --[[@as table?]]
                local female = rawget(g, "LOCALIZED_CLASS_NAMES_FEMALE") --[[@as table?]]
                if type(clsLocal) == "string" and clsLocal ~= "" then
                    className = clsLocal
                elseif type(male) == "table" and type(male[classFile]) == "string" and male[classFile] ~= "" then
                    className = male[classFile] --[[@as string]]
                elseif type(female) == "table" and type(female[classFile]) == "string" and female[classFile] ~= "" then
                    className = female[classFile] --[[@as string]]
                else
                    className = classFile
                end
            end
        end
    end

    -- Both numbers carry the RANKING scale, resolved through the same
    -- Scoring.RankColor the leaderboard's `#` column paints from, so "#1" reads
    -- gold here exactly as it does in the browser. Reading the raw percentile
    -- bands directly made the best possible rank render purple, because purple is
    -- the top of the QUALITY scale, not the top of a standing.
    local scoring = namespace.Scoring
    ---@param rank integer
    ---@param total integer
    ---@return number, number, number
    local function rankColor(rank, total)
        if scoring and type(scoring.RankColor) == "function" then
            local r, gg, b = scoring.RankColor(rank, total)
            if r and gg and b then
                return r, gg, b
            end
        end
        return NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
    end
    local orr, org, orb = rankColor(overall, totalRanked)
    local crr, crg, crb = rankColor(classRank or overall, totalRanked)
    local classRed, classGreen, classBlue, resolvedClassToken = playerClassColor(unit)
    if (type(resolvedClassToken) ~= "string"
            or Core.SafeEquals(resolvedClassToken, "")
            or Core.SafeEquals(resolvedClassToken, "unknown"))
            and type(classFile) == "string"
            and classFile ~= "" and classFile ~= "UNKNOWN"
            and type(Core) == "table" and type(Core.GetClassColor) == "function" then
        local r, cg, b = Core.GetClassColor(classFile, { accept = validColor })
        if validColor(r, cg, b) then
            classRed, classGreen, classBlue = r, cg, b
        end
    end

    local text
    if classRank and className then
        -- [#2 Warrior] -- square brackets, class rank and name inside, overall
        -- rank outside. Every mode uses the short "GS Rank:" label. The
        -- brackets stay WHITE so they read as punctuation instead of borrowing
        -- whichever number sits next to them. In Compact the class NAME is
        -- replaced by the player's normal 14px class icon, with no class-colour
        -- tint; if the client cannot resolve the class atlas (or GetClassAtlas
        -- is absent) the line degrades to the class name. Detailed and Minimal
        -- keep the class name in its class colour.
        local classDisplay = className --[[@as string]]
        local classColored = true
        if mode == "Compact" then
            local getAtlas = rawget(g, "GetClassAtlas") --[[@as function?]]
            if type(getAtlas) == "function"
                and type(classFile) == "string"
                and not Core.IsSecretValue(classFile)
                and classFile ~= "" then
                local ok, atlas = pcall(getAtlas, classFile)
                if ok and type(atlas) == "string"
                    and not Core.IsSecretValue(atlas)
                    and atlas ~= "" then
                    classDisplay = "|A:" .. atlas .. ":14:14|a"
                    classColored = false
                end
            end
        end
        local leftPart = labelText(L["TOOLTIP_LABEL_RANK"]) .. " "
            .. colorText("#" .. tostring(overall), orr, org, orb)
        local rightPart = colorText("[", 1, 1, 1)
            .. colorText("#" .. tostring(classRank), crr, crg, crb) .. " "
            .. (classColored
                and colorText(classDisplay, classRed, classGreen, classBlue)
                or classDisplay)
            .. colorText("]", 1, 1, 1)
        if wide then
            return { text = leftPart, rightText = rightPart }
        end
        text = leftPart .. " " .. rightPart
    else
        text = labelText(L["TOOLTIP_LABEL_RANK"]) .. " "
            .. colorText("#" .. tostring(overall), orr, org, orb)
    end
    return { text = text }
end

-- Stage 5 trailing tooltip line (scope deliberately narrow: one optional
-- muted line behind the existing content, reusing the row-tooltip muted
-- pattern -- never a redesign of the unit tooltip):
--
--   Freshness: "Rank synced <relative>" -- only when the displayed rank
--      row is older than the session (mirrors the W7 tick data, no new
--      source). A fresh row states nothing; no rank row renders the line.
--
-- The input feeds through captureRenderInputs, so the change gate covers
-- it: a line whose input didn't change never repaints.

---@return number
local function tooltipNow()
    local clock = rawget(_G, "GetServerTime") --[[@as function?]]
    if type(clock) == "function" then
        local okClock, nowClock = pcall(clock)
        if okClock and type(nowClock) == "number" then
            return nowClock
        end
    end
    return 0
end

---@param timestamp number?
---@param now number
---@return string
local function formatRankAge(timestamp, now)
    if not timestamp or timestamp <= 0 then return L["TIME_UNKNOWN"] or "Unknown" end
    local diff = now - timestamp
    if diff < 60 then return L["TIME_JUST_NOW"] or "Just now" end
    if diff < 3600 then
        return string.format(L["TIME_MIN_AGO"] or "%d min ago", math.floor(diff / 60))
    end
    if diff < 86400 then
        return string.format(L["TIME_HOUR_AGO"] or "%d hr ago", math.floor(diff / 3600))
    end
    local days = math.floor(diff / 86400)
    if days == 1 then return L["TIME_YESTERDAY"] or "Yesterday" end
    return string.format(L["TIME_DAY_AGO"] or "%d d ago", days)
end

---@param guid string?
---@return boolean, number, number
local function rankRenderState(guid)
    if type(guid) ~= "string" or guid == "" then
        return false, 0, 0
    end
    local ranks = namespace.RankDB
    if type(ranks) ~= "table" then
        return false, 0, 0
    end
    if type(ranks.GetRecord) == "function" then
        local okRec, record = pcall(ranks.GetRecord, guid)
        if okRec and type(record) == "table" then
            return true, tonumber(record.gs) or 0, tonumber(record.timestamp) or 0
        elseif not okRec then
            noteRankRecordError(record)
        end
    end
    return false, 0, 0
end

-- Debug accessor for the Adapter M-NEW1 score-colour fallback counters
-- (hunter M-NEW1, debug ONLY). Read-only: reports what the adapter counted,
-- changes nothing displayed. Nil adapter state reads as zero/unknown.
---@return { scoreColorFallbacks: integer, lastScoreColorReason: string?, rankRecordErrors: integer, lastRankRecordError: string? }
function Tooltips.GetDebugState()
    local adapterState = nil
    if (Adapter and type(Adapter.GetDebugState) == "function") then
        local ok, state = pcall(Adapter.GetDebugState)
        if (ok and type(state) == "table") then
            adapterState = state
        end
    end
    return {
        scoreColorFallbacks = (adapterState and adapterState.scoreColorFallbacks) or 0,
        lastScoreColorReason = (adapterState and adapterState.lastScoreColorReason) or nil,
        rankRecordErrors = rankRecordErrors,
        lastRankRecordError = lastRankRecordError,
    }
end

-- The Stage-5 trailing line for one GUID, exposed for the harness: the
-- only new tooltip surface, pinnable without driving a full unit render.
---@param guid string?
---@return { text: string, red: number, green: number, blue: number }[]
function Tooltips.GetRankExtraLines(guid)
    local lines = {}
    if type(guid) ~= "string" or guid == "" then
        return lines
    end
    local ranks = namespace.RankDB
    if type(ranks) ~= "table" then
        return lines
    end
    local record = nil
    if type(ranks.GetRecord) == "function" then
        local okRec, rec = pcall(ranks.GetRecord, guid)
        if okRec and type(rec) == "table" then
            record = rec
        elseif not okRec then
            noteRankRecordError(rec)
        end
    end
    if type(record) ~= "table" then
        return lines
    end
    local ts = tonumber(record.timestamp) or 0
    if tooltipSessionStart > 0 and ts > 0 and ts < tooltipSessionStart then
        lines[#lines + 1] = {
            text = string.format(L["LB_TIP_RANK_SYNCED"] or "Rank synced: %s",
                formatRankAge(ts, tooltipNow())),
            red = NEUTRAL_RED, green = NEUTRAL_GREEN, blue = NEUTRAL_BLUE,
        }
    end
    return lines
end

---@param mode string
---@param revision table
---@param result table
---@param unit string
---@param scope string
---@param guid string?
---@param wide boolean?
---@return table[]
local function makeRows(mode, revision, result, unit, scope, guid, wide)
    local rows = {}
    local metrics = result.metrics --[[@as table?]]
    local suppressed = enhancementMetricsSuppressed(revision)
    local classRed, classGreen, classBlue = playerClassColor(unit)
    local currentRaw, currentMetric = completeMetric(metrics, "gearScore")
    local current = currentRaw --[[@as number?]]
    ---@type number?, number?, number?
    local iLvlRed, iLvlGreen, iLvlBlue
    if type(Adapter.GetEquipmentScoreColor) == "function" then
        local ok, r, g, b = pcall(Adapter.GetEquipmentScoreColor, current)
        if ok then
            iLvlRed, iLvlGreen, iLvlBlue = r --[[@as number?]], g --[[@as number?]], b --[[@as number?]]
        end
    end
    if not validColor(iLvlRed, iLvlGreen, iLvlBlue) then
        iLvlRed, iLvlGreen, iLvlBlue = NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
    end
    local baseRaw, baseMetric = completeMetric(metrics, "baseGS")
    local base = baseRaw --[[@as number?]]
    local potentialRaw, potentialMetric = completeMetric(metrics, "potentialGS")
    local potential = potentialRaw --[[@as number?]]
    local deltaRaw, deltaMetric = completeMetric(metrics, "delta")
    local delta = deltaRaw --[[@as number?]]
    local average, averageMetric = completeMetric(metrics, "averageItemLevel")
    local averageDisplay = (type(average) == "table" and average.display or nil) --[[@as string?]]
    local completion, completionMetric = completionParts(metrics)
    updateEnhancementStatus(scope, revision, result, suppressed)

    if mode == "Minimal" then
        local parts = {}
        if fieldEnabled("gearScore") and type(current) == "number" then
            parts[#parts + 1] = currentText(current, wide and "GS:" or "GS")
        end
        if fieldEnabled("averageItemLevel") and type(averageDisplay) == "number" then
            parts[#parts + 1] = inlineMetric(
                wide and "iLvl:" or "iLvl",
                displayNumber(averageDisplay),
                iLvlRed,
                iLvlGreen,
                iLvlBlue
            )
        end
        if wide and #parts == 2 then
            rows[1] = { text = parts[1], rightText = parts[2] }
        elseif #parts > 0 then
            rows[1] = { text = table.concat(parts, "   ") }
        end
        local rankRow = getRankRow(guid, unit, mode, wide)
        if rankRow then
            rows[#rows + 1] = rankRow
        end
        for _, extraLine in ipairs(Tooltips.GetRankExtraLines(guid)) do
            rows[#rows + 1] = extraLine
        end
        return rows
    end

    if mode == "Compact" then
        local primary = {}
        if fieldEnabled("gearScore") and type(current) == "number" then
            primary[#primary + 1] = currentText(current, wide and "GS:" or "GS")
        end
        if fieldEnabled("averageItemLevel") and type(averageDisplay) == "number" then
            primary[#primary + 1] = inlineMetric(
                wide and "iLvl:" or "iLvl",
                displayNumber(averageDisplay),
                iLvlRed,
                iLvlGreen,
                iLvlBlue
            )
        end
        if wide and #primary == 2 then
            rows[#rows + 1] = { text = primary[1], rightText = primary[2] }
        elseif #primary > 0 then
            rows[#rows + 1] = { text = table.concat(primary, "   ") }
        end

        local secondary = {}
        if not suppressed
            and fieldEnabled("gearScore")
            and fieldEnabled("potentialGS")
            and fieldEnabled("delta")
            and type(current) == "number"
            and type(potential) == "number"
            and type(delta) == "number"
            and delta > 0 then
            secondary[#secondary + 1] = inlineMetric(
                wide and (COMPACT_DELTA_LABEL .. ":") or COMPACT_DELTA_LABEL,
                signedNumber(delta),
                POSITIVE_RED,
                POSITIVE_GREEN,
                POSITIVE_BLUE
            )
        end
        if not suppressed and fieldEnabled("completion") and completion then
            secondary[#secondary + 1] = inlineMetric(
                wide and (L["COMPLETE"] .. ":") or L["COMPLETE"],
                completion.compactText,
                completionColor(completion.ratio)
            )
        end
        if wide and #secondary == 2 then
            rows[#rows + 1] = { text = secondary[1], rightText = secondary[2] }
        elseif #secondary > 0 then
            rows[#rows + 1] = { text = table.concat(secondary, "   ") }
        end
        local rankRow = getRankRow(guid, unit, mode, wide)
        if rankRow then
            rows[#rows + 1] = rankRow
        end
        for _, extraLine in ipairs(Tooltips.GetRankExtraLines(guid)) do
            rows[#rows + 1] = extraLine
        end
        return rows
    end

    local unavailableCounts = {}
    local enhancementFields = {
        { name = "potentialGS", metric = potentialMetric },
        { name = "delta", metric = deltaMetric },
        { name = "completion", metric = completionMetric },
    }
    if not suppressed then
        for _, field in ipairs(enhancementFields) do
            if fieldEnabled(field.name) then
                local reason = metricReason(field.metric)
                if reason then
                    unavailableCounts[reason] = (unavailableCounts[reason] or 0) + 1
                end
            end
        end
    end
    local sharedReason
    for reason, count in pairs(unavailableCounts) do
        if count >= 2 then
            sharedReason = reason
            break
        end
    end

    local detailedByKey = {}
    local detailedOrder = {}
    ---@param key string
    ---@param text string?
    local function addDetailedCell(key, text)
        if type(text) ~= "string" or text == "" then
            return
        end
        if not detailedByKey[key] then
            detailedOrder[#detailedOrder + 1] = key
        end
        detailedByKey[key] = text
    end

    ---@param label string
    ---@param field string
    ---@param value number|string?
    ---@param metric table?
    ---@param formatter function?
    ---@param red number?
    ---@param green number?
    ---@param blue number?
    local function addMetric(label, field, value, metric, formatter, red, green, blue)
        if not fieldEnabled(field) then
            return
        end
        if value ~= nil then
            local text = formatter and formatter(value) or displayNumber(value)
            addDetailedCell(field, inlineMetric(label .. ":", text, red, green, blue))
        elseif type(metric) == "table" then
            addDetailedCell(
                field,
                labelText(label .. ":") .. " "
                    .. colorText(
                        L["UNAVAILABLE"],
                        NEUTRAL_RED,
                        NEUTRAL_GREEN,
                        NEUTRAL_BLUE
                    )
            )
        end
    end

    local analysisAdded = false
    local function addUnavailableAnalysis()
        if analysisAdded then
            return
        end
        analysisAdded = true
        addDetailedCell(
            "analysisUnavailable",
            labelText(L["TOOLTIP_LABEL_ENHANCEMENT"]) .. " "
                .. colorText(
                    L["UNAVAILABLE"],
                    NEUTRAL_RED,
                    NEUTRAL_GREEN,
                    NEUTRAL_BLUE
                )
        )
    end

    if fieldEnabled("gearScore") and type(current) == "number" then
        addDetailedCell("gearScore", currentText(current, "Current GS:"))
    elseif fieldEnabled("gearScore") and type(currentMetric) == "table" then
        addMetric(
            L["CURRENT_GS"],
            "gearScore",
            nil,
            currentMetric,
            nil,
            NEUTRAL_RED,
            NEUTRAL_GREEN,
            NEUTRAL_BLUE
        )
    end
    if not suppressed then
        if fieldEnabled("potentialGS") then
            if potential ~= nil then
                addMetric(
                    L["POTENTIAL_GS"],
                    "potentialGS",
                    potential,
                    potentialMetric,
                    nil,
                    GOLD_RED,
                    GOLD_GREEN,
                    GOLD_BLUE
                )
            elseif sharedReason and metricReason(potentialMetric) == sharedReason then
                addUnavailableAnalysis()
            else
                addMetric(
                    L["POTENTIAL_GS"],
                    "potentialGS",
                    nil,
                    potentialMetric,
                    nil,
                    NEUTRAL_RED,
                    NEUTRAL_GREEN,
                    NEUTRAL_BLUE
                )
            end
        end

        if fieldEnabled("delta") then
            local potentialUnavailable = fieldEnabled("potentialGS")
                and potential == nil
                and metricReason(potentialMetric) ~= nil
            if delta ~= nil then
                local deltaRed, deltaGreen, deltaBlue = NEUTRAL_RED,
                    NEUTRAL_GREEN,
                    NEUTRAL_BLUE
                if delta > 0 then
                    deltaRed, deltaGreen, deltaBlue = POSITIVE_RED,
                        POSITIVE_GREEN,
                        POSITIVE_BLUE
                end
                addMetric(
                    L["DELTA"],
                    "delta",
                    delta,
                    deltaMetric,
                    signedNumber,
                    deltaRed,
                    deltaGreen,
                    deltaBlue
                )
            elseif sharedReason and metricReason(deltaMetric) == sharedReason then
                addUnavailableAnalysis()
            elseif not potentialUnavailable then
                addMetric(
                    L["DELTA"],
                    "delta",
                    nil,
                    deltaMetric,
                    signedNumber,
                    NEUTRAL_RED,
                    NEUTRAL_GREEN,
                    NEUTRAL_BLUE
                )
            end
        end
    end
    if not suppressed and fieldEnabled("completion") then
        if completion then
            local cr, cg, cb = completionColor(completion.ratio)
            addDetailedCell(
                "completion",
                inlineMetric(
                    L["COMPLETION"] .. ":",
                    completion.detailedText,
                    cr,
                    cg,
                    cb
                )
            )
        elseif sharedReason and metricReason(completionMetric) == sharedReason then
            addUnavailableAnalysis()
        elseif type(completionMetric) == "table"
            and completionMetric.status == "complete" then
            addDetailedCell(
                "completion",
                labelText(L["TOOLTIP_LABEL_COMPLETION"]) .. " "
                    .. colorText(
                        L["GEAR_NO_OPPORTUNITIES"],
                        NEUTRAL_RED,
                        NEUTRAL_GREEN,
                        NEUTRAL_BLUE
                    )
            )
        elseif type(completionMetric) == "table" then
            addMetric(
                L["COMPLETION"],
                "completion",
                nil,
                completionMetric,
                nil,
                NEUTRAL_RED,
                NEUTRAL_GREEN,
                NEUTRAL_BLUE
            )
        end
    end
    addMetric(
        L["AVERAGE_ILVL"],
        "averageItemLevel",
        averageDisplay,
        averageMetric,
        nil,
        iLvlRed,
        iLvlGreen,
        iLvlBlue
    )
    addMetric(
        L["UNENHANCED_GS"],
        "baseGS",
        base,
        baseMetric,
        nil,
        classRed,
        classGreen,
        classBlue
    )

    if wide then
        -- Pair related metrics across the two Wide columns just like Main
        -- TacoTip's "GearScore: 200      (iLvl: 26)" rows:
        --   Row 1: Current GS    | Average iLvl
        --   Row 2: Potential GS  | Delta
        --   Row 3: Unenhanced GS | Completion
        -- Any remaining cells pair left-to-right so toggling individual fields
        -- or level-cap suppression never leaves sparse single-column gaps.
        local used = {}
        local preferredPairs = {
            { "gearScore", "averageItemLevel" },
            { "potentialGS", "delta" },
            { "baseGS", "completion" },
        }
        for _, pair in ipairs(preferredPairs) do
            local leftKey, rightKey = pair[1], pair[2]
            if detailedByKey[leftKey] and detailedByKey[rightKey] then
                rows[#rows + 1] = {
                    text = detailedByKey[leftKey],
                    rightText = detailedByKey[rightKey],
                }
                used[leftKey] = true
                used[rightKey] = true
            end
        end
        local leftover = {}
        for _, key in ipairs(detailedOrder) do
            if not used[key] and detailedByKey[key] then
                leftover[#leftover + 1] = detailedByKey[key]
            end
        end
        local idx = 1
        while idx <= #leftover do
            if leftover[idx + 1] then
                rows[#rows + 1] = { text = leftover[idx], rightText = leftover[idx + 1] }
                idx = idx + 2
            else
                rows[#rows + 1] = { text = leftover[idx] }
                idx = idx + 1
            end
        end
    else
        for _, key in ipairs(detailedOrder) do
            rows[#rows + 1] = { text = detailedByKey[key] }
        end
    end
    local rankRow = getRankRow(guid, unit, mode, wide)
    if rankRow then
        rows[#rows + 1] = rankRow
    end
    for _, extraLine in ipairs(Tooltips.GetRankExtraLines(guid)) do
        rows[#rows + 1] = extraLine
    end
    return rows
end

---@param target GameTooltip
---@param lineIndex integer
---@return string?
local function getTooltipLeftLineText(target, lineIndex)
    if type(target) ~= "table" or type(lineIndex) ~= "number" or lineIndex < 1 then
        return nil
    end
    if type(target.GetName) ~= "function" then
        return nil
    end
    local okName, tipName = pcall(target.GetName, target)
    if not okName or Core.IsSecretValue(tipName) or type(tipName) ~= "string" or tipName == "" then
        return nil
    end
    local lineFrame = rawget(_G, tipName .. "TextLeft" .. tostring(lineIndex)) --[[@as FontString?]]
    if not lineFrame or type(lineFrame) ~= "table" or type(lineFrame.GetText) ~= "function" then
        return nil
    end
    local okText, text = pcall(lineFrame.GetText, lineFrame)
    if not okText or Core.IsSecretValue(text) or type(text) ~= "string" then
        return nil
    end
    return text
end

---@param target GameTooltip
---@return integer?
local function numberOfLines(target)
    if type(target.NumLines) ~= "function" then
        return nil
    end
    local ok, value = pcall(target.NumLines, target)
    if ok and type(value) == "number" then
        return value
    end
    return nil
end

---@param target GameTooltip
---@param rows table[]
---@return boolean
local function addRows(target, rows)
    if type(target.AddLine) ~= "function" then
        return false
    end
    local hasDouble = type(target.AddDoubleLine) == "function"
    for _, row in ipairs(rows) do
        if row.rightText ~= nil then
            if hasDouble then
                target:AddDoubleLine(
                    row.text,
                    row.rightText,
                    row.red or 1,
                    row.green or 1,
                    row.blue or 1,
                    row.rightRed or 1,
                    row.rightGreen or 1,
                    row.rightBlue or 1
                )
            else
                target:AddLine(
                    row.text .. " " .. row.rightText,
                    row.red or 1,
                    row.green or 1,
                    row.blue or 1,
                    false
                )
            end
        else
            target:AddLine(
                row.text,
                row.red or 1,
                row.green or 1,
                row.blue or 1,
                false
            )
        end
    end
    return true
end

-- Every input renderPlayerTooltip's output depends on, captured as scalar
-- fields on the binding.
--
-- This used to be one string: makeSignature built an eighteen-element table
-- and table.concat'd it on every call. Under the Mainline poll that meant a
-- fresh ~200-byte string PER FRAME, forever, on a tooltip the user was merely
-- looking at -- in the one add-on in this repo whose stated rule is a
-- zero-allocation tooltip pipeline. Comparing stored scalars answers the same
-- question, and answers it with no allocation and no early return that has to
-- be reconstructed after the fact.
---@param into table
---@param guid string?
---@param source table
---@param mode string
---@param unit string
local function captureRenderInputs(into, guid, source, mode, unit)
    local classRed, classGreen, classBlue, classToken = playerClassColor(unit)
    into.guid = guid
    into.source = source.source
    into.state = source.state
    into.generation = source.generation
    into.revisionID = source.revisionID
    into.mode = mode
    into.shiftDown = shiftExpandActive()
    into.wideLayout = isMainWideStyle()
    into.classToken = classToken
    into.classRed = classRed
    into.classGreen = classGreen
    into.classBlue = classBlue
    into.fieldGearScore = fieldEnabled("gearScore")
    into.fieldBaseGS = fieldEnabled("baseGS")
    into.fieldPotentialGS = fieldEnabled("potentialGS")
    into.fieldDelta = fieldEnabled("delta")
    into.fieldAverageItemLevel = fieldEnabled("averageItemLevel")
    into.fieldCompletion = fieldEnabled("completion")
    local t = (settings and settings.tooltip) or {}
    into.warningColors = t.warningColors == true
    into.restrictToLevel70 = level70RestrictionEnabled()
    into.showServerRank = serverRankEnabled()
    -- Stage 5 trailing line: the rank availability, score, and timestamp.
    -- Same O(1) inputs the line renders from, so a repaint happens as soon
    -- as a rank record arrives even with timestamp 0 or same-second updates.
    into.hasRankRecord, into.rankGS, into.rankTimestamp = rankRenderState(guid)
end

---@param current table
---@param target GameTooltip
---@param guid string?
---@param source table
---@param mode string
---@param unit string?
---@return boolean
local function renderInputsUnchanged(current, target, guid, source, mode, unit)
    if current.tooltip ~= target
        or not Core.SafeEquals(current.unit, unit)
        or not Core.SafeEquals(current.guid, guid)
        or current.source ~= source.source
        or current.state ~= source.state
        or current.generation ~= source.generation
        or current.revisionID ~= source.revisionID
        or current.mode ~= mode then
        return false
    end

    local classRed, classGreen, classBlue, classToken = playerClassColor(unit)
    local hasRankRecord, rankGS, rankTimestamp = rankRenderState(guid)
    return current.shiftDown == shiftExpandActive()
        and current.wideLayout == isMainWideStyle()
        and Core.SafeEquals(current.classToken, classToken)
        and current.classRed == classRed
        and current.classGreen == classGreen
        and current.classBlue == classBlue
        and current.fieldGearScore == fieldEnabled("gearScore")
        and current.fieldBaseGS == fieldEnabled("baseGS")
        and current.fieldPotentialGS == fieldEnabled("potentialGS")
        and current.fieldDelta == fieldEnabled("delta")
        and current.fieldAverageItemLevel == fieldEnabled("averageItemLevel")
        and current.fieldCompletion == fieldEnabled("completion")
        and current.warningColors == (type(settings) == "table" and type(settings.tooltip) == "table" and settings.tooltip.warningColors == true)
        and current.restrictToLevel70 == level70RestrictionEnabled()
        and current.showServerRank == serverRankEnabled()
        and current.hasRankRecord == hasRankRecord
        and current.rankGS == rankGS
        and current.rankTimestamp == rankTimestamp
end

-- The render BODY. It owns no latch: the wrapper below owns that, so the
-- latch cannot be stranded by a raise anywhere in here.
---@param target GameTooltip?
---@param data table?
---@param fromPostCall boolean?
---@return boolean
local function renderPlayerTooltipBody(target, data, fromPostCall)
    if not target then
        return false
    end
    local unit, guid = validatePlayerUnit(target, data)
    if not unit or not Adapter.IsTooltipSurfaceActive() then
        clearBinding()
        return false
    end

    local metaSource = readSourceMeta(guid, unit)
    local mode = effectiveMode()

    -- Zero-allocation change gate: compare scalar cache metadata first so
    -- stationary Mainline OnUpdate ticks never deep-clone the 17-slot snapshot
    -- unless a render actually needs to rebuild the tooltip lines.
    if binding and renderInputsUnchanged(binding, target, guid, metaSource, mode, unit) then
        local currentLines = numberOfLines(target)
        if currentLines ~= nil and currentLines == binding.lineCountAfter then
            if fromPostCall then
                if binding.lastAddedText ~= nil and currentLines > 0 then
                    local actualLast = getTooltipLeftLineText(target, currentLines)
                    if type(actualLast) == "string" and Core.SafeEquals(actualLast, binding.lastAddedText) then
                        return true
                    end
                end
            else
                if binding.lastAddedText ~= nil and currentLines > 0 then
                    local actualLast = getTooltipLeftLineText(target, currentLines)
                    if actualLast == nil or Core.SafeEquals(actualLast, binding.lastAddedText) then
                        return true
                    end
                else
                    return true
                end
            end
        end
    end

    local source = readSource(guid, unit)

    renderAttempts = renderAttempts + 1
    resetEnhancementStatus()
    local candidate = { tooltip = target, unit = unit }
    captureRenderInputs(candidate, guid, source, mode, unit)
    binding = candidate

    local wide = isMainWideStyle()
    local addedRows = nil
    local rendered = false
    if mode ~= "Disabled"
        and source.state == "complete"
        and type(source.revision) == "table"
        and type(source.result) == "table" then
        local confirmOK, currentGUID = pcall(_G.UnitGUID, unit)
        if not confirmOK or not Core.SafeEquals(currentGUID, guid) then
            clearBinding()
            return false
        end
        addedRows = makeRows(mode, source.revision, source.result, unit, source.source, guid, wide)
        rendered = addRows(target, addedRows)
    elseif mode ~= "Disabled" then
        setEnhancementStatus({
            status = tostring(source.state or "unavailable"),
            reason = "source-not-complete",
            scope = source.source,
        })
        local confirmOK, currentGUID = pcall(_G.UnitGUID, unit)
        if confirmOK and Core.SafeEquals(currentGUID, guid) then
            local fallbackRows = {}
            local rankDB = namespace.RankDB
            if type(rankDB) == "table" and type(rankDB.GetRecord) == "function" then
                local okRec, rec = pcall(rankDB.GetRecord, guid)
                local recTbl = (okRec and type(rec) == "table") and rec --[[@as table?]] or nil
                local recGS = recTbl and tonumber(recTbl.gs) or nil
                if recGS and recGS > 0 then
                    local recIlvl = (recTbl and tonumber(recTbl.ilvl)) or 0
                    local gsText = fieldEnabled("gearScore")
                        and currentText(recGS, wide and "GS:" or (mode == "Detailed" and "Current GS:" or "GS"))
                        or nil
                    local ilvlText = nil
                    if fieldEnabled("averageItemLevel") and recIlvl > 0 then
                        local iR, iG, iB
                        if type(Adapter.GetEquipmentScoreColor) == "function" then
                            local okC, r, g, b = pcall(Adapter.GetEquipmentScoreColor, recGS)
                            if okC then iR, iG, iB = r, g, b end
                        end
                        if not validColor(iR, iG, iB) then
                            iR, iG, iB = NEUTRAL_RED, NEUTRAL_GREEN, NEUTRAL_BLUE
                        end
                        ilvlText = inlineMetric(
                            wide and "iLvl:" or (mode == "Detailed" and ((L["AVERAGE_ILVL"] or "Average iLvl") .. ":") or "iLvl"),
                            displayNumber(recIlvl),
                            iR, iG, iB
                        )
                    end
                    if mode == "Detailed" then
                        if wide and gsText and ilvlText then
                            fallbackRows[#fallbackRows + 1] = { text = gsText, rightText = ilvlText }
                        else
                            if gsText then fallbackRows[#fallbackRows + 1] = { text = gsText } end
                            if ilvlText then fallbackRows[#fallbackRows + 1] = { text = ilvlText } end
                        end
                    else
                        if wide and gsText and ilvlText then
                            fallbackRows[#fallbackRows + 1] = { text = gsText, rightText = ilvlText }
                        elseif gsText or ilvlText then
                            local parts = {}
                            if gsText then parts[#parts + 1] = gsText end
                            if ilvlText then parts[#parts + 1] = ilvlText end
                            fallbackRows[#fallbackRows + 1] = { text = table.concat(parts, "   ") }
                        end
                    end
                end
            end
            local rankRow = getRankRow(guid, unit, mode, wide)
            if rankRow then
                fallbackRows[#fallbackRows + 1] = rankRow
            end
            for _, extraLine in ipairs(Tooltips.GetRankExtraLines(guid)) do
                fallbackRows[#fallbackRows + 1] = extraLine
            end
            if #fallbackRows > 0 then
                addedRows = fallbackRows
                rendered = addRows(target, fallbackRows)
            end
        end
    end
    binding.lineCountAfter = numberOfLines(target)
    if rendered and type(addedRows) == "table" and #addedRows > 0 then
        binding.lastAddedText = addedRows[#addedRows].text
    else
        binding.lastAddedText = nil
    end
    if rendered then
        renderRows = renderRows + 1
    end
    return rendered
end

-- The render ENTRY. The latch is taken here and released here, so the
-- surface cannot be wedged by a raise: the xpcall handler records the
-- failure, the latch is cleared on the way out, and the next render is
-- allowed to run.
--
-- The failing render also drops its binding: a half-built binding would make
-- the change gate believe the tooltip is already up to date, so the surface
-- would stay blank for a DIFFERENT reason. The poll is deliberately NOT
-- disarmed -- the tooltip is still on screen, and the point of the boundary
-- is that the surface can render again on the very next tick.
---@type GameTooltip?
local activeRenderTarget
---@type table?
local activeRenderData
---@type boolean?
local activeRenderFromPostCall

---@return boolean
local function invokeRenderPlayerTooltipBody()
    return renderPlayerTooltipBody(activeRenderTarget, activeRenderData, activeRenderFromPostCall)
end

---@param target GameTooltip?
---@param data table?
---@param fromPostCall boolean?
---@return boolean
local function renderPlayerTooltip(target, data, fromPostCall)
    if not initialized or rendering then
        return false
    end
    rendering = true
    activeRenderTarget = target
    activeRenderData = data
    activeRenderFromPostCall = fromPostCall == true
    ---@type boolean, boolean?
    local ok, rendered = xpcall(invokeRenderPlayerTooltipBody, noteRenderError)
    activeRenderTarget = nil
    activeRenderData = nil
    activeRenderFromPostCall = nil
    rendering = false
    if not ok then
        binding = nil
        resetEnhancementStatus()
        return false
    end
    return rendered == true
end

local function visibleBindingIsCurrent(candidate)
    candidate = candidate or binding
    if not candidate or candidate.tooltip ~= tooltip then
        return false
    end
    if type(tooltip.IsShown) == "function" then
        local ok, shown = pcall(tooltip.IsShown, tooltip)
        if not ok or not shown then
            return false
        end
    end
    local unit, guid = validatePlayerUnit(tooltip)
    return unit ~= nil and Core.SafeEquals(guid, candidate.guid)
end

---@param tooltip GameTooltip?
---@param unit string?
---@return boolean
local function canSafelyRefreshUnitTooltip(tooltip, unit)
    if type(tooltip) ~= "table" then
        return false
    end
    local secretsApi = rawget(_G, "C_Secrets") --[[@as table?]]
    if type(secretsApi) == "table" and type(secretsApi.ShouldUnitIdentityBeSecret) == "function" then
        if type(unit) ~= "string" or Core.IsSecretValue(unit) or unit == "" then
            return false
        end
        local okSecId, isSecId = pcall(secretsApi.ShouldUnitIdentityBeSecret, unit)
        if not okSecId or Core.IsSecretValue(isSecId) or isSecId == true then
            return false
        end
    end
    if type(tooltip.GetPrimaryTooltipInfo) == "function" then
        local okInfo, info = pcall(tooltip.GetPrimaryTooltipInfo, tooltip)
        if not okInfo or type(info) ~= "table" or not tooltipDataReadable(info) then
            return false
        end
        local getterName = info.getterName
        if Core.IsSecretValue(getterName) or (getterName ~= "GetUnit" and getterName ~= "GetWorldCursor") then
            return false
        end
        local getterArgs = info.getterArgs
        if type(getterArgs) ~= "nil" then
            if Core.IsSecretValue(getterArgs) or type(getterArgs) ~= "table" or not tooltipDataReadable(getterArgs) then
                return false
            end
            for _, arg in pairs(getterArgs) do
                if Core.IsSecretValue(arg) then
                    return false
                end
            end
            if getterName == "GetUnit" and type(getterArgs[1]) == "string" and getterArgs[1] ~= unit
                and type(secretsApi) == "table" and type(secretsApi.ShouldUnitIdentityBeSecret) == "function" then
                local okArgSec, isArgSec = pcall(secretsApi.ShouldUnitIdentityBeSecret, getterArgs[1])
                if not okArgSec or Core.IsSecretValue(isArgSec) or isArgSec == true then
                    return false
                end
            end
        end
        local primaryData = info.tooltipData
        if type(primaryData) ~= "nil" then
            if Core.IsSecretValue(primaryData) or type(primaryData) ~= "table" or not tooltipDataReadable(primaryData) then
                return false
            end
            if Core.IsSecretValue(primaryData.guid) then
                return false
            end
            local lines = primaryData.lines
            if type(lines) ~= "nil" then
                if Core.IsSecretValue(lines) or type(lines) ~= "table" or not tooltipDataReadable(lines) then
                    return false
                end
                for i = 1, #lines do
                    local line = lines[i]
                    if Core.IsSecretValue(line) then
                        return false
                    end
                    if type(line) == "table" then
                        if not tooltipDataReadable(line) or Core.IsSecretValue(line.unitToken) then
                            return false
                        end
                    end
                end
            end
        end
    end
    return true
end

local function refreshBinding()
    local current = binding
    if not current then
        return false
    end
    if refreshing or rendering or isFadingOut then
        return false
    end
    if current.tooltip ~= tooltip then
        clearBinding()
        return false
    end
    if type(tooltip.IsForbidden) == "function" then
        local okForb, forbidden = pcall(tooltip.IsForbidden, tooltip)
        if not okForb or Core.IsSecretValue(forbidden) or forbidden == true then
            clearBinding()
            return false
        end
    end
    if type(tooltip.IsShown) == "function" then
        local okShown, shown = pcall(tooltip.IsShown, tooltip)
        if not okShown or shown ~= true then
            clearBinding()
            return false
        end
    end
    local liveUnit, liveGUID = validatePlayerUnit(tooltip)
    if not liveUnit or not Core.SafeEquals(liveGUID, current.guid) then
        clearBinding()
        return false
    end
    current.unit = liveUnit

    refreshing = true
    local okCall, okRefresh = pcall(function()
        local owner = type(tooltip.GetOwner) == "function" and tooltip:GetOwner() or nil
        if owner and type(owner.IsForbidden) == "function" then
            local okOF, oForb = pcall(owner.IsForbidden, owner)
            if not okOF or Core.IsSecretValue(oForb) or oForb == true then
                owner = nil
            end
        end
        local ownerUnit = owner and (rawget(owner, "unit") --[[@as string?]]) or nil
        local unitUpdater = rawget(_G, "UnitFrame_UpdateTooltip") --[[@as function?]]
        if not canSafelyRefreshUnitTooltip(tooltip, current.unit) then
            return false
        end
        if owner and Core.SafeEquals(ownerUnit, current.unit)
            and type(unitUpdater) == "function" and owner.UpdateTooltip == unitUpdater then
            return pcall(unitUpdater, owner)
        elseif type(tooltip.RefreshData) == "function" then
            return pcall(tooltip.RefreshData, tooltip)
        elseif type(tooltip.SetUnit) == "function" then
            return pcall(tooltip.SetUnit, tooltip, current.unit)
        end
        return false
    end)
    refreshing = false
    local ok = okCall and okRefresh == true
    if not ok then
        clearBinding()
    end
    return ok
end

-- Monotonic refresh clock. GetTime is a plain number on every client;
-- anything else (absent, raising, NaN) reads as "no clock" and the
-- scheduler falls back to refreshing immediately.
local function bindingRefreshClock()
    local clock = rawget(_G, "GetTime") --[[@as function?]]
    if type(clock) ~= "function" then
        return nil
    end
    local ok, now = pcall(clock)
    if not ok or type(now) ~= "number" or now ~= now then
        return nil
    end
    return now
end

---@type string?
local lastBindingRefreshGUID = nil

---@param guid string?
local function stampBindingRefresh(guid)
    local now = bindingRefreshClock()
    if now ~= nil then
        lastBindingRefreshAt = now
    end
    lastBindingRefreshGUID = guid or (binding and (binding.guid --[[@as string?]])) or nil
end

-- Funnel for every arrival-driven binding refresh (v1.4.4): local and
-- remote publishes, RefreshIfBound, RefreshVisible and the Shift-change
-- path. Bursts (inspect landing, sync record arriving, publish fan-out)
-- collapse into ONE trailing refreshBinding 0.25s after the last arrival
-- instead of a RefreshData per arrival; an isolated call after a quiet
-- window still refreshes immediately. Ships alongside TacoTip v1.2.1's
-- root-side pending-height reserve + debounce; no root hook is used.
--
-- Returns refreshBinding's result on the immediate path, and true
-- ("accepted") when scheduled. Every in-repo caller ignores the return
-- (Scanner/RankSync pcall RefreshIfBound, Options/Core discard theirs),
-- so true-on-schedule changes no caller behaviour. The timer fire routes
-- through refreshBinding's own IsShown/GUID/fading revalidation -- this
-- scheduler adds no parallel checks -- so a binding that changed or hid
-- during the window makes the fire a no-op, never a stale refresh.
-- First-show renders (onTooltipSetUnit / post-call) never come through
-- here and stay immediate.
local function scheduleBindingRefresh()
    if not binding or refreshing or rendering or isFadingOut then
        return false
    end
    local targetGUID = binding.guid --[[@as string?]]
    if lastBindingRefreshGUID ~= nil and targetGUID ~= nil and lastBindingRefreshGUID ~= targetGUID then
        cancelPendingBindingRefresh()
        stampBindingRefresh(targetGUID)
        return refreshBinding()
    end
    local now = bindingRefreshClock()
    local withinWindow = refreshTimerPending
        or (now ~= nil and type(lastBindingRefreshAt) == "number"
            and now - lastBindingRefreshAt < REFRESH_DEBOUNCE_SECONDS)
    if not withinWindow then
        stampBindingRefresh(targetGUID)
        return refreshBinding()
    end
    if refreshTimerPending then
        return true
    end
    local timers = rawget(_G, "C_Timer") --[[@as table?]]
    if not timers or type(timers) ~= "table" or type(timers.After) ~= "function" then
        stampBindingRefresh(targetGUID)
        return refreshBinding()
    end
    refreshTimerGeneration = refreshTimerGeneration + 1
    local generation = refreshTimerGeneration
    refreshTimerPending = true
    local delay = REFRESH_DEBOUNCE_SECONDS
    if now ~= nil and type(lastBindingRefreshAt) == "number" then
        local elapsed = now - lastBindingRefreshAt
        if elapsed > 0 and elapsed < REFRESH_DEBOUNCE_SECONDS then
            delay = math.max(0.05, REFRESH_DEBOUNCE_SECONDS - elapsed)
        end
    end
    ---@type boolean, table?
    local ok, handle = pcall(timers.After, delay, function()
        if generation ~= refreshTimerGeneration or not refreshTimerPending then
            return
        end
        refreshTimerPending = false
        refreshTimerHandle = nil
        stampBindingRefresh(binding and binding.guid or targetGUID)
        refreshBinding()
    end)
    if not ok then
        refreshTimerPending = false
        refreshTimerHandle = nil
        stampBindingRefresh(targetGUID)
        return refreshBinding()
    end
    refreshTimerHandle = handle
    return true
end

---@param state table?
local function localPublished(state)
    if not binding or binding.source ~= "local" or type(state) ~= "table" then
        return
    end
    local generation = state.generation or 0
    if generation < binding.generation then
        return
    end
    local revisionID = state.status == "complete" and generation or nil
    if generation == binding.generation
        and state.status == binding.state
        and revisionID == binding.revisionID then
        return
    end
    scheduleBindingRefresh()
end

---@param guid string
---@param state table?
local function remotePublished(guid, state)
    if not binding
        or binding.source ~= "remote"
        or binding.guid ~= guid
        or type(state) ~= "table" then
        return
    end
    local generation = state.generation or 0
    if generation < binding.generation then
        return
    end
    if generation == binding.generation
        and type(binding.revisionID) == "number"
        and type(state.revisionID) == "number"
        and state.revisionID < binding.revisionID then
        return
    end
    if generation == binding.generation
        and state.state == binding.state
        and state.revisionID == binding.revisionID then
        return
    end
    scheduleBindingRefresh()
end

---@param target GameTooltip
local function onTooltipSetUnit(target)
    isFadingOut = false
    renderPlayerTooltip(target)
end

local function onTooltipCleared()
    -- OnTooltipCleared, OnTooltipSetItem and (through clearBinding) OnHide all
    -- land here: a tooltip that is no longer showing this player must not keep
    -- a binding, and must not leave the poll armed.
    clearBinding()
end

-- Portable driver for the clients whose GameTooltip declares no
-- OnTooltipSetUnit (Mainline: Retail and WoW Forever). OnUpdate is declared on
-- all five clients, so it is the one hook point that exists everywhere.
--
-- Four properties this has to have, and how each is obtained:
--
--   1. IT MUST NOT RUN ON THE CLASSIC FAMILY AT ALL. pollEligible below is
--      computed from HasScript("OnTooltipSetUnit"), not from "the other hook
--      failed". Deciding it from unitHooked instead would let both drivers be
--      live whenever the Classic hook silently did not take, and then the same
--      render could be driven twice. From HasScript there is no such state.
--
--   2. IT MUST COST NOTHING WHEN IDLE. pollArmed gates everything past the
--      counter. A hidden or cleared tooltip disarms through OnHide /
--      OnTooltipCleared, both of which the Mainline GameTooltipTemplate
--      declares, so an idle tooltip costs one boolean test per tick and no
--      tooltip mutation at all.
--
--   3. IT MUST NOT READ LAYOUT-DEPENDENT STATE. This body reads GetUnit and
--      NumLines and writes through AddLine. It never reads GetPoint, GetLeft,
--      GetRight, GetWidth or GetHeight, and it never positions anything.
--      That matters because on Mainline
--      TooltipDataHandlerMixin:InternalProcessInfo runs ProcessLines and the
--      postcalls and only THEN calls self:Show(), so anything that fires
--      DURING a tooltip build sees an unlaid-out frame. This cannot happen
--      here from either end: OnUpdate does not run on a hidden frame, so the
--      tooltip is already shown by the time the first tick happens; and
--      HookScript chains this AFTER GameTooltip_OnUpdate, so every other
--      OnUpdate handler has had its turn before this body runs.
--
--   4. IT MUST BE IDEMPOTENT. renderPlayerTooltip's change gate compares
--      stored scalars, so a tick where nothing happened returns without
--      touching the tooltip.
---@param target GameTooltip
---@param elapsed number?
local function onTooltipUpdatePoll(target, elapsed)
    pollTicks = pollTicks + 1
    if not initialized or target ~= tooltip or not pollArmed then
        return
    end
    if type(elapsed) == "number" and elapsed == elapsed and not pollAwaitFirstTick then
        pollThrottleAccum = pollThrottleAccum + elapsed
        if pollThrottleAccum < POLL_THROTTLE_SECONDS then
            return
        end
    end
    pollThrottleAccum = 0
    pollAwaitFirstTick = false
    pollWorkTicks = pollWorkTicks + 1
    if type(target.IsShown) == "function" then
        local okShown, shown = pcall(target.IsShown, target)
        if not okShown or shown ~= true then
            return
        end
    end
    local unit = tooltipUnit(target)
    if not unit then
        if postCallHooked then
            pollArmed = false
        end
        return
    end
    -- A trailing debounce refresh is pending: staged generations render
    -- once, at that fire, not per poll tick ahead of it. A first-show
    -- poll has no binding yet and is never gated.
    if refreshTimerPending and binding then
        return
    end
    renderPlayerTooltip(target)
end

local function onTooltipShow()
    isFadingOut = false
    -- On Mainline (Forever/Retail), TooltipDataProcessor.AddTooltipPostCall
    -- runs before Show(), and Blizzard's UnitFrame_UpdateTooltip appends 2
    -- trailing instruction lines right after SetUnit returns. Arming the
    -- OnUpdate poll on that Show() would make frame 1 see NumLines() > lineCountAfter
    -- and append a duplicate copy of Extras' rows until the 0.2s refresh.
    if not postCallRenderedThisShow then
        pollArmed = true
        pollThrottleAccum = 0
        pollAwaitFirstTick = true
    end
end

---@return table
function Tooltips.GetDriverState()
    return {
        mode = driverMode,
        pollArmed = pollArmed,
        postCallHooked = postCallHooked,
        initialized = initialized,
        bound = binding ~= nil,
        renders = renderAttempts,
        rows = renderRows,
        pollTicks = pollTicks,
        pollWorkTicks = pollWorkTicks,
        renderErrors = renderErrors,
        renderErrorsSuppressed = renderErrorsSuppressed,
        lastRenderError = lastRenderError,
        renderErrorRing = renderErrorRing,
    }
end

---@param runtimeSettings table?
---@return boolean
function Tooltips.Initialize(runtimeSettings)
    if initialized then
        return true
    end
    settings = runtimeSettings
    tooltip = _G.GameTooltip
    if type(tooltip) ~= "table" or type(tooltip.HookScript) ~= "function" then
        Adapter.SetTooltipSurfaceEnabled(false)
        return false
    end

    -- Every hook below is guarded by HasScript, and every guard is load
    -- critical rather than defensive.
    --
    -- HookScript raises "bad argument #2 to 'HookScript'" when the frame does
    -- not already declare that script, and the two FrameXML families disagree
    -- about which ones GameTooltip declares. Verified against the source, not
    -- inferred from a call-site grep. Extracted from the FULL Interface tree
    -- per branch (`git archive origin/<branch> Interface`), because a
    -- character-class git grep returns zero hits on origin/forever and would
    -- have reported the symbols as absent everywhere:
    --
    --   Classic family (Era / TBC Anniversary / Titanforge)   4 occurrences
    --     Blizzard_GameTooltip/Classic/GameTooltip.xml declares
    --     <OnTooltipSetUnit function="GameTooltip_OnTooltipSetUnit" /> (line
    --     22), <OnTooltipSetItem function="GameTooltip_OnTooltipSetItem" />
    --     (line 23), OnTooltipSetSpell, OnUpdate (line 33) and OnHide (25).
    --
    --   Mainline (WoW Forever / Retail)                        1 occurrence
    --     OnTooltipSetUnit and OnTooltipSetItem appear ONLY in
    --     Blizzard_SharedXML/UI.xsd, which is an XML SCHEMA listing the script
    --     names a frame may declare. Blizzard_GameTooltip/Mainline/
    --     GameTooltip.xml declares neither. That file's GameTooltipTemplate
    --     carries mixin="GameTooltipDataMixin" and declares OnLoad, OnHide,
    --     OnTooltipSetDefaultAnchor, OnTooltipCleared, OnEvent and OnSizeChanged;
    --     the non-virtual <GameTooltip name="GameTooltip"> adds OnShow and
    --     <OnUpdate function="GameTooltip_OnUpdate"/>.
    --
    -- This file used to hook OnTooltipSetUnit and OnTooltipSetItem
    -- unguarded, so it raised on two of the five supported clients. The raise
    -- escaped Core's ADDON_LOADED handler, which had no pcall, so every later
    -- step of initialize was skipped and the user lost the minimap button and
    -- the options category with no error message at all.
    --
    -- Guarding alone would leave the tooltip surface DEAD on Mainline, so
    -- there is a portable driver: OnUpdate is declared on all five clients and
    -- renderPlayerTooltip's change gate makes driving it from OnUpdate
    -- idempotent rather than a per-frame rewrite. That keeps the add-on
    -- working where the script does not exist, instead of merely stopping the
    -- crash.
    local SCRIPT_HANDLERS = {
        OnTooltipSetUnit = onTooltipSetUnit,
        OnTooltipSetItem = onTooltipCleared,
        OnTooltipSetSpell = onTooltipCleared,
        OnTooltipCleared = onTooltipCleared,
        OnHide = onTooltipCleared,
    }

    -- Every handler installed on the SHARED GameTooltip runs contained.
    --
    -- Addon code inside a Blizzard frame's script chain taints that frame, and
    -- the taint reaches the game menu, where the Logout/Quit button -- whose
    -- callback is the engine function, so a reporter can only name it
    -- 'UNKNOWN()' -- is refused:
    --     [ADDON_ACTION_FORBIDDEN] AddOn 'TacoTip' tried to call the protected
    --     function 'UNKNOWN()'.
    -- `securecall` is the engine's own containment primitive and Blizzard uses
    -- it for exactly this shape (Blizzard_BuffFrame/BuffFrame.lua:991
    -- `securecall(self.UpdateDuration, self, self.timeLeft); -- Taint issue
    -- with SecondsToTimeAbbrev`). It is present on every supported client.
    ---@param fn function
    local function contained(fn)
        -- The bounded body is a vararg function on purpose: it forwards the
        -- callback's arguments to `fn` unchanged. A plain closure cannot --
        -- `...` outside a vararg function is a compile error in the Lua 5.1
        -- WoW ships.
        local function bounded(...)
            -- The pcall is INSIDE the containment on purpose: `securecall`
            -- swallows a raise and returns nil, so a pcall outside it would
            -- report the callback as having succeeded and the error counter
            -- would never move. The reporter is the surface's own
            -- (noteRenderError): it counts, keeps the last message, and hands
            -- it to the client's error handler once per distinct message.
            local ok, err = pcall(fn, ...)
            if not ok then
                noteRenderError(err)
            end
        end
        return function(...)
            return Core.RunUntainted(bounded, ...)
        end
    end

    -- Ask ONCE which scripts this client declares. HasScript cannot change
    -- between this read and the hooks below, and the answer decides the poll,
    -- so it must not be re-derived per hook.
    local declares = {}
    for script in pairs(SCRIPT_HANDLERS) do
        declares[script] = type(tooltip.HasScript) ~= "function"
            or tooltip:HasScript(script)
    end
    declares.OnUpdate = type(tooltip.HasScript) ~= "function"
        or tooltip:HasScript("OnUpdate")
    declares.OnShow = type(tooltip.HasScript) ~= "function"
        or tooltip:HasScript("OnShow")

    local unitHooked = false
    for _, script in ipairs({
        "OnTooltipSetUnit", "OnTooltipSetItem", "OnTooltipSetSpell", "OnTooltipCleared", "OnHide",
    }) do
        if declares[script] then
            local hooked = pcall(
                tooltip.HookScript, tooltip, script, contained(SCRIPT_HANDLERS[script] --[[@as function]])
            )
            if hooked and script == "OnTooltipSetUnit" then
                unitHooked = true
            end
        end
    end

    -- The poll is the fallback ONLY for a client whose GameTooltip does not
    -- declare OnTooltipSetUnit at all. See property 1 above.
    local pollHooked = false
    if not declares.OnTooltipSetUnit and declares.OnUpdate then
        pollHooked = pcall(
            tooltip.HookScript, tooltip, "OnUpdate", contained(onTooltipUpdatePoll)
        )
    end

    if not unitHooked and not pollHooked then
        -- Neither hook point exists. Refuse the surface rather than pretend:
        -- Initialize returning false is what Core reports on, and the adapter
        -- stays released so TacoTip's own GearScore is left alone.
        Adapter.SetTooltipSurfaceEnabled(false)
        initialized = false
        driverMode = "none"
        pollArmed = false
        return false
    end

    driverMode = unitHooked and "unit-hook" or "poll"
    if driverMode == "poll" then
        -- Arm on OnShow so an idle tooltip is not polled at all. If OnShow
        -- cannot be hooked, arm now instead and let the poll's own IsShown
        -- test decide: more work per tick, same result.
        if declares.OnShow
            and pcall(tooltip.HookScript, tooltip, "OnShow", contained(onTooltipShow)) then
            pollArmed = false
        else
            pollArmed = true
        end
    end

    initialized = true

    -- Stage 5 session clock for the freshness line (mirrors the browser's W7
    -- session start). Guarded like every other clock read in this file.
    tooltipSessionStart = tooltipNow()

    localListener = localPublished
    remoteListener = remotePublished
    Scanner.Subscribe(localListener)
    if type(Scanner.SubscribeRemote) == "function" then
        Scanner.SubscribeRemote(remoteListener, true)
    else
        Cache.Subscribe(remoteListener, true)
    end

    if type(_G.hooksecurefunc) == "function"
        and type(tooltip.FadeOut) == "function"
        and hookedFadeTooltip ~= tooltip then
        hookedFadeTooltip = tooltip
        pcall(
            _G.hooksecurefunc,
            tooltip,
            "FadeOut",
            contained(function()
                isFadingOut = true
                cancelPendingBindingRefresh()
            end)
        )
    end

    if type(_G.TooltipDataProcessor) == "table"
        and type(_G.TooltipDataProcessor.AddTooltipPostCall) == "function"
        and type(_G.Enum) == "table"
        and type(_G.Enum.TooltipDataType) == "table"
        and _G.Enum.TooltipDataType.Unit then
        local unitDataType = _G.Enum.TooltipDataType.Unit
        ---@param tip GameTooltip
        ---@param data table?
        local function onUnitPostCall(tip, data)
            if initialized and tip == tooltip then
                isFadingOut = false
                postCallRenderedThisShow = true
                pollArmed = false
                renderPlayerTooltip(tip, data, true)
            end
        end
        local okPostCall = pcall(
            _G.TooltipDataProcessor.AddTooltipPostCall,
            unitDataType,
            onUnitPostCall
        )
        if okPostCall then
            postCallHooked = true
        end
        if _G.TooltipDataProcessor.AllTypes ~= nil then
            ---@param tip GameTooltip
            ---@param data table?
            local function onAllTypesPostCall(tip, data)
                if not initialized or tip ~= tooltip then
                    return
                end
                if tooltipDataReadable(data) and data then
                    if Core.IsSecretValue(data.type) or (data.type ~= nil and data.type ~= unitDataType) then
                        postCallRenderedThisShow = false
                        clearBinding()
                        return
                    end
                end
                if type(tip.IsTooltipType) == "function" then
                    local okType, isUnitType = pcall(tip.IsTooltipType, tip, unitDataType)
                    if not okType or Core.IsSecretValue(isUnitType) or isUnitType ~= true then
                        postCallRenderedThisShow = false
                        clearBinding()
                    end
                end
            end
            pcall(
                _G.TooltipDataProcessor.AddTooltipPostCall,
                _G.TooltipDataProcessor.AllTypes,
                onAllTypesPostCall
            )
        end
    end

    Tooltips.ApplySettings()
    return true
end

---@return boolean
function Tooltips.ApplySettings()
    local active = settings
        and settings.enabled == true
        and currentMode() ~= "Disabled"
    Adapter.SetTooltipSurfaceEnabled(active)
    if binding then
        refreshBinding()
    end
    return Adapter.IsTooltipSurfaceActive()
end

---@param key string?
---@return boolean
function Tooltips.HandleModifierStateChanged(key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then
        return false
    end
    if not binding or not visibleBindingIsCurrent(binding) then
        clearBinding()
        return false
    end
    local mode = currentMode()
    if mode == "Disabled" then
        return false
    end
    local style = mainTipStyle()
    local mainShiftWide = (style == 2 or style == 4)
    local extrasShiftDetailed = (mode == "Minimal" or mode == "Compact")
        and type(settings) == "table" and type(settings.tooltip) == "table"
        and settings.tooltip.shiftToDetailed == true
    if not mainShiftWide and not extrasShiftDetailed then
        return false
    end
    local nowDown = shiftExpandActive()
    local nowWide = isMainWideStyle()
    if binding.shiftDown == nowDown and binding.wideLayout == nowWide then
        return false
    end
    return scheduleBindingRefresh()
end

---@return boolean
function Tooltips.RefreshVisible()
    return scheduleBindingRefresh()
end

---@param guid string?
---@return boolean
function Tooltips.RefreshIfBound(guid)
    if not initialized or refreshing or rendering or not binding or not guid then
        return false
    end
    if not Core.SafeEquals(binding.guid, guid) then
        return false
    end
    return scheduleBindingRefresh()
end

---@return string? status, string? reason, string? scope, integer? slotID, integer? itemID
function Tooltips.GetEnhancementStatus()
    return lastEnhancementStatus.status --[[@as string?]],
        lastEnhancementStatus.reason --[[@as string?]],
        lastEnhancementStatus.scope --[[@as string?]],
        lastEnhancementStatus.slotID --[[@as integer?]],
        lastEnhancementStatus.itemID --[[@as integer?]]
end

function Tooltips.Shutdown()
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
    clearBinding()
    initialized = false
    -- The counters survive a Shutdown on purpose: they are a measurement of
    -- what the driver did, and zeroing them would make a shutdown look like a
    -- driver that never ran.
    driverMode = "none"
    Adapter.SetTooltipSurfaceEnabled(false)
end
