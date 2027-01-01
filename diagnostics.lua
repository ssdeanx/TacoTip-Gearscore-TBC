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

local addOnName = ... ---@type string
local TT = _G[addOnName] --[[@as TacoTipNamespace]]
if (type(TT) ~= "table") then
    return
end

-- Re-derived rather than handed over: these are stable client globals or a
-- library lookup that is already loaded by the time this file runs.
local CI = LibStub and LibStub("LibForeverInspector", true) or nil ---@type LibForeverInspector?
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
---@param v TacoTipValue?
---@secret-guard v is-secret
---@return boolean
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
-- Reports what the counters mean and how to read them.
--
-- COLLECT vs RENDER. TT:CollectDiagnostics() builds a plain table and never
-- prints or mutates add-on state; TT:PrintDiagnostics() renders that table and
-- does nothing else. The split is what makes the report testable: the harness
-- asserts the table, not chat text.
--
-- A row is { label = string, value = string, status = "ok"|"info"|"warn"|"error" }.
-- Section ids are stable. The order is fixed by DIAG_SECTION_BUILDERS below,
-- which pairs each id with its collector -- one list, so an inserted section
-- cannot silently mislabel the failures of every section after it.
local DIAG_STATUS = { ok = true, info = true, warn = true, error = true }
local DIAG_MAX_ERROR_ROWS = 10
local DIAG_MAX_PROBLEM_ROWS = 12
local DIAG_ZERO_RENDER_WARN_SECONDS = 120
-- Bumped whenever the shape of the report changes (sections, row semantics,
-- export format). A pasted report carries it, so a report from an older build
-- is never parsed with this build's assumptions.
local DIAG_FORMAT_VERSION = 4

---@param value TacoTipValue?
---@return string
local function diagValue(value)
    if (value == nil) then return "unknown" end
    return tostring(value)
end

---@param id string
---@param title string
---@return TacoTipDiagSection
local function diagSection(id, title)
    return { id = tostring(id), title = tostring(title), rows = {}, notes = {} }
end

---@param section TacoTipDiagSection?
---@param label string
---@param value TacoTipValue?
---@param status string?
local function diagRow(section, label, value, status)
    if (not section or type(section.rows) ~= "table") then return end
    if (not status or not DIAG_STATUS[status]) then status = "info" end
    section.rows[#section.rows + 1] = {
        label = tostring(label),
        value = diagValue(value),
        status = status,
    }
end

---@return number, string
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

---@param count number?
---@param total number?
---@return string?
local function diagRate(count, total)
    count = tonumber(count) or 0
    total = tonumber(total) or 0
    if (total <= 0) then return nil end
    return string.format("%.1f%% (%d of %d)", (count / total) * 100, count, total)
end

-- The only map-derived list in the report. Never render from pairs(): sort by
-- count descending, then key ascending, so two reports of the same state match.
---@param teardownBy table<string, number>?
---@return { reason: string, count: number }[]
local function diagSortTeardowns(teardownBy)
    local list = {}
    if (type(teardownBy) ~= "table") then return list end
    for reason, count in pairs(teardownBy) do
        list[#list + 1] = { reason = tostring(reason), count = tonumber(count) or 0 }
    end
    ---@param a { reason: string, count: number }
    ---@param b { reason: string, count: number }
    ---@return boolean
    table.sort(list, function(a, b)
        if (a.count ~= b.count) then return a.count > b.count end
        return a.reason < b.reason
    end)
    return list
end

---@param teardownBy table<string, number>?
---@return string
local function diagTeardownText(teardownBy)
    local list = diagSortTeardowns(teardownBy)
    if (#list == 0) then return "none" end
    local parts = {}
    for i = 1, #list do
        parts[#parts + 1] = string.format("%s=%d", list[i].reason, list[i].count)
    end
    return table.concat(parts, ", ")
end

---@return TacoTipDiagSection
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

---@return { severity: string, text: string }[]
local function collectProblems()
    local problems = {}
    ---@param severity string
    ---@param text TacoTipValue?
    local function add(severity, text)
        problems[#problems + 1] = { severity = severity, text = tostring(text) }
    end

    if (not TT.LOAD_OK) then
        add("error", "main.lua did not finish loading (stage: " .. tostring(TT.LOAD_STAGE) .. ")")
    end

    if (not CI) then
        add("error", "LibForeverInspector is not available")
    else
        local projectId = rawget(_G, "WOW_PROJECT_ID") --[[@as integer?]]
        local iv = CI.interfaceVersion or 0
        if (CI.IsRetail and CI:IsRetail() and CI.IsForever and CI:IsForever()) then
            add("error", "client detected as BOTH Retail and WoW Forever (interface "
                .. tostring(iv) .. ", project " .. tostring(projectId) .. ")")
        elseif (CI.IsUnknown and CI:IsUnknown()) then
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
        ---@type boolean, table[]?
        local ok, choices = pcall(function() return TT:GetTooltipBorderChoices() --[[@as table[]?]] end)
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
            resolveFailed, tostring((TT.ev and TT.ev.resolveTooltipUnitLastCause) or "unknown")))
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
            local overflowDrops = tonumber(st.queueOverflowDrops) or 0
            if (overflowDrops > 0) then
                add("warn", string.format(
                    "Inspect queue dropped %d request(s) on overflow (cap 25; oldest queued request is dropped)",
                    overflowDrops))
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

    if (type(TT.SyncDB) == "table" and type(TT.SyncDB.GetDiagnostics) == "function") then
        local okSD, sd = pcall(TT.SyncDB.GetDiagnostics)
        if (okSD and type(sd) == "table") then
            local c = (type(sd.counters) == "table") and sd.counters or {}
            local errCnt = tonumber(sd.errorCount) or 0
            if (errCnt > 0) then
                add("error", string.format("SyncDB recorded %d error(s) (last: '%s')",
                    errCnt, tostring(sd.lastError or "unknown")))
            end
            if (sd.active and not sd.prefixRegistered) then
                add("warn", "SyncDB is active but addon prefix 'TACO_GS_SYNC' is not registered")
            end
            if (sd.unknownRanksPacked or sd.unknownGearPacked) then
                add("warn", "SyncDB preserved an unrecognized future packed SavedVariables payload")
            end
            if ((tonumber(c.unpackDecodeErrors) or 0) > 0) then
                add("warn", string.format("SyncDB skipped %d malformed row(s) during UnpackOnLoad",
                    tonumber(c.unpackDecodeErrors) or 0))
            end
            if ((tonumber(c.sendFailed) or 0) > 0 or (tonumber(c.queueEvicted) or 0) > 0
                    or (tonumber(c.gearChunkDroppedQueueFull) or 0) > 0) then
                add("warn", string.format(
                    "SyncDB transport drops: sendFailed=%d, queueEvicted=%d, gearChunkDropped=%d",
                    tonumber(c.sendFailed) or 0, tonumber(c.queueEvicted) or 0,
                    tonumber(c.gearChunkDroppedQueueFull) or 0))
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
    local portraitRestricted = tonumber(TT.ev and TT.ev.portraitSetFailedRestricted) or 0
    if (portraitRestricted > 0) then
        add("info", string.format(
            "Portrait model restricted %d time(s) on identity-protected PvP/world units (expected)",
            portraitRestricted))
    end
    local canSetBlocked = tonumber(TT.ev and TT.ev.portraitCanSetFalse) or 0
    if (canSetBlocked > 0) then
        add("warn", string.format(
            "Portrait CanSetUnit refused %d time(s) (old mesh cleared rather than retained)",
            canSetBlocked))
    end
    if (type(GameTooltip) == "table") then
        local okShow, ttShown = pcall(function() return GameTooltip.IsShown and GameTooltip:IsShown() == true end)
        local isShown = (okShow and ttShown == true)
        local p3 = rawget(GameTooltip, "TacoTipPortrait3D") --[[@as table?]]
        if (type(p3) ~= "table") then p3 = nil end
        local p2 = rawget(GameTooltip, "TacoTipPortrait") --[[@as Texture?]]
        if (type(p2) ~= "table") then p2 = nil end
        local p3Shown = false
        if (p3 and p3.IsShown) then
            local ok3, v3 = pcall(p3.IsShown, p3)
            p3Shown = (ok3 and not isSecretValue(v3) and v3 == true) and true or false
        end
        local p2Shown = false
        if (p2 and p2.IsShown) then
            local ok2, v2 = pcall(p2.IsShown, p2)
            p2Shown = (ok2 and not isSecretValue(v2) and v2 == true) and true or false
        end
        if ((p3Shown or p2Shown) and not isShown) then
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
    local refusedTally = (TT.ev and TT.ev.secretRefused) --[[@as table<string, integer>?]]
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

---@param problems { severity: string, text: string }[]
---@return table
local function buildVerdict(problems)
    local count = 0
    local highest = "warn"
    local firstText = nil
    for i = 1, #problems do
        local p = problems[i] --[[@as table?]]
        if (type(p) == "table" and p.severity ~= "info") then
            count = count + 1
            if (not firstText) then
                firstText = tostring(p.text or "unknown")
            end
            if (p.severity == "error") then
                highest = "error"
                firstText = tostring(p.text or "unknown")
                break
            end
        end
    end
    if (count == 0) then
        return { healthy = true, count = 0, severity = "none", text = "HEALTHY -- no problems detected" }
    end
    firstText = firstText or "unknown"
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
    ---@type string?
    local name
    if (type(fnUnitName) == "function") then
        ---@type string?, string?
        local rawN, rawSurname = fnUnitName(activeUnit)
        local cleanN = (type(rawN) == "string" and not isSecretValue(rawN)) and rawN or nil
        if (cleanN and cleanN ~= "") then
            name = cleanN
            local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
            if (type(regFn) == "function") then
                local okReg, regEnabled = pcall(regFn)
                local cleanSurname = (type(rawSurname) == "string" and not isSecretValue(rawSurname)) and rawSurname or nil
                if (okReg and not isSecretValue(regEnabled) and regEnabled == true and cleanSurname and cleanSurname ~= "") then
                    local sep = (_G.Constants and _G.Constants.CharacterNameSeparatorConsts
                        and _G.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR) or " "
                    name = cleanN .. sep .. cleanSurname
                end
            end
        elseif (isSecretValue(rawN)) then
            name = "<secret>"
        end
    end
    if (not name) then name = "?" end
    if (isSecretValue(name)) then name = "<secret>" end
    local guid = "?"
    if (type(fnUnitGUID) == "function") then
        local rawG = fnUnitGUID(activeUnit)
        if (rawG ~= nil) then
            guid = isSecretValue(rawG) and "<secret>" or tostring(rawG)
        end
    end
    local isPlayer = safeUnitIsPlayer(activeUnit)
    local level = "?"
    if (type(fnUnitLevel) == "function") then
        local rawL = fnUnitLevel(activeUnit)
        if (rawL ~= nil) then
            level = isSecretValue(rawL) and "<secret>" or tostring(rawL)
        end
    end
    local class = "?"
    if (type(fnUnitClass) == "function") then
        local rawC = fnUnitClass(activeUnit)
        if (rawC ~= nil) then
            class = isSecretValue(rawC) and "<secret>" or tostring(rawC)
        end
    end
    local race = ""
    if (type(fnUnitRace) == "function") then
        local rawR = fnUnitRace(activeUnit)
        if (rawR ~= nil) then
            race = isSecretValue(rawR) and "<secret>" or tostring(rawR)
        end
    end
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
        local canInspect = false --[[@as TacoTipValue?]]
        if (activeUnit and not isSecretValue(activeUnit)) then
            if (CI and type(CI.CanInspect) == "function") then
                local okCan, rawCan = pcall(CI.CanInspect, CI, activeUnit)
                if (okCan) then canInspect = rawCan end
            elseif (type(fnCanInspect) == "function") then
                local okCan, rawCan = pcall(fnCanInspect, activeUnit)
                if (okCan) then canInspect = rawCan end
            end
        end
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
        local isVisible = false --[[@as TacoTipValue?]]
        if (type(_G.UnitIsVisible) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okVis, vis = pcall(_G.UnitIsVisible, activeUnit)
            if (okVis) then isVisible = vis end
        end
        local isVisibleStr = isSecretValue(isVisible) and "<secret>" or tostring(isVisible)
        local isConnected = false ---@type boolean|TacoTipValue?
        if (type(fnUnitIsConnected) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okConn, conn = pcall(fnUnitIsConnected, activeUnit)
            if (okConn) then isConnected = conn --[[@as boolean?]] end
        end
        local isConnectedStr = isSecretValue(isConnected) and "<secret>" or tostring(isConnected)
        local canAttack = false ---@type boolean|TacoTipValue?
        if (type(fnUnitCanAttack) == "function" and activeUnit and not isSecretValue(activeUnit)) then
            local okAtk, atk = pcall(fnUnitCanAttack, "player", activeUnit)
            if (okAtk) then canAttack = atk --[[@as boolean?]] end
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
            -- Secrecy tested before any boolean test/equality: a secret
            -- boolean raises on both.
            if (okDuel and type(inDuel) == "boolean" and not isSecretValue(inDuel) and inDuel) then
                distStr = "<= 10yd (close/duel range)"
            elseif (okTrade and type(inTrade) == "boolean" and not isSecretValue(inTrade) and inTrade) then
                distStr = "<= 11yd (trade range)"
            elseif (okInspect and type(inInspect) == "boolean" and not isSecretValue(inInspect) and inInspect) then
                distStr = "<= 28yd (inspect range)"
            elseif (okInspect and type(inInspect) == "boolean" and not isSecretValue(inInspect) and inInspect == false) then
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
            ---@type boolean, number|string?, number?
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
                    ---@type boolean, number?, number?
                    local okScore, score, itemLevel = pcall(GearScore.GetScore, GearScore, guid, false)
                    if (okScore) then
                        gs, ilvl, scoreReady = score or 0, itemLevel or 0, true
                    end
                end
                local spec = (CI.GetLocalizedSpecName and CI:GetLocalizedSpecName(guid)) or nil
                if (not spec and CI.GetSpecialization) then
                    local specIndex = CI:GetSpecialization(guid)
                    ---@type string?, string?
                    local _, classToken
                    if (type(fnUnitClass) == "function") then
                        _, classToken = fnUnitClass(activeUnit) --[[@as string?, string?]]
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
        local ownerUnit = nil
        if (type(owner) == "table" and not TT.isSecretValue(owner)) then
            local okForb, isForb = false, false
            if (type(owner.IsForbidden) == "function") then
                okForb, isForb = pcall(owner.IsForbidden, owner)
            end
            if (not okForb or isForb ~= true) then
                ownerUnit = owner.unit or owner.displayedUnit --[[@as string?]]
                if (not ownerUnit and type(owner.GetAttribute) == "function") then
                    ---@type boolean, string?
                    local okAttr, attrUnit = pcall(owner.GetAttribute, owner, "unit")
                    if (okAttr) then ownerUnit = attrUnit end
                end
            end
        end
        if (TT.isSecretValue(ownerUnit)) then ownerUnit = nil end
        if (not ownerUnit) then
            -- A report is usually taken with no tooltip on screen, so "no owner"
            -- is the normal case and says nothing about the row. Reporting the
            -- player's own zone next to owner=none used to read as a failure.
            diagRow(s, "zone row", "no unit tooltip shown at report time (row not evaluated)", "info")
        else
            local eligible = isZoneRowEligibleUnit(ownerUnit)
            local zoneName = getUnitZoneName(ownerUnit)
            if (not zoneName and ownerUnit == "target" and type(IsInGroup) == "function" and IsInGroup()) then
                local isRaid = (type(IsInRaid) == "function" and IsInRaid())
                local prefix = isRaid and "raid" or "party"
                local count = isRaid and 40 or 4
                for i = 1, count do
                    local tok = prefix .. i
                    if (TT.safeUnitIsUnit and TT.safeUnitIsUnit(tok, "target")) then
                        zoneName = getUnitZoneName(tok)
                        if (zoneName) then break end
                    end
                end
            end
            -- Warn only for the case that is actually a defect: an owner that
            -- SHOULD carry the row produced no zone. A hover the row does not
            -- cover (nameplate, focus, pet, target-of-target, NPC) is by design.
            local rowLevel = "info"
            if (eligible and not zoneName) then
                rowLevel = "warn"
            elseif (eligible and zoneName) then
                rowLevel = "ok"
            end
            diagRow(s, "zone row", string.format("owner unit=%s | eligible=%s | zone=%s",
                    tostring(ownerUnit), tostring(eligible), tostring(zoneName or "none")), rowLevel)
        end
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
    local restrictedRecovered = tonumber(ev.unitRestrictedRecovered) or 0
    local restrictedFailed = tonumber(ev.unitRestricted) or 0
    diagRow(s, "unit resolves", string.format("renders=%s, failed=%s, gs-callback-misses=%s (last fail cause: %s)",
        tostring(renders), tostring(failed), tostring(misses),
        tostring(ev.resolveTooltipUnitLastCause or "none")), failed > 0 and "warn" or "info")
    -- Identity-restricted hovers are the client's decision, not a failure: on
    -- Forever, UnitTokenFromGUID withholds the token for anything outside the
    -- player/party/raid on an addon-restricted map, so an enemy in a battleground
    -- cannot be resolved from the tooltip's own data. Reported separately so the
    -- failure rate above stays meaningful.
    if (restrictedRecovered + restrictedFailed) > 0 then
        diagRow(s, "identity-restricted units", string.format(
            "recovered=%s, unresolved=%s (client withheld unit identity in a restricted map)",
            tostring(restrictedRecovered), tostring(restrictedFailed)), "info")
    end
    -- The rate is resolved/renders: unitRender counts callbacks that actually
    -- resolved a unit, unitUnresolved counts the ones that did not (whatever
    -- the cause -- restricted identity, hidden tooltip, unresolved guid), so
    -- renders is their sum and nothing unresolved is read as resolved. The
    -- failure and restricted counters below are subsets that explain WHY.
    local unresolved = tonumber(ev.unitUnresolved) or 0
    local unitCallbacks = renders + unresolved
    local resolutionRate = diagRate(renders, unitCallbacks)
    if (resolutionRate) then
        diagRow(s, "unit resolution rate", resolutionRate, unresolved > 0 and "warn" or "ok")
    end
    -- What was available at the moment each unresolved render failed. Without
    -- this, a 0.5% failure rate in a normal-play log names a cause code and
    -- nothing else, and the fix becomes a guess.
    local samples = TT.unresolvedSamples
    if (type(samples) == "table" and #samples > 0 and TT.unresolvedSampleCount) then
        local ordered = {}
        for i = 1, #samples do
            if (type(samples[i]) == "table") then ordered[#ordered + 1] = samples[i] end
        end
        ---@param a { seq?: integer }
        ---@param b { seq?: integer }
        ---@return boolean
        table.sort(ordered, function(a, b) return (a.seq or 0) < (b.seq or 0) end)
        local start = math.max(1, #ordered - 1)
        for i = start, #ordered do
            local e = ordered[i]
            diagRow(s, "unresolved sample #" .. tostring(e.seq), string.format(
                "cause=%s lines=%s owner=%s focus=%s mouseover=%s moGUID=%s fromGUID=%s getUnit=%s",
                tostring(e.cause), tostring(e.lines), tostring(e.owner or "none"),
                tostring(e.focus), tostring(e.mouseover), tostring(e.mouseoverGUID),
                tostring(e.tokenFromGUID), tostring(e.getUnitType)), "info")
        end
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
    -- A restricted unit has no GUID to key the mesh on and, when the client also
    -- withholds the name, no identity at all. No model is the intended outcome;
    -- this line exists so a report explains the missing portrait instead of
    -- leaving it to look like a failure.
    local portraitNoIdentity = tonumber(ev.portraitNoIdentity) or 0
    if (portraitNoIdentity > 0) then
        diagRow(s, "portrait suppressed", string.format(
            "%d render(s) had no readable identity to key the model on", portraitNoIdentity), "info")
    end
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
        ttShown = (okShown and ttShown == true) or false
        local p3 = rawget(GameTooltip, "TacoTipPortrait3D") --[[@as table?]]
        if (type(p3) ~= "table") then p3 = nil end
        local p2 = rawget(GameTooltip, "TacoTipPortrait") --[[@as Texture?]]
        if (type(p2) ~= "table") then p2 = nil end
        local p3Shown = false
        if (p3 and p3.IsShown) then
            local ok3, v3 = pcall(p3.IsShown, p3)
            p3Shown = (ok3 and not isSecretValue(v3) and v3 == true) and true or false
        end
        local p2Shown = false
        if (p2 and p2.IsShown) then
            local ok2, v2 = pcall(p2.IsShown, p2)
            p2Shown = (ok2 and not isSecretValue(v2) and v2 == true) and true or false
        end
        local p3Pts = "?"
        if (p3 and p3.GetNumPoints) then
            local okPts, ptsVal = pcall(p3.GetNumPoints, p3)
            if (okPts and not isSecretValue(ptsVal)) then
                p3Pts = tostring(ptsVal)
            end
        end
        local p3Alpha = "?"
        if (p3 and p3.GetAlpha) then
            local okA, rawA = pcall(p3.GetAlpha, p3)
            if (okA and type(rawA) == "number" and not isSecretValue(rawA)) then
                p3Alpha = string.format("%.2f", rawA)
            elseif (okA and isSecretValue(rawA)) then
                p3Alpha = "<secret>"
            end
        end
        local gState = rawget(GameTooltip, "_tacoTipState") --[[@as tacoTipTooltipState?]]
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
        -- A per-minute rate and the frame that drove the last render, so an
        -- implausibly high count is attributable instead of mysterious.
        local rateText = ""
        local uptimeSec = diagUptime()
        if (type(uptimeSec) == "number" and uptimeSec >= 60 and itemHooks > 0) then
            rateText = string.format(", rate=%.1f/min", itemHooks / (uptimeSec / 60))
        end
        diagRow(s, "item tooltip hooks", string.format(
                "renders=%s%s, last owner=%s, unreadable payload=%s, no payload=%s, secret link=%s, no link=%s",
                tostring(itemHooks), rateText, tostring(ev.itemHookOwner or "?"),
                tostring(unreadablePayload),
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
    local refusedTally = ev.secretRefused --[[@as table<string, number>?]]
    if (type(refusedTally) == "table") then
        local list = {}
        for key, count in pairs(refusedTally) do
            ---@cast key string
            ---@cast count number
            list[#list + 1] = { key = tostring(key), count = tonumber(count) or 0 }
        end
        ---@param a { key: string, count: number }
        ---@param b { key: string, count: number }
        ---@return boolean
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
    local lastItem = ev.lastItem --[[@as table?]]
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
    diagRow(s, "hover preemptions of scan inspects", st.hoverPreemptedScan or 0, "info")
    diagRow(s, "retry-displaced requeues", st.retryDisplacedRequeued or 0, "info")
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
    -- ticks/guarded/with_plates separate "the ambient scan never ran" from
    -- "it ran and had nothing to enqueue", which the enqueued counter alone
    -- cannot do.
    diagRow(s, "proximity scan", string.format(
        "enqueued=%s, fallback=%s, skipped_dist=%s, errors=%s | ticks=%s, guarded=%s, with_plates=%s",
        tostring(st.scanEnqueued or 0), tostring(st.scanFallback or 0),
        tostring(st.scanSkippedDistance or 0), tostring(st.scanErrors or 0),
        tostring(st.scanTicks or 0),
        tostring(st.scanGuarded or 0), tostring(st.scanTicksWithPlates or 0)), "info")
    if ((tonumber(st.tickErrors) or 0) > 0) then
        diagRow(s, "queue tick errors", string.format("%s (last: '%s')",
            tostring(st.tickErrors), tostring(st.lastTickError or "unknown")), "warn")
    end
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
        if (type(InspectFrame.unit) ~= "nil") then
            if (isSecretValue(InspectFrame.unit)) then
                inspected = "<secret>"
            else
                inspected = (type(InspectFrame.unit) == "string") and InspectFrame.unit or "set"
            end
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
            local entry = log[i] --[[@as table?]]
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
            local entry = wlog[i] --[[@as table?]]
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


-- ============================================================================
-- PHASE 1 — information completeness.
--
-- These collectors are pure reads: no client call that mutates state, no
-- allocation on the tooltip path, nothing cached. They answer the four
-- questions a report has to answer before anyone can act on it:
--   * what is this client capable of?        (capabilities)
--   * what else is installed and talking?    (integrations)
--   * how is this character actually set up? (configuration)
--   * is the saved data intact?              (saved-variables, self-checks)
-- ============================================================================

-- One session identifier, stable for the life of this load. Deliberately not
-- persisted: writing a counter into TacoTipConfig would change a shipped
-- saved-variable shape for a cosmetic field.
local diagSessionId = nil
---@return string
local function diagEnsureSessionId()
    if (diagSessionId) then return diagSessionId end
    local now = (type(GetServerTime) == "function") and GetServerTime() or 0
    local up = (type(GetTime) == "function") and GetTime() or 0
    diagSessionId = string.format("%08X-%04X",
        math.floor(tonumber(now) or 0) % 4294967296,
        math.floor((tonumber(up) or 0) * 1000) % 65536)
    return diagSessionId
end

---@param value TacoTipValue?
---@return string?
local function diagPlainString(value)
    if (isSecretValue(value) or type(value) ~= "string" or value == "") then
        return nil
    end
    return value
end

---@return TacoTipDiagSection
local function collectSessionSection()
    local s = diagSection("session", "session & identity")
    diagRow(s, "session id", diagEnsureSessionId(), "info")
    local elapsed, uptimeText = diagUptime()
    diagRow(s, "session started", (elapsed and elapsed > 0)
        and ("uptime " .. uptimeText) or "unknown", "info")

    local name, realm
    if (type(TT.GetFullUnitName) == "function") then
        name = diagPlainString(TT.GetFullUnitName("player"))
    end
    local isRegional = false
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if (type(regFn) == "function") then
        local okReg, regVal = pcall(regFn)
        isRegional = okReg and regVal == true
    end
    if (type(UnitName) == "function") then
        local okN, n, r = pcall(UnitName, "player")
        if (okN) then
            if (not name) then name = diagPlainString(n) end
            if (not isRegional) then realm = diagPlainString(r) end
        end
    end
    if (not realm and type(GetRealmName) == "function") then
        local okR, r = pcall(GetRealmName)
        if (okR) then realm = diagPlainString(r) end
    end
    TT.diagIdentity = { name = name, realm = realm }
    diagRow(s, "character", name and ((realm and realm ~= "") and (name .. "-" .. realm) or name) or "unknown", "info")

    local build
    if (type(GetBuildInfo) == "function") then
        local okB, version, buildNo, buildDate, toc = pcall(GetBuildInfo)
        if (okB) then
            build = string.format("%s build %s (%s), toc %s",
                tostring(version), tostring(buildNo), tostring(buildDate), tostring(toc))
        end
    end
    diagRow(s, "client build", build or "unknown", "info")
    local loc = (type(GetLocale) == "function") and select(1, GetLocale()) or nil
    diagRow(s, "client locale", tostring(loc or "?"), "info")
    diagRow(s, "report format", "v" .. tostring(DIAG_FORMAT_VERSION)
        .. " (markdown + json export)", "info")
    return s
end

-- Every client API whose PRESENCE changes what the addon can do. A missing one
-- on a report explains a whole class of "it does nothing here" without asking
-- the user anything.
local DIAG_CAPABILITIES = {
    "C_Map.GetBestMapForUnit",
    "C_Map.GetMapInfo",
    "TooltipDataProcessor.AddTooltipPostCall",
    "Enum.TooltipDataType.Unit",
    "C_RestrictedActions.IsAddOnRestrictionActive",
    "Enum.AddOnRestrictionType.Chat",
    "C_Secrets.CanCompareUnitTokens",
    "C_Traits.GetGroupDisplayInfoByTreeID",
    "C_Traits.GetGroupCurrencyInfo",
    "C_SpecializationInfo.GetSpecializationInfo",
    "C_SpecializationInfo.GetTalentInfo",
    "C_Item.GetItemInfo",
    "C_Item.RequestLoadItemDataByID",
    "C_Item.GetItemNumSockets",
    "C_AddOns.GetAddOnMetadata",
    "C_AddOns.IsAddOnLoaded",
    "C_ChatInfo.SendAddonMessage",
    "GameTooltip.FadeOut",
    "GetMouseFoci",
    -- Item stats are namespaced on the mainline family (Forever and live:
    -- ItemDocumentation.lua, Namespace = "C_Item") and a bare global on older
    -- classic branches; probe both so a present API is never reported absent.
    "C_Item.GetItemStats",
    "GetItemStats",
    "canaccesstable",
    "issecretvalue",
    "canaccessvalue",
    "RegionalUniqueNamesEnabled",
    "C_Traits.HasValidInspectData",
    "GetNumSpecGroups",
    "UnitTokenFromGUID",
    "debugprofilestop",
}

---@param path string
---@return TacoTipValue?
local function diagResolvePath(path)
    local node = _G ---@type TacoTipValue?
    for part in string.gmatch(path, "[^%.]+") do
        if (node == nil or (type(node) ~= "table" and type(node) ~= "userdata")) then
            return nil
        end
        node = (node --[[@as table]])[part] --[[@as TacoTipValue?]]
        if (node == nil or node == false) then return nil end
    end
    return node
end

-- Alternative spellings of ONE capability: any one present means the client
-- has it. Item stats moved into C_Item on the mainline family and stayed a
-- bare global on older classic branches, so probing each independently would
-- report the other spelling missing on every client.
local DIAG_CAPABILITY_ALTERNATIVES = {
    { "C_Item.GetItemStats", "GetItemStats" },
}

---@return TacoTipDiagSection
local function collectCapabilitySection()
    local s = diagSection("capabilities", "client capabilities")
    local folded = {}
    for _, group in ipairs(DIAG_CAPABILITY_ALTERNATIVES) do
        for _, name in ipairs(group) do folded[name] = group end
    end
    local missing = {}
    local seen = {}
    local checked, absent = 0, 0
    for i = 1, #DIAG_CAPABILITIES do
        local name = DIAG_CAPABILITIES[i]
        local group = folded[name]
        if (group) then
            if (not seen[group]) then
                seen[group] = true
                checked = checked + 1
                local anyPresent = false
                for j = 1, #group do
                    if (diagResolvePath(group[j]) ~= nil) then
                        anyPresent = true
                    end
                end
                if (not anyPresent) then
                    absent = absent + 1
                    missing[#missing + 1] = table.concat(group, " or ")
                end
            end
        else
            checked = checked + 1
            if (diagResolvePath(name) == nil) then
                absent = absent + 1
                missing[#missing + 1] = name
            end
        end
    end
    diagRow(s, "apis probed", string.format("%d present, %d absent (of %d)",
        checked - absent, absent, checked), absent > 0 and "info" or "ok")
    diagRow(s, "absent apis", absent > 0 and table.concat(missing, ", ") or "none",
        absent > 0 and "warn" or "ok")
    return s
end

---@param addon string
---@return string
local function diagAddonVersion(addon)
    local fn = (_G.C_AddOns and type(_G.C_AddOns.GetAddOnMetadata) == "function")
        and _G.C_AddOns.GetAddOnMetadata or _G.GetAddOnMetadata
    if (type(fn) ~= "function") then return "?" end
    local ok, v = pcall(fn, addon, "Version")
    return (ok and diagPlainString(v)) or "?"
end

---@param addon string
---@return boolean?
local function diagAddonLoaded(addon)
    local fn = (_G.C_AddOns and type(_G.C_AddOns.IsAddOnLoaded) == "function")
        and _G.C_AddOns.IsAddOnLoaded or _G.IsAddOnLoaded
    if (type(fn) ~= "function") then return nil end
    local ok, loaded = pcall(fn, addon)
    if (not ok) then return nil end
    return loaded == true
end

---@return TacoTipDiagSection
local function collectIntegrationSection()
    local s = diagSection("integrations", "integrations & libraries")
    local role = "absent"
    if (type(_G.TT_PAWN) == "table") then
        role = "loaded v" .. diagAddonVersion("Pawn")
    elseif (diagAddonLoaded("Pawn") == true) then
        role = "loaded (no API table)"
    end
    diagRow(s, "Pawn", role, (type(_G.TT_PAWN) == "table") and "ok" or "info")

    local extrasLoaded = diagAddonLoaded("TacoTip_Extras")
    local extrasReport = type(_G.TacoTipExtrasGetDiagnosticsReport) == "function"
    diagRow(s, "TacoTip Extras", extrasLoaded == nil and "unknown"
        or (extrasLoaded and ("loaded v" .. diagAddonVersion("TacoTip_Extras")
            .. (extrasReport and ", report api" or ", NO report api"))
            or "not loaded"),
        extrasLoaded == nil and "info" or ((extrasLoaded and extrasReport) and "ok" or "info"))

    local fojji = diagAddonLoaded("FojjiCore")
    diagRow(s, "FojjiCore row block", fojji == nil and "unknown"
        or (fojji and "installed (BiS option switched off at source)" or "not installed"),
        "info")
    local bbf = diagAddonLoaded("BetterBlizzFrames")
    diagRow(s, "BetterBlizzFrames", bbf == nil and "unknown"
        or (bbf and "installed" or "not installed"), "info")
    diagRow(s, "BBF suppression", tostring((TT.ev or {}).bbfTooltipsSuppressed or "not triggered"), "info")

    local libs = {}
    ---@param name string
    local function addLib(name)
        local present = false
        if (type(LibStub) == "table" and type(LibStub.GetLibrary) == "function") then
            local ok, lib = pcall(LibStub.GetLibrary, LibStub, name, true)
            present = (ok and type(lib) == "table")
        end
        libs[#libs + 1] = name .. (present and "=present" or "=absent")
    end
    addLib("LibForeverInspector")
    addLib("LibDetours-1.0")
    addLib("CallbackHandler-1.0")
    addLib("LibDataBroker-1.1")
    addLib("LibDBIcon-1.0")
    addLib("LibSharedMedia-3.0")
    diagRow(s, "LibStub libraries", table.concat(libs, ", "), "info")
    diagRow(s, "inspector", string.format("family=%s, interface=%s",
        tostring(CI and CI.family or "?"), tostring(CI and CI.interfaceVersion or "?")), "info")
    return s
end

-- The effective configuration, grouped, deterministic, and truncated: a report
-- that cannot reproduce the player's rendering is not actionable.
local CONFIG_LAYOUT_KEYS = {
    "tip_style", "tooltip_scale", "tooltip_font", "tooltip_font_size",
    "tooltip_max_width", "tooltip_delay", "class_icon_size",
}
local CONFIG_BORDER_KEYS = {
    "tooltip_border_texture", "tooltip_border_alpha", "tooltip_border_edge_size",
    "tooltip_border_inset", "tooltip_border_use_class", "tooltip_border_item_quality",
    "tooltip_border_color_r", "tooltip_border_color_g", "tooltip_border_color_b",
}
local CONFIG_BACKGROUND_KEYS = {
    "tooltip_background_texture", "tooltip_background_alpha",
    "tooltip_background_tile_size", "tooltip_background_use_class",
    "tooltip_background_color_r", "tooltip_background_color_g",
    "tooltip_background_color_b",
}
local CONFIG_PORTRAIT_KEYS = {
    "tooltip_portrait", "tooltip_portrait_3d", "tooltip_portrait_scale",
    "tooltip_portrait_zoom", "tooltip_portrait_invert_side",
}
local CONFIG_BEHAVIOR_KEYS = {
    "hide_in_combat", "combat_modifier", "instant_fade",
    "anchor_mouse", "anchor_mouse_spells", "anchor_mouse_world",
    "custom_anchor", "show_power_bar", "show_hp_bar", "show_separators",
    "shaman_blue", "show_gs_player", "show_gs_character", "show_gs_items",
    "show_ilvl_inline", "show_talents", "show_avg_ilvl", "show_guild_name",
    "show_guild_rank", "show_realm", "show_titles", "show_achievement_points",
    "show_pawn_player", "show_team", "show_pvp_icon", "show_role_icon",
    "show_class_icon", "show_item_level", "color_class", "minimap",
}

---@param key string
---@return string?
local function diagConfigPart(key)
    local cfg = _G.TacoTipConfig
    if (type(cfg) ~= "table") then return nil end
    local value = cfg[key] --[[@as TacoTipValue?]]
    if (value == nil) then return key .. "=nil" end
    local kind = type(value)
    if (kind == "string") then
        if (value == "") then return key .. "=''" end
        -- Texture/font paths: keep only the basename, the report stays readable
        -- and a localized client still identifies the face.
        local base = value:match("([^\\/]+)$") or value
        return key .. "=" .. base
    elseif (kind == "number") then
        if (value == math.floor(value)) then return key .. "=" .. tostring(value) end
        return string.format("%s=%.3f", key, value)
    elseif (kind == "boolean") then
        return key .. "=" .. tostring(value)
    end
    return key .. "=<" .. kind .. ">"
end

---@param keys string[]
---@return string
local function diagConfigLine(keys)
    local parts = {}
    for i = 1, #keys do
        local part = diagConfigPart(keys[i])
        if (part) then parts[#parts + 1] = part end
    end
    if (#parts == 0) then return "unavailable" end
    return table.concat(parts, " ")
end

---@return TacoTipDiagSection
local function collectConfigurationSection()
    local s = diagSection("configuration", "effective configuration")
    local cfg = _G.TacoTipConfig
    if (type(cfg) ~= "table") then
        diagRow(s, "config", "TacoTipConfig is not a table", "error")
        return s
    end
    diagRow(s, "layout", diagConfigLine(CONFIG_LAYOUT_KEYS), "info")
    diagRow(s, "border", diagConfigLine(CONFIG_BORDER_KEYS), "info")
    diagRow(s, "background", diagConfigLine(CONFIG_BACKGROUND_KEYS), "info")
    diagRow(s, "portrait", diagConfigLine(CONFIG_PORTRAIT_KEYS), "info")
    diagRow(s, "behavior & rows", diagConfigLine(CONFIG_BEHAVIOR_KEYS), "info")
    local customPos = cfg.custom_pos
    if (type(customPos) == "table") then
        diagRow(s, "custom pos", string.format("[%s, rel=%s, x=%s, y=%s] (#%d)",
            tostring(customPos[1]), tostring(customPos[2]),
            tostring(customPos[3]), tostring(customPos[4]), #customPos), "info")
    end
    return s
end

---@param tbl table?
---@return integer|string
local function diagCountKeys(tbl)
    if (type(tbl) ~= "table") then return "absent" end
    local n = 0
    for _ in pairs(tbl --[[@as table<TacoTipValue, TacoTipValue>]]) do
        n = n + 1
    end
    return n
end

local function collectSavedVariablesSection()
    local s = diagSection("saved-variables", "saved variables")
    local cfg = _G.TacoTipConfig
    if (type(cfg) ~= "table") then
        diagRow(s, "TacoTipConfig", "not a table -- settings will not persist", "error")
        return s
    end
    diagRow(s, "TacoTipConfig", string.format("%s top-level keys, conf_version=%s",
        tostring(diagCountKeys(cfg)), tostring(cfg.conf_version or "nil")),
        (cfg.conf_version == addOnVersion) and "ok" or "warn")
    -- The cross-reload inspect cache lives in TacoTipConfig.recentCache
    -- (main.lua:SaveRecentInspectEntry / RestoreRecentInspectCache). This row
    -- used to read a `cfg.recent` field that nothing ever writes, so every
    -- report claimed the cache was absent and marked it a warning.
    local recent = cfg.recentCache --[[@as table?]]
    if (type(recent) ~= "table" and type(cfg.recent) == "table") then
        recent = cfg.recent --[[@as table?]] -- legacy shape, read-only fallback
    end
    if (type(recent) == "table") then
        diagRow(s, "inspect cache", tostring(diagCountKeys(recent)) .. " players", "ok")
    else
        -- Absent is only a defect when this session actually completed an
        -- inspect that could have been exported.
        local completed = 0
        if (CI and type(CI.GetInspectStats) == "function") then
            local okSt, st = pcall(CI.GetInspectStats, CI)
            if (okSt and type(st) == "table") then
                completed = tonumber(st.ready) or 0
            end
        end
        diagRow(s, "inspect cache",
            completed > 0
                and ("absent despite " .. tostring(completed) .. " completed inspect(s)")
                or "absent (nothing inspected yet)",
            completed > 0 and "warn" or "info")
    end
    -- Progression history is NOT a top-level array: main.lua keeps it at
    -- TacoTipConfig.progression[<character key>].history (with .snapshots and
    -- .trophies beside it), and the cap is read from progression_history_cap
    -- with a 500 default. Reading cfg.progression_history here reported "absent"
    -- on every report, including sessions that had recorded upgrades.
    local prog = cfg.progression
    if (type(prog) == "table") then
        local records, entries = 0, 0
        for _, rec in pairs(prog --[[@as table<string, table>]]) do
            records = records + 1
            if (type(rec) == "table" and type(rec.history) == "table") then
                entries = entries + #rec.history
            end
        end
        diagRow(s, "progression history", string.format(
            "%s record(s), %s entr(ies), cap %s",
            tostring(records), tostring(entries),
            tostring(tonumber(cfg.progression_history_cap) or 500)), "info")
    else
        diagRow(s, "progression history", "absent (no gear change recorded yet)", "info")
    end
    local extrasDB = _G.TacoTipExtrasDB
    if (type(extrasDB) == "table") then
        ---@param chunks string[]
        ---@return integer
        local function countPackedChunkRows(chunks)
            local total = 0
            for i = 1, #chunks do
                local chunk = chunks[i]
                if (type(chunk) == "string" and chunk ~= "") then
                    local pos = 1
                    local len = #chunk
                    while (pos <= len) do
                        local nl = chunk:find("\n", pos, true)
                        local lineEnd = nl and (nl - 1) or len
                        if (lineEnd >= pos) then
                            total = total + 1
                        end
                        pos = nl and (nl + 1) or (len + 1)
                    end
                end
            end
            return total
        end
        local ranks = 0
        if (type(extrasDB.ranks) == "table") then
            for _, realmTbl in pairs(extrasDB.ranks --[[@as table<string, table>]]) do
                if (type(realmTbl) == "table") then
                    for _ in pairs(realmTbl --[[@as table<string, table>]]) do
                        ranks = ranks + 1
                    end
                end
            end
        elseif (type(extrasDB.ranksPacked) == "table" and type(extrasDB.ranksPacked.realms) == "table") then
            for _, chunks in pairs(extrasDB.ranksPacked.realms --[[@as table<string, string[]>]]) do
                if (type(chunks) == "table") then
                    ranks = ranks + countPackedChunkRows(chunks)
                end
            end
        end
        -- gear is [realmKey][guid] = row, so count the INNER rows -- counting
        -- the outer table reports realm buckets as if they were gear rows.
        local gearRows, gearRealms = 0, 0
        if (type(extrasDB.gear) == "table") then
            for _, realmTbl in pairs(extrasDB.gear --[[@as table<string, table>]]) do
                gearRealms = gearRealms + 1
                if (type(realmTbl) == "table") then
                    for _ in pairs(realmTbl --[[@as table<string, table>]]) do
                        gearRows = gearRows + 1
                    end
                end
            end
        elseif (type(extrasDB.gearPacked) == "table" and type(extrasDB.gearPacked.realms) == "table") then
            for _, chunks in pairs(extrasDB.gearPacked.realms --[[@as table<string, string[]>]]) do
                gearRealms = gearRealms + 1
                if (type(chunks) == "table") then
                    gearRows = gearRows + countPackedChunkRows(chunks)
                end
            end
        end
        diagRow(s, "TacoTipExtrasDB",
            string.format("schema=%s, %d rank rows, %d gear rows across %d realm(s)",
                tostring(extrasDB.schema or "?"), ranks, gearRows, gearRealms), "info")
    end
    if (type(TT.SyncDB) == "table" and type(TT.SyncDB.GetDiagnostics) == "function") then
        local okSD, sd = pcall(TT.SyncDB.GetDiagnostics)
        if (okSD and type(sd) == "table") then
            local modeText = sd.yielded and "yielded to TacoTip_Extras"
                or (sd.active and "active" or "standby")
            diagRow(s, "syncDB",
                string.format("%s (%d rows, %d gear rows, %d+%d packed chunks, %d realm(s), arena=%s)",
                    modeText, tonumber(sd.rows) or 0, tonumber(sd.gearRows) or 0,
                    tonumber(sd.packedChunks) or 0, tonumber(sd.gearPackedChunks) or 0,
                    tonumber(sd.realms) or 0, sd.clientHasArena and "on" or "off"),
                "info")
            local ch = (type(sd.channel) == "table") and sd.channel or {}
            local q = (type(sd.queues) == "table") and sd.queues or {}
            local c = (type(sd.counters) == "table") and sd.counters or {}
            local p = (type(sd.persistence) == "table") and sd.persistence or {}
            diagRow(s, "syncDB transport",
                string.format("prefix=%s, chan=%s(id=%s,rest=%s,fail=%d), q=%d/%d, tok=%d, ok=%d, thr=%d, fail=%d, ev=%d",
                    sd.prefixRegistered and "ok" or "no",
                    tostring(ch.state or "idle"), tostring(ch.id or "nil"),
                    ch.restricted and "yes" or "no", tonumber(ch.failures) or 0,
                    tonumber(q.send) or 0, tonumber(q.deferred) or 0,
                    tonumber(q.tokens) or 0, tonumber(c.sendOk) or 0,
                    (tonumber(c.sendThrottled) or 0) + (tonumber(c.sendLockdown) or 0),
                    tonumber(c.sendFailed) or 0, tonumber(c.queueEvicted) or 0),
                "info")
            diagRow(s, "syncDB ranks",
                string.format("stored=%d, upd=%d, ev=%d, inv=%d, inAcc=%d, inRej=%d, bc=%d, sup=%d, qIn=%d, qAns=%d",
                    tonumber(c.rankStored) or 0, tonumber(c.rankUpToDate) or 0,
                    tonumber(c.rankEvicted) or 0, tonumber(c.rankInvalid) or 0,
                    tonumber(c.rankInboundAccepted) or 0,
                    (tonumber(c.rankInboundRejectedStale) or 0) + (tonumber(c.rankInboundRejectedRealm) or 0)
                        + (tonumber(c.rankInboundInvalid) or 0),
                    tonumber(c.rankBroadcasts) or 0,
                    (tonumber(c.rankHeardSuppressed) or 0) + (tonumber(c.rankBroadcastDeduped) or 0),
                    tonumber(c.queryReceived) or 0, tonumber(c.queryAnswered) or 0),
                "info")
            diagRow(s, "syncDB gear",
                string.format("stored=%d, fill=%d, stale=%d, ev=%d, inv=%d, cap=%d/%d/%d, G=%d/%d/%d, D=%d/%d/%d",
                    tonumber(c.gearStored) or 0, tonumber(c.gearFilled) or 0,
                    tonumber(c.gearStale) or 0, tonumber(c.gearEvicted) or 0,
                    tonumber(c.gearInvalid) or 0,
                    tonumber(c.gearCapturedLocal) or 0, tonumber(c.gearCapturedSelf) or 0,
                    tonumber(c.gearCapturedWire) or 0,
                    tonumber(c.gearQuerySent) or 0, tonumber(c.gearQueryReceived) or 0,
                    tonumber(c.gearAnswered) or 0,
                    tonumber(c.gearChunkSent) or 0, tonumber(c.gearChunkDroppedQueueFull) or 0,
                    tonumber(c.gearChunkRefused) or 0),
                "info")
            diagRow(s, "syncDB persistence",
                string.format("pack=%d(%dr/%dg), unpack=%d(%dr/%dg,err=%d), prune=%d(-%d), svLarge=%d, drain=%dr/%dg(err=%d)",
                    tonumber(c.packRuns) or 0, tonumber(p.lastPackRanks) or 0, tonumber(p.lastPackGear) or 0,
                    tonumber(c.unpackRuns) or 0, tonumber(p.lastUnpackRanks) or 0, tonumber(p.lastUnpackGear) or 0,
                    tonumber(c.unpackDecodeErrors) or 0,
                    tonumber(c.pruneRuns) or 0, tonumber(p.lastPruneRemoved) or 0,
                    tonumber(c.svTooLargeEvents) or 0,
                    tonumber(p.lastDrainRanks) or 0, tonumber(p.lastDrainGear) or 0,
                    tonumber(c.drainErrors) or 0),
                "info")
            local errCnt = tonumber(sd.errorCount) or 0
            diagRow(s, "syncDB errors",
                errCnt == 0 and "0" or string.format("%d (last: %s)", errCnt, tostring(sd.lastError or "unknown")),
                errCnt == 0 and "ok" or "error")
        end
    elseif (type(TT.SyncDB) == "table" and type(TT.SyncDB.GetStats) == "function") then
        local okSt, st = pcall(TT.SyncDB.GetStats)
        if (okSt and type(st) == "table") then
            local modeText = st.yielded and "yielded to TacoTip_Extras"
                or (st.active and "active" or "standby")
            diagRow(s, "syncDB",
                string.format("%s (%d rows, %d gear rows, %d+%d packed chunks, %d realm(s))",
                    modeText, tonumber(st.rows) or 0, tonumber(st.gearRows) or 0,
                    tonumber(st.packedChunks) or 0, tonumber(st.gearPackedChunks) or 0,
                    tonumber(st.realms) or 0),
                "info")
        end
    end
    return s
end

-- Self-checks: invariants the addon relies on, evaluated at report time. A
-- failure is a real finding, so each one also lands in `problems`.
---@param problems table[]
---@return TacoTipDiagSection
local function collectSelfCheckSection(problems)
    local s = diagSection("self-checks", "self-checks")
    local failures = 0
    ---@param name string
    ---@param ok boolean
    ---@param detail string?
    local function check(name, ok, detail)
        diagRow(s, name, ok and "pass" or ("FAIL: " .. tostring(detail)), ok and "ok" or "error")
        if (not ok) then
            failures = failures + 1
            if (type(problems) == "table") then
                problems[#problems + 1] = {
                    severity = "error",
                    text = "self-check failed: " .. tostring(name) .. " (" .. tostring(detail) .. ")",
                }
            end
        end
    end
    local gs = _G.TT_GS
    check("GearScore module loaded", type(gs) == "table" and type(gs.GetScore) == "function",
        "TT_GS missing")
    check("GearScore bracket sane", type(gs) == "table" and type(gs.BRACKET_SIZE) == "number"
        and gs.BRACKET_SIZE > 0, "BRACKET_SIZE=" .. tostring(type(gs) == "table" and gs.BRACKET_SIZE))
    local cfgVersion = type(_G.TacoTipConfig) == "table" and _G.TacoTipConfig.conf_version or nil
    if (cfgVersion == nil) then
        diagRow(s, "config version", "not written yet (fresh profile)", "info")
    else
        check("config version matches addon", cfgVersion == addOnVersion,
            tostring(cfgVersion) .. " vs " .. tostring(addOnVersion))
    end
    check("tooltip unit hook installed", TT.HookedTooltipScripts
        and TT.HookedTooltipScripts.Unit ~= nil,
        "TT.HookedTooltipScripts.Unit is nil")
    check("event counters table present", type(TT.ev) == "table", "TT.ev missing")
    check("diagnostics identity captured", type(TT.diagIdentity) == "table",
        "session identity not collected")
    check("SyncDB module loaded", type(TT.SyncDB) == "table" and type(TT.SyncDB.GetDiagnostics) == "function",
        "TT.SyncDB missing")
    diagRow(s, "summary", failures == 0 and "all checks passed"
        or (failures .. " failed"), failures == 0 and "ok" or "error")
    return s
end

-- Section id + builder pairs, in report order. Paired rather than two parallel
-- arrays on purpose: the previous shape indexed DIAG_SECTION_ORDER by builder
-- position, so inserting a section silently mislabelled every later failure.
local DIAG_SECTION_BUILDERS = {
    { "environment", collectEnvironmentSection },
    { "session", collectSessionSection },
    { "capabilities", collectCapabilitySection },
    { "integrations", collectIntegrationSection },
    { "configuration", collectConfigurationSection },
    { "saved-variables", collectSavedVariablesSection },
    { "active-unit", collectActiveUnitSection },
    { "tooltip", collectTooltipSection },
    { "inspect", collectInspectSection },
    { "events", collectEventSection },
    { "inspect-frame", collectInspectFrameSection },
    { "errors", collectErrorsSection },
    { "self-checks", collectSelfCheckSection },
}

---@param problems table[]
---@return TacoTipDiagSection[]
local function collectDiagnosticSections(problems)
    local sections = {}
    for i = 1, #DIAG_SECTION_BUILDERS do
        local id, builder = DIAG_SECTION_BUILDERS[i][1], DIAG_SECTION_BUILDERS[i][2]
        local ok, section = pcall(builder, problems)
        if (ok and type(section) == "table") then
            sections[#sections + 1] = section
        else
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
    local shown = 0
    local totalProblems = 0
    for i = 1, #problems do
        local p = problems[i] --[[@as table?]]
        if (type(p) == "table" and p.severity ~= "info") then
            totalProblems = totalProblems + 1
            if (shown < DIAG_MAX_PROBLEM_ROWS) then
                shown = shown + 1
                local severity = (p.severity == "error") and "error" or "warn"
                diagRow(s, "problem " .. shown .. " (" .. severity .. ")",
                    p.text or "unknown", severity)
            end
        end
    end
    if (totalProblems == 0) then
        diagRow(s, "problems", "none detected (system healthy)", "ok")
        return s
    end
    local remaining = totalProblems - shown
    if (remaining > 0) then
        diagRow(s, "problems", "...and " .. remaining .. " more", "info")
    end
    return s
end

---@class TacoTipDiagRow
---@field label string
---@field value string|number|boolean|nil
---@field status string?

---@class TacoTipDiagSection
---@field id string?
---@field title string?
---@field rows TacoTipDiagRow[]
---@field notes string[]

---@class TacoTipDiagVerdict
---@field healthy boolean?
---@field severity string?
---@field status string?
---@field text string?
---@field summary string?

---@class TacoTipDiagnosticReport
---@field formatVersion integer
---@field sessionId string
---@field version string
---@field uptime number
---@field uptimeText string
---@field verdict TacoTipDiagVerdict
---@field sections TacoTipDiagSection[]
---@field problems { severity: string, text: string }[]

---@return TacoTipDiagnosticReport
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
        formatVersion = DIAG_FORMAT_VERSION,
        sessionId = diagEnsureSessionId(),
        version = addOnVersion,
        uptime = elapsed,
        uptimeText = uptimeText,
        verdict = buildVerdict(problems),
        sections = sections,
        problems = problems,
    }
end

---@param row TacoTipDiagRow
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

---@param section TacoTipDiagSection?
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

---@return string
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
            local e = errLog[i] --[[@as table]]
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
            local w = warnLog[i] --[[@as table]]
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
    if (type(TT.unresolvedSamples) == "table" and #TT.unresolvedSamples > 0) then
        for i = 1, #TT.unresolvedSamples do
            local e = TT.unresolvedSamples[i]
            if (type(e) == "table") then
                lines[#lines + 1] = string.format(
                    "  Unresolved Sample #%s: cause=%s lines=%s owner=%s focus=%s mouseover=%s moGUID=%s fromGUID=%s",
                    tostring(e.seq), tostring(e.cause), tostring(e.lines),
                    tostring(e.owner or "none"), tostring(e.focus), tostring(e.mouseover),
                    tostring(e.mouseoverGUID), tostring(e.tokenFromGUID))
            end
        end
    end
    if ((tonumber(ev.unitRestrictedRecovered) or 0) + (tonumber(ev.unitRestricted) or 0)) > 0 then
        lines[#lines + 1] = string.format(
            "  Identity-Restricted Hovers: %s recovered | %s unresolved (client withheld identity)",
            tostring(ev.unitRestrictedRecovered or 0), tostring(ev.unitRestricted or 0))
    end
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

-- Forward declaration: the export below calls this, and a plain `local
-- function` defined later in the file would leave that call reading a
-- GLOBAL of the same name (nil at runtime) -- a raise, not a redaction.
local diagRedact

---@param opts { redact?: boolean }?
---@return string
function TT:FormatDiagnosticExport(opts)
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
        for _, sec in ipairs((diag.sections or {}) --[[@as table[] ]]) do
            if (type(sec) == "table") then
                lines[#lines + 1] = string.format("### %s", tostring(sec.title or sec.id or "Section"))
                for _, r in ipairs((sec.rows or {}) --[[@as table[] ]]) do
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
            local e = errLog[i] --[[@as table]]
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
            local w = warnLog[i] --[[@as table]]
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
    local text = table.concat(lines, "\n")
    if (type(opts) == "table" and opts.redact == true) then
        text = diagRedact(text)
    end
    return text --[[@as string]]
end

-- ============================================================================
-- Machine-readable export.
--
-- The markdown report is for a human reading a chat paste; this is for a
-- triage pipeline. Same collected table, same section order, explicit schema
-- version so an older report is never parsed with a newer contract. Redaction
-- is the caller's choice and replaces the character, realm and any GUID-like
-- token -- the rest of the report carries no personal data by construction.
-- ============================================================================
TT.DIAG_FORMAT_VERSION = DIAG_FORMAT_VERSION

---@param text string
---@return string
diagRedact = function(text)
    if (type(text) ~= "string") then return text end
    local identity = TT.diagIdentity or {}
    local out = text
    ---@param value TacoTipValue?
    local function scrub(value)
        if (type(value) ~= "string" or value == "") then return end
        ---@cast value string
        if (#value < 2) then return end
        local plain = string.gsub(value, "(%W)", "%%%1")
        out = string.gsub(out, plain, "<redacted>")
    end
    scrub(identity.name)
    scrub(identity.realm)
    -- GUIDs (Player-1234-00ABCDEF and friends) are stable identifiers.
    out = string.gsub(out, "Player%-%d+%-%x+", "<guid>")
    return out
end

-- JSON string escaping. Lua 5.1 has no %q-equivalent that is JSON-safe, so the
-- control characters are mapped explicitly and everything else passes through.
-- Single-quoted Lua strings keep the backslashes readable.
local JSON_ESCAPE_TABLE = {
    ['"'] = '\\"',
    ['\\'] = '\\\\',
    ['\n'] = '\\n',
    ['\r'] = '\\r',
    ['\t'] = '\\t',
    ['/'] = '/',
}
---@param value TacoTipValue?
---@return string
local function diagJsonEscape(value)
    local text = tostring(value == nil and "" or value)
    return (string.gsub(text, '[%z\1-\31\\"]', function(ch)
        return JSON_ESCAPE_TABLE[ch] or string.format("\\u%04X", string.byte(ch))
    end))
end

---@param opts {redact: boolean}?
---@return string
function TT:FormatDiagnosticJSON(opts)
    local ok, diag = pcall(function() return TT:CollectDiagnostics() end)
    if (not ok or type(diag) ~= "table") then
        return string.format(
            '{"formatVersion":%d,"error":"%s"}',
            DIAG_FORMAT_VERSION, diagJsonEscape(tostring(diag)))
    end
    local parts = {}
    parts[#parts + 1] = '{"formatVersion":' .. tostring(DIAG_FORMAT_VERSION)
    parts[#parts + 1] = ',"addon":"TacoTip"'
    parts[#parts + 1] = ',"version":"' .. diagJsonEscape(diag.version) .. '"'
    parts[#parts + 1] = ',"sessionId":"' .. diagJsonEscape(diag.sessionId) .. '"'
    parts[#parts + 1] = ',"uptimeSeconds":' .. tostring(tonumber(diag.uptime) or 0)
    local verdict = diag.verdict or {}
    local vStatus = verdict.status or verdict.severity or "?"
    local vSummary = verdict.summary or verdict.text or ""
    parts[#parts + 1] = ',"verdict":{"status":"' .. diagJsonEscape(vStatus)
        .. '","healthy":' .. tostring(verdict.healthy == true)
        .. ',"severity":"' .. diagJsonEscape(verdict.severity or vStatus)
        .. '","summary":"' .. diagJsonEscape(vSummary) .. '"}'
    parts[#parts + 1] = ',"sections":['
    for i = 1, #(diag.sections or {}) do
        local section = diag.sections[i] --[[@as TacoTipDiagSection]]
        if (i > 1) then parts[#parts + 1] = "," end
        parts[#parts + 1] = string.format('{"id":"%s","title":"%s","rows":[',
            diagJsonEscape(section.id), diagJsonEscape(section.title))
        for j = 1, #(section.rows or {}) do
            local row = section.rows[j] --[[@as TacoTipDiagRow]]
            if (j > 1) then parts[#parts + 1] = "," end
            parts[#parts + 1] = string.format('{"label":"%s","value":"%s","status":"%s"}',
                diagJsonEscape(row.label), diagJsonEscape(row.value), diagJsonEscape(row.status))
        end
        parts[#parts + 1] = "]}"
    end
    parts[#parts + 1] = '],"problems":['
    for i = 1, #(diag.problems or {}) do
        local problem = diag.problems[i] --[[@as { severity: string, text: string }]]
        if (i > 1) then parts[#parts + 1] = "," end
        parts[#parts + 1] = string.format('{"severity":"%s","text":"%s"}',
            diagJsonEscape(problem.severity), diagJsonEscape(problem.text))
    end
    parts[#parts + 1] = "]}"
    local json = table.concat(parts)
    if (type(opts) == "table" and opts.redact == true) then
        json = diagRedact(json)
    end
    return json
end
