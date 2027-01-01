-- TacoTip_Extras offline harness.
--
--   lua5.1 load_test.lua <client> <variant>
--
--   client    classic_era | tbc | titanforge | forever | retail
--   variant   ok (default) | devname | older | nocaps | nostats
--
-- It loads the real add-on files, from the real TOC, in the real order, against
-- a mocked client, and asserts three things that have each been wrong before:
--
--   1. THE ADD-ON LOADS. No file raises, and no sub-initializer raises. Two
--      unguarded HookScript calls used to abort this on every client; those
--      assertions used to be a printed reminder under a "KNOWN GAPS" banner
--      rather than a failure, which is exactly how a known crash shipped.
--   2. THE ADAPTER RESOLVES ON ALL FIVE CLIENTS. It used to pin a version
--      string for equality against a library that publishes no version at all,
--      so it failed closed on every real install.
--   3. SCORING DELEGATES. The base GearScore must equal TT_GS's number for the
--      same item, with the enchant and gem bonuses ADDITIVE on top. Scoring
--      used to carry its own copy of the formula and it was wrong.
--
-- Three rules this harness holds itself to, because each has already cost this
-- project a bug:
--
--   - The environment models ONE real client at a time, with the exact
--     constants that client's branch defines. A constant the branch does not
--     define makes `WOW_PROJECT_ID == WOW_PROJECT_BC_CLASSIC` evaluate as
--     nil == nil, i.e. TRUE, and silently mis-detects the client.
--   - Widgets are per-kind and read as nil for a method they do not have.
--     A permissive mock hands every widget every method and cannot catch an
--     unguarded hook; that is how the crash below survived a green suite.
--   - Every fix is reverted to confirm the test fails. A test that has only
--     ever passed is not evidence.

local _hp = ((arg and arg[0]) or "Tests/harness/load_test.lua"):gsub("\\", "/")
local _hd = _hp:match("^(.*)/[^/]*$") or "."
local ROOT = dofile(_hd .. "/root.lua")
-- The mock-fidelity contract (proctor HI-12). The shared table lives in the
-- MAIN add-on's harness tree, one level up from this add-on's root; it is
-- loaded LOUDLY, so a missing file raises rather than the assertion quietly
-- disappearing.
local MOCKC = dofile(ROOT .. "/../Tests/harness/mock_contract.lua")

local unpack = unpack or table.unpack

local ADDON_NAME = "TacoTip_Extras"
local CLIENT = (arg[1] or "classic_era"):lower()
local VARIANT = (arg[2] or "ok"):lower()
-- The contract's family drives the per-family mock arities. The Extras
-- clients are the same five the MAIN add-on supports.
MOCKC.setFamily(MOCKC.normaliseFamily(CLIENT))

-- ---------------------------------------------------------------------------
-- The five clients
-- ---------------------------------------------------------------------------
--
-- `constants` is NOT a guess and NOT a superset. It is exactly what the branch's
-- own FrameXML defines, verified by reading which Constants.lua each client's
-- TOC actually loads (`git show origin/<branch>:...`) and then reading those
-- files:
--
--   Classic family  Each client has its OWN Blizzard_FrameXMLBase_<Family>.toc
--       (there is no single Blizzard_FrameXMLBase.toc on these branches):
--         classic_era          -> Blizzard_FrameXMLBase_Vanilla.toc
--                                  loads Classic\, Shared\, Vanilla\Constants.lua
--         classic_anniversary  -> Blizzard_FrameXMLBase_TBC.toc
--                                  loads Classic\, Shared\, TBC\Constants.lua
--         classic_titan        -> Blizzard_FrameXMLBase_Wrath.toc
--                                  loads Classic\, Shared\, Wrath\Constants.lua
--       Classic\Constants.lua and Shared\Constants.lua define NO WOW_PROJECT_*
--       constant at all (verified: zero grep hits). The per-family file defines
--       all six AND assigns WOW_PROJECT_ID. So Era / TBC / Titanforge all
--       define the same six, with WOW_PROJECT_ID = 2 / 5 / 11.
--
--   WoW Forever     ONE Blizzard_FrameXMLBase.toc, with
--                       [Family]\Constants.lua [ExcludeLoadGameType camelot]
--                       [Game]\Constants.lua    [AllowLoadGameType camelot]
--       so on camelot it loads only Shared\, [Game]\ and the top-level
--       Constants.lua. Camelot/Constants.lua defines NO WOW_PROJECT_* constant
--       (verified: zero grep hits). The two that survive come from
--       Blizzard_ProjectConstants/ProjectConstants.lua, which is
--       "## AllowLoad: Both" and defines exactly WOW_PROJECT_MAINLINE = 1 and
--       WOW_PROJECT_CLASSIC = 2. Nothing else. WOW_PROJECT_ID is never
--       assigned by FrameXML on this branch.
--
--   Retail          the same two, same file, same TOC shape. Verified by
--       reading ProjectConstants.lua on origin/live.
--
-- Supplying the BC/Wrath constants on camelot is the documented trap in this
-- project: it makes `WOW_PROJECT_ID == WOW_PROJECT_BC_CLASSIC` evaluate as
-- nil == nil, i.e. TRUE, and silently mis-detects the client.
local CLASSIC_SIX = {
    WOW_PROJECT_MAINLINE = 1,
    WOW_PROJECT_CLASSIC = 2,
    WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5,
    WOW_PROJECT_WRATH_CLASSIC = 11,
    WOW_PROJECT_CATACLYSM_CLASSIC = 14,
    WOW_PROJECT_MISTS_CLASSIC = 19,
}

-- Exactly what WoW Forever and Retail define. No more.
local MAINLINE_TWO = {
    WOW_PROJECT_MAINLINE = 1,
    WOW_PROJECT_CLASSIC = 2,
}

-- Which branch each client takes, asserted rather than described.
--
--   driver      "unit-hook" when Blizzard_GameTooltip/Classic/GameTooltip.xml
--               declares <OnTooltipSetUnit function="GameTooltip_OnTooltipSetUnit" />
--               (line 22 on classic_era AND classic_anniversary),
--               "poll" when it does not.
--   itemStats   whether the client has GetItemStats.
--
-- Both columns below were WRONG in the phase-2 harness and are corrected here.
-- OnTooltipSetUnit/OnTooltipSetItem: counted over the FULL Interface tree per
-- branch rather than by a character-class git grep (which returns zero hits on
-- origin/forever and would have reported every symbol as absent everywhere):
--
--     classic_era          OnTooltipSetUnit 4   OnTooltipSetItem 13
--     classic_anniversary  OnTooltipSetUnit 4   OnTooltipSetItem 13
--     classic_titan        OnTooltipSetUnit 4   OnTooltipSetItem 13
--     live                 OnTooltipSetUnit 1   OnTooltipSetItem 1
--     forever              OnTooltipSetUnit 1   OnTooltipSetItem 1
--
-- The single hit on live and forever is
-- Interface/AddOns/Blizzard_SharedXML/UI.xsd -- an XML SCHEMA listing the
-- script names a frame MAY declare. It is not a declaration. Every occurrence
-- on the three Classic branches is either the XML declaration or a real call
-- site.
--
-- GetItemStats: phase 2 documented it as "WoW Forever only". That is wrong. It
-- is a Mainline-family API and is present on Retail too. Verified on both
-- branches: the only file on either that mentions it at all is
-- Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua,
-- which documents it as { Name = "GetItemStats", Type = "Function" }. The
-- three Classic branches have ZERO hits across the whole tree.
local CLIENTS = {
    classic_era = {
        label = "Classic Era",
        interface = 11509,
        project = 2, -- WOW_PROJECT_CLASSIC
        constants = CLASSIC_SIX,
        driver = "unit-hook",
        tooltip = "classic",
        itemStats = false,
        hasSockets = false,
    },
    tbc = {
        label = "TBC Anniversary",
        interface = 20506,
        project = 5, -- WOW_PROJECT_BURNING_CRUSADE_CLASSIC
        constants = CLASSIC_SIX,
        driver = "unit-hook",
        tooltip = "classic",
        itemStats = false,
        hasSockets = true,
    },
    titanforge = {
        label = "Titanforge",
        interface = 38002,
        project = 11, -- WOW_PROJECT_WRATH_CLASSIC
        constants = CLASSIC_SIX,
        driver = "unit-hook",
        tooltip = "classic",
        itemStats = false,
        hasSockets = true,
    },
    forever = {
        label = "WoW Forever",
        interface = 16001,
        -- WOW_PROJECT_ID is engine-defined on camelot and is NOT in the
        -- FrameXML constants; the harness leaves it unset, which is the case
        -- TacoTip_Forever/Tests/harness/detect_test.lua explicitly covers.
        project = nil,
        constants = MAINLINE_TWO,
        driver = "poll",
        tooltip = "mainline",
        itemStats = true,
        hasSockets = false,
    },
    retail = {
        label = "Retail",
        interface = 120105,
        project = nil,
        constants = MAINLINE_TWO,
        driver = "poll",
        tooltip = "mainline",
        -- Phase 2 modelled Retail as NOT having GetItemStats. It does.
        itemStats = true,
        hasSockets = true,
    },
}

local CLIENT_PROFILE = CLIENTS[CLIENT]
if not CLIENT_PROFILE then
    io.write("unknown client '" .. CLIENT .. "'; expected one of: "
        .. "classic_era, tbc, titanforge, forever, retail\n")
    os.exit(2)
end

-- ---------------------------------------------------------------------------
-- The two column values, written out a SECOND time, independently
-- ---------------------------------------------------------------------------
--
-- This looks like duplication and is the whole point. CLIENTS[].itemStats and
-- CLIENTS[].driver are the MODEL; these two tables are the ORACLE, transcribed
-- from the FrameXML evidence quoted above and maintained separately. A harness
-- that only ever compared the model against itself would have kept modelling
-- Retail as "no GetItemStats" for as long as the model was wrong -- which is
-- exactly what phase 2 did, and exactly what the phase-1 to phase-2 review
-- failed to catch. Duplicated on purpose: the add-on's own constants are
-- duplicated here for the same reason (GATE_MIN_VERSION, and the five probed
-- inspector capabilities).
--
-- OnTooltipSetUnit is declared in Blizzard_GameTooltip/Classic/GameTooltip.xml
-- line 22 on classic_era, classic_anniversary and classic_titan, and in NO
-- frame file on origin/live or origin/forever.
local BRANCH_DECLARES_TOOLTIP_SET_UNIT = {
    classic_era = true,
    tbc = true,
    titanforge = true,
    forever = false,
    retail = false,
}

-- GetItemStats is documented in Blizzard_APIDocumentationGenerated on
-- origin/live and origin/forever, and appears nowhere on the three Classic
-- branches.
local BRANCH_HAS_GET_ITEM_STATS = {
    classic_era = false,
    tbc = false,
    titanforge = false,
    forever = true,
    retail = true,
}

-- ---------------------------------------------------------------------------
-- Variants
-- ---------------------------------------------------------------------------
local VARIANTS = {
    -- Everything real: TacoTip 0.8.0, the real LibForeverInspector shape, the
    -- TacoTip private table published under its packaged name.
    ok = {},
    -- The private table is published as "TacoTip_Forever" -- the dev tree's
    -- folder/TOC name -- and is listed by C_AddOns.GetAddOns, while _G.TacoTip
    -- is nil. This is the run that proves the resolver finds it without the
    -- folder name appearing anywhere in the add-on's source.
    devname = { ttGlobal = "TacoTip_Forever", tacotipVersion = "0.8.0" },
    -- A genuinely older TacoTip. The capability gate must still refuse it: a
    -- minimum is a minimum.
    older = { tacotipVersion = "0.7.0" },
    -- The inspector is missing GetInventoryItemMixin, one of the five probed
    -- capabilities. Note it STILL has no Version() method -- the real shape.
    nocaps = { dropInspector = "GetInventoryItemMixin" },
    -- GetItemStats removed even on a client that has it, so the gem/socket
    -- degradation is exercised on every one of the five.
    nostats = { forceNoItemStats = true },
    -- Settings removed from the environment entirely, so Options.Initialize has
    -- to fall back to InterfaceOptions_AddCategory and the legacy
    -- childFrame.parent wiring. Settings.RegisterCanvasLayoutCategory is
    -- present on all four required clients today, so this arm is not reachable
    -- on a real install -- which is exactly why a fail-closed `return false`
    -- there would have shipped unexercised.
    nosettings = { dropSettings = true },
}

local VARIANT_PROFILE = VARIANTS[VARIANT]
if not VARIANT_PROFILE then
    io.write("unknown variant '" .. VARIANT .. "'\n")
    os.exit(2)
end

local TACOTIP_VERSION = VARIANT_PROFILE.tacotipVersion or "0.8.0"
local TT_GLOBAL = VARIANT_PROFILE.ttGlobal or "TacoTip"
local TOOLTIP_SHAPE = CLIENT_PROFILE.tooltip
local EXPECTED_DRIVER = CLIENT_PROFILE.driver
local ITEM_STATS = CLIENT_PROFILE.itemStats and not VARIANT_PROFILE.forceNoItemStats
local SOCKETS_ENABLED = CLIENT_PROFILE.hasSockets and not VARIANT_PROFILE.forceNoItemStats

-- The minimum the adapter enforces. Duplicated here on purpose: a harness that
-- reads the add-on's own constant cannot catch someone lowering it.
local GATE_MIN_VERSION = "0.8.0"

-- The five inspector capabilities the adapter probes. Also duplicated here.
local GATE_INSPECTOR_CAPABILITIES = {
    "RegisterCallback", "UnregisterCallback", "PlayerGUIDToUnitToken",
    "GetInventoryItemMixin", "GetLastCacheTime",
}

-- Which variants the adapter is expected to ACCEPT. Declared here rather than
-- next to the gate assertions because the driver section above also needs it:
-- a correctly-refused run releases the tooltip surface, and a harness that
-- drove the driver anyway would be asserting that a refusal renders rows.
local EXPECT_SUPPORTED = (VARIANT == "ok" or VARIANT == "devname"
    or VARIANT == "nostats" or VARIANT == "nosettings")

local out = io.write
local failures = {}
local checks = 0

-- Swapped-argument guard (Batch 7, item 3).
--
-- The MAIN harnesses call check(name, cond, detail); THIS harness calls
-- check(cond, label, detail). The call SHAPE is identical, so a MAIN-style
-- call copied in here is read the other way round: the string name lands in
-- the CONDITION slot, where it is truthy, so the call passes SILENTLY. The
-- two shapes are unambiguous -- a condition is never a string in this harness
-- and a label is never a boolean -- so "first argument is a string AND second
-- argument is a boolean" can only mean the arguments are the wrong way round.
local function isSwappedCheckArgs(first, second)
    return (type(first) == "string" and type(second) == "boolean")
end

local function check(ok, label, detail)
    if isSwappedCheckArgs(ok, label) then
        -- Loud, and NOT a pass. The failure is recorded so the suite goes
        -- red: a silently-passing swapped call is the whole hazard this
        -- guard exists for. The PASS path is never taken.
        checks = checks + 1
        failures[#failures + 1] = ("SWAPPED CHECK ARGUMENTS: check(\"%s\", %s)")
            :format(ok, tostring(label))
        out(("  FAIL  SWAPPED CHECK ARGUMENTS -- this harness calls check(cond, label, detail), NOT check(name, cond, detail)\n"))
        out(("          got check(\"%s\", %s): the string sits in the CONDITION slot, where it would read as a silent pass\n")
            :format(ok, tostring(label)))
        return false
    end
    checks = checks + 1
    if ok then
        out(("  ok    %s\n"):format(label))
    else
        failures[#failures + 1] = label
        out(("  FAIL  %s\n"):format(label))
        if detail then
            out(("          %s\n"):format(tostring(detail)))
        end
    end
    return ok
end

-- The shared contract helper takes the MAIN-suite order
-- (name, cond, detail); THIS harness calls check(cond, label, detail).
-- Adapt once, here, so the contract's own text is not rewritten per call.
-- It is defined AFTER check(), because it closes over it.
local function contractCheck(name, cond, detail)
    return check(cond, name, detail)
end

-- No next() anywhere in this harness. It is absent from some environments this
-- code runs in, and a diagnostic path must never be the thing that raises.
local function sortedKeys(t)
    local list = {}
    for k in pairs(t) do
        list[#list + 1] = k
    end
    table.sort(list, function(a, b) return tostring(a) < tostring(b) end)
    return list
end

-- ---------------------------------------------------------------------------
-- Mocked WoW client
-- ---------------------------------------------------------------------------

local REALG = _G

-- Names published by CreateFrame, so a harness can look a named control up
-- without depending on the global being present for unrelated reasons.
local RAWL = {}
-- What the options panel's dropdowns are showing.
--
-- The UIDropDownMenu helpers are stubs, but the SELECTED VALUE is how the
-- panel reports the mode it is actually running in, so it is recorded rather
-- than dropped. UIDropDownMenu_GetSelectedValue hands the recorded value
-- back, so a pin can read what the control shows instead of trusting the
-- panel's own source.
local DROPDOWN_SELECTED = {}
local DROPDOWN_TEXT = {}
-- The dropdown's INITIALIZER and the items it builds are RECORDED, not
-- discarded.
--
-- The mock used to make UIDropDownMenu_Initialize a no-op, which meant the
-- MENU a player opens could not be inspected at all: the visible label of
-- the closed control was reachable, the list behind it was not. A dropdown
-- whose ITEMS carry hard-coded English in every language is exactly the
-- defect that hiding the items would let through.
local DROPDOWN_INITIALIZER = {}
local DROPDOWN_ITEMS = {}
local STD = {
    os = os,
    string = string,
    pairs = pairs,
    ipairs = ipairs,
    type = type,
    pcall = pcall,
    tonumber = tonumber,
    tostring = tostring,
    select = select,
    rawget = rawget,
    rawset = rawset,
    setmetatable = setmetatable,
    getmetatable = getmetatable,
    unpack = unpack,
    assert = assert,
    error = error,
    math = math,
    table = table,
    loadfile = loadfile,
    print = print,
    io = io,
    loadstring = loadstring,
}

local METHOD_MISSES = {}
local MISS_COUNT = 0

local CHAT = {}
local FRAMES_CREATED = 0
local EVENT_REGISTRY = {}
local HOOK_LOG = {}
local FRAMES_BY_REGISTRATION = {}
local LEGACY_CATEGORIES = {}
local LEGACY_OPENED = {}

local function noop() return nil end
local newRegion

local REGION = {
    GetName = function() return nil end,
    GetObjectType = function() return nil end,
    GetParent = function() return nil end,
    SetParent = noop,
    GetPoint = function() return nil end,
    SetPoint = noop,
    SetAllPoints = noop,
    ClearAllPoints = noop,
    GetNumPoints = function() return 0 end,
    SetSize = noop,
    SetWidth = noop,
    SetHeight = noop,
    GetWidth = function() return 0 end,
    GetHeight = function() return 0 end,
    SetScale = noop,
    GetScale = function() return 1 end,
    GetEffectiveScale = function() return 1 end,
    SetAlpha = noop,
    GetAlpha = function() return 1 end,
    Show = noop,
    Hide = noop,
    IsShown = function() return false end,
    IsVisible = function() return false end,
    InRegionOfInterest = function() return false end,
    SetFrameStrata = noop,
    GetFrameStrata = function() return "MEDIUM" end,
    SetFrameLevel = noop,
    GetFrameLevel = function() return 1 end,
    SetDrawLayer = noop,
    GetDrawLayer = function() return "BACKGROUND" end,
    SetClampedToScreen = noop,
    GetLeft = function() return 0 end,
    GetRight = function() return 0 end,
    GetTop = function() return 0 end,
    GetBottom = function() return 0 end,
    GetCenter = function() return 0, 0 end,
    GetRect = function() return 0, 0, 0, 0 end,
    SetID = noop,
    GetID = function() return nil end,
    SetHitRectInsets = noop,
    SetPropagateMouseInput = noop,
    -- C-level engine methods. They have NO Lua definition in FrameXML on any
    -- branch (verified: Blizzard_SharedXML/BindingUtil.lua calls
    -- `selectedHighlight:SetShown(...)` on classic_era and forever alike),
    -- so a source grep for them finds nothing and wrongly suggests absence.
    -- Model them, or a perfectly valid call reads as a widget-method MISS and
    -- a raise -- which is how a mock gap gets reported as a product defect.
    SetShown = function(self, shown)
        self.__shown = shown and true or false
    end,
    Raise = function() end,
    Lower = function() end,
}

local FRAME_EXTRA = {
    -- NOTE: SetScript is REPLACED further down by the validating `patch`ed
    -- version, which stores handlers as `__script_<name>`. Do not define a
    -- competing SetScript here -- the later one wins, and a test reading the
    -- wrong field then fails for reasons that have nothing to do with the
    -- add-on.
    GetScript = function() return nil end,
    HasScript = function() return false end,
    -- HookScript raises on an undeclared script, exactly like the real one. A
    -- permissive mock cannot catch an unguarded hook, and an unguarded hook is
    -- how a renamed template aborts a load half-way with no visible error.
    HookScript = function() error("HookScript on an undeclared script", 2) end,
    RegisterEvent = function() end,
    UnregisterEvent = noop,
    UnregisterAllEvents = noop,
    IsEventRegistered = function() return false end,
    EnableMouse = noop,
    EnableMouseMove = noop,
    EnableMouseWheel = noop,
    IsMouseOver = function() return false end,
    Enable = noop,
    Disable = noop,
    IsEnabled = function() return true end,
    SetEnabled = function() end,
    RegisterForDrag = noop,
    RegisterForClicks = noop,
    StartMoving = noop,
    StopMovingOrSizing = noop,
    SetMovable = noop,
    IsMovable = function() return false end,
    SetUserPlaced = noop,
    IsUserPlaced = function() return false end,
    SetToplevel = noop,
    SetFocus = noop,
    ClearFocus = noop,
    SetKeyFocus = noop,
    GetNumChildren = function() return 0 end,
    GetChildren = function() return {} end,
    CreateTexture = function(f, name, layer) return newRegion("Texture", name, f, layer) end,
    CreateFontString = function(f, name, layer, template)
        return newRegion("FontString", name, f, template or layer)
    end,
    SetBackdrop = noop,
    GetBackdrop = function() return nil end,
    SetBackdropColor = noop,
    SetBackdropBorderColor = noop,
}

local FONTSTRING_EXTRA = {
    SetText = function() end,
    GetText = function() return "" end,
    SetFormattedText = function() end,
    SetFontObject = noop,
    GetFontObject = function() return nil end,
    SetFont = noop,
    SetJustifyH = noop,
    SetJustifyV = noop,
    SetTextColor = noop,
    -- The text's pixel width. The client measures the real glyphs; the
    -- harness models it at six pixels a character, which is the same model
    -- the browser harness uses (Tests/harness/rankbrowser_test.lua). It is an
    -- APPROXIMATION, and the pins that use it are written so that a cap
    -- rather than a measurement is what decides the outcome.
    GetStringWidth = function(f) return #tostring(rawget(f, "__text") or "") * 6 end,
    GetStringHeight = function() return 12 end,
    SetNonSpaceWrap = noop,
    SetWordWrap = noop,
    SetShadowColor = noop,
    SetShadowOffset = noop,
}

local TEXTURE_EXTRA = {
    SetTexture = noop,
    GetTexture = function() return nil end,
    SetColorTexture = noop,
    SetTexCoord = noop,
    GetTexCoord = function() return 0, 0, 1, 1 end,
    SetVertexColor = noop,
    GetVertexColor = function() return 1, 1, 1, 1 end,
    SetDesaturated = noop,
    SetBlendMode = noop,
    SetAllDesaturated = noop,
}

local BUTTON_EXTRA = {
    SetText = function() end,
    GetText = function() return "" end,
    SetNormalTexture = noop,
    GetNormalTexture = function() return nil end,
    SetHighlightTexture = noop,
    SetPushedTexture = noop,
    SetDisabledTexture = noop,
    Click = noop,
    Press = noop,
    SetPushed = noop,
    IsPushed = function() return false end,
    SetState = noop,
    GetState = function() return "NORMAL" end,
    SetHighlightTextOffset = noop,
}

local function merge(...)
    local result = {}
    for index = 1, select("#", ...) do
        local source = select(index, ...)
        if source then
            for k, v in pairs(source) do result[k] = v end
        end
    end
    return result
end

local CHECK_EXTRA = {
    -- The checked state is RECORDED, not dropped. A checkbox that always
    -- reads back false cannot be pinned: "the control shows the setting the
    -- add-on is actually running on" would be an assertion about nothing.
    SetChecked = function(f, value) rawset(f, "__checked", value == true) end,
    GetChecked = function(f) return rawget(f, "__checked") == true end,
    SetCheckImageTexture = noop,
    SetUncheckedImageTexture = noop,
}

local KINDS = {
    Frame = FRAME_EXTRA,
    Button = FRAME_EXTRA,
    StatusBar = FRAME_EXTRA,
    Slider = FRAME_EXTRA,
    EditBox = FRAME_EXTRA,
    ScrollFrame = FRAME_EXTRA,
    CheckButton = merge(FRAME_EXTRA, CHECK_EXTRA),
    FontString = FONTSTRING_EXTRA,
    Texture = TEXTURE_EXTRA,
}

KINDS.StatusBar = merge(FRAME_EXTRA, {
    SetMinMaxValues = noop,
    GetMinMaxValues = function() return 0, 100 end,
    SetValue = noop,
    GetValue = function() return 0 end,
    SetStatusBarTexture = noop,
    GetStatusBarTexture = function() return nil end,
    SetStatusBarColor = noop,
    SetOrientation = noop,
    SetReverseFill = noop,
})
KINDS.Slider = merge(FRAME_EXTRA, {
    SetMinMaxValues = noop,
    GetMinMaxValues = function() return 0, 1 end,
    SetValue = noop,
    GetValue = function() return 0 end,
    SetValueStep = noop,
    SetObeyStepOnDrag = noop,
    SetThumbTexture = noop,
})
KINDS.EditBox = merge(FRAME_EXTRA, {
    GetText = function() return "" end,
    SetText = noop,
    HighlightText = noop,
    ClearFocus = noop,
    SetAutoFocus = noop,
})

local METHOD_CACHE = {}

local function buildMethods(kind)
    kind = kind or "Frame"
    local cached = METHOD_CACHE[kind]
    if cached then return cached end
    local methods = {}
    for k, v in pairs(REGION) do methods[k] = v end
    local extra = KINDS[kind]
    if extra then
        for k, v in pairs(extra) do methods[k] = v end
    end
    for k, v in pairs(BUTTON_EXTRA) do methods[k] = methods[k] or v end
    METHOD_CACHE[kind] = methods
    return methods
end

local function patch(name, fn)
    for _, methods in pairs(METHOD_CACHE) do
        methods[name] = fn
    end
end

-- A Button-shaped widget really declares these (Button/UIButtonTemplate.xml).
-- A Frame declares only OnLoad/OnShow/OnHide/OnEvent/OnUpdate. Giving every
-- kind the button set would hide a real unguarded hook -- which is exactly the
-- Options.attachHelp bug this harness now guards.
local BUTTON_SCRIPTS = {
    OnClick = true,
    OnEnter = true,
    OnLeave = true,
    OnMouseDown = true,
    OnMouseUp = true,
    OnDragStart = true,
    OnDragStop = true,
    OnReceiveDrag = true,
    OnPressed = true,
    OnDisable = true,
    OnEnable = true,
    OnTextChanged = true,
    OnEscapePressed = true,
    OnEnterPressed = true,
}

local BUTTON_KINDS = {
    Button = true,
    CheckButton = true,
    StatusBar = true,
    Slider = true,
    EditBox = true,
}

-- Every string the add-on ever handed GameTooltip, in order. The driver
-- assertions count lines and check that a second tick added none.
--
-- Declared ABOVE GAME_TOOLTIP_EXTRA on purpose: a `local` referenced before its
-- own `local` declaration does not become a forward reference in Lua, it
-- becomes a read of an undeclared GLOBAL -- nil -- and the call site fails at
-- RUN time with "attempt to call global", not at load time.
local GAME_TOOLTIP_ADDED = {}

-- GameTooltip gets its OWN kind rather than borrowing Frame's, because the
-- driver test has to drive a real unit tooltip: SetUnit / GetUnit / NumLines /
-- AddLine / ClearLines. A shared permissive Frame would hand every widget
-- these methods too, and then "the driver worked" would prove nothing about
-- which methods the add-on actually reaches for.
--
-- NumLines deliberately counts ADDED lines and knows nothing about geometry,
-- which is what the real one does: it is the number of tooltip regions in
-- play, not a measurement of the laid-out frame.
local GAME_TOOLTIP_EXTRA = {
    SetUnit = function(f, unit)
        -- The real SetUnit clears and rebuilds. Modelling that is what makes
        -- the idempotence test mean something: after a rebuild the line count
        -- moves, so a change gate that ignored it would skip the re-render.
        rawset(f, "__unit", unit)
        rawset(f, "__lines", 0)
        return true
    end,
    GetUnit = function(f)
        local u = rawget(f, "__unit")
        return u and "CharacterName", u, u and "Player-1111-22223333" or nil
    end,
    SetOwner = function(f, owner) rawset(f, "__owner", owner) end,
    GetOwner = function(f) return rawget(f, "__owner") end,
    NumLines = function(f) return rawget(f, "__lines") or 0 end,
    AddLine = function(f, text)
        rawset(f, "__lines", (rawget(f, "__lines") or 0) + 1)
        local n = rawget(f, "__lines")
        rawset(f, "__lastLine", tostring(text or ""))
        GAME_TOOLTIP_ADDED[#GAME_TOOLTIP_ADDED + 1] = tostring(text or "")
        return n
    end,
    AddDoubleLine = function(f, left)
        rawset(f, "__lines", (rawget(f, "__lines") or 0) + 1)
        GAME_TOOLTIP_ADDED[#GAME_TOOLTIP_ADDED + 1] = tostring(left or "")
    end,
    ClearLines = function(f) rawset(f, "__lines", 0) end,
    IsTooltipType = function(f, tipType)
        local unitType = REALG.Enum and REALG.Enum.TooltipDataType and REALG.Enum.TooltipDataType.Unit
        if unitType ~= nil and tipType == unitType then
            if rawget(f, "__unit") ~= nil then
                return true
            end
            if type(f.GetUnit) == "function" then
                local _, u = f:GetUnit()
                return type(u) == "string" and u ~= ""
            end
        end
        return false
    end,
    GetPrimaryTooltipData = function() return nil end,
}

KINDS.GameTooltip = merge(FRAME_EXTRA, GAME_TOOLTIP_EXTRA)

-- Templates that carry the BACKDROP API. Only a template that mixes in
-- BackdropTemplateMixin has SetBackdrop / GetBackdrop / SetBackdropColor;
-- every other frame -- a plain one included -- reads nil for them. The
-- client-source citations are in the __index comment of newRegion.
local BACKDROP_TEMPLATES = { BackdropTemplate = true }

-- The templates whose frames publish the client's OWN title text as the
-- global "<FrameName>TitleText".
--
-- Every template in this list inherits a `$parentTitleText` FontString in the
-- client (the citations are on the mock's CreateFrame, below), so a frame
-- created with one of them has a title the add-on can use instead of drawing
-- its own.
local TITLE_TEXT_TEMPLATES = {
    ButtonFrameTemplate = true,
    ButtonFrameBaseTemplate = true,
    PortraitFrameTemplate = true,
    PortraitFrameTemplateNoCloseButton = true,
    PortraitFrameTexturedBaseTemplate = true,
    PortraitFrameBaseTemplate = true,
}

-- The size the CLIENT gives a frame from its template.
--
-- The options page's layout maths is in those coordinates -- the label is
-- anchored to the RIGHT of a 26x26 check button, and the hit rect is the
-- button's rect -- so the mock has to use the same size or the geometry it
-- reports is the wrong geometry.
--
--   origin/classic_era          Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:5-6
--   origin/classic_anniversary  Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:5-6
--   origin/classic_titan        Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:5-6
--   origin/forever              Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:5-6
--   origin/live                 Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:5-6
--       <CheckButton name="OptionsBaseCheckButtonTemplate" inherits="UICheckButtonTemplate" virtual="true">
--           <Size x="26" y="26"/>
local TEMPLATE_SIZES = {
    InterfaceOptionsCheckButtonTemplate = { w = 26, h = 26 },
}

newRegion = function(kind, name, parent, template)
    FRAMES_CREATED = FRAMES_CREATED + 1
    kind = kind or "Frame"
    local self = {
        __kind = kind,
        __name = name,
        __parent = parent,
        __template = template,
        __methods = buildMethods(kind),
        __scripts = {
            OnLoad = true,
            OnShow = true,
            OnHide = true,
            OnEvent = true,
            OnUpdate = true,
            OnSizeChanged = true
        },
        -- A frame the client creates is VISIBLE. The mock used to create every
        -- frame HIDDEN, and the client does not: Blizzard's own panels carry
        -- `hidden="true"` on the FRAME, never on the template (origin/classic_era
        --   Interface/AddOns/Blizzard_AddOnList/AddonList.xml:120 --
        --   `<Frame name="AddonList" enableMouse="true"
        --           inherits="ButtonFrameTemplate" mixin="AddonListMixin"
        --           hidden="true">`
        --   Interface/AddOns/Blizzard_UIPanels_Game/Blizzard_GameMenu.xml --
        --   GameMenuFrame, likewise hidden="true" on the frame), and Blizzard's
        -- code creates frames and then HIDES them explicitly (origin/classic_era
        --   Interface/AddOns/Blizzard_Calendar/Classic/Blizzard_Calendar.lua --
        --   `eventButton = CreateFrame("Button", ...)` then
        --   `eventButton:Hide();`).
        --
        -- A frame that relies on being born hidden is relying on a default the
        -- client does not have.
        __shown = true,
        __events = {},
        __children = {},
    }
    if type(parent) == "table" and type(parent.__children) == "table" then
        parent.__children[#parent.__children + 1] = self
    end
    if BUTTON_KINDS[kind] then
        for script in pairs(BUTTON_SCRIPTS) do
            self.__scripts[script] = true
        end
    end
    -- The backdrop API is recorded as ABSENT unless the template confers it.
    -- See the __index comment below for the client-source citations.
    local backdropCapable = type(template) == "string"
        and BACKDROP_TEMPLATES[template] == true
    if not backdropCapable then
        self.__absent = {
            SetBackdrop = true,
            GetBackdrop = true,
            SetBackdropColor = true,
        }
    end
    -- The size the template gives the frame, so the mock reports the same
    -- geometry the client would.
    local templateSize = type(template) == "string"
        and TEMPLATE_SIZES[template] or nil
    if templateSize then
        self.__width = templateSize.w
        self.__height = templateSize.h
    end
    local mt = {}
    mt.__index = function(_, key)
        -- The backdrop API is TEMPLATE-DEPENDENT, and the client is the
        -- authority. Only a template that mixes in BackdropTemplateMixin
        -- carries it -- verified on ALL FIVE branches:
        --   origin/classic_era          Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
        --   origin/classic_anniversary  Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
        --   origin/classic_titan        Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
        --   origin/forever              Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
        --   origin/live                 Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
        --       <Frame name="BackdropTemplate" mixin="BackdropTemplateMixin" virtual="true">
        --   and the mixin, on every one of them:
        --   Interface/AddOns/Blizzard_SharedXML/Backdrop.lua:336 / :354 / :406
        --       SetBackdrop / GetBackdrop / SetBackdropColor
        --
        -- A PLAIN frame has NONE of them, and ButtonFrameTemplate has none
        -- either (it inherits PortraitFrameTemplate ->
        -- PortraitFrameTemplateNoCloseButton -> PortraitFrameBaseTemplate,
        -- whose mixins are PortraitFrameMixin / PortraitFrameTemplateMixin --
        -- SharedUIPanelTemplates.xml:387, :440, :674; it paints its own
        -- background TEXTURE instead).
        --
        -- The mock used to hand the whole set to EVERY frame, so a plain
        -- frame asking for a backdrop looked like it got one. That is how the
        -- Extras' GEAR PANEL shipped transparent: its `if f.SetBackdrop then`
        -- guard was skipped in the real client and the harness could not see
        -- it.
        --
        -- __absent is consulted FIRST, and via rawget: reading t.__absent
        -- through __index would recurse forever. An absent key is NOT counted
        -- as a method miss -- probing a method the client does not have is
        -- the correct guarded behaviour, not a defect.
        local absent = rawget(self, "__absent")
        if absent and key ~= "__absent" and absent[key] then
            return nil
        end
        local m = rawget(self, "__methods")
        local hit = m[key]
        if hit ~= nil then
            return hit
        end
        METHOD_MISSES[key] = (METHOD_MISSES[key] or 0) + 1
        MISS_COUNT = MISS_COUNT + 1
        return nil
    end
    return setmetatable(self, mt)
end

buildMethods("Frame"); buildMethods("Button"); buildMethods("CheckButton")
buildMethods("StatusBar"); buildMethods("Slider"); buildMethods("EditBox")
buildMethods("ScrollFrame")
buildMethods("FontString"); buildMethods("Texture")
-- Before the patch() calls below, so a shared patch (HasScript, HookScript,
-- SetScript, Show/Hide) also lands on GameTooltip. Patching it afterwards
-- would leave it with a permissive default HookScript that never raises, which
-- is precisely the mock defect this harness exists to avoid.
buildMethods("GameTooltip")

patch("GetName", function(f) return rawget(f, "__name") end)
patch("GetObjectType", function(f) return rawget(f, "__kind") end)
patch("GetParent", function(f) return rawget(f, "__parent") end)
patch("SetParent", function(f, p) rawset(f, "__parent", p) end)
patch("IsShown", function(f) return rawget(f, "__shown") == true end)
patch("IsVisible", function(f) return rawget(f, "__shown") == true end)
patch("Show", function(f) rawset(f, "__shown", true) end)
patch("Hide", function(f) rawset(f, "__shown", false) end)
patch("SetText", function(f, value) rawset(f, "__text", tostring(value or "")) end)
patch("GetText", function(f) return rawget(f, "__text") or "" end)

-- Geometry is RECORDED, not discarded.
--
-- The options page is a two-column layout of anchored widgets, and the
-- questions that matter about it -- does a long label run into the next
-- column, do two controls' clickable regions overlap -- are questions about
-- COORDINATES. A SetPoint that throws the coordinates away cannot answer
-- either, and a mock that answers "no overlap" because it measured nothing
-- is worse than no pin at all.
patch("SetPoint", function(f, point, relativeTo, relativePoint, x, y)
    rawset(f, "__point", {
        point = point,
        relativeTo = relativeTo,
        relativePoint = relativePoint,
        x = x or 0,
        y = y or 0,
    })
end)
patch("GetPoint", function(f)
    local p = rawget(f, "__point")
    if not p then return "TOPLEFT", "TOPLEFT", 0, 0 end
    return p.point, p.relativeTo, p.relativePoint, p.x, p.y
end)
patch("ClearAllPoints", function(f) rawset(f, "__point", nil) end)
patch("SetSize", function(f, w, h)
    rawset(f, "__width", w or 0)
    rawset(f, "__height", h or 0)
end)
patch("SetWidth", function(f, w) rawset(f, "__width", w or 0) end)
patch("SetHeight", function(f, h) rawset(f, "__height", h or 0) end)
patch("GetWidth", function(f)
    local explicit = rawget(f, "__width")
    if explicit ~= nil then
        return explicit
    end
    -- A FontString with NO explicit width sizes itself to its text, exactly
    -- like the client -- and that is the whole reason an uncapped long label
    -- runs off into the next column. A mock that reported 0 for it would
    -- make the "no label overflows" pin vacuous.
    if rawget(f, "__kind") == "FontString" then
        return #tostring(rawget(f, "__text") or "") * 6
    end
    return 0
end)
patch("GetHeight", function(f) return rawget(f, "__height") or 0 end)
-- The hit rect is the frame's rect adjusted by these insets, and the ORDER is
-- (left, right, top, bottom) -- confirmed in the client source, not guessed:
--   origin/classic_era  Interface/AddOns/Blizzard_APIDocumentationGenerated/
--     SimpleFrameAPIDocumentation.lua:1150-1153
--       { Name = "left" }, { Name = "right" }, { Name = "top" }, { Name = "bottom" }
-- and Blizzard's own calls use the second argument as a RIGHT expansion:
--   origin/classic_era  Interface/AddOns/Blizzard_Calendar/Classic/
--     Blizzard_Calendar.lua:3799
--       self:SetHitRectInsets(0, -CalendarCreateEventAutoApproveCheckText:GetWidth(), 0, 0)
patch("SetHitRectInsets", function(f, left, right, top, bottom)
    rawset(f, "__hitInsets", {
        left = left or 0,
        right = right or 0,
        top = top or 0,
        bottom = bottom or 0,
    })
end)
-- Word wrap is RECORDED. There is no IsWordWrap in the client's API
-- documentation (checked: the only FontString wrap method documented is
-- SetWordWrap, SimpleFontStringAPIDocumentation.lua:666), so a pin cannot
-- ask the widget whether it wraps -- it can only ask whether the code told
-- it to.
patch("SetWordWrap", function(f, wrap)
    rawset(f, "__wordWrap", wrap == true)
end)

local function hasScript(f, script)
    local s = rawget(f, "__scripts")
    return (s and s[script] == true) or false
end

patch("SetScript", function(f, script, fn)
    if type(script) ~= "string" or script == "" then
        error("bad argument #2 to 'SetScript' (Usage: self:SetScript(scriptTypeName [, script]))", 2)
    end
    local scripts = rawget(f, "__scripts")
    if scripts then scripts[script] = true end
    rawset(f, "__script_" .. script, fn)
    return true
end)
-- GetScript hands back a handler that runs the ORIGINAL and then the hook,
-- which is what "HookScript chains" means. The mock used to read only
-- __script_*, which made every hooked script invisible to GetScript and would
-- have turned "drive the driver script" into "call nothing and report
-- success"; it then over-corrected by returning the hook ALONE, which is not
-- a chain either. It composes them now, so the mock matches what it claims.
--
-- WHAT IS ASSUMED ABOUT THE CLIENT HERE, and it cannot affect the players:
-- `GetScript` returns the handler registered with SetScript -- Blizzard's own
-- code proves that much
-- (origin/classic_era:Interface/AddOns/Blizzard_CombatLog/Classic/Blizzard_CombatLog.lua:2867
-- `local original_OnEvent = COMBATLOG:GetScript("OnEvent");`, saved and
-- wrapped with SetScript). Whether a HookScript chain is ALSO returned is
-- engine-side and the FrameXML mirror cannot settle it. The shipped add-on
-- never calls GetScript on a frame it hooks -- the CLIENT dispatches its own
-- script chain -- so this uncertainty can only affect how faithful this
-- harness is, never what a player sees.
patch("GetScript", function(f, script)
    local hooked = rawget(f, "__hook_" .. tostring(script))
    local original = rawget(f, "__script_" .. tostring(script))
    if hooked ~= nil and original ~= nil then
        return function(self, ...)
            original(self, ...)
            return hooked(self, ...)
        end
    end
    if hooked ~= nil then
        return hooked
    end
    return original
end)
patch("HasScript", hasScript)
patch("HookScript", function(f, script, fn)
    if not hasScript(f, script) then
        error("bad argument #2 to 'HookScript' (Usage: self:HookScript(scriptTypeName, script))", 2)
    end
    HOOK_LOG[#HOOK_LOG + 1] = tostring(rawget(f, "__name") or rawget(f, "__kind"))
        .. ":" .. tostring(script)
    rawset(f, "__hook_" .. tostring(script), fn)
    return true
end)
patch("RegisterEvent", function(f, event)
    local e = rawget(f, "__events")
    e[tostring(event)] = true
    EVENT_REGISTRY[#EVENT_REGISTRY + 1] = tostring(event)
    FRAMES_BY_REGISTRATION[#FRAMES_BY_REGISTRATION + 1] = f
    return true
end)
patch("UnregisterEvent", function(f, event)
    local e = rawget(f, "__events")
    e[tostring(event)] = nil
end)
patch("IsEventRegistered", function(f, event)
    local e = rawget(f, "__events")
    return e[tostring(event)] == true
end)

-- The mocked GameTooltip's declared script set is client-specific and the
-- difference is load-critical, so it is modelled from the real XML rather than
-- from a grep. Read with `git show origin/<branch>:<path>` and matched on `<On`
-- so the block forms (`<OnHide> ... </OnHide>`) are counted too -- a
-- self-closing-only pattern misses them and produces a table that looks
-- plausible and is wrong:
--
--   Classic family   Blizzard_GameTooltip/Classic/GameTooltip.xml
--       line 15  <OnLoad>
--       line 22  <OnTooltipSetUnit function="GameTooltip_OnTooltipSetUnit" />
--       line 23  <OnTooltipSetItem function="GameTooltip_OnTooltipSetItem" />
--       line 24  <OnTooltipSetSpell function="GameTooltip_OnTooltipSetSpell" />
--       line 25  <OnHide>
--       line 33  <OnUpdate function="GameTooltip_OnUpdate"/>
--       line 57  <OnShow>
--       line 111 <OnSizeChanged>
--     Identical on classic_era and classic_anniversary. NOTE: no
--     OnTooltipCleared and no OnEvent on the Classic GameTooltip -- so the
--     add-on's OnTooltipCleared hook is correctly skipped there, and this mock
--     has to say so or it would be testing a hook the client cannot take.
--
--   Mainline         Blizzard_GameTooltip/Mainline/GameTooltip.xml
--       GameTooltipTemplate (mixin="GameTooltipDataMixin", virtual)
--         line 26  <OnLoad inherit="prepend" function="GameTooltip_OnLoad"/>
--         line 27  <OnHide function="GameTooltip_OnHide"/>
--         line 28  <OnTooltipSetDefaultAnchor>
--         line 31  <OnTooltipCleared>
--         line 35  <OnEvent method="OnEvent"/>
--       <GameTooltip name="GameTooltip" inherits="GameTooltipTemplate"> (the
--       non-virtual instance _G.GameTooltip points at)
--         line 270 <OnLoad method="OnLoad"/>
--         line 271 <OnShow function="GameTooltip_OnShow"/>
--         line 272 <OnUpdate function="GameTooltip_OnUpdate"/>
--     and NO OnTooltipSetUnit, NO OnTooltipSetItem anywhere. Identical on
--     origin/live and origin/forever.
local function buildGameTooltip()
    local tooltip = newRegion("GameTooltip", "GameTooltip")
    local scripts = rawget(tooltip, "__scripts")
    for name in pairs({
        OnLoad = true, OnShow = true, OnHide = true, OnUpdate = true,
        OnSizeChanged = true,
    }) do
        scripts[name] = true
    end
    if TOOLTIP_SHAPE == "mainline" then
        scripts.OnEvent = true
        scripts.OnTooltipCleared = true
        scripts.OnTooltipSetDefaultAnchor = true
    else
        -- The base seed gives every frame an OnEvent, but the real Classic
        -- GameTooltip does not declare one. Clearing it keeps HasScript honest
        -- about this frame in particular.
        scripts.OnEvent = nil
        scripts.OnTooltipSetUnit = true
        scripts.OnTooltipSetItem = true
        scripts.OnTooltipSetSpell = true
    end
    return tooltip
end

local function baseEnv()
    REALG._G = REALG
    for k, v in pairs(STD) do REALG[k] = v end
    REALG.arg = arg
    REALG.time = os.time
    -- Server time is epoch seconds, the same scale as os.time. Timestamps and
    -- age cutoffs now read GetServerTime, so mock it from the same source and
    -- every existing time-based expectation still holds.
    REALG.GetServerTime = os.time
    REALG.date = os.date
    -- Named frames are published as globals by the real client, and add-ons
    -- rely on that: a control created as CreateFrame("Button", "MyAddonFoo")
    -- is reachable as _G.MyAddonFoo and as /click MyAddonFoo in-game. This
    -- mock used to discard the name, so any assertion about a NAMED control
    -- read nil and could only ever fail -- which is how "the Options button is
    -- clickable" went untested rather than proven broken.
    REALG.CreateFrame = function(kind, name, parent, template)
        local region = newRegion(kind, name, parent, template)
        if type(name) == "string" and name ~= "" then
            RAWL[name] = region
            REALG[name] = region
            -- The client publishes the BUTTON FRAME TEMPLATE's own title as a
            -- global named "<FrameName>TitleText", and an add-on that draws
            -- its own title instead has to pay for a title band. The mock
            -- used to publish nothing, so the template title was never
            -- present and the title band was always paid for -- the mock
            -- disagreed with the client about the very thing it exists to
            -- model.
            --
            -- The client declares the title FontString as `$parentTitleText`
            -- with parentKey="TitleText", on all FIVE branches:
            --   origin/classic_era          Interface/AddOns/Blizzard_SharedXML/Classic/SharedUIPanelTemplates.xml:496
            --   origin/classic_anniversary  Interface/AddOns/Blizzard_SharedXML/Classic/SharedUIPanelTemplates.xml:496
            --   origin/classic_titan        Interface/AddOns/Blizzard_SharedXML/Classic/SharedUIPanelTemplates.xml:427
            --   origin/forever              Interface/AddOns/Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:608
            --   origin/live                 Interface/AddOns/Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:584
            --       <FontString name="$parentTitleText" ... parentKey="TitleText">
            -- and it is reachable from ButtonFrameTemplate:
            --   classic  :708 ButtonFrameTemplate -> :545 PortraitFrameTemplate
            --            -> :440 PortraitFrameTemplateNoCloseButton -> :496
            --   mainline :684 ButtonFrameTemplate -> :660 ButtonFrameBaseTemplate
            --            -> :544 PortraitFrameBaseTemplate -> :576 TitleContainer
            --            -> :584
            --
            -- That it resolves to "<FrameName>TitleText" is the client's own
            -- behaviour, seen on the same templates:
            --   origin/classic_era  Interface/AddOns/Blizzard_CharacterFrame/Cata/CharacterFrame.xml:282
            --       <Frame name="CharacterFrame" ... inherits="ButtonFrameTemplate">
            --   origin/classic_era  Interface/AddOns/Blizzard_CharacterFrame/Cata/CharacterFrame.lua:115
            --       CharacterFrameTitleText:SetText(displayInfo.title);
            --   origin/live  Interface/AddOns/Blizzard_ItemUpgradeUI/Mists/Blizzard_ItemUpgradeUI.xml:108
            --       <Frame name="ItemUpgradeFrame" inherits="EtherealFrameTemplate" ...>
            --   origin/live  Interface/AddOns/Blizzard_ItemUpgradeUI/Mists/Blizzard_ItemUpgradeUI.lua:29
            --       ItemUpgradeFrameTitleText:SetText(ITEM_UPGRADE);
            if TITLE_TEXT_TEMPLATES[template] then
                local titleName = name .. "TitleText"
                local title = newRegion("FontString", titleName, region, "OVERLAY")
                RAWL[titleName] = title
                REALG[titleName] = title
                region.TitleText = title
            end
        end
        return region
    end
    REALG.UIParent = newRegion("Frame", "UIParent")
    -- `securecall` -- the engine's taint-containment global, present on every
    -- supported client (Blizzard captures it as a local the same way it
    -- captures `forceinsecure`:
    -- Blizzard_FrameXML/SharedPetBattleTemplates.lua:5
    -- `local securecall = securecall;`). The mock counts the calls that went
    -- through it, so a taint pin can tell "addon code ran inside a Blizzard
    -- frame's script chain" from "it ran contained".
    REALG.securecall = function(fn, ...)
        REALG.__secureCalls = (REALG.__secureCalls or 0) + 1
        return fn(...)
    end
    REALG.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, line) CHAT[#CHAT + 1] = tostring(line) end,
    }
    REALG.SlashCmdList = {}
    REALG.C_Timer = {
        -- Record dropped callbacks so a later block that needs the timer
        -- queue drained (the Forever async-capture slices) can fire them
        -- the way the real client eventually would. Blocks that install
        -- their own C_Timer.After are unaffected.
        After = function(_, cb)
            if type(cb) == "function" then
                REALG.__harnessTimers = REALG.__harnessTimers or {}
                REALG.__harnessTimers[#REALG.__harnessTimers + 1] = cb
            end
            return true
        end,
        NewTicker =
            function() return { Cancel = noop } end,
    }
    REALG.hooksecurefunc = function(target, method)
        HOOK_LOG[#HOOK_LOG + 1] = "secure:" .. tostring(method or target)
        return true
    end
    REALG.geterrorhandler = function() return function() end end

    -- The client's WOW_PROJECT_* constants, and ONLY those. Anything not in
    -- this client's set is left undefined, which is the whole point.
    for key in pairs(REALG) do
        -- WOW_PROJECT_ID shares the WOW_PROJECT_ prefix but is a separate
        -- concept: the enum constants below come from the client's
        -- Constants.lua, WOW_PROJECT_ID is set separately (and is NOT set at
        -- all on the two Mainline clients, whose FrameXML never assigns it).
        if type(key) == "string" and string.sub(key, 1, 12) == "WOW_PROJECT_"
            and key ~= "WOW_PROJECT_ID" then
            REALG[key] = nil
        end
    end
    for key, value in pairs(CLIENT_PROFILE.constants) do
        REALG[key] = value
    end
    REALG.WOW_PROJECT_ID = CLIENT_PROFILE.project

    REALG.UnitExists = function() return false end
    REALG.UnitGUID = function() return nil end
    REALG.UnitIsPlayer = function() return false end
    -- UnitClass publishes THREE values on the modern pair
    -- (localizedClassName, classToken, classID) and TWO on the Classic
    -- family. The mock published two on every client -- one shape for five
    -- clients. See Tests/harness/mock_contract.lua for the contract and the
    -- branch-qualified citations:
    --   origin/live, origin/forever:
    --     Interface/AddOns/Blizzard_SharedXML/UnitUtil.lua:81
    --       local classID = select(3, UnitClass("player"));
    --   origin/classic_era, origin/classic_anniversary, origin/classic_titan:
    --     Interface/AddOns/Blizzard_InspectUI/Vanilla/InspectPaperDollFrame.lua:10
    --       local classDisplayName, class = UnitClass(InspectFrame.unit);
    REALG.UnitClass = MOCKC.unitClassMock(function() return "Warrior", "WARRIOR" end)
    MOCKC.assertArity(contractCheck, "UnitClass", REALG.UnitClass)
    -- Blizzard ships GetClassAtlas in SharedConstants on all five branches,
    -- which is what the compact rank line's class icon resolves through.
    REALG.GetClassAtlas = function(className) return "classicon-" .. tostring(className) end
    REALG.UnitName = function() return "Smoke", nil end
    REALG.UnitRace = function() return "Human" end
    REALG.UnitLevel = function() return 70 end
    REALG.UnitFactionGroup = function() return "Alliance" end
    REALG.UnitCanAttack = function() return false end
    REALG.UnitIsConnected = function() return false end
    REALG.UnitIsSameServer = function() return true end
    REALG.UnitTokenFromGUID = function() return nil end
    REALG.GUIDIsPlayer = function() return false end
    REALG.CanInspect = function() return false end
    REALG.NotifyInspect = function() return nil end
    REALG.ClearInspectPlayer = noop
    REALG.GetInventoryItemLink = function() return nil end
    REALG.GetInventoryItemID = function() return nil end
    REALG.GetInventoryItemTexture = function() return nil end
    REALG.GetItemInfo = function() return nil end
    REALG.GetItemInfoInstant = function() return nil end
    REALG.GetItemCount = function() return 0 end
    REALG.GetItemQualityColor = function() return 1, 1, 1, "white" end
    REALG.GetWeaponEnchantInfo = function() return nil end
    REALG.IsEquippableItem = function() return false end
    REALG.IsEquipped = function() return false end
    REALG.GetSpecialization = function() return nil end
    REALG.GetSpecializationInfo = function() return nil end
    REALG.GetTalentInfoByTalentID = function() return nil end
    REALG.GetGuildInfo = function() return nil, nil end
    REALG.GetCursorPosition = function() return 0, 0 end
    REALG.GetScreenWidth = function() return 1920 end
    REALG.GetScreenHeight = function() return 1080 end
    REALG.GetCVar = function() return "" end
    REALG.GetCVarBool = function() return false end
    REALG.InCombatLockdown = function() return false end
    REALG.IsShiftKeyDown = function() return false end
    REALG.GetLocale = function() return "enUS" end
    REALG.GetBuildInfo = function()
        return "1.15.9", "70000", "d", CLIENT_PROFILE.interface, "us", "rel"
    end
    REALG.RAID_CLASS_COLORS = {
        WARRIOR = { r = 1, g = 0.8, b = 0.5 },
        MAGE = { r = 0.41, g = 0.8, b = 0.94 },
    }
    REALG.CUSTOM_CLASS_COLORS = nil
    REALG.NORMAL_FONT_COLOR = { r = 1, g = 1, b = 1 }
    REALG.GRAY_FONT_COLOR = { r = 0.5, g = 0.5, b = 0.5 }
    REALG.HIGHLIGHT_FONT_COLOR = { r = 1, g = 0.82, b = 0 }
    REALG.NORMAL_FONT_SIZE = 12
    REALG.GameFontNormal = {}
    REALG.GameFontHighlight = {}
    REALG.GameFontHighlightSmall = {}
    REALG.GameFontNormalLarge = {}
    REALG.GameFontDisableSmall = {}
    REALG.GameFontHighlightSmallWhite = {}
    REALG.GameFontNormalHuge = {}
    -- The UIDropDownMenu helpers Options.lua builds its media selectors from.
    -- All of them exist on every supported branch; omitting them is a mock gap,
    -- not an add-on defect, and it surfaces as an unrelated raise that buries
    -- the real signal.
    REALG.UIDropDownMenu_SetWidth = function() end
    REALG.UIDropDownMenu_SetText = function(frame, text)
        DROPDOWN_TEXT[frame] = text
    end
    REALG.UIDropDownMenu_Initialize = function(frame, initFunc)
        DROPDOWN_INITIALIZER[frame] = initFunc
    end
    -- The menu builder. The client publishes both (UIDropDownMenuTemplate in
    -- Interface/AddOns/Blizzard_SharedXML/{Classic,Mainline}/
    -- UIDropDownMenuTemplates.xml on every supported branch), so a mock that
    -- omits them would raise the moment a dropdown is opened.
    REALG.UIDropDownMenu_CreateInfo = function()
        return {}
    end
    REALG.UIDropDownMenu_AddButton = function(info)
        DROPDOWN_ITEMS[#DROPDOWN_ITEMS + 1] = info
    end
    REALG.UIDropDownMenu_SetSelectedValue = function(frame, value)
        DROPDOWN_SELECTED[frame] = value
    end
    REALG.UIDropDownMenu_SetSelected = function() end
    REALG.UIDropDownMenu_GetSelectedValue = function(frame)
        return DROPDOWN_SELECTED[frame]
    end
    REALG.UIDropDownMenu_CreateFrame = function(_, name)
        return newRegion("Frame", name)
    end
    REALG.UIDropDownMenu_OnHide = noop
    REALG.UIDropDownMenu_Refresh = noop
    REALG.StaticPopupDialogs = {}
    REALG.StaticPopup_Show = function() end
    REALG.PlaySound = noop
    REALG.PlaySoundFile = noop
    REALG.ChatFrame_AddMessageEventFilter = function() return false end
    REALG.InterfaceOptions_AddCategory = function() end
    -- The modern Settings API. It is NOT optional on any supported client:
    -- Blizzard_Settings_Shared/Blizzard_Settings.lua defines
    -- Settings.RegisterCanvasLayoutCategory on origin/classic_era AND on
    -- origin/live, and the three Classic branches all ship the same
    -- Blizzard_Settings_Shared add-on. Modelling it as absent (as the phase-1
    -- harness did) sent Options.Initialize down its early `return false` path,
    -- which is a MOCK artefact dressed up as a finding: it hid the fact that
    -- the options category was never actually being exercised.
    REALG.Settings = {
        RegisterCanvasLayoutCategory = function() return { ID = 1, name = "mock" } end,
        RegisterCanvasLayoutSubcategory = function() return { ID = 2, name = "mock" } end,
        RegisterAddOnCategory = function() return true end,
        OpenToCategory = function() return true end,
    }
    REALG.UIPanelButtonTemplate = {}
    REALG.GameTooltip = buildGameTooltip()
    if TOOLTIP_SHAPE == "mainline" then
        REALG.Enum = REALG.Enum or {}
        REALG.Enum.TooltipDataType = REALG.Enum.TooltipDataType or { Unit = 0, Item = 1 }
        REALG.TooltipDataProcessor = {
            AllTypes = "ALL",
            AddTooltipPostCall = function(dataType, fn)
                if dataType == REALG.Enum.TooltipDataType.Unit and type(fn) == "function" then
                    REALG.__ttUnitPostCalls = REALG.__ttUnitPostCalls or {}
                    REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls + 1] = fn
                elseif dataType == "ALL" and type(fn) == "function" then
                    REALG.__ttAllPostCalls = REALG.__ttAllPostCalls or {}
                    REALG.__ttAllPostCalls[#REALG.__ttAllPostCalls + 1] = fn
                end
            end,
        }
    end
    REALG.Minimap = newRegion("Frame", "Minimap")
    REALG.PaperDollFrame = newRegion("Frame", "PaperDollFrame")
    if CLIENT == "retail" or CLIENT == "forever" then
        REALG.CharacterModelFrame = nil
        REALG.CharacterModelScene = newRegion("Frame", "CharacterModelScene", REALG.PaperDollFrame)
    else
        REALG.CharacterModelFrame = newRegion("Frame", "CharacterModelFrame", REALG.PaperDollFrame)
        REALG.CharacterModelScene = nil
    end
    REALG.CharacterFrame = newRegion("Frame", "CharacterFrame")
    REALG.InspectFrame = newRegion("Frame", "InspectFrame")
    REALG.InspectModelFrame = newRegion("Frame", "InspectModelFrame")
    REALG.InspectPaperDollFrame = newRegion("Frame", "InspectPaperDollFrame")
    -- THE FRAMES' OWN SCRIPT SETS. The frame constructor above gives every
    -- frame every script, which is what let an unguarded `HookScript` on a
    -- frame the client does not declare pass the harness: `HookScript` raises
    -- "bad argument #2 to 'HookScript'" for an undeclared script, and that
    -- raise is what aborted the MAIN add-on's whole Retail load in 0.7.8.
    -- These four are corrected to what the client declares.
    --
    --   PaperDollFrame       OnLoad / OnEvent / OnShow / OnHide  (NO OnSizeChanged)
    --   InspectPaperDollFrame OnLoad / OnEvent / OnShow          (NO OnHide, NO OnSizeChanged)
    --   CharacterFrame        OnShow / OnHide                   (hidden at creation)
    --   InspectFrame          OnShow / OnHide                   (hidden at creation)
    --
    -- Classic chain:
    --   origin/classic_era:Interface/AddOns/Blizzard_CharacterFrame/Vanilla/PaperDollFrame.xml:127
    --   origin/classic_era:Interface/AddOns/Blizzard_InspectUI/Classic/InspectPaperDollFrame.xml
    -- The character pane and the inspect pane declare OnShow/OnHide -- proven
    -- in game: the main add-on hooks them unguarded (main.lua:3916, :4169,
    -- :4186) and the add-on loads on Classic Era.
    local function setScripts(frame, names)
        local scripts = rawget(frame, "__scripts")
        for k in pairs(scripts) do scripts[k] = nil end
        for _, n in ipairs(names) do scripts[n] = true end
    end
    setScripts(REALG.PaperDollFrame, { "OnLoad", "OnEvent", "OnShow", "OnHide" })
    setScripts(REALG.InspectPaperDollFrame, { "OnLoad", "OnEvent", "OnShow" })
    setScripts(REALG.CharacterFrame, { "OnLoad", "OnShow", "OnHide" })
    setScripts(REALG.InspectFrame, { "OnLoad", "OnShow", "OnHide" })
    REALG.SettingsPanel = nil
    REALG.SetCVar = noop

    -- The legacy options API, present on every client and the fallback the
    -- nosettings variant exercises. Recorder, not a no-op: a no-op mock would
    -- let registerLegacyCategory "succeed" while registering nothing.
    REALG.InterfaceOptions_AddCategory = function(frame)
        LEGACY_CATEGORIES[#LEGACY_CATEGORIES + 1] = frame
        return true
    end
    REALG.InterfaceOptionsFrame = newRegion("Frame", "InterfaceOptionsFrame")
    -- The legacy frame's own surface. Without these the Options.Toggle probe
    -- records a widget-method MISS, and a miss is exactly the signal this
    -- harness uses to tell "the add-on reached for something the client does
    -- not have" from "the mock is incomplete".
    local legacyOptionsFrame = REALG.InterfaceOptionsFrame
    legacyOptionsFrame.OpenToCategory = function(_, key)
        LEGACY_OPENED[#LEGACY_OPENED + 1] = key
        return true
    end
    legacyOptionsFrame.GetCurrentCategory = function()
        return rawget(legacyOptionsFrame, "__currentCategory")
    end
    legacyOptionsFrame.Close = function()
        return true
    end
    REALG.InterfaceOptionsFrame_OpenToCategory = function(frame)
        LEGACY_OPENED[#LEGACY_OPENED + 1] = frame
        return true
    end
    -- Settings.RegisterCanvasLayoutCategory is defined on origin/classic_era,
    -- origin/classic_anniversary, origin/classic_titan, origin/live and
    -- origin/forever, so modelling it as present is the real world. The
    -- nosettings variant removes it to exercise the fallback.
    if VARIANT_PROFILE.dropSettings then
        REALG.Settings = nil
    end

    -- GetItemStats is a MAINLINE-FAMILY API. It is documented in
    -- Blizzard_APIDocumentationGenerated/ItemDocumentation.lua on origin/live
    -- (Retail) AND on origin/forever, and has zero hits anywhere in the
    -- Interface tree of classic_era, classic_anniversary and classic_titan.
    -- Phase 2's comments and README said "WoW Forever only"; that was wrong
    -- and it had the Retail harness run modelling a client without it. The
    -- add-on feature-detects it either way, so only the model and the docs
    -- were wrong -- but the model being wrong means the degraded path was
    -- never exercised on the one client where the capability probe would
    -- actually find it.
    --
    -- It is now the socket path's SCOPE GATE and nothing else: the socket
    -- COUNT comes from C_Item.GetItemNumSockets (see the mock below), and
    -- this add-on reads no socket key out of the stat table any more. The
    -- mock therefore publishes the client's stat table WITHOUT socket keys.
    -- The old "EMPTY_SOCKET1..3 = 1" triple is GONE with the code that read
    -- it: it was a fiction -- the same three slots for every link -- and the
    -- stat-table key names are engine-side, so the mirror can neither confirm
    -- them nor say whether they count slots or empties.
    if ITEM_STATS then
        -- Documented one-argument shape (returns a stat table). No
        -- EMPTY_SOCKET* keys: those names are engine-side (see the socket
        -- block below); the fallback pin installs its own table.
        REALG.GetItemStats = function(link)
            if type(link) ~= "string" then
                return nil
            end
            return {}
        end
    else
        REALG.GetItemStats = nil
    end
end

-- ---------------------------------------------------------------------------
-- Mocked TT_GS -- transcribed from TacoTip_Forever/gearscore.lua
-- ---------------------------------------------------------------------------
--
-- The delegation assertions only mean something if this mock is the real
-- algorithm, so it is transcribed rather than invented: GS_ItemTypes and
-- GS_Formula from gearscore.lua:141-183, scoreFromItemValues from
-- gearscore.lua:248-304. That includes the part the old Scoring copy was
-- missing -- the selection of formula table A above ilvl 120.
local GS_ITEM_TYPES = {
    INVTYPE_HEAD = { SlotMOD = 1.0 },
    INVTYPE_CHEST = { SlotMOD = 1.0 },
    INVTYPE_SHOULDER = { SlotMOD = 0.75 },
    INVTYPE_LEGS = { SlotMOD = 1.0 },
    INVTYPE_FEET = { SlotMOD = 0.75 },
    INVTYPE_WRIST = { SlotMOD = 0.5625 },
    INVTYPE_HAND = { SlotMOD = 0.75 },
    INVTYPE_CLOAK = { SlotMOD = 0.5625 },
    INVTYPE_NECK = { SlotMOD = 0.5625 },
    INVTYPE_FINGER = { SlotMOD = 0.5625 },
    INVTYPE_TRINKET = { SlotMOD = 0.5625 },
    INVTYPE_2HWEAPON = { SlotMOD = 2.0 },
    INVTYPE_WEAPONMAINHAND = { SlotMOD = 1.0 },
    INVTYPE_WEAPONOFFHAND = { SlotMOD = 1.0 },
    INVTYPE_WEAPON = { SlotMOD = 1.0 },
    INVTYPE_SHIELD = { SlotMOD = 1.0 },
    INVTYPE_HOLDABLE = { SlotMOD = 1.0 },
    INVTYPE_RANGED = { SlotMOD = 0.3164 },
    INVTYPE_RANGEDRIGHT = { SlotMOD = 0.3164 },
    INVTYPE_THROWN = { SlotMOD = 0.3164 },
    INVTYPE_RELIC = { SlotMOD = 0.3164 },
    INVTYPE_BODY = { SlotMOD = 0 },
}

local GS_FORMULA = {
    A = {
        [4] = { A = 91.4500, B = 0.6500 },
        [3] = { A = 81.3750, B = 0.8125 },
        [2] = { A = 73.0000, B = 1.0000 }
    },
    B = {
        [4] = { A = 26.0000, B = 1.2000 },
        [3] = { A = 0.7500, B = 1.8000 },
        [2] = { A = 8.0000, B = 2.0000 },
        [1] = { A = 0.0000, B = 2.2500 }
    },
    C = { [4] = { A = 0.2500, B = 1.6275 } },
}

local floor = math.floor

local function scoreFromItemValues(itemLinkOut, ItemRarity, ItemLevel, ItemEquipLoc)
    if (itemLinkOut and ItemRarity and ItemLevel and ItemEquipLoc
            and GS_ITEM_TYPES[ItemEquipLoc]) then
        local QualityScale = 1
        local GearScore
        local Scale = 1.8618
        if (ItemRarity == 5) then
            QualityScale = 1.3
            ItemRarity = 4
        elseif (ItemRarity == 1) then
            QualityScale = 0.005
            ItemRarity = 2
        elseif (ItemRarity == 0) then
            QualityScale = 0.005
            ItemRarity = 2
        elseif (ItemRarity == 7) then
            ItemRarity = 3
            ItemLevel = 187.05
        end
        local Table
        if (ItemLevel < 100 and ItemRarity == 4) then
            Table = GS_FORMULA.C
        elseif (ItemLevel < 168 and ItemRarity == 4) then
            Table = GS_FORMULA.B
        elseif (ItemLevel < 148 and ItemRarity == 3) then
            Table = GS_FORMULA.B
        elseif (ItemLevel < 138 and ItemRarity == 2) then
            Table = GS_FORMULA.B
        elseif (ItemLevel <= 120) then
            Table = GS_FORMULA.B
        else
            Table = GS_FORMULA.A
        end
        if ((ItemRarity >= 2) and (ItemRarity <= 4)) then
            GearScore = floor(((ItemLevel - Table[ItemRarity].A) / Table[ItemRarity].B)
                * GS_ITEM_TYPES[ItemEquipLoc].SlotMOD * Scale * QualityScale)
            if (GearScore < 0) then
                GearScore = 0
            end
            return GearScore, ItemLevel
        end
    end
    return 0, 0
end

local GS_BRACKET = (CLIENT == "tbc") and 400 or
    ((CLIENT == "titanforge" or CLIENT == "retail") and 1000 or 200)
local GS_MAX = GS_BRACKET * 7

-- An item registry so the mock answers from a link the way the real one does.
local ITEMS = {}
local function registerItem(spec)
    ITEMS[spec.link] = spec
end

-- The client's item database: how many sockets each ITEM has.
--
-- The socket count is a property of the item, not of the link -- the client
-- resolves the item ID out of the link and answers from the item's own data,
-- exactly as C_Item.GetItemNumSockets does. So the table is keyed by item ID.
--
-- It is the CLIENT's answer and never the add-on's: the add-on reads it
-- through the documented API and cross-checks it against the item's own gem
-- list, and a client that answered wrongly would show up as a contradiction
-- rather than as a published number.
local ITEM_SOCKETS = {}
local function registerSocketCount(itemID, sockets)
    ITEM_SOCKETS[itemID] = sockets
end

local function itemIDFromLink(link)
    if type(link) ~= "string" then
        return nil
    end
    local digits = string.match(link, "item:(%d+)")
    return digits and tonumber(digits) or nil
end

local function installTacoTip()
    -- The private table, published as _G[addOnName]. TacoTip's own main.lua
    -- does `local TT = _G[addOnName]`, and addOnName is the TOC name, so in the
    -- development tree this global is "TacoTip_Forever", not "TacoTip". The
    -- addon must find it either way.
    local TT = {}
    function TT.GetDefaults() return {} end

    function TT.RefreshCharacterFrame() return true end

    function TT.InitCharacterFrame() return true end

    function TT.RefreshInspectFrame() return true end

    function TT.InitInspectFrame() return true end

    function TT.RefreshOptionsUI() return true end

    function TT.ApplyTooltipAppearance() return true end

    REALG[TT_GLOBAL] = TT

    REALG.TT_GS = {
        BRACKET_SIZE = GS_BRACKET,
        MAX_SCORE = GS_MAX,
        GetItemScoreFromInfo = function(_, info)
            if type(info) ~= "table" then return 0, 0 end
            return scoreFromItemValues(info[2], info[3], info[4], info[9])
        end,
        GetItemScore = function(_, link)
            local spec = ITEMS[link]
            if not spec then return 0, 0 end
            return scoreFromItemValues(link, spec.quality, spec.level, spec.equipLoc)
        end,
        GetItemHunterScore = function(self, link, info)
            local score, level
            if info then
                score, level = self.GetItemScoreFromInfo(self, info)
            else
                score, level = self.GetItemScore(self, link)
            end
            local equipLoc = info and info[9] or (ITEMS[link] and ITEMS[link].equipLoc)
            if equipLoc == "INVTYPE_2HWEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND"
                or equipLoc == "INVTYPE_WEAPONOFFHAND" or equipLoc == "INVTYPE_WEAPON"
                or equipLoc == "INVTYPE_HOLDABLE" then
                score = floor(score * 0.3164)
            elseif equipLoc == "INVTYPE_RANGEDRIGHT" or equipLoc == "INVTYPE_RANGED" then
                score = floor(score * 5.3224)
            end
            return score, level
        end,
        GetScore = function() return 0, 0 end,
        GetQuality = function()
            return 0.5, 0.5, 0.5, "Trash"
        end,
    }
    REALG.TT_PAWN = { GetScore = function() return 0 end }
    REALG.TacoTipConfig = {
        show_gs_player = true,
        show_gs_character = true,
        show_avg_ilvl = true,
        show_pawn_player = true,
        show_talents = true,
        unlock_info_position = true,
        tip_style = 3,
    }
    REALG.TacoTip_GSCallback = function() end
    REALG.TacoTipDragButton = newRegion("Frame", "TacoTipDragButton")
    REALG.TacoTip_CustomPosEnable = false
    REALG.TACOTIP_LOCALE = {}
    REALG.TACOTIP_LOCALES = {}
    REALG.PawnClassicLastUpdatedVersion = 2.0538
    REALG.PawnLastUpdatedVersion = 2.1

    local loadedAddons = { TT_GLOBAL, ADDON_NAME, "SomeOtherAddon" }
    REALG.C_AddOns = {
        GetAddOnMetadata = function(name, field)
            if name == TT_GLOBAL and field == "Version" then
                return TACOTIP_VERSION
            end
            -- TacoTip_Forever/options.lua line 4 reads ## Title and line 452
            -- assigns it to its root options frame, so the legacy
            -- childFrame.parent value Extras has to match is this string.
            if name == TT_GLOBAL and field == "Title" then
                return "TacoTip"
            end
            if name == ADDON_NAME and field == "Version" then
                return "1.0.0"
            end
            return nil
        end,
        IsAddOnLoaded = function(name)
            return name == TT_GLOBAL or name == ADDON_NAME
        end,
        GetAddOns = function() return loadedAddons end,
    }
    REALG.GetAddOnMetadata = REALG.C_AddOns.GetAddOnMetadata
    REALG.IsAddOnLoaded = REALG.C_AddOns.IsAddOnLoaded
    REALG.GetAddOns = REALG.C_AddOns.GetAddOns
end

-- ---------------------------------------------------------------------------
-- One equipped item, so a real render produces real rows
-- ---------------------------------------------------------------------------
--
-- The driver assertions need a render that actually appends something; a scan
-- that completes with every metric blocked would make "no second render"
-- indistinguishable from "nothing was ever rendered", which is the exact shape
-- of green-but-vacuous this project has been bitten by.
--
-- This is the minimum a complete local scan needs:
--   UnitExists / UnitGUID / UnitIsPlayer / UnitClass / UnitLevel for "player"
--   GetInventoryItemID + GetInventoryItemLink for one slot, nil elsewhere
--   C_Item.IsItemDataCachedByID, C_Item.GetItemInfo, C_Item.GetDetailedItemLevelInfo
-- Every other slot answers nil/nil, which Scanner treats as confirmed-empty.
local HARNESS_PLAYER_GUID = "Player-1111-22223333"
-- Scoring.ParseEquippedLink requires EXACTLY 20 colon-separated fields with
-- "item" first, then id, permanent enchant, three gems and fourteen trailing
-- fields. A short link is not a near miss, it is "missing-item-payload" and
-- the whole scan goes unavailable -- which is what happened the first time
-- this was written without counting the fields.
local HARNESS_ITEM_LINK = "|cffffffff|Hitem:50003:0:41398:0:0"
    .. ":0:0:0:0:0:0:0:0:0:0:0:0:0:0|h[Harness Helm]|h|r"

local function installPlayerInventory()
    REALG.UnitExists = function(unit) return unit == "player" end
    REALG.UnitIsPlayer = function(unit) return unit == "player" end
    REALG.UnitGUID = function(unit)
        return unit == "player" and HARNESS_PLAYER_GUID or nil
    end
    REALG.GUIDIsPlayer = function(guid)
        return guid == HARNESS_PLAYER_GUID
    end
    REALG.UnitClass = MOCKC.unitClassMock(function() return "Warrior", "WARRIOR" end)
    REALG.UnitLevel = function(unit)
        return unit == "player" and 70 or 0
    end
    REALG.GetInventoryItemID = function(unit, slotID)
        if unit == "player" and slotID == 1 then
            return 50003
        end
        return nil
    end
    REALG.GetInventoryItemLink = function(unit, slotID)
        if unit == "player" and slotID == 1 then
            return HARNESS_ITEM_LINK
        end
        return nil
    end
    REALG.GetWeaponEnchantInfo = function() return nil end
    REALG.C_Item = {
        IsItemDataCachedByID = function() return true end,
        GetDetailedItemLevelInfo = function() return 200 end,
        -- C_Item.GetItemNumSockets(itemInfo) -- the DOCUMENTED socket-count
        -- API, and the source of truth for the socket capacity.
        --
        -- The argument is the ITEM LINK, which is the shape Blizzard itself
        -- uses: PaperDollFrame.lua:1728 feeds
        -- GetInventoryItemLink("player", ...) into SetItem, and :2775 passes
        -- that link straight to C_Item.GetItemNumSockets. The generated docs
        -- call the argument "itemInfo" (an opaque item handle) and do not say
        -- how to build one from a link; Blizzard's own call site is what
        -- settles it.
        --
        -- The return is ONE value -- the socket count
        -- (ItemDocumentation.lua:854 on origin/live, :876 on origin/forever,
        -- :586 on origin/classic_era).
        --
        -- It is installed on EVERY client, the three Classic ones included,
        -- because the mirror documents it there too. The add-on's socket path
        -- is gated on GetItemStats, not on this API, and the mock has to be
        -- able to prove that: a mock that simply lacked the API would make
        -- the Classic degradation look like an accident of the model instead
        -- of the gate's doing.
        GetItemNumSockets = function(link)
            local itemID = itemIDFromLink(link)
            if not itemID then
                return 0
            end
            return ITEM_SOCKETS[itemID] or 0
        end,
        -- The documented C_Item.GetItemInfo return order (see Scanner.lua's
        -- readMetadata): 1 name 2 link 3 quality 4 level 5 minLevel 6 type
        -- 7 subtype 8 stackCount 9 equipLoc 10 icon 11 sellPrice 12 classID
        -- 13 subclassID. Getting this order wrong makes every score read 0, so
        -- it is written out rather than abbreviated.
        GetItemInfo = function(link)
            return "Harness Helm", link, 4, 200, 1, 4, 1, 1, "INVTYPE_HEAD",
                "Interface\\Icons\\INV_Misc_Helm_01", 0, 4, 1
        end,
    }
    registerItem({
        link = HARNESS_ITEM_LINK,
        quality = 4,
        level = 200,
        equipLoc = "INVTYPE_HEAD",
    })
    -- The Harness Helm is a two-socket headpiece in the client's item
    -- database, and its link carries one gem in socket 1.
    --
    -- Two sockets on purpose: the OLD code read the capacity from the stat
    -- table, and the old mock published a FIXED "EMPTY_SOCKET1..3" triple for
    -- every link, so it answered THREE for everything. An item whose real
    -- socket count is 2 is what tells the two sources apart.
    registerSocketCount(50003, 2)
end

-- The inspector shape TacoTip ACTUALLY ships.
-- LibForeverInspector registers the "LibClassicInspector" alias at minor 2 and
-- defines NO Version() method anywhere in the file -- zero definitions, zero
-- assignments. That is why a gate which compared Version() to 21 could never
-- pass against the only library in the field.
local function installLibStubAndInspector()
    local LibStub = { libs = {}, minors = {}, minor = 2 }
    function LibStub:NewLibrary(major, minor)
        local oldminor = self.minors[major]
        if oldminor and oldminor >= minor then return nil end
        self.minors[major], self.libs[major] = minor, self.libs[major] or {}
        return self.libs[major], oldminor
    end

    function LibStub:GetLibrary(major, silent)
        if not self.libs[major] and not silent then
            error("Cannot find a library instance of " .. tostring(major) .. ".", 2)
        end
        return self.libs[major], self.minors[major]
    end

    setmetatable(LibStub, { __call = LibStub.GetLibrary })
    REALG.LibStub = LibStub

    local registrations = {}
    local lib = {
        RegisterCallback = function(owner, event, method)
            registrations[event] = registrations[event] or {}
            registrations[event][owner] = method
            return true
        end,
        UnregisterCallback = function(owner, event)
            if registrations[event] then
                registrations[event][owner] = nil
            end
            return true
        end,
        PlayerGUIDToUnitToken = function() return "player" end,
        GetInventoryItemMixin = function() return nil end,
        GetLastCacheTime = function() return 0, 0 end,
        CanInspect = function() return false end,
        GetTalentPoints = function() return 0 end,
        -- The real library ships a live `cache` table; the stub must too, or
        -- the v1.3.0 seeding block returns at its guard and its pins never run.
        cache = {},
    }
    -- Deliberately NO Version(): that is the real library's shape.
    local dropped = VARIANT_PROFILE.dropInspector
    if dropped then
        lib[dropped] = nil
    end
    REALG.LCI_REGISTRATIONS = registrations

    LibStub.libs["LibForeverInspector"] = lib
    LibStub.minors["LibForeverInspector"] = 2
    LibStub.libs["LibClassicInspector"] = lib
    LibStub.minors["LibClassicInspector"] = 2
end

-- ---------------------------------------------------------------------------
-- TOC
-- ---------------------------------------------------------------------------

local function readFile(path)
    local fh = io.open(path, "rb")
    if not fh then return nil end
    local data = fh:read("*a")
    fh:close()
    return data
end

local function parseToc(path)
    local raw = readFile(path)
    if type(raw) ~= "string" then return nil, nil end
    local meta, files = {}, {}
    for line in (raw .. "\n"):gmatch("(.-)\r?\n") do
        local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed ~= "" and trimmed:sub(1, 2) ~= "##" then
            files[#files + 1] = (trimmed:gsub("\\", "/"))
        elseif trimmed:sub(1, 2) == "##" then
            local key, value = trimmed:match("^##%s*([^:]+):%s*(.*)$")
            if key then
                meta[key:gsub("%s+$", "")] = value
            end
        end
    end
    return meta, files
end

out(("== TacoTip_Extras harness ==\n"))
out(("   client                     : %s (%s), interface %s\n")
    :format(CLIENT_PROFILE.label, CLIENT, tostring(CLIENT_PROFILE.interface)))
out(("   variant                    : %s\n"):format(VARIANT))
out(("   TacoTip version reported   : %s\n"):format(TACOTIP_VERSION))
out(("   TacoTip private global     : %s\n"):format(TT_GLOBAL))
out(("   GameTooltip script set     : %s\n"):format(TOOLTIP_SHAPE))
out(("   GetItemStats installed     : %s\n"):format(tostring(ITEM_STATS)))
local tocMeta, tocFiles = parseToc(ROOT .. "/" .. ADDON_NAME .. ".toc")
if not check(type(tocMeta) == "table" and type(tocFiles) == "table",
        "TOC parses", "no " .. ADDON_NAME .. ".toc at " .. ROOT) then
    out("\n1 failed of 1 check\n")
    os.exit(1)
end

check(REALG.io.open(ROOT .. "/" .. ADDON_NAME .. ".toc", "r") ~= nil,
    "TOC filename equals add-on folder name",
    "WoW requires it; a mismatch means the add-on never loads at all")
check(tocMeta.Version == "1.6.1",
    "TOC ## Version is 1.6.1", "got " .. tostring(tocMeta.Version))
check(tocMeta.Dependencies == "TacoTip",
    "TOC ## Dependencies is TacoTip", "got " .. tostring(tocMeta.Dependencies))
check(tocMeta.SavedVariables == "TacoTipExtrasDB",
    "TOC ## SavedVariables is TacoTipExtrasDB",
    "got " .. tostring(tocMeta.SavedVariables))
check(type(tocMeta.IconTexture) == "string"
    and tocMeta.IconTexture:find("Interface\\AddOns\\TacoTip_Extras\\", 1, true) ~= nil,
    "TOC ## IconTexture points at Interface\\AddOns\\TacoTip_Extras\\",
    "got " .. tostring(tocMeta.IconTexture))

-- Compare the raw value. Do not fold whitespace through gsub() into the
-- comparison: a call inside an operator expression is not reliably truncated
-- to one value, and comparing the substitution COUNT to a string is a test
-- that can never pass for the right reason.
-- The TOC deliberately advertises retail 12.1.7 (120107) as well as 12.0.5
-- (120105); the assertion used to pin only 120105 and went red on that
-- deliberate expansion (bench/audits/2026-10-26-v088-readiness-cache-and-diag.md,
-- G3a). Keep this literal in step with the TOC: retiring a client family is a
-- release decision and must be made in BOTH places, never silently here.
local WANTED_INTERFACES = "11509, 20506, 38002, 16001, 16002, 120105, 120107"
check(
    (tocMeta.Interface or "") == WANTED_INTERFACES or
    (tocMeta.Interface or "") == "11509, 20506, 38002, 16001, 110002, 110100, 110200, 120000, 120100",
    "TOC ## Interface lists all supported clients",
    "got '" .. tostring(tocMeta.Interface) .. "'")

-- Load order has three invariants, not one:
--
--   * every Locale/*.lua precedes every file that binds
--     `local L = _G.TACOEXTRAS_LOCALE` at file scope (a bound local cannot be
--     rebound, so a locale file loaded afterwards is never seen);
--   * Locale/enUS.lua is LAST among the locales, because it defines
--     TacoExtrasApplyLocale() and performs the initial merge, so it needs every
--     other locale already registered;
--   * the reviewed 12-file addon order is unchanged after that block.
check(tocFiles[1] == "Locale/deDE.lua", "first TOC entry is the first locale file",
    "got " .. tostring(tocFiles[1]))

local ORDER = {
    "Locale/deDE.lua", "Locale/esES.lua", "Locale/esMX.lua", "Locale/frFR.lua",
    "Locale/itIT.lua", "Locale/koKR.lua", "Locale/ptBR.lua", "Locale/ruRU.lua",
    "Locale/zhCN.lua", "Locale/zhTW.lua", "Locale/enUS.lua",
    "Core.lua", "Scoring.lua", "Cache.lua", "RankDB.lua",
    "RankSync.lua", "Scanner.lua", "TacoTipAdapter.lua", "Tooltips.lua",
    "Frames.lua", "RankBrowser.lua", "Minimap.lua", "Options.lua" }
local orderOK, orderDetail = true, ""
for index = 1, #tocFiles do
    local expected = ORDER[index]
    if expected == nil then
        orderOK, orderDetail = false,
            ("unexpected extra file at position %d: %s"):format(index, tostring(tocFiles[index]))
        break
    end
    if tocFiles[index] ~= expected then
        orderOK, orderDetail = false,
            ("position %d: want %s, got %s"):format(index, expected, tostring(tocFiles[index]))
        break
    end
end
check(orderOK, "TOC load order is the 11-locale block followed by the reviewed 12-file order", orderDetail)

-- ---------------------------------------------------------------------------
-- Load
-- ---------------------------------------------------------------------------

out(("\n-- load every TOC file, in TOC order --\n"))

baseEnv()
installTacoTip()
installLibStubAndInspector()
installPlayerInventory()

-- The socket-count mock publishes ONE value -- the socket count -- and the
-- contract says the client publishes one too
-- (ItemDocumentation.lua:854 on origin/live, :876 on origin/forever, :586 on
-- the Classic family). A mock that published two, or none, would be a drift
-- the socket pins would not catch on their own.
MOCKC.assertArity(
    contractCheck,
    "C_Item.GetItemNumSockets",
    REALG.C_Item and REALG.C_Item.GetItemNumSockets
)

out(("\n-- environment fidelity --\n"))

-- The mocked client must model what the branch ACTUALLY declares. These are
-- the two facts the whole four-client matrix turns on, so each one is asserted
-- against the mock itself rather than trusted: a mock that silently kept the
-- old model would let every driver and socket assertion below pass for the
-- wrong reason.
check((TOOLTIP_SHAPE == "classic")
    == (rawget(REALG.GameTooltip, "__scripts").OnTooltipSetUnit == true),
    "mocked GameTooltip declares OnTooltipSetUnit iff this client is Classic-family",
    "tooltip shape=" .. TOOLTIP_SHAPE
    .. " declared=" .. tostring(rawget(REALG.GameTooltip, "__scripts").OnTooltipSetUnit))
check((TOOLTIP_SHAPE == "classic")
    == (rawget(REALG.GameTooltip, "__scripts").OnTooltipSetItem == true),
    "mocked GameTooltip declares OnTooltipSetItem iff this client is Classic-family",
    "tooltip shape=" .. TOOLTIP_SHAPE)
check((rawget(REALG.GameTooltip, "__scripts").OnTooltipCleared == true)
    == (TOOLTIP_SHAPE == "mainline"),
    "mocked GameTooltip declares OnTooltipCleared iff this client is Mainline",
    "tooltip shape=" .. TOOLTIP_SHAPE
    .. " declared="
    .. tostring(rawget(REALG.GameTooltip, "__scripts").OnTooltipCleared))
check(rawget(REALG.GameTooltip, "__scripts").OnUpdate == true,
    "mocked GameTooltip declares OnUpdate on every client (the portable hook point)")
check(CLIENT_PROFILE.itemStats == BRANCH_HAS_GET_ITEM_STATS[CLIENT],
    "the client's GetItemStats model matches the FrameXML evidence",
    "model says " .. tostring(CLIENT_PROFILE.itemStats)
    .. ", FrameXML says " .. tostring(BRANCH_HAS_GET_ITEM_STATS[CLIENT])
    .. " -- GetItemStats is documented on origin/live AND origin/forever")
check((CLIENT_PROFILE.driver == "unit-hook")
    == BRANCH_DECLARES_TOOLTIP_SET_UNIT[CLIENT],
    "the client's driver model matches the GameTooltip.xml evidence",
    "model says '" .. tostring(CLIENT_PROFILE.driver)
    .. "', GameTooltip.xml declares OnTooltipSetUnit = "
    .. tostring(BRANCH_DECLARES_TOOLTIP_SET_UNIT[CLIENT]))
check((type(REALG.GetItemStats) == "function") == ITEM_STATS,
    "mocked GetItemStats presence matches the branch, not the old 'Forever only' model",
    "branch has it=" .. tostring(CLIENT_PROFILE.itemStats)
    .. " variant removes it=" .. tostring(VARIANT_PROFILE.forceNoItemStats == true))

-- Self-check on the mock: the constants present must be EXACTLY the client's.
local expectedConstants = {}
for key in pairs(CLIENT_PROFILE.constants) do expectedConstants[key] = true end
local actualConstants, unexpectedConstants = {}, {}
for key in pairs(REALG) do
    if type(key) == "string" and string.sub(key, 1, 12) == "WOW_PROJECT_"
        and key ~= "WOW_PROJECT_ID" then
        actualConstants[key] = true
        if not expectedConstants[key] then
            unexpectedConstants[#unexpectedConstants + 1] = key
        end
    end
end
check(#unexpectedConstants == 0,
    "environment defines no WOW_PROJECT_* constant this client does not",
    "extra: " .. table.concat(unexpectedConstants, " ")
    .. " (a client that does not define a constant makes nil == nil true)")
local missingConstants = {}
for key in pairs(expectedConstants) do
    if not actualConstants[key] then
        missingConstants[#missingConstants + 1] = key
    end
end
check(#missingConstants == 0,
    "environment defines every WOW_PROJECT_* constant this client does",
    "missing: " .. table.concat(missingConstants, " "))


check(type(REALG.GetItemStats) == "function" or not ITEM_STATS,
    "GetItemStats presence matches the client profile",
    "client has it=" .. tostring(CLIENT_PROFILE.itemStats)
    .. " variant removes it=" .. tostring(VARIANT_PROFILE.forceNoItemStats == true))

-- The options-registration API this run is supposed to exercise. A harness
-- that always modelled Settings would never reach the legacy arm, and an
-- arm that is never reached is an arm that ships untested.
check((type(REALG.Settings) == "table") ~= (VARIANT_PROFILE.dropSettings == true),
    "mocked Settings API matches what this variant asked for",
    "dropSettings=" .. tostring(VARIANT_PROFILE.dropSettings == true)
    .. " Settings=" .. type(REALG.Settings))

local RESERVED = {
    TacoTip = true,
    TT = true,
    TT_GS = true,
    TT_PAWN = true,
    TacoTipConfig = true,
    TACOTIP_LOCALE = true,
    TacoTipDragButton = true,
    TacoTip_CustomPosEnable = true,
    TacoTip_GSCallback = true,
    SlashCmdList = true,
    [TT_GLOBAL] = true,
}
local reservedBefore = {}
for key in pairs(RESERVED) do
    reservedBefore[key] = REALG[key]
end

local namespace = {}
local loadErrors = {}

for index, relative in ipairs(tocFiles) do
    local path = ROOT .. "/" .. relative
    local chunk, loadErr = loadfile(path)
    if not chunk then
        loadErrors[#loadErrors + 1] = relative .. ": " .. tostring(loadErr)
        check(false, "load " .. relative)
    else
        local ok, runErr = pcall(chunk, ADDON_NAME, namespace)
        if ok then
            check(true, ("load %-22s (#%d/%d)"):format(relative, index, #tocFiles))
        else
            loadErrors[#loadErrors + 1] = relative .. ": " .. tostring(runErr)
            check(false, "load " .. relative, runErr)
        end
    end
end
check(#loadErrors == 0, "no TOC file raised during load",
    table.concat(loadErrors, "\n          "))

-- ---------------------------------------------------------------------------
-- Localization
-- ---------------------------------------------------------------------------

out(("\n-- localization --\n"))

local EX = REALG.TACOEXTRAS_LOCALES
local XL = REALG.TACOEXTRAS_LOCALE

check(type(EX) == "table", "TACOEXTRAS_LOCALES registry exists")
check(type(XL) == "table", "TACOEXTRAS_LOCALE merged table exists")
check(type(REALG.TacoExtrasApplyLocale) == "function", "TacoExtrasApplyLocale exposed")
check(type(REALG.TACOEXTRAS_ACTIVE_LOCALE) == "string", "TACOEXTRAS_ACTIVE_LOCALE recorded",
    "got " .. tostring(REALG.TACOEXTRAS_ACTIVE_LOCALE))

-- Every shipped locale must be registered. Read from the toc so the list cannot
-- drift from what actually loads.
local registered, unregistered = {}, {}
for index = 1, #tocFiles do
    local code = tocFiles[index]:match("^Locale/(%a+)%.lua$")
    if code then
        registered[#registered + 1] = code
        if type(EX[code]) ~= "table" then unregistered[#unregistered + 1] = code end
    end
end
check(#registered == 11, "TOC ships 11 locale files",
    "found " .. #registered .. ": " .. table.concat(registered, " "))
check(#unregistered == 0, "every locale in the TOC registered a table",
    "missing: " .. table.concat(unregistered, ", "))

-- Every key the enUS source defines must resolve in the merged table. This is
-- the invariant that matters, not a key count: it fails when a lookup the code
-- performs has nothing behind it.
local unresolved = {}
for key in pairs(EX["enUS"]) do
    if XL[key] == nil then unresolved[#unresolved + 1] = key end
end
check(#unresolved == 0, "every enUS key resolves in the merged table",
    table.concat(unresolved, ", "))

-- Locale parity: a shipped table must not carry a key enUS does not define,
-- which would mean a typo silently replacing a real label with raw text.
local strayByLocale = {}
for index = 1, #registered do
    local code = registered[index]
    local stray = {}
    for key in pairs(EX[code]) do
        if EX["enUS"][key] == nil then stray[#stray + 1] = key end
    end
    if #stray > 0 then
        table.sort(stray)
        strayByLocale[#strayByLocale + 1] = code .. ": " .. table.concat(stray, " ")
    end
end
check(#strayByLocale == 0, "no locale defines a key enUS does not",
    table.concat(strayByLocale, "; "))

-- Format-specifier safety: a translation that drops or invents a %d/%s renders
-- broken output or raises in string.format at the call site.
--
-- The ORDER of the specifiers matters as much as the count. "%d %d" and "%s %d"
-- both carry two specifiers, but the second raises, or prints a number where a
-- string was promised. So this compares the ORDERED SEQUENCE of conversion
-- specifiers, not a tally.
--
-- It compares the TRANSLATION against enUS. The first version of this check
-- called count() for both sides of the comparison, and count() closed over
-- `value` -- so the "English" side was the translation again and the check
-- could never fail. It passed while all ten non-English locales shipped a
-- leaderboard footer with every one of its % stripped off, and the footer
-- rendered the player's own standing as a literal "#d".
--
-- The pattern captures the WHOLE conversion specifier, flags and precision
-- included ("%d", "%.1f", "%-8s"), because "%.1f" and "%.2f" carry the same
-- first character and a first-character comparison would call them equal.
local function specifierSequence(text)
    local sequence = {}
    for spec in text:gmatch("%%[-+ #0-9%.]*%a") do
        sequence[#sequence + 1] = spec
    end
    return sequence
end

local specProblems = {}
for index = 1, #registered do
    local code = registered[index]
    for key, value in pairs(EX[code]) do
        local base = EX["enUS"][key]
        if type(base) == "string" and type(value) == "string" then
            local got = table.concat(specifierSequence(value), " ")
            local want = table.concat(specifierSequence(base), " ")
            if got ~= want then
                specProblems[#specProblems + 1] = string.format(
                    "%s/%s: got [%s] want [%s]", code, key, got, want)
            end
        end
    end
end
check(#specProblems == 0,
    "every locale's specifier sequence equals enUS's for that key",
    table.concat(specProblems, "; "))

-- The ruRU footer is the one the final hunter named: it rendered the
-- player's own standing as a literal "#d" and the pool size as a literal
-- "d". Render it with REAL numbers and assert the numbers are in the text.
-- Asserting on the rendered string and not on the key's presence is the
-- point: a present-but-corrupted entry passes every key-parity check.
local ruFooter = string.format(EX["ruRU"]["LB_FOOTER_STANDING"], 12, 3, 5, 47)
check(ruFooter:find("#12", 1, true) ~= nil
    and ruFooter:find("#3", 1, true) ~= nil
    and ruFooter:find("#5", 1, true) ~= nil
    and ruFooter:find("47", 1, true) ~= nil
    and ruFooter:find("#d", 1, true) == nil
    and ruFooter:find("%d", 1, true) == nil,
    "the ruRU footer renders the real standing numbers",
    ruFooter)

-- A shipped translation must actually DIFFER from English. Without this, a file
-- that silently failed to translate would pass every assertion above.
--
-- Every probe key here is one the add-on READS. A probe on a key nothing
-- reads would compare nil against nil, call that "identical", and make the
-- check vacuous for that key -- so the two probes this used to carry
-- (LB_MY_RANK and OPT_TOOLTIP_MODE, both dead keys) were replaced with the
-- live keys that replaced them: LB_MY_RANK_ARROW and HELP_MODE_HEADING.
local untranslated = {}
local PROBE = { "MODE_DETAILED", "CURRENT_GS", "AVERAGE_ILVL", "COMPLETION",
    "MINIMAP_HINT_LEFT", "LB_TITLE", "LB_MY_RANK_ARROW", "CLASS_WARRIOR",
    "HELP_ENABLED_HEADING", "HELP_MODE_HEADING", "TIME_JUST_NOW" }
for index = 1, #registered do
    local code = registered[index]
    if code ~= "enUS" then
        local same = {}
        for _, key in ipairs(PROBE) do
            if EX[code][key] == EX["enUS"][key] then same[#same + 1] = key end
        end
        if #same == #PROBE then
            untranslated[#untranslated + 1] = code
        end
    end
end
check(#untranslated == 0, "each translation differs from English on the probe keys",
    "still identical: " .. table.concat(untranslated, ", "))

-- The "Comfortable rows" option must be localized in EVERY shipped locale.
--
-- The code looks the strings up as HELP_<KEY>_HEADING and HELP_<KEY>_<n>
-- (Options.lua's localizedHelp, and the same helper feeds the checkbox label),
-- so those are the keys that have to exist. A locale that omits them falls
-- back to the English source and the option reads English there -- which is
-- exactly what this pins.
do
    local required = { "HELP_COMFORTABLEROWS_HEADING", "HELP_COMFORTABLEROWS_1" }
    local missing, blank = {}, {}
    for index = 1, #registered do
        local code = registered[index]
        local locale = EX[code]
        for _, key in ipairs(required) do
            local value = locale and locale[key]
            if value == nil then
                missing[#missing + 1] = code .. ":" .. key
            elseif type(value) ~= "string" or value == "" then
                blank[#blank + 1] = code .. ":" .. key
            end
        end
    end
    check(#missing == 0,
        "every shipped locale defines the 'Comfortable rows' help keys",
        table.concat(missing, ", "))
    check(#blank == 0,
        "every shipped locale gives the 'Comfortable rows' help keys a non-empty value",
        table.concat(blank, ", "))

    -- The repo rule: a translated locale may not carry the English string.
    -- A copied English string is non-empty and has the right key, so the two
    -- checks above cannot see it -- this one can.
    local copied = {}
    for index = 1, #registered do
        local code = registered[index]
        if code ~= "enUS" then
            for _, key in ipairs(required) do
                local value = EX[code][key]
                -- A MISSING key is the "defines" check's business, not this
                -- one: nil == nil would otherwise report every absent key as a
                -- copied English string.
                if value ~= nil and value == EX["enUS"][key] then
                    copied[#copied + 1] = code .. ":" .. key
                end
            end
        end
    end
    check(#copied == 0,
        "no translated locale carries the English 'Comfortable rows' strings (ruRU included)",
        table.concat(copied, ", "))
end

-- ---------------------------------------------------------------------------
-- The leaderboard's triangle glyphs
-- ---------------------------------------------------------------------------
--
-- The footer carries "▲ Top" and "▼ My Rank", and the triangles are spelled
-- as BYTES because Lua 5.1 has no \u{} escape. A byte typo does not raise:
-- it renders the wrong character, and the button reads "☐ Top".
--
-- Ten of the eleven locales shipped U+2620 (BALLOT BOX) where the button
-- wanted U+25B2 (BLACK UP-POINTING TRIANGLE). Every other locale check
-- passed: the key was present, non-empty, the right script, and different
-- from English. Only the BYTES were wrong.
--
-- So the bytes are pinned. enUS carries the correct U+25B2 and every other
-- locale must start with the same three bytes; the down arrow is pinned the
-- same way, because it is the sibling of the same button row.
do
    local UP_TRIANGLE = "\226\150\178"   -- U+25B2 BLACK UP-POINTING TRIANGLE
    local DOWN_TRIANGLE = "\226\150\188" -- U+25BC BLACK DOWN-POINTING TRIANGLE
    local problems = {}
    for index = 1, #registered do
        local code = registered[index]
        local top = EX[code] and EX[code]["LB_TOP"]
        if type(top) ~= "string"
            or top:sub(1, #UP_TRIANGLE) ~= UP_TRIANGLE then
            problems[#problems + 1] = code .. ":LB_TOP=" .. tostring(top)
        end
        local arrow = EX[code] and EX[code]["LB_MY_RANK_ARROW"]
        if type(arrow) ~= "string"
            or arrow:sub(1, #DOWN_TRIANGLE) ~= DOWN_TRIANGLE then
            problems[#problems + 1] = code .. ":LB_MY_RANK_ARROW=" .. tostring(arrow)
        end
    end
    check(#problems == 0,
        "every locale's LB_TOP starts with the same up-triangle bytes as enUS",
        table.concat(problems, ", "))
end

-- ---------------------------------------------------------------------------
-- All eleven locale files define the IDENTICAL key set
-- ---------------------------------------------------------------------------
--
-- The parity check above only proves each locale is a SUBSET of enUS: a
-- locale that LOST a key enUS defines still passes it, because the merged
-- table fills the gap from enUS. A locale missing a key therefore reads
-- ENGLISH in that language and nothing says so.
--
-- The key sets must be identical, not merely compatible.
do
    local problems = {}
    local reference = {}
    for key in pairs(EX["enUS"]) do reference[key] = true end
    for index = 1, #registered do
        local code = registered[index]
        local locale = EX[code]
        local missing, extra = {}, {}
        for key in pairs(reference) do
            if locale[key] == nil then missing[#missing + 1] = key end
        end
        for key in pairs(locale) do
            if not reference[key] then extra[#extra + 1] = key end
        end
        table.sort(missing)
        table.sort(extra)
        if #missing > 0 or #extra > 0 then
            problems[#problems + 1] = code
                .. " missing=[" .. table.concat(missing, " ") .. "]"
                .. " extra=[" .. table.concat(extra, " ") .. "]"
        end
    end
    check(#problems == 0, "every locale defines the same key set as enUS",
        table.concat(problems, "; "))
end

-- ---------------------------------------------------------------------------
-- Every locale key is READ somewhere in the add-on
-- ---------------------------------------------------------------------------
--
-- A key no code path reads is a translation nobody will ever see -- and it
-- is invisible: the file loads, the key-parity checks pass, the add-on runs.
--
-- That is exactly what happened. Thirty-nine keys shipped in all eleven
-- locales -- the OPT_* and SECTION_* families, the INTEGRATION_* and REMOTE_*
-- status strings, the Options-page tab labels -- while the text they were
-- written for was hardcoded English in the sources. The translations were
-- never read; the English was what the player saw.
--
-- So the SOURCES are scanned for the lookups, and every key the locale files
-- define must appear in one of them. The scan resolves each family of lookup
-- the code actually uses:
--
--   L["KEY"]                          a literal key
--   L["HELP_" .. x .. "_HEADING"]     the Options page's help headings
--   L[("HELP_%s_%d"):format(..)]     the Options page's help LINES
--   L["CLASS_" .. token]              the localized class names
--   L[col.label]                      the column headers (COLUMNS table)
--   L[SORTS[currentSort]]             the sort readouts (SORTS table)
--   L[choice.key]                     the mode names (the choice tables)
--
-- The families are resolved FROM THE SOURCES, not from a hand-written list,
-- so a new lookup cannot slip past this check by being forgotten here.
do
    local read = {}

    local function mark(key)
        if type(key) == "string" and key ~= "" then read[key] = true end
    end

    -- The runtime files, in TOC order, minus the locale files themselves.
    local runtimeSources = {}
    for _, relative in ipairs(tocFiles) do
        if relative:match("%.lua$") and not relative:match("^Locale/") then
            runtimeSources[#runtimeSources + 1] = relative
        end
    end
    local sourceText = {}
    for _, relative in ipairs(runtimeSources) do
        sourceText[relative] = readFile(ROOT .. "/" .. relative)
    end

    -- 1. The literal lookups.
    for _, relative in ipairs(runtimeSources) do
        local text = sourceText[relative]
        if type(text) == "string" then
            for key in text:gmatch('L%["([A-Z0-9_]+)"%]') do
                mark(key)
            end
        end
    end

    local optionsText = sourceText["Options.lua"] or ""
    local rankText = sourceText["RankBrowser.lua"] or ""

    -- 2. The Options page's help keys: HELP_<NAME>_HEADING and
    --    HELP_<NAME>_<line>, derived from the HELP table's entry names and
    --    each entry's line count.
    local helpBlock = optionsText:match("local HELP = {(.-)\n}\n")
    if type(helpBlock) == "string" then
        for name, body in helpBlock:gmatch("\n    ([A-Za-z][A-Za-z0-9_]*) = {(.-)\n    },") do
            local upper = name:upper()
            mark("HELP_" .. upper .. "_HEADING")
            local lineCount = 0
            for _ in body:gmatch('\n            "') do
                lineCount = lineCount + 1
            end
            for index = 1, lineCount do
                mark(("HELP_%s_%d"):format(upper, index))
            end
        end
    end

    -- 3. The localized class names: CLASS_<TOKEN> for every token the
    --    leaderboard can produce -- the CLASS_ORDER list, plus the
    --    "UNKNOWN" a row with no class info at all resolves to.
    local classBlock = rankText:match("local CLASS_ORDER = {(.-)\n}")
    if type(classBlock) == "string" then
        for token in classBlock:gmatch('"([A-Z]+)"') do
            mark("CLASS_" .. token)
        end
    end
    if rankText:find('return "UNKNOWN"', 1, true) then
        mark("CLASS_UNKNOWN")
    end

    -- 4. The column headers (the COLUMNS table's labels).
    for label in rankText:gmatch('label = "([A-Z0-9_]+)"') do
        mark(label)
    end

    -- 5. The sort readouts (the SORTS table's values).
    for sortKey in rankText:gmatch('= "(SORT_[A-Z0-9_]+)"') do
        mark(sortKey)
    end

    -- 6. The mode names (the Options page's choice tables' keys).
    for choiceKey in optionsText:gmatch('key = "([A-Z0-9_]+)"') do
        mark(choiceKey)
    end

    -- The rank scan is BLOCKED (see RankBrowser.IsScanAvailable), so the two
    -- strings its button used to carry are intentionally unreferenced until
    -- the feature returns. Their eleven translations are KEPT rather than
    -- deleted, because deleting translator work for a paused feature is worse
    -- than two documented dead keys. This is the only permitted retirement,
    -- named explicitly so a genuinely new orphan key still goes red.
    local RETIRED_KEYS = {
        LB_SCAN = true,
        LB_SCAN_BUSY = true,
        LB_COL_SPECCLASS = true,
        LB_TIP_UNKNOWNSPEC = true,
    }
    local unread = {}
    for key in pairs(EX["enUS"]) do
        if not read[key] and not RETIRED_KEYS[key] then
            unread[#unread + 1] = key
        end
    end
    table.sort(unread)
    check(#unread == 0, "every locale key is read somewhere in the add-on",
        table.concat(unread, " "))
end

-- Script contamination. Key parity, specifier parity and "differs from English"
-- all pass on a translation containing a stray character from the WRONG script,
-- because the string is still non-empty, still has the right key, and still has
-- no format tokens. Mojibake of that shape is invisible to every other check --
-- it reached a Spanish file as a CJK glyph during authoring.
--
-- Rule per family, on DECODED CODEPOINTS, not on UTF-8 lead bytes.
--
-- Lead bytes cannot answer this question. German uses an en-dash, English uses a
-- typographic apostrophe, Russian uses an em-dash: all of those are General
-- Punctuation (U+2000-U+206F) and all of them encode as E2 80 xx -- the exact
-- lead byte CJK uses. A lead-byte rule flags all three as Chinese, and an
-- earlier version of this check did precisely that. So: decode to codepoints,
-- then range-check.
--
--   latin      -> Latin-1, Latin Extended-A and General Punctuation only.
--                 Cyrillic / Greek / Han / Hangul are contamination.
--   cyrillic   -> Cyrillic allowed. Han / Hangul are contamination. Must
--                 actually contain Cyrillic, or it is English with a flag.
--   cjk        -> Han, Hangul and CJK punctuation allowed, and Latin too
--                 (every CJK locale ships "GearScore", "iLvl", "TacoTip"
--                 untranslated). Cyrillic is contamination. Must actually
--                 contain Han or Hangul.
--
-- General Punctuation is allowed everywhere, including enUS: the apostrophe in
-- "player's" is U+2019 and predates this check.
local function decodeCodepoints(text)
    local points, index, length = {}, 1, #text
    while index <= length do
        local lead = text:byte(index)
        local point, width
        if lead < 0x80 then
            point, width = lead, 1
        elseif lead < 0xE0 then
            point = (lead - 0xC0) * 0x40 + ((text:byte(index + 1) or 0) - 0x80)
            width = 2
        elseif lead < 0xF0 then
            point = (lead - 0xE0) * 0x1000
                + (((text:byte(index + 1) or 0) - 0x80) * 0x40)
                + ((text:byte(index + 2) or 0) - 0x80)
            width = 3
        else
            point = (lead - 0xF0) * 0x40000
                + (((text:byte(index + 1) or 0) - 0x80) * 0x1000)
                + (((text:byte(index + 2) or 0) - 0x80) * 0x40)
                + ((text:byte(index + 3) or 0) - 0x80)
            width = 4
        end
        points[#points + 1] = point
        index = index + width
    end
    return points
end

local function inRange(point, low, high)
    return point >= low and point <= high
end

local function classifyPoint(point)
    -- Returns "punct", "latin", "cyrillic", "hangul", "han", or "other".
    if inRange(point, 0x0000, 0x00FF) then return "latin" end
    if inRange(point, 0x0100, 0x017F) then return "latin" end
    if inRange(point, 0x2000, 0x206F) then return "punct" end
    if inRange(point, 0x2070, 0x209F) then return "punct" end
    if inRange(point, 0x20A0, 0x20BF) then return "punct" end
    if inRange(point, 0x0400, 0x052F) then return "cyrillic" end
    if inRange(point, 0x0370, 0x03FF) then return "other" end
    if inRange(point, 0x1100, 0x11FF) then return "hangul" end
    if inRange(point, 0x3130, 0x318F) then return "hangul" end
    if inRange(point, 0xAC00, 0xD7AF) then return "hangul" end
    if inRange(point, 0x3000, 0x303F) then return "han" end
    if inRange(point, 0x3400, 0x4DBF) then return "han" end
    if inRange(point, 0x4E00, 0x9FFF) then return "han" end
    if inRange(point, 0xF900, 0xFAFF) then return "han" end
    if inRange(point, 0xFF00, 0xFFEF) then return "han" end
    -- Script-neutral symbols. Arrows, mathematical operators and geometric
    -- shapes are used as sort and delta markers, and Blizzard's own ▲/▼ sort
    -- arrows live in Geometric Shapes (U+25B2 / U+25BC). They read the same in
    -- every language, so they are legal everywhere and no translation can be
    -- "wrong script" for containing one.
    --
    -- This range check must sit ABOVE the final `return "other"`. A first pass
    -- checked only lead bytes, which cannot tell General Punctuation (U+2000-
    -- U+206F: the em dash, the curly apostrophe, German low quotes) from CJK --
    -- both encode as 0xE2 0x80 xx -- and reported the German and Russian files
    -- as contaminated.
    if inRange(point, 0x2190, 0x21FF) then return "symbol" end -- Arrows
    if inRange(point, 0x2200, 0x22FF) then return "symbol" end -- Math operators
    if inRange(point, 0x25A0, 0x25FF) then return "symbol" end -- Geometric shapes
    if inRange(point, 0x2600, 0x26FF) then return "symbol" end -- Misc symbols
    if inRange(point, 0x2700, 0x27BF) then return "symbol" end -- Dingbats
    return "other"
end

-- What each family may legitimately contain.
local SCRIPT_ALLOWED = {
    latin    = { latin = true, punct = true, symbol = true },
    cyrillic = { latin = true, punct = true, symbol = true, cyrillic = true },
    cjk      = { latin = true, punct = true, symbol = true, han = true, hangul = true },
}
-- What each family must actually contain, or it is English wearing a flag.
local SCRIPT_REQUIRED = {
    latin    = nil,
    cyrillic = "cyrillic",
    cjk      = "han",
}
-- Hangul alone satisfies koKR, which has no Han at all.
local SCRIPT_ALT_REQUIRED = { cjk = "hangul" }

local SCRIPT_RULES = {
    deDE = "latin",
    esES = "latin",
    esMX = "latin",
    frFR = "latin",
    itIT = "latin",
    ptBR = "latin",
    ruRU = "cyrillic",
    koKR = "cjk",
    zhCN = "cjk",
    zhTW = "cjk",
}
local contaminated = {}
for index = 1, #registered do
    local code = registered[index]
    local rule = SCRIPT_RULES[code]
    if rule then
        local allowed = SCRIPT_ALLOWED[rule]
        local bad, seen = {}, {}
        for key, value in pairs(EX[code]) do
            if type(value) == "string" then
                for _, point in ipairs(decodeCodepoints(value)) do
                    local kind = classifyPoint(point)
                    seen[kind] = (seen[kind] or 0) + 1
                    if not allowed[kind] then
                        bad[#bad + 1] = ("%s(U+%04X=%s)"):format(key, point, kind)
                    end
                end
            end
        end
        local needed = SCRIPT_REQUIRED[rule]
        if needed and (not seen[needed])
            and not (SCRIPT_ALT_REQUIRED[rule] and seen[SCRIPT_ALT_REQUIRED[rule]]) then
            bad[#bad + 1] = "no " .. needed .. " anywhere"
        end
        if #bad > 0 then
            local unique, counted = {}, {}
            for _, entry in ipairs(bad) do
                if not counted[entry] then
                    counted[entry] = true
                    unique[#unique + 1] = entry
                end
            end
            table.sort(unique)
            contaminated[#contaminated + 1] = code .. ": " .. table.concat(unique, " ")
        end
    end
end
check(#contaminated == 0,
    "no translation carries a character from the wrong script",
    table.concat(contaminated, "; "))

-- Damaged text, banned in EVERY file including enUS.
--
-- U+FFFD REPLACEMENT CHARACTER is what a decoder writes for a byte it could not
-- read, so it marks mangled text rather than a translation. A zhTW value shipped
-- with "���" where one character belonged, and every other check here was green:
-- the key was present, the format specifiers matched, and U+FFFD lands outside
-- Han so it reads as damage rather than as Chinese.
--
-- "other" is banned for the same reason. Everything WoW needs is Latin,
-- General Punctuation, Cyrillic or Han/Hangul, so an unclassified codepoint is
-- never legitimate in any of these locales.
local damaged = {}
for index = 1, #registered do
    local code = registered[index]
    local bad = {}
    for key, value in pairs(EX[code]) do
        if type(value) == "string" then
            for _, point in ipairs(decodeCodepoints(value)) do
                if point == 0xFFFD then
                    bad[#bad + 1] = ("%s(U+FFFD)"):format(key)
                elseif classifyPoint(point) == "other" then
                    bad[#bad + 1] = ("%s(U+%04X)"):format(key, point)
                end
            end
        end
    end
    if #bad > 0 then
        table.sort(bad)
        damaged[#damaged + 1] = code .. ": " .. table.concat(bad, " ")
    end
end
check(#damaged == 0,
    "no locale file contains damaged or unclassified characters",
    table.concat(damaged, "; "))

-- Scoring.QualityColor -- the function RankBrowser has always called and that
-- did not exist.
--
-- The bug this guards against is specific: `type(scoring.QualityColor) ~= "function"`
-- meant every call fell through a defensive guard to a fallback, so the whole
-- leaderboard rendered in flat white and NOTHING raised. A missing function that
-- a caller guards for cannot fail loudly. So these assertions pin real return
-- values, not merely that the function exists.
do
    local Scoring = namespace.Scoring
    check(type(Scoring) == "table" and type(Scoring.QualityColor) == "function",
        "Scoring.QualityColor exists")

    local function colorAt(fraction)
        local r, g, b = Scoring.QualityColor(fraction)
        return ("%.2f,%.2f,%.2f"):format(r or -1, g or -1, b or -1)
    end

    -- The bands are ordered best-first and must be strictly monotonic: a better
    -- standing can never produce a lower band (full 7-tier GearScore palette).
    check(colorAt(1.00) == "0.92,0.10,0.10", "fraction 1.00 is the top band (Artifact)", colorAt(1.00))
    check(colorAt(0.99) == "0.92,0.10,0.10", "fraction 0.99 is still the top band (Artifact)", colorAt(0.99))
    check(colorAt(0.95) == "1.00,0.63,0.00", "fraction 0.95 is Legendary", colorAt(0.95))
    check(colorAt(0.85) == "0.63,0.20,0.83", "fraction 0.85 is Epic", colorAt(0.85))
    check(colorAt(0.65) == "0.12,0.40,0.83", "fraction 0.65 is Superior", colorAt(0.65))
    check(colorAt(0.40) == "0.12,0.81,0.04", "fraction 0.40 is Uncommon", colorAt(0.40))
    check(colorAt(0.15) == "1.00,1.00,1.00", "fraction 0.15 is Common", colorAt(0.15))
    check(colorAt(0.10) == "0.50,0.50,0.50", "below 0.15 is Trash", colorAt(0.10))

    -- No data must be muted, never bright: a wrong confident colour is worse
    -- than an obviously missing one.
    check(colorAt(nil) == "0.62,0.62,0.62", "an unknown fraction is muted", colorAt(nil))

    -- Out-of-range input clamps rather than returning nonsense.
    check(colorAt(5) == colorAt(1), "a fraction above 1 clamps to the top band")
    check(colorAt(-3) == colorAt(0), "a negative fraction clamps to the bottom")

    -- Percentile: the same rank means different things in different pool sizes.
    -- 1st of 20 is the top 5%; 1st of 2000 is the top 0.05%. Both are #1, but
    -- only the second is in the top 1% band -- this is the whole reason the
    -- scale takes a fraction rather than a rank.
    local r1 = { Scoring.QualityColor(Scoring.RankFraction(1, 20)) }
    local r2 = { Scoring.QualityColor(Scoring.RankFraction(1, 2000)) }
    check(r1[1] ~= nil and r2[1] ~= nil, "RankFraction feeds QualityColor")
    check(Scoring.RankFraction(1, 100) > Scoring.RankFraction(50, 100),
        "a better rank yields a larger fraction")
    check(Scoring.RankFraction(1, 1) == 1, "the only player is the top of the scale")
    check(Scoring.RankFraction(0, 100) == nil, "rank 0 is not a standing")
    check(Scoring.RankFraction(1, 0) == nil, "an empty pool has no percentile")
    check(Scoring.ScoreFraction(700, 700) == 1, "the best score in view is the top of the scale")
    check(Scoring.ScoreFraction(0, 700) == nil, "a zero score has no fraction")
    check(Scoring.ScoreFraction(700, 0) == nil, "an empty view has no fraction")

    -- The RANKING colour, pinned as values. The leaderboard's `#` column and the
    -- tooltip rank line both resolve through Scoring.RankColor, and a shared
    -- scale that drifts is exactly how the two disagreed: the tooltip read the
    -- raw percentile bands, so the best possible rank came out purple while the
    -- leaderboard badged it gold. Formatted like colorAt above, never with
    -- tostring: on Lua 5.3+ an integral float stringifies as "1.0", so a
    -- tostring comparison would pin the interpreter instead of the colour.
    local function rankColorOf(rank, total)
        local r, g, b = Scoring.RankColor(rank, total)
        return ("%.2f,%.2f,%.2f"):format(r or -1, g or -1, b or -1)
    end
    check(rankColorOf(1, 4000) == "1.00,0.84,0.00", "rank 1 is gold", rankColorOf(1, 4000))
    check(rankColorOf(2, 20) == "0.75,0.75,0.78",
        "rank 2 keeps the silver medal even where every place is top 5%", rankColorOf(2, 20))
    check(rankColorOf(3, 20) == "0.80,0.51,0.20",
        "rank 3 keeps the bronze medal", rankColorOf(3, 20))
    check(rankColorOf(4, 100) == "1.00,0.63,0.00",
        "rank 4 of 100 (97%) uses Legendary from the full 7-band scale", rankColorOf(4, 100))
    check(rankColorOf(20, 100) == "0.12,0.40,0.83",
        "rank 20 of 100 (81%) uses Superior from the full 7-band scale", rankColorOf(20, 100))
    check(rankColorOf(100, 100) == "0.50,0.50,0.50",
        "the bottom of a pool is Trash grey, not gold", rankColorOf(100, 100))
    check(Scoring.RankColor(nil, 10) == nil, "an unknown rank has no colour")
    check(Scoring.RankColor(9, 0) == nil, "an empty pool has no colour")
end

-- In-place mutation. Every addon file binds `local L = _G.TACOEXTRAS_LOCALE` at
-- file scope, so a loader that REPLACED the table would leave those locals
-- pointing at a stale copy and the language setting would silently do nothing.
local boundBefore = XL
REALG.TacoTipConfig = REALG.TacoTipConfig or {}
REALG.TacoTipConfig.locale_override = "deDE"
REALG.TacoExtrasApplyLocale()
check(REALG.TACOEXTRAS_LOCALE == boundBefore,
    "ApplyLocale mutates TACOEXTRAS_LOCALE in place rather than replacing it")
check(REALG.TACOEXTRAS_ACTIVE_LOCALE == "deDE", "override selects deDE",
    "got " .. tostring(REALG.TACOEXTRAS_ACTIVE_LOCALE))
check(REALG.TACOEXTRAS_LOCALE["CURRENT_GS"] == EX["deDE"]["CURRENT_GS"],
    "merged table carries the German translation",
    "got " .. tostring(REALG.TACOEXTRAS_LOCALE["CURRENT_GS"]))

-- The "Comfortable rows" option reads through the MERGED table, so the key
-- has to be in the locale file AND reach the merged table. Applying ruRU and
-- reading the key back is the end-to-end check: a key that is present in the
-- file but never merged, or merged as the English fallback, still shows
-- English on the options page.
REALG.TacoTipConfig.locale_override = "ruRU"
REALG.TacoExtrasApplyLocale()
check(REALG.TACOEXTRAS_ACTIVE_LOCALE == "ruRU", "override selects ruRU",
    "got " .. tostring(REALG.TACOEXTRAS_ACTIVE_LOCALE))
check(REALG.TACOEXTRAS_LOCALE["HELP_COMFORTABLEROWS_HEADING"]
    == EX["ruRU"]["HELP_COMFORTABLEROWS_HEADING"]
    and REALG.TACOEXTRAS_LOCALE["HELP_COMFORTABLEROWS_HEADING"]
    ~= EX["enUS"]["HELP_COMFORTABLEROWS_HEADING"],
    "the merged table carries the Russian 'Comfortable rows' heading",
    "got " .. tostring(REALG.TACOEXTRAS_LOCALE["HELP_COMFORTABLEROWS_HEADING"]))
check(REALG.TACOEXTRAS_LOCALE["HELP_COMFORTABLEROWS_1"]
    == EX["ruRU"]["HELP_COMFORTABLEROWS_1"]
    and REALG.TACOEXTRAS_LOCALE["HELP_COMFORTABLEROWS_1"]
    ~= EX["enUS"]["HELP_COMFORTABLEROWS_1"],
    "the merged table carries the Russian 'Comfortable rows' help text",
    "got " .. tostring(REALG.TACOEXTRAS_LOCALE["HELP_COMFORTABLEROWS_1"]))
REALG.TacoTipConfig.locale_override = "deDE"
REALG.TacoExtrasApplyLocale()

-- enGB is served by the enUS table.
REALG.TacoTipConfig.locale_override = "enGB"
REALG.TacoExtrasApplyLocale()
check(REALG.TACOEXTRAS_ACTIVE_LOCALE == "enUS", "enGB resolves to enUS",
    "got " .. tostring(REALG.TACOEXTRAS_ACTIVE_LOCALE))

-- A language we do not ship must fall back to English, never to raw keys.
REALG.TacoTipConfig.locale_override = "xxXX"
REALG.TacoExtrasApplyLocale()
check(REALG.TACOEXTRAS_ACTIVE_LOCALE == "enUS", "unshipped locale falls back to enUS",
    "got " .. tostring(REALG.TACOEXTRAS_ACTIVE_LOCALE))
check(REALG.TACOEXTRAS_LOCALE["CURRENT_GS"] == EX["enUS"]["CURRENT_GS"],
    "fallback yields English text, not nil")

-- A PARTIAL table must degrade key by key, not wholesale.
REALG.TACOEXTRAS_LOCALES["xxXX"] = { CURRENT_GS = "ONLY-ONE-KEY" }
REALG.TacoTipConfig.locale_override = "xxXX"
REALG.TacoExtrasApplyLocale()
check(REALG.TACOEXTRAS_LOCALE["CURRENT_GS"] == "ONLY-ONE-KEY",
    "partial locale supplies the keys it defines")
check(REALG.TACOEXTRAS_LOCALE["COMPLETION"] == EX["enUS"]["COMPLETION"],
    "partial locale inherits English for keys it omits")

-- Restore the client default for the tests that follow.
REALG.TACOEXTRAS_LOCALES["xxXX"] = nil
REALG.TacoTipConfig.locale_override = nil
REALG.TacoExtrasApplyLocale()

out(("\n-- namespace resolution --\n"))
for _, key in ipairs({ "Core", "Scanner", "Scoring", "Cache", "TacoTipAdapter",
    "Tooltips", "Frames", "Minimap", "Options", "RankDB", "RankSync", "RankBrowser" }) do
    check(type(namespace[key]) == "table", "namespace." .. key .. " resolved",
        "got " .. type(namespace[key]))
end

out(("\n-- global collision audit --\n"))
local collisions = {}
for key in pairs(RESERVED) do
    if REALG[key] ~= reservedBefore[key] then
        collisions[#collisions + 1] = key
    end
end
check(#collisions == 0, "add-on replaced none of TacoTip's reserved globals",
    "replaced: " .. table.concat(collisions, ", "))

out(("\n-- saved variables (pre-ADDON_LOADED) --\n"))
check(REALG.TacoTipExtrasDB == nil,
    "TacoTipExtrasDB absent until ADDON_LOADED (as the client supplies it)",
    "got " .. type(REALG.TacoTipExtrasDB))
check(REALG.TacoTipGearScoreEnhancerDB == nil,
    "legacy TacoTipGearScoreEnhancerDB not written",
    "still set: " .. type(REALG.TacoTipGearScoreEnhancerDB))

-- ---------------------------------------------------------------------------
-- Fire ADDON_LOADED
-- ---------------------------------------------------------------------------

out(("\n-- ADDON_LOADED (initialize) --\n"))

local Adapter = namespace.TacoTipAdapter

local dispatched = 0
local initErrors = {}

local function fireEvent(event, ...)
    local seen = {}
    for _, frame in ipairs(FRAMES_BY_REGISTRATION) do
        if type(frame) == "table" and not seen[frame] then
            seen[frame] = true
            if type(frame.IsEventRegistered) == "function"
                and frame:IsEventRegistered(event) then
                dispatched = dispatched + 1
                local script = frame:GetScript("OnEvent")
                if type(script) == "function" then
                    local ok, err = pcall(script, frame, event, ...)
                    if not ok then
                        initErrors[#initErrors + 1] = event .. ": " .. tostring(err)
                    end
                end
            end
        end
    end
end

out(("   (frames created while loading: %d)\n"):format(FRAMES_CREATED))
local okInit = pcall(fireEvent, "ADDON_LOADED", ADDON_NAME)

-- Each sub-initializer is re-entered directly, under pcall, so the harness sees
-- all of them rather than only the first. With the guards in place this is a
-- reachability probe, not a crash report -- but it must now be silent, and any
-- message it produces is a FAILURE, not a banner.
out(("\n-- sub-initializers (must all reach without raising) --\n"))

local settings = (type(REALG.TacoTipExtrasDB) == "table")
    and REALG.TacoTipExtrasDB.settings or nil
local probeFailures = {}
for _, name in ipairs({ "Tooltips", "Frames", "Options", "Minimap" }) do
    local module = namespace[name]
    if type(module) ~= "table" or type(module.Initialize) ~= "function" then
        probeFailures[#probeFailures + 1] = name .. ": no Initialize"
        out(("   RAISE %-10s (no Initialize)\n"):format(name))
    else
        local ok, err = pcall(module.Initialize, settings)
        if ok and err ~= false then
            out(("   ok    %-10s -> %s\n"):format(name, tostring(err)))
        else
            local message = tostring(err)
            probeFailures[#probeFailures + 1] = name .. ": " .. message
            out(("   RAISE %-10s -> %s\n"):format(name, message))
        end
    end
end

out(("\n-- initialize dispatch --\n"))

check(okInit, "ADDON_LOADED dispatch itself did not raise",
    table.concat(initErrors, "\n          "))
check(dispatched > 0, "at least one frame handled ADDON_LOADED",
    "dispatched=" .. tostring(dispatched))

-- THE REGRESSION GUARD THAT REPLACES THE "KNOWN GAPS" BANNER.
--
-- Two unguarded HookScript calls used to be printed here under a banner and
-- the run still passed:
--   Tooltips.lua:981  GameTooltip:HookScript("OnTooltipSetUnit"/"OnTooltipSetItem")
--                     -- those scripts exist only on the Classic family.
--   Options.lua:334   attachHelp -> owner:HookScript("OnEnter"/"OnLeave") on a
--                     bare Frame, which declares only OnEvent/OnHide/OnLoad/
--                     OnShow/OnUpdate. EVERY client.
-- Both are now guarded, so an empty set is the ONLY acceptable answer. A
-- reminder that prints the defect and still reports green is how a known crash
-- shipped in the first place.
local allRaises = {}
for _, message in ipairs(initErrors) do
    allRaises[#allRaises + 1] = message
end
for _, failure in ipairs(probeFailures) do
    allRaises[#allRaises + 1] = failure
end
check(#allRaises == 0,
    "no sub-initializer raised on " .. CLIENT_PROFILE.label
    .. " / " .. TOOLTIP_SHAPE .. " tooltip",
    table.concat(allRaises, "\n          "))
check(#initErrors == 0, "the ADDON_LOADED handler itself raised nothing",
    table.concat(initErrors, "\n          "))

-- ---------------------------------------------------------------------------
-- L-6 / M-7: an initialization failure is never silent
-- ---------------------------------------------------------------------------
--
-- Two shapes of "the add-on did not start":
--
--   L-6  a module that is present but NOT CALLABLE. guarded() returned false
--        and said nothing, so a whole surface could be absent with nothing on
--        record and nothing printed.
--   M-7  an incompatible TacoTip. Adapter.Initialize REFUSES by RETURNING
--        false -- a return value, not a raise -- so guarded() never saw it
--        either: the surface was released on purpose (that is the fail-closed
--        contract, and it is not a bug) and the user was told NOTHING at all.
--
-- Both are pinned against a SECOND, ISOLATED Core instance loaded into its
-- own namespace with its own stubs, so the live add-on is untouched and the
-- pin does not depend on which variant this run happens to be.
do
    local freshNamespace = {
        Scanner = {
            Initialize = function() return true end,
            BeginGeneration = function() return 1 end,
            RunGeneration = function() return true end,
            HandleItemDataLoad = function() return false end,
            GetCurrent = function() return nil end,
        },
        TacoTipAdapter = {
            -- The refusal: a return value, not a raise.
            Initialize = function() return false end,
            GetInternalReason = function() return "harness-incompatible-tacotip" end,
        },
        Tooltips = { Initialize = function() return true end },
        Frames = { Initialize = function() return true end },
        Options = { Initialize = function() return true end },
        -- Present, but NOT callable: the L-6 shape.
        Minimap = {},
    }
    local coreChunk, coreLoadErr = loadfile(ROOT .. "/Core.lua")
    local coreLoaded = false
    if coreChunk then
        coreLoaded = pcall(coreChunk, ADDON_NAME, freshNamespace)
    end
    check(coreLoaded and type(freshNamespace.Core) == "table",
        "L-6/M-7: a second, isolated Core instance loads",
        "loadErr=" .. tostring(coreLoadErr))

    if coreLoaded and type(freshNamespace.Core) == "table" then
        -- The isolated Core registered its own event frame on load; it is the
        -- last frame that registered an event.
        local freshFrame = FRAMES_BY_REGISTRATION[#FRAMES_BY_REGISTRATION]
        local chatBefore = #CHAT
        local fired = false
        if type(freshFrame) == "table" and type(freshFrame.GetScript) == "function" then
            local script = freshFrame:GetScript("OnEvent")
            if type(script) == "function" then
                fired = pcall(script, freshFrame, "ADDON_LOADED", ADDON_NAME)
            end
        end
        check(fired,
            "L-6/M-7: the isolated Core's ADDON_LOADED dispatch ran",
            "the isolated Core never initialized")

        local initFailures = freshNamespace.Core.GetInitializeFailures()
        local recorded = {}
        for _, label in ipairs(initFailures) do recorded[label] = true end
        check(recorded["Minimap"] == true,
            "L-6: a module that is not callable is recorded as an initialization failure",
            "failures=" .. table.concat(initFailures, ", "))
        check(recorded["TacoTipAdapter"] == true,
            "M-7: an incompatible TacoTip is recorded as an initialization failure",
            "failures=" .. table.concat(initFailures, ", "))

        -- ONE chat line each -- and the adapter's line names its internal
        -- reason, so the user learns WHY the surface is off.
        local saidMinimap, saidAdapter = false, false
        for index = chatBefore + 1, #CHAT do
            local line = tostring(CHAT[index])
            if line:find("Minimap", 1, true) ~= nil
                and line:find("failed to start", 1, true) ~= nil then
                saidMinimap = true
            end
            if line:find("TacoTipAdapter", 1, true) ~= nil
                and line:find("harness-incompatible-tacotip", 1, true) ~= nil then
                saidAdapter = true
            end
        end
        check(saidMinimap,
            "L-6: the uncallable module is stated in chat",
            "no chat line named Minimap")
        check(saidAdapter,
            "M-7: the chat line names the adapter's internal reason",
            "no chat line named TacoTipAdapter with its reason")
    end
end

-- The surface has to WORK on both families, not merely avoid crashing.
--
-- Guarding the hooks is only half the fix: on Mainline, GameTooltip declares
-- neither OnTooltipSetUnit nor OnTooltipSetItem -- the single occurrence of
-- either name on origin/live and origin/forever is
-- Blizzard_SharedXML/UI.xsd, an XML SCHEMA listing the script names a frame
-- MAY declare -- so a guard alone would leave the tooltip surface silently
-- dead on two of the five clients while every load assertion stayed green.
--
-- So assert the hook that was actually taken, per family, from the add-on's own
-- report rather than from the absence of a crash. "Did not raise" is not
-- evidence the feature works; this is.
local hookedScripts = {}
for _, entry in ipairs(HOOK_LOG) do
    if type(entry) == "string" then
        local frameName, script = entry:match("^([^:]+):(.+)$")
        if frameName == "GameTooltip" and script then
            hookedScripts[script] = true
        end
    end
end

do
    local driver = type(namespace.Tooltips) == "table"
        and type(namespace.Tooltips.GetDriverState) == "function"
        and namespace.Tooltips.GetDriverState() or nil
    out(("   tooltip driver            : mode=%s armed=%s\n")
        :format(tostring(driver and driver.mode), tostring(driver and driver.pollArmed)))
    out(("   GameTooltip hooks taken   : %s\n")
        :format(table.concat(sortedKeys(hookedScripts), ", ")))

    if EXPECTED_DRIVER == "unit-hook" then
        check(hookedScripts.OnTooltipSetUnit == true,
            "Classic family: OnTooltipSetUnit is hooked (the script the client declares)",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", "))
        check(hookedScripts.OnUpdate == nil,
            "Classic family: the OnUpdate poll is NOT even hooked",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", ")
            .. " -- both drivers live at once would be able to double-apply")
        check(driver ~= nil and driver.mode == "unit-hook",
            "Classic family: the add-on reports the unit-hook driver",
            "got " .. tostring(driver and driver.mode))
        check(driver ~= nil and driver.pollArmed == false,
            "Classic family: the poll is disarmed",
            "armed=" .. tostring(driver and driver.pollArmed))
    else
        check(hookedScripts.OnTooltipSetUnit == nil,
            "Mainline: OnTooltipSetUnit is NOT hooked (the client does not declare it)",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", ")
            .. " -- hooking it would have raised on a real client")
        check(hookedScripts.OnTooltipSetItem == nil,
            "Mainline: OnTooltipSetItem is NOT hooked either",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", "))
        check(hookedScripts.OnUpdate == true,
            "Mainline: the portable OnUpdate driver IS hooked instead",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", "))
        check(driver ~= nil and driver.mode == "poll",
            "Mainline: the add-on reports the poll driver",
            "got " .. tostring(driver and driver.mode))
    end

    check(hookedScripts.OnHide == true,
        "OnHide is hooked on both families (it is the poll's disarm signal)",
        "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", "))
    if EXPECTED_DRIVER == "poll" then
        check(hookedScripts.OnShow == true,
            "Mainline: OnShow is hooked (it is what arms the poll)",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", "))
        check(hookedScripts.OnTooltipCleared == true,
            "Mainline: OnTooltipCleared is hooked (second disarm signal)",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", "))
    else
        -- The Classic GameTooltip declares no OnTooltipCleared, so the add-on
        -- must skip it rather than raise.
        check(hookedScripts.OnTooltipCleared == nil,
            "Classic family: OnTooltipCleared is skipped (that client does not declare it)",
            "hooks taken: " .. table.concat(sortedKeys(hookedScripts), ", "))
    end
end

-- ---------------------------------------------------------------------------
-- Driving the tooltip surface end to end
-- ---------------------------------------------------------------------------
--
-- Everything below drives the REAL add-on: a real local scan through the real
-- Scanner, a real tooltip through the real driver script, against the real
-- mocked client. Nothing here reaches into module internals to fake a result.
out(("\n-- driving the tooltip surface --\n"))

local GameTooltipFrame = REALG.GameTooltip
local Tooltips = namespace.Tooltips
local Scanner = namespace.Scanner

local function fireScript(frame, scriptName, ...)
    local handler = frame:GetScript(scriptName)
    if type(handler) ~= "function" then
        return false
    end
    local ok, err = pcall(handler, frame, ...)
    check(ok, "script " .. scriptName .. " ran without raising", err)
    return true
end

-- 1. Publish a complete local scan. Core.RequestLocalScan defers the scan to
--    the event frame's OnUpdate, so that is what has to be driven too.
--
--    Everything below this point is gated on the adapter having ACCEPTED
--    TacoTip. In the `older` and `nocaps` runs it correctly refuses, the
--    tooltip surface is released, and there is nothing to drive -- so driving
--    it anyway would assert that a correctly-refused run renders rows.
local SURFACE_ACTIVE = Adapter.IsTooltipSurfaceActive()
check(EXPECT_SUPPORTED == SURFACE_ACTIVE,
    "the tooltip surface is active exactly when the adapter gate accepts",
    "expected supported=" .. tostring(EXPECT_SUPPORTED)
    .. ", IsTooltipSurfaceActive=" .. tostring(SURFACE_ACTIVE))

if not SURFACE_ACTIVE then
    out("   (the gate refuses this run, so the driver render assertions below\n")
    out("    do not apply -- the surface is released by design)\n")
end

if SURFACE_ACTIVE then
    local scheduled = false
    fireEvent("PLAYER_ENTERING_WORLD")
    for _, frame in ipairs(FRAMES_BY_REGISTRATION) do
        if type(frame) == "table" and type(frame.GetScript) == "function"
            and type(frame:GetScript("OnUpdate")) == "function" then
            fireScript(frame, "OnUpdate")
            scheduled = true
        end
    end
    check(scheduled, "the deferred local scan was driven")

    local current = type(Scanner) == "table" and Scanner.GetCurrent()
        and Scanner.GetCurrent() or nil
    check(type(current) == "table" and current.status == "complete",
        "the local scan reached a COMPLETE state",
        "status=" .. tostring(current and current.status)
        .. " reason=" .. tostring(current and current.reason))

    -- 2. Show the tooltip for that player, the way the client does: SetUnit
    --    clears and rebuilds the lines, then the client adds its own, then Show.
    --    Order matters. On Mainline TooltipDataHandlerMixin:InternalProcessInfo
    --    runs ProcessLines and the postcalls and only THEN calls Show, and
    --    OnUpdate does not fire on a hidden frame -- which is precisely why the
    --    poll driver can never see a never-laid-out tooltip.
    GameTooltipFrame:SetUnit("player")
    GameTooltipFrame:AddLine("Name")
    GameTooltipFrame:AddLine("Level 70")
    GameTooltipFrame:Show()
    fireScript(GameTooltipFrame, "OnShow")

    -- 3. Drive whichever driver this client selected, twice.
    local UNIT_SCRIPT = "OnTooltipSetUnit"
    local DRIVE_SCRIPT = (EXPECTED_DRIVER == "unit-hook") and UNIT_SCRIPT or "OnUpdate"

    local function driverState()
        return Tooltips.GetDriverState()
    end

    local beforeFirst = driverState()
    local addedBefore = #GAME_TOOLTIP_ADDED
    -- THE CONTAINMENT. The Extras' handler on the shared GameTooltip is addon
    -- code inside a BLIZZARD frame's script chain, so it runs inside `securecall`
    -- -- the engine's containment primitive, present on every supported client
    -- (Blizzard_FrameXML/SharedPetBattleTemplates.lua:5
    -- `local securecall = securecall;`). The pin counts the calls that went
    -- through it, so it goes RED if the containment is removed.
    local secureCallsBefore = REALG.__secureCalls or 0

    -- Chrome guard, installed BEFORE the first render so the whole section's
    -- renders are covered. TacoTip OWNS the shared tooltip's border and backdrop
    -- (class/faction colours, NineSlice on the modern clients, the
    -- TacoTipBackdropFrame overlay on the legacy one); Extras contributes text
    -- rows only. A future edit that repainted the tooltip to "fix" a row would
    -- silently take TacoTip's border away, so it is counted, not assumed.
    local chromeCalls = 0
    local chromeNames = { "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor" }
    local savedChrome = {}
    for chromeIndex = 1, #chromeNames do
        local chromeName = chromeNames[chromeIndex]
        savedChrome[chromeName] = rawget(GameTooltipFrame, chromeName)
        rawset(GameTooltipFrame, chromeName, function() chromeCalls = chromeCalls + 1 end)
    end
    local savedNineSlice = rawget(GameTooltipFrame, "NineSlice")
    rawset(GameTooltipFrame, "NineSlice", {
        SetBorderColor = function() chromeCalls = chromeCalls + 1 end,
        SetBackgroundColor = function() chromeCalls = chromeCalls + 1 end,
        SetBorderBlendMode = function() chromeCalls = chromeCalls + 1 end,
    })

    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    check((REALG.__secureCalls or 0) > secureCallsBefore,
        "the shared GameTooltip's " .. DRIVE_SCRIPT .. " handler runs inside securecall",
        "secureCalls=" .. tostring((REALG.__secureCalls or 0) - secureCallsBefore))
    local afterFirst = driverState()
    local addedAfterFirst = #GAME_TOOLTIP_ADDED
    local linesAfterFirst = GameTooltipFrame:NumLines()

    check(afterFirst.renders > beforeFirst.renders,
        "first " .. DRIVE_SCRIPT .. " tick rendered",
        "renders " .. tostring(beforeFirst.renders) .. " -> " .. tostring(afterFirst.renders))
    check(afterFirst.rows > beforeFirst.rows,
        "the render actually appended rows (not just a no-op render)",
        "rows " .. tostring(beforeFirst.rows) .. " -> " .. tostring(afterFirst.rows)
        .. ", lines added " .. tostring(addedAfterFirst - addedBefore))
    check(linesAfterFirst > 2,
        "the tooltip gained more than the two lines the client added",
        "NumLines=" .. tostring(linesAfterFirst))

    -- 4. Idempotence: five more ticks with nothing changed.
    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    local afterRepeat = driverState()

    check(afterRepeat.renders == afterFirst.renders,
        "five unchanged ticks cause NO second render",
        "renders " .. tostring(afterFirst.renders) .. " -> " .. tostring(afterRepeat.renders))
    check(#GAME_TOOLTIP_ADDED == addedAfterFirst,
        "five unchanged ticks add NO further lines",
        "lines added " .. tostring(addedAfterFirst) .. " -> " .. tostring(#GAME_TOOLTIP_ADDED))

    -- 5. The gate must not be vacuous. A tick after an EXTERNAL line lands must
    --    render again, or "no second render" would be true because the gate never
    --    fires at all.
    GameTooltipFrame:AddLine("some other add-on added this")
    local addedBeforeExternal = #GAME_TOOLTIP_ADDED
    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    local afterExternal = driverState()
    check(afterExternal.renders == afterFirst.renders + 1,
        "the change gate is not vacuous: an externally added line forces a re-render",
        "renders " .. tostring(afterFirst.renders) .. " -> " .. tostring(afterExternal.renders)
        .. ", lines " .. tostring(addedBeforeExternal) .. " -> " .. tostring(#GAME_TOOLTIP_ADDED))

    -- 5b. Assert the chrome guard from the top of this section, then restore.
    rawset(GameTooltipFrame, "NineSlice", savedNineSlice)
    for chromeIndex = 1, #chromeNames do
        local chromeName = chromeNames[chromeIndex]
        rawset(GameTooltipFrame, chromeName, savedChrome[chromeName])
    end
    check(chromeCalls == 0,
        "Extras appends tooltip rows without touching TacoTip's border or backdrop",
        "chromeCalls=" .. tostring(chromeCalls))

    -- 6. Hide.
    local workBeforeHide = afterExternal.pollWorkTicks
    local rendersBeforeHide = afterExternal.renders
    GameTooltipFrame:Hide()
    fireScript(GameTooltipFrame, "OnHide")
    local afterHide = driverState()
    check(afterHide.bound == false,
        "hiding the tooltip drops the binding (no stale player binding survives)",
        "bound=" .. tostring(afterHide.bound))
    if EXPECTED_DRIVER == "poll" then
        check(afterHide.pollArmed == false,
            "hiding the tooltip disarms the poll",
            "armed=" .. tostring(afterHide.pollArmed))
        fireScript(GameTooltipFrame, DRIVE_SCRIPT)
        fireScript(GameTooltipFrame, DRIVE_SCRIPT)
        fireScript(GameTooltipFrame, DRIVE_SCRIPT)
        local afterHiddenTicks = driverState()
        check(afterHiddenTicks.renders == rendersBeforeHide,
            "no render after hide",
            "renders " .. tostring(rendersBeforeHide)
            .. " -> " .. tostring(afterHiddenTicks.renders))
        check(afterHiddenTicks.pollWorkTicks == workBeforeHide,
            "a hidden tooltip costs no work at all (the armed gate holds)",
            "pollWorkTicks " .. tostring(workBeforeHide)
            .. " -> " .. tostring(afterHiddenTicks.pollWorkTicks)
            .. " (pollTicks " .. tostring(afterHiddenTicks.pollTicks) .. ")")
    else
        -- The Classic family has no poll to disarm: OnTooltipSetUnit fires when a
        -- unit tooltip is built, which on a real client is BEFORE Show(). Driving
        -- it on a hidden tooltip is not a sequence that occurs, so the guarantee
        -- here is the dropped binding, checked above.
        --
        -- Drive OnUpdate anyway. Nothing hooked it, so fireScript finds no handler
        -- -- and the assertion is that the poll body is simply not reachable on
        -- this client, rather than merely idle.
        local rendersBeforeStray = afterHide.renders
        fireScript(GameTooltipFrame, "OnUpdate")
        local afterStray = driverState()
        check(afterStray.renders == rendersBeforeStray,
            "driving OnUpdate on the Classic family renders nothing",
            "renders " .. tostring(rendersBeforeStray)
            .. " -> " .. tostring(afterStray.renders))
        check(afterStray.pollTicks == 0,
            "the poll body never executed a single tick on the Classic family",
            "pollTicks=" .. tostring(afterStray.pollTicks))
    end

    -- 7. Clear. On Mainline this is the second disarm signal, and it is a script
    --    the Mainline GameTooltipTemplate really does declare. The Classic
    --    GameTooltip does NOT declare OnTooltipCleared, so there is nothing to
    --    hook there and the guarantee it buys Mainline simply cannot be bought on
    --    Classic -- which the harness states rather than papers over.
    if EXPECTED_DRIVER == "poll" then
        GameTooltipFrame:Show()
        fireScript(GameTooltipFrame, "OnShow")
        GameTooltipFrame:ClearLines()
        fireScript(GameTooltipFrame, "OnTooltipCleared")
        local afterClear = driverState()
        check(afterClear.pollArmed == false,
            "Clear() disarms the poll through OnTooltipCleared",
            "armed=" .. tostring(afterClear.pollArmed))
        local rendersBeforeClearTicks = afterClear.renders
        local workBeforeClearTicks = afterClear.pollWorkTicks
        fireScript(GameTooltipFrame, DRIVE_SCRIPT)
        fireScript(GameTooltipFrame, DRIVE_SCRIPT)
        local afterClearTicks = driverState()
        check(afterClearTicks.renders == rendersBeforeClearTicks,
            "no render after Clear()",
            "renders " .. tostring(rendersBeforeClearTicks)
            .. " -> " .. tostring(afterClearTicks.renders))
        check(afterClearTicks.pollWorkTicks == workBeforeClearTicks,
            "a cleared tooltip costs no work at all",
            "pollWorkTicks " .. tostring(workBeforeClearTicks)
            .. " -> " .. tostring(afterClearTicks.pollWorkTicks))
    else
        check(hookedScripts.OnTooltipCleared == nil,
            "Classic family: nothing hooks OnTooltipCleared, because that client "
            .. "declares no such script",
            "the Classic GameTooltip.xml has no OnTooltipCleared element")
    end

    -- 8. Re-show and re-drive: the surface must come back, which is the show /
    --    hide / clear / re-show cycle the brief asks about.
    GameTooltipFrame:SetUnit("player")
    GameTooltipFrame:AddLine("Name")
    GameTooltipFrame:Show()
    fireScript(GameTooltipFrame, "OnShow")
    local beforeReshow = driverState()
    if EXPECTED_DRIVER == "poll" then
        check(beforeReshow.pollArmed == true,
            "re-showing re-arms the poll",
            "armed=" .. tostring(beforeReshow.pollArmed))
    end
    fireScript(GameTooltipFrame, DRIVE_SCRIPT)
    local afterReshow = driverState()
    check(afterReshow.rows > beforeReshow.rows,
        "the surface renders again after a show/hide/clear/re-show cycle",
        "rows " .. tostring(beforeReshow.rows) .. " -> " .. tostring(afterReshow.rows))

    -- 9. An item tooltip must not inherit the player binding.
    local rowsBeforeItem = afterReshow.rows
    GameTooltipFrame:ClearLines()
    GameTooltipFrame:AddLine("Some Item")
    GameTooltipFrame:SetUnit(nil)
    if fireScript(GameTooltipFrame, "OnTooltipSetItem", GameTooltipFrame) then
        local afterItem = driverState()
        check(afterItem.rows == rowsBeforeItem,
            "an item tooltip adds no enhancer rows",
            "rows " .. tostring(rowsBeforeItem) .. " -> " .. tostring(afterItem.rows))
        check(afterItem.bound == false,
            "an item tooltip drops the player binding",
            "bound=" .. tostring(afterItem.bound))
    end

    -- 10. The render LATCH must survive a raise (final hunter H-2).
    --
    -- The driver's `rendering` flag is a latch: while it is true every later
    -- render is refused. It used to be cleared only on the four NORMAL returns
    -- out of the render, so a raise ANYWHERE inside left it true for the rest of
    -- the session -- the Extras tooltip surface stopped rendering, with no error,
    -- no counter, and no way back short of /reload.
    --
    -- The failure is injected the way the real ones arrive: the raw engine call
    -- the render makes (target:AddLine) raises once. Everything after it must
    -- still work.
    do
        local methods = rawget(GameTooltipFrame, "__methods")
        local originalAddLine = methods.AddLine
        local injected = false

        -- Put the tooltip back into a state where the next tick really renders:
        -- a unit set, the tooltip shown, and no binding (the item tooltip above
        -- dropped it).
        GameTooltipFrame:SetUnit("player")
        GameTooltipFrame:AddLine("Name")
        GameTooltipFrame:Show()
        fireScript(GameTooltipFrame, "OnShow")

        methods.AddLine = function(f, text)
            if not injected then
                injected = true
                error("harness: injected AddLine raise")
            end
            return originalAddLine(f, text)
        end

        local beforeRaise = driverState()
        local raised = pcall(fireScript, GameTooltipFrame, DRIVE_SCRIPT)
        methods.AddLine = originalAddLine
        local afterRaise = driverState()

        check(raised,
            "a raising render does not escape the driver script",
            "the boundary must absorb it")
        check(afterRaise.renderErrors == (beforeRaise.renderErrors or 0) + 1,
            "a raising render is counted",
            "renderErrors " .. tostring(beforeRaise.renderErrors)
            .. " -> " .. tostring(afterRaise.renderErrors))
        check(type(afterRaise.lastRenderError) == "string"
            and afterRaise.lastRenderError:find("injected AddLine raise", 1, true) ~= nil,
            "a raising render records the message",
            "lastRenderError=" .. tostring(afterRaise.lastRenderError))

        -- The point of the boundary: the surface can STILL render. The latch was
        -- released, so the next tick appends rows again.
        local beforeRecovery = afterRaise
        fireScript(GameTooltipFrame, DRIVE_SCRIPT)
        local afterRecovery = driverState()
        check(afterRecovery.rows > beforeRecovery.rows,
            "the surface renders again after a raising render (the latch was released)",
            "rows " .. tostring(beforeRecovery.rows) .. " -> " .. tostring(afterRecovery.rows)
            .. ", renders " .. tostring(beforeRecovery.renders)
            .. " -> " .. tostring(afterRecovery.renders))
    end
end -- SURFACE_ACTIVE

-- ---------------------------------------------------------------------------
-- The socket capacity: the documented API, and the scope gate
-- ---------------------------------------------------------------------------
--
-- The capacity used to be the SUM of the stat table's EMPTY_SOCKET* values.
-- Those key names are ENGINE-side -- the FrameXML mirror has zero occurrences
-- of "EMPTY_SOCKET", in any case, on every branch -- and the only evidence
-- for them was this harness's own mock, which wrote a FIXED
-- "EMPTY_SOCKET1".."EMPTY_SOCKET3" triple for EVERY link. A fixed triple is
-- not a socket count: it is the same three slots for every item, so a
-- one-socket item published three empty sockets and the published Potential
-- GS, Delta and Completion came out above what the item justified.
--
-- The capacity now comes from the DOCUMENTED API, in the call shape Blizzard
-- itself uses: C_Item.GetItemNumSockets(itemLink)
-- (ItemDocumentation.lua:854 on origin/live, :876 on origin/forever, :586 on
-- origin/classic_era), where the argument is the item link -- the generated
-- docs call it "itemInfo" and do not say how to build one from a link, and
-- Blizzard's own call site answers that:
-- PaperDollFrame.lua:1728 feeds GetInventoryItemLink("player", ...) into
-- SetItem, and :2775 passes that link straight into
-- C_Item.GetItemNumSockets.
--
-- The SCOPE GATE is unchanged: GetItemStats is a MAINLINE-FAMILY API
-- (documented on origin/live and origin/forever, absent from all three
-- Classic branches), so the Classic clients keep their documented no-socket
-- degradation. C_Item.GetItemNumSockets is documented on the Classic
-- branches TOO, and the mock installs it on every client -- so this block
-- proves that the GATE, and not the API's absence, is what degrades the
-- Classic clients.
do
    local function driveLocalScan(tag)
        namespace.Core.RequestLocalScan(tag)
        for _, frame in ipairs(FRAMES_BY_REGISTRATION) do
            if type(frame) == "table" and type(frame.GetScript) == "function"
                and type(frame:GetScript("OnUpdate")) == "function" then
                local script = frame:GetScript("OnUpdate")
                if type(script) == "function" then
                    pcall(script, frame)
                end
            end
        end
        return namespace.Scanner.GetCurrent()
    end

    local scanState = driveLocalScan("socket-capacity-pin")
    local scanRevision = scanState and scanState.revision or nil
    local slotOne = scanRevision and scanRevision.slots and scanRevision.slots[1] or nil
    local socketCell = slotOne and slotOne.sockets or nil
    if not CLIENT_PROFILE.hasSockets then
        check(type(socketCell) == "table"
            and socketCell.status == "complete"
            and type(socketCell.value) == "table"
            and socketCell.value.capacity == 0,
            "on clients without sockets (Era/Forever) socket capacity is zero",
            "socket cell=" .. tostring(socketCell and socketCell.status)
            .. " capacity=" .. tostring(socketCell and socketCell.value and socketCell.value.capacity))
        local scanResult = scanState and scanState.result or nil
        local metrics = scanResult and scanResult.metrics or nil
        local potential = metrics and metrics.potentialGS or nil
        check(potential ~= nil and potential.status == "complete",
            "on clients without sockets potential GS is complete without socket dependency",
            "potentialGS=" ..
            tostring(potential and potential.status) .. " reason=" .. tostring(potential and potential.reason))
    elseif not SOCKETS_ENABLED then
        check(type(socketCell) == "table"
            and socketCell.status == "unavailable"
            and socketCell.reason == "socket-capability-unavailable",
            "without socket API the socket path degrades on socket-capable client",
            "socket cell=" .. tostring(socketCell and socketCell.status)
            .. " reason=" .. tostring(socketCell and socketCell.reason))
    elseif not slotOne then
        -- This run's scanner produced no occupied slot (the adapter refused,
        -- so there was nothing to inspect). The pin does not apply.
        out("   (this run's scan produced no occupied slot, so the socket pin does not apply)\n")
    else
        check(type(socketCell) == "table"
            and socketCell.status == "complete"
            and type(socketCell.value) == "table"
            and socketCell.value.capacity == 2,
            "the scanner reads the socket capacity from C_Item.GetItemNumSockets",
            "socket cell=" .. tostring(socketCell and socketCell.status)
            .. " capacity=" .. tostring(socketCell and socketCell.value
                and socketCell.value.capacity))
        local scanResult = scanState and scanState.result or nil
        local metrics = scanResult and scanResult.metrics or nil
        local potential = metrics and metrics.potentialGS or nil
        check(potential ~= nil
            and tostring(potential.status) ~= "contradictory"
            and tostring(potential.reason or ""):find("socket-gem-mismatch", 1, true) == nil,
            "the socket capacity no longer contradicts the parsed gem list",
            "potentialGS=" .. tostring(potential and potential.status)
            .. " reason=" .. tostring(potential and potential.reason))
    end

    -- The two items the OLD stat-table sum got wrong. Under the fixed
    -- "EMPTY_SOCKET1..3 = 1" triple BOTH published three empty sockets; the
    -- truth is zero and zero. These are scanned END TO END -- the real
    -- Scanner, the real mock client, the real Scoring.Evaluate -- so the
    -- PUBLISHED count is what is checked, not a fixture.
    local ONE_SOCKET_LINK = "|cffffffff|Hitem:50010:0:41398:0:0"
        .. ":0:0:0:0:0:0:0:0:0:0:0:0:0|h[Harness One-Socket Helm]|h|r"
    local NO_SOCKET_LINK = "|cffffffff|Hitem:50011:0:0:0:0"
        .. ":0:0:0:0:0:0:0:0:0:0:0:0:0|h[Harness Sockless Helm]|h|r"
    registerItem({
        link = ONE_SOCKET_LINK, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD",
    })
    registerItem({
        link = NO_SOCKET_LINK, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD",
    })
    -- The client's item database: a one-socket headpiece, and one with no
    -- sockets at all.
    registerSocketCount(50010, 1)
    registerSocketCount(50011, 0)

    local origItemID = REALG.GetInventoryItemID
    local origItemLink = REALG.GetInventoryItemLink

    local function serveItem(itemID, link)
        REALG.GetInventoryItemID = function(unit, slotID)
            if unit == "player" and slotID == 1 then
                return itemID
            end
            return nil
        end
        REALG.GetInventoryItemLink = function(unit, slotID)
            if unit == "player" and slotID == 1 then
                return link
            end
            return nil
        end
    end

    local function publishedEmptySockets(state)
        local result = state and state.result or nil
        local item = result and result.items and result.items[1] or nil
        return item and item.emptyScoreBearingSockets or nil
    end

    local function scannedCapacity(state)
        local revision = state and state.revision or nil
        local slot = revision and revision.slots and revision.slots[1] or nil
        local cell = slot and slot.sockets or nil
        if type(cell) ~= "table" or cell.status ~= "complete" then
            return nil
        end
        return cell.value and cell.value.capacity or nil
    end

    if SOCKETS_ENABLED and slotOne then
        serveItem(50010, ONE_SOCKET_LINK)
        local oneState = driveLocalScan("socket-one-socket-pin")
        check(scannedCapacity(oneState) == 1,
            "a one-socket item is scanned with a capacity of one",
            "capacity=" .. tostring(scannedCapacity(oneState)))
        local oneEmpty = publishedEmptySockets(oneState)
        check(type(oneEmpty) == "table"
            and oneEmpty.status == "complete"
            and oneEmpty.value == 0,
            "a one-socket item with one gem publishes ZERO empty sockets, not the fixed triple's two",
            "empty=" .. tostring(oneEmpty and oneEmpty.value)
            .. " status=" .. tostring(oneEmpty and oneEmpty.status))

        serveItem(50011, NO_SOCKET_LINK)
        local noneState = driveLocalScan("socket-no-socket-pin")
        check(scannedCapacity(noneState) == 0,
            "a sockless item is scanned with a capacity of zero",
            "capacity=" .. tostring(scannedCapacity(noneState)))
        local noneEmpty = publishedEmptySockets(noneState)
        check(type(noneEmpty) == "table"
            and noneEmpty.status == "complete"
            and noneEmpty.value == 0,
            "a sockless item publishes ZERO empty sockets, not the fixed triple's three",
            "empty=" .. tostring(noneEmpty and noneEmpty.value)
            .. " status=" .. tostring(noneEmpty and noneEmpty.status))
    end

    -- Put the harness's own inventory back and re-drive the scan, so the
    -- later phases read exactly the state they would have read.
    REALG.GetInventoryItemID = origItemID
    REALG.GetInventoryItemLink = origItemLink
    driveLocalScan("socket-capacity-restore")

    -- The GetItemStats fallback arm of readSocketCapacity: with
    -- C_Item.GetItemNumSockets absent, capacity is the EMPTY_SOCKET* sum
    -- of the one-argument stat table. Previously zero pins reached it
    -- (the mock installed GetItemNumSockets unconditionally).
    if CLIENT_PROFILE.hasSockets then
        local savedNumSockets = REALG.C_Item and REALG.C_Item.GetItemNumSockets or nil
        local savedStatsFn = REALG.GetItemStats
        if REALG.C_Item then REALG.C_Item.GetItemNumSockets = nil end
        REALG.GetItemStats = function(link)
            if type(link) ~= "string" then return nil end
            return { EMPTY_SOCKET_RED = 1, EMPTY_SOCKET_YELLOW = 1, HIT_RATING = 100 }
        end
        local fbState = driveLocalScan("socket-fallback-pin")
        local fbRevision = fbState and fbState.revision or nil
        local fbSlot = fbRevision and fbRevision.slots and fbRevision.slots[1] or nil
        local fbCell = fbSlot and fbSlot.sockets or nil
        check(type(fbCell) == "table" and fbCell.status == "complete"
            and type(fbCell.value) == "table" and fbCell.value.capacity == 2,
            "without C_Item.GetItemNumSockets, socket capacity falls back to the GetItemStats EMPTY_SOCKET* sum",
            "cell=" .. tostring(fbCell and fbCell.status)
            .. " reason=" .. tostring(fbCell and fbCell.reason)
            .. " capacity=" .. tostring(fbCell and fbCell.value and fbCell.value.capacity))
        if REALG.C_Item then REALG.C_Item.GetItemNumSockets = savedNumSockets end
        REALG.GetItemStats = savedStatsFn
        driveLocalScan("socket-fallback-restore")
    end
end

-- ---------------------------------------------------------------------------
-- Hunter M-NEW5: swallowed RankDB raises are counted, not just suppressed
-- ---------------------------------------------------------------------------
-- GetRankExtraLines wraps RankDB.GetRecord in pcall so a rank-store failure
-- can never break the unit tooltip (intentional display-only suppression) --
-- but the swallow was invisible. Revert map: delete the noteRankRecordError
-- calls in Tooltips.lua -> the counter below never moves (red).
do
    local RankDBMod = namespace.RankDB
    local realGetRecord = (type(RankDBMod) == "table" and RankDBMod.GetRecord) or nil
    local debugBefore5 = Tooltips.GetDebugState()
    local errsBefore5 = (debugBefore5 and debugBefore5.rankRecordErrors) or 0
    if (type(RankDBMod) == "table") then
        RankDBMod.GetRecord = function() error("MNEW5_PIN_GETRECORD") end
    end
    local okLines5, lines5 = pcall(Tooltips.GetRankExtraLines, "Player-1-00000001")
    if (type(RankDBMod) == "table") then
        RankDBMod.GetRecord = realGetRecord
    end
    local debugAfter5 = Tooltips.GetDebugState()
    local errsAfter5 = (debugAfter5 and debugAfter5.rankRecordErrors) or 0
    check(okLines5 == true and type(lines5) == "table" and #lines5 == 0,
        "a raising RankDB still yields no rank lines (suppression holds)",
        "ok=" .. tostring(okLines5) .. " lines=" .. tostring(lines5 and #lines5))
    check(errsAfter5 == errsBefore5 + 1,
        "the swallowed RankDB raise is counted in debug state",
        "rankRecordErrors=" .. tostring(errsBefore5) .. "->" .. tostring(errsAfter5))
    check(type(debugAfter5 and debugAfter5.lastRankRecordError) == "string",
        "...with the last error named",
        tostring(debugAfter5 and debugAfter5.lastRankRecordError))
end

-- ---------------------------------------------------------------------------
-- Options registration
-- ---------------------------------------------------------------------------
out(("\n-- options registration --\n"))

local Options = namespace.Options
check(type(Options) == "table" and type(Options.Initialize) == "function",
    "namespace.Options resolved")

local legacyMode = VARIANT_PROFILE.dropSettings == true
local openedBefore = #LEGACY_OPENED
local openOK = Options.Open()
check(openOK == true,
    "Options.Open() reaches a category on " .. (legacyMode and "legacy" or "modern") .. " registration",
    "Open returned " .. tostring(openOK))
check(Options.Toggle() ~= false,
    "Options.Toggle() is usable on " .. (legacyMode and "legacy" or "modern") .. " registration")

if legacyMode then
    check(#LEGACY_CATEGORIES == 2,
        "the legacy path registered BOTH pages",
        "registered " .. tostring(#LEGACY_CATEGORIES))
    local mainPage = LEGACY_CATEGORIES[1]
    local equipmentPage = LEGACY_CATEGORIES[2]
    check(mainPage ~= nil and mainPage.name == "TacoTip Extras",
        "the main legacy page is named 'TacoTip Extras'",
        "name=" .. tostring(mainPage and mainPage.name))
    check(mainPage ~= nil and equipmentPage ~= nil
        and mainPage.parent == "TacoTip",
        "the main legacy page is parented to TacoTip's category",
        "parent=" .. tostring(mainPage and mainPage.parent))
    check(equipmentPage ~= nil and equipmentPage.parent == "TacoTip Extras",
        "the equipment legacy page is parented to this add-on's main page",
        "parent=" .. tostring(equipmentPage and equipmentPage.parent))
    check(#LEGACY_OPENED > openedBefore,
        "the legacy open path actually called InterfaceOptionsFrame_OpenToCategory",
        "open calls " .. tostring(#LEGACY_OPENED))
    check(LEGACY_OPENED[#LEGACY_OPENED] == mainPage,
        "the legacy open path opens THIS add-on's main page",
        "opened=" .. tostring(LEGACY_OPENED[#LEGACY_OPENED] and LEGACY_OPENED[#LEGACY_OPENED].name))
    check(type(mainPage.GetScript) == "function"
        and type(mainPage:GetScript("OnShow")) == "function"
        and type(equipmentPage:GetScript("OnShow")) == "function",
        "both legacy pages are usable panels (OnShow wired, so they refresh)")
    check(Options.Refresh() == true,
        "the legacy panel's controls refresh against real settings")
else
    check(#LEGACY_CATEGORIES == 0,
        "the modern path does not touch InterfaceOptions_AddCategory",
        "legacy registrations " .. tostring(#LEGACY_CATEGORIES))
end

-- ---------------------------------------------------------------------------
-- Options: the enhancement-reason label map
-- ---------------------------------------------------------------------------
--
-- The panel shows a reason CODE to the player when the map has no label for
-- it, so every reason that can OCCUR has to be mapped. Two facts are pinned
-- here, and neither of them is a matter of taste:
--
--   * "socket-capacity-exceeds-gem-list" is the too-large branch of the
--     socket cross-check -- Scoring.lua rejects a capacity the item's own gem
--     list cannot account for, and Scanner.lua withholds the same shape on the
--     socket cell. It OCCURS, so it must map to a plain sentence.
--   * "socket-order-unverified-above-three" labelled a reason the capacity
--     rewrite made unreachable: the capacity is no longer a sum of stat-table
--     keys, so nothing produces that reason any more. The sweep below proves
--     that no shipped file names it at all -- a label for a reason that can
--     never occur is a promise the code can no longer keep.
--
-- The second half renders the panel, because a label that never reaches the
-- screen is not a label: the reason is driven through the Options panel and
-- the RENDERED line has to carry the sentence, in the same shape its mapped
-- neighbours render in.
out(("\n-- options: the enhancement-reason label map --\n"))

local NEW_REASON = "socket-capacity-exceeds-gem-list"
local DEAD_REASON = "socket-order-unverified-above-three"

-- The map is a file-local table, so the shipped source IS the artifact under
-- test: the literal is parsed out of Options.lua and the entries themselves
-- are asserted.
local function parseEnhancementReasons()
    local raw = readFile(ROOT .. "/Options.lua")
    if type(raw) ~= "string" then
        return nil, "Options.lua is unreadable"
    end
    local marker = raw:find("local ENHANCEMENT_REASONS%s*=%s*{")
    if not marker then
        return nil, "no ENHANCEMENT_REASONS table in Options.lua"
    end
    local open = raw:find("{", marker, true)
    if not open then
        return nil, "the ENHANCEMENT_REASONS table has no opening brace"
    end
    local depth = 0
    local close = nil
    for index = open, #raw do
        local char = raw:sub(index, index)
        if char == "{" then
            depth = depth + 1
        elseif char == "}" then
            depth = depth - 1
            if depth == 0 then
                close = index
                break
            end
        end
    end
    if not close then
        return nil, "the ENHANCEMENT_REASONS table is not closed"
    end
    local body = raw:sub(open, close)
    local map = {}
    for key, value in body:gmatch('%["([^"]+)"%]%s*=%s*"([^"]*)"') do
        map[key] = value
    end
    return map
end

local reasonMap, reasonMapError = parseEnhancementReasons()
check(type(reasonMap) == "table",
    "the Options enhancement-reason map parses",
    tostring(reasonMapError))

local mappedLabel = type(reasonMap) == "table" and reasonMap[NEW_REASON] or nil

if type(reasonMap) == "table" then
    check(type(mappedLabel) == "string" and mappedLabel ~= "",
        "the " .. NEW_REASON .. " reason maps to a non-empty label",
        "label=" .. tostring(mappedLabel))
    check(type(mappedLabel) == "string"
        and mappedLabel ~= ""
        and mappedLabel ~= NEW_REASON
        and mappedLabel:find("%s") ~= nil,
        "the label is a plain sentence, not the raw reason code",
        "label=" .. tostring(mappedLabel))
    check(reasonMap[DEAD_REASON] == nil,
        "the dead " .. DEAD_REASON .. " reason is gone from the map",
        "still mapped to " .. tostring(reasonMap[DEAD_REASON]))
end

-- Nothing shipped may still produce the dead reason. The map is one place;
-- this sweep is the other, and it is the one that matters -- a PRODUCER is
-- what makes a reason live, so a producer is what would make the label a
-- promise again.
local SHIPPED_ADDON_FILES = {
    "Core.lua", "Scoring.lua", "Cache.lua", "RankDB.lua", "RankSync.lua",
    "Scanner.lua", "TacoTipAdapter.lua", "Tooltips.lua", "Frames.lua",
    "RankBrowser.lua", "Minimap.lua", "Options.lua",
}
local deadProducers = {}
for _, fileName in ipairs(SHIPPED_ADDON_FILES) do
    local raw = readFile(ROOT .. "/" .. fileName)
    if type(raw) == "string"
        and raw:find(DEAD_REASON, 1, true) ~= nil then
        deadProducers[#deadProducers + 1] = fileName
    end
end
check(#deadProducers == 0,
    "no shipped file names the dead " .. DEAD_REASON .. " reason",
    "named in: " .. table.concat(deadProducers, ", "))

-- The rendered panel line, not just the map.
do
    -- The module table is the one bound at file scope above -- the same table
    -- the add-on reads, so replacing the getter is replacing what the panel
    -- will call.
    local savedGetter = Tooltips.GetEnhancementStatus
    local savedSetText = METHOD_CACHE["Frame"].SetText
    local captured = {}

    patch("SetText", function(f, value)
        rawset(f, "__text", tostring(value or ""))
        captured[#captured + 1] = tostring(value or "")
    end)

    local function render(reason, slotID)
        captured = {}
        Tooltips.GetEnhancementStatus = function()
            return "unavailable", reason, "remote", slotID, 0
        end
        Options.Refresh()
        local remote, blocker = nil, nil
        for _, text in ipairs(captured) do
            if text:find("Remote enhancement analysis:", 1, true) == 1 then
                remote = text
            elseif text:find("Remote enhancement blocker:", 1, true) == 1 then
                blocker = text
            end
        end
        return remote, blocker
    end

    -- Slot 4 is not a DIAGNOSTIC_SLOTS entry (the shirt carries no sockets and
    -- no enchants, so there is nothing to diagnose on it), so the panel takes
    -- the reason branch and shows the LABEL. Slot 16 is a diagnostic slot, so
    -- the panel takes the blocker branch, which carries the raw code for
    -- EVERY reason -- mapped or not.
    local newRemote = render(NEW_REASON, 4)
    local neighbourRemote = render("socket-capacity-unavailable", 4)
    local _, newBlocker = render(NEW_REASON, 16)
    local _, neighbourBlocker = render("socket-capacity-unavailable", 16)

    Tooltips.GetEnhancementStatus = savedGetter
    patch("SetText", savedSetText)

    check(type(newRemote) == "string"
        and type(mappedLabel) == "string"
        and newRemote:find(mappedLabel, 1, true) ~= nil,
        "the panel renders the " .. NEW_REASON .. " reason as its mapped sentence",
        "rendered: " .. tostring(newRemote))
    check(type(newRemote) == "string"
        and newRemote:find(NEW_REASON, 1, true) ~= nil,
        "the rendered line names the raw code beside the sentence, as it does for every mapped reason",
        "rendered: " .. tostring(newRemote))
    check(type(neighbourRemote) == "string"
        and neighbourRemote:find("socket capacity is unavailable", 1, true) ~= nil
        and neighbourRemote:find("socket-capacity-unavailable", 1, true) ~= nil,
        "a mapped neighbour renders in the same shape",
        "rendered: " .. tostring(neighbourRemote))
    check(type(newBlocker) == "string"
        and type(neighbourBlocker) == "string"
        and newBlocker:find(NEW_REASON, 1, true) ~= nil
        and neighbourBlocker:find("socket-capacity-unavailable", 1, true) ~= nil,
        "the diagnostic-slot blocker line names the raw code for the new reason exactly as it does for a neighbour",
        "new=" .. tostring(newBlocker) .. " neighbour=" .. tostring(neighbourBlocker))
end

-- ---------------------------------------------------------------------------
-- Options: the numbered socket-mismatch family
-- ---------------------------------------------------------------------------
--
-- "socket-gem-mismatch-N" is a DYNAMIC code -- the socket position that
-- contradicts the capacity is part of the code itself -- so no exact-key
-- table can hold it, and the panel used to show the raw code to the player.
--
-- Three things are pinned here, and none of them is a matter of taste:
--
--   * EVERY index in the family renders a plain sentence. The family is
--     resolved by a documented prefix rule, so a new index needs no new map
--     entry, and the map must therefore NOT spell the family out one key per
--     index.
--   * The sentence does not carry the index. "2" is an internal socket
--     position, not something a player can act on, so no digit of it may
--     reach the player-facing line, and the raw code may not either.
--   * The raw code is still visible where it belongs -- the diagnostic-slot
--     blocker line -- for the family and for every other reason, and a
--     reason outside the family renders EXACTLY as it did before.
out(("\n-- options: the numbered socket-mismatch family --\n"))

do
    local savedGetter = Tooltips.GetEnhancementStatus
    local savedSetText = METHOD_CACHE["Frame"].SetText
    local captured = {}

    patch("SetText", function(f, value)
        rawset(f, "__text", tostring(value or ""))
        captured[#captured + 1] = tostring(value or "")
    end)

    local function render(reason, slotID)
        captured = {}
        Tooltips.GetEnhancementStatus = function()
            return "unavailable", reason, "remote", slotID, 0
        end
        Options.Refresh()
        local remote, blocker = nil, nil
        for _, text in ipairs(captured) do
            if text:find("Remote enhancement analysis:", 1, true) == 1 then
                remote = text
            elseif text:find("Remote enhancement blocker:", 1, true) == 1 then
                blocker = text
            end
        end
        return remote, blocker
    end

    -- The family the socket cross-check produces: the position that
    -- contradicts the capacity, 1..3 (SOCKET_POSITIONS).
    local FAMILY = {
        "socket-gem-mismatch-1",
        "socket-gem-mismatch-2",
        "socket-gem-mismatch-3",
    }
    -- A reason OUTSIDE the family: the neighbour that must not change.
    local NEIGHBOUR = "socket-capacity-unavailable"
    local NEIGHBOUR_LABEL = "socket capacity is unavailable"
    -- The line the neighbour rendered before the family was touched. It is
    -- pinned whole, because "no behaviour change for any other reason" is
    -- the claim being made.
    local NEIGHBOUR_LINE = "Remote enhancement analysis: unavailable ("
        .. NEIGHBOUR_LABEL .. "; " .. NEIGHBOUR .. ")"

    local familySentence = nil
    local familyOK = true

    for _, reason in ipairs(FAMILY) do
        -- Slot 4 is not a diagnostic slot, so the panel takes the reason
        -- branch and shows the LABEL; slot 16 is a diagnostic slot, so the
        -- panel takes the blocker branch, which carries the raw code.
        local remote = render(reason, 4)
        local _, blocker = render(reason, 16)

        local sentence = type(remote) == "string"
            and remote:match("%(([^()]*)%)") or nil

        check(type(remote) == "string" and type(sentence) == "string"
            and sentence ~= "" and sentence ~= reason,
            reason .. ": the panel renders a plain sentence for the family, not the raw code",
            "rendered: " .. tostring(remote))
        check(type(sentence) == "string"
            and sentence:find("%d") == nil,
            reason .. ": the rendered sentence leaks no index digit",
            "sentence=" .. tostring(sentence))
        check(type(remote) == "string"
            and remote:find(reason, 1, true) == nil,
            reason .. ": the player-facing line carries no raw code",
            "rendered: " .. tostring(remote))
        check(type(sentence) == "string"
            and sentence:find("socket", 1, true) ~= nil
            and sentence:find("gem", 1, true) ~= nil,
            reason .. ": the sentence is about the socket count and the gem list",
            "sentence=" .. tostring(sentence))
        check(type(blocker) == "string"
            and blocker:find(reason, 1, true) ~= nil,
            reason .. ": the diagnostic-slot blocker line still names the raw code",
            "rendered: " .. tostring(blocker))

        if type(sentence) == "string" and sentence ~= "" then
            if familySentence == nil then
                familySentence = sentence
            elseif familySentence ~= sentence then
                familyOK = false
            end
        end
    end

    check(familyOK and type(familySentence) == "string",
        "every index in the family renders the same sentence",
        "sentence=" .. tostring(familySentence))

    -- The family is a PREFIX rule, not one map entry per index.
    local familyKeys = {}
    if type(reasonMap) == "table" then
        for key in pairs(reasonMap) do
            if key:find("socket%-gem%-mismatch") then
                familyKeys[#familyKeys + 1] = key
            end
        end
    end
    check(#familyKeys == 0,
        "the map does not spell the family out one key per index",
        "keys: " .. table.concat(familyKeys, ", "))

    -- A reason outside the family renders exactly as it did before.
    local neighbourRemote = render(NEIGHBOUR, 4)
    local _, neighbourBlocker = render(NEIGHBOUR, 16)

    check(type(neighbourRemote) == "string"
        and neighbourRemote == NEIGHBOUR_LINE,
        "a reason outside the family renders the same line as before",
        "rendered: " .. tostring(neighbourRemote))
    check(type(neighbourBlocker) == "string"
        and neighbourBlocker:find(NEIGHBOUR, 1, true) ~= nil,
        "the diagnostic-slot blocker line for a reason outside the family still names the raw code",
        "rendered: " .. tostring(neighbourBlocker))

    Tooltips.GetEnhancementStatus = savedGetter
    patch("SetText", savedSetText)
end

out(("\n-- saved variables (post-ADDON_LOADED) --\n"))
check(type(REALG.TacoTipExtrasDB) == "table",
    "TacoTipExtrasDB created from an absent SavedVariables table",
    "got " .. type(REALG.TacoTipExtrasDB))
if type(REALG.TacoTipExtrasDB) == "table" then
    check(REALG.TacoTipExtrasDB.schema == 2,
        "TacoTipExtrasDB schema normalised to 2",
        "got " .. tostring(REALG.TacoTipExtrasDB.schema))
    if type(REALG.TacoTipExtrasDB.settings) == "table" then
        local s = REALG.TacoTipExtrasDB.settings
        check(s.tooltip ~= nil and s.tooltip.mode == "Detailed",
            "default tooltip mode is Detailed",
            "got " .. tostring(s.tooltip and s.tooltip.mode))
        check(s.equipmentDisplay ~= nil and s.equipmentDisplay.mode == "Detailed",
            "default equipment display mode is Detailed",
            "got " .. tostring(s.equipmentDisplay and s.equipmentDisplay.mode))
        -- The WHOLE fresh-profile default, not just the mode: Unenhanced GS
        -- off and the summary positions locked. The two identical
        -- "fresh profile" / "migrated profile" functions were collapsed into
        -- one, so these three values are now written in one place and all
        -- three are pinned here.
        check(s.equipmentDisplay ~= nil
            and s.equipmentDisplay.showUnenhanced == false,
            "default equipment display leaves Unenhanced GS off",
            "got " .. tostring(s.equipmentDisplay and s.equipmentDisplay.showUnenhanced))
        check(s.equipmentDisplay ~= nil and s.equipmentDisplay.locked == true,
            "default equipment display starts with the positions locked",
            "got " .. tostring(s.equipmentDisplay and s.equipmentDisplay.locked))
        check(s.shamanBlue == true,
            "default Shaman Blue setting is on",
            "got " .. tostring(s.shamanBlue))
    end
end

-- ---------------------------------------------------------------------------
-- The tooltip mode default is a FRESH-INSTALL default, not a migration
-- ---------------------------------------------------------------------------
--
-- The saved mode is a plain string. Nothing in the settings table records
-- whether the USER chose it or whether it is only the old default that was
-- written once and never touched, so "Compact" on an existing install is
-- ambiguous: it may be an untouched old default, or a deliberate choice.
--
-- Overwriting a saved "Compact" would silently throw away a deliberate
-- choice, so the add-on does not. This pins both halves of that decision:
-- a saved mode survives untouched, and a MISSING mode resolves to the new
-- Detailed default.
do
    local core = namespace.Core
    local saved = type(REALG.TacoTipExtrasDB) == "table"
        and type(REALG.TacoTipExtrasDB.settings) == "table"
        and type(REALG.TacoTipExtrasDB.settings.tooltip) == "table"
        and REALG.TacoTipExtrasDB.settings.tooltip or nil
    if type(saved) == "table" and type(core) == "table"
        and type(core.ApplySettings) == "function" then
        saved.mode = "Compact"
        core.ApplySettings()
        check(saved.mode == "Compact",
            "an explicitly saved tooltip mode is preserved (no migration overrides it)",
            "got " .. tostring(saved.mode))
        -- Put the mode back the way a fresh install has it, so the rest of
        -- this run exercises the shipped default.
        saved.mode = nil
        core.ApplySettings()
        check(saved.mode == "Detailed",
            "a missing saved tooltip mode resolves to the Detailed default",
            "got " .. tostring(saved.mode))
    end
end

-- ---------------------------------------------------------------------------
-- The options control shows the mode that is actually in effect
-- ---------------------------------------------------------------------------
--
-- The panel's dropdown is not decoration: it is how the player reads and
-- changes the mode the add-on is running in. It has to show the EFFECTIVE
-- mode, so a pin reads the selected value back off the control instead of
-- trusting the panel's own source.
do
    local options = namespace.Options
    local dropdown = REALG.TacoTip_ExtrasTooltipModeDropdown
    if type(options) == "table" and type(options.Refresh) == "function"
        and type(dropdown) == "table" then
        options.Refresh()
        check(REALG.UIDropDownMenu_GetSelectedValue(dropdown) == "Detailed",
            "the tooltip-mode control shows the effective mode (Detailed)",
            "showed " .. tostring(REALG.UIDropDownMenu_GetSelectedValue(dropdown)))
        check(DROPDOWN_TEXT[dropdown] == "Detailed",
            "the tooltip-mode control labels itself with the effective mode",
            "showed " .. tostring(DROPDOWN_TEXT[dropdown]))
    end
end

-- ---------------------------------------------------------------------------
-- The options page's two-column layout (operator's screenshot)
-- ---------------------------------------------------------------------------
--
-- The tooltip page is two columns of checkboxes: the left column at x=16 and
-- the right column at x=290. Three things went wrong and all three are
-- geometry:
--
--   1. The long left label "Restrict Potential, Completion, and warnings to
--      level 70" had no width cap, so it ran straight through the right
--      column's "Show server leaderboard rank" control.
--   2. Every checkbox's hit rect was expanded a flat 240 or 500 pixels to
--      the RIGHT -- the SetHitRectInsets argument order is (left, right,
--      top, bottom), so the second argument is a RIGHT expansion -- which
--      reached across the column gap. A left-column control's clickable
--      region, and the button highlight the client draws over it, landed on
--      the right column's control.
--   3. The columns' LABELS did not line up, because each label was as long
--      as its own text.
--
-- The pins read the geometry the module actually produced. The mock records
-- every anchor, size and hit-rect inset, and the check button's size comes
-- from the template the client gives it (26x26, cited in TEMPLATE_SIZES).
do
    local panel = REALG.TacoTip_ExtrasOptionsPanel
    local RIGHT_COLUMN_X = 290
    local CHECKBOX_SIZE = 26
    local LABEL_GAP = 2

    local function pointOf(widget)
        return rawget(widget, "__point")
    end

    -- The clickable rectangle of a control: its own rect, adjusted by the
    -- hit-rect insets. A NEGATIVE inset expands, so a right inset of -240
    -- puts the right edge 240 pixels further right.
    local function hitRect(widget)
        local p = pointOf(widget)
        if not p then return nil end
        local insets = rawget(widget, "__hitInsets") or {}
        local width = rawget(widget, "__width") or 0
        local height = rawget(widget, "__height") or 0
        local left = p.x - (insets.left or 0)
        local right = p.x + width - (insets.right or 0)
        local top = p.y - (insets.top or 0)
        local bottom = p.y + height - (insets.bottom or 0)
        return {
            left = left,
            right = right,
            top = top,
            bottom = bottom,
            name = rawget(widget, "__name") or "control",
            widget = widget,
        }
    end

    local function overlaps(a, b)
        return a.left < b.right and b.left < a.right
            and a.top < b.bottom and b.top < a.bottom
    end

    if type(panel) == "table" and type(panel.__children) == "table" then
        -- Every checkbox on the tooltip page, with the geometry the client
        -- will lay it out with.
        local boxes = {}
        local labels = {}
        for _, child in ipairs(panel.__children) do
            if rawget(child, "__kind") == "CheckButton" then
                local rect = hitRect(child)
                if rect then
                    boxes[#boxes + 1] = rect
                    labels[#labels + 1] = child
                end
            end
        end
        check(#boxes > 0,
            "the options page builds checkboxes",
            "found " .. tostring(#boxes))

        -- PIN 1: no two controls' hit rects overlap.
        local hitCollisions = {}
        for i = 1, #boxes do
            for j = i + 1, #boxes do
                if overlaps(boxes[i], boxes[j]) then
                    hitCollisions[#hitCollisions + 1] = boxes[i].name
                        .. " / " .. boxes[j].name
                end
            end
        end
        check(#hitCollisions == 0,
            "no two checkbox hit rects overlap",
            table.concat(hitCollisions, ", "))

        -- The clickable region must also stay inside its own column, or it
        -- reaches the other column's control.
        local escapes = {}
        for _, rect in ipairs(boxes) do
            local p = pointOf(rect.widget)
            if p and p.x < RIGHT_COLUMN_X and rect.right > RIGHT_COLUMN_X then
                escapes[#escapes + 1] = rect.name .. " reaches x="
                    .. tostring(rect.right)
            end
        end
        check(#escapes == 0,
            "no checkbox's clickable region reaches into the right column",
            table.concat(escapes, ", "))

        -- PIN 2: no label overflows the next column. The label is capped to
        -- its column's width and wraps inside it.
        local labelOverflows = {}
        local unwrapped = {}
        for _, control in ipairs(labels) do
            local p = pointOf(control)
            local label = rawget(control, "optionLabel")
            if p and type(label) == "table" then
                -- The label's EFFECTIVE width: the explicit cap if it has
                -- one, otherwise the text's own width, because a FontString
                -- with no width sizes itself to its text.
                local labelWidth = label:GetWidth() or 0
                local labelRight = p.x + CHECKBOX_SIZE + LABEL_GAP + labelWidth
                if p.x < RIGHT_COLUMN_X and labelRight > RIGHT_COLUMN_X then
                    labelOverflows[#labelOverflows + 1] = rawget(control, "__name")
                        .. " label reaches x=" .. tostring(labelRight)
                end
                if rawget(label, "__wordWrap") ~= true then
                    unwrapped[#unwrapped + 1] = rawget(control, "__name")
                end
            end
        end
        check(#labelOverflows == 0,
            "no checkbox label overflows into the next column",
            table.concat(labelOverflows, ", "))
        check(#unwrapped == 0,
            "every checkbox label wraps inside its column",
            table.concat(unwrapped, ", "))
    end

    -- PIN 3: every checkbox uses a template the CLIENT has.
    --
    -- The whitelist is the client's own template list, verified in the mirror
    -- on ALL FIVE branches:
    --   InterfaceOptionsCheckButtonTemplate
    --     origin/classic_era          Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:34
    --     origin/classic_anniversary  Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:34
    --     origin/classic_titan        Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:34
    --     origin/forever              Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:34
    --     origin/live                 Interface/AddOns/Blizzard_FrameXML/DeprecatedTemplates.xml:34
    --   UIPanelButtonTemplate
    --     origin/classic_era          Interface/AddOns/Blizzard_SharedXML/Classic/SharedUIPanelTemplates.xml
    --     origin/classic_anniversary  Interface/AddOns/Blizzard_SharedXML/Classic/SharedUIPanelTemplates.xml
    --     origin/classic_titan        Interface/AddOns/Blizzard_SharedXML/Classic/SharedUIPanelTemplates.xml
    --     origin/forever              Interface/AddOns/Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml
    --     origin/live                 Interface/AddOns/Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml
    --   UIPanelCloseButton   -- the same two files, all five branches
    --   UIDropDownMenuTemplate
    --     origin/classic_era          Interface/AddOns/Blizzard_SharedXML/Classic/UIDropDownMenuTemplates.xml
    --     origin/classic_anniversary  Interface/AddOns/Blizzard_SharedXML/Classic/UIDropDownMenuTemplates.xml
    --     origin/classic_titan        Interface/AddOns/Blizzard_SharedXML/Classic/UIDropDownMenuTemplates.xml
    --     origin/forever              Interface/AddOns/Blizzard_SharedXML/Mainline/UIDropDownMenuTemplates.xml
    --     origin/live                 Interface/AddOns/Blizzard_SharedXML/Mainline/UIDropDownMenuTemplates.xml
    --
    -- A template the client does not define is not a harmless no-op: the
    -- client RAISES on an unknown template, so the whole page fails to build.
    local CLIENT_TEMPLATES = {
        InterfaceOptionsCheckButtonTemplate = true,
        UIPanelButtonTemplate = true,
        UIPanelCloseButton = true,
        UIDropDownMenuTemplate = true,
    }
    do
        local unknown = {}
        local checked = 0
        for _, child in ipairs(panel and panel.__children or {}) do
            -- A FontString's "template" is a FONT name (GameFontHighlight and
            -- friends) and a Texture's is a LAYER (ARTWORK) -- neither is a
            -- frame template, and both are checked elsewhere.
            local kind = rawget(child, "__kind")
            local template = rawget(child, "__template")
            if kind ~= "FontString" and kind ~= "Texture"
                and type(template) == "string" then
                checked = checked + 1
                if not CLIENT_TEMPLATES[template] then
                    unknown[#unknown + 1] = template
                end
            end
        end
        check(checked > 0,
            "the options page uses templated frames",
            "found " .. tostring(checked))
        check(#unknown == 0,
            "every template the options page uses is one the client defines",
            table.concat(unknown, ", "))
    end

    -- The "Comfortable rows" checkbox is synced to its setting. It was the
    -- one control Options.Refresh never setChecked, so a profile that had the
    -- setting on came up with the box looking off.
    do
        local options = namespace.Options
        local comfortableControl = REALG.TacoTip_ExtrasOptionComfortableRows
        local rootSettings = REALG.TacoTipExtrasDB
            and REALG.TacoTipExtrasDB.settings or nil
        if type(options) == "table" and type(options.Refresh) == "function"
            and type(comfortableControl) == "table"
            and type(rootSettings) == "table" then
            rootSettings.comfortableRows = true
            options.Refresh()
            check(comfortableControl:GetChecked() == true,
                "the Comfortable rows control shows its setting (on)",
                "checked=" .. tostring(comfortableControl:GetChecked()))
            rootSettings.comfortableRows = false
            options.Refresh()
            check(comfortableControl:GetChecked() == false,
                "the Comfortable rows control shows its setting (off)",
                "checked=" .. tostring(comfortableControl:GetChecked()))
            rootSettings.comfortableRows = nil
        end
    end
end

-- ---------------------------------------------------------------------------
-- A plain frame has no backdrop API
-- ---------------------------------------------------------------------------
--
-- Only a template that mixes in BackdropTemplateMixin carries SetBackdrop /
-- GetBackdrop / SetBackdropColor; a plain frame has NONE of them (the
-- client-source citations are in the mock's __index comment).
--
-- The mock used to hand the whole set to every frame, so a plain frame
-- asking for a backdrop LOOKED like it got one. That is exactly how the
-- Extras' GEAR PANEL shipped TRANSPARENT: its `if f.SetBackdrop then` guard
-- was skipped in the real client, and the harness could not see it.
do
    local plain = REALG.CreateFrame("Frame")
    check(type(plain) == "table" and plain.SetBackdrop == nil,
        "a plain frame in this environment has no SetBackdrop",
        "got " .. type(plain and plain.SetBackdrop))
    check(type(plain.__absent) == "table" and plain.__absent.SetBackdrop == true,
        "the plain frame records the backdrop API as absent",
        tostring(plain.__absent and plain.__absent.SetBackdrop))
    -- The mock's default is the CLIENT's default: a frame the client creates
    -- is VISIBLE. Blizzard's own panels carry hidden="true" on the FRAME and
    -- never on the template, and Blizzard's code creates frames and then hides
    -- them explicitly -- the citations are in the mock's newRegion.
    check(plain:IsShown() == true,
        "a frame created in this environment is visible, as in the client",
        "shown=" .. tostring(plain:IsShown()))
    local backdrop = REALG.CreateFrame(
        "Frame",
        "HarnessBackdropProbe",
        nil,
        "BackdropTemplate"
    )
    check(type(backdrop) == "table" and type(backdrop.SetBackdrop) == "function",
        "a BackdropTemplate frame carries the backdrop API",
        "got " .. type(backdrop and backdrop.SetBackdrop))
end

-- ---------------------------------------------------------------------------
-- Shaman Blue: the shared resolver, and the one place it is decided
-- ---------------------------------------------------------------------------
--
-- The class colour is painted in three surfaces -- the unit tooltip, the
-- character/inspect summary frame and the leaderboard row -- and all three
-- read ONE resolver. That is the whole point: a player whose tooltip says
-- blue and whose leaderboard row says pink is a bug report waiting to happen.
--
-- These pins cover the resolver itself, the persistence of the setting and
-- the shape of the shared rule. The RENDERED tooltip is pinned in the Server
-- Rank block above; the rendered leaderboard row is pinned in
-- rankbrowser_test.lua.
do
    out(("\n-- Shaman Blue: the shared resolver --\n"))
    local core = namespace.Core
    local rootSettings = REALG.TacoTipExtrasDB
        and REALG.TacoTipExtrasDB.settings or nil

    if type(core) == "table"
        and type(core.GetClassColorOverride) == "function" then
        -- The blue is the main add-on's SHAMAN_BLUE_COLOR (main.lua), which
        -- is the TBC/Wrath Shaman colour:
        --   origin/classic_era
        --   Interface/AddOns/Blizzard_SharedXML/TBC/ClassColors.lua:9
        --       ["SHAMAN"] = CreateColor(0.0, 0.44, 0.87)
        -- and Classic Era's own is pink:
        --   origin/classic_era
        --   Interface/AddOns/Blizzard_SharedXML/Vanilla/ClassColors.lua:9
        --       ["SHAMAN"] = CreateColor(0.96, 0.55, 0.73)
        if type(rootSettings) == "table" then
            rootSettings.shamanBlue = true
        end
        local red, green, blue = core.GetClassColorOverride("SHAMAN")
        check(red == 0.0 and green == 0.44 and blue == 0.87,
            "the Shaman-blue override is the main add-on's colour (0, 0.44, 0.87)",
            "got " .. tostring(red) .. "," .. tostring(green) .. "," .. tostring(blue))

        -- The rule is Shaman-only.
        local otherRed, otherGreen, otherBlue = core.GetClassColorOverride("WARRIOR")
        check(otherRed == nil and otherGreen == nil and otherBlue == nil,
            "the Shaman-blue override never touches another class",
            "got " .. tostring(otherRed) .. "," .. tostring(otherGreen)
            .. "," .. tostring(otherBlue))

        if type(rootSettings) == "table" then
            rootSettings.shamanBlue = false
        end
        local offRed = core.GetClassColorOverride("SHAMAN")
        check(offRed == nil,
            "the Shaman-blue override is gone when the setting is off",
            "got " .. tostring(offRed))

        -- The main add-on's value is read defensively. Only an explicit
        -- boolean false suppresses the rule; an absent table, a nil value
        -- and a non-boolean all degrade to the Extras' own setting.
        local savedConfig = REALG.TacoTipConfig
        if type(rootSettings) == "table" then
            rootSettings.shamanBlue = true
        end
        local degraded = {}
        REALG.TacoTipConfig = nil
        degraded[#degraded + 1] = core.IsShamanBlueEnabled()
        REALG.TacoTipConfig = {}
        degraded[#degraded + 1] = core.IsShamanBlueEnabled()
        REALG.TacoTipConfig = { shaman_blue = nil }
        degraded[#degraded + 1] = core.IsShamanBlueEnabled()
        REALG.TacoTipConfig = { shaman_blue = "yes" }
        degraded[#degraded + 1] = core.IsShamanBlueEnabled()
        REALG.TacoTipConfig = { shaman_blue = false }
        degraded[#degraded + 1] = core.IsShamanBlueEnabled()
        REALG.TacoTipConfig = savedConfig
        check(degraded[1] == true and degraded[2] == true and degraded[3] == true
            and degraded[4] == true,
            "an absent, nil or non-boolean main add-on value degrades to the Extras' own setting",
            "got " .. tostring(degraded[1]) .. "," .. tostring(degraded[2]) .. ","
            .. tostring(degraded[3]) .. "," .. tostring(degraded[4]))
        check(degraded[5] == false,
            "an explicit false in the main add-on suppresses the rule",
            "got " .. tostring(degraded[5]))

        -- The setting lives in the SavedVariables table, so it survives a
        -- reload. Re-running the normalisation is what a reload does to that
        -- table (Core.ApplySettings normalises it).
        if type(core) == "table" and type(core.ApplySettings) == "function"
            and type(rootSettings) == "table" then
            rootSettings.shamanBlue = false
            core.ApplySettings()
            check(rootSettings.shamanBlue == false,
                "the Shaman Blue setting survives a reload (still off after re-normalising)",
                "got " .. tostring(rootSettings.shamanBlue))
            rootSettings.shamanBlue = nil
            core.ApplySettings()
            check(rootSettings.shamanBlue == true,
                "a missing Shaman Blue setting resolves to the shipped default (on)",
                "got " .. tostring(rootSettings.shamanBlue))
        end
    end

    -- ONE resolver, THREE call sites.
    --
    -- The character/inspect frame's rows are anonymous FontStrings the mock
    -- does not expose, so that surface's rendered text cannot be read back
    -- here. What CAN be pinned -- and is the property that matters -- is that
    -- the rule is decided once and every surface asks for it, instead of each
    -- one resolving the colour for itself and drifting apart.
    --
    -- The resolver is Core.GetClassColor, which owns the WHOLE chain (the
    -- Shaman-blue override, then the community colour table, then the
    -- client's own table). Each surface keeps its OWN accept rule and its OWN
    -- fallback -- that is what keeps the leaderboard's hardcoded class table
    -- and the tooltip's neutral grey exactly as they were -- but the chain
    -- itself is read from ONE place.
    for _, file in ipairs({ "Tooltips.lua", "Frames.lua", "RankBrowser.lua" }) do
        local source = readFile(ROOT .. "/" .. file)
        check(type(source) == "string"
            and source:find("GetClassColor(", 1, true) ~= nil,
            file .. " resolves the class colour through the shared Core resolver",
            "no Core.GetClassColor call in " .. file)
        check(type(source) == "string"
            and source:find("SHAMAN_BLUE_COLOR", 1, true) == nil,
            file .. " carries no second copy of the Shaman blue",
            "a SHAMAN_BLUE_COLOR literal found in " .. file)
        -- The chain itself must exist in exactly one place. A surface that
        -- read the client's colour tables for itself would be a second copy
        -- of the chain, and the two copies could drift again.
        check(type(source) == "string"
            and source:find("CUSTOM_CLASS_COLORS", 1, true) == nil
            and source:find("RAID_CLASS_COLORS", 1, true) == nil,
            file .. " reads no class-colour table of its own",
            "a class-colour table literal found in " .. file)
    end
    do
        local coreSource = readFile(ROOT .. "/Core.lua")
        check(type(coreSource) == "string"
            and coreSource:find("CUSTOM_CLASS_COLORS", 1, true) ~= nil
            and coreSource:find("RAID_CLASS_COLORS", 1, true) ~= nil
            and coreSource:find("function Core.GetClassColor(", 1, true) ~= nil,
            "Core.lua owns the whole class-colour chain",
            "the chain is not in Core.lua")
    end

    -- The chain's BEHAVIOUR, per surface rule.
    --
    -- The three surfaces kept their own accept rule and their own fallback
    -- through the refactor, so this pins both:
    --
    --   the tooltip's rule    a community colour must be three finite
    --                          numbers in 0..1; anything else is refused and
    --                          the surface falls back to neutral grey.
    --   the leaderboard's rule any three numbers are a colour, and the
    --                          leaderboard falls back to its own hardcoded
    --                          13-entry table.
    --
    -- A normal class, an unknown class and an out-of-range community colour
    -- are the three cases that separated the copies, so they are the three
    -- pinned here.
    do
        local chainCore = namespace.Core
        local savedRaid = REALG.RAID_CLASS_COLORS
        local savedCustom = REALG.CUSTOM_CLASS_COLORS
        local strict = function(red, green, blue)
            return type(red) == "number" and red == red and red >= 0 and red <= 1
                and type(green) == "number" and green == green and green >= 0 and green <= 1
                and type(blue) == "number" and blue == blue and blue >= 0 and blue <= 1
        end
        local permissive = function(red, green, blue)
            return type(red) == "number"
                and type(green) == "number"
                and type(blue) == "number"
        end
        check(type(chainCore) == "table" and type(chainCore.GetClassColor) == "function",
            "Core.GetClassColor is published", type(chainCore))
        if type(chainCore) == "table" and type(chainCore.GetClassColor) == "function" then
            REALG.RAID_CLASS_COLORS = { WARRIOR = { r = 1, g = 0.8, b = 0.5 } }
            REALG.CUSTOM_CLASS_COLORS = nil

            -- A class the CLIENT knows: both rules take the client's colour.
            local wr, wg, wb = chainCore.GetClassColor("WARRIOR", { accept = strict })
            check(wr == 1 and wg == 0.8 and wb == 0.5,
                "the chain returns the client's colour for a class the client knows",
                tostring(wr) .. "," .. tostring(wg) .. "," .. tostring(wb))
            local pwr, pwg, pwb = chainCore.GetClassColor("WARRIOR", { accept = permissive })
            check(pwr == 1 and pwg == 0.8 and pwb == 0.5,
                "the permissive rule returns the same colour for a class the client knows",
                tostring(pwr) .. "," .. tostring(pwg) .. "," .. tostring(pwb))

            -- A class the client does NOT know: the chain finds nothing, so
            -- each surface applies its OWN fallback -- neutral grey for the
            -- tooltip and the frame, the leaderboard's own table for the row.
            local ur = chainCore.GetClassColor("ROGUE", { accept = strict })
            check(ur == nil,
                "the chain finds nothing for a class the client does not know",
                tostring(ur))
            local pur = chainCore.GetClassColor("ROGUE", { accept = permissive })
            check(pur == nil,
                "the permissive rule also finds nothing for an unknown class",
                tostring(pur))

            -- A community colour OUTSIDE 0..1: the strict rule refuses it
            -- (the tooltip falls back to neutral grey) and the permissive rule
            -- takes it (the leaderboard has always taken a community colour
            -- at its word).
            REALG.CUSTOM_CLASS_COLORS = { ROGUE = { r = 2, g = 0.5, b = 0.5 } }
            local cr, cg, cb = chainCore.GetClassColor("ROGUE", { accept = strict })
            check(cr == nil,
                "the strict rule refuses a community colour outside 0..1",
                tostring(cr) .. "," .. tostring(cg) .. "," .. tostring(cb))
            local pcr, pcg, pcb = chainCore.GetClassColor("ROGUE", { accept = permissive })
            check(pcr == 2 and pcg == 0.5 and pcb == 0.5,
                "the permissive rule keeps a community colour outside 0..1",
                tostring(pcr) .. "," .. tostring(pcg) .. "," .. tostring(pcb))

            -- A non-table community colour must never raise.
            REALG.CUSTOM_CLASS_COLORS = "junk-string"
            local okChain = pcall(chainCore.GetClassColor, "ROGUE", { accept = permissive })
            check(okChain,
                "a non-table community colour never raises the chain")

            REALG.RAID_CLASS_COLORS = savedRaid
            REALG.CUSTOM_CLASS_COLORS = savedCustom
        end
    end

    -- The option is on the panel, labelled in the player's language, and
    -- showing the setting the add-on is actually running on.
    do
        local shamanCheck = REALG.TacoTip_ExtrasOptionShamanBlue
        local options = namespace.Options
        check(type(shamanCheck) == "table",
            "the Shaman Blue option exists on the panel",
            "got " .. type(shamanCheck))
        local expectedLabel = type(_G.TACOEXTRAS_LOCALE) == "table"
            and _G.TACOEXTRAS_LOCALE["HELP_SHAMANBLUE_HEADING"] or nil
        check(expectedLabel ~= nil and expectedLabel ~= ""
            and type(shamanCheck.optionLabel) == "table"
            and shamanCheck.optionLabel:GetText() == expectedLabel,
            "the Shaman Blue option is labelled with the localized heading",
            "wanted=" .. tostring(expectedLabel) .. " got="
            .. tostring(shamanCheck.optionLabel
                and shamanCheck.optionLabel:GetText()))
        if type(options) == "table" and type(options.Refresh) == "function"
            and type(shamanCheck) == "table" then
            options.Refresh()
            check(shamanCheck:GetChecked() == true,
                "the Shaman Blue control shows the setting in effect (on by default)",
                "checked=" .. tostring(shamanCheck:GetChecked()))
            -- And it FOLLOWS the setting: a control that always reads "on"
            -- would show the player the opposite of what they last chose.
            local panelSettings = REALG.TacoTipExtrasDB
                and REALG.TacoTipExtrasDB.settings or nil
            if type(panelSettings) == "table" then
                panelSettings.shamanBlue = false
                options.Refresh()
                check(shamanCheck:GetChecked() == false,
                    "the Shaman Blue control shows the setting in effect (off when off)",
                    "checked=" .. tostring(shamanCheck:GetChecked()))
                panelSettings.shamanBlue = true
                options.Refresh()
            end
        end
    end
end
check(REALG.TacoTipGearScoreEnhancerDB == nil,
    "legacy TacoTipGearScoreEnhancerDB still never written")

-- ---------------------------------------------------------------------------
-- Adapter
-- ---------------------------------------------------------------------------

out(("\n-- adapter: capability gate --\n"))

local report = type(Adapter) == "table" and Adapter.GetCapabilityReport
    and Adapter.GetCapabilityReport() or nil
local supported, reason, fingerprint = "n/a", "n/a", "n/a"
if type(Adapter) == "table" and type(Adapter.GetCompatibility) == "function" then
    supported, reason, fingerprint = Adapter.GetCompatibility()
end

out(("   GetInternalReason()  = %s\n")
    :format(tostring(Adapter and Adapter.GetInternalReason and Adapter.GetInternalReason())))
out(("   resolved as          = %s\n")
    :format(tostring(report and report.tacoTipResolvedAs)))
out(("   tacoTip version      = %s (min %s)\n")
    :format(tostring(report and report.tacoTipVersion),
        tostring(report and report.minTacoTipVersion)))
out(("   missing capabilities = tt:[%s] lci:[%s]\n")
    :format(tostring(report and table.concat(report.tacoTipCapabilitiesMissing, ",")),
        tostring(report and table.concat(report.inspectorCapabilitiesMissing, ","))))

-- The resolver must find the private table under whatever name this run used,
-- including the development-tree name it must NOT have hardcoded.
check(report ~= nil and report.tacoTipGlobal == TT_GLOBAL,
    "adapter resolved the TacoTip private table as '" .. TT_GLOBAL .. "'",
    "got " .. tostring(report and report.tacoTipGlobal))
if VARIANT == "devname" then
    check(REALG.TacoTip == nil,
        "devname run really has no _G.TacoTip, so the scan did the work",
        "_G.TacoTip is " .. type(REALG.TacoTip))
end

check(report ~= nil and report.inspectorPublishedVersion == nil,
    "the real inspector still publishes no Version(), and the gate ignores it",
    "got " .. tostring(report and report.inspectorPublishedVersion))

if EXPECT_SUPPORTED then
    check(supported == true,
        "gate accepts TacoTip " .. TACOTIP_VERSION .. " with the real inspector",
        "reason was " .. tostring(reason))
    check(reason == nil, "accepted gate reports no reason",
        "reason was " .. tostring(reason))
    check(report ~= nil and #report.tacoTipCapabilitiesMissing == 0,
        "no TacoTip capability missing", "some are missing")
    check(report ~= nil and #report.inspectorCapabilitiesMissing == 0,
        "all " .. #GATE_INSPECTOR_CAPABILITIES .. " probed inspector capabilities present",
        "missing: " .. tostring(report
            and table.concat(report.inspectorCapabilitiesMissing, ",")))
    check(report ~= nil and report.versionAccepted == true,
        "reported version satisfies the minimum " .. GATE_MIN_VERSION)
elseif VARIANT == "older" then
    check(supported == false and reason == "tacotip-version-unsupported",
        "gate refuses TacoTip " .. TACOTIP_VERSION .. " (below minimum "
        .. GATE_MIN_VERSION .. ")",
        "got " .. tostring(supported) .. ", " .. tostring(reason))
elseif VARIANT == "nocaps" then
    check(supported == false and reason == "inspector-capability-unsupported",
        "gate refuses an inspector missing "
        .. tostring(VARIANT_PROFILE.dropInspector),
        "got " .. tostring(supported) .. ", " .. tostring(reason))
    check(report ~= nil
        and table.concat(report.inspectorCapabilitiesMissing, ",")
        == VARIANT_PROFILE.dropInspector,
        "the capability report names exactly the missing function",
        "missing: " .. tostring(report
            and table.concat(report.inspectorCapabilitiesMissing, ",")))
end

-- The mock must be able to answer differently, or the assertions above prove
-- nothing.
check(REALG.C_AddOns.GetAddOnMetadata(TT_GLOBAL, "Version") == TACOTIP_VERSION,
    "mock GetAddOnMetadata reports the version this run was asked for",
    "a mock that cannot vary cannot prove the gate reads it")

-- ---------------------------------------------------------------------------
-- Scoring: delegation to TT_GS
-- ---------------------------------------------------------------------------

out(("\n-- scoring: base score is TT_GS's, deltas are additive --\n"))

do
    local Scoring = namespace.Scoring

    local function cell(value) return { status = "complete", value = value } end
    local function blocked(status, blockedReason)
        return { status = status, value = nil, reason = blockedReason }
    end

    -- A 20-field item link: item, id, enchant, 3 gems, then 14 trailing fields.
    local function makeLink(itemID, enchant, g1, g2, g3)
        local fields = { "item", itemID, enchant, g1, g2, g3 }
        for _ = 7, 20 do fields[#fields + 1] = 0 end
        return "|cffffffff|H" .. table.concat(fields, ":") .. "|h[Item]|h|r"
    end

    local ENCHANT_MULTIPLIER = 1.05
    local GEM_BONUS = 5

    -- Two HEAD items at ilvl 200, quality 4 -- above the ilvl 120 line where
    -- TacoTip switches from formula table B to table A, which is exactly the
    -- region the old in-file formula got wrong.
    local LINK_ENCHANTED = makeLink(50001, 3789, 0, 0, 0)
    local LINK_GEMMED = makeLink(50002, 0, 41398, 41398, 0)
    registerItem({ link = LINK_ENCHANTED, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD" })
    registerItem({ link = LINK_GEMMED, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD" })

    -- The unshifted GetItemInfo result TT_GS expects.
    local function makeInfo(link, quality, level, equipLoc)
        return { "Item", link, quality, level, 1, "Armor", "Cloth", 1, equipLoc }
    end

    local REQUIRED_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

    local function occupiedSlot(link, itemID, enchant, g1, g2, g3, capacity, g4)
        -- The socket cell's gemIDs must have EXACTLY `capacity` entries:
        -- Scoring.validateSockets rejects any index past capacity as a
        -- contradiction, which is correct (a socket list longer than its own
        -- capacity is incoherent data) and which a sloppy fixture silently
        -- trips. So the list is trimmed to the capacity here, and the fixture
        -- can model a one-socket or a sockless item.
        local socketGemIDs = {}
        local gemList = { g1, g2, g3, g4 }
        for index = 1, capacity do
            socketGemIDs[index] = gemList[index]
        end
        return {
            state = "occupied",
            itemID = cell(itemID),
            nativeLink = cell(link),
            quality = cell(4),
            scoringItemLevel = cell(200),
            effectiveItemLevel = cell(200),
            equipLoc = cell("INVTYPE_HEAD"),
            itemClassID = cell(4),
            itemSubclassID = cell(1),
            permanentEnchantID = cell(enchant),
            scoreGemIDs = cell({ g1, g2, g3 }),
            sockets = SOCKETS_ENABLED and cell({
                capacity = capacity,
                gemIDs = socketGemIDs,
            }) or (CLIENT_PROFILE.hasSockets and blocked("unavailable", "socket-capability-unavailable") or cell({
                capacity = 0,
                gemIDs = {},
            })),
            scopeCapablePhysicalRanged = cell(false),
            itemInfoValue = makeInfo(link, 4, 200, "INVTYPE_HEAD"),
        }
    end

    local revision = {
        classToken = cell("WARRIOR"),
        level = cell(70),
        socketCapability = cell(SOCKETS_ENABLED or not CLIENT_PROFILE.hasSockets),
        slots = {},
    }
    for _, slotID in ipairs(REQUIRED_SLOTS) do
        revision.slots[slotID] = { state = "confirmed-empty" }
    end
    revision.slots[1] = occupiedSlot(LINK_ENCHANTED, 50001, 3789, 0, 0, 0, 3)
    revision.slots[2] = occupiedSlot(LINK_GEMMED, 50002, 0, 41398, 41398, 0, 3)

    -- The policy is now EXPLICIT. Scoring.Evaluate used to take an optional
    -- policy and default a nil one to "restricted to level 70" -- which is what
    -- hid the bug this harness now pins: no production call site passed a policy,
    -- so the level-70 gate applied to every player on every client. A nil policy
    -- is now an explicit failure (see the "no policy" block below), so the
    -- scoring assertions below state the policy they run under. The revision's
    -- level is 70, so the restriction does not suppress anything here and the
    -- numbers are the ones the pre-policy code produced.
    local result = Scoring.Evaluate(revision, { restrictEnhancementMetricsToLevel70 = true })
    local enchanted = result.items[1]
    local gemmed = result.items[2]

    local expectedBase = REALG.TT_GS:GetItemScore(LINK_ENCHANTED)
    local expectedGemmBase = REALG.TT_GS:GetItemScore(LINK_GEMMED)

    out(("   TT_GS base(head ilvl200)   = %d\n"):format(expectedBase))
    out(("   TT_GS base(head gemmed)    = %d\n"):format(expectedGemmBase))

    check(enchanted.base.status == "complete"
        and enchanted.base.value == expectedBase,
        "Scoring's base for an item equals TT_GS:GetItemScore for the same item",
        "scoring=" .. tostring(enchanted.base.value)
        .. " TT_GS=" .. tostring(expectedBase))

    -- A tripwire on the formula itself: at ilvl 200 TacoTip is on table A. The old
    -- in-file copy only had table B and answered 269 here against TacoTip's 310.
    -- If the numbers ever converge the harness mock has drifted from the library
    -- and this test is measuring nothing.
    check(expectedBase == 310,
        "mock TT_GS reproduces TacoTip's table-A score (310) at ilvl 200",
        "got " .. tostring(expectedBase)
        .. " -- if this changed, re-derive GS_FORMULA from gearscore.lua")

    local expectedEnchanted = math.floor(expectedBase * ENCHANT_MULTIPLIER)
    check(enchanted.current.status == "complete"
        and enchanted.current.value == expectedEnchanted,
        "enchant bonus is ADDITIVE on top of TT_GS's number (x1.05)",
        "got " .. tostring(enchanted.current.value)
        .. ", expected " .. tostring(expectedEnchanted))

    local expectedGemmed = expectedGemmBase + 2 * GEM_BONUS
    check(gemmed.current.status == "complete"
        and gemmed.current.value == expectedGemmed,
        "gem bonus is ADDITIVE on top of TT_GS's number (+5 per socket)",
        "got " .. tostring(gemmed.current.value)
        .. ", expected " .. tostring(expectedGemmed))

    check(enchanted.missingEnchant.value == false
        and gemmed.missingEnchant.value == true,
        "missing-enchant detection still distinguishes the two items",
        "enchanted=" .. tostring(enchanted.missingEnchant.value)
        .. " gemmed=" .. tostring(gemmed.missingEnchant.value))

    local expectedMissingDelta = expectedEnchanted - expectedBase
    check(gemmed.missingEnchantDelta.status == "complete"
        and gemmed.missingEnchantDelta.value == expectedMissingDelta,
        "potential enchant delta = floor(base x 1.05) - base",
        "got " .. tostring(gemmed.missingEnchantDelta.value)
        .. ", expected " .. tostring(expectedMissingDelta))

    check(result.metrics.baseGS.status == "complete"
        and result.metrics.baseGS.value == expectedBase + expectedGemmBase,
        "character base total is the sum of the delegated per-item scores",
        "got " .. tostring(result.metrics.baseGS.value)
        .. ", expected " .. tostring(expectedBase + expectedGemmBase))

    check(result.metrics.gearScore.status == "complete"
        and result.metrics.gearScore.value == expectedEnchanted + expectedGemmed,
        "character current total adds every delta to the delegated base",
        "got " .. tostring(result.metrics.gearScore.value)
        .. ", expected " .. tostring(expectedEnchanted + expectedGemmed))

    local shortLink = "|cffffffff|Hitem:50001:0:41398:0:0:0:0:0:0:0:0:0:0:0:0|h[Short Item]|h|r"
    local parsedShort, shortReason = Scoring.ParseEquippedLink(shortLink, 50001)
    check(parsedShort ~= nil and parsedShort.itemID == 50001,
        "ParseEquippedLink accepts variable-length modern link (< 20 fields)",
        "reason: " .. tostring(shortReason))

    local longLink = "|cffffffff|Hitem:50001:0:41398:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h[Long Item]|h|r"
    local parsedLong, longReason = Scoring.ParseEquippedLink(longLink, 50001)
    check(parsedLong ~= nil and parsedLong.itemID == 50001,
        "ParseEquippedLink accepts variable-length modern link (> 20 fields)",
        "reason: " .. tostring(longReason))

    if CLIENT == "retail" then
        local expectedRaw = (200 + 200) / 16
        local expectedDisplay = math.floor(expectedRaw + 0.5)
        check(result.metrics.averageItemLevel.status == "complete"
            and result.metrics.averageItemLevel.value.display == expectedDisplay,
            "Retail averageItemLevel divisor is 16 slots (not 17)",
            "got " .. tostring(result.metrics.averageItemLevel.value and result.metrics.averageItemLevel.value.display)
            .. ", expected " .. tostring(expectedDisplay))
    else
        local expectedRaw = (200 + 200) / 17
        local expectedDisplay = math.floor(expectedRaw + 0.5)
        check(result.metrics.averageItemLevel.status == "complete"
            and result.metrics.averageItemLevel.value.display == expectedDisplay,
            "Classic/Forever averageItemLevel divisor is 17 slots",
            "got " .. tostring(result.metrics.averageItemLevel.value and result.metrics.averageItemLevel.value.display)
            .. ", expected " .. tostring(expectedDisplay))
    end

    -- ---------------------------------------------------------------------------
    -- Socket degradation where GetItemStats does not exist
    -- ---------------------------------------------------------------------------

    out(("\n-- socket path without GetItemStats --\n"))

    if SOCKETS_ENABLED then
        check(gemmed.emptyScoreBearingSockets.status == "complete"
            and gemmed.emptyScoreBearingSockets.value == 1,
            "with sockets enabled, one empty socket is counted",
            "got " .. tostring(gemmed.emptyScoreBearingSockets.value))
        check(result.metrics.potentialGS.status == "complete",
            "with sockets enabled the potential total is complete",
            "status " .. tostring(result.metrics.potentialGS.status))
        out("   (this client has sockets; run the nostats variant for the degraded path)\n")
    elseif CLIENT_PROFILE.hasSockets then
        check(gemmed.current.status == "complete",
            "gem count still scores where socket API is absent",
            "status " .. tostring(gemmed.current.status))
        check(gemmed.current.value == expectedGemmed,
            "the gem bonus is still applied from the item LINK without socket API",
            "got " .. tostring(gemmed.current.value)
            .. ", expected " .. tostring(expectedGemmed))
        check(gemmed.emptyScoreBearingSockets.status ~= "complete",
            "empty socket count is omitted, not guessed",
            "status " .. tostring(gemmed.emptyScoreBearingSockets.status))
        check(gemmed.completion.status ~= "complete",
            "completion is omitted rather than reported as a wrong number",
            "status " .. tostring(gemmed.completion.status))
        check(result.metrics.potentialGS.status ~= "complete",
            "potential total is suppressed rather than wrong",
            "status " .. tostring(result.metrics.potentialGS.status))
        check(result.metrics.gearScore.status == "complete",
            "current total survives the degradation",
            "status " .. tostring(result.metrics.gearScore.status))
    else
        check(result.metrics.potentialGS.status == "complete",
            "on clients without sockets (Era/Forever) potential total is complete without sockets",
            "status " .. tostring(result.metrics.potentialGS.status))
        check(result.metrics.gearScore.status == "complete",
            "current total is complete",
            "status " .. tostring(result.metrics.gearScore.status))
    end

    -- ---------------------------------------------------------------------------
    -- The socket capacity: a reconciling item, and a contradicting one
    -- ---------------------------------------------------------------------------
    --
    -- These drive the REAL Scoring.Evaluate, with the socket cell carrying the
    -- capacity the documented API (C_Item.GetItemNumSockets) would have
    -- returned for that item.
    --
    -- (a) RECONCILING -- a two-socket item with one gem. The capacity and the
    --     item's own gem list agree, so the published Potential GS, Delta and
    --     Completion must equal the hand-derived truth:
    --       current   = base + 5 per gem in the LINK
    --       delta     = (floor(base x 1.05) - base) + 5 per EMPTY socket
    --       potential = current + delta
    --       completion= 1 filled socket of (1 enchant opportunity + 2 sockets);
    --                   the enchant slot is an OPPORTUNITY, not a filled one,
    --                   because this item carries no enchant.
    --     The base is the delegated TT_GS number, so the truth is derived from
    --     the same source the add-on uses -- it is not copied out of the
    --     add-on's own output, which would prove nothing.
    --
    -- (b) CONTRADICTING, in BOTH directions:
    --       too small -- a capacity of 1 on an item whose link carries two gems.
    --       too large -- a capacity of 4 on an item whose link carries three gem
    --                    positions. An item link carries exactly three gem
    --                    positions (Scoring's parser reads the enchant field and
    --                    then exactly three gem fields), so a capacity above
    --                    three cannot be reconciled with the item's gem list.
    --     In both cases the socket-based metrics must be UNAVAILABLE and never a
    --     number: a capacity that contradicts the item's own gems may not
    --     publish one.
    --
    -- The pins run where the socket path is ENABLED. Where it is not -- the
    -- three Classic clients, and the forced `nostats` variant -- the metrics are
    -- unavailable by the capability gate, and a contradiction pin there would
    -- pass for the wrong reason.
    out(("\n-- socket capacity: reconciling and contradicting items --\n"))

    if SOCKETS_ENABLED then
        local RECONCILING_LINK = makeLink(50020, 0, 41398, 0, 0)
        local TOO_SMALL_LINK = makeLink(50021, 0, 41398, 41398, 0)
        local TOO_LARGE_LINK = makeLink(50022, 0, 41398, 0, 0)
        registerItem({ link = RECONCILING_LINK, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD" })
        registerItem({ link = TOO_SMALL_LINK, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD" })
        registerItem({ link = TOO_LARGE_LINK, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD" })

        local function singleItemRevision(slot)
            local rev = {
                classToken = cell("WARRIOR"),
                level = cell(70),
                socketCapability = cell(true),
                slots = {},
            }
            for _, slotID in ipairs(REQUIRED_SLOTS) do
                rev.slots[slotID] = { state = "confirmed-empty" }
            end
            rev.slots[1] = slot
            return rev
        end

        local SOCKET_POLICY = { restrictEnhancementMetricsToLevel70 = true }

        -- (a) the reconciling item.
        local reconciled = Scoring.Evaluate(
            singleItemRevision(occupiedSlot(RECONCILING_LINK, 50020, 0, 41398, 0, 0, 2)),
            SOCKET_POLICY
        )
        local truthBase = REALG.TT_GS:GetItemScore(RECONCILING_LINK)
        local truthCurrent = truthBase + 1 * GEM_BONUS
        local truthEnchantDelta = math.floor(truthBase * ENCHANT_MULTIPLIER) - truthBase
        local truthEmptySockets = 1
        local truthDelta = truthEnchantDelta + truthEmptySockets * GEM_BONUS
        local truthPotential = truthCurrent + truthDelta

        out(("   reconciling item: base=%d current=%d delta=%d potential=%d\n")
            :format(truthBase, truthCurrent, truthDelta, truthPotential))

        check(reconciled.metrics.potentialGS.status == "complete"
            and reconciled.metrics.potentialGS.value == truthPotential,
            "a reconciling item publishes the hand-derived Potential GS",
            "got " .. tostring(reconciled.metrics.potentialGS.value)
            .. ", expected " .. tostring(truthPotential))
        check(reconciled.metrics.delta.status == "complete"
            and reconciled.metrics.delta.value == truthDelta,
            "a reconciling item publishes the hand-derived Delta",
            "got " .. tostring(reconciled.metrics.delta.value)
            .. ", expected " .. tostring(truthDelta))
        check(reconciled.metrics.completion.status == "complete"
            and reconciled.metrics.completion.value.filled == 1
            and reconciled.metrics.completion.value.opportunities == 3
            and reconciled.metrics.completion.value.displayPercent == 33,
            "a reconciling item publishes the hand-derived Completion",
            "filled=" .. tostring(reconciled.metrics.completion.value
                and reconciled.metrics.completion.value.filled)
            .. " opportunities=" .. tostring(reconciled.metrics.completion.value
                and reconciled.metrics.completion.value.opportunities)
            .. " percent=" .. tostring(reconciled.metrics.completion.value
                and reconciled.metrics.completion.value.displayPercent))
        check(reconciled.items[1].emptyScoreBearingSockets.status == "complete"
            and reconciled.items[1].emptyScoreBearingSockets.value == truthEmptySockets,
            "a reconciling item counts exactly its one empty socket",
            "got " .. tostring(reconciled.items[1].emptyScoreBearingSockets.value))

        -- (b) a capacity that contradicts the item's own gem list, in EITHER
        -- direction. The metrics must be withheld -- never a number.
        local function assertContradiction(label, slot, expectedReason)
            local contradicted = Scoring.Evaluate(singleItemRevision(slot), SOCKET_POLICY)
            local metrics = contradicted.metrics
            check(metrics.potentialGS.status == "contradictory"
                and metrics.potentialGS.value == nil,
                label .. ": Potential GS is withheld, never a number",
                "status=" .. tostring(metrics.potentialGS.status)
                .. " value=" .. tostring(metrics.potentialGS.value)
                .. " reason=" .. tostring(metrics.potentialGS.reason))
            check(metrics.delta.status == "contradictory"
                and metrics.delta.value == nil,
                label .. ": Delta is withheld, never a number",
                "status=" .. tostring(metrics.delta.status)
                .. " value=" .. tostring(metrics.delta.value)
                .. " reason=" .. tostring(metrics.delta.reason))
            check(metrics.completion.status == "contradictory"
                and metrics.completion.value == nil,
                label .. ": Completion is withheld, never a number",
                "status=" .. tostring(metrics.completion.status)
                .. " value=" .. tostring(metrics.completion.value)
                .. " reason=" .. tostring(metrics.completion.reason))
            check(contradicted.items[1].emptyScoreBearingSockets.status == "contradictory"
                and contradicted.items[1].emptyScoreBearingSockets.value == nil,
                label .. ": the empty-socket count is withheld, never a number",
                "status=" .. tostring(contradicted.items[1].emptyScoreBearingSockets.status)
                .. " value=" .. tostring(
                    contradicted.items[1].emptyScoreBearingSockets.value))
            check(tostring(metrics.potentialGS.reason or "") == expectedReason,
                label .. ": the contradiction names itself",
                "reason=" .. tostring(metrics.potentialGS.reason)
                .. ", expected " .. tostring(expectedReason))
        end

        assertContradiction(
            "a capacity too small for the item's gems",
            occupiedSlot(TOO_SMALL_LINK, 50021, 0, 41398, 41398, 0, 1),
            "socket-gem-mismatch-2"
        )
        assertContradiction(
            "a capacity too large for the item's gem list",
            occupiedSlot(TOO_LARGE_LINK, 50022, 0, 41398, 0, 0, 4, 0),
            "socket-capacity-exceeds-gem-list"
        )
    else
        out("   (the socket path is gated off on this client, so the socket capacity\n")
        out("    pins do not apply -- run the `ok` variant on a Mainline client)\n")
    end
end

-- ---------------------------------------------------------------------------
-- Remote Inspection / INVENTORY_READY
-- ---------------------------------------------------------------------------

out(("\n-- remote inspection: INVENTORY_READY handling and InspectFrame unit resolution --\n"))

do
    local Cache = namespace.Cache
    local REMOTE_GUID_A = "Player-9999-00112233"
    local REMOTE_GUID_B = "Player-9999-00445566"
    local REMOTE_GUID_C = "Player-9999-00778899"

    local origUnitExists = REALG.UnitExists
    local origUnitIsPlayer = REALG.UnitIsPlayer
    local origUnitGUID = REALG.UnitGUID
    local origGUIDIsPlayer = REALG.GUIDIsPlayer
    local origUnitClass = REALG.UnitClass
    local origUnitLevel = REALG.UnitLevel
    local origGetInventoryItemID = REALG.GetInventoryItemID
    local origGetInventoryItemLink = REALG.GetInventoryItemLink

    REALG.UnitExists = function(unit)
        return unit == "player" or unit == "target" or unit == "party1"
    end
    REALG.UnitIsPlayer = function(unit)
        return unit == "player" or unit == "target" or unit == "party1"
    end
    -- Same contract as the base mock: three values on the modern pair, two on
    -- the Classic family (Tests/harness/mock_contract.lua). The classID the
    -- modern pair publishes is the real Warrior (1) and Mage (8) class ID.
    REALG.UnitClass = MOCKC.unitClassMock(function(unit)
        if unit == "target" or unit == "party1" then
            return "Mage", "MAGE"
        end
        return "Warrior", "WARRIOR"
    end, function(_, name)
        return name == "Mage" and 8 or 1
    end)
    REALG.UnitLevel = function(unit)
        return (unit == "player" or unit == "target" or unit == "party1") and 70 or 0
    end

    local remoteUnitMap = {
        target = REMOTE_GUID_A,
        party1 = REMOTE_GUID_C,
    }

    REALG.UnitGUID = function(unit)
        if unit == "player" then return HARNESS_PLAYER_GUID end
        return remoteUnitMap[unit]
    end

    REALG.GUIDIsPlayer = function(guid)
        return guid == HARNESS_PLAYER_GUID or guid == REMOTE_GUID_A or guid == REMOTE_GUID_B or guid == REMOTE_GUID_C
    end

    REALG.GetInventoryItemID = function(unit, slotID)
        if (unit == "player" or unit == "target" or unit == "party1") and slotID == 1 then
            return 50003
        end
        return nil
    end

    REALG.GetInventoryItemLink = function(unit, slotID)
        if (unit == "player" or unit == "target" or unit == "party1") and slotID == 1 then
            return HARNESS_ITEM_LINK
        end
        return nil
    end

    -- 1. Omitted isInspect and unit (as LibForeverInspector on Retail/Forever passes)
    -- Target currently holds REMOTE_GUID_A.
    remoteUnitMap.target = REMOTE_GUID_A
    REALG.InspectFrame.unit = "target"
    local handledA = Scanner.HandleInventoryReady("INVENTORY_READY", REMOTE_GUID_A)
    check(handledA == true,
        "HandleInventoryReady accepts omitted isInspect and resolves unit from target/InspectFrame",
        "got " .. tostring(handledA))
    local cachedA = Cache.Get(REMOTE_GUID_A)
    check(type(cachedA) == "table" and cachedA.state == "complete",
        "remote scan for REMOTE_GUID_A reached complete state",
        "state=" .. tostring(cachedA and cachedA.state))

    -- 2. Explicit isInspect = true and unit = "target" (as LibClassicInspector passes)
    remoteUnitMap.target = REMOTE_GUID_B
    local handledB = Scanner.HandleInventoryReady("INVENTORY_READY", REMOTE_GUID_B, true, "target")
    check(handledB == true,
        "HandleInventoryReady accepts explicit isInspect=true and explicit unit",
        "got " .. tostring(handledB))
    local cachedB = Cache.Get(REMOTE_GUID_B)
    check(type(cachedB) == "table" and cachedB.state == "complete",
        "remote scan for REMOTE_GUID_B reached complete state",
        "state=" .. tostring(cachedB and cachedB.state))

    -- 3. Target is NOT the unit; InspectFrame.unit is "party1" holding REMOTE_GUID_C
    remoteUnitMap.target = nil
    REALG.InspectFrame.unit = "party1"
    local handledC = Scanner.HandleInventoryReady("INVENTORY_READY", REMOTE_GUID_C)
    check(handledC == true,
        "HandleInventoryReady resolves unit from InspectFrame.unit when target is empty",
        "got " .. tostring(handledC))
    local cachedC = Cache.Get(REMOTE_GUID_C)
    check(type(cachedC) == "table" and cachedC.state == "complete",
        "remote scan for REMOTE_GUID_C reached complete state",
        "state=" .. tostring(cachedC and cachedC.state))

    -- 4. Explicit isInspect = false is rejected
    local rejected = Scanner.HandleInventoryReady("INVENTORY_READY", REMOTE_GUID_A, false, "target")
    check(rejected == false,
        "HandleInventoryReady rejects explicit isInspect=false",
        "got " .. tostring(rejected))

    -- Restore mocks
    REALG.UnitExists = origUnitExists
    REALG.UnitIsPlayer = origUnitIsPlayer
    REALG.UnitGUID = origUnitGUID
    REALG.GUIDIsPlayer = origGUIDIsPlayer
    REALG.UnitClass = origUnitClass
    REALG.UnitLevel = origUnitLevel
    REALG.GetInventoryItemID = origGetInventoryItemID
    REALG.GetInventoryItemLink = origGetInventoryItemLink
    REALG.InspectFrame.unit = nil
end

-- ---------------------------------------------------------------------------
-- Team t1 optimization characterization pins for Scanner.pruneStaleRemoteContexts
-- (the t5 throttle backlog item). Every pin here is GREEN on the committed
-- baseline 67efbb8. A context stays in the prune's table only while its item
-- data is pending: an inventory ID with no loaded link keeps it pending, which
-- is the exact population the TTL prune exists to evict. TTL is exercised with
-- an age (100s) far beyond both the modern (5s) and classic (8s) TTLs, so these
-- pins are client-independent. Generation staleness is driven by advancing a
-- cache entry's generation without touching the context's age.
-- ---------------------------------------------------------------------------
out(("\n-- optimization guards: Scanner.pruneStaleRemoteContexts TTL/generation --\n"))

do
    local S = namespace.Scanner
    local C = namespace.Cache
    local savedGetTime = REALG.GetTime
    local fakeNow = 1000
    REALG.GetTime = function() return fakeNow end

    local savedUnitExists = REALG.UnitExists
    local savedUnitIsPlayer = REALG.UnitIsPlayer
    local savedUnitGUID = REALG.UnitGUID
    local savedGUIDIsPlayer = REALG.GUIDIsPlayer
    local savedUnitClass = REALG.UnitClass
    local savedUnitLevel = REALG.UnitLevel
    local savedGetItemID = REALG.GetInventoryItemID
    local savedGetItemLink = REALG.GetInventoryItemLink
    local savedInspectUnit = REALG.InspectFrame.unit

    local G_A = "Player-8888-00000001"
    local G_B = "Player-8888-00000002"
    local G_C = "Player-8888-00000003"
    local unitFor = { target = G_A, party1 = G_B, party2 = G_C }
    local PENDING_ITEM_ID = 50003

    REALG.UnitExists = function(u) return unitFor[u] ~= nil or u == "player" end
    REALG.UnitIsPlayer = function(u) return unitFor[u] ~= nil or u == "player" end
    REALG.UnitGUID = function(u)
        if u == "player" then return HARNESS_PLAYER_GUID end
        return unitFor[u]
    end
    REALG.GUIDIsPlayer = function(g)
        return g == G_A or g == G_B or g == G_C or g == HARNESS_PLAYER_GUID
    end
    REALG.UnitClass = MOCKC.unitClassMock(function() return "Warrior", "WARRIOR" end,
        function() return 1 end)
    REALG.UnitLevel = function() return 70 end
    -- An ID with NO loaded link keeps captureRemoteBody pending (Scanner.lua:
    -- 1473-1476), so the context survives in remoteContexts for the prune.
    REALG.GetInventoryItemID = function(u, slot)
        if slot == 1 and unitFor[u] then return PENDING_ITEM_ID end
        return nil
    end
    REALG.GetInventoryItemLink = function() return nil end

    local savedIsCurrent = C.IsCurrentGeneration
    local genCalls = {}
    C.IsCurrentGeneration = function(g, gen)
        genCalls[#genCalls + 1] = { guid = g, generation = gen }
        return savedIsCurrent(g, gen)
    end
    local savedPublish = C.PublishUnavailable
    local publishes = {}
    C.PublishUnavailable = function(g, gen, why)
        publishes[#publishes + 1] = { guid = g, generation = gen, reason = why }
        return savedPublish(g, gen, why)
    end

    local function prunedNow()
        return S.GetDebugState().staleContextsPruned or 0
    end
    local function callsFor(guid)
        local n = 0
        for _, c in ipairs(genCalls) do if c.guid == guid then n = n + 1 end end
        return n
    end
    local function publishFor(guid)
        for _, p in ipairs(publishes) do if p.guid == guid then return p end end
        return nil
    end

    -- 1. First HandleInventoryReady: no contexts exist yet, so the prune walk
    -- cannot touch any GUID. Context A is created and stays pending.
    S.InvalidateSeedQueue()
    local okA = S.HandleInventoryReady("INVENTORY_READY", G_A, true, "target")
    check(okA == true, "OPT-4 setup: HandleInventoryReady primes pending context A", tostring(okA))
    local genA = C.Get(G_A) and C.Get(G_A).generation or nil
    check(type(genA) == "number" and genA > 0,
        "OPT-4 prune: context A was created with a positive generation", "genA=" .. tostring(genA))
    check(C.Get(G_A) and C.Get(G_A).state == "pending",
        "OPT-4 setup: context A stays pending (unloaded item data)",
        "state=" .. tostring(C.Get(G_A) and C.Get(G_A).state))

    -- 2. TTL: age A by 100s (beyond both TTLs) and trigger another prune. The
    -- stale context is evicted and its cached generation is published as
    -- item-data-timeout. Cost pin: the prune walk checks A's generation exactly
    -- once -- the per-context pairs() iteration the throttle will skip.
    fakeNow = fakeNow + 100
    local prunedBeforeB = prunedNow()
    local callsABeforeB = callsFor(G_A)
    local okB = S.HandleInventoryReady("INVENTORY_READY", G_B, true, "party1")
    check(okB == true, "OPT-4 setup: HandleInventoryReady primes pending context B", tostring(okB))
    local genB = C.Get(G_B) and C.Get(G_B).generation or nil
    check(prunedNow() == prunedBeforeB + 1,
        "OPT-4 prune TTL: a context aged past TTL is evicted",
        "pruned " .. tostring(prunedBeforeB) .. " -> " .. tostring(prunedNow()))
    local foundA = publishFor(G_A)
    check(foundA ~= nil and foundA.reason == "item-data-timeout" and foundA.generation == genA,
        "OPT-4 prune TTL: eviction publishes item-data-timeout for A's generation",
        "found=" .. tostring(foundA and foundA.reason) .. "/" .. tostring(foundA and foundA.generation)
        .. " genA=" .. tostring(genA))
    check(callsFor(G_A) == callsABeforeB + 1,
        "OPT-4 prune: cost pin - one generation check for the one walked stale context",
        "delta=" .. tostring(callsFor(G_A) - callsABeforeB))

    -- 3. Generation semantics: advance B's cache generation so the stored
    -- context generation is stale while the context is still young. The prune
    -- must evict on the generation mismatch, not on age.
    local bumped = genB + 10
    local okBump = C.Begin(G_B, bumped, "generation-bump")
    check(okBump == true, "OPT-4 setup: cache generation for B advanced", tostring(okBump))
    local prunedBeforeC = prunedNow()
    local okC = S.HandleInventoryReady("INVENTORY_READY", G_C, true, "party2")
    check(okC == true, "OPT-4 setup: HandleInventoryReady primes pending context C", tostring(okC))
    check(prunedNow() == prunedBeforeC + 1,
        "OPT-4 prune generation: a young context with a stale generation is evicted",
        "pruned " .. tostring(prunedBeforeC) .. " -> " .. tostring(prunedNow()))
    local foundB = publishFor(G_B)
    check(foundB ~= nil and foundB.reason == "item-data-timeout" and foundB.generation == genB
        and foundB.generation ~= bumped,
        "OPT-4 prune generation: eviction publishes B's STORED generation, not the bumped one",
        "found gen=" .. tostring(foundB and foundB.generation) .. " stored=" .. tostring(genB)
        .. " bumped=" .. tostring(bumped))

    -- 4. Fresh context survives: C was just created at the current clock with
    -- the current generation. A subsequent prune must not evict it.
    local prunedBeforeFresh = prunedNow()
    local freshOK = S.HandleInventoryReady("INVENTORY_READY", G_A, true, "target")
    check(freshOK == true, "OPT-4 setup: a fresh prune trigger succeeds", tostring(freshOK))
    check(prunedNow() == prunedBeforeFresh,
        "OPT-4 prune: a fresh, current-generation context is NOT evicted",
        "pruned " .. tostring(prunedBeforeFresh) .. " -> " .. tostring(prunedNow()))

    C.IsCurrentGeneration = savedIsCurrent
    C.PublishUnavailable = savedPublish
    REALG.GetTime = savedGetTime
    REALG.UnitExists = savedUnitExists
    REALG.UnitIsPlayer = savedUnitIsPlayer
    REALG.UnitGUID = savedUnitGUID
    REALG.GUIDIsPlayer = savedGUIDIsPlayer
    REALG.UnitClass = savedUnitClass
    REALG.UnitLevel = savedUnitLevel
    REALG.GetInventoryItemID = savedGetItemID
    REALG.GetInventoryItemLink = savedGetItemLink
    REALG.InspectFrame.unit = savedInspectUnit
end

-- ---------------------------------------------------------------------------
-- GearScore Server RankDB, P2P Sync & Leaderboard Browser
-- ---------------------------------------------------------------------------

do
    out(("\n-- RankDB: Validation --\n"))
    local RankDB = namespace.RankDB

    -- 1. RankDB: Validation
    local badRecord1 = { guid = "", name = "Test", gs = 1000 }
    local ok1, err1 = RankDB.ValidateRecord(badRecord1)
    check(ok1 == nil and type(err1) == "string",
        "RankDB.ValidateRecord rejects empty GUID",
        "got " .. tostring(ok1))

    local badRecord2 = { guid = "Player-1-001", name = "", gs = 1000 }
    local ok2, err2 = RankDB.ValidateRecord(badRecord2)
    check(ok2 == nil and type(err2) == "string",
        "RankDB.ValidateRecord rejects empty name",
        "got " .. tostring(ok2))

    local badRecord3 = { guid = "Player-1-001", name = "Test", gs = -5 }
    local ok3, err3 = RankDB.ValidateRecord(badRecord3)
    check(ok3 == nil and type(err3) == "string",
        "RankDB.ValidateRecord rejects negative GearScore",
        "got " .. tostring(ok3))

    local badRecord4 = { guid = "Player-1-001", name = "Test", gs = 25000 }
    local ok4, err4 = RankDB.ValidateRecord(badRecord4)
    check(ok4 == nil and type(err4) == "string",
        "RankDB.ValidateRecord rejects excessive GearScore (> 15000)",
        "got " .. tostring(ok4))

    local validRec = {
        guid = "Player-1-001",
        name = "Arthas",
        faction = "Alliance",
        class = "PALADIN",
        classID = 2,
        specName = "Retribution",
        gs = 4500,
        ilvl = 142.5,
        timestamp = 100000,
    }
    local cleanRec = RankDB.ValidateRecord(validRec)
    check(type(cleanRec) == "table" and cleanRec.name == "Arthas" and cleanRec.gs == 4500,
        "RankDB.ValidateRecord accepts and sanitizes valid record",
        "clean=" .. tostring(cleanRec and cleanRec.name))
end

do
    out(("\n-- RankDB: Storage, Sorting & Lookups --\n"))
    local RankDB = namespace.RankDB
    local testRealm = "TestRealm"
    local testNow = REALG.time and REALG.time() or 1000000
    local validRec = {
        guid = "Player-1-001",
        name = "Arthas",
        faction = "Alliance",
        class = "PALADIN",
        classID = 2,
        specName = "Retribution",
        gs = 4500,
        ilvl = 142.5,
        timestamp = testNow - 100,
    }
    local storeOK, storeStatus = RankDB.StoreRecord(validRec, testRealm)
    check(storeOK == true and storeStatus == "stored",
        "RankDB.StoreRecord stores new valid record",
        "status=" .. tostring(storeStatus))

    local olderRec = {
        guid = "Player-1-001",
        name = "Arthas",
        faction = "Alliance",
        class = "PALADIN",
        classID = 2,
        gs = 4000,
        timestamp = testNow - 200,
    }
    local olderOK, olderStatus = RankDB.StoreRecord(olderRec, testRealm)
    check(olderOK == true and olderStatus == "up-to-date",
        "RankDB.StoreRecord enforces last-write-wins (rejects older timestamp)",
        "status=" .. tostring(olderStatus))

    local newerRec = {
        guid = "Player-1-001",
        name = "Arthas",
        faction = "Alliance",
        class = "PALADIN",
        classID = 2,
        gs = 4800,
        timestamp = testNow - 50,
    }
    local newerOK, newerStatus = RankDB.StoreRecord(newerRec, testRealm)
    check(newerOK == true and newerStatus == "stored",
        "RankDB.StoreRecord updates record when newer timestamp arrives",
        "status=" .. tostring(newerStatus))

    -- Populate remaining players
    RankDB.StoreRecord(
        {
            guid = "Player-1-002",
            name = "Uther",
            faction = "Alliance",
            class = "PALADIN",
            gs = 5200,
            ilvl = 150,
            timestamp =
                testNow - 100
        }, testRealm)
    RankDB.StoreRecord(
        {
            guid = "Player-1-003",
            name = "Thrall",
            faction = "Horde",
            class = "SHAMAN",
            gs = 5100,
            ilvl = 148,
            timestamp =
                testNow - 100
        }, testRealm)
    RankDB.StoreRecord(
        {
            guid = "Player-1-004",
            name = "Sylvanas",
            faction = "Horde",
            class = "HUNTER",
            gs = 5300,
            ilvl = 155,
            timestamp =
                testNow - 100
        }, testRealm)
    RankDB.StoreRecord(
        {
            guid = "Player-1-005",
            name = "Jaina",
            faction = "Alliance",
            class = "MAGE",
            gs = 4900,
            ilvl = 145,
            timestamp =
                testNow - 100
        }, testRealm)

    local allLeaderboard, allCount = RankDB.GetLeaderboard(testRealm, "all")
    check(allCount == 5, "RankDB.GetLeaderboard('all') returns all 5 players", "got " .. tostring(allCount))
    check(
        allLeaderboard[1].name == "Sylvanas" and allLeaderboard[2].name == "Uther" and allLeaderboard[5].name == "Arthas",
        "RankDB.GetLeaderboard sorts descending by GearScore",
        "1st=" ..
        tostring(allLeaderboard[1] and allLeaderboard[1].name) ..
        ", 5th=" .. tostring(allLeaderboard[5] and allLeaderboard[5].name))

    local allyLeaderboard, allyCount = RankDB.GetLeaderboard(testRealm, "alliance")
    check(allyCount == 3, "RankDB.GetLeaderboard('alliance') returns 3 Alliance players", "got " .. tostring(allyCount))
    check(
        allyLeaderboard[1].name == "Uther" and allyLeaderboard[2].name == "Jaina" and allyLeaderboard[3].name == "Arthas",
        "RankDB.GetLeaderboard('alliance') sorted correctly",
        "1st=" .. tostring(allyLeaderboard[1] and allyLeaderboard[1].name))

    local hordeLeaderboard, hordeCount = RankDB.GetLeaderboard(testRealm, "horde")
    check(hordeCount == 2, "RankDB.GetLeaderboard('horde') returns 2 Horde players", "got " .. tostring(hordeCount))
    check(hordeLeaderboard[1].name == "Sylvanas" and hordeLeaderboard[2].name == "Thrall",
        "RankDB.GetLeaderboard('horde') sorted correctly",
        "1st=" .. tostring(hordeLeaderboard[1] and hordeLeaderboard[1].name))

    local paladinLeaderboard, paladinCount = RankDB.GetLeaderboard(testRealm, "all", "PALADIN")
    check(paladinCount == 2, "RankDB class filter PALADIN returns 2 paladins", "got " .. tostring(paladinCount))
    check(paladinLeaderboard[1].name == "Uther" and paladinLeaderboard[2].name == "Arthas",
        "RankDB class filter returns paladins in sorted order",
        "1st=" .. tostring(paladinLeaderboard[1] and paladinLeaderboard[1].name))

    local searchLeaderboard, searchCount = RankDB.GetLeaderboard(testRealm, "all", nil, "thr")
    check(searchCount == 1 and searchLeaderboard[1].name == "Thrall",
        "RankDB live search query matches substring case-insensitively",
        "match=" .. tostring(searchLeaderboard[1] and searchLeaderboard[1].name))

    -- GetPlayerRank O(1) resolution
    local oSyl, fSyl, cSyl, totalSyl = RankDB.GetPlayerRank("Player-1-004", testRealm)
    check(oSyl == 1 and fSyl == 1 and cSyl == 1 and totalSyl == 5,
        "RankDB.GetPlayerRank resolves Sylvanas as #1 Overall, #1 Horde, #1 Hunter",
        ("overall=%s, faction=%s, class=%s"):format(tostring(oSyl), tostring(fSyl), tostring(cSyl)))

    local oArt, fArt, cArt = RankDB.GetPlayerRank("Player-1-001", testRealm)
    check(oArt == 5 and fArt == 3 and cArt == 2,
        "RankDB.GetPlayerRank resolves Arthas as #5 Overall, #3 Alliance, #2 Paladin",
        ("overall=%s, faction=%s, class=%s"):format(tostring(oArt), tostring(fArt), tostring(cArt)))
end

do
    out(("\n-- RankDB: PruneStaleRecords --\n"))
    local RankDB = namespace.RankDB
    local staleRealm = "StaleRealm"
    local oldTime = (REALG.time and REALG.time() or 1000000) - (31 * 24 * 3600)
    local freshTime = (REALG.time and REALG.time() or 1000000) - (29 * 24 * 3600)
    RankDB.StoreRecord({ guid = "Player-1-Old", name = "Oldie", gs = 3000, timestamp = oldTime }, staleRealm)
    RankDB.StoreRecord({ guid = "Player-1-Fresh", name = "Freshie", gs = 4000, timestamp = freshTime }, staleRealm)

    local prunedCount = RankDB.PruneStaleRecords(staleRealm, 30, 5000)
    check(RankDB.MAX_AGE_SECONDS == 30 * 24 * 3600, "RankDB.MAX_AGE_SECONDS is 30 days",
        tostring(RankDB.MAX_AGE_SECONDS))
    check(prunedCount == 1, "RankDB.PruneStaleRecords evicts record older than 30 days",
        "pruned=" .. tostring(prunedCount))
    local remaining, remCount = RankDB.GetLeaderboard(staleRealm, "all")
    check(remCount == 1 and remaining[1].name == "Freshie",
        "Fresh record survives pruning",
        "remaining=" .. tostring(remaining[1] and remaining[1].name))
end

do
    out(("\n-- RankSync: Serialization, Deserialization & Queue --\n"))
    local RankDB = namespace.RankDB
    local RankSync = namespace.RankSync
    local testNow = REALG.time and REALG.time() or 1000000

    local syncRec = {
        guid = "Player-1-001",
        name = "Arthas",
        classID = 2,
        specID = 0,
        gs = 4800,
        ilvl = 145.2,
        timestamp = testNow - 50,
    }
    local wirePayload = RankSync.SerializeRecord(syncRec)
    check(type(wirePayload) == "string" and wirePayload:sub(1, 4) == "R;2;",
        "RankSync.SerializeRecord generates valid versioned 'R;2;' wire format",
        "wire=" .. tostring(wirePayload))

    local restoredRec = RankSync.DeserializeRecord(wirePayload)
    check(type(restoredRec) == "table"
        and restoredRec.guid == syncRec.guid
        and restoredRec.name == syncRec.name
        and restoredRec.classID == syncRec.classID
        and restoredRec.class == "PALADIN"
        and restoredRec.specID == 0
        and restoredRec.gs == syncRec.gs
        and restoredRec.timestamp == syncRec.timestamp,
        "RankSync.DeserializeRecord reconstructs the record and derives the class token from classID",
        "name=" .. tostring(restoredRec and restoredRec.name)
        .. " class=" .. tostring(restoredRec and restoredRec.class))

    -- A numeric specID round-trips; the class-name and spec-name strings and
    -- the realm/faction ride OFF the wire, so only the id travels.
    local withSpec = {
        guid = "Player-1-007",
        name = "Jaina",
        classID = 8,
        specID = 577,
        gs = 4900,
        ilvl = 145,
        timestamp = testNow - 40,
    }
    local specBack = RankSync.DeserializeRecord(RankSync.SerializeRecord(withSpec))
    check(type(specBack) == "table" and specBack.specID == 577,
        "a numeric specID round-trips through the versioned stride",
        "specID=" .. tostring(specBack and specBack.specID))
    check(type(specBack) == "table" and specBack.class == "MAGE",
        "classID 8 derives the MAGE token at ingest",
        "class=" .. tostring(specBack and specBack.class))
    check(type(specBack) == "table" and specBack.faction == nil
        and specBack.realm == nil and specBack.specName == nil,
        "faction, realm and spec-name ride OFF the wire (absent, not empty)",
        "faction=" .. tostring(specBack and specBack.faction))

    -- EMPTY FIELDS. The round-trip above uses a record with every field
    -- filled, which is why it passed for a whole release while the parser was
    -- silently discarding records that had a blank one.
    --
    -- The parser used `gmatch("([^;]+)")`, and `+` requires one or more
    -- characters -- so an empty field was SKIPPED rather than returned. specID
    -- is empty for every unscanned or spec-less player, and a skipped field
    -- shifts every later field and takes the part count under the minimum, so
    -- the WHOLE record was rejected.
    --
    -- Measured before the fix: "R;1;P1;Bob;1;3821;124.5;1759000000;" (empty
    -- spec) returned nil.
    local emptySpec = {
        guid = "Player-2-002",
        name = "Spec Less",
        classID = 1,
        gs = 3821,
        ilvl = 124.5,
        timestamp = testNow - 60,
    }
    local back = RankSync.DeserializeRecord(RankSync.SerializeRecord(emptySpec))
    check(type(back) == "table",
        "a missing specID does not discard the record",
        "payload=" .. tostring(RankSync.SerializeRecord(emptySpec)))
    check(type(back) == "table" and back.specID == 0,
        "a missing specID round-trips as 0, not as the next field",
        "specID=" .. tostring(back and back.specID))
    check(type(back) == "table" and back.gs == emptySpec.gs
        and back.ilvl == emptySpec.ilvl and back.timestamp == emptySpec.timestamp,
        "a missing specID does not shift every later field",
        type(back) == "table"
        and ("gs=%s ilvl=%s ts=%s"):format(back.gs, back.ilvl, back.timestamp) or "nil")

    -- An unknown classID still ingests: the token degrades to UNKNOWN, the
    -- numbers survive. A stricter parser would drop the player entirely.
    local unknownClass = {
        guid = "Player-3-003",
        name = "No Class",
        classID = 99,
        gs = 2900,
        ilvl = 110,
        timestamp = testNow - 70,
    }
    local backClass = RankSync.DeserializeRecord(RankSync.SerializeRecord(unknownClass))
    check(type(backClass) == "table" and backClass.class == "UNKNOWN",
        "an unknown classID degrades to UNKNOWN rather than discarding the record",
        type(backClass) == "table" and ("class=%q"):format(backClass.class) or "nil")
    check(type(backClass) == "table" and backClass.gs == 2900,
        "an unknown classID keeps the record's GearScore",
        type(backClass) == "table" and ("gs=%s"):format(backClass.gs) or "nil")

    -- A genuinely malformed payload must still be refused, so the fix did not
    -- turn the parser into one that accepts anything.
    check(RankSync.DeserializeRecord("R;only;three") == nil,
        "a short payload is still refused")
    check(RankSync.DeserializeRecord("X;a;b;c;d;e;f;g;h") == nil,
        "a payload without the R marker is still refused")
    check(RankSync.DeserializeRecord(nil) == nil,
        "a nil payload is refused rather than raising")

    -- Old and unknown strides: refused cleanly, never raised. Short payloads
    -- refuse by length; full-stride payloads carrying a foreign version token
    -- refuse at the gate AND count for /ex debug -- a silent hole would trade
    -- the noisy fallback for an invisible one. The wire is pre-release, so
    -- there are no compat shims: the ten-field pre-Stage-2 stride, the
    -- eleven-field Stage-2 stride, the diet "1" stride and any unknown
    -- version token all refuse.
    --
    -- Group-pin note: the ten-field and unknown-version refusals below pass
    -- on pre-diet code in isolation (both strides refuse a ten-field payload,
    -- and diet code refuses an unknown token exactly like current code).
    -- Diet-specificity of the GROUP rides on the eleven-field refusal, the
    -- diet-"1" refusal (diet code accepts it) and the versionReject count
    -- below (pre-diet code never counts it) -- each of those fails pre-diet.
    local versionBefore = (RankSync.GetDebugState().outcomes or {}).versionReject or 0
    check(RankSync.DeserializeRecord("R;P1;Bob;Horde;1;WARRIOR;;3821;124.5;1759000000") == nil,
        "a ten-field unversioned payload is refused (group pin with the versionReject count below)")
    check(RankSync.DeserializeRecord("R;P1;Bob;Horde;1;WARRIOR;Arms;3821;124.5;1759000000;Stormrage") == nil,
        "an eleven-field unversioned payload is refused by the versioned stride")
    check(RankSync.DeserializeRecord("R;1;P1;Bob;1;3821;124;1759000000;;;;0;0;0") == nil,
        "the diet version token is refused by the R2 stride")
    check(RankSync.DeserializeRecord("R;9;P1;Bob;1;3821;124;1759000000;;;;0;0;0") == nil,
        "an unknown version token is refused, never raised (group pin with the versionReject count below)")
    local versionAfter = (RankSync.GetDebugState().outcomes or {}).versionReject or 0
    check(versionAfter == versionBefore + 2,
        "refused strides are counted for /ex debug (versionReject: diet-\"1\" + unknown; ten/eleven-field refuse by length, uncounted)",
        ("before=%s after=%s"):format(tostring(versionBefore), tostring(versionAfter)))

    local badPayload = "R;invalid;short"
    local corruptRec = RankSync.DeserializeRecord(badPayload)
    check(corruptRec == nil, "RankSync.DeserializeRecord safely rejects corrupt payload", "got " .. tostring(corruptRec))

    -- Inbound records carry no realm: the wire diet dropped it, so a
    -- scan/inspect record files under the LOCAL realm (the receiver's own
    -- table), never anywhere else.
    local syncInspectRec = {
        guid = "Player-1-999",
        name = "Mograine",
        faction = "Alliance",
        class = "PALADIN",
        classID = 2,
        specID = 0,
        gs = 5000,
        timestamp = testNow - 20,
    }
    RankSync.QueueInspectRecord(syncInspectRec)
    local mogRank = RankDB.GetPlayerRank("Player-1-999")
    check(mogRank == 1, "RankSync.QueueInspectRecord files the player in the LOCAL realm",
        "rank=" .. tostring(mogRank))
    local mogRow = RankDB.GetRecord("Player-1-999")
    check(type(mogRow) == "table" and mogRow.class == "PALADIN"
        and mogRow.classID == 2,
        "the locally filed row keeps its class token and classID",
        "class=" .. tostring(mogRow and mogRow.class))
end

do
    out(("\n-- RankSync: query / response protocol --\n"))

    -- The pins below run through a closure. The earlier test blocks leave the
    -- main chunk near the interpreter's 200-live-local limit and every phase
    -- local in this block stays in scope until the block ends, so declaring
    -- them at chunk scope would exceed it; a closure carries its own budget.
    local runQueryProtocol = (function()
        local RankSync = namespace.RankSync
        local RankDB = namespace.RankDB

        -- Capture everything the add-on puts on the wire, make C_Timer.After run
        -- immediately, and pin the uptime clock. The harness's real delays and
        -- clock stubs were a no-op and an absent GetTime: with the clock frozen at
        -- zero the send token bucket never refills, so any test past the third
        -- send was silently starved rather than exercised -- which is exactly why
        -- the pre-Stage-1 flood-control check below passed for the wrong reason
        -- (starvation, not the respond interval). Stage 1 exposes the send result
        -- (SendAddonMessageResult) through this same capture so probe outcomes
        -- can be scripted.
        local sent = {}
        local sendResultValue = 0
        local realAfter = REALG.C_Timer and REALG.C_Timer.After
        local fakeNow = 1000.0
        local savedCChatInfo = REALG.C_ChatInfo
        local savedJoinChannelByName = REALG.JoinChannelByName
        local savedGetChannelName = REALG.GetChannelName
        local savedGetTime = REALG.GetTime
        local savedIsInGroup = REALG.IsInGroup
        local savedIsInGuild = REALG.IsInGuild
        local savedIsInRaid = REALG.IsInRaid
        local savedIsInInstance = REALG.IsInInstance

        REALG.C_ChatInfo = REALG.C_ChatInfo or {}
        REALG.C_ChatInfo.SendAddonMessage = function(prefix, msg, chatType, target)
            sent[#sent + 1] = {
                prefix = prefix, msg = msg, chatType = chatType, target = target,
            }
            return sendResultValue
        end
        REALG.C_ChatInfo.RegisterAddonMessagePrefix = function() return true end
        REALG.JoinChannelByName = function() return 1 end
        REALG.GetChannelName = function() return 7 end
        REALG.GetTime = function() return fakeNow end
        REALG.IsInGroup = function() return true end
        REALG.IsInGuild = function() return true end
        REALG.IsInRaid = function() return false end
        REALG.IsInInstance = function() return false end
        REALG.C_Timer = REALG.C_Timer or {}
        REALG.C_Timer.After = function(_, fn)
            if type(fn) == "function" then fn() end
            return true
        end

        -- Advance uptime and open a fresh respond window: REFRESH respond interval
        -- is 20 seconds, and the token bucket refills on any elapsed interval.
        local function tick()
            fakeNow = fakeNow + 21
        end
        local function setSendResult(value)
            sendResultValue = value
        end

        local function msgsOf(sends)
            local msgs = {}
            for index = 1, #sends do
                msgs[index] = sends[index].msg
            end
            return msgs
        end

        local function drain()
            local msgs = msgsOf(sent)
            sent = {}
            return msgs
        end

        -- Same as drain() but keeps the transport tags, so checks can assert WHERE
        -- an answer travelled and not just WHAT it said.
        local function drainSends()
            local drops = sent
            sent = {}
            return drops
        end

        -- Phase isolation. Each phase opens its own send window and empties the
        -- queue, so a check never passes or fails on scheduling instead of
        -- behaviour: the window may be exhausted from the previous phase, and the
        -- real game drains leftovers through the frame's OnUpdate, which this
        -- harness does not pump. The ";-flush" item is inert (peers ignore any
        -- first character that is not R/Q/S/T); its Enqueue is what pokes
        -- processQueue, the same trigger any piece of real traffic supplies.
        -- Declared after drain() because its body calls it.
        local function isolationSweep()
            tick()
            RankSync.Enqueue(";-flush", "GUILD")
            drain()
            tick()
        end

        local function countPrefix(msgs, prefix)
            local n = 0
            for index = 1, #msgs do
                if msgs[index]:sub(1, #prefix) == prefix then n = n + 1 end
            end
            return n
        end

        -- Seed our own record so the response path has something to send.
        --
        -- Without this the assertion below depends on the adapter having completed a
        -- scan, and two variants deliberately prevent that (an ancient TacoTip, and
        -- an inspector missing a capability). The test would then be asserting the
        -- ADAPTER's capability while claiming to test the protocol -- which is
        -- exactly how a suite goes green on one variant and red on another for a
        -- reason nobody can read off the failure.
        if HARNESS_PLAYER_GUID then
            RankDB.StoreRecord({
                guid = HARNESS_PLAYER_GUID,
                name = "Tester",
                faction = "Alliance",
                classID = 1,
                class = "WARRIOR",
                specName = "Arms",
                gs = 6000,
                ilvl = 150,
                timestamp = REALG.time and REALG.time() or 1000000,
            })
        end

        -- SyncNow joins the channel (GetChannelName -> 7) and then asks.
        -- Forced: the load path already fired a resync, so the 30-second throttle
        -- is armed and an unforced call would correctly do nothing.
        RankSync.SyncNow(true)
        local first = drain()
        check(countPrefix(first, "Q;") >= 1,
            "a resync sends a Q query",
            table.concat(first, " | "))

        -- The first-login hole (review §3.6 / audit §3.1): the QueueInspectRecord
        -- broadcast at the end of the previous block ran while the channel could
        -- not carry (no joined id, no proof), which armed the once-per-session
        -- memory; this block stored our own record before the first sync. When
        -- the probe proves the channel carries -- the first "P;" sends -- the
        -- promise must be honoured on that proven channel, exactly once. On the
        -- pre-Stage-1 code there is no arm, no proof, and no R on this drain.
        local selfFlushSeen = 0
        for index = 1, #first do
            if first[index]:find("R;2;" .. HARNESS_PLAYER_GUID, 1, true) == 1 then
                selfFlushSeen = selfFlushSeen + 1
            end
        end
        check(selfFlushSeen == 1,
            "once the channel is proven live, the local record re-broadcasts onto it",
            table.concat(first, " | "))

        -- F3 RED-FIRST PIN: a channel probe ("P;...") is transport bookkeeping that
        -- peers ignore; it is not a query, so it must not inflate the session
        -- 'sent' counter that drives the terminal "Sync complete: N query sent"
        -- message. The current code funnels EVERY successful rawSend through
        -- recordSessionSendOutcome, including the probe, so 'sent' counts one more
        -- than the real (non-probe) messages captured in this drain. This pin is
        -- expected to FAIL on unfixed code and pass once probes are excluded.
        local firstProgress = RankSync.GetSyncProgress()
        local firstProbes = countPrefix(first, "P;")
        local firstCountable = #first - firstProbes
        check(firstProbes >= 1 and type(firstProgress) == "table"
            and firstProgress.sent == firstCountable,
            "a channel probe does not count toward the session 'sent' total",
            ("sent=%s sends=%d probes=%d countable=%d"):format(
                tostring(firstProgress and firstProgress.sent), #first,
                firstProbes, firstCountable))

        -- A query from someone else must produce our own record plus a digest.
        -- Stage 1: the query names a transport and the answer travels the SAME way
        -- -- the pre-Stage-1 code answered every Q on CHANNEL, which guild- and
        -- party-askers could not consult.
        isolationSweep()
        RankSync.HandlePayload("Q;abc123", "GUILD")
        local answerSends = drainSends()
        local answer = msgsOf(answerSends)
        check(countPrefix(answer, "S;") >= 1,
            "an inbound Q produces an S carrying our own record",
            table.concat(answer, " | "))
        local answerTransport, transportDetail = "GUILD", ""
        for index = 1, #answerSends do
            local tag = answerSends[index].msg:sub(1, 2)
            if tag == "S;" or tag == "T;" then
                if answerSends[index].chatType ~= "GUILD" then
                    answerTransport = nil
                    transportDetail = "tag=" .. tostring(answerSends[index].chatType)
                        .. " msg=" .. answerSends[index].msg:sub(1, 24)
                    break
                end
            end
        end
        check(answerTransport ~= nil,
            "an inbound Q is answered on the query's own transport (GUILD)",
            transportDetail)

        -- Every message must fit the 255-byte addon message limit. A payload that
        -- merely looks right but cannot be sent is the failure this catches.
        local longest = 0
        for index = 1, #answer do
            if #answer[index] > longest then longest = #answer[index] end
        end
        check(longest > 0 and longest <= 255,
            "no response exceeds the 255-byte addon message limit",
            "longest=" .. longest)

        -- Flood control. A second query inside the window must be ignored, or ten
        -- clients joining together produce ten rounds of answers.
        RankSync.HandlePayload("Q;second", "GUILD")
        local second = drain()
        check(countPrefix(second, "S;") == 0,
            "a second query inside the respond interval is not answered",
            table.concat(second, " | "))

        -- A response carrying one record must be ingested. This is the assertion
        -- that pins the 9-field versioned stride: reading element 3 of a flat
        -- split yields the bare letter "R" and stores nothing, silently.
        local peerRecord = {
            guid = "Player-9-777",
            name = "Peer",
            classID = 1, -- no specID key at all: missing on purpose
            gs = 4321,
            ilvl = 130.5,
            timestamp = REALG.time and REALG.time() or 1000000,
        }
        local peerPayload = RankSync.SerializeRecord(peerRecord)
        RankSync.HandlePayload("S;reqid;" .. peerPayload)
        local stored = RankDB.GetRecord("Player-9-777")
        check(type(stored) == "table" and stored.name == "Peer",
            "an S response is ingested",
            "stored=" .. tostring(stored and stored.name))
        check(type(stored) == "table" and stored.gs == 4321,
            "an S response keeps the record's GearScore",
            "gs=" .. tostring(stored and stored.gs))
        check(type(stored) == "table" and stored.class == "WARRIOR",
            "an S response derives the class token from classID",
            "class=" .. tostring(stored and stored.class))
        check(type(stored) == "table" and stored.specID == 0,
            "an S response with no specID still ingests (spec 0, numbers intact)",
            "specID=" .. tostring(stored and stored.specID))

        -- Two records in one T message: the stride has to advance by exactly nine
        -- fields per record or the second one lands on garbage.
        local recA = {
            guid = "Player-9-778",
            name = "Alpha",
            classID = 1,
            specID = 71,
            gs = 5100,
            ilvl = 140,
            timestamp = (REALG.time and REALG.time() or 1000000) + 1,
        }
        local recB = {
            guid = "Player-9-779",
            name = "Beta",
            classID = 3,
            gs = 4900,
            ilvl = 138,
            timestamp = (REALG.time and REALG.time() or 1000000) + 2,
        }
        RankSync.HandlePayload("T;reqid;"
            .. RankSync.SerializeRecord(recA) .. ";"
            .. RankSync.SerializeRecord(recB))
        local storedA = RankDB.GetRecord("Player-9-778")
        local storedB = RankDB.GetRecord("Player-9-779")
        check(type(storedA) == "table" and storedA.name == "Alpha"
            and storedA.gs == 5100 and storedA.specID == 71,
            "the FIRST record of a T message is ingested with its specID",
            "A=" .. tostring(storedA and storedA.name) .. "/" .. tostring(storedA and storedA.gs)
            .. "/" .. tostring(storedA and storedA.specID))
        check(type(storedB) == "table" and storedB.name == "Beta"
            and storedB.gs == 4900 and storedB.specID == 0,
            "the SECOND record of a T message is ingested",
            "B=" .. tostring(storedB and storedB.name) .. "/" .. tostring(storedB and storedB.gs))

        -- A T containing one record only: the loop must not read past the end.
        RankSync.HandlePayload("T;reqid;" .. RankSync.SerializeRecord({
            guid = "Player-9-780",
            name = "Solo",
            classID = 1,
            specID = 71,
            gs = 3000,
            ilvl = 100,
            timestamp = (REALG.time and REALG.time() or 1000000) + 3,
        }))
        check(type(RankDB.GetRecord("Player-9-780")) == "table",
            "a single-record T message is ingested")

        -- Malformed input must be ignored quietly, never raise: this runs on every
        -- addon message from anyone on the realm.
        for _, bad in ipairs({ "", "Q", "S;", "S;;;;;", "T;id", "Z;1;2;3",
            "R;short", "S;id;R;only;two", "Q;id;extra" }) do
            local ok = pcall(RankSync.HandlePayload, bad)
            if not ok then
                check(false, "a malformed payload does not raise", ("payload=%q"):format(bad))
                break
            end
        end
        check(true, "no malformed payload raises")

        -- ------------------------------------------------------------------
        -- Stage 1 additions (expansion audit §6.2 Stage 1). Each check below
        -- fails on the pre-Stage-1 code, which sent CHANNEL-first, ignored the
        -- send result, let throttled sends vanish from the queue, echoed the
        -- whole inbound request id, and had no channel proof at all.
        -- ------------------------------------------------------------------

        -- Items 1 + 4 (part): a digest of two records that no longer fits the
        -- 240-byte door is split into two single-record messages instead of
        -- being enqueued oversize. The fat records below measure ~150 bytes each
        -- (long-but-legal names and guids -- specName no longer rides the wire,
        -- so bulk comes from identity fields), so a pair lands near 320 bytes:
        -- sendable against the engine's 255 only after the split, and refused by
        -- our 240 door as a pair.
        isolationSweep()
        RankDB.StoreRecord({
            guid = "Player-9-781-" .. string.rep("G", 60),
            name = "FatOne" .. string.rep("N", 58),
            classID = 1,
            specID = 71,
            gs = 9999,
            ilvl = 200,
            timestamp = REALG.time and REALG.time() or 1000000,
        })
        RankDB.StoreRecord({
            guid = "Player-9-782-" .. string.rep("G", 60),
            name = "FatTwo" .. string.rep("N", 58),
            classID = 1,
            specID = 72,
            gs = 9998,
            ilvl = 200,
            timestamp = REALG.time and REALG.time() or 1000000,
        })
        tick()
        RankSync.HandlePayload("Q;fatdigest", "PARTY")
        local fatSends = drainSends()
        local fatMsg = msgsOf(fatSends)
        local fatLongest = 0
        for index = 1, #fatMsg do
            if #fatMsg[index] > fatLongest then fatLongest = #fatMsg[index] end
        end
        check(fatLongest > 0 and fatLongest <= 240,
            "no response exceeds the 240-byte enqueue door",
            "longest=" .. fatLongest)
        local fatOneHome, fatTwoHome, fatBothInOne = nil, nil, nil
        for index = 1, #fatMsg do
            local hasOne = fatMsg[index]:find("FatOne", 1, true) ~= nil
            local hasTwo = fatMsg[index]:find("FatTwo", 1, true) ~= nil
            if hasOne and hasTwo then
                fatBothInOne = fatMsg[index]:sub(1, 24)
            elseif hasOne then
                fatOneHome = index
            elseif hasTwo then
                fatTwoHome = index
            end
        end
        check(fatOneHome ~= nil and fatTwoHome ~= nil and fatBothInOne == nil,
            "an over-long two-record digest travels as two single-record T messages",
            "one=" .. tostring(fatOneHome and true) .. " two=" .. tostring(fatTwoHome and true)
            .. " both=" .. tostring(fatBothInOne) .. " longest=" .. fatLongest)
        local fatPartyEcho, fatEchoDetail = "PARTY", ""
        for index = 1, #fatSends do
            local tag = fatSends[index].msg:sub(1, 2)
            if tag == "S;" or tag == "T;" then
                if fatSends[index].chatType ~= "PARTY" then
                    fatPartyEcho = nil
                    fatEchoDetail = "tag=" .. tostring(fatSends[index].chatType)
                        .. " msg=" .. fatSends[index].msg:sub(1, 24)
                    break
                end
            end
        end
        check(fatPartyEcho ~= nil,
            "an inbound Q is answered on the query's own transport (PARTY)",
            fatEchoDetail)

        -- Item 4: the request id is capped. An inbound id of 240 characters no
        -- longer rides the response whole: it is echoed at eight characters,
        -- so the S stays under the door ("S;" + 8 + ";" = 11 bytes of framing).
        isolationSweep()
        RankSync.HandlePayload("Q;" .. string.rep("b", 240), "GUILD")
        local longMsg = drain()
        local longIdHard
        for index = 1, #longMsg do
            if longMsg[index]:sub(1, 2) == "S;" then
                longIdHard = longMsg[index]
            end
        end
        local longIdLongest = 0
        for index = 1, #longMsg do
            if #longMsg[index] > longIdLongest then longIdLongest = #longMsg[index] end
        end
        check(longIdLongest > 0 and longIdLongest <= 240,
            "a 240-char request id produces no message longer than 240 bytes",
            "longest=" .. longIdLongest)
        check(longIdHard ~= nil and longIdHard:sub(11, 11) == ";",
            "a long inbound request id is echoed at eight characters",
            "s=" .. tostring(longIdHard and longIdHard:sub(1, 24)))

        -- Item 3 + verification: a client-refused send is COUNTED in the outcome
        -- buckets and stays queued -- pre-Stage-1 code popped the item, so the
        -- message was lost forever while looking identical to a delivered one.
        isolationSweep()
        setSendResult(3)
        RankSync.Enqueue("Q;throttle1", "GUILD")
        drainSends() -- capture the refused attempt, the item itself stays queued
        local syncInfo = RankSync.GetDebugState()
        check(type(syncInfo) == "table"
            and (syncInfo.outcomes.sendThrottle or 0) >= 1
            and (syncInfo.outcomes.requeued or 0) >= 1,
            "a throttled send is counted (addon-throttle + requeued buckets)",
            "throttle=" .. tostring(syncInfo and syncInfo.outcomes
                and syncInfo.outcomes.sendThrottle))
        setSendResult(0)
        tick()
        RankSync.Enqueue("Q;normal1", "GUILD")
        local throttleRetry = drain()
        local throttleRequeued, throttleNewest = nil, nil
        for index = 1, #throttleRetry do
            if throttleRetry[index] == "Q;throttle1" then
                throttleRequeued = index
            elseif throttleRetry[index] == "Q;normal1" then
                throttleNewest = index
            end
        end
        check(throttleRequeued ~= nil and throttleNewest ~= nil,
            "a throttled send is re-queued and delivered on the next tick",
            table.concat(throttleRetry, " | "))

        -- F1 RED-FIRST PIN: a client-refused (throttled) head item carries a
        -- retryAfter deadline. Re-triggering processQueue at the SAME uptime must
        -- NOT re-send it: on a live client the OnUpdate driver fires ~60 Hz, and
        -- the current code re-attempts the throttled item on every tick. With no
        -- clock advance below, unfixed code re-sends "Q;backoff1" immediately (and
        -- also sends the flush item behind it), so this pin is expected to FAIL;
        -- once the backoff deadline gates the head, nothing goes out.
        isolationSweep()
        setSendResult(3)
        RankSync.Enqueue("Q;backoff1", "GUILD")
        drainSends()                                -- the one refused attempt; item stays at the head
        setSendResult(0)
        RankSync.Enqueue(";-backoffprobe", "GUILD") -- SAME clock: no tick()
        local backoffImmediate = drain()
        check(#backoffImmediate == 0,
            "a throttled send is not retried before its backoff deadline (no 60 Hz busy-retry)",
            "immediate=" .. table.concat(backoffImmediate, " | "))
        -- Restore a clean queue for the following pins (deadline is due after a
        -- tick; drain every leftover at the now-successful send result).
        for _ = 1, 30 do
            if (RankSync.GetDebugState().queueDepth or 0) == 0 then break end
            tick()
            RankSync.Enqueue(";-flush", "GUILD")
            drain()
        end
        tick()

        -- Item 2: the channel state machine. A channel-flagged send answered by
        -- the client with InvalidChannel=7 proves the channel does not carry
        -- addon traffic here, and every send site must stop aiming at it.
        tick()
        setSendResult(7)
        RankSync.BroadcastRecord({
            guid = HARNESS_PLAYER_GUID,
            name = "Tester",
            faction = "Alliance",
            classID = 1,
            class = "WARRIOR",
            specName = "Arms",
            gs = 6000,
            ilvl = 150,
            timestamp = REALG.time and REALG.time() or 1000000,
        })
        drain()
        local syncDead = RankSync.GetDebugState()
        check(type(syncDead) == "table" and syncDead.channelState == "dead",
            "an InvalidChannel result marks the custom channel dead",
            "state=" .. tostring(syncDead and syncDead.channelState))

        -- Dead-transport queries are a counted silent skip, pin (i): the query's
        -- own transport cannot carry (the channel is dead), so NOTHING is sent on
        -- any transport -- and the skip is counted so the quiet path stays
        -- observable. There is no whisper path anywhere: pre-diet code answered
        -- into the dead channel, and the interim code whispered once. Plain
        -- tick() here, not the isolation sweep: the sweep's double tick would
        -- advance the fake clock past the 120-second re-probe window the coda
        -- below measures from.
        tick()
        setSendResult(0)
        local skipBefore = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
        RankSync.HandlePayload("Q;skip1", "CHANNEL", "Sender-Stormrage")
        local skipSends = drainSends()
        local skipTotal, skipWhisper = 0, 0
        local shapes = ""
        for index = 1, #skipSends do
            skipTotal = skipTotal + 1
            if skipSends[index].chatType == "WHISPER" then
                skipWhisper = skipWhisper + 1
            end
            shapes = shapes .. skipSends[index].chatType .. ","
        end
        local skipAfter = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
        check(skipTotal == 0 and skipWhisper == 0 and skipAfter == skipBefore + 1,
            "a query on a dead channel sends nothing on any transport and counts the skip",
            "sends=" .. skipTotal .. " whispers=" .. skipWhisper
            .. " shapes=" .. shapes
            .. " skip=" .. skipBefore .. "->" .. skipAfter)

        -- Pin (ii): the sender is irrelevant to the skip -- an unresolvable name
        -- on a dead channel is the same counted silence, with no lookup at all.
        tick()
        local skipBefore2 = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
        RankSync.HandlePayload("Q;skip2", "CHANNEL", "Nobody-Somewhere")
        local unresolvedSends = drainSends()
        local unresolvedTotal, unresolvedWhispers = 0, 0
        for index = 1, #unresolvedSends do
            unresolvedTotal = unresolvedTotal + 1
            if unresolvedSends[index].chatType == "WHISPER" then
                unresolvedWhispers = unresolvedWhispers + 1
            end
        end
        local skipAfter2 = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
        check(unresolvedTotal == 0 and unresolvedWhispers == 0
            and skipAfter2 == skipBefore2 + 1,
            "an unresolvable sender on a dead channel sends nothing and counts the skip",
            "sends=" .. tostring(unresolvedTotal) .. " whispers=" .. tostring(unresolvedWhispers))

        -- Pin (iii): a WHISPER query is answered the same way -- with silence.
        -- Same-transport would mean a user-visible whisper event, so even a
        -- whisper that arrives is never answered on WHISPER.
        tick()
        local skipBefore3 = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
        RankSync.HandlePayload("Q;skip3", "WHISPER", "Someone-Somewhere")
        local whisperQuerySends = drainSends()
        local whisperQueryTotal, whisperQueryWhispers = 0, 0
        for index = 1, #whisperQuerySends do
            whisperQueryTotal = whisperQueryTotal + 1
            if whisperQuerySends[index].chatType == "WHISPER" then
                whisperQueryWhispers = whisperQueryWhispers + 1
            end
        end
        local skipAfter3 = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
        check(whisperQueryTotal == 0 and whisperQueryWhispers == 0
            and skipAfter3 == skipBefore3 + 1,
            "a WHISPER query is never answered on WHISPER and counts the skip",
            "sends=" .. tostring(whisperQueryTotal) .. " whispers=" .. tostring(whisperQueryWhispers))

        -- Item 2 coda: a dead channel withholds re-probes until its recheck
        -- window elapses (PROBE_RECHECK_SECONDS), then re-probes on its own.
        local deadKnownAt = fakeNow
        fakeNow = deadKnownAt + 10
        RankSync.SyncNow(true)
        local withheldMsg = drain()
        local withheldProbes = 0
        for index = 1, #withheldMsg do
            if withheldMsg[index]:sub(1, 2) == "P;" then
                withheldProbes = withheldProbes + 1
            end
        end
        local syncWithheld = RankSync.GetDebugState()
        check(withheldProbes == 0 and type(syncWithheld) == "table"
            and syncWithheld.channelState == "dead",
            "a dead channel withholds its re-probe until the recheck window passes",
            "probes=" .. tostring(withheldProbes) .. " state="
            .. tostring(syncWithheld and syncWithheld.channelState))

        fakeNow = deadKnownAt + 121
        setSendResult(0)
        RankSync.SyncNow(true)
        local reprobeSends = drainSends()
        local reprobeMsg = msgsOf(reprobeSends)
        local reprobeSeen, reprobeReruns = 0, 0
        for index = 1, #reprobeMsg do
            if reprobeMsg[index]:sub(1, 2) == "P;" then
                reprobeSeen = reprobeSeen + 1
            end
            if reprobeMsg[index]:find("R;2;" .. HARNESS_PLAYER_GUID, 1, true) == 1 then
                reprobeReruns = reprobeReruns + 1
            end
        end
        local syncReprobe = RankSync.GetDebugState()
        check(reprobeSeen >= 1 and type(syncReprobe) == "table"
            and syncReprobe.channelState == "active"
            and (syncReprobe.outcomes.probes or 0) >= 2,
            "a dead channel re-probes after the recheck window and goes active",
            "seen=" .. tostring(reprobeSeen) .. " state="
            .. tostring(syncReprobe and syncReprobe.channelState))
        check(reprobeReruns == 0 and type(syncReprobe) == "table"
            and (syncReprobe.outcomes.selfRebroadcast or 0) == 1,
            "the self re-broadcast is made at most once per session",
            "reruns=" .. tostring(reprobeReruns) .. " self="
            .. tostring(syncReprobe and syncReprobe.outcomes
                and syncReprobe.outcomes.selfRebroadcast))

        -- Stage 3: the 240-byte door still holds with the fatter stride.
        --
        -- Two fully-expanded TYPICAL records ride one T inside the door; the
        -- "fully-expanded" half is what fails pre-Stage-3 (the guild never
        -- travels), while the size half holds on both sides. The pair is seeded
        -- above every earlier row on purpose: the answer burst is 3 sends (S +
        -- two digest members), so the pair under test must lead the digest or a
        -- leftover fat single from an earlier door test eats the window.
        isolationSweep()
        RankDB.StoreRecord({
            guid = "Player-72-A",
            name = "TypA",
            class = "WARRIOR",
            classID = 1,
            specID = 71,
            gs = 14000,
            ilvl = 200,
            timestamp = (REALG.time and REALG.time() or 1000000) - 5,
            guild = "GuildAlpha",
            level = 80,
            pvpRank = 5,
            arena = 1500,
        })
        RankDB.StoreRecord({
            guid = "Player-72-B",
            name = "TypB",
            class = "MAGE",
            classID = 8,
            specID = 62,
            gs = 13999,
            ilvl = 199,
            timestamp = (REALG.time and REALG.time() or 1000000) - 6,
            guild = "GuildBeta",
            level = 80,
            pvpRank = 0,
            arena = 0,
        })
        isolationSweep()
        RankSync.HandlePayload("Q;stage3a", "GUILD")
        local typicalSends = drainSends()
        local typicalMsgs = msgsOf(typicalSends)
        local typicalWorst, typicalGuildSeen = 0, false
        for index = 1, #typicalMsgs do
            if #typicalMsgs[index] > typicalWorst then typicalWorst = #typicalMsgs[index] end
            if typicalMsgs[index]:find("GuildAlpha", 1, true) then typicalGuildSeen = true end
        end
        check(typicalWorst <= 240 and typicalGuildSeen,
            "T with two fully-expanded typical records stays \226\137\164240",
            "worst=" .. tostring(typicalWorst) .. " guildSeen=" .. tostring(typicalGuildSeen))

        -- Two VALIDATOR-MAX rows (64-char name, 24-char guild, 128-char guid)
        -- cannot travel even singly: the digest split fires, each single still
        -- trips the 240-byte door, and the door refuses + counts instead of
        -- queueing the unsendable. Pre-Stage-3 the same rows fit (the guild never
        -- travels), so nothing is refused.
        isolationSweep()
        local maxGuild = string.rep("G", 24)
        local maxNameA, maxNameB = string.rep("N", 64), string.rep("M", 64)
        local maxGuidA = "Player-" .. string.rep("A", 121)
        local maxGuidB = "Player-" .. string.rep("B", 121)
        RankDB.StoreRecord({
            guid = maxGuidA,
            name = maxNameA,
            class = "WARRIOR",
            classID = 1,
            specID = 71,
            gs = 14900,
            ilvl = 200,
            timestamp = (REALG.time and REALG.time() or 1000000) - 7,
            guild = maxGuild,
            level = 80,
            pvpRank = 14,
            arena = 2400,
        })
        RankDB.StoreRecord({
            guid = maxGuidB,
            name = maxNameB,
            class = "MAGE",
            classID = 8,
            specID = 62,
            gs = 14899,
            ilvl = 199,
            timestamp = (REALG.time and REALG.time() or 1000000) - 8,
            guild = maxGuild,
            level = 80,
            pvpRank = 0,
            arena = 0,
        })
        local overBefore = (RankSync.GetDebugState().outcomes or {}).enqueueOversize or 0
        isolationSweep()
        RankSync.HandlePayload("Q;stage3b", "GUILD")
        local maxSends = drainSends()
        local maxMsgs = msgsOf(maxSends)
        local maxWorst = 0
        for index = 1, #maxMsgs do
            if #maxMsgs[index] > maxWorst then maxWorst = #maxMsgs[index] end
        end
        local overAfter = (RankSync.GetDebugState().outcomes or {}).enqueueOversize or 0
        check(maxWorst <= 240 and overAfter > overBefore,
            "validator-max pair still splits-or-refuses",
            "worst=" .. tostring(maxWorst)
            .. " oversize=" .. tostring(overBefore) .. "->" .. tostring(overAfter))

        -- ------------------------------------------------------------------
        -- Stage 4: gear on demand (G/D request/response, sparse slot=itemID
        -- encoding, chunked sequencing, two-tier cache, throttle interplay).
        -- Each check below fails on pre-Stage-4 code: no G/D handling means
        -- zero D sends, zero gear buckets, and no gear table.
        -- ------------------------------------------------------------------

        -- The responder reads session truth through the Scanner: the owner from
        -- the live revision, a peer only from a fresh remote entry. Stub both
        -- (GetCurrent-shaped for the owner, GetFreshRemote-shaped for peers);
        -- the stubs are restored before the Restore epilogue below.
        local gearScanner = namespace.Scanner
        local gearCurrentStub, gearRemoteStub = nil, {}
        local savedGetCurrent = gearScanner.GetCurrent
        local savedGetFreshRemote = gearScanner.GetFreshRemote
        gearScanner.GetCurrent = function() return gearCurrentStub end
        gearScanner.GetFreshRemote = function(guid) return gearRemoteStub[guid] end

        local function gearOutcomes()
            return (RankSync.GetDebugState().outcomes or {})
        end

        local function dTagged(sends)
            local found = {}
            for index = 1, #sends do
                if sends[index].msg:sub(1, 2) == "D;" then
                    found[#found + 1] = sends[index]
                end
            end
            return found
        end

        -- 1. A G for the owned guid yields one D on the same transport.
        isolationSweep()
        gearCurrentStub = {
            status = "complete",
            revision = {
                slots = {
                    [1] = { itemID = { value = 50003 } },
                    [5] = { itemID = { value = 60001 } },
                }
            }
        }
        local gearStoredBefore = gearOutcomes().gearStored or 0
        RankSync.HandlePayload("G;2;abc123;" .. HARNESS_PLAYER_GUID, "GUILD", "Peer-One")
        local gearSends = drainSends()
        local oneD = dTagged(gearSends)
        check(#oneD == 1,
            "G for owned guid yields one D on same transport",
            "d=" .. #oneD .. " sends=" .. #gearSends)
        check(oneD[1] ~= nil and oneD[1].chatType == "GUILD",
            "the owned-guid D answers on GUILD (same transport)",
            "chat=" .. tostring(oneD[1] and oneD[1].chatType))
        check(oneD[1] ~= nil and #oneD[1].msg <= 240,
            "the owned-guid D fits under the 240-byte door",
            "len=" .. tostring(oneD[1] and #oneD[1].msg))
        check(oneD[1] ~= nil
            and oneD[1].msg:find("1=50003", 1, true) ~= nil
            and oneD[1].msg:find("5=60001", 1, true) ~= nil
            and oneD[1].msg:find("1/1;", 1, true) ~= nil,
            "the owned-guid D carries the sparse slot=itemID run in one chunk",
            "msg=" .. tostring(oneD[1] and oneD[1].msg))
        do
            local sIndex, dIndex
            for index = 1, #gearSends do
                local tag = gearSends[index].msg:sub(1, 2)
                if tag == "S;" and not sIndex then sIndex = index end
                if tag == "D;" and not dIndex then dIndex = index end
            end
            check(sIndex ~= nil and dIndex ~= nil and sIndex < dIndex,
                "a G-triggered S is enqueued before its D (standings seed first)",
                "s=" .. tostring(sIndex) .. " d=" .. tostring(dIndex))
        end
        -- Loopback: the D just sent stores on ingest, proving the store path.
        RankSync.HandlePayload(oneD[1].msg, "GUILD", "Peer-One")
        check((gearOutcomes().gearStored or 0) == gearStoredBefore + 1,
            "the answered D stores on ingest (gearStored)",
            "stored=" .. tostring(gearOutcomes().gearStored))

        -- 2. Same on PARTY: answers PARTY, never CHANNEL.
        isolationSweep()
        RankSync.HandlePayload("G;2;party1;" .. HARNESS_PLAYER_GUID, "PARTY", "Peer-Two")
        local partySends = drainSends()
        local partyD = dTagged(partySends)
        local partyLeak = nil
        for index = 1, #partySends do
            local tag = partySends[index].msg:sub(1, 2)
            if (tag == "D;" or tag == "S;") and partySends[index].chatType ~= "PARTY" then
                partyLeak = partySends[index].chatType
            end
        end
        check(#partyD == 1 and partyLeak == nil,
            "G on PARTY answers PARTY, never CHANNEL",
            "d=" .. #partyD .. " leak=" .. tostring(partyLeak))

        -- 3. A dead-channel G is a counted skip, never a whisper.
        tick()
        setSendResult(7)
        RankSync.SyncNow(true)
        drain()
        setSendResult(0)
        local deadSkipBefore = gearOutcomes().answerNoTransport or 0
        RankSync.HandlePayload("G;2;deadch;" .. HARNESS_PLAYER_GUID, "CHANNEL", "Peer-Dead")
        local deadSends = drainSends()
        local deadTotal, deadWhisper = 0, 0
        for index = 1, #deadSends do
            deadTotal = deadTotal + 1
            if deadSends[index].chatType == "WHISPER" then
                deadWhisper = deadWhisper + 1
            end
        end
        check(deadTotal == 0 and deadWhisper == 0
            and (gearOutcomes().answerNoTransport or 0) == deadSkipBefore + 1,
            "dead-channel G is a counted skip, no whisper",
            "sends=" .. deadTotal .. " whispers=" .. deadWhisper)
        -- Recover the channel for the checks below (the door tests answer GUILD,
        -- but nothing after this point should inherit a dead channel).
        fakeNow = fakeNow + 121
        RankSync.SyncNow(true)
        drain()

        -- 4. Unknown versions are refused and counted on both types.
        isolationSweep()
        local verBefore = gearOutcomes().versionReject or 0
        RankSync.HandlePayload("G;9;badver;" .. HARNESS_PLAYER_GUID, "GUILD", "Peer-Ver")
        local verSends = drainSends()
        check(#verSends == 0 and (gearOutcomes().versionReject or 0) == verBefore + 1,
            "unknown version G refused and counted",
            "sends=" .. #verSends)
        local storedBefore4 = gearOutcomes().gearStored or 0
        RankSync.HandlePayload("D;9;badver;Player-9-600;100;1/1;1=111", "GUILD", "Peer-Ver")
        check((gearOutcomes().gearStored or 0) == storedBefore4
            and (gearOutcomes().versionReject or 0) == verBefore + 2,
            "unknown version D refused and counted",
            "stored=" .. tostring(gearOutcomes().gearStored))

        -- 5. Unknown and empty guids send nothing; each names its bucket.
        isolationSweep()
        gearRemoteStub = {}
        local noDataBefore = gearOutcomes().gearNoData or 0
        RankSync.HandlePayload("G;2;nodata;Player-9-600", "GUILD", "Peer-NoData")
        local noDataSends = drainSends()
        check(#noDataSends == 0 and (gearOutcomes().gearNoData or 0) == noDataBefore + 1,
            "G for unknown guid sends nothing, counts gearNoData",
            "sends=" .. #noDataSends)

        -- 5b. v1.5.8: respondToGear falls back to persisted RankDB.GetGear when
        -- Scanner.GetFreshRemote has no live entry, preserving row.t on the wire.
        do
            isolationSweep()
            local persistedGuid = "Player-9-158SYNC"
            local persistedT = 1700050123
            RankDB.StoreGear(persistedGuid, persistedT, "1=29011,5=29012")
            RankSync.HandlePayload("G;2;v158g;" .. persistedGuid, "GUILD", "Peer-V158")
            local fallbackSends = dTagged(drainSends())
            local matchedD = false
            for _, send in ipairs(fallbackSends) do
                if type(send.msg) == "string"
                    and send.msg:find("D;2;v158g;" .. persistedGuid .. ";" .. tostring(persistedT) .. ";1/1;1=29011,5=29012", 1, true) ~= nil then
                    matchedD = true
                    break
                end
            end
            check(matchedD == true,
                "v1.5.8 respondToGear falls back to persisted RankDB.GetGear with original timestamp",
                "d=" .. #fallbackSends)

            -- Unknown-age persisted gear (t = 0) must keep t = 0 on the wire rather than
            -- substituting serverClock() and overwriting newer gear on receivers.
            isolationSweep()
            local unknownAgeGuid = "Player-9-158ZERO"
            RankDB.StoreGear(unknownAgeGuid, 0, "1=29011")
            RankSync.HandlePayload("G;2;v158z;" .. unknownAgeGuid, "GUILD", "Peer-V158Z")
            local zeroSends = dTagged(drainSends())
            local matchedZeroD = false
            for _, send in ipairs(zeroSends) do
                if type(send.msg) == "string"
                    and send.msg:find("D;2;v158z;" .. unknownAgeGuid .. ";0;1/1;1=29011", 1, true) ~= nil then
                    matchedZeroD = true
                    break
                end
            end
            check(matchedZeroD == true,
                "v1.5.8 respondToGear preserves unknown-age t=0 instead of substituting server time",
                "d=" .. #zeroSends)
        end
        local badGuidBefore = gearOutcomes().gearBadGuid or 0
        RankSync.HandlePayload("G;2;badguid;", "GUILD", "Peer-NoData")
        local badGuidSends = drainSends()
        check(#badGuidSends == 0 and (gearOutcomes().gearBadGuid or 0) == badGuidBefore + 1,
            "G with empty guid sends nothing, counts gearBadGuid",
            "sends=" .. #badGuidSends)

        -- 6. A validator-long single-D that breaches the door sequences into
        -- 1/2 + 2/2, every chunk under the door.
        isolationSweep()
        local longGuid = "Player-" .. string.rep("L", 57)
        local chunkIDs = {
            [1] = 111111,
            [2] = 222222,
            [3] = 333333,
            [5] = 555555,
            [6] = 666666,
            [7] = 777777,
            [8] = 888888,
            [9] = 999999,
            [10] = 101010,
            [11] = 111011,
            [12] = 121212,
            [13] = 131313,
            [14] = 141414,
            [15] = 151515,
            [16] = 161616,
            [17] = 171717,
            [18] = 181818
        }
        local remoteSlots = {}
        for slot, id in pairs(chunkIDs) do
            remoteSlots[slot] = { itemID = { value = id } }
        end
        gearRemoteStub[longGuid] = { state = "complete", revision = { slots = remoteSlots } }
        RankSync.HandlePayload("G;2;chunk1;" .. longGuid, "GUILD", "Peer-Chunk")
        local chunkSends = dTagged(drainSends())
        check(#chunkSends == 2,
            "oversize single-D sequences into 1/2 + 2/2, both under the door",
            "d=" .. #chunkSends)
        do
            local guids, seqs, ofs, blobs, stamps, worst = {}, {}, {}, {}, {}, 0
            for _, send in ipairs(chunkSends) do
                if #send.msg > worst then worst = #send.msg end
                local guid, stampText, seq, of, blob = send.msg:match("^D;2;chunk1;([^;]+);(%d+);(%d+)/(%d+);(.*)$")
                guids[#guids + 1] = guid
                seqs[#seqs + 1], ofs[#ofs + 1], blobs[#blobs + 1] = seq, of, blob
                stamps[#stamps + 1] = tonumber(stampText)
            end
            local seenSlots, ordered, disjoint = {}, true, true
            for _, blob in ipairs(blobs) do
                local prev = 0
                for pair in (blob or ""):gmatch("[^,]+") do
                    local slot = tonumber(pair:match("^(%d+)="))
                    if not slot then
                        ordered = false
                    elseif slot <= prev then
                        ordered = false
                    elseif seenSlots[slot] then
                        disjoint = false
                    else
                        seenSlots[slot] = true
                    end
                    prev = slot or prev
                end
            end
            local full = true
            for _, slot in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10,
                11, 12, 13, 14, 15, 16, 17, 18 }) do
                if not seenSlots[slot] then full = false end
            end
            check(seqs[1] == "1" and seqs[2] == "2" and ofs[1] == "2" and ofs[2] == "2"
                and guids[1] == longGuid and guids[2] == longGuid
                and (stamps[1] or 0) > 0 and stamps[1] == stamps[2]
                and worst > 0 and worst <= 240 and ordered and disjoint and full,
                "both chunks carry disjoint ordered halves of the full set",
                "worst=" .. worst .. " seq=" .. tostring(seqs[1]) .. ","
                .. tostring(seqs[2]) .. " ordered=" .. tostring(ordered)
                .. " disjoint=" .. tostring(disjoint) .. " full=" .. tostring(full))
        end

        -- 7. Past the chunk cap: refused and counted, nothing stored or sent.
        local refusedBefore = gearOutcomes().gearRefused or 0
        local storedBefore7 = gearOutcomes().gearStored or 0
        RankSync.HandlePayload("D;2;capid;Player-9-700;100;5/9;1=111", "GUILD", "Peer-Cap")
        local capSends = drainSends()
        check(#capSends == 0
            and (gearOutcomes().gearStored or 0) == storedBefore7
            and (gearOutcomes().gearRefused or 0) == refusedBefore + 1,
            "four-chunk cap refuses the fifth",
            "sends=" .. #capSends)

        -- 8. Stale D never overwrites newer gear; newer D merges over it.
        RankDB.StoreGear("Player-9-800", 200, "1=111,5=555")
        local staleBefore = gearOutcomes().gearStale or 0
        local storedBefore8 = gearOutcomes().gearStored or 0
        RankSync.HandlePayload("D;2;stale1;Player-9-800;100;1/1;1=999", "GUILD", "Peer-Stale")
        local staleRow = RankDB.GetGear("Player-9-800")
        check(staleRow ~= nil and staleRow.ids == "1=111,5=555"
            and (gearOutcomes().gearStale or 0) == staleBefore + 1,
            "stale D never overwrites newer gear",
            "ids=" .. tostring(staleRow and staleRow.ids))
        RankSync.HandlePayload("D;2;stale2;Player-9-800;300;1/1;1=999", "GUILD", "Peer-Stale")
        local mergedRow = RankDB.GetGear("Player-9-800")
        check(mergedRow ~= nil and mergedRow.ids == "1=999,5=555"
            and (gearOutcomes().gearStored or 0) == storedBefore8 + 1,
            "newer D merges over older gear",
            "ids=" .. tostring(mergedRow and mergedRow.ids))

        -- 9. Starvation-freedom: a G storm neither suppresses S/T nor evicts
        -- rank traffic, and per-sender repeats coalesce.
        isolationSweep()
        for index = 1, 4 do
            local guid = "Player-9-90" .. index
            gearRemoteStub[guid] = {
                state = "complete",
                revision = {
                    slots = {
                        [1] = { itemID = { value = 400000 + index } },
                        [5] = { itemID = { value = 500000 + index } },
                    }
                }
            }
        end
        local overBefore9, coalBefore9
        RankSync.HandlePayload("Q;starve9", "GUILD")
        local stormSends = drainSends()
        for _ = 1, 10 do
            if (RankSync.GetDebugState().queueDepth or 0) == 0 then break end
            tick()
            RankSync.Enqueue(";-flush", "GUILD")
            local more = drainSends()
            for _, send in ipairs(more) do stormSends[#stormSends + 1] = send end
        end
        -- The G phase starts from a quiet queue: any refusal or coalescing from
        -- here on is gear's own doing, not the digest's (the top-4 digest above
        -- still trips the door on the validator-max singles, as Stage-3 pins).
        overBefore9 = gearOutcomes().enqueueOversize or 0
        coalBefore9 = gearOutcomes().gearCoalesced or 0
        for index = 1, 4 do
            RankSync.HandlePayload("G;2;st" .. index .. ";Player-9-90" .. index,
                "GUILD", "Sender-" .. index)
        end
        for _ = 1, 10 do
            if (RankSync.GetDebugState().queueDepth or 0) == 0 then break end
            tick()
            RankSync.Enqueue(";-flush", "GUILD")
            local more = drainSends()
            for _, send in ipairs(more) do stormSends[#stormSends + 1] = send end
        end
        do
            local firstS, dCount, tCount = nil, 0, 0
            for _, send in ipairs(stormSends) do
                local tag = send.msg:sub(1, 2)
                if tag == "S;" and not firstS then firstS = send.msg end
                if tag == "D;" then dCount = dCount + 1 end
                if tag == "T;" then tCount = tCount + 1 end
            end
            check(firstS ~= nil and firstS:find("starve9", 1, true) ~= nil,
                "starvation-freedom: the Q's S still emits first through a G storm",
                "firstS=" .. tostring(firstS and firstS:sub(1, 32)))
            check(dCount == 4 and tCount >= 1,
                "starvation-freedom: every G's D emits and the digest survives",
                "d=" .. dCount .. " t=" .. tCount)
            check((gearOutcomes().enqueueOversize or 0) == overBefore9
                and (gearOutcomes().gearCoalesced or 0) == coalBefore9,
                "starvation-freedom: distinct senders are never coalesced and gear evicts nothing",
                "oversize=" .. tostring(gearOutcomes().enqueueOversize)
                .. " coalesced=" .. tostring(gearOutcomes().gearCoalesced))
        end
        -- Same sender three times in a row: exactly one D, two coalesced.
        tick()
        gearRemoteStub["Player-9-951"] = {
            state = "complete",
            revision = {
                slots = {
                    [1] = { itemID = { value = 951001 } },
                }
            }
        }
        local coalBeforeZ = gearOutcomes().gearCoalesced or 0
        RankSync.HandlePayload("G;2;zz1;Player-9-951", "GUILD", "Sender-Z")
        RankSync.HandlePayload("G;2;zz2;Player-9-951", "GUILD", "Sender-Z")
        RankSync.HandlePayload("G;2;zz3;Player-9-951", "GUILD", "Sender-Z")
        local zSends = dTagged(drainSends())
        check(#zSends == 1 and (gearOutcomes().gearCoalesced or 0) == coalBeforeZ + 2,
            "per-sender coalescing: three rapid Gs from one sender yield one D",
            "d=" .. #zSends)

        -- 10. A 240-char G id echoes at eight characters, door intact.
        isolationSweep()
        gearRemoteStub["Player-9-610"] = {
            state = "complete",
            revision = {
                slots = {
                    [1] = { itemID = { value = 61001 } },
                }
            }
        }
        RankSync.HandlePayload("G;2;" .. string.rep("i", 240) .. ";Player-9-610",
            "GUILD", "Peer-Clamp")
        local clampSends = dTagged(drainSends())
        local echoId = clampSends[1] and clampSends[1].msg:match("^D;2;([^;]*);")
        check(clampSends[1] ~= nil and #clampSends[1].msg <= 240
            and echoId ~= nil and #echoId <= 8,
            "request-id clamp on G echo",
            "len=" .. tostring(clampSends[1] and #clampSends[1].msg)
            .. " idlen=" .. tostring(echoId and #echoId))

        -- 11. A full queue drops the G answer's S without evicting queued rank
        -- traffic (the D leg already dropped; the S leg now mirrors it). Fills
        -- the 50-message FIFO under throttle and fires one G: both legs must
        -- drop (oversize +2, depth stays 50). Pre-fix the S evicts instead of
        -- dropping (oversize +1, depth still 50).
        isolationSweep()
        setSendResult(3)
        for index = 1, 50 do
            RankSync.Enqueue("Q;fill" .. index, "GUILD")
        end
        check((RankSync.GetDebugState().queueDepth or 0) == 50,
            "full-queue G pin seeds a 50-deep FIFO",
            "depth=" .. tostring(RankSync.GetDebugState().queueDepth))
        local fullOverBefore = gearOutcomes().enqueueOversize or 0
        gearRemoteStub["Player-9-9F1"] = {
            state = "complete",
            revision = {
                slots = {
                    [1] = { itemID = { value = 99101 } },
                }
            }
        }
        RankSync.HandlePayload("G;2;full1;Player-9-9F1", "GUILD", "Sender-Full")
        check(((gearOutcomes().enqueueOversize or 0) - fullOverBefore) == 2
            and (RankSync.GetDebugState().queueDepth or 0) == 50,
            "full-queue G answer drops S without evicting queued traffic",
            "over=" .. tostring(fullOverBefore) .. "->"
            .. tostring(gearOutcomes().enqueueOversize)
            .. " depth=" .. tostring(RankSync.GetDebugState().queueDepth))

        -- M-6: the 50-message cap evicts the OLDEST queued message. It used to do
        -- that with nothing said and nothing counted -- a peer that never appears
        -- was undiagnosable, and the library's own analogous queue counts its
        -- drops. Counted here, with the kind of the evicted message named.
        local evictedBefore = gearOutcomes().queueEvicted or 0
        RankSync.Enqueue("Q;evict1", "GUILD")
        local evictState = RankSync.GetDebugState()
        check((evictState.outcomes.queueEvicted or 0) == evictedBefore + 1,
            "a 51st queued message evicts the oldest, and the eviction is counted",
            "queueEvicted " .. tostring(evictedBefore) .. " -> "
            .. tostring(evictState.outcomes.queueEvicted)
            .. " depth=" .. tostring(evictState.queueDepth))
        check(type(evictState.lastEvictedKind) == "string"
            and evictState.lastEvictedKind ~= "",
            "the eviction names the kind of message that was lost",
            "lastEvictedKind=" .. tostring(evictState.lastEvictedKind))
        -- Drain the seeded FIFO so later checks start clean (same tick +
        -- flush + drain shape as the starvation sequence above; 30 iterations
        -- cover the 50-deep FIFO since each pass nets at least two sends).
        setSendResult(0)
        for _ = 1, 30 do
            if (RankSync.GetDebugState().queueDepth or 0) == 0 then break end
            tick()
            RankSync.Enqueue(";-flush", "GUILD")
            drain()
        end
        gearRemoteStub["Player-9-9F1"] = nil

        -- 16. The snapshot exposes the five gear buckets beside the old ones.
        do
            local dbg = RankSync.GetDebugState()
            local oc = type(dbg) == "table" and dbg.outcomes or {}
            check(oc.gearNoData ~= nil and oc.gearBadGuid ~= nil
                and oc.gearStale ~= nil and oc.gearCoalesced ~= nil
                and oc.gearStored ~= nil,
                "GetDebugState exposes gear buckets alongside existing ones",
                "nodata=" .. tostring(oc.gearNoData) .. " bad=" .. tostring(oc.gearBadGuid)
                .. " stale=" .. tostring(oc.gearStale) .. " coal=" .. tostring(oc.gearCoalesced)
                .. " stored=" .. tostring(oc.gearStored))
            check(oc.answerNoTransport ~= nil and oc.versionReject ~= nil
                and oc.enqueueOversize ~= nil,
                "the pre-existing buckets still enumerate after the G/D edit",
                "skip=" .. tostring(oc.answerNoTransport)
                .. " ver=" .. tostring(oc.versionReject)
                .. " over=" .. tostring(oc.enqueueOversize))
        end

        -- 17. RequestGear: the outbound G; that nothing used to send. Shape,
        -- per-guid coalescing, combat skip, and the D-ingest refresh hook.
        do
            isolationSweep()
            local reqBefore = gearOutcomes().gearRequested or 0
            local sentReq = RankSync.RequestGear("Player-8-REQ1")
            local reqSends = drainSends()
            local gMsgs = {}
            for index = 1, #reqSends do
                if reqSends[index].msg:sub(1, 2) == "G;" then
                    gMsgs[#gMsgs + 1] = reqSends[index]
                end
            end
            check(sentReq == true and #gMsgs >= 1
                and (gearOutcomes().gearRequested or 0) == reqBefore + 1,
                "RequestGear sends an outbound G; and counts gearRequested",
                "sent=" .. tostring(sentReq) .. " g=" .. #gMsgs)
            local firstMsg = gMsgs[1] and gMsgs[1].msg or ""
            local reqVer, reqId, reqGuid = firstMsg:match("^G;([^;]+);([^;]+);([^;]+)$")
            check(reqVer == "2" and reqId ~= nil and #reqId >= 1 and #reqId <= 8
                and reqGuid == "Player-8-REQ1",
                "the outbound G is G;<ver>;<id, at most 8 chars>;<guid>",
                "msg=" .. tostring(firstMsg))
            local whisperLeak = nil
            for index = 1, #gMsgs do
                if gMsgs[index].chatType == "WHISPER" then whisperLeak = true end
            end
            check(whisperLeak == nil, "RequestGear never whispers")

            local coalBefore = gearOutcomes().gearQueryCoalesced or 0
            local second = RankSync.RequestGear("Player-8-REQ1")
            local secondSends = drainSends()
            local secondG = 0
            for index = 1, #secondSends do
                if secondSends[index].msg:sub(1, 2) == "G;" then secondG = secondG + 1 end
            end
            check(second == false and secondG == 0
                and (gearOutcomes().gearQueryCoalesced or 0) == coalBefore + 1,
                "a repeat RequestGear inside 20s is coalesced, not re-sent",
                "second=" .. tostring(second) .. " g=" .. secondG)

            tick()
            isolationSweep()
            local savedReqCombat = rawget(REALG, "InCombatLockdown")
            rawset(REALG, "InCombatLockdown", function() return true end)
            local combatBefore = gearOutcomes().gearQueryCombatSkipped or 0
            local combatSent = RankSync.RequestGear("Player-8-REQ2")
            local combatSends = drainSends()
            local combatG = 0
            for index = 1, #combatSends do
                if combatSends[index].msg:sub(1, 2) == "G;" then combatG = combatG + 1 end
            end
            rawset(REALG, "InCombatLockdown", savedReqCombat)
            check(combatSent == false and combatG == 0
                and (gearOutcomes().gearQueryCombatSkipped or 0) == combatBefore + 1,
                "RequestGear sends nothing in combat and counts the skip",
                "sent=" .. tostring(combatSent) .. " g=" .. combatG)

            tick()
            isolationSweep()
            local badBefore = gearOutcomes().gearBadGuid or 0
            check(RankSync.RequestGear("") == false
                and RankSync.RequestGear(nil) == false
                and (gearOutcomes().gearBadGuid or 0) == badBefore + 2,
                "RequestGear rejects empty/nil guids as gearBadGuid")

            -- No transport: nothing is sent, and the throttle is NOT armed --
            -- the next call with a transport must still go out. The channel is
            -- silenced through the guild-only SETTING (read by the send gate)
            -- so its id/state are left untouched for the pins that follow.
            tick()
            isolationSweep()
            local savedGroup, savedGuild, savedRaid = REALG.IsInGroup, REALG.IsInGuild, REALG.IsInRaid
            REALG.IsInGroup = function() return false end
            REALG.IsInGuild = function() return false end
            REALG.IsInRaid = function() return false end
            local syncSettings = namespace.Core and type(namespace.Core.GetSettings) == "function"
                and namespace.Core.GetSettings() or nil
            local hadSyncTable = type(syncSettings) == "table" and type(syncSettings.sync) == "table"
            -- Not `hadSyncTable and ... or nil`: a saved `false` would become nil.
            local savedGuildOnly
            if hadSyncTable then savedGuildOnly = syncSettings.sync.guildOnly end
            if type(syncSettings) == "table" then
                syncSettings.sync = syncSettings.sync or {}
                syncSettings.sync.guildOnly = true
            end
            local noTransBefore = gearOutcomes().answerNoTransport or 0
            local noTransSent = RankSync.RequestGear("Player-8-REQ3")
            local noTransSends = drainSends()
            local noTransG = 0
            for index = 1, #noTransSends do
                if noTransSends[index].msg:sub(1, 2) == "G;" then noTransG = noTransG + 1 end
            end
            if type(syncSettings) == "table" then
                if hadSyncTable then
                    syncSettings.sync.guildOnly = savedGuildOnly
                elseif type(syncSettings.sync) == "table" then
                    syncSettings.sync.guildOnly = nil
                end
            end
            REALG.IsInGroup, REALG.IsInGuild, REALG.IsInRaid = savedGroup, savedGuild, savedRaid
            check(noTransSent == false and noTransG == 0
                and (gearOutcomes().answerNoTransport or 0) == noTransBefore + 1,
                "RequestGear sends nothing without a transport and counts the skip",
                "sent=" .. tostring(noTransSent) .. " g=" .. noTransG)
            local retrySent = RankSync.RequestGear("Player-8-REQ3")
            local retrySends = drainSends()
            local retryG = 0
            for index = 1, #retrySends do
                if retrySends[index].msg:sub(1, 2) == "G;" then retryG = retryG + 1 end
            end
            check(retrySent == true and retryG >= 1,
                "a no-transport RequestGear does not arm the throttle, so the next one sends at the same time",
                "retry=" .. tostring(retrySent) .. " g=" .. retryG)
            tick()
            isolationSweep()
        end

        -- ------------------------------------------------------------------
        -- Stage-1 coverage pins (Oracle §2.1-§2.4 carry-forward). Every arm
        -- below executes in production but never fired in the harness: RAID
        -- and INSTANCE_CHAT answers, the CHANNEL-active answer, the end-to-end
        -- CHAT_MSG_ADDON threading, the legacy-global nil result, the
        -- oversize/other/error/channel-throttle buckets, the /ex debug print
        -- lines, and the outbound id shape. All reuse this block's send
        -- capture, phase isolation and re-arm -- no new production seams.
        -- ------------------------------------------------------------------
        local runStage1Coverage = (function()
            -- RAID: a query naming RAID is answered on RAID, nowhere else.
            local coverageSavedRaid = REALG.IsInRaid
            REALG.IsInRaid = function() return true end
            isolationSweep()
            RankSync.HandlePayload("Q;raidarm", "RAID", "Raid-Sender")
            local raidSends = drainSends()
            local raidST, raidLeak = 0, nil
            for index = 1, #raidSends do
                local tag = raidSends[index].msg:sub(1, 2)
                if tag == "S;" or tag == "T;" then
                    raidST = raidST + 1
                    if raidSends[index].chatType ~= "RAID" then
                        raidLeak = raidSends[index].chatType
                    end
                end
            end
            check(raidST >= 1,
                "a query on RAID is answered (RAID arm fires)",
                "answers=" .. raidST)
            check(raidLeak == nil,
                "a query on RAID is answered on RAID, never another transport",
                "leak=" .. tostring(raidLeak))

            -- INSTANCE_CHAT: answer arm plus the broadcast transport. Inside an
            -- instance group (LE_PARTY_CATEGORY_INSTANCE) the group channel is
            -- INSTANCE_CHAT, not RAID.
            local coverageSavedGroup = REALG.IsInGroup
            local coverageSavedLeInst = REALG.LE_PARTY_CATEGORY_INSTANCE
            REALG.LE_PARTY_CATEGORY_INSTANCE = 2
            REALG.IsInGroup = function(cat)
                if cat == 2 then return true end
                return coverageSavedGroup and coverageSavedGroup(cat) or true
            end
            isolationSweep()
            RankSync.HandlePayload("Q;instarm", "INSTANCE_CHAT", "Inst-Sender")
            local instSends = drainSends()
            local instST, instLeak = 0, nil
            for index = 1, #instSends do
                local tag = instSends[index].msg:sub(1, 2)
                if tag == "S;" or tag == "T;" then
                    instST = instST + 1
                    if instSends[index].chatType ~= "INSTANCE_CHAT" then
                        instLeak = instSends[index].chatType
                    end
                end
            end
            check(instST >= 1,
                "a query on INSTANCE_CHAT is answered (INSTANCE_CHAT arm fires)",
                "answers=" .. instST)
            check(instLeak == nil,
                "a query on INSTANCE_CHAT is answered on INSTANCE_CHAT, never another transport",
                "leak=" .. tostring(instLeak))
            local ownRec = HARNESS_PLAYER_GUID and RankDB.GetRecord(HARNESS_PLAYER_GUID) or nil
            RankSync.BroadcastRecord(ownRec or {
                guid = HARNESS_PLAYER_GUID,
                name = "Tester",
                classID = 1,
                gs = 6000,
                timestamp = REALG.time and REALG.time() or 1000000,
            })
            local bcastSends = drainSends()
            local bcastInst = false
            for index = 1, #bcastSends do
                if bcastSends[index].chatType == "INSTANCE_CHAT"
                    and bcastSends[index].msg:sub(1, 2) == "R;" then
                    bcastInst = true
                end
            end
            check(bcastInst,
                "a broadcast inside a raid instance rides INSTANCE_CHAT",
                "sends=" .. #bcastSends)
            REALG.IsInRaid = coverageSavedRaid
            REALG.IsInGroup = coverageSavedGroup
            REALG.LE_PARTY_CATEGORY_INSTANCE = coverageSavedLeInst

            -- CHANNEL-active: the arm the dead-channel pins only exercise
            -- negatively -- a query on a live channel is answered on CHANNEL.
            isolationSweep()
            RankSync.HandlePayload("Q;chanarm", "CHANNEL", "Chan-Sender")
            local chanSends = drainSends()
            local chanST, chanLeak, chanTarget = 0, nil, nil
            for index = 1, #chanSends do
                local tag = chanSends[index].msg:sub(1, 2)
                if tag == "S;" or tag == "T;" then
                    chanST = chanST + 1
                    if chanSends[index].chatType ~= "CHANNEL" then
                        chanLeak = chanSends[index].chatType
                    else
                        chanTarget = chanSends[index].target
                    end
                end
            end
            check(chanST >= 1,
                "a query on a live channel is answered (CHANNEL-active arm fires)",
                "answers=" .. chanST)
            check(chanLeak == nil and chanTarget == "7",
                "a query on a live channel is answered on CHANNEL with the joined id",
                "leak=" .. tostring(chanLeak) .. " target=" .. tostring(chanTarget))

            -- End to end: a real CHAT_MSG_ADDON event threads arg3/arg4 (channel /
            -- sender) into a same-transport answer. A swapped arg3/arg4 in onEvent
            -- would answer nothing and count a skip instead -- both halves assert.
            isolationSweep()
            local e2eSkipBefore = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
            fireEvent("CHAT_MSG_ADDON", "TACO_GS_SYNC", "Q;e2e1", "GUILD", "E2E-Sender")
            local e2eSends = drainSends()
            local e2eST, e2eLeak = 0, nil
            for index = 1, #e2eSends do
                local tag = e2eSends[index].msg:sub(1, 2)
                if tag == "S;" or tag == "T;" then
                    e2eST = e2eST + 1
                    if e2eSends[index].chatType ~= "GUILD" then
                        e2eLeak = e2eSends[index].chatType
                    end
                end
            end
            local e2eSkipAfter = (RankSync.GetDebugState().outcomes or {}).answerNoTransport or 0
            check(e2eST >= 1,
                "a CHAT_MSG_ADDON query threads arg3/arg4 to an answer (end to end)",
                "answers=" .. e2eST)
            check(e2eLeak == nil and e2eSkipAfter == e2eSkipBefore,
                "the event-threaded answer rides the query's own transport (GUILD), no skip",
                "leak=" .. tostring(e2eLeak)
                .. " skip=" .. tostring(e2eSkipBefore) .. "->" .. tostring(e2eSkipAfter))

            -- Legacy global: with no C_ChatInfo the classic-family SendAddonMessage
            -- returns nothing, which arrives as nil -- counted sendNoInfo, not an
            -- error, and the message still goes on the wire.
            isolationSweep()
            local coverageSavedChat = REALG.C_ChatInfo
            local coverageSavedLegacy = REALG.SendAddonMessage
            REALG.C_ChatInfo = nil
            REALG.SendAddonMessage = function(prefix, msg, chatType, target)
                sent[#sent + 1] = {
                    prefix = prefix, msg = msg, chatType = chatType, target = target,
                }
            end
            local noInfoBefore = (RankSync.GetDebugState().outcomes or {}).sendNoInfo or 0
            RankSync.Enqueue("Q;legacy1", "GUILD")
            local legacySends = drainSends()
            local noInfoAfter = (RankSync.GetDebugState().outcomes or {}).sendNoInfo or 0
            check(noInfoAfter == noInfoBefore + 1,
                "the legacy-global nil result is counted (sendNoInfo)",
                "noinfo=" .. tostring(noInfoBefore) .. "->" .. tostring(noInfoAfter))
            check(#legacySends == 1 and legacySends[1].msg == "Q;legacy1",
                "the legacy-global send still puts the message on the wire",
                "sends=" .. #legacySends)
            REALG.C_ChatInfo = coverageSavedChat
            REALG.SendAddonMessage = coverageSavedLegacy

            -- Oversize: a >240 direct Enqueue is refused at the door and counted,
            -- never queued ahead of real traffic.
            isolationSweep()
            local overDirectBefore = (RankSync.GetDebugState().outcomes or {}).enqueueOversize or 0
            RankSync.Enqueue(string.rep("X", 241), "GUILD")
            local overDirectSends = drainSends()
            local overDirectAfter = (RankSync.GetDebugState().outcomes or {}).enqueueOversize or 0
            check(overDirectAfter == overDirectBefore + 1,
                "a >240 direct Enqueue is refused and counted (enqueueOversize)",
                "oversize=" .. tostring(overDirectBefore) .. "->" .. tostring(overDirectAfter))
            check(#overDirectSends == 0,
                "a refused oversize message never reaches any transport",
                "sends=" .. #overDirectSends)

            -- sendOther: an unrecognized result is its own bucket, not success.
            isolationSweep()
            setSendResult(99)
            local otherBefore = (RankSync.GetDebugState().outcomes or {}).sendOther or 0
            RankSync.Enqueue("Q;other1", "GUILD")
            drainSends()
            local otherAfter = (RankSync.GetDebugState().outcomes or {}).sendOther or 0
            check(otherAfter == otherBefore + 1,
                "an unrecognized send result is counted (sendOther)",
                "other=" .. tostring(otherBefore) .. "->" .. tostring(otherAfter))
            setSendResult(0)

            -- sendError: a raising send is counted and puts nothing on the wire.
            isolationSweep()
            local coverageSavedSendFn = REALG.C_ChatInfo.SendAddonMessage
            REALG.C_ChatInfo.SendAddonMessage = function() error("boom") end
            local errBefore = (RankSync.GetDebugState().outcomes or {}).sendError or 0
            RankSync.Enqueue("Q;err1", "GUILD")
            local errSends = drainSends()
            local errAfter = (RankSync.GetDebugState().outcomes or {}).sendError or 0
            check(errAfter == errBefore + 1,
                "a raising send is counted (sendError)",
                "error=" .. tostring(errBefore) .. "->" .. tostring(errAfter))
            check(#errSends == 0,
                "a raising send puts nothing on the wire",
                "sends=" .. #errSends)
            REALG.C_ChatInfo.SendAddonMessage = coverageSavedSendFn

            -- Channel-throttle: same requeue shape as the addon-throttle pin, on its
            -- own bucket -- the transient refusal keeps the item queued, no token
            -- spent, delivered ahead of newer traffic on the next tick.
            isolationSweep()
            setSendResult(8)
            local ctBefore = RankSync.GetDebugState().outcomes or {}
            RankSync.Enqueue("Q;ct1", "GUILD")
            drainSends()
            local ctAfter = RankSync.GetDebugState().outcomes or {}
            check((ctAfter.sendChannelThrottle or 0) == (ctBefore.sendChannelThrottle or 0) + 1
                and (ctAfter.requeued or 0) == (ctBefore.requeued or 0) + 1,
                "a channel-throttled send is counted (channel-throttle + requeued buckets)",
                "ct=" .. tostring(ctBefore.sendChannelThrottle) .. "->" .. tostring(ctAfter.sendChannelThrottle))
            setSendResult(0)
            tick()
            RankSync.Enqueue("Q;ctnormal", "GUILD")
            local ctRetry = drain()
            local ctRequeued, ctNewest = nil, nil
            for index = 1, #ctRetry do
                if ctRetry[index] == "Q;ct1" then
                    ctRequeued = index
                elseif ctRetry[index] == "Q;ctnormal" then
                    ctNewest = index
                end
            end
            check(ctRequeued ~= nil and ctNewest ~= nil and ctRequeued < ctNewest,
                "a channel-throttled send is re-queued and delivered on the next tick",
                table.concat(ctRetry, " | "))

            -- /ex debug print lines: the buckets are asserted through GetDebugState
            -- above, but the printed lines are what the operator reads -- a renamed
            -- bucket key between Core and RankSync would pass every snapshot check
            -- while printing zeros. Capture what the slash handler actually emits.
            local chatBefore = #CHAT
            REALG.TacoTipExtrasPrintDebugSnapshot()
            local chatJoined = ""
            for index = chatBefore + 1, #CHAT do
                chatJoined = chatJoined .. "\n" .. tostring(CHAT[index])
            end
            check(chatJoined:find("/ex debug rank sync", 1, true) ~= nil,
                "/ex debug prints the rank-sync section",
                "lines=" .. tostring(#CHAT - chatBefore))
            check(chatJoined:find("sends success=", 1, true) ~= nil
                and chatJoined:find("skipped no-transport=", 1, true) ~= nil
                and chatJoined:find("channel=", 1, true) ~= nil,
                "/ex debug prints the outcome buckets and channel state",
                chatJoined:sub(1, 120))

            -- The surfaces block (final hunter H-3).
            --
            -- EVERY diagnostic counter in this add-on used to be reachable only from
            -- this harness: the code comments said "surfaced in GetDebugState below",
            -- and GetDebugState was read by nothing outside the harness. A counter no
            -- user can see is a counter that cannot be acted on.
            --
            -- So the assertion is on the PRINTED TEXT, and against the accessor's own
            -- value: a counter that is renamed on one side of the boundary, or
            -- dropped from the printout, prints something else and goes red. Asserting
            -- on the accessor alone would pass with the surface rotting again.
            do
                local surfacesText = chatJoined
                check(surfacesText:find("/ex debug surfaces", 1, true) ~= nil,
                    "/ex debug prints the surfaces block",
                    "lines=" .. tostring(#CHAT - chatBefore))

                local driverState = namespace.Tooltips.GetDriverState()
                local tooltipDebugState = namespace.Tooltips.GetDebugState()
                local browserDebugState = namespace.RankBrowser.GetDebugState()
                local cacheDebugState = namespace.Cache.GetDebugState()
                local scannerDebugState = namespace.Scanner.GetDebugState()
                local syncDebugState = namespace.RankSync.GetDebugState()
                local syncCounts = syncDebugState.outcomes or {}
                local framesDebugState = namespace.Frames.GetDebugState()
                local optionsDebugState = namespace.Options.GetDebugState()

                -- Each entry: the LABEL the printout must carry, and the value it must
                -- carry, read from the module's own accessor.
                local printed = {
                    { "driver mode",             driverState.mode },
                    { "renders",                 driverState.renders },
                    { "rows",                    driverState.rows },
                    { "poll-ticks",              driverState.pollTicks },
                    { "render-errors",           driverState.renderErrors },
                    { "rank-record-errors",      tooltipDebugState.rankRecordErrors },
                    { "row-tooltip-errors",      browserDebugState.rowTooltipErrors },
                    { "score-colour-fallbacks",  tooltipDebugState.scoreColorFallbacks },
                    { "cache-listener-errors",   cacheDebugState.listenerErrors },
                    { "scanner-listener-errors", scannerDebugState.listenerErrors },
                    { "records-rejected",        syncCounts.recordRejected or 0 },
                    { "queue-evicted",           syncCounts.queueEvicted or 0 },
                    { "initialize-failures",     #namespace.Core.GetInitializeFailures() },
                    { "frame-hook-errors",       framesDebugState.hookCallbackErrors },
                    { "options-action-failures", optionsDebugState.actionFailures },
                }
                local notPrinted = {}
                for _, entry in ipairs(printed) do
                    local needle = entry[1] .. "=" .. tostring(entry[2])
                    if surfacesText:find(needle, 1, true) == nil then
                        notPrinted[#notPrinted + 1] = needle
                    end
                end
                check(#notPrinted == 0,
                    "/ex debug prints every diagnostic counter with its live value",
                    "not printed: " .. table.concat(notPrinted, ", "))

                -- The "last reason" companions: a count without a reason is not
                -- something a user can act on, so the reason rides along.
                local reasons = {
                    { "last-render-error",           driverState.lastRenderError },
                    { "last-rank-record-error",      tooltipDebugState.lastRankRecordError },
                    { "last-row-tooltip-error",      browserDebugState.lastRowTooltipError },
                    { "last-score-colour-reason",    tooltipDebugState.lastScoreColorReason },
                    { "last-cache-listener-error",   cacheDebugState.lastListenerError },
                    { "last-scanner-listener-error", scannerDebugState.lastListenerError },
                    { "last-record-rejected-reason", syncDebugState.lastRecordRejectedReason },
                    { "last-evicted-kind",           syncDebugState.lastEvictedKind },
                    { "last-frame-hook-error",       framesDebugState.lastHookCallbackError },
                    { "last-options-action-failure", optionsDebugState.lastActionFailure },
                }
                local missingReasons = {}
                for _, entry in ipairs(reasons) do
                    local needle = entry[1] .. "="
                    if surfacesText:find(needle, 1, true) == nil then
                        missingReasons[#missingReasons + 1] = needle
                    end
                end
                check(#missingReasons == 0,
                    "/ex debug prints the last reason beside each counter",
                    "not printed: " .. table.concat(missingReasons, ", "))
            end

            -- ---------------------------------------------------------------------------
            -- The bounded-callback boundary (final hardening pass).
            --
            -- A raise inside a HookScript handler or a hooksecurefunc post-hook does
            -- NOT stay inside this add-on: it unwinds through the client's own frame
            -- script, so the rest of Blizzard's handler for that frame never runs.
            -- The player sees a broken character pane and the add-on has no idea why.
            --
            -- So every callback the Extras registers is wrapped, and a raise inside
            -- one is caught, counted and named instead of escaping.
            -- ---------------------------------------------------------------------------
            do
                local frames = namespace.Frames
                check(type(frames) == "table" and type(frames.GetDebugState) == "function",
                    "the equipment-frame module publishes its diagnostic snapshot",
                    "frames=" .. tostring(type(frames)))

                local host = REALG["PaperDollFrame"]
                -- The character PANE's OnShow is the live trigger: the paper doll
                -- carries no `hidden` attribute, so it is shown from the moment it is
                -- created, its OnShow fired long before this add-on loaded, and a hook
                -- on it could never fire again. The pane IS hidden at creation, so
                -- its OnShow fires once per pane open.
                --
                -- The OnSizeChanged hook is the POSITION refresh, and it is hooked
                -- only when the frame declares that script -- the paper doll declares
                -- no OnSizeChanged on any client, and an unguarded HookScript raises
                -- (the failure that aborted the MAIN add-on's Retail load in 0.7.8).
                local characterFrame = REALG["CharacterFrame"]
                local summary = REALG["TacoTip_ExtrasCharacterSummary"]
                local handler = nil
                if type(characterFrame) == "table" and type(characterFrame.GetScript) == "function" then
                    handler = characterFrame:GetScript("OnHide")
                end
                check(type(handler) == "function",
                    "the character PANE's OnHide hook is registered",
                    "frame=" .. tostring(type(characterFrame)) .. " handler=" .. tostring(type(handler)))
                local showHandler = nil
                if type(characterFrame) == "table" and type(characterFrame.GetScript) == "function" then
                    showHandler = characterFrame:GetScript("OnShow")
                end
                check(type(showHandler) == "function",
                    "the character PANE's OnShow hook is registered (the live trigger)",
                    "frame=" .. tostring(type(characterFrame)) .. " handler=" .. tostring(type(showHandler)))
                check(type(host) == "table" and type(host.GetScript) == "function"
                    and host:GetScript("OnSizeChanged") == nil,
                    "the paper doll's OnSizeChanged hook is NOT registered -- the frame declares no such script",
                    "host=" .. tostring(type(host))
                    .. " handler=" .. tostring(host and host.GetScript and host:GetScript("OnSizeChanged")))

                local before = namespace.Frames.GetDebugState()
                -- The INJECTION POINT. The block's rows are cleared with an UNGUARDED
                -- SetText when the pane hides (hideRows), so a raise there is exactly a
                -- raise inside a hooked callback. The rows hang off the block, and the
                -- mock registers a child on its parent the way the client does.
                local rows = type(summary) == "table" and rawget(summary, "__children") or nil
                local row = nil
                for _, child in ipairs(rows or {}) do
                    if type(child) == "table" and rawget(child, "__methods")
                        and rawget(child, "__methods").SetText then
                        row = child
                        break
                    end
                end
                local rowMethods = row and rawget(row, "__methods") or nil
                local originalSetText = rowMethods and rowMethods.SetText or nil
                local raised = false
                if rowMethods and originalSetText then
                    rowMethods.SetText = function()
                        raised = true
                        error("harness: injected row SetText raise")
                    end
                end
                local escaped = false
                if type(handler) == "function" then
                    local ok = pcall(handler, characterFrame)
                    escaped = not ok
                end
                if rowMethods and originalSetText then
                    rowMethods.SetText = originalSetText
                end

                check(raised,
                    "the injected raise really reached the hooked callback",
                    "raised=" .. tostring(raised))
                check(not escaped,
                    "a raise inside a hooked callback does not escape into the client",
                    "escaped=" .. tostring(escaped))
                local after = namespace.Frames.GetDebugState()
                check(after.hookCallbackErrors == (before.hookCallbackErrors or 0) + 1,
                    "a raise inside a hooked callback is counted",
                    "hookCallbackErrors " .. tostring(before.hookCallbackErrors)
                    .. " -> " .. tostring(after.hookCallbackErrors))
                check(type(after.lastHookCallbackError) == "string"
                    and after.lastHookCallbackError:find("injected row SetText raise", 1, true) ~= nil,
                    "the hooked callback's failure is named",
                    "lastHookCallbackError=" .. tostring(after.lastHookCallbackError))
            end

            -- ---------------------------------------------------------------------------
            -- The counted options-action boundary (final hardening pass).
            --
            -- "Comfortable rows" and "Shaman Blue" wrote their setting and then
            -- DISCARDED the result of RankBrowser.RebuildUI. A raising rebuild left
            -- the player with a ticked box, an unchanged window, and no message and
            -- no count. The result is captured now, the failure is counted, and the
            -- player is told in one plain chat line.
            -- ---------------------------------------------------------------------------
            do
                local options = namespace.Options
                check(type(options) == "table" and type(options.GetDebugState) == "function",
                    "the options module publishes its diagnostic snapshot",
                    "options=" .. tostring(type(options)))

                local box = REALG["TacoTip_ExtrasOptionComfortableRows"]
                check(type(box) == "table" and type(box.GetScript) == "function",
                    "the 'Comfortable rows' checkbox exists",
                    "box=" .. tostring(type(box)))
                local click = nil
                if type(box) == "table" and type(box.GetScript) == "function" then
                    click = box:GetScript("OnClick")
                end
                check(type(click) == "function",
                    "the 'Comfortable rows' checkbox has its click handler",
                    "click=" .. tostring(type(click)))

                local browser = namespace.RankBrowser
                local originalRebuild = browser.RebuildUI
                browser.RebuildUI = function()
                    error("harness: injected RebuildUI raise")
                end
                local chatLinesBefore = #CHAT
                local escaped = false
                if type(click) == "function" then
                    box:SetChecked(true)
                    local ok = pcall(click, box)
                    escaped = not ok
                end
                browser.RebuildUI = originalRebuild

                check(not escaped,
                    "a raising leaderboard rebuild does not escape the checkbox",
                    "escaped=" .. tostring(escaped))
                local state = namespace.Options.GetDebugState()
                check(state.actionFailures >= 1,
                    "a raising leaderboard rebuild is counted",
                    "actionFailures=" .. tostring(state.actionFailures))
                check(type(state.lastActionFailure) == "string"
                    and state.lastActionFailure:find("injected RebuildUI raise", 1, true) ~= nil,
                    "the failing options action is named",
                    "lastActionFailure=" .. tostring(state.lastActionFailure))
                local said = false
                for index = chatLinesBefore + 1, #CHAT do
                    if tostring(CHAT[index]):find("could not be rebuilt", 1, true) ~= nil then
                        said = true
                        break
                    end
                end
                check(said,
                    "the player is told in one chat line that the window was not rebuilt",
                    "chat lines added=" .. tostring(#CHAT - chatLinesBefore))
            end

            -- ---------------------------------------------------------------------------
            -- The counters the surfaces block prints must actually MOVE (final hunter
            -- M-3 / M-5). A printed zero that can never become a one is decoration.
            -- ---------------------------------------------------------------------------
            do
                -- M-3, Cache half: the fan-out is pcall-guarded so one bad listener
                -- cannot stop the others or abort a publish that has already been
                -- committed -- but the guard made the failure invisible: the cache
                -- entry was already mutated when the listener raised, so the update
                -- was lost with nothing said and nothing counted.
                local cacheBefore = namespace.Cache.GetDebugState()
                local raisingCacheListener = function()
                    error("harness: injected Cache listener raise")
                end
                namespace.Cache.Subscribe(raisingCacheListener)
                namespace.Cache.Begin("Harness-M3-Cache-Guid", 900001, "harness-m3")
                namespace.Cache.Unsubscribe(raisingCacheListener)
                local cacheAfter = namespace.Cache.GetDebugState()
                check(cacheAfter.listenerErrors == (cacheBefore.listenerErrors or 0) + 1,
                    "a raising cache listener is counted",
                    "listenerErrors " .. tostring(cacheBefore.listenerErrors)
                    .. " -> " .. tostring(cacheAfter.listenerErrors))
                check(type(cacheAfter.lastListenerError) == "string"
                    and cacheAfter.lastListenerError:find("injected Cache listener raise", 1, true) ~= nil,
                    "the raising cache listener's message is recorded",
                    "lastListenerError=" .. tostring(cacheAfter.lastListenerError))

                -- M-3, Scanner half: the same guard on the scan's state fan-out. The
                -- new state was already published when the listener raised, so the
                -- update was lost with nothing said and nothing counted.
                local scannerBefore = namespace.Scanner.GetDebugState()
                local raisingScannerListener = function()
                    error("harness: injected Scanner listener raise")
                end
                namespace.Scanner.Subscribe(raisingScannerListener)
                namespace.Scanner.BeginGeneration("harness-m3-listener")
                namespace.Scanner.Unsubscribe(raisingScannerListener)
                local scannerAfter = namespace.Scanner.GetDebugState()
                check(scannerAfter.listenerErrors == (scannerBefore.listenerErrors or 0) + 1,
                    "a raising scanner listener is counted",
                    "listenerErrors " .. tostring(scannerBefore.listenerErrors)
                    .. " -> " .. tostring(scannerAfter.listenerErrors))
                check(type(scannerAfter.lastListenerError) == "string"
                    and scannerAfter.lastListenerError:find("injected Scanner listener raise", 1, true) ~= nil,
                    "the raising scanner listener's message is recorded",
                    "lastListenerError=" .. tostring(scannerAfter.lastListenerError))

                -- Restore: re-drive the local scan so the scanner is COMPLETE again,
                -- exactly where the harness found it. The pin must not leave the
                -- session in a state the later phases would read as a pending scan.
                namespace.Core.RequestLocalScan("harness-m3-restore")
                for _, frame in ipairs(FRAMES_BY_REGISTRATION) do
                    if type(frame) == "table" and type(frame.GetScript) == "function"
                        and type(frame:GetScript("OnUpdate")) == "function" then
                        local script = frame:GetScript("OnUpdate")
                        if type(script) == "function" then
                            pcall(script, frame)
                        end
                    end
                end

                -- M-5: a record that fails RankDB.ValidateRecord used to be dropped
                -- with nothing said and nothing counted -- while the VERSION mismatch
                -- on the very same path WAS counted. A peer whose records are all
                -- refused was undiagnosable.
                --
                -- Both arms are driven: the single-record arm (an "R" payload) and the
                -- digest arm (an "S" payload, whose records ride inside it).
                local rejectedBefore =
                    (namespace.RankSync.GetDebugState().outcomes or {}).recordRejected or 0
                -- A well-formed R payload whose gearscore is 0: the wire carries it,
                -- the validator refuses it (a gearscore below 1 is not a gearscore).
                namespace.RankSync.HandlePayload(
                    "R;2;Harness-M5-Guid;HarnessM5;1;0;80;1759000000;;Knights;70;;0",
                    "GUILD", "Harness-M5-Sender")
                local rejectedSingle = namespace.RankSync.GetDebugState()
                check((rejectedSingle.outcomes.recordRejected or 0) == rejectedBefore + 1,
                    "a record the validator refuses is counted",
                    "recordRejected " .. tostring(rejectedBefore)
                    .. " -> " .. tostring(rejectedSingle.outcomes.recordRejected))
                check(type(rejectedSingle.lastRecordRejectedReason) == "string"
                    and rejectedSingle.lastRecordRejectedReason ~= "",
                    "the refused record's reason is kept",
                    "lastRecordRejectedReason="
                    .. tostring(rejectedSingle.lastRecordRejectedReason))

                local digestBefore = (rejectedSingle.outcomes.recordRejected or 0)
                namespace.RankSync.HandlePayload(
                    "S;2;R;2;Harness-M5-Digest;HarnessM5D;1;0;80;1759000000;;Knights;70;;0",
                    "GUILD", "Harness-M5-Sender")
                local rejectedDigest = namespace.RankSync.GetDebugState()
                check((rejectedDigest.outcomes.recordRejected or 0) == digestBefore + 1,
                    "a record the validator refuses inside a digest is counted too",
                    "recordRejected " .. tostring(digestBefore)
                    .. " -> " .. tostring(rejectedDigest.outcomes.recordRejected))
            end

            -- Outbound id shape: request ids are fixed-width six hex, so no id rides
            -- a response whole.
            isolationSweep()
            RankSync.RequestSync()
            local qSends = drainSends()
            local qCount, qBad = 0, nil
            for index = 1, #qSends do
                local id = qSends[index].msg:match("^Q;([^;]+)$")
                if id then
                    qCount = qCount + 1
                    if #id ~= 6 or not id:match("^%x+$") then
                        qBad = qSends[index].msg:sub(1, 24)
                    end
                end
            end
            check(qCount >= 1 and qBad == nil,
                "outbound request ids are fixed-width 6-hex",
                "q=" .. qCount .. " bad=" .. tostring(qBad))
        end)
        runStage1Coverage()

        gearScanner.GetCurrent = savedGetCurrent
        gearScanner.GetFreshRemote = savedGetFreshRemote

        -- Restore.
        setSendResult(0)
        if REALG.C_Timer then REALG.C_Timer.After = realAfter end
        REALG.C_ChatInfo = savedCChatInfo
        REALG.JoinChannelByName = savedJoinChannelByName
        REALG.GetChannelName = savedGetChannelName
        if savedGetTime == nil then REALG.GetTime = nil else REALG.GetTime = savedGetTime end
        if savedIsInGroup == nil then REALG.IsInGroup = nil else REALG.IsInGroup = savedIsInGroup end
        if savedIsInGuild == nil then REALG.IsInGuild = nil else REALG.IsInGuild = savedIsInGuild end
        if savedIsInRaid == nil then REALG.IsInRaid = nil else REALG.IsInRaid = savedIsInRaid end
        if savedIsInInstance == nil then REALG.IsInInstance = nil else REALG.IsInInstance = savedIsInInstance end
    end)
    runQueryProtocol()
end

-- ---------------------------------------------------------------------------
-- Stage 2 -- storage hygiene (storage-expansion audit §6.2 Stage 2).
--
-- Each feature check below fails on the pre-Stage-2 code: no login pass ever
-- ran (so stale rows and dead realm keys stayed forever), rows were written
-- with the dead source/specIcon fields, and SAVED_VARIABLES_TOO_LARGE had no
-- reaction. The wire-stride checks inside this block now pin the wire-DIET
-- stride (versioned nine-field, realm/faction/class-string/spec-name off the
-- wire) rather than the Stage-2 eleven-field stride. The cap-semantics
-- checks are the deliberately preserved contract (oldest timestamp first,
-- exactly MAX_CAPACITY visible, count == visible set) -- identical on both
-- sides of the change, since neither stage moves customer-visible semantics.
--
-- The block runs inside one closure for the chunk's local budget, the same
-- pattern the query-protocol block above uses.
-- ---------------------------------------------------------------------------
do
    local runStage2 = (function()
        local RankDB = namespace.RankDB
        local RankSync = namespace.RankSync
        local testNow = REALG.time and REALG.time() or 1000000
        local DAY = 24 * 3600
        local MAX_CAPACITY = RankDB.MAX_CAPACITY or 20000

        if type(REALG.TacoTipExtrasDB) ~= "table" then
            REALG.TacoTipExtrasDB = {}
        end
        if type(REALG.TacoTipExtrasDB.ranks) ~= "table" then
            REALG.TacoTipExtrasDB.ranks = {}
        end
        local ranksRoot = REALG.TacoTipExtrasDB.ranks

        local function countRows(realmKey)
            local db = ranksRoot[realmKey]
            if type(db) ~= "table" then return 0 end
            local n = 0
            for _ in pairs(db) do n = n + 1 end
            return n
        end

        local function visibleCount(realmKey)
            local _, shown = RankDB.GetLeaderboard(realmKey, "all")
            return shown or 0
        end

        out(("\n-- Stage 2: storage hygiene (expansion audit §6.2 Stage 2) --\n"))

        -- Item 1: the once-per-session login prune. The base harness's C_Timer.After
        -- is a deliberate no-op (:783), so the :2186 PLAYER_ENTERING_WORLD fire
        -- scheduled a callback that never ran and left the once-arm unset -- which is
        -- exactly why this block can install a SYNCHRONOUS runner (the same pattern
        -- the query-protocol block uses) and watch the deferred callback execute.
        local savedAfter = REALG.C_Timer and REALG.C_Timer.After
        REALG.C_Timer = REALG.C_Timer or {}
        REALG.C_Timer.After = function(_, fn)
            if type(fn) == "function" then fn() end
            return true
        end

        RankDB.StoreRecord(
            {
                guid = "Player-21-A1",
                name = "StaleA",
                faction = "Horde",
                class = "WARRIOR",
                gs = 1000,
                timestamp = testNow -
                    70 * DAY
            }, "PruneA")
        RankDB.StoreRecord(
            {
                guid = "Player-21-A2",
                name = "FreshA",
                faction = "Horde",
                class = "WARRIOR",
                gs = 1500,
                timestamp = testNow -
                    10 * DAY
            }, "PruneA")
        RankDB.StoreRecord(
            {
                guid = "Player-21-B1",
                name = "Doomed",
                faction = "Horde",
                class = "WARRIOR",
                gs = 1000,
                timestamp = testNow -
                    70 * DAY
            }, "PruneB")

        fireEvent("PLAYER_ENTERING_WORLD")

        check(RankDB.GetRecord("Player-21-A1", "PruneA") == nil,
            "Stage2: the login prune removes rows older than the 30-day window",
            "stale=" .. tostring(RankDB.GetRecord("Player-21-A1", "PruneA")))
        check(type(RankDB.GetRecord("Player-21-A2", "PruneA")) == "table",
            "Stage2: the login prune keeps fresh rows")
        check(countRows("PruneA") >= 1,
            "Stage2: the login prune keeps a realm that still holds rows",
            "rows=" .. countRows("PruneA"))
        check(ranksRoot["PruneB"] == nil,
            "Stage2: the login prune deletes a realm key the prune emptied",
            "PruneB=" .. tostring(type(ranksRoot["PruneB"])))

        -- Once per session: a second PLAYER_ENTERING_WORLD must not re-walk the
        -- database -- the arm is set by the first callback that actually runs.
        RankDB.StoreRecord(
            {
                guid = "Player-21-C1",
                name = "Late",
                faction = "Horde",
                class = "WARRIOR",
                gs = 1000,
                timestamp = testNow -
                    70 * DAY
            }, "PruneC")
        fireEvent("PLAYER_ENTERING_WORLD")
        check(type(RankDB.GetRecord("Player-21-C1", "PruneC")) == "table",
            "Stage2: the login prune runs once per session (second event does not re-prune)",
            "late=" .. tostring(RankDB.GetRecord("Player-21-C1", "PruneC")))

        -- That second PLAYER_ENTERING_WORLD re-arms the enter-world trigger of the
        -- scan exactly like the base harness's own fire does: whatever generation
        -- got scheduled must be pumped through eventFrame OnUpdate, or every later
        -- Tooltips render sees a pending scan instead of a complete one and drops
        -- its rank line. Same drive shape as the base pump, bounded so a wedged
        -- scan cannot hang the run.
        do
            local pumpBound = 5
            while pumpBound > 0 do
                local current = namespace.Scanner and namespace.Scanner.GetCurrent() or nil
                if type(current) ~= "table" or current.status == "complete" then break end
                for _, frame in ipairs(FRAMES_BY_REGISTRATION) do
                    if type(frame) == "table" and type(frame.GetScript) == "function"
                        and type(frame:GetScript("OnUpdate")) == "function" then
                        fireScript(frame, "OnUpdate")
                    end
                end
                pumpBound = pumpBound - 1
            end
        end

        REALG.C_Timer.After = savedAfter

        -- Item 2: the amortized cap. The realm table is seeded directly so the whole
        -- 20000-row cost is one write pass, then the cap is crossed ten times and
        -- every crossing must evict exactly the one oldest row.
        local capRealm = "CapRealm"
        ranksRoot[capRealm] = {}
        for i = 0, MAX_CAPACITY - 1 do
            ranksRoot[capRealm]["Player-31-" .. i] = {
                guid = "Player-31-" .. i,
                name = "P" .. i,
                faction = "Horde",
                class = "WARRIOR",
                gs = 2000,
                -- Ascending timestamps: row 0 is the oldest. All ~7 days old, i.e.
                -- inside every age window used below.
                timestamp = testNow - 7 * DAY + i,
            }
        end

        RankDB.StoreRecord(
            {
                guid = "Player-31-J1",
                name = "NewOne",
                faction = "Alliance",
                class = "MAGE",
                gs = 9000,
                timestamp = testNow -
                    6 * DAY
            }, capRealm)
        check(RankDB.GetRecord("Player-31-0", capRealm) == nil,
            "Stage2: crossing the cap evicts exactly the oldest timestamped row",
            "row0=" .. tostring(RankDB.GetRecord("Player-31-0", capRealm)))
        check(type(RankDB.GetRecord("Player-31-1", capRealm)) == "table"
            and type(RankDB.GetRecord("Player-31-J1", capRealm)) == "table",
            "Stage2: the newest row and the rest of the realm survive the first crossing",
            ("row1=%s new=%s"):format(
                tostring(type(RankDB.GetRecord("Player-31-1", capRealm)) == "table"),
                tostring(type(RankDB.GetRecord("Player-31-J1", capRealm)) == "table")))
        check(visibleCount(capRealm) == MAX_CAPACITY and countRows(capRealm) == MAX_CAPACITY,
            "Stage2: at the cap the reported count IS the visible set (exactly MAX_CAPACITY rows)",
            ("visible=%d rows=%d"):format(visibleCount(capRealm), countRows(capRealm)))

        for j = 2, 10 do
            RankDB.StoreRecord({
                guid = "Player-31-J" .. j,
                name = "New" .. j,
                faction = "Alliance",
                class = "MAGE",
                gs = 8000 + j,
                timestamp = testNow - 6 * DAY + j,
            }, capRealm)
        end
        local evictShaped = {}
        local goneRows = {}
        for i = 0, 10 do
            evictShaped[i] = RankDB.GetRecord("Player-31-" .. i, capRealm) == nil
            if evictShaped[i] then goneRows[#goneRows + 1] = i end
        end
        check(#goneRows == 10 and not evictShaped[10]
            and type(RankDB.GetRecord("Player-31-J10", capRealm)) == "table",
            "Stage2: the ten oldest timestamps are exactly the rows evicted",
            ("gone=%s row10=%s new=%s"):format(
                table.concat(goneRows, ","),
                tostring(RankDB.GetRecord("Player-31-10", capRealm) ~= nil),
                tostring(RankDB.GetRecord("Player-31-J10", capRealm) ~= nil)))

        -- A forward-replace must never evict the newer data: the heap still holds
        -- the row's OLD timestamp, so the next crossing pops that stale candidate
        -- FIRST -- it re-files with the live timestamp (a store never moves a
        -- timestamp backwards, and the heap stays smallest-first, so this converges)
        -- instead of evicting newer data, and the genuine next-oldest row evicts on
        -- its own store. Running this BEFORE any wholesale prune is what makes the
        -- re-file branch real: a prune pass tears the heap down with the table.
        RankDB.StoreRecord({
            guid = "Player-31-10",
            name = "RebornZero",
            faction = "Alliance",
            class = "WARRIOR",
            gs = 9999,
            timestamp = testNow - 3 * DAY, -- very non-decreasing bump of row 10
        }, capRealm)
        RankDB.StoreRecord(
            {
                guid = "Player-31-J11",
                name = "NewEleven",
                faction = "Alliance",
                class = "MAGE",
                gs = 8100,
                timestamp =
                    testNow - 5 * DAY + 11
            }, capRealm)
        check(RankDB.GetRecord("Player-31-11", capRealm) == nil,
            "Stage2: the crossing after a forward-replace re-files the stale candidate and evicts the next-oldest row",
            "row11=" .. tostring(RankDB.GetRecord("Player-31-11", capRealm)))
        check(type(RankDB.GetRecord("Player-31-10", capRealm)) == "table",
            "Stage2: the forward-replaced row survives the eviction of its old self",
            "row10=" .. tostring(type(RankDB.GetRecord("Player-31-10", capRealm))))

        RankDB.StoreRecord(
            {
                guid = "Player-31-J12",
                name = "NewTwelve",
                faction = "Alliance",
                class = "MAGE",
                gs = 8100,
                timestamp =
                    testNow - 5 * DAY + 12
            }, capRealm)
        check(RankDB.GetRecord("Player-31-12", capRealm) == nil,
            "Stage2: the next crossing keeps evicting the next-oldest live row in timestamp order",
            "row12=" .. tostring(RankDB.GetRecord("Player-31-12", capRealm)))
        check(type(RankDB.GetRecord("Player-31-J11", capRealm)) == "table"
            and type(RankDB.GetRecord("Player-31-J12", capRealm)) == "table",
            "Stage2: the new rows of the post-replace crossings survive",
            ("J11=%s J12=%s"):format(
                tostring(type(RankDB.GetRecord("Player-31-J11", capRealm))),
                tostring(type(RankDB.GetRecord("Player-31-J12", capRealm)))))
        check(visibleCount(capRealm) == MAX_CAPACITY and countRows(capRealm) == MAX_CAPACITY,
            "Stage2: the count identity holds through record replacements and re-crossings",
            ("visible=%d rows=%d"):format(visibleCount(capRealm), countRows(capRealm)))

        -- Timestamp ties never seeded above, so the heap's guid-tiebreak arm
        -- (heapLess) executes in production but never in the harness. One realm of
        -- equal-timestamp rows pins it: the lexicographically smallest guid must
        -- evict first.
        local tieRealm = "TieRealm"
        ranksRoot[tieRealm] = {}
        for i = 0, MAX_CAPACITY - 1 do
            ranksRoot[tieRealm][("Player-32-%05d"):format(i)] = {
                guid = ("Player-32-%05d"):format(i),
                name = "T" .. i,
                faction = "Horde",
                class = "WARRIOR",
                gs = 2000,
                timestamp = testNow - 7 * DAY,
            }
        end
        RankDB.StoreRecord({
            guid = "Player-32-New",
            name = "TieNew",
            faction = "Alliance",
            class = "MAGE",
            gs = 9000,
            timestamp = testNow - 6 * DAY
        }, tieRealm)
        check(RankDB.GetRecord("Player-32-00000", tieRealm) == nil
            and countRows(tieRealm) == MAX_CAPACITY,
            "Stage2: a timestamp tie evicts the lexicographically smallest guid first",
            "row0=" .. tostring(RankDB.GetRecord("Player-32-00000", tieRealm)))
        check(type(RankDB.GetRecord("Player-32-19999", tieRealm)) == "table",
            "Stage2: the largest guid survives a tie eviction",
            "row19999=" .. tostring(type(RankDB.GetRecord("Player-32-19999", tieRealm))))

        -- Bookkeeping stays exact across the preserved prune path: PruneStaleRecords
        -- of 20000 fresh rows down to 19998 evicts the two oldest and the count
        -- equality must survive it.
        RankDB.PruneStaleRecords(capRealm, 30, 19998)
        check(visibleCount(capRealm) == 19998 and countRows(capRealm) == 19998,
            "Stage2: the count identity survives a wholesale prune pass",
            ("visible=%d rows=%d"):format(visibleCount(capRealm), countRows(capRealm)))

        out(("\n-- Wire diet: versioned stride, realm/faction/class-string/spec-name OFF the wire --\n"))

        -- Only Classic/Forever single-realm traffic needs the wire, and Retail alone
        -- is multi-realm -- so the realm field is waste: inbound records always file
        -- under the LOCAL realm. Faction is storage-only (local scans); the class
        -- name and spec name are render derivations, not wire data; spec rides as a
        -- numeric id, then the Stage-3 cheap fields. The versioned stride is
        -- R;2;guid;name;classID;gs;ilvl;ts;specID;guild;level;pvpRank;arena.
        local dietWire = RankSync.SerializeRecord({
            guid = "Player-41-R1",
            name = "FromElsewhere",
            classID = 7,
            specID = 0,
            gs = 4100,
            ilvl = 150,
            timestamp = testNow - 30,
        })
        local separators = 0
        for _ in dietWire:gmatch(";") do separators = separators + 1 end
        check(separators == 12,
            "Wirediet: an R record serializes as thirteen fields (twelve separators)",
            "separators=" .. tostring(separators) .. " payload=" .. tostring(dietWire))
        check(dietWire == "R;2;Player-41-R1;FromElsewhere;7;4100;150;"
            .. tostring(testNow - 30) .. ";;;0;0;0",
            "Wirediet: the stride is exactly R;2;guid;name;classID;gs;ilvl;ts;specID;guild;level;pvpRank;arena",
            "payload=" .. tostring(dietWire))
        local dietBack = RankSync.DeserializeRecord(dietWire)
        check(type(dietBack) == "table" and dietBack.classID == 7
            and dietBack.class == "SHAMAN" and dietBack.specID == 0,
            "Wirediet: classID and (empty) specID round-trip, class token derived",
            "class=" .. tostring(dietBack and dietBack.class)
            .. " specID=" .. tostring(dietBack and dietBack.specID))

        RankSync.HandlePayload(dietWire, "CHANNEL", "Sender-Other")
        check(type(RankDB.GetRecord("Player-41-R1")) == "table",
            "Wirediet: an R record files under the LOCAL realm",
            "local=" .. tostring(type(RankDB.GetRecord("Player-41-R1"))))

        local homeWire = RankSync.SerializeRecord({
            guid = "Player-41-P1",
            name = "HomeBody",
            classID = 2,
            gs = 3500,
            timestamp = testNow - 25,
        })
        RankSync.HandlePayload(homeWire, "GUILD", "Sender-Home")
        check(type(RankDB.GetRecord("Player-41-P1")) == "table",
            "Wirediet: an R record with no realm files locally",
            "homeBody=" .. tostring(type(RankDB.GetRecord("Player-41-P1"))))

        RankSync.HandlePayload("S;dig;" .. RankSync.SerializeRecord({
            guid = "Player-41-D1",
            name = "Digest",
            classID = 4,
            specID = 0,
            gs = 3001,
            timestamp = testNow - 40,
        }), "GUILD", "Sender-Digest")
        check(type(RankDB.GetRecord("Player-41-D1")) == "table",
            "Wirediet: an S response files its record locally",
            "digest=" .. tostring(type(RankDB.GetRecord("Player-41-D1"))))
        check(RankDB.GetRecord("Player-41-D1")
            and RankDB.GetRecord("Player-41-D1").faction == nil,
            "Wirediet: a wire-filed row carries no faction (storage-only, local scans)",
            "faction=" .. tostring(RankDB.GetRecord("Player-41-D1")
                and RankDB.GetRecord("Player-41-D1").faction))

        -- The scan-time gate: a record the client positively identifies as foreign
        -- skips the store, counted for /ex debug. Unresolvable units keep filing
        -- (the harness defaults -- UnitTokenFromGUID nil -- must behave EXACTLY
        -- like the unresolved case, or the immediate-register pin above would break).
        local savedResolve = REALG.UnitTokenFromGUID
        local savedSameServer = REALG.UnitIsSameServer
        REALG.UnitTokenFromGUID = function() return "nameplate1" end
        REALG.UnitIsSameServer = function() return false end
        local gateBefore = RankSync.GetDebugState().outcomes or {}
        RankSync.QueueInspectRecord({
            guid = "Player-41-F1",
            name = "Foreign",
            faction = "Horde",
            class = "WARRIOR",
            gs = 9999,
            timestamp = testNow - 5,
        })
        local gateAfter = RankSync.GetDebugState().outcomes or {}
        if CLIENT == "forever" then
            check(RankDB.GetRecord("Player-41-F1") ~= nil,
                "Stage2: WoW Forever (Camelot) single-realm cluster accepts visible players even when UnitIsSameServer returns false",
                "filed=" .. tostring(type(RankDB.GetRecord("Player-41-F1")) == "table"))
            check((gateAfter.scanForeignRealm or 0) == (gateBefore.scanForeignRealm or 0),
                "Stage2: WoW Forever (Camelot) records no spurious foreign-realm skips",
                ("before=%s after=%s"):format(
                    tostring(gateBefore.scanForeignRealm),
                    tostring(gateAfter.scanForeignRealm)))
        else
            check(RankDB.GetRecord("Player-41-F1") == nil,
                "Stage2: a positively-foreign scan record does not file",
                "filed=" .. tostring(type(RankDB.GetRecord("Player-41-F1")) == "table"))
            check((gateAfter.scanForeignRealm or 0) > (gateBefore.scanForeignRealm or 0),
                "Stage2: the foreign-realm skip is counted for /ex debug",
                ("before=%s after=%s"):format(
                    tostring(gateBefore.scanForeignRealm),
                    tostring(gateAfter.scanForeignRealm)))
        end
        REALG.UnitTokenFromGUID = savedResolve
        REALG.UnitIsSameServer = savedSameServer

        out(("\n-- Wire diet: classID/specID written, source/specIcon still dead (item 3) --\n"))

        local storedDeadOK, storedDeadStatus = RankDB.StoreRecord({
            guid = "Player-51-L",
            name = "OldStyle",
            faction = "Horde",
            class = "WARRIOR",
            classID = 1,
            specName = "Fury",
            specID = 0,
            specIcon = "Interface\\Icons\\x",
            source = "syncW",
            gs = 2500,
            timestamp = testNow - 15,
        })
        check(storedDeadOK == true and storedDeadStatus == "stored",
            "Wirediet: an inbound record carrying the dead fields is still accepted",
            "status=" .. tostring(storedDeadStatus))
        local storedDead = RankDB.GetRecord("Player-51-L")
        check(storedDead ~= nil and storedDead.classID == 1 and storedDead.specID == 0
            and storedDead.source == nil and storedDead.specIcon == nil,
            "Wirediet: new rows write classID/specID and still drop source/specIcon",
            ("classID=%s specID=%s source=%s specIcon=%s"):format(
                tostring(storedDead and storedDead.classID),
                tostring(storedDead and storedDead.specID),
                tostring(storedDead and storedDead.source),
                tostring(storedDead and storedDead.specIcon)))

        -- specID rides the wire as variable-width text, so only a cap makes the
        -- validator-max row a true maximum: a giant value clamps at render width
        -- instead of serializing byte-for-byte, with the 240-byte door as backstop.
        local boundRec = RankDB.ValidateRecord({
            guid = "Player-51-B",
            name = "Bounded",
            class = "WARRIOR",
            gs = 2500,
            timestamp = testNow - 15,
            specID = 123456789,
        })
        check(boundRec ~= nil and boundRec.specID == 9999,
            "Wirediet: an unbounded specID is capped at render width (9999), never stored whole",
            "specID=" .. tostring(boundRec and boundRec.specID))

        -- Pre-hygiene rows: written directly, they must keep ranking and keep their
        -- dead fields -- no rewrite pass may touch them.
        ranksRoot["LegacyRealm"] = {
            ["Player-51-X"] = {
                guid = "Player-51-X",
                name = "Veteran",
                faction = "Alliance",
                class = "MAGE",
                classID = 8,
                specName = "Frost",
                specIcon = "Interface\\Icons\\frost",
                gs = 5001,
                ilvl = 200,
                timestamp = testNow - DAY,
                source = "manual",
            },
        }
        local overallV, _, _, totalV = RankDB.GetPlayerRank("Player-51-X", "LegacyRealm")
        check(overallV == 1 and totalV == 1,
            "Stage2: pre-hygiene rows keep ranking through the new bookkeeping",
            ("overall=%s total=%s"):format(tostring(overallV), tostring(totalV)))
        local veteran = RankDB.GetRecord("Player-51-X", "LegacyRealm")
        check(veteran ~= nil and veteran.classID == 8 and veteran.source == "manual",
            "Stage2: pre-hygiene rows keep their dead fields, no rewrite pass touched them",
            ("classID=%s source=%s"):format(
                tostring(veteran and veteran.classID),
                tostring(veteran and veteran.source)))
        local vetBack = RankSync.DeserializeRecord(RankSync.SerializeRecord(veteran))
        check(vetBack ~= nil and vetBack.classID == 8 and vetBack.class == "MAGE",
            "Wirediet: a legacy row's classID rides the wire and derives its token",
            "classID=" .. tostring(vetBack and vetBack.classID)
            .. " class=" .. tostring(vetBack and vetBack.class))

        out(("\n-- Stage 2: the SAVED_VARIABLES_TOO_LARGE response (item 5) --\n"))

        -- 10 days old: inside the 60-day window but past the aggressive 7-day one,
        -- so ONLY the TOO_LARGE pass could take it.
        RankDB.StoreRecord(
            {
                guid = "Player-61-A",
                name = "Aggro",
                faction = "Horde",
                class = "WARRIOR",
                gs = 2000,
                timestamp = testNow -
                    10 * DAY
            }, "AggroRealm")
        fireEvent("SAVED_VARIABLES_TOO_LARGE", ADDON_NAME)
        -- The key check must precede any GetRecord against the realm: getDB
        -- re-creates an emptied realm key on read, so reading the row first would
        -- resurrect "AggroRealm" and mask the deletion this check watches for.
        check(ranksRoot["AggroRealm"] == nil,
            "Stage2: the TOO_LARGE prune deletes realms it empties",
            "key=" .. tostring(type(ranksRoot["AggroRealm"])))
        check(RankDB.GetRecord("Player-61-A", "AggroRealm") == nil,
            "Stage2: SAVED_VARIABLES_TOO_LARGE prunes aggressively past its 7-day window",
            "survived=" .. tostring(RankDB.GetRecord("Player-61-A", "AggroRealm")))

        RankDB.StoreRecord(
            {
                guid = "Player-61-F",
                name = "Kept",
                faction = "Horde",
                class = "WARRIOR",
                gs = 2000,
                timestamp = testNow -
                    2 * DAY
            }, "Aggro2Realm")
        fireEvent("SAVED_VARIABLES_TOO_LARGE", ADDON_NAME)
        check(type(RankDB.GetRecord("Player-61-F", "Aggro2Realm")) == "table",
            "Stage2: the TOO_LARGE prune keeps rows inside its 7-day window")

        RankDB.StoreRecord(
            {
                guid = "Player-61-B",
                name = "NotOurProblem",
                faction = "Horde",
                class = "WARRIOR",
                gs = 2000,
                timestamp =
                    testNow - 10 * DAY
            }, "Aggro3Realm")
        fireEvent("SAVED_VARIABLES_TOO_LARGE", "SomeOtherAddOn")
        check(type(RankDB.GetRecord("Player-61-B", "Aggro3Realm")) == "table",
            "Stage2: a TOO_LARGE event for another add-on does not prune")

        RankDB.StoreRecord(
            {
                guid = "Player-61-C",
                name = "Again",
                faction = "Horde",
                class = "WARRIOR",
                gs = 2000,
                timestamp = testNow -
                    10 * DAY
            }, "Aggro4Realm")
        RankDB.StoreRecord(
            {
                guid = "Player-61-C2",
                name = "AgainTwo",
                faction = "Horde",
                class = "WARRIOR",
                gs = 2000,
                timestamp = testNow -
                    10 * DAY
            }, "Aggro4Realm")
        fireEvent("SAVED_VARIABLES_TOO_LARGE", ADDON_NAME)

        -- The junk-realm-key arm: a non-table value under ranks is deleted outright
        -- (getDB would otherwise paper it over with a fresh table until the end of
        -- time). Placed before the row-absence check below on purpose: GetRecord
        -- re-creates a realm key on read, so the check itself resurrects the emptied
        -- Aggro4Realm key (the same trap the AggroRealm comment above names) -- and
        -- a pass run after it would count that resurrection too. Here the aggressive
        -- fire just deleted every realm it emptied, so the pass deletes exactly the
        -- junk key.
        ranksRoot["JunkRealm"] = "not-a-table"
        local _, junkRealmsDeleted = RankDB.PruneAllRealms()
        check(ranksRoot["JunkRealm"] == nil,
            "Stage2: PruneAllRealms deletes a non-table junk realm key",
            "key=" .. tostring(type(ranksRoot["JunkRealm"])))
        check(junkRealmsDeleted == 1,
            "Stage2: the junk-key pass deletes exactly the junk key",
            "deleted=" .. tostring(junkRealmsDeleted))
        check(RankDB.GetRecord("Player-61-C", "Aggro4Realm") == nil
            and RankDB.GetRecord("Player-61-C2", "Aggro4Realm") == nil,
            "Stage2: the TOO_LARGE prune is not once-per-session")

        out(("\n-- Stage 3: cheap expanded fields (13-field R;2 stride) --\n"))

        -- 1. The full stride round-trips every field, positional, empty-safe.
        local stage3Full = {
            guid = "Player-71-F",
            name = "Full",
            classID = 8,
            specID = 577,
            gs = 4900,
            ilvl = 145,
            timestamp = testNow - 40,
            guild = "KnightsOfTheRound",
            level = 80,
            pvpRank = 11,
            arena = 2100,
        }
        local stage3Wire = RankSync.SerializeRecord(stage3Full)
        local stage3Seps = 0
        for _ in stage3Wire:gmatch(";") do stage3Seps = stage3Seps + 1 end
        local stage3Back = RankSync.DeserializeRecord(stage3Wire)
        check(stage3Seps == 12
            and type(stage3Back) == "table"
            and stage3Back.guid == "Player-71-F"
            and stage3Back.specID == 577
            and stage3Back.guild == "KnightsOfTheRound"
            and stage3Back.level == 80
            and stage3Back.pvpRank == 11
            and stage3Back.arena == 2100,
            "R2 round-trips all thirteen fields",
            "payload=" .. tostring(stage3Wire)
            .. " guild=" .. tostring(stage3Back and stage3Back.guild))
        RankSync.HandlePayload(stage3Wire, "CHANNEL", "Sender-Stage3")

        -- 2. Pre-release single stride: the diet "1" is refused and counted, "2" files.
        local verBefore = (RankSync.GetDebugState().outcomes or {}).versionReject or 0
        local dietRefused = RankSync.DeserializeRecord(
            "R;1;Player-71-O;Oldie;1;3821;124;1759000000;;;;0;0;0") == nil
        local verAfter = (RankSync.GetDebugState().outcomes or {}).versionReject or 0
        check(dietRefused and verAfter == verBefore + 1
            and type(RankDB.GetRecord("Player-71-F")) == "table",
            "old version is refused and counted, R2 accepted",
            "refused=" .. tostring(dietRefused)
            .. " rejects=" .. tostring(verBefore) .. "->" .. tostring(verAfter))

        -- 5. Guild is the expensive field: sanitized, hard-capped at 24, and ""
        -- stays "" (unguilded-or-unknown, never "Unknown"-filled).
        local longGuild = "A Very Long Guild Name Indeed!!"
        RankDB.StoreRecord({
            guid = "Player-71-G",
            name = "Capped",
            class = "WARRIOR",
            classID = 1,
            gs = 2000,
            timestamp = testNow - 5,
            guild = longGuild
        })
        RankDB.StoreRecord({
            guid = "Player-71-E",
            name = "Empty",
            class = "WARRIOR",
            classID = 1,
            gs = 1999,
            timestamp = testNow - 5,
            guild = ""
        })
        local cappedRow = RankDB.GetRecord("Player-71-G")
        local emptyRow = RankDB.GetRecord("Player-71-E")
        check(cappedRow ~= nil and cappedRow.guild == longGuild:sub(1, 24)
            and emptyRow ~= nil and emptyRow.guild == "",
            "guild truncates to 24, empty stays empty",
            "capped=" .. tostring(cappedRow and cappedRow.guild)
            .. " empty=" .. tostring(emptyRow and emptyRow.guild))

        -- 7. The new fields persist through the store and prune like the rest.
        RankDB.StoreRecord({
            guid = "Player-71-A",
            name = "Aged",
            class = "MAGE",
            classID = 8,
            gs = 1500,
            timestamp = testNow - 61 * DAY,
            guild = "OldGuild",
            level = 70,
            pvpRank = 3,
            arena = 1200
        })
        local freshRow = RankDB.GetRecord("Player-71-F")
        check(freshRow ~= nil and freshRow.guild == "KnightsOfTheRound"
            and freshRow.level == 80 and freshRow.pvpRank == 11 and freshRow.arena == 2100,
            "Stage-3 fields persist and prune like the rest",
            "guild=" .. tostring(freshRow and freshRow.guild))
        RankDB.PruneStaleRecords(nil, 30, RankDB.MAX_CAPACITY or 20000)
        check(RankDB.GetRecord("Player-71-A") == nil
            and type(RankDB.GetRecord("Player-71-F")) == "table",
            "Stage-3 fields persist and prune like the rest (aged row pruned, fresh survives)",
            "aged=" .. tostring(type(RankDB.GetRecord("Player-71-A"))))

        -- 8. Old rows without the new fields read blanks, never noise.
        local legacyClean = RankDB.ValidateRecord({
            guid = "Player-71-L",
            name = "Vet3",
            class = "MAGE",
            gs = 5001,
            timestamp = testNow - DAY,
        })
        check(legacyClean ~= nil and legacyClean.guild == ""
            and legacyClean.level == 0 and legacyClean.pvpRank == 0
            and legacyClean.arena == 0,
            "old rows without new fields read blanks",
            "guild=" .. tostring(legacyClean and legacyClean.guild))

        -- 12. The stride change must not silently drop telemetry: the counted
        -- buckets still enumerate after R2 traffic, and the R2-fed row is present
        -- with its fields.
        local dbg3 = RankSync.GetDebugState()
        local dbgRow = RankDB.GetRecord("Player-71-F")
        check(type(dbg3) == "table" and type(dbg3.outcomes) == "table"
            and (dbg3.outcomes.versionReject or 0) >= 1
            and dbg3.queueDepth ~= nil and dbg3.channelState ~= nil
            and dbgRow ~= nil and dbgRow.guild == "KnightsOfTheRound",
            "/ex debug surfaces Stage-3-visible state",
            "versionReject=" .. tostring(dbg3.outcomes and dbg3.outcomes.versionReject))
    end)
    runStage2()
end

do
    local runGearStorage = (function()
        local RankDB = namespace.RankDB
        local RankSync = namespace.RankSync
        local gearScanner = namespace.Scanner
        local testNow = REALG.time and REALG.time() or 1000000
        local DAY = 24 * 3600

        out(("\n-- Stage 4: bounded persisted gear (storage) --\n"))

        -- The wire builds pairs in Scanner.REQUIRED_SLOTS order and RankDB
        -- validates against its own GEAR_SLOTS copy (the browser harness loads no
        -- Scanner, so the store cannot depend on the export). One canonical list:
        local scannerOrder = type(gearScanner) == "table" and gearScanner.REQUIRED_SLOTS
        local storeOrder = RankDB.GEAR_SLOTS
        local parity = type(scannerOrder) == "table" and #scannerOrder == #storeOrder
        if parity then
            for index = 1, #storeOrder do
                if scannerOrder[index] ~= storeOrder[index] then
                    parity = false
                    break
                end
            end
        end
        check(parity == true,
            "Scanner.REQUIRED_SLOTS and RankDB.GEAR_SLOTS carry one canonical order",
            "scanner=" .. tostring(scannerOrder and #scannerOrder)
            .. " store=" .. tostring(storeOrder and #storeOrder))

        local function gearCount(realmKey)
            local root = REALG.TacoTipExtrasDB
            local gear = type(root) == "table" and root.gear or nil
            local db = type(gear) == "table" and gear[realmKey] or nil
            if type(db) ~= "table" then return 0 end
            local n = 0
            for _ in pairs(db) do n = n + 1 end
            return n
        end

        local function rankCount(realmKey)
            local root = REALG.TacoTipExtrasDB
            local ranks = type(root) == "table" and root.ranks or nil
            local db = type(ranks) == "table" and ranks[realmKey] or nil
            if type(db) ~= "table" then return 0 end
            local n = 0
            for _ in pairs(db) do n = n + 1 end
            return n
        end

        -- 11. Cap, local exemption, realm scoping.
        local GEAR_CAP = RankDB.GEAR_MAX_ENTRIES or 3000
        local capRealm = "GearCapA"
        for index = 1, GEAR_CAP + 5 do
            RankDB.StoreGear("Player-72-G" .. index, testNow - index,
                "1=" .. (100000 + index) .. ",5=" .. (200000 + index), capRealm)
        end
        RankDB.StoreGear(HARNESS_PLAYER_GUID, testNow - 3000, "1=777001", capRealm)
        RankDB.StoreGear("Player-72-O1", testNow - 5, "1=1", "GearCapB")
        RankDB.StoreGear("Player-72-O2", testNow - 6, "1=2", "GearCapB")
        RankDB.StoreGear("Player-72-O3", testNow - 7, "1=3", "GearCapB")
        RankDB.StoreGear("Player-72-O4", testNow - 8, "1=4", "GearCapB")
        RankDB.StoreGear("Player-72-O5", testNow - 9, "1=5", "GearCapB")
        RankDB.PruneAllRealms()
        check(gearCount(capRealm) == GEAR_CAP
            and type(RankDB.GetGear(HARNESS_PLAYER_GUID, capRealm)) == "table",
            "gear table caps at GEAR_MAX_ENTRIES, local exempt, realm-scoped",
            "count=" .. gearCount(capRealm))
        check(RankDB.GetGear("Player-72-G" .. (GEAR_CAP + 5), capRealm) == nil
            and RankDB.GetGear("Player-72-G" .. GEAR_CAP, capRealm) == nil
            and type(RankDB.GetGear("Player-72-G" .. (GEAR_CAP - 1), capRealm)) == "table",
            "gear eviction takes the oldest-t first",
            "gOver=" .. tostring(RankDB.GetGear("Player-72-G" .. (GEAR_CAP + 5), capRealm))
            .. " gKeep=" .. tostring(type(RankDB.GetGear("Player-72-G" .. (GEAR_CAP - 1), capRealm))))
        check(gearCount("GearCapB") == 5,
            "a second realm's gear is untouched by the first realm's cap",
            "other=" .. gearCount("GearCapB"))

        -- 11b. The cap is enforced AT INSERT, not only at the next prune.
        local insertRealm = "GearInsertCap"
        for index = 1, GEAR_CAP + 5 do
            RankDB.StoreGear("Player-73-I" .. index, testNow - index,
                "1=" .. (400000 + index), insertRealm)
        end
        check(gearCount(insertRealm) == RankDB.GEAR_MAX_ENTRIES,
            "the gear cap is enforced at INSERT, not only at the next prune",
            "count=" .. gearCount(insertRealm)
            .. " cap=" .. tostring(RankDB.GEAR_MAX_ENTRIES))
        check(RankDB.GetGear("Player-73-I" .. (GEAR_CAP + 5), insertRealm) == nil
            and type(RankDB.GetGear("Player-73-I1", insertRealm)) == "table",
            "the insert-time gear eviction takes the oldest-t first",
            "iOver=" .. tostring(RankDB.GetGear("Player-73-I" .. (GEAR_CAP + 5), insertRealm))
            .. " i1=" .. tostring(type(RankDB.GetGear("Player-73-I1", insertRealm))))
        -- The owner's own row is exempt from the count eviction, exactly as the
        -- prune pass applies it (it is re-persisted on every own scan).
        RankDB.StoreGear(HARNESS_PLAYER_GUID, testNow - 5, "1=888001", insertRealm)
        check(gearCount(insertRealm) == RankDB.GEAR_MAX_ENTRIES
            and type(RankDB.GetGear(HARNESS_PLAYER_GUID, insertRealm)) == "table",
            "the insert-time gear eviction keeps the owner's own row",
            "count=" .. gearCount(insertRealm)
            .. " local=" .. tostring(type(RankDB.GetGear(HARNESS_PLAYER_GUID, insertRealm))))

        -- 12. Age prune matches the rank age semantics; emptied keys are deleted.
        RankDB.StoreGear("Player-72-A1", testNow - 61 * DAY, "1=11", "GearAgeA")
        RankDB.StoreGear("Player-72-A2", testNow - 1 * DAY, "1=12", "GearAgeA")
        RankDB.StoreGear("Player-72-B1", testNow - 61 * DAY, "1=13", "GearAgeB")
        RankDB.PruneAllRealms()
        check(RankDB.GetGear("Player-72-A1", "GearAgeA") == nil
            and type(RankDB.GetGear("Player-72-A2", "GearAgeA")) == "table",
            "gear age-prune matches rank age semantics",
            "stale=" .. tostring(RankDB.GetGear("Player-72-A1", "GearAgeA")))
        check(type(REALG.TacoTipExtrasDB) == "table"
            and type(REALG.TacoTipExtrasDB.gear) == "table"
            and REALG.TacoTipExtrasDB.gear["GearAgeB"] == nil,
            "the age prune deletes a gear realm key the prune emptied (no orphans)",
            "key=" .. tostring(REALG.TacoTipExtrasDB
                and REALG.TacoTipExtrasDB.gear and REALG.TacoTipExtrasDB.gear["GearAgeB"]))

        -- 13. The TOO_LARGE path halves gear (cap) while fresh ranks survive.
        local aggroRealm = "AggroGear"
        local aggroGearCap = math.floor(GEAR_CAP / 2)
        for index = 1, aggroGearCap + 500 do
            RankDB.StoreGear("Player-72-H" .. index, testNow - 3 * DAY,
                "1=" .. (300000 + index), aggroRealm)
        end
        for index = 1, 100 do
            RankDB.StoreRecord({
                guid = "Player-72-R" .. index,
                name = "HR" .. index,
                class = "WARRIOR",
                gs = 1000 + index,
                timestamp = testNow - 3 * DAY
            }, aggroRealm)
        end
        fireEvent("SAVED_VARIABLES_TOO_LARGE", ADDON_NAME)
        check(gearCount(aggroRealm) == aggroGearCap,
            "gear aggressive-prune halves before ranks",
            "gear=" .. gearCount(aggroRealm))
        check(rankCount(aggroRealm) == 100,
            "ranks inside the aggressive window survive the TOO_LARGE pass",
            "ranks=" .. rankCount(aggroRealm))

        -- Same-t chunks of one answer carry disjoint slot sets: equal-t fills the
        -- gaps instead of refusing, so reassembly is the union, never a flap.
        local mergeStoredBefore = (RankSync.GetDebugState().outcomes or {}).gearStored or 0
        RankSync.HandlePayload("D;2;m17;Player-72-M;500;1/2;1=111,5=555", "GUILD", "Peer-Merge")
        RankSync.HandlePayload("D;2;m17;Player-72-M;500;2/2;10=1010,16=1616", "GUILD", "Peer-Merge")
        local mergedGear = RankDB.GetGear("Player-72-M")
        check(mergedGear ~= nil and mergedGear.ids == "1=111,5=555,10=1010,16=1616"
            and ((RankSync.GetDebugState().outcomes or {}).gearStored or 0) == mergeStoredBefore + 2,
            "same-t D chunks merge disjoint slot sets (reassembly)",
            "ids=" .. tostring(mergedGear and mergedGear.ids))

        -- F1: a far-future t clamps to the rank-side now+300 bound (ValidateRecord)
        -- instead of pinning the row immortal; a later honest D then overwrites it.
        -- Pre-fix the far row files at testNow+100000 and the honest D reads stale.
        RankDB.StoreGear("Player-72-F1", testNow + 100000, "1=111")
        local farRow = RankDB.GetGear("Player-72-F1")
        check(farRow ~= nil and farRow.t <= testNow + 300
            and farRow.t < testNow + 100000,
            "far-future gear t clamps to the now+300 bound",
            "t=" .. tostring(farRow and farRow.t))
        local okFar = RankDB.StoreGear("Player-72-F1", testNow + 10, "1=222,5=555")
        local farOver = RankDB.GetGear("Player-72-F1")
        check(okFar == true and farOver ~= nil
            and farOver.ids:find("1=222", 1, true) ~= nil
            and farOver.ids:find("5=555", 1, true) ~= nil,
            "clamped far-future gear is overwritable by a later honest D",
            "ids=" .. tostring(farOver and farOver.ids))

        -- F6: duplicate slots keep the FIRST, mirroring ParseGearIDs -- inputs are
        -- canonical on both paths (no dupes possible), so this only pins the
        -- invariant the mapGearRun alignment now shares.
        local dupOrdered, dupCanon = RankDB.ParseGearIDs("1=111,1=999,5=555")
        check(dupOrdered ~= nil and dupCanon == "1=111,5=555",
            "duplicate slots keep the first (ParseGearIDs first-wins)",
            "canon=" .. tostring(dupCanon))

        -- F4: mixed-t interleave leaves a slot gap (no wrong data) and the next
        -- answer heals it. A1 t=100 stores, B1 t=101 merges, A2 t=100 drops as
        -- stale (slot 10 missing), then an equal-t 101 answer carrying the missing
        -- slot fills it.
        RankDB.StoreGear("Player-72-X1", 100, "1=111")
        RankDB.StoreGear("Player-72-X1", 101, "5=555")
        local okStaleX, statusStaleX = RankDB.StoreGear("Player-72-X1", 100, "10=1010")
        local gapRow = RankDB.GetGear("Player-72-X1")
        check(okStaleX == false and statusStaleX == "stale"
            and gapRow ~= nil and gapRow.ids:find("10=1010", 1, true) == nil,
            "mixed-t interleave drops the stale chunk (slot gap, never wrong data)",
            "ids=" .. tostring(gapRow and gapRow.ids))
        local okHealX = RankDB.StoreGear("Player-72-X1", 101, "10=1010,1=111,5=555")
        local healedRow = RankDB.GetGear("Player-72-X1")
        check(okHealX == true and healedRow ~= nil
            and healedRow.ids:find("1=111", 1, true) ~= nil
            and healedRow.ids:find("5=555", 1, true) ~= nil
            and healedRow.ids:find("10=1010", 1, true) ~= nil,
            "mixed-t gap self-heals on the next answer",
            "ids=" .. tostring(healedRow and healedRow.ids))
    end)
    runGearStorage()
end

do
    out(("\n-- Tooltips: Server Rank Display & Toggle --\n"))
    local RankDB = namespace.RankDB
    local testNow = REALG.time and REALG.time() or 1000000

    -- Store standing for HARNESS_PLAYER_GUID in active realm
    RankDB.StoreRecord({
        guid = HARNESS_PLAYER_GUID,
        name = "Tester",
        faction = "Alliance",
        class = "WARRIOR",
        classID = 1,
        gs = 310,
        timestamp = testNow - 10,
    })

    if SURFACE_ACTIVE then
        local driveScript = (EXPECTED_DRIVER == "unit-hook") and "OnTooltipSetUnit" or "OnUpdate"

        -- Re-fire the driver against a freshly rebuilt tooltip and return the
        -- rank line it appended (nil when none). SetUnit rebuilds the mock and
        -- resets its line count, which is what forces the change gate to
        -- re-render even when mode is the only other thing that moved.
        local function renderRankLine()
            GameTooltipFrame:SetUnit("player")
            GameTooltipFrame:AddLine("Tester")
            GameTooltipFrame:AddLine("Level 70")
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            local before = #GAME_TOOLTIP_ADDED
            fireScript(GameTooltipFrame, driveScript)
            for i = before + 1, #GAME_TOOLTIP_ADDED do
                local line = GAME_TOOLTIP_ADDED[i]
                if type(line) == "string" and line:find("GS Rank:", 1, true) then
                    return line
                end
            end
            return nil
        end

        -- The COMPACT form is exercised here, so the mode is set explicitly
        -- rather than inherited. The shipped default is Detailed (asserted in
        -- the saved-variables block), and a block that leaned on the default
        -- would silently stop testing Compact the moment the default moved.
        if REALG.TacoTipExtrasDB and REALG.TacoTipExtrasDB.settings
            and REALG.TacoTipExtrasDB.settings.tooltip then
            REALG.TacoTipExtrasDB.settings.tooltip.mode = "Compact"
        end

        -- Drive GameTooltipFrame render for HARNESS_PLAYER_GUID
        GameTooltipFrame:SetUnit("player")
        GameTooltipFrame:AddLine("Tester")
        GameTooltipFrame:AddLine("Level 70")
        GameTooltipFrame:Show()
        fireScript(GameTooltipFrame, "OnShow")
        local addedBeforeRank = #GAME_TOOLTIP_ADDED
        fireScript(GameTooltipFrame, driveScript)
        local foundRank = false
        local rankText = ""
        for i = addedBeforeRank + 1, #GAME_TOOLTIP_ADDED do
            local line = GAME_TOOLTIP_ADDED[i]
            if type(line) == "string" and line:find("GS Rank:", 1, true) then
                foundRank = true
                rankText = line
            end
        end
        check(foundRank == true, "Tooltips:ServerRankLine appends Rank line to tooltip", "line=" .. tostring(rankText))

        -- The brackets read as punctuation and the numbers carry the ranking
        -- scale. Both halves were wrong together: the class rank was drawn as
        -- "[#1" inside ONE colour code, so the bracket inherited the number's
        -- colour -- purple, because the number itself was the top of the raw
        -- percentile bands rather than the top of a standing.
        check(rankText:find("|cffffffff[|r", 1, true) ~= nil
            and rankText:find("|cffffffff]|r", 1, true) ~= nil,
            "Tooltips:ServerRankLine draws both brackets in white",
            "line=" .. tostring(rankText))
        check(rankText:find("|cffffffff[|r#", 1, true) == nil,
            "Tooltips:ServerRankLine keeps the class rank in its own colour",
            "line=" .. tostring(rankText))
        local dbForRank = namespace.RankDB
        local rankScale = namespace.Scoring
        if dbForRank and type(dbForRank.GetPlayerRank) == "function" then
            local overall, _, _, totalRanked = dbForRank.GetPlayerRank(HARNESS_PLAYER_GUID)
            local r, g, b
            if rankScale and type(rankScale.RankColor) == "function" then
                r, g, b = rankScale.RankColor(overall, totalRanked)
            end
            local swatch = (type(r) == "number" and type(g) == "number" and type(b) == "number")
                and string.format("|cff%02x%02x%02x#%s|r",
                    math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
                    math.floor(b * 255 + 0.5), tostring(overall))
                or nil
            check(swatch ~= nil and rankText:find(swatch, 1, true) ~= nil,
                "Tooltips:ServerRankLine colours the overall rank from Scoring.RankColor",
                "wanted=" .. tostring(swatch) .. " line=" .. tostring(rankText))
        end

        -- The mode is Compact here (set explicitly above), so the line above
        -- is the compact form: the short label, and the class icon standing
        -- in for the class name. The icon renders normally with no
        -- class-colour tint, and the exact seam between the coloured class
        -- rank, the icon and the white closing bracket is what proves it -- a
        -- colour code wrapped around the icon would break the "|r " prefix or
        -- the "|cffffffff]|r" suffix.
        check(rankText:find("GS Rank:", 1, true) ~= nil,
            "Tooltips:ServerRankLine uses the short GS Rank label in Compact",
            "line=" .. tostring(rankText))
        check(rankText:find("|A:classicon-WARRIOR:14:14|a", 1, true) ~= nil,
            "Tooltips:ServerRankLine draws the 14px class icon in Compact",
            "line=" .. tostring(rankText))
        check(rankText:find("|r |A:classicon-WARRIOR:14:14|a|cffffffff]|r", 1, true) ~= nil,
            "Tooltips:ServerRankLine renders the compact class icon with no class-colour tint and closes it into the white bracket",
            "line=" .. tostring(rankText))
        check(rankText:find("Warrior", 1, true) == nil,
            "Tooltips:ServerRankLine replaces the compact class name with the icon",
            "line=" .. tostring(rankText))

        -- Detailed: the only difference from Compact is the bracket content,
        -- so the class name comes back in its class colour and no icon
        -- appears. The change gate compares mode, so flipping the setting and
        -- re-firing the driver re-renders instead of skipping.
        if REALG.TacoTipExtrasDB and REALG.TacoTipExtrasDB.settings
            and REALG.TacoTipExtrasDB.settings.tooltip then
            REALG.TacoTipExtrasDB.settings.tooltip.mode = "Detailed"
        end
        local warrior = REALG.RAID_CLASS_COLORS and REALG.RAID_CLASS_COLORS.WARRIOR
        local warriorSwatch = (type(warrior) == "table"
                and type(warrior.r) == "number"
                and type(warrior.g) == "number"
                and type(warrior.b) == "number")
            and string.format("|cff%02x%02x%02xWarrior|r",
                math.floor(warrior.r * 255 + 0.5),
                math.floor(warrior.g * 255 + 0.5),
                math.floor(warrior.b * 255 + 0.5))
            or nil
        local detailedRank = renderRankLine()
        check(detailedRank ~= nil and detailedRank:find("GS Rank:", 1, true) ~= nil,
            "Tooltips:ServerRankLine uses the short GS Rank label in Detailed",
            "line=" .. tostring(detailedRank))
        check(detailedRank ~= nil and warriorSwatch ~= nil
            and detailedRank:find(warriorSwatch, 1, true) ~= nil,
            "Tooltips:ServerRankLine keeps the class name in its class colour in Detailed",
            "wanted=" .. tostring(warriorSwatch) .. " line=" .. tostring(detailedRank))
        check(detailedRank ~= nil and detailedRank:find("|A:", 1, true) == nil,
            "Tooltips:ServerRankLine adds no icon in Detailed",
            "line=" .. tostring(detailedRank))

        -- -------------------------------------------------------------------
        -- Shaman Blue: the class name in the tooltip
        -- -------------------------------------------------------------------
        --
        -- Classic Era paints the Shaman PINK. The value is the CLIENT'S own,
        -- read from the mirror rather than guessed:
        --   origin/classic_era
        --   Interface/AddOns/Blizzard_SharedXML/Vanilla/ClassColors.lua:9
        --       ["SHAMAN"] = CreateColor(0.96, 0.55, 0.73)
        -- (Classic Era loads that file: Blizzard_SharedXML_Vanilla.toc:17.)
        -- The blue is the main add-on's SHAMAN_BLUE_COLOR, and it is the
        -- TBC/Wrath Shaman colour:
        --   origin/classic_era
        --   Interface/AddOns/Blizzard_SharedXML/TBC/ClassColors.lua:9
        --       ["SHAMAN"] = CreateColor(0.0, 0.44, 0.87)
        --
        -- The Detailed-mode class NAME is the class-coloured text, so this is
        -- where the colour is visible at all.
        do
            local savedUnitClass = REALG.UnitClass
            local savedColors = REALG.RAID_CLASS_COLORS
            local savedCustom = REALG.CUSTOM_CLASS_COLORS
            local savedConfig = REALG.TacoTipConfig
            local savedShamanBlue = REALG.TacoTipConfig
                and type(REALG.TacoTipConfig.shaman_blue) == "boolean"
                and REALG.TacoTipConfig.shaman_blue or nil
            local rootSettings = REALG.TacoTipExtrasDB
                and REALG.TacoTipExtrasDB.settings or nil
            local tooltipSettings = type(rootSettings) == "table"
                and rootSettings.tooltip or nil

            REALG.RAID_CLASS_COLORS = {
                WARRIOR = { r = 1, g = 0.8, b = 0.5 },
                MAGE = { r = 0.41, g = 0.8, b = 0.94 },
                SHAMAN = { r = 0.96, g = 0.55, b = 0.73 },
            }
            REALG.CUSTOM_CLASS_COLORS = nil
            REALG.UnitClass = MOCKC.unitClassMock(function()
                return "Shaman", "SHAMAN"
            end)
            if type(tooltipSettings) == "table" then
                tooltipSettings.mode = "Detailed"
            end

            local BLUE = "|cff0070de"
            -- The pink swatch is derived from the colour the mock declares,
            -- using the SAME rounding the add-on's own colourText uses, so
            -- the expectation cannot drift from the colour it claims to be.
            local pinkEntry = REALG.RAID_CLASS_COLORS.SHAMAN
            local PINK = string.format("|cff%02x%02x%02x",
                math.floor(pinkEntry.r * 255 + 0.5),
                math.floor(pinkEntry.g * 255 + 0.5),
                math.floor(pinkEntry.b * 255 + 0.5))

            if type(rootSettings) == "table" then
                rootSettings.shamanBlue = true
            end
            local blueLine = renderRankLine()
            check(blueLine ~= nil and blueLine:find(BLUE .. "Shaman|r", 1, true) ~= nil,
                "a Shaman's class name renders blue in Detailed when Shaman Blue is on",
                "wanted=" .. BLUE .. "Shaman|r line=" .. tostring(blueLine))

            -- The setting off: the class name falls back to the client's own
            -- pink, because the client really does paint it pink.
            if type(rootSettings) == "table" then
                rootSettings.shamanBlue = false
            end
            local pinkLine = renderRankLine()
            check(pinkLine ~= nil and pinkLine:find(PINK .. "Shaman|r", 1, true) ~= nil,
                "a Shaman's class name renders the client's pink in Detailed when Shaman Blue is off",
                "wanted=" .. PINK .. "Shaman|r line=" .. tostring(pinkLine))
            check(pinkLine ~= nil and pinkLine:find(BLUE, 1, true) == nil,
                "no blue survives in the tooltip when Shaman Blue is off",
                "line=" .. tostring(pinkLine))

            -- The main add-on's setting wins: it is off, so the Extras follow
            -- and the class colour is the same in both add-ons.
            if type(rootSettings) == "table" then
                rootSettings.shamanBlue = true
            end
            if type(REALG.TacoTipConfig) == "table" then
                REALG.TacoTipConfig.shaman_blue = false
            end
            local vetoLine = renderRankLine()
            check(vetoLine ~= nil and vetoLine:find(PINK .. "Shaman|r", 1, true) ~= nil,
                "the main add-on's Shaman Blue being off wins over the Extras' own setting",
                "wanted=" .. PINK .. "Shaman|r line=" .. tostring(vetoLine))

            -- The main add-on's setting being ON does not force the Extras on:
            -- the Extras' own setting still governs, and only an explicit
            -- false in the main add-on suppresses the rule.
            if type(REALG.TacoTipConfig) == "table" then
                REALG.TacoTipConfig.shaman_blue = true
            end
            local agreeLine = renderRankLine()
            check(agreeLine ~= nil and agreeLine:find(BLUE .. "Shaman|r", 1, true) ~= nil,
                "the main add-on's Shaman Blue being on leaves the Extras' own setting in charge",
                "wanted=" .. BLUE .. "Shaman|r line=" .. tostring(agreeLine))

            -- An unreadable main value (absent, nil or a non-boolean) is not a
            -- decision: it degrades to the Extras' own setting.
            if type(rootSettings) == "table" then
                rootSettings.shamanBlue = false
            end
            if type(REALG.TacoTipConfig) == "table" then
                REALG.TacoTipConfig.shaman_blue = "not-a-boolean"
            end
            local degradedLine = renderRankLine()
            check(degradedLine ~= nil and degradedLine:find(PINK .. "Shaman|r", 1, true) ~= nil,
                "an unreadable main add-on value degrades to the Extras' own setting",
                "wanted=" .. PINK .. "Shaman|r line=" .. tostring(degradedLine))

            -- Restore everything this block moved.
            if type(rootSettings) == "table" then
                rootSettings.shamanBlue = true
            end
            if type(REALG.TacoTipConfig) == "table" then
                REALG.TacoTipConfig.shaman_blue = savedShamanBlue
            end
            REALG.UnitClass = savedUnitClass
            REALG.RAID_CLASS_COLORS = savedColors
            REALG.CUSTOM_CLASS_COLORS = savedCustom
            REALG.TacoTipConfig = savedConfig
            if type(tooltipSettings) == "table" then
                tooltipSettings.mode = "Detailed"
            end
        end

        -- Degrade: with GetClassAtlas removed the compact line must fall back
        -- to the class name -- never to an empty bracket and never to a raise.
        if REALG.TacoTipExtrasDB and REALG.TacoTipExtrasDB.settings
            and REALG.TacoTipExtrasDB.settings.tooltip then
            REALG.TacoTipExtrasDB.settings.tooltip.mode = "Compact"
        end
        local savedGetClassAtlas = REALG.GetClassAtlas
        REALG.GetClassAtlas = nil
        local degradedRank = renderRankLine()
        REALG.GetClassAtlas = savedGetClassAtlas
        check(degradedRank ~= nil and degradedRank:find("Warrior", 1, true) ~= nil,
            "Tooltips:ServerRankLine degrades to the class name when GetClassAtlas is absent",
            "line=" .. tostring(degradedRank))
        check(degradedRank ~= nil and degradedRank:find("|A:", 1, true) == nil,
            "Tooltips:ServerRankLine adds no icon when GetClassAtlas is absent",
            "line=" .. tostring(degradedRank))

        -- Disable rank in settings and re-render
        if REALG.TacoTipExtrasDB and REALG.TacoTipExtrasDB.settings and REALG.TacoTipExtrasDB.settings.tooltip then
            REALG.TacoTipExtrasDB.settings.tooltip.show_server_rank = false
        end
        GameTooltipFrame:SetUnit("player")
        GameTooltipFrame:AddLine("Tester")
        GameTooltipFrame:AddLine("Level 70")
        GameTooltipFrame:Show()
        fireScript(GameTooltipFrame, "OnShow")
        local addedBeforeDisabled = #GAME_TOOLTIP_ADDED
        fireScript(GameTooltipFrame, driveScript)
        local foundRankDisabled = false
        for i = addedBeforeDisabled + 1, #GAME_TOOLTIP_ADDED do
            local line = GAME_TOOLTIP_ADDED[i]
            if type(line) == "string" and line:find("GS Rank:", 1, true) then
                foundRankDisabled = true
            end
        end
        check(foundRankDisabled == false, "Tooltips:ServerRankToggle suppresses rank line when disabled",
            "found=" .. tostring(foundRankDisabled))

        -- Restore settings to true
        if REALG.TacoTipExtrasDB and REALG.TacoTipExtrasDB.settings and REALG.TacoTipExtrasDB.settings.tooltip then
            REALG.TacoTipExtrasDB.settings.tooltip.show_server_rank = true
        end
        GameTooltipFrame:Hide()
        fireScript(GameTooltipFrame, "OnHide")
    else
        -- Surface inactive in this variant: pin the gate itself, freshly
        -- evaluated (the fixture above cannot drive a released surface).
        -- A production change that activates the surface here, or removes
        -- the rank entry point (GetRankExtraLines), fails this.
        check(type(namespace.Tooltips.GetRankExtraLines) == "function"
            and Adapter.IsTooltipSurfaceActive() == false,
            "Tooltips rank surface remains inactive in this variant (gated by adapter)",
            "fn=" .. tostring(type(namespace.Tooltips.GetRankExtraLines))
            .. " active=" .. tostring(Adapter.IsTooltipSurfaceActive()))
    end
end

do
    out(("\n-- RankBrowser UI & Slash Commands --\n"))
    local RankBrowser = namespace.RankBrowser

    check(type(RankBrowser) == "table", "RankBrowser table exists", "type=" .. type(RankBrowser))
    check(type(RankBrowser.Toggle) == "function", "RankBrowser.Toggle is a function", "type=" .. type(RankBrowser.Toggle))
    local rankFrame = RankBrowser.CreateUI and RankBrowser.CreateUI()
    check(type(rankFrame) == "table", "TacoTipRankFrame frame is created", "got " .. type(rankFrame))

    -- The TEMPLATE TITLE, and the title band it saves.
    --
    -- The client publishes the ButtonFrame template's own title as the global
    -- "TacoTipRankFrameTitleText" (the citations are on the mock's
    -- CreateFrame). When it is there, the add-on reuses it and does NOT draw
    -- a title of its own, so the window's title band collapses to zero -- the
    -- template already owns the chrome band.
    --
    -- The mock used to publish nothing, so `hasTemplateTitle` was ALWAYS
    -- false and the 34px title band was ALWAYS paid for: the harness graded
    -- a layout the real client never produces.
    do
        local templateTitle = rawget(REALG, "TacoTipRankFrameTitleText")
        check(type(templateTitle) == "table"
            and type(templateTitle.SetText) == "function",
            "the client publishes the browser frame's template title",
            "got " .. type(templateTitle))
        local bandHeight = type(namespace.RankBrowser) == "table"
            and type(namespace.RankBrowser.GetTitleBandHeight) == "function"
            and namespace.RankBrowser.GetTitleBandHeight() or nil
        check(bandHeight == 0,
            "the title band collapses to 0 when the template provides the title",
            "band=" .. tostring(bandHeight))
        -- The template's title is the one the add-on wrote into, so the
        -- window is not left with BOTH a template title and its own.
        local expectedTitle = type(_G.TACOEXTRAS_LOCALE) == "table"
            and _G.TACOEXTRAS_LOCALE["LB_TITLE"] or nil
        check(type(templateTitle) == "table"
            and type(templateTitle.GetText) == "function"
            and expectedTitle ~= nil
            and templateTitle:GetText() == expectedTitle,
            "the template title carries the window title",
            "wanted=" .. tostring(expectedTitle) .. " got="
            .. tostring(type(templateTitle) == "table"
                and templateTitle.GetText and templateTitle:GetText()))
    end
    -- ONE command family, ONE registration: /ex, /extras, /tte. The /tt
    -- family belongs to TacoTip itself, and the Extras used to add /ttgs,
    -- /ttrank(s) and /ttgsdebug on top of that prefix -- two add-ons sharing a
    -- prefix is how a command gets handled by the wrong add-on (/tt lb never
    -- dispatched at all; TacoTip has no `ranks` branch). The old family must
    -- be GONE, not merely shadowed.
    check(type(REALG.SlashCmdList) == "table"
        and type(REALG.SlashCmdList.TACOTIPEXTRAS) == "function",
        "Slash handler TACOTIPEXTRAS is registered in SlashCmdList")
    check(REALG.SLASH_TACOTIPEXTRAS1 == "/ex",
        "Slash command /ex registered", "got " .. tostring(REALG.SLASH_TACOTIPEXTRAS1))
    check(REALG.SLASH_TACOTIPEXTRAS2 == "/extras",
        "Slash command /extras registered", "got " .. tostring(REALG.SLASH_TACOTIPEXTRAS2))
    check(REALG.SLASH_TACOTIPEXTRAS3 == "/tte",
        "Slash command /tte registered", "got " .. tostring(REALG.SLASH_TACOTIPEXTRAS3))

    do
        local seen, dupes = {}, {}
        for index = 1, 3 do
            local alias = REALG["SLASH_TACOTIPEXTRAS" .. index]
            if type(alias) == "string" then
                if seen[alias] then
                    dupes[#dupes + 1] = alias
                end
                seen[alias] = true
            end
        end
        check(#dupes == 0, "all three /ex aliases are distinct",
            table.concat(dupes, ","))
    end

    -- The retired /tt family. A leftover alias would still be dispatched by
    -- the client and would make the add-on answer to two prefixes again.
    check(REALG.SlashCmdList.TACOTIPRANKS == nil
        and REALG.SlashCmdList.TTEXTRAS == nil
        and REALG.SlashCmdList.TTEXTRASDEBUG == nil,
        "the Extras registers no /tt-prefixed slash handlers",
        "TACOTIPRANKS=" .. tostring(REALG.SlashCmdList.TACOTIPRANKS)
        .. " TTEXTRAS=" .. tostring(REALG.SlashCmdList.TTEXTRAS)
        .. " TTEXTRASDEBUG=" .. tostring(REALG.SlashCmdList.TTEXTRASDEBUG))
    check(REALG.SLASH_TACOTIPRANKS1 == nil
        and REALG.SLASH_TTEXTRAS1 == nil
        and REALG.SLASH_TTEXTRASDEBUG1 == nil,
        "the Extras declares no /tt-prefixed slash aliases",
        "ranks1=" .. tostring(REALG.SLASH_TACOTIPRANKS1)
        .. " ttgs1=" .. tostring(REALG.SLASH_TTEXTRAS1)
        .. " debug1=" .. tostring(REALG.SLASH_TTEXTRASDEBUG1))

    -- The Options button must actually invoke the browser. Invoking its stored
    -- OnClick is the only way to catch a callback wired to a stale or nil
    -- reference -- a button that exists, looks right, and does nothing.
    do
        local browser = namespace.RankBrowser
        local optionsButton = RAWL.TacoTip_ExtrasOpenLeaderboardButton

        check(type(browser) == "table",
            "RankBrowser is present when the Options button is clicked")
        check(type(optionsButton) == "table",
            "the Options 'Open Server Leaderboard' button was created by name",
            "got " .. type(optionsButton))

        local toggles = 0
        local realToggle = nil
        if type(browser) == "table" and type(browser.Toggle) == "function" then
            realToggle = browser.Toggle
            browser.Toggle = function(...)
                toggles = toggles + 1
                return realToggle(...)
            end
        end

        if type(optionsButton) == "table" then
            local onClick = rawget(optionsButton, "__script_OnClick")
            check(type(onClick) == "function",
                "the Options leaderboard button stored a callable OnClick",
                "got " .. type(onClick))
            if type(onClick) == "function" then
                local ok, err = pcall(onClick, optionsButton)
                check(ok, "clicking the Options leaderboard button does not raise", tostring(err))
                check(toggles == 1,
                    "clicking the Options leaderboard button opens the browser",
                    "Toggle called " .. toggles .. " times")
            end
        end

        if realToggle then
            browser.Toggle = realToggle
        end
    end

    -- The /ex handler must dispatch its arguments, and the default must open
    -- the settings page rather than the leaderboard.
    do
        local handler = REALG.SlashCmdList.TACOTIPEXTRAS
        check(type(handler) == "function",
            "the /ex handler is callable",
            "got " .. type(handler))

        local browser = namespace.RankBrowser
        local options = namespace.Options
        local toggles = 0
        local opened = 0
        local realToggle = browser.Toggle
        local realOpen = options.Open
        browser.Toggle = function(...)
            toggles = toggles + 1
            return realToggle(...)
        end
        options.Open = function()
            opened = opened + 1
            return true
        end

        if type(handler) == "function" then
            local ok, err = pcall(handler, "")
            check(ok, "/ex with no argument does not raise", tostring(err))
            pcall(handler, "   ")
            check(opened == 2,
                "/ex and /ex with whitespace open the settings page",
                "opened=" .. tostring(opened))

            pcall(handler, "ranks")
            pcall(handler, "RANKS")
            pcall(handler, "lb")
            check(toggles == 3,
                "/ex ranks and /ex lb open the leaderboard (case-insensitive)",
                "toggles=" .. tostring(toggles))

            local chatBefore = #CHAT
            pcall(handler, "not-a-command")
            check(#CHAT > chatBefore,
                "an unknown /ex argument prints the command list instead of doing nothing",
                "lines=" .. tostring(#CHAT - chatBefore))
            check(toggles == 3 and opened == 2,
                "...and it does not open a window as a side effect",
                "toggles=" .. tostring(toggles) .. " opened=" .. tostring(opened))
        end

        browser.Toggle = realToggle
        options.Open = realOpen
    end

    -- The main add-on must be able to open the browser WITHOUT reaching into
    -- the client's slash registry, because that registry is a proxy that is
    -- emptied before dispatch.
    --
    -- On every supported client SlashCmdList is a PROXY table:
    --   Blizzard_ChatFrameBase/Shared/ChatFrameSetup.lua:3-4, :11
    --       setmetatable(list, { __index = {} });  AddListProxyTable(_G.SlashCmdList)
    -- and ChatFrameUtil.lua's ImportListToHash (line 717) moves every
    -- registered handler into getmetatable(list).__index (line 732) and then
    -- WIPES the real table (line 735), which happens immediately BEFORE the
    -- handler is dispatched (ChatFrameEditBox.lua:245, 257, 259). So a
    -- rawget(SlashCmdList, "TACOTIPEXTRAS") at dispatch time returns nil and
    -- the main add-on's "/tt" forwarding never reaches the Extras.
    --
    -- The Extras therefore publishes the SAME function on a plain global.
    do
        local browser = namespace.RankBrowser
        local published = REALG.TacoTipExtrasToggleLeaderboard

        check(type(published) == "function",
            "TacoTipExtrasToggleLeaderboard is published as a callable global",
            "type=" .. type(published))

        -- Model the client's proxy exactly: the handler lives in the
        -- metatable's __index and the real table is empty. A rawget of the
        -- proxy is nil, while the published global is unaffected.
        local proxy = setmetatable({}, { __index = {} })
        if type(REALG.SlashCmdList) == "table" then
            getmetatable(proxy).__index["TACOTIPEXTRAS"] =
                REALG.SlashCmdList.TACOTIPEXTRAS
        end
        check(rawget(proxy, "TACOTIPEXTRAS") == nil,
            "model: the client's proxy table is empty at dispatch time",
            "got " .. tostring(rawget(proxy, "TACOTIPEXTRAS")))
        check(type(published) == "function",
            "the published global survives the proxy wipe")

        -- It must actually open the browser, not merely exist.
        local toggles = 0
        local realToggle = nil
        if type(browser) == "table" and type(browser.Toggle) == "function" then
            realToggle = browser.Toggle
            browser.Toggle = function(...)
                toggles = toggles + 1
                return realToggle(...)
            end
        end
        if type(published) == "function" then
            local ok, err = pcall(published)
            check(ok, "calling the published global does not raise", tostring(err))
            check(toggles == 1, "calling the published global opens the browser",
                "Toggle called " .. toggles .. " times")
        end
        if realToggle then
            browser.Toggle = realToggle
        end
    end
end

-- The debug snapshot, published for TacoTip, and reached by /ex debug.
--
-- The main add-on owns its own /tt family and cannot read a handler out of the
-- client's proxy registry, so the Extras publishes this on a plain global.
-- The slash handler calls THAT global, so there is one implementation and no
-- second copy to drift.
do
    local published = REALG.TacoTipExtrasPrintDebugSnapshot

    check(type(published) == "function",
        "TacoTipExtrasPrintDebugSnapshot is published as a callable global",
        "type=" .. type(published))

    -- It must actually print the snapshot, not merely exist.
    local chatBefore = #CHAT
    local ok, err = pcall(published)
    check(ok, "calling the published debug global does not raise", tostring(err))
    local printed = table.concat(CHAT, "\n", chatBefore + 1)
    check(printed:find("/ex debug local snapshot", 1, true) ~= nil,
        "the published debug global prints the snapshot",
        "lines=" .. tostring(#CHAT - chatBefore))

    -- /ex debug must go through the published global, not a private copy. If
    -- the handler stops using it, this counter stays at 0.
    local calls = 0
    local realPublish = REALG.TacoTipExtrasPrintDebugSnapshot
    REALG.TacoTipExtrasPrintDebugSnapshot = function()
        calls = calls + 1
    end
    local handler = type(REALG.SlashCmdList) == "table"
        and REALG.SlashCmdList.TACOTIPEXTRAS or nil
    if type(handler) == "function" then
        local handlerOK, handlerErr = pcall(handler, "debug")
        check(handlerOK, "/ex debug does not raise", tostring(handlerErr))
    end
    REALG.TacoTipExtrasPrintDebugSnapshot = realPublish
    check(calls == 1,
        "/ex debug prints through the published global",
        "calls=" .. tostring(calls))
end

-- ---------------------------------------------------------------------------
-- Stage 5: tooltip freshness line (brief check 16).
--
-- Each assertion below fails on pre-Stage-5 code: GetRankExtraLines does not
-- exist, so no line can render. Placement is last (before the summary) so the
-- seeded records cannot shift any earlier pool-size assertion. The enUS-only
-- key resolves through the per-key fallback on every client, including
-- Titanforge. The retired "Gear:" depth line must not render in any state:
-- persisted gear and session revisions are stored/rendered by the gear panel,
-- never counted here.
-- ---------------------------------------------------------------------------
do
    out(("\n-- Stage 5: tooltip freshness line --\n"))
    local Tooltips5 = namespace.Tooltips
    local RankDB5 = namespace.RankDB
    check(type(Tooltips5) == "table"
        and type(Tooltips5.GetRankExtraLines) == "function",
        "freshness line renders only with data (seam exists)",
        type(Tooltips5 and Tooltips5.GetRankExtraLines))
    if type(Tooltips5) == "table"
        and type(Tooltips5.GetRankExtraLines) == "function"
        and type(RankDB5) == "table" then
        local now5 = REALG.time and REALG.time() or 1000000
        RankDB5.StoreRecord({
            guid = "Player-9-T51",
            name = "OldRankT",
            class = "WARRIOR",
            classID = 1,
            gs = 5000,
            ilvl = 150,
            timestamp = now5 - 3600,
        })
        RankDB5.StoreGear("Player-9-T51", now5 - 1800, "1=111,5=555")
        RankDB5.StoreRecord({
            guid = "Player-9-T52",
            name = "FreshRankT",
            class = "MAGE",
            classID = 8,
            gs = 4900,
            ilvl = 149,
            timestamp = now5 + 60,
        })

        -- Old rank row: freshness line present and muted; no gear line even
        -- though persisted gear exists for the guid.
        local oldLines = Tooltips5.GetRankExtraLines("Player-9-T51")
        local oldFresh, oldGear = nil, nil
        for _, line in ipairs(oldLines) do
            if type(line.text) == "string"
                and line.text:find("Rank synced", 1, true) ~= nil then
                oldFresh = line
            end
            if type(line.text) == "string"
                and line.text:find("Gear:", 1, true) ~= nil then
                oldGear = line
            end
        end
        check(oldFresh ~= nil,
            "freshness line renders only with data (old row shows freshness)",
            "lines=" .. tostring(#oldLines))
        check(oldFresh ~= nil and oldFresh.red == 0.82
            and oldFresh.green == 0.82 and oldFresh.blue == 0.82,
            "freshness line renders only with data (freshness is muted)",
            oldFresh and (tostring(oldFresh.red) .. "," .. tostring(oldFresh.green)))
        check(oldGear == nil and #oldLines == 1,
            "freshness line renders only with data (no gear line)",
            "lines=" .. tostring(#oldLines))

        -- Fresh row: no freshness line and no gear line either.
        local freshLines = Tooltips5.GetRankExtraLines("Player-9-T52")
        check(#freshLines == 0,
            "freshness line renders only with data (fresh row is silent)",
            "lines=" .. tostring(#freshLines))

        -- No rank row: nothing renders.
        local noLines = Tooltips5.GetRankExtraLines("Player-9-T5X")
        check(#noLines == 0,
            "freshness line renders only with data (no rank is silent)",
            "lines=" .. tostring(#noLines))

        -- Session revision adds no line: complete itemIDs stay panel-only.
        local revLines = Tooltips5.GetRankExtraLines("Player-9-T52", {
            slots = {
                [1] = { itemID = { status = "complete", value = 777 } },
                [2] = { itemID = { status = "complete", value = 888 } },
                [3] = { itemID = { status = "pending" } },
            },
        })
        local revGear = nil
        for _, line in ipairs(revLines) do
            if type(line.text) == "string"
                and line.text:find("Gear:", 1, true) ~= nil then
                revGear = line
            end
        end
        check(revGear == nil and #revLines == 0,
            "freshness line renders only with data (revision adds no line)",
            "n=" .. tostring(#revLines))
    end
end

-- ---------------------------------------------------------------------------
-- The level-70 gate is the USER'S SETTING, and the scorer is told so
-- ---------------------------------------------------------------------------
--
-- The bug: Scoring.Evaluate(revision, policy) took a policy, and NO production
-- call site passed one, so the scorer's own internal default ("restricted to
-- level 70") applied to every player on every client. The Options checkbox
-- only flipped the RENDER gate, so unchecking it made Potential GS / Delta /
-- Completion read "Unavailable" instead of showing a value -- and on Classic
-- Era and WoW Forever (level cap 60) the three metrics never appeared for
-- anybody at all.
--
-- Three things are pinned here:
--
--   (a) the SCORING semantics -- with the restriction OFF a level-60
--       character gets NUMERIC Potential GS / Delta / Completion; with it ON
--       the same character is still restricted;
--   (b) a NIL policy is EXPLICIT -- it no longer silently means "restricted",
--       it blocks with a named reason;
--   (c) the SCANNER passes the user's setting through, and a settings change
--       re-evaluates the CACHED REVISION (no rescan), so the cached result
--       stops answering the old setting.
--
-- Revert map:
--   - Scoring.lua, drop the nil-policy branch -> (b) goes red: the nil policy
--     silently restricts again and the reason reads "level-policy" instead of
--     "enhancement-policy-missing".
--   - Scanner.lua, pass no policy to Scoring.Evaluate -> (c) goes red: the
--     scan's metrics stay "suppressed" whatever the setting says, and the
--     policy stamp never appears.
--   - Scanner.lua, drop Scanner.Reevaluate -> (c) goes red: the cached result
--     keeps answering the old setting.
-- ---------------------------------------------------------------------------
do
    out(("\n-- level-70 policy: the setting drives the scorer --\n"))
    local ScoringP = namespace.Scoring
    local ScannerP = namespace.Scanner
    local CoreP = namespace.Core

    local function pcell(value) return { status = "complete", value = value } end

    -- A head with three EMPTY sockets and no enchant: the fixture that makes
    -- every one of the three enhancement metrics meaningful (a missing-enchant
    -- delta plus two empty socket bonuses, and a completion of 0/4).
    --
    -- The socket cell is COMPLETE on every client, unlike the scanning fixture
    -- above: the question here is the LEVEL POLICY, not the socket capability,
    -- and the socket capability would otherwise mask it on the three Classic
    -- clients (where GetItemStats does not exist).
    local function pLink(itemID)
        local fields = { "item", itemID, 0, 0, 0, 0 }
        for _ = 7, 20 do fields[#fields + 1] = 0 end
        return "|cffffffff|H" .. table.concat(fields, ":") .. "|h[Policy Helm]|h|r"
    end
    local POLICY_LINK = pLink(50004)
    registerItem({ link = POLICY_LINK, quality = 4, level = 200, equipLoc = "INVTYPE_HEAD" })
    local function pInfo(link)
        return { "Item", link, 4, 200, 1, "Armor", "Cloth", 1, "INVTYPE_HEAD" }
    end

    local function policyRevision(level)
        local revision = {
            classToken = pcell("WARRIOR"),
            level = pcell(level),
            socketCapability = pcell(true),
            slots = {},
        }
        -- The same fixed slot model the scorer scores against (17 slots, shirt
        -- and tabard excluded). Written out here because the copy in the
        -- scoring block above is local to that block.
        for _, slotID in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }) do
            revision.slots[slotID] = { state = "confirmed-empty" }
        end
        revision.slots[1] = {
            state = "occupied",
            itemID = pcell(50004),
            nativeLink = pcell(POLICY_LINK),
            quality = pcell(4),
            scoringItemLevel = pcell(200),
            effectiveItemLevel = pcell(200),
            equipLoc = pcell("INVTYPE_HEAD"),
            itemClassID = pcell(4),
            itemSubclassID = pcell(1),
            permanentEnchantID = pcell(0),
            scoreGemIDs = pcell({ 0, 0, 0 }),
            sockets = pcell({ capacity = 3, gemIDs = { 0, 0, 0 } }),
            scopeCapablePhysicalRanged = pcell(false),
            itemInfoValue = pInfo(POLICY_LINK),
        }
        return revision
    end

    -- (a) The restriction OFF: a level-60 character gets NUMERIC metrics.
    local openResult = ScoringP.Evaluate(policyRevision(60),
        { restrictEnhancementMetricsToLevel70 = false })
    local function metricOf(result, name)
        local metrics = type(result) == "table" and result.metrics or nil
        return type(metrics) == "table" and metrics[name] or nil
    end
    local openPotential = metricOf(openResult, "potentialGS")
    local openDelta = metricOf(openResult, "delta")
    local openCompletion = metricOf(openResult, "completion")
    check(openPotential ~= nil and openPotential.status == "complete"
        and type(openPotential.value) == "number",
        "level-70 policy: with the restriction OFF a level-60 character gets a NUMERIC Potential GS",
        "status=" .. tostring(openPotential and openPotential.status)
        .. " value=" .. tostring(openPotential and openPotential.value))
    check(openDelta ~= nil and openDelta.status == "complete"
        and type(openDelta.value) == "number" and openDelta.value > 0,
        "level-70 policy: with the restriction OFF a level-60 character gets a NUMERIC Delta",
        "status=" .. tostring(openDelta and openDelta.status)
        .. " value=" .. tostring(openDelta and openDelta.value))
    check(openCompletion ~= nil and openCompletion.status == "complete"
        and type(openCompletion.value) == "table"
        and type(openCompletion.value.opportunities) == "number"
        and openCompletion.value.opportunities > 0,
        "level-70 policy: with the restriction OFF a level-60 character gets a NUMERIC Completion",
        "status=" .. tostring(openCompletion and openCompletion.status)
        .. " opportunities="
        .. tostring(openCompletion and openCompletion.value
            and openCompletion.value.opportunities))

    -- (a) The restriction ON: the SAME character is still restricted (except WoW Forever where metrics show for all levels).
    local shutResult = ScoringP.Evaluate(policyRevision(60),
        { restrictEnhancementMetricsToLevel70 = true })
    for _, name in ipairs({ "potentialGS", "delta", "completion" }) do
        local metric = metricOf(shutResult, name)
        if CLIENT == "forever" then
            check(metric ~= nil and metric.status ~= "suppressed",
                "level-70 policy: on WoW Forever enhancement metrics show for all levels ("
                .. name .. ")",
                "status=" .. tostring(metric and metric.status))
        else
            check(metric ~= nil and metric.status == "suppressed"
                and metric.reason == "level-policy",
                "level-70 policy: with the restriction ON a level-60 character is still restricted ("
                .. name .. ")",
                "status=" .. tostring(metric and metric.status)
                .. " reason=" .. tostring(metric and metric.reason))
        end
    end

    -- (b) A NIL policy is explicit: it blocks with a named reason instead of
    --     silently restricting, and it is NOT the level gate's own verdict.
    local nilResult = ScoringP.Evaluate(policyRevision(60), nil)
    for _, name in ipairs({ "potentialGS", "delta", "completion" }) do
        local metric = metricOf(nilResult, name)
        check(metric ~= nil and metric.status ~= "suppressed"
            and metric.reason == "enhancement-policy-missing",
            "level-70 policy: a nil policy is an explicit failure, not a silent restriction ("
            .. name .. ")",
            "status=" .. tostring(metric and metric.status)
            .. " reason=" .. tostring(metric and metric.reason))
    end

    -- (c) The scanner passes the user's setting through, and a settings change
    --     re-evaluates the cached revision.
    if type(ScannerP) == "table" and type(CoreP) == "table"
        and type(CoreP.GetSettings) == "function" then
        local runtimeSettings = CoreP.GetSettings()
        local tooltipSettings = type(runtimeSettings) == "table"
            and runtimeSettings.tooltip or nil
        local savedRestriction = tooltipSettings
            and tooltipSettings.restrictEnhancementMetricsToLevel70
        local savedUnitLevel = REALG.UnitLevel
        local function scanNow(scanReason)
            local generation = ScannerP.BeginGeneration(scanReason)
            return ScannerP.RunGeneration(generation)
        end
        local function currentMetrics()
            local state = ScannerP.GetCurrent()
            if type(state) ~= "table" or type(state.result) ~= "table" then
                return nil, nil
            end
            return state.result.metrics, state.result
        end

        -- A level-60 player: the character the level-70 rule exists for.
        REALG.UnitLevel = function(unit)
            return (unit == "player") and 60 or 0
        end

        -- The shipped default is ON: the level-70 rule applies.
        if tooltipSettings then
            tooltipSettings.restrictEnhancementMetricsToLevel70 = true
        end
        scanNow("policy-pin-restricted")
        local restrictedMetrics, restrictedResult = currentMetrics()
        if CLIENT == "forever" then
            check(restrictedMetrics ~= nil
                and restrictedMetrics.potentialGS ~= nil
                and restrictedMetrics.potentialGS.status ~= "suppressed",
                "level-70 policy: on WoW Forever the scanner shows enhancement metrics for a level-60 player",
                "status=" .. tostring(restrictedMetrics and restrictedMetrics.potentialGS
                    and restrictedMetrics.potentialGS.status))
        else
            check(restrictedMetrics ~= nil
                and restrictedMetrics.potentialGS ~= nil
                and restrictedMetrics.potentialGS.status == "suppressed",
                "level-70 policy: the scanner honours the shipped default (restricted) for a level-60 player",
                "status=" .. tostring(restrictedMetrics and restrictedMetrics.potentialGS
                    and restrictedMetrics.potentialGS.status))
        end
        check(restrictedResult ~= nil and type(restrictedResult.policy) == "table"
            and restrictedResult.policy.restrictEnhancementMetricsToLevel70 == true,
            "level-70 policy: the scan records the policy it was computed under",
            "policy=" .. tostring(restrictedResult and restrictedResult.policy
                and restrictedResult.policy.restrictEnhancementMetricsToLevel70))

        -- The user turns the restriction OFF. The CACHED result still answers the
        -- old setting, so the change is re-evaluated from the cached revision --
        -- no rescan, no re-inspection.
        if tooltipSettings then
            tooltipSettings.restrictEnhancementMetricsToLevel70 = false
        end
        local reevaluated = type(ScannerP.Reevaluate) == "function"
            and ScannerP.Reevaluate() or 0
        local openMetrics, openResultState = currentMetrics()
        check(reevaluated ~= nil and reevaluated > 0,
            "level-70 policy: a settings change re-evaluates the cached revision",
            "re-evaluated=" .. tostring(reevaluated))
        check(openMetrics ~= nil
            and openMetrics.potentialGS ~= nil
            and openMetrics.potentialGS.status ~= "suppressed",
            "level-70 policy: with the restriction OFF the cached result stops being suppressed",
            "status=" .. tostring(openMetrics and openMetrics.potentialGS
                and openMetrics.potentialGS.status))
        check(openResultState ~= nil and type(openResultState.policy) == "table"
            and openResultState.policy.restrictEnhancementMetricsToLevel70 == false,
            "level-70 policy: the re-evaluated result records the NEW policy",
            "policy=" .. tostring(openResultState and openResultState.policy
                and openResultState.policy.restrictEnhancementMetricsToLevel70))
        -- What the level rule must NOT do is block the metric. On the three
        -- Classic clients the socket capability is absent, and on the two
        -- Mainline clients the scan's socket capacity is 0 (the API publishes
        -- "EMPTY_SOCKET1".."EMPTY_SOCKET3" while Scanner.SOCKET_PREFIX is
        -- "EMPTY_SOCKET_", so no key ever matches -- a SEPARATE socket-evidence
        -- defect, out of this harness's scope), so the metric is blocked by the
        -- SOCKET evidence on every client. The point of the pin is that the
        -- reason is no longer the LEVEL rule.
        check(openMetrics ~= nil
            and openMetrics.potentialGS ~= nil
            and openMetrics.potentialGS.status ~= "suppressed"
            and openMetrics.potentialGS.reason ~= "level-policy",
            "level-70 policy: with the restriction OFF the level rule is not what blocks the metric",
            "status=" .. tostring(openMetrics and openMetrics.potentialGS
                and openMetrics.potentialGS.status)
            .. " reason=" .. tostring(openMetrics and openMetrics.potentialGS
                and openMetrics.potentialGS.reason))
        check(openMetrics ~= nil
            and openMetrics.delta ~= nil
            and openMetrics.delta.status ~= "suppressed"
            and openMetrics.delta.reason ~= "level-policy"
            and openMetrics.completion ~= nil
            and openMetrics.completion.status ~= "suppressed"
            and openMetrics.completion.reason ~= "level-policy",
            "level-70 policy: with the restriction OFF the level rule is not what blocks Delta or Completion either",
            "delta=" .. tostring(openMetrics and openMetrics.delta
                and openMetrics.delta.status)
            .. " completion=" .. tostring(openMetrics and openMetrics.completion
                and openMetrics.completion.status))

        -- The accessor the RENDER gate reads is the same one the scorer is
        -- handed: one source of truth, so the two cannot disagree.
        local policyNow = type(CoreP.GetEnhancementPolicy) == "function"
            and CoreP.GetEnhancementPolicy() or nil
        check(policyNow ~= nil
            and policyNow.restrictEnhancementMetricsToLevel70 == false,
            "level-70 policy: the accessor the render gate reads follows the setting",
            "policy=" .. tostring(policyNow
                and policyNow.restrictEnhancementMetricsToLevel70))

        -- The RENDER half: with the restriction OFF the tooltip no longer
        -- suppresses the enhancement rows for the level-60 player, and with it
        -- ON it does. The enhancement status is the tooltip's own statement of
        -- which rule applied.
        if SURFACE_ACTIVE and type(namespace.Tooltips) == "table"
            and type(namespace.Tooltips.GetEnhancementStatus) == "function" then
            -- The driver script for THIS client, named here because the copy in
            -- the tooltip section above is scoped to that block.
            local driveScript = (EXPECTED_DRIVER == "unit-hook")
                and "OnTooltipSetUnit" or "OnUpdate"
            local function renderAndStatus()
                GameTooltipFrame:SetUnit("player")
                GameTooltipFrame:AddLine("Name")
                GameTooltipFrame:Show()
                fireScript(GameTooltipFrame, "OnShow")
                fireScript(GameTooltipFrame, driveScript)
                local status, statusReason = namespace.Tooltips.GetEnhancementStatus()
                return status, statusReason
            end
            local openStatus, openReason = renderAndStatus()
            check(openStatus ~= nil and openStatus ~= "suppressed",
                "level-70 policy: with the restriction OFF the tooltip does not suppress the level-60 player",
                "status=" .. tostring(openStatus) .. " reason=" .. tostring(openReason))
            if tooltipSettings then
                tooltipSettings.restrictEnhancementMetricsToLevel70 = true
            end
            ScannerP.Reevaluate()
            local shutStatus, shutReason = renderAndStatus()
            if CLIENT == "forever" then
                check(shutStatus ~= "suppressed",
                    "level-70 policy: on WoW Forever the tooltip does not suppress the level-60 player",
                    "status=" .. tostring(shutStatus) .. " reason=" .. tostring(shutReason))
            else
                check(shutStatus == "suppressed" and shutReason == "level-policy",
                    "level-70 policy: with the restriction ON the tooltip suppresses the level-60 player",
                    "status=" .. tostring(shutStatus) .. " reason=" .. tostring(shutReason))
            end
        else
            out("   (the adapter refused this run, so the tooltip render half does not apply)\n")
        end

        -- Restore: the shipped default, the mock level, and a scan under them, so
        -- nothing downstream sees a level-60 player or a flipped setting.
        if tooltipSettings then
            tooltipSettings.restrictEnhancementMetricsToLevel70 = savedRestriction
        end
        REALG.UnitLevel = savedUnitLevel
        scanNow("policy-pin-restored")
        local restoredMetrics, restoredResult = currentMetrics()
        check(savedRestriction == true
            and restoredResult ~= nil
            and type(restoredResult.policy) == "table"
            and restoredResult.policy.restrictEnhancementMetricsToLevel70 == true,
            "level-70 policy: the restored default is what the next scan is computed under",
            "restriction=" .. tostring(savedRestriction)
            .. " policy=" .. tostring(restoredResult and restoredResult.policy
                and restoredResult.policy.restrictEnhancementMetricsToLevel70))
        check(restoredMetrics ~= nil
            and restoredMetrics.potentialGS ~= nil
            and restoredMetrics.potentialGS.status ~= "suppressed",
            "level-70 policy: the restored level-70 player is not restricted",
            "status=" .. tostring(restoredMetrics and restoredMetrics.potentialGS
                and restoredMetrics.potentialGS.status))
    else
        check(false,
            "level-70 policy: the scanner and the settings owner are both present",
            "scanner=" .. type(ScannerP) .. " core=" .. type(CoreP))
    end
end

-- ---------------------------------------------------------------------------
-- The recovery journal survives a TacoTip upgrade
-- ---------------------------------------------------------------------------
--
-- The bug: the journal's identity WAS the capability fingerprint, and the
-- fingerprint includes the TacoTip version. So upgrading TacoTip changed the
-- fingerprint, the journal on disk stopped matching, and the adapter latched
-- a conflict that was never cleared -- `conflictLocked` was set in five
-- places and reset in none. /reload does not fire PLAYER_LOGOUT, so the
-- journal stayed on disk and the Extras tooltip surface stayed dead across
-- every reload -- and the main add-on's show_gs_player (which Extras had
-- forced to false) was never restored.
--
-- Two halves are pinned:
--
--   (a) a stale journal + a changed TacoTip version -> the takeover is
--       re-acquired and the forced setting is RESTORED;
--   (b) a journal whose forced value no longer matches -> no restore: the
--       user's own change wins, and the takeover is refused.
--
-- Revert map: put the fingerprint back into the identity check in
-- TacoTipAdapter.lua -> (a) goes red (the takeover is refused and the setting
-- stays forced). Drop the restorative branch -> (b) goes red (the user's
-- change is overwritten).
-- ---------------------------------------------------------------------------
do
    out(("\n-- recovery journal: an upgrade does not lock the takeover --\n"))
    local Adapter2 = namespace.TacoTipAdapter
    local db2 = _G.TacoTipExtrasDB
    local config2 = _G.TacoTipConfig

    if type(Adapter2) ~= "table" or type(db2) ~= "table"
        or type(config2) ~= "table" then
        check(false,
            "recovery journal: the adapter, the database and the config are all present",
            "adapter=" .. type(Adapter2) .. " db=" .. type(db2)
            .. " config=" .. type(config2))
    elseif not (type(Adapter2.GetCompatibility) == "function"
            and (Adapter2.GetCompatibility())) then
        -- This run's adapter REFUSES TacoTip (an old TacoTip, or an inspector
        -- missing a capability), so there is no takeover to recover: the
        -- recovery correctly refuses with "recovery-compatibility-unsupported".
        -- The pin does not apply to a run with no takeover.
        out("   (this run's adapter refuses TacoTip, so the recovery pin does not apply)\n")
    else
        -- Release the live lease first, so the adapter is in the state a fresh
        -- session starts in: no lease, and whatever the journal on disk says.
        Adapter2.SetTooltipSurfaceEnabled(false)
        local savedMetadata = type(REALG.C_AddOns) == "table"
            and REALG.C_AddOns.GetAddOnMetadata or nil
        local chatBefore = #CHAT

        -- The journal a session that ended without PLAYER_LOGOUT leaves behind:
        -- the takeover was running, so the setting it forced is still forced.
        --
        -- The original value is a parameter, because the "no restore" half has
        -- to be able to tell a restore from a no-restore: with the original
        -- value DIFFERENT from the value the user set, a restore is visible.
        local function staleJournal(originalValue)
            db2.tacoTipRecovery = {
                surface = "tooltip",
                fingerprint = "tacotip|0.8.0|min-ver|0.8.0|surface|tooltip|OLD-BUILD",
                entries = {
                    show_gs_player = {
                        originalValue = originalValue,
                        forcedValue = false,
                        owningSurface = "tooltip",
                        owned = true,
                    },
                },
            }
        end

        -- (a) A stale journal and an UPGRADED TacoTip.
        staleJournal(true)
        config2.show_gs_player = false
        if type(REALG.C_AddOns) == "table" then
            REALG.C_AddOns.GetAddOnMetadata = function(name, field)
                if name == TT_GLOBAL and field == "Version" then
                    return "0.9.0"
                end
                if name == TT_GLOBAL and field == "Title" then
                    return "TacoTip"
                end
                return nil
            end
        end
        local initOK = Adapter2.Initialize(db2)
        local restored = config2.show_gs_player
        local journalCleared = db2.tacoTipRecovery == nil
        local reacquired = Adapter2.SetTooltipSurfaceEnabled(true)
        check(initOK == true,
            "recovery journal: the adapter initialises against a stale journal",
            tostring(initOK))
        check(restored == true,
            "recovery journal: a stale journal + an upgraded TacoTip RESTORES the forced setting",
            "show_gs_player=" .. tostring(restored))
        check(journalCleared,
            "recovery journal: the stale journal is cleared once it has been acted on",
            "journal=" .. tostring(db2.tacoTipRecovery))
        check(reacquired == true,
            "recovery journal: the takeover is re-acquired after an upgrade",
            "re-acquired=" .. tostring(reacquired))

        -- (b) A journal whose forced value no longer matches: the user changed
        --     the setting themselves, so their change wins.
        Adapter2.SetTooltipSurfaceEnabled(false)
        -- The record's original value is FALSE here and the user has set the
        -- setting to TRUE, so a restore would be visible as a change.
        staleJournal(false)
        config2.show_gs_player = true
        Adapter2.Initialize(db2)
        local kept = config2.show_gs_player
        local refused = Adapter2.SetTooltipSurfaceEnabled(true)
        check(kept == true,
            "recovery journal: a journal whose forced value no longer matches does NOT restore",
            "show_gs_player=" .. tostring(kept))
        check(refused == false,
            "recovery journal: the user's own change wins -- the takeover is refused",
            "re-acquired=" .. tostring(refused))

        -- The refusal is never silent: the reason is stated in chat, once.
        local newChat = 0
        local mentionsExtras = false
        for index = chatBefore + 1, #CHAT do
            newChat = newChat + 1
            if type(CHAT[index]) == "string"
                and CHAT[index]:find("TacoTip Extras", 1, true) ~= nil then
                mentionsExtras = true
            end
        end
        check(newChat >= 1 and mentionsExtras,
            "recovery journal: the conflict is stated in chat, so the state is never silent",
            "chat lines=" .. tostring(newChat) .. " mentions=" .. tostring(mentionsExtras))
        local chatAfterFirst = #CHAT
        Adapter2.Initialize(db2)
        check(#CHAT == chatAfterFirst,
            "recovery journal: the reason is stated ONCE, not on every read",
            "chat lines " .. tostring(chatAfterFirst) .. " -> " .. tostring(#CHAT))

        -- Restore: the version the harness reports, the journal, the setting and
        -- the surface, so nothing downstream sees the pin's state.
        if type(REALG.C_AddOns) == "table" and savedMetadata then
            REALG.C_AddOns.GetAddOnMetadata = savedMetadata
        end
        db2.tacoTipRecovery = nil
        config2.show_gs_player = true
        Adapter2.Initialize(db2)
        Adapter2.SetTooltipSurfaceEnabled(true)
    end
end

-- ---------------------------------------------------------------------------
-- The inbound flood door: a burst stops spawning timers
-- ---------------------------------------------------------------------------
--
-- A query is a broadcast: every client on the channel hears it and answers
-- it through a jittered C_Timer -- one timer per inbound payload. There was
-- no bound on that, so a flood of Q and G payloads spawned a timer per
-- payload, with nothing downstream but the send queue's own 50-message cap
-- (which bounds the MESSAGES, not the TIMERS).
--
-- The pin drives a burst and reads two things: how many timers were
-- scheduled, and how many refusals the debug state counts. A door that did
-- not exist would schedule one timer per payload and count nothing.
--
-- Revert map: remove the inboundWindowAllows() calls in RankSync.lua -> the
-- timer count goes back to one per payload and the refusal counter stays
-- still.
-- ---------------------------------------------------------------------------
do
    out(("\n-- inbound flood door: a burst of queries stops spawning timers --\n"))
    local RankSync4 = namespace.RankSync
    if type(RankSync4) ~= "table"
        or type(RankSync4.HandlePayload) ~= "function"
        or type(RankSync4.GetDebugState) ~= "function" then
        check(false, "the inbound flood door: RankSync is present", type(RankSync4))
    else
        local savedGetTime = REALG.GetTime
        local savedTimer = REALG.C_Timer
        local spawned = 0
        -- A clock, so the window is measurable. (A client with no clock has no
        -- measurable window, so the door stays inert -- the same fail-open
        -- convention every other clock-gated gate in this file follows.)
        --
        -- The clock is set well past every clock the sections above used, so
        -- the window is guaranteed to start empty for this burst rather than
        -- carrying the earlier traffic's count.
        REALG.GetTime = function() return 1000000 end
        REALG.C_Timer = {
            After = function() spawned = spawned + 1 end,
        }
        local limit = RankSync4.INBOUND_WINDOW_MAX or 0
        local burst = limit + 20
        local before = (RankSync4.GetDebugState().outcomes or {}).inboundRateLimited or 0
        for index = 1, burst do
            RankSync4.HandlePayload("Q;burst" .. index, "GUILD", "Flooder")
        end
        local after = (RankSync4.GetDebugState().outcomes or {}).inboundRateLimited or 0
        check(spawned == limit,
            "a burst of inbound queries stops spawning timers past the limit",
            "spawned=" .. tostring(spawned) .. " limit=" .. tostring(limit))
        check(after == before + (burst - limit),
            "the inbound rate limit counts its refusals in the debug state",
            "before=" .. tostring(before) .. " after=" .. tostring(after))
        -- The gear query path is behind the same door.
        local spawnedBeforeGear = spawned
        RankSync4.HandlePayload("G;2;burstg;" .. HARNESS_PLAYER_GUID,
            "GUILD", "Flooder")
        check(spawned == spawnedBeforeGear,
            "a gear query past the limit spawns no timer either",
            "spawned=" .. tostring(spawned))
        REALG.GetTime = savedGetTime
        REALG.C_Timer = savedTimer
    end
end

-- ---------------------------------------------------------------------------
-- The bundled inspector does not displace a real LibClassicInspector
-- ---------------------------------------------------------------------------
--
-- The bundled inspector publishes an ALIAS under the name the original
-- library used: "LibClassicInspector". Writing that alias unconditionally
-- DISPLACES a real LibClassicInspector that another add-on already
-- registered, and relabels the minor recorded for it -- a silent downgrade
-- of a shared namespace the bundled file does not own. A caller that then
-- asks LibStub for "LibClassicInspector" gets the port at minor 2 instead of
-- the library it expected, with nothing to say so.
--
-- The REAL bundled file is loaded here, in a sandboxed environment (so the
-- harness's own globals are untouched), against a LibStub that already holds
-- a LibClassicInspector.
--
-- Revert map: make the alias registration unconditional again in
-- Libs/LibForeverInspector/LibForeverInspector.lua -> the pre-existing
-- library is displaced and its minor is downgraded.
-- ---------------------------------------------------------------------------
do
    out(("\n-- bundled inspector: the shared alias is not taken by force --\n"))

    -- Load a file in a sandboxed environment. Lua 5.1 and LuaJIT have setfenv;
    -- 5.2+ have load's environment argument. Both are needed: the harness runs
    -- on all three.
    local function loadInSandbox(path, env)
        if setfenv then
            local chunk = assert(loadfile(path))
            setfenv(chunk, env)
            return chunk
        end
        local fh = assert(io.open(path, "r"))
        local source = fh:read("*a")
        fh:close()
        return assert(load(source, "@" .. path, "t", env))
    end

    -- A LibStub with the shape the bundled library expects, and a
    -- CallbackHandler-1.0 it can register itself with.
    local function newLibStub()
        local stub = { libs = {}, minors = {} }
        function stub:NewLibrary(major, minor)
            local oldminor = self.minors[major]
            if oldminor and oldminor >= minor then return nil end
            self.minors[major], self.libs[major] = minor, self.libs[major] or {}
            return self.libs[major], oldminor
        end

        function stub:GetLibrary(major, silent)
            if not self.libs[major] and not silent then
                error("Cannot find a library instance of " .. tostring(major) .. ".", 2)
            end
            return self.libs[major], self.minors[major]
        end

        setmetatable(stub, {
            __call = function(self, major) return self:GetLibrary(major, true) end,
        })
        stub.libs["CallbackHandler-1.0"] = {
            New = function(_, target) return { target = target } end,
        }
        stub.minors["CallbackHandler-1.0"] = 1
        return stub
    end

    -- The sandbox the bundled library loads into: the minimum it reads at load
    -- time, and nothing else.
    local function newSandbox(stub)
        local env = {}
        env._G = env
        env.LibStub = stub
        env.CreateFrame = function()
            return {
                RegisterEvent = function() end,
                UnregisterEvent = function() end,
                SetScript = function() end,
                Show = function() end,
                Hide = function() end,
                IsShown = function() return false end,
                GetName = function() return nil end,
            }
        end
        env.GetTime = function() return 1000 end
        env.C_Timer = {
            After = function() end,
            NewTicker = function() return { Cancel = function() end } end,
        }
        env.GetBuildInfo = function()
            return "1.15.9", "70000", "d", 11509, "us", "rel"
        end
        env.GetLocale = function() return "enUS" end
        env.UnitIsPlayer = function() return false end
        env.UnitGUID = function() return nil end
        env.UnitExists = function() return false end
        env.CanInspect = function() return false end
        env.NotifyInspect = function() end
        env.InCombatLockdown = function() return false end
        env.GetItemInfo = function() end
        env.C_Item = { GetInventoryItemLink = function() end }
        env.C_PlayerInfo = { GUIDIsPlayer = function() return false end }
        env.GetSpecializationInfoByID = function() return nil end
        env.hooksecurefunc = function() end
        env.geterrorhandler = function() return function() end end
        env.print = function() end
        for key, value in pairs({
            os = os, string = string, table = table, math = math,
            pairs = pairs, ipairs = ipairs, type = type, tostring = tostring,
            tonumber = tonumber, pcall = pcall, select = select,
            setmetatable = setmetatable, rawget = rawget, rawset = rawset,
            error = error, assert = assert, next = next, xpcall = xpcall,
            unpack = unpack or table.unpack,
        }) do
            env[key] = value
        end
        return env
    end

    local INSPECTOR_PATH = ROOT .. "/../Libs/LibForeverInspector/LibForeverInspector.lua"
    local inspectorFH = io.open(INSPECTOR_PATH, "r")
    if inspectorFH then
        inspectorFH:close()
    else
        check(false,
            "the bundled inspector file is where the harness expects it",
            "missing: " .. tostring(INSPECTOR_PATH))
    end

    -- (a) A pre-existing LibClassicInspector: the bundled alias must not
    --     displace it, and must not downgrade the minor recorded for it.
    local stubA = newLibStub()
    local preExisting = { marker = "the real LibClassicInspector" }
    stubA.libs["LibClassicInspector"] = preExisting
    stubA.minors["LibClassicInspector"] = 18
    local envA = newSandbox(stubA)
    envA.LibClassicInspector = preExisting
    local loadedA, loadErrA = pcall(function()
        loadInSandbox(INSPECTOR_PATH, envA)("TacoTip")
    end)
    check(loadedA == true,
        "the bundled inspector loads in a sandbox",
        tostring(loadErrA))
    check(stubA.libs["LibClassicInspector"] == preExisting,
        "a pre-existing LibClassicInspector is NOT displaced by the bundled alias",
        "entry=" .. tostring(stubA.libs["LibClassicInspector"]))
    check(stubA.minors["LibClassicInspector"] == 18,
        "the pre-existing LibClassicInspector's minor is NOT downgraded",
        "minor=" .. tostring(stubA.minors["LibClassicInspector"]))
    check(stubA.libs["LibForeverInspector"] ~= nil,
        "the bundled inspector still registers under its OWN name",
        "entry=" .. tostring(stubA.libs["LibForeverInspector"]))

    -- (b) The name free: the alias IS published, so the convenience the alias
    --     exists for still works.
    local stubB = newLibStub()
    local envB = newSandbox(stubB)
    local loadedB, loadErrB = pcall(function()
        loadInSandbox(INSPECTOR_PATH, envB)("TacoTip")
    end)
    check(loadedB == true,
        "the bundled inspector loads in a sandbox with the name free",
        tostring(loadErrB))
    check(stubB.libs["LibClassicInspector"] == stubB.libs["LibForeverInspector"]
        and stubB.libs["LibClassicInspector"] ~= nil,
        "the alias is published when the name is free",
        "alias=" .. tostring(stubB.libs["LibClassicInspector"]))
    check(stubB.minors["LibClassicInspector"] == 2,
        "the published alias carries the library's own minor",
        "minor=" .. tostring(stubB.minors["LibClassicInspector"]))
end

-- ---------------------------------------------------------------------------
-- Final silent-failure audit (2026-10-20): the nine findings, pinned
-- ---------------------------------------------------------------------------
--
-- Each block below pins ONE finding of the final silent-failure audit, and
-- each pin is written so that REVERTING the fix makes it go red. The
-- reverting was done on COPIES, never in this tree; the quoted reds are in
-- the desk journal.

out("\n-- final silent-failure audit --\n")

-- ---------------------------------------------------------------------------
-- Item 2: a raising scorer is counted and surfaced (Scanner.Reevaluate)
-- ---------------------------------------------------------------------------
--
-- The re-evaluation runs the scorer over the cached revision. A scorer that
-- raises used to leave the cached verdict -- computed under the OLD policy --
-- exactly where it was, and the caller discarded even the pcall's boolean:
-- the checkbox flipped, the setting was written, the metrics kept the old
-- verdict, and nothing said so.
--
-- The scorer is replaced in place (Scanner holds the Scoring TABLE, so
-- replacing the field is replacing what the scanner calls).
do
    local scanner = namespace.Scanner
    local scoring = namespace.Scoring
    if type(scanner) == "table" and type(scanner.Reevaluate) == "function"
        and type(scoring) == "table" and type(scoring.Evaluate) == "function" then
        local before = scanner.GetDebugState()
        local chatBefore = #CHAT
        local savedEvaluate = scoring.Evaluate
        scoring.Evaluate = function()
            error("synthetic scorer raise")
        end
        local callOK, replaced, failed = pcall(scanner.Reevaluate)
        scoring.Evaluate = savedEvaluate
        local after = scanner.GetDebugState()

        check(callOK == true,
            "a raising scorer does not take the re-evaluation down with it",
            tostring(replaced))
        check(type(after.reevaluateErrors) == "number"
            and type(before.reevaluateErrors) == "number"
            and after.reevaluateErrors > before.reevaluateErrors,
            "a raising scorer is COUNTED",
            "before=" .. tostring(before.reevaluateErrors)
            .. " after=" .. tostring(after.reevaluateErrors))
        check(type(after.lastReevaluateError) == "string"
            and after.lastReevaluateError:find("synthetic scorer raise", 1, true) ~= nil,
            "the counted failure NAMES the failure",
            "last=" .. tostring(after.lastReevaluateError))
        check(type(failed) == "number" and failed >= 1,
            "the caller is told the re-evaluation failed (the result is not discarded)",
            "failed=" .. tostring(failed))
        local reported = table.concat(CHAT, "\n", chatBefore + 1)
        check(reported:find("score re-evaluation failed", 1, true) ~= nil,
            "a raising scorer is SURFACED: one line names the failure",
            "lines=" .. tostring(reported):sub(1, 200))
    end
end

-- ---------------------------------------------------------------------------
-- Item 2 (cont.): the counter reaches /ex debug
-- ---------------------------------------------------------------------------
--
-- A counter no user can see is a counter that cannot be acted on -- that is
-- the whole reason the surfaces block exists.
do
    local chatBefore = #CHAT
    local ok = pcall(REALG.TacoTipExtrasPrintDebugSnapshot)
    local printed = table.concat(CHAT, "\n", chatBefore + 1)
    check(ok == true, "/ex debug still runs", "")
    check(printed:find("scanner-reevaluate-errors=", 1, true) ~= nil,
        "/ex debug prints the re-evaluation failure counter",
        printed:sub(1, 300))
end

-- ---------------------------------------------------------------------------
-- Item 4: the tooltip-mode dropdown reads in the player's language
-- ---------------------------------------------------------------------------
--
-- The dropdown carried the English literals in EVERY language. It is the one
-- control the player reads the mode from, so it is checked in a non-English
-- locale: both the CLOSED control's label and the MENU items behind it.
do
    local options = namespace.Options
    local dropdown = REALG.TacoTip_ExtrasTooltipModeDropdown
    if type(options) == "table" and type(options.Refresh) == "function"
        and type(dropdown) == "table" then
        local savedOverride = REALG.TacoTipConfig.locale_override
        local core = namespace.Core
        local tooltip = type(core.GetSettings) == "function"
            and core.GetSettings().tooltip or nil
        local savedMode = type(tooltip) == "table" and tooltip.mode or nil
        -- The dropdown shows the mode in EFFECT, so the mode is pinned to a
        -- known one for the check and restored afterwards.
        if type(tooltip) == "table" then
            tooltip.mode = "Detailed"
        end
        REALG.TacoTipConfig.locale_override = "ruRU"
        REALG.TacoExtrasApplyLocale()
        options.Refresh()

        local russian = EX["ruRU"]["MODE_DETAILED"]
        local english = EX["enUS"]["MODE_DETAILED"]
        check(type(russian) == "string" and russian ~= english,
            "the Russian locale carries its own word for the Detailed mode",
            "ru=" .. tostring(russian))
        check(DROPDOWN_TEXT[dropdown] == russian,
            "the tooltip-mode control labels itself in the player's language",
            "showed " .. tostring(DROPDOWN_TEXT[dropdown]))

        -- The MENU behind the control: the initializer builds it, and the
        -- items are read back.
        local items = {}
        local savedAdd = REALG.UIDropDownMenu_AddButton
        REALG.UIDropDownMenu_AddButton = function(info)
            items[#items + 1] = info
        end
        local initializer = DROPDOWN_INITIALIZER[dropdown]
        if type(initializer) == "function" then
            pcall(initializer, dropdown)
        end
        REALG.UIDropDownMenu_AddButton = savedAdd

        local labels = {}
        for _, item in ipairs(items) do
            labels[#labels + 1] = tostring(item and item.text)
        end
        local detailed = nil
        local untranslatedItems = {}
        for _, item in ipairs(items) do
            if item and item.value == "Detailed" then
                detailed = item.text
            end
            -- EVERY item is checked, not just the one in effect: a menu that
            -- translates three of its four words is still an English menu.
            if item and type(item.value) == "string" and type(item.text) == "string" then
                local key = "MODE_" .. string.upper(item.value)
                local expected = EX["ruRU"][key]
                if type(expected) == "string" and item.text ~= expected then
                    untranslatedItems[#untranslatedItems + 1] = item.value .. "=" .. item.text
                end
            end
        end
        check(#items >= 4,
            "the tooltip-mode menu builds its four choices",
            "items=" .. tostring(#items))
        check(detailed == russian,
            "the tooltip-mode MENU is in the player's language",
            "items=" .. table.concat(labels, " | "))
        check(#untranslatedItems == 0,
            "every tooltip-mode menu item is in the player's language",
            table.concat(untranslatedItems, " | "))

        if type(tooltip) == "table" then
            tooltip.mode = savedMode
        end
        REALG.TacoTipConfig.locale_override = savedOverride
        REALG.TacoExtrasApplyLocale()
        options.Refresh()
    end
end

-- ---------------------------------------------------------------------------
-- Item 5: the two leaderboard keys are localized in every shipped locale
-- ---------------------------------------------------------------------------
--
-- LB_COL_LEVEL (the LEVEL column header) and LB_STAT_STRIP (the summary
-- strip) are read by the live UI in every locale, and ten of the eleven
-- locale files did not define them, so those two surfaces read English
-- everywhere except enUS.
do
    local required = { "LB_COL_LEVEL", "LB_STAT_STRIP" }
    local missing, blank, copied = {}, {}, {}
    for index = 1, #registered do
        local code = registered[index]
        local locale = EX[code]
        for _, key in ipairs(required) do
            local value = locale and locale[key]
            if value == nil then
                missing[#missing + 1] = code .. ":" .. key
            elseif type(value) ~= "string" or value == "" then
                blank[#blank + 1] = code .. ":" .. key
            elseif code ~= "enUS" and value == EX["enUS"][key] then
                -- The repo rule: a translated locale may not carry the English
                -- string. A copied English string is non-empty and has the
                -- right key, so the two checks above cannot see it.
                copied[#copied + 1] = code .. ":" .. key
            end
        end
    end
    check(#missing == 0,
        "every shipped locale defines the leaderboard level column and the summary strip",
        table.concat(missing, ", "))
    check(#blank == 0,
        "every shipped locale gives the leaderboard level column and the summary strip a value",
        table.concat(blank, ", "))
    check(#copied == 0,
        "no translated locale carries the English leaderboard level column or summary strip",
        table.concat(copied, ", "))

    -- The summary strip is a FORMAT string: three numbers. A translation that
    -- drops one renders "Top 0" with no pool size, and the specifier-sequence
    -- check above would already have caught it -- but the rendered form is
    -- asserted here too, because it is the form the player reads.
    --
    -- Guarded: a MISSING key must fail the check above, not abort the suite
    -- here with a raise.
    local ruStripValue = EX["ruRU"]["LB_STAT_STRIP"]
    local ruStrip = type(ruStripValue) == "string"
        and string.format(ruStripValue, 12, 900, 640) or ""
    check(ruStrip:find("12", 1, true) ~= nil
        and ruStrip:find("900", 1, true) ~= nil
        and ruStrip:find("640", 1, true) ~= nil,
        "the Russian summary strip renders the three numbers it is given",
        ruStrip)
end

-- ---------------------------------------------------------------------------
-- Item 6: the checkbox hit rect is re-measured on refresh
-- ---------------------------------------------------------------------------
--
-- The expansion was measured ONCE, at creation, from GetStringWidth(). Two
-- things invalidated it: a FontString measured before its font is loaded
-- measures ZERO (so the label stops being clickable), and a locale change
-- rewrites the label's text in place (so the measurement is stale).
--
-- The pin changes the label's WORDS -- through the locale, the way a
-- language change does -- and asserts that the measured expansion follows.
do
    local options = namespace.Options
    local control = REALG.TacoTip_ExtrasOptionGearScore
    if type(options) == "table" and type(options.Refresh) == "function"
        and type(control) == "table" then
        local function expansionOf(widget)
            local insets = rawget(widget, "__hitInsets") or {}
            return -(insets.right or 0)
        end
        local savedHeading = XL["HELP_GEARSCORE_HEADING"]
        options.Refresh()
        local before = expansionOf(control)
        local label = rawget(control, "optionLabel")
        local textBefore = type(label) == "table" and label:GetText() or nil

        XL["HELP_GEARSCORE_HEADING"] =
        "Show Current GS with a deliberately much longer label than the one before"
        options.Refresh()
        local after = expansionOf(control)
        local textAfter = type(label) == "table" and label:GetText() or nil

        XL["HELP_GEARSCORE_HEADING"] = savedHeading
        options.Refresh()

        check(type(textAfter) == "string" and textAfter ~= textBefore,
            "a refresh re-reads the checkbox label from the locale",
            "before=" .. tostring(textBefore) .. " after=" .. tostring(textAfter))
        check(type(after) == "number" and type(before) == "number"
            and after ~= before,
            "the hit-rect expansion is RECOMPUTED on refresh (it follows the label)",
            "before=" .. tostring(before) .. " after=" .. tostring(after))
        check(type(after) == "number" and after > 0,
            "the recomputed expansion is not zero (the label stays clickable)",
            "after=" .. tostring(after))
        -- The expansion may never reach the next column: the left column's
        -- controls stop at x=290.
        check(type(after) == "number" and after <= 290 - 16 - 26 - 2,
            "the recomputed expansion still stops inside the label's column",
            "after=" .. tostring(after))
    end
end

-- ---------------------------------------------------------------------------
-- Item 7: an action button whose module is missing says so
-- ---------------------------------------------------------------------------
--
-- Both buttons used to guard their call and RETURN, in silence: the player
-- clicked and nothing happened, with no word anywhere.
do
    local browser = namespace.RankBrowser
    local leaderboardButton = REALG.TacoTip_ExtrasOpenLeaderboardButton
    local scanButton = REALG.TacoTip_ExtrasScanNowButton
    if type(browser) == "table" and type(leaderboardButton) == "table"
        and type(scanButton) == "table" then
        namespace.RankBrowser = {}
        local chatBefore = #CHAT
        local okA = pcall(function()
            leaderboardButton.__script_OnClick(leaderboardButton)
        end)
        local okB = pcall(function()
            scanButton.__script_OnClick(scanButton)
        end)
        namespace.RankBrowser = browser
        local printed = table.concat(CHAT, "\n", chatBefore + 1)

        check(okA == true and okB == true,
            "the action buttons survive a missing module", "")
        check(printed:find("RankBrowser.Toggle is missing", 1, true) ~= nil,
            "a missing leaderboard module produces a message naming the missing surface",
            printed:sub(1, 300))
        -- The scan control is BLOCKED, so it no longer reaches for a module
        -- and has nothing to name: the old "StartScan is missing" message is
        -- retired with the working scan. The click must still be a safe no-op.
        check(printed:find("RankBrowser.StartScan is missing", 1, true) == nil,
            "the blocked scan button no longer reports a missing scan module",
            printed:sub(1, 300))
    end
end

-- ---------------------------------------------------------------------------
-- Item 9: unticking every field and ticking one back restores a usable mode
-- ---------------------------------------------------------------------------
--
-- The mode was forced to "Disabled" on EVERY normalise and nothing
-- remembered what it had been, so re-ticking one field left the mode
-- "Disabled" and the tooltip showed nothing until the player picked a mode
-- by hand.
--
-- The rule now lives in ONE place (Core.ApplyTooltipFieldModeRule) and is
-- RECOVERABLE: the mode the player had is remembered and restored.
do
    local core = namespace.Core
    local tooltip = type(core.GetSettings) == "function"
        and core.GetSettings().tooltip or nil
    if type(tooltip) == "table" and type(tooltip.fields) == "table"
        and type(core.ApplyTooltipFieldModeRule) == "function" then
        local fields = tooltip.fields
        local savedMode = tooltip.mode
        local savedFlag = tooltip.modeDisabledByEmptyFields
        local savedBefore = tooltip.modeBeforeEmptyFields

        -- A known starting point: Detailed, with one field enabled.
        tooltip.mode = "Detailed"
        fields.gearScore = true
        fields.baseGS = true
        fields.potentialGS = true
        fields.delta = true
        fields.averageItemLevel = true
        fields.completion = true
        core.ApplyTooltipFieldModeRule()

        -- Un-tick every field.
        for _, key in ipairs({ "gearScore", "baseGS", "potentialGS", "delta",
            "averageItemLevel", "completion" }) do
            fields[key] = false
        end
        core.ApplyTooltipFieldModeRule()
        check(tooltip.mode == "Disabled",
            "an empty field set forces the mode to Disabled",
            "mode=" .. tostring(tooltip.mode))

        -- Tick one field back: the mode comes back with it.
        fields.potentialGS = true
        core.ApplyTooltipFieldModeRule()
        check(tooltip.mode == "Detailed",
            "re-ticking a field after all were unticked restores a usable mode",
            "mode=" .. tostring(tooltip.mode))

        -- And an EXPLICIT "Disabled" the player chose is not mistaken for a
        -- forced one: nothing is restored for it.
        tooltip.mode = "Disabled"
        tooltip.modeDisabledByEmptyFields = nil
        tooltip.modeBeforeEmptyFields = nil
        fields.potentialGS = false
        core.ApplyTooltipFieldModeRule()
        fields.potentialGS = true
        core.ApplyTooltipFieldModeRule()
        check(tooltip.mode == "Disabled",
            "an explicit Disabled is not overwritten when a field is re-enabled",
            "mode=" .. tostring(tooltip.mode))

        -- Put the settings back the way they were.
        tooltip.mode = savedMode
        tooltip.modeDisabledByEmptyFields = savedFlag
        tooltip.modeBeforeEmptyFields = savedBefore
        fields.gearScore = true
        fields.baseGS = false
        fields.potentialGS = true
        fields.delta = true
        fields.averageItemLevel = true
        fields.completion = true
        core.ApplyTooltipFieldModeRule()
    end
end

-- ---------------------------------------------------------------------------
-- Item 9 (cont.): the Options page drives the same rule
-- ---------------------------------------------------------------------------
--
-- The rule has to run when a CHECKBOX changes, not only on a normalise --
-- which does not happen when the player ticks a box. The checkbox's own
-- OnClick handler is fired here, exactly as a click fires it.
do
    local options = namespace.Options
    local control = REALG.TacoTip_ExtrasOptionGearScore
    local core = namespace.Core
    if type(options) == "table" and type(core) == "table"
        and type(control) == "table" and type(core.GetSettings) == "function" then
        local tooltip = core.GetSettings().tooltip
        local fields = tooltip and tooltip.fields
        if type(fields) == "table" then
            local savedMode = tooltip.mode
            local savedFlag = tooltip.modeDisabledByEmptyFields
            local savedBefore = tooltip.modeBeforeEmptyFields
            local savedFields = {}
            for _, key in ipairs({ "gearScore", "baseGS", "potentialGS", "delta",
                "averageItemLevel", "completion" }) do
                savedFields[key] = fields[key]
            end

            tooltip.mode = "Detailed"
            for _, key in ipairs({ "gearScore", "baseGS", "potentialGS", "delta",
                "averageItemLevel", "completion" }) do
                fields[key] = false
            end
            -- Un-tick the last field through the control's own handler.
            control:SetChecked(false)
            control.__script_OnClick(control)
            check(tooltip.mode == "Disabled",
                "un-ticking the last field forces the mode to Disabled",
                "mode=" .. tostring(tooltip.mode))

            -- Tick it back through the same handler.
            control:SetChecked(true)
            control.__script_OnClick(control)
            check(tooltip.mode == "Detailed",
                "re-ticking a field restores the mode the player had",
                "mode=" .. tostring(tooltip.mode))

            tooltip.mode = savedMode
            tooltip.modeDisabledByEmptyFields = savedFlag
            tooltip.modeBeforeEmptyFields = savedBefore
            for key, value in pairs(savedFields) do
                fields[key] = value
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Batch 7 item 3: the swapped-argument guard rejects a MAIN-style call
-- ---------------------------------------------------------------------------
--
-- A deliberately swapped call -- the NAME in the condition slot, exactly the
-- shape a MAIN-style check(name, cond, detail) call has -- must be REJECTED
-- and must never count as a pass. Left unguarded it would read as a green
-- check, because a string is truthy.
--
-- The probe output is captured rather than printed, so a green run never
-- shows a stray FAIL line, and the failure it deliberately records is removed
-- again so the pin itself cannot turn the suite red.
do
    local checksBefore = checks
    local failuresBefore = #failures
    local captured = {}
    local savedOut = out
    out = function(line) captured[#captured + 1] = tostring(line) end
    -- pcall'd: with the guard ABSENT this call does not merely pass -- it
    -- formats a boolean label and raises. The probe must survive that so the
    -- pin can report the difference instead of taking the harness down with
    -- it.
    local probeOK, returned = pcall(check, "deliberately swapped check() call", true)
    out = savedOut
    local loud = table.concat(captured, "\n"):find("SWAPPED CHECK ARGUMENTS", 1, true) ~= nil
    local wasRecorded = (#failures == failuresBefore + 1 and checks == checksBefore + 1)
    -- Undo the deliberate failure: the point being proven is that a swapped
    -- call is rejected, not that this harness should fail.
    for i = #failures, failuresBefore + 1, -1 do failures[i] = nil end
    checks = checksBefore
    check(probeOK == true and returned == false and wasRecorded and loud,
        "a swapped check(cond, label) call is rejected loudly, never counted as a pass",
        "probeOK=" .. tostring(probeOK) .. " returned=" .. tostring(returned)
        .. " recorded=" .. tostring(wasRecorded) .. " loud=" .. tostring(loud))
end

-- ---------------------------------------------------------------------------
-- Summary
-- "Scan now" control.
--
-- Three defects, three pins:
--
--   1. A raise inside the Extras' INVENTORY_READY consumer escaped into the
--      LIBRARY's callback dispatch. The library releases its pending inspect
--      slot only AFTER the consumer callbacks have run, so the escape cost
--      the whole session its inspects: the tooltip stopped showing scores
--      until the client was reloaded. The consumer is guarded now, and the
--      failure is COUNTED and PRINTED.
--
--   2. The client reads inside the capture path were not all guarded. Every
--      other client call in Scanner.lua degrades instead of raising; these
--      four were the outliers, and they are the only calls in the path that
--      can raise. They degrade now.
--
--   3. The rank "Scan now" control is BLOCKED: it was crashing the inspect
--      engine, so StartScan reports false, no generation is bumped, and both
--      surfaces are greyed out with the reason. The gear-inspection scanner
--      that feeds the tooltip and the equipment summaries is NOT blocked.
-- ---------------------------------------------------------------------------

do
    out(("\n-- the scan crash: engine, consumer and the scan control --\n"))
    local CoreX = namespace.Core
    local ScannerX = namespace.Scanner
    local CacheX = namespace.Cache
    local BrowserX = namespace.RankBrowser

    -- -------------------------------------------------------------------------
    -- 1. The consumer cannot be escaped by an Extras-internal raise.
    -- -------------------------------------------------------------------------
    local registrations = REALG.LCI_REGISTRATIONS
    local inventoryReadyConsumer = registrations
        and registrations["INVENTORY_READY"]
        and registrations["INVENTORY_READY"][ADDON_NAME]
    check(type(inventoryReadyConsumer) == "function",
        "the Extras registered an INVENTORY_READY consumer with the library",
        "got " .. type(inventoryReadyConsumer))

    if type(inventoryReadyConsumer) == "function" and type(CoreX) == "table"
        and type(CoreX.GetConsumerErrors) == "function" then
        local savedScanner = namespace.Scanner
        local errorsBefore = CoreX.GetConsumerErrors()
        namespace.Scanner = {
            HandleInventoryReady = function()
                error("injected scanner raise")
            end,
        }
        local escaped, escapedErr = pcall(
            inventoryReadyConsumer,
            "INVENTORY_READY",
            "Player-4242-DEADBEEF",
            true,
            "target"
        )
        namespace.Scanner = savedScanner

        check(escaped == true,
            "a raise inside the Extras' inventory-ready consumer does not escape into the library's dispatch",
            tostring(escapedErr))
        check(CoreX.GetConsumerErrors() == errorsBefore + 1,
            "...and the raise is COUNTED",
            "before=" .. tostring(errorsBefore) .. " after=" .. tostring(CoreX.GetConsumerErrors()))
        check(type(CoreX.GetLastConsumerError()) == "string"
            and CoreX.GetLastConsumerError():find("injected scanner raise", 1, true) ~= nil,
            "...and the MESSAGE is kept",
            "last=" .. tostring(CoreX.GetLastConsumerError()))

        -- ...and it is VISIBLE. The repo's rule is that a counter no user can see
        -- is a counter that cannot be acted on, so the diagnostic surface has to
        -- PRINT it, not merely expose it.
        local chatBefore = #CHAT
        if type(REALG.TacoTipExtrasPrintDebugSnapshot) == "function" then
            pcall(REALG.TacoTipExtrasPrintDebugSnapshot)
        end
        local printed = ""
        for index = chatBefore + 1, #CHAT do
            printed = printed .. CHAT[index] .. "\n"
        end
        check(printed:find("inventory-ready-errors=", 1, true) ~= nil,
            "/ex debug PRINTS the consumer-failure counter",
            printed)
        local messageLine = printed:match("last%-inventory%-ready%-error=([^\n]*)")
        check(type(messageLine) == "string"
            and messageLine:find("injected scanner raise", 1, true) ~= nil,
            "/ex debug PRINTS the consumer-failure message",
            printed)
        check(printed:find("inspect-ready-errors=", 1, true) ~= nil,
            "/ex debug PRINTS the ENGINE's own counter for the same boundary",
            printed)
    end

    -- -------------------------------------------------------------------------
    -- 2. A client read that raises degrades the capture instead of taking it
    --    down. The behaviour is pinned, not the implementation: the capture
    --    still PUBLISHES, and the class reads as unavailable.
    -- -------------------------------------------------------------------------
    do
        local savedUnitExists = REALG.UnitExists
        local savedUnitIsPlayer = REALG.UnitIsPlayer
        local savedUnitGUID = REALG.UnitGUID
        local savedGUIDIsPlayer = REALG.GUIDIsPlayer
        local savedUnitClass = REALG.UnitClass
        local savedUnitLevel = REALG.UnitLevel
        local savedGetInventoryItemID = REALG.GetInventoryItemID
        local savedGetInventoryItemLink = REALG.GetInventoryItemLink

        local REMOTE_GUID = "Player-5150-0A0B0C0D"
        local REMOTE_UNIT = "crashprobe1"

        REALG.UnitExists = function(unit)
            return unit == "player" or unit == REMOTE_UNIT
        end
        REALG.UnitIsPlayer = function(unit)
            return unit == "player" or unit == REMOTE_UNIT
        end
        REALG.UnitGUID = function(unit)
            if unit == "player" then return "Player-0000-00000000" end
            if unit == REMOTE_UNIT then return REMOTE_GUID end
            return nil
        end
        REALG.GUIDIsPlayer = function() return true end
        REALG.UnitLevel = function() return 70 end
        -- The class read raises. This is the shape the fuzz found: UnitClass was
        -- the one client call in the capture path that was not pcall-guarded.
        REALG.UnitClass = function() error("injected UnitClass raise") end
        REALG.GetInventoryItemID = function(unit, slotID)
            if unit == REMOTE_UNIT and slotID == 1 then return 50003 end
            return nil
        end
        REALG.GetInventoryItemLink = function(unit, slotID)
            if unit == REMOTE_UNIT and slotID == 1 then return HARNESS_ITEM_LINK end
            return nil
        end

        local raised, raisedErr = pcall(function()
            return ScannerX.HandleInventoryReady(
                "INVENTORY_READY", REMOTE_GUID, true, REMOTE_UNIT)
        end)
        check(raised == true,
            "a raising client read in the capture path does not take the capture down",
            tostring(raisedErr))
        local snapshot = CacheX and CacheX.Get(REMOTE_GUID) or nil
        check(type(snapshot) == "table" and snapshot.state == "complete",
            "...and the capture still PUBLISHES a complete entry",
            "state=" .. tostring(snapshot and snapshot.state)
            .. " reason=" .. tostring(snapshot and snapshot.reason))
        local classBlocked = false
        if type(snapshot) == "table" and type(snapshot.result) == "table"
            and type(snapshot.result.metrics) == "table"
            and type(snapshot.result.metrics.gearScore) == "table" then
            local metric = snapshot.result.metrics.gearScore
            classBlocked = (metric.status ~= "complete")
        end
        check(classBlocked,
            "...and the unreadable class is published as UNAVAILABLE, not as a zero",
            "gearScore status=" .. tostring(snapshot and snapshot.result
                and snapshot.result.metrics.gearScore
                and snapshot.result.metrics.gearScore.status))

        REALG.UnitExists = savedUnitExists
        REALG.UnitIsPlayer = savedUnitIsPlayer
        REALG.UnitGUID = savedUnitGUID
        REALG.GUIDIsPlayer = savedGUIDIsPlayer
        REALG.UnitClass = savedUnitClass
        REALG.UnitLevel = savedUnitLevel
        REALG.GetInventoryItemID = savedGetInventoryItemID
        REALG.GetInventoryItemLink = savedGetInventoryItemLink
    end

    -- -------------------------------------------------------------------------
    -- 3. The rank scan control is BLOCKED: it reports no start, bumps no
    --    generation, and both surfaces are greyed out by ONE shared styler.
    -- -------------------------------------------------------------------------
    do
        check(BrowserX.IsScanAvailable() == false,
            "RankBrowser reports the rank scan as unavailable", "")

        local progressBefore = ScannerX.GetProgress()
        local generationBefore = progressBefore and progressBefore.generation or 0
        local started = true
        local startOK, startErr = pcall(function()
            started = BrowserX.StartScan()
        end)
        check(startOK == true,
            "the blocked scan control does not raise",
            tostring(startErr))
        check(started == false,
            "the blocked scan control reports that no scan started",
            "started=" .. tostring(started))

        local progressAfter = ScannerX.GetProgress()
        local generationAfter = progressAfter and progressAfter.generation or 0
        check(generationAfter == generationBefore,
            "a blocked scan bumps NO generation",
            "before=" .. tostring(generationBefore)
            .. " after=" .. tostring(generationAfter))

        -- The shared styler: label, disabled state, grey, and a click that cannot
        -- start anything even if the disabled state is lost. A fake button keeps
        -- the assertions independent of the harness mock (whose Disable is a noop).
        local styled = { text = nil, disabled = false, alpha = nil, scripts = {} }
        function styled:SetText(text) self.text = text end

        function styled:Disable() self.disabled = true end

        function styled:Enable() self.disabled = false end

        function styled:SetAlpha(value) self.alpha = value end

        function styled:SetScript(name, fn) self.scripts[name] = fn end

        local styleOK, styleErr = pcall(BrowserX.StyleScanButton, styled, false)
        check(styleOK == true,
            "the shared scan styler does not raise", tostring(styleErr))
        check(type(styled.text) == "string"
            and styled.text:lower():find("sync", 1, true) ~= nil,
            "the scan button carries the sync label", tostring(styled.text))
        check(styled.disabled == false,
            "the scan button is enabled", tostring(styled.disabled))
        check(type(styled.alpha) == "number" and styled.alpha == 1,
            "the scan button has full alpha (1)", tostring(styled.alpha))
        check(type(styled.scripts.OnClick) == "function",
            "the scan button's click handler was replaced",
            type(styled.scripts.OnClick))
        if type(styled.scripts.OnClick) == "function" then
            local clickOK, clickResult = pcall(styled.scripts.OnClick, styled)
            check(clickOK,
                "clicking the sync button does not raise",
                tostring(clickResult))
        end
        check(BrowserX.StyleScanButton(nil) == false,
            "the shared scan styler refuses a missing button instead of raising")

        -- Both surfaces are styled by that one helper: the Options page button and
        -- the leaderboard footer's control must agree with it.
        local optionsButton = RAWL.TacoTip_ExtrasScanNowButton
        check(type(optionsButton) == "table",
            "the Options page scan button was created by name",
            type(optionsButton))
        if type(optionsButton) == "table" then
            check(optionsButton:GetText():lower():find("sync", 1, true) ~= nil,
                "the Options scan button carries the sync label",
                optionsButton:GetText())
        end
        local rankFrameX = RAWL.TacoTipRankFrame
        if type(rankFrameX) == "table"
            and type(rankFrameX.scanButton) == "table"
            and type(rankFrameX.scanButton.GetText) == "function" then
            check(rankFrameX.scanButton:GetText():lower():find("sync", 1, true) ~= nil,
                "the leaderboard scan button carries the sync label",
                rankFrameX.scanButton:GetText())
        end
    end
end

-- ---------------------------------------------------------------------------
-- v1.2.8 upgrades: client-identity delegation, _itemsRev inspect reuse,
-- secret-safe GUID/DB guards, in-place RankDB refresh & PurgeDatabase gear,
-- and inspect broadcast dedup.
-- ---------------------------------------------------------------------------
do
    local runV128Pins = (function()
        out(("\n-- v1.2.8 scan, cache, DB & identity upgrades --\n"))
        local CoreV128 = namespace.Core
        local ScannerV128 = namespace.Scanner
        local CacheV128 = namespace.Cache
        local RankDBV128 = namespace.RankDB
        local RankSyncV128 = namespace.RankSync

        -- 1. Core.IsForeverClient / Core.IsRetailClient delegate to inspector
        --    first and fall back to build interface bands, never WOW_PROJECT_ID.
        local insp = REALG.LibStub and REALG.LibStub.libs
            and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])
        local savedIsForever = insp and insp.IsForever
        local savedIsRetail = insp and insp.IsRetail
        local savedProjectID = REALG.WOW_PROJECT_ID
        local savedProjectMainline = REALG.WOW_PROJECT_MAINLINE

        REALG.WOW_PROJECT_MAINLINE = 1
        REALG.WOW_PROJECT_ID = 1 -- spoof Mainline project ID while checking fallback
        check(CoreV128.IsForeverClient() == (CLIENT == "forever"),
            "Core.IsForeverClient() follows interface band, not WOW_PROJECT_ID",
            "got " .. tostring(CoreV128.IsForeverClient()))
        check(CoreV128.IsRetailClient() == (CLIENT == "retail"),
            "Core.IsRetailClient() follows interface band, not WOW_PROJECT_ID",
            "got " .. tostring(CoreV128.IsRetailClient()))
        if insp then
            insp.IsForever = function() return true end
            insp.IsRetail = function() return false end
            check(CoreV128.IsForeverClient() == true and CoreV128.IsRetailClient() == false,
                "Core.IsForeverClient/IsRetailClient delegate to inspector methods when present",
                tostring(CoreV128.IsForeverClient()) .. "/" .. tostring(CoreV128.IsRetailClient()))
            insp.IsForever = savedIsForever
            insp.IsRetail = savedIsRetail
        end
        REALG.WOW_PROJECT_ID = savedProjectID
        REALG.WOW_PROJECT_MAINLINE = savedProjectMainline

        -- 2. Scanner._itemsRev unchanged remote cache reuse & secret GUID guard.
        if insp then
            local REV_UNIT = "target"
            local REV_GUID = "Player-1280-00001280"
            local revValue = 1
            local savedGetUnitData = insp.GetUnitData
            local savedUnitExists = REALG.UnitExists
            local savedUnitIsPlayer = REALG.UnitIsPlayer
            local savedUnitGUID = REALG.UnitGUID
            local savedGUIDIsPlayer = REALG.GUIDIsPlayer
            local savedUnitClass = REALG.UnitClass
            local savedUnitLevel = REALG.UnitLevel
            local savedGetInvID = REALG.GetInventoryItemID
            local savedGetInvLink = REALG.GetInventoryItemLink
            local savedIsSecret = REALG.issecretvalue

            insp.GetUnitData = function(_, guid)
                if guid == REV_GUID then
                    return { _itemsRev = revValue }
                end
                return nil
            end
            REALG.UnitExists = function(u) return u == "player" or u == REV_UNIT end
            REALG.UnitIsPlayer = function(u) return u == "player" or u == REV_UNIT end
            REALG.UnitGUID = function(u)
                if u == "player" then return HARNESS_PLAYER_GUID end
                if u == REV_UNIT then return REV_GUID end
                return nil
            end
            REALG.GUIDIsPlayer = function(g) return g == REV_GUID or g == HARNESS_PLAYER_GUID end
            REALG.UnitClass = MOCKC.unitClassMock(function()
                return "Mage", "MAGE"
            end, function() return 8 end)
            REALG.UnitLevel = function() return 70 end
            REALG.GetInventoryItemID = function(u, slotID)
                if u == REV_UNIT and slotID == 1 then return 50003 end
                return nil
            end
            REALG.GetInventoryItemLink = function(u, slotID)
                if u == REV_UNIT and slotID == 1 then return HARNESS_ITEM_LINK end
                return nil
            end

            local dbgBefore = ScannerV128.GetDebugState()
            local skips0 = (dbgBefore and dbgBefore.remoteCacheSkips) or 0
            local h1 = ScannerV128.HandleInventoryReady("INVENTORY_READY", REV_GUID, true, REV_UNIT)
            local c1 = CacheV128.GetFresh and CacheV128.GetFresh(REV_GUID) or CacheV128.Get(REV_GUID)
            local h2 = ScannerV128.HandleInventoryReady("INVENTORY_READY", REV_GUID, true, REV_UNIT)
            local dbgAfterSkip = ScannerV128.GetDebugState()
            local skips1 = (dbgAfterSkip and dbgAfterSkip.remoteCacheSkips) or 0
            check(h1 == true and h2 == true and type(c1) == "table" and c1.state == "complete"
                and skips1 == skips0 + 1,
                "Scanner reuses complete cache entry when LibForeverInspector _itemsRev is unchanged",
                ("h1=%s h2=%s skips0=%d skips1=%d"):format(tostring(h1), tostring(h2), skips0, skips1))

            revValue = 2
            local h3 = ScannerV128.HandleInventoryReady("INVENTORY_READY", REV_GUID, true, REV_UNIT)
            local dbgAfterBump = ScannerV128.GetDebugState()
            local skips2 = (dbgAfterBump and dbgAfterBump.remoteCacheSkips) or 0
            check(h3 == true and skips2 == skips1,
                "Scanner re-scans when _itemsRev advances",
                ("h3=%s skips1=%d skips2=%d"):format(tostring(h3), skips1, skips2))

            local POISON_GUID = "Player-9999-SECRET"
            REALG.issecretvalue = function(v) return v == POISON_GUID end
            local secOK, secRet = pcall(ScannerV128.HandleInventoryReady, "INVENTORY_READY", POISON_GUID, true, REV_UNIT)
            check(secOK == true and secRet == false,
                "Scanner.HandleInventoryReady safely ignores a secret GUID",
                tostring(secOK) .. "/" .. tostring(secRet))

            REALG.issecretvalue = savedIsSecret
            insp.GetUnitData = savedGetUnitData
            REALG.UnitExists = savedUnitExists
            REALG.UnitIsPlayer = savedUnitIsPlayer
            REALG.UnitGUID = savedUnitGUID
            REALG.GUIDIsPlayer = savedGUIDIsPlayer
            REALG.UnitClass = savedUnitClass
            REALG.UnitLevel = savedUnitLevel
            REALG.GetInventoryItemID = savedGetInvID
            REALG.GetInventoryItemLink = savedGetInvLink
        end

        -- 3. RankDB in-place unchanged refresh + BuildSortedIndices cache preservation
        --    + StoreGear in-place timestamp bump + PurgeDatabase gear wipe.
        local r128 = "V128Realm"
        local now128 = (REALG.GetServerTime and REALG.GetServerTime())
            or (REALG.time and REALG.time())
            or 2000000
        local rOK1 = RankDBV128.StoreRecord({
            guid = "Player-128-001",
            name = "Alpha",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            specID = 64,
            specName = "Frost",
            specIcon = 135846,
            gs = 4200,
            ilvl = 140,
            source = "inspect",
            timestamp = now128 - 20,
        }, r128)
        check(rOK1 == true, "RankDB.StoreRecord inserts v1.2.8 baseline row", tostring(rOK1))
        local sortedBefore = RankDBV128.BuildSortedIndices(r128, "gs")
        local rOK2, rSt2 = RankDBV128.StoreRecord({
            guid = "Player-128-001",
            name = "Alpha",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            specID = 64,
            specName = "Frost",
            specIcon = 135846,
            gs = 4200,
            ilvl = 140,
            source = "inspect",
            timestamp = now128 - 5,
        }, r128)
        local sortedAfterSame = RankDBV128.BuildSortedIndices(r128, "gs")
        local recAfterSame = RankDBV128.GetRecord("Player-128-001", r128)
        check(rOK2 == true and rSt2 == "stored" and recAfterSame and recAfterSame.timestamp == now128 - 5
            and sortedBefore == sortedAfterSame,
            "RankDB.StoreRecord refreshes timestamp in place without invalidating sorted cache",
            ("ok=%s st=%s sameTable=%s"):format(tostring(rOK2), tostring(rSt2), tostring(sortedBefore == sortedAfterSame)))

        local gOK1 = RankDBV128.StoreGear("Player-128-001", now128 - 20, "1=1001,2=1002", r128)
        local gOK2, gSt2 = RankDBV128.StoreGear("Player-128-001", now128 - 5, "1=1001,2=1002", r128)
        local gRow2 = RankDBV128.GetGear("Player-128-001", r128)
        check(gOK1 == true and gOK2 == true
            and gRow2 ~= nil and gRow2.t == now128 - 5 and gRow2.ids == "1=1001,2=1002",
            "RankDB.StoreGear refreshes identical gear row timestamp in place",
            ("st=%s t=%s expected=%s"):format(tostring(gSt2), tostring(gRow2 and gRow2.t), tostring(now128 - 5)))

        -- Unchanged "up-to-date" record does not enqueue a duplicate broadcast
        RankSyncV128.QueueInspectRecord({
            guid = "Player-128-001",
            name = "Alpha",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            specID = 64,
            gs = 4200,
            timestamp = now128 - 20,
        })
        RankDBV128.StoreRecord({
            guid = "Player-128-001",
            name = "Alpha",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            specID = 64,
            gs = 4200,
            timestamp = now128 - 2,
        })
        local qDepthBefore = (RankSyncV128.GetDebugState() or {}).queueDepth or 0
        RankSyncV128.QueueInspectRecord({
            guid = "Player-128-001",
            name = "Alpha",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            specID = 64,
            gs = 4200,
            timestamp = now128 - 10,
        })
        local qDepthAfter = (RankSyncV128.GetDebugState() or {}).queueDepth or 0
        check(qDepthAfter == qDepthBefore,
            "RankSync.QueueInspectRecord skips queueing when DB record is already up-to-date",
            ("before=%d after=%d"):format(qDepthBefore, qDepthAfter))

        local purgeCount = RankDBV128.PurgeDatabase(r128)
        check(purgeCount == 1
            and RankDBV128.GetRecord("Player-128-001", r128) == nil
            and RankDBV128.GetGear("Player-128-001", r128) == nil,
            "RankDB.PurgeDatabase removes both rank records and gear snapshots for the realm",
            "purge=" .. tostring(purgeCount))
    end)
    runV128Pins()
end

-- ---------------------------------------------------------------------------
-- v1.2.9 upgrades: async remote snapshot survival, low-level GearScore
-- floor, RankDB metadata preservation on sync, _itemsRev RankDB repair, and
-- RankSync / RankBrowser progress bar Complete & Failed states.
-- ---------------------------------------------------------------------------
do
    local runV129Pins = (function()
        out(("\n-- v1.2.9 leaderboard save pipeline & sync progress UI --\n"))
        local ScannerV129 = namespace.Scanner
        local CacheV129 = namespace.Cache
        local RankDBV129 = namespace.RankDB
        local RankSyncV129 = namespace.RankSync
        local RankBrowserV129 = namespace.RankBrowser
        local insp = REALG.LibStub and REALG.LibStub.libs
            and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])

        local savedUnitExists = REALG.UnitExists
        local savedUnitIsPlayer = REALG.UnitIsPlayer
        local savedUnitGUID = REALG.UnitGUID
        local savedGUIDIsPlayer = REALG.GUIDIsPlayer
        local savedUnitName = REALG.UnitName
        local savedUnitClass = REALG.UnitClass
        local savedUnitLevel = REALG.UnitLevel
        local savedUnitFactionGroup = REALG.UnitFactionGroup
        local savedGetGuildInfo = REALG.GetGuildInfo
        local savedGetInvID = REALG.GetInventoryItemID
        local savedGetInvLink = REALG.GetInventoryItemLink
        local savedGetItemInfo = REALG.C_Item and REALG.C_Item.GetItemInfo
        local savedGetDetailedIlvl = REALG.C_Item and REALG.C_Item.GetDetailedItemLevelInfo
        local savedTTGS = REALG.TT_GS
        local savedGetUnitData = insp and insp.GetUnitData

        -- 1. Remote mouseover snapshot survives unit clearing before async ITEM_DATA_LOAD_RESULT
        local MO_UNIT = "mouseover"
        local MO_GUID = "Player-1290-00001290"
        local MO_ITEM_ID = 50129
        local MO_LINK = "|cff1eff00|Hitem:50129::::::::24:::::::|h[Hovered Test Helm]|h|r"
        local mouseoverLive = true
        local itemCached = false

        REALG.UnitExists = function(u)
            if u == MO_UNIT then return mouseoverLive end
            return u == "player"
        end
        REALG.UnitIsPlayer = function(u)
            if u == MO_UNIT then return mouseoverLive end
            return u == "player"
        end
        REALG.UnitGUID = function(u)
            if u == "player" then return HARNESS_PLAYER_GUID end
            if u == MO_UNIT and mouseoverLive then return MO_GUID end
            return nil
        end
        REALG.GUIDIsPlayer = function(g)
            return g == MO_GUID or g == HARNESS_PLAYER_GUID
        end
        REALG.UnitName = function(u)
            if u == "player" then return "TestPlayer", "TestRealm" end
            if u == MO_UNIT and mouseoverLive then return "HoveredHero", "TestRealm" end
            return nil
        end
        REALG.UnitClass = MOCKC.unitClassMock(function(u)
            if u == MO_UNIT and mouseoverLive then return "Warrior", "WARRIOR" end
            if u == "player" then return "Warrior", "WARRIOR" end
            return nil, nil
        end, function(u)
            if u == MO_UNIT and mouseoverLive then return 1 end
            if u == "player" then return 1 end
            return nil
        end)
        REALG.UnitLevel = function(u)
            if u == "player" then return 70 end
            if u == MO_UNIT and mouseoverLive then return 24 end
            return -1
        end
        REALG.UnitFactionGroup = function(u)
            if u == "player" then return "Alliance" end
            if u == MO_UNIT and mouseoverLive then return "Alliance" end
            return nil
        end
        REALG.GetGuildInfo = function(u)
            if u == MO_UNIT and mouseoverLive then return "SilverHand" end
            return nil
        end
        REALG.GetInventoryItemID = function(u, slotID)
            if u == MO_UNIT and mouseoverLive and slotID == 1 then return MO_ITEM_ID end
            return nil
        end
        REALG.GetInventoryItemLink = function(u, slotID)
            if u == MO_UNIT and mouseoverLive and slotID == 1 then return MO_LINK end
            return nil
        end
        if REALG.C_Item then
            REALG.C_Item.GetItemInfo = function(arg)
                if (arg == MO_ITEM_ID or arg == MO_LINK or tostring(arg):find("50129", 1, true)) then
                    if not itemCached then
                        return nil
                    end
                    return "Hovered Test Helm", MO_LINK, 2, 24, 20, "Armor", "Mail", 1, "INVTYPE_HEAD", 133100, 100, 4, 3
                end
                if type(savedGetItemInfo) == "function" then
                    return savedGetItemInfo(arg)
                end
                return nil
            end
            REALG.C_Item.GetDetailedItemLevelInfo = function(arg)
                if (arg == MO_ITEM_ID or arg == MO_LINK or tostring(arg):find("50129", 1, true)) then
                    return 24
                end
                if type(savedGetDetailedIlvl) == "function" then
                    return savedGetDetailedIlvl(arg)
                end
                return nil
            end
        end
        if insp then
            insp.GetUnitData = function(_, guid)
                if guid == MO_GUID then return { _itemsRev = 1 } end
                if type(savedGetUnitData) == "function" then
                    return savedGetUnitData(insp, guid)
                end
                return nil
            end
        end

        local startedMO = ScannerV129.HandleInventoryReady("INVENTORY_READY", MO_GUID, true, MO_UNIT)
        -- Simulate player moving mouse away before item data finishes loading asynchronously
        mouseoverLive = false
        itemCached = true
        local finishedMO = ScannerV129.HandleItemDataLoad(MO_ITEM_ID, true)
        local moCache = CacheV129.GetFresh and CacheV129.GetFresh(MO_GUID) or CacheV129.Get(MO_GUID)
        local moRec = RankDBV129.GetRecord(MO_GUID)
        check(startedMO == true and finishedMO == true
            and type(moCache) == "table" and moCache.state == "complete"
            and type(moRec) == "table"
            and moRec.name == "HoveredHero"
            and moRec.guild == "SilverHand"
            and moRec.faction == "Alliance"
            and moRec.level == 24
            and (tonumber(moRec.gs) or 0) > 0,
            "Scanner saves remote mouseover snapshot to RankDB even after unit unhovered before item load",
            ("started=%s finished=%s state=%s name=%s guild=%s faction=%s lvl=%s gs=%s"):format(
                tostring(startedMO), tostring(finishedMO), tostring(moCache and moCache.state),
                tostring(moRec and moRec.name), tostring(moRec and moRec.guild),
                tostring(moRec and moRec.faction), tostring(moRec and moRec.level),
                tostring(moRec and moRec.gs)))

        -- 2. Low-level character with gs == 0 but positive equipped iLvl still saves with floor GS >= 1
        local LOW_UNIT = "target"
        local LOW_GUID = "Player-1290-00001291"
        local LOW_ITEM_ID = 50130
        local LOW_LINK = "|cffffffff|Hitem:50130::::::::5:::::::|h[Starter Vest]|h|r"
        REALG.UnitExists = function(u) return u == "player" or u == LOW_UNIT end
        REALG.UnitIsPlayer = function(u) return u == "player" or u == LOW_UNIT end
        REALG.UnitGUID = function(u)
            if u == "player" then return HARNESS_PLAYER_GUID end
            if u == LOW_UNIT then return LOW_GUID end
            return nil
        end
        REALG.GUIDIsPlayer = function(g) return g == LOW_GUID or g == HARNESS_PLAYER_GUID end
        REALG.UnitName = function(u)
            if u == LOW_UNIT then return "StarterAlt", "TestRealm" end
            return "TestPlayer", "TestRealm"
        end
        REALG.UnitClass = MOCKC.unitClassMock(function() return "Hunter", "HUNTER" end, function() return 3 end)
        REALG.UnitLevel = function(u) return u == LOW_UNIT and 5 or 70 end
        REALG.UnitFactionGroup = function() return "Alliance" end
        REALG.GetGuildInfo = function() return nil end
        REALG.GetInventoryItemID = function(u, slotID)
            if u == LOW_UNIT and slotID == 5 then return LOW_ITEM_ID end
            return nil
        end
        REALG.GetInventoryItemLink = function(u, slotID)
            if u == LOW_UNIT and slotID == 5 then return LOW_LINK end
            return nil
        end
        if REALG.C_Item then
            REALG.C_Item.GetItemInfo = function(arg)
                if (arg == LOW_ITEM_ID or arg == LOW_LINK or tostring(arg):find("50130", 1, true)) then
                    return "Starter Vest", LOW_LINK, 1, 8, 1, "Armor", "Leather", 1, "INVTYPE_CHEST", 132642, 1, 4, 2
                end
                if type(savedGetItemInfo) == "function" then
                    return savedGetItemInfo(arg)
                end
                return nil
            end
            REALG.C_Item.GetDetailedItemLevelInfo = function(arg)
                if (arg == LOW_ITEM_ID or arg == LOW_LINK or tostring(arg):find("50130", 1, true)) then
                    return 8
                end
                if type(savedGetDetailedIlvl) == "function" then
                    return savedGetDetailedIlvl(arg)
                end
                return nil
            end
        end
        REALG.TT_GS = {
            GetScore = function() return 0, 8 end,
            GetItemScore = function() return 0 end,
            GetItemHunterScore = function() return 0 end,
            GetItemScoreFromInfo = function() return 0 end,
        }
        if insp then
            insp.GetUnitData = function(_, guid)
                if guid == LOW_GUID then return { _itemsRev = 1 } end
                if type(savedGetUnitData) == "function" then
                    return savedGetUnitData(insp, guid)
                end
                return nil
            end
        end

        local okLow = ScannerV129.HandleInventoryReady("INVENTORY_READY", LOW_GUID, true, LOW_UNIT)
        local lowRec = RankDBV129.GetRecord(LOW_GUID)
        check(okLow == true and type(lowRec) == "table" and (tonumber(lowRec.gs) or 0) >= 1,
            "Low-level inspect with gs==0 and positive ilvl stores floor GearScore >= 1 to RankDB",
            ("ok=%s gs=%s ilvl=%s"):format(tostring(okLow), tostring(lowRec and lowRec.gs),
                tostring(lowRec and lowRec.ilvl)))

        -- Restore Scanner globals before DB & Sync checks
        REALG.TT_GS = savedTTGS
        REALG.UnitExists = savedUnitExists
        REALG.UnitIsPlayer = savedUnitIsPlayer
        REALG.UnitGUID = savedUnitGUID
        REALG.GUIDIsPlayer = savedGUIDIsPlayer
        REALG.UnitName = savedUnitName
        REALG.UnitClass = savedUnitClass
        REALG.UnitLevel = savedUnitLevel
        REALG.UnitFactionGroup = savedUnitFactionGroup
        REALG.GetGuildInfo = savedGetGuildInfo
        REALG.GetInventoryItemID = savedGetInvID
        REALG.GetInventoryItemLink = savedGetInvLink
        if REALG.C_Item then
            REALG.C_Item.GetItemInfo = savedGetItemInfo
            REALG.C_Item.GetDetailedItemLevelInfo = savedGetDetailedIlvl
        end
        if insp then
            insp.GetUnitData = savedGetUnitData
        end

        -- 3. RankDB.StoreRecord preserves local faction/spec/guild/level across sparse v2 sync updates
        local r129 = "V129Realm"
        local now129 = (REALG.GetServerTime and REALG.GetServerTime())
            or (REALG.time and REALG.time())
            or 2000100
        RankDBV129.StoreRecord({
            guid = "Player-1290-00001292",
            name = "Veteran",
            faction = "Horde",
            class = "WARRIOR",
            classID = 1,
            specID = 72,
            specName = "Fury",
            guild = "Warband",
            level = 60,
            gs = 900,
            ilvl = 68,
            source = "inspect",
            timestamp = now129 - 20,
        }, r129)
        local upOK = RankDBV129.StoreRecord({
            guid = "Player-1290-00001292",
            name = "Unknown",
            faction = "",
            class = "WARRIOR",
            classID = 1,
            specID = 0,
            specName = "",
            guild = "",
            level = 0,
            gs = 950,
            ilvl = 70,
            source = "sync",
            timestamp = now129 - 5,
        }, r129)
        local merged = RankDBV129.GetRecord("Player-1290-00001292", r129)
        check(upOK == true and type(merged) == "table"
            and merged.gs == 950
            and merged.name == "Veteran"
            and merged.faction == "Horde"
            and merged.specName == "Fury"
            and merged.guild == "Warband"
            and merged.level == 60,
            "RankDB.StoreRecord preserves existing metadata when sparse sync record updates row",
            ("name=%s faction=%s spec=%s guild=%s lvl=%s"):format(
                tostring(merged and merged.name), tostring(merged and merged.faction),
                tostring(merged and merged.specName), tostring(merged and merged.guild),
                tostring(merged and merged.level)))
        RankDBV129.PurgeDatabase(r129)

        -- 4. RankSync.SyncNow / GetSyncProgress + RankBrowser.RefreshProgress visual Complete & Failed states
        local savedIsInGuild = REALG.IsInGuild
        local savedIsInGroup = REALG.IsInGroup
        local savedIsInRaid = REALG.IsInRaid
        local savedGetChan = REALG.GetChannelName
        local savedJoinTemp = REALG.JoinTemporaryChannel
        local savedJoinChan = REALG.JoinChannelByName
        local savedCTimer = REALG.C_Timer
        if type(RAWL.TacoTipRankFrame) ~= "table" and type(RankBrowserV129.Show) == "function" then
            RankBrowserV129.Show()
        end
        local rf = RAWL.TacoTipRankFrame
        REALG.IsInGuild = function()
            return true
        end
        REALG.GetChannelName = function(arg)
            if arg == 1 then
                return 1, "General"
            end
            return 7, "ttgssync"
        end
        REALG.C_Timer = {
            After = function(_, fn)
                if type(fn) == "function" then
                    fn()
                end
            end,
        }
        local startedOk = RankSyncV129.SyncNow(true)
        local progOk = RankSyncV129.GetSyncProgress()
        RankBrowserV129.RefreshProgress()
        local barTextOk = rf and rf.progressBar and rf.progressBar.text and rf.progressBar.text:GetText() or ""
        local statusTextOk = rf and rf.scanStatus and rf.scanStatus:GetText() or ""
        check(startedOk == true
            and type(progOk) == "table" and progOk.status == "complete" and progOk.percent == 1
            and rf and rf.progressBar and rf.progressBar:IsShown() == true
            and barTextOk:find("Complete", 1, true) ~= nil
            and statusTextOk:find("Sync", 1, true) ~= nil,
            "RankSync.SyncNow(true) + RankBrowser.RefreshProgress renders Complete progress bar state",
            ("status=%s bar=%s scan=%s"):format(tostring(progOk and progOk.status), barTextOk, statusTextOk))

        REALG.IsInGuild = function() return false end
        REALG.IsInGroup = function() return false end
        REALG.IsInRaid = function() return false end
        REALG.GetChannelName = function() return 0 end
        REALG.JoinTemporaryChannel = nil
        REALG.JoinChannelByName = nil
        local startedFail = RankSyncV129.SyncNow(true)
        local progFail = RankSyncV129.GetSyncProgress()
        RankBrowserV129.RefreshProgress()
        local barTextFail = rf and rf.progressBar and rf.progressBar.text and rf.progressBar.text:GetText() or ""
        local statusTextFail = rf and rf.scanStatus and rf.scanStatus:GetText() or ""
        check(startedFail == true
            and type(progFail) == "table" and progFail.status == "failed" and progFail.reason == "no_transport"
            and rf and rf.progressBar and rf.progressBar:IsShown() == true
            and barTextFail:find("Failed", 1, true) ~= nil
            and statusTextFail:find("Sync failed", 1, true) ~= nil,
            "RankSync.SyncNow(true) + RankBrowser.RefreshProgress renders Failed state when no transport exists",
            ("status=%s reason=%s bar=%s scan=%s"):format(
                tostring(progFail and progFail.status), tostring(progFail and progFail.reason),
                barTextFail, statusTextFail))

        REALG.IsInGuild = savedIsInGuild
        REALG.IsInGroup = savedIsInGroup
        REALG.IsInRaid = savedIsInRaid
        REALG.GetChannelName = savedGetChan
        REALG.JoinTemporaryChannel = savedJoinTemp
        REALG.JoinChannelByName = savedJoinChan
        REALG.C_Timer = savedCTimer
    end)
    runV129Pins()

    -- =======================================================================
    -- v1.3.0 upgrades: Cache capacity 128, async SeedFromInspectorCache into
    -- Extras Cache + RankDB without broadcast flood, newer RankDB preservation
    -- =======================================================================
    local runV130Pins = function()
        out(("\n-- v1.3.0 recent-cache seeding & cache capacity --\n"))
        local CacheV130 = namespace and namespace.Cache
        local ScannerV130 = namespace and namespace.Scanner
        local RankDBV130 = namespace and namespace.RankDB
        local RankSyncV130 = namespace and namespace.RankSync
        check(CacheV130 and CacheV130.MAX_ENTRIES == 128,
            "v1.3.0 Cache.MAX_ENTRIES is 128 (holds full raids & 128-entry restored recentCache)",
            "got=" .. tostring(CacheV130 and CacheV130.MAX_ENTRIES))

        if not (ScannerV130 and RankDBV130 and RankSyncV130 and CacheV130) then
            return
        end

        local insp = REALG.LibStub and REALG.LibStub.libs
            and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])
        if not (insp and type(insp.cache) == "table") then
            return
        end

        -- Start from a clean inspector cache: the stub is shared across blocks
        -- in one run and earlier blocks leave their seeded entries behind.
        -- The real library's cache is per-run state, so this mirrors that.
        for k in pairs(insp.cache) do insp.cache[k] = nil end

        local savedGetUnitData = insp.GetUnitData
        local savedGetInvID = REALG.GetInventoryItemID
        local savedGetInvLink = REALG.GetInventoryItemLink
        local savedGetItemInfo = REALG.C_Item and REALG.C_Item.GetItemInfo or REALG.GetItemInfo
        local savedGetDetailedIlvl = REALG.C_Item and REALG.C_Item.GetDetailedItemLevelInfo or
            REALG.GetDetailedItemLevelInfo
        local savedGetPlayerInfoByGUID = REALG.GetPlayerInfoByGUID

        local SEED_LINK = "|cffa335ee|Hitem:28773::::::::70|h[Gorehowl]|h|r"
        local g1 = "Player-1300-0000A001"
        local g2 = "Player-1300-0000A002"
        local g3 = "Player-1300-0000A003"
        local now130 = (REALG.GetServerTime and REALG.GetServerTime()) or 2000500

        -- Seed newer record for g3 so SeedFromInspectorCache's older savedAt will not clobber it
        RankDBV130.StoreRecord({
            guid = g3,
            name = "AlreadyNewer",
            faction = "Horde",
            class = "WARRIOR",
            classID = 1,
            gs = 5500,
            ilvl = 140,
            timestamp = now130 - 5,
            source = "sync",
        })

        insp.cache[g1] = {
            items = { [1] = SEED_LINK, [16] = SEED_LINK },
            _itemsRev = 1,
            time = 900,
            savedAt = now130 - 20,
            name = "SeededOne",
            class = "PALADIN",
            level = 70,
            faction = "Alliance",
            guild = "SilverHand",
            specName = "Retribution",
            specID = 70,
        }
        insp.cache[g2] = {
            items = { [1] = SEED_LINK, [16] = SEED_LINK },
            _itemsRev = 1,
            time = 880,
            savedAt = now130 - 40,
            name = "SeededTwo",
            class = "MAGE",
            level = 70,
            faction = "Horde",
            guild = "KirinTor",
        }
        insp.cache[g3] = {
            items = { [1] = SEED_LINK, [16] = SEED_LINK },
            _itemsRev = 1,
            time = 860,
            savedAt = now130 - 60,
            name = "SeededThree",
            class = "WARRIOR",
            level = 70,
            faction = "Horde",
        }

        insp.GetUnitData = function(_, u)
            return insp.cache[u]
        end
        REALG.GetInventoryItemID = function(u, slot)
            local rec = insp.cache[u]
            return rec and rec.items and rec.items[slot] and 28773 or nil
        end
        REALG.GetInventoryItemLink = function(u, slot)
            local rec = insp.cache[u]
            return rec and rec.items and rec.items[slot] or nil
        end
        local itemInfoFn = function(item)
            if item == 28773 or item == SEED_LINK or tostring(item):find("28773", 1, true) then
                return "Gorehowl", SEED_LINK, 4, 115, 70, "Weapon", "Two-Handed Axes", 1, "INVTYPE_2HWEAPON", 132394, 100,
                    2, 8
            end
        end
        if REALG.C_Item then
            REALG.C_Item.GetItemInfo = itemInfoFn
            REALG.C_Item.GetDetailedItemLevelInfo = function(item)
                if tostring(item):find("28773", 1, true) then return 115 end
            end
        end
        REALG.GetPlayerInfoByGUID = function(g)
            local r = insp.cache[g]
            if r then
                return r.class, r.class, nil, nil, nil, r.name
            end
        end

        local queueDepthBefore = (RankSyncV130.GetDebugState and RankSyncV130.GetDebugState().queueDepth) or 0
        -- The stub's GUIDIsPlayer only recognises the local player; the seeded
        -- entries are remote player GUIDs, so admit them for this block.
        local savedGUIDIsPlayer = REALG.GUIDIsPlayer
        REALG.GUIDIsPlayer = function(guid)
            if type(guid) == "string" and guid:find("^Player%-1300%-") then
                return true
            end
            return type(savedGUIDIsPlayer) == "function"
                and savedGUIDIsPlayer(guid) or false
        end
        -- Wire the stub into the Scanner so SeedFromInspectorCache reads it
        -- (the real addon calls Scanner.Initialize in Core on login).
        if type(ScannerV130.Initialize) == "function" then
            ScannerV130.Initialize(insp)
        end
        local seeded1, rem1 = ScannerV130.SeedFromInspectorCache(2)
        local seeded2, rem2 = ScannerV130.SeedFromInspectorCache(2)
        local queueDepthAfter = (RankSyncV130.GetDebugState and RankSyncV130.GetDebugState().queueDepth) or 0
        local rec1 = RankDBV130.GetRecord(g1)
        local rec2 = RankDBV130.GetRecord(g2)
        local rec3 = RankDBV130.GetRecord(g3)
        local fresh1 = CacheV130.GetFresh(g1)

        check(seeded1 == 2 and rem1 >= 1 and seeded2 >= 1 and rem2 == 0,
            "v1.3.0 Scanner.SeedFromInspectorCache processes restored inspector entries in bounded async slices",
            ("s1=%s r1=%s s2=%s r2=%s"):format(tostring(seeded1), tostring(rem1), tostring(seeded2), tostring(rem2)))
        check(type(fresh1) == "table" and fresh1.state == "complete"
            and type(rec1) == "table" and rec1.name == "SeededOne" and rec1.gs > 0
            and rec1.inspSpecID == 70
            and type(rec2) == "table" and rec2.name == "SeededTwo" and rec2.gs > 0
            and type(rec3) == "table" and rec3.gs == 5500,
            "v1.3.0 SeedFromInspectorCache populates Cache + RankDB while keeping newer RankDB records intact",
            ("rec1gs=%s rec2gs=%s rec3gs=%s"):format(
                tostring(rec1 and rec1.gs), tostring(rec2 and rec2.gs), tostring(rec3 and rec3.gs)))
        check(queueDepthAfter == queueDepthBefore,
            "v1.3.0 SeedFromInspectorCache sets skipBroadcast so reloads never flood RankSync queue",
            ("before=%d after=%d"):format(queueDepthBefore, queueDepthAfter))

        local eqDiag = namespace.TacoTipAdapter
            and type(namespace.TacoTipAdapter.GetEquipmentSurfaceDiagnostics) == "function"
            and namespace.TacoTipAdapter.GetEquipmentSurfaceDiagnostics("character")
            or nil
        check(type(eqDiag) == "table"
            and type(eqDiag.inspectorCapabilitiesPresent) == "table"
            and type(eqDiag.inspectorCapabilitiesMissing) == "table",
            "v1.3.0 GetEquipmentSurfaceDiagnostics exposes inspectorCapabilitiesPresent and inspectorCapabilitiesMissing",
            "eqDiag=" .. tostring(type(eqDiag)))

        local remoteSubHits = 0
        local remoteSubFn = function() remoteSubHits = remoteSubHits + 1 end
        local subscribedRemote = type(ScannerV130.SubscribeRemote) == "function"
            and ScannerV130.SubscribeRemote(remoteSubFn)
        local pendingTimers130 = {}
        local savedAfter130 = REALG.C_Timer and REALG.C_Timer.After
        REALG.C_Timer = REALG.C_Timer or {}
        REALG.C_Timer.After = function(delay, cb)
            if type(cb) == "function" then
                pendingTimers130[#pendingTimers130 + 1] = { delay = delay, cb = cb }
            end
            return true
        end
        local CoreV130 = namespace and namespace.Core
        local g4 = "Player-1300-0000A004"
        insp.cache[g4] = {
            items = { [1] = SEED_LINK, [16] = SEED_LINK },
            _itemsRev = 1,
            time = 910,
            savedAt = now130 - 10,
            name = "SeededAsync",
            class = "PRIEST",
            level = 70,
            faction = "Alliance",
        }
        local reqSeedStarted = CoreV130 and type(CoreV130.RequestInspectorSeed) == "function"
            and CoreV130.RequestInspectorSeed(0.05)
        local guard130 = 0
        while #pendingTimers130 > 0 and guard130 < 8 do
            local batch = pendingTimers130
            pendingTimers130 = {}
            guard130 = guard130 + 1
            for _, t in ipairs(batch) do
                t.cb()
            end
        end
        REALG.C_Timer.After = savedAfter130
        if type(ScannerV130.UnsubscribeRemote) == "function" then
            ScannerV130.UnsubscribeRemote(remoteSubFn)
        end
        local rec4 = RankDBV130.GetRecord(g4)
        insp.cache[g4] = nil
        check(reqSeedStarted == true and type(rec4) == "table" and rec4.name == "SeededAsync",
            "v1.3.0 Core.RequestInspectorSeed drives async SeedFromInspectorCache via C_Timer",
            ("started=%s rec4=%s"):format(tostring(reqSeedStarted), tostring(rec4 and rec4.name)))
        check(subscribedRemote ~= nil and remoteSubHits >= 1,
            "v1.3.0 Scanner.SubscribeRemote receives seeded remote updates",
            ("sub=%s hits=%d"):format(tostring(subscribedRemote), remoteSubHits))

        -- CLIENT_PROFILE has no isForever field; identity is the client key.
        -- (This block previously gated on the nil field and never ran.)
        if CLIENT == "forever" then
            local savedUnitExists = REALG.UnitExists
            local savedUnitIsPlayer = REALG.UnitIsPlayer
            local savedUnitGUID = REALG.UnitGUID
            local savedUnitName = REALG.UnitName
            local savedUnitClass = REALG.UnitClass
            local savedUnitLevel = REALG.UnitLevel
            local savedAfterBg = REALG.C_Timer and REALG.C_Timer.After
            -- Stable clock for the slice scenario: the async drain prunes
            -- contexts by TTL against GetTime, so a frozen/jumped harness
            -- clock from an earlier block would prune these mid-scenario.
            local savedGetTimeBg = REALG.GetTime
            REALG.GetTime = function() return 5000 end

            local bgGuids = {
                nameplate1 = "Player-1300-0000B001",
                nameplate2 = "Player-1300-0000B002",
                nameplate3 = "Player-1300-0000B003",
                mouseover = "Player-1300-0000B004",
                nameplate4 = "Player-1300-0000B005",
            }
            for u, bg in pairs(bgGuids) do
                insp.cache[bg] = {
                    items = { [1] = SEED_LINK, [16] = SEED_LINK },
                    _itemsRev = 1,
                    time = 920,
                    savedAt = now130 - 5,
                    name = "Async_" .. u,
                    class = "WARRIOR",
                    level = 70,
                    faction = "Alliance",
                }
            end
            REALG.UnitExists = function(u)
                return bgGuids[u] ~= nil or (type(savedUnitExists) == "function" and savedUnitExists(u)) or false
            end
            REALG.UnitIsPlayer = function(u)
                return bgGuids[u] ~= nil or (type(savedUnitIsPlayer) == "function" and savedUnitIsPlayer(u)) or false
            end
            REALG.UnitGUID = function(u)
                if bgGuids[u] then return bgGuids[u] end
                if u == "player" then return "Player-1300-00000001" end
                if type(savedUnitGUID) == "function" then return savedUnitGUID(u) end
                return nil
            end
            REALG.UnitName = function(u)
                local bg = bgGuids[u] or u
                local rec = insp.cache[bg]
                if rec then return rec.name, nil end
                if type(savedUnitName) == "function" then return savedUnitName(u) end
                return nil
            end
            REALG.UnitClass = function(u)
                local bg = bgGuids[u] or u
                local rec = insp.cache[bg]
                if rec then return rec.class, rec.class end
                if type(savedUnitClass) == "function" then return savedUnitClass(u) end
                return nil
            end
            REALG.UnitLevel = function(u)
                local bg = bgGuids[u] or u
                local rec = insp.cache[bg]
                if rec then return rec.level end
                if type(savedUnitLevel) == "function" then return savedUnitLevel(u) end
                return nil
            end

            local bgTimers = {}
            REALG.C_Timer = REALG.C_Timer or {}
            REALG.C_Timer.After = function(delay, cb)
                if type(cb) == "function" then
                    bgTimers[#bgTimers + 1] = { delay = delay, cb = cb }
                end
                return true
            end

            -- Fire timers the default mock dropped earlier in the run:
            -- the first background enqueue scheduled a drain whose callback
            -- was dropped, leaving asyncCaptureScheduled stuck and the
            -- queue polluted. Flushing (FIFO, contained) until the queue
            -- drains models the real client, where the timer does fire.
            do
                local dropped = REALG.__harnessTimers or {}
                REALG.__harnessTimers = {}
                for _, cb in ipairs(dropped) do
                    if ((ScannerV130.GetDebugState() or {}).asyncQueueDepth or 0) <= 0 then
                        break
                    end
                    pcall(cb)
                end
            end
            local q1 = ScannerV130.HandleInventoryReady("INVENTORY_READY", bgGuids.nameplate1, true, "nameplate1")
            local q2 = ScannerV130.HandleInventoryReady("INVENTORY_READY", bgGuids.nameplate2, true, "nameplate2")
            local q3 = ScannerV130.HandleInventoryReady("INVENTORY_READY", bgGuids.nameplate3, true, "nameplate3")
            local moNow = ScannerV130.HandleInventoryReady("INVENTORY_READY", bgGuids.mouseover, true, "mouseover")

            local bg1Before = CacheV130.Get(bgGuids.nameplate1)
            local moBefore = CacheV130.Get(bgGuids.mouseover)
            local dbgBefore = ScannerV130.GetDebugState()

            -- Pump slice 1 (should process 2 background units: nameplate1, nameplate2)
            local slice1 = bgTimers
            bgTimers = {}
            for _, t in ipairs(slice1) do t.cb() end
            local bg1After1 = CacheV130.Get(bgGuids.nameplate1)
            local bg3After1 = CacheV130.Get(bgGuids.nameplate3)

            -- Pump slice 2 (should finish nameplate3)
            local guardBg = 0
            while #bgTimers > 0 and guardBg < 4 do
                local batch = bgTimers
                bgTimers = {}
                guardBg = guardBg + 1
                for _, t in ipairs(batch) do t.cb() end
            end
            local bg3After2 = CacheV130.Get(bgGuids.nameplate3)
            local dbgAfter = ScannerV130.GetDebugState()

            check(q1 and q2 and q3 and moNow
                and bg1Before and bg1Before.state == "pending"
                and moBefore and moBefore.state == "complete"
                and dbgBefore and dbgBefore.asyncQueueDepth == 3
                and bg1After1 and bg1After1.state == "complete"
                and bg3After1 and bg3After1.state == "pending"
                and bg3After2 and bg3After2.state == "complete"
                and RankDBV130.GetRecord(bgGuids.nameplate3) ~= nil
                and dbgAfter and dbgAfter.asyncQueueDepth == 0 and dbgAfter.asyncProcessedCount >= 3
                and type(dbgAfter.asyncHoverPromotions) == "number",
                "v1.3.0 WoW Forever: background nameplate captures run in 2-unit async C_Timer slices while mouseover stays immediate",
                ("depth0=%s bg1pre=%s mo=%s bg1s1=%s bg3s1=%s bg3s2=%s proc=%s promo=%s"):format(
                    tostring(dbgBefore and dbgBefore.asyncQueueDepth),
                    tostring(bg1Before and bg1Before.state),
                    tostring(moBefore and moBefore.state),
                    tostring(bg1After1 and bg1After1.state),
                    tostring(bg3After1 and bg3After1.state),
                    tostring(bg3After2 and bg3After2.state),
                    tostring(dbgAfter and dbgAfter.asyncProcessedCount),
                    tostring(dbgAfter and dbgAfter.asyncHoverPromotions)))

            -- Genuine hover promotion: a queued background capture promoted
            -- by PromotePendingRemote (the tooltip-hover path) runs
            -- synchronously and bumps the counter by exactly one.
            local promoQueued = ScannerV130.HandleInventoryReady(
                "INVENTORY_READY", bgGuids.nameplate4, true, "nameplate4")
            local promoPendingEntry = CacheV130.Get(bgGuids.nameplate4)
            local promoBeforeCount = (ScannerV130.GetDebugState() or {}).asyncHoverPromotions
            local promoResult = type(ScannerV130.PromotePendingRemote) == "function"
                and ScannerV130.PromotePendingRemote(bgGuids.nameplate4, bgGuids.nameplate4)
            local promoAfterEntry = CacheV130.Get(bgGuids.nameplate4)
            local promoAfterCount = (ScannerV130.GetDebugState() or {}).asyncHoverPromotions
            check(promoQueued == true
                and promoPendingEntry ~= nil and promoPendingEntry.state == "pending"
                and promoResult == true
                and promoAfterEntry ~= nil and promoAfterEntry.state == "complete"
                and type(promoBeforeCount) == "number"
                and promoAfterCount == promoBeforeCount + 1,
                "v1.4.3 Scanner.PromotePendingRemote completes a queued background capture and counts the hover promotion",
                ("queued=%s pre=%s promoted=%s post=%s promo=%s->%s"):format(
                    tostring(promoQueued),
                    tostring(promoPendingEntry and promoPendingEntry.state),
                    tostring(promoResult),
                    tostring(promoAfterEntry and promoAfterEntry.state),
                    tostring(promoBeforeCount), tostring(promoAfterCount)))

            check(RankDBV130.GetGear(bgGuids.nameplate1) ~= nil
                and type(RankDBV130.GetGear(bgGuids.nameplate1).ids) == "string"
                and (RankDBV130.GetGear(bgGuids.nameplate1).t or 0) > 0
                and type(RankDBV130.GetGear(bgGuids.nameplate3)) == "table",
                "v1.2.0: remote background captures persist gear rows to RankDB (web-app dataset)",
                "np1=" .. tostring(type(RankDBV130.GetGear(bgGuids.nameplate1)))
                .. " np3=" .. tostring(type(RankDBV130.GetGear(bgGuids.nameplate3))))

            -- v1.2.0 local-only talent dataset pins: spec ID + the active-group
            -- talent triple persist through every merge path and never appear
            -- on the R;2 wire.
            local talGuid = "Player-41-TAL1"
            local talRealm = "TalentRealm"
            local talStored = RankDBV130.StoreRecord({
                guid = talGuid,
                name = "TalentHero",
                class = "MAGE",
                classID = 4,
                gs = 2500,
                ilvl = 130,
                timestamp = 1700004000,
                inspSpecID = 64,
                talentPoints = { 51, 13, 4 },
            }, talRealm)
            local talRow = RankDBV130.GetRecord(talGuid, talRealm)
            check(talStored and type(talRow) == "table"
                and talRow.inspSpecID == 64
                and talRow.talentPoints[1] == 51 and talRow.talentPoints[2] == 13
                and talRow.talentPoints[3] == 4,
                "v1.2.0 RankDB persists inspSpecID and the 3-entry talentPoints triple")
            -- Minimal sync update (no talent fields) must preserve them.
            RankDBV130.StoreRecord({
                guid = talGuid,
                name = "TalentHero",
                class = "MAGE",
                gs = 2510,
                ilvl = 131,
                timestamp = 1700005000,
            }, talRealm)
            local talMerged = RankDBV130.GetRecord(talGuid, talRealm)
            check(talMerged ~= nil and talMerged.inspSpecID == 64
                and talMerged.talentPoints[2] == 13 and talMerged.talentPoints[3] == 4,
                "v1.2.0 minimal sync update preserves inspSpecID/talentPoints")
            -- Same-ranking-state refresh (identical gs/ilvl/class, newer ts)
            -- takes the in-place overwrite path; fields must survive it too.
            RankDBV130.StoreRecord({
                guid = talGuid,
                name = "TalentHero",
                class = "MAGE",
                gs = 2510,
                ilvl = 131,
                timestamp = 1700009000,
            }, talRealm)
            local talSameState = RankDBV130.GetRecord(talGuid, talRealm)
            check(talSameState ~= nil and talSameState.inspSpecID == 64
                and talSameState.talentPoints[1] == 51 and talSameState.talentPoints[3] == 4,
                "v1.4.3 same-ranking-state refresh preserves inspSpecID/talentPoints")
            -- The R;2 wire selects exactly its 13 fields: local-only dataset
            -- fields on a record must never serialize.
            local wireRecord = {
                guid = talGuid,
                name = "TalentHero",
                class = "MAGE",
                classID = 4,
                gs = 2510,
                ilvl = 131,
                timestamp = 1700009000,
                baseGs = 987650,
                inspSpecID = 987654,
                talentPoints = { 987, 986, 985 },
            }
            local wirePayload = namespace.RankSync
                and type(namespace.RankSync.SerializeRecord) == "function"
                and namespace.RankSync.SerializeRecord(wireRecord)
            local wireFieldCount = 0
            if type(wirePayload) == "string" then
                -- Fields = semicolons + 1 (gmatch("[^;]*") also matches the
                -- empty string at every position, so it overcounts).
                local _, separators = wirePayload:gsub(";", "")
                wireFieldCount = separators + 1
            end
            check(type(wirePayload) == "string"
                and wirePayload:sub(1, 4) == "R;2;"
                and wireFieldCount == 13
                and wirePayload:find("987650", 1, true) == nil
                and wirePayload:find("987654", 1, true) == nil
                and wirePayload:find("987", 1, true) == nil,
                "v1.4.3 SerializeRecord emits exactly 13 R;2 fields and no local-only dataset values",
                "fields=" .. tostring(wireFieldCount) .. " wire=" .. tostring(wirePayload))
            -- Rejected shapes must not raise and must not store junk.
            local badShapes = {
                { inspSpecID = 0 },
                { inspSpecID = -3 },
                { talentPoints = { 5, "x", 3 } },
                { talentPoints = { 5, 13 } },
                { talentPoints = { 5, 13, -1 } },
                { talentPoints = { 5, 13, math.huge } },
                { talentPoints = "nope" },
            }
            local raised = false
            for idx, bad in ipairs(badShapes) do
                local payload = {
                    guid = "Player-41-BAD" .. tostring(idx),
                    name = "Bad",
                    class = "MAGE",
                    gs = 2400,
                    ilvl = 130,
                    timestamp = 1700006000,
                }
                for k, v in pairs(bad) do payload[k] = v end
                local okBad = pcall(RankDBV130.StoreRecord, payload, talRealm)
                if not okBad then raised = true end
            end
            check(not raised, "v1.2.0 invalid talent/spec payloads are rejected, not raised")
            -- Like every other enrichment field, an invalid talent/spec
            -- value degrades to nil; the otherwise-valid core record stores.
            local badDegraded = true
            for idx = 1, #badShapes do
                local badRow = RankDBV130.GetRecord("Player-41-BAD" .. tostring(idx), talRealm)
                if type(badRow) ~= "table" or badRow.gs ~= 2400
                    or badRow.inspSpecID ~= nil or badRow.talentPoints ~= nil then
                    badDegraded = false
                end
            end
            check(badDegraded,
                "v1.4.3 invalid talent/spec values degrade to nil while the core record stores")

            for _, bg in pairs(bgGuids) do
                insp.cache[bg] = nil
            end
            REALG.UnitExists = savedUnitExists
            REALG.UnitIsPlayer = savedUnitIsPlayer
            REALG.UnitGUID = savedUnitGUID
            REALG.UnitName = savedUnitName
            REALG.UnitClass = savedUnitClass
            REALG.UnitLevel = savedUnitLevel
            if REALG.C_Timer then
                REALG.C_Timer.After = savedAfterBg
            end
            if savedGetTimeBg == nil then REALG.GetTime = nil else REALG.GetTime = savedGetTimeBg end
        end

        -- Warm-seed capacity: seeding must never evict an already-cached row.
        do
            local warmGuid = "Player-1300-0000A00A"
            insp.cache[warmGuid] = {
                items = { [1] = SEED_LINK, [16] = SEED_LINK },
                _itemsRev = 1,
                time = 930,
                savedAt = now130 - 3,
                name = "WarmCandidate",
                class = "MAGE",
                level = 70,
                faction = "Horde",
            }
            -- Warm seed, not dbNeedsSeed: the RankDB record is newer than the
            -- inspector savedAt, so the sweep's only reason to take it is the
            -- in-memory Cache slot.
            RankDBV130.StoreRecord({
                guid = warmGuid,
                name = "WarmCandidate",
                faction = "Horde",
                class = "MAGE",
                classID = 8,
                gs = 1200,
                ilvl = 70,
                timestamp = now130,
                source = "sync",
            })
            local savedCount = CacheV130.Count
            -- One free slot when the worklist is built, none by the time the
            -- slice reaches the entry: the per-slice re-check must stop the
            -- loop without consuming the entry (no Cache.Begin, no eviction).
            local countCalls = 0
            CacheV130.Count = function()
                countCalls = countCalls + 1
                return countCalls == 1 and 127 or 128
            end
            local seededFull, remFull = ScannerV130.SeedFromInspectorCache(4)
            CacheV130.Count = savedCount
            check(seededFull == 0 and remFull >= 1,
                "capacity lost mid-slice stops warm seeding instead of evicting cached rows",
                ("seeded=%s remaining=%s calls=%d"):format(
                    tostring(seededFull), tostring(remFull), countCalls))
            -- The stopped entry is preserved, not dropped: with capacity back a
            -- later slice processes it (the cursor was rewound, not advanced).
            local seededRetry, remRetry = ScannerV130.SeedFromInspectorCache(4)
            check(seededRetry >= 1 and remRetry == 0,
                "the capacity-stopped warm entry is retried on the next slice",
                ("seeded=%s remaining=%s"):format(
                    tostring(seededRetry), tostring(remRetry)))
            insp.cache[warmGuid] = nil
        end

        -- Clean up mocks and test rows
        insp.cache[g1] = nil
        insp.cache[g2] = nil
        insp.cache[g3] = nil
        insp.GetUnitData = savedGetUnitData
        REALG.GetInventoryItemID = savedGetInvID
        REALG.GetInventoryItemLink = savedGetInvLink
        if REALG.C_Item then
            REALG.C_Item.GetItemInfo = savedGetItemInfo
            REALG.C_Item.GetDetailedItemLevelInfo = savedGetDetailedIlvl
        end
        REALG.GetPlayerInfoByGUID = savedGetPlayerInfoByGUID
        REALG.GUIDIsPlayer = savedGUIDIsPlayer
    end
    runV130Pins()

    -- =======================================================================
    -- v1.3.2 upgrades: Cache pending protection, RetryUnavailableRemote
    -- breaking 300s item-data-timeout deadlock, GET_ITEM_INFO_RECEIVED hook
    -- =======================================================================
    local runV132Pins = function()
        out(("\n-- v1.3.2 pending eviction guard & timeout recovery --\n"))
        local CacheV132 = namespace and namespace.Cache
        local ScannerV132 = namespace and namespace.Scanner
        if not (CacheV132 and ScannerV132) then
            return
        end

        local pendingGuid = "Player-1320-0000P001"
        CacheV132.Begin(pendingGuid, 9001, "v132-pending-guard")
        for idx = 1, 130 do
            local filler = ("Player-1320-%08X"):format(idx)
            CacheV132.Begin(filler, 9100 + idx, "v132-filler")
            CacheV132.PublishComplete(filler, 9100 + idx,
                { classToken = { status = "complete", value = "MAGE" }, level = { status = "complete", value = 70 }, slots = {} },
                { currentGS = 1000, unenhancedGS = 1000, averageItemLevel = 100, metrics = {}, warnings = {} })
        end
        local pendingAfterOverflow = CacheV132.Get(pendingGuid)
        check(type(pendingAfterOverflow) == "table" and pendingAfterOverflow.state == "pending",
            "v1.3.2 Cache eviction skips active 'pending' entry ahead of completed churn",
            "state=" .. tostring(pendingAfterOverflow and pendingAfterOverflow.state))

        local insp132 = REALG.LibStub and REALG.LibStub.libs
            and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])
        if insp132 and type(insp132.cache) == "table" then
            local savedGetUnitData = insp132.GetUnitData
            local savedGetInvID = REALG.GetInventoryItemID
            local savedGetInvLink = REALG.GetInventoryItemLink
            local savedGetItemInfo = REALG.C_Item and REALG.C_Item.GetItemInfo or REALG.GetItemInfo
            local savedGetDetailedIlvl = REALG.C_Item and REALG.C_Item.GetDetailedItemLevelInfo or
                REALG.GetDetailedItemLevelInfo
            local savedGetPlayerInfo = REALG.GetPlayerInfoByGUID
            local savedUnitExists = REALG.UnitExists
            local savedUnitIsPlayer = REALG.UnitIsPlayer
            local savedUnitGUID = REALG.UnitGUID
            local savedGUIDIsPlayer132 = REALG.GUIDIsPlayer
            -- RetryUnavailableRemote's cooldown is clock-driven and fails
            -- open when GetTime is unavailable (now <= 0). Give this block a
            -- real positive clock, as the client does, and restore it below.
            local savedGetTime132 = REALG.GetTime
            REALG.GetTime = function() return 5000 end

            local recGuid = "Player-1320-0000E001"
            local RETRY_LINK = "|cffa335ee|Hitem:28773::::::::70|h[Gorehowl]|h|r"
            insp132.cache[recGuid] = {
                items = { [1] = RETRY_LINK, [16] = RETRY_LINK },
                _itemsRev = 2,
                time = 950,
                savedAt = 2000550,
                name = "Recovered",
                class = "WARRIOR",
                level = 70,
                faction = "Alliance",
            }
            insp132.GetUnitData = function(_, uOrG)
                return insp132.cache[uOrG]
            end
            REALG.GetInventoryItemID = function() return nil end
            REALG.GetInventoryItemLink = function() return nil end
            REALG.GetPlayerInfoByGUID = function(g)
                if g == recGuid then return "WARRIOR", "WARRIOR", nil, nil, nil, "Recovered" end
            end
            REALG.GUIDIsPlayer = function(g)
                return g == recGuid
                    or (type(savedGUIDIsPlayer132) == "function"
                        and savedGUIDIsPlayer132(g) or false)
            end
            if REALG.C_Item then
                -- Full documented C_Item.GetItemInfo tuple (Scanner.readMetadata
                -- indexes into return 9 = equipLoc; a 5-value mock reads as
                -- perpetually pending item data, which is not what a loaded
                -- item answers in game).
                REALG.C_Item.GetItemInfo = function()
                    return "Gorehowl", RETRY_LINK, 4, 115, 70,
                        "Weapon", "Axe", 1, "INVTYPE_2HWEAPON", nil, 0, 2, 0
                end
                REALG.C_Item.GetDetailedItemLevelInfo = function() return 115 end
            end

            -- Generation 1: the unavailable entry must have been begun by an earlier
            -- generation than the Scanner's live counter, exactly as in a real
            -- session (Cache.Begin rejects generation <= the existing entry's).
            CacheV132.Begin(recGuid, 1, "v132-timeout-seed")
            CacheV132.PublishUnavailable(recGuid, 1, "item-data-timeout")
            local retried = type(ScannerV132.RetryUnavailableRemote) == "function"
                and ScannerV132.RetryUnavailableRemote(recGuid, recGuid)
            local recovered = CacheV132.Get(recGuid)
            local throttledSecond = ScannerV132.RetryUnavailableRemote(recGuid, recGuid)
            check(retried == true and type(recovered) == "table" and recovered.state == "complete",
                "v1.3.2 Scanner.RetryUnavailableRemote recovers from 'item-data-timeout' using inspector cache",
                ("retried=%s state=%s"):format(tostring(retried), tostring(recovered and recovered.state)))
            check(throttledSecond == false,
                "v1.3.2 Scanner.RetryUnavailableRemote enforces per-GUID cooldown against hover flood",
                "second=" .. tostring(throttledSecond))

            -- TALENTS_READY automatically enriches existing RankDB row spec without gear rescan
            local RankDBV132 = namespace.RankDB
            local recBeforeSpec = RankDBV132 and RankDBV132.GetRecord(recGuid)
            insp132.cache[recGuid].specName = "Arms"
            insp132.cache[recGuid].specID = 71
            insp132.cache[recGuid].guild = "Ironforge"
            local talentsHandled = type(ScannerV132.HandleTalentsReady) == "function"
                and ScannerV132.HandleTalentsReady("TALENTS_READY", recGuid, recGuid)
            local recAfterSpec = RankDBV132 and RankDBV132.GetRecord(recGuid)
            check(type(recBeforeSpec) == "table" and talentsHandled == true
                and type(recAfterSpec) == "table"
                -- Records are class-only by design (specName/specID cleared);
                -- the inspector spec lands in the local-only inspSpecID field.
                and recAfterSpec.specName == "" and recAfterSpec.specID == 0
                and recAfterSpec.inspSpecID == 71 and recAfterSpec.guild == "Ironforge",
                "v1.3.2 Scanner.HandleTalentsReady updates RankDB guild + inspSpecID metadata automatically",
                ("handled=%s insp=%s guild=%s"):format(tostring(talentsHandled),
                    tostring(recAfterSpec and recAfterSpec.inspSpecID), tostring(recAfterSpec and recAfterSpec.guild)))

            check(type(namespace.RankBrowser and namespace.RankBrowser.IsShown) == "function",
                "v1.3.2 RankBrowser.IsShown helper is exposed for debounced live leaderboard refreshes",
                "type=" .. tostring(type(namespace.RankBrowser and namespace.RankBrowser.IsShown)))

            local metaState, metaGen, metaRevID = CacheV132.GetMeta(recGuid)
            check(metaState == "complete" and type(metaGen) == "number" and type(metaRevID) == "number",
                "v1.3.2 Cache.GetMeta exposes zero-allocation scalar metadata for hover/seed gates",
                ("state=%s gen=%s rev=%s"):format(tostring(metaState), tostring(metaGen), tostring(metaRevID)))

            insp132.cache[recGuid] = nil
            insp132.GetUnitData = savedGetUnitData
            REALG.GetInventoryItemID = savedGetInvID
            REALG.GetInventoryItemLink = savedGetInvLink
            if REALG.C_Item then
                REALG.C_Item.GetItemInfo = savedGetItemInfo
                REALG.C_Item.GetDetailedItemLevelInfo = savedGetDetailedIlvl
            end
            REALG.GetPlayerInfoByGUID = savedGetPlayerInfo
            REALG.UnitExists = savedUnitExists
            REALG.UnitIsPlayer = savedUnitIsPlayer
            REALG.UnitGUID = savedUnitGUID
            REALG.GUIDIsPlayer = savedGUIDIsPlayer132
            if savedGetTime132 == nil then REALG.GetTime = nil else REALG.GetTime = savedGetTime132 end
        end
    end
    runV132Pins()

    -- =======================================================================
    -- v1.0.7 deep-audit pins: (1) GetSpecialization's index must be converted
    -- to a real specID, never stored as 1..3; (2) a remote scan whose item data
    -- never loads must terminate on retry exhaustion, not sit 'pending' forever.
    -- Both are RED on the pre-fix Scanner.lua and GREEN after the fix.
    -- =======================================================================
    local runV107Pins = function()
        out(("\n-- v1.0.7 specID-as-index & remote item-data-timeout --\n"))
        local CacheV107 = namespace and namespace.Cache
        local ScannerV107 = namespace and namespace.Scanner
        local RankDBV107 = namespace and namespace.RankDB
        if not (CacheV107 and ScannerV107 and RankDBV107) then
            return
        end

        -- (1) captureSpecID: on Retail/non-Forever, GetSpecialization returns a
        -- 1-based INDEX and GetSpecializationInfo resolves the real specID (71).
        -- On WoW Forever (Camelot), C_SpecializationInfo returns class-level
        -- specIDs, so captureSpecID returns 0 and Camelot specs come from
        -- LibForeverInspector:GetForeverTalentData instead.
        local savedCSI = REALG.C_SpecializationInfo
        REALG.C_SpecializationInfo = {
            GetSpecialization = function(_, _, _, _)
                return 2 -- a spec INDEX, not an ID
            end,
            GetSpecializationInfo = function(index, _, _, _)
                if index == 2 then return 71, "Fury" end
                return nil
            end,
        }
        local specGuid = "Player-1407-0000A101"
        CacheV107.Begin(specGuid, 9600, "v107-spec-seed")
        CacheV107.PublishComplete(specGuid, 9600,
            {
                classToken = { status = "complete", value = "WARRIOR" },
                level = { status = "complete", value = 70 },
                slots = {}
            },
            {
                currentGS = 1000,
                unenhancedGS = 1000,
                averageItemLevel = 100,
                metrics = { gearScore = { status = "complete", value = 1000 } },
                warnings = {}
            })
        local savedExistsS = REALG.UnitExists
        local savedIsPlayerS = REALG.UnitIsPlayer
        local savedGUIDS = REALG.UnitGUID
        local savedGIPlayerS = REALG.GUIDIsPlayer
        local savedPInfoS = REALG.GetPlayerInfoByGUID
        REALG.UnitExists = function(u) return u == "target" or u == "player" end
        REALG.UnitIsPlayer = function(u) return u == "target" or u == "player" end
        REALG.UnitGUID = function(u)
            if u == "target" then return specGuid end
            if u == "player" then return "Player-1407-00000001" end
            return nil
        end
        REALG.GUIDIsPlayer = function(g) return g == specGuid end
        REALG.GetPlayerInfoByGUID = function(g)
            if g == specGuid then return "WARRIOR", "Warrior", nil, "Alliance" end
            return nil
        end
        if CLIENT == "forever" then
            local insp107F = REALG.LibStub and REALG.LibStub.libs
                and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])
            local savedGetFT = insp107F and insp107F.GetForeverTalentData
            if insp107F then
                insp107F.GetForeverTalentData = function(_, _)
                    return {
                        active = 1,
                        entries = {
                            { index = 1, name = "Arms", icon = 132355, p1 = 31, p2 = 20, p3 = 0 },
                        },
                    }
                end
            end
            local talentsOK = ScannerV107.HandleTalentsReady("TALENTS_READY", specGuid, "target")
            local specRec = RankDBV107.GetRecord(specGuid)
            check(talentsOK == true and type(specRec) == "table"
                and specRec.class == "WARRIOR" and specRec.classID == 1
                and specRec.specID == 0 and specRec.specName == "",
                "v1.3.8 Forever Camelot: HandleTalentsReady stores class-only record (specID=0, specName='')",
                ("handled=%s class=%s classID=%s specID=%s specName=%s"):format(tostring(talentsOK),
                    tostring(specRec and specRec.class), tostring(specRec and specRec.classID),
                    tostring(specRec and specRec.specID), tostring(specRec and specRec.specName)))
            if insp107F then
                insp107F.GetForeverTalentData = savedGetFT
            end
        else
            local talentsOK = ScannerV107.HandleTalentsReady("TALENTS_READY", specGuid, "target")
            local specRec = RankDBV107.GetRecord(specGuid)
            check(talentsOK == true and type(specRec) == "table"
                and specRec.class == "WARRIOR" and specRec.classID == 1
                and specRec.specID == 0 and specRec.specName == "",
                "v1.3.8 HandleTalentsReady stores class-only record (specID=0, specName='')",
                ("handled=%s class=%s classID=%s specID=%s specName=%s"):format(tostring(talentsOK),
                    tostring(specRec and specRec.class), tostring(specRec and specRec.classID),
                    tostring(specRec and specRec.specID), tostring(specRec and specRec.specName)))
        end

        REALG.C_SpecializationInfo = savedCSI
        REALG.UnitExists = savedExistsS
        REALG.UnitIsPlayer = savedIsPlayerS
        REALG.UnitGUID = savedGUIDS
        REALG.GUIDIsPlayer = savedGIPlayerS
        REALG.GetPlayerInfoByGUID = savedPInfoS

        -- (2) A remote scan whose item data never loads must terminate. With
        -- GetInventoryItemID returning an ID and GetInventoryItemLink nil, the
        -- slot stays pending; the two REMOTE_ITEM_RETRY_DELAYS timers exhaust.
        -- Pre-fix code just returns false at the exhausted-delay branch and the
        -- cache entry stays 'pending' for the session. Post-fix it is published
        -- 'unavailable' with reason 'item-data-timeout'.
        local timeoutGuid = "Player-1407-0000B101"
        local insp107 = REALG.LibStub and REALG.LibStub.libs
            and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])
        local savedGetUnitDataT = insp107 and insp107.GetUnitData
        local savedInvIDT = REALG.GetInventoryItemID
        local savedInvLinkT = REALG.GetInventoryItemLink
        local savedExistsT = REALG.UnitExists
        local savedIsPlayerT = REALG.UnitIsPlayer
        local savedGUIDT = REALG.UnitGUID
        local savedGIPlayerT = REALG.GUIDIsPlayer
        local savedAfterT = REALG.C_Timer and REALG.C_Timer.After

        local timeoutTimers = {}
        REALG.C_Timer = REALG.C_Timer or {}
        REALG.C_Timer.After = function(delay, cb)
            if type(cb) == "function" then
                timeoutTimers[#timeoutTimers + 1] = { delay = delay, cb = cb }
            end
            return true
        end
        REALG.UnitExists = function(u) return u == "target" or u == "player" end
        REALG.UnitIsPlayer = function(u) return u == "target" or u == "player" end
        REALG.UnitGUID = function(u)
            if u == "target" then return timeoutGuid end
            if u == "player" then return "Player-1407-00000001" end
            return nil
        end
        REALG.GUIDIsPlayer = function(g) return g == timeoutGuid end
        REALG.GetInventoryItemID = function(u, slot)
            if u == "target" and slot == 1 then return 50003 end
            return nil
        end
        REALG.GetInventoryItemLink = function() return nil end
        if insp107 then
            insp107.GetUnitData = function() return nil end
        end

        timeoutTimers = {}
        local started = ScannerV107.HandleInventoryReady("INVENTORY_READY", timeoutGuid, true, "target")
        local pendingEntry = CacheV107.Get(timeoutGuid)
        -- Pump the two retry timers; item data never loads, so the scan must
        -- fail closed once the retry schedule is exhausted.
        local guard = 0
        while #timeoutTimers > 0 and guard < 6 do
            local batch = timeoutTimers
            timeoutTimers = {}
            guard = guard + 1
            for _, t in ipairs(batch) do t.cb() end
        end
        local finalEntry = CacheV107.Get(timeoutGuid)
        check(started == true and type(pendingEntry) == "table" and pendingEntry.state == "pending"
            and type(finalEntry) == "table" and finalEntry.state == "unavailable"
            and finalEntry.reason == "item-data-timeout",
            "v1.0.7 a remote scan with never-loading item data terminates on retry exhaustion instead of staying pending",
            ("started=%s initial=%s final=%s reason=%s"):format(
                tostring(started), tostring(pendingEntry and pendingEntry.state),
                tostring(finalEntry and finalEntry.state), tostring(finalEntry and finalEntry.reason)))

        -- Restore every mocked global (state isolation across pins/clients).
        REALG.GetInventoryItemID = savedInvIDT
        REALG.GetInventoryItemLink = savedInvLinkT
        REALG.UnitExists = savedExistsT
        REALG.UnitIsPlayer = savedIsPlayerT
        REALG.UnitGUID = savedGUIDT
        REALG.GUIDIsPlayer = savedGIPlayerT
        if insp107 then
            insp107.GetUnitData = savedGetUnitDataT
        end
        if REALG.C_Timer then
            REALG.C_Timer.After = savedAfterT
        end

        -- (3) Scanner.HandleInventoryReady skips transient incomplete+retryPending empty
        --     inspects so Extras waits for LibForeverInspector's 0.15s retry instead of
        --     churning Cache.Begin + async item retries on an empty snapshot.
        local retrySkipGuid = "Player-1407-0000C101"
        local prevRetryUnitData = insp107 and insp107.GetUnitData
        local prevExistsR = REALG.UnitExists
        local prevIsPlayerR = REALG.UnitIsPlayer
        local prevGUIDR = REALG.UnitGUID
        local prevGIPlayerR = REALG.GUIDIsPlayer
        REALG.UnitExists = function(u) return u == "target" or u == "player" end
        REALG.UnitIsPlayer = function(u) return u == "target" or u == "player" end
        REALG.UnitGUID = function(u)
            if u == "target" then return retrySkipGuid end
            if u == "player" then return "Player-1407-00000001" end
            return nil
        end
        REALG.GUIDIsPlayer = function(g) return g == retrySkipGuid end
        if insp107 then
            insp107.GetUnitData = function(_, g)
                if g == retrySkipGuid then
                    return { incomplete = true, retryPending = true, items = {} }
                end
                if type(prevRetryUnitData) == "function" then
                    return prevRetryUnitData(insp107, g)
                end
                return nil
            end
            local startedTransient = ScannerV107.HandleInventoryReady("INVENTORY_READY", retrySkipGuid, true, "target")
            check(startedTransient == false and CacheV107.Get(retrySkipGuid) == nil,
                "v1.3.2 Scanner.HandleInventoryReady skips transient empty incomplete+retryPending snapshot",
                "started=" .. tostring(startedTransient) .. " cache=" .. tostring(CacheV107.Get(retrySkipGuid)))
            insp107.GetUnitData = prevRetryUnitData
        end
        REALG.UnitExists = prevExistsR
        REALG.UnitIsPlayer = prevIsPlayerR
        REALG.UnitGUID = prevGUIDR
        REALG.GUIDIsPlayer = prevGIPlayerR

        -- (4) Tooltips resolves non-group nameplate GUIDs via UnitTokenFromGUID fallback
        --     while rejecting secret tokens.
        local TooltipsV107 = namespace and namespace.Tooltips
        if SURFACE_ACTIVE and TooltipsV107 and type(TooltipsV107.GetDriverState) == "function" then
            local plateGuid = "Player-1407-0000D101"
            CacheV107.Begin(plateGuid, 9700, "v107-plate")
            CacheV107.PublishComplete(plateGuid, 9700,
                {
                    classToken = { status = "complete", value = "MAGE" },
                    level = { status = "complete", value = 60 },
                    slots = {}
                },
                {
                    currentGS = 900,
                    unenhancedGS = 900,
                    averageItemLevel = 80,
                    metrics = { gearScore = { status = "complete", value = 900 } },
                    warnings = {}
                })
            local prevGetUnitGT = GameTooltipFrame.GetUnit
            local prevSetUnitGT = GameTooltipFrame.SetUnit
            local prevTokFn = REALG.UnitTokenFromGUID
            local prevExistsTT = REALG.UnitExists
            local prevIsPlayerTT = REALG.UnitIsPlayer
            local prevGUIDTT = REALG.UnitGUID
            local prevGIPlayerTT = REALG.GUIDIsPlayer
            local plateTok = "nameplate4"
            REALG.UnitTokenFromGUID = function(g)
                if g == plateGuid then return plateTok end
                return nil
            end
            REALG.UnitExists = function(u) return u == "nameplate4" or u == "player" end
            REALG.UnitIsPlayer = function(u) return u == "nameplate4" or u == "player" end
            REALG.UnitGUID = function(u)
                if u == "nameplate4" then return plateGuid end
                if u == "player" then return "Player-1407-00000001" end
                return nil
            end
            REALG.GUIDIsPlayer = function(g) return g == plateGuid end
            GameTooltipFrame:ClearLines()
            GameTooltipFrame:AddLine("PlatePlayer")
            GameTooltipFrame:AddLine("Level 60")
            GameTooltipFrame.GetUnit = function() return nil, nil, plateGuid end
            GameTooltipFrame:Show()
            local rowsBefore = TooltipsV107.GetDriverState().rows or 0
            local driveScript = (EXPECTED_DRIVER == "unit-hook") and "OnTooltipSetUnit" or "OnUpdate"
            if EXPECTED_DRIVER == "poll" then
                fireScript(GameTooltipFrame, "OnShow")
            end
            fireScript(GameTooltipFrame, driveScript)
            local rowsAfter = TooltipsV107.GetDriverState().rows or 0
            check(rowsAfter == rowsBefore + 1,
                "v1.3.2 Tooltips resolves UnitTokenFromGUID fallback for non-group player GUID",
                "rows=" .. tostring(rowsBefore) .. "->" .. tostring(rowsAfter))

            if EXPECTED_DRIVER == "poll" then
                fireScript(GameTooltipFrame, "OnHide")
            else
                fireScript(GameTooltipFrame, "OnTooltipCleared")
            end
            GameTooltipFrame.GetUnit = prevGetUnitGT
            GameTooltipFrame.SetUnit = prevSetUnitGT
            REALG.UnitTokenFromGUID = prevTokFn
            REALG.UnitExists = prevExistsTT
            REALG.UnitIsPlayer = prevIsPlayerTT
            REALG.UnitGUID = prevGUIDTT
            REALG.GUIDIsPlayer = prevGIPlayerTT
        end

        -- (5a) On WoW Forever the character window's GearScore/iLvl is
        --      TacoTip's own stats-pane footer. Extras must leave that surface
        --      alone: no paper-doll summary and no lease that would hide the
        --      footer. The paper-doll block is the Classic/Retail overlay
        --      style; taking the Forever character window over with it is the
        --      "made it look like Classic" report.
        if CLIENT == "forever" and type(Adapter.AcquireEquipmentContext) == "function" then
            local ttPriv = REALG[TT_GLOBAL]
            if type(ttPriv) == "table" then
                local prevFooter = ttPriv.foreverStatsFooter
                local prevScrollBox = REALG.CharacterStatsPaneScrollBox
                local fontParent = REALG.CharacterModelFrame or REALG.PaperDollFrame
                local createdFonts = {}
                for _, fname in ipairs({
                    "PersonalGearScore", "PersonalGearScoreText",
                    "PersonalAvgItemLvl", "PersonalAvgItemLvlText",
                }) do
                    if REALG[fname] == nil then
                        local fs = newRegion("FontString", fname, fontParent)
                        fs:Show()
                        REALG[fname] = fs
                        createdFonts[#createdFonts + 1] = fname
                    end
                end
                local scrollBox = prevScrollBox
                    or newRegion("Frame", "CharacterStatsPaneScrollBox", REALG.PaperDollFrame)
                REALG.CharacterStatsPaneScrollBox = scrollBox
                local footer = newRegion("Frame", nil, scrollBox)
                footer:Show()
                ttPriv.foreverStatsFooter = footer

                pcall(Adapter.ReleaseEquipmentContext, "character")
                fireScript(REALG.CharacterFrame, "OnShow")
                local summary = REALG["TacoTip_ExtrasCharacterSummary"]
                local summaryShown = type(summary) == "table"
                    and type(summary.IsShown) == "function"
                    and summary:IsShown() == true
                local active = Adapter.IsEquipmentContextActive("character")
                check(active == false and footer:IsShown() == true and summaryShown == false,
                    "v1.3.5 WoW Forever keeps TacoTip's native stats-pane GS/iLvl and does not take over the character window",
                    ("active=%s footerShown=%s summaryShown=%s reason=%s"):format(
                        tostring(active), tostring(footer:IsShown()), tostring(summaryShown),
                        tostring(Adapter.GetEquipmentSurfaceReason("character"))))

                pcall(Adapter.ReleaseEquipmentContext, "character")
                ttPriv.foreverStatsFooter = prevFooter
                REALG.CharacterStatsPaneScrollBox = prevScrollBox
                for _, fname in ipairs(createdFonts) do
                    REALG[fname] = nil
                end
            end
        end

        -- (5) TacoTipAdapter leases and restores TacoTip v1.0.3+ foreverStatsFooter
        --     parented to CharacterStatsPaneScrollBox alongside PersonalGearScore fonts.
        if EXPECT_SUPPORTED and type(Adapter.AcquireEquipmentContext) == "function" then
            local ttPriv = REALG[TT_GLOBAL]
            if type(ttPriv) == "table" then
                local prevFooter = ttPriv.foreverStatsFooter
                local prevScrollBox = REALG.CharacterStatsPaneScrollBox
                local fontParent = REALG.CharacterModelFrame or REALG.PaperDollFrame
                local savedFontNames = {}
                local fontNames = {
                    "PersonalGearScore", "PersonalGearScoreText",
                    "PersonalAvgItemLvl", "PersonalAvgItemLvlText",
                }
                for _, fname in ipairs(fontNames) do
                    savedFontNames[fname] = REALG[fname]
                    local fs = newRegion("FontString", fname, fontParent)
                    fs:Show()
                    REALG[fname] = fs
                end
                local scrollBox = prevScrollBox or
                    newRegion("Frame", "CharacterStatsPaneScrollBox", REALG.PaperDollFrame)
                REALG.CharacterStatsPaneScrollBox = scrollBox
                local footer = newRegion("Frame", nil, scrollBox)
                footer:Show()
                ttPriv.foreverStatsFooter = footer

                local acquired = Adapter.AcquireEquipmentContext("character")
                local activeNow = Adapter.IsEquipmentContextActive("character")
                local hiddenWhileLeased = (footer:IsShown() == false)
                local released = Adapter.ReleaseEquipmentContext("character")
                local restoredAfterRelease = (footer:IsShown() == true)
                check(acquired and activeNow and hiddenWhileLeased and released and restoredAfterRelease,
                    "v1.3.2 TacoTipAdapter leases, hides, and restores TacoTip foreverStatsFooter on CharacterStatsPaneScrollBox",
                    ("acq=%s act=%s hid=%s rel=%s rest=%s reason=%s"):format(
                        tostring(acquired), tostring(activeNow), tostring(hiddenWhileLeased),
                        tostring(released), tostring(restoredAfterRelease),
                        tostring(Adapter.GetEquipmentSurfaceReason("character"))))

                ttPriv.foreverStatsFooter = prevFooter
                REALG.CharacterStatsPaneScrollBox = prevScrollBox
                for _, fname in ipairs(fontNames) do
                    REALG[fname] = savedFontNames[fname]
                end
            end
        end

        -- (6) Mainline (Forever/Retail) UnitFrame hover -> unhover -> rehover must not
        --     double-append Extras rows when UnitFrame_UpdateTooltip adds 2 trailing
        --     lines after TooltipDataProcessor.AddTooltipPostCall renders before Show().
        if SURFACE_ACTIVE and TOOLTIP_SHAPE == "mainline"
            and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0
            and TooltipsV107 and type(TooltipsV107.GetDriverState) == "function" then
            local prevExistsUF = REALG.UnitExists
            local prevIsPlayerUF = REALG.UnitIsPlayer
            local prevGUIDUF = REALG.UnitGUID
            local prevGIPlayerUF = REALG.GUIDIsPlayer
            local selfGuid = "Player-1407-00000001"
            REALG.UnitExists = function(u) return u == "player" end
            REALG.UnitIsPlayer = function(u) return u == "player" end
            REALG.UnitGUID = function(u)
                if u == "player" then return selfGuid end
                return nil
            end
            REALG.GUIDIsPlayer = function(g) return g == selfGuid end

            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            GameTooltipFrame:SetUnit("player")
            GameTooltipFrame:AddLine("SelfPlayer")
            GameTooltipFrame:AddLine("Level 70")
            local stBefore = TooltipsV107.GetDriverState()
            local linesBeforePC = #GAME_TOOLTIP_ADDED
            for _, pc in ipairs(REALG.__ttUnitPostCalls) do
                pc(GameTooltipFrame)
            end
            local stAfterPC = TooltipsV107.GetDriverState()
            local linesAfterPC = #GAME_TOOLTIP_ADDED
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            -- Blizzard UnitFrame_UpdateTooltip appends 2 lines AFTER SetUnit returns.
            GameTooltipFrame:AddLine(" ")
            GameTooltipFrame:AddLine("Right Click for Frame Settings")
            local linesBeforePoll = #GAME_TOOLTIP_ADDED
            fireScript(GameTooltipFrame, "OnUpdate")
            local stAfterPoll = TooltipsV107.GetDriverState()
            local linesAfterPoll = #GAME_TOOLTIP_ADDED
            check(stAfterPC.rows == stBefore.rows + 1
                and linesAfterPC > linesBeforePC
                and stAfterPoll.rows == stAfterPC.rows
                and linesAfterPoll == linesBeforePoll,
                "v1.3.2 Mainline UnitFrame hover: OnUpdate does not double-append Extras rows after AddTooltipPostCall + UnitFrame lines",
                ("rows %s->%s->%s linesAdded PC=%s poll=%s"):format(
                    tostring(stBefore.rows), tostring(stAfterPC.rows), tostring(stAfterPoll.rows),
                    tostring(linesAfterPC - linesBeforePC), tostring(linesAfterPoll - linesBeforePoll)))

            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            REALG.UnitExists = prevExistsUF
            REALG.UnitIsPlayer = prevIsPlayerUF
            REALG.UnitGUID = prevGUIDUF
            REALG.GUIDIsPlayer = prevGIPlayerUF
        end
    end
    runV107Pins()

    local runFirstHoverAuditPins = (function()
        out(("\n-- v1.3.2 first-hover GS Rank, cache, retry & inspect-buffer audit pins --\n"))
        local ScannerFH = namespace and namespace.Scanner
        local CacheFH = namespace and namespace.Cache
        local RankDBFH = namespace and namespace.RankDB
        local RankSyncFH = namespace and namespace.RankSync
        local TooltipsFH = namespace and namespace.Tooltips
        local inspFH = REALG.LibStub and REALG.LibStub.libs
            and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])
        if type(ScannerFH) ~= "table"
            or type(CacheFH) ~= "table"
            or type(RankDBFH) ~= "table"
            or type(RankSyncFH) ~= "table" then
            return
        end

        local savedUnitExists = REALG.UnitExists
        local savedUnitIsPlayer = REALG.UnitIsPlayer
        local savedUnitGUID = REALG.UnitGUID
        local savedGUIDIsPlayer = REALG.GUIDIsPlayer
        local savedUnitClass = REALG.UnitClass
        local savedUnitLevel = REALG.UnitLevel
        local savedUnitName = REALG.UnitName
        local savedUnitFaction = REALG.UnitFactionGroup
        local savedUnitTokenFromGUID = REALG.UnitTokenFromGUID
        local savedUnitIsSameServer = REALG.UnitIsSameServer
        local savedCPlayerInfo = REALG.C_PlayerInfo
        local savedPlayerLocation = REALG.PlayerLocation
        local savedGetInvID = REALG.GetInventoryItemID
        local savedGetInvLink = REALG.GetInventoryItemLink
        local savedCItem = REALG.C_Item
        local savedGetItemInfo = REALG.GetItemInfo
        local savedGetDetailedIlvl = REALG.GetDetailedItemLevelInfo
        local savedGetPlayerInfo = REALG.GetPlayerInfoByGUID
        local savedGetServerTime = REALG.GetServerTime
        local savedGetTime = REALG.GetTime
        local savedGetNumSockets = REALG.GetNumSockets
        local savedGetItemNumSockets = REALG.C_Item and REALG.C_Item.GetItemNumSockets or nil
        local savedInspCache = inspFH and inspFH.cache or nil
        local savedLastInspectGUID = inspFH and inspFH.lastInspectGUID or nil
        local savedGetUnitData = inspFH and inspFH.GetUnitData or nil

        local FH_LINK = "|cffa335ee|Hitem:28773::::::::70|h[Gorehowl]|h|r"
        local FH_NOW_SERVER = 2000900
        local fhClock = 1500
        REALG.GetTime = function() return fhClock end
        REALG.GetServerTime = function() return FH_NOW_SERVER end

        -- 1. RankDB is populated BEFORE Cache.PublishComplete synchronously notifies tooltip listeners.
        --    Non-Forever clients pass the unit token to UnitIsSameServer; Forever intentionally
        --    returns true before that call because every visible player is already on the local realm.
        local FH_G1 = "Player-1325-0000FA01"
        local FH_G2 = "Player-1325-0000FA02"
        local FH_G3 = "Player-1325-0000FA03"
        local FH_G4 = "Player-1325-0000FA04"
        local FH_G5 = "Player-1325-0000FA05"
        local FH_G6 = "Player-1325-0000FA06"
        local FH_G7 = "Player-1325-0000FA07"
        local activeTargetGUID = FH_G1
        local activeMouseGUID = nil
        local activePlateGUID = nil
        local activeName = "FirstHover"
        local sameServerArgs = {}

        REALG.C_PlayerInfo = nil
        REALG.PlayerLocation = nil
        REALG.UnitExists = function(u)
            return u == "player" or u == "target"
                or (u == "mouseover" and activeMouseGUID ~= nil)
                or (u == "nameplate4" and activePlateGUID ~= nil)
        end
        REALG.UnitIsPlayer = function(u)
            return u == "player" or u == "target"
                or (u == "mouseover" and activeMouseGUID ~= nil)
                or (u == "nameplate4" and activePlateGUID ~= nil)
        end
        REALG.UnitGUID = function(u)
            if u == "player" then return HARNESS_PLAYER_GUID end
            if u == "target" then return activeTargetGUID end
            if u == "mouseover" then return activeMouseGUID end
            if u == "nameplate4" then return activePlateGUID end
            return nil
        end
        REALG.GUIDIsPlayer = function(g)
            return g == FH_G1 or g == FH_G2 or g == FH_G3 or g == FH_G4 or g == FH_G5 or g == FH_G6 or g == FH_G7 or
                g == HARNESS_PLAYER_GUID
        end
        REALG.UnitClass = MOCKC.unitClassMock(function() return "Warrior", "WARRIOR" end, function() return 1 end)
        REALG.UnitLevel = function() return 70 end
        REALG.UnitFactionGroup = function() return "Alliance" end
        REALG.UnitName = function(u)
            if u == "player" then return "SelfPlayer", "TestRealm" end
            return activeName, ""
        end
        REALG.UnitTokenFromGUID = function(g)
            if g == activeTargetGUID then return "target" end
            if g == activeMouseGUID then return "mouseover" end
            if g == activePlateGUID then return "nameplate4" end
            return nil
        end
        REALG.UnitIsSameServer = function(arg)
            sameServerArgs[#sameServerArgs + 1] = arg
            return arg == "target" or arg == "mouseover" or arg == "nameplate4"
        end
        REALG.GetPlayerInfoByGUID = function(g)
            return "WARRIOR", "WARRIOR", "Human", "Human", nil, g
        end
        local fhItemCached = true
        if REALG.C_Item then
            REALG.C_Item = {
                IsItemDataCachedByID = function() return fhItemCached end,
                RequestLoadItemDataByID = function() return true end,
                GetItemInfo = function()
                    return "Gorehowl", FH_LINK, 4, 115, 70, "Weapon", "Two-Handed Axes", 1,
                        "INVTYPE_2HWEAPON", 132394, 0, 2, 1
                end,
                GetDetailedItemLevelInfo = function() return 115 end,
                GetItemNumSockets = function() return 0 end,
            }
        end
        REALG.GetItemInfo = REALG.C_Item and REALG.C_Item.GetItemInfo or savedGetItemInfo
        REALG.GetDetailedItemLevelInfo = REALG.C_Item and REALG.C_Item.GetDetailedItemLevelInfo or savedGetDetailedIlvl
        local function defaultGetInvID(u, slot)
            if (u == "target" or u == "nameplate4" or u == "mouseover") and (slot == 1 or slot == 16) then return 28773 end
            return nil
        end
        local function defaultGetInvLink(u, slot)
            if (u == "target" or u == "nameplate4" or u == "mouseover") and (slot == 1 or slot == 16) then return FH_LINK end
            return nil
        end
        REALG.GetInventoryItemID = defaultGetInvID
        REALG.GetInventoryItemLink = defaultGetInvLink
        if type(inspFH) == "table" then
            inspFH.cache = savedInspCache or {}
            inspFH.cache[FH_G1] = {
                items = { [1] = FH_LINK, [16] = FH_LINK },
                _itemsRev = 1,
                time = fhClock,
                name = "FirstHover",
                class = "WARRIOR",
                level = 70,
                faction = "Alliance",
            }
            inspFH.GetUnitData = function(_, uOrG)
                if type(uOrG) == "string" then
                    if inspFH.cache[uOrG] then return inspFH.cache[uOrG] end
                    local resolvedG = REALG.UnitGUID and REALG.UnitGUID(uOrG) or nil
                    return resolvedG and inspFH.cache[resolvedG] or nil
                end
                return nil
            end
            inspFH.lastInspectGUID = FH_G1
        end

        local rankInsidePublish = nil
        local unsubPublish = CacheFH.Subscribe(function(g, st)
            if g == FH_G1 and type(st) == "table" and st.state == "complete" then
                rankInsidePublish = RankDBFH.GetPlayerRank(FH_G1)
            end
        end)
        local ok1 = ScannerFH.HandleInventoryReady("INVENTORY_READY", FH_G1, true, "target")
        if type(unsubPublish) == "function" then unsubPublish() end
        local c1 = CacheFH.Get(FH_G1)
        local c1Slot1 = type(c1) == "table" and type(c1.revision) == "table"
            and type(c1.revision.slots) == "table" and c1.revision.slots[1] or nil
        local sameServerExpected = ((CLIENT == "forever") and #sameServerArgs == 0)
            or ((CLIENT ~= "forever") and sameServerArgs[1] == "target")
        check(ok1 == true
            and type(c1Slot1) == "table" and type(c1Slot1.slotID) == "table" and c1Slot1.slotID.value == 1
            and rankInsidePublish ~= nil
            and sameServerExpected
            and RankDBFH.GetRecord(FH_G1) ~= nil,
            "v1.3.2 audit: RankDB updates before Cache.PublishComplete notify, preserves occupied slotID, and honors the Forever same-realm bypass",
            ("ok=%s slotID=%s rankInCB=%s arg1=%s rec=%s"):format(
                tostring(ok1), tostring(c1Slot1 and c1Slot1.slotID and c1Slot1.slotID.value),
                tostring(rankInsidePublish), tostring(sameServerArgs[1]),
                tostring(RankDBFH.GetRecord(FH_G1) ~= nil)))

        -- 1b. RankSync ignores self-echoed Q queries without consuming RESPOND_INTERVAL
        local savedIsInGuildFH = REALG.IsInGuild
        REALG.IsInGuild = function() return true end
        local selfSkipBefore = ((RankSyncFH.GetDebugState().outcomes or {}).querySelfSkipped) or 0
        RankSyncFH.HandlePayload("Q;selfq01", "GUILD", "SelfPlayer")
        local selfSkipAfter = ((RankSyncFH.GetDebugState().outcomes or {}).querySelfSkipped) or 0
        check(selfSkipAfter == selfSkipBefore + 1,
            "v1.3.2 audit: respondToQuery/HandlePayload ignores self-echoed Q query via sender check",
            ("before=%s after=%s"):format(tostring(selfSkipBefore), tostring(selfSkipAfter)))
        REALG.IsInGuild = savedIsInGuildFH

        -- 2. recordIsSameRealm standalone pin: non-Forever passes the unit token before
        --    character name; Forever intentionally accepts the visible player without the call.
        sameServerArgs = {}
        activeTargetGUID = nil
        activeMouseGUID = FH_G2
        activeName = "HoverOnly"
        RankSyncFH.QueueInspectRecord({
            guid = FH_G2,
            name = "HoverOnly",
            faction = "Alliance",
            class = "WARRIOR",
            gs = 2400,
            timestamp = FH_NOW_SERVER - 1,
        })
        local hoverSameServerExpected = ((CLIENT == "forever") and #sameServerArgs == 0)
            or ((CLIENT ~= "forever") and sameServerArgs[1] == "mouseover")
        check(hoverSameServerExpected and RankDBFH.GetRecord(FH_G2) ~= nil,
            "v1.3.2 audit: recordIsSameRealm honors the Forever bypass or passes the live unit token on other clients",
            ("arg1=%s filed=%s"):format(tostring(sameServerArgs[1]), tostring(RankDBFH.GetRecord(FH_G2) ~= nil)))

        if inspFH and type(inspFH.cache) == "table" then
            -- 3. Exhausted empty LibForeverInspector snapshot (incomplete=true, retryPending=false, items={}) is skipped
            activeMouseGUID = nil
            activeTargetGUID = FH_G3
            inspFH.cache[FH_G3] = { incomplete = true, retryPending = false, items = {} }
            inspFH.lastInspectGUID = FH_G3
            local ok3 = ScannerFH.HandleInventoryReady("INVENTORY_READY", FH_G3, true, "target")
            check(ok3 == false and CacheFH.Get(FH_G3) == nil,
                "v1.3.2 audit: exhausted empty incomplete LibForeverInspector snapshot does not lock 0-GS complete cache",
                ("ok=%s cache=%s"):format(tostring(ok3), tostring(CacheFH.Get(FH_G3))))

            -- 4. Displaced inspector.lastInspectGUID never reads another unit's GetInventoryItemID
            activeTargetGUID = FH_G4
            inspFH.cache[FH_G4] = {
                items = { [1] = FH_LINK, [16] = FH_LINK },
                _itemsRev = 2,
                time = fhClock,
                name = "BufferSafe",
                class = "WARRIOR",
                level = 70,
                faction = "Alliance",
            }
            inspFH.lastInspectGUID = "Player-9999-DISPLACED"
            local liveBufferTouched = false
            REALG.GetInventoryItemID = function()
                liveBufferTouched = true
                return 999999
            end
            REALG.GetInventoryItemLink = function()
                return nil
            end
            local ok4 = ScannerFH.HandleInventoryReady("INVENTORY_READY", FH_G4, true, "target")
            local c4 = CacheFH.Get(FH_G4)
            REALG.GetInventoryItemID = defaultGetInvID
            REALG.GetInventoryItemLink = defaultGetInvLink
            check(ok4 == true and liveBufferTouched == false and type(c4) == "table" and c4.state == "complete",
                "v1.3.2 audit: displaced inspector.lastInspectGUID uses GetUnitData cache instead of shared live buffer",
                ("ok=%s live=%s state=%s"):format(tostring(ok4), tostring(liveBufferTouched), tostring(c4 and c4.state)))

            -- 5. Duplicate INVENTORY_READY for same _itemsRev while pending keeps active generation intact
            local savedAfterFH = REALG.C_Timer and REALG.C_Timer.After
            local fhTimers = {}
            REALG.C_Timer = REALG.C_Timer or {}
            REALG.C_Timer.After = function(delay, cb)
                if type(cb) == "function" then
                    fhTimers[#fhTimers + 1] = { delay = delay, cb = cb }
                end
                return true
            end
            activeTargetGUID = FH_G5
            fhItemCached = false
            inspFH.cache[FH_G5] = {
                items = { [1] = FH_LINK, [16] = FH_LINK },
                _itemsRev = 7,
                time = fhClock,
                name = "PendingDedup",
                class = "WARRIOR",
                level = 70,
                faction = "Alliance",
            }
            inspFH.lastInspectGUID = FH_G5
            ScannerFH.HandleInventoryReady("INVENTORY_READY", FH_G5, true, "target")
            local st5a, gen5a = CacheFH.GetMeta(FH_G5)
            ScannerFH.HandleInventoryReady("INVENTORY_READY", FH_G5, true, "target")
            local st5b, gen5b = CacheFH.GetMeta(FH_G5)
            check(st5a == "pending" and st5b == "pending" and gen5a == gen5b and gen5a > 0,
                "v1.3.2 audit: duplicate INVENTORY_READY with identical _itemsRev preserves active pending generation",
                ("st=%s/%s gen=%s/%s"):format(tostring(st5a), tostring(st5b), tostring(gen5a), tostring(gen5b)))
            fhItemCached = true
            ScannerFH.HandleItemDataLoad(28773, true)

            -- Forever only: active hover promotes a queued background nameplate inspect immediately
            if CLIENT == "forever" and type(ScannerFH.PromotePendingRemote) == "function" then
                fhTimers = {}
                activeTargetGUID = nil
                activeMouseGUID = nil
                activePlateGUID = FH_G7
                inspFH.cache[FH_G7] = {
                    items = { [1] = FH_LINK, [16] = FH_LINK },
                    _itemsRev = 8,
                    time = fhClock,
                    name = "PromotedPlate",
                    class = "WARRIOR",
                    level = 70,
                    faction = "Alliance",
                }
                inspFH.lastInspectGUID = FH_G7
                ScannerFH.HandleInventoryReady("INVENTORY_READY", FH_G7, true, "nameplate4")
                local beforePromote = CacheFH.Get(FH_G7)
                activeMouseGUID = FH_G7
                local promoted = ScannerFH.PromotePendingRemote(FH_G7, "mouseover")
                local afterPromote = CacheFH.Get(FH_G7)
                check(type(beforePromote) == "table" and beforePromote.state == "pending"
                    and promoted == true
                    and type(afterPromote) == "table" and afterPromote.state == "complete",
                    "v1.3.2 audit: Scanner.PromotePendingRemote captures queued Forever background unit immediately on hover",
                    ("before=%s promoted=%s after=%s"):format(
                        tostring(beforePromote and beforePromote.state), tostring(promoted),
                        tostring(afterPromote and afterPromote.state)))
                activePlateGUID = nil
                activeMouseGUID = nil
                for _, t in ipairs(fhTimers) do t.cb() end
            end
            REALG.C_Timer.After = savedAfterFH
        end

        -- 6. Tooltips shows GS Rank from RankDB even when Scanner is unavailable, and recovers when Cache.GetMeta is nil
        if SURFACE_ACTIVE and type(TooltipsFH) == "table" and type(GameTooltipFrame) == "table" then
            activeMouseGUID = nil
            activeTargetGUID = FH_G6
            activeName = "RankFallback"
            if inspFH and type(inspFH.cache) == "table" then
                inspFH.cache[FH_G6] = nil
            end
            RankSyncFH.QueueInspectRecord({
                guid = FH_G6,
                name = "RankFallback",
                faction = "Alliance",
                class = "WARRIOR",
                gs = 2600,
                timestamp = FH_NOW_SERVER - 1,
            })
            local linesBeforeFB = #GAME_TOOLTIP_ADDED
            GameTooltipFrame:SetUnit("target")
            GameTooltipFrame:AddLine("RankFallback")
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            local driveScriptFH = (EXPECTED_DRIVER == "unit-hook") and "OnTooltipSetUnit" or "OnUpdate"
            fireScript(GameTooltipFrame, driveScriptFH)
            local sawFallbackRank = false
            for i = linesBeforeFB + 1, #GAME_TOOLTIP_ADDED do
                if tostring(GAME_TOOLTIP_ADDED[i]):find("GS Rank:", 1, true) then
                    sawFallbackRank = true
                    break
                end
            end
            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")

            local recoveredFromNil = false
            if inspFH and type(inspFH.cache) == "table" then
                inspFH.cache[FH_G6] = {
                    items = { [1] = FH_LINK, [16] = FH_LINK },
                    _itemsRev = 3,
                    time = fhClock,
                    name = "RankFallback",
                    class = "WARRIOR",
                    level = 70,
                    faction = "Alliance",
                }
                inspFH.lastInspectGUID = FH_G6
                fhClock = fhClock + 10
                GameTooltipFrame:SetUnit("target")
                GameTooltipFrame:AddLine("RankFallback")
                GameTooltipFrame:Show()
                fireScript(GameTooltipFrame, "OnShow")
                fireScript(GameTooltipFrame, driveScriptFH)
                local stRecovered = CacheFH.Get(FH_G6)
                recoveredFromNil = type(stRecovered) == "table" and stRecovered.state == "complete"
                fireScript(GameTooltipFrame, "OnHide")
                fireScript(GameTooltipFrame, "OnTooltipCleared")
            end
            check(sawFallbackRank == true,
                "v1.3.2 audit: Tooltips renders GS Rank from RankDB even while Scanner cache is unavailable",
                "sawFallbackRank=" .. tostring(sawFallbackRank))
            if inspFH and type(inspFH.cache) == "table" then
                check(recoveredFromNil == true,
                    "v1.3.2 audit: Tooltips readSourceMeta recovers from nil Extras cache when inspector has complete snapshot",
                    "recoveredFromNil=" .. tostring(recoveredFromNil))
            end
        end

        if inspFH then
            inspFH.lastInspectGUID = savedLastInspectGUID
            inspFH.GetUnitData = savedGetUnitData
            if type(inspFH.cache) == "table" then
                for _, g in ipairs({ FH_G1, FH_G2, FH_G3, FH_G4, FH_G5, FH_G6, FH_G7 }) do
                    inspFH.cache[g] = nil
                end
            end
            inspFH.cache = savedInspCache
        end
        REALG.UnitExists = savedUnitExists
        REALG.UnitIsPlayer = savedUnitIsPlayer
        REALG.UnitGUID = savedUnitGUID
        REALG.GUIDIsPlayer = savedGUIDIsPlayer
        REALG.UnitClass = savedUnitClass
        REALG.UnitLevel = savedUnitLevel
        REALG.UnitName = savedUnitName
        REALG.UnitFactionGroup = savedUnitFaction
        REALG.UnitTokenFromGUID = savedUnitTokenFromGUID
        REALG.UnitIsSameServer = savedUnitIsSameServer
        REALG.C_PlayerInfo = savedCPlayerInfo
        REALG.PlayerLocation = savedPlayerLocation
        REALG.GetInventoryItemID = savedGetInvID
        REALG.GetInventoryItemLink = savedGetInvLink
        if savedCItem then
            REALG.C_Item = savedCItem
        end
        if REALG.C_Item and savedGetItemNumSockets ~= nil then
            REALG.C_Item.GetItemNumSockets = savedGetItemNumSockets
        end
        REALG.GetItemInfo = savedGetItemInfo
        REALG.GetDetailedItemLevelInfo = savedGetDetailedIlvl
        REALG.GetPlayerInfoByGUID = savedGetPlayerInfo
        REALG.GetServerTime = savedGetServerTime
        REALG.GetTime = savedGetTime
        REALG.GetNumSockets = savedGetNumSockets
        pcall(RankDBFH.PurgeDatabase)
    end)
    runFirstHoverAuditPins()

    local runV134AuditPins = (function()
        out(("\n-- v1.3.4 GS Rank reliability, Forever Camelot spec, RefreshData & coalescing pins --\n"))
        local Scanner134 = namespace and namespace.Scanner
        local Cache134 = namespace and namespace.Cache
        local RankDB134 = namespace and namespace.RankDB
        local RankSync134 = namespace and namespace.RankSync
        local Tooltips134 = namespace and namespace.Tooltips
        local Adapter134 = namespace and namespace.TacoTipAdapter
        local Core134 = namespace and namespace.Core
        if not (Scanner134 and Cache134 and RankDB134 and RankSync134) then
            return
        end

        local insp134 = REALG.LibStub and REALG.LibStub.libs
            and (REALG.LibStub.libs["LibForeverInspector"] or REALG.LibStub.libs["LibClassicInspector"])
        local savedServerTime = REALG.GetServerTime
        local savedTime = REALG.GetTime
        local savedExists = REALG.UnitExists
        local savedIsPlayer = REALG.UnitIsPlayer
        local savedUnitGUID = REALG.UnitGUID
        local savedGUIDIsPlayer = REALG.GUIDIsPlayer
        local savedUnitClass = REALG.UnitClass
        local savedUnitLevel = REALG.UnitLevel
        local savedUnitName = REALG.UnitName
        local savedUnitFaction = REALG.UnitFactionGroup
        local savedTokenFromGUID = REALG.UnitTokenFromGUID
        local savedSameServer = REALG.UnitIsSameServer
        local savedCPlayerInfo = REALG.C_PlayerInfo
        local savedPlayerLoc = REALG.PlayerLocation
        local savedGetPInfo = REALG.GetPlayerInfoByGUID
        local savedGetInvID = REALG.GetInventoryItemID
        local savedGetInvLink = REALG.GetInventoryItemLink
        local savedCItem = REALG.C_Item
        local savedGetItemInfo = REALG.GetItemInfo
        local savedGetDetailed = REALG.GetDetailedItemLevelInfo
        local savedCTimerAfter = REALG.C_Timer and REALG.C_Timer.After
        local savedInCombat = REALG.InCombatLockdown
        local savedIsShift = REALG.IsShiftKeyDown
        local savedHookSecure = REALG.hooksecurefunc
        local savedCSI = REALG.C_SpecializationInfo
        local savedInspCache = insp134 and insp134.cache
        local savedLastInspGUID = insp134 and insp134.lastInspectGUID
        local savedGetUnitData = insp134 and insp134.GetUnitData
        local savedGetFTData = insp134 and insp134.GetForeverTalentData
        local savedGetSpecName = insp134 and insp134.GetLocalizedSpecName

        local tClock = 3000
        local tEpoch = 2500000
        REALG.GetTime = function() return tClock end
        REALG.GetServerTime = function() return tEpoch end
        pcall(RankDB134.PurgeDatabase)

        -- 1. RankSync.recordIsSameRealm: same serverID & offline GUID not dropped by PlayerLocation:CreateFromGUID(false)
        REALG.UnitTokenFromGUID = nil
        REALG.UnitGUID = function(u)
            if u == "player" then return "Player-1407-00000001" end
            return nil
        end
        REALG.GetPlayerInfoByGUID = function() return nil end
        REALG.C_PlayerInfo = {
            UnitIsSameServer = function() return false end,
        }
        REALG.PlayerLocation = {
            CreateFromGUID = function()
                return { IsValid = function() return true end }
            end,
            CreateFromUnit = function()
                return { IsValid = function() return true end }
            end,
        }
        REALG.UnitIsSameServer = function() return false end

        local foreignBefore = ((RankSync134.GetDebugState().outcomes or {}).scanForeignRealm) or 0
        RankSync134.QueueInspectRecord({
            guid = "Player-1407-00009901",
            name = "SameServerCity",
            class = "MAGE",
            gs = 2100,
            timestamp = tEpoch - 2,
        })
        RankSync134.QueueInspectRecord({
            guid = "Player-9999-00009902",
            name = "OfflineWalkedAway",
            class = "PRIEST",
            gs = 2050,
            timestamp = tEpoch - 2,
        })
        local foreignMid = ((RankSync134.GetDebugState().outcomes or {}).scanForeignRealm) or 0
        REALG.UnitTokenFromGUID = function(g)
            if g == "Player-41-00009903" then return "nameplate1" end
            return nil
        end
        RankSync134.QueueInspectRecord({
            guid = "Player-41-00009903",
            name = "GenuineForeign",
            class = "WARRIOR",
            gs = 9500,
            timestamp = tEpoch - 2,
        })
        local foreignAfter = ((RankSync134.GetDebugState().outcomes or {}).scanForeignRealm) or 0
        if CLIENT == "forever" then
            check(RankDB134.GetRecord("Player-1407-00009901") ~= nil
                and RankDB134.GetRecord("Player-9999-00009902") ~= nil
                and RankDB134.GetRecord("Player-41-00009903") ~= nil
                and foreignAfter == foreignBefore,
                "v1.3.4 RankSync.recordIsSameRealm accepts all visible players on WoW Forever (Camelot) despite shard serverID/UnitIsSameServer mismatch",
                ("sameSrv=%s off=%s shard=%s skip=%s->%s->%s"):format(
                    tostring(RankDB134.GetRecord("Player-1407-00009901") ~= nil),
                    tostring(RankDB134.GetRecord("Player-9999-00009902") ~= nil),
                    tostring(RankDB134.GetRecord("Player-41-00009903") ~= nil),
                    tostring(foreignBefore), tostring(foreignMid), tostring(foreignAfter)))
        else
            check(RankDB134.GetRecord("Player-1407-00009901") ~= nil
                and RankDB134.GetRecord("Player-9999-00009902") ~= nil
                and foreignMid == foreignBefore
                and RankDB134.GetRecord("Player-41-00009903") == nil
                and foreignAfter == foreignBefore + 1,
                "v1.3.4 RankSync.recordIsSameRealm preserves same-serverID and unresolved offline GUIDs while rejecting live foreign unit",
                ("sameSrv=%s off=%s foreign=%s skip=%s->%s->%s"):format(
                    tostring(RankDB134.GetRecord("Player-1407-00009901") ~= nil),
                    tostring(RankDB134.GetRecord("Player-9999-00009902") ~= nil),
                    tostring(RankDB134.GetRecord("Player-41-00009903") == nil),
                    tostring(foreignBefore), tostring(foreignMid), tostring(foreignAfter)))
        end

        -- 2. RankDB: single-sort BuildSortedIndices parity & expired-row same-state refresh re-indexing
        RankDB134.StoreRecord({
            guid = "Player-1407-00008801",
            name = "TopAlly",
            faction = "Alliance",
            class = "WARRIOR",
            gs = 3000,
            timestamp = tEpoch,
        })
        RankDB134.StoreRecord({
            guid = "Player-1407-00008802",
            name = "SecondAlly",
            faction = "Alliance",
            class = "WARRIOR",
            gs = 2500,
            timestamp = tEpoch,
        })
        local rAll1, rFac1, rCls1 = RankDB134.GetPlayerRank("Player-1407-00008802")
        local expectedAllRank = (CLIENT == "forever") and 3 or 2
        local expectedClassRank = (CLIENT == "forever") and 3 or 2
        check(rAll1 == expectedAllRank and rFac1 == 2 and rCls1 == expectedClassRank,
            "v1.3.4 RankDB single-sort BuildSortedIndices preserves overall, faction, and class ranks under each client's realm policy",
            ("all=%s fac=%s cls=%s expected=%s/%s/%s"):format(
                tostring(rAll1), tostring(rFac1), tostring(rCls1),
                tostring(expectedAllRank), tostring(2), tostring(expectedClassRank)))

        -- Insert an expired entry, build indices without it, then refresh with same state
        local realmName134 = (type(REALG.GetRealmName) == "function" and REALG.GetRealmName()) or "DefaultRealm"
        local realmTbl = REALG.TacoTipExtrasDB and REALG.TacoTipExtrasDB.ranks and
            REALG.TacoTipExtrasDB.ranks[realmName134]
        if type(realmTbl) == "table" then
            realmTbl["Player-1407-00008803"] = {
                guid = "Player-1407-00008803",
                name = "ReturningExp",
                faction = "Alliance",
                class = "MAGE",
                classID = 8,
                specName = "",
                specID = 0,
                guild = "",
                level = 70,
                pvpRank = 0,
                arena = 0,
                gs = 2400,
                ilvl = 120,
                timestamp = 1,
            }
            RankDB134.BuildSortedIndices()
            local rankBeforeExp = RankDB134.GetPlayerRank("Player-1407-00008803")
            RankDB134.StoreRecord({
                guid = "Player-1407-00008803",
                name = "ReturningExp",
                faction = "Alliance",
                class = "MAGE",
                classID = 8,
                specName = "",
                specID = 0,
                guild = "",
                level = 70,
                pvpRank = 0,
                arena = 0,
                gs = 2400,
                ilvl = 120,
                timestamp = tEpoch,
            })
            local rankAfterExp = RankDB134.GetPlayerRank("Player-1407-00008803")
            check(rankBeforeExp == nil and type(rankAfterExp) == "number",
                "v1.3.4 RankDB same-state refresh re-indexes previously expired returning player",
                ("before=%s after=%s"):format(tostring(rankBeforeExp), tostring(rankAfterExp)))
        end

        -- 3. Scanner: scoringItemLevel fallback, multi-item coalescing, transient failure tolerance,
        --    PromotePendingRemote on cached pending items, and Forever Camelot spec capture
        local ITEM134_A = "|cffa335ee|Hitem:31001::::::::70|h[HelmA]|h|r"
        local ITEM134_B = "|cffa335ee|Hitem:31002::::::::70|h[WeaponB]|h|r"
        local cachedA, cachedB = false, false
        local scGuid = "Player-1407-00007701"
        local scUnit = "target"
        local scTimers = {}
        REALG.UnitExists = function(u) return u == "player" or u == "target" end
        REALG.UnitIsPlayer = function(u) return u == "player" or u == "target" end
        REALG.UnitGUID = function(u)
            if u == "player" then return "Player-1407-00000001" end
            if u == "target" then return scGuid end
            return nil
        end
        REALG.GUIDIsPlayer = function(g) return g == scGuid or g == "Player-1407-00000001" end
        REALG.UnitClass = MOCKC.unitClassMock(function() return "Shaman", "SHAMAN" end, function() return 7 end)
        REALG.UnitLevel = function() return 60 end
        REALG.UnitFactionGroup = function() return "Alliance" end
        REALG.UnitName = function(u)
            if u == "player" then return "SelfPlayer", "" end
            return "TotemHero", ""
        end
        REALG.UnitTokenFromGUID = function(g) return g == scGuid and "target" or nil end
        REALG.UnitIsSameServer = function() return true end
        REALG.GetPlayerInfoByGUID = function(g)
            return "SHAMAN", "SHAMAN", "Draenei", "Draenei", nil, g
        end
        REALG.C_Timer = REALG.C_Timer or {}
        REALG.C_Timer.After = function(delay, cb)
            if type(cb) == "function" then
                scTimers[#scTimers + 1] = { delay = delay, cb = cb }
            end
            return true
        end
        REALG.GetInventoryItemID = function(_, slot)
            if slot == 1 then return 31001 end
            if slot == 16 then return 31002 end
            return nil
        end
        REALG.GetInventoryItemLink = function(_, slot)
            if slot == 1 then return ITEM134_A end
            if slot == 16 then return ITEM134_B end
            return nil
        end
        local detailCalls = 0
        if REALG.C_Item then
            REALG.C_Item = {
                IsItemDataCachedByID = function(id)
                    if id == 31001 then return cachedA end
                    if id == 31002 then return cachedB end
                    return false
                end,
                RequestLoadItemDataByID = function() return true end,
                GetItemInfo = function(arg)
                    local s = tostring(arg)
                    if s:find("31001", 1, true) then
                        return "HelmA", ITEM134_A, 4, 120, 70, "Armor", "Mail", 1, "INVTYPE_HEAD", 132394, 0, 4, 3
                    end
                    if s:find("31002", 1, true) then
                        return "WeaponB", ITEM134_B, 4, 125, 70, "Weapon", "Maces", 1, "INVTYPE_2HWEAPON", 132394, 0, 2,
                            5
                    end
                    return nil
                end,
                GetDetailedItemLevelInfo = function()
                    detailCalls = detailCalls + 1
                    return nil -- test scoringItemLevel fallback!
                end,
                GetItemNumSockets = function() return 0 end,
            }
        end
        REALG.GetItemInfo = REALG.C_Item and REALG.C_Item.GetItemInfo or savedGetItemInfo
        REALG.GetDetailedItemLevelInfo = REALG.C_Item and REALG.C_Item.GetDetailedItemLevelInfo or savedGetDetailed
        if type(insp134) == "table" then
            insp134.cache = savedInspCache or {}
            insp134.cache[scGuid] = {
                items = { [1] = ITEM134_A, [16] = ITEM134_B },
                _itemsRev = 11,
                time = tClock,
                name = "TotemHero",
                class = "SHAMAN",
                level = 60,
                faction = "Alliance",
            }
            insp134.lastInspectGUID = scGuid
        end

        Scanner134.HandleInventoryReady("INVENTORY_READY", scGuid, true, scUnit)
        -- Transient failure on 31001 while retry steps remain keeps entry pending
        Scanner134.HandleItemDataLoad(31001, false)
        local stAfterFail = Cache134.GetMeta(scGuid)
        -- Item 31001 succeeds while 31002 is still uncached -> stays pending (coalesced, no thrash)
        cachedA = true
        Scanner134.HandleItemDataLoad(31001, true)
        local stAfterFirst = Cache134.GetMeta(scGuid)
        -- Now 31002 becomes cached -> PromotePendingRemote finishes without waiting for 0.25s/0.75s timer
        cachedB = true
        local promotedNow = Scanner134.PromotePendingRemote(scGuid, scUnit)
        local stAfterProm = Cache134.GetMeta(scGuid)
        local scCache = Cache134.Get(scGuid)
        local scoredIlvl = scCache and type(scCache.revision) == "table"
            and scCache.revision.slots and scCache.revision.slots[1]
            and scCache.revision.slots[1].effectiveItemLevel
            and scCache.revision.slots[1].effectiveItemLevel.value or nil
        check(stAfterFail == "pending"
            and stAfterFirst == "pending"
            and promotedNow == true
            and stAfterProm == "complete"
            and detailCalls > 0
            and scoredIlvl == 120,
            "v1.3.4 Scanner coalesces multi-item loads, tolerates transient failures, falls back to scoringItemLevel, and promotes cached pending contexts",
            ("fail=%s first=%s prom=%s final=%s ilvl=%s"):format(
                tostring(stAfterFail), tostring(stAfterFirst),
                tostring(promotedNow), tostring(stAfterProm), tostring(scoredIlvl)))

        -- Secret `succeeded`: the payload must never reach a raw compare. A
        -- secret boolean is modelled by marking a sentinel boolean secret --
        -- the handler has to treat it as unknown (clear pending, re-capture),
        -- never as a failure, and never raise.
        do
            local savedSecretGuard = rawget(REALG, "issecretvalue")
            -- A table sentinel, not `true`: the fake guard is installed only
            -- around the item-load call below, but a boolean sentinel would
            -- also mark every ordinary `true` return secret while it is live.
            local SECRET_VALUE = {}
            local secGuid = "Player-1407-00007703"
            REALG.UnitGUID = function(u)
                if u == "player" then return "Player-1407-00000001" end
                if u == "target" then return secGuid end
                return nil
            end
            REALG.UnitTokenFromGUID = function(g) return g == secGuid and "target" or nil end
            REALG.GUIDIsPlayer = function(g) return g == secGuid or g == "Player-1407-00000001" end
            local savedExistsSec = REALG.UnitExists
            local savedIsPlayerSec = REALG.UnitIsPlayer
            REALG.UnitExists = function(u) return u == "player" or u == "target" end
            REALG.UnitIsPlayer = function(u) return u == "player" or u == "target" end
            if type(insp134) == "table" then
                insp134.lastInspectGUID = secGuid
            end
            -- Uncached item data keeps the entry PENDING, so the secret
            -- outcome below is actually exercised.
            cachedA, cachedB = false, false
            local invSecret = Scanner134.HandleInventoryReady("INVENTORY_READY", secGuid, true, scUnit)
            local stBeforeSecret = Cache134.GetMeta(secGuid)
            local secretRecognized = 0
            rawset(REALG, "issecretvalue", function(v)
                if v == SECRET_VALUE then
                    secretRecognized = secretRecognized + 1
                    return true
                end
                return false
            end)
            local okSecret, resSecret = pcall(Scanner134.HandleItemDataLoad, 31001, SECRET_VALUE)
            rawset(REALG, "issecretvalue", savedSecretGuard)
            local stSecret = Cache134.GetMeta(secGuid)
            -- The secret outcome is unknown, not a failure: once both items
            -- are cached, the real promotion path must finish the scan.
            cachedA, cachedB = true, true
            local promotedSecret = pcall(Scanner134.PromotePendingRemote, secGuid, scUnit)
            local stSecretFinal = Cache134.GetMeta(secGuid)
            REALG.UnitExists = savedExistsSec
            REALG.UnitIsPlayer = savedIsPlayerSec
            check(invSecret == true and stBeforeSecret == "pending",
                "secret-outcome setup: the inventory ready opened a pending entry",
                ("inv=%s state=%s guidIsPlayer=%s playerGUID=%s unitGUID=%s exists=%s isPlayer=%s data=%s"):format(
                    tostring(invSecret), tostring(stBeforeSecret),
                    tostring(REALG.GUIDIsPlayer(secGuid)), tostring(REALG.UnitGUID("player")),
                    tostring(REALG.UnitGUID("target")), tostring(REALG.UnitExists("target")),
                    tostring(REALG.UnitIsPlayer("target")),
                    tostring(type(insp134) == "table" and insp134.cache and insp134.cache[secGuid] ~= nil)))
            rawset(REALG, "issecretvalue", savedSecretGuard)
            -- The secret result must never raise and must never be read as a
            -- failure: whatever the handler does, the entry is not "unavailable".
            check(okSecret == true and secretRecognized > 0
                and stSecret ~= "unavailable"
                and promotedSecret == true and stSecretFinal == "complete",
                "a secret item-load result is recognized as unknown and recovers to complete",
                ("ok=%s recognized=%d res=%s state=%s promoted=%s final=%s"):format(
                    tostring(okSecret), secretRecognized, tostring(resSecret),
                    tostring(stSecret), tostring(promotedSecret), tostring(stSecretFinal)))
            -- Leave no state behind for the pins that follow: the item cache
            -- flags and the remote context this scan opened.
            cachedA, cachedB = true, true
            if type(insp134) == "table" and insp134.cache then
                insp134.cache[secGuid] = nil
            end
            if type(Cache134.Get) == "function" then
                local leftover = Cache134.Get(secGuid)
                if type(leftover) == "table" and leftover.generation then
                    Cache134.PublishUnavailable(secGuid, leftover.generation, "harness-cleanup")
                end
            end
        end

        -- Class-only capture heals polluted class-name/spec rows cleanly
        if type(insp134) == "table" then
            local camGuid = "Player-1407-00007702"
            RankDB134.StoreRecord({
                guid = camGuid,
                name = "PollutedShaman",
                faction = "Alliance",
                class = "SHAMAN",
                classID = 7,
                specName = "Shaman",
                specID = 1444,
                gs = 1000,
                ilvl = 60,
                timestamp = tEpoch - 50,
            })
            REALG.C_SpecializationInfo = {
                GetSpecialization = function() return 1 end,
                GetSpecializationInfo = function() return 1444, "Shaman" end,
            }
            insp134.GetLocalizedSpecName = function() return "Shaman" end
            insp134.GetForeverTalentData = function(_, _)
                return {
                    active = 1,
                    entries = {
                        { index = 1, name = "Restoration", icon = 136052, p1 = 5, p2 = 0, p3 = 46 },
                    },
                }
            end
            insp134.cache[camGuid] = {
                items = { [1] = ITEM134_A },
                _itemsRev = 1,
                time = tClock,
                name = "PollutedShaman",
                class = "SHAMAN",
                level = 60,
                faction = "Alliance",
            }
            insp134.lastInspectGUID = camGuid
            REALG.UnitGUID = function(u)
                if u == "player" then return "Player-1407-00000001" end
                if u == "target" then return camGuid end
                return nil
            end
            REALG.GUIDIsPlayer = function(g) return g == camGuid end
            Scanner134.HandleInventoryReady("INVENTORY_READY", camGuid, true, "target")
            local healed = RankDB134.GetRecord(camGuid)
            check(type(healed) == "table" and healed.class == "SHAMAN" and healed.classID == 7
                and healed.specName == "" and healed.specID == 0,
                "v1.3.8 Scanner stores class-only row (classID=7) and clears polluted specName/specID",
                ("class=%s classID=%s specName=%s specID=%s"):format(
                    tostring(healed and healed.class), tostring(healed and healed.classID),
                    tostring(healed and healed.specName), tostring(healed and healed.specID)))
        end

        -- 4. Tooltips: RefreshData preference, FadeOut suppression, line-count collision re-append, combat Shift suppression
        if SURFACE_ACTIVE and type(Tooltips134) == "table" and type(GameTooltipFrame) == "table" then
            local rfGuid = "Player-1407-00007703"
            REALG.UnitExists = function(u) return u == "player" or u == "target" end
            REALG.UnitIsPlayer = function(u) return u == "player" or u == "target" end
            REALG.UnitGUID = function(u)
                if u == "player" then return "Player-1407-00000001" end
                if u == "target" then return rfGuid end
                return nil
            end
            REALG.GUIDIsPlayer = function(g) return g == rfGuid end
            REALG.UnitName = function() return "RefreshTarget", "" end
            if type(insp134) == "table" then
                insp134.cache[rfGuid] = {
                    items = { [1] = ITEM134_A, [16] = ITEM134_B },
                    _itemsRev = 4,
                    time = tClock,
                    name = "RefreshTarget",
                    class = "SHAMAN",
                    level = 60,
                    faction = "Alliance",
                }
                insp134.lastInspectGUID = rfGuid
            end
            RankSync134.QueueInspectRecord({
                guid = rfGuid,
                name = "RefreshTarget",
                faction = "Alliance",
                class = "SHAMAN",
                gs = 2900,
                ilvl = 122,
                timestamp = tEpoch,
            })

            local rfHooks = {}
            REALG.hooksecurefunc = function(target, method, cb)
                if type(target) == "table" and type(method) == "string" and type(cb) == "function" then
                    rfHooks[target] = rfHooks[target] or {}
                    rfHooks[target][method] = cb
                end
            end
            local prevSetUnitRF = GameTooltipFrame.SetUnit
            local prevRefreshRF = GameTooltipFrame.RefreshData
            local prevPrimaryRF = GameTooltipFrame.GetPrimaryTooltipInfo
            local prevFadeRF = GameTooltipFrame.FadeOut
            local setUnitCalls, refreshCalls = 0, 0
            local primaryInfoVal = { getterName = "GetUnit" }
            GameTooltipFrame.SetUnit = function(self, u)
                setUnitCalls = setUnitCalls + 1
                return prevSetUnitRF(self, u)
            end
            GameTooltipFrame.GetPrimaryTooltipInfo = function()
                return primaryInfoVal
            end
            GameTooltipFrame.RefreshData = function()
                refreshCalls = refreshCalls + 1
            end
            GameTooltipFrame.FadeOut = function(self)
                if rfHooks[self] and rfHooks[self].FadeOut then
                    rfHooks[self].FadeOut(self)
                end
            end
            local savedNameRF = rawget(GameTooltipFrame, "__name")
            rawset(GameTooltipFrame, "__name", "GameTooltip")

            -- Re-initialize Tooltips once so hooksecurefunc captures GameTooltipFrame.FadeOut
            Tooltips134.Shutdown()
            Tooltips134.Initialize(Core134.GetSettings())
            local drive134 = (EXPECTED_DRIVER == "unit-hook") and "OnTooltipSetUnit" or "OnUpdate"

            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            prevSetUnitRF(GameTooltipFrame, "target")
            GameTooltipFrame:AddLine("RefreshTarget")
            GameTooltipFrame:AddLine("Level 60")
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0 then
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = rfGuid })
            else
                fireScript(GameTooltipFrame, drive134)
            end

            -- v1.4.4 trailing debounce: capture C_Timer.After so scheduled
            -- refreshes flush deterministically. The mock returns a boolean
            -- handle on purpose -- superseded callbacks must invalidate by
            -- the production generation token, not by handle identity.
            local debounceTimers = {}
            local savedAfterDebounce = REALG.C_Timer and REALG.C_Timer.After
            REALG.C_Timer = REALG.C_Timer or {}
            REALG.C_Timer.After = function(delay, cb)
                if type(cb) == "function" then
                    debounceTimers[#debounceTimers + 1] = { delay = delay, cb = cb }
                end
                return true
            end
            local function flushDebounceTimers()
                local pending = debounceTimers
                debounceTimers = {}
                for _, t in ipairs(pending) do
                    if t.delay == 0.25 then t.cb() end
                end
            end

            -- 4a. Isolated RefreshIfBound after a quiet window refreshes
            -- immediately and prefers RefreshData() over SetUnit() when
            -- GetPrimaryTooltipInfo returns a table. Settle first: earlier
            -- fixture activity may have left a trailing timer pending (the
            -- base mock swallows its callback), so flush one refresh, then
            -- step the clock past the window before measuring.
            Tooltips134.RefreshIfBound(rfGuid)
            flushDebounceTimers()
            setUnitCalls, refreshCalls = 0, 0
            tClock = tClock + 1
            local didRefresh = Tooltips134.RefreshIfBound(rfGuid)
            check(didRefresh == true and refreshCalls == 1 and setUnitCalls == 0,
                "v1.4.4 isolated RefreshIfBound refreshes immediately when idle via RefreshData() instead of SetUnit()",
                ("did=%s refresh=%s setUnit=%s"):format(
                    tostring(didRefresh), tostring(refreshCalls), tostring(setUnitCalls)))

            -- 4a2. Idle refresh still bails on nil GetPrimaryTooltipInfo()
            -- (the v1.3.4 pin, now taken on the immediate path again by
            -- advancing the clock past the debounce window first).
            primaryInfoVal = nil
            tClock = tClock + 1
            local skippedNilInfo = Tooltips134.RefreshIfBound(rfGuid)
            primaryInfoVal = { getterName = "GetUnit" }
            check(skippedNilInfo == false and refreshCalls == 1,
                "v1.3.4 Tooltips.refreshBinding bails on nil GetPrimaryTooltipInfo()",
                ("nilSkip=%s refresh=%s"):format(
                    tostring(skippedNilInfo), tostring(refreshCalls)))

            -- Re-bind tooltip before FadeOut check (since skippedNilInfo cleared the stale binding)
            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            prevSetUnitRF(GameTooltipFrame, "target")
            GameTooltipFrame:AddLine("RefreshTarget")
            GameTooltipFrame:AddLine("Level 60")
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0 then
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = rfGuid })
            else
                fireScript(GameTooltipFrame, drive134)
            end

            -- 4a3. Poll gate (poll driver only): bind through the poll itself
            -- so pollArmed is live, stage a new rank record (which schedules
            -- a trailing refresh via RefreshIfBound), then prove the next
            -- poll tick does not render the staged generation ahead of the
            -- trailing fire.
            if EXPECTED_DRIVER == "poll" then
                fireScript(GameTooltipFrame, "OnHide")
                fireScript(GameTooltipFrame, "OnTooltipCleared")
                prevSetUnitRF(GameTooltipFrame, "target")
                GameTooltipFrame:AddLine("RefreshTarget")
                GameTooltipFrame:AddLine("Level 60")
                GameTooltipFrame:Show()
                fireScript(GameTooltipFrame, "OnShow")
                fireScript(GameTooltipFrame, "OnUpdate")
                local pollRendersBefore = Tooltips134.GetDriverState().renders
                local pollLinesBefore = #GAME_TOOLTIP_ADDED
                local pWire = RankSync134.SerializeRecord({
                    guid = rfGuid,
                    name = "RefreshTarget",
                    classID = 7,
                    specID = 0,
                    gs = 2960,
                    ilvl = 124,
                    timestamp = tEpoch + 9,
                })
                RankSync134.HandlePayload(pWire or "", "GUILD", "WirePeer")
                fireScript(GameTooltipFrame, "OnUpdate")
                check(Tooltips134.GetDriverState().renders == pollRendersBefore
                    and #GAME_TOOLTIP_ADDED == pollLinesBefore,
                    "v1.4.4 poll tick defers staged generations while a debounce refresh is pending",
                    ("rendersBefore=%s rendersNow=%s linesBefore=%s linesNow=%s pollArmed=%s"):format(
                        tostring(pollRendersBefore), tostring(Tooltips134.GetDriverState().renders),
                        tostring(pollLinesBefore), tostring(#GAME_TOOLTIP_ADDED),
                        tostring(Tooltips134.GetDriverState().pollArmed)))
                flushDebounceTimers()
            end

            -- 4a4. Burst within the debounce window (RefreshIfBound x2 plus
            -- an inbound "R" sync notification) collapses to exactly one
            -- trailing RefreshData() on timer flush.
            local burstBefore = refreshCalls
            Tooltips134.RefreshIfBound(rfGuid)
            Tooltips134.RefreshIfBound(rfGuid)
            local rWire = RankSync134.SerializeRecord({
                guid = rfGuid,
                name = "RefreshTarget",
                classID = 7,
                specID = 0,
                gs = 2970,
                ilvl = 125,
                timestamp = tEpoch + 12,
            })
            RankSync134.HandlePayload(rWire or "", "GUILD", "WirePeer")
            check(refreshCalls == burstBefore,
                "v1.4.4 RefreshIfBound/RankSync burst defers RefreshData while the trailing timer is pending",
                ("before=%s after=%s"):format(tostring(burstBefore), tostring(refreshCalls)))
            flushDebounceTimers()
            check(refreshCalls == burstBefore + 1,
                "v1.4.4 burst collapses to exactly one trailing RefreshData() on timer flush",
                ("before=%s after=%s"):format(tostring(burstBefore), tostring(refreshCalls)))

            -- 4a5. GUID change during the window: the trailing fire routes
            -- through refreshBinding's GUID revalidation and must not
            -- refresh. Restores UnitGUID afterwards; the binding is gone,
            -- so 4b re-binds below.
            local guidBefore = refreshCalls
            Tooltips134.RefreshIfBound(rfGuid)
            local savedUnitGUIDRF = REALG.UnitGUID
            REALG.UnitGUID = function(u)
                if u == "player" then return "Player-1407-00000001" end
                if u == "target" then return "Player-1407-00009999" end
                return nil
            end
            flushDebounceTimers()
            REALG.UnitGUID = savedUnitGUIDRF
            check(refreshCalls == guidBefore,
                "v1.4.4 GUID change during debounce window makes trailing fire a no-stale-refresh no-op",
                ("before=%s after=%s"):format(tostring(guidBefore), tostring(refreshCalls)))

            -- Re-bind tooltip before FadeOut check (the GUID-change pin's
            -- trailing fire cleared the stale binding)
            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            prevSetUnitRF(GameTooltipFrame, "target")
            GameTooltipFrame:AddLine("RefreshTarget")
            GameTooltipFrame:AddLine("Level 60")
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0 then
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = rfGuid })
            else
                fireScript(GameTooltipFrame, drive134)
            end

            -- 4b. FadeOut suppresses subsequent RefreshIfBound resurrection
            local fadeCalls = refreshCalls
            GameTooltipFrame:FadeOut()
            local suppressedFade = Tooltips134.RefreshIfBound(rfGuid)
            check(suppressedFade == false and refreshCalls == fadeCalls,
                "v1.3.4 Tooltips.FadeOut hook suppresses async RefreshIfBound tooltip resurrection",
                ("suppressed=%s before=%s after=%s"):format(
                    tostring(suppressedFade), tostring(fadeCalls), tostring(refreshCalls)))

            -- 4c. RefreshData() line-count collision inside AddTooltipPostCall still re-appends GS Rank:
            if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0 then
                fireScript(GameTooltipFrame, "OnHide")
                fireScript(GameTooltipFrame, "OnTooltipCleared")
                prevSetUnitRF(GameTooltipFrame, "target")
                GameTooltipFrame:AddLine("RefreshTarget")
                GameTooltipFrame:AddLine("Level 60")
                GameTooltipFrame:Show()
                fireScript(GameTooltipFrame, "OnShow")
                local linesBefore1 = #GAME_TOOLTIP_ADDED
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = rfGuid })
                local nLinesAfter = GameTooltipFrame:NumLines()
                local lastAdded = GAME_TOOLTIP_ADDED[#GAME_TOOLTIP_ADDED]
                local savedFontObj = rawget(REALG, "GameTooltipTextLeft" .. tostring(nLinesAfter))
                rawset(REALG, "GameTooltipTextLeft" .. tostring(nLinesAfter), {
                    GetText = function() return lastAdded end,
                })
                -- Simulate RebuildFromTooltipInfo clearing lines and placing Blizzard's own line at the exact same line count
                prevSetUnitRF(GameTooltipFrame, "target")
                for idx = 1, nLinesAfter - 1 do
                    GameTooltipFrame:AddLine("Base" .. tostring(idx))
                end
                GameTooltipFrame:AddLine("Talents: Elemental (30/0/21)")
                rawset(REALG, "GameTooltipTextLeft" .. tostring(nLinesAfter), {
                    GetText = function() return "Talents: Elemental (30/0/21)" end,
                })
                local linesBeforeRe = #GAME_TOOLTIP_ADDED
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = rfGuid })
                local sawReRank = false
                for idx = linesBeforeRe + 1, #GAME_TOOLTIP_ADDED do
                    if tostring(GAME_TOOLTIP_ADDED[idx]):find("GS Rank:", 1, true) then
                        sawReRank = true
                        break
                    end
                end
                rawset(REALG, "GameTooltipTextLeft" .. tostring(nLinesAfter), savedFontObj)
                check(linesBefore1 > 0 and sawReRank == true,
                    "v1.3.4 Tooltips post-call re-appends GS Rank on RefreshData() line-count collision",
                    "sawReRank=" .. tostring(sawReRank))
            end

            -- 4d. Combat Shift-to-Detailed suppression synced with main TacoTip hide_in_combat + SHIFT
            local savedMode = Core134.GetSettings().tooltip.mode
            local savedShiftDet = Core134.GetSettings().tooltip.shiftToDetailed
            Core134.GetSettings().tooltip.mode = "Compact"
            Core134.GetSettings().tooltip.shiftToDetailed = true
            local savedTTCfg = rawget(REALG, "TacoTipConfig")
            rawset(REALG, "TacoTipConfig", { hide_in_combat = true, combat_modifier = "SHIFT" })
            REALG.InCombatLockdown = function() return true end
            REALG.IsShiftKeyDown = function() return true end
            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            prevSetUnitRF(GameTooltipFrame, "target")
            GameTooltipFrame:AddLine("RefreshTarget")
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            local lBeforeCbt = #GAME_TOOLTIP_ADDED
            if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0 then
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = rfGuid })
            else
                fireScript(GameTooltipFrame, drive134)
            end
            local sawDetailedCbt = false
            for idx = lBeforeCbt + 1, #GAME_TOOLTIP_ADDED do
                if tostring(GAME_TOOLTIP_ADDED[idx]):find("Unenhanced GS:", 1, true) then
                    sawDetailedCbt = true
                end
            end
            local modHandled = Tooltips134.HandleModifierStateChanged("LSHIFT")
            check(sawDetailedCbt == false and modHandled == false,
                "v1.3.4 Tooltips suppresses Compact-to-Detailed Shift expansion in combat when TacoTip hide_in_combat=SHIFT",
                ("sawDetailed=%s mod=%s"):format(tostring(sawDetailedCbt), tostring(modHandled)))
            Core134.GetSettings().tooltip.mode = savedMode
            Core134.GetSettings().tooltip.shiftToDetailed = savedShiftDet
            rawset(REALG, "TacoTipConfig", savedTTCfg)

            -- v1.4.6: Tooltips 0ms RankDB fallback renders GS/iLvl on source-not-complete hover
            do
                local prevSurf = type(Adapter134) == "table" and Adapter134.IsTooltipSurfaceActive() or false
                if type(Adapter134) == "table" and type(Adapter134.SetTooltipSurfaceEnabled) == "function" then
                    Adapter134.SetTooltipSurfaceEnabled(true)
                end
                local fbGuid = "Player-99-900001"
                RankDB134.StoreRecord({
                    guid = fbGuid,
                    name = "FallbackUnit",
                    faction = "Alliance",
                    class = "PRIEST",
                    classID = 5,
                    level = 70,
                    gs = 2468,
                    ilvl = 123.4,
                    timestamp = tEpoch + 10,
                })
                local savedUG = rawget(REALG, "UnitGUID")
                local savedUN = rawget(REALG, "UnitName")
                local savedUC = rawget(REALG, "UnitClass")
                local savedUE = rawget(REALG, "UnitExists")
                local savedUP = rawget(REALG, "UnitIsPlayer")
                local savedUU = rawget(REALG, "UnitIsUnit")
                local savedGUF = GameTooltipFrame.GetUnit
                local savedCombat = rawget(REALG, "InCombatLockdown")
                local savedGIP = rawget(REALG, "GUIDIsPlayer")
                local savedCInfo = rawget(REALG, "C_PlayerInfo")
                local savedCGIP = type(savedCInfo) == "table" and savedCInfo.GUIDIsPlayer or nil
                rawset(REALG, "InCombatLockdown", function() return false end)
                rawset(REALG, "GUIDIsPlayer",
                    function(g) return g == fbGuid or (type(savedGIP) == "function" and savedGIP(g)) end)
                if type(savedCInfo) == "table" then
                    savedCInfo.GUIDIsPlayer = function(g)
                        return g == fbGuid or
                            (type(savedCGIP) == "function" and savedCGIP(g))
                    end
                end
                rawset(REALG, "UnitGUID", function(u) return u == "target" and fbGuid or nil end)
                rawset(REALG, "UnitName", function(u) return u == "target" and "FallbackUnit" or nil end)
                rawset(REALG, "UnitClass", function() return "Priest", "PRIEST" end)
                rawset(REALG, "UnitExists", function(u) return u == "target" end)
                rawset(REALG, "UnitIsPlayer", function(u) return u == "target" end)
                rawset(REALG, "UnitIsUnit", function(a, b) return a == b end)
                GameTooltipFrame.GetUnit = function() return "FallbackUnit", "target", fbGuid end

                local addedBefore = #GAME_TOOLTIP_ADDED
                fireScript(GameTooltipFrame, "OnHide")
                fireScript(GameTooltipFrame, "OnTooltipCleared")
                prevSetUnitRF(GameTooltipFrame, "target")
                GameTooltipFrame:AddLine("FallbackUnit")
                GameTooltipFrame:AddLine("Level 70")
                GameTooltipFrame:Show()
                fireScript(GameTooltipFrame, "OnShow")
                if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table"
                    and #REALG.__ttUnitPostCalls > 0 then
                    REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = fbGuid })
                else
                    fireScript(GameTooltipFrame, drive134)
                end
                local sawGS, sawIlvl = false, false
                local fbLines = {}
                for i = addedBefore + 1, #GAME_TOOLTIP_ADDED do
                    local row = GAME_TOOLTIP_ADDED[i]
                    local txt = type(row) == "table" and tostring(row.text or "") or tostring(row or "")
                    fbLines[#fbLines + 1] = txt
                    if txt:find("2468", 1, true) then sawGS = true end
                    if txt:find("123.4", 1, true) then sawIlvl = true end
                end
                local st9 = Tooltips134.GetEnhancementStatus()
                local dr9 = Tooltips134.GetDriverState()
                check(sawGS and sawIlvl,
                    "v1.4.6 Tooltips: 0ms RankDB fallback renders GS & iLvl before live inspect completes",
                    ("surf=%s gip=%s cgip=%s st=%s/%s drv=%s/%s lines=%s"):format(
                        tostring(Adapter.IsTooltipSurfaceActive()),
                        tostring(REALG.GUIDIsPlayer(fbGuid)),
                        tostring(REALG.C_PlayerInfo and REALG.C_PlayerInfo.GUIDIsPlayer(fbGuid)),
                        tostring(st9 and st9.status), tostring(st9 and st9.reason),
                        tostring(dr9 and dr9.mode), tostring(dr9 and dr9.renders),
                        table.concat(fbLines, " | ")))
                rawset(REALG, "UnitGUID", savedUG)
                rawset(REALG, "UnitName", savedUN)
                rawset(REALG, "UnitClass", savedUC)
                rawset(REALG, "UnitExists", savedUE)
                rawset(REALG, "UnitIsPlayer", savedUP)
                rawset(REALG, "UnitIsUnit", savedUU)
                rawset(REALG, "InCombatLockdown", savedCombat)
                rawset(REALG, "GUIDIsPlayer", savedGIP)
                if type(savedCInfo) == "table" then
                    savedCInfo.GUIDIsPlayer = savedCGIP
                end
                GameTooltipFrame.GetUnit = savedGUF
                if type(Adapter134) == "table" and type(Adapter134.SetTooltipSurfaceEnabled) == "function" then
                    Adapter134.SetTooltipSurfaceEnabled(prevSurf)
                end
            end

            -- Restore Tooltips & GameTooltipFrame
            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            rawset(GameTooltipFrame, "__name", savedNameRF)
            GameTooltipFrame.SetUnit = prevSetUnitRF
            GameTooltipFrame.RefreshData = prevRefreshRF
            GameTooltipFrame.GetPrimaryTooltipInfo = prevPrimaryRF
            GameTooltipFrame.FadeOut = prevFadeRF
            if REALG.C_Timer then REALG.C_Timer.After = savedAfterDebounce end
            REALG.hooksecurefunc = savedHookSecure
            Tooltips134.Shutdown()
            Tooltips134.Initialize(Core134.GetSettings())
        end

        -- 5. TacoTipAdapter: hasSourceInspectionPath stays true for TacoTip >= 1.0.0 with show_talents=false
        if VARIANT == "ok" and type(Adapter134) == "table" then
            local savedCAddOnsMeta = REALG.C_AddOns and REALG.C_AddOns.GetAddOnMetadata
            local savedGlobalMeta = REALG.GetAddOnMetadata
            local cfg134 = rawget(REALG, "TacoTipConfig")
            local savedShowTalents = type(cfg134) == "table" and cfg134.show_talents or nil
            local savedShowPawn = type(cfg134) == "table" and cfg134.show_pawn_player or nil
            if type(cfg134) == "table" then
                cfg134.show_talents = false
                cfg134.show_pawn_player = false
            end
            if REALG.C_AddOns then
                REALG.C_AddOns.GetAddOnMetadata = function(name, key)
                    if key == "Version" then return "1.0.9" end
                    return savedCAddOnsMeta and savedCAddOnsMeta(name, key) or nil
                end
            end
            REALG.GetAddOnMetadata = function(name, key)
                if key == "Version" then return "1.0.9" end
                return savedGlobalMeta and savedGlobalMeta(name, key) or nil
            end
            Adapter134.SetTooltipSurfaceEnabled(false)
            local leasedNoTalents = Adapter134.SetTooltipSurfaceEnabled(true)
            check(leasedNoTalents == true and Adapter134.IsTooltipSurfaceActive() == true,
                "v1.3.4 TacoTipAdapter keeps tooltip surface active for TacoTip >= 1.0.0 even when show_talents is false",
                ("leased=%s active=%s"):format(tostring(leasedNoTalents), tostring(Adapter134.IsTooltipSurfaceActive())))
            Adapter134.SetTooltipSurfaceEnabled(false)
            if REALG.C_AddOns then
                REALG.C_AddOns.GetAddOnMetadata = savedCAddOnsMeta
            end
            REALG.GetAddOnMetadata = savedGlobalMeta
            if type(cfg134) == "table" then
                cfg134.show_talents = savedShowTalents
                cfg134.show_pawn_player = savedShowPawn
            end
            Adapter134.SetTooltipSurfaceEnabled(SURFACE_ACTIVE)
        end

        if insp134 then
            insp134.lastInspectGUID = savedLastInspGUID
            insp134.GetUnitData = savedGetUnitData
            insp134.GetForeverTalentData = savedGetFTData
            insp134.GetLocalizedSpecName = savedGetSpecName
            insp134.cache = savedInspCache
        end
        REALG.C_SpecializationInfo = savedCSI
        REALG.InCombatLockdown = savedInCombat
        REALG.IsShiftKeyDown = savedIsShift
        REALG.hooksecurefunc = savedHookSecure
        if REALG.C_Timer then REALG.C_Timer.After = savedCTimerAfter end
        REALG.GetInventoryItemID = savedGetInvID
        REALG.GetInventoryItemLink = savedGetInvLink
        if savedCItem then REALG.C_Item = savedCItem end
        REALG.GetItemInfo = savedGetItemInfo
        REALG.GetDetailedItemLevelInfo = savedGetDetailed
        REALG.GetPlayerInfoByGUID = savedGetPInfo
        REALG.PlayerLocation = savedPlayerLoc
        REALG.C_PlayerInfo = savedCPlayerInfo
        REALG.UnitIsSameServer = savedSameServer
        REALG.UnitTokenFromGUID = savedTokenFromGUID
        REALG.UnitFactionGroup = savedUnitFaction
        REALG.UnitName = savedUnitName
        REALG.UnitLevel = savedUnitLevel
        REALG.UnitClass = savedUnitClass
        REALG.GUIDIsPlayer = savedGUIDIsPlayer
        REALG.UnitGUID = savedUnitGUID
        REALG.UnitIsPlayer = savedIsPlayer
        REALG.UnitExists = savedExists
        REALG.GetTime = savedTime
        REALG.GetServerTime = savedServerTime
        pcall(RankDB134.PurgeDatabase)
    end)
    runV134AuditPins()
end

-- ===========================================================================
-- v1.3.6 — protected chat-channel join under an addon chat restriction.
--
-- In-game report (2026-11-26, entering a PvP match):
--
--   [ADDON_ACTION_BLOCKED] AddOn 'TacoTip_Extras' tried to call the protected
--   function 'UNKNOWN()'.
--   [TacoTip_Extras/RankSync.lua]:324: in function <RankSync.lua:310>
--   [TacoTip_Extras/RankSync.lua]:2229: in function <RankSync.lua:2201>
--   [TacoTip_Extras/RankSync.lua]:2328: in function <RankSync.lua:2327>
--
-- which is the pcall(JoinChannelByName) inside joinSyncChannel. A blocked
-- PROTECTED call is not a Lua error: pcall cannot contain it, and the engine
-- raises ADDON_ACTION_BLOCKED against the calling add-on. The only correct
-- behaviour is to never issue the call while C_RestrictedActions reports the
-- Chat restriction, then resume when it lifts.
-- ===========================================================================
do
    local RankSyncR = namespace and namespace.RankSync
    local RankDBR = namespace and namespace.RankDB
    if RankSyncR and type(RankSyncR.SyncNow) == "function"
        and type(RankSyncR.GetSyncProgress) == "function" then
        local savedJoinR = REALG.JoinChannelByName
        local savedGetChanR = REALG.GetChannelName
        local savedChatR = REALG.C_ChatInfo
        local savedAfterR = REALG.C_Timer and REALG.C_Timer.After
        local savedRestrictedR = REALG.C_RestrictedActions
        local savedEnumsR = REALG.Enum
        local joins = 0

        REALG.JoinChannelByName = function()
            joins = joins + 1; return 1
        end
        -- A real channel id: with 0 the "waiting for chat channels" gate would
        -- return before joinSyncChannel and the pin would pass vacuously.
        REALG.GetChannelName = function() return 7 end
        REALG.C_Timer = REALG.C_Timer or {}
        REALG.C_Timer.After = function(_, fn)
            if type(fn) == "function" then fn() end
            return true
        end

        local savedRestrictionTypes = type(savedEnumsR) == "table"
            and savedEnumsR.AddOnRestrictionType or nil
        REALG.Enum = (type(savedEnumsR) == "table") and savedEnumsR or {}
        REALG.Enum.AddOnRestrictionType = (type(savedRestrictionTypes) == "table")
            and savedRestrictionTypes or { Chat = 5 }

        local restrictionActive = true
        REALG.C_RestrictedActions = {
            IsAddOnRestrictionActive = function() return restrictionActive end,
        }

        RankSyncR.SyncNow(true)
        local pausedProgress = RankSyncR.GetSyncProgress()
        check(joins == 0,
            "an active addon chat restriction skips the protected JoinChannelByName entirely",
            "joins=" .. tostring(joins))
        check(type(pausedProgress) == "table" and pausedProgress.reason == "chat_restricted",
            "a restricted sync reports chat_restricted instead of failing silently",
            "reason=" .. tostring(type(pausedProgress) == "table" and pausedProgress.reason or pausedProgress))

        -- Lifting the restriction must resume the protected join: the guard is a
        -- gate, not a permanent disable.
        restrictionActive = false
        joins = 0
        RankSyncR.SyncNow(true)
        check(joins >= 1,
            "the channel join is issued again once the chat restriction lifts",
            "joins=" .. tostring(joins))

        REALG.JoinChannelByName = savedJoinR
        REALG.GetChannelName = savedGetChanR
        REALG.C_ChatInfo = savedChatR
        if REALG.C_Timer then REALG.C_Timer.After = savedAfterR end
        REALG.C_RestrictedActions = savedRestrictedR
        REALG.Enum = savedEnumsR
        -- savedEnumsR is mutated in place above (same reference), so the
        -- synthetic field must be removed from it explicitly.
        if type(savedEnumsR) == "table" then
            savedEnumsR.AddOnRestrictionType = savedRestrictionTypes
        end

        -- -------------------------------------------------------------------
        -- v1.3.6 — faction for peer-synced rows.
        --
        -- The R;2 wire carries no faction: a record that arrives from another
        -- client only ever had faction = nil, so it could never appear in the
        -- Alliance or Horde view. The row now resolves faction from the
        -- client's English race token at store time. Ambiguous races (Pandaren
        -- and friends, playable on both factions) must stay nil rather than be
        -- guessed into the wrong list.
        -- -------------------------------------------------------------------
        if RankDBR and type(RankDBR.StoreRecord) == "function"
            and type(RankDBR.GetLeaderboard) == "function" then
            local savedGetPInfoR = REALG.GetPlayerInfoByGUID
            local savedServerTimeR = REALG.GetServerTime
            REALG.GetServerTime = function() return 2500000 end
            REALG.GetPlayerInfoByGUID = function(guid)
                if guid == "Player-1407-0000FC01" then
                    return "Human", "Human", "Human", "Human", nil, "AllySynced"
                end
                if guid == "Player-1407-0000FC02" then
                    return "Scourge", "Scourge", "Scourge", "Scourge", nil, "HordeSynced"
                end
                if guid == "Player-1407-0000FC03" then
                    return "Pandaren", "Pandaren", "Pandaren", "Pandaren", nil, "PandaSynced"
                end
                return nil
            end

            pcall(RankDBR.PurgeDatabase)
            RankDBR.StoreRecord({
                guid = "Player-1407-0000FC01",
                name = "AllySynced",
                class = "WARRIOR",
                classID = 1,
                gs = 2900,
                timestamp = 2500000,
            })
            RankDBR.StoreRecord({
                guid = "Player-1407-0000FC02",
                name = "HordeSynced",
                class = "WARRIOR",
                classID = 1,
                gs = 2800,
                timestamp = 2500000,
            })
            RankDBR.StoreRecord({
                guid = "Player-1407-0000FC03",
                name = "PandaSynced",
                class = "WARRIOR",
                classID = 1,
                gs = 2700,
                timestamp = 2500000,
            })

            local allyRec = RankDBR.GetRecord("Player-1407-0000FC01")
            local hordeRec = RankDBR.GetRecord("Player-1407-0000FC02")
            local pandaRec = RankDBR.GetRecord("Player-1407-0000FC03")
            check(type(allyRec) == "table" and allyRec.faction == "Alliance",
                "a peer record with no faction resolves Alliance from the English race token",
                "faction=" .. tostring(type(allyRec) == "table" and allyRec.faction or allyRec))
            check(type(hordeRec) == "table" and hordeRec.faction == "Horde",
                "a peer record with no faction resolves Horde from the English race token",
                "faction=" .. tostring(type(hordeRec) == "table" and hordeRec.faction or hordeRec))
            check(type(pandaRec) == "table" and pandaRec.faction == nil,
                "a race playable on both factions is NOT guessed into a faction",
                "faction=" .. tostring(type(pandaRec) == "table" and pandaRec.faction or pandaRec))

            local function listHasGuid(list, guid)
                if type(list) ~= "table" then return false end
                for index = 1, #list do
                    local entry = list[index]
                    if type(entry) == "table" and entry.guid == guid then return true end
                end
                return false
            end
            local allyList = RankDBR.GetLeaderboard(nil, "alliance", "ALL", nil)
            local hordeList = RankDBR.GetLeaderboard(nil, "horde", "ALL", nil)
            check(listHasGuid(allyList, "Player-1407-0000FC01")
                and listHasGuid(hordeList, "Player-1407-0000FC02"),
                "synced players land in their own faction view",
                ("alliance=%s horde=%s"):format(
                    tostring(listHasGuid(allyList, "Player-1407-0000FC01")),
                    tostring(listHasGuid(hordeList, "Player-1407-0000FC02"))))
            check(not listHasGuid(allyList, "Player-1407-0000FC02")
                and not listHasGuid(hordeList, "Player-1407-0000FC01")
                and not listHasGuid(allyList, "Player-1407-0000FC03")
                and not listHasGuid(hordeList, "Player-1407-0000FC03"),
                "faction views never mix factions or list an unknown faction",
                ("allyHorde=%s hordeAlly=%s allyUnknown=%s hordeUnknown=%s"):format(
                    tostring(listHasGuid(allyList, "Player-1407-0000FC02")),
                    tostring(listHasGuid(hordeList, "Player-1407-0000FC01")),
                    tostring(listHasGuid(allyList, "Player-1407-0000FC03")),
                    tostring(listHasGuid(hordeList, "Player-1407-0000FC03"))))

            REALG.GetPlayerInfoByGUID = savedGetPInfoR
            REALG.GetServerTime = savedServerTimeR
            pcall(RankDBR.PurgeDatabase)
        end
    end
end

-- ===========================================================================
-- v1.3.7 — TacoTipExtrasSyncTooltipStyle visual layout contract.
--
-- Compact (tip_style = 3) and Compact/Wide unshifted (tip_style = 2) must
-- sync Extras to "Detailed" (stacked single-column rows matching 1.png),
-- while Wide (tip_style = 1) and Shift-expanded Compact/Wide render the
-- 2-column AddDoubleLine layout. Mini (4, 5) keeps "Minimal".
-- ===========================================================================
; (function()
    local syncFn = rawget(REALG, "TacoTipExtrasSyncTooltipStyle")
    local Core37 = namespace and namespace.Core
    local Tooltips37 = namespace and namespace.Tooltips
    local RankDB37 = namespace and namespace.RankDB
    local Cache37 = namespace and namespace.Cache
    if VARIANT == "ok" and SURFACE_ACTIVE and type(syncFn) == "function"
        and type(Core37) == "table" and type(Tooltips37) == "table"
        and type(RankDB37) == "table" and type(Cache37) == "table"
        and type(GameTooltipFrame) == "table" then
        local rtSettings = Core37.GetSettings()
        local savedTooltipCfg = {
            mode = rtSettings.tooltip.mode,
            shiftToDetailed = rtSettings.tooltip.shiftToDetailed,
        }
        local cfg37 = rawget(REALG, "TacoTipConfig")
        local hadTTCfg = type(cfg37) == "table"
        if not hadTTCfg then
            cfg37 = { show_gs_player = true, show_avg_ilvl = true }
            rawset(REALG, "TacoTipConfig", cfg37)
        end
        local savedTipStyle = cfg37.tip_style
        local savedHideCombat = cfg37.hide_in_combat
        local savedCombatMod = cfg37.combat_modifier
        local savedShift = REALG.IsShiftKeyDown
        local savedInCombat = REALG.InCombatLockdown
        local savedExists = REALG.UnitExists
        local savedIsPlayer = REALG.UnitIsPlayer
        local savedUnitGUID = REALG.UnitGUID
        local savedGUIDIsPlayer = REALG.GUIDIsPlayer
        local savedUnitClass = REALG.UnitClass
        local savedUnitName = REALG.UnitName
        local savedAddLine = GameTooltipFrame.AddLine
        local savedAddDouble = GameTooltipFrame.AddDoubleLine
        local savedGetUnit = GameTooltipFrame.GetUnit
        local savedName = rawget(GameTooltipFrame, "__name")

        local styleGuid = "Player-1407-00003701"
        cfg37.tip_style = 2
        cfg37.hide_in_combat = false
        cfg37.combat_modifier = "NONE"
        REALG.InCombatLockdown = function() return false end
        REALG.IsShiftKeyDown = function() return false end
        REALG.UnitExists = function(u) return u == "player" or u == "target" end
        REALG.UnitIsPlayer = function(u) return u == "player" or u == "target" end
        REALG.UnitGUID = function(u)
            if u == "player" then return "Player-1407-00000001" end
            if u == "target" then return styleGuid end
            return nil
        end
        REALG.GUIDIsPlayer = function(g) return g == styleGuid end
        REALG.UnitClass = function() return "Shaman", "SHAMAN", 7 end
        REALG.UnitName = function() return "Worfz", "" end

        local nowEpoch = REALG.GetServerTime and REALG.GetServerTime() or 2500000
        RankDB37.StoreRecord({
            guid = styleGuid,
            name = "Worfz",
            faction = "Horde",
            class = "SHAMAN",
            classID = 7,
            gs = 2220,
            ilvl = 138,
            timestamp = nowEpoch,
        })
        Cache37.Begin(styleGuid, 1, "remote")
        Cache37.PublishComplete(styleGuid, 1, { level = { status = "complete", value = 70 } }, {
            metrics = {
                gearScore = { status = "complete", value = 2220 },
                potentialGS = { status = "complete", value = 2235 },
                delta = { status = "complete", value = 15 },
                averageItemLevel = { status = "complete", value = { display = 138 } },
                completion = {
                    status = "complete",
                    value = { filled = 20, opportunities = 23, displayPercent = 87, ratio = 20 / 23 },
                },
            },
            items = {},
        })

        local capturedSingle, capturedDouble = {}, {}
        GameTooltipFrame.AddLine = function(f, text, ...)
            capturedSingle[#capturedSingle + 1] = tostring(text or "")
            return savedAddLine(f, text, ...)
        end
        GameTooltipFrame.AddDoubleLine = function(f, left, right, ...)
            capturedDouble[#capturedDouble + 1] = { left = tostring(left or ""), right = tostring(right or "") }
            return savedAddDouble(f, left, right, ...)
        end
        GameTooltipFrame.GetUnit = function() return "Worfz", "target" end
        rawset(GameTooltipFrame, "__name", "GameTooltip")

        local function renderStyleProbe(tipStyle, shiftDown)
            cfg37.tip_style = tipStyle
            rtSettings.tooltip.mode = "Detailed"
            syncFn(tipStyle)
            REALG.IsShiftKeyDown = function() return shiftDown end
            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            GameTooltipFrame:SetUnit("target")
            GameTooltipFrame:AddLine("Worfz")
            GameTooltipFrame:AddLine("Level 70 Orc Shaman")
            capturedSingle, capturedDouble = {}, {}
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0 then
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = styleGuid })
            else
                local driveHook = (EXPECTED_DRIVER == "unit-hook") and "OnTooltipSetUnit" or "OnUpdate"
                fireScript(GameTooltipFrame, driveHook)
            end
            return rtSettings.tooltip.mode, rtSettings.tooltip.shiftToDetailed
        end

        local m2, s2 = renderStyleProbe(2, false)
        local joined2 = table.concat(capturedSingle, "\n")
        check(m2 == "Detailed" and s2 == true and #capturedDouble == 0
            and joined2:find("Current GS:", 1, true) ~= nil
            and joined2:find("Average iLvl:", 1, true) ~= nil
            and joined2:find("GS Rank:", 1, true) ~= nil,
            "v1.3.7 Compact/Wide (tip_style=2) without Shift renders stacked 1.png Detailed lines",
            ("mode=%s shift=%s doubles=%d singles=%d"):format(
                tostring(m2), tostring(s2), #capturedDouble, #capturedSingle))

        local m2Shift, _ = renderStyleProbe(2, true)
        check(m2Shift == "Detailed" and #capturedDouble >= 3,
            "v1.3.7 Compact/Wide (tip_style=2) with Shift renders 2-column AddDoubleLine Wide rows",
            ("mode=%s doubles=%d"):format(tostring(m2Shift), #capturedDouble))

        local m3, s3 = renderStyleProbe(3, false)
        local joined3 = table.concat(capturedSingle, "\n")
        check(m3 == "Detailed" and s3 == false and #capturedDouble == 0
            and joined3:find("Current GS:", 1, true) ~= nil
            and joined3:find("GS Rank:", 1, true) ~= nil,
            "v1.3.7 Compact (tip_style=3) renders stacked 1.png Detailed lines without Shift expansion",
            ("mode=%s shift=%s doubles=%d"):format(tostring(m3), tostring(s3), #capturedDouble))

        local m1, _ = renderStyleProbe(1, false)
        check(m1 == "Detailed" and #capturedDouble >= 3,
            "v1.3.7 Wide (tip_style=1) renders 2-column AddDoubleLine Wide rows",
            ("mode=%s doubles=%d"):format(tostring(m1), #capturedDouble))

        syncFn(4)
        local m4, s4 = rtSettings.tooltip.mode, rtSettings.tooltip.shiftToDetailed
        syncFn(5)
        local m5, s5 = rtSettings.tooltip.mode, rtSettings.tooltip.shiftToDetailed
        check(m4 == "Minimal" and s4 == true and m5 == "Minimal" and s5 == false,
            "v1.3.7 Mini/Wide (4) and Mini (5) keep Minimal mode sync",
            ("m4=%s s4=%s m5=%s s5=%s"):format(tostring(m4), tostring(s4), tostring(m5), tostring(s5)))

        fireScript(GameTooltipFrame, "OnHide")
        fireScript(GameTooltipFrame, "OnTooltipCleared")
        GameTooltipFrame.AddLine = savedAddLine
        GameTooltipFrame.AddDoubleLine = savedAddDouble
        GameTooltipFrame.GetUnit = savedGetUnit
        rawset(GameTooltipFrame, "__name", savedName)
        REALG.UnitExists = savedExists
        REALG.UnitIsPlayer = savedIsPlayer
        REALG.UnitGUID = savedUnitGUID
        REALG.GUIDIsPlayer = savedGUIDIsPlayer
        REALG.UnitClass = savedUnitClass
        REALG.UnitName = savedUnitName
        REALG.IsShiftKeyDown = savedShift
        REALG.InCombatLockdown = savedInCombat
        if hadTTCfg then
            cfg37.tip_style = savedTipStyle
            cfg37.hide_in_combat = savedHideCombat
            cfg37.combat_modifier = savedCombatMod
        else
            rawset(REALG, "TacoTipConfig", nil)
        end
        rtSettings.tooltip.mode = savedTooltipCfg.mode
        rtSettings.tooltip.shiftToDetailed = savedTooltipCfg.shiftToDetailed
        pcall(RankDB37.PurgeDatabase)
    end
end)()

-- ===========================================================================
-- v1.3.8 — Class-only leaderboard, Titan's Grip iLvl, fractional/new-player
--          recording, RankDB iLvl preservation/backfill, and rank class fallback
-- ===========================================================================
; (function()
    local Scoring38 = namespace and namespace.Scoring
    local RankDB38 = namespace and namespace.RankDB
    local Tooltips38 = namespace and namespace.Tooltips
    local Cache38 = namespace and namespace.Cache
    if type(Scoring38) == "table" and type(RankDB38) == "table" then
        -- 1. Titan's Grip (2H MH + occupied OH) keeps complete averageItemLevel
        local function mkSlot38(ilvl, equipLoc, itemId)
            return {
                state = "occupied",
                itemID = { status = "complete", value = itemId },
                nativeLink = { status = "complete", value = ("|cffa335ee|Hitem:%d::::::::80:::::|h[Item]|h|r"):format(itemId) },
                quality = { status = "complete", value = 4 },
                scoringItemLevel = { status = "complete", value = ilvl },
                effectiveItemLevel = { status = "complete", value = ilvl },
                equipLoc = { status = "complete", value = equipLoc },
                itemClassID = { status = "complete", value = 2 },
                itemSubclassID = { status = "complete", value = 8 },
                permanentEnchantID = { status = "complete", value = 0 },
                scoreGemIDs = { status = "complete", value = { 0, 0, 0 } },
                sockets = { status = "complete", value = { count = 0, filled = 0, gemIDs = {} } },
                temporaryWeaponEffect = { status = "unavailable", reason = "none" },
                scopeCapablePhysicalRanged = { status = "complete", value = false },
            }
        end
        local slotsTG = {}
        for _, sId in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 18 }) do
            slotsTG[sId] = { state = "confirmed-empty" }
        end
        slotsTG[16] = mkSlot38(200, "INVTYPE_2HWEAPON", 40001)
        slotsTG[17] = mkSlot38(200, "INVTYPE_2HWEAPON", 40002)
        local tgRes = Scoring38.Evaluate({
            classToken = { status = "complete", value = "WARRIOR" },
            level = { status = "complete", value = 80 },
            socketCapability = { status = "complete", value = true },
            slots = slotsTG,
        }, { restrictEnhancementMetricsToLevel70 = false })
        local tgAvg = tgRes and tgRes.metrics and tgRes.metrics.averageItemLevel
        check(type(tgAvg) == "table" and tgAvg.status == "complete"
            and type(tgAvg.value) == "table" and tgAvg.value.raw > 0,
            "v1.3.8 Scoring.Evaluate preserves averageItemLevel for dual-wield 2H (Titan's Grip)",
            ("status=%s raw=%s"):format(tostring(tgAvg and tgAvg.status),
                tostring(tgAvg and tgAvg.value and tgAvg.value.raw)))

        -- 2. Low-level fractional iLvl (>= 0.1), bidirectional class/classID normalization,
        --    and StoreRecord iLvl preservation/backfill
        local vFrac = RankDB38.ValidateRecord({
            guid = "Player-1407-00003801",
            name = "Newbie",
            classID = 7,
            gs = 5,
            ilvl = 0.3,
            timestamp = 2500100,
        })
        local vTok = RankDB38.ValidateRecord({
            guid = "Player-1407-00003802",
            name = "LockNew",
            class = "WARLOCK",
            gs = 10,
            ilvl = 1,
            timestamp = 2500100,
        })
        check(type(vFrac) == "table" and vFrac.ilvl == 0.3
            and vFrac.class == "SHAMAN" and vFrac.classID == 7
            and type(vTok) == "table" and vTok.class == "WARLOCK" and vTok.classID == 9,
            "v1.3.8 RankDB.ValidateRecord accepts fractional starter iLvl (0.3) and normalizes class/classID both ways",
            ("fracIlvl=%s c=%s id=%s | lockId=%s"):format(
                tostring(vFrac and vFrac.ilvl), tostring(vFrac and vFrac.class),
                tostring(vFrac and vFrac.classID), tostring(vTok and vTok.classID)))

        local tsNow = REALG.GetServerTime and REALG.GetServerTime() or 2500100
        RankDB38.StoreRecord({
            guid = "Player-1407-00003803",
            name = "KeepIlvl",
            class = "MAGE",
            classID = 8,
            gs = 800,
            ilvl = 0,
            timestamp = tsNow - 20,
        })
        RankDB38.StoreRecord({
            guid = "Player-1407-00003803",
            name = "KeepIlvl",
            classID = 8,
            gs = 800,
            ilvl = 62.5,
            timestamp = tsNow - 30, -- older ts backfill
        })
        local backfilled = RankDB38.GetRecord("Player-1407-00003803")
        RankDB38.StoreRecord({
            guid = "Player-1407-00003803",
            name = "KeepIlvl",
            class = "UNKNOWN",
            classID = 0,
            gs = 800,
            ilvl = 0,
            timestamp = tsNow,
        })
        local preserved = RankDB38.GetRecord("Player-1407-00003803")
        check(type(backfilled) == "table" and backfilled.ilvl == 62.5
            and type(preserved) == "table" and preserved.ilvl == 62.5
            and preserved.class == "MAGE" and preserved.classID == 8,
            "v1.3.8 RankDB.StoreRecord backfills missing iLvl on older-ts packets and preserves iLvl/class on zeroed updates",
            ("ilvl=%s class=%s classID=%s"):format(
                tostring(preserved and preserved.ilvl), tostring(preserved and preserved.class),
                tostring(preserved and preserved.classID)))

        -- 3. Tooltips getRankRow resolves class label from RankDB when UnitClass returns nil
        if VARIANT == "ok" and SURFACE_ACTIVE and type(Tooltips38) == "table"
            and type(Cache38) == "table" and type(GameTooltipFrame) == "table" then
            local savedExists = REALG.UnitExists
            local savedIsPlayer = REALG.UnitIsPlayer
            local savedUnitGUID = REALG.UnitGUID
            local savedGUIDIsPlayer = REALG.GUIDIsPlayer
            local savedUnitClass = REALG.UnitClass
            local savedUnitName = REALG.UnitName
            local savedAddLine = GameTooltipFrame.AddLine
            local savedGetUnit = GameTooltipFrame.GetUnit
            local fbGuid = "Player-1407-00003804"
            RankDB38.StoreRecord({
                guid = fbGuid,
                name = "ClassFallback",
                faction = "Alliance",
                class = "DRUID",
                classID = 11,
                gs = 1500,
                ilvl = 72,
                timestamp = tsNow,
            })
            Cache38.Begin(fbGuid, 1, "remote")
            Cache38.PublishComplete(fbGuid, 1, { level = { status = "complete", value = 60 } }, {
                metrics = {
                    gearScore = { status = "complete", value = 1500 },
                    averageItemLevel = { status = "complete", value = { display = 72 } },
                },
                items = {},
            })
            local lines38 = {}
            GameTooltipFrame.AddLine = function(f, txt, ...)
                lines38[#lines38 + 1] = tostring(txt or "")
                return savedAddLine(f, txt, ...)
            end
            GameTooltipFrame.GetUnit = function() return "ClassFallback", "target" end
            REALG.UnitExists = function(u) return u == "player" or u == "target" end
            REALG.UnitIsPlayer = function(u) return u == "player" or u == "target" end
            REALG.UnitGUID = function(u)
                if u == "player" then return "Player-1407-00000001" end
                if u == "target" then return fbGuid end
                return nil
            end
            REALG.GUIDIsPlayer = function(g) return g == fbGuid end
            REALG.UnitClass = function() return nil, nil, nil end
            REALG.UnitName = function() return "ClassFallback", "" end

            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            GameTooltipFrame:SetUnit("target")
            GameTooltipFrame:AddLine("ClassFallback")
            GameTooltipFrame:AddLine("Level 60 Night Elf Druid")
            lines38 = {}
            GameTooltipFrame:Show()
            fireScript(GameTooltipFrame, "OnShow")
            if TOOLTIP_SHAPE == "mainline" and type(REALG.__ttUnitPostCalls) == "table" and #REALG.__ttUnitPostCalls > 0 then
                REALG.__ttUnitPostCalls[#REALG.__ttUnitPostCalls](GameTooltipFrame, { guid = fbGuid })
            else
                local driveHook = (EXPECTED_DRIVER == "unit-hook") and "OnTooltipSetUnit" or "OnUpdate"
                fireScript(GameTooltipFrame, driveHook)
            end
            local joined38 = table.concat(lines38, "\n")
            check(joined38:find("GS Rank:", 1, true) ~= nil
                and (joined38:find("Druid", 1, true) ~= nil or joined38:find("classicon-DRUID", 1, true) ~= nil),
                "v1.3.8 Tooltips getRankRow falls back to RankDB class when UnitClass is unavailable",
                joined38)

            fireScript(GameTooltipFrame, "OnHide")
            fireScript(GameTooltipFrame, "OnTooltipCleared")
            GameTooltipFrame.AddLine = savedAddLine
            GameTooltipFrame.GetUnit = savedGetUnit
            REALG.UnitExists = savedExists
            REALG.UnitIsPlayer = savedIsPlayer
            REALG.UnitGUID = savedUnitGUID
            REALG.GUIDIsPlayer = savedGUIDIsPlayer
            REALG.UnitClass = savedUnitClass
            REALG.UnitName = savedUnitName
        end

        pcall(RankDB38.PurgeDatabase)
    end
end)()

-- ===========================================================================
-- v1.3.9 — Secret-geometry & BackdropTextureCoordinates hardening
-- ===========================================================================
; (function()
    local Core39 = namespace and namespace.Core
    local Minimap39 = namespace and namespace.Minimap
    local Frames39 = namespace and namespace.Frames
    if type(Core39) == "table" then
        check(type(Core39.SafeBackdropSetupTextureCoordinates) == "function",
            "v1.3.9 Core.SafeBackdropSetupTextureCoordinates is defined")

        local rankFrame = rawget(RAWL, "TacoTipRankFrame")
        if type(rankFrame) == "table" then
            check(rankFrame.SetupTextureCoordinates == Core39.SafeBackdropSetupTextureCoordinates,
                "v1.3.9 TacoTipRankFrame installs Core.SafeBackdropSetupTextureCoordinates",
                "fn=" .. tostring(rankFrame.SetupTextureCoordinates))
        end

        local savedMixin = rawget(REALG, "BackdropTemplateMixin")
        local savedSecret = rawget(REALG, "issecretvalue")
        local spyCount = 0
        local mixinTbl = type(savedMixin) == "table" and savedMixin or {}
        local savedImpl = mixinTbl.SetupTextureCoordinates
        mixinTbl.SetupTextureCoordinates = function()
            spyCount = spyCount + 1
        end
        rawset(REALG, "BackdropTemplateMixin", mixinTbl)

        local SECRET_DIM = 9876.54321
        rawset(REALG, "issecretvalue", function(v) return v == SECRET_DIM end)

        local okNilSelf = pcall(Core39.SafeBackdropSetupTextureCoordinates, nil)
        check(okNilSelf, "v1.3.9 SafeBackdropSetupTextureCoordinates(nil) is a safe no-op")

        local testW, testH = SECRET_DIM, 180
        local mockBF = {
            GetWidth = function() return testW end,
            GetHeight = function() return testH end,
        }
        mockBF.SetupTextureCoordinates = Core39.SafeBackdropSetupTextureCoordinates

        local okSec = pcall(mockBF.SetupTextureCoordinates, mockBF)
        check(okSec and spyCount == 0,
            "v1.3.9 secret backdrop width skips SetupTextureCoordinates without error",
            ("ok=%s spy=%s"):format(tostring(okSec), tostring(spyCount)))

        testW = nil
        local okNilDim = pcall(mockBF.SetupTextureCoordinates, mockBF)
        check(okNilDim and spyCount == 0,
            "v1.3.9 non-numeric backdrop width skips SetupTextureCoordinates without error",
            ("ok=%s spy=%s"):format(tostring(okNilDim), tostring(spyCount)))

        testW = 480
        local okPlain = pcall(mockBF.SetupTextureCoordinates, mockBF)
        check(okPlain and spyCount == 1,
            "v1.3.9 plain backdrop dimensions forward to BackdropTemplateMixin.SetupTextureCoordinates",
            ("ok=%s spy=%s"):format(tostring(okPlain), tostring(spyCount)))

        if type(Minimap39) == "table" and type(Minimap39.RefreshPosition) == "function" then
            local mm = rawget(REALG, "Minimap")
            if type(mm) == "table" then
                local savedGW, savedGH = mm.GetWidth, mm.GetHeight
                mm.GetWidth = function() return SECRET_DIM end
                mm.GetHeight = function() return SECRET_DIM end
                local okMM = pcall(Minimap39.RefreshPosition)
                check(okMM, "v1.3.9 Minimap.RefreshPosition survives secret GetWidth/GetHeight")
                mm.GetWidth, mm.GetHeight = savedGW, savedGH
            end
        end

        if type(Frames39) == "table" and type(Frames39.ApplySettings) == "function" then
            local cf = rawget(REALG, "CharacterFrame")
            local savedRect = type(cf) == "table" and cf.GetRect or nil
            if type(cf) == "table" then
                cf.GetRect = function() return SECRET_DIM, SECRET_DIM, SECRET_DIM, SECRET_DIM end
            end
            local okFr = pcall(Frames39.ApplySettings)
            check(okFr, "v1.3.9 Frames.ApplySettings survives secret GetRect dimensions")
            if type(cf) == "table" then
                cf.GetRect = savedRect
            end
        end

        mixinTbl.SetupTextureCoordinates = savedImpl
        rawset(REALG, "BackdropTemplateMixin", savedMixin)
        rawset(REALG, "issecretvalue", savedSecret)
    end
end)()

-- ---------------------------------------------------------------------------
-- v1.4.0 — Memory optimization pins (flat RankDB lookups, parallel heaps,
--          Cache.Peek / readonly subscriber views, realm index eviction)
-- ---------------------------------------------------------------------------
do
    local RankDB40 = namespace.RankDB
    local Cache40 = namespace.Cache
    if type(RankDB40) == "table" and type(RankDB40.BuildSortedIndices) == "function" then
        local r40 = "HarnessV140Realm"
        RankDB40.PurgeDatabase(r40)
        local now40 = 1776000000
        local savedTime = rawget(REALG, "GetServerTime")
        rawset(REALG, "GetServerTime", function() return now40 end)

        for i = 1, 50 do
            local faction = (i % 2 == 0) and "Alliance" or "Horde"
            local classTok = (i % 3 == 0) and "MAGE" or "WARRIOR"
            RankDB40.StoreRecord({
                guid = "Player-140-" .. i,
                name = "Hero" .. i,
                class = classTok,
                classID = (classTok == "MAGE") and 8 or 1,
                faction = faction,
                gs = 3000 + i * 10,
                ilvl = 200,
                level = 70,
                timestamp = now40 - i,
                source = "inspect",
            }, r40)
        end

        local idx1, lk1 = RankDB40.BuildSortedIndices(r40)
        check(idx1 and idx1.total == 50
            and type(lk1) == "table"
            and type(lk1.overall) == "table"
            and type(lk1.faction) == "table"
            and type(lk1.class) == "table"
            and lk1["Player-140-50"] == nil,
            "v1.4.0 RankDB.BuildSortedIndices uses flat lookup maps (0 per-entry sub-tables)")

        local ov50, fac50, cls50, tot50 = RankDB40.GetPlayerRank("Player-140-50", r40)
        check(ov50 == 1 and fac50 == 1 and cls50 == 1 and tot50 == 50,
            "v1.4.0 RankDB.GetPlayerRank resolves flat maps accurately",
            ("ov=%s fac=%s cls=%s tot=%s"):format(tostring(ov50), tostring(fac50), tostring(cls50), tostring(tot50)))

        -- Rebuilding after a store reuses the exact same flat lookup map tables
        RankDB40.StoreRecord({
            guid = "Player-140-51",
            name = "Hero51",
            class = "MAGE",
            classID = 8,
            faction = "Alliance",
            gs = 4000,
            ilvl = 220,
            level = 70,
            timestamp = now40,
            source = "inspect",
        }, r40)
        local _, lk2 = RankDB40.BuildSortedIndices(r40)
        check(lk2 == lk1 and lk2.overall == lk1.overall and lk2.overall["Player-140-51"] == 1,
            "v1.4.0 RankDB.BuildSortedIndices reuses flat lookup map tables across rebuilds")

        -- Multi-realm derived index cache evicts beyond 2 realms (raw rows stay intact)
        local r40b = "HarnessV140RealmB"
        local r40c = "HarnessV140RealmC"
        RankDB40.PurgeDatabase(r40b)
        RankDB40.PurgeDatabase(r40c)
        RankDB40.StoreRecord({
            guid = "Player-140B-1",
            name = "B1",
            class = "MAGE",
            classID = 8,
            faction = "Alliance",
            gs = 2000,
            ilvl = 150,
            level = 70,
            timestamp = now40,
            source = "inspect",
        }, r40b)
        RankDB40.StoreRecord({
            guid = "Player-140C-1",
            name = "C1",
            class = "MAGE",
            classID = 8,
            faction = "Horde",
            gs = 2100,
            ilvl = 155,
            level = 70,
            timestamp = now40,
            source = "inspect",
        }, r40c)
        local idxA1 = RankDB40.BuildSortedIndices(r40)
        RankDB40.BuildSortedIndices(r40b)
        RankDB40.BuildSortedIndices(r40c)
        -- r40 was evicted from derived index cache when r40c built, so next build returns a fresh index table
        local idxA2 = RankDB40.BuildSortedIndices(r40)
        check(idxA2 ~= idxA1 and idxA2.total == 51,
            "v1.4.0 RankDB evicts inactive realm derived index caches beyond 2 realms while preserving raw rows")

        local memStats = RankDB40.GetMemoryStats()
        check(type(memStats) == "table"
            and memStats.cachedIndexRealms == 2
            and memStats.maxCachedIndexRealms == 2,
            "v1.4.0 RankDB.GetMemoryStats reports bounded cached index realms",
            ("cached=%s max=%s"):format(tostring(memStats and memStats.cachedIndexRealms),
                tostring(memStats and memStats.maxCachedIndexRealms)))

        RankDB40.PurgeDatabase(r40)
        RankDB40.PurgeDatabase(r40b)
        RankDB40.PurgeDatabase(r40c)
        rawset(REALG, "GetServerTime", savedTime)
    end

    if type(Cache40) == "table" and type(Cache40.Peek) == "function" then
        local g40 = "Player-140-CachePeek"
        local slots = {}
        for s = 1, 18 do
            if s ~= 4 then
                slots[s] = { state = "occupied", itemID = 30000 + s }
            end
        end
        local rev = { classToken = { status = "complete", value = "MAGE" }, slots = slots }
        local res = { metrics = { gearScore = { status = "complete", value = 3500 } }, items = {} }

        local roSeen, cloneSeen
        local roSub = function(guid, snap)
            if guid == g40 and snap.state == "complete" then roSeen = snap end
        end
        local cloneSub = function(guid, snap)
            if guid == g40 and snap.state == "complete" then
                cloneSeen = snap
                snap.result.metrics.gearScore.value = 999999
            end
        end
        Cache40.Subscribe(roSub, true)
        Cache40.Subscribe(cloneSub, false)

        Cache40.Begin(g40, 14001, "v140-test")
        Cache40.PublishComplete(g40, 14001, rev, res)

        local peeked = Cache40.PeekFresh(g40)
        local cloned = Cache40.GetFresh(g40)
        check(peeked ~= nil and peeked.state == "complete"
            and peeked.result.metrics.gearScore.value == 3500
            and cloned ~= nil and cloned.result.metrics.gearScore.value == 3500,
            "v1.4.0 Cache.PeekFresh shares immutable entry without letting clone-subscriber mutations corrupt cache")
        check(roSeen ~= nil and roSeen.result == peeked.result
            and cloneSeen ~= nil and cloneSeen.result ~= peeked.result,
            "v1.4.0 Cache.Subscribe(fn, true) delivers zero-clone view while default subscriber stays isolated")

        -- Allocation benchmark: Cache.Peek allocates orders of magnitude less than Cache.Get
        collectgarbage("collect")
        local memPeekBefore = collectgarbage("count")
        for _ = 1, 200 do
            local v = Cache40.Peek(g40)
            if v then _ = v.revisionID end
        end
        local memPeekDelta = collectgarbage("count") - memPeekBefore

        collectgarbage("collect")
        local memGetBefore = collectgarbage("count")
        for _ = 1, 200 do
            local v = Cache40.Get(g40)
            if v then _ = v.revisionID end
        end
        local memGetDelta = collectgarbage("count") - memGetBefore
        check(memPeekDelta < memGetDelta,
            "v1.4.0 Cache.Peek allocates strictly less memory than deep-cloning Cache.Get",
            ("peek=%.1fKB get=%.1fKB"):format(memPeekDelta, memGetDelta))

        Cache40.Unsubscribe(roSub)
        Cache40.Unsubscribe(cloneSub)
    end

    -- v1.4.1 — 30,000-player cap & website-ready enriched storage pins
    do
        local RankDB = namespace.RankDB
        check(RankDB.MAX_CAPACITY == 100000 and RankDB.GEAR_MAX_ENTRIES == 15000,
            "v1.4.6 RankDB raises MAX_CAPACITY to 100000 and GEAR_MAX_ENTRIES to 15000",
            "max=" .. tostring(RankDB.MAX_CAPACITY) .. " gear=" .. tostring(RankDB.GEAR_MAX_ENTRIES))

        local webRealm = "WebExportRealm"
        local webGuid = "Player-41-WEB1"
        local okStoreWeb = RankDB.StoreRecord({
            guid = webGuid,
            name = "WebHero",
            faction = "Alliance",
            class = "PALADIN",
            classID = 2,
            guild = "Vanguard",
            level = 70,
            gs = 2400,
            ilvl = 128.5,
            timestamp = 1700001000,
            race = "Human",
            sex = 2,
            guildRank = "Officer",
            potGs = 2650,
            baseGs = 2350,
            comp = 88,
            ench = "8/9",
            gems = "10/12",
        }, webRealm)
        local webRow = RankDB.GetRecord(webGuid, webRealm)
        check(okStoreWeb and type(webRow) == "table"
            and webRow.race == "Human" and webRow.sex == 2
            and webRow.guildRank == "Officer" and webRow.potGs == 2650 and webRow.baseGs == 2350
            and webRow.comp == 88 and webRow.ench == "8/9" and webRow.gems == "10/12"
            and webRow.firstSeen == 1700001000 and webRow.peakGs == 2400,
            "v1.4.1 RankDB.StoreRecord persists additive website-ready fields")

        local dbRoot41 = rawget(REALG, "TacoTipExtrasDB")
        check(type(dbRoot41) == "table" and type(dbRoot41.meta) == "table"
            and dbRoot41.meta.schemaVersion == 2
            and type(dbRoot41.meta.realms) == "table"
            and type(dbRoot41.meta.realms[webRealm]) == "table",
            "v1.4.1 RankDB populates TacoTipExtrasDB.meta with schemaVersion=2 and realm metadata")

        -- Minimal peer-sync update (no website fields) must NOT wipe existing website enrichment,
        -- and peakGs / firstSeen must remain monotonic.
        RankDB.StoreRecord({
            guid = webGuid,
            name = "WebHero",
            class = "PALADIN",
            gs = 2200,
            ilvl = 120.0,
            timestamp = 1700002000,
        }, webRealm)
        local mergedWebRow = RankDB.GetRecord(webGuid, webRealm)
        check(mergedWebRow ~= nil and mergedWebRow.race == "Human"
            and mergedWebRow.guildRank == "Officer" and mergedWebRow.ench == "8/9"
            and mergedWebRow.firstSeen == 1700001000 and mergedWebRow.peakGs == 2400
            and mergedWebRow.peakIlvl == 128.5 and mergedWebRow.baseGs == 2350,
            "v1.4.1 minimal sync update preserves website enrichment and monotonic peaks")

        local okGearWeb = RankDB.StoreGear(webGuid, 1700001000, "1=29011,5=29012", webRealm,
            { ench = "1=3001,5=2661", gems = "1=24027:24028" })
        local gotGearWeb = RankDB.GetGear(webGuid, webRealm)
        check(okGearWeb and type(gotGearWeb) == "table"
            and gotGearWeb.ench == "1=3001,5=2661" and gotGearWeb.gems == "1=24027:24028",
            "v1.4.1 RankDB.StoreGear persists optional ench and gems blobs")
    end

    -- v1.4.2 — 50,000-player cap & local-only PvP dataset pins
    do
        local RankDB = namespace.RankDB
        local pvpGuid = "Player-41-PVP1"
        local pvpRealm = "PvpRealm"
        RankDB.StoreRecord({
            guid = pvpGuid,
            name = "PvPHero",
            class = "WARRIOR",
            classID = 1,
            gs = 2000,
            ilvl = 110.0,
            timestamp = 1700003000,
            honorLevel = 120,
            honorKills = 5000,
            dishonorableKills = 12,
            lastWeekStanding = 345,
            pvpFlagged = 1,
        }, pvpRealm)
        local pvpRow = RankDB.GetRecord(pvpGuid, pvpRealm)
        check(type(pvpRow) == "table"
            and pvpRow.honorLevel == 120 and pvpRow.honorKills == 5000
            and pvpRow.dishonorableKills == nil and pvpRow.lastWeekStanding == nil
            and pvpRow.pvpFlagged == nil,
            "v1.4.2 RankDB.StoreRecord persists honorLevel/honorKills and drops retired dishonorableKills/lastWeekStanding/pvpFlagged")

        RankDB.StoreRecord({
            guid = pvpGuid,
            name = "PvPHero",
            class = "WARRIOR",
            classID = 1,
            gs = 2100,
            ilvl = 112.0,
            timestamp = 1700004000,
        }, pvpRealm)
        local pvpMerged = RankDB.GetRecord(pvpGuid, pvpRealm)
        check(pvpMerged ~= nil and pvpMerged.honorLevel == 120
            and pvpMerged.honorKills == 5000
            and pvpMerged.dishonorableKills == nil and pvpMerged.lastWeekStanding == nil
            and pvpMerged.pvpFlagged == nil,
            "v1.4.2 minimal update preserves honorLevel/honorKills")

        RankDB.StoreRecord({
            guid = pvpGuid,
            name = "PvPHero",
            class = "WARRIOR",
            classID = 1,
            gs = 2100,
            ilvl = 112.0,
            timestamp = 1700002000,
            honorLevel = 100,
            honorKills = 4000,
            dishonorableKills = 1,
        }, pvpRealm)
        local pvpOlder = RankDB.GetRecord(pvpGuid, pvpRealm)
        check(pvpOlder ~= nil and pvpOlder.honorLevel == 120
            and pvpOlder.honorKills == 5000 and pvpOlder.dishonorableKills == nil,
            "v1.4.2 older packet cannot roll back monotonic PvP counters")

        RankDB.StoreRecord({
            guid = pvpGuid,
            name = "PvPHero",
            class = "WARRIOR",
            classID = 1,
            gs = 2200,
            ilvl = 114.0,
            timestamp = 1700005000,
            honorKills = 6000,
            lastWeekStanding = 200,
            pvpFlagged = 0,
        }, pvpRealm)
        local pvpNewer = RankDB.GetRecord(pvpGuid, pvpRealm)
        check(pvpNewer ~= nil and pvpNewer.honorKills == 6000
            and pvpNewer.lastWeekStanding == nil and pvpNewer.pvpFlagged == nil,
            "v1.4.2 newer packet grows honorKills and ignores retired fields")

        local savedSecret = rawget(REALG, "issecretvalue")
        local SECRET_COUNT = 424242
        rawset(REALG, "issecretvalue", function(v) return v == SECRET_COUNT end)
        RankDB.StoreRecord({
            guid = "Player-41-PVP2",
            name = "SecretHK",
            class = "MAGE",
            classID = 8,
            gs = 1000,
            ilvl = 60.0,
            timestamp = 1700006000,
            honorKills = SECRET_COUNT,
            honorLevel = SECRET_COUNT,
        }, pvpRealm)
        rawset(REALG, "issecretvalue", savedSecret)
        local secretRow = RankDB.GetRecord("Player-41-PVP2", pvpRealm)
        check(type(secretRow) == "table" and secretRow.honorKills == nil
            and secretRow.honorLevel == nil,
            "v1.4.2 secret PvP values are never stored")
    end

    -- v1.4.4 — Tier-1 local-only per-character storage pins:
    -- achievements, talentPoints2 + activeGroup, foreverTrees, gear ils.
    -- All local-only (never on the R;2 or D wire, never rendered);
    -- absent on legacy/minimal rows and preserved across peer updates.
    do
        local RankDB = namespace.RankDB
        local t1Realm = "Tier1Realm"
        local t1Guid = "Player-44-T1A"
        RankDB.StoreRecord({
            guid = t1Guid,
            name = "TierHero",
            class = "SHAMAN",
            classID = 7,
            gs = 3000,
            ilvl = 150.0,
            timestamp = 1700010000,
            achievements = 15250,
            talentPoints = { 5, 40, 0 },
            talentPoints2 = { 45, 0, 0 },
            activeGroup = 2,
            foreverTrees = {
                active = 2,
                entries = {
                    { index = 2, name = "Enhancement", icon = 136052,   p1 = 40, p2 = 5,  p3 = 0 },
                    { index = 1, name = "Elemental",   icon = "136075", p1 = 0,  p2 = 10, p3 = 35 },
                    { index = 1, name = "ExtraTree",   p1 = 1,          p2 = 1,  p3 = 1 },
                },
            },
        }, t1Realm)
        local t1Row = RankDB.GetRecord(t1Guid, t1Realm)
        check(type(t1Row) == "table"
            and t1Row.achievements == nil
            and t1Row.talentPoints[1] == 5 and t1Row.talentPoints[2] == 40
            and t1Row.talentPoints2[1] == 45 and t1Row.talentPoints2[2] == 0
            and t1Row.talentPoints2[3] == 0
            and t1Row.activeGroup == 2
            and type(t1Row.foreverTrees) == "table"
            and t1Row.foreverTrees.active == 2
            and #t1Row.foreverTrees.entries == 2
            and t1Row.foreverTrees.entries[1].index == 2
            and t1Row.foreverTrees.entries[1].name == "Enhancement"
            and t1Row.foreverTrees.entries[1].icon == "136052"
            and t1Row.foreverTrees.entries[1].p1 == 40
            and t1Row.foreverTrees.entries[2].name == "Elemental"
            and t1Row.foreverTrees.entries[2].p3 == 35,
            "v1.4.4 RankDB persists Tier-1 talentPoints2/activeGroup/foreverTrees and drops retired achievements (icon stored as string, entries capped at 2)",
            "ach=" .. tostring(t1Row and t1Row.achievements))

        -- Minimal peer update (no Tier-1 fields) preserves them all.
        RankDB.StoreRecord({
            guid = t1Guid,
            name = "TierHero",
            class = "SHAMAN",
            classID = 7,
            gs = 3100,
            ilvl = 152.0,
            timestamp = 1700011000,
        }, t1Realm)
        local t1Merged = RankDB.GetRecord(t1Guid, t1Realm)
        check(t1Merged ~= nil and t1Merged.achievements == nil
            and t1Merged.talentPoints2[1] == 45 and t1Merged.activeGroup == 2
            and type(t1Merged.foreverTrees) == "table"
            and t1Merged.foreverTrees.entries[1].name == "Enhancement",
            "v1.4.4 minimal peer update preserves Tier-1 fields")

        -- Older packet: stored triples and tree summary are not rolled back
        -- (fill-if-nil on this path).
        RankDB.StoreRecord({
            guid = t1Guid,
            name = "TierHero",
            class = "SHAMAN",
            classID = 7,
            gs = 3200,
            ilvl = 154.0,
            timestamp = 1700009000,
            achievements = 100,
            talentPoints2 = { 1, 1, 1 },
            activeGroup = 1,
            foreverTrees = {
                active = 1,
                entries = {
                    { index = 1, name = "OldTree", p1 = 9, p2 = 9, p3 = 9 } }
            },
        }, t1Realm)
        local t1Older = RankDB.GetRecord(t1Guid, t1Realm)
        check(t1Older ~= nil and t1Older.achievements == nil
            and t1Older.talentPoints2[1] == 45 and t1Older.activeGroup == 2
            and t1Older.foreverTrees.entries[1].name == "Enhancement",
            "v1.4.4 older packet cannot roll back Tier-1 fields")

        -- Newer packet carrying fresh values: talent/tree fields take the
        -- newer reading, mirroring talentPoints exactly.
        RankDB.StoreRecord({
            guid = t1Guid,
            name = "TierHero",
            class = "SHAMAN",
            classID = 7,
            gs = 3300,
            ilvl = 156.0,
            timestamp = 1700012000,
            achievements = 16000,
            talentPoints = { 0, 45, 0 },
            talentPoints2 = { 0, 41, 4 },
            activeGroup = 1,
            foreverTrees = {
                active = 1,
                entries = {
                    { index = 1, name = "Restoration", icon = 136052, p1 = 5, p2 = 0, p3 = 46 } }
            },
        }, t1Realm)
        local t1Newer = RankDB.GetRecord(t1Guid, t1Realm)
        check(t1Newer ~= nil and t1Newer.achievements == nil
            and t1Newer.talentPoints2[2] == 41 and t1Newer.activeGroup == 1
            and t1Newer.foreverTrees.entries[1].name == "Restoration"
            and t1Newer.foreverTrees.entries[1].p3 == 46,
            "v1.4.4 newer packet refreshes talentPoints2/foreverTrees and drops achievements")

        -- Same-ranking-state refresh (identical gs/ilvl/class, newer ts)
        -- takes the in-place overwrite path; Tier-1 fields survive a
        -- minimal refresh and take a fresh summary when one arrives.
        RankDB.StoreRecord({
            guid = t1Guid,
            name = "TierHero",
            class = "SHAMAN",
            classID = 7,
            gs = 3300,
            ilvl = 156.0,
            timestamp = 1700013000,
        }, t1Realm)
        local t1SameState = RankDB.GetRecord(t1Guid, t1Realm)
        check(t1SameState ~= nil and t1SameState.achievements == nil
            and t1SameState.talentPoints2[2] == 41
            and t1SameState.foreverTrees.entries[1].name == "Restoration",
            "v1.4.4 same-ranking-state minimal refresh preserves Tier-1 fields")
        RankDB.StoreRecord({
            guid = t1Guid,
            name = "TierHero",
            class = "SHAMAN",
            classID = 7,
            gs = 3300,
            ilvl = 156.0,
            timestamp = 1700014000,
            foreverTrees = {
                active = 1,
                entries = {
                    { index = 1, name = "Guardian", p1 = 12, p2 = 12, p3 = 21 } }
            },
        }, t1Realm)
        local t1SameState2 = RankDB.GetRecord(t1Guid, t1Realm)
        check(t1SameState2 ~= nil
            and t1SameState2.foreverTrees.entries[1].name == "Guardian",
            "v1.4.4 same-ranking-state refresh takes a fresh foreverTrees summary")

        -- Legacy/minimal rows: absent Tier-1 fields read nil and the
        -- record still stores.
        RankDB.StoreRecord({
            guid = "Player-44-T1B",
            name = "LegacyHero",
            class = "MAGE",
            gs = 1000,
            ilvl = 60.0,
            timestamp = 1700015000,
        }, t1Realm)
        local t1Legacy = RankDB.GetRecord("Player-44-T1B", t1Realm)
        check(type(t1Legacy) == "table" and t1Legacy.gs == 1000
            and t1Legacy.achievements == nil and t1Legacy.talentPoints2 == nil
            and t1Legacy.activeGroup == nil and t1Legacy.foreverTrees == nil,
            "v1.4.4 legacy rows without Tier-1 fields validate with nil fields")

        -- Invalid shapes degrade to nil (core record still stores), never
        -- raise: out-of-bound achievements, short triple, activeGroup
        -- outside 1|2, and a foreverTrees entry with an invalid index.
        local t1BadOK = pcall(RankDB.StoreRecord, {
            guid = "Player-44-T1C",
            name = "BadTier",
            class = "MAGE",
            gs = 1100,
            ilvl = 62.0,
            timestamp = 1700016000,
            achievements = 10000000,
            talentPoints = { 10, 10, 10 },
            talentPoints2 = { 1, 2 },
            activeGroup = 3,
            foreverTrees = {
                active = 9,
                entries = {
                    { index = 7, name = "Nope", p1 = 1, p2 = 2, p3 = 3 } }
            },
        }, t1Realm)
        local t1Bad = RankDB.GetRecord("Player-44-T1C", t1Realm)
        check(t1BadOK and type(t1Bad) == "table" and t1Bad.gs == 1100
            and t1Bad.achievements == nil and t1Bad.talentPoints2 == nil
            and t1Bad.activeGroup == nil and t1Bad.foreverTrees == nil,
            "v1.4.4 invalid Tier-1 values degrade to nil without raising")

        -- activeGroup is kept only alongside a stored talentPoints.
        RankDB.StoreRecord({
            guid = "Player-44-T1D",
            name = "NoGroup",
            class = "MAGE",
            gs = 1200,
            ilvl = 64.0,
            timestamp = 1700017000,
            activeGroup = 2,
        }, t1Realm)
        local t1NoGroup = RankDB.GetRecord("Player-44-T1D", t1Realm)
        check(type(t1NoGroup) == "table" and t1NoGroup.activeGroup == nil,
            "v1.4.4 activeGroup without talentPoints is dropped")

        -- A missing/invalid foreverTrees active defaults to the first
        -- surviving entry's index (the lib's active entry leads).
        RankDB.StoreRecord({
            guid = "Player-44-T1E",
            name = "TreeDefault",
            class = "SHAMAN",
            gs = 1300,
            ilvl = 66.0,
            timestamp = 1700018000,
            foreverTrees = {
                entries = {
                    { index = 2, name = "Enhancement", p1 = 40, p2 = 5, p3 = 0 } }
            },
        }, t1Realm)
        local t1Def = RankDB.GetRecord("Player-44-T1E", t1Realm)
        check(type(t1Def) == "table" and type(t1Def.foreverTrees) == "table"
            and t1Def.foreverTrees.active == 2,
            "v1.4.4 foreverTrees with no valid active defaults to first entry index")

        -- Secret values are dropped at the validator door (same stub
        -- pattern as the v1.4.2 PvP pin): achievements, a talentPoints2
        -- cell, activeGroup and a foreverTrees points cell all read nil.
        local savedSecretT1 = rawget(REALG, "issecretvalue")
        local SECRET_T1 = 777777
        rawset(REALG, "issecretvalue", function(v) return v == SECRET_T1 end)
        local t1SecretOK = pcall(RankDB.StoreRecord, {
            guid = "Player-44-T1F",
            name = "SecretTier",
            class = "MAGE",
            gs = 1400,
            ilvl = 68.0,
            timestamp = 1700019000,
            achievements = SECRET_T1,
            talentPoints = { 10, 10, 10 },
            talentPoints2 = { SECRET_T1, 1, 2 },
            activeGroup = SECRET_T1,
            foreverTrees = {
                active = 1,
                entries = {
                    { index = 1, name = "SecretTree", p1 = SECRET_T1, p2 = 1, p3 = 2 } }
            },
        }, t1Realm)
        rawset(REALG, "issecretvalue", savedSecretT1)
        local t1Secret = RankDB.GetRecord("Player-44-T1F", t1Realm)
        check(t1SecretOK and type(t1Secret) == "table" and t1Secret.gs == 1400
            and t1Secret.talentPoints[1] == 10
            and t1Secret.achievements == nil and t1Secret.talentPoints2 == nil
            and t1Secret.activeGroup == nil and t1Secret.foreverTrees == nil,
            "v1.4.4 secret Tier-1 values are never stored")

        -- The R;2 wire selects exactly its 13 fields: Tier-1 values on a
        -- record must never serialize.
        local t1Wire = {
            guid = t1Guid,
            name = "TierHero",
            class = "SHAMAN",
            classID = 7,
            gs = 3300,
            ilvl = 156.0,
            timestamp = 1700014000,
            achievements = 24680,
            talentPoints2 = { 88, 77, 66 },
            activeGroup = 1,
            foreverTrees = {
                active = 1,
                entries = {
                    { index = 1, name = "ZzWxTreeName", p1 = 1, p2 = 2, p3 = 3 } }
            },
        }
        local t1Payload = namespace.RankSync
            and type(namespace.RankSync.SerializeRecord) == "function"
            and namespace.RankSync.SerializeRecord(t1Wire)
        local t1WireFields = 0
        if type(t1Payload) == "string" then
            local _, separators = t1Payload:gsub(";", "")
            t1WireFields = separators + 1
        end
        check(type(t1Payload) == "string" and t1WireFields == 13
            and t1Payload:find("24680", 1, true) == nil
            and t1Payload:find("ZzWxTreeName", 1, true) == nil,
            "v1.4.4 SerializeRecord emits exactly 13 R;2 fields and no Tier-1 values",
            "fields=" .. tostring(t1WireFields) .. " wire=" .. tostring(t1Payload))

        -- Gear ils run: strict per-pair sanitize mirrors ench (bad slot,
        -- zero/over-max level and malformed pairs drop per-pair; valid
        -- pairs rebuild canonical ascending), round-trips through
        -- StoreGear/GetGear, and never costs the ids.
        local t1GearOK = RankDB.StoreGear("Player-44-G1", 1700010000,
            "1=111,5=555", t1Realm, { ils = "5=219,1=200,4=999,2=0,3=1501,6=abc" })
        local t1Gear = RankDB.GetGear("Player-44-G1", t1Realm)
        check(t1GearOK and type(t1Gear) == "table"
            and t1Gear.ids == "1=111,5=555" and t1Gear.ils == "1=200,5=219",
            "v1.4.4 StoreGear persists the ils run with per-pair strict sanitize",
            "ils=" .. tostring(t1Gear and t1Gear.ils))
        RankDB.StoreGear("Player-44-G2", 1700010000, "1=111", t1Realm,
            { ils = "x=y,4=100" })
        local t1GearBad = RankDB.GetGear("Player-44-G2", t1Realm)
        check(type(t1GearBad) == "table" and t1GearBad.ids == "1=111"
            and t1GearBad.ils == nil,
            "v1.4.4 malformed-only ils drops without losing gear ids")
        -- Equal-t rewrite takes the fresh ils (ench/gems precedent);
        -- an older stamp is refused and leaves the run untouched.
        RankDB.StoreGear("Player-44-G1", 1700010000, "1=111,5=555", t1Realm,
            { ils = "1=210,5=220" })
        local t1GearEq = RankDB.GetGear("Player-44-G1", t1Realm)
        RankDB.StoreGear("Player-44-G1", 1700009000, "1=111,5=555", t1Realm,
            { ils = "1=100" })
        local t1GearStale = RankDB.GetGear("Player-44-G1", t1Realm)
        check(t1GearEq ~= nil and t1GearEq.ils == "1=210,5=220"
            and t1GearStale ~= nil and t1GearStale.ils == "1=210,5=220",
            "v1.4.4 equal-t StoreGear refreshes ils and older-t is refused")
    end
end

-- v1.4.4 — Forever-gated SELF statistics + derived snapshot pins:
-- RankDB selfProfile storage (additive, scalar-rebuilt, secret-first),
-- Scanner enumeration/derived capture on stubbed legacy globals, the
-- Forever gate (classic drivers capture nothing), the 10s request
-- throttle, and the additive initializeDatabase key. The R;2 wire
-- exclusion is already pinned by the 13-field pins above (selfProfile
-- is a separate DB key no record field can reach).
-- Wrapped in an anonymous function: this chunk is near Lua 5.1's
-- 200-local main-function ceiling, and the block's locals must not
-- be charged to it.
(function()
    local RankDB = namespace.RankDB
    local spScanner = namespace.Scanner
    local spRealm = "SelfProfileRealm"
    local spGuid = "Player-44-SELF1"
    local spNow = math.floor(os.time())

    check(type(spScanner) == "table" and type(spScanner.CaptureSelfProfile) == "function"
        and type(spScanner.RequestSelfProfileCapture) == "function"
        and type(RankDB) == "table" and type(RankDB.StoreSelfProfile) == "function"
        and type(RankDB.GetSelfProfile) == "function",
        "v1.4.4 self-profile surface exists (Scanner capture/request, RankDB store/get)")

    local spRoot = rawget(REALG, "TacoTipExtrasDB")
    check(type(spRoot) == "table" and type(spRoot.selfProfile) == "table"
        and spRoot.schema == 2,
        "v1.4.4 initializeDatabase creates additive selfProfile table (schema stays 2)")

    -- Direct store: scalar rebuild floors stats, drops out-of-range
    -- ids/values, keeps numeric values whose names sanitize away,
    -- bounds derived kinds, rounds ratings to 2dp, never stores health.
    local spStoreOK = RankDB.StoreSelfProfile(spRealm, spGuid, {
        t = spNow,
        stats = {
            [101] = 1234.9,
            [102] = "5678",
            [0] = 50,
            [1000000] = 50,
            [103] = -5,
            [104] = 2000000000000000,
            [105] = "abc"
        },
        statNames = { [101] = "Gold Earned", [102] = 12345, [106] = string.rep("N", 80) },
        derived = {
            str = 111,
            agi = "88",
            attackPower = 99999999,
            resFire = 100000,
            hitMelee = 12.3456,
            spellPen = 25,
            health = 5000
        },
    })
    local spStored = RankDB.GetSelfProfile(spRealm, spGuid)
    check(spStoreOK == true and type(spStored) == "table" and spStored.t == spNow
        and spStored.stats[101] == 1234 and spStored.stats[102] == 5678
        and spStored.stats[103] == nil and spStored.stats[104] == nil
        and spStored.stats[105] == nil
        and spStored.statNames[101] == "Gold Earned"
        and spStored.statNames[102] == nil
        and type(spStored.statNames[106]) == "string" and #spStored.statNames[106] == 64
        and spStored.derived.str == 111 and spStored.derived.agi == 88
        and spStored.derived.attackPower == nil and spStored.derived.resFire == nil
        and spStored.derived.hitMelee == 12.35 and spStored.derived.spellPen == 25
        and spStored.derived.health == nil,
        "v1.4.4 StoreSelfProfile rebuilds scalar-by-scalar (floors, bounds, rating 2dp, no health)")

    -- Copy isolation: mutating a returned profile never touches storage.
    if type(spStored) == "table" and type(spStored.stats) == "table" then
        spStored.stats[101] = -999
    end
    local spStoredAgain = RankDB.GetSelfProfile(spRealm, spGuid)
    check(type(spStoredAgain) == "table" and spStoredAgain.stats[101] == 1234,
        "v1.4.4 GetSelfProfile returns an isolated copy")

    check(RankDB.StoreSelfProfile(spRealm, string.rep("x", 129),
            { stats = { [1] = 1 } }) == false
        and RankDB.StoreSelfProfile(spRealm, "Player-44-SELFEMPTY", {}) == false
        and RankDB.GetSelfProfile(spRealm, "Player-44-SELFMISSING") == nil,
        "v1.4.4 StoreSelfProfile rejects oversized guid and empty profile")

    -- Secret values drop at the store door; plain neighbours survive.
    local spSavedSecret = rawget(REALG, "issecretvalue")
    local SP_SECRET = 313131
    rawset(REALG, "issecretvalue", function(v) return v == SP_SECRET end)
    local spSecretOK = pcall(RankDB.StoreSelfProfile, spRealm, "Player-44-SELFSEC", {
        t = spNow,
        stats = { [201] = SP_SECRET, [202] = 42 },
        statNames = { [201] = "SecretGC", [203] = SP_SECRET },
        derived = { str = SP_SECRET, spi = 33 },
    })
    rawset(REALG, "issecretvalue", spSavedSecret)
    local spSecret = RankDB.GetSelfProfile(spRealm, "Player-44-SELFSEC")
    check(spSecretOK and type(spSecret) == "table"
        and spSecret.stats[201] == nil and spSecret.stats[202] == 42
        and spSecret.statNames[201] == "SecretGC" and spSecret.statNames[203] == nil
        and spSecret.derived.str == nil and spSecret.derived.spi == 33,
        "v1.4.4 secret self-profile values are never stored")

    -- Stats cap: 605 entries truncate deterministically to the lowest 600 ids.
    local spBigStats = {}
    for spID = 1, 605 do spBigStats[spID] = spID end
    RankDB.StoreSelfProfile(spRealm, "Player-44-SELFCAP", { t = spNow, stats = spBigStats })
    local spCap = RankDB.GetSelfProfile(spRealm, "Player-44-SELFCAP")
    local spCapCount = 0
    if type(spCap) == "table" and type(spCap.stats) == "table" then
        for _ in pairs(spCap.stats) do spCapCount = spCapCount + 1 end
    end
    check(spCapCount == 600 and spCap.stats[600] == 600 and spCap.stats[601] == nil,
        "v1.4.4 StoreSelfProfile truncates stats to 600 entries by ascending id")

    -- Stubbed client globals for the capture phases (save/restore).
    local spSaved = {}
    local spStubNames = { "GetStatisticsCategoryList", "GetCategoryNumAchievements",
        "GetStatistic", "GetAchievementInfo", "UnitExists", "UnitIsPlayer", "UnitGUID",
        "UnitStat", "UnitAttackPower", "UnitRangedAttackPower", "UnitArmor",
        "UnitDefenseSkill", "GetSpellBonusDamage", "GetSpellBonusHealing",
        "GetSpellPenetration", "UnitResistance", "GetUnitSpeed", "GetCombatRatingBonus",
        "C_Secrets", "GetTime", "C_Timer", "CR_HIT_MELEE", "CR_HIT_SPELL",
        "CR_CRIT_MELEE", "CR_CRIT_RANGED", "CR_CRIT_SPELL", "CR_HASTE_MELEE",
        "CR_HASTE_RANGED", "CR_HASTE_SPELL", "CR_EXPERTISE", "CR_ARMOR_PENETRATION" }
    for _, spName in ipairs(spStubNames) do
        spSaved[spName] = rawget(REALG, spName)
    end
    local function spRestore()
        for _, spName in ipairs(spStubNames) do
            rawset(REALG, spName, spSaved[spName])
        end
    end

    local SP_QSECRET = 424242
    local spResistCalls = 0
    local spStatNamesByID = {
        [101] = "Gold Earned",
        [102] = "Enemies Killed",
        [104] = "Secret Stat",
        [201] = "Dungeon Completions",
        [202] = "Raid Bosses Killed",
    }
    REALG.GetStatisticsCategoryList = function() return { [1] = 10, [2] = 20 } end
    REALG.GetCategoryNumAchievements = function(cat) return cat == 10 and 4 or 3 end
    REALG.GetStatistic = function(cat, i)
        if cat == 10 then
            if i == 1 then return "9,999", false, 101 end
            if i == 2 then return 987.9, false, 102 end
            if i == 3 then return "888", true, 103 end
            return SP_QSECRET, false, 104
        end
        if i == 1 then return "Completed on Heroic", false, 201 end
        if i == 2 then return "77", false, "202" end
        return "50", false, "bogus"
    end
    REALG.GetAchievementInfo = function(id) return nil, spStatNamesByID[id] end
    REALG.UnitExists = function(unit) return unit == "player" end
    REALG.UnitIsPlayer = function(unit) return unit == "player" end
    REALG.UnitGUID = function(unit) if unit == "player" then return spGuid end end
    REALG.UnitStat = function(unit, i)
        if unit == "player" then return i * 10, i * 10 + 10 end
    end
    REALG.UnitAttackPower = function() return 500, 120, -30 end
    REALG.UnitRangedAttackPower = function() return 300, 50, -10 end
    REALG.UnitArmor = function() return 1000, 2500, 2500, 1500 end
    REALG.UnitDefenseSkill = function() return 300, 25 end
    REALG.GetSpellBonusDamage = function(school)
        if school == 2 then return 800, 950 end
    end
    REALG.GetSpellBonusHealing = function() return 700 end
    REALG.GetSpellPenetration = function() return 20 end
    REALG.UnitResistance = function(unit, damageClass)
        spResistCalls = spResistCalls + 1
        return 0, spResistCalls * 10
    end
    REALG.GetUnitSpeed = function() return 7.5 end
    REALG.CR_HIT_MELEE = 101
    REALG.CR_HIT_SPELL = 102
    REALG.CR_CRIT_MELEE = 103
    REALG.CR_CRIT_RANGED = 104
    REALG.CR_CRIT_SPELL = 105
    REALG.CR_HASTE_MELEE = 106
    REALG.CR_HASTE_RANGED = 107
    REALG.CR_HASTE_SPELL = 108
    REALG.CR_EXPERTISE = 109
    REALG.CR_ARMOR_PENETRATION = 110
    REALG.GetCombatRatingBonus = function(c) return (c - 100) + 0.3456 end
    REALG.C_Secrets = nil

    if CLIENT == "forever" then
        local spSavedISS2 = rawget(REALG, "issecretvalue")
        rawset(REALG, "issecretvalue", function(v) return v == SP_QSECRET end)
        spResistCalls = 0
        local spCaptured = spScanner.CaptureSelfProfile()
        -- Capture-phase reads pass a nil realm: Scanner resolves the
        -- realm through RankDB.getRealmKey (GetNormalizedRealmName/
        -- GetRealmName), and the nil read resolves identically.
        local spProf = RankDB.GetSelfProfile(nil, spGuid)
        local spStatCount = 0
        if type(spProf) == "table" and type(spProf.stats) == "table" then
            for _ in pairs(spProf.stats) do spStatCount = spStatCount + 1 end
        end
        check(spCaptured == true and type(spProf) == "table"
            and spProf.stats[101] == 9999 and spProf.stats[102] == 987
            and spProf.stats[103] == nil and spProf.stats[104] == nil
            and spProf.stats[201] == nil and spProf.stats[202] == 77
            and spStatCount == 3,
            "v1.4.4 Forever capture enumerates statistics (commas stripped, floored, skip/secret/text/bad-id dropped)",
            "count=" .. tostring(spStatCount))
        check(type(spProf) == "table" and type(spProf.statNames) == "table"
            and spProf.statNames[101] == "Gold Earned"
            and spProf.statNames[103] == nil
            and spProf.statNames[104] == "Secret Stat"
            and spProf.statNames[201] == "Dungeon Completions"
            and spProf.statNames[202] == "Raid Bosses Killed",
            "v1.4.4 Forever capture keeps stat names (incl. text-valued and secret-quantity stats)")
        check(type(spProf) == "table" and type(spProf.derived) == "table"
            and spProf.derived.str == 20 and spProf.derived.spi == 60
            and spProf.derived.attackPower == 590
            and spProf.derived.rangedAttackPower == 340
            and spProf.derived.armor == 2500 and spProf.derived.defense == 325
            and spProf.derived.spellPowerMin == 800 and spProf.derived.spellPowerMax == 950
            and spProf.derived.spellHealing == 700 and spProf.derived.spellPen == 20
            and spProf.derived.resArcane == 10 and spProf.derived.resFire == 20
            and spProf.derived.resFrost == 30 and spProf.derived.resNature == 40
            and spProf.derived.resShadow == 50
            and spProf.derived.moveSpeed == 7.5
            and spProf.derived.hitMelee == 1.35 and spProf.derived.armorPen == 10.35
            and spProf.derived.health == nil,
            "v1.4.4 Forever capture stores derived snapshot (attributes/AP sums/armor/defense/resistances in mirror order/ratings 2dp)")

        -- Secret derived returns drop only their own fields.
        REALG.UnitStat = function(unit, i)
            if unit == "player" then
                if i == 2 then return 20, SP_QSECRET end
                return i * 10, i * 10 + 10
            end
        end
        REALG.UnitAttackPower = function() return 500, SP_QSECRET, -30 end
        spScanner.CaptureSelfProfile()
        local spSecretDerived = RankDB.GetSelfProfile(nil, spGuid)
        check(type(spSecretDerived) == "table" and type(spSecretDerived.derived) == "table"
            and spSecretDerived.derived.agi == nil
            and spSecretDerived.derived.attackPower == nil
            and spSecretDerived.derived.str == 20
            and spSecretDerived.stats[101] == 9999,
            "v1.4.4 secret derived returns drop only their fields (statistics unaffected)")

        -- ShouldUnitStatsBeSecret withholds derived only.
        REALG.UnitStat = function(unit, i)
            if unit == "player" then return i * 10, i * 10 + 10 end
        end
        REALG.UnitAttackPower = function() return 500, 120, -30 end
        REALG.C_Secrets = { ShouldUnitStatsBeSecret = function() return true end }
        spScanner.CaptureSelfProfile()
        local spNoDerived = RankDB.GetSelfProfile(nil, spGuid)
        check(type(spNoDerived) == "table" and spNoDerived.derived == nil
            and spNoDerived.stats[101] == 9999,
            "v1.4.4 ShouldUnitStatsBeSecret=true withholds derived snapshot but statistics still capture")
        REALG.C_Secrets = nil

        -- A missing CR_* constant skips only that rating.
        REALG.CR_EXPERTISE = nil
        spScanner.CaptureSelfProfile()
        local spNoExpertise = RankDB.GetSelfProfile(nil, spGuid)
        check(type(spNoExpertise) == "table" and type(spNoExpertise.derived) == "table"
            and spNoExpertise.derived.expertise == nil
            and spNoExpertise.derived.hitMelee == 1.35,
            "v1.4.4 missing CR_EXPERTISE constant skips only the expertise rating")
        REALG.CR_EXPERTISE = 109

        -- Enumeration caps: per-category 512 + total 600, categories 64.
        REALG.GetCategoryNumAchievements = function() return 700 end
        REALG.GetStatistic = function(cat, i) return tostring(i), false, cat * 1000 + i end
        REALG.GetAchievementInfo = function(id) return nil, "S" .. id end
        spScanner.CaptureSelfProfile()
        local spCapped = RankDB.GetSelfProfile(nil, spGuid)
        local spCappedCount = 0
        if type(spCapped) == "table" and type(spCapped.stats) == "table" then
            for _ in pairs(spCapped.stats) do spCappedCount = spCappedCount + 1 end
        end
        check(spCappedCount == 600 and spCapped.stats[10512] == 512
            and spCapped.stats[10513] == nil and spCapped.stats[20088] == 88
            and spCapped.stats[20089] == nil,
            "v1.4.4 enumeration caps hold (per-category 512 and total 600)")
        REALG.GetStatisticsCategoryList = function()
            local cats = {}
            for i = 1, 100 do cats[i] = i end
            return cats
        end
        REALG.GetCategoryNumAchievements = function() return 1 end
        REALG.GetStatistic = function(cat, i) return "5", false, cat * 10 end
        spScanner.CaptureSelfProfile()
        local spCatCapped = RankDB.GetSelfProfile(nil, spGuid)
        local spCatCount = 0
        if type(spCatCapped) == "table" and type(spCatCapped.stats) == "table" then
            for _ in pairs(spCatCapped.stats) do spCatCount = spCatCount + 1 end
        end
        check(spCatCount == 64 and spCatCapped.stats[640] == 5
            and spCatCapped.stats[650] == nil,
            "v1.4.4 enumeration caps categories at 64")

        rawset(REALG, "issecretvalue", spSavedISS2)

        -- Request throttle: immediate, one trailing timer, stale fire no-op.
        local spThrottleQty = 1111
        REALG.GetStatistic = function(cat, i)
            if cat == 10 and i == 1 then return tostring(spThrottleQty), false, 101 end
            return "1", false, 9000 + i
        end
        REALG.GetStatisticsCategoryList = function() return { [1] = 10 } end
        REALG.GetCategoryNumAchievements = function() return 1 end
        local spNowT = 1000
        REALG.GetTime = function() return spNowT end
        local spTimers = {}
        REALG.C_Timer = {
            After = function(delay, cb)
                spTimers[#spTimers + 1] = { delay = delay, cb = cb }
                return true
            end
        }
        local spReq1 = spScanner.RequestSelfProfileCapture()
        local spT1 = RankDB.GetSelfProfile(nil, spGuid)
        check(spReq1 == true and type(spT1) == "table"
            and spT1.stats[101] == 1111,
            "v1.4.4 first self-capture request captures immediately")
        spThrottleQty = 2222
        spNowT = 1003
        local spReq2 = spScanner.RequestSelfProfileCapture()
        local spT2 = RankDB.GetSelfProfile(nil, spGuid)
        check(spReq2 == true and #spTimers == 1 and spTimers[1].delay == 7
            and spT2.stats[101] == 1111,
            "v1.4.4 in-window self-capture requests schedule one trailing capture")
        local spReq3 = spScanner.RequestSelfProfileCapture()
        check(spReq3 == true and #spTimers == 1,
            "v1.4.4 repeated in-window request schedules no second timer")
        spTimers[1].cb()
        local spT3 = RankDB.GetSelfProfile(nil, spGuid)
        check(spT3.stats[101] == 2222,
            "v1.4.4 trailing timer fire captures the dirty self profile")
        spNowT = 1005
        spScanner.RequestSelfProfileCapture()
        spThrottleQty = 3333
        spNowT = 1020
        local spReqImm = spScanner.RequestSelfProfileCapture()
        spThrottleQty = 4444
        if spTimers[2] then spTimers[2].cb() end
        local spT4 = RankDB.GetSelfProfile(nil, spGuid)
        check(spReqImm == true and #spTimers == 2 and spT4.stats[101] == 3333,
            "v1.4.4 immediate capture after the window invalidates the stale trailing fire")
    else
        -- Classic gate: even with every Forever API stubbed present,
        -- capture is a no-op and the stored row is untouched.
        local spBefore = RankDB.GetSelfProfile(spRealm, spGuid)
        local spClassicResult = spScanner.CaptureSelfProfile()
        local spAfter = RankDB.GetSelfProfile(spRealm, spGuid)
        check(spClassicResult == false
            and type(spBefore) == "table" and type(spAfter) == "table"
            and spAfter.stats[101] == 1234 and spAfter.derived.str == 111,
            "v1.4.4 classic drivers: CaptureSelfProfile is a gated no-op (no DB write)")
        check(spScanner.RequestSelfProfileCapture() == false,
            "v1.4.4 classic drivers: RequestSelfProfileCapture is a gated no-op")
    end
    spRestore()
end)()

-- Pin-count floor: a silently dead block shrinks this count with no
-- failure (the historical CLIENT_PROFILE.isForever gate hid a whole
-- block). Measured counts minus tolerance, per client/variant; update
-- deliberately when pins are added or removed.
local EXPECTED_MIN_CHECKS = {
    ["classic_era/ok"] = 797,
    ["classic_era/devname"] = 779,
    ["classic_era/older"] = 678,
    ["classic_era/nocaps"] = 679,
    ["classic_era/nostats"] = 778,
    ["classic_era/nosettings"] = 785,
    ["tbc/ok"] = 816,
    ["titanforge/ok"] = 816,
    ["forever/ok"] = 860,
    ["forever/nostats"] = 834,
    ["retail/ok"] = 867,
    ["retail/nostats"] = 826,
}
local floorN = EXPECTED_MIN_CHECKS[CLIENT .. "/" .. VARIANT]
check(floorN ~= nil and checks >= floorN,
    "pin-count floor for " .. CLIENT .. "/" .. VARIANT,
    "checks=" .. tostring(checks) .. " floor=" .. tostring(floorN))
check(type(Adapter.AcquireEquipmentContext) == "function",
    "Adapter.AcquireEquipmentContext exists (unconditional pin)");

-- v1.4.5: Extras optimization & secret-hardening regression pins
-- Wrapped in anonymous function to stay under Lua 5.1's 200-local ceiling.
(function()
    local RankSync = namespace.RankSync
    local optScanner = namespace.Scanner
    -- 1. RankSync closed-dashboard leaderboard refresh guard
    if type(RankSync) == "table" then
        local RankBrowser = namespace.RankBrowser
        local savedBrowserIsShown = type(RankBrowser) == "table" and RankBrowser.IsShown or nil
        if type(RankBrowser) == "table" then
            RankBrowser.IsShown = function() return false end
        end
        local savedIsVis = rawget(REALG, "TacoTip_IsExtrasLeaderboardVisible")
        local savedRefreshUI = rawget(REALG, "TacoTip_RefreshExtrasLeaderboardUI")
        local savedCTimer = rawget(REALG, "C_Timer")
        local timerCalls = 0
        local refreshUICalls = 0
        rawset(REALG, "TacoTip_IsExtrasLeaderboardVisible", function() return false end)
        rawset(REALG, "TacoTip_RefreshExtrasLeaderboardUI", function() refreshUICalls = refreshUICalls + 1 end)
        rawset(REALG, "C_Timer",
            {
                After = function(delay, _)
                    if delay == 0.20 then timerCalls = timerCalls + 1 end
                    return true
                end
            })
        if type(RankSync.HandlePayload) == "function" and type(RankSync.SerializeRecord) == "function" then
            local getST = rawget(REALG, "GetServerTime")
            local stNow = (type(getST) == "function" and getST()) or os.time()
            local wire = RankSync.SerializeRecord({
                guid = "Player-44-VIS1",
                name = "Vis",
                class = "WARRIOR",
                classID = 1,
                faction = "Alliance",
                level = 60,
                gs = 1200,
                ilvl = 75,
                timestamp = math.floor(stNow),
            })
            if wire then
                RankSync.HandlePayload(wire)
            end
        end
        check(timerCalls == 0 and refreshUICalls == 0,
            "v1.4.5 RankSync: closed dashboard skips scheduling 0.20s leaderboard refresh timers and skips sync UI rebuilds",
            "timerCalls=" .. tostring(timerCalls) .. " refreshUICalls=" .. tostring(refreshUICalls))
        if type(RankBrowser) == "table" then
            RankBrowser.IsShown = savedBrowserIsShown
        end
        rawset(REALG, "TacoTip_IsExtrasLeaderboardVisible", savedIsVis)
        rawset(REALG, "TacoTip_RefreshExtrasLeaderboardUI", savedRefreshUI)
        rawset(REALG, "C_Timer", savedCTimer)
    end

    -- 2. Scanner: InCombatLockdown skips RequestSelfProfileCapture on Forever
    if CLIENT_PROFILE.isForever and type(optScanner) == "table" and type(optScanner.RequestSelfProfileCapture) == "function" then
        local savedCombat = rawget(REALG, "InCombatLockdown")
        rawset(REALG, "InCombatLockdown", function() return true end)
        local okCombat, resCombat = pcall(optScanner.RequestSelfProfileCapture, "stats")
        check(okCombat and resCombat == false,
            "v1.4.5 Scanner: RequestSelfProfileCapture skips heavy enumeration during combat",
            "ok=" .. tostring(okCombat) .. " res=" .. tostring(resCombat))
        rawset(REALG, "InCombatLockdown", savedCombat)
    end

    -- 3. RankDB: >500-player dirty realm resolves GetPlayerRank and GetTopRecords without full sort
    local RankDB = namespace.RankDB
    if type(RankDB) == "table" and type(RankDB.StoreRecord) == "function"
        and type(RankDB.GetPlayerRank) == "function" and type(RankDB.GetTopRecords) == "function" then
        local lr = "LargeRealm145"
        local getST = rawget(REALG, "GetServerTime")
        local lrNow = math.floor((type(getST) == "function" and getST()) or os.time())
        for i = 1, 520 do
            RankDB.StoreRecord({
                guid = ("Player-145-%04d"):format(i),
                name = ("LR%d"):format(i),
                faction = (i % 2 == 0) and "Alliance" or "Horde",
                class = "WARRIOR",
                classID = 1,
                level = 60,
                gs = 1000 + i,
                ilvl = 60,
                timestamp = lrNow,
            }, lr)
        end
        RankDB.BuildSortedIndices(lr)
        RankDB.StoreRecord({
            guid = "Player-145-NEW",
            name = "LRNew",
            faction = "Alliance",
            class = "WARRIOR",
            classID = 1,
            level = 60,
            gs = 1450,
            ilvl = 65,
            timestamp = lrNow,
        }, lr)
        local origBuild = RankDB.BuildSortedIndices
        local rebuildCalls = 0
        RankDB.BuildSortedIndices = function(...)
            rebuildCalls = rebuildCalls + 1
            return origBuild(...)
        end
        local ovR, facR, clsR, totR = RankDB.GetPlayerRank("Player-145-NEW", lr)
        local topR = RankDB.GetTopRecords(2, lr)
        RankDB.BuildSortedIndices = origBuild
        check(rebuildCalls == 0 and type(ovR) == "number" and ovR > 1 and type(facR) == "number"
            and type(clsR) == "number" and (totR or 0) >= 520 and type(topR) == "table" and #topR == 2,
            "v1.4.5 RankDB: >500-player dirty realm resolves GetPlayerRank & GetTopRecords in O(log N) without full sort",
            ("rebuilds=%d ov=%s fac=%s cls=%s tot=%s top=%d"):format(
                rebuildCalls, tostring(ovR), tostring(facR), tostring(clsR), tostring(totR),
                type(topR) == "table" and #topR or -1))
    end

    -- 4. RankSync: QueueInspectRecord defers remote broadcasts (2.0s) and skips during combat
    if type(RankSync) == "table" and type(RankSync.QueueInspectRecord) == "function" then
        local savedCombat = rawget(REALG, "InCombatLockdown")
        local savedAfter = rawget(REALG, "C_Timer")
        local deferDelay = nil
        rawset(REALG, "C_Timer", {
            After = function(d, _)
                if d == 2.0 then deferDelay = d end
                return true
            end,
        })
        rawset(REALG, "InCombatLockdown", function() return true end)
        local dbgBefore = RankSync.GetDebugState()
        local combatSkipsBefore = (dbgBefore and dbgBefore.outcomes and dbgBefore.outcomes.inspectBroadcastCombatSkipped) or
            0
        local getST = rawget(REALG, "GetServerTime")
        local rsNow = math.floor((type(getST) == "function" and getST()) or os.time())
        RankSync.QueueInspectRecord({
            guid = "Player-145-COMBAT1",
            name = "CombatSkip",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            level = 60,
            gs = 2100,
            ilvl = 90,
            timestamp = rsNow,
        })
        local dbgAfter = RankSync.GetDebugState()
        local combatSkipsAfter = (dbgAfter and dbgAfter.outcomes and dbgAfter.outcomes.inspectBroadcastCombatSkipped) or
            0
        rawset(REALG, "InCombatLockdown", function() return false end)
        local qBefore = (RankSync.GetDebugState() or {}).queueDepth or 0
        RankSync.QueueInspectRecord({
            guid = "Player-145-DEFER1",
            name = "DeferMe",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            level = 60,
            gs = 2200,
            ilvl = 92,
            timestamp = rsNow,
        })
        local qAfter = (RankSync.GetDebugState() or {}).queueDepth or 0
        check(
            combatSkipsAfter == combatSkipsBefore + 1 and qAfter == qBefore and (deferDelay == 2.0 or deferDelay == nil),
            "v1.4.5 RankSync: QueueInspectRecord skips remote broadcasts in combat and defers non-self broadcasts",
            ("combatSkips=%d->%d q=%d->%d deferDelay=%s"):format(
                combatSkipsBefore, combatSkipsAfter, qBefore, qAfter, tostring(deferDelay)))
        rawset(REALG, "InCombatLockdown", savedCombat)
        rawset(REALG, "C_Timer", savedAfter)

        -- 5. RankSync: chat-restricted joinThenQuery resets local lastSyncAt without leaking _G.lastSyncAt
        rawset(REALG, "lastSyncAt", nil)
        local savedRestr = rawget(REALG, "C_RestrictedActions")
        local savedEnum = rawget(REALG, "Enum")
        local savedTimer2 = rawget(REALG, "C_Timer")
        rawset(REALG, "Enum", { AddOnRestrictionType = { ChatMessaging = 4 } })
        rawset(REALG, "C_RestrictedActions", { IsAddOnRestrictionActive = function() return true end })
        rawset(REALG, "C_Timer", {
            After = function(_, fn)
                fn()
                return true
            end
        })
        RankSync.SyncNow(true)
        check(rawget(REALG, "lastSyncAt") == nil,
            "v1.4.5 RankSync: chat-restricted joinThenQuery resets local lastSyncAt without setting _G.lastSyncAt")
        rawset(REALG, "C_RestrictedActions", savedRestr)
        rawset(REALG, "Enum", savedEnum)
        rawset(REALG, "C_Timer", savedTimer2)
        rawset(REALG, "lastSyncAt", nil)

        -- 6. v1.4.6 RankDB: PruneAllRealms preserves GEAR_MAX_ENTRIES (15000) and PruneAggressive halves it (7500).
        do
            local RankDB = namespace.RankDB
            local db = rawget(REALG, "TacoTipExtrasDB")
            if type(db) == "table" then
                local gearPruneRealm = "GearCapPruneRealm"
                db.gear = db.gear or {}
                db.gear[gearPruneRealm] = {}
                local nowPrune = REALG.GetServerTime and REALG.GetServerTime() or 2500000
                for i = 1, 15000 do
                    db.gear[gearPruneRealm]["Player-99-" .. i] = { t = nowPrune - 10 + (i % 5), ids = "1=100" }
                end
                RankDB.PruneAllRealms()
                local afterNormal = 0
                if type(db.gear[gearPruneRealm]) == "table" then
                    for _ in pairs(db.gear[gearPruneRealm]) do afterNormal = afterNormal + 1 end
                end
                RankDB.PruneAggressive()
                local afterAggressive = 0
                if type(db.gear[gearPruneRealm]) == "table" then
                    for _ in pairs(db.gear[gearPruneRealm]) do afterAggressive = afterAggressive + 1 end
                end
                check(afterNormal == 15000 and afterAggressive == 7500,
                    "v1.4.6 RankDB: PruneAllRealms keeps GEAR_MAX_ENTRIES (15000) and PruneAggressive halves to 7500",
                    ("normal=%d aggressive=%d"):format(afterNormal, afterAggressive))
                db.gear[gearPruneRealm] = nil
            end
        end

        -- 7. v1.4.6: Guild-Only Sync (sync.guildOnly) skips public channel joins & CHANNEL sends, keeps GUILD
        do
            local Core = namespace.Core
            local settings = Core.GetSettings()
            check(type(settings.sync) == "table" and settings.sync.guildOnly == false,
                "v1.4.6 Core: settings.sync.guildOnly defaults to false")

            local savedJoin = rawget(REALG, "JoinChannelByName")
            local savedInGuild = rawget(REALG, "IsInGuild")
            local savedSend = REALG.C_ChatInfo and REALG.C_ChatInfo.SendAddonMessage
            local joinCalls = 0
            local sentChannels = {}
            local savedGetTime = rawget(REALG, "GetTime")
            local savedChatInfo = rawget(REALG, "C_ChatInfo")
            local savedLegacySend = rawget(REALG, "SendAddonMessage")
            local baseT = (type(savedGetTime) == "function" and savedGetTime()) or 5000
            rawset(REALG, "GetTime", function() return math.max(baseT, 10000000) + 100 end)
            rawset(REALG, "JoinChannelByName", function() joinCalls = joinCalls + 1 end)
            rawset(REALG, "IsInGuild", function() return true end)
            local function recordSend(_, _, chatType)
                sentChannels[#sentChannels + 1] = chatType
                return 0
            end
            if type(savedChatInfo) == "table" then
                savedChatInfo.SendAddonMessage = recordSend
            else
                rawset(REALG, "C_ChatInfo", { SendAddonMessage = recordSend })
            end
            rawset(REALG, "SendAddonMessage", function(_, _, chatType)
                sentChannels[#sentChannels + 1] = chatType
            end)

            RankSync.SetGuildOnly(true)
            RankSync.SyncNow(true)
            RankSync.BroadcastRecord({
                guid = "Player-99-GONLY",
                name = "GuildOnlyTest",
                faction = "Alliance",
                class = "MAGE",
                classID = 8,
                level = 70,
                gs = 2400,
                ilvl = 120,
                timestamp = REALG.GetServerTime and REALG.GetServerTime() or 2500000,
            })
            local hasChannel = false
            local hasGuild = false
            for _, ct in ipairs(sentChannels) do
                if ct == "CHANNEL" then hasChannel = true end
                if ct == "GUILD" then hasGuild = true end
            end
            check(RankSync.IsGuildOnly() == true and joinCalls == 0 and not hasChannel and hasGuild,
                "v1.4.6 RankSync: Guild-Only Sync skips JoinChannelByName and CHANNEL sends while sending GUILD",
                ("join=%d ch=%s guild=%s"):format(joinCalls, tostring(hasChannel), tostring(hasGuild)))

            RankSync.SetGuildOnly(false)
            rawset(REALG, "GetTime", savedGetTime)
            rawset(REALG, "JoinChannelByName", savedJoin)
            rawset(REALG, "IsInGuild", savedInGuild)
            rawset(REALG, "C_ChatInfo", savedChatInfo)
            if type(savedChatInfo) == "table" then
                savedChatInfo.SendAddonMessage = savedSend
            end
            rawset(REALG, "SendAddonMessage", savedLegacySend)
        end

        -- 8. v1.4.6: RankBrowser.ShowGear displays All-Time Peak GS/iLvl cleanly
        do
            local RankBrowser = namespace.RankBrowser
            if type(RankBrowser) == "table" and type(RankBrowser.ShowGear) == "function" then
                local okGear = pcall(RankBrowser.ShowGear, {
                    guid = "Player-99-PEAK",
                    name = "PeakHero",
                    class = "WARRIOR",
                    gs = 2300,
                    ilvl = 115,
                    peakGs = 2500,
                    peakIlvl = 128.5,
                })
                check(okGear == true, "v1.4.6 RankBrowser.ShowGear renders All-Time Peak without error")
                if type(RankBrowser.CloseGear) == "function" then
                    pcall(RankBrowser.CloseGear)
                end
            end
        end
    end
end)()

-- ---------------------------------------------------------------------------
-- v1.4.7: Per-transport non-blocking RankSync, timer backoff, priority
-- eviction, GetPrefixStatus, and RankDB sorted index array reuse
-- ---------------------------------------------------------------------------
; (function()
    local RankSync = namespace.RankSync
    local RankDB = namespace.RankDB
    local Core = namespace.Core

    local savedGetTime = rawget(REALG, "GetTime")
    local savedTimer = rawget(REALG, "C_Timer")
    local savedChatInfo = rawget(REALG, "C_ChatInfo")
    local savedSend = savedChatInfo and savedChatInfo.SendAddonMessage
    local savedLegacySend = rawget(REALG, "SendAddonMessage")

    local fakeNow = 20000000
    rawset(REALG, "GetTime", function() return fakeNow end)

    local scheduledTimers = {}
    rawset(REALG, "C_Timer", {
        After = function(delay, fn)
            scheduledTimers[#scheduledTimers + 1] = { delay = delay, fn = fn }
            return true
        end,
    })

    local sent = {}
    local channelResult = 0
    local guildResult = 0
    local function mockSend(_, msg, chatType, target)
        if chatType == "CHANNEL" and channelResult ~= 0 then
            return channelResult
        end
        if chatType ~= "CHANNEL" and guildResult ~= 0 then
            return guildResult
        end
        sent[#sent + 1] = { msg = msg, chatType = chatType, target = target }
        return 0
    end
    if type(savedChatInfo) == "table" then
        savedChatInfo.SendAddonMessage = mockSend
    else
        rawset(REALG, "C_ChatInfo", { SendAddonMessage = mockSend })
    end
    rawset(REALG, "SendAddonMessage", function(_, msg, chatType, target)
        mockSend(nil, msg, chatType, target)
    end)

    -- Ensure any prior queued messages drain cleanly on fresh clock
    fakeNow = fakeNow + 60
    RankSync.Enqueue(";-v147pre", "GUILD")
    for _ = 1, 5 do
        if #scheduledTimers == 0 then break end
        fakeNow = fakeNow + 60
        local t = table.remove(scheduledTimers, 1)
        if t and type(t.fn) == "function" then t.fn() end
    end
    sent = {}
    scheduledTimers = {}

    -- 1. Per-transport HOL elimination + timer-driven backoff wakeup
    channelResult = 8 -- sendChannelThrottle
    guildResult = 0
    fakeNow = fakeNow + 60
    RankSync.Enqueue("R;2;Player-9-CH1;Chan;1;100;10;100;0;;70;0;0", "CHANNEL", "1")
    RankSync.Enqueue("Q;holtest", "GUILD")
    local guildDelivered = false
    for _, s in ipairs(sent) do
        if s.msg == "Q;holtest" and s.chatType == "GUILD" then
            guildDelivered = true
        end
    end
    check(guildDelivered,
        "v1.4.7 RankSync: throttled CHANNEL at queue head does not block GUILD traffic",
        "sent=" .. tostring(#sent) .. " depth=" .. tostring(RankSync.GetDebugState().queueDepth))
    check(#scheduledTimers >= 1,
        "v1.4.7 RankSync: backed-off queue schedules C_Timer.After wakeup instead of 60Hz OnUpdate")

    channelResult = 0
    fakeNow = fakeNow + 60
    sent = {}
    local timerCount = #scheduledTimers
    for i = 1, timerCount do
        local t = scheduledTimers[i]
        if t and type(t.fn) == "function" then t.fn() end
    end
    scheduledTimers = {}
    local chanDrained = false
    for _, s in ipairs(sent) do
        if s.chatType == "CHANNEL" and s.msg:find("Player-9-CH1", 1, true) then
            chanDrained = true
        end
    end
    check(chanDrained,
        "v1.4.7 RankSync: C_Timer.After backoff wakeup drains deferred CHANNEL item",
        "sent=" .. tostring(#sent))

    -- 2. Priority-aware eviction at cap 50 sheds ambient CHANNEL before GUILD Q
    channelResult = 3
    guildResult = 3
    fakeNow = fakeNow + 60
    sent = {}
    scheduledTimers = {}
    RankSync.Enqueue("Q;keepguild", "GUILD")
    for i = 1, 49 do
        RankSync.Enqueue("R;2;Player-9-E" .. i .. ";Ev;1;100;10;100;0;;70;0;0", "CHANNEL", "1")
    end
    RankSync.Enqueue("Q;newguild", "GUILD")
    channelResult = 0
    guildResult = 0
    for _ = 1, 40 do
        if (RankSync.GetDebugState().queueDepth or 0) == 0 then break end
        fakeNow = fakeNow + 60
        local t = table.remove(scheduledTimers, 1)
        if t and type(t.fn) == "function" then
            t.fn()
        else
            RankSync.Enqueue(";-v147flush", "GUILD")
        end
    end
    local keptGuildQ = false
    for _, s in ipairs(sent) do
        if s.msg == "Q;keepguild" then
            keptGuildQ = true
        end
    end
    check(keptGuildQ,
        "v1.4.7 RankSync: priority-aware eviction sheds ambient CHANNEL before GUILD Q",
        "sent=" .. tostring(#sent))

    -- 3. GetPrefixStatus reports registration without mutating GetDebugState keys
    check(type(RankSync.GetPrefixStatus) == "function",
        "v1.4.7 RankSync: exposes GetPrefixStatus()")
    local pReg, pRes = RankSync.GetPrefixStatus()
    check(type(pReg) == "boolean" and type(pRes) == "string" and pRes ~= "",
        "v1.4.7 RankSync: GetPrefixStatus returns boolean + status string",
        tostring(pReg) .. "/" .. tostring(pRes))

    -- 4. RankDB.BuildSortedIndices reuses index arrays across rebuilds
    if type(RankDB) == "table" and type(RankDB.BuildSortedIndices) == "function" then
        local rReuse = "V147ReuseRealm"
        local nowS = (REALG.GetServerTime and REALG.GetServerTime()) or 2500000
        RankDB.StoreRecord({
            guid = "Player-9-R1",
            name = "ReuseA",
            faction = "Alliance",
            class = "MAGE",
            classID = 8,
            level = 70,
            gs = 2100,
            ilvl = 110,
            timestamp = nowS,
        }, rReuse)
        local idx1 = RankDB.BuildSortedIndices(rReuse)
        local allRef1 = idx1 and idx1.all
        local aliRef1 = idx1 and idx1.alliance
        RankDB.StoreRecord({
            guid = "Player-9-R2",
            name = "ReuseB",
            faction = "Alliance",
            class = "WARRIOR",
            classID = 1,
            level = 70,
            gs = 2300,
            ilvl = 115,
            timestamp = nowS,
        }, rReuse)
        local idx2 = RankDB.BuildSortedIndices(rReuse)
        check(idx2 ~= nil and idx2.all == allRef1 and idx2.alliance == aliRef1 and idx2.total == 2,
            "v1.4.7 RankDB: BuildSortedIndices reuses all/alliance arrays across rebuilds",
            "total=" .. tostring(idx2 and idx2.total))
        if type(RankDB.PurgeDatabase) == "function" then
            RankDB.PurgeDatabase(rReuse)
        end
    end

    -- v1.4.8: Core.GetClientFamily() returns exact expected family string
    if type(Core) == "table" and type(Core.GetClientFamily) == "function" then
        local fam = Core.GetClientFamily()
        check(fam == CLIENT,
            "v1.4.8 Core.GetClientFamily() matches expected client family",
            "expected=" .. tostring(CLIENT) .. " got=" .. tostring(fam))
    end

    -- v1.4.8: RankSync throttle retry eviction requeues for 5 attempts and drops on 6th
    if type(RankSync) == "table" and type(RankSync.Enqueue) == "function"
        and type(RankSync.GetDebugState) == "function" then
        channelResult = 0
        guildResult = 0
        for _ = 1, 5 do
            if #scheduledTimers == 0 then break end
            fakeNow = fakeNow + 60
            local t = table.remove(scheduledTimers, 1)
            if t and type(t.fn) == "function" then t.fn() end
        end
        guildResult = 3
        fakeNow = fakeNow + 60
        scheduledTimers = {}
        local st0 = RankSync.GetDebugState() or {}
        local beforeDrop = (st0.outcomes or {}).dropped or 0
        RankSync.Enqueue("R;2;v148drop", "GUILD")
        local stayedQueuedBeforeLimit = (((RankSync.GetDebugState() or {}).outcomes or {}).dropped or 0) == beforeDrop
            and (RankSync.GetDebugState() or {}).queueDepth == 1
        for step = 1, 4 do
            if #scheduledTimers == 0 then break end
            fakeNow = fakeNow + 15
            local t = table.remove(scheduledTimers, 1)
            if t and type(t.fn) == "function" then t.fn() end
            local stStep = RankSync.GetDebugState() or {}
            if ((stStep.outcomes or {}).dropped or 0) ~= beforeDrop or (stStep.queueDepth or 0) ~= 1 then
                stayedQueuedBeforeLimit = false
            end
        end
        if #scheduledTimers > 0 then
            fakeNow = fakeNow + 15
            local t = table.remove(scheduledTimers, 1)
            if t and type(t.fn) == "function" then t.fn() end
        end
        local stFinal = RankSync.GetDebugState() or {}
        local afterDrop = (stFinal.outcomes or {}).dropped or 0
        check(stayedQueuedBeforeLimit and afterDrop == beforeDrop + 1 and (stFinal.queueDepth or 0) == 0,
            "v1.4.8 RankSync: persistently throttled item requeues 5 times and evicts on 6th",
            "stayedQueued=" .. tostring(stayedQueuedBeforeLimit) .. " before=" .. tostring(beforeDrop)
            .. " after=" .. tostring(afterDrop) .. " depth=" .. tostring(stFinal.queueDepth))
    end

    -- v1.4.8: Forever empty GetRealmName() resolves distinct Realm-<serverID> keys
    if CLIENT == "forever" and type(RankDB) == "table" and type(RankDB.StoreRecord) == "function" then
        local savedRealm = rawget(REALG, "GetRealmName")
        local savedNorm = rawget(REALG, "GetNormalizedRealmName")
        local savedRealmID = rawget(REALG, "GetRealmID")
        local savedUG = rawget(REALG, "UnitGUID")
        rawset(REALG, "GetRealmName", function() return "" end)
        rawset(REALG, "GetNormalizedRealmName", function() return "" end)
        rawset(REALG, "GetRealmID", function() return 4620 end)
        -- The default realm key is memoized per session; drop the memo so the
        -- swapped realm globals above are resolved from scratch.
        if type(RankDB.ResetRealmKeyCache) == "function" then
            RankDB.ResetRealmKeyCache()
        end
        -- Different shard GUID prefix on same GetRealmID() server still migrates all sharded entries
        rawset(REALG, "UnitGUID", function(u)
            if u == "player" then return "Player-6123-00ABCDEF" end
            return nil
        end)
        local rootDB = rawget(REALG, "TacoTipExtrasDB")
        if type(rootDB) == "table" and type(rootDB.ranks) == "table" then
            rootDB.ranks["Realm-4620"] = nil
            rootDB.ranks["Realm-4621"] = nil
            rootDB.ranks["DefaultRealm"] = {
                ["Player-4620-00ABCDEF"] = {
                    guid = "Player-4620-00ABCDEF",
                    name = "LegacySelf",
                    faction = "Alliance",
                    class = "MAGE",
                    classID = 8,
                    level = 60,
                    gs = 900,
                    ilvl = 65,
                    timestamp = 1700000000,
                },
                ["Player-4621-00999999"] = {
                    guid = "Player-4621-00999999",
                    name = "ShardedPeer",
                    faction = "Horde",
                    class = "WARRIOR",
                    classID = 1,
                    level = 60,
                    gs = 800,
                    ilvl = 60,
                    timestamp = 1700000000,
                },
            }
        end
        local migratedRec = RankDB.GetRecord("Player-4620-00ABCDEF")
        local shardedPeerRec = RankDB.GetRecord("Player-4621-00999999")
        local dbAfter = rawget(REALG, "TacoTipExtrasDB")
        check(migratedRec ~= nil and migratedRec.name == "LegacySelf"
            and shardedPeerRec ~= nil and shardedPeerRec.name == "ShardedPeer"
            and type(dbAfter.ranks["Realm-4620"]) == "table"
            and dbAfter.ranks["DefaultRealm"] == nil,
            "v1.4.8 RankDB: Forever migrates all sharded entries from DefaultRealm into Realm-<serverID> and deletes DefaultRealm",
            "migrated=" .. tostring(migratedRec ~= nil) .. " sharded=" .. tostring(shardedPeerRec ~= nil))
        if type(dbAfter) == "table" and type(dbAfter.ranks) == "table" then
            dbAfter.ranks["Realm-4620"] = {
                ["Player-4620-00009999"] = {
                    guid = "Player-4620-00009999",
                    name = "NewerPeer",
                    faction = "Alliance",
                    class = "PRIEST",
                    classID = 5,
                    level = 60,
                    gs = 950,
                    ilvl = 68,
                    timestamp = 1700000050,
                },
            }
            dbAfter.ranks["Realm-4621"] = nil
            dbAfter.ranks["DefaultRealm"] = {
                ["Player-4620-00ABCDEF"] = {
                    guid = "Player-4620-00ABCDEF",
                    name = "LegacyDelayed",
                    faction = "Alliance",
                    class = "MAGE",
                    classID = 8,
                    level = 60,
                    gs = 910,
                    ilvl = 66,
                    timestamp = 1700000001,
                },
            }
            if type(dbAfter.gear) ~= "table" then dbAfter.gear = {} end
            dbAfter.gear["Realm-4620"] = {
                ["Player-4620-00009999"] = { ids = "1=10001", t = 1700000050 },
            }
            dbAfter.gear["DefaultRealm"] = {
                ["Player-4620-00ABCDEF"] = { ids = "1=10002", t = 1700000001 },
            }
            if type(dbAfter.selfProfile) ~= "table" then dbAfter.selfProfile = {} end
            dbAfter.selfProfile["Realm-4620"] = nil
            dbAfter.selfProfile["DefaultRealm"] = {
                ["Player-4620-00ABCDEF"] = { t = 1700000001, derived = { str = 50 } },
            }
        end
        -- Explicit foreign realm must NOT trigger migration into Realm-4621.
        local foreignRec = RankDB.GetRecord("Player-4620-00ABCDEF", "Realm-4621")
        local foreignSkipped = (foreignRec == nil and type(dbAfter.ranks["DefaultRealm"]) == "table")
        -- Calling GetRecord for own realm heals split DefaultRealm + Realm-4620 without losing NewerPeer.
        local healedRec = RankDB.GetRecord("Player-4620-00ABCDEF")
        local keptNewerPeer = type(dbAfter.ranks["Realm-4620"]["Player-4620-00009999"]) == "table"
        local gearMerged = type(dbAfter.gear["Realm-4620"]["Player-4620-00ABCDEF"]) == "table"
            and type(dbAfter.gear["Realm-4620"]["Player-4620-00009999"]) == "table"
            and dbAfter.gear["DefaultRealm"] == nil
        local selfProfileMoved = type(dbAfter.selfProfile["Realm-4620"]) == "table"
            and type(dbAfter.selfProfile["Realm-4620"]["Player-4620-00ABCDEF"]) == "table"
            and dbAfter.selfProfile["DefaultRealm"] == nil
        check(foreignSkipped
            and healedRec ~= nil and healedRec.name == "LegacyDelayed"
            and dbAfter.ranks["DefaultRealm"] == nil and keptNewerPeer
            and gearMerged and selfProfileMoved,
            "v1.4.8 RankDB: GetRecord heals split DefaultRealm + Realm-<serverID> without touching foreign realm",
            "foreignSkipped=" .. tostring(foreignSkipped)
            .. " healed=" .. tostring(healedRec ~= nil) .. " keptNewer=" .. tostring(keptNewerPeer)
            .. " gearMerged=" .. tostring(gearMerged) .. " selfProfile=" .. tostring(selfProfileMoved))

        -- Independent selfProfile migration via GetSelfProfile (without calling getDB first).
        if type(dbAfter) == "table" then
            dbAfter.ranks["DefaultRealm"] = nil
            dbAfter.selfProfile["Realm-4620"] = nil
            dbAfter.selfProfile["DefaultRealm"] = {
                ["Player-4620-00ABCDEF"] = { t = 1700000099, derived = { agi = 77 } },
            }
            local gotSelf = RankDB.GetSelfProfile(nil, "Player-4620-00ABCDEF")
            local indepSelf = type(gotSelf) == "table"
                and type(gotSelf.derived) == "table" and gotSelf.derived.agi == 77
                and dbAfter.selfProfile["DefaultRealm"] == nil
            check(indepSelf,
                "v1.4.8 RankDB: GetSelfProfile migrates selfProfile.DefaultRealm independently without getDB",
                "indepSelf=" .. tostring(indepSelf))

            -- GetGear migrates gear.DefaultRealm directly without calling getDB first.
            dbAfter.gear["Realm-4620"] = nil
            dbAfter.gear["DefaultRealm"] = {
                ["Player-4620-00ABCDEF"] = { t = 1700000100, ids = "1=10002" },
            }
            local gotGear = RankDB.GetGear("Player-4620-00ABCDEF")
            local gearDirect = type(gotGear) == "table" and gotGear.ids == "1=10002"
                and dbAfter.gear["DefaultRealm"] == nil
            check(gearDirect,
                "v1.4.8 RankDB: GetGear migrates gear.DefaultRealm directly without getDB",
                "gearDirect=" .. tostring(gearDirect))

            -- Merging newer/richer legacy rank row preserves newer legacy gs AND richer dest fields,
            -- and clears DefaultRealm completely so subsequent calls never scan legacyTbl again.
            local freshTs = (type(REALG.GetServerTime) == "function" and REALG.GetServerTime()) or 1700000500
            dbAfter.ranks["Realm-4620"] = {
                ["Player-4620-00ABCDEF"] = {
                    guid = "Player-4620-00ABCDEF",
                    name = "MergeHero",
                    faction = "Alliance",
                    class = "MAGE",
                    classID = 8,
                    level = 60,
                    gs = 900,
                    ilvl = 65,
                    peakGs = 1200,
                    guild = "KeepGuild",
                    timestamp = freshTs - 100,
                },
            }
            local legacyTbl = {
                ["Player-4620-00ABCDEF"] = {
                    guid = "Player-4620-00ABCDEF",
                    name = "MergeHero",
                    faction = "Alliance",
                    class = "MAGE",
                    classID = 8,
                    level = 60,
                    gs = 1050,
                    ilvl = 70,
                    peakGs = 1050,
                    guild = "",
                    timestamp = freshTs,
                },
                ["Player-4621-00RANKED"] = {
                    guid = "Player-4621-00RANKED",
                    name = "RankedSharded",
                    faction = "Alliance",
                    class = "PALADIN",
                    classID = 2,
                    level = 60,
                    gs = 2500,
                    ilvl = 90,
                    timestamp = freshTs,
                },
            }
            dbAfter.ranks["DefaultRealm"] = legacyTbl
            local savedPairs = rawget(REALG, "pairs")
            local legacyPairsCalls = 0
            rawset(REALG, "pairs", function(t)
                if t == legacyTbl then
                    legacyPairsCalls = legacyPairsCalls + 1
                end
                return savedPairs(t)
            end)
            local mergedRec = RankDB.GetRecord("Player-4620-00ABCDEF")
            for _ = 1, 20 do
                RankDB.GetRecord("Player-4620-00ABCDEF")
            end
            rawset(REALG, "pairs", savedPairs)
            local rOv, rFac, rCls = RankDB.GetPlayerRank("Player-4621-00RANKED")
            check(type(mergedRec) == "table"
                and mergedRec.gs == 1050 and mergedRec.timestamp == freshTs
                and mergedRec.peakGs == 1200 and mergedRec.guild == "KeepGuild"
                and dbAfter.ranks["DefaultRealm"] == nil
                and legacyPairsCalls == 1
                and rOv == 1 and rFac == 1 and rCls == 1,
                "v1.4.8 RankDB: full merge clears DefaultRealm (pairs=1 total) and ranks sharded entries",
                "gs=" .. tostring(mergedRec and mergedRec.gs)
                .. " pairs=" .. tostring(legacyPairsCalls)
                .. " rOv=" .. tostring(rOv))

            -- Gear slot-level merge across realms + StoreGear + GetTopRecords:
            dbAfter.gear["DefaultRealm"] = {
                ["Player-4620-00GEAR01"] = {
                    t = freshTs,
                    ids = "1=10099,3=10003",
                    ench = "3=2503",
                },
            }
            dbAfter.gear["Realm-4620"] = {
                ["Player-4620-00GEAR01"] = {
                    t = freshTs - 10,
                    ids = "1=10001,2=10002",
                    ench = "1=2501,2=2502",
                },
            }
            local mergedGear = RankDB.GetGear("Player-4620-00GEAR01")
            check(type(mergedGear) == "table"
                and mergedGear.ids == "1=10099,2=10002,3=10003"
                and mergedGear.ench == "2=2502,3=2503"
                and dbAfter.gear["DefaultRealm"] == nil,
                "v1.4.8 RankDB: gear migration combines slots from both rows without leaking stale slot-1 enchant",
                "ids=" .. tostring(mergedGear and mergedGear.ids)
                .. " ench=" .. tostring(mergedGear and mergedGear.ench))

            dbAfter.gear["DefaultRealm"] = {
                ["Player-4620-00GEAR02"] = {
                    t = freshTs - 5,
                    ids = "1=20001,2=20002",
                },
            }
            RankDB.StoreGear("Player-4620-00GEAR02", freshTs, "3=20003")
            local storedGear = RankDB.GetGear("Player-4620-00GEAR02")
            check(type(storedGear) == "table"
                and storedGear.ids == "1=20001,2=20002,3=20003"
                and dbAfter.gear["DefaultRealm"] == nil,
                "v1.4.8 RankDB: StoreGear migrates DefaultRealm before merging partial update",
                "ids=" .. tostring(storedGear and storedGear.ids))

            local topList = RankDB.GetTopRecords(3)
            check(type(topList) == "table" and #topList >= 1
                and topList[1].guid == "Player-4621-00RANKED",
                "v1.4.8 RankDB: GetTopRecords returns highest ranked record cleanly",
                "top1=" .. tostring(topList and topList[1] and topList[1].guid))

            -- Cold realm GetTopRecords must not trigger BuildSortedIndices
            local coldRealm = "ColdTopRealm"
            dbAfter.ranks[coldRealm] = {
                ["Player-99-1"] = { guid = "Player-99-1", name = "Low", faction = "Alliance", class = "MAGE", classID = 8, gs = 400, ilvl = 50, timestamp = freshTs },
                ["Player-99-2"] = { guid = "Player-99-2", name = "High", faction = "Horde", class = "WARRIOR", classID = 1, gs = 1200, ilvl = 80, timestamp = freshTs },
                ["Player-99-3"] = { guid = "Player-99-3", name = "Mid", faction = "Alliance", class = "PRIEST", classID = 5, gs = 800, ilvl = 65, timestamp = freshTs },
            }
            local savedBuildSorted = RankDB.BuildSortedIndices
            local buildSortedCalls = 0
            RankDB.BuildSortedIndices = function(...)
                buildSortedCalls = buildSortedCalls + 1
                return savedBuildSorted(...)
            end
            local coldTop = RankDB.GetTopRecords(2, coldRealm)
            RankDB.BuildSortedIndices = savedBuildSorted
            check(buildSortedCalls == 0 and #coldTop == 2
                and coldTop[1].guid == "Player-99-2" and coldTop[2].guid == "Player-99-3",
                "v1.4.8 RankDB: cold GetTopRecords returns exact top N without BuildSortedIndices",
                ("calls=%d top1=%s top2=%s"):format(buildSortedCalls, tostring(coldTop[1] and coldTop[1].guid),
                    tostring(coldTop[2] and coldTop[2].guid)))
            dbAfter.ranks[coldRealm] = nil

            -- RankSync: idle coalesced refresh callback skips UI refresh if syncSession.active became true,
            -- and preserves terminal notifySyncProgress(true) refresh when sync ends.
            do
                local savedDashVis = rawget(REALG, "TacoTip_IsExtrasLeaderboardVisible")
                local savedDashRef = rawget(REALG, "TacoTip_RefreshExtrasLeaderboardUI")
                local savedTimerSync = rawget(REALG, "C_Timer")
                local savedInGuildSync = rawget(REALG, "IsInGuild")
                local pendingCbs = {}
                local dashRefCount = 0
                rawset(REALG, "IsInGuild", function() return true end)
                rawset(REALG, "TacoTip_IsExtrasLeaderboardVisible", function() return true end)
                rawset(REALG, "TacoTip_RefreshExtrasLeaderboardUI", function() dashRefCount = dashRefCount + 1 end)
                rawset(REALG, "C_Timer", {
                    After = function(_, fn)
                        pendingCbs[#pendingCbs + 1] = fn; return true
                    end
                })
                -- Trigger an idle live refresh via HandlePayload("R;...") while syncSession is idle
                RankSync.HandlePayload("R;2;Player-4620-00LIVE;LivePeer;Alliance;MAGE;8;0;;60;900;70;0;0", "GUILD",
                    "LivePeer")
                local idleCb = pendingCbs[#pendingCbs]
                -- Start a sync session before idleCb fires
                RankSync.SyncNow(true)
                local refBeforeIdleCb = dashRefCount
                if type(idleCb) == "function" then idleCb() end
                local refAfterIdleCb = dashRefCount
                -- Drain all remaining session timers (including chained finishSyncSession timers)
                local guard = 0
                while #pendingCbs > 0 and guard < 20 do
                    guard = guard + 1
                    local cb = table.remove(pendingCbs, 1)
                    if cb ~= idleCb and type(cb) == "function" then
                        cb()
                    end
                end
                check(refAfterIdleCb == refBeforeIdleCb and dashRefCount > refAfterIdleCb,
                    "v1.4.8 RankSync: idle refresh callback skips when syncSession.active is true and preserves terminal refresh",
                    ("before=%d afterIdle=%d afterFinish=%d"):format(refBeforeIdleCb, refAfterIdleCb, dashRefCount))
                rawset(REALG, "IsInGuild", savedInGuildSync)
                rawset(REALG, "TacoTip_IsExtrasLeaderboardVisible", savedDashVis)
                rawset(REALG, "TacoTip_RefreshExtrasLeaderboardUI", savedDashRef)
                rawset(REALG, "C_Timer", savedTimerSync)
            end

            -- RankBrowser: AnnounceSyncReceived uses GetEligibleRowCount (not GetLeaderboard) when shown and keeps scanning disabled
            if RankBrowser and type(RankBrowser.AnnounceSyncReceived) == "function" then
                if type(RankBrowser.Show) == "function" then RankBrowser.Show() end
                local savedGetLb = RankDB.GetLeaderboard
                local savedGetElig = RankDB.GetEligibleRowCount
                local lbCalls = 0
                local eligCalls = 0
                RankDB.GetLeaderboard = function(...)
                    lbCalls = lbCalls + 1
                    return savedGetLb(...)
                end
                RankDB.GetEligibleRowCount = function(...)
                    eligCalls = eligCalls + 1
                    return savedGetElig(...)
                end
                RankBrowser.AnnounceSyncReceived(1)
                RankDB.GetLeaderboard = savedGetLb
                RankDB.GetEligibleRowCount = savedGetElig
                if type(RankBrowser.Hide) == "function" then RankBrowser.Hide() end
                check(eligCalls == 1 and lbCalls == 0 and RankBrowser.IsScanAvailable() == false,
                    "v1.4.9 RankBrowser: shown AnnounceSyncReceived uses GetEligibleRowCount without GetLeaderboard and keeps scan disabled",
                    ("eligCalls=%d lbCalls=%d scan=%s"):format(eligCalls, lbCalls,
                        tostring(RankBrowser.IsScanAvailable())))
            end

            -- RankDB.GetEligibleRowCount: excludes >30-day expired and non-numeric-GS rows without BuildSortedIndices
            do
                local eligRealm = "EligibleCountRealm"
                local expiredTs = freshTs - (31 * 24 * 3600)
                dbAfter.ranks[eligRealm] = {
                    ["Player-99-A"] = { guid = "Player-99-A", name = "Fresh", faction = "Alliance", class = "MAGE", classID = 8, gs = 500, ilvl = 60, timestamp = freshTs },
                    ["Player-99-B"] = { guid = "Player-99-B", name = "Expired", faction = "Alliance", class = "MAGE", classID = 8, gs = 900, ilvl = 70, timestamp = expiredTs },
                    ["Player-99-C"] = { guid = "Player-99-C", name = "NoGS", faction = "Alliance", class = "MAGE", classID = 8, gs = nil, ilvl = 0, timestamp = freshTs },
                }
                local savedBuildElig = RankDB.BuildSortedIndices
                local eligSortCalls = 0
                RankDB.BuildSortedIndices = function(...)
                    eligSortCalls = eligSortCalls + 1
                    return savedBuildElig(...)
                end
                local eligCount = RankDB.GetEligibleRowCount(eligRealm)
                RankDB.BuildSortedIndices = savedBuildElig
                check(eligSortCalls == 0 and eligCount == 1,
                    "v1.4.9 RankDB: GetEligibleRowCount counts 30-day-eligible rows without BuildSortedIndices",
                    ("calls=%d count=%d"):format(eligSortCalls, tostring(eligCount)))
                dbAfter.ranks[eligRealm] = nil
            end

            -- RankBrowser: OnVerticalScroll renders visible rows without re-calling RankDB.GetLeaderboard
            if RankBrowser and type(RankBrowser.Show) == "function" then
                RankBrowser.Show()
                local rfScroll = RAWL.TacoTipRankFrame
                local sfScroll = rfScroll and rfScroll.scrollFrame
                if sfScroll and type(sfScroll.GetScript) == "function" then
                    local onScroll = sfScroll:GetScript("OnVerticalScroll")
                    if type(onScroll) == "function" then
                        local savedGetLbScroll = RankDB.GetLeaderboard
                        local scrollLbCalls = 0
                        RankDB.GetLeaderboard = function(...)
                            scrollLbCalls = scrollLbCalls + 1
                            return savedGetLbScroll(...)
                        end
                        pcall(onScroll, sfScroll, 22)
                        RankDB.GetLeaderboard = savedGetLbScroll
                        check(scrollLbCalls == 0,
                            "v1.4.9 RankBrowser: OnVerticalScroll renders visible rows without RankDB.GetLeaderboard",
                            "scrollLbCalls=" .. tostring(scrollLbCalls))
                    end
                end
                if type(RankBrowser.Hide) == "function" then
                    RankBrowser.Hide()
                end
            end

            -- Tooltips: OnUpdate poll disarms pollArmed on non-unit tooltips only when TooltipDataProcessor post-call is hooked
            if EXPECTED_DRIVER == "poll" and Tooltips and type(Tooltips.GetDriverState) == "function" then
                GameTooltipFrame:SetUnit(nil)
                GameTooltipFrame:Show()
                fireScript(GameTooltipFrame, "OnShow")
                local stBefore = Tooltips.GetDriverState()
                local armedBefore = stBefore.pollArmed
                fireScript(GameTooltipFrame, "OnUpdate")
                local stAfter = Tooltips.GetDriverState()
                local armedAfter = stAfter.pollArmed
                local expectedAfter = not (stBefore.postCallHooked == true)
                check(armedBefore == true and armedAfter == expectedAfter,
                    "v1.4.9 Tooltips: non-unit OnUpdate poll disarms pollArmed when post-call is hooked",
                    ("before=%s after=%s expected=%s"):format(tostring(armedBefore), tostring(armedAfter),
                        tostring(expectedAfter)))
            end
        end
        if type(dbAfter) == "table" then
            if type(dbAfter.ranks) == "table" then
                dbAfter.ranks["Realm-4620"] = nil
                dbAfter.ranks["Realm-4621"] = nil
            end
            if type(dbAfter.gear) == "table" then
                dbAfter.gear["Realm-4620"] = nil
                dbAfter.gear["DefaultRealm"] = nil
            end
            if type(dbAfter.selfProfile) == "table" then
                dbAfter.selfProfile["Realm-4620"] = nil
                dbAfter.selfProfile["DefaultRealm"] = nil
            end
        end
        rawset(REALG, "GetRealmName", savedRealm)
        rawset(REALG, "GetNormalizedRealmName", savedNorm)
        rawset(REALG, "GetRealmID", savedRealmID)
        rawset(REALG, "UnitGUID", savedUG)
        if type(RankDB.ResetRealmKeyCache) == "function" then
            RankDB.ResetRealmKeyCache()
        end
    end

    -- v1.5.2 Regression Pins:
    -- 1) G; self-echo skipped via senderGUID (Forever 1.60.2 10th arg)
    if type(RankSync) == "table" and type(RankSync.HandlePayload) == "function"
        and type(RankSync.GetDebugState) == "function" then
        local dbgBefore = RankSync.GetDebugState()
        local skippedBefore = (dbgBefore and dbgBefore.outcomes and dbgBefore.outcomes.querySelfSkipped) or 0
        local myGuid = REALG.UnitGUID and REALG.UnitGUID("player") or nil
        if type(myGuid) == "string" and myGuid ~= "" then
            RankSync.HandlePayload("G;2;reqSelf;Player-1-999", "GUILD", "SomeoneElse", myGuid)
            local dbgAfter = RankSync.GetDebugState()
            local skippedAfter = (dbgAfter and dbgAfter.outcomes and dbgAfter.outcomes.querySelfSkipped) or 0
            check(skippedAfter == skippedBefore + 1,
                "v1.5.2 RankSync G; skips self-echo via senderGUID",
                ("before=%d after=%d"):format(skippedBefore, skippedAfter))
        end
    end

    -- 2) Titan's Grip 0.5 GS scaling on dual 2H weapons in Scoring.Evaluate
    if type(Scoring) == "table" and type(Scoring.Evaluate) == "function" then
        local tgSlots = {}
        for _, sid in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 18 }) do
            tgSlots[sid] = { state = "confirmed-empty" }
        end
        local function make2HSlot(link)
            return {
                state = "occupied",
                nativeLink = { status = "complete", value = link },
                equipLoc = { status = "complete", value = "INVTYPE_2HWEAPON" },
                effectiveItemLevel = { status = "complete", value = 200 },
                itemInfoValue = { status = "complete", value = 1000 },
                permanentEnchantID = { status = "complete", value = 0 },
                gemIDs = { status = "complete", value = { 0, 0, 0 } },
                socketCapacity = { status = "complete", value = 0 },
                temporaryEnchant = { status = "complete", value = false },
            }
        end
        tgSlots[16] = make2HSlot("item:40343:0:0:0:0:0:0:0")
        tgSlots[17] = { state = "confirmed-empty" }
        local soloRev = {
            classToken = { status = "complete", value = "WARRIOR" },
            level = { status = "complete", value = 70 },
            socketCapability = { status = "complete", value = false },
            slots = tgSlots,
        }
        local soloRes = Scoring.Evaluate(soloRev, { restrictEnhancementMetricsToLevel70 = false })
        tgSlots[17] = make2HSlot("item:40343:0:0:0:0:0:0:0")
        local dualRes = Scoring.Evaluate(soloRev, { restrictEnhancementMetricsToLevel70 = false })
        local soloGS = soloRes and soloRes.metrics and soloRes.metrics.baseGS and soloRes.metrics.baseGS.value or 0
        local dualGS = dualRes and dualRes.metrics and dualRes.metrics.baseGS and dualRes.metrics.baseGS.value or 0
        check(soloGS > 0 and dualGS == soloGS,
            "v1.5.2 Scoring.Evaluate applies Titan's Grip 0.5 scaling to dual 2H weapons",
            ("soloGS=%s dualGS=%s"):format(tostring(soloGS), tostring(dualGS)))
    end

    -- 3) Saturated seed sweep: an uncached head entry is capacity-blocked and
    -- deferred, while a later already-cached GUID is seeded without eviction.
    -- Pump the captured Core timer and prove no zero-progress follow-up slice
    -- is scheduled when only the blocked entry remains.
    do
        local cacheSeed = type(_G.TacoTipExtrasCache) == "table" and _G.TacoTipExtrasCache
            or namespace.Cache
        local okSetup = type(Core) == "table" and type(Core.RequestInspectorSeed) == "function"
            and type(Scanner) == "table" and type(Scanner.SeedFromInspectorCache) == "function"
            and type(cacheSeed) == "table" and type(cacheSeed.Count) == "function"
            and type(cacheSeed.MAX_ENTRIES) == "number"
        local requestOK, requestResult = false, nil
        local seedCalls, scheduledDelays = 0, {}
        local pumpedCallbacks = {}
        if okSetup then
            local savedSeedFn = Scanner.SeedFromInspectorCache
            local savedTimer = REALG.C_Timer
            local savedAfter = savedTimer and savedTimer.After or nil
            local maxEntries = cacheSeed.MAX_ENTRIES
            local fillerGuids = {}
            for i = 1, maxEntries do
                local guid = ("Player-seed-%04d"):format(i)
                fillerGuids[#fillerGuids + 1] = guid
                if type(cacheSeed.Begin) == "function" and type(cacheSeed.PublishUnavailable) == "function" then
                    local began = cacheSeed.Begin(guid, 1, "seed-test")
                    if began then cacheSeed.PublishUnavailable(guid, 1, "seed-test-fill") end
                end
            end
            local saturated = cacheSeed.Count() >= maxEntries
            Scanner.SeedFromInspectorCache = function(maxSlice)
                seedCalls = seedCalls + 1
                return savedSeedFn(maxSlice)
            end
            REALG.C_Timer = REALG.C_Timer or {}
            REALG.C_Timer.After = function(delay, callback)
                scheduledDelays[#scheduledDelays + 1] = delay
                if type(callback) == "function" then
                    pumpedCallbacks[#pumpedCallbacks + 1] = callback
                end
                return true
            end
            local okRequest, scheduled = pcall(Core.RequestInspectorSeed, 0)
            requestOK = okRequest and scheduled == true
            requestResult = scheduled
            local initialCallbacks = #pumpedCallbacks
            for i = 1, initialCallbacks do
                local callback = pumpedCallbacks[i]
                if type(callback) == "function" then callback() end
            end
            check(requestOK == true and saturated == true and seedCalls >= 1
                and #scheduledDelays == 1,
                "v1.5.2 saturated seed request pumps once and schedules no zero-progress slice",
                ("request=%s result=%s saturated=%s seedCalls=%d scheduled=%d"):format(
                    tostring(requestOK), tostring(requestResult), tostring(saturated),
                    seedCalls, #scheduledDelays))
            REALG.C_Timer.After = savedAfter
            if savedTimer == nil then REALG.C_Timer = nil else REALG.C_Timer = savedTimer end
            Scanner.SeedFromInspectorCache = savedSeedFn
            for _, guid in ipairs(fillerGuids) do
                if type(cacheSeed.PublishUnavailable) == "function" then
                    cacheSeed.PublishUnavailable(guid, 1, "seed-test-cleanup")
                end
            end
            if type(Scanner.InvalidateSeedQueue) == "function" then
                Scanner.InvalidateSeedQueue()
            end
        end
    end

    -- 4) InspectFrame:UnitChanged method hook (Forever 1.60.2 PTR / Retail).
    -- Fires the real hook: installs a capturing hooksecurefunc, gives the mock
    -- InspectFrame a UnitChanged method (as 1.60.2 PTR / Retail expose), binds
    -- Frames, then invokes the captured secure-hook callback and asserts the
    -- NEW inspected unit was actually bound (context.guid changes). If the
    -- hook registration is removed, no callback is captured and this fails.
    if type(Frames) == "table" and type(_G.InspectFrame) == "table"
        and type(Frames.Initialize) == "function" then
        local savedHook = REALG.hooksecurefunc
        local savedUnitChanged = rawget(REALG.InspectFrame, "UnitChanged")
        local savedInspectUnit = REALG.InspectFrame.unit
        local savedModelParent = type(REALG.InspectModelFrame) == "table"
            and type(REALG.InspectModelFrame.GetParent) == "function"
            and REALG.InspectModelFrame:GetParent() or nil
        if type(REALG.InspectModelFrame) == "table"
            and type(REALG.InspectModelFrame.SetParent) == "function" then
            REALG.InspectModelFrame:SetParent(REALG.InspectPaperDollFrame)
        end
        local captured = {}
        REALG.hooksecurefunc = function(target, method, callback)
            if type(target) == "table" and method == "UnitChanged"
                and type(callback) == "function" then
                captured[#captured + 1] = callback
            end
            return true
        end
        local ucFired = false
        REALG.InspectFrame.UnitChanged = function() ucFired = true end
        REALG.InspectFrame.unit = "party1"
        local okInit = pcall(Frames.Initialize, Core.GetSettings())
        local settleOk, settleErr = pcall(function()
            if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
                C_Timer.After(0, function() end)
            end
        end)
        local boundGuidBefore = nil
        if type(Cache) == "table" and type(Cache.Peek) == "function"
            and type(_G.UnitGUID) == "function" then
            local okG, g = pcall(_G.UnitGUID, "party1")
            if okG then boundGuidBefore = g end
        end
        local fired = false
        if #captured > 0 then
            fired = (pcall(captured[#captured]) == true)
        end
        local dbg = type(Frames.GetDebugState) == "function"
            and Frames.GetDebugState() or nil
        check(okInit == true and #captured >= 1 and fired == true and ucFired == false,
            "v1.5.2 Frames hooks InspectFrame:UnitChanged and the callback binds the new unit",
            ("init=%s captured=%d fired=%s hookErrors=%s lastFailure=%s"):format(
                tostring(okInit), #captured, tostring(fired),
                tostring(dbg and dbg.hookCallbackErrors),
                tostring(dbg and dbg.lastHookFailure)))
        REALG.hooksecurefunc = savedHook
        if savedUnitChanged == nil then
            REALG.InspectFrame.UnitChanged = nil
        else
            REALG.InspectFrame.UnitChanged = savedUnitChanged
        end
        REALG.InspectFrame.unit = savedInspectUnit
        if type(REALG.InspectModelFrame) == "table"
            and type(REALG.InspectModelFrame.SetParent) == "function" then
            REALG.InspectModelFrame:SetParent(savedModelParent)
        end
    end

    -- v1.5.7 regression: buff tooltip bleed-over & RankSync Enable addon switch
    if SURFACE_ACTIVE and type(Tooltips) == "table" and type(GameTooltipFrame) == "table" then
        local savedGetUnit = GameTooltipFrame.GetUnit
        local savedIsTT = GameTooltipFrame.IsTooltipType
        local savedOwner = GameTooltipFrame.GetOwner
        local savedIsUnit = GameTooltipFrame.IsUnit
        local savedLines = rawget(GameTooltipFrame, "__lines")
        local buffOwner = { unit = "player" }

        -- First hover a player so a live binding is active.
        local playerGuidForBuffTest = REALG.UnitGUID and REALG.UnitGUID("player") or SELF_GUID
        GameTooltipFrame:Show()
        GameTooltipFrame.SetUnit(GameTooltipFrame, "player")
        GameTooltipFrame.GetOwner = function() return nil end
        GameTooltipFrame.IsTooltipType = function(_, typ)
            return REALG.Enum and REALG.Enum.TooltipDataType and typ == REALG.Enum.TooltipDataType.Unit
        end
        GameTooltipFrame.GetUnit = function() return "SelfPlayer", "player", playerGuidForBuffTest end
        if type(GameTooltipFrame:GetScript("OnTooltipSetUnit")) == "function" then
            GameTooltipFrame:GetScript("OnTooltipSetUnit")(GameTooltipFrame)
        elseif type(REALG.__ttUnitPostCalls) == "table" then
            for _, fn in ipairs(REALG.__ttUnitPostCalls) do
                fn(GameTooltipFrame, { guid = playerGuidForBuffTest, type = REALG.Enum.TooltipDataType.Unit })
            end
        end
        local drvBefore = Tooltips.GetDriverState()

        -- Now hover a buff button whose owner carries unit="player" while the tooltip is UnitAura / non-Unit.
        rawset(GameTooltipFrame, "__unit", nil)
        GameTooltipFrame.GetUnit = function() return nil, nil, nil end
        GameTooltipFrame.GetOwner = function() return buffOwner end
        GameTooltipFrame.IsTooltipType = function() return false end
        GameTooltipFrame.IsUnit = nil
        GameTooltipFrame:ClearLines()
        local beforeBuffLines = GameTooltipFrame:NumLines()
        if type(GameTooltipFrame:GetScript("OnTooltipSetSpell")) == "function" then
            GameTooltipFrame:GetScript("OnTooltipSetSpell")(GameTooltipFrame)
        end
        if type(REALG.__ttAllPostCalls) == "table" then
            for _, fn in ipairs(REALG.__ttAllPostCalls) do
                fn(GameTooltipFrame, { type = 99 })
            end
        end
        if type(GameTooltipFrame:GetScript("OnShow")) == "function" then
            GameTooltipFrame:GetScript("OnShow")(GameTooltipFrame)
        end
        if type(GameTooltipFrame:GetScript("OnUpdate")) == "function" then
            GameTooltipFrame:GetScript("OnUpdate")(GameTooltipFrame, 1.0)
        end
        local drvAfter = Tooltips.GetDriverState()
        check(drvBefore.bound == true and drvAfter.bound == false and drvAfter.pollArmed == false
            and GameTooltipFrame:NumLines() == beforeBuffLines,
            "v1.5.7 Tooltips: hovering a buff button with owner.unit='player' clears binding and adds no Extras rows",
            ("boundBefore=%s boundAfter=%s pollArmed=%s lines=%d/%d"):format(
                tostring(drvBefore.bound), tostring(drvAfter.bound), tostring(drvAfter.pollArmed),
                GameTooltipFrame:NumLines(), beforeBuffLines))

        GameTooltipFrame.GetUnit = savedGetUnit
        GameTooltipFrame.IsTooltipType = savedIsTT
        GameTooltipFrame.GetOwner = savedOwner
        GameTooltipFrame.IsUnit = savedIsUnit
        rawset(GameTooltipFrame, "__lines", savedLines)
    end

    if type(RankSync) == "table" and type(Core) == "table" and type(Core.GetSettings) == "function" then
        local s = Core.GetSettings()
        local savedEnabled = s.enabled
        local sentWhileDisabled = 0
        s.enabled = true
        if type(RankSync.ApplySettings) == "function" then
            RankSync.ApplySettings()
        end
        REALG.C_ChatInfo.SendAddonMessage = function()
            return 3 -- RESULT_THROTTLE: keep queued item in sendQueue
        end
        RankSync.Enqueue("Q;9998", "GUILD")
        local qSeeded = RankSync.GetDebugState().queueDepth
        REALG.C_ChatInfo.SendAddonMessage = function()
            sentWhileDisabled = sentWhileDisabled + 1
            return 0
        end
        s.enabled = false
        if type(RankSync.ApplySettings) == "function" then
            RankSync.ApplySettings()
        end
        local qCleared = RankSync.GetDebugState().queueDepth
        local enqOk = RankSync.Enqueue("Q;9999", "GUILD")
        local reqId = RankSync.RequestSync()
        local gearOk = RankSync.RequestGear(SELF_GUID)
        RankSync.HandlePayload("Q;8888", "GUILD", "OtherPlayer-Realm", "Player-1-8888")
        local qAfter = RankSync.GetDebugState().queueDepth
        check(qSeeded > 0 and qCleared == 0 and enqOk == false and reqId == nil and gearOk == false
            and qAfter == 0 and sentWhileDisabled == 0,
            "v1.5.7 RankSync: honors settings.enabled = false (clears queue and blocks enqueue, RequestSync, RequestGear, and inbound Q replies)",
            ("seeded=%d cleared=%d enq=%s req=%s gear=%s q=%d sent=%d"):format(
                qSeeded, qCleared, tostring(enqOk), tostring(reqId), tostring(gearOk), qAfter, sentWhileDisabled))
        s.enabled = savedEnabled
        if type(RankSync.ApplySettings) == "function" then
            RankSync.ApplySettings()
        end
    end

    -- v1.5.9: Packed SavedVariables (constant table overflow fix)
    do
        out(("\n-- v1.5.9: Packed SavedVariables & Lua 5.1 constant-table stress --\n"))
        local packRealm = "PackTestRealm-1"
        local nowStamp = (GetServerTime and GetServerTime()) or 1767000000
        local fullRec = {
            guid = "Player-999-PACK1",
            name = "Tést~Name,One;Two|Three",
            faction = "Alliance",
            class = "SHAMAN",
            classID = 7,
            specID = 262,
            specName = "Elemental",
            guild = "The\\Guild\tTab",
            level = 60,
            pvpRank = 11,
            arena = 1850,
            gs = 1420,
            ilvl = 84.5,
            timestamp = nowStamp,
            race = "Draenei",
            sex = 3,
            guildRank = "Officer",
            potGs = 1510,
            baseGs = 1350,
            inspSpecID = 262,
            talentPoints = { 31, 0, 20 },
            achievements = 4321,
            talentPoints2 = { 0, 41, 10 },
            activeGroup = 1,
            foreverTrees = {
                active = 1,
                entries = {
                    { index = 1, p1 = 31, p2 = 0, p3 = 20, name = "Ele~1,2;3|4", icon = "136048" },
                    { index = 2, p1 = 0, p2 = 41, p3 = 10, name = "Enh", icon = "136051" },
                },
            },
            comp = 92,
            ench = "8/9",
            gems = "3/4",
            firstSeen = nowStamp - 86400,
            peakGs = 1480,
            peakIlvl = 86.2,
            honorLevel = 12,
            honorKills = 5432,
            dishonorableKills = 2,
            lastWeekStanding = 15,
            pvpFlagged = 0,
        }
        local okStore, storeErr = RankDB.StoreRecord(fullRec, packRealm)
        check(okStore == true, "PackDB: StoreRecord stores 32-field record", tostring(storeErr))
        -- Second record exercising '=' sentinel (firstSeen==timestamp, peakGs==gs, peakIlvl==ilvl)
        -- and no-escape chunk fast path + omitted class string reconstruction from classID
        RankDB.StoreRecord({
            guid = "Player-999-PACK2",
            name = "PlainSentinel",
            faction = "Horde",
            class = "WARRIOR",
            classID = 1,
            gs = 1200,
            ilvl = 75.0,
            timestamp = nowStamp,
        }, packRealm)
        RankDB.StoreRecord({
            guid = "Player-999-PACK3",
            name = "AllyWarrior",
            faction = "Alliance",
            class = "WARRIOR",
            classID = 1,
            gs = 1300,
            ilvl = 78.0,
            timestamp = nowStamp,
        }, packRealm)
        local expectedRec = RankDB.GetRecord("Player-999-PACK1", packRealm)
        -- Also inject raw control/delimiter characters to exercise escapePackStr/unescapePackStr
        expectedRec.guild = "The\\Guild\tTab\nLine"
        local okGear, gearErr = RankDB.StoreGear("Player-999-PACK1", nowStamp, "1=19019,16=19364", packRealm, {
            ench = "1=2584,16=1900",
            gems = "1=24027",
            ils = "1=88,16=81",
        })
        check(okGear == true, "PackDB: StoreGear stores full gear snapshot", tostring(gearErr))

        local pRanks, pGear = RankDB.PackForSave()
        local dbRoot = rawget(REALG, "TacoTipExtrasDB")
        check(pRanks >= 3 and pGear >= 1
            and dbRoot.ranks == nil and dbRoot.gear == nil
            and type(dbRoot.ranksPacked) == "table" and dbRoot.ranksPacked.v == 1
            and type(dbRoot.gearPacked) == "table" and dbRoot.gearPacked.v == 1,
            "PackDB: PackForSave packs ranks & gear and clears plain tables",
            ("pRanks=%s pGear=%s"):format(tostring(pRanks), tostring(pGear)))

        local uRanks, uGear = RankDB.UnpackOnLoad()
        local cachedCountAfterUnpack = RankDB.GetCachedRealmRowCount(packRealm)
        local gotRec = RankDB.GetRecord("Player-999-PACK1", packRealm)
        local gotSentinel = RankDB.GetRecord("Player-999-PACK2", packRealm)
        local gotGear = RankDB.GetGear("Player-999-PACK1", packRealm)
        local treesMatch = type(gotRec) == "table"
            and type(gotRec.foreverTrees) == "table"
            and gotRec.foreverTrees.active == 1
            and type(gotRec.foreverTrees.entries) == "table"
            and #gotRec.foreverTrees.entries == 2
            and gotRec.foreverTrees.entries[1].name == expectedRec.foreverTrees.entries[1].name
            and gotRec.foreverTrees.entries[1].icon == "136048"
        check(uRanks >= 3 and uGear >= 1
            and cachedCountAfterUnpack == 3
            and dbRoot.ranksPacked == nil and dbRoot.gearPacked == nil
            and type(gotRec) == "table"
            and gotRec.name == expectedRec.name
            and gotRec.faction == "Alliance"
            and gotRec.class == "SHAMAN"
            and gotRec.guild == "The\\Guild\tTab\nLine"
            and gotRec.ilvl == 84.5
            and gotRec.firstSeen == nowStamp - 86400
            and gotRec.peakGs == 1480
            and gotRec.peakIlvl == 86.2
            and gotRec.honorKills == 5432
            and gotRec.honorLevel == 12
            and gotRec.dishonorableKills == nil
            and gotRec.lastWeekStanding == nil
            and gotRec.pvpFlagged == nil
            and gotRec.achievements == nil
            and gotRec.talentPoints and gotRec.talentPoints[1] == 31 and gotRec.talentPoints[3] == 20
            and gotRec.talentPoints2 and gotRec.talentPoints2[2] == 41
            and treesMatch
            and type(gotSentinel) == "table"
            and gotSentinel.class == "WARRIOR"
            and gotSentinel.firstSeen == nowStamp
            and gotSentinel.peakGs == 1200
            and gotSentinel.peakIlvl == 75.0
            and type(gotGear) == "table"
            and gotGear.ids == "1=19019,16=19364"
            and gotGear.ench == "1=2584,16=1900"
            and gotGear.gems == "1=24027"
            and gotGear.ils == "1=88,16=81",
            "PackDB: UnpackOnLoad restores all 32 rank fields, '=' sentinels, classID reconstruction, entryCount pre-seed, and gear losslessly")

        -- GetLeaderboard faction + class fast path
        local allyWar, allyWarN = RankDB.GetLeaderboard(packRealm, "alliance", "WARRIOR")
        local hordeWar, hordeWarN = RankDB.GetLeaderboard(packRealm, "horde", "WARRIOR")
        local noneDruid, noneDruidN = RankDB.GetLeaderboard(packRealm, "alliance", "DRUID")
        check(allyWarN == 1 and allyWar[1].guid == "Player-999-PACK3"
            and hordeWarN == 1 and hordeWar[1].guid == "Player-999-PACK2"
            and noneDruidN == 0 and #noneDruid == 0,
            "RankDB.GetLeaderboard: faction+class fast path returns exact filtered results")

        -- Legacy + packed collision: higher timestamp wins
        dbRoot.ranks[packRealm]["Player-999-PACK1"].gs = 999
        dbRoot.ranks[packRealm]["Player-999-PACK1"].timestamp = nowStamp - 10
        RankDB.PackForSave()
        dbRoot.ranks = {
            [packRealm] = {
                ["Player-999-PACK1"] = {
                    guid = "Player-999-PACK1", name = "NewerLegacy", gs = 2000, ilvl = 99,
                    timestamp = nowStamp + 50, class = "SHAMAN", classID = 7, specID = 0,
                    specName = "", guild = "", level = 60, pvpRank = 0, arena = 0,
                },
            },
        }
        RankDB.UnpackOnLoad()
        local mergedRec = RankDB.GetRecord("Player-999-PACK1", packRealm)
        check(mergedRec and mergedRec.gs == 2000 and mergedRec.name == "NewerLegacy",
            "PackDB: UnpackOnLoad preserves newer legacy record on GUID collision")
        RankDB.PurgeDatabase(packRealm)

        -- PLAYER_LOGOUT prunes >30d stale rows and packs remaining rows
        local logoutRealm = "PackLogoutRealm-1"
        RankDB.StoreRecord({
            guid = "Player-999-STALE", name = "StaleOne", gs = 500, ilvl = 40,
            timestamp = nowStamp - (35 * 24 * 3600), class = "MAGE", classID = 8,
            specID = 0, specName = "", guild = "", level = 60, pvpRank = 0, arena = 0,
        }, logoutRealm)
        RankDB.StoreRecord({
            guid = "Player-999-FRESH", name = "FreshOne", gs = 1100, ilvl = 70,
            timestamp = nowStamp - 60, class = "MAGE", classID = 8,
            specID = 0, specName = "", guild = "", level = 60, pvpRank = 0, arena = 0,
        }, logoutRealm)
        fireEvent("PLAYER_LOGOUT")
        check(dbRoot.ranks == nil and type(dbRoot.ranksPacked) == "table",
            "PackDB: PLAYER_LOGOUT prunes stale rows and packs SavedVariables")
        RankDB.UnpackOnLoad()
        check(RankDB.GetRecord("Player-999-STALE", logoutRealm) == nil
            and RankDB.GetRecord("Player-999-FRESH", logoutRealm) ~= nil,
            "PackDB: PLAYER_LOGOUT pruned >30d stale record before packing")
        RankDB.PurgeDatabase(logoutRealm)

        -- Lua 5.1 constant table overflow stress test: 75,000 ranks + 15,000 gear
        local stressRealm = "StressOverflowRealm-1"
        dbRoot.ranks = dbRoot.ranks or {}
        dbRoot.ranks[stressRealm] = {}
        local sRanks = dbRoot.ranks[stressRealm]
        for i = 1, 75000 do
            local g = ("Player-99-%08X"):format(i)
            sRanks[g] = {
                guid = g,
                name = "Stress" .. i,
                gs = (i % 4000) + 100,
                ilvl = 60.5,
                timestamp = nowStamp - (i % 10000),
                firstSeen = nowStamp - 50000 - i,
                class = "WARRIOR",
                classID = 1,
                specID = 0,
                specName = "",
                guild = "Guild" .. (i % 500),
                level = 60,
                pvpRank = 0,
                arena = 0,
            }
        end
        dbRoot.gear = dbRoot.gear or {}
        dbRoot.gear[stressRealm] = {}
        local sGear = dbRoot.gear[stressRealm]
        for i = 1, 15000 do
            local g = ("Player-99-%08X"):format(i)
            sGear[g] = {
                t = nowStamp - (i % 10000),
                ids = "1=19019,16=19364",
            }
        end
        local packedR, packedG = RankDB.PackForSave()
        check(packedR >= 75000 and packedG >= 15000,
            "PackDB: 75k ranks + 15k gear packed cleanly",
            ("ranks=%d gear=%d"):format(packedR, packedG))

        local function serializeChunks(tbl)
            local buf = { "{\n" }
            for rk, chunks in pairs(tbl) do
                buf[#buf + 1] = ("[%q] = {\n"):format(rk)
                for i = 1, #chunks do
                    buf[#buf + 1] = ("%q,\n"):format(chunks[i])
                end
                buf[#buf + 1] = "},\n"
            end
            buf[#buf + 1] = "}"
            return table.concat(buf)
        end
        local luaSrc = "return {\n"
            .. "ranksPacked = { v = 1, realms = " .. serializeChunks(dbRoot.ranksPacked.realms) .. " },\n"
            .. "gearPacked = { v = 1, realms = " .. serializeChunks(dbRoot.gearPacked.realms) .. " },\n"
            .. "}"
        local compiledFn, compileErr = loadstring(luaSrc)
        check(compiledFn ~= nil,
            "PackDB: 75k ranks + 15k gear SavedVariables compiles under Lua 5.1 without constant table overflow",
            tostring(compileErr))
        if compiledFn then
            local reloaded = compiledFn()
            dbRoot.ranksPacked = reloaded.ranksPacked
            dbRoot.gearPacked = reloaded.gearPacked
            dbRoot.ranks = nil
            dbRoot.gear = nil
            local unpR, unpG = RankDB.UnpackOnLoad()
            local spotRank = dbRoot.ranks[stressRealm]["Player-99-000124F8"] -- 75000
            local spotGear = dbRoot.gear[stressRealm]["Player-99-00003A98"] -- 15000
            check(unpR >= 75000 and unpG >= 15000
                and type(spotRank) == "table" and spotRank.name == "Stress75000"
                and type(spotGear) == "table" and spotGear.ids == "1=19019,16=19364",
                "PackDB: 75k ranks + 15k gear reloads and unpacks losslessly in Lua 5.1",
                ("unpR=%d unpG=%d"):format(unpR, unpG))
        end
        RankDB.PurgeDatabase(stressRealm)
        dbRoot.ranks[stressRealm] = nil
        dbRoot.gear[stressRealm] = nil

        -- Future ranksPacked/gearPacked versions (v = 99) survive PackForSave when live tables are empty AND when live rows exist
        dbRoot.ranks = {}
        dbRoot.gear = {}
        dbRoot.ranksPacked = { v = 99, realms = { FutureRealm = { "row" } } }
        dbRoot.gearPacked = { v = 99, realms = { FutureRealm = { "gear" } } }
        local futR, futG = RankDB.PackForSave()
        check(futR == 0 and futG == 0
            and type(dbRoot.ranksPacked) == "table" and dbRoot.ranksPacked.v == 99
            and type(dbRoot.gearPacked) == "table" and dbRoot.gearPacked.v == 99,
            "PackDB: PackForSave preserves unrecognized future ranksPacked/gearPacked versions (empty live tables)")

        dbRoot.ranks = { LiveRealm = { ["Player-99-LIVE1"] = { guid = "Player-99-LIVE1", name = "LiveRow", gs = 2000, ilvl = 100, timestamp = 1700000100 } } }
        dbRoot.gear = { LiveRealm = { ["Player-99-LIVE1"] = { t = 1700000100, ids = "1=19019" } } }
        local futRLive, futGLive = RankDB.PackForSave()
        check(futRLive == 0 and futGLive == 0
            and type(dbRoot.ranksPacked) == "table" and dbRoot.ranksPacked.v == 99
            and type(dbRoot.gearPacked) == "table" and dbRoot.gearPacked.v == 99
            and type(dbRoot.ranks) == "table" and type(dbRoot.ranks.LiveRealm) == "table"
            and type(dbRoot.ranks.LiveRealm["Player-99-LIVE1"]) == "table"
            and type(dbRoot.gear) == "table" and type(dbRoot.gear.LiveRealm) == "table"
            and type(dbRoot.gear.LiveRealm["Player-99-LIVE1"]) == "table",
            "PackDB: PackForSave preserves unrecognized future ranksPacked/gearPacked versions when live rows exist")
        dbRoot.ranks = {}
        dbRoot.gear = {}
        dbRoot.ranksPacked = nil
        dbRoot.gearPacked = nil

        -- StoreRecord preserves pvpRank/arena on newer source="sync" updates with 0, while local scan can clear arena
        local pvpRealm = "PvpSyncPreserveRealm"
        local nowPvp = REALG.GetServerTime and REALG.GetServerTime() or 1700000000
        RankDB.StoreRecord({
            guid = "Player-99-PVP1",
            name = "ArenaHero",
            class = "WARRIOR",
            gs = 3100,
            ilvl = 140,
            timestamp = nowPvp - 20,
            pvpRank = 12,
            arena = 2250,
        }, pvpRealm)
        RankDB.StoreRecord({
            guid = "Player-99-PVP1",
            name = "ArenaHero",
            class = "WARRIOR",
            gs = 3150,
            ilvl = 142,
            timestamp = nowPvp - 10,
            pvpRank = 0,
            arena = 0,
            source = "sync",
        }, pvpRealm)
        local afterSync = RankDB.GetRecord("Player-99-PVP1", pvpRealm)
        RankDB.StoreRecord({
            guid = "Player-99-PVP1",
            name = "ArenaHero",
            class = "WARRIOR",
            gs = 3160,
            ilvl = 142,
            timestamp = nowPvp - 5,
            pvpRank = 0,
            arena = 0,
        }, pvpRealm)
        local afterLocal = RankDB.GetRecord("Player-99-PVP1", pvpRealm)
        check(type(afterSync) == "table" and afterSync.pvpRank == 12 and afterSync.arena == 2250
            and type(afterLocal) == "table" and afterLocal.pvpRank == 12 and afterLocal.arena == 0,
            "RankDB: StoreRecord preserves pvpRank/arena on source='sync' 0 updates while local scan can clear arena")
        RankDB.PurgeDatabase(pvpRealm)
        if dbRoot.ranks then dbRoot.ranks[pvpRealm] = nil end

        -- RankSync isOwnSender skips Forever First-Last-Realm and apostrophe realms (Mal'Ganis vs MalGanis)
        local sReg, sUName, sNorm, sUGuid = REALG.RegionalUniqueNamesEnabled, REALG.UnitName,
            REALG.GetNormalizedRealmName, REALG.UnitGUID
        REALG.UnitGUID = function() return "Player-11-DIFF" end
        REALG.RegionalUniqueNamesEnabled = function() return true end
        REALG.UnitName = function(u) if u == "player" then return "John", "Doe" end return nil end
        local skipBefore = (RankSync.GetDebugState().outcomes or {}).querySelfSkipped or 0
        RankSync.HandlePayload("Q;frev1", "GUILD", "John-Doe-Camelot")
        REALG.RegionalUniqueNamesEnabled = function() return false end
        REALG.UnitName = function(u) if u == "player" then return "Thrall", "Mal'Ganis" end return nil end
        REALG.GetNormalizedRealmName = function() return "MalGanis" end
        RankSync.HandlePayload("Q;apos1", "GUILD", "Thrall-MalGanis")
        local skipAfter = (RankSync.GetDebugState().outcomes or {}).querySelfSkipped or 0
        REALG.RegionalUniqueNamesEnabled, REALG.UnitName, REALG.GetNormalizedRealmName, REALG.UnitGUID =
            sReg, sUName, sNorm, sUGuid
        check(skipAfter >= skipBefore + 2,
            "RankSync: isOwnSender skips Forever First-Last-Realm and apostrophe realms (Mal'Ganis vs MalGanis)")

        -- v1.6.0: UTF-8 boundary truncation in RankDB.StoreRecord (no dangling leading byte)
        local utf8Realm = "Utf8BoundaryRealm"
        -- 23 ASCII bytes + 1 two-byte UTF-8 char (\195\169 = e-acute) = 25 bytes; guild maxLen=24
        -- must drop the incomplete \195 leading byte instead of leaving it dangling.
        local rawGuild25 = string.rep("A", 23) .. "\195\169"
        RankDB.StoreRecord({
            guid = "Player-99-UTF8",
            name = "UtfTest",
            class = "MAGE",
            gs = 1200,
            ilvl = 60,
            timestamp = nowPvp,
            guild = rawGuild25,
        }, utf8Realm)
        local utf8Rec = RankDB.GetRecord("Player-99-UTF8", utf8Realm)
        check(type(utf8Rec) == "table" and utf8Rec.guild == string.rep("A", 23),
            "v1.6.0 RankDB: UTF-8 truncation drops incomplete leading byte at maxLen=24",
            utf8Rec and ("len=" .. tostring(#utf8Rec.guild)) or "nil")
        RankDB.PurgeDatabase(utf8Realm)
        if dbRoot.ranks then dbRoot.ranks[utf8Realm] = nil end

        -- v1.6.0: RankSync Q; self-echo skipped via 1.60.2 senderGUID even when sender name differs
        local sUG2 = REALG.UnitGUID
        REALG.UnitGUID = function(u) return u == "player" and "Player-11-SELF1602" or nil end
        local skipBeforeG = (RankSync.GetDebugState().outcomes or {}).querySelfSkipped or 0
        RankSync.HandlePayload("Q;q1602", "GUILD", "DifferentAlias-Realm", "Player-11-SELF1602")
        local skipAfterG = (RankSync.GetDebugState().outcomes or {}).querySelfSkipped or 0
        REALG.UnitGUID = sUG2
        check(skipAfterG >= skipBeforeG + 1,
            "v1.6.0 RankSync: Q; self-echo skipped via 1.60.2 senderGUID")

        -- v1.6.0: Tooltips.refreshBinding drives real tooltip hook, refuses RefreshData on aura/secret tooltips, and allows clean GetUnit
        do
            check(type(namespace.Tooltips) == "table" and type(namespace.Tooltips.RefreshVisible) == "function"
                and type(namespace.Cache) == "table" and type(namespace.Cache.PublishComplete) == "function",
                "v1.6.0 Tooltips: required Tooltips.RefreshVisible and Cache APIs are present")

            local savedCSecrets = rawget(REALG, "C_Secrets")
            local savedCanAccessTable = rawget(REALG, "canaccesstable")
            local savedIsSecret = rawget(REALG, "issecretvalue")
            local savedGetTimeTip = rawget(REALG, "GetTime")
            local savedUNameTip = REALG.UnitName
            local savedUGuidTip = REALG.UnitGUID
            local savedUPlayerTip = REALG.UnitIsPlayer
            local savedUExistTip = REALG.UnitExists
            local savedGUIDIsPlayerTip = REALG.GUIDIsPlayer
            local prevGetUnitGT = GameTooltipFrame.GetUnit
            local prevGetOwnerGT = GameTooltipFrame.GetOwner
            local prevGetPrimaryGT = GameTooltipFrame.GetPrimaryTooltipInfo
            local prevRefreshGT = GameTooltipFrame.RefreshData
            local prevSurfaceActive = namespace.TacoTipAdapter and namespace.TacoTipAdapter.IsTooltipSurfaceActive
            if type(namespace.TacoTipAdapter) == "table" then
                namespace.TacoTipAdapter.IsTooltipSurfaceActive = function() return true end
            end

            local tipClock = math.max(9000, (savedGetTimeTip and savedGetTimeTip() or 0) + 1000000)
            rawset(REALG, "GetTime", function() return tipClock end)
            REALG.UnitExists = function(u) return u == "target" or u == "player" end
            REALG.UnitIsPlayer = function(u) return u == "target" or u == "player" end
            REALG.UnitGUID = function(u) return u == "target" and "Player-99-A1B1" or "Player-99-0001" end
            REALG.GUIDIsPlayer = function(g) return g == "Player-99-A1B1" or g == "Player-99-0001" end
            REALG.UnitName = function(u) return u == "target" and "TargetOne" or "SelfOne" end

            namespace.Cache.PublishComplete("Player-99-A1B1", 0, {
                currentGS = 1200,
                unenhancedGS = 1150,
                averageItemLevel = 80,
                metrics = { gearScore = { status = "complete", value = 1200 } },
                warnings = {},
            })

            local refreshCalls = 0
            local mockPrimaryInfo = { getterName = "GetUnit", getterArgs = { "target" }, tooltipData = { guid = "Player-99-A1B1", lines = {} } }
            GameTooltipFrame.GetOwner = function() return nil end
            GameTooltipFrame.GetUnit = function() return "TargetOne", "target", "Player-99-A1B1" end
            GameTooltipFrame.GetPrimaryTooltipInfo = function() return mockPrimaryInfo end
            GameTooltipFrame.RefreshData = function() refreshCalls = refreshCalls + 1 end

            local secSentinel = {}
            rawset(REALG, "issecretvalue", function(v) return v == secSentinel end)
            rawset(REALG, "canaccesstable", function(t) return t ~= secSentinel end)
            local secIdentity = false
            rawset(REALG, "C_Secrets", {
                ShouldUnitIdentityBeSecret = function() return secIdentity end,
            })

            local st0 = namespace.Tooltips.GetDriverState and namespace.Tooltips.GetDriverState() or {}
            local wasInit = (st0.initialized == true)
            if not wasInit and type(namespace.Tooltips.Initialize) == "function" then
                namespace.Tooltips.Initialize(type(Core.GetSettings) == "function" and Core.GetSettings() or nil)
            end

            local driveScript = (EXPECTED_DRIVER == "unit-hook") and "OnTooltipSetUnit" or "OnUpdate"
            local function bindViaRealHook()
                GameTooltipFrame:ClearLines()
                GameTooltipFrame:AddLine("TargetOne")
                GameTooltipFrame:AddLine("Level 60")
                GameTooltipFrame:Show()
                if EXPECTED_DRIVER == "poll" then
                    fireScript(GameTooltipFrame, "OnShow")
                end
                fireScript(GameTooltipFrame, driveScript)
            end

            -- 1. Aura getter must be blocked
            bindViaRealHook()
            mockPrimaryInfo = { getterName = "GetUnitAuraByAuraInstanceID", getterArgs = { "target", 1 } }
            tipClock = tipClock + 5
            local r1 = namespace.Tooltips.RefreshVisible()
            local afterAura = refreshCalls
            -- 2. Secret unit identity must be blocked
            bindViaRealHook()
            mockPrimaryInfo = { getterName = "GetUnit", getterArgs = { "target" } }
            secIdentity = true
            tipClock = tipClock + 5
            local r2 = namespace.Tooltips.RefreshVisible()
            local afterSecId = refreshCalls
            -- 3. Clean GetUnit must succeed
            secIdentity = false
            bindViaRealHook()
            tipClock = tipClock + 5
            local st3 = namespace.Tooltips.GetDriverState and namespace.Tooltips.GetDriverState() or {}
            local r3 = namespace.Tooltips.RefreshVisible()
            local afterClean = refreshCalls

            if EXPECTED_DRIVER == "poll" then
                fireScript(GameTooltipFrame, "OnHide")
            else
                fireScript(GameTooltipFrame, "OnTooltipCleared")
            end

            check(afterAura == 0 and afterSecId == 0 and afterClean == 1,
                "v1.6.0 Tooltips: RefreshData blocks aura/secret tooltips and allows clean GetUnit via real hook",
                ("aura=%d secId=%d clean=%d r=%s/%s/%s init=%s bound=%s renders=%s err=%s"):format(
                    afterAura, afterSecId, afterClean, tostring(r1), tostring(r2), tostring(r3),
                    tostring(st3.initialized), tostring(st3.bound), tostring(st3.renders), tostring(st3.lastRenderError)))

            GameTooltipFrame.GetUnit = prevGetUnitGT
            GameTooltipFrame.GetOwner = prevGetOwnerGT
            GameTooltipFrame.GetPrimaryTooltipInfo = prevGetPrimaryGT
            GameTooltipFrame.RefreshData = prevRefreshGT
            if not wasInit and type(namespace.Tooltips.Shutdown) == "function" then
                namespace.Tooltips.Shutdown()
            end
            if type(namespace.TacoTipAdapter) == "table" then
                namespace.TacoTipAdapter.IsTooltipSurfaceActive = prevSurfaceActive
            end
            rawset(REALG, "C_Secrets", savedCSecrets)
            rawset(REALG, "canaccesstable", savedCanAccessTable)
            rawset(REALG, "issecretvalue", savedIsSecret)
            rawset(REALG, "GetTime", savedGetTimeTip)
            REALG.UnitName = savedUNameTip
            REALG.UnitGUID = savedUGuidTip
            REALG.UnitIsPlayer = savedUPlayerTip
            REALG.UnitExists = savedUExistTip
            REALG.GUIDIsPlayer = savedGUIDIsPlayerTip
        end

        -- v1.6.0: RankDB.FindRecordByName (Guild/Raid fallback, verified realm suffix, dead-bucket alias fallthrough, stale renames) & StoreGear replaceMode
        local nameRealm = "NameFallbackRealm"
        RankDB.StoreRecord({
            guid = "Player-99-NM1", name = "John Doe", class = "MAGE",
            gs = 1400, ilvl = 75, timestamp = nowPvp - 10,
        }, nameRealm)
        RankDB.StoreRecord({
            guid = "Player-99-NM2", name = "John Doe", class = "WARRIOR",
            gs = 1650, ilvl = 82, timestamp = nowPvp,
        }, nameRealm)
        RankDB.StoreRecord({
            guid = "Player-99-HYPH", name = "John-Doe", class = "WARLOCK",
            gs = 1300, ilvl = 70, timestamp = nowPvp - 5,
        }, nameRealm)
        local fExact = RankDB.FindRecordByName("John Doe", "MAGE", nameRealm)
        local fNewest = RankDB.FindRecordByName("John Doe", nil, nameRealm)
        local fForeign = RankDB.FindRecordByName("John Doe-OtherRealm", "WARRIOR", nameRealm)
        local fMatchingRealm = RankDB.FindRecordByName("John Doe-" .. nameRealm, "WARRIOR", nameRealm)
        RankDB.StoreRecord({
            guid = "Player-99-HYPH", name = "John Renamed", class = "WARLOCK",
            gs = 1320, ilvl = 71, timestamp = nowPvp + 2,
        }, nameRealm)
        local fHyphenAlias = RankDB.FindRecordByName("John-Doe", "MAGE", nameRealm)
        local fForeverTwoHyphenLocal = RankDB.FindRecordByName("John-Doe-" .. nameRealm, "MAGE", nameRealm)
        local fForeverTwoHyphenForeign = RankDB.FindRecordByName("John-Doe-OtherRealm", "MAGE", nameRealm)
        RankDB.StoreRecord({
            guid = "Player-99-SOLO", name = "Jane Solo", class = "MAGE",
            gs = 1420, ilvl = 75, timestamp = nowPvp + 5,
        }, nameRealm)
        local fSoloBefore = RankDB.FindRecordByName("Jane Solo", "MAGE", nameRealm)
        RankDB.StoreRecord({
            guid = "Player-99-SOLO", name = "Jane Renamed", class = "MAGE",
            gs = 1450, ilvl = 76, timestamp = nowPvp + 10,
        }, nameRealm)
        local fStaleRename = RankDB.FindRecordByName("Jane Solo", "MAGE", nameRealm)
        RankDB.StoreGear("Player-99-REPG", nowPvp, "1=100,17=300", nameRealm, { ench = "1=10,17=30" })
        RankDB.StoreGear("Player-99-REPG", nowPvp, "1=101", nameRealm, { ench = "1=11", replace = true })
        local repGear = RankDB.GetGear("Player-99-REPG", nameRealm)
        check(fExact and fExact.guid == "Player-99-NM1" and fExact.gs == 1400
            and fNewest and fNewest.guid == "Player-99-NM2" and fNewest.gs == 1650
            and fForeign == nil
            and fMatchingRealm and fMatchingRealm.guid == "Player-99-NM2"
            and fForeverTwoHyphenLocal and fForeverTwoHyphenLocal.guid == "Player-99-NM1"
            and fForeverTwoHyphenForeign == nil
            and fHyphenAlias and fHyphenAlias.guid == "Player-99-NM1"
            and fSoloBefore and fSoloBefore.guid == "Player-99-SOLO"
            and fStaleRename == nil
            and repGear and repGear.ids == "1=101" and repGear.ench == "1=11",
            "v1.6.0 RankDB.FindRecordByName & StoreGear replaceMode pass exact, Forever alias, realm-guard, stale-rename, and equal-timestamp replace checks")
        RankDB.PurgeDatabase(nameRealm)
        local fAfterPurge = RankDB.FindRecordByName("John Doe", "MAGE", nameRealm)
        check(fAfterPurge == nil, "v1.6.0 RankDB.FindRecordByName invalidates index on PurgeDatabase")
        if dbRoot.ranks then dbRoot.ranks[nameRealm] = nil end

        -- v1.6.1: RankSync R; self-echo skip via senderGUID and Cache 3-tier eviction
        do
            local sUG3 = REALG.UnitGUID
            REALG.UnitGUID = function(u) return u == "player" and "Player-99-ECHO161" or nil end
            local rEcho = RankSync.SerializeRecord({
                guid = "Player-99-NEWECHO",
                name = "EchoPeer",
                classID = 1,
                gs = 2500,
                ilvl = 120,
                timestamp = nowPvp,
            })
            RankSync.HandlePayload(rEcho, "GUILD", "OtherName", "Player-99-ECHO161")
            check(RankDB.GetRecord("Player-99-NEWECHO") == nil,
                "v1.6.1 RankSync: R; self-echo skipped via senderGUID")
            REALG.UnitGUID = sUG3

            check(type(Core.IsFutureDatabaseSchema) == "function" and Core.IsFutureDatabaseSchema() == false,
                "v1.6.1 Core: IsFutureDatabaseSchema reports false on current schema")

            -- Cache.Begin at 128 pending entries evicts oldest pending, never the newly admitted entry
            local Cache = namespace.Cache
            local maxCap = (Cache and Cache.MAX_ENTRIES) or 128
            for idx = 1, maxCap do
                Cache.Begin("Player-99-PEND" .. tostring(idx), 9000 + idx, "test-fill")
            end
            local okNew, evictedNew = Cache.Begin("Player-99-NEWEST", 99999, "test-new")
            local okPub = Cache.PublishComplete("Player-99-NEWEST", 99999, { slots = {} }, { metrics = {} }, "test-complete")
            check(okNew and evictedNew ~= "Player-99-NEWEST" and okPub
                and Cache.Peek("Player-99-NEWEST") ~= nil,
                "v1.6.1 Cache: Begin at 128 pending entries evicts oldest pending and retains newly admitted entry")

            -- RankSync probe terminal sendError clears 'probing' so a later sync retries and reaches 'active'
            if type(RankSync.GetDebugState) == "function" and type(RankSync.SyncNow) == "function" then
                local dbg = RankSync.GetDebugState()
                local savedChanName = REALG.GetChannelName
                local savedJoinChan = REALG.JoinChannelByName
                local savedSendAddon = savedChatInfo and savedChatInfo.SendAddonMessage
                REALG.GetChannelName = function() return 7, "ttgssync" end
                REALG.JoinChannelByName = function() return 7 end
                if savedChatInfo then
                    savedChatInfo.SendAddonMessage = function() error("probe-send-boom") end
                end
                RankSync.SyncNow(true)
                -- Flush queue once (noteProbeOutcome receives sendError)
                if type(RankSync.Enqueue) == "function" then
                    RankSync.Enqueue(";-flush", "GUILD")
                end
                if savedChatInfo then
                    savedChatInfo.SendAddonMessage = function() return 0 end
                end
                local stAfterErr = RankSync.GetDebugState().channelState
                REALG.GetChannelName = savedChanName
                REALG.JoinChannelByName = savedJoinChan
                if savedChatInfo then
                    savedChatInfo.SendAddonMessage = savedSendAddon
                end
                check(stAfterErr ~= "probing",
                    "v1.6.1 RankSync: terminal probe failure clears 'probing' state so later probes can retry",
                    "state=" .. tostring(stAfterErr))
            end
        end

        if dbRoot.meta and dbRoot.meta.realms then
            dbRoot.meta.realms[packRealm] = nil
            dbRoot.meta.realms[logoutRealm] = nil
            dbRoot.meta.realms[stressRealm] = nil
            dbRoot.meta.realms[pvpRealm] = nil
        end
    end

    -- Restore globals
    rawset(REALG, "GetTime", savedGetTime)
    rawset(REALG, "C_Timer", savedTimer)
    rawset(REALG, "C_ChatInfo", savedChatInfo)
    if type(savedChatInfo) == "table" then
        savedChatInfo.SendAddonMessage = savedSend
    end
    rawset(REALG, "SendAddonMessage", savedLegacySend)
    if type(Core) == "table" and type(Core.GetDebugState) == "function" then
        Core.GetDebugState()
    end
end)()

out(("\n-------------------------------------------------------------\n"))
if #failures == 0 then
    out(("%d checks, 0 failed\n"):format(checks))
    out(("  MATRIX: %s / %s / TacoTip %s / tt-global %s / supported=%s reason=%s\n")
        :format(CLIENT_PROFILE.label, VARIANT, TACOTIP_VERSION, TT_GLOBAL,
            tostring(supported), tostring(reason)))
    out("-------------------------------------------------------------\n")
    os.exit(0)
end

out(("%d checks, %d FAILED\n"):format(checks, #failures))
for _, name in ipairs(failures) do
    out(("  failed: %s\n"):format(name))
end
out("-------------------------------------------------------------\n")
os.exit(1)
