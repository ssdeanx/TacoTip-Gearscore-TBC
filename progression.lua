--[[

    TacoTip — Progression & Gear Leveling module
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & maintenance by AcidBomb (MIT License)

    Split out of main.lua in v1.1.4 to keep main.lua cleanly below Lua 5.1's
    200-local chunk ceiling (mirroring diagnostics.lua). Load order is fixed by
    TacoTip.toc (loads after main.lua / diagnostics.lua), so TT and all shared
    helpers already exist.

--]]

local addOnName = ... ---@type string
local TT = _G[addOnName] --[[@as TacoTipNamespace]]
if (type(TT) ~= "table") then
    return
end

local CI = LibStub and LibStub("LibForeverInspector", true) or nil ---@type LibForeverInspector?

-- Local annotated wrapper so wowlua_ls narrows secret values at call sites.
---@param v TacoTipValue?
---@secret-guard v is-secret
---@return boolean
local function isSecretValue(v)
    return TT.isSecretValue and TT.isSecretValue(v) or false
end

---@param a TacoTipValue?
---@param b TacoTipValue?
---@return boolean
local function safeEquals(a, b)
    if (TT.safeEquals) then
        return TT.safeEquals(a, b)
    end
    if (type(a) == "nil" or type(b) == "nil" or isSecretValue(a) or isSecretValue(b)) then
        return false
    end
    local ok, eq = pcall(function() return a == b end)
    return ok and eq == true
end

local GEAR_SLOT_NAMES = {
    [1] = "Head",
    [2] = "Neck",
    [3] = "Shoulder",
    [5] = "Chest",
    [6] = "Waist",
    [7] = "Legs",
    [8] = "Feet",
    [9] = "Wrist",
    [10] = "Hands",
    [11] = "Ring 1",
    [12] = "Ring 2",
    [13] = "Trinket 1",
    [14] = "Trinket 2",
    [15] = "Back",
    [16] = "Main Hand",
    [17] = "Off Hand",
    [18] = "Ranged / Relic",
}

local GEAR_SLOTS_ORDERED = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local TROPHY_DEFINITIONS = {
    { id = "first_steps",    name = "First Steps",        desc = "Equip armor in all primary combat slots",         icon = 132646 },
    { id = "level_10",       name = "Rising Star",        desc = "Reach Gear Level 10",                             icon = 134420 },
    { id = "level_20",       name = "Dungeon Delver",     desc = "Reach Gear Level 20",                             icon = 132341 },
    { id = "level_30",       name = "Raid Ready",         desc = "Reach Gear Level 30",                             icon = 132338 },
    { id = "level_40",       name = "Heroic Champion",    desc = "Reach Gear Level 40",                             icon = 132347 },
    { id = "level_50",       name = "Legendary Vanguard", desc = "Reach Gear Level 50",                             icon = 132333 },
    { id = "giant_leap",     name = "Giant Leap",         desc = "Equip an upgrade with +40 or more GearScore",     icon = 132349 },
    { id = "purple_reign",   name = "Purple Reign",       desc = "Equip full Epic or Legendary items in all slots", icon = 132847 },
    { id = "upgrade_hunter", name = "Gear Collector",     desc = "Record 25 equipment upgrades in your chronicle",  icon = 133580 },
    { id = "century_club",   name = "Century Club",       desc = "Record 100 equipment upgrades in your chronicle", icon = 133582 },
}

---@param val TacoTipValue?
---@return boolean
local function isUsableIdentityPart(val)
    if (type(val) ~= "string" or isSecretValue(val) or val == "" or val == "Unknown") then
        return false
    end
    local unk = rawget(_G, "UNKNOWNOBJECT") --[[@as string?]]
    if (type(unk) == "string" and not isSecretValue(unk) and val == unk) then
        return false
    end
    return true
end

---@return boolean
local function isRegionalUniqueNames()
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if (type(regFn) == "function") then
        local ok, res = pcall(regFn)
        if (ok and not isSecretValue(res) and res == true) then
            return true
        end
    end
    return false
end

---@return string
local function getSurnameSeparator()
    local consts = rawget(_G, "Constants") --[[@as table?]]
    local sepTbl = (type(consts) == "table" and consts.CharacterNameSeparatorConsts or nil) --[[@as table?]]
    local sep = (type(sepTbl) == "table" and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR or nil) --[[@as string?]]
    if (type(sep) == "string" and sep ~= "") then
        return sep
    end
    return " "
end

---@return string?, string?, string?, string?, string?
local function getProgressionCharKey()
    ---@type string?
    local name = nil
    ---@type string?
    local firstName = nil
    ---@type string?
    local realm = nil
    ---@type string?
    local playerGUID = nil
    local regionalNames = isRegionalUniqueNames()
    local uName = rawget(_G, "UnitName") --[[@as function?]]
    if (type(uName) == "function") then
        ---@type boolean, string?, string?
        local ok, n, second = pcall(uName, "player")
        if (ok and isUsableIdentityPart(n)) then
            firstName = n
            if (regionalNames) then
                -- WoW Forever (Camelot): UnitName("player") returns (firstName, surname).
                local sep = getSurnameSeparator()
                if (type(second) == "string" and isUsableIdentityPart(second)
                        and not (n --[[@as string]]):find(sep, 1, true)
                        and not (n --[[@as string]]):find("-", 1, true)) then
                    name = (n --[[@as string]]) .. sep .. second
                else
                    name = n
                end
            else
                name = n
            end
        end
    end
    local getRealm = rawget(_G, "GetRealmName") --[[@as function?]]
    if (type(getRealm) == "function") then
        ---@type boolean, string?
        local ok, r = pcall(getRealm)
        if (ok and isUsableIdentityPart(r)) then
            realm = r
        end
    end
    if (not realm) then
        local getNormRealm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
        if (type(getNormRealm) == "function") then
            ---@type boolean, string?
            local ok, nr = pcall(getNormRealm)
            if (ok and isUsableIdentityPart(nr)) then
                realm = nr
            end
        end
    end
    local uGUID = rawget(_G, "UnitGUID") --[[@as function?]]
    if (type(uGUID) == "function") then
        ---@type boolean, string?
        local ok, g = pcall(uGUID, "player")
        if (ok and isUsableIdentityPart(g)) then
            playerGUID = g
        end
    end

    if (not realm) then
        local getRealmID = rawget(_G, "GetRealmID") --[[@as function?]]
        if (type(getRealmID) == "function") then
            local okID, rid = pcall(getRealmID)
            if (okID and not isSecretValue(rid) and type(rid) == "number" and rid > 0) then
                realm = "Realm-" .. tostring(math.floor(rid))
            end
        end
    end

    if (name and realm) then
        return name .. "-" .. realm, playerGUID, name, firstName, realm
    elseif (name) then
        return name, playerGUID, name, firstName, nil
    elseif (playerGUID) then
        return playerGUID, playerGUID, nil, nil, nil
    end
    return nil, nil, nil, nil, nil
end

---@class TacoTipGearLevelInfo
---@field level integer
---@field title string
---@field tierColorHex string
---@field score number
---@field step integer
---@field nextThreshold number
---@field currentFloor number
---@field progress number
---@field percent integer
---@field remaining number

---@class TacoTipTrophyDefinition
---@field id string
---@field name string
---@field desc string?
---@field icon (number|string)?

---@class TacoTipProgressionSnapshot
---@field link string?
---@field gs number?
---@field ilvl number?
---@field totalGS number?
---@field avgILvl number?
---@field time number?
---@field level integer?
---@field title string?
---@field tierColorHex string?
---@field slotName string?
---@field newLink string?
---@field deltaGS number?
---@field equippedCount integer?
---@field totalSlots integer?

---@class TacoTipProgressionRecord
---@field charKey string?
---@field charGUID string?
---@field currentScore number
---@field peakScore number
---@field peakDate number
---@field currentLevel integer
---@field peakLevel integer?
---@field avgItemLevel number?
---@field snapshots table<integer, table>
---@field history table[]
---@field timeline table[]
---@field trophies table<string, { unlockedAt: number, score: number, level: integer }>
---@field equippedCount integer?
---@field totalSlots integer?

---@return integer
function TT:GetGearLevelStepSize()
    if (CI and CI.IsRetail and CI:IsRetail()) then
        return 150
    elseif (CI and CI.IsWotlk and CI:IsWotlk()) then
        return 100
    elseif (CI and CI.IsTBC and CI:IsTBC()) then
        return 60
    else
        return 25
    end
end

---@param score number?
---@return TacoTipGearLevelInfo
function TT:GetGearLevelInfo(score)
    score = (type(score) == "number" and score > 0) and score or 0
    local step = TT:GetGearLevelStepSize()
    local level = math.floor(score / step) + 1
    local currentFloor = (level - 1) * step
    local nextThreshold = level * step
    local progressInLevel = score - currentFloor
    local percent = math.min(100, math.max(0, math.floor((progressInLevel / step) * 100 + 0.5)))
    local remaining = math.max(0, nextThreshold - score)

    local title, tierColorHex
    if (level <= 5) then
        title = "Novice"
        tierColorHex = "FFFFFFFF"
    elseif (level <= 10) then
        title = "Apprentice"
        tierColorHex = "FF1EFF00"
    elseif (level <= 15) then
        title = "Scout"
        tierColorHex = "FF1EFF00"
    elseif (level <= 20) then
        title = "Adventurer"
        tierColorHex = "FF0070DD"
    elseif (level <= 25) then
        title = "Veteran"
        tierColorHex = "FF0070DD"
    elseif (level <= 30) then
        title = "Gladiator"
        tierColorHex = "FFA335EE"
    elseif (level <= 35) then
        title = "Champion"
        tierColorHex = "FFA335EE"
    elseif (level <= 40) then
        title = "Hero of the Realm"
        tierColorHex = "FFA335EE"
    elseif (level <= 45) then
        title = "Conqueror"
        tierColorHex = "FFFF8000"
    elseif (level <= 50) then
        title = "Warlord"
        tierColorHex = "FFFF8000"
    elseif (level <= 55) then
        title = "Grand Champion"
        tierColorHex = "FFE6CC80"
    else
        title = "Immortal Legend"
        tierColorHex = "FFFFD100"
    end

    return {
        level = level,
        title = title,
        tierColorHex = tierColorHex,
        score = score,
        step = step,
        nextThreshold = nextThreshold,
        currentFloor = currentFloor,
        progress = progressInLevel,
        percent = percent,
        remaining = remaining,
    }
end

---@return TacoTipTrophyDefinition[]
function TT:GetTrophyDefinitions()
    return TROPHY_DEFINITIONS
end

---@param link string?
---@return string?
local function extractItemSignatureFromLink(link)
    if (type(link) ~= "string" or isSecretValue(link) or link == "") then
        return nil
    end
    return link:match("item:(%d+:%d*:%d*:%d*:%d*:%d*:%-?%d*)") or link:match("item:(%d+)")
end

---@param rec table?
---@return boolean
local function matchesPlayerEquippedSnapshot(rec)
    if (not rec or type(rec) ~= "table" or type(rec.snapshots) ~= "table") then
        return false
    end
    local getLink = rawget(_G, "GetInventoryItemLink") --[[@as function?]]
    if (type(getLink) ~= "function") then
        return false
    end
    local totalSnapSlots = 0
    local matchedSlots = 0
    local distinctMatched = 0
    local seenMatchedSigs = {}
    for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
        local snap = rec.snapshots[slotID] --[[@as TacoTipProgressionSnapshot?]]
        local snapSig = type(snap) == "table" and extractItemSignatureFromLink(snap.link) or nil
        if (snapSig) then
            totalSnapSlots = totalSnapSlots + 1
            local ok, liveLink = pcall(getLink, "player", slotID)
            local liveSig = ok and extractItemSignatureFromLink(liveLink) or nil
            if (liveSig and liveSig == snapSig) then
                matchedSlots = matchedSlots + 1
                if (not seenMatchedSigs[liveSig]) then
                    seenMatchedSigs[liveSig] = true
                    distinctMatched = distinctMatched + 1
                end
            end
        end
    end
    -- Require at least 2 matching slots, at least 2 DISTINCT matching item signatures
    -- (itemID:enchant:gems:suffix, ignoring linkLevel/specID), and at least half of
    -- snapped slots so level/spec link changes still match without colliding across variants.
    return totalSnapSlots >= 2 and matchedSlots >= 2 and distinctMatched >= 2 and (matchedSlots * 2) >= totalSnapSlots
end

---@param t table?
---@return boolean
local function tableHasAnyEntry(t)
    if (type(t) ~= "table") then
        return false
    end
    for _ in pairs(t --[[@as table<TacoTipValue, TacoTipValue>]]) do
        return true
    end
    return false
end

---@param rec table?
---@return boolean
local function isEmptyPlaceholderProgression(rec)
    if (type(rec) ~= "table") then
        return false
    end
    if ((rec.currentScore or 0) > 0 or (rec.peakScore or 0) > 0) then
        return false
    end
    if (type(rec.history) == "table" and #rec.history > 0) then
        return false
    end
    if (type(rec.timeline) == "table" and #rec.timeline > 0) then
        return false
    end
    if (tableHasAnyEntry(rec.trophies) or tableHasAnyEntry(rec.snapshots)) then
        return false
    end
    return true
end

---@return TacoTipProgressionRecord rec, string? charKey
function TT:GetPlayerProgression()
    if (not TacoTipConfig) then
        TacoTipConfig = {}
    end
    if (type(TacoTipConfig.progression) ~= "table") then
        TacoTipConfig.progression = {}
    end
    local key, playerGUID, playerName, firstName, realm = getProgressionCharKey()
    if (not key) then
        return {
            currentScore = 0,
            peakScore = 0,
            peakDate = 0,
            currentLevel = 1,
            snapshots = {},
            history = {},
            timeline = {},
            trophies = {},
        }, nil
    end
    local prog = TacoTipConfig.progression --[[@as table<string, TacoTipProgressionRecord>]]
    local rec = prog[key] --[[@as TacoTipProgressionRecord?]]
    local canMigrate = (type(rec) ~= "table")
        or (isEmptyPlaceholderProgression(rec)
            and ((rec --[[@as TacoTipProgressionRecord]]).charGUID == nil or (playerGUID ~= nil and safeEquals((rec --[[@as TacoTipProgressionRecord]]).charGUID, playerGUID))))
    if (canMigrate) then
        ---@type table?
        local migrated = nil
        -- 1. Migrate same-character transient fallback keys (GUID, full name, or pre-surname firstName).
        if (playerGUID and playerGUID ~= key and type(prog[playerGUID]) == "table") then
            migrated = prog[playerGUID]
            prog[key] = migrated
            prog[playerGUID] = nil
        elseif (playerName and playerName ~= key and type(prog[playerName]) == "table") then
            local candidate = prog[playerName] --[[@as TacoTipProgressionRecord]]
            local guidMatch = (playerGUID and candidate.charGUID and safeEquals(candidate.charGUID, playerGUID))
            if (guidMatch or (candidate.charGUID == nil and matchesPlayerEquippedSnapshot(candidate))) then
                migrated = candidate
                prog[key] = migrated
                prog[playerName] = nil
            end
        end
        if (type(migrated) ~= "table" and firstName and firstName ~= key and firstName ~= playerName) then
            -- Forever two-name migration: only adopt a pre-surname firstName[-realm] record
            -- if GUID or gear proves ownership, so "Thrall Frostwolf" never steals
            -- "Thrall Doomhammer"'s progression.
            local firstRealmKey = (type(realm) == "string" and realm ~= "") and (firstName .. "-" .. realm) or nil
            if (firstRealmKey and firstRealmKey ~= key and firstRealmKey ~= playerName
                    and type(prog[firstRealmKey]) == "table") then
                local candidate = prog[firstRealmKey]
                local guidMatch = (playerGUID and candidate.charGUID and safeEquals(candidate.charGUID, playerGUID))
                if (guidMatch or (candidate.charGUID == nil and matchesPlayerEquippedSnapshot(candidate))) then
                    migrated = candidate
                    prog[key] = migrated
                    prog[firstRealmKey] = nil
                end
            end
            if (type(migrated) ~= "table" and type(prog[firstName]) == "table") then
                local candidate = prog[firstName]
                local guidMatch = (playerGUID and candidate.charGUID and safeEquals(candidate.charGUID, playerGUID))
                if (guidMatch or (candidate.charGUID == nil and matchesPlayerEquippedSnapshot(candidate))) then
                    migrated = candidate
                    prog[key] = migrated
                    prog[firstName] = nil
                end
            end
        end
        -- 2. Migrate legacy "Default-Character" only when GUID matches, or (with no known charGUID)
        -- when equipped gear strongly matches. Never override a known non-matching charGUID.
        if (type(migrated) ~= "table" and type(prog["Default-Character"]) == "table") then
            local legacy = prog["Default-Character"]
            local guidMatch = (playerGUID and legacy.charGUID and safeEquals(legacy.charGUID, playerGUID))
            if (guidMatch or (legacy.charGUID == nil and matchesPlayerEquippedSnapshot(legacy))) then
                migrated = legacy
                prog[key] = migrated
                prog["Default-Character"] = nil
            end
        end
        if (type(migrated) == "table") then
            rec = migrated
        end
    end
    if (type(rec) ~= "table") then
        rec = {
            currentScore = 0,
            peakScore = 0,
            peakDate = 0,
            currentLevel = 1,
            snapshots = {},
            history = {},
            timeline = {},
            trophies = {},
        }
        prog[key] = rec
    end
    ---@cast rec TacoTipProgressionRecord
    rec.charKey = key
    if (playerGUID) then
        rec.charGUID = playerGUID
    end
    if (type(rec.snapshots) ~= "table") then rec.snapshots = {} end
    if (type(rec.history) ~= "table") then rec.history = {} end
    if (type(rec.timeline) ~= "table") then rec.timeline = {} end
    if (type(rec.trophies) ~= "table") then rec.trophies = {} end
    return rec, key
end

---@param currentScore number?
---@param peakScore number?
---@return number cap, number bracketSize, number baseCap
function TT:GetGearScoreProgressCap(currentScore, peakScore)
    local gs = (TT_GS or rawget(_G, "GearScore")) --[[@as TacoTipGearScore?]]
    local bracketSize = ((gs and type(gs.BRACKET_SIZE) == "number" and gs.BRACKET_SIZE > 0) and gs.BRACKET_SIZE or nil) --[[@as number?]]
    if (not bracketSize) then
        if (CI and CI.IsTBC and CI:IsTBC()) then
            bracketSize = 400
        elseif (CI and ((CI.IsWotlk and CI:IsWotlk()) or (CI.IsRetail and CI:IsRetail()))) then
            bracketSize = 1000
        else
            bracketSize = 200
        end
    end
    local baseCap = (gs and type(gs.MAX_SCORE) == "number" and gs.MAX_SCORE > 0)
        and gs.MAX_SCORE or (bracketSize * 7)
    local topObserved = math.max(tonumber(currentScore) or 0, tonumber(peakScore) or 0)
    local cap = baseCap
    if (topObserved > cap) then
        cap = math.ceil(topObserved / bracketSize) * bracketSize
    end
    return cap, bracketSize, baseCap
end

---@param maxPins integer?
---@return table[] filtered, number cap
function TT:GetProgressionBarSnapshots(maxPins)
    maxPins = maxPins or 18
    local rec = TT:GetPlayerProgression()
    local timeline = rec.timeline
    local history = rec.history
    local cap = TT:GetGearScoreProgressCap(rec.currentScore, rec.peakScore)
    local candidates = {}

    if (type(timeline) == "table" and #timeline > 0) then
        for i = 1, #timeline do
            local e = timeline[i]
            if (type(e) == "table" and (tonumber(e.totalGS) or 0) > 0) then
                candidates[#candidates + 1] = e
            end
        end
    elseif (type(history) == "table" and #history > 0) then
        -- Backfill timeline markers cleanly for characters with existing upgrade logs.
        for i = #history, 1, -1 do
            local h = history[i]
            if (type(h) == "table" and (tonumber(h.totalGS) or 0) > 0) then
                local info = TT:GetGearLevelInfo(h.totalGS)
                candidates[#candidates + 1] = {
                    time = h.time or 0,
                    totalGS = h.totalGS,
                    avgILvl = h.newILvl or rec.avgItemLevel or 0,
                    level = h.level or info.level,
                    title = info.title,
                    tierColorHex = info.tierColorHex,
                    slotName = h.slotName,
                    newLink = h.newLink,
                    deltaGS = h.deltaGS,
                    newGS = h.newGS,
                }
            end
        end
    end

    if (#candidates == 0) then
        return {}, cap
    end

    -- Deduplicate markers too close in GS (~2% of bar width) while preserving
    -- the earliest, highest peak, and latest progression milestones.
    local minGap = math.max(8, math.floor(cap * 0.02))
    local filtered = {}
    local peakIdx, peakVal = 1, tonumber(candidates[1].totalGS) or 0
    for i = 2, #candidates do
        local gsVal = tonumber(candidates[i].totalGS) or 0
        if (gsVal >= peakVal) then
            peakVal = gsVal
            peakIdx = i
        end
    end

    for i = 1, #candidates do
        local c = candidates[i] --[[@as TacoTipProgressionSnapshot]]
        local gsVal = tonumber(c.totalGS) or 0
        local keep = (i == 1 or i == #candidates or i == peakIdx)
        if (not keep) then
            keep = true
            for j = 1, #filtered do
                if (math.abs((tonumber(filtered[j].totalGS) or 0) - gsVal) < minGap) then
                    keep = false
                    break
                end
            end
        end
        if (keep) then
            filtered[#filtered + 1] = c
        end
    end

    if (#filtered > maxPins) then
        local thinned = {}
        local step = (#filtered - 1) / math.max(1, maxPins - 1)
        for p = 0, maxPins - 1 do
            local pick = math.min(#filtered, math.floor(1 + p * step + 0.5))
            if (thinned[#thinned] ~= filtered[pick]) then
                thinned[#thinned + 1] = filtered[pick]
            end
        end
        filtered = thinned
    end

    ---@param a table
    ---@param b table
    ---@return boolean
    table.sort(filtered, function(a, b)
        local ga, gb = tonumber(a.totalGS) or 0, tonumber(b.totalGS) or 0
        if (ga ~= gb) then return ga < gb end
        return (tonumber(a.time) or 0) < (tonumber(b.time) or 0)
    end)

    return filtered, cap
end

---@param rec TacoTipProgressionRecord
---@param currentScore number
---@param levelInfo TacoTipGearLevelInfo
---@param isSilent boolean?
---@return TacoTipTrophyDefinition[]
function TT:CheckTrophies(rec, currentScore, levelInfo, isSilent)
    local newlyUnlocked = {}
    local historyCount = #rec.history

    local isRetail = (CI and type(CI.IsRetail) == "function" and CI:IsRetail()) and true or false
    local mainHandSnap = rec.snapshots[16]
    local twoHandInMain = false
    if (mainHandSnap and type(mainHandSnap.link) == "string" and mainHandSnap.link ~= "") then
        local getInst = (_G.C_Item and _G.C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
        if (type(getInst) == "function") then
            ---@type boolean, integer?, string?, string?, string?
            local okInst, _, _, _, equipLoc = pcall(getInst, mainHandSnap.link)
            if (okInst and not isSecretValue(equipLoc)
                    and (equipLoc == "INVTYPE_2HWEAPON" or equipLoc == "INVTYPE_RANGED"
                        or equipLoc == "INVTYPE_RANGEDRIGHT")) then
                twoHandInMain = true
            end
        end
    end

    local offHandSnap = rec.snapshots[17]
    local offHandEmpty = (not offHandSnap or not offHandSnap.link or offHandSnap.link == "")
    local allSlotsFilled = true
    local allSlotsEpic = true
    for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
        local skipSlot = (slotID == 17 and twoHandInMain and offHandEmpty)
            or (slotID == 18 and isRetail)
        if (not skipSlot) then
            local snap = rec.snapshots[slotID]
            if (not snap or not snap.link or snap.link == "") then
                allSlotsFilled = false
                allSlotsEpic = false
            elseif (type(snap.rarity) ~= "number" or snap.rarity < 4) then
                allSlotsEpic = false
            end
        end
    end

    local checks = {
        first_steps = allSlotsFilled,
        level_10 = levelInfo.level >= 10,
        level_20 = levelInfo.level >= 20,
        level_30 = levelInfo.level >= 30,
        level_40 = levelInfo.level >= 40,
        level_50 = levelInfo.level >= 50,
        purple_reign = allSlotsEpic and allSlotsFilled,
        upgrade_hunter = historyCount >= 25,
        century_club = historyCount >= 100,
    }

    local now = (type(GetServerTime) == "function" and GetServerTime()) or time()
    for _, def in ipairs(TROPHY_DEFINITIONS) do
        local earned = checks[def.id]
        if (earned and not rec.trophies[def.id]) then
            rec.trophies[def.id] = {
                unlockedAt = now,
                score = currentScore,
                level = levelInfo.level,
            }
            if (not isSilent) then
                newlyUnlocked[#newlyUnlocked + 1] = def
            end
        end
    end

    return newlyUnlocked
end

---@param isSilent boolean?
---@param forceBaseline boolean?
---@return boolean
function TT:EvaluatePlayerEquipment(isSilent, forceBaseline)
    if (not TT_GS or type(TT_GS.GetScore) ~= "function") then
        return false
    end

    local rec, charKey = TT:GetPlayerProgression()
    if (not charKey) then
        return false
    end
    ---@type number?, number?
    local rawScore, rawILvl = TT_GS:GetScore("player")
    local currentScore = tonumber(rawScore) or 0
    local avgILvl = tonumber(rawILvl) or 0
    if (currentScore <= 0) then
        return false
    end

    local levelInfo = TT:GetGearLevelInfo(currentScore)
    local previousLevel = rec.currentLevel or 1
    local previousPeakLevel = tonumber(rec.peakLevel) or 0
    if (previousPeakLevel <= 0 and (tonumber(rec.peakScore) or 0) > 0) then
        previousPeakLevel = TT:GetGearLevelInfo(rec.peakScore).level
    end
    if (previousPeakLevel <= 0) then
        previousPeakLevel = previousLevel
    end
    local now = (type(GetServerTime) == "function" and GetServerTime()) or time()

    local getLink = _G.GetInventoryItemLink
    -- Resolve C_Item.GetItemInfo first: bare _G.GetItemInfo is only installed
    -- by Blizzard_DeprecatedItemScript (absent on Forever and Retail), which
    -- previously left itemRarity = 1 and blocked the Purple Reign trophy there.
    local cItem = rawget(_G, "C_Item") --[[@as table?]]
    local rawGetItemInfo = rawget(_G, "GetItemInfo") --[[@as function?]]
    local getItemInfoFn = ((type(cItem) == "table" and type(cItem.GetItemInfo) == "function" and cItem.GetItemInfo)
        or (type(rawGetItemInfo) == "function" and rawGetItemInfo) or nil) --[[@as function?]]
    local getItemInstantFn = ((type(cItem) == "table" and type(cItem.GetItemInfoInstant) == "function" and cItem.GetItemInfoInstant)
        or (type(rawget(_G, "GetItemInfoInstant")) == "function" and rawget(_G, "GetItemInfoInstant")) or nil) --[[@as function?]]
    local isItemCachedByIDFn = (type(cItem) == "table" and type(cItem.IsItemDataCachedByID) == "function" and cItem.IsItemDataCachedByID
        or nil) --[[@as function?]]

    local chat = _G.DEFAULT_CHAT_FRAME
    local playSound = _G.PlaySound
    local soundKit = _G.SOUNDKIT

    local historyCountBefore = #rec.history
    local lastChangedSlotName, lastChangedLink, lastDeltaGS
    local hadUncachedSlot = false

    for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
        local link = nil ---@type string?
        if (type(getLink) == "function") then
            local okLink, rawLink = pcall(getLink, "player", slotID)
            if (okLink and not isSecretValue(rawLink)) then
                link = rawLink
            end
        end
        local oldSnap = rec.snapshots[slotID] --[[@as TacoTipProgressionSnapshot?]]
        local oldLink = (oldSnap and oldSnap.link) --[[@as string?]]
        local oldGSZero = (oldSnap and (tonumber(oldSnap.gs) or 0) == 0)

        local isChange = (link and not isSecretValue(link) and (not safeEquals(link, oldLink) or oldGSZero))
        local isBaseline = (not isSilent and (forceBaseline or historyCountBefore == 0) and link and not isSecretValue(link))

        if (isChange or isBaseline) then
            local slotGS, slotILvl, itemRarity = 0, 0, 1 ---@type number, number, integer
            if (TT_GS.GetItemScore) then
                local gs, ilvl = TT_GS:GetItemScore(link) ---@type number?, number?
                slotGS = tonumber(gs) or 0
                slotILvl = tonumber(ilvl) or 0
            end
            local itemUncached = false
            if (slotGS == 0 and isItemCachedByIDFn and getItemInstantFn and type(link) == "string" and not isSecretValue(link)) then
                local okInst, itemID = pcall(getItemInstantFn, link)
                if (okInst and type(itemID) == "number" and itemID > 0) then
                    local okCached, cachedFlag = pcall(isItemCachedByIDFn, itemID)
                    if (okCached and cachedFlag == false) then
                        itemUncached = true
                    end
                end
            end
            if (itemUncached) then
                hadUncachedSlot = true
            else
                if (getItemInfoFn and type(link) == "string" and not isSecretValue(link)) then
                    ---@type boolean, string?, string?, integer?
                    local okInfo, _, _, r = pcall(getItemInfoFn, link)
                    if (okInfo and not isSecretValue(r) and type(r) == "number") then
                        itemRarity = r
                    end
                end

                local oldGS = (oldSnap and not isBaseline) and oldSnap.gs or 0
                local oldILvl = (oldSnap and not isBaseline) and oldSnap.ilvl or 0
                if (isChange or isBaseline) then
                    lastChangedSlotName = GEAR_SLOT_NAMES[slotID] or ("Slot " .. slotID)
                    lastChangedLink = link
                    lastDeltaGS = (oldSnap and oldGS > 0 and not isBaseline) and (slotGS - oldGS) or slotGS
                end

                if (not isSilent and ((oldSnap and slotGS > oldGS) or (not oldSnap and slotGS > 0) or isBaseline)) then
                    local deltaGS = (oldSnap and oldGS > 0 and not isBaseline) and (slotGS - oldGS) or slotGS
                    local deltaILvl = (oldSnap and oldILvl > 0 and not isBaseline) and math.max(0, slotILvl - oldILvl) or
                        slotILvl
                    table.insert(rec.history, 1, {
                        time = now,
                        slotID = slotID,
                        slotName = GEAR_SLOT_NAMES[slotID] or ("Slot " .. slotID),
                        oldLink = (not isBaseline) and oldLink or nil,
                        newLink = link,
                        oldILvl = oldILvl,
                        newILvl = slotILvl,
                        oldGS = oldGS,
                        newGS = slotGS,
                        deltaGS = deltaGS,
                        deltaILvl = deltaILvl,
                        totalGS = currentScore,
                        level = levelInfo.level,
                    })

                    if (deltaGS >= 40 and not isBaseline and not rec.trophies["giant_leap"]) then
                        rec.trophies["giant_leap"] = {
                            unlockedAt = now,
                            score = currentScore,
                            level = levelInfo.level,
                        }
                        if (TacoTipConfig.progression_chat == true and chat and chat.AddMessage) then
                            chat:AddMessage(string.format(
                                "|cFFFFB81C[TacoTip]|r |cFFB4E634[Trophy] Achievement Unlocked:|r |cFFFFD100Giant Leap|r (+%d GearScore upgrade)!",
                                deltaGS))
                        end
                    end

                    local maxHist = TacoTipConfig.progression_history_cap or 500
                    while (#rec.history > maxHist) do
                        table.remove(rec.history)
                    end
                end

                rec.snapshots[slotID] = {
                    link = link,
                    gs = slotGS,
                    ilvl = slotILvl,
                    rarity = itemRarity,
                }
            end
        elseif (not link and oldLink and not isBaseline) then
            rec.snapshots[slotID] = nil
        end
    end

    if (not isSilent and #rec.history == 0) then
        for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
            local snap = rec.snapshots[slotID]
            if (snap and snap.link and (snap.gs or 0) > 0) then
                table.insert(rec.history, {
                    time = now,
                    slotID = slotID,
                    slotName = GEAR_SLOT_NAMES[slotID] or ("Slot " .. slotID),
                    oldLink = nil,
                    newLink = snap.link,
                    oldILvl = 0,
                    newILvl = snap.ilvl or 0,
                    oldGS = 0,
                    newGS = snap.gs or 0,
                    deltaGS = snap.gs or 0,
                    deltaILvl = snap.ilvl or 0,
                    totalGS = currentScore,
                    level = levelInfo.level,
                })
            end
        end
    end

    if (not hadUncachedSlot or currentScore >= (rec.currentScore or 0)) then
        rec.currentScore = currentScore
        rec.avgItemLevel = avgILvl
    end
    if (currentScore > (rec.peakScore or 0)) then
        rec.peakScore = currentScore
        rec.peakDate = now
    end

    local equippedCount, epicCount = 0, 0
    for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
        local snap = rec.snapshots[slotID] --[[@as TacoTipProgressionSnapshot?]]
        if (snap and snap.link and snap.link ~= "") then
            equippedCount = equippedCount + 1
            if (snap.rarity and snap.rarity >= 4) then
                epicCount = epicCount + 1
            end
        end
    end
    local prevTimeline = rec.timeline[#rec.timeline]
    if (not hadUncachedSlot and ((not prevTimeline) or forceBaseline or math.abs((prevTimeline.totalGS or 0) - currentScore) >= 1)) then
        rec.timeline[#rec.timeline + 1] = {
            time = now,
            totalGS = currentScore,
            avgILvl = avgILvl,
            level = levelInfo.level,
            title = levelInfo.title,
            tierColorHex = levelInfo.tierColorHex,
            equippedCount = equippedCount,
            totalSlots = #GEAR_SLOTS_ORDERED,
            epicCount = epicCount,
            slotName = lastChangedSlotName,
            newLink = lastChangedLink,
            deltaGS = lastDeltaGS,
        }
        local maxTimeline = 80
        while (#rec.timeline > maxTimeline) do
            table.remove(rec.timeline, 1)
        end
    end

    -- Level-up detection (high-water mark: only announce/play fanfare when reaching
    -- a strictly higher Gear Level than the character's all-time peak, so temporary
    -- gear swaps like Carrot on a Stick / riding sets never re-trigger LEVEL UP!)
    rec.currentLevel = levelInfo.level
    if (levelInfo.level > previousPeakLevel) then
        rec.peakLevel = levelInfo.level
        if (not isSilent and previousPeakLevel > 0) then
            if (TacoTipConfig.progression_chat == true and chat and chat.AddMessage) then
                chat:AddMessage(string.format(
                    "|cFFFFB81C[TacoTip]|r |cFFB4E634* LEVEL UP! *|r You reached |c%sGear Level %d: %s|r (|cFFFFD100%d GS|r)!",
                    levelInfo.tierColorHex or "FFFFD100",
                    levelInfo.level, levelInfo.title, currentScore))
            end
            if (TacoTipConfig.progression_sound ~= false and playSound) then
                if (soundKit and soundKit.UI_EPICLOOT_TOAST) then
                    pcall(playSound, soundKit.UI_EPICLOOT_TOAST)
                elseif (soundKit and soundKit.LEVEL_UP) then
                    pcall(playSound, soundKit.LEVEL_UP)
                else
                    pcall(playSound, 888)
                end
            end
        end
    elseif ((tonumber(rec.peakLevel) or 0) < previousPeakLevel) then
        rec.peakLevel = previousPeakLevel
    end

    local newlyUnlocked = TT:CheckTrophies(rec, currentScore, levelInfo, isSilent)
    if (not isSilent and #newlyUnlocked > 0 and TacoTipConfig.progression_chat == true) then
        for _, trophy in ipairs(newlyUnlocked) do
            if (chat and chat.AddMessage) then
                chat:AddMessage(string.format(
                    "|cFFFFB81C[TacoTip]|r |cFFB4E634[Trophy] Achievement Unlocked:|r |cFFFFD100%s|r - %s",
                    trophy.name, trophy.desc))
            end
        end
    end

    if (TT.RefreshProgressionDashboard) then
        TT:RefreshProgressionDashboard()
    end
    return not hadUncachedSlot
end

do
    local evalSeq = 0
    local pendingNonSilent = false
    local PROG_RETRY_DELAYS = { 0.5, 1.0, 2.0 }

    local function warmPlayerEquippedItems()
        local getLink = rawget(_G, "GetInventoryItemLink") --[[@as function?]]
        if (type(getLink) ~= "function") then return end
        local cItem = rawget(_G, "C_Item") --[[@as table?]]
        local getInst = ((type(cItem) == "table" and type(cItem.GetItemInfoInstant) == "function" and cItem.GetItemInfoInstant)
            or (type(rawget(_G, "GetItemInfoInstant")) == "function" and rawget(_G, "GetItemInfoInstant")) or nil) --[[@as function?]]
        local isCached = (type(cItem) == "table" and type(cItem.IsItemDataCachedByID) == "function" and cItem.IsItemDataCachedByID
            or nil) --[[@as function?]]
        local reqItem = (rawget(_G, "TacoTip_RequestItemDataThrottled")
            or (type(cItem) == "table" and type(cItem.RequestLoadItemDataByID) == "function" and cItem.RequestLoadItemDataByID)
            or nil) --[[@as function?]]
        if (type(getInst) ~= "function" or type(reqItem) ~= "function") then return end

        for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
            local okL, link = pcall(getLink, "player", slotID)
            if (okL and type(link) == "string" and not isSecretValue(link) and link ~= "") then
                local okI, itemID = pcall(getInst, link)
                if (okI and type(itemID) == "number" and itemID > 0) then
                    local needWarm = true
                    if (isCached) then
                        local okC, cachedFlag = pcall(isCached, itemID)
                        if (okC and cachedFlag == true) then
                            needWarm = false
                        end
                    end
                    if (needWarm) then
                        pcall(reqItem, itemID)
                    end
                end
            end
        end
    end

    ---@param expectedSeq integer
    ---@param retryIndex integer
    ---@param effectiveSilent boolean
    local function runScheduledEvaluation(expectedSeq, retryIndex, effectiveSilent)
        if (expectedSeq ~= evalSeq) then
            return
        end
        local done = TT:EvaluatePlayerEquipment(effectiveSilent)
        if (done) then
            pendingNonSilent = false
            return
        end
        local nextIdx = retryIndex + 1
        local delay = PROG_RETRY_DELAYS[nextIdx]
        local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
        if (delay and type(cTimer) == "table" and type(cTimer.After) == "function") then
            warmPlayerEquippedItems()
            pcall(cTimer.After, delay, function()
                runScheduledEvaluation(expectedSeq, nextIdx, effectiveSilent)
            end)
        else
            pendingNonSilent = false
        end
    end

    ---@param isSilent boolean?
    function TT:SchedulePlayerEquipmentEvaluation(isSilent)
        if (not isSilent) then
            pendingNonSilent = true
        end
        local effectiveSilent = not pendingNonSilent
        evalSeq = evalSeq + 1
        local mySeq = evalSeq
        local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
        if (type(cTimer) == "table" and type(cTimer.After) == "function") then
            local delay = effectiveSilent and 0.15 or 0.35
            pcall(cTimer.After, delay, function()
                runScheduledEvaluation(mySeq, 0, effectiveSilent)
            end)
        else
            runScheduledEvaluation(mySeq, 0, effectiveSilent)
        end
    end
end

---@return nil
function TT:ClearPlayerProgression()
    local rec, _ = TT:GetPlayerProgression()
    rec.history = {}
    rec.timeline = {}
    rec.trophies = {}
    rec.peakScore = rec.currentScore or 0
    rec.peakLevel = rec.currentLevel or 0
    rec.peakDate = (type(GetServerTime) == "function" and GetServerTime()) or time()
    TT:EvaluatePlayerEquipment(true)
end

---@return string
function TT:ExportProgressionReport()
    local rec, key = TT:GetPlayerProgression()
    local info = TT:GetGearLevelInfo(rec.currentScore or 0)
    local lines = {}
    lines[#lines + 1] = string.format("# TacoTip Progression Report — %s", tostring(key))
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("- **Gear Level:** Level %d (%s)", info.level, info.title)
    lines[#lines + 1] = string.format("- **Current GearScore:** %d", info.score)
    lines[#lines + 1] = string.format("- **All-Time Peak GearScore:** %d", rec.peakScore or info.score)
    lines[#lines + 1] = string.format("- **Average Item Level:** %d", math.floor(rec.avgItemLevel or 0))
    lines[#lines + 1] = string.format("- **Total Upgrades Recorded:** %d", #rec.history)

    local unlockedCount = 0
    for _ in pairs(rec.trophies) do unlockedCount = unlockedCount + 1 end
    lines[#lines + 1] = string.format("- **Trophies Unlocked:** %d / %d", unlockedCount, #TROPHY_DEFINITIONS)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "### Unlocked Achievements"
    for _, def in ipairs(TROPHY_DEFINITIONS) do
        local tr = rec.trophies[def.id]
        if (tr) then
            lines[#lines + 1] = string.format("- [x] **%s** — %s", def.name, def.desc)
        else
            lines[#lines + 1] = string.format("- [ ] **%s** — %s", def.name, def.desc)
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "### Recent Equipment Upgrades"
    local count = math.min(10, #rec.history)
    if (count == 0) then
        lines[#lines + 1] = "_No upgrades recorded yet._"
    else
        for i = 1, count do
            local h = rec.history[i]
            lines[#lines + 1] = string.format("%d. **%s** (%s) -> +%d GS (iLvl %d -> %d)",
                i, h.slotName, h.newLink or "Unknown", h.deltaGS, h.oldILvl or 0, h.newILvl or 0)
        end
    end
    lines[#lines + 1] = ""
    return table.concat(lines, "\n")
end
