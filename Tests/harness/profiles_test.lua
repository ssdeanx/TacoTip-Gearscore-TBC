-- Shareable Profile Import/Export tests across all 5 client families (lua5.1).
--
-- Usage: lua5.1 Tests/harness/profiles_test.lua <projectId> <iface> <label> [pipeline]

local _hp = ((arg and arg[0]) or "Tests/harness/profiles_test.lua"):gsub("\\", "/")
local _hd = _hp:match("^(.*)/[^/]*$") or "."
local ROOT = dofile(_hd .. "/root.lua") .. "/"

local projectId = tonumber(arg and arg[1]) or 18
local iface = tonumber(arg and arg[2]) or 16001
local label = (arg and arg[3]) or "FOREVER"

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
    rawequal = rawequal,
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
}

local checks = {}
local function check(name, cond, detail)
    checks[#checks + 1] = { name, cond and true or false, detail }
end

local function makeWidget()
    local w = {}
    local scripts = {}
    local mt = {
        __index = function(_, k)
            if (k == "SetScript") then return function(_, ev, fn) scripts[ev] = fn end end
            if (k == "GetScript") then return function(_, ev) return scripts[ev] end end
            return function() return w end
        end
    }
    return setmetatable(w, mt)
end

local SECRET = setmetatable({}, {
    __tostring = function() error("secret value: tostring", 0) end,
    __eq = function() error("secret value: eq", 0) end,
    __concat = function() error("secret value: concat", 0) end,
})

local function buildEnv()
    local env = {}
    env._G = env
    for k, v in STD.pairs(STD) do env[k] = v end

    env.time = STD.os.time
    env.GetTime = function() return 1000 end
    env.strlower = STD.string.lower
    env.strfind = STD.string.find
    env.format = STD.string.format
    env.tinsert = STD.table.insert
    env.print = function() end
    env.CreateFrame = function() return makeWidget() end
    env.GetBuildInfo = function() return "1.0.0", "71309", "date", iface, "us", "release" end
    env.WOW_PROJECT_MAINLINE = 1
    env.WOW_PROJECT_CLASSIC = 2
    env.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
    env.WOW_PROJECT_WRATH_CLASSIC = 11
    env.WOW_PROJECT_CAMELOT = 18
    env.WOW_PROJECT_ID = projectId
    env.InCombatLockdown = function() return false end
    env.IsShiftKeyDown = function() return false end
    env.IsControlKeyDown = function() return false end
    env.IsAltKeyDown = function() return false end
    env.UnitName = function() return "Hero" end
    env.GetRealmName = function() return "Realm" end
    env.UnitGUID = function() return "Player-1-00000001" end
    env.UnitClass = function() return "Mage", "MAGE", 8 end
    env.UnitLevel = function() return 60 end
    env.UnitIsPlayer = function() return true end
    env.UnitIsUnit = function(a, b) return a == b end
    env.UnitExists = function() return true end
    env.GetLocale = function() return "enUS" end
    env.UIParent = makeWidget()
    env.WorldFrame = makeWidget()
    env.GameTooltip = makeWidget()
    env.GameTooltipStatusBar = makeWidget()
    env.CharacterFrame = makeWidget()
    env.PaperDollFrame = makeWidget()
    env.NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0 }
    env.HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1 }
    env.GRAY_FONT_COLOR = { r = 0.5, g = 0.5, b = 0.5 }
    env.C_Timer = { After = function() end, NewTimer = function() return { Cancel = function() end } end }
    env.C_PlayerInfo = { GUIDIsPlayer = function() return true end }
    env.C_AddOns = { GetAddOnMetadata = function() return "1.1.4" end }
    env.GetAddOnMetadata = env.C_AddOns.GetAddOnMetadata
    env.issecretvalue = function(v)
        if (STD.rawequal(v, SECRET)) then error("tainted secret predicate", 0) end
        return false
    end

    return env
end

STD.setfenv = setfenv

local env = buildEnv()
local order = {
    "Libs/LibStub/LibStub.lua",
    "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
    "Libs/LibDetours-1.0/LibDetours-1.0.lua",
    "Libs/LibForeverInspector/LibForeverInspector.lua",
    "Locale/deDE.lua", "Locale/esES.lua", "Locale/esMX.lua",
    "Locale/frFR.lua", "Locale/itIT.lua", "Locale/koKR.lua",
    "Locale/ptBR.lua", "Locale/ruRU.lua", "Locale/zhCN.lua",
    "Locale/zhTW.lua", "Locale/enUS.lua",
    "gearscore.lua", "pawn.lua", "textures.lua", "options.lua", "main.lua",
    "diagnostics.lua", "progression.lua", "profiles.lua", "dashboard.lua", "syncdb.lua",
}
for _, rel in STD.ipairs(order) do
    local chunk, err = STD.loadfile(ROOT .. rel)
    if (not chunk) then STD.error(rel .. ": " .. tostring(err)) end
    STD.setfenv(chunk, env)
    chunk("TacoTip")
end

local TT = env.TacoTip
local CI = env.LibStub("LibForeverInspector")
local isClassicEra = CI:IsClassic()
local isRetail = CI:IsRetail()

-- 1. Round-trip export -> import fidelity across booleans, numbers, backslash paths, colors
do
    local cfg = env.TacoTipConfig
    cfg.tip_style = 3
    cfg.tooltip_scale = 1.35
    cfg.tooltip_font = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\Roboto-Regular.ttf"
    cfg.tooltip_border_color_r = 0.25
    cfg.show_guild_rank = false
    cfg.combat_modifier = "SHIFT"
    cfg.recentCache = { ["Player-1-9999"] = { t = 123 } }
    cfg.syncDB = { ranks = { ["TestRealm"] = {} } }
    cfg.progression = { ["Hero-Realm"] = { currentScore = 777 } }
    cfg.conf_version = "1.1.4"
    cfg.minimap = { minimapPos = 42 }
    cfg.locale_override = "frFR"
    cfg.custom_pos = { "TOPRIGHT", "TOPRIGHT", -120, -80 }
    cfg.anchor_mouse = false

    local exported, expMeta = TT:ExportProfileString()
    check("export returns !TT1! string with position excluded by default",
        type(exported) == "string" and exported:sub(1, 5) == "!TT1!" and expMeta.includesPosition == false,
        "head=" .. tostring(exported and exported:sub(1, 20)))

    -- Parse check: excluded keys must NOT appear in exported payload
    local okP, parsed, pMeta = TT:ParseProfileString(exported)
    check("exported payload excludes recentCache, syncDB, progression, conf_version, minimap, locale_override, custom_pos",
        okP and parsed.recentCache == nil and parsed.syncDB == nil and parsed.progression == nil
        and parsed.conf_version == nil and parsed.minimap == nil
        and parsed.locale_override == nil and parsed.custom_pos == nil
        and pMeta.keyCount > 30,
        "ok=" .. tostring(okP) .. " keys=" .. tostring(pMeta and pMeta.keyCount))

    -- Mutate live config, then import the exported string back (with whitespace wrap like Discord)
    cfg.tip_style = 1
    cfg.tooltip_scale = 0.75
    cfg.tooltip_font = "Fonts\\ARIALN.TTF"
    cfg.tooltip_border_color_r = 0.9
    cfg.show_guild_rank = true
    cfg.combat_modifier = "NONE"

    local wrapped = exported:sub(1, 40) .. "\n  " .. exported:sub(41, 80) .. "\r\n" .. exported:sub(81)
    local okPrev, prev = TT:PreviewProfileImport(wrapped)
    check("PreviewProfileImport counts changes without mutating live config",
        okPrev and prev.changes == 6 and cfg.tip_style == 1,
        "changes=" .. tostring(prev and prev.changes) .. " style=" .. tostring(cfg.tip_style))

    local okImp, impRes = TT:ImportProfileString(wrapped)
    check("ImportProfileString restores round-trip values across whitespace wrap",
        okImp and impRes.changes == 6
        and cfg.tip_style == 3
        and math.abs(cfg.tooltip_scale - 1.35) < 0.001
        and cfg.tooltip_font == "Interface\\AddOns\\TacoTip\\Media\\Fonts\\Roboto-Regular.ttf"
        and math.abs(cfg.tooltip_border_color_r - 0.25) < 0.001
        and cfg.show_guild_rank == false
        and cfg.combat_modifier == "SHIFT",
        "ok=" .. tostring(okImp) .. " font=" .. tostring(cfg.tooltip_font))

    -- Excluded keys must remain untouched
    check("import preserves recentCache, syncDB, progression, conf_version, minimap, locale_override, custom_pos",
        cfg.recentCache["Player-1-9999"] ~= nil
        and type(cfg.syncDB) == "table" and type(cfg.syncDB.ranks) == "table"
        and cfg.progression["Hero-Realm"].currentScore == 777
        and cfg.conf_version == "1.1.4"
        and cfg.minimap.minimapPos == 42
        and cfg.locale_override == "frFR"
        and cfg.custom_pos[3] == -120,
        "locale=" .. tostring(cfg.locale_override))

    -- Undo restores pre-import snapshot
    local okUndo = TT:UndoProfileImport()
    check("UndoProfileImport restores pre-import settings",
        okUndo and cfg.tip_style == 1 and cfg.combat_modifier == "NONE" and cfg.show_guild_rank == true,
        "style=" .. tostring(cfg.tip_style))
    local okUndo2 = TT:UndoProfileImport()
    check("second UndoProfileImport refuses cleanly", not okUndo2)
end

-- 2. Rejection of corrupted checksums, truncated base64, bad headers, empty/nil/secret, Lua injection
do
    local cfg = env.TacoTipConfig
    local beforeStyle = cfg.tip_style
    local valid = TT:ExportProfileString()
    local badSum = valid:gsub("^!TT1![0-9a-fA-F]+!", "!TT1!deadbeef!")
    local truncated = valid:sub(1, #valid - 5)
    local badVer = valid:gsub("^!TT1!", "!TT9!")

    local badInputs = {
        { name = "nil",           val = nil },
        { name = "empty",         val = "" },
        { name = "secret",        val = SECRET },
        { name = "lua injection", val = "return os.execute('x')" },
        { name = "bad version",   val = badVer },
        { name = "bad checksum",  val = badSum },
        { name = "truncated",     val = truncated },
    }
    for _, case in STD.ipairs(badInputs) do
        local ok, err = TT:ImportProfileString(case.val)
        check("rejects invalid input (" .. case.name .. ") without mutating config",
            ok == false and type(err) == "string" and cfg.tip_style == beforeStyle,
            tostring(err))
    end
end

-- 3. Opt-in custom_pos, 4-element contract, mutual exclusion with anchor_mouse, SafeSanitizeConfig
do
    local cfg = env.TacoTipConfig
    cfg.anchor_mouse = false
    cfg.custom_pos = { "BOTTOMLEFT", "BOTTOMLEFT", 40, 60 }
    local withPos, metaPos = TT:ExportProfileString({ includePosition = true })
    check("includePosition=true exports custom_pos", metaPos.includesPosition == true)

    cfg.custom_pos = nil
    cfg.anchor_mouse = true
    local okImp = TT:ImportProfileString(withPos, { applyPosition = true })
    check("importing profile with custom_pos applies 4-element pos and clears anchor_mouse",
        okImp and type(cfg.custom_pos) == "table" and #cfg.custom_pos == 4
        and cfg.custom_pos[1] == "BOTTOMLEFT" and cfg.custom_pos[3] == 40
        and cfg.anchor_mouse == false,
        "anchor_mouse=" .. tostring(cfg.anchor_mouse))

    -- Now craft a valid signed payload containing out-of-range values, excluded keys, unknown keys, and client-gated keys
    -- Build it via a clean Classic Era-like export, then check client gating & sanitization
    local origShaman = cfg.shaman_blue
    cfg.shaman_blue = false
    cfg.show_achievement_points = true
    local mixedStr = TT:ExportProfileString()
    cfg.shaman_blue = true
    cfg.show_achievement_points = false

    -- Export from a modified config directly with out-of-bounds scale (clamped by SafeSanitizeConfig on import)
    local savedScale = cfg.tooltip_scale
    cfg.tooltip_scale = 99
    local oobStr = TT:ExportProfileString()
    cfg.tooltip_scale = savedScale

    local okOob = TT:ImportProfileString(oobStr)
    check("out-of-range tooltip_scale=99 is clamped by SafeSanitizeConfig on import",
        okOob and cfg.tooltip_scale == 1,
        "scale=" .. tostring(cfg.tooltip_scale))

    -- Client-gating proof (Decision #1):
    --   shaman_blue: imported on Classic Era only; preserved on Forever/Retail/TBC/Titanforge.
    --   show_achievement_points: imported on Retail only; forced false everywhere else.
    cfg.shaman_blue = true
    cfg.show_achievement_points = false
    local okGate = TT:ImportProfileString(mixedStr)
    if (isClassicEra) then
        check("Classic Era imports shaman_blue=false and keeps show_achievement_points=false",
            okGate and cfg.shaman_blue == false and cfg.show_achievement_points == false,
            "shaman_blue=" .. tostring(cfg.shaman_blue) .. " achi=" .. tostring(cfg.show_achievement_points))
    elseif (isRetail) then
        check("Retail preserves shaman_blue=true and imports show_achievement_points=true",
            okGate and cfg.shaman_blue == true and cfg.show_achievement_points == true,
            "shaman_blue=" .. tostring(cfg.shaman_blue) .. " achi=" .. tostring(cfg.show_achievement_points))
    else
        check(label .. " preserves shaman_blue=true and gates show_achievement_points=false",
            okGate and cfg.shaman_blue == true and cfg.show_achievement_points == false,
            "shaman_blue=" .. tostring(cfg.shaman_blue) .. " achi=" .. tostring(cfg.show_achievement_points))
    end
    cfg.shaman_blue = origShaman
end

local fails = 0
for _, c in STD.ipairs(checks) do
    if (not c[2]) then
        fails = fails + 1
        STD.io.write("  FAIL " .. c[1] .. " :: " .. tostring(c[3] or "") .. "\n")
    end
end
STD.io.write(string.format("%-12s PROFILES %d/%d passed\n", label, #checks - fails, #checks))
if (fails > 0) then STD.os.exit(1) end
