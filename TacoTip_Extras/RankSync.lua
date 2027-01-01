local _, namespace = ...

if type(namespace) ~= "table" then
    return
end

local RankSync = {}
namespace.RankSync = RankSync
local Core = namespace.Core

local PREFIX = "TACO_GS_SYNC"
local CHANNEL_NAME = "ttgssync"
local CHANNEL_PASSWORD = "tt_sync_pass_tbc"
local THROTTLE_INTERVAL = 1.5
local MAX_BURST = 3

-- The outbound size door. An addon message dies at 255 bytes on the engine
-- side, and the audit re-measured a 319-byte S and a 327-byte record once the
-- planned fields land (expansion audit §3.2). 240 leaves the "S;<id>;" /
-- "T;<id>;" framing real headroom and is enforced at ENQUEUE time: a message
-- that cannot be sent must never enter the queue, because a queued too-long
-- message is a send failure discovered only after it evicts real traffic (the
-- queue is FIFO with a 50-message cap).
local MAX_PAYLOAD_BYTES = 240

-- SendAddonMessageResult values rawSend reacts to. Verified identical on all
-- five client branches at
-- /home/sam/wow-ui-source/Interface/AddOns/Blizzard_APIDocumentationGenerated/
-- ChatConstantsDocumentation.lua:151-163 (forever branch :154-166):
--   0 Success, 3 AddonMessageThrottle, 7 InvalidChannel, 8 ChannelThrottle.
-- Everything else is counted as sendOther; a nil result is the classic-family
-- legacy SendAddonMessage global that returns nothing at all.
local RESULT_SUCCESS = 0
local RESULT_THROTTLE = 3
local RESULT_LOCKDOWN = 11
local RESULT_INVALID_CHANNEL = 7
local RESULT_CHANNEL_THROTTLE = 8

local sendQueue = {}
-- Forward declarations: the send path (below) releases an outbound G;'s
-- throttle when a queued copy is dropped; the gear block defines them.
local trackGearQueryQueued, releaseGearQuery
local tokens = MAX_BURST
local lastTokenTime = 0
local transportRetryAfter = {}
local queueWakeupScheduled = false
local inProcessQueue = false
local prefixRegistered = false
local prefixResult = "unregistered"

-- Channel transport state machine. "channelID is a number" used to be the only
-- fact carried (one global, set once at join); but on the Classic family the
-- join can succeed and addon traffic on the channel can still fail -- so
-- whether the channel CARRIES is a different, separately-verified fact
-- (expansion audit §6.2 Stage 1 item 2; Blizzard removed addon traffic on
-- channels there). The state is proven by a real send of a one-line probe
-- whose payload kind peers ignore silently.
local channel = {
    state = "idle",  -- idle (never probed) | probing | active | dead
    id = nil,        -- resolved GetChannelName number, or nil
    failures = 0,    -- consecutive throttle strikes observed on probes
    nextProbeAt = 0, -- uptime after which a dead channel may re-probe
}
local PROBE_RECHECK_SECONDS = 120
local PROBE_MAX_THROTTLE_STRIKES = 3
local probeCounter = 0

-- Outcome counters, surfaced through /ex debug (audit §6.2 Stage 1 item 3).
-- Lazy keys: every bucket starts empty and only appears once it fires.
local outcomes = {}

-- The last reason a peer record was refused, and the last kind of message the
-- send queue evicted (final hunter M-5 / M-6). Both are the "why", and a
-- count without a reason is not something a user can act on.
local lastRecordRejectedReason = nil
local lastEvictedKind = nil

---@class TacoTipExtrasSyncSession : TacoTipExtrasSyncProgress
---@field startedAt number
---@field finishedAt number
---@field token integer

---@type TacoTipExtrasSyncSession
local syncSession = {
    active = false,
    status = "idle", -- "idle" | "syncing" | "complete" | "failed"
    percent = 0,
    sent = 0,
    queued = 0,
    received = 0,
    stored = 0,
    dispatched = 0,
    failedSends = 0,
    transports = 0,
    startedAt = 0,
    finishedAt = 0,
    message = "",
    reason = nil,
    token = 0,
}

---@param isTerminal boolean?
local function notifySyncProgress(isTerminal)
    local browser = namespace.RankBrowser
    if type(browser) == "table" then
        if type(browser.RefreshProgress) == "function" then
            pcall(browser.RefreshProgress)
        end
        if isTerminal and type(browser.UpdateUI) == "function" then
            pcall(browser.UpdateUI)
        end
    end
    local dashProg = rawget(_G, "TacoTip_RefreshExtrasSyncProgress") --[[@as function?]]
    if type(dashProg) == "function" then
        pcall(dashProg)
        if isTerminal then
            local dashRefresh = rawget(_G, "TacoTip_RefreshExtrasLeaderboardUI") --[[@as function?]]
            if type(dashRefresh) == "function" then
                pcall(dashRefresh)
            end
        end
    elseif isTerminal then
        local dashRefresh = rawget(_G, "TacoTip_RefreshExtrasLeaderboardUI") --[[@as function?]]
        if type(dashRefresh) == "function" then
            pcall(dashRefresh)
        end
    end
end

---@class TacoTipExtrasSyncProgress
---@field active boolean
---@field status string
---@field percent number
---@field sent integer
---@field queued integer
---@field received integer
---@field stored integer
---@field dispatched integer
---@field failedSends integer
---@field transports integer
---@field message string
---@field reason string?

---@return TacoTipExtrasSyncProgress
function RankSync.GetSyncProgress()
    return {
        active = syncSession.active == true,
        status = syncSession.status or "idle",
        percent = syncSession.percent or 0,
        sent = syncSession.sent or 0,
        queued = syncSession.queued or 0,
        received = syncSession.received or 0,
        stored = syncSession.stored or 0,
        dispatched = syncSession.dispatched or 0,
        failedSends = syncSession.failedSends or 0,
        transports = syncSession.transports or 0,
        message = syncSession.message or "",
        reason = syncSession.reason,
    }
end

-- The first-login hole (earlier review §3.6, expansion audit §3.1): the local
-- record only ever travels when gear CHANGES. A fresh install joined the sync
-- channel with nothing on the wire, so peers who logged in after it had no way
-- to ever see that player on their board. The fix is a memory: whenever a
-- record broadcast runs while the channel cannot carry, remember it, and the
-- moment the channel is shown to carry again, push the local record ONCE
-- (audit §6.2 Stage 1 item 5).
local pendingSelfBroadcast = false
local selfBroadcastDone = false

local syncFrame = rawget(_G, "CreateFrame") and _G.CreateFrame("Frame")

---@return number
local function getClock()
    local g = _G
    if type(g["GetTime"]) == "function" then
        local ok, t = pcall(g["GetTime"])
        if ok and type(t) == "number" then
            return t
        end
    end
    return 0
end

---@param name string
local function countOutcome(name)
    outcomes[name] = (outcomes[name] or 0) + 1
end

local function registerPrefix()
    local cChat = rawget(_G, "C_ChatInfo") --[[@as table?]]
    if type(cChat) == "table" and type(cChat.RegisterAddonMessagePrefix) == "function" then
        local ok, res = pcall(cChat.RegisterAddonMessagePrefix, PREFIX)
        if not ok then
            prefixRegistered = false
            prefixResult = "error"
        elseif res == true or res == 0 then
            prefixRegistered = true
            prefixResult = "ok"
        elseif res == 1 then
            prefixRegistered = true
            prefixResult = "duplicate"
        elseif res == 2 then
            prefixRegistered = false
            prefixResult = "invalid"
        elseif res == 3 then
            prefixRegistered = false
            prefixResult = "max_prefixes"
        elseif res == false then
            prefixRegistered = false
            prefixResult = "refused"
        else
            prefixRegistered = true
            prefixResult = tostring(res or "ok")
        end
    elseif type(rawget(_G, "RegisterAddonMessagePrefix")) == "function" then
        local ok, res = pcall(_G["RegisterAddonMessagePrefix"], PREFIX)
        if not ok then
            prefixRegistered = false
            prefixResult = "error"
        elseif res == false then
            prefixRegistered = false
            prefixResult = "refused"
        else
            prefixRegistered = true
            prefixResult = "ok"
        end
    end
end

---@param cName string
local function suppressChannelFromChat(cName)
    local g = _G
    local removeChan = rawget(g, "ChatFrame_RemoveChannel") --[[@as function?]]
    local removeGroup = rawget(g, "ChatFrame_RemoveChannelGroup") --[[@as function?]]
    for i = 1, 10 do
        local frameName = "ChatFrame" .. tostring(i)
        local cf = rawget(g, frameName) --[[@as table?]]
        if cf then
            if type(removeChan) == "function" then
                pcall(removeChan, cf, cName)
            end
            if type(cf.RemoveChannel) == "function" then
                pcall(cf.RemoveChannel, cf, cName)
            end
            if type(removeGroup) == "function" then
                pcall(removeGroup, cf, cName)
            end
            -- The Remove* calls above leave the channel listed in the chat
            -- tab's channel lists on clients that track membership there;
            -- purge the entry by hand (case-insensitive plain match, the same
            -- shape filterChannelNotice uses) so the sync channel does not
            -- linger as a visible tab entry after suppression.
            if type(cf.channelList) == "table" then
                for idx, val in pairs(cf.channelList --[[@as table<integer, string>]]) do
                    if type(val) == "string" and val:lower() == cName:lower() then
                        cf.channelList[idx] = nil
                        if type(cf.zoneChannelList) == "table" then
                            cf.zoneChannelList[idx] = nil
                        end
                    end
                end
            end
        end
        local removeWin = rawget(g, "RemoveChatWindowChannel") --[[@as function?]]
        if type(removeWin) == "function" then
            pcall(removeWin, i, cName)
        end
    end
end

---@param ... TacoTipExtrasValue?
---@return boolean
local function filterChannelNotice(...)
    local msg = select(3, ...) --[[@as string?]]
    local channelName = select(11, ...) --[[@as string?]]
    if channelName and not Core.IsSecretValue(channelName) and type(channelName) == "string"
        and channelName:lower():find(CHANNEL_NAME:lower(), 1, true) then
        return true
    end
    if msg and not Core.IsSecretValue(msg) and type(msg) == "string"
        and msg:lower():find(CHANNEL_NAME:lower(), 1, true) then
        return true
    end
    return false
end

---@param ... TacoTipExtrasValue?
---@return boolean
local function filterChannelChat(...)
    local channelName = select(11, ...) --[[@as string?]]
    if channelName and not Core.IsSecretValue(channelName) and type(channelName) == "string"
        and channelName:lower():find(CHANNEL_NAME:lower(), 1, true) then
        return true
    end
    return false
end

local cfUtil = rawget(_G, "ChatFrameUtil") --[[@as table?]]
local addMsgFilter = (type(cfUtil) == "table" and type(cfUtil.AddMessageEventFilter) == "function"
    and cfUtil.AddMessageEventFilter)
    or (rawget(_G, "ChatFrame_AddMessageEventFilter") --[[@as function?]])
if type(addMsgFilter) == "function" then
    pcall(addMsgFilter, "CHAT_MSG_CHANNEL_NOTICE", filterChannelNotice)
    pcall(addMsgFilter, "CHAT_MSG_CHANNEL_NOTICE_USER", filterChannelNotice)
    pcall(addMsgFilter, "CHAT_MSG_CHANNEL", filterChannelChat)
end

local function hideSyncChannelFromList(listFrame)
    if type(listFrame) ~= "table" then
        return
    end
    local targetLower = CHANNEL_NAME:lower()
    ---@param btn table?
    local function maybeHideButton(btn)
        if type(btn) ~= "table" then
            return
        end
        if type(btn.IsForbidden) == "function" then
            local okF, fVal = pcall(btn.IsForbidden, btn)
            if not okF or Core.IsSecretValue(fVal) or fVal == true then
                return
            end
        end
        local name = btn.channelName
        if (type(name) ~= "string" or Core.IsSecretValue(name)) and type(btn.GetChannelName) == "function" then
            local okN, n = pcall(btn.GetChannelName, btn)
            if okN then name = n end
        end
        if type(name) == "string" and not Core.IsSecretValue(name) and name:lower() == targetLower then
            if type(btn.Hide) == "function" then
                pcall(btn.Hide, btn)
            end
        end
    end
    local pool = rawget(listFrame, "textChannelButtonPool")
    if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
        local okEnum, iter, state, init = pcall(pool.EnumerateActive, pool)
        if okEnum and type(iter) == "function" then
            for btn in iter, state, init do
                maybeHideButton(btn)
            end
            return
        end
    end
    if type(listFrame.GetChildren) == "function" then
        local okChildren, children = pcall(function() return { listFrame:GetChildren() } end)
        if okChildren and type(children) == "table" then
            for i = 1, #children do
                maybeHideButton(children[i])
            end
        end
    end
end

if type(_G.hooksecurefunc) == "function"
    and type(_G.ChannelFrame) == "table"
    and type(_G.ChannelFrame.ChannelList) == "table"
    and type(_G.ChannelFrame.ChannelList.Update) == "function" then
    pcall(_G.hooksecurefunc, _G.ChannelFrame.ChannelList, "Update", hideSyncChannelFromList)
end

if type(_G.SlashCmdList) == "table" then
    _G["SLASH_TTGSSYNC1"] = "/ttgssync"
    _G.SlashCmdList["TTGSSYNC"] = function()
        if type(RankSync.SyncNow) == "function" then
            pcall(RankSync.SyncNow, true)
        end
    end
end

local channelRemovedByUser = false

-- Is addon chat communication restricted RIGHT NOW?
--
-- JoinChannelByName and LeaveChannelByName are protected channel operations.
-- AN ACTIVE CHAT RESTRICTION BLOCKS THEM, and pcall cannot prevent that: the
-- engine raises ADDON_ACTION_BLOCKED (reported against "UNKNOWN()", because the
-- protected target is not named for the add-on) before the Lua call returns.
-- Reported in game entering a PvP match:
--
--   [ADDON_ACTION_BLOCKED] AddOn 'TacoTip_Extras' tried to call the protected
--   function 'UNKNOWN()'.
--   [TacoTip_Extras/RankSync.lua]:324 in function <RankSync.lua:310>
--   [TacoTip_Extras/RankSync.lua]:2229 in function <RankSync.lua:2201>
--
-- which is exactly the pcall(JoinChannelByName) in joinSyncChannel. The only
-- safe fix is to never MAKE the protected call while the restriction is
-- active -- the same rule this repo already applies to _G.PlaySound detours
-- and protected calls generally.
--
-- C_RestrictedActions.IsAddOnRestrictionActive is documented as returning
-- false while ADDON_RESTRICTION_STATE_CHANGED is dispatching, so callers defer
-- through a zero-delay timer instead of trusting an answer read mid-dispatch.
-- A refusal or a secret answer is treated as RESTRICTED (fail closed): making
-- the blocked call is worse than skipping one sync attempt.
local ENUM_CHAT_RESTRICTION = nil

-- Resolve lazily rather than once at file scope: the enum table is present on
-- the modern clients and absent on the classic family, and a value cached as
-- "absent" at load would never recover if the client exposes it later. In game
-- this is a table lookup per sync attempt, not a per-frame cost.
---@return integer?
local function chatRestrictionType()
    if (ENUM_CHAT_RESTRICTION ~= nil) then
        return ENUM_CHAT_RESTRICTION
    end
    local enums = rawget(_G, "Enum") --[[@as table?]]
    local restrictionTypes = (type(enums) == "table" and enums.AddOnRestrictionType or nil) --[[@as table?]]
    if type(restrictionTypes) == "table" and type(restrictionTypes.Chat) == "number" then
        ENUM_CHAT_RESTRICTION = restrictionTypes.Chat --[[@as integer]]
    end
    return ENUM_CHAT_RESTRICTION
end

---@return boolean
local function isChatRestricted()
    local restrictionType = chatRestrictionType()
    if restrictionType == nil then
        return false
    end
    local restrictedActions = rawget(_G, "C_RestrictedActions") --[[@as table?]]
    if not restrictedActions or type(restrictedActions) ~= "table"
        or type(restrictedActions.IsAddOnRestrictionActive) ~= "function" then
        return false
    end
    local ok, active = pcall(restrictedActions.IsAddOnRestrictionActive, restrictionType)
    if not ok or Core.IsSecretValue(active) then
        return true
    end
    return active == true
end

RankSync.IsChatRestricted = isChatRestricted

local function removeSyncChannelIfMade()
    local g = _G
    -- A protected leave during an active chat restriction blocks and raises
    -- ADDON_ACTION_BLOCKED, so skip the whole removal and retry later.
    if (isChatRestricted()) then
        return false
    end
    local leaveByName = rawget(g, "LeaveChannelByName") --[[@as function?]]
    local leaveById = rawget(g, "LeaveChannelByLocalID") --[[@as function?]]
    local getChan = rawget(g, "GetChannelName") --[[@as function?]]
    local cChat = rawget(g, "C_ChatInfo") --[[@as table?]]
    local canLeave = (type(leaveByName) == "function")
        or (type(leaveById) == "function")
        or (type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function")

    if not canLeave or type(getChan) ~= "function" then
        return false
    end

    local removed = false

    -- Check if ttgssync accidentally occupied a protected slot (1..4); leave
    -- only if it sits in 1..4 so valid high slots (5+) keep carrying sync traffic.
    ---@type boolean, integer|string?, string?
    local okName, idByName, nameByName = pcall(getChan, CHANNEL_NAME)
    if okName and type(idByName) == "number" and idByName > 0 and idByName <= 4 then
        if type(leaveByName) == "function" then
            pcall(leaveByName, CHANNEL_NAME)
            if type(nameByName) == "string" and nameByName ~= "" then
                pcall(leaveByName, nameByName)
            end
        end
        if type(leaveById) == "function" then
            pcall(leaveById, idByName)
        end
        if type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function" then
            pcall(cChat.LeaveChannelByName, CHANNEL_NAME)
        end
        removed = true
    end

    -- Check protected channel slots (1..4) to catch ttgssync if sitting in slot 1-4
    for slot = 1, 4 do
        ---@type boolean, integer|string?, string?
        local okSlot, slotId, slotName = pcall(getChan, slot)
        if okSlot then
            local isTtg = false
            if type(slotName) == "string" and not Core.IsSecretValue(slotName) and slotName:lower():find(CHANNEL_NAME:lower(), 1, true) then
                isTtg = true
            elseif type(slotId) == "string" and not Core.IsSecretValue(slotId) and slotId:lower():find(CHANNEL_NAME:lower(), 1, true) then
                isTtg = true
            end
            if isTtg then
                if type(leaveByName) == "function" then
                    pcall(leaveByName, CHANNEL_NAME)
                    if type(slotName) == "string" and not Core.IsSecretValue(slotName) and slotName ~= "" then
                        pcall(leaveByName, slotName)
                    end
                end
                if type(leaveById) == "function" then
                    pcall(leaveById, slot)
                end
                if type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function" then
                    pcall(cChat.LeaveChannelByName, CHANNEL_NAME)
                end
                removed = true
            end
        end
    end

    if removed then
        channel.id = nil
        channel.state = "dead"
        suppressChannelFromChat(CHANNEL_NAME)
    end
    return removed
end

---@return boolean
local function isAddonEnabled()
    local s = Core.GetSettings and Core.GetSettings()
    if type(s) == "table" and s.enabled == false then
        return false
    end
    return true
end

local function isGuildOnlySync()
    local s = Core.GetSettings and Core.GetSettings()
    return type(s) == "table" and type(s.sync) == "table" and s.sync.guildOnly == true
end

---@return boolean
function RankSync.IsGuildOnly()
    return isGuildOnlySync()
end

---@param enabled boolean?
---@return boolean
function RankSync.SetGuildOnly(enabled)
    local s = Core.GetSettings and Core.GetSettings()
    if type(s) == "table" then
        if type(s.sync) ~= "table" then
            s.sync = {}
        end
        s.sync.guildOnly = enabled == true
    end
    if enabled == true then
        if channel.id and not isChatRestricted() then
            local leaveByName = rawget(_G, "LeaveChannelByName") --[[@as function?]]
            if type(leaveByName) == "function" then
                pcall(leaveByName, CHANNEL_NAME)
            end
        end
        channel.id = nil
        channel.state = "guild_only"
        transportRetryAfter["CHANNEL"] = nil
        for i = #sendQueue, 1, -1 do
            local item = sendQueue[i]
            if type(item) == "table" and item.chatType == "CHANNEL" then
                if item.gearQueryGuid then
                    releaseGearQuery(item.gearQueryGuid, false)
                end
                table.remove(sendQueue, i)
            end
        end
    elseif channel.state == "guild_only" then
        channel.state = "unknown"
    end
    return isGuildOnlySync()
end

rawset(_G, "TacoTipExtrasSetGuildOnlySync", RankSync.SetGuildOnly)
rawset(_G, "TacoTipExtrasIsGuildOnlySync", RankSync.IsGuildOnly)

local function joinSyncChannel()
    local g = _G
    local leaveByName = rawget(g, "LeaveChannelByName") --[[@as function?]]
    local leaveById = rawget(g, "LeaveChannelByLocalID") --[[@as function?]]
    local getChan = rawget(g, "GetChannelName") --[[@as function?]]
    local cChat = rawget(g, "C_ChatInfo") --[[@as table?]]

    -- Never issue the protected join while addon chat is restricted. Returns
    -- false so the caller can pause the session instead of retrying into a
    -- blocked call (see isChatRestricted above for the in-game report).
    if (isChatRestricted()) then
        channel.restricted = true
        return false
    end
    channel.restricted = nil

    if isGuildOnlySync() then
        channel.id = nil
        channel.state = "guild_only"
        transportRetryAfter["CHANNEL"] = nil
        for i = #sendQueue, 1, -1 do
            local item = sendQueue[i]
            if type(item) == "table" and item.chatType == "CHANNEL" then
                if item.gearQueryGuid then
                    releaseGearQuery(item.gearQueryGuid, false)
                end
                table.remove(sendQueue, i)
            end
        end
        return true
    end

    -- If the channel was already made before or purged, remove it and do not rejoin
    if removeSyncChannelIfMade() or channelRemovedByUser then
        return true
    end

    local joinFunc = rawget(g, "JoinChannelByName") --[[@as function?]]
    if type(joinFunc) == "function" then
        pcall(joinFunc, CHANNEL_NAME, CHANNEL_PASSWORD, nil)
    end
    -- Re-resolve from zero every join instead of layering onto the last good
    -- value: a join that lands without effect (GetChannelName still 0/nil) used
    -- to leave the STALE id live, so addon traffic kept being aimed at a
    -- channel we were no longer in.
    ---@type number?
    local resolved = nil
    if type(getChan) == "function" then
        local ok, id = pcall(getChan, CHANNEL_NAME)
        if ok and not Core.IsSecretValue(id) and type(id) == "number" and id > 0 then
            resolved = id
        end
    end

    -- If the channel occupied slot 1..4 (e.g. hijacking General chat), IMMEDIATELY leave and kill it!
    if resolved and resolved <= 4 then
        if type(leaveByName) == "function" then
            pcall(leaveByName, CHANNEL_NAME)
        end
        if type(leaveById) == "function" then
            pcall(leaveById, resolved)
        end
        if type(cChat) == "table" and type(cChat.LeaveChannelByName) == "function" then
            pcall(cChat.LeaveChannelByName, CHANNEL_NAME)
        end
        suppressChannelFromChat(CHANNEL_NAME)
        channel.id = nil
        channel.state = "dead"
        channelRemovedByUser = true
        return
    end

    channel.id = resolved
    if resolved then
        suppressChannelFromChat(CHANNEL_NAME)
    end
    return true
end

-- The channel participates only while its id is known and the state machine
-- has not killed it. Every send site routes through this one gate.
local function channelSendTarget()
    if isGuildOnlySync() then return nil end
    if not (channel.id and channel.id > 0) then return nil end
    if channel.state == "dead" then return nil end
    return tostring(channel.id)
end

-- Class token by numeric id, the inverse of Scanner's CLASS_IDS. The wire
-- carries classID (canonical, language-independent); the class-name string
-- stays OFF the wire. Ingest derives the token so storage, indices and the
-- tooltip keep working; render prefers the same map with the stored string
-- as fallback.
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

---@param classID integer?
---@return string
local function classTokenFromID(classID)
    if not classID then return "UNKNOWN" end
    return CLASS_TOKEN_BY_ID[classID] or "UNKNOWN"
end

-- The wire carries twelve fields per R record under an explicit version token:
--   R;<ver>;<guid>;<name>;<classID>;<gs>;<ilvl>;<timestamp>;<specID>;<guild>;<level>;<pvpRank>;<arena>
--
-- (wire diet, pre-release: faction, realm, the class-name string and the
-- spec-name string all ride OFF the wire. Spec rides as a numeric id, empty
-- when unknown, with its icon+name derived at render; the class token is
-- derived from classID at ingest so storage and the tooltip never see a gap.
-- Stage 3 appends the cheap row fields: guild (sanitized, hard-truncated to
-- 24 chars, "" when unknown -- never "Unknown"-filled), level (0 unknown),
-- pvpRank (Classic Era honor rank number, 0 none/unknown) and arena
-- (TBC/Wrath inspectable best, 0 none/unknown; Retail/Forever always 0).)
local WIRE_VERSION = "2"

---@param val TacoTipExtrasValue?
---@param default number?
---@return number
local function safeNumber(val, default)
    if Core.IsSecretValue(val) then
        return default or 0
    end
    local n = tonumber(val)
    if not n then return default or 0 end
    return n
end

---@param val TacoTipExtrasValue?
---@return string
local function safeString(val)
    if Core.IsSecretValue(val) then
        return ""
    end
    if type(val) ~= "string" then return "" end
    return val
end

---@param rec TacoTipExtrasRankRecord|table?
---@return string?
function RankSync.SerializeRecord(rec)
    if type(rec) ~= "table" then return nil end
    local specID = math.floor(safeNumber(rec.specID, 0))
    local level = math.floor(safeNumber(rec.level, 0))
    if level < 0 then level = 0 end
    local pvpRank = math.floor(safeNumber(rec.pvpRank, 0))
    if pvpRank < 0 then pvpRank = 0 end
    local arena = math.floor(safeNumber(rec.arena, 0))
    if arena < 0 then arena = 0 end
    local classID = math.floor(safeNumber(rec.classID, 0))
    if classID == 0 and type(rec.class) == "string" then
        classID = CLASS_ID_BY_TOKEN[rec.class] or 0
    end
    local gs = safeNumber(rec.gs, 0)
    local ilvl = safeNumber(rec.ilvl, 0)
    local timestamp = safeNumber(rec.timestamp, 0)
    local guid = safeString(rec.guid)
    local name = safeString(rec.name)
    local guild = safeString(rec.guild)

    local parts = {
        "R",
        WIRE_VERSION,
        guid,
        name,
        tostring(classID),
        tostring(gs),
        tostring(ilvl),
        tostring(timestamp),
        (specID > 0) and tostring(specID) or "",
        guild,
        tostring(level),
        tostring(pvpRank),
        tostring(arena),
    }
    return table.concat(parts, ";")
end

-- Fields per serialized record, counting the leading "R" and the version
-- token.
--
-- Duplicated from SerializeRecord's layout on purpose (the wire format is the
-- more stable of the two; see recordFromParts below for why it is not
-- shared). Any stride change ships under a NEW version token, never by
-- reusing this one: a record that does not carry the version this client
-- writes is refused rather than inferred.
local RECORD_FIELDS = 13

-- Split on ";" keeping EMPTY fields.
--
-- The obvious implementation is `payload:gmatch("([^;]+)")`, and it is wrong:
-- `+` requires at least one character, so an empty field is skipped instead of
-- returned. "a;;b" yields two parts, not three.
--
-- That silently discarded real records. specID is frequently empty (an
-- unscanned or spec-less player has no numeric spec), and a dropped field
-- shifts every later field and takes the part count below the minimum -- so
-- the ENTIRE record was rejected and the player never synced.
-- Measured: payload "R;1;P1;Bob;1;3821;124.5;1759000000;" (an empty
-- spec) returned nil and was thrown away.
--
-- This is why the format is parsed by position and every field is optional in
-- the middle: an empty string is data, not absence.
---@param payload string
---@return string[]
local function splitFields(payload)
    local fields, start, length = {}, 1, #payload
    while true do
        local separator = payload:find(";", start, true)
        if not separator then
            fields[#fields + 1] = payload:sub(start, length)
            break
        end
        fields[#fields + 1] = payload:sub(start, separator - 1)
        start = separator + 1
    end
    return fields
end

---@param payload string?
---@return TacoTipExtrasRankRecord?
function RankSync.DeserializeRecord(payload)
    if Core.IsSecretValue(payload) then return nil end
    if type(payload) ~= "string" then return nil end
    local parts = splitFields(payload)
    if #parts < RECORD_FIELDS or parts[1] ~= "R" then
        return nil
    end
    if parts[2] ~= WIRE_VERSION then
        -- Old unversioned strides (pre-diet 10- and 11-field) and any unknown
        -- future version: refused cleanly, never raised, counted for
        -- /ex debug. The wire is pre-release, so there are no compat shims.
        countOutcome("versionReject")
        return nil
    end
    -- F6: the R;2 stride is EXACTLY thirteen fields. A longer payload is not a
    -- record with harmless trailing data -- it is a different (or corrupt)
    -- wire shape, and accepting it would silently ignore the extra fields.
    -- Refuse it. Placed AFTER the version gate so foreign-version strides
    -- still land in the versionReject bucket the /ex debug contract pins.
    if #parts ~= RECORD_FIELDS then
        return nil
    end
    local classID = safeNumber(parts[5], 0)
    return {
        guid = safeString(parts[3]),
        name = safeString(parts[4]),
        classID = classID,
        class = classTokenFromID(classID),
        specID = safeNumber(parts[9], 0),
        gs = safeNumber(parts[6], 0),
        ilvl = safeNumber(parts[7], 0),
        timestamp = safeNumber(parts[8], 0),
        -- Stage-3 cheap fields. Guild rides through as the raw string (the
        -- store sanitizes + truncates; "" is unguilded-or-unknown, never
        -- "Unknown"-filled). Level/pvpRank/arena are 0 when unknown.
        guild = safeString(parts[10]),
        level = safeNumber(parts[11], 0),
        pvpRank = safeNumber(parts[12], 0),
        arena = safeNumber(parts[13], 0),
        source = "sync",
    }
end

---@return string?
local function ownGUID()
    local g = _G
    local fn = rawget(g, "UnitGUID") --[[@as function?]]
    if type(fn) ~= "function" then
        return nil
    end
    local ok, guid = pcall(fn, "player")
    -- Secret first: `~= ""` on a secret string is a comparison and raises.
    if ok and type(guid) == "string" and not Core.IsSecretValue(guid) and guid ~= "" then
        return guid
    end
    return nil
end

-- A boolean-ish read of a client global that may not exist on this client.
-- Handles real clients where IsInGuild() returns 1 rather than true.
---@param name string
---@return boolean
local function flagIsOn(name)
    local fn = rawget(_G, name) --[[@as function?]]
    return ((type(fn) == "function" and fn()) and true or false) --[[@as boolean]]
end

-- Send one message, capture the outcome, and bucket it.
--
-- C_ChatInfo.SendAddonMessage returns a SendAddonMessageResult on modern
-- clients (ChatInfoDocumentation.lua:358-372); the classic-family legacy
-- SendAddonMessage global returns nothing, which arrives here as nil -- counted
-- sendNoInfo rather than an error, because a nil result usually means "sent".
-- The pre-Stage-1 code pcall'd and ignored the result entirely, so a throttled
-- or refused send was indistinguishable from a delivered one.
---@param outcome string
---@param countable boolean?
local function recordSessionSendOutcome(outcome, countable)
    if not syncSession.active then
        return
    end
    syncSession.dispatched = (syncSession.dispatched or 0) + 1
    -- F3: a channel probe ("P;...") or a gear D chunk is transport/detail
    -- traffic that peers ignore as rank data. Counting a successful probe here
    -- let a probe alone drive the terminal "Sync complete: N query sent" --
    -- a false success when no query ever went out. 'dispatched' still counts
    -- every raw send (it drives the throttled/send_failed branches); only the
    -- 'sent' tally that feeds "query sent" excludes non-query items.
    if countable == false then
        return
    end
    if outcome == "sendSuccess" or outcome == "sendNoInfo" then
        syncSession.sent = (syncSession.sent or 0) + 1
    elseif outcome == "sendError" or outcome == "sendInvalidChannel" then
        syncSession.failedSends = (syncSession.failedSends or 0) + 1
    end
end

-- `countsAsQuery` is false for probes and gear chunks; the item metadata is
-- passed through the queue so rawSend never has to re-derive it from the wire.
---@param msg string
---@param chatType string
---@param target string?
---@param countsAsQuery boolean?
---@return string
local function rawSend(msg, chatType, target, countsAsQuery)
    if not isAddonEnabled() then
        return "disabled"
    end
    local g = _G
    ---@type integer?
    local result
    local cChat = rawget(g, "C_ChatInfo") --[[@as table?]]
    if type(cChat) == "table" and type(cChat.SendAddonMessage) == "function" then
        local ok, r = pcall(cChat.SendAddonMessage, PREFIX, msg, chatType, target)
        if not ok then
            countOutcome("sendError")
            recordSessionSendOutcome("sendError", countsAsQuery)
            return "sendError"
        end
        result = r --[[@as integer?]]
    elseif type(rawget(g, "SendAddonMessage")) == "function" then
        local ok = pcall(g["SendAddonMessage"], PREFIX, msg, chatType, target)
        if not ok then
            countOutcome("sendError")
            recordSessionSendOutcome("sendError", countsAsQuery)
            return "sendError"
        end
        result = nil
    else
        countOutcome("sendError")
        recordSessionSendOutcome("sendError", countsAsQuery)
        return "sendError"
    end

    local outcome
    local lockdownCode = RESULT_LOCKDOWN
    local enums = rawget(_G, "Enum") --[[@as table?]]
    local samResult = (type(enums) == "table" and enums.SendAddonMessageResult or nil) --[[@as table?]]
    if type(samResult) == "table" and type(samResult.AddOnMessageLockdown) == "number" then
        lockdownCode = samResult.AddOnMessageLockdown --[[@as integer]]
    end
    if result == RESULT_SUCCESS then
        outcome = "sendSuccess"
    elseif result == RESULT_THROTTLE or result == lockdownCode then
        outcome = "sendThrottle"
    elseif result == RESULT_INVALID_CHANNEL then
        outcome = "sendInvalidChannel"
    elseif result == RESULT_CHANNEL_THROTTLE then
        outcome = "sendChannelThrottle"
    elseif result == nil then
        outcome = "sendNoInfo"
    else
        outcome = "sendOther"
    end
    recordSessionSendOutcome(outcome, countsAsQuery)
    countOutcome(outcome)
    return outcome
end

-- One group transport per broadcast. RAID does not deliver inside raid
-- instances and battlegrounds the way the group expects -- the instance
-- partitions the raid channel -- and INSTANCE_CHAT is the documented chat type
-- for the group inside an instance (warcraft.wiki.gg/wiki/
-- API_C_ChatInfo.SendAddonMessage, chat types; expansion audit §6.2 item 2).
---@return string?
local function groupChatType()
    local g = _G
    local inGroup = rawget(g, "IsInGroup") --[[@as function?]]
    if not inGroup or type(inGroup) ~= "function" then return nil end
    local leInst = rawget(g, "LE_PARTY_CATEGORY_INSTANCE") --[[@as number?]]
    if type(leInst) == "number" then
        local okInst, inInst = pcall(inGroup, leInst)
        if okInst and not Core.IsSecretValue(inInst) and inInst == true then
            return "INSTANCE_CHAT"
        end
    end
    local okGrp, isGrp = pcall(inGroup)
    if not (okGrp and not Core.IsSecretValue(isGrp) and isGrp == true) then
        return nil
    end
    local inRaid = rawget(g, "IsInRaid") --[[@as function?]]
    if type(inRaid) == "function" then
        local okRaid, isRaid = pcall(inRaid)
        if okRaid and not Core.IsSecretValue(isRaid) and isRaid == true then
            return "RAID"
        end
    end
    return "PARTY"
end

-- The once-per-session self re-broadcast. Guards: only while armed, only once,
-- only when the channel is currently carryable, and only if we hold a record
-- for our own GUID. When the record is missing the arm stays set so the next
-- channel-visible moment can still satisfy the promise.
local function flushSelfBroadcast()
    if not pendingSelfBroadcast or selfBroadcastDone then return end
    local target = channelSendTarget()
    if not target then return end
    local guid = ownGUID()
    local db = namespace.RankDB
    local rec = guid and type(db) == "table" and type(db.GetRecord) == "function"
        and db.GetRecord(guid) or nil
    if type(rec) ~= "table" then return end
    local payload = RankSync.SerializeRecord(rec)
    if not payload then return end
    selfBroadcastDone = true
    pendingSelfBroadcast = false
    countOutcome("selfRebroadcast")
    RankSync.Enqueue(payload, "CHANNEL", target)
end

-- Probe state transitions. A probe is the proof: the send result of a real tiny
-- message tells us how the channel treats addon traffic right now.
---@param now number
local function markChannelDead(now)
    channel.state = "dead"
    channel.failures = 0
    channel.nextProbeAt = now + PROBE_RECHECK_SECONDS
end

---@param outcome string
---@param now number
local function noteProbeOutcome(outcome, now)
    if outcome == "sendSuccess" or outcome == "sendNoInfo" then
        channel.state = "active"
        channel.failures = 0
        flushSelfBroadcast()
    elseif outcome == "sendInvalidChannel" then
        -- InvalidChannel=7: this client family does not carry addon traffic on
        -- custom channels at all. Dead, until a later recheck says otherwise.
        markChannelDead(now)
    elseif outcome == "sendThrottle" or outcome == "sendChannelThrottle" then
        -- Transient refusals cannot kill the channel by themselves, but
        -- sustained ones mean it is unusable for now: count strikes.
        channel.failures = channel.failures + 1
        if channel.failures >= PROBE_MAX_THROTTLE_STRIKES then
            markChannelDead(now)
        end
    else
        -- Terminal non-success/non-throttle outcome (e.g. sendError): clear
        -- "probing" so a later sync can retry instead of staying stuck.
        if channel.state == "probing" then
            channel.state = "unknown"
        end
    end
end

-- A probe rides the same queue as real traffic but is inert to peers: any
-- payload whose first character is not R/Q/S/T/G/D is ignored by
-- handlePayload. It never evicts queued real traffic, and it is skipped
-- while a queue cap is already full.
local onQueueUpdate
local processQueue

local function disarmQueueDriver()
    if syncFrame and type(syncFrame.SetScript) == "function" then
        syncFrame:SetScript("OnUpdate", nil)
    end
end

local function armQueueDriver()
    if syncFrame and #sendQueue > 0 and type(syncFrame.SetScript) == "function" then
        syncFrame:SetScript("OnUpdate", onQueueUpdate)
    end
end

local nextWakeupAt = 0
local wakeupGen = 0

---@param delaySeconds number?
local function scheduleQueueWakeup(delaySeconds)
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if type(cTimer) == "table" and type(cTimer.After) == "function" then
        disarmQueueDriver()
        local delay = math.max(0.05, tonumber(delaySeconds) or THROTTLE_INTERVAL)
        local targetAt = getClock() + delay
        if queueWakeupScheduled and nextWakeupAt > 0 and targetAt >= nextWakeupAt - 0.01 then
            return
        end
        wakeupGen = wakeupGen + 1
        local myGen = wakeupGen
        queueWakeupScheduled = true
        nextWakeupAt = targetAt
        local okTimer = pcall(cTimer.After, delay, function()
            if myGen ~= wakeupGen then
                return
            end
            queueWakeupScheduled = false
            nextWakeupAt = 0
            if inProcessQueue then
                return
            end
            if #sendQueue > 0 then
                processQueue()
            end
        end)
        if not okTimer then
            queueWakeupScheduled = false
            nextWakeupAt = 0
            armQueueDriver()
        end
    else
        armQueueDriver()
    end
end

---@param item table?
---@return integer
local function queueItemPriority(item)
    if type(item) ~= "table" then
        return 1
    end
    if item.isProbe then
        return 3
    end
    local ct = item.chatType or "GUILD"
    local isGroupOrGuild = (ct == "GUILD" or ct == "PARTY" or ct == "RAID" or ct == "INSTANCE_CHAT")
    local kind = type(item.msg) == "string" and item.msg:sub(1, 1) or ""
    if isGroupOrGuild and not item.isGear then
        return 3
    end
    if kind == "Q" then
        return 3
    end
    if isGroupOrGuild or (not item.isGear and kind ~= "R") then
        return 2
    end
    return 1
end

---@return boolean
local function enqueueChannelProbe()
    probeCounter = probeCounter + 1
    countOutcome("probes")
    if #sendQueue >= 50 then return false end
    sendQueue[#sendQueue + 1] = {
        msg = "P;" .. tostring(probeCounter),
        chatType = "CHANNEL",
        target = tostring(channel.id),
        isProbe = true,
    }
    scheduleQueueWakeup(0.05)
    return true
end

local function armChannelProbe()
    if not (channel.id and channel.id > 0) then return end
    if channel.state == "active" or channel.state == "probing" then return end
    local now = getClock()
    if channel.state == "dead" and now < channel.nextProbeAt then return end
    local prevState = channel.state
    channel.state = "probing"
    if not enqueueChannelProbe() then
        channel.state = prevState
    end
end

processQueue = function()
    if inProcessQueue then
        return
    end
    inProcessQueue = true
    local now = getClock()
    local elapsed = now - lastTokenTime
    if elapsed >= THROTTLE_INTERVAL then
        local newTokens = math.floor(elapsed / THROTTLE_INTERVAL)
        tokens = math.min(MAX_BURST, tokens + newTokens)
        if tokens >= MAX_BURST then
            lastTokenTime = now
        else
            lastTokenTime = lastTokenTime + (newTokens * THROTTLE_INTERVAL)
        end
    end

    -- Per-transport non-blocking scan: a throttled CHANNEL message must never
    -- head-of-line block GUILD / PARTY / RAID traffic (and vice versa). Within
    -- each transport, strict FIFO order is preserved (e.g., S before D, probe
    -- before regular CHANNEL payloads).
    while tokens > 0 and #sendQueue > 0 do
        local chosenIdx = nil
        local blockedTypes = {}
        for idx = 1, #sendQueue do
            local candidate = sendQueue[idx]
            local ct = (type(candidate) == "table" and candidate.chatType) or "GUILD"
            if not blockedTypes[ct] then
                local tRetry = transportRetryAfter[ct]
                local iRetry = (type(candidate) == "table" and candidate.retryAfter or nil) --[[@as number?]]
                if (tRetry and now < tRetry) or (iRetry and now < iRetry) then
                    blockedTypes[ct] = true
                else
                    chosenIdx = idx
                    break
                end
            end
        end
        if not chosenIdx then
            break
        end
        local item = sendQueue[chosenIdx]
        local ct = item.chatType or "GUILD"
        if ct == "CHANNEL" and (channel.state == "dead" or isChatRestricted()) then
            table.remove(sendQueue, chosenIdx)
            countOutcome("dropped")
            if item.isProbe and channel.state == "probing" then
                channel.state = "unknown"
            end
            if item.gearQueryGuid then
                releaseGearQuery(item.gearQueryGuid, false)
            end
        else
        local countsAsQuery = not (item.isProbe or item.isGear)
        local outcome = rawSend(item.msg, item.chatType, item.target, countsAsQuery)
        if outcome == "sendThrottle" or outcome == "sendChannelThrottle" then
            if item.isProbe then
                noteProbeOutcome(outcome, now)
            end
            local retries = (item.throttleRetries or 0) + 1
            if retries >= 6 then
                table.remove(sendQueue, chosenIdx)
                countOutcome("dropped")
                if item.isProbe and channel.state == "probing" then
                    channel.state = "unknown"
                end
                if item.gearQueryGuid then
                    releaseGearQuery(item.gearQueryGuid, false)
                end
            else
                item.throttleRetries = retries
                local backoff = THROTTLE_INTERVAL * math.min(2 ^ (retries - 1), 8)
                local nextAt = now + backoff
                item.retryAfter = nextAt
                transportRetryAfter[ct] = nextAt
                countOutcome("requeued")
            end
        else
            table.remove(sendQueue, chosenIdx)
            tokens = tokens - 1
            if item.gearQueryGuid then
                -- Only an explicit success (or the legacy global's nil result,
                -- counted sendNoInfo) proves this copy went out. An invalid
                -- channel, refusal, or other failure must not arm the
                -- query-wide throttle when every copy failed.
                local copySent = outcome == "sendSuccess" or outcome == "sendNoInfo"
                releaseGearQuery(item.gearQueryGuid, copySent)
            end
            if item.isProbe then
                noteProbeOutcome(outcome, now)
            elseif ct == "CHANNEL"
                and outcome == "sendInvalidChannel" then
                markChannelDead(now)
            end
        end
        end
    end

    inProcessQueue = false
    if #sendQueue == 0 then
        disarmQueueDriver()
    else
        local wakeAt = nil
        if tokens <= 0 then
            wakeAt = lastTokenTime + THROTTLE_INTERVAL
        else
            for idx = 1, #sendQueue do
                local item = sendQueue[idx]
                local ct = (type(item) == "table" and item.chatType) or "GUILD"
                local tAt = transportRetryAfter[ct]
                local iAt = (type(item) == "table" and item.retryAfter or nil) --[[@as number?]]
                local candAt = nil
                if tAt and iAt then
                    candAt = math.max(tAt, iAt)
                else
                    candAt = tAt or iAt
                end
                if candAt and (not wakeAt or candAt < wakeAt) then
                    wakeAt = candAt
                end
            end
        end
        local delay = wakeAt and math.max(0.05, wakeAt - now) or THROTTLE_INTERVAL
        scheduleQueueWakeup(delay)
    end
end

onQueueUpdate = function()
    if #sendQueue > 0 then
        processQueue()
    else
        disarmQueueDriver()
    end
end

---@param msg string?
---@param chatType string
---@param target string?
---@param gearQueryGuid string?
local function enqueueWithoutDispatch(msg, chatType, target, gearQueryGuid)
    if type(msg) ~= "string" or msg == "" then return end
    -- 240-byte door: refuse instead of enqueueing what the wire cannot take.
    -- The digest path compacts its own message to a single record first; only
    -- messages with no shorter form survive here and are counted.
    if #msg > MAX_PAYLOAD_BYTES then
        countOutcome("enqueueOversize")
        return
    end
    if #sendQueue >= 50 then
        -- Priority-aware eviction: shed the oldest lowest-priority message
        -- (ambient CHANNEL / gear detail) before dropping probes, Q queries,
        -- or GUILD/GROUP traffic.
        local evictIdx = 1
        local minPrio = queueItemPriority(sendQueue[1])
        for i = 2, #sendQueue do
            local p = queueItemPriority(sendQueue[i])
            if p < minPrio then
                minPrio = p
                evictIdx = i
                if minPrio <= 1 then
                    break
                end
            end
        end
        local evicted = table.remove(sendQueue, evictIdx)
        countOutcome("queueEvicted")
        lastEvictedKind = (evicted and evicted.chatType) or "unknown"
        if type(evicted) == "table" and evicted.gearQueryGuid then
            releaseGearQuery(evicted.gearQueryGuid, false)
        end
    end
    sendQueue[#sendQueue + 1] = {
        msg = msg,
        chatType = chatType or "GUILD",
        target = target,
        gearQueryGuid = gearQueryGuid,
    }
    if gearQueryGuid then
        trackGearQueryQueued(gearQueryGuid)
    end
    if syncSession.active then
        syncSession.queued = (syncSession.queued or 0) + 1
    end
end

---@param msg string
---@param chatType string
---@param target string?
---@param gearQueryGuid string?
---@return boolean
function RankSync.Enqueue(msg, chatType, target, gearQueryGuid)
    if not isAddonEnabled() then
        return false
    end
    enqueueWithoutDispatch(msg, chatType, target, gearQueryGuid)
    processQueue()
    return true
end

---@param record TacoTipExtrasRankRecord|table?
function RankSync.BroadcastRecord(record)
    if not isAddonEnabled() then return end
    if type(record) ~= "table" then return end
    local payload = RankSync.SerializeRecord(record)
    if not payload then return end

    -- 1. Broadcast to Group (PARTY / RAID / INSTANCE_CHAT, one transport).
    local chan = groupChatType()
    if chan then
        RankSync.Enqueue(payload, chan)
    end

    -- 2. Broadcast to Guild
    if flagIsOn("IsInGuild") then
        RankSync.Enqueue(payload, "GUILD")
    end

    -- 3. Broadcast to the hidden custom channel, only while it carries. When it
    --    cannot, arm the once-per-session self re-broadcast -- peers who log in
    --    later would otherwise have no path to ever learn this record, because
    --    the record only travels on gear change (first-login hole).
    local target = channelSendTarget()
    if target then
        selfBroadcastDone = true
        pendingSelfBroadcast = false
        RankSync.Enqueue(payload, "CHANNEL", target)
    else
        pendingSelfBroadcast = true
    end
end

-- Scan-time realm gate (storage-expansion audit §6.2 Stage 2 item 4).
--
-- A scanned player can be someone the client sees across a realm boundary --
-- battleground, arena, cross-realm party. Filing that record into the LOCAL
-- realm table would put a foreign player on our board with a standing they
-- did not earn on this realm, which is exactly what realm-keyed standings
-- exist to prevent. Two passes:
--
--   * our own GUID (the self-scan) always files, and
--   * any other guid must resolve to a unit known to be on this server
--     (UnitTokenFromGUID -> the global UnitIsSameServer; both documented on
--     the clients that have them -- UnitDocumentation.lua:1925/:2350 forever,
--     :2261 live -- and UnitIsSameServer is exercised in shipping UI on
--     classic_era, UnitPopupSharedButtonMixins.lua:2272).
--
-- Anything the APIs cannot decide (missing on this client, unit not
-- resolvable, verdict not decidable) files the record, KEEPING the existing
-- behaviour -- feature-detect means degrade, never silently stop syncing;
-- only a positive "different server" verdict skips. Which is also why the
-- harness mocks (UnitIsSameServer true, UnitTokenFromGUID nil) behave
-- exactly like the unresolved case that passes.
---@param name string?
---@return string?
local function normalizeRealmKey(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local stripped = name:gsub("[%s%-']", "")
    if stripped == "" then
        return nil
    end
    return string.lower(stripped)
end

---@param record table?
---@return boolean
local function recordIsSameRealm(record)
    if type(record) ~= "table" then
        return false
    end
    -- WoW Forever (Camelot) has one realm per type (PvE / PvP / RP-PvP) and no
    -- connected/cross-realm clusters: every visible player is already on your
    -- own server, while Forever sharding assigns different Player-<serverID>
    -- prefixes and UnitIsSameServer returns false (matching main.lua:4186-4192;
    -- live diagnostics showed foreign-realm=36 vs sends=7 without this gate).
    if type(Core.IsForeverClient) == "function" and Core.IsForeverClient() then
        return true
    end
    local guid = (type(record.guid) == "string" and not Core.IsSecretValue(record.guid)
        and record.guid ~= "" and record.guid or nil) --[[@as string?]]
    if not guid then
        return true
    end
    local mine = ownGUID()
    if mine and guid == mine then
        return true
    end
    -- Same numeric serverID inside a "Player-<serverID>-..." GUID guarantees the
    -- player belongs to our physical realm without risking Nilable=false misses
    -- from C_PlayerInfo/PlayerLocation on Forever or uncached bystanders.
    -- Mismatched serverIDs fall through to live checks (connected realms).
    local myServer = type(mine) == "string" and mine:match("^Player%-(%d+)%-") or nil
    local targetServer = guid:match("^Player%-(%d+)%-") --[[@as string?]]
    if myServer and targetServer and myServer == targetServer then
        return true
    end

    -- 1. Prefer a live unit token over GUID-only PlayerLocation lookups, because
    --    PlayerLocation:CreateFromGUID(guid):IsValid() is always true while
    --    C_PlayerInfo.UnitIsSameServer returns false (Nilable=false) whenever C++
    --    has no cached realm record for an off-target bystander or recent-restore.
    local unit = nil
    local resolve = rawget(_G, "UnitTokenFromGUID") --[[@as function?]]
    if type(resolve) == "function" then
        local ok, tok = pcall(resolve, guid)
        -- UnitTokenFromGUID's return is SecretWhenUnitIdentityRestricted, and
        -- type() reports "string" for a secret string -- test secrecy before
        -- comparing against "".
        if ok and not Core.IsSecretValue(tok) and type(tok) == "string" and tok ~= "" then
            unit = tok
        end
    end
    if not unit and type(rawget(_G, "UnitGUID")) == "function" then
        for _, candidate in ipairs({ "mouseover", "target", "focus" }) do
            local okUG, ug = pcall(_G.UnitGUID, candidate)
            if okUG and not Core.IsSecretValue(ug) and type(ug) == "string" and Core.SafeEquals(ug, guid) then
                unit = candidate
                break
            end
        end
    end

    ---@type string?
    local localRealm = nil
    local getNormRealm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
    if type(getNormRealm) == "function" then
        local okNR, nr = pcall(getNormRealm)
        if okNR and not Core.IsSecretValue(nr) and type(nr) == "string" and nr ~= "" then
            localRealm = nr
        end
    end
    if not localRealm then
        local getRealm = rawget(_G, "GetRealmName") --[[@as function?]]
        if type(getRealm) == "function" then
            local okR, r = pcall(getRealm)
            if okR and not Core.IsSecretValue(r) and type(r) == "string" and r ~= "" then
                localRealm = r
            end
        end
    end

    local regionalNames = false
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if type(regFn) == "function" then
        local okReg, isReg = pcall(regFn)
        regionalNames = (okReg and not Core.IsSecretValue(isReg) and isReg == true)
    end

    if unit then
        local uName = rawget(_G, "UnitName") --[[@as function?]]
        local targetName = nil ---@type string?
        local targetRealm = nil ---@type string?
        if type(uName) == "function" then
            ---@type boolean, string?, string?
            local okName, name, second = pcall(uName, unit)
            if okName and not Core.IsSecretValue(name) and type(name) == "string" and name ~= "" then
                if regionalNames then
                    -- WoW Forever (Camelot): 2nd UnitName return is surname, not realm.
                    local consts = rawget(_G, "Constants") --[[@as table?]]
                    local sepTbl = (type(consts) == "table" and consts.CharacterNameSeparatorConsts or nil) --[[@as table?]]
                    local sep = (type(sepTbl) == "table" and type(sepTbl.CHARACTERNAME_SURNAME_SEPARATOR) == "string"
                        and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR ~= "") and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR or
                    " "
                    if not Core.IsSecretValue(second) and type(second) == "string" and second ~= ""
                        and not name:find(sep, 1, true) and not name:find("-", 1, true) then
                        targetName = name .. sep .. second
                    else
                        targetName = name
                    end
                else
                    targetName = name
                    if not Core.IsSecretValue(second) and type(second) == "string" and second ~= "" then
                        targetRealm = second
                    end
                end
            elseif not regionalNames and okName and not Core.IsSecretValue(second) and type(second) == "string" and second ~= "" then
                targetRealm = second
            end
        end
        if not targetName and type(record.name) == "string" and record.name ~= "" and record.name ~= "Unknown" then
            targetName = record.name --[[@as string]]
        end

        local sameServer = rawget(_G, "UnitIsSameServer") --[[@as function?]]
        if type(sameServer) == "function" then
            local okSame, verdict = pcall(sameServer, unit)
            if (not okSame or type(verdict) == "nil") and targetName then
                okSame, verdict = pcall(sameServer, targetName)
            end
            if okSame and type(verdict) == "boolean" and not Core.IsSecretValue(verdict) then
                return verdict == true
            end
        end

        local plObj = rawget(_G, "PlayerLocation") --[[@as table?]]
        local cPlayerInfo = rawget(_G, "C_PlayerInfo") --[[@as table?]]
        if type(cPlayerInfo) == "table" and type(cPlayerInfo.UnitIsSameServer) == "function"
            and type(plObj) == "table" and type(plObj.CreateFromUnit) == "function" then
            local okLoc, loc = pcall(plObj.CreateFromUnit, plObj, unit)
            if okLoc and loc and type(loc.IsValid) == "function" and loc:IsValid() then
                local okSame, isSame = pcall(cPlayerInfo.UnitIsSameServer, loc)
                if okSame and type(isSame) == "boolean" and not Core.IsSecretValue(isSame) then
                    return isSame == true
                end
            end
        end

        if targetRealm and localRealm and localRealm ~= "" then
            local normTarget = normalizeRealmKey(targetRealm)
            local normLocal = normalizeRealmKey(localRealm)
            if normTarget and normLocal and normTarget ~= normLocal then
                return false
            end
        end
    else
        local getPlayerInfo = rawget(_G, "GetPlayerInfoByGUID") --[[@as function?]]
        if type(getPlayerInfo) == "function" and localRealm and localRealm ~= "" then
            ---@type boolean, string?, string?, string?, string?, string?, string?, string?
            local okInfo, _, _, _, _, _, _, gRealm = pcall(getPlayerInfo, guid)
            if okInfo and not Core.IsSecretValue(gRealm) and type(gRealm) == "string" and gRealm ~= "" then
                local normG = normalizeRealmKey(gRealm)
                local normLocal = normalizeRealmKey(localRealm)
                if normG and normLocal then
                    return normG == normLocal
                end
            end
        end
    end

    return true
end

local INSPECT_BROADCAST_DEDUP_SECONDS = 300
local INSPECT_BROADCAST_DEDUP_MAX = 500
local LIVE_REFRESH_COALESCE_SECONDS = 0.20
local LIVE_REFRESH_COALESCE_LARGE_SECONDS = 8.00
local LIVE_REFRESH_COALESCE_MEGA_SECONDS = 20.00
local LIVE_REFRESH_LARGE_REALM_THRESHOLD = 500
local LIVE_REFRESH_MEGA_REALM_THRESHOLD = 10000
local DEFERRED_INSPECT_INTERVAL = 2.0
local DEFERRED_INSPECT_CAP = 16
---@type table<string, { at: number }>
local recentInspectBroadcasts = {}
local recentInspectBroadcastCount = 0
local liveRefreshPending = false
---@type table[]
local deferredInspectBroadcasts = {}
---@type table<string, { guid: string?, record: table }>
local deferredInspectMap = {}
local deferredInspectScheduled = false

local function refreshAllLeaderboardUI()
    local browser = namespace.RankBrowser
    if type(browser) == "table" and type(browser.UpdateUI) == "function" then
        pcall(browser.UpdateUI)
    end
    local dashRefresh = rawget(_G, "TacoTip_RefreshExtrasLeaderboardUI") --[[@as function?]]
    if type(dashRefresh) == "function" then
        pcall(dashRefresh)
    end
end

local function hasVisibleLeaderboardUI()
    local browser = namespace.RankBrowser
    if type(browser) == "table"
        and type(browser.IsShown) == "function"
        and browser.IsShown() then
        return true
    end
    local isDashVisible = rawget(_G, "TacoTip_IsExtrasLeaderboardVisible") --[[@as function?]]
    if type(isDashVisible) == "function" then
        local okVis, vis = pcall(isDashVisible)
        if okVis and vis == true then
            return true
        end
    end
    return false
end

local function scheduleLiveLeaderboardRefresh()
    -- During an active Sync session, incoming peer bursts arrive over ~3.8s;
    -- finishSyncSession() refreshes the leaderboard once when complete while
    -- notifySyncProgress(false) keeps the progress bar live with zero sorts.
    if syncSession.active then
        return
    end
    if not hasVisibleLeaderboardUI() then
        return
    end
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if type(cTimer) == "table" and type(cTimer.After) == "function" then
        if liveRefreshPending then
            return
        end
        liveRefreshPending = true
        local delay = LIVE_REFRESH_COALESCE_SECONDS
        local db = namespace.RankDB
        if type(db) == "table" and type(db.GetCachedRealmRowCount) == "function" then
            local okCnt, rowCount = pcall(db.GetCachedRealmRowCount)
            if okCnt and type(rowCount) == "number" then
                if rowCount > LIVE_REFRESH_MEGA_REALM_THRESHOLD then
                    delay = LIVE_REFRESH_COALESCE_MEGA_SECONDS
                elseif rowCount > LIVE_REFRESH_LARGE_REALM_THRESHOLD then
                    delay = LIVE_REFRESH_COALESCE_LARGE_SECONDS
                end
            end
        end
        local okRefresh = pcall(cTimer.After, delay, function()
            liveRefreshPending = false
            if syncSession.active then
                return
            end
            refreshAllLeaderboardUI()
        end)
        if not okRefresh then
            liveRefreshPending = false
        end
    else
        refreshAllLeaderboardUI()
    end
end

---@param now number
local function pruneRecentInspectBroadcasts(now)
    for k, entry in pairs(recentInspectBroadcasts) do
        if type(entry) ~= "table" or (now > 0 and (now - (entry.at or 0)) >= INSPECT_BROADCAST_DEDUP_SECONDS) then
            recentInspectBroadcasts[k] = nil
            recentInspectBroadcastCount = math.max(recentInspectBroadcastCount - 1, 0)
        end
    end
    if recentInspectBroadcastCount >= INSPECT_BROADCAST_DEDUP_MAX then
        local ordered = {}
        for k, entry in pairs(recentInspectBroadcasts) do
            ordered[#ordered + 1] = { key = k, at = (type(entry) == "table" and entry.at) or 0 }
        end
        ---@param a { key: string, at: number }
        ---@param b { key: string, at: number }
        ---@return boolean
        table.sort(ordered, function(a, b) return a.at < b.at end)
        local target = math.floor(INSPECT_BROADCAST_DEDUP_MAX / 2)
        for i = 1, #ordered do
            if recentInspectBroadcastCount <= target then
                break
            end
            recentInspectBroadcasts[ordered[i].key] = nil
            recentInspectBroadcastCount = math.max(recentInspectBroadcastCount - 1, 0)
        end
    end
end

---@param guid string?
local function notifyTooltipsForGUID(guid)
    if type(guid) ~= "string" or Core.IsSecretValue(guid) or guid == "" then
        return
    end
    local tooltips = namespace.Tooltips
    if type(tooltips) == "table" and type(tooltips.RefreshIfBound) == "function" then
        pcall(tooltips.RefreshIfBound, guid)
    end
end

local function isInCombatLockdown()
    local inCombat = rawget(_G, "InCombatLockdown") --[[@as function?]]
    if type(inCombat) == "function" then
        local okC, combat = pcall(inCombat)
        return okC and combat == true
    end
    return false
end

---@param delayOverride number?
local function scheduleDeferredInspectFlush(delayOverride)
    if deferredInspectScheduled or #deferredInspectBroadcasts == 0 then
        return
    end
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if not cTimer or type(cTimer) ~= "table" or type(cTimer.After) ~= "function" then
        return
    end
    deferredInspectScheduled = true
    local okDefFlush = pcall(cTimer.After, delayOverride or DEFERRED_INSPECT_INTERVAL, function()
        deferredInspectScheduled = false
        if #deferredInspectBroadcasts == 0 then
            return
        end
        if isInCombatLockdown() or #sendQueue >= 12 then
            scheduleDeferredInspectFlush(5.0)
            return
        end
        local item = table.remove(deferredInspectBroadcasts, 1)
        if item and item.guid then
            deferredInspectMap[item.guid] = nil
        end
        if item and item.record then
            RankSync.BroadcastRecord(item.record)
        end
        if #deferredInspectBroadcasts > 0 then
            scheduleDeferredInspectFlush()
        end
    end)
    if not okDefFlush then
        deferredInspectScheduled = false
    end
end

---@param guid string?
---@param record TacoTipExtrasRankRecord
local function enqueueDeferredInspectBroadcast(guid, record)
    if guid and deferredInspectMap[guid] then
        deferredInspectMap[guid].record = record
        return
    end
    if #deferredInspectBroadcasts >= DEFERRED_INSPECT_CAP then
        local dropped = table.remove(deferredInspectBroadcasts, 1)
        if dropped and dropped.guid then
            deferredInspectMap[dropped.guid] = nil
        end
        countOutcome("inspectBroadcastDeferred")
    end
    local entry = { guid = guid, record = record }
    deferredInspectBroadcasts[#deferredInspectBroadcasts + 1] = entry
    if guid then
        deferredInspectMap[guid] = entry
    end
    scheduleDeferredInspectFlush()
end

---@param record TacoTipExtrasRankRecord|table?
function RankSync.QueueInspectRecord(record)
    if not isAddonEnabled() then return end
    if type(record) ~= "table" then return end
    if (tonumber(record.classID) or 0) == 0 and type(record.class) == "string" then
        record.classID = CLASS_ID_BY_TOKEN[record.class] or 0
    end
    if not recordIsSameRealm(record) then
        -- Counted skip: a scanned foreign-realm player never reaches the
        -- store, so the board keeps its realm purity without guessing.
        countOutcome("scanForeignRealm")
        return
    end
    if namespace.RankDB and type(namespace.RankDB.StoreRecord) == "function" then
        local ok, status = namespace.RankDB.StoreRecord(record)
        if ok and status ~= "up-to-date" then
            scheduleLiveLeaderboardRefresh()
            local guid = (type(record.guid) == "string" and not Core.IsSecretValue(record.guid) and record.guid or nil) --[[@as string?]]
            if record.deferTooltipRefresh ~= true then
                notifyTooltipsForGUID(guid)
            end
            if record.skipBroadcast ~= true then
                local isSelfRecord = (guid ~= nil and guid == ownGUID())
                if not isSelfRecord and isInCombatLockdown() then
                    countOutcome("inspectBroadcastCombatSkipped")
                    return
                elseif #sendQueue >= 12 then
                    if not isSelfRecord then
                        enqueueDeferredInspectBroadcast(guid, record)
                    end
                    return
                end
                if guid then
                    local now = type(_G.GetTime) == "function" and _G.GetTime() or 0
                    local sig = string.format("%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s",
                        tostring(math.floor((tonumber(record.gs) or 0) + 0.5)),
                        tostring(math.floor(((tonumber(record.ilvl) or 0) * 10) + 0.5)),
                        tostring(record.name or ""),
                        tostring(record.faction or ""),
                        tostring(tonumber(record.classID) or 0),
                        tostring(tonumber(record.specID) or 0),
                        tostring(record.specName or ""),
                        tostring(record.guild or ""),
                        tostring(tonumber(record.level) or 0),
                        tostring(tonumber(record.pvpRank) or 0),
                        tostring(tonumber(record.arena) or 0))
                    local prev = recentInspectBroadcasts[guid]
                    if prev and prev.sig == sig and (now - prev.at) < INSPECT_BROADCAST_DEDUP_SECONDS then
                        return
                    end
                    if not prev then
                        if recentInspectBroadcastCount >= INSPECT_BROADCAST_DEDUP_MAX then
                            pruneRecentInspectBroadcasts(now)
                        end
                        recentInspectBroadcastCount = recentInspectBroadcastCount + 1
                    end
                    recentInspectBroadcasts[guid] = { sig = sig, at = now }
                end
                if not isSelfRecord then
                    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                    if type(cTimer) == "table" and type(cTimer.After) == "function" then
                        enqueueDeferredInspectBroadcast(guid, record)
                    else
                        RankSync.BroadcastRecord(record)
                    end
                else
                    RankSync.BroadcastRecord(record)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Query and response
-- ---------------------------------------------------------------------------
--
-- Until this existed, a client only ever received what other clients HAPPENED
-- to broadcast -- which is when their own gear changed. A fresh install
-- therefore stayed empty until enough people changed gear near it, and the
-- leaderboard looked broken on a server where nobody was re-gearing.
--
-- Message types now:
--
--   R  a record, unsolicited (gear changed) -- the original behaviour
--   Q  a query: "re-send what you know", sent on every resync
--   S  a response carrying the sender's OWN record
--   T  a response carrying up to two of the sender's BEST records
--   G  a gear query: "send me gear for <guid>"
--      (G;<ver>;<reqID>;<guid>)
--   D  a gear answer: one or more chunks carrying a sparse slot=itemID run
--      (D;<ver>;<reqID>;<guid>;<t>;<seq>/<of>;<blob>)
--      where <t> is the sender's server-time stamp for the gear (the dedup
--      clock -- older D never overwrites, equal-t fills gaps only), and the
--      blob packs REQUIRED_SLOTS-order pairs ("1=123,5=456", empty slots
--      omitted, IDs only). G/D ride the same version token as R (field 2),
--      the same 240-byte door, the same queue and token bucket, and the same
--      transport rule: answered on the query's own transport, counted silent
--      skip when it cannot carry, never a whisper.
--
-- Sized against the hard limit. An addon message caps at 255 bytes and a
-- serialized record is roughly 90, so "T;<request>;<rec>;<rec>" lands near 210
-- and fits. Three records would not, which is why the digest is two.
--
-- Flood control is the interesting problem: a query is a broadcast, so every
-- client on the channel hears it and every one of them would answer at once.
-- Two guards, and both are needed:
--
--   * RESPOND_INTERVAL -- a client answers at most one query per 20 seconds,
--     so a burst of joins produces one round of answers rather than one per
--     joiner.
--   * JITTER -- answers are delayed by a random 1-4s, so fifty clients do not
--     all enqueue at the same instant and blow through the token bucket.
--
-- Without the interval, ten people logging in together is ten times the traffic;
-- without the jitter, the queue's 50-message cap evicts most of it and the
-- responses are simply lost.
local RESPOND_INTERVAL = 20
local RESPOND_JITTER_MIN, RESPOND_JITTER_MAX = 1.0, 4.0

local lastRespondAt = 0
local requestCounter = 0

-- ≤8 hex characters by design (audit §6.2 Stage 1 item 4): the id rides in
-- every response and the outbound budget is 240 bytes, so a request id spends
-- no more than eight. "%04x%02x" is a FIXED width -- exactly six characters,
-- distinguishability-of-concurrent-requests is all it needs to do.
local function makeRequestId()
    requestCounter = (requestCounter + 1) % 65521
    local seconds = math.floor(getClock())
    return ("%04x%02x"):format(seconds % 0xFFFF, requestCounter % 0x100)
end

local function countAvailableTransports()
    local count = 0
    if groupChatType() then
        count = count + 1
    end
    if flagIsOn("IsInGuild") then
        count = count + 1
    end
    if channelSendTarget() then
        count = count + 1
    end
    return count
end

---@param msg string
---@param gearQueryGuid string?
local function broadcastToAll(msg, gearQueryGuid)
    -- Group (PARTY / RAID / INSTANCE_CHAT), Guild, and -- while the state
    -- machine says it carries -- the hidden custom channel. gearQueryGuid
    -- marks a G; so the send path can release its throttle when a copy is
    -- dropped without ever being sent.
    local chan = groupChatType()
    if chan then
        enqueueWithoutDispatch(msg, chan, nil, gearQueryGuid)
    end
    if flagIsOn("IsInGuild") then
        enqueueWithoutDispatch(msg, "GUILD", nil, gearQueryGuid)
    end
    local target = channelSendTarget()
    if target then
        enqueueWithoutDispatch(msg, "CHANNEL", target, gearQueryGuid)
    end
    -- Register every copy before dispatching any of them. Enqueue normally
    -- processes immediately; if the first copy completed and released a
    -- one-copy pending state before later transports were queued, a later
    -- failure could incorrectly clear the 20-second query throttle.
    processQueue()
end

-- Ask the channel to re-send. Safe to call often: it is one short message, and
-- peers throttle their answers themselves.
---@return string?
function RankSync.RequestSync()
    if not isAddonEnabled() then
        return nil
    end
    local id = makeRequestId()
    if syncSession.active then
        local transports = countAvailableTransports()
        syncSession.transports = transports
        if (syncSession.percent or 0) < 0.55 then
            syncSession.percent = 0.55
        end
        syncSession.message = transports > 0
            and ("Querying peers (%d transport%s)..."):format(transports, transports == 1 and "" or "s")
            or "No active sync transport..."
        notifySyncProgress(false)
    end
    broadcastToAll("Q;" .. id)
    return id
end

-- ---------------------------------------------------------------------------
-- Same-transport answering
-- ---------------------------------------------------------------------------
--
-- A query names a transport (CHAT_MSG_ADDON's arg3: GUILD, PARTY, RAID,
-- CHANNEL, INSTANCE_CHAT -- argument order per Blizzard's generated
-- docs, ChatInfoDocumentation.lua:617-628). Pre-Stage-1 code answered
-- everything on CHANNEL, so guild- and party-askers were heard only by the
-- channel members. The answer now goes back the way the question came --
-- with the channel gated by the same state machine as broadcasts, because
-- "the query arrived on the channel" does not mean "the channel can carry an
-- answer back" on the Classic family. There is no whisper path anywhere: a
-- background sync must never print user-visible chat noise.
---@param chatType string?
---@return string?, string?
local function answerForQuery(chatType)
    if chatType == "CHANNEL" then
        local target = channelSendTarget()
        if target then return "CHANNEL", target end
    elseif chatType == "GUILD" then
        if flagIsOn("IsInGuild") then return "GUILD", nil end
    elseif chatType == "PARTY" or chatType == "RAID" or chatType == "INSTANCE_CHAT" then
        if flagIsOn("IsInGroup") then return chatType, nil end
    end
    return nil
end

-- The sender's own record, sent unconditionally. It is the one record we are
-- certain is current, and it is what makes "everyone shows up on the board"
-- work -- each client contributes itself. Shared by the Q responder (S first,
-- digest after) and the G responder (S first, gear after): the record that
-- seeds standings always rides ahead of detail. The G leg drops (never
-- evicts) at the 50-message cap, like the D leg below; the Q leg keeps the
-- shared Enqueue evict.
---@param requestId string
---@param answerType string?
---@param answerTarget string?
---@param dropAtCap boolean?
---@return boolean
local function enqueueOwnRecord(requestId, answerType, answerTarget, dropAtCap)
    local db = namespace.RankDB
    if type(db) ~= "table" then
        return false
    end
    local guid = ownGUID()
    local mine = guid and type(db.GetRecord) == "function" and db.GetRecord(guid) or nil
    if type(mine) ~= "table" then
        return false
    end
    local payload = RankSync.SerializeRecord(mine)
    if not payload then
        return false
    end
    if answerType then
        if dropAtCap and #sendQueue >= 50 then
            countOutcome("enqueueOversize")
            return false
        end
        RankSync.Enqueue("S;" .. requestId .. ";" .. payload,
            answerType, answerTarget)
    else
        -- The query's transport cannot carry the answer (a dead or
        -- unjoined channel, or not in the group/guild it names): a
        -- counted silent skip. There is deliberately no whisper
        -- fallback anywhere -- a background sync must never print
        -- user-visible chat noise -- so dead-transport queries stay
        -- observable (answerNoTransport) without sending anything.
        countOutcome("answerNoTransport")
    end
    return true
end

-- ---------------------------------------------------------------------------
-- The inbound flood door
-- ---------------------------------------------------------------------------
--
-- A query is a broadcast: every client on the channel hears it, and every
-- one of them answers it -- through a jittered C_Timer, one timer per inbound
-- payload. There was no bound on that. A peer (or a channel that echoes)
-- could push a flood of Q and G payloads and every client would spawn a
-- timer for each one, with nothing downstream but the send queue's own
-- 50-message cap -- which bounds the MESSAGES, not the TIMERS.
--
-- The door is a fixed window over the inbound rate: at most
-- INBOUND_WINDOW_MAX queries are honoured per INBOUND_WINDOW_SECONDS. A
-- payload past the door is REFUSED before any timer is scheduled, and the
-- refusal is COUNTED, so it is visible in /ex debug rather than silent.
--
-- The window is measured on the client's UPTIME clock (GetTime), the same
-- clock the respond interval uses. A client with no clock has no measurable
-- window, so the door stays inert -- the same fail-open convention every
-- other clock-gated gate in this file follows.
--
-- The limit is deliberately generous: a mass join really does produce one
-- query per joining client, and refusing a peer's query costs that peer
-- this client's record on its board until the next broadcast. The door
-- exists to bound the work, not to ration the answers -- and the answer
-- itself is separately limited to one per RESPOND_INTERVAL.
local INBOUND_WINDOW_SECONDS = 10
local INBOUND_WINDOW_MAX = 64
local inboundWindowStart = 0
local inboundWindowCount = 0

-- Is there room in the inbound window for one more query?
--
-- True when the payload may proceed, false when it is refused. A refusal is
-- counted in the outcome buckets, which /ex debug publishes, so a flood is
-- visible rather than silent.
local function inboundWindowAllows()
    local now = getClock()
    if now <= 0 then
        -- No clock: no measurable window, so the door stays inert.
        return true
    end
    if now - inboundWindowStart >= INBOUND_WINDOW_SECONDS then
        inboundWindowStart = now
        inboundWindowCount = 0
    end
    if inboundWindowCount >= INBOUND_WINDOW_MAX then
        countOutcome("inboundRateLimited")
        return false
    end
    inboundWindowCount = inboundWindowCount + 1
    return true
end

---@param sender string?
---@param senderGUID string?
---@return boolean
local function isOwnSender(sender, senderGUID)
    if type(senderGUID) == "string" and not Core.IsSecretValue(senderGUID) and senderGUID ~= "" then
        local selfGuid = ownGUID()
        if selfGuid then
            return senderGUID == selfGuid
        end
    end
    if type(sender) ~= "string" or Core.IsSecretValue(sender) or sender == "" then
        return false
    end
    local uName = rawget(_G, "UnitName") --[[@as function?]]
    if type(uName) ~= "function" then
        return false
    end
    ---@type boolean, string?, string?
    local okName, myName, mySecond = pcall(uName, "player")
    if not okName or type(myName) ~= "string" or Core.IsSecretValue(myName) or myName == "" then
        return false
    end
    local regionalNames = false
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if type(regFn) == "function" then
        local okReg, isReg = pcall(regFn)
        regionalNames = (okReg and not Core.IsSecretValue(isReg) and isReg == true)
    end
    if regionalNames then
        -- WoW Forever (Camelot): UnitName("player") returns (firstName, surname).
        -- Sender may be "FirstName Surname", "FirstName-Surname", or "FirstName Surname-Realm".
        local consts = rawget(_G, "Constants") --[[@as table?]]
        local sepTbl = (type(consts) == "table" and consts.CharacterNameSeparatorConsts or nil) --[[@as table?]]
        local sep = (type(sepTbl) == "table" and type(sepTbl.CHARACTERNAME_SURNAME_SEPARATOR) == "string"
            and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR ~= "") and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR or " "
        local mySurname = (type(mySecond) == "string" and not Core.IsSecretValue(mySecond) and mySecond ~= "")
            and mySecond or nil
        if mySurname and not myName:find(sep, 1, true) and not myName:find("-", 1, true) then
            local fullSpace = myName .. sep .. mySurname
            local fullDash = myName .. "-" .. mySurname
            if sender == fullSpace or sender == fullDash then
                return true
            end
            local left = sender:match("^([^%-]+)%-.+$")
            if left == fullSpace then
                return true
            end
            local leftDash = sender:match("^([^%-]+%-[^%-]+)%-.+$")
            if leftDash == fullDash then
                return true
            end
            return false
        end
        local left = sender:match("^([^%-]+)%-.+$")
        return sender == myName or left == myName
    end
    local shortSender = sender:match("^([^%-]+)%-?") or sender
    if shortSender ~= myName then
        return false
    end
    local senderRealm = sender:match("^[^%-]+%-(.+)$")
    if not senderRealm or senderRealm == "" then
        return true
    end
    if type(mySecond) == "string" and not Core.IsSecretValue(mySecond) and mySecond ~= "" then
        local normS = normalizeRealmKey(senderRealm)
        local normM = normalizeRealmKey(mySecond)
        if normS and normM then return normS == normM end
        return senderRealm == mySecond
    end
    local getNormRealm = rawget(_G, "GetNormalizedRealmName") --[[@as function?]]
    local localRealm = (type(getNormRealm) == "function" and getNormRealm() or nil) --[[@as string?]]
    if (type(localRealm) ~= "string" or Core.IsSecretValue(localRealm) or localRealm == "") then
        local getRealm = rawget(_G, "GetRealmName") --[[@as function?]]
        local r = (type(getRealm) == "function" and getRealm() or nil) --[[@as string?]]
        if type(r) == "string" and not Core.IsSecretValue(r) and r ~= "" then
            localRealm = r
        end
    end
    if type(localRealm) == "string" and not Core.IsSecretValue(localRealm) and localRealm ~= "" then
        local normS = normalizeRealmKey(senderRealm)
        local normL = normalizeRealmKey(localRealm)
        if normS and normL then return normS == normL end
        return senderRealm == localRealm
    end
    return true
end

local recentQueryKeys = {}
local recentQueryOrder = {}
local RECENT_QUERY_CAP = 32

---@param sender string?
---@param requestId string?
---@param now number
---@return boolean
local function hasAnsweredQuery(sender, requestId, now)
    if type(sender) ~= "string" or sender == "" or type(requestId) ~= "string" or requestId == "" then
        return false
    end
    local prevAt = recentQueryKeys[sender .. "|" .. requestId]
    return prevAt ~= nil and now > 0 and (now - prevAt) < RESPOND_INTERVAL
end

---@param sender string?
---@param requestId string?
---@param now number
local function noteQueryAnswered(sender, requestId, now)
    if type(sender) ~= "string" or sender == "" or type(requestId) ~= "string" or requestId == "" then
        return
    end
    local key = sender .. "|" .. requestId
    if not recentQueryKeys[key] then
        recentQueryOrder[#recentQueryOrder + 1] = key
        if #recentQueryOrder > RECENT_QUERY_CAP then
            local evict = table.remove(recentQueryOrder, 1)
            local stillListed = false
            for _, item in ipairs(recentQueryOrder) do
                if item == evict then
                    stillListed = true
                    break
                end
            end
            if not stillListed then
                recentQueryKeys[evict] = nil
            end
        end
    end
    recentQueryKeys[key] = now
end

local PENDING_COMBAT_REQUEST_CAP = 16
local PENDING_COMBAT_MAX_AGE = 120
local pendingCombatQueries = {}
local pendingCombatGears = {}
local combatReplayScheduled = false

---@param requestId string?
---@param chatType string?
---@param sender string?
---@param senderGUID string?
local function enqueuePendingCombatQuery(requestId, chatType, sender, senderGUID)
    local reqKey = (type(requestId) == "string" and not Core.IsSecretValue(requestId)) and requestId or ""
    local senderKey = (type(sender) == "string" and not Core.IsSecretValue(sender)) and sender or ""
    local guidKey = (type(senderGUID) == "string" and not Core.IsSecretValue(senderGUID)) and senderGUID or ""
    for i = 1, #pendingCombatQueries do
        local item = pendingCombatQueries[i]
        if item.requestId == reqKey and item.sender == senderKey then
            return
        end
    end
    if #pendingCombatQueries >= PENDING_COMBAT_REQUEST_CAP then
        table.remove(pendingCombatQueries, 1)
    end
    pendingCombatQueries[#pendingCombatQueries + 1] = {
        requestId = reqKey,
        chatType = chatType,
        sender = senderKey,
        senderGUID = guidKey ~= "" and guidKey or nil,
        queuedAt = getClock(),
    }
end

---@param requestId string?
---@param chatType string?
---@param sender string?
---@param guid string?
local function enqueuePendingCombatGear(requestId, chatType, sender, guid)
    local reqKey = (type(requestId) == "string" and not Core.IsSecretValue(requestId)) and requestId or ""
    local senderKey = (type(sender) == "string" and not Core.IsSecretValue(sender)) and sender or ""
    local guidKey = (type(guid) == "string" and not Core.IsSecretValue(guid)) and guid or ""
    if guidKey == "" then
        return
    end
    for i = 1, #pendingCombatGears do
        local item = pendingCombatGears[i]
        if item.requestId == reqKey and item.sender == senderKey and item.guid == guidKey then
            return
        end
    end
    if #pendingCombatGears >= PENDING_COMBAT_REQUEST_CAP then
        table.remove(pendingCombatGears, 1)
    end
    pendingCombatGears[#pendingCombatGears + 1] = {
        requestId = reqKey,
        chatType = chatType,
        sender = senderKey,
        guid = guidKey,
        queuedAt = getClock(),
    }
end

---@param requestId string?
---@param chatType string?
---@param sender string?
---@param senderGUID string?
---@return boolean, string?
local function respondToQuery(requestId, chatType, sender, senderGUID)
    if not isAddonEnabled() then
        return false, "disabled"
    end
    if isInCombatLockdown() then
        enqueuePendingCombatQuery(requestId, chatType, sender, senderGUID)
        return false, "combat"
    end
    if isOwnSender(sender, senderGUID) then
        countOutcome("querySelfSkipped")
        return false
    end
    local now = getClock()
    if lastRespondAt > 0 and (now - lastRespondAt) < RESPOND_INTERVAL then
        return false, "cooldown"
    end
    -- Inbound ids are clamped at the door; this is the second gate for any
    -- path that hands us a request id directly.
    requestId = (type(requestId) == "string" and requestId or ""):sub(1, 8)
    if hasAnsweredQuery(sender, requestId, now) then
        return false
    end
    -- F2: do NOT arm the respond gate here. A query with no RankDB (or one that
    -- produces no answer) must not burn the 20-second window, or the next
    -- genuinely answerable query inside it is silently suppressed. The gate is
    -- advanced below, only after an answer has actually been enqueued.
    local db = namespace.RankDB
    if type(db) ~= "table" then
        return false
    end

    local answerType, answerTarget = answerForQuery(chatType)

    enqueueOwnRecord(requestId, answerType, answerTarget)

    -- A short digest of the best records we hold, so a fresh client learns the
    -- top of the ladder without waiting for every holder to broadcast. Capped at
    -- two per message and four in total: the point is to seed, not to mirror the
    -- database over the wire. A digest rides only when the query's own
    -- transport can carry an answer (answerType non-nil); a dead transport
    -- skips both the S and the digest and counts the skip. A two-record
    -- digest that no longer fits the 240-byte door travels as two
    -- single-record messages instead of being dropped (audit §3.2 measured
    -- a 319-byte S against this exact shape).
    if type(db.GetTopRecords) == "function" and answerType then
        local top = db.GetTopRecords(4)
        if type(top) == "table" and #top > 0 then
            for index = 1, #top, 2 do
                local first = RankSync.SerializeRecord(top[index])
                local second = top[index + 1] and RankSync.SerializeRecord(top[index + 1]) or nil
                if first then
                    local head = "T;" .. requestId .. ";"
                    local paired = second
                        and (head .. first .. ";" .. second) or nil
                    if paired and #paired <= MAX_PAYLOAD_BYTES then
                        RankSync.Enqueue(paired, answerType, answerTarget)
                    else
                        -- Over the 240-byte door: the pair travels as TWO
                        -- single-record messages rather than one oversize
                        -- enqueue or one skipped member. Dropping the second
                        -- record here was the bug the fat-digest check caught:
                        -- the split has to split BOTH directions of the pair.
                        RankSync.Enqueue(head .. first, answerType, answerTarget)
                        if second then
                            RankSync.Enqueue(head .. second, answerType, answerTarget)
                        end
                    end
                end
            end
        end
    end
    -- F2: the answer was produced -- arm the respond gate now, so a burst of
    -- concurrent queries still gets exactly one answer per RESPOND_INTERVAL,
    -- but a query that could not be answered did not consume the window.
    if answerType then
        lastRespondAt = now
        noteQueryAnswered(sender, requestId, now)
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Gear on demand (Stage 4)
-- ---------------------------------------------------------------------------
--
-- Only the owner of a character reliably holds its current gear: peers keep
-- gear for at most 32 characters for 300 s (Cache 32/300, frozen inputs).
-- So a gear query is answered live from session truth -- the owner from
-- Scanner.GetCurrent().revision, a peer only from a FRESH remote entry --
-- and every answer is persisted by the RECEIVER into the bounded RankDB gear
-- table the panel renders dimmed when no fresh scan exists.
--
-- G/D framing (the version sits in field 2 for every type, so one gate
-- covers all): G;<ver>;<reqID>;<guid> and
-- D;<ver>;<reqID>;<guid>;<t>;<seq>/<of>;<blob>. <t> is the SENDER's
-- server-time stamp for the gear -- not in the brief's §1.1 sketch, but §3
-- dedup ("store iff incoming.t > stored.t", "missing t treated as 0") and
-- the stale-D check need a sender clock on the wire, and nothing else can
-- carry it. The blob is the §2.2 run (slot=itemID, REQUIRED_SLOTS order,
-- empties omitted, IDs only); it never contains ";", so fields rejoin
-- safely. of is capped at 4: a full 17-pair ID set needs at most two, so
-- four is headroom, and anything past it is refused + counted, never
-- truncated.
--
-- Throttle: gear shares the bucket, the queue and the token spend -- no
-- second bucket, no direct Enqueue from the G path. Flood control for gear
-- is per-SENDER (lastGearAnswerAt ring, same 20 s value as the Q gate):
-- different senders are never coalesced against each other, but a repeat
-- from the same sender inside the window is. The shared Q lastRespondAt is
-- deliberately NOT armed by gear answers -- a G storm must never suppress
-- rank sync (the starvation-freedom the harness pins). Priority within one
-- G: S (own record) enqueues before any D chunk.

local GEAR_MAX_CHUNKS = 4
local GEAR_RING_BOUND = 64

-- Per-sender last-answer ring: module-local, session-only, bounded (the
-- deleted whisper ring's size is the precedent only).
local lastGearAnswerAt = {}
local lastGearOrder = {}

-- Canonical slot order: the Scanner export when loaded, the RankDB copy
-- when it is not (the browser harness loads no Scanner). Both lists carry
-- the same members; a parity check pins them together.
local function gearSlotOrder()
    local scanner = namespace.Scanner
    if type(scanner) == "table" and type(scanner.REQUIRED_SLOTS) == "table" then
        return scanner.REQUIRED_SLOTS
    end
    local db = namespace.RankDB
    if type(db) == "table" and type(db.GEAR_SLOTS) == "table" then
        return db.GEAR_SLOTS
    end
    return { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
end

-- Build the sparse §2.2 run from a Scanner revision slot table
-- ({slotID -> {itemID = {value = n}, ...}}; confirmed-empty cells carry no
-- itemID and are omitted, like non-positive ids). Ascending canonical
-- order, so chunk splits and dedup comparisons are deterministic. Empty
-- gear (nothing equipped) is nil -- an empty blob is never sent.
---@param slots table<integer, table|string>?
---@return string?
function RankSync.BuildGearBlob(slots)
    if type(slots) ~= "table" then
        return nil
    end
    local order = gearSlotOrder()
    local allowed = {}
    for _, slotID in ipairs(order --[[@as integer[] ]]) do
        allowed[slotID] = true
    end
    local bySlot = {} ---@type table<integer, integer>
    for slotID, cell in pairs(slots) do
        ---@cast slotID integer
        if allowed[slotID] and type(cell) == "table" then
            local value = cell.itemID and cell.itemID.value or nil --[[@as number?]]
            if value == nil then
                value = tonumber(cell)
            end
            value = tonumber(value)
            if value and value > 0 and value == math.floor(value) then
                bySlot[slotID] = value
            end
        end
    end
    local out = {}
    for _, slotID in ipairs(order --[[@as integer[] ]]) do
        if bySlot[slotID] then
            out[#out + 1] = slotID .. "=" .. bySlot[slotID]
        end
    end
    if #out == 0 then
        return nil
    end
    return table.concat(out, ",")
end

-- Chunk the pair-run at pair boundaries, greediest-first. This EXTENDS the
-- digest-split machinery (paired single-record messages, above) rather than
-- duplicating it: a digest is two independent records, but a gear blob is
-- one ordered run, so the split point moves INSIDE the run. Each chunk plus
-- full framing stays at or under the door; a single pair always fits (max
-- ~10 bytes of pair against a ~157-byte worst-case head), so the loop always
-- makes progress. More chunks than the cap refuses the whole answer.
---@param headLen integer
---@param pairStrings string[]
---@return string[]?
local function chunkGearRun(headLen, pairStrings)
    local budget = MAX_PAYLOAD_BYTES - headLen
    local chunks, current, currentLen = {}, {}, 0
    for _, pair in ipairs(pairStrings) do
        ---@cast pair string
        local add = #pair + (#current > 0 and 1 or 0)
        if #current > 0 and currentLen + add > budget then
            chunks[#chunks + 1] = table.concat(current, ",")
            current, currentLen = {}, 0
            add = #pair
        end
        current[#current + 1] = pair
        currentLen = currentLen + add
    end
    if #current > 0 then
        chunks[#chunks + 1] = table.concat(current, ",")
    end
    if #chunks > GEAR_MAX_CHUNKS then
        return nil
    end
    return chunks
end

---@param raw string?
---@return string?
local function cleanGearGuid(raw)
    if type(raw) ~= "string" then
        return nil
    end
    local clean = raw:gsub("[%c;]", ""):match("^%s*(.-)%s*$") or ""
    if clean == "" or #clean > 128 then
        return nil
    end
    return clean
end

local function serverClock()
    local clockFn = rawget(_G, "GetServerTime") --[[@as function?]]
    if type(clockFn) ~= "function" then
        return 0
    end
    local ok, now = pcall(clockFn)
    if ok and type(now) == "number" and now == now
        and now < math.huge and now > 0 then
        return math.floor(now)
    end
    return 0
end

---@param senderKey string
---@param guid string
local function noteGearAnswer(senderKey, guid)
    local key = tostring(senderKey) .. "\0" .. tostring(guid)
    lastGearAnswerAt[key] = getClock()
    lastGearOrder[#lastGearOrder + 1] = key
    if #lastGearOrder > GEAR_RING_BOUND then
        local evict = table.remove(lastGearOrder, 1)
        local stillListed = false
        for _, listedKey in ipairs(lastGearOrder) do
            if listedKey == evict then
                stillListed = true
                break
            end
        end
        if not stillListed then
            lastGearAnswerAt[evict] = nil
        end
    end
end

-- A repeat for the same sender AND guid while its answer is still queued or
-- the window has not passed coalesces: counted, no second enqueue. Keyed on
-- both -- a per-sender gate alone suppressed the answer for a DIFFERENT peer
-- the same requester opened right after, for the whole 20 s window. A queued
-- scan covers the "still queued" half (an answer sitting in the FIFO past
-- the window must still suppress its own duplicate); the ring covers the
-- "recent" half.
---@param senderKey string
---@param guid string
---@return boolean
local function gearAnswerRecent(senderKey, guid)
    local key = tostring(senderKey) .. "\0" .. tostring(guid)
    local at = lastGearAnswerAt[key]
    if at and (getClock() - at) < RESPOND_INTERVAL then
        return true
    end
    for index = 1, #sendQueue do
        local item = sendQueue[index]
        if item.gearSender == senderKey and item.gearGuid == guid then
            return true
        end
    end
    return false
end

-- Outbound G; throttle: per-guid, bounded, session-only, same 20 s window as
-- the answer gate above. A click is not a promise -- a second click inside
-- the window is coalesced (counted), never queued twice.
local GEAR_QUERY_INTERVAL = RESPOND_INTERVAL
local lastGearQueryAt = {}
local lastGearQueryOrder = {}
-- Queued copies of a G; per guid: { pending = n, sent = bool }. A query goes
-- out on up to three transports, so it is released once per queued copy. If
-- every copy left the queue without being sent (priority eviction, throttle
-- retries exhausted, a refused send), the throttle is cleared so the next
-- click can ask again immediately instead of being coalesced against a query
-- that never went out.
local queuedGearQuery = {}

---@param guid string
trackGearQueryQueued = function(guid)
    local st = queuedGearQuery[guid]
    if not st then
        st = { pending = 0, sent = false }
        queuedGearQuery[guid] = st
    end
    st.pending = st.pending + 1
end

---@param guid string
---@param sent boolean?
releaseGearQuery = function(guid, sent)
    local st = queuedGearQuery[guid]
    if not st then return end
    if sent then st.sent = true end
    st.pending = st.pending - 1
    if st.pending <= 0 then
        queuedGearQuery[guid] = nil
        if not st.sent then
            lastGearQueryAt[guid] = nil
        end
    end
end

---@param guid string
local function noteGearQuery(guid)
    lastGearQueryAt[guid] = getClock()
    lastGearQueryOrder[#lastGearQueryOrder + 1] = guid
    if #lastGearQueryOrder > GEAR_RING_BOUND then
        local evict = table.remove(lastGearQueryOrder, 1)
        local stillListed = false
        for _, key in ipairs(lastGearQueryOrder) do
            if key == evict then
                stillListed = true
                break
            end
        end
        if not stillListed then
            lastGearQueryAt[evict] = nil
        end
    end
end

---@param guid string
---@return boolean
local function gearQueryRecent(guid)
    local at = lastGearQueryAt[guid]
    return (at ~= nil) and ((getClock() - at) < GEAR_QUERY_INTERVAL)
end

-- Ask peers for one player's gear: G;<ver>;<reqID>;<guid>, the exact shape the
-- inbound G path parses (and clamps to 8 chars). Goes out through broadcastToAll
-- on the normal Enqueue path -- a query keeps rank-query priority and is never
-- a whisper, never isGear detail. The answer arrives as D and is ingested by
-- ingestGearMessage.
---@param guid string?
---@return boolean
function RankSync.RequestGear(guid)
    if not isAddonEnabled() then
        return false
    end
    if Core.IsSecretValue(guid) or type(guid) ~= "string" then
        countOutcome("gearBadGuid")
        return false
    end
    local cleanGuid = cleanGearGuid(guid)
    if not cleanGuid then
        countOutcome("gearBadGuid")
        return false
    end
    if isInCombatLockdown() then
        countOutcome("gearQueryCombatSkipped")
        return false
    end
    if gearQueryRecent(cleanGuid) then
        countOutcome("gearQueryCoalesced")
        return false
    end
    -- Nothing to send on: do not arm the throttle or count a request, or the
    -- next click would be coalesced as if a query had gone out.
    if countAvailableTransports() <= 0 then
        countOutcome("answerNoTransport")
        return false
    end
    local msg = "G;" .. WIRE_VERSION .. ";" .. makeRequestId() .. ";" .. cleanGuid
    noteGearQuery(cleanGuid)
    countOutcome("gearRequested")
    broadcastToAll(msg, cleanGuid)
    return true
end

-- A full queue (50) drops the GEAR chunk, never the probe and never by
-- evicting an older queued message: channel-liveness proof outranks item
-- detail, and so does already-queued rank traffic. Counted adjacent to
-- enqueueOversize (the door bucket), per the brief.
---@param msg string
---@param chatType string
---@param target string?
---@param senderKey string
---@param guid string
---@return boolean
local function enqueueGearChunk(msg, chatType, target, senderKey, guid)
    if #sendQueue >= 50 then
        countOutcome("enqueueOversize")
        return false
    end
    sendQueue[#sendQueue + 1] = {
        msg = msg,
        chatType = chatType,
        target = target,
        gearSender = senderKey,
        gearGuid = guid,
        -- F3: gear detail is not a rank query; do not advance the session's
        -- "query sent" tally when a D chunk goes out.
        isGear = true,
    }
    processQueue()
    return true
end

-- Parse one inbound D. Returns the gear triple or nil. Every failure names
-- its bucket at the call site: unknown version reuses versionReject (no
-- gearVersionReject -- the debug contract stays shape-stable), an
-- unsanitary guid counts gearBadGuid like the G path, an impossible
-- sequence counts gearRefused, and an empty blob is ignored (never sent).
local function parseGearMessage(payload)
    local parts = splitFields(payload)
    if #parts < 7 or parts[1] ~= "D" then
        return nil
    end
    if parts[2] ~= WIRE_VERSION then
        countOutcome("versionReject")
        return nil, "version"
    end
    local guid = cleanGearGuid(parts[4])
    if not guid then
        countOutcome("gearBadGuid")
        return nil, "guid"
    end
    local stamp = math.floor(tonumber(parts[5]) or 0)
    if stamp ~= stamp or stamp < 0 or stamp == math.huge then
        stamp = 0
    end
    local seq, of = (parts[6] or ""):match("^(%d+)/(%d+)$")
    seq, of = tonumber(seq), tonumber(of)
    if not seq or not of or of < 1 or of > GEAR_MAX_CHUNKS
        or seq < 1 or seq > of then
        countOutcome("gearRefused")
        return nil, "refused"
    end
    local blobParts = {}
    for index = 7, #parts do
        blobParts[#blobParts + 1] = parts[index]
    end
    local blob = table.concat(blobParts, ";")
    if blob == "" then
        return nil
    end
    return {
        guid = guid,
        t = stamp,
        blob = blob,
    }
end

---@param parsed table
local function ingestGearMessage(parsed)
    local db = namespace.RankDB
    if type(db) ~= "table"
        or type(db.ParseGearIDs) ~= "function"
        or type(db.StoreGear) ~= "function" then
        return
    end
    local nowSrv = (type(Core.SafeServerTime) == "function" and Core.SafeServerTime())
        or (type(_G.GetServerTime) == "function" and _G.GetServerTime()) or 0
    if type(nowSrv) == "number" and not Core.IsSecretValue(nowSrv) and nowSrv > 2592000
        and type(parsed.t) == "number" and parsed.t >= 1000000000 and (nowSrv - parsed.t) > 2592000 then
        countOutcome("gearStale")
        return
    end
    local ordered, canonical = db.ParseGearIDs(parsed.blob)
    if not ordered then
        return
    end
    local ok, status = db.StoreGear(parsed.guid, parsed.t, canonical)
    if ok and (status == "stored" or status == "merged" or status == "filled") then
        countOutcome("gearStored")
        -- A D; answer just made new gear visible: refresh the leaderboard and
        -- re-render an open gear panel for the same guid so the answer lands
        -- without closing and reopening it.
        scheduleLiveLeaderboardRefresh()
        local browser = namespace.RankBrowser
        if type(browser) == "table" and type(browser.RefreshGearForGUID) == "function" then
            pcall(browser.RefreshGearForGUID, parsed.guid)
        end
    elseif not ok and status == "stale" then
        countOutcome("gearStale")
    end
end

-- Answer one G through the gated responder -- never a direct Enqueue from
-- the dispatch path. Reads session truth only (owner: live revision; peer:
-- fresh remote entry), enqueues S before D, chunks at pair boundaries, and
-- counts every failure. Shared lastRespondAt is deliberately not armed:
-- gear answers pace through per-sender coalescing plus the shared token
-- bucket, so a G storm can never suppress rank sync.
---@param requestId string?
---@param chatType string?
---@param sender string?
---@param guid string?
---@return boolean, string?
local function respondToGear(requestId, chatType, sender, guid)
    if not isAddonEnabled() then
        return false, "disabled"
    end
    if isInCombatLockdown() then
        enqueuePendingCombatGear(requestId, chatType, sender, guid)
        return false, "combat"
    end
    requestId = (type(requestId) == "string" and not Core.IsSecretValue(requestId) and requestId or ""):sub(1, 8)
    local senderKey = (type(sender) == "string" and not Core.IsSecretValue(sender) and sender ~= "") and sender or "?"
    local cleanGuid = cleanGearGuid(guid)
    if not cleanGuid then
        countOutcome("gearBadGuid")
        return false
    end

    local answerType, answerTarget = answerForQuery(chatType)
    if not answerType then
        -- Dead transport: the same counted silent skip as S/T, never a
        -- reroute and never a whisper.
        countOutcome("answerNoTransport")
        return false
    end

    local slots ---@type table?
    local scanner = namespace.Scanner
    if type(scanner) == "table" then
        local mine = ownGUID()
        if mine and cleanGuid == mine and type(scanner.GetCurrent) == "function" then
            ---@type boolean, table?
            local ok, current = pcall(scanner.GetCurrent)
            if ok and type(current) == "table" then
                local state = (current.status or current.state) --[[@as string?]]
                if state == "complete" and type(current.revision) == "table" then
                    slots = current.revision.slots --[[@as table?]]
                end
            end
        elseif type(scanner.GetFreshRemote) == "function" then
            ---@type boolean, table?
            local ok, fresh = pcall(scanner.GetFreshRemote, cleanGuid)
            if ok and type(fresh) == "table" then
                local state = (fresh.state or fresh.status) --[[@as string?]]
                if state == "complete" and type(fresh.revision) == "table" then
                    slots = fresh.revision.slots --[[@as table?]]
                end
            end
        end
    end
    local blob = RankSync.BuildGearBlob(slots)
    local gearStamp = serverClock()
    if not blob then
        local db = namespace.RankDB
        if type(db) == "table" and type(db.GetGear) == "function"
            and type(db.ParseGearIDs) == "function" then
            local okRow, row = pcall(db.GetGear, cleanGuid)
            if okRow and row and type(row) == "table" and type(row.ids) == "string" and row.ids ~= "" then
                local ordered, canonical = db.ParseGearIDs(row.ids)
                if ordered and type(canonical) == "string" and canonical ~= "" then
                    blob = canonical
                    local rowT = math.floor(tonumber(row.t) or 0)
                    if rowT > 0 and rowT < math.huge then
                        gearStamp = rowT
                    else
                        gearStamp = 0
                    end
                end
            end
        end
    end
    if not blob then
        -- Missing, pending, unavailable, or freshness-expired: silence with
        -- a counter, exactly like the harness-era unknown-GUID rule.
        countOutcome("gearNoData")
        return false
    end

    if gearAnswerRecent(senderKey, cleanGuid) then
        countOutcome("gearCoalesced")
        return false, "cooldown"
    end

    -- The G answer's S drops (never evicts) at the cap, like every D
    -- chunk below: channel-liveness proof and already-queued traffic outrank
    -- a redundant own-record copy.
    enqueueOwnRecord(requestId, answerType, answerTarget, true)

    local pairStrings = {}
    for pair in blob:gmatch("[^,]+") do
        pairStrings[#pairStrings + 1] = pair
    end
    -- seq/of is always three characters ("1/1".."4/4": of never exceeds the
    -- cap), so the head length is exact before the chunk count is known.
    local stampText = tostring(gearStamp)
    local headLen = 4 + (#requestId + 1) + (#cleanGuid + 1) + (#stampText + 1) + 4
    local chunks = chunkGearRun(headLen, pairStrings)
    if not chunks then
        countOutcome("gearRefused")
        return false
    end
    local served = false
    for seq = 1, #chunks do
        local msg = "D;" .. WIRE_VERSION .. ";" .. requestId .. ";" .. cleanGuid
            .. ";" .. stampText .. ";" .. seq .. "/" .. #chunks .. ";" .. chunks[seq]
        if enqueueGearChunk(msg, answerType, answerTarget, senderKey, cleanGuid) then
            served = true
        end
    end
    if served then
        noteGearAnswer(senderKey, cleanGuid)
    end
    return served
end

-- Rebuild one record from a run of already-split fields.
--
-- The field order MUST match SerializeRecord exactly: R, version token,
-- guid, name, classID, gs, ilvl, timestamp, specID, guild, level, pvpRank,
-- arena. It is duplicated rather than shared because the wire format is the
-- more stable of the two: if the serializer's field order ever changes, BOTH
-- functions have to change together and a reader needs to see that, which a
-- shared helper would hide. A run that does not carry this client's version
-- is refused and counted (versionReject), never inferred.
---@param parts string[]
---@param start integer
---@return TacoTipExtrasRankRecord?
local function recordFromParts(parts, start)
    if parts[start] ~= "R" then
        return nil
    end
    if parts[start + 1] ~= WIRE_VERSION then
        countOutcome("versionReject")
        return nil
    end
    local classID = safeNumber(parts[start + 4], 0)
    return {
        guid = safeString(parts[start + 2]),
        name = safeString(parts[start + 3]),
        classID = classID,
        class = classTokenFromID(classID),
        specID = safeNumber(parts[start + 8], 0),
        gs = safeNumber(parts[start + 5], 0),
        ilvl = safeNumber(parts[start + 6], 0),
        timestamp = safeNumber(parts[start + 7], 0),
        guild = safeString(parts[start + 9]),
        level = safeNumber(parts[start + 10], 0),
        pvpRank = safeNumber(parts[start + 11], 0),
        arena = safeNumber(parts[start + 12], 0),
        source = "sync",
    }
end

-- Store every record carried by an S or T payload.
--
-- The payload is NOT a list of "R;..." strings -- the records share the outer
-- ";" delimiter, so a record is a RUN OF THIRTEEN FIELDS inside one flat split,
-- not a single element. Splitting and reading element 3 would yield the bare
-- letter "R" and silently store nothing, which is the failure this comment
-- exists to prevent. Hence the fixed stride, and hence RECORD_FIELDS being
-- derived from SerializeRecord's layout rather than guessed.
---@param validCount integer
---@param storedCount integer?
local function recordSessionReceive(validCount, storedCount)
    if not syncSession.active or validCount <= 0 then
        return
    end
    syncSession.received = (syncSession.received or 0) + validCount
    syncSession.stored = (syncSession.stored or 0) + (storedCount or 0)
    local nextPct = 0.65 + math.min(0.30, syncSession.received * 0.03)
    if nextPct > (syncSession.percent or 0) then
        syncSession.percent = math.min(0.95, nextPct)
    end
    syncSession.message = ("Receiving peer records (%d received)..."):format(syncSession.received)
    notifySyncProgress(false)
end

---@param payload string
---@return integer, integer
local function ingestRecords(payload)
    local parts = splitFields(payload)
    local stored, seen, validSeen = 0, 0, 0
    local nowSrv = (type(Core.SafeServerTime) == "function" and Core.SafeServerTime())
        or (type(_G.GetServerTime) == "function" and _G.GetServerTime()) or 0
    local hasCutoff = type(nowSrv) == "number" and not Core.IsSecretValue(nowSrv) and nowSrv > 2592000
    local index = 3
    while index + RECORD_FIELDS - 1 <= #parts do
        if parts[index] ~= "R" then
            break
        end
        seen = seen + 1
        local record = recordFromParts(parts, index)
        if record then
            validSeen = validSeen + 1
        end
        if record and namespace.RankDB
            and type(namespace.RankDB.StoreRecord) == "function" then
            if not recordIsSameRealm(record) then
                countOutcome("recordRejected")
                lastRecordRejectedReason = "foreign-realm"
            elseif hasCutoff and type(record.timestamp) == "number" and record.timestamp >= 1000000000 and (nowSrv - record.timestamp) > 2592000 then
                countOutcome("recordRejected")
                lastRecordRejectedReason = "expired"
            else
                local storedOK, storeReason = namespace.RankDB.StoreRecord(record)
                if storedOK then
                    if storeReason ~= "up-to-date" then
                        stored = stored + 1
                        notifyTooltipsForGUID(record.guid)
                    end
                else
                    countOutcome("recordRejected")
                    lastRecordRejectedReason = tostring(storeReason or "unknown")
                end
            end
        end
        index = index + RECORD_FIELDS
    end
    if validSeen > 0 then
        recordSessionReceive(validSeen, stored)
    end
    if stored > 0 then
        scheduleLiveLeaderboardRefresh()
        local browser = namespace.RankBrowser
        if browser and type(browser.AnnounceSyncReceived) == "function" then
            pcall(browser.AnnounceSyncReceived, stored)
        end
    end
    return stored, seen
end

-- Dispatch one inbound payload by its leading type character.
--
-- Published as RankSync.HandlePayload because the event handler is only
-- reachable through a real frame in game, and a protocol that can only be
-- exercised by logging in is a protocol nothing verifies.
--
-- chatType and sender come from CHAT_MSG_ADDON (arg3 channel / chat type,
-- arg4 sender). A query whose transport cannot carry an answer is a counted
-- silent skip (answerNoTransport) -- never a guessed broadcast, and never a
-- whisper: there is no whisper path anywhere.
---@param payload string
---@param chatType string?
---@param sender string?
---@param senderGUID string?
local function handlePayload(payload, chatType, sender, senderGUID)
    if type(payload) ~= "string" or Core.IsSecretValue(payload) then
        return
    end
    local kind = payload:sub(1, 1)

    if kind == "R" then
        if isOwnSender(sender, senderGUID) then
            return
        end
        local rec = RankSync.DeserializeRecord(payload)
        if rec then
            if not recordIsSameRealm(rec) then
                countOutcome("recordRejected")
                lastRecordRejectedReason = "foreign-realm"
                return
            end
            local nowSrv = (type(Core.SafeServerTime) == "function" and Core.SafeServerTime())
                or (type(_G.GetServerTime) == "function" and _G.GetServerTime()) or 0
            if type(nowSrv) == "number" and not Core.IsSecretValue(nowSrv) and nowSrv > 2592000
                and type(rec.timestamp) == "number" and rec.timestamp >= 1000000000 and (nowSrv - rec.timestamp) > 2592000 then
                countOutcome("recordRejected")
                lastRecordRejectedReason = "expired"
                return
            end
        end
        if rec and namespace.RankDB
            and type(namespace.RankDB.StoreRecord) == "function" then
            local storedOK, storeReason = namespace.RankDB.StoreRecord(rec)
            local isNewOrUpdated = storedOK and storeReason ~= "up-to-date"
            recordSessionReceive(1, isNewOrUpdated and 1 or 0)
            if isNewOrUpdated then
                notifyTooltipsForGUID(rec.guid)
                scheduleLiveLeaderboardRefresh()
                local browser = namespace.RankBrowser
                if browser and type(browser.AnnounceSyncReceived) == "function" then
                    pcall(browser.AnnounceSyncReceived, 1)
                end
            elseif not storedOK then
                -- M-5, the single-record arm: same count, same reason.
                countOutcome("recordRejected")
                lastRecordRejectedReason = tostring(storeReason or "unknown")
            end
        elseif rec then
            recordSessionReceive(1, 0)
        end
        return
    end

    if kind == "Q" then
        -- Ignore self-echoed queries returned by CHAT_MSG_ADDON before consuming
        -- inbound rate budget, spawning a timer, or arming the 20s respond cooldown.
        if isOwnSender(sender, senderGUID) then
            countOutcome("querySelfSkipped")
            return
        end
        -- The inbound flood door: past the window the payload is refused
        -- BEFORE any timer is scheduled, so a burst cannot spawn a timer
        -- per payload.
        if not inboundWindowAllows() then
            return
        end
        -- Clamp BEFORE anything downstream can echo it back whole: an inbound
        -- "Q" with hundreds of id bytes would otherwise ride the response and
        -- eat the record budget byte for byte.
        local requestId = (payload:match("^Q;([^;]+)") or ""):sub(1, 8)
        -- Jittered, so ten clients joining together do not answer in the same
        -- instant and evict each other through the send queue's cap.
        local delay = RESPOND_JITTER_MIN
            + math.random() * (RESPOND_JITTER_MAX - RESPOND_JITTER_MIN)
        local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
        if type(cTimer) == "table" and type(cTimer.After) == "function" then
            pcall(cTimer.After, delay, function()
                pcall(respondToQuery, requestId, chatType, sender, senderGUID)
            end)
        else
            respondToQuery(requestId, chatType, sender, senderGUID)
        end
        return
    end

    if kind == "S" or kind == "T" then
        if isOwnSender(sender, senderGUID) then
            return
        end
        ingestRecords(payload)
        return
    end

    if kind == "G" then
        if isOwnSender(sender, senderGUID) then
            countOutcome("querySelfSkipped")
            return
        end
        -- G;<ver>;<reqID>;<guid>. The version sits in field 2 like every
        -- other type, so the diet's single versionReject gate covers gear
        -- queries too -- an old (or future) client hears silence, exactly
        -- like an old R. The id is clamped at the door (a hundreds-of-bytes
        -- G id must never ride the D answer byte-for-byte), and the answer
        -- runs jittered through the gated responder, never a direct Enqueue.
        local parts = splitFields(payload)
        if parts[2] ~= WIRE_VERSION then
            countOutcome("versionReject")
            return
        end
        local requestId = (parts[3] or ""):sub(1, 8)
        local guid = parts[4] or ""
        -- The same inbound flood door as the Q path: a gear query spawns a
        -- timer exactly like a record query does.
        if not inboundWindowAllows() then
            return
        end
        local delay = RESPOND_JITTER_MIN
            + math.random() * (RESPOND_JITTER_MAX - RESPOND_JITTER_MIN)
        local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
        local okTimer = type(cTimer) == "table" and type(cTimer.After) == "function"
            and pcall(cTimer.After, delay, function()
                pcall(respondToGear, requestId, chatType, sender, guid)
            end)
        if not okTimer then
            respondToGear(requestId, chatType, sender, guid)
        end
        return
    end

    if kind == "D" then
        if isOwnSender(sender, senderGUID) then
            return
        end
        local parsed = parseGearMessage(payload)
        if parsed then
            -- F4: a D chunk is gear DETAIL, not a rank record. Routing it through
            -- recordSessionReceive inflated 'received' and produced a false
            -- "Sync complete: N peer records up to date". Gear ingestion has
            -- its own outcome buckets (gearStored/gearStale/gearRefused); do
            -- not fold it into the rank-record session tally.
            ingestGearMessage(parsed)
        end
        return
    end
end

RankSync.HandlePayload = handlePayload
RankSync.RESPOND_INTERVAL = RESPOND_INTERVAL
RankSync.INBOUND_WINDOW_MAX = INBOUND_WINDOW_MAX
RankSync.INBOUND_WINDOW_SECONDS = INBOUND_WINDOW_SECONDS

---@param token integer
local function finishSyncSession(token)
    if token ~= syncSession.token or not syncSession.active then
        return
    end
    syncSession.active = false
    syncSession.finishedAt = getClock()
    syncSession.percent = 1
    local transports = countAvailableTransports()
    syncSession.transports = transports
    local received = syncSession.received or 0
    local stored = syncSession.stored or 0
    local sent = syncSession.sent or 0
    local dispatched = syncSession.dispatched or 0
    local failedSends = syncSession.failedSends or 0
    local queued = syncSession.queued or 0

    if received > 0 then
        syncSession.status = "complete"
        syncSession.reason = nil
        if stored > 0 then
            syncSession.message = ("Sync complete: %d received (%d updated)."):format(received, stored)
        else
            syncSession.message = ("Sync complete: %d peer record%s up to date."):format(
                received, received == 1 and "" or "s")
        end
    elseif sent > 0 then
        syncSession.status = "complete"
        syncSession.reason = nil
        syncSession.message = ("Sync complete: %d query sent (up to date)."):format(sent)
    elseif dispatched > 0 and sent == 0 then
        syncSession.status = "failed"
        if failedSends > 0 then
            syncSession.reason = "send_failed"
            syncSession.message = "Sync failed: unable to send addon messages."
        else
            syncSession.reason = "throttled"
            syncSession.message = "Sync failed: addon traffic throttled."
        end
    elseif queued > 0 and dispatched == 0 and transports > 0 then
        syncSession.status = "complete"
        syncSession.reason = nil
        syncSession.message = ("Sync queued (%d transport%s)."):format(
            transports, transports == 1 and "" or "s")
    elseif transports == 0 then
        syncSession.status = "failed"
        syncSession.reason = "no_transport"
        syncSession.message = "Sync failed: no active transport (guild, party, or channel)."
    else
        syncSession.status = "failed"
        syncSession.reason = "no_dispatch"
        syncSession.message = "Sync failed: unable to dispatch query."
    end
    notifySyncProgress(true)
end

---@param token integer
---@param cTimer table?
local function scheduleFinishWindow(token, cTimer)
    if type(cTimer) == "table" and type(cTimer.After) == "function" then
        cTimer.After(1.8, function()
            if token ~= syncSession.token or not syncSession.active then
                return
            end
            if (syncSession.percent or 0) < 0.82 then
                syncSession.percent = 0.82
            end
            syncSession.message = ("Collecting peer responses (%d received)..."):format(syncSession.received or 0)
            notifySyncProgress(false)
        end)
        cTimer.After(3.8, function()
            finishSyncSession(token)
        end)
    else
        finishSyncSession(token)
    end
end

local SYNC_THROTTLE_SECONDS = 30
local lastSyncAt = 0

-- Join the channel and then ASK. A query sent before the join lands reaches
-- nobody, and GetChannelName can lag the join by a frame or two, so the first
-- attempt is retried once rather than fired into a channel id that is still nil.
---@param retries integer
---@param token integer
---@param isManual boolean?
local function joinThenQuery(retries, token, isManual)
    if not isAddonEnabled() then
        return
    end
    retries = retries or 0
    token = token or syncSession.token
    if token ~= syncSession.token or not syncSession.active then
        return
    end
    local g = _G
    local getChan = rawget(g, "GetChannelName") --[[@as function?]]
    local cTimer = rawget(g, "C_Timer") --[[@as table?]]
    -- Ensure default zone channels (General, Trade) have established slot 1 before joining ttgssync (up to 3 attempts)
    if retries < 3 and type(getChan) == "function" and type(cTimer) == "table" and type(cTimer.After) == "function" then
        local ok1, id1 = pcall(getChan, 1)
        if not (ok1 and type(id1) == "number" and id1 > 0) then
            if token == syncSession.token and syncSession.active then
                syncSession.percent = math.min(0.35, 0.20 + retries * 0.05)
                syncSession.message = "Waiting for chat channels..."
                notifySyncProgress(false)
            end
            cTimer.After(isManual and 2.5 or 5.0, function()
                -- F5: a newer SyncNow may have advanced the token (or ended the
                -- session) while this timer was pending. A stale retry must
                -- never re-drive the join/query path on the new session's behalf.
                if token ~= syncSession.token or not syncSession.active then
                    return
                end
                joinThenQuery(retries + 1, token, isManual)
            end)
            return
        end
    end

    -- A restricted chat state blocks the protected join. Pause this session
    -- instead of scheduling the usual retry: retrying lands on the same blocked
    -- call every time, and the ADDON_ACTION_BLOCKED report is worse than a
    -- session that says why it stopped. ADDON_RESTRICTION_STATE_CHANGED
    -- re-drives the sync once the restriction lifts, which is why lastSyncAt is
    -- cleared here -- the ordinary 30 s throttle must not delay that retry.
    local joined = joinSyncChannel()
    if joined == false then
        lastSyncAt = 0
        if token == syncSession.token and syncSession.active then
            syncSession.active = false
            syncSession.status = "failed"
            syncSession.reason = "chat_restricted"
            syncSession.percent = 1
            syncSession.message = "Sync paused: the client restricts addon chat right now."
            notifySyncProgress(true)
        end
        return
    end
    armChannelProbe()
    if token == syncSession.token and syncSession.active then
        syncSession.transports = countAvailableTransports()
        if (syncSession.percent or 0) < 0.35 then
            syncSession.percent = 0.35
        end
        syncSession.message = "Transports ready, sending query..."
        notifySyncProgress(false)
    end

    if channel.id and channel.id > 0 then
        RankSync.RequestSync()
        scheduleFinishWindow(token, cTimer)
        return
    end
    if type(cTimer) == "table" and type(cTimer.After) == "function" then
        if token == syncSession.token and syncSession.active then
            syncSession.percent = math.max(syncSession.percent or 0, 0.42)
            syncSession.message = "Waiting for sync channel..."
            notifySyncProgress(false)
        end
        cTimer.After(isManual and 1.5 or 4.0, function()
            -- F5: same stale-callback guard -- a superseded session's deferred
            -- channel join must not send a query or schedule a finish window
            -- onto the current session.
            if token ~= syncSession.token or not syncSession.active then
                return
            end
            -- The deferral can land inside a restriction window (a PvP match
            -- starting during the wait). Re-check before the protected join
            -- and stop the session rather than retrying into a blocked call.
            if joinSyncChannel() == false then
                lastSyncAt = 0
                syncSession.active = false
                syncSession.status = "failed"
                syncSession.reason = "chat_restricted"
                syncSession.percent = 1
                syncSession.message = "Sync paused: the client restricts addon chat right now."
                notifySyncProgress(true)
                return
            end
            armChannelProbe()
            RankSync.RequestSync()
            scheduleFinishWindow(token, cTimer)
        end)
    else
        RankSync.RequestSync()
        scheduleFinishWindow(token, cTimer)
    end
end

-- Sync is re-driven on every transition that can change who is around you.
--
-- PLAYER_ENTERING_WORLD alone covers login, /reload and leaving an instance --
-- Blizzard fires it for each of those -- but it does NOT fire on a loading
-- screen caused by zoning into a new open-world area, and it fires BEFORE the
-- channel prefix is registered on a cold login. Those two gaps are why the
-- leaderboard looked like it only synced sometimes:
--
--   PLAYER_LOGIN            earliest point the prefix can be registered, so
--                           broadcasts from other players are not dropped while
--                           we are still waiting for the world to load
--   PLAYER_ENTERING_WORLD   login, /reload, instance enter and exit
--   ZONE_CHANGED_NEW_AREA   open-world zone changes, which fire no other event
--
-- Every one of them funnels through one throttled path: a loading-screen burst
-- fires these in quick succession, and an unthrottled re-broadcast would put
-- three identical messages on the channel in a second.

-- `force` bypasses the throttle. The automatic triggers must never bypass it --
-- that is the whole point of the throttle -- but a user-initiated refresh is a
-- different thing: the player asked, so waiting 30 seconds for a throttle they
-- cannot see would read as broken. The event handler passes nothing.
---@param force boolean?
---@return boolean
local function syncNow(force)
    if not isAddonEnabled() then
        return false
    end
    -- This throttle measures elapsed time inside one session, never a calendar
    -- date: the value is compared only against lastSyncAt and is not persisted.
    -- Uptime is the correct clock here. Server epoch can be adjusted under us,
    -- while GetTime() cannot, and it is the same clock the send token bucket
    -- above already uses.
    local now = getClock()
    if not force and isInCombatLockdown() then
        return false
    end
    if not force and now > 0 and lastSyncAt > 0
        and (now - lastSyncAt) < SYNC_THROTTLE_SECONDS then
        return false
    end
    lastSyncAt = now

    syncSession.token = (syncSession.token or 0) + 1
    local token = syncSession.token
    syncSession.active = true
    syncSession.status = "syncing"
    syncSession.percent = 0.15
    syncSession.sent = 0
    syncSession.queued = 0
    syncSession.received = 0
    syncSession.stored = 0
    syncSession.dispatched = 0
    syncSession.failedSends = 0
    syncSession.transports = countAvailableTransports()
    syncSession.startedAt = now
    syncSession.finishedAt = 0
    syncSession.reason = nil
    syncSession.message = "Connecting to sync transports..."
    notifySyncProgress(false)

    registerPrefix()
    local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
    if type(cTimer) == "table" and type(cTimer.After) == "function" then
        cTimer.After(force and 0.6 or 4.0, function()
            joinThenQuery(0, token, force == true)
        end)
    else
        joinThenQuery(0, token, force == true)
    end
    return true
end

RankSync.SyncNow = syncNow
RankSync.SYNC_THROTTLE_SECONDS = SYNC_THROTTLE_SECONDS

-- /ex debug reads this (Core.lua), per audit §6.2 Stage 1 item 3: sends
-- bucketed by client-declared outcome, queue pressure, the channel machine,
-- and the counted-skip buckets (dead-transport answers, version rejects).
-- It is a snapshot copy, not a live reference.
---@return table
function RankSync.GetDebugState()
    local copy = {}
    for key, value in pairs(outcomes) do
        copy[key] = value
    end
    return {
        outcomes = copy,
        channelState = channel.state,
        channelId = channel.id,
        channelFailures = channel.failures,
        queueDepth = #sendQueue,
        tokenBucket = tokens,
        selfBroadcastPending = pendingSelfBroadcast,
        lastRecordRejectedReason = lastRecordRejectedReason,
        lastEvictedKind = lastEvictedKind,
    }
end

---@return boolean registered, (number|string)? result
function RankSync.GetPrefixStatus()
    return prefixRegistered, prefixResult
end

-- CHAT_MSG_ADDON argument order (source:
-- /home/sam/wow-ui-source/.../Blizzard_APIDocumentationGenerated/
-- ChatInfoDocumentation.lua:617-628): arg1 prefix, arg2 text, arg3 channel
-- (chat type), arg4 sender. The pre-Stage-1 handler read only arg1/arg2 -- the
-- reason every answer could be channel-only -- so arg3 and arg4 are threaded
-- into the payload dispatch now.
local lastKnownGroupSize = 0
local lastChannelSuppressAt = 0

---@param ... TacoTipExtrasValue?
local function onEvent(...)
    local event = select(2, ...) --[[@as string?]]
    local arg1 = select(3, ...) --[[@as TacoTipExtrasValue?]]
    local arg2 = select(4, ...) --[[@as TacoTipExtrasValue?]]
    local arg3 = select(5, ...) --[[@as TacoTipExtrasValue?]]
    local arg4 = select(6, ...) --[[@as TacoTipExtrasValue?]]
    local arg10 = select(12, ...) --[[@as TacoTipExtrasValue?]]
    if event == "CHAT_MSG_ADDON" then
        if not isAddonEnabled() then
            return
        end
        if not Core.IsSecretValue(arg1) and arg1 == PREFIX
            and not Core.IsSecretValue(arg2) and type(arg2) == "string" then
            local safeChat = (not Core.IsSecretValue(arg3) and type(arg3) == "string") and arg3 --[[@as string]] or nil
            local safeSender = (not Core.IsSecretValue(arg4) and type(arg4) == "string") and arg4 --[[@as string]] or nil
            local safeSenderGUID = (not Core.IsSecretValue(arg10) and type(arg10) == "string" and arg10 ~= "")
                and arg10 --[[@as string]] or nil
            -- The wire is the least trusted input this addon sees, and the
            -- handler runs store/sanitizer/clock code inside the client's
            -- frame script. One raise used to abort the payload silently;
            -- it is now contained and counted, and the success path is
            -- byte-identical to the unguarded call.
            local okPayload, payloadErr = pcall(RankSync.HandlePayload, arg2, safeChat, safeSender, safeSenderGUID)
            if not okPayload then
                countOutcome("payloadError")
                lastRecordRejectedReason = tostring(payloadErr or "unknown")
            end
        end
    elseif event == "PLAYER_LOGIN" then
        registerPrefix()
        removeSyncChannelIfMade()
    elseif event == "PLAYER_ENTERING_WORLD"
        or event == "ZONE_CHANGED_NEW_AREA" then
        removeSyncChannelIfMade()
        suppressChannelFromChat(CHANNEL_NAME)
        if isAddonEnabled() then
            syncNow()
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        local inGroup = false
        if type(_G.IsInGroup) == "function" then
            local okGrp, grpVal = pcall(_G.IsInGroup)
            if okGrp and not Core.IsSecretValue(grpVal) and grpVal == true then
                inGroup = true
            end
        end
        local groupCount = 0
        if inGroup and type(_G.GetNumGroupMembers) == "function" then
            local okCount, count = pcall(_G.GetNumGroupMembers)
            if okCount and not Core.IsSecretValue(count) and type(count) == "number" then
                groupCount = count
            end
        elseif inGroup then
            groupCount = 1
        end
        if isAddonEnabled() and groupCount > lastKnownGroupSize then
            syncNow()
        end
        lastKnownGroupSize = groupCount
    elseif event == "PLAYER_GUILD_UPDATE" then
        local inGuild = false
        if type(_G.IsInGuild) == "function" then
            local okGuild, guildVal = pcall(_G.IsInGuild)
            if okGuild and not Core.IsSecretValue(guildVal) and guildVal == true then
                inGuild = true
            end
        end
        if isAddonEnabled() and inGuild then
            syncNow()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if not isAddonEnabled() then
            return
        end
        ---@param fromTimer boolean?
        local function flushPendingCombatRequests(fromTimer)
            if fromTimer then
                combatReplayScheduled = false
            end
            if isInCombatLockdown() then
                return
            end
            local now = getClock()
            ---@type number?
            local minWait = nil
            if #pendingCombatQueries > 0 then
                local qs = pendingCombatQueries
                pendingCombatQueries = {}
                local keepQ = {}
                for i = 1, #qs do
                    local q = qs[i]
                    local age = (now > 0 and q.queuedAt and q.queuedAt > 0) and (now - q.queuedAt) or 0
                    if age <= PENDING_COMBAT_MAX_AGE then
                        local _, reason = respondToQuery(q.requestId, q.chatType, q.sender, q.senderGUID)
                        if reason == "cooldown" then
                            keepQ[#keepQ + 1] = q
                            local rem = (lastRespondAt > 0 and now > 0)
                                and (RESPOND_INTERVAL - (now - lastRespondAt))
                                or RESPOND_INTERVAL
                            if rem < 0.5 then rem = 0.5 end
                            if not minWait or rem < minWait then minWait = rem end
                        end
                    end
                end
                if #keepQ > 0 then
                    for i = 1, #pendingCombatQueries do
                        keepQ[#keepQ + 1] = pendingCombatQueries[i]
                    end
                    while #keepQ > PENDING_COMBAT_REQUEST_CAP do
                        table.remove(keepQ, 1)
                    end
                    pendingCombatQueries = keepQ
                end
            end
            if #pendingCombatGears > 0 then
                local gs = pendingCombatGears
                pendingCombatGears = {}
                local keepG = {}
                for i = 1, #gs do
                    local g = gs[i]
                    local age = (now > 0 and g.queuedAt and g.queuedAt > 0) and (now - g.queuedAt) or 0
                    if age <= PENDING_COMBAT_MAX_AGE then
                        local _, reason = respondToGear(g.requestId, g.chatType, g.sender, g.guid)
                        if reason == "cooldown" then
                            keepG[#keepG + 1] = g
                            local senderKey = (type(g.sender) == "string" and not Core.IsSecretValue(g.sender) and g.sender ~= "")
                                and g.sender or "?"
                            local cooldownKey = senderKey .. "\0" .. tostring(g.guid or "")
                            local at = lastGearAnswerAt[cooldownKey]
                            local rem = (at and now > 0 and (now - at) < RESPOND_INTERVAL)
                                and (RESPOND_INTERVAL - (now - at))
                                or 2.0
                            if rem < 0.5 then rem = 0.5 end
                            if not minWait or rem < minWait then minWait = rem end
                        end
                    end
                end
                if #keepG > 0 then
                    for i = 1, #pendingCombatGears do
                        keepG[#keepG + 1] = pendingCombatGears[i]
                    end
                    while #keepG > PENDING_COMBAT_REQUEST_CAP do
                        table.remove(keepG, 1)
                    end
                    pendingCombatGears = keepG
                end
            end
            if (#pendingCombatQueries > 0 or #pendingCombatGears > 0) and minWait and not combatReplayScheduled then
                local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
                if type(cTimer) == "table" and type(cTimer.After) == "function" then
                    combatReplayScheduled = true
                    local okReplay = pcall(cTimer.After, minWait + 0.05, function()
                        pcall(flushPendingCombatRequests, true)
                    end)
                    if not okReplay then
                        combatReplayScheduled = false
                    end
                end
            end
        end
        if #pendingCombatQueries > 0 or #pendingCombatGears > 0 then
            flushPendingCombatRequests(false)
        end
        if #deferredInspectBroadcasts > 0 then
            scheduleDeferredInspectFlush(0)
        end
    elseif event == "CHAT_MSG_CHANNEL_NOTICE" or event == "CHANNEL_UI_UPDATE" then
        local nowSup = getClock()
        if nowSup <= 0 or lastChannelSuppressAt <= 0 or (nowSup - lastChannelSuppressAt) >= 1.0 then
            lastChannelSuppressAt = nowSup
            removeSyncChannelIfMade()
            suppressChannelFromChat(CHANNEL_NAME)
        end
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        if channel.state ~= "chat_restricted" and not channel.restricted then
            return
        end
        -- The client documents IsAddOnRestrictionActive as ALWAYS FALSE while
        -- this event is dispatching, so the answer must be read after the
        -- dispatch completes. A zero-delay timer is enough: by the time it
        -- runs the restriction state is live and the join can be re-driven.
        local cTimer = rawget(_G, "C_Timer") --[[@as table?]]
        if not cTimer or type(cTimer) ~= "table" or type(cTimer.After) ~= "function" then
            return
        end
        pcall(cTimer.After, 0, function()
            if (not isAddonEnabled() or isChatRestricted()) then
                return
            end
            channel.restricted = nil
            if channel.state == "chat_restricted" then
                channel.state = "idle"
            end
            -- lastSyncAt was cleared when the session paused, so this is not
            -- held back by the ordinary 30 s re-broadcast throttle.
            syncNow()
        end)
    end
end

if syncFrame then
    syncFrame:RegisterEvent("CHAT_MSG_ADDON")
    syncFrame:RegisterEvent("PLAYER_LOGIN")
    syncFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    syncFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    syncFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    pcall(function()
        syncFrame:RegisterEvent("PLAYER_GUILD_UPDATE")
    end)
    -- Not every client exposes the restriction API; the event is optional and
    -- registration must never abort the rest of the wiring.
    pcall(function()
        syncFrame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end)
    syncFrame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
    syncFrame:RegisterEvent("CHANNEL_UI_UPDATE")
    pcall(function()
        syncFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    end)
    syncFrame:SetScript("OnEvent", onEvent)
    if #sendQueue > 0 then
        armQueueDriver()
    end
end

---@return boolean
function RankSync.ApplySettings()
    local enabled = isAddonEnabled()
    if not enabled then
        for i = #sendQueue, 1, -1 do
            local item = sendQueue[i]
            if type(item) == "table" and item.gearQueryGuid then
                releaseGearQuery(item.gearQueryGuid, false)
            end
            sendQueue[i] = nil
        end
        for i = #pendingCombatQueries, 1, -1 do
            pendingCombatQueries[i] = nil
        end
        for i = #pendingCombatGears, 1, -1 do
            pendingCombatGears[i] = nil
        end
        for i = #deferredInspectBroadcasts, 1, -1 do
            local item = deferredInspectBroadcasts[i]
            if type(item) == "table" and item.guid and deferredInspectMap[item.guid] == item then
                deferredInspectMap[item.guid] = nil
            end
            deferredInspectBroadcasts[i] = nil
        end
        disarmQueueDriver()
        syncSession.token = (syncSession.token or 0) + 1
        syncSession.active = false
        syncSession.status = "idle"
        syncSession.message = ""
        notifySyncProgress(false)
    elseif not isGuildOnlySync() and (channel.state == "dead" or channel.state == "unknown") then
        channel.state = "idle"
    end
    return enabled
end

---@param manual boolean?
---@return boolean
local function syncNowGlobal(manual)
    if type(RankSync.SyncNow) == "function" then
        return RankSync.SyncNow(manual)
    end
    return false
end
rawset(_G, "TacoTipExtrasSyncNow", syncNowGlobal)

local function getSyncProgressGlobal()
    if type(RankSync.GetSyncProgress) == "function" then
        return RankSync.GetSyncProgress()
    end
    return nil
end
rawset(_G, "TacoTipExtrasGetSyncProgress", getSyncProgressGlobal)
