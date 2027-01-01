local _, namespace = ...

if type(namespace) ~= "table" then
    return
end

local RankDB = {}
namespace.RankDB = RankDB
local Core = namespace.Core

local type, tonumber, tostring, ipairs, next = type, tonumber, tostring, ipairs, next
local tconcat, tsort = table.concat, table.sort
local sfind, ssub, sgsub, smatch, slower = string.find, string.sub, string.gsub, string.match, string.lower
local mfloor, mmax = math.floor, math.max

local CLASS_TOKEN_BY_ID = {
    [1] = "WARRIOR",
    [2] = "PALADIN",
    [3] = "HUNTER",
    [4] = "ROGUE",
    [5] = "PRIEST",
    [6] = "DEATHKNIGHT",
    [7] = "SHAMAN",
    [8] = "MAGE",
    [9] = "WARLOCK",
    [10] = "MONK",
    [11] = "DRUID",
    [12] = "DEMONHUNTER",
    [13] = "EVOKER",
}
local CLASS_ID_BY_TOKEN = {}
for id, tok in pairs(CLASS_TOKEN_BY_ID) do
    CLASS_ID_BY_TOKEN[tok] = id
end

-- 100000 players per realm, measured rather than guessed.
--
-- A stored record serialises to ~276 bytes as WoW writes SavedVariables (Lua
-- table source, so every key name, quote and comma counts). Even more
-- critically, WoW runs Lua 5.1, where any single compiled chunk has a hard
-- limit of 262,143 unique constants (strings + numbers). Storing 65k–75k+
-- players as nested Lua tables exceeds 262,143 unique constants, causing Lua 5.1
-- to fail on login with "constant table overflow".
--
-- To keep full 100,000-player capacity without hitting Lua 5.1's constant
-- table ceiling, RankDB.PackForSave() serializes `ranks` and `gear` into
-- 200-row tab/newline-delimited string chunks (`ranksPacked` / `gearPacked`)
-- on PLAYER_LOGOUT, and RankDB.UnpackOnLoad() unpacks them back into live
-- tables at login (or lazily on first access). This reduces 100,000 rank rows +
-- 15,000 gear rows to ~575 string constants (~0.2% of the Lua 5.1 limit).
--
--      5000 records ->  1.3 MB   (the old cap)
--     20000 records ->  5.3 MB   (the previous cap)
--     30000 records ->  7.9 MB   (v1.4.1 cap)
--     50000 records -> 13.2 MB   (v1.4.2 cap)
--    100000 records -> 26.4 MB   (this cap, plain) / ~8 MB (packed)
local MAX_CAPACITY = 100000
local MAX_AGE_DAYS = 30
local MAX_AGE_SECONDS = MAX_AGE_DAYS * 24 * 3600 -- 30 days
local MAX_GEARSCORE = 15000
local MAX_ILVL = 1500
local PACK_FORMAT_VERSION = 1
local PACK_CHUNK_SIZE = 200

RankDB.MAX_CAPACITY = MAX_CAPACITY
RankDB.MAX_AGE_DAYS = MAX_AGE_DAYS
RankDB.MAX_AGE_SECONDS = MAX_AGE_SECONDS
RankDB.PACK_FORMAT_VERSION = PACK_FORMAT_VERSION
RankDB.PACK_CHUNK_SIZE = PACK_CHUNK_SIZE

-- Stage 4: bounded persisted gear (storage-expansion §6.2 Stage 4, §2.2).
--
-- TacoTipExtrasDB.gear = { [realmKey] = { [guid] = { t = <server-time>,
-- ids = "1=123,5=456" } } } -- the sparse §2.2 run, ascending REQUIRED_SLOTS
-- order, empty slots omitted. Created lazily (absent = no gear; nothing
-- migrates, nothing rewrites). Cap: 15,000 entries realm-scoped + the same
-- 30-day age prune as ranks (~2.25 MiB at ~150 bytes/row). No heap: a 15,000-row
-- table needs no amortized machinery, so eviction counts its pairs once per
-- prune pass (O(15k) at login, not O(100k) per insert) and never threads through
-- entryCount/oldestHeap -- coupling two lifecycles with different caps would
-- break the visible-set invariant the Stage-2 checks pin. The owner's own guid
-- is exempt from COUNT eviction (re-persisted on every own scan) but not from
-- the age prune.
RankDB.GEAR_MAX_ENTRIES = 15000

-- The wire/panel slot set. Same members and order as Scanner.REQUIRED_SLOTS
-- (shirt 4 and tabard 19 excluded, matching the scorer input); a parity check
-- pins the two lists together, and RankSync prefers the Scanner export when
-- it is loaded, falling back to this copy when it is not.
RankDB.GEAR_SLOTS = {
    1, 2, 3, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18,
}

---@class TacoTipExtrasSortedIndex
---@field all TacoTipExtrasRankRecord[]
---@field alliance TacoTipExtrasRankRecord[]
---@field horde TacoTipExtrasRankRecord[]
---@field byClass table<string, TacoTipExtrasRankRecord[]>
---@field total integer

---@class TacoTipExtrasRankLookups
---@field overall table<string, integer>
---@field faction table<string, integer>
---@field class table<string, integer>

---@type table<string, boolean>
local dirtyFlags = {}
---@type table<string, integer>
local dirtyCount = {}
---@type table<string, boolean>
local dirtyRebuildScheduled = {}
---@type table<string, TacoTipExtrasSortedIndex>
local cachedIndices = {}
---@type table<string, TacoTipExtrasRankLookups>
local cachedLookups = {}
local MAX_CACHED_INDEX_REALMS = 2
local LARGE_REALM_THRESHOLD = 500
local LAZY_REBUILD_DIRTY_BATCH = 64
---@type string[]
local realmIndexOrder = {}

---@class TacoTipExtrasMinHeap
---@field ts number[]
---@field guid string[]
---@field n integer

---@param realmKey string
local function removeRealmIndexOrder(realmKey)
    for i = 1, #realmIndexOrder do
        if realmIndexOrder[i] == realmKey then
            table.remove(realmIndexOrder, i)
            return
        end
    end
end

---@param realmKey string
local function touchRealmIndexCache(realmKey)
    removeRealmIndexOrder(realmKey)
    realmIndexOrder[#realmIndexOrder + 1] = realmKey
    while #realmIndexOrder > MAX_CACHED_INDEX_REALMS do
        local evictedRealm = table.remove(realmIndexOrder, 1)
        if evictedRealm and evictedRealm ~= realmKey then
            cachedIndices[evictedRealm] = nil
            cachedLookups[evictedRealm] = nil
            dirtyFlags[evictedRealm] = true
        end
    end
end

-- Amortized capacity bookkeeping (storage-expansion audit §6.2 Stage 2 item 2).
--
-- The per-insert enforcement this replaces walked the whole realm table with a
-- pairs() scan plus a defensive table.sort on EVERY store, to answer one
-- question it could have remembered: which rows are oldest when the cap is
-- crossed. Measured on a full 30000-row table that scan made each store pay
-- ~21.5 ms. The replacement keeps the identical caller contract -- age
-- pruning stays in PruneStaleRecords, the visible set never exceeds
-- MAX_CAPACITY, evictions always take the oldest timestamp first -- while
-- paying O(log n) per store for two per-realm structures:
--
--   * entryCount[realmKey] -- the exact row count, seeded once per session
--     with a single pairs() count and then maintained: +1 on a new guid,
--     -1 on every eviction, and rewritten by the functions that remove rows
--     wholesale (PruneStaleRecords, PurgeDatabase, the realm deletions here
--     in PruneAllRealms).
--   * oldestHeap[realmKey] -- a lazy binary min-heap of {ts, guid} pairs,
--     ordered oldest-timestamp-first with the guid as a stable tiebreak,
--     heapified the first time a realm needs an eviction in this session and
--     kept maintained from then on. A settlement that never nears the cap --
--     the overwhelming majority -- never builds the heap at all.
--
-- A replace (same guid, non-decreasing timestamp) never shrinks the visible
-- set and never makes a row older, so a heap entry only has to be checked
-- against the live row when it is popped ("stale entry" handling below).
local entryCount = {}
---@type table<string, TacoTipExtrasMinHeap>
local oldestHeap = {}

-- Drop every trace of one realm's bookkeeping. Called whenever the realm
-- table is emptied wholesale or the realm key itself is deleted; the next
-- store into that realm re-seeds a correct count from the table it finds.
---@param realmKey string
local function forgetRowBookkeeping(realmKey)
    entryCount[realmKey] = nil
    oldestHeap[realmKey] = nil
end

-- Delete one realm key AND forget every cache side it ever built. The dirty
-- flag goes with it: there is nothing left for an index rebuild to see.
---@type table<string, table<string, string[]>>
local nameIndex = {}

---@param realmKey string
---@param guid string
---@param name string?
local function indexRankName(realmKey, guid, name)
    local idx = nameIndex[realmKey]
    if not idx or type(name) ~= "string" or name == "" or name == "Unknown" then
        return
    end
    local norm = slower(name)
    local list = idx[norm]
    if not list then
        idx[norm] = { guid }
        return
    end
    for i = 1, #list do
        if list[i] == guid then
            return
        end
    end
    list[#list + 1] = guid
end

---@param realmKey string
local function forgetRealm(realmKey)
    dirtyFlags[realmKey] = nil
    dirtyCount[realmKey] = nil
    dirtyRebuildScheduled[realmKey] = nil
    cachedIndices[realmKey] = nil
    cachedLookups[realmKey] = nil
    nameIndex[realmKey] = nil
    removeRealmIndexOrder(realmKey)
    forgetRowBookkeeping(realmKey)
end

-- Parallel-array binary min-heap ({ ts = {}, guid = {}, n = 0 }) to avoid
-- allocating up to 22,000 { ts, guid } wrapper tables per realm.
---@param heap TacoTipExtrasMinHeap
---@param i integer
---@param j integer
---@return boolean
local function heapLess(heap, i, j)
    local aTs, bTs = heap.ts[i], heap.ts[j]
    if aTs ~= bTs then
        return aTs < bTs
    end
    return heap.guid[i] < heap.guid[j]
end

---@param heap TacoTipExtrasMinHeap
---@param i integer
---@param j integer
local function heapSwap(heap, i, j)
    heap.ts[i], heap.ts[j] = heap.ts[j], heap.ts[i]
    heap.guid[i], heap.guid[j] = heap.guid[j], heap.guid[i]
end

---@param heap TacoTipExtrasMinHeap
---@param ts number
---@param guid string
local function heapPush(heap, ts, guid)
    local n = heap.n + 1
    heap.n = n
    heap.ts[n] = ts
    heap.guid[n] = guid
    local index = n
    while index > 1 do
        local parent = math.floor(index / 2)
        if heapLess(heap, index, parent) then
            heapSwap(heap, index, parent)
            index = parent
        else
            break
        end
    end
end

---@param heap TacoTipExtrasMinHeap
---@param index integer
local function heapDown(heap, index)
    local size = heap.n
    while true do
        local child = index * 2
        if child > size then
            break
        end
        if child + 1 <= size and heapLess(heap, child + 1, child) then
            child = child + 1
        end
        if heapLess(heap, child, index) then
            heapSwap(heap, index, child)
            index = child
        else
            break
        end
    end
end

---@param heap TacoTipExtrasMinHeap
---@return number, string
local function heapPop(heap)
    local last = heap.n
    local oldestTs = heap.ts[1]
    local oldestGuid = heap.guid[1]
    if last > 1 then
        heap.ts[1] = heap.ts[last]
        heap.guid[1] = heap.guid[last]
    end
    heap.ts[last] = nil
    heap.guid[last] = nil
    heap.n = last - 1
    if last - 1 > 1 then
        heapDown(heap, 1)
    end
    return oldestTs, oldestGuid
end

-- Build the heap from the live rows: one pairs() walk, at most once per
-- session per realm plus once after each wholesale removal. Every key gets
-- exactly one candidate, so the loop below cannot run away on it.
---@param realmKey string
---@param db table<string, any>
---@return TacoTipExtrasMinHeap
local function ensureOldestHeap(realmKey, db)
    local heap = oldestHeap[realmKey]
    if heap then
        return heap
    end
    local tsArr, guidArr = {}, {}
    local n = 0
    for guid, entry in pairs(db --[[@as table<string, TacoTipExtrasRankRecord?>]]) do
        n = n + 1
        tsArr[n] = (type(entry) == "table" and tonumber(entry.timestamp) or 0)
        guidArr[n] = guid
    end
    heap = { ts = tsArr, guid = guidArr, n = n }
    for i = math.floor(n / 2), 1, -1 do
        heapDown(heap, i)
    end
    oldestHeap[realmKey] = heap
    return heap
end

---@type string?
local lastForeverRealmKey = nil
-- Session memo for the default (nil/empty realm) realm key. Resolving it costs
-- up to three pcall'd client reads plus a string concatenation, and it runs on
-- every RankDB.GetRecord/GetDB call (per tooltip render-gate tick, per hover
-- fallback, per seed entry). Cleared by RankDB.ResetRealmKeyCache() when the
-- realm identity is known to have changed (relog or harness swap).
---@type string?
local cachedDefaultRealmKey = nil
local function resetRealmKeyCache()
    cachedDefaultRealmKey = nil
    lastForeverRealmKey = nil
end

-- Safe unit-GUID boundary helper for this module (mirrors LibForeverInspector.safeUnitGUID
-- so UnitGUID("player") never leaks a secret token or raises into callers).
---@param unit string?
---@return string?
local function safeUnitGUID(unit)
    local uGUID = rawget(_G, "UnitGUID") --[[@as function?]]
    if type(uGUID) ~= "function" then
        return nil
    end
    local okG, gVal = pcall(uGUID, unit)
    if okG and not Core.IsSecretValue(gVal) and type(gVal) == "string" and gVal ~= "" then
        return gVal
    end
    return nil
end

local function isFutureSchema()
    return Core and type(Core.IsFutureDatabaseSchema) == "function" and Core.IsFutureDatabaseSchema() == true
end

---@return integer
local function safeServerTime()
    local fn = rawget(_G, "GetServerTime") --[[@as function?]]
    if type(fn) == "function" then
        local ok, t = pcall(fn)
        if ok and not Core.IsSecretValue(t) and type(t) == "number" and t > 0 then
            return math.floor(t)
        end
    end
    return 0
end

local realmKeyFromShard = false

---@param needGUID boolean?
---@return string, string?
local function getForeverFallbackRealmKey(needGUID)
    if not (type(Core.IsForeverClient) == "function" and Core.IsForeverClient()) then
        return "DefaultRealm", nil
    end
    ---@type string?
    local myGUID = nil
    if needGUID ~= false then
        myGUID = safeUnitGUID("player")
    end
    local getRealmID = rawget(_G, "GetRealmID") --[[@as function?]]
    if type(getRealmID) == "function" then
        local okID, id = pcall(getRealmID)
        if okID and not Core.IsSecretValue(id) and type(id) == "number" and id > 0 then
            realmKeyFromShard = false
            lastForeverRealmKey = "Realm-" .. tostring(math.floor(id))
            return lastForeverRealmKey, myGUID
        end
    end
    if not myGUID and needGUID == false and not lastForeverRealmKey then
        myGUID = safeUnitGUID("player")
    end
    if myGUID and not lastForeverRealmKey then
        local serverID = myGUID:match("^Player%-(%d+)%-")
        if serverID and serverID ~= "" then
            realmKeyFromShard = true
            lastForeverRealmKey = "Realm-" .. serverID
            return lastForeverRealmKey, myGUID
        end
    end
    if lastForeverRealmKey then
        return lastForeverRealmKey, myGUID
    end
    return "DefaultRealm", myGUID
end

---@param customRealm string?
---@return string
local function getRealmKey(customRealm)
    if not Core.IsSecretValue(customRealm) and type(customRealm) == "string" and customRealm ~= "" then
        return customRealm
    end
    if cachedDefaultRealmKey ~= nil then
        return cachedDefaultRealmKey
    end
    local getNorm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
    if type(getNorm) == "function" then
        local ok, r = pcall(getNorm)
        if ok and not Core.IsSecretValue(r) and type(r) == "string" and r ~= "" then
            cachedDefaultRealmKey = r
            return r
        end
    end
    local getRealm = rawget(_G, "GetRealmName") --[[@as function?]]
    if type(getRealm) == "function" then
        local ok, r = pcall(getRealm)
        if ok and not Core.IsSecretValue(r) and type(r) == "string" and r ~= "" then
            cachedDefaultRealmKey = r
            return r
        end
    end
    local fallbackKey = getForeverFallbackRealmKey(false)
    -- Never cache the transient "DefaultRealm" placeholder: it is returned
    -- when the client cannot resolve a realm identity yet, and caching it would
    -- pin the session to that key even after the real key becomes available.
    if type(fallbackKey) == "string" and fallbackKey ~= "" and fallbackKey ~= "DefaultRealm" then
        cachedDefaultRealmKey = fallbackKey
    end
    return fallbackKey
end

local gearEntryCount = {}
---@type table<string, TacoTipExtrasMinHeap>
local gearOldestHeap = {}

-- Drop every trace of one realm's gear bookkeeping. Called whenever the gear
-- table is emptied wholesale or the realm key itself is deleted; the next
-- store into that realm re-seeds a correct count from the table it finds.
---@param realmKey string
local function forgetGearBookkeeping(realmKey)
    gearEntryCount[realmKey] = nil
    gearOldestHeap[realmKey] = nil
end

---@param v TacoTipExtrasValue?
---@return number?
local function validNonNegativeNumber(v)
    if type(v) == "number" and not Core.IsSecretValue(v) and v == v and v ~= math.huge and v ~= -math.huge and v >= 0 then
        return v
    end
    return nil
end

---@param baseTbl table?
---@param extraTbl table?
---@return table?
local function mergeLegacySubTable(baseTbl, extraTbl)
    if type(extraTbl) ~= "table" then
        return baseTbl
    end
    if type(baseTbl) ~= "table" then
        return extraTbl
    end
    for k, v in pairs(extraTbl --[[@as table<string, TacoTipExtrasValue?>]]) do
        if baseTbl[k] == nil then
            baseTbl[k] = v
        end
    end
    return baseTbl
end

local RANK_MAX_FIELDS = {
    peakGs = true,
    peakIlvl = true,
    honorLevel = true,
    honorKills = true,
}

---@param run string?
---@return table<integer, string>
local function parseGearSlotPairs(run)
    local map = {}
    if type(run) ~= "string" or Core.IsSecretValue(run) or run == "" then
        return map
    end
    for pair in run:gmatch("[^,]+") do
        local slotText, valText = pair:match("^(%d+)=(.+)$")
        local slot = tonumber(slotText)
        if slot and valText and valText ~= "" and map[slot] == nil then
            map[slot] = valText
        end
    end
    return map
end

---@param map table<integer, string>
---@return string?
local function formatGearSlotPairs(map)
    local ordered = {}
    for _, slot in ipairs(RankDB.GEAR_SLOTS) do
        if map[slot] ~= nil then
            ordered[#ordered + 1] = slot .. "=" .. map[slot]
        end
    end
    if #ordered == 0 then
        return nil
    end
    return table.concat(ordered, ",")
end

---@param primaryRun string?
---@param secondaryRun string?
---@param allowSecondarySlot table<integer, boolean>
---@return string?
local function mergeGearExtraRun(primaryRun, secondaryRun, allowSecondarySlot)
    local pMap = parseGearSlotPairs(primaryRun)
    local sMap = parseGearSlotPairs(secondaryRun)
    local merged = {}
    for slot, val in pairs(sMap) do
        if allowSecondarySlot[slot] then
            merged[slot] = val
        end
    end
    for slot, val in pairs(pMap) do
        merged[slot] = val
    end
    return formatGearSlotPairs(merged)
end

---@param section string
---@param destRow table?
---@param legacyRow table?
---@return table?
local function mergeLegacyRow(section, destRow, legacyRow)
    if type(destRow) ~= "table" then
        return legacyRow
    end
    if type(legacyRow) ~= "table" then
        return destRow
    end
    local tsKey = (section == "ranks") and "timestamp" or "t"
    local destTs = validNonNegativeNumber(destRow[tsKey]) or 0
    local legacyTs = validNonNegativeNumber(legacyRow[tsKey]) or 0
    local primary, secondary
    if legacyTs > destTs then
        primary, secondary = legacyRow, destRow
    else
        primary, secondary = destRow, legacyRow
    end

    if section == "selfProfile" then
        primary.stats = mergeLegacySubTable(primary.stats, secondary.stats)
        primary.statNames = mergeLegacySubTable(primary.statNames, secondary.statNames)
        primary.derived = mergeLegacySubTable(primary.derived, secondary.derived)
        local maxTs = math.max(destTs, legacyTs)
        if maxTs > 0 then
            primary.t = maxTs
        elseif primary.t == nil then
            primary.t = secondary.t
        end
        return primary
    end

    if section == "gear" then
        local pIds = parseGearSlotPairs(primary.ids)
        local sIds = parseGearSlotPairs(secondary.ids)
        local mergedIds = {}
        local allowSecondaryExtra = {}
        for slot, itemVal in pairs(sIds) do
            mergedIds[slot] = itemVal
            if pIds[slot] == nil or pIds[slot] == itemVal then
                allowSecondaryExtra[slot] = true
            end
        end
        for slot, itemVal in pairs(pIds) do
            mergedIds[slot] = itemVal
        end
        local combinedIds = formatGearSlotPairs(mergedIds)
        if combinedIds then
            primary.ids = combinedIds
        end
        primary.ench = mergeGearExtraRun(primary.ench, secondary.ench, allowSecondaryExtra)
        primary.gems = mergeGearExtraRun(primary.gems, secondary.gems, allowSecondaryExtra)
        primary.ils = mergeGearExtraRun(primary.ils, secondary.ils, allowSecondaryExtra)
        primary.t = math.max(destTs, legacyTs)
        return primary
    end

    for field, val in pairs(secondary --[[@as table<string, TacoTipExtrasValue?>]]) do
        if section == "ranks" and RANK_MAX_FIELDS[field] then
            local pNum = validNonNegativeNumber(primary[field])
            local sNum = validNonNegativeNumber(val)
            if sNum and (not pNum or sNum > pNum) then
                primary[field] = sNum
            end
        elseif section == "ranks" and field == "firstSeen" then
            local pNum = validNonNegativeNumber(primary[field])
            local sNum = validNonNegativeNumber(val)
            if sNum and sNum > 0 and (not pNum or pNum <= 0 or sNum < pNum) then
                primary[field] = sNum
            end
        elseif primary[field] == nil then
            primary[field] = val
        elseif not Core.IsSecretValue(primary[field]) and type(primary[field]) == "string" and primary[field] == ""
            and not Core.IsSecretValue(val) and type(val) == "string" and val ~= "" then
            primary[field] = val
        end
    end
    return primary
end

local validatedSelfProfileGUIDs = {}

-- Migrate all entries from bucket["DefaultRealm"] into bucket[realmKey] on WoW Forever
-- and remove "DefaultRealm". On Forever, Blizzard shards one server across many
-- Player-<shardID>-... GUID prefixes (so filtering by GUID serverID would strand
-- 80-95% of players on the same server). Merging all entries also heals any
-- SavedVariables previously split between "DefaultRealm" and "Realm-<id>".
---@param root TacoTipExtrasSavedDB
---@param section string
---@param realmKey string
---@return boolean
local function migrateLegacyRealmSection(root, section, realmKey)
    local bucket = root[section] --[[@as table<string, table<string, TacoTipExtrasValue>>?]]
    if not bucket or type(bucket) ~= "table" then
        return false
    end
    local legacy = bucket["DefaultRealm"]
    if type(legacy) ~= "table" then
        return false
    end
    local dest = bucket[realmKey]
    if type(dest) ~= "table" or next(dest) == nil then
        bucket[realmKey] = legacy
        if section == "selfProfile" then
            for k in pairs(legacy) do
                validatedSelfProfileGUIDs[k] = nil
            end
        end
    else
        for k, v in pairs(legacy) do
            if dest[k] == nil then
                dest[k] = v
            else
                dest[k] = mergeLegacyRow(section, dest[k] --[[@as table?]], v --[[@as table?]])
            end
            if section == "selfProfile" then
                validatedSelfProfileGUIDs[k] = nil
            end
        end
    end
    bucket["DefaultRealm"] = nil
    return true
end

---@param root TacoTipExtrasSavedDB?
---@param realmKey string
local function migrateLegacyDefaultRealm(root, realmKey)
    if type(root) ~= "table" or not realmKey:match("^Realm%-%d+$") then
        return
    end
    local hasLegacyRanks = type(root["ranks"]) == "table" and type(root["ranks"]["DefaultRealm"]) == "table"
    local hasLegacyGear = type(root["gear"]) == "table" and type(root["gear"]["DefaultRealm"]) == "table"
    local hasLegacySelf = type(root["selfProfile"]) == "table" and type(root["selfProfile"]["DefaultRealm"]) == "table"
    if not hasLegacyRanks and not hasLegacyGear and not hasLegacySelf then
        return
    end
    local fallbackKey = getForeverFallbackRealmKey(false)
    if fallbackKey ~= realmKey then
        return
    end
    if hasLegacyRanks and migrateLegacyRealmSection(root, "ranks", realmKey) then
        forgetRealm(realmKey)
        forgetRealm("DefaultRealm")
    end
    if hasLegacyGear and migrateLegacyRealmSection(root, "gear", realmKey) then
        forgetGearBookkeeping(realmKey)
        forgetGearBookkeeping("DefaultRealm")
    end
    if hasLegacySelf then
        migrateLegacyRealmSection(root, "selfProfile", realmKey)
    end
end
---@type fun(root: table?)
local ensureUnpacked

---@param realm string?
---@return table<string, TacoTipExtrasRankRecord>, string
local function getDB(realm)
    local realmKey = getRealmKey(realm)
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        g["TacoTipExtrasDB"] = {}
    end
    local root = g["TacoTipExtrasDB"] --[[@as TacoTipExtrasSavedDB]]
    ensureUnpacked(root)
    if type(root.ranks) ~= "table" then
        root.ranks = {}
    end
    -- Runs even if root["ranks"][realmKey] was already created while UnitGUID("player")
    -- was temporarily unavailable.
    migrateLegacyDefaultRealm(root, realmKey)
    local ranks = root.ranks --[[@as table<string, table<string, TacoTipExtrasRankRecord>>]]
    if type(ranks[realmKey]) ~= "table" then
        ranks[realmKey] = {}
    end
    return ranks[realmKey], realmKey
end

local metaTouchedThisSession = {}

---@return integer?, string?, integer?, string?, string?
local function safeClientMetaValues()
    local g = _G
    ---@type integer?, string?, integer?, string?, string?
    local region, regionName, iface, clientFamily, addonVersion
    local getRegion = rawget(g, "GetCurrentRegion") --[[@as function?]]
    if type(getRegion) == "function" then
        local ok, r = pcall(getRegion)
        if ok and not Core.IsSecretValue(r) and type(r) == "number" then
            region = math.floor(r)
        end
    end
    local getRegionName = rawget(g, "GetCurrentRegionName") --[[@as function?]]
    if type(getRegionName) == "function" then
        local ok, rn = pcall(getRegionName)
        if ok and not Core.IsSecretValue(rn) and type(rn) == "string" and rn ~= "" then
            regionName = rn
        end
    end
    local getBuild = rawget(g, "GetBuildInfo") --[[@as function?]]
    if type(getBuild) == "function" then
        ---@type boolean, TacoTipExtrasValue?, TacoTipExtrasValue?, TacoTipExtrasValue?, number?
        local ok, _, _, _, buildIface = pcall(getBuild)
        if ok and not Core.IsSecretValue(buildIface) and type(buildIface) == "number" then
            iface = math.floor(buildIface)
        end
    end
    if type(Core.GetClientFamily) == "function" then
        ---@type boolean, string?
        local ok, fam = pcall(Core.GetClientFamily)
        if ok and type(fam) == "string" and fam ~= "" then
            clientFamily = fam --[[@as string]]
        end
    elseif type(Core.IsForeverClient) == "function" and Core.IsForeverClient() then
        clientFamily = "forever"
    end
    if type(Core.GetVersion) == "function" then
        ---@type boolean, string?
        local ok, ver = pcall(Core.GetVersion)
        if ok and type(ver) == "string" and ver ~= "" then
            addonVersion = ver
        end
    end
    return region, regionName, iface, clientFamily, addonVersion
end

---@class TacoTipExtrasRankRecord
---@field guid string
---@field name string
---@field realm string?
---@field class string
---@field classID integer
---@field level integer?
---@field faction string?
---@field guild string?
---@field guildRank string?
---@field race string?
---@field sex integer?
---@field gs number
---@field baseGs number?
---@field ilvl number
---@field peakGs number?
---@field peakIlvl number?
---@field potentialGs number?
---@field potGs number?
---@field deltaGs number?
---@field completion number?
---@field comp number?
---@field ench string?
---@field gems string?
---@field timestamp number
---@field firstSeen number?
---@field spec string?
---@field specID integer?
---@field inspSpecID integer?
---@field specName string?
---@field talentPoints integer[]?
---@field talentPoints2 integer[]?
---@field activeGroup integer?
---@field foreverTrees table[]?
---@field pvpRank integer?
---@field arena integer?
---@field arenaRating integer?
---@field honorLevel integer?
---@field honorKills integer?
---@field source string?
---@field [string] any

---@class TacoTipExtrasGearSnapshot
---@field t number
---@field ids string
---@field ench string?
---@field gems string?
---@field ils string?
---@field extras table?

---@param realm string?
---@return table meta
function RankDB.TouchRealmMeta(realm)
    if isFutureSchema() then
        return {}
    end
    local realmKey = getRealmKey(realm)
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        g["TacoTipExtrasDB"] = {}
    end
    local root = g["TacoTipExtrasDB"] --[[@as TacoTipExtrasSavedDB]]
    if type(root.meta) ~= "table" then
        root.meta = {}
    end
    local meta = root.meta --[[@as table<string, any>]]
    local nowFn = rawget(g, "GetServerTime") --[[@as function?]]
    local now = 0
    if type(nowFn) == "function" then
        local ok, t = pcall(nowFn)
        if ok and not Core.IsSecretValue(t) and type(t) == "number" then
            now = math.floor(t)
        end
    end
    if not metaTouchedThisSession[realmKey] then
        ---@type integer?, string?, integer?, string?, string?
    local region, regionName, iface, clientFamily, addonVersion = safeClientMetaValues()
        meta.schemaVersion = 2
        if addonVersion then meta.addonVersion = addonVersion end
        if clientFamily then meta.clientFamily = clientFamily end
        if iface then meta.interfaceVersion = iface end
        if region then meta.region = region end
        if regionName then meta.regionName = regionName end
        if type(meta.realms) ~= "table" then
            meta.realms = {}
        end
        local rMeta = meta.realms[realmKey]
        if type(rMeta) ~= "table" then
            rMeta = {}
            meta.realms[realmKey] = rMeta
        end
        local getRealm = rawget(g, "GetRealmName") --[[@as function?]]
        if type(getRealm) == "function" and (type(realm) ~= "string" or realm == "") then
            local ok, rn = pcall(getRealm)
            if ok and not Core.IsSecretValue(rn) and type(rn) == "string" and rn ~= "" then
                rMeta.realmDisplay = rn
            end
        end
        if not rMeta.realmDisplay then
            rMeta.realmDisplay = realmKey
        end
        if region then rMeta.region = region end
        if regionName then rMeta.regionName = regionName end
        if clientFamily then rMeta.clientFamily = clientFamily end
        if iface then rMeta.interfaceVersion = iface end
        metaTouchedThisSession[realmKey] = true
    end
    if now > 0 then
        if now > (tonumber(meta.lastUpdated) or 0) then
            meta.lastUpdated = now
        end
        if type(meta.realms) == "table" and type(meta.realms[realmKey]) == "table" then
            local rMeta = meta.realms[realmKey]
            if now > (tonumber(rMeta.lastUpdated) or 0) then
                rMeta.lastUpdated = now
            end
        end
    end
    return meta
end

---@param val TacoTipExtrasValue?
---@param maxLen integer?
---@return string?
local function sanitizeString(val, maxLen)
    if type(val) ~= "string" then return nil end
    if Core.IsSecretValue(val) then return nil end
    local s = val:gsub("[%c;]", ""):match("^%s*(.-)%s*$") --[[@as string?]]
    if not s or s == "" then return nil end
    if maxLen and #s > maxLen then
        local nextB = s:byte(maxLen + 1) --[[@as integer?]]
        if not nextB or nextB < 0x80 or nextB >= 0xC0 then
            s = s:sub(1, maxLen) --[[@as string]]
        else
            local cut = maxLen
            while cut > 0 do
                local b = s:byte(cut) --[[@as integer]]
                if b >= 0x80 and b < 0xC0 then
                    cut = cut - 1
                else
                    break
                end
            end
            if cut > 0 and (s:byte(cut) --[[@as integer]]) >= 0xC0 then
                cut = cut - 1
            end
            s = s:sub(1, cut) --[[@as string]]
        end
        s = s:match("^%s*(.-)%s*$") --[[@as string?]]
    end
    if not s or s == "" then return nil end
    return s
end

---@param val TacoTipExtrasValue?
---@param minVal number?
---@param maxVal number?
---@return number?
local function sanitizeNumber(val, minVal, maxVal)
    if Core.IsSecretValue(val) then return nil end
    local n = tonumber(val)
    if not n or n ~= n or n == math.huge or n == -math.huge then
        return nil
    end
    if minVal and n < minVal then return nil end
    if maxVal and n > maxVal then return nil end
    return n
end

-- A string the client will RENDER.
--
-- sanitizeString answers "is this a safe string to STORE"; this one answers
-- "is this a safe string to DISPLAY", and the difference is WoW markup. A
-- FontString renders `|cff00ff00` as a colour, so a name or a guild that
-- arrived over the wire could repaint another player's leaderboard row,
-- their row tooltip and their gear-panel title with a colour of their
-- choosing -- the row's own class colour included.
--
-- The markup is REMOVED rather than escaped, and the reason matters: a
-- literal pipe has no universally safe escape in the client's markup
-- parser, and a doubled pipe is only safe if the parser treats `||` as an
-- escape -- an assumption this add-on does not get to make. What is left is
-- the name's own text, rendered as text. The percent sign goes the same
-- way, because string.format treats it as a conversion character and a
-- name is only ever a format ARGUMENT here (so a doubled percent would
-- show as a doubled percent) -- removing it costs nothing, because the
-- client allows neither character in a character name.
--
-- The GUID is deliberately NOT sanitised this way: it is a key, it has to
-- round-trip byte for byte, and it is never rendered.
---@param val TacoTipExtrasValue?
---@param maxLen integer?
---@return string?
local function sanitizeDisplayString(val, maxLen)
    local s = sanitizeString(val, maxLen)
    if s == nil then
        return nil
    end
    if s:find("|", 1, true) then
        s = s:gsub("|H.-|h", "")             -- hyperlink
        s = s:gsub("|T.-|t", "")             -- texture
        s = s:gsub("|A.-|a", "")             -- atlas
        s = s:gsub("|c%x%x%x%x%x%x%x%x", "") -- colour
        s = s:gsub("|r", "")                 -- colour reset
        s = s:gsub("|n", "")                 -- newline
        s = s:gsub("|", "")                  -- any escape character left over
    end
    if s:find("%", 1, true) then
        s = s:gsub("%%", "") -- string.format's conversion character
    end
    s = s:match("^%s*(.-)%s*$")
    if s == "" then
        return nil
    end
    return s
end

---@param val TacoTipExtrasValue?
---@return string?
local function sanitizeRatioString(val)
    local s = sanitizeString(val, 11)
    if not s then return nil end
    local a, b = s:match("^(%d+)/(%d+)$")
    if not a or not b then return nil end
    return a .. "/" .. b
end

-- Validates a strict 3-entry non-negative integer triple, nil otherwise.
-- Returns a NEW table so callers can't mutate the caller's list.
---@param rawPoints TacoTipExtrasValue?
---@return integer[]?
local function nonNegativeTriple(rawPoints)
    -- Secrecy tested before ANY index or comparison: a secret table raises
    -- on index, a secret number raises on comparison (same ordering as
    -- sanitizeNumber/sanitizeID above).
    if type(rawPoints) ~= "table" or Core.IsSecretValue(rawPoints) then
        return nil
    end
    local points = {}
    for idx = 1, 3 do
        local cell = rawPoints[idx] --[[@as TacoTipExtrasValue?]]
        if Core.IsSecretValue(cell) then
            return nil
        end
        if type(cell) ~= "number" or cell ~= cell or cell == math.huge or cell == -math.huge then
            return nil
        end
        local floored = math.floor(cell)
        if floored < 0 or floored > 9999 then
            return nil
        end
        points[idx] = floored
    end
    return points
end

-- v1.4.4 Tier-1 local-only Forever tree summary (never on the R;2 wire).
-- Rebuilds { active = 1|2, entries = { {index, p1, p2, p3, name?, icon?} } }
-- from individually plain-tested scalars: secrecy is tested before ANY index
-- into the incoming tables and before ANY comparison/arithmetic on a value,
-- and nothing is assigned wholesale from the caller's table. At most two
-- entries survive, in incoming (lib) order; an entry with an invalid index or
-- point cell is dropped, never zero-invented. icon arrives as a numeric
-- fileID from the inspector lib and is stored as its decimal string.
---@param rawTrees TacoTipExtrasValue?
---@return table?
local function sanitizeForeverTrees(rawTrees)
    if type(rawTrees) ~= "table" or Core.IsSecretValue(rawTrees) then
        return nil
    end
    local rawEntries = rawTrees.entries --[[@as table?]]
    if type(rawEntries) ~= "table" or Core.IsSecretValue(rawEntries) then
        return nil
    end
    local entries = {}
    for idx = 1, #rawEntries do
        if #entries >= 2 then
            break
        end
        local entry = rawEntries[idx] --[[@as table?]]
        if type(entry) == "table" and not Core.IsSecretValue(entry) then
            ---@type integer?, integer?, integer?, integer?
            local eIndex, p1, p2, p3 = entry.index, entry.p1, entry.p2, entry.p3
            ---@param v TacoTipExtrasValue?
            ---@return integer?
            local function plainPoints(v)
                if type(v) ~= "number" or Core.IsSecretValue(v) then
                    return nil
                end
                if v ~= v or v == math.huge or v == -math.huge then
                    return nil
                end
                local floored = math.floor(v)
                if floored < 0 or floored > 9999 then
                    return nil
                end
                return floored
            end
            local cp1, cp2, cp3 = plainPoints(p1), plainPoints(p2), plainPoints(p3)
            local cIndex = nil
            if type(eIndex) == "number" and not Core.IsSecretValue(eIndex)
                and eIndex == eIndex and eIndex ~= math.huge and eIndex ~= -math.huge
                and eIndex == math.floor(eIndex) then
                local flooredIndex = math.floor(eIndex)
                if flooredIndex == 1 or flooredIndex == 2 then
                    cIndex = flooredIndex
                end
            end
            if cIndex ~= nil and cp1 ~= nil and cp2 ~= nil and cp3 ~= nil then
                local cleanEntry = { index = cIndex, p1 = cp1, p2 = cp2, p3 = cp3 }
                local cleanName = sanitizeDisplayString(entry.name, 32)
                if cleanName then
                    cleanEntry.name = cleanName
                end
                local iconRaw = entry.icon --[[@as TacoTipExtrasValue?]]
                if type(iconRaw) == "number" and not Core.IsSecretValue(iconRaw)
                    and iconRaw >= 0 and iconRaw == iconRaw
                    and iconRaw ~= math.huge and iconRaw ~= -math.huge then
                    iconRaw = tostring(math.floor(iconRaw))
                end
                local cleanIcon = sanitizeString(iconRaw, 64)
                if cleanIcon then
                    cleanEntry.icon = cleanIcon
                end
                entries[#entries + 1] = cleanEntry
            end
        end
    end
    if #entries == 0 then
        return nil
    end
    local rawActive = rawTrees.active --[[@as TacoTipExtrasValue?]]
    local active = nil
    if type(rawActive) == "number" and not Core.IsSecretValue(rawActive)
        and rawActive == rawActive and rawActive ~= math.huge and rawActive ~= -math.huge
        and rawActive == math.floor(rawActive) then
        local flooredActive = math.floor(rawActive)
        if flooredActive == 1 or flooredActive == 2 then
            active = flooredActive
        end
    end
    if active == nil then
        active = entries[1].index
    end
    return { active = active, entries = entries }
end

---@param record table?
---@return TacoTipExtrasRankRecord? cleaned, string? err
function RankDB.ValidateRecord(record)
    if type(record) ~= "table" then
        return nil, "record must be a table"
    end

    local guid = sanitizeString(record.guid, 128)
    if not guid then
        return nil, "invalid or missing GUID"
    end

    local name = sanitizeDisplayString(record.name, 64)
    if not name then
        return nil, "invalid or missing name"
    end

    local gs = sanitizeNumber(record.gs, 1, MAX_GEARSCORE)
    if not gs then
        return nil, "invalid gearscore"
    end

    local ilvl = sanitizeNumber(record.ilvl, 0.1, MAX_ILVL) or 0
    local now = safeServerTime()
    local timestamp = sanitizeNumber(record.timestamp, 0, now > 0 and (now + 300) or nil) or now

    local factionRaw = sanitizeString(record.faction, 16)
    -- Faction is storage-only and optional. A local scan writes it from
    -- UnitFactionGroup; a peer-synced row arrives without one because the
    -- R;2 wire carries no faction field. Only a positive Alliance/Horde
    -- verdict is ever stored -- anything else ("Unknown", a legacy value)
    -- resolves through the client's English race token and otherwise stays
    -- nil, and the row tooltip renders the faction line only when present.
    local faction = nil
    if factionRaw == "Alliance" or factionRaw == "Horde" then
        faction = factionRaw
    elseif (type(Core.ResolveFactionForGUID) == "function") then
        faction = Core.ResolveFactionForGUID(guid)
    end

    local class = sanitizeDisplayString(record.class, 32) or "UNKNOWN"
    local specName = sanitizeDisplayString(record.specName, 64) or ""

    -- classID and specID are the canonical render keys (class token and spec
    -- identity derive from them at render). Stored as floor'd non-negative
    -- numbers, 0 when unknown; legacy rows without them read tolerant and
    -- fall back to the class/specName strings.
    ---@param value TacoTipExtrasValue?
    ---@param maxVal integer?
    ---@return integer
    local function sanitizeID(value, maxVal)
        if Core.IsSecretValue(value) then
            return 0
        end
        local n = tonumber(value)
        if not n or n ~= n or n == math.huge or n == -math.huge or n < 0 then
            return 0
        end
        local floored = math.floor(n)
        if maxVal and floored > maxVal then
            return maxVal
        end
        return floored
    end
    local classID = sanitizeID(record.classID)
    if classID > 0 and (class == "UNKNOWN" or not CLASS_ID_BY_TOKEN[class]) then
        class = CLASS_TOKEN_BY_ID[classID] or class
    elseif classID == 0 and CLASS_ID_BY_TOKEN[class] then
        classID = CLASS_ID_BY_TOKEN[class]
    end
    -- specID rides the wire as variable-width text, so an unbounded value
    -- serializes byte-for-byte and the validator-max row has no true maximum
    -- without a cap. 9999 sits far above every assigned specID (observed ids
    -- stay in the low thousands) while keeping the largest sanitized row a
    -- fixed size; the 240-byte enqueue door stays as the backstop for every
    -- other oversize shape.
    local specID = sanitizeID(record.specID, 9999)
    -- Stage-3 cheap row fields (additive: old rows without them read blanks).
    -- Guild is the expensive one: sanitized like every other string field and
    -- hard-truncated to 24 chars; "" is unguilded-or-unknown, never fill.
    local guild = sanitizeDisplayString(record.guild, 24) or ""
    local level = sanitizeID(record.level)
    local pvpRank = sanitizeID(record.pvpRank)
    local arena = sanitizeID(record.arena)
    local gsFloored = math.floor(gs + 0.5)
    local ilvlRounded = math.floor(ilvl * 10 + 0.5) / 10
    local tsFloored = math.floor(timestamp)

    -- Optional website-ready enrichment fields (nil when absent so minimal
    -- peer-synced rows pay 0 SavedVariables bytes).
    local race = sanitizeString(record.race, 24)
    local rawSex = sanitizeID(record.sex)
    local sex = (rawSex == 2 or rawSex == 3) and rawSex or nil
    local guildRank = sanitizeDisplayString(record.guildRank, 24)
    local potGs = sanitizeNumber(record.potGs, 1, MAX_GEARSCORE)
    if potGs then
        potGs = math.floor(potGs + 0.5)
        if potGs <= gsFloored then
            potGs = nil
        end
    end
    -- baseGs (unenhanced GearScore, before enchant/gem adjustments) rides
    -- the same local-only enrichment rules: never on the R;2 wire, preserved
    -- across minimal peer updates by the merge paths below.
    local baseGs = sanitizeNumber(record.baseGs, 1, MAX_GEARSCORE)
    if baseGs then
        baseGs = math.floor(baseGs + 0.5)
    end
    local comp = sanitizeNumber(record.comp, 0, 100)
    if comp then
        comp = math.floor(comp + 0.5)
    end
    local ench = sanitizeRatioString(record.ench)
    local gems = sanitizeRatioString(record.gems)
    local firstSeen = sanitizeNumber(record.firstSeen, 0, now + 300)
    if firstSeen and firstSeen > 0 then
        firstSeen = math.floor(firstSeen)
    else
        firstSeen = nil
    end
    local peakGs = sanitizeNumber(record.peakGs, 1, MAX_GEARSCORE)
    if peakGs then
        peakGs = math.floor(peakGs + 0.5)
    end
    local peakIlvl = sanitizeNumber(record.peakIlvl, 0.1, MAX_ILVL)
    if peakIlvl then
        peakIlvl = math.floor(peakIlvl * 10 + 0.5) / 10
    end
    -- v1.4.3 local-only web-app dataset extras (never on the R;2 wire):
    -- the inspected unit's spec ID and its active-group talent points from
    -- the inspector cache. specID is capped far above every assigned ID and
    -- talentPoints is a strict 3-entry non-negative integer triple, nil when
    -- unknown, so minimal peer rows stay byte-cheap.
    local rawInspSpecID = sanitizeID(record.inspSpecID, 9999)
    local inspSpecID = (rawInspSpecID > 0) and rawInspSpecID or nil
    local rawPoints = (type(record.talentPoints) == "table" and record.talentPoints or nil) --[[@as table?]]
    local talentPoints = nonNegativeTriple(rawPoints)

    -- v1.4.4 Tier-1 local-only dataset extras (never on the R;2 wire, never
    -- ranked or rendered), additive and nil-tolerant like the v1.4.2/v1.4.3
    -- fields above: talentPoints2 is the INACTIVE group's triple (talentPoints
    -- stays the active group's) and activeGroup is kept only alongside a stored
    -- talentPoints, so a lone inactive triple never claims a group it cannot
    -- be read against; foreverTrees is the sanitized Camelot tree summary.
    -- Retired fields (dishonorableKills, lastWeekStanding, pvpFlagged,
    -- achievements) are intentionally ignored on inbound/legacy records, just
    -- like specIcon and source.
    local rawPoints2 = (type(record.talentPoints2) == "table" and record.talentPoints2 or nil) --[[@as table?]]
    local talentPoints2 = nonNegativeTriple(rawPoints2)
    local activeGroup = nil
    if talentPoints ~= nil then
        local agRaw = record.activeGroup --[[@as TacoTipExtrasValue?]]
        if type(agRaw) == "number" and not Core.IsSecretValue(agRaw)
            and agRaw == agRaw and agRaw ~= math.huge and agRaw ~= -math.huge
            and agRaw == mfloor(agRaw) then
            local agFloored = mfloor(agRaw)
            if agFloored == 1 or agFloored == 2 then
                activeGroup = agFloored
            end
        end
    end
    local foreverTrees = sanitizeForeverTrees(record.foreverTrees)


    -- v1.4.2 local-only PvP dataset fields for external export. They are
    -- never serialized onto the R;2 wire and never rendered by the
    -- leaderboard UI; a peer record simply arrives without them and the
    -- merge below preserves whatever a local capture already stored.
    -- Counters are lifetime/monotonic (a stored 0 reads as absent, nil, so
    -- minimal rows pay no bytes).
    local rawHonorLevel = sanitizeID(record.honorLevel, 500)
    local honorLevel = (rawHonorLevel > 0) and rawHonorLevel or nil
    local rawHonorKills = sanitizeID(record.honorKills, 999999999)
    local honorKills = (rawHonorKills > 0) and rawHonorKills or nil

    -- specIcon / source and retired fields (dishonorableKills,
    -- lastWeekStanding, pvpFlagged, achievements) are NOT written any more.
    -- Inbound records that carry them stay accepted as-is -- the values are
    -- simply ignored here.
    return {
        guid = guid,
        name = name,
        faction = faction,
        class = class,
        classID = classID,
        specID = specID,
        specName = specName,
        guild = guild,
        level = level,
        pvpRank = pvpRank,
        arena = arena,
        gs = gsFloored,
        ilvl = ilvlRounded,
        timestamp = tsFloored,
        race = race,
        sex = sex,
        guildRank = guildRank,
        potGs = potGs,
        baseGs = baseGs,
        inspSpecID = inspSpecID,
        talentPoints = talentPoints,
        talentPoints2 = talentPoints2,
        activeGroup = activeGroup,
        foreverTrees = foreverTrees,
        comp = comp,
        ench = ench,
        gems = gems,
        firstSeen = firstSeen,
        peakGs = peakGs,
        peakIlvl = peakIlvl,
        honorLevel = honorLevel,
        honorKills = honorKills,
    }
end

---@param a TacoTipExtrasRankRecord
---@param b TacoTipExtrasRankRecord
---@return boolean
local function recordsHaveSameRankingState(a, b)
    return a.name == b.name
        and a.faction == b.faction
        and a.class == b.class
        and a.classID == b.classID
        and a.specID == b.specID
        and a.specName == b.specName
        and a.guild == b.guild
        and a.level == b.level
        and a.pvpRank == b.pvpRank
        and a.arena == b.arena
        and a.gs == b.gs
        and a.ilvl == b.ilvl
        and a.specIcon == nil
        and a.source == nil
end

---@param existing TacoTipExtrasRankRecord
---@param clean TacoTipExtrasRankRecord
local function mergeEnrichmentOnExisting(existing, clean)
    if existing.race == nil and clean.race ~= nil then existing.race = clean.race end
    if existing.sex == nil and clean.sex ~= nil then existing.sex = clean.sex end
    if existing.guildRank == nil and clean.guildRank ~= nil then existing.guildRank = clean.guildRank end
    if existing.potGs == nil and clean.potGs ~= nil then existing.potGs = clean.potGs end
    if existing.baseGs == nil and clean.baseGs ~= nil then existing.baseGs = clean.baseGs end
    if existing.inspSpecID == nil and clean.inspSpecID ~= nil then existing.inspSpecID = clean.inspSpecID end
    if existing.talentPoints == nil and clean.talentPoints ~= nil then existing.talentPoints = clean.talentPoints end
    -- v1.4.4 Tier-1: talentPoints2/activeGroup/foreverTrees mirror the
    -- talentPoints fill-if-nil line above.
    if existing.talentPoints2 == nil and clean.talentPoints2 ~= nil then existing.talentPoints2 = clean.talentPoints2 end
    if existing.activeGroup == nil and clean.activeGroup ~= nil then existing.activeGroup = clean.activeGroup end
    if existing.foreverTrees == nil and clean.foreverTrees ~= nil then existing.foreverTrees = clean.foreverTrees end
    if existing.comp == nil and clean.comp ~= nil then existing.comp = clean.comp end
    if existing.ench == nil and clean.ench ~= nil then existing.ench = clean.ench end
    if existing.gems == nil and clean.gems ~= nil then existing.gems = clean.gems end
    local exFirst = tonumber(existing.firstSeen) or tonumber(existing.timestamp) or 0
    local clFirst = tonumber(clean.firstSeen) or tonumber(clean.timestamp) or 0
    if clFirst > 0 and (exFirst <= 0 or clFirst < exFirst) then
        existing.firstSeen = clFirst
    elseif exFirst > 0 and existing.firstSeen == nil then
        existing.firstSeen = exFirst
    end
    local curPeakGs = mmax(tonumber(existing.peakGs) or tonumber(existing.gs) or 0,
        tonumber(clean.peakGs) or tonumber(clean.gs) or 0)
    if curPeakGs > 0 then existing.peakGs = curPeakGs end
    local curPeakIlvl = mmax(tonumber(existing.peakIlvl) or tonumber(existing.ilvl) or 0,
        tonumber(clean.peakIlvl) or tonumber(clean.ilvl) or 0)
    if curPeakIlvl > 0 then existing.peakIlvl = curPeakIlvl end
    -- v1.4.2 PvP dataset: lifetime counters and honor level only ever grow,
    -- so they merge as a monotonic max (an older peer packet can never roll
    -- them back).
    local curHonorLevel = mmax(tonumber(existing.honorLevel) or 0, tonumber(clean.honorLevel) or 0)
    if curHonorLevel > 0 then existing.honorLevel = curHonorLevel end
    local curHonorKills = mmax(tonumber(existing.honorKills) or 0, tonumber(clean.honorKills) or 0)
    if curHonorKills > 0 then existing.honorKills = curHonorKills end
end

---@param record table?
---@param realm string?
---@return boolean stored, string? reason
function RankDB.StoreRecord(record, realm)
    if isFutureSchema() then
        return false, "future-schema"
    end
    local clean, err = RankDB.ValidateRecord(record)
    if not clean then
        return false, err
    end

    -- the realm argument names the table directly: the wire carries no
    -- realm, so inbound sync records file under the local realm through the
    -- default routing below (an explicit realm is a direct caller naming a
    -- table, never a record arriving with its own).
    local db, realmKey = getDB(realm)
    RankDB.TouchRealmMeta(realmKey)
    local existing = db[clean.guid]

    if existing and type(existing.timestamp) == "number" and existing.timestamp > clean.timestamp then
        -- Backfill only the faction, and only when the stored row has none: a
        -- leaderboard saved before factions were resolved for synced rows
        -- otherwise stayed faction-less until the player's record aged out.
        -- This is not a ranking-state change (faction is not part of the sort
        -- key), so the time comparisons and the "up-to-date" verdict stand.
        if existing.faction == nil and clean.faction ~= nil then
            existing.faction = clean.faction
            dirtyFlags[realmKey] = true
        end
        if (tonumber(existing.ilvl) or 0) <= 0 and clean.ilvl > 0 and existing.gs == clean.gs then
            existing.ilvl = clean.ilvl
            dirtyFlags[realmKey] = true
            dirtyCount[realmKey] = (dirtyCount[realmKey] or 0) + 1
        end
        if (tonumber(existing.classID) or 0) == 0 and clean.classID > 0 then
            existing.class = clean.class
            existing.classID = clean.classID
            dirtyFlags[realmKey] = true
        end
        mergeEnrichmentOnExisting(existing, clean)
        return true, "up-to-date"
    end

    if existing then
        if clean.name == "Unknown" and type(existing.name) == "string" and existing.name ~= "" and existing.name ~= "Unknown" then
            clean.name = existing.name
        end
        if clean.faction == nil and (existing.faction == "Alliance" or existing.faction == "Horde") then
            clean.faction = existing.faction
        end
        if (clean.class == "UNKNOWN" or clean.classID == 0)
            and type(existing.class) == "string" and existing.class ~= "" and existing.class ~= "UNKNOWN" then
            clean.class = existing.class
            if clean.classID == 0 then
                clean.classID = existing.classID or CLASS_ID_BY_TOKEN[existing.class] or 0
            end
        end
        if clean.ilvl == 0 and type(existing.ilvl) == "number" and existing.ilvl > 0 and existing.gs == clean.gs then
            clean.ilvl = existing.ilvl
        end
        if record and record.clearSpec ~= true and clean.specName == "" and type(existing.specName) == "string" and existing.specName ~= "" then
            clean.specName = existing.specName
        end
        if record and record.clearSpec ~= true and clean.specID == 0 and type(existing.specID) == "number" and existing.specID > 0
            and not (type(Core.IsForeverClient) == "function" and Core.IsForeverClient() and clean.specName ~= "") then
            clean.specID = existing.specID
        end
        if clean.guild == "" and type(existing.guild) == "string" and existing.guild ~= "" then
            clean.guild = existing.guild
        end
        if clean.level == 0 and type(existing.level) == "number" and existing.level > 0 then
            clean.level = existing.level
        end
        if clean.pvpRank == 0 and type(existing.pvpRank) == "number" and existing.pvpRank > 0 then
            clean.pvpRank = existing.pvpRank
        end
        if record and record.source == "sync" and clean.arena == 0
            and type(existing.arena) == "number" and existing.arena > 0 then
            clean.arena = existing.arena
        end
        -- Preserve website enrichment fields if a minimal sync record omits them.
        if clean.race == nil and type(existing.race) == "string" and existing.race ~= "" then clean.race = existing.race end
        if clean.sex == nil and (existing.sex == 2 or existing.sex == 3) then clean.sex = existing.sex end
        if clean.guildRank == nil and type(existing.guildRank) == "string" and existing.guildRank ~= "" then
            clean.guildRank =
                existing.guildRank
        end
        if clean.potGs == nil and type(existing.potGs) == "number" and existing.potGs > clean.gs then
            clean.potGs =
                existing.potGs
        end
        if clean.baseGs == nil and type(existing.baseGs) == "number" then clean.baseGs = existing.baseGs end
        if clean.inspSpecID == nil and type(existing.inspSpecID) == "number" then clean.inspSpecID = existing.inspSpecID end
        if clean.talentPoints == nil and type(existing.talentPoints) == "table" then
            clean.talentPoints = existing
                .talentPoints
        end
        if clean.talentPoints2 == nil and type(existing.talentPoints2) == "table" then
            clean.talentPoints2 = existing
                .talentPoints2
        end
        if clean.activeGroup == nil and (existing.activeGroup == 1 or existing.activeGroup == 2) then
            clean.activeGroup =
                existing.activeGroup
        end
        if clean.foreverTrees == nil and type(existing.foreverTrees) == "table" then
            clean.foreverTrees = existing
                .foreverTrees
        end
        if clean.comp == nil and type(existing.comp) == "number" then clean.comp = existing.comp end
        if clean.ench == nil and type(existing.ench) == "string" and existing.ench ~= "" then clean.ench = existing.ench end
        if clean.gems == nil and type(existing.gems) == "string" and existing.gems ~= "" then clean.gems = existing.gems end
        local exFirst = tonumber(existing.firstSeen) or tonumber(existing.timestamp) or 0
        local clFirst = tonumber(clean.firstSeen) or tonumber(clean.timestamp) or 0
        if exFirst > 0 and (clFirst <= 0 or exFirst < clFirst) then
            clean.firstSeen = exFirst
        elseif clFirst > 0 then
            clean.firstSeen = clFirst
        end
        clean.peakGs = mmax(tonumber(existing.peakGs) or tonumber(existing.gs) or 0,
            tonumber(clean.peakGs) or tonumber(clean.gs) or 0)
        clean.peakIlvl = mmax(tonumber(existing.peakIlvl) or tonumber(existing.ilvl) or 0,
            tonumber(clean.peakIlvl) or tonumber(clean.ilvl) or 0)
        -- v1.4.2 PvP dataset preservation: counters merge monotonic.
        local mergedHonorLevel = mmax(tonumber(existing.honorLevel) or 0, tonumber(clean.honorLevel) or 0)
        clean.honorLevel = mergedHonorLevel > 0 and mergedHonorLevel or nil
        local mergedHonorKills = mmax(tonumber(existing.honorKills) or 0, tonumber(clean.honorKills) or 0)
        clean.honorKills = mergedHonorKills > 0 and mergedHonorKills or nil
    else
        if clean.firstSeen == nil and clean.timestamp > 0 then
            clean.firstSeen = clean.timestamp
        end
        if clean.peakGs == nil or clean.peakGs < clean.gs then
            clean.peakGs = clean.gs
        end
        if clean.peakIlvl == nil or clean.peakIlvl < clean.ilvl then
            clean.peakIlvl = clean.ilvl
        end
    end

    if existing and recordsHaveSameRankingState(existing, clean) then
        if existing.timestamp ~= clean.timestamp then
            existing.timestamp = clean.timestamp
            dirtyFlags[realmKey] = true
            dirtyCount[realmKey] = (dirtyCount[realmKey] or 0) + 1
        end
        if clean.race ~= nil then existing.race = clean.race end
        if clean.sex ~= nil then existing.sex = clean.sex end
        if clean.guildRank ~= nil then existing.guildRank = clean.guildRank end
        if clean.potGs ~= nil then existing.potGs = clean.potGs end
        if clean.baseGs ~= nil then existing.baseGs = clean.baseGs end
        if clean.inspSpecID ~= nil then existing.inspSpecID = clean.inspSpecID end
        if clean.talentPoints ~= nil then existing.talentPoints = clean.talentPoints end
        if clean.talentPoints2 ~= nil then existing.talentPoints2 = clean.talentPoints2 end
        if clean.activeGroup ~= nil then existing.activeGroup = clean.activeGroup end
        if clean.foreverTrees ~= nil then existing.foreverTrees = clean.foreverTrees end
        if clean.comp ~= nil then existing.comp = clean.comp end
        if clean.ench ~= nil then existing.ench = clean.ench end
        if clean.gems ~= nil then existing.gems = clean.gems end
        if clean.firstSeen ~= nil then existing.firstSeen = clean.firstSeen end
        if clean.peakGs ~= nil then existing.peakGs = clean.peakGs end
        if clean.peakIlvl ~= nil then existing.peakIlvl = clean.peakIlvl end
        if clean.honorLevel ~= nil then existing.honorLevel = clean.honorLevel end
        if clean.honorKills ~= nil then existing.honorKills = clean.honorKills end
        local lk = cachedLookups[realmKey]
        if not cachedIndices[realmKey]
            or not (lk and lk.overall and lk.overall[clean.guid]) then
            dirtyFlags[realmKey] = true
            dirtyCount[realmKey] = (dirtyCount[realmKey] or 0) + 1
        end
        return true, "stored"
    end

    -- Seed the per-realm row count BEFORE the write, so the adjustment below
    -- is +1 exactly when this store adopts a new guid and 0 when it replaces
    -- (replacing one row with another does not change the row count).
    if entryCount[realmKey] == nil then
        local seeded = 0
        for _ in pairs(db) do
            seeded = seeded + 1
        end
        entryCount[realmKey] = seeded
    end

    if existing and type(existing.name) == "string" and existing.name ~= ""
        and slower(existing.name) ~= slower(clean.name) then
        nameIndex[realmKey] = nil
    end

    local isNewRow = existing == nil

    db[clean.guid] = clean
    indexRankName(realmKey, clean.guid, clean.name)
    dirtyFlags[realmKey] = true
    dirtyCount[realmKey] = (dirtyCount[realmKey] or 0) + 1

    if isNewRow then
        entryCount[realmKey] = entryCount[realmKey] + 1
    end

    -- Enforce the documented capacity without changing the caller-visible
    -- pruning semantics (age pruning stays in PruneStaleRecords, where direct
    -- calls and the 30-day default remain testable): the amortized count and
    -- the lazy oldest-heap replace the per-insert pairs() scan + sort that
    -- previously rebuilt the oldest-order on every store (storage-expansion
    -- audit §6.2 Stage 2 item 2). Same semantics: oldest timestamp first,
    -- never more than MAX_CAPACITY visible rows.
    if entryCount[realmKey] > MAX_CAPACITY then
        local heapExisted = oldestHeap[realmKey] ~= nil
        local heap = ensureOldestHeap(realmKey, db)
        -- A heap built right now already walked the table that contains this
        -- new row; only a heap that survived from an earlier insert needs the
        -- push (and skipping it would let the newest row leak into the
        -- oldest-first eviction twice over).
        if isNewRow and heapExisted then
            heapPush(heap, clean.timestamp, clean.guid)
        end
        -- Pop the oldest candidates until the realm is at capacity. Each
        -- popped candidate is validated against the live row: absent means it
        -- already left the table (prune, purge) and the entry is skip; a
        -- different timestamp means the row was replaced by a newer one, so
        -- the candidate re-files with the live timestamp instead of evicting
        -- newer data (a store never moves a timestamp backwards, and the heap
        -- stays smallest-first, so this converges); a match evicts.
        local rebuiltOnce = false
        local evictedInPass = 0
        while entryCount[realmKey] > MAX_CAPACITY do
            if heap.n == 0 then
                if rebuiltOnce and evictedInPass == 0 then
                    local measured = 0
                    for _ in pairs(db) do
                        measured = measured + 1
                    end
                    entryCount[realmKey] = measured
                    break
                end
                rebuiltOnce = true
                evictedInPass = 0
                oldestHeap[realmKey] = nil
                heap = ensureOldestHeap(realmKey, db)
                if heap.n == 0 then
                    -- The count claims over capacity but no rows remain to
                    -- evict: the bookkeeping is wrong, not the data. Re-measure
                    -- and stop -- correctness here is self-healing, never
                    -- unbounded.
                    local measured = 0
                    for _ in pairs(db) do
                        measured = measured + 1
                    end
                    entryCount[realmKey] = measured
                    break
                end
            end
            local oldestTs, oldestGuid = heapPop(heap)

            local row = db[oldestGuid]
            if row ~= nil then
                local rowTs = type(row) == "table"
                    and tonumber(row.timestamp) or nil
                if rowTs == nil then
                    -- Not a row this file could have written (non-table junk
                    -- or a timestamp-less row cannot rank into oldest-order).
                    -- Drop it and keep the count honest.
                    db[oldestGuid] = nil
                    entryCount[realmKey] = entryCount[realmKey] - 1
                    evictedInPass = evictedInPass + 1
                elseif rowTs ~= oldestTs then
                    -- Forward-replaced row: re-file the candidate with the
                    -- live timestamp rather than evicting newer data.
                    heapPush(heap, rowTs, oldestGuid)
                else
                    local row = db[oldestGuid]
                    if type(row) == "table" and type(row.name) == "string" and row.name ~= "" and row.name ~= "Unknown" then
                        local idx = nameIndex[realmKey]
                        local list = idx and idx[slower(row.name)]
                        if list then
                            for ni = #list, 1, -1 do
                                if list[ni] == oldestGuid then
                                    table.remove(list, ni)
                                end
                            end
                            if #list == 0 then idx[slower(row.name)] = nil end
                        end
                    end
                    db[oldestGuid] = nil
                    entryCount[realmKey] = entryCount[realmKey] - 1
                    evictedInPass = evictedInPass + 1
                end
            end
            -- row == nil: a stale entry -- the row already left the table
            -- through a prune or a purge. Nothing to do but keep popping.
        end
    end

    return true, "stored"
end

---@param a TacoTipExtrasRankRecord
---@param b TacoTipExtrasRankRecord
---@return boolean
local function sortComparator(a, b)
    if a.gs ~= b.gs then
        return a.gs > b.gs
    end
    local aIlvl = a.ilvl or 0
    local bIlvl = b.ilvl or 0
    if aIlvl ~= bIlvl then
        return aIlvl > bIlvl
    end
    local aTs = a.timestamp or 0
    local bTs = b.timestamp or 0
    if aTs ~= bTs then
        return aTs > bTs
    end
    local aName = a.name or ""
    local bName = b.name or ""
    return aName < bName
end

---@param t table
local function wipeList(t)
    local wipeFn = _G.wipe
    if type(wipeFn) == "function" then
        wipeFn(t)
        return
    end
    for i = #t, 1, -1 do
        t[i] = nil
    end
end

---@param realm string?
---@return TacoTipExtrasSortedIndex indices, TacoTipExtrasRankLookups lookups
function RankDB.BuildSortedIndices(realm)
    local db, realmKey = getDB(realm)

    if not dirtyFlags[realmKey] and cachedIndices[realmKey] and cachedLookups[realmKey] then
        touchRealmIndexCache(realmKey)
        return cachedIndices[realmKey], cachedLookups[realmKey]
    end

    local prevIndices = cachedIndices[realmKey]
    local allList = (type(prevIndices) == "table" and type(prevIndices.all) == "table") and prevIndices.all or {}
    local allianceList = (type(prevIndices) == "table" and type(prevIndices.alliance) == "table") and
    prevIndices.alliance or {}
    local hordeList = (type(prevIndices) == "table" and type(prevIndices.horde) == "table") and prevIndices.horde or {}
    local classLists = (type(prevIndices) == "table" and type(prevIndices.byClass) == "table") and prevIndices.byClass or
    {}
    wipeList(allList)
    wipeList(allianceList)
    wipeList(hordeList)
    for _, cList in pairs(classLists) do
        if type(cList) == "table" then
            wipeList(cList)
        end
    end

    local now = GetServerTime and GetServerTime() or 0
    local cutoff = now > MAX_AGE_SECONDS and (now - MAX_AGE_SECONDS) or 0

    local allN = 0
    for _, entry in pairs(db) do
        if type(entry) == "table" and type(entry.gs) == "number" and (entry.timestamp or 0) >= cutoff then
            allN = allN + 1
            allList[allN] = entry
        end
    end

    tsort(allList, sortComparator)

    -- Reuse flat per-realm rank maps instead of allocating 20,000 sub-tables
    -- on every rebuild (~4.5 MB garbage eliminated per rebuild).
    local lookups = cachedLookups[realmKey]
    local overallMap, factionMap, classMap
    if type(lookups) == "table" and type(lookups.overall) == "table"
        and type(lookups.faction) == "table" and type(lookups.class) == "table" then
        overallMap = lookups.overall
        factionMap = lookups.faction
        classMap = lookups.class
        local wipeFn = _G.wipe
        if type(wipeFn) == "function" then
            wipeFn(overallMap)
            wipeFn(factionMap)
            wipeFn(classMap)
        else
            for k in pairs(overallMap) do overallMap[k] = nil end
            for k in pairs(factionMap) do factionMap[k] = nil end
            for k in pairs(classMap) do classMap[k] = nil end
        end
    else
        overallMap = {}
        factionMap = {}
        classMap = {}
        lookups = {
            overall = overallMap,
            faction = factionMap,
            class = classMap,
        }
    end

    local allianceN = 0
    local hordeN = 0
    local classCounts = {}
    for rank = 1, allN do
        local entry = allList[rank]
        local fRank = nil
        if entry.faction == "Alliance" then
            allianceN = allianceN + 1
            allianceList[allianceN] = entry
            fRank = allianceN
        elseif entry.faction == "Horde" then
            hordeN = hordeN + 1
            hordeList[hordeN] = entry
            fRank = hordeN
        end
        local c = entry.class or "UNKNOWN"
        local cList = classLists[c]
        if not cList then
            cList = {}
            classLists[c] = cList
        end
        local cN = (classCounts[c] or 0) + 1
        classCounts[c] = cN
        cList[cN] = entry
        local guid = entry.guid
        overallMap[guid] = rank
        factionMap[guid] = fRank
        classMap[guid] = cN
    end

    ---@type TacoTipExtrasSortedIndex
    local indices = type(prevIndices) == "table" and prevIndices or {}
    indices.all = allList
    indices.alliance = allianceList
    indices.horde = hordeList
    indices.byClass = classLists
    indices.total = allN

    cachedIndices[realmKey] = indices
    cachedLookups[realmKey] = lookups
    dirtyFlags[realmKey] = false
    dirtyCount[realmKey] = 0
    dirtyRebuildScheduled[realmKey] = false
    touchRealmIndexCache(realmKey)

    return indices, lookups
end

---@param list TacoTipExtrasRankRecord[]?
---@param target TacoTipExtrasRankRecord
---@return integer?
local function binarySearchRank(list, target)
    if type(list) ~= "table" then
        return nil
    end
    local n = #list
    if n == 0 then
        return 1
    end
    local lo, hi = 1, n
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        if list[mid] == target then
            return mid
        elseif sortComparator(list[mid], target) then
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    return lo
end

---@param total integer?
---@return integer
local function lazyRebuildThreshold(total)
    local n = tonumber(total) or 0
    if n <= 5000 then
        return LAZY_REBUILD_DIRTY_BATCH
    end
    return math.min(1000, math.max(LAZY_REBUILD_DIRTY_BATCH, math.floor(n / 50)))
end

local dirtyRebuildToken = {}

---@param realmKey string
---@param total integer
local function scheduleIdleRebuild(realmKey, total)
    if dirtyRebuildScheduled[realmKey] then
        return
    end
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if not cTimer or type(cTimer) ~= "table" or type(cTimer.After) ~= "function" then
        return
    end
    local delay = (tonumber(total) or 0) > 10000 and 30.0 or 5.0
    dirtyRebuildScheduled[realmKey] = true
    local token = (dirtyRebuildToken[realmKey] or 0) + 1
    dirtyRebuildToken[realmKey] = token
    local okTimer = pcall(cTimer.After, delay, function()
        if dirtyRebuildToken[realmKey] ~= token then
            return
        end
        dirtyRebuildScheduled[realmKey] = false
        if not dirtyFlags[realmKey] then
            return
        end
        local inCombat = rawget(_G, "InCombatLockdown") --[[@as function?]]
        if type(inCombat) == "function" then
            local okC, combat = pcall(inCombat)
            if okC and combat == true then
                return
            end
        end
        local gt = rawget(_G, "GameTooltip") --[[@as GameTooltip?]]
        if type(gt) == "table" and type(gt.IsShown) == "function" then
            local okS, shown = pcall(gt.IsShown, gt)
            if okS and shown == true then
                return
            end
        end
        RankDB.BuildSortedIndices(realmKey)
    end)
    if not okTimer then
        dirtyRebuildScheduled[realmKey] = false
    end
end

---@param guid string?
---@param realm string?
---@return integer? overallRank, integer? factionRank, integer? classRank, integer total
function RankDB.GetPlayerRank(guid, realm)
    if Core.IsSecretValue(guid) or type(guid) ~= "string" or guid == "" then
        return nil, nil, nil, 0
    end

    local db, realmKey = getDB(realm)
    local cachedIdx = cachedIndices[realmKey]
    local cachedLkp = cachedLookups[realmKey]
    if dirtyFlags[realmKey] and cachedIdx and cachedLkp and (cachedIdx.total or 0) > LARGE_REALM_THRESHOLD then
        local total = math.max(cachedIdx.total or 0, entryCount[realmKey] or 0)
        local entry = db[guid]
        if type(entry) ~= "table" or type(entry.gs) ~= "number" then
            return nil, nil, nil, total
        end
        local now = GetServerTime and GetServerTime() or 0
        local cutoff = now > MAX_AGE_SECONDS and (now - MAX_AGE_SECONDS) or 0
        if (entry.timestamp or 0) < cutoff then
            return nil, nil, nil, total
        end
        if (dirtyCount[realmKey] or 0) >= lazyRebuildThreshold(total) then
            scheduleIdleRebuild(realmKey, total)
        end
        local ov = cachedLkp.overall and cachedLkp.overall[guid]
        if ov and cachedIdx.all[ov] == entry then
            return ov, cachedLkp.faction and cachedLkp.faction[guid], cachedLkp.class and cachedLkp.class[guid], total
        end
        local ovRank = binarySearchRank(cachedIdx.all, entry)
        local facRank = nil
        if entry.faction == "Alliance" then
            facRank = binarySearchRank(cachedIdx.alliance, entry)
        elseif entry.faction == "Horde" then
            facRank = binarySearchRank(cachedIdx.horde, entry)
        end
        local cList = cachedIdx.byClass and cachedIdx.byClass[entry.class or "UNKNOWN"]
        local clsRank = cList and binarySearchRank(cList, entry) or 1
        return ovRank, facRank, clsRank, total
    end

    local indices, lookups = RankDB.BuildSortedIndices(realm)
    local overallRank = lookups.overall and lookups.overall[guid] or nil
    if not overallRank then
        return nil, nil, nil, indices.total or 0
    end

    return overallRank, lookups.faction[guid], lookups.class[guid], indices.total or 0
end

-- The raw stored record for one GUID, or nil.
--
-- Needed by the sync engine: a query asks peers to re-send what they know, and
-- the most useful thing we can send back is our OWN record (we always have it,
-- it is always current, and it costs one message) plus a short digest of the
-- best few we hold. The rank indices cannot supply that -- they carry ranks,
-- not records.
---@param guid string?
---@param realm string?
---@return TacoTipExtrasRankRecord?
function RankDB.GetRecord(guid, realm)
    if Core.IsSecretValue(guid) or type(guid) ~= "string" or guid == "" then
        return nil
    end
    local db = getDB(realm)
    local entry = db[guid]
    if type(entry) ~= "table" then
        return nil
    end
    return entry
end

-- Read-only by design: resolves a cached/synced leaderboard record by player
-- name (and optional class token) when a caller such as Guild Roster has no
-- GUID match or needs Extras leaderboard fallback.
---@param name string?
---@param classTok string?
---@param realm string?
---@return TacoTipExtrasRankRecord?
function RankDB.FindRecordByName(name, classTok, realm)
    if Core.IsSecretValue(name) or type(name) ~= "string" or name == "" then
        return nil
    end
    local g = _G
    local root = rawget(g, "TacoTipExtrasDB") --[[@as TacoTipExtrasSavedDB?]]
    if type(root) ~= "table" then
        return nil
    end
    ensureUnpacked(root)
    local ranks = root.ranks
    if type(ranks) ~= "table" then
        return nil
    end
    local realmKey = getRealmKey(realm)
    migrateLegacyDefaultRealm(root, realmKey)
    local db = ranks[realmKey] --[[@as table<string, TacoTipExtrasRankRecord>?]]
    if type(db) ~= "table" then
        return nil
    end
    local idx = nameIndex[realmKey]
    if not idx then
        idx = {}
        nameIndex[realmKey] = idx
        for guid, entry in pairs(db) do
            if type(entry) == "table" and type(entry.name) == "string"
                and entry.name ~= "" and entry.name ~= "Unknown" then
                local norm = slower(entry.name)
                local list = idx[norm]
                if not list then
                    idx[norm] = { guid }
                else
                    list[#list + 1] = guid
                end
            end
        end
    end
    local normQuery = slower(smatch(name, "^%s*(.-)%s*$") or "")
    local cleanClass = (not Core.IsSecretValue(classTok) and type(classTok) == "string" and classTok ~= "")
        and classTok or nil

    ---@param key string?
    ---@return TacoTipExtrasRankRecord?
    local function searchBucket(key)
        if type(key) ~= "string" or key == "" then
            return nil
        end
        local candidates = idx[key]
        if not candidates then
            return nil
        end
        local best = nil ---@type TacoTipExtrasRankRecord?
        local bestClassMatch = false
        for i = 1, #candidates do
            local row = db[candidates[i]]
            if type(row) == "table" and (tonumber(row.gs) or 0) > 0
                and type(row.name) == "string" and slower(row.name) == key then
                local rowClassMatch = (cleanClass ~= nil and row.class == cleanClass)
                if not best then
                    best = row
                    bestClassMatch = rowClassMatch
                elseif rowClassMatch and not bestClassMatch then
                    best = row
                    bestClassMatch = true
                elseif rowClassMatch == bestClassMatch
                    and (tonumber(row.timestamp) or 0) > (tonumber(best.timestamp) or 0) then
                    best = row
                end
            end
        end
        return best
    end

    ---@param suffix string?
    ---@return boolean
    local function suffixMatchesRealm(suffix)
        if type(suffix) ~= "string" or suffix == "" then
            return false
        end
        local normSuffix = slower(sgsub(suffix, "[%s%-']", ""))
        if normSuffix == "" then
            return false
        end
        if normSuffix == slower(sgsub(realmKey, "[%s%-']", "")) then
            return true
        end
        local gNorm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
        if type(gNorm) == "function" then
            local okN, nr = pcall(gNorm)
            if okN and not Core.IsSecretValue(nr) and type(nr) == "string" and nr ~= ""
                and normSuffix == slower(sgsub(nr, "[%s%-']", "")) then
                return true
            end
        end
        local gRealm = rawget(_G, "GetRealmName") --[[@as function?]]
        if type(gRealm) == "function" then
            local okR, rn = pcall(gRealm)
            if okR and not Core.IsSecretValue(rn) and type(rn) == "string" and rn ~= ""
                and normSuffix == slower(sgsub(rn, "[%s%-']", "")) then
                return true
            end
        end
        return false
    end

    local best = searchBucket(normQuery)
    if not best and sfind(normQuery, "-", 1, true) then
        local base, suffix = smatch(normQuery, "^(.-)%-([^%-]+)$")
        if base and base ~= "" and suffix and suffixMatchesRealm(suffix) then
            best = searchBucket(base)
            if not best and sfind(base, "-", 1, true) then
                best = searchBucket(sgsub(base, "%-", " "))
            end
        end
        if not best and sfind(normQuery, "-", 1, true) then
            local firstBase, restSuffix = smatch(normQuery, "^([^%-]+)%-(.+)$")
            if firstBase and firstBase ~= "" and restSuffix and suffixMatchesRealm(restSuffix) then
                best = searchBucket(firstBase)
            end
        end
        if not best and type(Core.IsForeverClient) == "function" and Core.IsForeverClient() then
            local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
            local okReg, isReg = false, false
            if type(regFn) == "function" then
                okReg, isReg = pcall(regFn)
            end
            if okReg and not Core.IsSecretValue(isReg) and isReg == true then
                local f1, f2, fRest = smatch(normQuery, "^([^%-]+)%-([^%-]+)%-(.+)$")
                if f1 and f2 and fRest and suffixMatchesRealm(fRest) then
                    best = searchBucket(f1 .. " " .. f2)
                elseif not best then
                    local spaceLeft, spaceRealm = smatch(normQuery, "^([^%-]+%s+[^%-]+)%-(.+)$")
                    if spaceLeft and spaceRealm then
                        local hasRealm = false
                        local gNorm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
                        if type(gNorm) == "function" then
                            local okN, nr = pcall(gNorm)
                            if okN and not Core.IsSecretValue(nr) and type(nr) == "string" and nr ~= "" then hasRealm = true end
                        end
                        if not hasRealm then
                            local gRealm = rawget(_G, "GetRealmName") --[[@as function?]]
                            if type(gRealm) == "function" then
                                local okR, rn = pcall(gRealm)
                                if okR and not Core.IsSecretValue(rn) and type(rn) == "string" and rn ~= "" then hasRealm = true end
                            end
                        end
                        if suffixMatchesRealm(spaceRealm) or not hasRealm then
                            best = searchBucket(spaceLeft)
                        end
                    end
                end
            end
        end
        if not best and smatch(normQuery, "^[^%-]+%-[^%-]+$") then
            best = searchBucket(sgsub(normQuery, "%-", " "))
        end
    end
    return best
end

-- The highest-GearScore records we hold, newest first on a tie.
--
-- `limit` is clamped: this feeds a network digest where every record costs
-- roughly 90 of the 255 bytes an addon message allows, so an unbounded call
-- would build a payload that cannot be sent. The clamp is the contract, not a
-- courtesy.
---@param limit integer?
---@param realm string?
---@return TacoTipExtrasRankRecord[]
function RankDB.GetTopRecords(limit, realm)
    local count = tonumber(limit) or 0
    if count <= 0 then
        return {}
    end
    if count > 10 then
        count = 10
    end
    local db, realmKey = getDB(realm)
    local cachedIdx = cachedIndices[realmKey]
    local now = safeServerTime()
    local cutoff = now > MAX_AGE_SECONDS and (now - MAX_AGE_SECONDS) or 0
    if cachedIdx and (not dirtyFlags[realmKey] or (cachedIdx.total or 0) > LARGE_REALM_THRESHOLD) then
        local allList = cachedIdx.all or {}
        local top = {}
        for index = 1, #allList do
            local entry = allList[index]
            if type(entry) == "table" and entry.guid and db[entry.guid] == entry
                and (cutoff == 0 or (entry.timestamp or 0) >= cutoff) then
                top[#top + 1] = entry
                if #top >= count then
                    break
                end
            end
        end
        return top
    end
    local top = {}
    for _, entry in pairs(db) do
        if type(entry) == "table" and type(entry.gs) == "number" and (entry.timestamp or 0) >= cutoff then
            if #top < count or sortComparator(entry, top[#top]) then
                local pos = #top + 1
                while pos > 1 and sortComparator(entry, top[pos - 1]) do
                    pos = pos - 1
                end
                table.insert(top, pos, entry)
                if #top > count then
                    top[count + 1] = nil
                end
            end
        end
    end
    return top
end

---@param realm string?
---@param tab string?
---@param classFilter string?
---@param searchQuery string?
---@param guildFilter string?
---@return TacoTipExtrasRankRecord[] list, integer count
function RankDB.GetLeaderboard(realm, tab, classFilter, searchQuery, guildFilter)
    local indices = RankDB.BuildSortedIndices(realm)
    local sourceList

    local t = type(tab) == "string" and slower(tab) or "all"
    local targetFaction = nil
    if t == "alliance" then
        sourceList = indices.alliance
        targetFaction = "Alliance"
    elseif t == "horde" then
        sourceList = indices.horde
        targetFaction = "Horde"
    else
        sourceList = indices.all
    end

    local hasClass = classFilter ~= nil and type(classFilter) == "string" and classFilter ~= "" and classFilter ~= "ALL"
    local hasQuery = searchQuery ~= nil and type(searchQuery) == "string" and smatch(searchQuery, "%S") ~= nil
    local queryPattern = (hasQuery and searchQuery) and slower(searchQuery) or nil
    -- Guild text filter (Stage 3): substring, case-insensitive plain find --
    -- the same shape as the name search above. Optional-positional: nil (or
    -- blank) means unchanged behaviour and every existing caller keeps
    -- working. Unguilded ("") rows survive whenever no filter is active.
    local hasGuild = guildFilter ~= nil and type(guildFilter) == "string" and smatch(guildFilter, "%S") ~= nil
    local guildPattern = (hasGuild and guildFilter) and slower(guildFilter) or nil

    if not hasClass and not hasQuery and not hasGuild then
        return sourceList, #sourceList
    end

    if hasClass and classFilter then
        local cList = indices.byClass and indices.byClass[classFilter]
        if not cList then
            return {}, 0
        end
        if not targetFaction and not hasQuery and not hasGuild then
            return cList, #cList
        end
        -- Faction + class (and/or text filters): iterate the smaller class list
        -- instead of scanning the entire faction list.
        local filtered = {}
        local filteredN = 0
        for i = 1, #cList do
            local entry = cList[i]
            local match = true
            if targetFaction and entry.faction ~= targetFaction then
                match = false
            end
            if match and queryPattern then
                local n = slower(entry.name or "")
                if not sfind(n, queryPattern, 1, true) then
                    match = false
                end
            end
            if match and guildPattern then
                local g = slower(entry.guild or "")
                if not sfind(g, guildPattern, 1, true) then
                    match = false
                end
            end
            if match then
                filteredN = filteredN + 1
                filtered[filteredN] = entry
            end
        end
        return filtered, filteredN
    end

    local filtered = {}
    local filteredN = 0
    for i = 1, #sourceList do
        local entry = sourceList[i]
        local match = true
        if queryPattern then
            local n = slower(entry.name or "")
            if not sfind(n, queryPattern, 1, true) then
                match = false
            end
        end
        if match and guildPattern then
            local g = slower(entry.guild or "")
            if not sfind(g, guildPattern, 1, true) then
                match = false
            end
        end
        if match then
            filteredN = filteredN + 1
            filtered[filteredN] = entry
        end
    end

    return filtered, filteredN
end

---@param realm string?
---@param maxAgeDays number?
---@param maxCapacity integer?
---@return integer
function RankDB.PruneStaleRecords(realm, maxAgeDays, maxCapacity)
    if isFutureSchema() then
        return 0
    end
    local db, realmKey = getDB(realm)
    local ageLimit = (maxAgeDays or MAX_AGE_DAYS) * 24 * 3600
    local cap = maxCapacity or MAX_CAPACITY
    local now = safeServerTime()
    local cutoff = now > ageLimit and (now - ageLimit) or 0

    local removed = 0
    local survivingCount = 0

    for guid, entry in pairs(db) do
        if type(entry) ~= "table" or (entry.timestamp or 0) < cutoff then
            db[guid] = nil
            removed = removed + 1
        else
            survivingCount = survivingCount + 1
        end
    end

    if survivingCount > cap then
        local evictGuids = {}
        for guid in pairs(db) do
            evictGuids[#evictGuids + 1] = guid
        end
        ---@param a string
        ---@param b string
        ---@return boolean
        table.sort(evictGuids, function(a, b)
            local ea, eb = db[a], db[b]
            local ta = (type(ea) == "table" and tonumber(ea.timestamp)) or 0
            local tb = (type(eb) == "table" and tonumber(eb.timestamp)) or 0
            if ta ~= tb then
                return ta < tb
            end
            return a < b
        end)
        local toEvict = survivingCount - cap
        for i = 1, toEvict do
            local g = evictGuids[i]
            if g and db[g] ~= nil then
                db[g] = nil
                removed = removed + 1
            end
        end
    end

    if removed > 0 then
        dirtyFlags[realmKey] = true
        dirtyCount[realmKey] = (dirtyCount[realmKey] or 0) + removed
        nameIndex[realmKey] = nil
    end

    -- Keep the amortized bookkeeping exact. The survivors of this pass are
    -- exactly min(survivingCount, cap) rows, and the heap snapshot is stale by
    -- definition of a removal pass -- PruneAllRealms reads the count here to
    -- decide whether the realm key itself is dead.
    entryCount[realmKey] = math.min(survivingCount, cap)
    oldestHeap[realmKey] = nil

    return removed
end

-- ---------------------------------------------------------------------------
-- Stage 4: bounded persisted gear
-- ---------------------------------------------------------------------------

---@param realm string?
---@return table<string, TacoTipExtrasGearSnapshot>, string
local function getGearDB(realm)
    local realmKey = getRealmKey(realm)
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        g["TacoTipExtrasDB"] = {}
    end
    local root = g["TacoTipExtrasDB"]
    ensureUnpacked(root)
    if type(root["gear"]) ~= "table" then
        root["gear"] = {}
    end
    migrateLegacyDefaultRealm(root, realmKey)
    if type(root["gear"][realmKey]) ~= "table" then
        root["gear"][realmKey] = {}
    end
    return root["gear"][realmKey] --[[@as table<string, table>]], realmKey
end

-- Amortized capacity bookkeeping for the GEAR table, in the same shape as the
-- rank table's bookkeeping above.
--
-- The gear table had a documented capacity (2,000 rows per realm) but only
-- ENFORCED it at prune time -- login, or the SAVED_VARIABLES_TOO_LARGE
-- response. Between two prunes the table grew without bound: every inbound D
-- answer added a row, so a session that received many answers could push the
-- persisted gear far past the budget the table is supposed to hold, and that
-- table is the file the client writes synchronously at logout.
--
-- The enforcement therefore happens AT INSERT, and it mirrors the rank
-- table's: an exact per-realm count, and a lazy binary min-heap of
-- {ts, guid} candidates so the oldest row can be found without walking the
-- table on every insert. The heap is built at most once per realm per
-- session, and only when a realm is actually over its cap -- a settlement
-- that never nears the cap never builds it at all.
-- Build the gear heap from the live rows: one pairs() walk, at most once per
-- session per realm plus once after each wholesale removal.
---@param realmKey string
---@param db table<string, TacoTipExtrasGearSnapshot>
---@return TacoTipExtrasMinHeap
local function ensureGearOldestHeap(realmKey, db)
    local heap = gearOldestHeap[realmKey]
    if heap then
        return heap
    end
    local tsArr, guidArr = {}, {}
    local n = 0
    for guid, entry in pairs(db) do
        ---@cast guid string
        n = n + 1
        tsArr[n] = (type(entry) == "table" and tonumber(entry.t) or 0)
        guidArr[n] = guid
    end
    heap = { ts = tsArr, guid = guidArr, n = n }
    for i = math.floor(n / 2), 1, -1 do
        heapDown(heap, i)
    end
    gearOldestHeap[realmKey] = heap
    return heap
end

local function localPlayerGUID()
    return safeUnitGUID("player")
end

local GEAR_SLOT_ALLOWED = {}
for _, slot in ipairs(RankDB.GEAR_SLOTS) do
    GEAR_SLOT_ALLOWED[slot] = true
end

local function gearSlotAllowed()
    return GEAR_SLOT_ALLOWED
end

-- Parse a sparse slot=itemID run into canonical order. Strict per pair:
-- decimal slot and id, slot a REQUIRED_SLOTS member, id a positive integer;
-- anything else skips the pair (a ";" inside a blob can never match, so a
-- framing smuggler degrades to a dropped pair, never a shifted stride).
-- Duplicate slots keep the FIRST (stable -- the equal-t fill-gaps path and
-- the multi-chunk path both depend on it). Returns the ordered pair list and
-- the canonical string, or nil when no pair survives.
---@param ids string?
---@return string[]? ordered, string? canonical
function RankDB.ParseGearIDs(ids)
    if type(ids) ~= "string" or ids == "" then
        return nil
    end
    local allowed = gearSlotAllowed()
    local seen = {}
    for pair in ids:gmatch("[^,]+") do
        local slotText, itemText = pair:match("^(%d+)=(%d+)$")
        local slot, item = tonumber(slotText), tonumber(itemText)
        if slot and item and allowed[slot] and item > 0
            and item == math.floor(item) and seen[slot] == nil then
            seen[slot] = item
        end
    end
    local ordered = {}
    for _, slot in ipairs(RankDB.GEAR_SLOTS) do
        if seen[slot] then
            ordered[#ordered + 1] = slot .. "=" .. seen[slot]
        end
    end
    if #ordered == 0 then
        return nil
    end
    return ordered, table.concat(ordered, ",")
end

-- Read-only by design: unlike getDB/getGearDB, a read never creates a realm
-- table, so probing for gear cannot orphan one.
---@param guid string?
---@param realm string?
---@return TacoTipExtrasGearSnapshot?
function RankDB.GetGear(guid, realm)
    if Core.IsSecretValue(guid) or type(guid) ~= "string" or guid == "" then
        return nil
    end
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        return nil
    end
    local root = g["TacoTipExtrasDB"] --[[@as TacoTipExtrasSavedDB]]
    ensureUnpacked(root)
    local gear = root.gear
    if type(gear) ~= "table" then
        return nil
    end
    local resolvedRealm = getRealmKey(realm)
    migrateLegacyDefaultRealm(root, resolvedRealm)
    local db = gear[resolvedRealm]
    if type(db) ~= "table" then
        return nil
    end
    local row = db[guid]
    if type(row) ~= "table" or type(row.ids) ~= "string" then
        return nil
    end
    local out = { t = tonumber(row.t) or 0, ids = row.ids }
    if type(row.ench) == "string" and row.ench ~= "" then out.ench = row.ench end
    if type(row.gems) == "string" and row.gems ~= "" then out.gems = row.gems end
    if type(row.ils) == "string" and row.ils ~= "" then out.ils = row.ils end
    return out
end

-- Forever-gated SELF profile (v1.4.4, unreleased): lifetime Statistics
-- snapshot + derived PaperDoll stats for the logged-in character only.
-- TacoTipExtrasDB.selfProfile = { [realmKey] = { [guid] = {
--   t = <server time>, stats = { [statID] = number },
--   statNames = { [statID] = name }, derived = { ... } } } }
-- Local-only SavedVariables: never on the R;2/D wire (SerializeRecord
-- selects its 13 fields explicitly), never ranked or rendered, and no
-- pruning -- rows exist only for characters actually logged into.
-- Every field is rebuilt scalar-by-scalar from the caller's profile
-- (defense in depth: the stored tables are never the caller's tables),
-- secret-first: IsSecretValue is tested before any tonumber/compare/
-- arithmetic/store, per the AGENTS.md secret rules.
local SELF_PROFILE_MAX_STATS = 600
local SELF_PROFILE_MAX_STAT_ID = 999999
local SELF_PROFILE_MAX_STAT_VALUE = 1000000000000000 -- 1e15

RankDB.SELF_PROFILE_MAX_STATS = SELF_PROFILE_MAX_STATS

-- Derived field bounds: kind "big" -9999..9999999, "resistance"
-- -9999..99999, "rating" rounded to 2dp, -9999..9999.
local SELF_DERIVED_FIELDS = {
    { name = "str",               kind = "big" },
    { name = "agi",               kind = "big" },
    { name = "sta",               kind = "big" },
    { name = "int",               kind = "big" },
    { name = "spi",               kind = "big" },
    { name = "attackPower",       kind = "big" },
    { name = "rangedAttackPower", kind = "big" },
    { name = "armor",             kind = "big" },
    { name = "defense",           kind = "big" },
    { name = "spellPowerMin",     kind = "big" },
    { name = "spellPowerMax",     kind = "big" },
    { name = "spellHealing",      kind = "big" },
    { name = "spellPen",          kind = "big" },
    { name = "moveSpeed",         kind = "big" },
    { name = "resArcane",         kind = "resistance" },
    { name = "resFire",           kind = "resistance" },
    { name = "resFrost",          kind = "resistance" },
    { name = "resNature",         kind = "resistance" },
    { name = "resShadow",         kind = "resistance" },
    { name = "hitMelee",          kind = "rating" },
    { name = "hitSpell",          kind = "rating" },
    { name = "critMelee",         kind = "rating" },
    { name = "critRanged",        kind = "rating" },
    { name = "critSpell",         kind = "rating" },
    { name = "hasteMelee",        kind = "rating" },
    { name = "hasteRanged",       kind = "rating" },
    { name = "hasteSpell",        kind = "rating" },
    { name = "expertise",         kind = "rating" },
    { name = "armorPen",          kind = "rating" },
}

---@param t TacoTipExtrasValue?
---@return boolean
local function selfProfileTableReadable(t)
    if type(t) ~= "table" or Core.IsSecretValue(t) then
        return false
    end
    local canAccessTbl = rawget(_G, "canaccesstable") --[[@as function?]]
    if type(canAccessTbl) == "function" then
        local ok, accessible = pcall(canAccessTbl, t)
        if not ok or accessible == false then
            return false
        end
    end
    return true
end

-- A plain stat id: secret-test BEFORE tonumber/compare (a secret string
-- reports type "string", and ==/arithmetic on a secret raises). Numeric
-- strings normalise to their integer id, matching the scanner's
-- GetStatistic id handling.
---@param key TacoTipExtrasValue?
---@return integer?
local function sanitizeSelfStatID(key)
    if Core.IsSecretValue(key) then
        return nil
    end
    local n = tonumber(key)
    if not n or n ~= n or n == math.huge or n == -math.huge then
        return nil
    end
    local id = math.floor(n)
    if id < 1 or id > SELF_PROFILE_MAX_STAT_ID then
        return nil
    end
    return id
end

-- Rebuild the three self-profile parts scalar-by-scalar. Returns nil
-- parts when nothing survives, so minimal profiles pay no empty tables.
---@param profile TacoTipExtrasValue?
---@return table?, table?, table?
local function rebuildSelfProfileFields(profile)
    ---@type table<integer, integer>?, table<integer, string>?, table<string, number>?
    local cleanStats, cleanNames, cleanDerived
    if type(profile) ~= "table" or not selfProfileTableReadable(profile) then
        return nil, nil, nil
    end

    if selfProfileTableReadable(profile.stats) then
        local collected = {}
        local okIter = pcall(function()
            for key, value in pairs(profile.stats --[[@as table<TacoTipExtrasValue, TacoTipExtrasValue>]]) do
                local id = sanitizeSelfStatID(key)
                if id and collected[id] == nil then
                    local n = sanitizeNumber(value, 0, SELF_PROFILE_MAX_STAT_VALUE)
                    if n then
                        collected[id] = math.floor(n)
                    end
                end
            end
        end)
        if okIter and next(collected) ~= nil then
            local ids = {}
            for id in pairs(collected) do ids[#ids + 1] = id end
            table.sort(ids)
            cleanStats = {}
            for i = 1, math.min(#ids, SELF_PROFILE_MAX_STATS) do
                cleanStats[ids[i]] = collected[ids[i]]
            end
        end
    end

    if selfProfileTableReadable(profile.statNames) then
        local collected = {}
        local okIter = pcall(function()
            for key, value in pairs(profile.statNames --[[@as table<TacoTipExtrasValue, TacoTipExtrasValue>]]) do
                local id = sanitizeSelfStatID(key)
                if id and collected[id] == nil then
                    -- A bad name drops the NAME only, never the numeric
                    -- value: names are optional annotations (text-valued
                    -- statistics stay identifiable through them), the same
                    -- nil-omit precedent as faction/guildRank above.
                    collected[id] = sanitizeDisplayString(value, 64)
                end
            end
        end)
        if okIter then
            local ids = {}
            for id, name in pairs(collected) do
                if name then ids[#ids + 1] = id end
            end
            if #ids > 0 then
                table.sort(ids)
                cleanNames = {}
                for i = 1, math.min(#ids, SELF_PROFILE_MAX_STATS) do
                    cleanNames[ids[i]] = collected[ids[i]]
                end
            end
        end
    end

    if selfProfileTableReadable(profile.derived) then
        local raw = profile.derived --[[@as table<string, TacoTipExtrasValue?>]]
        for _, field in ipairs(SELF_DERIVED_FIELDS) do
            local minVal, maxVal = -9999, 9999999
            if field.kind == "resistance" then
                maxVal = 99999
            elseif field.kind == "rating" then
                maxVal = 9999
            end
            local n = sanitizeNumber(raw[field.name], -9999, 9999999)
            if n then
                if field.kind == "rating" then
                    n = math.floor(n * 100 + 0.5) / 100
                end
                if n >= minVal and n <= maxVal then
                    if not cleanDerived then cleanDerived = {} end
                    cleanDerived[field.name] = n
                end
            end
        end
    end

    return cleanStats, cleanNames, cleanDerived
end

---@param realm string?
---@return table, string
local function getSelfProfileDB(realm)
    local realmKey = getRealmKey(realm)
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        g["TacoTipExtrasDB"] = {}
    end
    local root = g["TacoTipExtrasDB"]
    if type(root["selfProfile"]) ~= "table" then
        root["selfProfile"] = {}
    end
    migrateLegacyDefaultRealm(root, realmKey)
    if type(root["selfProfile"][realmKey]) ~= "table" then
        root["selfProfile"][realmKey] = {}
    end
    return root["selfProfile"][realmKey] --[[@as table<string, table>]], realmKey
end

---@param realmKey string?
---@param guid string?
---@param profile table?
---@return boolean ok, string? err
function RankDB.StoreSelfProfile(realmKey, guid, profile)
    if isFutureSchema() then
        return false, "future-schema"
    end
    if Core.IsSecretValue(guid) or type(guid) ~= "string" then
        return false, "bad-guid"
    end
    local cleanGuid = guid:gsub("[%c;]", ""):match("^%s*(.-)%s*$") or ""
    if cleanGuid == "" or #cleanGuid > 128 then
        return false, "bad-guid"
    end
    if type(profile) ~= "table" then
        return false, "bad-profile"
    end
    local cleanStats, cleanNames, cleanDerived = rebuildSelfProfileFields(profile)
    local db = getSelfProfileDB(realmKey)
    if profile.preserveExistingStats and not cleanStats and not cleanNames then
        local prev = db[cleanGuid] --[[@as table?]]
        if type(prev) == "table" then
            if validatedSelfProfileGUIDs[cleanGuid] then
                if type(prev.stats) == "table" then cleanStats = prev.stats --[[@as table<integer, number|string>]] end
                if type(prev.statNames) == "table" then cleanNames = prev.statNames --[[@as table<integer, string>]] end
            else
                local prevStats, prevNames = rebuildSelfProfileFields(prev)
                cleanStats = prevStats
                cleanNames = prevNames
                validatedSelfProfileGUIDs[cleanGuid] = true
            end
        end
    elseif cleanStats or cleanNames then
        validatedSelfProfileGUIDs[cleanGuid] = true
    end
    if not cleanStats and not cleanNames and not cleanDerived then
        return false, "empty"
    end
    local now = 0
    local getServerTime = rawget(_G, "GetServerTime") --[[@as function?]]
    if type(getServerTime) == "function" then
        local okNow, tNow = pcall(getServerTime)
        if okNow and not Core.IsSecretValue(tNow) and type(tNow) == "number" then
            now = math.floor(tNow)
        end
    end
    local stamp = sanitizeNumber(profile.t, 0, now > 0 and (now + 300) or nil)
    if type(stamp) == "number" and stamp > 0 then
        stamp = math.floor(stamp)
    else
        stamp = now
    end
    local record = { t = stamp }
    if cleanStats then record.stats = cleanStats end
    if cleanNames then record.statNames = cleanNames end
    if cleanDerived then record.derived = cleanDerived end
    db[cleanGuid] = record
    return true
end

---@param realmKey string?
---@param guid string?
---@return table?
function RankDB.GetSelfProfile(realmKey, guid)
    if Core.IsSecretValue(guid) or type(guid) ~= "string" or guid == "" then
        return nil
    end
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        return nil
    end
    local selfProfile = g["TacoTipExtrasDB"].selfProfile --[[@as table?]]
    if type(selfProfile) ~= "table" then
        return nil
    end
    local resolvedRealm = getRealmKey(realmKey)
    migrateLegacyDefaultRealm(g["TacoTipExtrasDB"], resolvedRealm)
    local db = selfProfile[resolvedRealm] --[[@as table?]]
    if type(db) ~= "table" then
        return nil
    end
    local row = db[guid] --[[@as table?]]
    if type(row) ~= "table" then
        return nil
    end
    local cleanStats, cleanNames, cleanDerived = rebuildSelfProfileFields(row)
    if not cleanStats and not cleanNames and not cleanDerived then
        return nil
    end
    local stamp = 0
    if type(row.t) == "number" and not Core.IsSecretValue(row.t)
        and row.t == row.t and row.t ~= math.huge and row.t ~= -math.huge and row.t > 0 then
        stamp = math.floor(row.t)
    end
    local out = { t = stamp }
    if cleanStats then out.stats = cleanStats end
    if cleanNames then out.statNames = cleanNames end
    if cleanDerived then out.derived = cleanDerived end
    return out
end

---@param slotMap table<integer, integer>
---@return string
local function rebuildGearRun(slotMap)
    local ordered = {}
    for _, slot in ipairs(RankDB.GEAR_SLOTS) do
        if slotMap[slot] then
            ordered[#ordered + 1] = slot .. "=" .. slotMap[slot]
        end
    end
    return table.concat(ordered, ",")
end

---@param ids string
---@return table<integer, integer>
local function mapGearRun(ids)
    -- Canonical-run splitter only (stored ids, equal-t ordered lists): no
    -- validation, only splitting. Duplicate slots keep the FIRST, mirroring
    -- ParseGearIDs above -- inputs are canonical on both paths (no dupes
    -- possible), so this only pins the invariant.
    local slotMap = {}
    for pair in ids:gmatch("[^,]+") do
        local slotText, itemText = pair:match("^(%d+)=(%d+)$")
        local slot, item = tonumber(slotText), tonumber(itemText)
        if slot and item and slotMap[slot] == nil then
            slotMap[slot] = item
        end
    end
    return slotMap
end

-- Store one gear row. Dedup on the sender timestamp: an older D never
-- overwrites (stale), an equal-t D fills only slots it does not already hold
-- (first wins on ties -- and the multi-chunk path depends on it, since every
-- chunk of one answer carries the same t with a disjoint slot set), a newer
-- D overwrites slot-by-slot and keeps unmentioned stored slots (partial
-- delivery never loses data; staleness is bounded by the age prune). A
-- missing t stamps 0, which never overwrites an existing row but still files
-- when nothing is stored yet.
---@param raw TacoTipExtrasValue?
---@return string?
local function sanitizeGearEnchants(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local allowed = gearSlotAllowed()
    local seen = {}
    for pair in raw:gmatch("[^,]+") do
        local slotText, enchText = pair:match("^(%d+)=(%d+)$")
        local slot, eid = tonumber(slotText), tonumber(enchText)
        if slot and eid and allowed[slot] and eid > 0 and eid == math.floor(eid) and seen[slot] == nil then
            seen[slot] = eid
        end
    end
    local out = {}
    for _, slot in ipairs(RankDB.GEAR_SLOTS) do
        if seen[slot] then
            out[#out + 1] = slot .. "=" .. seen[slot]
        end
    end
    if #out == 0 then return nil end
    return table.concat(out, ",")
end

---@param raw TacoTipExtrasValue?
---@return string?
local function sanitizeGearGems(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local allowed = gearSlotAllowed()
    local seen = {}
    for pair in raw:gmatch("[^,]+") do
        local slotText, gemText = pair:match("^(%d+)=(.+)$")
        local slot = tonumber(slotText)
        if slot and allowed[slot] and gemText and seen[slot] == nil then
            local validGems = {}
            for gStr in gemText:gmatch("[^:]+") do
                local gid = tonumber(gStr)
                if gid and gid > 0 and gid == math.floor(gid) and #validGems < 4 then
                    validGems[#validGems + 1] = tostring(gid)
                end
            end
            if #validGems > 0 then
                seen[slot] = table.concat(validGems, ":")
            end
        end
    end
    local out = {}
    for _, slot in ipairs(RankDB.GEAR_SLOTS) do
        if seen[slot] then
            out[#out + 1] = slot .. "=" .. seen[slot]
        end
    end
    if #out == 0 then return nil end
    return table.concat(out, ",")
end

-- v1.4.4 Tier-1 local-only per-slot effective item level run, same strict
-- per-pair discipline as sanitizeGearEnchants above: decimal slot a
-- REQUIRED_SLOTS member, integer level 1..MAX_ILVL, first pair per slot wins,
-- canonical ascending rebuild, nil when no pair survives. Never on the D wire.
---@param raw TacoTipExtrasValue?
---@return string?
local function sanitizeGearIls(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local allowed = gearSlotAllowed()
    local seen = {}
    for pair in raw:gmatch("[^,]+") do
        local slotText, ilText = pair:match("^(%d+)=(%d+)$")
        local slot, ilvl = tonumber(slotText), tonumber(ilText)
        if slot and ilvl and allowed[slot] and ilvl >= 1 and ilvl <= MAX_ILVL
            and ilvl == math.floor(ilvl) and seen[slot] == nil then
            seen[slot] = ilvl
        end
    end
    local out = {}
    for _, slot in ipairs(RankDB.GEAR_SLOTS) do
        if seen[slot] then
            out[#out + 1] = slot .. "=" .. seen[slot]
        end
    end
    if #out == 0 then return nil end
    return table.concat(out, ",")
end

---@param guid string?
---@param t number?
---@param ids string?
---@param realm string?
---@param extras table?
---@return boolean stored, string? reason
function RankDB.StoreGear(guid, t, ids, realm, extras)
    if isFutureSchema() then
        return false, "future-schema"
    end
    if Core.IsSecretValue(guid) or type(guid) ~= "string" then
        return false, "bad-guid"
    end
    local clean = guid:gsub("[%c;]", ""):match("^%s*(.-)%s*$") or ""
    if clean == "" or #clean > 128 then
        return false, "bad-guid"
    end
    local stamp = math.floor(tonumber(t) or 0)
    if stamp ~= stamp or stamp < 0 or stamp == math.huge then
        stamp = 0
    end
    -- Future-t clamp mirrors the rank timestamp bound (ValidateRecord
    -- sanitizeNumber(record.timestamp, 0, now + 300)): a far-future D would
    -- otherwise pin the row nearly immortal (stale forever, age-prune never
    -- collects, count eviction takes it last). Values past now+300 file as
    -- now, so a later honest D is equal-or-newer, never permanently stale.
    do
        local now = safeServerTime()
        if now > 0 and stamp > now + 300 then
            stamp = now
        end
    end
    local ordered = RankDB.ParseGearIDs(ids)
    if not ordered then
        return false, "empty"
    end
    local cleanEnch = type(extras) == "table" and sanitizeGearEnchants(extras.ench) or nil
    local cleanGems = type(extras) == "table" and sanitizeGearGems(extras.gems) or nil
    local cleanIls = type(extras) == "table" and sanitizeGearIls(extras.ils) or nil
    local replaceMode = (type(extras) == "table" and extras.replace == true)
    local db, realmKey = getGearDB(realm)
    local existing = db[clean]
    if type(existing) == "table" and type(existing.t) == "number" then
        if stamp < existing.t then
            return false, "stale"
        end
        if stamp == existing.t and type(existing.ids) == "string" then
            if replaceMode then
                local repMap = {}
                for _, pair in ipairs(ordered) do
                    local slotText, itemText = pair:match("^(%d+)=(%d+)$")
                    local slot = tonumber(slotText)
                    local itemID = tonumber(itemText)
                    if slot and itemID then
                        repMap[slot] = itemID
                    end
                end
                local repIds = rebuildGearRun(repMap)
                if existing.ids == repIds and existing.ench == cleanEnch
                    and existing.gems == cleanGems and existing.ils == cleanIls then
                    return true, "unchanged"
                end
                existing.ids = repIds
                existing.ench = cleanEnch
                existing.gems = cleanGems
                existing.ils = cleanIls
                return true, "stored"
            end
            local slotMap = mapGearRun(existing.ids) or {}
            local changedSlots = {}
            local changed = false
            for _, pair in ipairs(ordered) do
                local slotText, itemText = pair:match("^(%d+)=(%d+)$")
                local slot = tonumber(slotText)
                local itemID = tonumber(itemText)
                if slot and itemID then
                    if slotMap[slot] == nil then
                        slotMap[slot] = itemID
                        changed = true
                    elseif slotMap[slot] ~= itemID then
                        slotMap[slot] = itemID
                        changedSlots[slot] = true
                        changed = true
                    end
                end
            end
            local function stripSameStampExtras(extraStr)
                if type(extraStr) ~= "string" or extraStr == "" or next(changedSlots) == nil then
                    return extraStr
                end
                local kept = {}
                for part in extraStr:gmatch("[^,]+") do
                    local sText = part:match("^(%d+)=")
                    local sNum = sText and tonumber(sText)
                    if not sNum or not changedSlots[sNum] then
                        kept[#kept + 1] = part
                    end
                end
                if #kept == 0 then return nil end
                return table.concat(kept, ",")
            end
            local function mergeExtraRun(existingStr, incomingStr)
                local baseStr = stripSameStampExtras(existingStr)
                if type(incomingStr) ~= "string" or incomingStr == "" then
                    return baseStr
                end
                if type(baseStr) ~= "string" or baseStr == "" then
                    return incomingStr
                end
                local merged = {}
                for part in baseStr:gmatch("[^,]+") do
                    local sText, vText = part:match("^(%d+)=(.+)$")
                    local sNum = sText and tonumber(sText)
                    if sNum and vText then merged[sNum] = vText end
                end
                for part in incomingStr:gmatch("[^,]+") do
                    local sText, vText = part:match("^(%d+)=(.+)$")
                    local sNum = sText and tonumber(sText)
                    if sNum and vText then merged[sNum] = vText end
                end
                local out = {}
                for _, s in ipairs(RankDB.GEAR_SLOTS) do
                    if merged[s] then out[#out + 1] = s .. "=" .. merged[s] end
                end
                return #out > 0 and table.concat(out, ",") or nil
            end
            local nextEnch = cleanEnch and mergeExtraRun(existing.ench, cleanEnch) or stripSameStampExtras(existing.ench)
            local nextGems = cleanGems and mergeExtraRun(existing.gems, cleanGems) or stripSameStampExtras(existing.gems)
            local nextIls = cleanIls and mergeExtraRun(existing.ils, cleanIls) or stripSameStampExtras(existing.ils)
            local extrasChanged = (nextEnch ~= existing.ench)
                or (nextGems ~= existing.gems)
                or (nextIls ~= existing.ils)
            if not changed and not extrasChanged then
                return true, "unchanged"
            end
            existing.ids = rebuildGearRun(slotMap)
            existing.ench = nextEnch
            existing.gems = nextGems
            existing.ils = nextIls
            return true, "filled"
        end
    end
    ---@param extraStr string?
    ---@param changedSlots table<integer, boolean>
    ---@return string?
    local function stripChangedExtraSlots(extraStr, changedSlots)
        if type(extraStr) ~= "string" or extraStr == "" or next(changedSlots) == nil then
            return extraStr
        end
        local kept = {}
        for part in extraStr:gmatch("[^,]+") do
            local sText = part:match("^(%d+)=")
            local sNum = sText and tonumber(sText)
            if not sNum or not changedSlots[sNum] then
                kept[#kept + 1] = part
            end
        end
        if #kept == 0 then
            return nil
        end
        return table.concat(kept, ",")
    end

    local slotMap = {}
    local changedSlots = {}
    if not replaceMode and type(existing) == "table" and type(existing.ids) == "string" then
        slotMap = mapGearRun(existing.ids)
    end
    for _, pair in ipairs(ordered) do
        local slotText, itemText = pair:match("^(%d+)=(%d+)$")
        local slot = tonumber(slotText)
        local itemID = tonumber(itemText)
        if slot and itemID then
            if slotMap[slot] ~= nil and slotMap[slot] ~= itemID then
                changedSlots[slot] = true
            end
            slotMap[slot] = itemID
        end
    end
    local newIds = rebuildGearRun(slotMap)
    if type(existing) == "table" and existing.ids == newIds then
        existing.t = stamp
        if replaceMode then
            existing.ench = cleanEnch
            existing.gems = cleanGems
            existing.ils = cleanIls
        else
            local function mergeExtraRun2(existingStr, incomingStr)
                local baseStr = stripChangedExtraSlots(existingStr, changedSlots)
                if type(incomingStr) ~= "string" or incomingStr == "" then
                    return baseStr
                end
                if type(baseStr) ~= "string" or baseStr == "" then
                    return incomingStr
                end
                local merged = {}
                for part in baseStr:gmatch("[^,]+") do
                    local sText, vText = part:match("^(%d+)=(.+)$")
                    local sNum = sText and tonumber(sText)
                    if sNum and vText then merged[sNum] = vText end
                end
                for part in incomingStr:gmatch("[^,]+") do
                    local sText, vText = part:match("^(%d+)=(.+)$")
                    local sNum = sText and tonumber(sText)
                    if sNum and vText then merged[sNum] = vText end
                end
                local out = {}
                for _, s in ipairs(RankDB.GEAR_SLOTS) do
                    if merged[s] then out[#out + 1] = s .. "=" .. merged[s] end
                end
                return #out > 0 and table.concat(out, ",") or nil
            end
            if cleanEnch then
                existing.ench = mergeExtraRun2(existing.ench, cleanEnch)
            elseif next(changedSlots) ~= nil then
                existing.ench = stripChangedExtraSlots(existing.ench, changedSlots)
            end
            if cleanGems then
                existing.gems = mergeExtraRun2(existing.gems, cleanGems)
            elseif next(changedSlots) ~= nil then
                existing.gems = stripChangedExtraSlots(existing.gems, changedSlots)
            end
            if cleanIls then
                existing.ils = mergeExtraRun2(existing.ils, cleanIls)
            elseif next(changedSlots) ~= nil then
                existing.ils = stripChangedExtraSlots(existing.ils, changedSlots)
            end
        end
        return true, "stored"
    end
    -- Enforce the documented capacity AT INSERT, not only at the next prune.
    --
    -- The same amortized shape as the rank table: the exact row count is
    -- seeded once per realm and then maintained, and the oldest-first
    -- eviction runs off a lazy heap instead of a per-insert pairs() scan.
    -- The semantics are the ones the prune pass already applies: oldest
    -- timestamp first, never more than GEAR_MAX_ENTRIES rows per realm, and
    -- the owner's own guid exempt from COUNT eviction (it is re-persisted
    -- on every own scan) but never from the age prune.
    --
    -- The count is seeded BEFORE the write, exactly as the rank table does
    -- it: seeding after the write would count the new row twice and evict
    -- one row too many.
    if gearEntryCount[realmKey] == nil then
        local seeded = 0
        for _ in pairs(db) do
            seeded = seeded + 1
        end
        gearEntryCount[realmKey] = seeded
    end
    local isNewRow = existing == nil
    if isNewRow then
        gearEntryCount[realmKey] = gearEntryCount[realmKey] + 1
    end

    local rowObj = { t = stamp, ids = newIds }
    if cleanEnch then
        rowObj.ench = cleanEnch
    elseif not replaceMode and type(existing) == "table" and type(existing.ench) == "string" and existing.ench ~= "" then
        rowObj.ench = stripChangedExtraSlots(existing.ench, changedSlots)
    end
    if cleanGems then
        rowObj.gems = cleanGems
    elseif not replaceMode and type(existing) == "table" and type(existing.gems) == "string" and existing.gems ~= "" then
        rowObj.gems = stripChangedExtraSlots(existing.gems, changedSlots)
    end
    if cleanIls then
        rowObj.ils = cleanIls
    elseif not replaceMode and type(existing) == "table" and type(existing.ils) == "string" and existing.ils ~= "" then
        rowObj.ils = stripChangedExtraSlots(existing.ils, changedSlots)
    end
    db[clean] = rowObj

    if gearEntryCount[realmKey] > RankDB.GEAR_MAX_ENTRIES then
        local heapExisted = gearOldestHeap[realmKey] ~= nil
        local heap = ensureGearOldestHeap(realmKey, db)
        -- A heap built right now already walked the table that contains this
        -- new row; only a heap that survived from an earlier insert needs the
        -- push.
        if isNewRow and heapExisted then
            heapPush(heap, stamp, clean)
        end
        local localGuid = localPlayerGUID()
        local gearRebuiltOnce = false
        local gearEvictedInPass = 0
        while gearEntryCount[realmKey] > RankDB.GEAR_MAX_ENTRIES do
            if heap.n == 0 then
                if gearRebuiltOnce and gearEvictedInPass == 0 then
                    local measured = 0
                    for _ in pairs(db) do
                        measured = measured + 1
                    end
                    gearEntryCount[realmKey] = measured
                    break
                end
                gearRebuiltOnce = true
                gearEvictedInPass = 0
                gearOldestHeap[realmKey] = nil
                heap = ensureGearOldestHeap(realmKey, db)
                if heap.n == 0 then
                    -- The count claims over capacity but no rows remain to
                    -- evict: the bookkeeping is wrong, not the data.
                    -- Re-measure and stop -- correctness here is self-healing,
                    -- never unbounded.
                    local measured = 0
                    for _ in pairs(db) do
                        measured = measured + 1
                    end
                    gearEntryCount[realmKey] = measured
                    break
                end
            end
            local oldestTs, oldestGuid = heapPop(heap)

            local row = db[oldestGuid]
            if row ~= nil then
                local rowTs = type(row) == "table" and tonumber(row.t) or nil
                if rowTs == nil then
                    -- Not a row this file could have written (non-table junk
                    -- or a timestamp-less row cannot rank into oldest-order).
                    -- Drop it and keep the count honest.
                    db[oldestGuid] = nil
                    gearEntryCount[realmKey] = gearEntryCount[realmKey] - 1
                    gearEvictedInPass = gearEvictedInPass + 1
                elseif rowTs ~= oldestTs then
                    -- Forward-replaced row: re-file the candidate with the
                    -- live timestamp rather than evicting newer data.
                    heapPush(heap, rowTs, oldestGuid)
                elseif oldestGuid ~= localGuid then
                    db[oldestGuid] = nil
                    gearEntryCount[realmKey] = gearEntryCount[realmKey] - 1
                    gearEvictedInPass = gearEvictedInPass + 1
                end
            end
            -- row == nil: a stale entry -- the row already left the table
            -- through a prune or a purge. Nothing to do but keep popping.
        end
    end

    if existing then
        return true, "merged"
    end
    return true, "stored"
end

-- One realm's gear prune: the age window first, then oldest-t-first count
-- eviction down to the cap. The owner's own guid is exempt from COUNT
-- eviction (it is re-persisted on every own scan) but never from the age
-- prune -- a 30-day-absent local row is correctly dead. Returns removals.
---@param realmKey string
---@param gearRoot table
---@param maxAgeDays number
---@param cap integer
---@return integer
local function pruneGearRealm(realmKey, gearRoot, maxAgeDays, cap)
    local db = gearRoot[realmKey] --[[@as table<string, TacoTipExtrasGearSnapshot>?]]
    if type(db) ~= "table" then
        return 0
    end
    local now = GetServerTime and GetServerTime() or 0
    local ageLimit = (maxAgeDays or MAX_AGE_DAYS) * 24 * 3600
    local cutoff = now > ageLimit and (now - ageLimit) or 0
    local localGuid = localPlayerGUID()

    local removed = 0
    local survivingCount = 0
    for guid, row in pairs(db) do
        local stamp = type(row) == "table" and tonumber(row.t) or 0
        if (stamp or 0) < cutoff then
            db[guid] = nil
            removed = removed + 1
        else
            survivingCount = survivingCount + 1
        end
    end

    if survivingCount > cap then
        local evictGuids = {}
        for guid in pairs(db) do
            evictGuids[#evictGuids + 1] = guid
        end
        ---@param a string
        ---@param b string
        ---@return boolean
        table.sort(evictGuids, function(a, b)
            local ra, rb = db[a], db[b]
            local ta = (type(ra) == "table" and tonumber(ra.t)) or 0
            local tb = (type(rb) == "table" and tonumber(rb.t)) or 0
            if ta ~= tb then
                return ta < tb
            end
            return a < b
        end)
        local over = survivingCount - cap
        for i = 1, #evictGuids do
            if over <= 0 then
                break
            end
            local g = evictGuids[i]
            if g ~= localGuid and db[g] ~= nil then
                db[g] = nil
                removed = removed + 1
                over = over - 1
            end
        end
    end
    return removed
end

-- Every gear realm with the same window as ranks and a cap proportional to
-- GEAR_MAX_ENTRIES (defaults 30 days / 15,000 rows; the aggressive pass
-- arrives with MAX_CAPACITY / 2, halving gear to 7,500). Emptied realm keys
-- are deleted, never orphaned. Returns total gear removals; the caller folds
-- realm deletions into its own counter.
---@param gearRoot table
---@param maxAgeDays number?
---@param maxCapacity integer?
---@return integer
local function pruneAllGear(gearRoot, maxAgeDays, maxCapacity)
    local ageDays = maxAgeDays or MAX_AGE_DAYS
    local gearCap = RankDB.GEAR_MAX_ENTRIES or 15000
    local cap
    if maxCapacity ~= nil and MAX_CAPACITY > 0 then
        cap = math.floor(gearCap * (maxCapacity / MAX_CAPACITY))
    else
        cap = gearCap
    end
    if cap < 1 then
        cap = 1
    end
    local removed = 0
    local realmKeys = {}
    for key in pairs(gearRoot --[[@as table<string, table>]]) do
        realmKeys[#realmKeys + 1] = key
    end
    for _, realmKey in ipairs(realmKeys) do
        if type(gearRoot[realmKey]) ~= "table" then
            gearRoot[realmKey] = nil
            forgetGearBookkeeping(realmKey)
        else
            removed = removed + pruneGearRealm(realmKey, gearRoot, ageDays, cap)
            -- The prune removed rows wholesale, so the amortized count and the
            -- heap snapshot are stale by definition. Forget them: the next
            -- store into this realm re-seeds a correct count from the table
            -- it finds. (The same self-healing rule the rank table uses.)
            forgetGearBookkeeping(realmKey)
            if next(gearRoot[realmKey]) == nil then
                gearRoot[realmKey] = nil
            end
        end
    end
    return removed
end

-- Prune every realm we know about, and reclaim obsolete realm tables.
--
-- Stage 2's login pass (audit §6.2 item 1). Nothing iterated
-- TacoTipExtrasDB.ranks before this existed, so a realm table outlived its
-- last active member forever -- including the old key a realm transfer leaves
-- behind. The pass prunes each realm with the given limits and deletes a
-- realm key the prune left empty (plus any non-table junk, which getDB would
-- otherwise paper over with a fresh table until the end of time).
--
-- Defaults match PruneStaleRecords: 30 days and MAX_CAPACITY. Returns the
-- number of rows removed and the number of realm keys deleted.
---@param maxAgeDays number?
---@param maxCapacity integer?
---@return integer pruned, integer? realmsPruned, integer? gearPruned
function RankDB.PruneAllRealms(maxAgeDays, maxCapacity)
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        return 0, 0, 0
    end
    local root = g["TacoTipExtrasDB"]
    ensureUnpacked(root)

    local removedTotal = 0
    local realmsDeleted = 0

    if type(root["ranks"]) == "table" then
        -- Snapshot the keys: this pass deletes some of them.
        local realmKeys = {}
        for key in pairs(root["ranks"] --[[@as table<string, table>]]) do
            realmKeys[#realmKeys + 1] = key
        end

        for _, realmKey in ipairs(realmKeys) do
            if type(root["ranks"][realmKey]) ~= "table" then
                root["ranks"][realmKey] = nil
                forgetRealm(realmKey)
                realmsDeleted = realmsDeleted + 1
            else
                removedTotal = removedTotal
                    + RankDB.PruneStaleRecords(realmKey, maxAgeDays, maxCapacity)
                -- PruneStaleRecords leaves the bookkeeping exact, so it is the
                -- row count of record here.
                if (entryCount[realmKey] or 0) == 0 then
                    root["ranks"][realmKey] = nil
                    forgetRealm(realmKey)
                    realmsDeleted = realmsDeleted + 1
                end
            end
        end
    end

    -- Stage 4: the same pass prunes the gear side table with the same age
    -- window and proportional GEAR_MAX_ENTRIES cap (default 30 days / 15,000 rows;
    -- aggressive 7 days / 7,500). Rank return values are untouched; gear
    -- removals ride a third return so no caller changes shape.
    local gearRemoved = 0
    if type(root["gear"]) == "table" then
        gearRemoved = pruneAllGear(root["gear"], maxAgeDays, maxCapacity)
    end

    if type(root["meta"]) == "table" and type(root["meta"]["realms"]) == "table" then
        local metaKeys = {}
        for key in pairs(root["meta"]["realms"] --[[@as table<string, table>]]) do
            metaKeys[#metaKeys + 1] = key
        end
        for _, realmKey in ipairs(metaKeys) do
            local hasRanks = type(root["ranks"]) == "table" and type(root["ranks"][realmKey]) == "table"
            local hasGear = type(root["gear"]) == "table" and type(root["gear"][realmKey]) == "table"
            local hasSelf = type(root["selfProfile"]) == "table" and type(root["selfProfile"][realmKey]) == "table"
            if not hasRanks and not hasGear and not hasSelf then
                root["meta"]["realms"][realmKey] = nil
            end
        end
    end

    return removedTotal, realmsDeleted, gearRemoved
end

-- The SAVED_VARIABLES_TOO_LARGE response (audit §6.2 Stage 2 item 5).
-- Whatever write failed has to stop being too large before the NEXT logout,
-- or the client will refuse the file again.
local AGGRESSIVE_MAX_AGE_DAYS = 7
local AGGRESSIVE_MAX_CAPACITY = math.floor(MAX_CAPACITY / 2)

---@return integer pruned, integer? realmsPruned, integer? gearPruned
function RankDB.PruneAggressive()
    return RankDB.PruneAllRealms(AGGRESSIVE_MAX_AGE_DAYS, AGGRESSIVE_MAX_CAPACITY)
end

---@param realm string?
---@return integer
function RankDB.PurgeDatabase(realm)
    local db, realmKey = getDB(realm)
    local count = 0
    for k in pairs(db) do
        db[k] = nil
        count = count + 1
    end
    local root = rawget(_G, "TacoTipExtrasDB") --[[@as table?]]
    if type(root) == "table" and type(root.gear) == "table" and type(root.gear[realmKey]) == "table" then
        for k in pairs(root.gear[realmKey] --[[@as table<string, table>]]) do
            root.gear[realmKey][k] = nil
        end
        forgetGearBookkeeping(realmKey)
    end
    forgetRealm(realmKey)
    dirtyFlags[realmKey] = true
    return count
end

-- O(1) cached row count for the resolved realm (zero pairs() scan, zero sort).
---@param realm string?
---@return integer
function RankDB.GetCachedRealmRowCount(realm)
    local realmKey = getRealmKey(realm)
    local count = entryCount[realmKey]
    if type(count) == "number" and count > 0 then
        return count
    end
    local idx = cachedIndices[realmKey]
    if type(idx) == "table" and type(idx.total) == "number" then
        return idx.total
    end
    return 0
end

-- Exact count of rows eligible under GetLeaderboard's 30-day expiration rule
-- without sorting or mutating cachedIndices. O(1) when cachedIndices is clean.
---@param realm string?
---@return integer
function RankDB.GetEligibleRowCount(realm)
    local db, realmKey = getDB(realm)
    local idx = cachedIndices[realmKey]
    if type(idx) == "table" and not dirtyFlags[realmKey] and type(idx.total) == "number" then
        return idx.total
    end
    local now = GetServerTime and GetServerTime() or 0
    local cutoff = now > MAX_AGE_SECONDS and (now - MAX_AGE_SECONDS) or 0
    local eligible = 0
    for _, entry in pairs(db) do
        if type(entry) == "table" and type(entry.gs) == "number" and (entry.timestamp or 0) >= cutoff then
            eligible = eligible + 1
        end
    end
    return eligible
end

---@return { cachedIndexRealms: integer, maxCachedIndexRealms: integer, trackedRealms: integer, totalRows: integer }
function RankDB.GetMemoryStats()
    local trackedRealms = 0
    local totalRows = 0
    local root = rawget(_G, "TacoTipExtrasDB") --[[@as table?]]
    ensureUnpacked(root)
    if type(root) == "table" and type(root.ranks) == "table" then
        for rk, db in pairs(root.ranks --[[@as table<string, table>]]) do
            if type(db) == "table" then
                trackedRealms = trackedRealms + 1
                if type(entryCount[rk]) == "number" then
                    totalRows = totalRows + entryCount[rk]
                else
                    for _ in pairs(db --[[@as table<string, any>]]) do
                        totalRows = totalRows + 1
                    end
                end
            end
        end
    end
    return {
        cachedIndexRealms = #realmIndexOrder,
        maxCachedIndexRealms = MAX_CACHED_INDEX_REALMS,
        trackedRealms = trackedRealms,
        totalRows = totalRows,
    }
end

local PACK_ESCAPE_MAP = {
    ["\\"] = "\\\\",
    ["\t"] = "\\t",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
}
local PACK_UNESCAPE_MAP = {
    ["\\"] = "\\",
    ["t"] = "\t",
    ["n"] = "\n",
    ["r"] = "\r",
}
local SUB_ESCAPE_MAP = {
    ["~"] = "~0",
    [","] = "~1",
    [";"] = "~2",
    ["|"] = "~3",
}
local SUB_UNESCAPE_MAP = {
    ["0"] = "~",
    ["1"] = ",",
    ["2"] = ";",
    ["3"] = "|",
}

---@param s string?
---@return string
local function escapePackStr(s)
    if type(s) ~= "string" or s == "" then
        return ""
    end
    if not sfind(s, "[\\\t\n\r]") then
        return s
    end
    return (sgsub(s, "[\\\t\n\r]", PACK_ESCAPE_MAP))
end

---@param s string?
---@return string
local function unescapePackStr(s)
    if type(s) ~= "string" or s == "" then
        return ""
    end
    if not sfind(s, "\\", 1, true) then
        return s
    end
    return (sgsub(s, "\\([\\tnr])", PACK_UNESCAPE_MAP))
end

---@param s string?
---@return string
local function escapeSubStr(s)
    if type(s) ~= "string" or s == "" then
        return ""
    end
    if not sfind(s, "[~,;|]") then
        return s
    end
    return (sgsub(s, "[~,;|]", SUB_ESCAPE_MAP))
end

---@param s string?
---@return string
local function unescapeSubStr(s)
    if type(s) ~= "string" or s == "" then
        return ""
    end
    if not sfind(s, "~", 1, true) then
        return s
    end
    return (sgsub(s, "~([0123])", SUB_UNESCAPE_MAP))
end

---@param line string
---@param out string[]
---@return integer count
local function splitTabFields(line, out)
    local count = 0
    local pos = 1
    local len = #line
    while pos <= len do
        local sep = sfind(line, "\t", pos, true)
        count = count + 1
        if sep then
            out[count] = ssub(line, pos, sep - 1)
            pos = sep + 1
            if pos > len then
                count = count + 1
                out[count] = ""
                break
            end
        else
            out[count] = ssub(line, pos)
            break
        end
    end
    return count
end

---@param tbl integer[]?
---@return string
local function encodeTripleStr(tbl)
    if type(tbl) ~= "table" then
        return ""
    end
    local a, b, c = tonumber(tbl[1]), tonumber(tbl[2]), tonumber(tbl[3])
    if not a or not b or not c then
        return ""
    end
    return tostring(a) .. "," .. tostring(b) .. "," .. tostring(c)
end

---@param raw string?
---@return integer[]?
local function decodeTripleStr(raw)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local a, b, c = raw:match("^(%-?%d+),(%-?%d+),(%-?%d+)$")
    if not a then
        return nil
    end
    local na, nb, nc = tonumber(a), tonumber(b), tonumber(c)
    if not na or not nb or not nc then
        return nil
    end
    return { na, nb, nc }
end

---@param ft table?
---@return string
local function encodeForeverTreesStr(ft)
    if type(ft) ~= "table" then
        return ""
    end
    local ftEntries = ft.entries --[[@as table[]?]]
    if type(ftEntries) ~= "table" then
        return ""
    end
    if #ftEntries == 0 then
        return ""
    end
    local parts = {}
    for i = 1, #ftEntries do
        local e = ftEntries[i]
        if type(e) == "table" and e.index ~= nil and e.p1 ~= nil and e.p2 ~= nil and e.p3 ~= nil then
            parts[#parts + 1] = tostring(e.index)
                .. "," .. tostring(e.p1)
                .. "," .. tostring(e.p2)
                .. "," .. tostring(e.p3)
                .. "," .. escapeSubStr(type(e.name) == "string" and e.name or "")
                .. "," .. escapeSubStr(type(e.icon) == "string" and e.icon or "")
        end
    end
    if #parts == 0 then
        return ""
    end
    return tostring(tonumber(ft.active) or 1) .. "|" .. table.concat(parts, ";")
end

---@param raw string?
---@return table?
local function decodeForeverTreesStr(raw)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local activeStr, entriesStr = raw:match("^(%d+)|(.*)$")
    if not activeStr or not entriesStr or entriesStr == "" then
        return nil
    end
    local entries = {}
    local pos = 1
    local len = #entriesStr
    while pos <= len do
        local sep = entriesStr:find(";", pos, true)
        local item = sep and entriesStr:sub(pos, sep - 1) or entriesStr:sub(pos)
        pos = sep and (sep + 1) or (len + 1)
        if item ~= "" then
            local c1 = item:find(",", 1, true)
            local c2 = c1 and item:find(",", c1 + 1, true)
            local c3 = c2 and item:find(",", c2 + 1, true)
            local c4 = c3 and item:find(",", c3 + 1, true)
            local c5 = c4 and item:find(",", c4 + 1, true)
            if c1 and c2 and c3 and c4 and c5 then
                local idx = tonumber(item:sub(1, c1 - 1))
                local p1 = tonumber(item:sub(c1 + 1, c2 - 1))
                local p2 = tonumber(item:sub(c2 + 1, c3 - 1))
                local p3 = tonumber(item:sub(c3 + 1, c4 - 1))
                if idx and p1 and p2 and p3 then
                    local entry = { index = idx, p1 = p1, p2 = p2, p3 = p3 }
                    local nameRaw = item:sub(c4 + 1, c5 - 1)
                    if nameRaw ~= "" then
                        entry.name = unescapeSubStr(nameRaw)
                    end
                    local iconRaw = item:sub(c5 + 1)
                    if iconRaw ~= "" then
                        entry.icon = unescapeSubStr(iconRaw)
                    end
                    entries[#entries + 1] = entry
                end
            end
        end
    end
    if #entries == 0 then
        return nil
    end
    return { active = tonumber(activeStr) or entries[1].index, entries = entries }
end

---@param guid string
---@param entry TacoTipExtrasRankRecord
---@param f string[]
---@return string?
local function encodeRankRow(guid, entry, f)
    if type(guid) ~= "string" or guid == "" or type(entry) ~= "table" then
        return nil
    end
    local gs = entry.gs or 0
    local ilvl = entry.ilvl or 0
    local ts = entry.timestamp or 0
    local classID = entry.classID or 0
    local classTok = type(entry.class) == "string" and entry.class or "UNKNOWN"
    local specID = entry.specID or 0
    local level = entry.level or 0
    local pvpRank = entry.pvpRank or 0
    local arena = entry.arena or 0

    f[1] = escapePackStr(guid)
    f[2] = (type(entry.name) == "string" and entry.name ~= "") and escapePackStr(entry.name) or "Unknown"
    f[3] = tostring(gs)
    f[4] = tostring(ilvl)
    f[5] = tostring(ts)
    f[6] = (classID > 0 and CLASS_TOKEN_BY_ID[classID] == classTok) and "" or escapePackStr(classTok)
    f[7] = classID > 0 and tostring(classID) or ""
    f[8] = specID > 0 and tostring(specID) or ""
    f[9] = (type(entry.specName) == "string" and entry.specName ~= "") and escapePackStr(entry.specName) or ""
    if entry.faction == "Alliance" then
        f[10] = "A"
    elseif entry.faction == "Horde" then
        f[10] = "H"
    else
        f[10] = ""
    end
    f[11] = (type(entry.guild) == "string" and entry.guild ~= "") and escapePackStr(entry.guild) or ""
    f[12] = level > 0 and tostring(level) or ""
    f[13] = pvpRank > 0 and tostring(pvpRank) or ""
    f[14] = arena > 0 and tostring(arena) or ""
    if entry.firstSeen == nil then
        f[15] = ""
    elseif entry.firstSeen == ts then
        f[15] = "="
    else
        f[15] = tostring(entry.firstSeen)
    end
    if entry.peakGs == nil then
        f[16] = ""
    elseif entry.peakGs == gs then
        f[16] = "="
    else
        f[16] = tostring(entry.peakGs)
    end
    if entry.peakIlvl == nil then
        f[17] = ""
    elseif entry.peakIlvl == ilvl then
        f[17] = "="
    else
        f[17] = tostring(entry.peakIlvl)
    end
    f[18] = (type(entry.race) == "string" and entry.race ~= "") and escapePackStr(entry.race) or ""
    f[19] = entry.sex ~= nil and tostring(entry.sex) or ""
    f[20] = (type(entry.guildRank) == "string" and entry.guildRank ~= "") and escapePackStr(entry.guildRank) or ""
    f[21] = entry.potGs ~= nil and tostring(entry.potGs) or ""
    f[22] = entry.baseGs ~= nil and tostring(entry.baseGs) or ""
    f[23] = entry.inspSpecID ~= nil and tostring(entry.inspSpecID) or ""
    f[24] = entry.talentPoints ~= nil and encodeTripleStr(entry.talentPoints) or ""
    f[25] = entry.talentPoints2 ~= nil and encodeTripleStr(entry.talentPoints2) or ""
    f[26] = entry.activeGroup ~= nil and tostring(entry.activeGroup) or ""
    f[27] = entry.foreverTrees ~= nil and escapePackStr(encodeForeverTreesStr(entry.foreverTrees)) or ""
    f[28] = entry.comp ~= nil and tostring(entry.comp) or ""
    f[29] = (type(entry.ench) == "string" and entry.ench ~= "") and escapePackStr(entry.ench) or ""
    f[30] = (type(entry.gems) == "string" and entry.gems ~= "") and escapePackStr(entry.gems) or ""
    f[31] = entry.honorLevel ~= nil and tostring(entry.honorLevel) or ""
    f[32] = entry.honorKills ~= nil and tostring(entry.honorKills) or ""

    local last = 32
    while last > 1 and f[last] == "" do
        last = last - 1
    end
    return tconcat(f, "\t", 1, last)
end

---@param line string
---@param f string[]
---@param hasEsc boolean?
---@return string? guid, TacoTipExtrasRankRecord? row
local function decodeRankRow(line, f, hasEsc)
    local n = splitTabFields(line, f)
    if n < 5 then
        return nil, nil
    end
    local guid = hasEsc and unescapePackStr(f[1]) or f[1]
    local name = hasEsc and unescapePackStr(f[2]) or f[2]
    local gs = tonumber(f[3])
    local ilvl = tonumber(f[4])
    local ts = tonumber(f[5])
    if guid == "" or name == "" or not gs or not ilvl or not ts then
        return nil, nil
    end
    local facRaw = (n >= 10) and f[10] or ""
    local faction = nil
    if facRaw == "A" then
        faction = "Alliance"
    elseif facRaw == "H" then
        faction = "Horde"
    end
    local classID = (n >= 7 and f[7] ~= "" and tonumber(f[7])) or 0
    local classTok = (n >= 6 and f[6] ~= "") and (hasEsc and unescapePackStr(f[6]) or f[6])
        or (CLASS_TOKEN_BY_ID[classID] or "UNKNOWN")
    ---@type TacoTipExtrasRankRecord
    local row = {
        guid = guid,
        name = name,
        gs = gs,
        ilvl = ilvl,
        timestamp = ts,
        class = classTok,
        classID = classID,
        specID = (n >= 8 and f[8] ~= "" and tonumber(f[8])) or 0,
        specName = (n >= 9 and f[9] ~= "") and (hasEsc and unescapePackStr(f[9]) or f[9]) or "",
        faction = faction,
        guild = (n >= 11 and f[11] ~= "") and (hasEsc and unescapePackStr(f[11]) or f[11]) or "",
        level = (n >= 12 and f[12] ~= "" and tonumber(f[12])) or 0,
        pvpRank = (n >= 13 and f[13] ~= "" and tonumber(f[13])) or 0,
        arena = (n >= 14 and f[14] ~= "" and tonumber(f[14])) or 0,
    }
    if n >= 15 and f[15] ~= "" then row.firstSeen = (f[15] == "=") and ts or tonumber(f[15]) end
    if n >= 16 and f[16] ~= "" then row.peakGs = (f[16] == "=") and gs or tonumber(f[16]) end
    if n >= 17 and f[17] ~= "" then row.peakIlvl = (f[17] == "=") and ilvl or tonumber(f[17]) end
    if n >= 18 and f[18] ~= "" then row.race = hasEsc and unescapePackStr(f[18]) or f[18] end
    if n >= 19 and f[19] ~= "" then row.sex = tonumber(f[19]) end
    if n >= 20 and f[20] ~= "" then row.guildRank = hasEsc and unescapePackStr(f[20]) or f[20] end
    if n >= 21 and f[21] ~= "" then row.potGs = tonumber(f[21]) end
    if n >= 22 and f[22] ~= "" then row.baseGs = tonumber(f[22]) end
    if n >= 23 and f[23] ~= "" then row.inspSpecID = tonumber(f[23]) end
    if n >= 24 and f[24] ~= "" then row.talentPoints = decodeTripleStr(f[24]) end
    if n >= 25 and f[25] ~= "" then row.talentPoints2 = decodeTripleStr(f[25]) end
    if n >= 26 and f[26] ~= "" then row.activeGroup = tonumber(f[26]) end
    if n >= 27 and f[27] ~= "" then row.foreverTrees = decodeForeverTreesStr(hasEsc and unescapePackStr(f[27]) or f[27]) end
    if n >= 28 and f[28] ~= "" then row.comp = tonumber(f[28]) end
    if n >= 29 and f[29] ~= "" then row.ench = hasEsc and unescapePackStr(f[29]) or f[29] end
    if n >= 30 and f[30] ~= "" then row.gems = hasEsc and unescapePackStr(f[30]) or f[30] end
    if n >= 31 and f[31] ~= "" then row.honorLevel = tonumber(f[31]) end
    if n >= 32 and f[32] ~= "" then row.honorKills = tonumber(f[32]) end
    return guid, row
end

---@param guid string
---@param row TacoTipExtrasGearSnapshot
---@param f string[]
---@return string?
local function encodeGearRow(guid, row, f)
    if type(guid) ~= "string" or guid == "" or type(row) ~= "table" or type(row.ids) ~= "string" or row.ids == "" then
        return nil
    end
    f[1] = escapePackStr(guid)
    f[2] = tostring(tonumber(row.t) or 0)
    f[3] = escapePackStr(row.ids)
    f[4] = (type(row.ench) == "string" and row.ench ~= "") and escapePackStr(row.ench) or ""
    f[5] = (type(row.gems) == "string" and row.gems ~= "") and escapePackStr(row.gems) or ""
    f[6] = (type(row.ils) == "string" and row.ils ~= "") and escapePackStr(row.ils) or ""
    local last = 6
    while last > 3 and f[last] == "" do
        last = last - 1
    end
    return tconcat(f, "\t", 1, last)
end

---@param line string
---@param f string[]
---@param hasEsc boolean?
---@return string? guid, TacoTipExtrasGearSnapshot? row
local function decodeGearRow(line, f, hasEsc)
    local n = splitTabFields(line, f)
    if n < 3 then
        return nil, nil
    end
    local guid = hasEsc and unescapePackStr(f[1]) or f[1]
    local tNum = tonumber(f[2])
    local ids = hasEsc and unescapePackStr(f[3]) or f[3]
    if guid == "" or not tNum or ids == "" then
        return nil, nil
    end
    ---@type TacoTipExtrasGearSnapshot
    local row = { t = tNum, ids = ids }
    if n >= 4 and f[4] ~= "" then row.ench = hasEsc and unescapePackStr(f[4]) or f[4] end
    if n >= 5 and f[5] ~= "" then row.gems = hasEsc and unescapePackStr(f[5]) or f[5] end
    if n >= 6 and f[6] ~= "" then row.ils = hasEsc and unescapePackStr(f[6]) or f[6] end
    return guid, row
end

--- Serializes `TacoTipExtrasDB.ranks` and `TacoTipExtrasDB.gear` into chunked
--- string tables (`ranksPacked` / `gearPacked`) so SavedVariables never exceeds
--- Lua 5.1's 262,143 unique-constant limit on large realms.
---@return integer packedRankRows, integer packedGearRows
function RankDB.PackForSave()
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        return 0, 0
    end
    local root = g["TacoTipExtrasDB"] --[[@as TacoTipExtrasSavedDB]]
    local hasUnknownRanksPacked = (type(root.ranksPacked) == "table" and root.ranksPacked.v ~= PACK_FORMAT_VERSION)
    local hasUnknownGearPacked = (type(root.gearPacked) == "table" and root.gearPacked.v ~= PACK_FORMAT_VERSION)
    if (type(root.ranks) == "table" and type(root.ranksPacked) == "table" and root.ranksPacked.v == PACK_FORMAT_VERSION)
        or (type(root.gear) == "table" and type(root.gearPacked) == "table" and root.gearPacked.v == PACK_FORMAT_VERSION) then
        RankDB.UnpackOnLoad()
    end
    local fields = {}
    local lines = {}
    local packedRankRows = 0
    local packedGearRows = 0

    if type(root.ranks) == "table" and not hasUnknownRanksPacked then
        local packedRealms = {}
        local realmKeys = {}
        for realmKey, realmTbl in pairs(root.ranks --[[@as table<string, table>]]) do
            realmKeys[#realmKeys + 1] = realmKey
            if type(realmKey) == "string" and type(realmTbl) == "table" then
                local chunks = {}
                local lineCount = 0
                for guid, entry in pairs(realmTbl --[[@as table<string, TacoTipExtrasRankRecord>]]) do
                    local encoded = encodeRankRow(guid, entry, fields)
                    if encoded then
                        lineCount = lineCount + 1
                        lines[lineCount] = encoded
                        packedRankRows = packedRankRows + 1
                        if lineCount >= PACK_CHUNK_SIZE then
                            chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                            lineCount = 0
                        end
                    end
                end
                if lineCount > 0 then
                    chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                end
                if #chunks > 0 then
                    packedRealms[realmKey] = chunks
                end
            end
        end
        local rp = root.ranksPacked
        if packedRankRows > 0 then
            root.ranksPacked = { v = PACK_FORMAT_VERSION, realms = packedRealms }
        elseif type(rp) ~= "table" then
            root.ranksPacked = nil
        elseif rp.v == PACK_FORMAT_VERSION then
            root.ranksPacked = nil
        end
        root.ranks = nil
        for i = 1, #realmKeys do
            if type(realmKeys[i]) == "string" then
                forgetRealm(realmKeys[i])
            end
        end
    end

    if type(root.gear) == "table" and not hasUnknownGearPacked then
        local packedGearRealms = {}
        local realmKeys = {}
        for realmKey, realmTbl in pairs(root.gear --[[@as table<string, table>]]) do
            realmKeys[#realmKeys + 1] = realmKey
            if type(realmKey) == "string" and type(realmTbl) == "table" then
                local chunks = {}
                local lineCount = 0
                for guid, row in pairs(realmTbl --[[@as table<string, TacoTipExtrasGearSnapshot>]]) do
                    local encoded = encodeGearRow(guid, row, fields)
                    if encoded then
                        lineCount = lineCount + 1
                        lines[lineCount] = encoded
                        packedGearRows = packedGearRows + 1
                        if lineCount >= PACK_CHUNK_SIZE then
                            chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                            lineCount = 0
                        end
                    end
                end
                if lineCount > 0 then
                    chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                end
                if #chunks > 0 then
                    packedGearRealms[realmKey] = chunks
                end
            end
        end
        local gp = root.gearPacked
        if packedGearRows > 0 then
            root.gearPacked = { v = PACK_FORMAT_VERSION, realms = packedGearRealms }
        elseif type(gp) ~= "table" then
            root.gearPacked = nil
        elseif gp.v == PACK_FORMAT_VERSION then
            root.gearPacked = nil
        end
        root.gear = nil
        for i = 1, #realmKeys do
            if type(realmKeys[i]) == "string" then
                forgetGearBookkeeping(realmKeys[i])
            end
        end
    end

    return packedRankRows, packedGearRows
end

--- Unpacks `TacoTipExtrasDB.ranksPacked` and `TacoTipExtrasDB.gearPacked` back
--- into live `ranks` / `gear` tables on login or first access.
---@return integer unpackedRankRows, integer unpackedGearRows
function RankDB.UnpackOnLoad()
    if isFutureSchema() then
        return 0, 0
    end
    local g = _G
    if type(g["TacoTipExtrasDB"]) ~= "table" then
        return 0, 0
    end
    local root = g["TacoTipExtrasDB"] --[[@as TacoTipExtrasSavedDB]]
    local fields = {}
    local unpackedRankRows = 0
    local unpackedGearRows = 0

    local rp = root.ranksPacked
    if type(rp) == "table" and rp.v == PACK_FORMAT_VERSION and type(rp.realms) == "table" then
        if type(root.ranks) ~= "table" then
            root.ranks = {}
        end
        local ranks = root.ranks --[[@as table<string, table<string, TacoTipExtrasRankRecord>>]]
        for realmKey, chunks in pairs(rp.realms --[[@as table<string, string[]>]]) do
            if type(realmKey) == "string" and type(chunks) == "table" then
                if type(ranks[realmKey]) ~= "table" then
                    ranks[realmKey] = {}
                end
                local realmTbl = ranks[realmKey]
                local wasEmpty = (next(realmTbl) == nil)
                local insertedCount = 0
                for c = 1, #chunks do
                    local chunk = chunks[c]
                    if type(chunk) == "string" and chunk ~= "" then
                        local hasEsc = sfind(chunk, "\\", 1, true) ~= nil
                        local pos = 1
                        local len = #chunk
                        while pos <= len do
                            local nl = sfind(chunk, "\n", pos, true)
                            local line = nl and ssub(chunk, pos, nl - 1) or ssub(chunk, pos)
                            pos = nl and (nl + 1) or (len + 1)
                            if line ~= "" then
                                local guid, row = decodeRankRow(line, fields, hasEsc)
                                if guid and row then
                                    local existing = realmTbl[guid]
                                    if existing == nil then
                                        insertedCount = insertedCount + 1
                                        realmTbl[guid] = row
                                    elseif type(existing) ~= "table"
                                        or (tonumber(existing.timestamp) or 0) <= (row.timestamp or 0) then
                                        realmTbl[guid] = row
                                    end
                                    unpackedRankRows = unpackedRankRows + 1
                                end
                            end
                        end
                    end
                end
                forgetRealm(realmKey)
                if wasEmpty then
                    entryCount[realmKey] = insertedCount
                end
            end
        end
        root.ranksPacked = nil
    end

    local gp = root.gearPacked
    if type(gp) == "table" and gp.v == PACK_FORMAT_VERSION and type(gp.realms) == "table" then
        if type(root.gear) ~= "table" then
            root.gear = {}
        end
        local gear = root.gear --[[@as table<string, table<string, TacoTipExtrasGearSnapshot>>]]
        for realmKey, chunks in pairs(gp.realms --[[@as table<string, string[]>]]) do
            if type(realmKey) == "string" and type(chunks) == "table" then
                if type(gear[realmKey]) ~= "table" then
                    gear[realmKey] = {}
                end
                local realmTbl = gear[realmKey]
                local wasEmpty = (next(realmTbl) == nil)
                local insertedCount = 0
                for c = 1, #chunks do
                    local chunk = chunks[c]
                    if type(chunk) == "string" and chunk ~= "" then
                        local hasEsc = sfind(chunk, "\\", 1, true) ~= nil
                        local pos = 1
                        local len = #chunk
                        while pos <= len do
                            local nl = sfind(chunk, "\n", pos, true)
                            local line = nl and ssub(chunk, pos, nl - 1) or ssub(chunk, pos)
                            pos = nl and (nl + 1) or (len + 1)
                            if line ~= "" then
                                local guid, row = decodeGearRow(line, fields, hasEsc)
                                if guid and row then
                                    local existing = realmTbl[guid]
                                    if existing == nil then
                                        insertedCount = insertedCount + 1
                                        realmTbl[guid] = row
                                    elseif type(existing) ~= "table"
                                        or (tonumber(existing.t) or 0) <= (row.t or 0) then
                                        realmTbl[guid] = row
                                    end
                                    unpackedGearRows = unpackedGearRows + 1
                                end
                            end
                        end
                    end
                end
                forgetGearBookkeeping(realmKey)
                if wasEmpty then
                    gearEntryCount[realmKey] = insertedCount
                end
            end
        end
        root.gearPacked = nil
    end

    return unpackedRankRows, unpackedGearRows
end

ensureUnpacked = function(root)
    if isFutureSchema() or type(root) ~= "table" then
        return
    end
    local rp = root.ranksPacked
    local gp = root.gearPacked
    if (type(rp) == "table" and rp.v == PACK_FORMAT_VERSION)
        or (type(gp) == "table" and gp.v == PACK_FORMAT_VERSION) then
        RankDB.UnpackOnLoad()
    end
end

function RankDB.ResetRealmKeyCache()
    realmKeyFromShard = false
    resetRealmKeyCache()
end

rawset(_G, "TacoTipExtrasRankDB", RankDB)
