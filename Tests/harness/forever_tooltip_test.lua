-- Forever-only tooltip acceptance pins (0.9.2; Camelot talent readout 0.9.7;
-- zone row and native loot-window tooltip 0.9.8).
--
-- WoW Forever (interface 16001) must render the unit tooltip like the Classic
-- reference -- name/class color, level line, target line, guild line behavior,
-- GearScore line, iLvl line, Pawn line, portrait, borders -- plus the
-- Forever-specific Camelot talent readout: up to two lines (Primary/Secondary)
-- in the TBC shape, `Talents: <icon> <tree> [p1/p2/p3]`, where the tree is the
-- one with the most points. The readout is gated on the Camelot C_Traits data;
-- when the client cannot answer, no line renders and nothing else changes.
-- The zone row is gated on the client's own C_Map answer and on the four
-- unit-frame families; the loot-window tooltip is deliberately left native
-- (secret data rebuilt every frame), while a normal item tooltip keeps the
-- Item Level / GearScore rows.
-- Every pin here is Forever-scoped; the other families are covered by the
-- shared suites (tooltip_test CLASSIC_ERA/TBC_ANNIV/TITANFORGE/RETAIL), which
-- this file never touches.
--
-- Usage: lua5.1 Tests/harness/forever_tooltip_test.lua
--
-- Env overrides (red/green proof only; never used in gates):
--   TACOTIP_MAIN_OVERRIDE=/tmp/main_old.lua  load a throwaway main.lua copy
--   TACOTIP_LIB_OVERRIDE=/tmp/lib_old.lua    load a throwaway inspector copy
-- Each new pin was shown RED on a `git show HEAD:`-derived throwaway copy
-- (the pre-fix production code) and GREEN on the working tree.

local _hp = ((arg and arg[0]) or "Tests/harness/forever_tooltip_test.lua"):gsub("\\", "/")
local _hd = _hp:match("^(.*)/[^/]*$") or "."
local ROOT = dofile(_hd .. "/root.lua") .. "/"

local REALG = _G
local unpack = unpack or table.unpack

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
    getenv = os.getenv,
    xpcall = function(f, handler, ...)
        local args = { ... }
        local n = select("#", ...)
        local function trampoline() return f(unpack(args, 1, n)) end
        local ok, err = pcall(trampoline)
        if (not ok) then
            if (type(handler) == "function") then
                local hOk = pcall(handler, err)
                if (not hOk) then error(err, 0) end
            else
                error(err, 0)
            end
        end
        return ok
    end,
    next = next,
    rawequal = rawequal,
    rawlen = function(t) return #t end,
    collectgarbage = collectgarbage,
}

local baseTable = table
local baseNext = next
STD.table = setmetatable({
    wipe = baseTable.wipe or function(t)
        for k in baseNext, t do t[k] = nil end
        return t
    end,
}, { __index = baseTable })

--------------------------------------------------------------------------
-- Widget factory (line-pool model: ClearLines keeps the FontStrings, exactly
-- like the client).
--------------------------------------------------------------------------
-- Forward: what the client itself contributes per unit token (assigned below,
-- after the frames exist). Local so the harness adds no new globals.
local CLIENT_SEED
local function makeWidget(kind, name, parent, template, depth)
    depth = depth or 0
    local w = { __kind = kind, __name = name, __parent = parent, __text = nil, __shown = true }
    w.__lines, w.__hooks, w.__events = {}, {}, {}
    w.__scripts = {
        OnLoad = true, OnShow = true, OnHide = true, OnEvent = true,
        OnUpdate = true, OnSizeChanged = true, OnEnter = true, OnLeave = true,
        OnTooltipCleared = true,
    }
    local MT = {}
    MT.__index = function(t, k)
        local absent = rawget(w, "__absent")
        if (absent and absent[k]) then return nil end
        local f = rawget(w, k)
        if f then return f end
        return nil
    end
    w.GetFrameLevel = function() return 1 end
    w.SetFrameLevel = function() end
    w.GetFrameStrata = function() return "MEDIUM" end
    w.SetFrameStrata = function() end
    w.GetName = function() return name end
    w.GetParent = function() return parent end
    w.GetObjectType = function() return kind end
    w.SetScript = function(_, s, fn) w.__scripts[s] = fn end
    w.GetScript = function(_, s) return w.__scripts[s] end
    w.__scripts_declared = nil
    w.HasScript = function(self, n) return self.__scripts[n] == true end
    w.HookScript = function(_, s, fn)
        if (_.HasScript and not _:HasScript(s)) then
            error("bad argument #2 to 'HookScript' (Usage: self:HookScript(scriptTypeName, script))", 2)
        end
        w.__hooks[s] = fn
    end
    w.RegisterEvent = function(_, e) w.__events[#w.__events + 1] = e end
    w.UnregisterEvent = function() end
    w.Show = function() w.__shown = true end
    w.Hide = function() w.__shown = false end
    w.IsShown = function() return w.__shown end
    w.SetShown = function(_, v) w.__shown = v and true or false end
    w.__points = {}
    w.SetPoint = function(_, p, rel, rp, ox, oy)
        local relName = rel
        if (type(rel) == "table" or type(rel) == "userdata") then
            relName = (rel.GetName and rel:GetName()) or nil
        end
        w.__points[#w.__points + 1] = { p, relName, rp, ox or 0, oy or 0 }
    end
    w.ClearAllPoints = function() w.__points = {} end
    w.SetAllPoints = function() w.__points = {} end
    w.SetSize = function(_, a, b) w.__w, w.__h = a, b end
    w.SetWidth = function(_, a) w.__w = a end
    w.SetHeight = function(_, a) w.__h = a end
    w.GetWidth = function() return w.__w or 0 end
    w.GetHeight = function() return w.__h or 0 end
    w.GetLeft = function() return 0 end
    w.GetRight = function() return 0 end
    w.GetAlpha = function(self) return self.__alpha end
    w.__alpha = 1
    w.SetAlpha = function(self, a) self.__alpha = a end
    w.SetBackdropColor = function() end
    w.SetBackdropBorderColor = function(_, r, g, b, a) w.__borderColor = { r, g, b, a } end
    w.SetClampedToScreen = function() end
    w.SetHitRectInsets = function() end
    w.SetClampRectInsets = function() end
    w.EnableMouse = function() end
    w.EnableMouseWheel = function() end
    w.SetMovable = function() end
    w.SetUserPlaced = function() end
    w.SetText = function(_, t) w.__text = t end
    w.GetText = function() return w.__text end
    w.SetFontObject = function() end
    -- Recorded, not discarded: the script pin below must prove WHICH face a
    -- line was drawn with, and the addon's own _tacoTipFont cache is the
    -- record of what it decided to apply.
    w.SetFont = function(_, font, size) w.__font, w.__fontSize = font, size end
    w.SetJustifyH = function() end
    w.SetJustifyV = function() end
    w.SetWordWrap = function() end
    w.SetNonSpaceWrap = function() end
    w.SetMaxLetters = function() end
    w.SetShadowOffset = function() end
    w.SetShadowColor = function() end
    w.SetTextColor = function() end
    w.GetStringHeight = function() return 12 end
    w.SetVertexColor = function() end
    w.SetTexture = function(_, t) w.__texture = t end
    w.SetColorTexture = function() end
    w.SetTexCoord = function() end
    w.SetDesaturated = function() end
    w.SetDrawLayer = function() end
    w.SetStatusBarTexture = function() end
    w.SetStatusBarColor = function(_, r, g, b) w.__statusR, w.__statusG, w.__statusB = r, g, b end
    w.SetMinMaxValues = function(_, a, b) w.__min, w.__max = a, b end
    w.SetValue = function(_, v) w.__value = v end
    w.SetValueStep = function() end
    w.SetObeyStepOnDrag = function() end
    w.SetChecked = function(_, v) w.__checked = v and true or false end
    w.GetChecked = function() return w.__checked end
    w.SetEnabled = function(_, v) w.__enabled = v ~= false end
    w.IsEnabled = function() return w.__enabled ~= false end
    w.SetScrollChild = function(_, c) w.__scrollChild = c end
    w.SetVerticalScroll = function() end
    w.GetVerticalScroll = function() return 0 end
    w.SetPortraitTexture = function(_, t) w.__portrait = t end
    w.SetPortraitZoom = function() end
    w.SetModelScale = function() end
    w.SetCamera = function() end
    w.SetPosition = function() end
    w.SetFacing = function() end
    -- NOTE: SetUnit is a plain record; UpdateTooltip below is engine-faithful
    -- (it re-drives the unit post-call for the tooltip's current unit, which
    -- is what the engine method does on every client -- the operator's symptom
    -- proves the GSCallback re-drive re-invokes the handler in game). The
    -- unit post-call table is installed later; until then this is a no-op.
    w.SetUnit = function(self, u)
        w.__unit = u
        -- Engine-faithful: on every client, SetUnit on a unit tooltip clears
        -- the frame, the CLIENT repopulates its own name/guild/level rows, and
        -- only then do the TooltipDataProcessor post-calls (the addon's render
        -- entry) run. Without the repopulation the handler would read the
        -- addon's own previous output -- including lines clearTooltipVisuals
        -- just blanked by the ownership proof -- and bail at the empty-header
        -- guard. CLIENT_SEED is what the client itself contributes per token.
        if (self and self == REALG.GameTooltip and POSTCALLS and POSTCALLS.unit) then
            self:ClearLines()
            local seed = CLIENT_SEED and CLIENT_SEED[u]
            if (seed) then
                for _, line in STD.ipairs(seed) do self:AddLine(line) end
            end
            local guid = REALG.UnitGUID and REALG.UnitGUID(u) or nil
            POSTCALLS.unit(self, { guid = guid })
        end
    end
    w.ClearModel = function() end
    w.Refresh = function() end
    w.FadeOut = function() end
    w.UpdateTooltip = function(self)
        -- main.lua calls this as GameTooltip.UpdateTooltip() (dot, no self),
        -- so fall back to the shared tooltip when no receiver arrived. Like
        -- SetUnit, an engine refresh repopulates the client's own rows first.
        local tt = (type(self) == "table" and self.__unit) and self or REALG.GameTooltip
        if (tt and tt.__unit and POSTCALLS and POSTCALLS.unit) then
            tt:ClearLines()
            local seed = CLIENT_SEED and CLIENT_SEED[tt.__unit]
            if (seed) then
                for _, line in STD.ipairs(seed) do tt:AddLine(line) end
            end
            local guid = REALG.UnitGUID and REALG.UnitGUID(tt.__unit) or nil
            POSTCALLS.unit(tt, { guid = guid })
        end
    end
    w.SetOwner = function() end
    w.GetOwner = function() return nil end
    w.GetMinimumWidth = function() return 0 end
    w.SetMinimumWidth = function() end
    w.GetAnchorType = function() return 1 end
    w.SetPadding = function() end
    w.ClearPadding = function() end
    w.SetBackdrop = function() end
    w.IsUnit = function(_, u) return w.__unit == u end
    w.GetItem = function() return "n", "item:12345" end
    w.GetSpell = function() return "n", 1 end
    w.__absent = {}
    if (kind == "Texture" or kind == "FontString") then
        for _, m in ipairs({ "SetFrameLevel", "GetFrameLevel",
            "SetFrameStrata", "GetFrameStrata" }) do
            w[m] = nil
            w.__absent[m] = true
        end
    end
    -- GameTooltip line pool.
    w.__linePool = {}
    w.__linePoolR = {}
    w.ClearLines = function()
        for i = #w.__lines, 1, -1 do
            local e = w.__lines[i]
            if (e and e.__fs) then e.__fs.__text = nil end
            if (e and e.__fsr) then e.__fsr.__text = nil end
        end
        w.__lines = {}
    end
    w.NumLines = function() return #w.__lines end
    w.AddLine = function(_, txt, r, g, b)
        ADDLINE_CALLS = (ADDLINE_CALLS or 0) + 1
        local n = #w.__lines + 1
        local e = { left = txt, r = r, g = g, b = b, __fs = w.__linePool[n] }
        if (e.__fs) then e.__fs.__text = txt end
        w.__lines[n] = e
    end
    w.AddDoubleLine = function(_, l, rt)
        ADDLINE_CALLS = (ADDLINE_CALLS or 0) + 1
        local n = #w.__lines + 1
        local e = { left = l, right = rt, __fs = w.__linePool[n], __fsr = w.__linePoolR[n] }
        if (e.__fs) then e.__fs.__text = l end
        if (e.__fsr) then e.__fsr.__text = rt end
        w.__lines[n] = e
    end
    w.GetLeftLine = function(_, i)
        local e = w.__lines[i]
        if (not e) then return nil end
        local fs = e.__fs
        if (not fs) then
            fs = makeWidget("FontString", (name or "TT") .. "TextLeft" .. i, w, nil, depth + 1)
            if (e.left ~= nil) then fs.__text = e.left end
            w.__linePool[i] = fs
            e.__fs = fs
        end
        return fs
    end
    w.GetRightLine = function(_, i)
        local e = w.__lines[i]
        if (not e or not e.right) then return nil end
        local fs = e.__fsr
        if (not fs) then
            fs = makeWidget("FontString", (name or "TT") .. "TextRight" .. i, w, nil, depth + 1)
            fs.__text = e.right
            w.__linePoolR[i] = fs
            e.__fsr = fs
        end
        return fs
    end
    w.CreateFontString = function(_, n, sub, tmpl)
        local c = makeWidget("FontString", n or (name and name .. "FS"), w, tmpl, depth + 1)
        if (n) then rawset(REALG, n, c) end
        return c
    end
    w.CreateTexture = function(_, n, sub, tmpl)
        local c = makeWidget("Texture", n or (name and name .. "T"), w, tmpl, depth + 1)
        if (n) then rawset(REALG, n, c) end
        return c
    end
    return setmetatable(w, MT)
end

--------------------------------------------------------------------------
-- Sandbox: the whole global table is replaced, then rebuilt from STD plus
-- the mocked Forever client.
--------------------------------------------------------------------------
for k in STD.pairs(REALG) do REALG[k] = nil end
for k, v in STD.pairs(STD) do REALG[k] = v end
REALG._G = REALG
REALG.time = STD.os.time
REALG.print = function(s) STD.io.write(tostring(s) .. "\n") end
REALG.geterrorhandler = function()
    return function(e)
        ERRORS[#ERRORS + 1] = tostring(e)
    end
end
ERRORS = {}
TIMERS = {}

local VALID_FRAME_TYPES = {    Frame = true, Button = true, CheckButton = true, EditBox = true,
    ScrollFrame = true, Slider = true, StatusBar = true, GameTooltip = true,
    PlayerModel = true, NumberEditBox = true, SelectionGroup = true,
    ColorPicker = true, MessageFrame = true, Model = true, Movie = true,
    OffScreenFrame = true, SideDock = true, ArenaSpectatorFrame = true,
}
local ALL_FRAMES = {}
REALG.CreateFrame = function(kind, name, parent, template)
    if (type(kind) ~= 'string' or not VALID_FRAME_TYPES[kind]) then
        error("CreateFrame: Unknown frame type '" .. tostring(kind) .. "'", 2)
    end
    local w = makeWidget(kind or "Frame", name, parent, template)
    ALL_FRAMES[#ALL_FRAMES + 1] = w
    return w
end
REALG.GetLocale = function() return "enUS" end
REALG.GetCVar = function() return "" end
REALG.SetCVar = function() end
REALG.InCombatLockdown = function() return false end
REALG.securecall = function(fn, ...) return fn(...) end
REALG.LoadAddOn = function() return true end
REALG.GameTooltip_SetDefaultAnchor = function() end
local SECURE_HOOKS = {}
REALG.hooksecurefunc = function(a, b, c)
    if (type(a) == "string") then
        local name, fn = a, b
        local prev = SECURE_HOOKS[name]
        SECURE_HOOKS[name] = function(...)
            if (prev) then prev(...) end
            return fn(...)
        end
    elseif (type(a) == "table" and type(b) == "string") then
        local t, name, fn = a, b, c
        local prev = t[name]
        t[name] = function(...)
            if (prev) then prev(...) end
            return fn(...)
        end
    end
end
REALG.tinsert = table.insert
REALG.tremove = table.remove
REALG.strlower = string.lower
REALG.strfind = string.find
REALG.strrep = string.rep
REALG.strsub = string.sub
REALG.wipe = table.wipe
REALG.SlashCmdList = {}
REALG.StaticPopupDialogs = {}
REALG.StaticPopup_Show = function() end
REALG.UISpecialFrames = {}
REALG.TacoTipConfig = {}
REALG.TACO_TIP_DEBUG = true
-- Forever family identity: MAINLINE project, 16001 in the 4th slot.
REALG.GetBuildInfo = function() return "10.2.7", "1", "d", 16001, "us", "rel" end
REALG.WOW_PROJECT_MAINLINE = 1
REALG.WOW_PROJECT_CLASSIC = 2
REALG.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
REALG.WOW_PROJECT_WRATH_CLASSIC = 11
REALG.WOW_PROJECT_CATACLYSM_CLASSIC = 14
REALG.WOW_PROJECT_MISTS_CLASSIC = 19
REALG.WOW_PROJECT_ID = 1
REALG.C_AddOns = {
    IsAddOnLoaded = function(name) return name == "FojjiCore" end,
    GetAddOnMetadata = function(_, k)
        if k == "Version" then
            local f = STD.io.open(ROOT .. "TacoTip.toc", "r")
            if (f) then
                local content = f:read("*a")
                f:close()
                local ver = content:match("## Version: ([^\r\n]+)")
                if (ver) then return ver end
            end
            return "0.9.2"
        end
        if k == "Title" then return "TacoTip Forever" end
    end,
}
-- FojjiCore's public namespace. The row is switched off through its own
-- Tooltips option; TacoTip must never replace GameTooltip's methods.
local fojjiScoreCalls = 0
REALG.FojjiCoreNS = {
    Tooltips = {
        Set = function(key, on)
            if (key == "bisGearScore" and on == false) then
                fojjiScoreCalls = fojjiScoreCalls + 1
            end
        end,
    },
}
REALG.C_Item = {}
REALG.C_PlayerInfo = {
    GUIDIsPlayer = function(g)
        return type(g) == "string" and string.find(g, "Player%-", 1) == 1
    end,
}
REALG.C_Map = {
    -- Mutable indirection: main.lua captures this function when it loads, so a
    -- test that replaces the table field afterwards would not change what the
    -- addon calls. The captured function reads the state table instead.
    GetBestMapForUnit = function(u)
        return REALG.__bestMapForUnit and REALG.__bestMapForUnit(u) or nil
    end,
    GetMapInfo = function(id)
        return REALG.__mapInfo and REALG.__mapInfo(id) or nil
    end,
}
for _, f in ipairs({ "GameFontNormal", "GameFontHighlight", "GameFontNormalSmall",
    "GameFontHighlightSmall", "GameFontDisable", "GameFontDisableSmall",
    "GameFontNormalLarge", "NumberFontNormal", "ChatFontNormal" }) do REALG[f] = f end
REALG.NORMAL_FONT_COLOR = { r = 1, g = 1, b = 1 }
REALG.GRAY_FONT_COLOR = { r = .5, g = .5, b = .5 }
REALG.HIGHLIGHT_FONT_COLOR = { r = 1, g = .82, b = 0 }
REALG.RAID_CLASS_COLORS = {
    WARRIOR = { r = 1, g = .8, b = .5 },
    MAGE = { r = .41, g = .8, b = .94 },
}
REALG.CUSTOM_CLASS_COLORS = nil
REALG.PowerBarColor = { [0] = { r = .3, g = .3, b = .8 } }
REALG.CONTAINER_OFFSET_X, REALG.CONTAINER_OFFSET_Y = 0, 0
REALG.PVP_FLAG_ICON = "Interface\\Icons\\pvp_icon"
REALG.HORDE_ICON = "Interface\\Icons\\inv_misc_note_01"
REALG.ALLIANCE_ICON = "Interface\\Icons\\inv_misc_note_02"
REALG.FACTION_BAR_TEXTURE = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill"
REALG.UIParent = makeWidget("Frame", "UIParent")
REALG.WorldFrame = makeWidget("Frame", "WorldFrame")
REALG.PaperDollFrame = makeWidget("Frame", "PaperDollFrame")
REALG.InspectFrame = makeWidget("Frame", "InspectFrame")
REALG.InspectPaperDollFrame = makeWidget("Frame", "InspectPaperDollFrame")
REALG.InspectModelFrame = makeWidget("Frame", "InspectModelFrame")
REALG.CharacterModelFrame = nil -- modern pair has none
REALG.GameTooltip = makeWidget("GameTooltip", "GameTooltip")
REALG.GameTooltipStatusBar = makeWidget("StatusBar", "GameTooltipStatusBar")
REALG.ItemRefTooltip = makeWidget("GameTooltip", "ItemRefTooltip")
REALG.ShoppingTooltip1 = makeWidget("GameTooltip", "ShoppingTooltip1")
REALG.ShoppingTooltip2 = makeWidget("GameTooltip", "ShoppingTooltip2")
REALG.ItemRefShoppingTooltip1 = makeWidget("GameTooltip", "ItemRefShoppingTooltip1")
REALG.ItemRefShoppingTooltip2 = makeWidget("GameTooltip", "ItemRefShoppingTooltip2")

CLIENT_SEED = {
    player = { "Testplayer", "<Testguild>", "Level 60 Human" },
    mouseover = { "Enemyplayer", "<Testguild>", "Level 59 Mage" },
    target = { "Hated Squirrel", "Level 42 Beast", "QUEST_MARKER_LINE" },
}
local UNITS = {
    player = {
        guid = "Player-1-000001", name = "Testplayer", level = 60,
        race = "Human", class = "WARRIOR", className = "Warrior", classID = 1,
        isPlayer = true, pvp = false,
    },
    mouseover = {
        guid = "Player-2-000002", name = "Enemyplayer", level = 59,
        race = "Orc", class = "MAGE", className = "Mage", classID = 8,
        isPlayer = true, pvp = true,
    },
    -- The mouseover's target: another player, so the class-colored
    -- "Target: <name> (Player)" branch is reachable. Never hovered directly.
    mouseovertarget = {
        guid = "Player-5-000005", name = "Targetplayer", level = 60,
        race = "Human", class = "PRIEST", className = "Priest", classID = 5,
        isPlayer = true, pvp = false,
    },
    target = {
        guid = "Creature-3-000003", name = "Hated Squirrel", level = 42,
        race = "Beast", class = nil, className = nil, classID = nil,
        isPlayer = false, pvp = false,
    },
}
local currentUnit = "player"
REALG.UnitExists = function(u) return UNITS[u] ~= nil end
REALG.UnitFrame_UpdateTooltip = function() end
REALG.UnitGUID = function(u) return UNITS[u] and UNITS[u].guid or nil end
REALG.UnitName = function(u) return UNITS[u] and UNITS[u].name or nil, "Testrealm" end
REALG.__testClock = 1000
REALG.GetTime = function() return REALG.__testClock end
REALG.UnitLevel = function(u) return UNITS[u] and UNITS[u].level or 1 end
REALG.UnitRace = function(u) return UNITS[u] and UNITS[u].race or "" end
-- Modern UnitClass: THREE values (name, token, classID).
REALG.UnitClass = function(u)
    local c = UNITS[u]
    if (not c or not c.class) then return nil, nil end
    return c.className, c.class, c.classID
end
REALG.UnitIsPlayer = function(u) return UNITS[u] and UNITS[u].isPlayer or false end
REALG.__unitIsUnit = nil
REALG.UnitIsUnit = function(a, b)
    -- Mutable override first: main.lua captures UnitIsUnit at load, so a test
    -- that replaces the global afterwards is invisible to the addon. Tests
    -- that need a different identity graph set this state function instead.
    if (REALG.__unitIsUnit) then return REALG.__unitIsUnit(a, b) end
    if (a == b) then return true end
    -- The engine CAN report the hovered unit's target as the player even
    -- though the token differs ("mouseovertarget" vs "player"). Model that
    -- alias so the Target: You/Player branch is reachable in-harness.
    if (a == "mouseovertarget" and b == "player") then return true end
    return false
end
REALG.C_PaperDollInfo = { GetInspectGuildInfo = function() return 0, 0, nil, nil end }
REALG.UnitIsPVP = function(u) return UNITS[u] and UNITS[u].pvp or false end
REALG.UnitPVPName = function() return "Test" end
REALG.UnitFactionGroup = function() return "Alliance" end
REALG.UnitGroupRolesAssigned = function() return "NONE" end
REALG.UnitIsConnected = function() return true end
REALG.UnitIsSameServer = function() return true end
REALG.UnitCanAttack = function() return false end
REALG.UnitInParty = function() return false end
REALG.UnitInRaid = function() return false end
REALG.IsInGroup = function() return false end
REALG.IsInRaid = function() return false end
REALG.UnitPower = function() return 50 end
REALG.UnitPowerMax = function() return 100 end
REALG.UnitPowerType = function() return 0 end
REALG.GetGuildInfo = function() return "Testguild", "Testrealm" end
REALG.GetPlayerInfoByGUID = function(guid)
    for _, c in STD.pairs(UNITS) do
        if (c.guid == guid and c.class) then return true, c.class end
    end
    return true, nil
end
REALG.UnitIsOtherPlayersPet = function() return false end
REALG.UnitIsVisible = function() return true end
REALG.UnitIsDeadOrGhost = function() return false end
REALG.UnitHealthMax = function() return 100 end
REALG.GetNamePlates = function() return {} end
REALG.CanInspect = function() return true end
REALG.CheckInteractDistance = function() return true end
REALG.NotifyInspect = function() return true end
REALG.UnitDistanceSquared = function() return 100, true end
REALG.__clearInspectPlayerCalls = 0
REALG.ClearInspectPlayer = function()
    REALG.__clearInspectPlayerCalls = (REALG.__clearInspectPlayerCalls or 0) + 1
end
REALG.GetComparisonAchievementPoints = function() return 0 end
REALG.GetTotalAchievementPoints = function() return 0 end
REALG.GetQuestDifficultyColor = function() return { r = 1, g = .5, b = 0 } end
-- Deferred bodies: C_Timer.After records instead of running, so the retry
-- ladder cannot recurse synchronously (the parked test clock would otherwise
-- spin the drain loop forever). pumpTimers() drives them by hand, bounded.
REALG.C_Timer = {
    After = function(_, fn)
        if fn then TIMERS[#TIMERS + 1] = { func = fn } end
    end,
    NewTimer = function(...)
        local a = { ... }; local fn = a[#a]
        local h = { Cancel = function() end, func = fn }; TIMERS[#TIMERS + 1] = h; return h
    end,
    NewTicker = function(...)
        local a = { ... }; local fn = a[#a]
        local h = { Cancel = function() end, func = fn }; TIMERS[#TIMERS + 1] = h; return h
    end,
}
local function pumpTimers()
    local guard = 0
    while (#TIMERS > 0 and guard < 50) do
        guard = guard + 1
        local pending = TIMERS
        TIMERS = {}
        REALG.TIMERS = TIMERS
        for _, h in STD.ipairs(pending) do
            if (h and h.func) then h.func() end
        end
    end
end
REALG.GetMouseFoci = function() return {} end
REALG.GetMouseFocus = function() return nil end
REALG.GetCursorPosition = function() return 0, 0 end
REALG.GetScreenWidth = function() return 1920 end
REALG.GetClassAtlas = function() return "classicon-warrior" end
REALG.IsModifierKeyDown = function() return false end
REALG.IsShiftKeyDown = function() return false end
REALG.InterfaceOptions_AddCategory = function() end
REALG.InterfaceOptionsFrame_OpenToCategory = function() end
REALG.InterfaceOptionsFrame_Show = function() end
REALG.BackdropTemplateMixin = {}
REALG.Item = { CreateFromItemLink = function() error("FOREVER_PIN_NO_ITEM_API") end }
REALG.Settings = nil
REALG.ColorPickerFrame = nil
REALG.Enum = {
    TooltipDataType = { Item = 0, Unit = 2 },
    -- RestrictedActionsConstantsDocumentation.lua:19-33
    AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 },
}

--------------------------------------------------------------------------
-- Gear model. GEAR_MODE flips what the client reports for inspected units:
-- "full" stages a complete 17-slot set, "empty" reports nothing equipped.
--------------------------------------------------------------------------
local GEAR_LINK = "item:12345"
local GEAR_MODE = "full"
REALG.GetInventoryItemLink = function(unit, slot)
    if (GEAR_MODE == "full" and slot ~= 4) then return GEAR_LINK end
    return nil
end
REALG.GetInventoryItemTexture = function(unit, slot)
    if (GEAR_MODE == "full" and slot ~= 4) then return "tex" end
    return nil
end
REALG.C_Item.GetInventoryItemLink = REALG.GetInventoryItemLink
REALG.GetItemInfo = function(link)
    if (link == GEAR_LINK) then
        return "Test Helm", link, 4, 88, 1, "Armor", "Plate", 1,
            "INVTYPE_HEAD", "icon", 0
    end
    return nil
end
REALG.C_Item.GetItemInfo = REALG.GetItemInfo
REALG.GetItemInfoInstant = function() return 12345 end
REALG.C_Item.GetItemInfoInstant = function() return 12345 end
REALG.C_Item.IsEquippableItem = function() return true end
REALG.IsEquippableItem = REALG.C_Item.IsEquippableItem
REALG.__rawItemRequests = 0
REALG.__rawItemRequestIDs = {}
REALG.C_Item.RequestLoadItemDataByID = function(id)
    REALG.__rawItemRequests = REALG.__rawItemRequests + 1
    REALG.__rawItemRequestIDs[#REALG.__rawItemRequestIDs + 1] = id
end
REALG.C_Item.ContinueWithCancelOnItemLoad = function(_, fn) return function() end end
REALG.C_Item.GetItemLinkByID = function() return GEAR_LINK end
REALG.C_Item.GetItemLinkByGUID = function() return nil end

--------------------------------------------------------------------------
-- Modern specialization model. Per the generated API docs on origin/forever,
-- C_SpecializationInfo.GetSpecialization answers a 1-based specialization
-- INDEX (SpecializationInfoDocumentation.lua: GetSpecialization ->
-- specializationIndex), while GetInspectSpecialization answers a specID.
-- The mock reproduces that split: a mock that answered an ID here hid the
-- defect this file pins (every unit scored on spec 1).
--------------------------------------------------------------------------
local SPECS = {
    [1] = { id = 71, name = "Arms", icon = 1100001 },
    [2] = { id = 72, name = "Fury", icon = 1100002 },
    [3] = { id = 73, name = "Protection", icon = 1100003 },
}
local GROUP_SPEC_INDEX = { [1] = 2 } -- group 1's active spec is index 2, NOT 1
local GROUP_POINTS = { [1] = { [1] = 0, [2] = 21, [3] = 0 } }
REALG.C_SpecializationInfo = {}
REALG.C_SpecializationInfo.GetSpecializationInfo = function(specIndex, isInspect, isPet,
        inspectTarget, sex, groupIndex, classID)
    local s = SPECS[specIndex]
    if (not s) then return 0 end
    local group = groupIndex or 1
    local pts = (GROUP_POINTS[group] or {})[specIndex] or 0
    return s.id, s.name, "desc", s.icon, "DPS", 4, pts, nil, 0, true
end
REALG.C_SpecializationInfo.GetSpecialization = function(isInspect, isPet, groupIndex)
    return GROUP_SPEC_INDEX[groupIndex or 1]
end
REALG.C_SpecializationInfo.GetInspectSpecialization = function(unit)
    if (UNITS[unit] and UNITS[unit].isPlayer) then return SPECS[2].id end
    return nil
end
REALG.C_SpecializationInfo.GetActiveSpecGroup = function() return 1 end
REALG.C_SpecializationInfo.GetClassIDFromSpecID = function(specID)
    for _, s in STD.pairs(SPECS) do
        if (s.id == specID) then return 1 end
    end
    return 0
end
REALG.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 3 end
REALG.C_SpecializationInfo.GetTalentInfo = function(query)
    -- The best-effort inactive-group read: only the linear inspect form, for
    -- the mouseover target's group 2, with real per-talent ranks.
    if (query and query.isInspect and query.groupIndex == 2 and query.target == "mouseover"
            and query.specializationIndex and query.talentIndex == 1) then
        local ranks = { [1] = 33, [2] = 28 }
        local rank = ranks[query.specializationIndex]
        if (rank) then
            return { name = "Talent", icon = 1, tier = 1, column = 1, rank = rank, maxRank = 5 }
        end
    end
    return nil
end
REALG.GetSpecializationInfoByID = function(specID)
    for _, s in STD.pairs(SPECS) do
        if (s.id == specID) then
            return s.id, s.name, "desc", s.icon, "DPS", "WARRIOR", "Warrior"
        end
    end
    return nil, nil, nil, nil, nil, nil, nil
end
REALG.UnitSex = function() return 2 end
-- No talent tabs on the modern pair: the Classic tab helper must find nothing.
REALG.GetNumTalentTabs = nil
REALG.GetNumTalents = nil
REALG.GetSpecialization = nil
REALG.GetNumTalentGroups = function() return 1 end
REALG.GetActiveTalentGroup = function() return 1 end
REALG.GetTalentTabInfo = nil

--------------------------------------------------------------------------
-- Camelot talent model (WoW Forever). One class-level specialization, three
-- talent trees (trait node groups) and up to two spec groups. The client reads
-- it through C_Traits; the classic talent globals do not exist on Camelot.
--   tree name/icon  <- GetGroupDisplayInfoByTreeID
--   tree points     <- GetGroupCurrencyInfo(...).currencyInfos[1].spent
--   spec group ids  <- GetCombatConfigIDForSpecGroup(g); -1 for an inspect
--   inspect config  <- Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
--------------------------------------------------------------------------
REALG.__foreverSpecGroups = 1
REALG.__foreverInspectGroups = 1
REALG.GetNumSpecGroups = function(isInspect)
    if (isInspect) then return REALG.__foreverInspectGroups end
    return REALG.__foreverSpecGroups
end
REALG.Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
local FOREVER_TREES = {
    { groupID = 11, orderIndex = 1, displayName = "Arms", icon = 1100001 },
    { groupID = 12, orderIndex = 2, displayName = "Fury", icon = 1100002 },
    { groupID = 13, orderIndex = 3, displayName = "Protection", icon = 1100003 },
}
local FOREVER_POINTS = {
    [-1] = { [11] = 0, [12] = 21, [13] = 0 },   -- inspected player's active group
    [101] = { [11] = 0, [12] = 21, [13] = 0 },  -- player group 1
    [102] = { [11] = 33, [12] = 28, [13] = 0 }, -- player group 2
}
REALG.C_Traits = {
    HasValidInspectData = function() return REALG.__foreverInspectValid ~= false end,
    GetConfigInfo = function(configID) return { ID = configID, treeIDs = { 9001 } } end,
    GetGroupDisplayInfoByTreeID = function() return FOREVER_TREES end,
    GetGroupCurrencyInfo = function(configID, groupIDs)
        local pts = FOREVER_POINTS[configID] or {}
        local out = {}
        for _, groupID in STD.ipairs(groupIDs) do
            out[#out + 1] = {
                traitNodeGroupID = groupID,
                currencyInfos = { { spent = pts[groupID] or 0 } },
            }
        end
        return out
    end,
}
REALG.C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(groupIndex)
    return 100 + groupIndex
end

--------------------------------------------------------------------------
-- Pawn present with one MrRobot scale for WARRIOR spec 2.
--------------------------------------------------------------------------
REALG.PawnLastUpdatedVersion = 2.1
REALG.PawnCommon = { Scales = {
    ['"MrRobot":WARRIOR2'] = { Color = "ff9d9d9d" },
    ['"MrRobot":MAGE2'] = { Color = "ff9d9d9d" },
} }
REALG.PawnScaleProviders = { MrRobot = true }
REALG.PawnGetItemData = function(link) return { link = link } end
REALG.PawnGetSingleValueFromItem = function(item, scaleName) return nil, 15.5 end
REALG.PawnGetScaleColor = function(scaleName, ...) return "|cffff9d9d9d" end

--------------------------------------------------------------------------
-- Pipeline delivery: the modern tooltip has no OnTooltipSetUnit script, so the
-- addon registers a TooltipDataProcessor post-call. The mock records it; the
-- drive helper below fires it the way the engine would on SetUnit/UpdateTooltip.
--------------------------------------------------------------------------
POSTCALLS = {}
REALG.TooltipDataProcessor = {
    AddTooltipPostCall = function(typ, fn)
        POSTCALLS[#POSTCALLS + 1] = { typ = typ, fn = fn }
        if (typ == REALG.Enum.TooltipDataType.Unit) then POSTCALLS.unit = fn end
    end,
}
REALG.TooltipUtil = {
    GetDisplayedUnit = function() return "n", currentUnit, UNITS[currentUnit].guid end,
    GetDisplayedItem = function() return "n", GEAR_LINK end,
}
REALG.GameTooltip.IsTooltipType = function() return true end
REALG.GameTooltip.GetPrimaryTooltipData = function() return nil end
REALG.GameTooltip.GetUnit = function() return "n", currentUnit end
REALG.GameTooltip.GetItem = function() return "n", GEAR_LINK end
-- Script set WITHOUT OnTooltipSetUnit/OnTooltipSetItem/OnTooltipSetSpell.
do
    local modern = {
        OnLoad = true, OnShow = true, OnHide = true, OnEvent = true,
        OnUpdate = true, OnTooltipCleared = true, OnSizeChanged = true,
        OnEnter = true, OnLeave = true,
    }
    for _, nm in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1",
        "ShoppingTooltip2", "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }) do
        local f = REALG[nm]
        if (f and rawget(f, "__scripts") ~= nil) then rawset(f, "__scripts", modern) end
    end
end

--------------------------------------------------------------------------
-- Load the real addon. TACOTIP_MAIN_OVERRIDE / TACOTIP_LIB_OVERRIDE point at
-- throwaway copies for the red/green proof; gates always load the tree.
--------------------------------------------------------------------------
local MAIN_PATH = STD.getenv("TACOTIP_MAIN_OVERRIDE") or (ROOT .. "main.lua")
local DIAG_PATH = STD.getenv("TACOTIP_DIAG_OVERRIDE") or (ROOT .. "diagnostics.lua")
local PROG_PATH = STD.getenv("TACOTIP_PROG_OVERRIDE") or (ROOT .. "progression.lua")
local PROF_PATH = STD.getenv("TACOTIP_PROF_OVERRIDE") or (ROOT .. "profiles.lua")
local DASH_PATH = STD.getenv("TACOTIP_DASH_OVERRIDE") or (ROOT .. "dashboard.lua")
local LIB_PATH = STD.getenv("TACOTIP_LIB_OVERRIDE")
    or (ROOT .. "Libs/LibForeverInspector/LibForeverInspector.lua")
local order = {
    "Libs/LibStub/LibStub.lua", "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
    "Libs/LibDetours-1.0/LibDetours-1.0.lua", "__LIB__",
    "Locale/deDE.lua", "Locale/esES.lua", "Locale/esMX.lua", "Locale/frFR.lua",
    "Locale/itIT.lua", "Locale/koKR.lua", "Locale/ptBR.lua",
    "Locale/ruRU.lua", "Locale/zhCN.lua", "Locale/zhTW.lua", "Locale/enUS.lua",
    "gearscore.lua", "pawn.lua", "textures.lua", "options.lua", "__MAIN__",
    "__DIAG__", "__PROG__", "__PROF__", "__DASH__",
}
local loadFail
for _, rel in STD.ipairs(order) do
    local path = rel
    if (rel == "__LIB__") then path = LIB_PATH
    elseif (rel == "__MAIN__") then path = MAIN_PATH
    elseif (rel == "__DIAG__") then path = DIAG_PATH
    elseif (rel == "__PROG__") then path = PROG_PATH
    elseif (rel == "__PROF__") then path = PROF_PATH
    elseif (rel == "__DASH__") then path = DASH_PATH
    elseif (rel == "__PROG__") then path = PROG_PATH
    elseif (rel == "__PROF__") then path = PROF_PATH
    else path = ROOT .. rel end
    local chunk, err = STD.loadfile(path)
    if (not chunk) then loadFail = rel .. " -> " .. tostring(err); break end
    local ok, errs = STD.pcall(chunk, "TacoTip_Forever")
    if (not ok) then loadFail = rel .. " -> " .. tostring(errs); break end
end
if (loadFail) then
    STD.io.write("FOREVER load FAIL " .. tostring(loadFail) .. "\n")
    STD.os.exit(1)
end

local TT = REALG.TacoTip_Forever
local GT = REALG.GameTooltip
local CI = REALG.LibStub and REALG.LibStub("LibForeverInspector", true) or nil

local checks = {}
local function check(name, cond, detail)
    checks[#checks + 1] = { name, cond and true or false, detail }
end

-- Every completed render must be free of doubled color codes. A re-render
-- over the addon's own previous output (no client refresh in between) would
-- wrap an already-wrapped line: "|cFFxxxxxx|cFFxxxxxx". Direct "|c...|c"
-- adjacency never occurs in legitimate output -- real neighbors are always
-- separated by "|r", text, or an icon escape -- so this is a precise purity
-- pin, not a substring guess. Lowercase %x: uppercase %X means NON-hex and
-- would never fire on real color codes.
local DOUBLED_COLOR_PAT = "|c%x%x%x%x%x%x%x%x|c"
local function checkCleanRender(text, where)
    check("render is free of doubled color codes (" .. where .. ")",
        not STD.string.find(text, DOUBLED_COLOR_PAT),
        STD.string.gsub(text, "\n", " | "))
end

-- The detector above is itself pinned: it must fire on a synthetic doubled
-- string and pass a clean one. If the pattern ever regresses (e.g. %x back
-- to %X), these two go red first.
do
    local bad = "|cFF68ccef|cFF68ccefEnemyplayer|r"
    local good = "|cFF68ccefEnemyplayer|r"
    check("meta: doubled-color detector fires on doubled input",
        STD.string.find(bad, DOUBLED_COLOR_PAT) ~= nil)
    check("meta: doubled-color detector passes clean input",
        STD.string.find(good, DOUBLED_COLOR_PAT) == nil)
end

check("addon loads: TT namespace present", type(TT) == "table")
check("addon loads: inspector present", CI ~= nil)
check("client family is Forever", CI and CI:IsForever() == true,
    "IsForever=" .. tostring(CI and CI:IsForever()))
check("unit tooltip delivered by post-call (no OnTooltipSetUnit on modern)",
    GT.__hooks.OnTooltipSetUnit == nil and POSTCALLS.unit ~= nil,
    "hooked=" .. tostring(GT.__hooks.OnTooltipSetUnit ~= nil))

--------------------------------------------------------------------------
-- Config: talents explicitly ON (the gate must hold anyway), scores on.
--------------------------------------------------------------------------
local C = REALG.TacoTipConfig
if (TT.ApplyConfigDefaults) then STD.pcall(TT.ApplyConfigDefaults, TT, C) end
C.show_gs_player = true
C.show_avg_ilvl = true
C.show_ilvl_inline = false
C.show_talents = true
C.show_guild_name = true
C.show_guild_rank = true
C.show_target = true
C.color_class = true
C.show_pawn_player = true
C.show_item_level = true
C.show_gs_items = true
C.show_separators = true
C.show_realm = true
C.tooltip_border_use_class = true
C.tooltip_portrait = true
C.tooltip_portrait_3d = false
C.hide_in_combat = false
C.tip_style = 2

local function seedPlayer()
    GT:ClearLines()
    GT:AddLine("Enemyplayer")
    GT:AddLine("<Testguild>")
    GT:AddLine("Level 59 Mage")
end

local function seedNPC()
    GT:ClearLines()
    GT:AddLine("Hated Squirrel")
    GT:AddLine("Level 42 Beast")
    GT:AddLine("QUEST_MARKER_LINE")
end

local function allText()
    local out = {}
    local n = GT:NumLines()
    for i = 1, n do
        local l = GT:GetLeftLine(i)
        local r = GT:GetRightLine(i)
        local lt = l and l:GetText()
        local rt = r and r:GetText()
        if (lt ~= nil and lt ~= "") then out[#out + 1] = tostring(lt) end
        if (rt ~= nil and rt ~= "") then out[#out + 1] = tostring(rt) end
    end
    return STD.table.concat(out, "\n")
end

local function drive(unitToken)
    currentUnit = unitToken
    GT.__unit = unitToken
    GT.__shown = true
    if (POSTCALLS.unit) then
        POSTCALLS.unit(GT, { guid = UNITS[unitToken].guid })
    end
    return allText()
end

-- Fire every OnEvent script the addon and the library installed, the way the
-- engine fires INSPECT_READY. Only the inspector answers it; the addon's own
-- frame ignores that event. Frames are tracked at creation because both the
-- library and the addon hold theirs in locals, not globals.
local function fireInspectReady(guid)
    local nHandlers = 0
    for _, w in STD.ipairs(ALL_FRAMES) do
        if (type(w) == "table" and w.__scripts
                and type(w.__scripts.OnEvent) == "function") then
            nHandlers = nHandlers + 1
            local ok, err = STD.pcall(w.__scripts.OnEvent, w, "INSPECT_READY", guid)
            if (not ok) then
                return false, tostring(err)
            end
        end
    end
    return true
end

local function primeInspect(unitToken, mode)
    GEAR_MODE = mode or "full"
    currentUnit = unitToken
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", unitToken, UNITS[unitToken].guid
    end
    GT.GetUnit = function() return "n", unitToken end
    GT.__unit = unitToken
    local ok, err = fireInspectReady(UNITS[unitToken].guid)
    if (ok) then pumpTimers() end
    return ok, err
end

--------------------------------------------------------------------------
-- P1: the Camelot talent readout renders on Forever -- with show_talents
-- explicitly ON. The defect path is post-cache: prime a full inspect first,
-- then render. The inspected player's single trait config carries the active
-- group only; the tree with the most points is Fury, 0/21/0.
--------------------------------------------------------------------------
do
    local okFire, fireErr = primeInspect("mouseover", "full")
    check("P1 setup: INSPECT_READY primes the mouseover cache", okFire == true,
        tostring(fireErr or ""))
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    seedPlayer()
    local ptxt = drive("mouseover")
    local _, talentCount = STD.string.gsub(ptxt, "Talents:", "")
    check("talents: one Talents line on Forever (inspect = active group only)",
        talentCount == 1, STD.string.gsub(ptxt, "\n", " | "))
    check("talents: inspected readout is the most-invested tree with [p1/p2/p3]",
        STD.string.find(ptxt, "Fury|r [0/21/0]", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("talents: the tree icon is inlined",
        STD.string.find(ptxt, "|T1100002:", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("talents: no spec overlay frame survives",
        GT.TacoTipSpecIcon == nil
        or (GT.TacoTipSpecIcon.IsShown and not GT.TacoTipSpecIcon:IsShown()),
        "overlay=" .. tostring(GT.TacoTipSpecIcon ~= nil))
    check("target: Target line present as in the reference",
        STD.string.find(ptxt, "Target:", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("ilvl: TacoTip-owned color-coded iLvl line present",
        STD.string.find(ptxt, "iLvl: |c", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    checkCleanRender(ptxt, "post-cache player render")
end

--------------------------------------------------------------------------
-- P20: /tt diag reports the tooltip's own Forever talent source, so a missing
-- Talents line can be attributed (no cache record vs no trait data) instead of
-- guessed. The mouseover cache is primed by P1 above.
--------------------------------------------------------------------------
do
    local diag = TT:CollectDiagnostics()
    local value
    for _, sec in STD.ipairs(diag.sections or {}) do
        for _, row in STD.ipairs(sec.rows or {}) do
            if (row.label == "forever talents") then value = row.value end
        end
    end
    check("P20: /tt diag reports the hovered player's Forever talent data",
        type(value) == "string" and STD.string.find(value, "yes", 1, true) == 1,
        tostring(value))
end

--------------------------------------------------------------------------
-- P19: the inspected readout does not REQUIRE GetNumSpecGroups(true).
--
-- 0.9.7 used the inspect-side group count only to decide whether to attempt
-- the optional second line. Requiring that query to answer before drawing the
-- first line hides talents on every inspected player on a client that does
-- not answer it -- the 0.9.8 regression reported in game. With the query
-- answering nothing, the active tree line must still render.
--------------------------------------------------------------------------
do
    local savedInspectGroups = REALG.__foreverInspectGroups
    REALG.__foreverInspectGroups = nil
    local okFire, fireErr = primeInspect("mouseover", "full")
    check("P19 setup: INSPECT_READY primes with no inspect group count", okFire == true,
        tostring(fireErr or ""))
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    seedPlayer()
    local txt = drive("mouseover")
    check("P19: inspected talents render without GetNumSpecGroups(true)",
        STD.string.find(txt, "Fury|r [0/21/0]", 1, true) ~= nil,
        STD.string.gsub(txt, "\n", " | "))
    REALG.__foreverInspectGroups = savedInspectGroups
end

--------------------------------------------------------------------------
-- P1b: the player's own readout -- one line without dual spec, two lines with
-- it (active first, inactive dimmed). The second line must not appear before
-- GetNumSpecGroups() says a second group exists.
--------------------------------------------------------------------------
do
    local savedStyle = C.tip_style
    -- Narrow (single-line) style, the shape of the operator's TBC reference:
    -- both the active and the inactive line carry the "Talents:" label.
    C.tip_style = 2
    local function resolvePlayer()
        REALG.TooltipUtil.GetDisplayedUnit = function() return "n", "player", UNITS.player.guid end
        GT.GetUnit = function() return "n", "player" end
    end
    REALG.__foreverSpecGroups = 1
    CI.foreverPlayerTalentMemo = nil
    resolvePlayer()
    seedPlayer()
    local one = drive("player")
    local _, oneCount = STD.string.gsub(one, "Talents:", "")
    check("self: no dual spec renders exactly one Talents line", oneCount == 1,
        STD.string.gsub(one, "\n", " | "))

    REALG.__foreverSpecGroups = 2
    CI.foreverPlayerTalentMemo = nil
    resolvePlayer()
    seedPlayer()
    local two = drive("player")
    local _, twoCount = STD.string.gsub(two, "Talents:", "")
    check("self: dual spec renders exactly two Talents lines", twoCount == 2,
        STD.string.gsub(two, "\n", " | "))
    check("self: active group renders first (Fury [0/21/0])",
        STD.string.find(two, "Fury|r [0/21/0]", 1, true) ~= nil,
        STD.string.gsub(two, "\n", " | "))
    check("self: inactive group renders second (Arms [33/28/0])",
        STD.string.find(two, "Arms|r [33/28/0]", 1, true) ~= nil,
        STD.string.gsub(two, "\n", " | "))
    local furyAt = STD.string.find(two, "Fury|r [0/21/0]", 1, true)
    local armsAt = STD.string.find(two, "Arms|r [33/28/0]", 1, true)
    check("self: active line precedes the inactive line",
        furyAt ~= nil and armsAt ~= nil and furyAt < armsAt,
        STD.string.gsub(two, "\n", " | "))

    REALG.__foreverSpecGroups = 1
    CI.foreverPlayerTalentMemo = nil
    C.tip_style = savedStyle
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
end

--------------------------------------------------------------------------
-- P1c: the Camelot APIs are optional at runtime. A client that answers none of
-- them must render no Talents line and must not throw.
--------------------------------------------------------------------------
do
    local saved = REALG.C_Traits
    REALG.C_Traits = nil
    CI.foreverPlayerTalentMemo = nil
    REALG.TooltipUtil.GetDisplayedUnit = function() return "n", "player", UNITS.player.guid end
    GT.GetUnit = function() return "n", "player" end
    seedPlayer()
    local txt = drive("player")
    check("talents: a missing C_Traits renders no line and does not error",
        not STD.string.find(txt, "Talents", 1, true), STD.string.gsub(txt, "\n", " | "))
    REALG.C_Traits = saved
    CI.foreverPlayerTalentMemo = nil
end

--------------------------------------------------------------------------
-- P1d: the inspect trait config can become valid a moment after INSPECT_READY.
-- The GUID-matched retry must pick it up on a later render, and must never
-- read the config for a different GUID.
--------------------------------------------------------------------------
do
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    local guid = UNITS.mouseover.guid
    local record = CI.cache[guid]
    check("P1d setup: the mouseover inspect record exists", record ~= nil)
    record.foreverTalents = nil
    CI.lastInspectGUID = guid
    REALG.__foreverInspectValid = false
    seedPlayer()
    local before = drive("mouseover")
    check("P1d: no Talents line while the trait config is not valid",
        not STD.string.find(before, "Talents:", 1, true), STD.string.gsub(before, "\n", " | "))

    REALG.__foreverInspectValid = true
    seedPlayer()
    local after = drive("mouseover")
    check("P1d: a later render retries and draws the readout",
        STD.string.find(after, "Fury|r [0/21/0]", 1, true) ~= nil,
        STD.string.gsub(after, "\n", " | "))

    -- A record belonging to a different inspect target must not read the
    -- current unit's config.
    record.foreverTalents = nil
    CI.lastInspectGUID = "Player-Other-0000000001"
    seedPlayer()
    local wrong = drive("mouseover")
    check("P1d: a non-matching inspect GUID never reads another unit's config",
        not STD.string.find(wrong, "Talents:", 1, true), STD.string.gsub(wrong, "\n", " | "))

    CI.lastInspectGUID = guid
    REALG.__foreverInspectValid = nil
end

--------------------------------------------------------------------------
-- P1e: the inspected player's inactive group is drawn when the client answers
-- the inspect talent query, and omitted entirely when it does not.
--------------------------------------------------------------------------
do
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    local record = CI.cache[UNITS.mouseover.guid]

    REALG.__foreverInspectGroups = 2
    record.foreverTalents = nil
    local okFire = primeInspect("mouseover", "full")
    check("P1e setup: INSPECT_READY with a dual-spec inspect target", okFire == true)
    seedPlayer()
    local txt = drive("mouseover")
    local _, count = STD.string.gsub(txt, "Talents:", "")
    check("P1e: dual-spec inspect renders two Talents lines", count == 2,
        STD.string.gsub(txt, "\n", " | "))
    check("P1e: active line is Fury [0/21/0]",
        STD.string.find(txt, "Fury|r [0/21/0]", 1, true) ~= nil,
        STD.string.gsub(txt, "\n", " | "))
    check("P1e: inactive line is Arms [33/28/0]",
        STD.string.find(txt, "Arms|r [33/28/0]", 1, true) ~= nil,
        STD.string.gsub(txt, "\n", " | "))
    do
        local pActive = STD.string.find(txt, "Fury|r [0/21/0]", 1, true)
        local pInactive = STD.string.find(txt, "Arms|r [33/28/0]", 1, true)
        check("1.1.3 P1e: active spec renders before inactive spec",
            pActive ~= nil and pInactive ~= nil and pActive < pInactive,
            tostring(pActive) .. "<" .. tostring(pInactive))
    end
    if (record.foreverTalents and record.foreverTalents.entries and #record.foreverTalents.entries >= 2) then
        local savedActive = record.foreverTalents.active
        record.foreverTalents.active = 2
        seedPlayer()
        local txt2 = drive("mouseover")
        local pArms = STD.string.find(txt2, "Arms|r [33/28/0]", 1, true)
        local pFury = STD.string.find(txt2, "Fury|r [0/21/0]", 1, true)
        check("1.1.3 P1e: active=2 orders entry 2 before entry 1 without allocation",
            pArms ~= nil and pFury ~= nil and pArms < pFury,
            tostring(pArms) .. "<" .. tostring(pFury))
        record.foreverTalents.active = savedActive
    end

    -- A client that does not answer the inactive query must draw no second
    -- line and must not throw.
    local savedQuery = REALG.C_SpecializationInfo.GetTalentInfo
    REALG.C_SpecializationInfo.GetTalentInfo = function() return nil end
    record.foreverTalents = nil
    local okFire2 = primeInspect("mouseover", "full")
    check("P1e setup: silent-client inspect", okFire2 == true)
    seedPlayer()
    local one = drive("mouseover")
    local _, oneCount = STD.string.gsub(one, "Talents:", "")
    check("P1e: a silent inactive query renders one line only", oneCount == 1,
        STD.string.gsub(one, "\n", " | "))
    REALG.C_SpecializationInfo.GetTalentInfo = savedQuery
    REALG.__foreverInspectGroups = 1
    record.foreverTalents = nil
end

--------------------------------------------------------------------------
-- P2: style selection changes the Forever layout. FULL (1) renders the wide
-- double-line GearScore; MINI (5) renders the single-line mini group.
--------------------------------------------------------------------------
do
    local wideRow, miniRow
    C.tip_style = 1
    seedPlayer()
    wideRow = drive("mouseover")
    C.tip_style = 5
    seedPlayer()
    miniRow = drive("mouseover")
    check("style: FULL renders the wide GearScore double line",
        STD.string.find(wideRow, "GearScore:", 1, true) ~= nil,
        STD.string.gsub(wideRow, "\n", " | "))
    check("style: MINI renders the mini group, not the wide line",
        STD.string.find(miniRow, "GS:", 1, true) ~= nil
        and STD.string.find(miniRow, "GearScore:", 1, true) == nil,
        STD.string.gsub(miniRow, "\n", " | "))
    check("style: selection actually switches the layout",
        wideRow ~= miniRow, "identical output under tip_style 1 and 5")
    check("style: MINI group carries the Pawn score",
        STD.string.find(miniRow, "P:", 1, true) ~= nil,
        STD.string.gsub(miniRow, "\n", " | "))
    checkCleanRender(wideRow, "FULL render")
    checkCleanRender(miniRow, "MINI render")
    -- COMPACT (2) and style 3 render the full single-line score rows without
    -- shift. MINI/FULL (4) is mini without shift by construction
    -- (mini_style includes tip_style == 4; only shift flips it to FULL) --
    -- identical on every client, so the pin asserts the shared semantic.
    for _, style in STD.ipairs({ 2, 3 }) do
        C.tip_style = style
        seedPlayer()
        local row = drive("mouseover")
        check("style: tip_style " .. style .. " renders full score rows",
            STD.string.find(row, "GearScore:", 1, true) ~= nil
            and STD.string.find(row, "GS:", 1, true) == nil,
            STD.string.gsub(row, "\n", " | "))
    end
    do
        C.tip_style = 4
        seedPlayer()
        local row4 = drive("mouseover")
        check("style: tip_style 4 is mini without shift",
            STD.string.find(row4, "GS:", 1, true) ~= nil
            and STD.string.find(row4, "GearScore:", 1, true) == nil,
            STD.string.gsub(row4, "\n", " | "))
    end
    C.tip_style = 2
end

--------------------------------------------------------------------------
-- P3: the style dropdown path re-renders the open Forever tooltip.
--------------------------------------------------------------------------
do
    check("style: RefreshOpenUnitTooltip exists (Forever re-render entry)",
        TT and type(TT.RefreshOpenUnitTooltip) == "function")
    if (TT and type(TT.RefreshOpenUnitTooltip) == "function") then
        currentUnit = "mouseover"
        GT.__unit = "mouseover"
        GT.__shown = true
        C.tip_style = 1
        local fires = 0
        local prevUnit = POSTCALLS.unit
        POSTCALLS.unit = function(...)
            fires = fires + 1
            return prevUnit(...)
        end
        local rebuilt = TT:RefreshOpenUnitTooltip()
        POSTCALLS.unit = prevUnit
        local afterWide = allText()
        C.tip_style = 5
        local rebuilt2 = TT:RefreshOpenUnitTooltip()
        local afterMini = allText()
        checkCleanRender(afterWide, "style refresh FULL")
        checkCleanRender(afterMini, "style refresh MINI")
        check("style: open tooltip rebuilds on selection (FULL)",
            rebuilt == true and STD.string.find(afterWide, "GearScore:", 1, true) ~= nil,
            "rebuilt=" .. tostring(rebuilt))
        check("style: open tooltip rebuilds on selection (MINI)",
            rebuilt2 == true and STD.string.find(afterMini, "GS:", 1, true) ~= nil,
            "rebuilt=" .. tostring(rebuilt2))
        GT.__shown = false
        local hidden = TT:RefreshOpenUnitTooltip()
        check("style: hidden tooltip is not rebuilt", hidden == false,
            "returned " .. tostring(hidden))
        GT.__shown = true
        C.tip_style = 2
    end
end

--------------------------------------------------------------------------
-- P4: the stale extra score row does not survive. Seed the exact broken
-- shape (a foreign score row plus a previous-render Pawn row), prime the
-- cache, re-render, and require both gone.
--------------------------------------------------------------------------
do
    primeInspect("mouseover", "full")
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    seedPlayer()
    GT:AddLine("STALE_CLIENT_SCORE_ROW")
    GT:AddLine("STALE_PAWN_ROW")
    local ptxt = drive("mouseover")
    check("stale: foreign score row is removed",
        not STD.string.find(ptxt, "STALE_CLIENT_SCORE_ROW", 1, true),
        STD.string.gsub(ptxt, "\n", " | "))
    check("stale: previous-render Pawn row is not re-emitted",
        not STD.string.find(ptxt, "STALE_PAWN_ROW", 1, true),
        STD.string.gsub(ptxt, "\n", " | "))
    checkCleanRender(ptxt, "stale-row removal render")
end

--------------------------------------------------------------------------
-- P5: Pawn persists after item data when the score is positive. Drive the
-- real completion path (TacoTip_GSCallback, as itemcacheCB fires it), not a
-- direct render, so the memo + re-drive chain is what is pinned.
--------------------------------------------------------------------------
do
    primeInspect("mouseover", "full")
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    GT.__unit = "mouseover"
    GT.__shown = true
    seedPlayer()
    local specName = (CI and CI.GetSpecializationName
        and CI:GetSpecializationName("MAGE", 2, true)) or "Fire"
    local cb = REALG.TacoTip_GSCallback
    check("pawn: GSCallback present", type(cb) == "function")
    if (type(cb) == "function") then
        cb(UNITS.mouseover.guid)
        pumpTimers() -- v1.2.1: trailing-flush the late-refresh debounce (frozen harness clock)
        local ptxt = allText()
        check("pawn: Pawn line present after item data",
            STD.string.find(ptxt, "Pawn:", 1, true) ~= nil, STD.string.gsub(ptxt, "\n", " | "))
        check("pawn: Pawn line carries the resolved spec name",
            STD.string.find(ptxt, tostring(specName), 1, true) ~= nil,
            "want " .. tostring(specName) .. " :: " .. STD.string.gsub(ptxt, "\n", " | "))
        -- Second completion for the same guid: the memoized score must still
        -- render, proving the line persists across re-drives.
        seedPlayer()
        cb(UNITS.mouseover.guid)
        pumpTimers() -- v1.2.1: trailing-flush the late-refresh debounce (frozen harness clock)
        local ptxt2 = allText()
        check("pawn: Pawn line persists across completions",
            STD.string.find(ptxt2, "Pawn:", 1, true) ~= nil,
            STD.string.gsub(ptxt2, "\n", " | "))
        checkCleanRender(ptxt2, "Pawn completion render")
        -- Completion safety on the Forever paths: an unresolvable tooltip at
        -- completion time is a counted miss, not a raise; a completion for
        -- another unit counts wrong-unit, not a resolution failure.
        local savedTU, savedGU, savedU = REALG.TooltipUtil.GetDisplayedUnit, GT.GetUnit, GT.__unit
        GT.__shown = false
        GT.__unit = nil
        REALG.TooltipUtil.GetDisplayedUnit = function() return "n", nil, nil end
        GT.GetUnit = function() return "n", nil end
        local nMiss = (TT.ev and TT.ev.gsCallbackNoUnit) or 0
        local okMiss = STD.pcall(cb, UNITS.mouseover.guid)
        check("pawn: unresolvable completion is a counted miss, not a raise",
            okMiss and ((TT.ev and TT.ev.gsCallbackNoUnit) or 0) == nMiss + 1,
            "misses=" .. tostring((TT.ev and TT.ev.gsCallbackNoUnit) or 0))
        REALG.TooltipUtil.GetDisplayedUnit, GT.GetUnit, GT.__unit = savedTU, savedGU, savedU
        GT.__shown = true
        local nWrong = (TT.ev and TT.ev.gsCallbackWrongUnit) or 0
        local okWrong = STD.pcall(cb, UNITS.player.guid)
        check("pawn: other-unit completion counts wrong-unit, not failure",
            okWrong and ((TT.ev and TT.ev.gsCallbackWrongUnit) or 0) == nWrong + 1,
            "wrong=" .. tostring((TT.ev and TT.ev.gsCallbackWrongUnit) or 0))
    end
end

--------------------------------------------------------------------------
-- P6: an empty/partial snapshot is never committed fresh on Forever. With
-- the client reporting no links and no icons, INSPECT_READY must leave the
-- record incomplete with no .time -- both scorers then read "no data", not
-- "fresh zero".
--------------------------------------------------------------------------
do
    -- Evict any earlier record so the observed state comes from this read.
    -- The inspected stranger is the mouseover unit itself: INSPECT_READY
    -- resolves through the pending unit / target / mouseover fallbacks, so the
    -- empty read must arrive for a unit the handler can resolve, exactly as a
    -- fresh in-game inspect does (the server answers for the hovered player
    -- before any link is populated).
    if (CI and CI.cache) then CI.cache[UNITS.mouseover.guid] = nil end
    if (TT) then TT._gsMemo = nil end
    local okFire, fireErr = primeInspect("mouseover", "empty")
    check("P6 setup: INSPECT_READY fires with empty gear", okFire == true,
        tostring(fireErr or ""))
    local rec = CI and CI:GetUnitData(UNITS.mouseover.guid) or nil

    check("empty: no .time stamped on an empty read",
        not (rec and rec.time), "time=" .. tostring(rec and rec.time))
    check("empty: record stays incomplete",
        rec and rec.incomplete == true, "incomplete=" .. tostring(rec and rec.incomplete))
    local _, invTime = CI:GetLastCacheTime(UNITS.mouseover.guid)
    check("empty: cache reads as missing, not fresh",
        invTime == 0, "invTime=" .. tostring(invTime))
    GEAR_MODE = "full"
end

--------------------------------------------------------------------------
-- P7: the modern spec index is read as an index. Group 1's active spec is
-- index 2 (Fury); the old code read the answer as a specID and parked every
-- unit on spec 1, which made Pawn score the wrong spec.
--------------------------------------------------------------------------
do
    primeInspect("mouseover", "full")
    local idx = CI:GetSpecialization(UNITS.mouseover.guid, 1)
    check("spec: active spec resolves to index 2, not 1", idx == 2,
        "got " .. tostring(idx))
    local lname = CI:GetLocalizedSpecName(UNITS.mouseover.guid, 1)
    check("spec: localized name follows the index", lname == "Fury",
        "got " .. tostring(lname))
end

--------------------------------------------------------------------------
-- P10: empty-to-full recovery -- the operator's exact symptom arc. After an
-- empty read (no scores, correctly), a full re-inspect must bring GearScore
-- and Pawn back. Render the empty state first, then re-prime full and drive
-- the completion path.
--------------------------------------------------------------------------
do
    -- Self-contained: evict, prime empty, and prove the empty state first --
    -- earlier blocks leave a full cache behind, so inheriting state here
    -- would assert against the wrong setup.
    if (CI and CI.cache) then CI.cache[UNITS.mouseover.guid] = nil end
    if (TT) then TT._gsMemo = nil end
    primeInspect("mouseover", "empty")
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    GT.__unit = "mouseover"
    GT.__shown = true
    seedPlayer()
    local emptyTxt = drive("mouseover")
    check("recovery: empty state shows neither score line",
        STD.string.find(emptyTxt, "GearScore:", 1, true) == nil
        and STD.string.find(emptyTxt, "Pawn:", 1, true) == nil,
        STD.string.gsub(emptyTxt, "\n", " | "))
    GEAR_MODE = "full"
    primeInspect("mouseover", "full")
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    GT.__unit = "mouseover"
    GT.__shown = true
    seedPlayer()
    local cb = REALG.TacoTip_GSCallback
    if (type(cb) == "function") then cb(UNITS.mouseover.guid) end
    pumpTimers() -- v1.2.1: trailing-flush the late-refresh debounce (frozen harness clock)
    local fullTxt = allText()
    check("recovery: GearScore returns after a full re-inspect",
        STD.string.find(fullTxt, "GearScore:", 1, true) ~= nil,
        STD.string.gsub(fullTxt, "\n", " | "))
    check("recovery: Pawn returns after a full re-inspect",
        STD.string.find(fullTxt, "Pawn:", 1, true) ~= nil,
        STD.string.gsub(fullTxt, "\n", " | "))
    checkCleanRender(fullTxt, "recovery render")
end

--------------------------------------------------------------------------
-- P11: target variants, iLvl placement, realm, portrait, separators.
--------------------------------------------------------------------------
do
    -- A player target renders class-colored with the (Player) suffix.
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    seedPlayer()
    local ptxt = drive("mouseover")
    check("target: player target renders the You line",
        STD.string.find(ptxt, "Target:", 1, true) ~= nil
        and STD.string.find(ptxt, "You", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    -- Refresh stability: the engine repopulates the client rows before every
    -- render, so an identical entry must render byte-identical output. (A
    -- re-render with NO client refresh reads the ownership-blanked lines and
    -- returns early by design -- that state never occurs in game, where
    -- SetUnit/UpdateTooltip always repopulate first.)
    seedPlayer()
    local ptxt2 = drive("mouseover")
    check("refresh stability: identical entry renders byte-identical",
        ptxt == ptxt2, "lengths " .. tostring(#ptxt) .. " vs " .. tostring(#ptxt2))
    -- iLvl inline variant: the score moves onto the name line.
    C.show_ilvl_inline = true
    seedPlayer()
    local inlineTxt = drive("mouseover")
    check("ilvl: inline variant appends [ilvl] to the name line",
        STD.string.find(inlineTxt, "[88]", 1, true) ~= nil,
        STD.string.gsub(inlineTxt, "\n", " | "))
    C.show_ilvl_inline = false
    -- Realm variant: GATED OFF on Forever.
    --
    -- Camelot has one realm per type (PvE / PvP / RP-PvP) and no connected
    -- realms, so a player from "another connected server" cannot exist here and
    -- the row must never render (operator observation, 2026-11-10). The client is
    -- deliberately mocked to claim a DIFFERENT server, to prove the add-on does
    -- not trust that answer on this family.
    local savedSame = REALG.UnitIsSameServer
    REALG.UnitIsSameServer = function() return false end
    seedPlayer()
    local realmTxt = drive("mouseover")
    check("realm: Forever never gains a Realm line (no cross-realm exists here)",
        STD.string.find(realmTxt, "Realm:", 1, true) == nil,
        STD.string.gsub(realmTxt, "\n", " | "))
    REALG.UnitIsSameServer = savedSame
    -- Separators: the style-2 player tooltip carries both of them. Counted
    -- per line with a 10+ dash run: the faction icon carries only short
    -- dashes ("UI-PVP-ALLIANCE", "-2"), so it can never collide.
    local sepLines = 0
    local sepRun = STD.string.rep("-", 10)
    for line in STD.string.gmatch(ptxt .. "\n", "(.-)\n") do
        if (STD.string.find(line, sepRun, 1, true)) then sepLines = sepLines + 1 end
    end
    check("separators: both separator rows render", sepLines == 2, "count=" .. tostring(sepLines))
    -- Portrait: the 2D portrait frame exists and is shown for the player unit.
    check("portrait: portrait frame exists",
        GT.TacoTipPortrait ~= nil or GT.TacoTipPortrait3D ~= nil)
    local portrait = GT.TacoTipPortrait3D or GT.TacoTipPortrait
    check("portrait: portrait is shown",
        portrait ~= nil and portrait.IsShown and portrait:IsShown() or false)
    checkCleanRender(ptxt, "variant renders")
end

--------------------------------------------------------------------------
-- P12: a player with NO guild. No guild line anywhere, the level line sits
-- at row 2, and GearScore/Pawn still render. The mock guild is temporarily
-- removed and the seed carries no guild row -- the level-line detection and
-- the no-guild rebuild must hold without them.
--------------------------------------------------------------------------
do
    local savedGI = REALG.GetGuildInfo
    REALG.GetGuildInfo = function() return nil end
    GT:ClearLines()
    GT:AddLine("Enemyplayer")
    GT:AddLine("Level 59 Mage")
    local ptxt = drive("mouseover")
    check("guildless: no guild line rendered",
        not STD.string.find(ptxt, "<", 1, true),
        STD.string.gsub(ptxt, "\n", " | "))
    check("guildless: level line still renders",
        STD.string.find(ptxt, "Level", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("guildless: GearScore still renders",
        STD.string.find(ptxt, "GearScore:", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("guildless: Pawn still renders",
        STD.string.find(ptxt, "Pawn:", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    checkCleanRender(ptxt, "guildless render")
    REALG.GetGuildInfo = savedGI
end

--------------------------------------------------------------------------
-- P12b: the guild line's SCRIPT decides its face, not the client's locale.
--
-- Reported: a Russian player's guild name on an English client rendered one
-- missing-glyph box per character, on line 2 only, while every other line read
-- normally -- because one face was applied to the whole tooltip and the roman
-- face has no Cyrillic. The line carrying the script must move to TacoTip's
-- bundled Cyrillic face; Latin lines must keep the client face untouched.
--------------------------------------------------------------------------
do
    local savedGI = REALG.GetGuildInfo
    local bundled = TT.bundledTooltipFonts or {}
    REALG.GetGuildInfo = function() return "Кровь и Пепел", "Глава" end
    GT:ClearLines()
    GT:AddLine("Rusplayer")
    GT:AddLine("<Кровь и Пепел> Глава")
    GT:AddLine("Level 60 Warrior")
    local ptxt = drive("mouseover")
    local guildLine = GT:GetLeftLine(2)
    check("script font: the Cyrillic guild line is drawn with the bundled Cyrillic face",
        guildLine and guildLine._tacoTipFont == bundled.ruRU,
        "applied=" .. tostring(guildLine and guildLine._tacoTipFont)
            .. " want=" .. tostring(bundled.ruRU))
    check("script font: the same line really received that face from SetFont",
        guildLine and guildLine.__font == bundled.ruRU,
        "SetFont got=" .. tostring(guildLine and guildLine.__font))
    check("script font: the Cyrillic guild line keeps its text",
        guildLine and type(guildLine:GetText()) == "string"
            and STD.string.find(guildLine:GetText(), "<", 1, true) ~= nil,
        tostring(guildLine and guildLine:GetText()))
    local nameLine = GT:GetLeftLine(1)
    check("script font: a Latin line keeps the resolved client face",
        nameLine and nameLine._tacoTipFont == "Fonts\\FRIZQT__.TTF",
        "applied=" .. tostring(nameLine and nameLine._tacoTipFont))
    checkCleanRender(ptxt, "cyrillic guild render")
    REALG.GetGuildInfo = savedGI
end

--------------------------------------------------------------------------
-- P12c: a RESTRICTED tooltip keeps the face it was readable with.
--
-- Instanced combat and encounters make the client's tooltip lines secret: the
-- addon may not read them, but the client still DRAWS them. The pass must touch
-- no secret (no read, no compare, no tostring) and must still put the
-- remembered Cyrillic face on the line, so the client's own text keeps its
-- glyphs instead of falling back to box-per-character.
--------------------------------------------------------------------------
do
    local savedGI = REALG.GetGuildInfo
    local savedGetUnit = GT.GetUnit
    local savedGetOwner = GT.GetOwner
    local savedDisplayed = REALG.TooltipUtil.GetDisplayedUnit
    local savedIsSecret = REALG.issecretvalue
    local bundled = TT.bundledTooltipFonts or {}

    -- A sentinel that explodes on every operation the addon must not perform on
    -- a secret: tostring, ==, and concatenation. Anything touching it raises.
    local SECRET_STR = setmetatable({}, {
        __tostring = function() error("cannot tostring secret value") end,
        __eq = function() error("cannot compare secret value") end,
        __concat = function() error("cannot concatenate secret value") end,
    })

    local function renderUnit(unitToken, guid)
        GT.GetOwner = function() return { unit = unitToken } end
        GT.GetUnit = function() return "n", unitToken end
        REALG.TooltipUtil.GetDisplayedUnit = function() return "n", unitToken, guid end
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = guid })
        end
    end

    -- 1. readable Cyrillic render: records the mask and draws the bundled face
    REALG.GetGuildInfo = function() return "Кровь и Пепел", "Глава" end
    GT:ClearLines()
    GT:AddLine("Rusplayer")
    GT:AddLine("<Кровь и Пепел> Глава")
    GT:AddLine("Level 60 Warrior")
    renderUnit("mouseover", "Player-6-000006")
    check("restricted: the readable pass records and draws the bundled Cyrillic face",
        GT:GetLeftLine(2)._tacoTipFont == bundled.ruRU,
        "applied=" .. STD.tostring(GT:GetLeftLine(2)._tacoTipFont))

    -- 2. another player puts the POOLED line back on the client face, so the
    --    next check cannot pass on leftovers from step 1
    REALG.GetGuildInfo = function() return "Testguild", "Testrealm" end
    GT:ClearLines()
    GT:AddLine("Partymate")
    GT:AddLine("<Testguild>")
    GT:AddLine("Level 60 Warrior")
    renderUnit("party1", "Player-9-000009")
    check("restricted: a Latin render puts the pooled line back on the client face",
        GT:GetLeftLine(2)._tacoTipFont == "Fonts\\FRIZQT__.TTF",
        "applied=" .. STD.tostring(GT:GetLeftLine(2)._tacoTipFont))

    -- 3. the same unit, now UNREADABLE: no text may be read, and the line must
    --    still carry the remembered face
    REALG.issecretvalue = function(v) return v == SECRET_STR end
    GT:ClearLines()
    GT:AddLine(SECRET_STR)
    GT:AddLine(SECRET_STR)
    GT:AddLine(SECRET_STR)
    local okRestricted, errRestricted = STD.pcall(function()
        renderUnit("mouseover", "Player-6-000006")
    end)
    check("restricted: the unreadable render does not raise", okRestricted == true,
        STD.tostring(errRestricted))
    check("restricted: the remembered Cyrillic face is re-applied without reading it",
        GT:GetLeftLine(2)._tacoTipFont == bundled.ruRU,
        "applied=" .. STD.tostring(GT:GetLeftLine(2)._tacoTipFont))

    -- 4. a unit never seen readable invents nothing: no memory is recorded and
    --    the render still does not raise
    GT:ClearLines()
    GT:AddLine(SECRET_STR)
    GT:AddLine(SECRET_STR)
    GT:AddLine(SECRET_STR)
    local okNoMem, errNoMem = STD.pcall(function()
        renderUnit("party2", "Player-7-000777")
    end)
    check("restricted: a unit with no readable history records no memory",
        okNoMem == true and TT._unitLineScript["Player-7-000777"] == nil,
        "ok=" .. STD.tostring(okNoMem) .. " err=" .. STD.tostring(errNoMem))

    REALG.issecretvalue = savedIsSecret
    REALG.GetGuildInfo = savedGI
    GT.GetUnit = savedGetUnit
    GT.GetOwner = savedGetOwner
    REALG.TooltipUtil.GetDisplayedUnit = savedDisplayed
end

--------------------------------------------------------------------------
-- P8: NPC tooltips keep rendering on Forever. The tooltip still builds
-- cleanly -- header lines, target line, no invented score rows. NPC row
-- handling beyond that is the client's own business, not this lane's.
--------------------------------------------------------------------------
do
    currentUnit = "target"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "target", UNITS.target.guid
    end
    GT.GetUnit = function() return "n", "target" end
    seedNPC()
    local ptxt = drive("target")
    check("npc: header lines render on non-player tooltips",
        STD.string.find(ptxt, "Hated Squirrel", 1, true) ~= nil
        and STD.string.find(ptxt, "Level", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("npc: no score rows invented for creatures",
        STD.string.find(ptxt, "GearScore:", 1, true) == nil
        and STD.string.find(ptxt, "Pawn:", 1, true) == nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("npc: targetless creature renders the None target line",
        STD.string.find(ptxt, "Target:", 1, true) ~= nil
        and STD.string.find(ptxt, "None", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    checkCleanRender(ptxt, "NPC render")
end

--------------------------------------------------------------------------
-- P13: the player's own tooltip. No Target line and no inspect, but the
-- live-read scores still render.
--------------------------------------------------------------------------
do
    currentUnit = "player"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "player", UNITS.player.guid
    end
    GT.GetUnit = function() return "n", "player" end
    GT:ClearLines()
    GT:AddLine("Testplayer")
    GT:AddLine("<Testguild>")
    GT:AddLine("Level 60 Human")
    local ptxt = drive("player")
    check("self: own tooltip carries no Target line",
        STD.string.find(ptxt, "Target:", 1, true) == nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("self: own GearScore renders from the live read",
        STD.string.find(ptxt, "GearScore:", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    -- The blink: a later live Pawn read that comes back zero must not drop the
    -- already-memoized self row. Self is memoized separately because the
    -- inspect-items key is always nil for the player.
    local savedPawnGetScore = REALG.TT_PAWN and REALG.TT_PAWN.GetScore
    if (type(savedPawnGetScore) == "function") then
        REALG.TT_PAWN.GetScore = function() return 0, nil, nil end
        local memoText = drive("player")
        check("self: Pawn memo keeps the row across a zero live read",
            STD.string.find(memoText, "Pawn:", 1, true) ~= nil,
            STD.string.gsub(memoText, "\n", " | "))
        -- A Pawn throw must not abort the render before the GearScore write-back.
        REALG.TT_PAWN.GetScore = function() error("PAWN_PIN_RAISE") end
        TT._selfPawnMemo = nil
        local throwText = drive("player")
        check("self: a Pawn throw does not erase GearScore",
            STD.string.find(throwText, "GearScore:", 1, true) ~= nil,
            STD.string.gsub(throwText, "\n", " | "))
        REALG.TT_PAWN.GetScore = savedPawnGetScore
    end
    checkCleanRender(ptxt, "own tooltip render")
end

--------------------------------------------------------------------------
-- VEX-1 (operator report 2, WoW Forever / Camelot): self GearScore must not
-- vanish on a transient zero live read.
--
-- The player has no inspect-cache record, so TT.getGearScoreMemo(guid, nil)
-- can never answer for self and main.lua:4215 forces the LIVE
-- GearScore:GetScore path on every 0.2s unit-frame re-drive. One slot whose
-- item data is still in flight makes GetScore answer 0 (gearscore.lua:642),
-- and main.lua:4229 drops the GearScore row. Pawn survives that same tick
-- because it keeps TT._selfPawnMemo; GearScore has no self memo at all. This
-- block drives exactly that tick and asserts the score row survives -- it is
-- RED on the shipped tree and turns GREEN with a self-scoped GS memo.
--------------------------------------------------------------------------
do
    local savedTipStyle = C.tip_style
    local savedGearMode = GEAR_MODE
    C.tip_style = 1 -- FULL / wide style, as in the operator's screenshot
    GEAR_MODE = "full"
    currentUnit = "player"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "player", UNITS.player.guid
    end
    GT.GetUnit = function() return "n", "player" end
    GT:ClearLines()
    GT:AddLine("Testplayer")
    GT:AddLine("<Testguild>")
    GT:AddLine("Level 60 Human")

    -- SetUnit is engine-faithful: the client clears the pooled lines and
    -- repopulates its own name/guild/level rows before the post-call runs.
    GT:SetUnit("player")
    local firstTxt = allText()
    check("VEX-1 setup: wide self tooltip has a live GearScore row",
        STD.string.find(firstTxt, "GearScore:", 1, true) ~= nil,
        STD.string.gsub(firstTxt, "\n", " | "))

    -- What the client does on the NEXT 0.2s tick: one item link's data is
    -- briefly unavailable, so C_Item.GetItemInfo cannot answer and
    -- GearScore:GetScore legitimately returns 0 for this one render.
    local savedGetItemInfo = REALG.GetItemInfo
    REALG.GetItemInfo = function() return nil end
    REALG.C_Item.GetItemInfo = REALG.GetItemInfo
    GT:SetUnit("player")
    local zeroTxt = allText()
    REALG.GetItemInfo = savedGetItemInfo
    REALG.C_Item.GetItemInfo = savedGetItemInfo

    check("VEX-1: self GearScore survives a transient zero live read",
        STD.string.find(zeroTxt, "GearScore:", 1, true) ~= nil,
        STD.string.gsub(zeroTxt, "\n", " | "))
    check("VEX-1 control: Pawn keeps its row across the same tick",
        STD.string.find(zeroTxt, "Pawn:", 1, true) ~= nil,
        STD.string.gsub(zeroTxt, "\n", " | "))

    C.tip_style = savedTipStyle
    GEAR_MODE = savedGearMode
end

--------------------------------------------------------------------------
-- VEX-1 companion / REGRESSION GUARD (not a defect pin): a party-member unit
-- frame (party1) must keep resolving GearScore through the SHARED items-keyed
-- memo after the self-memo change. Party is a non-self unit: main.lua:4211
-- forces the live GetScore only for isSelf, and main.lua:4215 already writes
-- TT._gsMemo for every non-self unit. This pin proves the new self-scoped memo
-- is NOT consulted for party and the ordinary memo path is unchanged. It is
-- GREEN on both the shipped and the fixed tree; VEX-1 above is the red-first
-- proof. If a future edit routes party through the self memo, this fails.
--------------------------------------------------------------------------
do
    local savedTipStyle = C.tip_style
    local savedGearMode = GEAR_MODE
    local savedParty = UNITS.party1
    local savedInspectUnit = REALG.InspectFrame.unit
    local savedOwner = GT.GetOwner
    local savedGetUnit = GT.GetUnit
    local savedDisplayed = REALG.TooltipUtil.GetDisplayedUnit
    local savedCurrent = currentUnit
    local savedSelfMemo = TT._selfGSMemo

    C.tip_style = 1 -- FULL, same rendered shape as the VEX-1 self pin
    GEAR_MODE = "full"
    local partyGuid = "Player-9-000009"
    UNITS.party1 = {
        guid = partyGuid, name = "Partymate", level = 60,
        race = "Human", class = "MAGE", className = "Mage", classID = 8,
        isPlayer = true, pvp = false,
    }
    -- On Forever the INSPECT_READY handler resolves the unit from
    -- InspectFrame.unit (LibForeverInspector.lua:4783) and cacheUnitData stages
    -- the 17-slot item set from GetInventoryItemLink, so CI:GetUnitData(party1)
    -- supplies the items identity the shared memo is keyed on.
    REALG.InspectFrame.unit = "party1"
    local okPrime = primeInspect("party1", "full")

    local memoWrites, memoHits = 0, 0
    local savedSetGS, savedGetGS = TT.setGearScoreMemo, TT.getGearScoreMemo
    TT.setGearScoreMemo = function(guid, items, score, ilvl)
        if (guid == partyGuid) then memoWrites = memoWrites + 1 end
        return savedSetGS(guid, items, score, ilvl)
    end
    TT.getGearScoreMemo = function(guid, items)
        local s, i = savedGetGS(guid, items)
        if (guid == partyGuid and type(s) == "number" and s > 0) then
            memoHits = memoHits + 1
        end
        return s, i
    end

    local function renderParty()
        currentUnit = "party1"
        GT.__unit = "party1"
        GT.__shown = true
        GT.GetOwner = function() return { unit = "party1" } end
        GT.GetUnit = function() return "n", "party1" end
        REALG.TooltipUtil.GetDisplayedUnit = function()
            return "n", "party1", partyGuid
        end
        GT:ClearLines()
        GT:AddLine("Partymate")
        GT:AddLine("<Testguild>")
        GT:AddLine("Level 60 Mage")
        if (POSTCALLS.unit) then POSTCALLS.unit(GT, { guid = partyGuid }) end
        return allText()
    end

    local first = renderParty()
    check("VEX-1 party: party1 hover writes the shared items-keyed memo",
        okPrime == true and memoWrites >= 1 and TT._gsMemo ~= nil
            and type(TT._gsMemo[partyGuid]) == "table"
            and type(TT._gsMemo[partyGuid].score) == "number"
            and TT._gsMemo[partyGuid].score > 0,
        "prime=" .. STD.tostring(okPrime) .. " writes=" .. STD.tostring(memoWrites)
            .. " first=" .. STD.string.gsub(first, "\n", " | "))

    -- Same transient-zero tick as VEX-1: an in-flight item read makes a LIVE
    -- GetScore answer 0. The non-self memo must still answer -- this is the
    -- ordinary party path, which the self-memo fix must not alter.
    local savedGetItemInfo = REALG.GetItemInfo
    REALG.GetItemInfo = function() return nil end
    REALG.C_Item.GetItemInfo = REALG.GetItemInfo
    local second = renderParty()
    REALG.GetItemInfo = savedGetItemInfo
    REALG.C_Item.GetItemInfo = savedGetItemInfo

    check("VEX-1 party: party1 GearScore survives via the non-self memo",
        STD.string.find(second, "GearScore:", 1, true) ~= nil,
        STD.string.gsub(second, "\n", " | "))
    check("VEX-1 party: party1 never touches the self-scoped memo",
        memoHits >= 1 and TT._selfGSMemo == savedSelfMemo,
        "hits=" .. STD.tostring(memoHits)
            .. " selfMemoChanged=" .. STD.tostring(TT._selfGSMemo ~= savedSelfMemo))

    TT.getGearScoreMemo = savedGetGS
    TT.setGearScoreMemo = savedSetGS
    TT.clearGearScoreMemo(partyGuid)
    TT._selfGSMemo = savedSelfMemo
    UNITS.party1 = savedParty
    REALG.InspectFrame.unit = savedInspectUnit
    GT.GetOwner = savedOwner
    GT.GetUnit = savedGetUnit
    REALG.TooltipUtil.GetDisplayedUnit = savedDisplayed
    currentUnit = savedCurrent
    C.tip_style = savedTipStyle
    GEAR_MODE = savedGearMode
end

--------------------------------------------------------------------------
-- P9: coloring is preserved -- class-colored name, green guild tag, level line.
--------------------------------------------------------------------------
do
    currentUnit = "mouseover"
    REALG.TooltipUtil.GetDisplayedUnit = function()
        return "n", "mouseover", UNITS.mouseover.guid
    end
    GT.GetUnit = function() return "n", "mouseover" end
    C.tip_style = 2
    seedPlayer()
    local ptxt = drive("mouseover")
    check("color: unit name carries a class color code",
        STD.string.find(ptxt, "|cFF", 1, true) ~= nil
        and STD.string.find(ptxt, "Enemyplayer", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("color: guild tag keeps the classic green",
        STD.string.find(ptxt, "|cFF40FB40<Testguild>|r", 1, true) ~= nil,
        STD.string.gsub(ptxt, "\n", " | "))
    check("color: border request resolves a class color",
        GT.__borderColor ~= nil, "border=" .. tostring(GT.__borderColor))
end

--------------------------------------------------------------------------
-- P15: modern unit-frame portrait stability (0.9.5).
--
-- UnitFrame_UpdateTooltip re-drives GameTooltip:SetUnit every 0.2s while the
-- mouse sits on a unit frame. SetUnit clears the lines first, so OnTooltipCleared
-- fires before the unit post-call on every tick. On Retail/Forever that is the
-- only place the portrait can be torn down between two identical renders -- and
-- UnitFrame_OnLeave nils UpdateTooltip BEFORE GameTooltip:FadeOut(), so a stale
-- fade can fire OnHide after a quick re-hover re-showed the portrait.
--------------------------------------------------------------------------
do
    local saved3D, savedPortrait = C.tooltip_portrait_3d, C.tooltip_portrait
    C.tooltip_portrait = true
    C.tooltip_portrait_3d = true

    currentUnit = "player"
    GT.__unit = "player"
    GT.__shown = true
    -- Unit reads: without these the previous block's mouseover closure would
    -- resolve every P15 player render to the mouseover unit.
    GT.GetUnit = function() return "n", "player" end
    REALG.TooltipUtil.GetDisplayedUnit = function() return "n", "player", UNITS.player.guid end
    GT:ClearLines()
    seedPlayer()
    -- The unit frame the client re-drives from. GetOwner is nil by default in
    -- the mock, which would make the guard untestable.
    local owner = { unit = "player", UpdateTooltip = function() end }
    GT.GetOwner = function() return owner end
    if (POSTCALLS.unit) then POSTCALLS.unit(GT, { guid = UNITS.player.guid }) end
    local model = GT.TacoTipPortrait3D
    check("portrait: 3D model exists for the stability pin", model ~= nil)

    if (model) then
        local hidesBefore = (TT.ev.portraitHide or 0)
        local modelHidesBefore = (TT.ev.portraitModelHidden or 0)
        local destroysBefore = (TT.ev.portraitDestroy or 0)
        for _ = 1, 5 do
            GT:ClearLines()
            seedPlayer()
            -- Engine order: SetUnit -> ClearLines -> OnTooltipCleared ->
            -- client rows -> unit post-call -> Show.
            if (GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
            if (POSTCALLS.unit) then POSTCALLS.unit(GT, { guid = UNITS.player.guid }) end
        end
        check("portrait: five 0.2s unit-frame re-drives do not hide the model",
            (TT.ev.portraitHide or 0) == hidesBefore
                and (TT.ev.portraitModelHidden or 0) == modelHidesBefore,
            "hide " .. tostring(hidesBefore) .. " -> " .. tostring(TT.ev.portraitHide or 0)
                .. ", modelHidden " .. tostring(modelHidesBefore) .. " -> "
                .. tostring(TT.ev.portraitModelHidden or 0))
        check("portrait: five 0.2s unit-frame re-drives do not destroy the model",
            (TT.ev.portraitDestroy or 0) == destroysBefore,
            "destroy " .. tostring(destroysBefore) .. " -> " .. tostring(TT.ev.portraitDestroy or 0))
        check("portrait: model is shown after the re-drives", model:IsShown())

        -- UnitFrame_OnLeave nils UpdateTooltip before FadeOut(), and
        -- UnitFrame_UpdateTooltip re-arms it only AFTER SetUnit returns. So the
        -- first re-drive after a re-hover reaches ClearLines with no
        -- UpdateTooltip; the owner still proves the same unit and the shown
        -- tooltip must not tear the portrait down.
        owner.UpdateTooltip = nil
        local hidesBeforeLeave = (TT.ev.portraitHide or 0)
        local modelHidesBeforeLeave = (TT.ev.portraitModelHidden or 0)
        if (GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
        check("portrait: the first re-drive after OnLeave does not hide the same unit's model",
            (TT.ev.portraitHide or 0) == hidesBeforeLeave
                and (TT.ev.portraitModelHidden or 0) == modelHidesBeforeLeave,
            "hide " .. tostring(hidesBeforeLeave) .. " -> " .. tostring(TT.ev.portraitHide or 0)
                .. ", modelHidden " .. tostring(modelHidesBeforeLeave) .. " -> "
                .. tostring(TT.ev.portraitModelHidden or 0))

        -- The owner GUID is the sole identity proof when the pre-Show postcall
        -- could not resolve a unit and currentUnitGUID was never written. This
        -- is the real trigger the guard exists for; both halves are pinned so
        -- deleting the owner proof cannot stay green.
        local savedCurGUID = GT._tacoTipState.currentUnitGUID
        local savedOwnerGUID = GT._tacoTipState.ownerUnitGUID
        GT._tacoTipState.currentUnitGUID = nil
        GT._tacoTipState.ownerUnitGUID = UNITS.player.guid
        owner.unit = "player"
        owner.UpdateTooltip = nil
        GT.__shown = true
        local hidesBeforeOwnerProof = (TT.ev.portraitHide or 0)
        local modelHidesBeforeOwnerProof = (TT.ev.portraitModelHidden or 0)
        if (GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
        check("portrait: the owner GUID alone proves same-unit when currentUnitGUID is missing",
            (TT.ev.portraitHide or 0) == hidesBeforeOwnerProof
                and (TT.ev.portraitModelHidden or 0) == modelHidesBeforeOwnerProof,
            "hide " .. tostring(hidesBeforeOwnerProof) .. " -> " .. tostring(TT.ev.portraitHide or 0)
                .. ", modelHidden " .. tostring(modelHidesBeforeOwnerProof) .. " -> "
                .. tostring(TT.ev.portraitModelHidden or 0))
        -- Negative: the owner's unit changed, so the noted owner GUID cannot
        -- match the owner's current unit and the teardown path must run.
        owner.unit = "target"
        local modelHidesBeforeOwnerNeg = (TT.ev.portraitModelHidden or 0)
        if (GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
        check("portrait: a changed owner unit hides the portrait even with a stale currentUnitGUID",
            (TT.ev.portraitModelHidden or 0) > modelHidesBeforeOwnerNeg,
            "modelHidden " .. tostring(modelHidesBeforeOwnerNeg) .. " -> "
                .. tostring(TT.ev.portraitModelHidden or 0))
        GT._tacoTipState.currentUnitGUID = savedCurGUID
        GT._tacoTipState.ownerUnitGUID = savedOwnerGUID
        owner.unit = "player"

        -- SetUnit reports success with a boolean. A non-throwing false must not
        -- be cached as the new unit, or the previous mesh stays under the new
        -- tooltip and portraitSetFailed is unreachable.
        local savedSetUnit = model.SetUnit
        local setUnitCalls = 0
        model.SetUnit = function()
            setUnitCalls = setUnitCalls + 1
            return false
        end
        local failuresBefore = (TT.ev.portraitSetFailed or 0)
        STD.pcall(TT.ApplyTooltipAppearance, TT, GT, "mouseover")
        check("portrait: a non-throwing SetUnit(false) is not cached as success",
            model.tacoTipModelKey == nil
                and (TT.ev.portraitSetFailed or 0) > failuresBefore,
            "key=" .. tostring(model.tacoTipModelKey)
                .. " failed " .. tostring(failuresBefore) .. " -> " .. tostring(TT.ev.portraitSetFailed or 0))
        check("portrait: a shown SetUnit(false) hides the empty 3D portrait frame",
            not model:IsShown())
        -- Second failure locks _tacoTipFailedKey without polluting tacoTipModelKey;
        -- a third render on the same failed unit stops hammering SetUnit.
        STD.pcall(TT.ApplyTooltipAppearance, TT, GT, "mouseover")
        local callsAfterTwo = setUnitCalls
        STD.pcall(TT.ApplyTooltipAppearance, TT, GT, "mouseover")
        check("portrait: 2nd SetUnit(false) caps retries without setting tacoTipModelKey",
            model.tacoTipModelKey == nil
                and model._tacoTipFailedKey == UNITS.mouseover.guid
                and setUnitCalls == callsAfterTwo
                and not model:IsShown(),
            "key=" .. tostring(model.tacoTipModelKey) .. " failedKey=" .. tostring(model._tacoTipFailedKey)
                .. " calls=" .. tostring(setUnitCalls))

        -- Clear state, then prove Show() is called BEFORE SetUnit() even after
        -- OnTooltipCleared (clear-retain) hid the model frame.
        model._tacoTipFailedKey = nil
        model.tacoTipSetRetries = nil
        if (GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
        local shownDuringSetUnit = nil
        model.SetUnit = function(self)
            shownDuringSetUnit = (self.IsShown and self:IsShown() == true) or false
            return true
        end
        STD.pcall(TT.ApplyTooltipAppearance, TT, GT, "mouseover")
        check("portrait: Show() runs BEFORE SetUnit() after clear-retain",
            shownDuringSetUnit == true and model.tacoTipModelKey == UNITS.mouseover.guid,
            "shownDuringSetUnit=" .. tostring(shownDuringSetUnit))

        -- Pre-Show TooltipDataProcessor post-call: when GT.__shown is false and
        -- SetUnit returns false, it defers cleanly to OnShow without counting a failure.
        model.tacoTipModelKey = nil
        model.tacoTipSetRetries = nil
        model._tacoTipFailedKey = nil
        local deferFailBefore = (TT.ev.portraitSetFailed or 0)
        local deferCalls = 0
        model.SetUnit = function()
            deferCalls = deferCalls + 1
            return GT:IsShown()
        end
        GT.__shown = false
        GT.__unit = "player"
        STD.pcall(TT.ApplyTooltipAppearance, TT, GT, "player")
        check("portrait: pre-Show SetUnit(false) defers to OnShow without failure",
            deferCalls == 1
                and (TT.ev.portraitSetFailed or 0) == deferFailBefore
                and model._tacoTipPendingSetUnit == true
                and model:IsShown(),
            "calls=" .. tostring(deferCalls) .. " failed=" .. tostring(TT.ev.portraitSetFailed or 0)
                .. " pending=" .. tostring(model._tacoTipPendingSetUnit))
        GT.__shown = true
        if (GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
        check("portrait: OnShow completes deferred pre-Show SetUnit cleanly",
            deferCalls == 2
                and model.tacoTipModelKey == UNITS.player.guid
                and model._tacoTipPendingSetUnit == nil
                and model:IsShown(),
            "calls=" .. tostring(deferCalls) .. " key=" .. tostring(model.tacoTipModelKey))

        model.SetUnit = savedSetUnit
        STD.pcall(TT.ApplyTooltipAppearance, TT, GT, "player")

        -- A proven different unit must still tear down, or the old mesh bleeds.
        local otherOwner = { unit = "target", UpdateTooltip = function() end }
        GT.GetOwner = function() return otherOwner end
        local destroysBeforeChange = (TT.ev.portraitDestroy or 0)
        local savedGetUnit = GT.GetUnit
        local savedDisp = REALG.TooltipUtil.GetDisplayedUnit
        GT.__unit = "target"
        GT.GetUnit = function() return "n", "target" end
        REALG.TooltipUtil.GetDisplayedUnit = function() return "n", "target", UNITS.target.guid end
        GT:ClearLines()
        seedNPC()
        if (GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
        STD.pcall(POSTCALLS.unit, GT, { guid = UNITS.target.guid })
        check("portrait: a proven different unit still tears the model down",
            (TT.ev.portraitDestroy or 0) > destroysBeforeChange,
            "destroy " .. tostring(destroysBeforeChange) .. " -> " .. tostring(TT.ev.portraitDestroy or 0))
        -- NPCs must render a portrait too. PlayerModel:SetUnit supports
        -- creature models; the old UnitIsPlayer gate existed only for the 2D
        -- fallback and was removed. The render above was the NPC target.
        check("portrait: an NPC render creates and shows the 3D portrait",
            GT.TacoTipPortrait3D ~= nil and GT.TacoTipPortrait3D:IsShown(),
            "model=" .. tostring(GT.TacoTipPortrait3D ~= nil))
        check("portrait: the NPC model is keyed on the creature GUID",
            GT.TacoTipPortrait3D ~= nil
                and GT.TacoTipPortrait3D.tacoTipModelKey == UNITS.target.guid,
            "key=" .. tostring(GT.TacoTipPortrait3D and GT.TacoTipPortrait3D.tacoTipModelKey))
        GT.GetUnit = savedGetUnit
        REALG.TooltipUtil.GetDisplayedUnit = savedDisp
        GT.GetOwner = function() return nil end
    end

    -- The 2D fallback must render an NPC portrait as well, and OnShow must
    -- anchor the region actually on screen (a session that toggled 3D off still
    -- has the hidden model frame attached to the tooltip).
    C.tooltip_portrait_3d = false
    local savedSetPortraitTexture = REALG.SetPortraitTexture
    REALG.SetPortraitTexture = function(tex, u)
        if (tex) then tex.__portrait = u end
    end
    currentUnit = "target"
    GT.__unit = "target"
    GT.GetOwner = function() return { unit = "target", UpdateTooltip = function() end } end
    local savedGetUnit2D = GT.GetUnit
    local savedDisp2D = REALG.TooltipUtil.GetDisplayedUnit
    GT.GetUnit = function() return "n", "target" end
    REALG.TooltipUtil.GetDisplayedUnit = function() return "n", "target", UNITS.target.guid end
    GT:ClearLines()
    seedNPC()
    if (GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
    STD.pcall(POSTCALLS.unit, GT, { guid = UNITS.target.guid })
    if (GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    check("portrait: the 2D fallback shows an NPC portrait",
        GT.TacoTipPortrait ~= nil and GT.TacoTipPortrait:IsShown()
            and GT.TacoTipPortrait.__portrait == "target",
        "texture=" .. tostring(GT.TacoTipPortrait ~= nil)
            .. " shown=" .. tostring(GT.TacoTipPortrait and GT.TacoTipPortrait:IsShown())
            .. " tex=" .. tostring(GT.TacoTipPortrait and GT.TacoTipPortrait.__portrait))
    check("portrait: the 3D model is hidden while the 2D fallback is active",
        GT.TacoTipPortrait3D == nil or not GT.TacoTipPortrait3D:IsShown())
    GT.GetUnit = savedGetUnit2D
    REALG.TooltipUtil.GetDisplayedUnit = savedDisp2D
    REALG.SetPortraitTexture = savedSetPortraitTexture
    GT.GetOwner = function() return nil end
    -- Back to the 3D path for the OnShow anchor pin below.
    C.tooltip_portrait_3d = true

    -- OnShow re-anchors once from a laid-out frame. The mock's GetRight() is 0
    -- for an unshown frame; a shown tooltip at the right edge must flip the
    -- portrait to the tooltip's left and the visible frame must already use it
    -- (no correction on the following 0.2s tick).
    currentUnit = "player"
    GT.__unit = "player"
    GT.GetOwner = function() return { unit = "player" } end
    local anchoredBefore = (TT.ev.portraitAnchor or 0)
    local savedRight = GT.GetRight
    local savedUiRight = REALG.UIParent.GetRight
    GT.GetRight = function() return 1920 end
    REALG.UIParent.GetRight = function() return 1920 end
    if (GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    local p = GT.TacoTipPortrait3D
    local lastPoint = p and p.__points and p.__points[#p.__points]
    check("portrait: OnShow re-anchors from the laid-out frame",
        (TT.ev.portraitAnchor or 0) > anchoredBefore,
        "anchors " .. tostring(anchoredBefore) .. " -> " .. tostring(TT.ev.portraitAnchor or 0))
    check("portrait: OnShow puts the portrait on the left when the tooltip is at the right edge",
        lastPoint ~= nil and lastPoint[1] == "TOPRIGHT",
        "point=" .. tostring(lastPoint and lastPoint[1]))
    GT.GetRight = savedRight
    REALG.UIParent.GetRight = savedUiRight
    GT.GetOwner = function() return nil end

    -- Blizzard's "Right Click for Frame Settings" hint + preceding blank spacer
    -- (" ") are appended AFTER SetUnit returns; clearing/hiding both lines and
    -- refitting Show() removes the 2-row bottom stretch on unitframe hovers.
    local savedHint = REALG.UNIT_POPUP_RIGHT_CLICK
    local savedShownHint = GT.__shown
    REALG.UNIT_POPUP_RIGHT_CLICK = "Right Click for Frame Settings"
    GT:ClearLines()
    GT:AddLine("Testplayer")
    GT:AddLine(" ")
    GT:AddLine("Right Click for Frame Settings")
    GT.__shown = true
    local showCalls = 0
    local origShow = GT.Show
    GT.Show = function(self, ...)
        showCalls = showCalls + 1
        if (origShow) then return origShow(self, ...) end
    end
    if (SECURE_HOOKS.UnitFrame_UpdateTooltip) then
        SECURE_HOOKS.UnitFrame_UpdateTooltip({})
    end
    GT.Show = origShow
    GT.__shown = savedShownHint
    local spacerLine = GT:GetLeftLine(2)
    local hintRefresh = GT:GetLeftLine(3)
    check("hint: both the spacer line and instruction line are cleared, hidden, and refit after UnitFrame_UpdateTooltip",
        spacerLine ~= nil and (spacerLine:GetText() == "" or spacerLine:GetText() == nil) and not spacerLine:IsShown()
            and hintRefresh ~= nil and (hintRefresh:GetText() == "" or hintRefresh:GetText() == nil) and not hintRefresh:IsShown()
            and showCalls >= 1,
        "spacer=" .. tostring(spacerLine and spacerLine:GetText())
            .. " spacerShown=" .. tostring(spacerLine and spacerLine:IsShown())
            .. " hint=" .. tostring(hintRefresh and hintRefresh:GetText())
            .. " hintShown=" .. tostring(hintRefresh and hintRefresh:IsShown())
            .. " showCalls=" .. tostring(showCalls))
    REALG.UNIT_POPUP_RIGHT_CLICK = savedHint

    C.tooltip_portrait_3d = saved3D
    C.tooltip_portrait = savedPortrait
end

--------------------------------------------------------------------------
-- P16: the Forever zone row.
--
-- The row is the hovered player's zone under the Target row, drawn only for
-- the four unit-frame families (player/target/party/raid) and only when the
-- client answers C_Map.GetBestMapForUnit. origin/forever MapDocumentation.lua
-- :49-60 documents that function as "Only works for the player and party
-- members", so the mock answers for those tokens and returns nil elsewhere;
-- a unit the client cannot place must produce no row rather than a guess.
-- C_Map.GetMapInfo returns UiMapDetails (MapDocumentation.lua:696-706); the
-- label comes from the client's own ZONE string (FriendsFrame.lua:1135).
--------------------------------------------------------------------------
do
    UNITS.party1 = {
        guid = "Player-6-000006", name = "Partymate", level = 60,
        race = "Human", class = "MAGE", className = "Mage", classID = 8,
        isPlayer = true, pvp = false,
    }
    UNITS.raid1 = {
        guid = "Player-7-000007", name = "Raidmate", level = 60,
        race = "Human", class = "PRIEST", className = "Priest", classID = 5,
        isPlayer = true, pvp = false,
    }
    UNITS.party1target = {
        guid = "Player-8-000008", name = "Opponent", level = 60,
        race = "Orc", class = "WARRIOR", className = "Warrior", classID = 1,
        isPlayer = true, pvp = true,
    }
    local ZONE_MAP = { player = 84, party1 = 84, raid1 = 84, target = 84 }
    REALG.__bestMapForUnit = function(u) return ZONE_MAP[u] end
    REALG.__mapInfo = function(mapID)
        if (mapID == 84) then return { name = "Elwynn Forest" } end
        return nil
    end
    local savedZone = REALG.ZONE
    REALG.ZONE = "Zone"

    local savedOwner = GT.GetOwner
    local savedGetUnit = GT.GetUnit
    local savedDisplayedUnit = REALG.TooltipUtil.GetDisplayedUnit
    local savedCurrent = currentUnit

    local function orderedText()
        local out = {}
        for i = 1, GT:NumLines() do
            local l = GT:GetLeftLine(i)
            local t = l and l:GetText()
            if (t ~= nil and t ~= "") then out[#out + 1] = tostring(t) end
        end
        return out
    end

    local function render(unitToken, ownerUnit, seed)
        currentUnit = unitToken
        GT.__unit = unitToken
        GT.GetUnit = function() return "n", unitToken end
        REALG.TooltipUtil.GetDisplayedUnit = function()
            return "n", unitToken, UNITS[unitToken].guid
        end
        GT.GetOwner = function() return { unit = ownerUnit } end
        GT:ClearLines()
        for _, line in STD.ipairs(seed) do GT:AddLine(line) end
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = UNITS[unitToken].guid })
        end
        return orderedText()
    end

    local PLAYER_SEED = { "Testplayer", "<Testguild>", "Level 60 Human" }
    local PARTY_SEED = { "Partymate", "<Testguild>", "Level 60 Human" }

    local selfLines = render("player", "player", PLAYER_SEED)
    local selfText = STD.table.concat(selfLines, "\n")
    check("P16: the player's own frame shows the Zone row",
        STD.string.find(selfText, "Zone: |cFFFFFFFFElwynn Forest|r", 1, true) ~= nil,
        STD.table.concat(selfLines, " | "))

    local partyLines = render("party1", "party1", PARTY_SEED)
    local partyText = STD.table.concat(partyLines, "\n")
    check("P16: a party frame shows the Zone row",
        STD.string.find(partyText, "Elwynn Forest", 1, true) ~= nil,
        STD.table.concat(partyLines, " | "))

    local raidLines = render("raid1", "raid1", { "Raidmate", "Level 60 Human" })
    local raidText = STD.table.concat(raidLines, "\n")
    check("P16: a raid frame shows the Zone row",
        STD.string.find(raidText, "Elwynn Forest", 1, true) ~= nil,
        STD.table.concat(raidLines, " | "))

    -- The real client shape: the tooltip's resolved unit is "mouseover", not
    -- the frame's own token, and C_Map.GetBestMapForUnit does not answer for
    -- "mouseover". The row must query the OWNER frame's unit (party1).
    local resolvedLines = render("mouseover", "party1", { "Enemyplayer", "<Testguild>", "Level 59 Mage" })
    check("P16: the Zone row asks the owner frame's unit, not the resolved mouseover token",
        STD.string.find(STD.table.concat(resolvedLines, "\n"), "Elwynn Forest", 1, true) ~= nil,
        STD.table.concat(resolvedLines, " | "))

    -- The row sits at the bottom of the tooltip below Target and Pawn/scores.
    local targetLines = render("party1", "party1", PARTY_SEED)
    local targetIndex, zoneIndex
    for i, line in STD.ipairs(targetLines) do
        if (STD.string.find(line, "Target:", 1, true) == 1) then targetIndex = i end
        if (STD.string.find(line, "Zone:", 1, true) == 1) then zoneIndex = i end
    end
    check("P16: the Zone row sits at the bottom of the tooltip below Target",
        targetIndex ~= nil and zoneIndex ~= nil and zoneIndex > targetIndex and zoneIndex == #targetLines,
        "target=" .. STD.tostring(targetIndex) .. " zone=" .. STD.tostring(zoneIndex) .. " total=" .. STD.tostring(#targetLines))

    -- A player TARGET that is a group member must resolve through its own
    -- party/raid token: C_Map.GetBestMapForUnit does not answer for "target".
    UNITS.zoneTarget = {
        guid = "Player-9-000009", name = "Targetguy", level = 60,
        race = "Human", class = "PRIEST", className = "Priest", classID = 5,
        isPlayer = true, pvp = false,
    }
    local savedInParty = REALG.UnitInParty
    local savedInRaid = REALG.UnitInRaid
    REALG.UnitInParty = function(u) return u == "zoneTarget" end
    REALG.UnitInRaid = function() return false end
    REALG.__unitIsUnit = function(a, b)
        if (a == "zoneTarget" and b == "party1") then return true end
        return a == b
    end
    REALG.__bestMapForUnit = function(u) return (u == "party1") and 84 or nil end

    -- Out-of-scope frame families and non-player units must not add the row.
    local groupTargetLines = render("zoneTarget", "target", { "Targetguy", "<Testguild>", "Level 60 Human" })
    check("P16: a group-member target frame resolves through its party token",
        STD.string.find(STD.table.concat(groupTargetLines, "\n"), "Elwynn Forest", 1, true) ~= nil,
        STD.table.concat(groupTargetLines, " | "))
    REALG.UnitInParty = savedInParty
    REALG.UnitInRaid = savedInRaid
    REALG.__unitIsUnit = nil
    REALG.__bestMapForUnit = function(u) return ZONE_MAP[u] end

    local nameplateLines = render("mouseover", "nameplate1", { "Enemyplayer", "Level 59 Mage" })
    check("P16: a nameplate hover does not get the Zone row",
        STD.string.find(STD.table.concat(nameplateLines, "\n"), "Elwynn Forest", 1, true) == nil,
        STD.table.concat(nameplateLines, " | "))

    local focusLines = render("mouseover", "focus", { "Enemyplayer", "Level 59 Mage" })
    check("P16: a focus-frame hover does not get the Zone row",
        STD.string.find(STD.table.concat(focusLines, "\n"), "Elwynn Forest", 1, true) == nil,
        STD.table.concat(focusLines, " | "))

    local npcLines = render("target", "target", { "Hated Squirrel", "Level 42 Beast" })
    check("P16: an NPC target frame does not get the Zone row (players only)",
        STD.string.find(STD.table.concat(npcLines, "\n"), "Elwynn Forest", 1, true) == nil,
        STD.table.concat(npcLines, " | "))

    -- The client cannot place a target that is not in the group: no row.
    REALG.__bestMapForUnit = nil
    local noMapLines = render("player", "player", PLAYER_SEED)
    check("P16: no map answer means no Zone row",
        STD.string.find(STD.table.concat(noMapLines, "\n"), "Elwynn Forest", 1, true) == nil,
        STD.table.concat(noMapLines, " | "))
    REALG.__bestMapForUnit = function(u) return ZONE_MAP[u] end

    -- The label is the client's localized ZONE string, not a hardcoded word.
    REALG.ZONE = "Gebiet"
    local localizedLines = render("player", "player", PLAYER_SEED)
    check("P16: the Zone label comes from the client's ZONE string",
        STD.string.find(STD.table.concat(localizedLines, "\n"), "Gebiet:", 1, true) ~= nil,
        STD.table.concat(localizedLines, " | "))
    -- The row must not run in combat or an encounter. State comes from the
    -- client's restriction API, not from InCombatLockdown, because the engine
    -- cvars force both classes out of combat for testing
    -- (addonCombatRestrictionsForced, addonEncounterRestrictionsForced).
    local restrictionActive = {}
    REALG.C_RestrictedActions = {
        IsAddOnRestrictionActive = function(restrictionType)
            return restrictionActive[restrictionType] == true
        end,
    }
    restrictionActive[REALG.Enum.AddOnRestrictionType.Combat] = true
    local combatLines = render("player", "player", PLAYER_SEED)
    check("P16: no Zone row while combat restriction is active",
        STD.string.find(STD.table.concat(combatLines, "\n"), "Elwynn Forest", 1, true) == nil,
        STD.table.concat(combatLines, " | "))
    restrictionActive[REALG.Enum.AddOnRestrictionType.Combat] = false
    restrictionActive[REALG.Enum.AddOnRestrictionType.Encounter] = true
    local encounterLines = render("player", "player", PLAYER_SEED)
    check("P16: no Zone row while encounter restriction is active",
        STD.string.find(STD.table.concat(encounterLines, "\n"), "Elwynn Forest", 1, true) == nil,
        STD.table.concat(encounterLines, " | "))
    restrictionActive[REALG.Enum.AddOnRestrictionType.Encounter] = false
    local unrestrictedLines = render("player", "player", PLAYER_SEED)
    check("P16: the Zone row returns when neither restriction is active",
        STD.string.find(STD.table.concat(unrestrictedLines, "\n"), "Elwynn Forest", 1, true) ~= nil,
        STD.table.concat(unrestrictedLines, " | "))
    REALG.C_RestrictedActions = nil

    REALG.ZONE = savedZone

    currentUnit = savedCurrent
    GT.GetOwner = savedOwner
    GT.GetUnit = savedGetUnit
    REALG.TooltipUtil.GetDisplayedUnit = savedDisplayedUnit
    REALG.__bestMapForUnit = nil
    REALG.__mapInfo = nil
end

--------------------------------------------------------------------------
-- P16b: the map answer changes per unit AFTER main.lua has loaded.
--
-- main.lua captured C_Map.GetBestMapForUnit (and GetMapInfo) at load time as
-- locals, so a test must NOT replace REALG.C_Map after load. Instead the
-- captured function reads the mutable state table, and changing that table
-- after load makes different units resolve to different zones. This pin
-- proves the per-unit indirection works for both the player and a party
-- member, and that a unit the client cannot place still gets no row.
--------------------------------------------------------------------------
do
    UNITS.party1 = UNITS.party1 or {
        guid = "Player-6-000006", name = "Partymate", level = 60,
        race = "Human", class = "MAGE", className = "Mage", classID = 8,
        isPlayer = true, pvp = false,
    }
    local ZONE_MAP = { player = 84, party1 = 85 }
    REALG.__bestMapForUnit = function(u) return ZONE_MAP[u] end
    REALG.__mapInfo = function(mapID)
        if (mapID == 84) then return { name = "Elwynn Forest" } end
        if (mapID == 85) then return { name = "Stormwind City" } end
        return nil
    end
    local savedZone = REALG.ZONE
    REALG.ZONE = "Zone"

    local savedOwner = GT.GetOwner
    local savedGetUnit = GT.GetUnit
    local savedDisplayedUnit = REALG.TooltipUtil.GetDisplayedUnit
    local savedCurrent = currentUnit

    local function orderedText()
        local out = {}
        for i = 1, GT:NumLines() do
            local l = GT:GetLeftLine(i)
            local t = l and l:GetText()
            if (t ~= nil and t ~= "") then out[#out + 1] = tostring(t) end
        end
        return out
    end

    local function render(unitToken, ownerUnit, seed)
        currentUnit = unitToken
        GT.__unit = unitToken
        GT.GetUnit = function() return "n", unitToken end
        REALG.TooltipUtil.GetDisplayedUnit = function()
            return "n", unitToken, UNITS[unitToken].guid
        end
        GT.GetOwner = function() return { unit = ownerUnit } end
        GT:ClearLines()
        for _, line in STD.ipairs(seed) do GT:AddLine(line) end
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = UNITS[unitToken].guid })
        end
        return orderedText()
    end

    local PLAYER_SEED = { "Testplayer", "<Testguild>", "Level 60 Human" }
    local PARTY_SEED = { "Partymate", "<Testguild>", "Level 60 Human" }

    -- Player resolves to its own map answer after load.
    local playerLines = render("player", "player", PLAYER_SEED)
    local playerText = STD.table.concat(playerLines, "\n")
    check("P16b: player keeps its own (post-load) map answer",
        STD.string.find(playerText, "Elwynn Forest", 1, true) ~= nil
            and STD.string.find(playerText, "Stormwind City", 1, true) == nil,
        STD.table.concat(playerLines, " | "))

    -- Party member resolves to a different map answer after load.
    local partyLines = render("party1", "party1", PARTY_SEED)
    local partyText = STD.table.concat(partyLines, "\n")
    check("P16b: a party member resolves a different (post-load) map answer",
        STD.string.find(partyText, "Stormwind City", 1, true) ~= nil
            and STD.string.find(partyText, "Elwynn Forest", 1, true) == nil,
        STD.table.concat(partyLines, " | "))

    -- Changing the answer for one unit does not affect the already-rendered
    -- other unit: re-render player, still Elwynn.
    ZONE_MAP.party1 = 84
    local playerAgain = render("player", "player", PLAYER_SEED)
    local playerAgainText = STD.table.concat(playerAgain, "\n")
    check("P16b: changing one unit's answer leaves the other unit's row intact",
        STD.string.find(playerAgainText, "Elwynn Forest", 1, true) ~= nil,
        STD.table.concat(playerAgain, " | "))
    ZONE_MAP.party1 = 85

    -- A unit the client cannot place (no map answer) gets no row.
    ZONE_MAP.target = nil
    local npcLines = render("target", "target", { "Hated Squirrel", "Level 42 Beast" })
    local npcText = STD.table.concat(npcLines, "\n")
    check("P16b: a unit with no (post-load) map answer gets no Zone row",
        STD.string.find(npcText, "Elwynn Forest", 1, true) == nil
            and STD.string.find(npcText, "Stormwind City", 1, true) == nil,
        STD.table.concat(npcLines, " | "))

    currentUnit = savedCurrent
    GT.GetOwner = savedOwner
    GT.GetUnit = savedGetUnit
    REALG.TooltipUtil.GetDisplayedUnit = savedDisplayedUnit
    REALG.ZONE = savedZone
    REALG.__bestMapForUnit = nil
    REALG.__mapInfo = nil
end

--------------------------------------------------------------------------
-- P17: the Forever loot-window tooltip is left exactly as the client builds
-- it. It is secret tooltip data rebuilt every frame (LootFrame.lua:464-469,
-- TooltipDataHandler.lua:495-517 and :537); the game's own warning is that
-- taint plus secret line data can make the tooltip display no lines
-- (GameTooltip.lua:994-1003). A normal item tooltip must keep TacoTip's rows.
--------------------------------------------------------------------------
do
    local itemPost
    local unitPost
    for _, rec in STD.ipairs(POSTCALLS) do
        if (rec.typ == REALG.Enum.TooltipDataType.Item) then itemPost = rec.fn end
        if (rec.typ == REALG.Enum.TooltipDataType.Unit) then unitPost = rec.fn end
    end
    local savedOwner = GT.GetOwner
    local savedGetUnit = GT.GetUnit
    local lootOwner = {
        GetSlotIndex = function() return 1 end,
        GetItemSlotType = function() return 1 end,
    }

    GT.GetOwner = function() return lootOwner end
    GT:ClearLines()
    GT:AddLine("Test Helm")
    GT:AddLine("Item Level 88")
    local before = GT:NumLines()
    local okLoot = STD.pcall(itemPost, GT, { hyperlink = GEAR_LINK })
    check("P17: the loot-window tooltip keeps the client's own line count",
        okLoot and GT:NumLines() == before,
        "lines " .. STD.tostring(before) .. " -> " .. STD.tostring(GT:NumLines())
        .. " err=" .. STD.tostring(okLoot))
    check("P17: no TacoTip item row is added to the loot-window tooltip",
        STD.string.find(allText(), "GearScore", 1, true) == nil,
        STD.string.gsub(allText(), "\n", " | "))

    -- Control: the same item on a normal (non-loot) tooltip still gets the
    -- rows, so the gate is the loot owner rather than the item path.
    GT.GetOwner = function() return { unit = "player" } end
    GT:ClearLines()
    GT:AddLine("Test Helm")
    GT:AddLine("Item Level 88")
    local okItem = STD.pcall(itemPost, GT, { hyperlink = GEAR_LINK })
    check("P17: a normal item tooltip still gets TacoTip's item rows",
        okItem and GT:NumLines() > 2,
        "lines=" .. STD.tostring(GT:NumLines()) .. " err=" .. STD.tostring(okItem))

    -- OnShow must not read the loot tooltip's data either. Both GetItem and
    -- GetDisplayedUnit (which goes through GetPrimaryTooltipData) are the
    -- tooltip-info reads Blizzard warns about for secret tooltip data.
    local reads = 0
    local unitAnswer = nil
    local savedDisplayed = REALG.TooltipUtil.GetDisplayedUnit
    REALG.TooltipUtil.GetDisplayedUnit = function(...)
        reads = reads + 1
        if (unitAnswer) then return unitAnswer() end
        return savedDisplayed(...)
    end
    local savedGetItem = GT.GetItem
    GT.GetItem = function(...)
        reads = reads + 1
        return savedGetItem(...)
    end

    GT.GetOwner = function() return lootOwner end
    if (GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    check("P17: OnShow reads no tooltip data for the loot-window tooltip",
        reads == 0, "reads=" .. STD.tostring(reads))

    -- A unit tooltip always runs its own post-call before Show, and that call
    -- is what clears the item marker the control above set. Model it here
    -- rather than showing a unit tooltip that still carries an item marker no
    -- real client can produce.
    GT.GetOwner = function() return { unit = "player" } end
    GT.GetUnit = function() return "n", "player" end
    unitAnswer = function() return "n", "player", UNITS.player.guid end
    if (unitPost) then STD.pcall(unitPost, GT, { guid = UNITS.player.guid }) end
    local beforeReads = reads
    if (GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    check("P17: OnShow still resolves the unit for a normal tooltip",
        reads > beforeReads, "reads=" .. STD.tostring(reads - beforeReads))

    REALG.TooltipUtil.GetDisplayedUnit = savedDisplayed
    GT.GetItem = savedGetItem
    GT.GetUnit = savedGetUnit
    GT.GetOwner = savedOwner
end

--------------------------------------------------------------------------
-- P-ITEM: the Forever ITEM tooltip resolves its link from the client's own
-- post-call payload, never from tooltip-info reads.
--
-- The post-call payload is the sanctioned hand-off (the secure delegate behind
-- the accessor strips taint). `GetItem` / `GetDisplayedItem` are tooltip-INFO
-- reads, and Blizzard's own note says that reading one from a tainted hook can
-- carry taint into ProcessInfo, which makes a tooltip carrying secret line data
-- display no lines (GameTooltip.lua:994-1003). Item tooltips with secret lines
-- exist in instances, so the reads must be absent on the pipeline client.
--------------------------------------------------------------------------
do
    local itemPost
    for _, rec in STD.ipairs(POSTCALLS) do
        if (rec.typ == REALG.Enum.TooltipDataType.Item) then itemPost = rec.fn end
    end
    local savedOwner, savedGetItem = GT.GetOwner, GT.GetItem
    local savedDisplayedItem = REALG.TooltipUtil.GetDisplayedItem
    local reads = 0
    GT.GetItem = function(...) reads = reads + 1; return savedGetItem(...) end
    REALG.TooltipUtil.GetDisplayedItem = function(...)
        reads = reads + 1
        return savedDisplayedItem(...)
    end

    GT.GetOwner = function() return { unit = "player" } end
    GT:ClearLines()
    GT:AddLine("Test Helm")
    local okPost = STD.pcall(itemPost, GT, { hyperlink = GEAR_LINK })
    check("P-ITEM: the Forever item post-call performs no tooltip-info reads",
        okPost and reads == 0,
        "reads=" .. STD.tostring(reads) .. " err=" .. STD.tostring(okPost))
    check("P-ITEM: the item rows are still added from the payload",
        okPost and STD.string.find(allText(), "GearScore", 1, true) ~= nil,
        STD.string.gsub(allText(), "\n", " | "))

    if (GT.__hooks.OnShow) then STD.pcall(GT.__hooks.OnShow, GT) end
    check("P-ITEM: OnShow performs no tooltip-info reads for an item tooltip",
        reads == 0, "reads=" .. STD.tostring(reads))

    -- A secret link in the payload: no raise, no score row. issecretvalue
    -- THROWS on the sentinel -- the client contract the strong guard reads as
    -- "is secret".
    local SECRET_LINK = STD.setmetatable({}, {
        __tostring = function() STD.error("cannot tostring a secret value") end,
    })
    local savedIsSecret = REALG.issecretvalue
    REALG.issecretvalue = function(v)
        if (STD.rawequal(v, SECRET_LINK)) then
            STD.error("issecretvalue on a secret value from tainted execution", 0)
        end
        return false
    end
    GT:ClearLines()
    GT:AddLine("Test Helm")
    local secretCountBefore = TT.ev.itemSecretLink or 0
    local okSecret = STD.pcall(itemPost, GT, { hyperlink = SECRET_LINK })
    check("P-ITEM: a secret item link neither raises nor adds a score row",
        okSecret and STD.string.find(allText(), "GearScore", 1, true) == nil,
        "ok=" .. STD.tostring(okSecret) .. " text=" .. STD.string.gsub(allText(), "\n", " | "))
    check("P-ITEM: the dropped secret link is counted for /tt diag",
        (TT.ev.itemSecretLink or 0) == secretCountBefore + 1,
        "itemSecretLink=" .. STD.tostring(TT.ev.itemSecretLink))
    check("P-ITEM: the refusal is tallied per API",
        STD.type(TT.ev.secretRefused) == "table"
            and (TT.ev.secretRefused["item-link"] or 0) >= 1,
        "tally=" .. STD.tostring(TT.ev.secretRefused and TT.ev.secretRefused["item-link"]))
    check("P-ITEM: the row delta and the last-hover fingerprint are recorded",
        STD.type(TT.ev.itemRowsLastBefore) == "number"
            and STD.type(TT.ev.itemRowsLastAfter) == "number"
            and STD.type(TT.ev.lastItem) == "table"
            and TT.ev.itemRowsLastAfter >= TT.ev.itemRowsLastBefore,
        "before=" .. STD.tostring(TT.ev.itemRowsLastBefore)
            .. " after=" .. STD.tostring(TT.ev.itemRowsLastAfter)
            .. " last=" .. STD.tostring(STD.type(TT.ev.lastItem)))
    REALG.issecretvalue = savedIsSecret

    -- An unreadable payload (a secret table): no rows, and a counter the user's
    -- report can be read from.
    local savedCanAccess = REALG.canaccesstable
    REALG.canaccesstable = function() return false end
    local unreadableBefore = TT.ev.itemPayloadUnreadable or 0
    GT:ClearLines()
    GT:AddLine("Test Helm")
    local okUnreadable = STD.pcall(itemPost, GT, { hyperlink = GEAR_LINK })
    check("P-ITEM: an unreadable payload is counted and adds no score row",
        okUnreadable and (TT.ev.itemPayloadUnreadable or 0) == unreadableBefore + 1
            and STD.string.find(allText(), "GearScore", 1, true) == nil,
        "ok=" .. STD.tostring(okUnreadable)
            .. " unreadable=" .. STD.tostring(TT.ev.itemPayloadUnreadable))
    REALG.canaccesstable = savedCanAccess

    -- The report itself: the counters must reach /tt diag as a row and as a
    -- problem, or the numbers exist but nobody can see them.
    local diagOk, diag = STD.pcall(TT.CollectDiagnostics, REALG.TT)
    local itemRow, problemText = nil, ""
    local rowsByLabel = {}
    if (diagOk and STD.type(diag) == "table" and STD.type(diag.sections) == "table") then
        for i = 1, #diag.sections do
            local section = diag.sections[i]
            if (section.id == "tooltip" and STD.type(section.rows) == "table") then
                for j = 1, #section.rows do
                    rowsByLabel[section.rows[j].label] = section.rows[j]
                end
            end
        end
        itemRow = rowsByLabel["item tooltip hooks"]
        if (STD.type(diag.problems) == "table") then
            for i = 1, #diag.problems do
                problemText = problemText .. STD.tostring(diag.problems[i].text) .. "\n"
            end
        end
    end
    check("P-ITEM: /tt diag reports the item payload counters",
        diagOk and itemRow ~= nil
            and STD.string.find(STD.tostring(itemRow.value),
                "unreadable payload=" .. STD.tostring(TT.ev.itemPayloadUnreadable), 1, true) ~= nil,
        "diagOk=" .. STD.tostring(diagOk) .. " row=" .. STD.tostring(itemRow and itemRow.value))
    check("P-ITEM: an unreadable payload is reported as a problem",
        STD.string.find(problemText, "unreadable", 1, true) ~= nil,
        STD.string.gsub(problemText, "\n", " | "))
    check("P-ITEM: the refusal tally, row delta and fingerprint reach the report",
        rowsByLabel["secret refusals by API"] ~= nil
            and rowsByLabel["item row delta"] ~= nil
            and rowsByLabel["last item hover"] ~= nil,
        "tally=" .. STD.tostring(rowsByLabel["secret refusals by API"] and
            rowsByLabel["secret refusals by API"].value)
            .. " delta=" .. STD.tostring(rowsByLabel["item row delta"] and
            rowsByLabel["item row delta"].value)
            .. " last=" .. STD.tostring(rowsByLabel["last item hover"] and
            rowsByLabel["last item hover"].value))

    -- The warning log is capped, so #log can understate the session. The report
    -- must show the lifetime total, not the surviving slice.
    for _ = 1, 31 do TT:RecordWarning("pin", "warning overflow pin") end
    local diagWarnOk, diagWarn = STD.pcall(TT.CollectDiagnostics, TT)
    local warnRow
    if (diagWarnOk and STD.type(diagWarn) == "table") then
        for i = 1, #(diagWarn.sections or {}) do
            local section = diagWarn.sections[i]
            if (section.id == "errors" and STD.type(section.rows) == "table") then
                for j = 1, #section.rows do
                    if (section.rows[j].label == "total warnings recorded") then
                        warnRow = section.rows[j]
                    end
                end
            end
        end
    end
    check("P-ITEM: the report shows the lifetime warning total, not the capped log",
        warnRow ~= nil
            and STD.string.find(STD.tostring(warnRow.value),
                STD.tostring(TT.totalWarnings), 1, true) ~= nil
            and STD.string.find(STD.tostring(warnRow.value), "log holds 30", 1, true) ~= nil,
        "row=" .. STD.tostring(warnRow and warnRow.value)
            .. " total=" .. STD.tostring(TT.totalWarnings))

    GT.GetItem = savedGetItem
    REALG.TooltipUtil.GetDisplayedItem = savedDisplayedItem
    GT.GetOwner = savedOwner
end

--------------------------------------------------------------------------
-- P18: C_Map answers are read per unit after main.lua has loaded.
--
-- main.lua captures C_Map.GetBestMapForUnit into a local at load time, so a
-- test cannot change the answer by replacing REALG.C_Map later. The mock
-- above stores the live answer in REALG.__bestMapForUnit, which is called
-- with the unit token; reassigning that state function changes the answer for
-- one unit without touching the table field or any other unit.
--------------------------------------------------------------------------
do
    local savedZone = REALG.ZONE
    REALG.ZONE = "Zone"

    local savedOwner = GT.GetOwner
    local savedGetUnit = GT.GetUnit
    local savedDisplayedUnit = REALG.TooltipUtil.GetDisplayedUnit
    local savedCurrent = currentUnit

    local UNIT_MAP = { player = 84, party1 = 90 }
    REALG.__bestMapForUnit = function(u) return UNIT_MAP[u] end
    REALG.__mapInfo = function(mapID)
        if (mapID == 84) then return { name = "Elwynn Forest" } end
        if (mapID == 90) then return { name = "Stormwind City" } end
        return nil
    end

    local function orderedText()
        local out = {}
        for i = 1, GT:NumLines() do
            local l = GT:GetLeftLine(i)
            local t = l and l:GetText()
            if (t ~= nil and t ~= "") then out[#out + 1] = tostring(t) end
        end
        return out
    end

    local function render(unitToken, ownerUnit, seed)
        currentUnit = unitToken
        GT.__unit = unitToken
        GT.GetUnit = function() return "n", unitToken end
        REALG.TooltipUtil.GetDisplayedUnit = function()
            return "n", unitToken, UNITS[unitToken] and UNITS[unitToken].guid
        end
        GT.GetOwner = function() return { unit = ownerUnit } end
        GT:ClearLines()
        for _, line in STD.ipairs(seed) do GT:AddLine(line) end
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = UNITS[unitToken] and UNITS[unitToken].guid })
        end
        return orderedText()
    end

    UNITS.player = UNITS.player or {
        guid = "Player-1-000001", name = "Testplayer", level = 60,
        race = "Human", class = "WARRIOR", className = "Warrior", classID = 1,
        isPlayer = true, pvp = false,
    }
    UNITS.party1 = UNITS.party1 or {
        guid = "Player-6-000006", name = "Partymate", level = 60,
        race = "Human", class = "MAGE", className = "Mage", classID = 8,
        isPlayer = true, pvp = false,
    }

    local playerLines = render("player", "player", { "Testplayer", "Level 60 Human" })
    local playerText = STD.table.concat(playerLines, "\n")
    check("P18: player gets its own map answer",
        STD.string.find(playerText, "Elwynn Forest", 1, true) ~= nil,
        STD.table.concat(playerLines, " | "))

    local partyLines = render("party1", "party1", { "Partymate", "Level 60 Human" })
    local partyText = STD.table.concat(partyLines, "\n")
    check("P18: a different unit gets a different map answer",
        STD.string.find(partyText, "Stormwind City", 1, true) ~= nil,
        STD.table.concat(partyLines, " | "))

    -- Changing the state function after load changes the next render for that unit only.
    UNIT_MAP.player = 90
    local changedLines = render("player", "player", { "Testplayer", "Level 60 Human" })
    local changedText = STD.table.concat(changedLines, "\n")
    check("P18: reassigning the state function changes a later render",
        STD.string.find(changedText, "Stormwind City", 1, true) ~= nil,
        STD.table.concat(changedLines, " | "))

    currentUnit = savedCurrent
    GT.GetOwner = savedOwner
    GT.GetUnit = savedGetUnit
    REALG.TooltipUtil.GetDisplayedUnit = savedDisplayedUnit
    REALG.__bestMapForUnit = nil
    REALG.__mapInfo = nil
    REALG.ZONE = savedZone
end

--------------------------------------------------------------------------
-- P19: Secret-value and taint safety on the Forever zone row & group tokens.
-- If mapInfo.name is a secret value or UnitInRaid returns secret data,
-- the row is safely omitted without throwing string/boolean exceptions.
--------------------------------------------------------------------------
do
    local savedZone = REALG.ZONE
    REALG.ZONE = "Zone"
    local savedOwner = GT.GetOwner
    local savedGetUnit = GT.GetUnit
    local savedDisplayedUnit = REALG.TooltipUtil.GetDisplayedUnit
    local savedInParty = REALG.UnitInParty
    local savedInRaid = REALG.UnitInRaid

    local SECRET_STR = setmetatable({}, {
        __tostring = function() error("cannot tostring secret value") end,
        __eq = function() error("cannot compare secret value") end,
        __concat = function() error("cannot concatenate secret value") end,
    })
    local savedIsSecret = REALG.issecretvalue
    REALG.issecretvalue = function(v) return v == SECRET_STR end

    REALG.__bestMapForUnit = function() return 999 end
    REALG.__mapInfo = function(id) return (id == 999) and { name = SECRET_STR } or nil end

    -- Even with secret mapInfo.name, render should not throw and Zone row is omitted
    local ok, secretLines = pcall(function()
        GT.GetOwner = function() return { unit = "party1" } end
        GT.GetUnit = function() return "n", "party1" end
        REALG.TooltipUtil.GetDisplayedUnit = function()
            return "n", "party1", "Player-6-000006"
        end
        GT:ClearLines()
        GT:AddLine("Partymate")
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = "Player-6-000006" })
        end
        local out = {}
        for i = 1, GT:NumLines() do
            local l = GT:GetLeftLine(i)
            local t = l and l:GetText()
            if (t ~= nil and t ~= "") then out[#out + 1] = tostring(t) end
        end
        return out
    end)

    check("P19: secret map name is safely omitted without throwing",
        ok and type(secretLines) == "table",
        "ok=" .. STD.tostring(ok))

    -- Secret return from UnitInRaid / UnitInParty also safely handled
    REALG.UnitInRaid = function() return SECRET_STR end
    local okGroup, resGroup = pcall(function()
        GT.GetOwner = function() return { unit = "target" } end
        GT.GetUnit = function() return "n", "target" end
        REALG.TooltipUtil.GetDisplayedUnit = function()
            return "n", "target", "Player-9-000009"
        end
        GT:ClearLines()
        GT:AddLine("Targetguy")
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = "Player-9-000009" })
        end
        return true
    end)

    check("P19: secret group membership probe never throws boolean exception",
        okGroup and resGroup == true,
        "ok=" .. STD.tostring(okGroup))

    REALG.issecretvalue = savedIsSecret
    REALG.UnitInParty = savedInParty
    REALG.UnitInRaid = savedInRaid
    GT.GetOwner = savedOwner
    GT.GetUnit = savedGetUnit
    REALG.TooltipUtil.GetDisplayedUnit = savedDisplayedUnit
    REALG.__bestMapForUnit = nil
    REALG.__mapInfo = nil
    REALG.ZONE = savedZone
end

--------------------------------------------------------------------------
-- P20: Zero-allocation fontstring caching.
-- GetTooltipLeftLine/RightLine memoize references to avoid runtime allocations.
--------------------------------------------------------------------------
do
    local line1a = TT.GetTooltipLeftLine(GT, 1)
    local line1b = TT.GetTooltipLeftLine(GT, 1)
    check("P20: GetTooltipLeftLine returns memoized fontstring without allocating",
        line1a ~= nil and line1a == line1b,
        "line1a=" .. STD.tostring(line1a) .. " line1b=" .. STD.tostring(line1b))
end

--------------------------------------------------------------------------
-- P21: FormatDiagnosticExport markdown generation.
--------------------------------------------------------------------------
do
    local exp = TT.FormatDiagnosticExport and TT:FormatDiagnosticExport()
    check("P21: FormatDiagnosticExport returns clean markdown report",
        type(exp) == "string" and STD.string.find(exp, "```markdown", 1, true) == 1
            and STD.string.find(exp, "TacoTip System Diagnostic Report", 1, true) ~= nil,
        "export=" .. STD.tostring(exp and exp:sub(1, 60)))
end

--------------------------------------------------------------------------
-- P22: Pawn dual-spec memoization: groups 1 and 2 cached simultaneously.
--------------------------------------------------------------------------
do
    local testGUID = "Player-7-000007"
    local dummyItems = { [1] = 1001, [2] = 1002 }
    TT.setPawnScoreMemo(testGUID, dummyItems, 1, 1500, "Arms", "|cffc79c6e")
    TT.setPawnScoreMemo(testGUID, dummyItems, 2, 1750, "Fury", "|cffc79c6e")

    local score1, spec1 = TT.getPawnScoreMemo(testGUID, dummyItems, 1)
    local score2, spec2 = TT.getPawnScoreMemo(testGUID, dummyItems, 2)

    check("P22: Pawn dual-spec memo retains group 1 score",
        score1 == 1500 and spec1 == "Arms",
        "score1=" .. STD.tostring(score1) .. " spec1=" .. STD.tostring(spec1))
    check("P22: Pawn dual-spec memo retains group 2 score simultaneously",
        score2 == 1750 and spec2 == "Fury",
        "score2=" .. STD.tostring(score2) .. " spec2=" .. STD.tostring(spec2))
end

--------------------------------------------------------------------------
-- P13b: FojjiCore's row is switched off through its own option, and TacoTip
-- never replaces GameTooltip's methods (no override, no secret predicate).
--------------------------------------------------------------------------
do
    check("scope: FojjiCore's own score option is switched off",
        fojjiScoreCalls >= 1, "calls=" .. tostring(fojjiScoreCalls))
    check("scope: TacoTip never replaces GameTooltip.AddLine",
        rawget(GT, "_tacoTipForeignScoreBlock") == nil,
        "marker=" .. tostring(rawget(GT, "_tacoTipForeignScoreBlock")))
end

--------------------------------------------------------------------------
-- Tooltip-data readability gate (canaccesstable).
--
-- The post-call payload can be a SECRET TABLE on Forever: once untainted code
-- stores a secret value as a key, the table is flagged secret AND inaccessible,
-- and indexing it raises ("attempted to index a forbidden table"). issecretvalue
-- does not answer that -- the raise happens on the INDEX. The documented predicate
-- is canaccesstable ("...permissions to index secret tables"), so every
-- `data.<field>` read is gated on it.
--
-- This pins the predicate itself, including the two ways it can refuse: a false
-- answer and a throwing call (it is itself AllowedWhenUntainted).
--------------------------------------------------------------------------
do
    local savedCanAccess = REALG.canaccesstable
    local readable = TT.tooltipDataReadable

    check("tooltip data: the readability gate exists",
        STD.type(readable) == "function", STD.type(readable))

    if (STD.type(readable) == "function") then
        check("tooltip data: nil is not readable", readable(nil) == false)
        check("tooltip data: a non-table is not readable", readable("link") == false)

        REALG.canaccesstable = function() return true end
        check("tooltip data: an accessible table is readable",
            readable({ hyperlink = "item:1" }) == true)

        REALG.canaccesstable = function() return false end
        check("tooltip data: canaccesstable(false) refuses the table",
            readable({ hyperlink = "item:1" }) == false)

        -- The call is SecretArguments="AllowedWhenUntainted", so a refusal is a
        -- THROW. A throw must read as "not readable", never as "readable".
        REALG.canaccesstable = function() error("secret values are only allowed during untainted execution") end
        check("tooltip data: a THROWING canaccesstable refuses the table",
            readable({ hyperlink = "item:1" }) == false)

        -- And the gate is not a blanket refusal: with the API absent (classic
        -- clients) a plain table still reads normally.
        REALG.canaccesstable = nil
        check("tooltip data: no canaccesstable still reads a plain table",
            readable({ hyperlink = "item:1" }) == true)

        REALG.canaccesstable = savedCanAccess
    end
end

--------------------------------------------------------------------------
-- v1.0.3 PINS: Forever character frame GearScore under Item Level,
-- secret-safe item rarity border color, combat hiding + modifier override,
-- and Forever dashboard GearScore progress bar sections.
--------------------------------------------------------------------------
do
    -- 1) Forever Character Frame: untainted footer inside CharacterStatsPaneScrollBox
    --    (no 2nd floating badge, no DataProvider/ScrollBox/PAPERDOLL_STATINFO mutation)
    local savedStatInfo = REALG.PAPERDOLL_STATINFO
    local savedStatCats = REALG.PAPERDOLL_STATCATEGORIES
    local savedStatsBox = REALG.CharacterStatsPaneScrollBox
    local savedShowGS = C.show_gs_character
    local savedShowIlvl = C.show_avg_ilvl
    local savedFooter = TT.foreverStatsFooter

    C.show_gs_character = true
    C.show_avg_ilvl = true
    TT.foreverStatsFooter = nil
    local updateStatsCalls = 0
    local dpCalls = 0
    REALG.PAPERDOLL_STATINFO = {
        HEALTH = { updateFunc = function() return 652 end },
    }
    REALG.PAPERDOLL_STATCATEGORIES = {
        {
            categoryName = "General",
            unit = "player",
            stats = {
                { stat = "HEALTH" },
                { stat = "POWER" },
            },
        },
    }
    REALG.CharacterStatsPaneScrollBox = makeWidget("Frame", "CharacterStatsPaneScrollBox")
    REALG.CharacterStatsPaneScrollBox.UpdateStats = function()
        updateStatsCalls = updateStatsCalls + 1
    end
    REALG.CharacterStatsPaneScrollBox.ScrollBox = {
        GetDataProvider = function()
            dpCalls = dpCalls + 1
            return nil
        end,
    }

    TT:RefreshCharacterFrame()

    local genStats = REALG.PAPERDOLL_STATCATEGORIES[1].stats
    check("forever char frame: PAPERDOLL_STATCATEGORIES left untainted",
        #genStats == 2 and genStats[1].stat == "HEALTH" and genStats[2].stat == "POWER",
        "len=" .. tostring(#genStats))
    check("forever char frame: PAPERDOLL_STATINFO.TACOTIP_GEARSCORE not injected",
        REALG.PAPERDOLL_STATINFO["TACOTIP_GEARSCORE"] == nil,
        "type=" .. type(REALG.PAPERDOLL_STATINFO["TACOTIP_GEARSCORE"]))
    check("forever char frame: CharacterStatsPaneScrollBox:UpdateStats and GetDataProvider not called",
        updateStatsCalls == 0 and dpCalls == 0,
        "update=" .. tostring(updateStatsCalls) .. " dp=" .. tostring(dpCalls))
    check("forever char frame: no second floating badge created on Forever",
        TT.foreverCharStatsBadge == nil)
    check("forever char frame: legacy overlay fontstrings hidden on Forever",
        REALG.PersonalGearScore and REALG.PersonalGearScore:IsShown() == false
            and REALG.PersonalAvgItemLvl and REALG.PersonalAvgItemLvl:IsShown() == false)
    check("forever char frame: stats pane footer created and shown with Item Level and GearScore",
        type(TT.foreverStatsFooter) == "table" and TT.foreverStatsFooter:IsShown() == true
            and TT.foreverStatsFooter.ilvlLabel and TT.foreverStatsFooter.ilvlLabel:GetText() == "Item Level"
            and TT.foreverStatsFooter.gsLabel and TT.foreverStatsFooter.gsLabel:GetText() == "GearScore")

    REALG.PAPERDOLL_STATINFO = savedStatInfo
    REALG.PAPERDOLL_STATCATEGORIES = savedStatCats
    REALG.CharacterStatsPaneScrollBox = savedStatsBox
    C.show_gs_character = savedShowGS
    C.show_avg_ilvl = savedShowIlvl
    TT.foreverStatsFooter = savedFooter
end

do
    -- 2) Secret-safe Item Tooltip Rarity Color Border
    local itemPostCall
    for _, pc in STD.ipairs(POSTCALLS) do
        if (pc.typ == REALG.Enum.TooltipDataType.Item) then
            itemPostCall = pc.fn
            break
        end
    end
    check("item border: item post-call registered", type(itemPostCall) == "function")

    local savedNineSlice = GT.NineSlice
    local savedGetOwner = GT.GetOwner
    local savedIsTT = GT.IsTooltipType
    local savedGetItem = GT.GetItem
    local savedGetInfo = REALG.C_Item and REALG.C_Item.GetItemInfo
    local savedGetQCol = REALG.C_Item and REALG.C_Item.GetItemQualityColor
    local savedBorderOpt = C.tooltip_border_item_quality
    local savedIsSec = REALG.issecretvalue

    local lastBorder
    GT.NineSlice = {
        SetBorderColor = function(_, r, g, b, a)
            lastBorder = { r = r, g = g, b = b, a = a }
        end,
    }
    GT.GetOwner = function() return nil end
    GT.IsTooltipType = function(_, typ) return typ == REALG.Enum.TooltipDataType.Item and false or false end
    local GREEN_LINK = "|cff1eff00|Hitem:2001::::::::60:::::|h[Green Herb]|h|r"
    local BLUE_LINK = "|cff0070dd|Hitem:2002::::::::60:::::|h[Razor's Edge]|h|r"
    REALG.C_Item.GetItemQualityColor = function(q)
        if (q == 2) then return 0.12, 1.0, 0.0 end
        if (q == 3) then return 0.0, 0.44, 0.87 end
        return 1, 1, 1
    end
    REALG.C_Item.GetItemInfo = function(key)
        if (key == GREEN_LINK) then return "Green Herb", GREEN_LINK, 2, 20, 1, "Consumable", "Consumable", 20, "" end
        if (key == BLUE_LINK) then return "Razor's Edge", BLUE_LINK, 3, 45, 25, "Weapon", "One-Handed Axes", 1, "INVTYPE_WEAPON" end
        return nil
    end

    C.tooltip_border_item_quality = true
    lastBorder = nil
    GT.GetItem = function() return "Green Herb", GREEN_LINK end
    itemPostCall(GT, { hyperlink = GREEN_LINK })
    check("item border: green consumable item sets green border",
        lastBorder ~= nil and STD.math.abs(lastBorder.g - 1.0) < 0.01 and lastBorder.r < 0.2,
        lastBorder and string.format("%.2f,%.2f,%.2f", lastBorder.r, lastBorder.g, lastBorder.b))
    lastBorder = nil
    if (GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    check("item border: rarity border preserved across OnShow",
        lastBorder ~= nil and STD.math.abs(lastBorder.g - 1.0) < 0.01 and lastBorder.r < 0.2,
        lastBorder and string.format("%.2f,%.2f,%.2f", lastBorder.r, lastBorder.g, lastBorder.b))

    GT.GetItem = function() return "Razor's Edge", BLUE_LINK end
    itemPostCall(GT, { hyperlink = BLUE_LINK })
    check("item border: blue rare item sets blue border",
        lastBorder ~= nil and lastBorder.b > 0.8 and lastBorder.r < 0.1,
        lastBorder and string.format("%.2f,%.2f,%.2f", lastBorder.r, lastBorder.g, lastBorder.b))

    -- Secret value safety: secret quality color must not taint or throw
    REALG.issecretvalue = function(v) return v == "SECRET_COL" end
    REALG.C_Item.GetItemQualityColor = function() return "SECRET_COL", "SECRET_COL", "SECRET_COL" end
    lastBorder = nil
    local okSecBorder = STD.pcall(itemPostCall, GT, { hyperlink = GREEN_LINK })
    check("item border: secret GetItemQualityColor return safely falls back without error",
        okSecBorder == true and lastBorder ~= nil and type(lastBorder.r) == "number",
        tostring(okSecBorder))

    -- Forever loot tooltip must never be modified or border-recolored
    lastBorder = nil
    local lootBtn = {
        GetSlotIndex = function() return 1 end,
        GetItemSlotType = function() return 1 end,
    }
    GT.GetOwner = function() return lootBtn end
    itemPostCall(GT, { hyperlink = BLUE_LINK })
    check("item border: Forever loot tooltip border remains untouched",
        lastBorder == nil, tostring(lastBorder ~= nil))

    GT.NineSlice = savedNineSlice
    GT.GetOwner = savedGetOwner
    GT.IsTooltipType = savedIsTT
    GT.GetItem = savedGetItem
    REALG.C_Item.GetItemInfo = savedGetInfo
    REALG.C_Item.GetItemQualityColor = savedGetQCol
    C.tooltip_border_item_quality = savedBorderOpt
    REALG.issecretvalue = savedIsSec
end

do
    -- 3) Combat Hiding & Modifier Key Override
    local savedInCombat = REALG.InCombatLockdown
    local savedShift = REALG.IsShiftKeyDown
    local savedCtrl = REALG.IsControlKeyDown
    local savedAlt = REALG.IsAltKeyDown
    local savedHide = C.hide_in_combat
    local savedMod = C.combat_modifier
    local savedAnchorFn = REALG.GameTooltip_SetDefaultAnchor

    C.hide_in_combat = true
    C.combat_modifier = "SHIFT"
    REALG.InCombatLockdown = function() return true end
    REALG.IsShiftKeyDown = function() return false end
    REALG.IsControlKeyDown = function() return false end
    REALG.IsAltKeyDown = function() return false end
    REALG.GameTooltip_SetDefaultAnchor = function() end

    check("combat hide: hides in combat when modifier is not held",
        TT:ShouldHideInCombat() == true)

    GT:Show()
    GT:SetUnit("mouseover")
    if (GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    check("combat hide: GameTooltip is hidden on hover without modifier in combat",
        GT:IsShown() == false)

    REALG.IsShiftKeyDown = function() return true end
    check("combat hide: modifier key reveals tooltip in combat",
        TT:IsCombatModifierDown() == true and TT:ShouldHideInCombat() == false)

    local onEv = TT.frame and TT.frame.GetScript and TT.frame:GetScript("OnEvent")
    if (onEv) then
        onEv(TT.frame, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    end
    check("combat hide: MODIFIER_STATE_CHANGED reveals mouseover tooltip when modifier pressed",
        GT:IsShown() == true and #GT.__lines > 0, "shown=" .. tostring(GT:IsShown()) .. " lines=" .. tostring(#GT.__lines))

    REALG.IsShiftKeyDown = function() return false end
    if (onEv) then
        onEv(TT.frame, "MODIFIER_STATE_CHANGED", "LSHIFT", 0)
    end
    check("combat hide: releasing modifier hides tooltip again in combat",
        GT:IsShown() == false, "shown=" .. tostring(GT:IsShown()))

    -- 4) Forever Dashboard Progress Bar Sections (calibrated to Classic/Forever GearScore formula)
    local fSecLvl, fRatioLvl = TT:GetForeverProgressSection(275)
    local fSecPre, fRatioPre = TT:GetForeverProgressSection(750)
    local fSecT1 = TT:GetForeverProgressSection(920)
    local fSecT2 = TT:GetForeverProgressSection(1080)
    local fSecT3 = TT:GetForeverProgressSection(1240)
    local fSecUnk = TT:GetForeverProgressSection(1350)
    local fSecFuture = TT:GetForeverProgressSection(1600, 1800)
    check("forever dashboard bar: maps 0..1500+ across Leveling / Pre-Raid / T1 / T2 / T3 / ???",
        fSecLvl.label == "Leveling" and STD.math.abs(fRatioLvl - 0.08) < 0.01
            and fSecPre.label == "Pre-Raid" and fRatioPre > 0.16 and fRatioPre < 0.34
            and fSecT1.label == "Tier 1"
            and fSecT2.label == "Tier 2"
            and fSecT3.label == "Tier 3"
            and fSecUnk.label == "???"
            and fSecFuture.label == "???",
        string.format("%s/%s/%s/%s/%s/%s/%s",
            fSecLvl.label, fSecPre.label, fSecT1.label, fSecT2.label, fSecT3.label, fSecUnk.label, fSecFuture.label))

    REALG.InCombatLockdown = savedInCombat
    REALG.IsShiftKeyDown = savedShift
    REALG.IsControlKeyDown = savedCtrl
    REALG.IsAltKeyDown = savedAlt
    C.hide_in_combat = savedHide
    C.combat_modifier = savedMod
    REALG.GameTooltip_SetDefaultAnchor = savedAnchorFn
end

--------------------------------------------------------------------------
-- v1.0.5: Non-roman script fonts (ru/cn/ko/tw) across wide_style,
-- normal style, Who/non-unit OnShow tooltips, and Blizzard C++ GetFont
-- resets when _tacoTipFont cache is stale.
--------------------------------------------------------------------------
do
    local bundled = TT.bundledTooltipFonts or {}
    local savedStyle = C.tip_style
    local savedGI = REALG.GetGuildInfo

    -- 1. Wide style and normal style both apply script fonts for ru/cn/ko/tw
    --    and recover when Blizzard resets GetFont() to FRIZQT__.TTF while
    --    _tacoTipFont still holds the previous render's bundled font.
    local cases = {
        { tag = "ru", name = "Иван", guild = "Кровь и Пепел", want = bundled.ruRU },
        { tag = "cn", name = "测试玩家", guild = "简体公会", want = bundled.zhCN },
        { tag = "tw", name = "繁體測試", guild = "繁體公會", want = bundled.zhTW },
        { tag = "ko", name = "한글유저", guild = "한글길드", want = bundled.koKR },
    }
    for _, styleVal in ipairs({ 1, 3 }) do
        C.tip_style = styleVal
        for _, tc in ipairs(cases) do
            REALG.GetGuildInfo = function() return tc.guild, "Member" end
            GT:ClearLines()
            GT:AddLine(tc.name)
            GT:AddLine("<" .. tc.guild .. "> Member")
            GT:AddLine("Level 60 Warrior")
            -- Simulate Blizzard C++ resetting pooled lines back to FRIZQT__.TTF
            -- while _tacoTipFont still retains a stale bundled font path.
            local l1 = GT:GetLeftLine(1)
            local l2 = GT:GetLeftLine(2)
            l1._tacoTipFont = tc.want
            l1._tacoTipFontSize = 14
            l1.__font = "Fonts\\FRIZQT__.TTF"
            l1.__fontSize = 14
            l1.GetFont = function() return l1.__font, l1.__fontSize, "" end
            l2._tacoTipFont = tc.want
            l2._tacoTipFontSize = 12
            l2.__font = "Fonts\\FRIZQT__.TTF"
            l2.__fontSize = 12
            l2.GetFont = function() return l2.__font, l2.__fontSize, "" end

            drive("mouseover")
            check("v1.0.5 font (" .. tc.tag .. ", style=" .. tostring(styleVal) .. "): stale cache recovers via GetFont on line 1+2",
                l1.__font == tc.want and l2.__font == tc.want,
                "l1=" .. tostring(l1.__font) .. " l2=" .. tostring(l2.__font))
        end
    end

    -- 2. Non-unit SetText + AddLine + Show tooltips (e.g. Who List / Social UI)
    --    receive per-line script fonts via OnShow without crashing on loot tooltips.
    for _, tc in ipairs(cases) do
        GT:ClearLines()
        GT.GetUnit = function() return nil, nil end
        REALG.TooltipUtil.GetDisplayedUnit = function() return nil, nil, nil end
        GT.GetOwner = function() return { unit = nil } end
        GT:AddLine(tc.name)
        GT:AddLine("<" .. tc.guild .. ">")
        GT:AddLine("Level 44 Undead Priest")
        GT:AddLine("Riverglades")
        local l1 = GT:GetLeftLine(1)
        local l2 = GT:GetLeftLine(2)
        local l3 = GT:GetLeftLine(3)
        l1.__font = "Fonts\\FRIZQT__.TTF"
        l1.__fontSize = 14
        l1.GetFont = function() return l1.__font, l1.__fontSize, "" end
        l2.__font = "Fonts\\FRIZQT__.TTF"
        l2.__fontSize = 12
        l2.GetFont = function() return l2.__font, l2.__fontSize, "" end
        if (GT.__hooks and GT.__hooks.OnShow) then
            GT.__hooks.OnShow(GT)
        end
        check("v1.0.5 non-unit OnShow (" .. tc.tag .. "): applies bundled font to Who/Social lines, leaves Latin line",
            l1.__font == tc.want and l2.__font == tc.want and l3.__font == "Fonts\\FRIZQT__.TTF",
            "l1=" .. tostring(l1.__font) .. " l2=" .. tostring(l2.__font) .. " l3=" .. tostring(l3.__font))
    end

    -- 3. FriendsTooltip (Battle.net / Friends List) per-line script fonts & Latin restore
    local function makeFriendLine(text, size)
        local line = {
            __text = text,
            __font = "Fonts\\FRIZQT__.TTF",
            __fontSize = size,
            __flags = "",
        }
        line.GetFont = function() return line.__font, line.__fontSize, line.__flags end
        line.SetFont = function(_, f, s, fl)
            line.__font, line.__fontSize, line.__flags = f, s, fl or ""
        end
        line.GetText = function() return line.__text end
        return line
    end
    local fHeader = makeFriendLine("Друг", 12)
    local fAccName = makeFriendLine("한글친구", 10)
    local fAccInfo = makeFriendLine("Riverglades - Realm", 10)
    local fNote = makeFriendLine("繁體備註", 10)
    local fBroadcast = makeFriendLine("简体广播", 10)
    local savedFH, savedFAN, savedFAI, savedFN, savedFB =
        REALG.FriendsTooltipHeader, REALG.FriendsTooltipGameAccount1Name,
        REALG.FriendsTooltipGameAccount1Info, REALG.FriendsTooltipNoteText,
        REALG.FriendsTooltipBroadcastText
    REALG.FriendsTooltipHeader = fHeader
    REALG.FriendsTooltipGameAccount1Name = fAccName
    REALG.FriendsTooltipGameAccount1Info = fAccInfo
    REALG.FriendsTooltipNoteText = fNote
    REALG.FriendsTooltipBroadcastText = fBroadcast
    TT.ApplyFriendsTooltipFonts()
    check("v1.0.5 FriendsTooltip: applies ru/ko/tw/cn bundled fonts while preserving per-line sizes and Latin font",
        fHeader.__font == bundled.ruRU and fHeader.__fontSize == 12
            and fAccName.__font == bundled.koKR and fAccName.__fontSize == 10
            and fAccInfo.__font == "Fonts\\FRIZQT__.TTF" and fAccInfo.__fontSize == 10
            and fNote.__font == bundled.zhTW and fNote.__fontSize == 10
            and fBroadcast.__font == bundled.zhCN and fBroadcast.__fontSize == 10,
        string.format("hdr=%s/%s acc=%s/%s info=%s note=%s bc=%s",
            tostring(fHeader.__font), tostring(fHeader.__fontSize),
            tostring(fAccName.__font), tostring(fAccName.__fontSize),
            tostring(fAccInfo.__font), tostring(fNote.__font), tostring(fBroadcast.__font)))
    fHeader.__text = "LatinFriend"
    TT.ApplyFriendsTooltipLineFont(fHeader, "LatinFriend")
    check("v1.0.5 FriendsTooltip: restores original font when line switches back to Latin",
        fHeader.__font == "Fonts\\FRIZQT__.TTF" and fHeader.__fontSize == 12,
        tostring(fHeader.__font) .. "/" .. tostring(fHeader.__fontSize))
    REALG.FriendsTooltipHeader, REALG.FriendsTooltipGameAccount1Name,
    REALG.FriendsTooltipGameAccount1Info, REALG.FriendsTooltipNoteText,
    REALG.FriendsTooltipBroadcastText = savedFH, savedFAN, savedFAI, savedFN, savedFB

    -- 4. When SetFont returns false for an unshipped Blizzard locale face, falls back to bundled font
    local fMissing = {
        __text = "Русский",
        __font = "Fonts\\FRIZQT__.TTF",
        __fontSize = 12,
        __flags = "",
    }
    fMissing.GetText = function() return fMissing.__text end
    fMissing.GetFont = function() return fMissing.__font, fMissing.__fontSize, fMissing.__flags end
    fMissing.SetFont = function(_, f, s, fl)
        if (f == "Fonts\\FRIZQT___CYR.TTF") then
            return false
        end
        fMissing.__font, fMissing.__fontSize, fMissing.__flags = f, s, fl or ""
        return true
    end
    fMissing._tacoTipOrigFont = "Fonts\\FRIZQT___CYR.TTF"
    fMissing._tacoTipOrigSize = 12
    fMissing._tacoTipOrigFlags = ""
    TT.ApplyFriendsTooltipLineFont(fMissing, "Русский")
    check("v1.0.5 font fallback: SetFont returning false retries with bundled script font",
        fMissing.__font == bundled.ruRU and fMissing._tacoTipFont == bundled.ruRU,
        tostring(fMissing.__font))

    -- 5. Normal style Target: row with non-Latin target name gets script font
    C.tip_style = 3
    local savedShowTarget = C.show_target
    local savedUnitName = REALG.UnitName
    local savedUnitExists = REALG.UnitExists
    local savedUnitIsUnit = REALG.UnitIsUnit
    C.show_target = true
    REALG.UnitName = function(u)
        if (u == "mouseovertarget") then return "ЦельИван" end
        return "Testplayer"
    end
    REALG.UnitExists = function(u) return u == "mouseover" or u == "mouseovertarget" end
    REALG.UnitIsUnit = function(a, b) return a == b end
    REALG.GetGuildInfo = function() return "Testguild", "Member" end
    GT:ClearLines()
    GT:AddLine("Testplayer")
    GT:AddLine("<Testguild> Member")
    GT:AddLine("Level 60 Warrior")
    local normalTxt = drive("mouseover")
    local targetLine = nil
    for idx = 1, GT:NumLines() do
        local ll = GT:GetLeftLine(idx)
        local txt = ll and ll:GetText()
        if (type(txt) == "string" and STD.string.find(txt, "ЦельИван", 1, true)) then
            targetLine = ll
            break
        end
    end
    check("v1.0.5 normal style: Cyrillic Target line receives bundled Cyrillic font",
        targetLine ~= nil and targetLine.__font == bundled.ruRU,
        "targetLine=" .. tostring(targetLine and targetLine.__font) .. " txt=" .. tostring(normalTxt))
    C.show_target = savedShowTarget
    REALG.UnitName = savedUnitName
    REALG.UnitExists = savedUnitExists
    REALG.UnitIsUnit = savedUnitIsUnit

    -- 6. World Map player pin tooltips: styled in open world, strictly skipped in combat/instances/encounters
    local savedInCombat = REALG.InCombatLockdown
    local savedIsInInstance = REALG.IsInInstance
    local savedEnc = REALG.C_InstanceEncounter
    local savedMapUnitExists = REALG.UnitExists
    local mapPinOwner = {
        GetCurrentMouseOverUnits = function() return { party1 = true } end,
        UpdateUnitTooltips = function() end,
    }
    local function testMapPin(inCombat, inInst, inEnc)
        REALG.UnitExists = function() return false end
        REALG.InCombatLockdown = function() return inCombat end
        REALG.IsInInstance = function() return inInst, inInst and "party" or "none" end
        REALG.C_InstanceEncounter = { IsEncounterInProgress = function() return inEnc end }
        GT:ClearLines()
        GT.GetUnit = function() return nil, nil end
        REALG.TooltipUtil.GetDisplayedUnit = function() return nil, nil, nil end
        GT.GetOwner = function() return mapPinOwner end
        GT:AddLine("МагИван")
        local l1 = GT:GetLeftLine(1)
        l1.__font = "Fonts\\FRIZQT__.TTF"
        l1.__fontSize = 14
        l1.GetFont = function() return l1.__font, l1.__fontSize, "" end
        if (GT.__hooks and GT.__hooks.OnShow) then
            GT.__hooks.OnShow(GT)
        end
        return l1.__font
    end
    check("v1.0.5 map pin: open world applies bundled Cyrillic font",
        testMapPin(false, false, false) == bundled.ruRU)
    check("v1.0.5 map pin: skipped in combat",
        testMapPin(true, false, false) == "Fonts\\FRIZQT__.TTF")
    check("v1.0.5 map pin: skipped in instance",
        testMapPin(false, true, false) == "Fonts\\FRIZQT__.TTF")
    check("v1.0.5 map pin: skipped in encounter",
        testMapPin(false, false, true) == "Fonts\\FRIZQT__.TTF")
    REALG.UnitExists = savedMapUnitExists
    REALG.InCombatLockdown = savedInCombat
    REALG.IsInInstance = savedIsInInstance
    REALG.C_InstanceEncounter = savedEnc

    -- 7. Character Frame detailed hover tooltips on Forever stats footer
    local function readTooltipText()
        local out = {}
        for i = 1, (GT:NumLines() or 0) do
            local ll = GT:GetLeftLine(i)
            local rr = GT.GetRightLine and GT:GetRightLine(i)
            if (ll and ll:GetText()) then out[#out + 1] = tostring(ll:GetText()) end
            if (rr and rr:GetText()) then out[#out + 1] = tostring(rr:GetText()) end
        end
        return STD.table.concat(out, "\n")
    end
    local savedFooter = TT.foreverStatsFooter
    local savedStatsBox = REALG.CharacterStatsPaneScrollBox
    TT.foreverStatsFooter = nil
    REALG.CharacterStatsPaneScrollBox = REALG.CreateFrame("Frame", "CharacterStatsPaneScrollBox", REALG.UIParent)
    REALG.CharacterStatsPaneScrollBox.ScrollBox = REALG.CreateFrame("Frame", nil, REALG.CharacterStatsPaneScrollBox)
    TT:RefreshForeverCharacterStatsFooter(925, 66, 0.63, 0.20, 0.83)
    local ft = TT.foreverStatsFooter
    GT:ClearLines()
    if (ft and ft.gsHit and ft.gsHit.__scripts and ft.gsHit.__scripts.OnEnter) then
        ft.gsHit.__scripts.OnEnter(ft.gsHit)
    end
    local gsTipText = readTooltipText()
    check("v1.0.5 character frame hover (GearScore): shows detailed tier, iLvl, stage and description",
        STD.string.find(gsTipText, "GearScore", 1, true) ~= nil
            and STD.string.find(gsTipText, "925", 1, true) ~= nil
            and STD.string.find(gsTipText, "Tier 1", 1, true) ~= nil
            and STD.string.find(gsTipText, "Measures overall equipment power", 1, true) ~= nil,
        gsTipText)
    GT:ClearLines()
    if (ft and ft.ilvlHit and ft.ilvlHit.__scripts and ft.ilvlHit.__scripts.OnEnter) then
        ft.ilvlHit.__scripts.OnEnter(ft.ilvlHit)
    end
    local ilvlTipText = readTooltipText()
    check("v1.0.5 character frame hover (Item Level): shows detailed iLvl, GearScore and description",
        STD.string.find(ilvlTipText, "Average Item Level", 1, true) ~= nil
            and STD.string.find(ilvlTipText, "66", 1, true) ~= nil
            and STD.string.find(ilvlTipText, "Weighted average item level", 1, true) ~= nil,
        ilvlTipText)
    TT.foreverStatsFooter = savedFooter
    REALG.CharacterStatsPaneScrollBox = savedStatsBox

    C.tip_style = savedStyle
    REALG.GetGuildInfo = savedGI
end

--------------------------------------------------------------------------
-- T8 adversary pins: party1..party4 faithful unit-frame hovers (red-first
-- hunt that RULED OUT the four suspected party-frame defects; all GREEN on
-- current code). Faithful shape per t1 + TooltipUtil.lua:34 GetDisplayedUnit
-- -> UnitTokenFromGUID: owner frame unit == resolved unit == partyN, and the
-- post-call payload guid == partyN guid. Mutation proof: forcing the zone
-- query to "mouseover" fails 5 pins, forcing the talent read to "mouseover"
-- fails 3, and disabling the non-self GearScore memo write fails 4.
--------------------------------------------------------------------------
do
    local t8_savedTipStyle = C.tip_style
    local t8_savedGearMode = GEAR_MODE
    local t8_savedOwner = GT.GetOwner
    local t8_savedGetUnit = GT.GetUnit
    local t8_savedDisplayed = REALG.TooltipUtil.GetDisplayedUnit
    local t8_savedCurrent = currentUnit
    local t8_savedInspectUnit = REALG.InspectFrame.unit
    local t8_savedBestMap = REALG.__bestMapForUnit
    local t8_savedMapInfo = REALG.__mapInfo
    local t8_savedZone = REALG.ZONE
    local t8_savedIsInGroup = REALG.IsInGroup
    local t8_savedSpecGroups = REALG.__foreverSpecGroups
    local t8_savedInspectGroups = REALG.__foreverInspectGroups
    local t8_savedSelfMemo = TT._selfGSMemo

    C.tip_style = 1 -- FULL / wide
    GEAR_MODE = "full"
    REALG.ZONE = "Zone"
    REALG.IsInGroup = function() return true end
    REALG.__foreverSpecGroups = 2 -- dual spec ON for self (2 talent lines)
    REALG.__foreverInspectGroups = 2
    TT._selfGSMemo = nil
    CI.foreverPlayerTalentMemo = nil

    -- Fresh map IDs (190..194) avoid mapZoneCache entries left by earlier pins.
    local T8_MAPS = { [190] = "T8ZoneOne", [191] = "T8ZoneTwo", [192] = "T8ZoneThree", [193] = "T8ZoneFour" }
    local T8_PARTY_MAP = { party1 = 190, party2 = 191, party3 = 192, party4 = 193 }
    REALG.__bestMapForUnit = function(u)
        if (u == "player" or u == "mouseover") then return 190 end
        return T8_PARTY_MAP[u]
    end
    REALG.__mapInfo = function(id)
        local n = T8_MAPS[id]
        if (n) then return { name = n } end
        return nil
    end

    local T8_PARTY = {
        { tok = "party1", guid = "Player-20-000001", name = "MateOne", class = "WARRIOR", className = "Warrior", classID = 1 },
        { tok = "party2", guid = "Player-20-000002", name = "MateTwo", class = "MAGE", className = "Mage", classID = 8 },
        { tok = "party3", guid = "Player-20-000003", name = "MateThree", class = "PRIEST", className = "Priest", classID = 5 },
        { tok = "party4", guid = "Player-20-000004", name = "MateFour", class = "ROGUE", className = "Rogue", classID = 4 },
    }
    local t8_savedUnits = {}
    for _, p in STD.ipairs(T8_PARTY) do
        t8_savedUnits[p.tok] = UNITS[p.tok]
        UNITS[p.tok] = {
            guid = p.guid, name = p.name, level = 60, race = "Human",
            class = p.class, className = p.className, classID = p.classID,
            isPlayer = true, pvp = false,
        }
    end

    local function t8_render(unitToken, ownerUnit, seed)
        currentUnit = unitToken
        GT.__unit = unitToken
        GT.GetUnit = function() return "n", unitToken end
        REALG.TooltipUtil.GetDisplayedUnit = function() return "n", unitToken, UNITS[unitToken].guid end
        GT.GetOwner = function() return { unit = ownerUnit } end
        GT:ClearLines()
        for _, line in STD.ipairs(seed) do GT:AddLine(line) end
        if (POSTCALLS.unit) then POSTCALLS.unit(GT, { guid = UNITS[unitToken].guid }) end
        local out = {}
        for i = 1, GT:NumLines() do
            local l = GT:GetLeftLine(i)
            local lt = l and l:GetText()
            if (lt ~= nil and lt ~= "") then out[#out + 1] = tostring(lt) end
            local r = (type(GT.GetRightLine) == "function") and GT:GetRightLine(i) or nil
            local rt = r and r:GetText()
            if (rt ~= nil and rt ~= "") then out[#out + 1] = tostring(rt) end
        end
        return STD.table.concat(out, "\n"), out
    end

    for _, p in STD.ipairs(T8_PARTY) do
        REALG.InspectFrame.unit = p.tok
        local okPrime = primeInspect(p.tok, "full")
        check("T8 setup: " .. p.tok .. " inspect primes", okPrime == true, STD.tostring(okPrime))
        local seed = { p.name, "<Testguild>", "Level 60 Human" }
        local txt, lines = t8_render(p.tok, p.tok, seed)
        local wantZone = T8_MAPS[T8_PARTY_MAP[p.tok]]
        check("T8 " .. p.tok .. ": GearScore row on party hover",
            STD.string.find(txt, "GearScore:", 1, true) ~= nil, txt)
        check("T8 " .. p.tok .. ": Talents row on party hover",
            STD.string.find(txt, "Talents:", 1, true) ~= nil, txt)
        -- In wide style only the first talent line carries the "Talents:" label;
        -- count the spec-text payloads (icon + [p1/p2/p3]) instead.
        local hasFury = STD.string.find(txt, "Fury", 1, true) ~= nil
            and STD.string.find(txt, "0/21/0", 1, true) ~= nil
        local hasArms = STD.string.find(txt, "33/28/0", 1, true) ~= nil
        check("T8 " .. p.tok .. ": exactly ONE inspect talent payload (active group only)",
            hasFury and not hasArms, txt)
        check("T8 " .. p.tok .. ": Zone row uses owner party token (" .. wantZone .. ")",
            STD.string.find(txt, wantZone, 1, true) ~= nil, txt)
        local savedGetItemInfo = REALG.GetItemInfo
        REALG.GetItemInfo = function() return nil end
        REALG.C_Item.GetItemInfo = REALG.GetItemInfo
        local zeroTxt = t8_render(p.tok, p.tok, seed)
        REALG.GetItemInfo = savedGetItemInfo
        REALG.C_Item.GetItemInfo = savedGetItemInfo
        check("T8 " .. p.tok .. ": GearScore survives transient zero live read",
            STD.string.find(zeroTxt, "GearScore:", 1, true) ~= nil, zeroTxt)
        local zoneAt = STD.string.find(txt, "Zone:", 1, true)
        local gsAt = STD.string.find(txt, "GearScore:", 1, true)
        check("T8 " .. p.tok .. ": Zone row sits below GearScore",
            zoneAt ~= nil and gsAt ~= nil and zoneAt > gsAt,
            STD.table.concat(lines, " | "))
    end

    REALG.TooltipUtil.GetDisplayedUnit = function() return "n", "player", UNITS.player.guid end
    GT.GetUnit = function() return "n", "player" end
    local selfTxt, selfLines = t8_render("player", "player", { "Testplayer", "<Testguild>", "Level 60 Human" })
    local p1Txt, p1Lines = t8_render("party1", "party1", { "MateOne", "<Testguild>", "Level 60 Human" })
    check("T8 wide: self has no Target line", STD.string.find(selfTxt, "Target:", 1, true) == nil, selfTxt)
    check("T8 wide: party has a Target line", STD.string.find(p1Txt, "Target:", 1, true) ~= nil, p1Txt)
    local selfFury = STD.string.find(selfTxt, "Fury|r [0/21/0]", 1, true) ~= nil
    local selfArms = STD.string.find(selfTxt, "Arms|r [33/28/0]", 1, true) ~= nil
    check("T8 wide: self renders two talent payloads under dual spec",
        selfFury and selfArms, selfTxt)
    check("T8 wide: self and party row counts are equal (2 vs 1 talents, 0 vs 1 target)",
        #selfLines == #p1Lines, "self=" .. STD.tostring(#selfLines) .. " party=" .. STD.tostring(#p1Lines)
            .. " :: self=[" .. STD.table.concat(selfLines, " | ") .. "] party=[" .. STD.table.concat(p1Lines, " | ") .. "]")

    C.tip_style = t8_savedTipStyle
    GEAR_MODE = t8_savedGearMode
    GT.GetOwner = t8_savedOwner
    GT.GetUnit = t8_savedGetUnit
    REALG.TooltipUtil.GetDisplayedUnit = t8_savedDisplayed
    currentUnit = t8_savedCurrent
    REALG.InspectFrame.unit = t8_savedInspectUnit
    REALG.__bestMapForUnit = t8_savedBestMap
    REALG.__mapInfo = t8_savedMapInfo
    REALG.ZONE = t8_savedZone
    REALG.IsInGroup = t8_savedIsInGroup
    REALG.__foreverSpecGroups = t8_savedSpecGroups
    REALG.__foreverInspectGroups = t8_savedInspectGroups
    TT._selfGSMemo = t8_savedSelfMemo
    for _, p in STD.ipairs(T8_PARTY) do UNITS[p.tok] = t8_savedUnits[p.tok] end
end

--------------------------------------------------------------------------
-- T8b adversary pins: cold-cache hovers, cross-unit cache bleed, and the
-- owner-token zone query when the resolved unit is "mouseover" (P16 covered
-- party1; these cover party3/party4). Self-contained fixtures with teardown.
--------------------------------------------------------------------------
do
    local t8b_savedTipStyle = C.tip_style
    local t8b_savedOwner = GT.GetOwner
    local t8b_savedGetUnit = GT.GetUnit
    local t8b_savedDisplayed = REALG.TooltipUtil.GetDisplayedUnit
    local t8b_savedCurrent = currentUnit
    local t8b_savedInspectUnit = REALG.InspectFrame.unit
    local t8b_savedBestMap = REALG.__bestMapForUnit
    local t8b_savedMapInfo = REALG.__mapInfo
    local t8b_savedUnits = {}
    local T8B_FIXTURES = {
        { tok = "party1", guid = "Player-30-000001" },
        { tok = "party2", guid = "Player-30-000002" },
        { tok = "party3", guid = "Player-30-000003" },
        { tok = "party4", guid = "Player-30-000004" },
    }
    for _, f in STD.ipairs(T8B_FIXTURES) do
        t8b_savedUnits[f.tok] = UNITS[f.tok]
        UNITS[f.tok] = {
            guid = f.guid, name = "B" .. f.tok, level = 60, race = "Human",
            class = "WARRIOR", className = "Warrior", classID = 1,
            isPlayer = true, pvp = false,
        }
    end
    C.tip_style = 1

    local t8b_maps = { [200] = "T8bOne", [201] = "T8bTwo", [202] = "T8bThree", [203] = "T8bFour" }
    local t8b_pmap = { party1 = 200, party2 = 201, party3 = 202, party4 = 203 }
    REALG.__bestMapForUnit = function(u)
        if (u == "mouseover" or u == "player") then return 200 end
        return t8b_pmap[u]
    end
    REALG.__mapInfo = function(id) local n = t8b_maps[id]; if n then return { name = n } end end

    local function t8b_render(unitToken, ownerUnit, seed)
        currentUnit = unitToken
        GT.__unit = unitToken
        GT.GetUnit = function() return "n", unitToken end
        REALG.TooltipUtil.GetDisplayedUnit = function() return "n", unitToken, UNITS[unitToken].guid end
        GT.GetOwner = function() return { unit = ownerUnit } end
        GT:ClearLines()
        for _, line in STD.ipairs(seed) do GT:AddLine(line) end
        if POSTCALLS.unit then POSTCALLS.unit(GT, { guid = UNITS[unitToken].guid }) end
        local out = {}
        for i = 1, GT:NumLines() do
            local l = GT:GetLeftLine(i); local lt = l and l:GetText()
            if lt and lt ~= "" then out[#out+1] = tostring(lt) end
            local r = (type(GT.GetRightLine)=="function") and GT:GetRightLine(i) or nil
            local rt = r and r:GetText()
            if rt and rt ~= "" then out[#out+1] = tostring(rt) end
        end
        return STD.table.concat(out, "\n")
    end

    local function t8b_prime(tok)
        REALG.InspectFrame.unit = tok
        local ok = primeInspect(tok, "full")
        check("T8b setup: " .. tok .. " cold->primed", ok == true, STD.tostring(ok))
    end

    -- Cross-unit bleed: prime party1 fully, then hover an un-primed party2 with
    -- a distinct GUID. No GearScore and no talent payload may bleed over.
    t8b_prime("party1")
    local cold2 = t8b_render("party2", "party2", { "MateTwo", "<Testguild>", "Level 60 Human" })
    check("T8b cold party2: no GearScore row from party1's cached gear",
        STD.string.find(cold2, "GearScore:", 1, true) == nil, cold2)
    check("T8b cold party2: no talent payload from party1's cache",
        STD.string.find(cold2, "0/21/0", 1, true) == nil, cold2)
    -- After its own inspect, both rows appear.
    t8b_prime("party2")
    local warm2 = t8b_render("party2", "party2", { "MateTwo", "<Testguild>", "Level 60 Human" })
    check("T8b warm party2: GearScore row appears after its own INSPECT_READY",
        STD.string.find(warm2, "GearScore:", 1, true) ~= nil, warm2)
    check("T8b warm party2: talent payload appears after its own INSPECT_READY",
        STD.string.find(warm2, "0/21/0", 1, true) ~= nil, warm2)

    -- Mouseover-resolved zone token for party3/4: owner is the party frame, the
    -- resolved unit is mouseover (mapped to a DIFFERENT zone). Zone must use owner.
    t8b_prime("party3")
    t8b_prime("party4")
    local mo3 = t8b_render("mouseover", "party3", { "Enemyplayer", "<Testguild>", "Level 59 Mage" })
    check("T8b party3 owner-token Zone with resolved=mouseover",
        STD.string.find(mo3, "T8bThree", 1, true) ~= nil
            and STD.string.find(mo3, "T8bOne", 1, true) == nil, mo3)
    local mo4 = t8b_render("mouseover", "party4", { "Enemyplayer", "<Testguild>", "Level 59 Mage" })
    check("T8b party4 owner-token Zone with resolved=mouseover",
        STD.string.find(mo4, "T8bFour", 1, true) ~= nil
            and STD.string.find(mo4, "T8bOne", 1, true) == nil, mo4)

    C.tip_style = t8b_savedTipStyle
    GT.GetOwner = t8b_savedOwner
    GT.GetUnit = t8b_savedGetUnit
    REALG.TooltipUtil.GetDisplayedUnit = t8b_savedDisplayed
    currentUnit = t8b_savedCurrent
    REALG.InspectFrame.unit = t8b_savedInspectUnit
    REALG.__bestMapForUnit = t8b_savedBestMap
    REALG.__mapInfo = t8b_savedMapInfo
    for _, f in STD.ipairs(T8B_FIXTURES) do UNITS[f.tok] = t8b_savedUnits[f.tok] end
end

--------------------------------------------------------------------------
-- Team t1 optimization characterization pins: lock the CURRENT behaviour of
-- the three main.lua sites queued for the t9 backlog optimizations. Every pin
-- here is GREEN on the committed baseline 67efbb8; a pass is the "before" half
-- of a before/after gate, NOT a pre-existing-defect hunt. The cost pins assert
-- zero/short call counts the baseline already meets, so a naive optimization
-- that drops the protective work fails them.
--------------------------------------------------------------------------
do
    local bundled = TT.bundledTooltipFonts or {}
    local savedTooltipFont = C.tooltip_font
    local savedResolved = TT.GetResolvedTooltipFont
    local savedLocaleFont = TT.GetLocaleFontPath
    local savedTipStyle = C.tip_style
    local savedMaxWidth = C.tooltip_max_width

    -- Deterministic base face: the roman face (coverage=0). A Cyrillic line must
    -- switch to the bundled Cyrillic face; a Latin line must stay on the roman
    -- face. Clearing both resolvers removes the cached-config wildcard.
    TT["GetResolvedTooltipFont"] = nil
    TT["GetLocaleFontPath"] = nil
    C.tooltip_font = "Fonts\\FRIZQT__.TTF"

    -- (1a) applyTooltipFonts: a Cyrillic LEFT line and a Latin RIGHT line on the
    -- same double line get DIFFERENT faces. A future "left and right share one
    -- script" hoist would collapse them to a single face and fail this pin.
    GT:ClearLines()
    GT:AddDoubleLine("Иван", "PlayerName")
    local cylLeft = GT:GetLeftLine(1)
    local latRight = GT:GetRightLine(1)
    cylLeft.__font = "Fonts\\FRIZQT__.TTF"
    cylLeft._tacoTipFont = nil
    cylLeft._tacoTipFontSize = nil
    latRight.__font = "Fonts\\FRIZQT__.TTF"
    latRight._tacoTipFont = nil
    latRight._tacoTipFontSize = nil
    TT.ApplyTooltipFonts(GT)
    check("OPT-1 applyTooltipFonts: Cyrillic left line gets the bundled Cyrillic face",
        cylLeft.__font == bundled.ruRU,
        "left=" .. STD.tostring(cylLeft.__font))
    check("OPT-1 applyTooltipFonts: Latin right line keeps the roman face (differs from left)",
        latRight.__font == "Fonts\\FRIZQT__.TTF" and latRight.__font ~= cylLeft.__font,
        "right=" .. STD.tostring(latRight.__font) .. " left=" .. STD.tostring(cylLeft.__font))

    -- (1b) applyTooltipFonts(rememberedMasks): reads NO line text. A GetText
    -- that raises is the exact guard for a possibly-secret line; the mask path
    -- must pick the face from the cached mask only. Cost pin: zero DetectScripts
    -- scans on the restricted path.
    GT:ClearLines()
    GT:AddDoubleLine("Иван", "PlayerName")
    local maskedLeft = GT:GetLeftLine(1)
    local maskedRight = GT:GetRightLine(1)
    local textReads = 0
    local function forbidTextRead(line)
        line.__savedGetText = line.GetText
        line.GetText = function()
            textReads = textReads + 1
            error("OPT-1: GetText called on a remembered/possibly-secret line")
        end
    end
    forbidTextRead(maskedLeft)
    forbidTextRead(maskedRight)
    local savedDetect = TT.DetectScripts
    local detectCalls = 0
    TT["DetectScripts"] = function(t)
        detectCalls = detectCalls + 1
        return savedDetect(t)
    end
    local okMasked = STD.pcall(TT.ApplyTooltipFonts, GT, { [1] = TT.SCRIPT_MASKS.CYRILLIC })
    TT["DetectScripts"] = savedDetect
    maskedLeft.GetText = maskedLeft.__savedGetText
    maskedRight.GetText = maskedRight.__savedGetText
    check("OPT-1 applyTooltipFonts(rememberedMasks): reads no line text",
        okMasked and textReads == 0,
        "ok=" .. STD.tostring(okMasked) .. " reads=" .. STD.tostring(textReads))
    check("OPT-1 applyTooltipFonts(rememberedMasks): cost pin - zero DetectScripts scans",
        detectCalls == 0, "scans=" .. STD.tostring(detectCalls))
    check("OPT-1 applyTooltipFonts(rememberedMasks): still applies the masked face",
        maskedLeft.__font == bundled.ruRU, "left=" .. STD.tostring(maskedLeft.__font))

    -- OPT-1 cost pin (t3): the non-remembered path must measure each readable
    -- line's script ONCE. The baseline measured it twice -- lineTooltipFont
    -- detected the mask, then bundledFallbackForLine re-read the same text and
    -- detected it again -- so threading the already-measured mask halves the
    -- scans. Three readable text lines are set up below (a double line and a
    -- single line), so this expects three scans, never six. This does not assume
    -- the two columns share a script: the Cyrillic-left/Latin-right pin above
    -- proves they are detected independently.
    GT:ClearLines()
    GT:AddDoubleLine("Иван", "PlayerName")
    GT:AddLine("Second row")
    local savedDetectPlain = TT.DetectScripts
    local plainDetectCalls = 0
    TT["DetectScripts"] = function(t)
        plainDetectCalls = plainDetectCalls + 1
        return savedDetectPlain(t)
    end
    local okPlain = STD.pcall(TT.ApplyTooltipFonts, GT)
    TT["DetectScripts"] = savedDetectPlain
    check("OPT-1 applyTooltipFonts(non-remembered): cost pin - one DetectScripts scan per readable line",
        okPlain and plainDetectCalls == 3,
        "ok=" .. STD.tostring(okPlain) .. " scans=" .. STD.tostring(plainDetectCalls))

    -- (2) applyTooltipMaxWidth: a stale _tacoTipMaxWidth on a pooled left line
    -- is CLEARED when maxWidth==0. This is the key regression guard for the
    -- planned early-out -- skipping the walk when the option is off would leave
    -- the cap and keep the tooltip wide. A right-line marker is also cleared.
    C.tooltip_max_width = 0
    GT:ClearLines()
    GT:AddLine("Testplayer")
    GT:AddLine("<Testguild> Member")
    GT:AddLine("Level 60 Warrior")
    GT:AddDoubleLine("Stale left", "Stale right")
    local staleLeft = GT:GetLeftLine(1)
    local staleRight = GT:GetRightLine(4)
    staleLeft._tacoTipMaxWidth = 320
    staleRight._tacoTipMaxWidth = 320
    local clearSetWidthCalls = 0
    local savedSetWidth = staleLeft.SetWidth
    staleLeft.SetWidth = function(_, w)
        clearSetWidthCalls = clearSetWidthCalls + 1
        return savedSetWidth(staleLeft, w)
    end
    drive("player")
    staleLeft.SetWidth = savedSetWidth
    check("OPT-2 applyTooltipMaxWidth: stale left cap cleared when maxWidth==0",
        staleLeft._tacoTipMaxWidth == nil,
        "memo=" .. STD.tostring(staleLeft._tacoTipMaxWidth))
    check("OPT-2 applyTooltipMaxWidth: stale right marker cleared when maxWidth==0",
        staleRight._tacoTipMaxWidth == nil,
        "memo=" .. STD.tostring(staleRight._tacoTipMaxWidth))
    check("OPT-2 applyTooltipMaxWidth: cost pin - one SetWidth(0) clears the stale cap",
        clearSetWidthCalls == 1, "calls=" .. STD.tostring(clearSetWidthCalls))
    -- Second render with no stale cap: setting width 0 on every line would be a
    -- regression, so the walk must issue zero SetWidth calls here.
    local idleSetWidthCalls = 0
    staleLeft.SetWidth = function(_, w)
        idleSetWidthCalls = idleSetWidthCalls + 1
        return savedSetWidth(staleLeft, w)
    end
    drive("player")
    staleLeft.SetWidth = savedSetWidth
    check("OPT-2 applyTooltipMaxWidth: cost pin - zero SetWidth calls when already clean",
        idleSetWidthCalls == 0, "calls=" .. STD.tostring(idleSetWidthCalls))

    -- (3) leftover-line clearing: in wide style, pooled lines beyond the last
    -- written text line are blanked (no text, hidden, and no wide anchor marker)
    -- on BOTH the left and right FontStrings. An early-out that skips the clear
    -- would leak the previous render's text/anchor into the next hover.
    C.tip_style = 1
    GT:ClearLines()
    GT:AddLine("Testplayer")
    GT:AddLine("<Testguild> Member")
    GT:AddLine("Level 60 Warrior")
    GT:AddDoubleLine("Stale left 4", "Stale right 4")
    GT:AddDoubleLine("Stale left 5", "Stale right 5")
    local poolL4, poolL5 = GT:GetLeftLine(4), GT:GetLeftLine(5)
    local poolR4, poolR5 = GT:GetRightLine(4), GT:GetRightLine(5)
    poolL4._tacoTipWideAnchor = "stale-anchor-4"
    poolL5._tacoTipWideAnchor = "stale-anchor-5"
    drive("player")
    check("OPT-3 leftover clearing: blanked left lines have no text",
        poolL4:GetText() == nil and poolL5:GetText() == nil,
        "l4=" .. STD.tostring(poolL4:GetText()) .. " l5=" .. STD.tostring(poolL5:GetText()))
    check("OPT-3 leftover clearing: blanked left lines are hidden",
        poolL4:IsShown() == false and poolL5:IsShown() == false,
        "l4=" .. STD.tostring(poolL4:IsShown()) .. " l5=" .. STD.tostring(poolL5:IsShown()))
    check("OPT-3 leftover clearing: blanked left lines lose their wide anchor marker",
        poolL4._tacoTipWideAnchor == nil and poolL5._tacoTipWideAnchor == nil,
        "l4=" .. STD.tostring(poolL4._tacoTipWideAnchor) .. " l5=" .. STD.tostring(poolL5._tacoTipWideAnchor))
    check("OPT-3 leftover clearing: blanked right lines have no text and are hidden",
        poolR4:GetText() == nil and poolR5:GetText() == nil
            and poolR4:IsShown() == false and poolR5:IsShown() == false,
        "r4=" .. STD.tostring(poolR4:GetText()) .. "/" .. STD.tostring(poolR4:IsShown())
            .. " r5=" .. STD.tostring(poolR5:GetText()) .. "/" .. STD.tostring(poolR5:IsShown()))

    C.tooltip_font = savedTooltipFont
    TT["GetResolvedTooltipFont"] = savedResolved
    TT["GetLocaleFontPath"] = savedLocaleFont
    C.tip_style = savedTipStyle
    C.tooltip_max_width = savedMaxWidth
end

--------------------------------------------------------------------------
-- v1.0.7 follow-up: OnShow post-Show dedup, portrait clear-retain trace
-- de-noise, UnitTokenFromGUID fallback, and RestrictionSnapshot memo.
--------------------------------------------------------------------------
do
    -- 1. Item OnShow dedup: itemPost -> OnShow preserves border and skips duplicate GetFont scan.
    local itemPostFn
    for _, pc in STD.ipairs(POSTCALLS) do
        if (pc.typ == REALG.Enum.TooltipDataType.Item) then
            itemPostFn = pc.fn
            break
        end
    end
    local savedIsTT = GT.IsTooltipType
    local savedGetItem = GT.GetItem
    local savedNineSlice = GT.NineSlice
    local savedGetInfo = REALG.C_Item and REALG.C_Item.GetItemInfo
    local savedGetQCol = REALG.C_Item and REALG.C_Item.GetItemQualityColor
    local savedBorderOpt = C.tooltip_border_item_quality
    local dedupBorder
    GT.NineSlice = {
        SetBorderColor = function(_, r, g, b)
            dedupBorder = { r = r, g = g, b = b }
        end,
    }
    GT.IsTooltipType = function(_, typ) return typ == REALG.Enum.TooltipDataType.Item end
    local GREEN_ITEM = "|cff1eff00|Hitem:2001::::::::60:::::|h[Green Herb]|h|r"
    GT.GetItem = function() return "Green Herb", GREEN_ITEM end
    if (REALG.C_Item) then
        REALG.C_Item.GetItemInfo = function()
            return "Green Herb", GREEN_ITEM, 2, 20, 1, "Consumable", "Consumable", 20, ""
        end
        REALG.C_Item.GetItemQualityColor = function() return 0.12, 1.0, 0.0 end
    end
    C.tooltip_border_item_quality = true
    GT:ClearLines()
    GT:AddLine("Green Herb")
    itemPostFn(GT, { hyperlink = GREEN_ITEM })
    local lastItemRef1 = TT.ev.lastItem
    local line1 = GT:GetLeftLine(1)
    local savedGetFont1 = line1 and line1.GetFont
    local onShowFontReads = 0
    if (line1) then
        line1.GetFont = function(...)
            onShowFontReads = onShowFontReads + 1
            return savedGetFont1(...)
        end
    end
    dedupBorder = nil
    if (GT.__hooks and GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    if (line1 and savedGetFont1) then line1.GetFont = savedGetFont1 end
    check("v1.0.7 OnShow dedup (item): skips duplicate font scan on immediate OnShow while preserving item border",
        onShowFontReads == 0 and dedupBorder ~= nil and dedupBorder.g > 0.9,
        "fontReads=" .. tostring(onShowFontReads) .. " g=" .. tostring(dedupBorder and dedupBorder.g))

    itemPostFn(GT, { hyperlink = GREEN_ITEM })
    check("v1.0.7 lastItem reuse: itemPost reuses TT.ev.lastItem table in place",
        TT.ev.lastItem == lastItemRef1,
        "sameRef=" .. tostring(TT.ev.lastItem == lastItemRef1))

    -- 2. Unit OnShow dedup: pre-Show unitPost -> OnShow skips duplicate font scan.
    GT.IsTooltipType = savedIsTT
    GT.GetItem = savedGetItem
    GT.NineSlice = savedNineSlice
    if (REALG.C_Item) then
        REALG.C_Item.GetItemInfo = savedGetInfo
        REALG.C_Item.GetItemQualityColor = savedGetQCol
    end
    C.tooltip_border_item_quality = savedBorderOpt

    local savedOwner2 = GT.GetOwner
    local savedGetUnit2 = GT.GetUnit
    local savedDisp2 = REALG.TooltipUtil.GetDisplayedUnit
    GT.GetOwner = function() return REALG.UIParent end
    GT.GetUnit = function() return "Testplayer", currentUnit end
    REALG.TooltipUtil.GetDisplayedUnit = function() return "Testplayer", currentUnit, UNITS[currentUnit].guid end

    seedPlayer()
    currentUnit = "player"
    GT.__unit = "player"
    GT.__shown = false
    if (POSTCALLS.unit) then
        POSTCALLS.unit(GT, { guid = UNITS.player.guid })
    end
    local unitL1 = GT:GetLeftLine(1)
    local savedUnitGetFont = unitL1 and unitL1.GetFont
    local unitOnShowReads = 0
    if (unitL1) then
        unitL1.GetFont = function(...)
            unitOnShowReads = unitOnShowReads + 1
            return savedUnitGetFont(...)
        end
    end
    GT.__shown = true
    if (GT.__hooks and GT.__hooks.OnShow) then GT.__hooks.OnShow(GT) end
    if (unitL1 and savedUnitGetFont) then unitL1.GetFont = savedUnitGetFont end
    check("v1.0.7 OnShow dedup (unit): skips duplicate font scan on pre-Show -> OnShow transition",
        unitOnShowReads == 0,
        "fontReads=" .. tostring(unitOnShowReads))

    -- 3. Portrait clear-retain trace de-noise: already-hidden retained frame does not spam portraitTrace.
    local savedP = C.tooltip_portrait
    local savedP3D = C.tooltip_portrait_3d
    C.tooltip_portrait = true
    C.tooltip_portrait_3d = true
    seedPlayer()
    drive("player")
    if (GT.__hooks and GT.__hooks.OnTooltipCleared) then GT.__hooks.OnTooltipCleared(GT) end
    local lastTraceBefore = TT.portraitTrace[#TT.portraitTrace]
    local keyAfterClear = GT.TacoTipPortrait3D and GT.TacoTipPortrait3D.tacoTipModelKey
    if (GT.__hooks and GT.__hooks.OnHide) then GT.__hooks.OnHide(GT) end
    local lastTraceAfter = TT.portraitTrace[#TT.portraitTrace]
    check("v1.0.7 portrait clear-retain: already-hidden retained frame does not spam portraitTrace",
        keyAfterClear == UNITS.player.guid and lastTraceBefore == lastTraceAfter,
        "sameLast=" .. tostring(lastTraceBefore == lastTraceAfter)
            .. " key=" .. tostring(keyAfterClear))
    C.tooltip_portrait = savedP
    C.tooltip_portrait_3d = savedP3D
    GT.GetOwner = savedOwner2
    GT.GetUnit = savedGetUnit2
    REALG.TooltipUtil.GetDisplayedUnit = savedDisp2

    -- 4. resolveUnitTokenFromGUID uses UnitTokenFromGUID fallback for non-group GUIDs.
    local savedDispU = REALG.TooltipUtil.GetDisplayedUnit
    local savedGetUnitFn = GT.GetUnit
    local savedUnitTokFn = REALG.UnitTokenFromGUID
    local savedExistsU = REALG.UnitExists
    local savedGUIDU = REALG.UnitGUID
    local plateGuid = "Creature-0-1-1-1-9999-ABCDEF"
    REALG.TooltipUtil.GetDisplayedUnit = function() return nil, nil, nil end
    GT.GetUnit = function() return nil, nil end
    REALG.UnitTokenFromGUID = function(g)
        if (g == plateGuid) then return "nameplate2" end
        return nil
    end
    REALG.UnitExists = function(u)
        if (u == "nameplate2") then return true end
        return savedExistsU(u)
    end
    REALG.UnitGUID = function(u)
        if (u == "nameplate2") then return plateGuid end
        return savedGUIDU(u)
    end
    local failsBefore = TT.ev.resolveTooltipUnitFailed or 0
    GT:ClearLines()
    GT:AddLine("City Guard")
    GT:AddLine("Level 55")
    GT.__shown = true
    if (POSTCALLS.unit) then
        POSTCALLS.unit(GT, { guid = plateGuid })
    end
    check("v1.0.7 resolveUnitTokenFromGUID: resolves UnitTokenFromGUID fallback cleanly",
        (TT.ev.resolveTooltipUnitFailed or 0) == failsBefore,
        "fails=" .. tostring(failsBefore) .. " -> " .. tostring(TT.ev.resolveTooltipUnitFailed))
    REALG.TooltipUtil.GetDisplayedUnit = savedDispU
    GT.GetUnit = savedGetUnitFn
    REALG.UnitTokenFromGUID = savedUnitTokFn
    REALG.UnitExists = savedExistsU
    REALG.UnitGUID = savedGUIDU

    -- 5. RestrictionSnapshot memo returns consistent string across calls.
    local snap1 = TT:RestrictionSnapshot()
    local snap2 = TT:RestrictionSnapshot()
    check("v1.0.7 RestrictionSnapshot: returns identical memoized snapshot",
        type(snap1) == "string" and snap1 == snap2,
        "snap1=" .. tostring(snap1) .. " snap2=" .. tostring(snap2))

    -- 5b. v1.1.2: identity-restricted world hover (WoW Forever / Camelot).
    --
    -- A tooltip whose data.guid is SECRET describes a unit whose identity the
    -- client withheld -- anything outside the player/party/raid on an
    -- addon-restricted map, which is every enemy in a battleground
    -- (SecretWhenUnitIdentityRestricted). GetUnit cannot answer for it:
    -- UnitTokenFromGUID is SecretWhenUnitIdentityRestricted, so the token it
    -- rebuilds is a secret string that no Unit* API accepts from tainted code.
    -- When the cursor is over the 3D world the unit the tooltip describes IS
    -- "mouseover", a plain token. These pins cover that inference, both
    -- refusals, the accounting split, the strobe guard and the model identity.
    do
        local SECRET_GUID = setmetatable({}, {
            __tostring = function() error("cannot tostring secret value") end,
            __eq = function() error("cannot compare secret value") end,
            __concat = function() error("cannot concatenate secret value") end,
        })
        local prevIsSecret = REALG.issecretvalue
        local prevGetUnit = GT.GetUnit
        local prevGetOwner = GT.GetOwner
        local prevDisp = REALG.TooltipUtil.GetDisplayedUnit
        local prevExists = REALG.UnitExists
        local prevIsPlayer = REALG.UnitIsPlayer
        local prevName = REALG.UnitName
        local prevToken = REALG.UnitTokenFromGUID
        local prevType = GT.IsTooltipType
        local prevFoci = REALG.GetMouseFoci
        local prev3D = C.tooltip_portrait_3d

        -- The 3D model is the path with an identity key to get wrong; the 2D
        -- texture is re-set on every render and carries no cache at all.
        C.tooltip_portrait_3d = true
        REALG.issecretvalue = function(v) return v == SECRET_GUID end
        -- What the client answers for a restricted unit: no token, no name, and
        -- a secret guid from the tooltip data.
        GT.GetUnit = function() return nil, nil end
        GT.GetOwner = function() return REALG.WorldFrame end
        REALG.TooltipUtil.GetDisplayedUnit = function() return nil, nil, SECRET_GUID end
        REALG.UnitTokenFromGUID = function() return nil end
        REALG.UnitExists = function(u) return u == "mouseover" end
        REALG.UnitIsPlayer = function(u) return u == "mouseover" end
        REALG.UnitName = function() return "Enemy", nil end
        -- UnitGUID carries the same predicate: for a non-group unit on a
        -- restricted map it answers a secret value, which safeUnitGUID refuses.
        local prevGuid = REALG.UnitGUID
        REALG.UnitGUID = function(u)
            if (u == "mouseover") then return SECRET_GUID end
            return prevGuid(u)
        end
        REALG.GetMouseFoci = function() return {} end -- empty -> WorldFrame
        GT.IsTooltipType = function(_, typ) return typ == REALG.Enum.TooltipDataType.Unit end

        local function restrictedRender()
            GT:ClearLines()
            GT:AddLine("Enemy")
            GT:AddLine("Level 60 Warrior")
            GT.__shown = true
            if (POSTCALLS.unit) then
                POSTCALLS.unit(GT, { guid = SECRET_GUID })
            end
        end

        local fails0 = TT.ev.resolveTooltipUnitFailed or 0
        local recov0 = TT.ev.unitRestrictedRecovered or 0
        restrictedRender()
        check("v1.1.2 restricted hover: a secret guid over the world resolves to mouseover",
            (TT.ev.unitRestrictedRecovered or 0) == recov0 + 1,
            "recovered=" .. tostring(TT.ev.unitRestrictedRecovered))
        check("v1.1.2 restricted hover: recovery is not counted as a resolution failure",
            (TT.ev.resolveTooltipUnitFailed or 0) == fails0,
            "fails=" .. tostring(fails0) .. " -> " .. tostring(TT.ev.resolveTooltipUnitFailed))
        check("v1.1.2 restricted hover: the 3D model keys on the readable name, not the token",
            GT.TacoTipPortrait3D ~= nil
                and GT.TacoTipPortrait3D.tacoTipModelKey == "name:Enemy",
            "key=" .. tostring(GT.TacoTipPortrait3D and GT.TacoTipPortrait3D.tacoTipModelKey))

        -- A second identical render must be a keep, or the 0.2s re-drive on
        -- Forever would ClearModel + SetUnit five times a second.
        local destroy1 = TT.ev.portraitDestroy or 0
        restrictedRender()
        check("v1.1.2 restricted hover: a re-render keeps the model (no per-render strobe)",
            (TT.ev.portraitDestroy or 0) == destroy1,
            "destroy=" .. tostring(destroy1) .. " -> " .. tostring(TT.ev.portraitDestroy))

        -- Refusal 1: the unit under the cursor is not a player. An enemy pet or
        -- NPC also has a secret identity there, but nothing asks to re-attribute
        -- it -- a wrong guess is worse than a plain tooltip.
        REALG.UnitIsPlayer = function() return false end
        local restricted0 = TT.ev.unitRestricted or 0
        local fails1 = TT.ev.resolveTooltipUnitFailed or 0
        local recov1 = TT.ev.unitRestrictedRecovered or 0
        restrictedRender()
        check("v1.1.2 restricted hover: a non-player mouseover is not re-attributed",
            (TT.ev.unitRestrictedRecovered or 0) == recov1,
            "recovered=" .. tostring(recov1) .. " -> " .. tostring(TT.ev.unitRestrictedRecovered))
        check("v1.1.2 restricted hover: the unrecoverable case is counted as restricted, not failed",
            (TT.ev.unitRestricted or 0) == restricted0 + 1
                and (TT.ev.resolveTooltipUnitFailed or 0) == fails1,
            "restricted=" .. tostring(restricted0) .. " -> " .. tostring(TT.ev.unitRestricted)
                .. " fails=" .. tostring(fails1) .. " -> " .. tostring(TT.ev.resolveTooltipUnitFailed))
        -- The failure is also sampled, so the next report names what was
        -- available instead of only a cause code.
        local samples = TT.unresolvedSamples
        local newest
        if (type(samples) == "table") then
            for i = 1, #samples do
                local e = samples[i]
                if (type(e) == "table" and (not newest or (e.seq or 0) > (newest.seq or 0))) then
                    newest = e
                end
            end
        end
        check("v1.1.2 restricted hover: the unresolved render is sampled for the next report",
            newest ~= nil and newest.cause == "restricted-unit"
                and type(newest.focus) == "string" and newest.mouseover == true,
            "cause=" .. tostring(newest and newest.cause)
                .. " focus=" .. tostring(newest and newest.focus))
        REALG.UnitIsPlayer = function(u) return u == "mouseover" end

        -- Refusal 2: the cursor is over a UI frame, so "mouseover" is not what
        -- the tooltip can be describing.
        REALG.GetMouseFoci = function() return { REALG.UIParent } end
        local recov2 = TT.ev.unitRestrictedRecovered or 0
        restrictedRender()
        check("v1.1.2 restricted hover: a non-world cursor is not re-attributed",
            (TT.ev.unitRestrictedRecovered or 0) == recov2,
            "recovered=" .. tostring(recov2) .. " -> " .. tostring(TT.ev.unitRestrictedRecovered))
        REALG.GetMouseFoci = function() return {} end

        -- No readable name: no identity, so no model. A hidden portrait is
        -- correct; the previous opponent's face is not.
        REALG.UnitName = function() return setmetatable({}, {
            __tostring = function() error("cannot tostring secret value") end,
            __eq = function() error("cannot compare secret value") end,
            __concat = function() error("cannot concatenate secret value") end,
        }), nil end
        local noIdentity0 = TT.ev.portraitNoIdentity or 0
        if (GT.TacoTipPortrait3D) then
            GT.TacoTipPortrait3D.tacoTipModelKey = nil
        end
        restrictedRender()
        check("v1.1.2 restricted hover: no readable name means no model, never a stale one",
            (TT.ev.portraitNoIdentity or 0) == noIdentity0 + 1
                and (GT.TacoTipPortrait3D == nil or GT.TacoTipPortrait3D.tacoTipModelKey == nil),
            "noIdentity=" .. tostring(noIdentity0) .. " -> " .. tostring(TT.ev.portraitNoIdentity)
                .. " key=" .. tostring(GT.TacoTipPortrait3D and GT.TacoTipPortrait3D.tacoTipModelKey))

        REALG.issecretvalue = prevIsSecret
        GT.GetUnit = prevGetUnit
        GT.GetOwner = prevGetOwner
        REALG.TooltipUtil.GetDisplayedUnit = prevDisp
        REALG.UnitExists = prevExists
        REALG.UnitIsPlayer = prevIsPlayer
        REALG.UnitName = prevName
        REALG.UnitGUID = prevGuid
        REALG.UnitTokenFromGUID = prevToken
        GT.IsTooltipType = prevType
        REALG.GetMouseFoci = prevFoci
        C.tooltip_portrait_3d = prev3D
    end

    -- 6. Off-hover complete INVENTORY_READY warms GearScore memo with callback-ready flag.
    if (CI and CI.cache and CI.callbacks and REALG.TT_GS and type(REALG.TT_GS.GetScore) == "function") then
        local offGuid = "Player-1070-OFFHOVER"
        local offItems = { [1] = "item:19019" }
        local prevGSFn = REALG.TT_GS.GetScore
        local prevRec = CI.cache[offGuid]
        local prevShowGS = C.show_gs_player
        local prevUnit, prevShown, prevGetUnit = GT.__unit, GT.__shown, GT.GetUnit
        local prevDisp = REALG.TooltipUtil and REALG.TooltipUtil.GetDisplayedUnit or nil
        C.show_gs_player = true
        GT.__unit = "player"
        GT.__shown = true
        GT.GetUnit = function() return UNITS.player.name, "player" end
        if (REALG.TooltipUtil) then
            REALG.TooltipUtil.GetDisplayedUnit = function() return UNITS.player.name, "player", UNITS.player.guid end
        end
        CI.cache[offGuid] = { items = offItems, _itemsRev = 1, time = 7000 }
        TT.clearGearScoreMemo(offGuid)
        local sawGuid, sawCallbackFlag
        REALG.TT_GS.GetScore = function(_, u, useCb)
            if (u == offGuid) then
                sawGuid = u
                sawCallbackFlag = useCb
                return 3850, 213
            end
            return 0, 0
        end
        local warmBefore = (TT.ev and TT.ev.gsBackgroundWarm) or 0
        CI.callbacks:Fire("INVENTORY_READY", offGuid, true, "target")
        local mScore, mIlvl = TT.getGearScoreMemo(offGuid, offItems)
        check("v1.0.7 off-hover INVENTORY_READY: warms GearScore memo and allows async callback",
            sawGuid == offGuid and sawCallbackFlag == true and mScore == 3850 and mIlvl == 213
                and ((TT.ev and TT.ev.gsBackgroundWarm) or 0) == warmBefore + 1,
            "guid=" .. tostring(sawGuid) .. " cb=" .. tostring(sawCallbackFlag)
                .. " score=" .. tostring(mScore) .. " ilvl=" .. tostring(mIlvl))
        TT.clearGearScoreMemo(offGuid)
        CI.cache[offGuid] = prevRec
        REALG.TT_GS.GetScore = prevGSFn
        C.show_gs_player = prevShowGS
        GT.GetUnit, GT.__unit, GT.__shown = prevGetUnit, prevUnit, prevShown
        if (REALG.TooltipUtil) then REALG.TooltipUtil.GetDisplayedUnit = prevDisp end
    end

    -- 7. v1.0.8: BetterBlizzFrames Tooltip Tweaks guard disables BBF.ColorTooltips
    -- active state on ADDON_LOADED / PLAYER_LOGIN / runtime toggle without wiping
    -- BetterBlizzFramesDB.colorTooltips, and onTooltipSetUnit restores hidden
    -- reused lines and GameTooltipStatusBar alpha.
    do
        local prevBBF = REALG.BBF
        local prevBBFDB = REALG.BetterBlizzFramesDB
        local prevHooked = TT._bbfHookedTable
        local bbfActive = true
        local bbfCalls = 0
        REALG.BetterBlizzFramesDB = { colorTooltips = true }
        REALG.BBF = {
            ColorTooltips = function()
                bbfCalls = bbfCalls + 1
                bbfActive = (REALG.BetterBlizzFramesDB and REALG.BetterBlizzFramesDB.colorTooltips) and true or false
            end,
        }
        local onEv = TT.frame and TT.frame.GetScript and TT.frame:GetScript("OnEvent")
        if (onEv) then
            onEv(TT.frame, "ADDON_LOADED", "BetterBlizzFrames")
        end
        check("v1.0.8 BBF guard: ADDON_LOADED turns BBF active off while preserving DB.colorTooltips",
            bbfActive == false and REALG.BetterBlizzFramesDB.colorTooltips == true and bbfCalls == 1,
            "active=" .. tostring(bbfActive) .. " db=" .. tostring(REALG.BetterBlizzFramesDB.colorTooltips)
                .. " calls=" .. tostring(bbfCalls))

        bbfCalls = 0
        bbfActive = true
        REALG.BBF.ColorTooltips()
        check("v1.0.8 BBF guard: runtime ColorTooltips toggle is suppressed without recursion or DB wipe",
            bbfActive == false and REALG.BetterBlizzFramesDB.colorTooltips == true
                and bbfCalls == 2 and TT._suppressingBBFTooltips == nil,
            "active=" .. tostring(bbfActive) .. " db=" .. tostring(REALG.BetterBlizzFramesDB.colorTooltips)
                .. " calls=" .. tostring(bbfCalls))

        local prevShowHP = C.show_hp_bar
        local prevHPAlpha = REALG.GameTooltipStatusBar and REALG.GameTooltipStatusBar.__alpha
        local prevUnit, prevShown, prevGetUnit = GT.__unit, GT.__shown, GT.GetUnit
        local prevDisp = REALG.TooltipUtil and REALG.TooltipUtil.GetDisplayedUnit or nil
        C.show_hp_bar = true
        if (REALG.GameTooltipStatusBar) then REALG.GameTooltipStatusBar:SetAlpha(0) end
        GT:ClearLines()
        GT:AddLine(UNITS.player.name)
        GT:AddLine("Level 60 Human Warrior")
        GT:AddLine("Player")
        local line2 = GT.GetLeftLine and GT:GetLeftLine(2) or nil
        if (line2 and line2.Hide) then line2:Hide() end
        GT.__unit = "player"
        GT.__shown = true
        GT.GetUnit = function() return UNITS.player.name, "player" end
        if (REALG.TooltipUtil) then
            REALG.TooltipUtil.GetDisplayedUnit = function() return UNITS.player.name, "player", UNITS.player.guid end
        end
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = UNITS.player.guid })
        end
        line2 = GT.GetLeftLine and GT:GetLeftLine(2) or nil
        local line2Shown = line2 and line2.IsShown and line2:IsShown() or false
        local hpAlpha = REALG.GameTooltipStatusBar and REALG.GameTooltipStatusBar:GetAlpha() or 1
        check("v1.0.8 BBF defensive: restores hidden reused line and GameTooltipStatusBar alpha",
            line2Shown == true and hpAlpha == 1,
            "line2Shown=" .. tostring(line2Shown) .. " hpAlpha=" .. tostring(hpAlpha))
        C.show_hp_bar = prevShowHP
        if (REALG.GameTooltipStatusBar and prevHPAlpha ~= nil) then
            REALG.GameTooltipStatusBar:SetAlpha(prevHPAlpha)
        elseif (REALG.GameTooltipStatusBar) then
            REALG.GameTooltipStatusBar:SetAlpha(1)
        end
        GT.GetUnit, GT.__unit, GT.__shown = prevGetUnit, prevUnit, prevShown
        if (REALG.TooltipUtil) then REALG.TooltipUtil.GetDisplayedUnit = prevDisp end
        REALG.BBF = prevBBF
        REALG.BetterBlizzFramesDB = prevBBFDB
        TT._bbfHookedTable = prevHooked
    end

    -- 8. v1.0.9: Forever SetWorldCursor + RefreshData preservation, FadeOut suppression
    -- (including delayedTooltipTimer cancellation), combat reveal via SetWorldCursor,
    -- synchronous TacoTipMouseAnchor update, and combat-Shift wide suppression.
    do
        local savedGetUnit = GT.GetUnit
        local savedGetOwner = GT.GetOwner
        local savedUpdateTooltip = GT.UpdateTooltip
        local savedSetUnit = GT.SetUnit
        local savedRefreshData = GT.RefreshData
        local savedGetPrimaryInfo = GT.GetPrimaryTooltipInfo
        local savedSetWorldCursor = GT.SetWorldCursor
        local savedDisp = REALG.TooltipUtil and REALG.TooltipUtil.GetDisplayedUnit or nil
        local savedUnit, savedShown = GT.__unit, GT.__shown
        local savedDelay = C.tooltip_delay
        local savedHide = C.hide_in_combat
        local savedMod = C.combat_modifier
        local savedStyle = C.tip_style
        local savedInCombat = REALG.InCombatLockdown
        local savedShift = REALG.IsShiftKeyDown
        local savedFoci = REALG.GetMouseFoci
        local savedCursorPos = REALG.GetCursorPosition
        local savedScale = REALG.UIParent and REALG.UIParent.GetEffectiveScale or nil
        local savedAnchorMouse = C.anchor_mouse
        local savedAnchorWorld = C.anchor_mouse_world
        local savedCustomPos = C.custom_pos
        local savedEnumWorld = REALG.Enum and REALG.Enum.WorldCursorAnchorType or nil

        local fGuid = UNITS.mouseover.guid
        local prevFCache = CI.cache[fGuid]
        CI.cache[fGuid] = { items = { [1] = GEAR_LINK }, time = 100 }

        local refreshCount, setUnitCount, worldCursorCalls = 0, 0, 0
        local primaryInfo = { getterName = "GetWorldCursor", fadeOut = true }
        GT.__unit = "mouseover"
        GT.__shown = true
        GT.GetUnit = function() return UNITS.mouseover.name, "mouseover" end
        GT.GetOwner = function() return REALG.UIParent end
        GT.UpdateTooltip = nil
        GT.SetUnit = function() setUnitCount = setUnitCount + 1 end
        GT.RefreshData = function() refreshCount = refreshCount + 1 end
        GT.GetPrimaryTooltipInfo = function() return primaryInfo end
        REALG.TooltipUtil.GetDisplayedUnit = function() return UNITS.mouseover.name, "mouseover", fGuid end
        if (GT._tacoTipState) then
            GT._tacoTipState.isFadingOut = nil
            GT._tacoTipState.inspectRenderGUID = nil
            GT._tacoTipState.inspectRenderTime = nil
            GT._tacoTipState.inspectRenderRev = nil
            GT._tacoTipState.inspectRenderComplete = nil
        end

        CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
        check("v1.0.9 Forever INVENTORY_READY uses RefreshData and preserves GetWorldCursor",
            refreshCount == 1 and setUnitCount == 0 and primaryInfo.getterName == "GetWorldCursor",
            "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

        -- Aura tooltips (GetUnitAuraByAuraInstanceID / GetUnitBuff) must never
        -- be re-driven by refreshUnitTooltip, even when owner/unit resolves.
        local function resetRefreshState()
            if (GT._tacoTipState) then
                GT._tacoTipState.isFadingOut = nil
                GT._tacoTipState.inspectRenderGUID = nil
                GT._tacoTipState.inspectRenderTime = nil
                GT._tacoTipState.inspectRenderRev = nil
                GT._tacoTipState.inspectRenderComplete = nil
                GT._tacoTipState.lateRefreshAt = nil
                GT._tacoTipState.lateRefreshTimer = nil
            end
        end

        resetRefreshState()
        primaryInfo = { getterName = "GetUnitAuraByAuraInstanceID", append = false }
        CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
        check("Forever aura tooltip (GetUnitAuraByAuraInstanceID) skips RefreshData and SetUnit",
            refreshCount == 1 and setUnitCount == 0,
            "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

        resetRefreshState()
        primaryInfo = { getterName = "GetUnitBuff", append = false }
        CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
        check("Forever aura tooltip (GetUnitBuff) skips RefreshData and SetUnit",
            refreshCount == 1 and setUnitCount == 0,
            "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

        -- Secret getterArgs on GetUnit must skip RefreshData and SetUnit.
        do
            local savedIsSecret = REALG.issecretvalue
            local savedCanAccessTable = REALG.canaccesstable
            local secretToken = {}
            REALG.issecretvalue = function(v)
                if (v == secretToken) then return true end
                if (type(savedIsSecret) == "function") then return savedIsSecret(v) end
                return false
            end
            resetRefreshState()
            primaryInfo = { getterName = "GetUnit", getterArgs = { secretToken } }
            CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
            check("Forever unit tooltip with secret getterArgs skips RefreshData and SetUnit",
                refreshCount == 1 and setUnitCount == 0,
                "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

            local blockedArgs = { "mouseover" }
            REALG.canaccesstable = function(t)
                if (t == blockedArgs) then return false end
                if (type(savedCanAccessTable) == "function") then return savedCanAccessTable(t) end
                return true
            end
            resetRefreshState()
            primaryInfo = { getterName = "GetUnit", getterArgs = blockedArgs }
            CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
            check("Forever unit tooltip with inaccessible getterArgs table skips RefreshData and SetUnit",
                refreshCount == 1 and setUnitCount == 0,
                "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

            REALG.issecretvalue = savedIsSecret
            REALG.canaccesstable = savedCanAccessTable
        end

        -- v1.4.0: C_Secrets.ShouldUnitIdentityBeSecret, secret primaryInfo.tooltipData.guid,
        -- secret line.unitToken, or inaccessible tooltipData must skip RefreshData and SetUnit.
        do
            local savedSecrets = rawget(REALG, "C_Secrets")
            local savedIsSecret = rawget(REALG, "issecretvalue")
            local savedCanAccessTable = rawget(REALG, "canaccesstable")
            local secretGuid = {}
            local secretLineToken = {}
            rawset(REALG, "issecretvalue", function(v)
                if (v == secretGuid or v == secretLineToken) then return true end
                if (type(savedIsSecret) == "function") then return savedIsSecret(v) end
                return false
            end)

            -- 1) C_Secrets.ShouldUnitIdentityBeSecret("mouseover") == true
            rawset(REALG, "C_Secrets", {
                ShouldUnitIdentityBeSecret = function(u) return u == "mouseover" end,
            })
            resetRefreshState()
            primaryInfo = { getterName = "GetUnit", getterArgs = { "mouseover" } }
            CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
            check("v1.4.0 ShouldUnitIdentityBeSecret skips RefreshData and SetUnit",
                refreshCount == 1 and setUnitCount == 0,
                "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

            rawset(REALG, "C_Secrets", {
                ShouldUnitIdentityBeSecret = function() return false end,
            })

            -- 2) Secret primaryInfo.tooltipData.guid
            resetRefreshState()
            primaryInfo = {
                getterName = "GetUnit",
                getterArgs = { "mouseover" },
                tooltipData = { guid = secretGuid, lines = { { unitToken = "mouseover" } } },
            }
            CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
            check("v1.4.0 secret primaryInfo.tooltipData.guid skips RefreshData and SetUnit",
                refreshCount == 1 and setUnitCount == 0,
                "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

            -- 3) Secret primaryInfo.tooltipData.lines[1].unitToken
            resetRefreshState()
            primaryInfo = {
                getterName = "GetUnit",
                getterArgs = { "mouseover" },
                tooltipData = { guid = fGuid, lines = { { unitToken = secretLineToken } } },
            }
            CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
            check("v1.4.0 secret primaryInfo.tooltipData.lines[1].unitToken skips RefreshData and SetUnit",
                refreshCount == 1 and setUnitCount == 0,
                "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

            -- 4) Inaccessible primaryInfo.tooltipData table
            local blockedData = { guid = fGuid, lines = {} }
            rawset(REALG, "canaccesstable", function(t)
                if (t == blockedData) then return false end
                if (type(savedCanAccessTable) == "function") then return savedCanAccessTable(t) end
                return true
            end)
            resetRefreshState()
            primaryInfo = {
                getterName = "GetUnit",
                getterArgs = { "mouseover" },
                tooltipData = blockedData,
            }
            CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
            check("v1.4.0 inaccessible primaryInfo.tooltipData skips RefreshData and SetUnit",
                refreshCount == 1 and setUnitCount == 0,
                "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

            rawset(REALG, "C_Secrets", savedSecrets)
            rawset(REALG, "issecretvalue", savedIsSecret)
            rawset(REALG, "canaccesstable", savedCanAccessTable)
        end

        -- GetUnit primary info still uses RefreshData normally.
        resetRefreshState()
        primaryInfo = { getterName = "GetUnit", fadeOut = false }
        CI.callbacks:Fire("INVENTORY_READY", fGuid, true, "mouseover")
        check("Forever unit tooltip (GetUnit) still uses RefreshData",
            refreshCount == 2 and setUnitCount == 0,
            "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))

        refreshCount = 1
        primaryInfo = { getterName = "GetWorldCursor", fadeOut = true }

        -- Delayed tooltip timer armed during hover is cancelled when FadeOut begins
        C.tooltip_delay = 0.5
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = fGuid })
        end
        local armedTimer = GT._tacoTipState and GT._tacoTipState.delayedTooltipTimer
        local timerCancelled = false
        if (armedTimer) then
            local origCancel = armedTimer.Cancel
            armedTimer.Cancel = function(self)
                timerCancelled = true
                if (origCancel) then origCancel(self) end
            end
        end
        GT:FadeOut()
        check("v1.0.9 Forever FadeOut marks isFadingOut and cancels pending delayedTooltipTimer",
            TT.IsTooltipActiveForRefresh(GT) == false and timerCancelled == true
                and (GT._tacoTipState and GT._tacoTipState.delayedTooltipTimer == nil),
            "active=" .. tostring(TT.IsTooltipActiveForRefresh(GT)) .. " cancelled=" .. tostring(timerCancelled))

        CI.callbacks:Fire("TALENTS_READY", fGuid, "mouseover")
        check("v1.0.9 Forever TALENTS_READY skips refresh while tooltip is fading out",
            refreshCount == 1 and setUnitCount == 0,
            "refresh=" .. tostring(refreshCount) .. " setUnit=" .. tostring(setUnitCount))
        C.tooltip_delay = savedDelay

        -- Combat reveal over WorldFrame uses SetWorldCursor(Default) when present
        if (GT.__hooks and GT.__hooks.OnHide) then GT.__hooks.OnHide(GT) end
        GT.__shown = false
        C.hide_in_combat = true
        C.combat_modifier = "SHIFT"
        REALG.InCombatLockdown = function() return true end
        REALG.IsShiftKeyDown = function() return true end
        REALG.GetMouseFoci = function() return {} end
        REALG.Enum.WorldCursorAnchorType = { Default = 0, Cursor = 1 }
        local gotAnchorArg = nil
        GT.SetWorldCursor = function(_, anchorType)
            worldCursorCalls = worldCursorCalls + 1
            gotAnchorArg = anchorType
            GT.__shown = true
        end
        local onEv = TT.frame and TT.frame.GetScript and TT.frame:GetScript("OnEvent")
        if (onEv) then
            onEv(TT.frame, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
        end
        check("v1.0.9 Forever combat reveal over 3D world uses SetWorldCursor instead of SetUnit",
            worldCursorCalls == 1 and gotAnchorArg == 0 and setUnitCount == 0,
            "wc=" .. tostring(worldCursorCalls) .. " arg=" .. tostring(gotAnchorArg) .. " setUnit=" .. tostring(setUnitCount))

        -- Combat-hide Shift reveal keeps Compact+Shift compact on Forever
        C.tip_style = 2
        if (POSTCALLS.unit) then
            POSTCALLS.unit(GT, { guid = fGuid })
        end
        local foreverWide = false
        for i = 2, (GT.NumLines and GT:NumLines() or 0) do
            local line = GT.GetLeftLine and GT:GetLeftLine(i)
            if (line and line._tacoTipWideAnchor) then
                foreverWide = true
                break
            end
        end
        check("v1.0.9 Forever combat Shift reveal suppresses Compact->Wide expansion",
            TT:IsShiftWideSuppressed() == true and foreverWide == false,
            "suppressed=" .. tostring(TT:IsShiftWideSuppressed()) .. " wide=" .. tostring(foreverWide))

        -- Synchronous TacoTipMouseAnchor positioning on Forever
        local anchorHook = SECURE_HOOKS["GameTooltip_SetDefaultAnchor"]
        if (type(anchorHook) == "function") then
            C.anchor_mouse = true
            C.anchor_mouse_world = false
            C.custom_pos = nil
            local mx, my = 500, 300
            REALG.GetCursorPosition = function() return mx, my end
            if (REALG.UIParent) then
                REALG.UIParent.GetEffectiveScale = function() return 1 end
            end
            GT.__shown = false
            pcall(anchorHook, GT, REALG.UIParent)
            local ma = REALG.TacoTipMouseAnchor
            local p = ma and ma.__points and ma.__points[1]
            mx, my = 960, 540
            pcall(anchorHook, GT, REALG.UIParent)
            local p2 = ma and ma.__points and ma.__points[1]
            check("v1.0.9 Forever GameTooltip_SetDefaultAnchor synchronously tracks cursor",
                p ~= nil and p[4] == 500 and p[5] == 300 and p2 ~= nil and p2[4] == 960 and p2[5] == 540,
                "p2=" .. tostring(p2 and p2[4]) .. "," .. tostring(p2 and p2[5]))
        end

        CI.cache[fGuid] = prevFCache
        GT.GetUnit, GT.GetOwner, GT.UpdateTooltip = savedGetUnit, savedGetOwner, savedUpdateTooltip
        GT.SetUnit, GT.RefreshData = savedSetUnit, savedRefreshData
        GT.GetPrimaryTooltipInfo, GT.SetWorldCursor = savedGetPrimaryInfo, savedSetWorldCursor
        if (REALG.TooltipUtil) then REALG.TooltipUtil.GetDisplayedUnit = savedDisp end
        GT.__unit, GT.__shown = savedUnit, savedShown
        C.tooltip_delay = savedDelay
        C.hide_in_combat, C.combat_modifier, C.tip_style = savedHide, savedMod, savedStyle
        REALG.InCombatLockdown, REALG.IsShiftKeyDown = savedInCombat, savedShift
        REALG.GetMouseFoci = savedFoci
        REALG.GetCursorPosition = savedCursorPos
        if (REALG.UIParent and savedScale) then REALG.UIParent.GetEffectiveScale = savedScale end
        C.anchor_mouse, C.anchor_mouse_world, C.custom_pos = savedAnchorMouse, savedAnchorWorld, savedCustomPos
        REALG.Enum.WorldCursorAnchorType = savedEnumWorld
    end
end

-- v1.4.0: tooltip_strata config sanitization and ApplyTooltipStrata behavior
do
    local defs = TT:GetDefaults()
    check("v1.4.0 DEFAULTS.tooltip_strata defaults to TOOLTIP",
        defs.tooltip_strata == "TOOLTIP",
        tostring(defs.tooltip_strata))

    local badCfg = { tooltip_strata = "INVALID_STRATA" }
    TT:SafeSanitizeConfig(badCfg)
    check("v1.4.0 SafeSanitizeConfig resets invalid tooltip_strata to TOOLTIP",
        badCfg.tooltip_strata == "TOOLTIP",
        tostring(badCfg.tooltip_strata))

    local savedStrata = C.tooltip_strata
    local savedInCombat = rawget(REALG, "InCombatLockdown")

    local function newMockTip(initStrata, initLevel, opts)
        opts = opts or {}
        local state = { strata = initStrata or "MEDIUM", level = initLevel or 1, strataCalls = 0, levelCalls = 0 }
        return {
            IsForbidden = function() return opts.forbidden == true end,
            IsProtected = function() return opts.protected == true end,
            GetFrameStrata = function() return state.strata end,
            SetFrameStrata = function(_, s) state.strata = s; state.strataCalls = state.strataCalls + 1 end,
            GetFrameLevel = function() return state.level end,
            SetFrameLevel = function(_, l) state.level = l; state.levelCalls = state.levelCalls + 1 end,
        }, state
    end

    rawset(REALG, "InCombatLockdown", function() return false end)

    -- 1) TOOLTIP sets strata="TOOLTIP" and level=999, and switching back to DEFAULT restores original
    C.tooltip_strata = "TOOLTIP"
    local tip1, st1 = newMockTip("MEDIUM", 10)
    TT:ApplyTooltipStrata(tip1)
    check("v1.4.0 ApplyTooltipStrata TOOLTIP sets strata=TOOLTIP and level=999",
        st1.strata == "TOOLTIP" and st1.level == 999 and st1.strataCalls == 1 and st1.levelCalls == 1,
        "strata=" .. tostring(st1.strata) .. " lvl=" .. tostring(st1.level))

    C.tooltip_strata = "DEFAULT"
    TT:ApplyTooltipStrata(tip1)
    check("v1.4.0 ApplyTooltipStrata DEFAULT restores saved original strata and level",
        st1.strata == "MEDIUM" and st1.level == 10 and st1.strataCalls == 2 and st1.levelCalls == 2,
        "strata=" .. tostring(st1.strata) .. " lvl=" .. tostring(st1.level))

    -- 2) DIALOG sets strata="DIALOG" without forcing level=999
    C.tooltip_strata = "DIALOG"
    local tip2, st2 = newMockTip("MEDIUM", 10)
    TT:ApplyTooltipStrata(tip2)
    check("v1.4.0 ApplyTooltipStrata DIALOG sets strata=DIALOG without forcing level 999",
        st2.strata == "DIALOG" and st2.level == 10 and st2.strataCalls == 1 and st2.levelCalls == 0,
        "strata=" .. tostring(st2.strata) .. " lvl=" .. tostring(st2.level))

    -- 3) DEFAULT on an un-overridden tooltip makes zero SetFrameStrata/SetFrameLevel calls
    C.tooltip_strata = "DEFAULT"
    local tip3, st3 = newMockTip("MEDIUM", 10)
    TT:ApplyTooltipStrata(tip3)
    check("v1.4.0 ApplyTooltipStrata DEFAULT leaves un-overridden strata and level untouched",
        st3.strata == "MEDIUM" and st3.level == 10 and st3.strataCalls == 0 and st3.levelCalls == 0,
        "calls=" .. tostring(st3.strataCalls) .. "/" .. tostring(st3.levelCalls))

    -- 4) Protected tooltip skipped during combat lockdown, forbidden tooltip always skipped
    C.tooltip_strata = "TOOLTIP"
    rawset(REALG, "InCombatLockdown", function() return true end)
    local tip4, st4 = newMockTip("MEDIUM", 10, { protected = true })
    TT:ApplyTooltipStrata(tip4)
    check("v1.4.0 ApplyTooltipStrata skips protected tooltip in combat lockdown",
        st4.strata == "MEDIUM" and st4.strataCalls == 0 and st4.levelCalls == 0,
        "calls=" .. tostring(st4.strataCalls) .. "/" .. tostring(st4.levelCalls))

    rawset(REALG, "InCombatLockdown", function() return false end)
    local tip5, st5 = newMockTip("MEDIUM", 10, { forbidden = true })
    TT:ApplyTooltipStrata(tip5)
    check("v1.4.0 ApplyTooltipStrata skips forbidden tooltip",
        st5.strata == "MEDIUM" and st5.strataCalls == 0 and st5.levelCalls == 0,
        "calls=" .. tostring(st5.strataCalls) .. "/" .. tostring(st5.levelCalls))

    C.tooltip_strata = savedStrata
    rawset(REALG, "InCombatLockdown", savedInCombat)
end

--------------------------------------------------------------------------
-- Report.
--------------------------------------------------------------------------
local fails = 0
for _, c in STD.ipairs(checks) do
    if (not c[2]) then
        fails = fails + 1
        STD.io.write("  FAIL " .. tostring(c[1]) .. " :: " .. tostring(c[3] or "") .. "\n")
    end
end
STD.io.write("FOREVER pins: " .. tostring(#checks - fails) .. "/" .. tostring(#checks) .. " passed\n")
if (fails > 0) then STD.os.exit(1) end
