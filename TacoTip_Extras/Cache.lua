local _, namespace = ...

if type(namespace) ~= "table" then
    return
end

local Cache = {}
namespace.Cache = Cache

local MAX_ENTRIES = 128
-- Matches LibForeverInspector CACHE_REFRESH_DELAY (300s): the library re-inspects
-- on that cadence, so remote results must stay renderable for the same window.
-- At 10s the tooltip rows expired and vanished seconds after appearing.
local FRESHNESS_SECONDS = 300
local EMPTY_PENDING = {}
---@type table<string, TacoTipExtrasCacheEntry>
local entries = {}
---@type table<function, "readonly"|"clone"|"snapshot"|boolean>
local listeners = {}
local accessSequence = 0
local revisionSequence = 0
local entryCount = 0

Cache.MAX_ENTRIES = MAX_ENTRIES
Cache.FRESHNESS_SECONDS = FRESHNESS_SECONDS

---@param value TacoTipExtrasValue?
---@return boolean
local function isPositiveInteger(value)
    local Core = namespace.Core
    if Core and type(Core.IsSecretValue) == "function" and Core.IsSecretValue(value) then
        return false
    end
    return type(value) == "number"
        and value == value
        and value > 0
        and value % 1 == 0
        and value ~= math.huge
end

---@param guid TacoTipExtrasValue?
---@return boolean
local function validGUID(guid)
    -- Secret test BEFORE the empty-string comparison, and before this value can
    -- become a table key. `==`/`~= ""` on a secret string is a comparison and
    -- raises, and a secret KEY marks the whole table inaccessible to tainted
    -- code -- which would take the entire result cache down, not just one entry.
    local Core = namespace.Core
    if Core and type(Core.IsSecretValue) == "function" and Core.IsSecretValue(guid) then
        return false
    end
    return type(guid) == "string" and guid ~= ""
end

---@return number
local function clock()
    if type(GetTime) == "function" then
        -- GetTime is a plain engine global on all five client families and
        -- never throws; calling it directly avoids a pcall frame per lookup.
        local value = GetTime()
        if type(value) == "number" and value == value then
            return value
        end
    end
    return 0
end

---@generic T
---@param value T
---@param seen table<table, table>?
---@return T
local function clone(value, seen)
    if type(value) ~= "table" then
        return value
    end

    seen = seen or {}
    if seen[value] then
        return seen[value]
    end

    local copy = {}
    seen[value] = copy
    for key, child in pairs(value --[[@as table<TacoTipExtrasValue, TacoTipExtrasValue>]]) do
        copy[key] = clone(child, seen)
    end
    return copy
end

---@param pending table<integer, boolean|integer>?
---@return integer[]
local function sortedPending(pending)
    local itemIDs = {}
    for itemID in pairs(pending or {}) do
        if isPositiveInteger(itemID) then
            itemIDs[#itemIDs + 1] = itemID
        end
    end
    table.sort(itemIDs)
    return itemIDs
end

---@param entry TacoTipExtrasCacheEntry
local function touch(entry)
    accessSequence = accessSequence + 1
    entry.accessOrder = accessSequence
end

---@param entry TacoTipExtrasCacheEntry?
---@return table?
local function makeSnapshot(entry)
    if type(entry) ~= "table" then
        return nil
    end

    local snapshot = {
        state = entry.state,
        generation = entry.generation,
        revisionID = entry.revisionID,
        startedAt = entry.startedAt,
        updatedAt = entry.updatedAt,
        completedAt = entry.completedAt,
        expiresAt = entry.expiresAt,
        pendingItemIDs = sortedPending(entry.pendingItemIDs),
        reason = entry.reason,
    }
    if entry.state == "complete" then
        snapshot.revision = clone(entry.revision)
        snapshot.result = clone(entry.result)
    end
    return snapshot
end

---@param entry TacoTipExtrasCacheEntry?
---@return table?
local function makeReadOnlyView(entry)
    if type(entry) ~= "table" then
        return nil
    end

    local view = {
        state = entry.state,
        generation = entry.generation,
        revisionID = entry.revisionID,
        startedAt = entry.startedAt,
        updatedAt = entry.updatedAt,
        completedAt = entry.completedAt,
        expiresAt = entry.expiresAt,
        pendingItemIDs = (entry.state == "pending") and sortedPending(entry.pendingItemIDs) or EMPTY_PENDING,
        reason = entry.reason,
    }
    if entry.state == "complete" then
        view.revision = entry.revision
        view.result = entry.result
    end
    return view
end

-- Listener fan-out failures (final hunter M-3).
--
-- The fan-out is pcall-guarded on purpose: a raising listener must not stop
-- the other listeners, and it must not abort the publish that is already
-- committed. But the guard made the failure INVISIBLE, and the cache entry
-- was already mutated when the listener raised -- so the update was lost with
-- nothing said and nothing counted. Counted here with the last message kept,
-- and printed by /ex debug (Core.lua).
local listenerErrors = 0
local lastListenerError = nil

---@param guid string
---@param entry TacoTipExtrasCacheEntry
local function notify(guid, entry)
    if next(listeners) == nil then
        return
    end
    local listenerSnapshot = {}
    for listener, mode in pairs(listeners) do
        listenerSnapshot[#listenerSnapshot + 1] = { listener = listener, mode = mode }
    end
    local readOnlyView
    local snapshot
    local lastCloneListener
    for i = 1, #listenerSnapshot do
        local listener = listenerSnapshot[i].listener
        local mode = listenerSnapshot[i].mode
        if mode == "readonly" then
            if not readOnlyView then
                readOnlyView = makeReadOnlyView(entry)
            end
            local ok, err = pcall(listener, guid, readOnlyView)
            if not ok then
                listenerErrors = listenerErrors + 1
                lastListenerError = tostring(err)
            end
        else
            if lastCloneListener ~= nil then
                if not snapshot then
                    snapshot = makeSnapshot(entry)
                end
                local ok, err = pcall(lastCloneListener, guid, clone(snapshot))
                if not ok then
                    listenerErrors = listenerErrors + 1
                    lastListenerError = tostring(err)
                end
            end
            lastCloneListener = listener
        end
    end
    if lastCloneListener ~= nil then
        if not snapshot then
            snapshot = makeSnapshot(entry)
        end
        local ok, err = pcall(lastCloneListener, guid, snapshot)
        if not ok then
            listenerErrors = listenerErrors + 1
            lastListenerError = tostring(err)
        end
    end
end

---@param guid string
---@param entry TacoTipExtrasCacheEntry
local function publishState(guid, entry)
    touch(entry)
    notify(guid, entry)
end

---@param tier "expired"|"complete"|"pending"
---@param excludeGUID string?
---@return string?
local function findOldestEvictionCandidate(tier, excludeGUID)
    ---@type string?
    local evictedGUID = nil
    ---@type integer?
    local evictedOrder = nil
    for guid, entry in pairs(entries) do
        local eligible
        if excludeGUID ~= nil and guid == excludeGUID then
            eligible = false
        elseif tier == "expired" then
            eligible = (entry.state == "stale" or entry.state == "unavailable")
        elseif tier == "complete" then
            eligible = (entry.state ~= "pending")
        else
            eligible = true
        end
        if eligible then
            local order = entry.accessOrder or 0
            if evictedOrder == nil
                or order < evictedOrder
                or (order == evictedOrder and (not evictedGUID or guid < evictedGUID)) then
                evictedGUID = guid
                evictedOrder = order
            end
        end
    end
    return evictedGUID
end

---@param excludeGUID string?
---@return string?
local function evictIfNeeded(excludeGUID)
    if entryCount <= MAX_ENTRIES then
        return nil
    end

    local lastEvictedGUID = nil
    while entryCount > MAX_ENTRIES do
        -- Evict dead stale/unavailable entries first, then complete entries,
        -- and active "pending" inspections only as a last resort.
        local evictedGUID = findOldestEvictionCandidate("expired", excludeGUID)
            or findOldestEvictionCandidate("complete", excludeGUID)
            or findOldestEvictionCandidate("pending", excludeGUID)
        if not evictedGUID then
            break
        end
        local evicted = entries[evictedGUID]
        entries[evictedGUID] = nil
        entryCount = entryCount - 1
        lastEvictedGUID = evictedGUID
        notify(evictedGUID, {
            state = "unavailable",
            generation = evicted.generation,
            revisionID = evicted.revisionID,
            updatedAt = clock(),
            pendingItemIDs = EMPTY_PENDING,
            reason = "cache-entry-evicted",
        })
    end
    return lastEvictedGUID
end

---@param guid string
---@param entry TacoTipExtrasCacheEntry
---@return boolean
local function expireIfNeeded(guid, entry)
    if entry.state ~= "complete" then
        return false
    end
    local now = clock()
    if not entry.expiresAt or now <= entry.expiresAt then
        return false
    end

    entry.state = "stale"
    entry.updatedAt = now
    entry.reason = "freshness-expired"
    entry.pendingItemIDs = {}
    -- Deliberately notify WITHOUT touch(entry): expiring a dead entry must
    -- never bump it to MRU ahead of fresh complete entries.
    notify(guid, entry)
    return true
end

---@class TacoTipExtrasCacheEntry
---@field state? "pending"|"complete"|"unavailable"|"stale"
---@field generation? integer
---@field accessOrder? integer
---@field revisionID integer?
---@field startedAt number?
---@field updatedAt number?
---@field completedAt number?
---@field expiresAt number?
---@field revision table?
---@field result table?
---@field pendingItemIDs table?
---@field reason string?

---@param guid string?
---@param generation integer?
---@param reason string?
---@return boolean ok, string? evicted
function Cache.Begin(guid, generation, reason)
    if (not guid or not validGUID(guid) or type(generation) ~= "number" or not isPositiveInteger(generation)) then
        return false
    end

    local at = clock()
    local entry = entries[guid]
    if entry and generation <= (entry.generation or 0) then
        return false
    end
    if not entry then
        entry = {}
        entries[guid] = entry
        entryCount = entryCount + 1
    end

    entry.state = "pending"
    entry.generation = generation
    entry.revisionID = nil
    entry.startedAt = at
    entry.updatedAt = at
    entry.completedAt = nil
    entry.expiresAt = nil
    entry.revision = nil
    entry.result = nil
    entry.pendingItemIDs = {}
    entry.reason = reason or "scan-requested"
    touch(entry)
    local evicted = evictIfNeeded(guid)
    publishState(guid, entry)
    return true, evicted
end

---@param guid string?
---@param generation integer?
---@param pendingItemIDs table?
---@param reason string?
---@return boolean
function Cache.SetPending(guid, generation, pendingItemIDs, reason)
    if not guid or not validGUID(guid) then
        return false
    end
    local entry = entries[guid]
    if not entry
        or entry.generation ~= generation
        or entry.state ~= "pending" then
        return false
    end

    entry.state = "pending"
    entry.updatedAt = clock()
    entry.completedAt = nil
    entry.expiresAt = nil
    entry.revision = nil
    entry.result = nil
    entry.pendingItemIDs = clone(pendingItemIDs or {})
    entry.reason = reason or "item-data-pending"
    publishState(guid, entry)
    return true
end

---@param guid string?
---@param generation integer?
---@param revision table?
---@param result table?
---@return boolean
function Cache.PublishComplete(guid, generation, revision, result)
    if not guid or not validGUID(guid) then
        return false
    end
    local entry = entries[guid]
    if not entry
        or entry.generation ~= generation
        or entry.state ~= "pending"
        or type(revision) ~= "table"
        or type(result) ~= "table" then
        return false
    end

    local immutableRevision = clone(revision)
    local immutableResult = clone(result)
    local at = clock()
    revisionSequence = revisionSequence + 1

    entry.state = "complete"
    entry.revisionID = revisionSequence
    entry.updatedAt = at
    entry.completedAt = at
    entry.expiresAt = at + FRESHNESS_SECONDS
    entry.revision = immutableRevision
    entry.result = immutableResult
    entry.pendingItemIDs = {}
    entry.reason = nil
    publishState(guid, entry)
    return true
end

---@param guid string?
---@param generation integer?
---@param reason string?
---@return boolean
function Cache.PublishUnavailable(guid, generation, reason)
    if not guid or not validGUID(guid) then
        return false
    end
    local entry = entries[guid]
    if not entry
        or entry.generation ~= generation
        or entry.state ~= "pending" then
        return false
    end

    entry.state = "unavailable"
    entry.updatedAt = clock()
    entry.completedAt = nil
    entry.expiresAt = nil
    entry.revision = nil
    entry.result = nil
    entry.pendingItemIDs = {}
    entry.reason = reason or "scan-unavailable"
    publishState(guid, entry)
    return true
end

---@param guid string?
---@param generation integer?
---@return boolean
function Cache.IsCurrentGeneration(guid, generation)
    if not guid or not validGUID(guid) then
        return false
    end
    local entry = entries[guid]
    return entry ~= nil and entry.generation == generation
end

---@param guid string?
---@return TacoTipExtrasCacheEntry?
function Cache.Get(guid)
    if not guid or not validGUID(guid) then
        return nil
    end
    local entry = entries[guid]
    if not entry then
        return nil
    end

    expireIfNeeded(guid, entry)
    touch(entry)
    return makeSnapshot(entry)
end

-- Zero-clone read-only view for internal addon readers (Tooltips, Frames,
-- Scanner). `entry.revision` and `entry.result` are already immutable clones
-- created on PublishComplete, so callers that never mutate them skip the ~100
-- table allocations per hover/inspect.
---@param guid string?
---@return TacoTipExtrasCacheEntry?
function Cache.Peek(guid)
    if not guid or not validGUID(guid) then
        return nil
    end
    local entry = entries[guid]
    if not entry then
        return nil
    end

    expireIfNeeded(guid, entry)
    touch(entry)
    return makeReadOnlyView(entry)
end

---@param guid string?
---@return TacoTipExtrasCacheEntry?
function Cache.PeekFresh(guid)
    local view = Cache.Peek(guid)
    if view and view.state == "complete" then
        return view
    end
    return nil
end

-- Zero-allocation metadata lookup for hot per-frame change gates (Tooltips.lua
-- OnUpdate poll on Mainline) and SeedFromInspectorCache scans. Returns scalars:
-- state, generation, revisionID, reason (all nil if missing).
---@param guid string?
---@return string? state, integer? generation, integer? revisionID, string? reason
function Cache.GetMeta(guid)
    if not guid or not validGUID(guid) then
        return nil, nil, nil, nil
    end
    local entry = entries[guid]
    if not entry then
        return nil, nil, nil, nil
    end
    expireIfNeeded(guid, entry)
    local revisionID = entry.state == "complete" and entry.revisionID or nil
    return entry.state, entry.generation or 0, revisionID, entry.reason
end

---@param guid string?
---@return TacoTipExtrasCacheEntry?
function Cache.GetFresh(guid)
    local snapshot = Cache.Get(guid)
    if snapshot and snapshot.state == "complete" then
        return snapshot
    end
    return nil
end

-- Re-evaluate every COMPLETE entry's stored revision and replace its result.
--
-- The level-70 gate is part of the SCORED result, not of the render, so a
-- settings change cannot be honoured by re-rendering what is already cached:
-- the cached result was computed under the old policy and would keep reading
-- the old verdict. The revision is the immutable INPUT, so re-running the
-- scorer over it is the honest way to answer the new setting -- no rescan, no
-- re-inspection, no new item data.
--
-- The evaluator is a function taking a revision and returning a new result.
-- Entries that are not complete, or whose revision is missing, are left
-- alone; an evaluator that raises leaves that entry alone too. Returns the
-- number of results replaced.
--
-- The access order is deliberately NOT touched: a settings change is not a
-- read, and moving the LRU order would evict an entry the user is looking at
-- for a reason that has nothing to do with freshness.
---@param evaluator fun(revision: table): table?
---@return integer
function Cache.ReevaluateAll(evaluator)
    if type(evaluator) ~= "function" then
        return 0
    end
    local replaced = 0
    local keys = {}
    for guid in pairs(entries) do
        keys[#keys + 1] = guid
    end
    for i = 1, #keys do
        local guid = keys[i]
        local entry = entries[guid]
        if entry and entry.state == "complete" and type(entry.revision) == "table" then
            -- Re-scoring changes the policy result, not the inspection's age.
            -- Expire first so an overdue entry leaves the complete set here
            -- rather than being renewed by a settings change.
            expireIfNeeded(guid, entry)
        end
        if entry and entry.state == "complete" and type(entry.revision) == "table" then
            local ok, result = pcall(evaluator, entry.revision)
            if ok and type(result) == "table" then
                revisionSequence = revisionSequence + 1
                entry.revisionID = revisionSequence
                entry.result = clone(result)
                entry.updatedAt = clock()
                replaced = replaced + 1
                notify(guid, entry)
            end
        end
    end
    return replaced
end

---@param listener fun(guid: string, snapshot: TacoTipExtrasCacheEntry?)
---@param readOnly boolean?
---@return boolean
function Cache.Subscribe(listener, readOnly)
    if type(listener) ~= "function" then
        return false
    end
    listeners[listener] = (readOnly == true) and "readonly" or "clone"
    return true
end

---@param listener fun(guid: string, snapshot: TacoTipExtrasCacheEntry?)
function Cache.Unsubscribe(listener)
    listeners[listener] = nil
end

-- Live entry count for the warm-seed saturation guard in Scanner.lua. The
-- counter already exists (entryCount is maintained at every insertion and
-- eviction); this is a read-only accessor over it, so it cannot drift.
---@return integer
function Cache.Count()
    return entryCount
end

-- Debug accessor for the listener fan-out counter above (read-only). Printed
-- by /ex debug (Core.lua) and read by the harness.
---@return { entryCount: integer, maxEntries: integer, listenerErrors: integer, lastListenerError: string? }
function Cache.GetDebugState()
    return {
        entryCount = entryCount,
        maxEntries = MAX_ENTRIES,
        listenerErrors = listenerErrors,
        lastListenerError = lastListenerError,
    }
end
