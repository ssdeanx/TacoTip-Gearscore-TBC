--[[

    TacoTip — Compact 10,000-Player SyncDB & R;2 P2P Sync
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & maintenance by AcidBomb (MIT License)

    Provides a lightweight, 10,000-player per-realm chunk-packed SavedVariables
    store (`TacoTipConfig.syncDB`) and `TACO_GS_SYNC` (`R;2`) peer sync when
    `TacoTip_Extras` is not loaded. When `TacoTip_Extras` is present, this
    module drains any buffered rows into `TacoTipExtrasRankDB` and yields so
    there is zero duplicate storage or network traffic.

--]]

local addOnName = ... ---@type string
local TT = _G[addOnName] --[[@as TacoTipNamespace]]
if (type(TT) ~= "table") then
    return
end

local CI = LibStub and LibStub("LibForeverInspector", true) or nil ---@type LibForeverInspector?

local type, tonumber, tostring, next = type, tonumber, tostring, next
local tconcat, tsort, tremove = table.concat, table.sort, table.remove
local sfind, ssub, sgsub, smatch, slower = string.find, string.sub, string.gsub, string.match, string.lower
local mfloor, mmax = math.floor, math.max

local SyncDB = {}
TT.SyncDB = SyncDB

local MAX_CAPACITY = 10000
local MAX_AGE_DAYS = 7
local MAX_AGE_SECONDS = MAX_AGE_DAYS * 24 * 3600
local MAX_GEARSCORE = 15000
local MAX_ILVL = 1500
local PACK_FORMAT_VERSION = 1
local PACK_CHUNK_SIZE = 200
local GEAR_MAX_ENTRIES = 2500
local GEAR_MAX_CHUNKS = 4
local GEAR_COOLDOWN_SECONDS = 20
local GEAR_RING_BOUND = 128

local PREFIX = "TACO_GS_SYNC"
local CHANNEL_NAME = "ttgssync"
local CHANNEL_PASSWORD = "tt_sync_pass_tbc"
local WIRE_VERSION = "2"
local RECORD_FIELDS = 13
local MAX_PAYLOAD_BYTES = 240

local CFG = {
    HEAR_SUPPRESS_SECONDS = 900,
    HEAR_MAP_MAX = 1024,
    BROADCAST_DEDUP_SECONDS = 600,
    BROADCAST_MAP_MAX = 512,
    DEFERRED_CAP = 32,
    DEFERRED_INTERVAL = 3.0,
    THROTTLE_INTERVAL = 1.5,
    MAX_BURST = 3,
    RESPOND_INTERVAL_GROUP = 20,
    RESPOND_INTERVAL_CHANNEL = 60,
    QUERY_THROTTLE = 30,
    INBOUND_WINDOW_SECONDS = 10,
    INBOUND_WINDOW_MAX = 48,
    RESULT_THROTTLE = 3,
    RESULT_INVALID_CHANNEL = 7,
    RESULT_CHANNEL_THROTTLE = 8,
    RESULT_LOCKDOWN = 11,
    PROBE_RECHECK_SECONDS = 120,
    PROBE_MAX_THROTTLE_STRIKES = 3,
    FACTION_MEMO_MAX = 1024,
}

SyncDB.MAX_CAPACITY = MAX_CAPACITY
SyncDB.MAX_AGE_DAYS = MAX_AGE_DAYS
SyncDB.MAX_AGE_SECONDS = MAX_AGE_SECONDS
SyncDB.PACK_FORMAT_VERSION = PACK_FORMAT_VERSION
SyncDB.PACK_CHUNK_SIZE = PACK_CHUNK_SIZE
SyncDB.GEAR_MAX_ENTRIES = GEAR_MAX_ENTRIES
SyncDB.GEAR_SLOTS = {
    1, 2, 3, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18,
}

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

local RACE_FACTION_BY_ENGLISH = {
    Human = "Alliance",
    Dwarf = "Alliance",
    NightElf = "Alliance",
    Gnome = "Alliance",
    Draenei = "Alliance",
    Worgen = "Alliance",
    DarkIronDwarf = "Alliance",
    LightforgedDraenei = "Alliance",
    VoidElf = "Alliance",
    KulTiran = "Alliance",
    Mechagnome = "Alliance",
    Orc = "Horde",
    Scourge = "Horde",
    Undead = "Horde",
    Tauren = "Horde",
    Troll = "Horde",
    Goblin = "Horde",
    BloodElf = "Horde",
    Nightborne = "Horde",
    HighmountainTauren = "Horde",
    MagharOrc = "Horde",
    ZandalariTroll = "Horde",
    Vulpera = "Horde",
}

---@class TacoTipSyncRecord
---@field guid string
---@field name string
---@field gs number
---@field ilvl number
---@field timestamp number
---@field class string
---@field classID integer
---@field specID integer
---@field faction string?
---@field guild string
---@field level integer
---@field pvpRank integer
---@field arena integer

---@class TacoTipSyncGearSnapshot
---@field t number
---@field ids string
---@field ench string?
---@field gems string?
---@field ils string?

---@class TacoTipSyncMinHeap
---@field ts number[]
---@field guid string[]
---@field n integer

---@type table<string, integer>
local entryCount = {}
---@type table<string, TacoTipSyncMinHeap>
local oldestHeap = {}
local gearState = {
    entryCount = {} --[[@as table<string, integer>]],
    oldestHeap = {} --[[@as table<string, TacoTipSyncMinHeap>]],
    allowedSlots = {} --[[@as table<integer, boolean>]],
    lastQueryAt = {} --[[@as table<string, number>]],
    lastQueryOrder = {} --[[@as string[] ]],
    lastAnswerAt = {} --[[@as table<string, number>]],
    lastAnswerOrder = {} --[[@as string[] ]],
    nameIndex = {} --[[@as table<string, table<string, string[]>>]],
}
local syncDiag = {
    counters = {} --[[@as table<string, integer>]],
    lastErrors = {} --[[@as { t: number, sub: string, err: string }[] ]],
    errorCount = 0,
    lastPackRanks = 0,
    lastPackGear = 0,
    lastUnpackRanks = 0,
    lastUnpackGear = 0,
    lastPruneRemoved = 0,
    lastPruneRealms = 0,
    lastDrainRanks = 0,
    lastDrainGear = 0,
    unknownRanksPacked = false,
    unknownGearPacked = false,
}
for _, s in ipairs(SyncDB.GEAR_SLOTS) do
    gearState.allowedSlots[s] = true
end
---@type table<string, string|false>
local factionMemo = {}
local factionMemoCount = 0

---@type string?
local cachedDefaultRealmKey = nil
---@type string?
local lastForeverRealmKey = nil

local yieldedToExtras = false
local syncActivated = false
local prefixRegistered = false
local channelRemovedByUser = false
local loginPruneDone = false

local channel = {
    state = "idle", -- idle | probing | active | dead
    id = nil, ---@type integer?
    failures = 0,
    nextProbeAt = 0,
    restricted = false,
    pendingSelfBroadcast = false,
    selfBroadcastDone = false,
    selfCaptureRetried = false,
    lastChannelSuppressAt = 0,
    realmKeyFromShard = false,
    selfCaptureScheduled = false,
    pewGen = 0,
    topCache = nil, ---@type { realm: string, cutoff: integer, rows: TacoTipSyncRecord[] }?
}
local probeCounter = 0

local sendQueue = {} ---@type table[]
local tokens = CFG.MAX_BURST
local lastTokenTime = 0
local transportRetryAfter = {} ---@type table<string, number>
local queueWakeupScheduled = false
local inProcessQueue = false

local heardMap = {} ---@type table<string, { gs: number, at: number }>
local heardCount = 0
local broadcastMap = {} ---@type table<string, { gs: number, at: number }>
local broadcastCount = 0
local deferredQueue = {} ---@type table[]
local deferredMap = {} ---@type table<string, table>
local deferredScheduled = false

local lastQueryAt = 0
local lastRespondGroupAt = 0
local lastRespondChannelAt = 0
local requestCounter = 0
local inboundWindowStart = 0
local inboundWindowCount = 0
local recentQueryKeys = {} ---@type table<string, number>
local recentQueryOrder = {} ---@type string[]
local lastGroupCount = 0
local dashRefreshScheduled = false
local lastSelfSig = nil ---@type string?

---@secret-guard v is-secret
---@param v any
---@return boolean
local function isSecretValue(v)
    if (type(v) == "nil") then
        return false
    end
    if (type(TT.isSecretValue) == "function") then
        return TT.isSecretValue(v)
    end
    local fn = rawget(_G, "issecretvalue") --[[@as function?]]
    if (type(fn) == "function") then
        local ok, sec = pcall(fn, v)
        if (not ok or sec == true) then
            return true
        end
    end
    local canAccess = rawget(_G, "canaccessvalue") --[[@as function?]]
    if (type(canAccess) == "function") then
        local okAcc, canAcc = pcall(canAccess, v)
        if (not okAcc or canAcc == false) then
            return true
        end
    end
    return false
end

---@return number
local function getClock()
    local fn = rawget(_G, "GetTime") --[[@as function?]]
    if (type(fn) == "function") then
        local ok, t = pcall(fn)
        if (ok and not isSecretValue(t) and type(t) == "number") then
            return t
        end
    end
    return 0
end

---@return integer
local function getServerNow()
    local fn = rawget(_G, "GetServerTime") --[[@as function?]]
    if (type(fn) == "function") then
        local ok, t = pcall(fn)
        if (ok and not isSecretValue(t) and type(t) == "number" and t > 0) then
            return mfloor(t)
        end
    end
    return 0
end

---@param unit string?
---@return string?
local function safeUnitGUID(unit)
    if (type(TT.safeUnitGUID) == "function") then
        return TT.safeUnitGUID(unit)
    end
    local fn = rawget(_G, "UnitGUID") --[[@as function?]]
    if (type(fn) ~= "function" or type(unit) ~= "string" or isSecretValue(unit) or unit == "") then
        return nil
    end
    local ok, g = pcall(fn, unit)
    if (ok and not isSecretValue(g) and type(g) == "string" and g ~= "") then
        return g
    end
    return nil
end

---@return boolean
local function isExtrasLoaded()
    if (type(rawget(_G, "TacoTipExtrasRankDB")) == "table") then
        return true
    end
    local cAddOns = rawget(_G, "C_AddOns") --[[@as table?]]
    if (type(cAddOns) == "table" and type(cAddOns.IsAddOnLoaded) == "function") then
        local ok, a, b = pcall(cAddOns.IsAddOnLoaded, "TacoTip_Extras")
        if (ok and (a == true or b == true)) then
            return true
        end
    end
    local isLoadedFn = rawget(_G, "IsAddOnLoaded") --[[@as function?]]
    if (type(isLoadedFn) == "function") then
        local ok, a, b = pcall(isLoadedFn, "TacoTip_Extras")
        if (ok and (a == true or b == true)) then
            return true
        end
    end
    return false
end

---@return boolean
local function isForeverClient()
    return (CI and type(CI.IsForever) == "function" and CI:IsForever()) == true
end

---@return boolean
local function clientHasArena()
    if (isForeverClient()) then
        return false
    end
    if (CI and type(CI.IsClassic) == "function" and CI:IsClassic()) then
        return false
    end
    return true
end
SyncDB.ClientHasArena = clientHasArena

---@param key string
---@param delta integer?
local function countDiag(key, delta)
    syncDiag.counters[key] = (syncDiag.counters[key] or 0) + (delta or 1)
end

---@param sub string
---@param err any
local function recordSyncError(sub, err)
    syncDiag.errorCount = syncDiag.errorCount + 1
    local msg = tostring(err)
    local errs = syncDiag.lastErrors
    errs[#errs + 1] = { t = getClock(), sub = sub, err = msg }
    if (#errs > 10) then
        tremove(errs, 1)
    end
    if (type(TT.RecordError) == "function") then
        pcall(TT.RecordError, TT, "syncdb:" .. tostring(sub), msg)
    end
end

---@param customRealm string?
---@return string
local function getRealmKey(customRealm)
    if (not isSecretValue(customRealm) and type(customRealm) == "string" and customRealm ~= "") then
        return customRealm
    end
    if (cachedDefaultRealmKey ~= nil) then
        return cachedDefaultRealmKey
    end
    local getNorm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
    if (type(getNorm) == "function") then
        local ok, r = pcall(getNorm)
        if (ok and not isSecretValue(r) and type(r) == "string" and r ~= "") then
            channel.realmKeyFromShard = false
            cachedDefaultRealmKey = r
            return r
        end
    end
    local getRealm = rawget(_G, "GetRealmName") --[[@as function?]]
    if (type(getRealm) == "function") then
        local ok, r = pcall(getRealm)
        if (ok and not isSecretValue(r) and type(r) == "string" and r ~= "") then
            channel.realmKeyFromShard = false
            cachedDefaultRealmKey = r
            return r
        end
    end
    if (isForeverClient()) then
        local getRealmID = rawget(_G, "GetRealmID") --[[@as function?]]
        if (type(getRealmID) == "function") then
            local okID, id = pcall(getRealmID)
            if (okID and not isSecretValue(id) and type(id) == "number" and id > 0) then
                channel.realmKeyFromShard = false
                lastForeverRealmKey = "Realm-" .. tostring(mfloor(id))
                cachedDefaultRealmKey = lastForeverRealmKey
                return lastForeverRealmKey
            end
        end
        local myGUID = safeUnitGUID("player")
        if (myGUID) then
            local serverID = smatch(myGUID, "^Player%-(%d+)%-")
            if (serverID and serverID ~= "") then
                channel.realmKeyFromShard = true
                lastForeverRealmKey = "Realm-" .. serverID
                cachedDefaultRealmKey = lastForeverRealmKey
                return lastForeverRealmKey
            end
        end
        if (lastForeverRealmKey) then
            return lastForeverRealmKey
        end
    end
    return "DefaultRealm"
end

function SyncDB.ResetRealmKeyCache()
    cachedDefaultRealmKey = nil
    lastForeverRealmKey = nil
    channel.realmKeyFromShard = false
end

---@param guid string?
---@return string?
local function resolveFactionForGUID(guid)
    if (isSecretValue(guid) or type(guid) ~= "string" or guid == "") then
        return nil
    end
    local memo = factionMemo[guid]
    if (memo ~= nil) then
        return memo or nil
    end
    local fn = rawget(_G, "GetPlayerInfoByGUID") --[[@as function?]]
    if (type(fn) ~= "function") then
        return nil
    end
    local ok, _, _, _, engRace = pcall(fn, guid)
    if (not ok or isSecretValue(engRace) or type(engRace) ~= "string" or engRace == "") then
        return nil
    end
    local faction = RACE_FACTION_BY_ENGLISH[engRace] or false
    if (factionMemoCount >= CFG.FACTION_MEMO_MAX) then
        factionMemo = {}
        factionMemoCount = 0
    end
    factionMemo[guid] = faction
    factionMemoCount = factionMemoCount + 1
    return faction or nil
end

---@param val any
---@param maxLen integer?
---@return string?
local function sanitizeString(val, maxLen)
    if (isSecretValue(val) or type(val) ~= "string") then
        return nil
    end
    local s = smatch(sgsub(val, "[%c;]", ""), "^%s*(.-)%s*$") --[[@as string?]]
    if (not s or s == "") then
        return nil
    end
    if (maxLen and #s > maxLen) then
        local nextB = s:byte(maxLen + 1) --[[@as integer?]]
        if (not nextB or nextB < 0x80 or nextB >= 0xC0) then
            s = ssub(s, 1, maxLen)
        else
            local cut = maxLen
            while (cut > 0) do
                local b = s:byte(cut) --[[@as integer]]
                if (b >= 0x80 and b < 0xC0) then
                    cut = cut - 1
                else
                    break
                end
            end
            if (cut > 0 and (s:byte(cut) --[[@as integer]]) >= 0xC0) then
                cut = cut - 1
            end
            s = ssub(s, 1, cut)
        end
        s = smatch(s, "^%s*(.-)%s*$") --[[@as string?]]
    end
    if (not s or s == "") then
        return nil
    end
    return s
end

---@param val any
---@param maxLen integer?
---@return string?
local function sanitizeDisplayString(val, maxLen)
    local s = sanitizeString(val, maxLen)
    if (s == nil) then
        return nil
    end
    if (sfind(s, "|", 1, true)) then
        s = sgsub(s, "|H.-|h", "")
        s = sgsub(s, "|T.-|t", "")
        s = sgsub(s, "|A.-|a", "")
        s = sgsub(s, "|c%x%x%x%x%x%x%x%x", "")
        s = sgsub(s, "|r", "")
        s = sgsub(s, "|n", "")
        s = sgsub(s, "|", "")
    end
    if (sfind(s, "%", 1, true)) then
        s = sgsub(s, "%%", "")
    end
    s = smatch(s, "^%s*(.-)%s*$")
    if (not s or s == "") then
        return nil
    end
    return s
end

---@param val any
---@param minVal number?
---@param maxVal number?
---@return number?
local function sanitizeNumber(val, minVal, maxVal)
    if (isSecretValue(val)) then
        return nil
    end
    local n = tonumber(val)
    if (not n or n ~= n or n == math.huge or n == -math.huge) then
        return nil
    end
    if (minVal and n < minVal) then return nil end
    if (maxVal and n > maxVal) then return nil end
    return n
end

---@param val any
---@param maxVal integer?
---@return integer
local function sanitizeID(val, maxVal)
    if (isSecretValue(val)) then
        return 0
    end
    local n = tonumber(val)
    if (not n or n ~= n or n == math.huge or n == -math.huge or n < 0) then
        return 0
    end
    local floored = mfloor(n)
    if (maxVal and floored > maxVal) then
        return maxVal
    end
    return floored
end

-- ---------------------------------------------------------------------------
-- Min-heap for O(log N) oldest-timestamp eviction at 10,000-row cap
-- ---------------------------------------------------------------------------

---@param heap TacoTipSyncMinHeap
---@param i integer
---@param j integer
---@return boolean
local function heapLess(heap, i, j)
    local aTs, bTs = heap.ts[i], heap.ts[j]
    if (aTs ~= bTs) then
        return aTs < bTs
    end
    return heap.guid[i] < heap.guid[j]
end

---@param heap TacoTipSyncMinHeap
---@param i integer
---@param j integer
local function heapSwap(heap, i, j)
    heap.ts[i], heap.ts[j] = heap.ts[j], heap.ts[i]
    heap.guid[i], heap.guid[j] = heap.guid[j], heap.guid[i]
end

---@param heap TacoTipSyncMinHeap
---@param ts number
---@param guid string
local function heapPush(heap, ts, guid)
    local n = heap.n + 1
    heap.n = n
    heap.ts[n] = ts
    heap.guid[n] = guid
    local idx = n
    while (idx > 1) do
        local parent = mfloor(idx / 2)
        if (heapLess(heap, idx, parent)) then
            heapSwap(heap, idx, parent)
            idx = parent
        else
            break
        end
    end
end

---@param heap TacoTipSyncMinHeap
---@param idx integer
local function heapDown(heap, idx)
    local size = heap.n
    while (true) do
        local child = idx * 2
        if (child > size) then
            break
        end
        if (child + 1 <= size and heapLess(heap, child + 1, child)) then
            child = child + 1
        end
        if (heapLess(heap, child, idx)) then
            heapSwap(heap, idx, child)
            idx = child
        else
            break
        end
    end
end

---@param heap TacoTipSyncMinHeap
---@return number, string
local function heapPop(heap)
    local last = heap.n
    local oldestTs = heap.ts[1]
    local oldestGuid = heap.guid[1]
    if (last > 1) then
        heap.ts[1] = heap.ts[last]
        heap.guid[1] = heap.guid[last]
    end
    heap.ts[last] = nil
    heap.guid[last] = nil
    heap.n = last - 1
    if (last - 1 > 1) then
        heapDown(heap, 1)
    end
    return oldestTs, oldestGuid
end

---@param realmKey string
---@param db table<string, TacoTipSyncRecord>
---@return TacoTipSyncMinHeap
local function ensureOldestHeap(realmKey, db)
    local heap = oldestHeap[realmKey]
    if (heap) then
        return heap
    end
    local tsArr, guidArr = {}, {}
    local n = 0
    for guid, entry in pairs(db) do
        n = n + 1
        tsArr[n] = (type(entry) == "table" and tonumber(entry.timestamp) or 0)
        guidArr[n] = guid
    end
    heap = { ts = tsArr, guid = guidArr, n = n }
    for i = mfloor(n / 2), 1, -1 do
        heapDown(heap, i)
    end
    oldestHeap[realmKey] = heap
    return heap
end

-- ---------------------------------------------------------------------------
-- Compact 12-column chunk-packed SavedVariables persistence
-- ---------------------------------------------------------------------------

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

---@param s string?
---@return string
local function escapePackStr(s)
    if (type(s) ~= "string" or s == "") then
        return ""
    end
    if (not sfind(s, "[\\\t\n\r]")) then
        return s
    end
    return (sgsub(s, "[\\\t\n\r]", PACK_ESCAPE_MAP))
end

---@param s string?
---@return string
local function unescapePackStr(s)
    if (type(s) ~= "string" or s == "") then
        return ""
    end
    if (not sfind(s, "\\", 1, true)) then
        return s
    end
    return (sgsub(s, "\\([\\tnr])", PACK_UNESCAPE_MAP))
end

---@param line string
---@param out string[]
---@return integer
local function splitTabFields(line, out)
    local count = 0
    local pos = 1
    local len = #line
    while (pos <= len) do
        local sep = sfind(line, "\t", pos, true)
        count = count + 1
        if (sep) then
            out[count] = ssub(line, pos, sep - 1)
            pos = sep + 1
            if (pos > len) then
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

---@param guid string
---@param entry TacoTipSyncRecord
---@param f string[]
---@return string?
local function encodeRow(guid, entry, f)
    if (type(guid) ~= "string" or guid == "" or type(entry) ~= "table") then
        return nil
    end
    local classID = entry.classID or 0
    local specID = entry.specID or 0
    local level = entry.level or 0
    local pvpRank = entry.pvpRank or 0
    local arena = entry.arena or 0

    f[1] = escapePackStr(guid)
    f[2] = (type(entry.name) == "string" and entry.name ~= "") and escapePackStr(entry.name) or "Unknown"
    f[3] = tostring(entry.gs or 0)
    f[4] = tostring(entry.ilvl or 0)
    f[5] = tostring(entry.timestamp or 0)
    f[6] = classID > 0 and tostring(classID) or ""
    f[7] = specID > 0 and tostring(specID) or ""
    if (entry.faction == "Alliance") then
        f[8] = "A"
    elseif (entry.faction == "Horde") then
        f[8] = "H"
    else
        f[8] = ""
    end
    f[9] = (type(entry.guild) == "string" and entry.guild ~= "") and escapePackStr(entry.guild) or ""
    f[10] = level > 0 and tostring(level) or ""
    f[11] = pvpRank > 0 and tostring(pvpRank) or ""
    f[12] = arena > 0 and tostring(arena) or ""

    local last = 12
    while (last > 1 and f[last] == "") do
        last = last - 1
    end
    return tconcat(f, "\t", 1, last)
end

---@param line string
---@param f string[]
---@param hasEsc boolean?
---@return string? guid, TacoTipSyncRecord? row
local function decodeRow(line, f, hasEsc)
    local n = splitTabFields(line, f)
    if (n < 5) then
        return nil, nil
    end
    local guid = hasEsc and unescapePackStr(f[1]) or f[1]
    local name = hasEsc and unescapePackStr(f[2]) or f[2]
    local gs = tonumber(f[3])
    local ilvl = tonumber(f[4])
    local ts = tonumber(f[5])
    if (guid == "" or name == "" or not gs or not ilvl or not ts) then
        return nil, nil
    end
    local classID = (n >= 6 and f[6] ~= "" and tonumber(f[6])) or 0
    local facRaw = (n >= 8) and f[8] or ""
    local faction = nil
    if (facRaw == "A") then
        faction = "Alliance"
    elseif (facRaw == "H") then
        faction = "Horde"
    end
    ---@type TacoTipSyncRecord
    local row = {
        guid = guid,
        name = name,
        gs = gs,
        ilvl = ilvl,
        timestamp = ts,
        classID = classID,
        class = CLASS_TOKEN_BY_ID[classID] or "UNKNOWN",
        specID = (n >= 7 and f[7] ~= "" and tonumber(f[7])) or 0,
        faction = faction,
        guild = (n >= 9 and f[9] ~= "") and (hasEsc and unescapePackStr(f[9]) or f[9]) or "",
        level = (n >= 10 and f[10] ~= "" and tonumber(f[10])) or 0,
        pvpRank = (n >= 11 and f[11] ~= "" and tonumber(f[11])) or 0,
        arena = (clientHasArena() and n >= 12 and f[12] ~= "" and tonumber(f[12])) or 0,
    }
    return guid, row
end

---@param guid string
---@param row TacoTipSyncGearSnapshot
---@param f string[]
---@return string?
local function encodeGearRow(guid, row, f)
    if (type(guid) ~= "string" or guid == "" or type(row) ~= "table"
            or type(row.ids) ~= "string" or row.ids == "") then
        return nil
    end
    f[1] = escapePackStr(guid)
    f[2] = tostring(tonumber(row.t) or 0)
    f[3] = escapePackStr(row.ids)
    f[4] = (type(row.ench) == "string" and row.ench ~= "") and escapePackStr(row.ench) or ""
    f[5] = (type(row.gems) == "string" and row.gems ~= "") and escapePackStr(row.gems) or ""
    f[6] = (type(row.ils) == "string" and row.ils ~= "") and escapePackStr(row.ils) or ""
    local last = 6
    while (last > 3 and f[last] == "") do
        last = last - 1
    end
    return tconcat(f, "\t", 1, last)
end

---@param line string
---@param f string[]
---@param hasEsc boolean?
---@return string? guid, TacoTipSyncGearSnapshot? row
local function decodeGearRow(line, f, hasEsc)
    local n = splitTabFields(line, f)
    if (n < 3) then
        return nil, nil
    end
    local guid = hasEsc and unescapePackStr(f[1]) or f[1]
    local tNum = tonumber(f[2])
    local ids = hasEsc and unescapePackStr(f[3]) or f[3]
    if (guid == "" or not tNum or ids == "") then
        return nil, nil
    end
    ---@type TacoTipSyncGearSnapshot
    local row = { t = tNum, ids = ids }
    if (n >= 4 and f[4] ~= "") then row.ench = hasEsc and unescapePackStr(f[4]) or f[4] end
    if (n >= 5 and f[5] ~= "") then row.gems = hasEsc and unescapePackStr(f[5]) or f[5] end
    if (n >= 6 and f[6] ~= "") then row.ils = hasEsc and unescapePackStr(f[6]) or f[6] end
    return guid, row
end

---@return table?
local function getRoot()
    if (type(TacoTipConfig) ~= "table") then
        return nil
    end
    if (type(TacoTipConfig.syncDB) ~= "table") then
        TacoTipConfig.syncDB = {}
    end
    return TacoTipConfig.syncDB --[[@as table]]
end

---@param root table?
local function ensureUnpacked(root)
    if (type(root) ~= "table") then
        return
    end
    local rp = root.ranksPacked
    local gp = root.gearPacked
    if ((type(rp) == "table" and rp.v == PACK_FORMAT_VERSION)
            or (type(gp) == "table" and gp.v == PACK_FORMAT_VERSION)) then
        SyncDB.UnpackOnLoad()
    end
end

---@param root table?
---@param realmKey string
local function migrateLegacyDefaultRealm(root, realmKey)
    if (type(root) ~= "table" or realmKey == "DefaultRealm") then
        return
    end
    local ranksRaw = root.ranks --[[@as table<string, table<string, TacoTipSyncRecord>>?]]
    if (type(ranksRaw) == "table") then
        local ranks = ranksRaw --[[@as table<string, table<string, TacoTipSyncRecord>>]]
        local legacy = ranks["DefaultRealm"]
        if (type(legacy) == "table") then
            local dest = ranks[realmKey]
            if (type(dest) ~= "table" or next(dest) == nil) then
                ranks[realmKey] = legacy
            else
                for k, v in pairs(legacy) do
                    local cur = dest[k]
                    if (type(cur) ~= "table") then
                        dest[k] = v
                    elseif (type(v) == "table" and (tonumber(v.timestamp) or 0) > (tonumber(cur.timestamp) or 0)) then
                        dest[k] = v
                    end
                end
            end
            ranks["DefaultRealm"] = nil
            entryCount["DefaultRealm"] = nil
            oldestHeap["DefaultRealm"] = nil
            gearState.nameIndex["DefaultRealm"] = nil
            entryCount[realmKey] = nil
            oldestHeap[realmKey] = nil
            gearState.nameIndex[realmKey] = nil
        end
    end
    local gearRaw = root.gear --[[@as table<string, table<string, TacoTipSyncGearSnapshot>>?]]
    if (type(gearRaw) == "table") then
        local gear = gearRaw --[[@as table<string, table<string, TacoTipSyncGearSnapshot>>]]
        local legacyG = gear["DefaultRealm"]
        if (type(legacyG) == "table") then
            local destG = gear[realmKey]
            if (type(destG) ~= "table" or next(destG) == nil) then
                gear[realmKey] = legacyG
            else
                for k, v in pairs(legacyG) do
                    local cur = destG[k]
                    if (type(cur) ~= "table") then
                        destG[k] = v
                    elseif (type(v) == "table" and (tonumber(v.t) or 0) > (tonumber(cur.t) or 0)) then
                        destG[k] = v
                    end
                end
            end
            gear["DefaultRealm"] = nil
            gearState.entryCount["DefaultRealm"] = nil
            gearState.oldestHeap["DefaultRealm"] = nil
            gearState.entryCount[realmKey] = nil
            gearState.oldestHeap[realmKey] = nil
        end
    end
end

---@param realm string?
---@return table<string, TacoTipSyncRecord>?, string
local function getDB(realm)
    local realmKey = getRealmKey(realm)
    local root = getRoot()
    if (not root) then
        return nil, realmKey
    end
    ensureUnpacked(root)
    if (type(root.ranks) ~= "table") then
        root.ranks = {}
    end
    migrateLegacyDefaultRealm(root, realmKey)
    local ranks = root.ranks --[[@as table<string, table<string, TacoTipSyncRecord>>]]
    if (type(ranks[realmKey]) ~= "table") then
        ranks[realmKey] = {}
    end
    return ranks[realmKey], realmKey
end

---@return integer packedRankRows, integer packedGearRows
function SyncDB.PackForSave()
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
        return 0, 0
    end
    local root = TacoTipConfig.syncDB --[[@as table]]
    countDiag("packRuns")
    local hasUnknownRanksPacked = (type(root.ranksPacked) == "table" and root.ranksPacked.v ~= PACK_FORMAT_VERSION)
    local hasUnknownGearPacked = (type(root.gearPacked) == "table" and root.gearPacked.v ~= PACK_FORMAT_VERSION)
    syncDiag.unknownRanksPacked = hasUnknownRanksPacked
    syncDiag.unknownGearPacked = hasUnknownGearPacked
    if (hasUnknownRanksPacked) then countDiag("packSkippedUnknownRanks") end
    if (hasUnknownGearPacked) then countDiag("packSkippedUnknownGear") end
    if ((type(root.ranks) == "table" and type(root.ranksPacked) == "table"
            and root.ranksPacked.v == PACK_FORMAT_VERSION)
            or (type(root.gear) == "table" and type(root.gearPacked) == "table"
            and root.gearPacked.v == PACK_FORMAT_VERSION)) then
        SyncDB.UnpackOnLoad()
    end
    local fields = {}
    local lines = {}
    local packedRankRows = 0
    local packedGearRows = 0

    if (type(root.ranks) == "table" and not hasUnknownRanksPacked) then
        local packedRealms = {}
        local realmKeys = {}
        for realmKey, realmTbl in pairs(root.ranks --[[@as table<string, table>]]) do
            realmKeys[#realmKeys + 1] = realmKey
            if (type(realmKey) == "string" and type(realmTbl) == "table") then
                local chunks = {}
                local lineCount = 0
                for guid, entry in pairs(realmTbl --[[@as table<string, TacoTipSyncRecord>]]) do
                    local encoded = encodeRow(guid, entry, fields)
                    if (encoded) then
                        lineCount = lineCount + 1
                        lines[lineCount] = encoded
                        packedRankRows = packedRankRows + 1
                        if (lineCount >= PACK_CHUNK_SIZE) then
                            chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                            lineCount = 0
                        end
                    end
                end
                if (lineCount > 0) then
                    chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                end
                if (#chunks > 0) then
                    packedRealms[realmKey] = chunks
                end
            end
        end
        if (packedRankRows > 0) then
            root.ranksPacked = { v = PACK_FORMAT_VERSION, realms = packedRealms }
        elseif (type(root.ranksPacked) ~= "table" or root.ranksPacked.v == PACK_FORMAT_VERSION) then
            root.ranksPacked = nil
        end
        root.ranks = nil
        for i = 1, #realmKeys do
            local rk = realmKeys[i]
            if (type(rk) == "string") then
                entryCount[rk] = nil
                oldestHeap[rk] = nil
                gearState.nameIndex[rk] = nil
            end
        end
    end

    if (type(root.gear) == "table" and not hasUnknownGearPacked) then
        local packedGearRealms = {}
        local realmKeys = {}
        for realmKey, realmTbl in pairs(root.gear --[[@as table<string, table>]]) do
            realmKeys[#realmKeys + 1] = realmKey
            if (type(realmKey) == "string" and type(realmTbl) == "table") then
                local chunks = {}
                local lineCount = 0
                for guid, row in pairs(realmTbl --[[@as table<string, TacoTipSyncGearSnapshot>]]) do
                    local encoded = encodeGearRow(guid, row, fields)
                    if (encoded) then
                        lineCount = lineCount + 1
                        lines[lineCount] = encoded
                        packedGearRows = packedGearRows + 1
                        if (lineCount >= PACK_CHUNK_SIZE) then
                            chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                            lineCount = 0
                        end
                    end
                end
                if (lineCount > 0) then
                    chunks[#chunks + 1] = tconcat(lines, "\n", 1, lineCount)
                end
                if (#chunks > 0) then
                    packedGearRealms[realmKey] = chunks
                end
            end
        end
        if (packedGearRows > 0) then
            root.gearPacked = { v = PACK_FORMAT_VERSION, realms = packedGearRealms }
        elseif (type(root.gearPacked) ~= "table" or root.gearPacked.v == PACK_FORMAT_VERSION) then
            root.gearPacked = nil
        end
        root.gear = nil
        for i = 1, #realmKeys do
            local rk = realmKeys[i]
            if (type(rk) == "string") then
                gearState.entryCount[rk] = nil
                gearState.oldestHeap[rk] = nil
            end
        end
    end

    syncDiag.lastPackRanks = packedRankRows
    syncDiag.lastPackGear = packedGearRows
    return packedRankRows, packedGearRows
end

---@return integer unpackedRankRows, integer unpackedGearRows
function SyncDB.UnpackOnLoad()
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
        return 0, 0
    end
    local root = TacoTipConfig.syncDB --[[@as table]]
    countDiag("unpackRuns")
    local fields = {}
    local unpackedRankRows = 0
    local unpackedGearRows = 0

    local rp = root.ranksPacked
    if (type(rp) == "table" and rp.v == PACK_FORMAT_VERSION and type(rp.realms) == "table") then
        if (type(root.ranks) ~= "table") then
            root.ranks = {}
        end
        local ranks = root.ranks --[[@as table<string, table<string, TacoTipSyncRecord>>]]
        for realmKey, chunks in pairs(rp.realms --[[@as table<string, string[]>]]) do
            if (type(realmKey) == "string" and type(chunks) == "table") then
                if (type(ranks[realmKey]) ~= "table") then
                    ranks[realmKey] = {}
                end
                local realmTbl = ranks[realmKey]
                local wasEmpty = (next(realmTbl) == nil)
                local insertedCount = 0
                for c = 1, #chunks do
                    local chunk = chunks[c]
                    if (type(chunk) == "string" and chunk ~= "") then
                        local hasEsc = sfind(chunk, "\\", 1, true) ~= nil
                        local pos = 1
                        local len = #chunk
                        while (pos <= len) do
                            local nl = sfind(chunk, "\n", pos, true)
                            local line = nl and ssub(chunk, pos, nl - 1) or ssub(chunk, pos)
                            pos = nl and (nl + 1) or (len + 1)
                            if (line ~= "") then
                                local guid, row = decodeRow(line, fields, hasEsc)
                                if (guid and row) then
                                    local existing = realmTbl[guid]
                                    if (existing == nil) then
                                        insertedCount = insertedCount + 1
                                        realmTbl[guid] = row
                                    elseif (type(existing) ~= "table"
                                            or (tonumber(existing.timestamp) or 0) <= (row.timestamp or 0)) then
                                        realmTbl[guid] = row
                                    end
                                    unpackedRankRows = unpackedRankRows + 1
                                else
                                    countDiag("unpackDecodeErrors")
                                end
                            end
                        end
                    end
                end
                oldestHeap[realmKey] = nil
                gearState.nameIndex[realmKey] = nil
                entryCount[realmKey] = wasEmpty and insertedCount or nil
            end
        end
        root.ranksPacked = nil
    end

    local gp = root.gearPacked
    if (type(gp) == "table" and gp.v == PACK_FORMAT_VERSION and type(gp.realms) == "table") then
        if (type(root.gear) ~= "table") then
            root.gear = {}
        end
        local gear = root.gear --[[@as table<string, table<string, TacoTipSyncGearSnapshot>>]]
        for realmKey, chunks in pairs(gp.realms --[[@as table<string, string[]>]]) do
            if (type(realmKey) == "string" and type(chunks) == "table") then
                if (type(gear[realmKey]) ~= "table") then
                    gear[realmKey] = {}
                end
                local realmTbl = gear[realmKey]
                local wasEmpty = (next(realmTbl) == nil)
                local insertedCount = 0
                for c = 1, #chunks do
                    local chunk = chunks[c]
                    if (type(chunk) == "string" and chunk ~= "") then
                        local hasEsc = sfind(chunk, "\\", 1, true) ~= nil
                        local pos = 1
                        local len = #chunk
                        while (pos <= len) do
                            local nl = sfind(chunk, "\n", pos, true)
                            local line = nl and ssub(chunk, pos, nl - 1) or ssub(chunk, pos)
                            pos = nl and (nl + 1) or (len + 1)
                            if (line ~= "") then
                                local guid, row = decodeGearRow(line, fields, hasEsc)
                                if (guid and row) then
                                    local existing = realmTbl[guid]
                                    if (existing == nil) then
                                        insertedCount = insertedCount + 1
                                        realmTbl[guid] = row
                                    elseif (type(existing) ~= "table"
                                            or (tonumber(existing.t) or 0) <= (row.t or 0)) then
                                        realmTbl[guid] = row
                                    end
                                    unpackedGearRows = unpackedGearRows + 1
                                else
                                    countDiag("unpackDecodeErrors")
                                end
                            end
                        end
                    end
                end
                gearState.oldestHeap[realmKey] = nil
                gearState.entryCount[realmKey] = wasEmpty and insertedCount or nil
            end
        end
        root.gearPacked = nil
    end

    syncDiag.lastUnpackRanks = unpackedRankRows
    syncDiag.lastUnpackGear = unpackedGearRows
    return unpackedRankRows, unpackedGearRows
end

---@param record table?
---@return TacoTipSyncRecord?
local function validateRecord(record)
    if (type(record) ~= "table") then
        return nil
    end
    local guid = sanitizeString(record.guid, 128)
    local name = sanitizeDisplayString(record.name, 64)
    local gs = sanitizeNumber(record.gs, 1, MAX_GEARSCORE)
    if (not guid or not name or not gs) then
        return nil
    end
    local ilvl = sanitizeNumber(record.ilvl, 0.1, MAX_ILVL) or 0
    local now = getServerNow()
    local ts = sanitizeNumber(record.timestamp, 0, now > 0 and (now + 300) or nil) or now
    local classID = sanitizeID(record.classID)
    local classTok = sanitizeDisplayString(record.class, 32) or "UNKNOWN"
    if (classID > 0 and (classTok == "UNKNOWN" or not CLASS_ID_BY_TOKEN[classTok])) then
        classTok = CLASS_TOKEN_BY_ID[classID] or classTok
    elseif (classID == 0 and CLASS_ID_BY_TOKEN[classTok]) then
        classID = CLASS_ID_BY_TOKEN[classTok]
    end
    local facRaw = sanitizeString(record.faction, 16)
    local faction = nil
    if (facRaw == "Alliance" or facRaw == "Horde") then
        faction = facRaw
    else
        faction = resolveFactionForGUID(guid)
    end
    return {
        guid = guid,
        name = name,
        gs = mfloor(gs + 0.5),
        ilvl = mfloor(ilvl * 10 + 0.5) / 10,
        timestamp = mfloor(ts),
        class = classTok,
        classID = classID,
        specID = sanitizeID(record.specID, 9999),
        faction = faction,
        guild = sanitizeDisplayString(record.guild, 24) or "",
        level = sanitizeID(record.level),
        pvpRank = sanitizeID(record.pvpRank),
        arena = clientHasArena() and sanitizeID(record.arena) or 0,
    }
end

---@param realmKey string
---@param guid string
---@param oldName string?
local function removeSyncName(realmKey, guid, oldName)
    local idx = gearState.nameIndex[realmKey]
    if (not idx or type(oldName) ~= "string" or oldName == "" or oldName == "Unknown") then
        return
    end
    local norm = slower(oldName)
    local list = idx[norm]
    if (not list) then
        return
    end
    for i = #list, 1, -1 do
        if (list[i] == guid) then
            tremove(list, i)
        end
    end
    if (#list == 0) then
        idx[norm] = nil
    end
end

---@param realmKey string
---@param guid string
---@param name string
local function indexSyncName(realmKey, guid, name)
    local idx = gearState.nameIndex[realmKey]
    if (not idx or type(name) ~= "string" or name == "" or name == "Unknown") then
        return
    end
    local norm = slower(name)
    local list = idx[norm]
    if (not list) then
        idx[norm] = { guid }
        return
    end
    for i = 1, #list do
        if (list[i] == guid) then
            return
        end
    end
    list[#list + 1] = guid
end

---@param record table?
---@param realm string?
---@return boolean stored, string? reason
function SyncDB.StoreRecord(record, realm)
    local clean = validateRecord(record)
    if (not clean) then
        countDiag("rankInvalid")
        return false, "invalid"
    end
    local db, realmKey = getDB(realm)
    if (not db) then
        countDiag("rankInvalid")
        return false, "no-config"
    end
    local existing = db[clean.guid]
    if (existing and type(existing.timestamp) == "number" and existing.timestamp > clean.timestamp) then
        if (existing.faction == nil and clean.faction ~= nil) then
            existing.faction = clean.faction
        end
        if ((tonumber(existing.ilvl) or 0) <= 0 and clean.ilvl > 0 and existing.gs == clean.gs) then
            existing.ilvl = clean.ilvl
        end
        if ((tonumber(existing.classID) or 0) == 0 and clean.classID > 0) then
            existing.class = clean.class
            existing.classID = clean.classID
        end
        countDiag("rankUpToDate")
        return true, "up-to-date"
    end

    if (existing) then
        if (clean.name == "Unknown" and type(existing.name) == "string" and existing.name ~= "" and existing.name ~= "Unknown") then
            clean.name = existing.name
        end
        if (clean.faction == nil and (existing.faction == "Alliance" or existing.faction == "Horde")) then
            clean.faction = existing.faction
        end
        if ((clean.class == "UNKNOWN" or clean.classID == 0)
                and type(existing.class) == "string" and existing.class ~= "" and existing.class ~= "UNKNOWN") then
            clean.class = existing.class
            if (clean.classID == 0) then
                clean.classID = existing.classID or CLASS_ID_BY_TOKEN[existing.class] or 0
            end
        end
        if (clean.ilvl == 0 and type(existing.ilvl) == "number" and existing.ilvl > 0 and existing.gs == clean.gs) then
            clean.ilvl = existing.ilvl
        end
        if (clean.specID == 0 and type(existing.specID) == "number" and existing.specID > 0) then
            clean.specID = existing.specID
        end
        if (clean.guild == "" and type(existing.guild) == "string" and existing.guild ~= "") then
            clean.guild = existing.guild
        end
        if (clean.level == 0 and type(existing.level) == "number" and existing.level > 0) then
            clean.level = existing.level
        end
        if (clean.pvpRank == 0 and type(existing.pvpRank) == "number" and existing.pvpRank > 0) then
            clean.pvpRank = existing.pvpRank
        end
        if (clientHasArena() and clean.arena == 0 and type(existing.arena) == "number" and existing.arena > 0) then
            clean.arena = existing.arena
        end
    end

    if (entryCount[realmKey] == nil) then
        local seeded = 0
        for _ in pairs(db) do
            seeded = seeded + 1
        end
        entryCount[realmKey] = seeded
    end

    if (existing and type(existing.name) == "string" and existing.name ~= ""
            and slower(existing.name) ~= slower(clean.name)) then
        gearState.nameIndex[realmKey] = nil
    end

    local isNewRow = (existing == nil)
    db[clean.guid] = clean
    indexSyncName(realmKey, clean.guid, clean.name)
    if (isNewRow) then
        entryCount[realmKey] = entryCount[realmKey] + 1
    end

    if (entryCount[realmKey] > MAX_CAPACITY) then
        local heapExisted = (oldestHeap[realmKey] ~= nil)
        local heap = ensureOldestHeap(realmKey, db)
        if (isNewRow and heapExisted) then
            heapPush(heap, clean.timestamp, clean.guid)
        end
        local rebuiltOnce = false
        local evictedInPass = 0
        while (entryCount[realmKey] > MAX_CAPACITY) do
            if (heap.n == 0) then
                if (rebuiltOnce and evictedInPass == 0) then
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
                if (heap.n == 0) then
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
            if (row ~= nil) then
                local rowTs = (type(row) == "table" and tonumber(row.timestamp)) or nil
                if (rowTs == nil) then
                    db[oldestGuid] = nil
                    entryCount[realmKey] = entryCount[realmKey] - 1
                    evictedInPass = evictedInPass + 1
                    countDiag("rankEvicted")
                elseif (rowTs ~= oldestTs) then
                    heapPush(heap, rowTs, oldestGuid)
                else
                    if (type(row) == "table" and type(row.name) == "string") then
                        removeSyncName(realmKey, oldestGuid, row.name)
                    end
                    db[oldestGuid] = nil
                    entryCount[realmKey] = entryCount[realmKey] - 1
                    evictedInPass = evictedInPass + 1
                    countDiag("rankEvicted")
                end
            end
        end
    end
    if (channel.topCache and channel.topCache.realm == realmKey) then
        local tc = channel.topCache.rows
        local minTop = (#tc > 0 and tc[#tc] and tc[#tc].gs) or 0
        if (#tc < 3 or clean.gs >= minTop) then
            channel.topCache = nil
        else
            for ti = 1, #tc do
                if (tc[ti].guid == clean.guid) then
                    channel.topCache = nil
                    break
                end
            end
        end
    end
    countDiag("rankStored")
    return true, "stored"
end

---@param guid string?
---@param realm string?
---@return TacoTipSyncRecord?
function SyncDB.GetRecord(guid, realm)
    if (isSecretValue(guid) or type(guid) ~= "string" or guid == "") then
        return nil
    end
    if (yieldedToExtras) then
        local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
        if (type(rankDB) == "table" and type(rankDB.GetRecord) == "function") then
            local okR, rec = pcall(rankDB.GetRecord, guid, realm)
            if (okR and type(rec) == "table") then
                return rec --[[@as TacoTipSyncRecord]]
            end
        end
        return nil
    end
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
        return nil
    end
    local root = TacoTipConfig.syncDB --[[@as table]]
    ensureUnpacked(root)
    local ranks = root.ranks
    if (type(ranks) ~= "table") then
        return nil
    end
    local realmKey = getRealmKey(realm)
    migrateLegacyDefaultRealm(root, realmKey)
    local realmTbl = ranks[realmKey]
    if (type(realmTbl) ~= "table") then
        return nil
    end
    local row = realmTbl[guid]
    if (type(row) ~= "table") then
        return nil
    end
    return row --[[@as TacoTipSyncRecord]]
end

---@param name string?
---@param classTok string?
---@param realm string?
---@return TacoTipSyncRecord?
function SyncDB.FindRecordByName(name, classTok, realm)
    if (isSecretValue(name) or type(name) ~= "string" or name == "") then
        return nil
    end
    if (yieldedToExtras) then
        local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
        if (type(rankDB) == "table" and type(rankDB.FindRecordByName) == "function") then
            local okF, rec = pcall(rankDB.FindRecordByName, name, classTok, realm)
            if (okF and type(rec) == "table") then
                return rec --[[@as TacoTipSyncRecord]]
            end
        end
        return nil
    end
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
        return nil
    end
    local root = TacoTipConfig.syncDB --[[@as table]]
    ensureUnpacked(root)
    local ranks = root.ranks
    if (type(ranks) ~= "table") then
        return nil
    end
    local realmKey = getRealmKey(realm)
    migrateLegacyDefaultRealm(root, realmKey)
    local realmTbl = ranks[realmKey] --[[@as table<string, TacoTipSyncRecord>?]]
    if (type(realmTbl) ~= "table") then
        return nil
    end
    local idx = gearState.nameIndex[realmKey]
    if (not idx) then
        idx = {}
        gearState.nameIndex[realmKey] = idx
        for guid, entry in pairs(realmTbl) do
            if (type(entry) == "table" and type(entry.name) == "string"
                    and entry.name ~= "" and entry.name ~= "Unknown") then
                local norm = slower(entry.name)
                local list = idx[norm]
                if (not list) then
                    idx[norm] = { guid }
                else
                    list[#list + 1] = guid
                end
            end
        end
    end
    local normQuery = slower(smatch(name, "^%s*(.-)%s*$") or "")
    local cleanClass = (not isSecretValue(classTok) and type(classTok) == "string" and classTok ~= "")
        and classTok or nil

    ---@param key string?
    ---@return TacoTipSyncRecord?
    local function searchBucket(key)
        if (type(key) ~= "string" or key == "") then
            return nil
        end
        local candidates = idx[key]
        if (not candidates) then
            return nil
        end
        local best = nil ---@type TacoTipSyncRecord?
        local bestClassMatch = false
        for i = 1, #candidates do
            local row = realmTbl[candidates[i]]
            if (type(row) == "table" and (tonumber(row.gs) or 0) > 0
                    and type(row.name) == "string" and slower(row.name) == key) then
                local rowClassMatch = (cleanClass ~= nil and row.class == cleanClass)
                if (not best) then
                    best = row
                    bestClassMatch = rowClassMatch
                elseif (rowClassMatch and not bestClassMatch) then
                    best = row
                    bestClassMatch = true
                elseif (rowClassMatch == bestClassMatch
                        and (tonumber(row.timestamp) or 0) > (tonumber(best.timestamp) or 0)) then
                    best = row
                end
            end
        end
        return best
    end

    ---@param suffix string?
    ---@return boolean
    local function suffixMatchesRealm(suffix)
        if (type(suffix) ~= "string" or suffix == "") then
            return false
        end
        local normSuffix = slower(sgsub(suffix, "[%s%-']", ""))
        if (normSuffix == "") then
            return false
        end
        if (normSuffix == slower(sgsub(realmKey, "[%s%-']", ""))) then
            return true
        end
        local gNorm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
        if (type(gNorm) == "function") then
            local okN, nr = pcall(gNorm)
            if (okN and not isSecretValue(nr) and type(nr) == "string" and nr ~= ""
                    and normSuffix == slower(sgsub(nr, "[%s%-']", ""))) then
                return true
            end
        end
        local gRealm = rawget(_G, "GetRealmName") --[[@as function?]]
        if (type(gRealm) == "function") then
            local okR, rn = pcall(gRealm)
            if (okR and not isSecretValue(rn) and type(rn) == "string" and rn ~= ""
                    and normSuffix == slower(sgsub(rn, "[%s%-']", ""))) then
                return true
            end
        end
        return false
    end

    local best = searchBucket(normQuery)
    if (not best and sfind(normQuery, "-", 1, true)) then
        local base, suffix = smatch(normQuery, "^(.-)%-([^%-]+)$")
        if (base and base ~= "" and suffix and suffixMatchesRealm(suffix)) then
            best = searchBucket(base)
            if (not best and sfind(base, "-", 1, true)) then
                best = searchBucket(sgsub(base, "%-", " "))
            end
        end
        if (not best and sfind(normQuery, "-", 1, true)) then
            local firstBase, restSuffix = smatch(normQuery, "^([^%-]+)%-(.+)$")
            if (firstBase and firstBase ~= "" and restSuffix and suffixMatchesRealm(restSuffix)) then
                best = searchBucket(firstBase)
            end
        end
        if (not best and isForeverClient()) then
            local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
            local okReg, isReg = false, false
            if (type(regFn) == "function") then
                okReg, isReg = pcall(regFn)
            end
            if (okReg and not isSecretValue(isReg) and isReg == true) then
                local f1, f2, fRest = smatch(normQuery, "^([^%-]+)%-([^%-]+)%-(.+)$")
                if (f1 and f2 and fRest and suffixMatchesRealm(fRest)) then
                    best = searchBucket(f1 .. " " .. f2)
                elseif (not best) then
                    local spaceLeft, spaceRealm = smatch(normQuery, "^([^%-]+%s+[^%-]+)%-(.+)$")
                    if (spaceLeft and spaceRealm) then
                        local hasRealm = false
                        local gNorm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
                        if (type(gNorm) == "function") then
                            local okN, nr = pcall(gNorm)
                            if (okN and not isSecretValue(nr) and type(nr) == "string" and nr ~= "") then hasRealm = true end
                        end
                        if (not hasRealm) then
                            local gRealm = rawget(_G, "GetRealmName") --[[@as function?]]
                            if (type(gRealm) == "function") then
                                local okR, rn = pcall(gRealm)
                                if (okR and not isSecretValue(rn) and type(rn) == "string" and rn ~= "") then hasRealm = true end
                            end
                        end
                        if (suffixMatchesRealm(spaceRealm) or not hasRealm) then
                            best = searchBucket(spaceLeft)
                        end
                    end
                end
            end
        end
        if (not best and smatch(normQuery, "^[^%-]+%-[^%-]+$")) then
            best = searchBucket(sgsub(normQuery, "%-", " "))
        end
    end
    return best
end

---@param realm string?
---@param maxAgeDays number?
---@param maxCapacity integer?
---@return integer
local function pruneRealm(realm, maxAgeDays, maxCapacity)
    local db, realmKey = getDB(realm)
    if (not db) then
        return 0
    end
    local ageLimit = (maxAgeDays or MAX_AGE_DAYS) * 24 * 3600
    local cap = maxCapacity or MAX_CAPACITY
    local now = getServerNow()
    local cutoff = (now > ageLimit) and (now - ageLimit) or 0
    local removed = 0
    local survivingCount = 0

    for guid, entry in pairs(db) do
        if (type(entry) ~= "table" or (entry.timestamp or 0) < cutoff) then
            db[guid] = nil
            removed = removed + 1
        else
            survivingCount = survivingCount + 1
        end
    end

    if (survivingCount > cap) then
        local evictGuids = {}
        for guid in pairs(db) do
            evictGuids[#evictGuids + 1] = guid
        end
        ---@param a string
        ---@param b string
        ---@return boolean
        tsort(evictGuids, function(a, b)
            local ea, eb = db[a], db[b]
            local ta = (type(ea) == "table" and tonumber(ea.timestamp)) or 0
            local tb = (type(eb) == "table" and tonumber(eb.timestamp)) or 0
            if (ta ~= tb) then
                return ta < tb
            end
            return a < b
        end)
        local toEvict = survivingCount - cap
        for i = 1, toEvict do
            local g = evictGuids[i]
            if (g and db[g] ~= nil) then
                db[g] = nil
                removed = removed + 1
            end
        end
        survivingCount = cap
    end

    entryCount[realmKey] = survivingCount
    oldestHeap[realmKey] = nil
    gearState.nameIndex[realmKey] = nil
    if (channel.topCache and channel.topCache.realm == realmKey) then
        channel.topCache = nil
    end
    return removed
end

-- ---------------------------------------------------------------------------
-- Bounded Gear Persistence (2,500-player cap, 7-day TTL, chunk-packed)
-- ---------------------------------------------------------------------------

do
    ---@param realm string?
    ---@return table<string, TacoTipSyncGearSnapshot>?, string
    local function getGearDB(realm)
        local realmKey = getRealmKey(realm)
        local root = getRoot()
        if (not root) then
            return nil, realmKey
        end
        ensureUnpacked(root)
        if (type(root.gear) ~= "table") then
            root.gear = {}
        end
        migrateLegacyDefaultRealm(root, realmKey)
        local gear = root.gear --[[@as table<string, table<string, TacoTipSyncGearSnapshot>>]]
        if (type(gear[realmKey]) ~= "table") then
            gear[realmKey] = {}
        end
        return gear[realmKey], realmKey
    end

    ---@param realmKey string
    ---@param db table<string, TacoTipSyncGearSnapshot>
    ---@return TacoTipSyncMinHeap
    local function ensureGearOldestHeap(realmKey, db)
        local heap = gearState.oldestHeap[realmKey]
        if (heap) then
            return heap
        end
        local tsArr, guidArr = {}, {}
        local n = 0
        for guid, entry in pairs(db) do
            n = n + 1
            tsArr[n] = (type(entry) == "table" and tonumber(entry.t) or 0)
            guidArr[n] = guid
        end
        heap = { ts = tsArr, guid = guidArr, n = n }
        for i = mfloor(n / 2), 1, -1 do
            heapDown(heap, i)
        end
        gearState.oldestHeap[realmKey] = heap
        return heap
    end

    ---@param ids string?
    ---@return string[]? ordered, string? canonical
    function SyncDB.ParseGearIDs(ids)
        if (isSecretValue(ids) or type(ids) ~= "string" or ids == "") then
            return nil
        end
        local allowed = gearState.allowedSlots
        local seen = {}
        for pair in ids:gmatch("[^,]+") do
            local slotText, itemText = pair:match("^(%d+)=(%d+)$")
            local slot, item = tonumber(slotText), tonumber(itemText)
            if (slot and item and allowed[slot] and item > 0
                    and item == mfloor(item) and seen[slot] == nil) then
                seen[slot] = item
            end
        end
        local ordered = {}
        for i = 1, #SyncDB.GEAR_SLOTS do
            local slot = SyncDB.GEAR_SLOTS[i]
            if (seen[slot]) then
                ordered[#ordered + 1] = slot .. "=" .. seen[slot]
            end
        end
        if (#ordered == 0) then
            return nil
        end
        return ordered, tconcat(ordered, ",")
    end

    ---@param raw string?
    ---@param isGems boolean?
    ---@return string?
    local function sanitizeGearExtra(raw, isGems)
        if (isSecretValue(raw) or type(raw) ~= "string" or raw == "") then
            return nil
        end
        local allowed = gearState.allowedSlots
        local seen = {}
        for pair in raw:gmatch("[^,]+") do
            local slotText, valText = pair:match("^(%d+)=(.+)$")
            local slot = tonumber(slotText)
            if (slot and valText and allowed[slot] and seen[slot] == nil) then
                if (isGems) then
                    local cleanG = {}
                    for tok in valText:gmatch("[^:]+") do
                        local gid = tonumber(tok)
                        if (gid and gid > 0 and gid == mfloor(gid)) then
                            cleanG[#cleanG + 1] = tostring(gid)
                        end
                    end
                    if (#cleanG > 0) then
                        seen[slot] = tconcat(cleanG, ":")
                    end
                else
                    local v = tonumber(valText)
                    if (v and v > 0 and v == mfloor(v)) then
                        seen[slot] = tostring(v)
                    end
                end
            end
        end
        local ordered = {}
        for i = 1, #SyncDB.GEAR_SLOTS do
            local slot = SyncDB.GEAR_SLOTS[i]
            if (seen[slot]) then
                ordered[#ordered + 1] = slot .. "=" .. seen[slot]
            end
        end
        if (#ordered == 0) then
            return nil
        end
        return tconcat(ordered, ",")
    end

    ---@param ids string
    ---@return table<integer, integer>
    local function mapGearRun(ids)
        local out = {}
        for pair in ids:gmatch("[^,]+") do
            local sText, iText = pair:match("^(%d+)=(%d+)$")
            local s, id = tonumber(sText), tonumber(iText)
            if (s and id) then
                out[s] = id
            end
        end
        return out
    end

    ---@param slotMap table<integer, integer>
    ---@return string
    local function rebuildGearRun(slotMap)
        local ordered = {}
        for i = 1, #SyncDB.GEAR_SLOTS do
            local slot = SyncDB.GEAR_SLOTS[i]
            if (slotMap[slot]) then
                ordered[#ordered + 1] = slot .. "=" .. slotMap[slot]
            end
        end
        return tconcat(ordered, ",")
    end

    ---@param extraStr string?
    ---@param changedSlots table<integer, boolean>
    ---@return string?
    local function stripChangedExtraSlots(extraStr, changedSlots)
        if (type(extraStr) ~= "string" or extraStr == "" or next(changedSlots) == nil) then
            return extraStr
        end
        local kept = {}
        for part in extraStr:gmatch("[^,]+") do
            local sText = part:match("^(%d+)=")
            local sNum = sText and tonumber(sText)
            if (not sNum or not changedSlots[sNum]) then
                kept[#kept + 1] = part
            end
        end
        if (#kept == 0) then
            return nil
        end
        return tconcat(kept, ",")
    end

    ---@param existingStr string?
    ---@param incomingStr string?
    ---@param changedSlots table<integer, boolean>?
    ---@return string?
    local function mergeGearExtraRun(existingStr, incomingStr, changedSlots)
        local baseStr = existingStr
        if (changedSlots) then
            baseStr = stripChangedExtraSlots(existingStr, changedSlots)
        end
        if (type(incomingStr) ~= "string" or incomingStr == "") then
            return baseStr
        end
        if (type(baseStr) ~= "string" or baseStr == "") then
            return incomingStr
        end
        local merged = {}
        for part in baseStr:gmatch("[^,]+") do
            local sText, vText = part:match("^(%d+)=(.+)$")
            local sNum = sText and tonumber(sText)
            if (sNum and vText) then
                merged[sNum] = vText
            end
        end
        for part in incomingStr:gmatch("[^,]+") do
            local sText, vText = part:match("^(%d+)=(.+)$")
            local sNum = sText and tonumber(sText)
            if (sNum and vText) then
                merged[sNum] = vText
            end
        end
        local ordered = {}
        for i = 1, #SyncDB.GEAR_SLOTS do
            local slot = SyncDB.GEAR_SLOTS[i]
            if (merged[slot]) then
                ordered[#ordered + 1] = slot .. "=" .. merged[slot]
            end
        end
        if (#ordered == 0) then
            return nil
        end
        return tconcat(ordered, ",")
    end

    ---@param guid string?
    ---@param t number?
    ---@param ids string?
    ---@param realm string?
    ---@param extras table?
    ---@return boolean stored, string? reason
    function SyncDB.StoreGear(guid, t, ids, realm, extras)
        if (isSecretValue(guid) or type(guid) ~= "string") then
            countDiag("gearInvalid")
            return false, "bad-guid"
        end
        local clean = smatch(sgsub(guid, "[%c;]", ""), "^%s*(.-)%s*$") or ""
        if (clean == "" or #clean > 128) then
            countDiag("gearInvalid")
            return false, "bad-guid"
        end
        local stamp = mfloor(tonumber(t) or 0)
        if (stamp ~= stamp or stamp < 0 or stamp == math.huge) then
            stamp = 0
        end
        local now = getServerNow()
        if (now > 0 and stamp > now + 300) then
            stamp = now
        end
        local ordered = SyncDB.ParseGearIDs(ids)
        if (not ordered) then
            countDiag("gearInvalid")
            return false, "empty"
        end
        local cleanEnch = type(extras) == "table" and sanitizeGearExtra(extras.ench, false) or nil
        local cleanGems = type(extras) == "table" and sanitizeGearExtra(extras.gems, true) or nil
        local cleanIls = type(extras) == "table" and sanitizeGearExtra(extras.ils, false) or nil
        local replaceMode = (type(extras) == "table" and extras.replace == true)

        local db, realmKey = getGearDB(realm)
        if (not db) then
            countDiag("gearInvalid")
            return false, "no-config"
        end
        local existing = db[clean]
        if (type(existing) == "table" and type(existing.t) == "number") then
            if (stamp < existing.t) then
                countDiag("gearStale")
                return false, "stale"
            end
            if (stamp == existing.t and type(existing.ids) == "string") then
                if (replaceMode) then
                    local repMap = {}
                    for _, pair in ipairs(ordered) do
                        local sText, iText = pair:match("^(%d+)=(%d+)$")
                        local slot, itemID = tonumber(sText), tonumber(iText)
                        if (slot and itemID) then
                            repMap[slot] = itemID
                        end
                    end
                    local repIds = rebuildGearRun(repMap)
                    if (existing.ids == repIds and existing.ench == cleanEnch
                            and existing.gems == cleanGems and existing.ils == cleanIls) then
                        countDiag("gearUnchanged")
                        return true, "unchanged"
                    end
                    existing.ids = repIds
                    existing.ench = cleanEnch
                    existing.gems = cleanGems
                    existing.ils = cleanIls
                    countDiag("gearStored")
                    return true, "stored"
                end
                local slotMap = mapGearRun(existing.ids)
                local changedSlots = {}
                local changed = false
                for _, pair in ipairs(ordered) do
                    local sText, iText = pair:match("^(%d+)=(%d+)$")
                    local slot, itemID = tonumber(sText), tonumber(iText)
                    if (slot and itemID) then
                        if (slotMap[slot] == nil) then
                            slotMap[slot] = itemID
                            changed = true
                        elseif (slotMap[slot] ~= itemID) then
                            slotMap[slot] = itemID
                            changedSlots[slot] = true
                            changed = true
                        end
                    end
                end
                local nextEnch = cleanEnch and mergeGearExtraRun(existing.ench, cleanEnch, changedSlots)
                    or stripChangedExtraSlots(existing.ench, changedSlots)
                local nextGems = cleanGems and mergeGearExtraRun(existing.gems, cleanGems, changedSlots)
                    or stripChangedExtraSlots(existing.gems, changedSlots)
                local nextIls = cleanIls and mergeGearExtraRun(existing.ils, cleanIls, changedSlots)
                    or stripChangedExtraSlots(existing.ils, changedSlots)
                local extrasChanged = (nextEnch ~= existing.ench)
                    or (nextGems ~= existing.gems)
                    or (nextIls ~= existing.ils)
                if (not changed and not extrasChanged) then
                    countDiag("gearUnchanged")
                    return true, "unchanged"
                end
                existing.ids = rebuildGearRun(slotMap)
                existing.ench = nextEnch
                existing.gems = nextGems
                existing.ils = nextIls
                countDiag("gearFilled")
                return true, "filled"
            end
        end

        local slotMap = {}
        local changedSlots = {}
        if (not replaceMode and type(existing) == "table" and type(existing.ids) == "string") then
            slotMap = mapGearRun(existing.ids)
        end
        for _, pair in ipairs(ordered) do
            local sText, iText = pair:match("^(%d+)=(%d+)$")
            local slot, itemID = tonumber(sText), tonumber(iText)
            if (slot and itemID) then
                if (slotMap[slot] ~= nil and slotMap[slot] ~= itemID) then
                    changedSlots[slot] = true
                end
                slotMap[slot] = itemID
            end
        end
        local newIds = rebuildGearRun(slotMap)
        if (type(existing) == "table" and existing.ids == newIds) then
            existing.t = stamp
            if (replaceMode) then
                existing.ench = cleanEnch
                existing.gems = cleanGems
                existing.ils = cleanIls
            else
                if (cleanEnch) then
                    existing.ench = mergeGearExtraRun(existing.ench, cleanEnch, changedSlots)
                elseif (next(changedSlots) ~= nil) then
                    existing.ench = stripChangedExtraSlots(existing.ench, changedSlots)
                end
                if (cleanGems) then
                    existing.gems = mergeGearExtraRun(existing.gems, cleanGems, changedSlots)
                elseif (next(changedSlots) ~= nil) then
                    existing.gems = stripChangedExtraSlots(existing.gems, changedSlots)
                end
                if (cleanIls) then
                    existing.ils = mergeGearExtraRun(existing.ils, cleanIls, changedSlots)
                elseif (next(changedSlots) ~= nil) then
                    existing.ils = stripChangedExtraSlots(existing.ils, changedSlots)
                end
            end
            countDiag("gearStored")
            return true, "stored"
        end

        if (gearState.entryCount[realmKey] == nil) then
            local seeded = 0
            for _ in pairs(db) do
                seeded = seeded + 1
            end
            gearState.entryCount[realmKey] = seeded
        end
        local isNewRow = (existing == nil)
        if (isNewRow) then
            gearState.entryCount[realmKey] = gearState.entryCount[realmKey] + 1
        end

        ---@type TacoTipSyncGearSnapshot
        local rowObj = { t = stamp, ids = newIds }
        if (not replaceMode and type(existing) == "table") then
            rowObj.ench = cleanEnch and mergeGearExtraRun(existing.ench, cleanEnch, changedSlots)
                or stripChangedExtraSlots(existing.ench, changedSlots)
            rowObj.gems = cleanGems and mergeGearExtraRun(existing.gems, cleanGems, changedSlots)
                or stripChangedExtraSlots(existing.gems, changedSlots)
            rowObj.ils = cleanIls and mergeGearExtraRun(existing.ils, cleanIls, changedSlots)
                or stripChangedExtraSlots(existing.ils, changedSlots)
        else
            rowObj.ench = cleanEnch
            rowObj.gems = cleanGems
            rowObj.ils = cleanIls
        end
        db[clean] = rowObj

        if (gearState.entryCount[realmKey] > GEAR_MAX_ENTRIES) then
            local ownGuid = safeUnitGUID("player")
            local heapExisted = (gearState.oldestHeap[realmKey] ~= nil)
            local heap = ensureGearOldestHeap(realmKey, db)
            if (isNewRow and heapExisted) then
                heapPush(heap, stamp, clean)
            end
            local rebuiltOnce = false
            local evictedInPass = 0
            while (gearState.entryCount[realmKey] > GEAR_MAX_ENTRIES) do
                if (heap.n == 0) then
                    if (rebuiltOnce and evictedInPass == 0) then
                        local measured = 0
                        for _ in pairs(db) do
                            measured = measured + 1
                        end
                        gearState.entryCount[realmKey] = measured
                        break
                    end
                    rebuiltOnce = true
                    evictedInPass = 0
                    gearState.oldestHeap[realmKey] = nil
                    heap = ensureGearOldestHeap(realmKey, db)
                    if (heap.n == 0) then
                        local measured = 0
                        for _ in pairs(db) do
                            measured = measured + 1
                        end
                        gearState.entryCount[realmKey] = measured
                        break
                    end
                end
                local oldestTs, oldestGuid = heapPop(heap)
                if (ownGuid and oldestGuid == ownGuid) then
                    -- Never evict the local player's own gear snapshot on capacity.
                else
                    local row = db[oldestGuid]
                    if (row ~= nil) then
                        local rowTs = (type(row) == "table" and tonumber(row.t)) or nil
                        if (rowTs == nil or rowTs == oldestTs) then
                            db[oldestGuid] = nil
                            gearState.entryCount[realmKey] = gearState.entryCount[realmKey] - 1
                            evictedInPass = evictedInPass + 1
                            countDiag("gearEvicted")
                        else
                            heapPush(heap, rowTs, oldestGuid)
                        end
                    end
                end
            end
        end
        countDiag("gearStored")
        return true, "stored"
    end

    ---@param guid string?
    ---@param realm string?
    ---@return TacoTipSyncGearSnapshot?
    function SyncDB.GetGear(guid, realm)
        if (isSecretValue(guid) or type(guid) ~= "string" or guid == "") then
            return nil
        end
        if (yieldedToExtras) then
            local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
            if (type(rankDB) == "table" and type(rankDB.GetGear) == "function") then
                local okG, row = pcall(rankDB.GetGear, guid, realm)
                if (okG and type(row) == "table") then
                    return row --[[@as TacoTipSyncGearSnapshot]]
                end
            end
            return nil
        end
        if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
            return nil
        end
        local root = TacoTipConfig.syncDB --[[@as table]]
        ensureUnpacked(root)
        local gear = root.gear
        if (type(gear) ~= "table") then
            return nil
        end
        local realmKey = getRealmKey(realm)
        migrateLegacyDefaultRealm(root, realmKey)
        local db = gear[realmKey]
        if (type(db) ~= "table") then
            return nil
        end
        local row = db[guid]
        if (type(row) ~= "table" or type(row.ids) ~= "string") then
            return nil
        end
        ---@type TacoTipSyncGearSnapshot
        local out = { t = tonumber(row.t) or 0, ids = row.ids }
        if (type(row.ench) == "string" and row.ench ~= "") then out.ench = row.ench end
        if (type(row.gems) == "string" and row.gems ~= "") then out.gems = row.gems end
        if (type(row.ils) == "string" and row.ils ~= "") then out.ils = row.ils end
        return out
    end

    ---@param items table?
    ---@param isSelf boolean?
    ---@return { ids: string, ench: string?, gems: string?, ils: string? }?
    function SyncDB.BuildGearFromItems(items, isSelf)
        local src = items
        if (type(src) ~= "table" and isSelf) then
            local getLink = rawget(_G, "GetInventoryItemLink") --[[@as function?]]
            if (type(getLink) ~= "function") then
                return nil
            end
            local selfLinks = {}
            for i = 1, #SyncDB.GEAR_SLOTS do
                local slot = SyncDB.GEAR_SLOTS[i]
                local okL, link = pcall(getLink, "player", slot)
                if (okL and not isSecretValue(link) and type(link) == "string" and link ~= "") then
                    selfLinks[slot] = link
                end
            end
            src = selfLinks
        end
        if (type(src) ~= "table") then
            return nil
        end
        local cItem = rawget(_G, "C_Item") --[[@as table?]]
        local isCachedFn = (type(cItem) == "table" and type(cItem.IsItemDataCachedByID) == "function")
            and cItem.IsItemDataCachedByID or nil
        local getIlvlFn = (type(cItem) == "table" and type(cItem.GetDetailedItemLevelInfo) == "function")
            and cItem.GetDetailedItemLevelInfo
            or (rawget(_G, "GetDetailedItemLevelInfo") --[[@as function?]])

        local idParts, enchParts, gemParts, ilParts = {}, {}, {}, {}
        for i = 1, #SyncDB.GEAR_SLOTS do
            local slot = SyncDB.GEAR_SLOTS[i]
            local link = src[slot]
            if (not isSecretValue(link) and type(link) == "string" and link ~= "") then
                local idStr, enchStr, g1, g2, g3, g4 = smatch(link, "item:(%d+):(%d*):(%d*):(%d*):(%d*):(%d*)")
                local itemID = tonumber(idStr)
                if (itemID and itemID > 0 and itemID == mfloor(itemID)) then
                    idParts[#idParts + 1] = slot .. "=" .. itemID
                    local enchID = tonumber(enchStr)
                    if (enchID and enchID > 0 and enchID == mfloor(enchID)) then
                        enchParts[#enchParts + 1] = slot .. "=" .. enchID
                    end
                    if (g1 ~= "" or g2 ~= "" or g3 ~= "" or g4 ~= "") then
                        local gList = {}
                        local g1n, g2n, g3n, g4n = tonumber(g1), tonumber(g2), tonumber(g3), tonumber(g4)
                        if (g1n and g1n > 0 and g1n == mfloor(g1n)) then gList[#gList + 1] = tostring(g1n) end
                        if (g2n and g2n > 0 and g2n == mfloor(g2n)) then gList[#gList + 1] = tostring(g2n) end
                        if (g3n and g3n > 0 and g3n == mfloor(g3n)) then gList[#gList + 1] = tostring(g3n) end
                        if (g4n and g4n > 0 and g4n == mfloor(g4n)) then gList[#gList + 1] = tostring(g4n) end
                        if (#gList > 0) then
                            gemParts[#gemParts + 1] = slot .. "=" .. tconcat(gList, ":")
                        end
                    end
                    if (type(getIlvlFn) == "function") then
                        local cached = true
                        if (type(isCachedFn) == "function") then
                            local okC, isC = pcall(isCachedFn, itemID)
                            cached = (okC and not isSecretValue(isC) and isC == true)
                        end
                        if (cached) then
                            local okI, effIlvl = pcall(getIlvlFn, link)
                            if (okI and not isSecretValue(effIlvl) and type(effIlvl) == "number" and effIlvl > 0) then
                                ilParts[#ilParts + 1] = slot .. "=" .. mfloor(effIlvl)
                            end
                        end
                    end
                end
            end
        end
        if (#idParts == 0) then
            return nil
        end
        return {
            ids = tconcat(idParts, ","),
            ench = (#enchParts > 0) and tconcat(enchParts, ",") or nil,
            gems = (#gemParts > 0) and tconcat(gemParts, ",") or nil,
            ils = (#ilParts > 0) and tconcat(ilParts, ",") or nil,
        }
    end
end

---@param realm string
---@param maxAgeDays number?
---@param maxCapacity integer?
---@return integer
local function pruneGearRealm(realm, maxAgeDays, maxCapacity)
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
        return 0
    end
    local root = TacoTipConfig.syncDB --[[@as table]]
    local gear = root.gear
    if (type(gear) ~= "table" or type(gear[realm]) ~= "table") then
        return 0
    end
    local db = gear[realm] --[[@as table<string, TacoTipSyncGearSnapshot>]]
    local ageLimit = (maxAgeDays or MAX_AGE_DAYS) * 24 * 3600
    local cap = maxCapacity or GEAR_MAX_ENTRIES
    local now = getServerNow()
    local cutoff = (now > ageLimit) and (now - ageLimit) or 0
    local removed = 0
    local survivingCount = 0
    local ownGuid = safeUnitGUID("player")

    for guid, entry in pairs(db) do
        if (type(entry) ~= "table" or (entry.t or 0) < cutoff) then
            db[guid] = nil
            removed = removed + 1
        else
            survivingCount = survivingCount + 1
        end
    end

    if (survivingCount > cap) then
        local evictGuids = {}
        for guid in pairs(db) do
            if (not ownGuid or guid ~= ownGuid) then
                evictGuids[#evictGuids + 1] = guid
            end
        end
        ---@param a string
        ---@param b string
        ---@return boolean
        tsort(evictGuids, function(a, b)
            local ea, eb = db[a], db[b]
            local ta = (type(ea) == "table" and tonumber(ea.t)) or 0
            local tb = (type(eb) == "table" and tonumber(eb.t)) or 0
            if (ta ~= tb) then
                return ta < tb
            end
            return a < b
        end)
        local toEvict = survivingCount - cap
        for i = 1, toEvict do
            local g = evictGuids[i]
            if (not g) then
                break
            end
            if (db[g] ~= nil) then
                db[g] = nil
                removed = removed + 1
                survivingCount = survivingCount - 1
            end
        end
    end

    gearState.entryCount[realm] = survivingCount
    gearState.oldestHeap[realm] = nil
    return removed
end

---@param maxAgeDays number?
---@param maxCapacity integer?
---@return integer pruned, integer realmsPruned
function SyncDB.PruneAllRealms(maxAgeDays, maxCapacity)
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
        return 0, 0
    end
    local root = TacoTipConfig.syncDB --[[@as table]]
    countDiag("pruneRuns")
    ensureUnpacked(root)
    local removedTotal = 0
    local realmsDeleted = 0
    if (type(root.ranks) == "table") then
        local realmKeys = {}
        for key in pairs(root.ranks --[[@as table<string, table>]]) do
            realmKeys[#realmKeys + 1] = key
        end
        for i = 1, #realmKeys do
            local rk = realmKeys[i]
            if (type(root.ranks[rk]) ~= "table") then
                root.ranks[rk] = nil
                entryCount[rk] = nil
                oldestHeap[rk] = nil
                gearState.nameIndex[rk] = nil
                realmsDeleted = realmsDeleted + 1
            else
                removedTotal = removedTotal + pruneRealm(rk, maxAgeDays, maxCapacity)
                if ((entryCount[rk] or 0) == 0) then
                    root.ranks[rk] = nil
                    entryCount[rk] = nil
                    oldestHeap[rk] = nil
                    realmsDeleted = realmsDeleted + 1
                end
            end
        end
    end
    if (type(root.gear) == "table") then
        local gearCap = maxCapacity and mmax(1, mfloor(maxCapacity * GEAR_MAX_ENTRIES / MAX_CAPACITY)) or GEAR_MAX_ENTRIES
        local gearKeys = {}
        for key in pairs(root.gear --[[@as table<string, table>]]) do
            gearKeys[#gearKeys + 1] = key
        end
        for i = 1, #gearKeys do
            local rk = gearKeys[i]
            if (type(root.gear[rk]) ~= "table") then
                root.gear[rk] = nil
                gearState.entryCount[rk] = nil
                gearState.oldestHeap[rk] = nil
                realmsDeleted = realmsDeleted + 1
            else
                removedTotal = removedTotal + pruneGearRealm(rk, maxAgeDays, gearCap)
                if ((gearState.entryCount[rk] or 0) == 0) then
                    root.gear[rk] = nil
                    gearState.entryCount[rk] = nil
                    gearState.oldestHeap[rk] = nil
                    realmsDeleted = realmsDeleted + 1
                end
            end
        end
    end
    syncDiag.lastPruneRemoved = removedTotal
    syncDiag.lastPruneRealms = realmsDeleted
    return removedTotal, realmsDeleted
end

---@return { yielded: boolean, active: boolean, rows: integer, gearRows: integer, packedChunks: integer, gearPackedChunks: integer, realms: integer }
function SyncDB.GetStats()
    local rows, gearRows, chunks, gearChunks, realms = 0, 0, 0, 0, 0
    local countedRealms = {}
    if (type(TacoTipConfig) == "table" and type(TacoTipConfig.syncDB) == "table") then
        local root = TacoTipConfig.syncDB --[[@as table]]
        if (type(root.ranks) == "table") then
            for rk, realmTbl in pairs(root.ranks --[[@as table<string, table>]]) do
                if (type(realmTbl) == "table") then
                    if (not countedRealms[rk]) then
                        countedRealms[rk] = true
                        realms = realms + 1
                    end
                    for _ in pairs(realmTbl) do
                        rows = rows + 1
                    end
                end
            end
        end
        if (type(root.ranksPacked) == "table" and type(root.ranksPacked.realms) == "table") then
            for rk, chunkArr in pairs(root.ranksPacked.realms --[[@as table<string, string[]>]]) do
                if (type(chunkArr) == "table") then
                    if (not countedRealms[rk]) then
                        countedRealms[rk] = true
                        realms = realms + 1
                    end
                    chunks = chunks + #chunkArr
                    if (type(root.ranks) ~= "table") then
                        for c = 1, #chunkArr do
                            local ch = chunkArr[c]
                            if (type(ch) == "string" and ch ~= "") then
                                local pos = 1
                                local len = #ch
                                while (pos <= len) do
                                    local nl = sfind(ch, "\n", pos, true)
                                    local lineEnd = nl and (nl - 1) or len
                                    if (lineEnd >= pos) then
                                        rows = rows + 1
                                    end
                                    pos = nl and (nl + 1) or (len + 1)
                                end
                            end
                        end
                    end
                end
            end
        end
        if (type(root.gear) == "table") then
            for rk, realmTbl in pairs(root.gear --[[@as table<string, table>]]) do
                if (type(realmTbl) == "table") then
                    if (not countedRealms[rk]) then
                        countedRealms[rk] = true
                        realms = realms + 1
                    end
                    for _ in pairs(realmTbl) do
                        gearRows = gearRows + 1
                    end
                end
            end
        elseif (type(root.gearPacked) == "table" and type(root.gearPacked.realms) == "table") then
            for rk, chunkArr in pairs(root.gearPacked.realms --[[@as table<string, string[]>]]) do
                if (type(chunkArr) == "table") then
                    if (not countedRealms[rk]) then
                        countedRealms[rk] = true
                        realms = realms + 1
                    end
                    gearChunks = gearChunks + #chunkArr
                    for c = 1, #chunkArr do
                        local ch = chunkArr[c]
                        if (type(ch) == "string" and ch ~= "") then
                            local pos = 1
                            local len = #ch
                            while (pos <= len) do
                                local nl = sfind(ch, "\n", pos, true)
                                local lineEnd = nl and (nl - 1) or len
                                if (lineEnd >= pos) then
                                    gearRows = gearRows + 1
                                end
                                pos = nl and (nl + 1) or (len + 1)
                            end
                        end
                    end
                end
            end
        end
    end
    return {
        yielded = yieldedToExtras,
        active = syncActivated and not yieldedToExtras,
        rows = rows,
        gearRows = gearRows,
        packedChunks = chunks,
        gearPackedChunks = gearChunks,
        realms = realms,
    }
end

---@return boolean
function SyncDB.IsYieldedToExtras()
    return yieldedToExtras
end

-- ---------------------------------------------------------------------------
-- R;2 Wire Serialization (13 fields, byte-identical to TacoTip_Extras)
-- ---------------------------------------------------------------------------

---@param val any
---@param default number?
---@return number
local function wireNum(val, default)
    if (isSecretValue(val)) then
        return default or 0
    end
    return tonumber(val) or default or 0
end

---@param val any
---@return string
local function wireStr(val)
    if (isSecretValue(val) or type(val) ~= "string") then
        return ""
    end
    return val
end

---@param rec TacoTipSyncRecord|table?
---@return string?
function SyncDB.SerializeRecord(rec)
    if (type(rec) ~= "table") then
        return nil
    end
    local classID = mfloor(wireNum(rec.classID, 0))
    if (classID == 0 and type(rec.class) == "string") then
        classID = CLASS_ID_BY_TOKEN[rec.class] or 0
    end
    local specID = mfloor(wireNum(rec.specID, 0))
    local level = mmax(0, mfloor(wireNum(rec.level, 0)))
    local pvpRank = mmax(0, mfloor(wireNum(rec.pvpRank, 0)))
    local arena = mmax(0, mfloor(wireNum(rec.arena, 0)))
    return tconcat({
        "R",
        WIRE_VERSION,
        wireStr(rec.guid),
        wireStr(rec.name),
        tostring(classID),
        tostring(wireNum(rec.gs, 0)),
        tostring(wireNum(rec.ilvl, 0)),
        tostring(wireNum(rec.timestamp, 0)),
        (specID > 0) and tostring(specID) or "",
        wireStr(rec.guild),
        tostring(level),
        tostring(pvpRank),
        tostring(arena),
    }, ";")
end

---@param payload string
---@return string[]
local function splitWireFields(payload)
    local fields, start, length = {}, 1, #payload
    while (true) do
        local sep = sfind(payload, ";", start, true)
        if (not sep) then
            fields[#fields + 1] = ssub(payload, start, length)
            break
        end
        fields[#fields + 1] = ssub(payload, start, sep - 1)
        start = sep + 1
    end
    return fields
end

---@param payload string?
---@return TacoTipSyncRecord?
function SyncDB.DeserializeRecord(payload)
    if (isSecretValue(payload) or type(payload) ~= "string") then
        return nil
    end
    local parts = splitWireFields(payload)
    if (#parts ~= RECORD_FIELDS or parts[1] ~= "R" or parts[2] ~= WIRE_VERSION) then
        return nil
    end
    local classID = wireNum(parts[5], 0)
    return {
        guid = wireStr(parts[3]),
        name = wireStr(parts[4]),
        classID = classID,
        class = CLASS_TOKEN_BY_ID[classID] or "UNKNOWN",
        specID = wireNum(parts[9], 0),
        gs = wireNum(parts[6], 0),
        ilvl = wireNum(parts[7], 0),
        timestamp = wireNum(parts[8], 0),
        guild = wireStr(parts[10]),
        level = wireNum(parts[11], 0),
        pvpRank = wireNum(parts[12], 0),
        arena = wireNum(parts[13], 0),
    }
end

-- ---------------------------------------------------------------------------
-- TACO_GS_SYNC Transport & 40x Anti-Flood
-- ---------------------------------------------------------------------------

local ENUM_CHAT_RESTRICTION = nil ---@type integer?

---@return boolean
local function isChatRestricted()
    if (ENUM_CHAT_RESTRICTION == nil) then
        local enums = rawget(_G, "Enum") --[[@as table?]]
        if (type(enums) == "table") then
            local rt = enums.AddOnRestrictionType --[[@as table?]]
            if (type(rt) == "table" and type(rt.Chat) == "number") then
                ENUM_CHAT_RESTRICTION = rt.Chat --[[@as integer]]
            end
        end
    end
    if (ENUM_CHAT_RESTRICTION == nil) then
        return false
    end
    local ra = rawget(_G, "C_RestrictedActions") --[[@as table?]]
    if (type(ra) ~= "table") then
        return false
    end
    if (type(ra.IsAddOnRestrictionActive) ~= "function") then
        return false
    end
    local ok, active = pcall(ra.IsAddOnRestrictionActive, ENUM_CHAT_RESTRICTION)
    if (not ok or isSecretValue(active)) then
        return true
    end
    return active == true
end

---@return boolean
local function isInCombatLockdown()
    local fn = rawget(_G, "InCombatLockdown") --[[@as function?]]
    if (type(fn) == "function") then
        local ok, combat = pcall(fn)
        if (ok and not isSecretValue(combat) and combat == true) then
            return true
        end
    end
    return false
end

---@param fnName string
---@return boolean
local function flagIsOn(fnName)
    local fn = rawget(_G, fnName) --[[@as function?]]
    if (type(fn) ~= "function") then
        return false
    end
    local ok, v = pcall(fn)
    return ok and not isSecretValue(v) and (v == true or v == 1)
end

---@return string?
local function channelSendTarget()
    if (not channel.id or channel.id <= 0 or channel.state == "dead") then
        return nil
    end
    return tostring(channel.id)
end

---@param cName string
local function suppressChannelFromChat(cName)
    if (isChatRestricted()) then
        return
    end
    local g = _G
    local removeChan = rawget(g, "ChatFrame_RemoveChannel") --[[@as function?]]
    local removeGroup = rawget(g, "ChatFrame_RemoveChannelGroup") --[[@as function?]]
    local removeWin = rawget(g, "RemoveChatWindowChannel") --[[@as function?]]
    local lowerC = slower(cName)
    for i = 1, 10 do
        local cf = rawget(g, "ChatFrame" .. tostring(i)) --[[@as table?]]
        if (cf) then
            if (type(removeChan) == "function") then pcall(removeChan, cf, cName) end
            if (type(cf.RemoveChannel) == "function") then pcall(cf.RemoveChannel, cf, cName) end
            if (type(removeGroup) == "function") then pcall(removeGroup, cf, cName) end
            if (type(cf.channelList) == "table") then
                for idx, val in pairs(cf.channelList --[[@as table<integer, string>]]) do
                    if (not isSecretValue(val) and type(val) == "string" and slower(val) == lowerC) then
                        cf.channelList[idx] = nil
                        if (type(cf.zoneChannelList) == "table") then
                            cf.zoneChannelList[idx] = nil
                        end
                    end
                end
            end
        end
        if (type(removeWin) == "function") then pcall(removeWin, i, cName) end
    end
end

---@return boolean
local function removeSyncChannelIfMade()
    if (isChatRestricted()) then
        return false
    end
    local g = _G
    local leaveByName = rawget(g, "LeaveChannelByName") --[[@as function?]]
    local leaveById = rawget(g, "LeaveChannelByLocalID") --[[@as function?]]
    local getChan = rawget(g, "GetChannelName") --[[@as function?]]
    local cChat = rawget(g, "C_ChatInfo") --[[@as table?]]
    local canLeave = (type(leaveByName) == "function")
        or (type(leaveById) == "function")
        or (type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function")
    if (not canLeave or type(getChan) ~= "function") then
        return false
    end
    local removed = false
    local okName, idByName, nameByName = pcall(getChan, CHANNEL_NAME)
    if (okName and not isSecretValue(idByName) and type(idByName) == "number" and idByName > 0 and idByName <= 4) then
        if (type(leaveByName) == "function") then
            pcall(leaveByName, CHANNEL_NAME)
            if (not isSecretValue(nameByName) and type(nameByName) == "string" and nameByName ~= "") then
                pcall(leaveByName, nameByName)
            end
        end
        if (type(leaveById) == "function") then pcall(leaveById, idByName) end
        if (type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function") then
            pcall(cChat.LeaveChannelByName, CHANNEL_NAME)
        end
        removed = true
    end
    for slot = 1, 4 do
        local okSlot, slotId, slotName = pcall(getChan, slot)
        if (okSlot) then
            local isTtg = (type(slotName) == "string" and not isSecretValue(slotName)
                and sfind(slower(slotName), CHANNEL_NAME, 1, true) ~= nil)
                or (type(slotId) == "string" and not isSecretValue(slotId)
                and sfind(slower(slotId), CHANNEL_NAME, 1, true) ~= nil)
            if (isTtg) then
                if (type(leaveByName) == "function") then
                    pcall(leaveByName, CHANNEL_NAME)
                    if (not isSecretValue(slotName) and type(slotName) == "string" and slotName ~= "") then
                        pcall(leaveByName, slotName)
                    end
                end
                if (type(leaveById) == "function") then pcall(leaveById, slot) end
                if (type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function") then
                    pcall(cChat.LeaveChannelByName, CHANNEL_NAME)
                end
                removed = true
            end
        end
    end
    if (removed) then
        channel.id = nil
        channel.state = "dead"
        suppressChannelFromChat(CHANNEL_NAME)
    end
    return removed
end

---@return boolean
local function joinSyncChannel()
    if (isChatRestricted()) then
        channel.restricted = true
        return false
    end
    channel.restricted = false
    if (removeSyncChannelIfMade() or channelRemovedByUser) then
        return true
    end
    if (channel.state == "dead") then
        local now = getClock()
        if (now <= 0 or (channel.nextProbeAt or 0) <= 0 or now < channel.nextProbeAt) then
            return true
        end
        channel.state = "idle"
    end
    local g = _G
    local joinFunc = rawget(g, "JoinChannelByName") --[[@as function?]]
    if (type(joinFunc) == "function") then
        pcall(joinFunc, CHANNEL_NAME, CHANNEL_PASSWORD, nil)
    end
    local getChan = rawget(g, "GetChannelName") --[[@as function?]]
    local resolved = nil ---@type integer?
    if (type(getChan) == "function") then
        local ok, id = pcall(getChan, CHANNEL_NAME)
        if (ok and not isSecretValue(id) and type(id) == "number" and id > 0) then
            resolved = mfloor(id)
        end
    end
    if (resolved and resolved <= 4) then
        local leaveByName = rawget(g, "LeaveChannelByName") --[[@as function?]]
        local leaveById = rawget(g, "LeaveChannelByLocalID") --[[@as function?]]
        local cChat = rawget(g, "C_ChatInfo") --[[@as table?]]
        if (type(leaveByName) == "function") then pcall(leaveByName, CHANNEL_NAME) end
        if (type(leaveById) == "function") then pcall(leaveById, resolved) end
        if (type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function") then
            pcall(cChat.LeaveChannelByName, CHANNEL_NAME)
        end
        suppressChannelFromChat(CHANNEL_NAME)
        channel.id = nil
        channel.state = "dead"
        channelRemovedByUser = true
        return true
    end
    channel.id = resolved
    if (resolved) then
        suppressChannelFromChat(CHANNEL_NAME)
    end
    return true
end

---@param msg string
---@param chatType string
---@param target string?
---@return integer?
local function rawSend(msg, chatType, target)
    local cChat = rawget(_G, "C_ChatInfo") --[[@as table?]]
    if (type(cChat) == "table" and type(cChat.SendAddonMessage) == "function") then
        local ok, res = pcall(cChat.SendAddonMessage, PREFIX, msg, chatType, target)
        if (not ok or isSecretValue(res) or res == false) then
            countDiag("sendFailed")
            recordSyncError("send", isSecretValue(res) and "<secret>" or res)
            return -1
        end
        return tonumber(res)
    end
    local legacy = rawget(_G, "SendAddonMessage") --[[@as function?]]
    if (type(legacy) == "function") then
        local ok, res = pcall(legacy, PREFIX, msg, chatType, target)
        if (not ok or isSecretValue(res) or res == false) then
            countDiag("sendFailed")
            recordSyncError("send", isSecretValue(res) and "<secret>" or res)
            return -1
        end
        return tonumber(res)
    end
    countDiag("sendFailed")
    return -1
end

local processQueue ---@type fun()

---@param delay number
local function scheduleQueueWakeup(delay)
    if (queueWakeupScheduled) then
        return
    end
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if (type(cTimer) == "table" and type(cTimer.After) == "function") then
        queueWakeupScheduled = true
        local ok = pcall(cTimer.After, delay > 0 and delay or 0.25, function()
            queueWakeupScheduled = false
            processQueue()
        end)
        if (not ok) then
            queueWakeupScheduled = false
        end
    end
end

---@return string?
local function groupChatType()
    local catInst = rawget(_G, "LE_PARTY_CATEGORY_INSTANCE")
    local inGroupFn = rawget(_G, "IsInGroup") --[[@as function?]]
    if (catInst ~= nil and type(inGroupFn) == "function") then
        local okI, inInstGroup = pcall(inGroupFn, catInst)
        if (okI and not isSecretValue(inInstGroup) and inInstGroup == true) then
            return "INSTANCE_CHAT"
        end
    end
    if (flagIsOn("IsInRaid")) then
        return "RAID"
    end
    if (flagIsOn("IsInGroup")) then
        return "PARTY"
    end
    return nil
end

local function flushSelfBroadcast()
    if (not channel.pendingSelfBroadcast or channel.selfBroadcastDone) then
        return
    end
    local target = channelSendTarget()
    if (not target) then
        return
    end
    local myGUID = safeUnitGUID("player")
    local rec = myGUID and SyncDB.GetRecord(myGUID) or nil
    if (type(rec) ~= "table") then
        return
    end
    local payload = SyncDB.SerializeRecord(rec)
    if (not payload or #payload > MAX_PAYLOAD_BYTES) then
        return
    end
    channel.selfBroadcastDone = true
    channel.pendingSelfBroadcast = false
    if (#sendQueue < 40) then
        sendQueue[#sendQueue + 1] = { msg = payload, chatType = "CHANNEL", target = target, retries = 0 }
        processQueue()
    end
end

---@param now number
local function armChannelProbe(now)
    if (not channel.id or channel.id <= 0 or channelRemovedByUser
            or channel.state == "active" or channel.state == "probing") then
        return
    end
    if (channel.state == "dead") then
        if (now <= 0 or (channel.nextProbeAt or 0) <= 0 or now < channel.nextProbeAt) then
            return
        end
    end
    if (#sendQueue >= 40) then
        return
    end
    channel.state = "probing"
    probeCounter = probeCounter + 1
    sendQueue[#sendQueue + 1] = {
        msg = "P;" .. tostring(probeCounter),
        chatType = "CHANNEL",
        target = tostring(channel.id),
        isProbe = true,
        retries = 0,
    }
    scheduleQueueWakeup(0.05)
end

---@param res integer?
---@param now number
local function noteProbeOutcome(res, now)
    if (res == nil or res == 0) then
        channel.state = "active"
        channel.failures = 0
        flushSelfBroadcast()
    elseif (res == CFG.RESULT_INVALID_CHANNEL) then
        channel.state = "dead"
        channel.failures = 0
        channel.nextProbeAt = (now > 0) and (now + CFG.PROBE_RECHECK_SECONDS) or 0
    elseif (res == CFG.RESULT_CHANNEL_THROTTLE or res == CFG.RESULT_THROTTLE) then
        channel.failures = (channel.failures or 0) + 1
        if (channel.failures >= CFG.PROBE_MAX_THROTTLE_STRIKES) then
            channel.state = "dead"
            channel.failures = 0
            channel.nextProbeAt = (now > 0) and (now + CFG.PROBE_RECHECK_SECONDS) or 0
        else
            channel.state = "idle"
            channel.nextProbeAt = (now > 0) and (now + CFG.PROBE_RECHECK_SECONDS) or 0
        end
    else
        channel.state = "idle"
        channel.nextProbeAt = (now > 0) and (now + CFG.PROBE_RECHECK_SECONDS) or 0
    end
end

processQueue = function()
    if (yieldedToExtras or inProcessQueue or #sendQueue == 0) then
        return
    end
    inProcessQueue = true
    local now = getClock()
    if (lastTokenTime == 0) then
        lastTokenTime = now
    elseif (now > lastTokenTime) then
        local elapsed = now - lastTokenTime
        local gained = mfloor(elapsed / CFG.THROTTLE_INTERVAL)
        if (gained > 0) then
            tokens = math.min(CFG.MAX_BURST, tokens + gained)
            lastTokenTime = lastTokenTime + gained * CFG.THROTTLE_INTERVAL
        end
    end
    local lockdownCode = CFG.RESULT_LOCKDOWN
    local enums = rawget(_G, "Enum") --[[@as table?]]
    local samResult = (type(enums) == "table" and enums.SendAddonMessageResult or nil) --[[@as table?]]
    if (type(samResult) == "table" and type(samResult.AddOnMessageLockdown) == "number") then
        lockdownCode = samResult.AddOnMessageLockdown --[[@as integer]]
    end

    local earliestRetry = nil ---@type number?
    local blockedTypes = {} ---@type table<string, boolean>
    local chatLockdown = isChatRestricted()
    while (tokens > 0 and #sendQueue > 0) do
        local chosenIdx = nil ---@type integer?
        for i = 1, #sendQueue do
            local cand = sendQueue[i]
            local ct = (type(cand) == "table" and cand.chatType) or "GUILD"
            if (not blockedTypes[ct]) then
                local tRetry = transportRetryAfter[ct] or 0
                local iRetry = (type(cand) == "table" and cand.retryAfter) or 0
                local waitUntil = (tRetry > iRetry) and tRetry or iRetry
                if (waitUntil > 0 and now > 0 and now < waitUntil) then
                    blockedTypes[ct] = true
                    if (not earliestRetry or waitUntil < earliestRetry) then
                        earliestRetry = waitUntil
                    end
                else
                    chosenIdx = i
                    break
                end
            end
        end
        if (not chosenIdx) then
            break
        end
        local item = sendQueue[chosenIdx]
        tremove(sendQueue, chosenIdx)
        if (chatLockdown) then
            channel.restricted = true
            if (item.isProbe and channel.state == "probing") then
                channel.state = "idle"
            end
            countDiag("queueDroppedChatRestricted")
        elseif (item.chatType == "CHANNEL" and channel.state == "dead") then
            if (item.isProbe and channel.state == "probing") then
                channel.state = "idle"
            end
            countDiag("queueDroppedDeadChannel")
        else
            local res = rawSend(item.msg, item.chatType, item.target)
            if (res == nil or res == 0) then
                tokens = tokens - 1
                transportRetryAfter[item.chatType] = nil
                countDiag("sendOk")
                if (item.isGear) then countDiag("gearChunkSent") end
                if (item.isProbe) then
                    noteProbeOutcome(res, now)
                end
            elseif (res == CFG.RESULT_THROTTLE or res == CFG.RESULT_CHANNEL_THROTTLE or res == lockdownCode) then
                if (res == lockdownCode) then
                    countDiag("sendLockdown")
                else
                    countDiag("sendThrottled")
                end
                if (item.isProbe) then
                    noteProbeOutcome(res, now)
                else
                    local retries = (item.retries or 0) + 1
                    if (retries <= 4) then
                        item.retries = retries
                        countDiag("queueRetry")
                        local backoff = 2 ^ retries
                        local retryAt = (now > 0) and (now + backoff) or 0
                        item.retryAfter = retryAt
                        transportRetryAfter[item.chatType] = retryAt
                        blockedTypes[item.chatType] = true
                        table.insert(sendQueue, chosenIdx, item)
                        if (retryAt > 0 and (not earliestRetry or retryAt < earliestRetry)) then
                            earliestRetry = retryAt
                        end
                    else
                        countDiag("queueDroppedRetries")
                    end
                end
            elseif (item.chatType == "CHANNEL" and res == CFG.RESULT_INVALID_CHANNEL) then
                countDiag("sendInvalidChannel")
                noteProbeOutcome(CFG.RESULT_INVALID_CHANNEL, now)
            else
                countDiag("sendFailed")
                if (item.isProbe) then
                    noteProbeOutcome(res, now)
                end
            end
        end
    end
    inProcessQueue = false
    if (#sendQueue > 0) then
        local delay = CFG.THROTTLE_INTERVAL
        if (earliestRetry and now > 0 and earliestRetry > now) then
            delay = math.max(0.25, earliestRetry - now)
        end
        scheduleQueueWakeup(delay)
    end
end

---@param item table?
---@return integer
local function queueItemPriority(item)
    if (type(item) ~= "table") then
        return 1
    end
    if (item.isProbe) then
        return 4
    end
    local ct = item.chatType or "GUILD"
    local kind = type(item.msg) == "string" and ssub(item.msg, 1, 1) or ""
    if (ct == "GUILD" or ct == "PARTY" or ct == "RAID" or ct == "INSTANCE_CHAT") then
        return 3
    end
    if (kind == "Q") then
        return 3
    end
    return 1
end

---@param msg string
---@param chatType string
---@param target string?
local function enqueueMessage(msg, chatType, target)
    if (yieldedToExtras or type(msg) ~= "string") then
        return
    end
    if (#msg > MAX_PAYLOAD_BYTES) then
        countDiag("enqueueOversize")
        return
    end
    if (#sendQueue >= 40) then
        local evictIdx = 1
        local minPrio = queueItemPriority(sendQueue[1])
        for i = 2, #sendQueue do
            local p = queueItemPriority(sendQueue[i])
            if (p < minPrio) then
                minPrio = p
                evictIdx = i
                if (minPrio <= 1) then
                    break
                end
            end
        end
        local evicted = tremove(sendQueue, evictIdx)
        if (type(evicted) == "table" and evicted.isProbe and channel.state == "probing") then
            channel.state = "idle"
        end
        countDiag("queueEvicted")
    end
    sendQueue[#sendQueue + 1] = { msg = msg, chatType = chatType, target = target, retries = 0 }
    processQueue()
end

---@param guid string
---@param gs number
---@param now number
local function noteHeard(guid, gs, now)
    if (guid == "" or now <= 0) then
        return
    end
    if (not heardMap[guid]) then
        if (heardCount >= CFG.HEAR_MAP_MAX) then
            local pruned = {}
            local kept = 0
            for k, v in pairs(heardMap) do
                if ((now - v.at) < CFG.HEAR_SUPPRESS_SECONDS) then
                    pruned[k] = v
                    kept = kept + 1
                end
            end
            if (kept >= CFG.HEAR_MAP_MAX) then
                heardMap = {}
                heardCount = 0
            else
                heardMap = pruned
                heardCount = kept
            end
        end
        heardCount = heardCount + 1
    end
    heardMap[guid] = { gs = gs, at = now }
end

---@param guid string
---@param gs number
---@param now number
---@return boolean
local function wasHeardOrBroadcastRecently(guid, gs, now)
    if (now <= 0) then
        return false
    end
    local h = heardMap[guid]
    if (h and h.gs == gs and (now - h.at) < CFG.HEAR_SUPPRESS_SECONDS) then
        return true
    end
    local b = broadcastMap[guid]
    if (b and b.gs == gs and (now - b.at) < CFG.BROADCAST_DEDUP_SECONDS) then
        return true
    end
    return false
end

---@param guid string
---@param gs number
---@param now number
local function noteBroadcast(guid, gs, now)
    if (guid == "" or now <= 0) then
        return
    end
    if (not broadcastMap[guid]) then
        if (broadcastCount >= CFG.BROADCAST_MAP_MAX) then
            local pruned = {}
            local kept = 0
            for k, v in pairs(broadcastMap) do
                if ((now - v.at) < CFG.BROADCAST_DEDUP_SECONDS) then
                    pruned[k] = v
                    kept = kept + 1
                end
            end
            if (kept >= CFG.BROADCAST_MAP_MAX) then
                broadcastMap = {}
                broadcastCount = 0
            else
                broadcastMap = pruned
                broadcastCount = kept
            end
        end
        broadcastCount = broadcastCount + 1
    end
    broadcastMap[guid] = { gs = gs, at = now }
end

---@param rec TacoTipSyncRecord
local function broadcastRecord(rec)
    if (yieldedToExtras or isInCombatLockdown()) then
        return
    end
    local payload = SyncDB.SerializeRecord(rec)
    if (not payload or #payload > MAX_PAYLOAD_BYTES) then
        return
    end
    local now = getClock()
    if (wasHeardOrBroadcastRecently(rec.guid, rec.gs, now)) then
        local h = heardMap[rec.guid]
        if (now > 0 and h and h.gs == rec.gs and (now - h.at) < CFG.HEAR_SUPPRESS_SECONDS) then
            countDiag("rankHeardSuppressed")
        else
            countDiag("rankBroadcastDeduped")
        end
        return
    end
    noteBroadcast(rec.guid, rec.gs, now)
    countDiag("rankBroadcasts")

    local groupChan = groupChatType()
    if (groupChan) then
        enqueueMessage(payload, groupChan, nil)
    end
    if (flagIsOn("IsInGuild")) then
        enqueueMessage(payload, "GUILD", nil)
    end
    local target = channelSendTarget()
    if (target and channel.state == "active") then
        if (rec.guid == safeUnitGUID("player")) then
            channel.selfBroadcastDone = true
            channel.pendingSelfBroadcast = false
        end
        enqueueMessage(payload, "CHANNEL", target)
    elseif (rec.guid == safeUnitGUID("player")) then
        channel.pendingSelfBroadcast = true
    end
end

local function flushDeferredBroadcasts()
    deferredScheduled = false
    if (yieldedToExtras or #deferredQueue == 0) then
        return
    end
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if (isInCombatLockdown() or #sendQueue >= 8) then
        if (type(cTimer) == "table" and type(cTimer.After) == "function") then
            deferredScheduled = true
            local ok = pcall(cTimer.After, 5.0, flushDeferredBroadcasts)
            if (not ok) then deferredScheduled = false end
        end
        return
    end
    local item = tremove(deferredQueue, 1)
    if (item and item.guid) then
        deferredMap[item.guid] = nil
    end
    if (item and item.rec) then
        broadcastRecord(item.rec)
    end
    if (#deferredQueue > 0 and type(cTimer) == "table" and type(cTimer.After) == "function") then
        deferredScheduled = true
        local ok = pcall(cTimer.After, CFG.DEFERRED_INTERVAL, flushDeferredBroadcasts)
        if (not ok) then deferredScheduled = false end
    end
end

---@param rec TacoTipSyncRecord
local function scheduleBroadcast(rec)
    if (yieldedToExtras) then
        return
    end
    local now = getClock()
    if (wasHeardOrBroadcastRecently(rec.guid, rec.gs, now)) then
        return
    end
    if (deferredMap[rec.guid]) then
        deferredMap[rec.guid].rec = rec
        return
    end
    if (#deferredQueue >= CFG.DEFERRED_CAP) then
        local dropped = tremove(deferredQueue, 1)
        if (dropped and dropped.guid) then
            deferredMap[dropped.guid] = nil
        end
        countDiag("rankDeferredDropped")
    end
    local entry = { guid = rec.guid, rec = rec }
    deferredQueue[#deferredQueue + 1] = entry
    deferredMap[rec.guid] = entry
    if (not isInCombatLockdown() and not deferredScheduled) then
        local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
        if (type(cTimer) == "table" and type(cTimer.After) == "function") then
            deferredScheduled = true
            local ok = pcall(cTimer.After, CFG.DEFERRED_INTERVAL, flushDeferredBroadcasts)
            if (not ok) then deferredScheduled = false end
        end
    end
end

---@return boolean
local function isRegionalUniqueNames()
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if (type(regFn) ~= "function") then
        return false
    end
    local okR, res = pcall(regFn)
    return okR and not isSecretValue(res) and res == true
end

---@return string
local function getSurnameSeparator()
    local consts = rawget(_G, "Constants") --[[@as table?]]
    if (type(consts) == "table") then
        local sepTbl = consts.CharacterNameSeparatorConsts --[[@as table?]]
        if (type(sepTbl) == "table" and type(sepTbl.CHARACTERNAME_SURNAME_SEPARATOR) == "string"
                and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR ~= "") then
            return sepTbl.CHARACTERNAME_SURNAME_SEPARATOR
        end
    end
    return " "
end

---@param r string?
---@return string?
local function normalizeRealmKey(r)
    if (type(r) ~= "string" or isSecretValue(r) or r == "") then
        return nil
    end
    local norm = slower(sgsub(r, "[%s%-']", ""))
    return norm ~= "" and norm or nil
end

---@return string?
local function localRealmName()
    local getNorm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
    if (type(getNorm) == "function") then
        local ok, r = pcall(getNorm)
        if (ok and not isSecretValue(r) and type(r) == "string" and r ~= "") then
            return r
        end
    end
    local getRealm = rawget(_G, "GetRealmName") --[[@as function?]]
    if (type(getRealm) == "function") then
        local ok, r = pcall(getRealm)
        if (ok and not isSecretValue(r) and type(r) == "string" and r ~= "") then
            return r
        end
    end
    return nil
end

---@param unit string
---@return string?
local function readFormattedUnitName(unit)
    local fn = rawget(_G, "UnitName") --[[@as function?]]
    if (type(fn) ~= "function") then
        return nil
    end
    local ok, n, second = pcall(fn, unit)
    if (not ok or isSecretValue(n) or type(n) ~= "string" or n == "") then
        return nil
    end
    if (isRegionalUniqueNames() and not isSecretValue(second) and type(second) == "string" and second ~= "") then
        local sep = getSurnameSeparator()
        if (not sfind(n, sep, 1, true) and not sfind(n, "-", 1, true)) then
            return n .. sep .. second
        end
    end
    return n
end

local SAME_REALM_UNITS = { "mouseover", "target", "focus" }

---@param record table?
---@param liveUnit string?
---@return boolean
local function recordIsSameRealm(record, liveUnit)
    if (type(record) ~= "table") then
        return false
    end
    if (isForeverClient()) then
        return true
    end
    local guid = (type(record.guid) == "string" and not isSecretValue(record.guid) and record.guid ~= "")
        and record.guid or nil --[[@as string?]]
    if (not guid) then
        return true
    end
    local myGUID = safeUnitGUID("player")
    if (myGUID and guid == myGUID) then
        return true
    end
    local myServer = type(myGUID) == "string" and smatch(myGUID, "^Player%-(%d+)%-") or nil
    local targetServer = smatch(guid, "^Player%-(%d+)%-")
    if (myServer and targetServer and myServer == targetServer) then
        return true
    end

    local unit = (type(liveUnit) == "string" and not isSecretValue(liveUnit) and liveUnit ~= "") and liveUnit or nil
    if (not unit) then
        local resolve = rawget(_G, "UnitTokenFromGUID") --[[@as function?]]
        if (type(resolve) == "function") then
            local ok, tok = pcall(resolve, guid)
            if (ok and not isSecretValue(tok) and type(tok) == "string" and tok ~= "") then
                unit = tok
            end
        end
    end
    if (not unit) then
        for i = 1, 3 do
            local cand = SAME_REALM_UNITS[i]
            local ug = safeUnitGUID(cand)
            if (ug and ug == guid) then
                unit = cand
                break
            end
        end
    end

    local lRealm = localRealmName()
    local regional = isRegionalUniqueNames()
    if (unit) then
        local sameServer = rawget(_G, "UnitIsSameServer") --[[@as function?]]
        if (type(sameServer) == "function") then
            local okSame, verdict = pcall(sameServer, unit)
            if (okSame and type(verdict) == "boolean" and not isSecretValue(verdict)) then
                return verdict == true
            end
        end
        local plObj = rawget(_G, "PlayerLocation") --[[@as table?]]
        local cPlayerInfo = rawget(_G, "C_PlayerInfo") --[[@as table?]]
        if (type(cPlayerInfo) == "table" and type(cPlayerInfo.UnitIsSameServer) == "function"
                and type(plObj) == "table" and type(plObj.CreateFromUnit) == "function") then
            local okLoc, loc = pcall(plObj.CreateFromUnit, plObj, unit)
            local locValid = false
            if (okLoc and loc and type(loc.IsValid) == "function") then
                local okV, vVal = pcall(loc.IsValid, loc)
                locValid = (okV and not isSecretValue(vVal) and vVal == true)
            end
            if (locValid) then
                local okSame, isSame = pcall(cPlayerInfo.UnitIsSameServer, loc)
                if (okSame and type(isSame) == "boolean" and not isSecretValue(isSame)) then
                    return isSame == true
                end
            end
        end
        if (not regional and lRealm) then
            local uName = rawget(_G, "UnitName") --[[@as function?]]
            if (type(uName) == "function") then
                local okN, _, second = pcall(uName, unit)
                if (okN and not isSecretValue(second) and type(second) == "string" and second ~= "") then
                    local normT = normalizeRealmKey(second)
                    local normL = normalizeRealmKey(lRealm)
                    if (normT and normL and normT ~= normL) then
                        return false
                    end
                end
            end
        end
    elseif (lRealm) then
        local getPlayerInfo = rawget(_G, "GetPlayerInfoByGUID") --[[@as function?]]
        if (type(getPlayerInfo) == "function") then
            local okInfo, _, _, _, _, _, _, gRealm = pcall(getPlayerInfo, guid)
            if (okInfo and not isSecretValue(gRealm) and type(gRealm) == "string" and gRealm ~= "") then
                local normG = normalizeRealmKey(gRealm)
                local normL = normalizeRealmKey(lRealm)
                if (normG and normL) then
                    return normG == normL
                end
            end
        end
    end
    return true
end

---@param guid string?
---@param gs number?
---@param ilvl number?
---@param unit string?
---@param items table?
function SyncDB.RecordScore(guid, gs, ilvl, unit, items)
    if (not syncActivated or yieldedToExtras or isSecretValue(guid) or type(guid) ~= "string" or guid == "") then
        return
    end
    if (isSecretValue(gs) or type(gs) ~= "number") then
        return
    end
    if (gs <= 0) then
        return
    end
    local cleanIlvl = (not isSecretValue(ilvl) and type(ilvl) == "number" and ilvl > 0) and ilvl or 0
    local myGUID = safeUnitGUID("player")
    local isSelf = (myGUID ~= nil and guid == myGUID)
    local liveUnit = (type(unit) == "string" and not isSecretValue(unit) and unit ~= "") and unit
        or (isSelf and "player" or nil)

    if (not liveUnit and CI and type(CI.PlayerGUIDToUnitToken) == "function") then
        local okU, uTok = pcall(CI.PlayerGUIDToUnitToken, CI, guid)
        if (okU and not isSecretValue(uTok) and type(uTok) == "string" and uTok ~= "") then
            liveUnit = uTok
        end
    end

    local name, classTok, faction, guild, level = nil, nil, nil, nil, 0
    if (liveUnit) then
        name = readFormattedUnitName(liveUnit)
        local uClass = rawget(_G, "UnitClass") --[[@as function?]]
        if (type(uClass) == "function") then
            local okC, _, tok = pcall(uClass, liveUnit)
            if (okC and not isSecretValue(tok) and type(tok) == "string" and tok ~= "") then
                classTok = tok
            end
        end
        local uFac = rawget(_G, "UnitFactionGroup") --[[@as function?]]
        if (type(uFac) == "function") then
            local okF, fVal = pcall(uFac, liveUnit)
            if (okF and not isSecretValue(fVal) and (fVal == "Alliance" or fVal == "Horde")) then
                faction = fVal
            end
        end
        local gInfo = rawget(_G, "GetGuildInfo") --[[@as function?]]
        if (type(gInfo) == "function") then
            local okG, gName = pcall(gInfo, liveUnit)
            if (okG and not isSecretValue(gName) and type(gName) == "string" and gName ~= "") then
                guild = gName
            end
        end
        local uLvl = rawget(_G, "UnitLevel") --[[@as function?]]
        if (type(uLvl) == "function") then
            local okL, lVal = pcall(uLvl, liveUnit)
            if (okL and not isSecretValue(lVal) and type(lVal) == "number" and lVal > 0) then
                level = mfloor(lVal)
            end
        end
    end

    local cachedData = nil ---@type table?
    if (CI and type(CI.GetUnitData) == "function") then
        local okD, cached = pcall(CI.GetUnitData, CI, guid)
        if (okD and type(cached) == "table") then
            cachedData = cached
            if (not name and not isSecretValue(cached.name) and type(cached.name) == "string" and cached.name ~= "") then
                name = cached.name
            end
            if (not classTok and not isSecretValue(cached.class) and type(cached.class) == "string" and cached.class ~= "") then
                classTok = cached.class
            end
            if (not faction and not isSecretValue(cached.faction) and (cached.faction == "Alliance" or cached.faction == "Horde")) then
                faction = cached.faction
            end
            if (not guild and not isSecretValue(cached.guild) and type(cached.guild) == "string" and cached.guild ~= "") then
                guild = cached.guild
            end
            if (level == 0 and not isSecretValue(cached.level) and type(cached.level) == "number") then
                local cLvl = cached.level --[[@as number]]
                if (cLvl > 0) then
                    level = mfloor(cLvl)
                end
            end
        end
    end

    if (not name or not classTok) then
        local getByGUID = rawget(_G, "GetPlayerInfoByGUID") --[[@as function?]]
        if (type(getByGUID) == "function") then
            local okP, _, gClass, _, _, _, gName = pcall(getByGUID, guid)
            if (okP) then
                if (not name and not isSecretValue(gName) and type(gName) == "string" and gName ~= "") then
                    name = gName
                end
                if (not classTok and not isSecretValue(gClass) and type(gClass) == "string" and gClass ~= "") then
                    classTok = gClass
                end
            end
        end
    end

    if (not name) then
        return
    end
    local nowSrv = getServerNow()
    local rec = {
        guid = guid,
        name = name,
        gs = gs,
        ilvl = cleanIlvl,
        timestamp = nowSrv,
        class = classTok or "UNKNOWN",
        classID = classTok and CLASS_ID_BY_TOKEN[classTok] or 0,
        specID = 0,
        faction = faction,
        guild = guild or "",
        level = level,
        pvpRank = 0,
        arena = 0,
    }
    local sameRealm = recordIsSameRealm(rec, liveUnit)
    if (sameRealm) then
        local gearSnap = nil ---@type { ids: string, ench: string?, gems: string?, ils: string?, replace: boolean? }?
        if (type(items) == "table" and type(items.ids) == "string") then
            gearSnap = items
        else
            local gearSrc = type(items) == "table" and items or nil
            if (not gearSrc and not isSelf and cachedData and not cachedData.incomplete and type(cachedData.items) == "table") then
                gearSrc = cachedData.items
            end
            gearSnap = (gearSrc or isSelf) and SyncDB.BuildGearFromItems(gearSrc, isSelf) or nil
        end
        if (gearSnap) then
            (gearSnap --[[@as table]]).replace = true
            local storedG = SyncDB.StoreGear(guid, rec.timestamp, gearSnap.ids, nil, gearSnap)
            if (storedG) then
                countDiag(isSelf and "gearCapturedSelf" or "gearCapturedLocal")
            end
        end
    end
    local existing = SyncDB.GetRecord(guid)
    if (existing and existing.gs == mfloor(gs + 0.5) and existing.ilvl == mfloor(cleanIlvl * 10 + 0.5) / 10
            and (nowSrv - (existing.timestamp or 0)) < 60
            and not (guild and guild ~= "" and (existing.guild or "") == "")
            and not (level > 0 and (existing.level or 0) == 0)) then
        return
    end
    local stored = sameRealm and SyncDB.StoreRecord(rec) or false
    if (stored) then
        local savedRec = SyncDB.GetRecord(guid)
        if (savedRec) then
            scheduleBroadcast(savedRec)
        end
    end
end

local function captureSelfScore()
    channel.selfCaptureScheduled = false
    if (yieldedToExtras) then
        return
    end
    local gsEngine = rawget(_G, "TT_GS") --[[@as table?]]
    local myGUID = safeUnitGUID("player")
    if (type(gsEngine) ~= "table" or not myGUID) then
        return
    end
    if (type(gsEngine.GetScore) ~= "function") then
        return
    end
    local ok, sVal, iVal = pcall(gsEngine.GetScore, gsEngine, "player")
    if (ok and not isSecretValue(sVal) and type(sVal) == "number" and sVal > 0) then
        local gsFloor = mfloor(sVal + 0.5)
        local iNum = (not isSecretValue(iVal) and type(iVal) == "number" and iVal > 0) and (mfloor(iVal * 10 + 0.5) / 10) or 0
        local selfGear = SyncDB.BuildGearFromItems(nil, true)
        local gearSig = selfGear and (selfGear.ids .. "|" .. (selfGear.ench or "") .. "|" .. (selfGear.gems or "") .. "|" .. (selfGear.ils or "")) or ""
        local sig = tostring(gsFloor) .. ":" .. tostring(iNum) .. ":" .. gearSig
        if (sig ~= lastSelfSig) then
            lastSelfSig = sig
            SyncDB.RecordScore(myGUID, gsFloor, iNum, "player", selfGear)
        end
    elseif (not channel.selfCaptureRetried) then
        channel.selfCaptureRetried = true
        local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
        if (type(cTimer) == "table" and type(cTimer.After) == "function") then
            pcall(cTimer.After, 5.0, captureSelfScore)
        end
    end
end

local function scheduleDashboardRefresh()
    if (dashRefreshScheduled) then
        return
    end
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if (type(cTimer) == "table" and type(cTimer.After) == "function") then
        dashRefreshScheduled = true
        local ok = pcall(cTimer.After, 1.0, function()
            dashRefreshScheduled = false
            if (type(TT.RefreshGuildDashboard) == "function") then
                pcall(TT.RefreshGuildDashboard)
            end
            if (type(TT.RefreshRaidAuditDashboard) == "function") then
                pcall(TT.RefreshRaidAuditDashboard)
            end
        end)
        if (not ok) then
            dashRefreshScheduled = false
        end
    end
end

---@return boolean
local function inboundWindowAllows()
    local now = getClock()
    if (now <= 0) then
        return true
    end
    if ((now - inboundWindowStart) >= CFG.INBOUND_WINDOW_SECONDS) then
        inboundWindowStart = now
        inboundWindowCount = 0
    end
    if (inboundWindowCount >= CFG.INBOUND_WINDOW_MAX) then
        return false
    end
    inboundWindowCount = inboundWindowCount + 1
    return true
end

---@param sender string?
---@param senderGUID string?
---@return boolean
local function isOwnSender(sender, senderGUID)
    local myGUID = safeUnitGUID("player")
    if (myGUID and type(senderGUID) == "string" and not isSecretValue(senderGUID) and senderGUID ~= "") then
        return senderGUID == myGUID
    end
    if (type(sender) ~= "string" or isSecretValue(sender) or sender == "") then
        return false
    end
    local uName = rawget(_G, "UnitName") --[[@as function?]]
    if (type(uName) ~= "function") then
        return false
    end
    local okName, myName, mySecond = pcall(uName, "player")
    if (not okName or isSecretValue(myName) or type(myName) ~= "string" or myName == "") then
        return false
    end
    if (isRegionalUniqueNames()) then
        local sep = getSurnameSeparator()
        local mySurname = (type(mySecond) == "string" and not isSecretValue(mySecond) and mySecond ~= "")
            and mySecond or nil
        if (mySurname and not sfind(myName, sep, 1, true) and not sfind(myName, "-", 1, true)) then
            local fullSpace = myName .. sep .. mySurname
            local fullDash = myName .. "-" .. mySurname
            if (sender == fullSpace or sender == fullDash) then
                return true
            end
            local leftSpace = smatch(sender, "^([^%-]+)%-.+$")
            if (leftSpace == fullSpace) then
                return true
            end
            local leftDash = smatch(sender, "^([^%-]+%-[^%-]+)%-.+$")
            if (leftDash == fullDash) then
                return true
            end
            return false
        end
        local left = smatch(sender, "^([^%-]+)%-.+$")
        if (sender == myName or left == myName) then
            return true
        end
        if (sfind(myName, sep, 1, true)) then
            local myDash = sgsub(myName, sep, "-")
            local leftDash = smatch(sender, "^([^%-]+%-[^%-]+)%-.+$")
            if (sender == myDash or leftDash == myDash) then
                return true
            end
        end
        return false
    end
    local shortSender = smatch(sender, "^([^%-]+)") or sender
    if (shortSender ~= myName) then
        return false
    end
    local senderRealm = smatch(sender, "^[^%-]+%-(.+)$")
    if (not senderRealm or senderRealm == "") then
        return true
    end
    if (type(mySecond) == "string" and not isSecretValue(mySecond) and mySecond ~= "") then
        local normS = normalizeRealmKey(senderRealm)
        local normM = normalizeRealmKey(mySecond)
        if (normS and normM) then return normS == normM end
        return senderRealm == mySecond
    end
    local lRealm = localRealmName()
    if (lRealm) then
        local normS = normalizeRealmKey(senderRealm)
        local normL = normalizeRealmKey(lRealm)
        if (normS and normL) then return normS == normL end
        return senderRealm == lRealm
    end
    return true
end

---@param limit integer
---@return TacoTipSyncRecord[]
local function getTopRecords(limit)
    local db, realmKey = getDB()
    if (not db or limit <= 0) then
        return {}
    end
    local now = getServerNow()
    local cutoff = (now > MAX_AGE_SECONDS) and (now - MAX_AGE_SECONDS) or 0
    local tc = channel.topCache
    if (limit == 3 and tc and tc.realm == realmKey and tc.cutoff == cutoff) then
        return tc.rows
    end
    local top = {} ---@type TacoTipSyncRecord[]
    for _, entry in pairs(db) do
        if (type(entry) == "table" and type(entry.gs) == "number" and (entry.timestamp or 0) >= cutoff) then
            local pos = #top + 1
            while (pos > 1 and (entry.gs > top[pos - 1].gs
                    or (entry.gs == top[pos - 1].gs and (entry.timestamp or 0) > (top[pos - 1].timestamp or 0)))) do
                pos = pos - 1
            end
            if (pos <= limit) then
                table.insert(top, pos, entry)
                if (#top > limit) then
                    top[limit + 1] = nil
                end
            end
        end
    end
    if (limit == 3) then
        channel.topCache = { realm = realmKey, cutoff = cutoff, rows = top }
    end
    return top
end

---@param requestId string
---@param chatType string
---@param sender string?
local function handleInboundQuery(requestId, chatType, sender)
    if (yieldedToExtras) then
        return
    end
    if (isInCombatLockdown()) then
        countDiag("querySkippedCombat")
        return
    end
    if (not inboundWindowAllows()) then
        countDiag("inboundRateLimited")
        return
    end
    local now = getClock()
    local isChannel = (chatType == "CHANNEL")
    local interval = isChannel and CFG.RESPOND_INTERVAL_CHANNEL or CFG.RESPOND_INTERVAL_GROUP
    local lastAt = isChannel and lastRespondChannelAt or lastRespondGroupAt
    if (now > 0 and lastAt > 0 and (now - lastAt) < interval) then
        countDiag("querySkippedCooldown")
        return
    end
    local key = (type(sender) == "string" and sender ~= "" and sender or chatType) .. "|" .. requestId
    if (recentQueryKeys[key] and now > 0 and (now - recentQueryKeys[key]) < interval) then
        countDiag("querySkippedCooldown")
        return
    end

    local answerType, answerTarget = nil, nil
    if (chatType == "CHANNEL") then
        answerTarget = channelSendTarget()
        if (answerTarget) then answerType = "CHANNEL" end
    elseif (chatType == "GUILD" and flagIsOn("IsInGuild")) then
        answerType = "GUILD"
    elseif ((chatType == "PARTY" or chatType == "RAID" or chatType == "INSTANCE_CHAT") and flagIsOn("IsInGroup")) then
        answerType = chatType
    end
    if (not answerType) then
        return
    end

    local jitter = isChannel and (2.0 + math.random() * 6.0) or (1.0 + math.random() * 3.0)
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    local function sendReply()
        if (yieldedToExtras or isInCombatLockdown()) then return end
        local replyAt = getClock()
        local latestAt = isChannel and lastRespondChannelAt or lastRespondGroupAt
        if (replyAt > 0 and latestAt > 0 and (replyAt - latestAt) < interval) then
            return
        end
        local replied = false
        local myGUID = safeUnitGUID("player")
        local mine = myGUID and SyncDB.GetRecord(myGUID) or nil
        if (mine) then
            local p = SyncDB.SerializeRecord(mine)
            if (p) then
                local sMsg = "S;" .. requestId .. ";" .. p
                if (#sMsg <= MAX_PAYLOAD_BYTES) then
                    enqueueMessage(sMsg, answerType, answerTarget)
                    replied = true
                end
            end
        end
        if (not isChannel) then
            local top = getTopRecords(3)
            local ser = {}
            for i = 1, #top do
                if (top[i].guid ~= myGUID) then
                    local s = SyncDB.SerializeRecord(top[i])
                    if (s) then ser[#ser + 1] = s end
                    if (#ser >= 2) then break end
                end
            end
            if (#ser >= 2) then
                local head = "T;" .. requestId .. ";"
                local msg2 = head .. ser[1] .. ";" .. ser[2]
                if (#msg2 <= MAX_PAYLOAD_BYTES) then
                    enqueueMessage(msg2, answerType, answerTarget)
                    replied = true
                else
                    if (#(head .. ser[1]) <= MAX_PAYLOAD_BYTES) then
                        enqueueMessage(head .. ser[1], answerType, answerTarget)
                        replied = true
                    end
                    if (#(head .. ser[2]) <= MAX_PAYLOAD_BYTES) then
                        enqueueMessage(head .. ser[2], answerType, answerTarget)
                        replied = true
                    end
                end
            elseif (#ser == 1) then
                local msg1 = "T;" .. requestId .. ";" .. ser[1]
                if (#msg1 <= MAX_PAYLOAD_BYTES) then
                    enqueueMessage(msg1, answerType, answerTarget)
                    replied = true
                end
            end
        end
        if (replied) then
            countDiag("queryAnswered")
            if (isChannel) then
                lastRespondChannelAt = replyAt
            else
                lastRespondGroupAt = replyAt
            end
            if (not recentQueryKeys[key]) then
                recentQueryOrder[#recentQueryOrder + 1] = key
                if (#recentQueryOrder > 32) then
                    local ev = tremove(recentQueryOrder, 1)
                    local stillListed = false
                    for i = 1, #recentQueryOrder do
                        if (recentQueryOrder[i] == ev) then
                            stillListed = true
                            break
                        end
                    end
                    if (ev and not stillListed) then
                        recentQueryKeys[ev] = nil
                    end
                end
            end
            recentQueryKeys[key] = replyAt
        end
    end
    if (type(cTimer) == "table" and type(cTimer.After) == "function") then
        pcall(cTimer.After, jitter, sendReply)
    else
        sendReply()
    end
end

---@param rec TacoTipSyncRecord?
---@param cutoff integer
---@return boolean
local function shouldAcceptInboundRecord(rec, cutoff)
    if (not rec) then
        countDiag("rankInboundInvalid")
        return false
    end
    if (cutoff > 0 and (rec.timestamp or 0) < cutoff) then
        countDiag("rankInboundRejectedStale")
        return false
    end
    if (not recordIsSameRealm(rec, nil)) then
        countDiag("rankInboundRejectedRealm")
        return false
    end
    return true
end

local handleAddonPayload ---@type fun(payload: string, chatType?: string, sender?: string, senderGUID?: string)

do
    ---@param g any
    ---@return string?
    local function cleanGearGuid(g)
        if (isSecretValue(g) or type(g) ~= "string") then
            return nil
        end
        local trimmed = smatch(sgsub(g, "[%c;]", ""), "^%s*(.-)%s*$")
        if (not trimmed or trimmed == "" or #trimmed > 128) then
            return nil
        end
        return trimmed
    end

    ---@param guid string
    ---@return boolean
    local function gearQueryRecent(guid)
        local at = gearState.lastQueryAt[guid]
        local now = getClock()
        return (at ~= nil and now > 0) and ((now - at) < GEAR_COOLDOWN_SECONDS)
    end

    ---@param guid string
    local function noteGearQuery(guid)
        gearState.lastQueryAt[guid] = getClock()
        gearState.lastQueryOrder[#gearState.lastQueryOrder + 1] = guid
        if (#gearState.lastQueryOrder > GEAR_RING_BOUND) then
            local evict = tremove(gearState.lastQueryOrder, 1)
            local stillListed = false
            for i = 1, #gearState.lastQueryOrder do
                if (gearState.lastQueryOrder[i] == evict) then
                    stillListed = true
                    break
                end
            end
            if (evict and not stillListed) then
                gearState.lastQueryAt[evict] = nil
            end
        end
    end

    ---@param senderKey string
    ---@param guid string
    ---@return boolean
    local function gearAnswerRecent(senderKey, guid)
        local key = senderKey .. "\0" .. guid
        local at = gearState.lastAnswerAt[key]
        local now = getClock()
        if (at ~= nil and now > 0 and (now - at) < GEAR_COOLDOWN_SECONDS) then
            return true
        end
        for i = 1, #sendQueue do
            local item = sendQueue[i]
            if (type(item) == "table" and item.gearSender == senderKey and item.gearGuid == guid) then
                return true
            end
        end
        return false
    end

    ---@param senderKey string
    ---@param guid string
    local function noteGearAnswer(senderKey, guid)
        local key = senderKey .. "\0" .. guid
        gearState.lastAnswerAt[key] = getClock()
        gearState.lastAnswerOrder[#gearState.lastAnswerOrder + 1] = key
        if (#gearState.lastAnswerOrder > GEAR_RING_BOUND) then
            local evict = tremove(gearState.lastAnswerOrder, 1)
            local stillListed = false
            for i = 1, #gearState.lastAnswerOrder do
                if (gearState.lastAnswerOrder[i] == evict) then
                    stillListed = true
                    break
                end
            end
            if (evict and not stillListed) then
                gearState.lastAnswerAt[evict] = nil
            end
        end
    end

    ---@param msg string
    ---@param chatType string
    ---@param target string?
    ---@param senderKey string
    ---@param guid string
    ---@return boolean
    local function enqueueGearChunk(msg, chatType, target, senderKey, guid)
        if (yieldedToExtras or type(msg) ~= "string") then
            return false
        end
        if (#msg > MAX_PAYLOAD_BYTES) then
            countDiag("gearChunkRefused")
            return false
        end
        if (#sendQueue >= 40) then
            countDiag("gearChunkDroppedQueueFull")
            return false
        end
        sendQueue[#sendQueue + 1] = {
            msg = msg,
            chatType = chatType,
            target = target,
            gearSender = senderKey,
            gearGuid = guid,
            isGear = true,
        }
        processQueue()
        return true
    end

    ---@param headLen integer
    ---@param pairsList string[]
    ---@return string[]?
    local function chunkGearPairs(headLen, pairsList)
        local chunks = {}
        local cur = ""
        for i = 1, #pairsList do
            local p = pairsList[i]
            local nextStr = (cur == "") and p or (cur .. "," .. p)
            if (headLen + #nextStr <= MAX_PAYLOAD_BYTES) then
                cur = nextStr
            else
                if (cur ~= "") then
                    chunks[#chunks + 1] = cur
                    if (#chunks >= GEAR_MAX_CHUNKS) then
                        return nil
                    end
                end
                if (headLen + #p > MAX_PAYLOAD_BYTES) then
                    return nil
                end
                cur = p
            end
        end
        if (cur ~= "") then
            chunks[#chunks + 1] = cur
            if (#chunks > GEAR_MAX_CHUNKS) then
                return nil
            end
        end
        return (#chunks > 0) and chunks or nil
    end

    ---@param guid string?
    ---@return boolean
    function SyncDB.RequestGear(guid)
        if (yieldedToExtras) then
            return false
        end
        if (isInCombatLockdown()) then
            countDiag("gearQueryCombatSkipped")
            return false
        end
        local cleanGuid = cleanGearGuid(guid)
        if (not cleanGuid) then
            countDiag("gearInvalid")
            return false
        end
        if (gearQueryRecent(cleanGuid)) then
            countDiag("gearQueryCoalesced")
            return false
        end
        local groupChan = groupChatType()
        local inGuild = flagIsOn("IsInGuild")
        local target = channelSendTarget()
        if (not groupChan and not inGuild and not target) then
            countDiag("gearQueryNoTransport")
            return false
        end
        requestCounter = (requestCounter + 1) % 65536
        local msg = "G;" .. WIRE_VERSION .. ";" .. string.format("%04x", requestCounter) .. ";" .. cleanGuid
        if (#msg > MAX_PAYLOAD_BYTES) then
            countDiag("gearChunkRefused")
            return false
        end
        noteGearQuery(cleanGuid)
        countDiag("gearQuerySent")
        if (groupChan) then enqueueMessage(msg, groupChan, nil) end
        if (inGuild) then enqueueMessage(msg, "GUILD", nil) end
        if (target) then enqueueMessage(msg, "CHANNEL", target) end
        return true
    end

    ---@param reqId string
    ---@param chatType string
    ---@param sender string?
    ---@param rawGuid string?
    local function handleInboundGearQuery(reqId, chatType, sender, rawGuid)
        if (yieldedToExtras) then
            return
        end
        if (isInCombatLockdown()) then
            countDiag("gearAnswerCombatSkipped")
            return
        end
        if (not inboundWindowAllows()) then
            countDiag("inboundRateLimited")
            return
        end
        local cleanGuid = cleanGearGuid(rawGuid)
        if (not cleanGuid) then
            countDiag("gearInvalid")
            return
        end
        local answerType, answerTarget = nil, nil
        if (chatType == "CHANNEL") then
            answerTarget = channelSendTarget()
            if (answerTarget) then answerType = "CHANNEL" end
        elseif (chatType == "GUILD" and flagIsOn("IsInGuild")) then
            answerType = "GUILD"
        elseif ((chatType == "PARTY" or chatType == "RAID" or chatType == "INSTANCE_CHAT") and flagIsOn("IsInGroup")) then
            answerType = chatType
        end
        if (not answerType) then
            countDiag("gearAnswerNoTransport")
            return
        end
        local senderKey = (type(sender) == "string" and sender ~= "") and sender or "?"
        if (gearAnswerRecent(senderKey, cleanGuid)) then
            countDiag("gearAnswerCoalesced")
            return
        end
        local row = SyncDB.GetGear(cleanGuid)
        if (not row) then
            local myGUID = safeUnitGUID("player")
            if (myGUID and cleanGuid == myGUID) then
                local selfSnap = SyncDB.BuildGearFromItems(nil, true)
                if (selfSnap) then
                    (selfSnap --[[@as table]]).replace = true
                    local nowSrv = getServerNow()
                    SyncDB.StoreGear(myGUID, nowSrv, selfSnap.ids, nil, selfSnap)
                    row = SyncDB.GetGear(myGUID)
                end
            end
        end
        if (not row or type(row.ids) ~= "string" or row.ids == "") then
            countDiag("gearAnswerNoData")
            return
        end
        local ordered, canonical = SyncDB.ParseGearIDs(row.ids)
        if (not ordered or not canonical or canonical == "") then
            countDiag("gearAnswerNoData")
            return
        end
        local stampText = tostring(mfloor(tonumber(row.t) or 0))
        local headLen = 4 + (#reqId + 1) + (#cleanGuid + 1) + (#stampText + 1) + 4
        local chunks = chunkGearPairs(headLen, ordered)
        if (not chunks) then
            countDiag("gearChunkRefused")
            return
        end
        local served = false
        for seq = 1, #chunks do
            local msg = "D;" .. WIRE_VERSION .. ";" .. reqId .. ";" .. cleanGuid
                .. ";" .. stampText .. ";" .. seq .. "/" .. #chunks .. ";" .. chunks[seq]
            if (enqueueGearChunk(msg, answerType, answerTarget, senderKey, cleanGuid)) then
                served = true
            end
        end
        if (served) then
            countDiag("gearAnswered")
            noteGearAnswer(senderKey, cleanGuid)
        end
    end

    ---@param payload string
    local function handleInboundGearData(payload)
        local parts = splitWireFields(payload)
        if (#parts < 7 or parts[1] ~= "D" or parts[2] ~= WIRE_VERSION) then
            countDiag("gearInboundInvalid")
            return
        end
        local guid = cleanGearGuid(parts[4])
        if (not guid) then
            countDiag("gearInboundInvalid")
            return
        end
        local stamp = mfloor(tonumber(parts[5]) or 0)
        if (stamp ~= stamp or stamp < 0 or stamp == math.huge) then
            stamp = 0
        end
        local nowSrv = getServerNow()
        local cutoff = (nowSrv > MAX_AGE_SECONDS) and (nowSrv - MAX_AGE_SECONDS) or 0
        if (cutoff > 0 and stamp < cutoff) then
            countDiag("gearInboundStale")
            return
        end
        local seqStr, ofStr = (parts[6] or ""):match("^(%d+)/(%d+)$")
        local seq, of = tonumber(seqStr), tonumber(ofStr)
        if (not seq or not of or of < 1 or of > GEAR_MAX_CHUNKS or seq < 1 or seq > of) then
            countDiag("gearChunkRefused")
            return
        end
        if (not recordIsSameRealm({ guid = guid }, nil)) then
            countDiag("gearInboundRealmRejected")
            return
        end
        local blobParts = {}
        for i = 7, #parts do
            blobParts[#blobParts + 1] = parts[i]
        end
        local blob = tconcat(blobParts, ";")
        local ordered, canonical = SyncDB.ParseGearIDs(blob)
        if (ordered and canonical) then
            local storedG = SyncDB.StoreGear(guid, stamp, canonical)
            if (storedG) then
                countDiag("gearCapturedWire")
            end
        else
            countDiag("gearInboundInvalid")
        end
    end

    ---@param payload string
    ---@param chatType string?
    ---@param sender string?
    ---@param senderGUID string?
    handleAddonPayload = function(payload, chatType, sender, senderGUID)
        if (yieldedToExtras or isSecretValue(payload) or type(payload) ~= "string" or payload == "") then
            return
        end
        local safeChat = (not isSecretValue(chatType) and type(chatType) == "string") and chatType --[[@as string]] or nil
        local safeSender = (not isSecretValue(sender) and type(sender) == "string") and sender --[[@as string]] or nil
        if (isOwnSender(safeSender, senderGUID)) then
            countDiag("querySelfSkipped")
            return
        end
        local tag = ssub(payload, 1, 2)
        if (tag == "P;") then
            countDiag("probeReceived")
            return
        elseif (tag == "Q;") then
            if (not safeChat or safeChat == "") then
                return
            end
            countDiag("queryReceived")
            local reqId = ssub(smatch(payload, "^Q;([^;]+)") or "", 1, 8)
            if (reqId ~= "") then
                handleInboundQuery(reqId, safeChat, safeSender)
            end
            return
        elseif (tag == "G;") then
            if (not safeChat or safeChat == "") then
                return
            end
            countDiag("gearQueryReceived")
            if (isInCombatLockdown()) then
                countDiag("gearAnswerCombatSkipped")
                return
            end
            local parts = splitWireFields(payload)
            if (#parts >= 4 and parts[2] == WIRE_VERSION) then
                local reqId = ssub(parts[3] or "", 1, 8)
                local rawGuid = parts[4]
                if (reqId ~= "") then
                    local cleanG = cleanGearGuid(rawGuid)
                    local sKey = (safeSender and safeSender ~= "") and safeSender or "?"
                    if (cleanG and gearAnswerRecent(sKey, cleanG)) then
                        countDiag("gearAnswerCoalesced")
                        return
                    end
                    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                    if (type(cTimer) == "table" and type(cTimer.After) == "function") then
                        local delay = 1.0 + math.random() * 3.0
                        pcall(cTimer.After, delay, function()
                            pcall(handleInboundGearQuery, reqId, safeChat, safeSender, rawGuid)
                        end)
                    else
                        handleInboundGearQuery(reqId, safeChat, safeSender, rawGuid)
                    end
                end
            end
            return
        elseif (tag == "D;") then
            handleInboundGearData(payload)
            return
        elseif (tag == "R;") then
            local nowSrv = getServerNow()
            local cutoff = (nowSrv > MAX_AGE_SECONDS) and (nowSrv - MAX_AGE_SECONDS) or 0
            local rec = SyncDB.DeserializeRecord(payload)
            if (rec and shouldAcceptInboundRecord(rec, cutoff)) then
                local stored, reason = SyncDB.StoreRecord(rec)
                if (stored) then countDiag("rankInboundAccepted") end
                noteHeard(rec.guid, rec.gs, getClock())
                if (stored and reason ~= "up-to-date") then
                    scheduleDashboardRefresh()
                end
            end
        elseif (tag == "S;" or tag == "T;") then
            local parts = splitWireFields(payload)
            local changed = false
            local now = getClock()
            local nowSrv = getServerNow()
            local cutoff = (nowSrv > MAX_AGE_SECONDS) and (nowSrv - MAX_AGE_SECONDS) or 0
            local index = 3
            while (index + RECORD_FIELDS - 1 <= #parts) do
                if (parts[index] ~= "R") then
                    break
                end
                if (parts[index + 1] == WIRE_VERSION) then
                    local classID = wireNum(parts[index + 4], 0)
                    local rec = {
                        guid = wireStr(parts[index + 2]),
                        name = wireStr(parts[index + 3]),
                        classID = classID,
                        class = CLASS_TOKEN_BY_ID[classID] or "UNKNOWN",
                        specID = wireNum(parts[index + 8], 0),
                        gs = wireNum(parts[index + 5], 0),
                        ilvl = wireNum(parts[index + 6], 0),
                        timestamp = wireNum(parts[index + 7], 0),
                        guild = wireStr(parts[index + 9]),
                        level = wireNum(parts[index + 10], 0),
                        pvpRank = wireNum(parts[index + 11], 0),
                        arena = wireNum(parts[index + 12], 0),
                    }
                    if (shouldAcceptInboundRecord(rec, cutoff)) then
                        local stored, reason = SyncDB.StoreRecord(rec)
                        if (stored) then countDiag("rankInboundAccepted") end
                        noteHeard(rec.guid, rec.gs, now)
                        if (stored and reason ~= "up-to-date") then
                            changed = true
                        end
                    end
                end
                index = index + RECORD_FIELDS
            end
            if (changed) then
                scheduleDashboardRefresh()
            end
        end
    end
end

local function requestSyncNow()
    if (yieldedToExtras or isInCombatLockdown()) then
        return
    end
    local now = getClock()
    if (now > 0 and lastQueryAt > 0 and (now - lastQueryAt) < CFG.QUERY_THROTTLE) then
        return
    end
    lastQueryAt = now
    requestCounter = (requestCounter + 1) % 65536
    local msg = "Q;" .. string.format("%04x", requestCounter)
    local groupChan = groupChatType()
    if (groupChan) then enqueueMessage(msg, groupChan, nil) end
    if (flagIsOn("IsInGuild")) then enqueueMessage(msg, "GUILD", nil) end
    local target = channelSendTarget()
    if (target) then enqueueMessage(msg, "CHANNEL", target) end
end

---@param retries integer?
---@param expectedGen integer?
local function joinThenQuery(retries, expectedGen)
    if (yieldedToExtras or not syncActivated) then
        return
    end
    if (expectedGen ~= nil and expectedGen ~= channel.pewGen) then
        return
    end
    local gen = expectedGen or channel.pewGen
    local r = retries or 0
    local getChan = rawget(_G, "GetChannelName") --[[@as function?]]
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if (r < 3 and type(getChan) == "function" and type(cTimer) == "table" and type(cTimer.After) == "function") then
        local ok1, id1 = pcall(getChan, 1)
        if (not (ok1 and not isSecretValue(id1) and type(id1) == "number" and id1 > 0)) then
            pcall(cTimer.After, 5.0, function()
                joinThenQuery(r + 1, gen)
            end)
            return
        end
    end
    local joined = joinSyncChannel()
    if (joined == false) then
        return
    end
    if (channel.id and channel.id > 0) then
        armChannelProbe(getClock())
        captureSelfScore()
        requestSyncNow()
        return
    end
    if (type(cTimer) == "table" and type(cTimer.After) == "function") then
        pcall(cTimer.After, 4.0, function()
            if (yieldedToExtras or not syncActivated or gen ~= channel.pewGen) then
                return
            end
            if (joinSyncChannel() == false) then
                return
            end
            armChannelProbe(getClock())
            captureSelfScore()
            requestSyncNow()
        end)
    else
        armChannelProbe(getClock())
        captureSelfScore()
        requestSyncNow()
    end
end

local syncFrame = rawget(_G, "CreateFrame") and _G.CreateFrame("Frame") or nil ---@type Frame?

local filterChannelEvent ---@type function?

---@param extrasRankDB table?
---@return integer importedRanks, integer importedGear
function SyncDB.DrainIntoExtras(extrasRankDB)
    yieldedToExtras = true
    syncActivated = false
    TT.OnGearScoreComputed = nil
    sendQueue = {}
    deferredQueue = {}
    deferredMap = {}
    heardMap = {}
    heardCount = 0
    broadcastMap = {}
    broadcastCount = 0
    factionMemo = {}
    factionMemoCount = 0
    recentQueryKeys = {}
    recentQueryOrder = {}
    gearState.lastQueryAt = {}
    gearState.lastQueryOrder = {}
    gearState.lastAnswerAt = {}
    gearState.lastAnswerOrder = {}
    if (syncFrame) then
        pcall(syncFrame.UnregisterAllEvents, syncFrame)
    end
    if (type(filterChannelEvent) == "function") then
        local cfUtil = rawget(_G, "ChatFrameUtil") --[[@as table?]]
        local remFilter = (type(cfUtil) == "table" and type(cfUtil.RemoveMessageEventFilter) == "function"
            and cfUtil.RemoveMessageEventFilter)
            or (rawget(_G, "ChatFrame_RemoveMessageEventFilter") --[[@as function?]])
        if (type(remFilter) == "function") then
            pcall(remFilter, "CHAT_MSG_CHANNEL_NOTICE", filterChannelEvent)
            pcall(remFilter, "CHAT_MSG_CHANNEL_NOTICE_USER", filterChannelEvent)
            pcall(remFilter, "CHAT_MSG_CHANNEL", filterChannelEvent)
        end
    end
    if (type(TacoTipConfig) ~= "table" or type(TacoTipConfig.syncDB) ~= "table") then
        return 0, 0
    end
    if (type(extrasRankDB) ~= "table") then
        return 0, 0
    end
    if (type(extrasRankDB.StoreRecord) ~= "function") then
        return 0, 0
    end
    local root = TacoTipConfig.syncDB --[[@as table]]
    ensureUnpacked(root)
    migrateLegacyDefaultRealm(root, getRealmKey())
    local imported = 0
    local importedGear = 0
    if (type(root.ranks) == "table") then
        local rRealms = {}
        for realmKey in pairs(root.ranks --[[@as table<string, table>]]) do
            rRealms[#rRealms + 1] = realmKey
        end
        for i = 1, #rRealms do
            local realmKey = rRealms[i]
            local realmTbl = root.ranks[realmKey] --[[@as table?]]
            if (type(realmKey) == "string" and type(realmTbl) == "table") then
                local rGuids = {}
                for guid in pairs(realmTbl) do
                    rGuids[#rGuids + 1] = guid
                end
                for j = 1, #rGuids do
                    local guid = rGuids[j]
                    local row = realmTbl[guid]
                    if (type(row) == "table") then
                        local copy = {}
                        for rk, rv in pairs(row) do copy[rk] = rv end
                        copy.source = "sync"
                        local ok, stored, reason = pcall(extrasRankDB.StoreRecord, copy, realmKey)
                        if (ok and (stored ~= false or reason == "up-to-date")) then
                            imported = imported + 1
                            realmTbl[guid] = nil
                        else
                            countDiag("drainErrors")
                            recordSyncError("drainRank", ok and tostring(reason) or stored)
                        end
                    end
                end
                if (next(realmTbl) == nil) then
                    root.ranks[realmKey] = nil
                end
            end
        end
        if (next(root.ranks) == nil) then
            root.ranks = nil
        end
    end
    if (type(root.gear) == "table" and type(extrasRankDB.StoreGear) == "function") then
        local gRealms = {}
        for realmKey in pairs(root.gear --[[@as table<string, table>]]) do
            gRealms[#gRealms + 1] = realmKey
        end
        for i = 1, #gRealms do
            local realmKey = gRealms[i]
            local realmTbl = root.gear[realmKey] --[[@as table?]]
            if (type(realmKey) == "string" and type(realmTbl) == "table") then
                local gGuids = {}
                for guid in pairs(realmTbl) do
                    gGuids[#gGuids + 1] = guid
                end
                for j = 1, #gGuids do
                    local guid = gGuids[j]
                    local row = realmTbl[guid]
                    if (type(guid) == "string" and type(row) == "table" and type(row.ids) == "string") then
                        local hasExtras = (row.ench ~= nil or row.gems ~= nil or row.ils ~= nil)
                        local okG, storedG, reasonG = pcall(extrasRankDB.StoreGear, guid, row.t, row.ids, realmKey, {
                            ench = row.ench,
                            gems = row.gems,
                            ils = row.ils,
                            replace = hasExtras and true or nil,
                        })
                        if (okG and (storedG == true or reasonG == "stale" or reasonG == "unchanged"
                                or reasonG == "empty" or reasonG == "bad-guid")) then
                            if (storedG == true) then
                                importedGear = importedGear + 1
                            end
                            realmTbl[guid] = nil
                        elseif (not okG) then
                            countDiag("drainErrors")
                            recordSyncError("drainGear", storedG)
                        end
                    end
                end
                if (next(realmTbl) == nil) then
                    root.gear[realmKey] = nil
                end
            end
        end
        if (next(root.gear) == nil) then
            root.gear = nil
        end
    end
    if (root.ranks == nil and root.gear == nil and root.ranksPacked == nil and root.gearPacked == nil) then
        TacoTipConfig.syncDB = nil
    end
    entryCount = {}
    oldestHeap = {}
    gearState.entryCount = {}
    gearState.oldestHeap = {}
    gearState.nameIndex = {}
    syncDiag.lastDrainRanks = imported
    syncDiag.lastDrainGear = importedGear
    return imported, importedGear
end

function SyncDB.OnPlayerLogout()
    if (yieldedToExtras) then
        return
    end
    SyncDB.PruneAllRealms()
    SyncDB.PackForSave()
end

---@param ... any
---@return boolean
filterChannelEvent = function(...)
    local msg = select(3, ...)
    local chanName = select(11, ...)
    if (type(chanName) == "string" and not isSecretValue(chanName)
            and sfind(slower(chanName), CHANNEL_NAME, 1, true)) then
        return true
    end
    if (type(msg) == "string" and not isSecretValue(msg)
            and sfind(slower(msg), CHANNEL_NAME, 1, true)) then
        return true
    end
    return false
end

local function activateSync()
    if (syncActivated or yieldedToExtras) then
        return
    end
    if (isExtrasLoaded()) then
        local extrasDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
        if (type(extrasDB) == "table" and type(extrasDB.IsFutureDatabaseSchema) == "function"
                and extrasDB.IsFutureDatabaseSchema() == true) then
            yieldedToExtras = true
            syncActivated = false
            TT.OnGearScoreComputed = nil
            if (syncFrame) then
                pcall(syncFrame.UnregisterAllEvents, syncFrame)
            end
            return
        end
        SyncDB.DrainIntoExtras(extrasDB)
        return
    end
    syncActivated = true

    local cChat = rawget(_G, "C_ChatInfo") --[[@as table?]]
    if (type(cChat) == "table" and type(cChat.RegisterAddonMessagePrefix) == "function") then
        local ok, res = pcall(cChat.RegisterAddonMessagePrefix, PREFIX)
        prefixRegistered = ok and (res == true or res == 0 or res == 1)
    elseif (type(rawget(_G, "RegisterAddonMessagePrefix")) == "function") then
        local ok, res = pcall(_G.RegisterAddonMessagePrefix, PREFIX)
        prefixRegistered = ok and (res ~= false)
    end
    removeSyncChannelIfMade()

    local cfUtil = rawget(_G, "ChatFrameUtil") --[[@as table?]]
    local addFilter = (type(cfUtil) == "table" and type(cfUtil.AddMessageEventFilter) == "function"
        and cfUtil.AddMessageEventFilter)
        or (rawget(_G, "ChatFrame_AddMessageEventFilter") --[[@as function?]])
    if (type(addFilter) == "function") then
        pcall(addFilter, "CHAT_MSG_CHANNEL_NOTICE", filterChannelEvent)
        pcall(addFilter, "CHAT_MSG_CHANNEL_NOTICE_USER", filterChannelEvent)
        pcall(addFilter, "CHAT_MSG_CHANNEL", filterChannelEvent)
    end
    local chanFrame = rawget(_G, "ChannelFrame") --[[@as table?]]
    local chanList = (type(chanFrame) == "table" and rawget(chanFrame, "ChannelList")) --[[@as table?]]
    if (type(chanList) == "table" and type(chanList.Update) == "function"
            and type(_G.hooksecurefunc) == "function") then
        _G.hooksecurefunc(chanList, "Update", function(listObj)
            local pool = type(listObj) == "table" and rawget(listObj, "textChannelButtonPool") or nil
            if (type(pool) == "table" and type(pool.EnumerateActive) == "function") then
                local okEnum, iter, state, init = pcall(pool.EnumerateActive, pool)
                if (okEnum and type(iter) == "function") then
                    for btn in iter, state, init do
                        if (type(btn) == "table") then
                            local forbidden = false
                            if (type(btn.IsForbidden) == "function") then
                                local okF, fVal = pcall(btn.IsForbidden, btn)
                                forbidden = (not okF or isSecretValue(fVal) or fVal == true)
                            end
                            if (not forbidden and type(btn.GetChannelName) == "function") then
                                local okN, cName = pcall(btn.GetChannelName, btn)
                                if (okN and not isSecretValue(cName) and type(cName) == "string"
                                        and slower(cName) == CHANNEL_NAME and type(btn.Hide) == "function") then
                                    pcall(btn.Hide, btn)
                                end
                            end
                        end
                    end
                end
            end
        end)
    end

    if (syncFrame) then
        syncFrame:RegisterEvent("CHAT_MSG_ADDON")
        syncFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        syncFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        syncFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        syncFrame:RegisterEvent("PLAYER_LEVEL_UP")
        syncFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
        syncFrame:RegisterEvent("PLAYER_GUILD_UPDATE")
        syncFrame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
        syncFrame:RegisterEvent("CHANNEL_UI_UPDATE")
        pcall(syncFrame.RegisterEvent, syncFrame, "PLAYER_REGEN_ENABLED")
        pcall(syncFrame.RegisterEvent, syncFrame, "ADDON_RESTRICTION_STATE_CHANGED")
        pcall(syncFrame.RegisterEvent, syncFrame, "SAVED_VARIABLES_TOO_LARGE")
    end

    SyncDB.UnpackOnLoad()
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if (type(cTimer) == "table" and type(cTimer.After) == "function") then
        pcall(cTimer.After, 0, function()
            if (not loginPruneDone and not yieldedToExtras) then
                loginPruneDone = true
                SyncDB.PruneAllRealms()
            end
        end)
    end
end

if (syncFrame) then
    syncFrame:RegisterEvent("PLAYER_LOGIN")
    ---@param _ Frame
    ---@param event string
    ---@param ... any
    syncFrame:SetScript("OnEvent", function(_, event, ...)
        if (event == "PLAYER_LOGIN") then
            activateSync()
            return
        end
        if (yieldedToExtras or not syncActivated) then
            return
        end
        if (event == "CHAT_MSG_ADDON") then
            local pfx, payload, chatType, sender, _, _, _, _, _, senderGUID = ...
            if (not isSecretValue(pfx) and pfx == PREFIX and prefixRegistered
                    and not isSecretValue(payload) and type(payload) == "string") then
                local safeChat = (not isSecretValue(chatType) and type(chatType) == "string")
                    and chatType --[[@as string]] or nil
                local safeSender = (not isSecretValue(sender) and type(sender) == "string")
                    and sender --[[@as string]] or nil
                local safeSenderGUID = (not isSecretValue(senderGUID) and type(senderGUID) == "string" and senderGUID ~= "")
                    and senderGUID --[[@as string]] or nil
                local okP, errP = pcall(SyncDB.HandlePayload, payload, safeChat, safeSender, safeSenderGUID)
                if (not okP) then
                    countDiag("payloadErrors")
                    recordSyncError("payload", errP)
                end
            end
        elseif (event == "PLAYER_ENTERING_WORLD") then
            SyncDB.ResetRealmKeyCache()
            channel.pewGen = (channel.pewGen or 0) + 1
            local myGen = channel.pewGen
            removeSyncChannelIfMade()
            suppressChannelFromChat(CHANNEL_NAME)
            local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
            if (type(cTimer) == "table" and type(cTimer.After) == "function") then
                pcall(cTimer.After, 5.0, function()
                    if (yieldedToExtras or myGen ~= channel.pewGen) then return end
                    joinThenQuery(0, myGen)
                end)
            end
        elseif (event == "ZONE_CHANGED_NEW_AREA") then
            removeSyncChannelIfMade()
            suppressChannelFromChat(CHANNEL_NAME)
            requestSyncNow()
        elseif (event == "CHAT_MSG_CHANNEL_NOTICE" or event == "CHANNEL_UI_UPDATE") then
            local nowSup = getClock()
            if (nowSup <= 0 or (channel.lastChannelSuppressAt or 0) <= 0
                    or (nowSup - channel.lastChannelSuppressAt) >= 1.0) then
                channel.lastChannelSuppressAt = nowSup
                removeSyncChannelIfMade()
                suppressChannelFromChat(CHANNEL_NAME)
            end
        elseif (event == "PLAYER_REGEN_ENABLED") then
            if (#deferredQueue > 0) then
                flushDeferredBroadcasts()
            end
            if (lastSelfSig == nil) then
                captureSelfScore()
            end
        elseif (event == "SAVED_VARIABLES_TOO_LARGE") then
            local tooLargeAddon = ...
            if (not isSecretValue(tooLargeAddon) and tooLargeAddon == addOnName) then
                countDiag("svTooLargeEvents")
                SyncDB.PruneAllRealms(3, mfloor(MAX_CAPACITY / 2))
                SyncDB.PackForSave()
            end
        elseif (event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP") then
            if (not channel.selfCaptureScheduled) then
                local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                if (type(cTimer) == "table" and type(cTimer.After) == "function") then
                    channel.selfCaptureScheduled = true
                    local ok = pcall(cTimer.After, 1.0, captureSelfScore)
                    if (not ok) then
                        channel.selfCaptureScheduled = false
                    end
                end
            end
        elseif (event == "GROUP_ROSTER_UPDATE") then
            local getNum = rawget(_G, "GetNumGroupMembers") --[[@as function?]]
            local count = 0
            if (type(getNum) == "function") then
                local ok, n = pcall(getNum)
                if (ok and not isSecretValue(n) and type(n) == "number") then
                    count = mfloor(n)
                end
            end
            if (count > lastGroupCount and count > 0) then
                requestSyncNow()
            end
            lastGroupCount = count
        elseif (event == "PLAYER_GUILD_UPDATE") then
            if (flagIsOn("IsInGuild")) then
                requestSyncNow()
            end
        elseif (event == "ADDON_RESTRICTION_STATE_CHANGED") then
            if (channel.restricted) then
                local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                if (type(cTimer) == "table" and type(cTimer.After) == "function") then
                    pcall(cTimer.After, 0, function()
                        if (not yieldedToExtras and not isChatRestricted()) then
                            channel.restricted = false
                            joinSyncChannel()
                            armChannelProbe(getClock())
                            requestSyncNow()
                        end
                    end)
                end
            end
        end
    end)
end

---@return table
function SyncDB.GetDiagnostics()
    local st = SyncDB.GetStats()
    local now = getClock()
    local activeBackoffs = 0
    for _, untilAt in pairs(transportRetryAfter) do
        if (type(untilAt) == "number" and untilAt > 0 and (now <= 0 or untilAt > now)) then
            activeBackoffs = activeBackoffs + 1
        end
    end
    local countersCopy = {} ---@type table<string, integer>
    for k, v in pairs(syncDiag.counters) do
        countersCopy[k] = v
    end
    local lastErr = syncDiag.lastErrors[#syncDiag.lastErrors]
    local unknownRanks, unknownGear = syncDiag.unknownRanksPacked, syncDiag.unknownGearPacked
    if (type(TacoTipConfig) == "table" and type(TacoTipConfig.syncDB) == "table") then
        local root = TacoTipConfig.syncDB --[[@as table]]
        if (type(root.ranksPacked) == "table" and root.ranksPacked.v ~= PACK_FORMAT_VERSION) then
            unknownRanks = true
        end
        if (type(root.gearPacked) == "table" and root.gearPacked.v ~= PACK_FORMAT_VERSION) then
            unknownGear = true
        end
    end
    return {
        mode = st.yielded and "yielded" or (st.active and "active" or "standby"),
        yielded = st.yielded,
        active = st.active,
        prefixRegistered = prefixRegistered,
        realmKey = getRealmKey(),
        clientHasArena = clientHasArena(),
        rows = st.rows,
        gearRows = st.gearRows,
        packedChunks = st.packedChunks,
        gearPackedChunks = st.gearPackedChunks,
        realms = st.realms,
        unknownRanksPacked = unknownRanks,
        unknownGearPacked = unknownGear,
        channel = {
            state = channel.state,
            id = channel.id,
            restricted = channel.restricted,
            failures = channel.failures or 0,
        },
        queues = {
            send = #sendQueue,
            deferred = #deferredQueue,
            tokens = tokens,
            activeBackoffs = activeBackoffs,
        },
        persistence = {
            lastPackRanks = syncDiag.lastPackRanks,
            lastPackGear = syncDiag.lastPackGear,
            lastUnpackRanks = syncDiag.lastUnpackRanks,
            lastUnpackGear = syncDiag.lastUnpackGear,
            lastPruneRemoved = syncDiag.lastPruneRemoved,
            lastPruneRealms = syncDiag.lastPruneRealms,
            lastDrainRanks = syncDiag.lastDrainRanks,
            lastDrainGear = syncDiag.lastDrainGear,
        },
        counters = countersCopy,
        errorCount = syncDiag.errorCount,
        lastError = lastErr and (tostring(lastErr.sub) .. ": " .. tostring(lastErr.err)) or nil,
    }
end

TT.OnGearScoreComputed = SyncDB.RecordScore
SyncDB.HandlePayload = handleAddonPayload
SyncDB.IsOwnSender = isOwnSender
SyncDB.IsSameRealm = recordIsSameRealm
SyncDB.GetGroupChatType = groupChatType
rawset(_G, "TacoTipSyncDBDrainIntoExtras", SyncDB.DrainIntoExtras)
