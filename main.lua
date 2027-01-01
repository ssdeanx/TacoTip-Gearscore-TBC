--[[

    TacoTip — Main tooltip & inspect integration module
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & maintenance by AcidBomb (MIT License)

--]]

---@alias TacoTipValue boolean|number|string|table|function|userdata

local addOnName = ... ---@type string
local addOnVersion = (GetAddOnMetadata and GetAddOnMetadata(addOnName, "Version")) or
    (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addOnName, "Version")) or "1.4.3"



assert(LibStub, "TacoTip requires LibStub")
assert(LibStub:GetLibrary("LibForeverInspector", true), "TacoTip requires LibForeverInspector")
assert(LibStub:GetLibrary("LibDetours-1.0", true), "TacoTip requires LibDetours-1.0")

local CI = LibStub("LibForeverInspector") ---@type LibForeverInspector
-- Resolved once: every Forever-only branch below reads this, so a client
-- family can never be re-derived inside the render.
local isForever = (CI and CI.IsForever and CI:IsForever()) and true or false
local isRetail = (CI and CI.IsRetail and CI:IsRetail()) and true or false

-- FojjiCore appends its own gear-score / item-level row to GameTooltip after
-- this addon has rendered the unit tooltip. Never override GameTooltip's
-- AddLine/AddDoubleLine to stop it: that replaces methods on a shared, secure
-- frame and taints the tooltip path for every addon on the client. FojjiCore
-- publishes that row as an ordinary Tooltips option, so switch the option off
-- at the source. Nothing but FojjiCore is touched.
local function blockFojjiCoreScoreRow()
    local ns = rawget(_G, "FojjiCoreNS") --[[@as table?]]
    local tooltips = (type(ns) == "table") and rawget(ns, "Tooltips") --[[@as table?]]
    if (type(tooltips) == "table" and type(tooltips.Set) == "function") then
        pcall(tooltips.Set, "bisGearScore", false)
    end
end

if (isForever) then
    blockFojjiCoreScoreRow()
    if (type(CreateFrame) == "function") then
        -- FojjiCore_BiS is a separate addon and can load before or after this
        -- file; apply the option again when it finishes loading.
        local watcher = CreateFrame("Frame")
        watcher:RegisterEvent("ADDON_LOADED")
        ---@param _ Frame
        ---@param _ev string
        ---@param name string?
        watcher:SetScript("OnEvent", function(_, _ev, name)
            if (name == "FojjiCore" or name == "FojjiCore_BiS") then
                blockFojjiCoreScoreRow()
            end
        end)
    end
end

local Detours = LibStub("LibDetours-1.0")
local GearScore = _G.TT_GS ---@type TacoTipGearScore
local L = _G.TACOTIP_LOCALE

---@class TacoTipNamespace
---@field ev table<string, any>
---@field LOAD_STAGE? string
---@field LOAD_OK? boolean
---@field loadTime? number
---@field _lastItemsRev table<string, integer>?
---@field _lastItemsRevSeq table<string, integer>?
---@field _lastItemsRevCount integer?
---@field _lastItemsRevClock integer?
---@field _lastRecentSaveGUID string?
---@field _lastRecentSaveTime number?
---@field _gsRetry table<string, { at?: number, delay: number }>?
---@field _gsRetryCount integer?
---@field _pawnRetry table<string, { at?: number, delay: number }>?
---@field _pawnRetryCount integer?
---@field _gearWarmAt table<integer, number>?
---@field _gearWarmCount integer?
---@field unresolvedSamples table<integer, table>?
---@field unresolvedSampleCount integer?
---@field FOREVER_GS_SECTIONS? table<integer, { minGS: number, maxGS: number, minPct: number, maxPct: number }>
---@field diagIdentity? { name?: string, realm?: string }
---@field DIAG_FORMAT_VERSION? integer
---@field UpdateInstantFadeState? fun()
---@field OpenOptionsPanel? fun()
---@field _ui? table
---@field _lastProfileBackup? table
---@field bundledTooltipFonts? table
---@field builtinTooltipFonts? table
---@field builtinStatusBarTextures? table
---@field builtinTooltipBackgrounds? table
---@field builtinTooltipBorders? table
---@field filterBuiltinTooltipFonts? fun(list: table, displayLocale?: string): table
---@field PickScriptFont? fun(basePath: string, mask: integer?): string
---@field GetScriptFontPath? fun(basePath: string?, text: TacoTipValue?): string?
---@field DetectScripts? fun(text: TacoTipValue?): integer
---@field SCRIPT_MASKS? table<string, integer>
---@field [string] any
local TT = _G[addOnName] --[[@as TacoTipNamespace]]

if (not TT) then
    TT = { ev = {} } --[[@as TacoTipNamespace]]
    rawset(_G, addOnName, TT)
end
TT.ev = TT.ev or {}

-- BetterBlizzFrames ("Tooltip Tweaks" / shared/colorTooltips.lua) injects a
-- faction atlas onto Line 1 alongside TacoTip's class icon, calls
-- line:SetText(nil); line:Hide() without shrinking NumLines(), sets
-- GameTooltipStatusBar:SetAlpha(0), and calls tooltip:Show() prematurely inside
-- AddTooltipPostCall. Turn BBF's internal `active` flag off via its own toggle
-- while temporarily holding BetterBlizzFramesDB.colorTooltips false, then
-- restore the SavedVariable so BBF's setting on disk stays intact.
local function disableBBFColorTooltipsActive()
    if (TT._suppressingBBFTooltips) then
        return
    end
    local bbf = rawget(_G, "BBF") --[[@as table?]]
    local db = rawget(_G, "BetterBlizzFramesDB") --[[@as table?]]
    if (not bbf or type(bbf) ~= "table" or type(bbf.ColorTooltips) ~= "function"
            or not db or type(db) ~= "table" or not db.colorTooltips) then
        return
    end
    local saved = rawget(db, "colorTooltips") --[[@as boolean?]]
    TT._suppressingBBFTooltips = true
    db.colorTooltips = false
    pcall(bbf.ColorTooltips)
    db.colorTooltips = saved
    TT._suppressingBBFTooltips = nil
    if (TT.ev) then
        TT.ev.bbfTooltipsSuppressed = (TT.ev.bbfTooltipsSuppressed or 0) + 1
    end
end

local function suppressBBFColorTooltips()
    local bbf = rawget(_G, "BBF") --[[@as table?]]
    if (not bbf or type(bbf) ~= "table" or type(bbf.ColorTooltips) ~= "function") then
        return
    end
    if (TT._bbfHookedTable ~= bbf and type(hooksecurefunc) == "function") then
        TT._bbfHookedTable = bbf
        pcall(hooksecurefunc, bbf, "ColorTooltips", disableBBFColorTooltipsActive)
    end
    disableBBFColorTooltipsActive()
end
suppressBBFColorTooltips()

-- Load-progress marker.
--
-- main.lua is the LAST file in the toc and 4100 lines long, and it defines
-- TacoTip_CustomPosEnable only at the very end. A single error at file scope
-- therefore aborts everything after it: the tooltip hooks, the mover, the
-- overlays. The mover's call sites in options.lua then take their "not ready"
-- branch, which used to tell the user to /reload -- advice that cannot help,
-- because the cause is a load-time error rather than a timing one.
--
-- Recording the last stage reached turns that silence into a fact: `/tacotip
-- diag` names the region where loading stopped. Stages are plain table fields,
-- so whatever was set before the error survives it.
TT.LOAD_STAGE = "begin"
TT.LOAD_OK = false
-- Session uptime for /tt diag. GetTime is monotonic and resets on /reload,
-- which is the same lifetime as TT; a nil GetTime degrades to "unknown".
TT.loadTime = (type(GetTime) == "function") and GetTime() or 0
---@param name string
local function stage(name)
    TT.LOAD_STAGE = name
end

stage("core")

---@generic T: table
---@param t T
---@return T
local safeWipe = _G.wipe or table.wipe or function(t)
    if (type(t) ~= "table") then return t end
    for k in pairs(t --[[@as table<TacoTipValue, TacoTipValue>]]) do
        t[k] = nil
    end
    return t
end

-- Zero-allocation tooltip line fontstring caches:
-- On Classic Era, TBC, and Titanforge where tooltip.GetLeftLine does not exist,
-- lookups fall back to _G[name .. "TextLeft" .. index]. Caching the resolved
-- FontString objects avoids dozens of string allocations per hover tick.
---@type table<table, table<integer, TacoTipLineFontString>>
local tooltipLeftLineCache = setmetatable({}, { __mode = "k" })
---@type table<table, table<integer, TacoTipLineFontString>>
local tooltipRightLineCache = setmetatable({}, { __mode = "k" })

---@class TacoTipLineFontString : FontString
---@field _tacoTipMaxWidth? number
---@field _tacoTipWideAnchor? boolean
---@field _tacoTipFont? string
---@field _tacoTipFontSize? number
---@field _tacoTipOrigFont? string
---@field _tacoTipOrigSize? number
---@field _tacoTipOrigFlags? string

---@param tooltip GameTooltip?
---@param index integer?
---@return TacoTipLineFontString?
function TT.GetTooltipLeftLine(tooltip, index)
    if (not tooltip or not index) then return nil end
    local lines = tooltipLeftLineCache[tooltip]
    if (lines and lines[index]) then
        return lines[index]
    end
    local line ---@type (FontString|TacoTipLineFontString)?
    if (tooltip.GetLeftLine) then
        line = tooltip:GetLeftLine(index)
    else
        local name = tooltip.GetName and tooltip:GetName()
        if (name) then
            line = _G[name .. "TextLeft" .. index] --[[@as TacoTipLineFontString?]]
        end
    end
    if (line) then
        if (not lines) then
            lines = {}
            tooltipLeftLineCache[tooltip] = lines
        end
        lines[index] = line --[[@as TacoTipLineFontString]]
    end
    return line --[[@as TacoTipLineFontString?]]
end

---@param tooltip GameTooltip?
---@param index integer?
---@return TacoTipLineFontString?
function TT.GetTooltipRightLine(tooltip, index)
    if (not tooltip or not index) then return nil end
    local lines = tooltipRightLineCache[tooltip]
    if (lines and lines[index]) then
        return lines[index]
    end
    local line ---@type (FontString|TacoTipLineFontString)?
    if (tooltip.GetRightLine) then
        line = tooltip:GetRightLine(index)
    else
        local name = tooltip.GetName and tooltip:GetName()
        if (name) then
            line = _G[name .. "TextRight" .. index] --[[@as TacoTipLineFontString?]]
        end
    end
    if (line) then
        if (not lines) then
            lines = {}
            tooltipRightLineCache[tooltip] = lines
        end
        lines[index] = line --[[@as TacoTipLineFontString]]
    end
    return line --[[@as TacoTipLineFontString?]]
end

local getTooltipLeftLine = TT.GetTooltipLeftLine
local getTooltipRightLine = TT.GetTooltipRightLine

-- Real implementation of the tooltip_max_width option.
--
-- GameTooltip has no SetMaximumWidth method on ANY of the five supported clients:
-- on all five branches SetMaximumWidth belongs only to BaseMenuDescriptionMixin
-- (Blizzard_Menu/Menu.lua:347) and Calendar's rootDescription, never to the
-- tooltip widget. The previous `if (tooltip.SetMaximumWidth) then` block was
-- therefore dead code everywhere and the slider was a silent no-op.
--
-- GameTooltip auto-sizes to its widest rendered line, so the way to bound it is
-- to cap the width of the line FontStrings: a FontString narrower than its text
-- wraps, one wider than its text renders exactly as before and contributes
-- nothing to the tooltip's width. Capping is therefore non-destructive for short
-- lines and only kicks in once content actually exceeds the limit.
---@param tooltip GameTooltip?
local function applyTooltipMaxWidth(tooltip)
    if (not tooltip or type(tooltip.NumLines) ~= "function") then
        return
    end

    local maxWidth = TacoTipConfig.tooltip_max_width or 0
    local ok, numLines = pcall(tooltip.NumLines, tooltip)
    if (not ok or type(numLines) ~= "number") then
        return
    end

    local leftCap = (type(maxWidth) == "number" and maxWidth > 0) and maxWidth or nil

    -- Stale-cap-safe early-out. With the feature off, the whole ~20-line walk
    -- exists only to clear caps left on pooled lines by a previous non-zero
    -- width setting. This function always installs caps from line 1 upward, so
    -- line 1's memo is a faithful O(1) sentinel for the entire pooled set: if
    -- it carries no cap, no line can, and no right-line marker can be stale
    -- either (this function never installs a cap on a right line). Reading one
    -- cached line replaces ~20 left + ~20 right cached lookups per hover while
    -- still running the full clear walk whenever a stale cap is present.
    if (maxWidth == 0) then
        local firstLine = getTooltipLeftLine(tooltip, 1)
        if (not firstLine or not firstLine._tacoTipMaxWidth) then
            return
        end
    end

    -- Walk a little past the current line count: the pooled lines are reused
    -- across hovers, so a line left over from a longer previous tooltip still
    -- carries the old cap and would keep the tooltip wide.
    --
    -- Never call SetWidth(0) on an untouched line when maxWidth == 0, and
    -- never mutate rightLine: on Forever/Retail 12.x C++, TextRight strings are
    -- right-justified single-anchor columns inside AddDoubleLine and SetWidth(0)
    -- collapses their intrinsic width to 0 (rendering "...").
    local scan = math.max(numLines + 4, 20)
    for i = 1, scan do
        local leftLine = getTooltipLeftLine(tooltip, i)
        if (leftLine and type(leftLine.SetWidth) == "function") then
            if (leftCap) then
                if (leftLine._tacoTipMaxWidth ~= leftCap) then
                    pcall(leftLine.SetWidth, leftLine, leftCap)
                    leftLine._tacoTipMaxWidth = leftCap
                end
            elseif (leftLine._tacoTipMaxWidth and leftLine._tacoTipMaxWidth > 0) then
                pcall(leftLine.SetWidth, leftLine, 0)
                leftLine._tacoTipMaxWidth = nil
            end
        end
        local rightLine = getTooltipRightLine(tooltip, i)
        if (rightLine and rightLine._tacoTipMaxWidth ~= nil) then
            rightLine._tacoTipMaxWidth = nil
        end
    end
end

-- Pawn detection: check PawnClassicLastUpdatedVersion, PawnLastUpdatedVersion, or public API functions.
local pawnClassicVer = rawget(_G, "PawnClassicLastUpdatedVersion") --[[@as number?]]
local pawnRetailVer = rawget(_G, "PawnLastUpdatedVersion") --[[@as number?]]
local pawnApiPresent = type(_G.PawnGetItemData) == "function" and type(_G.PawnGetSingleValueFromItem) == "function" and
    type(_G.PawnGetScaleColor) == "function"
local isPawnLoaded = (pawnClassicVer and pawnClassicVer >= 2.0538) or (pawnRetailVer and pawnRetailVer >= 2.0) or
    pawnApiPresent

local HORDE_ICON = "|TInterface\\TargetingFrame\\UI-PVP-HORDE:16:16:-2:0:64:64:0:38:0:38|t"
local ALLIANCE_ICON = "|TInterface\\TargetingFrame\\UI-PVP-ALLIANCE:16:16:-2:0:64:64:0:38:0:38|t"
local HORDE_ICON_SPACED = " " .. HORDE_ICON
local ALLIANCE_ICON_SPACED = " " .. ALLIANCE_ICON
local PVP_FLAG_ICON = "|TInterface\\GossipFrame\\BattleMasterGossipIcon:0|t"
local PVP_FLAG_ICON_SPACED = " " .. PVP_FLAG_ICON
local ACHIEVEMENT_ICON = "|TInterface\\AchievementFrame\\UI-Achievement-TinyShield:18:18:0:0:20:20:0:12.5:0:12.5|t"
local SEPARATOR_LINE = "|cFF444444" .. string.rep("-", 30) .. "|r"
local ROLE_ICONS = {
    TANK = " |TInterface\\GroupFrame\\UI-Group-TankIcon:18:18:0:0:16:16:0:16:0:16|t",
    HEALER = " |TInterface\\GroupFrame\\UI-Group-HealerIcon:18:18:0:0:16:16:0:16:0:16|t",
    DAMAGER = " |TInterface\\GroupFrame\\UI-Group-DPSIcon:18:18:0:0:16:16:0:16:0:16|t",
    DPS = " |TInterface\\GroupFrame\\UI-Group-DPSIcon:18:18:0:0:16:16:0:16:0:16|t",
}
local GetClassAtlas = _G.GetClassAtlas

local POWERBAR_UPDATE_RATE = 0.2

-- Window in which the second of the library's back-to-back completion callbacks
-- (INVENTORY_READY then TALENTS_READY, both fired by one cacheUnitData) is treated
-- as a duplicate of the first and skipped. 0.1s is far shorter than any genuine
-- second update -- a later inspect of the same unit, an item load completing, or a
-- stale refresh all arrive much later -- and long enough to cover the two events
-- that are fired in the same frame.
local INSPECT_RENDER_COALESCE = 0.1

local NewTicker = _G.C_Timer and _G.C_Timer.NewTicker
local NewTimer = _G.C_Timer and _G.C_Timer.NewTimer
local CAfter = _G.C_Timer and _G.C_Timer.After
local GetBestMapForUnit = _G.C_Map and _G.C_Map.GetBestMapForUnit
local GetMapInfo = _G.C_Map and _G.C_Map.GetMapInfo
-- C_Item namespace and Blizzard ObjectAPI
local Item = _G.Item
-- Namespaced on purpose: there is no bare global RequestLoadItemDataByID on any
-- of the five supported clients, only C_Item.RequestLoadItemDataByID.
local RequestLoadItemDataByID = _G.C_Item and _G.C_Item.RequestLoadItemDataByID
local GameTooltip_SetDefaultAnchor = _G.GameTooltip_SetDefaultAnchor
local UnitClass = _G.UnitClass
local UnitCanAttack = _G.UnitCanAttack
---@secret-guard v is-secret
---@param v TacoTipValue?
---@return boolean
function TT.isSecretValue(v)
    if (type(v) == "nil") then return false end
    if (type(issecretvalue) == "function") then
        local okSecret, isSec = pcall(issecretvalue, v)
        if (not okSecret or isSec == true) then return true end
    end
    local canaccess = rawget(_G, "canaccessvalue") --[[@as function?]]
    if (type(canaccess) == "function") then
        local okAccess, canAcc = pcall(canaccess, v)
        if (not okAccess or canAcc == false) then return true end
    end
    return false
end

---@secret-guard v is-secret
---@param v TacoTipValue?
---@return boolean
local function isSecretValue(v)
    return TT.isSecretValue(v)
end

---@param a TacoTipValue?
---@param b TacoTipValue?
---@return boolean
local function rawEquals(a, b)
    return a == b
end

---@param a TacoTipValue?
---@param b TacoTipValue?
---@return boolean
function TT.safeEquals(a, b)
    if (type(a) == "nil" or type(b) == "nil" or isSecretValue(a) or isSecretValue(b)) then
        return false
    end
    local ok, eq = pcall(rawEquals, a, b)
    return ok and eq == true
end

---@param unit string?
---@return string?
function TT.GetFullUnitName(unit)
    if (type(unit) ~= "string" or isSecretValue(unit) or type(UnitName) ~= "function") then
        return nil
    end
    local ok, firstName, surname = pcall(UnitName, unit)
    if (not ok or isSecretValue(firstName)) then
        return nil
    end
    if (type(firstName) ~= "string" or firstName == "") then
        return nil
    end
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if (type(regFn) == "function") then
        local okReg, regEnabled = pcall(regFn)
        if (okReg and regEnabled == true and type(surname) == "string"
                and not isSecretValue(surname) and surname ~= "") then
            local sep = (_G.Constants and _G.Constants.CharacterNameSeparatorConsts
                and _G.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR) or " "
            return firstName .. sep .. surname
        end
    end
    return firstName
end

local safeEquals = TT.safeEquals

-- Is a tooltip-data table safe to INDEX?
--
-- The post-call hands us the very payload the client just processed. On WoW
-- Forever that payload can be a SECRET TABLE. From the client/wiki contract: once
-- untainted code stores a secret value as a table KEY, the table is irrevocably
-- flagged both secret AND inaccessible to tainted code, and "any attempt to
-- index, assign, measure, or iterate over such a table will trigger an immediate
-- Lua error" ("attempted to index a forbidden table").
--
-- issecretvalue() does NOT answer that question, and it is the wrong predicate
-- for this job: the raise happens on the INDEX ITSELF, before any isSecretValue()
-- on the result could ever run. The documented predicate is canaccesstable():
--   "Returns true if the immediate calling function has appropriate permissions
--    to index secret tables. This will return false if the caller cannot access
--    the table value itself, or if access to the table contents is disallowed by
--    taint."                                    (FrameScriptDocumentation.lua:48-63)
--
-- It is itself SecretArguments="AllowedWhenUntainted", so it is pcall'd and a
-- refusal is treated exactly like false. Clients that do not expose it (the
-- classic family) simply read the table normally.
--
-- Every `data.<field>` read in this file goes through here first. Presenting no
-- row is the correct outcome when the payload cannot be read -- never a raise.
---@param data TacoTipValue?
---@return boolean
function TT.tooltipDataReadable(data)
    if (type(data) ~= "table") then return false end
    if (isSecretValue(data)) then return false end
    local canAccess = rawget(_G, "canaccesstable") --[[@as function?]]
    if (type(canAccess) == "function") then
        local ok, can = pcall(canAccess, data)
        if (not ok or can ~= true) then return false end
    end
    return true
end

---@param unit TacoTipValue?
---@return string?
function TT.safeUnitGUID(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitGUID) ~= "function") then return nil end
    ---@cast unit string
    local ok, guid = pcall(UnitGUID, unit)
    -- UnitGUID is documented Nilable; type() answers "is nil" without ever
    -- comparing a value that can also arrive secret.
    if (not ok or type(guid) == "nil" or isSecretValue(guid)) then return nil end
    return guid
end

local safeUnitGUID = TT.safeUnitGUID

---@param unit TacoTipValue?
---@return boolean
function TT.safeUnitExists(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitExists) ~= "function") then
        return false
    end
    ---@cast unit string
    local ok, exists = pcall(UnitExists, unit)
    if (not ok or isSecretValue(exists)) then
        return false
    end
    return exists == true
end

local safeUnitExists = TT.safeUnitExists

---@param unit TacoTipValue?
---@return boolean
function TT.safeUnitIsPlayer(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitIsPlayer) ~= "function") then
        return false
    end
    ---@cast unit string
    local ok, isP = pcall(UnitIsPlayer, unit)
    if (not ok or isSecretValue(isP)) then
        return false
    end
    return isP == true
end

local safeUnitIsPlayer = TT.safeUnitIsPlayer

---@param u1 TacoTipValue?
---@param u2 TacoTipValue?
---@return boolean
function TT.safeUnitIsUnit(u1, u2)
    if (type(u1) == "nil" or type(u2) == "nil" or isSecretValue(u1) or isSecretValue(u2) or type(UnitIsUnit) ~= "function") then
        return false
    end
    local secretsApi = _G.C_Secrets --[[@as table?]]
    if (type(secretsApi) == "table" and type(secretsApi.CanCompareUnitTokens) == "function") then
        local okCmp, canCmp = pcall(secretsApi.CanCompareUnitTokens, u1, u2)
        if (not okCmp or isSecretValue(canCmp) or canCmp ~= true) then
            return false
        end
    end
    ---@cast u1 string
    ---@cast u2 string
    local ok, isU = pcall(UnitIsUnit, u1, u2)
    if (not ok or isSecretValue(isU)) then
        return false
    end
    return isU == true
end

local safeUnitIsUnit = TT.safeUnitIsUnit

---@param unit TacoTipValue?
---@return boolean
function TT.safeUnitInParty(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitInParty) ~= "function") then
        return false
    end
    ---@cast unit string
    local ok, inP = pcall(UnitInParty, unit)
    if (not ok or isSecretValue(inP)) then
        return false
    end
    return inP == true
end

local safeUnitInParty = TT.safeUnitInParty

---@param unit TacoTipValue?
---@return boolean
function TT.safeUnitInRaid(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitInRaid) ~= "function") then
        return false
    end
    ---@cast unit string
    local ok, inR = pcall(UnitInRaid, unit)
    if (not ok or isSecretValue(inR)) then
        return false
    end
    return type(inR) == "number" or inR == true
end

local safeUnitInRaid = TT.safeUnitInRaid

---@param unit TacoTipValue?
---@return boolean
function TT.safeUnitIsPVP(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitIsPVP) ~= "function") then
        return false
    end
    ---@cast unit string
    local ok, isPVP = pcall(UnitIsPVP, unit)
    if (not ok or isSecretValue(isPVP)) then
        return false
    end
    return isPVP == true
end

local safeUnitIsPVP = TT.safeUnitIsPVP
-- v0.7.4: per-tooltip state. Every timer/generation/refresh handle now lives
-- on the tooltip frame itself, so clearing/hiding one tooltip can never cancel
-- or stale-out another tooltip's pending work (the pre-0.7.4 module-level
-- locals were shared by GameTooltip, ShoppingTooltip1/2, ItemRefTooltip,
-- WorldMapTooltip and SmallTextTooltip — clearing a shopping tooltip could
-- cancel the main tooltip's delayed-appearance timer).

-- Per-tooltip lifecycle state, stored on the frame as tooltip._tacoTipState.
-- All handles are cleared or invalidated by clearTooltipVisuals on every
-- clear/hide transition.
---@class tacoTipTooltipState
---@field _pooledItemInfo table
---@field _itemBorderColorTable { r: number, g: number, b: number }
---@field lateRefreshPendingGS boolean?
---@field restrictedUnit boolean?
---@field currentUnitToken string?
---@field itemBorderColor { r: number, g: number, b: number }?
---@field generation integer           -- clear/hide epoch; stale callbacks bail on mismatch
---@field currentUnitGUID string|nil   -- GUID of the unit currently rendered
---@field currentItemLink string|nil   -- item link currently rendered
---@field itemLoadCancel function|nil  -- ItemMixin:ContinueWithCancelOnItemLoad canceler
---@field delayedTooltipTimer table|nil -- cancellable NewTimer handle (unit-tooltip delay)
---@field borderDeferTimer table|nil    -- cancellable NewTimer handle (defensive border re-apply)
---@field classBorderDeferTimer table|nil -- cancellable NewTimer handle (OnShow class-border re-apply)
---@field fadeTimer table|nil           -- cancellable NewTimer handle (instant fade)
---@field portraitSide string|nil      -- cached portrait layout side ("LEFT"|"RIGHT")
---@field portraitAnchored boolean|nil -- whether the 3D/2D portrait is anchored to current layout
---@field inspectRenderGUID string|nil -- GUID of the inspected unit when last rendered
---@field inspectRenderTime number|nil -- GetTime() monotonic timestamp of the last inspect render
---@field inspectRenderRev integer|nil -- _itemsRev captured on last inspect render
---@field inspectRenderComplete boolean|nil -- true when last inspect render saw a complete snapshot
---@field ownerUnitGUID string|nil     -- GUID of the tooltip owner's unit frame token
---@field ownerUnitToken string|nil    -- Unit token of the tooltip owner's frame (e.g. "party1")
---@field wideBottomPadding number|nil -- desired bottom padding (px) for active wide_style unit tooltip
---@field wideAnchorLeft table|nil   -- first added wide_style line whose TOPLEFT anchors to wideAnchorTarget
---@field wideAnchorTarget table|nil -- last kept header left line above wide_style added rows
---@field lateRefreshTimer table|nil    -- cancellable NewTimer handle (trailing late-refresh debounce)
---@field lateRefreshAt number|nil      -- GetTime() of the last late refresh (burst-window stamp)
---@field lateRefreshGUID string|nil    -- GUID of the last late refresh (burst-window stamp)
---@field lateRefreshUseUpdater boolean|nil -- refresh path of the pending/immediate late refresh
---@field inTooltipRefreshShow boolean|nil -- re-entrancy guard around layout refresh Show()
---@field itemTooltip boolean|nil        -- Forever: tooltip currently holds item content from post-call
---@field itemStyledForShow boolean|nil  -- Forever: item post-call already styled fonts and border for pending Show()
---@field unitFontsAppliedForShow boolean|nil -- Forever: unit post-call already ran applyTooltipFonts for pending Show()
---@field isFadingOut boolean|nil -- true while GameTooltip:FadeOut() is in progress

-- Inert fallback state for getTooltipState(nil): keeps the documented
-- "state is always a table" contract so no call site needs a nil check.
-- Nothing ever reads this table's fields back (no real tooltip owns it),
-- except the generation counter which is stateless by design.
local nilTooltipState = {
    generation = 0,
    currentUnitToken = nil,
    _itemBorderColorTable = { r = 0, g = 0, b = 0 },
    _pooledItemInfo = {},
}

---Return the per-tooltip state table, creating it on first use. When
---tooltip is nil, returns a shared inert fallback state (generation
---counter still increments) so callers can index state fields without
---nil-checks — writes there are simply never read by any real tooltip.
---@param tooltip table|nil WoW tooltip frame (or any frame used as tooltip)
---@return tacoTipTooltipState
local function getTooltipState(tooltip)
    if (not tooltip) then
        return nilTooltipState --[[@as tacoTipTooltipState]]
    end
    if (type(tooltip._tacoTipState) ~= "table") then
        tooltip._tacoTipState = { generation = 0 }
    end
    return tooltip._tacoTipState --[[@as tacoTipTooltipState]]
end

-- Resolve the owner frame's unit token across player, target, pet, party,
-- and raid frames (handling direct .unit, .displayedUnit, or secure attributes).
---@param tooltip GameTooltip?
---@return string?
local function getTooltipOwnerUnit(tooltip)
    local owner = tooltip and tooltip.GetOwner and tooltip:GetOwner() --[[@as table?]]
    if (not owner) then
        return nil
    end
    local unit = (owner.unit or owner.displayedUnit) --[[@as string?]]
    if (not unit and type(owner.GetAttribute) == "function") then
        local okA, attr = pcall(owner.GetAttribute, owner, "unit")
        if (okA) then unit = attr --[[@as string?]] end
    end
    if (unit and isSecretValue(unit)) then
        return nil
    end
    return unit
end

-- Does the shown tooltip belong to the unit under the cursor?
--
-- WoW Forever: GameTooltip:GetUnit() forwards to TooltipUtil.GetDisplayedUnit
-- (Blizzard_GameTooltip/Mainline/GameTooltip.lua:1035), whose second return is
-- UnitTokenFromGUID(guid) (Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua:34-38).
-- UnitTokenFromGUID is SecretWhenUnitIdentityRestricted
-- (UnitDocumentation.lua:3296), so for any unit outside the player/party/raid
-- that token is a SECRET STRING, and comparing it -- even with == -- raises
-- "attempt to compare a secret string value". No client API accepts such a
-- token from tainted addon code either: UnitIsUnit and
-- C_Secrets.CanCompareUnitTokens are both SecretArguments =
-- "AllowedWhenUntainted" (UnitDocumentation.lua:2410,
-- SecretPredicateAPIDocumentation.lua:12).
--
-- So neither probe's answer is read raw or compared here. The secret value is
-- handed to the client and the answer tested; a refused or secret answer means
-- "unknown" (false), which skips the instant-fade shortcut and leaves the
-- tooltip to Blizzard's own fade. The token itself is never coerced, compared,
-- cached or stored.
---@param tooltip GameTooltip?
---@return boolean
function TT.tooltipIsMouseoverUnit(tooltip)
    if (not tooltip) then
        return false
    end
    -- Classic family: the engine method exists and answers a plain bool.
    local isUnitFn = rawget(tooltip, "IsUnit") --[[@as function?]]
    if (type(isUnitFn) == "function") then
        local ok, isU = pcall(isUnitFn, tooltip, "mouseover")
        if (ok and not isSecretValue(isU)) then
            return isU == true
        end
    end
    local getUnitFn = tooltip.GetUnit --[[@as function?]]
    if (type(getUnitFn) ~= "function") then
        return false
    end
    ---@type boolean, TacoTipValue?, string?
    local okGet, _, tooltipUnit = pcall(getUnitFn, tooltip)
    if (not okGet or type(tooltipUnit) == "nil" or isSecretValue(tooltipUnit)) then
        return false
    end
    return safeEquals(tooltipUnit, "mouseover")
end

-- The owner frame's unit is the strongest identity a unit tooltip has. It is
-- set by UnitFrame_UpdateTooltip before SetUnit and it survives every periodic
-- re-drive, including the first one -- when the modern post-call runs before
-- Show() and the tooltip cannot yet resolve a unit token. Remember it on every
-- unit render so the clear hooks can prove "same unit frame, same unit" without
-- depending on currentUnitGUID, which is only written after a successful
-- resolve.
---@param tooltip table?
local function noteOwnerUnitGUID(tooltip)
    local state = getTooltipState(tooltip)
    if (not state) then
        return
    end
    local ownerUnit = getTooltipOwnerUnit(tooltip)
    if (ownerUnit and safeUnitExists(ownerUnit)) then
        state.ownerUnitGUID = safeUnitGUID(ownerUnit)
        state.ownerUnitToken = ownerUnit
    else
        state.ownerUnitGUID = nil
        state.ownerUnitToken = nil
    end
end

---@param tooltip GameTooltip?
---@return boolean
local function isUnitFramePeriodicUpdate(tooltip)
    if (not tooltip) then
        return false
    end
    local owner = tooltip.GetOwner and tooltip:GetOwner() --[[@as table?]]
    if (not owner) then
        return false
    end
    local state = getTooltipState(tooltip)
    local curGUID = state and state.currentUnitGUID
    local ownerUnitGUID = state and state.ownerUnitGUID
    local ownerUnit = getTooltipOwnerUnit(tooltip)
    local unitGUID
    if (ownerUnit and safeUnitExists(ownerUnit)) then
        unitGUID = safeUnitGUID(ownerUnit)
    end
    -- Two proofs of "still the same unit": the rendered GUID (successful
    -- resolve) and the owner's unit GUID (recorded before resolution ran).
    -- The second exists because the modern post-call runs before Show(), when
    -- the first tick can be unreadable -- and currentUnitGUID is then never
    -- written, so the old check rejected every subsequent tick and tore the
    -- portrait down five times a second while the mouse sat still on a unit
    -- frame. That is the long-standing Retail/Forever blink.
    -- The owner-GUID proof is modern-only: the pre-Show postcall resolution
    -- failure it covers is a modern ordering fact. Classic keeps the old
    -- currentUnitGUID-only test exactly.
    local sameUnit = false
    if (unitGUID ~= nil) then
        sameUnit = safeEquals(unitGUID, curGUID)
            or ((isForever or isRetail) and safeEquals(unitGUID, ownerUnitGUID))
    elseif ((isForever or isRetail) and ownerUnit and state and state.ownerUnitToken
            and safeUnitExists(ownerUnit)
            and safeUnitIsUnit(ownerUnit, state.ownerUnitToken)) then
        sameUnit = true
    end
    if (not sameUnit) then
        return false
    end
    if (owner.UpdateTooltip) then
        return true
    end
    -- UnitFrame_OnLeave nils UpdateTooltip before GameTooltip:FadeOut(), so the
    -- first re-drive after a re-hover reaches ClearLines with no
    -- UpdateTooltip even though the owner still proves the same unit. While
    -- the tooltip is SHOWN that clear is the 0.2s tick and must not tear the
    -- portrait down. A hidden OnHide keeps the normal cleanup path: the parent
    -- already hides its children, so the portrait is not visible there, and
    -- skipping the timer/power-bar cleanup on a real hide would be a different
    -- behaviour change. Classic keeps the old guard exactly.
    return (isForever or isRetail) and (not tooltip.IsShown or tooltip:IsShown()) and true or false
end

---@param tooltip GameTooltip?
---@param field string
local function cancelTooltipTimer(tooltip, field)
    local state = getTooltipState(tooltip)
    local timer = (state and state[field]) --[[@as table?]]
    if (timer) then
        state[field] = nil
        if (type(timer.Cancel) == "function") then
            pcall(timer.Cancel, timer)
        end
    end
end

---@param tooltip GameTooltip?
local function cancelItemLoadRefresh(tooltip)
    local state = getTooltipState(tooltip)
    local cancel = state and state.itemLoadCancel
    if (cancel) then
        pcall(cancel)
        state.itemLoadCancel = nil
    end
end
local UnitIsPlayer = _G.UnitIsPlayer
local UnitLevel = _G.UnitLevel
local UnitRace = _G.UnitRace
-- NOTE: GetQuestDifficultyColor is deliberately NOT cached here. On the Classic
-- family it is a Lua global defined by Blizzard_UIParent (Classic/TBC/Wrath
-- UIParent.lua), whose toc declares LoadFirst: 1. TacoTip declares no LoadFirst,
-- so caching it at file scope can latch nil for the whole session and silently
-- disable hostile level colouring. It is resolved per call instead.

local playerClass = select(2, UnitClass("player"))

-- Safe-call wrapper. Routes errors through Blizzard's geterrorhandler()
-- global so they are captured by error display addons (BugSack, !Swatter,
-- BugGrabber, etc.) instead of silently breaking the GameTooltip.
-- Usage: safeCall(myHandler, arg1, arg2, ...)
-- Error handling for the tooltip pipeline.
--
-- This used to be plain `xpcall(fn, geterrorhandler(), ...)`, and that is what
-- put a red message in the chat frame every time anything in the pipeline raised.
-- On a unit frame the pipeline runs many times a second, so a single C API
-- argument error -- which carries no Lua stack, so BugSack shows it with no
-- trace -- was reprinted endlessly and buried the chat.
--
-- The default handler still runs, but only ONCE per distinct message for the
-- session. A real defect stays visible; a per-frame repeat does not. The most
-- recent message is recorded so `/tacotip diag` can name it, which is the only
-- way to identify a C API error that has no stack to report.
local defaultErrorHandler = (type(geterrorhandler) == "function") and geterrorhandler() or nil
local reportedErrors = {}
TT.lastTooltipError = nil
TT.totalErrorsCaught = TT.totalErrorsCaught or 0
TT.errorLog = TT.errorLog or {}
TT.warningLog = TT.warningLog or {}

---@class TacoTipTooltipFrame : GameTooltip
---@field TacoTipBackdropFrame? Frame & BackdropTemplate
---@field TacoTipSpecIcon? Texture
---@field TacoTipPortrait? Texture
---@field TacoTipPortrait3D? PlayerModel
---@field TacoTipPlayerClassColor? table
---@field _tacoTipClampBottom? number
---@field _tacoTipState? tacoTipTooltipState

---@param subsystem string?
---@param message TacoTipValue?
---@param context TacoTipValue?
function TT:RecordError(subsystem, message, context)
    if (message == nil) then
        return
    end
    local text = tostring(message)
    TT.lastTooltipError = text
    TT.totalErrorsCaught = (TT.totalErrorsCaught or 0) + 1
    local now = (type(GetTime) == "function") and GetTime() or 0
    local fnDebugStack = rawget(_G, "debugstack") --[[@as function?]]
    local stack = (type(fnDebugStack) == "function") and (fnDebugStack(2, 8, 8) --[[@as string?]]) or nil
    local log = TT.errorLog
    if (type(log) == "table") then
        if (#log >= 15) then
            table.remove(log, 1)
        end
        log[#log + 1] = {
            time = now,
            subsystem = subsystem or "General",
            message = text,
            context = context and tostring(context) or nil,
            stack = stack,
        }
    end
end

---@param subsystem string?
---@param message TacoTipValue?
---@param context TacoTipValue?
function TT:RecordWarning(subsystem, message, context)
    if (message == nil) then
        return
    end
    local text = tostring(message)
    local now = (type(GetTime) == "function") and GetTime() or 0
    -- Lifetime total. The log is capped at 30 and drops the oldest entry, so
    -- #warningLog alone would UNDERSTATE the warnings a session actually hit --
    -- exactly the "the report hid a warning" failure this counter prevents.
    TT.totalWarnings = (TT.totalWarnings or 0) + 1
    local fnDebugStack = rawget(_G, "debugstack") --[[@as function?]]
    local stack = (type(fnDebugStack) == "function") and (fnDebugStack(2, 6, 6) --[[@as string?]]) or nil
    local log = TT.warningLog
    if (type(log) == "table") then
        if (#log >= 30) then
            table.remove(log, 1)
        end
        log[#log + 1] = {
            time = now,
            subsystem = subsystem or "Warning",
            message = text,
            context = context and tostring(context) or nil,
            stack = stack,
        }
    end
end

-- Per-API tally of refused secret arguments. A refusal is an immediate Lua
-- error from an AllowedWhenUntainted function; the boundary helpers pcall it and
-- read the throw as "secret". Counting it here answers the question the error
-- text cannot: WHICH gate fired, and how often. Keys are literal names, never a
-- value, so the tally itself cannot touch a secret.
---@param api string?
function TT:NoteSecretRefusal(api)
    if (type(api) ~= "string") then return end
    local ev = TT.ev
    local tally = ev.secretRefused --[[@as table<string, integer>?]]
    if (type(tally) ~= "table") then
        tally = {}
        ev.secretRefused = tally
    end
    ---@cast tally table<string, integer>
    tally[api] = (tally[api] or 0) + 1
end

-- Read-only snapshot of the client's active add-on restriction classes. This is
-- state, not a secret: it answers "was this hover inside combat / an encounter /
-- a restricted map" in the report. Feature-detected and secret-safe throughout;
-- returns "not exposed" when the client has no C_RestrictedActions.
local RESTRICTION_NAMES = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map" }
local restrictionSnapshotCache = {}

---@return string
function TT:RestrictionSnapshot()
    local ra = _G.C_RestrictedActions
    local restrictionEnum = _G.Enum and Enum.AddOnRestrictionType
    if (type(ra) ~= "table" or type(ra.IsAddOnRestrictionActive) ~= "function"
            or type(restrictionEnum) ~= "table") then
        return "not exposed"
    end
    local code = 0
    local count = 0
    for i = 1, #RESTRICTION_NAMES do
        local value = restrictionEnum[RESTRICTION_NAMES[i]] --[[@as integer?]]
        if (value ~= nil) then
            local okActive, active = pcall(ra.IsAddOnRestrictionActive, value)
            local digit = 2
            if (okActive) then
                if (isSecretValue(active)) then
                    digit = 2
                elseif (active == true) then
                    digit = 1
                else
                    digit = 0
                end
            end
            code = code * 3 + digit
            count = count + 1
        end
    end
    if (count == 0) then return "not exposed" end
    local key = count * 1000 + code
    local cached = restrictionSnapshotCache[key]
    if (cached) then
        return cached
    end
    local parts = {}
    for i = 1, #RESTRICTION_NAMES do
        local value = restrictionEnum[RESTRICTION_NAMES[i]] --[[@as integer?]]
        if (value ~= nil) then
            local okActive, active = pcall(ra.IsAddOnRestrictionActive, value)
            local stateText = "?"
            if (okActive) then
                if (isSecretValue(active)) then
                    stateText = "?"
                elseif (active == true) then
                    stateText = "on"
                else
                    stateText = "off"
                end
            end
            parts[#parts + 1] = RESTRICTION_NAMES[i] .. "=" .. stateText
        end
    end
    if (#parts == 0) then return "not exposed" end
    local formatted = table.concat(parts, ", ")
    restrictionSnapshotCache[key] = formatted
    return formatted
end

local PORTRAIT_TRACE_MAX = 32
TT.portraitTrace = TT.portraitTrace or {}

---@param val TacoTipValue?
---@return string
local function safeDiagValue(val)
    if (type(val) == "nil") then
        return "nil"
    end
    if (isSecretValue(val)) then
        return "<secret>"
    end
    return tostring(val)
end

---@param op string?
---@param reason string?
---@param tooltip table?
---@param portrait (PlayerModel|Texture)?
---@param extra table?
local function recordPortraitTrace(op, reason, tooltip, portrait, extra)
    if (not tooltip or (tooltip ~= GameTooltip and not tooltip.TacoTipPortrait3D and not tooltip.TacoTipPortrait)) then
        return
    end
    local ring = TT.portraitTrace
    if (type(ring) ~= "table") then
        ring = {}
        TT.portraitTrace = ring
    end
    local head = (ring._head or 0) % PORTRAIT_TRACE_MAX + 1
    ring._head = head
    ring._count = math.min(PORTRAIT_TRACE_MAX, (ring._count or 0) + 1)
    ring._seq = (ring._seq or 0) + 1

    local entry = ring[head] --[[@as table?]]
    if (type(entry) ~= "table") then
        entry = {}
        ring[head] = entry
    end
    ---@cast entry table
    local ttShown = false
    if (tooltip.IsShown) then
        local okS, sVal = pcall(tooltip.IsShown, tooltip)
        ttShown = (okS and not isSecretValue(sVal) and sVal == true) and true or false
    end
    local p3 = rawget(tooltip, "TacoTipPortrait3D") --[[@as PlayerModel?]]
    if (type(p3) ~= "table") then p3 = nil end
    local p2 = rawget(tooltip, "TacoTipPortrait") --[[@as Texture?]]
    if (type(p2) ~= "table") then p2 = nil end
    local p3Shown = false
    if (p3 and p3.IsShown) then
        local ok3, v3 = pcall(p3.IsShown, p3)
        p3Shown = (ok3 and not isSecretValue(v3) and v3 == true) and true or false
    end
    local p3Vis = false
    if (p3 and p3.IsVisible) then
        local okV, vVis = pcall(p3.IsVisible, p3)
        p3Vis = (okV and not isSecretValue(vVis) and vVis == true) and true or false
    end
    local p2Shown = false
    if (p2 and p2.IsShown) then
        local ok2, v2 = pcall(p2.IsShown, p2)
        p2Shown = (ok2 and not isSecretValue(v2) and v2 == true) and true or false
    end
    local state = rawget(tooltip, "_tacoTipState") --[[@as tacoTipTooltipState?]]

    entry.seq = ring._seq
    entry.time = (type(GetTime) == "function") and GetTime() or 0
    entry.op = tostring(op or "?")
    entry.reason = reason and tostring(reason) or nil
    entry.tooltip = (tooltip.GetName and tooltip:GetName()) or "tooltip"
    entry.ttShown = ttShown
    entry.p3Shown = p3Shown
    entry.p3Vis = p3Vis
    entry.p2Shown = p2Shown
    entry.uVis = (extra and extra.uVis ~= nil) and (extra.uVis == true) or nil
    entry.curGUID = safeDiagValue(state and state.currentUnitGUID)
    entry.prevKey = safeDiagValue(extra and extra.prevKey or (portrait and portrait.tacoTipModelKey))
    entry.newKey = safeDiagValue(extra and extra.newKey)
    entry.unit = safeDiagValue(extra and extra.unit)
    entry.keepModel = extra and extra.keepModel and true or false
    entry.retainModel = extra and extra.retainModel and true or false
    entry.outcome = extra and extra.outcome and tostring(extra.outcome) or nil
end

---@return table[]
local function getPortraitTraceEntries()
    local ring = TT.portraitTrace
    local out = {}
    if (type(ring) ~= "table") then
        return out
    end
    local count = ring._count or 0
    local head = ring._head or 0
    if (count > 0 and head > 0) then
        local startOffset = count - 1
        for offset = startOffset, 0, -1 do
            local idx = ((head - 1 - offset) % PORTRAIT_TRACE_MAX) + 1
            local e = ring[idx] --[[@as table?]]
            if (type(e) == "table") then
                out[#out + 1] = e
            end
        end
    else
        for i = 1, #ring do
            if (type(ring[i]) == "table") then
                out[#out + 1] = ring[i]
            end
        end
    end
    return out
end

function TT:ClearDiagnosticLogs()
    TT.errorLog = {}
    TT.warningLog = {}
    TT.portraitTrace = {}
    TT.totalWarnings = 0
    TT.totalErrorsCaught = 0
    TT.lastTooltipError = nil
    reportedErrors = {}
    TT.unresolvedSamples = nil
    TT.unresolvedSampleCount = 0
    if (TT.ev) then
        TT.ev.pipelineErrorsSuppressed = 0
        TT.ev.resolveTooltipUnitFailed = 0
        TT.ev.unitUnresolved = 0
        TT.ev.unitRestricted = 0
        TT.ev.unitRestrictedRecovered = 0
        TT.ev.portraitSetFailed = 0
        TT.ev.portraitSetAttempts = 0
        TT.ev.portraitSetSucceeded = 0
        TT.ev.portraitCanSetFalse = 0
        TT.ev.portraitKeyHits = 0
        TT.ev.portrait2DSets = 0
        TT.ev.portraitClearModelCalls = 0
        TT.ev.portraitOnHideRan = 0
        TT.ev.portraitOnHideSkipped = 0
        TT.ev.portraitOnClearSkipped = 0
    end
end

---@param message TacoTipValue?
local function handlePipelineError(message)
    if (message == nil) then
        return
    end
    local text = tostring(message)
    TT:RecordError("Pipeline", text)
    if (not reportedErrors[text]) then
        reportedErrors[text] = true
        if (defaultErrorHandler) then
            defaultErrorHandler(text)
        end
    else
        TT.ev.pipelineErrorsSuppressed = (TT.ev.pipelineErrorsSuppressed or 0) + 1
    end
end

---@param fn function
---@param ... TacoTipValue?
---@return boolean, ...TacoTipValue?
local function safeCall(fn, ...)
    ---@type boolean, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?
    local ok, r1, r2, r3, r4 = xpcall(fn, handlePipelineError, ...)
    return ok, r1, r2, r3, r4
end

-- Calls a widget method and, if it raises, re-raises with the call site named.
--
-- A C API argument error ("... must be the name of an existing scale") carries no
-- Lua stack, so the handler receives the message with nothing identifying which
-- call produced it. Every string-taking call in the tooltip render path goes
-- through here, so one reported message names the exact call and argument class
-- instead of forcing a bisect through the whole pipeline.
---@param label string
---@param obj table?
---@param method string
---@param ... TacoTipValue?
---@return TacoTipValue?
local function callLabeled(label, obj, method, ...)
    local fn = (obj and obj[method]) --[[@as function?]]
    if (type(fn) ~= "function") then
        return nil
    end
    ---@type boolean, TacoTipValue?
    local ok, err = pcall(fn, obj, ...)
    if (not ok) then
        error(label .. "/" .. method .. ": " .. tostring(err), 0)
    end
    return err
end

-- Modern tooltip templates (GameTooltipTemplate -> TooltipBackdropTemplate)
-- attach a NineSlice child frame that renders the actual backdrop.
-- SetBackdrop/SetBackdropBorderColor on the parent has NO visual effect when
-- NineSlice renders the backdrop. The apply-backdrop functions below detect
-- the NineSlice child at runtime and use NineSlice:SetBorderColor/
-- SetCenterColor directly. This early Mixin provides a fallback for any
-- client whose tooltip template lacks NineSlice.
do
    -- The signal has to be NineSlice, NOT SetBackdrop. On Retail and WoW
    -- Forever the tooltip template is SharedTooltipArtTemplate, which provides
    -- a NineSlice child and does NOT mix in BackdropTemplateMixin -- so
    -- GameTooltip.SetBackdrop is nil there even though the tooltip renders
    -- correctly. Testing SetBackdrop therefore ran this Mixin on precisely the
    -- two clients that must not have it, grafting 16 unused backdropInfo-based
    -- methods (SetBackdrop, SetBackdropColor, ApplyBackdrop, ClearBackdrop, ...)
    -- onto the live GameTooltip. Require BOTH "no NineSlice" and "no
    -- SetBackdrop" so it only fires for a genuinely legacy template.
    local needsMixin = _G.GameTooltip
        and not _G.GameTooltip.NineSlice
        and _G.BackdropTemplateMixin
        and not _G.GameTooltip.SetBackdrop
    if (needsMixin and _G.Mixin) then
        Mixin(_G.GameTooltip, _G.BackdropTemplateMixin)
    end
    stage("backdrop-mixin")
end

-- UnitIsOtherPlayersPet carries SecretWhenUnitIdentityRestricted, so on a
-- restricted unit the answer is a secret BOOLEAN and the caller's
-- `safeUnitIsUnit(...) or isOtherPlayersPet(...)` is a boolean test on it.
-- Unknown reads as "not another player's pet" -- the pet branch is skipped, which
-- is the safe direction (it only chooses which label to print).
---@param unit string?
---@return boolean
local function isOtherPlayersPet(unit)
    if (type(unit) == "nil" or isSecretValue(unit)
            or type(_G.UnitIsOtherPlayersPet) ~= "function") then
        return false
    end
    local ok, isPet = pcall(_G.UnitIsOtherPlayersPet, unit)
    if (not ok or isSecretValue(isPet)) then
        return false
    end
    return isPet == true
end

---@class TacoTipPowerBar : StatusBar
---@field updateTicker table?
---@field _tacoTipUnit string?
---@field Update (fun(self: TacoTipPowerBar, unit?: string))?
---@field bg Texture?
---@field _tacoTipLastShown number?
---@field _tacoTipAnchorY number?

local function stopPowerBarTicker()
    if (TacoTipPowerBar) then
        if (TacoTipPowerBar.updateTicker) then
            TacoTipPowerBar.updateTicker:Cancel()
            TacoTipPowerBar.updateTicker = nil
        end
        if (TacoTipPowerBar.UnregisterAllEvents) then
            TacoTipPowerBar:UnregisterAllEvents()
        end
        -- UnregisterAllEvents dropped the per-unit subscriptions; the next show
        -- must register them again even for the same unit token.
        TacoTipPowerBar._tacoTipUnit = nil
    end
end

---@param button Button?
---@param enabled boolean?
local function setButtonEnabled(button, enabled)
    if (not button) then
        return
    end
    if (enabled) then
        button:Enable()
    else
        button:Disable()
    end
end

local function refreshOptionsUI()
    if (TT and TT.RefreshOptionsUI) then
        TT:RefreshOptionsUI()
    end
end

local function registerSharedMediaCallbacks()
    if (TT and not TT._sharedMediaCallbacksRegistered and LibStub) then
        local media = LibStub("LibSharedMedia-3.0", true)
        if (media and media.RegisterCallback) then
            media.RegisterCallback(TT, "LibSharedMedia_Registered", function(...)
                local mediatype = select(2, ...) --[[@as string?]]
                if (mediatype == "font" or mediatype == "statusbar" or mediatype == "background" or mediatype == "border") then
                    if (TT.InvalidateResolvedMediaCache) then
                        TT:InvalidateResolvedMediaCache()
                    end
                    refreshOptionsUI()
                end
            end)
            TT._sharedMediaCallbacksRegistered = true
        end
    end
end

local specializationIconCache = {}

local colorCodeCache = {}
---@param r number?
---@param g number?
---@param b number?
---@return string
local function makeColorCode(r, g, b)
    local floor = math.floor
    local ir = floor((r or 1) * 255)
    if (ir < 0) then ir = 0 elseif (ir > 255) then ir = 255 end
    local ig = floor((g or 1) * 255)
    if (ig < 0) then ig = 0 elseif (ig > 255) then ig = 255 end
    local ib = floor((b or 1) * 255)
    if (ib < 0) then ib = 0 elseif (ib > 255) then ib = 255 end
    local key = ir * 65536 + ig * 256 + ib
    local cached = colorCodeCache[key]
    if (not cached) then
        cached = string.format("|cFF%02x%02x%02x", ir, ig, ib)
        colorCodeCache[key] = cached
    end
    return cached
end

---@param text string?
---@param r number?
---@param g number?
---@param b number?
---@return string
local function colorizeText(text, r, g, b)
    if (not text or text == "") then
        return text or ""
    end
    return string.format("%s%s|r", makeColorCode(r, g, b), text)
end

local classIconMarkupCache = {}
---@param class string?
---@return string
local function getClassIconMarkup(class)
    if (not class or not GetClassAtlas) then
        return ""
    end
    if (isSecretValue(class)) then
        return ""
    end
    local size = (TacoTipConfig and TacoTipConfig.class_icon_size) or 20
    local sizeCache = classIconMarkupCache[size]
    if (not sizeCache) then
        sizeCache = {}
        classIconMarkupCache[size] = sizeCache
    end
    local cached = sizeCache[class] ---@type string?
    if (cached ~= nil) then
        return cached
    end
    local okAtlas, atlas = pcall(GetClassAtlas, class)
    if (okAtlas and atlas and not isSecretValue(atlas)) then
        if (atlas ~= "") then
            local markup = string.format("|A:%s:%d:%d|a", atlas, size, size)
            sizeCache[class] = markup
            return markup
        end
    end
    sizeCache[class] = ""
    return ""
end

---@param self TacoTipNamespace|string?
---@param class string?
---@return string
TT.GetClassIconMarkup = function(self, class)
    if (class == nil and type(self) == "string") then
        class = self
    end
    return getClassIconMarkup(class)
end

---@class TacoTipRGBColor
---@field r number
---@field g number
---@field b number
---@field colorStr? string

---@type TacoTipRGBColor
local SHAMAN_BLUE_COLOR = { r = 0.0, g = 0.44, b = 0.87, colorStr = "ff0070de" }

---@param class (string|table)?
---@param optClass string?
---@return TacoTipRGBColor?
local function getClassColor(class, optClass)
    if (type(class) == "table" and optClass) then
        class = optClass
    end
    if (not class or isSecretValue(class)) then
        return nil
    end
    if (class == "SHAMAN" and (not TacoTipConfig or TacoTipConfig.shaman_blue ~= false)) then
        return SHAMAN_BLUE_COLOR
    end
    local color = CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class] --[[@as TacoTipRGBColor?]]
    if (not color and RAID_CLASS_COLORS) then
        color = RAID_CLASS_COLORS[class] --[[@as TacoTipRGBColor?]]
    end
    return color
end

TT.GetClassColor = getClassColor

---@param tooltip table?
local function clearTooltipPlayerClassColor(tooltip)
    if (tooltip) then
        tooltip.TacoTipPlayerClassColor = nil
    end
end

---@param tooltip table?
local function clearTooltipGuildLine(tooltip)
    if (tooltip and tooltip.TacoTipGuildLineIndex) then
        local left = getTooltipLeftLine(tooltip, tooltip.TacoTipGuildLineIndex)
        -- Blank the line ONLY if it is still ours. The index is remembered
        -- across hovers, but any other addon adding a line to the tooltip --
        -- Baganator's tracked item amount, Details' ilvl -- shifts every index
        -- after it, so line 2 of an item tooltip is not the guild line this
        -- index was recorded for. Blanking it unconditionally erased the other
        -- addon's line instead, reported as "item amounts break on the second
        -- mouseover". The text is the only proof of ownership we have.
        local leftText = (left and left.GetText) and left:GetText() or nil
        if (left and left.SetText and safeEquals(leftText, tooltip.TacoTipGuildLineText)) then
            left:SetText()
        end
        tooltip.TacoTipGuildLineIndex = nil
        tooltip.TacoTipGuildLineText = nil
    end
end

---@param tooltip table?
local function clearTooltipLevelColorLine(tooltip)
    if (tooltip and tooltip.TacoTipLevelColorLineIndex) then
        local left = getTooltipLeftLine(tooltip, tooltip.TacoTipLevelColorLineIndex)
        local leftText = (left and left.GetText) and left:GetText() or nil
        if (left and left.SetText and safeEquals(leftText, tooltip.TacoTipLevelColorLineText)) then
            left:SetText()
        end
        tooltip.TacoTipLevelColorLineIndex = nil
        tooltip.TacoTipLevelColorLineText = nil
    end
end

---@param tooltip table?
---@param unit string?
---@return table?
local function storeTooltipPlayerClassColor(tooltip, unit)
    if (not tooltip) then
        return nil
    end
    -- Any unit we cannot resolve to a real player must invalidate the cached
    -- class color.  Returning the stale cache here is what let a previous
    -- player's class color bleed onto an enemy tooltip during frame recycle.
    if (not unit or not safeUnitExists(unit) or not safeUnitIsPlayer(unit)) then
        clearTooltipPlayerClassColor(tooltip)
        return nil
    end

    local okC, _, class = pcall(UnitClass, unit)
    if (not okC or not class or isSecretValue(class)) then
        clearTooltipPlayerClassColor(tooltip)
        return nil
    end
    local classColor = getClassColor(class)
    if (not classColor) then
        clearTooltipPlayerClassColor(tooltip)
        return nil
    end

    local cachedColor = tooltip._tacoTipClassColorTable --[[@as TacoTipRGBColor?]]
    if (not cachedColor) then
        cachedColor = { r = 1, g = 1, b = 1 }
        tooltip._tacoTipClassColorTable = cachedColor
    end
    cachedColor.r, cachedColor.g, cachedColor.b = classColor.r, classColor.g, classColor.b
    tooltip.TacoTipPlayerClassColor = cachedColor
    return cachedColor
end

---@param tooltip table?
---@param unit string?
---@return number, number, number, boolean
local function getTooltipPlayerClassColor(tooltip, unit)
    local cachedColor = storeTooltipPlayerClassColor(tooltip, unit) --[[@as { r: number, g: number, b: number }?]]
    if (cachedColor) then
        return cachedColor.r --[[@as number]], cachedColor.g --[[@as number]], cachedColor.b --[[@as number]], true
    end
    return 1, 1, 1, false
end

local questDifficultyColorCache = {}
local lastPlayerLevel = nil
-- Per-render memo: onTooltipSetUnit runs both colorizeUnitLevelLine and
-- _formatPlayerIdentityAndIcons for the same unit in one render, and each
-- calls getHostileDifficultyColor. One result per render is reused instead of
-- repeating the UnitCanAttack/UnitIsPlayer/UnitLevel chain.
local hostileColorRenderSeq = 0
local hostileColorMemoSeq = nil
local hostileColorMemoUnit = nil
local hostileColorMemoColor = nil
---@param unit string?
---@return table?
local function getHostileDifficultyColor(unit)
    local GetQuestDifficultyColor = _G.GetQuestDifficultyColor
    -- UnitCanAttack / UnitIsPlayer / UnitLevel below all declare
    -- SecretArguments = "AllowedWhenUntainted": a secret token is refused at the
    -- call, before any pcall around it can protect the answer. A token the
    -- caller cannot name gets no colour treatment -- the line keeps whatever
    -- colour the client gave it.
    if (type(unit) == "nil" or isSecretValue(unit) or type(GetQuestDifficultyColor) ~= "function") then
        return nil
    end
    if (hostileColorMemoSeq ~= nil and hostileColorMemoSeq == hostileColorRenderSeq
            and hostileColorMemoUnit == unit) then
        return hostileColorMemoColor
    end

    if (type(UnitCanAttack) == "function" and type(UnitIsPlayer) == "function") then
        local okAtk, canAtk = pcall(UnitCanAttack, "player", unit)
        local okPlr, isPlr = pcall(UnitIsPlayer, unit)
        -- The pcall protects the CALL, not the answer: `canAtk == false` below is a
        -- COMPARISON, and a comparison on a secret boolean raises. The generated
        -- docs annotate UnitCanAttack's return as a plain bool at this pin, but
        -- Forever beta reports list it among the values that can arrive secret,
        -- and a guard is a no-op when the annotation is right while it is a save
        -- when it is not -- so the answer is tested before it is compared.
        if (okAtk and not isSecretValue(canAtk) and canAtk == false
                and okPlr and not isSecretValue(isPlr) and isPlr == true) then
            hostileColorMemoSeq = hostileColorRenderSeq
            hostileColorMemoUnit = unit
            hostileColorMemoColor = nil
            return nil
        end
    end

    local okPLvl, rawPLvl = pcall(UnitLevel, "player")
    local playerLvl = (okPLvl and rawPLvl and not isSecretValue(rawPLvl)) and rawPLvl or 1
    if (playerLvl ~= lastPlayerLevel) then
        questDifficultyColorCache = {}
        lastPlayerLevel = playerLvl
    end

    local okLvl, rawLvl = pcall(UnitLevel, unit)
    local level = (okLvl and not isSecretValue(rawLvl)) and rawLvl or nil
    local targetLevel = (level and level > 0) and level or (playerLvl + 10)
    local cachedColor = questDifficultyColorCache[targetLevel] --[[@as TacoTipRGBColor|false|nil]]
    if (cachedColor == nil) then
        cachedColor = GetQuestDifficultyColor(targetLevel) or false
        questDifficultyColorCache[targetLevel] = cachedColor
    end
    local result = (cachedColor ~= false and cachedColor) or nil
    hostileColorMemoSeq = hostileColorRenderSeq
    hostileColorMemoUnit = unit
    hostileColorMemoColor = result
    return result
end

---@param tooltip table?
---@param unit string?
---@param textLine string?
---@param lineIndex integer?
---@return string?
local function colorizeUnitLevelLine(tooltip, unit, textLine, lineIndex)
    -- The token guard is local as well as in getHostileDifficultyColor: both
    -- UnitLevel calls on this unit below declare
    -- SecretArguments = "AllowedWhenUntainted".
    if (type(unit) == "nil" or isSecretValue(unit) or not textLine or isSecretValue(textLine) or textLine == "") then
        return textLine
    end

    local color = getHostileDifficultyColor(unit)
    if (not color) then
        return textLine
    end

    local okLvl, rawLvl = pcall(UnitLevel, unit)
    local level = (okLvl and not isSecretValue(rawLvl)) and rawLvl or nil
    local levelToken = (level and level > 0) and tostring(level) or "??"
    local coloredLevel = colorizeText(levelToken, color.r, color.g, color.b)

    if (tooltip and lineIndex) then
        tooltip.TacoTipLevelColorLineIndex = lineIndex
        tooltip.TacoTipLevelColorLineText = coloredLevel
    end

    if (level and level > 0) then
        return (string.gsub(textLine, levelToken, coloredLevel, 1))
    end

    return (string.gsub(textLine, "%?%?", coloredLevel, 1))
end

-- Specialization icon texture overlay. MODERN CLIENTS ONLY.
--
-- On Retail and WoW Forever the specialization icon is a fileID, and a |T
-- escape accepts only a texture path or an atlas, so the icon is drawn with a
-- Texture instead (Texture:SetTexture takes a fileID or a path -- this is what
-- Blizzard does via SetItemButtonTexture).
--
-- The Classic path is untouched: formatSpecializationText still resolves the
-- icon with the original lookup below and inlines it as a |T escape.
---@param tooltip table?
---@return Texture?
local function getOrCreateSpecIconFrame(tooltip)
    if (not tooltip) then
        return nil
    end
    if (tooltip.TacoTipSpecIcon) then
        return tooltip.TacoTipSpecIcon --[[@as Texture]]
    end
    -- :CreateTexture(), NOT CreateFrame("Texture", ...). "Texture" is a widget
    -- type, not a frame type, so CreateFrame rejects it outright:
    --   CreateFrame: Unknown frame type 'Texture'
    -- That threw on every unit tooltip on Retail and WoW Forever -- the only two
    -- clients that take this overlay path, since useIconOverlay is Retail/Forever
    -- only -- and because it fired inside the tooltip hook it aborted the rest of
    -- the enhancement, so nothing at all was added. Classic never reached it.
    local tex = tooltip:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
    tex:SetSize(14, 14)
    tex:SetPoint("RIGHT", tooltip, "LEFT", -2, 0)
    -- Frame level is a FRAME method, and on Retail / WoW Forever a Texture is a
    -- Region, not a Frame. SetSize and SetPoint above are Region methods and work
    -- there; SetFrameLevel simply does not exist, so calling it raised
    -- "attempt to call a nil value" on every unit tooltip. Confirmed in game:
    -- lines above this one execute, this one throws.
    --
    -- Only Texture is affected. PlayerModel, Frame and Button are Frames on every
    -- client, which is why the other SetFrameLevel call sites in this file are
    -- safe. This overlay is modern-clients-only in any case, so the guarded
    -- branch changes nothing on the Classic family.
    --
    -- On modern clients the texture keeps the ARTWORK draw layer CreateTexture
    -- already gave it, which is the Region-side equivalent of the frame level the
    -- Classic branch sets.
    if (tex.SetFrameLevel) then
        tex:SetFrameLevel((tooltip.GetFrameLevel and tooltip:GetFrameLevel()) or 1)
    end
    tex:Hide()
    tooltip.TacoTipSpecIcon = tex
    return tex
end

---@param tooltip table?
---@param icon (number|string)?
local function applySpecializationIcon(tooltip, icon)
    if (not icon or isSecretValue(icon)) then
        -- Do not create the frame just to hide it: the Classic family never uses
        -- the overlay, and creating it there would be a behaviour change.
        if (tooltip and tooltip.TacoTipSpecIcon) then
            tooltip.TacoTipSpecIcon:Hide()
        end
        return
    end
    local tex = getOrCreateSpecIconFrame(tooltip)
    if (not tex) then
        return
    end
    -- pcall: SetTexture is secret-argument-gated on Retail for tainted values.
    local ok = pcall(tex.SetTexture, tex, icon)
    if (not ok) then
        tex:Hide()
        return
    end
    tex:ClearAllPoints()
    tex:SetPoint("RIGHT", tooltip, "LEFT", -2, 0)
    tex:Show()
end

-- Returns the raw icon value (a texture path or a fileID) for a specialization
-- index, or nil. Delegates to the library, which owns the per-client query
-- form and the cache. MODERN CLIENTS ONLY -- the library hard-gates on family.
---@param specIndex integer?
---@param groupIndex integer?
---@param isInspect boolean?
---@param target string?
---@return (number|string)?
local function getModernSpecializationIcon(specIndex, groupIndex, isInspect, target)
    if (not specIndex or not CI or not CI.GetModernSpecializationIcon) then
        return nil
    end
    local ok, icon = pcall(CI.GetModernSpecializationIcon, CI, specIndex, groupIndex, isInspect, target)
    if (not ok) then
        return nil
    end
    return icon
end

TT.GetModernSpecializationIcon = getModernSpecializationIcon

-- Original, known-working Classic icon lookup. Left exactly as it was.
---@param class string?
---@param specIndex integer?
---@return (number|string)?
local function getSpecializationIcon(class, specIndex)
    if (not class or not specIndex) then
        return nil
    end

    local cacheKey = class .. ":" .. tostring(specIndex)
    if (specializationIconCache[cacheKey] ~= nil) then
        return specializationIconCache[cacheKey] or nil
    end

    local bestTexture, bestTier = nil, -1
    for talentIndex = 1, 40 do
        local ok, name, iconTexture, tier, _, _, _, isExceptional = pcall(CI.GetTalentInfoByClass, CI, class, specIndex,
            talentIndex)
        if (not ok) then
            break
        end
        if (name and iconTexture) then
            if (isExceptional) then
                specializationIconCache[cacheKey] = iconTexture
                return iconTexture
            end
            if ((tier or 0) >= bestTier) then
                bestTexture = iconTexture
                bestTier = tier or 0
            end
        end
    end

    specializationIconCache[cacheKey] = bestTexture or false
    return bestTexture
end

-- engineName / engineIcon are the values the client itself reports for this
-- unit's active specialization. On Retail and WoW Forever they are already
-- localized, so they take priority over the library's built-in English
-- spec_table; on the Classic family they are nil and the table is used.
---@param class string?
---@param specIndex integer?
---@param p1 number?
---@param p2 number?
---@param p3 number?
---@param dim boolean?
---@param engineName string?
---@param engineIcon (number|string)?
---@param forcePoints boolean?
---@return string?
local function formatSpecializationText(class, specIndex, p1, p2, p3, dim, engineName, engineIcon, forcePoints)
    local specName
    if (engineName and not isSecretValue(engineName)) then
        if (engineName ~= "") then
            specName = engineName
        end
    end
    if (not specName and not isForever and class and not isSecretValue(class) and specIndex and not isSecretValue(specIndex)) then
        specName = CI:GetSpecializationName(class, specIndex, true)
    end
    if (not specName or isSecretValue(specName)) then
        return nil
    end

    local iconTexture = engineIcon
    if (not iconTexture or isSecretValue(iconTexture)) then
        if (class and specIndex and not isSecretValue(class) and not isSecretValue(specIndex)) then
            iconTexture = getSpecializationIcon(class, specIndex)
        else
            iconTexture = nil
        end
    end
    local iconText = ""
    if (iconTexture and not isSecretValue(iconTexture)) then
        iconText = string.format("|T%s:14:14:0:0:64:64:4:60:4:60|t ", tostring(iconTexture))
    end
    local classColor = (class and not isSecretValue(class)) and getClassColor(class) or nil
    local coloredName
    if (dim) then
        coloredName = colorizeText(specName, 0.50, 0.50, 0.50)
    else
        coloredName = classColor and colorizeText(specName, classColor.r, classColor.g, classColor.b) or specName
    end
    local isClassicFamily = CI and CI.IsClassic and (CI:IsClassic() or CI:IsTBC() or CI:IsWotlk())
    local hasPoints = false
    if (p1 and p2 and p3 and not isSecretValue(p1) and not isSecretValue(p2) and not isSecretValue(p3)) then
        if (type(p1) == "number" and type(p2) == "number" and type(p3) == "number") then
            if (p1 > 0 or p2 > 0 or p3 > 0 or isClassicFamily or forcePoints) then
                hasPoints = true
            end
        end
    end
    if (hasPoints) then
        return string.format("%s%s [%d/%d/%d]", iconText, coloredName, p1, p2, p3)
    else
        return string.format("%s%s", iconText, coloredName)
    end
end

---@param self TacoTipNamespace?
---@param class string?
---@param specIndex integer?
---@param p1 integer?
---@param p2 integer?
---@param p3 integer?
---@param dim boolean?
---@param engineName string?
---@param engineIcon (number|string)?
---@param forcePoints boolean?
---@return string?
TT.GetFormattedSpecializationText = function(self, class, specIndex, p1, p2, p3, dim, engineName, engineIcon,
                                             forcePoints)
    return formatSpecializationText(class, specIndex, p1, p2, p3, dim, engineName, engineIcon, forcePoints)
end

---@param tooltip table?
---@return (PlayerModel|Texture)?
local function ensureTooltipPortrait(tooltip)
    if (not tooltip) then
        return nil
    end
    local use3D = TacoTipConfig.tooltip_portrait_3d
    if (use3D) then
        if (not tooltip.TacoTipPortrait3D) then
            local ok, model = pcall(CreateFrame, "PlayerModel", nil, tooltip)
            if (ok and model) then
                tooltip.TacoTipPortrait3D = model
                local lvl = 1
                if (type(tooltip.GetFrameLevel) == "function") then
                    local okLvl, rawLvl = pcall(tooltip.GetFrameLevel, tooltip)
                    if (okLvl and type(rawLvl) == "number" and not isSecretValue(rawLvl)) then
                        lvl = rawLvl
                    end
                end
                tooltip.TacoTipPortrait3D:SetFrameLevel(lvl + 1)
                tooltip.TacoTipPortrait3D:EnableMouse(false)
                if (type(model.SetKeepModelOnHide) == "function") then
                    pcall(model.SetKeepModelOnHide, model, true)
                end
                if (type(model.SetScript) == "function") then
                    ---@param self TacoTipPortraitModel
                    pcall(model.SetScript, model, "OnModelLoaded", function(self)
                        if (type(self.RefreshCamera) == "function") then
                            pcall(self.RefreshCamera, self)
                        end
                        local zoom = (TacoTipConfig and TacoTipConfig.tooltip_portrait_zoom) or 0.7
                        pcall(self.SetPortraitZoom, self, zoom)
                        self._tacoTipZoom = zoom
                    end)
                end
                -- No OnUpdate. It used to run every 0.05s forever, on every
                -- tooltip frame, for one job: copying the parent's alpha. The
                -- portrait no longer mirrors the tooltip's alpha, so the script
                -- had nothing left to do and was pure per-frame cost.
            end
        end
        if (tooltip.TacoTipPortrait3D) then
            if (tooltip.TacoTipPortrait) then
                tooltip.TacoTipPortrait:Hide()
            end
            return tooltip.TacoTipPortrait3D --[[@as PlayerModel]]
        end
    end
    if (not tooltip.TacoTipPortrait) then
        tooltip.TacoTipPortrait = tooltip:CreateTexture(nil, "ARTWORK")
        tooltip.TacoTipPortrait:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        if (TT.SnapTextureToPixelGrid) then
            TT:SnapTextureToPixelGrid(tooltip.TacoTipPortrait)
        end
    end
    if (tooltip.TacoTipPortrait3D) then
        tooltip.TacoTipPortrait3D:Hide()
    end
    return tooltip.TacoTipPortrait --[[@as Texture]]
end

-- Line 1 is the NAME (player on a unit tooltip, item on an item tooltip); the
-- rest is body. This used to apply one size to every line, flattening the name
-- to body size.
local TOOLTIP_NAME_FONT_SIZE_DELTA = 2

-- The face ONE tooltip line should be drawn with.
--
-- applyTooltipFonts applies a single path to every line, which is right for the
-- addon's own rows but not for the client's header: a name or a guild name is
-- the hovered player's data, so it can be in a script the resolved face has no
-- glyphs for (a Russian guild name on a roman client renders one box per
-- character). textures.lua owns the coverage table and the bundled faces; this
-- only feeds it the line's text.
--
-- The text is read from the FontString, so it can be a SECRET string on Forever
-- (an item tooltip's client rows carry secret line data). `find` on a secret
-- string raises, and a raise here would abort the rest of the appearance pass
-- (portrait, border, bars) for that render, so the secrecy test comes first --
-- and a text we may not read simply keeps the resolved face.
-- Remembered script masks, per unit GUID and line index.
--
-- A restricted tooltip may not be read, but the client still DRAWS it. So the
-- mask a line carried while it was readable (a bare number, derived from text
-- the addon was allowed to read) is kept, and the restricted pass re-uses it:
-- a Cyrillic guild name keeps its glyphs in instanced combat without a single
-- secret value being touched or compared.
TT._unitLineScript = TT._unitLineScript or {}
TT._unitLineScriptCount = TT._unitLineScriptCount or 0
local UNIT_LINE_SCRIPT_CAP = 256

---@param guid string?
---@param index integer
---@param mask integer
local function rememberUnitLineScript(guid, index, mask)
    if (type(guid) ~= "string" or type(index) ~= "number" or type(mask) ~= "number") then
        return
    end
    local store = TT._unitLineScript
    local lines = store[guid] --[[@as table<integer, integer>?]]
    if (not lines) then
        if ((TT._unitLineScriptCount or 0) >= UNIT_LINE_SCRIPT_CAP) then
            store = {}
            TT._unitLineScript = store
            TT._unitLineScriptCount = 0
        end
        lines = {}
        store[guid] = lines
        TT._unitLineScriptCount = (TT._unitLineScriptCount or 0) + 1
    end
    lines[index] = mask
end

---@param guid string?
---@return table<integer, integer>?
local function unitLineScriptMasks(guid)
    if (type(guid) ~= "string") then return nil end
    local store = TT._unitLineScript
    local lines = (store and store[guid]) --[[@as table<integer, integer>?]]
    if (type(lines) == "table") then
        return lines
    end
    return nil
end

-- Returns (face, readableMask). readableMask is the mask just measured from a
-- readable line; the caller threads it into the fallback font pick so that path
-- never reads or scans the same text a second time. It stays nil on the secret
-- and no-text paths, which therefore keep their existing bundled-locale
-- fallback behaviour (no mask was measured from text we could not read).
---@param basePath string
---@param line (FontString|Region)?
---@param index integer
---@param tooltip table?
---@return string, integer?
local function lineTooltipFont(basePath, line, index, tooltip)
    if (type(basePath) ~= "string" or basePath == "" or not line
            or type(line.GetText) ~= "function" or not TT.GetScriptFontPath
            or not TT.PickScriptFont or not TT.DetectScripts) then
        return basePath, nil
    end
    local text = line:GetText()
    if (type(text) ~= "string") then
        return basePath, nil
    end
    local state = getTooltipState(tooltip)
    local guid = state and state.currentUnitGUID
    if (isSecretValue(text)) then
        -- Unreadable now -- instanced combat, an encounter, a secret line. Use
        -- the mask this unit's line had the last time it WAS readable. Nothing
        -- here reads or compares the secret: only a cached number and a path
        -- from the addon's own table.
        local masks = unitLineScriptMasks(guid)
        return TT.PickScriptFont(basePath, masks and masks[index] or 0), nil
    end
    local mask = TT.DetectScripts(text) --[[@as integer]]
    if (mask ~= 0) then
        rememberUnitLineScript(guid, index, mask)
    end
    return TT.PickScriptFont(basePath, mask), mask
end

local applyTooltipFonts
do
    ---@param path string?
    ---@return string
    local function normalizeFontPath(path)
        if (type(path) ~= "string") then
            return ""
        end
        return string.lower((string.gsub(path, "/", "\\")))
    end

    -- Shared FontString font updater for GameTooltip and FriendsTooltip:
    -- 1) Verifies live GetFont() alongside _tacoTipFont so Blizzard C++ resets
    --    (SetText/AddLine/AddDoubleLine/ClearLines/SetFontObject) never leave a
    --    stale memo skipping SetFont.
    -- 2) If SetFont returns false (e.g. a Blizzard locale face absent on this
    --    client), retries with the bundled script fallback before caching.
    ---@param line (FontString|Region)?
    ---@param wantFont string?
    ---@param lineSize number
    ---@param wantFlags string?
    ---@param label string
    ---@param fallbackFont (string|fun(line: any, arg: any): string?)?
    ---@param fallbackArg any?
    ---@return boolean
    local function applyFontIfNeeded(line, wantFont, lineSize, wantFlags, label, fallbackFont, fallbackArg)
        if (not line or type(wantFont) ~= "string" or wantFont == "") then
            return false
        end
        -- wantNorm is shared by the live-GetFont check and the fallback check,
        -- but computed lazily: most lines take the SetFont path and need neither.
        local wantNorm
        local needsSet = (line._tacoTipFont ~= wantFont or line._tacoTipFontSize ~= lineSize)
        if (not needsSet and type(line.GetFont) == "function") then
            local okCur, curFont, curSize = pcall(line.GetFont, line)
            if (okCur and type(curFont) == "string" and not isSecretValue(curFont) and curFont ~= "") then
                -- Exact equality short-circuits the normalized compare: equal
                -- strings always normalize equal. This is the common case for
                -- pooled lines and avoids two transient strings per check.
                if (curFont ~= wantFont) then
                    wantNorm = normalizeFontPath(wantFont)
                    if (normalizeFontPath(curFont) ~= wantNorm) then
                        needsSet = true
                    end
                end
                if (math.abs((tonumber(curSize) or 0) - lineSize) > 0.5) then
                    needsSet = true
                end
            end
        end
        if (not needsSet) then
            return false
        end
        local appliedFont = wantFont
        ---@type boolean?
        local okFont
        if (wantFlags ~= nil) then
            okFont = callLabeled(label, line, "SetFont", appliedFont, lineSize, wantFlags) --[[@as boolean?]]
        else
            okFont = callLabeled(label, line, "SetFont", appliedFont, lineSize) --[[@as boolean?]]
        end
        if (okFont == false and fallbackFont ~= nil) then
            local resolvedFallback = type(fallbackFont) == "function"
                and fallbackFont(line, fallbackArg) or fallbackFont
            if (type(resolvedFallback) == "string" and resolvedFallback ~= "") then
                if (not wantNorm) then wantNorm = normalizeFontPath(appliedFont) end
                if (normalizeFontPath(resolvedFallback) ~= wantNorm) then
                    appliedFont = resolvedFallback
                    if (wantFlags ~= nil) then
                        okFont = callLabeled(label, line, "SetFont", appliedFont, lineSize, wantFlags) --[[@as boolean?]]
                    else
                        okFont = callLabeled(label, line, "SetFont", appliedFont, lineSize) --[[@as boolean?]]
                    end
                end
            end
        end
        if (okFont ~= false) then
            ---@cast line TacoTipLineFontString
            line._tacoTipFont, line._tacoTipFontSize = appliedFont, lineSize
            return true
        end
        return false
    end
    TT.ApplyFontIfNeeded = applyFontIfNeeded

    ---@param line (FontString|Region)?
    ---@param explicitMask integer?
    ---@return string?
    local function bundledFallbackForLine(line, explicitMask)
        local mask = explicitMask
        if (type(mask) ~= "number" and line and type(line.GetText) == "function" and TT.DetectScripts) then
            local okT, txt = pcall(line.GetText, line)
            if (okT and type(txt) == "string" and not isSecretValue(txt)) then
                mask = TT.DetectScripts(txt) --[[@as integer]]
            end
        end
        if (type(mask) == "number" and mask ~= 0 and TT.PickScriptFont) then
            return TT.PickScriptFont("Fonts\\FRIZQT__.TTF", mask) --[[@as string?]]
        end
        local bundled = TT.bundledTooltipFonts --[[@as table<string, string>?]]
        if (type(bundled) == "table" and TT.GetDisplayLocale) then
            return bundled[TT:GetDisplayLocale()]
        end
        return nil
    end

    ---@param line (FontString|Region)?
    ---@param wantFont string?
    ---@param lineSize number
    ---@param explicitMask integer?
    ---@return boolean
    local function applyLineFont(line, wantFont, lineSize, explicitMask)
        if (not line or type(wantFont) ~= "string" or wantFont == "") then
            return false
        end
        return applyFontIfNeeded(line, wantFont, lineSize, nil, "applyTooltipFonts", bundledFallbackForLine, explicitMask)
    end

    -- rememberedMasks: optional { [lineIndex] = scriptMask } for a tooltip whose
    -- lines may not be read. In that mode no text is read at all -- the face comes
    -- from the cached mask, so nothing restricted is touched.
    ---@param tooltip GameTooltip
    ---@param rememberedMasks table<integer, integer>?
    ---@return boolean
    applyTooltipFonts = function(tooltip, rememberedMasks)
        if (not tooltip) then
            return false
        end
        local fontPath = (TT.GetResolvedTooltipFont and TT:GetResolvedTooltipFont())
            or (TT.GetLocaleFontPath and TT:GetLocaleFontPath())
            or TacoTipConfig.tooltip_font
            or "Fonts\\FRIZQT__.TTF"
        local fontSize = TacoTipConfig.tooltip_font_size or 12
        local nameSize = fontSize + TOOLTIP_NAME_FONT_SIZE_DELTA
        local numLines = (tooltip.NumLines and tooltip:NumLines()) or 0
        local changed = false
        for i = 1, math.max(numLines + 4, 20) do
            local left = getTooltipLeftLine(tooltip, i)
            local right = getTooltipRightLine(tooltip, i)
            local lineSize = (i == 1) and nameSize or fontSize
            local maskOverride = rememberedMasks and (rememberedMasks[i] or 0) or nil
            -- The remembered face depends only on the index mask, so resolve it
            -- once and share it across both columns. This path reads no text.
            local rememberedFont = (rememberedMasks and TT.PickScriptFont and TT.PickScriptFont(fontPath, maskOverride)) --[[@as string?]]
            if (left) then
                local wantFont, readableMask
                if (rememberedMasks) then
                    wantFont = rememberedFont
                else
                    wantFont, readableMask = lineTooltipFont(fontPath, left, i, tooltip)
                end
                if (applyLineFont(left, wantFont, lineSize,
                        rememberedMasks and maskOverride or readableMask)) then
                    changed = true
                end
            end
            if (right) then
                local wantFont, readableMask
                if (rememberedMasks) then
                    wantFont = rememberedFont
                else
                    -- Detected independently: the right column can carry a
                    -- different script from the left on the same double line.
                    wantFont, readableMask = lineTooltipFont(fontPath, right, i, tooltip)
                end
                if (applyLineFont(right, wantFont, lineSize,
                        rememberedMasks and maskOverride or readableMask)) then
                    changed = true
                end
            end
        end
        return changed
    end
end


-- Re-font a tooltip whose text may not be read, from the masks the same unit
-- recorded while it was readable. Returns false when nothing is remembered.
-- The caller is the unreadable-header path of onTooltipSetUnit, which otherwise
-- leaves the client's own text in whatever face the pooled FontStrings happen
-- to carry.
---@param tooltip GameTooltip
---@param guid string?
---@return boolean
local function applyRememberedLineFonts(tooltip, guid)
    if (not tooltip or type(guid) ~= "string" or not TT.PickScriptFont) then
        return false
    end
    local masks = unitLineScriptMasks(guid)
    if (not masks) then
        return false
    end
    applyTooltipFonts(tooltip, masks)
    return true
end
-- Reached through TT, never as a captured upvalue: onTooltipSetUnit's
-- upvalue count is a guarded budget (60 per function on Lua 5.1), and TT
-- is already captured there, so routing through the table costs nothing.
-- The main-chunk local budget is pinned in contract_pins_test.
TT.ApplyTooltipFonts = applyTooltipFonts
TT.ApplyRememberedLineFonts = applyRememberedLineFonts

-- On Forever/Live, GetWidth/GetHeight are SecretWhenAnchoringSecret
-- (SimpleScriptRegionAPIDocumentation.lua:323-337). A TacoTip-created
-- BackdropTemplate frame anchored to a tooltip (bf:SetAllPoints()) inherits
-- secret anchoring when the tooltip carries secret content (restricted maps,
-- combat, encounters). Because our overlay is tainted by TacoTip, Blizzard's
-- BackdropTemplateMixin:SetupTextureCoordinates (Blizzard_SharedXML/Backdrop.lua:189-226)
-- raises "attempt to perform arithmetic on local 'width' (a secret number value)"
-- inside OnBackdropSizeChanged / ApplyBackdrop. Skip re-tiling while either
-- dimension is secret; the last tex coords stay intact until the next readable
-- OnSizeChanged.
---@param self Frame
function TT.SafeBackdropSetupTextureCoordinates(self)
    if (not self) then return end
    local mixin = rawget(_G, "BackdropTemplateMixin") --[[@as table?]]
    local impl = type(mixin) == "table" and rawget(mixin, "SetupTextureCoordinates") --[[@as function?]]
    if (type(impl) ~= "function") then return end
    local okW, w = pcall(self.GetWidth, self)
    local okH, h = pcall(self.GetHeight, self)
    if (not okW or not okH or type(w) ~= "number" or type(h) ~= "number"
            or TT.isSecretValue(w) or TT.isSecretValue(h)) then
        return -- keep last tex coords; the next readable OnSizeChanged re-tiles
    end
    impl(self)
end

---@param tooltip table?
---@return table?, boolean
local function getOrCreateBackdropFrame(tooltip)
    if (not tooltip) then
        return nil, false
    end
    if (tooltip.TacoTipBackdropFrame) then
        return tooltip.TacoTipBackdropFrame --[[@as table]], (tooltip.TacoTipBackdropFrame.isCustom == true)
    end

    -- NineSlice-equipped tooltips (verified on all supported clients):
    -- create a full backdrop frame (background + border) anchored behind the
    -- tooltip's text while suppressing NineSlice via alpha=0 so only ONE border
    -- and ONE customizable background render.
    if (tooltip.NineSlice) then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local bf = CreateFrame("Frame", nil, tooltip, template) --[[@as table]]
        bf.SetupTextureCoordinates = TT.SafeBackdropSetupTextureCoordinates
        bf:SetAllPoints()
        if (type(bf.SetFrameLevel) == "function") then
            local parentLevel = 1
            if (tooltip and type(tooltip.GetFrameLevel) == "function") then
                local okLvl, rawLvl = pcall(tooltip.GetFrameLevel, tooltip)
                if (okLvl and type(rawLvl) == "number" and not isSecretValue(rawLvl)) then
                    parentLevel = rawLvl
                end
            end
            local targetLevel = math.max(0, parentLevel - 1)
            bf:SetFrameLevel(targetLevel)
            bf._tacoTipFrameLevel = targetLevel
        end
        bf.isCustom = true
        bf.isBorderOnly = false
        tooltip.TacoTipBackdropFrame = bf
        return bf, true
    end

    -- Legacy fallback (tooltip without a NineSlice child): ensure the
    -- tooltip has SetBackdrop and use it directly
    if (not tooltip.SetBackdrop and BackdropTemplateMixin and Mixin) then
        Mixin(tooltip, BackdropTemplateMixin)
    end
    tooltip.TacoTipBackdropFrame = tooltip
    return tooltip, false
end

-- Colour for a power type PowerBarColor does not key. Shared and read-only: the
-- consumer only reads .r/.g/.b, and one table for the whole session replaces the
-- per-update throwaway this replaced. See the power-bar Update closure.
local FALLBACK_POWER_COLOR = { r = 0, g = 0, b = 1 }

-- Forever / Camelot: leave the loot-window tooltip exactly as the client
-- builds it.
--
-- GameTooltip:SetLootItem is a secure tooltip-data accessor delegate around
-- C_TooltipInfo.GetLootItem (origin/forever TooltipDataHandler.lua:495-517,
-- `SetLootItem = "GetLootItem"` at :537). The loot item's data carries secret
-- lines (the item has not been awarded yet), and the loot element re-runs its
-- own OnEnter from the item button's OnUpdate while the tooltip is owned
-- (LootFrame.lua:464-469), so that tooltip is rebuilt every frame. The game's
-- own warning is explicit: taint reaching ProcessInfo plus secret line
-- data/text can make the tooltip display no lines (GameTooltip.lua:994-1003).
-- The reported symptom is exactly the armour-type row disappearing from the
-- loot-window tooltip, so the addon must not touch that tooltip at all.
--
-- The owner is the loot element itself (LootFrameItemElementMixin:OnEnter
-- calls SetOwner(self, ...)), identified by the two slot methods it mixes in
-- rather than by reading the tooltip's tooltip-data table: that read is the
-- one Blizzard guards with securecallfunction.
-- Group loot roll items (GroupLootFrame1..4) similarly use SetLootRollItem
-- with rollID on the frame or its parent and must also stay 100% native.
---@param tooltip table?
---@return boolean
function TT.safeIsUnitTooltip(tooltip)
    if (not tooltip or type(tooltip.IsTooltipType) ~= "function" or not Enum or not Enum.TooltipDataType) then
        return false
    end
    local getPrimaryInfoFn = (rawget(tooltip, "GetPrimaryTooltipInfo") or tooltip["GetPrimaryTooltipInfo"]) --[[@as function?]]
    if (type(getPrimaryInfoFn) == "function") then
        local okInfo, primaryInfo = pcall(getPrimaryInfoFn, tooltip)
        if (not okInfo or type(primaryInfo) ~= "table") then
            return false
        end
        if (TT.tooltipDataReadable and not TT.tooltipDataReadable(primaryInfo)) then
            return false
        end
        local pData = primaryInfo.tooltipData
        if (type(pData) ~= "nil") then
            if (isSecretValue(pData) or type(pData) ~= "table") then
                return false
            end
            if (TT.tooltipDataReadable and not TT.tooltipDataReadable(pData)) then
                return false
            end
            if (isSecretValue(pData.type)) then
                return false
            end
        end
    end
    local okType, isUnitType = pcall(tooltip.IsTooltipType, tooltip, Enum.TooltipDataType.Unit)
    return (okType and not isSecretValue(isUnitType) and isUnitType == true) and true or false
end

---@param tooltip table?
---@return boolean
local function isForeverLootTooltip(tooltip)
    if (not isForever or not tooltip) then
        return false
    end
    ---@type boolean, table?
    local okOwner, owner = pcall(tooltip.GetOwner, tooltip)
    if (not okOwner or not owner or type(owner) ~= "table") then
        return false
    end
    if (type(owner.IsForbidden) == "function") then
        local okF, forb = pcall(owner.IsForbidden, owner)
        if (not okF or isSecretValue(forb) or forb == true) then
            return false
        end
    end
    if (type(owner.GetSlotIndex) == "function" and type(owner.GetItemSlotType) == "function") then
        return true
    end
    if (owner.rollID ~= nil) then
        return true
    end
    local okP, rawParent = pcall(owner.GetParent, owner)
    local parent = (okP and type(rawParent) == "table") and rawParent or nil
    if (parent) then
        if (type(parent.IsForbidden) == "function") then
            local okPF, pForb = pcall(parent.IsForbidden, parent)
            if (not okPF or isSecretValue(pForb) or pForb == true) then
                parent = nil
            end
        end
        if (parent and parent.rollID ~= nil) then
            return true
        end
    end
    local okON, ownerName = false, nil ---@type boolean, string?
    if (type(owner.GetName) == "function") then
        okON, ownerName = pcall(owner.GetName, owner)
    end
    if (okON and ownerName and type(ownerName) == "string" and not isSecretValue(ownerName)) then
        if (string.find(ownerName, "GroupLoot") or string.find(ownerName, "LootFrame")
                or string.find(ownerName, "BonusRoll") or string.find(ownerName, "LootHistory")
                or string.find(ownerName, "MasterLoot")) then
            return true
        end
    end
    local okPN, parentName = false, nil ---@type boolean, string?
    if (parent and type(parent.GetName) == "function") then
        okPN, parentName = pcall(parent.GetName, parent)
    end
    if (okPN and parentName and type(parentName) == "string" and not isSecretValue(parentName)) then
        if (string.find(parentName, "GroupLoot") or string.find(parentName, "LootFrame")
                or string.find(parentName, "BonusRoll") or string.find(parentName, "LootHistory")
                or string.find(parentName, "MasterLoot")) then
            return true
        end
    end
    return false
end

---@param tooltip (GameTooltip|TacoTipTooltipFrame)?
function TT.SuppressNativeNineSlice(tooltip)
    if (not tooltip) then
        return
    end
    if (tooltip.NineSlice and type(tooltip.NineSlice.SetAlpha) == "function") then
        tooltip.NineSlice:SetAlpha(0)
    end
    local backdrop = tooltip.TacoTipBackdropFrame
    if (backdrop and backdrop.isCustom and type(backdrop.Show) == "function") then
        backdrop:Show()
    end
end

---@param tooltip (GameTooltip|TacoTipTooltipFrame)?
function TT.RestoreNativeNineSlice(tooltip)
    if (not tooltip) then
        return
    end
    if (tooltip.NineSlice and type(tooltip.NineSlice.SetAlpha) == "function") then
        tooltip.NineSlice:SetAlpha(1)
    end
    local backdrop = tooltip.TacoTipBackdropFrame
    if (backdrop and backdrop.isCustom and type(backdrop.Hide) == "function") then
        backdrop:Hide()
    end
end

---@param tooltip (GameTooltip|TacoTipTooltipFrame)?
---@param r number
---@param g number
---@param b number
---@param a number?
function TT.ApplyTooltipBackgroundColor(tooltip, r, g, b, a)
    if (not tooltip) then
        return
    end
    local backdrop = tooltip.TacoTipBackdropFrame
    if (backdrop and type(backdrop.SetBackdropColor) == "function") then
        backdrop:SetBackdropColor(r, g, b, a)
    end
    if (tooltip.NineSlice and type(tooltip.NineSlice.SetCenterColor) == "function") then
        tooltip.NineSlice:SetCenterColor(r, g, b, a)
    end
end

---@param frame Frame?
---@return number
function TT:GetPixelSize(frame)
    local getPhys = rawget(_G, "GetPhysicalScreenSize") --[[@as function?]]
    if (type(getPhys) ~= "function") then
        return 1
    end
    ---@type boolean, number?, number?
    local okPhys, _, physH = pcall(getPhys)
    if (not okPhys or isSecretValue(physH) or type(physH) ~= "number") then
        return 1
    end
    if (physH <= 0) then
        return 1
    end
    local effScale
    if (frame and type(frame.GetEffectiveScale) == "function") then
        local okS, s = pcall(frame.GetEffectiveScale, frame)
        if (okS and not isSecretValue(s) and type(s) == "number" and s > 0) then
            effScale = s
        end
    end
    if (not effScale and UIParent and type(UIParent.GetEffectiveScale) == "function") then
        local okU, u = pcall(UIParent.GetEffectiveScale, UIParent)
        if (okU and not isSecretValue(u) and type(u) == "number" and u > 0) then
            effScale = u
        end
    end
    effScale = effScale or 1
    return 768 / (physH * effScale)
end

---@param value number
---@param frame Frame?
---@return number
function TT:SnapToPixel(value, frame)
    if (type(value) ~= "number") then
        return 0
    end
    local px = TT:GetPixelSize(frame)
    if (px <= 0) then
        return value
    end
    return math.floor(value / px + 0.5) * px
end

---@param tex Texture?
function TT:SnapTextureToPixelGrid(tex)
    if (not tex) then
        return
    end
    if (type(tex.SetSnapToPixelGrid) == "function") then
        pcall(tex.SetSnapToPixelGrid, tex, true)
    end
    if (type(tex.SetTexelSnappingBias) == "function") then
        pcall(tex.SetTexelSnappingBias, tex, 0)
    end
end

local BACKDROP_REGIONS = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center",
}

---@param backdrop table?
function TT:SnapBackdropToPixelGrid(backdrop)
    if (type(backdrop) ~= "table") then
        return
    end
    for _, key in ipairs(BACKDROP_REGIONS) do
        local region = backdrop[key] --[[@as Texture?]]
        if (region) then
            TT:SnapTextureToPixelGrid(region)
        end
    end
end

---@param tooltip table?
---@return boolean
local function applyTooltipBackdrop(tooltip)
    if (isForeverLootTooltip(tooltip)) then
        TT.RestoreNativeNineSlice(tooltip)
        return false
    end

    local backdrop = getOrCreateBackdropFrame(tooltip)
    if (not backdrop or not backdrop.SetBackdrop) then
        return false
    end

    local backgroundTexture = (TT.GetResolvedTooltipBackground and TT:GetResolvedTooltipBackground()) or
        TacoTipConfig.tooltip_background_texture
        or (TT.GetDefaultTooltipBackground and TT:GetDefaultTooltipBackground())
        or "Interface\\Tooltips\\UI-Tooltip-Background"
    -- Per-client default: the modern pair is built around the BackdropTextures set
    -- and the Classic family around UI-Tooltip-Border, so a single hardcoded
    -- fallback points at the wrong art on one side of the split. See
    -- TT:GetDefaultTooltipBorder in textures.lua.
    local borderTexture = (TT.GetResolvedTooltipBorder and TT:GetResolvedTooltipBorder()) or
        TacoTipConfig.tooltip_border_texture
        or (TT.GetDefaultTooltipBorder and TT:GetDefaultTooltipBorder())
        or "Interface\\AddOns\\TacoTip\\Media\\Borders\\Tooltip-BigBorder.blp"
    local hasBorder = borderTexture and borderTexture ~= ""

    -- Resolve what this branch will actually draw, then compare. SetBackdrop
    -- reassigns the backdrop, re-applies both colours and re-tiles the edge
    -- texture, none of which depends on the render -- so on a re-render with
    -- unchanged settings it was pure cost. NOT tooltip_border_alpha or
    -- tooltip_background_alpha: those travel through SetBackdropBorderColor /
    -- SetBackdropColor, so an alpha or colour change never re-tiles.
    --
    -- tostring() rather than concatenation, because edgeFile is nil when
    -- hasBorder is false and "nil" has to be distinguishable from a real path.
    local edgeFile = hasBorder and borderTexture or nil
    local edgeSize = hasBorder and ((TT.GetResolvedTooltipBorderEdgeSize
            and TT:GetResolvedTooltipBorderEdgeSize())
        or TacoTipConfig.tooltip_border_edge_size or 12) or 0

    local rawInset = tonumber(TacoTipConfig and TacoTipConfig.tooltip_border_inset) or 0
    if (rawInset < -16) then
        rawInset = -16
    elseif (rawInset > 16) then
        rawInset = 16
    end
    local borderInset = math.floor(rawInset + 0.5)

    local px = TT:GetPixelSize(backdrop)
    if (hasBorder and edgeSize > 0 and px ~= 1) then
        edgeSize = math.max(px, TT:SnapToPixel(edgeSize, backdrop))
    end
    if (borderInset ~= 0 and px ~= 1) then
        borderInset = TT:SnapToPixel(borderInset, backdrop)
    end

    if (backdrop.isCustom) then
        TT.SuppressNativeNineSlice(tooltip)
        if (type(backdrop.SetFrameLevel) == "function") then
            local parentLevel = 1
            if (tooltip and type(tooltip.GetFrameLevel) == "function") then
                local okLvl, rawLvl = pcall(tooltip.GetFrameLevel, tooltip)
                if (okLvl and type(rawLvl) == "number" and not isSecretValue(rawLvl)) then
                    parentLevel = rawLvl
                end
            end
            local targetLevel = math.max(0, parentLevel - 1)
            if (backdrop._tacoTipFrameLevel ~= targetLevel) then
                backdrop:SetFrameLevel(targetLevel)
                backdrop._tacoTipFrameLevel = targetLevel
            end
        end
        if ((backdrop._tacoTipBorderInset ~= borderInset or backdrop._tacoTipPx ~= px)
                and type(backdrop.ClearAllPoints) == "function"
                and type(backdrop.SetPoint) == "function") then
            backdrop:ClearAllPoints()
            backdrop:SetPoint("TOPLEFT", tooltip, "TOPLEFT", borderInset, -borderInset)
            backdrop:SetPoint("BOTTOMRIGHT", tooltip, "BOTTOMRIGHT", -borderInset, borderInset)
            backdrop._tacoTipBorderInset = borderInset
            backdrop._tacoTipPx = px
        end
    end

    local bgInset = hasBorder and math.max(0, math.min(math.floor(edgeSize * 0.25), 8)) or 0
    if (not backdrop.isCustom and borderInset > 0) then
        bgInset = bgInset + borderInset
    end
    if (bgInset > 0 and px ~= 1) then
        bgInset = TT:SnapToPixel(bgInset, backdrop)
    end

    local rawTile = tonumber(TacoTipConfig and TacoTipConfig.tooltip_background_tile_size)
    local tileSize = (rawTile == 0 or rawTile == 16 or rawTile == 32 or rawTile == 64 or rawTile == 128) and rawTile or
        16
    local useTile = (tileSize > 0)

    if (backdrop._sigEdgeFile == edgeFile
            and backdrop._sigEdgeSize == edgeSize
            and backdrop._sigBg == backgroundTexture
            and backdrop._sigBgInset == bgInset
            and backdrop._sigTile == tileSize
            and backdrop._sigPx == px) then
        return false
    end
    backdrop._sigEdgeFile = edgeFile
    backdrop._sigEdgeSize = edgeSize
    backdrop._sigBg = backgroundTexture
    backdrop._sigBgInset = bgInset
    backdrop._sigTile = tileSize
    backdrop._sigPx = px

    local insets = backdrop._tacoTipBackdropInsets --[[@as table?]]
    if (type(insets) ~= "table") then
        insets = {}
        backdrop._tacoTipBackdropInsets = insets
    end
    ---@cast insets table
    insets.left = bgInset
    insets.right = bgInset
    insets.top = bgInset
    insets.bottom = bgInset

    -- Pass a fresh backdropInfo table when the signature changes because
    -- Blizzard's BackdropTemplateMixin:SetBackdrop skips ApplyBackdrop when
    -- self.backdropInfo == backdropInfo.
    callLabeled("applyTooltipBackdrop", backdrop, "SetBackdrop", {
        bgFile = backgroundTexture,
        edgeFile = edgeFile,
        tile = useTile,
        tileSize = tileSize,
        edgeSize = edgeSize,
        insets = insets
    })
    TT:SnapBackdropToPixelGrid(backdrop)
    return true
end

---@param tooltip table?
---@param unit string?
---@param borderR number
---@param borderG number
---@param borderB number
local function applyTooltipBorderOverlay(tooltip, unit, borderR, borderG, borderB)
    local alpha = TacoTipConfig.tooltip_border_alpha or 0.85
    if (tooltip and tooltip.NineSlice and type(tooltip.NineSlice.SetBorderColor) == "function") then
        tooltip.NineSlice:SetBorderColor(borderR, borderG, borderB, alpha)
    elseif (tooltip and type(tooltip.SetBackdropBorderColor) == "function") then
        tooltip:SetBackdropBorderColor(borderR, borderG, borderB, alpha)
    end

    local backdrop = (tooltip and tooltip.TacoTipBackdropFrame) --[[@as table?]]
    if (not backdrop or not backdrop.SetBackdropBorderColor) then
        return
    end

    local borderTexture = (TT.GetResolvedTooltipBorder and TT:GetResolvedTooltipBorder()) or
        TacoTipConfig.tooltip_border_texture
        or (TT.GetDefaultTooltipBorder and TT:GetDefaultTooltipBorder())
        or "Interface\\AddOns\\TacoTip\\Media\\Borders\\Tooltip-BigBorder.blp"
    local hasBorder = borderTexture and borderTexture ~= ""
    if (not hasBorder) then
        return
    end

    backdrop:SetBackdropBorderColor(borderR, borderG, borderB, alpha)
end

-- Reset the tooltip border to the user's configured base (non-class) color.
-- Called at the tooltip-recycle boundary (OnTooltipCleared / non-unit OnShow)
-- so a previous player's class-colored border cannot bleed onto item, spell,
-- minimap, or world-map POI tooltips that reuse GameTooltip.
-- NOTE: This deliberately bypasses applyTooltipBorderOverlay because that
-- function checks borderTexture and returns early when the texture is empty,
-- leaving the stale class-colored border in place. The direct frame write
-- below is not subject to the texture guard so it always resets the colour,
-- regardless of the configured border texture.
---@param tooltip table?
local function resetTooltipBorderToDefault(tooltip)
    if (not tooltip) then
        return
    end
    if (isForeverLootTooltip(tooltip)) then
        TT.RestoreNativeNineSlice(tooltip)
        return
    end

    local r = TacoTipConfig.tooltip_border_color_r or 1
    local g = TacoTipConfig.tooltip_border_color_g or 1
    local b = TacoTipConfig.tooltip_border_color_b or 1
    local a = TacoTipConfig.tooltip_border_alpha or 0.85

    if (tooltip.NineSlice and type(tooltip.NineSlice.SetBorderColor) == "function") then
        tooltip.NineSlice:SetBorderColor(r, g, b, a)
    elseif (type(tooltip.SetBackdropBorderColor) == "function") then
        tooltip:SetBackdropBorderColor(r, g, b, a)
    end

    local backdrop = (tooltip and tooltip.TacoTipBackdropFrame) --[[@as table?]]
    if (backdrop and backdrop.SetBackdropBorderColor) then
        backdrop:SetBackdropBorderColor(r, g, b, a)
    end
    TT.ApplyTooltipBackgroundColor(tooltip,
        TacoTipConfig.tooltip_background_color_r or 0,
        TacoTipConfig.tooltip_background_color_g or 0,
        TacoTipConfig.tooltip_background_color_b or 0,
        TacoTipConfig.tooltip_background_alpha or 0.85
    )
end

---@param guid string?
---@param tooltip table?
---@return string?
local function resolveUnitTokenFromGUID(guid, tooltip)
    if (not guid or isSecretValue(guid)) then return nil end
    local ownerUnit = getTooltipOwnerUnit(tooltip)
    if (ownerUnit and safeUnitExists(ownerUnit)) then
        if (safeEquals(safeUnitGUID(ownerUnit), guid)) then
            return ownerUnit
        end
    end
    if (safeEquals(safeUnitGUID("player"), guid)) then
        return "player"
    elseif (safeEquals(safeUnitGUID("mouseover"), guid)) then
        return "mouseover"
    elseif (safeEquals(safeUnitGUID("target"), guid)) then
        return "target"
    elseif (safeEquals(safeUnitGUID("pet"), guid)) then
        return "pet"
    elseif (safeEquals(safeUnitGUID("focus"), guid)) then
        return "focus"
    end
    TT._partyTokens = TT._partyTokens or { "party1", "party2", "party3", "party4" }
    if (not TT._raidTokens) then
        local rt = {}
        for i = 1, 40 do rt[i] = "raid" .. i end
        TT._raidTokens = rt
    end
    for i = 1, 4 do
        local partyToken = TT._partyTokens[i]
        if (safeUnitExists(partyToken) and safeEquals(safeUnitGUID(partyToken), guid)) then
            return partyToken
        end
    end
    for i = 1, 40 do
        local raidToken = TT._raidTokens[i]
        if (safeUnitExists(raidToken) and safeEquals(safeUnitGUID(raidToken), guid)) then
            return raidToken
        end
    end
    local tokenFromGUID = _G.UnitTokenFromGUID
    if (type(tokenFromGUID) == "function") then
        local okTok, tok = pcall(tokenFromGUID, guid)
        if (okTok and type(tok) == "string" and not isSecretValue(tok)) then
            if (tok ~= "" and safeUnitExists(tok) and safeEquals(safeUnitGUID(tok), guid)) then
                return tok
            end
        end
    end
    return nil
end

---@param tooltip table?
---@param unit string?
---@return string?
local function resolveTooltipUnit(tooltip, unit)
    if (unit and safeUnitExists(unit)) then
        if (tooltip and tooltip.IsUnit) then
            local ok, isU = pcall(tooltip.IsUnit, tooltip, unit)
            if (ok and not isSecretValue(isU) and isU == true) then
                return unit
            end
        end
        return unit
    end
    if (TooltipUtil and TooltipUtil.GetDisplayedUnit and tooltip) then
        ---@type boolean, TacoTipValue?, string?, string?
        local ok, _, dispUnit, guid = pcall(TooltipUtil.GetDisplayedUnit, tooltip)
        if (ok and dispUnit and safeUnitExists(dispUnit)) then
            return dispUnit
        elseif (ok and guid and not isSecretValue(guid)) then
            local resolved = resolveUnitTokenFromGUID(guid, tooltip)
            if (resolved) then return resolved end
        end
    end
    if (tooltip and tooltip.GetUnit) then
        ---@type boolean, TacoTipValue?, string?, string?
        local ok, _, tooltipUnit, guid = pcall(tooltip.GetUnit, tooltip)
        if (ok and tooltipUnit and safeUnitExists(tooltipUnit)) then
            if (tooltip.IsUnit) then
                local isUOk, isU = pcall(tooltip.IsUnit, tooltip, tooltipUnit)
                if (isUOk and not isSecretValue(isU) and isU == true) then
                    return tooltipUnit
                end
            else
                return tooltipUnit
            end
        elseif (ok and guid and not isSecretValue(guid)) then
            local resolved = resolveUnitTokenFromGUID(guid, tooltip)
            if (resolved) then return resolved end
        end
    end
    if (tooltip and tooltip.GetOwner) then
        local ownerUnit = getTooltipOwnerUnit(tooltip)
        if (ownerUnit and safeUnitExists(ownerUnit)) then
            return ownerUnit
        end
    end
    -- Last resort. Returning "mouseover" unconditionally is wrong whenever the
    -- tooltip is actually showing some other unit -- on the four clients that
    -- lack TooltipUtil (Classic Era, TBC, Titanforge, and possibly Forever) this
    -- branch is reached whenever GetUnit gives a stale token, and the result is
    -- the mouseover unit's class colour, portrait, GearScore and talents painted
    -- onto e.g. the target tooltip. Only accept it when the tooltip really is the
    -- mouseover tooltip.
    if (tooltip and type(tooltip.IsUnit) == "function" and safeUnitExists("mouseover")) then
        local ok, isMouseover = pcall(tooltip.IsUnit, tooltip, "mouseover")
        if (ok and not isSecretValue(isMouseover) and isMouseover == true) then
            return "mouseover"
        end
    end
    return nil
end

-- WoW Forever (Camelot) withholds unit identity for anything that is not the
-- player, their pet/vehicle, or a party/raid member: SecretWhenUnitIdentityRestricted
-- reads "Guarded APIs and events produce secret values when the unit isn't
-- player-controlled or in the party/raid"
-- (Blizzard_APIDocumentationGenerated/SecretPredicatesDocumentation.lua:130-132).
--
-- On a tooltip that is the whole problem. GameTooltip:GetUnit() is
-- TooltipUtil.GetDisplayedUnit (Blizzard_GameTooltip/Mainline/GameTooltip.lua:1035),
-- which rebuilds the token with UnitTokenFromGUID(tooltipData.guid)
-- (Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua:34-40), and UnitTokenFromGUID is
-- SecretWhenUnitIdentityRestricted (UnitDocumentation.lua:3296-3298). So for a
-- non-group unit on an addon-restricted map -- every enemy in a battleground --
-- the token arrives as a SECRET STRING, and no Unit* API will accept it from
-- tainted code (UnitExists / UnitIsPlayer / ... are SecretArguments =
-- "AllowedWhenUntainted"). resolveTooltipUnit correctly refuses it, and the
-- render used to fall straight through to Blizzard's plain tooltip.
--
-- The way out is not to fight the secret. When the cursor is over the 3D world,
-- the unit the engine built that tooltip for IS "mouseover" -- a plain token
-- every guarded call accepts. It cannot be PROVEN by comparing GUIDs (both sides
-- are secret and C_Secrets.CanCompareUnitTokens refuses a secret token), so the
-- inference is built out of plain reads only:
--
--   * the tooltip data is a unit tooltip whose guid is SECRET -- the client
--     saying "this is a unit, and I am hiding its identity";
--   * no unit frame owns the tooltip (an owned tooltip carries a plain .unit
--     token and has already resolved through the owner branch);
--   * the mouse focus is WorldFrame, i.e. the cursor is over the 3D world;
--   * UnitExists("mouseover") and UnitIsPlayer("mouseover") answer plainly.
--
-- That is the same structural inference isUnitHoverTarget already relies on for
-- anchoring (focus == WorldFrame and safeUnitExists("mouseover")). It is limited
-- to PLAYERS on purpose: an enemy pet or NPC also has a secret identity there,
-- but no report asks to re-attribute those, and a wrong guess is worse than a
-- plain tooltip.
---@param tooltip table?
---@param data table?
---@return string?
function TT.resolveRestrictedWorldUnit(tooltip, data)
    if (not tooltip) then
        return nil
    end
    if (not data or not TT.tooltipDataReadable(data)) then
        return nil
    end
    -- The client withheld this tooltip's GUID, so the identity restriction is
    -- active for whatever unit the tooltip describes.
    if (not isSecretValue(data.guid)) then
        return nil
    end
    -- Must be a unit tooltip, not an item/spell/map tooltip that happens to
    -- carry a secret payload.
    if (type(tooltip.IsTooltipType) == "function" and Enum and Enum.TooltipDataType) then
        if (not TT.safeIsUnitTooltip(tooltip)) then
            return nil
        end
    end
    if (getTooltipOwnerUnit(tooltip)) then
        return nil
    end
    -- The cursor must be over the 3D world: that is where "mouseover" is the
    -- only unit a unit tooltip can be describing.
    if (type(WorldFrame) == "nil") then
        return nil
    end
    local focus
    if (type(TT.GetMouseFocus) == "function") then
        local okFocus, focused = pcall(TT.GetMouseFocus, TT)
        if (okFocus) then
            focus = focused
        end
    end
    if (focus ~= WorldFrame) then
        return nil
    end
    if (not safeUnitExists("mouseover")) then
        return nil
    end
    if (not safeUnitIsPlayer("mouseover")) then
        return nil
    end
    return "mouseover"
end

---@param frame table?
---@param scale number?
local function applyFrameScale(frame, scale)
    if (frame and type(frame) == "table" and frame.SetScale and frame.GetScale) then
        scale = scale or 1
        local okScale, current = pcall(frame.GetScale, frame)
        if (not okScale or type(current) ~= "number" or isSecretValue(current) or math.abs(current - scale) > 0.001) then
            frame:SetScale(scale)
        end
    end
end

-- Anchors the tooltip portrait on the tooltip's free edge.
--
-- This is a function because of a modern-client ordering fact: on Retail and
-- WoW Forever the unit post-call runs BEFORE GameTooltip:Show(), so the first
-- render sees GetRight() == 0 and the side it picks is a guess. The next 0.2s
-- tick used to re-anchor to the other edge, which is the visible jump on unit
-- frames. OnShow runs before the frame is presented, so the recompute can land
-- on the first visible frame instead of one tick later.
--
-- fromShow = true forces the recompute once per show; otherwise the side is
-- cached and only a scale/invert change or an unanchored shown frame forces it.
---@param tooltip table?
---@param portrait (PlayerModel|Texture)?
---@param fromShow boolean?
local function anchorTooltipPortrait(tooltip, portrait, fromShow)
    if (not tooltip or not portrait) then
        return
    end
    local state = getTooltipState(tooltip)
    local portraitScale = TacoTipConfig.tooltip_portrait_scale or 1
    -- 66 x 88 (was 72 x 96). Still exact 3:4, still exact integers at every
    -- slider stop: 33x44, 66x88, 99x132, 132x176, and snapped to the
    -- physical pixel grid via unitStep*3 x unitStep*4.
    local unitStep = TT:SnapToPixel(22 * portraitScale, tooltip)
    if (unitStep < 11) then
        unitStep = 11
    end
    local portraitW = unitStep * 3
    local portraitH = unitStep * 4
    local shown = ((not tooltip.IsShown) or tooltip:IsShown()) == true
    local invertSide = TacoTipConfig.tooltip_portrait_invert_side and true or false
    local cachedSide = state.portraitSide
    -- Invert is in the cache key for the same reason scale is: without it,
    -- ticking the option does nothing until the next scale change.
    local needsAnchor = (cachedSide == nil
        or portrait._tacoTipScale ~= portraitScale
        or portrait._tacoTipInvert ~= invertSide
        or (shown and not state.portraitAnchored)) == true
    if (fromShow and shown) then
        needsAnchor = true
    end
    if (not needsAnchor) then
        return
    end
    local tooltipRight = 0
    if (tooltip.GetRight) then
        local okRight, rawRight = pcall(tooltip.GetRight, tooltip)
        if (okRight and type(rawRight) == "number" and not isSecretValue(rawRight)) then
            tooltipRight = rawRight
        end
    end
    if (TacoTipConfig and TacoTipConfig.custom_pos) then
        -- Once the user has positioned their tooltip with the mover, always anchor
        -- on the right. Do not check whether it is off-screen.
        cachedSide = "right"
    else
        -- Unconfigured default (first run, docked to bottom-right corner of screen):
        -- place on the left only if placing on the right would push it off-screen.
        if (tooltipRight > 0) then
            local screenWidth
            if (UIParent and UIParent.GetRight) then
                local okScreen, rawScreen = pcall(UIParent.GetRight, UIParent)
                if (okScreen and type(rawScreen) == "number" and not isSecretValue(rawScreen)) then
                    screenWidth = rawScreen
                end
            end
            screenWidth = screenWidth or (_G["GetScreenWidth"] and _G["GetScreenWidth"]()) or 1000
            local fitsRight = (tooltipRight + portraitW + 8) <= screenWidth
            cachedSide = fitsRight and "right" or "left"
        else
            -- If the frame has not laid out yet (tooltipRight == 0), preserve
            -- the previously anchored/cached side so rapid re-hover does not jump.
            cachedSide = portrait._tacoTipAnchorSide or state.portraitSide or "right"
        end
    end
    -- Inverted before the side-to-anchor mapping below, so that mapping stays
    -- in one place. Off by default, so nobody who never touches it sees change.
    if invertSide then
        cachedSide = (cachedSide == "left") and "right" or "left"
    end

    -- If already anchored to this side, scale, and invert with valid points,
    -- skip ClearAllPoints(): calling ClearAllPoints() on an active 3D PlayerModel
    -- invalidates the camera projection viewport, causing jumping / jitter on rapid re-hover.
    if (portrait._tacoTipAnchorSide == cachedSide
            and portrait._tacoTipScale == portraitScale
            and portrait._tacoTipInvert == invertSide
            and portrait.GetNumPoints and portrait:GetNumPoints() > 0) then
        state.portraitSide = cachedSide
        state.portraitAnchored = true
        return
    end

    state.portraitSide = cachedSide
    -- For custom positions, the frame anchor does not depend on measuring the right screen edge.
    -- For unconfigured default, wait until the frame is laid out (tooltipRight > 0).
    state.portraitAnchored = shown and ((TacoTipConfig and TacoTipConfig.custom_pos ~= nil) or tooltipRight > 0)
    ---@cast portrait TacoTipPortraitModel|TacoTipPortraitTexture
    portrait._tacoTipScale = portraitScale
    portrait._tacoTipInvert = invertSide
    portrait._tacoTipAnchorSide = cachedSide
    portrait:ClearAllPoints()
    portrait:SetSize(portraitW, portraitH)
    TT.ev.portraitAnchor = (TT.ev.portraitAnchor or 0) + 1
    local gap = TT:SnapToPixel(8, tooltip)
    if (cachedSide == "left") then
        portrait:SetPoint("TOPRIGHT", tooltip, "TOPLEFT", -gap, 0)
    else
        portrait:SetPoint("TOPLEFT", tooltip, "TOPRIGHT", gap, 0)
    end
end

local SCALE_TOOLTIPS = {
    GameTooltip,
    ItemRefTooltip,
    ShoppingTooltip1,
    ShoppingTooltip2,
    _G["ItemRefShoppingTooltip1"],
    _G["ItemRefShoppingTooltip2"],
}

function TT:ApplyTooltipScale()
    local scale = (TacoTipConfig and TacoTipConfig.tooltip_scale) or 1
    for _, tip in ipairs(SCALE_TOOLTIPS) do
        if (type(tip) == "table") then
            applyFrameScale(tip, scale)
            if (type((tip --[[@as table]]).TacoTipBackdropFrame) == "table" and not isForeverLootTooltip(tip)) then
                applyTooltipBackdrop(tip)
            end
        end
    end
    if (GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown()) then
        local portrait = ((TacoTipConfig and TacoTipConfig.tooltip_portrait_3d)
            and GameTooltip.TacoTipPortrait3D or GameTooltip.TacoTipPortrait) --[[@as (TacoTipPortraitModel|TacoTipPortraitTexture)?]]
        if (type(portrait) == "table") then
            portrait._tacoTipScale = nil
            anchorTooltipPortrait(GameTooltip, portrait, true)
        end
    end
end

---@param unit string?
---@return boolean?
local function safePortraitUnitVisible(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(_G.UnitIsVisible) ~= "function") then
        return nil
    end
    local okV, vis = pcall(_G.UnitIsVisible, unit)
    if (okV and not isSecretValue(vis)) then
        return vis == true
    end
    return nil
end

-- The one readable identity a PvP-restricted unit still has: its name.
--
-- UnitName is SecretArguments = "AllowedWhenTainted" and carries
-- SecretWhenUnitNameIdentityRestricted, whose contract reads "Guarded APIs and
-- events produce secret values under regular unit identity secrecy rules, except
-- in PvP when the queried unit is a player"
-- (SecretPredicatesDocumentation.lua:135-137). That exception is the whole
-- reason an enemy's name still shows on their nameplate while UnitGUID /
-- UnitClass / UnitRace / UnitFullName withhold their values.
--
-- Returns nil unless the name is a plain non-empty string, so a caller can treat
-- nil as "no identity available" and never keys anything on a secret value.
-- Bounded sample of unresolved unit renders: the facts that were available at
-- the moment resolution failed, so a 0.5% failure rate in a player's log can be
-- identified instead of guessed at. Nothing here is secret: every field is a
-- boolean, a count, a frame name (frames are not secret), or the type() of a
-- value, which is safe to call on a secret. No Unit* API is called for a token
-- that might be secret -- UnitExists/UnitGUID("mouseover") use a literal token.
local UNRESOLVED_SAMPLE_CAP = 4

---@param cause TacoTipValue?
function TT:SampleUnresolvedUnit(cause)
    local samples = TT.unresolvedSamples
    if (type(samples) ~= "table") then
        samples = {}
        TT.unresolvedSamples = samples
        TT.unresolvedSampleCount = 0
    end
    local n = (tonumber(TT.unresolvedSampleCount) or 0) + 1
    TT.unresolvedSampleCount = n
    local entry = {
        seq = n,
        cause = tostring(cause),
        at = math.floor(((type(GetTime) == "function" and GetTime()) or 0) * 1000) / 1000,
    }
    local tooltip = GameTooltip
    entry.shown = (tooltip and tooltip.IsShown and tooltip:IsShown()) or false
    entry.lines = (tooltip and type(tooltip.NumLines) == "function" and tooltip:NumLines()) or 0
    local owner = tooltip and type(tooltip.GetOwner) == "function" and tooltip:GetOwner() or nil
    local ownerName
    if (type(owner) == "table" and type(owner.GetName) == "function") then
        local okOwnerName, resolvedOwnerName = pcall(owner.GetName, owner)
        if (okOwnerName and type(resolvedOwnerName) == "string" and not isSecretValue(resolvedOwnerName)) then
            ownerName = resolvedOwnerName
        end
    end
    entry.owner = ownerName
    -- The same resolution the renderer uses, so the sample reports what the
    -- owner path actually saw instead of re-reading the fields itself.
    entry.ownerUnit = (getTooltipOwnerUnit(tooltip) ~= nil)
    local okUnit, _, unit = pcall(function() return tooltip:GetUnit() end)
    entry.getUnit = okUnit and (type(unit) ~= "nil") or false
    entry.getUnitType = okUnit and type(unit) or "error"
    ---@param frame TacoTipValue?
    ---@return string
    local function describeFrame(frame)
        if (frame == nil) then return "nil" end
        if (type(frame) ~= "table") then return type(frame) end
        local name
        if (type(frame.GetName) == "function") then
            local okName, frameName = pcall(frame.GetName, frame)
            if (okName and type(frameName) == "string") then name = frameName end
        end
        return name or "<unnamed frame>"
    end
    local focus
    if (type(TT.GetMouseFocus) == "function") then
        local okFocus, focused = pcall(TT.GetMouseFocus, TT)
        if (okFocus) then focus = focused end
    end
    entry.focus = describeFrame(focus)
    entry.mouseover = safeUnitExists("mouseover")
    -- A literal "mouseover" token, not a possibly-secret one.
    local moGUID = safeUnitGUID("mouseover")
    entry.mouseoverGUID = (type(moGUID) ~= "nil") and "plain" or "none"
    entry.tokenFromGUID = type(_G.UnitTokenFromGUID) == "function"
    local idx = ((n - 1) % UNRESOLVED_SAMPLE_CAP) + 1
    ---@cast samples table<integer, table>
    samples[idx] = entry
end

---@param unit string
---@return string?
function TT.restrictedUnitNameKey(unit)
    local fullName = TT.GetFullUnitName(unit)
    if (type(fullName) ~= "string" or isSecretValue(fullName) or fullName == "") then
        return nil
    end
    return "name:" .. fullName
end

---@class TacoTipPortraitModel : PlayerModel
---@field _tacoTipScale? number
---@field _tacoTipInvert? boolean
---@field _tacoTipAnchorSide? string
---@field _tacoTipPendingSetUnit? boolean
---@field _tacoTipFailedKey? string
---@field tacoTipSetRetries? integer
---@field tacoTipModelKey? string
---@field _tacoTipZoom? number

---@class TacoTipPortraitTexture : Texture
---@field _tacoTipScale? number
---@field _tacoTipInvert? boolean
---@field _tacoTipAnchorSide? string
---@field _tacoTipPendingSetUnit? boolean
---@field _tacoTipFailedKey? string
---@field tacoTipSetRetries? integer
---@field tacoTipModelKey? string
---@field _tacoTipZoom? number

---@param tooltip GameTooltip?
---@param portrait TacoTipPortraitModel?
---@param unit string
---@param source string?
---@param identity string?
---@return boolean
local function applyPortrait3DUnit(tooltip, portrait, unit, source, identity)
    if (type(portrait) ~= "table") then
        -- No model frame on this client/tooltip: nothing to apply.
        return true
    end
    -- identity is supplied by the identity-restricted caller only: those units
    -- have no GUID, and the readable name stands in for it (see
    -- TT.restrictedUnitNameKey).
    local uGuid = identity or ((unit and safeUnitGUID(unit)) or nil)
    local modelKey = (uGuid and not isSecretValue(uGuid)) and uGuid or unit
    portrait._tacoTipPendingSetUnit = nil
    if (portrait.tacoTipModelKey == modelKey) then
        TT.ev.portraitKeyHits = (TT.ev.portraitKeyHits or 0) + 1
        return false
    end
    if (portrait._tacoTipFailedKey == modelKey) then
        return true
    end
    if (portrait._tacoTipFailedKey ~= nil) then
        portrait._tacoTipFailedKey = nil
        portrait.tacoTipSetRetries = nil
    end

    local prevKey = portrait.tacoTipModelKey
    local canSet = true
    if (not isSecretValue(unit) and type(portrait.CanSetUnit) == "function") then
        local okCan, allowed = pcall(portrait.CanSetUnit, portrait, unit)
        if (okCan and not isSecretValue(allowed) and allowed == false) then
            canSet = false
        end
    end
    if (not canSet) then
        -- CanSetUnit returned false (unit not stream-ready/valid): clear any
        -- previous character mesh instead of caching the incoming modelKey
        -- over an unrelated or empty model.
        if (type(portrait.ClearModel) == "function") then
            pcall(portrait.ClearModel, portrait)
            TT.ev.portraitClearModelCalls = (TT.ev.portraitClearModelCalls or 0) + 1
        end
        portrait.tacoTipModelKey = nil
        portrait.tacoTipSetRetries = nil
        portrait._tacoTipFailedKey = nil
        portrait._tacoTipZoom = nil
        TT.ev.portraitCanSetFalse = (TT.ev.portraitCanSetFalse or 0) + 1
        recordPortraitTrace("canset-false", source, tooltip, portrait, {
            unit = unit,
            prevKey = prevKey,
            newKey = modelKey,
            uVis = safePortraitUnitVisible(unit),
            outcome = "hidden",
        })
        return true
    end

    -- Ensure the 3D PlayerModel is shown BEFORE ClearModel/SetUnit so the
    -- client attaches the unit camera/mesh cleanly instead of rejecting
    -- SetUnit on a frame hidden by clear-retain (Blizzard InspectPaperDollFrame).
    if (portrait.SetAlpha) then
        local okA, curA = true, nil
        if (portrait.GetAlpha) then
            okA, curA = pcall(portrait.GetAlpha, portrait)
        end
        if (not okA or isSecretValue(curA) or curA ~= 1) then
            portrait:SetAlpha(1)
        end
    end
    if ((not portrait.IsShown or not portrait:IsShown()) and portrait.Show) then
        portrait:Show()
    end

    -- Clear first so the previous character's mesh cannot persist while the
    -- new one streams in (pcall: ClearModel may be absent on some clients).
    TT.ev.portraitSetAttempts = (TT.ev.portraitSetAttempts or 0) + 1
    local okClear, errClear = pcall(portrait.ClearModel, portrait)
    if (okClear) then
        TT.ev.portraitClearModelCalls = (TT.ev.portraitClearModelCalls or 0) + 1
    elseif (errClear) then
        TT:RecordError("Portrait", errClear, "ClearModel")
    end
    local okCall, setResult = false, false
    if (not isSecretValue(unit)) then
        okCall, setResult = pcall(portrait.SetUnit, portrait, unit, false)
    end
    -- SetUnit reports success with a boolean, so a non-throwing false is still
    -- a failure. Caching it as tacoTipModelKey would leave the previous mesh
    -- under the new tooltip and make the retry counter unreachable.
    if (okCall and not isSecretValue(setResult) and setResult ~= false) then
        TT.ev.portraitSetSucceeded = (TT.ev.portraitSetSucceeded or 0) + 1
        portrait.tacoTipModelKey = modelKey
        portrait.tacoTipSetRetries = nil
        portrait._tacoTipFailedKey = nil
        -- SetUnit loads a fresh mesh and the camera returns to its default;
        -- re-apply the configured zoom after it.
        portrait._tacoTipZoom = nil
        recordPortraitTrace("setunit-ok", source, tooltip, portrait, {
            unit = unit, prevKey = prevKey, newKey = modelKey, outcome = "ok",
        })
        return false
    end

    local uVis = safePortraitUnitVisible(unit)
    local ttNotShown = (tooltip and tooltip.IsShown and not tooltip:IsShown()) and true or false
    if (okCall and setResult == false and (isForever or isRetail) and ttNotShown) then
        -- TooltipDataProcessor post-call runs before GameTooltip:Show(), so
        -- the model frame is not yet visible in the hierarchy; complete
        -- SetUnit inside onTooltipShow once the tooltip is laid out and shown.
        portrait.tacoTipModelKey = nil
        portrait._tacoTipPendingSetUnit = true
        TT.ev.portraitSetDeferred = (TT.ev.portraitSetDeferred or 0) + 1
        recordPortraitTrace("setunit-defer", source, tooltip, portrait, {
            unit = unit,
            prevKey = prevKey,
            newKey = modelKey,
            uVis = uVis,
            outcome = "pre-show",
        })
        return false
    end

    local retries = (portrait.tacoTipSetRetries or 0) + 1
    portrait.tacoTipSetRetries = retries
    if (identity) then
        TT.ev.portraitSetFailedRestricted = (TT.ev.portraitSetFailedRestricted or 0) + 1
    else
        TT.ev.portraitSetFailed = (TT.ev.portraitSetFailed or 0) + 1
    end
    if (not okCall and setResult) then
        TT:RecordError("Portrait", setResult, "SetUnit")
    end
    portrait.tacoTipModelKey = nil
    if (retries >= 2) then
        -- Mesh load failed or unavailable while shown; stop hammering SetUnit
        -- on subsequent renders without polluting tacoTipModelKey.
        portrait._tacoTipFailedKey = modelKey
    end
    recordPortraitTrace("setunit-fail", source, tooltip, portrait, {
        unit = unit,
        prevKey = prevKey,
        newKey = nil,
        uVis = uVis,
        outcome = (okCall and "retry-" or "err-retry-") .. tostring(retries),
    })
    return true
end

---@param tooltip GameTooltip
---@param unit string?
function TT:ApplyTooltipAppearance(tooltip, unit)
    ---@cast tooltip TacoTipTooltipFrame
    if (not tooltip) then
        return
    end

    local scale = (TacoTipConfig and TacoTipConfig.tooltip_scale) or 1
    applyFrameScale(tooltip, scale)

    unit = resolveTooltipUnit(tooltip, unit)

    applyTooltipBackdrop(tooltip)

    local tintR, tintG, tintB, isPlayerTooltip = getTooltipPlayerClassColor(tooltip, unit)
    local bgR = TacoTipConfig.tooltip_background_color_r or 0
    local bgG = TacoTipConfig.tooltip_background_color_g or 0
    local bgB = TacoTipConfig.tooltip_background_color_b or 0
    ---@type number?
    local borderR = TacoTipConfig.tooltip_border_color_r or 1
    ---@type number?
    local borderG = TacoTipConfig.tooltip_border_color_g or 1
    ---@type number?
    local borderB = TacoTipConfig.tooltip_border_color_b or 1

    if (TacoTipConfig.tooltip_background_use_class and isPlayerTooltip) then
        bgR, bgG, bgB = tintR, tintG, tintB
    end
    if ((TacoTipConfig.tooltip_border_use_class or TacoTipConfig.color_class) and isPlayerTooltip) then
        borderR, borderG, borderB = tintR, tintG, tintB
    end

    local bgAlpha = TacoTipConfig.tooltip_background_alpha or 0.85
    TT.ApplyTooltipBackgroundColor(tooltip, bgR, bgG, bgB, bgAlpha)
    applyTooltipBorderOverlay(tooltip, unit, borderR or 1, borderG or 1, borderB or 1)

    -- Defensive follow-up: re-apply the class-tinted border a short tick
    -- later in case the tooltip frame backdrop is refreshed after tooltip set.
    if ((TacoTipConfig.tooltip_border_use_class or TacoTipConfig.color_class) and isPlayerTooltip) then
        local state = getTooltipState(tooltip)
        cancelTooltipTimer(tooltip, "borderDeferTimer")
        local deferralGen = state.generation
        -- Always use a cancellable C_Timer.NewTimer handle so the follow-up
        -- can be cancelled by cancelDeferredAppearance() on tooltip clear /
        -- show. An uncancellable C_Timer.After here could fire on a later
        -- non-unit tooltip (bleed-through) or on a stale unit after rapid
        -- hover churn.
        local timer
        if (type(NewTimer) == "function") then
            timer = NewTimer(0.05, function()
                if (state.borderDeferTimer == timer) then
                    state.borderDeferTimer = nil
                end
                safeCall(function()
                    if (state.generation ~= deferralGen) then
                        return
                    end
                    if (not tooltip or not tooltip:IsShown()) then
                        return
                    end
                    local refreshed = tooltip.TacoTipPlayerClassColor
                    if (not refreshed) then
                        return
                    end
                    if (not TacoTipConfig.tooltip_border_use_class and not TacoTipConfig.color_class) then
                        return
                    end
                    applyTooltipBorderOverlay(tooltip, nil, refreshed.r, refreshed.g, refreshed.b)
                end)
            end)
            state.borderDeferTimer = timer
        end
    end

    applyTooltipFonts(tooltip)

    local portrait = ensureTooltipPortrait(tooltip)
    if (portrait) then
        if (TacoTipConfig.tooltip_portrait and unit) then
            -- Anchor once per side, not once per render.
            --
            -- The side is read from tooltip:GetRight() against the screen width.
            -- On Retail and WoW Forever our whole unit handler runs from the
            -- TooltipDataProcessor post-call, and TooltipDataHandler fires that
            -- BEFORE its own self:Show() -- the order is ProcessLines(), postcalls,
            -- then Show(). So the tooltip has never been laid out when we get
            -- here, and GetRight() is 0 on an unshown frame. That made the
            -- side-flip decide from garbage, re-evaluated on every render, and
            -- unanchor and re-anchor the portrait each time.
            --
            -- The side is therefore cached on the tooltip and only recomputed
            -- when something that can genuinely change it happens: a scale
            -- change, or the tooltip actually being shown. Cached first, then
            -- recomputed once from a laid-out frame, so the first anchor of a
            -- tooltip is still correct.
            anchorTooltipPortrait(tooltip, portrait, false)

            local is3D = TacoTipConfig.tooltip_portrait_3d
            -- 3D PlayerModel renders BOTH players and NPCs/enemies via SetUnit.
            -- The old UnitIsPlayer gate sent NPCs to SetPortraitTexture, which is
            -- a no-op on a Model frame and left the previous model visible (bleed).
            --
            -- The model must only be torn down when the unit actually CHANGED.
            -- SetUnit loads a mesh asynchronously, so clearing and reloading on
            -- every render blanks the portrait until the load resolves. This
            -- function runs at the end of EVERY successful unit render, and
            -- GearScore item loads complete asynchronously and re-drive it many
            -- times for the same unit, so an unconditional reload here strobed
            -- the model for as long as loads kept arriving.
            --
            -- The cache is keyed on the unit's GUID rather than the unit token:
            -- "mouseover" and "target" are different tokens for the same
            -- character, and a token-keyed cache would reload a model that is
            -- already showing the right person. UnitGUID is the identity that
            -- actually decides which mesh is correct.
            local hidePortrait = false
            -- Identity-restricted render (see resolveRestrictedWorldUnit): the
            -- client withheld this unit's GUID, so there is no identity to key
            -- the mesh on -- and the TOKEN is not one. "mouseover" is the same
            -- string for every enemy in the battleground, so keying on it would
            -- keep the previous opponent's face. A readable name stands in
            -- (PvP keeps a player's name readable); with no readable identity at
            -- all, no model is correct and a stale one is not.
            local restricted = getTooltipState(tooltip).restrictedUnit
            local modelIdentity
            if (restricted) then
                modelIdentity = safeUnitGUID(unit) or TT.restrictedUnitNameKey(unit)
            end
            if (restricted and not modelIdentity) then
                ---@cast portrait TacoTipPortraitModel|TacoTipPortraitTexture
                hidePortrait = true
                if (type(portrait.ClearModel) == "function") then
                    pcall(portrait.ClearModel, portrait)
                end
                portrait.tacoTipModelKey = nil
                portrait.tacoTipSetRetries = nil
                portrait._tacoTipFailedKey = nil
                TT.ev.portraitNoIdentity = (TT.ev.portraitNoIdentity or 0) + 1
            elseif (is3D and portrait.SetUnit) then
                ---@cast portrait TacoTipPortraitModel
                hidePortrait = applyPortrait3DUnit(tooltip, portrait --[[@as TacoTipPortraitModel]], unit, "appearance", modelIdentity)
                if (not hidePortrait) then
                    local zoom = TacoTipConfig.tooltip_portrait_zoom or 0.7
                    if (portrait._tacoTipZoom ~= zoom) then
                        pcall(portrait.SetPortraitZoom, portrait, zoom)
                        portrait._tacoTipZoom = zoom
                    end
                end
            else
                -- 2D fallback only when 3D model creation failed (portrait is a Texture).
                -- resolveTooltipUnit only returns a token that passed safeUnitExists,
                -- so it is already non-secret; SetPortraitTexture still declares
                -- SecretArguments = "AllowedWhenUntainted", so the token is tested
                -- at the call as well.
                if (type(unit) ~= "nil" and not isSecretValue(unit)) then
                    pcall(_G.SetPortraitTexture, portrait --[[@as Texture]], unit)
                    TT.ev.portrait2DSets = (TT.ev.portrait2DSets or 0) + 1
                    recordPortraitTrace("set-2d", "appearance", tooltip, portrait, {
                        unit = unit, outcome = "2d",
                    })
                end
            end
            -- The portrait keeps its own alpha. It used to be slaved to
            -- tooltip:GetAlpha() every render, plus a permanent 0.05s OnUpdate
            -- that polled the same value -- and on Retail and WoW Forever that
            -- read happens before Blizzard's own Show(), so it sampled a frame
            -- that had never been presented. The portrait was set from that
            -- unusable value and then walked back up by the poll, which is what
            -- read as the portrait dropping into frame. A frame that is not
            -- shown has no meaningful alpha to copy, so it is not copied.
            if (hidePortrait) then
                if (portrait.Hide) then
                    portrait:Hide()
                end
            else
                if (portrait.SetAlpha) then
                    local okA, curA = true, nil
                    if (portrait.GetAlpha) then
                        okA, curA = pcall(portrait.GetAlpha, portrait)
                    end
                    if (not okA or isSecretValue(curA) or curA ~= 1) then
                        portrait:SetAlpha(1)
                    end
                end
                if (not portrait.IsShown or not portrait:IsShown()) then
                    portrait:Show()
                end
            end
        else
            if (portrait.IsShown and portrait:IsShown()) then
                recordPortraitTrace("hide-disabled", "appearance", tooltip, portrait, {
                    unit = unit, outcome = "hidden",
                })
            end
            portrait:Hide()
        end
    end

    local barTexture = (TT.GetResolvedTooltipStatusBarTexture and TT:GetResolvedTooltipStatusBarTexture()) or
        TacoTipConfig.tooltip_bar_texture or "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill"
    if (tooltip == GameTooltip and GameTooltipStatusBar and GameTooltipStatusBar.SetStatusBarTexture) then
        callLabeled("tooltipHPBar", GameTooltipStatusBar, "SetStatusBarTexture", barTexture)
    end
    if (TacoTipPowerBar and TacoTipPowerBar.SetStatusBarTexture) then
        callLabeled("tooltipPowerBar", TacoTipPowerBar, "SetStatusBarTexture", barTexture)
    end
end

local function startPowerBarTicker()
    if (TacoTipPowerBar and not TacoTipPowerBar.updateTicker and type(NewTicker) == "function") then
        TacoTipPowerBar.updateTicker = NewTicker(POWERBAR_UPDATE_RATE, function()
            if (TacoTipPowerBar and TacoTipPowerBar:IsShown() and TacoTipPowerBar.Update) then
                TacoTipPowerBar:Update()
            end
        end)
    end
end

-- Whether a unit's power pool should show the tooltip power bar.
--
-- On Forever and Live, UnitPowerMax is SECRET when the unit's power is
-- restricted (UnitDocumentation.lua: SecretWhenUnitPowerMaxRestricted = true).
-- A secret value cannot be compared, but the status bar's SetMinMaxValues and
-- SetValue accept secret bar values (SecretArguments = "AllowedWhenTainted"
-- with SecretAspect.BarValue), so the bar must be shown and the values passed
-- through untouched. Non-secret clients keep the original "max > 0" gate.
---@param unit string?
---@return boolean
local function tooltipUnitHasVisiblePower(unit)
    -- UnitPowerMax declares SecretArguments = "AllowedWhenUntainted": a secret
    -- token is refused at the call itself, so it is tested here first. An
    -- unknown token reads as "no visible power", which is the same answer the
    -- refused call produced through the pcall below.
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitPowerMax) ~= "function") then
        return false
    end
    local okMax, maxPower = pcall(UnitPowerMax, unit)
    if (not okMax) then return false end
    if (isSecretValue(maxPower)) then
        return true
    end
    return maxPower ~= nil and maxPower > 0
end

-- Bounded retry gate for GearScore item data.
--
-- GetScore walks the equipped slots and, for every slot whose item data is not
-- cached, registers ContinueOnItemLoad callbacks. On the Classic family the
-- client's own AddCallback asks for that item on EVERY registration, so calling
-- GetScore on every unit render (5x/s) re-registers and re-requests the same
-- item for as long as the tooltip stays up. This gate makes one attempt, then
-- backs off 0.25s -> 0.5s -> 1s (capped) until the data arrives. A
-- completion callback or a fresh inspection resets the ladder.
--
-- It is a timestamp, not a state machine: no timer is scheduled and no work is
-- done between attempts. The next due time is checked on the next render.
do
    local GS_RETRY_FIRST = 0.25
    local GS_RETRY_MAX = 1
    local GS_RETRY_CAP = 512

    ---@param retries table<string, table>
    ---@param count integer?
    ---@param now number
    ---@return integer
    local function pruneRetryLedger(retries, count, now)
        local remaining = count or 0
        if (remaining < GS_RETRY_CAP) then
            return remaining
        end
        for k, v in pairs(retries) do
            if (type(v) ~= "table" or (now > 0 and (v.at or 0) <= now)) then
                retries[k] = nil
                remaining = math.max(remaining - 1, 0)
            end
        end
        if (remaining >= GS_RETRY_CAP) then
            local targetCount = math.floor(GS_RETRY_CAP / 2)
            local ordered = {}
            for k, v in pairs(retries) do
                ordered[#ordered + 1] = { key = k, at = (type(v) == "table" and v.at) or 0 }
            end
            ---@param a { key: string, at: number }
            ---@param b { key: string, at: number }
            ---@return boolean
            table.sort(ordered, function(a, b) return a.at < b.at end)
            for i = 1, #ordered do
                if (remaining <= targetCount) then break end
                retries[ordered[i].key] = nil
                remaining = math.max(remaining - 1, 0)
            end
        end
        return remaining
    end

    ---@param tableKey string
    ---@param countKey string
    ---@param guid string?
    local function clearRetryLedger(tableKey, countKey, guid)
        if (not guid or TT.isSecretValue(guid)) then return end
        local retries = TT[tableKey] --[[@as table<string, { at: number }>?]]
        if (retries and retries[guid]) then
            retries[guid] = nil
            TT[countKey] = math.max((TT[countKey] or 0) - 1, 0)
        end
    end

    ---@param tableKey string
    ---@param guid string?
    ---@param now number?
    ---@return boolean
    local function retryLedgerDue(tableKey, guid, now)
        if (not guid or TT.isSecretValue(guid) or not now or type(now) ~= "number" or now <= 0) then
            return true
        end
        local retries = TT[tableKey] --[[@as table<string, { at: number }>?]]
        local entry = retries and retries[guid] --[[@as { at: number }?]]
        return (not entry) or now >= entry.at
    end

    ---@param tableKey string
    ---@param countKey string
    ---@param guid string?
    ---@param now number?
    local function noteRetryLedger(tableKey, countKey, guid, now)
        if (not guid or TT.isSecretValue(guid) or not now or type(now) ~= "number" or now <= 0) then
            return
        end
        local retries = TT[tableKey] --[[@as table<string, { delay: number, at: number }>]]
        if (not retries) then
            retries = {}
            TT[tableKey] = retries
            TT[countKey] = 0
        end
        local entry = retries[guid] --[[@as { delay: number, at: number }?]]
        if (not entry) then
            if ((TT[countKey] or 0) >= GS_RETRY_CAP) then
                TT[countKey] = pruneRetryLedger(retries, TT[countKey] or 0, now)
            end
            entry = { delay = GS_RETRY_FIRST }
            retries[guid] = entry
            TT[countKey] = (TT[countKey] or 0) + 1
        end
        entry.at = now + entry.delay
        entry.delay = math.min(entry.delay * 2, GS_RETRY_MAX)
    end

    ---@param guid string?
    function TT.clearGearScoreRetry(guid)
        clearRetryLedger("_gsRetry", "_gsRetryCount", guid)
    end

    ---@param guid string?
    ---@param now number?
    ---@return boolean
    function TT.gearScoreRetryDue(guid, now)
        return retryLedgerDue("_gsRetry", guid, now)
    end

    ---@param guid string?
    ---@param now number?
    function TT.noteGearScoreRetry(guid, now)
        noteRetryLedger("_gsRetry", "_gsRetryCount", guid, now)
    end

    ---@param guid string?
    function TT.clearPawnRetry(guid)
        clearRetryLedger("_pawnRetry", "_pawnRetryCount", guid)
    end

    ---@param guid string?
    ---@param now number?
    ---@return boolean
    function TT.pawnRetryDue(guid, now)
        return retryLedgerDue("_pawnRetry", guid, now)
    end

    ---@param guid string?
    ---@param now number?
    function TT.notePawnRetry(guid, now)
        noteRetryLedger("_pawnRetry", "_pawnRetryCount", guid, now)
    end
end

-- Positive-score memo. Once every equipped item's data is cached, GetScore is a
-- pure read of the cached links -- but it rebuilds 20 Item wrappers, checks 20
-- item caches and reads 18 item infos on every call, and the unit tooltip calls
-- it five times a second. The cache record's `items` table is replaced wholesale
-- on every complete inspection (LibForeverInspector.lua:3782), so its identity
-- is the invalidation key: the same table means the same gear, so the score
-- cannot have changed. The player is excluded because their inventory is read
-- live and is not in that cache at all.
local GS_SCORE_MEMO_CAP = 512

do
    local memoSeq = 0

    ---@return integer
    local function nextMemoSeq()
        memoSeq = memoSeq + 1
        return memoSeq
    end

    ---@param memo table<string, table>
    ---@param count integer?
    ---@return integer
    local function evictScoreMemoHalf(memo, count)
        local remaining = count or 0
        if (remaining < GS_SCORE_MEMO_CAP) then
            return remaining
        end
        local target = math.floor(GS_SCORE_MEMO_CAP / 2)
        local ordered = {}
        for k, v in pairs(memo) do
            ordered[#ordered + 1] = { key = k, seq = (type(v) == "table" and v._seq) or 0 }
        end
        ---@param a { key: string, seq: integer }
        ---@param b { key: string, seq: integer }
        ---@return boolean
        table.sort(ordered, function(a, b) return a.seq < b.seq end)
        for i = 1, #ordered do
            if (remaining <= target) then break end
            memo[ordered[i].key] = nil
            remaining = math.max(remaining - 1, 0)
        end
        return remaining
    end

    ---@param guid string?
    ---@param items table?
    ---@return number?, number?
    function TT.getGearScoreMemo(guid, items)
        if (not guid or TT.isSecretValue(guid)) then
            return nil
        end
        -- WoW Forever unit-frame self has no inspect-cache record, so the
        -- items-keyed memo below can never answer for the player: CI:GetUnitData
        -- ("player") is nil and `items` is always nil here. Keep the last positive
        -- live score under a self-scoped record instead (the same shape as
        -- TT._selfPawnMemo at :2564/:2603). It is a single record, never keyed by
        -- GUID, and the identity test goes through safe* helpers, so no secret
        -- token reaches a comparison. Other clients keep the original
        -- items-keyed-only path unchanged.
        if (isForever and TT.safeEquals(guid, TT.safeUnitGUID("player"))) then
            local selfMemo = TT._selfGSMemo
            if (selfMemo and type(selfMemo.score) == "number" and selfMemo.score > 0
                    and not TT.isSecretValue(selfMemo.score)
                    and not TT.isSecretValue(selfMemo.ilvl)) then
                return selfMemo.score, selfMemo.ilvl
            end
            return nil
        end
        if (not items) then
            return nil
        end
        local memo = TT._gsMemo --[[@as table<string, table>?]]
        local entry = memo and memo[guid] --[[@as table?]]
        if (entry and entry.items == items and entry.score) then
            entry._seq = nextMemoSeq()
            return entry.score --[[@as number]], entry.ilvl --[[@as number?]]
        end
        return nil
    end

    ---@param guid string?
    ---@param items table?
    ---@param score number?
    ---@param ilvl number?
    function TT.setGearScoreMemo(guid, items, score, ilvl)
        if (not guid or TT.isSecretValue(guid) or not score or type(score) ~= "number"
                or TT.isSecretValue(score) or score <= 0
                or (type(ilvl) ~= "nil" and TT.isSecretValue(ilvl))) then
            return
        end
        -- Self has no inspect items, so it cannot use the items-keyed memo. On
        -- Forever keep the last positive live score in the self-scoped record so
        -- a transient zero live read cannot drop the row (VEX-1). Non-self units,
        -- including party1..4, and every other client keep the item-requiring
        -- path below unchanged.
        if (isForever and TT.safeEquals(guid, TT.safeUnitGUID("player"))) then
            TT._selfGSMemo = { score = score, ilvl = ilvl }
            if (type(TT.OnGearScoreComputed) == "function") then
                pcall(TT.OnGearScoreComputed, guid, score, ilvl)
            end
            return
        end
        if (not items) then
            return
        end
        local memo = TT._gsMemo --[[@as table<string, table>?]]
        if (not memo) then
            memo = {}
            TT._gsMemo = memo
            TT._gsMemoCount = 0
        end
        if (not memo[guid] and (TT._gsMemoCount or 0) >= GS_SCORE_MEMO_CAP) then
            TT._gsMemoCount = evictScoreMemoHalf(memo, TT._gsMemoCount or 0)
        end
        local entry = memo[guid] --[[@as table?]]
        if (not entry) then
            TT._gsMemoCount = (TT._gsMemoCount or 0) + 1
            entry = { items = items }
            memo[guid] = entry
        elseif (entry.items ~= items) then
            entry = { items = items }
            memo[guid] = entry
        end
        entry.score = score
        entry.ilvl = ilvl
        entry._seq = nextMemoSeq()
        if (type(TT.OnGearScoreComputed) == "function") then
            pcall(TT.OnGearScoreComputed, guid, score, ilvl, nil, items)
        end
    end

    ---@param guid string?
    ---@param items table?
    ---@param activeGroup integer?
    ---@return number?, string?, string?
    function TT.getPawnScoreMemo(guid, items, activeGroup)
        if (not guid or TT.isSecretValue(guid)) then
            return nil
        end
        activeGroup = activeGroup or 1
        -- Self never has an inspect-cache record, so the items-keyed memo below can
        -- never answer for the player. Keep the last live Pawn score under its own
        -- key instead; without this the line was computed on one render and then
        -- missing on the next (the blink).
        if (TT.safeEquals(guid, TT.safeUnitGUID("player"))) then
            local selfMemo = TT._selfPawnMemo --[[@as table?]]
            if (selfMemo) then
                local groupMemo = selfMemo[activeGroup] --[[@as { pawnScore?: number, pawnSpecName?: string, pawnSpecColor?: string }?]]
                if (groupMemo and groupMemo.pawnScore ~= nil) then
                    return groupMemo.pawnScore, groupMemo.pawnSpecName, groupMemo.pawnSpecColor
                end
                if (selfMemo.pawnGroup == activeGroup and selfMemo.pawnScore ~= nil) then
                    return selfMemo.pawnScore --[[@as number?]], selfMemo.pawnSpecName --[[@as string?]], selfMemo.pawnSpecColor --[[@as string?]]
                end
            end
            return nil
        end
        if (not items) then
            return nil
        end
        local memo = TT._gsMemo --[[@as table<string, table>?]]
        local entry = memo and memo[guid] --[[@as table?]]
        if (entry and entry.items == items) then
            entry._seq = nextMemoSeq()
            local pawnScores = entry.pawnScores --[[@as table<integer, table>?]]
            local groupMemo = pawnScores and pawnScores[activeGroup] --[[@as { pawnScore?: number, pawnSpecName?: string, pawnSpecColor?: string }?]]
            if (groupMemo and groupMemo.pawnScore ~= nil) then
                return groupMemo.pawnScore, groupMemo.pawnSpecName, groupMemo.pawnSpecColor
            end
            if (entry.pawnGroup == activeGroup and entry.pawnScore ~= nil) then
                return entry.pawnScore --[[@as number?]], entry.pawnSpecName --[[@as string?]], entry.pawnSpecColor --[[@as string?]]
            end
        end
        return nil
    end

    ---@param guid string?
    ---@param items table?
    ---@param activeGroup integer?
    ---@param pawnScore number?
    ---@param specName string?
    ---@param specColor string?
    function TT.setPawnScoreMemo(guid, items, activeGroup, pawnScore, specName, specColor)
        if (not guid or TT.isSecretValue(guid) or not pawnScore or type(pawnScore) ~= "number"
                or TT.isSecretValue(pawnScore) or pawnScore < 0) then
            return
        end
        if (TT.isSecretValue(specName)) then specName = nil end
        if (TT.isSecretValue(specColor)) then specColor = nil end
        activeGroup = activeGroup or 1
        if (TT.safeEquals(guid, TT.safeUnitGUID("player"))) then
            TT._selfPawnMemo = TT._selfPawnMemo or {}
            TT._selfPawnMemo[activeGroup] = {
                pawnGroup = activeGroup,
                pawnScore = pawnScore,
                pawnSpecName = specName,
                pawnSpecColor = specColor,
            }
            TT._selfPawnMemo.pawnGroup = activeGroup
            TT._selfPawnMemo.pawnScore = pawnScore
            TT._selfPawnMemo.pawnSpecName = specName
            TT._selfPawnMemo.pawnSpecColor = specColor
            return
        end
        if (not items) then
            return
        end
        local memo = TT._gsMemo --[[@as table<string, table>?]]
        if (not memo) then
            memo = {}
            TT._gsMemo = memo
            TT._gsMemoCount = 0
        end
        if (not memo[guid] and (TT._gsMemoCount or 0) >= GS_SCORE_MEMO_CAP) then
            TT._gsMemoCount = evictScoreMemoHalf(memo, TT._gsMemoCount or 0)
        end
        local entry = memo[guid] --[[@as table?]]
        if (not entry) then
            TT._gsMemoCount = (TT._gsMemoCount or 0) + 1
            entry = { items = items, pawnScores = {} }
            memo[guid] = entry
        elseif (entry.items ~= items) then
            entry = { items = items, pawnScores = {} }
            memo[guid] = entry
        end
        entry.pawnScores = entry.pawnScores or {}
        entry.pawnScores[activeGroup] = {
            pawnGroup = activeGroup,
            pawnScore = pawnScore,
            pawnSpecName = specName,
            pawnSpecColor = specColor,
        }
        entry.pawnGroup = activeGroup
        entry.pawnScore = pawnScore
        entry.pawnSpecName = specName
        entry.pawnSpecColor = specColor
        entry._seq = nextMemoSeq()
    end
end

---@param guid string?
function TT.clearGearScoreMemo(guid)
    local memo = TT._gsMemo
    if (memo and guid and memo[guid]) then
        memo[guid] = nil
        TT._gsMemoCount = math.max((TT._gsMemoCount or 0) - 1, 0)
    end
end

---@param tooltip table?
---@return boolean
function TT.IsTooltipActiveForRefresh(tooltip)
    if (not tooltip) then
        return false
    end
    if (tooltip.IsShown and not tooltip:IsShown()) then
        return false
    end
    local state = getTooltipState(tooltip)
    if (state and state.isFadingOut) then
        return false
    end
    return true
end

-- When the tooltip's owner is a Blizzard UnitFrame (PlayerFrame, TargetFrame,
-- FocusFrame, PartyMemberFrame, CompactUnitFrame), refreshing via
-- UnitFrame_UpdateTooltip(owner) preserves the post-SetUnit lines Blizzard
-- appends on Retail and WoW Forever (blank line + UNIT_POPUP_RIGHT_CLICK in
-- Blizzard_UnitFrame/Mainline/UnitFrame.lua:392-395) so an asynchronous
-- inspect or item-load completion does not make the tooltip jump by two lines
-- until the next 0.2s GameTooltip_OnUpdate tick.
do
---@param info table?
---@param mode "unit"|"item"
---@param ttUnit string?
---@param secretsApi table?
---@return boolean
local function isTooltipInfoEntrySafe(info, mode, ttUnit, secretsApi)
    if (type(info) ~= "table" or isSecretValue(info)) then
        return false
    end
    if (TT.tooltipDataReadable and not TT.tooltipDataReadable(info)) then
        return false
    end
    if (type(info.getterFunction) ~= "nil") then
        return false
    end
    local getterName = info.getterName
    if (isSecretValue(getterName)) then
        return false
    end
    if (mode == "unit") then
        if (getterName ~= "GetUnit" and getterName ~= "GetWorldCursor") then
            return false
        end
    elseif (type(getterName) == "string" and (string.find(getterName, "^GetUnitAura")
            or string.find(getterName, "^GetUnitBuff")
            or string.find(getterName, "^GetUnitDebuff")
            or string.find(getterName, "^GetLoot"))) then
        return false
    end
    local getterArgs = info.getterArgs
    if (type(getterArgs) ~= "nil") then
        if (isSecretValue(getterArgs) or type(getterArgs) ~= "table") then
            return false
        end
        if (TT.tooltipDataReadable and not TT.tooltipDataReadable(getterArgs)) then
            return false
        end
        for _, argVal in pairs(getterArgs) do
            if (isSecretValue(argVal)) then
                return false
            end
        end
        if (mode == "unit" and getterName == "GetUnit" and type(getterArgs[1]) == "string" and getterArgs[1] ~= ttUnit
                and type(secretsApi) == "table" and type(secretsApi.ShouldUnitIdentityBeSecret) == "function") then
            local okArgSec, isArgSec = pcall(secretsApi.ShouldUnitIdentityBeSecret, getterArgs[1])
            if (not okArgSec or isSecretValue(isArgSec) or isArgSec == true) then
                return false
            end
        end
    end
    local primaryData = info.tooltipData
    if (type(primaryData) ~= "nil") then
        if (isSecretValue(primaryData) or type(primaryData) ~= "table") then
            return false
        end
        if (TT.tooltipDataReadable and not TT.tooltipDataReadable(primaryData)) then
            return false
        end
        if (isSecretValue(primaryData.guid)) then
            return false
        end
        local lines = primaryData.lines
        if (type(lines) ~= "nil") then
            if (isSecretValue(lines) or type(lines) ~= "table") then
                return false
            end
            if (TT.tooltipDataReadable and not TT.tooltipDataReadable(lines)) then
                return false
            end
            for i = 1, #lines do
                local line = lines[i]
                if (isSecretValue(line)) then
                    return false
                end
                if (type(line) == "table") then
                    if (TT.tooltipDataReadable and not TT.tooltipDataReadable(line)) then
                        return false
                    end
                    if (isSecretValue(line.unitToken)) then
                        return false
                    end
                end
            end
        end
    end
    return true
end

---@param tooltip table?
---@param mode "unit"|"item"
---@param ttUnit string?
---@return boolean
function TT.canSafelyRefreshTooltip(tooltip, mode, ttUnit)
    if (not tooltip or isForeverLootTooltip(tooltip)) then
        return false
    end
    local secretsApi = _G.C_Secrets --[[@as table?]]
    if (mode == "unit" and type(ttUnit) == "string"
            and type(secretsApi) == "table" and type(secretsApi.ShouldUnitIdentityBeSecret) == "function") then
        local okSecId, isSecId = pcall(secretsApi.ShouldUnitIdentityBeSecret, ttUnit)
        if (not okSecId or isSecretValue(isSecId) or isSecId == true) then
            return false
        end
    end
    local getPrimaryInfoFn = (rawget(tooltip, "GetPrimaryTooltipInfo") or tooltip["GetPrimaryTooltipInfo"]) --[[@as function?]]
    if (type(getPrimaryInfoFn) == "function") then
        local okInfo, primaryInfo = pcall(getPrimaryInfoFn, tooltip)
        if (not okInfo or not isTooltipInfoEntrySafe(primaryInfo, mode, ttUnit, secretsApi)) then
            return false
        end
    end
    local infoList = rawget(tooltip, "infoList")
    if (type(infoList) ~= "nil") then
        if (isSecretValue(infoList) or type(infoList) ~= "table") then
            return false
        end
        if (TT.tooltipDataReadable and not TT.tooltipDataReadable(infoList)) then
            return false
        end
        for i = 1, #infoList do
            if (not isTooltipInfoEntrySafe(infoList[i], mode, ttUnit, secretsApi)) then
                return false
            end
        end
    end
    return true
end
end

---@param ttUnit string?
---@param useTooltipUpdater boolean?
---@return TacoTipValue?
local function refreshUnitTooltip(ttUnit, useTooltipUpdater)
    if (not ttUnit or isSecretValue(ttUnit) or not TT.IsTooltipActiveForRefresh(GameTooltip)) then
        return nil
    end
    if (not TT.canSafelyRefreshTooltip(GameTooltip, "unit", ttUnit)) then
        return nil
    end
    local owner = (GameTooltip and type(GameTooltip.GetOwner) == "function") and GameTooltip:GetOwner() or nil
    local unitUpdater = _G.UnitFrame_UpdateTooltip
    if (owner and safeEquals(rawget(owner, "unit"), ttUnit) and type(unitUpdater) == "function" and owner.UpdateTooltip == unitUpdater) then
        unitUpdater(owner)
        return nil
    end
    if (useTooltipUpdater and GameTooltip.UpdateTooltip) then
        GameTooltip:UpdateTooltip()
        return nil
    end
    -- Modern data-pipeline clients (Forever, Retail): RefreshData() rebuilds
    -- from the tooltip's existing infoList (preserving GetWorldCursor and its
    -- fadeOut flag so mousing off a 3D world player still dismisses the tip).
    -- Calling GameTooltip:SetUnit() here would overwrite getterName="GetWorldCursor"
    -- with getterName="GetUnit", breaking SetWorldCursor's mouse-off FadeOut/Hide.
    local refreshDataFn = (rawget(GameTooltip, "RefreshData") or GameTooltip["RefreshData"]) --[[@as function?]]
    if (type(refreshDataFn) == "function") then
        return refreshDataFn(GameTooltip) --[[@as TacoTipValue?]]
    end
    -- Fallthrough: no owner unit-frame updater and no engine updater. A full
    -- SetUnit is the re-drive that clears the client's own rows before the
    -- renderer rebuilds them. (Forever shares this path: its stale-row fix
    -- lives in the unit handler's header drop, which runs on every delivery,
    -- so no family needs its own re-drive shape here.)
    return GameTooltip:SetUnit(ttUnit) --[[@as TacoTipValue?]]
end

-- Coalescing trailing debounce for late refreshes (GearScore item-load
-- completions and library inspect events). An isolated late event renders
-- immediately; any subsequent arrival for the same GUID within REFRESH_WINDOW
-- schedules one trailing render instead of rebuilding the tooltip once per
-- arriving item. Once a trailing timer is armed for that GUID, further arrivals
-- reuse the existing handle without cancelling/reallocating timers or starving
-- updates past REFRESH_WINDOW. guid arguments are plain, secret-guarded GUIDs
-- from the callers and are revalidated against the live tooltip at fire time.
do
    local REFRESH_WINDOW = 0.25

    ---@param expectedTimer table?
    local function firePendingRefresh(expectedTimer)
        local state = getTooltipState(GameTooltip)
        if (expectedTimer ~= nil and state.lateRefreshTimer ~= expectedTimer) then
            return
        end
        state.lateRefreshTimer = nil
        local useUpdater = (state.lateRefreshUseUpdater == true)
        state.lateRefreshUseUpdater = nil
        if (not TT.IsTooltipActiveForRefresh(GameTooltip)) then
            state.lateRefreshGUID = nil
            return
        end
        local u = resolveTooltipUnit(GameTooltip)
        if (not u) then
            state.lateRefreshGUID = nil
            return
        end
        local g = state.lateRefreshGUID
        if (type(g) == "nil" or not safeEquals(safeUnitGUID(u), g)) then
            state.lateRefreshGUID = nil
            return
        end
        local now = (type(GetTime) == "function") and GetTime() or 0
        state.lateRefreshAt = (type(now) == "number" and now > 0) and now or nil
        state.lateRefreshGUID = g
        local ok, err = pcall(refreshUnitTooltip, u, useUpdater)
        if (not ok and err) then
            TT:RecordError("LateRefresh", err)
        end
    end

    ---@param ttUnit string?
    ---@param guid string?
    ---@param useUpdater boolean?
    ---@param forceImmediate boolean?
    function TT.schedulePendingUnitRefresh(ttUnit, guid, useUpdater, forceImmediate)
        -- useUpdater preserves each caller's original refresh path: the
        -- GearScore callback re-drives UpdateTooltip, the inspect event goes
        -- through RefreshData/SetUnit. Only the timing is coalesced.
        local state = getTooltipState(GameTooltip)
        local now = (type(GetTime) == "function") and GetTime() or 0
        local validNow = (type(now) == "number" and now > 0)
        local plainGUID = (type(guid) ~= "nil" and not TT.isSecretValue(guid)) and guid or nil
        if (not forceImmediate and plainGUID ~= nil and type(NewTimer) == "function") then
            if (state.lateRefreshTimer ~= nil and safeEquals(state.lateRefreshGUID, plainGUID)) then
                if (useUpdater == true) then
                    state.lateRefreshUseUpdater = true
                end
                return
            end
            local recent = (validNow and type(state.lateRefreshAt) == "number"
                and safeEquals(state.lateRefreshGUID, plainGUID)
                and (now - state.lateRefreshAt) >= 0
                and (now - state.lateRefreshAt) < REFRESH_WINDOW)
            if (recent) then
                cancelTooltipTimer(GameTooltip, "lateRefreshTimer")
                state.lateRefreshGUID = plainGUID
                state.lateRefreshUseUpdater = (useUpdater == true) and true or nil
                local remaining = math.max(0.05, REFRESH_WINDOW - (now - (state.lateRefreshAt or now)))
                local timer
                timer = NewTimer(remaining, function()
                    firePendingRefresh(timer)
                end)
                if (timer) then
                    state.lateRefreshTimer = timer
                    return
                end
            end
        end
        cancelTooltipTimer(GameTooltip, "lateRefreshTimer")
        state.lateRefreshAt = validNow and now or nil
        state.lateRefreshGUID = plainGUID
        state.lateRefreshUseUpdater = nil
        local ok, err = pcall(refreshUnitTooltip, ttUnit, useUpdater == true)
        if (not ok and err) then
            TT:RecordError("LateRefresh", err)
        end
    end

    ---@param clearStamp boolean?
    function TT.cancelPendingUnitRefresh(clearStamp)
        local state = getTooltipState(GameTooltip)
        cancelTooltipTimer(GameTooltip, "lateRefreshTimer")
        state.lateRefreshUseUpdater = nil
        if (clearStamp) then
            state.lateRefreshAt = nil
            state.lateRefreshGUID = nil
        end
        -- Without clearStamp (e.g. handleTooltipSetUnit at the head of every
        -- render, including one a late refresh itself drives), the stamp pair
        -- (lateRefreshAt/lateRefreshGUID) deliberately survives so bursts can
        -- coalesce across renders. Real teardowns pass clearStamp = true.
    end
end

-- Re-entrancy guard for the GearScore completion callback.
--
-- itemcacheCB (gearscore.lua) and its Pawn twin fire this once an item load
-- completes. The call below re-drives the tooltip, which re-runs the whole
-- pipeline: our unit post-call recomputes GearScore, which registers further
-- item loads, which complete and call straight back in here. That nesting is
-- unbounded, and on a unit frame it shows as the tooltip resetting over and over
-- in the same spot -- the anchor never changes, only the content is rebuilt,
-- many times a second, for as long as the mouse rests there.
--
-- A nested call for the guid we are already servicing is satisfied by the call
-- in progress, so it is dropped. A nested call for a DIFFERENT guid is deferred
-- and run once after we unwind, so no work is lost. The common, non-nested case
-- is unchanged.
do
    local gsCallbackActive = false
    local gsCallbackQueue = {}
    local GS_CALLBACK_QUEUE_CAP = 16
    local OFF_HOVER_COALESCE_WINDOW = 0.08
    local offHoverWarmAt = {}
    local offHoverWarmAtCount = 0
    local offHoverWarmPending = {}
    local offHoverWarmTimerActive = false

    -- Silently computes and caches a positive GearScore when an asynchronous
    -- item load completes after the cursor has already left that unit, so the
    -- next hover gets an immediate memo hit instead of re-scoring from scratch.
    ---@param guid string?
    ---@param allowCallback boolean?
    local function warmGearScoreMemoForGUID(guid, allowCallback)
        if (not guid or TT.isSecretValue(guid) or safeEquals(guid, safeUnitGUID("player"))) then return end
        if (not (CI and type(CI.GetUnitData) == "function")) then return end
        local gsEngine = _G.TT_GS or GearScore
        if (not (gsEngine and type(gsEngine.GetScore) == "function")) then return end
        local okD, data = pcall(CI.GetUnitData, CI, guid)
        if (not okD or not data or type(data) ~= "table" or not data.items or data.incomplete) then return end
        if (TT.getGearScoreMemo(guid, data.items)) then return end
        ---@type boolean, number?, number?
        local okS, gs, ilvl = pcall(gsEngine.GetScore, gsEngine, guid, allowCallback == true)
        if (okS and type(gs) == "number" and gs > 0 and type(ilvl) == "number") then
            TT.setGearScoreMemo(guid, data.items, gs, ilvl)
            TT.ev.gsBackgroundWarm = (TT.ev.gsBackgroundWarm or 0) + 1
        elseif (okS and (not gs or gs == 0)) then
            -- ContinueOnItemLoad inside GetScore(guid, true) already requested
            -- uncached items; mark them warmed so WarmGearItemData / Pawn /
            -- Extras do not fire duplicate bursts in the same 2s window.
            if (allowCallback == true and type(TT.MarkGearItemsWarmed) == "function") then
                TT.MarkGearItemsWarmed(data.items)
            else
                TT:WarmGearItemData(guid)
            end
        end
    end

    ---@param guid string?
    ---@param allowCallback boolean?
    local function warmPawnScoreMemoForGUID(guid, allowCallback)
        if (not guid or TT.isSecretValue(guid) or safeEquals(guid, safeUnitGUID("player"))) then return end
        if (not (isPawnLoaded and TT_PAWN and type(TT_PAWN.GetScore) == "function")) then return end
        if (not (TacoTipConfig and TacoTipConfig.show_pawn_player)) then return end
        if (not (CI and type(CI.GetUnitData) == "function")) then return end
        local okD, data = pcall(CI.GetUnitData, CI, guid)
        if (not okD or not data or type(data) ~= "table" or not data.items or data.incomplete) then return end
        local activeGroup = (CI.GetActiveTalentGroup and CI:GetActiveTalentGroup(guid)) or 1
        if (TT.getPawnScoreMemo(guid, data.items, activeGroup) ~= nil) then return end
        local okP, pScore, pSpec, pColor, pReady = pcall(TT_PAWN.GetScore, TT_PAWN,
            guid, allowCallback == true, activeGroup)
        if (not okP) then return end
        if (type(pScore) == "number" and pScore > 0) then
            TT.setPawnScoreMemo(guid, data.items, activeGroup, pScore, pSpec, pColor)
        elseif (pReady == true) then
            TT.setPawnScoreMemo(guid, data.items, activeGroup, 0, pSpec or "", pColor or "|cffffffff")
        elseif (pReady == false) then
            TT:WarmGearItemData(guid)
        end
    end

    ---@param guid string?
    ---@param allowCallback boolean?
    function TT.warmBackgroundScoresForGUID(guid, allowCallback)
        local wantGS = TacoTipConfig and TacoTipConfig.show_gs_player
        if (wantGS) then
            warmGearScoreMemoForGUID(guid, allowCallback == true)
        end
        warmPawnScoreMemoForGUID(guid, (allowCallback == true) and (not wantGS))
    end

    ---@param guid string
    local function enqueuePendingGSCallback(guid)
        for i = 1, #gsCallbackQueue do
            if (safeEquals(gsCallbackQueue[i], guid)) then
                return
            end
        end
        if (#gsCallbackQueue >= GS_CALLBACK_QUEUE_CAP) then
            table.remove(gsCallbackQueue, 1)
        end
        gsCallbackQueue[#gsCallbackQueue + 1] = guid
    end

    local function flushOffHoverWarm()
        offHoverWarmTimerActive = false
        local pending = offHoverWarmPending
        offHoverWarmPending = {}
        local now = (type(GetTime) == "function") and GetTime() or 0
        for g in pairs(pending) do
            if (offHoverWarmAt[g] == nil) then
                offHoverWarmAtCount = offHoverWarmAtCount + 1
            end
            offHoverWarmAt[g] = now
            warmGearScoreMemoForGUID(g, false)
            warmPawnScoreMemoForGUID(g, false)
        end
    end

    ---@param guid string?
    local function scheduleOffHoverWarm(guid)
        if (not guid or TT.isSecretValue(guid)) then return end
        local now = (type(GetTime) == "function") and GetTime() or 0
        local last = offHoverWarmAt[guid]
        local withinWindow = (last ~= nil and now > 0 and (now - last) < OFF_HOVER_COALESCE_WINDOW)
        local timerAfter = _G.C_Timer and _G.C_Timer.After
        if (not withinWindow or type(timerAfter) ~= "function") then
            if (offHoverWarmAtCount > 128) then
                safeWipe(offHoverWarmAt)
                offHoverWarmAtCount = 0
            end
            if (offHoverWarmAt[guid] == nil) then
                offHoverWarmAtCount = offHoverWarmAtCount + 1
            end
            offHoverWarmAt[guid] = now
            warmGearScoreMemoForGUID(guid, false)
            warmPawnScoreMemoForGUID(guid, false)
            return
        end
        offHoverWarmPending[guid] = true
        TT.ev.gsOffHoverCoalesced = (TT.ev.gsOffHoverCoalesced or 0) + 1
        if (not offHoverWarmTimerActive) then
            offHoverWarmTimerActive = true
            local okT = pcall(timerAfter, OFF_HOVER_COALESCE_WINDOW, flushOffHoverWarm)
            if (not okT) then
                flushOffHoverWarm()
            end
        end
    end

    ---@param guid string
    local function runGSCallback(guid)
        if (not TT.IsTooltipActiveForRefresh(GameTooltip)) then
            TT.ev.gsCallbackNoUnit = (TT.ev.gsCallbackNoUnit or 0) + 1
            scheduleOffHoverWarm(guid)
            return
        end
        local ttUnit = resolveTooltipUnit(GameTooltip)
        if (not ttUnit) then
            -- An item-load completion is not a render. "The tooltip no longer
            -- shows that unit" is a normal state (the cursor moved, the tooltip
            -- hid), so it is counted separately and never as a resolution failure.
            TT.ev.gsCallbackNoUnit = (TT.ev.gsCallbackNoUnit or 0) + 1
            scheduleOffHoverWarm(guid)
            return
        end
        local ttGUID = safeUnitGUID(ttUnit)
        if (not safeEquals(ttGUID, guid)) then
            TT.ev.gsCallbackWrongUnit = (TT.ev.gsCallbackWrongUnit or 0) + 1
            scheduleOffHoverWarm(guid)
            return
        end
        -- The scheduling call pcall's the refresh itself: this is a global
        -- callback reached from the item-load path, and a throw here would either
        -- leave the guard latched (silently killing every later callback) or
        -- surface as an unrelated error from deep inside a load handler. The
        -- scheduler coalesces GearScore/Pawn/inspect arrivals landing in the
        -- same burst into one trailing render; an isolated completion renders
        -- immediately (warming branches above are unchanged).
        local state = getTooltipState(GameTooltip)
        local forceNow = (state.lateRefreshPendingGS == true)
        state.lateRefreshPendingGS = nil
        TT.schedulePendingUnitRefresh(ttUnit, ttGUID, true, forceNow)
    end

    ---@param guid string?
    function TacoTip_GSCallback(guid)
        if (not guid or TT.isSecretValue(guid)) then return end
        TT.ev.gsCallback = (TT.ev.gsCallback or 0) + 1
        -- The data this ladder was waiting for has arrived (or the client has just
        -- finished with it); the next render starts from a clean attempt.
        TT.clearGearScoreRetry(guid)
        TT.clearPawnRetry(guid)
        TT.clearGearScoreMemo(guid)
        if (gsCallbackActive) then
            TT.ev.gsCallbackReentrant = (TT.ev.gsCallbackReentrant or 0) + 1
            enqueuePendingGSCallback(guid)
            return
        end
        gsCallbackActive = true
        runGSCallback(guid)
        while (#gsCallbackQueue > 0) do
            local nextGUID = table.remove(gsCallbackQueue, 1)
            if (nextGUID and not safeEquals(nextGUID, guid)) then
                guid = nextGUID
                runGSCallback(nextGUID)
            end
        end
        gsCallbackActive = false
    end
end

-- Re-drives the unit tooltip that is on screen right now. Used by the Tooltip
-- Style dropdowns so a selection applies to the open tooltip immediately.
--
-- Forever-only: other families keep their existing behaviour (the option is
-- persisted and applied on the next render, exactly as before). Returns true
-- only when a Forever unit tooltip was actually rebuilt.
---@return boolean
function TT:RefreshOpenUnitTooltip()
    if (not isForever) then
        return false
    end
    if (not (GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown())) then
        return false
    end
    local unit = resolveTooltipUnit(GameTooltip)
    if (not unit) then
        local ok, _, retUnit = pcall(GameTooltip.GetUnit, GameTooltip)
        if (ok) then
            unit = retUnit
        end
    end
    if (not safeUnitExists(unit)) then
        return false
    end
    if (type(unit) ~= "string") then
        return false
    end
    local ok, err = pcall(refreshUnitTooltip, unit, true)
    if (not ok and err) then
        TT:RecordError("RefreshOpenUnitTooltip", tostring(err))
    end
    return ok
end

---@return boolean
function TT.RefreshShownTooltipAppearance()
    if (not GameTooltip or not GameTooltip.IsShown or not GameTooltip:IsShown()) then
        return false
    end
    if (isForeverLootTooltip(GameTooltip)) then
        TT.RestoreNativeNineSlice(GameTooltip)
        return false
    end
    local unit = resolveTooltipUnit(GameTooltip)
    if (unit and safeUnitExists(unit)) then
        TT:ApplyTooltipAppearance(GameTooltip, unit)
        return true
    end
    applyTooltipBackdrop(GameTooltip)
    resetTooltipBorderToDefault(GameTooltip)
    local state = getTooltipState(GameTooltip)
    local savedItemBorderColor = state and state.itemBorderColor
    if (savedItemBorderColor and TacoTipConfig.tooltip_border_item_quality ~= false) then
        applyTooltipBorderOverlay(GameTooltip, nil, savedItemBorderColor.r, savedItemBorderColor.g,
            savedItemBorderColor.b)
    end
    applyTooltipFonts(GameTooltip)
    return true
end

---@param tooltip table?
local function cancelDelayedTooltip(tooltip)
    cancelTooltipTimer(tooltip, "delayedTooltipTimer")
end

-- F3: track the deferred border re-apply timers so a fast tooltip recycle
-- (map/minimap POI cycling) cannot paint a stale class border one frame late.
-- Both the class-tinted border deferral (onTooltipShow) and the defensive
-- backdrop re-apply (ApplyTooltipAppearance) schedule a cancellable
-- C_Timer.NewTimer handle — cancelDelayedTooltip() only cancels the unit
-- tooltip timer, so these must also be cancelled explicitly on every
-- clear/show so a stale follow-up can never fire on a later non-unit tooltip.
-- (borderDeferTimer / classBorderDeferTimer are per-tooltip state fields.)
---@param tooltip table?
local function cancelDeferredAppearance(tooltip)
    cancelTooltipTimer(tooltip, "borderDeferTimer")
    cancelTooltipTimer(tooltip, "classBorderDeferTimer")
end

---@param tooltip table?
local function cancelFadeTimer(tooltip)
    cancelTooltipTimer(tooltip, "fadeTimer")
end

-- keepModel, not destroyModel, and the default is TEAR-DOWN.
--
-- A GearScore item load completes asynchronously and re-enters the whole
-- pipeline through TacoTip_GSCallback -> GameTooltip:SetUnit for the SAME unit.
-- That is not a unit change, but the teardown used to Hide() the portrait on it
-- regardless, because the Hide() sat OUTSIDE the destroy guard. The model
-- survived; the FRAME did not. So the portrait was hidden and re-shown once per
-- item that finished loading, on an unchanged character, and with a
-- tooltip_delay or the border deferral in flight the re-show lands after the
-- hide -- the drop-and-slide, on a model that never needed to change.
--
-- Only onTooltipSetUnit can prove the unit did not change, and it is the single
-- caller that passes this argument. Every other caller -- item, spell, quest,
-- map POI, and a unit tooltip with no unit resolved -- defaults to teardown:
-- those tooltips have no unit at all, so a character model is meaningless there
-- and is freed rather than left resident and hidden.
-- Drops the power-bar padding from one tooltip. Padding is a property of the
-- tooltip that is only meaningful while the bar is shown, so it is cleared on
-- every real teardown and whenever the bar is hidden -- and the memo is reset
-- with it, or the power-bar block's `_tacoTipPadding ~= 10` guard would skip
-- the re-apply forever (the 0.8.8 lifecycle bug).
---@param tooltip table?
---@return boolean
function TT.CanMutateTooltipLayout(tooltip)
    if (not tooltip) then
        return false
    end
    if (type(tooltip.IsForbidden) == "function") then
        local okF, forb = pcall(tooltip.IsForbidden, tooltip)
        if (not okF or isSecretValue(forb) or forb == true) then
            return false
        end
    end
    if (type(InCombatLockdown) == "function") then
        local okC, inCombat = pcall(InCombatLockdown)
        if (okC and not isSecretValue(inCombat) and inCombat == true and type(tooltip.IsProtected) == "function") then
            local okP, prot = pcall(tooltip.IsProtected, tooltip)
            if (not okP or isSecretValue(prot) or prot == true) then
                return false
            end
        end
    end
    return true
end

---@param tooltip table?
local function clearPowerBarPadding(tooltip)
    if (not tooltip or not tooltip._tacoTipPaddingSet) then
        return
    end
    if (not TT.CanMutateTooltipLayout(tooltip)) then
        return
    end
    local okClear = true
    if (tooltip.ClearPadding) then
        okClear = pcall(tooltip.ClearPadding, tooltip)
    elseif (tooltip.SetPadding) then
        okClear = pcall(tooltip.SetPadding, tooltip, 0, 0, 0, 0)
    end
    if (okClear) then
        tooltip._tacoTipPaddingSet = nil
        tooltip._tacoTipPadding = nil
    end
end

---Idempotently applies or clears bottom interior padding on a tooltip.
---Coordinates with Blizzard's `GameTooltip_CalculatePadding` (which resets
---padding on `<OnShow>`) by checking live `GetPadding()` when readable while
---avoiding redundant `SetPadding` calls on settled refreshes.
---@param tooltip table|nil
---@param bottomPad number|nil
function TT:ApplyTooltipBottomPadding(tooltip, bottomPad)
    if (not tooltip) then
        return
    end
    local target = (type(bottomPad) == "number" and bottomPad > 0) and bottomPad or 0
    if (target == 0) then
        clearPowerBarPadding(tooltip)
        return
    end
    if (type(tooltip.SetPadding) ~= "function" or not TT.CanMutateTooltipLayout(tooltip)) then
        return
    end
    local needsWrite = (not tooltip._tacoTipPaddingSet or tooltip._tacoTipPadding ~= target)
    if (not needsWrite and type(tooltip.GetPadding) == "function") then
        ---@type boolean, number?, number?
        local okPad, _, curBottom = pcall(tooltip.GetPadding, tooltip)
        if (okPad and type(curBottom) == "number" and not isSecretValue(curBottom)) then
            if (math.abs(curBottom - target) > 0.5) then
                needsWrite = true
            end
        end
    end
    if (needsWrite) then
        pcall(tooltip.SetPadding, tooltip, 0, target, 0, 0)
        tooltip._tacoTipPaddingSet = true
        tooltip._tacoTipPadding = target
    end
end

do
    ---Re-applies the `wide_style` continuation anchor (`wideAnchorLeft` ->
    ---`wideAnchorTarget`) when Blizzard's C++ `Show()` / layout resets it back
    ---below a hidden stock line (e.g. hidden faction/PvP line 3 on Forever).
    ---@param tooltip table|nil
    ---@return boolean repaired
    function TT.ApplyWideContinuationAnchor(tooltip)
        if (not tooltip) then
            return false
        end
        local state = getTooltipState(tooltip)
        local nextLeft = state.wideAnchorLeft
        local anchorLine = state.wideAnchorTarget
        if (not nextLeft or not anchorLine or nextLeft == anchorLine) then
            return false
        end
        if (type(nextLeft.SetPoint) ~= "function") then
            return false
        end
        local alreadyAnchored = (nextLeft._tacoTipWideAnchor == anchorLine)
        if (alreadyAnchored and type(nextLeft.GetPoint) == "function") then
            ---@type boolean, string?, Region?, string?, number?, number?
            local okPt, pt, relTo, relPt, offX, offY = pcall(nextLeft.GetPoint, nextLeft, 1)
            if (not okPt or isSecretValue(pt) or isSecretValue(relTo) or isSecretValue(relPt)
                    or isSecretValue(offX) or isSecretValue(offY)) then
                alreadyAnchored = false
            elseif (pt ~= nil) then
                local anchorName = (anchorLine.GetName and anchorLine:GetName() or nil) --[[@as string?]]
                local relMatches = (relTo == anchorLine) or (anchorName ~= nil and relTo == anchorName)
                alreadyAnchored = (pt == "TOPLEFT" and relMatches and relPt == "BOTTOMLEFT"
                    and offX == 0 and offY == -2)
            else
                alreadyAnchored = false
            end
        end
        if (not alreadyAnchored) then
            if (nextLeft.ClearAllPoints) then
                nextLeft:ClearAllPoints()
            end
            nextLeft:SetPoint("TOPLEFT", anchorLine, "BOTTOMLEFT", 0, -2)
            nextLeft._tacoTipWideAnchor = anchorLine
            return true
        end
        return false
    end
end

---@param tooltip table?
---@param preservePendingItem boolean?
---@param keepModel boolean?
---@param reason string?
---@param retainModel boolean?
local function clearTooltipVisuals(tooltip, preservePendingItem, keepModel, reason, retainModel)
    if (not tooltip) then
        return
    end
    local state = getTooltipState(tooltip)
    if (reason == "hide" or not keepModel) then
        state.isFadingOut = nil
    end
    -- Forever: the item post-call marks the tooltip as item content so OnShow
    -- knows not to read its tooltip info (see onTooltipShow). Every recycle
    -- clears it, so a unit, spell or map tooltip never inherits it.
    state.itemTooltip = nil
    state.itemStyledForShow = nil
    if (not keepModel) then
        state.unitFontsAppliedForShow = nil
    end
    if (not preservePendingItem) then
        state.generation = state.generation + 1
        cancelItemLoadRefresh(tooltip)
        state.currentItemLink = nil
        state.itemBorderColor = nil
    end

    cancelDelayedTooltip(tooltip)
    if (tooltip == GameTooltip and not keepModel) then
        TT.cancelPendingUnitRefresh(true)
    end
    cancelDeferredAppearance(tooltip)
    cancelFadeTimer(tooltip)
    -- An identity-restricted render leaves this set for the length of its own
    -- render (ApplyTooltipAppearance reads it). A genuine recycle must not let it
    -- leak onto a later tooltip of a different kind.
    if (not keepModel) then
        state.restrictedUnit = nil
    end
    -- The portrait side cache is per-SHOW, not per-session -- but only where
    -- "show" means a real recycle.
    --
    -- applyTooltipAppearance recomputes the side only when the cache is absent,
    -- the scale changed, or the frame is shown and not yet anchored, and it
    -- latches portraitAnchored to true. Nothing else in the addon ever wrote
    -- either field, so once anchored the side stayed whatever the first hover
    -- decided -- for the life of the GameTooltip frame, i.e. until /reload. With
    -- anchor_mouse on, hovering a unit on the far side of the screen then left
    -- the portrait hanging off the wrong edge.
    --
    -- The reset is keyed on keepModel rather than placed unconditionally, and
    -- that is not a detail. clearTooltipVisuals runs on EVERY successful unit
    -- render, not only on a recycle: onTooltipSetUnit calls it at :1392 with
    -- keepModel = (previousGUID ~= nil and previousGUID == guid). An
    -- unconditional reset here therefore cleared the latch on every re-render
    -- too, and since a GearScore item load re-drives the render many times for
    -- one character, that put back the per-render anchor this cache exists to
    -- avoid -- the exact regression 0.7.9 fixed, and the existing
    -- "anchored once across 5 re-renders" assertion caught it.
    --
    -- keepModel is the precise discriminator, and it is already the addon's:
    -- true means "same character, re-rendered" (a completing item load, a border
    -- refresh), which is the one case where the layout has not changed. False
    -- means a genuine recycle or a genuine unit change, and both are a new
    -- layout, so the next shown frame is the right thing to recompute from.
    if (not keepModel) then
        state.portraitSide = nil
        state.portraitAnchored = false
        state.wideBottomPadding = nil
        state.wideAnchorLeft = nil
        state.wideAnchorTarget = nil
        local maxWideReset = math.max((tooltip.NumLines and tooltip:NumLines()) or 0, 20)
        for i = 2, maxWideReset do
            local leftLine = getTooltipLeftLine(tooltip, i)
            if (leftLine and leftLine._tacoTipWideAnchor) then
                leftLine._tacoTipWideAnchor = nil
                local prevLeft = getTooltipLeftLine(tooltip, i - 1)
                if (leftLine.ClearAllPoints and leftLine.SetPoint and prevLeft) then
                    leftLine:ClearAllPoints()
                    leftLine:SetPoint("TOPLEFT", prevLeft, "BOTTOMLEFT", 0, -2)
                end
            end
        end
        clearTooltipPlayerClassColor(tooltip)
        resetTooltipBorderToDefault(tooltip)
        if (tooltip.TacoTipPortrait) then
            tooltip.TacoTipPortrait:Hide()
        end
        if (tooltip.TacoTipSpecIcon) then
            tooltip.TacoTipSpecIcon:Hide()
        end
        if (tooltip == GameTooltip and TacoTipPowerBar) then
            stopPowerBarTicker()
            local isShownNow = false
            if (type(tooltip.IsShown) == "function") then
                local okSh, sh = pcall(tooltip.IsShown, tooltip)
                isShownNow = (okSh and not isSecretValue(sh) and sh == true)
            end
            if (reason ~= "cleared" or not isShownNow) then
                TacoTipPowerBar:Hide()
                clearPowerBarPadding(tooltip)
            end
        else
            clearPowerBarPadding(tooltip)
        end
    end
    clearTooltipGuildLine(tooltip)
    clearTooltipLevelColorLine(tooltip)
    -- The 3D portrait frame is ALWAYS hidden here, but the loaded model is
    -- only destroyed when the caller says the unit actually changed.
    --
    -- Hiding and destroying are different things and conflating them caused a
    -- visible flash. SetUnit loads a mesh asynchronously, so every destroy is
    -- followed by a blank interval before the model reappears.
    --
    -- Why the default is teardown, and why Hide() lives inside the guard rather
    -- than beside it:
    --
    -- Five call sites reach this function. Only onTooltipSetUnit passes a third
    -- argument, because only it can compare the incoming unit's GUID against the
    -- one already rendered. The other four -- itemToolTipHook, both non-unit
    -- branches of onTooltipShow, and a unit tooltip with no unit resolved -- have
    -- no unit knowledge at all, so they take the default.
    --
    -- Those four are non-unit tooltips. There is no unit behind an item, a spell,
    -- a quest or a map POI, so a character model is meaningless there and is
    -- destroyed rather than left resident and merely hidden. A hidden frame still
    -- carries a loaded PlayerModel, and retained state is how this addon has bled
    -- one tooltip's visuals onto another before.
    --
    -- The Hide() used to sit OUTSIDE the guard, which is what caused the reported
    -- blink and why preserving the model never fixed it. A GearScore item load
    -- completes asynchronously and re-enters the pipeline through
    -- TacoTip_GSCallback -> GameTooltip:SetUnit for the SAME character, so
    -- onTooltipSetUnit correctly asked to keep the model -- but the frame was
    -- hidden anyway and re-shown by the next ApplyTooltipAppearance. The mesh
    -- never changed; the frame vanished and came back once per item that finished
    -- loading. With a tooltip_delay or the border deferral in flight the re-show
    -- lands after the hide, which is why it read as a drop and a slide rather
    -- than a flicker.
    --
    -- So hide, destroy and drop the loaded-unit cache together, in one branch,
    -- and only when the model is genuinely being let go.
    if (tooltip.TacoTipPortrait3D) then
        local portrait3D = tooltip.TacoTipPortrait3D --[[@as TacoTipPortraitModel]]
        local prevKey = portrait3D.tacoTipModelKey --[[@as string?]]
        local wasShown = (portrait3D.IsShown and portrait3D:IsShown() == true) or false
        if (not keepModel) then
            portrait3D:Hide()
            TT.ev.portraitModelHidden = (TT.ev.portraitModelHidden or 0) + 1
            if (not retainModel) then
                TT.ev.portraitHide = (TT.ev.portraitHide or 0) + 1
                TT.ev.portraitDestroy = (TT.ev.portraitDestroy or 0) + 1
                if (reason) then
                    TT.ev.teardownBy = TT.ev.teardownBy or {}
                    TT.ev.teardownBy[reason] = (TT.ev.teardownBy[reason] or 0) + 1
                end
                if (portrait3D.ClearModel) then
                    local okClr = pcall(portrait3D.ClearModel, portrait3D)
                    if (okClr) then
                        TT.ev.portraitClearModelCalls = (TT.ev.portraitClearModelCalls or 0) + 1
                    end
                end
                if (portrait3D.SetAlpha) then
                    portrait3D:SetAlpha(1)
                end
                portrait3D.tacoTipModelKey = nil
                portrait3D.tacoTipSetRetries = nil
                portrait3D._tacoTipPendingSetUnit = nil
                portrait3D._tacoTipFailedKey = nil
                portrait3D._tacoTipZoom = nil
                if (wasShown or prevKey ~= nil) then
                    recordPortraitTrace("clear-destroy", reason, tooltip, portrait3D, {
                        prevKey = prevKey, keepModel = false, retainModel = false, outcome = "cleared",
                    })
                end
            else
                portrait3D._tacoTipPendingSetUnit = nil
                if (wasShown) then
                    recordPortraitTrace("clear-retain", reason, tooltip, portrait3D, {
                        prevKey = prevKey, keepModel = false, retainModel = true, outcome = "hidden-retained",
                    })
                end
            end
        end
    end
end

TT.clearTooltipVisuals = clearTooltipVisuals

local scheduleItemTooltipRefresh
local pooledTooltipText = {}
local pooledPlayerText = {}
local pooledLinesToAdd = {}
local pooledLineRecords = {}
local linesToAddCount = 0

---@param left string?
---@param right string?
---@param lr number?
---@param lg number?
---@param lb number?
---@param rr number?
---@param rg number?
---@param rb number?
local function addLineDouble(left, right, lr, lg, lb, rr, rg, rb)
    linesToAddCount = linesToAddCount + 1
    local rec = pooledLineRecords[linesToAddCount]
    if (not rec) then
        rec = {}
        pooledLineRecords[linesToAddCount] = rec
    end
    rec.isDouble = true
    rec[1] = left
    rec[2] = right
    rec[3] = lr
    rec[4] = lg
    rec[5] = lb
    rec[6] = rr
    rec[7] = rg
    rec[8] = rb
    pooledLinesToAdd[linesToAddCount] = rec
end

---@param txt string?
---@param r number?
---@param g number?
---@param b number?
local function addLineSingle(txt, r, g, b)
    linesToAddCount = linesToAddCount + 1
    local rec = pooledLineRecords[linesToAddCount]
    if (not rec) then
        rec = {}
        pooledLineRecords[linesToAddCount] = rec
    end
    rec.isDouble = false
    rec[1] = txt
    rec[2] = r
    rec[3] = g
    rec[4] = b
    rec[5] = nil
    rec[6] = nil
    rec[7] = nil
    rec[8] = nil
    pooledLinesToAdd[linesToAddCount] = rec
end

-- Asks the client to load item data for an inspected player's cached links.
--
-- The scoring path registers ContinueOnItemLoad callbacks for every slot whose
-- item data is not cached yet, but Blizzard's ItemMixin:ContinueOnItemLoad only
-- queues the callback on ITEM_DATA_LOAD_RESULT -- it never asks the client for
-- the data (verified in the FrameXML mirror: the method is an
-- ItemEventListener registration). So for an item the client has never seen,
-- the callback can wait forever and the GearScore line never appears, even
-- though every other part of the tooltip rendered. This issues the request the
-- callbacks are waiting on, paced at the same 2 s per-item interval
-- gearscore.lua uses so a re-render loop cannot flood the item cache.
local GEAR_WARM_COOLDOWN = 2.0
local GEAR_WARM_ENTRY_CAP = 512

do
    ---@param now number
    ---@return table<integer, number>
    local function ensureWarmTable(now)
        local warmAt = TT._gearWarmAt --[[@as table<integer, number>?]]
        if (type(warmAt) ~= "table") then
            warmAt = {}
            TT._gearWarmAt = warmAt
            TT._gearWarmCount = 0
            return warmAt
        end
        if ((TT._gearWarmCount or 0) > GEAR_WARM_ENTRY_CAP) then
            local remaining = TT._gearWarmCount or 0
            for itemID, ts in pairs(warmAt) do
                if (type(ts) ~= "number" or (now > 0 and (now - ts) >= GEAR_WARM_COOLDOWN)) then
                    warmAt[itemID] = nil
                    remaining = math.max(remaining - 1, 0)
                end
            end
            if (remaining > GEAR_WARM_ENTRY_CAP) then
                local targetCount = math.floor(GEAR_WARM_ENTRY_CAP / 2)
                local ordered = {}
                for itemID, ts in pairs(warmAt) do
                    ordered[#ordered + 1] = { id = itemID, ts = (type(ts) == "number") and ts or 0 }
                end
                ---@param a { id: integer, ts: number }
                ---@param b { id: integer, ts: number }
                ---@return boolean
                table.sort(ordered, function(a, b) return a.ts < b.ts end)
                for i = 1, #ordered do
                    if (remaining <= targetCount) then break end
                    warmAt[ordered[i].id] = nil
                    remaining = math.max(remaining - 1, 0)
                end
            end
            TT._gearWarmCount = remaining
        end
        return warmAt
    end

    ---@param items table<integer, string>?
    ---@return integer
    function TT.MarkGearItemsWarmed(items)
        if (type(items) ~= "table") then return 0 end
        local now = (type(GetTime) == "function") and GetTime() or 0
        local warmAt = ensureWarmTable(now)
        local marked = 0
        for slot = 1, 18 do
            local link = items[slot]
            if (type(link) ~= "nil" and not isSecretValue(link) and slot ~= 4) then
                local itemID = tonumber(string.match(link, "item:(%d+)"))
                if (itemID) then
                    if (warmAt[itemID] == nil) then
                        TT._gearWarmCount = (TT._gearWarmCount or 0) + 1
                    end
                    warmAt[itemID] = now
                    marked = marked + 1
                end
            end
        end
        return marked
    end

    ---@param itemID integer?
    ---@return boolean
    function TT.RequestItemDataThrottled(itemID)
        if (not itemID or type(itemID) ~= "number" or itemID <= 0) then return false end
        local request = _G.C_Item and _G.C_Item.RequestLoadItemDataByID
        if (type(request) ~= "function") then return false end
        local now = (type(GetTime) == "function") and GetTime() or 0
        local warmAt = ensureWarmTable(now)
        local last = warmAt[itemID]
        if (not last or (now > 0 and (now - last) >= GEAR_WARM_COOLDOWN)) then
            if (last == nil) then
                TT._gearWarmCount = (TT._gearWarmCount or 0) + 1
            end
            warmAt[itemID] = now
            pcall(request, itemID)
            return true
        end
        return false
    end

    rawset(_G, "TacoTip_RequestItemDataThrottled", TT.RequestItemDataThrottled)

    ---@param guid string?
    ---@return boolean, integer
    function TT.AreGearItemsCached(guid)
        if (not guid or isSecretValue(guid)) then return true, 0 end
        if (not CI or type(CI.GetUnitData) ~= "function") then return true, 0 end
        local data = CI:GetUnitData(guid)
        local items = data and data.items
        if (type(items) ~= "table") then return true, 0 end
        local isCached = _G.C_Item and _G.C_Item.IsItemDataCachedByID
        local getItemInfo = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
        local missing = 0
        for slot = 1, 18 do
            local link = items[slot]
            if (type(link) ~= "nil" and not isSecretValue(link) and slot ~= 4) then
                local itemID = tonumber(string.match(link, "item:(%d+)"))
                if (itemID and type(isCached) == "function") then
                    local okC, cached = pcall(isCached, itemID)
                    if (not okC or not cached) then
                        missing = missing + 1
                    end
                elseif (type(getItemInfo) == "function") then
                    local okInfo, info = pcall(getItemInfo, link)
                    if (not okInfo or info == nil) then
                        missing = missing + 1
                    end
                end
            end
        end
        return missing == 0, missing
    end

    ---@param guid string?
    ---@return boolean, integer
    function TT:WarmGearItemDataPaced(guid)
        local allCached = TT.AreGearItemsCached(guid)
        if (allCached) then
            return false, 0
        end
        return TT:WarmGearItemData(guid)
    end

    ---@param guid string?
    ---@return boolean, integer
    function TT:WarmGearItemData(guid)
        if (not guid or isSecretValue(guid)) then return false, 0 end
        if (safeEquals(guid, safeUnitGUID("player"))) then return false, 0 end
        -- Resolved at call time, not captured at load: this keeps tests able to
        -- count requests and tolerates a C_Item namespace that appears late.
        local request = _G.C_Item and _G.C_Item.RequestLoadItemDataByID
        if (type(request) ~= "function") then return false, 0 end
        if (not CI or type(CI.GetUnitData) ~= "function") then return false, 0 end
        local data = CI:GetUnitData(guid)
        local items = data and data.items
        if (type(items) ~= "table") then return false, 0 end
        local getItemInfo = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
        if (type(getItemInfo) ~= "function") then return false, 0 end
        local now = (type(GetTime) == "function") and GetTime() or 0
        local warmAt = ensureWarmTable(now)
        local requested = 0
        for slot = 1, 18 do
            local link = items[slot]
            -- Slot 4 is the shirt: gearscore.lua skips i == 4, so its item data can
            -- never change a score and a shirt the client cannot resolve must not
            -- add a request. Slot 17 stays: GetScore scores the offhand outside the
            -- slot loop.
            if (type(link) ~= "nil" and not isSecretValue(link) and slot ~= 4) then
                -- GetItemInfo declares SecretArguments = "AllowedWhenUntainted": a
                -- secret link would be refused at the call and then raise again in
                -- the item:(%d+) match below, so the token is tested before either.
                local okInfo, info = pcall(getItemInfo, link)
                if (not okInfo or info == nil) then
                    local itemID = tonumber(string.match(link, "item:(%d+)"))
                    if (itemID) then
                        local last = warmAt[itemID]
                        -- last == 0 is a real stamp on clients without GetTime, so
                        -- the "not last" test cannot re-request every render there.
                        if (not last or (now > 0 and (now - last) >= GEAR_WARM_COOLDOWN)) then
                            if (last == nil) then
                                TT._gearWarmCount = (TT._gearWarmCount or 0) + 1
                            end
                            warmAt[itemID] = now
                            pcall(request, itemID)
                            requested = requested + 1
                        end
                    end
                end
            end
        end
        return requested > 0, requested
    end
end

-- Persist up to 128 recently inspected player snapshots inside TacoTipConfig.recentCache
-- across /reload and relog (bounded + 30-minute TTL managed by LibForeverInspector).
---@param guid string?
---@return boolean
function TT:SaveRecentInspectEntry(guid)
    if (type(guid) ~= "string" or guid == "" or type(TacoTipConfig) ~= "table" or not CI or type(CI.ExportRecentEntry) ~= "function") then
        return false
    end
    local exported = CI:ExportRecentEntry(guid)
    if (not exported) then
        return false
    end
    if (type(TacoTipConfig.recentCache) ~= "table") then
        TacoTipConfig.recentCache = {}
        TT._recentCacheCount = 0
    end
    ---@type table<string, any>
    local recentCache = TacoTipConfig.recentCache
    if (TT._recentCacheCount == nil) then
        local c = 0
        for _ in pairs(recentCache) do
            c = c + 1
        end
        TT._recentCacheCount = c
    end
    local wasMissing = (recentCache[guid] == nil)
    recentCache[guid] = exported
    if (wasMissing) then
        TT._recentCacheCount = (TT._recentCacheCount or 0) + 1
    end
    if (type(CI.PruneAndTrimRecentTable) == "function") then
        if ((TT._recentCacheCount or 0) > (CI.RECENT_CACHE_MAX_ENTRIES or 128)) then
            CI:PruneAndTrimRecentTable(recentCache)
            local c = 0
            for _ in pairs(recentCache) do
                c = c + 1
            end
            TT._recentCacheCount = c
        end
    end
    return true
end

---@return integer
function TT:SaveRecentInspectCache()
    if (type(TacoTipConfig) ~= "table" or not CI or type(CI.cache) ~= "table" or type(CI.ExportRecentEntry) ~= "function") then
        return 0
    end
    if (type(TacoTipConfig.recentCache) ~= "table") then
        TacoTipConfig.recentCache = {}
    end
    ---@type table<string, any>
    local store = TacoTipConfig.recentCache
    for guid in pairs(CI.cache) do
        local exported = CI:ExportRecentEntry(guid)
        if (exported) then
            local prev = store[guid] --[[@as table?]]
            if (type(prev) ~= "table") then
                store[guid] = exported
            elseif (type(prev.t) ~= "number" or exported.t >= (prev.t --[[@as number]])) then
                store[guid] = exported
            end
        end
    end
    if (type(CI.PruneAndTrimRecentTable) == "function") then
        return CI:PruneAndTrimRecentTable(store)
    end
    return 0
end

---@return integer
function TT:RestoreRecentInspectCache()
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.recentCache) ~= "table") then
        return 0
    end
    if (not CI or type(CI.RestoreRecentCache) ~= "function") then
        return 0
    end
    return CI:RestoreRecentCache(TacoTipConfig.recentCache)
end

-- ---------------------------------------------------------------------------
-- Unit-frame scope for the Zone row.
--
-- C_Map.GetBestMapForUnit is documented as "Only works for the player and
-- party members" (MapDocumentation.lua:49-60 on origin/forever, and the same
-- wording on origin/live, origin/classic_era, origin/classic_anniversary and
-- origin/classic_titan), so the row is drawn only where the client can actually
-- place the unit. A target that is not in the group, or any unit whose map the
-- client cannot answer for, produces no row -- never a guessed zone.
--
-- The row is NOT family-specific: every supported client exposes C_Map and the
-- same documented answer, so it is rendered wherever the client can place the
-- unit and the only suppression is combat / instance encounter (see
-- isUnitZoneRowRestricted and TT:ShouldHideInCombat). Operator direction,
-- 2026-11-26: "it should be there for unitframes. it should only not work for
-- combat/encounters."
--
-- Family scope is the four unit-frame families the operator named: player,
-- target, party and raid. The owner frame's own `unit` token identifies
-- them (UnitFrame_Initialize stores it at UnitFrame.lua:30; party and raid
-- frames store it at PartyMemberFrame.lua:148 and CompactUnitFrame.lua:243),
-- so nameplates, pets and target-of-target hovers are excluded even when their
-- unit is a player.
---@param unit string?
---@return boolean
local function isZoneRowEligibleUnit(unit)
    if (type(unit) ~= "string") then
        return false
    end
    if (unit == "player" or unit == "target") then
        return true
    end
    return string.match(unit, "^party%d+$") ~= nil or string.match(unit, "^raid%d+$") ~= nil
end

-- The target frame's token is "target"; C_Map.GetBestMapForUnit documents the
-- player and party members, and does not answer for the "target" token. When
-- the target is a group member, translate it to its own party/raid token so
-- the documented query can answer. A target that is not in the group has no
-- group token, and the client cannot place a non-group player anyway.
---@param unit string?
---@return string?
local function resolveGroupTokenFor(unit)
    if (not unit or isSecretValue(unit)) then
        return nil
    end
    local inParty = safeUnitInParty(unit)
    local inRaid = safeUnitInRaid(unit)
    if (not inParty and not inRaid) then
        return nil
    end
    if (inParty) then
        local pt = TT._partyTokens or { "party1", "party2", "party3", "party4" }
        for i = 1, 4 do
            local token = pt[i]
            if (safeUnitIsUnit(unit, token)) then
                return token
            end
        end
    end
    if (inRaid) then
        local rt = TT._raidTokens
        if (not rt) then
            rt = {}
            for i = 1, 40 do rt[i] = "raid" .. i end
            TT._raidTokens = rt
        end
        for i = 1, 40 do
            local token = rt[i]
            if (safeUnitIsUnit(unit, token)) then
                return token
            end
        end
    end
    return nil
end

local mapZoneCache = {}

-- The zone row is not drawn in combat or an instance encounter, and the client
-- refuses the map query for tainted callers in those states anyway. Skip the
-- read instead of asking and discarding the answer.
--
-- State comes from the client's own restriction API, not from a guess about the
-- zone: origin/forever RestrictedActionsDocumentation.lua:55-66 documents
-- IsAddOnRestrictionActive, and RestrictedActionsConstantsDocumentation.lua:19-33
-- gives AddOnRestrictionType.Combat = 0 and .Encounter = 1. A refused call reads
-- as "not restricted" so a client that cannot answer keeps the old behaviour;
-- the classic family has no C_RestrictedActions at all and falls back to
-- InCombatLockdown. Read-only: the add-on never defines or replaces either.
---@return boolean
local function isUnitZoneRowRestricted()
    local restrictionTypes = Enum and Enum.AddOnRestrictionType
    if (C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive and restrictionTypes) then
        local okCombat, combatActive = pcall(C_RestrictedActions.IsAddOnRestrictionActive,
            restrictionTypes.Combat)
        if (okCombat and not isSecretValue(combatActive) and combatActive == true) then
            return true
        end
        local okEncounter, encounterActive = pcall(C_RestrictedActions.IsAddOnRestrictionActive,
            restrictionTypes.Encounter)
        if (okEncounter and not isSecretValue(encounterActive) and encounterActive == true) then
            return true
        end
        return false
    end
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

---@param unit string?
---@return string?
local function getUnitZoneName(unit)
    if (not unit or isSecretValue(unit) or not GetBestMapForUnit or not GetMapInfo) then
        return nil
    end
    if (isUnitZoneRowRestricted()) then
        return nil
    end
    local okMap, mapID = pcall(GetBestMapForUnit, unit)
    if (not okMap or not mapID or isSecretValue(mapID) or type(mapID) ~= "number") then
        return nil
    end
    local cached = mapZoneCache[mapID]
    if (cached and not isSecretValue(cached)) then
        return cached
    end
    local okInfo, mapInfo = pcall(GetMapInfo, mapID)
    if (not okInfo or type(mapInfo) ~= "table") then
        return nil
    end
    local name = mapInfo.name
    if (isSecretValue(name) or type(name) ~= "string" or name == "") then
        return nil
    end
    mapZoneCache[mapID] = name
    return name
end

---@return boolean
function TT:IsCombatModifierDown()
    local mod = TacoTipConfig and TacoTipConfig.combat_modifier or "NONE"
    if (mod == "SHIFT") then
        return type(_G.IsShiftKeyDown) == "function" and _G.IsShiftKeyDown() == true
    elseif (mod == "CTRL") then
        return type(_G.IsControlKeyDown) == "function" and _G.IsControlKeyDown() == true
    elseif (mod == "ALT") then
        return type(_G.IsAltKeyDown) == "function" and _G.IsAltKeyDown() == true
    end
    return false
end

---@return boolean
function TT:ShouldHideInCombat()
    if (not (TacoTipConfig and TacoTipConfig.hide_in_combat)) then
        return false
    end
    if (not InCombatLockdown()) then
        return false
    end
    return not self:IsCombatModifierDown()
end

---@return boolean
function TT:IsShiftWideSuppressed()
    return (TacoTipConfig and TacoTipConfig.hide_in_combat == true
        and TacoTipConfig.combat_modifier == "SHIFT") and true or false
end

do
    ---@param tooltip table?
    ---@param tooltipUnit string
    ---@param name string?
    ---@param text table<integer, string>
    ---@param numLines integer
    ---@param wide_style boolean
    ---@return table<integer, string>, string?
    function TT._formatPlayerIdentityAndIcons(tooltip, tooltipUnit, name, text, numLines, wide_style)
        local okC, rawLocClass, rawClass = pcall(UnitClass, tooltipUnit)
        local okR, rawLocRace = pcall(UnitRace, tooltipUnit)
        local okL, rawLevel = pcall(UnitLevel, tooltipUnit)
        local localizedClass = (okC and not isSecretValue(rawLocClass)) and rawLocClass or nil
        local class = (okC and not isSecretValue(rawClass)) and rawClass or nil
        local localizedRace = (okR and not isSecretValue(rawLocRace)) and rawLocRace or nil
        local level = (okL and not isSecretValue(rawLevel)) and rawLevel or nil
        local isPlayerUnit = safeUnitIsPlayer(tooltipUnit)

        if (not TacoTipConfig.show_titles) then
            local fullName = TT.GetFullUnitName(tooltipUnit) or name
            if (fullName and not isSecretValue(fullName) and type(text[1]) == "string"
                    and not isSecretValue(text[1]) and string.find(text[1], fullName, 1, true)) then
                text[1] = fullName
            elseif (name and not isSecretValue(name) and type(text[1]) == "string"
                    and not isSecretValue(text[1]) and string.find(text[1], name, 1, true)) then
                text[1] = name
            end
        end
        if (TacoTipConfig.color_class and localizedClass and class) then
            local classc = getClassColor(class)
            if (classc) then
                text[1] = colorizeText(text[1], classc.r, classc.g, classc.b)
            end
        end

        local guildName, guildRankName
        if (GetGuildInfo and not isSecretValue(tooltipUnit)) then
            local okG, rawGName, rawGRank = pcall(GetGuildInfo, tooltipUnit)
            if (okG) then
                guildName = not isSecretValue(rawGName) and rawGName or nil
                guildRankName = not isSecretValue(rawGRank) and rawGRank or nil
            end
        end
        if (not guildName) then
            for i = 2, #text do
                if (text[i] and not isSecretValue(text[i])) then
                    local gName, gRank = string.match(text[i], "^<([^>]+)>%s*(.*)$")
                    if (gName) then
                        guildName = gName
                        if (gRank and gRank ~= "") then
                            guildRankName = gRank
                        end
                        break
                    end
                end
            end
        end

        local levelStr = (level and not isSecretValue(level) and level > 0) and tostring(level) or "??"
        local diffColor = getHostileDifficultyColor(tooltipUnit)
        if (diffColor) then
            levelStr = colorizeText(levelStr, diffColor.r, diffColor.g, diffColor.b)
        else
            levelStr = colorizeText(levelStr, 1, 1, 1)
        end

        local displayClass = localizedClass
        local displayRace = localizedRace
        if (TacoTipConfig.color_class and class) then
            local classc = getClassColor(class)
            if (classc) then
                if (displayClass) then
                    displayClass = colorizeText(displayClass, classc.r, classc.g, classc.b)
                end
                if (displayRace) then
                    displayRace = colorizeText(displayRace, classc.r, classc.g, classc.b)
                end
            end
        end

        local levelLabel = (L["Level"] or "Level") --[[@as string]]
        local levelLine
        if (displayRace and displayClass) then
            levelLine = string.format("|cFFFFFFFF%s|r %s %s %s", levelLabel, levelStr, displayRace, displayClass)
        elseif (displayClass) then
            levelLine = string.format("|cFFFFFFFF%s|r %s %s", levelLabel, levelStr, displayClass)
        else
            levelLine = string.format("|cFFFFFFFF%s|r %s", levelLabel, levelStr)
        end

        safeWipe(pooledPlayerText)
        local newText = pooledPlayerText
        newText[1] = text[1]

        if (guildName and TacoTipConfig.show_guild_name) then
            local guildTag = string.format("|cFF40FB40<%s>|r", guildName)
            if (TacoTipConfig.show_guild_rank and guildRankName and guildRankName ~= "") then
                local rankText = string.format("|cFFFFFFFF%s|r", guildRankName)
                if (TacoTipConfig.guild_rank_alt_style) then
                    newText[2] = string.format("%s %s", guildTag, rankText)
                else
                    newText[2] = string.format(L["FORMAT_GUILD_RANK_1"], guildTag, rankText)
                end
            else
                newText[2] = guildTag
            end
            newText[3] = levelLine
            if (tooltip) then tooltip.TacoTipGuildLineIndex = 2 end
            if (tooltip) then tooltip.TacoTipLevelColorLineIndex = 3 end
            if (tooltip) then tooltip.TacoTipGuildLineText = newText[2] end
            if (tooltip) then tooltip.TacoTipLevelColorLineText = levelLine end
        else
            newText[2] = levelLine
            if (tooltip) then tooltip.TacoTipGuildLineIndex = nil end
            if (tooltip) then tooltip.TacoTipLevelColorLineIndex = 2 end
            if (tooltip) then tooltip.TacoTipLevelColorLineText = levelLine end
        end

        text = newText

        local differentServer = false
        if (TacoTipConfig.show_realm and not isForever and safeUnitIsPlayer(tooltipUnit)
                and type(_G.UnitIsSameServer) == "function" and not isSecretValue(tooltipUnit)) then
            local okSame, same = pcall(_G.UnitIsSameServer, tooltipUnit)
            differentServer = okSame and not isSecretValue(same) and same == false
        end
        if (differentServer) then
            local okRealm, _, realm = pcall(UnitName, tooltipUnit)
            if (okRealm and realm and not isSecretValue(realm) and realm ~= "") then
                if (wide_style) then
                    addLineDouble((L["Realm"] or "Realm") .. ":", realm, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                        NORMAL_FONT_COLOR.b, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
                else
                    addLineSingle(string.format("%s: |cFFFFFFFF%s|r", L["Realm"] or "Realm", realm), 1, 1, 1)
                end
            end
        end
        if (TacoTipConfig.show_honor_rank) then
            local okPVP, pvpName = pcall(UnitPVPName, tooltipUnit)
            if (okPVP and pvpName and not isSecretValue(pvpName)) then
                if (pvpName ~= "" and not safeEquals(pvpName, name)) then
                    if (wide_style) then
                        addLineDouble((L["Honor Rank"] or "Honor Rank") .. ":", pvpName, NORMAL_FONT_COLOR.r,
                            NORMAL_FONT_COLOR.g,
                            NORMAL_FONT_COLOR.b, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
                    else
                        addLineSingle(string.format("%s: |cFFFFFFFF%s|r", L["Honor Rank"] or "Honor Rank", pvpName), 1, 1,
                            1)
                    end
                end
            end
        end
        local nameLineIcons = ""
        if (TacoTipConfig.show_pvp_icon and isPlayerUnit and safeUnitIsPVP(tooltipUnit)) then
            nameLineIcons = nameLineIcons .. PVP_FLAG_ICON_SPACED
            local pvpToken = (type(_G.PVP) == "string" and not isSecretValue(_G.PVP)) and _G.PVP or "PvP"
            for i = 2, numLines do
                local lineTxt = text[i]
                if (lineTxt and not isSecretValue(lineTxt)
                        and (not tooltip or i ~= tooltip.TacoTipGuildLineIndex)
                        and (lineTxt == pvpToken or lineTxt == "PvP")) then
                    text[i] = ""
                end
            end
        end
        if (TacoTipConfig.show_team and type(UnitFactionGroup) == "function"
                and not isSecretValue(tooltipUnit)) then
            local okFact, faction = pcall(UnitFactionGroup, tooltipUnit)
            if (okFact and faction and not isSecretValue(faction)) then
                if (faction == "Horde") then
                    nameLineIcons = nameLineIcons .. HORDE_ICON_SPACED
                elseif (faction == "Alliance") then
                    nameLineIcons = nameLineIcons .. ALLIANCE_ICON_SPACED
                end
            end
        end
        if (TacoTipConfig.show_class_icon and isPlayerUnit) then
            if (class) then
                local iconMarkup = getClassIconMarkup(class)
                if (iconMarkup and iconMarkup ~= "") then
                    nameLineIcons = nameLineIcons .. " " .. iconMarkup
                end
            end
        end
        if (TacoTipConfig.show_role_icon and isPlayerUnit and type(IsInGroup) == "function" and IsInGroup()) then
            local okRole, role = pcall(UnitGroupRolesAssigned, tooltipUnit)
            if (okRole and role and not isSecretValue(role)) then
                if (role ~= "NONE") then
                    local roleIcon = ROLE_ICONS[role] or ROLE_ICONS.DPS
                    nameLineIcons = nameLineIcons .. roleIcon
                end
            end
        end
        if (nameLineIcons ~= "" and text[1] and not isSecretValue(text[1])) then
            text[1] = text[1] .. nameLineIcons
        end
        if (isForever) then
            -- Talents are not rendered on Forever. Clear any overlay an older
            -- build may have left behind so no icon survives either.
            applySpecializationIcon(tooltip, nil)
        end
        return text, class
    end

    ---@param tooltip table?
    ---@param tooltipUnit string
    ---@param guid string?
    ---@param class string?
    ---@param wide_style boolean
    function TT._appendUnitTalentLines(tooltip, tooltipUnit, guid, class, wide_style)
        if (TacoTipConfig.show_talents and not isForever) then
            applySpecializationIcon(tooltip, nil)
            local x1, x2, x3 = 0, 0, 0
            local y1, y2, y3 = 0, 0, 0
            local spec1 = CI:GetSpecialization(guid, 1)
            if (spec1) then
                x1, x2, x3 = CI:GetTalentPoints(guid, 1)
            end
            local spec2 = CI:GetSpecialization(guid, 2)
            if (spec2) then
                y1, y2, y3 = CI:GetTalentPoints(guid, 2)
            end
            local name1 = CI:GetLocalizedSpecName(guid, 1)
            local icon1 = CI:GetLocalizedSpecIcon(guid, 1)
            local name2 = CI:GetLocalizedSpecName(guid, 2)
            local icon2 = CI:GetLocalizedSpecIcon(guid, 2)

            local active = CI:GetActiveTalentGroup(guid) or 1

            if (active == 2) then
                if (spec2) then
                    local specText = formatSpecializationText(class, spec2, y1, y2, y3, nil, name2, icon2)
                    if (wide_style) then
                        addLineDouble(L["Talents"] .. ":", specText, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                            NORMAL_FONT_COLOR.b, 1, 1, 1)
                    else
                        addLineSingle(string.format("%s: %s", L["Talents"], specText), 1, 1, 1)
                    end
                end
                if (spec1 and spec1 ~= spec2) then
                    local specText = formatSpecializationText(class, spec1, x1, x2, x3, true, name1, icon1)
                    if (wide_style) then
                        addLineDouble(" ", specText, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, 1,
                            1, 1)
                    else
                        addLineSingle(string.format("|c00000000%s: |r%s", L["Talents"], specText), 1, 1, 1)
                    end
                end
            elseif (active == 1) then
                if (spec1) then
                    local specText = formatSpecializationText(class, spec1, x1, x2, x3, nil, name1, icon1)
                    if (wide_style) then
                        addLineDouble(L["Talents"] .. ":", specText, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                            NORMAL_FONT_COLOR.b, 1, 1, 1)
                    else
                        addLineSingle(string.format("%s: %s", L["Talents"], specText), 1, 1, 1)
                    end
                end
                if (spec2 and spec2 ~= spec1) then
                    local specText = formatSpecializationText(class, spec2, y1, y2, y3, true, name2, icon2)
                    if (wide_style) then
                        addLineDouble(" ", specText, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, 1,
                            1, 1)
                    else
                        addLineSingle(string.format("|c00000000%s: |r%s", L["Talents"], specText), 1, 1, 1)
                    end
                end
            else
                applySpecializationIcon(tooltip, nil)
            end
        end
        if (TacoTipConfig.show_talents and isForever) then
            local foreverTalents = CI and CI.GetForeverTalentData
                and CI:GetForeverTalentData(tooltipUnit) or nil
            if (foreverTalents and foreverTalents.entries and #foreverTalents.entries > 0) then
                local entries = foreverTalents.entries
                local activeGroup = foreverTalents.active or 1
                local entryIdx = 0
                for pass = 1, 2 do
                    for j = 1, #entries do
                        local entry = entries[j]
                        if ((pass == 1) == (entry.index == activeGroup)) then
                            entryIdx = entryIdx + 1
                            local specText = formatSpecializationText(class, nil, entry.p1, entry.p2,
                                entry.p3, entryIdx > 1, entry.name, entry.icon, true)
                            if (specText) then
                                if (entryIdx > 1) then
                                    if (wide_style) then
                                        addLineDouble(" ", specText, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                                            NORMAL_FONT_COLOR.b, 1, 1, 1)
                                    else
                                        addLineSingle(string.format("|c00000000%s: |r%s", L["Talents"], specText), 1, 1,
                                            1)
                                    end
                                else
                                    if (wide_style) then
                                        addLineDouble(L["Talents"] .. ":", specText, NORMAL_FONT_COLOR.r,
                                            NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, 1, 1, 1)
                                    else
                                        addLineSingle(string.format("%s: %s", L["Talents"], specText), 1, 1, 1)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    ---@param tooltip GameTooltip?
    ---@param tooltipUnit string?
    ---@param wide_style boolean?
    function TT._appendUnitZoneRow(tooltip, tooltipUnit, wide_style)
        if (isUnitZoneRowRestricted()) then
            return
        end
        local zoneOwnerUnit = getTooltipOwnerUnit(tooltip)
        if (isZoneRowEligibleUnit(zoneOwnerUnit)) then
            local zoneUnit = zoneOwnerUnit
            if (zoneOwnerUnit == "target") then
                zoneUnit = resolveGroupTokenFor(tooltipUnit) or zoneOwnerUnit
            end
            local zoneName = getUnitZoneName(zoneUnit)
            if (not zoneName and zoneOwnerUnit ~= zoneUnit) then
                zoneName = getUnitZoneName(zoneOwnerUnit)
            end
            if (not zoneName and tooltipUnit ~= zoneUnit and tooltipUnit ~= zoneOwnerUnit) then
                zoneName = getUnitZoneName(tooltipUnit)
            end
            if (zoneName and not isSecretValue(zoneName)) then
                local zoneLabel = (ZONE and not isSecretValue(ZONE)) and ZONE or "Zone"
                if (wide_style) then
                    addLineDouble(zoneLabel .. ":", zoneName, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                        NORMAL_FONT_COLOR.b, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g,
                        HIGHLIGHT_FONT_COLOR.b)
                else
                    addLineSingle(string.format("%s: |cFFFFFFFF%s|r", zoneLabel, zoneName), 1, 1, 1)
                end
            end
        end
    end

    ---@param tooltip GameTooltip?
    ---@param tooltipUnit string?
    ---@param wide_style boolean?
    function TT._renderTooltipPowerBar(tooltip, tooltipUnit, wide_style)
        if (TacoTipConfig.show_power_bar) then
            if (not TacoTipPowerBar) then
                TacoTipPowerBar = CreateFrame("StatusBar", "TacoTipPowerBar", GameTooltip) --[[@as TacoTipPowerBar]]
                TacoTipPowerBar:SetSize(0, 8)
                TacoTipPowerBar:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 2, -9)
                TacoTipPowerBar:SetPoint("TOPRIGHT", GameTooltip, "BOTTOMRIGHT", -2, -9)
                TacoTipPowerBar:SetStatusBarTexture((TT.GetResolvedTooltipStatusBarTexture and TT:GetResolvedTooltipStatusBarTexture()) or
                    "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
                TacoTipPowerBar:SetStatusBarColor(0, 0, 1)
                ---@param self TacoTipPowerBar
                ---@param u string?
                rawset(TacoTipPowerBar, "Update", function(self, u)
                    if (TacoTipConfig.show_power_bar) then
                        local unit = u or resolveTooltipUnit(GameTooltip) or self._tacoTipUnit
                        if (type(unit) ~= "nil" and not isSecretValue(unit) and safeUnitExists(unit)) then
                            local okType, _, power = pcall(UnitPowerType, unit)
                            local color = (okType and power and not isSecretValue(power) and PowerBarColor and PowerBarColor[power]) or
                                FALLBACK_POWER_COLOR
                            self:SetStatusBarColor(color.r or 0, color.g or 0, color.b or 1)
                            local okMax, max = pcall(UnitPowerMax, unit)
                            local okCur, cur = pcall(UnitPower, unit)
                            if (okMax and type(max) ~= "nil") then
                                self:SetMinMaxValues(0, max)
                            end
                            if (okCur and type(cur) ~= "nil") then
                                self:SetValue(cur)
                            end
                            if (self.Text) then
                                if (isSecretValue(cur) or isSecretValue(max)) then
                                    self.Text:SetText("")
                                elseif (type(cur) == "number" and type(max) == "number") then
                                    self.Text:SetText(string.format("%d / %d", cur, max))
                                end
                            end
                        else
                            if (not GameTooltip or not GameTooltip:IsShown()) then
                                self:Hide()
                                stopPowerBarTicker()
                                clearPowerBarPadding(GameTooltip)
                            end
                        end
                    end
                end)

                ---@param self TacoTipPowerBar
                ---@param ... TacoTipValue?
                TacoTipPowerBar:SetScript("OnEvent", function(self, ...)
                    local unit = select(2, ...) --[[@as string?]]
                    if (not self:IsShown()) then
                        return
                    end
                    local ttUnit = resolveTooltipUnit(GameTooltip)
                    if (unit and ttUnit and safeUnitIsUnit(unit, ttUnit) and self.Update) then
                        self:Update(unit)
                    end
                end)
            end
            if (tooltipUnitHasVisiblePower(tooltipUnit)) then
                local barOffsetY = (TacoTipConfig.show_hp_bar and -9) or -1
                if (TacoTipPowerBar._tacoTipAnchorY ~= barOffsetY) then
                    TacoTipPowerBar:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 2, barOffsetY)
                    TacoTipPowerBar:SetPoint("TOPRIGHT", GameTooltip, "BOTTOMRIGHT", -2, barOffsetY)
                    TacoTipPowerBar._tacoTipAnchorY = barOffsetY
                end
                local powerBar = TacoTipPowerBar --[[@as TacoTipPowerBar]]
                if (type(powerBar.Update) == "function") then
                    powerBar:Update(tooltipUnit)
                end
                if (TacoTipPowerBar.GetAlpha and TacoTipPowerBar.SetAlpha) then
                    local okPA, pAlpha = pcall(TacoTipPowerBar.GetAlpha, TacoTipPowerBar)
                    if (okPA and not isSecretValue(pAlpha) and type(pAlpha) == "number" and pAlpha < 0.99) then
                        pcall(TacoTipPowerBar.SetAlpha, TacoTipPowerBar, 1)
                    end
                end
                TacoTipPowerBar:Show()
                startPowerBarTicker()
                if (TacoTipPowerBar._tacoTipUnit ~= tooltipUnit) then
                    if (TacoTipPowerBar.RegisterUnitEvent) then
                        pcall(TacoTipPowerBar.RegisterUnitEvent, TacoTipPowerBar, "UNIT_POWER_UPDATE", tooltipUnit)
                        pcall(TacoTipPowerBar.RegisterUnitEvent, TacoTipPowerBar, "UNIT_MAXPOWER", tooltipUnit)
                        pcall(TacoTipPowerBar.RegisterUnitEvent, TacoTipPowerBar, "UNIT_DISPLAYPOWER", tooltipUnit)
                    else
                        TacoTipPowerBar:RegisterEvent("UNIT_POWER_UPDATE")
                        TacoTipPowerBar:RegisterEvent("UNIT_MAXPOWER")
                        TacoTipPowerBar:RegisterEvent("UNIT_DISPLAYPOWER")
                    end
                    TacoTipPowerBar._tacoTipUnit = tooltipUnit
                end
                if (not wide_style) then
                    clearPowerBarPadding(tooltip)
                end
            else
                TacoTipPowerBar:Hide()
                stopPowerBarTicker()
                if (not wide_style) then
                    clearPowerBarPadding(tooltip)
                end
            end
        elseif (TacoTipPowerBar) then
            TacoTipPowerBar:Hide()
            stopPowerBarTicker()
            if (not wide_style) then
                clearPowerBarPadding(tooltip)
            end
        end
    end
end

---@param tooltip TacoTipTooltipFrame
---@param data table?
local function onTooltipSetUnit(tooltip, data)
    if (not tooltip) then
        return
    end
    -- New render generation for the per-render hostile-color memo.
    hostileColorRenderSeq = hostileColorRenderSeq + 1
    local unitTipState = getTooltipState(tooltip)
    local wasFadingOut = (unitTipState.isFadingOut == true)
    unitTipState.isFadingOut = nil
    if (wasFadingOut and tooltip.GetAlpha and tooltip.SetAlpha) then
        local okAlpha, tipAlpha = pcall(tooltip.GetAlpha, tooltip)
        if (okAlpha and not isSecretValue(tipAlpha) and type(tipAlpha) == "number" and tipAlpha < 0.99) then
            pcall(tooltip.SetAlpha, tooltip, 1)
        end
    end
    if (TT:ShouldHideInCombat()) then
        clearTooltipVisuals(tooltip)
        if (type(tooltip.Hide) == "function") then
            tooltip:Hide()
        end
        return
    end

    noteOwnerUnitGUID(tooltip)
    -- Guarded: on some clients this method is a Lua shim that dereferences a
    -- namespace which may not be loaded, and an unguarded call here throws
    -- before any of the enhancement runs. The safeCall wrapping this function
    -- would swallow that error, silently dropping the entire unit tooltip.
    local name, tooltipUnit
    if (tooltip and type(tooltip.GetUnit) == "function") then
        local ok, retName, retUnit = pcall(tooltip.GetUnit, tooltip)
        if (ok) then
            name, tooltipUnit = retName, retUnit
        end
    end
    tooltipUnit = resolveTooltipUnit(tooltip, tooltipUnit)
    if (not tooltipUnit and data and TT.tooltipDataReadable(data) and data.guid) then
        tooltipUnit = resolveUnitTokenFromGUID(data.guid, tooltip)
    end
    if (not tooltipUnit) then
        local ownerUnit = getTooltipOwnerUnit(tooltip)
        if (ownerUnit and safeUnitExists(ownerUnit)) then
            tooltipUnit = ownerUnit
        end
    end
    -- Identity-restricted world hover: see resolveRestrictedWorldUnit. Only
    -- reached when every plain-token path above came up empty, which is exactly
    -- the non-group unit on an addon-restricted map (a battleground enemy).
    local restrictedUnit = false
    if (not tooltipUnit) then
        tooltipUnit = TT.resolveRestrictedWorldUnit(tooltip, data)
        restrictedUnit = (tooltipUnit ~= nil)
    end
    if (not name and tooltipUnit and type(UnitName) == "function") then
        local okN, uName = pcall(UnitName, tooltipUnit)
        if (okN and uName and not isSecretValue(uName)) then
            name = uName
        end
    end
    if (isSecretValue(name)) then
        name = nil
    end
    if (not tooltipUnit) then
        -- Counted as unresolved, whatever the cause: the rate must not read a
        -- callback that resolved nothing as resolved.
        TT.ev.unitUnresolved = (TT.ev.unitUnresolved or 0) + 1
        local dataReadable = data and TT.tooltipDataReadable(data)
        -- A secret guid is the client saying "this is a unit and I am hiding its
        -- identity" (SecretWhenUnitIdentityRestricted). Note the guid still
        -- READS -- it is a secret value, not an inaccessible table -- so this
        -- test comes after the readability gate, never instead of it.
        local identityWithheld = data and dataReadable and isSecretValue(data.guid)
        local cause = "unresolved-unit"
        if (not tooltip) then
            cause = "no-tooltip"
        elseif (identityWithheld) then
            cause = "restricted-unit"
        elseif (data and dataReadable and data.guid) then
            cause = "unresolved-guid"
        elseif (not name) then
            cause = "no-unit-source"
        end
        -- Only a tooltip that is actually on screen is a render the player is
        -- looking at. A hidden tooltip that could not resolve is not a problem;
        -- counting it was half of the TBC false positive.
        local shown = (tooltip and tooltip.IsShown and tooltip:IsShown()) or false
        if (identityWithheld and shown) then
            -- Not a defect: the client withheld this unit's identity, so no
            -- Unit* call accepts the token and falling back to Blizzard's own
            -- tooltip is the contract. Counted on its own so the report can
            -- separate "the addon failed" from "the client restricted this".
            TT.ev.unitRestricted = (TT.ev.unitRestricted or 0) + 1
        elseif (shown) then
            TT.ev.resolveTooltipUnitFailed = (TT.ev.resolveTooltipUnitFailed or 0) + 1
            TT.ev.resolveTooltipUnitLastCause = cause
        end
        -- No unit was rendered, so there is no token for a later same-token
        -- comparison to match against.
        getTooltipState(tooltip).currentUnitToken = nil
        -- Keep a bounded sample of what WAS available, for the next report.
        if (shown) then
            TT:SampleUnresolvedUnit(cause)
        end
        -- The unit did not resolve. That is NOT the same as "the unit changed".
        --
        -- This path is reached whenever GetUnit and TooltipUtil both come up
        -- empty and the data.guid fallback misses -- and the fallback only knows
        -- "mouseover" and "target". Hovering a UNIT FRAME passes that frame's
        -- own unit (player, target), which is not necessarily the mouseover, so
        -- both comparisons miss and resolution fails on a completely ordinary
        -- hover of your own character. On Retail and WoW Forever the post-call
        -- runs before the client's own Show(), which is when those two reads are
        -- least reliable, so it failed on nearly every frame-hover render.
        --
        -- Calling clearTooltipVisuals with no keepModel defaults it to false,
        -- which hides the portrait, clears the PlayerModel and drops the loaded
        -- unit cache -- and the next render rebuilds all three. The tooltip text
        -- survived, because the already-rendered lines are not cleared here, so
        -- nothing looked broken except a portrait that blinked forever. Live
        -- counters read portrait hide 69 against unit renders 70.
        --
        -- So compare guids rather than guess a unit token from one: when
        -- data.guid matches the unit already rendered, nothing has changed and
        -- the model must survive. A genuinely different guid, or no guid at all,
        -- still tears down as before. Real recycle (OnTooltipCleared/OnHide)
        -- calls clearTooltipVisuals separately and is unaffected.
        --
        -- "no guid at all" is the case that had no home. On Retail and WoW
        -- Forever the postcall supplies data.guid, so "no guid" is rare. On the
        -- CLASSIC FAMILY it is EVERY render: the OnTooltipSetUnit script hook
        -- registered below wraps the handler as
        --   function(tooltip, ...) handleTooltipSetUnit(tooltip) end
        -- which drops the varargs, so `data` is nil and incomingGUID is nil
        -- here every single time. keepModel was therefore always false, so the
        -- retain path (hide, keep the mesh) was always taken -- and this
        -- function RETURNS without reaching TT:ApplyTooltipAppearance, which is
        -- the only place in the addon that calls portrait:Show() at :1209. The
        -- portrait was hidden and nothing in the pipeline could bring it back
        -- for the rest of that show.
        --
        -- The retain path is documented at clearTooltipVisuals as "hide and
        -- re-anchor, but keep the loaded model", written on the assumption that
        -- the caller goes on to re-show. This branch used to take it and then
        -- re-show two lines later -- a Hide()+Show() on a 3D model frame on every
        -- single render for a portrait that had not changed. It no longer takes it:
        -- an unproven change is a complete no-op, and a proven change tears the
        -- mesh down and leaves it down.
        local unresolvedState = getTooltipState(tooltip)
        local incomingGUID = ((data and TT.tooltipDataReadable(data) and data.guid
            and not TT.isSecretValue(data.guid)) and data.guid or nil) --[[@as string?]]
        local changeUnproven = (incomingGUID == nil)
            or TT.safeEquals(incomingGUID, unresolvedState.currentUnitGUID)
        -- keepModel and retainModel both = changeUnproven, and the old call had
        -- both wrong in opposite directions:
        --
        --   unproven (no guid at all -- EVERY Classic render, because the
        --   OnTooltipSetUnit script hook drops the varargs -- or the same guid):
        --   the same character. keepModel=false hid the model, re-anchored it and
        --   relied on the re-show below to put it back; now it is a no-op.
        --
        --   proven different (a guid is present AND differs): the loaded mesh
        --   belongs to the wrong character and must go. keepModel=true means "do
        --   nothing at all", so the stale portrait stayed visible while the
        --   tooltip described someone else -- the exact bleed the contract above
        --   says must not happen. Now it is a full teardown, and nothing re-shows
        --   it: TT:ApplyTooltipAppearance is the only place that shows a portrait,
        --   and it is only reached for a resolved unit.
        clearTooltipVisuals(tooltip, nil, changeUnproven, "unresolved-unit", changeUnproven)
        return
    end

    TT.ev.unitRender = (TT.ev.unitRender or 0) + 1
    -- One UnitIsPlayer read per render, reused by every later branch below
    -- (the same unit cannot change within this synchronous render).
    local isPlayerUnit = safeUnitIsPlayer(tooltipUnit)
    local rawGuid = (data and TT.tooltipDataReadable(data) and data.guid) or safeUnitGUID(tooltipUnit)
    local guid = (rawGuid and not isSecretValue(rawGuid)) and rawGuid or nil
    -- Self has no inspect-cache record: CI:GetUnitData("player") is nil, so the
    -- score memo can never supply a value. The first render registers the
    -- item-load callbacks and TacoTip_GSCallback then clears the retry gate;
    -- without this flag the re-render skipped GetScore entirely and the self
    -- tooltip stayed header-only. Self must always take the live path.
    local isSelf = safeUnitIsUnit(tooltipUnit, "player") or TT.safeEquals(guid, TT.safeUnitGUID("player"))
    -- Resolve the guid BEFORE clearing, so the clear can tell "this unit changed"
    -- from "this is the same unit being re-rendered because a GearScore item load
    -- completed". Only the former may tear down the 3D portrait.
    local state = getTooltipState(tooltip)
    local previousGUID = state.currentUnitGUID
    -- keepModel: true means "same character, GearScore item load completing, border
    -- refresh, re-render" -- all of which must be a complete no-op for the
    -- portrait, or it hides and re-shows on an unchanged model. False (the
    -- default, and what other callers get) tears it down, which is also
    -- what a genuinely different unit needs so the previous mesh cannot persist.
    local isSame = TT.safeEquals(previousGUID, guid)
    -- An identity-restricted render has no GUID on either side, so the GUID
    -- comparison above cannot answer "same character". The token can, within a
    -- tooltip that was not recycled in between: "mouseover" is the same token
    -- for a re-render of the same hover, and treating that as a change would
    -- ClearModel + SetUnit on every render (the 0.2s re-drive on Forever), i.e.
    -- exactly the per-render portrait strobe this comparison exists to prevent.
    -- A genuinely different hover is still caught, because the model is keyed on
    -- the readable name (restrictedUnitNameKey) and a different name reloads it.
    if (not isSame and guid == nil and previousGUID == nil and restrictedUnit
            and state.currentUnitToken == tooltipUnit) then
        isSame = true
    end
    clearTooltipVisuals(tooltip, nil, isSame, "guid-change", isSame)
    state.currentUnitGUID = guid
    state.currentUnitToken = tooltipUnit
    state.restrictedUnit = restrictedUnit or nil
    if (restrictedUnit) then
        TT.ev.unitRestrictedRecovered = (TT.ev.unitRestrictedRecovered or 0) + 1
    end
    storeTooltipPlayerClassColor(tooltip, tooltipUnit)

    if (TacoTipDragButton and TacoTipDragButton:IsShown()) then
        if (not safeUnitIsUnit(tooltipUnit, "player")) then
            -- Apply appearance for the non-player unit even in mover mode
            -- so the backdrop/border/font from a previous player hover
            -- does not persist on the current tooltip.
            TT:ApplyTooltipAppearance(tooltip, tooltipUnit)
            if (TacoTipDragButton.ShowExample) then
                TacoTipDragButton:ShowExample()
            end
            return
        end
    end

    if (CI and guid and isPlayerUnit and not safeUnitIsUnit(tooltipUnit, "player")) then
        if (CI.DoInspect) then
            local okInspect, errInspect = pcall(CI.DoInspect, CI, tooltipUnit)
            if (not okInspect and errInspect) then
                TT:RecordError("Inspect", errInspect, "DoInspect")
            end
        end
    end

    local shiftWideAllowed = not TT:IsShiftWideSuppressed()
    local wide_style = (TacoTipConfig.tip_style == 1 or ((TacoTipConfig.tip_style == 2 or TacoTipConfig.tip_style == 4) and shiftWideAllowed and IsShiftKeyDown()))
    local mini_style = (not wide_style and (TacoTipConfig.tip_style == 4 or TacoTipConfig.tip_style == 5))
    safeWipe(pooledTooltipText)
    safeWipe(pooledLinesToAdd)
    linesToAddCount = 0
    local text = pooledTooltipText
    local linesToAdd = pooledLinesToAdd
    local numLines = (tooltip and type(tooltip.NumLines) == "function") and tooltip:NumLines() or 0
    for i = 1, numLines do
        local leftLine = getTooltipLeftLine(tooltip, i)
        text[i] = leftLine and leftLine:GetText()
    end

    if (not text[1] or isSecretValue(text[1]) or text[1] == "") then
        -- The header cannot be read (instanced combat / an encounter on
        -- Forever). Nothing here may look at it, but the face this unit's lines
        -- were last drawn with is remembered, so the client's own text keeps
        -- its glyphs instead of falling back to the box-per-character roman one.
        if (not TT.ApplyRememberedLineFonts(tooltip, guid)) then
            TT.ApplyTooltipFonts(tooltip)
        end
        -- An identity-restricted unit says nothing else about itself, but it is
        -- still a TacoTip tooltip: the frame's own chrome (border, background,
        -- alpha, portrait policy) does not read the header, so a header the
        -- client withheld must not be the reason the whole tooltip goes bare.
        if (restrictedUnit) then
            TT:ApplyTooltipAppearance(tooltip, tooltipUnit)
        end
        return
    end
    if (isPlayerUnit and (not text[2] or isSecretValue(text[2]) or text[2] == "")) then
        if (not TT.ApplyRememberedLineFonts(tooltip, guid)) then
            TT.ApplyTooltipFonts(tooltip)
        end
        if (restrictedUnit) then
            TT:ApplyTooltipAppearance(tooltip, tooltipUnit)
        end
        return
    end

    -- Find the actual level line: players in guilds have the guild on line 2,
    -- so the level text shifts to line 3.
    local levelLineIndex = 2
    if (text[2] and not isSecretValue(text[2]) and string.find(text[2], "<.+>")) then
        if (text[3] and not isSecretValue(text[3]) and text[3] ~= "" and not string.find(text[3], "<.+>")) then
            levelLineIndex = 3
        end
    end
    text[levelLineIndex] = colorizeUnitLevelLine(tooltip, tooltipUnit, text[levelLineIndex], levelLineIndex)

    if (isForever and isPlayerUnit) then
        -- Forever owns the final player tooltip. The client contributes the
        -- name / guild / level header, which was captured above and is
        -- rewritten in place (keeping its client-set colour). Every row past
        -- the header is dropped here so a row the addon did not write in this
        -- render can never be re-emitted through the write-back below.
        --
        -- Players only. Creature tooltips carry the client's own rows past the
        -- level line -- titles, quest markers, trainer/repair tags -- and
        -- nothing in this addon re-emits them, so dropping them here emptied
        -- NPC data.
        if (numLines > levelLineIndex) then
            for i = levelLineIndex + 1, numLines do
                text[i] = nil
            end
        end
    end

    if (TacoTipConfig.show_target and safeUnitExists(tooltipUnit) and not safeUnitIsUnit(tooltipUnit, "player")) then
        local unitTarget = tooltipUnit .. "target"
        local targetName = TT.GetFullUnitName(unitTarget)
        if (not targetName) then
            local okTN, rawTN = pcall(UnitName, unitTarget)
            if (okTN) then
                if (isSecretValue(rawTN)) then
                    targetName = _G.UNKNOWN or "Unknown"
                elseif (type(rawTN) == "string" and rawTN ~= "") then
                    targetName = rawTN
                end
            end
        end

        if (targetName) then
            if (safeUnitIsUnit(unitTarget, tooltipUnit)) then
                if (wide_style) then
                    addLineDouble(L["Target"] .. ":", L["Self"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                        NORMAL_FONT_COLOR.b,
                        HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
                else
                    addLineSingle(L["Target"] .. ": |cFFFFFFFF" .. L["Self"] .. "|r", 1, 1, 1)
                end
            elseif (safeUnitIsUnit(unitTarget, "player")) then
                if (wide_style) then
                    addLineDouble(L["Target"] .. ":", L["You"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                        NORMAL_FONT_COLOR.b, 1, 1, 0)
                else
                    addLineSingle(L["Target"] .. ": |cFFFFFF00" .. L["You"] .. "|r", 1, 1, 1)
                end
            elseif (safeUnitIsPlayer(unitTarget)) then
                local classc
                if (TacoTipConfig.color_class) then
                    -- UnitClass is SecretArguments="AllowedWhenUntainted" and
                    -- SecretWhenUnitIdentityRestricted: on a restricted unit the
                    -- class token comes back secret, so `if (targetClass)` is a
                    -- boolean test on a secret value and throws. Guard the call
                    -- AND the answer; getClassColor re-checks, but it must not be
                    -- handed a secret in the first place.
                    local okClass, _, targetClass = pcall(UnitClass, unitTarget)
                    if (okClass and not isSecretValue(targetClass)
                            and type(targetClass) == "string") then
                        classc = getClassColor(targetClass)
                    end
                end
                if (classc) then
                    local colorCode = makeColorCode(classc.r, classc.g, classc.b)
                    if (wide_style) then
                        local targetLine = string.format("%s%s|r (%s)", colorCode, targetName, L["Player"])
                        addLineDouble(L["Target"] .. ":", targetLine, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                            NORMAL_FONT_COLOR.b,
                            HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
                    else
                        addLineSingle(string.format("%s: %s%s|r (%s)", L["Target"], colorCode, targetName, L["Player"]),
                            1, 1, 1)
                    end
                else
                    if (wide_style) then
                        addLineDouble(L["Target"] .. ":", targetName .. " (" .. L["Player"] .. ")", NORMAL_FONT_COLOR.r,
                            NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g,
                            HIGHLIGHT_FONT_COLOR.b)
                    else
                        addLineSingle(L["Target"] .. ": |cFFFFFFFF" .. targetName .. " (" .. L["Player"] .. ")|r", 1, 1,
                            1)
                    end
                end
            elseif (safeUnitIsUnit(unitTarget, "pet") or isOtherPlayersPet(unitTarget)) then
                if (wide_style) then
                    addLineDouble(L["Target"] .. ":", targetName .. " (" .. L["Pet"] .. ")", NORMAL_FONT_COLOR.r,
                        NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g,
                        HIGHLIGHT_FONT_COLOR.b)
                else
                    addLineSingle(L["Target"] .. ": |cFFFFFFFF" .. targetName .. " (" .. L["Pet"] .. ")|r", 1, 1, 1)
                end
            else
                if (wide_style) then
                    addLineDouble(L["Target"] .. ":", targetName, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                        NORMAL_FONT_COLOR.b,
                        HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
                else
                    addLineSingle(L["Target"] .. ": |cFFFFFFFF" .. targetName .. "|r", 1, 1, 1)
                end
            end
        else
            local inSameMap = true
            local inGroup = (type(IsInGroup) == "function" and IsInGroup())
            -- Both group tests go through the secret-safe helpers: UnitInRaid is
            -- SecretWhenUnitIdentityRestricted and UnitInParty takes a unit token
            -- under SecretArguments = "AllowedWhenUntainted", so a bare call can
            -- hand tainted code an error instead of an answer. A group answer the
            -- client will not give reads as false.
            if (inGroup and (safeUnitInRaid(tooltipUnit) or safeUnitInParty(tooltipUnit))) then
                if (GetBestMapForUnit) then
                    local okU, unitMap = pcall(GetBestMapForUnit, tooltipUnit)
                    local okP, playerMap = pcall(GetBestMapForUnit, "player")
                    if (okU and okP and unitMap and playerMap and not isSecretValue(unitMap) and not isSecretValue(playerMap)) then
                        if (not safeEquals(unitMap, playerMap)) then
                            inSameMap = false
                        end
                    end
                end
            end
            if (inSameMap) then
                if (wide_style) then
                    addLineDouble(L["Target"] .. ":", L["None"], NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g,
                        NORMAL_FONT_COLOR.b,
                        GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b)
                else
                    addLineSingle(L["Target"] .. ": |cFF808080" .. L["None"] .. "|r", 1, 1, 1)
                end
            end
        end
    end

    if (isPlayerUnit) then
        local class
        text, class = TT._formatPlayerIdentityAndIcons(tooltip, tooltipUnit, name, text, numLines, wide_style)
        if (not TT:ShouldHideInCombat()) then
            local beforeTalentLines = linesToAddCount
            TT._appendUnitTalentLines(tooltip, tooltipUnit, guid, class, wide_style)
            local addedTalents = linesToAddCount > beforeTalentLines
            if (TacoTipConfig.show_separators and addedTalents) then
                local sepLine = wide_style
                    and {
                        " ",
                        " ",
                        GRAY_FONT_COLOR.r,
                        GRAY_FONT_COLOR.g,
                        GRAY_FONT_COLOR.b,
                        GRAY_FONT_COLOR.r,
                        GRAY_FONT_COLOR.g,
                        GRAY_FONT_COLOR.b,
                        isDouble = true
                    }
                    or { SEPARATOR_LINE, GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b }
                table.insert(linesToAdd, beforeTalentLines + 1, sepLine)
                linesToAddCount = linesToAddCount + 1
                if (wide_style) then
                    addLineDouble(" ", " ", GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b, GRAY_FONT_COLOR.r,
                        GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b)
                else
                    addLineSingle(SEPARATOR_LINE, GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g,
                        GRAY_FONT_COLOR.b)
                end
            end
            local miniText = ""
            local needGsScore = TacoTipConfig.show_gs_player and true or false
            local needPawnScore = (isPawnLoaded and TT_PAWN and TT_PAWN.GetScore and TacoTipConfig.show_pawn_player)
                and true or false
            local scoreData, items, scoreNow, retryDue, pawnDue
            local warmedThisRender = false
            if ((needGsScore or needPawnScore) and guid) then
                scoreData = (CI and type(CI.GetUnitData) == "function") and CI:GetUnitData(guid) or nil
                items = scoreData and scoreData.items or nil
                scoreNow = (type(GetTime) == "function") and GetTime() or 0
                if (needGsScore) then
                    retryDue = TT.gearScoreRetryDue(guid, scoreNow)
                end
                if (needPawnScore) then
                    pawnDue = TT.pawnRetryDue(guid, scoreNow)
                end
            end
            local skipUnpopulatedCache = (not isSelf and scoreData ~= nil
                and scoreData.incomplete == true and not scoreData.time)
            if (needGsScore) then
                local gearscore, avg_ilvl = TT.getGearScoreMemo(guid, items)
                if (not gearscore) then
                    gearscore, avg_ilvl = 0, 0
                    if (retryDue or isSelf) then
                        gearscore, avg_ilvl = GearScore:GetScore(guid, retryDue)
                        if (gearscore > 0) then
                            TT.clearGearScoreRetry(guid)
                            -- Forever self is memoized too: setGearScoreMemo
                            -- routes it to TT._selfGSMemo (no items needed).
                            -- Non-Forever self is left exactly as before: its
                            -- items are nil, so the guarded write is a no-op.
                            if (not isSelf or isForever) then
                                TT.setGearScoreMemo(guid, items, gearscore, avg_ilvl)
                            end
                        elseif (not skipUnpopulatedCache) then
                            -- GetScore just registered the load callbacks for every
                            -- uncached slot (which calls RequestLoadItemDataByID);
                            -- mark them warmed so WarmGearItemData / Pawn / Extras
                            -- do not fire duplicate bursts in the same 2s window.
                            TT.noteGearScoreRetry(guid, scoreNow)
                            TT:WarmGearItemData(guid)
                            warmedThisRender = true
                        end
                    end
                    if (gearscore == 0 and not isSelf and guid) then
                        local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
                        if (type(rankDB) == "table" and type(rankDB.GetRecord) == "function") then
                            local okRec, dbRec = pcall(rankDB.GetRecord, guid)
                            local dbTbl = (okRec and type(dbRec) == "table") and dbRec --[[@as table?]] or nil
                            local recGS = dbTbl and tonumber(dbTbl.gs) or nil
                            if (recGS and recGS > 0) then
                                gearscore = math.floor(recGS + 0.5)
                                local recIlvl = dbTbl and tonumber(dbTbl.ilvl)
                                if (recIlvl and recIlvl > 0) then
                                    avg_ilvl = math.floor(recIlvl + 0.5)
                                end
                            end
                        end
                    end
                    local syncYielded = (type(TT.SyncDB) == "table"
                        and type(TT.SyncDB.IsYieldedToExtras) == "function"
                        and TT.SyncDB.IsYieldedToExtras() == true)
                    if (gearscore == 0 and not isSelf and guid and not syncYielded
                            and type(TT.SyncDB) == "table" and type(TT.SyncDB.GetRecord) == "function") then
                        local okS, sRec = pcall(TT.SyncDB.GetRecord, guid)
                        if (okS and type(sRec) == "table") then
                            local sGS = tonumber(sRec.gs)
                            if (sGS and sGS > 0) then
                                gearscore = math.floor(sGS + 0.5)
                                local sIlvl = tonumber(sRec.ilvl)
                                if (sIlvl and sIlvl > 0) then
                                    avg_ilvl = math.floor(sIlvl + 0.5)
                                end
                            end
                        end
                    end
                end
                if (gearscore > 0) then
                    local r, g, b = GearScore:GetQuality(gearscore)
                    if (wide_style) then
                        addLineDouble("GearScore: " .. gearscore, "(iLvl: " .. tostring(avg_ilvl or 0) .. ")", r, g, b, r, g, b)
                    elseif (mini_style) then
                        local gsColor = makeColorCode(r, g, b)
                        miniText = string.format("%sGS: %s  L: %s|r  ", gsColor, gearscore, avg_ilvl)
                    else
                        local gsColor = makeColorCode(r, g, b)
                        addLineSingle(string.format("GearScore: %s%s|r", gsColor, gearscore), 1, 1, 1)
                        if (avg_ilvl and avg_ilvl > 0) then
                            if (TacoTipConfig.show_ilvl_inline) then
                                text[1] = text[1] .. string.format(" %s[%s]|r", gsColor, avg_ilvl)
                            else
                                addLineSingle(string.format("iLvl: %s%s|r", gsColor, avg_ilvl), 1, 1, 1)
                            end
                        end
                    end
                end
            end
            if (needPawnScore) then
                local activeGroup = (CI and CI.GetActiveTalentGroup and CI:GetActiveTalentGroup(guid)) or 1
                local pawnScore, specName, specColor = TT.getPawnScoreMemo(guid, items, activeGroup)
                if (pawnScore == nil) then
                    pawnScore, specName, specColor = 0, nil, nil
                    if (pawnDue or isSelf) then
                        -- Pawn is an external addon. A throw here used to abort
                        -- the whole render before the write-back, taking the
                        -- already-queued GearScore/iLvl lines with it; isolate it.
                        local pawnOk, pScore, pSpec, pColor, pReady = pcall(TT_PAWN.GetScore, TT_PAWN,
                            guid, not needGsScore, activeGroup)
                        if (pawnOk) then
                            pawnScore, specName, specColor = pScore, pSpec, pColor
                            if (type(pawnScore) ~= "number") then pawnScore = 0 end
                        else
                            TT:RecordError("Pawn", pScore, "GetScore")
                            pawnScore = 0
                            pReady = false
                        end
                        if (type(pawnScore) == "number" and pawnScore > 0) then
                            TT.clearPawnRetry(guid)
                            TT.setPawnScoreMemo(guid, items, activeGroup, pawnScore, specName, specColor)
                        elseif (pReady == false) then
                            if (not skipUnpopulatedCache) then
                                TT.notePawnRetry(guid, scoreNow)
                                if (not warmedThisRender) then
                                    TT:WarmGearItemData(guid)
                                end
                            end
                        else
                            -- All items were cached locally, but Pawn produced 0 (e.g. no scale for class/spec).
                            -- Memoize 0 so we don't re-run the 18-slot check on every tooltip render tick!
                            TT.clearPawnRetry(guid)
                            TT.setPawnScoreMemo(guid, items, activeGroup, 0, specName or "", specColor or "|cffffffff")
                        end
                    end
                end
                if (pawnScore and pawnScore > 0) then
                    if (wide_style) then
                        addLineDouble(string.format("Pawn: %s%.2f|r", specColor, pawnScore),
                            string.format("%s(%s)|r", specColor,
                                specName), 1, 1, 1, 1, 1, 1)
                    elseif (mini_style) then
                        miniText = miniText .. string.format("P: %s%.1f|r", specColor, pawnScore)
                    else
                        addLineSingle(string.format("Pawn: %s%.2f (%s)|r", specColor, pawnScore, specName), 1, 1, 1)
                    end
                end
            end
            if (miniText ~= "") then
                addLineSingle(miniText, 1, 1, 1)
            end
            -- Only Retail has achievement points for now. The options
            -- toggle is disabled elsewhere, but a saved true value must not
            -- leak a row onto a client that does not render it.
            if (TacoTipConfig.show_achievement_points and isRetail) then
                local achi_pts
                if (CI and CI.GetTotalAchievementPoints) then
                    achi_pts = CI:GetTotalAchievementPoints(guid)
                end
                if (not achi_pts and GetTotalAchievementPoints and TT.safeEquals(guid, TT.safeUnitGUID("player"))) then
                    local okAchi, pts = pcall(GetTotalAchievementPoints)
                    if (okAchi and not isSecretValue(pts) and type(pts) == "number" and pts > 0) then
                        achi_pts = pts
                    end
                end
                if (achi_pts) then
                    if (wide_style) then
                        addLineDouble(ACHIEVEMENT_ICON .. " " .. achi_pts, " ", 1, 1, 1, 1, 1, 1)
                    else
                        addLineSingle(ACHIEVEMENT_ICON .. " " .. achi_pts, 1, 1, 1)
                    end
                end
            end
            -- The hovered unit's zone, at the bottom of the tooltip below Pawn.
            -- Gated on the four unit-frame families (see isZoneRowEligibleUnit)
            -- and on the client answering C_Map.GetBestMapForUnit; a unit the
            -- client cannot place produces no row. Drawn on EVERY client
            -- family -- not just Forever -- with combat and instance
            -- encounters as the only suppression (operator direction,
            -- 2026-11-26). The map query uses the OWNER frame's unit
            -- token: the tooltip's resolved token is often "mouseover", which the
            -- client does not answer for (C_Map.GetBestMapForUnit documents the player
            -- and party members only, MapDocumentation.lua:49-60). The tooltip unit is
            -- the fallback. The label is the client's own localized ZONE string, so no
            -- locale key is invented here.
            TT._appendUnitZoneRow(tooltip, tooltipUnit, wide_style)
        end
    end

    local n = 0
    local maxTextLines = math.max(numLines, #text)
    for i = 1, maxTextLines do
        if (text[i]) then
            if (isSecretValue(text[i])) then
                -- The client's own secret line (an NPC's level line can
                -- arrive secret): count it so later plain lines keep
                -- their original rows, but never compare, SetText or
                -- AddLine it -- the text[i] ~= "" comparison itself raises
                -- on a secret value and would abort the whole render.
                n = n + 1
            elseif (text[i] ~= "") then
                n = n + 1
                if (n <= numLines) then
                    local line = getTooltipLeftLine(tooltip, n) --[[@as TacoTipLineFontString?]]
                    if (line) then
                        line:SetText(text[i])
                        if (line.Show and line.IsShown and not line:IsShown()) then
                            line:Show()
                        end
                    end
                else
                    if (tooltip) then tooltip:AddLine(text[i], 1, 1, 1) end
                end
            end
        end
    end
    if (wide_style) then
        local anchorLine = getTooltipLeftLine(tooltip, n)
        local nextAddedIndex = math.max(n, numLines) + 1
        for i = n + 1, numLines do
            local left = getTooltipLeftLine(tooltip, i)
            local right = getTooltipRightLine(tooltip, i)
            if (left) then
                left:SetText()
                left:Hide()
                left._tacoTipWideAnchor = nil
            end
            if (right) then
                right:SetText()
                right:Hide()
            end
        end
        for i = 1, linesToAddCount do
            local v = linesToAdd[i]
            if (not v) then break end
            if (v.isDouble) then
                if (tooltip) then tooltip:AddDoubleLine(v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8]) end
            else
                if (tooltip) then tooltip:AddLine(v[1], v[2] or 1, v[3] or 1, v[4] or 1) end
            end
        end
        local lastUsedWideLine = (linesToAddCount > 0) and (nextAddedIndex + linesToAddCount - 1) or n
        local totalWideLines = (tooltip and type(tooltip.NumLines) == "function") and tooltip:NumLines() or numLines
        for i = lastUsedWideLine + 1, totalWideLines do
            local left = getTooltipLeftLine(tooltip, i)
            local right = getTooltipRightLine(tooltip, i)
            if (left) then
                left:SetText()
                left:Hide()
                left._tacoTipWideAnchor = nil
            end
            if (right) then
                right:SetText()
                right:Hide()
            end
        end
        local tipStateEarly = getTooltipState(tooltip)
        if (linesToAddCount > 0) then
            local nextLeft = getTooltipLeftLine(tooltip, nextAddedIndex)
            if (tipStateEarly.wideAnchorLeft and tipStateEarly.wideAnchorLeft ~= nextLeft) then
                local oldLeft = tipStateEarly.wideAnchorLeft
                if (oldLeft) then
                    oldLeft._tacoTipWideAnchor = nil
                    -- Re-anchor the old continuation line under the line before it.
                    -- The line before it is NOT simply nextAddedIndex-1: when the old
                    -- anchor is still the last original line (prevIdx lands on
                    -- oldLeft itself), anchoring to it would anchor a line to
                    -- itself. Find oldLeft's own index, as the non-wide branch does.
                    for idx = 2, math.max(nextAddedIndex - 1, 1) do
                        if (getTooltipLeftLine(tooltip, idx) == oldLeft) then
                            local prevLeft = getTooltipLeftLine(tooltip, idx - 1)
                            if (prevLeft and prevLeft ~= oldLeft
                                    and type(oldLeft.ClearAllPoints) == "function"
                                    and type(oldLeft.SetPoint) == "function") then
                                oldLeft:ClearAllPoints()
                                oldLeft:SetPoint("TOPLEFT", prevLeft, "BOTTOMLEFT", 0, -2)
                            end
                            break
                        end
                    end
                end
            end
            if (nextLeft and anchorLine and nextLeft ~= anchorLine) then
                tipStateEarly.wideAnchorLeft = nextLeft
                tipStateEarly.wideAnchorTarget = anchorLine
                TT.ApplyWideContinuationAnchor(tooltip)
            else
                tipStateEarly.wideAnchorLeft = nil
                tipStateEarly.wideAnchorTarget = nil
            end
        else
            tipStateEarly.wideAnchorLeft = nil
            tipStateEarly.wideAnchorTarget = nil
        end
    else
        local nonWideState = getTooltipState(tooltip)
        if (nonWideState.wideAnchorLeft) then
            local oldLeft = nonWideState.wideAnchorLeft
            if (oldLeft) then
                oldLeft._tacoTipWideAnchor = nil
                local maxCheck = math.max((tooltip.NumLines and tooltip:NumLines()) or 0, 20)
                for idx = 2, maxCheck do
                    if (getTooltipLeftLine(tooltip, idx) == oldLeft) then
                        local prevLeft = getTooltipLeftLine(tooltip, idx - 1)
                        if (prevLeft and prevLeft ~= oldLeft
                                and type(oldLeft.ClearAllPoints) == "function"
                                and type(oldLeft.SetPoint) == "function") then
                            oldLeft:ClearAllPoints()
                            oldLeft:SetPoint("TOPLEFT", prevLeft, "BOTTOMLEFT", 0, -2)
                        end
                        break
                    end
                end
            end
        end
        nonWideState.wideAnchorLeft = nil
        nonWideState.wideAnchorTarget = nil
        for i = 1, linesToAddCount do
            local v = linesToAdd[i]
            if (not v) then break end
            -- The record shape decides where the colours live: addLineDouble
            -- keeps the right-hand text in [2] and its colours in [3]..[8],
            -- addLineSingle keeps its colours in [2]..[4]. Reading a double
            -- record as a single one therefore hands the right-hand TEXT to a
            -- colour parameter, which the C API refuses.
            --
            -- Testing the flag is not enough on its own either: a record that
            -- matches neither shape must still never reach SetTextColor /
            -- AddLine as a string, so every channel is coerced.
            local txt, r, g, b
            if (v.isDouble) then
                -- Non-wide tooltips have no right column; render the double
                -- record as a single concatenated line instead of AddDoubleLine.
                txt = tostring(v[1])
                if (v[2] ~= nil and v[2] ~= "") then
                    txt = txt .. "  " .. tostring(v[2])
                end
                r, g, b = tonumber(v[3]), tonumber(v[4]), tonumber(v[5])
            else
                txt = v[1]
                r, g, b = tonumber(v[2]), tonumber(v[3]), tonumber(v[4])
            end
            if (not r or not g or not b) then
                r, g, b = 1, 1, 1
            end
            if (n < numLines) then
                n = n + 1
                local left = getTooltipLeftLine(tooltip, n)
                local right = getTooltipRightLine(tooltip, n)
                if (left) then
                    left:SetTextColor(r or 1, g or 1, b or 1)
                    left:SetText(txt)
                    if (left.Show and left.IsShown and not left:IsShown()) then
                        left:Show()
                    end
                end
                if (right) then
                    right:SetText()
                    right:Hide()
                end
            elseif (tooltip) then
                tooltip:AddLine(txt, r, g, b)
            end
        end
        while (n < numLines) do
            n = n + 1
            local left = getTooltipLeftLine(tooltip, n)
            local right = getTooltipRightLine(tooltip, n)
            if (left) then
                left:SetText()
                left:Hide()
            end
            if (right) then
                right:SetText()
                right:Hide()
            end
        end
    end


    if (GameTooltipStatusBar) then
        if (not TacoTipConfig.show_hp_bar) then
            if (GameTooltipStatusBar:IsShown()) then
                GameTooltipStatusBar:Hide()
            end
        elseif (GameTooltipStatusBar.GetAlpha and GameTooltipStatusBar.SetAlpha) then
            local barAlpha = GameTooltipStatusBar:GetAlpha()
            if (not isSecretValue(barAlpha) and type(barAlpha) == "number" and barAlpha < 0.99) then
                GameTooltipStatusBar:SetAlpha(1)
            end
        end
    end

    TT._renderTooltipPowerBar(tooltip, tooltipUnit, wide_style)

    -- Unconditional in the old code: not even a capability check, let alone a
    -- value comparison, on a path that runs at the end of every render.
    if (tooltip and tooltip.SetClampRectInsets and not (type(InCombatLockdown) == "function" and InCombatLockdown())) then
        if (tooltip._tacoTipClampBottom ~= 15) then
            pcall(tooltip.SetClampRectInsets, tooltip, 0, 0, 15, 15)
            tooltip._tacoTipClampBottom = 15
        end
    end

    if (tooltip and tooltip.SetMinimumWidth and TT.CanMutateTooltipLayout(tooltip)) then
        local okMin, currentMin = true, -1
        if (tooltip.GetMinimumWidth) then
            okMin, currentMin = pcall(tooltip.GetMinimumWidth, tooltip)
        end
        if (not okMin or isSecretValue(currentMin) or currentMin ~= 0) then
            pcall(tooltip.SetMinimumWidth, tooltip, 0)
        end
    end


    applyTooltipMaxWidth(tooltip)

    TT:ApplyTooltipAppearance(tooltip, tooltipUnit)

    local tipState = getTooltipState(tooltip)
    if (isForever and tooltip and tooltip.IsShown and not tooltip:IsShown()) then
        tipState.unitFontsAppliedForShow = true
    else
        tipState.unitFontsAppliedForShow = nil
    end

    -- wide_style no longer adds artificial bottom padding: TT.ApplyWideContinuationAnchor
    -- keeps appended rows anchored directly below the last visible header line across
    -- Show()/OnShow, so Blizzard's native bottom margin is already balanced.
    local wideBottomPad = 0
    tipState.wideBottomPadding = nil
    TT:ApplyTooltipBottomPadding(tooltip, wideBottomPad)

    -- Refresh layout when updating an already-shown tooltip so font size changes,
    -- wrapping bounds, wide_style continuation anchors, and bottom padding are
    -- reflected in the frame height immediately.
    if (tooltip and tooltip.IsShown and tooltip:IsShown()
            and type(tooltip.Show) == "function" and not tipState.inTooltipRefreshShow) then
        tipState.inTooltipRefreshShow = true
        pcall(tooltip.Show, tooltip)
        tipState.inTooltipRefreshShow = nil
        TT.ApplyWideContinuationAnchor(tooltip)
    end
end

-- Tells whether a tooltip actually runs the modern data pipeline, as opposed to
-- merely having the processor globals defined.
--
-- TBC Anniversary and WotLK Titanforge BOTH define TooltipDataProcessor and
-- Enum.TooltipDataType (Blizzard_SharedXMLGame.toc excludes only "vanilla"), but
-- their GameTooltip mixes in GameTooltipMixin alone -- never
-- TooltipDataHandlerMixin. ProcessTooltipPostCalls is a file-local in
-- TooltipDataHandler.lua reached only through TooltipDataHandlerMixin:ProcessInfo,
-- so on those clients an AddTooltipPostCall registration succeeds and the callback
-- is never invoked. Testing for the mixin's own methods (:408 GetPrimaryTooltipData,
-- :418 IsTooltipType) is the only presence test that actually discriminates.
stage("unit-hook")

---@param tooltip table?
---@return boolean
local function dataPipelineActive(tooltip)
    return (tooltip
        and type(tooltip.IsTooltipType) == "function"
        and type(tooltip.GetPrimaryTooltipData) == "function"
        and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType) and true or false
end

---@param tooltip table?
---@param data table?
local function handleTooltipSetUnit(tooltip, data)
    cancelDelayedTooltip(tooltip)
    TT.cancelPendingUnitRefresh()
    if (not tooltip) then
        return
    end
    if (TT:ShouldHideInCombat()) then
        clearTooltipVisuals(tooltip)
        if (type(tooltip.Hide) == "function") then
            tooltip:Hide()
        end
        return
    end

    local delay = TacoTipConfig.tooltip_delay or 0
    local isPeriodicSameUnit = false
    if (delay > 0 and tooltip == GameTooltip and type(tooltip.IsShown) == "function") then
        local okSh, sh = pcall(tooltip.IsShown, tooltip)
        if (okSh and not isSecretValue(sh) and sh == true) then
            local state = getTooltipState(tooltip)
            local curUnit = resolveTooltipUnit(tooltip)
            if (curUnit and state.currentUnitToken and safeEquals(curUnit, state.currentUnitToken)) then
                isPeriodicSameUnit = true
            end
        end
    end
    if (delay > 0 and not isPeriodicSameUnit and tooltip == GameTooltip and not InCombatLockdown() and type(NewTimer) == "function") then
        local state = getTooltipState(tooltip)
        local timer
        timer = NewTimer(delay, function()
            if (state.delayedTooltipTimer == timer) then
                state.delayedTooltipTimer = nil
            end
            safeCall(onTooltipSetUnit, tooltip, data)
        end)
        state.delayedTooltipTimer = timer
    else
        safeCall(onTooltipSetUnit, tooltip, data)
    end
end

-- Register BOTH paths. On a correctly-detected client exactly one fires; on a
-- client where the probe is wrong, having both registered is strictly better than
-- having registered only the one that never runs. handleTooltipSetUnit cancels
-- any pending tooltip work first, so a duplicate delivery is a no-op.
--
-- EVERY HookScript below is guarded with HasScript, and that is load-critical, not
-- defensive tidiness. HookScript raises
--   bad argument #2 to 'HookScript' (Usage: self:HookScript(scriptTypeName, script))
-- when the frame does not already declare that script. Retail and WoW Forever
-- changed their tooltip template: SharedTooltipTemplate declares only OnShow,
-- OnHide, OnLoad, OnTooltipSetDefaultAnchor and OnTooltipCleared. The Classic
-- template additionally declares OnTooltipSetUnit, OnTooltipSetItem and
-- OnTooltipSetSpell. Hooking one of those unconditionally therefore threw at FILE
-- SCOPE on Retail, which aborted the remainder of main.lua -- no item hooks, no
-- visual clearing, no anchor hook, no overlays and no tooltip mover, while
-- options.lua (loaded earlier) kept working and the mover reported itself "not
-- ready". That was the whole Retail failure.
-- Hooks `scriptName` on every frame in `frames` that declares it, and returns a
-- comma-separated list of "<label>" for each frame actually hooked, or nil when
-- none were.
--
-- EVERY frame in the list is attempted. An earlier success must never stop the
-- rest: the first version of this helper used a short-circuiting `or` chain, so
-- on the Classic family -- where GameTooltip is first and does declare
-- OnTooltipSetItem -- ShoppingTooltip1, ShoppingTooltip2 and ItemRefTooltip
-- were silently never hooked. That is a regression on the three clients that
-- previously worked, traded for a fix on the two that did not.
---@param scriptName string
---@param handler function
---@param frames table[]
---@return string?
local function hookTooltipScripts(scriptName, handler, frames)
    local hooked = {}
    for i = 1, #frames do
        local frame, label = frames[i][1] --[[@as Frame?]], frames[i][2] --[[@as string]]
        if (frame and type(frame) == "table" and frame.HasScript
                and frame:HasScript(scriptName)) then
            frame:HookScript(scriptName, handler)
            hooked[#hooked + 1] = label
        end
    end
    if (#hooked == 0) then
        return nil
    end
    return table.concat(hooked, ",")
end
TT.HookedTooltipScripts = TT.HookedTooltipScripts or {}

if (dataPipelineActive(GameTooltip)) then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, handleTooltipSetUnit)
    TT.HookedTooltipScripts.Unit = "postcall"
end
TT.HookedTooltipScripts.Unit = TT.HookedTooltipScripts.Unit
    or hookTooltipScripts("OnTooltipSetUnit",
        ---@param tooltip GameTooltip
        function(tooltip)
            handleTooltipSetUnit(tooltip)
        end,
        { { GameTooltip, "GameTooltip" } })

---@param tooltip table?
---@param data table?
---@param payloadOnly boolean?
---@param droppedLink table?
---@return string?
local function resolveTooltipItem(tooltip, data, payloadOnly, droppedLink)
    if (type(droppedLink) == "table") then
        droppedLink.secret = false
    end
    -- payloadOnly is the data-pipeline client (Forever). The post-call payload
    -- is the client's sanctioned hand-off: the secure delegate behind the
    -- accessor strips taint from it, so we forward it rather than re-derive
    -- anything. `GetItem` / `GetDisplayedItem` are tooltip-INFO reads, and
    -- Blizzard's own comment says reading that from a tainted hook can carry
    -- taint into ProcessInfo, which makes a tooltip with secret line data
    -- display no lines (GameTooltip.lua:994-1003). A pipeline client always
    -- has the payload, so the reads are skipped there; the classic families
    -- have no payload and keep both reads byte-identical.
    if (not payloadOnly and tooltip and tooltip.GetItem) then
        ---@type boolean, TacoTipValue?, string?
        local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
        if (ok and itemLink and not isSecretValue(itemLink)) then return itemLink end
    end
    if (not payloadOnly and TooltipUtil and TooltipUtil.GetDisplayedItem and tooltip) then
        ---@type boolean, TacoTipValue?, string?
        local ok, _, dispLink = pcall(TooltipUtil.GetDisplayedItem, tooltip)
        if (ok and dispLink and not isSecretValue(dispLink)) then return dispLink end
    end
    if (data and TT.tooltipDataReadable(data)) then
        -- `hyperlink` is what the post-call actually supplies for an item, so
        -- this is the branch that fires in practice on Retail / WoW Forever.
        if (data.hyperlink and not isSecretValue(data.hyperlink)) then return data.hyperlink --[[@as string]] end
        if (data.hyperlink) then
            -- A link the client marked secret: dropped before any C_Item call,
            -- and counted so /tt diag can say this is what happened.
            TT.ev.itemSecretLink = (TT.ev.itemSecretLink or 0) + 1
            TT:NoteSecretRefusal("item-link")
            if (type(droppedLink) == "table") then
                droppedLink.secret = true
            end
        end
        -- GetItemLinkByGUID is documented only on Forever and Retail; on the
        -- Classic branches this whole arm is skipped.
        if (data.guid and not isSecretValue(data.guid) and C_Item and C_Item.GetItemLinkByGUID) then
            ---@type boolean, string?
            local ok, link = pcall(C_Item.GetItemLinkByGUID, data.guid)
            -- itemLink is documented Nilable; type() answers "is nil" without
            -- comparing a value that can also arrive secret.
            if (ok and type(link) ~= "nil" and not isSecretValue(link)) then return link end
        end
        -- There is deliberately no itemID -> link fallback. C_Item.GetItemLink
        -- takes an ItemLocation, not an itemID, and no documented C_Item
        -- function accepts a bare itemID. An earlier `C_Item.GetItemLinkByID`
        -- arm looked plausible but has zero call sites on any of the five
        -- clients, so it was dead code on every one of them.
    end
    return nil
end

TT.ITEM_QUALITY_BORDER_FALLBACK = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
    [6] = { 0.90, 0.80, 0.50 },
    [7] = { 0.00, 0.80, 1.00 },
}

---@param quality integer?
---@return number?, number?, number?
function TT:GetItemQualityBorderColor(quality)
    if (not quality or type(quality) ~= "number" or isSecretValue(quality) or quality < 0) then
        return nil
    end
    local getQualityColor = (_G.C_Item and _G.C_Item.GetItemQualityColor) or _G.GetItemQualityColor
    if (type(getQualityColor) == "function") then
        ---@type boolean, number?, number?, number?
        local ok, r, g, b = pcall(getQualityColor, quality)
        if (ok and type(r) == "number" and type(g) == "number" and type(b) == "number"
                and not isSecretValue(r) and not isSecretValue(g) and not isSecretValue(b)) then
            return r, g, b
        elseif (not ok) then
            TT:NoteSecretRefusal("GetItemQualityColor")
        end
    end
    local colors = _G.ITEM_QUALITY_COLORS
    if (type(colors) == "table") then
        local entry = colors[quality] --[[@as { r: number?, g: number?, b: number? }?]]
        if (type(entry) == "table" and type(entry.r) == "number" and type(entry.g) == "number" and type(entry.b) == "number"
                and not isSecretValue(entry.r) and not isSecretValue(entry.g) and not isSecretValue(entry.b)) then
            return entry.r, entry.g, entry.b
        end
    end
    local fb = TT.ITEM_QUALITY_BORDER_FALLBACK[quality]
    if (fb) then
        return fb[1], fb[2], fb[3]
    end
    return nil
end

---@param self TacoTipTooltipFrame
---@param data table?
local function itemToolTipHook(self, data)
    -- Forever / Camelot: the loot-window tooltip is secret tooltip data that
    -- the client rebuilds every frame (see isForeverLootTooltip). Any addon
    -- line or restyle applied there can drop the client's own secret rows, so
    -- this hook must leave that tooltip byte-identical to what the client
    -- built. Returning before clearTooltipVisuals also keeps the per-frame
    -- work off a tooltip that is rebuilt many times per second.
    if (isForeverLootTooltip(self)) then
        TT.RestoreNativeNineSlice(self)
        return
    end
    if (self and self.IsEmbedded == true) then
        return
    end
    clearTooltipVisuals(self, nil, nil, "item")

    local state = getTooltipState(self)
    state.isFadingOut = nil
    -- Diagnostics for the item path (see /tt diag). Cheap inline counters, the
    -- same shape as TT.ev elsewhere: no allocation beyond the table field, no
    -- client read, nothing that can perturb the render being measured.
    local ev = TT.ev
    ev.itemHook = (ev.itemHook or 0) + 1
    -- Attribution for the render count: which frame is driving the item post-call.
    -- A frame name is a plain string (frames are not secret) and this reads no
    -- tooltip data, so it stays valid on a restricted client too.
    local hookOwner = (type(self.GetOwner) == "function") and self:GetOwner() or nil
    if (type(hookOwner) == "table" and type(hookOwner.GetName) == "function") then
        local okName, hookOwnerName = pcall(hookOwner.GetName, hookOwner)
        if (okName and type(hookOwnerName) == "string") then
            ev.itemHookOwner = hookOwnerName
        elseif (okName) then
            ev.itemHookOwner = "<unnamed frame>"
        end
    else
        ev.itemHookOwner = "<none>"
    end
    local rowsBefore = (type(self.NumLines) == "function") and self:NumLines() or 0
    local payloadReadable
    if (data == nil) then
        ev.itemPayloadMissing = (ev.itemPayloadMissing or 0) + 1
    else
        payloadReadable = TT.tooltipDataReadable(data)
        if (not payloadReadable) then
            -- The client supplied a payload we are not allowed to index (a
            -- secret table). Rows are skipped rather than read; this counter is
            -- the one a user report needs, because it says whether their
            -- tooltip data was secret at that moment.
            ev.itemPayloadUnreadable = (ev.itemPayloadUnreadable or 0) + 1
            TT:NoteSecretRefusal("tooltip-data")
        end
    end
    -- Forever / Camelot: remember that this tooltip is ITEM content. The
    -- OnShow hook runs right after this post-call and must not read the item
    -- tooltip's info (see resolveTooltipItem and onTooltipShow); this marker is
    -- how it knows, without a tooltip-info read of its own.
    if (isForever) then
        state.itemTooltip = true
    end

    local droppedLink = {}
    local itemLink = resolveTooltipItem(self, data, isForever, droppedLink)
    if (itemLink == nil) then
        ev.itemNoLink = (ev.itemNoLink or 0) + 1
    end
    if (itemLink and not isSecretValue(itemLink)) then
        state.currentItemLink = itemLink
    end
    -- Both item features off: skip the IsEquippableItem/GetItemInfo work
    -- entirely instead of fetching data no line will ever display.
    --
    -- Prefer the C_Item namespace over the bare global: the global is created by
    -- Blizzard_DeprecatedItemScript, which early-returns unless the
    -- loadDeprecationFallbacks CVar is set. Calling it unguarded raises on every
    -- item hover when that CVar is off, and safeItemToolTipHook would swallow
    -- the error into geterrorhandler, killing the iLvl/GearScore lines.
    local IsEquippableItem = (_G.C_Item and _G.C_Item.IsEquippableItem) or _G.IsEquippableItem
    local isEquippable = false
    if (itemLink and not isSecretValue(itemLink) and (TacoTipConfig.show_item_level or TacoTipConfig.show_gs_items)
            and type(IsEquippableItem) == "function") then
        local okEq, resEq = pcall(IsEquippableItem, itemLink)
        if (okEq and not isSecretValue(resEq) and resEq == true) then
            isEquippable = true
        elseif (not okEq) then
            -- IsEquippableItem is AllowedWhenUntainted: a refusal here is the
            -- argument being secret, not "not equippable". Count it.
            TT:NoteSecretRefusal("IsEquippableItem")
        end
    end
    local itemQuality = nil ---@type integer?
    local linkIsSecret = false
    if (isEquippable) then
        local getItemInfoFn = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
        local itemInfo = state._pooledItemInfo
        if (type(itemInfo) ~= "table") then
            itemInfo = {}
            state._pooledItemInfo = itemInfo
        else
            for k = 1, 14 do itemInfo[k] = nil end
        end
        if (type(getItemInfoFn) == "function") then
            ---@type boolean, string?, string?, integer?, integer?, integer?, (string|integer)?, (string|integer)?, integer?, string?, (integer|string)?, integer?, integer?, integer?, integer?
            local okInfo, i1, i2, i3, i4, i5, i6, i7, i8, i9, i10, i11, i12, i13, i14 = pcall(getItemInfoFn, itemLink)
            if (okInfo and not isSecretValue(i1)) then
                itemInfo[1], itemInfo[2], itemInfo[3], itemInfo[4], itemInfo[5], itemInfo[6], itemInfo[7],
                itemInfo[8], itemInfo[9], itemInfo[10], itemInfo[11], itemInfo[12], itemInfo[13], itemInfo[14] =
                    i1, i2, i3, i4, i5, i6, i7, i8, i9, i10, i11, i12, i13, i14
            elseif (not okInfo) then
                TT:NoteSecretRefusal("GetItemInfo")
            else
                linkIsSecret = true
            end
        end
        if (type(itemInfo[3]) == "number" and not isSecretValue(itemInfo[3])) then
            itemQuality = itemInfo[3] --[[@as integer]]
        end
        if (not itemInfo[2] or not itemInfo[4]) then
            scheduleItemTooltipRefresh(self, itemLink)
        end
        if (TacoTipConfig.show_item_level) then
            local ilvl = itemInfo[4] --[[@as number?]]
            if (ilvl and not isSecretValue(ilvl) and ilvl > 1) then
                self:AddLine(L["Item Level"] .. " " .. ilvl, 1, 1, 1)
            end
        end
        if (TacoTipConfig.show_gs_items) then
            local gs, _, r, g, b = GearScore:GetItemScoreFromInfo(itemInfo)
            if (gs and not isSecretValue(gs) and gs > 1) then
                self:AddLine("GearScore: " .. gs, r, g, b)
                local inspectIsHunter = false
                if (InspectFrame and InspectFrame:IsShown() and InspectFrame.unit and not isSecretValue(InspectFrame.unit)) then
                    local okCls, _, cls = pcall(UnitClass, InspectFrame.unit)
                    -- cls is the classFilename return; the secrecy test is its own
                    -- step so the comparison is never made on a secret.
                    if (okCls and not isSecretValue(cls)) then
                        if (cls == "HUNTER") then
                            inspectIsHunter = true
                        end
                    end
                end
                if (TacoTipConfig.show_gs_items_hs or IsModifierKeyDown() or playerClass == "HUNTER" or inspectIsHunter) then
                    local hs, _, hsR, hsG, hsB = GearScore:GetItemHunterScore(itemLink, itemInfo)
                    if (hs and not isSecretValue(hs) and gs ~= hs) then
                        self:AddLine((L["HunterScore"] or "HunterScore") .. ": " .. hs, hsR, hsG, hsB)
                    end
                end
            end
        end
    end

    if (TacoTipConfig.tooltip_border_item_quality ~= false and type(itemQuality) ~= "number") then
        local qualityLookupKey = ((type(itemLink) ~= "nil" and not isSecretValue(itemLink)) and itemLink or nil) --[[@as (string|integer)?]]
        if (not qualityLookupKey and data and payloadReadable and type(data.id) == "number" and not isSecretValue(data.id)) then
            qualityLookupKey = data.id --[[@as integer]]
        end
        if (qualityLookupKey ~= nil) then
            local getItemInfoFn = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
            if (type(getItemInfoFn) == "function") then
                ---@type boolean, string?, string?, integer?
                local okQ, _, _, q = pcall(getItemInfoFn, qualityLookupKey)
                if (okQ and type(q) == "number" and not isSecretValue(q)) then
                    itemQuality = q
                elseif (not okQ) then
                    TT:NoteSecretRefusal("GetItemInfo")
                end
            end
            if (type(itemQuality) ~= "number" and _G.C_Item and type(_G.C_Item.GetItemQualityByID) == "function") then
                local okQID, qid = pcall(_G.C_Item.GetItemQualityByID, qualityLookupKey)
                if (okQID and type(qid) == "number" and not isSecretValue(qid)) then
                    itemQuality = qid
                elseif (not okQID) then
                    TT:NoteSecretRefusal("GetItemQualityByID")
                end
            end
            if (type(itemQuality) ~= "number" and type(itemLink) == "string" and not isSecretValue(itemLink)) then
                scheduleItemTooltipRefresh(self, itemLink)
            end
        end
    end

    -- Row-count delta: the client's own lines must survive our hook. Record the
    -- last before/after pair and warn if a hover ends with FEWER lines than it
    -- started with -- that is the signature of the reported "client rows went
    -- missing" class, and it must never be silent.
    local rowsAfter = (type(self.NumLines) == "function") and self:NumLines() or 0
    ev.itemRowsLastBefore = rowsBefore
    ev.itemRowsLastAfter = rowsAfter
    if (rowsAfter < rowsBefore) then
        ev.itemRowsRemoved = (ev.itemRowsRemoved or 0) + 1
        TT:RecordWarning("tooltip", string.format(
            "item hook ended with fewer client rows (before=%d after=%d)", rowsBefore, rowsAfter))
    end
    -- Last item hover fingerprint: one report line that says what the last item
    -- tooltip actually was, so a user report does not depend on memory.
    local lastItemID
    if (type(itemLink) == "string" and not isSecretValue(itemLink)) then
        lastItemID = tonumber(string.match(itemLink, "item:(%d+)"))
    end
    local lastItemRec = ev.lastItem --[[@as table?]]
    if (type(lastItemRec) ~= "table") then
        lastItemRec = {}
        ev.lastItem = lastItemRec
    end
    ---@cast lastItemRec table
    lastItemRec.id = lastItemID
    lastItemRec.rowsAdded = rowsAfter - rowsBefore
    lastItemRec.payload = (data == nil) and "none" or (payloadReadable and "readable" or "unreadable")
    lastItemRec.linkSecret = linkIsSecret or droppedLink.secret == true
        or (itemLink ~= nil and isSecretValue(itemLink))
    lastItemRec.restrictions = TT:RestrictionSnapshot()
    lastItemRec.at = (type(GetTime) == "function") and GetTime() or 0

    -- Apply cosmetic appearance (font, backdrop texture, border texture) to
    -- item tooltips so user-selected visual style carries through.  Skip
    -- unit-specific effects (class color, portrait, bar texture)
    -- since there is no player unit on an item tooltip.
    applyTooltipFonts(self)
    applyTooltipBackdrop(self)
    -- The width cap belongs here too. It had exactly one call site, inside
    -- onTooltipSetUnit, so the item path applied the font, the backdrop and the
    -- border overlay but not the cap -- and the item tooltip is the one that
    -- reliably carries a line long enough to need it. Called after the lines
    -- above are in place, because the cap walks the pooled lines by index and
    -- the iLvl / GearScore / HunterScore lines were added above.
    applyTooltipMaxWidth(self)
    TT.ApplyTooltipBackgroundColor(self,
        TacoTipConfig.tooltip_background_color_r or 0,
        TacoTipConfig.tooltip_background_color_g or 0,
        TacoTipConfig.tooltip_background_color_b or 0,
        TacoTipConfig.tooltip_background_alpha or 0.85
    )
    ---@type number?
    local borderR = TacoTipConfig.tooltip_border_color_r or 1
    ---@type number?
    local borderG = TacoTipConfig.tooltip_border_color_g or 1
    ---@type number?
    local borderB = TacoTipConfig.tooltip_border_color_b or 1
    if (TacoTipConfig.tooltip_border_item_quality ~= false and itemQuality ~= nil) then
        local qr, qg, qb = TT:GetItemQualityBorderColor(itemQuality)
        if (qr) then
            borderR, borderG, borderB = qr, qg, qb
            local cTbl = state._itemBorderColorTable
            if (type(cTbl) ~= "table") then
                cTbl = {}
                state._itemBorderColorTable = cTbl
            end
            cTbl.r, cTbl.g, cTbl.b = qr, qg or 1, qb or 1
            state.itemBorderColor = cTbl
        else
            state.itemBorderColor = nil
        end
    else
        state.itemBorderColor = nil
    end
    applyTooltipBorderOverlay(self, nil, borderR or 1, borderG or 1, borderB or 1)
    if (isForever) then
        state.itemStyledForShow = true
    end
end

---@param self GameTooltip
---@param ... TacoTipValue?
---@return boolean, TacoTipValue?
local function safeItemToolTipHook(self, ...)
    return safeCall(itemToolTipHook, self, ...)
end

---@param tooltip GameTooltip?
---@param itemLink string?
scheduleItemTooltipRefresh = function(tooltip, itemLink)
    if (not tooltip or not itemLink or isSecretValue(itemLink) or not Item or not Item.CreateFromItemLink) then
        return
    end

    local itemOk, item = pcall(Item.CreateFromItemLink, Item, itemLink)
    if (not itemOk or not item or not item.IsItemDataCached or not item.ContinueWithCancelOnItemLoad) then
        -- No C_Item object API on this client: fall back to a plain data
        -- request without a completion callback (cue is re-rendered by the
        -- caller's next natural refresh instead).
        -- RequestLoadItemDataByID only exists as C_Item.RequestLoadItemDataByID
        -- on all five clients -- there is no bare global (verified against
        -- Blizzard_ObjectAPI on classic_era/anniversary/titanforge/forever/live).
        -- The file-scope local at the top of this file already resolves the
        -- namespaced form; reading a bare global here made this branch no-op.
        local itemID = nil ---@type integer?
        local getInst = (_G.C_Item and _G.C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
        if (type(getInst) == "function") then
            local okInst, instId = pcall(getInst, itemLink)
            if (okInst and not isSecretValue(instId) and type(instId) == "number") then
                itemID = instId
            end
        end
        if (RequestLoadItemDataByID and itemID and not isSecretValue(itemID)) then
            pcall(RequestLoadItemDataByID, itemID)
        end
        return
    end

    local cachedOk, isCached = pcall(item.IsItemDataCached, item)
    if (not cachedOk or isSecretValue(isCached) or isCached == true) then
        return
    end

    local state = getTooltipState(tooltip)
    local generation = state.generation
    local cancel
    local callback = function()
        if (state.itemLoadCancel == cancel) then
            state.itemLoadCancel = nil
        end
        -- Only repaint if this exact tooltip still shows this exact item
        -- (generation bump on clear/hide invalidates stale callbacks).
        if (state.generation ~= generation or state.currentItemLink ~= itemLink
                or not tooltip:IsShown()) then
            return
        end
        if (not TT.canSafelyRefreshTooltip(tooltip, "item")) then
            return
        end
        if (tooltip.UpdateTooltip) then
            pcall(tooltip.UpdateTooltip, tooltip)
        elseif (type(tooltip.RefreshData) == "function") then
            pcall(tooltip.RefreshData, tooltip)
        end
    end
    -- Prefer the cancelable form. ItemMixin provides it on all five clients
    -- (Blizzard_ObjectAPI/.../Item.lua), but fall back to the fire-and-forget
    -- ContinueOnItemLoad rather than dropping the repaint entirely if some
    -- object only implements the non-cancelable variant.
    if (item.ContinueWithCancelOnItemLoad) then
        local callbackOk, canceler = pcall(item.ContinueWithCancelOnItemLoad, item, callback)
        if (callbackOk and type(canceler) == "function") then
            cancel = canceler
            state.itemLoadCancel = cancel
        end
    elseif (item.ContinueOnItemLoad) then
        pcall(item.ContinueOnItemLoad, item, callback)
    end
end

-- Same dual registration as the unit hook above; see dataPipelineActive for why
-- the presence of TooltipDataProcessor proves nothing on TBC/Titanforge.
if (dataPipelineActive(GameTooltip)) then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, safeItemToolTipHook)
    if (TooltipDataProcessor.AllTypes ~= nil) then
        ---@param self GameTooltip
        ---@param data table?
        TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes, function(self, data)
            safeCall(function()
                if (self == GameTooltip and not isForeverLootTooltip(self)
                        and type(data) == "table" and TT.tooltipDataReadable(data)
                        and not isSecretValue(data.type)
                        and data.type ~= Enum.TooltipDataType.Unit and data.type ~= Enum.TooltipDataType.Item) then
                    if (TacoTipPowerBar and TacoTipPowerBar.IsShown and TacoTipPowerBar:IsShown()) then
                        TacoTipPowerBar:Hide()
                        stopPowerBarTicker()
                        clearPowerBarPadding(self)
                    end
                    if (TT.IsWorldMapPinTooltip and TT.IsWorldMapPinTooltip(self)
                            and TT.CanStyleWorldMapTooltip and not TT.CanStyleWorldMapTooltip()) then
                        return
                    end
                    applyTooltipFonts(self)
                end
            end)
        end)
    end
    TT.HookedTooltipScripts.Item = "postcall"
end
TT.HookedTooltipScripts.Item = TT.HookedTooltipScripts.Item
    or hookTooltipScripts("OnTooltipSetItem", safeItemToolTipHook, {
        { GameTooltip,                   "GameTooltip" },
        { ShoppingTooltip1,              "ShoppingTooltip1" },
        { ShoppingTooltip2,              "ShoppingTooltip2" },
        { ItemRefTooltip,                "ItemRefTooltip" },
        { _G["ItemRefShoppingTooltip1"], "ItemRefShoppingTooltip1" },
        { _G["ItemRefShoppingTooltip2"], "ItemRefShoppingTooltip2" },
    })

-- Re-apply the class-tinted border whenever the tooltip shows, in case a
-- re-show skipped OnTooltipSetUnit (e.g. anchor re-fire with cached text)
-- and left SetBackdrop's default 0.5/0.5/0.5 gray border in place. Deferred
-- to the next frame so it runs AFTER Blizzard finishes its own internal
-- OnShow/backdrop setup - otherwise Blizzard's subsequent SetBackdrop on
-- the same frame resets the border back to default gray.
stage("item-hooks")

-- Blizzard's UnitFrame_UpdateTooltip appends a blank spacer (" ") followed by
-- the localized UNIT_POPUP_RIGHT_CLICK hint ("<Right Click for Frame Settings>")
-- AFTER SetUnit returns; SetUnit's own Show() fires OnShow before those lines
-- exist, and the trailing Show() updates height on an already-shown frame.
-- Clear and hide both the instruction line and its preceding blank spacer line,
-- then refit GameTooltip:Show() so hovering a unitframe never leaves blank
-- rows stretching the bottom of the tooltip in any style.
local function blankUnitFrameInstruction(tooltip)
    if (not (isForever or isRetail)) then
        return
    end
    tooltip = tooltip or GameTooltip
    local instruction = _G.UNIT_POPUP_RIGHT_CLICK
    if (not tooltip or not tooltip.NumLines or type(instruction) ~= "string"
            or instruction == "") then
        return
    end
    local numLines = tooltip:NumLines()
    for i = numLines, math.max(1, numLines - 2), -1 do
        local line = getTooltipLeftLine(tooltip, i) --[[@as TacoTipLineFontString?]]
        if (line and line.GetText) then
            local text = line:GetText()
            if (text and not isSecretValue(text) and text == instruction) then
                if (line.SetText) then
                    line:SetText()
                end
                if (line.Hide) then
                    line:Hide()
                end
                if (i > 1) then
                    local prev = getTooltipLeftLine(tooltip, i - 1)
                    if (prev and prev.GetText) then
                        local prevText = prev:GetText()
                        if (type(prevText) == "string" and not isSecretValue(prevText)
                                and string.match(prevText, "^%s*$")) then
                            if (prev.SetText) then
                                prev:SetText()
                            end
                            if (prev.Hide) then
                                prev:Hide()
                            end
                        end
                    end
                end
                local state = getTooltipState(tooltip)
                if (state and state.wideBottomPadding and state.wideBottomPadding > 0) then
                    TT:ApplyTooltipBottomPadding(tooltip, state.wideBottomPadding)
                end
                if (tooltip.IsShown and tooltip:IsShown()
                        and type(tooltip.Show) == "function" and not state.inTooltipRefreshShow) then
                    state.inTooltipRefreshShow = true
                    pcall(tooltip.Show, tooltip)
                    state.inTooltipRefreshShow = nil
                    TT.ApplyWideContinuationAnchor(tooltip)
                end
                return
            end
        end
    end
end

---@param tooltip GameTooltip
local function onTooltipShow(tooltip)
    ---@cast tooltip TacoTipTooltipFrame
    local scale = (TacoTipConfig and TacoTipConfig.tooltip_scale) or 1
    applyFrameScale(tooltip, scale)
    TT:ApplyTooltipStrata(tooltip)

    local state = getTooltipState(tooltip)
    state.isFadingOut = nil
    if (tooltip == GameTooltip and TacoTipConfig and TacoTipConfig.anchor_mouse
            and TacoTipMouseAnchor and TT.UpdateMouseAnchorPosition) then
        TT.UpdateMouseAnchorPosition(false)
    end
    -- Forever: the item post-call marked this tooltip as item content. Its
    -- tooltip info is the client's payload, which may carry secret line data in
    -- instances; reading it from this tainted hook is exactly what Blizzard
    -- guards (GameTooltip.lua:994-1003). Use the link the post-call already
    -- stored and skip the reads below.
    local itemTooltip = isForever and state.itemTooltip == true
    -- Forever: itemToolTipHook just ran before Blizzard's Show(), already cleared
    -- unit visuals, applied fonts, and set the item quality border. Skip the
    -- redundant clearTooltipVisuals and second font scan on that Show(), while
    -- preserving the item quality border check for OnShow handlers.
    if (itemTooltip and state.itemStyledForShow) then
        state.itemStyledForShow = nil
        state.itemTooltip = nil
        local savedItemBorderColor = state.itemBorderColor
        if (not isForeverLootTooltip(tooltip) and savedItemBorderColor
                and TacoTipConfig.tooltip_border_item_quality ~= false) then
            applyTooltipBorderOverlay(tooltip, nil, savedItemBorderColor.r, savedItemBorderColor.g,
                savedItemBorderColor.b)
        end
        return
    end
    local shownItemLink
    -- The loot-window tooltip is deliberately not read here: reading its
    -- tooltip info from this tainted OnShow hook is the read Blizzard guards
    -- with securecallfunction (GameTooltip.lua:994-1003), and the tooltip is
    -- left untouched on Forever anyway (see isForeverLootTooltip).
    if (itemTooltip) then
        shownItemLink = state.currentItemLink
    elseif (not isForeverLootTooltip(tooltip) and tooltip and tooltip.GetItem) then
        local itemOk, _, itemLink = pcall(tooltip.GetItem, tooltip)
        shownItemLink = itemLink
        if (not itemOk) then
            shownItemLink = nil
        end
    end
    -- If the same item re-shows (shopping tooltip compare), keep its pending
    -- item-load registration alive instead of tearing it down and re-requesting.
    local safeShownItemLink = (type(shownItemLink) ~= "nil" and not isSecretValue(shownItemLink)) and shownItemLink or
        nil
    local preservePendingItem = safeShownItemLink ~= nil and state.currentItemLink == safeShownItemLink
    local savedItemBorderColor = state.itemBorderColor
    -- Forever loot-window tooltip: do not read its tooltip data at all. Both
    -- resolveTooltipUnit (GetDisplayedUnit -> GetPrimaryTooltipData) and
    -- GetItem are tooltip-info reads from this tainted hook, which is exactly
    -- what Blizzard guards in SetWorldCursor (GameTooltip.lua:994-1003). The
    -- client owns that tooltip's secret lines; the addon only clears the
    -- previous hover's visual state below.
    local lootTooltip = isForeverLootTooltip(tooltip)
    local isUnit = false
    local unit
    if (not lootTooltip and not itemTooltip) then
        if (tooltip and TT.safeIsUnitTooltip(tooltip)) then
            isUnit = true
        end
        unit = resolveTooltipUnit(tooltip)
        if (unit and safeUnitExists(unit)) then
            isUnit = true
        end
    end

    if (not isUnit) then
        -- F1: When the tooltip shows for non-unit content (items, spells, UI
        -- elements, Who/Guild/Social lists, options hover-help), the portrait
        -- from a previous unit display must be cleared. OnTooltipCleared may
        -- not have fired on this transition path (e.g. ClearLines + Show).
        clearTooltipVisuals(tooltip, preservePendingItem, nil, "show-no-class-cache", true)
        if (lootTooltip) then
            TT.RestoreNativeNineSlice(tooltip)
        elseif (tooltip) then
            local allowStyle = true
            if (TT.IsWorldMapPinTooltip and TT.IsWorldMapPinTooltip(tooltip)) then
                allowStyle = (TT.CanStyleWorldMapTooltip and TT.CanStyleWorldMapTooltip()) or false
            end
            if (allowStyle) then
                if (applyTooltipBackdrop(tooltip)) then
                    resetTooltipBorderToDefault(tooltip)
                end
                local fontChanged = applyTooltipFonts(tooltip)
                if (fontChanged and tooltip.IsShown and tooltip:IsShown()
                        and type(tooltip.Show) == "function" and not state.inTooltipRefreshShow) then
                    state.inTooltipRefreshShow = true
                    pcall(tooltip.Show, tooltip)
                    state.inTooltipRefreshShow = nil
                end
            end
        end
        if (not lootTooltip and (itemTooltip or preservePendingItem or safeShownItemLink ~= nil)
                and savedItemBorderColor and TacoTipConfig.tooltip_border_item_quality ~= false) then
            state.itemBorderColor = savedItemBorderColor
            applyTooltipBorderOverlay(tooltip, nil, savedItemBorderColor.r, savedItemBorderColor.g,
                savedItemBorderColor.b)
        end
        return
    end

    if (not tooltip) then
        return
    end
    if (TT:ShouldHideInCombat()) then
        clearTooltipVisuals(tooltip)
        if (type(tooltip.Hide) == "function") then
            tooltip:Hide()
        end
        return
    end

    local skipUnitFonts = isForever and state.unitFontsAppliedForShow == true
        and unit ~= nil and (not TT.IsWorldMapPinTooltip or not TT.IsWorldMapPinTooltip(tooltip))
    state.unitFontsAppliedForShow = nil
    if (not lootTooltip and not skipUnitFonts) then
        if (not TT.IsWorldMapPinTooltip or not TT.IsWorldMapPinTooltip(tooltip)
                or (TT.CanStyleWorldMapTooltip and TT.CanStyleWorldMapTooltip())) then
            applyTooltipFonts(tooltip)
        end
    end

    if (state) then
        local itemShown = tooltip.ItemTooltip and tooltip.ItemTooltip.IsShown and tooltip.ItemTooltip:IsShown()
        local bottomShown = (tooltip.BottomFontString and tooltip.BottomFontString.IsShown and
            tooltip.BottomFontString:IsShown()) --[[@as boolean?]]
        if (not itemShown and not bottomShown) then
            if (state.wideBottomPadding and state.wideBottomPadding > 0) then
                TT:ApplyTooltipBottomPadding(tooltip, state.wideBottomPadding)
            end
            if (state.wideAnchorLeft and state.wideAnchorTarget) then
                TT.ApplyWideContinuationAnchor(tooltip)
            end
        end
    end

    -- Modern clients: the unit post-call runs before Show(), so the portrait
    -- side was decided on a frame whose GetRight() was still 0. OnShow is laid
    -- out and still precedes presentation, so recompute here once per show --
    -- no visible edge flip on the following 0.2s tick.
    if ((isForever or isRetail) and TacoTipConfig.tooltip_portrait) then
        -- Anchor the portrait the config actually renders. A session that
        -- toggled 3D off still has the (hidden) model frame on the tooltip, so
        -- `3D or texture` would anchor the wrong region.
        local portrait
        if (TacoTipConfig.tooltip_portrait_3d) then
            portrait = tooltip.TacoTipPortrait3D
        end
        if (not portrait) then
            portrait = tooltip.TacoTipPortrait or tooltip.TacoTipPortrait3D
        end
        if (portrait) then
            anchorTooltipPortrait(tooltip, portrait, true)
            if (TacoTipConfig.tooltip_portrait_3d and portrait == tooltip.TacoTipPortrait3D
                    and portrait._tacoTipPendingSetUnit and unit and portrait.SetUnit) then
                local restricted = state and state.restrictedUnit
                local modelIdentity
                local hidePortrait
                if (restricted) then
                    modelIdentity = TT.safeUnitGUID(unit) or TT.restrictedUnitNameKey(unit)
                end
                if (restricted and not modelIdentity) then
                    hidePortrait = true
                    if (type(portrait.ClearModel) == "function") then
                        pcall(portrait.ClearModel, portrait)
                    end
                    portrait.tacoTipModelKey = nil
                    portrait.tacoTipSetRetries = nil
                    portrait._tacoTipFailedKey = nil
                    portrait._tacoTipPendingSetUnit = nil
                    TT.ev.portraitNoIdentity = (TT.ev.portraitNoIdentity or 0) + 1
                else
                    hidePortrait = applyPortrait3DUnit(tooltip, portrait --[[@as TacoTipPortraitModel]], unit, "onshow", modelIdentity)
                end
                if (hidePortrait) then
                    if (portrait.Hide) then
                        portrait:Hide()
                    end
                else
                    local zoom = TacoTipConfig.tooltip_portrait_zoom or 0.7
                    if (portrait._tacoTipZoom ~= zoom) then
                        pcall(portrait.SetPortraitZoom, portrait, zoom)
                        portrait._tacoTipZoom = zoom
                    end
                    if (portrait.SetAlpha) then
                        local okA, curA = true, nil
                        if (portrait.GetAlpha) then
                            okA, curA = pcall(portrait.GetAlpha, portrait)
                        end
                        if (not okA or isSecretValue(curA) or curA ~= 1) then
                            portrait:SetAlpha(1)
                        end
                    end
                    if ((not portrait.IsShown or not portrait:IsShown()) and portrait.Show) then
                        portrait:Show()
                    end
                end
            end
        end
    end

    if (not TacoTipConfig.tooltip_border_use_class and not TacoTipConfig.color_class) then
        return
    end

    -- Only apply class-tinted borders when the tooltip actually shows a
    -- player unit.
    if (not unit or not safeUnitIsPlayer(unit)) then
        return
    end

    cancelTooltipTimer(tooltip, "classBorderDeferTimer")
    local deferralGen = state.generation
    -- Always use a cancellable C_Timer.NewTimer handle so the follow-up
    -- can be cancelled by cancelDeferredAppearance() on tooltip clear /
    -- show. An uncancellable C_Timer.After here could fire on a later
    -- non-unit tooltip (bleed-through) or on a stale unit after rapid
    -- hover churn.
    local timer
    if (type(NewTimer) == "function") then
        timer = NewTimer(0, function()
            if (state.classBorderDeferTimer == timer) then
                state.classBorderDeferTimer = nil
            end
            safeCall(function()
                if (state.generation ~= deferralGen) then
                    return
                end
                if (not tooltip or not tooltip:IsShown()) then
                    return
                end
                local refreshed = tooltip.TacoTipPlayerClassColor
                if (not refreshed) then
                    return
                end
                if (not TacoTipConfig.tooltip_border_use_class and not TacoTipConfig.color_class) then
                    return
                end
                applyTooltipBorderOverlay(tooltip, nil, refreshed.r, refreshed.g, refreshed.b)
            end)
        end)
        state.classBorderDeferTimer = timer
    end
end

-- Every 0.2s refresh goes through UnitFrame_UpdateTooltip AFTER the addon's
-- post-call, so the OnShow blank above cannot see the re-added line on an
-- already-shown frame. Guarded: the global is present on all five clients, but
-- a missing one must not abort the rest of main.lua at file scope.
stage("tooltip-hooks")
if ((isForever or isRetail) and type(_G.UnitFrame_UpdateTooltip) == "function"
        and type(hooksecurefunc) == "function") then
    hooksecurefunc("UnitFrame_UpdateTooltip", function()
        blankUnitFrameInstruction(GameTooltip)
    end)
end

---@param tooltipFrame GameTooltip
local function registerTooltipVisualClearing(tooltipFrame)
    if (not tooltipFrame or type(tooltipFrame) ~= "table" or not tooltipFrame.HasScript) then
        return
    end
    if (tooltipFrame:HasScript("OnTooltipCleared")) then
        ---@param tFrame GameTooltip
        tooltipFrame:HookScript("OnTooltipCleared", function(tFrame)
            if (isUnitFramePeriodicUpdate(tFrame)) then
                if (tFrame == GameTooltip) then
                    TT.ev.portraitOnClearSkipped = (TT.ev.portraitOnClearSkipped or 0) + 1
                end
                return
            end
            cancelDelayedTooltip(tFrame)
            return safeCall(clearTooltipVisuals, tFrame, nil, nil, "cleared", true)
        end)
    end
    if (tooltipFrame:HasScript("OnShow")) then
        ---@param tFrame GameTooltip
        ---@param ... any
        tooltipFrame:HookScript("OnShow", function(tFrame, ...)
            return safeCall(onTooltipShow, tFrame, ...)
        end)
    end
    if (tooltipFrame:HasScript("OnHide")) then
        ---@param tFrame GameTooltip
        tooltipFrame:HookScript("OnHide", function(tFrame)
            -- Only suppress OnHide as a periodic unit-frame update race if the
            -- tooltip is actually still shown (a stale FadeOut finishing after
            -- a quick re-hover); a genuinely hidden tooltip must always reset.
            if (tFrame.IsShown and tFrame:IsShown() and isUnitFramePeriodicUpdate(tFrame)) then
                if (tFrame == GameTooltip) then
                    TT.ev.portraitOnHideSkipped = (TT.ev.portraitOnHideSkipped or 0) + 1
                end
                return
            end
            if (tFrame == GameTooltip) then
                TT.ev.portraitOnHideRan = (TT.ev.portraitOnHideRan or 0) + 1
            end
            cancelDelayedTooltip(tFrame)
            -- Same reasoning as OnTooltipCleared: a hide is not proof the
            -- character changed, and the model is already hidden.
            return safeCall(clearTooltipVisuals, tFrame, nil, nil, "hide", true)
        end)
    end
end

-- pairs, not ipairs: this table contains guaranteed nils (WorldMapTooltip,
-- WorldMapCompareTooltip1/2 and SmallTextTooltip do not exist on Retail 12.1,
-- and WorldMapTooltip does not exist on some other clients). ipairs stops at the
-- first hole, so every frame after the first nil silently loses its
-- OnTooltipCleared/OnShow/OnHide hooks and therefore its clearTooltipVisuals
-- call -- which is exactly the class-border / portrait / power-bar bleed-through
-- that clearTooltipVisuals exists to prevent.
stage("visual-clearing")

for _, ttFrame in pairs({
    GameTooltip,
    ShoppingTooltip1,
    ShoppingTooltip2,
    ItemRefTooltip,
    _G["ItemRefShoppingTooltip1"],
    _G["ItemRefShoppingTooltip2"],
    _G["WorldMapTooltip"],
    _G["WorldMapCompareTooltip1"],
    _G["WorldMapCompareTooltip2"],
    _G["SmallTextTooltip"]
}) do
    registerTooltipVisualClearing(ttFrame)
end

if (GameTooltip and type(GameTooltip.FadeOut) == "function" and type(hooksecurefunc) == "function") then
    ---@param tooltipFrame GameTooltip?
    pcall(hooksecurefunc, GameTooltip, "FadeOut", function(tooltipFrame)
        if (tooltipFrame) then
            getTooltipState(tooltipFrame).isFadingOut = true
            cancelDelayedTooltip(tooltipFrame)
            if (tooltipFrame == GameTooltip) then
                TT.cancelPendingUnitRefresh(true)
            end
        end
    end)
end

if (GameTooltip and type(GameTooltip.Show) == "function" and type(hooksecurefunc) == "function") then
    ---@param tooltipFrame GameTooltip?
    pcall(hooksecurefunc, GameTooltip, "Show", function(tooltipFrame)
        if (tooltipFrame and not isForeverLootTooltip(tooltipFrame)) then
            local state = getTooltipState(tooltipFrame)
            if (state.wideAnchorLeft and state.wideAnchorTarget) then
                TT.ApplyWideContinuationAnchor(tooltipFrame)
            end
        end
    end)
end

-- Ensure all visuals are cleared when the tooltip shows non-unit content
-- like spells/buffs or custom non-unit lines. No varargs: a forwarded
-- second arg would land in clearTooltipVisuals' preservePendingItem
-- parameter and skip the generation bump / item-load teardown on clear.
--
-- Guarded for the same reason as the unit and item hooks: Retail's tooltip
-- template no longer declares OnTooltipSetSpell, so an unguarded hook here
-- aborts the rest of main.lua at file scope.
---@param tooltip GameTooltip
---@return boolean, TacoTipValue?
hookTooltipScripts("OnTooltipSetSpell", function(tooltip)
    safeCall(clearTooltipVisuals, tooltip)
    return safeCall(applyTooltipFonts, tooltip)
end, { { GameTooltip, "GameTooltip" } })

do
    local FRIENDS_TOOLTIP_LINE_NAMES = {
        "FriendsTooltipHeader",
        "FriendsTooltipNoteText",
        "FriendsTooltipBroadcastText",
        "FriendsTooltipLastOnline",
        "FriendsTooltipOtherGameAccounts",
        "FriendsTooltipGameAccountMany",
        "FriendsTooltipGameAccount1Name",
        "FriendsTooltipGameAccount1Info",
        "FriendsTooltipGameAccount2Name",
        "FriendsTooltipGameAccount2Info",
        "FriendsTooltipGameAccount3Name",
        "FriendsTooltipGameAccount3Info",
        "FriendsTooltipGameAccount4Name",
        "FriendsTooltipGameAccount4Info",
        "FriendsTooltipGameAccount5Name",
        "FriendsTooltipGameAccount5Info",
    }

    ---@param line (FontString|Region)?
    ---@param explicitText string?
    ---@return boolean
    local function applyFriendsTooltipLineFont(line, explicitText)
        if (not line or type(line) ~= "table" or type(line.SetFont) ~= "function") then
            return false
        end
        ---@cast line TacoTipLineFontString
        if (not line._tacoTipOrigFont and type(line.GetFont) == "function") then
            local okOrig, origFont, origSize, origFlags = pcall(line.GetFont, line)
            if (okOrig and type(origFont) == "string" and not isSecretValue(origFont) and origFont ~= "") then
                line._tacoTipOrigFont = origFont
                line._tacoTipOrigSize = (type(origSize) == "number" and not isSecretValue(origSize)) and origSize or 12
                line._tacoTipOrigFlags = (type(origFlags) == "string" and not isSecretValue(origFlags)) and origFlags or
                    nil
            end
        end
        local text = explicitText
        if (type(text) ~= "string" and type(line.GetText) == "function") then
            local okText, lineText = pcall(line.GetText, line)
            text = okText and lineText or nil
        end
        if (type(text) ~= "string" or isSecretValue(text)) then
            return false
        end
        local mask = (TT.DetectScripts and TT.DetectScripts(text)) or 0
        local baseFont = line._tacoTipOrigFont or "Fonts\\FRIZQT__.TTF"
        local wantFont = (mask ~= 0 and TT.PickScriptFont) and TT.PickScriptFont(baseFont, mask) or baseFont
        local wantSize = line._tacoTipOrigSize or 12
        local fallback = ((mask ~= 0 and TT.PickScriptFont) and TT.PickScriptFont("Fonts\\FRIZQT__.TTF", mask) or nil) --[[@as string?]]
        return TT.ApplyFontIfNeeded(line, wantFont, wantSize, line._tacoTipOrigFlags, "applyFriendsTooltipFonts",
            fallback)
    end

    ---@param tooltip Frame?
    ---@return boolean
    local function applyFriendsTooltipFonts(tooltip)
        local changed = false
        for _, name in ipairs(FRIENDS_TOOLTIP_LINE_NAMES) do
            local region = rawget(_G, name) --[[@as Region?]]
            if (region and applyFriendsTooltipLineFont(region)) then
                changed = true
            end
        end
        if (type(tooltip) == "table" and type(tooltip.GetRegions) == "function") then
            local okRegions, regions = pcall(function() return { tooltip:GetRegions() } end)
            if (okRegions and type(regions) == "table") then
                for _, region in ipairs(regions --[[@as Region[] ]]) do
                    local fontRegion = region --[[@as FontString]]
                    if (type(fontRegion) == "table" and type(fontRegion.GetText) == "function"
                            and type(fontRegion.SetFont) == "function") then
                        if (applyFriendsTooltipLineFont(fontRegion)) then
                            changed = true
                        end
                    end
                end
            end
        end
        return changed
    end

    local friendsTooltipHooked = false
    local friendsSetLineHooked = false
    local function initFriendsTooltipHooks()
        local friendsTT = rawget(_G, "FriendsTooltip") --[[@as GameTooltip?]]
        if (not friendsTooltipHooked and type(friendsTT) == "table"
                and type(friendsTT.HasScript) == "function" and friendsTT:HasScript("OnShow")
                and type(friendsTT.HookScript) == "function") then
            friendsTT:HookScript("OnShow", ---@param f Frame
                function(f)
                return safeCall(applyFriendsTooltipFonts, f)
            end)
            friendsTooltipHooked = true
        end
        if (not friendsSetLineHooked and type(rawget(_G, "FriendsFrameTooltip_SetLine")) == "function"
                and type(hooksecurefunc) == "function") then
            hooksecurefunc("FriendsFrameTooltip_SetLine", function(...)
                local line = (select(1, ...)) --[[@as TacoTipLineFontString?]]
                local text = (select(3, ...)) --[[@as string?]]
                return safeCall(applyFriendsTooltipLineFont, line, text)
            end)
            friendsSetLineHooked = true
        end
    end

    TT.ApplyFriendsTooltipLineFont = applyFriendsTooltipLineFont
    TT.ApplyFriendsTooltipFonts = applyFriendsTooltipFonts
    TT.InitFriendsTooltipHooks = initFriendsTooltipHooks
    initFriendsTooltipHooks()
end

do
    ---@param tooltip table?
    ---@return boolean
    local function isWorldMapPinTooltip(tooltip)
        if (not tooltip or type(tooltip.GetOwner) ~= "function") then
            return false
        end
        local okOwn, owner = pcall(tooltip.GetOwner, tooltip)
        if (not okOwn or type(owner) ~= "table" or isSecretValue(owner)) then
            return false
        end
        if (type(owner.GetCurrentMouseOverUnits) == "function"
                or type(owner.UpdateUnitTooltips) == "function") then
            return true
        end
        local worldMap = rawget(_G, "WorldMapFrame") --[[@as Frame?]]
        if (worldMap and owner == worldMap) then
            return true
        end
        if (type(owner.GetParent) == "function") then
            local okP, parent = pcall(owner.GetParent, owner)
            if (okP and type(parent) == "table" and not isSecretValue(parent)) then
                if (worldMap and (parent == worldMap or parent == worldMap.ScrollContainer)) then
                    return true
                end
                if (type(parent.GetMap) == "function") then
                    return true
                end
            end
        end
        return false
    end

    -- World Map player pins cannot safely touch tooltip text during combat,
    -- encounters, or instances (NameUtil formats secret unit names there).
    local WORLDMAP_RESTRICTION_KEYS = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map" }

    ---@return boolean
    local function canStyleWorldMapTooltip()
        if (type(InCombatLockdown) == "function" and InCombatLockdown()) then
            return false
        end
        local isInInstFn = rawget(_G, "IsInInstance") --[[@as function?]]
        if (type(isInInstFn) == "function") then
            local okInst, inInst = pcall(isInInstFn)
            if (okInst and inInst) then
                return false
            end
        end
        local ci = rawget(_G, "C_InstanceEncounter") --[[@as table?]]
        if (type(ci) == "table" and type(ci.IsEncounterInProgress) == "function") then
            local okEnc, inEnc = pcall(ci.IsEncounterInProgress)
            if (okEnc and inEnc) then
                return false
            end
        end
        local ra = rawget(_G, "C_RestrictedActions") --[[@as table?]]
        local rEnum = (rawget(_G, "Enum") and rawget(_G, "Enum").AddOnRestrictionType) --[[@as table<string, integer>?]]
        if (type(ra) == "table" and type(ra.IsAddOnRestrictionActive) == "function"
                and type(rEnum) == "table") then
            for i = 1, #WORLDMAP_RESTRICTION_KEYS do
                local val = rEnum[WORLDMAP_RESTRICTION_KEYS[i]] --[[@as integer?]]
                if (val ~= nil) then
                    local okR, active = pcall(ra.IsAddOnRestrictionActive, val)
                    if (not okR or isSecretValue(active) or active == true) then
                        return false
                    end
                end
            end
        end
        return true
    end

    local worldMapPinHooked = false
    local function initWorldMapTooltipHooks()
        local mixin = rawget(_G, "UnitPositionFrameMixin") --[[@as table?]]
        if (not worldMapPinHooked and type(mixin) == "table"
                and type(mixin.UpdateUnitTooltips) == "function"
                and type(hooksecurefunc) == "function") then
            hooksecurefunc(mixin, "UpdateUnitTooltips", function(...)
                safeCall(function(...)
                    local tooltipFrame = select(2, ...) --[[@as GameTooltip?]]
                    if (not tooltipFrame or not canStyleWorldMapTooltip()) then
                        return
                    end
                    local changed = applyTooltipFonts(tooltipFrame)
                    if (changed and tooltipFrame.IsShown and tooltipFrame:IsShown()
                            and type(tooltipFrame.Show) == "function") then
                        local state = getTooltipState(tooltipFrame)
                        if (not state.inTooltipRefreshShow) then
                            state.inTooltipRefreshShow = true
                            pcall(tooltipFrame.Show, tooltipFrame)
                            state.inTooltipRefreshShow = nil
                        end
                    end
                end, ...)
            end)
            worldMapPinHooked = true
        end
    end

    TT.IsWorldMapPinTooltip = isWorldMapPinTooltip
    TT.CanStyleWorldMapTooltip = canStyleWorldMapTooltip
    TT.InitWorldMapTooltipHooks = initWorldMapTooltipHooks
    initWorldMapTooltipHooks()
end


local function CreateMouseAnchor()
    TacoTipMouseAnchor = CreateFrame("Frame", nil, UIParent)
    TacoTipMouseAnchor:EnableMouse(false)
    TacoTipMouseAnchor:SetMovable(true)
    TacoTipMouseAnchor:SetUserPlaced(false)
    TacoTipMouseAnchor:SetClampedToScreen(true)
    TacoTipMouseAnchor:SetSize(1, 1)
    TacoTipMouseAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 0, 0)
    local lastCX, lastCY, lastScale
    ---@param force boolean?
    TT.UpdateMouseAnchorPosition = function(force)
        if (not TacoTipMouseAnchor or type(GetCursorPosition) ~= "function"
                or not UIParent or type(UIParent.GetEffectiveScale) ~= "function") then
            return
        end
        local cx, cy = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        if (type(cx) ~= "number" or type(cy) ~= "number" or type(scale) ~= "number" or scale <= 0) then
            return
        end
        if (not force and cx == lastCX and cy == lastCY and scale == lastScale) then
            return
        end
        lastCX, lastCY, lastScale = cx, cy, scale
        TacoTipMouseAnchor:ClearAllPoints()
        local snapX = math.floor(cx + 0.5) / scale
        local snapY = math.floor(cy + 0.5) / scale
        TacoTipMouseAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", snapX, snapY)
    end
    local function mouseAnchorOnUpdate()
        -- The anchor persists for the whole session once created; skip all
        -- work while mouse anchoring is disabled or the tooltip is hidden, and
        -- skip ClearAllPoints/SetPoint when cursor coordinates did not change.
        if (not TacoTipConfig.anchor_mouse or not GameTooltip or not GameTooltip:IsShown()) then
            lastCX = nil
            return
        end
        TT.UpdateMouseAnchorPosition(false)
    end
    local function armMouseAnchor()
        if (TacoTipMouseAnchor and type(TacoTipMouseAnchor.SetScript) == "function"
                and TacoTipConfig and TacoTipConfig.anchor_mouse) then
            TacoTipMouseAnchor:SetScript("OnUpdate", mouseAnchorOnUpdate)
        end
    end
    local function disarmMouseAnchor()
        lastCX = nil
        if (TacoTipMouseAnchor and type(TacoTipMouseAnchor.SetScript) == "function") then
            TacoTipMouseAnchor:SetScript("OnUpdate", nil)
        end
    end
    function TT.SyncMouseAnchorUpdate()
        if (not TacoTipMouseAnchor or type(TacoTipMouseAnchor.SetScript) ~= "function") then
            return
        end
        if (TacoTipConfig and TacoTipConfig.anchor_mouse and GameTooltip and GameTooltip:IsShown()) then
            TacoTipMouseAnchor:SetScript("OnUpdate", mouseAnchorOnUpdate)
        else
            disarmMouseAnchor()
        end
    end

    if (GameTooltip and type(GameTooltip.HookScript) == "function") then
        pcall(GameTooltip.HookScript, GameTooltip, "OnShow", armMouseAnchor)
        pcall(GameTooltip.HookScript, GameTooltip, "OnHide", disarmMouseAnchor)
    end
    TT.UpdateMouseAnchorPosition(true)
    TT.SyncMouseAnchorUpdate()
end

stage("anchor-hook")

---@param f TacoTipValue?
---@return boolean
local function isFrameForbidden(f)
    if (type(f) ~= "table") then return false end
    if (type(f.IsForbidden) == "function") then
        local okF, forb = pcall(f.IsForbidden, f)
        if (not okF or isSecretValue(forb) or forb == true) then
            return true
        end
    end
    return false
end

---@param tooltip (GameTooltip|TacoTipTooltipFrame)?
function TT:ApplyTooltipStrata(tooltip)
    local tip = tooltip or GameTooltip
    if (not tip or isFrameForbidden(tip)) then
        return
    end
    if (isForeverLootTooltip(tip)) then
        return
    end
    local strata = TacoTipConfig and TacoTipConfig.tooltip_strata
    if (strata == nil or isSecretValue(strata)) then
        return
    end
    if (InCombatLockdown and InCombatLockdown() and type(tip.IsProtected) == "function") then
        local okProt, isProt = pcall(tip.IsProtected, tip)
        if (not okProt or isSecretValue(isProt) or isProt == true) then
            return
        end
    end
    local tipTbl = tip --[[@as table]]
    if (strata == "DEFAULT") then
        if (tipTbl._tacoTipStrataOverridden ~= true) then
            return
        end
        local origStrata = tipTbl._tacoTipOrigStrata
        if (type(origStrata) == "string" and not isSecretValue(origStrata)
                and type(tip.SetFrameStrata) == "function") then
            local curStrata
            if (type(tip.GetFrameStrata) == "function") then
                local okS, s = pcall(tip.GetFrameStrata, tip)
                if (okS and type(s) == "string" and not isSecretValue(s)) then
                    curStrata = s
                end
            end
            if (curStrata ~= origStrata) then
                pcall(tip.SetFrameStrata, tip, origStrata)
            end
        end
        local origLvl = tipTbl._tacoTipOrigLevel
        if (type(origLvl) == "number" and not isSecretValue(origLvl)
                and type(tip.SetFrameLevel) == "function") then
            local curLvl
            if (type(tip.GetFrameLevel) == "function") then
                local okL, l = pcall(tip.GetFrameLevel, tip)
                if (okL and type(l) == "number" and not isSecretValue(l)) then
                    curLvl = l
                end
            end
            if (curLvl ~= origLvl) then
                pcall(tip.SetFrameLevel, tip, origLvl)
            end
        end
        tipTbl._tacoTipStrataOverridden = nil
        return
    end
    if (strata ~= "HIGH" and strata ~= "DIALOG" and strata ~= "FULLSCREEN"
            and strata ~= "FULLSCREEN_DIALOG" and strata ~= "TOOLTIP") then
        return
    end
    local curStrata
    if (type(tip.GetFrameStrata) == "function") then
        local okS, s = pcall(tip.GetFrameStrata, tip)
        if (okS and type(s) == "string" and not isSecretValue(s)) then
            curStrata = s
        end
    end
    local curLvl
    if (type(tip.GetFrameLevel) == "function") then
        local okL, l = pcall(tip.GetFrameLevel, tip)
        if (okL and type(l) == "number" and not isSecretValue(l)) then
            curLvl = l
        end
    end
    if (tipTbl._tacoTipStrataOverridden ~= true) then
        if (type(curStrata) == "string") then
            tipTbl._tacoTipOrigStrata = curStrata
        end
        if (type(curLvl) == "number") then
            tipTbl._tacoTipOrigLevel = curLvl
        end
        tipTbl._tacoTipStrataOverridden = true
    end
    if (type(tip.SetFrameStrata) == "function" and curStrata ~= strata) then
        pcall(tip.SetFrameStrata, tip, strata)
    end
    if (strata == "TOOLTIP" and type(tip.SetFrameLevel) == "function") then
        if (type(curLvl) ~= "number" or curLvl < 999) then
            pcall(tip.SetFrameLevel, tip, 999)
        end
    end
end

---@param tooltip table?
---@param parent table?
---@return boolean
local function isUnitHoverTarget(tooltip, parent)
    if (parent == UIParent or parent == nil or parent == WorldFrame) then
        return true
    end
    if (parent and not isFrameForbidden(parent)) then
        if (parent.unit) then return true end
        if (type(parent.GetAttribute) == "function") then
            local okA, attr = pcall(parent.GetAttribute, parent, "unit")
            if (okA and not isSecretValue(attr) and attr) then return true end
        end
    end
    ---@type boolean, table?
    local okO, owner = pcall(function() return (tooltip and tooltip.GetOwner and tooltip:GetOwner()) --[[@as table?]] end)
    if (okO and owner and type(owner) == "table" and not isFrameForbidden(owner)) then
        if (owner.unit) then return true end
        if (type(owner.GetAttribute) == "function") then
            local okA, attr = pcall(owner.GetAttribute, owner, "unit")
            if (okA and not isSecretValue(attr) and attr) then return true end
        end
    end
    if (tooltip) then
        if (TT.safeIsUnitTooltip(tooltip)) then
            return true
        end
        if (tooltip.GetUnit) then
            ---@type boolean, TacoTipValue?, string?
            local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
            if (ok and unit and safeUnitExists(unit)) then
                return true
            end
        end
        if (resolveTooltipUnit and resolveTooltipUnit(tooltip)) then
            return true
        end
    end
    local focus
    if (TT and type(TT.GetMouseFocus) == "function") then
        focus = TT:GetMouseFocus()
    elseif (type(GetMouseFoci) == "function") then
        local foci = GetMouseFoci()
        focus = foci and foci[1]
    elseif (type(GetMouseFocus) == "function") then
        focus = GetMouseFocus()
    end
    if (focus == WorldFrame and safeUnitExists("mouseover")) then
        return true
    end
    return false
end

---@param tooltip table? GameTooltip passed in by the hook; guard it anyway
---@param parent table? Frame that requested the tooltip
local function onGameTooltipSetDefaultAnchor(tooltip, parent)
    if (not tooltip) then
        return
    end
    TT:ApplyTooltipStrata(tooltip)
    if (TacoTipConfig.anchor_mouse_spells) then
        local parentSafe = (parent and not isFrameForbidden(parent)) and parent or nil
        local rawParentParent = (parentSafe and type(parentSafe.GetParent) == "function")
            and parentSafe:GetParent() or nil --[[@as Frame|table?]]
        local parentparent = (rawParentParent and not isFrameForbidden(rawParentParent)) and rawParentParent or nil
        if (type(tooltip.SetOwner) == "function" and parentSafe
                and (parentSafe.action or parentSafe.spellId or (parentparent and parentparent.action) or (parentparent and parentparent.spellId))) then
            if (parentparent == MultiBarBottomRight or parentparent == MultiBarRight or parentparent == MultiBarLeft) then
                tooltip:SetOwner(parentSafe, "ANCHOR_LEFT")
            else
                tooltip:SetOwner(parentSafe, "ANCHOR_RIGHT")
            end
            if (tooltip.EnableMouse) then
                tooltip:EnableMouse(false)
            end
            TT.ev.anchorSpellBypass = (TT.ev.anchorSpellBypass or 0) + 1
            return
        end
    end
    if (not isUnitHoverTarget(tooltip, parent)) then
        local parentName = nil
        if (parent and not isFrameForbidden(parent) and type(parent.GetName) == "function") then
            local okN, rawN = pcall(parent.GetName, parent)
            if (okN and type(rawN) == "string" and not isSecretValue(rawN)) then
                parentName = rawN
            end
        end
        if (parentName and parentName:find("ContainerFrameItemButton", 1, true)) then
            TT.ev.anchorContainerBypass = (TT.ev.anchorContainerBypass or 0) + 1
        else
            TT.ev.anchorNonUnitBypass = (TT.ev.anchorNonUnitBypass or 0) + 1
        end
        return
    end
    if (TacoTipConfig.anchor_mouse) then
        if (not TacoTipConfig.anchor_mouse_world or TT:GetMouseFocus() == WorldFrame) then
            -- TacoTipMouseAnchor is created lazily, so the global is genuinely
            -- nil until the first anchor is requested; snapshot it so the nil
            -- checks below are not treated as dead branches.
            ---@type Frame?
            local mouseAnchor = TacoTipMouseAnchor
            if (not mouseAnchor) then
                CreateMouseAnchor()
                mouseAnchor = TacoTipMouseAnchor
            end
            if (mouseAnchor) then
                if (TT.SyncMouseAnchorUpdate) then
                    TT.SyncMouseAnchorUpdate()
                end
                if (TT.UpdateMouseAnchorPosition) then
                    TT.UpdateMouseAnchorPosition(true)
                end
                tooltip:ClearAllPoints()
                tooltip:SetPoint("BOTTOMLEFT", mouseAnchor, "CENTER", 10, 10)
                TT.ev.anchorMouse = (TT.ev.anchorMouse or 0) + 1
            end
        end
    else
        if (TacoTipConfig.custom_pos) then
            local dragButton = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
            if (not dragButton and TacoTip_CustomPosEnable) then
                TacoTip_CustomPosEnable(false)
                dragButton = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
            end
            if (dragButton) then
                tooltip:ClearAllPoints()
                local anchorPoint = TacoTipConfig.custom_anchor or "TOPLEFT"
                tooltip:SetPoint(anchorPoint, dragButton, anchorPoint)
                TT.ev.anchorCustomPos = (TT.ev.anchorCustomPos or 0) + 1
            end
        elseif (TacoTipConfig.show_hp_bar and TacoTipConfig.show_power_bar) then
            tooltip:ClearAllPoints()
            tooltip:SetPoint("BOTTOMRIGHT", "UIParent", "BOTTOMRIGHT",
                -(CONTAINER_OFFSET_X or 0) - 13, (CONTAINER_OFFSET_Y or 0) + 9)
            TT.ev.anchorDefault = (TT.ev.anchorDefault or 0) + 1
        end
    end
    if (tooltip.EnableMouse) then
        tooltip:EnableMouse(false)
    end
end

-- Anchoring the tooltip for spells and actions is a pure optimisation: it only
-- chooses which side the tooltip opens on. hooksecurefunc THROWS when its target
-- global does not exist, and this call sits at file scope, so an unguarded target
-- that is absent on some build would abort the rest of main.lua -- no tooltip
-- hooks, no mover, no overlays -- while the options frame, loaded earlier, kept
-- working. GameTooltip_SetDefaultAnchor comes from Blizzard_SharedXML, which is
-- not LoadOnDemand, so it is present on all five supported clients; guarding it
-- costs one branch and not guarding it costs the whole addon.
if (type(_G.GameTooltip_SetDefaultAnchor) == "function") then
    hooksecurefunc("GameTooltip_SetDefaultAnchor", function(...)
        return safeCall(onGameTooltipSetDefaultAnchor, ...)
    end)
    TT.HookedDefaultAnchor = true
else
    -- Only the spell-anchor side selection is lost. Every other anchoring path
    -- below is unaffected, so a failure here degrades rather than disables.
    TT.HookedDefaultAnchor = false
end

local function getDefaultTooltipMoverPosition()
    -- BOTTOMRIGHT = bottom-right corner of the screen.
    -- This is the STARTING position of the green dot ONLY.
    -- It is independent of custom_anchor (which controls where the
    -- tooltip appears relative to the dot, not where the dot sits).
    --
    -- Do NOT change this to suit the handle's placement. The handle IS the
    -- tooltip's anchor point, so this value decides where the TOOLTIP sits; an
    -- earlier attempt to move the handle to the bottom-left silently relocated
    -- every unconfigured user's tooltip to the left of the screen.
    return { "BOTTOMRIGHT", "BOTTOMRIGHT", 0, 0 }
end

---@param showExample boolean?
---@param moverFrame TacoTipDragButtonFrame?
local function syncTooltipMoverPosition(showExample, moverFrame)
    local btn = (moverFrame or TacoTipDragButton) --[[@as TacoTipDragButtonFrame?]]
    if (not btn) then
        return
    end

    local pos = (TacoTipConfig and TacoTipConfig.custom_pos) or getDefaultTooltipMoverPosition()
    btn:ClearAllPoints()
    local point = tostring(pos[1] or "BOTTOMRIGHT")
    local relPoint = tostring(pos[2] or "BOTTOMRIGHT")
    local xOfs = tonumber(pos[3]) or 0
    local yOfs = tonumber(pos[4]) or 0
    btn:SetPoint(point, UIParent, relPoint, xOfs, yOfs)

    if (showExample and btn:IsShown() and btn.ShowExample) then
        btn:ShowExample()
    end
end

---@param self TacoTipNamespace
---@param showExample boolean?
TT.SyncTooltipMover = function(self, showExample)
    syncTooltipMoverPosition(showExample)
end

stage("status-bar")

if (GameTooltipStatusBar) then
    GameTooltipStatusBar:HookScript("OnHide", function()
        stopPowerBarTicker()
        if (TacoTipPowerBar and (not GameTooltip or not GameTooltip:IsShown())) then
            TacoTipPowerBar:Hide()
        end
    end)
end

---@class TacoTipDragButtonFrame : Button
---@field _Save fun(self: TacoTipDragButtonFrame)
---@field _Disable fun(self: TacoTipDragButtonFrame, preserveAnchor?: boolean)
---@field _Enable fun(self: TacoTipDragButtonFrame)
---@field _ResetPosition fun(self: TacoTipDragButtonFrame)
---@field ShowExample fun(self: TacoTipDragButtonFrame)
---@field ticker FunctionContainer?

---@param parent Frame
---@param topkek Region
---@param bottomright Region
---@param callbackFunc fun(ofx: number, ofy: number)
---@return Frame
local function CreateMover(parent, topkek, bottomright, callbackFunc)
    local mover = CreateFrame("Button", nil, parent)
    mover:SetFrameStrata("TOOLTIP")
    mover:SetFrameLevel(999)
    mover:EnableMouse(true)
    mover:SetMovable(true)
    mover:SetUserPlaced(false)
    mover:SetClampedToScreen(true)
    mover:SetPoint("TOPLEFT", topkek, "TOPLEFT")
    mover:SetPoint("BOTTOMRIGHT", bottomright, "BOTTOMRIGHT")
    mover:RegisterForDrag("LeftButton")
    mover:SetScript("OnDragStart", function(self)
        self:StartMoving()
        self:SetScript("OnUpdate", function(updateFrame)
            if (not updateFrame or not updateFrame:IsShown()) then
                return
            end
            local cx, cy = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            local fx, fy = parent:GetRect()
            if (fx and fy and scale and scale > 0) then
                callbackFunc(cx / scale - fx, cy / scale - fy)
            end
        end)
    end)
    mover:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetScript("OnUpdate", nil)
        mover:ClearAllPoints()
        mover:SetPoint("TOPLEFT", topkek, "TOPLEFT")
        mover:SetPoint("BOTTOMRIGHT", bottomright, "BOTTOMRIGHT")
        refreshOptionsUI()
    end)
    return mover
end

-- Host frame for the character-pane GearScore / iLvl font strings.
--
-- The Classic family nests a PlayerModel named CharacterModelFrame inside
-- PaperDollFrame (Blizzard_CharacterFrame/{Vanilla,TBC,Wrath}/PaperDollFrame.xml).
-- Retail removed that model frame and has no equivalent, keeping only
-- PaperDollFrame (Blizzard_UIPanels_Game/Mainline/PaperDollFrame.xml), so
-- indexing the missing global raised
--   attempt to index global 'CharacterModelFrame' (a nil value)
-- on every character-pane refresh -- including the one the options UI triggers,
-- which is why opening the tooltip mover threw.
--
-- Classic behaviour is unchanged: CharacterModelFrame is preferred and exists
-- there, so the font strings keep the same parent and the same positions. On
-- Retail the strings are parented to PaperDollFrame instead, so the feature
-- works rather than silently disappearing.
local characterFrameHost = (isForever and (_G.PaperDollItemsFrame or _G.PaperDollFrame)) or _G.CharacterModelFrame or
    _G.PaperDollFrame

do
    local function countPlayerScoredSlots()
        local count = 0
        if (type(_G.GetInventoryItemLink) ~= "function") then
            return nil
        end
        for slot = 1, 18 do
            if (slot ~= 4) then
                local okL, link = pcall(_G.GetInventoryItemLink, "player", slot)
                if (okL and type(link) == "string" and not isSecretValue(link) and link ~= "") then
                    count = count + 1
                end
            end
        end
        return count
    end

    ---@param anchorFrame Frame
    ---@param mode string
    ---@param gs number?
    ---@param ilvl number?
    ---@param qr number?
    ---@param qg number?
    ---@param qb number?
    local function showCharacterStatTooltip(anchorFrame, mode, gs, ilvl, qr, qg, qb)
        local tooltip = _G.GameTooltip
        if (not anchorFrame or not tooltip or type(tooltip.SetOwner) ~= "function") then
            return
        end
        local scoreVal = tonumber(gs) or 0
        local ilvlVal = tonumber(ilvl) or 0
        local r, g, b = qr, qg, qb
        local qDesc = "Starter"
        if (GearScore and type(GearScore.GetQuality) == "function") then
            local cr, cg, cb, desc = GearScore:GetQuality(scoreVal)
            if (type(cr) == "number") then
                r = r or cr
                g = g or cg
                b = b or cb
            end
            if (type(desc) == "string" and desc ~= "") then
                qDesc = desc
            end
        end
        r, g, b = r or 1, g or 1, b or 1
        local bracket = (GearScore and tonumber(GearScore.BRACKET_SIZE)) or 200
        local scoredSlots = countPlayerScoredSlots()

        tooltip:SetOwner(anchorFrame, "ANCHOR_RIGHT")
        if (type(tooltip.ClearLines) == "function") then
            tooltip:ClearLines()
        end
        if (mode == "ilvl") then
            if (type(tooltip.AddDoubleLine) == "function") then
                tooltip:AddDoubleLine((_G.STAT_AVERAGE_ITEM_LEVEL or "Average Item Level"),
                    tostring(ilvlVal), 1, 0.82, 0.1, r, g, b)
            elseif (type(tooltip.AddLine) == "function") then
                tooltip:AddLine((_G.STAT_AVERAGE_ITEM_LEVEL or "Average Item Level") .. ": " .. tostring(ilvlVal), 1,
                    0.82, 0.1)
            end
            if (type(_G.GetAverageItemLevel) == "function" and type(tooltip.AddDoubleLine) == "function") then
                local okAvg, overallAvg, equippedAvg = pcall(_G.GetAverageItemLevel)
                if (okAvg and type(overallAvg) == "number" and not isSecretValue(overallAvg)
                        and type(equippedAvg) == "number" and not isSecretValue(equippedAvg)) then
                    tooltip:AddDoubleLine("Client Equipped / Bag Avg:",
                        string.format("%.1f / %.1f", equippedAvg, overallAvg), 0.7, 0.75, 0.82, 0.9, 0.9, 0.9)
                end
            end
            if (type(tooltip.AddDoubleLine) == "function") then
                tooltip:AddDoubleLine("GearScore:", string.format("%d (%s)", scoreVal, qDesc), 0.7, 0.75, 0.82, r, g, b)
                if (scoredSlots ~= nil) then
                    tooltip:AddDoubleLine("Scored Equipment Slots:", string.format("%d equipped", scoredSlots),
                        0.7, 0.75, 0.82, 1, 1, 1)
                end
            end
            if (type(tooltip.AddLine) == "function") then
                tooltip:AddLine(" ")
                tooltip:AddLine(
                    "Weighted average item level across your currently equipped gear (excluding Shirt and Tabard). Higher item level directly increases your GearScore and tooltip tier.",
                    0.82, 0.86, 0.92, true)
            end
        else
            if (type(tooltip.AddDoubleLine) == "function") then
                tooltip:AddDoubleLine("GearScore", tostring(scoreVal), 1, 0.82, 0.1, r, g, b)
                tooltip:AddDoubleLine("Quality Tier:", string.format("%s (%d GS/tier)", qDesc, bracket),
                    0.7, 0.75, 0.82, r, g, b)
                tooltip:AddDoubleLine("Average Item Level:", tostring(ilvlVal), 0.7, 0.75, 0.82, 1, 1, 1)
                if (type(TT.GetGearLevelInfo) == "function") then
                    local okLvl, lvl = pcall(TT.GetGearLevelInfo, TT, scoreVal)
                    if (okLvl and type(lvl) == "table") then
                        tooltip:AddDoubleLine("Gear Rank:",
                            string.format("Lv.%d %s", tonumber(lvl.level) or 1, tostring(lvl.title or "Novice")),
                            0.7, 0.75, 0.82, 0.72, 0.92, 0.35)
                    end
                end
                if (isForever and type(TT.GetForeverProgressSection) == "function") then
                    ---@type boolean, table?, TacoTipValue?, integer?
                    local okSec, fSec, _, fIdx = pcall(TT.GetForeverProgressSection, TT, scoreVal)
                    if (okSec and type(fSec) == "table") then
                        local list = TT.FOREVER_GS_SECTIONS --[[@as table[]?]]
                        local rangeTxt = (type(list) == "table" and fIdx == #list)
                            and string.format("%d+ GS", tonumber(fSec.minGS) or 0)
                            or string.format("%d–%d GS", tonumber(fSec.minGS) or 0, tonumber(fSec.maxGS) or 0)
                        tooltip:AddDoubleLine("Forever Progression Stage:",
                            string.format("|c%s%s|r (%s)", tostring(fSec.hex or "FFFFFFFF"),
                                tostring(fSec.label or ""), rangeTxt),
                            0.7, 0.75, 0.82, 1, 1, 1)
                        local nextSec = (type(list) == "table" and type(fIdx) == "number") and list[fIdx + 1] or nil
                        if (nextSec) then
                            local need = math.max(0, (tonumber(nextSec.minGS) or 0) - scoreVal)
                            tooltip:AddDoubleLine("Next Stage:",
                                string.format("+%d GS to |c%s%s|r (%d GS)", need,
                                    tostring(nextSec.hex or "FFFFFFFF"), tostring(nextSec.label or ""),
                                    tonumber(nextSec.minGS) or 0),
                                0.7, 0.75, 0.82, 0.9, 0.9, 0.9)
                        end
                    end
                end
                if (scoredSlots ~= nil) then
                    tooltip:AddDoubleLine("Scored Equipment Slots:", string.format("%d equipped", scoredSlots),
                        0.7, 0.75, 0.82, 1, 1, 1)
                end
            elseif (type(tooltip.AddLine) == "function") then
                tooltip:AddLine("GearScore: " .. tostring(scoreVal), r, g, b)
            end
            if (type(tooltip.AddLine) == "function") then
                tooltip:AddLine(" ")
                tooltip:AddLine(
                    "Measures overall equipment power from item level, item rarity (Uncommon to Legendary), and slot weight (two-handed weapons, armor, jewelry/trinkets, and Hunter ranged scaling; Shirt and Tabard excluded). Type /tt to open the TacoTip Dashboard.",
                    0.82, 0.86, 0.92, true)
            end
        end
        if (type(tooltip.Show) == "function") then
            pcall(tooltip.Show, tooltip)
        end
    end

    ---@param anchorFrame Frame
    local function hideCharacterStatTooltip(anchorFrame)
        local tooltip = _G.GameTooltip
        if (tooltip and (type(tooltip.GetOwner) ~= "function" or tooltip:GetOwner() == anchorFrame)
                and type(tooltip.Hide) == "function") then
            tooltip:Hide()
        end
    end

    ---@class TacoTipStatHoverFrame : Frame
    ---@field _tacoTipStatOwner? table

    ---@param parent Frame?
    ---@param mode string
    ---@param passClicks boolean?
    ---@return TacoTipStatHoverFrame?
    local function attachStatHoverFrame(parent, mode, passClicks)
        if (not parent or type(_G.CreateFrame) ~= "function") then
            return nil
        end
        local okH, hit = pcall(_G.CreateFrame, "Frame", nil, parent)
        if (not okH or type(hit) ~= "table") then
            return nil
        end
        if (type(hit.EnableMouse) == "function") then
            hit:EnableMouse(true)
        end
        if (passClicks and type(hit.SetMouseClickEnabled) == "function") then
            pcall(hit.SetMouseClickEnabled, hit, false)
        end
        if (type(hit.SetScript) == "function") then
            ---@param self TacoTipStatHoverFrame
            hit:SetScript("OnEnter", function(self)
                local store = self._tacoTipStatOwner or parent
                local c = (store and store._tacoTipColor or nil) --[[@as number[]?]]
                showCharacterStatTooltip(self, mode,
                    store and store._tacoTipGS or 0,
                    store and store._tacoTipIlvl or 0,
                    c and c[1], c and c[2], c and c[3])
            end)
            ---@param self TacoTipStatHoverFrame
            hit:SetScript("OnLeave", function(self)
                hideCharacterStatTooltip(self)
            end)
        end
        return hit --[[@as TacoTipStatHoverFrame]]
    end

    TT.ShowCharacterStatTooltip = showCharacterStatTooltip
    TT.HideCharacterStatTooltip = hideCharacterStatTooltip
    TT.AttachStatHoverFrame = attachStatHoverFrame
end

---@param fs FontString?
---@param fontPath string?
---@param size number?
---@param flags string?
function TT.SetFrameLocaleFont(fs, fontPath, size, flags)
    if (not fs or type(fs.SetFont) ~= "function" or type(fontPath) ~= "string") then
        return
    end
    local ok, applied = pcall(fs.SetFont, fs, fontPath, size or 10, flags)
    if (not ok or applied == false) then
        local activeLoc = rawget(_G, "TACOTIP_ACTIVE_LOCALE") --[[@as string?]]
        if (not activeLoc and type(GetLocale) == "function") then
            activeLoc = GetLocale()
        end
        local bundled = (TT.bundledTooltipFonts and activeLoc) and TT.bundledTooltipFonts[activeLoc] --[[@as string?]]
        if (type(bundled) == "string" and bundled ~= "" and bundled ~= fontPath) then
            pcall(fs.SetFont, fs, bundled, size or 10, flags)
        end
    end
end

---@param myGearScore number?
---@param myAverageScore number?
---@param r number?
---@param g number?
---@param b number?
function TT:RefreshForeverCharacterStatsFooter(myGearScore, myAverageScore, r, g, b)
    if (not isForever) then
        return
    end
    local statsBox = _G.CharacterStatsPaneScrollBox
    if (not statsBox) then
        return
    end
    local showIlvl = TacoTipConfig and TacoTipConfig.show_avg_ilvl
    local showGS = TacoTipConfig and TacoTipConfig.show_gs_character
    if (not showIlvl and not showGS) then
        if (TT.foreverStatsFooter and TT.foreverStatsFooter.Hide) then
            TT.foreverStatsFooter:Hide()
        end
        local sb = rawget(statsBox, "ScrollBox") --[[@as Frame?]]
        if (sb and sb.ClearAllPoints and sb.SetPoint) then
            sb:ClearAllPoints()
            sb:SetPoint("TOPLEFT", statsBox, "TOPLEFT", 10, -8)
            sb:SetPoint("BOTTOMRIGHT", statsBox, "BOTTOMRIGHT", -30, 30)
        end
        return
    end

    if (not TT.foreverStatsFooter and type(_G.CreateFrame) == "function") then
        local okF, header = pcall(_G.CreateFrame, "Frame", nil, statsBox)
        if (okF and header) then
            ---@cast header Frame|table
            TT.foreverStatsFooter = header
            if (header.SetHeight) then header:SetHeight(44) end
            if (header.ClearAllPoints) then header:ClearAllPoints() end
            if (header.SetPoint) then
                header:SetPoint("TOPLEFT", statsBox, "TOPLEFT", 10, -6)
                header:SetPoint("TOPRIGHT", statsBox, "TOPRIGHT", -14, -6)
            end
            if (header.CreateTexture) then
                local div = header:CreateTexture(nil, "BORDER") --[[@as Texture?]]
                if (div) then
                    if (div.SetColorTexture) then
                        div:SetColorTexture(0.75, 0.62, 0.28, 0.35)
                    end
                    if (div.SetHeight) then div:SetHeight(1) end
                    if (div.SetPoint) then
                        div:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 2, 0)
                        div:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -2, 0)
                    end
                    header.divider = div
                end
            end
            header.ilvlLabel = header:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            header.ilvlValue = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
            header.gsLabel = header:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            header.gsValue = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
            TT.SetFrameLocaleFont(header.ilvlLabel, L["CHARACTER_FRAME_ILVL_TITLE_FONT"], 13, "OUTLINE")
            TT.SetFrameLocaleFont(header.ilvlValue, L["CHARACTER_FRAME_ILVL_VALUE_FONT"], 15, "OUTLINE")
            TT.SetFrameLocaleFont(header.gsLabel, L["CHARACTER_FRAME_GS_TITLE_FONT"], 13, "OUTLINE")
            TT.SetFrameLocaleFont(header.gsValue, L["CHARACTER_FRAME_GS_VALUE_FONT"], 15, "OUTLINE")
            if (header.ilvlLabel and header.ilvlLabel.SetText) then
                header.ilvlLabel:SetText(_G.STAT_AVERAGE_ITEM_LEVEL or "Item Level")
            end
            if (header.gsLabel and header.gsLabel.SetText) then
                header.gsLabel:SetText("GearScore")
            end
            if (TT.AttachStatHoverFrame) then
                header.ilvlHit = TT.AttachStatHoverFrame(header, "ilvl", false)
                header.gsHit = TT.AttachStatHoverFrame(header, "gs", false)
            end
        end
    end

    local header = TT.foreverStatsFooter --[[@as table?]]
    if (not header) then
        return
    end

    local headerHeight = (showIlvl and showGS) and 44 or 24
    if (header.SetHeight) then
        header:SetHeight(headerHeight)
    end
    local sb = rawget(statsBox, "ScrollBox") --[[@as Frame?]]
    if (sb and sb.ClearAllPoints and sb.SetPoint) then
        sb:ClearAllPoints()
        sb:SetPoint("TOPLEFT", statsBox, "TOPLEFT", 10, -(headerHeight + 10))
        sb:SetPoint("BOTTOMRIGHT", statsBox, "BOTTOMRIGHT", -30, 30)
    end

    if (myGearScore == nil or myAverageScore == nil) then
        local okScore, gs, ilvl = pcall(GearScore.GetScore, GearScore, "player")
        if (okScore and type(gs) == "number" and not isSecretValue(gs)) then
            myGearScore = gs
        else
            myGearScore = 0
        end
        if (okScore and type(ilvl) == "number" and not isSecretValue(ilvl)) then
            myAverageScore = ilvl
        else
            myAverageScore = 0
        end
        local okQual, qr, qg, qb = pcall(GearScore.GetQuality, GearScore, myGearScore)
        if (okQual and type(qr) == "number" and not isSecretValue(qr)) then
            r, g, b = qr, qg, qb
        else
            r, g, b = 1, 1, 1
        end
    end

    header._tacoTipGS = myGearScore or 0
    header._tacoTipIlvl = myAverageScore or 0
    header._tacoTipColor = { r or 1, g or 1, b or 1 }

    if (showIlvl) then
        if (header.ilvlLabel) then
            if (header.ilvlLabel.ClearAllPoints) then header.ilvlLabel:ClearAllPoints() end
            if (header.ilvlLabel.SetPoint) then header.ilvlLabel:SetPoint("TOPLEFT", header, "TOPLEFT", 4, -2) end
            if (header.ilvlLabel.Show) then header.ilvlLabel:Show() end
        end
        if (header.ilvlValue) then
            if (header.ilvlValue.ClearAllPoints) then header.ilvlValue:ClearAllPoints() end
            if (header.ilvlValue.SetPoint) then header.ilvlValue:SetPoint("TOPRIGHT", header, "TOPRIGHT", -4, -1) end
            if (header.ilvlValue.SetText) then header.ilvlValue:SetText(tostring(myAverageScore or 0)) end
            if (header.ilvlValue.SetTextColor) then header.ilvlValue:SetTextColor(r or 1, g or 1, b or 1, 1) end
            if (header.ilvlValue.Show) then header.ilvlValue:Show() end
        end
        if (header.ilvlHit) then
            if (header.ilvlHit.ClearAllPoints) then header.ilvlHit:ClearAllPoints() end
            if (header.ilvlHit.SetPoint) then
                header.ilvlHit:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
                header.ilvlHit:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
            end
            if (header.ilvlHit.SetHeight) then header.ilvlHit:SetHeight(20) end
            if (header.ilvlHit.Show) then header.ilvlHit:Show() end
        end
    else
        if (header.ilvlLabel and header.ilvlLabel.Hide) then header.ilvlLabel:Hide() end
        if (header.ilvlValue and header.ilvlValue.Hide) then header.ilvlValue:Hide() end
        if (header.ilvlHit and header.ilvlHit.Hide) then header.ilvlHit:Hide() end
    end

    if (showGS) then
        local gsY = showIlvl and -22 or -2
        if (header.gsLabel) then
            if (header.gsLabel.ClearAllPoints) then header.gsLabel:ClearAllPoints() end
            if (header.gsLabel.SetPoint) then header.gsLabel:SetPoint("TOPLEFT", header, "TOPLEFT", 4, gsY) end
            if (header.gsLabel.Show) then header.gsLabel:Show() end
        end
        if (header.gsValue) then
            if (header.gsValue.ClearAllPoints) then header.gsValue:ClearAllPoints() end
            if (header.gsValue.SetPoint) then header.gsValue:SetPoint("TOPRIGHT", header, "TOPRIGHT", -4, gsY + 1) end
            if (header.gsValue.SetText) then header.gsValue:SetText(tostring(myGearScore or 0)) end
            if (header.gsValue.SetTextColor) then header.gsValue:SetTextColor(r or 1, g or 1, b or 1, 1) end
            if (header.gsValue.Show) then header.gsValue:Show() end
        end
        if (header.gsHit) then
            if (header.gsHit.ClearAllPoints) then header.gsHit:ClearAllPoints() end
            if (header.gsHit.SetPoint) then
                header.gsHit:SetPoint("TOPLEFT", header, "TOPLEFT", 0, gsY)
                header.gsHit:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, gsY)
            end
            if (header.gsHit.SetHeight) then header.gsHit:SetHeight(20) end
            if (header.gsHit.Show) then header.gsHit:Show() end
        end
    else
        if (header.gsLabel and header.gsLabel.Hide) then header.gsLabel:Hide() end
        if (header.gsValue and header.gsValue.Hide) then header.gsValue:Hide() end
        if (header.gsHit and header.gsHit.Hide) then header.gsHit:Hide() end
    end

    if (header.Show) then
        header:Show()
    end
end

-- Returns true when the font strings exist. Marks itself done either way, so a
-- client with no character paper doll is not retried on every refresh.
---@return boolean
function TT:InitCharacterFrame()
    TT.InitCharacterFrame = nil
    if (not characterFrameHost) then
        return false
    end

    local textParent = characterFrameHost
    textParent:CreateFontString("PersonalGearScore")
    TT.SetFrameLocaleFont(PersonalGearScore, L["CHARACTER_FRAME_GS_VALUE_FONT"], L["CHARACTER_FRAME_GS_VALUE_FONT_SIZE"])
    PersonalGearScore:SetText("0")
    rawset(PersonalGearScore, "RefreshPosition", function()
        if (isForever) then
            TT:RefreshForeverCharacterStatsFooter()
            return
        end
        PersonalGearScore:SetPoint("BOTTOMLEFT", PaperDollFrame, "BOTTOMLEFT",
            L["CHARACTER_FRAME_GS_VALUE_XPOS"] + (TacoTipConfig.character_gs_offset_x or 0),
            L["CHARACTER_FRAME_GS_VALUE_YPOS"] + (TacoTipConfig.character_gs_offset_y or 0))
    end)

    textParent:CreateFontString("PersonalGearScoreText")
    TT.SetFrameLocaleFont(PersonalGearScoreText, L["CHARACTER_FRAME_GS_TITLE_FONT"], L["CHARACTER_FRAME_GS_TITLE_FONT_SIZE"])
    PersonalGearScoreText:SetText("GearScore")
    rawset(PersonalGearScoreText, "RefreshPosition", function()
        if (isForever) then
            TT:RefreshForeverCharacterStatsFooter()
            return
        end
        PersonalGearScoreText:SetPoint("BOTTOMLEFT", PaperDollFrame, "BOTTOMLEFT",
            L["CHARACTER_FRAME_GS_TITLE_XPOS"] + (TacoTipConfig.character_gs_offset_x or 0),
            L["CHARACTER_FRAME_GS_TITLE_YPOS"] + (TacoTipConfig.character_gs_offset_y or 0))
    end)

    textParent:CreateFontString("PersonalAvgItemLvl")
    TT.SetFrameLocaleFont(PersonalAvgItemLvl, L["CHARACTER_FRAME_ILVL_VALUE_FONT"], L["CHARACTER_FRAME_ILVL_VALUE_FONT_SIZE"])
    PersonalAvgItemLvl:SetText("0")
    rawset(PersonalAvgItemLvl, "RefreshPosition", function()
        if (isForever) then
            TT:RefreshForeverCharacterStatsFooter()
            return
        end
        PersonalAvgItemLvl:SetPoint("BOTTOMLEFT", PaperDollFrame, "BOTTOMLEFT",
            L["CHARACTER_FRAME_ILVL_VALUE_XPOS"] + (TacoTipConfig.character_ilvl_offset_x or 0),
            L["CHARACTER_FRAME_ILVL_VALUE_YPOS"] + (TacoTipConfig.character_ilvl_offset_y or 0))
    end)

    textParent:CreateFontString("PersonalAvgItemLvlText")
    TT.SetFrameLocaleFont(PersonalAvgItemLvlText, L["CHARACTER_FRAME_ILVL_TITLE_FONT"], L["CHARACTER_FRAME_ILVL_TITLE_FONT_SIZE"])
    PersonalAvgItemLvlText:SetText("iLvl")
    rawset(PersonalAvgItemLvlText, "RefreshPosition", function()
        if (isForever) then
            TT:RefreshForeverCharacterStatsFooter()
            return
        end
        PersonalAvgItemLvlText:SetPoint("BOTTOMLEFT", PaperDollFrame, "BOTTOMLEFT",
            L["CHARACTER_FRAME_ILVL_TITLE_XPOS"] + (TacoTipConfig.character_ilvl_offset_x or 0),
            L["CHARACTER_FRAME_ILVL_TITLE_YPOS"] + (TacoTipConfig.character_ilvl_offset_y or 0))
    end)

    if (isForever) then
        PersonalGearScore:Hide()
        PersonalGearScoreText:Hide()
        PersonalAvgItemLvl:Hide()
        PersonalAvgItemLvlText:Hide()
        TT:RefreshForeverCharacterStatsFooter()
    else
        PersonalGearScore:RefreshPosition()
        PersonalGearScoreText:RefreshPosition()
        PersonalAvgItemLvl:RefreshPosition()
        PersonalAvgItemLvlText:RefreshPosition()
        if (TT.AttachStatHoverFrame) then
            local gsHit = TT.AttachStatHoverFrame(characterFrameHost, "gs", true)
            if (gsHit) then
                gsHit._tacoTipStatOwner = PersonalGearScore
                if (gsHit.SetPoint and gsHit.SetSize) then
                    gsHit:SetSize(74, 28)
                    gsHit:SetPoint("BOTTOMLEFT", PersonalGearScoreText, "BOTTOMLEFT", -2, -2)
                end
                rawset(PersonalGearScore, "hoverHit", gsHit)
            end
            local ilvlHit = TT.AttachStatHoverFrame(characterFrameHost, "ilvl", true)
            if (ilvlHit) then
                ilvlHit._tacoTipStatOwner = PersonalAvgItemLvl
                if (ilvlHit.SetPoint and ilvlHit.SetSize) then
                    ilvlHit:SetSize(60, 28)
                    ilvlHit:SetPoint("BOTTOMLEFT", PersonalAvgItemLvlText, "BOTTOMLEFT", -2, -2)
                end
                rawset(PersonalAvgItemLvl, "hoverHit", ilvlHit)
            end
        end
    end

    PaperDollFrame:HookScript("OnShow", TT.RefreshCharacterFrame)
    return true
end

function TT:RefreshCharacterFrame()
    local initCharacterFrame = TT.InitCharacterFrame
    if (initCharacterFrame) then
        -- InitCharacterFrame marks itself done, so the nil assignment here is
        -- redundant. It stays out of this path deliberately: on a client with no
        -- character paper doll there are no font strings to update, and running
        -- on would index four nil globals on every refresh.
        if (not initCharacterFrame(TT)) then
            return
        end
    end
    if (not _G.PersonalGearScore) then
        return
    end
    local MyGearScore, MyAverageScore, r, g, b = 0, 0, 0, 0, 0
    if (TacoTipConfig.show_gs_character or TacoTipConfig.show_avg_ilvl) then
        MyGearScore, MyAverageScore = GearScore:GetScore("player")
        r, g, b = GearScore:GetQuality(MyGearScore)
    end
    if (isForever) then
        PersonalGearScore:SetText(MyGearScore)
        PersonalGearScore:SetTextColor(r, g, b, 1)
        PersonalAvgItemLvl:SetText(MyAverageScore)
        PersonalAvgItemLvl:SetTextColor(r, g, b, 1)
        PersonalGearScore:Hide()
        PersonalGearScoreText:Hide()
        PersonalAvgItemLvl:Hide()
        PersonalAvgItemLvlText:Hide()
        TT:RefreshForeverCharacterStatsFooter(MyGearScore, MyAverageScore, r, g, b)
        return
    end
    PersonalGearScore._tacoTipGS = MyGearScore
    PersonalGearScore._tacoTipIlvl = MyAverageScore
    PersonalGearScore._tacoTipColor = { r, g, b }
    PersonalAvgItemLvl._tacoTipGS = MyGearScore
    PersonalAvgItemLvl._tacoTipIlvl = MyAverageScore
    PersonalAvgItemLvl._tacoTipColor = { r, g, b }

    if (TacoTipConfig.show_gs_character) then
        PersonalGearScore:SetText(MyGearScore);
        PersonalGearScore:SetTextColor(r, g, b, 1)
        PersonalGearScore:Show()
        PersonalGearScoreText:Show()
        local gsHit = rawget(PersonalGearScore, "hoverHit") --[[@as Frame?]]
        if (gsHit) then
            if (TacoTipConfig.unlock_info_position) then
                if (gsHit.Hide) then gsHit:Hide() end
            elseif (gsHit.Show) then
                gsHit:Show()
            end
        end
        if (TacoTipConfig.unlock_info_position) then
            if (not PersonalGearScoreText.mover) then
                PersonalGearScoreText.mover = CreateMover(PaperDollFrame, PersonalGearScore, PersonalGearScoreText,
                    function(ofx, ofy)
                        TacoTipConfig.character_gs_offset_x = ofx - L["CHARACTER_FRAME_GS_TITLE_XPOS"]
                        TacoTipConfig.character_gs_offset_y = ofy - L["CHARACTER_FRAME_GS_TITLE_YPOS"]
                        PersonalGearScore:RefreshPosition()
                        PersonalGearScoreText:RefreshPosition()
                    end)
            end
            PersonalGearScoreText.mover:Show()
        elseif (PersonalGearScoreText.mover) then
            PersonalGearScoreText.mover:Hide()
        end
    else
        PersonalGearScore:Hide()
        PersonalGearScoreText:Hide()
        local gsHit = rawget(PersonalGearScore, "hoverHit") --[[@as Frame?]]
        if (gsHit and gsHit.Hide) then gsHit:Hide() end
        if (PersonalGearScoreText.mover) then
            PersonalGearScoreText.mover:Hide()
        end
    end
    if (TacoTipConfig.show_avg_ilvl) then
        PersonalAvgItemLvl:SetText(MyAverageScore);
        PersonalAvgItemLvl:SetTextColor(r, g, b, 1)
        PersonalAvgItemLvl:Show()
        PersonalAvgItemLvlText:Show()
        local ilvlHit = rawget(PersonalAvgItemLvl, "hoverHit") --[[@as Frame?]]
        if (ilvlHit) then
            if (TacoTipConfig.unlock_info_position) then
                if (ilvlHit.Hide) then ilvlHit:Hide() end
            elseif (ilvlHit.Show) then
                ilvlHit:Show()
            end
        end
        if (TacoTipConfig.unlock_info_position) then
            if (not PersonalAvgItemLvlText.mover) then
                PersonalAvgItemLvlText.mover = CreateMover(PaperDollFrame, PersonalAvgItemLvl, PersonalAvgItemLvlText,
                    function(ofx, ofy)
                        TacoTipConfig.character_ilvl_offset_x = ofx - L["CHARACTER_FRAME_ILVL_TITLE_XPOS"]
                        TacoTipConfig.character_ilvl_offset_y = ofy - L["CHARACTER_FRAME_ILVL_TITLE_YPOS"]
                        PersonalAvgItemLvl:RefreshPosition()
                        PersonalAvgItemLvlText:RefreshPosition()
                    end)
            end
            PersonalAvgItemLvlText.mover:Show()
        elseif (PersonalAvgItemLvlText.mover) then
            PersonalAvgItemLvlText.mover:Hide()
        end
    else
        PersonalAvgItemLvl:Hide()
        PersonalAvgItemLvlText:Hide()
        local ilvlHit = rawget(PersonalAvgItemLvl, "hoverHit") --[[@as Frame?]]
        if (ilvlHit and ilvlHit.Hide) then ilvlHit:Hide() end
        if (PersonalAvgItemLvlText.mover) then
            PersonalAvgItemLvlText.mover:Hide()
        end
    end
end

-- Blizzard's own InspectGuildFrame has an unguarded nil. Verified on
-- origin/live, Interface/AddOns/Blizzard_InspectUI/Mainline/InspectGuildFrame.lua:
--
--   local guildPoints, guildNumMembers, guildName, guildRealmName =
--       C_PaperDollInfo.GetInspectGuildInfo(InspectFrame.unit)
--   InspectGuildFrame.guildRealmName:SetFormattedText(INSPECT_GUILD_REALM, guildRealmName)
--   if (guildFactionName and guildNumMembers) then   <-- these two ARE guarded
--
-- guildRealmName is nil for any player with no guild, and SetFormattedText
-- raises on a nil argument, so the frame dies mid-update and the inspected
-- player renders blank. This is a Blizzard defect, not ours -- vanilla Retail
-- does it too -- but the addon inspects on hover, so it fires far more often
-- than a player would otherwise meet it.
--
-- Only the modern global form is wrapped. The Classic clients reach the same
-- frame through the Cata branch, whose Update guards every value it formats,
-- so there is nothing to fix there and nothing here should pretend otherwise.
local function guardBlizzardInspectGuildFrame()
    if (not isRetail and not isForever) then return false end
    local update = rawget(_G, "InspectGuildFrame_Update") --[[@as function?]]
    if (type(update) ~= "function") then return false end
    if (rawget(_G, "_tacoTipInspectGuildGuarded")) then return true end
    rawset(_G, "_tacoTipInspectGuildGuarded", true)
    rawset(_G, "InspectGuildFrame_Update", function(...)
        -- Deliberately narrow: the frame's own guild block is the only thing
        -- that throws, and it throwing must not cost the player the rest of
        -- their inspect.
        pcall(update, ...)
    end)
    return true
end

---@return boolean
function TT:InitInspectFrame()
    guardBlizzardInspectGuildFrame()
    InspectModelFrame:CreateFontString("InspectGearScore")
    TT.SetFrameLocaleFont(InspectGearScore, L["INSPECT_FRAME_GS_VALUE_FONT"], L["INSPECT_FRAME_GS_VALUE_FONT_SIZE"])
    InspectGearScore:SetText("0")
    rawset(InspectGearScore, "RefreshPosition", function()
        InspectGearScore:SetPoint("BOTTOMLEFT", InspectPaperDollFrame, "BOTTOMLEFT",
            L["INSPECT_FRAME_GS_VALUE_XPOS"] + (TacoTipConfig.inspect_gs_offset_x or 0),
            L["INSPECT_FRAME_GS_VALUE_YPOS"] + (TacoTipConfig.inspect_gs_offset_y or 0))
    end)
    InspectGearScore:RefreshPosition()

    InspectModelFrame:CreateFontString("InspectGearScoreText")
    TT.SetFrameLocaleFont(InspectGearScoreText, L["INSPECT_FRAME_GS_TITLE_FONT"], L["INSPECT_FRAME_GS_TITLE_FONT_SIZE"])
    InspectGearScoreText:SetText("GearScore")
    rawset(InspectGearScoreText, "RefreshPosition", function()
        InspectGearScoreText:SetPoint("BOTTOMLEFT", InspectPaperDollFrame, "BOTTOMLEFT",
            L["INSPECT_FRAME_GS_TITLE_XPOS"] + (TacoTipConfig.inspect_gs_offset_x or 0),
            L["INSPECT_FRAME_GS_TITLE_YPOS"] + (TacoTipConfig.inspect_gs_offset_y or 0))
    end)
    InspectGearScoreText:RefreshPosition()

    InspectModelFrame:CreateFontString("InspectAvgItemLvl")
    TT.SetFrameLocaleFont(InspectAvgItemLvl, L["INSPECT_FRAME_ILVL_VALUE_FONT"], L["INSPECT_FRAME_ILVL_VALUE_FONT_SIZE"])
    InspectAvgItemLvl:SetText("0")
    rawset(InspectAvgItemLvl, "RefreshPosition", function()
        InspectAvgItemLvl:SetPoint("BOTTOMLEFT", InspectPaperDollFrame, "BOTTOMLEFT",
            L["INSPECT_FRAME_ILVL_VALUE_XPOS"] + (TacoTipConfig.inspect_ilvl_offset_x or 0),
            L["INSPECT_FRAME_ILVL_VALUE_YPOS"] + (TacoTipConfig.inspect_ilvl_offset_y or 0))
    end)
    InspectAvgItemLvl:RefreshPosition()

    InspectModelFrame:CreateFontString("InspectAvgItemLvlText")
    TT.SetFrameLocaleFont(InspectAvgItemLvlText, L["INSPECT_FRAME_ILVL_TITLE_FONT"], L["INSPECT_FRAME_ILVL_TITLE_FONT_SIZE"])
    InspectAvgItemLvlText:SetText("iLvl")
    rawset(InspectAvgItemLvlText, "RefreshPosition", function()
        InspectAvgItemLvlText:SetPoint("BOTTOMLEFT", InspectPaperDollFrame, "BOTTOMLEFT",
            L["INSPECT_FRAME_ILVL_TITLE_XPOS"] + (TacoTipConfig.inspect_ilvl_offset_x or 0),
            L["INSPECT_FRAME_ILVL_TITLE_YPOS"] + (TacoTipConfig.inspect_ilvl_offset_y or 0))
    end)
    InspectAvgItemLvlText:RefreshPosition()

    InspectPaperDollFrame:HookScript("OnShow", TT.RefreshInspectFrame)
    InspectFrame:HookScript("OnHide", function()
        InspectGearScore:Hide()
        InspectAvgItemLvl:Hide()
        InspectGearScoreText:Hide()
        InspectAvgItemLvlText:Hide()
    end)
    return true
end

function TT:RefreshInspectFrame()
    if (InCombatLockdown()) then
        return
    end
    local initInspectFrame = TT.InitInspectFrame
    if (initInspectFrame) then
        if (not InspectModelFrame or not InspectPaperDollFrame) then
            return
        end
        if (not initInspectFrame(TT)) then
            return
        end
        TT.InitInspectFrame = nil
    end
    local inspect_gs, inspect_avg, r, g, b = 0, 0, 0, 0, 0
    local iUnit = (InspectFrame and InspectFrame.unit) --[[@as string?]]
    if ((TacoTipConfig.show_gs_character or TacoTipConfig.show_avg_ilvl)
            and type(iUnit) == "string" and not isSecretValue(iUnit) and iUnit ~= "") then
        inspect_gs, inspect_avg = GearScore:GetScore(iUnit)
        r, g, b = GearScore:GetQuality(inspect_gs)
    end
    if (TacoTipConfig.show_gs_character) then
        InspectGearScore:SetText(inspect_gs);
        InspectGearScore:SetTextColor(r, g, b, 1)
        InspectGearScore:Show()
        InspectGearScoreText:Show()
        if (TacoTipConfig.unlock_info_position) then
            if (not InspectGearScoreText.mover) then
                InspectGearScoreText.mover = CreateMover(InspectPaperDollFrame, InspectGearScore, InspectGearScoreText,
                    function(ofx, ofy)
                        TacoTipConfig.inspect_gs_offset_x = ofx - L["INSPECT_FRAME_GS_TITLE_XPOS"]
                        TacoTipConfig.inspect_gs_offset_y = ofy - L["INSPECT_FRAME_GS_TITLE_YPOS"]
                        InspectGearScore:RefreshPosition()
                        InspectGearScoreText:RefreshPosition()
                    end)
            end
            InspectGearScoreText.mover:Show()
        elseif (InspectGearScoreText.mover) then
            InspectGearScoreText.mover:Hide()
        end
    else
        InspectGearScore:Hide()
        InspectGearScoreText:Hide()
        if (InspectGearScoreText.mover) then
            InspectGearScoreText.mover:Hide()
        end
    end
    if (TacoTipConfig.show_avg_ilvl) then
        InspectAvgItemLvl:SetText(inspect_avg);
        InspectAvgItemLvl:SetTextColor(r, g, b, 1)
        InspectAvgItemLvl:Show()
        InspectAvgItemLvlText:Show()
        if (TacoTipConfig.unlock_info_position) then
            if (not InspectAvgItemLvlText.mover) then
                InspectAvgItemLvlText.mover = CreateMover(InspectPaperDollFrame, InspectAvgItemLvl, InspectAvgItemLvlText,
                    function(ofx, ofy)
                        TacoTipConfig.inspect_ilvl_offset_x = ofx - L["INSPECT_FRAME_ILVL_TITLE_XPOS"]
                        TacoTipConfig.inspect_ilvl_offset_y = ofy - L["INSPECT_FRAME_ILVL_TITLE_YPOS"]
                        InspectAvgItemLvl:RefreshPosition()
                        InspectAvgItemLvlText:RefreshPosition()
                    end)
            end
            InspectAvgItemLvlText.mover:Show()
        elseif (InspectAvgItemLvlText.mover) then
            InspectAvgItemLvlText.mover:Hide()
        end
    else
        InspectAvgItemLvl:Hide()
        InspectAvgItemLvlText:Hide()
        if (InspectAvgItemLvlText.mover) then
            InspectAvgItemLvlText.mover:Hide()
        end
    end
end

---@return (ScriptRegion|Frame)?
function TT:GetMouseFocus()
    if (GetMouseFoci) then
        local frames = GetMouseFoci()
        if (frames and frames[1]) then
            return frames[1]
        end
        return WorldFrame --[[@as Frame]]
    end
    return GetMouseFocus()
end

-- Event counters, for /tt diag.
--
-- The 3D portrait flickered on Retail and WoW Forever and not on the Classic
-- family, only while hovering the player's own character frame. Nothing readable
-- in the source settles it, because every portrait call site is client-agnostic
-- and the candidates are about how OFTEN things run, not what runs. Static
-- reading cannot observe call frequency, so this counts instead.
--
-- Design constraints:
--   * A plain table, not a table with metatable __index -- this file runs on
--     clients as old as 1.15 and the whole point is to avoid raising on the way
--     to a report the player needs.
--   * Incremented with an inline `or 0`, so no per-call function call on a path
--     that fires many times per second.
--   * Never reset, so the numbers mean "since load", which is exactly the window
--     the user needs. Stating the window in the label avoids having to explain it.
--   * Reading them is read-only and cannot perturb what is being measured.
-- ============================================================================
TT.ev = TT.ev or {}

-- ============================================================================
-- Handoff to diagnostics.lua
--
-- /tt diag / /tt report (TT:CollectDiagnostics, TT:PrintDiagnostics,
-- TT:FormatDiagnosticTraces, TT:FormatDiagnosticExport) live in
-- diagnostics.lua, loaded immediately after this file.
--
-- WHY THEY MOVED. Lua 5.1 gives a chunk at most 200 LOCAL variables, and this
-- chunk was at 196 -- four declarations of headroom for the whole addon. The
-- report was 21 functions and 5 constants that only /tt diag ever calls, so it
-- is the safest block to lift out; it is also the least load-critical, which is
-- why the move costs nothing on the tooltip path.
--
-- These five members are the ENTIRE interface between the two files. Nothing in
-- diagnostics.lua reaches a main.lua local that is not listed here; everything
-- else it needs is a client global or re-derived from its own load order.
-- ============================================================================
TT.addOnVersion = addOnVersion
TT.isZoneRowEligibleUnit = isZoneRowEligibleUnit
TT.getUnitZoneName = getUnitZoneName
TT.safeDiagValue = safeDiagValue
TT.getPortraitTraceEntries = getPortraitTraceEntries


-- ============================================================================
-- Handoff to progression.lua (loaded after diagnostics.lua in TacoTip.toc).
-- Keeps main.lua cleanly under Lua 5.1's 200-local chunk ceiling.
-- ============================================================================

---@param self Frame
---@param event string
---@param ... any
local function onEvent(self, event, ...)
    if (event == "PLAYER_EQUIPMENT_CHANGED") then
        -- Self Pawn and GearScore are cached live (no inspect record); a gear
        -- change makes the last scores stale, so drop both before the next render.
        TT._selfPawnMemo = nil
        TT._selfGSMemo = nil
        if (PaperDollFrame and PaperDollFrame:IsShown()) then
            TT:RefreshCharacterFrame()
        end
        if (TT.SchedulePlayerEquipmentEvaluation) then
            TT:SchedulePlayerEquipmentEvaluation(false)
        elseif (TT.EvaluatePlayerEquipment) then
            TT:EvaluatePlayerEquipment(false)
        end
    elseif (event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_TALENT_GROUP_CHANGED"
            or event == "PLAYER_TALENT_UPDATE" or event == "PLAYER_SPECIALIZATION_CHANGED") then
        TT._selfPawnMemo = nil
        if (CI and rawget(CI, "foreverPlayerTalentMemo")) then
            rawset(CI, "foreverPlayerTalentMemo", nil)
        end
        if (TT.RefreshRaidAuditDashboard) then
            TT.RefreshRaidAuditDashboard()
        end
    elseif (event == "PLAYER_REGEN_DISABLED") then
        if (TacoTipConfig and TacoTipConfig.hide_in_combat and not TT:IsCombatModifierDown()
                and GameTooltip and GameTooltip:IsShown()
                and (resolveTooltipUnit(GameTooltip) or getTooltipState(GameTooltip).restrictedUnit)) then
            GameTooltip:Hide()
        end
    elseif (event == "MODIFIER_STATE_CHANGED") then
        local key = ... --[[@as string?]]
        local mod = TacoTipConfig and TacoTipConfig.combat_modifier or "NONE"
        local matchesCombatMod = (mod == "SHIFT" and (key == "LSHIFT" or key == "RSHIFT"))
            or (mod == "CTRL" and (key == "LCTRL" or key == "RCTRL"))
            or (mod == "ALT" and (key == "LALT" or key == "RALT"))
        if (matchesCombatMod and TacoTipConfig and TacoTipConfig.hide_in_combat and InCombatLockdown()) then
            if (TT:IsCombatModifierDown()) then
                if (GameTooltip and safeUnitExists("mouseover")) then
                    local setWorldCursorFn = (rawget(GameTooltip, "SetWorldCursor") or GameTooltip["SetWorldCursor"]) --[[@as function?]]
                    local worldCursorAnchor = _G.Enum and _G.Enum.WorldCursorAnchorType
                        and _G.Enum.WorldCursorAnchorType.Default
                    if (TT:GetMouseFocus() == WorldFrame and type(setWorldCursorFn) == "function"
                            and worldCursorAnchor ~= nil) then
                        pcall(setWorldCursorFn, GameTooltip, worldCursorAnchor)
                    elseif (type(GameTooltip.SetUnit) == "function") then
                        if (type(_G.GameTooltip_SetDefaultAnchor) == "function" and _G.UIParent) then
                            pcall(_G.GameTooltip_SetDefaultAnchor, GameTooltip, _G.UIParent)
                        end
                        pcall(GameTooltip.SetUnit, GameTooltip, "mouseover")
                        if (not GameTooltip:IsShown() and type(GameTooltip.Show) == "function") then
                            pcall(GameTooltip.Show, GameTooltip)
                        end
                    end
                end
            elseif (GameTooltip and GameTooltip:IsShown()
                    and (resolveTooltipUnit(GameTooltip) or getTooltipState(GameTooltip).restrictedUnit)) then
                GameTooltip:Hide()
            end
        end
        if ((key == "LSHIFT" or key == "RSHIFT")
                and not TT:IsShiftWideSuppressed()
                and GameTooltip and GameTooltip:IsShown()
                and (TacoTipConfig.tip_style == 2 or TacoTipConfig.tip_style == 4)) then
            local unit = resolveTooltipUnit(GameTooltip)
            if (unit and safeUnitIsPlayer(unit)) then
                refreshUnitTooltip(unit)
            end
        end
    elseif (event == "UNIT_TARGET") then
        if (GameTooltip and GameTooltip:IsShown() and TacoTipConfig.show_target) then
            local unit = ... --[[@as string?]]
            if (unit) then
                local ttUnit = resolveTooltipUnit(GameTooltip)
                if (ttUnit and safeUnitExists(unit) and safeUnitIsUnit(unit, ttUnit)) then
                    refreshUnitTooltip(ttUnit)
                end
            end
        end
    elseif (event == "ADDON_LOADED") then
        local addon = ... --[[@as string?]]
        if (addon == addOnName) then
            registerSharedMediaCallbacks()
            if (TT.ApplyConfigDefaults) then
                TT:ApplyConfigDefaults(TacoTipConfig)
            end
            if (TT.RestoreRecentInspectCache) then
                TT:RestoreRecentInspectCache()
            end
            if (TT.InitMinimapIcon) then
                TT:InitMinimapIcon()
            end
            if (TT.ApplyTooltipScale) then
                TT:ApplyTooltipScale()
            end
            if (TT.ApplyTooltipStrata) then
                TT:ApplyTooltipStrata(GameTooltip)
            end
            if (TT.EvaluatePlayerEquipment) then
                TT:EvaluatePlayerEquipment(true)
            end
            local prev_version = TacoTipConfig.conf_version
            local first_login = (prev_version ~= addOnVersion)
            if (first_login) then
                TacoTipConfig.conf_version = addOnVersion
                -- One-time migration: pre-1.4.0 installs defaulted progression_chat
                -- and progression_sound to true. Disable them once on upgrade so
                -- existing users get quiet defaults too; future opt-ins persist.
                if (prev_version ~= nil and not TacoTipConfig.progression_quiet_migrated) then
                    TacoTipConfig.progression_chat = false
                    TacoTipConfig.progression_sound = false
                    TacoTipConfig.progression_quiet_migrated = true
                elseif (TacoTipConfig.progression_quiet_migrated == nil) then
                    TacoTipConfig.progression_quiet_migrated = true
                end
                -- Migrate the old default dot position (TOPLEFT, TOPLEFT, 0, 0)
                -- to the new default (BOTTOMRIGHT) on version upgrade so the
                -- green dot moves to the bottom-right corner of the screen.
                if (TacoTipConfig.custom_pos
                        and TacoTipConfig.custom_pos[1] == "TOPLEFT"
                        and TacoTipConfig.custom_pos[2] == "TOPLEFT"
                        and TacoTipConfig.custom_pos[3] == 0
                        and TacoTipConfig.custom_pos[4] == 0) then
                    TacoTipConfig.custom_pos = nil
                end
            end
            -- Sanitize custom_pos: the old GetPoint()-after-drag-stop bug
            -- could have stored {nil, nil, nil, nil} which passes the
            -- "table is not nil" check below but has nil entries that
            -- crash SetPoint.  Clear it if any entry is invalid.
            local p = TacoTipConfig.custom_pos
            if (p) then
                if (type(p) ~= "table" or type(p[1]) ~= "string" or type(p[3]) ~= "number" or type(p[4]) ~= "number") then
                    TacoTipConfig.custom_pos = nil
                end
            end
            if (TacoTipConfig.custom_pos) then
                TacoTip_CustomPosEnable(false)
            end
            if (TacoTipConfig.instant_fade) then
                self:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
                if (GameTooltip and type(GameTooltip.FadeOut) == "function") then
                    Detours:SecureHook(TT, GameTooltip, "FadeOut", function(tooltipFrame)
                        if (tooltipFrame and type(tooltipFrame.Hide) == "function") then
                            tooltipFrame:Hide()
                        end
                    end)
                end
            end
            -- characterFrameHost, not CharacterModelFrame: Retail has no model
            -- frame but does have PaperDollFrame, and the font strings are
            -- parented to it there, so the initial paint applies on all five
            -- clients instead of being skipped on the two that lack the model.
            if (characterFrameHost) then
                TT:RefreshCharacterFrame()
            end
            if (type(TT.InitInspectFrame) == "function" and InspectModelFrame and InspectPaperDollFrame) then
                local okInit, didInit = pcall(TT.InitInspectFrame, TT)
                if (okInit and didInit) then
                    TT.InitInspectFrame = nil
                end
            end
            CAfter(3, function()
                print("|cff59f0dcTacoTip v" ..
                    addOnVersion .. " " .. L["TEXT_HELP_WELCOME"] .. " (Type |cffffb81c/tt|r to open settings dashboard)")
                if (first_login) then
                    print("|cff59f0dcTacoTip:|r " .. L["TEXT_HELP_FIRST_LOGIN"])
                end
            end)
        elseif (addon == "Blizzard_InspectUI") then
            if (type(TT.InitInspectFrame) == "function" and InspectModelFrame and InspectPaperDollFrame) then
                local okInit, didInit = pcall(TT.InitInspectFrame, TT)
                if (okInit and didInit) then
                    TT.InitInspectFrame = nil
                end
            end
        elseif (addon == "Blizzard_FriendsFrame") then
            if (type(TT.InitFriendsTooltipHooks) == "function") then
                pcall(TT.InitFriendsTooltipHooks)
            end
        elseif (addon == "Blizzard_WorldMap" or addon == "Blizzard_SharedMapDataProviders") then
            if (type(TT.InitWorldMapTooltipHooks) == "function") then
                pcall(TT.InitWorldMapTooltipHooks)
            end
        elseif (addon == "BetterBlizzFrames") then
            suppressBBFColorTooltips()
        end
    elseif (event == "UPDATE_MOUSEOVER_UNIT") then
        if (TacoTipConfig.instant_fade and GameTooltip and GameTooltip:IsShown()
                and TT.tooltipIsMouseoverUnit(GameTooltip)) then
            cancelFadeTimer(GameTooltip)
            local state = getTooltipState(GameTooltip)
            local timer
            if (type(NewTimer) == "function") then
                timer = NewTimer(0, function()
                    if (state.fadeTimer == timer) then
                        state.fadeTimer = nil
                    end
                    safeCall(function()
                        if (TacoTipConfig.instant_fade and not safeUnitExists("mouseover") and GameTooltip
                                and GameTooltip:IsShown() and TT.tooltipIsMouseoverUnit(GameTooltip)) then
                            GameTooltip:Hide()
                        end
                    end)
                end)
                state.fadeTimer = timer
            end
        end
    elseif (event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED") then
        if (TT.ApplyTooltipScale) then
            TT:ApplyTooltipScale()
        end
        if (TT.UpdateMouseAnchorPosition) then
            TT.UpdateMouseAnchorPosition(true)
        end
    elseif (event == "INVENTORY_READY" or event == "TALENTS_READY") then
        if (type(TT.InitInspectFrame) == "function" and InspectModelFrame and InspectPaperDollFrame) then
            local okInit, didInit = pcall(TT.InitInspectFrame, TT)
            if (okInit and didInit) then
                TT.InitInspectFrame = nil
            end
        end
        local guid = (...) --[[@as string?]]
        if (guid and not TT.isSecretValue(guid)) then
            local invData = (CI and type(CI.GetUnitData) == "function") and CI:GetUnitData(guid) or nil
            local rev = invData and invData._itemsRev
            TT._lastItemsRev = TT._lastItemsRev or {}
            TT._lastItemsRevSeq = TT._lastItemsRevSeq or {}
            local prevRev = TT._lastItemsRev[guid]
            local itemsUpdated = (not invData) or (not invData.incomplete) or (rev ~= nil and rev ~= prevRev)
            -- Only reset GearScore retry/memo when committed gear actually completed or
            -- changed; intermediate incomplete cacheUnitData retries must NOT reset the
            -- exponential backoff ladder or spam WarmGearItemData.
            if (event == "INVENTORY_READY" and itemsUpdated) then
                if (rev ~= nil) then
                    if (TT._lastItemsRev[guid] == nil) then
                        TT._lastItemsRevCount = (TT._lastItemsRevCount or 0) + 1
                        if (TT._lastItemsRevCount > GS_SCORE_MEMO_CAP) then
                            local target = math.floor(GS_SCORE_MEMO_CAP / 2)
                            local seqMap = TT._lastItemsRevSeq or {}
                            local evictKeys = {}
                            for k in pairs(TT._lastItemsRev) do
                                evictKeys[#evictKeys + 1] = k
                            end
                            ---@param a string
                            ---@param b string
                            ---@return boolean
                            table.sort(evictKeys, function(a, b)
                                return (seqMap[a] or 0) < (seqMap[b] or 0)
                            end)
                            for i = 1, #evictKeys do
                                if (TT._lastItemsRevCount <= target) then break end
                                local k = evictKeys[i]
                                TT._lastItemsRev[k] = nil
                                seqMap[k] = nil
                                TT._lastItemsRevCount = math.max(TT._lastItemsRevCount - 1, 0)
                            end
                        end
                    end
                    TT._lastItemsRev[guid] = rev
                    TT._lastItemsRevClock = (TT._lastItemsRevClock or 0) + 1
                    TT._lastItemsRevSeq[guid] = TT._lastItemsRevClock
                end
                TT.clearGearScoreRetry(guid)
                TT.clearPawnRetry(guid)
                TT.clearGearScoreMemo(guid)
                local ttUnit = TT.IsTooltipActiveForRefresh(GameTooltip) and resolveTooltipUnit(GameTooltip) or nil
                local isHoveredUnit = (ttUnit ~= nil and TT.safeEquals(TT.safeUnitGUID(ttUnit), guid))
                if (not (TacoTipConfig and TacoTipConfig.show_gs_player)) then
                    TT:WarmGearItemData(guid)
                elseif (not isHoveredUnit and invData and not invData.incomplete
                        and type(TT.WarmGearItemDataPaced) == "function") then
                    TT:WarmGearItemDataPaced(guid)
                end
                if (invData and not invData.incomplete) then
                    TT:SaveRecentInspectEntry(guid)
                    TT._lastRecentSaveGUID = guid
                    TT._lastRecentSaveTime = (type(GetTime) == "function") and GetTime() or 0
                end
            elseif (event == "TALENTS_READY") then
                TT.clearPawnRetry(guid)
                if (invData and not invData.incomplete) then
                    local nowSave = (type(GetTime) == "function") and GetTime() or 0
                    local justSaved = (TT._lastRecentSaveGUID and TT.safeEquals(TT._lastRecentSaveGUID, guid)
                        and TT._lastRecentSaveTime and (nowSave - TT._lastRecentSaveTime) < 0.05)
                    if (not justSaved) then
                        TT:SaveRecentInspectEntry(guid)
                    end
                end
            end
            local ttUnit = TT.IsTooltipActiveForRefresh(GameTooltip) and resolveTooltipUnit(GameTooltip) or nil
            if (ttUnit and TT.safeEquals(TT.safeUnitGUID(ttUnit), guid)) then
                -- The library fires INVENTORY_READY and TALENTS_READY back to back
                -- for ONE completed inspect. Rebuilding on both ran the entire
                -- render twice for identical data -- the gate chain, the whole text
                -- path, and GetScore, which walks 18 item slots and their item
                -- loads. The second of an immediate pair is dropped, keyed on the
                -- GUID with a short window, so a genuine later update still
                -- rebuilds. GetTime is the same monotonic clock the library uses.
                local st = getTooltipState(GameTooltip)
                local now = (type(GetTime) == "function") and GetTime() or 0
                local isCompleteSnapshot = (invData ~= nil and not invData.incomplete)
                local sameRev = (rev == nil or st.inspectRenderRev == rev)
                local duplicate = (st.inspectRenderGUID == guid
                    and st.inspectRenderTime ~= nil
                    and (now - st.inspectRenderTime) < INSPECT_RENDER_COALESCE
                    and sameRev
                    and (st.inspectRenderComplete == true or not isCompleteSnapshot))
                if (not duplicate) then
                    local becameComplete = (isCompleteSnapshot and st.inspectRenderComplete ~= true)
                    st.inspectRenderGUID = guid
                    st.inspectRenderTime = now
                    st.inspectRenderRev = rev
                    st.inspectRenderComplete = isCompleteSnapshot
                    st.lateRefreshPendingGS = (not isCompleteSnapshot) and true or nil
                    TT.schedulePendingUnitRefresh(ttUnit, guid, false, becameComplete)
                end
            elseif (event == "INVENTORY_READY" and invData and not invData.incomplete and invData.items
                    and type(TT.warmBackgroundScoresForGUID) == "function") then
                TT.warmBackgroundScoresForGUID(guid, true)
            end
            if (event == "INVENTORY_READY") then
                if (InspectFrame and InspectFrame:IsShown()) then
                    TT:RefreshInspectFrame()
                end
            end
            if (type(TT.RefreshRaidAuditDashboard) == "function") then
                TT.RefreshRaidAuditDashboard()
            end
        end
    elseif (event == "GROUP_ROSTER_UPDATE") then
        if (type(TT.RefreshRaidAuditDashboard) == "function") then
            TT.RefreshRaidAuditDashboard()
        end
    elseif (event == "GUILD_ROSTER_UPDATE" or event == "PLAYER_GUILD_UPDATE") then
        if (type(TT.RefreshGuildDashboard) == "function") then
            TT.RefreshGuildDashboard()
        end
    elseif (event == "PLAYER_LOGIN") then
        suppressBBFColorTooltips()
        if (TT.SchedulePlayerEquipmentEvaluation) then
            TT:SchedulePlayerEquipmentEvaluation(true)
        elseif (TT.EvaluatePlayerEquipment) then
            TT:EvaluatePlayerEquipment(true)
        end
    elseif (event == "PLAYER_LOGOUT") then
        if (TT.SaveRecentInspectCache) then
            TT:SaveRecentInspectCache()
        end
        if (type(TT.SyncDB) == "table" and type(TT.SyncDB.OnPlayerLogout) == "function") then
            pcall(TT.SyncDB.OnPlayerLogout)
        end
    end
end

do
    local f = CreateFrame("Frame")
    ---@param self Frame
    ---@param event string
    ---@param ... any
    f:SetScript("OnEvent", function(self, event, ...)
        safeCall(onEvent, self, event, ...)
    end)
    f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("MODIFIER_STATE_CHANGED")
    f:RegisterEvent("UNIT_TARGET")
    f:RegisterEvent("ADDON_LOADED")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    pcall(f.RegisterEvent, f, "GUILD_ROSTER_UPDATE")
    pcall(f.RegisterEvent, f, "PLAYER_GUILD_UPDATE")
    pcall(f.RegisterEvent, f, "UI_SCALE_CHANGED")
    pcall(f.RegisterEvent, f, "DISPLAY_SIZE_CHANGED")
    pcall(f.RegisterEvent, f, "TRAIT_CONFIG_UPDATED")
    pcall(f.RegisterEvent, f, "ACTIVE_TALENT_GROUP_CHANGED")
    pcall(f.RegisterEvent, f, "PLAYER_TALENT_UPDATE")
    pcall(f.RegisterEvent, f, "PLAYER_SPECIALIZATION_CHANGED")
    CI.RegisterCallback(addOnName, "INVENTORY_READY", function(...) return safeCall(onEvent, f, ...) end)
    CI.RegisterCallback(addOnName, "TALENTS_READY", function(...) return safeCall(onEvent, f, ...) end)
    TT.frame = f
end

do
    local LDB_ICON_PATH = "Interface\\AddOns\\" .. tostring(addOnName or "TacoTip") .. "\\logo.tga"

    local function ensureMinimapTable()
        if (type(TacoTipConfig) ~= "table") then
            TacoTipConfig = {}
        end
        if (type(TacoTipConfig.minimap) ~= "table") then
            TacoTipConfig.minimap = {}
        end
        local hideFlag = (TacoTipConfig.show_minimap == false)
        TacoTipConfig.minimap.hide = hideFlag
        return TacoTipConfig.minimap
    end

    ---@return table?, table?
    local function getLibs()
        if (type(LibStub) == "table" and type(LibStub.GetLibrary) == "function") then
            local okLdb, ldb = pcall(LibStub.GetLibrary, LibStub, "LibDataBroker-1.1", true)
            local okIcon, icon = pcall(LibStub.GetLibrary, LibStub, "LibDBIcon-1.0", true)
            return ((okLdb and type(ldb) == "table") and ldb or nil) --[[@as table?]],
                ((okIcon and type(icon) == "table") and icon or nil) --[[@as table?]]
        elseif (type(LibStub) == "function") then
            local okLdb, ldb = pcall(LibStub, "LibDataBroker-1.1", true)
            local okIcon, icon = pcall(LibStub, "LibDBIcon-1.0", true)
            return ((okLdb and type(ldb) == "table") and ldb or nil) --[[@as table?]],
                ((okIcon and type(icon) == "table") and icon or nil) --[[@as table?]]
        end
        return nil, nil
    end

    ---@return boolean
    function TT:InitMinimapIcon()
        local ldb, icon = getLibs()
        if (not ldb or not icon) then
            return false
        end
        local db = ensureMinimapTable()
        local obj = ldb:GetDataObjectByName("TacoTip") --[[@as table?]]
        if (not obj) then
            obj = ldb:NewDataObject("TacoTip", {
                type = "launcher",
                text = "TacoTip",
                icon = LDB_ICON_PATH,
                OnClick = function(...)
                    local button = select(2, ...) --[[@as string?]]
                    if (button == "RightButton") then
                        if (TT.ShowStandaloneDashboard) then
                            pcall(TT.ShowStandaloneDashboard, TT, "diagnostics")
                        end
                    elseif (IsShiftKeyDown and IsShiftKeyDown()) then
                        if (SlashCmdList and type(SlashCmdList.TACOTIP) == "function") then
                            pcall(SlashCmdList.TACOTIP, "custom")
                        end
                    else
                        if (TT.ToggleStandaloneDashboard) then
                            pcall(TT.ToggleStandaloneDashboard, TT)
                        end
                    end
                end,
                ---@param tooltip GameTooltip?
                OnTooltipShow = function(tooltip)
                    if (not tooltip or type(tooltip.AddLine) ~= "function") then
                        return
                    end
                    local clientTag = (CI and CI.GetClientLabel and CI:GetClientLabel()) or "WoW"
                    tooltip:AddLine(string.format("|cff59f0dcTacoTip|r |cffffb81cv%s|r",
                        tostring(addOnVersion or "1.4.3")))
                    tooltip:AddLine("|cff9ca3af" .. tostring(clientTag) .. "|r", 0.7, 0.72, 0.75)
                    if (TT.GetPlayerProgression) then
                        local okProg, rec = pcall(TT.GetPlayerProgression, TT)
                        if (okProg and type(rec) == "table" and (tonumber(rec.currentScore) or 0) > 0) then
                            local gs = math.floor((tonumber(rec.currentScore) or 0) + 0.5)
                            local ilvl = tonumber(rec.avgItemLevel) or 0
                            local tierInfo = (TT.GetGearLevelInfo and TT:GetGearLevelInfo(gs)) --[[@as table?]]
                            local tierStr = (tierInfo and tierInfo.title) and
                                (" |cff" .. (tierInfo.tierColorHex or "b4e634") .. "[" .. tierInfo.title .. "]|r") or ""
                            tooltip:AddLine(" ")
                            if (tooltip.AddDoubleLine) then
                                tooltip:AddDoubleLine("GearScore", string.format("|cffffb81c%d|r%s", gs, tierStr), 0.78,
                                    0.80, 0.84, 1, 1, 1)
                                if (ilvl > 0) then
                                    tooltip:AddDoubleLine("Avg Item Level", string.format("%.1f", ilvl), 0.78, 0.80, 0.84,
                                        0.85, 0.92, 0.98)
                                end
                            else
                                tooltip:AddLine(string.format("GearScore: %d (iLvl %.1f)", gs, ilvl))
                            end
                        end
                    end
                    tooltip:AddLine(" ")
                    tooltip:AddLine("|cffffb81cLeft-Click:|r Open Settings Dashboard", 0.9, 0.9, 0.9)
                    tooltip:AddLine("|cffffb81cRight-Click:|r Open Diagnostics", 0.9, 0.9, 0.9)
                    tooltip:AddLine("|cffffb81cShift-Left-Click:|r Toggle Tooltip Mover", 0.9, 0.9, 0.9)
                    tooltip:AddLine("|cffffb81cDrag:|r Move Minimap Button", 0.75, 0.75, 0.75)
                end,
            })
        end
        if (not icon:IsRegistered("TacoTip")) then
            icon:Register("TacoTip", obj, db)
        else
            icon:Refresh("TacoTip", db)
        end
        return true
    end

    ---@param shown boolean?
    ---@return boolean
    function TT:SetMinimapIconShown(shown)
        local isShown = (shown ~= false)
        if (type(TacoTipConfig) == "table") then
            TacoTipConfig.show_minimap = isShown
        end
        local db = ensureMinimapTable()
        local _, icon = getLibs()
        if (not icon) then
            return false
        end
        if (not icon:IsRegistered("TacoTip")) then
            TT:InitMinimapIcon()
        end
        if (icon:IsRegistered("TacoTip")) then
            icon:Refresh("TacoTip", db)
            if (isShown) then
                icon:Show("TacoTip")
            else
                icon:Hide("TacoTip")
            end
        end
        return true
    end
end

stage("mover-defined")

---@param show boolean?
function TacoTip_CustomPosEnable(show)
    if (not TacoTipDragButton) then
        TacoTipDragButton = CreateFrame("Button", nil, UIParent)
        TacoTipDragButton:SetFrameStrata("TOOLTIP")
        TacoTipDragButton:SetFrameLevel(999)
        TacoTipDragButton:EnableMouse(true)
        TacoTipDragButton:SetMovable(true)
        TacoTipDragButton:SetUserPlaced(false)
        TacoTipDragButton:SetClampedToScreen(true)
        TacoTipDragButton:SetSize(32, 32)
        TacoTipDragButton:SetNormalTexture("Interface\\MINIMAP\\TempleofKotmogu_ball_green")
        local pos = TacoTipConfig.custom_pos or getDefaultTooltipMoverPosition()
        -- Safety: corrupted custom_pos (nil entries from old GetPoint bug)
        -- would crash SetPoint.  Fall back to default if invalid.
        if (type(pos[1]) ~= "string" or type(pos[2]) ~= "string") then
            pos = getDefaultTooltipMoverPosition()
        end
        local point = tostring(pos[1] or "BOTTOMRIGHT")
        local relPoint = tostring(pos[2] or "BOTTOMRIGHT")
        local xOfs = tonumber(pos[3]) or 0
        local yOfs = tonumber(pos[4]) or 0
        TacoTipDragButton:SetPoint(point, UIParent, relPoint, xOfs, yOfs)
        TacoTipDragButton:RegisterForDrag("LeftButton")
        TacoTipDragButton:RegisterForClicks("MiddleButtonUp", "RightButtonUp")
        ---@param self TacoTipDragButtonFrame
        local function onDragButtonDragStop(self)
            self:SetScript("OnUpdate", nil)
            self:StopMovingOrSizing()
            -- GetPoint() is unreliable after StopMovingOrSizing() — WoW's
            -- drag system leaves the frame's anchor state in an intermediate
            -- state where GetPoint() can return nil anchor values.  Use
            -- pixel-position getters relative to UIParent's BOTTOMLEFT origin
            -- (the WoW screen coordinate origin) instead.
            local left = self:GetLeft()
            local bottom = self:GetBottom()
            if (left and bottom) then
                if (TT and TT.SnapToPixel) then
                    left = TT:SnapToPixel(left, UIParent)
                    bottom = TT:SnapToPixel(bottom, UIParent)
                end
                TacoTipConfig.custom_pos = { "BOTTOMLEFT", "BOTTOMLEFT", left, bottom }
            else
                TacoTipConfig.custom_pos = getDefaultTooltipMoverPosition()
            end
            syncTooltipMoverPosition(true, self)
            refreshOptionsUI()
        end
        ---@param self TacoTipDragButtonFrame
        ---@param button string?
        ---@param down boolean?
        local function onDragButtonClick(self, button, down)
            if (down) then
                return
            end
            if (button == "MiddleButton") then
                if (TacoTipConfig.custom_anchor == "TOPRIGHT") then
                    TacoTipConfig.custom_anchor = "BOTTOMRIGHT"
                elseif (TacoTipConfig.custom_anchor == "BOTTOMRIGHT") then
                    TacoTipConfig.custom_anchor = "BOTTOMLEFT"
                elseif (TacoTipConfig.custom_anchor == "BOTTOMLEFT") then
                    TacoTipConfig.custom_anchor = "CENTER"
                elseif (TacoTipConfig.custom_anchor == "CENTER") then
                    TacoTipConfig.custom_anchor = "TOPLEFT"
                else
                    TacoTipConfig.custom_anchor = "TOPRIGHT"
                end
                self:ShowExample()
                refreshOptionsUI()
            elseif (button == "RightButton") then
                rawset(StaticPopupDialogs, "_TacoTipDragButtonConfirm_",
                    {
                        ["whileDead"] = 1,
                        ["hideOnEscape"] = 1,
                        ["timeout"] = 0,
                        ["exclusive"] = 1,
                        ["enterClicksFirstButton"] = 1,
                        ["text"] = L["TEXT_DLG_CUSTOM_POS_CONFIRM"],
                        ["button1"] = SAVE,
                        ["button2"] = CANCEL,
                        ["button3"] = RESET,
                        ["OnAccept"] = function() self:_Save() end,
                        ["OnAlt"] = function() self:_ResetPosition() end
                    })
                StaticPopup_Show("_TacoTipDragButtonConfirm_")
            end
        end
        ---@param self TacoTipDragButtonFrame
        local function onDragButtonShow(self)
            if (self.ticker) then
                self.ticker:Cancel()
                self.ticker = nil
            end
            local function onMoverTick()
                self:ShowExample()
            end
            if (type(NewTicker) == "function") then
                self.ticker = NewTicker(1, function(...)
                    safeCall(onMoverTick, ...)
                end)
            end
            ---@param tooltipFrame GameTooltip?
            local function onMoverGameTooltipShow(tooltipFrame)
                if (self:IsShown()) then
                    local shownUnit = resolveTooltipUnit(tooltipFrame)
                    if (not shownUnit or not safeUnitIsUnit(shownUnit, "player")) then
                        self:ShowExample()
                    end
                end
            end
            ---@param tooltipFrame GameTooltip?
            local function onMoverGameTooltipHide(tooltipFrame)
                if ((not tooltipFrame or tooltipFrame == GameTooltip) and self:IsShown()) then
                    self:ShowExample()
                end
            end
            ---@param tooltipFrame GameTooltip?
            ---@param ... any
            Detours:ScriptHook(TT, GameTooltip, "OnShow", function(tooltipFrame, ...)
                return safeCall(onMoverGameTooltipShow, tooltipFrame, ...)
            end)
            ---@param tooltipFrame GameTooltip?
            ---@param ... any
            Detours:ScriptHook(TT, GameTooltip, "OnHide", function(tooltipFrame, ...)
                return safeCall(onMoverGameTooltipHide, tooltipFrame, ...)
            end)
            self:ShowExample()
            print("|cff59f0dcTacoTip:|r " .. L["TEXT_HELP_MOVER_SHOWN"])
        end
        ---@param self TacoTipDragButtonFrame
        local function onDragButtonHide(self)
            if (self.ticker) then
                self.ticker:Cancel()
            end
            Detours:ScriptUnhook(TT, GameTooltip, "OnShow")
            Detours:ScriptUnhook(TT, GameTooltip, "OnHide")
        end
        TacoTipDragButton:SetScript("OnDragStart", function(self, ...)
            return safeCall(function()
                self:StartMoving()
                self:SetScript("OnUpdate", function()
                    if (not GameTooltip or not GameTooltip:IsShown()) then
                        return
                    end
                    if (not TacoTipConfig.custom_pos) then
                        TacoTipConfig.custom_pos = getDefaultTooltipMoverPosition()
                    end
                    local anchorPoint = TacoTipConfig.custom_anchor or "TOPLEFT"
                    GameTooltip:ClearAllPoints()
                    GameTooltip:SetPoint(anchorPoint, self, anchorPoint)
                end)
            end, ...)
        end)
        TacoTipDragButton:SetScript("OnDragStop", function(self, ...)
            return safeCall(onDragButtonDragStop, self, ...)
        end)
        TacoTipDragButton:SetScript("OnClick", function(self, button, down, ...)
            return safeCall(onDragButtonClick, self, button, down, ...)
        end)
        TacoTipDragButton:SetScript("OnShow", function(self, ...)
            return safeCall(onDragButtonShow, self, ...)
        end)
        TacoTipDragButton:SetScript("OnHide", function(self, ...)
            return safeCall(onDragButtonHide, self, ...)
        end)
        ---@param self TacoTipDragButtonFrame
        rawset(TacoTipDragButton, "ShowExample", function(self)
            -- Never replace a live unit-frame tooltip with the mover example.
            -- UnitFrame_UpdateTooltip makes the frame the GameTooltip owner, and
            -- the client re-drives it only while that owner is set. SetOwner
            -- below would freeze the unit tooltip on the cached example rows --
            -- the player/pet text the operator sees before Save.
            local owner = (GameTooltip and type(GameTooltip.GetOwner) == "function")
                and GameTooltip:GetOwner() or nil
            if (owner and owner.unit and GameTooltip:IsShown()) then
                return
            end
            -- When custom_pos is set, the GameTooltip is already anchored
            -- to TacoTipDragButton (a UIParent child) via the hook at
            -- line 1244.  Calling GameTooltip_SetDefaultAnchor here to
            -- re-anchor to UIParent creates a circular anchor family
            -- (GameTooltip → TacoTipDragButton → UIParent tries to
            -- become GameTooltip → UIParent while still in the drag
            -- button's tree), which Blizzard rejects as a family cycle.
            -- Anchor directly to the drag button instead.
            if (TacoTipConfig.custom_pos) then
                GameTooltip:SetOwner(self, "ANCHOR_NONE")
                GameTooltip:ClearAllPoints()
                local anchorPoint = TacoTipConfig.custom_anchor or "TOPLEFT"
                GameTooltip:SetPoint(anchorPoint, self, anchorPoint)
            elseif (GameTooltip_SetDefaultAnchor) then
                GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
            end
            GameTooltip:SetUnit("player")
            GameTooltip:AddDoubleLine(L["Left-Click"], L["Drag to Move"], 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Middle-Click"], L["Change Anchor"], 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Right-Click"], L["Save Position"], 1, 1, 1)
            GameTooltip:Show()
        end)

        ---@param self TacoTipDragButtonFrame
        rawset(TacoTipDragButton, "_Enable", function(self)
            local customPositionCheck = _G.TacoTipOptCheckBoxCustomPosition --[[@as CheckButton?]]
            local moverButton = _G.TacoTipOptButtonMover --[[@as Button?]]
            local anchorMouseCheck = _G.TacoTipOptCheckBoxAnchorMouse --[[@as (CheckButton|{ SetDisabled: fun(self: CheckButton, disabled: boolean) })?]]
            local anchorMouseWorldCheck = _G.TacoTipOptCheckBoxAnchorMouseWorld --[[@as (CheckButton|{ SetDisabled: fun(self: CheckButton, disabled: boolean) })?]]
            if (not TacoTipConfig.custom_pos) then
                TacoTipConfig.custom_pos = getDefaultTooltipMoverPosition()
                TacoTipConfig.custom_anchor = "TOPLEFT"
                print("|cff59f0dcTacoTip:|r " .. L["Custom tooltip position enabled."])
            end
            if (not TacoTipConfig.custom_anchor) then
                TacoTipConfig.custom_anchor = "TOPLEFT"
            end
            syncTooltipMoverPosition(false, self)
            if (customPositionCheck) then
                customPositionCheck:SetChecked(true)
            end
            if (moverButton) then
                setButtonEnabled(moverButton, true)
            end
            if (anchorMouseCheck) then
                anchorMouseCheck:SetChecked(false)
                anchorMouseCheck:SetDisabled(true)
            end
            if (anchorMouseWorldCheck) then
                anchorMouseWorldCheck:SetDisabled(true)
            end
            TacoTipConfig.anchor_mouse = false
            refreshOptionsUI()
        end)

        ---@param self TacoTipDragButtonFrame
        rawset(TacoTipDragButton, "_Save", function(self)
            syncTooltipMoverPosition(false, self)
            GameTooltip:EnableMouse(false)
            self:Hide()
            print("|cff59f0dcTacoTip:|r " .. L["TEXT_HELP_MOVER_SAVED"])
            refreshOptionsUI()
        end)

        ---@param self TacoTipDragButtonFrame
        rawset(TacoTipDragButton, "_ResetPosition", function(self)
            TacoTipConfig.custom_pos = getDefaultTooltipMoverPosition()
            syncTooltipMoverPosition(true, self)
            refreshOptionsUI()
        end)

        ---@param self TacoTipDragButtonFrame
        ---@param preserveAnchor boolean?
        rawset(TacoTipDragButton, "_Disable", function(self, preserveAnchor)
            local customPositionCheck = _G.TacoTipOptCheckBoxCustomPosition --[[@as CheckButton?]]
            local moverButton = _G.TacoTipOptButtonMover --[[@as Button?]]
            local anchorMouseCheck = _G.TacoTipOptCheckBoxAnchorMouse --[[@as (CheckButton|{ SetDisabled: fun(self: CheckButton, disabled: boolean) })?]]
            self:Hide()
            GameTooltip:Hide()
            GameTooltip:ClearAllPoints()
            if (TacoTipConfig.custom_pos) then
                print("|cff59f0dcTacoTip:|r " .. L["Custom tooltip position disabled."])
            end
            if (customPositionCheck) then
                customPositionCheck:SetChecked(false)
            end
            if (moverButton) then
                setButtonEnabled(moverButton, true)
            end
            if (anchorMouseCheck) then
                anchorMouseCheck:SetDisabled(false)
            end
            TacoTipConfig.custom_pos = nil
            if (not preserveAnchor) then
                TacoTipConfig.custom_anchor = nil
            end
            refreshOptionsUI()
        end)

        TacoTipDragButton:Hide()
    end
    local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame]]
    dragBtn:_Enable()
    if (show) then
        TacoTipDragButton:Show()
    else
        TacoTipDragButton:Hide()
    end
end

-- Slash commands are NOT registered here, and must never be.
--
-- They already exist. gearscore.lua installs an early bootstrap handler behind a
-- guard; options.lua loads later and deliberately replaces it with the final
-- handler, which owns custom / save / default. Anything assigned to
-- SlashCmdList.TACOTIP from THIS file would overwrite that final handler, because
-- main.lua is last in the toc, and the player would silently lose every existing
-- subcommand. The "diag" subcommand therefore lives in options.lua's handler.
--
-- Recorded because the first attempt got this exactly wrong: grepping only
-- main.lua for SLASH_ found nothing, which read as "no slash command is
-- registered anywhere" and led to a duplicate registration being written here.
-- When a symbol is absent from one file, check the others before concluding it
-- does not exist.

-- Loading reached the end of the file. Anything after this point is a runtime
-- problem, not a load-order one.
stage("complete")
TT.LOAD_OK = true
