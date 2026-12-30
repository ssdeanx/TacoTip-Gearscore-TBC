-- Progression & Gear Leveling tests (lua5.1).
--
-- Covers:
--  1) Client-scaled step sizes (25 Era/Forever, 60 TBC, 100 Titanforge, 150 Retail)
--     and tier boundaries (Novice -> Immortal Legend).
--  2) Forever/Retail C_Item.GetItemInfo resolution when bare _G.GetItemInfo is nil
--     (red-proven against pre_refactor_main.lua where Purple Reign stayed locked).
--  3) All 10 TROPHY_DEFINITIONS unlock conditions, 500-entry chronicle cap pruning,
--     ClearPlayerProgression, GetProgressionBarSnapshots, and ExportProgressionReport.
--
-- Usage: lua5.1 Tests/harness/progression_test.lua

local _hp = ((arg and arg[0]) or "Tests/harness/progression_test.lua"):gsub("\\", "/")
local _hd = _hp:match("^(.*)/[^/]*$") or "."
local ROOT = dofile(_hd .. "/root.lua") .. "/"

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

local function buildEnv(projectId, iface, fam)
    local env = {}
    env._G = env
    for k, v in STD.pairs(STD) do env[k] = v end

    env.time = STD.os.time
    env.GetTime = function() return 1000 end
    env.GetServerTime = function() return 1700000000 end
    env.strlower = STD.string.lower
    env.strfind = STD.string.find
    env.format = STD.string.format
    env.tinsert = STD.table.insert
    env.print = function() end
    env.CreateFrame = function() return makeWidget() end
    env.GetBuildInfo = function() return "1.60.1", "71309", "date", iface, "us", "release" end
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
    env.UnitName = function(u)
        if u == "player" then return "Hero" end
        return nil
    end
    env.GetRealmName = function() return "Camelot" end
    env.UnitGUID = function(u)
        if u == "player" then return "Player-18-00000001" end
        return nil
    end
    env.UnitClass = function() return "Mage", "MAGE", 8 end
    env.UnitLevel = function() return 60 end
    env.UnitIsPlayer = function(u) return u == "player" end
    env.UnitIsUnit = function(a, b) return a == b end
    env.UnitExists = function(u) return u == "player" end
    env.GetLocale = function() return "enUS" end
    env.DEFAULT_CHAT_FRAME = { AddMessage = function() end }
    env.SOUNDKIT = { UI_EPICLOOT_TOAST = 888, LEVEL_UP = 888 }
    env.PlaySound = function() end
    env.UIParent = makeWidget()
    env.WorldFrame = makeWidget()
    env.GameTooltip = makeWidget()
    env.GameTooltipStatusBar = makeWidget()
    env.CharacterFrame = makeWidget()
    env.PaperDollFrame = makeWidget()
    env.NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0 }
    env.HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1 }
    env.GRAY_FONT_COLOR = { r = 0.5, g = 0.5, b = 0.5 }
    env.C_Timer = { After = function(_, fn) if fn then fn() end end, NewTimer = function(_, fn) return { Cancel = function() end } end }
    env.C_PlayerInfo = { GUIDIsPlayer = function(g) return type(g) == "string" and g:find("Player-", 1, true) == 1 end }
    env.C_AddOns = { GetAddOnMetadata = function() return "1.1.4" end }
    env.GetAddOnMetadata = env.C_AddOns.GetAddOnMetadata

    local slots = {}
    local itemMeta = {}
    for _, s in STD.ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }) do
        local link = string.format("|cffa335ee|Hitem:%d::::::::60:::::|h[Epic Slot %d]|h|r", 20000 + s, s)
        slots[s] = link
        itemMeta[link] = { rarity = 4, ilvl = 76, equipLoc = (s == 16 and "INVTYPE_WEAPONMAINHAND" or "INVTYPE_HEAD") }
    end
    env._testSlots = slots
    env._testItemMeta = itemMeta
    env.GetInventoryItemLink = function(u, s)
        if u == "player" then return slots[s] end
        return nil
    end
    -- Deliberately nil bare _G.GetItemInfo on Forever/Retail to reproduce missing Blizzard_DeprecatedItemScript!
    env.GetItemInfo = nil
    env.C_Item = {
        GetItemInfo = function(link)
            local m = itemMeta[link]
            if not m then return nil end
            return "Epic Item", link, m.rarity, m.ilvl, 60, "Armor", "Cloth", 1, m.equipLoc, 132646, 0, 4, 0
        end,
        GetItemInfoInstant = function(link)
            local id = tonumber(tostring(link):match("item:(%d+)"))
            return id, "Armor", "Cloth", "INVTYPE_HEAD", 132646, 4, 0
        end,
        IsEquippableItem = function() return true end,
        RequestLoadItemDataByID = function() end,
    }
    env.Item = {
        CreateFromItemLink = function(_, link)
            return {
                IsItemDataCached = function() return true end,
                GetItemLink = function() return link end,
                GetItemID = function() return tonumber(tostring(link):match("item:(%d+)")) end,
                ContinueOnItemLoad = function(_, cb) if cb then cb() end end,
            }
        end,
    }

    return env
end

STD.setfenv = setfenv

local function loadAddonIn(projectId, iface, fam)
    local env = buildEnv(projectId, iface, fam)
    local MAIN_PATH = STD.getenv("TACOTIP_MAIN_OVERRIDE") or (ROOT .. "main.lua")
    local PROG_PATH = STD.getenv("TACOTIP_PROG_OVERRIDE") or (ROOT .. "progression.lua")
    local skipProg = STD.getenv("TACOTIP_SKIP_PROG") == "1"
    local order = {
        ROOT .. "Libs/LibStub/LibStub.lua",
        ROOT .. "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
        ROOT .. "Libs/LibDetours-1.0/LibDetours-1.0.lua",
        ROOT .. "Libs/LibForeverInspector/LibForeverInspector.lua",
        ROOT .. "Locale/deDE.lua", ROOT .. "Locale/esES.lua", ROOT .. "Locale/esMX.lua",
        ROOT .. "Locale/frFR.lua", ROOT .. "Locale/itIT.lua", ROOT .. "Locale/koKR.lua",
        ROOT .. "Locale/ptBR.lua", ROOT .. "Locale/ruRU.lua", ROOT .. "Locale/zhCN.lua",
        ROOT .. "Locale/zhTW.lua", ROOT .. "Locale/enUS.lua",
        ROOT .. "gearscore.lua",
        ROOT .. "pawn.lua",
        ROOT .. "textures.lua",
        ROOT .. "options.lua",
        MAIN_PATH,
        ROOT .. "diagnostics.lua",
    }
    if (not skipProg) then
        order[#order + 1] = PROG_PATH
    end
    order[#order + 1] = ROOT .. "profiles.lua"
    order[#order + 1] = ROOT .. "dashboard.lua"
    order[#order + 1] = ROOT .. "syncdb.lua"

    for _, path in STD.ipairs(order) do
        local chunk, err = STD.loadfile(path)
        if (not chunk) then STD.error(path .. ": " .. tostring(err)) end
        STD.setfenv(chunk, env)
        chunk("TacoTip")
    end
    return env, env.TacoTip
end

-- 1. Client-scaled step sizes across all 5 families
do
    local clients = {
        { id = 2,  iface = 11509,  fam = "era",        step = 25 },
        { id = 5,  iface = 20506,  fam = "tbc",        step = 60 },
        { id = 11, iface = 38002,  fam = "titanforge", step = 100 },
        { id = 18, iface = 16001,  fam = "forever",    step = 25 },
        { id = 1,  iface = 120107, fam = "retail",     step = 150 },
    }
    for _, c in STD.ipairs(clients) do
        local _, TT = loadAddonIn(c.id, c.iface, c.fam)
        local got = TT:GetGearLevelStepSize()
        check("GetGearLevelStepSize for " .. c.fam .. " is " .. c.step,
            got == c.step, "got=" .. tostring(got))
    end
end

-- 2. Forever test: C_Item.GetItemInfo-only Purple Reign + tier info + trophies + 500 cap + report
do
    local env, TT = loadAddonIn(18, 16001, "forever")

    -- Gear level tier progression checks (Forever step = 25)
    local l1 = TT:GetGearLevelInfo(0)
    local l10 = TT:GetGearLevelInfo(225)  -- level 10
    local l56 = TT:GetGearLevelInfo(1375) -- level 56 -> Immortal Legend
    check("level 1 is Novice", l1.level == 1 and l1.title == "Novice", l1.title)
    check("level 10 is Apprentice", l10.level == 10 and l10.title == "Apprentice", l10.title)
    check("level 56+ is Immortal Legend", l56.level == 56 and l56.title == "Immortal Legend", l56.title)

    -- Mock GearScore.GetScore and GetItemScore for deterministic GS/trophy checks
    local mockScore = 1300 -- level 53 (> 50)
    env.TT_GS.GetScore = function() return mockScore, 76 end
    env.TT_GS.GetItemScore = function(self, link)
        if link and link:find("item:99999", 1, true) then return 120, 92 end
        return 75, 76
    end

    TT:ClearPlayerProgression()
    TT:EvaluatePlayerEquipment(false, true)
    local rec = TT:GetPlayerProgression()
    check("Forever C_Item-only EvaluatePlayerEquipment records rarity=4 and unlocks purple_reign",
        rec.trophies.purple_reign ~= nil and rec.trophies.first_steps ~= nil
        and rec.history[1] ~= nil and rec.history[1].oldLink == nil,
        "purple_reign=" .. tostring(rec.trophies.purple_reign ~= nil)
        .. " first_steps=" .. tostring(rec.trophies.first_steps ~= nil)
        .. " snap1_rarity=" .. tostring(rec.snapshots[1] and rec.snapshots[1].rarity)
        .. " baseline_oldLink=" .. tostring(rec.history[1] and rec.history[1].oldLink))

    check("level_10..level_50 trophies unlock at Gear Level 53",
        rec.trophies.level_10 ~= nil and rec.trophies.level_20 ~= nil
        and rec.trophies.level_30 ~= nil and rec.trophies.level_40 ~= nil
        and rec.trophies.level_50 ~= nil,
        "level=" .. tostring(rec.currentLevel))

    -- Trigger Giant Leap (+45 GS upgrade in slot 1)
    local upLink = "|cffa335ee|Hitem:99999::::::::60:::::|h[Giant Leap Helm]|h|r"
    env._testItemMeta[upLink] = { rarity = 4, ilvl = 92, equipLoc = "INVTYPE_HEAD" }
    env._testSlots[1] = upLink
    mockScore = 1345
    TT:EvaluatePlayerEquipment(false, false)
    check("giant_leap trophy unlocks on +45 GS upgrade",
        rec.trophies.giant_leap ~= nil, "giant_leap=" .. tostring(rec.trophies.giant_leap ~= nil))

    -- Trigger 25, 100 upgrades and 500-entry chronicle cap pruning
    env.TacoTipConfig.progression_history_cap = 500
    for i = 1, 510 do
        local l = string.format("|cffa335ee|Hitem:%d::::::::60:::::|h[Item %d]|h|r", 30000 + i, i)
        env._testItemMeta[l] = { rarity = 4, ilvl = 76 + (i % 5), equipLoc = "INVTYPE_HEAD" }
        env._testSlots[1] = l
        rec.snapshots[1].gs = 10 -- force upgrade path
        TT:EvaluatePlayerEquipment(false, false)
    end
    check("upgrade_hunter (25) and century_club (100) trophies unlock",
        rec.trophies.upgrade_hunter ~= nil and rec.trophies.century_club ~= nil,
        "hist=" .. tostring(#rec.history))
    check("chronicle history is capped at 500 entries",
        #rec.history == 500, "len=" .. tostring(#rec.history))

    local snaps, cap = TT:GetProgressionBarSnapshots(18)
    check("GetProgressionBarSnapshots caps pins at <= 18 and returns valid cap",
        #snaps > 0 and #snaps <= 18 and cap >= 1400,
        "pins=" .. tostring(#snaps) .. " cap=" .. tostring(cap))

    local md = TT:ExportProgressionReport()
    check("ExportProgressionReport emits markdown summary with trophies and upgrades",
        type(md) == "string" and md:find("TacoTip Progression Report", 1, true) ~= nil
        and md:find("Unlocked Achievements", 1, true) ~= nil
        and md:find("Recent Equipment Upgrades", 1, true) ~= nil,
        "bytes=" .. tostring(type(md) == "string" and #md))

    TT:ClearPlayerProgression()
    check("ClearPlayerProgression clears history and transient trophies while keeping silent baseline",
        #rec.history == 0 and #rec.timeline == 1
        and rec.trophies.giant_leap == nil
        and rec.trophies.upgrade_hunter == nil
        and rec.trophies.century_club == nil,
        "hist=" .. tostring(#rec.history) .. " timeline=" .. tostring(#rec.timeline))

    -- 4) v1.2.7: Forever empty GetRealmName() isolates characters by name (no Default-Character collision)
    local curName = "MainHero"
    local curRealm = ""
    env.UnitName = function(u)
        if u == "player" then return curName end
        return nil
    end
    env.GetRealmName = function() return curRealm end
    env.GetNormalizedRealmName = function() return curRealm end
    local recMain, keyMain = TT:GetPlayerProgression()
    recMain.currentScore = 888
    curName = "AltHero"
    local recAlt, keyAlt = TT:GetPlayerProgression()
    check("v1.2.7 Forever empty GetRealmName() isolates MainHero vs AltHero progression keys",
        keyMain == "MainHero" and keyAlt == "AltHero"
        and recMain ~= recAlt and recAlt.currentScore == 0
        and env.TacoTipConfig.progression["Default-Character"] == nil,
        "keyMain=" .. tostring(keyMain) .. " keyAlt=" .. tostring(keyAlt))

    -- 5) v1.2.7: nil name/realm/guid does not write Default-Character into TacoTipConfig.progression
    curName = nil
    local savedUG = env.UnitGUID
    env.UnitGUID = function() return nil end
    local transientRec, nilKey = TT:GetPlayerProgression()
    check("v1.2.7 nil player identity returns transient record without writing Default-Character",
        nilKey == nil and type(transientRec) == "table"
        and env.TacoTipConfig.progression["Default-Character"] == nil,
        "nilKey=" .. tostring(nilKey))
    env.UnitGUID = savedUG

    -- 6) v1.2.7: SchedulePlayerEquipmentEvaluation retries when initial GetScore returns 0 and logs once cached
    curName = "RetryHero"
    curRealm = "Camelot"
    local queuedTimers = {}
    env.C_Timer = {
        After = function(delay, fn)
            queuedTimers[#queuedTimers + 1] = { delay = delay, fn = fn }
        end,
        NewTimer = function(_, fn) return { Cancel = function() end, fn = fn } end,
    }
    local savedGetScore = env.TT_GS.GetScore
    local scoreCalls = 0
    env.TT_GS.GetScore = function(self, unit, ...)
        scoreCalls = scoreCalls + 1
        if (scoreCalls == 1) then
            return 0, 0
        end
        return savedGetScore(self, unit, ...)
    end
    local rRetry = TT:GetPlayerProgression()
    TT:SchedulePlayerEquipmentEvaluation(false)
    -- Fire initial debounce timer (0.35s) -> GetScore returns 0 -> schedules 0.5s retry
    if (queuedTimers[1] and queuedTimers[1].fn) then queuedTimers[1].fn() end
    -- Fire retry #1 (0.5s) -> GetScore returns real score -> logs baseline/upgrade
    if (queuedTimers[2] and queuedTimers[2].fn) then queuedTimers[2].fn() end
    check("v1.2.7 SchedulePlayerEquipmentEvaluation retries after 0-score and records progression",
        #queuedTimers >= 2 and rRetry.currentScore > 0 and #rRetry.history > 0,
        "timers=" .. tostring(#queuedTimers) .. " score=" .. tostring(rRetry.currentScore) .. " hist=" .. tostring(#rRetry.history))
    env.TT_GS.GetScore = savedGetScore

    -- 7) v1.2.7: name-only -> name-realm migration preserves progression without splitting
    curName = "MigrateHero"
    curRealm = ""
    env.UnitGUID = function(u) return u == "player" and "Player-18-00000077" or nil end
    local rEarly, kEarly = TT:GetPlayerProgression()
    rEarly.currentScore = 777
    curRealm = "Camelot"
    local rFull, kFull = TT:GetPlayerProgression()
    check("v1.2.7 transient name-only key migrates to name-realm when realm becomes available",
        kEarly == "MigrateHero" and kFull == "MigrateHero-Camelot"
        and rFull.currentScore == 777 and env.TacoTipConfig.progression["MigrateHero"] == nil,
        "kFull=" .. tostring(kFull) .. " score=" .. tostring(rFull.currentScore))

    -- 8) v1.2.7: Default-Character requires GUID match OR >=2 matching equipped items (never overrides non-matching charGUID)
    local mainHelm = "|cffa335ee|Hitem:40001::::::::60:::::|h[Main Helm]|h|r"
    local mainNeck = "|cffa335ee|Hitem:40003::::::::60:::::|h[Main Neck]|h|r"
    local altHelm = "|cff1eff00|Hitem:40002::::::::60:::::|h[Alt Helm]|h|r"
    local altNeck = "|cff1eff00|Hitem:40004::::::::60:::::|h[Alt Neck]|h|r"
    env.TacoTipConfig.progression["Default-Character"] = {
        currentScore = 999,
        peakScore = 999,
        snapshots = {
            [1] = { link = mainHelm, gs = 500 },
            [2] = { link = mainNeck, gs = 499 },
        },
        history = { { slotName = "Head", newLink = mainHelm, deltaGS = 999 } },
        timeline = {},
        trophies = {},
    }
    curName = "AltChar"
    curRealm = "Camelot"
    env.UnitGUID = function(u) return u == "player" and "Player-18-00000088" or nil end
    env._testSlots[1] = mainHelm -- shares 1 item link only
    env._testSlots[2] = altNeck
    local rAltNoSteal = TT:GetPlayerProgression()
    check("v1.2.7 Default-Character does NOT migrate on a single shared item link",
        rAltNoSteal.currentScore == 0 and env.TacoTipConfig.progression["Default-Character"] ~= nil,
        "altScore=" .. tostring(rAltNoSteal.currentScore))

    -- Known non-matching charGUID blocks gear-based migration even if both items match
    env.TacoTipConfig.progression["Default-Character"].charGUID = "Player-18-00000077"
    curName = "WrongGuidChar"
    env.UnitGUID = function(u) return u == "player" and "Player-18-00000098" or nil end
    env._testSlots[1] = mainHelm
    env._testSlots[2] = mainNeck
    local rWrongGuid = TT:GetPlayerProgression()
    check("v1.2.7 Default-Character does NOT migrate when charGUID is known and differs",
        rWrongGuid.currentScore == 0 and env.TacoTipConfig.progression["Default-Character"] ~= nil,
        "wrongScore=" .. tostring(rWrongGuid.currentScore))

    -- Without charGUID, 2/2 matching distinct equipped items migrates cleanly
    env.TacoTipConfig.progression["Default-Character"].charGUID = nil
    curName = "MainChar"
    env.UnitGUID = function(u) return u == "player" and "Player-18-00000099" or nil end
    env._testSlots[1] = mainHelm
    env._testSlots[2] = mainNeck
    local rMainMigrate = TT:GetPlayerProgression()
    check("v1.2.7 Default-Character migrates to MainChar when >=2 distinct equipped items match",
        rMainMigrate.currentScore == 999 and #rMainMigrate.history == 1
        and env.TacoTipConfig.progression["Default-Character"] == nil,
        "mainScore=" .. tostring(rMainMigrate.currentScore))

    -- Duplicate identical link across 2 ring slots counts as only 1 distinct item -> rejected
    local sharedRing = "|cff0070dd|Hitem:40010::::::::60:::::|h[Shared Ring]|h|r"
    env.TacoTipConfig.progression["Default-Character"] = {
        currentScore = 666,
        peakScore = 666,
        snapshots = {
            [11] = { link = sharedRing, gs = 100 },
            [12] = { link = sharedRing, gs = 100 },
        },
        history = {},
        timeline = {},
        trophies = {},
    }
    curName = "DupRingAlt"
    env.UnitGUID = function(u) return u == "player" and "Player-18-00000095" or nil end
    env._testSlots[1] = nil
    env._testSlots[2] = nil
    env._testSlots[11] = sharedRing
    env._testSlots[12] = sharedRing
    local rDupRing = TT:GetPlayerProgression()
    check("v1.2.7 Default-Character rejects duplicate identical ring links in 2 slots (1 distinct item)",
        rDupRing.currentScore == 0 and env.TacoTipConfig.progression["Default-Character"] ~= nil,
        "dupScore=" .. tostring(rDupRing.currentScore))
    env._testSlots[11] = nil
    env._testSlots[12] = nil

    -- Empty placeholder created while UnitGUID("player") was nil still recovers legacy record once GUID arrives
    env.TacoTipConfig.progression["Default-Character"] = {
        currentScore = 888,
        peakScore = 888,
        charGUID = "Player-18-00000096",
        snapshots = {
            [1] = { link = mainHelm, gs = 444 },
            [2] = { link = mainNeck, gs = 444 },
        },
        history = { { slotName = "Head", newLink = mainHelm, deltaGS = 888 } },
        timeline = {},
        trophies = {},
    }
    curName = "DelayedGuidChar"
    curRealm = "Camelot"
    env.UnitGUID = function() return nil end
    env._testSlots[1] = mainHelm
    env._testSlots[2] = mainNeck
    local rPlaceholder = TT:GetPlayerProgression()
    env.UnitGUID = function(u) return u == "player" and "Player-18-00000096" or nil end
    local rRecovered = TT:GetPlayerProgression()
    check("v1.2.7 empty placeholder created before UnitGUID recovers Default-Character once GUID matches",
        rPlaceholder.currentScore == 0 and rRecovered.currentScore == 888
        and #rRecovered.history == 1 and env.TacoTipConfig.progression["Default-Character"] == nil,
        "placeholder=" .. tostring(rPlaceholder.currentScore) .. " recovered=" .. tostring(rRecovered.currentScore))

    -- Name-only legacy key without charGUID or matching gear is NOT adopted by another character
    env.TacoTipConfig.progression["SharedName"] = {
        currentScore = 444,
        snapshots = {
            [1] = { link = mainHelm, gs = 222 },
            [2] = { link = mainNeck, gs = 222 },
        },
        history = {},
        timeline = {},
        trophies = {},
    }
    curName = "SharedName"
    curRealm = "OtherRealm"
    env._testSlots[1] = altHelm
    env._testSlots[2] = altNeck
    local rSharedNoSteal = TT:GetPlayerProgression()
    check("v1.2.7 name-only legacy key without charGUID or matching gear is NOT stolen",
        rSharedNoSteal.currentScore == 0 and env.TacoTipConfig.progression["SharedName"] ~= nil,
        "sharedScore=" .. tostring(rSharedNoSteal.currentScore))
    env.TacoTipConfig.progression["SharedName"] = nil

    -- 9) v1.2.7: WoW Forever two-name (firstName, surname) isolates shared first names
    env.RegionalUniqueNamesEnabled = function() return true end
    curRealm = ""
    local curSurname = "Doomhammer"
    curName = "Thrall"
    env.UnitName = function(u)
        if u == "player" then return curName, curSurname end
        return nil
    end
    env.UnitGUID = function(u) return u == "player" and "Player-4620-00000101" or nil end
    local rFirst, kFirst = TT:GetPlayerProgression()
    rFirst.currentScore = 1111
    curSurname = "Frostwolf"
    env.UnitGUID = function(u) return u == "player" and "Player-4620-00000102" or nil end
    local rSecond, kSecond = TT:GetPlayerProgression()
    check("v1.2.7 Forever two-name isolates Thrall Doomhammer vs Thrall Frostwolf",
        kFirst == "Thrall Doomhammer" and kSecond == "Thrall Frostwolf"
        and rFirst ~= rSecond and rSecond.currentScore == 0,
        "kFirst=" .. tostring(kFirst) .. " kSecond=" .. tostring(kSecond))

    -- 10) v1.2.7: bare firstName legacy key migrates only when GUID/gear matches
    env.TacoTipConfig.progression["Jaina"] = {
        currentScore = 555,
        charGUID = "Player-4620-00000201",
        snapshots = {},
        history = {},
        timeline = {},
        trophies = {},
    }
    curName = "Jaina"
    curSurname = "Impostor"
    env.UnitGUID = function(u) return u == "player" and "Player-4620-00000202" or nil end
    local rOtherJaina = TT:GetPlayerProgression()
    check("v1.2.7 bare firstName key is NOT stolen by different surname with different GUID",
        rOtherJaina.currentScore == 0 and env.TacoTipConfig.progression["Jaina"] ~= nil,
        "otherScore=" .. tostring(rOtherJaina.currentScore))

    curSurname = "Proudmoore"
    env.UnitGUID = function(u) return u == "player" and "Player-4620-00000201" or nil end
    local rRealJaina, kRealJaina = TT:GetPlayerProgression()
    check("v1.2.7 bare firstName key migrates to matching GUID full name",
        kRealJaina == "Jaina Proudmoore" and rRealJaina.currentScore == 555
        and env.TacoTipConfig.progression["Jaina"] == nil,
        "kReal=" .. tostring(kRealJaina) .. " score=" .. tostring(rRealJaina.currentScore))

    -- 11) v1.2.8: firstName .. "-" .. realm legacy key with nonempty realm migrates only when GUID/gear matches
    env.GetRealmName = function() return "ForeverPvP" end
    env.TacoTipConfig.progression["Varian-ForeverPvP"] = {
        currentScore = 777,
        charGUID = "Player-4620-00000301",
        snapshots = {},
        history = {},
        timeline = {},
        trophies = {},
    }
    curName = "Varian"
    curSurname = "Impostor"
    env.UnitGUID = function(u) return u == "player" and "Player-4620-00000302" or nil end
    local rOtherVarian = TT:GetPlayerProgression()
    check("v1.2.8 firstName-realm key is NOT stolen when charGUID conflicts",
        rOtherVarian.currentScore == 0 and env.TacoTipConfig.progression["Varian-ForeverPvP"] ~= nil,
        "otherScore=" .. tostring(rOtherVarian.currentScore))

    curSurname = "Wrynn"
    env.UnitGUID = function(u) return u == "player" and "Player-4620-00000301" or nil end
    local rRealVarian, kRealVarian = TT:GetPlayerProgression()
    check("v1.2.8 firstName-realm key with nonempty realm migrates to matching GUID full name",
        kRealVarian == "Varian Wrynn-ForeverPvP" and rRealVarian.currentScore == 777
        and env.TacoTipConfig.progression["Varian-ForeverPvP"] == nil,
        "kReal=" .. tostring(kRealVarian) .. " score=" .. tostring(rRealVarian.currentScore))

    -- 12) v1.2.8: rejected full-name candidate still falls through to firstName-realm lookup
    env.TacoTipConfig.progression["Anduin Wrynn-ForeverPvP"] = nil
    env.TacoTipConfig.progression["Anduin Wrynn"] = {
        currentScore = 999,
        charGUID = "Player-4620-00000499",
        snapshots = {},
        history = {},
        timeline = {},
        trophies = {},
    }
    env.TacoTipConfig.progression["Anduin-ForeverPvP"] = {
        currentScore = 888,
        charGUID = "Player-4620-00000401",
        snapshots = {},
        history = {},
        timeline = {},
        trophies = {},
    }
    curName = "Anduin"
    curSurname = "Wrynn"
    env.UnitGUID = function(u) return u == "player" and "Player-4620-00000401" or nil end
    local rFallbackAnduin, kFallbackAnduin = TT:GetPlayerProgression()
    check("v1.2.8 rejected full-name candidate falls through to firstName-realm migration",
        kFallbackAnduin == "Anduin Wrynn-ForeverPvP" and rFallbackAnduin.currentScore == 888
        and env.TacoTipConfig.progression["Anduin-ForeverPvP"] == nil
        and env.TacoTipConfig.progression["Anduin Wrynn"] ~= nil,
        "kFallback=" .. tostring(kFallbackAnduin) .. " score=" .. tostring(rFallbackAnduin.currentScore))

    env.GetRealmName = function() return "" end
    env.RegionalUniqueNamesEnabled = nil

    -- 13) v1.3.2: 2H weapon (slot 17 empty) & Retail (slot 18 absent) trophies
    env.GetRealmName = function() return "ClassicEraRealm" end
    curName = "TwoHandHero"
    curSurname = nil
    env.UnitGUID = function(u) return u == "player" and "Player-11509-00000501" or nil end
    for s = 1, 18 do
        if s ~= 4 and s ~= 17 then
            env._testSlots[s] = "|cffa335ee|Hitem:" .. (19000 + s) .. ":0:0:0:0:0:0:0:60|h[Epic" .. s .. "]|h|r"
        else
            env._testSlots[s] = nil
        end
    end
    local savedGetItemInfo = env.GetItemInfo
    local savedCItemGetInfo = env.C_Item and env.C_Item.GetItemInfo
    local savedGetInst = env.GetItemInfoInstant
    local savedCItemGetInst = env.C_Item and env.C_Item.GetItemInfoInstant
    local savedTwoHandGetScore = env.TT_GS and env.TT_GS.GetScore
    local savedTwoHandGetItemScore = env.TT_GS and env.TT_GS.GetItemScore
    local mockItemInfo = function(link)
        local equipLoc = (type(link) == "string" and link:find("19016", 1, true)) and "INVTYPE_2HWEAPON" or "INVTYPE_HEAD"
        return "EpicItem", link, 4, 60, 60, "Armor", "Plate", 1, equipLoc, 135349, 1000
    end
    local mockInst = function(link)
        local equipLoc = (type(link) == "string" and link:find("19016", 1, true)) and "INVTYPE_2HWEAPON" or "INVTYPE_HEAD"
        return 19016, "Armor", "Plate", equipLoc, 135349
    end
    env.GetItemInfo = mockItemInfo
    if env.C_Item then env.C_Item.GetItemInfo = mockItemInfo end
    env.GetItemInfoInstant = mockInst
    if env.C_Item then env.C_Item.GetItemInfoInstant = mockInst end
    if env.TT_GS then
        env.TT_GS.GetScore = function() return 1300, 60 end
        env.TT_GS.GetItemScore = function(_, _) return 80, 60 end
    end
    TT:ClearPlayerProgression()
    TT:EvaluatePlayerEquipment(false, true)
    local p2H = TT:GetPlayerProgression()
    env.GetItemInfo = savedGetItemInfo
    if env.C_Item then env.C_Item.GetItemInfo = savedCItemGetInfo end
    env.GetItemInfoInstant = savedGetInst
    if env.C_Item then env.C_Item.GetItemInfoInstant = savedCItemGetInst end
    if env.TT_GS then
        env.TT_GS.GetScore = savedTwoHandGetScore
        env.TT_GS.GetItemScore = savedTwoHandGetItemScore
    end
    check("v1.3.2 2H weapon (slot 17 empty) awards first_steps and purple_reign",
        type(p2H) == "table" and type(p2H.trophies) == "table"
        and p2H.trophies.first_steps ~= nil and p2H.trophies.purple_reign ~= nil,
        "first_steps=" .. tostring(p2H and p2H.trophies and p2H.trophies.first_steps)
        .. " purple_reign=" .. tostring(p2H and p2H.trophies and p2H.trophies.purple_reign))

    local rEnv, rTT = loadAddonIn(1, 120107, "retail")
    for s = 1, 17 do
        if s ~= 4 then
            rEnv._testSlots[s] = "|cffa335ee|Hitem:" .. (220000 + s) .. ":0:0:0:0:0:0:0:80|h[RetailEpic" .. s .. "]|h|r"
        else
            rEnv._testSlots[s] = nil
        end
    end
    rEnv._testSlots[18] = nil
    local rMockInfo = function(link)
        return "RetailEpic", link, 4, 620, 80, "Armor", "Plate", 1, "INVTYPE_HEAD", 135349, 1000
    end
    rEnv.GetItemInfo = rMockInfo
    if rEnv.C_Item then rEnv.C_Item.GetItemInfo = rMockInfo end
    if rEnv.TT_GS then
        rEnv.TT_GS.GetScore = function() return 4500, 620 end
        rEnv.TT_GS.GetItemScore = function(_, _) return 280, 620 end
    end
    rTT:ClearPlayerProgression()
    rTT:EvaluatePlayerEquipment(false, true)
    local pRetail = rTT:GetPlayerProgression()
    check("v1.3.2 Retail (slot 18 absent) awards first_steps and purple_reign",
        type(pRetail) == "table" and type(pRetail.trophies) == "table"
        and pRetail.trophies.first_steps ~= nil and pRetail.trophies.purple_reign ~= nil,
        "first_steps=" .. tostring(pRetail and pRetail.trophies and pRetail.trophies.first_steps)
        .. " purple_reign=" .. tostring(pRetail and pRetail.trophies and pRetail.trophies.purple_reign))
end

-- 8. v1.3.9: High-water peakLevel prevents gear-swap LEVEL UP spam & progression_chat defaults false
do
    local env, TT = loadAddonIn(2, 11509, "era")
    check("v1.3.9 progression_chat and progression_sound default to false (quiet by default)",
        env.TacoTipConfig.progression_chat == false and env.TacoTipConfig.progression_sound == false,
        "chat=" .. tostring(env.TacoTipConfig.progression_chat)
        .. " sound=" .. tostring(env.TacoTipConfig.progression_sound))

    local chatMsgs, soundCalls = 0, 0
    local levelUpMsgs = 0
    env.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg)
            chatMsgs = chatMsgs + 1
            if (STD.type(msg) == "string" and msg:find("LEVEL UP!", 1, true)) then
                levelUpMsgs = levelUpMsgs + 1
            end
        end,
    }
    env.PlaySound = function()
        soundCalls = soundCalls + 1
    end

    local gs = 603 -- Level 25 on Classic Era (step = 25)
    env.TT_GS.GetScore = function() return gs, 58 end
    env.TT_GS.GetItemScore = function() return 40, 58 end

    TT:ClearPlayerProgression()
    -- Even when leveling up, default progression_chat=false suppresses chat
    gs = 603
    TT:EvaluatePlayerEquipment(true)
    local rec = TT:GetPlayerProgression()
    check("v1.3.9 silent baseline records peakLevel=25 at 603 GS",
        rec.currentLevel == 25 and rec.peakLevel == 25,
        "cur=" .. tostring(rec.currentLevel) .. " peak=" .. tostring(rec.peakLevel))

    -- Enable chat + sound alerts and simulate mount/Carrot swap (603 -> 570 -> 603 -> 570 -> 603)
    env.TacoTipConfig.progression_chat = true
    env.TacoTipConfig.progression_sound = true
    gs = 570 -- Level 23
    TT:EvaluatePlayerEquipment(false)
    gs = 603 -- Back to Level 25
    TT:EvaluatePlayerEquipment(false)
    gs = 570
    TT:EvaluatePlayerEquipment(false)
    gs = 603
    TT:EvaluatePlayerEquipment(false)
    check("v1.3.9 Carrot/mount gear swaps back to peak Level 25 emit 0 LEVEL UP! alerts and 0 sounds",
        levelUpMsgs == 0 and soundCalls == 0 and rec.currentLevel == 25 and rec.peakLevel == 25,
        "lvlUp=" .. tostring(levelUpMsgs) .. " sounds=" .. tostring(soundCalls)
        .. " cur=" .. tostring(rec.currentLevel) .. " peak=" .. tostring(rec.peakLevel))

    -- Legacy SavedVariables without peakLevel (only peakScore=603)
    rec.peakLevel = nil
    rec.peakScore = 603
    gs = 570
    TT:EvaluatePlayerEquipment(false)
    gs = 603
    TT:EvaluatePlayerEquipment(false)
    check("v1.3.9 legacy record without peakLevel infers peak from peakScore=603 and emits 0 alerts",
        levelUpMsgs == 0 and soundCalls == 0 and rec.peakLevel == 25,
        "lvlUp=" .. tostring(levelUpMsgs) .. " peak=" .. tostring(rec.peakLevel))

    -- Genuine new peak at 630 GS (Level 26) fires exactly 1 LEVEL UP! alert + 1 sound
    gs = 630
    TT:EvaluatePlayerEquipment(false)
    check("v1.3.9 genuine upgrade to Level 26 fires 1 LEVEL UP! alert and 1 sound",
        levelUpMsgs == 1 and soundCalls == 1 and rec.currentLevel == 26 and rec.peakLevel == 26,
        "lvlUp=" .. tostring(levelUpMsgs) .. " sounds=" .. tostring(soundCalls)
        .. " cur=" .. tostring(rec.currentLevel) .. " peak=" .. tostring(rec.peakLevel))

    -- Default progression_chat=false and progression_sound=false suppress both on a genuine level-up
    env.TacoTipConfig.progression_chat = false
    env.TacoTipConfig.progression_sound = false
    chatMsgs = 0
    levelUpMsgs = 0
    soundCalls = 0
    gs = 655 -- Level 27
    TT:EvaluatePlayerEquipment(false)
    check("v1.3.9 progression_chat=false and progression_sound=false suppress alerts on Level 27 while updating peakLevel",
        chatMsgs == 0 and levelUpMsgs == 0 and soundCalls == 0 and rec.peakLevel == 27,
        "chatMsgs=" .. tostring(chatMsgs) .. " sounds=" .. tostring(soundCalls) .. " peak=" .. tostring(rec.peakLevel))
end

local fails = 0
for _, c in STD.ipairs(checks) do
    if (not c[2]) then
        fails = fails + 1
        STD.io.write("  FAIL " .. c[1] .. " :: " .. tostring(c[3] or "") .. "\n")
    end
end
STD.io.write("PROGRESSION pins: " .. (#checks - fails) .. "/" .. #checks .. " passed\n")
if (fails > 0) then STD.os.exit(1) end
