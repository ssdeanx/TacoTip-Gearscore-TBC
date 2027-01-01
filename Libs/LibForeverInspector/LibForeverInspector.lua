--[[

    LibForeverInspector
    Universal multi-engine inspection & specialization library
    Derived from LibClassicInspector by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions by AcidBomb (MIT License)
    Supports: Classic Era / SoD (1.15.x), TBC Anniversary (2.5.x),
              WotLK (3.4.x / 3.80.x), WoW Forever (1.60.x), and Retail (11.x / 12.x)

    Requires: LibStub, CallbackHandler-1.0
--]]

local MAJOR, MINOR = "LibForeverInspector", 2
assert(LibStub, "LibForeverInspector requires LibStub")
assert(LibStub:GetLibrary("CallbackHandler-1.0", true), "LibForeverInspector requires CallbackHandler-1.0")

---@class LibForeverInspectorCaps
---@field dataPipeline boolean
---@field tooltipUtil boolean
---@field cItemNamespace boolean
---@field legacyItemObject boolean
---@field specializationInspect boolean
---@field talentTabs boolean
---@field settingsPanel boolean
---@field colorPicker boolean

---@class LibForeverInspectorInspectStats
---@field requests integer?
---@field completed integer?
---@field failed integer?
---@field retries integer?
---@field timeouts integer?
---@field skippedRange integer?
---@field skippedCooldown integer?
---@field scanFallback integer?
---@field inspectReadyErrors integer?
---@field suppressed integer?
---@field learnedRange number?
---@field queueLength integer?
---@field pendingUnit string?
---@field pendingGUID string?
---@field pendingDuration number?
---@field cacheCount integer?
---@field staleCount integer?
---@field incompleteCount integer?
---@field [string] any

---@class LibForeverInspectorForeverTree
---@field name string?
---@field icon (number|string)?
---@field points number?

---@class LibForeverInspectorForeverGroupEntry
---@field index integer?
---@field name string?
---@field icon (number|string)?
---@field p1 number?
---@field p2 number?
---@field p3 number?
---@field group number?
---@field primary string?
---@field points number[]?
---@field trees LibForeverInspectorForeverTree[]?

---@class LibForeverInspectorForeverTalentData
---@field active number
---@field entries LibForeverInspectorForeverGroupEntry[]

---@class LibForeverInspectorCacheEntry
---@field items table<integer, string>?
---@field _itemsRev integer?
---@field _itemMixins table<integer, table>?
---@field time number?
---@field savedAt number?
---@field lastAttempt number?
---@field stale boolean?
---@field incomplete boolean?
---@field retryPending boolean?
---@field retryGeneration integer?
---@field retryCount integer?
---@field failedCount integer?
---@field failedUntil number?
---@field talentPoints (table<integer, number[]> | number[])?
---@field activeGroup integer?
---@field specName string?
---@field specIcon (number|string)?
---@field specID integer?
---@field specIndex integer?
---@field specIndexByGroup table<integer, integer>?
---@field achievements number?
---@field foreverTalents LibForeverInspectorForeverTalentData?
---@field name string?
---@field realm string?
---@field class string?
---@field level integer?
---@field faction string?
---@field guild string?

---@class LibForeverInspectorRecentEntry
---@field t number
---@field i table<integer, string>
---@field ir integer?
---@field tp table<integer, number[]>?
---@field ag integer?
---@field sn string?
---@field si (number|string)?
---@field sd integer?
---@field sx integer?
---@field sg table<integer, integer>?
---@field ap number?
---@field ft LibForeverInspectorForeverTalentData?
---@field nm string?
---@field rm string?
---@field cl string?
---@field lv integer?
---@field fa string?
---@field gu string?

---@class LibForeverInspectorQueueItem
---@field guid string
---@field unit string?

---@class LibForeverInspector
---@field callbacks table
---@field cache table<string, LibForeverInspectorCacheEntry>
---@field family string
---@field interfaceVersion integer
---@field caps LibForeverInspectorCaps
---@field spec_table table<string, string[]>
---@field spec_table_localized table<string, string[]>?
---@field inspectStats LibForeverInspectorInspectStats?
---@field inspectRangeLimit table<string, number>?
---@field inspectOutOfRange table<string, { time: number, yards: number?, dist: number? }|boolean|number>?
---@field inspectTimedOut table<string, { time: number, count: integer, untilTime: number? }|number>?
---@field scanEnabled boolean?
---@field scanBudget integer?
---@field scanInterval number?
---@field ScanNearby fun()?
---@field queueTicker FunctionContainer?
---@field scanTicker FunctionContainer?
---@field lastInspectGUID string?
---@field foreverPlayerTalentMemo { time: number, active: integer, data: LibForeverInspectorForeverTalentData? }?
---@field RegisterCallback fun(self: any, eventName: string, method?: function|string, ...: any)
---@field UnregisterCallback fun(self: any, eventName: string)
---@field UnregisterAllCallbacks fun(self: any)
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if (not lib) then return end

-- Alias registration so legacy and modern callers can resolve the inspector.
-- It must never take a name another add-on owns: a real LibClassicInspector
-- already registered by someone else is left exactly as it is (its table and
-- its minor). Publishing unconditionally used to displace that library and
-- relabel its minor as 2, silently handing its callers this port instead.
-- Publishing when the name is free -- or already points at this library, which
-- is what a same-major version bump leaves behind -- keeps the convenience.
if (type(LibStub) == "table") then
    local stubLibs = rawget(LibStub, "libs") --[[@as table<string, LibForeverInspector|table>?]]
    local stubMinors = rawget(LibStub, "minors") --[[@as table<string, integer>?]]
    if (type(stubLibs) == "table") then
        local alias = stubLibs["LibClassicInspector"]
        if (alias == nil or alias == lib) then
            stubLibs["LibClassicInspector"] = lib
            if (type(stubMinors) == "table") then
                stubMinors["LibClassicInspector"] = MINOR
            end
        end
    end
end

-- NOTE: GetNumTalentTabs is deliberately NOT captured into a file-scope local.
-- It is an engine global with real call sites on the classic branches (e.g.
-- Blizzard_FrameXML/Classic/TalentFrameBase_Shared.lua:327) and no definition in
-- Lua anywhere -- in particular it is NOT one of the
-- Blizzard_DeprecatedSpecialization shims (that addon defines GetTalentTabInfo,
-- GetActiveTalentGroup and, per family, GetTalentInfo). It is absent from Forever
-- and Retail entirely. Resolving it at call time keeps this file from latching a
-- nil it cannot recover from.
--
-- GetTalentTabInfo is the sibling shim and used to be resolved the same way. It
-- is no longer read at all: the Classic talent path now sums per-talent `rank`
-- through GetTalentInfo, exactly as the working LibClassicInspector does, which
-- is independent of whether that CVar is set.
---@return (fun(): integer)?
local function getNumTalentTabs()
    return _G.GetNumTalentTabs
end

lib.callbacks = lib.callbacks or LibStub("CallbackHandler-1.0"):New(lib)
lib.cache = lib.cache or {}

-- Cache timestamps are UPTIME seconds from GetTime(), not wall-clock time().
--
-- GetTime is present on all five supported clients and, unlike `time()`, it is
-- monotonic: an NTP correction or a timezone change cannot make a 300-second
-- freshness window read as expired, or as not-yet-valid. It also resets on
-- /reload, which is exactly the lifetime of this in-memory cache, so no timestamp
-- ever outlives the data it describes. (The mirror's generated docs carry an entry
-- for it only on Forever/Retail -- the classic branches exercise it as a global,
-- e.g. Blizzard_UIErrorsFrame/Classic/UIErrorsFrame.lua:26 -- so presence is
-- verified by call sites there, not by a doc entry.)
--
-- The `or 0` fallback is self-consistent rather than arbitrary: if GetTime were
-- ever unavailable then cacheUnitData would have stamped entries with 0 too, so
-- freshness compares 0-0 and the cache simply never expires instead of
-- re-inspecting every player on every tick.
---@return number
local function uptimeSeconds()
    return (type(GetTime) == "function") and GetTime() or 0
end

---@alias LibForeverInspectorValue boolean|number|string|table|function|userdata

---@secret-guard v is-secret
---@param v LibForeverInspectorValue?
---@return boolean
local function isSecretValue(v)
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

---@param a LibForeverInspectorValue?
---@param b LibForeverInspectorValue?
---@return boolean
local function rawEquals(a, b)
    return a == b
end

---@param a LibForeverInspectorValue?
---@param b LibForeverInspectorValue?
---@return boolean
local function safeEquals(a, b)
    if (type(a) == "nil" or type(b) == "nil" or isSecretValue(a) or isSecretValue(b)) then
        return false
    end
    local ok, eq = pcall(rawEquals, a, b)
    return ok and eq == true
end

---@param unit LibForeverInspectorValue?
---@return string?
local function safeUnitGUID(unit)
    if (type(unit) == "nil" or type(UnitGUID) ~= "function" or isSecretValue(unit)) then return nil end
    ---@cast unit string
    local ok, guid = pcall(UnitGUID, unit)
    -- UnitGUID is documented Nilable; type() answers "is nil" without ever
    -- comparing a value that can also arrive secret.
    if (not ok or type(guid) == "nil" or isSecretValue(guid)) then return nil end
    return guid
end

-- UnitIsUnit is RequiresComparableUnitTokens / SecretWhenUnitComparisonRestricted:
-- in restricted combat its boolean is itself a secret, so `not UnitIsUnit(...)`
-- or `UnitIsUnit(...)` in an `if` is a boolean test on a secret value and throws.
-- The sanctioned pre-check is C_Secrets.CanCompareUnitTokens, which answers
-- without returning a secret. That namespace is a client capability this add-on
-- must not assume -- it never defines or replaces it, so it is feature-detected --
-- and when it is absent the pcall and the strong secret predicate above carry the
-- guard. A comparison that cannot be verified reads as false, matching main.lua's
-- TT.safeUnitIsUnit: the caller then falls through to the GUID checks
-- (safeUnitGUID/safeEquals), which remain authoritative.
---@param unit1 string?
---@param unit2 string?
---@return boolean
local function safeUnitIsUnit(unit1, unit2)
    if (type(unit1) == "nil" or type(unit2) == "nil" or type(UnitIsUnit) ~= "function") then
        return false
    end
    if (isSecretValue(unit1) or isSecretValue(unit2)) then
        return false
    end
    local secretsApi = rawget(_G, "C_Secrets") --[[@as table?]]
    local canCompareUnitTokens = type(secretsApi) == "table" and
    rawget(secretsApi, "CanCompareUnitTokens") --[[@as function?]]
    if (type(canCompareUnitTokens) == "function") then
        local compareOk, permitted = pcall(canCompareUnitTokens, unit1, unit2)
        if (not compareOk or isSecretValue(permitted) or permitted == false) then
            return false
        end
    end
    local ok, isUnit = pcall(UnitIsUnit, unit1, unit2)
    if (not ok or isSecretValue(isUnit)) then
        return false
    end
    return isUnit == true
end

-- Unit-query helpers, one per API this library calls with a caller-supplied token.
--
-- WHY EVERY ONE OF THESE EXISTS (verified on origin/forever, 1.60.1.70888):
-- UnitExists, UnitIsPlayer, UnitIsConnected and UnitIsDeadOrGhost each declare
--   SecretArguments = "AllowedWhenUntainted"
-- (UnitDocumentation.lua at each entry). Add-on execution is always tainted, so
-- handing one of them a SECRET unit token is refused outright:
--   bad argument #1 to 'UnitExists' (Usage: local result = UnitExists([unit]).
--   Secret values are only allowed during untainted execution for this argument.)
-- In instance combat / an active encounter a tooltip's own unit token can itself
-- be secret (SecretWhenUnitIdentityRestricted), so a bare call from this path is
-- exactly that error. The rule is: test the token first, never the answer alone.
-- A token the client will not let us query answers false -- the caller then draws
-- no row rather than guessing one.
--
-- Note the asymmetry that makes the argument test mandatory but the RESULT test
-- cheap: these four carry no SecretReturns/SecretWhen on their returns, so the
-- result is a plain bool we can test normally. UnitIsUnit is the opposite case
-- (secret BOOLEAN return) and has its own helper above.
---@param unit string?
---@return boolean
local function safeUnitExists(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitExists) ~= "function") then
        return false
    end
    local ok, exists = pcall(UnitExists, unit)
    if (not ok or isSecretValue(exists)) then
        return false
    end
    return exists == true
end

---@param unit string?
---@return boolean
local function safeUnitIsPlayer(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitIsPlayer) ~= "function") then
        return false
    end
    local ok, isPlayer = pcall(UnitIsPlayer, unit)
    if (not ok or isSecretValue(isPlayer)) then
        return false
    end
    return isPlayer == true
end

---@param unit string?
---@return boolean
local function safeUnitIsConnected(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitIsConnected) ~= "function") then
        return false
    end
    local ok, connected = pcall(UnitIsConnected, unit)
    if (not ok or isSecretValue(connected)) then
        return false
    end
    return connected == true
end

---@param unit string?
---@return boolean
local function safeUnitIsDeadOrGhost(unit)
    if (type(unit) == "nil" or isSecretValue(unit) or type(UnitIsDeadOrGhost) ~= "function") then
        return false
    end
    local ok, dead = pcall(UnitIsDeadOrGhost, unit)
    if (not ok or isSecretValue(dead)) then
        return false
    end
    return dead == true
end

local frame = lib.frame or CreateFrame("Frame")
lib.frame = frame

--------------------------------------------------------------------------
-- Client family detection
--------------------------------------------------------------------------
-- Two independent signals, because neither is sufficient alone.
--
-- 1. WOW_PROJECT_ID. Defined per client and mutually distinct:
--      WOW_PROJECT_MAINLINE                 = 1  (Retail live)
--      WOW_PROJECT_CAMELOT                  = 18 (WoW Forever / Camelot)
--      WOW_PROJECT_CLASSIC                  = 2  (Classic Era / SoD)
--      WOW_PROJECT_BURNING_CRUSADE_CLASSIC  = 5  (TBC Anniversary)
--      WOW_PROJECT_WRATH_CLASSIC            = 11 (WotLK Titanforge)
--    On the Classic clients it is a Lua global assigned by
--    Blizzard_FrameXMLBase/<Family>/Constants.lua; on Retail/Forever it is
--    engine/BNet-defined. Neither side of a comparison may be assumed defined:
--    the constants are NOT universal, so an unguarded compare can be
--    `nil == nil` and true. Every constant below is therefore nil-checked before
--    use; see the guard comment above isClassic/isTBC/isWotlk.
--
--    FOREVER IS CAMELOT, NOT MAINLINE. Earlier notes here (and the Warcraft
--    Wiki's first example) said Forever reports MAINLINE (1). The client source
--    contradicts that:
--      Interface/AddOns/Blizzard_ProjectConstants/Camelot/ProjectConstants.lua:1-2
--        WOW_PROJECT_CAMELOT = 18;
--        WOW_PROJECT_ID     = WOW_PROJECT_CAMELOT;
--    Reading identity from MAINLINE alone therefore makes isMainline FALSE on
--    Forever, and Forever only lands in the right family through the
--    interface-band fallback far below. That fallback needs GetBuildInfo's
--    interface slot to be readable; when it is not, the whole add-on classifies
--    Forever as "unknown" and every isForever branch silently switches off. So
--    the named constant is consulted FIRST and the band is only the fallback.
--
-- 2. The interface version, to split the remaining families. Retail and Forever
--    BOTH document the 4th GetBuildInfo return as interfaceVersion
--    (Blizzard_APIDocumentationGenerated/BuildDocumentation.lua), so that slot is
--    reliable for exactly the two clients that need it. The three Classic
--    branches omit GetBuildInfo from their generated docs entirely and Blizzard's
--    own Classic code reads select(7, GetBuildInfo()) for its build number, so
--    slot 4's type there is not established. Reading both slots and taking
--    whichever is numeric removes the dependency on that unverified layout.
local interfaceVersion = 0
do
    local ret4 = select(4, GetBuildInfo()) --[[@as number?]]
    local ret7 = select(7, GetBuildInfo()) --[[@as string|number|nil]]
    if (type(ret4) == "number") then
        interfaceVersion = ret4
    elseif (type(ret7) == "number") then
        interfaceVersion = ret7
    end
end
local clientBuildMajor = math.floor(interfaceVersion / 10000)

local isMainline, isCamelot, isForever, isRetail, isClassic, isTBC, isWotlk
do
    local WOW_PROJECT_ID = rawget(_G, "WOW_PROJECT_ID") --[[@as integer?]]
    local WOW_PROJECT_MAINLINE = (rawget(_G, "WOW_PROJECT_MAINLINE") or 1) --[[@as integer]]
    local WOW_PROJECT_CLASSIC = rawget(_G, "WOW_PROJECT_CLASSIC") --[[@as integer?]]
    local WOW_PROJECT_BC_CLASSIC = rawget(_G, "WOW_PROJECT_BURNING_CRUSADE_CLASSIC") --[[@as integer?]]
    local WOW_PROJECT_WRATH_CLASSIC = rawget(_G, "WOW_PROJECT_WRATH_CLASSIC") --[[@as integer?]]
    local WOW_PROJECT_CAMELOT = rawget(_G, "WOW_PROJECT_CAMELOT") --[[@as integer?]]

    isMainline = (WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)
    isCamelot = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
    isForever = isCamelot
        or (isMainline and (interfaceVersion >= 16000 and interfaceVersion < 20000))
    isRetail = isMainline and not isForever

    isClassic = (WOW_PROJECT_CLASSIC ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CLASSIC)
    isTBC = (WOW_PROJECT_BC_CLASSIC ~= nil and WOW_PROJECT_ID == WOW_PROJECT_BC_CLASSIC) or (clientBuildMajor == 2)
    isWotlk = (WOW_PROJECT_WRATH_CLASSIC ~= nil and WOW_PROJECT_ID == WOW_PROJECT_WRATH_CLASSIC) or
        (clientBuildMajor == 3)
end

-- Fallbacks for when WOW_PROJECT_ID is unavailable or unrecognised (it is
-- engine-defined on WoW Forever, so it is not verifiable from source there).
-- These only fill gaps; a client already identified above is never reclassified.
if (not (isClassic or isTBC or isWotlk or isForever or isRetail)) then
    if (interfaceVersion >= 16000 and interfaceVersion < 20000) then
        isForever, isRetail = true, false
    elseif (clientBuildMajor == 1) then
        isClassic = true
    elseif (clientBuildMajor == 2) then
        isTBC = true
    elseif (clientBuildMajor == 3) then
        isWotlk = true
    elseif (clientBuildMajor >= 10) then
        isRetail = true
    end
end

local family
if isClassic then
    family = "classicEra"
elseif isTBC then
    family = "tbc"
elseif isWotlk then
    family = "titanforge"
elseif isForever then
    family = "forever"
elseif isRetail then
    family = "retail"
else
    family = "unknown"
end

lib.family = family
lib.interfaceVersion = interfaceVersion

-- Per-tab talent count cap, from the known-good LibClassicInspector.
local MAX_TALENTS_PER_TAB = 31

---@flavor-narrows retail
---@return boolean
function lib:IsRetail()
    return isRetail
end

---@flavor-narrows forever
---@return boolean
function lib:IsForever()
    return isForever
end

---@flavor-narrows classic_era
---@return boolean
function lib:IsClassic()
    return isClassic
end

---@flavor-narrows classic
---@return boolean
function lib:IsTBC()
    return isTBC
end

-- Public LibStub API consumed by companion/external addons.
---@flavor-narrows classic
---@return boolean
function lib:IsAnniversary()
    return isTBC
end

---@return boolean
function lib:IsWotlk()
    return isWotlk
end

-- Public LibStub API consumed by companion/external addons.
---@return boolean
function lib:IsTitanforge()
    return isWotlk
end

-- True when the client matched none of the known families. Consumers that pick
-- a default (e.g. a GearScore bracket) should check this rather than silently
-- inheriting a fallback value for a client nobody has looked at.
---@return boolean
function lib:IsUnknown()
    return (family == "unknown")
end

-- Coarse capability snapshot, resolved once, for consumers that need to branch
-- on behaviour rather than on client identity.
lib.caps = {
    dataPipeline = (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall) and true or false,
    tooltipUtil = (TooltipUtil ~= nil) and true or false,
    cItemNamespace = (C_Item ~= nil) and true or false,
    legacyItemObject = (_G.Item and _G.Item.CreateFromItemLink) and true or false,
    specializationInspect = (C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization) and true or false,
    talentTabs = (getNumTalentTabs() ~= nil) and true or false,
    settingsPanel = (_G.Settings and _G.Settings.RegisterCanvasLayoutCategory) and true or false,
    colorPicker = (_G.ColorPickerFrame ~= nil) and true or false,
}

lib.spec_table = lib.spec_table or {
    ["WARRIOR"] = { "Arms", "Fury", "Protection" },
    ["PALADIN"] = { "Holy", "Protection", "Retribution" },
    ["HUNTER"] = { "Beast Mastery", "Marksmanship", "Survival" },
    ["ROGUE"] = { "Assassination", "Combat", "Subtlety" },
    ["PRIEST"] = { "Discipline", "Holy", "Shadow" },
    ["DEATHKNIGHT"] = { "Blood", "Frost", "Unholy" },
    ["SHAMAN"] = { "Elemental", "Enhancement", "Restoration" },
    ["MAGE"] = { "Arcane", "Fire", "Frost" },
    ["WARLOCK"] = { "Affliction", "Demonology", "Destruction" },
    ["DRUID"] = { "Balance", "Feral Combat", "Restoration" },
    ["MONK"] = { "Brewmaster", "Mistweaver", "Windwalker" },
    ["DEMONHUNTER"] = { "Havoc", "Vengeance" },
    ["EVOKER"] = { "Devastation", "Preservation", "Augmentation" },
}

local CLASS_IDS = {
    ["WARRIOR"] = 1,
    ["PALADIN"] = 2,
    ["HUNTER"] = 3,
    ["ROGUE"] = 4,
    ["PRIEST"] = 5,
    ["DEATHKNIGHT"] = 6,
    ["SHAMAN"] = 7,
    ["MAGE"] = 8,
    ["WARLOCK"] = 9,
    ["MONK"] = 10,
    ["DRUID"] = 11,
    ["DEMONHUNTER"] = 12,
    ["EVOKER"] = 13,
}

local currentLocale = _G.GetLocale and _G.GetLocale() or "enUS"
if (currentLocale == "deDE") then
    lib.spec_table_localized = lib.spec_table_localized or {
        ["WARRIOR"] = { "Waffen", "Furor", "Schutz" },
        ["PALADIN"] = { "Heilig", "Schutz", "Vergeltung" },
        ["HUNTER"] = { "Tierherrschaft", "Treffsicherheit", "\195\156berleben" },
        ["ROGUE"] = { "Meucheln", "Kampf", "T\195\164uschung" },
        ["PRIEST"] = { "Disziplin", "Heilig", "Schatten" },
        ["DEATHKNIGHT"] = { "Blut", "Frost", "Unheilig" },
        ["SHAMAN"] = { "Elementar", "Verst\195\164rkung", "Wiederherstellung" },
        ["MAGE"] = { "Arkan", "Feuer", "Frost" },
        ["WARLOCK"] = { "Gebrechen", "D\195\164monologie", "Zerst\195\182rung" },
        ["DRUID"] = { "Gleichgewicht", "Wildheit", "Wiederherstellung" },
        ["MONK"] = { "Braumeister", "Nebelwirker", "Windl\195\164ufer" },
        ["DEMONHUNTER"] = { "Verw\195\188stung", "Rachsucht" },
        ["EVOKER"] = { "Verheerung", "Bewahrung", "Verst\195\164rkung" },
    }
elseif (currentLocale == "esES") then
    lib.spec_table_localized = lib.spec_table_localized or {
        ["WARRIOR"] = { "Armas", "Furia", "Protecci\195\179n" },
        ["PALADIN"] = { "Sagrado", "Protecci\195\179n", "Reprensi\195\179n" },
        ["HUNTER"] = { "Bestias", "Punter\195\173a", "Supervivencia" },
        ["ROGUE"] = { "Asesinato", "Combate", "Sutileza" },
        ["PRIEST"] = { "Disciplina", "Sagrado", "Sombra" },
        ["DEATHKNIGHT"] = { "Sangre", "Escarcha", "Profano" },
        ["SHAMAN"] = { "Elemental", "Mejora", "Restauraci\195\179n" },
        ["MAGE"] = { "Arcano", "Fuego", "Escarcha" },
        ["WARLOCK"] = { "Aflicci\195\179n", "Demonolog\195\173a", "Destrucci\195\179n" },
        ["DRUID"] = { "Equilibrio", "Combate feral", "Restauraci\195\179n" },
        ["MONK"] = { "Maestro cervecero", "Tejedor de niebla", "Viajero del viento" },
        ["DEMONHUNTER"] = { "Devastaci\195\179n", "Venganza" },
        ["EVOKER"] = { "Devastaci\195\179n", "Preservaci\195\179n", "Aumento" },
    }
elseif (currentLocale == "koKR") then
    lib.spec_table_localized = lib.spec_table_localized or {
        ["WARRIOR"] = { "\235\172\180\234\184\176", "\235\182\132\235\133\184", "\235\176\169\236\150\180" },
        ["PALADIN"] = { "\236\139\160\236\132\177", "\235\179\180\237\152\184", "\236\167\149\235\178\140" },
        ["HUNTER"] = { "\236\149\188\236\136\152", "\236\130\172\234\178\169", "\236\131\157\236\161\180" },
        ["ROGUE"] = { "\236\149\148\236\130\180", "\236\160\132\237\136\172", "\236\158\160\237\150\137" },
        ["PRIEST"] = { "\236\136\152\236\150\145", "\236\139\160\236\132\177", "\236\149\148\237\157\145" },
        ["DEATHKNIGHT"] = { "\237\152\136\234\184\176", "\235\131\137\234\184\176", "\235\182\128\236\160\149" },
        ["SHAMAN"] = { "\236\160\149\234\184\176", "\234\179\160\236\150\145", "\237\154\140\235\179\181" },
        ["MAGE"] = { "\235\185\132\236\160\132", "\237\153\148\236\151\188", "\235\131\137\234\184\176" },
        ["WARLOCK"] = { "\234\179\160\237\134\181", "\236\149\133\235\167\136", "\237\140\140\234\180\180" },
        ["DRUID"] = { "\236\161\176\237\153\148", "\236\149\188\236\132\177", "\237\154\140\235\179\181" },
        ["MONK"] = { "\236\154\145\236\161\176\236\130\172", "\236\154\180\234\180\129\236\130\172", "\237\146\141\236\154\180\236\130\172" },
        ["DEMONHUNTER"] = { "\237\140\140\235\180\180", "\235\179\181\236\136\152" },
        ["EVOKER"] = { "\237\153\169\235\157\128", "\235\179\180\236\161\180", "\236\166\157\234\176\149" },
    }
elseif (currentLocale == "ruRU") then
    lib.spec_table_localized = lib.spec_table_localized or {
        ["WARRIOR"] = { "\208\158\209\128\209\131\208\182\208\184\208\181", "\208\157\208\181\208\184\209\129\209\130\208\190\208\178\209\129\209\130\208\178\208\190", "\208\151\208\176\209\137\208\184\209\130\208\176" },
        ["PALADIN"] = { "\208\161\208\178\208\181\209\130", "\208\151\208\176\209\137\208\184\209\130\208\176", "\208\146\208\190\208\183\208\180\208\176\209\143\208\189\208\184\208\181" },
        ["HUNTER"] = { "\208\159\208\190\208\178\208\181\208\187\208\184\209\130\208\181\208\187\209\140 \208\183\208\178\208\181\209\128\208\181\208\185", "\208\161\209\130\209\128\208\181\208\187\209\140\208\177\208\176", "\208\146\209\139\208\182\208\184\208\178\208\176\208\189\208\184\208\181" },
        ["ROGUE"] = { "\208\155\208\184\208\186\208\178\208\184\208\180\208\176\209\134\208\184\209\143", "\208\145\208\190\208\185", "\208\161\208\186\209\128\209\139\209\130\208\189\208\190\209\129\209\130\209\140" },
        ["PRIEST"] = { "\208\159\208\190\209\129\208\187\209\131\209\136\208\176\208\189\208\184\208\181", "\208\161\208\178\208\181\209\130", "\208\162\209\140\208\188\208\176" },
        ["DEATHKNIGHT"] = { "\208\154\209\128\208\190\208\178\209\140", "\208\155\208\181\208\180", "\208\157\208\181\209\135\208\181\209\129\209\130\208\184\208\178\208\190\209\129\209\130\209\140" },
        ["SHAMAN"] = { "\208\161\209\130\208\184\209\133\208\184\208\184", "\208\161\208\190\208\178\208\181\209\128\209\136\208\181\208\189\209\129\209\130\208\178\208\190\208\178\208\176\208\189\208\184\208\181", "\208\146\208\190\209\129\209\129\209\130\208\176\208\189\208\190\208\178\208\187\208\181\208\189\208\184\208\181" },
        ["MAGE"] = { "\208\162\208\176\208\185\208\189\208\176\209\143 \208\188\208\176\208\179\208\184\209\143", "\208\158\208\179\208\190\208\189\209\140", "\208\155\208\181\208\180" },
        ["WARLOCK"] = { "\208\154\208\190\208\187\208\180\208\190\208\178\209\129\209\130\208\178\208\190", "\208\148\208\181\208\188\208\190\208\187\208\190\208\179\208\184\209\143", "\208\160\208\176\208\183\209\128\209\131\209\136\208\181\208\189\208\184\208\181" },
        ["DRUID"] = { "\208\145\208\176\208\187\208\176\208\189\209\129", "\208\161\208\184\208\187\208\176 \208\183\208\178\208\181\209\128\209\143", "\208\146\208\190\209\129\209\129\209\130\208\176\208\189\208\190\208\178\208\187\208\181\208\189\208\184\208\181" },
        ["MONK"] = { "Хмелевар", "Ткач туманов", "Танцующий с ветром" },
        ["DEMONHUNTER"] = { "Истребление", "Месть" },
        ["EVOKER"] = { "Опустошитель", "Хранитель", "Насыщатель" },
    }
elseif (currentLocale == "zhCN") then
    lib.spec_table_localized = lib.spec_table_localized or {
        ["WARRIOR"] = { "\230\173\166\229\153\168", "\231\139\130\230\128\146", "\233\152\178\230\138\164" },
        ["PALADIN"] = { "\231\165\158\229\156\163", "\233\152\178\230\138\164", "\230\131\169\230\136\146" },
        ["HUNTER"] = { "\233\135\142\229\133\189\230\142\167\229\136\182", "\229\176\132\229\135\187", "\231\148\159\229\173\152" },
        ["ROGUE"] = { "\229\165\135\232\162\173", "\230\136\152\230\150\151", "\230\149\143\233\148\144" },
        ["PRIEST"] = { "\230\136\146\229\190\139", "\231\165\158\229\156\163", "\230\154\151\229\189\177" },
        ["DEATHKNIGHT"] = { "\233\178\156\232\161\128", "\229\134\176\233\156\156", "\233\130\170\230\129\182" },
        ["SHAMAN"] = { "\229\133\131\231\180\160", "\229\162\158\229\188\186", "\230\129\162\229\164\141" },
        ["MAGE"] = { "\229\165\165\230\156\175", "\231\129\171\231\132\176", "\229\134\176\233\156\156" },
        ["WARLOCK"] = { "\231\151\155\232\139\166", "\230\129\182\233\173\148\229\173\166\232\175\134", "\230\175\129\231\129\173" },
        ["DRUID"] = { "\229\185\179\232\161\161", "\233\135\142\230\128\167\230\136\152\230\150\151", "\230\129\162\229\164\141" },
        ["MONK"] = { "\233\135\145\233\133\146", "\231\187\135\233\155\190", "\232\184\143\233\163\142" },
        ["DEMONHUNTER"] = { "\230\181\169\229\138\171", "\229\164\141\231\167\135" },
        ["EVOKER"] = { "\230\183\173\231\129\173", "\228\191\157\229\133\168", "\229\162\158\229\188\186" },
    }
else
    lib.spec_table_localized = lib.spec_table
end

---@type string?
local inspectPendingUnit = nil ---@type string?
---@type string?
local inspectPendingGUID = nil ---@type string?
local inspectPendingSince = 0
local inspectBufferHoldUntil = 0
---@type (LibForeverInspectorQueueItem|string)[]
local queue = {}

-- Inspect-interaction distance index.
--
-- WHAT THE MIRROR SHOWS. `CheckInteractDistance(unitGUID, distIndex)` is
-- documented with names and types only -- the generated API docs define no
-- meaning and no yardage for any index -- and the only real call site passes a
-- variable, gated on the button declaring a distance at all
-- (Blizzard_UnitPopupShared/UnitPopupSharedUtils.lua:193-195). The values
-- Blizzard's own buttons declare are: 0 guild/team operations, 1 the
-- achievement-comparison button (Wrath/Standard/Mainline UnitPopupButtons.lua),
-- 2 trade, 3 duel (and the Vanilla duel-to-the-death), 4 follow, 5 pet-battle
-- duel, and nil for the base mixin -- which is what the inspect button inherits,
-- so Blizzard's own inspect button is exempt from this gate entirely.
--
-- WHAT THAT MEANS FOR THIS CONSTANT. Index 1 is the achievement button's gate,
-- not a documented inspect range, and on Classic Era's loaded unit-popup file no
-- button returns 1 at all. "1 = inspect" is an inference inherited from the
-- pre-port library (OLD/Libs/LibClassicInspector/LibClassicInspector.lua:3422,
-- which shipped it and was quiet on this family), not something the mirror
-- supports. It is kept because it is the only concrete interaction gate
-- available and because it is conservative here -- a refused unit costs a
-- skipped inspect, never a message. The number to trust for the RANGE is what
-- this client refuses at, which lib.inspectRangeLimit learns per family
-- (`learnedRange` in /tacotip diag).
--
-- Centralised so per-client drift is changed in one place.
local INSPECT_INTERACT_DISTANCE_INDEX = 1

-- Yardage at or inside which the hot tick and the proximity scan still consider a
-- candidate worth the full CanInspect chain.
--
-- THESE ARE PLACEHOLDERS, NOT A RANGE THE MIRROR DEFINES. The mirror carries no
-- inspect range at all: CheckInteractDistance is documented with names and types
-- only, CanInspect with a single argument, and the only yardage constant anywhere
-- in FrameXML is the compact-unit-frame 250-yard threshold. 20 and 40 are
-- therefore deliberately conservative pre-filters -- 20 on Classic Era, stricter
-- than the interaction gate it protects; 40 elsewhere, looser -- and the number
-- that should replace them is the one this client measures itself, printed by
-- `/tacotip diag` as `learned max range`.
--
-- A refused unit's mark is lifted by the distance signal moving CLOSER than it
-- was at refusal (see isInspectCoolingDown), never by a fixed yardage: the old
-- fixed threshold lifted a refused unit the moment it measured inside the
-- threshold, which re-asked and re-errored once per cooldown.
local NEARBY_ASK_YARDS = isClassic and 20 or 40

-- Lightweight telemetry for range/scan diagnostics.
--
-- `suppressed` counts engine UI errors that OUR OWN inspect probe caused and the
-- probe guard swallowed (see the guard section below). It is the counter that
-- says "the client refused a probe" without the player having seen or heard
-- anything -- a rising count is the client teaching us its real inspect range.
lib.inspectStats = lib.inspectStats or {
    notifies = 0,
    ready = 0,
    timeouts = 0,
    scanEnqueued = 0,
    scanSkippedDistance = 0,
    scanErrors = 0,
    tickErrors = 0,
    -- Liveness of the ambient scan. Without these, "enqueued=0" cannot be told
    -- apart from "the ticker never ran" or "there were no nameplates to scan".
    scanTicks = 0,
    scanTicksWithPlates = 0,
    scanGuarded = 0,
    suppressed = 0,
    suppressedVoice = 0,
    suppressedSound = 0,
    -- Drop counters for the queue's two shedding points (0.9.1, additive
    -- observability only): queueOverflowDrops counts the cap-25 discard of the
    -- oldest entry; queueDrainedDrops counts drain-loop entries that came off
    -- the queue without getting an inspect (failed re-validation or refused
    -- request). No gate, throttle, or timing behavior reads them.
    queueOverflowDrops = 0,
    queueDrainedDrops = 0,
    hoverPreemptedScan = 0,
    retryDisplacedRequeued = 0,
    bgPacedSkips = 0,
    cityAdaptiveSlices = 0,
    -- cacheUnitData raises contained at its three call sites (see
    -- safeCacheUnitData): counted here, last message kept for /ex debug.
    inspectReadyErrors = 0,
}

---@return LibForeverInspectorInspectStats?
function lib:GetInspectStats()
    -- learnedRange is reported here rather than stored in inspectStats because
    -- it is derived state (the tightest distance this client has refused), not
    -- a counter. Reading it at call time keeps the two concerns separate.
    local stats = lib.inspectStats
    if (type(stats) == "table") then
        stats.learnedRange = lib.inspectRangeLimit and lib.inspectRangeLimit[lib.family] or nil
        stats.queueLength = (type(queue) == "table") and #queue or 0
        stats.pendingUnit = inspectPendingUnit
        stats.pendingGUID = inspectPendingGUID
        local now = (type(GetTime) == "function") and GetTime() or 0
        stats.pendingDuration = (inspectPendingUnit and inspectPendingSince and inspectPendingSince > 0)
            and (now - inspectPendingSince) or 0
        local cacheCount = 0
        local staleCount = 0
        local incompleteCount = 0
        if (type(lib.cache) == "table") then
            for _, entry in pairs(lib.cache) do
                cacheCount = cacheCount + 1
                if (type(entry) == "table") then
                    if (entry.stale) then staleCount = staleCount + 1 end
                    if (entry.incomplete) then incompleteCount = incompleteCount + 1 end
                end
            end
        end
        stats.cacheCount = cacheCount
        stats.staleCount = staleCount
        stats.incompleteCount = incompleteCount
    end
    return stats
end

---------------------------------------------------------------------------
-- Static talent and glyph data
---------------------------------------------------------------------------
-- Ported verbatim from LibClassicInspector, which is the known-good Classic
-- implementation. This is what makes the specialization icon work: the icon is
-- NOT read from a live API on the Classic clients, it comes from this static
-- table, so the rendering is deterministic and needs no live specialization
-- data at all.
--
-- The earlier rewrite of this library dropped the table along with
-- GetTalentInfoByClass, so main.lua's icon lookup silently returned nothing on
-- every client. main.lua is unchanged; the data is restored here instead.
--
-- Glyphs are included because they share the same isWotlk-gated block and
-- lib.glyph_r_tbl is built from them.
-- playerClass is only needed to build glyph_r_tbl inside the WotLK block below.
-- The working lib read it at file scope; here it is resolved lazily so the
-- library has no load-order dependency on UnitClass.
if (isWotlk) then
    if (MINOR < 16) then
        lib.glyphs_table = nil
        lib.glyph_r_tbl = nil
    end
    lib.tracked_achievements = lib.tracked_achievements or {}
    lib.glyphs_table = lib.glyphs_table or {
        ["WARRIOR"] = {
            [1] = {
                [1] = 58353,  -- Glyph of Taunt
                [2] = 58355,  -- Glyph of Rapid Charge
                [3] = 58356,  -- Glyph of Resonating Power
                [4] = 58357,  -- Glyph of Heroic Strike
                [5] = 58364,  -- Glyph of Revenge
                [6] = 58365,  -- Glyph of Barbaric Insults
                [7] = 58366,  -- Glyph of Cleaving
                [8] = 58367,  -- Glyph of Execution
                [9] = 58368,  -- Glyph of Mortal Strike
                [10] = 58369, -- Glyph of Bloodthirst
                [11] = 58370, -- Glyph of Whirlwind
                [12] = 58372, -- Glyph of Hamstring
                [13] = 58375, -- Glyph of Blocking
                [14] = 58376, -- Glyph of Last Stand
                [15] = 58377, -- Glyph of Intervene
                [16] = 58382, -- Glyph of Victory Rush
                [17] = 58384, -- Glyph of Sweeping Strikes
                [18] = 58385, -- Glyph of Rending
                [19] = 58386, -- Glyph of Overpower
                [20] = 58387, -- Glyph of Sunder Armor
                [21] = 58388, -- Glyph of Devastate
                [22] = 63324, -- Glyph of Bladestorm
                [23] = 63325, -- Glyph of Shockwave
                [24] = 63326, -- Glyph of Vigilance
                [25] = 63327, -- Glyph of Enraged Regeneration
                [26] = 63328, -- Glyph of Spell Reflection
                [27] = 63329  -- Glyph of Shield Wall
            },
            [2] = {
                [1] = 58095, -- Glyph of Battle
                [2] = 58096, -- Glyph of Bloodrage
                [3] = 58097, -- Glyph of Charge
                [4] = 58098, -- Glyph of Thunder Clap
                [5] = 58099, -- Glyph of Mocking Blow
                [6] = 58104, -- Glyph of Enduring Victory
                [7] = 68164, -- Glyph of Command
                [8] = 414812 -- Glyph of Shattering Throw
            },
        },
        ["PALADIN"] = {
            [1] = {
                [1] = 54922,  -- Glyph of Judgement
                [2] = 54923,  -- Glyph of Hammer of Justice
                [3] = 54924,  -- Glyph of Spiritual Attunement
                [4] = 54925,  -- Glyph of Seal of Command
                [5] = 54926,  -- Glyph of Hammer of Wrath
                [6] = 54927,  -- Glyph of Crusader Strike
                [7] = 54928,  -- Glyph of Consecration
                [8] = 54929,  -- Glyph of Righteous Defense
                [9] = 54930,  -- Glyph of Avenger's Shield
                [10] = 54931, -- Glyph of Turn Evil
                [11] = 54934, -- Glyph of Exorcism
                [12] = 54935, -- Glyph of Cleansing
                [13] = 54936, -- Glyph of Flash of Light
                [14] = 54937, -- Glyph of Holy Light
                [15] = 54938, -- Glyph of Avenging Wrath
                [16] = 54939, -- Glyph of Divinity
                [17] = 54940, -- Glyph of Seal of Wisdom
                [18] = 54943, -- Glyph of Seal of Light
                [19] = 56414, -- Glyph of Seal of Righteousness
                [20] = 56416, -- Glyph of Seal of Vengeance
                [21] = 56420, -- Glyph of Holy Wrath
                [22] = 63218, -- Glyph of Beacon of Light
                [23] = 63219, -- Glyph of Hammer of the Righteous
                [24] = 63220, -- Glyph of Divine Storm
                [25] = 63222, -- Glyph of Shield of Righteousness
                [26] = 63223, -- Glyph of Divine Plea
                [27] = 63224, -- Glyph of Holy Shock
                [28] = 63225, -- Glyph of Salvation
                [29] = 405004 -- Glyph of Reckoning
            },
            [2] = {
                [1] = 57937, -- Glyph of Blessing of Kings
                [2] = 57947, -- Glyph of Sense Undead
                [3] = 57954, -- Glyph of the Wise
                [4] = 57955, -- Glyph of Lay on Hands
                [5] = 57958, -- Glyph of Blessing of Might
                [6] = 57979  -- Glyph of Blessing of Wisdom
            },
        },
        ["HUNTER"] = {
            [1] = {
                [1] = 56824,  -- Glyph of Aimed Shot
                [2] = 56826,  -- Glyph of Steady Shot
                [3] = 56828,  -- Glyph of Rapid Fire
                [4] = 56829,  -- Glyph of Hunter's Mark
                [5] = 56830,  -- Glyph of Bestial Wrath
                [6] = 56832,  -- Glyph of Serpent Sting
                [7] = 56833,  -- Glyph of Mending
                [8] = 56836,  -- Glyph of Multi-Shot
                [9] = 56838,  -- Glyph of Volley
                [10] = 56841, -- Glyph of Arcane Shot
                [11] = 56842, -- Glyph of Trueshot Aura
                [12] = 56844, -- Glyph of Disengage
                [13] = 56845, -- Glyph of Freezing Trap
                [14] = 56846, -- Glyph of Immolation Trap
                [15] = 56847, -- Glyph of Frost Trap
                [16] = 56848, -- Glyph of Wyvern Sting
                [17] = 56849, -- Glyph of Snake Trap
                [18] = 56850, -- Glyph of Deterrence
                [19] = 56851, -- Glyph of Aspect of the Viper
                [20] = 56856, -- Glyph of the Hawk
                [21] = 56857, -- Glyph of the Beast
                [22] = 63065, -- Glyph of Chimera Shot
                [23] = 63066, -- Glyph of Explosive Shot
                [24] = 63067, -- Glyph of Kill Shot
                [25] = 63068, -- Glyph of Explosive Trap
                [26] = 63069, -- Glyph of Scatter Shot
                [27] = 63086  -- Glyph of Raptor Strike
            },
            [2] = {
                [1] = 57866, -- Glyph of Revive Pet
                [2] = 57870, -- Glyph of Mend Pet
                [3] = 57900, -- Glyph of Possessed Strength
                [4] = 57902, -- Glyph of Scare Beast
                [5] = 57903, -- Glyph of Feign Death
                [6] = 57904  -- Glyph of the Pack
            },
        },
        ["ROGUE"] = {
            [1] = {
                [1] = 56798,  -- Glyph of Sap
                [2] = 56799,  -- Glyph of Evasion
                [3] = 56800,  -- Glyph of Backstab
                [4] = 56801,  -- Glyph of Rupture
                [5] = 56802,  -- Glyph of Eviscerate
                [6] = 56803,  -- Glyph of Expose Armor
                [7] = 56804,  -- Glyph of Feint
                [8] = 56805,  -- Glyph of Vigor
                [9] = 56806,  -- Glyph of Deadly Throw
                [10] = 56807, -- Glyph of Hemorrhage
                [11] = 56808, -- Glyph of Adrenaline Rush
                [12] = 56809, -- Glyph of Gouge
                [13] = 56810, -- Glyph of Slice and Dice
                [14] = 56811, -- Glyph of Sprint
                [15] = 56812, -- Glyph of Garrote
                [16] = 56813, -- Glyph of Ambush
                [17] = 56814, -- Glyph of Ghostly Strike
                [18] = 56818, -- Glyph of Blade Flurry
                [19] = 56819, -- Glyph of Preparation
                [20] = 56820, -- Glyph of Crippling Poison
                [21] = 56821, -- Glyph of Sinister Strike
                [22] = 63269, -- Glyph of Cloak of Shadows
                [23] = 63249, -- Glyph of Hunger of Blood
                [24] = 63252, -- Glyph of Killing Spree
                [25] = 63253, -- Glyph of Shadow Dance
                [26] = 63254, -- Glyph of Fan of Knives
                [27] = 63256, -- Glyph of Tricks of the Trade
                [28] = 63268, -- Glyph of Mutilate
                [29] = 64199  -- Glyph of Envenom
            },
            [2] = {
                [1] = 58017, -- Glyph of Pick Pocket
                [2] = 58027, -- Glyph of Pick Lock
                [3] = 58032, -- Glyph of Distract
                [4] = 58033, -- Glyph of Safe Fall
                [5] = 58038, -- Glyph of Vanish
                [6] = 58039  -- Glyph of Blurred Speed
            },
        },
        ["PRIEST"] = {
            [1] = {
                [1] = 55672,  -- Glyph of Power Word: Shield
                [2] = 55673,  -- Glyph of Lightwell
                [3] = 55674,  -- Glyph of Renew
                [4] = 55675,  -- Glyph of Circle of Healing
                [5] = 55676,  -- Glyph of Psychic Scream
                [6] = 55677,  -- Glyph of Dispel Magic
                [7] = 55678,  -- Glyph of Fear Ward
                [8] = 55679,  -- Glyph of Flash Heal
                [9] = 55680,  -- Glyph of Prayer of Healing
                [10] = 55681, -- Glyph of Shadow Word: Pain
                [11] = 55682, -- Glyph of Shadow Word: Death
                [12] = 55683, -- Glyph of Holy Nova
                [13] = 55684, -- Glyph of Fade
                [14] = 55685, -- Glyph of Spirit of Redemption
                [15] = 55686, -- Glyph of Inner Fire
                [16] = 55687, -- Glyph of Mind Flay
                [17] = 55688, -- Glyph of Mind Control
                [18] = 55689, -- Glyph of Shadow
                [19] = 55690, -- Glyph of Scourge Imprisonment
                [20] = 55691, -- Glyph of Mass Dispel
                [21] = 55692, -- Glyph of Smite
                [22] = 63229, -- Glyph of Dispersion
                [23] = 63231, -- Glyph of Guardian Spirit
                [24] = 63235, -- Glyph of Penance
                [25] = 63237, -- Glyph of Mind Sear
                [26] = 63246, -- Glyph of Hymn of Hope
                [27] = 63248  -- Glyph of Pain Suppression
            },
            [2] = {
                [1] = 57985, -- Glyph of Fading
                [2] = 57986, -- Glyph of Shackle Undead
                [3] = 57987, -- Glyph of Levitate
                [4] = 58009, -- Glyph of Fortitude
                [5] = 58015, -- Glyph of Shadow Protection
                [6] = 58228  -- Glyph of Shadowfiend
            },
        },
        ["DEATHKNIGHT"] = {
            [1] = {
                [1] = 58613,  -- Glyph of Dark Command
                [2] = 58616,  -- Glyph of Heart Strike
                [3] = 58618,  -- Glyph of Strangulate
                [4] = 58620,  -- Glyph of Chains of Ice
                [5] = 58623,  -- Glyph of Anti-Magic Shell
                [6] = 58625,  -- Glyph of Icebound Fortitude
                [7] = 58629,  -- Glyph of Death and Decay
                [8] = 58631,  -- Glyph of Icy Touch
                [9] = 58635,  -- Glyph of Unbreakable Armor
                [10] = 58642, -- Glyph of Scourge Strike
                [11] = 58647, -- Glyph of Frost Strike
                [12] = 58657, -- Glyph of Plague Strike
                [13] = 58669, -- Glyph of Rune Strike
                [14] = 58671, -- Glyph of Obliterate
                [15] = 58673, -- Glyph of Bone Shield
                [16] = 58676, -- Glyph of Vampiric Blood
                [17] = 58686, -- Glyph of the Ghoul
                [18] = 59327, -- Glyph of Rune Tap
                [19] = 59332, -- Glyph of Blood Strike
                [20] = 59336, -- Glyph of Death Strike
                [21] = 62259, -- Glyph of Death Grip
                [22] = 63330, -- Glyph of Dancing Rune Weapon
                [23] = 63331, -- Glyph of Hungering Cold
                [24] = 63332, -- Glyph of Unholy Blight
                [25] = 63333, -- Glyph of Dark Death
                [26] = 63334, -- Glyph of Disease
                [27] = 63335  -- Glyph of Howling Blast
            },
            [2] = {
                [1] = 58640, -- Glyph of Blood Tap
                [2] = 58677, -- Glyph of Death's Embrace
                [3] = 58680, -- Glyph of Horn of Winter
                [4] = 59307, -- Glyph of Corpse Explosion
                [5] = 59309, -- Glyph of Pestilence
                [6] = 60200  -- Glyph of Raise Dead
            },
        },
        ["SHAMAN"] = {
            [1] = {
                [1] = 55436,  -- Glyph of Water Mastery
                [2] = 55437,  -- Glyph of Chain Heal
                [3] = 55438,  -- Glyph of Lesser Healing Wave
                [4] = 55439,  -- Glyph of Earthliving Weapon
                [5] = 55440,  -- Glyph of Healing Wave
                [6] = 55441,  -- Glyph of Mana Tide
                [7] = 55442,  -- Glyph of Shocking
                [8] = 55443,  -- Glyph of Frost Shock
                [9] = 55444,  -- Glyph of Lava Lash
                [10] = 55445, -- Glyph of Windfury Weapon
                [11] = 55446, -- Glyph of Stormstrike
                [12] = 55447, -- Glyph of Flame Shock
                [13] = 55448, -- Glyph of Lightning Shield
                [14] = 55449, -- Glyph of Chain Lightning
                [15] = 55450, -- Glyph of Fire Nova
                [16] = 55451, -- Glyph of Flametongue Weapon
                [17] = 55452, -- Glyph of Elemental Mastery
                [18] = 55453, -- Glyph of Lightning Bolt
                [19] = 55454, -- Glyph of Lava
                [20] = 55455, -- Glyph of Fire Elemental Totem
                [21] = 55456, -- Glyph of Healing Stream Totem
                [22] = 63270, -- Glyph of Thunder
                [23] = 63271, -- Glyph of Feral Spirit
                [24] = 63273, -- Glyph of Riptide
                [25] = 63279, -- Glyph of Earth Shield
                [26] = 63280, -- Glyph of Totem of Wrath
                [27] = 63291, -- Glyph of Hex
                [28] = 63298  -- Glyph of Stoneclaw Totem
            },
            [2] = {
                [1] = 58055, -- Glyph of Water Breathing
                [2] = 58057, -- Glyph of Water Walking
                [3] = 58058, -- Glyph of Astral Recall
                [4] = 58059, -- Glyph of Renewed Life
                [5] = 58063, -- Glyph of Water Shield
                [6] = 59289, -- Glyph of Ghost Wolf
                [7] = 62132  -- Glyph of Thunderstorm
            },
        },
        ["MAGE"] = {
            [1] = {
                [1] = 56360,  -- Glyph of Arcane Explosion
                [2] = 56363,  -- Glyph of Arcane Missiles
                [3] = 56364,  -- Glyph of Remove Curse
                [4] = 56365,  -- Glyph of Blink
                [5] = 56366,  -- Glyph of Invisibility
                [6] = 56367,  -- Glyph of Mana Gem
                [7] = 56368,  -- Glyph of Fireball
                [8] = 56369,  -- Glyph of Fire Blast
                [9] = 56370,  -- Glyph of Frostbolt
                [10] = 56371, -- Glyph of Scorch
                [11] = 56372, -- Glyph of Ice Block
                [12] = 56373, -- Glyph of Water Elemental
                [13] = 56374, -- Glyph of Icy Veins
                [14] = 56375, -- Glyph of Polymorph
                [15] = 56376, -- Glyph of Frost Nova
                [16] = 56377, -- Glyph of Ice Lance
                [17] = 56380, -- Glyph of Evocation
                [18] = 56381, -- Glyph of Arcane Power
                [19] = 56382, -- Glyph of Molten Armor
                [20] = 56383, -- Glyph of Mage Armor
                [21] = 56384, -- Glyph of Ice Armor
                [22] = 61205, -- Glyph of Frostfire
                [23] = 62210, -- Glyph of Arcane Blast
                [24] = 63090, -- Glyph of Deep Freeze
                [25] = 63091, -- Glyph of Living Bomb
                [26] = 63092, -- Glyph of Arcane Barrage
                [27] = 63093, -- Glyph of Mirror Image
                [28] = 63095, -- Glyph of Ice Barrier
                [29] = 70937  -- Glyph of Eternal Water
            },
            [2] = {
                [1] = 52648, -- Glyph of the Penguin
                [2] = 57924, -- Glyph of Arcane Intellect
                [3] = 57925, -- Glyph of Slow Fall
                [4] = 57926, -- Glyph of Fire Ward
                [5] = 57927, -- Glyph of Frost Ward
                [6] = 57928, -- Glyph of Frost Armor
                [7] = 62126  -- Glyph of Blast Wave
            },
        },
        ["WARLOCK"] = {
            [1] = {
                [1] = 56216,  -- Glyph of Siphon Life
                [2] = 56217,  -- Glyph of Howl of Terror
                [3] = 56218,  -- Glyph of Corruption
                [4] = 56224,  -- Glyph of Healthstone
                [5] = 56226,  -- Glyph of Searing Pain
                [6] = 56228,  -- Glyph of Immolate
                [7] = 56229,  -- Glyph of Shadowburn
                [8] = 56231,  -- Glyph of Soulstone
                [9] = 56232,  -- Glyph of Death Coil
                [10] = 56233, -- Glyph of Unstable Affliction
                [11] = 56235, -- Glyph of Conflagrate
                [12] = 56238, -- Glyph of Health Funnel
                [13] = 56240, -- Glyph of Shadow Bolt
                [14] = 56241, -- Glyph of Curse of Agony
                [15] = 56242, -- Glyph of Incinerate
                [16] = 56244, -- Glyph of Fear
                [17] = 56246, -- Glyph of Felguard
                [18] = 56247, -- Glyph of Voidwalker
                [19] = 56248, -- Glyph of Imp
                [20] = 56249, -- Glyph of Felhunter
                [21] = 56250, -- Glyph of Succubus
                [22] = 63302, -- Glyph of Haunt
                [23] = 63303, -- Glyph of Metamorphosis
                [24] = 63304, -- Glyph of Chaos Bolt
                [25] = 63309, -- Glyph of Demonic Circle
                [26] = 63310, -- Glyph of Shadowflame
                [27] = 63312, -- Glyph of Soul Link
                [28] = 63320, -- Glyph of Life Tap
                [29] = 70947  -- Glyph of Quick Decay
            },
            [2] = {
                [1] = 58070, -- Glyph of Drain Soul
                [2] = 58079, -- Glyph of Unending Breath
                [3] = 58080, -- Glyph of Curse of Exhausion
                [4] = 58081, -- Glyph of Kilrogg
                [5] = 58094, -- Glyph of Souls
                [6] = 58107  -- Glyph of Subjugate Demon
            },
        },
        ["DRUID"] = {
            [1] = {
                [1] = 54733,  -- Glyph of Rebirth
                [2] = 54743,  -- Glyph of Regrowth
                [3] = 54754,  -- Glyph of Rejuvenation
                [4] = 54756,  -- Glyph of Wrath
                [5] = 54760,  -- Glyph of Entangling Roots
                [6] = 54810,  -- Glyph of Frenzied Regeneration
                [7] = 54811,  -- Glyph of Maul
                [8] = 54812,  -- Glyph of Growling
                [9] = 54813,  -- Glyph of Mangle
                [10] = 54815, -- Glyph of Shred
                [11] = 54818, -- Glyph of Rip
                [12] = 54821, -- Glyph of Rake
                [13] = 54824, -- Glyph of Swiftmend
                [14] = 54825, -- Glyph of Healing Touch
                [15] = 54826, -- Glyph of Lifebloom
                [16] = 54828, -- Glyph of Starfall
                [17] = 54829, -- Glyph of Moonfire
                [18] = 54830, -- Glyph of Insect Swarm
                [19] = 54831, -- Glyph of Hurricane
                [20] = 54832, -- Glyph of Innervate
                [21] = 54845, -- Glyph of Starfire
                [22] = 62080, -- Glyph of Focus
                [23] = 62969, -- Glyph of Berserk
                [24] = 62970, -- Glyph of Wild Growth
                [25] = 62971, -- Glyph of Nourish
                [26] = 63055, -- Glyph of Savage Roar
                [27] = 63056, -- Glyph of Monsoon
                [28] = 63057, -- Glyph of Barkskin
                [29] = 65243, -- Glyph of Survival Instincts
                [30] = 67598, -- Glyph of Claw
                [31] = 71013, -- Glyph of Rapid Rejuvenation
                [32] = 413895 -- Glyph of Omen of Clarity
            },
            [2] = {
                [1] = 57855, -- Glyph of the Wild
                [2] = 57856, -- Glyph of Aquatic Form
                [3] = 57857, -- Glyph of Unburdened Rebirth
                [4] = 57858, -- Glyph of Challenging Roar
                [5] = 57862, -- Glyph of Thorns
                [6] = 59219, -- Glyph of Dash
                [7] = 62135  -- Glyph of Typhoon
            },
        }
    }
    if (not lib.glyph_r_tbl) then
        local playerClass = UnitClass and select(2, UnitClass("player")) or nil
        lib.glyph_r_tbl = {}
        if (playerClass and lib.glyphs_table[playerClass]) then
            for k, v in pairs(lib.glyphs_table[playerClass][1]) do
                lib.glyph_r_tbl[v] = k
            end
            for k, v in pairs(lib.glyphs_table[playerClass][2]) do
                lib.glyph_r_tbl[v] = k
            end
        end
    end
    lib.talents_table = lib.talents_table or {
        ["HUNTER"] = {
            [1] = {
                [26] = { ["name"] = "Kindred Spirits", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236202 },
                [25] = { ["name"] = "Longevity", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236186 },
                [24] = { ["isExceptional"] = 1, ["name"] = "Beast Mastery", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236175 },
                [23] = { ["name"] = "Aspect Mastery", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236172 },
                [22] = { ["name"] = "Cobra Strikes", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236177 },
                [21] = { ["name"] = "Invigoration", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236184 },
                [20] = { ["name"] = "The Beast Within", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132166 },
                [19] = { ["name"] = "Serpent's Swiftness", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132209 },
                [18] = { ["name"] = "Catlike Reflexes", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132167 },
                [9] = { ["name"] = "Bestial Discipline", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136006 },
                [1] = { ["name"] = "Improved Aspect of the Monkey", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132159 },
                [15] = { ["name"] = "Improved Revive Pet", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132163 },
                [3] = { ["name"] = "Pathfinding", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132242 },
                [2] = { ["name"] = "Improved Aspect of the Hawk", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136076 },
                [5] = { ["isExceptional"] = 1, ["name"] = "Bestial Wrath", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132127 },
                [4] = { ["name"] = "Improved Mend Pet", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132179 },
                [7] = { ["name"] = "Spirit Bond", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132121 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Intimidation", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132111 },
                [14] = { ["name"] = "Focused Fire", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132210 },
                [8] = { ["name"] = "Endurance Training", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136080 },
                [16] = { ["name"] = "Animal Handler", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132158 },
                [17] = { ["name"] = "Ferocious Inspiration", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132173 },
                [13] = { ["name"] = "Frenzy", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134296 },
                [12] = { ["name"] = "Unleashed Fury", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132091 },
                [11] = { ["name"] = "Thick Hide", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134355 },
                [10] = { ["name"] = "Ferocity", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134297 },
            },
            [2] = {
                [27] = { ["name"] = "Focused Aim", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236179 },
                [26] = { ["isExceptional"] = 1, ["name"] = "Chimera Shot", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236176 },
                [25] = { ["name"] = "Marked for Death", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236173 },
                [24] = { ["name"] = "Improved Steady Shot", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236182 },
                [23] = { ["name"] = "Wild Quiver", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236204 },
                [22] = { ["name"] = "Rapid Recuperation", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236201 },
                [21] = { ["name"] = "Piercing Shots", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236198 },
                [20] = { ["name"] = "Improved Barrage", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132330 },
                [19] = { ["name"] = "Rapid Killing", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132205 },
                [18] = { ["name"] = "Go for the Throat", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132174 },
                [9] = { ["name"] = "Mortal Shots", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132271 },
                [1] = { ["name"] = "Improved Concussive Shot", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135860 },
                [15] = { ["name"] = "Careful Aim", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132217 },
                [3] = { ["name"] = "Improved Hunter's Mark", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132212 },
                [2] = { ["name"] = "Efficiency", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135865 },
                [5] = { ["isExceptional"] = 1, ["name"] = "Aimed Shot", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135130 },
                [4] = { ["name"] = "Lethal Shots", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132312 },
                [7] = { ["name"] = "Barrage", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132330 },
                [6] = { ["name"] = "Improved Arcane Shot", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132218 },
                [14] = { ["name"] = "Combat Experience", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132168 },
                [8] = { ["name"] = "Improved Stings", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132204 },
                [16] = { ["name"] = "Master Marksman", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132177 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Silencing Shot", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132323 },
                [13] = { ["name"] = "Ranged Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135615 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Trueshot Aura", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132329 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Readiness", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132206 },
                [10] = { ["name"] = "Concussive Barrage", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135753 },
            },
            [3] = {
                [22] = { ["name"] = "Noxious Stings", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236200 },
                [27] = { ["name"] = "Hunter vs. Wild", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236180 },
                [26] = { ["isExceptional"] = 1, ["name"] = "Explosive Shot", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236178 },
                [25] = { ["name"] = "Hunting Party", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236181 },
                [24] = { ["name"] = "Sniper Training", ["tier"] = 9, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 236187 },
                [23] = { ["name"] = "Point of No Escape", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236199 },
                [28] = { ["name"] = "T.N.T.", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 133713 },
                [21] = { ["name"] = "Hawk Eye", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132327 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Scatter Shot", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132153 },
                [19] = { ["name"] = "Master Tactician", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132178 },
                [18] = { ["name"] = "Expose Weakness", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132295 },
                [9] = { ["name"] = "Killer Instinct", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135881 },
                [1] = { ["name"] = "Lightning Reflexes", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136047 },
                [15] = { ["name"] = "Resourcefulness", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132207 },
                [3] = { ["name"] = "Trap Mastery", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132149 },
                [2] = { ["name"] = "Entrapment", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136100 },
                [5] = { ["name"] = "Survival Tactics", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132293 },
                [4] = { ["name"] = "Lock and Load", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 236185 },
                [7] = { ["name"] = "Deflection", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132269 },
                [6] = { ["name"] = "Surefooted", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132219 },
                [14] = { ["name"] = "Improved Tracking", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 236183 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Counterattack", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132336 },
                [16] = { ["name"] = "Survival Instincts", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132214 },
                [17] = { ["name"] = "Thrill of the Hunt", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132216 },
                [13] = { ["name"] = "Survivalist", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136223 },
                [12] = { ["name"] = "Savage Strikes", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132277 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Wyvern Sting", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135125 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Black Arrow", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136181 },
            },
        },
        ["WARRIOR"] = {
            [1] = {
                [31] = { ["name"] = "Juggernaut", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 132335 },
                [30] = { ["name"] = "Improved Slam", ["tier"] = 7, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132340 },
                [21] = { ["name"] = "Second Wind", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132175 },
                [22] = { ["name"] = "Blood Frenzy", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132334 },
                [27] = { ["isExceptional"] = 1, ["name"] = "Bladestorm", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236303 },
                [26] = { ["name"] = "Strength of Arms", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132349 },
                [25] = { ["name"] = "Unrelenting Assault", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236317 },
                [24] = { ["name"] = "Trauma", ["tier"] = 6, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 236305 },
                [23] = { ["name"] = "Improved Mortal Strike", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132355 },
                [28] = { ["name"] = "Wrecking Crew", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132364 },
                [29] = { ["name"] = "Taste for Blood", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236276 },
                [20] = { ["name"] = "Sudden Death", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132346 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Endless Rage", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132344 },
                [18] = { ["name"] = "Impale", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132312 },
                [9] = { ["name"] = "Deflection", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132269 },
                [1] = { ["name"] = "Deep Wounds", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132090 },
                [15] = { ["name"] = "Two-Handed Weapon Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132400 },
                [3] = { ["name"] = "Improved Heroic Strike", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132282 },
                [2] = { ["name"] = "Sword Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135328 },
                [5] = { ["name"] = "Improved Charge", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132337 },
                [4] = { ["name"] = "Mace Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 133476 },
                [7] = { ["name"] = "Tactical Mastery", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136031 },
                [6] = { ["name"] = "Improved Rend", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132155 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Mortal Strike", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132355 },
                [8] = { ["name"] = "Improved Hamstring", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132316 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Anger Management", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135881 },
                [17] = { ["name"] = "Iron Will", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135995 },
                [13] = { ["name"] = "Weapon Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132367 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Sweeping Strikes", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132306 },
                [11] = { ["name"] = "Poleaxe Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132397 },
                [10] = { ["name"] = "Improved Overpower", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135275 },
            },
            [2] = {
                [27] = { ["name"] = "Armored to the Teeth", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135053 },
                [26] = { ["name"] = "Unending Fury", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236310 },
                [25] = { ["isExceptional"] = 1, ["name"] = "Heroic Fury", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 236171 },
                [24] = { ["name"] = "Titan's Grip", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236316 },
                [23] = { ["name"] = "Bloodsurge", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236306 },
                [22] = { ["name"] = "Furious Attacks", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236308 },
                [21] = { ["name"] = "Intensify Rage", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132344 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Rampage", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132352 },
                [19] = { ["name"] = "Improved Berserker Stance", ["tier"] = 8, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132275 },
                [18] = { ["name"] = "Precision", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132222 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Death Wish", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136146 },
                [1] = { ["name"] = "Commanding Presence", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136035 },
                [15] = { ["name"] = "Improved Intercept", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132307 },
                [3] = { ["name"] = "Flurry", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132152 },
                [2] = { ["name"] = "Enrage", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136224 },
                [5] = { ["name"] = "Booming Voice", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136075 },
                [4] = { ["name"] = "Cruelty", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132292 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Piercing Howl", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136147 },
                [6] = { ["name"] = "Unbridled Wrath", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136097 },
                [14] = { ["name"] = "Improved Execute", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135358 },
                [8] = { ["name"] = "Improved Demoralizing Shout", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132366 },
                [16] = { ["name"] = "Dual Wield Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132147 },
                [17] = { ["name"] = "Improved Whirlwind", ["tier"] = 7, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132369 },
                [13] = { ["name"] = "Improved Berserker Rage", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136009 },
                [12] = { ["name"] = "Blood Craze", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136218 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Bloodthirst", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136012 },
                [10] = { ["name"] = "Improved Cleave", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132338 },
            },
            [3] = {
                [27] = { ["name"] = "Improved Spell Reflection", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132361 },
                [26] = { ["name"] = "Damage Shield", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 134976 },
                [25] = { ["name"] = "Warbringer", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 236319 },
                [24] = { ["name"] = "Critical Block", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236307 },
                [23] = { ["isExceptional"] = 1, ["name"] = "Shockwave", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236312 },
                [22] = { ["name"] = "Sword and Board", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236315 },
                [21] = { ["name"] = "Safeguard", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236311 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Devastate", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135291 },
                [19] = { ["name"] = "Focused Rage", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132345 },
                [18] = { ["name"] = "Shield Mastery", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132360 },
                [9] = { ["name"] = "Gag Order", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132357 },
                [1] = { ["name"] = "Anticipation", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136056 },
                [15] = { ["name"] = "Shield Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 134952 },
                [3] = { ["name"] = "Improved Thunder Clap", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132326 },
                [2] = { ["name"] = "Toughness", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135892 },
                [5] = { ["name"] = "Incite", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236309 },
                [4] = { ["name"] = "Improved Bloodrage", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132277 },
                [7] = { ["name"] = "Improved Revenge", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132353 },
                [6] = { ["name"] = "Puncture", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132363 },
                [14] = { ["name"] = "One-Handed Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135321 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Vigilance", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236318 },
                [16] = { ["name"] = "Improved Defensive Stance", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132341 },
                [17] = { ["name"] = "Vitality", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 133123 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Last Stand", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135871 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Concussion Blow", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132325 },
                [11] = { ["name"] = "Improved Disarm", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132343 },
                [10] = { ["name"] = "Improved Disciplines", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132362 },
            },
        },
        ["PALADIN"] = {
            [1] = {
                [26] = { ["name"] = "Judgements of the Pure", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 236256 },
                [25] = { ["name"] = "Blessed Hands", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 236248 },
                [24] = { ["name"] = "Infusion of Light", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 236254 },
                [23] = { ["isExceptional"] = 1, ["name"] = "Beacon of Light", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236247 },
                [22] = { ["name"] = "Enlightened Judgements", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236251 },
                [21] = { ["name"] = "Sacred Cleansing", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236261 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Divine Illumination", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135895 },
                [19] = { ["name"] = "Holy Guidance", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135921 },
                [18] = { ["name"] = "Light's Grace", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135931 },
                [9] = { ["name"] = "Illumination", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135913 },
                [1] = { ["name"] = "Spiritual Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135736 },
                [15] = { ["name"] = "Pure of Heart", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135948 },
                [3] = { ["isExceptional"] = 1, ["name"] = "Aura Mastery", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135872 },
                [2] = { ["isExceptional"] = 1, ["name"] = "Divine Favor", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135915 },
                [5] = { ["name"] = "Healing Light", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135920 },
                [4] = { ["name"] = "Improved Lay on Hands", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135928 },
                [7] = { ["name"] = "Divine Intellect", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136090 },
                [6] = { ["name"] = "Improved Blessing of Wisdom", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135970 },
                [14] = { ["name"] = "Unyielding Faith", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135984 },
                [8] = { ["name"] = "Improved Concentration Aura", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135933 },
                [16] = { ["name"] = "Purifying Power", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135950 },
                [17] = { ["name"] = "Blessed Life", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135876 },
                [13] = { ["name"] = "Holy Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135938 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Holy Shock", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135972 },
                [11] = { ["name"] = "Sanctified Light", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135917 },
                [10] = { ["name"] = "Seals of the Pure", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132325 },
            },
            [2] = {
                [26] = { ["name"] = "Spiritual Attunement", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135958 },
                [25] = { ["name"] = "Divine Guardian", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 253400 },
                [24] = { ["isExceptional"] = 1, ["name"] = "Divine Sacrifice", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 253400 },
                [23] = { ["name"] = "Shield of the Templar", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236264 },
                [22] = { ["name"] = "Judgements of the Just", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236259 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Hammer of the Righteous", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236253 },
                [20] = { ["name"] = "Touched by the Light", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236267 },
                [19] = { ["name"] = "Guarded by the Light", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236252 },
                [18] = { ["name"] = "Divine Strength", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132154 },
                [9] = { ["name"] = "Divinity", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135883 },
                [1] = { ["name"] = "Redoubt", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132110 },
                [15] = { ["name"] = "Ardent Defender", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135870 },
                [3] = { ["name"] = "Toughness", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135892 },
                [2] = { ["name"] = "Improved Devotion Aura", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135893 },
                [5] = { ["name"] = "Reckoning", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135882 },
                [4] = { ["name"] = "Guardian's Favor", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135964 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Holy Shield", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135880 },
                [6] = { ["name"] = "One-Handed Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135321 },
                [14] = { ["name"] = "Sacred Duty", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135896 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Blessing of Sanctuary", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136051 },
                [16] = { ["name"] = "Combat Expertise", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135986 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Avenger's Shield", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135874 },
                [13] = { ["name"] = "Stoicism", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135978 },
                [12] = { ["name"] = "Anticipation", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135994 },
                [11] = { ["name"] = "Improved Hammer of Justice", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135963 },
                [10] = { ["name"] = "Improved Righteous Fury", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135962 },
            },
            [3] = {
                [26] = { ["name"] = "Sheath of Light", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236263 },
                [25] = { ["name"] = "The Art of War", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236246 },
                [24] = { ["isExceptional"] = 1, ["name"] = "Divine Storm", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236250 },
                [23] = { ["name"] = "Righteous Vengeance", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236260 },
                [22] = { ["name"] = "Swift Retribution", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236266 },
                [21] = { ["name"] = "Sanctified Wrath", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236262 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Crusader Strike", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135891 },
                [19] = { ["name"] = "Sanctity of Battle", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135924 },
                [18] = { ["name"] = "Fanaticism", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135905 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Seal of Command", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132347 },
                [1] = { ["name"] = "Improved Blessing of Might", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135906 },
                [15] = { ["name"] = "Sanctified Retribution", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135934 },
                [3] = { ["name"] = "Deflection", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132269 },
                [2] = { ["name"] = "Vengeance", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132275 },
                [5] = { ["name"] = "Two-Handed Weapon Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 133041 },
                [4] = { ["name"] = "Benediction", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135863 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Repentance", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135942 },
                [6] = { ["name"] = "Conviction", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135957 },
                [14] = { ["name"] = "Crusade", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135889 },
                [8] = { ["name"] = "Heart of the Crusader", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135924 },
                [16] = { ["name"] = "Divine Purpose", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135897 },
                [17] = { ["name"] = "Judgements of the Wise", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236257 },
                [13] = { ["name"] = "Pursuit of Justice", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135937 },
                [12] = { ["name"] = "Vindication", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135985 },
                [11] = { ["name"] = "Eye for an Eye", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135904 },
                [10] = { ["name"] = "Improved Judgements", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135959 },
            },
        },
        ["MAGE"] = {
            [1] = {
                [10] = { ["isExceptional"] = 1, ["name"] = "Presence of Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136031 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Arcane Power", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136048 },
                [12] = { ["name"] = "Improved Counterspell", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135856 },
                [13] = { ["name"] = "Arcane Instability", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136222 },
                [17] = { ["name"] = "Arcane Potency", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135732 },
                [16] = { ["name"] = "Improved Blink", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135736 },
                [8] = { ["name"] = "Arcane Shielding", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136153 },
                [14] = { ["name"] = "Arcane Meditation", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136208 },
                [28] = { ["name"] = "Missile Barrage", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 236221 },
                [29] = { ["isExceptional"] = 1, ["name"] = "Focus Magic", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 135754 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Slow", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136091 },
                [9] = { ["name"] = "Arcane Fortitude", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135733 },
                [4] = { ["name"] = "Arcane Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136129 },
                [5] = { ["name"] = "Arcane Stability", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136096 },
                [1] = { ["name"] = "Arcane Subtlety", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135894 },
                [15] = { ["name"] = "Magic Absorption", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136011 },
                [3] = { ["name"] = "Arcane Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135892 },
                [2] = { ["name"] = "Arcane Concentration", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136170 },
                [19] = { ["name"] = "Arcane Empowerment", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136096 },
                [18] = { ["name"] = "Prismatic Cloak", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135752 },
                [7] = { ["name"] = "Magic Attunement", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136006 },
                [6] = { ["name"] = "Spell Impact", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136116 },
                [25] = { ["name"] = "Student of the Mind", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236225 },
                [24] = { ["name"] = "Incanter's Absorption", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236219 },
                [27] = { ["isExceptional"] = 1, ["name"] = "Arcane Barrage", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236205 },
                [26] = { ["name"] = "Netherwind Presence", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236222 },
                [20] = { ["name"] = "Mind Mastery", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135740 },
                [30] = { ["name"] = "Torment the Weak", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 236226 },
                [22] = { ["name"] = "Spell Power", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135734 },
                [23] = { ["name"] = "Arcane Flows", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 236223 },
            },
            [2] = {
                [10] = { ["isExceptional"] = 1, ["name"] = "Blast Wave", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135903 },
                [11] = { ["name"] = "Critical Mass", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136115 },
                [12] = { ["name"] = "Ignite", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135818 },
                [13] = { ["name"] = "Fire Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135817 },
                [17] = { ["name"] = "Playing with Fire", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135823 },
                [16] = { ["name"] = "Master of Elements", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135820 },
                [28] = { ["name"] = "Burning Determination", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135829 },
                [8] = { ["name"] = "Impact", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135821 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Combustion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135824 },
                [9] = { ["name"] = "World in Flames", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236228 },
                [15] = { ["name"] = "Incineration", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135813 },
                [4] = { ["name"] = "Improved Fireball", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135812 },
                [1] = { ["name"] = "Burning Soul", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135805 },
                [5] = { ["name"] = "Improved Fire Blast", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135807 },
                [3] = { ["name"] = "Improved Scorch", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135827 },
                [2] = { ["name"] = "Molten Shields", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135806 },
                [19] = { ["name"] = "Molten Fury", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135822 },
                [18] = { ["name"] = "Blazing Speed", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135788 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Pyroblast", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135808 },
                [6] = { ["name"] = "Flame Throwing", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135815 },
                [25] = { ["name"] = "Hot Streak", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236218 },
                [24] = { ["name"] = "Firestarter", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236216 },
                [27] = { ["isExceptional"] = 1, ["name"] = "Living Bomb", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236220 },
                [26] = { ["name"] = "Burnout", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236207 },
                [20] = { ["name"] = "Pyromaniac", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135789 },
                [21] = { ["name"] = "Empowered Fire", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135812 },
                [22] = { ["isExceptional"] = 1, ["name"] = "Dragon's Breath", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 134153 },
                [23] = { ["name"] = "Fiery Payback", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236215 },
            },
            [3] = {
                [10] = { ["name"] = "Winter's Chill", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135836 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Icy Veins", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135838 },
                [12] = { ["name"] = "Frost Warding", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135850 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Ice Barrier", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135988 },
                [17] = { ["name"] = "Precision", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135989 },
                [16] = { ["name"] = "Arctic Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136141 },
                [28] = { ["name"] = "Shattered Barrier", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236224 },
                [8] = { ["name"] = "Frost Channeling", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135860 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Cold Snap", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135865 },
                [9] = { ["name"] = "Shatter", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135849 },
                [15] = { ["name"] = "Ice Shards", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135855 },
                [4] = { ["name"] = "Ice Floes", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135854 },
                [1] = { ["name"] = "Improved Frostbolt", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135846 },
                [5] = { ["name"] = "Improved Blizzard", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135857 },
                [3] = { ["name"] = "Piercing Ice", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135845 },
                [2] = { ["name"] = "Frostbite", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135842 },
                [19] = { ["name"] = "Cold as Ice", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236209 },
                [18] = { ["name"] = "Frozen Core", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135851 },
                [7] = { ["name"] = "Permafrost", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135864 },
                [6] = { ["name"] = "Improved Cone of Cold", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135852 },
                [25] = { ["name"] = "Enduring Winter", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135862 },
                [24] = { ["name"] = "Brain Freeze", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236206 },
                [27] = { ["isExceptional"] = 1, ["name"] = "Deep Freeze", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236214 },
                [26] = { ["name"] = "Chilled to the Bone", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236208 },
                [20] = { ["name"] = "Arctic Winds", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135833 },
                [21] = { ["name"] = "Empowered Frostbolt", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135846 },
                [22] = { ["isExceptional"] = 1, ["name"] = "Summon Water Elemental", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135862 },
                [23] = { ["name"] = "Fingers of Frost", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236227 },
            },
        },
        ["PRIEST"] = {
            [1] = {
                [22] = { ["name"] = "Divine Aegis", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 237539 },
                [27] = { ["name"] = "Renewed Hope", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135923 },
                [26] = { ["name"] = "Grace", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 237543 },
                [25] = { ["name"] = "Twin Disciplines", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135969 },
                [24] = { ["isExceptional"] = 1, ["name"] = "Penance", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237545 },
                [23] = { ["name"] = "Rapture", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 237548 },
                [28] = { ["name"] = "Reflective Shield", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135940 },
                [21] = { ["name"] = "Aspiration", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 237537 },
                [20] = { ["name"] = "Focused Will", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135737 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Pain Suppression", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135936 },
                [18] = { ["name"] = "Improved Flash Heal", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135886 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Inner Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135863 },
                [1] = { ["name"] = "Martyrdom", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136107 },
                [15] = { ["name"] = "Absolution", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135868 },
                [3] = { ["name"] = "Mental Agility", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132156 },
                [2] = { ["isExceptional"] = 1, ["name"] = "Power Infusion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135939 },
                [5] = { ["name"] = "Improved Power Word: Shield", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135940 },
                [4] = { ["name"] = "Unbreakable Will", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135995 },
                [7] = { ["name"] = "Improved Inner Fire", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135926 },
                [6] = { ["name"] = "Improved Power Word: Fortitude", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135987 },
                [14] = { ["name"] = "Borrowed Time", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 237538 },
                [8] = { ["name"] = "Meditation", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136090 },
                [16] = { ["name"] = "Focused Power", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136158 },
                [17] = { ["name"] = "Enlightenment", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135740 },
                [13] = { ["name"] = "Mental Strength", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136031 },
                [12] = { ["name"] = "Silent Resolve", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136053 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Soul Warding", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135948 },
                [10] = { ["name"] = "Improved Mana Burn", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136170 },
            },
            [2] = {
                [27] = { ["name"] = "Body and Soul", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135982 },
                [26] = { ["isExceptional"] = 1, ["name"] = "Guardian Spirit", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237542 },
                [25] = { ["name"] = "Divine Providence", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 237541 },
                [24] = { ["name"] = "Serendipity", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 237549 },
                [23] = { ["name"] = "Test of Faith", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 237550 },
                [22] = { ["name"] = "Empowered Renew", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236254 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Circle of Healing", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135887 },
                [20] = { ["name"] = "Holy Concentration", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135905 },
                [19] = { ["name"] = "Empowered Healing", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135913 },
                [18] = { ["name"] = "Surge of Light", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135981 },
                [9] = { ["name"] = "Spell Warding", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135976 },
                [1] = { ["name"] = "Inspiration", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135928 },
                [15] = { ["name"] = "Blessed Recovery", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135877 },
                [3] = { ["name"] = "Spiritual Guidance", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135977 },
                [2] = { ["name"] = "Holy Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135967 },
                [5] = { ["name"] = "Spiritual Healing", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136057 },
                [4] = { ["name"] = "Searing Light", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135973 },
                [7] = { ["name"] = "Improved Healing", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135916 },
                [6] = { ["name"] = "Improved Renew", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135953 },
                [14] = { ["name"] = "Holy Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135949 },
                [8] = { ["name"] = "Healing Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135918 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Lightwell", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135980 },
                [17] = { ["name"] = "Blessed Resilience", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135878 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Spirit of Redemption", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132864 },
                [12] = { ["name"] = "Divine Fury", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135971 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Desperate Prayer", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135954 },
                [10] = { ["name"] = "Healing Prayers", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135943 },
            },
            [3] = {
                [27] = { ["name"] = "Improved Devouring Plague", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 252996 },
                [26] = { ["name"] = "Improved Spirit Tap", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136188 },
                [25] = { ["isExceptional"] = 1, ["name"] = "Dispersion", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237563 },
                [24] = { ["name"] = "Pain and Suffering", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 237567 },
                [23] = { ["isExceptional"] = 1, ["name"] = "Psychic Horror", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 237568 },
                [22] = { ["name"] = "Twisted Faith", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 237566 },
                [21] = { ["name"] = "Improved Shadowform", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136221 },
                [20] = { ["name"] = "Misery", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136176 },
                [19] = { ["name"] = "Mind Melt", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 237569 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Vampiric Touch", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135978 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Vampiric Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136230 },
                [1] = { ["name"] = "Shadow Weaving", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136123 },
                [15] = { ["name"] = "Improved Vampiric Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136165 },
                [3] = { ["name"] = "Shadow Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136126 },
                [2] = { ["name"] = "Darkness", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136223 },
                [5] = { ["name"] = "Shadow Affinity", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136205 },
                [4] = { ["name"] = "Spirit Tap", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136188 },
                [7] = { ["name"] = "Improved Shadow Word: Pain", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136207 },
                [6] = { ["name"] = "Improved Mind Blast", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136224 },
                [14] = { ["name"] = "Shadow Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136130 },
                [8] = { ["name"] = "Veiled Shadows", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135994 },
                [16] = { ["name"] = "Focused Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136035 },
                [17] = { ["name"] = "Shadow Power", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136204 },
                [13] = { ["name"] = "Improved Psychic Scream", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136184 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Silence", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136164 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Shadowform", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136200 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Mind Flay", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136208 },
            },
        },
        ["WARLOCK"] = {
            [1] = {
                [22] = { ["name"] = "Improved Felhunter", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136217 },
                [27] = { ["name"] = "Improved Fear", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136183 },
                [26] = { ["isExceptional"] = 1, ["name"] = "Haunt", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236298 },
                [25] = { ["name"] = "Eradication", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236295 },
                [24] = { ["name"] = "Everlasting Affliction", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236296 },
                [23] = { ["name"] = "Death's Embrace", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 237557 },
                [28] = { ["name"] = "Pandemic", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136227 },
                [21] = { ["name"] = "Empowered Corruption", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136118 },
                [20] = { ["name"] = "Shadow Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136198 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Unstable Affliction", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136228 },
                [18] = { ["name"] = "Contagion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136180 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Dark Pact", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136141 },
                [1] = { ["name"] = "Fel Concentration", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136157 },
                [15] = { ["name"] = "Improved Curse of Agony", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136139 },
                [3] = { ["name"] = "Improved Corruption", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136118 },
                [2] = { ["name"] = "Nightfall", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136223 },
                [5] = { ["name"] = "Suppression", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136230 },
                [4] = { ["name"] = "Soul Siphon", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136169 },
                [7] = { ["name"] = "Improved Life Tap", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136126 },
                [6] = { ["name"] = "Improved Curse of Weakness", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136138 },
                [14] = { ["name"] = "Improved Drain Soul", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136163 },
                [8] = { ["name"] = "Grim Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136127 },
                [16] = { ["name"] = "Malediction", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136137 },
                [17] = { ["name"] = "Improved Howl of Terror", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136147 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Curse of Exhaustion", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136162 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Amplify Curse", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136132 },
                [11] = { ["name"] = "Shadow Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136195 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Siphon Life", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136188 },
            },
            [2] = {
                [27] = { ["name"] = "Decimation", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135808 },
                [26] = { ["isExceptional"] = 1, ["name"] = "Metamorphosis", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237558 },
                [25] = { ["name"] = "Demonic Pact", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 237562 },
                [24] = { ["name"] = "Nemesis", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 237561 },
                [23] = { ["name"] = "Fel Synergy", ["tier"] = 1, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 237564 },
                [22] = { ["name"] = "Improved Demonic Tactics", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236299 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Demonic Empowerment", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236292 },
                [20] = { ["name"] = "Demonic Resilience", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136149 },
                [19] = { ["name"] = "Demonic Tactics", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136150 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Summon Felguard", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136216 },
                [9] = { ["name"] = "Improved Sayaad", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136220 },
                [1] = { ["name"] = "Improved Healthstone", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135230 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Soul Link", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136160 },
                [3] = { ["name"] = "Demonic Embrace", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136172 },
                [2] = { ["name"] = "Improved Imp", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136218 },
                [5] = { ["name"] = "Demonic Brutality", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136221 },
                [4] = { ["name"] = "Improved Health Funnel", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136168 },
                [7] = { ["name"] = "Master Summoner", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136164 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Fel Domination", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136082 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Mana Feed", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136171 },
                [8] = { ["name"] = "Fel Vitality", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135932 },
                [16] = { ["name"] = "Molten Core", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236301 },
                [17] = { ["name"] = "Demonic Aegis", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136185 },
                [13] = { ["name"] = "Demonic Knowledge", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136165 },
                [12] = { ["name"] = "Unholy Power", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136206 },
                [11] = { ["name"] = "Master Conjuror", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132386 },
                [10] = { ["name"] = "Master Demonologist", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136203 },
            },
            [3] = {
                [26] = { ["name"] = "Empowered Imp", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236294 },
                [25] = { ["isExceptional"] = 1, ["name"] = "Chaos Bolt", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236291 },
                [24] = { ["name"] = "Fire and Brimstone", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236297 },
                [23] = { ["name"] = "Improved Soul Leech", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236300 },
                [22] = { ["name"] = "Backdraft", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236290 },
                [21] = { ["name"] = "Molten Skin", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132221 },
                [20] = { ["name"] = "Backlash", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135823 },
                [19] = { ["name"] = "Nether Protection", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136178 },
                [18] = { ["name"] = "Soul Leech", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136214 },
                [9] = { ["name"] = "Ruin", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136207 },
                [1] = { ["name"] = "Cataclysm", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135831 },
                [15] = { ["name"] = "Pyroclasm", ["tier"] = 7, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135830 },
                [3] = { ["name"] = "Improved Shadow Bolt", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136197 },
                [2] = { ["name"] = "Bane", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136146 },
                [5] = { ["isExceptional"] = 1, ["name"] = "Shadowburn", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136191 },
                [4] = { ["name"] = "Improved Immolate", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135817 },
                [7] = { ["name"] = "Improved Searing Pain", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135827 },
                [6] = { ["name"] = "Destructive Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136133 },
                [14] = { ["name"] = "Intensity", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135819 },
                [8] = { ["name"] = "Emberstorm", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135826 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Shadowfury", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136201 },
                [17] = { ["name"] = "Shadow and Flame", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136196 },
                [13] = { ["name"] = "Demonic Power", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135809 },
                [12] = { ["name"] = "Aftermath", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135805 },
                [11] = { ["name"] = "Devastation", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135813 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Conflagrate", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135807 },
            },
        },
        ["ROGUE"] = {
            [1] = {
                [27] = { ["isExceptional"] = 1, ["name"] = "Hunger For Blood", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236276 },
                [26] = { ["name"] = "Cut to the Chase", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236269 },
                [25] = { ["name"] = "Focused Attacks", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236274 },
                [24] = { ["name"] = "Blood Spatter", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 236268 },
                [23] = { ["name"] = "Turn the Tables", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236284 },
                [22] = { ["name"] = "Deadly Brew", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236270 },
                [21] = { ["name"] = "Quick Recovery", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132301 },
                [20] = { ["name"] = "Deadened Nerves", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132286 },
                [19] = { ["name"] = "Fleet Footed", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132296 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Mutilate", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132304 },
                [9] = { ["name"] = "Improved Expose Armor", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132354 },
                [1] = { ["name"] = "Improved Poisons", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132273 },
                [15] = { ["name"] = "Vile Poisons", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132293 },
                [3] = { ["name"] = "Malice", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132277 },
                [2] = { ["name"] = "Lethality", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132109 },
                [5] = { ["name"] = "Ruthlessness", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132122 },
                [4] = { ["name"] = "Remorseless Attacks", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132151 },
                [7] = { ["name"] = "Improved Eviscerate", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132292 },
                [6] = { ["name"] = "Murder", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136147 },
                [14] = { ["name"] = "Vigor", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136023 },
                [8] = { ["name"] = "Puncturing Wounds", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132090 },
                [16] = { ["name"] = "Master Poisoner", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132108 },
                [17] = { ["name"] = "Find Weakness", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132295 },
                [13] = { ["name"] = "Seal Fate", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136130 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Overkill", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132205 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Cold Blood", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135988 },
                [10] = { ["name"] = "Improved Kidney Shot", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132298 },
            },
            [2] = {
                [22] = { ["name"] = "Combat Potency", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135673 },
                [27] = { ["name"] = "Prey on the Weak", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236278 },
                [26] = { ["name"] = "Savage Combat", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132100 },
                [25] = { ["name"] = "Unfair Advantage", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236285 },
                [24] = { ["name"] = "Throwing Specialization", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 236282 },
                [23] = { ["name"] = "Improved Slice and Dice", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132306 },
                [28] = { ["isExceptional"] = 1, ["name"] = "Killing Spree", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236277 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Surprise Attacks", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132308 },
                [20] = { ["name"] = "Nerves of Steel", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132300 },
                [19] = { ["name"] = "Blade Twisting", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132283 },
                [18] = { ["name"] = "Vitality", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132353 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Adrenaline Rush", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136206 },
                [1] = { ["name"] = "Precision", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132222 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Riposte", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132336 },
                [3] = { ["name"] = "Mace Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 133476 },
                [2] = { ["name"] = "Close Quarters Combat", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135641 },
                [5] = { ["name"] = "Deflection", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132269 },
                [4] = { ["name"] = "Lightning Reflexes", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136047 },
                [7] = { ["name"] = "Improved Gouge", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132155 },
                [6] = { ["name"] = "Improved Sinister Strike", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136189 },
                [14] = { ["name"] = "Hack and Slash", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135328 },
                [8] = { ["name"] = "Endurance", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136205 },
                [16] = { ["name"] = "Aggression", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132275 },
                [17] = { ["name"] = "Weapon Expertise", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135882 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Blade Flurry", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132350 },
                [12] = { ["name"] = "Improved Sprint", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132307 },
                [11] = { ["name"] = "Dual Wield Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132147 },
                [10] = { ["name"] = "Improved Kick", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132219 },
            },
            [3] = {
                [22] = { ["name"] = "Cheat Death", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132285 },
                [27] = { ["isExceptional"] = 1, ["name"] = "Shadow Dance", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236279 },
                [26] = { ["name"] = "Slaughter from the Shadows", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236280 },
                [25] = { ["name"] = "Filthy Tricks", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236287 },
                [24] = { ["name"] = "Honor Among Thieves", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236275 },
                [23] = { ["name"] = "Waylay", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236286 },
                [28] = { ["name"] = "Relentless Strikes", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132340 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Shadowstep", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132303 },
                [20] = { ["name"] = "Master of Subtlety", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132299 },
                [19] = { ["name"] = "Sinister Calling", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132305 },
                [18] = { ["name"] = "Enveloping Shadows", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132291 },
                [9] = { ["name"] = "Dirty Deeds", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136220 },
                [1] = { ["name"] = "Master of Deception", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136129 },
                [15] = { ["name"] = "Sleight of Hand", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132294 },
                [3] = { ["name"] = "Initiative", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136159 },
                [2] = { ["name"] = "Camouflage", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132320 },
                [5] = { ["name"] = "Elusiveness", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135994 },
                [4] = { ["name"] = "Setup", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136056 },
                [7] = { ["name"] = "Dirty Tricks", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132310 },
                [6] = { ["name"] = "Opportunity", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132366 },
                [14] = { ["name"] = "Serrated Blades", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135315 },
                [8] = { ["name"] = "Improved Ambush", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132282 },
                [16] = { ["name"] = "Heightened Senses", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132089 },
                [17] = { ["name"] = "Deadliness", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135540 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Hemorrhage", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 136168 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Premeditation", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136183 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Ghostly Strike", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136136 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Preparation", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136121 },
            },
        },
        ["DRUID"] = {
            [1] = {
                [22] = { ["name"] = "Eclipse", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236151 },
                [27] = { ["name"] = "Improved Insect Swarm", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136045 },
                [26] = { ["name"] = "Genesis", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135730 },
                [25] = { ["name"] = "Earth and Moon", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 236150 },
                [24] = { ["isExceptional"] = 1, ["name"] = "Starfall", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236168 },
                [23] = { ["name"] = "Gale Winds", ["tier"] = 9, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 236154 },
                [28] = { ["name"] = "Nature's Splendor", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136060 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Typhoon", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236170 },
                [20] = { ["name"] = "Owlkin Frenzy", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236163 },
                [19] = { ["name"] = "Improved Moonkin Form", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236156 },
                [18] = { ["name"] = "Nature's Majesty", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135138 },
                [9] = { ["name"] = "Moonfury", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136057 },
                [1] = { ["name"] = "Starlight Wrath", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136006 },
                [15] = { ["name"] = "Improved Faerie Fire", ["tier"] = 7, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136033 },
                [3] = { ["name"] = "Nature's Reach", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136065 },
                [2] = { ["name"] = "Improved Moonfire", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136096 },
                [5] = { ["name"] = "Moonglow", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136087 },
                [4] = { ["name"] = "Brambles", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136104 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Insect Swarm", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136045 },
                [6] = { ["name"] = "Celestial Focus", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135753 },
                [14] = { ["name"] = "Dreamstate", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132123 },
                [8] = { ["name"] = "Nature's Grace", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136062 },
                [16] = { ["name"] = "Wrath of Cenarius", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132146 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Force of Nature", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132129 },
                [13] = { ["name"] = "Balance of Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132113 },
                [12] = { ["name"] = "Lunar Guidance", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132132 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Moonkin Form", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136036 },
                [10] = { ["name"] = "Vengeance", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136075 },
            },
            [2] = {
                [30] = { ["name"] = "Primal Gore", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132140 },
                [21] = { ["name"] = "Improved Leader of the Pack", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136112 },
                [22] = { ["name"] = "Primal Precision", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 236165 },
                [27] = { ["isExceptional"] = 1, ["name"] = "Berserk", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236149 },
                [26] = { ["name"] = "King of the Jungle", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236159 },
                [25] = { ["name"] = "Improved Mangle", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132135 },
                [24] = { ["name"] = "Infected Wounds", ["tier"] = 8, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 236158 },
                [23] = { ["name"] = "Rend and Tear", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 236164 },
                [28] = { ["name"] = "Protector of the Pack", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132117 },
                [29] = { ["name"] = "Natural Reaction", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132091 },
                [20] = { ["name"] = "Mangle", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132135 },
                [19] = { ["name"] = "Predatory Instincts", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132138 },
                [18] = { ["name"] = "Survival of the Fittest", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132126 },
                [9] = { ["name"] = "Predatory Strikes", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132185 },
                [1] = { ["name"] = "Thick Hide", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134355 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Survival Instincts", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236169 },
                [3] = { ["name"] = "Ferocity", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132190 },
                [2] = { ["name"] = "Feral Aggression", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132121 },
                [5] = { ["name"] = "Sharpened Claws", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134297 },
                [4] = { ["name"] = "Brutal Impact", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132114 },
                [7] = { ["name"] = "Primal Fury", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132278 },
                [6] = { ["name"] = "Feral Instinct", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132089 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Leader of the Pack", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136112 },
                [8] = { ["name"] = "Shredding Attacks", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136231 },
                [16] = { ["name"] = "Nurturing Instinct", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132130 },
                [17] = { ["name"] = "Primal Tenacity", ["tier"] = 7, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132139 },
                [13] = { ["name"] = "Heart of the Wild", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135879 },
                [12] = { ["name"] = "Feral Swiftness", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136095 },
                [11] = { ["name"] = "Savage Fury", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132141 },
                [10] = { ["name"] = "Feral Charge", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132183 },
            },
            [3] = {
                [27] = { ["name"] = "Improved Barkskin", ["tier"] = 10, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136097 },
                [26] = { ["name"] = "Improved Tree of Life", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236157 },
                [25] = { ["name"] = "Revitalize", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 236166 },
                [24] = { ["name"] = "Living Seed", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 236155 },
                [23] = { ["isExceptional"] = 1, ["name"] = "Wild Growth", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236153 },
                [22] = { ["name"] = "Gift of the Earthmother", ["tier"] = 10, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 236160 },
                [21] = { ["name"] = "Master Shapeshifter", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236161 },
                [20] = { ["name"] = "Living Spirit", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136037 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Tree of Life", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132145 },
                [18] = { ["name"] = "Natural Perfection", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132137 },
                [9] = { ["name"] = "Intensity", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135863 },
                [1] = { ["name"] = "Improved Mark of the Wild", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136078 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Swiftmend", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 134914 },
                [3] = { ["name"] = "Nature's Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136042 },
                [2] = { ["name"] = "Furor", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135881 },
                [5] = { ["name"] = "Nature's Bounty", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136085 },
                [4] = { ["name"] = "Naturalist", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136041 },
                [7] = { ["name"] = "Omen of Clarity", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136017 },
                [6] = { ["name"] = "Natural Shapeshifter", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136116 },
                [14] = { ["name"] = "Tranquil Spirit", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135900 },
                [8] = { ["name"] = "Gift of Nature", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136074 },
                [16] = { ["name"] = "Empowered Touch", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132125 },
                [17] = { ["name"] = "Empowered Rejuvenation", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132124 },
                [13] = { ["name"] = "Improved Tranquility", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136107 },
                [12] = { ["name"] = "Subtlety", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132150 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Nature's Swiftness", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136076 },
                [10] = { ["name"] = "Improved Rejuvenation", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136081 },
            },
        },
        ["DEATHKNIGHT"] = {
            [1] = {
                [22] = { ["name"] = "Spell Deflection", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 237531 },
                [27] = { ["name"] = "Two-Handed Weapon Specialization", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135378 },
                [26] = { ["name"] = "Abomination's Might", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 236310 },
                [25] = { ["name"] = "Death Rune Mastery", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135372 },
                [24] = { ["name"] = "Blood Gorged", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136080 },
                [23] = { ["isExceptional"] = 1, ["name"] = "Vampiric Blood", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136168 },
                [28] = { ["name"] = "Improved Death Strike", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 237517 },
                [21] = { ["name"] = "Blade Barrier", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132330 },
                [20] = { ["name"] = "Bloody Strikes", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135772 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Dancing Rune Weapon", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135277 },
                [18] = { ["name"] = "Bloodworms", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136211 },
                [9] = { ["name"] = "Scent of Blood", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132284 },
                [1] = { ["name"] = "Improved Blood Presence", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135770 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Heart Strike", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135675 },
                [3] = { ["name"] = "Butchery", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132455 },
                [2] = { ["name"] = "Bladed Armor", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135067 },
                [5] = { ["name"] = "Improved Rune Tap", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 237529 },
                [4] = { ["isExceptional"] = 1, ["name"] = "Rune Tap", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 237529 },
                [7] = { ["name"] = "Bloody Vengeance", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132090 },
                [6] = { ["name"] = "Dark Conviction", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 237518 },
                [14] = { ["name"] = "Sudden Doom", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136181 },
                [8] = { ["name"] = "Subversion", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 237533 },
                [16] = { ["name"] = "Might of Mograine", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135771 },
                [17] = { ["name"] = "Will of the Necropolis", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132094 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Unholy Frenzy", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237512 },
                [12] = { ["name"] = "Vendetta", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 237536 },
                [11] = { ["name"] = "Veteran of the Third War", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136005 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Mark of Blood", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 132205 },
            },
            [2] = {
                [21] = { ["name"] = "Guile of Gorefiend", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132373 },
                [22] = { ["name"] = "Icy Talons", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 252994 },
                [27] = { ["name"] = "Improved Icy Talons", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 252994 },
                [26] = { ["isExceptional"] = 1, ["name"] = "Lichborne", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136187 },
                [25] = { ["name"] = "Blood of the North", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135714 },
                [24] = { ["name"] = "Annihilation", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135609 },
                [23] = { ["name"] = "Killing Machine", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135305 },
                [28] = { ["name"] = "Chilblains", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135864 },
                [29] = { ["name"] = "Threat of Thassarian", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132148 },
                [20] = { ["name"] = "Icy Reach", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135859 },
                [19] = { ["name"] = "Improved Icy Touch", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 237526 },
                [18] = { ["name"] = "Glacier Rot", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136083 },
                [9] = { ["name"] = "Frigid Dreadplate", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132734 },
                [1] = { ["name"] = "Toughness", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135892 },
                [15] = { ["name"] = "Runic Power Mastery", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135728 },
                [3] = { ["name"] = "Black Ice", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136141 },
                [2] = { ["name"] = "Endless Winter", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136223 },
                [5] = { ["isExceptional"] = 1, ["name"] = "Unbreakable Armor", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132388 },
                [4] = { ["isExceptional"] = 1, ["name"] = "Frost Strike", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237520 },
                [7] = { ["name"] = "Chill of the Grave", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135849 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Deathchill", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 136213 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Hungering Cold", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135152 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Howling Blast", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135833 },
                [16] = { ["name"] = "Nerves of Cold Steel", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132147 },
                [17] = { ["name"] = "Improved Frost Presence", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135773 },
                [13] = { ["name"] = "Tundra Stalker", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136107 },
                [12] = { ["name"] = "Acclimation", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135791 },
                [11] = { ["name"] = "Merciless Combat", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135294 },
                [10] = { ["name"] = "Rime", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135840 },
            },
            [3] = {
                [31] = { ["name"] = "Desolation", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136224 },
                [30] = { ["name"] = "Desecration", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136199 },
                [21] = { ["name"] = "On a Pale Horse", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 237534 },
                [22] = { ["name"] = "Ebon Plaguebringer", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132095 },
                [27] = { ["name"] = "Anticipation", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136056 },
                [26] = { ["isExceptional"] = 1, ["name"] = "Scourge Strike", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 237530 },
                [25] = { ["isExceptional"] = 1, ["name"] = "Ghoul Frenzy", ["tier"] = 7, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 132152 },
                [24] = { ["name"] = "Vicious Strikes", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135774 },
                [23] = { ["name"] = "Necrosis", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135695 },
                [28] = { ["isExceptional"] = 1, ["name"] = "Anti-Magic Zone", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237510 },
                [29] = { ["name"] = "Night of the Dead", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 237511 },
                [20] = { ["name"] = "Rage of Rivendare", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135564 },
                [19] = { ["name"] = "Unholy Command", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 237532 },
                [18] = { ["name"] = "Improved Unholy Presence", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135775 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Summon Gargoyle", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132182 },
                [1] = { ["name"] = "Virulence", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136126 },
                [15] = { ["name"] = "Outbreak", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136182 },
                [3] = { ["name"] = "Ravenous Dead", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 237524 },
                [2] = { ["name"] = "Morbidity", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136144 },
                [5] = { ["name"] = "Epidemic", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136207 },
                [4] = { ["name"] = "Crypt Fever", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136066 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Corpse Explosion", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132099 },
                [6] = { ["name"] = "Master of Ghouls", ["tier"] = 6, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 136119 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Bone Shield", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132728 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Unholy Blight", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136132 },
                [16] = { ["name"] = "Magic Suppression", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136120 },
                [17] = { ["name"] = "Dirge", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136194 },
                [13] = { ["name"] = "Impurity", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136196 },
                [12] = { ["name"] = "Blood-Caked Blade", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132109 },
                [11] = { ["name"] = "Wandering Plague", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136127 },
                [10] = { ["name"] = "Reaping", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136195 },
            },
        },
        ["SHAMAN"] = {
            [1] = {
                [25] = { ["name"] = "Booming Echoes", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135782 },
                [24] = { ["name"] = "Shamanism", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136234 },
                [23] = { ["isExceptional"] = 1, ["name"] = "Thunderstorm", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237589 },
                [22] = { ["name"] = "Storm, Earth and Fire", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 237588 },
                [21] = { ["name"] = "Lava Flows", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 237583 },
                [20] = { ["name"] = "Astral Shift", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 237572 },
                [19] = { ["name"] = "Elemental Oath", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 237576 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Totem of Wrath", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135829 },
                [9] = { ["name"] = "Reverberation", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135850 },
                [1] = { ["name"] = "Call of Flame", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135817 },
                [15] = { ["name"] = "Unrelenting Storm", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136111 },
                [3] = { ["name"] = "Concussion", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135807 },
                [2] = { ["name"] = "Call of Thunder", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136014 },
                [5] = { ["name"] = "Elemental Fury", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135830 },
                [4] = { ["name"] = "Convection", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136116 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Elemental Mastery", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136115 },
                [6] = { ["name"] = "Improved Fire Nova", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135824 },
                [14] = { ["name"] = "Elemental Devastation", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135791 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Elemental Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136170 },
                [16] = { ["name"] = "Elemental Precision", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136028 },
                [17] = { ["name"] = "Lightning Overload", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136050 },
                [13] = { ["name"] = "Eye of the Storm", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136213 },
                [12] = { ["name"] = "Elemental Reach", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136099 },
                [11] = { ["name"] = "Elemental Warding", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136094 },
                [10] = { ["name"] = "Lightning Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135990 },
            },
            [2] = {
                [21] = { ["name"] = "Improved Stormstrike", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 237581 },
                [22] = { ["name"] = "Static Shock", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 237587 },
                [27] = { ["name"] = "Earth's Grasp", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136097 },
                [26] = { ["name"] = "Mental Dexterity", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136012 },
                [25] = { ["isExceptional"] = 1, ["name"] = "Feral Spirit", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 237577 },
                [24] = { ["name"] = "Maelstrom Weapon", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 237584 },
                [23] = { ["name"] = "Earthen Power", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136024 },
                [28] = { ["isExceptional"] = 1, ["name"] = "Lava Lash", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 236289 },
                [29] = { ["name"] = "Frozen Power", ["tier"] = 6, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135776 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Shamanistic Rage", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136088 },
                [19] = { ["name"] = "Dual Wield Specialization", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132148 },
                [18] = { ["name"] = "Mental Quickness", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136055 },
                [9] = { ["name"] = "Ancestral Knowledge", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136162 },
                [1] = { ["name"] = "Anticipation", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136056 },
                [15] = { ["name"] = "Improved Windfury Totem", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136114 },
                [3] = { ["name"] = "Improved Ghost Wolf", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136095 },
                [2] = { ["name"] = "Flurry", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132152 },
                [5] = { ["name"] = "Guardian Totems", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136098 },
                [4] = { ["name"] = "Improved Shields", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136051 },
                [7] = { ["name"] = "Elemental Weapons", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135814 },
                [6] = { ["name"] = "Enhancing Totems", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136023 },
                [14] = { ["name"] = "Weapon Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132215 },
                [8] = { ["name"] = "Thundering Strikes", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132325 },
                [16] = { ["name"] = "Unleashed Rage", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136110 },
                [17] = { ["name"] = "Dual Wield", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132147 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Stormstrike", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132314 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Shamanistic Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136027 },
                [11] = { ["name"] = "Spirit Weapons", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132269 },
                [10] = { ["name"] = "Toughness", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135892 },
            },
            [3] = {
                [26] = { ["isExceptional"] = 1, ["name"] = "Cleanse Spirit", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 236288 },
                [25] = { ["isExceptional"] = 1, ["name"] = "Riptide", ["tier"] = 11, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 252995 },
                [24] = { ["name"] = "Tidal Waves", ["tier"] = 10, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 237590 },
                [23] = { ["name"] = "Ancestral Awakening", ["tier"] = 9, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 237571 },
                [22] = { ["name"] = "Blessing of the Eternals", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 237573 },
                [21] = { ["name"] = "Improved Earth Shield", ["tier"] = 9, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136089 },
                [20] = { ["name"] = "Nature's Guardian", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136060 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Earth Shield", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136089 },
                [18] = { ["name"] = "Improved Chain Heal", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136042 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Nature's Swiftness", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136076 },
                [1] = { ["name"] = "Ancestral Healing", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136109 },
                [15] = { ["name"] = "Healing Way", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136044 },
                [3] = { ["name"] = "Improved Water Shield", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132315 },
                [2] = { ["isExceptional"] = 1, ["name"] = "Tidal Force", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135845 },
                [5] = { ["name"] = "Healing Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136043 },
                [4] = { ["name"] = "Improved Healing Wave", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136052 },
                [7] = { ["name"] = "Improved Reincarnation", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136080 },
                [6] = { ["name"] = "Restorative Totems", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136053 },
                [14] = { ["name"] = "Healing Grace", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136041 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Mana Tide Totem", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135861 },
                [16] = { ["name"] = "Focused Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136035 },
                [17] = { ["name"] = "Nature's Blessing", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136059 },
                [13] = { ["name"] = "Totemic Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136057 },
                [12] = { ["name"] = "Tidal Mastery", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136107 },
                [11] = { ["name"] = "Tidal Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135859 },
                [10] = { ["name"] = "Purification", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135865 },
            },
        },
    }
elseif (isTBC) then
    lib.talents_table = lib.talents_table or {
        ["HUNTER"] = {
            [1] = {
                [21] = { ["name"] = "The Beast Within", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132166 },
                [20] = { ["name"] = "Serpent's Swiftness", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132209 },
                [19] = { ["name"] = "Catlike Reflexes", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132167 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Bestial Wrath", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132127 },
                [9] = { ["name"] = "Unleashed Fury", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132091 },
                [1] = { ["name"] = "Improved Aspect of the Hawk", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136076 },
                [15] = { ["name"] = "Animal Handler", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132158 },
                [3] = { ["name"] = "Focused Fire", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132210 },
                [2] = { ["name"] = "Endurance Training", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136080 },
                [5] = { ["name"] = "Thick Hide", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134355 },
                [4] = { ["name"] = "Improved Aspect of the Monkey", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132159 },
                [7] = { ["name"] = "Pathfinding", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132242 },
                [6] = { ["name"] = "Improved Revive Pet", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132163 },
                [14] = { ["name"] = "Bestial Discipline", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136006 },
                [8] = { ["name"] = "Bestial Swiftness", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132120 },
                [16] = { ["name"] = "Frenzy", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134296 },
                [17] = { ["name"] = "Ferocious Inspiration", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132173 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Intimidation", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132111 },
                [12] = { ["name"] = "Spirit Bond", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132121 },
                [11] = { ["name"] = "Ferocity", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134297 },
                [10] = { ["name"] = "Improved Mend Pet", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132179 },
            },
            [2] = {
                [20] = { ["isExceptional"] = 1, ["name"] = "Silencing Shot", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132323 },
                [19] = { ["name"] = "Master Marksman", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132177 },
                [18] = { ["name"] = "Improved Barrage", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132330 },
                [9] = { ["name"] = "Improved Stings", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132204 },
                [1] = { ["name"] = "Improved Concussive Shot", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135860 },
                [15] = { ["name"] = "Ranged Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135615 },
                [3] = { ["name"] = "Improved Hunter's Mark", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132212 },
                [2] = { ["name"] = "Lethal Shots", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132312 },
                [5] = { ["name"] = "Go for the Throat", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132174 },
                [4] = { ["name"] = "Efficiency", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135865 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Aimed Shot", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135130 },
                [6] = { ["name"] = "Improved Arcane Shot", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132218 },
                [14] = { ["name"] = "Combat Experience", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132168 },
                [8] = { ["name"] = "Rapid Killing", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132205 },
                [16] = { ["name"] = "Careful Aim", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132217 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Trueshot Aura", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132329 },
                [13] = { ["name"] = "Barrage", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132330 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Scatter Shot", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132153 },
                [11] = { ["name"] = "Concussive Barrage", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135753 },
                [10] = { ["name"] = "Mortal Shots", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132271 },
            },
            [3] = {
                [23] = { ["isExceptional"] = 1, ["name"] = "Readiness", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132206 },
                [22] = { ["name"] = "Master Tactician", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132178 },
                [21] = { ["name"] = "Expose Weakness", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132295 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Wyvern Sting", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135125 },
                [19] = { ["name"] = "Thrill of the Hunt", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132216 },
                [18] = { ["name"] = "Lightning Reflexes", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136047 },
                [9] = { ["name"] = "Survivalist", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136223 },
                [1] = { ["name"] = "Monster Slaying", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 134154 },
                [15] = { ["name"] = "Killer Instinct", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135881 },
                [3] = { ["name"] = "Hawk Eye", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132327 },
                [2] = { ["name"] = "Humanoid Slaying", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135942 },
                [5] = { ["name"] = "Entrapment", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136100 },
                [4] = { ["name"] = "Savage Strikes", ["tier"] = 1, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132277 },
                [7] = { ["name"] = "Improved Wing Clip", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132309 },
                [6] = { ["name"] = "Deflection", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132269 },
                [14] = { ["name"] = "Survival Instincts", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132214 },
                [8] = { ["name"] = "Clever Traps", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136106 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Counterattack", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132336 },
                [17] = { ["name"] = "Resourcefulness", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132207 },
                [13] = { ["name"] = "Improved Feign Death", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132293 },
                [12] = { ["name"] = "Surefooted", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132219 },
                [11] = { ["name"] = "Trap Mastery", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132149 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Deterrence", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132369 },
            },
        },
        ["WARRIOR"] = {
            [1] = {
                [23] = { ["isExceptional"] = 1, ["name"] = "Endless Rage", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132344 },
                [22] = { ["name"] = "Improved Mortal Strike", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132355 },
                [21] = { ["name"] = "Second Wind", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132175 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Mortal Strike", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132355 },
                [19] = { ["name"] = "Blood Frenzy", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132334 },
                [18] = { ["name"] = "Improved Disciplines", ["tier"] = 6, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132346 },
                [9] = { ["name"] = "Deep Wounds", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132090 },
                [1] = { ["name"] = "Improved Heroic Strike", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132282 },
                [15] = { ["name"] = "Sword Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135328 },
                [3] = { ["name"] = "Improved Rend", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132155 },
                [2] = { ["name"] = "Deflection", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132269 },
                [5] = { ["name"] = "Iron Will", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135995 },
                [4] = { ["name"] = "Improved Charge", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132337 },
                [7] = { ["name"] = "Improved Overpower", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135275 },
                [6] = { ["name"] = "Improved Thunder Clap", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132326 },
                [14] = { ["name"] = "Mace Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 133476 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Anger Management", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135881 },
                [16] = { ["name"] = "Improved Intercept", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132307 },
                [17] = { ["name"] = "Improved Hamstring", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132316 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Death Wish", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136146 },
                [12] = { ["name"] = "Poleaxe Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132397 },
                [11] = { ["name"] = "Impale", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132312 },
                [10] = { ["name"] = "Two-Handed Weapon Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132400 },
            },
            [2] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Rampage", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132352 },
                [20] = { ["name"] = "Improved Berserker Stance", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132275 },
                [19] = { ["name"] = "Improved Whirlwind", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132369 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Bloodthirst", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136012 },
                [9] = { ["name"] = "Dual Wield Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132147 },
                [1] = { ["name"] = "Booming Voice", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136075 },
                [15] = { ["name"] = "Improved Berserker Rage", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136009 },
                [3] = { ["name"] = "Improved Demoralizing Shout", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132366 },
                [2] = { ["name"] = "Cruelty", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132292 },
                [5] = { ["name"] = "Improved Cleave", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132338 },
                [4] = { ["name"] = "Unbridled Wrath", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136097 },
                [7] = { ["name"] = "Blood Craze", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136218 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Piercing Howl", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136147 },
                [14] = { ["name"] = "Weapon Mastery", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132367 },
                [8] = { ["name"] = "Commanding Presence", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136035 },
                [16] = { ["name"] = "Flurry", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132152 },
                [17] = { ["name"] = "Precision", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132222 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Sweeping Strikes", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132306 },
                [12] = { ["name"] = "Improved Slam", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132340 },
                [11] = { ["name"] = "Enrage", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136224 },
                [10] = { ["name"] = "Improved Execute", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135358 },
            },
            [3] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Devastate", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135291 },
                [21] = { ["name"] = "Vitality", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 133123 },
                [20] = { ["name"] = "Focused Rage", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132345 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Shield Slam", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 134951 },
                [18] = { ["name"] = "Improved Defensive Stance", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132341 },
                [9] = { ["name"] = "Defiance", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132347 },
                [1] = { ["name"] = "Improved Bloodrage", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132277 },
                [15] = { ["name"] = "Improved Shield Bash", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132357 },
                [3] = { ["name"] = "Anticipation", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136056 },
                [2] = { ["name"] = "Tactical Mastery", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136031 },
                [5] = { ["name"] = "Toughness", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135892 },
                [4] = { ["name"] = "Shield Specialization", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 134952 },
                [7] = { ["name"] = "Improved Shield Block", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132110 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Last Stand", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135871 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Concussion Blow", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132325 },
                [8] = { ["name"] = "Improved Revenge", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132353 },
                [16] = { ["name"] = "Shield Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132360 },
                [17] = { ["name"] = "One-Handed Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135321 },
                [13] = { ["name"] = "Improved Shield Wall", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132362 },
                [12] = { ["name"] = "Improved Taunt", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136080 },
                [11] = { ["name"] = "Improved Disarm", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132343 },
                [10] = { ["name"] = "Improved Sunder Armor", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132363 },
            },
        },
        ["PALADIN"] = {
            [1] = {
                [20] = { ["isExceptional"] = 1, ["name"] = "Divine Illumination", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135895 },
                [19] = { ["name"] = "Holy Guidance", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135921 },
                [18] = { ["name"] = "Blessed Life", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135876 },
                [9] = { ["name"] = "Illumination", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135913 },
                [1] = { ["name"] = "Divine Strength", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132154 },
                [15] = { ["name"] = "Holy Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135938 },
                [3] = { ["name"] = "Spiritual Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135736 },
                [2] = { ["name"] = "Divine Intellect", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136090 },
                [5] = { ["name"] = "Healing Light", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135920 },
                [4] = { ["name"] = "Improved Seal of Righteousness", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132325 },
                [7] = { ["name"] = "Improved Lay on Hands", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135928 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Aura Mastery", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135872 },
                [14] = { ["name"] = "Purifying Power", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135950 },
                [8] = { ["name"] = "Unyielding Faith", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135984 },
                [16] = { ["name"] = "Light's Grace", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135931 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Holy Shock", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135972 },
                [13] = { ["name"] = "Sanctified Light", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135917 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Divine Favor", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135915 },
                [11] = { ["name"] = "Pure of Heart", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135948 },
                [10] = { ["name"] = "Improved Blessing of Wisdom", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135970 },
            },
            [2] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Avenger's Shield", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135874 },
                [21] = { ["name"] = "Combat Expertise", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135986 },
                [20] = { ["name"] = "Ardent Defender", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135870 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Holy Shield", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135880 },
                [18] = { ["name"] = "Improved Holy Shield", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135880 },
                [9] = { ["name"] = "Anticipation", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135994 },
                [1] = { ["name"] = "Improved Devotion Aura", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135893 },
                [15] = { ["name"] = "Reckoning", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135882 },
                [3] = { ["name"] = "Precision", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132282 },
                [2] = { ["name"] = "Redoubt", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132110 },
                [5] = { ["name"] = "Toughness", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135892 },
                [4] = { ["name"] = "Guardian's Favor", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135964 },
                [7] = { ["name"] = "Improved Righteous Fury", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135962 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Blessing of Kings", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135995 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Blessing of Sanctuary", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136051 },
                [8] = { ["name"] = "Shield Specialization", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134952 },
                [16] = { ["name"] = "Sacred Duty", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135896 },
                [17] = { ["name"] = "One-Handed Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135321 },
                [13] = { ["name"] = "Spell Warding", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135925 },
                [12] = { ["name"] = "Improved Concentration Aura", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135933 },
                [11] = { ["name"] = "Improved Hammer of Justice", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135963 },
                [10] = { ["name"] = "Stoicism", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135978 },
            },
            [3] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Crusader Strike", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135891 },
                [21] = { ["name"] = "Fanaticism", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135905 },
                [20] = { ["name"] = "Divine Purpose", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135897 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Repentance", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135942 },
                [18] = { ["name"] = "Sanctified Seals", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135924 },
                [9] = { ["name"] = "Pursuit of Justice", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135937 },
                [1] = { ["name"] = "Improved Blessing of Might", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135906 },
                [15] = { ["name"] = "Improved Sanctity Aura", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135934 },
                [3] = { ["name"] = "Improved Judgement", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135959 },
                [2] = { ["name"] = "Benediction", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135863 },
                [5] = { ["name"] = "Deflection", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132269 },
                [4] = { ["name"] = "Improved Seal of the Crusader", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135924 },
                [7] = { ["name"] = "Conviction", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135957 },
                [6] = { ["name"] = "Vindication", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135985 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Sanctity Aura", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135934 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Seal of Command", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132347 },
                [16] = { ["name"] = "Vengeance", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132275 },
                [17] = { ["name"] = "Sanctified Judgement", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135959 },
                [13] = { ["name"] = "Two-Handed Weapon Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 133041 },
                [12] = { ["name"] = "Crusade", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135889 },
                [11] = { ["name"] = "Improved Retribution Aura", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135873 },
                [10] = { ["name"] = "Eye for an Eye", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135904 },
            },
        },
        ["MAGE"] = {
            [1] = {
                [23] = { ["isExceptional"] = 1, ["name"] = "Slow", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136091 },
                [22] = { ["name"] = "Mind Mastery", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135740 },
                [21] = { ["name"] = "Spell Power", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135734 },
                [20] = { ["isExceptional"] = 1, ["name"] = "Arcane Power", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136048 },
                [19] = { ["name"] = "Empowered Arcane Missiles", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136096 },
                [18] = { ["name"] = "Arcane Potency", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135732 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Arcane Fortitude", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 135733 },
                [1] = { ["name"] = "Arcane Subtlety", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135894 },
                [15] = { ["name"] = "Arcane Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136129 },
                [3] = { ["name"] = "Improved Arcane Missiles", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136096 },
                [2] = { ["name"] = "Arcane Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135892 },
                [5] = { ["name"] = "Magic Absorption", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136011 },
                [4] = { ["name"] = "Wand Specialization", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135463 },
                [7] = { ["name"] = "Magic Attunement", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136006 },
                [6] = { ["name"] = "Arcane Concentration", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136170 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Presence of Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136031 },
                [8] = { ["name"] = "Arcane Impact", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136116 },
                [16] = { ["name"] = "Prismatic Cloak", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135752 },
                [17] = { ["name"] = "Arcane Instability", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136222 },
                [13] = { ["name"] = "Improved Blink", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135736 },
                [12] = { ["name"] = "Arcane Meditation", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136208 },
                [11] = { ["name"] = "Improved Counterspell", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135856 },
                [10] = { ["name"] = "Improved Mana Shield", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136153 },
            },
            [2] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Dragon's Breath", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 134153 },
                [21] = { ["name"] = "Empowered Fireball", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135812 },
                [20] = { ["name"] = "Molten Fury", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135822 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Combustion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135824 },
                [18] = { ["name"] = "Pyromaniac", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135789 },
                [9] = { ["name"] = "Burning Soul", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135805 },
                [1] = { ["name"] = "Improved Fireball", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135812 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Blast Wave", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135903 },
                [3] = { ["name"] = "Ignite", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135818 },
                [2] = { ["name"] = "Impact", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135821 },
                [5] = { ["name"] = "Improved Fire Blast", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135807 },
                [4] = { ["name"] = "Flame Throwing", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135815 },
                [7] = { ["name"] = "Improved Flamestrike", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135826 },
                [6] = { ["name"] = "Incineration", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135813 },
                [14] = { ["name"] = "Critical Mass", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136115 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Pyroblast", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135808 },
                [16] = { ["name"] = "Blazing Speed", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135788 },
                [17] = { ["name"] = "Fire Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135817 },
                [13] = { ["name"] = "Playing with Fire", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135823 },
                [12] = { ["name"] = "Master of Elements", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135820 },
                [11] = { ["name"] = "Molten Shields", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135806 },
                [10] = { ["name"] = "Improved Scorch", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135827 },
            },
            [3] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Summon Water Elemental", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135862 },
                [21] = { ["name"] = "Empowered Frostbolt", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135846 },
                [20] = { ["name"] = "Arctic Winds", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135833 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Ice Barrier", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135988 },
                [18] = { ["name"] = "Winter's Chill", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135836 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Icy Veins", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135838 },
                [1] = { ["name"] = "Frost Warding", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135850 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Cold Snap", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135865 },
                [3] = { ["name"] = "Elemental Precision", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135989 },
                [2] = { ["name"] = "Improved Frostbolt", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135846 },
                [5] = { ["name"] = "Frostbite", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135842 },
                [4] = { ["name"] = "Ice Shards", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135855 },
                [7] = { ["name"] = "Permafrost", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135864 },
                [6] = { ["name"] = "Improved Frost Nova", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135840 },
                [14] = { ["name"] = "Frozen Core", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135851 },
                [8] = { ["name"] = "Piercing Ice", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135845 },
                [16] = { ["name"] = "Improved Cone of Cold", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135852 },
                [17] = { ["name"] = "Ice Floes", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135854 },
                [13] = { ["name"] = "Shatter", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135849 },
                [12] = { ["name"] = "Frost Channeling", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135860 },
                [11] = { ["name"] = "Arctic Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136141 },
                [10] = { ["name"] = "Improved Blizzard", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135857 },
            },
        },
        ["PRIEST"] = {
            [1] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Pain Suppression", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135936 },
                [21] = { ["name"] = "Enlightenment", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135740 },
                [20] = { ["name"] = "Reflective Shield", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135940 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Power Infusion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135939 },
                [18] = { ["name"] = "Focused Will", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135737 },
                [9] = { ["name"] = "Meditation", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136090 },
                [1] = { ["name"] = "Unbreakable Will", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135995 },
                [15] = { ["name"] = "Improved Divine Spirit", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135898 },
                [3] = { ["name"] = "Silent Resolve", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136053 },
                [2] = { ["name"] = "Wand Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135463 },
                [5] = { ["name"] = "Improved Power Word: Shield", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135940 },
                [4] = { ["name"] = "Improved Power Word: Fortitude", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135987 },
                [7] = { ["name"] = "Absolution", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135868 },
                [6] = { ["name"] = "Martyrdom", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136107 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Divine Spirit", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135898 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Inner Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135863 },
                [16] = { ["name"] = "Focused Power", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136158 },
                [17] = { ["name"] = "Force of Will", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136092 },
                [13] = { ["name"] = "Mental Strength", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136031 },
                [12] = { ["name"] = "Improved Mana Burn", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136170 },
                [11] = { ["name"] = "Mental Agility", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132156 },
                [10] = { ["name"] = "Improved Inner Fire", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135926 },
            },
            [2] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Circle of Healing", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135887 },
                [20] = { ["name"] = "Empowered Healing", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135913 },
                [19] = { ["name"] = "Blessed Resilience", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135878 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Lightwell", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135980 },
                [9] = { ["name"] = "Holy Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135949 },
                [1] = { ["name"] = "Healing Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135918 },
                [15] = { ["name"] = "Surge of Light", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135981 },
                [3] = { ["name"] = "Holy Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135967 },
                [2] = { ["name"] = "Improved Renew", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135953 },
                [5] = { ["name"] = "Divine Fury", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135971 },
                [4] = { ["name"] = "Spell Warding", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135976 },
                [7] = { ["name"] = "Blessed Recovery", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135877 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Holy Nova", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135922 },
                [14] = { ["name"] = "Spiritual Guidance", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135977 },
                [8] = { ["name"] = "Inspiration", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135928 },
                [16] = { ["name"] = "Spiritual Healing", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136057 },
                [17] = { ["name"] = "Holy Concentration", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135905 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Spirit of Redemption", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132864 },
                [12] = { ["name"] = "Healing Prayers", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135943 },
                [11] = { ["name"] = "Searing Light", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135973 },
                [10] = { ["name"] = "Improved Healing", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135916 },
            },
            [3] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Vampiric Touch", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135978 },
                [20] = { ["name"] = "Misery", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136176 },
                [19] = { ["name"] = "Shadow Power", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136204 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Shadowform", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136200 },
                [9] = { ["name"] = "Improved Fade", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135994 },
                [1] = { ["name"] = "Spirit Tap", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136188 },
                [15] = { ["name"] = "Focused Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136035 },
                [3] = { ["name"] = "Shadow Affinity", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136205 },
                [2] = { ["name"] = "Blackout", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136160 },
                [5] = { ["name"] = "Shadow Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136126 },
                [4] = { ["name"] = "Improved Shadow Word: Pain", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136207 },
                [7] = { ["name"] = "Improved Mind Blast", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136224 },
                [6] = { ["name"] = "Improved Psychic Scream", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136184 },
                [14] = { ["name"] = "Improved Vampiric Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136165 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Mind Flay", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136208 },
                [16] = { ["name"] = "Shadow Resilience", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136162 },
                [17] = { ["name"] = "Darkness", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136223 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Vampiric Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136230 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Silence", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136164 },
                [11] = { ["name"] = "Shadow Weaving", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136123 },
                [10] = { ["name"] = "Shadow Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136130 },
            },
        },
        ["WARLOCK"] = {
            [1] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Unstable Affliction", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136228 },
                [20] = { ["name"] = "Malediction", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136137 },
                [19] = { ["name"] = "Improved Howl of Terror", ["tier"] = 8, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136147 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Dark Pact", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136141 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Amplify Curse", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136132 },
                [1] = { ["name"] = "Suppression", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136230 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Curse of Exhaustion", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136162 },
                [3] = { ["name"] = "Improved Curse of Weakness", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136138 },
                [2] = { ["name"] = "Improved Corruption", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136118 },
                [5] = { ["name"] = "Improved Life Tap", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136126 },
                [4] = { ["name"] = "Improved Drain Soul", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136163 },
                [7] = { ["name"] = "Improved Curse of Agony", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136139 },
                [6] = { ["name"] = "Soul Siphon", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136169 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Siphon Life", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136188 },
                [8] = { ["name"] = "Fel Concentration", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136157 },
                [16] = { ["name"] = "Shadow Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136195 },
                [17] = { ["name"] = "Contagion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136180 },
                [13] = { ["name"] = "Shadow Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136198 },
                [12] = { ["name"] = "Empowered Corruption", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136118 },
                [11] = { ["name"] = "Nightfall", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136223 },
                [10] = { ["name"] = "Grim Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136127 },
            },
            [2] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Summon Felguard", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136216 },
                [21] = { ["name"] = "Demonic Tactics", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136150 },
                [20] = { ["name"] = "Demonic Knowledge", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136165 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Soul Link", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136160 },
                [18] = { ["name"] = "Demonic Resilience", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136149 },
                [9] = { ["name"] = "Fel Stamina", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136121 },
                [1] = { ["name"] = "Improved Healthstone", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135230 },
                [15] = { ["name"] = "Master Conjuror", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132386 },
                [3] = { ["name"] = "Demonic Embrace", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136172 },
                [2] = { ["name"] = "Improved Imp", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136218 },
                [5] = { ["name"] = "Improved Voidwalker", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136221 },
                [4] = { ["name"] = "Improved Health Funnel", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136168 },
                [7] = { ["name"] = "Improved Sayaad", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 4352493 },
                [6] = { ["name"] = "Fel Intellect", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135932 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Demonic Sacrifice", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136184 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Fel Domination", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136082 },
                [16] = { ["name"] = "Mana Feed", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136171 },
                [17] = { ["name"] = "Master Demonologist", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136203 },
                [13] = { ["name"] = "Improved Enslave Demon", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136154 },
                [12] = { ["name"] = "Unholy Power", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136206 },
                [11] = { ["name"] = "Master Summoner", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136164 },
                [10] = { ["name"] = "Demonic Aegis", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136185 },
            },
            [3] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Shadowfury", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136201 },
                [20] = { ["name"] = "Shadow and Flame", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136196 },
                [19] = { ["name"] = "Soul Leech", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136214 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Conflagrate", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135807 },
                [9] = { ["name"] = "Intensity", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135819 },
                [1] = { ["name"] = "Improved Shadow Bolt", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136197 },
                [15] = { ["name"] = "Nether Protection", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136178 },
                [3] = { ["name"] = "Bane", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136146 },
                [2] = { ["name"] = "Cataclysm", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135831 },
                [5] = { ["name"] = "Improved Firebolt", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135809 },
                [4] = { ["name"] = "Aftermath", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135805 },
                [7] = { ["name"] = "Devastation", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135813 },
                [6] = { ["name"] = "Improved Lash of Pain", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136136 },
                [14] = { ["name"] = "Ruin", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136207 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Shadowburn", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 136191 },
                [16] = { ["name"] = "Emberstorm", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135826 },
                [17] = { ["name"] = "Backlash", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135823 },
                [13] = { ["name"] = "Improved Immolate", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135817 },
                [12] = { ["name"] = "Pyroclasm", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135830 },
                [11] = { ["name"] = "Improved Searing Pain", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135827 },
                [10] = { ["name"] = "Destructive Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136133 },
            },
        },
        ["SHAMAN"] = {
            [1] = {
                [20] = { ["isExceptional"] = 1, ["name"] = "Totem of Wrath", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135829 },
                [19] = { ["name"] = "Lightning Overload", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136050 },
                [18] = { ["name"] = "Elemental Shields", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136030 },
                [9] = { ["name"] = "Improved Fire Totems", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135824 },
                [1] = { ["name"] = "Convection", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136116 },
                [15] = { ["name"] = "Elemental Precision", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136028 },
                [3] = { ["name"] = "Earth's Grasp", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136097 },
                [2] = { ["name"] = "Concussion", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135807 },
                [5] = { ["name"] = "Call of Flame", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135817 },
                [4] = { ["name"] = "Elemental Warding", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136094 },
                [7] = { ["name"] = "Reverberation", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135850 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Elemental Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136170 },
                [14] = { ["name"] = "Unrelenting Storm", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136111 },
                [8] = { ["name"] = "Call of Thunder", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136014 },
                [16] = { ["name"] = "Lightning Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135990 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Elemental Mastery", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136115 },
                [13] = { ["name"] = "Elemental Fury", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135830 },
                [12] = { ["name"] = "Storm Reach", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136099 },
                [11] = { ["name"] = "Elemental Devastation", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135791 },
                [10] = { ["name"] = "Eye of the Storm", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136213 },
            },
            [2] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Shamanistic Rage", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136088 },
                [20] = { ["name"] = "Unleashed Rage", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136110 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Stormstrike", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132314 },
                [18] = { ["name"] = "Dual Wield", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132147 },
                [9] = { ["name"] = "Anticipation", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136056 },
                [1] = { ["name"] = "Ancestral Knowledge", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136162 },
                [15] = { ["name"] = "Mental Quickness", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136055 },
                [3] = { ["name"] = "Guardian Totems", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136098 },
                [2] = { ["name"] = "Shield Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134952 },
                [5] = { ["name"] = "Improved Ghost Wolf", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136095 },
                [4] = { ["name"] = "Thundering Strikes", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132325 },
                [7] = { ["name"] = "Enhancing Totems", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136023 },
                [6] = { ["name"] = "Improved Lightning Shield", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136051 },
                [14] = { ["name"] = "Elemental Weapons", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135814 },
                [8] = { ["name"] = "Shamanistic Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136027 },
                [16] = { ["name"] = "Weapon Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132215 },
                [17] = { ["name"] = "Dual Wield Specialization", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132148 },
                [13] = { ["name"] = "Spirit Weapons", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132269 },
                [12] = { ["name"] = "Improved Weapon Totems", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135792 },
                [11] = { ["name"] = "Toughness", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135892 },
                [10] = { ["name"] = "Flurry", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132152 },
            },
            [3] = {
                [20] = { ["isExceptional"] = 1, ["name"] = "Earth Shield", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136089 },
                [19] = { ["name"] = "Improved Chain Heal", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136042 },
                [18] = { ["name"] = "Nature's Blessing", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136059 },
                [9] = { ["name"] = "Healing Grace", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136041 },
                [1] = { ["name"] = "Improved Healing Wave", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136052 },
                [15] = { ["name"] = "Purification", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135865 },
                [3] = { ["name"] = "Improved Reincarnation", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136080 },
                [2] = { ["name"] = "Tidal Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135859 },
                [5] = { ["name"] = "Totemic Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136057 },
                [4] = { ["name"] = "Ancestral Healing", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136109 },
                [7] = { ["name"] = "Healing Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136043 },
                [6] = { ["name"] = "Nature's Guidance", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135860 },
                [14] = { ["name"] = "Focused Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136035 },
                [8] = { ["name"] = "Totemic Mastery", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136069 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Mana Tide Totem", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135861 },
                [17] = { ["name"] = "Nature's Guardian", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136060 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Nature's Swiftness", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136076 },
                [12] = { ["name"] = "Healing Way", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136044 },
                [11] = { ["name"] = "Tidal Mastery", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136107 },
                [10] = { ["name"] = "Restorative Totems", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136053 },
            },
        },
        ["DRUID"] = {
            [1] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Force of Nature", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132129 },
                [20] = { ["name"] = "Wrath of Cenarius", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132146 },
                [19] = { ["name"] = "Improved Faerie Fire", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136033 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Moonkin Form", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136036 },
                [9] = { ["name"] = "Nature's Reach", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136065 },
                [1] = { ["name"] = "Starlight Wrath", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136006 },
                [15] = { ["name"] = "Moonfury", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136057 },
                [3] = { ["name"] = "Improved Nature's Grasp", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 4, ["texture"] = 136063 },
                [2] = { ["isExceptional"] = 1, ["name"] = "Nature's Grasp", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136063 },
                [5] = { ["name"] = "Focused Starlight", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135138 },
                [4] = { ["name"] = "Control of Nature", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136100 },
                [7] = { ["name"] = "Brambles", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136104 },
                [6] = { ["name"] = "Improved Moonfire", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136096 },
                [14] = { ["name"] = "Moonglow", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136087 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Insect Swarm", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136045 },
                [16] = { ["name"] = "Balance of Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132113 },
                [17] = { ["name"] = "Dreamstate", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132123 },
                [13] = { ["name"] = "Nature's Grace", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136062 },
                [12] = { ["name"] = "Lunar Guidance", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132132 },
                [11] = { ["name"] = "Celestial Focus", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135753 },
                [10] = { ["name"] = "Vengeance", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136075 },
            },
            [2] = {
                [21] = { ["name"] = "Mangle", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132135 },
                [20] = { ["name"] = "Predatory Instincts", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132138 },
                [19] = { ["name"] = "Improved Leader of the Pack", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136112 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Leader of the Pack", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136112 },
                [9] = { ["name"] = "Shredding Attacks", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136231 },
                [1] = { ["name"] = "Ferocity", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132190 },
                [15] = { ["name"] = "Heart of the Wild", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135879 },
                [3] = { ["name"] = "Feral Instinct", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132089 },
                [2] = { ["name"] = "Feral Aggression", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132121 },
                [5] = { ["name"] = "Thick Hide", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134355 },
                [4] = { ["name"] = "Brutal Impact", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132114 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Feral Charge", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132183 },
                [6] = { ["name"] = "Feral Swiftness", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136095 },
                [14] = { ["name"] = "Nurturing Instinct", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132130 },
                [8] = { ["name"] = "Sharpened Claws", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134297 },
                [16] = { ["name"] = "Survival of the Fittest", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132126 },
                [17] = { ["name"] = "Primal Tenacity", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132139 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Faerie Fire (Feral)", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136033 },
                [12] = { ["name"] = "Savage Fury", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132141 },
                [11] = { ["name"] = "Primal Fury", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132278 },
                [10] = { ["name"] = "Predatory Strikes", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132185 },
            },
            [3] = {
                [20] = { ["isExceptional"] = 1, ["name"] = "Tree of Life", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132145 },
                [19] = { ["name"] = "Empowered Rejuvenation", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132124 },
                [18] = { ["name"] = "Natural Perfection", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132137 },
                [9] = { ["name"] = "Tranquil Spirit", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135900 },
                [1] = { ["name"] = "Improved Mark of the Wild", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136078 },
                [15] = { ["name"] = "Improved Regrowth", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136085 },
                [3] = { ["name"] = "Naturalist", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136041 },
                [2] = { ["name"] = "Furor", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135881 },
                [5] = { ["name"] = "Natural Shapeshifter", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136116 },
                [4] = { ["name"] = "Nature's Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136042 },
                [7] = { ["name"] = "Subtlety", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132150 },
                [6] = { ["name"] = "Intensity", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135863 },
                [14] = { ["name"] = "Empowered Touch", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132125 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Omen of Clarity", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136017 },
                [16] = { ["name"] = "Living Spirit", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136037 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Swiftmend", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 134914 },
                [13] = { ["name"] = "Improved Tranquility", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136107 },
                [12] = { ["name"] = "Gift of Nature", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136074 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Nature's Swiftness", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136076 },
                [10] = { ["name"] = "Improved Rejuvenation", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136081 },
            },
        },
        ["ROGUE"] = {
            [1] = {
                [21] = { ["isExceptional"] = 1, ["name"] = "Mutilate", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132304 },
                [20] = { ["name"] = "Find Weakness", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132295 },
                [19] = { ["name"] = "Deadened Nerves", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132286 },
                [18] = { ["name"] = "Vigor", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136023 },
                [9] = { ["name"] = "Lethality", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132109 },
                [1] = { ["name"] = "Improved Eviscerate", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132292 },
                [15] = { ["name"] = "Quick Recovery", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132301 },
                [3] = { ["name"] = "Malice", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132277 },
                [2] = { ["name"] = "Remorseless Attacks", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132151 },
                [5] = { ["name"] = "Murder", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136147 },
                [4] = { ["name"] = "Ruthlessness", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132122 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Relentless Strikes", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 132340 },
                [6] = { ["name"] = "Puncturing Wounds", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132090 },
                [14] = { ["name"] = "Improved Kidney Shot", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132298 },
                [8] = { ["name"] = "Improved Expose Armor", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132354 },
                [16] = { ["name"] = "Seal Fate", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136130 },
                [17] = { ["name"] = "Master Poisoner", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132108 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Cold Blood", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135988 },
                [12] = { ["name"] = "Fleet Footed", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132296 },
                [11] = { ["name"] = "Improved Poisons", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132273 },
                [10] = { ["name"] = "Vile Poisons", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132293 },
            },
            [2] = {
                [24] = { ["isExceptional"] = 1, ["name"] = "Surprise Attacks", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132308 },
                [23] = { ["name"] = "Combat Potency", ["tier"] = 8, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135673 },
                [22] = { ["name"] = "Nerves of Steel", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132300 },
                [21] = { ["isExceptional"] = 1, ["name"] = "Adrenaline Rush", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136206 },
                [20] = { ["name"] = "Vitality", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132353 },
                [19] = { ["name"] = "Aggression", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132275 },
                [18] = { ["name"] = "Weapon Expertise", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135882 },
                [9] = { ["name"] = "Improved Sprint", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132307 },
                [1] = { ["name"] = "Improved Gouge", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132155 },
                [15] = { ["name"] = "Sword Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135328 },
                [3] = { ["name"] = "Lightning Reflexes", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136047 },
                [2] = { ["name"] = "Improved Sinister Strike", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136189 },
                [5] = { ["name"] = "Deflection", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132269 },
                [4] = { ["name"] = "Improved Slice and Dice", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132306 },
                [7] = { ["name"] = "Endurance", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136205 },
                [6] = { ["name"] = "Precision", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132222 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Blade Flurry", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132350 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Riposte", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132336 },
                [16] = { ["name"] = "Fist Weapon Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132938 },
                [17] = { ["name"] = "Blade Twisting", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132283 },
                [13] = { ["name"] = "Mace Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 133476 },
                [12] = { ["name"] = "Dual Wield Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132147 },
                [11] = { ["name"] = "Dagger Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135641 },
                [10] = { ["name"] = "Improved Kick", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132219 },
            },
            [3] = {
                [22] = { ["isExceptional"] = 1, ["name"] = "Shadowstep", ["tier"] = 9, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132303 },
                [21] = { ["name"] = "Sinister Calling", ["tier"] = 8, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132305 },
                [20] = { ["name"] = "Cheat Death", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132285 },
                [19] = { ["isExceptional"] = 1, ["name"] = "Premeditation", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136183 },
                [18] = { ["name"] = "Enveloping Shadows", ["tier"] = 7, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132291 },
                [9] = { ["name"] = "Setup", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136056 },
                [1] = { ["name"] = "Master of Deception", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136129 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Hemorrhage", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 136168 },
                [3] = { ["name"] = "Sleight of Hand", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132294 },
                [2] = { ["name"] = "Opportunity", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132366 },
                [5] = { ["name"] = "Camouflage", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132320 },
                [4] = { ["name"] = "Dirty Tricks", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132310 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Ghostly Strike", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136136 },
                [6] = { ["name"] = "Initiative", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136159 },
                [14] = { ["name"] = "Dirty Deeds", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136220 },
                [8] = { ["name"] = "Improved Ambush", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132282 },
                [16] = { ["name"] = "Master of Subtlety", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132299 },
                [17] = { ["name"] = "Deadliness", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135540 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Preparation", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136121 },
                [12] = { ["name"] = "Heightened Senses", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132089 },
                [11] = { ["name"] = "Serrated Blades", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135315 },
                [10] = { ["name"] = "Elusiveness", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135994 },
            },
        },
        ["DEATHKNIGHT"] = {
            [1] = {},
            [2] = {},
            [3] = {},
        },
    }
elseif (isClassic) then
    lib.talents_table = lib.talents_table or {
        ["HUNTER"] = {
            [1] = {
                [1] = { ["name"] = "Improved Aspect of the Hawk", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136076 },
                [15] = { ["name"] = "Frenzy", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134296 },
                [3] = { ["name"] = "Improved Eyes of the Beast", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132150 },
                [2] = { ["name"] = "Endurance Training", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136080 },
                [5] = { ["name"] = "Thick Hide", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134355 },
                [4] = { ["name"] = "Improved Aspect of the Monkey", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132159 },
                [7] = { ["name"] = "Pathfinding", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132242 },
                [6] = { ["name"] = "Improved Revive Pet", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132163 },
                [9] = { ["name"] = "Unleashed Fury", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132091 },
                [8] = { ["name"] = "Bestial Swiftness", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132120 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Bestial Wrath", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132127 },
                [14] = { ["name"] = "Bestial Discipline", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136006 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Intimidation", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132111 },
                [12] = { ["name"] = "Spirit Bond", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132121 },
                [11] = { ["name"] = "Ferocity", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134297 },
                [10] = { ["name"] = "Improved Mend Pet", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132179 },
            },
            [2] = {
                [1] = { ["name"] = "Improved Concussive Shot", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135860 },
                [3] = { ["name"] = "Improved Hunter's Mark", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132212 },
                [2] = { ["name"] = "Efficiency", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135865 },
                [5] = { ["isExceptional"] = 1, ["name"] = "Aimed Shot", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135130 },
                [4] = { ["name"] = "Lethal Shots", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132312 },
                [7] = { ["name"] = "Hawk Eye", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132327 },
                [6] = { ["name"] = "Improved Arcane Shot", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132218 },
                [9] = { ["name"] = "Mortal Shots", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132271 },
                [8] = { ["name"] = "Improved Serpent Sting", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132204 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Trueshot Aura", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132329 },
                [13] = { ["name"] = "Ranged Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135615 },
                [12] = { ["name"] = "Improved Scorpid Sting", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132169 },
                [11] = { ["name"] = "Barrage", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132330 },
                [10] = { ["isExceptional"] = 1, ["name"] = "Scatter Shot", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 132153 },
            },
            [3] = {
                [1] = { ["name"] = "Monster Slaying", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 134154 },
                [15] = { ["name"] = "Lightning Reflexes", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136047 },
                [3] = { ["name"] = "Deflection", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132269 },
                [2] = { ["name"] = "Humanoid Slaying", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135942 },
                [5] = { ["name"] = "Savage Strikes", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132277 },
                [4] = { ["name"] = "Entrapment", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136100 },
                [7] = { ["name"] = "Clever Traps", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136106 },
                [6] = { ["name"] = "Improved Wing Clip", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132309 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Deterrence", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132369 },
                [8] = { ["name"] = "Survivalist", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136223 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Wyvern Sting", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135125 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Counterattack", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132336 },
                [13] = { ["name"] = "Killer Instinct", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135881 },
                [12] = { ["name"] = "Improved Feign Death", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132293 },
                [11] = { ["name"] = "Surefooted", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132219 },
                [10] = { ["name"] = "Trap Mastery", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132149 },
            },
        },
        ["WARRIOR"] = {
            [1] = {
                [4] = { ["name"] = "Improved Charge", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132337 },
                [14] = { ["name"] = "Mace Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 133476 },
                [1] = { ["name"] = "Improved Heroic Strike", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132282 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Anger Management", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135881 },
                [3] = { ["name"] = "Improved Rend", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132155 },
                [2] = { ["name"] = "Deflection", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132269 },
                [5] = { ["name"] = "Tactical Mastery", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136031 },
                [18] = { ["isExceptional"] = 1, ["name"] = "Mortal Strike", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132355 },
                [7] = { ["name"] = "Improved Overpower", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135275 },
                [6] = { ["name"] = "Improved Thunder Clap", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132326 },
                [9] = { ["name"] = "Deep Wounds", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132090 },
                [15] = { ["name"] = "Sword Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135328 },
                [16] = { ["name"] = "Polearm Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135562 },
                [17] = { ["name"] = "Improved Hamstring", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132316 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Sweeping Strikes", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132306 },
                [12] = { ["name"] = "Axe Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132397 },
                [11] = { ["name"] = "Impale", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132312 },
                [10] = { ["name"] = "Two-Handed Weapon Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132400 },
            },
            [2] = {
                [14] = { ["name"] = "Improved Intercept", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132307 },
                [1] = { ["name"] = "Booming Voice", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136075 },
                [8] = { ["name"] = "Improved Battle Shout", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132333 },
                [3] = { ["name"] = "Improved Demoralizing Shout", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132366 },
                [2] = { ["name"] = "Cruelty", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132292 },
                [5] = { ["name"] = "Improved Cleave", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132338 },
                [4] = { ["name"] = "Unbridled Wrath", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136097 },
                [7] = { ["name"] = "Blood Craze", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136218 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Piercing Howl", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136147 },
                [9] = { ["name"] = "Dual Wield Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132147 },
                [15] = { ["name"] = "Improved Berserker Rage", ["tier"] = 6, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136009 },
                [16] = { ["name"] = "Flurry", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132152 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Bloodthirst", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136012 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Death Wish", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136146 },
                [12] = { ["name"] = "Improved Slam", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132340 },
                [11] = { ["name"] = "Enrage", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136224 },
                [10] = { ["name"] = "Improved Execute", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135358 },
            },
            [3] = {
                [14] = { ["isExceptional"] = 1, ["name"] = "Concussion Blow", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132325 },
                [1] = { ["name"] = "Shield Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 134952 },
                [8] = { ["name"] = "Improved Revenge", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132353 },
                [3] = { ["name"] = "Improved Bloodrage", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132277 },
                [2] = { ["name"] = "Anticipation", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136056 },
                [5] = { ["name"] = "Iron Will", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135995 },
                [4] = { ["name"] = "Toughness", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135892 },
                [7] = { ["name"] = "Improved Shield Block", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132110 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Last Stand", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135871 },
                [9] = { ["name"] = "Defiance", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132347 },
                [15] = { ["name"] = "Improved Shield Bash", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132357 },
                [16] = { ["name"] = "One-Handed Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135321 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Shield Slam", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 134951 },
                [13] = { ["name"] = "Improved Shield Wall", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132362 },
                [12] = { ["name"] = "Improved Taunt", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136080 },
                [11] = { ["name"] = "Improved Disarm", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132343 },
                [10] = { ["name"] = "Improved Sunder Armor", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132363 },
            },
        },
        ["PALADIN"] = {
            [1] = {
                [1] = { ["name"] = "Divine Strength", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132154 },
                [3] = { ["name"] = "Spiritual Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135736 },
                [2] = { ["name"] = "Divine Intellect", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136090 },
                [5] = { ["name"] = "Healing Light", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135920 },
                [4] = { ["name"] = "Improved Seal of Righteousness", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132325 },
                [7] = { ["name"] = "Improved Lay on Hands", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135928 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Consecration", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135926 },
                [9] = { ["name"] = "Illumination", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135913 },
                [8] = { ["name"] = "Unyielding Faith", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135984 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Holy Shock", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135972 },
                [13] = { ["name"] = "Holy Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135938 },
                [12] = { ["name"] = "Lasting Judgement", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135917 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Divine Favor", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135915 },
                [10] = { ["name"] = "Improved Blessing of Wisdom", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135970 },
            },
            [2] = {
                [1] = { ["name"] = "Improved Devotion Aura", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135893 },
                [3] = { ["name"] = "Precision", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132282 },
                [2] = { ["name"] = "Redoubt", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132110 },
                [5] = { ["name"] = "Toughness", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135892 },
                [4] = { ["name"] = "Guardian's Favor", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135964 },
                [7] = { ["name"] = "Improved Righteous Fury", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135962 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Blessing of Kings", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135995 },
                [9] = { ["name"] = "Anticipation", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135994 },
                [8] = { ["name"] = "Shield Specialization", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134952 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Holy Shield", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135880 },
                [14] = { ["name"] = "One-Handed Weapon Specialization", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135321 },
                [13] = { ["name"] = "Reckoning", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135882 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Blessing of Sanctuary", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136051 },
                [11] = { ["name"] = "Improved Concentration Aura", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135933 },
                [10] = { ["name"] = "Improved Hammer of Justice", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135963 },
            },
            [3] = {
                [1] = { ["name"] = "Improved Blessing of Might", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135906 },
                [3] = { ["name"] = "Improved Judgement", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135959 },
                [2] = { ["name"] = "Benediction", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135863 },
                [5] = { ["name"] = "Deflection", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132269 },
                [4] = { ["name"] = "Improved Seal of the Crusader", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135924 },
                [7] = { ["name"] = "Conviction", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135957 },
                [6] = { ["name"] = "Vindication", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135985 },
                [9] = { ["name"] = "Pursuit of Justice", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135937 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Seal of Command", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132347 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Repentance", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135942 },
                [14] = { ["name"] = "Vengeance", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132275 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Sanctity Aura", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135934 },
                [12] = { ["name"] = "Two-Handed Weapon Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 133041 },
                [11] = { ["name"] = "Improved Retribution Aura", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135873 },
                [10] = { ["name"] = "Eye for an Eye", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135904 },
            },
        },
        ["MAGE"] = {
            [1] = {
                [1] = { ["name"] = "Arcane Subtlety", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135894 },
                [15] = { ["name"] = "Arcane Instability", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136222 },
                [3] = { ["name"] = "Improved Arcane Missiles", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136096 },
                [2] = { ["name"] = "Arcane Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135892 },
                [5] = { ["name"] = "Magic Absorption", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136011 },
                [4] = { ["name"] = "Wand Specialization", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135463 },
                [7] = { ["name"] = "Magic Attunement", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136006 },
                [6] = { ["name"] = "Arcane Concentration", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136170 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Arcane Resilience", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135733 },
                [8] = { ["name"] = "Improved Arcane Explosion", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136116 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Arcane Power", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136048 },
                [14] = { ["name"] = "Arcane Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136129 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Presence of Mind", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136031 },
                [12] = { ["name"] = "Arcane Meditation", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136208 },
                [11] = { ["name"] = "Improved Counterspell", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135856 },
                [10] = { ["name"] = "Improved Mana Shield", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136153 },
            },
            [2] = {
                [1] = { ["name"] = "Improved Fireball", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135812 },
                [15] = { ["name"] = "Fire Power", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135817 },
                [3] = { ["name"] = "Ignite", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135818 },
                [2] = { ["name"] = "Impact", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135821 },
                [5] = { ["name"] = "Improved Fire Blast", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135807 },
                [4] = { ["name"] = "Flame Throwing", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135815 },
                [7] = { ["name"] = "Improved Flamestrike", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135826 },
                [6] = { ["name"] = "Incinerate", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135813 },
                [9] = { ["name"] = "Burning Soul", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 135805 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Pyroblast", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135808 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Combustion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135824 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Blast Wave", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135903 },
                [13] = { ["name"] = "Critical Mass", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136115 },
                [12] = { ["name"] = "Master of Elements", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135820 },
                [11] = { ["name"] = "Improved Fire Ward", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135806 },
                [10] = { ["name"] = "Improved Scorch", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135827 },
            },
            [3] = {
                [9] = { ["isExceptional"] = 1, ["name"] = "Cold Snap", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135865 },
                [1] = { ["name"] = "Frost Warding", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135850 },
                [15] = { ["name"] = "Improved Cone of Cold", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135852 },
                [3] = { ["name"] = "Elemental Precision", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135989 },
                [2] = { ["name"] = "Improved Frostbolt", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135846 },
                [5] = { ["name"] = "Frostbite", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135842 },
                [4] = { ["name"] = "Ice Shards", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 135855 },
                [7] = { ["name"] = "Permafrost", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135864 },
                [6] = { ["name"] = "Improved Frost Nova", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135840 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Ice Block", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135841 },
                [8] = { ["name"] = "Piercing Ice", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135845 },
                [16] = { ["name"] = "Winter's Chill", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135836 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Ice Barrier", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135988 },
                [13] = { ["name"] = "Shatter", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135849 },
                [12] = { ["name"] = "Frost Channeling", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135860 },
                [11] = { ["name"] = "Arctic Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136141 },
                [10] = { ["name"] = "Improved Blizzard", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135857 },
            },
        },
        ["PRIEST"] = {
            [1] = {
                [1] = { ["name"] = "Unbreakable Will", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135995 },
                [3] = { ["name"] = "Silent Resolve", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136053 },
                [2] = { ["name"] = "Wand Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135463 },
                [5] = { ["name"] = "Improved Power Word: Shield", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135940 },
                [4] = { ["name"] = "Improved Power Word: Fortitude", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135987 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Inner Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135863 },
                [6] = { ["name"] = "Martyrdom", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136107 },
                [9] = { ["name"] = "Improved Inner Fire", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135926 },
                [8] = { ["name"] = "Meditation", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136090 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Power Infusion", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135939 },
                [14] = { ["name"] = "Force of Will", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136092 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Divine Spirit", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 135898 },
                [12] = { ["name"] = "Mental Strength", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136031 },
                [11] = { ["name"] = "Improved Mana Burn", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136170 },
                [10] = { ["name"] = "Mental Agility", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132156 },
            },
            [2] = {
                [1] = { ["name"] = "Healing Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135918 },
                [15] = { ["name"] = "Spiritual Healing", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136057 },
                [3] = { ["name"] = "Holy Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135967 },
                [2] = { ["name"] = "Improved Renew", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135953 },
                [5] = { ["name"] = "Divine Fury", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135971 },
                [4] = { ["name"] = "Spell Warding", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135976 },
                [7] = { ["name"] = "Blessed Recovery", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135877 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Holy Nova", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 135922 },
                [9] = { ["name"] = "Holy Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135949 },
                [8] = { ["name"] = "Inspiration", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135928 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Lightwell", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135980 },
                [14] = { ["name"] = "Spiritual Guidance", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135977 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Spirit of Redemption", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132864 },
                [12] = { ["name"] = "Improved Prayer of Healing", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135943 },
                [11] = { ["name"] = "Searing Light", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 135973 },
                [10] = { ["name"] = "Improved Healing", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135916 },
            },
            [3] = {
                [1] = { ["name"] = "Spirit Tap", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136188 },
                [15] = { ["name"] = "Darkness", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136223 },
                [3] = { ["name"] = "Shadow Affinity", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136205 },
                [2] = { ["name"] = "Blackout", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136160 },
                [5] = { ["name"] = "Shadow Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136126 },
                [4] = { ["name"] = "Improved Shadow Word: Pain", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136207 },
                [7] = { ["name"] = "Improved Mind Blast", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136224 },
                [6] = { ["name"] = "Improved Psychic Scream", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136184 },
                [9] = { ["name"] = "Improved Fade", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135994 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Mind Flay", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136208 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Shadowform", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136200 },
                [14] = { ["name"] = "Improved Vampiric Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136165 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Vampiric Embrace", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136230 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Silence", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136164 },
                [11] = { ["name"] = "Shadow Weaving", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136123 },
                [10] = { ["name"] = "Shadow Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136130 },
            },
        },
        ["WARLOCK"] = {
            [1] = {
                [14] = { ["isExceptional"] = 1, ["name"] = "Curse of Exhaustion", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136162 },
                [1] = { ["name"] = "Suppression", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136230 },
                [8] = { ["name"] = "Fel Concentration", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136157 },
                [3] = { ["name"] = "Improved Curse of Weakness", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136138 },
                [2] = { ["name"] = "Improved Corruption", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136118 },
                [5] = { ["name"] = "Improved Life Tap", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136126 },
                [4] = { ["name"] = "Improved Drain Soul", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136163 },
                [7] = { ["name"] = "Improved Curse of Agony", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136139 },
                [6] = { ["name"] = "Improved Drain Life", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136169 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Amplify Curse", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136132 },
                [15] = { ["name"] = "Improved Curse of Exhaustion", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 4, ["texture"] = 136162 },
                [16] = { ["name"] = "Shadow Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136195 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Dark Pact", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136141 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Siphon Life", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136188 },
                [12] = { ["name"] = "Improved Drain Mana", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136208 },
                [11] = { ["name"] = "Nightfall", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136223 },
                [10] = { ["name"] = "Grim Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136127 },
            },
            [2] = {
                [14] = { ["name"] = "Improved Firestone", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132386 },
                [1] = { ["name"] = "Improved Healthstone", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135230 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Fel Domination", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136082 },
                [3] = { ["name"] = "Demonic Embrace", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136172 },
                [2] = { ["name"] = "Improved Imp", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136218 },
                [5] = { ["name"] = "Improved Voidwalker", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136221 },
                [4] = { ["name"] = "Improved Health Funnel", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136168 },
                [7] = { ["name"] = "Improved Sayaad", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 4352493 },
                [6] = { ["name"] = "Fel Intellect", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135932 },
                [9] = { ["name"] = "Fel Stamina", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136121 },
                [15] = { ["name"] = "Master Demonologist", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136203 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Soul Link", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136160 },
                [17] = { ["name"] = "Improved Spellstone", ["tier"] = 7, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 134131 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Demonic Sacrifice", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136184 },
                [12] = { ["name"] = "Improved Enslave Demon", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136154 },
                [11] = { ["name"] = "Unholy Power", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136206 },
                [10] = { ["name"] = "Master Summoner", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136164 },
            },
            [3] = {
                [1] = { ["name"] = "Improved Shadow Bolt", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136197 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Shadowburn", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 136191 },
                [3] = { ["name"] = "Bane", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136146 },
                [2] = { ["name"] = "Cataclysm", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135831 },
                [5] = { ["name"] = "Improved Firebolt", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135809 },
                [4] = { ["name"] = "Aftermath", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135805 },
                [7] = { ["name"] = "Devastation", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135813 },
                [6] = { ["name"] = "Improved Lash of Pain", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136136 },
                [9] = { ["name"] = "Intensity", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135819 },
                [15] = { ["name"] = "Emberstorm", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135826 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Conflagrate", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135807 },
                [14] = { ["name"] = "Ruin", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136207 },
                [13] = { ["name"] = "Improved Immolate", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135817 },
                [12] = { ["name"] = "Pyroclasm", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135830 },
                [11] = { ["name"] = "Improved Searing Pain", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 135827 },
                [10] = { ["name"] = "Destructive Reach", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136133 },
            },
        },
        ["ROGUE"] = {
            [1] = {
                [1] = { ["name"] = "Improved Eviscerate", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132292 },
                [3] = { ["name"] = "Malice", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132277 },
                [2] = { ["name"] = "Remorseless Attacks", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132151 },
                [5] = { ["name"] = "Murder", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136147 },
                [4] = { ["name"] = "Ruthlessness", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132122 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Relentless Strikes", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 132340 },
                [6] = { ["name"] = "Improved Slice and Dice", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 132306 },
                [9] = { ["name"] = "Lethality", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132109 },
                [8] = { ["name"] = "Improved Expose Armor", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132354 },
                [15] = { ["name"] = "Vigor", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136023 },
                [14] = { ["name"] = "Seal Fate", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136130 },
                [13] = { ["name"] = "Improved Kidney Shot", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132298 },
                [12] = { ["isExceptional"] = 1, ["name"] = "Cold Blood", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135988 },
                [11] = { ["name"] = "Improved Poisons", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132273 },
                [10] = { ["name"] = "Vile Poisons", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132293 },
            },
            [2] = {
                [19] = { ["isExceptional"] = 1, ["name"] = "Adrenaline Rush", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136206 },
                [18] = { ["name"] = "Aggression", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132275 },
                [9] = { ["name"] = "Improved Sprint", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132307 },
                [1] = { ["name"] = "Improved Gouge", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132155 },
                [15] = { ["name"] = "Sword Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135328 },
                [3] = { ["name"] = "Lightning Reflexes", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136047 },
                [2] = { ["name"] = "Improved Sinister Strike", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 136189 },
                [5] = { ["name"] = "Deflection", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132269 },
                [4] = { ["name"] = "Improved Backstab", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 132090 },
                [7] = { ["name"] = "Endurance", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136205 },
                [6] = { ["name"] = "Precision", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132222 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Blade Flurry", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132350 },
                [8] = { ["isExceptional"] = 1, ["name"] = "Riposte", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132336 },
                [16] = { ["name"] = "Fist Weapon Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132938 },
                [17] = { ["name"] = "Weapon Expertise", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135882 },
                [13] = { ["name"] = "Mace Specialization", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 133476 },
                [12] = { ["name"] = "Dual Wield Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132147 },
                [11] = { ["name"] = "Dagger Specialization", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135641 },
                [10] = { ["name"] = "Improved Kick", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132219 },
            },
            [3] = {
                [9] = { ["name"] = "Setup", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136056 },
                [1] = { ["name"] = "Master of Deception", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136129 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Hemorrhage", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 1, ["texture"] = 136168 },
                [3] = { ["name"] = "Sleight of Hand", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132294 },
                [2] = { ["name"] = "Opportunity", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132366 },
                [5] = { ["name"] = "Camouflage", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132320 },
                [4] = { ["name"] = "Elusiveness", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 135994 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Ghostly Strike", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136136 },
                [6] = { ["name"] = "Initiative", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136159 },
                [14] = { ["name"] = "Dirty Deeds", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136220 },
                [8] = { ["name"] = "Improved Ambush", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 132282 },
                [16] = { ["name"] = "Deadliness", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135540 },
                [17] = { ["isExceptional"] = 1, ["name"] = "Premeditation", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136183 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Preparation", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136121 },
                [12] = { ["name"] = "Heightened Senses", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132089 },
                [11] = { ["name"] = "Serrated Blades", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135315 },
                [10] = { ["name"] = "Improved Sap", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132310 },
            },
        },
        ["DRUID"] = {
            [1] = {
                [1] = { ["name"] = "Improved Wrath", ["tier"] = 1, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136006 },
                [15] = { ["name"] = "Moonfury", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136057 },
                [3] = { ["name"] = "Improved Nature's Grasp", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 4, ["texture"] = 136063 },
                [2] = { ["isExceptional"] = 1, ["name"] = "Nature's Grasp", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136063 },
                [5] = { ["name"] = "Improved Moonfire", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136096 },
                [4] = { ["name"] = "Improved Entangling Roots", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136100 },
                [7] = { ["name"] = "Natural Shapeshifter", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136116 },
                [6] = { ["name"] = "Natural Weapons", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135138 },
                [9] = { ["isExceptional"] = 1, ["name"] = "Omen of Clarity", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136017 },
                [8] = { ["name"] = "Improved Thorns", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136104 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Moonkin Form", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136036 },
                [14] = { ["name"] = "Moonglow", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 136087 },
                [13] = { ["name"] = "Nature's Grace", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136062 },
                [12] = { ["name"] = "Improved Starfire", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135753 },
                [11] = { ["name"] = "Vengeance", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136075 },
                [10] = { ["name"] = "Nature's Reach", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136065 },
            },
            [2] = {
                [1] = { ["name"] = "Ferocity", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132190 },
                [15] = { ["name"] = "Heart of the Wild", ["tier"] = 6, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135879 },
                [3] = { ["name"] = "Feral Instinct", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 132089 },
                [2] = { ["name"] = "Feral Aggression", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132121 },
                [5] = { ["name"] = "Thick Hide", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134355 },
                [4] = { ["name"] = "Brutal Impact", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 2, ["texture"] = 132114 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Feral Charge", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 132183 },
                [6] = { ["name"] = "Feline Swiftness", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136095 },
                [9] = { ["name"] = "Improved Shred", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136231 },
                [8] = { ["name"] = "Sharpened Claws", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 134297 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Leader of the Pack", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136112 },
                [14] = { ["isExceptional"] = 1, ["name"] = "Faerie Fire (Feral)", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136033 },
                [13] = { ["name"] = "Savage Fury", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 132141 },
                [12] = { ["name"] = "Primal Fury", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 132278 },
                [11] = { ["name"] = "Blood Frenzy", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132152 },
                [10] = { ["name"] = "Predatory Strikes", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 132185 },
            },
            [3] = {
                [1] = { ["name"] = "Improved Mark of the Wild", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136078 },
                [3] = { ["name"] = "Improved Healing Touch", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 5, ["texture"] = 136041 },
                [2] = { ["name"] = "Furor", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135881 },
                [5] = { ["name"] = "Improved Enrage", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 132126 },
                [4] = { ["name"] = "Nature's Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136042 },
                [7] = { ["isExceptional"] = 1, ["name"] = "Insect Swarm", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136045 },
                [6] = { ["name"] = "Reflection", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135863 },
                [9] = { ["name"] = "Tranquil Spirit", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135900 },
                [8] = { ["name"] = "Subtlety", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 132150 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Swiftmend", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 134914 },
                [14] = { ["name"] = "Improved Regrowth", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136085 },
                [13] = { ["name"] = "Improved Tranquility", ["tier"] = 5, ["id"] = 0, ["column"] = 4, ["maxRank"] = 2, ["texture"] = 136107 },
                [12] = { ["name"] = "Gift of Nature", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136074 },
                [11] = { ["isExceptional"] = 1, ["name"] = "Nature's Swiftness", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136076 },
                [10] = { ["name"] = "Improved Rejuvenation", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136081 },
            },
        },
        ["SHAMAN"] = {
            [1] = {
                [1] = { ["name"] = "Convection", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136116 },
                [3] = { ["name"] = "Earth's Grasp", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136097 },
                [2] = { ["name"] = "Concussion", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135807 },
                [5] = { ["name"] = "Call of Flame", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 3, ["texture"] = 135817 },
                [4] = { ["name"] = "Elemental Warding", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136094 },
                [7] = { ["name"] = "Reverberation", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 135850 },
                [6] = { ["isExceptional"] = 1, ["name"] = "Elemental Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 1, ["texture"] = 136170 },
                [9] = { ["name"] = "Improved Fire Totems", ["tier"] = 4, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135824 },
                [8] = { ["name"] = "Call of Thunder", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136014 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Elemental Mastery", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 136115 },
                [14] = { ["name"] = "Lightning Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135990 },
                [13] = { ["name"] = "Elemental Fury", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135830 },
                [12] = { ["name"] = "Storm Reach", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136099 },
                [11] = { ["name"] = "Elemental Devastation", ["tier"] = 4, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 135791 },
                [10] = { ["name"] = "Eye of the Storm", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136032 },
            },
            [2] = {
                [1] = { ["name"] = "Ancestral Knowledge", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136162 },
                [8] = { ["name"] = "Two-Handed Axes and Maces", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132401 },
                [3] = { ["name"] = "Guardian Totems", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136098 },
                [2] = { ["name"] = "Shield Specialization", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 134952 },
                [5] = { ["name"] = "Improved Ghost Wolf", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 2, ["texture"] = 136095 },
                [4] = { ["name"] = "Thundering Strikes", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132325 },
                [7] = { ["name"] = "Enhancing Totems", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136023 },
                [6] = { ["name"] = "Improved Lightning Shield", ["tier"] = 2, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136051 },
                [9] = { ["name"] = "Anticipation", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 5, ["texture"] = 136056 },
                [15] = { ["name"] = "Weapon Mastery", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 132215 },
                [16] = { ["isExceptional"] = 1, ["name"] = "Stormstrike", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135963 },
                [14] = { ["name"] = "Parry", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 132269 },
                [13] = { ["name"] = "Elemental Weapons", ["tier"] = 5, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 135814 },
                [12] = { ["name"] = "Improved Weapon Totems", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 135792 },
                [11] = { ["name"] = "Toughness", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135892 },
                [10] = { ["name"] = "Flurry", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 132152 },
            },
            [3] = {
                [1] = { ["name"] = "Improved Healing Wave", ["tier"] = 1, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136052 },
                [3] = { ["name"] = "Improved Reincarnation", ["tier"] = 2, ["id"] = 0, ["column"] = 1, ["maxRank"] = 2, ["texture"] = 136080 },
                [2] = { ["name"] = "Tidal Focus", ["tier"] = 1, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135859 },
                [5] = { ["name"] = "Totemic Focus", ["tier"] = 2, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136057 },
                [4] = { ["name"] = "Ancestral Healing", ["tier"] = 2, ["id"] = 0, ["column"] = 2, ["maxRank"] = 3, ["texture"] = 136109 },
                [7] = { ["name"] = "Healing Focus", ["tier"] = 3, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136043 },
                [6] = { ["name"] = "Nature's Guidance", ["tier"] = 3, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 135860 },
                [9] = { ["name"] = "Healing Grace", ["tier"] = 3, ["id"] = 0, ["column"] = 4, ["maxRank"] = 3, ["texture"] = 136041 },
                [8] = { ["name"] = "Totemic Mastery", ["tier"] = 3, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136069 },
                [15] = { ["isExceptional"] = 1, ["name"] = "Mana Tide Totem", ["tier"] = 7, ["id"] = 0, ["column"] = 2, ["maxRank"] = 1, ["texture"] = 135861 },
                [14] = { ["name"] = "Purification", ["tier"] = 6, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 135865 },
                [13] = { ["isExceptional"] = 1, ["name"] = "Nature's Swiftness", ["tier"] = 5, ["id"] = 0, ["column"] = 3, ["maxRank"] = 1, ["texture"] = 136076 },
                [12] = { ["name"] = "Healing Way", ["tier"] = 5, ["id"] = 0, ["column"] = 1, ["maxRank"] = 3, ["texture"] = 136044 },
                [11] = { ["name"] = "Tidal Mastery", ["tier"] = 4, ["id"] = 0, ["column"] = 3, ["maxRank"] = 5, ["texture"] = 136107 },
                [10] = { ["name"] = "Restorative Totems", ["tier"] = 4, ["id"] = 0, ["column"] = 2, ["maxRank"] = 5, ["texture"] = 136053 },
            },
        },
        ["DEATHKNIGHT"] = {
            [1] = {},
            [2] = {},
            [3] = {},
        },
    }
end

local talents_table = lib.talents_table
-- glyphs_table / glyph_r_tbl are published on `lib` above (the Glyph APIs were
-- not part of this port) but kept as locals so the ported block is self-contained.

--------------------------------------------------------------------------
-- ClassicInspector:GetNumTalentsByClass(class, tabIndex)
--
--  Parameters
--     @string class               - english class name in uppercase e.g. "WARRIOR"
--     @number tabIndex            - talent tab index (1-3)
--
--  Returns
--     @number numTalents          - number of talents in tab
--
-- Public LibStub API consumed by companion/external addons.
---@param class string
---@param tabIndex number
---@return integer
function lib:GetNumTalentsByClass(class, tabIndex)
    if (type(talents_table) ~= "table") then return 0 end
    assert(
        class == "WARRIOR" or class == "PALADIN" or class == "HUNTER" or class == "ROGUE" or class == "PRIEST" or
        class == "SHAMAN" or
        class == "MAGE" or class == "WARLOCK" or class == "DRUID" or (isWotlk and class == "DEATHKNIGHT"),
        "invalid class")
    local n = tonumber(tabIndex) or 0
    assert(n > 0 and n < 4, "tabIndex is not a valid number (1-3)")
    local classTabs = talents_table[class]
    return (type(classTabs) == "table" and type(classTabs[n]) == "table") and #classTabs[n] or 0
end

--------------------------------------------------------------------------
-- ClassicInspector:GetTalentInfoByClass(class, tabIndex, talentIndex)
--
--  Parameters
--     @string class               - english class name in uppercase e.g. "WARRIOR"
--     @number tabIndex            - talent tab index (1-3)
--     @number talentIndex         - ranging from 1 to GetNumTalents(tabIndex). counted from left to right, top to bottom.
--
--  Returns
--     @string name                - name of the talent
--     @number iconTexture         - fileID of icon texture
--     @number tier                - the row/tier that the talent sits on
--     @number column              - the column that the talent sits on
--     @number rank                - always 0
--     @number maxRank             - the maximum amount of talent points for a talent
--     @number isExceptional       - 1 if the talent is the ultimate talent, e.g. Lightwell, otherwise returns nil
--     @number available           - always 1
--     @number talentID            - talent ID
--
---@param class string
---@param tabIndex number
---@param talentIndex number
---@return string? name, number? iconTexture, number? tier, number? column, number? rank, number? maxRank, number? isExceptional, number? available, number? talentID
function lib:GetTalentInfoByClass(class, tabIndex, talentIndex)
    if (type(talents_table) ~= "table") then return nil end
    assert(
        class == "WARRIOR" or class == "PALADIN" or class == "HUNTER" or class == "ROGUE" or class == "PRIEST" or
        class == "SHAMAN" or
        class == "MAGE" or class == "WARLOCK" or class == "DRUID" or (isWotlk and class == "DEATHKNIGHT"),
        "invalid class")
    tabIndex = tonumber(tabIndex) or 0
    assert(tabIndex > 0 and tabIndex < 4, "tabIndex is not a valid number (1-3)")
    talentIndex = tonumber(talentIndex) or 0
    assert(talentIndex > 0 and talentIndex <= MAX_TALENTS_PER_TAB, "talentIndex is not a valid number")
    -- Guard the per-tab bound: MAX_TALENTS_PER_TAB caps every class, but
    -- individual tabs hold fewer talents. Indexing past a tab's real count
    -- previously raised "attempt to index a nil value" (raw talent.name).
    local classTabs = talents_table[class]
    local tab = (type(classTabs) == "table" and classTabs[tabIndex] or nil) --[[@as table<integer, table>?]]
    local talent = (type(tab) == "table" and tab[talentIndex] or nil) --[[@as { name?: string, texture?: number, tier?: integer, column?: integer, maxRank?: integer, isExceptional?: number, available?: number, id?: integer }?]]
    if (not talent) then
        return nil
    end
    return talent.name, talent.texture, talent.tier, talent.column, 0, talent.maxRank, talent.isExceptional,
        talent.available, talent.id
end

local defaultGetTalentInfoByClass = lib.GetTalentInfoByClass
---@type table<string, table<integer, number|string|false>>
local specIconByClassTab = {}

---@param arg LibForeverInspectorValue?
---@return string?
local function getPlayerGUID(arg)
    if (not arg or isSecretValue(arg)) then return nil end
    if (type(arg) == "string") then
        if (string.find(arg, "Player-", 1, true) == 1) then
            return arg
        end
        if (C_PlayerInfo and C_PlayerInfo.GUIDIsPlayer) then
            local okIsPlayer, isP = pcall(C_PlayerInfo.GUIDIsPlayer, arg)
            if (okIsPlayer and not isSecretValue(isP) and isP == true) then
                return arg
            end
        end
    end
    if (safeUnitIsPlayer(arg --[[@as string?]])) then
        return safeUnitGUID(arg)
    end
    return nil
end

-- Talent points, Classic family (Classic Era, TBC Anniversary, Titanforge).
--
-- Ported from the working LibClassicInspector. That library does NOT read
-- pointsSpent off a shim; it sums each talent's `rank`, which is the same
-- total pointsSpent reports but is read through a path that is stable across
-- the loadDeprecationFallbacks CVar being on or off:
--
--   talents[tab] += select(5, GetTalentInfo(tab, talent, isInspect, isPet, group))
--
-- The earlier port of this file replaced that with a getTalentTabPoints helper
-- that read the wrong return slots (pcall prepends a boolean, shifting every
-- position by one), so it captured `icon` instead of the point total and the
-- tooltip printed icon fileIDs such as [132164/132222/132215] as talent points.
-- That helper is gone; there is now exactly one Classic talent path and it is
-- the one from the working addon.
--
-- GetTalentInfo returns:
--   name, icon, tier, column, rank, maxRank, isExceptional, available, talentID
-- so `rank` is position 5.

local rawGetTalentInfo = _G.GetTalentInfo

---@param tabIndex integer
---@param talentIndex integer
---@param isInspect boolean?
---@param isPet boolean?
---@param groupIndex integer?
---@return string?, (number|string)?, integer?, integer?, integer?, integer?, boolean?, boolean?, integer?
local function GetTalentInfo(tabIndex, talentIndex, isInspect, isPet, groupIndex)
    if (rawGetTalentInfo) then
        ---@type boolean, string?, (number|string)?, integer?, integer?, integer?, integer?, boolean?, boolean?, integer?
        local ok, a, b, c, d, e, f, g, h, i = pcall(rawGetTalentInfo --[[@as function]], tabIndex, talentIndex,
            isInspect, isPet, groupIndex)
        if (ok) then
            return a, b, c, d, e, f, g, h, i
        end
    end
    if (C_SpecializationInfo and C_SpecializationInfo.GetTalentInfo) then
        local query = {
            specializationIndex = tabIndex,
            talentIndex = talentIndex,
            isInspect = isInspect and true or false,
            isPet = isPet and true or false,
            groupIndex = groupIndex or 1,
        }
        local ok, info = pcall(C_SpecializationInfo.GetTalentInfo, query)
        if (ok and info) then
            return info.name, info.icon, info.tier, info.column, info.rank, info.maxRank,
                info.isExceptional, info.available, info.talentID
        end
    end
    return nil, nil, nil, nil, 0, 0, nil, nil, nil
end

-- Dual specialization = the client has more than one talent GROUP for a
-- character. TBC Anniversary, WotLK and SoD / Classic Era do; Retail and WoW
-- Forever do not -- a character has exactly one specialization there, and
-- GetSpecialization(..., 2) simply echoes group 1, which produced a second
-- identical specialization line and a second icon.
--
-- The port carried the Classic-only library's predicate over verbatim:
--     isWotlk or isTBC or (C_SpecializationInfo ~= nil) or (GetNumTalentGroups ~= nil)
-- Every one of those terms is true on modern -- C_SpecializationInfo is
-- referenced on all five branches, and GetNumTalentGroups exists on Retail too --
-- so the port claimed dual spec everywhere. It was correct for a library that
-- only ever ran on the Classic family, and wrong the moment the port added
-- modern. The family flags are the honest test: they are what actually
-- distinguishes "two talent groups" from "one".
local hasDualSpec = isClassic or isTBC or isWotlk

---@param tabIndex integer
---@param isInspect boolean?
---@param isPet boolean?
---@return integer
local function getNumTalents(tabIndex, isInspect, isPet)
    if (_G.GetNumTalents) then
        local ok, n = pcall(_G.GetNumTalents, tabIndex, isInspect, isPet)
        if (ok and type(n) == "number" and not isSecretValue(n) and n > 0) then
            return n
        end
    end
    return 0
end

-- Total points invested in one talent tab, by summing each talent's rank.
-- This is the same number GetSpecializationInfo reports as pointsSpent, so the
-- [p1/p2/p3] readout is identical either way.
---@param tabIndex integer
---@param isInspect boolean?
---@param isPet boolean?
---@param groupIndex integer?
---@return integer
local function getTalentTabPoints(tabIndex, isInspect, isPet, groupIndex)
    local total = 0
    local numTalents = getNumTalents(tabIndex, isInspect, isPet)
    if (numTalents > MAX_TALENTS_PER_TAB) then
        numTalents = MAX_TALENTS_PER_TAB
    end
    for j = 1, numTalents do
        local _, _, _, _, rank = GetTalentInfo(tabIndex, j, isInspect, isPet, groupIndex)
        if (type(rank) == "number" and not isSecretValue(rank)) then
            total = total + rank
        end
    end
    return total
end

-- Points for all three tabs of one group, as an indexed table.
---@param isInspect boolean?
---@param isPet boolean?
---@param groupIndex integer?
---@return integer[]
local function getTabPointsForGroup(isInspect, isPet, groupIndex)
    return {
        getTalentTabPoints(1, isInspect, isPet, groupIndex),
        getTalentTabPoints(2, isInspect, isPet, groupIndex),
        getTalentTabPoints(3, isInspect, isPet, groupIndex),
    }
end

-- Which specialization group is currently active. `isInspect` selects the
-- inspected unit's group rather than the player's.
-- Ported from the working LibClassicInspector (GetActiveSpecGroupFor).
---@param isInspect boolean?
---@return integer
local function GetActiveSpecGroupFor(isInspect)
    if (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup) then
        local ok, g = pcall(C_SpecializationInfo.GetActiveSpecGroup, isInspect and true or false, false)
        if (ok and not isSecretValue(g) and type(g) == "number" and g > 0) then
            return g
        end
    end
    if (_G.GetActiveTalentGroup) then
        local ok, g = pcall(_G.GetActiveTalentGroup, isInspect and true or false, nil)
        if (ok and not isSecretValue(g) and type(g) == "number" and g > 0) then
            return g
        end
    end
    return 1
end

---------------------------------------------------------------------------
-- Modern (Retail / WoW Forever) specialization + talent points
---------------------------------------------------------------------------
-- Retail and WoW Forever have no GetNumTalentTabs at all, so the talent-tab
-- path above cannot run there. They do, however, expose everything needed:
-- C_SpecializationInfo.GetSpecializationInfo has the SAME 7-argument signature
-- and the SAME 10-value return on live, forever and titanforge, with
-- pointsSpent at position 7 and previewPointsSpent at position 9. So the
-- equivalent of "points in tab N" is "points spent in specialization N".
--
-- Blizzard's own inspect form is the reference:
--   C_SpecializationInfo.GetSpecializationInfo(specIndex, isInspect, isPet,
--       inspectTarget, gender, groupIndex, classID)
-- (CooldownViewerUtil.lua:73 on live).

---@param specIndex integer
---@param isInspect boolean?
---@param isPet boolean?
---@param inspectTarget string?
---@param sex integer?
---@param groupIndex integer?
---@param classID integer?
---@return { specID: integer?, name: string?, icon: (number|string)?, points: number }?
local function getModernSpecInfo(specIndex, isInspect, isPet, inspectTarget, sex, groupIndex, classID)
    if (not (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo)) then
        return nil
    end
    if (isSecretValue(specIndex) or isSecretValue(inspectTarget)) then
        return nil
    end
    local ok, specID, name, _, icon, _, _, pointsSpent, _, previewPointsSpent =
        pcall(C_SpecializationInfo.GetSpecializationInfo, specIndex, isInspect, isPet,
            inspectTarget, sex, groupIndex, classID)
    if (not ok) then
        return nil
    end
    if (isSecretValue(specID)) then specID = nil end
    if (isSecretValue(name)) then name = nil end
    if (isSecretValue(icon)) then icon = nil end
    local spent = (not isSecretValue(pointsSpent) and tonumber(pointsSpent)) or 0
    local preview = (not isSecretValue(previewPointsSpent) and tonumber(previewPointsSpent)) or 0
    return {
        specID = specID,
        name = name,
        icon = icon,
        points = spent + preview,
    }
end

-- Resolves a live unit's specialization data on the modern API.
-- Returns specIndex (1-based, the form GetSpecializationName indexes by),
-- specID, the engine's localized name/icon, and points[1..n].
---@param unit string
---@param groupIndex integer?
---@return { specIndex: integer?, specID: integer?, specName: string?, specIcon: (number|string)?, points: number[] }?
local function getModernSpecData(unit, groupIndex)
    if (not (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization)) then
        return nil
    end
    -- UnitExists is SecretArguments="AllowedWhenUntainted": a secret token here
    -- is refused outright, so the token is tested before the query (an empty or
    -- secret token simply answers false and no spec is read).
    if (not safeUnitExists(unit)) then
        return nil
    end

    local isSelf = (unit == "player")
    groupIndex = groupIndex or 1

    -- C_SpecializationInfo.GetSpecialization(isInspect, isPet, specGroupIndex,
    -- specializationIndex) is the only group-aware form. GetInspectSpecialization
    -- takes just a unit and therefore cannot tell group 1 from group 2, which is
    -- why inspecting a dual-spec'd player used to report the same spec for both.
    ---@type integer?
    local activeSpecID = nil
    ---@type integer?
    local activeSpecIndex = nil
    if (not isForever and not isSelf and C_SpecializationInfo.GetInspectSpecialization) then
        local iOk, iId = pcall(C_SpecializationInfo.GetInspectSpecialization, unit)
        if (iOk and not isSecretValue(iId) and type(iId) == "number") then
            if (iId > 0) then
                activeSpecID = iId --[[@as integer]]
            end
        end
    end
    if (isForever or isSelf or not activeSpecID) then
        local specOk, specId = pcall(C_SpecializationInfo.GetSpecialization, not isSelf, false, groupIndex, 1)
        if (specOk and not isSecretValue(specId)) then
            -- Both Forever and Retail return a 1-based specialization INDEX here.
            -- Blizzard passes it straight to GetSpecializationInfo, which takes an index
            -- (Blizzard_Collections/Mainline/Blizzard_HeirloomCollection.lua:29-33).
            if (type(specId) == "number" and specId >= 1) then
                activeSpecIndex = specId
            end
        end
    end

    -- Fallbacks for clients where the group-aware call returns nothing.
    if (not activeSpecIndex and (not activeSpecID or activeSpecID <= 0) and isSelf) then
        if (_G.GetSpecialization) then
            local gOk, gId = pcall(_G.GetSpecialization, false, nil, groupIndex)
            if (gOk and not isSecretValue(gId) and type(gId) == "number" and gId > 0) then
                activeSpecIndex = gId --[[@as integer]]
            end
        end
    end
    if (not activeSpecIndex and (not activeSpecID or activeSpecID <= 0)
            and C_SpecializationInfo.GetInspectSpecialization) then
        local iOk, iId = pcall(C_SpecializationInfo.GetInspectSpecialization, unit)
        if (iOk and not isSecretValue(iId) and type(iId) == "number") then
            if (iId > 0) then
                activeSpecID = iId --[[@as integer]]
            end
        end
    end
    if (not activeSpecIndex and (not activeSpecID or activeSpecID <= 0)) then
        return nil
    end

    -- classID is required for the inspect form. Reverse-derive it from the spec
    -- rather than parsing a class token, so no client-version-specific class
    -- token table is needed.
    local classID
    if (type(activeSpecID) == "number" and activeSpecID > 0 and C_SpecializationInfo.GetClassIDFromSpecID) then
        local ok, id = pcall(C_SpecializationInfo.GetClassIDFromSpecID, activeSpecID)
        if (ok and not isSecretValue(id) and type(id) == "number") then classID = id end
    end
    if (not classID and type(_G.UnitClass) == "function") then
        local okClass, _, _, unitClassID = pcall(_G.UnitClass, unit)
        if (okClass and not isSecretValue(unitClassID) and type(unitClassID) == "number") then
            classID = unitClassID
        end
    end

    local specCount = 3
    if (classID and C_SpecializationInfo.GetNumSpecializationsForClassID) then
        local ok, n = pcall(C_SpecializationInfo.GetNumSpecializationsForClassID, classID)
        if (ok and type(n) == "number" and not isSecretValue(n) and n > 0) then
            specCount = n
        end
    end

    local sex = nil
    if (type(_G.UnitSex) == "function" and not isSecretValue(unit)) then
        local okSex, unitSex = pcall(_G.UnitSex, unit)
        if (okSex and not isSecretValue(unitSex)) then
            sex = unitSex
        end
    end
    local points = {}
    local specIndex, specName, specIcon
    for i = 1, specCount do
        local info = getModernSpecInfo(i, not isSelf, false, isSelf and nil or unit, sex,
            groupIndex, classID)
        if (info) then
            points[i] = info.points
            if (activeSpecIndex and (not activeSpecID or activeSpecID <= 0)) then
                if (i == activeSpecIndex) then
                    specIndex = i
                    specName = info.name
                    specIcon = info.icon
                    activeSpecID = info.specID
                end
            elseif (info.specID == activeSpecID) then
                specIndex = i
                specName = info.name
                specIcon = info.icon
            end
        end
    end

    if (not specIndex) then
        -- Active spec not in the enumerated range: fall back to the spec with
        -- the most points invested, which is the same rule the talent-tab path
        -- uses to pick a tab.
        local maxPts = -1
        for i = 1, specCount do
            local p = points[i] or 0
            if (p > maxPts) then
                maxPts = p
                specIndex = i
            end
        end
        if (not specIndex) then return nil end
    end

    if (not specName and C_SpecializationInfo.GetSpecializationInfo and specIndex) then
        local info = getModernSpecInfo(specIndex, not isSelf, false, isSelf and nil or unit, sex,
            groupIndex, classID)
        specName = info and info.name
        specIcon = info and info.icon
        if (isForever and info and info.specID) then
            activeSpecID = info.specID
        end
    end

    return {
        specIndex = specIndex,
        specID = activeSpecID,
        specName = specName,
        specIcon = specIcon,
        points = points,
        specCount = specCount,
    }
end

---------------------------------------------------------------------------
-- Forever / Camelot talents
---------------------------------------------------------------------------
-- Camelot ("WoW Forever", interface 16001) is not the Classic talent system
-- and is not the Retail spec line either: one class-level specialization,
-- three talent trees (trait node groups) and up to two spec groups
-- (Primary/Secondary). The Client's own Camelot talent frame reads it from
-- C_Traits, never from GetNumTalentTabs:
--
--   * tree name + icon: TraitGroupDisplayInfo.displayName / .icon, returned by
--     C_Traits.GetGroupDisplayInfoByTreeID(treeID) (SharedTraitsDocumentation.lua).
--   * per-tree points: the first currencyInfo's `spent`, which is exactly what
--     the client puts in its tree header (Camelot/ClassTalents/
--     Blizzard_ClassTalentsFrame.lua:337-340). `spentInTree` is the fallback.
--   * player spec groups: GetNumSpecGroups() and
--     C_SpecializationInfo.GetActiveSpecGroup(); the config for a group is
--     C_SpecializationInfo.GetCombatConfigIDForSpecGroup(groupIndex)
--     (Blizzard_ClassTalentsFrame.lua:112-124).
--   * inspected player: the single config
--     Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID (-1;
--     TraitConstantsDocumentation.lua), which Blizzard loads at
--     Blizzard_ClassTalentsFrame.lua:887. Camelot hides the Primary/Secondary
--     tabs while inspecting (UpdateInspecting), so that config carries the
--     inspected player's ACTIVE group; the inactive group is attempted through
--     the documented inspect talent query and is never synthesized.
--
-- Every call is pcall'd and every API is presence-checked: this runs from the
-- tooltip path and from INSPECT_READY, and a missing namespace must degrade to
-- "no Talents line", never to a thrown error that aborts the render.
local FOREVER_TALENT_MEMO_TTL = 2

---@return boolean
local function foreverTraitsAvailable()
    return (type(C_Traits) == "table"
        and type(C_Traits.GetConfigInfo) == "function"
        and type(C_Traits.GetGroupDisplayInfoByTreeID) == "function"
        and type(C_Traits.GetGroupCurrencyInfo) == "function")
end

-- One trait config -> the three trees with their names, icons and point
-- totals. Returns nil when the config does not answer.
---@param configID integer?
---@return table?
local function readForeverConfig(configID)
    if (type(configID) ~= "number" or isSecretValue(configID) or configID == 0 or not foreverTraitsAvailable()) then return nil end
    local ok, info = pcall(C_Traits.GetConfigInfo, configID)
    if (not ok or type(info) ~= "table") then return nil end
    local treeIDs = info.treeIDs
    local treeID = type(treeIDs) == "table" and treeIDs[1] or nil
    if (type(treeID) ~= "number" or isSecretValue(treeID)) then return nil end

    local dOk, displayInfos = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
    if (not dOk or type(displayInfos) ~= "table" or isSecretValue(displayInfos)) then return nil end

    local ordered = {}
    for i = 1, #displayInfos do
        local d = displayInfos[i]
        if (type(d) == "table" and not isSecretValue(d.groupID) and not isSecretValue(d.displayName) and not isSecretValue(d.icon)) then
            ordered[#ordered + 1] = d
        end
    end
    -- orderIndex is the order the client draws the trees in.
    ---@param a table
    ---@param b table
    ---@return boolean
    table.sort(ordered, function(a, b)
        local oiA = (type(a) == "table" and not isSecretValue(a.orderIndex)) and (a.orderIndex or 0) or 0
        local oiB = (type(b) == "table" and not isSecretValue(b.orderIndex)) and (b.orderIndex or 0) or 0
        return oiA < oiB
    end)

    local groupIDs, trees = {}, {}
    for i = 1, #ordered do
        local d = ordered[i]
        if (type(d) == "table" and type(d.groupID) == "number") then
            groupIDs[#groupIDs + 1] = d.groupID
            trees[#trees + 1] = {
                groupID = d.groupID,
                name = d.displayName,
                icon = d.icon,
            }
        end
    end
    if (#trees == 0) then return nil end

    local cOk, groupInfos = pcall(C_Traits.GetGroupCurrencyInfo, configID, groupIDs)
    if (not cOk or type(groupInfos) ~= "table") then return nil end
    local spentByGroup = {}
    for _, gi in ipairs(groupInfos) do
        if (type(gi) == "table" and type(gi.traitNodeGroupID) == "number" and not isSecretValue(gi.traitNodeGroupID)) then
            local ci = gi.currencyInfos and gi.currencyInfos[1]
            local rawSpent = ci and (ci.spent or ci.spentInTree)
            local spent = 0
            if (rawSpent and not isSecretValue(rawSpent)) then
                spent = tonumber(rawSpent) or 0
            end
            spentByGroup[gi.traitNodeGroupID] = spent
        end
    end
    for i = 1, #trees do
        trees[i].points = spentByGroup[trees[i].groupID] or 0
    end
    return trees
end

local MAX_FOREVER_TALENT_INDEX = 40
local MAX_FOREVER_TALENT_TIERS = 7
local MAX_FOREVER_TALENT_COLUMNS = 3

-- Picks the tree with the most points (the Classic/TBC rule) and returns the
-- three point totals in tree order. A character with no points yet resolves
-- to the first tree and [0/0/0].
---@param trees LibForeverInspectorForeverTree[]?
---@param points number[]
---@param groupIndex integer
---@return LibForeverInspectorForeverGroupEntry?
local function buildForeverEntryFromPoints(trees, points, groupIndex)
    if (not trees or #trees == 0) then return nil end
    local count = math.min(#trees, 3)
    local best, bestPts = 1, -1
    for i = 1, count do
        local p = (points and points[i]) or 0
        if (p > bestPts) then
            best, bestPts = i, p
        end
    end
    return {
        index = groupIndex,
        name = trees[best] and trees[best].name or nil,
        icon = trees[best] and trees[best].icon or nil,
        p1 = (points and points[1]) or 0,
        p2 = (points and points[2]) or 0,
        p3 = (points and points[3]) or 0,
    }
end

---@param trees LibForeverInspectorForeverTree[]?
---@param groupIndex integer
---@return LibForeverInspectorForeverGroupEntry?
local function buildForeverGroupEntry(trees, groupIndex)
    if (not trees or #trees == 0) then return nil end
    local points = {}
    for i = 1, #trees do points[i] = trees[i].points or 0 end
    return buildForeverEntryFromPoints(trees, points, groupIndex)
end

-- The inspected player's ACTIVE group is the single trait config. The INACTIVE
-- group is not in that config, so it is attempted through the documented
-- inspect talent query and drawn only when the client answers for that same
-- unit and group index -- never another player's data. Both query forms are
-- probed once (the linear per-tab form first, the modern tier/column form
-- second); a silent client returns nil and the caller draws no second line.
---@param unit string?
---@param groupIndex integer
---@param treeCount integer
---@return number[]?
local function readInspectGroupPoints(unit, groupIndex, treeCount)
    if (not (C_SpecializationInfo and C_SpecializationInfo.GetTalentInfo)) then return nil end
    if (isSecretValue(unit) or not unit) then return nil end

    local q = {
        specializationIndex = 1,
        talentIndex = 1,
        isInspect = true,
        isPet = false,
        groupIndex = groupIndex,
        target = unit,
    }
    local function query()
        local ok, info = pcall(C_SpecializationInfo.GetTalentInfo, q)
        if (not ok) then return nil end
        return info
    end

    local linear = query()
    local grid = nil
    if (not linear) then
        q.talentIndex = nil
        q.tier = 1
        q.column = 1
        grid = query()
    end
    if (not linear and not grid) then return nil end

    local points, any = {}, false
    for t = 1, math.min(treeCount, 3) do
        local total = 0
        local seen = false
        q.specializationIndex = t
        if (linear) then
            q.tier = nil
            q.column = nil
            for i = 1, MAX_FOREVER_TALENT_INDEX do
                local info
                if (i == 1 and t == 1) then
                    info = linear
                else
                    q.talentIndex = i
                    info = query()
                end
                if (type(info) ~= "table" or isSecretValue(info)) then break end
                seen = true
                local rawRank = info.rank
                if (not isSecretValue(rawRank)) then
                    local rankN = tonumber(rawRank)
                    if (rankN and not isSecretValue(rankN)) then
                        total = total + rankN
                    end
                end
            end
        else
            q.talentIndex = nil
            for tier = 1, MAX_FOREVER_TALENT_TIERS do
                q.tier = tier
                for column = 1, MAX_FOREVER_TALENT_COLUMNS do
                    q.column = column
                    local info = query()
                    if (type(info) == "table" and not isSecretValue(info)) then
                        seen = true
                        local rawRank = info.rank
                        if (not isSecretValue(rawRank)) then
                            local rankN = tonumber(rawRank)
                            if (rankN and not isSecretValue(rankN)) then
                                total = total + rankN
                            end
                        end
                    end
                end
            end
        end
        if (seen) then any = true end
        points[t] = total
    end
    if (not any) then return nil end
    return points
end

-- The player's own groups. A second group is read only when the client says
-- it exists; before level 40 GetNumSpecGroups() is 1 and no second line is
-- fabricated.
---@return LibForeverInspectorForeverTalentData?
local function buildPlayerForeverTalents()
    if (not isForever or not foreverTraitsAvailable()) then return nil end
    -- Primary always renders; a second spec group is read only when the
    -- client says one exists. GetNumSpecGroups is optional for the primary:
    -- default to one group when it does not answer, so the primary tree by
    -- most points still shows. (secondary is gated on GetNumSpecGroups>1)
    local groups = 1
    if (type(GetNumSpecGroups) == "function") then
        local okGroups, groupCount = pcall(GetNumSpecGroups)
        if (okGroups and not isSecretValue(groupCount) and type(groupCount) == "number" and groupCount > 0) then
            groups = math.min(groupCount, 2)
        end
    end
    local entries = {}
    for g = 1, groups do
        local configID
        if (C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup) then
            local ok, id = pcall(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, g)
            if (ok) then configID = id end
        end
        -- Never duplicate group 1 under the group-2 index: a group whose
        -- config does not answer is simply absent, and the renderer draws
        -- only the groups the client actually reported.
        local trees = configID and readForeverConfig(configID) or nil
        local entry = buildForeverGroupEntry(trees, g)
        if (entry) then entries[#entries + 1] = entry end
    end
    if (#entries == 0) then return nil end
    return { active = GetActiveSpecGroupFor(false), entries = entries }
end

-- An inspected player's active group, captured at INSPECT_READY so the data
-- is tied to the GUID that fired the event and never to a later hover.
---@param unit string?
---@return LibForeverInspectorForeverTalentData?
local function buildInspectForeverTalents(unit)
    if (not isForever or not foreverTraitsAvailable()) then return nil end
    if (type(C_Traits.HasValidInspectData) == "function") then
        local ok, valid = pcall(C_Traits.HasValidInspectData)
        if (not ok or isSecretValue(valid) or valid ~= true) then return nil end
    end
    -- The inspect trait config ID is the documented Camelot constant; a missing
    -- or invalid value means the config cannot be read, so return nil rather
    -- than guessing -1.
    local inspectID
    if (type(Constants) == "table" and type(Constants.TraitConsts) == "table") then
        inspectID = Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
    end
    if (type(inspectID) ~= "number") then return nil end
    local trees = readForeverConfig(inspectID)
    if (not trees) then return nil end
    local active = GetActiveSpecGroupFor(true)
    local activeEntry = buildForeverGroupEntry(trees, active)
    if (not activeEntry) then return nil end
    local entries = { activeEntry }

    -- Best effort, per the operator: if the client exposes the inactive group,
    -- show it; if it does not answer, no second line is drawn at all.
    if (type(GetNumSpecGroups) == "function") then
        local ok, total = pcall(GetNumSpecGroups, true)
        if (ok and not isSecretValue(total) and type(total) == "number" and total > 1) then
            for g = 1, math.min(total, 2) do
                if (g ~= active) then
                    local points = readInspectGroupPoints(unit, g, #trees)
                    local entry = points and buildForeverEntryFromPoints(trees, points, g) or nil
                    if (entry) then entries[#entries + 1] = entry end
                end
            end
        end
    end
    return { active = active, entries = entries }
end

-- Forever-only accessor: reads the inspected player's Camelot trait trees
-- directly from C_Traits using Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID.
-- Returns nil on non-Forever clients, when any required API is missing, or
-- when the config does not answer. Never throws.
---@return table?
local function readForeverInspectTalentData()
    if (not isForever) then return nil end
    local constants = Constants
    if (type(constants) ~= "table") then constants = _G.Constants end
    local inspectID
    if (type(constants) == "table" and type(constants.TraitConsts) == "table") then
        inspectID = constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
    end
    if (type(inspectID) ~= "number") then return nil end
    if (not foreverTraitsAvailable()) then return nil end
    local ctraits = C_Traits
    if (type(ctraits) ~= "table") then ctraits = _G.C_Traits end
    if (type(ctraits) ~= "table") then return nil end
    if (type(ctraits.HasValidInspectData) == "function") then
        local okValid, valid = pcall(ctraits.HasValidInspectData)
        if (not okValid or isSecretValue(valid) or valid ~= true) then return nil end
    end
    local trees = readForeverConfig(inspectID)
    if (not trees or #trees == 0) then return nil end

    local enriched = {}
    for i = 1, #trees do
        local t = trees[i] --[[@as table?]]
        if (type(t) == "table") then
            local name = t.name --[[@as string?]]
            if (name == nil and type(t.displayName) == "string") then name = t.displayName --[[@as string]] end
            local spent = t.points --[[@as number?]]
            if (type(spent) ~= "number") then
                spent = tonumber(t.spent) or tonumber(t.spentInTree) or 0
            end
            local rec = {
                groupID = t.groupID,
                name = name,
                displayName = name,
                icon = t.icon,
                points = spent,
                spent = spent,
                spentInTree = spent,
            }
            enriched[#enriched + 1] = rec
        end
    end
    if (#enriched == 0) then return nil end

    local entry = buildForeverGroupEntry(trees, 1)
    local entries = {}
    if (type(entry) == "table") then entries[1] = entry end

    local result = enriched
    result.active = 1
    result.entries = entries
    result.trees = enriched
    result.inspectID = inspectID
    return result
end

-- Public LibStub API consumed by companion/external addons.
---@param unitorguid string?
---@return table?
function lib:GetForeverInspectTalentData(unitorguid)
    return readForeverInspectTalentData()
end

-- Historical alias names for the same accessor. Other addons and older Extras
-- builds call these spellings; they are part of the library's public surface,
-- so they stay even though nothing in this repo calls them today.
local foreverInspectTalentAccessor = function()
    return readForeverInspectTalentData()
end
lib.GetForeverInspectTalentData = foreverInspectTalentAccessor
lib.GetForeverInspectTalents = foreverInspectTalentAccessor
lib.GetForeverInspectTraitTrees = foreverInspectTalentAccessor
lib.GetForeverTraitTrees = foreverInspectTalentAccessor
lib.GetForeverTraitData = foreverInspectTalentAccessor
lib.GetForeverTalentTrees = foreverInspectTalentAccessor
lib.GetForeverInspectTalentTrees = foreverInspectTalentAccessor
lib.ReadForeverInspectTraits = foreverInspectTalentAccessor
lib.GetInspectForeverTalentData = foreverInspectTalentAccessor

---------------------------------------------------------------------------
-- Specialization icon
---------------------------------------------------------------------------
-- C_SpecializationInfo.GetTalentInfo has an identical signature and an
-- identical TalentInfoResult on all five clients, and TalentInfoResult.icon is
-- a fileID everywhere, which is why the result is drawn with a Texture rather
-- than a |T escape (|T accepts only a texture path or an atlas).
--
-- What differs is the QUERY. Two forms ship, selected by the FrameXML toc:
--
--   Form A -- Classic Era (Blizzard_FrameXML_Vanilla), TBC Anniversary
--             (Blizzard_FrameXML_TBC) and Titanforge (wrath) all load
--             Vanilla\TalentFrameBase.lua, which queries by talent index:
--                 Vanilla/TalentFrameBase.lua
--                   talentInfoQuery.specializationIndex = selectedTab
--                   talentInfoQuery.talentIndex = i        -- 1..MAX_NUM_TALENT_S
--                   talentInfoQuery.isInspect / isPet / groupIndex
--
--   Form B -- Retail and WoW Forever load [Family]\TalentFrameBase.lua
--             (Mainline\), which queries by tier and column:
--                 Mainline/TalentFrameBase.lua
--                   talentInfoQuery.tier = tier
--                   talentInfoQuery.column = column
--                   talentInfoQuery.groupIndex / isInspect / target
--
-- The preferred form is chosen by family, and the other is tried only if the
-- first yields nothing, so a wrong guess about the client degrades to a slower
-- lookup rather than a missing icon.

local MAX_LINEAR_TALENTS = 40 -- Vanilla/TalentFrameBase.lua: MAX_NUM_TALENTS
local MAX_GRID_TIERS = 20
local MAX_GRID_COLUMNS = 5
-- Hard ceiling on GetTalentInfo calls per resolution, so a client that answers
-- every query can never turn a tooltip hover into a long pcall loop.
local MAX_ICON_QUERIES = 120

---@param specIndex integer
---@param groupIndex integer
---@param isInspect boolean?
---@param target string?
---@return (number|string)? icon, boolean found
local function queryTalentIcon(specIndex, groupIndex, isInspect, target)
    if (not (C_SpecializationInfo and C_SpecializationInfo.GetTalentInfo)) then
        return nil, false
    end

    local budget = MAX_ICON_QUERIES
    ---@type (number|string)?
    local bestIcon = nil
    local bestTier = -1

    ---@param info table?
    local function consider(info)
        if (not info or type(info) ~= "table" or isSecretValue(info)
                or type(info.icon) == "nil" or isSecretValue(info.icon)) then
            return
        end
        if (info.icon == 0 or info.icon == "") then
            return
        end
        -- Signature/exceptional talent is the most recognisable stand-in for a
        -- specialization, so it wins outright; otherwise prefer the deepest tier.
        local exceptional = info.isExceptional --[[@as boolean?]]
        local tierN = tonumber(info.tier)
        if (type(exceptional) == "boolean" and not isSecretValue(exceptional) and exceptional) then
            bestIcon, bestTier = info.icon --[[@as (number|string)?]], math.huge
        elseif (tierN and not isSecretValue(tierN) and tierN > bestTier) then
            bestIcon, bestTier = info.icon --[[@as (number|string)?]], tierN
        end
    end

    ---@param query table
    local function run(query)
        if (budget <= 0) then return end
        budget = budget - 1
        local ok, info = pcall(C_SpecializationInfo.GetTalentInfo, query)
        if (ok) then
            consider(info)
        end
    end

    -- Form A: by linear talent index (reusing a single query table).
    local function linearPass()
        local count = MAX_LINEAR_TALENTS
        if (_G.GetNumTalents) then
            local ok, n = pcall(_G.GetNumTalents, specIndex, isInspect, false)
            if (ok and type(n) == "number" and not isSecretValue(n) and n > 0 and n < count) then
                count = n
            end
        end
        local q = {
            specializationIndex = specIndex,
            talentIndex = 1,
            isInspect = isInspect and true or false,
            isPet = false,
            groupIndex = groupIndex,
        }
        for i = 1, count do
            q.talentIndex = i
            run(q)
        end
    end

    -- Form B: by tier and column (reusing a single query table).
    local function gridPass()
        local q = {
            tier = 1,
            column = 1,
            groupIndex = groupIndex,
            isInspect = isInspect and true or false,
            target = target,
            specializationIndex = specIndex,
        }
        for tier = 1, MAX_GRID_TIERS do
            local rowHit = false
            q.tier = tier
            for column = 1, MAX_GRID_COLUMNS do
                local before = bestIcon
                q.column = column
                run(q)
                if (bestIcon ~= before) then
                    rowHit = true
                end
            end
            -- A fully empty tier means we are past the end of the tree; a
            -- partially filled one is normal (trees are not rectangles).
            if (budget <= 0) then return end
            if (not rowHit and tier > 2) then return end
        end
    end

    local preferLinear = (isClassic or isTBC or isWotlk)
    if (preferLinear) then
        linearPass()
        if (not bestIcon) then gridPass() end
    else
        gridPass()
        if (not bestIcon) then linearPass() end
    end

    return bestIcon, bestIcon ~= nil
end

---@type table<string, (number|string|false)>
local specializationIconCache = {}
---@type table<string, number>
local specializationIconMissUntil = {}

-- Returns a Texture-ready icon for a specialization, or nil. MODERN CLIENTS
-- ONLY (Retail / WoW Forever).
--
-- Named GetModernSpecializationIcon, not GetSpecializationIcon: the latter is a
-- different function further down this file (a full implementation, not a stub)
-- that resolves icons from cached data, and defining this one under the same name
-- silently overwrote it.
--
-- Deliberately does not participate in the Classic path: the Classic icon
-- lookup in main.lua is the original, known-working one and is left untouched.
-- This exists purely because the two modern clients need a query form the
-- Classic code does not have.
--
--   specIndex  1-based specialization index (NOT a specID)
--   groupIndex spec group, 1 or 2
--   isInspect  true when reading another unit
--   target     that unit token, required for the grid query form
---@param specIndex number?
---@param groupIndex number?
---@param isInspect boolean?
---@param target string?
---@return (number|string)?
function lib:GetModernSpecializationIcon(specIndex, groupIndex, isInspect, target)
    -- Hard gate: never let this run on the Classic family.
    if (not (isRetail or isForever)) then
        return nil
    end
    if (isSecretValue(specIndex) or isSecretValue(groupIndex) or isSecretValue(target) or not specIndex) then
        return nil
    end
    groupIndex = groupIndex or 1
    local key = table.concat({
        tostring(specIndex), tostring(groupIndex),
        isInspect and "i" or "s", tostring(target),
    }, "|")

    local cached = specializationIconCache[key]
    if (cached ~= nil) then
        -- `false` is the cached "no icon" answer; any other value is the icon.
        return cached or nil
    end

    -- Stable-state-unaware inspect targets do not cache a `false` miss, so
    -- without this guard each hover would re-run the (expensive) talent grid
    -- pass for them. Re-query at most every 5s instead. A real icon that
    -- streams in later is picked up at the next interval.
    if (isInspect and not cached) then
        local getNow = _G.GetTime
        local now = type(getNow) == "function" and getNow() or 0
        local missUntil = specializationIconMissUntil[key]
        if (type(missUntil) == "number" and now < missUntil) then
            return nil
        end
    end

    local icon = queryTalentIcon(specIndex, groupIndex, isInspect, target)
    if (isSecretValue(icon)) then
        icon = nil
    end

    -- The fallback below is ONLY valid for the local player.
    --
    -- C_SpecializationInfo.GetSpecializationInfo is called here with no unit
    -- argument, so it always answers for the LOCAL player's spec at
    -- specIndex. Running it for an inspect target therefore painted the
    -- hovering player's own spec icon onto someone else -- reported as a
    -- "stray" icon, e.g. a warrior's arms appearing while hovering other
    -- characters. It only ever fires when the grid pass found nothing, which
    -- for an inspect target is the normal state for a player you have not
    -- inspected yet.
    --
    -- For an inspect target the honest answer is no icon. Returning the local
    -- player's icon is worse than returning nothing, because it is confidently
    -- wrong.
    if (icon == nil and not isInspect
            and C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) then
        local ok, _, _, _, specIcon = pcall(function()
            local a, b, c, d = C_SpecializationInfo.GetSpecializationInfo(specIndex)
            if (isSecretValue(d)) then return nil, nil, nil, nil end
            if ((type(d) == "number" or type(d) == "string") and d ~= 0) then
                return a, b, c, d
            end
            return nil, nil, nil, nil
        end)
        if (ok and not isSecretValue(specIcon) and type(specIcon) ~= "nil") then
            icon = specIcon --[[@as (number|string)?]]
        end
    end

    if (isInspect and icon == nil) then
        -- No talent data for this unit yet. Do NOT cache the miss: caching
        -- `false` here would make "no icon" stick for the rest of the session,
        -- so the icon would never appear even after their talents stream in and
        -- the answer becomes knowable. Skip the write and arm the 5s re-query
        -- gate above so hover stops re-running the talent grid every frame.
        local getNow = _G.GetTime
        local now = type(getNow) == "function" and getNow() or 0
        specializationIconMissUntil[key] = now + 5
        return nil
    end

    specializationIconCache[key] = icon or false
    return icon
end

-- Public LibStub API consumed by companion/external addons.
function lib:InvalidateModernSpecializationIconCache()
    specializationIconCache = {}
    specializationIconMissUntil = {}
end

---@param link string?
---@return table?
local function createItemWrapper(link)
    if (type(link) ~= "string" or isSecretValue(link)) then return nil end
    if (_G.Item and _G.Item.CreateFromItemLink) then
        local ok, item = pcall(_G.Item.CreateFromItemLink, _G.Item, link)
        if (ok and item) then
            return item
        end
    end
    local itemID = tonumber(string.match(link, "item:(%d+)"))
    return {
        IsItemDataCached = function()
            -- GetItemInfo is MayReturnNothing and
            -- SecretArguments="AllowedWhenUntainted" (ItemDocumentation.lua at
            -- the pin). The bare global is only the deprecated alias installed
            -- by Blizzard_DeprecatedItemScript, which is absent on Forever and
            -- Retail, so resolve the C_Item namespace first and guard the
            -- function -- the old bare call raised "attempt to call global
            -- 'GetItemInfo'" there. A secret link is refused at the call, so
            -- the token is tested before it; the pcall owns any refusal, and
            -- the ok flag is the call result while a nil first value is the
            -- "not cached yet" answer this predicate reports.
            if (isSecretValue(link)) then return false end
            local getItemInfo = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
            if (type(getItemInfo) ~= "function") then return false end
            local ok, itemName = pcall(getItemInfo, link)
            return ok and type(itemName) ~= "nil"
        end,
        GetItemLink = function()
            return link
        end,
        GetItemID = function()
            return itemID
        end,
        ---@param self table
        ---@param cb function
        ContinueOnItemLoad = function(self, cb)
            if (self:IsItemDataCached()) then
                cb()
            elseif (C_Timer and C_Timer.After) then
                C_Timer.After(0.2, cb)
            end
        end,
        -- Must match ItemMixin's contract: same as ContinueOnItemLoad but
        -- returns a cancel function. main.lua repaints an uncached item tooltip
        -- through this, so without it the repaint is never registered at all on
        -- the fallback path -- pcall(item.ContinueWithCancelOnItemLoad, ...) sees
        -- a nil callee and silently declines.
        ---@param self table
        ---@param cb function
        ---@return function?
        ContinueWithCancelOnItemLoad = function(self, cb)
            if (self:IsItemDataCached()) then
                cb()
                return function() end
            elseif (C_Timer and C_Timer.After) then
                local live = true
                C_Timer.After(0.2, function()
                    if (live) then
                        cb()
                    end
                end)
                return function()
                    live = false
                end
            end
            return function() end
        end,
    }
end

-- Builds talentPoints[group][tabIndex] for every group the client supports.
-- The old cache only ever stored group 1, so inspecting a dual-spec'd player
-- returned group 1's data for group 2 as well and the inactive spec could never
-- be distinguished from the active one.
---@param isInspect boolean
---@param unit string?
---@return table<integer, number[]>
local function buildGroupTalentPoints(isInspect, unit)
    local out = {}
    local groups = hasDualSpec and 2 or 1
    for g = 1, groups do
        out[g] = {
            getTalentTabPoints(1, isInspect, false, g),
            getTalentTabPoints(2, isInspect, false, g),
            getTalentTabPoints(3, isInspect, false, g),
        }
    end
    return out
end

-- specIndexByGroup[group] = the tab with the most points in that group.
---@param unit string?
---@return table<integer, integer>?
local function buildSpecIndexByGroup(unit)
    -- if (not unit) then return end
    local out = {}
    local groups = hasDualSpec and 2 or 1
    for g = 1, groups do
        local pts = getTabPointsForGroup(true, false, g)
        local maxPts, topTab = -1, 1
        for t = 1, 3 do
            local p = pts[t] or 0
            if (p > maxPts) then
                maxPts = p
                topTab = t
            end
        end
        out[g] = topTab
    end
    return out
end

-- Player-only wrapper around GetInventoryItemLink, used by both the cache write
-- below and lib:GetInventoryItemMixin.
--
-- The API is resolved from _G at CALL time (never latched into a file-scope
-- local) and invoked through pcall, deliberately, for two independent reasons:
--   * the workspace's Classic-family declaration of GetInventoryItemLink takes
--     no parameters, so a direct two-argument call is rejected by the analyzer
--     ("expects a maximum of 0 argument(s)") -- routing it through pcall keeps
--     that wrong signature from being baked into the inspect hot path;
--   * whatever the engine actually exposes this as, the call must not be able
--     to raise while cacheUnitData is populating the cache straight from the
--     INSPECT_READY handler.
-- Anything that is not a string is treated as "no link", so a shim returning
-- nil/0/false leaves the slot empty instead of poisoning it.
---@param unit string?
---@param slot integer
---@return string?
local function inventoryItemLink(unit, slot)
    if (isSecretValue(unit) or type(unit) ~= "string") then return nil end
    local api = _G.GetInventoryItemLink
    if (type(api) ~= "function") then return nil end
    local ok, link = pcall(api, unit, slot)
    if (ok and type(link) == "string" and not isSecretValue(link)) then
        return link
    end
    return nil
end

-- Cache limits and the asynchronous retry schedule.
--
-- MAX is the session memory ceiling. Entries are evicted only when they are
-- old, complete, and not a live unit this client knows -- an entry with a
-- retry in flight is never removed from under its own closure.
--
-- The retry budget is per INSPECTION, not per record: cacheUnitData resets it
-- when called from INSPECT_READY (isRetry nil), so a record that exhausted its
-- retries in an earlier inspection cannot finalise a fresh one on its first
-- call. (The old budget was per entry and could start exhausted.)
local CACHE_MAX_ENTRIES = 512
local CACHE_RETRY_LIMIT = 6
local CACHE_RETRY_DELAYS = { 0.10, 0.20, 0.30, 0.45, 0.65, 0.90 }
-- How long a read that exhausted its retries parks the entry before another
-- hover may ask again. Progressive short ladder (0.5s -> 1.0s -> 2.0s) so moving
-- between players in a city recovers quickly instead of stalling for 15-30s,
-- while still stopping every single frame from firing NotifyInspect.
local CACHE_FAILED_BACKOFFS = { 0.5, 1.0, 2.0 }
-- Slightly more conservative ladder for pending inspect timeouts, which often
-- reflect server throttling rather than missing item links.
local INSPECT_TIMEOUT_BACKOFFS = { 0.75, 1.5, 2.5 }
-- 2 x CACHE_REFRESH_DELAY (300). Literal because that constant is declared
-- further down, beside the inspect tick; a local declared later is a global
-- lookup here, not the value.
local CACHE_EVICT_AGE = 600
-- Bounded cross-reload cache persisted by TacoTip in TacoTipConfig.recentCache.
local RECENT_CACHE_MAX_ENTRIES = 128
local RECENT_CACHE_TTL = 1800
lib.RECENT_CACHE_MAX_ENTRIES = RECENT_CACHE_MAX_ENTRIES
lib.RECENT_CACHE_TTL = RECENT_CACHE_TTL

---@return number?
local function epochSeconds()
    local srv = _G.GetServerTime
    if (type(srv) == "function") then
        local ok, v = pcall(srv)
        if (ok and type(v) == "number" and not isSecretValue(v) and v > 0) then
            return v
        end
    end
    local clk = _G.time
    if (type(clk) == "function") then
        local ok, v = pcall(clk)
        if (ok and type(v) == "number" and not isSecretValue(v) and v > 0) then
            return v
        end
    end
    return nil
end

-- Builds the set of currently referenced unit GUIDs once per eviction sweep,
-- replacing up to O(N) calls to PlayerGUIDToUnitToken (each scanning 45 unit
-- tokens) with a single O(45) pass.
local RAID_TOKENS = {}
for i = 1, 40 do RAID_TOKENS[i] = "raid" .. i end
local PARTY_TOKENS = {}
for i = 1, 4 do PARTY_TOKENS[i] = "party" .. i end

---@param currentGuid string?
---@return table<string, boolean>
local function buildLiveGUIDSet(currentGuid)
    local live = {}
    if (currentGuid and not isSecretValue(currentGuid)) then
        live[currentGuid] = true
    end
    local g = safeUnitGUID("player")
    if (g) then live[g] = true end
    g = safeUnitGUID("target")
    if (g) then live[g] = true end
    g = safeUnitGUID("focus")
    if (g) then live[g] = true end
    g = safeUnitGUID("mouseover")
    if (g) then live[g] = true end
    local insFrame = rawget(_G, "InspectFrame") --[[@as table?]]
    if (insFrame and safeUnitExists(insFrame.unit)) then
        g = safeUnitGUID(insFrame.unit)
        if (g) then live[g] = true end
    end
    if (type(IsInGroup) == "function" and IsInGroup()) then
        local isRaid = (type(IsInRaid) == "function" and IsInRaid())
        local tokens = isRaid and RAID_TOKENS or PARTY_TOKENS
        local n = isRaid and 40 or 4
        for i = 1, n do
            g = safeUnitGUID(tokens[i])
            if (g) then live[g] = true end
        end
    end
    return live
end

-- Live entry count for lib.cache, maintained incrementally at every key
-- insertion/removal so the per-inspect ceiling check below is O(1) instead of
-- an O(N) pairs() walk over a cache that holds up to CACHE_MAX_ENTRIES (512)
-- records. The old code recounted the whole cache on every fresh INSPECT_READY.
--
-- Keyed by the cache TABLE, not a bare local: a harness that swaps in a fresh
-- lib.cache gets an O(N) recount exactly once (on its first mutation) instead
-- of inheriting a stale count, so eviction decisions stay identical to a live
-- pairs() count under both normal play and test table replacement.
local cacheEntryCounts = setmetatable({}, { __mode = "k" })
---@return integer
local function getCacheEntryCount()
    local n = cacheEntryCounts[lib.cache]
    if (type(n) ~= "number") then
        n = 0
        for _ in pairs(lib.cache) do n = n + 1 end
        cacheEntryCounts[lib.cache] = n
    end
    return n
end
---@param delta integer
local function addCacheEntryCount(delta)
    cacheEntryCounts[lib.cache] = getCacheEntryCount() + delta
end

-- Evicts non-live, non-retrying cache entries when over CACHE_MAX_ENTRIES.
-- Prefers entries older than CACHE_EVICT_AGE (10 minutes); if a crowded city
-- pushed the cache above CACHE_MAX_ENTRIES before 10 minutes elapsed, evicts
-- oldest completed/non-live entries down to the cap so scans never grow
-- unbounded or stall every frame.
---@param currentGuid string?
---@param now number
local function evictCacheEntries(currentGuid, now)
    local count = getCacheEntryCount()
    if (count <= CACHE_MAX_ENTRIES) then return end

    local live = buildLiveGUIDSet(currentGuid)
    local expired
    local candidates
    for guid, entry in pairs(lib.cache) do
        local retrying = (type(entry) == "table") and entry.incomplete and entry.retryPending
        if (not live[guid] and type(entry) == "table" and not retrying) then
            local stamp = entry.time or entry.lastAttempt or 0
            local rec = { guid = guid, time = stamp }
            if (stamp ~= 0 and (now - stamp) > CACHE_EVICT_AGE) then
                expired = expired or {}
                expired[#expired + 1] = rec
            elseif (entry.time or entry.incomplete == false or not entry.retryPending) then
                candidates = candidates or {}
                candidates[#candidates + 1] = rec
            end
        end
    end
    if (expired) then
        ---@param a { guid: string, time: number }
        ---@param b { guid: string, time: number }
        ---@return boolean
        table.sort(expired, function(a, b) return a.time < b.time end)
        for i = 1, #expired do
            if (count <= CACHE_MAX_ENTRIES) then break end
            lib.cache[expired[i].guid] = nil
            count = count - 1
            addCacheEntryCount(-1)
        end
    end
    if (count > CACHE_MAX_ENTRIES and candidates) then
        ---@param a { guid: string, time: number }
        ---@param b { guid: string, time: number }
        ---@return boolean
        table.sort(candidates, function(a, b) return a.time < b.time end)
        for i = 1, #candidates do
            if (count <= CACHE_MAX_ENTRIES) then break end
            lib.cache[candidates[i].guid] = nil
            count = count - 1
            addCacheEntryCount(-1)
        end
    end
end

local nextInspectTime = 0
local queueWakeupAt = 0
local inspectQueueTick
local isCloseEnoughToAsk
---@type fun(cached: LibForeverInspectorCacheEntry?): boolean
local isCacheFresh
---@type fun(guid: string?, unit: string?): boolean
local enqueueInspectUnit

-- Returns true while Blizzard's single inspect buffer is still being held briefly
-- for a pending incomplete-gear retry timer on lib.lastInspectGUID.
---@param now number
---@return boolean
local function isHoldingRetryBuffer(now)
    if (type(now) ~= "number" or now <= 0 or now >= inspectBufferHoldUntil) then
        return false
    end
    local lastGUID = lib.lastInspectGUID
    if (not lastGUID or isSecretValue(lastGUID)) then
        return false
    end
    local entry = lib.cache and lib.cache[lastGUID]
    return type(entry) == "table" and entry.retryPending == true
end

-- Coalesced one-shot wakeup for queued inspects waiting on INSPECT_DELAY or
-- INSPECT_PENDING_TIMEOUT, so hovers dispatch immediately when the gate opens
-- instead of waiting up to 0.5s for the periodic queueTicker.
---@param targetTime number
local function scheduleQueueWakeup(targetTime)
    if (not inspectQueueTick or type(targetTime) ~= "number") then return end
    local timer = _G.C_Timer
    if (type(timer) ~= "table" or type(timer.After) ~= "function") then return end
    local now = uptimeSeconds()
    if (now <= 0 or targetTime <= now) then return end
    if (queueWakeupAt > now and queueWakeupAt <= targetTime + 0.01) then return end
    queueWakeupAt = targetTime
    local delay = math.max(0.05, targetTime - now)
    local scheduledFor = targetTime
    timer.After(delay, function()
        -- Superseded by an earlier wakeup: this timer must not tick again.
        if (queueWakeupAt ~= scheduledFor) then return end
        if (queueWakeupAt <= uptimeSeconds() + 0.01) then
            queueWakeupAt = 0
        end
        inspectQueueTick()
    end)
end

-- Forward declarations: the INSPECT_READY handler below uses
-- noteInspectTimeout/isPendingUnitDead (defined further down), and the
-- cache retry closure inside cacheUnitData uses safeCacheUnitData
-- (assigned right after cacheUnitData). Without these, those references
-- resolve to nil globals at runtime.
---@type fun(guid: string?)
local noteInspectTimeout
---@type fun(): boolean
local isPendingUnitDead
---@type fun(unit: string?, guid: string?, isRetry: boolean?): boolean
local safeCacheUnitData

---@param unit string?
---@return boolean
local function isBackgroundScanUnit(unit)
    return type(unit) == "string" and unit:match("^nameplate%d+$") ~= nil
end

---@param unit string?
---@param guid string?
---@param isRetry boolean?
local function cacheUnitData(unit, guid, isRetry)
    if (type(unit) ~= "string" or isSecretValue(unit) or type(guid) ~= "string" or isSecretValue(guid)) then return end
    local now = uptimeSeconds()
    local data = lib.cache[guid] or {}
    data._itemMixins = nil
    data.stale = nil
    data.items = data.items or {}
    -- Age stamp for eviction, independent of .time: a record that never
    -- completed has no .time, and without this it could never be reclaimed.
    data.lastAttempt = now
    if (type(unit) == "string" and not isSecretValue(unit) and safeUnitExists(unit)) then
        local apiUnitName = _G.UnitName
        if (type(apiUnitName) == "function") then
            local okName, uName, uSecond = pcall(apiUnitName, unit)
            local unk = _G.UNKNOWNOBJECT or "Unknown"
            local useRegionalNames = false
            local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
            if (type(regFn) == "function") then
                local okReg, isReg = pcall(regFn)
                if (okReg and not isSecretValue(isReg) and isReg == true) then
                    useRegionalNames = true
                end
            end
            if (useRegionalNames) then
                -- WoW Forever (Camelot): UnitName returns (firstName, surname), NOT (name, realm).
                if (okName and not isSecretValue(uName)) then
                    if (type(uName) == "string" and uName ~= "" and uName ~= unk and uName ~= "Unknown") then
                        local consts = rawget(_G, "Constants") --[[@as table?]]
                        local sepTbl = type(consts) == "table" and
                        rawget(consts, "CharacterNameSeparatorConsts") --[[@as table?]]
                        local sep = (type(sepTbl) == "table" and type(sepTbl.CHARACTERNAME_SURNAME_SEPARATOR) == "string"
                                and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR ~= "") and
                            sepTbl.CHARACTERNAME_SURNAME_SEPARATOR or
                            " "
                        if (not isSecretValue(uSecond) and type(uSecond) == "string" and uSecond ~= ""
                                and not uName:find(sep, 1, true) and not uName:find("-", 1, true)) then
                            data.name = uName .. sep .. uSecond
                        else
                            data.name = uName
                        end
                    end
                end
            else
                if (okName and not isSecretValue(uName)) then
                    if (type(uName) == "string" and uName ~= "" and uName ~= unk and uName ~= "Unknown") then
                        data.name = uName
                    end
                end
                if (okName and not isSecretValue(uSecond)) then
                    if (type(uSecond) == "string" and uSecond ~= "") then
                        data.realm = uSecond
                    end
                end
            end
        end
        local apiUnitClass = _G.UnitClass
        if (type(apiUnitClass) == "function") then
            local okCls, _, classFile = pcall(apiUnitClass, unit)
            if (okCls and not isSecretValue(classFile)) then
                if (type(classFile) == "string" and classFile ~= "") then
                    data.class = classFile
                end
            end
        end
        local apiUnitLevel = _G.UnitLevel
        if (type(apiUnitLevel) == "function") then
            local okLvl, uLevel = pcall(apiUnitLevel, unit)
            if (okLvl and type(uLevel) == "number" and not isSecretValue(uLevel) and uLevel > 0) then
                data.level = uLevel
            end
        end
        local apiUnitFaction = _G.UnitFactionGroup
        if (type(apiUnitFaction) == "function") then
            local okFac, uFac = pcall(apiUnitFaction, unit)
            if (okFac and type(uFac) == "string" and not isSecretValue(uFac)
                    and (uFac == "Alliance" or uFac == "Horde")) then
                data.faction = uFac
            end
        end
        local apiGetGuildInfo = _G.GetGuildInfo
        if (type(apiGetGuildInfo) == "function") then
            local okGuild, gName = pcall(apiGetGuildInfo, unit)
            if (okGuild and type(gName) == "string" and not isSecretValue(gName)) then
                data.guild = gName
            end
        end
    end
    -- The GUID the client's single inspect trait config belongs to right now.
    -- GetForeverTalentData uses it to retry the talent read when the trait
    -- data was not yet loaded at INSPECT_READY, without ever reading a
    -- different unit's config.
    lib.lastInspectGUID = guid
    -- Every call supersedes any retry scheduled by an older call. A timer
    -- cannot be cancelled on every client, so the closure checks this and
    -- no-ops instead of resurrecting an incomplete read over newer data.
    data.retryGeneration = (data.retryGeneration or 0) + 1
    local retryGeneration = data.retryGeneration
    if (not isRetry) then
        -- A fresh inspection gets the whole retry schedule back, and a manual
        -- re-inspect is never blocked by the backoff a previous failure set.
        data.retryCount = nil
        data.retryPending = nil
        data.failedUntil = nil
    end

    -- 1-18 is deliberate, not an off-by-one. Slot 4 is the shirt and slot 19
    -- the tabard; both are unscored by the original GearScore formula, and
    -- gearscore.lua skips slot 4 explicitly for the same reason. Consumers
    -- (gearscore.lua, pawn.lua) mirror this range, so changing it here without
    -- changing them would silently double-count.
    --
    -- STAGED, not written in place. A slot whose icon is present but whose
    -- hyperlink has not arrived is UNKNOWN, not empty: committing that half
    -- read is how a gear swap used to be scored as a mix of the new item and
    -- the previous one. Only a fully resolved read replaces data.items; an
    -- incomplete read leaves the last complete snapshot untouched, so the
    -- tooltip keeps showing a consistent score while the retry runs.
    local staged = {}
    local anyMissingEquipped = false
    local getTexture = _G.GetInventoryItemTexture
    for slot = 1, 18 do
        local link = inventoryItemLink(unit, slot)
        if (link) then
            staged[slot] = link
        elseif (slot ~= 4 and type(getTexture) == "function") then
            -- Slot 4 is the shirt. It may legitimately have no item, and it is
            -- unscored, so an icon without a link must never hold completion
            -- hostage; when it does have an item and the link arrives, the
            -- normal branch above stages it.
            local okTex, tex = pcall(getTexture, unit, slot)
            if (okTex and type(tex) ~= "nil" and not isSecretValue(tex) and tex) then
                anyMissingEquipped = true
            end
        end
    end

    local retriesExhausted = (data.retryCount or 0) >= CACHE_RETRY_LIMIT
    -- Forever: an all-empty read is not a complete snapshot. The client can
    -- answer INSPECT_READY before any link (and any icon) is populated; without
    -- this, that empty table is committed with a fresh .time and both scorers
    -- read 0 from it for the whole cache window. Empty stays incomplete and
    -- follows the same retry ladder as a texture-without-link slot.
    if (isForever and not anyMissingEquipped) then
        local stagedCount = 0
        for slot in pairs(staged) do
            if (slot ~= 4) then
                stagedCount = stagedCount + 1
            end
        end
        if (stagedCount == 0) then
            anyMissingEquipped = true
        end
    end
    local committedComplete = false
    if (not anyMissingEquipped) then
        committedComplete = true
        data.items = staged
        data._itemsRev = (data._itemsRev or 0) + 1
        data.time = now
        local ep = epochSeconds()
        if (ep) then
            data.savedAt = ep
        end
        data.incomplete = nil
        data.retryCount = nil
        data.retryPending = nil
        data.failedCount = nil
        data.failedUntil = nil
        if (lib.lastInspectGUID and safeEquals(lib.lastInspectGUID, guid)) then
            inspectBufferHoldUntil = 0
        end
    elseif (retriesExhausted) then
        -- The client never produced the last link. Give up on THIS read, never
        -- commit it, and -- the part that matters -- do NOT stamp .time. A
        -- failed read is not a fresh read: stamping it made a FIRST inspect
        -- look complete-and-fresh for the whole 300 s window with no items, so
        -- that player showed no GearScore and was never re-inspected for five
        -- minutes. Keeping the last complete stamp (or none at all) means the
        -- record stays honestly incomplete, and the short GetTime backoff
        -- below (0.5s -> 1.0s -> 2.0s) is what stops it from re-asking on every render.
        data.incomplete = true
        data.retryCount = nil
        data.retryPending = false
        if (lib.lastInspectGUID and safeEquals(lib.lastInspectGUID, guid)) then
            inspectBufferHoldUntil = 0
        end
        local failStep = math.min((data.failedCount or 0) + 1, #CACHE_FAILED_BACKOFFS)
        data.failedCount = failStep
        local backoff = CACHE_FAILED_BACKOFFS[failStep] or CACHE_FAILED_BACKOFFS[#CACHE_FAILED_BACKOFFS]
        data.failedUntil = (now > 0) and (now + backoff) or nil
    else
        data.incomplete = true
        data.retryCount = (data.retryCount or 0) + 1
        data.retryPending = true
        -- Overlap client item-data warming for already-resolved slots with the
        -- short inspect retry timer via the shared 2.0s per-item throttle.
        local reqItem = rawget(_G, "TacoTip_RequestItemDataThrottled") --[[@as function?]]
        if (type(reqItem) == "function") then
            local cItem = rawget(_G, "C_Item") --[[@as table?]]
            local isCachedByID = type(cItem) == "table" and rawget(cItem, "IsItemDataCachedByID") --[[@as function?]]
            for slot = 1, 18 do
                if (slot ~= 4) then
                    local link = staged[slot]
                    if (type(link) == "string") then
                        local itemID = tonumber(string.match(link, "item:(%d+)"))
                        if (itemID) then
                            local alreadyCached = false
                            if (isCachedByID) then
                                local okCached, cached = pcall(isCachedByID, itemID)
                                alreadyCached = (okCached and not isSecretValue(cached) and cached == true)
                            end
                            if (not alreadyCached) then
                                reqItem(itemID)
                            end
                        end
                    end
                end
            end
        end
        if (type(_G.C_Timer) == "table" and type(_G.C_Timer.After) == "function") then
            local delay = CACHE_RETRY_DELAYS[data.retryCount] or CACHE_RETRY_DELAYS[CACHE_RETRY_LIMIT]
            if (now > 0
                    and (data.retryCount == 1 or (data.retryCount == 2 and (unit == "mouseover" or unit == "target")))) then
                local holdUntil = now + math.min(delay + 0.05, 0.35)
                if (holdUntil > inspectBufferHoldUntil) then
                    inspectBufferHoldUntil = holdUntil
                end
            end
            _G.C_Timer.After(delay, function()
                if (data.retryGeneration ~= retryGeneration) then return end
                ---@type string?
                local targetUnit = unit
                if (not safeUnitExists(targetUnit)
                        or not safeEquals(safeUnitGUID(targetUnit), guid)) then
                    if (lib.PlayerGUIDToUnitToken) then
                        targetUnit = lib:PlayerGUIDToUnitToken(guid)
                    end
                end
                -- Another inspect has overwritten Blizzard's single inspect buffer:
                -- do not read another player's inventory or overwrite lastInspectGUID.
                -- Instead of silently abandoning a valid player in dense hubs,
                -- re-enqueue the displaced GUID cleanly while leaving retryPending
                -- false so IsCacheFresh reflects that this entry needs a fresh read.
                if (lib.lastInspectGUID and not safeEquals(lib.lastInspectGUID, guid)) then
                    data.retryPending = false
                    data.retryCount = nil
                    if (targetUnit and safeUnitExists(targetUnit)
                            and not isCacheFresh(lib.cache and lib.cache[guid])
                            and isCloseEnoughToAsk(targetUnit)
                            and lib:CanInspect(targetUnit)) then
                        enqueueInspectUnit(guid, targetUnit)
                        if (lib.inspectStats) then
                            lib.inspectStats.retryDisplacedRequeued = (lib.inspectStats.retryDisplacedRequeued or 0) + 1
                        end
                        if (inspectQueueTick) then
                            if (uptimeSeconds() >= nextInspectTime) then
                                inspectQueueTick()
                            else
                                scheduleQueueWakeup(nextInspectTime)
                            end
                        end
                    end
                    return
                end
                data.retryPending = false
                if (lib.lastInspectGUID and safeEquals(lib.lastInspectGUID, guid)) then
                    inspectBufferHoldUntil = 0
                end
                if (safeUnitExists(targetUnit)) then
                    safeCacheUnitData(targetUnit, guid, true)
                end
            end)
        else
            -- No timers on this client: never leave the entry looking "fresh
            -- because a retry is pending". The next render may ask again.
            data.retryPending = false
        end
    end

    -- Modern specialization API (Retail & Forever)
    -- pcall'd: Retail documents GetInspectSpecialization as
    -- SecretWhenUnitIdentityRestricted, and this runs straight from the
    -- INSPECT_READY handler. An uncaught throw here would abort cacheUnitData
    -- before it fires the INVENTORY_READY / TALENTS_READY callbacks below, so
    -- the tooltip's spec and achievement lines would silently never populate.
    local skipRetryTalentRead = (isRetry and not committedComplete and (data.talentPoints ~= nil or data.specID ~= nil))
    if (not skipRetryTalentRead) then
        if (C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization) then
            local modern = getModernSpecData(unit, 1)
            if (modern) then
                data.specID = modern.specID
                data.specName = modern.specName
                data.specIcon = modern.specIcon
                data.specIndex = modern.specIndex
                if (isForever or isRetail) then
                    data.talentPoints = {
                        [1] = {
                            modern.points[1] or 0,
                            modern.points[2] or 0,
                            modern.points[3] or 0,
                        },
                    }
                    data.specIndexByGroup = { [1] = modern.specIndex }
                else
                    data.talentPoints = buildGroupTalentPoints(true, unit)
                    data.specIndexByGroup = buildSpecIndexByGroup(unit)
                end
                data.activeGroup = GetActiveSpecGroupFor(true)
            end
        elseif (getNumTalentTabs() or _G.GetNumTalents) then
            -- Classic Era, SoD, TBC Anniversary, WotLK talent tabs
            data.talentPoints = buildGroupTalentPoints(true, unit)
            data.specIndexByGroup = buildSpecIndexByGroup(unit)
            data.activeGroup = GetActiveSpecGroupFor(true)
        end

        -- Achievements (Retail in practice). GetComparisonAchievementPoints is
        -- a bare engine global the Mainline achievement UI uses; it is NOT
        -- documented in the generated docs on any branch. On WoW Forever
        -- (Camelot) the achievement frame is replaced by Legacy Challenges
        -- (Blizzard_AchievementUI/Camelot) and points come from
        -- C_Traits.GetTraitCurrencyForAchievement, so this global is nil there
        -- and data.achievements simply stays unset -- every read here is
        -- nil-guarded, and the tooltip row is Retail-gated in main.lua. Classic
        -- Era / Anniversary have no achievement system at all. Do not "fix"
        -- Forever by assuming Retail behaviour: it is a different system.
        if (GetComparisonAchievementPoints and guid and lib.lastInspectGUID
            and safeEquals(lib.lastInspectGUID, guid)) then
            ---@type boolean, number?
            local ok, pts = pcall(GetComparisonAchievementPoints)
            if (ok and not isSecretValue(pts) and type(pts) == "number" and pts > 0) then
                data.achievements = pts
            end
        end
    end

    -- Forever / Camelot: read the trait totals while the inspect config still
    -- belongs to the GUID that fired this INSPECT_READY. The readout is tied
    -- to the cache record, so a later hover on a different unit can never
    -- inherit it. The player's own tooltip builds both groups live instead.
    -- Fresh inspection: rebuild. Item-data retries keep the record already
    -- produced by this inspection, so the inactive-group probe does not run
    -- once per retry step.
    if (isForever and not safeEquals(guid, safeUnitGUID("player"))
            and ((not isRetry) or not data.foreverTalents)) then
        data.foreverTalents = buildInspectForeverTalents(unit)
    end

    if (not isSecretValue(guid)) then
        -- Only a genuinely new key grows the cache; overwriting an existing
        -- record (including every retry) must not inflate the count.
        if (lib.cache[guid] == nil) then addCacheEntryCount(1) end
        lib.cache[guid] = data
        if (not isRetry) then
            evictCacheEntries(guid, now)
        end
    end
    -- `ready` counts committed complete snapshots only: incomplete
    -- retries also reach here and fire the callbacks (consumers guard
    -- .incomplete themselves), but they are not completed inspects.
    if (committedComplete and lib.inspectStats) then
        lib.inspectStats.ready = (lib.inspectStats.ready or 0) + 1
    end
    lib.callbacks:Fire("INVENTORY_READY", guid, true, unit)
    if (not skipRetryTalentRead) then
        lib.callbacks:Fire("TALENTS_READY", guid, unit)
    end
end

-- Every cacheUnitData call site goes through here: a raise in the cache
-- step must never strand the pending slot or escape into a frame handler
-- or Blizzard hook. The failure is counted and its message kept.
---@param unit string?
---@param guid string?
---@param isRetry boolean?
---@return boolean
safeCacheUnitData = function(unit, guid, isRetry)
    local ok, err = pcall(cacheUnitData, unit, guid, isRetry)
    if (not ok) then
        if (lib.inspectStats) then
            lib.inspectStats.inspectReadyErrors = (lib.inspectStats.inspectReadyErrors or 0) + 1
            lib.inspectStats.lastInspectReadyError = tostring(err)
        end
        return false
    end
    return true
end

inspectPendingSince = 0
inspectPendingGUID = nil

local INSPECT_DELAY = (isRetail or isForever) and 0.4 or 1.0
local BACKGROUND_INSPECT_DELAY = (isRetail or isForever) and 1.2 or 1.8
local HOVER_GRACE_WINDOW = (isRetail or isForever) and 0.8 or 1.0
local nextBackgroundInspectTime = 0
local lastInteractiveInspectTime = 0

-- How long a request may stay outstanding before the watchdog gives up on it.
-- Declared above OnEvent so lifecycle recovery (PLAYER_REGEN_ENABLED) shares
-- the same single timeout constant without a separate magic threshold.
local INSPECT_PENDING_TIMEOUT = (isRetail or isForever) and 1.2 or 3.0
local scanNearbyContinuePending = false

local ensureBlizzardInspectHooks

-- The unit of the last inspect request that has not yet been answered, with the
-- distance it was measured at. Declared here, beside isCloseEnoughToAsk, for the
-- same reason: the OnEvent handler and the reject recorder below both clear it,
-- and both sit above the probe-guard section that owns the rest of its state.
-- A refusal arriving asynchronously (a server answer to _G.NotifyInspect rather
-- than a synchronous answer to a query) is attributed through this; the probe
-- guard clears it the moment INSPECT_READY lands, a refusal is recorded, or the
-- watchdog gives up.
local pendingRefusal

-- errGuard holds ALL of the inspect-error suppressor and manual-inspect guard
-- state in one table instead of nine file-scope locals (declared before the
-- frame OnEvent and DoInspect callbacks so they close over the local table
-- rather than an uninitialized global).
local errGuard = {
    probeDepth = 0,
    probeUnit = nil,
    guardUnit = nil,
    guardUntil = 0,
    swallowedVoiceID = nil,
    swallowedSoundKitID = nil,
    familyUnsupported = false,
    WINDOW = 0.5,
    RANGE_ERROR_NAME = "ERR_OUT_OF_RANGE",
    SUPPRESSIBLE_NAMES = {
        ERR_UNIT_NOT_FOUND = true,
        ERR_INVALID_INSPECT_TARGET = true,
        ERR_OUT_OF_RANGE = true,
    },
}

-- UnitExists, UnitIsPlayer, UnitIsUnit and C_Timer.After are all declared with
-- no parameters by the workspace stub, so each of the calls below is reported
-- as a redundant-parameter warning even though the arguments are required by
-- every supported client. Suppressed for this handler as a block rather than
-- one disable-next-line per statement: this handler is one dense chain of those
-- calls (several of them on continuation lines, where a per-line annotation
-- cannot reach), and the arity of an engine API is not something this file can
-- get wrong. Everything outside the handler is still checked normally.
---@param _ Frame
---@param event string
---@param ... any
frame:SetScript("OnEvent", function(_, event, ...)
    if (event == "INSPECT_READY") then
        local guid = ...
        if (isSecretValue(guid)) then guid = nil end
        if (not guid and safeUnitExists(inspectPendingUnit)) then
            guid = safeUnitGUID(inspectPendingUnit)
        end
        if (guid and not isSecretValue(guid) and lib.inspectTimedOut) then
            lib.inspectTimedOut[guid] = nil
        end
        -- Blizzard's single inspect buffer now belongs to this GUID (even if
        -- we cannot resolve a live unit token for it).
        lib.lastInspectGUID = (type(guid) == "string" and not isSecretValue(guid) and guid ~= "") and guid or nil
        local unit = inspectPendingUnit
        -- OUTER boundary. On an active encounter the INSPECT_READY payload and the
        -- tokens this handler resolves are themselves secret (SecretWhenUnitIdentity
        -- Restricted), and every query below is SecretArguments="AllowedWhenUntainted".
        -- A secret pending token must not reach UnitExists at all: drop it and let
        -- the InspectFrame / target / mouseover candidates answer instead. Each of
        -- those goes through safeUnitExists, so a secret candidate answers false
        -- rather than raising.
        if (isSecretValue(unit)) then unit = nil end
        if (not safeUnitExists(unit) or not safeEquals(safeUnitGUID(unit), guid)) then
            local insFrame = rawget(_G, "InspectFrame") --[[@as table?]]
            if (insFrame and safeUnitExists(insFrame.unit) and safeEquals(safeUnitGUID(insFrame.unit), guid)) then
                unit = insFrame.unit --[[@as string?]]
            elseif (safeUnitExists("mouseover") and safeEquals(safeUnitGUID("mouseover"), guid)) then
                unit = "mouseover"
            elseif (safeUnitExists("target") and safeEquals(safeUnitGUID("target"), guid)) then
                unit = "target"
            elseif (guid and lib.PlayerGUIDToUnitToken) then
                unit = lib:PlayerGUIDToUnitToken(guid) --[[@as string?]]
            else
                unit = nil
            end
        end
        if (unit and guid and not isSecretValue(guid)) then
            safeCacheUnitData(unit, guid)
        end
        -- Release the pending slot only when THIS event is its answer.
        --
        -- The slot used to be cleared unconditionally, so a late answer to an
        -- earlier request dropped a request that was still in flight: the second
        -- unit's own INSPECT_READY then found no pending unit, could not resolve
        -- it (a queued or nameplate unit is neither target nor mouseover), and its
        -- data was discarded and requested again later. Released when the answer
        -- is for the pending unit, when that unit is gone (nothing left to wait
        -- for), or when the event carries no GUID at all to compare.
        local pendingGUID = inspectPendingGUID or (inspectPendingUnit and safeUnitGUID(inspectPendingUnit)) or nil
        if (inspectPendingUnit and (pendingGUID == nil or guid == nil or safeEquals(pendingGUID, guid))) then
            inspectPendingUnit = nil
            inspectPendingGUID = nil
            inspectPendingSince = 0
            if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
        end
        -- Same rule for the guard's attribution: cleared for its own answer, for a
        -- unit that is gone, or for a GUID-less event -- never for someone else's.
        if (pendingRefusal ~= nil) then
            local refusalGUID = safeUnitGUID(pendingRefusal.unit)
            if (refusalGUID == nil or guid == nil or safeEquals(refusalGUID, guid)) then
                pendingRefusal = nil
            end
        end

        local now = type(GetTime) == "function" and GetTime() or 0
        if (inspectQueueTick) then
            if (now >= nextInspectTime) then
                inspectQueueTick()
            else
                scheduleQueueWakeup(nextInspectTime)
            end
        end
    elseif (event == "PLAYER_TARGET_CHANGED") then
        if (safeUnitExists("target") and safeUnitIsPlayer("target")
                and (not safeUnitIsUnit("target", "player"))
                and isCloseEnoughToAsk("target")) then
            lib:DoInspect("target")
        end
    elseif (event == "PLAYER_FOCUS_CHANGED") then
        if (safeUnitExists("focus") and safeUnitIsPlayer("focus")
                and (not safeUnitIsUnit("focus", "player"))
                and isCloseEnoughToAsk("focus")) then
            lib:DoInspect("focus")
        end
    elseif (event == "UPDATE_MOUSEOVER_UNIT") then
        if (safeUnitExists("mouseover") and safeUnitIsPlayer("mouseover")
                and (not safeUnitIsUnit("mouseover", "player"))
                and isCloseEnoughToAsk("mouseover")) then
            lib:DoInspect("mouseover")
        end
    elseif (event == "PLAYER_REGEN_ENABLED") then
        local now = type(GetTime) == "function" and GetTime() or 0
        if (inspectPendingUnit and inspectPendingSince > 0 and (now - inspectPendingSince) > INSPECT_PENDING_TIMEOUT) then
            -- Same accounting as the tick watchdog: an expired pending is
            -- a timeout (counted, backed off) unless the unit is simply
            -- gone. Without this the diagnostics tally undercounts and
            -- the tick below re-requests the timed-out GUID at once.
            local timedOutGUID = inspectPendingGUID
            local deadPending = isPendingUnitDead()
            inspectPendingUnit = nil
            inspectPendingGUID = nil
            inspectPendingSince = 0
            pendingRefusal = nil
            if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
            if (not deadPending) then
                if (timedOutGUID) then
                    noteInspectTimeout(timedOutGUID)
                end
                if (lib.inspectStats) then
                    lib.inspectStats.timeouts = (lib.inspectStats.timeouts or 0) + 1
                end
            end
        end
        if (inspectQueueTick) then
            if (now >= nextInspectTime) then
                inspectQueueTick()
            else
                scheduleQueueWakeup(nextInspectTime)
            end
        end
    elseif (event == "PLAYER_ENTERING_WORLD") then
        if (type(queue) == "table") then
            for i = #queue, 1, -1 do
                queue[i] = nil
            end
        end
        inspectPendingUnit = nil
        inspectPendingGUID = nil
        inspectPendingSince = 0
        inspectBufferHoldUntil = 0
        pendingRefusal = nil
        if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
        nextInspectTime = 0
        nextBackgroundInspectTime = 0
        lastInteractiveInspectTime = 0
        queueWakeupAt = 0
        scanNearbyContinuePending = false
        lib._scanPlateCursor = 1
        if (type(lib.inspectOutOfRange) == "table") then
            for k in pairs(lib.inspectOutOfRange) do
                lib.inspectOutOfRange[k] = nil
            end
        end
        if (type(lib.inspectTimedOut) == "table") then
            for k in pairs(lib.inspectTimedOut) do
                lib.inspectTimedOut[k] = nil
            end
        end
        if (type(lib.inspectRejected) == "table") then
            for k in pairs(lib.inspectRejected) do
                lib.inspectRejected[k] = nil
            end
        end
        if (inspectQueueTick) then
            inspectQueueTick()
        end
        -- Start the first proximity sweep immediately instead of waiting up
        -- to lib.scanInterval (2s) for the scanTicker. scanNearby applies its
        -- own combat / InspectFrame / hover-grace / queue guards.
        if (type(lib.ScanNearby) == "function") then
            lib.ScanNearby()
        end
    elseif (event == "GROUP_ROSTER_UPDATE") then
        if (inspectQueueTick) then
            inspectQueueTick()
        end
    elseif (event == "ADDON_LOADED") then
        local addonName = ...
        if (addonName == "Blizzard_InspectUI" and ensureBlizzardInspectHooks) then
            ensureBlizzardInspectHooks()
        end
    elseif (event == "UNIT_INVENTORY_CHANGED") then
        local unit = ... --[[@as string?]]
        if (safeUnitExists(unit) and safeUnitIsPlayer(unit)
                and (not safeUnitIsUnit(unit, "player"))) then
            local guid = safeUnitGUID(unit)
            if (guid and not isSecretValue(guid) and lib.cache[guid]) then
                -- Mark stale instead of zeroing .time: GetLastCacheTime()==0
                -- means "no data" and hides GearScore/iLvl, so zeroing made
                -- them vanish until (and unless) the re-inspect succeeded.
                --
                -- The flag is set even OUT OF RANGE. The old outer distance
                -- gate meant a raid member swapping gear at 30yd was never
                -- marked, so the stale score was served as fresh for the rest
                -- of the window. Only the immediate re-inspect is gated; out of
                -- range, the flag waits for the next in-range hover or tick.
                lib.cache[guid].stale = true
                if (isCloseEnoughToAsk(unit)) then
                    lib:DoInspect(unit)
                end
            end
        end
    end
end)
frame:RegisterEvent("INSPECT_READY")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("PLAYER_FOCUS_CHANGED")
frame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("UNIT_INVENTORY_CHANGED")
frame:RegisterEvent("ADDON_LOADED")

local CACHE_REFRESH_DELAY = 300

-- Piggyback Blizzard's own InspectFrame_Show / InspectUnit manual inspects so
-- manual /inspect or portrait right-clicks clear stale failure parks and feed
-- lib.cache via INSPECT_READY (or directly when Blizzard's single buffer already
-- holds that player's links) without issuing duplicate NotifyInspect requests.
local hookedInspectFrameShow = false
local hookedInspectUnit = false
local lastBlizzInspectTriggerGUID = nil
local lastBlizzInspectTriggerAt = 0

---@param unit string?
local function onBlizzardInspectTrigger(unit)
    local insFrame = rawget(_G, "InspectFrame") --[[@as table?]]
    local targetUnit = unit
    if (not targetUnit and type(insFrame) == "table") then
        targetUnit = insFrame.unit --[[@as string?]]
    end
    if (not safeUnitExists(targetUnit) or not safeUnitIsPlayer(targetUnit)
            or safeUnitIsUnit(targetUnit, "player")) then
        return
    end
    local guid = safeUnitGUID(targetUnit)
    if (not guid or isSecretValue(guid)) then
        return
    end
    local now = uptimeSeconds()
    if (type(insFrame) == "table") then
        local shown = ((type(insFrame.IsShown) == "function") and insFrame:IsShown() or false) == true
        local unitMatch = safeEquals(insFrame.unit, targetUnit)
        if (not shown and not unitMatch) then
            return
        end
    end
    if (lastBlizzInspectTriggerGUID and safeEquals(lastBlizzInspectTriggerGUID, guid)
            and now > 0 and (now - lastBlizzInspectTriggerAt) >= 0 and (now - lastBlizzInspectTriggerAt) < 0.15) then
        return
    end
    lastBlizzInspectTriggerGUID = guid
    lastBlizzInspectTriggerAt = now

    if (lib.inspectRejected) then lib.inspectRejected[guid] = nil end
    if (lib.inspectOutOfRange) then lib.inspectOutOfRange[guid] = nil end
    if (lib.inspectTimedOut) then lib.inspectTimedOut[guid] = nil end
    local cached = lib.cache and lib.cache[guid]
    if (type(cached) == "table") then
        cached.failedUntil = nil
        cached.failedCount = nil
    end
    if (now > 0) then
        local throttleEnd = now + INSPECT_DELAY
        if (throttleEnd > nextInspectTime) then
            nextInspectTime = throttleEnd
        end
    end
    if (isCacheFresh and isCacheFresh(cached)) then
        return
    end
    if (safeEquals(lib.lastInspectGUID, guid)) then
        for slot = 1, 18 do
            if (inventoryItemLink(targetUnit, slot)) then
                -- Do not arm inspectPendingUnit when reusing Blizzard's existing
                -- inspect buffer synchronously; leaving it armed stalls queue ticks
                -- until INSPECT_PENDING_TIMEOUT even though INSPECT_READY is not coming.
                inspectPendingUnit = nil
                inspectPendingGUID = nil
                inspectPendingSince = 0
                pendingRefusal = nil
                if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
                safeCacheUnitData(targetUnit, guid)
                return
            end
        end
    end
    inspectPendingUnit = targetUnit
    inspectPendingGUID = guid
    inspectPendingSince = now
    if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = true end
end

ensureBlizzardInspectHooks = function()
    if (type(_G.hooksecurefunc) ~= "function") then return end
    if (not hookedInspectFrameShow and type(_G.InspectFrame_Show) == "function") then
        hookedInspectFrameShow = true
        _G.hooksecurefunc("InspectFrame_Show", onBlizzardInspectTrigger)
    end
    if (not hookedInspectUnit and type(_G.InspectUnit) == "function") then
        hookedInspectUnit = true
        _G.hooksecurefunc("InspectUnit", onBlizzardInspectTrigger)
    end
    if (type(errGuard) == "table" and not errGuard.hookedClearInspectPlayer
            and type(_G.ClearInspectPlayer) == "function") then
        errGuard.hookedClearInspectPlayer = true
        _G.hooksecurefunc("ClearInspectPlayer", function()
            lib.lastInspectGUID = nil
            inspectBufferHoldUntil = 0
        end)
    end
end

ensureBlizzardInspectHooks()

-- Fresh = has a COMPLETE snapshot, has not been flagged stale by
-- UNIT_INVENTORY_CHANGED, is younger than the refresh window, and is not in the
-- middle of an asynchronous retry.
--
-- While a retry is pending the entry is owned by that retry, so it counts as
-- fresh for request-making: asking again would only duplicate the inspect. The
-- last complete snapshot is still served to readers via GetLastCacheTime; a
-- partial read is never committed, so "fresh" never means "mixed data".
--
-- An incomplete entry with NO retry pending (the retry could not resolve the
-- unit, or the client has no timers) is NOT fresh: it must be re-asked. That is
-- the fix for the old record that kept its previous timestamp, cleared .stale,
-- and was then served as fresh for the rest of the 300s window.
isCacheFresh = function(cached)
    if (not cached) then return false end
    -- A read that exhausted its retries parks the entry for a short window, so a
    -- player this client will not describe is not re-requested on every hover.
    -- Same timebase as every other window here: GetTime, monotonic, seconds.
    local failedUntil = tonumber(cached.failedUntil)
    if (failedUntil and failedUntil > 0 and uptimeSeconds() < failedUntil) then
        return true
    end
    if (not cached.time) then
        return ((cached.incomplete and cached.retryPending) and true or false) --[[@as boolean]]
    end
    return ((not cached.stale
        and (not cached.incomplete or cached.retryPending)
        and (uptimeSeconds() - cached.time < CACHE_REFRESH_DELAY)) and true or false) --[[@as boolean]]
end

-- Public freshness queries for callers outside this file. IsCacheFresh answers
-- "may I skip an inspect?"; IsCacheStale is only true for a unit we have a
-- record for (a never-inspected unit is unknown, not stale).
-- Public LibStub API consumed by companion/external addons.
---@param unitorguid string?
---@return boolean
function lib:IsCacheFresh(unitorguid)
    local guid = getPlayerGUID(unitorguid)
    if (not guid or isSecretValue(guid)) then return false end
    if (safeEquals(guid, safeUnitGUID("player"))) then return true end
    return isCacheFresh(lib.cache[guid]) and true or false
end

-- Public LibStub API consumed by companion/external addons.
---@param unitorguid string?
---@return boolean
function lib:IsCacheStale(unitorguid)
    local guid = getPlayerGUID(unitorguid)
    if (not guid or isSecretValue(guid) or safeEquals(guid, safeUnitGUID("player"))) then return false end
    local cached = lib.cache[guid]
    if (not cached) then return false end
    return (not isCacheFresh(cached))
end

-- Forward declarations. Two reasons, both load-order, both fatal if wrong:
--   * the reject helpers: lib:CanInspect is defined ABOVE them and calls them,
--     so a reference to a local that has not been declared yet compiles as a
--     (nil) global lookup and raises on the first call;
--   * the probes: everything above the probe-guard section calls
--     probeCanInspect / probeInteractDistance / requestNotifyInspect, and that
--     section lives further down with the guard state it needs. A local is in
--     scope from its declaration onward, which is why these are declared here
--     and ASSIGNED there (the same shape as `local requestInspect` further down).
local isInspectCoolingDown, exceedsLearnedRange, noteInspectRejected
local probeCanInspect, probeInteractDistance, requestNotifyInspect

---@return boolean
local function isBlizzardInspectActive()
    local insFrame = rawget(_G, "InspectFrame") --[[@as table?]]
    if (type(insFrame) == "table" and type(insFrame.IsShown) == "function") then
        local okI, shownI = pcall(insFrame.IsShown, insFrame)
        if (okI and not isSecretValue(shownI) and shownI == true) then
            return true
        end
    end
    local psFrame = rawget(_G, "PlayerSpellsFrame") --[[@as table?]]
    if (type(psFrame) == "table" and type(psFrame.IsShown) == "function"
            and type(psFrame.IsInspecting) == "function") then
        local okP, shownP = pcall(psFrame.IsShown, psFrame)
        if (okP and not isSecretValue(shownP) and shownP == true) then
            local okInsp, isInsp = pcall(psFrame.IsInspecting, psFrame)
            if (okInsp and not isSecretValue(isInsp) and isInsp == true) then
                return true
            end
        end
    end
    return false
end

---@param unit string?
---@return boolean
function lib:CanInspect(unit)
    -- OUTER boundary for the whole inspect queue, and the most important single
    -- guard in this file.
    --
    -- UnitExists / UnitIsConnected / UnitIsDeadOrGhost / UnitIsPlayer all declare
    -- SecretArguments = "AllowedWhenUntainted" (UnitDocumentation.lua), so handing
    -- any of them a SECRET unit token from add-on code raises
    --   bad argument #1 to 'UnitExists' ... Secret values are only allowed during
    --   untainted execution for this argument.
    -- In an instance encounter a tooltip's own unit token is secret, and this
    -- method is reached straight from the tooltip render path, so the token has to
    -- be rejected HERE -- before the cooldown/range probes below, which also take
    -- the token -- not at each individual call site.
    --
    -- A secret or unresolvable token answers false: the library then declines to
    -- inspect, which is the correct behaviour when the client will not let us read
    -- the unit at all. pcall cannot help here even where the call would succeed
    -- silently: a refused protected call is not a Lua error the caller can catch.
    if (isSecretValue(unit) or type(unit) ~= "string" or unit == "") then return false end
    -- Both rejection guards live here rather than only at the call sites, so a
    -- newly added caller cannot reintroduce the request spam by forgetting
    -- them. requestInspect re-checks both because DoInspect passes through the
    -- queue path, which does not always come back through here.
    if (isInspectCoolingDown(unit)) then return false end
    if (exceedsLearnedRange(unit)) then return false end
    if (type(InCombatLockdown) == "function" and InCombatLockdown()) then return false end
    if (not safeUnitExists(unit)) then return false end
    if (not safeUnitIsConnected(unit)) then return false end
    if (safeUnitIsDeadOrGhost(unit)) then return false end
    if (not safeUnitIsPlayer(unit)) then return false end
    if (safeUnitIsUnit(unit, "player")) then return false end
    if (isBlizzardInspectActive()) then return false end
    -- ORDER MATTERS HERE, and it is the whole reason this branch was rewritten.
    --
    -- The distance signal is read FIRST and the `CanInspect` query only if it
    -- passes. On the classic family a refused `CanInspect(unit)` is not silent:
    -- the client answers by displaying the engine error ("Out of range" /
    -- "You can't inspect that unit") and playing the spoken error. Asking it
    -- about a unit a cheaper check has already rejected therefore puts up a
    -- message with no possible upside -- which is what the old order did:
    -- `CanInspect` ran first and a player 30yd away produced the popup before the
    -- distance check below was ever consulted. Every gate added around
    -- `NotifyInspect` in earlier releases failed for exactly that reason: the
    -- message was produced by the query those gates ran first.
    --
    -- Both signals now go through the probe guard (assigned below), which
    -- swallows whatever our own call caused and records the refusal, so a client
    -- whose real limit is tighter than any of these signals is measured rather
    -- than guessed at.
    local hasCanInspect = type(_G.CanInspect) == "function"
    local hasCheckDist = type(_G.CheckInteractDistance) == "function"
    local distAllowed

    if (isRetail or isForever) then
        -- Mainline-family: either signal is enough, AND IN THIS ORDER. This is
        -- the behaviour that made Retail/Forever hover inspection start working
        -- and it is deliberately left exactly as it was: the query first, the
        -- distance check only when the query said no -- the same short-circuit
        -- the old inline `not CanInspect(unit) and not CheckInteractDistance(...)`
        -- had -- so this branch makes the same calls in the same order on the
        -- same inputs as before. The only deviation is the probe's pcall: a
        -- raise now reads as "no answer" (and falls through to the other signal)
        -- instead of aborting the handler it ran inside.
        if (hasCanInspect and hasCheckDist) then
            local canOk, canResult = probeCanInspect(unit)
            if (not canOk or not canResult) then
                if (not probeInteractDistance(unit)) then
                    return false
                end
            end
        elseif (hasCanInspect) then
            local canOk, canResult = probeCanInspect(unit)
            if (not canOk or not canResult) then
                return false
            end
        elseif (hasCheckDist) then
            if (not probeInteractDistance(unit)) then
                return false
            end
        end
        return true
    end

    -- ---------------------------------------------------------------------
    -- CLASSIC ERA (WOW_PROJECT_CLASSIC = 2, mirror branch `classic_era`) --
    -- the one client this release changes.
    --
    -- The distance signal is consulted FIRST, and the query only if it passes.
    -- The mirror cannot say which call puts the UI error up, but it does show two
    -- things that settle the order: Blizzard's own inspect procedure is
    -- `CanInspect(unit, true)` then `NotifyInspect(unit)` with no range check
    -- (InspectFrame_Show on every branch), and `CheckInteractDistance` is used
    -- only by unit-popup buttons that declare a distance. Asking the query about
    -- a unit a cheaper check has already rejected therefore buys nothing and
    -- risks a message, which is what the previous order did. This restores the
    -- order the pre-port library used on this family
    -- (OLD/Libs/LibClassicInspector/LibClassicInspector.lua:3422-3423).
    --
    -- CanInspect is documented with a single argument on every branch; whether it
    -- carries range is NOT IN MIRROR. The distance signal used here is
    -- CheckInteractDistance(unit, 1) -- whose index semantics are also not in the
    -- mirror, see the constant above -- kept because it is conservative on this
    -- client. Where this client's real limit is tighter than either signal
    -- claims, the probe guard measures it from the refusal.
    --
    -- There is deliberately NO hysteresis here. An earlier version let a
    -- recently-inspected unit through a failed distance check, which
    -- re-introduced the very bug this branch exists to prevent: the unit walks
    -- out of range and the grace lets it through anyway. Boundary flicker now
    -- costs a skipped inspect, not a message.
    if (isClassic or isTBC) then
        if (hasCheckDist) then
            distAllowed = probeInteractDistance(unit)
            if (not distAllowed) then
                return false
            end
        end
        if (hasCanInspect) then
            local canOk, canResult = probeCanInspect(unit)
            if (not canOk or not canResult) then
                return false
            end
        end
        return true
    end

    -- ---------------------------------------------------------------------
    -- TBC ANNIVERSARY (WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5, branch
    -- `classic_anniversary`) and WOTLK TITANFORGE (WOW_PROJECT_WRATH_CLASSIC =
    -- 11, branch `classic_titan`) -- UNCHANGED, deliberately.
    --
    -- Both are reported working, so both keep the exact sequence and the exact
    -- calls they shipped with: the query first, and the distance signal only
    -- when the query passed. The only difference from the shipped code is the
    -- probe wrapper, which passes the same argument and returns the same answer;
    -- it exists so that a raise cannot abort the handler and so that the same
    -- one-argument discipline is enforced everywhere. Neither of these two
    -- clients installs the guard (see installInspectErrorSuppressor), so nothing
    -- of theirs is ever swallowed.
    if (hasCanInspect) then
        local canOk, canResult = probeCanInspect(unit)
        if (not canOk or not canResult) then
            return false
        end
    end
    if (hasCheckDist) then
        if (not probeInteractDistance(unit)) then
            return false
        end
    end
    return true
end

-- Token tables hoisted above buildLiveGUIDSet

---@param guid string?
---@return string?
function lib:PlayerGUIDToUnitToken(guid)
    if (not guid or isSecretValue(guid)) then return nil end
    if (type(UnitGUID) == "function") then
        if (safeEquals(safeUnitGUID("player"), guid)) then return "player" end
        if (safeEquals(safeUnitGUID("mouseover"), guid)) then return "mouseover" end
        if (safeEquals(safeUnitGUID("target"), guid)) then return "target" end
        if (safeEquals(safeUnitGUID("focus"), guid)) then return "focus" end
        local insFrame = rawget(_G, "InspectFrame") --[[@as table?]]
        -- InspectFrame.unit is Blizzard's own token and can be secret in an
        -- encounter (it is the token InspectFrame_Show was handed). UnitExists
        -- declares SecretArguments = "AllowedWhenUntainted", so the token is
        -- tested before the call: a bare UnitExists here was the argument
        -- hazard. safeUnitExists also carries the type(UnitExists) check the
        -- old `UnitExists and` performed.
        if (insFrame and safeUnitExists(insFrame.unit)
                and safeEquals(safeUnitGUID(insFrame.unit), guid)) then
            return insFrame.unit --[[@as string?]]
        end
        if (type(IsInGroup) == "function" and IsInGroup()) then
            if (type(IsInRaid) == "function" and IsInRaid()) then
                for i = 1, 40 do
                    local tok = RAID_TOKENS[i]
                    if (safeEquals(safeUnitGUID(tok), guid)) then return tok end
                end
            else
                for i = 1, 4 do
                    local tok = PARTY_TOKENS[i]
                    if (safeEquals(safeUnitGUID(tok), guid)) then return tok end
                end
            end
        end
    end
    local tokenFromGUID = _G.UnitTokenFromGUID
    if (type(tokenFromGUID) == "function") then
        local okTok, tok = pcall(tokenFromGUID, guid)
        if (okTok and not isSecretValue(tok)) then
            if (type(tok) == "string" and tok ~= ""
                    and safeUnitExists(tok) and safeEquals(safeUnitGUID(tok), guid)) then
                return tok
            end
        end
    end
    return nil
end

-- Yards between the current unit and the player. Used only to LEARN each
-- client's real inspect range at runtime; never used as the primary gate,
-- because neither CanInspect nor CheckInteractDistance documents that they
-- answer it (see CanInspect below). Absent on some clients, in which case the
-- learning degrades to per-unit rejection memory and still prevents the spam.
--
-- THIS FUNCTION USED TO READ ONLY _G.UnitDistance, WHICH IS DOCUMENTED ON NONE
-- OF THE FIVE CLIENTS. The documented API is UnitDistanceSquared, present on
-- classic_era / classic_anniversary / classic_titan / forever / live alike
-- (Blizzard_APIDocumentationGenerated/UnitDocumentation.lua, verified in the
-- wow-ui-source checkout). The consequence was silent and total: this returned
-- nil on every client, so exceedsLearnedRange never fired, inspectRangeLimit was
-- never populated, and the whole learned-range safety net was dead code. After
-- INSPECT_REJECT_COOLDOWN expired the tick simply retried the same out-of-range
-- target forever -- one server error every ten seconds, indefininsely, which is
-- exactly what the "walk out of range and it keeps erroring" report describes.
--
-- UnitDistanceSquared returns a SQUARED distance; sqrt recovers yards. Its
-- second return is a checkedDistance flag, and Blizzard's own consumer gates on
-- exactly that flag before comparing against its own squared threshold
-- (Blizzard_UnitFrame/Shared/CompactUnitFrame.lua:1069-1074), which is the shape
-- used here: a false there means the value is not trustworthy, so it is treated
-- as absent rather than as a very small number. Why the client sets it false is
-- not documented in the mirror.
--
-- The `UnitDistance` fallback below is UNREACHABLE on all five supported
-- clients. That name appears in the generated API documentation of none of
-- classic_era, classic_anniversary, classic_titan, forever or live; only
-- UnitDistanceSquared does (UnitDocumentation.lua:610 on classic_era). Every
-- apparent hit for the plain form is a substring of UnitDistanceSquared or of
-- UnitDistanceCheckUpdate -- the same trap as any loose grep. It is retained
-- only defensively, in case a future build exposes it; do not reason about
-- behaviour as though this path can execute today.
---@param unit string?
---@return number?
local function inspectDistance(unit)
    if (not unit or isSecretValue(unit)) then return nil end
    if (type(_G.UnitDistanceSquared) == "function") then
        local ok, dist, checked = pcall(_G.UnitDistanceSquared, unit)
        if (ok and not isSecretValue(dist) and not isSecretValue(checked)
                and type(dist) == "number" and dist >= 0
                and (checked == nil or checked == true)) then
            return math.sqrt(dist)
        end
    end
    if (type(_G.UnitDistance) == "function") then
        local ok, d = pcall(_G.UnitDistance, unit)
        if (ok and not isSecretValue(d) and type(d) == "number" and d >= 0) then
            return d
        end
    end
    return nil
end

-- Squared yards between unit and player, or nil when unmeasurable. The learned
-- limit is stored squared: comparing squares is exact, while sqrt-then-compare
-- rounds and can accept a distance the client just refused.
---@param unit string?
---@return number?
local function inspectDistanceSquared(unit)
    if (not unit or isSecretValue(unit)) then return nil end
    if (type(_G.UnitDistanceSquared) == "function") then
        local ok, dist, checked = pcall(_G.UnitDistanceSquared, unit)
        if (ok and not isSecretValue(dist) and not isSecretValue(checked)
                and type(dist) == "number" and dist >= 0
                and (checked == nil or checked == true)) then
            return dist
        end
        return nil
    end
    local yards = inspectDistance(unit)
    return yards and (yards * yards) or nil
end

-- Per-tick distance memo. A 40-man inspect tick asks for a unit's distance up to
-- three times (exceedsLearnedRange in the gate chain and again inside
-- CanInspect, plus isCloseEnoughToAsk) -- ~120 UnitDistanceSquared reads per
-- tick. A tick runs synchronously with no yields, so the client's answer cannot
-- change between those reads: measure once per unit token and reuse it. The
-- memo is only consulted while a tick is active and is cleared at its start, so
-- every other caller (OnEvent handlers, scanCandidate, DoInspect) still reads a
-- fresh distance exactly as before. `false` is the "measured, unmeasurable"
-- sentinel so a nil result is cached too instead of being reread.
local tickActive = false
local tickDistCache = {}
---@param unit string?
---@return number?
local function tickedDistanceSquared(unit)
    if (not tickActive or not unit or isSecretValue(unit)) then
        return inspectDistanceSquared(unit)
    end
    local v = tickDistCache[unit]
    if (v == nil) then
        v = inspectDistanceSquared(unit)
        tickDistCache[unit] = (v == nil) and false or v
    end
    if (v == false) then return nil end
    return v
end

-- NotifyInspect is a request to the server. What the mirror shows about it: the
-- generated docs declare one argument and no returns, and no Lua on any branch
-- wraps it in a pcall -- so nothing in the mirror establishes how a refusal is
-- reported. What IS established is the sink: a refusal the player sees arrives as
-- UI_ERROR_MESSAGE and is displayed and spoken by UIErrorsFrame
-- (Blizzard_UIErrorsFrame/Classic/UIErrorsFrame.lua:136-147). The pcall here is
-- therefore defence, not the mechanism: a raise must never abort the inspect
-- path, and the branch that catches one still records it.
--
-- Three consequences of a refusal are handled so the failure stays visible:
--   * the pending slot is released, so the queue cannot stall
--   * the unit is blacklisted for INSPECT_REJECT_COOLDOWN, so sweeping a crowd
--     costs one request per player instead of one per mouse move
--   * a RANGE refusal tightens this client's learned limit, so we stop asking
--     for anything further out than the client has just refused
local INSPECT_REJECT_COOLDOWN = 10.0

-- True when a failed NotifyInspect is a RANGE refusal rather than a general
-- "cannot inspect" rejection (dead, ghosted, shielded, an NPC, the inspect frame
-- being open, ...). Only a range refusal marks a unit out of range, because only
-- a range refusal is expected to clear on its own once the unit walks closer.
--
-- This text test applies to the pcall path, where all that exists is the error
-- string. The probe guard's own path does not use it: there the decision is made
-- on the NAME GetGameMessageInfo returns, which is locale-proof. The strings
-- themselves are not in the mirror (no GlobalStrings file on any branch), so this
-- is a best-effort match; a false positive at worst marks a unit out of range a
-- little early, and the mark is re-checked against the live distance signal and
-- lifted the moment the unit is back in range. It cannot wedge a unit.
---@param err string?
---@return boolean
local function isRangeRejection(err)
    if (err == nil) then return false end
    local msg = type(err) == "string" and err or tostring(err)
    if (msg == nil or msg == "") then return false end
    local lower = string.lower(msg)
    return (string.find(lower, "range", 1, true) ~= nil)
end

local REJECT_LEDGER_CAP = 512

---@param tbl table<string, table|boolean|number>?
---@param now number
---@param maxAge number
---@param isTimeTable boolean?
local function pruneRejectLedger(tbl, now, maxAge, isTimeTable)
    if (not tbl) then return end
    local count = 0
    for _ in pairs(tbl) do count = count + 1 end
    if (count < REJECT_LEDGER_CAP) then return end
    for k, v in pairs(tbl) do
        local ts = isTimeTable and (type(v) == "table" and v.time or tonumber(v)) or tonumber(v)
        if (not ts or (now > 0 and (now - ts) >= maxAge)) then
            tbl[k] = nil
            count = count - 1
        end
    end
    if (count >= REJECT_LEDGER_CAP) then
        local targetCount = math.floor(REJECT_LEDGER_CAP / 2)
        for k in pairs(tbl) do
            tbl[k] = nil
            count = count - 1
            if (count <= targetCount) then break end
        end
    end
end

---@param unit string?
---@param yards number?
---@param err string?
local function noteInspectRejectedImpl(unit, yards, err)
    if (lib.inspectStats) then
        lib.inspectStats.rejected = (lib.inspectStats.rejected or 0) + 1
        lib.inspectStats.lastRejectedUnit = unit
        lib.inspectStats.lastRejectedReason = tostring(err or "unknown")
        lib.inspectStats.lastRejectedDistance = yards
        lib.inspectStats.lastRejectedTime = (type(GetTime) == "function") and GetTime() or 0
    end
    local guid = safeUnitGUID(unit)
    local now = (type(GetTime) == "function") and GetTime() or 0
    if (guid and not isSecretValue(guid)) then
        lib.inspectRejected = lib.inspectRejected or {}
        if (not lib.inspectRejected[guid]) then
            pruneRejectLedger(lib.inspectRejected, now, INSPECT_REJECT_COOLDOWN, false)
        end
        lib.inspectRejected[guid] = now
    end
    if (yards and lib.family) then
        lib.inspectRangeLimit = lib.inspectRangeLimit or {}
        local limit = lib.inspectRangeLimit[lib.family]
        if (not limit or yards < limit) then
            lib.inspectRangeLimit[lib.family] = yards
        end
    end
    -- STATE, not just a timer. The cooldown above is per-unit and expires
    -- whether or not the unit came back, so a target that stays far away
    -- produced one server error every INSPECT_REJECT_COOLDOWN forever. A unit
    -- known to be out of range is instead blocked until the distance signal
    -- actually flips back (isInspectCoolingDown consults this), so the repeat
    -- noise is zero while the recovery path stays instant.
    if (guid and not isSecretValue(guid) and isRangeRejection(err)) then
        lib.inspectOutOfRange = lib.inspectOutOfRange or {}
        -- Store the distance at refusal time so the lift condition can require
        -- the unit to have actually moved closer, not just "still within 20yd".
        -- The previous code lifted as soon as dist <= 20yd, which for a refused
        -- unit sitting at 15yd lifted immediately and re-triggered NotifyInspect
        -- every cooldown -- the spam the user reported on Classic Era.
        if (not lib.inspectOutOfRange[guid]) then
            pruneRejectLedger(lib.inspectOutOfRange, now, 120, true)
        end
        lib.inspectOutOfRange[guid] = {
            time = now,
            dist = inspectDistance(unit),
        }
    end
    inspectPendingUnit = nil
    inspectPendingGUID = nil
    inspectPendingSince = 0
    -- The refusal (or the general rejection) answered the outstanding request.
    pendingRefusal = nil
end

-- True when this unit was rejected recently enough that asking again is just
-- noise. Checked before every request, on every path (hover, target, roster,
-- proximity scan) so no single caller can bypass it.
--
-- Two independent memories, because they answer different questions:
--   * inspectRejected[guid]   -- "do not re-ask this unit for 10s". Generic,
--                               time-based, cleared by the clock.
--   * inspectOutOfRange[guid] -- "this unit is out of range". STATE-based, and NOT
--                               cleared by the clock: it is lifted only by the
--                               live distance signal saying the unit is back in
--                               range. That is what stops the repeat error -- the
--                               old code released the unit after 10s whether or
--                               not it had moved, so a target that stayed far away
--                               cost one server error every 10s, forever.
local INSPECT_TIMEOUT_PRUNE_AGE = 60

noteInspectTimeout = function(guid)
    if (not guid or isSecretValue(guid)) then return end
    local now = uptimeSeconds()
    if (now <= 0) then return end
    lib.inspectTimedOut = lib.inspectTimedOut or {}
    local prev = lib.inspectTimedOut[guid] --[[@as (number|{ time: number, count: integer, untilTime: number? })?]]
    if (type(prev) == "table" and type(prev.time) == "number" and (now - prev.time) >= INSPECT_TIMEOUT_PRUNE_AGE) then
        prev = nil
    end
    if (not prev) then
        pruneRejectLedger(lib.inspectTimedOut, now, INSPECT_TIMEOUT_PRUNE_AGE, true)
    end
    local step = math.min(((type(prev) == "table" and prev.count) or 0) + 1, #INSPECT_TIMEOUT_BACKOFFS)
    local backoff = INSPECT_TIMEOUT_BACKOFFS[step] or INSPECT_TIMEOUT_BACKOFFS[#INSPECT_TIMEOUT_BACKOFFS]
    lib.inspectTimedOut[guid] = {
        count = step,
        time = now,
        untilTime = now + backoff,
    }
end

---@param unit string?
---@return boolean
local function isInspectCoolingDownImpl(unit)
    local guid = safeUnitGUID(unit)
    if (not guid or isSecretValue(guid)) then return false end
    local now = (type(GetTime) == "function") and GetTime() or 0

    local timedOut = lib.inspectTimedOut and lib.inspectTimedOut[guid]
    if (type(timedOut) == "table" and type(timedOut.untilTime) == "number" and now < timedOut.untilTime) then
        return true
    end

    -- Out-of-range memory. Released the moment the unit is measurable AND the
    -- interact-distance signal agrees it is reachable, so recovery is instant.
    local outOfRange = lib.inspectOutOfRange and lib.inspectOutOfRange[guid]
    if (outOfRange) then
        -- Back-compat: older entries were stored as a bare timestamp (number).
        local storedDist = nil
        local storedTime = 0
        if (type(outOfRange) == "table") then
            storedDist = outOfRange.dist
            storedTime = tonumber(outOfRange.time) or 0
        elseif (type(outOfRange) == "number") then
            storedTime = outOfRange
        end
        local dist = inspectDistance(unit)
        local movedCloser
        if (storedDist == nil) then
            movedCloser = true
        elseif (dist == nil) then
            movedCloser = (storedTime > 0 and (now - storedTime) >= 120)
        else
            movedCloser = (dist < storedDist)
        end
        if (movedCloser) then
            local inInteract = true
            local distSignal = probeInteractDistance(unit)
            if (distSignal ~= nil) then
                inInteract = distSignal
            end
            if (inInteract) then
                lib.inspectOutOfRange[guid] = nil
            else
                return true
            end
        else
            return true
        end
    end

    if (not lib.inspectRejected) then return false end
    local at = lib.inspectRejected[guid]
    if (not at) then return false end
    if (now - at >= INSPECT_REJECT_COOLDOWN) then
        lib.inspectRejected[guid] = nil
        return false
    end
    return true
end

-- Has this client already refused an inspect at least as far away as `unit` is?
-- Returns true only once we have hard evidence, so an unknown range never blocks
-- a legitimate inspect.
--
-- Compares SQUARED distances: the stored limit is the squared distance the client
-- refused at, so sqrt-then-compare would round and could accept a unit the client
-- just rejected. Only applies once a limit exists -- UnitDistanceSquared was, for
-- a long time, never read at all (see inspectDistance), so this guard used to be
-- unreachable code and the learning never happened.
---@param unit string?
---@return boolean
local function exceedsLearnedRangeImpl(unit)
    if (not lib.family or not lib.inspectRangeLimit) then return false end
    local limit = lib.inspectRangeLimit[lib.family]
    if (not limit) then return false end
    local distSq = tickedDistanceSquared(unit)
    if (not distSq) then return false end
    return distSq >= (limit * limit)
end

local requestInspect

noteInspectRejected = noteInspectRejectedImpl
isInspectCoolingDown = isInspectCoolingDownImpl
exceedsLearnedRange = exceedsLearnedRangeImpl

---@param unit string?
---@param gateAlreadyChecked boolean?
---@return boolean
local function requestInspectImpl(unit, gateAlreadyChecked)
    if (type(_G.NotifyInspect) ~= "function") then return false end
    if (not safeUnitGUID(unit)) then return false end
    if (not gateAlreadyChecked) then
        if (isInspectCoolingDown(unit) or exceedsLearnedRange(unit)) then return false end
    end
    -- Measure before the request: afterwards the unit may be gone.
    local yards = inspectDistance(unit)
    -- ONE ARGUMENT, ALWAYS, and the call goes through the probe guard.
    --
    -- What the mirror shows: `CanInspect` is documented with a single argument
    -- (`targetGUID`) on every branch, and Blizzard's own two-argument call is
    -- `InspectFrame_Show`'s `CanInspect(unit, true)` -- the explicit /inspect and
    -- unit-menu path, on every branch. The meaning of that second argument is NOT
    -- IN MIRROR; the earlier release read it as a range flag and shipped
    -- `CanInspect(unit, true)` here, which is at best a no-op and at worst the
    -- call that asks for the very message this fix exists to stop. This file never
    -- passes it.
    --
    -- What is NOT known, and why the call is wrapped regardless: whether a refused
    -- `CanInspect` -- or a refused `NotifyInspect` -- is what puts the UI error up
    -- is not shown anywhere in the mirror. No producer for an inspect refusal
    -- appears in any Lua on any branch; what the mirror does show is the sink
    -- (UIErrorsFrame consumes UI_ERROR_MESSAGE) and Blizzard's own inspect
    -- procedure (CanInspect -> NotifyInspect, no range check). The probe guard
    -- covers both candidates by construction: it arms a short window around this
    -- call and swallows an inspect refusal that arrives inside it, whatever
    -- produced it, and records it against this unit.
    -- ORDER. On Classic Era the distance signal is re-checked BEFORE the query,
    -- for the same reason lib:CanInspect reads it first: whether a refused
    -- `CanInspect` is the call that displays the message is not shown by the
    -- mirror either way, so it must not be asked about a unit a cheaper check has
    -- already rejected. The other four clients keep the order they shipped with.
    -- When the caller just passed lib:CanInspect(unit) on the same call stack
    -- (gateAlreadyChecked == true), avoid running the same probe pair a second time.
    if (not gateAlreadyChecked) then
        ---@type boolean|nil
        local canOk = true
        ---@type boolean|nil
        local canAllowed = nil
        if (isClassic or isTBC) then
            if (type(_G.CheckInteractDistance) == "function") then
                if (not probeInteractDistance(unit)) then
                    noteInspectRejected(unit, nil)
                    return false
                end
            end
            if (type(_G.CanInspect) == "function") then
                canOk, canAllowed = probeCanInspect(unit)
            end
        else
            if (type(_G.CanInspect) == "function") then
                canOk, canAllowed = probeCanInspect(unit)
            end
            -- Classic-family distance signal, re-checked at the single point
            -- NotifyInspect is actually called, so a caller that arrives through the
            -- queue cannot slip a unit past it. Mainline clients keep Blizzard's
            -- either-signal policy untouched.
            if (not (isRetail or isForever) and type(_G.CheckInteractDistance) == "function") then
                if (not probeInteractDistance(unit)) then
                    noteInspectRejected(unit, nil)
                    return false
                end
            end
        end
        if (canOk and canAllowed == false) then
            -- Refused for a reason we did not ask for. Count it and apply the per-guid
            -- cooldown so the caller's telemetry stays comparable, but learn NOTHING:
            -- this gate refusing says nothing about distance, and passing `yards` here
            -- would tighten the learned range limit to wherever the unit happened to be
            -- -- which then blocked that same unit from being inspected when it was
            -- plainly close. err is omitted, so no out-of-range mark is set either.
            noteInspectRejected(unit, nil)
            return false
        end
    end
    -- Send it, through the guard. The request is attributed to this unit
    -- (pendingRefusal), so a refusal arriving asynchronously -- a server answer
    -- rather than a synchronous answer to a query -- is recorded against the unit
    -- it came from instead of being re-asked on every tick forever. That
    -- attribution is cleared by INSPECT_READY, by a recorded refusal, or by the
    -- watchdog in inspectQueueTick, so it can never outlive the request it
    -- describes.
    local ok, err = requestNotifyInspect(unit)
    if (not ok) then
        noteInspectRejected(unit, yards, err)
        if (lib.inspectStats) then
            lib.inspectStats.lastError = tostring(err)
        end
        return false
    end
    inspectPendingUnit = unit
    inspectPendingGUID = safeUnitGUID(unit)
    inspectBufferHoldUntil = 0
    local now = (type(GetTime) == "function") and GetTime() or 0
    -- Optimistic arming. If this request is refused, the refusal arrives through
    -- the probe guard's sink, which charges it to this unit (pendingRefusal),
    -- records it, and releases the pending slot immediately; until then the
    -- pending/INSPECT_DELAY gating stops an immediate re-request on the same
    -- render pass.
    inspectPendingSince = now
    nextInspectTime = now + INSPECT_DELAY
    if (not isBackgroundScanUnit(unit)) then
        lastInteractiveInspectTime = now
        if (now + HOVER_GRACE_WINDOW > nextBackgroundInspectTime) then
            nextBackgroundInspectTime = now + HOVER_GRACE_WINDOW
        end
    else
        nextBackgroundInspectTime = now + BACKGROUND_INSPECT_DELAY
    end
    if (lib.inspectStats) then lib.inspectStats.notifies = (lib.inspectStats.notifies or 0) + 1 end
    if (#queue > 0 and now > 0) then
        scheduleQueueWakeup(now + INSPECT_PENDING_TIMEOUT + 0.01)
    end
    return true
end

requestInspect = requestInspectImpl

--------------------------------------------------------------------------
-- Probe guard: our own inspect calls never raise a message, and a refusal
-- teaches this client's real inspect range instead of being thrown away.
--------------------------------------------------------------------------
-- THE MECHANISM, recorded so it never has to be re-derived:
--
-- The classic clients do not refuse an inspect by raising a Lua error. The
-- refusal is delivered as an engine UI error -- red text in UIErrorsFrame and,
-- with error speech on, a SPOKEN error ("you're too far away") -- through
-- UI_ERROR_MESSAGE, which is a different frame from the call stack. A pcall
-- around the call cannot see it, and neither can any check that runs after it.
--
-- Nor is the refused call only the request. On Classic Era a refused
-- `CanInspect(unit)` -- the one-argument form every addon uses -- is what puts
-- the message up: the client answers the query by displaying the error. That is
-- why every gate this addon previously wrapped around NotifyInspect (pcall,
-- CheckInteractDistance, per-unit cooldowns, the distance pre-filter) changed
-- nothing: the message was produced by the query those gates ran first.
--
-- This guard is the same mechanism the library this one replaced shipped --
-- OLD/Libs/LibClassicInspector/LibClassicInspector.lua, commented "fix blizzard
-- CanInspect": detour the error sink and the sound, arm a flag around OUR OWN
-- calls only, and swallow what our own call caused. Blizzard's own
-- `CanInspect(unit, true)` (InspectFrame_Show, reached only from /inspect and
-- the unit menu) never goes through here, so a message the PLAYER asked for
-- still displays.
--
-- Swallowing is half the job. The other half: a refusal is the only measurement
-- of this client's real inspect range that exists -- CanInspect does not carry
-- range, and CheckInteractDistance's thresholds are documented nowhere in the
-- FrameXML -- so the swallowed refusal is recorded (noteInspectRejected) and
-- tightens lib.inspectRangeLimit[family]. One silent probe per family per
-- session teaches the limit; `/tacotip diag` prints it as `learned max range`,
-- and from then on far units are refused before any engine call is made.
--
-- INSTALLED ON CLASSIC ERA AND TBC ANNIVERSARY, deliberately, and only there.
-- Those are the two shipped installations -- WOW_PROJECT_CLASSIC (2) and the
-- TBC Anniversary `isTBC` gate; WotLK Titanforge (11), WoW Forever and Retail
-- keep their exact previous behaviour. See the installer for the full reasoning
-- and for the one condition that would widen it.
--
-- Matching is needed only for the ASYNCHRONOUS case -- a server answer to our
-- request, rather than a synchronous answer to our query. GetGameMessageInfo's
-- first return is the NAME of a global string (Blizzard_Channels/VoiceUtils.lua
-- does `_G[stringId]`), so the check is by name and never by literal English,
-- and the name is only accepted when that global actually holds the displayed
-- text; the client's own ERR_* globals are the fallback. Both sides of every
-- comparison come from the same client.
--
-- Synchronously -- with our own call on the stack -- nothing else can run, so
-- whatever appears there is ours by construction and needs no matching at all.
--
-- If LibDetours, UIErrorsFrame or the sound API are absent, the guard simply is
-- not installed and the library still loads: it is defence around our own calls,
-- not a load dependency.

---@type table?
local Detours
do
    local stub = rawget(_G, "LibStub") --[[@as table?]]
    if (type(stub) == "table" and type(stub.GetLibrary) == "function") then
        Detours = stub:GetLibrary("LibDetours-1.0", true) --[[@as table?]]
    end
end

-- probeDepth > 0 while one of OUR engine calls is on the stack, and probeUnit is
-- the unit that call was about. The WINDOW below is the part that matters when
-- the refusal arrives after the call returns, which the mirror suggests is the
-- normal case:
--
--   * UIErrorsFrame consumes UI_ERROR_MESSAGE through
--     UIErrorsMixin:OnEvent -> TryDisplayMessage -> AddMessage
--     (Blizzard_UIErrorsFrame/Classic/UIErrorsFrame.lua:6, :18, :136-147), i.e.
--     event delivery, not a call made from inside a C API;
--   * Blizzard's own suppression of these messages is event-level -- it
--     unregisters and re-registers the event
--     (Blizzard_ChatFrameBase/Shared/SlashCommands.lua:1305-1310) -- which is
--     only coherent if the event is what reaches the frame.
--
-- Whether THIS particular message is produced synchronously or by event delivery
-- is NOT IN MIRROR, so the guard covers both and does not depend on the answer:
-- the stack check catches a synchronous call, and the window catches an event
-- delivered just after it.
-- errGuard holds ALL of this section's mutable state in one table instead of
-- nine file-scope locals: this file is up against Lua 5.1's 200-local chunk
-- ceiling (see the contract pin), and nine slots buys real headroom elsewhere.
-- The fields are the old locals under the same names:
--   probeDepth > 0 while one of OUR engine calls is on the stack, and probeUnit
--     is the unit that call was about. A refusal that arrives while a probe is
--     on the stack was caused by that probe, so no name matching is needed.
--   guardUnit / guardUntil -- the attribution window: a refusal delivered by
--     event dispatch just AFTER the call returned is charged to guardUnit
--     until guardUntil (GetTime()-based uptime). UIErrorsFrame consumes
--     UI_ERROR_MESSAGE through event dispatch (Blizzard_UIErrorsFrame/Classic/
--     UIErrorsFrame.lua), so the window is what catches the common case; the
--     stack depth catches a synchronous refusal. One refusal per window.
--   swallowedVoiceID / swallowedSoundKitID -- the latched sound to mute for an
--     out-of-range refusal (see noteSuppressedRefusal). Cleared on use and on
--     the next frame, because the sound is played from the same display path.
--   familyUnsupported -- one-way latch for the family gate in
--     installInspectErrorSuppressor: isClassic/isTBC are constants of the
--     loaded client, so once the gate refuses, retrying can never succeed.
--     The OTHER refusals (Detours / UIErrorsFrame not present yet) stay
--     retryable and never set this flag.
--   WINDOW -- how long a probe's refusal may arrive after the call returned.
--     Short on purpose: every millisecond past the client's own dispatch is a
--     millisecond in which an unrelated message could be charged to us.
--   RANGE_ERROR_NAME / SUPPRESSIBLE_NAMES -- the names a refused inspect is
--     reported under, matched by the NAME GetGameMessageInfo returns (a
--     global-string name, never literal English and never a _G.ERR_* lookup:
--     the mirror carries no GlobalStrings file on any branch). Only
--     ERR_OUT_OF_RANGE means "too far"; the other two are general refusals
--     and must not teach a range limit -- see noteSuppressedRefusal.
-- Whether a given refusal is delivered synchronously or by event dispatch is
-- NOT IN MIRROR, so the guard covers both and does not depend on the answer.
-- (`errGuard` itself is declared above the frame OnEvent / DoInspect callbacks.)
---@type function?
local inspectErrorAddMessage
---@type function?
local inspectPlayVocal
---@type function?
local inspectPlayVocalID
---@type function?
local inspectGameMessageInfo

---@param messageType integer?
---@return string?, number?, number?, number?
local function gameMessageInfo(messageType)
    local getter = inspectGameMessageInfo or _G.GetGameMessageInfo
    if (type(messageType) ~= "number" or type(getter) ~= "function") then
        return nil
    end
    ---@type boolean, string?, number?, number?
    local ok, name, soundKitID, voiceID = pcall(getter, messageType)
    if (not ok) then
        return nil
    end
    return name, soundKitID, voiceID
end

---@param name string?
---@return boolean
local function isInspectRefusalName(name)
    return (type(name) == "string" and errGuard.SUPPRESSIBLE_NAMES[name] == true) and true or false
end

---@return boolean
local function guardWindowOpen()
    if (pendingRefusal ~= nil) then return true end
    return (errGuard.guardUnit ~= nil and uptimeSeconds() <= errGuard.guardUntil) and true or false
end

local function closeGuardWindow()
    errGuard.guardUnit, errGuard.guardUntil = nil, 0
end

---@return string? unit, number? yards, boolean isPending, boolean isGuard
local function blamedProbe()
    if (errGuard.probeUnit) then
        return errGuard.probeUnit, nil, false, false
    end
    if (errGuard.guardUnit ~= nil and uptimeSeconds() <= errGuard.guardUntil) then
        return errGuard.guardUnit --[[@as string?]], nil, false, true
    end
    if (pendingRefusal) then
        return pendingRefusal.unit, pendingRefusal.yards, true, false
    end
    return nil, nil, false, false
end

---@param unit string?
local function armGuardWindow(unit)
    errGuard.guardUnit, errGuard.guardUntil = unit, uptimeSeconds() + errGuard.WINDOW
end

---@param messageType integer?
---@param name string?
local function noteSuppressedRefusal(messageType, name)
    local stats = lib.inspectStats
    if (stats) then
        stats.suppressed = (stats.suppressed or 0) + 1
    end
    local resolvedName, soundKitID, voiceID = gameMessageInfo(messageType)
    if (name == nil) then
        name = resolvedName
    end
    if (name == errGuard.RANGE_ERROR_NAME) then
        if (voiceID ~= nil) then
            errGuard.swallowedVoiceID, errGuard.swallowedSoundKitID = voiceID, nil
        else
            errGuard.swallowedSoundKitID, errGuard.swallowedVoiceID = soundKitID, nil
        end
    else
        errGuard.swallowedVoiceID, errGuard.swallowedSoundKitID = nil, nil
    end
    if (type(C_Timer) == "table" and type(C_Timer.After) == "function") then
        C_Timer.After(0, function()
            errGuard.swallowedVoiceID, errGuard.swallowedSoundKitID = nil, nil
        end)
    end

    local unit, yards, fromRequest, fromWindow = blamedProbe()
    if (unit) then
        if (yards == nil) then
            yards = inspectDistance(unit)
        end
        if (name == errGuard.RANGE_ERROR_NAME) then
            noteInspectRejected(unit, yards, "range")
            nextInspectTime = uptimeSeconds() + INSPECT_DELAY
        else
            noteInspectRejected(unit, nil)
        end
    end
    if (fromRequest) then
        pendingRefusal = nil
    end
    if (fromWindow) then
        closeGuardWindow()
    end
end

---@param self table?
---@param message string?
---@param ... LibForeverInspectorValue?
---@return LibForeverInspectorValue?
local function inspectErrorSink(self, message, ...)
    local argc = select("#", ...)
    ---@type integer?
    local messageType = nil
    if (argc >= 5) then
        messageType = select(5, ...) --[[@as integer?]]
    end
    if (errGuard.probeDepth > 0) then
        noteSuppressedRefusal(messageType, nil)
        return nil
    end
    if (type(messageType) == "number" and guardWindowOpen() and not isBlizzardInspectActive()) then
        local name = gameMessageInfo(messageType)
        if (name == nil or isInspectRefusalName(name)) then
            noteSuppressedRefusal(messageType, name)
            return nil
        end
    end
    if (inspectErrorAddMessage) then
        return inspectErrorAddMessage(self, message, ...) --[[@as LibForeverInspectorValue?]]
    end
    return nil
end

---@param voiceID integer?
---@param ... LibForeverInspectorValue?
---@return LibForeverInspectorValue?
local function inspectVoiceSink(voiceID, ...)
    if (errGuard.swallowedVoiceID ~= nil and voiceID == errGuard.swallowedVoiceID) then
        errGuard.swallowedVoiceID = nil
        if (lib.inspectStats) then
            lib.inspectStats.suppressedVoice = (lib.inspectStats.suppressedVoice or 0) + 1
        end
        return nil
    end
    if (inspectPlayVocal) then
        return inspectPlayVocal(voiceID, ...) --[[@as LibForeverInspectorValue?]]
    end
    if (inspectPlayVocalID) then
        return inspectPlayVocalID(voiceID, ...) --[[@as LibForeverInspectorValue?]]
    end
    return nil
end

---@param messageType integer?
---@param ... LibForeverInspectorValue?
---@return string?, integer?, integer?
local function inspectGameMessageInfoSink(messageType, ...)
    if (not inspectGameMessageInfo) then return nil, nil, nil end
    ---@type string?, integer?, integer?
    local errorName, soundKitID, voiceID = inspectGameMessageInfo(messageType, ...)
    if (errGuard.swallowedSoundKitID == nil or soundKitID == nil
            or soundKitID ~= errGuard.swallowedSoundKitID) then
        return errorName, soundKitID, voiceID
    end
    errGuard.swallowedSoundKitID = nil
    if (lib.inspectStats) then
        lib.inspectStats.suppressedSound = (lib.inspectStats.suppressedSound or 0) + 1
    end
    return errorName, nil, voiceID
end

local function installInspectErrorSuppressor()
    if (lib.inspectSuppressorInstalled) then return true end
    if (errGuard.familyUnsupported) then return false end
    -- CLASSIC ERA AND TBC ANNIVERSARY -- WOW_PROJECT_CLASSIC (2), the
    -- `classicEra` family key, and the TBC Anniversary project matched by
    -- `isTBC` (the `tbc` family key).
    --
    -- The guard is installed on Classic Era and TBC Anniversary only: WotLK
    -- Titanforge (WOW_PROJECT_WRATH_CLASSIC, 11), WoW Forever and Retail do not
    -- install it and keep their exact previous behaviour. The classic clients
    -- share this file's code but not their engine builds (1.15.9 / 2.5.x /
    -- 3.80.x), and the difference that matters -- the inspect limit and whether
    -- a refused query speaks -- lives in the engine, not in any Lua the mirror
    -- can show. If another client build shows the same refusal-as-message
    -- behaviour, this is the single condition to widen.
    if (not (isClassic or isTBC)) then
        errGuard.familyUnsupported = true
        return false
    end
    local detours = Detours
    if (not detours or type(detours) ~= "table" or type(detours.DetourHook) ~= "function") then return false end
    local errors = rawget(_G, "UIErrorsFrame") --[[@as table?]]
    if (not errors or type(errors) ~= "table" or type(errors.AddMessage) ~= "function") then return false end
    local detourHook = detours.DetourHook --[[@as function]]
    local installedOk = pcall(function()
        inspectErrorAddMessage = detourHook(detours, lib, errors, "AddMessage", inspectErrorSink) --[[@as function?]]
        local sound = rawget(_G, "C_Sound") --[[@as table?]]
        if (type(sound) == "table" and type(sound.PlayVocalErrorSound) == "function") then
            inspectPlayVocal = detourHook(detours, lib, sound, "PlayVocalErrorSound", inspectVoiceSink) --[[@as function?]]
        end
        -- The deprecated alias is a COPY taken when Blizzard_DeprecatedSoundScript
        -- loads, so it bypasses a detour on C_Sound; hook it too where it exists.
        if (type(_G.PlayVocalErrorSoundID) == "function") then
            inspectPlayVocalID = detourHook(detours, lib, "PlayVocalErrorSoundID", inspectVoiceSink) --[[@as function?]]
        end
        -- The sound kit is muted at GetGameMessageInfo, NOT at PlaySound.
        -- Replacing the client's global PlaySound was a taint bomb: the game menu's
        -- own Logout/Quit callback calls it, and the protected Logout()/Quit()
        -- that follows was refused (blocking the exit button).
        if (type(_G.GetGameMessageInfo) == "function") then
            inspectGameMessageInfo = detourHook(detours, lib, "GetGameMessageInfo", inspectGameMessageInfoSink) --[[@as function?]]
        end
    end)
    if (not installedOk or type(inspectErrorAddMessage) ~= "function") then
        return false
    end
    lib.inspectSuppressorInstalled = true
    return true
end

pcall(installInspectErrorSuppressor)

-- The three probes. Everything in this file that talks to the engine's inspect
-- surface goes through these, so no call site can bypass the guard -- and the
-- one-argument discipline for CanInspect is enforced in one place instead of
-- being a rule that five call sites have to remember.
--
-- Each retries the install first while that is still possible, and each arms the
-- attribution window once its engine call returns ONLY where the sink was
-- actually installed -- on the other clients the window has no reader.
-- UIErrorsFrame exists on every supported client at addon-load time, but a client
-- that created it later would otherwise leave the guard off for the session
-- with nothing to say so; transient install failures therefore stay retryable,
-- while a family-gate refusal is latched one-way (see above).
---@param unit string?
---@return boolean?, boolean?
probeCanInspect = function(unit)
    if (not unit or isSecretValue(unit)) then return false, false end
    if (not lib.inspectSuppressorInstalled and not errGuard.familyUnsupported) then
        pcall(installInspectErrorSuppressor)
    end
    local api = _G.CanInspect
    if (type(api) ~= "function") then return nil, nil end
    local prevUnit = errGuard.probeUnit --[[@as string?]]
    errGuard.probeDepth = errGuard.probeDepth + 1
    errGuard.probeUnit = unit
    errGuard.swallowedVoiceID, errGuard.swallowedSoundKitID = nil, nil
    local ok, allowed = pcall(api, unit)
    errGuard.probeDepth = errGuard.probeDepth - 1
    errGuard.probeUnit = prevUnit
    if (lib.inspectSuppressorInstalled) then armGuardWindow(unit) end
    if (not ok) then return false, false end
    if (isSecretValue(allowed)) then return true, true end
    return ok, allowed == true
end

---@param unit string?
---@return boolean?
probeInteractDistance = function(unit)
    if (not unit or isSecretValue(unit)) then return nil end
    if (not lib.inspectSuppressorInstalled and not errGuard.familyUnsupported) then
        pcall(installInspectErrorSuppressor)
    end
    local api = _G.CheckInteractDistance
    if (type(api) ~= "function") then return nil end
    local prevUnit = errGuard.probeUnit --[[@as string?]]
    errGuard.probeDepth = errGuard.probeDepth + 1
    errGuard.probeUnit = unit
    errGuard.swallowedVoiceID, errGuard.swallowedSoundKitID = nil, nil
    local ok, allowed = pcall(api, unit, INSPECT_INTERACT_DISTANCE_INDEX)
    errGuard.probeDepth = errGuard.probeDepth - 1
    errGuard.probeUnit = prevUnit
    if (lib.inspectSuppressorInstalled) then armGuardWindow(unit) end
    if (not ok) then return nil end
    if (isSecretValue(allowed)) then return true end
    return allowed == true
end

---@param unit string?
---@return boolean, string?
requestNotifyInspect = function(unit)
    if (not unit or isSecretValue(unit)) then return false, nil end
    if (not lib.inspectSuppressorInstalled and not errGuard.familyUnsupported) then
        pcall(installInspectErrorSuppressor)
    end
    local api = _G.NotifyInspect
    if (type(api) ~= "function") then return false, nil end
    pendingRefusal = { unit = unit, yards = inspectDistance(unit) }
    local prevUnit = errGuard.probeUnit --[[@as string?]]
    errGuard.probeDepth = errGuard.probeDepth + 1
    errGuard.probeUnit = unit
    errGuard.swallowedVoiceID, errGuard.swallowedSoundKitID = nil, nil
    local ok, err = pcall(api, unit)
    errGuard.probeDepth = errGuard.probeDepth - 1
    errGuard.probeUnit = prevUnit
    if (lib.inspectSuppressorInstalled) then armGuardWindow(unit) end
    if (not ok) then
        pendingRefusal = nil
        return false, tostring(err)
    end
    return true, nil
end

-- Cheap "is this unit anywhere near me" pre-filter for the hot paths. Separate
-- from lib:CanInspect on purpose: that answers "is this unit inspectable" and
-- costs a chain of C calls (CombatLockdown, UnitExists, UnitIsConnected,
-- UnitIsDeadOrGhost, UnitIsPlayer, UnitIsUnit, InspectFrame, CanInspect,
-- CheckInteractDistance); this answers "is it worth asking at all" and costs one.
-- The tick runs twice a second over target, the queue and up to 40 raid members,
-- and a target that has walked out of range sits in that set for as long as it
-- stays targeted.
--
-- An unmeasurable unit returns TRUE, i.e. "near", so the candidate falls through
-- to lib:CanInspect and the real decision. This can only remove work -- it can
-- never approve a request that lib:CanInspect would have refused.
---@param unit string?
---@return boolean
isCloseEnoughToAsk = function(unit)
    local distSq = tickedDistanceSquared(unit)
    if (not distSq) then return true end
    return distSq <= (NEARBY_ASK_YARDS * NEARBY_ASK_YARDS)
end

---@param guid string?
---@param unit string?
---@return boolean
enqueueInspectUnit = function(guid, unit)
    if (not guid) then return false end
    for i = 1, #queue do
        local item = queue[i] --[[@as LibForeverInspectorQueueItem|string]]
        local g = (type(item) == "table" and item.guid or item) --[[@as string?]]
        if (g == guid) then
            local isActiveMouseover = (unit == "mouseover")
                or (type(item) == "table" and item.unit == "mouseover" and safeEquals(safeUnitGUID("mouseover"), guid))
            if (type(item) == "table" and unit) then
                if (isActiveMouseover) then
                    item.unit = "mouseover"
                else
                    item.unit = unit
                end
            end
            if (isActiveMouseover and i < #queue) then
                table.remove(queue, i)
                table.insert(queue, item)
            end
            return true
        end
    end
    if (#queue >= 25) then
        if (lib.inspectStats) then
            lib.inspectStats.queueOverflowDrops = (lib.inspectStats.queueOverflowDrops or 0) + 1
        end
        table.remove(queue, 1)
    end
    local newEntry = { guid = guid, unit = unit }
    if (unit ~= "mouseover" and #queue > 0) then
        local top = queue[#queue]
        if (type(top) == "table" and top.unit == "mouseover") then
            table.insert(queue, #queue, newEntry)
            return true
        end
    end
    table.insert(queue, newEntry)
    return true
end

isPendingUnitDead = function()
    if (not inspectPendingUnit) then return false end
    if (inspectPendingUnit == "mouseover") then
        if (inspectPendingGUID) then
            return not safeEquals(safeUnitGUID("mouseover"), inspectPendingGUID)
        end
        return not safeUnitExists("mouseover")
    end
    if (safeUnitExists(inspectPendingUnit)) then
        if (not inspectPendingGUID or safeEquals(safeUnitGUID(inspectPendingUnit), inspectPendingGUID)) then
            return false
        end
    end
    if (inspectPendingGUID and lib.PlayerGUIDToUnitToken and lib:PlayerGUIDToUnitToken(inspectPendingGUID)) then
        return false
    end
    return true
end

---@param newGUID string?
---@return boolean
local function isScanPendingPreemptable(newGUID)
    if (type(errGuard) == "table" and errGuard.inspectPendingIsManual) then
        return false
    end
    local p = inspectPendingUnit
    if (type(p) ~= "string" or isSecretValue(p)) then return false end
    local insFrame = rawget(_G, "InspectFrame") --[[@as table?]]
    if (type(insFrame) == "table" and insFrame.unit ~= nil and safeEquals(insFrame.unit, p)) then
        return false
    end
    if (not (p:find("^nameplate") or p:find("^party%d+$") or p:find("^raid%d+$"))) then
        return false
    end
    if (not newGUID or isSecretValue(newGUID)) then return false end
    if (inspectPendingGUID and safeEquals(newGUID, inspectPendingGUID)) then return false end
    return true
end

---@param unitorguid string?
---@param gateAlreadyChecked boolean?
---@return boolean
local function doInspectInternal(unitorguid, gateAlreadyChecked)
    if (not unitorguid or isSecretValue(unitorguid)) then return false end
    ---@type string?
    local unit = unitorguid
    if (type(unitorguid) == "string" and unitorguid:find("^Player%-")) then
        unit = lib:PlayerGUIDToUnitToken(unitorguid)
    end
    if (not unit) then return false end
    local guid = safeUnitGUID(unit)
    if (not guid or safeEquals(guid, safeUnitGUID("player"))) then
        return false
    end
    if (unit ~= "mouseover" and safeUnitExists("mouseover") and safeEquals(safeUnitGUID("mouseover"), guid)) then
        unit = "mouseover"
    end

    -- Freshness BEFORE the gates.
    local cached = lib.cache[guid]
    if (isCacheFresh(cached)) then
        return true
    end

    -- Deduplicate against an already in-flight inspect for this exact GUID.
    if (inspectPendingUnit and inspectPendingGUID and safeEquals(inspectPendingGUID, guid)
            and not isPendingUnitDead()
            and (inspectPendingSince == 0 or (uptimeSeconds() - inspectPendingSince) <= INSPECT_PENDING_TIMEOUT)) then
        return true
    end

    -- Distance pre-filter and CanInspect gate (skipped when caller just verified them).
    if (not gateAlreadyChecked) then
        if (not isCloseEnoughToAsk(unit)) then
            return false
        end
        if (not lib:CanInspect(unit)) then
            return false
        end
    end

    local now = type(GetTime) == "function" and GetTime() or 0
    local isNewMouseoverPreempt = (unit == "mouseover")
        and not (lib.lastInspectGUID and safeEquals(lib.lastInspectGUID, guid))
    local holdingRetry = isHoldingRetryBuffer(now)
    if (holdingRetry and isNewMouseoverPreempt) then
        inspectBufferHoldUntil = 0
        holdingRetry = false
    end
    local bgCooldownUntil = math.max(nextBackgroundInspectTime,
        (lastInteractiveInspectTime > 0) and (lastInteractiveInspectTime + HOVER_GRACE_WINDOW) or 0)
    local isInteractive = not isBackgroundScanUnit(unit)
    local bgAllowed = isInteractive or (now >= bgCooldownUntil)
    if (not holdingRetry and now >= nextInspectTime and bgAllowed) then
        if (inspectPendingUnit and isPendingUnitDead()) then
            inspectPendingUnit = nil
            inspectPendingGUID = nil
            inspectPendingSince = 0
            pendingRefusal = nil
            if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
        elseif (unit == "mouseover" and inspectPendingUnit == "mouseover"
                and inspectPendingGUID and not safeEquals(guid, inspectPendingGUID)) then
            inspectPendingUnit = nil
            inspectPendingGUID = nil
            inspectPendingSince = 0
            pendingRefusal = nil
            if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
        elseif (unit == "mouseover" and isScanPendingPreemptable(guid)) then
            inspectPendingUnit = nil
            inspectPendingGUID = nil
            inspectPendingSince = 0
            pendingRefusal = nil
            if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
            if (lib.inspectStats) then
                lib.inspectStats.hoverPreemptedScan = (lib.inspectStats.hoverPreemptedScan or 0) + 1
            end
        elseif (inspectPendingUnit and inspectPendingSince > 0 and (now - inspectPendingSince) > INSPECT_PENDING_TIMEOUT) then
            local timedOutGUID = inspectPendingGUID
            inspectPendingUnit = nil
            inspectPendingGUID = nil
            inspectPendingSince = 0
            pendingRefusal = nil
            if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
            if (timedOutGUID) then
                noteInspectTimeout(timedOutGUID)
            end
            if (lib.inspectStats) then
                lib.inspectStats.timeouts = (lib.inspectStats.timeouts or 0) + 1
            end
        end
        if (not inspectPendingUnit) then
            return requestInspect(unit, true)
        end
    end
    -- Always enqueue when another inspect is still in flight (even if now >= nextInspectTime)
    -- instead of silently dropping hovers on the floor in busy hubs.
    local enqueued = enqueueInspectUnit(guid, unit)
    if (enqueued) then
        local wakeAt = nextInspectTime
        if (not isInteractive and bgCooldownUntil > wakeAt) then
            wakeAt = bgCooldownUntil
        end
        if (holdingRetry and inspectBufferHoldUntil > wakeAt) then
            wakeAt = inspectBufferHoldUntil
        end
        if (inspectPendingUnit and inspectPendingUnit ~= "mouseover" and inspectPendingSince > 0
                and not (unit == "mouseover" and isScanPendingPreemptable(guid))) then
            local timeoutAt = inspectPendingSince + INSPECT_PENDING_TIMEOUT + 0.01
            if (timeoutAt > wakeAt) then
                wakeAt = timeoutAt
            end
        end
        scheduleQueueWakeup(wakeAt)
    end
    return enqueued
end

---@param unitorguid string?
---@return boolean
function lib:DoInspect(unitorguid)
    return doInspectInternal(unitorguid, false)
end

local roleBuckets = { {}, {}, {}, {} }

---@param unit string?
---@return integer
local function getGroupUnitRolePriority(unit)
    if (type(UnitGroupRolesAssigned) == "function") then
        local ok, role = pcall(UnitGroupRolesAssigned, unit)
        if (ok and not isSecretValue(role) and type(role) == "string") then
            if (role == "TANK") then
                return 1
            elseif (role == "HEALER") then
                return 2
            elseif (role == "DAMAGER") then
                return 3
            end
        end
    end
    return 4
end

local function inspectQueueTickImpl()
    if (type(InCombatLockdown) == "function" and InCombatLockdown()) then return end
    if (type(UnitExists) == "function" and (not UnitExists("player") or not UnitIsConnected("player") or UnitIsDeadOrGhost("player"))) then
        return
    end
    if (isBlizzardInspectActive()) then
        return
    end
    local now = type(GetTime) == "function" and GetTime() or 0
    if (now < nextInspectTime) then
        if (#queue > 0) then
            scheduleQueueWakeup(nextInspectTime)
        end
        return
    end
    -- Watchdog: if an inspect was requested but INSPECT_READY never arrives
    -- (throttled server, disconnected unit, a silent refusal, etc.), release the
    -- pending slot so the rest of the queue keeps moving instead of stalling.
    if (inspectPendingUnit) then
        local deadPending = isPendingUnitDead()
        if (deadPending or (inspectPendingSince > 0 and now - inspectPendingSince > INSPECT_PENDING_TIMEOUT)) then
            local timedOutGUID = inspectPendingGUID --[[@as string?]]
            inspectPendingUnit = nil
            inspectPendingGUID = nil
            inspectPendingSince = 0
            pendingRefusal = nil
            if (type(errGuard) == "table") then errGuard.inspectPendingIsManual = nil end
            if (not deadPending) then
                if (timedOutGUID) then
                    noteInspectTimeout(timedOutGUID)
                end
                if (lib.inspectStats) then
                    lib.inspectStats.timeouts = (lib.inspectStats.timeouts or 0) + 1
                end
            end
        else
            local preempted = false
            if (#queue > 0 and safeUnitExists("mouseover")) then
                local moGUID = safeUnitGUID("mouseover")
                if (moGUID and not isSecretValue(moGUID) and isScanPendingPreemptable(moGUID)) then
                    for i = #queue, 1, -1 do
                        local item = queue[i] --[[@as LibForeverInspectorQueueItem|string]]
                        local itemGuid = (type(item) == "table" and item.guid or item) --[[@as string?]]
                        if (itemGuid and not isSecretValue(itemGuid) and safeEquals(itemGuid, moGUID)) then
                            inspectPendingUnit = nil
                            inspectPendingGUID = nil
                            inspectPendingSince = 0
                            pendingRefusal = nil
                            if (lib.inspectStats) then
                                lib.inspectStats.hoverPreemptedScan = (lib.inspectStats.hoverPreemptedScan or 0) + 1
                            end
                            preempted = true
                            break
                        end
                    end
                end
            end
            if (not preempted) then
                if (#queue > 0 and inspectPendingSince > 0) then
                    scheduleQueueWakeup(math.max(inspectPendingSince + INSPECT_PENDING_TIMEOUT + 0.01, nextInspectTime))
                end
                return
            end
        end
    end
    queueWakeupAt = 0

    local holdingRetry = isHoldingRetryBuffer(now)

    -- Priority 1: Active hover priority — serve a queued unit whose GUID matches
    -- the player's current mouseover before target, party/raid pre-scans, or nameplates.
    if (#queue > 0 and safeUnitExists("mouseover")) then
        local moGUID = safeUnitGUID("mouseover")
        if (moGUID and not isSecretValue(moGUID)) then
            local sameAsRetryHold = holdingRetry and lib.lastInspectGUID and safeEquals(lib.lastInspectGUID, moGUID)
            if (not sameAsRetryHold) then
                for i = #queue, 1, -1 do
                    local item = queue[i] --[[@as LibForeverInspectorQueueItem|string]]
                    local itemGuid = (type(item) == "table" and item.guid or item) --[[@as string?]]
                    if (itemGuid and not isSecretValue(itemGuid) and safeEquals(itemGuid, moGUID)) then
                        table.remove(queue, i)
                        if (holdingRetry) then
                            inspectBufferHoldUntil = 0
                            holdingRetry = false
                        end
                        if (not isCacheFresh(lib.cache[moGUID])
                                and not isInspectCoolingDown("mouseover")
                                and not exceedsLearnedRange("mouseover")
                                and isCloseEnoughToAsk("mouseover")
                                and lib:CanInspect("mouseover")) then
                            if (requestInspect("mouseover", true)) then
                                return
                            end
                        end
                        if (lib.inspectStats) then
                            lib.inspectStats.queueDrainedDrops = (lib.inspectStats.queueDrainedDrops or 0) + 1
                        end
                        break
                    end
                end
            end
        end
    end

    if (holdingRetry) then
        scheduleQueueWakeup(inspectBufferHoldUntil)
        return
    end

    -- Priority 2: Current player target.
    if (safeUnitExists("target")) then
        local guid = safeUnitGUID("target")
        if (guid and not isSecretValue(guid) and not isCacheFresh(lib.cache[guid])
                and not isInspectCoolingDown("target") and not exceedsLearnedRange("target")
                and isCloseEnoughToAsk("target") and lib:CanInspect("target")) then
            if (requestInspect("target", true)) then
                return
            end
        end
    end

    -- Priority 3: In-group members prioritized by role: Tank > Healer > DPS.
    if (type(IsInGroup) == "function" and IsInGroup()) then
        local selfGUID = safeUnitGUID("player")
        for r = 1, 4 do
            local b = roleBuckets[r]
            for k = #b, 1, -1 do b[k] = nil end
        end
        local isRaid = (type(IsInRaid) == "function" and IsInRaid())
        local tokens = isRaid and RAID_TOKENS or PARTY_TOKENS
        local count = isRaid and 40 or 4
        for i = 1, count do
            local u = tokens[i]
            if (safeUnitExists(u)) then
                local guid = safeUnitGUID(u)
                if (guid and not isSecretValue(guid) and not safeEquals(guid, selfGUID)
                        and not isCacheFresh(lib.cache[guid])
                        and not exceedsLearnedRange(u)
                        and isCloseEnoughToAsk(u)
                        and not isInspectCoolingDown(u)) then
                    local rank = getGroupUnitRolePriority(u)
                    local bucket = roleBuckets[rank]
                    bucket[#bucket + 1] = u
                end
            end
        end

        for rank = 1, 4 do
            local bucket = roleBuckets[rank]
            for j = 1, #bucket do
                local u = bucket[j]
                if (lib:CanInspect(u) and requestInspect(u, true)) then
                    return
                end
            end
        end
    end

    -- Priority 4: Queued inspects (open-world mouseovers and proximity scan candidates)
    if (#queue > 0) then
        local nowTick = type(GetTime) == "function" and GetTime() or 0
        local bgCooldownUntil = math.max(nextBackgroundInspectTime,
            (lastInteractiveInspectTime > 0) and (lastInteractiveInspectTime + HOVER_GRACE_WINDOW) or 0)
        local bgPaced = nowTick < bgCooldownUntil
        for i = #queue, 1, -1 do
            local item = queue[i]
            local guid = (type(item) == "table" and item.guid or item) --[[@as string?]]
            if (isSecretValue(guid)) then guid = nil end
            local unitHint = (type(item) == "table" and item.unit or nil) --[[@as string?]]
            ---@type string?
            local unit
            if (safeUnitExists(unitHint) and safeEquals(safeUnitGUID(unitHint), guid)) then
                unit = unitHint
            else
                unit = guid and lib:PlayerGUIDToUnitToken(guid)
            end
            local isInteractive = not isBackgroundScanUnit(unit or unitHint)
            if (bgPaced and not isInteractive) then
                if (lib.inspectStats) then
                    lib.inspectStats.bgPacedSkips = (lib.inspectStats.bgPacedSkips or 0) + 1
                end
                scheduleQueueWakeup(bgCooldownUntil)
            else
                table.remove(queue, i)
                if (unit and guid and not isSecretValue(guid) and not isCacheFresh(lib.cache[guid])
                        and isCloseEnoughToAsk(unit) and lib:CanInspect(unit)) then
                    if (requestInspect(unit, true)) then
                        return
                    end
                end
                if (lib.inspectStats) then
                    lib.inspectStats.queueDrainedDrops = (lib.inspectStats.queueDrainedDrops or 0) + 1
                end
            end
        end
    end
end

-- Arm the per-tick distance memo for exactly one synchronous tick. The body's
-- early returns are ordinary returns from inspectQueueTickImpl, so the flag is
-- always cleared here: no distance read outside a tick can ever see a cached
-- value, and each tick starts with an empty memo.
inspectQueueTick = function()
    tickActive = true
    tickDistCache = {}
    -- pcall guarantees the flag is cleared even if a client mock raises mid-tick;
    -- a stuck flag would make later non-tick callers read a stale distance.
    local ok, err = pcall(inspectQueueTickImpl)
    tickActive = false
    if (not ok) then
        -- Counted and swallowed: the tick runs inside frame event handlers
        -- and timers, where a re-raise escapes to the client error path
        -- with no counter. The flags above are already reset.
        if (lib.inspectStats) then
            lib.inspectStats.tickErrors = (lib.inspectStats.tickErrors or 0) + 1
            lib.inspectStats.lastTickError = tostring(err)
        end
    end
end

-- Proactive proximity scan: discover players in view via nameplates and enqueue
-- in-range ones, so GearScore coverage does not depend on hovering each player.
-- Candidate units that ALWAYS exist, independent of any game setting. Used as
-- the fallback pass when the nameplate walk yields nothing, so the scan is still
-- useful for a player who has friendly nameplates turned off (the default) --
-- the exact case where the nameplate pass alone would silently do nothing.
local SCAN_FALLBACK_UNITS = { "mouseover", "target", "focus" }

---@param unit string?
---@return boolean
local function scanCandidate(unit)
    if (type(unit) ~= "string") then return false end
    -- type() is NOT a secrecy test: a secret string reports "string". Nameplate
    -- and fallback tokens come straight off client frames and can be secret in an
    -- encounter, so the token is tested before any query below.
    if (not safeUnitExists(unit)) then return false end
    if (not safeUnitIsPlayer(unit)) then return false end
    if (safeUnitIsUnit(unit, "player")) then return false end
    if (isInspectCoolingDown(unit) or exceedsLearnedRange(unit)) then return false end
    -- Distance pre-filter, before the whole CanInspect chain. A target that has
    -- walked out of range is scanned here every lib.scanInterval (2s) until it is
    -- untargeted, so this is the scan-side half of the same fix.
    if (not isCloseEnoughToAsk(unit)) then
        if (lib.inspectStats) then
            lib.inspectStats.scanSkippedDistance = (lib.inspectStats.scanSkippedDistance or 0) + 1
        end
        return false
    end
    local guid = safeUnitGUID(unit)
    if (not guid or safeEquals(guid, safeUnitGUID("player"))) then return false end
    if (isCacheFresh(lib.cache and lib.cache[guid])) then return false end
    if (not lib:DoInspect(unit)) then return false end
    if (lib.inspectStats) then
        lib.inspectStats.scanEnqueued = (lib.inspectStats.scanEnqueued or 0) + 1
    end
    return true
end

-- Runs whether or not nameplates exist. Deliberately NOT gated on
-- GetNamePlates: this is what makes the feature work with friendly nameplates
-- off, which is the default on every one of the five clients.
---@return boolean
local function scanFallbackUnits()
    for i = 1, #SCAN_FALLBACK_UNITS do
        if (scanCandidate(SCAN_FALLBACK_UNITS[i])) then
            return true
        end
    end
    return false
end

local SCAN_SLICE_LIMIT = 20

---@class LibForeverInspectorNamePlate : Frame
---@field GetUnit? fun(self: Frame): string?
---@field unit? string
---@field unitToken? string
---@field namePlateUnitToken? string

---@param plate NamePlateFrame?
---@param selfGUID string?
---@return boolean hasUnit, boolean? queued
local function tryScanPlate(plate, selfGUID)
    local unit
    local p = plate --[[@as LibForeverInspectorNamePlate?]]
    if (type(p) == "table" and p) then
        if (type(p.IsForbidden) == "function") then
            local okF, forb = pcall(p.IsForbidden, p)
            if (not okF or isSecretValue(forb) or forb == true) then
                return false
            end
        end
        if (type(p.GetUnit) == "function") then
            local gok, res = pcall(p.GetUnit, p)
            if (gok) then unit = res end
        elseif (type(p.unit) == "string") then
            unit = p.unit
        elseif (type(p.unitToken) == "string") then
            unit = p.unitToken
        elseif (type(p.namePlateUnitToken) == "string") then
            unit = p.namePlateUnitToken
        end
    end
    if (type(unit) == "string" and not isSecretValue(unit) and safeUnitExists(unit)
            and safeUnitIsPlayer(unit) and (not safeUnitIsUnit(unit, "player"))) then
        local guid = safeUnitGUID(unit)
        if (guid and not safeEquals(guid, selfGUID)) then
            local cached = lib.cache and lib.cache[guid]
            local fresh = isCacheFresh(cached) and true or false
            if (not fresh and isCloseEnoughToAsk(unit) and lib:CanInspect(unit)) then
                if (doInspectInternal(unit, true)) then
                    if (lib.inspectStats) then
                        lib.inspectStats.scanEnqueued = (lib.inspectStats.scanEnqueued or 0) + 1
                    end
                    return true, true
                end
            elseif (not fresh) then
                if (lib.inspectStats) then
                    lib.inspectStats.scanSkippedDistance = (lib.inspectStats.scanSkippedDistance or 0) + 1
                end
            end
            return true, false
        end
    end
    return false, false
end

---@param plates NamePlateFrame[]
---@param startIndex integer
---@param maxSteps integer
---@param budget integer
---@return integer platesWithUnit, integer scanned, integer nextIndex
local function runScanSlice(plates, startIndex, maxSteps, budget)
    local totalPlates = #plates
    if (totalPlates > 0 and lib.inspectStats) then
        lib.inspectStats.scanTicksWithPlates = (lib.inspectStats.scanTicksWithPlates or 0) + 1
    end
    if (totalPlates == 0) then
        return 0, 0, startIndex
    end
    local selfGUID = safeUnitGUID("player")
    local platesWithUnit = 0
    local scanned = 0
    local idx = startIndex
    if (idx < 1 or idx > totalPlates) then
        idx = 1
    end
    for _ = 1, maxSteps do
        if (scanned >= budget) then break end
        local plate = plates[idx]
        local plateOk, resolved, didEnqueue = pcall(tryScanPlate, plate, selfGUID)
        if (plateOk) then
            if (resolved) then
                platesWithUnit = platesWithUnit + 1
            end
            if (didEnqueue) then
                scanned = scanned + 1
            end
        elseif (lib.inspectStats) then
            -- A raise is an ERROR, not a distance skip: count it apart so
            -- diagnostics never reports scan failures as range skips.
            lib.inspectStats.scanErrors = (lib.inspectStats.scanErrors or 0) + 1
            lib.inspectStats.lastScanError = tostring(resolved)
        end
        idx = (idx % totalPlates) + 1
    end
    return platesWithUnit, scanned, idx
end

---@return boolean
local function hasQueuedActiveMouseover()
    if (#queue == 0 or not safeUnitExists("mouseover")) then return false end
    local moGUID = safeUnitGUID("mouseover")
    if (not moGUID or isSecretValue(moGUID)) then return false end
    if (isCacheFresh(lib.cache and lib.cache[moGUID])) then return false end
    for i = 1, #queue do
        local item = queue[i] --[[@as LibForeverInspectorQueueItem|string]]
        local g = (type(item) == "table" and item.guid or item) --[[@as string?]]
        if (g and not isSecretValue(g) and safeEquals(g, moGUID)) then
            return true
        end
    end
    return false
end

---@param totalPlates integer
---@param baseBudget integer
---@return integer effBudget, integer sliceLimit, number sliceDelay, boolean crowded
local function adaptiveScanParams(totalPlates, baseBudget)
    if (totalPlates <= 25) then
        return baseBudget, SCAN_SLICE_LIMIT, 0.05, false
    elseif (totalPlates <= 40) then
        return 1, SCAN_SLICE_LIMIT, 0.08, true
    end
    return 1, SCAN_SLICE_LIMIT, 0.12, true
end

---@param remaining integer
local function scanNearbySlice(remaining)
    scanNearbyContinuePending = false
    if (not lib.scanEnabled) then return end
    if (type(InCombatLockdown) == "function" and InCombatLockdown()) then return end
    if (isBlizzardInspectActive()) then return end
    if (isHoldingRetryBuffer(uptimeSeconds())) then return end
    local nowSlice = uptimeSeconds()
    if (lastInteractiveInspectTime > 0 and (nowSlice - lastInteractiveInspectTime) < HOVER_GRACE_WINDOW) then return end
    if (inspectPendingUnit == "mouseover" or hasQueuedActiveMouseover() or #queue >= 15) then return end
    local getPlates = (_G.C_NamePlate and _G.C_NamePlate.GetNamePlates) or _G.GetNamePlates
    if (type(getPlates) ~= "function") then return end
    local ok, plates = pcall(getPlates)
    if (not ok or type(plates) ~= "table") then return end
    local totalPlates = #plates
    if (totalPlates > 0 and lib.inspectStats) then
        lib.inspectStats.scanTicksWithPlates = (lib.inspectStats.scanTicksWithPlates or 0) + 1
    end
    if (totalPlates == 0) then return end
    if (lib.inspectStats) then
        lib.inspectStats.scanTicksWithPlates = (lib.inspectStats.scanTicksWithPlates or 0) + 1
    end
    local baseBudget = type(lib.scanBudget) == "number" and lib.scanBudget or 1
    if (baseBudget < 1) then baseBudget = 1 end
    local effBudget, sliceLimit, sliceDelay, isAdaptive = adaptiveScanParams(totalPlates, baseBudget)
    if (isAdaptive and lib.inspectStats) then
        lib.inspectStats.cityAdaptiveSlices = (lib.inspectStats.cityAdaptiveSlices or 0) + 1
    end
    local step = math.min(remaining, sliceLimit)
    local cursor = type(lib._scanPlateCursor) == "number" and lib._scanPlateCursor or 1
    local _, scanned, nextCursor = runScanSlice(plates, cursor, step, effBudget)
    lib._scanPlateCursor = nextCursor
    local left = remaining - step
    if (scanned < effBudget and left > 0 and type(_G.C_Timer) == "table" and type(_G.C_Timer.After) == "function") then
        scanNearbyContinuePending = true
        _G.C_Timer.After(sliceDelay, function() scanNearbySlice(left) end)
    end
end

-- Public LibStub API (`lib.ScanNearby`) and internal ticker callback.
local function scanNearby()
    if (not lib.scanEnabled) then return end
    if (lib.inspectStats) then
        lib.inspectStats.scanTicks = (lib.inspectStats.scanTicks or 0) + 1
    end
    if (type(InCombatLockdown) == "function" and InCombatLockdown()) then return end
    if (isBlizzardInspectActive()) then
        if (lib.inspectStats) then
            lib.inspectStats.scanGuarded = (lib.inspectStats.scanGuarded or 0) + 1
        end
        return
    end
    if (isHoldingRetryBuffer(uptimeSeconds())) then return end
    local nowScan = uptimeSeconds()
    if ((lastInteractiveInspectTime > 0 and (nowScan - lastInteractiveInspectTime) < HOVER_GRACE_WINDOW)
            or inspectPendingUnit == "mouseover" or hasQueuedActiveMouseover() or #queue >= 15) then
        if (lib.inspectStats) then
            lib.inspectStats.scanGuarded = (lib.inspectStats.scanGuarded or 0) + 1
        end
        return
    end
    local getPlates = (_G.C_NamePlate and _G.C_NamePlate.GetNamePlates) or _G.GetNamePlates
    local ok, plates = false, nil
    if (type(getPlates) == "function") then
        ok, plates = pcall(getPlates)
    end
    if (not ok or type(plates) ~= "table") then
        if (scanFallbackUnits()) then
            if (lib.inspectStats) then
                lib.inspectStats.scanFallback = (lib.inspectStats.scanFallback or 0) + 1
            end
        end
        return
    end
    local baseBudget = type(lib.scanBudget) == "number" and lib.scanBudget or 1
    if (baseBudget < 1) then baseBudget = 1 end
    local totalPlates = #plates
    if (totalPlates > 0 and lib.inspectStats) then
        lib.inspectStats.scanTicksWithPlates = (lib.inspectStats.scanTicksWithPlates or 0) + 1
    end
    local effBudget, sliceLimit, sliceDelay, isAdaptive = adaptiveScanParams(totalPlates, baseBudget)
    if (isAdaptive and lib.inspectStats) then
        lib.inspectStats.cityAdaptiveSlices = (lib.inspectStats.cityAdaptiveSlices or 0) + 1
    end
    local step = math.min(totalPlates, sliceLimit)
    local cursor = type(lib._scanPlateCursor) == "number" and lib._scanPlateCursor or 1
    local platesWithUnit, scanned, nextCursor = runScanSlice(plates, cursor, step, effBudget)
    lib._scanPlateCursor = nextCursor
    -- In dense cities (#plates > SCAN_SLICE_LIMIT), time-slice remaining nameplates
    -- asynchronously instead of stalling the UI frame.
    local remaining = totalPlates - step
    if (scanned < effBudget and remaining > 0 and not scanNearbyContinuePending
            and type(_G.C_Timer) == "table" and type(_G.C_Timer.After) == "function") then
        scanNearbyContinuePending = true
        _G.C_Timer.After(sliceDelay, function() scanNearbySlice(remaining) end)
    end
    if (platesWithUnit == 0) then
        if (scanFallbackUnits()) then
            if (lib.inspectStats) then
                lib.inspectStats.scanFallback = (lib.inspectStats.scanFallback or 0) + 1
            end
        end
    end
end

-- Diagnostic status helper for UI/Companion addons without reading internal cache tables.
-- Public LibStub API consumed by companion/external addons.
---@param unitorguid string?
---@return "missing"|"backoff"|"retrying"|"incomplete"|"stale"|"fresh" status, LibForeverInspectorCacheEntry? cached
function lib:GetCacheStatus(unitorguid)
    local guid = getPlayerGUID(unitorguid)
    local cached = guid and lib.cache and lib.cache[guid] or nil
    if (not cached) then
        return "missing", nil
    end
    local now = uptimeSeconds()
    local failedUntil = tonumber(cached.failedUntil)
    if (failedUntil and failedUntil > 0 and now < failedUntil) then
        return "backoff", cached
    end
    if (cached.incomplete and cached.retryPending) then
        return "retrying", cached
    end
    if (cached.incomplete) then
        return "incomplete", cached
    end
    if (cached.stale or not cached.time or (now - cached.time) >= CACHE_REFRESH_DELAY) then
        return "stale", cached
    end
    return "fresh", cached
end

lib.scanEnabled = (lib.scanEnabled ~= false)
lib.scanBudget = lib.scanBudget or 1
lib.scanInterval = lib.scanInterval or 2.0
lib.ScanNearby = scanNearby

-- Public LibStub API consumed by companion/external addons.
---@param enabled boolean
function lib:SetScanEnabled(enabled)
    lib.scanEnabled = (enabled and true) or false
end

if (type(C_Timer) == "table" and type(C_Timer.NewTicker) == "function") then
    if (lib.queueTicker) then
        pcall(lib.queueTicker.Cancel, lib.queueTicker)
    end
    lib.queueTicker = C_Timer.NewTicker(0.5, inspectQueueTick)

    if (lib.scanTicker) then
        pcall(lib.scanTicker.Cancel, lib.scanTicker)
    end
    lib.scanTicker = C_Timer.NewTicker(lib.scanInterval, scanNearby)
end

-- The timestamp of the last COMPLETE inspection. While a retry is running this
-- is deliberately the older stamp: the data still being served is the last
-- complete snapshot, and hiding it for the length of a retry would blink the
-- GearScore/iLvl rows off and on. Freshness for request-making is isCacheFresh,
-- not this.
---@param unitorguid string?
---@return number, number
function lib:GetLastCacheTime(unitorguid)
    local guid = getPlayerGUID(unitorguid)
    if (guid and safeEquals(guid, safeUnitGUID("player"))) then
        local n = uptimeSeconds()
        return n, n
    end
    local cached = guid and lib.cache[guid]
    if (cached and cached.time) then
        return cached.time, cached.time
    end
    return 0, 0
end

-- The raw cache record for a unit/GUID, or nil. Read-only: callers must not
-- mutate the returned table. /tt diag uses this to show what is actually in the
-- cache; the old code read gearScore/avgItemLevel/specialization fields that
-- this library never writes.
---@param unitorguid string?
---@return LibForeverInspectorCacheEntry?
function lib:GetUnitData(unitorguid)
    local guid = getPlayerGUID(unitorguid)
    return guid and lib.cache[guid] or nil
end

---@param v LibForeverInspectorValue?
---@return number?
local function clonePlainNum(v)
    if (type(v) == "number" and not isSecretValue(v) and v == v and v ~= math.huge and v ~= -math.huge) then
        return v
    end
    return nil
end

---@param v LibForeverInspectorValue?
---@return string?
local function clonePlainString(v)
    if (type(v) == "string" and not isSecretValue(v) and v ~= "") then
        return v
    end
    return nil
end

---@param v LibForeverInspectorValue?
---@return (number|string)?
local function clonePlainIcon(v)
    if (isSecretValue(v)) then return nil end
    if (type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge) then
        return v
    end
    if (type(v) == "string" and v ~= "") then
        return v
    end
    return nil
end

---@param tp LibForeverInspectorValue?
---@return table<integer, number[]>?
local function cloneTalentPoints(tp)
    if (type(tp) ~= "table" or isSecretValue(tp)) then return nil end
    local out
    for g = 1, 2 do
        local grp = tp[g] --[[@as table?]]
        if (type(grp) == "table" and not isSecretValue(grp)) then
            local p1 = clonePlainNum(grp[1]) or 0
            local p2 = clonePlainNum(grp[2]) or 0
            local p3 = clonePlainNum(grp[3]) or 0
            out = out or {}
            out[g] = { p1, p2, p3 }
        end
    end
    return out
end

---@param ft LibForeverInspectorForeverTalentData?
---@return LibForeverInspectorForeverTalentData?
local function cloneForeverTalents(ft)
    if (type(ft) ~= "table" or isSecretValue(ft)) then
        return nil
    end
    local entries = ft.entries
    if (type(entries) ~= "table" or isSecretValue(entries)) then
        return nil
    end
    local entriesOut = {}
    for i = 1, math.min(#entries, 2) do
        local e = entries[i]
        if (type(e) == "table" and not isSecretValue(e)) then
            entriesOut[#entriesOut + 1] = {
                index = clonePlainNum(e.index) or i,
                name = clonePlainString(e.name),
                icon = clonePlainIcon(e.icon),
                p1 = clonePlainNum(e.p1) or 0,
                p2 = clonePlainNum(e.p2) or 0,
                p3 = clonePlainNum(e.p3) or 0,
            }
        end
    end
    if (#entriesOut == 0) then return nil end
    return {
        active = clonePlainNum(ft.active) or 1,
        entries = entriesOut,
    }
end

-- Exports a compact, secret-free, self-excluding snapshot for persistence across
-- /reload (stored inside TacoTipConfig.recentCache by TacoTip/main.lua).
---@param guid string?
---@return LibForeverInspectorRecentEntry?
function lib:ExportRecentEntry(guid)
    if (not guid or isSecretValue(guid) or type(guid) ~= "string" or not guid:find("^Player%-")) then
        return nil
    end
    local selfGUID = safeUnitGUID("player")
    if (selfGUID and safeEquals(guid, selfGUID)) then
        return nil
    end
    local cached = lib.cache[guid]
    if (type(cached) ~= "table" or cached.incomplete or type(cached.items) ~= "table") then
        return nil
    end
    if (type(cached.time) ~= "number" or cached.time == 0) then
        return nil
    end
    local epNow = epochSeconds()
    local ep = clonePlainNum(cached.savedAt)
    if (not ep or ep <= 0) then
        local monoNow = uptimeSeconds()
        if (epNow and monoNow) then
            local elapsed = monoNow - cached.time
            if (elapsed < 0) then elapsed = 0 end
            ep = epNow - elapsed
        elseif (epNow) then
            ep = epNow
        end
    end
    if (not ep or ep <= 0) then
        return nil
    end
    if (epNow and (epNow - ep) > RECENT_CACHE_TTL) then
        return nil
    end
    local cleanItems = {}
    for slot = 1, 18 do
        local link = clonePlainString(cached.items[slot])
        if (link) then
            cleanItems[slot] = link
        end
    end
    local sg
    if (type(cached.specIndexByGroup) == "table" and not isSecretValue(cached.specIndexByGroup)) then
        for g = 1, 2 do
            local idx = clonePlainNum(cached.specIndexByGroup[g])
            if (idx) then
                sg = sg or {}
                sg[g] = idx
            end
        end
    end
    local fa = (cached.faction == "Alliance" or cached.faction == "Horde") and cached.faction or nil
    local gu = (type(cached.guild) == "string" and not isSecretValue(cached.guild)) and cached.guild or nil
    return {
        t = ep,
        i = cleanItems,
        ir = clonePlainNum(cached._itemsRev) or 1,
        tp = cloneTalentPoints(cached.talentPoints),
        ag = clonePlainNum(cached.activeGroup),
        sn = clonePlainString(cached.specName),
        si = clonePlainIcon(cached.specIcon),
        sd = clonePlainNum(cached.specID),
        sx = clonePlainNum(cached.specIndex),
        sg = sg,
        ap = clonePlainNum(cached.achievements),
        ft = cloneForeverTalents(cached.foreverTalents),
        nm = clonePlainString(cached.name),
        rm = clonePlainString(cached.realm),
        cl = clonePlainString(cached.class),
        lv = clonePlainNum(cached.level),
        fa = fa,
        gu = gu,
    }
end

-- Removes invalid or expired records and trims oldest beyond maxEntries (default 128).
---@param recentTable table<string, LibForeverInspectorRecentEntry>?
---@param maxEntries integer?
---@param maxAgeSeconds number?
---@return integer
function lib:PruneAndTrimRecentTable(recentTable, maxEntries, maxAgeSeconds)
    if (type(recentTable) ~= "table") then return 0 end
    local cap = (type(maxEntries) == "number" and maxEntries > 0) and maxEntries or RECENT_CACHE_MAX_ENTRIES
    local maxAge = (type(maxAgeSeconds) == "number" and maxAgeSeconds > 0) and maxAgeSeconds or RECENT_CACHE_TTL
    local epNow = epochSeconds()
    local survivors = {}
    local removeKeys = {}
    for k, rec in pairs(recentTable) do
        local valid = (type(k) == "string" and not isSecretValue(k) and k:find("^Player%-") ~= nil
            and type(rec) == "table" and not isSecretValue(rec)
            and type(rec.t) == "number" and not isSecretValue(rec.t) and rec.t > 0
            and type(rec.i) == "table" and not isSecretValue(rec.i))
        if (valid and epNow and (epNow - rec.t) > maxAge) then
            valid = false
        end
        if (valid) then
            survivors[#survivors + 1] = { guid = k, t = rec.t }
        else
            removeKeys[#removeKeys + 1] = k
        end
    end
    for i = 1, #removeKeys do
        recentTable[removeKeys[i]] = nil
    end
    local count = #survivors
    if (count > cap) then
        ---@param a { guid: string, t: number }
        ---@param b { guid: string, t: number }
        ---@return boolean
        table.sort(survivors, function(a, b)
            if (a.t ~= b.t) then return a.t > b.t end
            return a.guid < b.guid
        end)
        for i = cap + 1, count do
            recentTable[survivors[i].guid] = nil
        end
        count = cap
    end
    return count
end

-- Hydrates lib.cache from a persisted recentTable without overwriting fresher
-- live entries. Maps epoch timestamps back onto the GetTime clock (never 0) so
-- <300s entries skip immediate re-inspects across /reload while 300s-1800s entries
-- remain scorable on hover/seeding and eligible for background refresh.
---@param recentTable table<string, LibForeverInspectorRecentEntry>?
---@param maxAgeSeconds number?
---@return integer
function lib:RestoreRecentCache(recentTable, maxAgeSeconds)
    if (type(recentTable) ~= "table") then return 0 end
    local maxAge = (type(maxAgeSeconds) == "number" and maxAgeSeconds > 0) and maxAgeSeconds or RECENT_CACHE_TTL
    lib:PruneAndTrimRecentTable(recentTable, RECENT_CACHE_MAX_ENTRIES, maxAge)

    local epNow = epochSeconds()
    local monoNow = uptimeSeconds()
    local selfGUID = safeUnitGUID("player")
    local restored = 0

    for guid, rec in pairs(recentTable) do
        if (type(guid) == "string" and not isSecretValue(guid) and (not selfGUID or not safeEquals(guid, selfGUID))) then
            local age = (epNow and type(rec.t) == "number") and math.max(0, epNow - rec.t) or 0
            if (age <= maxAge) then
                local monoTime = monoNow and (monoNow - age) or 1
                if (monoTime == 0) then
                    monoTime = -1
                end
                local existing = lib.cache[guid]
                local shouldApply = (existing == nil)
                    or (existing.incomplete and not existing.time)
                    or (type(existing.time) == "number" and existing.time < monoTime)
                if (shouldApply) then
                    local cleanItems = {}
                    for slot = 1, 18 do
                        local link = clonePlainString(rec.i[slot])
                        if (link) then
                            cleanItems[slot] = link
                        end
                    end
                    local sg
                    if (type(rec.sg) == "table" and not isSecretValue(rec.sg)) then
                        for g = 1, 2 do
                            local idx = clonePlainNum(rec.sg[g])
                            if (idx) then
                                sg = sg or {}
                                sg[g] = idx
                            end
                        end
                    end
                    -- A restored record only grows the cache when it occupies
                    -- a key that was not already present; replacing an older
                    -- or incomplete live entry leaves the count unchanged.
                    if (existing == nil) then addCacheEntryCount(1) end
                    lib.cache[guid] = {
                        items = cleanItems,
                        _itemsRev = clonePlainNum(rec.ir) or 1,
                        time = monoTime,
                        savedAt = rec.t,
                        lastAttempt = monoNow or 1,
                        talentPoints = cloneTalentPoints(rec.tp),
                        activeGroup = clonePlainNum(rec.ag),
                        specName = clonePlainString(rec.sn),
                        specIcon = clonePlainIcon(rec.si),
                        specID = clonePlainNum(rec.sd),
                        specIndex = clonePlainNum(rec.sx),
                        specIndexByGroup = sg,
                        achievements = clonePlainNum(rec.ap),
                        foreverTalents = cloneForeverTalents(rec.ft),
                        name = clonePlainString(rec.nm),
                        realm = clonePlainString(rec.rm),
                        class = clonePlainString(rec.cl),
                        level = clonePlainNum(rec.lv),
                        faction = (rec.fa == "Alliance" or rec.fa == "Horde") and rec.fa or nil,
                        guild = (type(rec.gu) == "string" and not isSecretValue(rec.gu)) and rec.gu or nil,
                    }
                    restored = restored + 1
                end
            end
        end
    end
    if (restored > 0) then
        evictCacheEntries(nil, monoNow or 0)
    end
    return restored
end

---@param unitorguid string?
---@param slot integer?
---@return table?
function lib:GetInventoryItemMixin(unitorguid, slot)
    local guid = getPlayerGUID(unitorguid)
    if (not guid or not slot) then return nil end
    local link
    if (safeEquals(guid, safeUnitGUID("player"))) then
        -- pcall'd, and looked up as a function rather than merely non-nil.
        -- Whatever the engine exposes this as, the call is not allowed to raise
        -- on the tooltip path, and the argument list must not be resolved
        -- against a declaration that takes no parameters.
        if (type(GetInventoryItemLink) == "function") then
            local ok, resolved = pcall(GetInventoryItemLink, "player", slot)
            if (ok) then
                link = resolved
            end
        end
    else
        local cached = lib.cache[guid]
        link = cached and cached.items and cached.items[slot]
        if (link and cached) then
            local mixins = cached._itemMixins
            if (mixins and mixins[slot]) then
                return mixins[slot]
            end
            local w = createItemWrapper(link)
            if (w) then
                if (not mixins) then
                    mixins = {}
                    cached._itemMixins = mixins
                end
                mixins[slot] = w
            end
            return w
        end
        return nil
    end
    if (link) then
        if (safeEquals(guid, safeUnitGUID("player")) and type(errGuard) == "table") then
            local pMixins = errGuard.playerItemMixins
            if (type(pMixins) ~= "table") then
                pMixins = {}
                errGuard.playerItemMixins = pMixins
            end
            local prev = pMixins[slot]
            if (type(prev) == "table" and prev.link == link and prev.mixin) then
                return prev.mixin
            end
            local w = createItemWrapper(link)
            if (w) then
                pMixins[slot] = { link = link, mixin = w }
            end
            return w
        end
        return createItemWrapper(link)
    end
    return nil
end

-- Returns a 1-based specialization INDEX, which is what every consumer indexes
-- lib.spec_table with. Note this is NOT the specialization ID: on the modern
-- clients the old code returned GetSpecialization() (an ID such as 71) here,
-- so lib.spec_table[class][71] was nil and the whole specialization line
-- silently disappeared on Retail and WoW Forever.
---@param unitorguid string?
---@param groupIndex integer?
---@return integer?
function lib:GetSpecialization(unitorguid, groupIndex)
    local guid = getPlayerGUID(unitorguid)
    if (not guid) then return nil end
    groupIndex = groupIndex or 1

    if (groupIndex == 2 and not hasDualSpec) then
        return nil
    end

    if (safeEquals(guid, safeUnitGUID("player"))) then
        if (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) then
            local modern = getModernSpecData("player", groupIndex)
            if (modern) then
                return modern.specIndex
            end
        end
        -- Classic family: the tab with the most points invested in this group.
        local pts = getTabPointsForGroup(false, false, groupIndex)
        local maxPts, topTab = -1, 1
        for t = 1, 3 do
            local p = pts[t] or 0
            if (p > maxPts) then
                maxPts = p
                topTab = t
            end
        end
        return topTab
    end
    local cached = lib.cache[guid]
    if (not cached) then
        -- No data for this unit yet. Return nil, NOT 1.
        --
        -- 1 means "the first specialization of its class", and the tooltip renders
        -- whatever this returns -- so every uninspected player was shown "Arms
        -- [0/0/0]" (classic family) or "Arms" (modern) as if it were known, until
        -- INSPECT_READY re-rendered with the truth. A confidently wrong spec line
        -- is worse than none: the callers already handle nil (main.lua gates the
        -- whole talents block on `if (spec1)`, and only then reads the points), and
        -- GetLocalizedSpecName beside this function returns nil for the same case.
        --
        -- The fallbacks BELOW are unchanged: a cached record that is missing a
        -- group index is a different situation -- the client answered, this unit
        -- just has nothing in that group -- and the existing defaults are right
        -- there.
        return nil
    end
    local byGroup = cached.specIndexByGroup
    if (byGroup and byGroup[groupIndex]) then
        return byGroup[groupIndex]
    end
    return cached.specIndex or 1
end

-- Engine-provided, already-localized specialization name for a unit.
-- Prefers this over the built-in English spec_table so the spec line follows
-- the client's language on Retail and WoW Forever. Returns nil on the Classic
-- family, which has no equivalent, and nil whenever the unit has no spec.
---@param unitorguid string?
---@param groupIndex integer?
---@return string?
function lib:GetLocalizedSpecName(unitorguid, groupIndex)
    local guid = getPlayerGUID(unitorguid)
    if (not guid) then return nil end
    groupIndex = groupIndex or 1

    if (safeEquals(guid, safeUnitGUID("player"))) then
        if (C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization) then
            local modern = getModernSpecData("player", groupIndex)
            if (modern) then
                return modern.specName
            end
        end
        return nil
    end
    local cached = lib.cache[guid]
    return cached and cached.specName or nil
end

-- Icon that goes with GetLocalizedSpecName, for the same reason.
---@param unitorguid string?
---@param groupIndex integer?
---@return (number|string)?
function lib:GetLocalizedSpecIcon(unitorguid, groupIndex)
    local guid = getPlayerGUID(unitorguid)
    if (not guid) then return nil end
    groupIndex = groupIndex or 1

    if (safeEquals(guid, safeUnitGUID("player"))) then
        if (C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization) then
            local modern = getModernSpecData("player", groupIndex)
            if (modern) then
                return modern.specIcon
            end
        end
        return nil
    end
    local cached = lib.cache[guid]
    return cached and cached.specIcon or nil
end

---@param class string?
---@param specIndex integer?
---@param localized boolean?
---@return string?
function lib:GetSpecializationName(class, specIndex, localized)
    if (isSecretValue(class) or isSecretValue(specIndex) or not class or not specIndex) then return nil end
    if (localized) then
        if (_G.GetSpecializationInfoForClassID) then
            local classID = CLASS_IDS[class]
            if (classID) then
                local ok, _, name = pcall(_G.GetSpecializationInfoForClassID, classID, specIndex)
                if (ok and not isSecretValue(name) and type(name) == "string" and name ~= "") then
                    return name
                end
            end
        end
        local locTable = lib.spec_table_localized and lib.spec_table_localized[class]
        if (locTable and locTable[specIndex]) then
            return locTable[specIndex]
        end
    end
    local defaultTable = lib.spec_table and lib.spec_table[class]
    if (defaultTable and defaultTable[specIndex]) then
        return defaultTable[specIndex]
    end
    return nil
end

-- Public LibStub API consumed by companion/external addons.
---@param class string?
---@param specIndex integer?
---@return (number|string)?
function lib:GetSpecializationIcon(class, specIndex)
    if (isSecretValue(class) or isSecretValue(specIndex) or not class or not specIndex) then return nil end
    if (_G.GetSpecializationInfoForClassID) then
        local classID = CLASS_IDS[class]
        if (classID) then
            local ok, _, _, _, icon = pcall(_G.GetSpecializationInfoForClassID, classID, specIndex)
            if (ok and icon) then
                return icon
            end
        end
    end
    if (lib.GetTalentInfoByClass) then
        local useMemo = (lib.GetTalentInfoByClass == defaultGetTalentInfoByClass)
        if (useMemo) then
            local classMemo = specIconByClassTab[class]
            if (classMemo) then
                local cachedIcon = classMemo[specIndex]
                if (cachedIcon ~= nil) then
                    return cachedIcon or nil
                end
            end
        end
        local bestTexture, bestTier = nil, -1
        for talentIndex = 1, 40 do
            local ok, name, iconTexture, tier, _, _, _, isExceptional = pcall(lib.GetTalentInfoByClass, lib, class,
                specIndex, talentIndex)
            if (not ok) then break end
            if (name and iconTexture) then
                if (isExceptional) then
                    bestTexture = iconTexture
                    break
                end
                if ((tier or 0) >= bestTier) then
                    bestTexture = iconTexture
                    bestTier = tier or 0
                end
            end
        end
        if (useMemo) then
            local classMemo = specIconByClassTab[class]
            if (not classMemo) then
                classMemo = {}
                specIconByClassTab[class] = classMemo
            end
            classMemo[specIndex] = bestTexture or false
        end
        if (bestTexture) then
            return bestTexture
        end
    end
    return nil
end

-- Per-specialization points spent, as three return values.
--
-- Classic family: one value per talent tab.
-- Retail / Forever: one value per specialization, from GetSpecializationInfo's
-- pointsSpent + previewPointsSpent. This used to return 0/0/0 unconditionally
-- on those two clients, because the only implementation was the talent-tab
-- loop and GetNumTalentTabs does not exist there. That also suppressed the
-- readout entirely, because formatSpecializationText hides "[p1/p2/p3]" when
-- all three are zero on a non-Classic client.
---@param unitorguid string?
---@param groupIndex integer?
---@return number, number, number
function lib:GetTalentPoints(unitorguid, groupIndex)
    local guid = getPlayerGUID(unitorguid)
    if (not guid) then return 0, 0, 0 end
    groupIndex = groupIndex or 1
    if (groupIndex == 2 and not hasDualSpec) then
        return 0, 0, 0
    end

    if (safeEquals(guid, safeUnitGUID("player"))) then
        if (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) then
            local modern = getModernSpecData("player", groupIndex)
            if (modern) then
                local pts = modern.points
                return pts[1] or 0, pts[2] or 0, pts[3] or 0
            end
        end
        local pts = getTabPointsForGroup(false, false, groupIndex)
        return pts[1] or 0, pts[2] or 0, pts[3] or 0
    end

    local cached = lib.cache[guid]
    local byGroup = cached and cached.talentPoints
    if (byGroup and type(byGroup[groupIndex]) == "table") then
        local pts = byGroup[groupIndex] --[[@as number[] ]]
        return pts[1] or 0, pts[2] or 0, pts[3] or 0
    end
    -- Flat per-tab array from a cache written before the per-group shape.
    if (byGroup and type(byGroup[1]) == "number") then
        return tonumber(byGroup[1]) or 0, tonumber(byGroup[2]) or 0, tonumber(byGroup[3]) or 0
    end
    return 0, 0, 0
end

-- Which specialization group is active. The tooltip colours the active group's
-- specialization and greys the other one, so this has to be right for inspected
-- units too -- it used to return 1 unconditionally for them, which marked
-- group 1 as active even when the inspected player was on group 2.
---@param unitorguid string?
---@return integer
function lib:GetActiveTalentGroup(unitorguid)
    local guid = getPlayerGUID(unitorguid)
    if (not guid) then return 1 end
    if (safeEquals(guid, safeUnitGUID("player"))) then
        return GetActiveSpecGroupFor(false)
    end
    local cached = lib.cache[guid]
    local g = cached and cached.activeGroup
    if (type(g) == "number" and g > 0) then
        return g
    end
    return 1
end

-- Forever / Camelot tooltip readout. Returns nil unless the client is Forever
-- and every Camelot API it needs answered, so a caller can gate the line on
-- the data itself as well as on CI:IsForever().
--
-- The player's own tooltip reads both spec groups live (when the client says
-- there are two). An inspected player's readout comes from the cache record
-- built at INSPECT_READY and carries the active group only -- the single
-- inspect trait config does not contain the inactive group.
---@param unitorguid string?
---@return LibForeverInspectorForeverTalentData?
function lib:GetForeverTalentData(unitorguid)
    if (not isForever) then return nil end
    local guid = getPlayerGUID(unitorguid)
    if (not guid) then return nil end
    if (safeEquals(guid, safeUnitGUID("player"))) then
        local active = GetActiveSpecGroupFor(false)
        local now = uptimeSeconds()
        local memo = lib.foreverPlayerTalentMemo
        if (memo and memo.active == active and (now - memo.time) < FOREVER_TALENT_MEMO_TTL) then
            return memo.data
        end
        local data = buildPlayerForeverTalents()
        lib.foreverPlayerTalentMemo = { time = now, active = active, data = data }
        return data
    end
    local cached = lib.cache[guid]
    if (cached and cached.foreverTalents) then
        return cached.foreverTalents
    end
    -- The trait config can become valid a moment after INSPECT_READY. Only
    -- retry when this GUID is the record the inspect config belongs to; a
    -- stale GUID never reads another player's config.
    if (safeEquals(lib.lastInspectGUID, guid)) then
        local unit = unitorguid
        if (not unit or type(unit) ~= "string" or string.find(unit, "Player-", 1, true) == 1) then
            unit = lib.PlayerGUIDToUnitToken and lib:PlayerGUIDToUnitToken(guid) or nil
        end
        local data = buildInspectForeverTalents(unit)
        if (data and cached) then
            cached.foreverTalents = data
        end
        return data
    end
    return nil
end

---@param unitorguid string?
---@return number?
function lib:GetTotalAchievementPoints(unitorguid)
    local guid = getPlayerGUID(unitorguid)
    if (guid and safeEquals(guid, safeUnitGUID("player")) and GetTotalAchievementPoints) then
        local okSelf, ptsSelf = pcall(GetTotalAchievementPoints)
        if (okSelf and not isSecretValue(ptsSelf) and type(ptsSelf) == "number") then
            return ptsSelf
        end
        return nil
    end
    local cached = guid and lib.cache[guid]
    if (cached and cached.achievements) then
        return cached.achievements
    end
    if (GetComparisonAchievementPoints and guid and lib.lastInspectGUID
            and safeEquals(lib.lastInspectGUID, guid)) then
        ---@type boolean, number?
        local ok, pts = pcall(GetComparisonAchievementPoints)
        if (ok and not isSecretValue(pts) and type(pts) == "number" and pts > 0) then
            return pts
        end
    end
    return nil
end
