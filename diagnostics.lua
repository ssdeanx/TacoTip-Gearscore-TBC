--[[

    TacoTip — Diagnostics module (/tt diag, /tt report)
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & maintenance by AcidBomb (MIT License)

    Split out of main.lua on 2026-11-27 for Lua 5.1's 200-local chunk ceiling:
    main.lua was at 196 top-level locals and this report was the largest block
    that only the diagnostic command needs. Load order is fixed by TacoTip.toc
    (this file loads after main.lua), so every TT member it reads already exists.

    The whole interface with main.lua is listed in main.lua's "Handoff to
    diagnostics.lua" block. Everything else here is a client global or is
    re-derived below.

--]]

local addOnName = ...
local TT = _G[addOnName]
if (type(TT) ~= "table") then
    return
end

-- Re-derived rather than handed over: these are stable client globals or a
-- library lookup that is already loaded by the time this file runs.
local CI = LibStub and LibStub("LibForeverInspector", true) or nil
local isForever = (CI and CI.IsForever and CI:IsForever()) and true or false
local addOnVersion = TT.addOnVersion
local UnitClass = _G.UnitClass
local UnitLevel = _G.UnitLevel
local UnitRace = _G.UnitRace
local UnitCanAttack = _G.UnitCanAttack
local GearScore = _G.TT_GS

-- Handed over from main.lua (see its "Handoff to diagnostics.lua" block).
local isZoneRowEligibleUnit = TT.isZoneRowEligibleUnit
local getUnitZoneName = TT.getUnitZoneName
local safeDiagValue = TT.safeDiagValue
local getPortraitTraceEntries = TT.getPortraitTraceEntries
local safeEquals = TT.safeEquals
local safeUnitExists = TT.safeUnitExists
local safeUnitGUID = TT.safeUnitGUID
local safeUnitIsPlayer = TT.safeUnitIsPlayer

-- Local annotated wrapper, not a bare alias: the analyzer follows a local
-- function carrying ---@secret-guard, and does not narrow a dotted call or a
-- plain `local f = TT.f` alias (workshop.md -> "---@secret-guard on a dotted
-- function is not honoured at call sites").
---@secret-guard v is-secret
local function isSecretValue(v)
    return TT.isSecretValue(v)
end

-- ============================================================================
-- Human-readable load report, bound to /tt diag.
--
-- The point is to make a partial load diagnosable without a bug reporter. If
-- LOAD_OK is false, LOAD_STAGE names the last point main.lua reached, which is
-- the region containing the error; if LOAD_OK is true but something is still
-- inert, the per-item lines below say which.
-- ============================================================================

--
-- The point is to make a partial load diagnosable without a bug reporter. If
-- LOAD_OK is false, LOAD_STAGE names the last point main.lua reached, which is
-- the region containing the error; if LOAD_OK is true but something is still
-- inert, the per-item lines below say which.
-- ============================================================================

-- Reports what the counters mean and how to read them.
--
-- COLLECT vs RENDER. TT:CollectDiagnostics() builds a plain table and never
-- prints or mutates add-on state; TT:PrintDiagnostics() renders that table and
-- does nothing else. The split is what makes the report testable: the harness
-- asserts the table, not chat text.
--
-- A row is { label = string, value = string, status = "ok"|"info"|"warn"|"error" }.
-- Section ids are stable and their order is fixed by DIAG_SECTION_ORDER.
local DIAG_STATUS = { ok = true, info = true, warn = true, error = true }
local DIAG_SECTION_ORDER = {
    "environment", "active-unit", "tooltip", "inspect",
    "events", "inspect-frame", "errors", "problems",
}
local DIAG_MAX_ERROR_ROWS = 10
local DIAG_MAX_PROBLEM_ROWS = 12
local DIAG_ZERO_RENDER_WARN_SECONDS = 120

local function diagValue(value)
    if (value == nil) then return "unknown" end
    return tostring(value)
end

local function diagSection(id, title)
    return { id = tostring(id), title = tostring(title), rows = {}, notes = {} }
end

local function diagRow(section, label, value, status)
    if (not section or type(section.rows) ~= "table") then return end
    if (not DIAG_STATUS[status]) then status = "info" end
    section.rows[#section.rows + 1] = {
        label = tostring(label),
        value = diagValue(value),
        status = status,
    }
end

local function diagUptime()
    local now = (type(GetTime) == "function") and GetTime() or 0
    local started = tonumber(rawget(TT, "loadTime")) or 0
    if (now <= 0 or started <= 0) then return 0, "unknown" end
    local elapsed = now - started
    if (elapsed < 0) then elapsed = 0 end
    local minutes = math.floor(elapsed / 60)
    local seconds = math.floor(elapsed - minutes * 60)
    if (minutes > 0) then
        return elapsed, string.format("%dm %ds", minutes, seconds)
    end
    return elapsed, string.format("%ds", seconds)
end

local function diagRate(count, total)
    count = tonumber(count) or 0
    total = tonumber(total) or 0
    if (total <= 0) then return nil end
    return string.format("%.1f%% (%d of %d)", (count / total) * 100, count, total)
end

-- The only map-derived list in the report. Never render from pairs(): sort by
-- count descending, then key ascending, so two reports of the same state match.
local function diagSortTeardowns(teardownBy)
    local list = {}
    if (type(teardownBy) ~= "table") then return list end
    for reason, count in pairs(teardownBy) do
        list[#list + 1] = { reason = tostring(reason), count = tonumber(count) or 0 }
    end
    table.sort(list, function(a, b)
        if (a.count ~= b.count) then return a.count > b.count end
        return a.reason < b.reason
    end)
    return list
end

local function diagTeardownText(teardownBy)
    local list = diagSortTeardowns(teardownBy)
    if (#list == 0) then return "none" end
    local parts = {}
    for i = 1, #list do
        parts[#parts + 1] = string.format("%s=%d", list[i].reason, list[i].count)
    end
    return table.concat(parts, ", ")
end

local function collectEnvironmentSection()
    local s = diagSection("environment", "environment")
    local elapsed, uptimeText = diagUptime()
    diagRow(s, "session uptime", uptimeText, elapsed >= DIAG_ZERO_RENDER_WARN_SECONDS and "info" or "ok")
    diagRow(s, "version", addOnVersion, "ok")
    diagRow(s, "load OK", TT.LOAD_OK and "yes"
        or ("NO -- main.lua stopped at stage: " .. tostring(TT.LOAD_STAGE)),
        TT.LOAD_OK and "ok" or "error")
    local family = CI and CI.family or "?"
    diagRow(s, "client family", family, (family == "?" or family == "unknown") and "error" or "ok")
    diagRow(s, "interface", CI and CI.interfaceVersion or "?", "ok")
    diagRow(s, "locale", _G.TACOTIP_ACTIVE_LOCALE or "?", "ok")
    local gs = _G.TT_GS
    diagRow(s, "GearScore bracket", gs and gs.BRACKET_SIZE or "none", gs and "ok" or "warn")
    local gt = _G.GameTooltip
    diagRow(s, "tooltip has NineSlice", gt and gt.NineSlice ~= nil, "ok")
    diagRow(s, "TT.HookedTooltipScripts", TT.HookedTooltipScripts
        and ("unit=" .. tostring(TT.HookedTooltipScripts.Unit)
            .. " item=" .. tostring(TT.HookedTooltipScripts.Item)) or "none",
        (TT.HookedTooltipScripts and TT.HookedTooltipScripts.Unit) and "ok" or "error")
    diagRow(s, "TT.HookedDefaultAnchor", tostring(TT.HookedDefaultAnchor or false), "ok")
    if (not TT.LOAD_OK) then
        s.notes[#s.notes + 1] = "An error was raised while loading main.lua at or after the stage above. "
            .. "/reload cannot fix it -- enable Lua error reporting (BugSack/Swatter) and reload."
    end
    return s
end

local function collectProblems()
    local problems = {}
    local function add(severity, text)
        problems[#problems + 1] = { severity = severity, text = tostring(text) }
    end

    if (not TT.LOAD_OK) then
        add("error", "main.lua did not finish loading (stage: " .. tostring(TT.LOAD_STAGE) .. ")")
    end

    if (not CI) then
        add("error", "LibForeverInspector is not available")
    else
        local projectId = rawget(_G, "WOW_PROJECT_ID")
        local iv = CI.interfaceVersion or 0
        if (CI.IsRetail and CI.IsRetail() and CI.IsForever and CI.IsForever()) then
            add("error", "client detected as BOTH Retail and WoW Forever (interface "
                .. tostring(iv) .. ", project " .. tostring(projectId) .. ")")
        elseif (CI.IsUnknown and CI.IsUnknown()) then
            add("error", "client family could not be resolved (interface "
                .. tostring(iv) .. ", project " .. tostring(projectId) .. ")")
        end
        if (projectId and CI.family == "classicEra" and projectId ~= 2) then
            add("error", "Classic Era expects project id 2, got " .. tostring(projectId))
        end
    end

    local cfg = _G.TacoTipConfig
    if (cfg and cfg.tooltip_border_texture and TT.GetTooltipBorderChoices) then
        local value = cfg.tooltip_border_texture
        local matched = false
        local ok, choices = pcall(function() return TT:GetTooltipBorderChoices() end)
        if (ok and choices) then
            for _, entry in ipairs(choices) do
                if (entry.value == value or entry.text == value) then
                    matched = true
                    break
                end
            end
        end
        if (not matched) then
            add("warn", "border setting '" .. tostring(value)
                .. "' matches no entry and is being replaced by the per-client default ("
                .. tostring(TT.GetDefaultTooltipBorder and TT:GetDefaultTooltipBorder()) .. ")")
        end
    end

    if (cfg) then
        if (cfg.show_power_bar and _G.UnitPowerType == nil) then
            add("error", "Power Bar is enabled but UnitPowerType is nil -- it cannot update")
        end
        if (cfg.show_hp_bar and _G.UnitHealthMax == nil) then
            add("error", "Health Bar is enabled but UnitHealthMax is nil -- it cannot update")
        end
        if (cfg.show_talents and (CI == nil or type(CI.GetSpecialization) ~= "function")) then
            add("error", "Talents are enabled but the inspector exposes no GetSpecialization")
        end
        if (cfg.custom_pos) then
            local p = cfg.custom_pos
            if (type(p) ~= "table" or type(p[1]) ~= "string"
                    or type(p[3]) ~= "number" or type(p[4]) ~= "number") then
                add("error", "custom_pos table contains corrupted coordinate entries")
            end
        end
    end

    if (TT.HookedTooltipScripts and not TT.HookedTooltipScripts.Unit) then
        add("error", "no unit tooltip delivery path is hooked on this client")
    end

    local totalErrors = tonumber(TT.totalErrorsCaught) or 0
    if (totalErrors > 0) then
        add("error", string.format("%d error(s) caught in pipeline/pcalls (last: '%s')",
            totalErrors, tostring(TT.lastTooltipError or "unknown")))
    end

    local resolveFailed = tonumber(TT.ev and TT.ev.resolveTooltipUnitFailed) or 0
    if (resolveFailed > 0) then
        add("error", string.format("Unit resolution failed %d time(s) since load (last cause: '%s')",
            resolveFailed, tostring(TT.ev.resolveTooltipUnitLastCause or "unknown")))
    end

    if (CI and type(CI.GetInspectStats) == "function") then
        local ok, st = pcall(CI.GetInspectStats, CI)
        if (ok and type(st) == "table") then
            local pendingDuration = tonumber(st.pendingDuration) or 0
            if (st.pendingUnit and pendingDuration > 3.0) then
                add("error", string.format(
                    "Inspect queue in-flight unit '%s' has been waiting %.1fs (stalled)",
                    tostring(st.pendingUnit), pendingDuration))
            end
            local timeouts = tonumber(st.timeouts) or 0
            if (timeouts > 0) then
                local readyCount = tonumber(st.ready) or 0
                local timeoutSev = (readyCount == 0 and timeouts >= 3) and "error" or "warn"
                add(timeoutSev, string.format("Inspect requests timed out %d time(s) without server response",
                    timeouts))
            end
            local rejected = tonumber(st.rejected) or 0
            if (rejected > 0) then
                add("warn", string.format("Inspect requests rejected %d time(s) (last refusal reason: '%s')",
                    rejected, tostring(st.lastRejectedReason or "unknown")))
            end
            if (st.lastError) then
                add("warn", "Last inspect-call error: " .. tostring(st.lastError))
            end
        end
    end

    local portraitFailed = tonumber(TT.ev and TT.ev.portraitSetFailed) or 0
    if (portraitFailed > 0) then
        local attempts = tonumber(TT.ev and TT.ev.portraitSetAttempts) or 0
        if (attempts > 0) then
            add("error", string.format(
                "Portrait model failed to load %d time(s) out of %d attempt(s); the tooltip retries on the next render",
                portraitFailed, attempts))
        else
            add("error", string.format(
                "Portrait model failed to load %d time(s); the tooltip retries on the next render",
                portraitFailed))
        end
    end
    local canSetBlocked = tonumber(TT.ev and TT.ev.portraitCanSetFalse) or 0
    if (canSetBlocked > 0) then
        add("warn", string.format(
            "Portrait CanSetUnit refused %d time(s) (old mesh cleared rather than retained)",
            canSetBlocked))
    end
    if (type(GameTooltip) == "table") then
        local okShow, ttShown = pcall(function() return GameTooltip.IsShown and GameTooltip:IsShown() == true end)
        ttShown = okShow and ttShown or false
        local p3 = rawget(GameTooltip, "TacoTipPortrait3D")
        if (type(p3) ~= "table") then p3 = nil end
        local p2 = rawget(GameTooltip, "TacoTipPortrait")
        if (type(p2) ~= "table") then p2 = nil end
        local p3Shown = (p3 and p3.IsShown and pcall(p3.IsShown, p3) and p3:IsShown() == true) or false
        local p2Shown = (p2 and p2.IsShown and pcall(p2.IsShown, p2) and p2:IsShown() == true) or false
        if ((p3Shown or p2Shown) and not ttShown) then
            add("warn", "Portrait frame is still shown while GameTooltip is hidden (stale reset state)")
        end
        if (p3Shown and p2Shown) then
            add("warn", "Both 3D and 2D portrait frames are shown simultaneously on GameTooltip")
        end
        if ((p3Shown or p2Shown) and cfg and cfg.tooltip_portrait == false) then
            add("warn", "Portrait frame is shown even though tooltip_portrait is disabled")
        end
    end

    local unreadablePayload = tonumber(TT.ev and TT.ev.itemPayloadUnreadable) or 0
    if (unreadablePayload > 0) then
        add("warn", string.format("%d item tooltip(s) supplied an unreadable (secret) payload; "
            .. "TacoTip skipped its rows and left the client's own lines alone", unreadablePayload))
    end
    local secretLinksDropped = tonumber(TT.ev and TT.ev.itemSecretLink) or 0
    if (secretLinksDropped > 0) then
        add("warn", string.format("%d item link(s) arrived secret and were dropped before C_Item.GetItemInfo",
            secretLinksDropped))
    end
    local lostRows = tonumber(TT.ev and TT.ev.itemRowsRemoved) or 0
    if (lostRows > 0) then
        add("warn", string.format("%d item hover(s) ended with FEWER tooltip lines than they started with",
            lostRows))
    end
    local refusedTally = TT.ev and TT.ev.secretRefused
    if (type(refusedTally) == "table") then
        local total, names = 0, {}
        for key, count in pairs(refusedTally) do
            total = total + (tonumber(count) or 0)
            names[#names + 1] = tostring(key)
        end
        table.sort(names)
        if (total > 0) then
            add("warn", string.format(
                "%d secret refusal(s) by API (%s); those calls answered unknown rather than raising",
                total, table.concat(names, ", ")))
        end
    end

    local warningCount = (type(TT.warningLog) == "table") and #TT.warningLog or 0
    if (warningCount > 0) then
        add("warn", string.format("%d warning(s) recorded (%d kept in the log) (last: '%s')",
            tonumber(TT.totalWarnings) or warningCount, warningCount,
            tostring(TT.warningLog[warningCount].message or "unknown")))
    end

    if (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        add("warn", "Player is in combat lockdown; protected UI actions are restricted")
    end

    local elapsed, uptimeText = diagUptime()
    if ((tonumber(TT.ev and TT.ev.unitRender) or 0) == 0 and elapsed >= DIAG_ZERO_RENDER_WARN_SECONDS) then
        add("warn", "No unit renders recorded after " .. tostring(uptimeText)
            .. "; hover a character to exercise the tooltip pipeline")
    end

    return problems
end

local function buildVerdict(problems)
    local count = #problems
    if (count == 0) then
        return { healthy = true, count = 0, severity = "none", text = "HEALTHY -- no problems detected" }
    end
    local highest = "warn"
    local firstText = "unknown"
    if (type(problems[1]) == "table" and problems[1].text) then
        firstText = tostring(problems[1].text)
    end
    for i = 1, count do
        local p = problems[i]
        if (type(p) == "table" and p.severity == "error") then
            highest = "error"
            firstText = tostring(p.text or "unknown")
            break
        end
    end
    if (#firstText > 120) then
        firstText = string.sub(firstText, 1, 117) .. "..."
    end
    local noun = (count == 1) and "problem" or "problems"
    return {
        healthy = false,
        count = count,
        severity = highest,
        text = string.format("%d %s, highest: %s -- %s", count, noun, highest, firstText),
    }
end

local function collectActiveUnitSection()
    local s = diagSection("active-unit", "active unit context")
    local activeUnit = nil
    if (safeUnitExists("mouseover")) then
        activeUnit = "mouseover"
    elseif (safeUnitExists("target")) then
        activeUnit = "target"
    elseif (safeUnitExists("player")) then
        activeUnit = "player"
    end
    if (not activeUnit) then
        diagRow(s, "active unit context", "no active unit found (hover or target a unit)", "info")
        return s
    end

    s.title = "active unit context (" .. tostring(activeUnit) .. ")"
    local fnUnitName = _G.UnitName or UnitName
    local fnUnitGUID = _G.UnitGUID or UnitGUID
    local fnUnitLevel = _G.UnitLevel or UnitLevel
    local fnUnitClass = _G.UnitClass or UnitClass
    local fnUnitRace = _G.UnitRace or UnitRace
    local name = (type(fnUnitName) == "function" and fnUnitName(activeUnit)) or "?"
    if (isSecretValue(name)) then name = "<secret>" end
    local guid = (type(fnUnitGUID) == "function" and fnUnitGUID(activeUnit)) or "?"
    if (isSecretValue(guid)) then guid = "<secret>" end
    local isPlayer = safeUnitIsPlayer(activeUnit)
    local level = (type(fnUnitLevel) == "function" and fnUnitLevel(activeUnit)) or "?"
    if (isSecretValue(level)) then level = "<secret>" end
    local class = (type(fnUnitClass) == "function" and fnUnitClass(activeUnit)) or "?"
    if (isSecretValue(class)) then class = "<secret>" end
    local race = (type(fnUnitRace) == "function" and fnUnitRace(activeUnit)) or ""
    if (isSecretValue(race)) then race = "<secret>" end
    diagRow(s, "unit", string.format("%s (%slevel %s, %s%s)",
        name,
        isPlayer and "Player, " or "NPC, ",
        tostring(level),
        race ~= "" and (race .. " ") or "",
        class), "info")
    diagRow(s, "GUID", guid, "info")
    if (isPlayer) then
        local fnCanInspect = _G.CanInspect or CanInspect
        local fnCheckInteractDistance = _G.CheckInteractDistance or CheckInteractDistance
        local fnUnitIsConnected = _G.UnitIsConnected or UnitIsConnected
        local fnUnitCanAttack = _G.UnitCanAttack or UnitCanAttack
        local okCan, rawCan = pcall(fnCanInspect, activeUnit)
        local canInspect = (type(fnCanInspect) == "function" and okCan) and rawCan or false
        local canInspectStr = isSecretValue(canInspect) and "<secret>" or tostring(canInspect)
        local interactDist = "n/a"
        if (type(fnCheckInteractDistance) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okID, idVal = pcall(fnCheckInteractDistance, activeUnit, 1)
            if (okID) then
                interactDist = isSecretValue(idVal) and "<secret>" or tostring(idVal)
            else
                interactDist = "protected"
            end
        end
        local isVisible = false
        if (type(_G.UnitIsVisible) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okVis, vis = pcall(_G.UnitIsVisible, activeUnit)
            if (okVis) then isVisible = vis end
        end
        local isVisibleStr = isSecretValue(isVisible) and "<secret>" or tostring(isVisible)
        local isConnected = false
        if (type(fnUnitIsConnected) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okConn, conn = pcall(fnUnitIsConnected, activeUnit)
            if (okConn) then isConnected = conn end
        end
        local isConnectedStr = isSecretValue(isConnected) and "<secret>" or tostring(isConnected)
        local canAttack = false
        if (type(fnUnitCanAttack) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okAtk, atk = pcall(fnUnitCanAttack, "player", activeUnit)
            if (okAtk) then canAttack = atk end
        end
        local canAttackStr = isSecretValue(canAttack) and "<secret>" or tostring(canAttack)
        diagRow(s, "inspectable",
            string.format("CanInspect=%s | InteractDist(1)=%s | Visible=%s | Connected=%s | Hostile=%s",
                canInspectStr, tostring(interactDist), isVisibleStr, isConnectedStr,
                canAttackStr), "info")
        local distStr = nil
        if (type(_G.UnitDistanceSquared) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okDist, d2, chk = pcall(_G.UnitDistanceSquared, activeUnit)
            if (okDist and (isSecretValue(d2) or isSecretValue(chk))) then
                -- Secret test first: the reported distance is never compared,
                -- formatted or converted while it may be restricted.
                distStr = "protected (secret in combat)"
            elseif (okDist and d2 ~= nil) then
                if (chk and type(d2) == "number" and d2 >= 0) then
                    distStr = string.format("~%.1fyd (dist^2: %.1f)", math.sqrt(d2), d2)
                end
            end
        end
        if (not distStr and type(fnCheckInteractDistance) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            -- Fallback tiered range estimation via CheckInteractDistance indices:
            -- 3: Duel (~10yd), 2: Trade (~11yd), 1: Inspect (~28yd)
            local okDuel, inDuel = pcall(fnCheckInteractDistance, activeUnit, 3)
            local okTrade, inTrade = pcall(fnCheckInteractDistance, activeUnit, 2)
            local okInspect, inInspect = pcall(fnCheckInteractDistance, activeUnit, 1)
            if (okDuel and inDuel and not isSecretValue(inDuel)) then
                distStr = "<= 10yd (close/duel range)"
            elseif (okTrade and inTrade and not isSecretValue(inTrade)) then
                distStr = "<= 11yd (trade range)"
            elseif (okInspect and inInspect and not isSecretValue(inInspect)) then
                distStr = "<= 28yd (inspect range)"
            elseif (okInspect and inInspect == false and not isSecretValue(inInspect)) then
                distStr = "> 28yd (out of inspect range)"
            end
        end
        diagRow(s, "distance", distStr or "unknown", "info")
        diagRow(s, "GearScore option",
            (TacoTipConfig and TacoTipConfig.show_gs_player) and "on" or "off", "info")
        -- Self has no inspect-cache record; the tooltip reads it live. Show the
        -- same read here so a missing self line can be attributed to the score
        -- (0 / no scored gear) instead of the render. useCallback=false keeps
        -- the probe from registering completion callbacks; it may still ask the
        -- client for uncached item data, which the hover path already does.
        if (guid ~= "?" and guid ~= "<secret>" and safeEquals(guid, safeUnitGUID("player")) and type(_G.TT_GS) == "table"
                and type(_G.TT_GS.GetScore) == "function") then
            local scoreOk, liveScore, liveIlvl = pcall(_G.TT_GS.GetScore, _G.TT_GS, guid, false)
            local liveText = scoreOk
                and string.format("%s (iLvl %s)", tostring(liveScore), tostring(liveIlvl))
                or ("failed: " .. tostring(liveScore))
            diagRow(s, "live self score", liveText,
                (scoreOk and type(liveScore) == "number" and liveScore > 0) and "ok" or "warn")
        end
        if (CI and type(CI.GetUnitData) == "function") then
            local cached = CI:GetUnitData(guid)
            if (cached) then
                local now = (type(GetTime) == "function") and GetTime() or 0
                local age = (cached.time and cached.time ~= 0 and now > 0)
                    and string.format("%.1fs ago", now - cached.time) or "unknown"
                local cacheStatus = "info"
                if (cached.incomplete and not cached.retryPending) then cacheStatus = "warn" end
                diagRow(s, "cached data", string.format("yes (age: %s | stale: %s | incomplete: %s)",
                    age, tostring(cached.stale or false), tostring(cached.incomplete or false)), cacheStatus)
                local gs, ilvl, scoreReady = 0, 0, false
                -- Side-effect-free score: only score when every cached link's
                -- item data is ALREADY in the client cache. GetItemInfo never
                -- requests; calling GetScore on a partially cached set would.
                local getItemInfo = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
                local anyLink, allCached = false, type(getItemInfo) == "function"
                if (allCached and type(cached.items) == "table") then
                    for slot = 1, 18 do
                        local link = cached.items[slot]
                        -- Same argument contract as WarmGearItemData: GetItemInfo
                        -- declares SecretArguments = "AllowedWhenUntainted", so a
                        -- secret link must be tested before the call.
                        if (type(link) ~= "nil" and not isSecretValue(link)) then
                            anyLink = true
                            local okInfo, info = pcall(getItemInfo, link)
                            if (not okInfo or not info) then
                                allCached = false
                                break
                            end
                        end
                    end
                else
                    allCached = false
                end
                if (anyLink and allCached and GearScore and GearScore.GetScore) then
                    local okScore, score, itemLevel = pcall(GearScore.GetScore, GearScore, guid, false)
                    if (okScore) then
                        gs, ilvl, scoreReady = score or 0, itemLevel or 0, true
                    end
                end
                local spec = (CI.GetLocalizedSpecName and CI:GetLocalizedSpecName(guid)) or nil
                if (not spec and CI.GetSpecialization) then
                    local specIndex = CI:GetSpecialization(guid)
                    local _, classToken
                    if (type(fnUnitClass) == "function") then
                        _, classToken = fnUnitClass(activeUnit)
                    end
                    if (specIndex and classToken and not isSecretValue(classToken) and CI.GetSpecializationName) then
                        spec = CI:GetSpecializationName(classToken, specIndex)
                    end
                end
                if (scoreReady) then
                    diagRow(s, "GearScore / iLvl", string.format("GS=%s | iLvl=%s | Spec=%s",
                        tostring(gs), tostring(ilvl), tostring(spec or "none")), "info")
                else
                    -- Not scored because the client has not cached every link.
                    -- Dashes, never a word that could read as a tooltip state:
                    -- nothing printed here is ever shown on a tooltip, and the
                    -- tooltip omits the line until the real numbers exist.
                    diagRow(s, "GearScore / iLvl", "GS=- | iLvl=- | Spec="
                        .. tostring(spec or "none"), "info")
                    s.notes[#s.notes + 1] = "GearScore needs every equipped item link in the client "
                        .. "item cache. The tooltip requests the missing ones and renders the line "
                        .. "when the data arrives."
                end
            else
                local pending = false
                if (CI.inspectStats and CI.inspectStats.pendingUnit == activeUnit) then
                    pending = true
                end
                diagRow(s, "cached data", pending and "no (inspect in-flight)" or "no (not in cache)", "info")
            end
        end
        -- Forever: the tooltip's own talent source for this unit, so a missing
        -- Talents line is attributable without guessing. No record means the
        -- inspect never completed; a record with no entries means the client
        -- did not answer the inspect trait config (or answered it before the
        -- config was loaded, which the tooltip retries while the GUID matches).
        if (isForever and CI and type(CI.GetForeverTalentData) == "function") then
            local okT, talentData = pcall(CI.GetForeverTalentData, CI, activeUnit)
            if (okT and talentData and talentData.entries and #talentData.entries > 0) then
                diagRow(s, "forever talents", string.format("yes (%d group(s), active %s)",
                    #talentData.entries, tostring(talentData.active)), "ok")
            elseif (okT) then
                local hasRecord = false
                if (type(CI.GetUnitData) == "function") then
                    local okRec, rec = pcall(CI.GetUnitData, CI, guid)
                    hasRecord = okRec and rec ~= nil
                end
                diagRow(s, "forever talents",
                    hasRecord and "no (cached record has no trait data)"
                    or "no (no inspect cache record)", "warn")
            else
                diagRow(s, "forever talents", "read failed: " .. tostring(talentData), "error")
            end
        end
        -- Why the Zone row is or is not drawn for the current hover.
        -- The gate is the tooltip owner's own unit token, so report that token
        -- (not the resolved tooltip token) and the map answer it produced.
        -- Reported on every family, matching the cross-client row.
        local owner = (GameTooltip and type(GameTooltip.GetOwner) == "function")
            and GameTooltip:GetOwner() or nil
        local ownerUnit = (type(owner) == "table" and not TT.isSecretValue(owner)) and owner.unit or nil
        if (TT.isSecretValue(ownerUnit)) then ownerUnit = nil end
        local eligible = isZoneRowEligibleUnit(ownerUnit)
        local zoneName = getUnitZoneName(ownerUnit) or getUnitZoneName(activeUnit)
        diagRow(s, "zone row", string.format("owner unit=%s | eligible=%s | zone=%s",
                tostring(ownerUnit or "none"), tostring(eligible), tostring(zoneName or "none")),
            (eligible and zoneName) and "ok" or "warn")
    end
    return s
end

local function collectTooltipSection()
    local s = diagSection("tooltip", "tooltip & anchoring")
    local cfg = _G.TacoTipConfig
    local anchorMode = "Default Screen Corner"
    if (cfg) then
        if (cfg.anchor_mouse) then
            anchorMode = "Mouse Anchor"
        elseif (cfg.custom_pos) then
            anchorMode = "Custom Position (docked to mover)"
        end
    end
    diagRow(s, "anchor mode", anchorMode, "info")
    local customPos = cfg and cfg.custom_pos
    if (type(customPos) == "table") then
        diagRow(s, "custom pos", string.format("[%s, rel=%s, x=%s, y=%s]",
            tostring(customPos[1]), tostring(customPos[2]), tostring(customPos[3]), tostring(customPos[4])), "info")
        diagRow(s, "custom anchor", tostring(cfg.custom_anchor or "TOPLEFT"), "info")
    end
    local ev = TT.ev or {}
    diagRow(s, "anchors executed", string.format("custom=%s, mouse=%s, default=%s",
        tostring(ev.anchorCustomPos or 0),
        tostring(ev.anchorMouse or 0),
        tostring(ev.anchorDefault or 0)), "info")
    diagRow(s, "container bypasses", ev.anchorContainerBypass or 0, "info")
    diagRow(s, "anchor bypasses", string.format("spell=%s, non-unit=%s",
        tostring(ev.anchorSpellBypass or 0), tostring(ev.anchorNonUnitBypass or 0)), "info")
    local renders = tonumber(ev.unitRender) or 0
    local failed = tonumber(ev.resolveTooltipUnitFailed) or 0
    local misses = tonumber(ev.gsCallbackNoUnit) or 0
    diagRow(s, "unit resolves", string.format("renders=%s, failed=%s, gs-callback-misses=%s (last fail cause: %s)",
        tostring(renders), tostring(failed), tostring(misses),
        tostring(ev.resolveTooltipUnitLastCause or "none")), failed > 0 and "warn" or "info")
    local resolutionRate = diagRate(failed, renders)
    if (resolutionRate) then
        diagRow(s, "unit resolution rate", resolutionRate, failed > 0 and "warn" or "ok")
    end
    local callbacks = tonumber(ev.gsCallback) or 0
    local missRate = diagRate(misses, callbacks)
    if (missRate) then
        diagRow(s, "gs-callback miss rate", missRate, "info")
    end
    local portraitDesc = "Disabled"
    if (cfg and cfg.tooltip_portrait) then
        portraitDesc = cfg.tooltip_portrait_3d and "3D Model" or "2D Icon"
    end
    diagRow(s, "portrait mode", portraitDesc, "info")
    if (cfg and cfg.tooltip_portrait_3d) then
        diagRow(s, "portrait zoom", tostring(cfg.tooltip_portrait_zoom or 0.75), "info")
    end
    local portraitFailed = tonumber(ev.portraitSetFailed) or 0
    diagRow(s, "portrait set failures", portraitFailed, portraitFailed > 0 and "warn" or "ok")
    local portraitAttempts = tonumber(ev.portraitSetAttempts) or 0
    local portraitOk = tonumber(ev.portraitSetSucceeded) or 0
    local portraitBlocked = tonumber(ev.portraitCanSetFalse) or 0
    local portraitDeferred = tonumber(ev.portraitSetDeferred) or 0
    local portraitKeyHits = tonumber(ev.portraitKeyHits) or 0
    local portrait2D = tonumber(ev.portrait2DSets) or 0
    local failRate = (portraitAttempts > 0)
        and (diagRate(portraitFailed, portraitAttempts) or "n/a")
        or "n/a"
    diagRow(s, "portrait pipeline", string.format(
            "attempts=%s, ok=%s, fail=%s (%s), defer=%s, canSet=false=%s, key-hits=%s, 2d=%s",
            tostring(portraitAttempts), tostring(portraitOk), tostring(portraitFailed), failRate,
            tostring(portraitDeferred), tostring(portraitBlocked), tostring(portraitKeyHits), tostring(portrait2D)),
        (portraitFailed > 0 or portraitBlocked > 0) and "warn" or "info")
    if (type(GameTooltip) == "table") then
        local okShown, ttShown = pcall(function() return GameTooltip.IsShown and GameTooltip:IsShown() == true end)
        ttShown = okShown and ttShown or false
        local p3 = rawget(GameTooltip, "TacoTipPortrait3D")
        if (type(p3) ~= "table") then p3 = nil end
        local p2 = rawget(GameTooltip, "TacoTipPortrait")
        if (type(p2) ~= "table") then p2 = nil end
        local p3Shown = (p3 and p3.IsShown and pcall(p3.IsShown, p3) and p3:IsShown() == true) or false
        local p2Shown = (p2 and p2.IsShown and pcall(p2.IsShown, p2) and p2:IsShown() == true) or false
        local p3Pts = (p3 and p3.GetNumPoints and pcall(p3.GetNumPoints, p3)) and tostring(p3:GetNumPoints()) or "?"
        local p3Alpha = (p3 and p3.GetAlpha and pcall(p3.GetAlpha, p3)) and
            string.format("%.2f", tonumber(p3:GetAlpha()) or 0) or "?"
        local gState = rawget(GameTooltip, "_tacoTipState")
        local desync = ((p3Shown or p2Shown) and not ttShown) or (p3Shown and p2Shown)
        diagRow(s, "portrait live state", string.format(
                "ttShown=%s | 3d=%s(shown=%s, alpha=%s, key=%s, retries=%s, side=%s, pts=%s) | 2d=%s(shown=%s) | state(cur=%s, owner=%s, anchored=%s)",
                tostring(ttShown),
                tostring(p3 ~= nil), tostring(p3Shown), p3Alpha,
                safeDiagValue(p3 and p3.tacoTipModelKey),
                tostring(p3 and p3.tacoTipSetRetries or 0),
                tostring(p3 and p3._tacoTipAnchorSide or "none"), p3Pts,
                tostring(p2 ~= nil), tostring(p2Shown),
                safeDiagValue(gState and gState.currentUnitGUID),
                safeDiagValue(gState and gState.ownerUnitGUID),
                tostring(gState and gState.portraitAnchored or false)),
            desync and "warn" or "info")
    end
    local traceEntries = getPortraitTraceEntries()
    if (#traceEntries > 0) then
        local last = traceEntries[#traceEntries]
        local uvisText = (last.uVis ~= nil) and tostring(last.uVis) or "-"
        diagRow(s, "portrait last event", string.format(
            "#%s %s (%s) [tt=%s p3=%s p3v=%s uvis=%s] prev=%s -> new=%s (%s)",
            tostring(last.seq or #traceEntries), tostring(last.op or "?"),
            tostring(last.reason or "-"), tostring(last.ttShown), tostring(last.p3Shown),
            tostring(last.p3Vis), uvisText,
            tostring(last.prevKey or "nil"), tostring(last.newKey or "nil"),
            tostring(last.outcome or "-")), "info")
    end
    local itemHooks = tonumber(ev.itemHook) or 0
    if (itemHooks > 0) then
        local unreadablePayload = tonumber(ev.itemPayloadUnreadable) or 0
        local secretLinks = tonumber(ev.itemSecretLink) or 0
        diagRow(s, "item tooltip hooks", string.format(
                "renders=%s, unreadable payload=%s, no payload=%s, secret link=%s, no link=%s",
                tostring(itemHooks), tostring(unreadablePayload),
                tostring(tonumber(ev.itemPayloadMissing) or 0), tostring(secretLinks),
                tostring(tonumber(ev.itemNoLink) or 0)),
            (unreadablePayload + secretLinks) > 0 and "warn" or "info")
    end
    -- Secret restrictions that are active right now. This is the row a user
    -- report needs: it answers "was this reported hover inside combat /
    -- an encounter / a restricted map" without the user having to know, and it
    -- is a read-only client state probe (no addon restrictions applied).
    diagRow(s, "secret restrictions", TT:RestrictionSnapshot(), "info")
    local itemRowsBefore = tonumber(ev.itemRowsLastBefore)
    local itemRowsAfter = tonumber(ev.itemRowsLastAfter)
    if (itemRowsBefore and itemRowsAfter) then
        local lost = tonumber(ev.itemRowsRemoved) or 0
        diagRow(s, "item row delta", string.format(
            "last hover: %s -> %s (ours %+d), hovers that LOST rows=%s",
            tostring(itemRowsBefore), tostring(itemRowsAfter), itemRowsAfter - itemRowsBefore,
            tostring(lost)), lost > 0 and "warn" or "info")
    end
    local refusedTally = ev.secretRefused
    if (type(refusedTally) == "table") then
        local list = {}
        for key, count in pairs(refusedTally) do
            list[#list + 1] = { key = tostring(key), count = tonumber(count) or 0 }
        end
        table.sort(list, function(a, b)
            if (a.count ~= b.count) then return a.count > b.count end
            return a.key < b.key
        end)
        local parts = {}
        for i = 1, #list do
            parts[#parts + 1] = list[i].key .. "=" .. tostring(list[i].count)
        end
        if (#parts > 0) then
            diagRow(s, "secret refusals by API", table.concat(parts, ", "), "warn")
        end
    end
    local lastItem = ev.lastItem
    if (type(lastItem) == "table") then
        diagRow(s, "last item hover", string.format(
            "id=%s, ours=%+d rows, payload=%s, secret link=%s, restrictions=%s, at %ss",
            tostring(lastItem.id or "?"), tonumber(lastItem.rowsAdded) or 0,
            tostring(lastItem.payload), tostring(lastItem.linkSecret),
            tostring(lastItem.restrictions), tostring(tonumber(lastItem.at) or 0)), "info")
    end
    if (portraitFailed > 0 and portraitAttempts == 0) then
        s.notes[#s.notes + 1] = "portraitSetFailed was incremented outside SetUnit instrumentation."
    end
    return s
end

local function collectInspectSection()
    local s = diagSection("inspect", "inspect engine & queue")
    if (not CI or type(CI.GetInspectStats) ~= "function") then
        diagRow(s, "inspect engine", "unavailable (LibForeverInspector did not load)", "error")
        return s
    end
    local ok, st = pcall(CI.GetInspectStats, CI)
    if (not ok or type(st) ~= "table") then
        diagRow(s, "inspect engine", "GetInspectStats failed: " .. tostring(st), "error")
        return s
    end
    local pendingStr = "none (idle)"
    if (st.pendingUnit) then
        pendingStr = string.format("unit='%s' (waiting %.1fs)", tostring(st.pendingUnit),
            tonumber(st.pendingDuration) or 0)
    end
    diagRow(s, "queue state", string.format("queue size: %s | in-flight: %s",
        tostring(st.queueLength or 0), pendingStr), "info")
    diagRow(s, "cache summary", string.format("%s players (%s stale, %s incomplete)",
        tostring(st.cacheCount or 0), tostring(st.staleCount or 0), tostring(st.incompleteCount or 0)), "info")
    local timeouts = tonumber(st.timeouts) or 0
    diagRow(s, "requests / timeouts", string.format("notifies=%s, ready=%s, timeouts=%s, rejected=%s",
        tostring(st.notifies or 0), tostring(st.ready or 0), tostring(timeouts),
        tostring(st.rejected or 0)), timeouts > 0 and "warn" or "info")
    diagRow(s, "queue overflow drops", st.queueOverflowDrops or 0, "info")
    diagRow(s, "queue drain drops", st.queueDrainedDrops or 0, "info")
    if (st.lastRejectedUnit) then
        diagRow(s, "last refusal", string.format("unit='%s', yards=%s, reason='%s'",
            tostring(st.lastRejectedUnit),
            st.lastRejectedDistance and (tostring(st.lastRejectedDistance) .. "yd") or "unknown",
            tostring(st.lastRejectedReason or "unknown")), "info")
    end
    diagRow(s, "learned max range", st.learnedRange and (tostring(st.learnedRange) .. "yd") or "unknown", "info")
    diagRow(s, "probe suppression", string.format("errors=%s, voice=%s, sound=%s",
        tostring(st.suppressed or 0), tostring(st.suppressedVoice or 0), tostring(st.suppressedSound or 0)), "info")
    if (st.lastError) then
        diagRow(s, "last inspect-call error", tostring(st.lastError), "warn")
    end
    diagRow(s, "proximity scan", string.format("enqueued=%s, fallback=%s, skipped_dist=%s",
        tostring(st.scanEnqueued or 0), tostring(st.scanFallback or 0), tostring(st.scanSkippedDistance or 0)), "info")
    return s
end

local function collectEventSection()
    local s = diagSection("events", "event counters (cumulative since /reload)")
    local ev = TT.ev or {}
    local total = (tonumber(ev.unitRender) or 0) + (tonumber(ev.gsCallback) or 0)
        + (tonumber(ev.portraitHide) or 0) + (tonumber(ev.portraitDestroy) or 0)
        + (tonumber(ev.portraitModelHidden) or 0)
    if (total == 0) then
        diagRow(s, "event counters", "no events recorded yet -- hover a character first", "info")
    end
    diagRow(s, "unit renders", ev.unitRender or 0, "info")
    diagRow(s, "GearScore callbacks", string.format("%s (reentrant=%s, wrong unit=%s)",
        tostring(ev.gsCallback or 0),
        tostring(ev.gsCallbackReentrant or 0),
        tostring(ev.gsCallbackWrongUnit or 0)), "info")
    diagRow(s, "GearScore callback misses", ev.gsCallbackNoUnit or 0, "info")
    diagRow(s, "portrait hides (on clear)", ev.portraitModelHidden or 0, "info")
    diagRow(s, "portrait teardowns", string.format("%s (destroys: %s)",
        tostring(ev.portraitHide or 0),
        tostring(ev.portraitDestroy or 0)), "info")
    diagRow(s, "portrait re-anchors", ev.portraitAnchor or 0, "info")
    diagRow(s, "portrait clear/hide ops", string.format(
        "clearModel=%s, onClearSkipped=%s, onHideRan=%s, onHideSkipped=%s",
        tostring(ev.portraitClearModelCalls or 0),
        tostring(ev.portraitOnClearSkipped or 0),
        tostring(ev.portraitOnHideRan or 0),
        tostring(ev.portraitOnHideSkipped or 0)), "info")
    local recentTrace = getPortraitTraceEntries()
    if (#recentTrace > 0) then
        local parts = {}
        local first = math.max(1, #recentTrace - 4)
        for i = first, #recentTrace do
            local t = recentTrace[i]
            parts[#parts + 1] = string.format("%s(%s->%s)",
                tostring(t.op), tostring(t.reason or "-"), tostring(t.outcome or "-"))
        end
        diagRow(s, "portrait last 5 events", table.concat(parts, " -> "), "info")
    end
    diagRow(s, "teardowns by reason", diagTeardownText(ev.teardownBy), "info")
    return s
end

local function collectInspectFrameSection()
    local s = diagSection("inspect-frame", "inspect frame UI")
    diagRow(s, "InspectModelFrame exists", InspectModelFrame ~= nil, "info")
    diagRow(s, "InspectPaperDollFrame exists", InspectPaperDollFrame ~= nil, "info")
    diagRow(s, "guild guard installed", rawget(_G, "_tacoTipInspectGuildGuarded") and true or false, "info")
    diagRow(s, "overlay initialised", TT.InitInspectFrame == nil, "info")
    diagRow(s, "InspectGearScore exists", rawget(_G, "InspectGearScore") ~= nil, "info")
    diagRow(s, "InspectAvgItemLvl exists", rawget(_G, "InspectAvgItemLvl") ~= nil, "info")
    diagRow(s, "InspectFrame exists", InspectFrame ~= nil, "info")
    if (InspectFrame) then
        local okShown, shown = pcall(function() return InspectFrame:IsShown() end)
        -- Do not use the "and value or fallback" idiom here: false is falsy, so a
        -- HIDDEN InspectFrame would report "unknown" instead of "false".
        if (okShown) then
            diagRow(s, "InspectFrame shown", (shown == true) and true or false, "info")
        else
            diagRow(s, "InspectFrame shown", "unknown", "info")
        end
        local inspected = "nil"
        if (InspectFrame.unit ~= nil) then
            inspected = (type(InspectFrame.unit) == "string") and InspectFrame.unit or "set"
        end
        diagRow(s, "InspectFrame.unit", inspected, "info")
    end
    return s
end

local function collectErrorsSection()
    local s = diagSection("errors", "error history")
    diagRow(s, "total errors caught", TT.totalErrorsCaught or 0, "info")
    local warnCount = (type(TT.warningLog) == "table") and #TT.warningLog or 0
    diagRow(s, "total warnings recorded", string.format("%s (log holds %s)",
            tostring(TT.totalWarnings or warnCount), tostring(warnCount)),
        (tonumber(TT.totalWarnings) or warnCount) > 0 and "warn" or "info")
    diagRow(s, "pipeline suppressed", (TT.ev and TT.ev.pipelineErrorsSuppressed) or 0, "info")
    diagRow(s, "last tooltip error", TT.lastTooltipError or "none",
        TT.lastTooltipError and "warn" or "info")
    local log = TT.errorLog
    if (type(log) ~= "table" or #log == 0) then
        diagRow(s, "recent error entries", "none recorded since /reload", "info")
    else
        local startIdx = math.max(1, #log - (DIAG_MAX_ERROR_ROWS - 1))
        local shown = 0
        for i = startIdx, #log do
            local entry = log[i]
            if (type(entry) == "table") then
                shown = shown + 1
                local value = string.format("[%.1fs] [%s] %s%s",
                    tonumber(entry.time) or 0,
                    tostring(entry.subsystem or "Error"),
                    tostring(entry.message or ""),
                    entry.context and (" (" .. tostring(entry.context) .. ")") or "")
                diagRow(s, "recent error " .. shown, value, "error")
            end
        end
        local older = #log - shown
        if (older > 0) then
            diagRow(s, "recent error entries", "...and " .. older .. " older "
                .. (older == 1 and "entry" or "entries"), "info")
        end
    end
    local wlog = TT.warningLog
    if (type(wlog) == "table" and #wlog > 0) then
        local wStart = math.max(1, #wlog - 3)
        local wShown = 0
        for i = wStart, #wlog do
            local entry = wlog[i]
            if (type(entry) == "table") then
                wShown = wShown + 1
                local value = string.format("[%.1fs] [%s] %s%s",
                    tonumber(entry.time) or 0,
                    tostring(entry.subsystem or "Warning"),
                    tostring(entry.message or ""),
                    entry.context and (" (" .. tostring(entry.context) .. ")") or "")
                diagRow(s, "recent warning " .. wShown, value, "warn")
            end
        end
    end
    return s
end

local function collectDiagnosticSections(problems)
    local builders = {
        collectEnvironmentSection,
        collectActiveUnitSection,
        collectTooltipSection,
        collectInspectSection,
        collectEventSection,
        collectInspectFrameSection,
        collectErrorsSection,
    }
    local sections = {}
    for i = 1, #builders do
        local ok, section = pcall(builders[i])
        if (ok and type(section) == "table") then
            sections[#sections + 1] = section
        else
            local id = DIAG_SECTION_ORDER[i] or ("section-" .. i)
            local failed = diagSection(id, id)
            diagRow(failed, "section failed", tostring(section), "error")
            sections[#sections + 1] = failed
            problems[#problems + 1] = {
                severity = "error",
                text = "diagnostics section '" .. tostring(id) .. "' failed: " .. tostring(section),
            }
        end
    end
    return sections
end

local function collectProblemSection(problems)
    local s = diagSection("problems", "problems")
    if (#problems == 0) then
        diagRow(s, "problems", "none detected (system healthy)", "ok")
        return s
    end
    local shown = 0
    for i = 1, #problems do
        if (shown >= DIAG_MAX_PROBLEM_ROWS) then break end
        local p = problems[i]
        shown = shown + 1
        local severity = (type(p) == "table" and p.severity == "error") and "error" or "warn"
        diagRow(s, "problem " .. shown .. " (" .. severity .. ")",
            (type(p) == "table" and p.text) or "unknown", severity)
    end
    local remaining = #problems - shown
    if (remaining > 0) then
        diagRow(s, "problems", "...and " .. remaining .. " more", "info")
    end
    return s
end

function TT:CollectDiagnostics()
    local elapsed, uptimeText = diagUptime()
    local okProblems, rawProblems = pcall(collectProblems)
    local problems
    if (not okProblems or type(rawProblems) ~= "table") then
        problems = { { severity = "error", text = "problem collection failed: " .. tostring(rawProblems) } }
    else
        problems = rawProblems
    end
    local sections = collectDiagnosticSections(problems)
    sections[#sections + 1] = collectProblemSection(problems)
    return {
        version = addOnVersion,
        uptime = elapsed,
        uptimeText = uptimeText,
        verdict = buildVerdict(problems),
        sections = sections,
        problems = problems,
    }
end

local function diagRenderRow(row)
    local label = tostring(row.label or "?")
    local value = tostring(row.value)
    local suffix = ""
    if (row.status == "warn") then
        suffix = " [warn]"
    elseif (row.status == "error") then
        suffix = " [error]"
    end
    print(string.format("|cff59f0dcTacoTip:|r %s: %s%s", label, value, suffix))
end

local function diagRenderSection(section)
    if (type(section) ~= "table") then return end
    print("|cff59f0dc-- " .. tostring(section.title or section.id or "section") .. " --|r")
    local rows = section.rows or {}
    for i = 1, #rows do
        if (type(rows[i]) == "table") then
            diagRenderRow(rows[i])
        end
    end
    local notes = section.notes or {}
    for i = 1, #notes do
        print("|cff59f0dcTacoTip:|r note: " .. tostring(notes[i]))
    end
end

function TT:PrintDiagnostics()
    print("|cff59f0dc===== TacoTip diagnostics (v" .. tostring(addOnVersion) .. ") =====|r")
    local ok, diag = pcall(function() return TT:CollectDiagnostics() end)
    if (not ok or type(diag) ~= "table") then
        local err = tostring(diag)
        print("|cff59f0dcTacoTip:|r verdict: PROBLEMS: diagnostics collection failed -- "
            .. err .. " [error]")
        print("|cff59f0dcTacoTip:|r version: " .. tostring(addOnVersion))
        print("|cff59f0dcTacoTip:|r load OK: " .. (TT.LOAD_OK and "yes"
            or ("NO -- main.lua stopped at stage: " .. tostring(TT.LOAD_STAGE))))
        print("|cff59f0dcTacoTip:|r client family: " .. tostring(CI and CI.family or "?"))
        print("|cff59f0dcTacoTip:|r interface: " .. tostring(CI and CI.interfaceVersion or "?"))
        print("|cff59f0dc================================|r")
        return
    end
    local verdict = diag.verdict or {}
    local verdictStatus = verdict.healthy and "ok" or (verdict.severity or "warn")
    local verdictSuffix = ""
    if (verdictStatus == "warn") then
        verdictSuffix = " [warn]"
    elseif (verdictStatus == "error") then
        verdictSuffix = " [error]"
    end
    print(string.format("|cff59f0dcTacoTip:|r verdict: %s%s",
        tostring(verdict.text or "UNKNOWN"), verdictSuffix))
    local sections = diag.sections or {}
    for i = 1, #sections do
        local okSection, errSection = pcall(diagRenderSection, sections[i])
        if (not okSection) then
            print("|cff59f0dcTacoTip:|r section failed: " .. tostring(errSection) .. " [error]")
        end
    end
    print("|cff59f0dc================================|r")
end

function TT:FormatDiagnosticTraces()
    local lines = {}
    lines[#lines + 1] = "===== TACOTIP DETAILED TRACE & DIAGNOSTICS LOG ====="
    lines[#lines + 1] = "Addon Version: " .. tostring(addOnVersion)
    lines[#lines + 1] = "Client: " ..
        tostring(CI and CI.family or "unknown") ..
        " (Interface: " .. tostring(CI and CI.interfaceVersion or "unknown") .. ")"
    lines[#lines + 1] = "Total Errors Caught: " .. tostring(TT.totalErrorsCaught or 0)
    lines[#lines + 1] = "Pipeline Errors Suppressed: " .. tostring((TT.ev and TT.ev.pipelineErrorsSuppressed) or 0)
    lines[#lines + 1] = ""

    local errLog = TT.errorLog or {}
    lines[#lines + 1] = string.format("--- Captured Errors (%d recorded) ---", #errLog)
    if (#errLog == 0) then
        lines[#lines + 1] = "  (No errors recorded since reload)"
    else
        for i = 1, #errLog do
            local e = errLog[i]
            lines[#lines + 1] = string.format("[%d] Time: %.1fs | Subsystem: %s%s",
                i, tonumber(e.time) or 0, tostring(e.subsystem or "Error"),
                e.context and (" | Context: " .. tostring(e.context)) or "")
            lines[#lines + 1] = "    Message: " .. tostring(e.message or "")
            if (e.stack) then
                lines[#lines + 1] = "    Stack Trace:\n" .. tostring(e.stack)
            end
        end
    end
    lines[#lines + 1] = ""

    local warnLog = TT.warningLog or {}
    lines[#lines + 1] = string.format("--- Captured Warnings (%d recorded) ---", #warnLog)
    if (#warnLog == 0) then
        lines[#lines + 1] = "  (No warnings recorded since reload)"
    else
        for i = 1, #warnLog do
            local w = warnLog[i]
            lines[#lines + 1] = string.format("[%d] Time: %.1fs | Subsystem: %s%s",
                i, tonumber(w.time) or 0, tostring(w.subsystem or "Warning"),
                w.context and (" | Context: " .. tostring(w.context)) or "")
            lines[#lines + 1] = "    Message: " .. tostring(w.message or "")
            if (w.stack) then
                lines[#lines + 1] = "    Trace:\n" .. tostring(w.stack)
            end
        end
    end
    lines[#lines + 1] = ""

    local ev = TT.ev or {}
    lines[#lines + 1] = "--- Event & Pipeline Counters ---"
    lines[#lines + 1] = string.format("  Unit Renders: %s | Unit Resolve Failures: %s (Last cause: %s)",
        tostring(ev.unitRender or 0), tostring(ev.resolveTooltipUnitFailed or 0),
        tostring(ev.resolveTooltipUnitLastCause or "none"))
    lines[#lines + 1] = string.format(
        "  Portrait Teardowns: %s (Destroys: %s, ClearModels: %s, Hidden: %s, Anchors: %s)",
        tostring(ev.portraitHide or 0), tostring(ev.portraitDestroy or 0), tostring(ev.portraitClearModelCalls or 0),
        tostring(ev.portraitModelHidden or 0), tostring(ev.portraitAnchor or 0))
    lines[#lines + 1] = string.format(
        "  Portrait Pipeline: Attempts=%s, Succeeded=%s, SetFailed=%s, Deferred=%s, CanSetFalse=%s, KeyHits=%s, 2DSets=%s",
        tostring(ev.portraitSetAttempts or 0), tostring(ev.portraitSetSucceeded or 0),
        tostring(ev.portraitSetFailed or 0), tostring(ev.portraitSetDeferred or 0),
        tostring(ev.portraitCanSetFalse or 0),
        tostring(ev.portraitKeyHits or 0), tostring(ev.portrait2DSets or 0))
    lines[#lines + 1] = string.format("  Portrait Hooks: OnHideRan=%s, OnHideSkipped=%s, OnClearSkipped=%s",
        tostring(ev.portraitOnHideRan or 0), tostring(ev.portraitOnHideSkipped or 0),
        tostring(ev.portraitOnClearSkipped or 0))
    lines[#lines + 1] = string.format("  GearScore Callbacks: %s (Reentrant: %s, Wrong Unit: %s, Misses: %s)",
        tostring(ev.gsCallback or 0), tostring(ev.gsCallbackReentrant or 0), tostring(ev.gsCallbackWrongUnit or 0),
        tostring(ev.gsCallbackNoUnit or 0))
    if (ev.teardownBy) then
        lines[#lines + 1] = "  Teardown Reasons: " .. diagTeardownText(ev.teardownBy)
    end
    lines[#lines + 1] = ""

    local portraitTrace = getPortraitTraceEntries()
    lines[#lines + 1] = string.format("--- Portrait Lifecycle Trace (%d entries) ---", #portraitTrace)
    if (#portraitTrace == 0) then
        lines[#lines + 1] = "  (No portrait lifecycle events recorded since reload)"
    else
        for i = 1, #portraitTrace do
            local p = portraitTrace[i]
            local uvisText = (p.uVis ~= nil) and tostring(p.uVis) or "-"
            lines[#lines + 1] = string.format(
                "  [#%s %.2fs] %-12s reason=%-18s tt=%s p3=%s p3v=%s uvis=%s p2=%s cur=%s prevKey=%s newKey=%s keep=%s retain=%s out=%s",
                tostring(p.seq or i), tonumber(p.time) or 0, tostring(p.op or "?"),
                tostring(p.reason or "-"), tostring(p.ttShown), tostring(p.p3Shown),
                tostring(p.p3Vis), uvisText, tostring(p.p2Shown),
                tostring(p.curGUID or "nil"), tostring(p.prevKey or "nil"), tostring(p.newKey or "nil"),
                tostring(p.keepModel), tostring(p.retainModel), tostring(p.outcome or "-"))
        end
    end
    lines[#lines + 1] = "================================================="

    return table.concat(lines, "\n")
end

function TT:FormatDiagnosticExport()
    local lines = {}
    lines[#lines + 1] = "```markdown"
    lines[#lines + 1] = "# TacoTip System Diagnostic Report"
    lines[#lines + 1] = string.format("- Addon Version: %s", tostring(addOnVersion))
    lines[#lines + 1] = string.format("- Client Family: %s (Interface: %s)", tostring(CI and CI.family or "unknown"),
        tostring(CI and CI.interfaceVersion or "unknown"))
    lines[#lines + 1] = string.format("- Load Status: %s (Stage: %s)", TT.LOAD_OK and "OK" or "FAILED",
        tostring(TT.LOAD_STAGE or "complete"))
    lines[#lines + 1] = string.format("- Total Errors Caught: %d", tonumber(TT.totalErrorsCaught) or 0)
    lines[#lines + 1] = string.format("- Pipeline Suppressed: %d",
        tonumber(TT.ev and TT.ev.pipelineErrorsSuppressed) or 0)
    lines[#lines + 1] = ""

    local ok, diag = pcall(TT.CollectDiagnostics, TT)
    if (ok and type(diag) == "table") then
        local verdict = diag.verdict or {}
        lines[#lines + 1] = string.format("## System Health: %s", tostring(verdict.text or "UNKNOWN"))
        lines[#lines + 1] = ""
        for _, sec in ipairs(diag.sections or {}) do
            if (type(sec) == "table") then
                lines[#lines + 1] = string.format("### %s", tostring(sec.title or sec.id or "Section"))
                for _, r in ipairs(sec.rows or {}) do
                    if (type(r) == "table") then
                        lines[#lines + 1] = string.format("- **%s**: %s", tostring(r.label or ""),
                            tostring(r.value or ""))
                    end
                end
                lines[#lines + 1] = ""
            end
        end
    end

    local errLog = TT.errorLog or {}
    if (#errLog > 0) then
        lines[#lines + 1] = string.format("## Captured Error Traces (%d)", #errLog)
        for i = 1, #errLog do
            local e = errLog[i]
            lines[#lines + 1] = string.format("[%d] (%.1fs) [%s] %s%s",
                i, tonumber(e.time) or 0, tostring(e.subsystem or "Error"),
                tostring(e.message or ""),
                e.context and (" (" .. tostring(e.context) .. ")") or "")
            if (e.stack) then
                lines[#lines + 1] = tostring(e.stack)
            end
        end
        lines[#lines + 1] = ""
    end

    local warnLog = TT.warningLog or {}
    if (#warnLog > 0) then
        lines[#lines + 1] = string.format("## Captured Warning Traces (%d)", #warnLog)
        for i = 1, #warnLog do
            local w = warnLog[i]
            lines[#lines + 1] = string.format("[%d] (%.1fs) [%s] %s%s",
                i, tonumber(w.time) or 0, tostring(w.subsystem or "Warning"),
                tostring(w.message or ""),
                w.context and (" (" .. tostring(w.context) .. ")") or "")
            if (w.stack) then
                lines[#lines + 1] = tostring(w.stack)
            end
        end
        lines[#lines + 1] = ""
    end

    local portraitTrace = getPortraitTraceEntries()
    if (#portraitTrace > 0) then
        lines[#lines + 1] = string.format("## Portrait Lifecycle Trace (%d)", #portraitTrace)
        for i = 1, #portraitTrace do
            local p = portraitTrace[i]
            lines[#lines + 1] = string.format(
                "- [#%s %.2fs] `%s` (%s) ttShown=%s p3Shown=%s cur=%s prevKey=%s newKey=%s keep=%s retain=%s out=%s",
                tostring(p.seq or i), tonumber(p.time) or 0, tostring(p.op or "?"),
                tostring(p.reason or "-"), tostring(p.ttShown), tostring(p.p3Shown),
                tostring(p.curGUID or "nil"), tostring(p.prevKey or "nil"), tostring(p.newKey or "nil"),
                tostring(p.keepModel), tostring(p.retainModel), tostring(p.outcome or "-"))
        end
        lines[#lines + 1] = ""
    end

    lines[#lines + 1] = "```"
    return table.concat(lines, "\n")
end
