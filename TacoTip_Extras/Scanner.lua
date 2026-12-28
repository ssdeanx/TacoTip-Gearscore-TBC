local _, namespace = ...

if type(namespace) ~= "table"
    or type(namespace.Scoring) ~= "table"
    or type(namespace.Cache) ~= "table" then
    return
end

local Scoring = namespace.Scoring
local Cache = namespace.Cache
local Core = namespace.Core
local Scanner = {}
namespace.Scanner = Scanner

-- The number of gem positions an item link carries. Scoring owns that number
-- -- its link parser reads EXACTLY three gem fields -- and exports it, so the
-- bound has ONE source of truth instead of a second literal here. The
-- fallback is the same three: if Scoring's export were ever missing, the
-- bound would still be the parser's own count and not a second opinion.
local SOCKET_POSITIONS = Scoring.SOCKET_POSITIONS or 3

local REQUIRED_SLOTS = {
    1, 2, 3, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18,
}

-- Stage 4: the canonical slot order is inspectable (RankSync builds the
-- sparse slot=itemID run in this order; a parity check pins it against
-- RankDB.GEAR_SLOTS). The list itself is frozen -- the scorer input and the
-- session lifecycle are not retuned by gear sync.
Scanner.REQUIRED_SLOTS = REQUIRED_SLOTS

-- The socket capacity: where it comes from, and what it may not be.
--
-- It used to be the SUM of the stat table's EMPTY_SOCKET* values, read from
-- GetItemStats. Those key names are ENGINE-side: the FrameXML mirror
-- (/home/sam/wow-ui-source) has ZERO occurrences of "EMPTY_SOCKET" -- in any
-- case, on every branch -- so the mirror could neither confirm the names nor
-- say whether the values count socket SLOTS or socket EMPTIES. The only
-- evidence for them was the harness's own client mock, and the mock wrote a
-- FIXED "EMPTY_SOCKET1", "EMPTY_SOCKET2", "EMPTY_SOCKET3" triple for every
-- link. A fixed triple is not a socket count: it is the same three slots for
-- every item, so a one-socket item published TWO empty sockets where the
-- truth is zero, a sockless item published THREE where the truth is zero,
-- and the published Potential GS, Delta and Completion came out above what
-- the item justified.
--
-- The capacity now comes from the DOCUMENTED API, in the call shape Blizzard
-- itself uses:
--
--   origin/live:Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua:854
--     Name = "GetItemNumSockets", Type = "Function",
--     Arguments = { { Name = "itemInfo", Type = "ItemInfo", Nilable = false } },
--     Returns  = { { Name = "socketCount", Type = "number", Nilable = false } },
--   origin/forever: the same file at :876
--   origin/classic_era: the same file at :586 (and the same line on
--     origin/classic_anniversary and origin/classic_titan)
--
-- The generated docs name the argument "itemInfo" -- an opaque item handle --
-- and do not say how to build one from a link. Blizzard's own code answers
-- that: it passes the RAW ITEM LINK.
--
--   origin/live:Interface/AddOns/Blizzard_UIPanels_Game/Mainline/PaperDollFrame.lua:1728
--     self.SocketDisplay:SetItem(GetInventoryItemLink("player", self:GetID()));
--   :2766
--     function PaperDollItemSocketDisplayMixin:SetItem(item)
--   :2775
--     local numSockets = C_Item.GetItemNumSockets(item);
--
-- "item" there IS the link string GetInventoryItemLink returned, and it goes
-- straight into C_Item.GetItemNumSockets -- so the link IS the itemInfo
-- argument, and the add-on already holds that link (nativeLink).
--
-- The sibling API is C_Item.GetItemGemID(itemInfo, index)
-- (ItemDocumentation.lua:512 on origin/live, :534 on origin/forever, :321 on
-- origin/classic_era), indexed from ONE over the socket positions:
-- PaperDollFrame.lua:2777-2780 loops "for index, slot in ipairs(self.Slots)"
-- and reads "C_Item.GetItemGemID(item, index)". It is NOT used to publish a
-- number here: it answers for the item TEMPLATE, while the add-on's gems come
-- from the EQUIPPED item's link, so the link stays the cross-check.
--
-- The SCOPE GATE is unchanged. GetItemStats is a MAINLINE-FAMILY API
-- (documented on origin/live and origin/forever, and absent from the whole
-- Interface tree of classic_era, classic_anniversary and classic_titan), and
-- the socket path is still gated on it -- so Classic Era, TBC Anniversary and
-- Titanforge keep their shipped, documented degradation: the empty-socket
-- count, the completion percentage and the potential total are omitted rather
-- than guessed. C_Item.GetItemNumSockets is documented on the Classic
-- branches too, and the gate deliberately does NOT widen to it: widening it
-- would change published numbers on clients that cannot be tested before
-- publish.
local ITEM_CLASS_WEAPON = 2
local WEAPON_SUBCLASS_MAX = 20
local SCOPE_CAPABLE_WEAPON_SUBCLASSES = {
    [2] = true,
    [3] = true,
    [18] = true,
}

-- The scoring policy, from the settings owner.
--
-- The scorer takes the policy as an argument and used to get none: every
-- evaluation therefore ran under its own internal default (restricted to level
-- 70), which is why the three enhancement metrics were computed as BLOCKED for
-- every player on every client no matter what the Options checkbox said.
--
-- Core.lua loads before this file (TacoTip_Extras.toc), so the settings owner
-- is always present in game. The fallback below is the SHIPPED default
-- (restricted), stated explicitly rather than left to the scorer's own
-- internal default -- and it is a POLICY, not a nil policy, so the scorer
-- never sees the "no policy" case by accident.
local DEFAULT_ENHANCEMENT_POLICY = {
    restrictEnhancementMetricsToLevel70 = true,
}

local function enhancementPolicy()
    local core = namespace.Core
    if type(core) == "table" and type(core.GetEnhancementPolicy) == "function" then
        local ok, policy = pcall(core.GetEnhancementPolicy)
        if ok and type(policy) == "table" then
            return policy
        end
    end
    return {
        restrictEnhancementMetricsToLevel70 =
            DEFAULT_ENHANCEMENT_POLICY.restrictEnhancementMetricsToLevel70,
    }
end

local CLASS_IDS = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5,
    DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8, WARLOCK = 9, MONK = 10,
    DRUID = 11, DEMONHUNTER = 12, EVOKER = 13,
}
local generation = 0
local initialized = false
---@type table<integer, integer>
local pendingItems = {}
local localFallbackActive = false
local localFallbackAttempt = 0
local localFallbackGeneration = 0
local listeners = {}
local currentState = { status = "idle", generation = 0 }
---@type LibForeverInspector?
local inspector
local remoteGeneration = 0
---@class TacoTipExtrasRemoteContext
---@field guid string
---@field unit string?
---@field generation integer
---@field pendingItems table<integer, integer>
---@field itemRetryTimerActive boolean?
---@field itemRetryStep integer?
---@field startedAt number?
---@field createdAt number?
---@field lastActivityAt number?
---@field source string?
---@field sourceTag string?
---@field meta table?
---@field itemsRev number?
---@field capturedSlots table<integer, { rawItemID?: integer, nativeLink?: string }>?
---@field [string] any

---@type table<string, TacoTipExtrasRemoteContext>
local remoteContexts = {}
---@type table<string, integer>
local remoteItemRevs = {}
local remoteCacheSkips = 0
local remoteSeededCount = 0
local staleContextsPruned = 0
local lastLocalGearWrite = nil
local REMOTE_CONTEXT_TTL_MODERN = 5
local REMOTE_CONTEXT_TTL_CLASSIC = 8
local SEED_SLICE_LIMIT = 4
local ASYNC_CAPTURE_SLICE = 2
local ASYNC_CAPTURE_INTERVAL = 0.05
-- The async drain ticks at 20 Hz; carrying the stale-context prune on every
-- tick re-walks up to Cache.MAX_ENTRIES (128) contexts ~2560 times/s in a hub.
-- Gate that one call site to a bounded interval well under the shortest remote
-- TTL (5s modern / 8s classic), so eviction is late by at most this interval
-- while the per-second pairs() work drops by an order of magnitude. The
-- event-driven prune callers stay direct and keep their exact TTL/generation
-- semantics (and the OPT-4 pins) untouched.
local REMOTE_PRUNE_INTERVAL = 0.5
local lastRemotePruneAt = 0
---@type string[]
local asyncCaptureQueue = {}
local asyncQueueHead = 1
---@type table<string, boolean>
local asyncCaptureQueued = {}
local asyncCaptureScheduled = false
local asyncQueuedCount = 0
local asyncProcessedCount = 0
local asyncHoverPromotions = 0
local seedDirty = false
---@type table[]
local seedQueue = {}
local seedCursor = 1
local seedActive = false
local seededRecordGUIDs = {}
local seededGUIDCount = 0
local SEEDED_GUID_CAP = 256
local retryCooldownAt = {}
local RETRY_UNAVAILABLE_COOLDOWN = 4.0
local RETRY_COOLDOWN_CAP = 128

---@param guid string?
local function markSeededGUID(guid)
    if type(guid) ~= "string" or guid == "" then
        return
    end
    if not seededRecordGUIDs[guid] then
        if seededGUIDCount >= SEEDED_GUID_CAP then
            local target = math.floor(SEEDED_GUID_CAP / 2)
            for k in pairs(seededRecordGUIDs) do
                if seededGUIDCount <= target then
                    break
                end
                if not remoteContexts[k] then
                    seededRecordGUIDs[k] = nil
                    seededGUIDCount = seededGUIDCount - 1
                end
            end
            for k in pairs(seededRecordGUIDs) do
                if seededGUIDCount <= target then
                    break
                end
                seededRecordGUIDs[k] = nil
                seededGUIDCount = seededGUIDCount - 1
            end
        end
        seededRecordGUIDs[guid] = true
        seededGUIDCount = seededGUIDCount + 1
    end
end

---@param guid string?
local function clearSeededGUID(guid)
    if guid and seededRecordGUIDs[guid] then
        seededRecordGUIDs[guid] = nil
        seededGUIDCount = math.max(seededGUIDCount - 1, 0)
    end
end

---@return number
local function getRemoteContextTTL()
    local core = namespace.Core
    if type(core) == "table" then
        if (type(core.IsForeverClient) == "function" and core.IsForeverClient())
            or (type(core.IsRetailClient) == "function" and core.IsRetailClient()) then
            return REMOTE_CONTEXT_TTL_MODERN
        end
    end
    return REMOTE_CONTEXT_TTL_CLASSIC
end

---@param guid string?
local function clearQueuedAsync(guid)
    if guid then
        asyncCaptureQueued[guid] = nil
    end
end

---@return boolean
local function canScheduleAsyncTimer()
    local timer = rawget(_G, "C_Timer") --[[@as table?]]
    return type(timer) == "table" and type(timer.After) == "function"
end

---@return number
local function getScannerClock()
    local getTime = rawget(_G, "GetTime") --[[@as function?]]
    if type(getTime) == "function" then
        local ok, value = pcall(getTime)
        if ok and type(value) == "number" and value > 0 then
            return value
        end
    end
    return 0
end

---@param now number?
---@return integer
local function pruneStaleRemoteContexts(now)
    if next(remoteContexts) == nil then
        return 0
    end
    local current = now or getScannerClock()
    if current <= 0 then
        return 0
    end
    local ttl = getRemoteContextTTL()
    local removed = 0
    local toRemove
    for guid, ctx in pairs(remoteContexts) do
        local startedAt = type(ctx) == "table" and tonumber(ctx.startedAt) or nil
        local createdAt = type(ctx) == "table" and tonumber(ctx.createdAt) or nil
        -- Contexts sitting in the async capture queue have not started their active
        -- item-load window yet; grant them a 2x queue grace window before TTL fires.
        local anchor = (startedAt and startedAt > 0) and startedAt or createdAt
        local limit = (not startedAt and asyncCaptureQueued[guid]) and (ttl * 2) or ttl
        if not Cache.IsCurrentGeneration(guid, ctx and ctx.generation)
            or (anchor and anchor > 0 and (current - anchor) > limit) then
            toRemove = toRemove or {}
            toRemove[#toRemove + 1] = {
                guid = guid,
                generation = type(ctx) == "table" and ctx.generation or nil,
            }
        end
    end
    if toRemove then
        for i = 1, #toRemove do
            local entry = toRemove[i] --[[@as { guid: string, generation: integer? }]]
            remoteContexts[entry.guid] = nil
            remoteItemRevs[entry.guid] = nil
            clearQueuedAsync(entry.guid)
            if entry.generation then
                pcall(Cache.PublishUnavailable, entry.guid, entry.generation, "item-data-timeout")
            end
            staleContextsPruned = staleContextsPruned + 1
            removed = removed + 1
        end
    end
    return removed
end

-- Throttle wrapper used ONLY by the 20 Hz async drain. getScannerClock() is the
-- same clock the prune uses for TTL, so a skipped tick only defers eviction by
-- at most REMOTE_PRUNE_INTERVAL seconds and can never leave a context past the
-- point where the next drain would have pruned it anyway. The other two callers
-- (HandleInventoryReady, SeedFromInspectorCache) call pruneStaleRemoteContexts
-- directly: they are event-driven, not periodic, and the OPT-4 characterization
-- pins drive the prune through HandleInventoryReady at a stepped clock.
---@return integer
local function maybePruneStaleRemoteContexts()
    local now = getScannerClock()
    if now <= 0 or (now - lastRemotePruneAt) < REMOTE_PRUNE_INTERVAL then
        return 0
    end
    lastRemotePruneAt = now
    return pruneStaleRemoteContexts(now)
end

---@param value boolean|number|string|table?
---@return table
local function complete(value)
    return { status = "complete", value = value }
end

---@param status string
---@param reason string?
---@return table
local function blocked(status, reason)
    return { status = status, reason = reason }
end

---@param value TacoTipExtrasValue?
---@return boolean
local function isFiniteNumber(value)
    return type(value) == "number"
        and value == value
        and value ~= math.huge
        and value ~= -math.huge
end

---@param value TacoTipExtrasValue?
---@return boolean
local function isNonnegativeInteger(value)
    return isFiniteNumber(value) and (value --[[@as number]]) >= 0 and (value --[[@as number]]) % 1 == 0
end

---@param value TacoTipExtrasValue?
---@return boolean
local function isPositiveInteger(value)
    return isNonnegativeInteger(value) and (value --[[@as number]]) > 0
end

-- Listener fan-out failures (final hunter M-3).
--
-- The fan-out is pcall-guarded on purpose: a raising listener must not stop
-- the other listeners and must not abort the state transition that has
-- already been committed. But the guard made the failure INVISIBLE -- the
-- new state was already published when the listener raised, so the update was
-- lost with nothing said and nothing counted. Counted here with the last
-- message kept, and printed by /ex debug (Core.lua).
local listenerErrors = 0
local lastListenerError = nil

-- Capture failures (the remote capture path).
--
-- The capture runs INSIDE the library's INVENTORY_READY dispatch: the library
-- fires that event from its own INSPECT_READY handler and releases its
-- pending inspect slot only AFTER the callbacks have run. So a raise from the
-- capture path escapes into the library's dispatch, and the library's own
-- release is then skipped -- the queue stops issuing inspects and no unit
-- scores again until the client is reloaded.
--
-- The capture is therefore guarded, and the failure is COUNTED with its
-- message kept: a prevented raise that leaves no trace is exactly the
-- "silent failure" this repository forbids. Counted here, printed by
-- /ex debug (Core.lua).
local captureErrors = 0
local lastCaptureError = nil

---@param err TacoTipExtrasValue?
local function recordCaptureError(err)
    captureErrors = captureErrors + 1
    lastCaptureError = tostring(err)
end

---@param nextState table
local function transition(nextState)
    local pendingItemCount = 0
    for _ in pairs(pendingItems) do
        pendingItemCount = pendingItemCount + 1
    end
    nextState.pendingItemCount = pendingItemCount
    currentState = nextState
    for listener in pairs(listeners) do
        local ok, err = pcall(listener, nextState)
        if not ok then
            listenerErrors = listenerErrors + 1
            lastListenerError = tostring(err)
        end
    end
end

local EXTRAS_ITEM_WARM_COOLDOWN = 2.0
local extrasItemWarmAt = {}
local extrasItemWarmCount = 0

---@param itemID integer?
---@return boolean
local function requestLoadItemDataThrottled(itemID)
    if not itemID or type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    local sharedThrottle = rawget(_G, "TacoTip_RequestItemDataThrottled") --[[@as function?]]
    if type(sharedThrottle) == "function" then
        local okShared, sentShared = pcall(sharedThrottle, itemID)
        if okShared then
            return sentShared == true
        end
    end
    local rootTT = rawget(_G, "TacoTip") --[[@as table?]]
    if type(rootTT) == "table" and type(rootTT.RequestItemDataThrottled) == "function" then
        local okTT, sentTT = pcall(rootTT.RequestItemDataThrottled, itemID)
        if okTT then
            return sentTT == true
        end
    end
    if type(C_Item) ~= "table" or type(C_Item.RequestLoadItemDataByID) ~= "function" then
        return false
    end
    local now = 0
    local getTime = rawget(_G, "GetTime") --[[@as function?]]
    if type(getTime) == "function" then
        local okT, t = pcall(getTime)
        if okT and type(t) == "number" and not Core.IsSecretValue(t) then
            now = t
        end
    end
    if extrasItemWarmCount > 512 then
        for id, ts in pairs(extrasItemWarmAt) do
            if type(ts) ~= "number" or (now > 0 and (now - ts) >= EXTRAS_ITEM_WARM_COOLDOWN) then
                extrasItemWarmAt[id] = nil
                extrasItemWarmCount = math.max(extrasItemWarmCount - 1, 0)
            end
        end
    end
    local last = extrasItemWarmAt[itemID]
    if not last or (now > 0 and (now - last) >= EXTRAS_ITEM_WARM_COOLDOWN) then
        if last == nil then
            extrasItemWarmCount = extrasItemWarmCount + 1
        end
        extrasItemWarmAt[itemID] = now
        pcall(C_Item.RequestLoadItemDataByID, itemID)
        return true
    end
    return false
end

---@param itemID integer
---@param targetGeneration integer
---@param priorPending table<integer, integer>
---@param nextPending table<integer, integer>
local function requestItemData(
    itemID,
    targetGeneration,
    priorPending,
    nextPending
)
    if nextPending[itemID] == targetGeneration then
        return
    end
    nextPending[itemID] = targetGeneration
    if priorPending[itemID] == targetGeneration then
        return
    end

    requestLoadItemDataThrottled(itemID)
end

---@param v TacoTipExtrasValue?
---@secret-guard v is-secret
---@return boolean
local function isSecretValue(v)
    return Core.IsSecretValue(v)
end

-- ITEM_DATA_LOAD_RESULT / GET_ITEM_INFO_RECEIVED deliver `succeeded` as a
-- boolean payload that can be SECRET on restricted clients. Comparing it raw
-- raises, the boundary pcall swallows the error, and the item stays pending
-- forever. Classify to a plain true/false, or nil when the value cannot be
-- proven plain -- nil means "unknown", never "failed".
---@param v TacoTipExtrasValue?
---@return boolean?
---@secret-guard v is-secret
local function classifyLoadOutcome(v)
    if isSecretValue(v) or type(v) ~= "boolean" then
        return nil
    end
    if v == true then
        return true
    end
    return false
end

---@return string?, string?
local function capturePlayerIdentity()
    if type(UnitExists) ~= "function"
        or type(UnitIsPlayer) ~= "function"
        or type(UnitGUID) ~= "function" then
        return nil, "player-validation-failed"
    end

    local okE, exists = pcall(UnitExists, "player")
    local okP, isP = pcall(UnitIsPlayer, "player")
    if not okE or Core.IsSecretValue(exists) or exists ~= true
        or not okP or Core.IsSecretValue(isP) or isP ~= true then
        return nil, "player-validation-failed"
    end

    local okGUID, guid = pcall(UnitGUID, "player")
    -- Secret test BEFORE the empty-string comparison: `== ""` on a secret string
    -- is a comparison and raises. type() alone cannot tell them apart. UnitGUID's
    -- result is nilable and may be secret, so both are rejected first.
    if not okGUID or type(guid) ~= "string" or isSecretValue(guid) then
        return nil, "player-guid-unavailable"
    end
    if guid == "" then
        return nil, "player-guid-unavailable"
    end
    return guid
end

-- Stage-3 cheap-field capture helpers. Everything here is feature-detected
-- and pcall-guarded; anything unresolvable degrades to ""/0, never a raise.
-- Nothing is gated on client identity (repo rule, expansion §6.4.7).

local GUILD_NAME_MAX = 24

local RACE_FACTION_MAP = {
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

---@param val TacoTipExtrasValue?
---@return boolean
local function isUsablePlayerName(val)
    if isSecretValue(val) or type(val) ~= "string" then
        return false
    end
    local unk = rawget(_G, "UNKNOWNOBJECT") --[[@as string?]]
    if val == "" or val == "Unknown" or (type(unk) == "string" and val == unk) then
        return false
    end
    return true
end

---@param guid string?
---@return string?, string?, string?, string?
local function resolvePlayerInfoByGUID(guid)
    if isSecretValue(guid) or type(guid) ~= "string" or guid == "" then
        return nil, nil, nil, nil
    end
    local getByGUID = rawget(_G, "GetPlayerInfoByGUID") --[[@as function?]]
    if type(getByGUID) ~= "function" then
        return nil, nil, nil, nil
    end
    ---@type boolean, string?, string?, string?, string?, string?, string?, string?
    local ok, _, englishClass, _, englishRace, _, pName, pRealm = pcall(getByGUID, guid)
    if not ok then
        return nil, nil, nil, nil
    end
    local cleanClass = nil
    if not isSecretValue(englishClass) and type(englishClass) == "string" and englishClass ~= "" then
        cleanClass = englishClass
    end
    local cleanName = isUsablePlayerName(pName) and pName or nil
    ---@type string?
    local cleanRealm = nil
    if not isSecretValue(pRealm) and type(pRealm) == "string" and pRealm ~= "" then
        cleanRealm = pRealm
    end
    local derivedFaction = nil
    if not isSecretValue(englishRace) and type(englishRace) == "string" then
        derivedFaction = RACE_FACTION_MAP[englishRace]
    end
    return cleanClass, cleanName, cleanRealm, derivedFaction
end

-- Guild name for the scanned unit. The engine form is verified with "player"
-- on all five branches (PaperDollFrame.lua:95 classic family,
-- InstanceDifficulty.lua:219 forever / :216 live); the remote-unit form is
-- ASSUMED (no Blizzard call site passes a non-player unit) -- accept only a
-- non-empty string first return, else "". No roster lookup, no new event:
-- blank-until-next-scan is the specified degradation.
---@param unit string?
---@return string
local function captureGuildName(unit)
    local getGuild = rawget(_G, "GetGuildInfo") --[[@as function?]]
    if type(getGuild) ~= "function" or isSecretValue(unit) or type(unit) ~= "string" or unit == "" then
        return ""
    end
    local ok, guildName = pcall(getGuild, unit)
    if not ok or isSecretValue(guildName) or type(guildName) ~= "string" then
        return ""
    end
    -- Sanitize exactly like the store (strip ";" -- a ";" would shift the
    -- wire stride -- and controls), trim, hard-truncate to 24. A multibyte
    -- tail split here is repaired by ValidateRecord at ingest, which never
    -- cuts inside a UTF-8 sequence.
    local clean = guildName:gsub("[%c;]", ""):match("^%s*(.-)%s*$") or ""
    if #clean > GUILD_NAME_MAX then
        clean = clean:sub(1, GUILD_NAME_MAX)
    end
    return clean
end

-- Level from the already-read player cell. The -1 un-inspectable-unit case is
-- absorbed by the >= 1 test without branching on its meaning.
---@param levelCell table?
---@return integer
local function captureLevelNumber(levelCell)
    if not levelCell or type(levelCell) ~= "table" or levelCell.status ~= "complete" then
        return 0
    end
    if type(levelCell.value) == "number" and levelCell.value >= 1 then
        return math.floor(levelCell.value)
    end
    return 0
end

local isRetailClient

---@class TacoTipExtrasUnitCell
---@field status string
---@field value boolean|number|string|table?
---@field reason string?

---@class TacoTipExtrasUnitSlot
---@field state string
---@field effectiveItemLevel TacoTipExtrasUnitCell?
---@field scoringItemLevel TacoTipExtrasUnitCell?
---@field equipLoc TacoTipExtrasUnitCell?
---@field itemID TacoTipExtrasUnitCell?
---@field nativeLink TacoTipExtrasUnitCell?
---@field permanentEnchantID TacoTipExtrasUnitCell?
---@field gemIDs TacoTipExtrasUnitCell?
---@field [string] any

---@class TacoTipExtrasUnitRevision
---@field guid string?
---@field level TacoTipExtrasUnitCell?
---@field classToken TacoTipExtrasUnitCell?
---@field socketCapability TacoTipExtrasUnitCell?
---@field slots table<integer, TacoTipExtrasUnitSlot>?
---@field [string] any

---@param revision TacoTipExtrasUnitRevision?
---@return number
local function computeFallbackAverageItemLevel(revision)
    if not revision or type(revision) ~= "table" or type(revision.slots) ~= "table" then
        return 0
    end
    local total = 0
    local hasAny = false
    for _, slotID in ipairs(REQUIRED_SLOTS) do
        local slot = revision.slots[slotID]
        if type(slot) == "table" and slot.state == "occupied" then
            local cell = slot.effectiveItemLevel
            if not cell or type(cell) ~= "table" or cell.status ~= "complete" then
                cell = slot.scoringItemLevel
            end
            if cell and type(cell) == "table" and cell.status == "complete"
                    and type(cell.value) == "number" and isFiniteNumber(cell.value) and cell.value > 0 then
                total = total + cell.value
                hasAny = true
            end
        end
    end
    if not hasAny or total <= 0 then
        return 0
    end
    local mainHand = revision.slots[16]
    local offHand = revision.slots[17]
    if type(mainHand) == "table" and mainHand.state == "occupied"
            and type(mainHand.equipLoc) == "table" and mainHand.equipLoc.status == "complete"
            and mainHand.equipLoc.value == "INVTYPE_2HWEAPON"
            and type(offHand) == "table" and offHand.state == "confirmed-empty" then
        local cell = mainHand.effectiveItemLevel
        if not cell or type(cell) ~= "table" or cell.status ~= "complete" then
            cell = mainHand.scoringItemLevel
        end
        if cell and type(cell) == "table" and cell.status == "complete"
                and type(cell.value) == "number" and isFiniteNumber(cell.value) and cell.value > 0 then
            total = total + cell.value
        end
    end
    local slotCount = (type(isRetailClient) == "function" and isRetailClient()) and 16 or #REQUIRED_SLOTS
    return total / math.max(1, slotCount)
end

-- Retail/Forever wire rule: both PvP fields are 0, always -- never synced,
-- never rendered as inspected. The marker itself lives in Core
-- (`Core.UsesModernPvPSurface`), so the scanner and the leaderboard cannot
-- drift apart: identity decides the family and the rated-BG capability is only
-- the fallback. Keying it on that API alone made a classic client which exposes
-- the modern API as a stub look modern, and silently zeroed the honor rank.
local function modernRatedSurfacePresent()
    local core = namespace.Core
    if type(core) == "table"
        and type(core.UsesModernPvPSurface) == "function" then
        return core.UsesModernPvPSurface() == true
    end
    -- Unreachable in a normal load (Core precedes Scanner); keeps this file
    -- usable in isolation.
    local paperDoll = rawget(_G, "C_PaperDollInfo") --[[@as table?]]
    return type(paperDoll) == "table"
        and type(paperDoll.GetInspectRatedBGData) == "function"
end

-- PvP snapshot at scan-complete time. pvpRank is the Classic Era honor rank
-- number (lifetimeRank, 12th return of GetInspectHonorData) when honor data is
-- already present; arena is the best inspectable rating across brackets (team
-- path playerRating 7th return, teamless path rating 1st return) when honor
-- data is present. Never stalls the scan on INSPECT_HONOR_UPDATE -- a
-- follow-up scan fills it in.
-- A plain, non-secret, non-negative count or nil. type() is safe to call on
-- a secret and reports its real type, so the secrecy test must run before
-- any comparison or arithmetic touches the value.
---@param value TacoTipExtrasValue?
---@return integer?
local function plainCountNumber(value)
    if type(value) ~= "number" or isSecretValue(value) then
        return nil
    end
    if value ~= value or value < 0 then
        return nil
    end
    return math.floor(value)
end

---@param unit string?
---@return integer, integer, table?
local function capturePvPFields(unit)
    if modernRatedSurfacePresent() then
        return 0, 0, nil
    end
    -- Secrecy test before the empty-string comparison, like every sibling
    -- capture helper in this file: == on a secret string raises.
    if type(unit) ~= "string" or isSecretValue(unit) or unit == "" then
        return 0, 0, nil
    end
    local g = _G
    local hasHonor = rawget(g, "HasInspectHonorData") --[[@as function?]]
    if type(hasHonor) ~= "function" then
        return 0, 0
    end
    local okHas, present = pcall(hasHonor)
    -- Boolean test only after the secrecy test: a secret boolean raises.
    if not okHas or type(present) ~= "boolean" or isSecretValue(present) or not present then
        return 0, 0
    end
    local pvpRank, arena = 0, 0
    local stats = nil
    local getHonor = rawget(g, "GetInspectHonorData") --[[@as function?]]
    if type(getHonor) == "function" then
        local honorResults = { pcall(getHonor) }
        local lifetimeRank = plainCountNumber(honorResults[13])
        if honorResults[1] and lifetimeRank and lifetimeRank > 0 then
            pvpRank = lifetimeRank
        end
        -- v1.4.2 local-only dataset fields from the same documented return
        -- order (Blizzard InspectHonorFrame.lua): lastweekStanding is the
        -- 9th return, lifetimeHK the 10th, lifetimeDK the 11th. pcall
        -- results[1] is the ok flag, so they sit at indices 10/11/12.
        if honorResults[1] then
            local standing = plainCountNumber(honorResults[10])
            local lifetimeHK = plainCountNumber(honorResults[11])
            local lifetimeDK = plainCountNumber(honorResults[12])
            if standing ~= nil or lifetimeHK ~= nil or lifetimeDK ~= nil then
                stats = {
                    lastWeekStanding = standing,
                    honorKills = lifetimeHK,
                    dishonorableKills = lifetimeDK,
                }
            end
        end
    end
    local getSeason = rawget(g, "GetCurrentArenaSeasonUsesTeams") --[[@as function?]]
    local getTeam = rawget(g, "GetInspectArenaTeamData") --[[@as function?]]
    local getSolo = rawget(g, "GetInspectArenaData") --[[@as function?]]
    local useTeams = false
    if type(getTeam) == "function" then
        if type(getSeason) ~= "function" then
            useTeams = true
        else
            local okSeason, teams = pcall(getSeason)
            useTeams = okSeason and type(teams) == "boolean"
                and not isSecretValue(teams) and teams == true
        end
    end
    local best = 0
    if useTeams and type(getTeam) == "function" then
        for i = 1, 3 do
            local teamResults = { pcall(getTeam, i) }
            local playerRating = plainCountNumber(teamResults[8])
            if teamResults[1] and playerRating and playerRating > best then
                best = playerRating
            end
        end
    end
    if type(getSolo) == "function" then
        for i = 1, 3 do
            local soloResults = { pcall(getSolo, i) }
            local rating = plainCountNumber(soloResults[2])
            if soloResults[1] and rating and rating > best then
                best = rating
            end
        end
    end
    if best > 0 then
        arena = math.floor(best)
    end
    return pvpRank, arena, stats
end

-- v1.4.2: modern honor level (Forever/Retail UnitHonorLevel). The argument
-- is AllowedWhenUntainted and the return may be secret
-- (SecretWhenUnitIdentityRestricted), so both are secrecy-tested before the
-- value is used; a secret answer reads as "unknown" and captures nothing.
-- The API does not exist on the Classic family, where GetInspectHonorData
-- above supplies the honor dataset instead.
---@param unit string?
---@return integer?
local function captureHonorLevel(unit)
    if type(unit) ~= "string" or isSecretValue(unit) or unit == "" then
        return nil
    end
    local fn = rawget(_G, "UnitHonorLevel") --[[@as function?]]
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn, unit)
    if not ok then
        return nil
    end
    local level = plainCountNumber(value)
    if level == nil or level <= 0 then
        return nil
    end
    return level
end

-- The PvP-flag snapshot (UnitIsPVP) as 1/0, or nil when the client cannot
-- answer plainly. Same secrecy shape as UnitHonorLevel: secret argument
-- refused, secret boolean return rejected by the test before any use.
---@param unit string?
---@return integer?
local function capturePvPFlagged(unit)
    if type(unit) ~= "string" or isSecretValue(unit) or unit == "" then
        return nil
    end
    local fn = rawget(_G, "UnitIsPVP") --[[@as function?]]
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn, unit)
    if not ok or type(value) ~= "boolean" or isSecretValue(value) then
        return nil
    end
    return value and 1 or 0
end

---@param uNameFn (fun(unit: string): string?, string?)?
---@param unit string?
---@return string?
local function readFormattedUnitName(uNameFn, unit)
    if type(uNameFn) ~= "function" or not unit then
        return nil
    end
    local ok, n, second = pcall(uNameFn, unit)
    if not ok or type(n) ~= "string" or not isUsablePlayerName(n) then
        return nil
    end
    local regionalNames = false
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if type(regFn) == "function" then
        local okReg, isReg = pcall(regFn)
        regionalNames = (okReg and not isSecretValue(isReg) and isReg == true)
    end
    if regionalNames and not isSecretValue(second) and type(second) == "string" and second ~= "" then
        local consts = rawget(_G, "Constants") --[[@as table?]]
        local sepTbl = (type(consts) == "table" and consts.CharacterNameSeparatorConsts or nil) --[[@as table?]]
        local sep = (type(sepTbl) == "table" and type(sepTbl.CHARACTERNAME_SURNAME_SEPARATOR) == "string"
            and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR ~= "") and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR or " "
        if not n:find(sep, 1, true) and not n:find("-", 1, true) then
            return n .. sep .. second
        end
    end
    return n
end

---@param meta table?
---@param unit string?
---@param guid string?
local function snapshotRemoteMeta(meta, unit, guid)
    if type(meta) ~= "table" then
        return
    end
    local liveUnit = (type(unit) == "string" and not isSecretValue(unit) and unit ~= "" and unit ~= guid) and unit or nil
    local g = _G
    if liveUnit then
        local uNameFn = rawget(g, "UnitName") --[[@as function?]]
        local formatted = readFormattedUnitName(uNameFn, liveUnit)
        if formatted then
            meta.name = formatted
        end
        local uFacFn = rawget(g, "UnitFactionGroup") --[[@as function?]]
        if type(uFacFn) == "function" then
            local ok, f = pcall(uFacFn, liveUnit)
            if ok and not isSecretValue(f) and (f == "Alliance" or f == "Horde") then
                meta.faction = f
            end
        end
        local uClassFn = rawget(g, "UnitClass") --[[@as function?]]
        if type(uClassFn) == "function" then
            ---@type boolean, string?, string?
            local ok, _, token = pcall(uClassFn, liveUnit)
            if ok and not isSecretValue(token) and type(token) == "string" and token ~= "" then
                meta.classToken = token
            end
        end
        local uLevelFn = rawget(g, "UnitLevel") --[[@as function?]]
        if type(uLevelFn) == "function" then
            local ok, lvl = pcall(uLevelFn, liveUnit)
            if ok and not isSecretValue(lvl) and isNonnegativeInteger(lvl) and lvl > 0 then
                meta.level = lvl
            end
        end
        local gName = captureGuildName(liveUnit)
        if gName ~= "" then
            meta.guild = gName
        end
        local pRank, pArena, pStats = capturePvPFields(liveUnit)
        if pRank > 0 or meta.pvpRank == nil then
            meta.pvpRank = pRank
        end
        if pArena > 0 or meta.arena == nil then
            meta.arena = pArena
        end
        if type(pStats) == "table" then
            if (tonumber(pStats.honorKills) or 0) > 0 then
                meta.honorKills = pStats.honorKills
            end
            if (tonumber(pStats.dishonorableKills) or 0) > 0 then
                meta.dishonorableKills = pStats.dishonorableKills
            end
            if (tonumber(pStats.lastWeekStanding) or 0) > 0 then
                meta.lastWeekStanding = pStats.lastWeekStanding
            end
        end
        local honorLevel = captureHonorLevel(liveUnit)
        if honorLevel ~= nil then
            meta.honorLevel = honorLevel
        end
        local pvpFlagged = capturePvPFlagged(liveUnit)
        if pvpFlagged ~= nil then
            meta.pvpFlagged = pvpFlagged
        end
    end

    if inspector and type(inspector.GetUnitData) == "function" and type(guid) == "string" and not isSecretValue(guid) and guid ~= "" then
        local okData, cached = pcall(inspector.GetUnitData, inspector, guid)
        if okData and type(cached) == "table" then
            if not meta.name and isUsablePlayerName(cached.name) then
                meta.name = cached.name
            end
            if not meta.faction and not isSecretValue(cached.faction) and (cached.faction == "Alliance" or cached.faction == "Horde") then
                meta.faction = cached.faction
            end
            if not meta.classToken and not isSecretValue(cached.class) and type(cached.class) == "string" and cached.class ~= "" then
                meta.classToken = cached.class
            end
            if not meta.level and not isSecretValue(cached.level) and isNonnegativeInteger(cached.level) and cached.level and cached.level > 0 then
                meta.level = cached.level
            end
            if (not meta.guild or meta.guild == "") and not isSecretValue(cached.guild) and type(cached.guild) == "string" and cached.guild ~= "" then
                meta.guild = cached.guild
            end
        end
    end

    if (not meta.name or not meta.classToken or not meta.faction) and type(guid) == "string" and guid ~= "" then
        local gClass, gName, _, gFaction = resolvePlayerInfoByGUID(guid)
        if not meta.classToken and gClass then
            meta.classToken = gClass
        end
        if not meta.name and gName then
            meta.name = gName
        end
        if not meta.faction and gFaction then
            meta.faction = gFaction
        end
    end
end

---@param guid string?
---@param unit string?
---@param classToken (string|table)?
---@param result TacoTipExtrasEvalResult?
---@param sourceTag string?
---@param levelCell TacoTipExtrasUnitCell?
---@param meta table?
---@param revision TacoTipExtrasUnitRevision?
local function queueRankSync(guid, unit, classToken, result, sourceTag, levelCell, meta, revision)
    local rankSync = namespace.RankSync
    if type(rankSync) ~= "table" or type(rankSync.QueueInspectRecord) ~= "function" then
        return
    end
    if isSecretValue(guid) then
        return
    end
    if type(guid) ~= "string" or guid == "" then
        return
    end
    local gsMetric = type(result) == "table"
        and type(result.metrics) == "table"
        and result.metrics.gearScore
    local gsComplete = false
    ---@type number?
    local gs = nil
    if type(gsMetric) == "table" and gsMetric.status == "complete" then
        gsComplete = true
        gs = gsMetric.value --[[@as number?]]
    end
    if isSecretValue(gs) then
        return
    end

    local avgMetric = type(result) == "table"
        and type(result.metrics) == "table"
        and result.metrics.averageItemLevel
    local ilvl = 0
    if type(avgMetric) == "table" and avgMetric.status == "complete" and type(avgMetric.value) == "table" then
        local rawVal = (avgMetric.value.raw or avgMetric.value.display or 0) --[[@as number]]
        if isSecretValue(rawVal) then
            ilvl = 0
        else
            ilvl = rawVal
        end
    end
    if (type(ilvl) ~= "number" or ilvl <= 0) and type(revision) == "table" then
        ilvl = computeFallbackAverageItemLevel(revision)
    end

    -- Low-level / new characters (e.g. grey/white starter gear or missing slots)
    -- can score 0 in strict enhancement evaluation even with valid equipped gear.
    -- Query TacoTip's native TT_GS:GetScore(unit, false) for BOTH GearScore and iLvl
    -- fallback, and fall back to rounded iLvl when GS status is complete so new
    -- players are still recorded cleanly on the leaderboard.
    if gsComplete and ((type(gs) ~= "number" or gs <= 0) or (type(ilvl) ~= "number" or ilvl <= 0)) then
        local ttGSMod = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
        if type(ttGSMod) == "table" and type(ttGSMod.GetScore) == "function" then
            local targetArg = (type(unit) == "string" and not isSecretValue(unit) and unit ~= "" and unit ~= guid) and unit or guid
            local getScoreFn = ttGSMod.GetScore --[[@as function]]
            ---@type boolean, number?, number?
            local okGS, fallbackGS, fallbackILvl = pcall(getScoreFn, ttGSMod, targetArg, false)
            if okGS then
                if (type(gs) ~= "number" or gs <= 0)
                        and not isSecretValue(fallbackGS) and type(fallbackGS) == "number" and fallbackGS > 0 then
                    gs = math.floor(fallbackGS + 0.5)
                end
                if (type(ilvl) ~= "number" or ilvl <= 0)
                        and not isSecretValue(fallbackILvl) and type(fallbackILvl) == "number" and fallbackILvl > 0 then
                    ilvl = fallbackILvl
                end
            end
        end
        if (type(gs) ~= "number" or gs <= 0) and type(ilvl) == "number" and ilvl > 0 then
            gs = math.max(1, math.floor(ilvl + 0.5))
        end
    end

    if type(gs) ~= "number" then
        return
    end
    if gs <= 0 then
        return
    end

    local g = _G
    local liveUnit = (type(unit) == "string" and not isSecretValue(unit) and unit ~= "" and unit ~= guid) and unit or nil
    ---@type string?
    local pName
    local uName = rawget(g, "UnitName") --[[@as function?]]
    if type(uName) == "function" and liveUnit then
        local formatted = readFormattedUnitName(uName, liveUnit)
        if formatted then
            pName = formatted
        end
    end
    if not pName and type(meta) == "table" and isUsablePlayerName(meta.name) then
        pName = meta.name --[[@as string?]]
    end
    ---@type table?
    local inspCached = nil
    if inspector and type(inspector.GetUnitData) == "function" then
        local okData, cached = pcall(inspector.GetUnitData, inspector, guid)
        if okData and type(cached) == "table" then
            inspCached = cached --[[@as table]]
            if (not pName) and isUsablePlayerName(cached.name) then
                pName = cached.name --[[@as string?]]
            end
        end
    end
    local gClass, gName, _, gFaction = resolvePlayerInfoByGUID(guid)
    if not pName and gName then
        pName = gName
    end

    local pFaction = "Unknown"
    local uFaction = rawget(g, "UnitFactionGroup") --[[@as function?]]
    if type(uFaction) == "function" and liveUnit then
        local ok, f = pcall(uFaction, liveUnit)
        if ok and not isSecretValue(f) and (f == "Alliance" or f == "Horde") then
            pFaction = f --[[@as string]]
        end
    end
    if pFaction == "Unknown" and type(meta) == "table" and (meta.faction == "Alliance" or meta.faction == "Horde") then
        pFaction = meta.faction --[[@as string]]
    end
    if pFaction == "Unknown" and inspCached and not isSecretValue(inspCached.faction)
        and (inspCached.faction == "Alliance" or inspCached.faction == "Horde") then
        pFaction = inspCached.faction --[[@as string]]
    end
    if pFaction == "Unknown" and gFaction then
        pFaction = gFaction
    end

    local db = namespace.RankDB
    local existing = type(db) == "table" and type(db.GetRecord) == "function" and db.GetRecord(guid) or nil

    local cToken = ((type(classToken) == "table" and classToken.value)
        or (type(classToken) == "string" and classToken)
        or nil) --[[@as string?]]
    if (not cToken or cToken == "" or cToken == "UNKNOWN") and liveUnit then
        local uClass = rawget(g, "UnitClass") --[[@as function?]]
        if type(uClass) == "function" then
            ---@type boolean, TacoTipExtrasValue?, string?
            local okC, _, token = pcall(uClass, liveUnit)
            if okC and not isSecretValue(token) and type(token) == "string" and token ~= "" then
                cToken = token
            end
        end
    end
    if (not cToken or cToken == "" or cToken == "UNKNOWN") and type(meta) == "table"
            and not isSecretValue(meta.classToken) and type(meta.classToken) == "string" and meta.classToken ~= "" then
        cToken = meta.classToken --[[@as string]]
    end
    if (not cToken or cToken == "" or cToken == "UNKNOWN") and inspCached
            and not isSecretValue(inspCached.class) and type(inspCached.class) == "string" and inspCached.class ~= "" then
        cToken = inspCached.class --[[@as string]]
    end
    if (not cToken or cToken == "" or cToken == "UNKNOWN") and type(gClass) == "string" and gClass ~= "" then
        cToken = gClass
    end
    if (not cToken or cToken == "" or cToken == "UNKNOWN") and type(existing) == "table"
            and type(existing.class) == "string" and existing.class ~= "" and existing.class ~= "UNKNOWN" then
        cToken = existing.class
    end
    cToken = cToken or "UNKNOWN"

    -- The server clock, for the record's timestamp. pcall-guarded like every
    -- other client read in this file: this runs inside the library's
    -- INVENTORY_READY dispatch (remote capture) and inside the local scan
    -- (self capture), and an unguarded raise there escaped into the
    -- library's callback dispatch.
    local now = rawget(g, "GetServerTime") --[[@as function?]]
    local ts = 0
    if type(now) == "function" then
        ---@type boolean, number?
        local ok, value = pcall(now)
        if ok and type(value) == "number" then
            ts = value
        end
    end
    if sourceTag == "recent-restore"
        and type(meta) == "table"
        and type(meta.savedAt) == "number"
        and meta.savedAt > 0
        and (ts <= 0 or meta.savedAt <= ts) then
        ts = meta.savedAt --[[@as number]]
    end

    -- Stage-3 cheap-field capture (all feature-detected, all pcall-guarded;
    -- anything unresolvable degrades to ""/0, never a raise).
    -- Leaderboard records class-only (specName = "", specID = 0, specIcon = nil)
    -- to keep large 12k+ realm tables compact and consistent across clients.
    local guild = captureGuildName(liveUnit or unit)
    if guild == "" and type(meta) == "table" and type(meta.guild) == "string" and meta.guild ~= "" then
        guild = meta.guild --[[@as string]]
    end
    local level = captureLevelNumber(levelCell)
    if isSecretValue(level) then level = 0 end
    if level == 0 and type(meta) == "table" and type(meta.level) == "number" and meta.level > 0 then
        level = math.floor(meta.level)
    end
    local pvpRank, arena = 0, 0
    local honorLevel, honorKills, dishonorableKills, lastWeekStanding, pvpFlagged
    if liveUnit then
        local pStats
        pvpRank, arena, pStats = capturePvPFields(liveUnit)
        if type(pStats) == "table" then
            honorKills = tonumber(pStats.honorKills)
            dishonorableKills = tonumber(pStats.dishonorableKills)
            lastWeekStanding = tonumber(pStats.lastWeekStanding)
        end
        honorLevel = captureHonorLevel(liveUnit)
        pvpFlagged = capturePvPFlagged(liveUnit)
    elseif type(meta) == "table" then
        pvpRank = tonumber(meta.pvpRank) or 0
        arena = tonumber(meta.arena) or 0
        honorLevel = tonumber(meta.honorLevel)
        honorKills = tonumber(meta.honorKills)
        dishonorableKills = tonumber(meta.dishonorableKills)
        lastWeekStanding = tonumber(meta.lastWeekStanding)
        pvpFlagged = tonumber(meta.pvpFlagged)
    end

    if type(existing) == "table" then
        if not pName and isUsablePlayerName(existing.name) then
            pName = existing.name
        end
        if pFaction == "Unknown" and (existing.faction == "Alliance" or existing.faction == "Horde") then
            pFaction = existing.faction
        end
        if guild == "" and type(existing.guild) == "string" and existing.guild ~= "" then
            guild = existing.guild
        end
        if level == 0 and type(existing.level) == "number" and existing.level > 0 then
            level = existing.level
        end
        if (type(ilvl) ~= "number" or ilvl <= 0) and type(existing.ilvl) == "number" and existing.ilvl > 0
                and tonumber(existing.gs) == math.floor(gs + 0.5) then
            ilvl = existing.ilvl
        end
    end

    ---@type string?, integer?, string?
    local race, sex, guildRank
    if liveUnit then
        local uRace = rawget(g, "UnitRace") --[[@as function?]]
        if type(uRace) == "function" then
            ---@type boolean, TacoTipExtrasValue?, string?
            local okR, _, rEng = pcall(uRace, liveUnit)
            if okR and not isSecretValue(rEng) and type(rEng) == "string" and rEng ~= "" then
                race = rEng
            end
        end
        local uSex = rawget(g, "UnitSex") --[[@as function?]]
        if type(uSex) == "function" then
            local okS, sVal = pcall(uSex, liveUnit)
            if okS and not isSecretValue(sVal) and type(sVal) == "number" and (sVal == 2 or sVal == 3) then
                sex = sVal --[[@as integer]]
            end
        end
        local gInfo = rawget(g, "GetGuildInfo") --[[@as function?]]
        if type(gInfo) == "function" then
            ---@type boolean, TacoTipExtrasValue?, string?
            local okG, _, rankName = pcall(gInfo, liveUnit)
            if okG and not isSecretValue(rankName) and type(rankName) == "string" and rankName ~= "" then
                guildRank = rankName:gsub("[%c;]", ""):match("^%s*(.-)%s*$")
                if guildRank == "" then guildRank = nil end
            end
        end
    end

    ---@type number?, number?, number?
    local potGs, comp, baseGs
    ---@type string?, string?
    local enchSummary, gemsSummary
    ---@type integer?, integer[]?, boolean?
    local inspSpecID, talentPoints, talentPointsComplete
    ---@type integer?, integer[]?, integer?, LibForeverInspectorForeverTalentData?
    local achievements, talentPoints2, activeGroup, foreverTrees
    if type(result) == "table" and type(result.metrics) == "table" then
        local potMetric = result.metrics.potentialGS
        if type(potMetric) == "table" and potMetric.status == "complete"
                and not isSecretValue(potMetric.value) and type(potMetric.value) == "number" then
            local pRounded = math.floor(potMetric.value + 0.5)
            if pRounded > math.floor(gs + 0.5) then
                potGs = pRounded
            end
        end
        local compMetric = result.metrics.completion
        if type(compMetric) == "table" and compMetric.status == "complete"
                and type(compMetric.value) == "table"
                and not isSecretValue(compMetric.value.displayPercent)
                and type(compMetric.value.displayPercent) == "number" then
            comp = compMetric.value.displayPercent --[[@as number]]
        end
        local baseMetric = result.metrics.baseGS
        if type(baseMetric) == "table" and baseMetric.status == "complete"
                and not isSecretValue(baseMetric.value) and type(baseMetric.value) == "number" then
            baseGs = math.floor(baseMetric.value + 0.5)
        end
        -- Local-only web-app dataset extras (never on the R;2 wire): the
        -- inspected unit's SPEC_ID and its active-group talent points from the
        -- inspector cache -- the same source the tooltip uses. Only for a live
        -- inspected unit; reattribution from an already-published cache entry
        -- (HANDOFF/TALENTS_READY) reuses it. Absent tree cells read as 0,
        -- matching the library's own zero-filled talent tables.
        if inspector and type(inspector.GetUnitData) == "function" then
            -- Keyed on this record's GUID, the same key snapshotRemoteMeta
            -- and captureSlot use for the inspector cache. (meta carries no
            -- guid field, and there is no lookupUnit in this scope.)
            local okCached, cached = pcall(inspector.GetUnitData, inspector, guid)
            if okCached and type(cached) == "table" then
                -- Secrecy/nil tested with type() first: `~= nil` on a secret
                -- value raises before the secret test can run.
                if inspSpecID == nil and type(cached.specID) ~= "nil" and not isSecretValue(cached.specID) then
                    inspSpecID = cached.specID
                end
                if talentPoints == nil and type(cached.talentPoints) ~= "nil"
                        and not isSecretValue(cached.talentPoints) then
                    local group = type(cached.activeGroup) == "number" and cached.activeGroup or 1
                    -- Forever caches group 1 only; fall back to it rather
                    -- than dropping present points on a group mismatch.
                    local cells = cached.talentPoints[group] or cached.talentPoints[1]
                    -- Legacy flat-array shape {p1, p2, p3}: cells are numbers.
                    if type(cells) ~= "table" and type(cached.talentPoints[1]) == "number" then
                        cells = cached.talentPoints
                    end
                    if type(cells) == "table" then
                        talentPoints = {}
                        for idx = 1, 3 do
                            local cell = cells[idx]
                            talentPoints[idx] = (not isSecretValue(cell) and tonumber(cell)) or 0
                        end
                        talentPointsComplete = true
                    end
                end
                -- v1.4.4 Tier-1 local-only dataset (never on the R;2 wire):
                -- lifetime achievement points, the INACTIVE group's talent
                -- triple with its active group, and the Forever tree summary,
                -- all from the same inspector cache record above. Every scalar
                -- is plain-tested (secrecy first, then the finite-number check
                -- the slot cells use) before any comparison, floor or store;
                -- RankDB.ValidateRecord re-sanitizes at the storage door.
                if type(cached.achievements) == "number" and not isSecretValue(cached.achievements)
                        and isFiniteNumber(cached.achievements) and cached.achievements > 0 then
                    achievements = math.floor(cached.achievements)
                end
                local plainActiveGroup = 1
                if type(cached.activeGroup) == "number" and not isSecretValue(cached.activeGroup)
                        and isFiniteNumber(cached.activeGroup) then
                    local agFloored = math.floor(cached.activeGroup)
                    if agFloored == 1 or agFloored == 2 then
                        plainActiveGroup = agFloored
                    end
                end
                if talentPointsComplete then
                    activeGroup = plainActiveGroup
                end
                if type(cached.talentPoints) == "table" and not isSecretValue(cached.talentPoints) then
                    local inactiveGroup = (plainActiveGroup == 2) and 1 or 2
                    local cells2 = cached.talentPoints[inactiveGroup]
                    if type(cells2) == "table" and not isSecretValue(cells2) then
                        talentPoints2 = {}
                        for idx = 1, 3 do
                            local cell = cells2[idx]
                            talentPoints2[idx] = (not isSecretValue(cell) and tonumber(cell)) or 0
                        end
                    end
                end
                if type(cached.foreverTalents) == "table" and not isSecretValue(cached.foreverTalents) then
                    local ftEntries = cached.foreverTalents.entries
                    if type(ftEntries) == "table" and not isSecretValue(ftEntries) then
                        local cleanEntries = {}
                        for idx = 1, #ftEntries do
                            if #cleanEntries >= 2 then
                                break
                            end
                            local entry = ftEntries[idx]
                            if type(entry) == "table" and not isSecretValue(entry) then
                                local eIndex, p1, p2, p3 = entry.index, entry.p1, entry.p2, entry.p3
                                if type(eIndex) == "number" and not isSecretValue(eIndex)
                                        and isFiniteNumber(eIndex) and eIndex == math.floor(eIndex)
                                        and (math.floor(eIndex) == 1 or math.floor(eIndex) == 2)
                                        and type(p1) == "number" and not isSecretValue(p1)
                                        and isFiniteNumber(p1) and p1 >= 0 and math.floor(p1) <= 9999
                                        and type(p2) == "number" and not isSecretValue(p2)
                                        and isFiniteNumber(p2) and p2 >= 0 and math.floor(p2) <= 9999
                                        and type(p3) == "number" and not isSecretValue(p3)
                                        and isFiniteNumber(p3) and p3 >= 0 and math.floor(p3) <= 9999 then
                                    local cleanEntry = {
                                        index = math.floor(eIndex),
                                        p1 = math.floor(p1),
                                        p2 = math.floor(p2),
                                        p3 = math.floor(p3),
                                    }
                                    local eName = entry.name
                                    if type(eName) == "string" and not isSecretValue(eName) then
                                        eName = eName:gsub("[%c;]", ""):match("^%s*(.-)%s*$")
                                        if eName and eName ~= "" then
                                            cleanEntry.name = eName:sub(1, 32)
                                        end
                                    end
                                    local eIcon = entry.icon
                                    if type(eIcon) == "number" and not isSecretValue(eIcon)
                                            and isFiniteNumber(eIcon) and eIcon >= 0 then
                                        eIcon = tostring(math.floor(eIcon))
                                    end
                                    if type(eIcon) == "string" and not isSecretValue(eIcon) then
                                        local trimmedIcon =
                                            eIcon:gsub("[%c;]", ""):match("^%s*(.-)%s*$")
                                        if type(trimmedIcon) == "string" and trimmedIcon ~= "" then
                                            cleanEntry.icon = trimmedIcon:sub(1, 64)
                                        end
                                    end
                                    cleanEntries[#cleanEntries + 1] = cleanEntry
                                end
                            end
                        end
                        if #cleanEntries > 0 then
                            local ftActive = cached.foreverTalents.active
                            local cleanActive = cleanEntries[1].index
                            if type(ftActive) == "number" and not isSecretValue(ftActive)
                                    and isFiniteNumber(ftActive) and ftActive == math.floor(ftActive)
                                    and (math.floor(ftActive) == 1 or math.floor(ftActive) == 2) then
                                cleanActive = math.floor(ftActive)
                            end
                            foreverTrees = { active = cleanActive, entries = cleanEntries }
                        end
                    end
                end
            end
        end
    end
    if type(result) == "table" and type(result.items) == "table" then
        local eHave, eTot = 0, 0
        local revSlots = type(revision) == "table" and type(revision.slots) == "table" and revision.slots or nil
        for slotID, itemRes in pairs(result.items) do
            if type(itemRes) == "table" then
                local me = itemRes.missingEnchant --[[@as table?]]
                if type(me) == "table" and me.status == "complete" then
                    if me.value == true then
                        eTot = eTot + 1
                    else
                        local sCell = revSlots and revSlots[slotID]
                        local pe = type(sCell) == "table" and sCell.permanentEnchantID or nil
                        if type(pe) == "table" and pe.status == "complete"
                                and type(pe.value) == "number" and pe.value > 0 then
                            eTot = eTot + 1
                            eHave = eHave + 1
                        end
                    end
                end
            end
        end
        if eTot > 0 then enchSummary = eHave .. "/" .. eTot end
    end
    if type(revision) == "table" and type(revision.slots) == "table" then
        local gHave, gTot = 0, 0
        for _, sCell in pairs(revision.slots) do
            if type(sCell) == "table" then
                local sk = sCell.sockets --[[@as table?]]
                if type(sk) == "table" and sk.status == "complete" and type(sk.value) == "table" then
                    local cap = tonumber(sk.value.capacity) or 0
                    if cap > 0 then
                        gTot = gTot + cap
                        local gemIDs = sk.value.gemIDs --[[@as table?]]
                        if type(gemIDs) == "table" then
                            for idx = 1, cap do
                                local gid = tonumber(gemIDs[idx]) or 0
                                if gid > 0 then
                                    gHave = gHave + 1
                                end
                            end
                        end
                    end
                end
            end
        end
        if gTot > 0 then gemsSummary = gHave .. "/" .. gTot end
    end

    rankSync.QueueInspectRecord({
        guid = guid,
        name = pName or "Unknown",
        faction = pFaction,
        class = cToken,
        classID = CLASS_IDS[cToken] or (type(existing) == "table" and tonumber(existing.classID)) or 0,
        specName = "",
        specIcon = nil,
        specID = 0,
        clearSpec = true,
        guild = guild,
        level = level,
        pvpRank = pvpRank,
        arena = arena,
        honorLevel = honorLevel,
        honorKills = honorKills,
        dishonorableKills = dishonorableKills,
        lastWeekStanding = lastWeekStanding,
        pvpFlagged = pvpFlagged,
        gs = gs,
        ilvl = ilvl,
        timestamp = ts,
        race = race,
        sex = sex,
        guildRank = guildRank,
        potGs = potGs,
        baseGs = baseGs,
        inspSpecID = inspSpecID and inspSpecID ~= 0 and inspSpecID or nil,
        talentPoints = talentPointsComplete and talentPoints or nil,
        achievements = achievements,
        talentPoints2 = talentPoints2,
        activeGroup = activeGroup,
        foreverTrees = foreverTrees,
        comp = comp,
        ench = enchSummary,
        gems = gemsSummary,
        source = sourceTag or "inspect",
        skipBroadcast = type(meta) == "table" and meta.skipBroadcast == true or false,
        deferTooltipRefresh = type(meta) == "table" and meta.deferTooltipRefresh == true or false,
    })
end

-- The player's class and level, for the unit under scan.
--
-- Both reads are pcall-guarded, because this function runs INSIDE the
-- library's INVENTORY_READY dispatch: a raise here escapes into the
-- library's callback dispatch, and the library releases its pending inspect
-- slot only AFTER the callbacks have run -- so one unguarded client read
-- cost every add-on (including this one's) its scores until the client was
-- reloaded. Every other client call in this file already degrades instead of
-- raising; these two were the outliers.
--
-- A raising read degrades to the blocked cell the function already builds
-- for an unreadable value, so the scan still publishes a result -- with the
-- class or the level marked unavailable -- instead of dying.
---@param unit string
---@param guid string?
---@param meta table?
---@return table, table
local function capturePlayerCells(unit, guid, meta)
    local classToken
    if type(UnitClass) == "function" and not isSecretValue(unit) and type(unit) == "string" and unit ~= "" then
        local ok, _, token = pcall(UnitClass, unit)
        -- UnitClass's class token is ConditionalSecret under
        -- SecretWhenUnitIdentityRestricted, and UnitLevel is
        -- SecretWhenUnitNameIdentityRestricted. Both are read for an ARBITRARY
        -- inspected unit, so either can arrive secret. A secret must never enter
        -- this record: it is compared below (`classToken ~= ""`), and a
        -- comparison on a secret always raises; a secret number would then hit
        -- `value % 1` in Cache.lua -- arithmetic on a secret, which raises too --
        -- and would finally be written into the rank cache as a secret
        -- key/value, marking the table inaccessible. Reject at the capture so
        -- every downstream consumer only ever sees plain values.
        if ok and token and not isSecretValue(token) then
            classToken = token
        end
    end

    local level
    if type(UnitLevel) == "function" and not isSecretValue(unit) and type(unit) == "string" and unit ~= "" then
        local ok, value = pcall(UnitLevel, unit)
        if ok and value and not isSecretValue(value) then
            level = value
        end
    end

    if type(meta) == "table" then
        if not classToken and not isSecretValue(meta.classToken) and type(meta.classToken) == "string" and meta.classToken ~= "" then
            classToken = meta.classToken --[[@as string]]
        end
        if (not level or not isNonnegativeInteger(level) or level <= 0)
            and not isSecretValue(meta.level) and isNonnegativeInteger(meta.level) and meta.level > 0 then
            level = meta.level --[[@as integer]]
        end
    end

    if (not classToken or not level or (type(level) == "number" and level <= 0))
        and inspector and type(inspector.GetUnitData) == "function" then
        local lookupKey = (type(guid) == "string" and guid ~= "") and guid or unit
        local okData, cached = pcall(inspector.GetUnitData, inspector, lookupKey)
        if okData and type(cached) == "table" then
            if not classToken and cached.class and not isSecretValue(cached.class) then
                classToken = cached.class --[[@as string]]
            end
            if (not level or (type(level) == "number" and level <= 0))
                and cached.level and not isSecretValue(cached.level) then
                level = cached.level --[[@as integer]]
            end
        end
    end

    if not classToken and type(guid) == "string" and guid ~= "" then
        local gClass = resolvePlayerInfoByGUID(guid)
        if gClass then
            classToken = gClass
        end
    end
    if not classToken and type(guid) == "string" and guid ~= ""
            and namespace.RankDB and type(namespace.RankDB.GetRecord) == "function" then
        local okR, rec = pcall(namespace.RankDB.GetRecord, guid)
        if okR and rec and type(rec) == "table" and type(rec.class) == "string"
                and not isSecretValue(rec.class) and rec.class ~= "" and rec.class ~= "UNKNOWN" then
            classToken = rec.class
        end
    end

    if type(meta) == "table" then
        if type(classToken) == "string" and not isSecretValue(classToken) and classToken ~= "" then
            meta.classToken = classToken
        end
        if isNonnegativeInteger(level) and level > 0 then
            meta.level = level
        end
    end

    local classCell = blocked("unavailable", "player-class-unavailable")
    -- classToken is only ever assigned after an IsSecretValue() rejection above
    -- (UnitClass and the inspector cache both); re-assert it here so the
    -- emptiness comparison is never made on a secret.
    if type(classToken) == "string" and not isSecretValue(classToken) then
        if classToken ~= "" then
            classCell = complete(classToken)
        end
    end

    local levelCell = blocked("unavailable", "player-level-unavailable")
    if isNonnegativeInteger(level) then
        levelCell = complete(level)
    end
    return classCell, levelCell
end

-- Forever-gated SELF statistics + derived snapshot (v1.4.4, unreleased).
-- Statistics enumeration mirrors Camelot's StatisticsFrame
-- (Blizzard_Statistics/Camelot/StatisticsFrame.lua:112-131): categories
-- from GetStatisticsCategoryList(), per-category count from
-- GetCategoryNumAchievements(), rows from GetStatistic(category,
-- index) returning (value string, skip, statID), names from the 2nd
-- return of GetAchievementInfo(statID). Self-only by construction:
-- these legacy globals take no unit/other-character argument, so no
-- comparison API is ever touched. Derived reads mirror Camelot's
-- PaperDollFrameStats calls on the literal "player" token, each return
-- secret-tested BEFORE any compare/arithmetic/store (the
-- capturePlayerCells pattern above; type() is not a secrecy test).
-- Health/power are never read here.
local SELF_STAT_MAX_CATEGORIES = 64
local SELF_STAT_MAX_PER_CATEGORY = 512
local SELF_STAT_MAX_TOTAL = 600
local SELF_CAPTURE_INTERVAL_SECONDS = 10
local SELF_STATS_INTERVAL_SECONDS = 180
---@type table<number, string>
local cachedSelfStatNames = {}

---@param v TacoTipExtrasValue?
---@return boolean
local function selfPlainFiniteNumber(v)
    if type(v) ~= "number" or isSecretValue(v) then
        return false
    end
    return v == v and v ~= math.huge and v ~= -math.huge
end

-- Indexable-table guard for client-returned lists, same shape as
-- Tooltips.tooltipDataReadable (canaccesstable when present):
-- indexing a secret-flagged table raises before any test on the
-- result could run.
---@param t TacoTipExtrasValue?
---@return boolean
local function selfTableReadable(t)
    if type(t) ~= "table" or isSecretValue(t) then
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

-- Scanner-side name clean (controls/semicolon/markup stripped, trimmed,
-- 64-char cap with a UTF-8 tail repair); RankDB's display sanitizer
-- re-checks every name again at the store door.
---@param val TacoTipExtrasValue?
---@return string?
local function cleanSelfStatName(val)
    if isSecretValue(val) or type(val) ~= "string" then
        return nil
    end
    local s = (val:gsub("[%c;]", ""):gsub("|", ""):gsub("%%", "")) --[[@as string]]
    local trimmed = s:match("^%s*(.-)%s*$") --[[@as string?]]
    if not trimmed or trimmed == "" then
        return nil
    end
    s = trimmed --[[@as string]]
    if #s > 64 then
        s = s:sub(1, 64)
        while #s > 0 do
            local b = s:byte(#s) --[[@as integer]]
            if b >= 0x80 and b < 0xC0 then
                s = s:sub(1, #s - 1)
            else
                break
            end
        end
    end
    if s == "" then
        return nil
    end
    return s
end

local function captureSelfStatistics()
    local g = _G
    local getCategoryList = rawget(g, "GetStatisticsCategoryList") --[[@as function?]]
    local getCategoryNum = rawget(g, "GetCategoryNumAchievements") --[[@as function?]]
    local getStatistic = rawget(g, "GetStatistic") --[[@as function?]]
    local getAchievementInfo = rawget(g, "GetAchievementInfo") --[[@as function?]]
    if type(getCategoryList) ~= "function"
        or type(getCategoryNum) ~= "function"
        or type(getStatistic) ~= "function"
        or type(getAchievementInfo) ~= "function" then
        return nil, nil
    end
    local okList, categoryList = pcall(getCategoryList)
    if not okList or not selfTableReadable(categoryList) then
        return nil, nil
    end
    -- GetStatisticsCategoryList returns an index -> categoryID table
    -- (StatisticsFrame's BuildOrderedCategoryIDs walks it with next());
    -- collect under a pcall so a hostile list shape degrades to absent
    -- instead of raising, then walk in index order like Blizzard does.
    local ordered = {}
    local okCollect = pcall(function()
        for index, categoryID in pairs(categoryList --[[@as table<integer, integer>]]) do
            if type(index) == "number" and not isSecretValue(index)
                    and type(categoryID) == "number" and not isSecretValue(categoryID)
                    and categoryID == math.floor(categoryID) then
                ordered[#ordered + 1] = { index = index --[[@as integer]], id = categoryID --[[@as integer]] }
            end
        end
    end)
    if not okCollect then
        return nil, nil
    end
    ---@param a { index: integer, id: integer }
    ---@param b { index: integer, id: integer }
    ---@return boolean
    table.sort(ordered, function(a, b) return a.index < b.index end)

    local stats = {}
    local statNames = {}
    local totalSeen = 0
    for ci = 1, math.min(#ordered, SELF_STAT_MAX_CATEGORIES) do
        if totalSeen >= SELF_STAT_MAX_TOTAL then
            break
        end
        local categoryID = ordered[ci].id
        local okNum, numStats = pcall(getCategoryNum, categoryID)
        if okNum and selfPlainFiniteNumber(numStats) and numStats > 0 then
            local perCategory = math.min(math.floor(numStats), SELF_STAT_MAX_PER_CATEGORY)
            for statIndex = 1, perCategory do
                if totalSeen >= SELF_STAT_MAX_TOTAL then
                    break
                end
                ---@type boolean, TacoTipExtrasValue?, boolean?, (number|string)?
                local okStat, quantity, skipFlag, statID =
                    pcall(getStatistic, categoryID, statIndex)
                if okStat then
                    -- A secret skip boolean cannot be compared (== on a
                    -- secret raises); the secret test comes first and a
                    -- secret skip drops the entry untouched.
                    if not isSecretValue(skipFlag) and skipFlag ~= true then
                        -- Stat id: secret-test before tonumber/compare.
                        local idNum
                        if not isSecretValue(statID) then
                            if type(statID) == "number" and selfPlainFiniteNumber(statID) then
                                idNum = math.floor(statID)
                            elseif type(statID) == "string" then
                                local parsed = tonumber(statID)
                                if parsed and parsed == parsed
                                        and parsed ~= math.huge and parsed ~= -math.huge then
                                    idNum = math.floor(parsed)
                                end
                            end
                        end
                        if idNum and idNum >= 1 and idNum <= 999999 then
                            totalSeen = totalSeen + 1
                            -- Name first: kept even for text-valued stats.
                            if statNames[idNum] == nil then
                                local cachedName = cachedSelfStatNames[idNum]
                                if type(cachedName) == "string" then
                                    statNames[idNum] = cachedName
                                elseif cachedName == nil then
                                    ---@type boolean, TacoTipExtrasValue?, string?
                                    local okInfo, _, statName =
                                        pcall(getAchievementInfo, idNum)
                                    if okInfo then
                                        local cleanName = cleanSelfStatName(statName)
                                        if cleanName then
                                            cachedSelfStatNames[idNum] = cleanName
                                            statNames[idNum] = cleanName
                                        end
                                    end
                                end
                            end
                            -- Secret quantity is dropped, never stored
                            -- as 0; text values (non-numeric once commas
                            -- and spaces are stripped) keep the name but
                            -- get no numeric entry.
                            if not isSecretValue(quantity) then
                                ---@type number?
                                local qn
                                if selfPlainFiniteNumber(quantity) then
                                    qn = quantity --[[@as number]]
                                elseif type(quantity) == "string" then
                                    -- Separate local: gsub's substitution
                                    -- count must not expand into tonumber's
                                    -- base argument.
                                    local stripped = quantity:gsub("[,%s]", "")
                                    qn = tonumber(stripped)
                                end
                                if qn and qn == qn and qn ~= math.huge
                                        and qn ~= -math.huge and qn >= 0 then
                                    stats[idNum] = math.floor(qn)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if next(stats) == nil and next(statNames) == nil then
        return nil, nil
    end
    return stats, statNames
end

local function captureSelfDerived()
    local g = _G
    -- Pre-check only, never the sole guard: when the client says unit
    -- stats must be secret, the whole derived snapshot is withheld
    -- (statistics capture above is unaffected -- its applicability to
    -- the legacy GetStatistic globals is unknown, hence belt and
    -- braces there). Every return below is still secret-tested.
    local secrets = rawget(g, "C_Secrets") --[[@as table?]]
    if type(secrets) == "table"
        and type(secrets.ShouldUnitStatsBeSecret) == "function" then
        local okSecret, statsSecret = pcall(secrets.ShouldUnitStatsBeSecret)
        if okSecret and type(statsSecret) == "boolean"
                and not isSecretValue(statsSecret) and statsSecret then
            return nil
        end
    end

    local derived = {}

    -- Attributes: UnitStat("player", 1..5), effective = 2nd return
    -- (strength, agility, stamina, intellect, spirit).
    local unitStat = rawget(g, "UnitStat") --[[@as function?]]
    if type(unitStat) == "function" then
        local attrFields = { "str", "agi", "sta", "int", "spi" }
        for i = 1, 5 do
            ---@type boolean, number?, number?
            local ok, _, effective = pcall(unitStat, "player", i)
            if ok and selfPlainFiniteNumber(effective) then
                derived[attrFields[i]] = effective
            end
        end
    end

    -- Attack power: UnitAttackPower/UnitRangedAttackPower return
    -- (base, posBuff, negBuff); the stored snapshot is base + posBuff,
    -- both plain-tested before the addition.
    ---@param field string
    ---@param fnName string
    local function captureAttackPower(field, fnName)
        local fn = rawget(g, fnName) --[[@as function?]]
        if type(fn) ~= "function" then
            return
        end
        ---@type boolean, number?, number?, number?
        local ok, base, posBuff, negBuff = pcall(fn, "player")
        if ok and selfPlainFiniteNumber(base) and selfPlainFiniteNumber(posBuff) then
            ---@cast base number
            ---@cast posBuff number
            local neg = (selfPlainFiniteNumber(negBuff) and negBuff or 0) --[[@as number]]
            derived[field] = math.max(0, base + posBuff + neg)
        end
    end
    captureAttackPower("attackPower", "UnitAttackPower")
    captureAttackPower("rangedAttackPower", "UnitRangedAttackPower")

    -- Armor: UnitArmor("player") 2nd return is the effective armor
    -- (PaperDollFrameStats.lua:487 baseline, effective, armor, bonus).
    local unitArmor = rawget(g, "UnitArmor") --[[@as function?]]
    if type(unitArmor) == "function" then
        ---@type boolean, number?, number?
        local ok, _, effectiveArmor = pcall(unitArmor, "player")
        if ok and selfPlainFiniteNumber(effectiveArmor) then
            derived.armor = effectiveArmor
        end
    end

    -- Defense: UnitDefenseSkill("player") returns (base, modifier);
    -- stored as base + modifier (PaperDollFrameStats.lua:53).
    local unitDefenseSkill = rawget(g, "UnitDefenseSkill") --[[@as function?]]
    if type(unitDefenseSkill) == "function" then
        ---@type boolean, number?, number?
        local ok, baseSkill, modifier = pcall(unitDefenseSkill, "player")
        if ok and selfPlainFiniteNumber(baseSkill)
                and selfPlainFiniteNumber(modifier) then
            ---@cast baseSkill number
            ---@cast modifier number
            derived.defense = baseSkill + modifier
        end
    end

    -- Spell damage/healing/penetration.
    local getSpellBonusDamage = rawget(g, "GetSpellBonusDamage") --[[@as function?]]
    if type(getSpellBonusDamage) == "function" then
        ---@type number?, number?
        local minSP, maxSP
        for school = 2, 7 do
            ---@type boolean, number?, number?
            local ok, val, val2 = pcall(getSpellBonusDamage, school)
            if ok then
                if selfPlainFiniteNumber(val) then
                    ---@cast val number
                    if not minSP then minSP = val elseif val < minSP then minSP = val end
                    if not maxSP then maxSP = val elseif val > maxSP then maxSP = val end
                end
                if school == 2 and selfPlainFiniteNumber(val2) then
                    ---@cast val2 number
                    if not minSP then minSP = val2 elseif val2 < minSP then minSP = val2 end
                    if not maxSP then maxSP = val2 elseif val2 > maxSP then maxSP = val2 end
                end
            end
        end
        if minSP ~= nil then
            derived.spellPowerMin = minSP
        end
        if maxSP ~= nil then
            derived.spellPowerMax = maxSP
        end
    end
    local getSpellBonusHealing = rawget(g, "GetSpellBonusHealing") --[[@as function?]]
    if type(getSpellBonusHealing) == "function" then
        local ok, healing = pcall(getSpellBonusHealing)
        if ok and selfPlainFiniteNumber(healing) then
            derived.spellHealing = healing
        end
    end
    local getSpellPenetration = rawget(g, "GetSpellPenetration") --[[@as function?]]
    if type(getSpellPenetration) == "function" then
        local ok, pen = pcall(getSpellPenetration)
        if ok and selfPlainFiniteNumber(pen) then
            derived.spellPen = pen
        end
    end

    -- Resistances: effective = 2nd return of UnitResistance. School
    -- order follows Camelot CharacterFrame.lua:76-82
    -- RESISTANCE_STAT_ENTRIES (Arcane, Fire, Frost, Nature, Shadow);
    -- the damageClass argument is the Enum.Damageclass value
    -- (DamageConstantsDocumentation.lua:47-53: Fire 2, Nature 3,
    -- Frost 4, Shadow 5, Arcane 6), resolved from _G.Enum at call
    -- time with those literals as the fallback.
    local unitResistance = rawget(g, "UnitResistance") --[[@as function?]]
    if type(unitResistance) == "function" then
        local enumRoot = rawget(g, "Enum") --[[@as table?]]
        local enumDamageclass = (type(enumRoot) == "table" and enumRoot.Damageclass or nil) --[[@as table?]]
        if type(enumDamageclass) ~= "table" then
            enumDamageclass = nil
        end
        local resistanceSchools = {
            { field = "resArcane", enumName = "Arcane", fallback = 6 },
            { field = "resFire", enumName = "Fire", fallback = 2 },
            { field = "resFrost", enumName = "Frost", fallback = 4 },
            { field = "resNature", enumName = "Nature", fallback = 3 },
            { field = "resShadow", enumName = "Shadow", fallback = 5 },
        }
        for _, school in ipairs(resistanceSchools) do
            local damageClass = school.fallback
            if enumDamageclass then
                local enumValue = enumDamageclass[school.enumName] --[[@as number?]]
                if type(enumValue) == "number" and not isSecretValue(enumValue) then
                    damageClass = enumValue
                end
            end
            ---@type boolean, number|string?, number?, number?
            local ok, _, realResistance, effectiveResistance =
                pcall(unitResistance, "player", damageClass)
            if ok then
                local chosenRes = (type(effectiveResistance) == "nil") and realResistance or effectiveResistance
                if selfPlainFiniteNumber(chosenRes) then
                    derived[school.field] = chosenRes
                end
            end
        end
    end

    local getUnitSpeed = rawget(g, "GetUnitSpeed") --[[@as function?]]
    if type(getUnitSpeed) == "function" then
        -- Documented returns (UnitDocumentation.lua): currentSpeed, runSpeed,
        -- flightSpeed, swimSpeed -- none nilable. moveSpeed has always meant
        -- the FIRST return (the unit's actual current speed); runSpeed is a
        -- different quantity (ground run speed) and must not replace it. An
        -- older mock shaped as a single return still lands in `speed`.
        local ok, speed = pcall(getUnitSpeed, "player")
        if ok and selfPlainFiniteNumber(speed) then
            derived.moveSpeed = speed
        end
    end

    -- Combat ratings: player-only GetCombatRatingBonus(_G CR_*
    -- constant), constants read at call time; a missing constant or
    -- API skips only that rating. Stored rounded to 2dp (RankDB
    -- re-rounds and bounds at the store door).
    local getCombatRatingBonus = rawget(g, "GetCombatRatingBonus") --[[@as function?]]
    if type(getCombatRatingBonus) == "function" then
        local ratingFields = {
            { field = "hitMelee", constant = "CR_HIT_MELEE" },
            { field = "hitSpell", constant = "CR_HIT_SPELL" },
            { field = "critMelee", constant = "CR_CRIT_MELEE" },
            { field = "critRanged", constant = "CR_CRIT_RANGED" },
            { field = "critSpell", constant = "CR_CRIT_SPELL" },
            { field = "hasteMelee", constant = "CR_HASTE_MELEE" },
            { field = "hasteRanged", constant = "CR_HASTE_RANGED" },
            { field = "hasteSpell", constant = "CR_HASTE_SPELL" },
            { field = "expertise", constant = "CR_EXPERTISE" },
            { field = "armorPen", constant = "CR_ARMOR_PENETRATION" },
        }
        for _, rating in ipairs(ratingFields) do
            local ratingConstant = rawget(g, rating.constant) --[[@as number?]]
            if type(ratingConstant) == "number"
                    and not isSecretValue(ratingConstant) then
                local ok, bonus = pcall(getCombatRatingBonus, ratingConstant)
                if ok and selfPlainFiniteNumber(bonus) then
                    derived[rating.field] = math.floor(bonus * 100 + 0.5) / 100
                end
            end
        end
    end

    if next(derived) == nil then
        return nil
    end
    return derived
end

local function selfServerTime()
    local getServerTime = rawget(_G, "GetServerTime") --[[@as function?]]
    if type(getServerTime) == "function" then
        local ok, t = pcall(getServerTime)
        if ok and selfPlainFiniteNumber(t) and t > 0 then
            return math.floor(t)
        end
    end
    return 0
end

local lastSelfCaptureAt = nil
local lastSelfStatsAt = nil
local selfCaptureDirty = false
local selfCaptureDirtyMode = "full"
local selfCapturePending = false
local selfCaptureGeneration = 0

---@return number?
local function selfProfileClock()
    local getTime = rawget(_G, "GetTime") --[[@as function?]]
    if type(getTime) ~= "function" then
        return nil
    end
    ---@type boolean, number?
    local ok, t = pcall(getTime)
    if not ok or not selfPlainFiniteNumber(t) then
        return nil
    end
    return t --[[@as number]]
end

---@param mode ("derived"|"stats"|"full")?
---@return boolean
local function captureSelfProfile(mode)
    if not Core.IsForeverClient() then
        return false
    end
    if type(_G.InCombatLockdown) == "function" then
        local okC, inCombat = pcall(_G.InCombatLockdown)
        if okC and inCombat == true then
            local reqMode = (mode == "derived" or mode == "stats" or mode == "full") and mode or "full"
            selfCaptureDirty = true
            if reqMode == "full" or (reqMode == "stats" and selfCaptureDirtyMode ~= "full") then
                selfCaptureDirtyMode = reqMode
            end
            return false
        end
    end
    -- Same self-identity path the local scan uses: UnitExists/
    -- UnitIsPlayer/UnitGUID on "player", secret-rejected to a plain
    -- string before any comparison.
    local guid = capturePlayerIdentity()
    if not guid then
        return false
    end
    local rankDB = namespace.RankDB
    if type(rankDB) ~= "table"
        or type(rankDB.StoreSelfProfile) ~= "function" then
        return false
    end
    local now = selfProfileClock() --[[@as number?]]
    local needStats = (mode == nil or mode == "full")
        or (lastSelfStatsAt == nil)
        or (now ~= nil and (now - (lastSelfStatsAt --[[@as number]])) >= SELF_STATS_INTERVAL_SECONDS)
    local stats, statNames
    if needStats then
        stats, statNames = captureSelfStatistics()
        if now ~= nil then
            lastSelfStatsAt = now --[[@as number]]
        end
    end
    local derived = captureSelfDerived()
    if needStats and stats == nil and statNames == nil and derived == nil then
        return false
    end
    if not needStats and derived == nil then
        return false
    end
    -- A nil realm resolves through RankDB's getRealmKey (the
    -- TouchRealmMeta helper), so the realm key has exactly one
    -- derivation.
    local ok, stored = pcall(rankDB.StoreSelfProfile, nil, guid, {
        t = selfServerTime(),
        stats = stats,
        statNames = statNames,
        preserveExistingStats = (not needStats) and true or nil,
        derived = derived,
    })
    return ok and stored == true
end

---@param mode ("derived"|"stats"|"full")?
---@return boolean
function Scanner.CaptureSelfProfile(mode)
    local ok, result = pcall(captureSelfProfile, mode)
    return ok and result == true
end

-- Throttled self-capture flush (10s floor for derived, 60s floor for 600-stat
-- enumeration): statistics and derived events can arrive in bursts, and a
-- full enumeration costs hundreds of client calls. Shape mirrors Tooltips'
-- binding-refresh debounce: capture immediately once the window has passed,
-- otherwise mark dirty and schedule ONE C_Timer.After for the remaining
-- window, generation-token invalidated so a stale fire can never capture twice.
---@param mode ("derived"|"stats"|"full")?
---@return boolean
local function flushSelfCapture(mode)
    selfCapturePending = false
    selfCaptureDirty = false
    selfCaptureDirtyMode = "derived"
    local captured = Scanner.CaptureSelfProfile(mode)
    local now = selfProfileClock() --[[@as number?]]
    if now ~= nil then
        lastSelfCaptureAt = now --[[@as number]]
    end
    return captured
end

---@param mode ("derived"|"stats"|"full")?
---@return boolean
function Scanner.RequestSelfProfileCapture(mode)
    if not Core.IsForeverClient() then
        return false
    end
    if type(_G.InCombatLockdown) == "function" then
        local okC, inCombat = pcall(_G.InCombatLockdown)
        if okC and inCombat == true then
            local reqMode = (mode == "derived" or mode == "stats" or mode == "full") and mode or "full"
            selfCaptureDirty = true
            if reqMode == "full" or (reqMode == "stats" and selfCaptureDirtyMode ~= "full") then
                selfCaptureDirtyMode = reqMode
            end
            return false
        end
    end
    local reqMode = (mode == "derived" or mode == "stats" or mode == "full") and mode or "full"
    local now = selfProfileClock() --[[@as number?]]
    if now == nil then
        return flushSelfCapture(reqMode)
    end
    if reqMode == "stats" and lastSelfStatsAt ~= nil
        and (now - (lastSelfStatsAt --[[@as number]])) < SELF_STATS_INTERVAL_SECONDS then
        return true
    end
    if lastSelfCaptureAt == nil
        or now - (lastSelfCaptureAt --[[@as number]]) >= SELF_CAPTURE_INTERVAL_SECONDS then
        selfCaptureGeneration = selfCaptureGeneration + 1
        return flushSelfCapture(reqMode)
    end
    selfCaptureDirty = true
    if reqMode == "full" or (reqMode == "stats" and selfCaptureDirtyMode ~= "full") then
        selfCaptureDirtyMode = reqMode
    end
    if selfCapturePending then
        return true
    end
    local timers = rawget(_G, "C_Timer") --[[@as table?]]
    if not timers or type(timers) ~= "table" or type(timers.After) ~= "function" then
        return flushSelfCapture(selfCaptureDirtyMode)
    end
    local remaining = SELF_CAPTURE_INTERVAL_SECONDS - (now - (lastSelfCaptureAt --[[@as number]]))
    if remaining < 0 then
        remaining = 0
    end
    selfCaptureGeneration = selfCaptureGeneration + 1
    local captureGen = selfCaptureGeneration
    selfCapturePending = true
    local ok = pcall(timers.After, remaining, function()
        if captureGen ~= selfCaptureGeneration
            or not selfCapturePending or not selfCaptureDirty then
            return
        end
        flushSelfCapture(selfCaptureDirtyMode)
    end)
    if not ok then
        selfCapturePending = false
        return flushSelfCapture(selfCaptureDirtyMode)
    end
    return true
end

---@return boolean
function Scanner.FlushDirtySelfProfile()
    if not selfCaptureDirty or not Core.IsForeverClient() then
        return false
    end
    return Scanner.RequestSelfProfileCapture(selfCaptureDirtyMode)
end

local function captureTemporaryEffects()
    local unavailable = blocked("unavailable", "temporary-weapon-state-unavailable")
    ---@type function?
    local getWeaponEnchantInfo = rawget(_G, "GetWeaponEnchantInfo") --[[@as function?]]
    if type(getWeaponEnchantInfo) ~= "function" then
        local cItem = rawget(_G, "C_Item") --[[@as table?]]
        if type(cItem) == "table" and type(cItem.GetWeaponEnchantInfo) == "function" then
            getWeaponEnchantInfo = cItem.GetWeaponEnchantInfo --[[@as function]]
        end
    end
    if type(getWeaponEnchantInfo) ~= "function" then
        return unavailable, unavailable
    end

    ---@type boolean, boolean?, number?, number?, number?, boolean?
    local ok, mainHas, _, _, _, offHas =
        pcall(getWeaponEnchantInfo)
    if not ok then
        return unavailable, unavailable
    end

    local mainCell = unavailable
    local offCell = unavailable
    if type(mainHas) == "boolean" then
        mainCell = complete(mainHas)
    end
    if type(offHas) == "boolean" then
        offCell = complete(offHas)
    end
    return mainCell, offCell
end

local function clientHasSockets()
    local core = namespace.Core
    if type(core) == "table" and type(core.ClientHasSockets) == "function" then
        local ok, val = pcall(core.ClientHasSockets)
        if ok and type(val) == "boolean" then
            return val
        end
    end
    local libStub = rawget(_G, "LibStub") --[[@as function?]]
    if libStub then
        local okLib, ci = pcall(libStub, "LibForeverInspector", true)
        if okLib and type(ci) == "table" then
            if (type(ci.IsForever) == "function" and ci:IsForever() == true)
                or (type(ci.IsClassic) == "function" and ci:IsClassic() == true) then
                return false
            end
            if (type(ci.IsTBC) == "function" and ci:IsTBC() == true)
                or (type(ci.IsWotlk) == "function" and ci:IsWotlk() == true)
                or (type(ci.IsRetail) == "function" and ci:IsRetail() == true) then
                return true
            end
        end
    end
    if type(_G.GetBuildInfo) == "function" then
        local _, _, _, ret4 = _G.GetBuildInfo()
        local iface = (type(ret4) == "number" and ret4) or 0
        if iface >= 16000 and iface < 20000 then
            return false
        elseif iface >= 20000 and iface < 40000 then
            return true
        elseif iface >= 100000 then
            return true
        elseif iface >= 10000 and iface < 16000 then
            return false
        end
    end
    return false
end

isRetailClient = function()
    local core = namespace.Core
    if type(core) == "table" and type(core.IsRetailClient) == "function" then
        local ok, val = pcall(core.IsRetailClient)
        if ok and type(val) == "boolean" then
            return val
        end
    end
    local adapter = namespace.TacoTipAdapter
    if type(adapter) == "table" and type(adapter.GetInspector) == "function" then
        local ok, insp = pcall(adapter.GetInspector)
        if ok and insp and type(insp) == "table" and type(insp.IsRetail) == "function" then
            local ans, res = pcall(insp.IsRetail, insp)
            if ans and res == true then
                return true
            end
        end
    end
    if type(_G.GetBuildInfo) == "function" then
        local _, _, _, ret4 = _G.GetBuildInfo()
        local iface = (type(ret4) == "number" and ret4) or 0
        if iface >= 100000 then
            return true
        end
    end
    return false
end

---@return boolean
local function isSocketCapabilityAvailable()
    if not clientHasSockets() then
        return true
    end
    local cItem = _G.C_Item
    local getItemStats = rawget(_G, "GetItemStats") --[[@as function?]]
    if isRetailClient() and type(getItemStats) ~= "function" then
        return false
    end
    if type(cItem) == "table" and type(cItem.GetItemNumSockets) == "function" then
        return true
    end
    if type(getItemStats) == "function" then
        return true
    end
    return false
end

---@param nativeLink string
---@return integer?, string?
local function readSocketCapacity(nativeLink)
    -- Sockets only exist in TBC (Classic Anniversary), WotLK (Titanforge), and Retail.
    -- WoW Forever and Classic Era have NO sockets in the game world. On those clients,
    -- capacity is 0 and does not block enhancement analysis.
    if not clientHasSockets() then
        return 0
    end

    local cItem = _G.C_Item
    local getItemStats = rawget(_G, "GetItemStats") --[[@as function?]]
    if isRetailClient() and type(getItemStats) ~= "function" then
        return nil, "socket-capability-unavailable"
    end

    if type(cItem) == "table" and type(cItem.GetItemNumSockets) == "function" then
        local ok, socketCount = pcall(cItem.GetItemNumSockets, nativeLink)
        if ok and isNonnegativeInteger(socketCount) then
            return socketCount
        end
        if not ok then
            return nil, "socket-capacity-unavailable"
        end
        return nil, "socket-capacity-invalid"
    end

    if type(getItemStats) == "function" then
        ---@type boolean, table<string, number>?
        local ok, stats = pcall(getItemStats, nativeLink)
        if ok and type(stats) == "table" then
            local count = 0
            for key, val in pairs(stats) do
                ---@cast key string
                ---@cast val number
                if type(key) == "string" and string.find(key, "EMPTY_SOCKET", 1, true) and type(val) == "number" then
                    count = count + val
                end
            end
            if isNonnegativeInteger(count) then
                return count
            end
        end
    end

    return nil, "socket-capacity-unavailable"
end

---@param nativeLink string
---@param parsed TacoTipExtrasParsedItem
---@return table
local function buildSocketCell(nativeLink, parsed)
    local capacity, reason = readSocketCapacity(nativeLink)
    if capacity == nil then
        return blocked("unavailable", reason)
    end
    -- An item link carries exactly three gem positions (SOCKET_POSITIONS above
    -- -- Scoring's link parser reads exactly three gem fields), so a capacity
    -- above that cannot be reconciled with the item's own gem list. It is
    -- withheld here rather than published, and Scoring's cross-check rejects
    -- the same shape as a contradiction.
    if capacity > SOCKET_POSITIONS then
        return blocked("unavailable", "socket-capacity-exceeds-gem-list")
    end

    local gemIDs = {}
    for index = 1, capacity do
        gemIDs[index] = parsed.gemIDs[index]
    end
    return complete({ capacity = capacity, gemIDs = gemIDs })
end

---@param reason string?
---@return table, table, table, table, table, table
local function unavailableMetadata(reason)
    local status = "unavailable"
    return blocked(status, reason), blocked(status, reason), blocked(status, reason),
        blocked(status, reason), blocked(status, reason), blocked(status, reason)
end

---@param itemID integer
---@param nativeLink string
---@param targetGeneration integer
---@param priorPending table
---@param nextPending table
---@return table?, table?, table?, table?, table?, table?, boolean?, table?
local function readMetadata(
    itemID,
    nativeLink,
    targetGeneration,
    priorPending,
    nextPending
)
    if type(C_Item) ~= "table"
        or type(C_Item.GetItemInfo) ~= "function"
        or type(C_Item.GetDetailedItemLevelInfo) ~= "function"
        or type(C_Item.IsItemDataCachedByID) ~= "function" then
        return unavailableMetadata("item-metadata-api-unavailable")
    end

    local cacheOK, cached = pcall(C_Item.IsItemDataCachedByID, itemID)
    if not cacheOK then
        return unavailableMetadata("item-cache-state-unavailable")
    end
    if cached ~= true then
        requestItemData(itemID, targetGeneration, priorPending, nextPending)
        return nil, nil, nil, nil, nil, nil, true
    end

    -- INDEX LAYOUT, and it differs between the two tables below by exactly one.
    --
    -- `{ pcall(f, x) }` builds a table whose element 1 is pcall's success flag,
    -- so everything below is shifted one place right: info[4] is itemQuality,
    -- info[5] itemLevel, info[10] itemEquipLoc, info[13] classID, info[14]
    -- subclassID. That shift is correct for this function's own reads.
    --
    -- TT_GS:GetItemScoreFromInfo does NOT want that table. It indexes the raw
    -- result directly -- scoreFromItemValues(info[2], info[3], info[4], info[9])
    -- for link, quality, level and equipLoc -- so handing it the shifted table
    -- would feed it itemLink for the link field and itemEquipLoc's neighbour for
    -- the equip slot, and every score would come back 0.
    --
    -- So the unshifted result is built separately and carried alongside. The
    -- indices below are the documented C_Item.GetItemInfo return order
    -- (Blizzard_APIDocumentationGenerated/ItemDocumentation.lua):
    --   1 itemName  2 itemLink  3 itemQuality  4 itemLevel  5 itemMinLevel
    --   6 itemType  7 itemSubType  8 itemStackCount  9 itemEquipLoc
    --   10 itemIcon  11 sellPrice  12 classID  13 subclassID
    local info = { pcall(C_Item.GetItemInfo, nativeLink) }
    if (not info[1] or info[2] == nil) and isPositiveInteger(itemID) then
        local byIDInfo = { pcall(C_Item.GetItemInfo, itemID) }
        if byIDInfo[1] and byIDInfo[2] ~= nil then
            info = byIDInfo
        end
    end
    local detailOK, effectiveItemLevel = pcall(C_Item.GetDetailedItemLevelInfo, nativeLink)
    if (not detailOK or type(effectiveItemLevel) ~= "number" or not isFiniteNumber(effectiveItemLevel) or effectiveItemLevel < 0)
            and isPositiveInteger(itemID) then
        local dOK2, dIlvl2 = pcall(C_Item.GetDetailedItemLevelInfo, itemID)
        if dOK2 and type(dIlvl2) == "number" and isFiniteNumber(dIlvl2) and dIlvl2 >= 0 then
            detailOK, effectiveItemLevel = true, dIlvl2
        end
    end
    if not info[1] or not detailOK then
        local fallbackIlvl = tonumber(info[5])
        if info[1] and type(fallbackIlvl) == "number" and isFiniteNumber(fallbackIlvl) and fallbackIlvl >= 0 then
            effectiveItemLevel = fallbackIlvl
        else
            return unavailableMetadata("item-metadata-read-failed")
        end
    end

    local rawInfo = {}
    for index = 2, 14 do
        rawInfo[index - 1] = info[index]
    end

    local quality = info[4]
    local scoringItemLevel = info[5]
    local equipLoc = info[10]
    local itemClassID = info[13]
    local itemSubclassID = info[14]
    if (type(effectiveItemLevel) ~= "number" or not isFiniteNumber(effectiveItemLevel) or effectiveItemLevel < 0)
            and type(scoringItemLevel) == "number" and isFiniteNumber(scoringItemLevel) and scoringItemLevel >= 0 then
        effectiveItemLevel = scoringItemLevel
    end
    if not isNonnegativeInteger(quality)
        or not isFiniteNumber(scoringItemLevel)
        or scoringItemLevel < 0
        or not isFiniteNumber(effectiveItemLevel)
        or effectiveItemLevel < 0
        or type(equipLoc) ~= "string"
        or equipLoc == "" then
        requestItemData(itemID, targetGeneration, priorPending, nextPending)
        return nil, nil, nil, nil, nil, nil, true
    end

    local classCell = blocked("unavailable", "item-class-unavailable")
    if isNonnegativeInteger(itemClassID) then
        classCell = complete(itemClassID)
    end
    local subclassCell = blocked("unavailable", "item-subclass-unavailable")
    if isNonnegativeInteger(itemSubclassID) then
        subclassCell = complete(itemSubclassID)
    end

    -- The unshifted GetItemInfo result travels with the slot so Scoring can hand
    -- it to TT_GS:GetItemScoreFromInfo. That entry point performs no GetItemInfo
    -- call of its own; going through TT_GS:GetItemScore instead would cost one
    -- redundant lookup per item, i.e. 17 per re-scan, on a path that runs on
    -- every equipment change.
    return complete(quality), complete(scoringItemLevel),
        complete(effectiveItemLevel), complete(equipLoc), classCell, subclassCell,
        false, rawInfo
end

---@param equipLoc table?
---@param itemClassID table?
---@param itemSubclassID table?
---@return table
local function scopeCapabilityCell(equipLoc, itemClassID, itemSubclassID)
    if not equipLoc or type(equipLoc) ~= "table" or equipLoc.status ~= "complete" then
        return blocked("unavailable", "ranged-subtype-unverified")
    end
    if equipLoc.value ~= "INVTYPE_RANGED"
        and equipLoc.value ~= "INVTYPE_RANGEDRIGHT" then
        return complete(false)
    end
    if not itemClassID or type(itemClassID) ~= "table"
        or itemClassID.status ~= "complete"
        or itemClassID.value ~= ITEM_CLASS_WEAPON
        or not itemSubclassID or type(itemSubclassID) ~= "table"
        or itemSubclassID.status ~= "complete"
        or not isNonnegativeInteger(itemSubclassID.value)
        or itemSubclassID.value > WEAPON_SUBCLASS_MAX then
        return blocked("unavailable", "ranged-subtype-unverified")
    end
    if SCOPE_CAPABLE_WEAPON_SUBCLASSES[itemSubclassID.value] then
        return complete(true)
    end
    if itemSubclassID.value == 19 then
        return complete(false)
    end
    return blocked("unavailable", "ranged-subtype-unverified")
end

---@param slotID integer
---@param mainTemporary table
---@param offTemporary table
---@return table
local function temporaryCellForSlot(slotID, mainTemporary, offTemporary)
    if slotID == 16 then
        return mainTemporary
    end
    if slotID == 17 then
        return offTemporary
    end
    return blocked("unavailable", "temporary-weapon-slot-not-applicable")
end

---@param slotID integer
---@param itemID integer
---@param nativeLink string
---@param parsed TacoTipExtrasParsedItem
---@param temporaryWeaponEffect table
---@param targetGeneration integer
---@param priorPending table
---@param nextPending table
---@return table?, boolean, string?
local function buildOccupiedSlot(
    slotID,
    itemID,
    nativeLink,
    parsed,
    temporaryWeaponEffect,
    targetGeneration,
    priorPending,
    nextPending
)
    if not isPositiveInteger(slotID) or slotID > 19 then
        return nil, false, "invalid-slot-id"
    end

    local quality, scoringItemLevel, effectiveItemLevel, equipLoc,
        itemClassID, itemSubclassID, isPending, itemInfo =
        readMetadata(
            itemID,
            nativeLink,
            targetGeneration,
            priorPending,
            nextPending
        )

    if isPending then
        return nil, true
    end

    local effectiveTempEffect = (slotID == 16 or slotID == 17)
        and temporaryWeaponEffect
        or blocked("unavailable", "temporary-weapon-slot-not-applicable")

    return {
        state = "occupied",
        slotID = complete(slotID),
        itemID = complete(itemID),
        nativeLink = complete(nativeLink),
        quality = quality,
        scoringItemLevel = scoringItemLevel,
        effectiveItemLevel = effectiveItemLevel,
        equipLoc = equipLoc,
        itemClassID = itemClassID,
        itemSubclassID = itemSubclassID,
        itemInfoValue = itemInfo,
        permanentEnchantID = complete(parsed.permanentEnchantID),
        scoreGemIDs = complete({
            parsed.gemIDs[1], parsed.gemIDs[2], parsed.gemIDs[3],
        }),
        sockets = buildSocketCell(nativeLink, parsed),
        temporaryWeaponEffect = effectiveTempEffect,
        scopeCapablePhysicalRanged = scopeCapabilityCell(
            equipLoc,
            itemClassID,
            itemSubclassID
        ),
    }, false
end

---@param unit string?
---@param slotID integer
---@param temporaryWeaponEffect table
---@param targetGeneration integer
---@param priorPending table
---@param nextPending table
---@param slotCache table?
---@param targetGUID string?
---@return table?, boolean, string?
local function captureSlot(
    unit,
    slotID,
    temporaryWeaponEffect,
    targetGeneration,
    priorPending,
    nextPending,
    slotCache,
    targetGUID
)
    -- The two inventory reads are pcall-guarded for the same reason as every
    -- other client read in this file: this function runs inside the library's
    -- INVENTORY_READY dispatch (remote capture) and inside the local scan, and
    -- an unguarded raise there escaped into the library's callback dispatch
    -- and cost the whole session its scores.
    --
    -- A raising read degrades to "no item in this slot": the slot reads as
    -- confirmed-empty, which is the same shape the client's own "no item
    -- there" answer produces.
    local allowLiveRead = (unit == "player")
    if not allowLiveRead then
        -- Never read Blizzard's shared live inspect buffer once it has moved on to
        -- another player (lastInspectGUID ~= targetGUID) or when resolved to a raw GUID.
        allowLiveRead = (unit ~= targetGUID)
        if allowLiveRead
            and type(inspector) == "table"
            and type(inspector.lastInspectGUID) == "string"
            and not isSecretValue(inspector.lastInspectGUID)
            and inspector.lastInspectGUID ~= ""
            and type(targetGUID) == "string"
            and not isSecretValue(targetGUID)
            and targetGUID ~= "" then
            allowLiveRead = Core.SafeEquals(inspector.lastInspectGUID, targetGUID)
        end
    end

    local rawItemID
    local nativeLink
    if allowLiveRead and type(unit) == "string" then
        if type(GetInventoryItemID) == "function" then
            local ok, value = pcall(GetInventoryItemID, unit, slotID)
            if ok and not isSecretValue(value) then
                rawItemID = value
            end
        end
        if type(GetInventoryItemLink) == "function" then
            local ok, value = pcall(GetInventoryItemLink, unit, slotID)
            if ok and not isSecretValue(value) and value then
                nativeLink = value
            end
        end
        if nativeLink == nil and inspector and type(inspector.GetInventoryItemMixin) == "function" then
            local okMixin, mixin = pcall(inspector.GetInventoryItemMixin, inspector, unit, slotID)
            if okMixin and mixin and type(mixin) == "table" and type(mixin.GetItemLink) == "function" then
                local okLink, link = pcall(mixin.GetItemLink, mixin)
                if okLink and not isSecretValue(link) and type(link) == "string" and link ~= "" then
                    nativeLink = link
                end
            end
        end
    end
    if nativeLink == nil and inspector and type(inspector.GetUnitData) == "function" then
        local lookupUnit = (type(targetGUID) == "string" and not isSecretValue(targetGUID) and targetGUID ~= "")
            and targetGUID or unit
        local okData, cached = pcall(inspector.GetUnitData, inspector, lookupUnit)
        if okData and cached and type(cached) == "table" and type(cached.items) == "table" then
            local link = cached.items[slotID]
            if not isSecretValue(link) and type(link) == "string" and link ~= "" then
                nativeLink = link
            end
        end
    end

    local effectiveItemID = isPositiveInteger(rawItemID) and rawItemID or nil
    if effectiveItemID == nil and type(nativeLink) == "string" then
        local extracted = string.match(nativeLink, "item:(%d+)")
        local parsedID = extracted and tonumber(extracted) or nil
        if isPositiveInteger(parsedID) then
            effectiveItemID = parsedID
        end
    end

    if type(slotCache) == "table" then
        local priorSlot = slotCache[slotID] --[[@as { rawItemID: integer?, nativeLink: string? }?]]
        if effectiveItemID == nil and nativeLink == nil and type(priorSlot) == "table" then
            ---@type integer?
            rawItemID = priorSlot.rawItemID
            ---@type string?
            nativeLink = priorSlot.nativeLink
            ---@type integer?
            effectiveItemID = isPositiveInteger(rawItemID) and rawItemID or nil
            if effectiveItemID == nil and type(nativeLink) == "string" then
                local extracted = string.match(nativeLink, "item:(%d+)")
                local parsedID = extracted and tonumber(extracted) or nil
                if isPositiveInteger(parsedID) then
                    effectiveItemID = parsedID
                end
            end
        elseif effectiveItemID ~= nil or nativeLink ~= nil then
            -- Reuse a prior component only when the other component also
            -- matches the prior pair: mixing a fresh ID with the previous
            -- attempt's link fails ParseEquippedLink as a fatal mismatch
            -- instead of going pending for the link to arrive.
            local keepPrior = type(priorSlot) == "table"
                and (effectiveItemID == nil or effectiveItemID == priorSlot.rawItemID)
                and (nativeLink == nil or nativeLink == priorSlot.nativeLink)
            slotCache[slotID] = {
                rawItemID = effectiveItemID or (keepPrior and priorSlot and priorSlot.rawItemID) or rawItemID,
                nativeLink = nativeLink or (keepPrior and priorSlot and priorSlot.nativeLink) or nil,
            }
        end
    end

    if effectiveItemID == nil and nativeLink == nil then
        return { state = "confirmed-empty" }, false
    end
    if type(effectiveItemID) == "number" and isPositiveInteger(effectiveItemID) and nativeLink == nil then
        if not allowLiveRead and type(_G.C_Item) == "table"
                and type(_G.C_Item.IsItemDataCachedByID) == "function"
                and type(_G.C_Item.GetItemInfo) == "function" then
            local okC, isCached = pcall(_G.C_Item.IsItemDataCachedByID, effectiveItemID)
            if okC and isCached == true then
                local okI, _, cachedLink = pcall(_G.C_Item.GetItemInfo, effectiveItemID)
                if okI and not isSecretValue(cachedLink) and type(cachedLink) == "string" and cachedLink ~= "" then
                    nativeLink = cachedLink
                    if type(slotCache) == "table" then
                        slotCache[slotID] = { rawItemID = effectiveItemID, nativeLink = nativeLink }
                    end
                end
            end
        end
        if nativeLink == nil then
            requestItemData(effectiveItemID, targetGeneration, priorPending, nextPending)
            return nil, true
        end
    end
    if type(effectiveItemID) ~= "number" or not isPositiveInteger(effectiveItemID) or type(nativeLink) ~= "string" then
        return nil, false, "inventory-id-link-contradiction"
    end

    local parsed, parseReason = Scoring.ParseEquippedLink(nativeLink, effectiveItemID)
    if not parsed then
        return nil, false, parseReason or "invalid-native-link"
    end

    local occupied, isPending, slotReason = buildOccupiedSlot(
        slotID,
        effectiveItemID,
        nativeLink,
        parsed,
        temporaryWeaponEffect,
        targetGeneration,
        priorPending,
        nextPending
    )
    return occupied, isPending, slotReason
end

-- Enchant/gem extras for a persisted gear row, in the sanitized string shape
-- RankDB.StoreGear accepts. Shared by the self-scan persist block below and
-- the remote capture persist (v1.4.3) so both paths encode slots identically.
---@param revision table?
---@return { ench: string?, gems: string?, ils: string? }?
local function buildGearExtras(revision)
    local enchPairs, gemPairs, ilsPairs = {}, {}, {}
    if type(revision) == "table" and type(revision.slots) == "table" then
        for _, sID in ipairs(REQUIRED_SLOTS) do
            local sCell = revision.slots[sID] --[[@as table<string, TacoTipExtrasUnitCell>?]]
            if type(sCell) == "table" then
                local pe = sCell.permanentEnchantID --[[@as TacoTipExtrasUnitCell?]]
                if type(pe) == "table" and pe.status == "complete"
                        and type(pe.value) == "number" and pe.value > 0 then
                    enchPairs[#enchPairs + 1] = sID .. "=" .. math.floor(pe.value --[[@as number]])
                end
                -- v1.4.4 Tier-1 local-only per-slot effective item level run,
                -- beside ench/gems: only a complete, plain, finite, positive
                -- effectiveItemLevel cell contributes (floored); RankDB
                -- re-validates the run at the storage door.
                local ilCell = sCell.effectiveItemLevel --[[@as TacoTipExtrasUnitCell?]]
                if type(ilCell) == "table" and ilCell.status == "complete"
                        and type(ilCell.value) == "number" and not isSecretValue(ilCell.value)
                        and isFiniteNumber(ilCell.value) and ilCell.value > 0 then
                    ilsPairs[#ilsPairs + 1] = sID .. "=" .. math.floor(ilCell.value --[[@as number]])
                end
                local sk = sCell.sockets --[[@as TacoTipExtrasUnitCell?]]
                if type(sk) == "table" and sk.status == "complete"
                        and type(sk.value) == "table" and type(sk.value.gemIDs) == "table" then
                    local gList = {}
                    for _, gid in ipairs(sk.value.gemIDs --[[@as integer[] ]]) do
                        if type(gid) == "number" and gid > 0 then
                            gList[#gList + 1] = tostring(math.floor(gid))
                        end
                    end
                    if #gList > 0 then
                        gemPairs[#gemPairs + 1] = sID .. "=" .. table.concat(gList, ":")
                    end
                end
            end
        end
    end
    if #enchPairs == 0 and #gemPairs == 0 and #ilsPairs == 0 then
        return nil
    end
    return {
        ench = (#enchPairs > 0) and table.concat(enchPairs, ",") or nil,
        gems = (#gemPairs > 0) and table.concat(gemPairs, ",") or nil,
        ils = (#ilsPairs > 0) and table.concat(ilsPairs, ",") or nil,
    }
end

---@param targetGeneration integer
local function capture(targetGeneration)
    if targetGeneration ~= generation then
        return
    end

    local startingGUID, identityReason = capturePlayerIdentity()
    if not startingGUID then
        pendingItems = {}
        transition({
            status = "unavailable",
            generation = targetGeneration,
            reason = identityReason,
        })
        return
    end

    local classToken, level = capturePlayerCells("player")
    local mainTemporary, offTemporary = captureTemporaryEffects()
    local priorPending = pendingItems
    local nextPending = {}
    local slots = {}
    local hasPending = false

    for _, slotID in ipairs(REQUIRED_SLOTS) do
        -- The same per-slot guard the remote capture uses (Scanner.lua's
        -- captureRemote). Without it a raise in one slot aborted the whole
        -- local scan, and the scanner stayed "pending" for the rest of the
        -- session -- which is what a player sees as "the tooltip stopped
        -- showing scores".
        local callOK, slot, slotPending, fatalReason = pcall(
            captureSlot,
            "player",
            slotID,
            temporaryCellForSlot(slotID, mainTemporary, offTemporary),
            targetGeneration,
            priorPending,
            nextPending
        )
        if not callOK then
            recordCaptureError(slot)
            pendingItems = {}
            transition({
                status = "unavailable",
                generation = targetGeneration,
                reason = "inventory-read-failed",
            })
            return
        end
        if fatalReason then
            pendingItems = {}
            transition({
                status = "unavailable",
                generation = targetGeneration,
                reason = fatalReason,
            })
            return
        end
        if slotPending then
            hasPending = true
        else
            slots[slotID] = slot
        end
    end

    if targetGeneration ~= generation then
        return
    end

    local endingGUID = capturePlayerIdentity()
    if endingGUID ~= startingGUID then
        pendingItems = {}
        transition({
            status = "unavailable",
            generation = targetGeneration,
            reason = "player-identity-changed",
        })
        return
    end

    if localFallbackGeneration ~= targetGeneration then
        localFallbackGeneration = targetGeneration
        localFallbackActive = false
        localFallbackAttempt = 0
    end
    pendingItems = nextPending
    if hasPending then
        transition({
            status = "pending",
            generation = targetGeneration,
            reason = "item-data-pending",
        })
        if canScheduleAsyncTimer() and not localFallbackActive and localFallbackAttempt < 3 then
            localFallbackActive = true
            localFallbackAttempt = localFallbackAttempt + 1
            local attempt = localFallbackAttempt
            local retryGen = targetGeneration
            pcall(_G.C_Timer.After, 0.6 * attempt, function()
                if not initialized or retryGen ~= generation or retryGen ~= localFallbackGeneration then
                    return
                end
                localFallbackActive = false
                if next(pendingItems) == nil then
                    return
                end
                for itemID, itemGen in pairs(pendingItems --[[@as table<integer, integer>]]) do
                    if type(itemID) == "number" and itemGen == retryGen then
                        requestLoadItemDataThrottled(itemID)
                    end
                end
                capture(retryGen)
            end)
        end
        return
    end
    localFallbackActive = false
    localFallbackAttempt = 0

    local revision = {
        classToken = classToken,
        level = level,
        socketCapability = complete(isSocketCapabilityAvailable()),
        slots = slots,
    }
    local result = Scoring.Evaluate(revision, enhancementPolicy())

    if targetGeneration ~= generation then
        return
    end

    pendingItems = {}
    local playerGUID = capturePlayerIdentity()
    if playerGUID then
        -- File the owner's RankDB record BEFORE transition() notifies tooltip subscribers
        -- so first render immediately resolves GS Rank without waiting for a refresh.
        queueRankSync(playerGUID, "player", classToken, result, "self", level, { deferTooltipRefresh = true }, revision)
    end
    transition({
        status = "complete",
        generation = targetGeneration,
        revision = revision,
        result = result,
    })
    if playerGUID then
        -- Stage 4: re-persist the owner's own gear into the bounded RankDB
        -- gear table on every own scan, so the local row survives the
        -- count-eviction the age prune still applies to. Guarded end to end:
        -- a missing RankSync/RankDB, an unserializable revision, or a store
        -- refusal never raises and never stalls the scan. Remote scans
        -- persist from captureRemoteBody instead (v1.4.3); this block is the
        -- self-scan copy carrying the write memo.
        if namespace.RankSync
            and type(namespace.RankSync.BuildGearBlob) == "function"
            and namespace.RankDB
            and type(namespace.RankDB.StoreGear) == "function" then
            local okBlob, blob = pcall(namespace.RankSync.BuildGearBlob, revision.slots)
            if okBlob and type(blob) == "string" then
                local serverClock = rawget(_G, "GetServerTime") --[[@as function?]]
                local gearT = 0
                if type(serverClock) == "function" then
                    local okClock, nowValue = pcall(serverClock)
                    if okClock and type(nowValue) == "number" then
                        gearT = nowValue
                    end
                end
                if not (lastLocalGearWrite
                    and lastLocalGearWrite.guid == playerGUID
                    and lastLocalGearWrite.blob == blob
                    and lastLocalGearWrite.t == gearT) then
                    local gearExtras = buildGearExtras(revision)
                    local okGear, gearStored = pcall(namespace.RankDB.StoreGear, playerGUID, gearT, blob, nil, gearExtras)
                    if okGear then
                        lastLocalGearWrite = { guid = playerGUID, blob = blob, t = gearT }
                        if gearStored == true and namespace.RankBrowser
                            and type(namespace.RankBrowser.RefreshGearForGUID) == "function" then
                            pcall(namespace.RankBrowser.RefreshGearForGUID, playerGUID)
                        end
                    end
                end
            end
        end
    end
end

---@param guid TacoTipExtrasValue?
---@return boolean
local function isRemotePlayerGUID(guid)
    if Core.IsSecretValue(guid)
        or not guid
        or type(guid) ~= "string" then
        return false
    end
    if not string.match(guid, "^Player%-%d+%-%x+$") then
        return false
    end

    local guidIsPlayer = rawget(_G, "GUIDIsPlayer") --[[@as function?]]
    if type(guidIsPlayer) == "function" then
        local ok, isPlayer = pcall(guidIsPlayer, guid)
        if not ok or not isPlayer then
            return false
        end
    end
    return true
end

---@param unit string?
---@param guid string?
---@return boolean
local function unitMatchesRemoteGUID(unit, guid)
    if type(unit) ~= "string"
        or isSecretValue(unit)
        or unit == ""
        or type(guid) ~= "string"
        or isSecretValue(guid)
        or guid == "" then
        return false
    end

    if Core.SafeEquals(unit, guid) then
        return true
    end

    if type(UnitExists) ~= "function"
        or type(UnitIsPlayer) ~= "function"
        or type(UnitGUID) ~= "function" then
        return false
    end

    local existsOK, exists = pcall(UnitExists, unit)
    local playerOK, isPlayer = pcall(UnitIsPlayer, unit)
    local guidOK, unitGUID = pcall(UnitGUID, unit)
    if not existsOK or Core.IsSecretValue(exists) or exists ~= true
        or not playerOK or Core.IsSecretValue(isPlayer) or isPlayer ~= true
        or not guidOK or Core.IsSecretValue(unitGUID) or not Core.SafeEquals(unitGUID, guid) then
        return false
    end

    local localOK, localGUID = pcall(UnitGUID, "player")
    return not localOK or not Core.SafeEquals(localGUID, guid)
end

---@param cached table?
---@return boolean
local function hasCompleteInspectorSnapshot(cached)
    return type(cached) == "table"
        and not cached.incomplete
        and type(cached.items) == "table"
        and next(cached.items) ~= nil
end

---@param guid string?
---@param callbackUnit string?
---@return string?
local function resolveRemoteUnit(guid, callbackUnit)
    if unitMatchesRemoteGUID(callbackUnit, guid) then
        return callbackUnit
    end

    local inspectFrame = _G.InspectFrame
    if type(inspectFrame) == "table"
        and unitMatchesRemoteGUID(inspectFrame.unit, guid) then
        return inspectFrame.unit --[[@as string?]]
    end

    if type(inspector) == "table"
        and type(inspector.PlayerGUIDToUnitToken) == "function" then
        local ok, resolved = pcall(
            inspector.PlayerGUIDToUnitToken,
            inspector,
            guid
        )
        if ok and unitMatchesRemoteGUID(resolved, guid) then
            return resolved
        end
    end

    if type(inspector) == "table" and type(inspector.GetUnitData) == "function" then
        local okData, cached = pcall(inspector.GetUnitData, inspector, guid)
        if okData and hasCompleteInspectorSnapshot(cached) then
            return guid
        end
    end

    return nil
end

---@param context table
---@return boolean
local function remoteContextIsCurrent(context)
    return remoteContexts[context.guid] == context
        and Cache.IsCurrentGeneration(context.guid, context.generation)
end

---@param context table
---@param reason string?
---@return boolean
local function failRemote(context, reason)
    if not remoteContextIsCurrent(context) then
        return false
    end
    remoteItemRevs[context.guid] = nil
    Cache.PublishUnavailable(context.guid, context.generation, reason)
    remoteContexts[context.guid] = nil
    return true
end

-- Persist an inspected player's gear row (item ids + ench/gems) into the
-- bounded RankDB gear table. Shared by captureRemoteBody and the same-rev
-- cache-skip upgrade path, which re-queues the RankDB record without a
-- recapture. Guardrails: a non-positive or secret stamp never writes (a
-- t=0 row is refused as stale against any stamped row and pruned as aged),
-- every client call is pcall-swallowed, and StoreGear itself enforces the
-- per-realm cap, the stale-stamp refusal, and the future-t clamp.
---@param guid string
---@param revision table
---@param stamp number
---@param deferRefresh boolean?
---@return boolean
local function persistRemoteGear(guid, revision, stamp, deferRefresh)
    if type(stamp) ~= "number" or isSecretValue(stamp) or stamp <= 0 then
        return false
    end
    if not revision or type(revision) ~= "table" or type(revision.slots) ~= "table" then
        return false
    end
    if not (namespace.RankSync
        and type(namespace.RankSync.BuildGearBlob) == "function"
        and namespace.RankDB
        and type(namespace.RankDB.StoreGear) == "function") then
        return false
    end
    local okBlob, blob = pcall(namespace.RankSync.BuildGearBlob, revision.slots)
    if not okBlob or type(blob) ~= "string" then
        return false
    end
    local okStore, stored = pcall(namespace.RankDB.StoreGear, guid, stamp, blob, nil,
        buildGearExtras(revision))
    if okStore and stored == true then
        if not deferRefresh and namespace.RankBrowser
            and type(namespace.RankBrowser.RefreshGearForGUID) == "function" then
            pcall(namespace.RankBrowser.RefreshGearForGUID, guid)
        end
        return true
    end
    return false
end

-- Stamp for a remote gear write: a recent-restore seed carries the
-- snapshot's original savedAt, so restored gear persists (surviving the
-- next /reload) without being re-stamped as freshly seen; live captures
-- stamp at server time. Returns 0 when no clock answers, which
-- persistRemoteGear refuses to write.
---@param context table?
---@return integer
local function remoteGearStamp(context)
    if type(context) == "table" and context.sourceTag == "recent-restore"
            and type(context.meta) == "table"
            and type(context.meta.savedAt) == "number" then
        return context.meta.savedAt --[[@as integer]]
    end
    local serverClock = rawget(_G, "GetServerTime") --[[@as function?]]
    if type(serverClock) == "function" then
        local okClock, nowValue = pcall(serverClock)
        if okClock and type(nowValue) == "number" then
            return nowValue
        end
    end
    return 0
end

-- The remote capture, guarded.
--
-- The body below runs inside the library's INVENTORY_READY dispatch, so a
-- raise here escapes into the library and costs the whole session its
-- inspects. The wrapper is the boundary: the raise is caught, COUNTED with
-- its message kept, and the cache entry is published as unavailable so it
-- does not sit "pending" for the rest of the session.
local captureRemoteBody

---@param context TacoTipExtrasRemoteContext
---@return boolean
local function captureRemote(context)
    ---@type boolean, boolean?
    local ok, published = pcall(captureRemoteBody, context)
    if not ok then
        recordCaptureError(published)
        failRemote(context, "capture-failed")
        return false
    end
    return published == true
end

local REMOTE_ITEM_RETRY_DELAYS = { 0.25, 0.75, 2.05 }

---@param context TacoTipExtrasRemoteContext
---@return boolean
local function scheduleRemoteItemRetry(context)
    if type(context) ~= "table"
        or context.itemRetryTimerActive
        or not canScheduleAsyncTimer() then
        return false
    end
    local nextStep = (context.itemRetryStep or 0) + 1
    local delay = REMOTE_ITEM_RETRY_DELAYS[nextStep]
    if not delay then
        -- The retry schedule is exhausted and the item data still never
        -- arrived. Returning false here used to leave the cache entry pinned
        -- in "pending" for the whole session (no further timer, and the TTL
        -- prune only runs on the next scan/capture drain). Fail the remote
        -- explicitly so it publishes "item-data-timeout" now; RetryUnavailable
        -- Remote can still recover it later when the data does load.
        return failRemote(context, "item-data-timeout")
    end
    context.itemRetryStep = nextStep
    context.itemRetryTimerActive = true
    local gen = context.generation
    local guid = context.guid
    local ok = pcall(_G.C_Timer.After, delay, function()
        context.itemRetryTimerActive = false
        if remoteContexts[guid] ~= context or context.generation ~= gen then
            return
        end
        for itemID, itemGen in pairs(context.pendingItems or {}) do
            if itemGen == gen then
                requestLoadItemDataThrottled(itemID)
            end
        end
        captureRemote(context)
    end)
    if not ok then
        context.itemRetryTimerActive = false
        return false
    end
    return true
end

captureRemoteBody = function(context)
    if not remoteContextIsCurrent(context) then
        return false
    end
    if not context.startedAt then
        local started = getScannerClock()
        if started > 0 then
            context.startedAt = started
        end
    end
    if type(GetInventoryItemID) ~= "function"
        or type(GetInventoryItemLink) ~= "function" then
        return failRemote(context, "inventory-api-unavailable")
    end

    context.meta = context.meta or {}
    context.capturedSlots = context.capturedSlots or {}

    ---@type string?
    local unit = resolveRemoteUnit(context.guid, context.unit)
    if not unit then
        if inspector and type(inspector.GetUnitData) == "function" then
            ---@type boolean, table?
            local okData, cached = pcall(inspector.GetUnitData, inspector, context.guid)
            if okData and hasCompleteInspectorSnapshot(cached) then
                unit = context.guid
            end
        end
    end
    if not unit and context.hasCapturedSnapshot == true then
        unit = context.guid
    end
    if not unit then
        return failRemote(context, "remote-unit-unavailable")
    end
    context.unit = unit

    snapshotRemoteMeta(context.meta, unit, context.guid)
    local classToken, level = capturePlayerCells(unit, context.guid, context.meta)
    local priorPending = (context.pendingItems or {}) --[[@as table<integer, integer>]]
    local nextPending = {}
    local slots = {}
    local hasPending = false
    local remoteTemporary = blocked(
        "unavailable",
        "remote-temporary-weapon-state-unavailable"
    )

    for _, slotID in ipairs(REQUIRED_SLOTS) do
        local callOK, slot, slotPending, fatalReason = pcall(
            captureSlot,
            unit,
            slotID,
            remoteTemporary,
            context.generation,
            priorPending,
            nextPending,
            context.capturedSlots,
            context.guid
        )
        if not callOK then
            return failRemote(context, "inventory-read-failed")
        end
        if fatalReason then
            return failRemote(context, fatalReason)
        end
        if slotPending then
            hasPending = true
        else
            slots[slotID] = slot
        end
    end
    context.hasCapturedSnapshot = true

    if not remoteContextIsCurrent(context) then
        return false
    end
    if not unitMatchesRemoteGUID(unit, context.guid) then
        return failRemote(context, "remote-identity-changed")
    end

    context.pendingItems = nextPending
    if hasPending then
        Cache.SetPending(
            context.guid,
            context.generation,
            nextPending,
            "item-data-pending"
        )
        scheduleRemoteItemRetry(context)
        return true
    end

    local revision = {
        classToken = classToken,
        level = level,
        socketCapability = complete(isSocketCapabilityAvailable()),
        slots = slots,
    }
    local result = Scoring.Evaluate(revision, enhancementPolicy())

    if not remoteContextIsCurrent(context)
        or not unitMatchesRemoteGUID(unit, context.guid) then
        return failRemote(context, "remote-identity-changed")
    end

    local curState, curGen = Cache.GetMeta(context.guid)
    if curState ~= "pending" or curGen ~= context.generation then
        return false
    end

    -- File the RankDB record BEFORE Cache.PublishComplete() notifies Tooltips synchronously,
    -- so the immediate tooltip render finds GS Rank on the very first hover.
    context.meta = context.meta or {}
    context.meta.deferTooltipRefresh = true
    queueRankSync(
        context.guid,
        unit,
        classToken,
        result,
        context.sourceTag or "inspect",
        level,
        context.meta,
        revision
    )

    -- Persist the inspected player's gear row (item ids + enchants/gems)
    -- into the bounded RankDB gear table, mirroring the self-scan block:
    -- remote captures previously lived only in the session Cache, so a
    -- /reload lost every inspected player's gear unless a peer broadcast it
    -- over D ingest. Recent-restore seeds stamp at the snapshot's original
    -- savedAt (remoteGearStamp) so restored gear persists across the next
    -- /reload without being re-stamped as freshly seen.
    local gearStored = persistRemoteGear(context.guid, revision, remoteGearStamp(context), true)

    local published = Cache.PublishComplete(
        context.guid,
        context.generation,
        revision,
        result
    )
    if published then
        remoteContexts[context.guid] = nil
        if context.sourceTag ~= "recent-restore" then
            clearSeededGUID(context.guid)
        end
        if type(context.itemsRev) == "number" and context.itemsRev > 0 then
            remoteItemRevs[context.guid] = context.itemsRev
        end
        if gearStored and namespace.RankBrowser
            and type(namespace.RankBrowser.RefreshGearForGUID) == "function" then
            pcall(namespace.RankBrowser.RefreshGearForGUID, context.guid)
        end
    end
    return published
end

---@param itemID integer
---@param succeeded boolean
---@return boolean
local function handleRemoteItemDataLoad(itemID, succeeded)
    if next(remoteContexts) == nil then
        return false
    end
    ---@type string[]?
    local matchingGUIDs
    for guid, context in pairs(remoteContexts) do
        ---@cast guid string
        ---@cast context TacoTipExtrasRemoteContext
        if context.pendingItems[itemID] == context.generation
            and remoteContextIsCurrent(context) then
            matchingGUIDs = matchingGUIDs or {}
            matchingGUIDs[#matchingGUIDs + 1] = guid
        end
    end
    if not matchingGUIDs then
        return false
    end
    table.sort(matchingGUIDs)

    local handled = false
    for _, guid in ipairs(matchingGUIDs) do
        ---@cast guid string
        local context = remoteContexts[guid]
        if context
            and context.pendingItems[itemID] == context.generation
            and remoteContextIsCurrent(context) then
            handled = true
            context.pendingItems[itemID] = nil
            local outcome = classifyLoadOutcome(succeeded)
            if outcome == false then
                if not canScheduleAsyncTimer()
                    or ((context.itemRetryStep or 0) >= #REMOTE_ITEM_RETRY_DELAYS and not context.itemRetryTimerActive) then
                    failRemote(context, "item-data-load-failed")
                else
                    scheduleRemoteItemRetry(context)
                end
            else
                -- outcome == nil (secret/unknown) falls through to the same
                -- readiness check as success: capture when the data is cached,
                -- otherwise schedule the normal retry so it can never stick.
                local readyToCapture = true
                if next(context.pendingItems) ~= nil then
                    local cItem = _G.C_Item
                    if type(cItem) == "table" and type(cItem.IsItemDataCachedByID) == "function" then
                        for remID, remGen in pairs(context.pendingItems) do
                            if remGen == context.generation then
                                local okC, isCached = pcall(cItem.IsItemDataCachedByID, remID)
                                if not okC or isCached ~= true then
                                    readyToCapture = false
                                    break
                                end
                            end
                        end
                    else
                        readyToCapture = false
                    end
                end
                if readyToCapture then
                    captureRemote(context)
                elseif outcome == nil then
                    -- Unknown outcome and data not cached yet: run the normal
                    -- retry (which fails explicitly when the schedule is
                    -- exhausted) instead of leaving the context pending.
                    scheduleRemoteItemRetry(context)
                end
            end
        end
    end
    return handled
end

---@param activeInspector table?
function Scanner.Initialize(activeInspector)
    initialized = true
    if type(activeInspector) == "table" then
        inspector = activeInspector
    end
end

local INTERACTIVE_UNITS = { "target", "mouseover", "focus" }

---@param guid string
---@return boolean
local function isInteractiveGUID(guid)
    if type(UnitGUID) ~= "function" then
        return false
    end
    for _, interactiveUnit in ipairs(INTERACTIVE_UNITS) do
        local ok, ug = pcall(UnitGUID, interactiveUnit)
        if ok and not isSecretValue(ug) and ug ~= nil and Core.SafeEquals(ug, guid) then
            return true
        end
    end
    local inspectFrame = rawget(_G, "InspectFrame") --[[@as (Frame|{ unit?: string })?]]
    local inspectUnitToken = type(inspectFrame) == "table" and inspectFrame.unit or nil
    if type(inspectUnitToken) == "string"
        and not isSecretValue(inspectUnitToken)
        and inspectUnitToken ~= "" then
        local ok, ig = pcall(UnitGUID, inspectUnitToken)
        if ok and not isSecretValue(ig) and ig ~= nil and Core.SafeEquals(ig, guid) then
            return true
        end
    end
    return false
end

---@param resolved string?
---@param guid string
---@return boolean
local function isForeverBackgroundUnit(resolved, guid)
    if not (type(Core.IsForeverClient) == "function" and Core.IsForeverClient()) then
        return false
    end
    if type(resolved) ~= "string" or isSecretValue(resolved) then
        return false
    end
    local isBg = string.match(resolved, "^nameplate%d+$") ~= nil
        or string.match(resolved, "^raid%d+$") ~= nil
        or string.match(resolved, "^party%d+$") ~= nil
    if not isBg then
        return false
    end
    return not isInteractiveGUID(guid)
end

local scheduleAsyncCaptureDrain

local function drainAsyncCaptureQueue()
    asyncCaptureScheduled = false
    if not initialized then
        asyncCaptureQueue = {}
        asyncQueueHead = 1
        asyncCaptureQueued = {}
        return
    end
    maybePruneStaleRemoteContexts()
    local processed = 0
    while processed < ASYNC_CAPTURE_SLICE and asyncQueueHead <= #asyncCaptureQueue do
        local guid = asyncCaptureQueue[asyncQueueHead]
        -- Deliberately no nil here: processed slots stay in the array so
        -- #asyncCaptureQueue remains a defined sequence for the depth
        -- reads below (a holey border can report short and the reset
        -- branch would discard still-queued captures). The queue resets
        -- wholesale when the head passes the tail.
        asyncQueueHead = asyncQueueHead + 1
        if guid and asyncCaptureQueued[guid] then
            asyncCaptureQueued[guid] = nil
            local context = remoteContexts[guid]
            if context and remoteContextIsCurrent(context) then
                captureRemote(context)
                asyncProcessedCount = asyncProcessedCount + 1
            end
            processed = processed + 1
        end
    end
    if asyncQueueHead > #asyncCaptureQueue then
        asyncCaptureQueue = {}
        asyncQueueHead = 1
    else
        scheduleAsyncCaptureDrain()
    end
end

scheduleAsyncCaptureDrain = function()
    if asyncCaptureScheduled or not canScheduleAsyncTimer() then
        return false
    end
    asyncCaptureScheduled = true
    local ok = pcall(_G.C_Timer.After, ASYNC_CAPTURE_INTERVAL, drainAsyncCaptureQueue)
    if not ok then
        asyncCaptureScheduled = false
        return false
    end
    return true
end

---@param guid string
---@return boolean
local function enqueueAsyncCapture(guid)
    if not canScheduleAsyncTimer() then
        return false
    end
    if not asyncCaptureQueued[guid] then
        asyncCaptureQueued[guid] = true
        asyncCaptureQueue[#asyncCaptureQueue + 1] = guid
        asyncQueuedCount = asyncQueuedCount + 1
    end
    if asyncCaptureScheduled then
        return true
    end
    return scheduleAsyncCaptureDrain()
end

---@param event string?
---@param guid string?
---@param isInspect boolean?
---@param unit string?
---@return boolean
function Scanner.HandleInventoryReady(event, guid, isInspect, unit)
    if not initialized
        or event ~= "INVENTORY_READY"
        or (isInspect ~= nil and isInspect ~= true)
        or not guid
        or not isRemotePlayerGUID(guid) then
        return false
    end

    local resolved = resolveRemoteUnit(guid, unit)
    if not resolved then
        return false
    end

    local curItemsRev
    if inspector and type(inspector.GetUnitData) == "function" then
        local okData, cachedData = pcall(inspector.GetUnitData, inspector, guid)
        if okData and type(cachedData) == "table" then
            -- LibForeverInspector fires INVENTORY_READY even on incomplete reads while its
            -- 0.15s retry timer is actively in flight -- and again with retryPending=false
            -- when retries are exhausted without items. Never score an empty incomplete
            -- snapshot into a "complete" 0-GS cache entry.
            if cachedData.incomplete == true
                and (type(cachedData.items) ~= "table" or next(cachedData.items) == nil) then
                return false
            end
            if type(cachedData._itemsRev) == "number" and cachedData._itemsRev > 0 then
                curItemsRev = cachedData._itemsRev
            end
        end
    end

    local activeContext = remoteContexts[guid]
    if curItemsRev and activeContext and activeContext.itemsRev == curItemsRev
        and remoteContextIsCurrent(activeContext) then
        if unitMatchesRemoteGUID(resolved, guid) then
            activeContext.unit = resolved
        end
        if asyncCaptureQueued[guid] and isInteractiveGUID(guid) then
            clearQueuedAsync(guid)
            asyncHoverPromotions = asyncHoverPromotions + 1
            captureRemote(activeContext)
        end
        return true
    end

    if curItemsRev and remoteItemRevs[guid] == curItemsRev then
        local freshEntry = (Cache.PeekFresh or Cache.GetFresh)(guid) --[[@as table?]]
        if type(freshEntry) == "table"
            and freshEntry.state == "complete"
            and type(freshEntry.revision) == "table" then
            local classCell, levelCell = capturePlayerCells(resolved, guid)
            local existingClass = (type(freshEntry.revision.classToken) == "table" and freshEntry.revision.classToken.value or nil) --[[@as string?]]
            local curClass = (type(classCell) == "table" and classCell.value or nil) --[[@as string?]]
            local existingLevel = (type(freshEntry.revision.level) == "table" and freshEntry.revision.level.value or nil) --[[@as number?]]
            local curLevel = (type(levelCell) == "table" and levelCell.value or nil) --[[@as number?]]
            if (curClass == nil or existingClass == curClass)
                and (curLevel == nil or existingLevel == curLevel) then
                remoteCacheSkips = remoteCacheSkips + 1
                local skipMeta = {}
                snapshotRemoteMeta(skipMeta, resolved, guid)
                local existingRec = namespace.RankDB
                    and type(namespace.RankDB.GetRecord) == "function"
                    and namespace.RankDB.GetRecord(guid) or nil
                -- Talent/spec enrichment is only "missing" when the
                -- inspector cache can actually supply it (Classic caches
                -- never carry specID; requiring it there would re-queue
                -- on every event forever).
                local cachedForGate = nil
                if inspector and type(inspector.GetUnitData) == "function" then
                    local okGate, cachedGate = pcall(inspector.GetUnitData, inspector, guid)
                    if okGate and type(cachedGate) == "table" then
                        cachedForGate = cachedGate
                    end
                end
                local talentPending = existingRec ~= nil and existingRec.talentPoints == nil
                    and cachedForGate ~= nil and type(cachedForGate.talentPoints) == "table"
                local specPending = existingRec ~= nil and existingRec.inspSpecID == nil
                    and cachedForGate ~= nil and not isSecretValue(cachedForGate.specID)
                    and type(cachedForGate.specID) == "number" and cachedForGate.specID > 0
                local missingGear = namespace.RankDB ~= nil
                    and type(namespace.RankDB.GetGear) == "function"
                    and namespace.RankDB.GetGear(guid) == nil
                local needsUpgrade = (existingRec == nil)
                    or (seededRecordGUIDs[guid] == true)
                    or ((tonumber(existingRec.ilvl) or 0) <= 0)
                    or ((tonumber(existingRec.classID) or 0) == 0)
                    or (type(skipMeta.guild) == "string" and skipMeta.guild ~= "" and (existingRec.guild or "") == "")
                    or (type(skipMeta.level) == "number" and skipMeta.level > 0 and (tonumber(existingRec.level) or 0) == 0)
                    or (type(skipMeta.pvpRank) == "number" and skipMeta.pvpRank > 0 and (tonumber(existingRec.pvpRank) or 0) == 0)
                    or (type(skipMeta.arena) == "number" and skipMeta.arena > 0 and (tonumber(existingRec.arena) or 0) == 0)
                    or talentPending
                    or specPending
                    or missingGear
                if needsUpgrade then
                    clearSeededGUID(guid)
                    skipMeta.deferTooltipRefresh = true
                    queueRankSync(guid, resolved, freshEntry.revision.classToken, freshEntry.result, "inspect",
                        freshEntry.revision.level, skipMeta, freshEntry.revision)
                    -- The upgrade path re-queues the record from the cached
                    -- revision; persist its gear row too, or a record
                    -- restored into a fresh session keeps no gear row.
                    persistRemoteGear(guid, freshEntry.revision, remoteGearStamp(nil))
                    if namespace.Tooltips and type(namespace.Tooltips.RefreshIfBound) == "function" then
                        pcall(namespace.Tooltips.RefreshIfBound, guid)
                    end
                end
                return true
            end
        end
    end

    pruneStaleRemoteContexts(getScannerClock())
    remoteGeneration = remoteGeneration + 1
    local meta = {}
    snapshotRemoteMeta(meta, resolved, guid)
    local context = {
        guid = guid,
        generation = remoteGeneration,
        unit = resolved,
        pendingItems = {},
        itemsRev = curItemsRev,
        createdAt = getScannerClock(),
        meta = meta,
        capturedSlots = {},
    }
    remoteContexts[guid] = context
    remoteItemRevs[guid] = nil

    local began, evictedGUID = Cache.Begin(
        guid,
        context.generation,
        "inventory-ready"
    )
    if evictedGUID then
        remoteContexts[evictedGUID] = nil
        remoteItemRevs[evictedGUID] = nil
        clearSeededGUID(evictedGUID)
        clearQueuedAsync(evictedGUID)
    end
    if not began then
        remoteContexts[guid] = nil
        clearQueuedAsync(guid)
        return false
    end

    if canScheduleAsyncTimer() and isForeverBackgroundUnit(resolved, guid) then
        if enqueueAsyncCapture(guid) then
            return true
        end
    end

    clearQueuedAsync(guid)
    captureRemote(context)
    return true
end

-- Automatically enriches a player's leaderboard row if talent/spec data
-- settles right after INVENTORY_READY (or on a live target respec) without
-- re-scanning all 17 equipped item slots.
---@param ... TacoTipExtrasValue?
---@return boolean
function Scanner.HandleTalentsReady(...)
    local guid = select(2, ...) --[[@as string?]]
    local unit = select(3, ...) --[[@as string?]]
    if not initialized or not guid or not isRemotePlayerGUID(guid) then
        return false
    end
    local resolved = resolveRemoteUnit(guid, unit)
    if not resolved then
        return false
    end
    local freshEntry = (Cache.PeekFresh or Cache.GetFresh)(guid) --[[@as table?]]
    if type(freshEntry) ~= "table" then
        return false
    end
    local revision = freshEntry.revision --[[@as table?]]
    local result = freshEntry.result --[[@as table?]]
    if freshEntry.state ~= "complete"
        or type(revision) ~= "table"
        or type(result) ~= "table" then
        return false
    end
    local meta = {}
    snapshotRemoteMeta(meta, resolved, guid)
    local db = namespace.RankDB
    local existing = type(db) == "table" and type(db.GetRecord) == "function" and db.GetRecord(guid) or nil
    -- Talent/spec enrichment counts as missing only when the inspector
    -- cache can supply it right now (see the same-rev gate in
    -- HandleInventoryReady for why the supply check matters).
    local cachedForGate = nil
    if inspector and type(inspector.GetUnitData) == "function" then
        local okGate, cachedGate = pcall(inspector.GetUnitData, inspector, guid)
        if okGate and type(cachedGate) == "table" then
            cachedForGate = cachedGate
        end
    end
    local talentPending = existing ~= nil and existing.talentPoints == nil
        and cachedForGate ~= nil and type(cachedForGate.talentPoints) == "table"
    local specPending = existing ~= nil and existing.inspSpecID == nil
        and cachedForGate ~= nil and not isSecretValue(cachedForGate.specID)
        and type(cachedForGate.specID) == "number" and cachedForGate.specID > 0
    local foreverTreesPending = existing ~= nil and existing.foreverTrees == nil
        and cachedForGate ~= nil and type(cachedForGate.foreverTalents) == "table"
    local achievementsPending = existing ~= nil
        and (tonumber(existing.achievements) or 0) == 0
        and cachedForGate ~= nil and not isSecretValue(cachedForGate.achievements)
        and type(cachedForGate.achievements) == "number" and cachedForGate.achievements > 0
    if not existing or seededRecordGUIDs[guid] == true
            or (tonumber(existing.ilvl) or 0) <= 0
            or (tonumber(existing.classID) or 0) == 0
            or (type(meta.guild) == "string" and meta.guild ~= ""
                and (existing.guild or "") == "")
            -- Talents/spec may settle after INVENTORY_READY stored the row;
            -- re-queue while the cache supplies fields the row lacks.
            or talentPending
            or specPending
            or foreverTreesPending
            or achievementsPending then
        clearSeededGUID(guid)
        meta.deferTooltipRefresh = true
        queueRankSync(guid, resolved, revision.classToken, result, "inspect", revision.level, meta, revision)
        if type(db) == "table" and type(db.GetGear) == "function" and db.GetGear(guid) == nil then
            persistRemoteGear(guid, revision, remoteGearStamp(nil))
        end
        if namespace.Tooltips and type(namespace.Tooltips.RefreshIfBound) == "function" then
            pcall(namespace.Tooltips.RefreshIfBound, guid)
        end
        return true
    elseif type(db) == "table" and type(db.GetGear) == "function" and db.GetGear(guid) == nil then
        persistRemoteGear(guid, revision, remoteGearStamp(nil))
    end
    return false
end

---@param reason string?
---@return integer
function Scanner.BeginGeneration(reason)
    generation = generation + 1
    pendingItems = {}
    localFallbackGeneration = generation
    localFallbackActive = false
    localFallbackAttempt = 0
    transition({
        status = "pending",
        generation = generation,
        reason = reason or "scan-requested",
    })
    return generation
end

---@param targetGeneration integer
---@return boolean
function Scanner.RunGeneration(targetGeneration)
    if not initialized or targetGeneration ~= generation then
        return false
    end
    capture(targetGeneration)
    return true
end

---@param itemID integer?
---@param succeeded TacoTipExtrasValue?
---@return boolean
function Scanner.HandleItemDataLoad(itemID, succeeded)
    if next(pendingItems) == nil and next(remoteContexts) == nil then
        return false
    end
    if not itemID or not isPositiveInteger(itemID) then
        return false
    end

    local handled = false
    if pendingItems[itemID] == generation then
        handled = true
        local outcome = classifyLoadOutcome(succeeded)
        if outcome == false then
            pendingItems = {}
            transition({
                status = "unavailable",
                generation = generation,
                reason = "item-data-load-failed",
            })
        else
            -- outcome == nil (secret/unknown) takes the success path on
            -- purpose: clear the pending item and re-capture, so the next
            -- capture re-checks item data and either completes or re-pends.
            -- It must never be read as a failure.
            pendingItems[itemID] = nil
            local hasMoreItems = false
            for k in pairs(pendingItems) do
                if type(k) == "number" then
                    hasMoreItems = true
                    break
                end
            end
            if not hasMoreItems then
                pendingItems = {}
            end
            capture(generation)
        end
    end

    return handleRemoteItemDataLoad(itemID, succeeded --[[@as boolean]]) or handled
end

---@return table?
function Scanner.GetCurrent()
    return currentState
end

-- Re-evaluation failures (final silent-failure audit, MEDIUM).
--
-- The scorer is the one piece of the re-evaluation that can raise, and it is
-- the piece that decides the verdict. A raise used to leave the CACHED
-- verdict -- computed under the OLD policy -- exactly where it was, and the
-- caller (Options.lua's level-70 checkbox) discarded even the pcall's
-- boolean. The checkbox flipped, the setting was written, the metrics kept
-- the old verdict, and NOTHING said so: no message, no counter, nothing in
-- /ex debug.
--
-- So the failure is captured, COUNTED, and reported -- once, naming the
-- failure -- and the caller is told how many evaluations failed so it can
-- stop discarding the result.
local reevaluateErrors = 0
local lastReevaluateError = nil

-- Record one re-evaluation failure.
--
-- ONE line per re-evaluation, not one per entry: a scorer that raises raises
-- the same way for every cached entry, so a line per entry would be the same
-- message repeated N times. The counter still counts every one of them.
---@param err TacoTipExtrasValue?
---@param announce boolean?
local function recordReevaluateError(err, announce)
    reevaluateErrors = reevaluateErrors + 1
    lastReevaluateError = tostring(err)
    if announce
        and type(_G.DEFAULT_CHAT_FRAME) == "table"
        and type(_G.DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        pcall(_G.DEFAULT_CHAT_FRAME.AddMessage, _G.DEFAULT_CHAT_FRAME,
            "|cffff5555TacoTip Extras:|r score re-evaluation failed: "
                .. tostring(err)
                .. " (the metrics still show the previous result)")
    end
end

-- Re-evaluate the cached results under the CURRENT scoring policy.
--
-- The level-70 gate is part of the SCORED result, not of the render, so a
-- settings change cannot be honoured by re-rendering what is already cached:
-- the cached result was computed under the old policy, and it would keep
-- reading the old verdict -- "Unavailable" for a value the user has just
-- switched on, or a value the user has just switched off.
--
-- The revision is the immutable input, so the honest fix is to re-run the
-- scorer over the cached revision: no rescan, no re-inspection, no new item
-- data. The local scan and every cached remote entry are both re-evaluated,
-- because both are rendered by the same surfaces (the player tooltip and the
-- Character / Inspect summaries).
--
-- Returns TWO values: the number of results replaced, and the number of
-- evaluations that FAILED. The second value is what stops the caller from
-- discarding the outcome -- a caller that ignores it would go on believing
-- the toggle had taken effect.
---@return integer replaced, integer failed
function Scanner.Reevaluate()
    local policy = enhancementPolicy()
    local replaced = 0
    local failed = 0
    local announced = false

    -- The one place the scorer is called. A raise is captured, counted and
    -- reported here, and the entry is LEFT ALONE rather than replaced with
    -- something that is not a result.
    ---@param revision table
    ---@return table?
    local function evaluate(revision)
        local ok, result = pcall(Scoring.Evaluate, revision, policy)
        if not ok then
            failed = failed + 1
            recordReevaluateError(result, not announced)
            announced = true
            return nil
        end
        if type(result) ~= "table" then
            failed = failed + 1
            recordReevaluateError("the scorer returned no result", not announced)
            announced = true
            return nil
        end
        return result
    end

    if type(currentState) == "table"
        and currentState.status == "complete"
        and type(currentState.revision) == "table" then
        local result = evaluate(currentState.revision)
        if type(result) == "table" then
            generation = generation + 1
            currentState.generation = generation
            currentState.result = result
            replaced = replaced + 1
            for listener in pairs(listeners) do
                pcall(listener, currentState)
            end
        end
    end

    if type(Cache.ReevaluateAll) == "function" then
        -- The evaluator is the guarded one above, so Cache's own pcall cannot
        -- swallow the failure: the raise is already counted and reported by
        -- the time Cache sees it, and the entry is left alone because the
        -- guarded evaluator returns nil.
        local ok, count = pcall(Cache.ReevaluateAll, evaluate)
        if ok and type(count) == "number" then
            replaced = replaced + count
        elseif not ok then
            failed = failed + 1
            recordReevaluateError(count, not announced)
            announced = true
        end
    end

    return replaced, failed
end

-- Scan progress, for the status bars.
--
-- The signal already existed and was simply not published: transition() records
-- `pendingItemCount` on every state change, and the status says whether a scan
-- is running. Two callers (the leaderboard header and the Options page) need the
-- same shape, so it is computed once here rather than twice from internals.
--
-- `REQUIRED_SLOTS` is the denominator, not the number of pending ITEM ids: one
-- slot resolves to one item, so counting items against slots is the same scale.
-- The completeness rule matters -- a scan with nothing pending is COMPLETE even
-- if the status has not flipped yet, because otherwise the bar sits at 99% and
-- looks stuck.
---@return { status: string, generation: integer, pending: integer, total: integer, done: integer, percent: number, active: boolean }
function Scanner.GetProgress()
    local state = currentState or {}
    local status = state.status or "idle"
    local pending = tonumber(state.pendingItemCount) or 0
    local total = #REQUIRED_SLOTS
    if total <= 0 then
        total = 1
    end

    local done = total - pending
    if done < 0 then done = 0 end
    if done > total then done = total end

    local percent
    if pending == 0 and (status == "complete" or status == "unavailable") then
        percent = 1
    elseif status == "idle" then
        percent = 0
    else
        percent = done / total
    end

    return {
        status = status,
        generation = state.generation or 0,
        pending = pending,
        total = total,
        done = done,
        percent = percent,
        active = (status == "pending"),
    }
end

---@param listener fun(state: table)
---@return boolean
function Scanner.Subscribe(listener)
    if type(listener) ~= "function" then
        return false
    end
    listeners[listener] = true
    return true
end

---@param listener fun(state: table)
function Scanner.Unsubscribe(listener)
    listeners[listener] = nil
end

-- Debug accessor for the listener fan-out counter above (read-only). Printed
-- by /ex debug (Core.lua) and read by the harness.
---@return table
function Scanner.GetDebugState()
    return {
        listenerErrors = listenerErrors,
        lastListenerError = lastListenerError,
        reevaluateErrors = reevaluateErrors,
        lastReevaluateError = lastReevaluateError,
        captureErrors = captureErrors,
        lastCaptureError = lastCaptureError,
        remoteCacheSkips = remoteCacheSkips,
        remoteSeededCount = remoteSeededCount,
        staleContextsPruned = staleContextsPruned,
        asyncQueueDepth = math.max(0, #asyncCaptureQueue - asyncQueueHead + 1),
        asyncQueuedCount = asyncQueuedCount,
        asyncProcessedCount = asyncProcessedCount,
        asyncHoverPromotions = asyncHoverPromotions,
    }
end

function Scanner.InvalidateSeedQueue()
    seedQueue = {}
    seedCursor = 1
    seedActive = false
end

-- Asynchronously seeds Extras' session Cache + RankDB leaderboard from
-- LibForeverInspector.cache (including snapshots restored across /reload from
-- Core TacoTip's TacoTipConfig.recentCache). Builds the sorted worklist once
-- per sweep and advances an O(1) cursor per slice, skipping P2P broadcasting so
-- reloads never stall frames or flood addon chat.
---@type table<string, number>
local seededItemRevs = {}
---@type string[]
local seededItemRevOrder = {}
local seededItemRevCursor = 1
local seededItemRevCount = 0
local SEEDED_ITEM_REVS_MAX = 512

---@param maxSlice integer?
---@return integer seeded, integer remaining, boolean capacityBlocked
function Scanner.SeedFromInspectorCache(maxSlice)
    if not initialized
        or not inspector
        or type(inspector) ~= "table"
        or type(inspector.cache) ~= "table" then
        seedQueue = {}
        seedCursor = 1
        seedActive = false
        return 0, 0, false
    end
    pruneStaleRemoteContexts(getScannerClock())

    local limit = (type(maxSlice) == "number" and maxSlice > 0)
        and math.floor(maxSlice)
        or SEED_SLICE_LIMIT

    local db = namespace.RankDB
    local hasRankDB = type(db) == "table" and type(db.GetRecord) == "function"

    local queue = seedQueue
    if not seedActive or seedCursor > #queue then
        local playerOK, selfGUID = pcall(function()
            return type(UnitGUID) == "function" and UnitGUID("player") or nil
        end)
        if not playerOK or isSecretValue(selfGUID) then
            selfGUID = nil
        end

        local cacheMax = (type(Cache.MAX_ENTRIES) == "number" and Cache.MAX_ENTRIES > 0) and Cache.MAX_ENTRIES or 128
        local cacheUsed = (type(Cache.Count) == "function") and Cache.Count() or 0
        local cacheSaturated = cacheUsed >= cacheMax
        -- Free slots, not the raw cap: warm seeds must never evict rows that
        -- are already cached (Cache.Begin inserts then evicts the oldest).
        local cacheFree = math.max(0, cacheMax - cacheUsed)
        local eligible = {}
        local warmCount = 0
        for guid, cached in pairs(inspector.cache) do
            if isRemotePlayerGUID(guid)
                and (not selfGUID or not Core.SafeEquals(guid, selfGUID))
                and type(cached) == "table"
                and not isSecretValue(cached)
                and not cached.incomplete
                and type(cached.items) == "table"
                and next(cached.items) ~= nil
                and type(cached.time) == "number"
                and cached.time ~= 0
                and remoteContexts[guid] == nil then
                local curRev = (type(cached._itemsRev) == "number" and cached._itemsRev > 0) and cached._itemsRev or 1
                local cacheState = type(Cache.GetMeta) == "function" and Cache.GetMeta(guid) or nil
                local cacheHasRev = (cacheState == "complete") and remoteItemRevs[guid] == curRev
                local savedAt = (type(cached.savedAt) == "number" and cached.savedAt > 0) and cached.savedAt or 0
                local existingRec = hasRankDB and db.GetRecord(guid) or nil
                local dbMissingOrOlder = (existingRec == nil)
                    or (savedAt > 0 and type(existingRec.timestamp) == "number" and existingRec.timestamp < savedAt)
                local revChanged = (seededItemRevs[guid] ~= nil and seededItemRevs[guid] ~= curRev)
                local dbNeedsSeed = dbMissingOrOlder or revChanged

                if dbNeedsSeed then
                    eligible[#eligible + 1] = {
                        guid = guid,
                        cached = cached,
                        itemsRev = curRev,
                        savedAt = savedAt,
                        needsCachedRevision = cacheHasRev,
                    }
                elseif (not cacheHasRev and not cacheSaturated and warmCount < cacheFree) then
                    warmCount = warmCount + 1
                    eligible[#eligible + 1] = {
                        guid = guid,
                        cached = cached,
                        itemsRev = curRev,
                        savedAt = savedAt,
                        needsCachedRevision = cacheHasRev,
                    }
                end
            end
        end

        -- Sort oldest-first when > cacheMax so older entries persist into RankDB
        -- first and the newest 128 entries are processed last and remain hot in Cache.
        local oldestFirst = (#eligible > cacheMax)
        ---@param a { savedAt: number, guid: string }
        ---@param b { savedAt: number, guid: string }
        ---@return boolean
        table.sort(eligible, function(a, b)
            if a.savedAt ~= b.savedAt then
                if oldestFirst then
                    return a.savedAt < b.savedAt
                end
                return a.savedAt > b.savedAt
            end
            return a.guid < b.guid
        end)
        queue = eligible
        seedQueue = queue
        seedCursor = 1
        seedActive = (#queue > 0)
    end

    if #queue == 0 or seedCursor > #queue then
        seedQueue = {}
        seedCursor = 1
        seedActive = false
        if seedDirty then
            seedDirty = false
            if namespace.RankBrowser
                and type(namespace.RankBrowser.UpdateUI) == "function" then
                pcall(namespace.RankBrowser.UpdateUI)
            end
            local dashRefresh = rawget(_G, "TacoTip_RefreshExtrasLeaderboardUI") --[[@as function?]]
            if type(dashRefresh) == "function" then
                pcall(dashRefresh)
            end
        end
        return 0, 0, false
    end

    local processed = 0
    local seeded = 0
    local capacityBlocked = false
    local deferredBlocked = {}
    while processed < limit and seedCursor <= #queue do
        local entry = queue[seedCursor]
        -- Deliberately no queue[seedCursor] = nil: the sweep's remaining
        -- count and cursor guards read #queue, which is undefined once the
        -- array has nil holes (and can hit 0 with live entries behind the
        -- hole, discarding the rest of the sweep).
        seedCursor = seedCursor + 1
        processed = processed + 1

        if type(entry) == "table"
            and remoteContexts[entry.guid] == nil
            and type(inspector.cache[entry.guid]) == "table" then
            local meta = {
                skipBroadcast = true,
                savedAt = entry.savedAt,
                deferTooltipRefresh = true,
            }
            snapshotRemoteMeta(meta, entry.guid, entry.guid)

            local existingRev = seededItemRevs[entry.guid]
            if existingRev == nil then
                if seededItemRevCount >= SEEDED_ITEM_REVS_MAX then
                    local evict = seededItemRevOrder[seededItemRevCursor]
                    if type(evict) == "string" and seededItemRevs[evict] ~= nil then
                        seededItemRevs[evict] = nil
                        seededItemRevCount = seededItemRevCount - 1
                    end
                end
                seededItemRevOrder[seededItemRevCursor] = entry.guid
                seededItemRevCursor = (seededItemRevCursor % SEEDED_ITEM_REVS_MAX) + 1
                seededItemRevCount = seededItemRevCount + 1
            end
            seededItemRevs[entry.guid] = entry.itemsRev

            local freshEntry = (entry.needsCachedRevision and (Cache.PeekFresh or Cache.GetFresh)(entry.guid) or nil) --[[@as table?]]
            if type(freshEntry) == "table" and type(freshEntry.revision) == "table" then
                markSeededGUID(entry.guid)
                queueRankSync(
                    entry.guid,
                    entry.guid,
                    freshEntry.revision.classToken,
                    freshEntry.result,
                    "recent-restore",
                    freshEntry.revision.level,
                    meta,
                    freshEntry.revision
                )
                if namespace.RankDB and type(namespace.RankDB.GetGear) == "function"
                    and namespace.RankDB.GetGear(entry.guid) == nil then
                    persistRemoteGear(entry.guid, freshEntry.revision,
                        remoteGearStamp({ sourceTag = "recent-restore", meta = meta }))
                end
                seeded = seeded + 1
                remoteSeededCount = remoteSeededCount + 1
            else
                -- Re-check capacity per entry, not per slice: earlier entries
                -- in this same slice may have consumed the last free slot, and
                -- Cache.Begin would then evict a live cached row. A guid the
                -- cache ALREADY holds is exempt: Begin replaces it in place
                -- without growing the count or evicting anyone, and blocking it
                -- would stall the restored row forever and hold up the queue.
                -- An uncached GUID cannot be begun while the cache is full
                -- without evicting a live row. Defer it for a later sweep and
                -- keep scanning: a later already-cached GUID replaces its own
                -- row in place, needs no free slot, and must not be stranded
                -- behind this blocked entry.
                local countFn = Cache.Count
                local maxNow = (type(Cache.MAX_ENTRIES) == "number" and Cache.MAX_ENTRIES > 0) and Cache.MAX_ENTRIES or 128
                local alreadyCached = (type(Cache.Peek) == "function") and (Cache.Peek(entry.guid) ~= nil)
                if type(countFn) == "function" and countFn() >= maxNow and not alreadyCached then
                    capacityBlocked = true
                    deferredBlocked[#deferredBlocked + 1] = entry
                else
                    markSeededGUID(entry.guid)
                    remoteGeneration = remoteGeneration + 1
                    local context = {
                        guid = entry.guid,
                        generation = remoteGeneration,
                        unit = entry.guid,
                        pendingItems = {},
                        itemsRev = entry.itemsRev,
                        createdAt = getScannerClock(),
                        sourceTag = "recent-restore",
                        meta = meta,
                        capturedSlots = {},
                    }
                    remoteContexts[entry.guid] = context
                    remoteItemRevs[entry.guid] = nil
                    local began, evictedGUID = Cache.Begin(entry.guid, context.generation, "recent-restore")
                    if evictedGUID then
                        remoteContexts[evictedGUID] = nil
                        remoteItemRevs[evictedGUID] = nil
                        clearSeededGUID(evictedGUID)
                        clearQueuedAsync(evictedGUID)
                    end
                    if began then
                        clearQueuedAsync(entry.guid)
                        captureRemote(context)
                        seeded = seeded + 1
                        remoteSeededCount = remoteSeededCount + 1
                    else
                        remoteContexts[entry.guid] = nil
                    end
                end
            end
        end
    end

    if #deferredBlocked > 0 then
        local nextQueue = deferredBlocked
        for idx = seedCursor, #queue do
            nextQueue[#nextQueue + 1] = queue[idx]
        end
        seedQueue = nextQueue
        queue = nextQueue
        seedCursor = 1
        seedActive = true
    end

    local remaining = math.max(0, #queue - seedCursor + 1)
    if remaining == 0 then
        seedQueue = {}
        seedCursor = 1
        seedActive = false
        capacityBlocked = false
    end
    if seeded > 0 then
        seedDirty = true
    end
    if remaining == 0 and seedDirty then
        seedDirty = false
        if namespace.RankBrowser
            and type(namespace.RankBrowser.UpdateUI) == "function" then
            pcall(namespace.RankBrowser.UpdateUI)
        end
        local dashRefresh = rawget(_G, "TacoTip_RefreshExtrasLeaderboardUI") --[[@as function?]]
        if type(dashRefresh) == "function" then
            pcall(dashRefresh)
        end
    end

    return seeded, remaining, capacityBlocked
end

-- Breaks the 300s "item-data-timeout" / unavailable deadlock when hovering a
-- player whose gear items later arrive in the client cache.
---@param guid string?
---@param unit string?
---@return boolean
function Scanner.PromotePendingRemote(guid, unit)
    if not initialized or not guid or not isRemotePlayerGUID(guid) then
        return false
    end
    local context = remoteContexts[guid]
    if not context or not remoteContextIsCurrent(context) then
        clearQueuedAsync(guid)
        return false
    end
    if not asyncCaptureQueued[guid] then
        if type(context.pendingItems) ~= "table" or next(context.pendingItems) == nil then
            return false
        end
        local cItem = _G.C_Item
        if type(cItem) ~= "table" or type(cItem.IsItemDataCachedByID) ~= "function" then
            return false
        end
        for itemID, itemGen in pairs(context.pendingItems) do
            if itemGen == context.generation then
                local okC, isCached = pcall(cItem.IsItemDataCachedByID, itemID)
                if not okC or isCached ~= true then
                    return false
                end
            end
        end
    end
    if unitMatchesRemoteGUID(unit, guid) then
        context.unit = unit
    else
        local resolved = resolveRemoteUnit(guid, unit)
        if resolved then
            context.unit = resolved
        end
    end
    clearQueuedAsync(guid)
    asyncHoverPromotions = asyncHoverPromotions + 1
    captureRemote(context)
    return true
end

---@param guid string?
---@param unit string?
---@param requireFresh boolean?
---@return boolean
function Scanner.RetryUnavailableRemote(guid, unit, requireFresh)
    if not initialized
        or not guid
        or not isRemotePlayerGUID(guid)
        or remoteContexts[guid] ~= nil
        or not inspector
        or type(inspector) ~= "table"
        or type(inspector.GetUnitData) ~= "function" then
        return false
    end
    -- Cooldown BEFORE the inspector reads: a hover that is still in its 4s
    -- per-GUID cooldown must not pay for GetUnitData / GetCacheStatus or the
    -- cooldown-table prune below.
    local now = getScannerClock()
    local nextAllowed = retryCooldownAt[guid]
    if type(nextAllowed) == "number" and now > 0 and now < nextAllowed then
        return false
    end
    local okData, cached = pcall(inspector.GetUnitData, inspector, guid)
    if not okData or not hasCompleteInspectorSnapshot(cached) then
        return false
    end
    if requireFresh and type(inspector.GetCacheStatus) == "function" then
        local okSt, cacheStatus = pcall(inspector.GetCacheStatus, inspector, guid)
        if not okSt or cacheStatus ~= "fresh" then
            return false
        end
    end
    local count = 0
    for k, ts in pairs(retryCooldownAt) do
        if type(ts) == "number" and now > 0 and now >= ts then
            retryCooldownAt[k] = nil
        else
            count = count + 1
        end
    end
    if count >= RETRY_COOLDOWN_CAP then
        local ordered = {}
        for k, ts in pairs(retryCooldownAt) do
            ordered[#ordered + 1] = { key = k, ts = type(ts) == "number" and ts or 0 }
        end
        ---@param a { key: string, ts: number }
        ---@param b { key: string, ts: number }
        ---@return boolean
        table.sort(ordered, function(a, b) return a.ts < b.ts end)
        for i = 1, math.floor(#ordered / 2) do
            retryCooldownAt[ordered[i].key] = nil
        end
    end
    retryCooldownAt[guid] = (now > 0) and (now + RETRY_UNAVAILABLE_COOLDOWN) or 0
    return Scanner.HandleInventoryReady("INVENTORY_READY", guid, true, unit or guid)
end

---@param guid string?
---@return TacoTipExtrasCacheEntry?
function Scanner.GetRemote(guid)
    return Cache.Get(guid)
end

---@param guid string?
---@return TacoTipExtrasCacheEntry?
function Scanner.GetFreshRemote(guid)
    return Cache.GetFresh(guid)
end

---@param listener fun(guid: string, snapshot: TacoTipExtrasCacheEntry?)
---@param readOnly boolean?
---@return boolean
function Scanner.SubscribeRemote(listener, readOnly)
    return Cache.Subscribe(listener, readOnly)
end

---@param listener fun(guid: string, snapshot: TacoTipExtrasCacheEntry?)
function Scanner.UnsubscribeRemote(listener)
    Cache.Unsubscribe(listener)
end
