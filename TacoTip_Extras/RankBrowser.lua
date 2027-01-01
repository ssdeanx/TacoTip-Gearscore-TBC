local _, namespace = ...

if type(namespace) ~= "table" then
    return
end

local RankBrowser = {}
namespace.RankBrowser = RankBrowser

-- Bound at file scope. TacoExtrasApplyLocale MUTATES this table rather than
-- replacing it, so the reference stays live across a language change.
--
-- The COLUMNS and SORTS tables below store locale KEYS rather than display text
-- because they are built at load time, before a language can change. Everything
-- that reads them resolves through L at render time.
local L = (_G.TACOEXTRAS_LOCALE or {}) --[[@as table<string, string>]]

---@param val TacoTipExtrasValue?
---@secret-guard val is-secret
---@return boolean
local function isSecretValue(val)
    if type(val) == "nil" then return false end
    if type(issecretvalue) == "function" then
        local ok, isSec = pcall(issecretvalue, val)
        if not ok or isSec == true then return true end
    end
    local canaccess = rawget(_G, "canaccessvalue") --[[@as function?]]
    if type(canaccess) == "function" then
        local okAccess, canAcc = pcall(canaccess, val)
        if not okAccess or canAcc == false then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Layout constants
-- ---------------------------------------------------------------------------

local NUM_ROWS = 16
local ROW_HEIGHT = 26
-- The leaderboard window is bigger than it was, at the operator's request (a
-- Classic Era test session): the window was too small for the text it carries,
-- and the list had to be scrolled to reach the players who matter.
local FRAME_WIDTH = 900
local ROW_WIDTH = 820
local ROW_LEFT = 18

-- The window's vertical layout is a STACK of BANDS, and every band owns its
-- own vertical space. The frame's height is the SUM of the bands, and the
-- band offsets are derived from that same sum by walking back up the stack --
-- so the two are the same number by construction, and a change to the frame's
-- size (or to the number of rows) can never put two bands on top of each
-- other.
--
--   title      the window title
--   filter     scope label, class filter, guild box, search box
--   stat       the summary strip: pool size, top GS, average GS
--   hint       the sort readout, on a line of its own
--   header     the column headers
--   table      the rows
--   progress   the scan progress rail and its completion line
--   footer     the standing line, Top / My Rank / Scan now
--
-- The old layout gave the sort readout a y of `rowTop() + 26`, which is the y
-- the sortable column-header buttons occupy, so it was drawn straight through
-- the header row; the stat strip sat two pixels above it, and the filter row
-- ran into the headers. Each of those was a band with no space of its own.
local BAND_TITLE    = 34
local BAND_FILTER   = 30
local BAND_STAT     = 18
local BAND_HINT     = 18
local BAND_HEADER   = 24
local BAND_PROGRESS = 32
local BAND_FOOTER   = 30
local BAND_PADDING  = 10
-- The rail that shares the progress band with the completion line that
-- appears above it when a scan ends.
local PROGRESS_BAR_HEIGHT = 12

local BRAND_R, BRAND_G, BRAND_B = 0.60, 0.46, 0.82
local MUTED_R, MUTED_G, MUTED_B = 0.62, 0.62, 0.66
local TEXT_R, TEXT_G, TEXT_B = 0.90, 0.90, 0.92

-- Always-on-top placement. Live defect on Classic Era: the browser opened
-- BEHIND the Settings menu (and its gear panel opened behind the browser).
--
-- Evidence (Gethe/wow-ui-source mirror), verified on ALL FIVE branches:
--   origin/classic_era          Interface/AddOns/Blizzard_GameMenu/Shared/GameMenuFrame.xml:4
--   origin/classic_anniversary  Interface/AddOns/Blizzard_GameMenu/Shared/GameMenuFrame.xml:4
--   origin/classic_titan        Interface/AddOns/Blizzard_GameMenu/Shared/GameMenuFrame.xml:4
--   origin/live                 Interface/AddOns/Blizzard_GameMenu/Shared/GameMenuFrame.xml:4
--   origin/forever              Interface/AddOns/Blizzard_GameMenu/Shared/GameMenuFrame.xml:7
-- each declares <Frame name="GameMenuFrame" ... toplevel="true" frameStrata="DIALOG">.
-- And:
--   origin/classic_era          Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml:4
--   origin/classic_anniversary  Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml:4
--   origin/classic_titan        Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml:4
--   origin/forever              Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml:4
--   origin/live                 Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml:4
-- each declares <Frame name="SettingsPanel" ... toplevel="true" ... frameStrata="HIGH">.
-- So the ordering chain is DIALOG < HIGH < FULLSCREEN_DIALOG < TOOLTIP: the browser
-- and its gear panel sit one strata above DIALOG (which beats both offenders)
-- while staying below TOOLTIP (row hover tooltips still render above).
--
-- Hunter L-NEW3 (traceability): the levels are headroom, not magic.
-- BROWSER_LEVEL 100 sits comfortably above any Blizzard content sharing
-- FULLSCREEN_DIALOG (mirrors the main addon's 0..100 frame-level clamp,
-- where 100 is "comfortably above the deepest Blizzard panel"); GEAR_LEVEL
-- 200 keeps the gear panel -- a CHILD of the browser -- above the browser's
-- own rows at every level the rows can take. PANEL_BACKDROP_ALPHA 0.9 is
-- the legibility choice (near-opaque dark backdrop, readable on all five
-- clients; verified in the publish re-audit trace, browser-over-Settings
-- leg). The gear panel is a CHILD of the browser (same strata, higher
-- level) so it can never slip behind the rows again.
local BROWSER_STRATA = "FULLSCREEN_DIALOG"
local BROWSER_LEVEL = 100
local GEAR_STRATA = "FULLSCREEN_DIALOG"
local GEAR_LEVEL = 200

-- Panel backdrop alpha, one value for both panels so they match exactly.
-- Browser and gear both paint Interface\DialogFrame\UI-DialogBox-Background-Dark
-- at 0.9 black: opaque-readable on all five clients.
local PANEL_BACKDROP_ALPHA = 0.9

-- The gear panel's geometry, in ONE place.
--
-- The panel's rows and the two enhancement dots on each row used to carry the
-- same arithmetic written out twice -- "-46 - (index - 1) * 22" for the row
-- and again, twelve lines below, for the dots -- and the panel's own sizes
-- were literal numbers in the middle of the construction. A change to the
-- row pitch had to be made in two places, and one of them could be missed.
--
-- Every value here is the SAME number the literals were. This is a rename, not
-- a redraw: the panel is pixel-identical.
local GEAR_PANEL_WIDTH = 400
local GEAR_PANEL_HEIGHT = 470

-- The row block: left inset from the panel's left edge, the first row's
-- distance DOWN from the panel's top edge, and the pitch between rows.
local GEAR_ROW_LEFT = 18
local GEAR_ROW_TOP = 46
local GEAR_ROW_STEP = 22
local GEAR_ROW_WIDTH = 318
local GEAR_ICON_SIZE = 16

-- The two enhancement dots on each row (enchant, then sockets): their x
-- offsets from the panel's left edge, their size, and how far they hang
-- BELOW the row they belong to.
local GEAR_DOT_ENCHANT_X = 344
local GEAR_DOT_SOCKET_X = 356
local GEAR_DOT_SIZE = 8
local GEAR_DOT_DROP = 7

-- The note under the rows.
local GEAR_NOTE_WIDTH = 360
local GEAR_NOTE_LEFT = 18
local GEAR_NOTE_BOTTOM = 16

-- The y of a slot row, relative to the panel's top edge (negative is DOWN).
--
-- ONE function for the rows and the dots, so the two can never disagree about
-- where a row is.
---@param index integer
---@return integer
local function gearRowTop(index)
    return -(GEAR_ROW_TOP + (index - 1) * GEAR_ROW_STEP)
end

-- Column geometry, shared by the row renderer and the header strip so the two
-- can never drift apart. x is the offset from the row's left edge; numeric
-- columns are LEFT-anchored with a RIGHT justify so their digits line up.
-- Columns. `label` is a LOCALE KEY and `fallback` is the English text.
--
-- The key alone is not enough: `L[key] or key` renders the literal string
-- "LB_COL_GS" when the locale table is missing, which is exactly what a test
-- harness that loads this file without Locale/ gets. The fallback keeps the
-- header readable in that case and in game.
local COLUMNS = {
    { key = "rank",  x = 8,   width = 32,  justify = "LEFT",  label = "LB_COL_RANK",      fallback = "RANK",      template = "GameFontHighlightSmall" },
    { key = "name",  x = 64,  width = 148, justify = "LEFT",  label = "LB_COL_PLAYER",    fallback = "PLAYER",    template = "GameFontNormal" },
    { key = "guild", x = 218, width = 144, justify = "LEFT",  label = "LB_GUILD",         headerText = "GUILD",   fallback = "GUILD",     template = "GameFontHighlightSmall" },
    { key = "spec",  x = 388, width = 120, justify = "LEFT",  label = "LB_COL_CLASS",     headerText = "CLASS",   fallback = "CLASS",     template = "GameFontHighlightSmall" },
    { key = "level", x = 514, width = 36,  justify = "RIGHT", label = "LB_COL_LEVEL",     fallback = "LEVEL",     template = "GameFontHighlightSmall" },
    { key = "gs",    x = 556, width = 70,  justify = "RIGHT", label = "LB_COL_GS",        fallback = "GEARSCORE", template = "GameFontHighlight" },
    { key = "ilvl",  x = 632, width = 56,  justify = "RIGHT", label = "LB_COL_ILVL",      fallback = "iLVL",      template = "GameFontHighlightSmall" },
    { key = "seen",  x = 694, width = 82,  justify = "RIGHT", label = "LB_COL_LASTSEEN",  fallback = "LAST SEEN", template = "GameFontDisableSmall" },
}

-- Column lookup by key, so the row's ICONS are placed relative to the column
-- they belong to instead of to a hardcoded offset.
--
-- The spec icon used to be anchored 246px from the row's left edge while the
-- spec TEXT began at 232 -- so the icon was drawn ON TOP of the first
-- characters of the spec name. Deriving the icon's anchor from the column
-- table makes that overlap impossible, and keeps it impossible when the
-- columns are resized again.
local COLUMN_BY_KEY = {}
for _, col in ipairs(COLUMNS) do
    COLUMN_BY_KEY[col.key] = col
end

-- The gap between a column's text and the icon that belongs to it.
local ICON_GAP = 8

local CLASS_COLORS = {
    ["WARRIOR"] = { 0.78, 0.61, 0.43 },
    ["PALADIN"] = { 0.96, 0.55, 0.73 },
    ["HUNTER"] = { 0.67, 0.83, 0.45 },
    ["ROGUE"] = { 1.00, 0.96, 0.41 },
    ["PRIEST"] = { 1.00, 1.00, 1.00 },
    ["DEATHKNIGHT"] = { 0.77, 0.12, 0.23 },
    ["SHAMAN"] = { 0.00, 0.44, 0.87 },
    ["MAGE"] = { 0.41, 0.80, 0.94 },
    ["WARLOCK"] = { 0.58, 0.51, 0.79 },
    ["MONK"] = { 0.00, 1.00, 0.59 },
    ["DRUID"] = { 1.00, 0.49, 0.04 },
    ["DEMONHUNTER"] = { 0.64, 0.19, 0.79 },
    ["EVOKER"] = { 0.20, 0.58, 0.50 },
}
local DEFAULT_CLASS_COLOR = { 0.80, 0.80, 0.80 }

-- Fixed, deterministic class order for the filter dropdown so the list never
-- depends on whatever happens to be in the database.
local CLASS_ORDER = {
    "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
    "SHAMAN", "MAGE", "WARLOCK", "DRUID",
    "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER",
}

-- The leaderboard is whole-realm: there is no faction scope, so `currentTab`
-- is gone. Filtering is by class, by search text, and (Stage 3) by guild
-- substring -- all three compose in RankDB.GetLeaderboard.
local currentClass = "ALL"
local currentSearch = ""
local currentGuild = ""

local jumpToPlayerPending = false

local rankFrame = nil
local escapeFrame = nil
local rowFrames = {}
local tabHighlight = nil
local classFilterButton = nil
local emptyStateText = nil
local sortHint = nil
local statStrip = nil -- W6 summary strip (realm-at-a-glance header)

-- Stage 5 layout inputs, resolved once per CreateUI so the inset math is
-- parameterized in exactly one place (W10 chrome + W11 density):
-- `currentRowHeight` is 26 compact / 32 comfortable; `chromePad` is 28 under
-- ButtonFrameTemplate (title band) and 0 on the fallback DialogFrame build.
local currentRowHeight = ROW_HEIGHT
local chromePad = 0

-- The band tops, as distances DOWN from the top of the content area. Filled
-- in by CreateUI from layoutBands; the accessors below read them.
--
-- The content area starts BELOW the chrome band (the template's own title),
-- so every accessor subtracts chromePad to get a frame-relative y.
local bandTitle = 0
local bandFilter = 0
local bandStat = 0
local bandHint = 0
local bandHeader = 0
local bandTable = 0
-- The frame's own title, when the chrome template provides one, and the
-- table band's height (the rows, exactly). Filled in by applyBandLayout.
local providedTitle = nil
local templateTitle = false
local tableBandHeight = 0

-- W7 fresh-row session clock (epoch, GetServerTime-style guarded read like
-- RankDB). Rows stamped at or after the browser opened tick; everything older
-- renders exactly as before. 0 means "no session yet" and ticks nothing.
-- Hunter L-NEW5: independent of the unit tooltip's tooltipSessionStart
-- (Tooltips.lua) by design -- each surface defines "this session" as its own
-- first successful guarded GetServerTime read (here at browser open via
-- markSessionStart, there at tooltip-surface Initialize). Same server epoch,
-- same 0-means-none convention; staleness is always relative to the surface
-- that renders it.
local browserSessionStart = 0

-- W5 debounce: one scheduled flush per keystroke burst, not one render per
-- keystroke. False while no flush is scheduled; without C_Timer the search
-- renders synchronously, exactly as before.
local searchFlushPending = false

-- W9 keyboard focus: the focused ENTRY (identity, never a row index -- the
-- index-based handler is the exact bug the click handler avoids) plus the last
-- rendered view it is anchored against.
local lastView = {}
---@type table<string, number>?
local lastGsRanks = nil
local focusedEntry = nil

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

-- Widget-method probe that stays silent on the offline harness.
--
-- load_test counts every __index miss as a "widget-method miss" signal, so
-- probing `frame.SomeMethod` directly on a client that lacks it records a
-- miss even when the probe is the correct guarded behaviour. rawget skips
-- __index on table mocks (no miss, no metamethod) and raises on userdata
-- (real frames) -- where the guarded direct read below then applies. Plain
-- tables without the key (the focused harness) simply lack it.
---@param obj table?
---@param name string?
---@return function?
local function widgetMethod(obj, name)
    if type(obj) ~= "table" or type(name) ~= "string" or name == "" then
        return nil
    end
    ---@type boolean, function?
    local okRaw, method = pcall(rawget, obj, name)
    if okRaw then
        if type(method) == "function" then
            return method --[[@as function]]
        end
        return nil
    end
    ---@type boolean, function?
    local okIdx, direct = pcall(function() return obj[name] end)
    if okIdx and type(direct) == "function" then
        return direct --[[@as function]]
    end
    return nil
end

---@return integer
local function rowHeight()
    return currentRowHeight
end

-- Raise a top-level window above the Blizzard settings surfaces (item: browser
-- behind Settings menu). Guarded per call like the rest of this file: a
-- client lacking one method still gets the others, never a raise.
---@param frame Frame?
---@param strata string
---@param level integer
local function applyTopmost(frame, strata, level)
    if type(frame) ~= "table" then
        return
    end
    if type(frame.SetFrameStrata) == "function" then
        pcall(frame.SetFrameStrata, frame, strata)
    end
    if type(frame.SetFrameLevel) == "function" then
        pcall(frame.SetFrameLevel, frame, level)
    end
    if type(frame.SetToplevel) == "function" then
        pcall(frame.SetToplevel, frame, true)
    end
end

-- Lay the bands out inside a content area of the given height, and return the
-- band tops as distances DOWN from the top of that area.
--
-- The tops are derived from the height by walking UP the same stack the
-- height was summed from, so the two are the same number by construction:
-- no band can be given space another band already has.
--
-- `rowsBandHeight` is the table band's own height -- the rows, exactly --
-- and `titleBandHeight` is zero when the frame's chrome already provides the
-- title, so the title band is not paid for twice.
---@param contentHeight number
---@param rowsBandHeight number
---@param titleBandHeight number
---@return table<string, number>
local function layoutBands(contentHeight, rowsBandHeight, titleBandHeight)
    local tops = {}
    local cursor = contentHeight - BAND_PADDING
    ---@param bandHeight number
    ---@return number
    local function take(bandHeight)
        cursor = cursor - bandHeight
        return cursor
    end
    tops.footer = take(BAND_FOOTER)
    tops.progress = take(BAND_PROGRESS)
    tops.table = take(rowsBandHeight)
    tops.header = take(BAND_HEADER)
    tops.hint = take(BAND_HINT)
    tops.stat = take(BAND_STAT)
    tops.filter = take(BAND_FILTER)
    tops.title = take(titleBandHeight)
    return tops
end

-- Size the frame and place the bands.
--
-- Its own function rather than a block inside CreateUI: Lua 5.1 caps a
-- function at 60 upvalues and CreateUI is already at the ceiling, so the
-- layout arithmetic lives here instead of in the caller.
---@param frame Frame
local function applyBandLayout(frame)
    local title = rawget(_G, "TacoTipRankFrameTitleText") --[[@as FontString?]]
    local hasTemplateTitle = type(title) == "table"
        and type(title.SetText) == "function"
    -- The title band is only paid for when this add-on draws the title
    -- itself; the template's own title already owns the chrome band.
    local titleBandHeight = hasTemplateTitle and 0 or BAND_TITLE
    local rowsBandHeight = NUM_ROWS * currentRowHeight
    local contentHeight = titleBandHeight + BAND_FILTER + BAND_STAT + BAND_HINT
        + BAND_HEADER + rowsBandHeight + BAND_PROGRESS + BAND_FOOTER
        + BAND_PADDING
    local tops = layoutBands(contentHeight, rowsBandHeight, titleBandHeight)
    bandTitle, bandFilter, bandStat = tops.title, tops.filter, tops.stat
    bandHint, bandHeader, bandTable = tops.hint, tops.header, tops.table
    frame:SetSize(FRAME_WIDTH, chromePad + contentHeight)
    providedTitle = title
    templateTitle = hasTemplateTitle
    tableBandHeight = rowsBandHeight
end

-- The height of the window's own title band, in pixels.
--
-- Read-only accessor for the harness. Read-only, no display or behaviour
-- change. It exists so the harness can pin the one property that decides
-- whether the title band is paid for at all: 0 when the client's own
-- ButtonFrameTemplate title is present (the template already owns the chrome
-- band, so the add-on draws no title of its own), and BAND_TITLE when the
-- add-on has to draw the title itself.
---@return integer
function RankBrowser.GetTitleBandHeight()
    return templateTitle and 0 or BAND_TITLE
end

-- The frame-relative y of a band top. The content area starts BELOW the
-- chrome band (the template's own title), so every accessor adds chromePad to
-- the distance and negates it.
---@param distanceDown number
---@return number
local function bandY(distanceDown)
    return -(distanceDown + chromePad)
end

---@return number
local function titleTop()
    return bandY(bandTitle)
end

---@return number
local function rowTop()
    return bandY(bandTable)
end

---@return number
local function controlTop()
    return bandY(bandFilter)
end

-- The stat strip's band.
---@return number
local function statTop()
    return bandY(bandStat)
end

-- The sort readout's OWN band. Separate from the stat strip above it and from
-- the column headers below it, so it can never be drawn on either.
---@return number
local function hintTop()
    return bandY(bandHint)
end

---@return number
local function headerTop()
    return bandY(bandHeader)
end

-- The bands that are anchored to the frame's BOTTOM edge, read from the other
-- end of the same stack. Each is a distance UP from the frame's bottom.
---@return number
local function footerBottom()
    return BAND_PADDING
end

---@return number
local function progressBottom()
    return BAND_PADDING + BAND_FOOTER
end

---@return number
local function tableBottom()
    return BAND_PADDING + BAND_FOOTER + BAND_PROGRESS
end

--- Mark session start for leaderboard metrics.
local function markSessionStart()
    local clock = rawget(_G, "GetServerTime") --[[@as function?]]
    if type(clock) == "function" then
        local okClock, nowClock = pcall(clock)
        if okClock and type(nowClock) == "number" then
            browserSessionStart = nowClock
            return
        end
    end
    browserSessionStart = 0
end

-- The leaderboard's OWN colour rules.
--
-- The CHAIN lives in Core (Core.GetClassColor) so this row, the unit tooltip
-- and the character/inspect frame cannot drift apart about WHERE a colour
-- comes from. What stays here is the leaderboard's own two rules, and they
-- are deliberately NOT the tooltip's:
--
--   * PERMISSIVE_COLOR accepts any three NUMBERS. The tooltip and the frame
--     range-check a community colour and refuse one outside 0..1; the
--     leaderboard has always taken a community colour at its word.
--   * the fallback is the leaderboard's OWN 13-entry table above, then the
--     neutral default. A class the CLIENT's own colour tables do not carry
--     therefore reads the leaderboard's own colour here, where the tooltip
--     reads neutral grey.
--
-- Both are preserved exactly. This is a refactor, not a behaviour change.
---@param red TacoTipExtrasValue?
---@param green TacoTipExtrasValue?
---@param blue TacoTipExtrasValue?
---@return boolean
local PERMISSIVE_COLOR = function(red, green, blue)
    return type(red) == "number"
        and type(green) == "number"
        and type(blue) == "number"
end

---@param class string?
---@return number[]
local function getClassColor(class)
    local core = namespace.Core
    if type(core) == "table"
        and type(core.GetClassColor) == "function" then
        local red, green, blue = core.GetClassColor(class, {
            accept = PERMISSIVE_COLOR,
        })
        if PERMISSIVE_COLOR(red, green, blue) then
            return { red, green, blue }
        end
    end
    -- Core owns the chain; the fallback below is the leaderboard's own.
    return (class and CLASS_COLORS[class]) or DEFAULT_CLASS_COLOR
end

-- Numeric class id back to the file token, the inverse of Scanner's
-- CLASS_IDS. The wire carries classID (canonical, language-independent), so
-- render prefers it and falls back to the stored string for legacy rows.
-- Static pure Lua: no client API, no branching, identical on all five.
local CLASS_FILE_BY_ID = {
    [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE",
    [5] = "PRIEST", [6] = "DEATHKNIGHT", [7] = "SHAMAN", [8] = "MAGE",
    [9] = "WARLOCK", [10] = "MONK", [11] = "DRUID", [12] = "DEMONHUNTER",
    [13] = "EVOKER",
}

---@param entry table?
---@return string
local function classTokenOf(entry)
    if type(entry) == "table" then
        local id = tonumber(entry.classID)
        if id and CLASS_FILE_BY_ID[id] then
            return CLASS_FILE_BY_ID[id]
        end
        local stored = entry.class --[[@as string?]]
        if type(stored) == "string" and not isSecretValue(stored) then
            if stored ~= "" then
                return stored
            end
        end
    end
    return "UNKNOWN"
end

-- Class atlas at render (W2): resolved through the client's GetClassAtlas,
-- never stored, never synced. Nil when the client cannot resolve (or has no
-- such API) -- the callers degrade to the class-colour-bar-only look.
---@param classToken string?
---@return string?
local function classAtlasOf(classToken)
    if type(classToken) ~= "string"
        or isSecretValue(classToken)
        or classToken == ""
        or classToken == "UNKNOWN" then
        return nil
    end
    local getAtlas = rawget(_G, "GetClassAtlas") --[[@as function?]]
    if type(getAtlas) ~= "function" then
        return nil
    end
    local ok, atlas = pcall(getAtlas, classToken)
    if ok and type(atlas) == "string"
        and not isSecretValue(atlas)
        and atlas ~= "" then
        return atlas --[[@as string]]
    end
    return nil
end

-- Localized class display name from classID or stored class token.
---@param entry table?
---@return string
local function classDisplayOf(entry)
    local token = classTokenOf(entry)
    if token == "UNKNOWN" then
        return ""
    end
    local clsLocal = L["CLASS_" .. token]
    if type(clsLocal) == "string" and clsLocal ~= "" then
        return clsLocal --[[@as string]]
    end
    local male = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE") --[[@as table<string, string>?]]
    if type(male) == "table" and type(male[token]) == "string" and male[token] ~= "" then
        return male[token] --[[@as string]]
    end
    local female = rawget(_G, "LOCALIZED_CLASS_NAMES_FEMALE") --[[@as table<string, string>?]]
    if type(female) == "table" and type(female[token]) == "string" and female[token] ~= "" then
        return female[token] --[[@as string]]
    end
    return token
end

-- PvP snapshot display (Stage 3, advisory only, muted like all advisory data).
--
-- Retail/Forever never render synced PvP: their wire rule is both fields 0
-- always, so a nonzero value there is never inspected data. The family split is
-- Core's (`Core.UsesModernPvPSurface` -- identity first, rated-BG capability
-- only as the fallback), the same single implementation the scanner uses; a
-- classic client that exposes the modern API as a stub must not look modern,
-- or the honor rank silently disappears. Era/TBC/Wrath render the honor rank
-- name (engine-localized via GetPVPRankInfo, raw number when the API is absent)
-- and the raw arena best. The local player's own rating is never shown: there is
-- no verified data to show (no self-rating display; the wire rule stands
-- regardless).
---@return boolean
local function modernPvPSurface()
    local core = namespace.Core
    if type(core) == "table"
        and type(core.UsesModernPvPSurface) == "function" then
        return core.UsesModernPvPSurface() == true
    end
    local paperDoll = rawget(_G, "C_PaperDollInfo") --[[@as table?]]
    return type(paperDoll) == "table"
        and type(paperDoll.GetInspectRatedBGData) == "function"
end

---@param entry table?
---@return string?, string?
local function pvpLinesOf(entry)
    if type(entry) ~= "table" then
        return nil, nil
    end
    if modernPvPSurface() then
        return nil, nil
    end
    local rankLine, arenaLine = nil, nil
    local pvpRank = tonumber(entry.pvpRank)
    if pvpRank and pvpRank > 0 then
        local name = nil --[[@as string?]]
        local byRank = rawget(_G, "GetPVPRankInfo") --[[@as function?]]
        if type(byRank) == "function" then
            local ok, rankName = pcall(byRank, pvpRank)
            if ok and type(rankName) == "string" and rankName ~= "" then
                name = rankName --[[@as string]]
            end
        end
        rankLine = string.format(L["LB_TIP_PVP_RANK"] or "PvP rank: %s",
            name or tostring(pvpRank))
    end
    local arena = tonumber(entry.arena)
    if arena and arena > 0 then
        arenaLine = string.format(L["LB_TIP_ARENA"] or "Arena best: %d", arena)
    end
    return rankLine, arenaLine
end

---@param timestamp number?
---@return string
local function formatRelativeTime(timestamp)
    if not timestamp or timestamp <= 0 then return L["TIME_UNKNOWN"] or "Unknown" end
    local now = 0
    if type(_G.GetServerTime) == "function" then
        local okT, serverNow = pcall(_G.GetServerTime)
        if okT and type(serverNow) == "number" and not isSecretValue(serverNow) then
            now = serverNow
        end
    end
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

-- Colour by where the value sits in the CURRENT view, not by its raw number.
-- A raw GearScore has no absolute meaning across clients -- 450 is excellent on
-- Classic Era and ordinary on Retail -- so the best score in view is the 1.0
-- end of the scale. `best` is supplied by the renderer; without it there is
-- nothing to compare against and the value stays muted.
local viewBestGS = 0
local viewBestILVL = 0
local viewTotal = 0

---@param score number?
---@param best number?
---@return number, number, number
local function getGSQualityColor(score, best)
    -- Absolute first: the tooltip grades through TT_GS:GetQuality (Era 200,
    -- TBC 400, Titanforge/Retail 1000 -- main-addon owned, never reimplemented
    -- here), so the browser asks the same source through the adapter and the
    -- two can never drift apart again. Hand derivation for the reported case:
    -- 1400 in the Era 200 domain is (1200, 1400], i.e. the 7th band, Artifact
    -- (0.92, 0.10, 0.10) -- not the shared-1000 Common white, and not the old
    -- relative-view purple. Without an adapter (offline harness, incompatible
    -- TacoTip) the relative view-best scale below is the fallback, so every
    -- existing offline fixture renders exactly as before.
    local adapter = namespace.TacoTipAdapter
    if type(adapter) == "table"
        and type(adapter.GetEquipmentScoreColor) == "function" then
        local ok, r, g, b = pcall(adapter.GetEquipmentScoreColor, score)
        if ok and r and g and b then
            return r, g, b
        end
    end
    local scoring = namespace.Scoring
    local value, top = tonumber(score), tonumber(best)
    if scoring and type(scoring.QualityColor) == "function"
        and value and top and top > 0 and value > 0 then
        local fraction = value / top
        if fraction > 1 then fraction = 1 end
        local r, g, b = scoring.QualityColor(fraction)
        if r and g and b then
            return r, g, b
        end
    end
    return 0.62, 0.62, 0.62
end

-- The `#` column. The scale itself lives in Scoring.RankColor so the leaderboard
-- and the tooltip rank line cannot drift apart again; all this adds is the muted
-- fallback for a standing the database cannot answer.
---@param index integer?
---@param total integer?
---@return number, number, number
local function getRankColor(index, total)
    local scoring = namespace.Scoring
    if scoring and type(scoring.RankColor) == "function" then
        local r, g, b = scoring.RankColor(index, total)
        if r and g and b then
            return r, g, b
        end
    end
    return MUTED_R, MUTED_G, MUTED_B
end

---@return string?
local function getPlayerGUID()
    local unitGUID = _G.UnitGUID
    if type(unitGUID) ~= "function" then
        return nil
    end
    local ok, guid = pcall(unitGUID, "player")
    -- Secret first: `~= ""` on a secret string is a comparison and raises.
    -- UnitGUID's result is nilable and may be secret, so both are rejected
    -- before the emptiness test runs.
    if not ok or type(guid) ~= "string" or isSecretValue(guid) then
        return nil
    end
    if guid ~= "" then
        return guid
    end
    return nil
end

-- Locate the player's row in the CURRENT view. Used by the jump logic and by
-- "My Rank"; the GearScore rank map is authoritative for the `#` column.
---@param data table[]?
---@return integer?
local function findPlayerRowIndex(data)
    local myGUID = getPlayerGUID()
    if not myGUID or type(data) ~= "table" then return nil end
    for i = 1, #data do
        local entry = data[i]
        if type(entry) == "table" and entry.guid == myGUID then
            return i
        end
    end
    return nil
end

---@param totalCount integer?
---@return integer
local function getMaxOffset(totalCount)
    return math.max(0, (totalCount or 0) - NUM_ROWS)
end

-- Move the FauxScrollFrame to a row offset and move its scrollbar thumb with it.
--
-- FauxScrollFrame_SetOffset only assigns frame.offset; it does NOT touch the
-- thumb, and FauxScrollFrame_Update reads the thumb, not frame.offset. Setting
-- offset alone therefore moves the rows while leaving the scrollbar at the top
-- -- visible desync. FauxScrollFrame_OnVerticalScroll is the only documented
-- path that writes both (scrollbar value + frame.offset), so use it.
---@class TacoTipExtrasScrollFrame : ScrollFrame
---@field offset? integer

---@param scrollFrame TacoTipExtrasScrollFrame?
---@param offset integer
local function scrollToOffset(scrollFrame, offset)
    if not scrollFrame then return end
    if type(_G.FauxScrollFrame_OnVerticalScroll) == "function" then
        pcall(_G.FauxScrollFrame_OnVerticalScroll, scrollFrame, offset * rowHeight(), rowHeight(), nil)
    else
        scrollFrame.offset = offset
    end
end

-- ---------------------------------------------------------------------------
-- Sorting
-- ---------------------------------------------------------------------------
--
-- The `#` column is ALWAYS the GearScore rank, whatever the list is sorted by.
-- That is deliberate: a leaderboard whose rank numbers reorder the moment you
-- sort by iLvl reads as though standing itself had changed. So the display
-- order is chosen here, and a GearScore-rank lookup is built alongside it.
local SORTS = {
    gs = "SORT_GS_DESC",
    ilvl = "SORT_ILVL_DESC",
    level = "SORT_LEVEL_DESC",
    seen = "SORT_SEEN_DESC",
}
local SORTABLE_COLUMNS = { "gs", "ilvl", "level", "seen" }
-- `sortAsc` is the DIRECTION half of the sort state (A2/G2). Clicking a
-- different column resets it to that column's default -- descending, the order
-- every column ships with; clicking the ACTIVE column flips it. The `#` column
-- is unaffected either way: it is always the GearScore rank, never a position.
local currentSort = "gs"
local sortAsc = false

-- UTF-8 triangles, spelled as bytes because Lua 5.1 has no \u{} escapes.
local ARROW_DOWN = "\226\150\188"
local ARROW_UP = "\226\150\178"

-- Sort a copy of `data` for one column in one direction.
--
-- Each column's ordering is written ONCE as a signed difference on the
-- descending ("bigger first") axis, so `asc` reverses the list with a single
-- comparison flip instead of a second set of inverted comparators. The name
-- tie-break stays alphabetical in BOTH directions -- reversing it would make
-- equal-score rows swap places when the player flips direction, which reads
-- as jitter rather than as a reversal. An unknown `mode` returns the copy
-- unsorted, exactly as the old fall-through did.
---@param data TacoTipExtrasRankRecord[]
---@param mode string?
---@param asc boolean?
---@return TacoTipExtrasRankRecord[]
local function sortEntries(data, mode, asc)
    local arr = {}
    for i = 1, #data do
        arr[i] = data[i]
    end
    if mode ~= "gs" and mode ~= "ilvl" and mode ~= "level" and mode ~= "seen" then
        return arr
    end

    -- Returns the descending-axis difference, or nil when the sortable keys
    -- tie and only the name decides.
    ---@param a TacoTipExtrasRankRecord
    ---@param b TacoTipExtrasRankRecord
    ---@return number?
    local function compare(a, b)
        local ka, kb
        if mode == "ilvl" then
            ka, kb = a.ilvl or 0, b.ilvl or 0
            if ka ~= kb then return kb - ka end
            ka, kb = a.gs or 0, b.gs or 0
            if ka ~= kb then return kb - ka end
        elseif mode == "level" then
            ka, kb = a.level or 0, b.level or 0
            if ka ~= kb then return kb - ka end
            ka, kb = a.gs or 0, b.gs or 0
            if ka ~= kb then return kb - ka end
        elseif mode == "seen" then
            ka, kb = a.timestamp or 0, b.timestamp or 0
            if ka ~= kb then return kb - ka end
            ka, kb = a.gs or 0, b.gs or 0
            if ka ~= kb then return kb - ka end
        else
            ka, kb = a.gs or 0, b.gs or 0
            if ka ~= kb then return kb - ka end
            ka, kb = a.ilvl or 0, b.ilvl or 0
            if ka ~= kb then return kb - ka end
        end
        return nil
    end

    ---@param a TacoTipExtrasRankRecord
    ---@param b TacoTipExtrasRankRecord
    ---@return boolean
    table.sort(arr, function(a, b)
        local d = compare(a, b)
        if d == nil then
            local an, bn = a.name or "", b.name or ""
            if an == bn then return false end
            return an < bn
        end
        if asc then return d > 0 end
        return d < 0
    end)
    return arr
end

-- guid -> GearScore rank within the current filter set.
--
-- Always DESCENDING -- rank 1 is the highest GearScore -- whatever direction
-- the display list currently happens to face (`sortAsc` never reaches here).
---@param data TacoTipExtrasRankRecord[]
---@return table<string, integer>
local function buildGearScoreRanks(data)
    local isSorted = true
    for i = 1, #data - 1 do
        local a, b = data[i], data[i + 1]
        local aGS = tonumber(a and a.gs) or 0
        local bGS = tonumber(b and b.gs) or 0
        if aGS < bGS then
            isSorted = false
            break
        end
    end
    local byGS = isSorted and data or sortEntries(data, "gs", false)
    local ranks = {}
    for i = 1, #byGS do
        local guid = byGS[i].guid
        if guid and ranks[guid] == nil then
            ranks[guid] = i
        end
    end
    return ranks
end

-- ---------------------------------------------------------------------------
-- Row tooltip
-- ---------------------------------------------------------------------------

-- Hunter M-NEW6: row-tooltip record failures were swallowed mid-card (a
-- non-numeric entry field raises string.format OUTSIDE the per-line pcalls,
-- truncating the hover with no diag). Validated once BEFORE ClearLines: a
-- corrupt entry counts here and returns with the tooltip untouched instead
-- of clearing the card and then raising halfway. Surfaced in
-- GetDebugState below; the valid path is byte-identical.
local rowTooltipErrors = 0
local lastRowTooltipError = nil
---@param err TacoTipExtrasValue?
local function noteRowTooltipError(err)
    rowTooltipErrors = rowTooltipErrors + 1
    lastRowTooltipError = tostring(err)
end

-- Debug accessor for the M-NEW6 counter above (debug ONLY). Read-only: no
-- display or behaviour change.
---@return { rowTooltipErrors: integer, lastRowTooltipError: string? }
function RankBrowser.GetDebugState()
    return {
        rowTooltipErrors = rowTooltipErrors,
        lastRowTooltipError = lastRowTooltipError,
    }
end

-- A leaderboard row is deliberately terse: six narrow columns have no room for
-- spec, quality label and standing all at once. Hover carries the detail.
--
-- The shared GameTooltip is safe here: Tooltips.lua's OnUpdate poll returns
-- early when the tooltip has no unit, and nothing below ever sets one.
---@param row TacoTipExtrasRankRow
---@param entry TacoTipExtrasRankRecord
local function showRowTooltip(row, entry)
    local tip = _G.GameTooltip
    if not row or not entry or type(tip) ~= "table" or type(tip.SetOwner) ~= "function" then
        return
    end

    -- Hunter M-NEW6: validate numerics once, BEFORE ClearLines (see above).
    -- nil means "unknown" and renders as 0 below; a non-numeric non-nil
    -- value would raise string.format mid-card.
    if ((entry.gs ~= nil and type(entry.gs) ~= "number")
            or (entry.ilvl ~= nil and type(entry.ilvl) ~= "number")
            or (entry.timestamp ~= nil and type(entry.timestamp) ~= "number")
            or (row.gsRank ~= nil and type(row.gsRank) ~= "number")) then
        noteRowTooltipError("non-numeric row-tooltip field")
        return
    end

    local c = getClassColor(classTokenOf(entry))
    pcall(tip.SetOwner, tip, row, "ANCHOR_RIGHT")
    if type(tip.ClearLines) == "function" then
        pcall(tip.ClearLines, tip)
    end

    ---@param text string?
    ---@param r number?
    ---@param g number?
    ---@param b number?
    local function add(text, r, g, b)
        if text then
            pcall(tip.AddLine, tip, text, r, g, b)
        end
    end

    add(entry.name or L["LB_TIP_UNKNOWN"], c[1], c[2], c[3])

    local classLabel = classDisplayOf(entry)
    if classLabel ~= "" then
        add(classLabel, c[1], c[2], c[3])
    else
        add(L["LB_TIP_UNKNOWN"], MUTED_R, MUTED_G, MUTED_B)
    end

    -- Guild renders as its own muted line when known. "" is
    -- unguilded-or-unknown and renders nothing -- never "Unknown".
    if type(entry.guild) == "string" and entry.guild ~= "" then
        add(entry.guild, MUTED_R, MUTED_G, MUTED_B)
    end

    local pvpRankLine, arenaLine = pvpLinesOf(entry)
    if pvpRankLine then
        add(pvpRankLine, MUTED_R, MUTED_G, MUTED_B)
    end
    if arenaLine then
        add(arenaLine, MUTED_R, MUTED_G, MUTED_B)
    end

    local gr, gg, gb = getGSQualityColor(entry.gs, viewBestGS)
    add(string.format(L["LB_TIP_GS"] or "GearScore: %d", entry.gs or 0), gr, gg, gb)

    local tipIlvl = (type(entry.ilvl) == "number" and not isSecretValue(entry.ilvl)) and entry.ilvl or 0
    if tipIlvl > 0 then
        add(string.format(L["LB_TIP_ILVL"] or "Average iLvl: %.1f", tipIlvl), gr, gg, gb)
    else
        add("Average iLvl: --", MUTED_R, MUTED_G, MUTED_B)
    end

    if row.gsRank then
        add(string.format(L["LB_TIP_RANK"] or "GearScore rank: %d", row.gsRank), TEXT_R, TEXT_G, TEXT_B)
    end
    add(string.format(L["LB_TIP_LASTSEEN"] or "Last seen: %s", formatRelativeTime(entry.timestamp)), MUTED_R, MUTED_G, MUTED_B)
    if type(entry.faction) == "string" and entry.faction ~= "" then
        add(entry.faction, MUTED_R, MUTED_G, MUTED_B)
    end
    -- The row's click affordance, stated (A3/G7b): clicking opens the gear
    -- panel, and a tooltip that never mentions it leaves the feature to be
    -- discovered by accident.
    add(L["LB_TIP_CLICK_GEAR"] or "Click to view gear", MUTED_R, MUTED_G, MUTED_B)
end

--- Hide the row detail tooltip.
local function hideRowTooltip()
    local tip = _G.GameTooltip
    if type(tip) == "table" and type(tip.Hide) == "function" then
        pcall(tip.Hide, tip)
    end
end

-- ---------------------------------------------------------------------------
-- Row rendering
-- ---------------------------------------------------------------------------

---@param row TacoTipExtrasRankRow
local function applyRowOverlay(row)
    if not row then return end
    -- W9 focus ring reuses the player-row treatment (brand overlay at the
    -- player-row alpha): the list has one highlight language, not two.
    local alpha = 0
    if row.focused then
        alpha = 0.18
    elseif row.hovered then
        alpha = 0.10
    elseif row.isPlayer then
        alpha = 0.18
    end
    if row.overlay then
        row.overlay:SetAlpha(alpha)
    end
end

-- Leaderboard records class-only data; keep the legacy specIconTexture hidden.
---@param row TacoTipExtrasRankRow
local function applySpecIcon(row)
    local tex = row.specIconTexture
    if tex then
        tex:Hide()
    end
    row.hasSpecIcon = false
end

-- Class icon beside the row name (W2). Same defensive shape as applySpecIcon:
-- the atlas resolves at render through GetClassAtlas, is applied through a
-- guarded SetAtlas, and absence hides the texture -- never an error, never a
-- broken-looking box. The class-colour bar and name colour are untouched.
---@param row TacoTipExtrasRankRow
---@param entry TacoTipExtrasRankRecord
local function applyClassIcon(row, entry)
    local tex = row.classIconTexture
    if not tex then return end
    local atlas = classAtlasOf(classTokenOf(entry))
    if not atlas or isSecretValue(atlas) then
        tex:Hide()
        row.hasClassIcon = false
        return
    end
    local setAtlas = widgetMethod(tex, "SetAtlas")
    local ok = type(setAtlas) == "function" and pcall(setAtlas, tex, atlas)
    if ok then
        tex:Show()
        row.hasClassIcon = true
    else
        tex:Hide()
        row.hasClassIcon = false
    end
end

---@param row TacoTipExtrasRankRow?
---@param entry table<string, any> Score entry being rendered.
---@param index number Position of the entry in the current view.
---@param gsRank number? GearScore rank (falls back to the row index).
---@param myGUID string? Player's own GUID, for the "YOU" marker.
local function renderRow(row, entry, index, gsRank, myGUID)
    if not row then return end
    row.isPlayer = (myGUID ~= nil and entry.guid == myGUID)
    row.gsRank = gsRank
    row.entry = entry
    row:Show()

    -- Rank. This is the GEARSCORE rank, not the row's position, so it does not
    -- shuffle when the list is re-sorted by iLvl or last-seen.
    local rr, rg, rb = getRankColor(gsRank or index, viewTotal)
    row.rankText:SetText("#" .. tostring(gsRank or index))
    row.rankText:SetTextColor(rr, rg, rb)

    -- Name in class colour, plus a thin class bar down the left edge.
    local c = getClassColor(classTokenOf(entry))
    local pName = entry.name --[[@as string?]]
    if isSecretValue(pName) then pName = "Restricted" end
    row.nameText:SetText(pName or L["LB_TIP_UNKNOWN"])
    row.nameText:SetTextColor(c[1], c[2], c[3])
    if row.classBar then
        row.classBar:SetColorTexture(c[1], c[2], c[3], 0.85)
    end

    -- Dedicated Guild column: "<GuildName>" when guilded, always "" when unguilded.
    local guildLabel = (type(entry.guild) == "string" and entry.guild ~= "")
        and ("<" .. entry.guild .. ">") or ""
    if row.guildText then
        row.guildText:SetText(guildLabel)
        row.guildText:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end

    -- Dedicated Class column (class-only leaderboard across all clients).
    local classLabel = classDisplayOf(entry)
    row.specText:SetText(classLabel)
    if classLabel ~= "" then
        row.specText:SetTextColor(c[1], c[2], c[3])
    else
        row.specText:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end

    -- GearScore and iLvl share the score's quality colour.
    local gs = (entry.gs or 0) --[[@as number]]
    if isSecretValue(gs) then gs = 0 end
    local gr, gg, gb = getGSQualityColor(gs, viewBestGS)
    row.gsText:SetText(tostring(gs))
    row.gsText:SetTextColor(gr, gg, gb)
    local ilvl = (entry.ilvl or 0) --[[@as number]]
    if isSecretValue(ilvl) then ilvl = 0 end
    if type(ilvl) == "number" and ilvl > 0 then
        row.ilvlText:SetText(string.format("%.1f", ilvl))
        row.ilvlText:SetTextColor(gr, gg, gb)
    else
        row.ilvlText:SetText("--")
        row.ilvlText:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end

    -- Level renders blank when unknown (0) -- old rows stay clean.
    local rawLevel = entry.level --[[@as number|string?]]
    local level = (not isSecretValue(rawLevel)) and tonumber(rawLevel) or 0
    row.levelText:SetText((level > 0) and tostring(level) or "")
    row.levelText:SetTextColor(MUTED_R, MUTED_G, MUTED_B)

    -- Last seen, muted.
    row.seenText:SetText(formatRelativeTime(entry.timestamp))
    row.seenText:SetTextColor(MUTED_R, MUTED_G, MUTED_B)

    applySpecIcon(row)
    applyClassIcon(row, entry)

    -- W7 fresh-row tick: stamped at or after the browser opened, i.e. synced
    -- while watched. All older: no marker (normal, not an error). Far-future
    -- skew ticks rather than raising -- worst case one extra tick.
    local fresh = browserSessionStart > 0
        and (tonumber(entry.timestamp) or 0) >= browserSessionStart
    if row.freshTick then
        if fresh then
            row.freshTick:Show()
        else
            row.freshTick:Hide()
        end
    end

    -- "YOU" marker on the player's own row.
    if row.youTag then
        row.youTag:SetShown(row.isPlayer)
    end

    applyRowOverlay(row)
end

-- W9 keyboard focus movement. The focus tracks an ENTRY (identity by guid),
-- never a row index: after a re-sort the same row position is a different
-- player, so index-based focus would open the wrong gear panel -- the classic
-- bug the click handler avoids by keeping its own entry.
--- Refresh focus flags across visible rows.
local function refreshFocusFlags()
    for i = 1, NUM_ROWS do
        local row = rowFrames[i]
        if row then
            row.focused = (focusedEntry ~= nil
                and row.entry ~= nil
                and type(row.entry) == "table"
                and row.entry.guid == focusedEntry.guid)
            if row:IsShown() then
                applyRowOverlay(row)
            end
        end
    end
end

---@param delta integer
local function moveFocus(delta)
    local view = lastView
    if type(view) ~= "table" or #view == 0 then
        return
    end
    local index = nil
    if focusedEntry then
        for i = 1, #view do
            if type(view[i]) == "table" and view[i].guid == focusedEntry.guid then
                index = i
                break
            end
        end
    end
    if not index then
        index = delta > 0 and 1 or #view
    else
        index = math.min(#view, math.max(1, index + delta))
    end
    local entry = view[index]
    if type(entry) == "table" then
        focusedEntry = entry
    end
    -- Keep the focused row on screen, centred like the jump logic.
    local f = rankFrame
    local sf = (f and f.scrollFrame or nil) --[[@as TacoTipExtrasScrollFrame?]]
    if sf then
        local offset = 0
        if type(_G.FauxScrollFrame_GetOffset) == "function" then
            offset = _G.FauxScrollFrame_GetOffset(sf) or 0
        end
        if index < offset + 1 or index > offset + NUM_ROWS then
            scrollToOffset(sf, math.min(getMaxOffset(#view),
                math.max(0, index - math.floor(NUM_ROWS / 2))))
        end
    end
    RankBrowser.UpdateUI()
end

-- ---------------------------------------------------------------------------
-- Public: scroll control
-- ---------------------------------------------------------------------------

-- The rank scan control. It used to start a local capture through
-- Core.RequestLocalScan (the one home that bumped the generation AND scheduled
-- the run); that path is deliberately switched off now -- see the block below
-- for why, and for what is still allowed to run.
--
-- THE RANK SCAN IS BLOCKED. It is the control that was in the leaderboard
-- footer and on the Options page, and starting one wedged the shared inspect
-- engine (see desks/scan-crash/journal.md): the tooltip showed no scores until
-- `/reload`. It stays blocked until the path is re-proven in game, so the
-- button is greyed out and carries the reason, and there is exactly ONE
-- answer -- this function -- that every surface asks.
--
-- This is NOT the gear-inspection scanner (Scanner.lua): inspecting equipment,
-- the inspect-frame summary and the tooltip scores are untouched and keep
-- working. Only the "Scan now" rank capture is off.
local SYNC_BUTTON_TEXT = "Sync Now"
local SYNC_TOOLTIP_TITLE = "Sync Leaderboard"
local SYNC_TOOLTIP_DESC = "Share and synchronize leaderboard rankings with your guild, party/raid, and peers."

-- Inspect scan is blocked (preventing inspect engine crashes).
---@return boolean
function RankBrowser.IsScanAvailable()
    return false
end

-- Style and arm the sync button. BOTH surfaces (the leaderboard footer and
-- the options panel) call this, so the label, the enabled state, tooltip,
-- and click action cannot drift.
---@param button table?
---@param explain boolean?
---@return boolean
function RankBrowser.StyleScanButton(button, explain)
    if type(button) ~= "table" then
        return false
    end
    local syncRef = namespace.RankSync
    local curProg = type(syncRef) == "table" and type(syncRef.GetSyncProgress) == "function"
        and syncRef.GetSyncProgress() or nil
    local currentlySyncing = type(curProg) == "table" and curProg.status == "syncing" and curProg.active == true
    if type(button.SetText) == "function" then
        pcall(button.SetText, button, currentlySyncing and "Syncing..." or SYNC_BUTTON_TEXT)
    end
    if type(button.Enable) == "function" then
        pcall(button.Enable, button)
    end
    if type(button.SetAlpha) == "function" then
        pcall(button.SetAlpha, button, 1.0)
    end
    if type(button.SetScript) ~= "function" then
        return true
    end
    ---@param self Button
    local function onScanClick(self)
        local sync = namespace.RankSync
        if type(sync) ~= "table" or type(sync.SyncNow) ~= "function" then
            local f = rankFrame
            if f and type(f.scanStatus) == "table" and type(f.scanStatus.SetText) == "function" then
                if type(f.scanStatus.SetTextColor) == "function" then
                    pcall(f.scanStatus.SetTextColor, f.scanStatus, 0.96, 0.36, 0.36)
                end
                pcall(f.scanStatus.SetText, f.scanStatus, "Sync unavailable.")
                if type(f.scanStatus.Show) == "function" then
                    pcall(f.scanStatus.Show, f.scanStatus)
                end
            end
            return false
        end
        local ok, started = pcall(sync.SyncNow, true)
        if ok and started then
            if type(self.SetText) == "function" then
                pcall(self.SetText, self, "Syncing...")
                local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                if type(cTimer) == "table" and type(cTimer.After) == "function" then
                    pcall(cTimer.After, 2.5, function()
                        local prog = type(sync.GetSyncProgress) == "function" and sync.GetSyncProgress() or nil
                        if (not prog or prog.status ~= "syncing") and type(self.SetText) == "function" then
                            pcall(self.SetText, self, SYNC_BUTTON_TEXT)
                        end
                    end)
                end
            end
            local prog = type(sync.GetSyncProgress) == "function" and sync.GetSyncProgress() or nil
            if type(prog) == "table" and prog.status and prog.status ~= "idle" then
                RankBrowser.RefreshProgress()
            else
                local f = rankFrame
                if f and type(f.scanStatus) == "table" and type(f.scanStatus.SetText) == "function" then
                    if type(f.scanStatus.SetTextColor) == "function" then
                        pcall(f.scanStatus.SetTextColor, f.scanStatus, 1, 1, 1)
                    end
                    pcall(f.scanStatus.SetText, f.scanStatus, "Sync requested. Exchanging records...")
                    if type(f.scanStatus.Show) == "function" then
                        pcall(f.scanStatus.Show, f.scanStatus)
                    end
                    f.scanStatusToken = ((f.scanStatusToken or 0) --[[@as integer]]) + 1
                    local token = f.scanStatusToken --[[@as integer]]
                    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                    if type(cTimer) == "table" and type(cTimer.After) == "function" then
                        pcall(cTimer.After, 4.0, function()
                            if f and f.scanStatusToken == token and type(f.scanStatus) == "table"
                                and type(f.scanStatus.GetText) == "function"
                                and f.scanStatus:GetText() == "Sync requested. Exchanging records..."
                                and type(f.scanStatus.Hide) == "function" then
                                pcall(f.scanStatus.Hide, f.scanStatus)
                            end
                        end)
                    end
                end
            end
            return true
        else
            local f = rankFrame
            if f and type(f.scanStatus) == "table" and type(f.scanStatus.SetText) == "function" then
                if type(f.scanStatus.SetTextColor) == "function" then
                    pcall(f.scanStatus.SetTextColor, f.scanStatus, 1, 0.82, 0.35)
                end
                pcall(f.scanStatus.SetText, f.scanStatus, "Sync is on cooldown.")
                if type(f.scanStatus.Show) == "function" then
                    pcall(f.scanStatus.Show, f.scanStatus)
                end
                f.scanStatusToken = ((f.scanStatusToken or 0) --[[@as integer]]) + 1
                local token = f.scanStatusToken --[[@as integer]]
                local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                if type(cTimer) == "table" and type(cTimer.After) == "function" then
                    pcall(cTimer.After, 3.0, function()
                        if f and f.scanStatusToken == token and type(f.scanStatus) == "table"
                            and type(f.scanStatus.GetText) == "function"
                            and f.scanStatus:GetText() == "Sync is on cooldown."
                            and type(f.scanStatus.Hide) == "function" then
                            pcall(f.scanStatus.Hide, f.scanStatus)
                        end
                    end)
                end
            end
            return false
        end
    end
    pcall(button.SetScript, button, "OnClick", onScanClick)
    if explain then
        ---@param self Button
        local function onScanEnter(self)
            local tip = _G.GameTooltip
            if type(tip) ~= "table"
                or type(tip.SetOwner) ~= "function"
                or type(tip.SetText) ~= "function" then
                return
            end
            pcall(tip.SetOwner, tip, self, "ANCHOR_RIGHT")
            pcall(tip.SetText, tip, SYNC_TOOLTIP_TITLE, 1, 0.82, 0.4)
            if type(tip.AddLine) == "function" then
                pcall(tip.AddLine, tip, SYNC_TOOLTIP_DESC, 1, 1, 1, true)
            end
            if type(tip.Show) == "function" then
                pcall(tip.Show, tip)
            end
        end
        pcall(button.SetScript, button, "OnEnter", onScanEnter)
        pcall(button.SetScript, button, "OnLeave", function()
            local tip = _G.GameTooltip
            if type(tip) == "table" and type(tip.Hide) == "function" then
                pcall(tip.Hide, tip)
            end
        end)
    end
    return true
end

---@return boolean
function RankBrowser.StartScan()
    -- Inspect scanning is blocked (preventing inspect engine crashes).
    -- StartScan returns false safely so existing callers bump no generation.
    return false
end

-- How long the "scan complete" line stays up where timers exist. Any longer
-- and it stops being feedback and starts being chrome.
local SCAN_STATUS_SECONDS = 5

-- The scan's active->inactive edge (A6/G6), in two parts: a short status line
-- near the progress bar, and the same click sound Blizzard's own windows play
-- on a completed toggle (AddonList does it on classic_era). Both are
-- defensive: the sound sits behind a PlaySound/SOUNDKIT guard, and the status
-- line renders through LB_SCAN_COMPLETE (eleven-locale key) with an English
-- fallback, so a missing translation degrades to English, never to silence.
--- Announce scan completion in the leaderboard footer.
local function announceScanComplete()
    local f = rankFrame
    if not f then
        return
    end

    if type(f.scanStatus) == "table" then
        -- "Players tracked", not scan slots: the same pool size the footer
        -- reports, so the two lines can never disagree about realm coverage.
        local total = 0
        local db = namespace.RankDB
        if type(db) == "table" then
            if type(db.GetEligibleRowCount) == "function" then
                total = tonumber(db.GetEligibleRowCount()) or 0
            elseif type(db.GetLeaderboard) == "function" then
                local _, count = db.GetLeaderboard(nil, "All", "ALL", "")
                total = tonumber(count) or 0
            end
        end
        f.scanStatus:SetText(string.format(
            L["LB_SCAN_COMPLETE"] or "Scan complete - %d players tracked", total))
        f.scanStatus:Show()

        -- Flash, then get out of the way -- where a timer exists. Without one
        -- the line persists until the next scan: extra information, never an
        -- error. The token stops a stale timer from wiping a newer line.
        f.scanStatusToken = ((f.scanStatusToken or 0) --[[@as integer]]) + 1
        local token = f.scanStatusToken --[[@as integer]]
        local timer = _G.C_Timer
        if type(timer) == "table" and type(timer.After) == "function" then
            pcall(timer.After, SCAN_STATUS_SECONDS, function()
                if f.scanStatusToken == token and type(f.scanStatus) == "table" then
                    f.scanStatus:Hide()
                end
            end)
        end
    end

    if type(_G.PlaySound) == "function" and type(_G.SOUNDKIT) == "table" then
        local sound = _G.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
        if sound ~= nil then
            pcall(_G.PlaySound, sound)
        end
    end
end

---@param count number?
function RankBrowser.AnnounceSyncReceived(count)
    local f = rankFrame
    if not f or type(f.scanStatus) ~= "table" then
        return
    end
    if type(f.IsShown) == "function" and not f:IsShown() then
        return
    end
    if isSecretValue(count) then return end
    local num = tonumber(count) or 0
    if num <= 0 then return end
    local total = 0
    local db = namespace.RankDB
    if type(db) == "table" then
        if type(db.GetEligibleRowCount) == "function" then
            total = tonumber(db.GetEligibleRowCount()) or 0
        elseif type(db.GetLeaderboard) == "function" then
            local _, c = db.GetLeaderboard(nil, "All", "ALL", "")
            total = tonumber(c) or 0
        end
    end
    local msg = string.format("Sync received: %d record%s (%d total)", num, num == 1 and "" or "s", total)
    if type(f.scanStatus.SetTextColor) == "function" then
        pcall(f.scanStatus.SetTextColor, f.scanStatus, 1, 1, 1)
    end
    if type(f.scanStatus.SetText) == "function" then
        pcall(f.scanStatus.SetText, f.scanStatus, msg)
    end
    if type(f.scanStatus.Show) == "function" then
        pcall(f.scanStatus.Show, f.scanStatus)
    end
    f.scanStatusToken = ((f.scanStatusToken or 0) --[[@as integer]]) + 1
    local token = f.scanStatusToken --[[@as integer]]
    local timer = _G.C_Timer
    if type(timer) == "table" and type(timer.After) == "function" then
        pcall(timer.After, 4.0, function()
            if f and f.scanStatusToken == token and type(f.scanStatus) == "table"
                and type(f.scanStatus.GetText) == "function"
                and f.scanStatus:GetText() == msg
                and type(f.scanStatus.Hide) == "function" then
                pcall(f.scanStatus.Hide, f.scanStatus)
            end
        end)
    end
end

---@param f table
---@return boolean
local function paintSyncProgress(f)
    local sync = namespace.RankSync
    local syncProg = type(sync) == "table" and type(sync.GetSyncProgress) == "function"
        and sync.GetSyncProgress() or nil
    if not syncProg or type(syncProg) ~= "table" then
        return false
    end
    local syncStatus = syncProg.status
    if not syncStatus or syncStatus == "idle" then
        return false
    end
    f.scanning = false
    local pct = tonumber(syncProg.percent) or 0
    if pct < 0 then
        pct = 0
    elseif pct > 1 then
        pct = 1
    end
    if syncProg.status == "syncing" and pct <= 0 then
        pct = 0.08
    elseif syncProg.status == "complete" or syncProg.status == "failed" then
        pct = 1
    end
    f.progressBar:Show()
    if type(f.progressBar.SetStatusBarColor) == "function" then
        if syncProg.status == "complete" then
            pcall(f.progressBar.SetStatusBarColor, f.progressBar, 0.24, 0.78, 0.34)
        elseif syncProg.status == "failed" then
            pcall(f.progressBar.SetStatusBarColor, f.progressBar, 0.86, 0.24, 0.24)
        else
            pcall(f.progressBar.SetStatusBarColor, f.progressBar, 0.66, 0.48, 0.86)
        end
    end
    f.progressBar:SetValue(pct)
    if type(f.progressBar.text) == "table" and type(f.progressBar.text.SetText) == "function" then
        local label
        if syncProg.status == "complete" then
            label = ("Complete (100%%) - %s"):format(tostring(syncProg.message or "Sync complete."))
        elseif syncProg.status == "failed" then
            label = ("Failed - %s"):format(tostring(syncProg.message or "Sync failed."))
        else
            label = ("%d%% - %s"):format(math.floor(pct * 100 + 0.5), tostring(syncProg.message or "Syncing..."))
        end
        pcall(f.progressBar.text.SetText, f.progressBar.text, label)
    end
    if type(f.scanStatus) == "table" and type(f.scanStatus.SetText) == "function" then
        local statusText = tostring(syncProg.message or "")
        if statusText == "" then
            statusText = syncProg.status == "complete" and "Sync complete."
                or (syncProg.status == "failed" and "Sync failed." or "Syncing...")
        end
        if type(f.scanStatus.SetTextColor) == "function" then
            if syncProg.status == "complete" then
                pcall(f.scanStatus.SetTextColor, f.scanStatus, 0.32, 0.90, 0.42)
            elseif syncProg.status == "failed" then
                pcall(f.scanStatus.SetTextColor, f.scanStatus, 0.96, 0.36, 0.36)
            else
                pcall(f.scanStatus.SetTextColor, f.scanStatus, 0.90, 0.82, 1.00)
            end
        end
        pcall(f.scanStatus.SetText, f.scanStatus, statusText)
        if type(f.scanStatus.Show) == "function" then
            pcall(f.scanStatus.Show, f.scanStatus)
        end
    end
    return true
end

-- Paint the progress bar from Scanner.GetProgress or RankSync.GetSyncProgress.
--
-- Hidden when there is nothing to show, so the window carries no dead rail when
-- idle. Kept visible and full at 100% until the scan/sync reports inactive,
-- because hiding it the instant it fills reads as "the operation failed".
---@return boolean
function RankBrowser.RefreshProgress()
    local f = rankFrame
    if not f or type(f.progressBar) ~= "table" then
        return false
    end
    if f.scanButton then
        RankBrowser.StyleScanButton(f.scanButton)
    end
    if not RankBrowser.IsScanAvailable() then
        if paintSyncProgress(f) then
            return true
        end
        f.progressBar:Hide()
        f.scanning = false
        return true
    end
    local scanner = namespace.Scanner
    if type(scanner) ~= "table" or type(scanner.GetProgress) ~= "function" then
        f.progressBar:Hide()
        f.scanning = false
        return false
    end
    local progress = scanner.GetProgress()
    if type(progress) ~= "table" then
        f.progressBar:Hide()
        f.scanning = false
        return false
    end
    local wasScanning = f.scanning == true
    f.scanning = progress.active == true
    if f.scanning then
        -- A fresh scan supersedes any completion line from the last one.
        if type(f.scanStatus) == "table" then
            f.scanStatus:Hide()
        end
    elseif wasScanning then
        -- The active->inactive edge. The OnUpdate poll stops with f.scanning,
        -- so this is the only moment that can report the finish -- say so here
        -- rather than letting the bar vanish in silence (A6/G6).
        announceScanComplete()
    end
    if progress.percent <= 0 and not f.scanning then
        f.progressBar:Hide()
        return true
    end
    f.progressBar:Show()
    f.progressBar:SetValue(progress.percent)
    if type(f.progressBar.text) == "table" then
        f.progressBar.text:SetText(string.format(
            L["SCAN_PROGRESS"] or "%d / %d",
            progress.done or 0,
            progress.total or 0))
    end
    if f.scanButton and type(f.scanButton.SetText) == "function" then
        f.scanButton:SetText("Disabled Temporarily")
        if type(f.scanButton.Disable) == "function" then
            f.scanButton:Disable()
        end
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Gear panel
-- ---------------------------------------------------------------------------
--
-- Slot labels come from the CLIENT, not from our locale files: Blizzard's
-- INVTYPE_* strings are already translated in every language the game ships, so
-- using them means the panel is localized in locales this add-on has never been
-- translated into.
--
-- Verified present on ALL FIVE branches of the FrameXML mirror
-- (wow-ui-source), branch names as they exist there:
--   origin/classic_era, origin/classic_anniversary, origin/classic_titan,
--   origin/forever, origin/live
-- The hand slot reads INVTYPE_HAND -- the name the client actually publishes.
-- INVTYPE_HANDS exists in NONE of the five branches, so a row bound to it fell
-- back to the English literal in every client and every language, which is
-- exactly what the client string is supposed to prevent. Evidence:
--   origin/classic_era          Interface/AddOns/Blizzard_EncounterJournal/Cata/Blizzard_EncounterJournal.lua:126
--   origin/classic_anniversary  Interface/AddOns/Blizzard_EncounterJournal/Cata/Blizzard_EncounterJournal.lua:126
--   origin/classic_titan        Interface/AddOns/Blizzard_EncounterJournal/Cata/Blizzard_EncounterJournal.lua:126
--   origin/live                 Interface/AddOns/Blizzard_EncounterJournal/Cata/Blizzard_EncounterJournal.lua:126
--   origin/forever              Interface/AddOns/Blizzard_EncounterJournal/Mainline/Blizzard_EncounterJournal.lua:176
-- (each line reads `[Enum.ItemSlotFilterType.Hand] = INVTYPE_HAND`).
-- The back slot keeps INVTYPE_CLOAK, which exists on all five branches
-- (Cata/Blizzard_EncounterJournal.lua:123; Mainline/Blizzard_EncounterJournal.lua:173
-- on origin/forever and origin/live) and whose English string is "Back".
local SLOT_ROWS = {
    { slot = 1,  global = "INVTYPE_HEAD",            fallback = "Head" },
    { slot = 2,  global = "INVTYPE_NECK",            fallback = "Neck" },
    { slot = 3,  global = "INVTYPE_SHOULDER",        fallback = "Shoulder" },
    { slot = 15, global = "INVTYPE_CLOAK",           fallback = "Back" },
    { slot = 5,  global = "INVTYPE_CHEST",           fallback = "Chest" },
    { slot = 9,  global = "INVTYPE_WRIST",           fallback = "Wrist" },
    { slot = 10, global = "INVTYPE_HAND",            fallback = "Hand" },
    { slot = 6,  global = "INVTYPE_WAIST",           fallback = "Waist" },
    { slot = 7,  global = "INVTYPE_LEGS",            fallback = "Legs" },
    { slot = 8,  global = "INVTYPE_FEET",            fallback = "Feet" },
    { slot = 11, global = "INVTYPE_FINGER",          fallback = "Finger" },
    { slot = 12, global = "INVTYPE_FINGER",          fallback = "Finger" },
    { slot = 13, global = "INVTYPE_TRINKET",         fallback = "Trinket" },
    { slot = 14, global = "INVTYPE_TRINKET",         fallback = "Trinket" },
    { slot = 16, global = "INVTYPE_WEAPONMAINHAND",  fallback = "Main Hand" },
    { slot = 17, global = "INVTYPE_WEAPONOFFHAND",   fallback = "Off Hand" },
    { slot = 18, global = "INVTYPE_RANGED",          fallback = "Ranged" },
}

---@type TacoTipExtrasGearFrame?
local gearFrame

-- The entry the gear panel is currently showing.
--
-- Kept so a rebuild can re-render the panel from LIVE data: the panel's rows
-- belong to the browser frame they were drawn for, and a rebuild discards that
-- frame. Re-rendering the same entry re-reads the Scanner cache and the RankDB
-- gear table, so what the panel shows afterwards is current rather than a copy
-- of what the discarded frame carried.
---@type (TacoTipExtrasRankRecord|table)?
local gearEntry = nil

---@type table<integer, boolean>
local pendingGearItemIDs = {}
local gearItemRefreshPending = false

---@class TacoTipExtrasGearRowButton : Button
---@field slotID integer
---@field itemID integer?
---@field itemLink string?
---@field icon Texture
---@field hoverTex Texture
---@field stripe Texture?

-- Debug accessor for the slot-label table above (Batch 7). Read-only, no
-- display or behaviour change.
--
-- It exists so the harness can pin EVERY global name in this table. A typo in
-- one row's global name is otherwise invisible: the row silently falls back to
-- its English literal -- which is precisely the defect this table carried
-- (INVTYPE_HANDS, a name no client publishes, so the Hands row read "Hands"
-- in every client and every language).
---@return { slot: integer, global: string, fallback: string }[]
function RankBrowser.GetSlotRows()
    local rows = {}
    for i = 1, #SLOT_ROWS do
        local row = SLOT_ROWS[i]
        rows[i] = { slot = row.slot, global = row.global, fallback = row.fallback }
    end
    return rows
end

---@param row table
---@return string
local function slotLabel(row)
    local g = _G
    local text = rawget(g, row.global) --[[@as string?]]
    if type(text) == "string" and text ~= "" then
        return text
    end
    return row.fallback --[[@as string]]
end

---@param itemID number?
---@return string?
local function resolveItemIcon(itemID)
    if type(itemID) ~= "number" then
        return nil
    end
    if itemID <= 0 or itemID ~= math.floor(itemID) then
        return nil
    end
    local itemAPI = rawget(_G, "C_Item") --[[@as table?]]
    local instantFn = (type(itemAPI) == "table" and type(itemAPI.GetItemInfoInstant) == "function")
        and itemAPI.GetItemInfoInstant
        or (rawget(_G, "GetItemInfoInstant") --[[@as function?]])
    if type(instantFn) ~= "function" then
        return nil
    end
    ---@type boolean, integer?, integer?, integer?, integer?, (string|number)?
    local ok, _, _, _, _, icon = pcall(instantFn, itemID)
    if ok and not isSecretValue(icon) and (type(icon) == "string" or type(icon) == "number") then
        return tostring(icon)
    end
    return nil
end

---@param itemID number?
---@return string?, number?, string?
local function queryItemInfoByID(itemID)
    if type(itemID) ~= "number" then
        return nil, nil, nil
    end
    if itemID <= 0 or itemID ~= math.floor(itemID) then
        return nil, nil, nil
    end
    local itemAPI = rawget(_G, "C_Item") --[[@as table?]]
    local getInfoFn = (type(itemAPI) == "table" and type(itemAPI.GetItemInfo) == "function")
        and itemAPI.GetItemInfo
        or (rawget(_G, "GetItemInfo") --[[@as function?]])
    if type(getInfoFn) ~= "function" then
        return nil, nil, nil
    end
    ---@type boolean, string?, string?, any, number?, any, any, any, any, any, (string|number)?
    local ok, itemName, itemLink, _, itemLevel, _, _, _, _, _, itemTexture = pcall(getInfoFn, itemID)
    if not ok or isSecretValue(itemName) or type(itemName) ~= "string" or itemName == "" then
        if type(itemAPI) == "table" and type(itemAPI.RequestLoadItemDataByID) == "function" then
            pcall(itemAPI.RequestLoadItemDataByID, itemID)
        end
        pendingGearItemIDs[math.floor(itemID)] = true
        return nil, nil, nil
    end
    local cleanLink = (not isSecretValue(itemLink) and type(itemLink) == "string" and itemLink ~= "")
        and itemLink or nil
    ---@type integer?
    local cleanLevel = nil
    if not isSecretValue(itemLevel) and type(itemLevel) == "number" then
        local cmpOk, isPositive = pcall(function() return itemLevel > 0 end)
        if cmpOk and isPositive == true then
            local floorOk, floored = pcall(math.floor, itemLevel)
            if floorOk and type(floored) == "number" then
                cleanLevel = floored --[[@as integer]]
            end
        end
    end
    local cleanTex = (not isSecretValue(itemTexture) and (type(itemTexture) == "string" or type(itemTexture) == "number"))
        and tostring(itemTexture) or nil
    return cleanLink, cleanLevel, cleanTex
end

---@param itemID integer?
---@param nativeLink string?
---@param withILvl boolean?
---@param fallbackILvl integer?
---@return string?, string?, string?
local function resolveGearItemDisplay(itemID, nativeLink, withILvl, fallbackILvl)
    if not itemID or itemID <= 0 then
        if type(nativeLink) == "string" and nativeLink ~= "" then
            return nativeLink, nativeLink, nil
        end
        return nil, nil, nil
    end
    local infoLink, infoLevel, infoTex = queryItemInfoByID(itemID)
    local icon = infoTex or resolveItemIcon(itemID)
    local link = (type(nativeLink) == "string" and nativeLink ~= "") and nativeLink or infoLink
    local ilvl = fallbackILvl or infoLevel
    if link then
        if withILvl and ilvl and ilvl > 0 then
            return link .. "  |cff9e9e9e(" .. tostring(ilvl) .. ")|r", link, icon
        end
        return link, link, icon
    end
    local literal = "|cffffffffitem:" .. tostring(itemID) .. "|r"
    if withILvl and ilvl and ilvl > 0 then
        return literal .. "  |cff9e9e9e(" .. tostring(ilvl) .. ")|r", nil, icon
    end
    return literal, nil, icon
end

---@param slot table?
---@param withILvl boolean?
---@return string?, integer?, string?, string?
local function slotValueText(slot, withILvl)
    if type(slot) ~= "table" then
        return nil, nil, nil, nil
    end
    if slot.state == "confirmed-empty" then
        return nil, nil, nil, nil
    end
    ---@type integer?
    local itemIDValue = nil
    local cell = slot.itemID --[[@as table?]]
    -- Zero is not an item: an unscored/unknown cell must fall through to the
    -- empty-state note, never render as "item:0".
    if type(cell) == "table" and type(cell.value) == "number"
        and cell.value > 0 then
        itemIDValue = math.floor(cell.value) --[[@as integer]]
    end
    local linkCell = slot.nativeLink --[[@as table?]]
    local nativeLink = (type(linkCell) == "table" and type(linkCell.value) == "string" and linkCell.value ~= "")
        and linkCell.value or nil --[[@as string?]]
    if not itemIDValue and not nativeLink then
        return nil, nil, nil, nil
    end
    local displayText, resolvedLink, resolvedIcon = resolveGearItemDisplay(itemIDValue, nativeLink, withILvl, nil)
    return displayText, itemIDValue, resolvedLink, resolvedIcon
end

---@param raw string?
---@return table<integer, string>?
local function parseSlotExtrasMap(raw)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local map = {} ---@type table<integer, string>
    local any = false
    for pair in raw:gmatch("[^,]+") do
        local sText, vText = pair:match("^(%d+)=([^,]+)$")
        local slotID = tonumber(sText)
        if slotID and slotID > 0 and vText and vText ~= "" then
            map[math.floor(slotID)] = vText
            any = true
        end
    end
    return any and map or nil
end

-- W8 enhancement dots from the session revision cells: enchant present
-- (permanentEnchantID complete and nonzero) and sockets filled (capacity > 0
-- with every socket holding a gem). Session-only by design -- never from
-- persisted gear.ids strings, which carry no enchant or gem data.
---@param slot table?
---@return boolean, boolean
local function slotDots(slot)
    if type(slot) ~= "table" then
        return false, false
    end
    local enchanted = false
    local ench = slot.permanentEnchantID --[[@as table?]]
    if type(ench) == "table" and ench.status == "complete"
        and type(ench.value) == "number" and ench.value ~= 0 then
        enchanted = true
    end
    local socketed = false
    local socks = slot.sockets --[[@as table?]]
    if type(socks) == "table" and socks.status == "complete"
        and type(socks.value) == "table" then
        local cap = tonumber(socks.value.capacity) or 0
        local gems = socks.value.gemIDs --[[@as table?]]
        if cap > 0 and type(gems) == "table" then
            socketed = true
            for i = 1, cap do
                if tonumber(gems[i]) == nil or tonumber(gems[i]) == 0 then
                    socketed = false
                    break
                end
            end
        end
    end
    return enchanted, socketed
end

-- Re-adopt the live browser as the gear panel's parent. RebuildUI discards
-- the browser frame; a panel left parented to the discarded frame hides with
-- it even though it is still "shown". Guarded: without the methods the panel
-- keeps whatever parent it has, exactly as before.
--- Re-adopt the live browser frame as the gear panel's parent.
local function adoptGearParent()
    if not gearFrame then
        return
    end
    local want = rankFrame or _G.UIParent or nil
    if want == nil then
        return
    end
    local have = nil ---@type Frame?
    if type(gearFrame.GetParent) == "function" then
        ---@type boolean, Frame?
        local ok, parent = pcall(gearFrame.GetParent, gearFrame)
        if ok then
            have = parent
        end
    end
    if have == want then
        return
    end
    if type(gearFrame.SetParent) == "function" then
        pcall(gearFrame.SetParent, gearFrame, want)
    end
    if type(gearFrame.ClearAllPoints) == "function" then
        pcall(gearFrame.ClearAllPoints, gearFrame)
    end
    local setPoint = gearFrame.SetPoint --[[@as function?]]
    if type(setPoint) == "function" then
        pcall(setPoint, gearFrame, "CENTER", 0, 0)
    end
end

-- Close the gear panel.
--
-- This is the ONE place the panel is closed, and it is called from every route
-- that closes the browser: the toggle's hide branch, the rebuild and the
-- Escape handler. It used to have NO caller at all, which left the panel's
-- visibility resting on an engine rule this add-on does not depend on (the
-- panel is a TOPLEVEL child, so a hiding parent would normally take it down
-- with it) -- a rule the audit could not verify on the supported clients.
--
-- Closing it also forgets WHICH entry it was showing, so a panel the player
-- has dismissed is never resurrected by a later rebuild.
--- Close the gear panel and clear its active entry.
function RankBrowser.CloseGear()
    gearEntry = nil
    gearItemRefreshPending = false
    for k in pairs(pendingGearItemIDs) do
        pendingGearItemIDs[k] = nil
    end
    if gearFrame then
        if type(gearFrame.UnregisterEvent) == "function" then
            pcall(gearFrame.UnregisterEvent, gearFrame, "ITEM_DATA_LOAD_RESULT")
        end
        gearFrame:Hide()
    end
end

-- A frame that can actually carry a backdrop.
--
-- THE BUG THIS EXISTS TO FIX (operator's Classic Era screenshot): the gear
-- panel was created as a PLAIN frame -- `CreateFrame("Frame",
-- "TacoTipGearPanel", parent)`, with NO template -- so in the real client it
-- had no SetBackdrop at all. The `if f.SetBackdrop then` guard below SKIPPED
-- the backdrop, the panel rendered TRANSPARENT, and its text was unreadable
-- over whatever was behind it.
--
-- Only a template that mixes in BackdropTemplateMixin carries the API.
-- Verified in the client source on ALL FIVE branches:
--
--   origin/classic_era          Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/classic_anniversary  Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/classic_titan        Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/forever              Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/live                 Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--       <Frame name="BackdropTemplate" mixin="BackdropTemplateMixin" virtual="true">
--   and the mixin itself, on every one of those branches:
--   Interface/AddOns/Blizzard_SharedXML/Backdrop.lua:336
--       function BackdropTemplateMixin:SetBackdrop(backdropInfo)
--       :354  function BackdropTemplateMixin:GetBackdrop()
--       :406  function BackdropTemplateMixin:SetBackdropColor(r, g, b, a)
--
-- ButtonFrameTemplate does NOT: it inherits PortraitFrameTemplate ->
-- PortraitFrameTemplateNoCloseButton -> PortraitFrameBaseTemplate, whose
-- mixins are PortraitFrameMixin / PortraitFrameTemplateMixin
-- (SharedUIPanelTemplates.xml:387, :440, :674) -- it paints its own background
-- TEXTURE instead. That is why the BROWSER frame looks right and the gear
-- panel did not.
--
-- The Mixin is the belt to the template's braces, and it is the same shape
-- the main add-on's tooltip path uses (main.lua getOrCreateBackdropFrame):
-- if the template was unavailable for any reason, mix the API in by hand.
---@class TacoTipExtrasGearFrame : Frame, BackdropTemplate
---@field title FontString
---@field subtitle FontString
---@field close Button
---@field syncButton Button
---@field rows FontString[]
---@field rowButtons TacoTipExtrasGearRowButton[]
---@field dotEnchant Texture[]
---@field dotSocket Texture[]
---@field note FontString

---@param name string?
---@param parent Frame?
---@return TacoTipExtrasGearFrame?
local function createBackdropFrame(name, parent)
    local g = _G
    local ok, f = pcall(g.CreateFrame, "Frame", name, parent, "BackdropTemplate")
    if not ok or type(f) ~= "table" then
        ok, f = pcall(g.CreateFrame, "Frame", name, parent)
    end
    if not ok or type(f) ~= "table" then
        return nil
    end
    if not f.SetBackdrop then
        local mixin = rawget(g, "BackdropTemplateMixin") --[[@as table?]]
        local mix = rawget(g, "Mixin") --[[@as function?]]
        if type(mixin) == "table" and type(mix) == "function" then
            pcall(mix, f, mixin)
        end
    end
    local core = namespace.Core
    if type(core) == "table" and type(core.SafeBackdropSetupTextureCoordinates) == "function" then
        f.SetupTextureCoordinates = core.SafeBackdropSetupTextureCoordinates
    end
    return f --[[@as TacoTipExtrasGearFrame]]
end

---@param entry TacoTipExtrasRankRecord|table?
---@return boolean
function RankBrowser.ShowGear(entry)
    if type(entry) ~= "table" then
        return false
    end
    local g = _G
    if type(g.CreateFrame) ~= "function" then
        return false
    end

    if not gearFrame then
        local parent = rankFrame or g.UIParent or nil
        -- A BACKDROP-CAPABLE frame. A plain one has no SetBackdrop in the
        -- client, so the backdrop below was silently skipped and the panel
        -- rendered transparent.
        local f = createBackdropFrame("TacoTipGearPanel", parent)
        if not f then
            return false
        end
        -- Same reason as the browser window: a created frame is VISIBLE in the
        -- client, and this panel is shown by ShowGear when it is ready. Hide it
        -- here so it is never on screen between its creation and its content.
        if type(f.Hide) == "function" then
            pcall(f.Hide, f)
        end
        f:SetSize(GEAR_PANEL_WIDTH, GEAR_PANEL_HEIGHT)
        f:SetPoint("CENTER", 0, 0)
        -- Child of the browser, same strata, higher level: above the rows,
        -- above the Settings canvas, below the hover tooltip.
        applyTopmost(f, GEAR_STRATA, GEAR_LEVEL)
        if type(f.SetClampedToScreen) == "function" then
            f:SetClampedToScreen(true)
        end
        if f.SetBackdrop then
            f:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 32, edgeSize = 24,
                insets = { left = 8, right = 8, top = 8, bottom = 8 },
            })
        end
        -- Same explicit alpha as the browser panel (PANEL_BACKDROP_ALPHA):
        -- the texture default rendered near-transparent on this panel.
        if type(f.SetBackdropColor) == "function" then
            f:SetBackdropColor(0, 0, 0, PANEL_BACKDROP_ALPHA)
        end
        if type(f.EnableMouse) == "function" then
            f:EnableMouse(true)
        end
        if type(f.SetMovable) == "function" then
            f:SetMovable(true)
            f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving)
            f:SetScript("OnDragStop", f.StopMovingOrSizing)
        end

        local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -12)
        f.title = title

        local subtitle = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -30)
        subtitle:SetWidth(GEAR_PANEL_WIDTH - 120)
        subtitle:SetJustifyH("LEFT")
        f.subtitle = subtitle

        local close = g.CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
        if type(close.SetScript) == "function" then
            close:SetScript("OnClick", function()
                RankBrowser.CloseGear()
            end)
        end
        f.close = close

        local syncBtn = g.CreateFrame("Button", nil, f, "UIPanelButtonTemplate") --[[@as Button]]
        syncBtn:SetSize(74, 20)
        syncBtn:SetPoint("TOPRIGHT", close, "TOPLEFT", -4, -5)
        syncBtn:SetText(L["GEAR_SYNC_BTN"] or "Sync Gear")
        if type(syncBtn.SetScript) == "function" then
            syncBtn:SetScript("OnClick", function()
                if not gearEntry or type(gearEntry) ~= "table" or not gearEntry.guid then
                    return
                end
                local sync = namespace.RankSync
                if type(sync) == "table" and type(sync.RequestGear) == "function" then
                    local okReq, sent = pcall(sync.RequestGear, gearEntry.guid)
                    if okReq and sent == true then
                        f.note:SetText(L["GEAR_SYNC_SENT"] or "Requested gear from online peers...")
                    else
                        f.note:SetText(L["GEAR_SYNC_WAIT"] or "Sync request cooling down — try again shortly.")
                    end
                end
            end)
            syncBtn:SetScript("OnEnter", ---@param self Button
                function(self)
                    local tip = rawget(g, "GameTooltip") --[[@as GameTooltip?]]
                    if not tip or type(tip) ~= "table" then return end
                    if type(tip.SetOwner) ~= "function" then return end
                    tip:SetOwner(self, "ANCHOR_TOP")
                    if type(tip.ClearLines) == "function" then tip:ClearLines() end
                    tip:AddLine("Sync Gear from Peers", 1, 0.82, 0)
                    tip:AddLine("Ask guild, party, raid, and sync peers for this player's equipped gear.", 0.85, 0.88, 0.92, true)
                    if type(tip.Show) == "function" then tip:Show() end
                end)
            syncBtn:SetScript("OnLeave", function()
                local tip = rawget(g, "GameTooltip") --[[@as GameTooltip?]]
                if type(tip) == "table" and type(tip.Hide) == "function" then tip:Hide() end
            end)
        end
        f.syncButton = syncBtn

        if type(f.CreateTexture) == "function" then
            local headerDiv = f:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
            headerDiv:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -42)
            headerDiv:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -42)
            headerDiv:SetHeight(1)
            headerDiv:SetColorTexture(1, 1, 1, 0.14)
        end

        f.rows = {}
        f.rowButtons = {}
        f.dotEnchant = {}
        f.dotSocket = {}
        for index = 1, #SLOT_ROWS do
            local rowY = gearRowTop(index)
            local btn = g.CreateFrame("Button", nil, f) --[[@as TacoTipExtrasGearRowButton]]
            btn:SetSize(GEAR_PANEL_WIDTH - 28, GEAR_ROW_STEP - 2)
            btn:SetPoint("TOPLEFT", f, "TOPLEFT", GEAR_ROW_LEFT - 4, rowY + 3)
            btn.slotID = SLOT_ROWS[index].slot
            if type(btn.EnableMouse) == "function" then
                btn:EnableMouse(true)
            end
            if type(btn.CreateTexture) == "function" then
                if index % 2 == 0 then
                    local stripe = btn:CreateTexture(nil, "BACKGROUND") --[[@as Texture]]
                    stripe:SetAllPoints(btn)
                    stripe:SetColorTexture(0.08, 0.09, 0.13, 0.35)
                    btn.stripe = stripe
                end
                local hoverTex = btn:CreateTexture(nil, "HIGHLIGHT") --[[@as Texture]]
                hoverTex:SetAllPoints(btn)
                hoverTex:SetColorTexture(0.24, 0.32, 0.48, 0.38)
                hoverTex:Hide()
                btn.hoverTex = hoverTex

                local icon = btn:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
                icon:SetSize(GEAR_ICON_SIZE, GEAR_ICON_SIZE)
                icon:SetPoint("TOPLEFT", f, "TOPLEFT", 322, rowY + 2)
                if type(icon.SetTexCoord) == "function" then
                    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
                icon:Hide()
                btn.icon = icon
            end
            if type(btn.SetScript) == "function" then
                btn:SetScript("OnEnter", ---@param self TacoTipExtrasGearRowButton
                    function(self)
                        if self.hoverTex and type(self.hoverTex.Show) == "function" then
                            self.hoverTex:Show()
                        end
                        if not self.itemID and not self.itemLink then
                            return
                        end
                        local tip = rawget(g, "GameTooltip") --[[@as GameTooltip?]]
                        if not tip or type(tip) ~= "table" then
                            return
                        end
                        if type(tip.SetOwner) ~= "function" then
                            return
                        end
                        tip:SetOwner(self, "ANCHOR_RIGHT")
                        if type(tip.ClearLines) == "function" then
                            tip:ClearLines()
                        end
                        local shown = false
                        if type(self.itemLink) == "string" and self.itemLink:find("|Hitem:", 1, true) ~= nil
                            and type(tip.SetHyperlink) == "function" then
                            local okLink = pcall(tip.SetHyperlink, tip, self.itemLink)
                            shown = okLink == true
                        end
                        if not shown and type(self.itemID) == "number" and self.itemID > 0 then
                            if type(tip.SetItemByID) == "function" then
                                local okID = pcall(tip.SetItemByID, tip, self.itemID)
                                shown = okID == true
                            elseif type(tip.SetHyperlink) == "function" then
                                local okHL = pcall(tip.SetHyperlink, tip, "item:" .. tostring(self.itemID))
                                shown = okHL == true
                            end
                        end
                        if shown and type(tip.Show) == "function" then
                            tip:Show()
                        end
                    end)
                btn:SetScript("OnLeave", ---@param self TacoTipExtrasGearRowButton
                    function(self)
                        if self.hoverTex and type(self.hoverTex.Hide) == "function" then
                            self.hoverTex:Hide()
                        end
                        local tip = rawget(g, "GameTooltip") --[[@as GameTooltip?]]
                        if type(tip) == "table" and type(tip.Hide) == "function" then
                            tip:Hide()
                        end
                    end)
                btn:SetScript("OnClick", ---@param self TacoTipExtrasGearRowButton
                    function(self)
                        local isShift = rawget(g, "IsShiftKeyDown") --[[@as function?]]
                        if type(isShift) ~= "function" then
                            return
                        end
                        local okShift, shiftDown = pcall(isShift)
                        if not okShift or isSecretValue(shiftDown) or shiftDown ~= true then
                            return
                        end
                        local linkToInsert = self.itemLink
                        if (type(linkToInsert) ~= "string" or linkToInsert == "") and type(self.itemID) == "number" then
                            linkToInsert = queryItemInfoByID(self.itemID)
                        end
                        if type(linkToInsert) == "string" and linkToInsert ~= "" then
                            local insertFn = rawget(g, "ChatEdit_InsertLink") --[[@as function?]]
                            if type(insertFn) == "function" then
                                pcall(insertFn, linkToInsert)
                            end
                        end
                    end)
            end
            f.rowButtons[index] = btn

            local row = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            row:SetPoint("TOPLEFT", f, "TOPLEFT", GEAR_ROW_LEFT, rowY)
            row:SetWidth(GEAR_ROW_WIDTH)
            row:SetJustifyH("LEFT")
            f.rows[index] = row

            local dotY = rowY - GEAR_DOT_DROP
            local de = f:CreateTexture(nil, "ARTWORK")
            de:SetPoint("TOPLEFT", f, "TOPLEFT", GEAR_DOT_ENCHANT_X, dotY)
            de:SetSize(GEAR_DOT_SIZE, GEAR_DOT_SIZE)
            de:SetColorTexture(0.83, 0.66, 0.29, 1)
            de:Hide()
            f.dotEnchant[index] = de

            local ds = f:CreateTexture(nil, "ARTWORK")
            ds:SetPoint("TOPLEFT", f, "TOPLEFT", GEAR_DOT_SOCKET_X, dotY)
            ds:SetSize(GEAR_DOT_SIZE, GEAR_DOT_SIZE)
            ds:SetColorTexture(0.35, 0.82, 0.48, 1)
            ds:Hide()
            f.dotSocket[index] = ds
        end

        if type(f.CreateTexture) == "function" then
            local footerDiv = f:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
            footerDiv:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 34)
            footerDiv:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 34)
            footerDiv:SetHeight(1)
            footerDiv:SetColorTexture(1, 1, 1, 0.14)

            local core = namespace.Core
            local hasSockets = not (type(core) == "table" and type(core.ClientHasSockets) == "function"
                and core.ClientHasSockets() == false)

            local legEnch = f:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
            legEnch:SetSize(8, 8)
            legEnch:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", hasSockets and -118 or -64, 38)
            legEnch:SetColorTexture(0.83, 0.66, 0.29, 1)
            local legEnchLbl = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
            legEnchLbl:SetPoint("LEFT", legEnch, "RIGHT", 4, 0)
            legEnchLbl:SetText("Enchant")

            if hasSockets then
                local legSock = f:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
                legSock:SetSize(8, 8)
                legSock:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -54, 38)
                legSock:SetColorTexture(0.35, 0.82, 0.48, 1)
                local legSockLbl = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
                legSockLbl:SetPoint("LEFT", legSock, "RIGHT", 4, 0)
                legSockLbl:SetText("Gems")
            end
        end

        local note = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", GEAR_NOTE_LEFT, GEAR_NOTE_BOTTOM)
        note:SetWidth(GEAR_NOTE_WIDTH)
        note:SetJustifyH("LEFT")
        f.note = note

        if type(f.RegisterEvent) == "function" and type(f.SetScript) == "function" then
            pcall(f.RegisterEvent, f, "ITEM_DATA_LOAD_RESULT")
            ---@param _ Frame
            ---@param event string
            ---@param loadedItemID integer?
            ---@param success boolean?
            local function onGearFrameEvent(_, event, loadedItemID, success)
                if event ~= "ITEM_DATA_LOAD_RESULT" then
                    return
                end
                if isSecretValue(success) or not success then
                    return
                end
                if isSecretValue(loadedItemID) or type(loadedItemID) ~= "number" then
                    return
                end
                if not pendingGearItemIDs[loadedItemID] then
                    return
                end
                pendingGearItemIDs[loadedItemID] = nil
                if gearFrame == nil or gearFrame:IsShown() ~= true or type(gearEntry) ~= "table" then
                    return
                end
                if gearItemRefreshPending then
                    return
                end
                gearItemRefreshPending = true
                local timer = rawget(g, "C_Timer") --[[@as table?]]
                if type(timer) == "table" and type(timer.After) == "function" then
                    pcall(timer.After, 0.05, function()
                        gearItemRefreshPending = false
                        if gearFrame and gearFrame:IsShown() == true and type(gearEntry) == "table" then
                            RankBrowser.ShowGear(gearEntry)
                        end
                    end)
                else
                    gearItemRefreshPending = false
                    RankBrowser.ShowGear(gearEntry)
                end
            end
            f:SetScript("OnEvent", onGearFrameEvent)
        end

        -- Escape closes this panel -- through the BROWSER's escape handler,
        -- not through a registration of its own.
        --
        -- RegisterEscapeClose registers ONE escape owner: the FIRST frame
        -- that asks for it. The browser asks first (CreateUI, at the end of
        -- building the window), and the panel is created by the browser's own
        -- row handlers, so the owner is always the browser by the time this
        -- panel exists.
        --
        -- The panel does not need a registration of its own: the owner's
        -- handler closes the gear panel FIRST and leaves the browser up, and
        -- only closes the browser when no panel is open
        -- (RankBrowser.RegisterEscapeClose's closeIfShown).
        --
        -- Registering the panel here would be a no-op -- the owner is already
        -- set -- AND it would put the panel into UISpecialFrames, where the
        -- engine would hide the panel behind the owner's handler and take the
        -- browser down with it. So the panel is deliberately NOT registered.
        gearFrame = f
    else
        adoptGearParent()
        if type(gearFrame.RegisterEvent) == "function" then
            pcall(gearFrame.RegisterEvent, gearFrame, "ITEM_DATA_LOAD_RESULT")
        end
    end

    local dbRec = nil
    local entryRankDB = namespace.RankDB
    if entryRankDB and type(entryRankDB.GetRecord) == "function" and entry.guid then
        local okRec, rec = pcall(entryRankDB.GetRecord, entry.guid)
        if okRec then
            dbRec = rec
        end
    end

    local entryTs = tonumber(entry.timestamp) or 0
    local dbTs = (dbRec and tonumber(dbRec.timestamp)) or 0
    local preferDB = dbRec ~= nil and (dbTs > entryTs or (entryTs == 0 and dbTs > 0))
    local primaryRec = (preferDB and dbRec or entry) --[[@as table]]
    local fallbackRec = (preferDB and entry or dbRec) --[[@as table?]]

    local name = (primaryRec.name or (fallbackRec and fallbackRec.name) or L["LB_TIP_UNKNOWN"] or "Unknown") --[[@as string]]
    local classToken = (primaryRec.class or (fallbackRec and fallbackRec.class)
        or (type(primaryRec.classID) == "number" and CLASS_FILE_BY_ID[primaryRec.classID])
        or (fallbackRec and type(fallbackRec.classID) == "number" and CLASS_FILE_BY_ID[fallbackRec.classID])) --[[@as string?]]
    local titleStr = string.format(L["GEAR_TITLE"] or "%s's Gear", name)
    gearFrame.title:SetText(titleStr)

    if gearFrame.subtitle then
        local gsVal = tonumber(primaryRec.gs) or (fallbackRec and tonumber(fallbackRec.gs)) or 0
        local ilvlVal = tonumber(primaryRec.ilvl) or (fallbackRec and tonumber(fallbackRec.ilvl)) or 0
        local guildVal = (type(primaryRec.guild) == "string" and primaryRec.guild ~= "" and primaryRec.guild)
            or (fallbackRec and type(fallbackRec.guild) == "string" and fallbackRec.guild ~= "" and fallbackRec.guild)
            or nil
        local subParts = {} ---@type string[]
        if classToken then
            local cc = getClassColor(classToken)
            if type(cc) == "table" and cc[1] and cc[2] and cc[3] then
                local hex = string.format("%02x%02x%02x",
                    math.floor(cc[1] * 255 + 0.5),
                    math.floor(cc[2] * 255 + 0.5),
                    math.floor(cc[3] * 255 + 0.5))
                subParts[#subParts + 1] = "|cff" .. hex .. (L["CLASS_" .. classToken] or classToken) .. "|r"
            end
        end
        if gsVal > 0 then
            local gr, gg, gb = getGSQualityColor(gsVal, gsVal)
            local gHex = string.format("%02x%02x%02x",
                math.floor(gr * 255 + 0.5),
                math.floor(gg * 255 + 0.5),
                math.floor(gb * 255 + 0.5))
            subParts[#subParts + 1] = string.format("|cff%sGS %d|r", gHex, math.floor(gsVal + 0.5))
        end
        if ilvlVal > 0 then
            subParts[#subParts + 1] = string.format("|cffcbd5e1iLvl %.1f|r", ilvlVal)
        end
        if guildVal then
            subParts[#subParts + 1] = "|cff40ff40<" .. guildVal .. ">|r"
        end
        gearFrame.subtitle:SetText(table.concat(subParts, "  |cff64748b•|r  "))
    end

    -- The Scanner cache is in-memory only, so a player scanned in a previous
    -- session has no gear to show. That is stated rather than shown as empty
    -- rows, because eleven blank lines read as a bug.
    local scanner = namespace.Scanner
    local cached = type(scanner) == "table"
        and type(scanner.GetRemote) == "function"
        and scanner.GetRemote(entry.guid)
        or nil
    local slots = (type(cached) == "table"
        and type(cached.revision) == "table"
        and cached.revision.slots
        or nil) --[[@as table?]]
    if type(slots) ~= "table" and type(scanner) == "table"
            and type(scanner.GetCurrent) == "function" then
        local myGUID = getPlayerGUID()
        local core = namespace.Core
        local guidMatch = (type(core) == "table" and type(core.SafeEquals) == "function")
            and core.SafeEquals(entry.guid, myGUID)
            or (not isSecretValue(entry.guid) and not isSecretValue(myGUID) and entry.guid == myGUID)
        if myGUID and guidMatch then
            local cur = scanner.GetCurrent()
            if type(cur) == "table" and type(cur.revision) == "table"
                    and type(cur.revision.slots) == "table" then
                cached = cur
                slots = cur.revision.slots --[[@as table?]]
            end
        end
    end

    -- Render precedence: fresh session > persisted gear > not-scanned.
    -- Session truth comes from the Scanner cache (in-memory only). When it
    -- has nothing renderable, the bounded RankDB gear table -- filled by D
    -- ingest and by the owner's own scans -- renders instead, dimmed with an
    -- age note so staleness reads as staleness, never as a live inspect.
    -- Persisted rows carry IDs only (never names, links, enchants or gems);
    -- an unresolvable ID renders the same item:<id> literal the
    -- session-missing path uses, never a spinner. Synced IDs feed the panel
    -- only: no GS is ever recomputed from them.
    local persistedMap, persistedT = nil, 0
    local persistedEnchMap, persistedIlsMap = nil, nil
    local myGUID = getPlayerGUID()
    local core = namespace.Core
    local isSelfEntry = (type(core) == "table" and type(core.SafeEquals) == "function")
        and core.SafeEquals(entry.guid, myGUID)
        or (not isSecretValue(entry.guid) and not isSecretValue(myGUID)
            and myGUID ~= nil and entry.guid == myGUID)

    if gearFrame.syncButton then
        if isSelfEntry then
            gearFrame.syncButton:Hide()
        else
            gearFrame.syncButton:Show()
        end
    end

    local sessionShown = (function()
        if type(slots) ~= "table" then
            return false
        end
        for index = 1, #SLOT_ROWS do
            if slotValueText(slots[SLOT_ROWS[index].slot]) then
                return true
            end
        end
        return false
    end)()
    if not sessionShown then
        local db = namespace.RankDB
        if type(db) == "table"
            and type(db.GetGear) == "function"
            and type(db.ParseGearIDs) == "function" then
            local row = db.GetGear(entry.guid)
            if type(row) == "table" and type(row.ids) == "string" then
                local ordered = db.ParseGearIDs(row.ids)
                if ordered then
                    persistedMap = {}
                    for _, pair in ipairs(ordered) do
                        local slotText, itemText = pair:match("^(%d+)=(%d+)$")
                        local slotID = tonumber(slotText)
                        local itemID = tonumber(itemText)
                        -- Zero is not an item (stored rows predate the
                        -- positive-ID rule): skip, never render "item:0".
                        if slotID and slotID > 0 and itemID and itemID > 0 then
                            persistedMap[slotID] = itemText
                        end
                    end
                    persistedT = tonumber(row.t) or 0
                    persistedEnchMap = parseSlotExtrasMap(row.ench)
                    persistedIlsMap = parseSlotExtrasMap(row.ils)
                end
            end
        end
    end

    -- Nothing renderable for this player, or persisted gear is older than 24h:
    -- ask peers for their gear once. The G; query is throttled per guid inside
    -- RankSync (20 s ring), so opening the panel again or re-rendering after a
    -- D; cannot spam the wire. Never ask for ourselves -- the owner's gear
    -- comes from the live scan.
    local hasPersisted = persistedMap ~= nil and next(persistedMap) ~= nil
    local stalePersisted = false
    if hasPersisted and persistedT > 0 then
        local serverClockFn = rawget(_G, "GetServerTime") --[[@as function?]]
        if type(serverClockFn) == "function" then
            local okNow, nowTs = pcall(serverClockFn)
            if okNow and not isSecretValue(nowTs) and type(nowTs) == "number" and (nowTs - persistedT) > 86400 then
                stalePersisted = true
            end
        end
    end
    if (not sessionShown and not hasPersisted) or (not sessionShown and stalePersisted) then
        local sync = namespace.RankSync
        if not isSelfEntry and type(sync) == "table"
            and type(sync.RequestGear) == "function" then
            pcall(sync.RequestGear, entry.guid)
        end
    end

    ---@param tex Texture?
    ---@param show boolean
    ---@param red number?
    ---@param green number?
    ---@param blue number?
    local function setDot(tex, show, red, green, blue)
        if type(tex) ~= "table" then return end
        if show then
            if type(tex.SetColorTexture) == "function" then
                tex:SetColorTexture(red or 1, green or 1, blue or 1, 1)
            end
            if type(tex.Show) == "function" then
                tex:Show()
            end
        else
            if type(tex.Hide) == "function" then
                tex:Hide()
            end
        end
    end

    local anyItem, anyPersisted = false, false
    local anyPersistedResolved = false
    for index = 1, #SLOT_ROWS do
        local spec = SLOT_ROWS[index]
        local slot = (type(slots) == "table" and slots[spec.slot] or nil) --[[@as table?]]
        local btn = gearFrame.rowButtons and gearFrame.rowButtons[index] or nil
        local value, itemIDValue, resolvedLink, resolvedIcon = nil, nil, nil, nil
        if slot then
            value, itemIDValue, resolvedLink, resolvedIcon = slotValueText(slot, true)
        end
        if value then
            anyItem = true
            gearFrame.rows[index]:SetText(slotLabel(spec) .. ":  " .. value)
            if btn then
                btn.itemID = itemIDValue
                btn.itemLink = resolvedLink
                if btn.icon then
                    if resolvedIcon and type(btn.icon.SetTexture) == "function" then
                        btn.icon:SetTexture(resolvedIcon)
                        btn.icon:Show()
                    else
                        btn.icon:Hide()
                    end
                end
            end
            local enchanted, socketed = slotDots(slot)
            setDot(gearFrame.dotEnchant[index], enchanted, 0.83, 0.66, 0.29)
            setDot(gearFrame.dotSocket[index], socketed, 0.35, 0.82, 0.48)
        elseif persistedMap and persistedMap[spec.slot] then
            anyPersisted = true
            local pItemID = tonumber(persistedMap[spec.slot])
            local pIlvl = persistedIlsMap and tonumber(persistedIlsMap[spec.slot]) or nil
            local pDisplay, pLink, pIcon = resolveGearItemDisplay(
                pItemID and math.floor(pItemID) or nil,
                nil,
                pIlvl ~= nil,
                pIlvl and math.floor(pIlvl) or nil
            )
            if pLink then
                anyPersistedResolved = true
                gearFrame.rows[index]:SetText(slotLabel(spec) .. ":  " .. (pDisplay or ""))
            else
                local fallbackText = "|cff808080" .. slotLabel(spec)
                    .. ":  item:" .. (persistedMap[spec.slot] or "") .. "|r"
                if pIlvl and pIlvl > 0 then
                    fallbackText = fallbackText .. "  |cff9e9e9e(" .. tostring(math.floor(pIlvl)) .. ")|r"
                end
                gearFrame.rows[index]:SetText(fallbackText)
            end
            if btn then
                btn.itemID = pItemID and math.floor(pItemID) or nil
                btn.itemLink = pLink
                if btn.icon then
                    if pIcon and type(btn.icon.SetTexture) == "function" then
                        btn.icon:SetTexture(pIcon)
                        btn.icon:Show()
                    else
                        btn.icon:Hide()
                    end
                end
            end
            local pEnch = persistedEnchMap and tonumber(persistedEnchMap[spec.slot]) or 0
            setDot(gearFrame.dotEnchant[index], pEnch > 0, 0.83, 0.66, 0.29)
            -- Persisted gems strip empty sockets and capacity, so completeness cannot be established.
            setDot(gearFrame.dotSocket[index], false)
        else
            gearFrame.rows[index]:SetText("|cff808080" .. slotLabel(spec) .. "|r")
            if btn then
                btn.itemID = nil
                btn.itemLink = nil
                if btn.icon then
                    btn.icon:Hide()
                end
            end
            setDot(gearFrame.dotEnchant[index], false)
            setDot(gearFrame.dotSocket[index], false)
        end
    end

    ---@type string
    local noteText = ""
    if anyItem then
        noteText = "Hover an item for tooltip  •  Shift-click to link"
    elseif anyPersisted then
        if persistedT > 0 then
            if anyPersistedResolved then
                noteText = "Last seen " .. formatRelativeTime(persistedT)
            else
                noteText = "Last synced " .. formatRelativeTime(persistedT) .. " (item IDs only)"
            end
        else
            if anyPersistedResolved then
                noteText = "Cached gear  •  Hover an item for tooltip"
            else
                noteText = "Synced gear (item IDs only)"
            end
        end
    elseif cached ~= nil then
        -- The session saw this player but yielded no renderable gear (scan in
        -- flight, failed, or uncached) and nothing persisted exists. That is
        -- "unavailable right now", not "never scanned" -- the old text claimed
        -- the latter and read as a verdict on the player.
        noteText = L["GEAR_DATA_UNAVAILABLE"]
            or "Gear data is unavailable for this player right now."
    else
        noteText = L["GEAR_NOT_SCANNED"]
            or "This player has not been scanned yet, so no gear is available."
    end

    local peakGs = tonumber(entry.peakGs) or (dbRec and tonumber(dbRec.peakGs)) or 0
    local peakIlvl = tonumber(entry.peakIlvl) or (dbRec and tonumber(dbRec.peakIlvl)) or 0
    if peakGs > 0 then
        local peakPart = string.format("Peak: %d GS", math.floor(peakGs + 0.5))
        if peakIlvl > 0 then
            peakPart = peakPart .. string.format(" (%.1f iLvl)", peakIlvl)
        end
        noteText = (noteText ~= "") and (noteText .. "  |  " .. peakPart) or peakPart
    end
    gearFrame.note:SetText(noteText)

    applyTopmost(gearFrame, GEAR_STRATA, GEAR_LEVEL)
    gearFrame:Show()
    -- Remember WHICH entry the panel is showing, so a rebuild can re-render
    -- it from live data instead of leaving the old rows on screen.
    gearEntry = entry
    return true
end

-- Re-render the gear panel when an inbound D; answer (or any other gear
-- update) lands for the guid already on screen. Called from RankSync's ingest
-- path; a no-op when the panel is closed or showing someone else.
---@param guid string?
---@return boolean
function RankBrowser.RefreshGearForGUID(guid)
    if type(guid) ~= "string" or isSecretValue(guid) then
        return false
    end
    if not gearEntry or type(gearEntry) ~= "table" or gearEntry.guid ~= guid then
        return false
    end
    if gearFrame == nil or gearFrame:IsShown() ~= true then
        return false
    end
    return RankBrowser.ShowGear(gearEntry)
end

--- Scroll the leaderboard to the top row.
function RankBrowser.ScrollToTop()
    local f = rankFrame
    if not f then
        RankBrowser.Toggle()
        return
    end
    if not f:IsShown() then
        RankBrowser.Toggle()
        return
    end
    jumpToPlayerPending = false
    scrollToOffset(f.scrollFrame, 0)
    RankBrowser.UpdateUI()
end

--- Scroll the leaderboard to the player's own rank.
function RankBrowser.TrackToPlayer()
    jumpToPlayerPending = true
    if rankFrame and rankFrame:IsShown() then
        RankBrowser.UpdateUI()
    else
        RankBrowser.Toggle()
    end
end

-- ---------------------------------------------------------------------------
-- Public: render
-- ---------------------------------------------------------------------------

-- "My Rank" feedback (A4/G8).
--
-- Jumping to a player the database does not hold lands on row 1, which reads
-- as the button doing nothing. The footer states why instead -- but only for
-- as long as the note is news: where timers exist it restores itself after a
-- couple of seconds, and a successful jump clears it outright. `token`
-- invalidates a pending restore when a newer notice supersedes the old one, so
-- a stale timer can never wipe a fresh note.
local footerNotice = nil
local footerNoticeToken = 0

---@param text string?
local function setFooterNotice(text)
    footerNotice = text
    footerNoticeToken = footerNoticeToken + 1
    if text == nil then
        return
    end
    local token = footerNoticeToken
    local timer = _G.C_Timer
    if type(timer) == "table" and type(timer.After) == "function" then
        timer.After(2, function()
            if token == footerNoticeToken then
                footerNotice = nil
                RankBrowser.UpdateUI()
            end
        end)
    end
end

-- Publish the empty state: the line under the list that says why the list
-- holds no rows.
--
-- ONE helper, so the "no database" path and the "no records" path cannot
-- disagree about how the state is published -- and so the "no database" path
-- can publish it at all, which it could not when the state was written out
-- inline at the END of UpdateUI: the early return for a missing database
-- skipped it, and the window was left with headers, an empty table and no
-- explanation at all.
---@param text string
---@return boolean
local function publishEmptyState(text)
    if not emptyStateText then
        return false
    end
    emptyStateText:SetText(text)
    emptyStateText:SetShown(true)
    return true
end

---@return boolean
function RankBrowser.IsShown()
    return (rankFrame and type(rankFrame.IsShown) == "function" and rankFrame:IsShown()) == true
end

--- Render only the visible slice of rows.
local function renderVisibleRows()
    if not rankFrame or not rankFrame:IsShown() then return end
    if type(lastView) ~= "table" then
        RankBrowser.UpdateUI()
        return
    end
    local view = lastView
    local totalCount = #view
    local scrollFrame = rankFrame.scrollFrame --[[@as TacoTipExtrasScrollFrame?]]
    local maxOffset = getMaxOffset(totalCount)
    local offset = 0
    if scrollFrame and type(_G.FauxScrollFrame_GetOffset) == "function" then
        offset = _G.FauxScrollFrame_GetOffset(scrollFrame)
    elseif scrollFrame and type(scrollFrame.offset) == "number" then
        offset = scrollFrame.offset
    end
    offset = math.min(math.max(0, offset), maxOffset)
    if scrollFrame and type(_G.FauxScrollFrame_Update) == "function" then
        _G.FauxScrollFrame_Update(scrollFrame, totalCount, NUM_ROWS, rowHeight())
    end
    local myGUID = getPlayerGUID()
    local gsRanks = lastGsRanks
    for i = 1, NUM_ROWS do
        local index = offset + i
        local row = rowFrames[i]
        if row then
            local entry = view[index]
            if entry then
                renderRow(row, entry, index, gsRanks and gsRanks[entry.guid] or index, myGUID)
            else
                row.isPlayer = false
                row.focused = false
                row.entry = nil
                row:Hide()
            end
        end
    end
    refreshFocusFlags()
end

RankBrowser.RenderVisibleRows = renderVisibleRows

--- Refresh leaderboard data and UI.
function RankBrowser.UpdateUI()
    if not rankFrame or not rankFrame:IsShown() then return end

    local db = namespace.RankDB
    if not db or type(db.GetLeaderboard) ~= "function" then
        -- A bare window is not an answer. The database is missing, so the
        -- list cannot be filled, and the player is told WHICH thing is
        -- missing instead of being left with an empty table that reads as
        -- "nobody is ranked".
        publishEmptyState(L["LB_DB_UNAVAILABLE"]
            or "The rank database is unavailable, so no rankings can be shown.")
        return
    end

    local data, totalCount = db.GetLeaderboard(nil, "All", currentClass, currentSearch, currentGuild)
    data = data or {}
    totalCount = totalCount or 0

    -- Best-in-view, so a colour means "how good is this HERE". Computed from
    -- the whole filtered set, not the visible page, so scrolling does not
    -- re-colour the same player. Also verify GS-descending order in the same
    -- single pass so the default GS-desc view skips allocating a 42k-entry
    -- gsRanks hash map (~4 MB GC per refresh on large realms).
    viewBestGS, viewBestILVL, viewTotal = 0, 0, totalCount
    local viewSumGS = 0
    local isGSDescending = true
    ---@type number?
    local prevGS = nil
    for index = 1, #data do
        local entry = data[index]
        if type(entry) == "table" then
            local gs = tonumber(entry.gs)
            local ilvl = tonumber(entry.ilvl)
            if gs then
                if gs > viewBestGS then viewBestGS = gs end
                viewSumGS = viewSumGS + gs
            end
            if ilvl and ilvl > viewBestILVL then viewBestILVL = ilvl end
            local gsVal = gs or 0
            if prevGS ~= nil and gsVal > prevGS then
                isGSDescending = false
            end
            prevGS = gsVal
        end
    end

    -- The display order follows the current column AND direction (A2/G2).
    -- GearScore-descending is what RankDB already hands back, so the common
    -- case passes that array straight through with zero gsRanks allocation.
    local view
    ---@type table<string, number>?
    local gsRanks = nil
    if currentSort == "gs" and not sortAsc and isGSDescending then
        view = data
    else
        gsRanks = buildGearScoreRanks(data)
        if currentSort == "gs" and not sortAsc then
            view = data
        else
            view = sortEntries(data, currentSort, sortAsc)
        end
    end

    -- W6 summary strip: pool size, top GS, realm-average GS over the fetched
    -- view (one piggybacked linear pass, no stored aggregate). Pool 0 stays
    -- hidden -- the empty state speaks; the strip never reports "0 players".
    if statStrip then
        if totalCount == 0 then
            statStrip:Hide()
        else
            local avg = (#data > 0) and math.floor(viewSumGS / #data + 0.5) or 0
            statStrip:SetText(string.format(
                L["LB_STAT_STRIP"] or "%d players | Top %d | Avg %d",
                totalCount, viewBestGS, avg))
            statStrip:Show()
        end
    end

    local scrollFrame = rankFrame.scrollFrame --[[@as TacoTipExtrasScrollFrame?]]
    local maxOffset = getMaxOffset(totalCount)

    -- Consume the jump request exactly once.
    local jumpNow = jumpToPlayerPending
    jumpToPlayerPending = false

    local offset
    if jumpNow then
        -- Jump by the player's position in the CURRENT view, so "open on my
        -- rank" lands on the player regardless of the sort last chosen.
        local playerIndex = findPlayerRowIndex(view)
        if playerIndex then
            offset = math.min(maxOffset, math.max(0, playerIndex - math.floor(NUM_ROWS / 2)))
            setFooterNotice(nil)
        else
            -- The player is not in this view -- no record at all, or filtered
            -- out. Landing silently on row 1 looks like a broken button, so
            -- the footer says why instead, transiently (A4/G8).
            offset = 0
            setFooterNotice(L["LB_NOT_ESTABLISHED"] or "Not ranked yet")
        end
        scrollToOffset(scrollFrame, offset)
    end

    local myGUID = getPlayerGUID()

    -- W9 focus anchor: the last rendered view is what keyboard movement walks,
    -- and a re-sort re-anchors the focused ENTRY by guid (or clears it when
    -- the entry left the view) -- never a stale row index.
    lastView = view
    lastGsRanks = gsRanks
    if focusedEntry then
        local found = nil
        for i = 1, #view do
            if type(view[i]) == "table" and view[i].guid == focusedEntry.guid then
                found = view[i]
                break
            end
        end
        focusedEntry = found
    end

    renderVisibleRows()

    -- State line under the list. First-run and no-match are different stories
    -- and now say different things; a database holding only the player gets
    -- its own line, because "nobody is ranked but you" otherwise reads as
    -- broken (A1/G1). All three strings already ship translated in every
    -- locale -- only the choice among them is new.
    if emptyStateText then
        if totalCount == 0 then
            local filtersActive = currentClass ~= "ALL" or currentSearch ~= ""
                or currentGuild ~= ""
            if filtersActive then
                publishEmptyState(L["LB_EMPTY_FILTERS"] or "No players match the current filters.")
            else
                publishEmptyState(L["LB_EMPTY"] or "No records yet. Scores sync while you play.")
            end
        elseif totalCount == 1 and currentClass == "ALL" and currentSearch == ""
            and myGUID ~= nil and type(view[1]) == "table" and view[1].guid == myGUID then
            publishEmptyState(L["LB_ONLY_YOU"] or "Only your own character is registered on this realm so far.")
        else
            emptyStateText:Hide()
        end
    end

    -- Footer: the player's personal standing plus the size of the pool.
    -- GetPlayerRank returns four values, not a table.
    if rankFrame.footerText and type(db.GetPlayerRank) == "function" then
        local ovRank, fRank, cRank, totalTracked
        if myGUID then
            ovRank, fRank, cRank, totalTracked = db.GetPlayerRank(myGUID)
        end
        if ovRank then
            rankFrame.footerText:SetText(string.format(
                L["LB_FOOTER_STANDING"]
                    or "Your Standing: #%d Overall | #%d Faction | #%d Class  -  %d players tracked",
                ovRank, fRank or ovRank, cRank or ovRank, totalTracked or 0))
            rankFrame.footerText:SetTextColor(TEXT_R, TEXT_G, TEXT_B)
        else
            rankFrame.footerText:SetText(string.format(
                L["LB_FOOTER_NO_RANK"] or "%d players tracked - you have no ranking yet",
                totalTracked or totalCount))
            rankFrame.footerText:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
        end
    end

    -- A transient "My Rank" note overrides the standing line for its beat
    -- (A4/G8). Brand-coloured so it reads as feedback rather than as the
    -- standing line it replaces.
    if footerNotice and rankFrame.footerText then
        rankFrame.footerText:SetText(footerNotice)
        rankFrame.footerText:SetTextColor(BRAND_R, BRAND_G, BRAND_B)
    end
end

-- ---------------------------------------------------------------------------
-- Row construction
-- ---------------------------------------------------------------------------

---@class TacoTipExtrasRankRow : Button
---@field entry table?
---@field hovered boolean?
---@field focused boolean?
---@field isPlayer boolean?
---@field gsRank number?
---@field overlay Texture?
---@field classBar Texture?
---@field specIconTexture Texture?
---@field hasSpecIcon boolean?
---@field classIconTexture Texture?
---@field hasClassIcon boolean?
---@field freshTick Texture?
---@field youTag FontString?
---@field rankText FontString
---@field nameText FontString
---@field guildText FontString
---@field specText FontString
---@field gsText FontString
---@field ilvlText FontString
---@field levelText FontString
---@field seenText FontString

---@param parent Frame
---@param index integer
---@return TacoTipExtrasRankRow
local function createRow(parent, index)
    local g = _G
    local row = g.CreateFrame("Button", nil, parent) --[[@as TacoTipExtrasRankRow]]
    row:SetSize(ROW_WIDTH, rowHeight())
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", ROW_LEFT, rowTop() - (index - 1) * rowHeight())
    row.isPlayer = false
    row.hovered = false
    row.focused = false

    -- Blizzard list highlight (W3): the standard QuestTitleHighlight texture
    -- behind the brand overlay. Guarded: without the method the overlay-only
    -- hover below is visually identical to today.
    local setHighlight = widgetMethod(row, "SetHighlightTexture")
    if type(setHighlight) == "function" then
        pcall(setHighlight, row, "Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    end

    -- Zebra stripe.
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if index % 2 == 0 then
        bg:SetColorTexture(1, 1, 1, 0.05)
    else
        bg:SetColorTexture(0, 0, 0, 0.15)
    end

    -- Hover / "you are here" overlay, drawn above the stripe.
    local overlay = row:CreateTexture(nil, "BACKGROUND")
    overlay:SetAllPoints()
    overlay:SetColorTexture(BRAND_R, BRAND_G, BRAND_B, 1)
    overlay:SetAlpha(0)
    row.overlay = overlay

    -- Thin class-colour bar down the left edge.
    local classBar = row:CreateTexture(nil, "ARTWORK")
    classBar:SetPoint("LEFT", row, "LEFT", 0, 0)
    classBar:SetSize(3, rowHeight())
    classBar:SetColorTexture(1, 1, 1, 0.85)
    row.classBar = classBar

    -- Specialization icon, immediately left of the spec text.
    --
    -- Anchored to the SPEC COLUMN, not to a fixed offset: the spec text
    -- starts at the column's x, so the icon's right edge sits ICON_GAP to the
    -- left of it and the two can never overlap.
    local specColumn = COLUMN_BY_KEY["spec"]
    local specIconTexture = row:CreateTexture(nil, "ARTWORK")
    specIconTexture:SetPoint(
        "RIGHT",
        row,
        "LEFT",
        specColumn.x - ICON_GAP,
        0
    )
    specIconTexture:SetSize(14, 14)
    specIconTexture:Hide()
    row.specIconTexture = specIconTexture

    -- Class icon beside the row name (W2): same 14px treatment as the spec
    -- icon, resolved at render through GetClassAtlas. Hidden until then.
    local nameColumn = COLUMN_BY_KEY["name"]
    local classIconTexture = row:CreateTexture(nil, "ARTWORK")
    classIconTexture:SetPoint(
        "RIGHT",
        row,
        "LEFT",
        nameColumn.x - ICON_GAP,
        0
    )
    classIconTexture:SetSize(14, 14)
    classIconTexture:Hide()
    row.classIconTexture = classIconTexture
    row.hasClassIcon = false

    -- Fresh-row tick (W7): a 2px brand-colour edge reusing the tab
    -- highlight's colour approach. Paint-only, never stored, never sorted on.
    local freshTick = row:CreateTexture(nil, "ARTWORK")
    freshTick:SetPoint("LEFT", row, "LEFT", 0, 0)
    freshTick:SetSize(2, rowHeight())
    freshTick:SetColorTexture(BRAND_R, BRAND_G, BRAND_B, 0.9)
    freshTick:Hide()
    row.freshTick = freshTick

    for _, col in ipairs(COLUMNS) do
        local fs = row:CreateFontString(nil, "ARTWORK", col.template)
        fs:SetPoint("LEFT", row, "LEFT", col.x, 0)
        fs:SetWidth(col.width)
        fs:SetJustifyH(col.justify)
        row[col.key .. "Text"] = fs
    end

    -- "YOU" marker on the player's row.
    --
    -- Anchored to the ROW's right edge, so it stays clear of the last column
    -- however wide the columns get.
    local youTag = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    youTag:SetPoint("LEFT", row, "LEFT", ROW_WIDTH - 36, 0)
    youTag:SetWidth(32)
    youTag:SetJustifyH("CENTER")
    youTag:SetText(L["LB_YOU"] or "YOU")
    youTag:SetTextColor(BRAND_R, BRAND_G, BRAND_B)
    youTag:Hide()
    row.youTag = youTag

    -- Hover: highlight plus the detail tooltip.
    -- SetScript, not HookScript -- these are fresh rows with no template
    -- scripts, and HookScript raises on an undeclared script.
    row:SetScript("OnEnter", ---@param self TacoTipExtrasRankRow
        function(self)
            self.hovered = true
            applyRowOverlay(self)
            if self.entry then
                showRowTooltip(self, self.entry)
            end
        end)
    row:SetScript("OnLeave", ---@param self TacoTipExtrasRankRow
        function(self)
            self.hovered = false
            applyRowOverlay(self)
            hideRowTooltip()
        end)

    -- Click opens the gear panel. The row keeps its own entry, so the handler
    -- needs no lookup and cannot open the wrong player after a re-sort -- the
    -- classic bug with index-based handlers.
    row:SetScript("OnClick", ---@param self TacoTipExtrasRankRow
        function(self)
            return RankBrowser.ShowGear(self.entry)
        end)

    return row
end

-- ---------------------------------------------------------------------------
-- UI construction
-- ---------------------------------------------------------------------------

-- Sort indicator: a brand underline beneath whichever column is active, plus a
-- one-line readout so the active order is never guesswork. Declared at module
-- scope (not inside CreateUI) so it is a local, not a stray global.
--- Refresh column sort highlight indicators.
local function refreshSortHeaders()
    for _, col in ipairs(COLUMNS) do
        local header = col.header --[[@as table?]]
        if header and header.sortHighlight then
            if currentSort == col.key then
                header.sortHighlight:Show()
            else
                header.sortHighlight:Hide()
            end
        end
    end
    if sortHint then
        -- The arrow reports the DIRECTION, not the column (A2/G2): it used to
        -- hard-code "up" for last-seen while the list below it sorted down.
        local arrow = sortAsc and ARROW_UP or ARROW_DOWN
        local sortLabelKey = SORTS[currentSort] --[[@as string?]]
        local sortLabel = (type(sortLabelKey) == "string") and (L[sortLabelKey] or "") or ""
        sortHint:SetText(string.format(
            L["LB_SORTED_BY"] or "Sorted by %s %s",
            sortLabel,
            arrow))
    end
end

--- Refresh class filter dropdown label.
local function refreshClassFilterLabel()
    if not classFilterButton then return end
    if type(_G.UIDropDownMenu_SetText) == "function" then
        _G.UIDropDownMenu_SetText(classFilterButton, currentClass == "ALL" and (L["LB_FILTER_ALL"] or "All Classes") or currentClass)
    end
end

local guildSearchFlushPending = false

--- Flush debounced player name search.
local function flushSearch()
    searchFlushPending = false
    RankBrowser.UpdateUI()
end

--- Flush debounced guild search.
local function flushGuildSearch()
    guildSearchFlushPending = false
    RankBrowser.UpdateUI()
end

---@param f table
---@param g table
---@param searchLabel FontString
---@return boolean
local function buildBrowserFilters(f, g, searchLabel)
    local guildSearch
    do
        local okGuild, guildFrame = pcall(g.CreateFrame, "EditBox", nil, f, "InputBoxTemplate")
        if okGuild and type(guildFrame) == "table" then
            guildSearch = guildFrame
        else
            okGuild, guildFrame = pcall(g.CreateFrame, "EditBox", nil, f)
            if not okGuild or type(guildFrame) ~= "table" then return false end
            guildSearch = guildFrame
        end
    end
    guildSearch:SetSize(130, 22)
    guildSearch:SetPoint("RIGHT", searchLabel, "LEFT", -8, 0)
    if guildSearch.SetAutoFocus then
        guildSearch:SetAutoFocus(false)
    end
    ---@param self EditBox
    local function onGuildSearchChanged(self)
        currentGuild = self:GetText() or ""
        local timer = _G.C_Timer
        if type(timer) == "table" and type(timer.After) == "function" then
            if not guildSearchFlushPending then
                guildSearchFlushPending = true
                pcall(timer.After, 0.2, flushGuildSearch)
            end
        else
            RankBrowser.UpdateUI()
        end
    end
    guildSearch:SetScript("OnTextChanged", onGuildSearchChanged)
    local guildLabel = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall") --[[@as FontString]]
    guildLabel:SetPoint("RIGHT", guildSearch, "LEFT", -8, 0)
    guildLabel:SetText(L["LB_GUILD"] or "Guild:")

    local myGuildBtn = g.CreateFrame("Button", nil, f, "UIPanelButtonTemplate") --[[@as Button]]
    myGuildBtn:SetSize(74, 22)
    myGuildBtn:SetPoint("RIGHT", guildLabel, "LEFT", -8, 0)
    myGuildBtn:SetText("My Guild")
    myGuildBtn:SetScript("OnClick", function()
        local apiGuild = rawget(g, "GetGuildInfo") --[[@as function?]]
        local pGuild = nil
        if type(apiGuild) == "function" then
            local okG, gn = pcall(apiGuild, "player")
            if okG and type(gn) == "string" and not isSecretValue(gn) and gn ~= "" then
                pGuild = gn
            end
        end
        if not pGuild then return end
        if string.lower(currentGuild or "") == string.lower(pGuild) then
            guildSearch:SetText("")
        else
            guildSearch:SetText(pGuild)
        end
    end)
    myGuildBtn:SetScript("OnEnter", ---@param self Button
        function(self)
        local tip = rawget(g, "GameTooltip") --[[@as GameTooltip?]]
        if not tip or type(tip) ~= "table" or type(tip.SetOwner) ~= "function" then return end
        local apiGuild = rawget(g, "GetGuildInfo") --[[@as function?]]
        local pGuild = nil ---@type string?
        if type(apiGuild) == "function" then
            local okG, gn = pcall(apiGuild, "player")
            if okG and type(gn) == "string" and not isSecretValue(gn) and gn ~= "" then
                pGuild = gn
            end
        end
        tip:SetOwner(self, "ANCHOR_TOP")
        if type(tip.ClearLines) == "function" then
            tip:ClearLines()
        end
        tip:AddLine("Filter by My Guild", 1, 0.82, 0)
        if pGuild then
            tip:AddLine("Toggle filter for <" .. pGuild .. ">", 0.8, 0.9, 1)
        else
            tip:AddLine("Not currently in a guild", 0.65, 0.65, 0.65)
        end
        if type(tip.Show) == "function" then
            tip:Show()
        end
    end)
    myGuildBtn:SetScript("OnLeave", function()
        local tip = rawget(g, "GameTooltip") --[[@as GameTooltip?]]
        if type(tip) == "table" and type(tip.Hide) == "function" then
            tip:Hide()
        end
    end)

    local classDD = g.CreateFrame("Frame", "TacoTipRankClassFilter", f, "UIDropDownMenuTemplate") --[[@as Frame]]
    classDD:SetPoint("RIGHT", myGuildBtn, "LEFT", -16, 0)
    classFilterButton = classDD
    if type(g.UIDropDownMenu_Initialize) == "function" and type(g.UIDropDownMenu_AddButton) == "function" then
        g.UIDropDownMenu_Initialize(classDD, function()
            ---@param text string
            ---@param value string
            local function entryFor(text, value)
                local icon = nil
                if value ~= "ALL" then
                    icon = classAtlasOf(value)
                end
                return {
                    text = text,
                    value = value,
                    icon = icon,
                    func = function()
                        currentClass = value
                        refreshClassFilterLabel()
                        RankBrowser.UpdateUI()
                    end,
                }
            end
            g.UIDropDownMenu_AddButton(entryFor(L["LB_FILTER_ALL"] or "All Classes", "ALL"))
            for _, className in ipairs(CLASS_ORDER) do
                g.UIDropDownMenu_AddButton(entryFor(L["CLASS_" .. className] or className, className))
            end
        end, nil, nil)
    end
    refreshClassFilterLabel()
    return true
end

---@param f Frame|{ headerWidgets: table[]?, sortHint: FontString? }
---@param g table
local function buildBrowserHeaders(f, g)
    for _, col in ipairs(COLUMNS) do
        local isSortable = false
        for _, key in ipairs(SORTABLE_COLUMNS) do
            if key == col.key then isSortable = true end
        end

        ---@type Button|FontString
        local header
        if isSortable then
            local btn = g.CreateFrame("Button", nil, f, "UIPanelButtonTemplate") --[[@as Button|{ sortHighlight: Texture? }]]
            btn:SetSize(col.width, 20)
            btn:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT + col.x, headerTop() - 2)
            btn:SetText(col.headerText or L[col.label] or col.fallback or col.label)
            btn:SetScript("OnClick", function()
                if currentSort == col.key then
                    sortAsc = not sortAsc
                else
                    currentSort = col.key
                    sortAsc = false
                end
                refreshSortHeaders()
                RankBrowser.ScrollToTop()
            end)
            btn:SetScript("OnEnter", function()
                if btn.sortHighlight then
                    btn.sortHighlight:Show()
                end
            end)
            btn:SetScript("OnLeave", function()
                if btn.sortHighlight and currentSort ~= col.key then
                    btn.sortHighlight:Hide()
                end
            end)

            local underline = btn:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
            underline:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, -1)
            underline:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, -1)
            underline:SetHeight(2)
            underline:SetColorTexture(BRAND_R, BRAND_G, BRAND_B, 0.9)
            underline:Hide()
            btn.sortHighlight = underline
            header = btn --[[@as Button]]
        else
            local fs = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
            fs:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT + col.x, headerTop() - 6)
            fs:SetWidth(col.width)
            fs:SetJustifyH(col.justify)
            fs:SetText(col.headerText or L[col.label] or col.fallback or col.label)
            header = fs
        end
        col.header = header
        local hw = f.headerWidgets or {}
        hw[#hw + 1] = header
        f.headerWidgets = hw
    end

    sortHint = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    sortHint:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT, hintTop())
    f.sortHint = sortHint
    refreshSortHeaders()

    local separator = f:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
    separator:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT, headerTop() - BAND_HEADER + 1)
    separator:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, headerTop() - BAND_HEADER + 1)
    separator:SetHeight(1)
    separator:SetColorTexture(1, 1, 1, 0.15)
end

---@param f Frame|{ footerText: FontString?, scanButton: Button?, progressBar: StatusBar?, scanStatus: FontString? }
---@param g table
local function buildBrowserFooterAndProgress(f, g)
    local footer = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", ROW_LEFT, footerBottom() + 4)
    footer:SetText(L["LB_LOADING"] or "Loading rankings...")
    f.footerText = footer

    local topButton = g.CreateFrame("Button", nil, f, "UIPanelButtonTemplate") --[[@as Button]]
    topButton:SetSize(80, 22)
    topButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -126, footerBottom())
    topButton:SetText(L["LB_TOP"] or "Top")
    topButton:SetScript("OnClick", function()
        RankBrowser.ScrollToTop()
    end)

    local meButton = g.CreateFrame("Button", nil, f, "UIPanelButtonTemplate") --[[@as Button]]
    meButton:SetSize(90, 22)
    meButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -34, footerBottom())
    meButton:SetText(L["LB_MY_RANK_ARROW"] or "My Rank")
    meButton:SetScript("OnClick", function()
        RankBrowser.TrackToPlayer()
    end)

    local scanButton = g.CreateFrame("Button", nil, f, "UIPanelButtonTemplate") --[[@as Button]]
    scanButton:SetSize(140, 22)
    scanButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -210, footerBottom())
    RankBrowser.StyleScanButton(scanButton, true)
    f.scanButton = scanButton

    local bar = g.CreateFrame("StatusBar", nil, f) --[[@as StatusBar|{ text: FontString? }]]
    bar:SetSize(ROW_WIDTH, PROGRESS_BAR_HEIGHT)
    bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", ROW_LEFT, progressBottom())
    if type(bar.CreateTexture) == "function" then
        local track = bar:CreateTexture(nil, "BACKGROUND") --[[@as Texture]]
        if track and type(track.SetAllPoints) == "function" then
            track:SetAllPoints(bar --[[@as StatusBar]])
            if type(track.SetColorTexture) == "function" then
                pcall(track.SetColorTexture, track, 0.08, 0.08, 0.11, 0.85)
            end
        end
    end
    if type(bar.SetStatusBarTexture) == "function" then
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    end
    if type(bar.SetStatusBarColor) == "function" then
        bar:SetStatusBarColor(0.66, 0.48, 0.86)
    end
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:Hide()
    f.progressBar = bar

    local progressText = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    progressText:SetPoint("LEFT", bar, "LEFT", 2, 0)
    progressText:SetText("")
    bar.text = progressText

    local scanStatus = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    scanStatus:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", ROW_LEFT,
        progressBottom() + PROGRESS_BAR_HEIGHT + 4)
    scanStatus:SetText("")
    scanStatus:Hide()
    f.scanStatus = scanStatus
end

---@param f Frame
local function wireBrowserScripts(f)
    f:SetScript("OnShow", function()
        f._onShowUpdated = true
        markSessionStart()
        jumpToPlayerPending = true
        RankBrowser.UpdateUI()
        RankBrowser.RefreshProgress()
    end)

    f:SetScript("OnHide", function()
        RankBrowser.CloseGear()
    end)

    local enableKeyboard = widgetMethod(f, "EnableKeyboard")
    if type(enableKeyboard) == "function" then
        pcall(enableKeyboard, f, true)
    end
    f:SetScript("OnKeyDown", function(_, key)
        if not f:IsShown() then
            return
        end
        local swallow = widgetMethod(f, "SetPropagateKeyboardInput")
        if type(swallow) ~= "function" then
            swallow = nil
        elseif type(_G.InCombatLockdown) == "function" then
            local okC, inCombat = pcall(_G.InCombatLockdown)
            if okC and inCombat == true then
                swallow = nil
            end
        end
        if key == "UP" or key == "Up" then
            moveFocus(-1)
            if type(swallow) == "function" then pcall(swallow, f, false) end
        elseif key == "DOWN" or key == "Down" then
            moveFocus(1)
            if type(swallow) == "function" then pcall(swallow, f, false) end
        elseif key == "ENTER" or key == "Enter" then
            if focusedEntry then
                RankBrowser.ShowGear(focusedEntry)
            end
            if type(swallow) == "function" then pcall(swallow, f, false) end
        else
            if type(swallow) == "function" then pcall(swallow, f, true) end
        end
    end)

    f:SetScript("OnUpdate", function(self, elapsed)
        if not self.scanning then
            return
        end
        self.progressAccum = (self.progressAccum or 0) + (elapsed or 0)
        if self.progressAccum < 0.25 then
            return
        end
        self.progressAccum = 0
        RankBrowser.RefreshProgress()
    end)
end

---@return Frame?
function RankBrowser.CreateUI()
    if rankFrame then return rankFrame end
    local g = _G
    if type(g.CreateFrame) ~= "function" then return nil end

    -- W10 ButtonFrame chrome: standard panel frame (portrait/inset on the
    -- Classic family, ButtonFrameBase on Mainline) with the hand-rolled
    -- DialogFrame backdrop as the pixel-identical fallback. Family inheritance
    -- differs, so no child ($parentTitle/$parentInset) is ever assumed --
    -- everything below resolves post-create behind nil-guards.
    local templateOK = false
    local ok, f = pcall(g.CreateFrame, "Frame", "TacoTipRankFrame", g.UIParent, "ButtonFrameTemplate")
    if ok and type(f) == "table" then
        templateOK = true
    else
        ok, f = pcall(g.CreateFrame, "Frame", "TacoTipRankFrame", g.UIParent, "BackdropTemplate")
    end
    if not ok or type(f) ~= "table" then
        ok, f = pcall(g.CreateFrame, "Frame", "TacoTipRankFrame", g.UIParent)
    end
    if not ok or type(f) ~= "table" then return nil end

    local core = namespace.Core
    if type(core) == "table" and type(core.SafeBackdropSetupTextureCoordinates) == "function" then
        f.SetupTextureCoordinates = core.SafeBackdropSetupTextureCoordinates
    end

    -- The client's CreateFrame leaves a NEW frame VISIBLE, and no template
    -- hides it.
    --
    -- Blizzard's own panels carry `hidden="true"` on the FRAME, never on the
    -- template -- origin/classic_era
    --   Interface/AddOns/Blizzard_AddOnList/AddonList.xml:120
    --     <Frame name="AddonList" enableMouse="true" inherits="ButtonFrameTemplate"
    --             mixin="AddonListMixin" hidden="true">
    --   Interface/AddOns/Blizzard_UIPanels_Game/Blizzard_GameMenu.xml
    --     (GameMenuFrame, likewise hidden="true" on the frame)
    -- and Blizzard's code creates frames and then HIDES them explicitly --
    -- origin/classic_era
    --   Interface/AddOns/Blizzard_Calendar/Classic/Blizzard_Calendar.lua
    --     eventButton = CreateFrame("Button", eventButtonPrefix..i, button,
    --         "CalendarDayEventButtonTemplate");
    --     ...
    --     eventButton:Hide();
    --
    -- So a browser window created with ButtonFrameTemplate would be ON SCREEN
    -- from the moment it was created, and the FIRST toggle would HIDE it
    -- instead of showing it. The window is opened by a toggle, so it is hidden
    -- here, explicitly, rather than relying on a default the client does not
    -- have.
    if type(f.Hide) == "function" then
        pcall(f.Hide, f)
    end

    -- W11 density constrains the W10 geometry rework: the setting is read once
    -- per construction so the inset math below is parameterized once. Default
    -- OFF keeps today's geometry; a non-boolean value repairs to compact.
    --
    -- It is read BEFORE the frame is sized, because the table band's height
    -- is the rows and the rows' height depends on it.
    do
        local comfortable = false
        local getSettings = type(core) == "table" and core.GetSettings or nil
        if type(getSettings) == "function" then
            local okSettings, live = pcall(getSettings)
            if okSettings and type(live) == "table" and live.comfortableRows == true then
                comfortable = true
            end
        end
        currentRowHeight = comfortable and 32 or ROW_HEIGHT
    end
    chromePad = templateOK and 28 or 0

    -- The frame's height is the sum of the bands, and the band offsets come
    -- from the same sum -- so a band can never be given space another band
    -- already has, and the table band is exactly the rows.
    applyBandLayout(f)
    f:SetPoint("CENTER", g.UIParent, "CENTER", 0, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    -- Above the Blizzard settings surfaces (GameMenu DIALOG-toplevel on
    -- Classic, SettingsPanel HIGH-toplevel on Mainline): applied here so the
    -- RebuildUI path gets it too, not only Toggle.
    applyTopmost(f, BROWSER_STRATA, BROWSER_LEVEL)

    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true,
            tileSize = 32,
            edgeSize = 24,
            insets = { left = 8, right = 8, top = 8, bottom = 8 },
        })
    end
    -- Explicit alpha matching the gear panel (PANEL_BACKDROP_ALPHA), so the
    -- two panels read as one surface.
    if type(f.SetBackdropColor) == "function" then
        f:SetBackdropColor(0, 0, 0, PANEL_BACKDROP_ALPHA)
    end

    -- Title. When the ButtonFrame template already provides its own title
    -- text, reuse it (set the text, create nothing); otherwise build ours in
    -- the title band.
    local titleObj = providedTitle --[[@as FontString?]]
    if templateTitle and titleObj and type(titleObj.SetText) == "function" then
        titleObj:SetText(L["LB_TITLE"] or "TacoTip GearScore Leaderboard")
    else
        local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge") --[[@as FontString]]
        title:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT, titleTop())
        title:SetText(L["LB_TITLE"] or "TacoTip GearScore Leaderboard")
    end

    -- Same for the close button: the template's own wins when present.
    if type(rawget(g, "TacoTipRankFrameCloseButton")) ~= "table" then
        local close = g.CreateFrame("Button", nil, f, "UIPanelCloseButton") --[[@as Button]]
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    end

    -- Whole-server scope. There is deliberately NO Alliance/Horde split: the
    -- leaderboard ranks the entire realm, and a faction filter would only ever
    -- hide the players you want to compare yourself against.
    local scopeLabel = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall") --[[@as FontString]]
    scopeLabel:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT, controlTop())
    scopeLabel:SetText(L["LB_REALM"] or "Whole Realm")

    -- Active-scope underline, sitting under the scope label.
    tabHighlight = f:CreateTexture(nil, "ARTWORK") --[[@as Texture]]
    tabHighlight:SetColorTexture(BRAND_R, BRAND_G, BRAND_B, 0.9)
    tabHighlight:SetHeight(2)
    tabHighlight:SetPoint("BOTTOMLEFT", scopeLabel, "BOTTOMLEFT", 0, -3)
    tabHighlight:SetPoint("BOTTOMRIGHT", scopeLabel, "BOTTOMRIGHT", 0, -3)

    -- W6 summary strip: one muted line under the control row answering "how
    -- big is this board" (pool size, top GS, realm-average GS), recomputed per
    -- render from rows already in hand. Hidden until the first UpdateUI paint
    -- (the footer carries LB_LOADING before that) and whenever the pool is
    -- empty (the empty state speaks; the strip stays silent).
    statStrip = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall") --[[@as FontString]]
    statStrip:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT, statTop())
    statStrip:SetText("")
    statStrip:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    statStrip:Hide()
    f.statStrip = statStrip

    -- Search box (right of the control row). W1 SearchBoxTemplate: the
    -- standard search affordance (magnifier, clear button, instruction text),
    -- with the current InputBoxTemplate construction as the fallback.
    local search
    local okSearch, searchFrame = pcall(g.CreateFrame, "EditBox", nil, f, "SearchBoxTemplate")
    if okSearch and type(searchFrame) == "table" then
        search = searchFrame
    else
        -- Same three-level shape as the W10 chrome above: InputBox fallback,
        -- then a plain EditBox last resort. Both-templates-absent must degrade,
        -- never raise -- total failure refuses construction like line 1704.
        okSearch, searchFrame = pcall(g.CreateFrame, "EditBox", nil, f, "InputBoxTemplate")
        if okSearch and type(searchFrame) == "table" then
            search = searchFrame
        else
            okSearch, searchFrame = pcall(g.CreateFrame, "EditBox", nil, f)
            if not okSearch or type(searchFrame) ~= "table" then return nil end
            search = searchFrame
        end
    end
    search:SetSize(130, 22)
    search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, controlTop())
    if search.SetAutoFocus then
        search:SetAutoFocus(false)
    end
    -- W5 debounce: one 0.2s C_Timer flush per keystroke burst instead of a
    -- full re-sort per keystroke on 20k-row realms. Guarded: without C_Timer
    -- the search renders synchronously, exactly today's behaviour.
    ---@param self EditBox
    local function onSearchTextChanged(self)
        currentSearch = self:GetText() or ""
        local timer = _G.C_Timer
        if type(timer) == "table" and type(timer.After) == "function" then
            if not searchFlushPending then
                searchFlushPending = true
                timer.After(0.2, flushSearch)
            end
        else
            RankBrowser.UpdateUI()
        end
    end
    search:SetScript("OnTextChanged", onSearchTextChanged)
    local searchLabel = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall") --[[@as FontString]]
    searchLabel:SetPoint("RIGHT", search, "LEFT", -8, 0)
    searchLabel:SetText(L["LB_SEARCH"] or "Search:")

    if not buildBrowserFilters(f, g, searchLabel) then
        return nil
    end

    buildBrowserHeaders(f, g)

    -- FauxScrollFrame hosting the virtual rows. It spans the TABLE band
    -- exactly -- the rows and nothing else -- so the last row's bottom meets
    -- the progress band's top and cannot collide with the progress rail.
    local sf = g.CreateFrame("ScrollFrame", "TacoTipRankScrollFrame", f, "FauxScrollFrameTemplate") --[[@as TacoTipExtrasScrollFrame]]
    sf:SetPoint("TOPLEFT", f, "TOPLEFT", ROW_LEFT, rowTop())
    sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -40, tableBottom())
    ---@param self TacoTipExtrasScrollFrame
    ---@param ofs number
    local function onRankVerticalScroll(self, ofs)
        if type(g.FauxScrollFrame_OnVerticalScroll) == "function" then
            g.FauxScrollFrame_OnVerticalScroll(self, ofs, rowHeight(), RankBrowser.RenderVisibleRows)
        end
    end
    sf:SetScript("OnVerticalScroll", onRankVerticalScroll)
    f.scrollFrame = sf

    -- Rows.
    for i = 1, NUM_ROWS do
        rowFrames[i] = createRow(f, i)
    end

    -- State line under the list: first-run, no-match or only-you (A1/G1; the
    -- message is chosen per render in UpdateUI). Exposed on the frame like
    -- footerText/progressBar so the harness can read the state it renders.
    emptyStateText = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight") --[[@as FontString]]
    emptyStateText:SetPoint("TOP", sf, "TOP", 0, -math.floor(tableBandHeight / 2))
    emptyStateText:SetText(L["LB_EMPTY_FILTERS"] or "No players match the current filters.")
    emptyStateText:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    emptyStateText:Hide()
    f.emptyStateText = emptyStateText

    buildBrowserFooterAndProgress(f, g)

    wireBrowserScripts(f)

    rankFrame = f
    RankBrowser.RegisterEscapeClose(g.CreateFrame("Frame", "TacoTipRankEscFrame"))
    return f
end

-- Escape closes the browser, the way every other Blizzard dialog does. A window
-- you can only dismiss with the mouse corner is a window people report as
-- "stuck open".
--
-- PORTABILITY NOTE, and the reason this function registers three routes.
-- Escape is dispatched DIFFERENTLY across the supported clients:
--
--   classic_era / anniversary / titanforge   Blizzard's own FrameXML uses the
--       `OnEscapePressed` FRAME SCRIPT (73 occurrences on classic_era) and the
--       engine-recognised global `UISpecialFrames`. `KEY_ESCAPE` is used ZERO
--       times in Classic Era's FrameXML -- registering for it compiles, does
--       not raise, and NEVER fires. That is a silent failure on exactly the
--       two clients this add-on primarily targets.
--
--   live / forever                            KEY_ESCAPE is present (3 uses on
--       origin/live) alongside the same two mechanisms.
--
-- The two mechanisms common to ALL five clients are used as the primary route;
-- KEY_ESCAPE is kept only as an extra for the modern pair. Registering all
-- three costs nothing and guarantees the key works everywhere.
--
-- ONE owner, not one per frame. The FIRST frame that asks owns the escape
-- routes and every later caller is refused, because the routes are a single
-- dispatch point: two owners would mean the panel and the browser closing
-- together, which is exactly what the player must not get (the panel closes
-- first and the leaderboard stays up).
--
-- The gear panel therefore does NOT register itself -- see the note at its
-- creation in ShowGear. It is closed by THIS handler, which checks for the
-- panel first.
---@param frame Frame?
function RankBrowser.RegisterEscapeClose(frame)
    if escapeFrame or type(frame) ~= "table" then return end
    escapeFrame = frame

    -- Closes the TOPMOST window first. The gear panel opens over the browser, so
    -- Escape must dismiss it and leave the leaderboard up -- closing both at
    -- once would throw away the scroll position the player was reading.
    ---@return boolean
local function closeIfShown()
        local panel = gearFrame
        if panel and panel:IsShown() then
            -- Closed through the ONE close route, so the panel's tracked entry
            -- is cleared with it and a later rebuild cannot resurrect it.
            RankBrowser.CloseGear()
            return true
        end
        local f = rankFrame
        if f and f:IsShown() then
            -- Closing the browser closes the gear panel with it.
            RankBrowser.CloseGear()
            f:Hide()
            return true
        end
        return false
    end

    -- Primary: the frame-script form. It fires wherever the client's frame
    -- machinery declares it as supported; on some clients a bare Frame has
    -- no OnEscapePressed script type, so the assignment is guarded.
    if type(frame.SetScript) == "function" then
        pcall(frame.SetScript, frame, "OnEscapePressed", closeIfShown)
    end

    -- Primary: the engine-recognised special-frames list. Defined on all five
    -- branches; an entry may be a frame or a frame NAME.
    local special = rawget(_G, "UISpecialFrames") --[[@as string[]?]]
    if type(special) == "table" and rankFrame then
        local frameName = rankFrame:GetName() --[[@as string?]]
        if type(frameName) == "string" and frameName ~= "" then
            local already = false
            for _, entry in ipairs(special) do
                if entry == frameName or entry == rankFrame then
                    already = true
                    break
                end
            end
            if not already then
                special[#special + 1] = frameName
            end
        end
    end

    -- Belt-and-braces: the modern event. Harmless where it never fires.
    local registered = false
    if type(frame.RegisterEvent) == "function" then
        local ok = pcall(frame.RegisterEvent, frame, "KEY_ESCAPE")
        registered = ok == true
    end
    if type(frame.SetScript) == "function" then
        ---@param _ Frame
        ---@param event string
        frame:SetScript("OnEvent", function(_, event)
            if registered and event == "KEY_ESCAPE" then
                closeIfShown()
            end
        end)
    end
end

--- Toggle the leaderboard window.
function RankBrowser.Toggle()
    local f = RankBrowser.CreateUI()
    if not f then return end
    if f:IsShown() then
        -- Closing the browser closes the gear panel with it. The panel is a
        -- TOPLEVEL child of the browser, so the engine would normally take it
        -- down with its parent -- but "would" is a rule this add-on does not
        -- depend on, so the panel is closed EXPLICITLY here.
        RankBrowser.CloseGear()
        f:Hide()
    else
        markSessionStart()
        jumpToPlayerPending = true
        applyTopmost(f, BROWSER_STRATA, BROWSER_LEVEL)
        if f.Raise then
            pcall(f.Raise, f)
        end
        f._onShowUpdated = false
        f:Show()
        -- Flush any completed LibForeverInspector snapshots that landed while in a city.
        if namespace.Core and type(namespace.Core.RequestInspectorSeed) == "function" then
            pcall(namespace.Core.RequestInspectorSeed, 0.05)
        end
        -- OnShow already refreshed at the new offset; this is a safety net for
        -- any client where Show does not fire OnShow synchronously.
        if not f._onShowUpdated then
            RankBrowser.UpdateUI()
        end
    end
end

-- Rebuild the browser window from the current settings (W11 density toggle).
-- The frame and all row widgets are reconstructed; filters, sort and jump
-- state are module-level and survive, so the rebuilt list shows the same
-- content at the new row height.
---@return Frame?
function RankBrowser.RebuildUI()
    local wasShown = (rankFrame and rankFrame:IsShown()) == true
    -- The gear panel is closed BEFORE the frame swap and re-rendered AFTER the
    -- re-parenting.
    --
    -- Its parent is about to be discarded, so a panel left open across the
    -- swap keeps showing the rows it drew for the OLD frame -- stale gear for
    -- a player whose data may have changed since. Closing it first and
    -- re-rendering it from live data afterwards means the panel is never on
    -- screen carrying data from a frame that no longer exists.
    local gearWasShown = gearFrame ~= nil and gearFrame:IsShown() == true
    local gearEntryBefore = gearEntry
    RankBrowser.CloseGear()
    if rankFrame and type(rankFrame.Hide) == "function" then
        pcall(rankFrame.Hide, rankFrame)
    end
    rankFrame = nil
    rowFrames = {}
    tabHighlight = nil
    classFilterButton = nil
    emptyStateText = nil
    sortHint = nil
    statStrip = nil
    focusedEntry = nil
    lastView = {}
    searchFlushPending = false
    local f = RankBrowser.CreateUI()
    -- The browser frame is new even when it stays hidden: the gear panel must
    -- follow it regardless.
    adoptGearParent()
    -- Re-render the panel now that it belongs to the new frame. ShowGear
    -- re-reads the Scanner cache and the RankDB gear table, so the panel
    -- shows CURRENT data rather than the rows the discarded frame carried.
    if gearWasShown and type(gearEntryBefore) == "table" then
        RankBrowser.ShowGear(gearEntryBefore)
    end
    if f and wasShown then
        markSessionStart()
        jumpToPlayerPending = true
        applyTopmost(f, BROWSER_STRATA, BROWSER_LEVEL)
        f._onShowUpdated = false
        if type(f.Show) == "function" then
            pcall(f.Show, f)
        end
        if not f._onShowUpdated then
            RankBrowser.UpdateUI()
        end
    end
    return f
end

-- The leaderboard toggle, published on a plain global.
--
-- Slash commands now have ONE home: Options.lua's registerSlashCommand, which
-- owns /ex, /extras and /tte (and the `ranks` argument). This file used to
-- declare SLASH_TACOTIPRANKS1..7 (/ttrank, /ttranks, /ttleaderboard, and four
-- multi-word aliases no client ever dispatches) -- they are gone with the /tt
-- prefix so there is exactly one command family and no second registration
-- that can drift from the first.
--
-- The main add-on CANNOT read a handler back out of SlashCmdList: the client's
-- SlashCmdList is a PROXY table. ChatFrameSetup.lua:3-4 does
-- `setmetatable(list, { __index = {} })` and line 11 applies it to
-- `_G.SlashCmdList`, and ChatFrameUtil.lua's ImportListToHash (line 717)
-- moves every registered handler into getmetatable(list).__index (line 732)
-- and then WIPES the real table (line 735) -- which happens immediately
-- BEFORE the handler is dispatched (ChatFrameEditBox.lua:245, 257, 259). So a
-- rawget(SlashCmdList, "TACOTIPEXTRAS") at dispatch time returns nil on every
-- one of the five supported clients.
--
-- So the toggle is published here on a well-named plain global, which the main
-- add-on can call directly and never touch the client's slash registry
-- internals. The lookup of RankBrowser.Toggle happens at CALL time, so a later
-- replacement of the module function is still honoured.
local g = _G
--- Global toggle wrapper for TacoTipExtrasToggleLeaderboard.
local function toggleLeaderboard()
    return RankBrowser.Toggle()
end
rawset(g, "TacoTipExtrasToggleLeaderboard", toggleLeaderboard)
---@param entry table?
---@return boolean
local function showGearGlobal(entry)
    return RankBrowser.ShowGear(entry)
end
rawset(g, "TacoTipExtrasShowGear", showGearGlobal)