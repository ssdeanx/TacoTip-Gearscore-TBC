local _, namespace = ...

local Scoring = {}

if type(namespace) == "table" then
    namespace.Scoring = Scoring
end

local REQUIRED_SLOTS = {
    1, 2, 3, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18,
}

-- The base GearScore is NOT computed here.
--
-- This file used to carry its own copy of the formula (FORMULAS, QUALITY_RULES,
-- SCORE_SCALE, HUNTER_MELEE/HUNTER_RANGED) and it was WRONG: TacoTip's
-- gearscore.lua selects between formula table B and formula table A above
-- ilvl 120, and this copy only had B. Measured divergence on TBC:
-- HEAD rar 4 ilvl 200 -> ours 310, the reimplementation 269; a 2H at ilvl 200
-- -> ours 621, the reimplementation 539. So the add-on rendered a DIFFERENT
-- number than the tooltip it was attached to.
--
-- The enhancer's genuine value-add over TacoTip is small and must survive:
-- enchant bonus (x1.05), gem bonus (+5 per socket) and the equipped-comparison
-- lines. Those are deltas ON TOP of a score, so they belong here; the score
-- itself belongs to TT_GS. Every base value now comes from
-- TT_GS:GetItemScore / TT_GS:GetItemHunterScore, which is the same call the
-- tooltip makes, so the two can never disagree.
--
-- SLOT_POLICIES keeps only what is about the SLOT rather than the arithmetic:
-- which slots can be enchanted, and for potential purposes whether a physical
-- ranged slot is scope-capable. The `weight` column is gone -- that was the
-- duplicated formula.
local SLOT_POLICIES = {
    INVTYPE_RELIC = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_TRINKET = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_2HWEAPON = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_WEAPONMAINHAND = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_WEAPONOFFHAND = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_RANGED = { currentEnchant = true, potentialEnchant = "conditional" },
    INVTYPE_THROWN = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_RANGEDRIGHT = { currentEnchant = true, potentialEnchant = "conditional" },
    INVTYPE_SHIELD = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_WEAPON = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_HOLDABLE = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_HEAD = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_NECK = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_SHOULDER = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_CHEST = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_ROBE = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_WAIST = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_LEGS = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_FEET = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_WRIST = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_HAND = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_FINGER = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_CLOAK = { currentEnchant = true, potentialEnchant = true },
    INVTYPE_BODY = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_TABARD = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_AMMO = { currentEnchant = false, potentialEnchant = false },
    INVTYPE_BAG = { currentEnchant = false, potentialEnchant = false },
}

local SOCKET_DERIVED_ITEM_FIELDS = {
    "emptyScoreBearingSockets",
    "completion",
    "potentialDelta",
}

local LEVEL_GATED_ITEM_FIELDS = {
    "missingEnchant",
    "missingEnchantDelta",
    "emptyScoreBearingSockets",
    "completion",
    "potentialDelta",
}

local STATUS_PRIORITY = {
    unknown = 1,
    pending = 2,
    unavailable = 3,
    stale = 4,
    contradictory = 5,
}

local ENCHANT_MULTIPLIER = 1.05
local GEM_BONUS = 5
local MAIN_HAND_SLOT = 16
local OFF_HAND_SLOT = 17

-- The number of gem positions an item link carries.
--
-- ParseEquippedLink reads the enchant field and then EXACTLY three gem fields
-- (the payload's fields 3 to 6), so the parsed gem list has three positions
-- and no more. That number is the bound the socket capacity is reconciled
-- against: a capacity that cannot hold the gems the link reports is too
-- SMALL, and a capacity above the number of positions the link carries is too
-- LARGE. Both are contradictions -- neither can publish a number.
--
-- Exported so the Scanner uses the SAME bound rather than a second copy of it.
local SOCKET_POSITIONS = 3
Scoring.SOCKET_POSITIONS = SOCKET_POSITIONS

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
local function isInteger(value)
    return isFiniteNumber(value) and (value --[[@as number]]) % 1 == 0
end

---@param value TacoTipExtrasValue?
---@return boolean
local function isNonnegativeInteger(value)
    return isInteger(value) and (value --[[@as number]]) >= 0
end

---@param value TacoTipExtrasValue?
---@return boolean
local function isPositiveInteger(value)
    return isInteger(value) and (value --[[@as number]]) > 0
end

---@return boolean
local function isRetailClient()
    local core = type(namespace) == "table" and namespace.Core
    if type(core) == "table" and type(core.IsRetailClient) == "function" then
        local ok, val = pcall(core.IsRetailClient)
        if ok and type(val) == "boolean" then
            return val
        end
    end
    local libStub = rawget(_G, "LibStub") --[[@as function|table?]]
    if libStub then
        local okLib, ci = pcall(libStub --[[@as function]], "LibForeverInspector", true)
        if okLib and type(ci) == "table" and type(ci.IsRetail) == "function" then
            local okAns, res = pcall(ci.IsRetail, ci)
            if okAns and type(res) == "boolean" then
                return res
            end
        end
    end
    if type(_G.GetBuildInfo) == "function" then
        local _, _, _, ret4 = _G.GetBuildInfo()
        local iface = (type(ret4) == "number" and ret4) or 0
        if iface >= 100000 then
            return true
        end
        if iface > 0 then
            return false
        end
    end
    return _G.CharacterRangedSlot == nil and _G.CharacterModelScene ~= nil
end

---@return boolean
local function isForeverClient()
    local core = type(namespace) == "table" and namespace.Core
    if type(core) == "table" and type(core.IsForeverClient) == "function" then
        local ok, val = pcall(core.IsForeverClient)
        if ok and type(val) == "boolean" then
            return val
        end
    end
    local libStub = rawget(_G, "LibStub") --[[@as function|table?]]
    if libStub then
        local okLib, ci = pcall(libStub --[[@as function]], "LibForeverInspector", true)
        if okLib and type(ci) == "table" and type(ci.IsForever) == "function" then
            local okAns, res = pcall(ci.IsForever, ci)
            if okAns and res == true then
                return true
            end
        end
    end
    if type(_G.GetBuildInfo) == "function" then
        local _, _, _, ret4 = _G.GetBuildInfo()
        local iface = (type(ret4) == "number" and ret4) or 0
        if iface >= 16000 and iface < 20000 then
            return true
        end
    end
    return false
end

---@return boolean
local function clientHasSockets()
    local core = type(namespace) == "table" and namespace.Core
    if type(core) == "table" and type(core.ClientHasSockets) == "function" then
        local ok, val = pcall(core.ClientHasSockets)
        if ok and type(val) == "boolean" then
            return val
        end
    end
    if isForeverClient() then
        return false
    end
    if isRetailClient() then
        return true
    end
    if type(_G.GetBuildInfo) == "function" then
        local _, _, _, ret4 = _G.GetBuildInfo()
        local iface = (type(ret4) == "number" and ret4) or 0
        if iface >= 20000 and iface < 40000 then
            return true
        end
    end
    return false
end

---@param status string
---@param reason string?
---@return table
local function makeBlocker(status, reason)
    return { status = status, reason = reason }
end

---@param current table?
---@param candidate table?
---@return table?
local function mergeBlocker(current, candidate)
    if not candidate then
        return current
    end
    if not current or STATUS_PRIORITY[candidate.status] > STATUS_PRIORITY[current.status] then
        return candidate
    end
    return current
end

---@param cell table?
---@param label string
---@param validator (fun(v: TacoTipExtrasValue?): boolean)?
---@return TacoTipExtrasValue?, table?
local function readCell(cell, label, validator)
    if type(cell) ~= "table" then
        return nil, makeBlocker("unknown", label .. "-missing")
    end

    if cell.status ~= "complete" then
        if STATUS_PRIORITY[cell.status] then
            return nil, makeBlocker(cell.status, cell.reason or label)
        end
        return nil, makeBlocker("contradictory", label .. "-status")
    end

    if validator and not validator(cell.value) then
        return nil, makeBlocker("contradictory", label .. "-value")
    end

    return cell.value --[[@as TacoTipExtrasValue?]], nil
end

---@param value TacoTipExtrasValue?
---@return table
local function completeMetric(value)
    return { status = "complete", value = value }
end

---@param blocker table
---@return table
local function blockedMetric(blocker)
    return { status = blocker.status, value = nil, reason = blocker.reason }
end

---@param value TacoTipExtrasValue?
---@param blocker table?
---@return table
local function metricFrom(value, blocker)
    if blocker then
        return blockedMetric(blocker)
    end
    return completeMetric(value)
end

---@param payload string
---@return string[]
local function splitColonFields(payload)
    local fields = {}
    local startIndex = 1

    while true do
        local colonIndex = string.find(payload, ":", startIndex, true)
        if not colonIndex then
            fields[#fields + 1] = string.sub(payload, startIndex)
            break
        end
        fields[#fields + 1] = string.sub(payload, startIndex, colonIndex - 1)
        startIndex = colonIndex + 1
    end

    return fields
end

---@param field string
---@return integer?, string?
local function parseEnhancementField(field)
    if field == "" then
        return 0, "blank"
    end
    if not string.match(field, "^%d+$") then
        return nil, nil
    end

    local value = tonumber(field)
    if not isNonnegativeInteger(value) then
        return nil, nil
    end
    if value == 0 then
        return 0, "zero"
    end
    return value, "positive"
end

---@param nativeLink string?
---@return string?
local function extractPayload(nativeLink)
    if type(nativeLink) ~= "string" or nativeLink == "" then
        return nil
    end
    if string.sub(nativeLink, 1, 5) == "item:" then
        if string.find(nativeLink, "|", 1, true) then
            return nil
        end
        return nativeLink
    end
    -- Retail item links are coloured with a NAMED colour escape of the form
    -- "|cnIQx" (e.g. "|cnIQ6|Hitem:...") instead of the legacy
    -- "|cAARRGGBB" colour code, and every other client family keeps the
    -- legacy prefix. Matching on the colour code (or its absence) therefore
    -- rejected every equipped item on Retail. The item payload itself always
    -- begins with "item:" and contains no "|", so pull it out directly.
    local payload = string.match(nativeLink, "item:[^|]+")
    if payload and string.find(nativeLink, "item:", 1, true) then
        -- Scope the match to a real item link: require the "|H...|h" anchor
        -- (or the classic colour prefix) so a stray "item:" in display text
        -- cannot be mistaken for an item.
        if string.find(nativeLink, "|H", 1, true)
            or string.find(nativeLink, "|h", 1, true)
            or string.sub(nativeLink, 1, 2) == "|c" then
            return payload
        end
    end
    return nil
end

---@class TacoTipExtrasParsedItem
---@field itemID integer
---@field permanentEnchantID integer
---@field permanentEnchantEncoding string?
---@field gemIDs integer[]
---@field gemEncodings (string|nil)[]
---@field fieldCount integer

---@class TacoTipExtrasEvalResult
---@field metrics table<string, table>
---@field items table<integer, table>
---@field policy { restrictEnhancementMetricsToLevel70?: boolean }?

---@param nativeLink string?
---@param expectedItemID integer?
---@return TacoTipExtrasParsedItem? parsed, string? err
function Scoring.ParseEquippedLink(nativeLink, expectedItemID)
    if not isPositiveInteger(expectedItemID) then
        return nil, "invalid-expected-item-id"
    end

    local payload = extractPayload(nativeLink)
    if not payload then
        return nil, "missing-item-payload"
    end

    local fields = splitColonFields(payload)
    if #fields < 6 or fields[1] ~= "item" or not string.match(fields[2] or "", "^%d+$") then
        return nil, "malformed-item-payload"
    end

    local itemID = tonumber(fields[2])
    if not isPositiveInteger(itemID) then
        return nil, "invalid-item-id"
    end
    if itemID ~= expectedItemID then
        return nil, "item-id-mismatch"
    end

    local permanentEnchantID, permanentEncoding = parseEnhancementField(fields[3])
    if permanentEnchantID == nil then
        return nil, "invalid-permanent-enchant-field"
    end

    local gemIDs = {}
    local gemEncodings = {}
    for index = 1, 3 do
        local gemID, encoding = parseEnhancementField(fields[index + 3])
        if gemID == nil then
            return nil, "invalid-gem-field-" .. index
        end
        gemIDs[index] = gemID
        gemEncodings[index] = encoding
    end

    return {
        itemID = itemID,
        permanentEnchantID = permanentEnchantID,
        permanentEnchantEncoding = permanentEncoding,
        gemIDs = gemIDs,
        gemEncodings = gemEncodings,
        fieldCount = #fields,
    }
end

---@param values TacoTipExtrasValue?
---@return boolean
local function validateThreeIDs(values)
    if type(values) ~= "table" then
        return false
    end
    for index = 1, 3 do
        if not isNonnegativeInteger(values[index]) then
            return false
        end
    end
    for key in pairs(values --[[@as table<integer, any>]]) do
        if not isInteger(key) or key < 1 or key > 3 then
            return false
        end
    end
    return true
end

---@param value TacoTipExtrasValue?
---@return boolean
local function validateSockets(value)
    if type(value) ~= "table" then
        return false
    end
    ---@cast value table
    if not isNonnegativeInteger(value.capacity)
        or type(value.gemIDs) ~= "table" then
        return false
    end

    for index = 1, (value.capacity --[[@as integer]]) do
        if not isNonnegativeInteger(value.gemIDs[index]) then
            return false
        end
    end
    for key in pairs(value.gemIDs --[[@as table<integer, any>]]) do
        if not isInteger(key) or key < 1 or key > (value.capacity --[[@as integer]]) then
            return false
        end
    end
    return true
end

---@param item table
---@return TacoTipExtrasParsedItem?, table?
local function readLink(item)
    local itemID, itemIDBlocker = readCell(item.itemID, "item-id", isPositiveInteger)
    local nativeLink, linkBlocker = readCell(item.nativeLink, "native-link",
        ---@param value TacoTipExtrasValue?
        ---@return boolean
        function(value)
            return type(value) == "string"
        end)
    local blocker = mergeBlocker(itemIDBlocker, linkBlocker)
    if blocker then
        return nil, blocker
    end

    local parsed, reason = Scoring.ParseEquippedLink(nativeLink --[[@as string?]], itemID --[[@as integer?]])
    if not parsed then
        return nil, makeBlocker("contradictory", reason)
    end
    return parsed, nil
end

---@param item table
---@param parsed TacoTipExtrasParsedItem?
---@param linkBlocker table?
---@return integer?, table?
local function readPermanentEnchant(item, parsed, linkBlocker)
    local permanentEnchantID, permanentBlocker = readCell(
        item.permanentEnchantID,
        "permanent-enchant",
        isNonnegativeInteger
    )
    local blocker = mergeBlocker(linkBlocker, permanentBlocker)
    if blocker or not parsed then
        return nil, blocker or makeBlocker("unknown", "link-missing")
    end
    if permanentEnchantID ~= parsed.permanentEnchantID then
        return nil, makeBlocker("contradictory", "permanent-enchant-mismatch")
    end
    return permanentEnchantID --[[@as integer?]], nil
end

---@param item table
---@param parsed TacoTipExtrasParsedItem?
---@param linkBlocker table?
---@return integer[]?, table?
local function readScoreGems(item, parsed, linkBlocker)
    local gemIDs, gemBlocker = readCell(item.scoreGemIDs, "score-gems", validateThreeIDs)
    local blocker = mergeBlocker(linkBlocker, gemBlocker)
    if blocker or not gemIDs or not parsed then
        return nil, blocker or makeBlocker("unknown", "score-gems-missing")
    end
    local gemList = gemIDs --[[@as integer[] ]]
    for index = 1, 3 do
        if gemList[index] ~= parsed.gemIDs[index] then
            return nil, makeBlocker("contradictory", "score-gem-mismatch-" .. index)
        end
    end
    return gemList, nil
end

-- The one place this add-on obtains a GearScore.
--
-- Three rules govern this function:
--
--   1. It asks TacoTip, never itself. TT_GS:GetItemScore is the same call the
--      tooltip makes, and GetItemHunterScore is the hunter-adjusted variant, so
--      the number rendered here and the number rendered on the tooltip are the
--      same number by construction rather than by agreement between two copies
--      of a formula.
--
--   2. A nil TT_GS is a BLOCKER, not a zero. Scoring "works" without TacoTip
--      only in the sense that every score is a lie; reporting 0 would render
--      confidently and be wrong.
--
--   3. The pre-fetched info table is preferred. GetItemScoreFromInfo performs
--      no GetItemInfo call of its own; GetItemScore does one per item per
--      evaluation, which on a 17-slot re-scan is 17 redundant cache lookups.
--      The Scanner already holds the info it read, so it is carried through.
---@param nativeLink string?
---@param info table?
---@param isHunter boolean
---@return integer?, string?
local function baseScoreFromTacoTip(nativeLink, info, isHunter)
    local gearScore = _G.TT_GS
    if type(gearScore) ~= "table" then
        return nil, "taco-tip-unavailable"
    end

    local score
    if isHunter then
        if type(gearScore.GetItemHunterScore) == "function" then
            local ok, value = pcall(
                gearScore.GetItemHunterScore,
                gearScore,
                nativeLink,
                info
            )
            if not ok then
                return nil, "taco-tip-score-failed"
            end
            score = value --[[@as integer?]]
        elseif type(gearScore.GetItemScore) == "function" then
            local ok, value = pcall(
                gearScore.GetItemScore,
                gearScore,
                nativeLink
            )
            if not ok then
                return nil, "taco-tip-score-failed"
            end
            score = value --[[@as integer?]]
        else
            return nil, "taco-tip-score-unavailable"
        end
    elseif type(info) == "table" and type(gearScore.GetItemScoreFromInfo) == "function" then
        local ok, value = pcall(gearScore.GetItemScoreFromInfo, gearScore, info)
        if not ok then
            return nil, "taco-tip-score-failed"
        end
        score = value --[[@as integer?]]
    elseif type(gearScore.GetItemScore) == "function" then
        local ok, value = pcall(gearScore.GetItemScore, gearScore, nativeLink)
        if not ok then
            return nil, "taco-tip-score-failed"
        end
        score = value --[[@as integer?]]
    else
        return nil, "taco-tip-score-unavailable"
    end

    -- GetItemScore answers 0 for an item it cannot score (unrecognised slot,
    -- still-loading data). That is indistinguishable from a genuine zero, so
    -- anything non-integer or negative is treated as a failure to read rather
    -- than silently summed as 0.
    if not isNonnegativeInteger(score) then
        return nil, "taco-tip-score-invalid"
    end
    return score --[[@as integer]], nil
end

---@param item table
---@param classToken string?
---@param classBlocker table?
---@param equipLoc string?
---@param equipLocBlocker table?
---@return table
local function calculateBaseItem(item, classToken, classBlocker, equipLoc, equipLocBlocker)
    local blocker = mergeBlocker(classBlocker, equipLocBlocker)
    local slotPolicy
    if equipLoc == nil then
        slotPolicy = nil
    else
        slotPolicy = SLOT_POLICIES[(type(equipLoc) == "string" and string.upper(equipLoc)) or equipLoc]
    end
    local nativeLink, linkBlocker = readCell(
        item.nativeLink,
        "native-link",
        ---@param value TacoTipExtrasValue?
        ---@return boolean
        function(value) return type(value) == "string" end
    )
    blocker = mergeBlocker(blocker, linkBlocker)
    if blocker then
        return { blocker = blocker }
    end

    if not slotPolicy then
        -- A slot TacoTip does not score (body, tabard, ammo, bag). Not an
        -- error: there is simply nothing to enhance.
        return { value = 0, earlyReturn = true, equipLoc = equipLoc, slotPolicy = slotPolicy }
    end

    local score, scoreReason = baseScoreFromTacoTip(
        nativeLink --[[@as string]],
        item.itemInfoValue,
        classToken == "HUNTER"
    )
    if score == nil then
        return {
            blocker = makeBlocker("unavailable", scoreReason or "taco-tip-score-unavailable"),
        }
    end

    return { value = score, earlyReturn = false, equipLoc = equipLoc, slotPolicy = slotPolicy }
end

---@param baseItem table
---@param permanentEnchantID integer?
---@param permanentBlocker table?
---@param gemIDs integer[]?
---@param gemBlocker table?
---@return integer?, table?
local function calculateCurrentItem(baseItem, permanentEnchantID, permanentBlocker, gemIDs, gemBlocker)
    if baseItem.blocker then
        return nil, baseItem.blocker --[[@as table?]]
    end
    if baseItem.earlyReturn then
        return 0, nil
    end

    local blocker = mergeBlocker(permanentBlocker, gemBlocker)
    if blocker or not permanentEnchantID or not gemIDs then
        return nil, blocker or makeBlocker("unknown", "link-missing")
    end

    local value = baseItem.value --[[@as number]]
    if baseItem.slotPolicy.currentEnchant and permanentEnchantID > 0 then
        value = math.floor(value * ENCHANT_MULTIPLIER)
    end
    for index = 1, 3 do
        if gemIDs[index] > 0 then
            value = value + GEM_BONUS
        end
    end
    return value, nil
end

---@param item table
---@param equipLoc string?
---@param equipLocBlocker table?
---@return boolean?, table?
local function readPotentialEnchantEligibility(item, equipLoc, equipLocBlocker)
    if equipLocBlocker then
        return nil, equipLocBlocker
    end

    if equipLoc == nil then
        return false, nil
    end

    local slotPolicy = SLOT_POLICIES[(type(equipLoc) == "string" and string.upper(equipLoc)) or equipLoc]
    if not slotPolicy or slotPolicy.potentialEnchant == false then
        return false, nil
    end
    if slotPolicy.potentialEnchant == true then
        return true, nil
    end

    local eligible, eligBlocker = readCell(
        item.scopeCapablePhysicalRanged,
        "scope-capable-physical-ranged",
        ---@param value TacoTipExtrasValue?
        ---@return boolean
        function(value) return type(value) == "boolean" end
    )
    return eligible --[[@as boolean?]], eligBlocker
end

---@param item table
---@param parsed TacoTipExtrasParsedItem?
---@return table?, table?
local function readSocketEvidence(item, parsed)
    if not clientHasSockets() then
        return {
            capacity = 0,
            filled = 0,
            emptyScoreBearing = 0,
        }, nil
    end

    local socketsRaw, socketBlocker = readCell(item.sockets, "sockets", validateSockets)
    local sockets = socketsRaw --[[@as { capacity: integer, gemIDs: integer[] }?]]
    if socketBlocker or not sockets then
        return nil, socketBlocker or makeBlocker("unknown", "sockets-missing")
    end

    if parsed then
        -- The capacity is the DOCUMENTED API's answer (Scanner.readSocketCapacity
        -- reads C_Item.GetItemNumSockets). The item's own gem list -- parsed
        -- from the EQUIPPED item's link -- is the cross-check, and it is
        -- checked in BOTH directions.
        --
        -- TOO SMALL: the capacity cannot hold a gem the link reports. The gems
        -- sit in socket order, so the LAST occupied position is the bound --
        -- a gem in position 3 with a capacity of 2 is a contradiction, and so
        -- is a capacity of 0 on an item that has any gem at all.
        local lastOccupied = 0
        for index = 1, SOCKET_POSITIONS do
            if parsed.gemIDs[index] ~= 0 then
                lastOccupied = index
            end
        end
        if sockets.capacity < lastOccupied then
            return nil, makeBlocker("contradictory", "socket-gem-mismatch-" .. lastOccupied)
        end

        -- TOO LARGE: the capacity exceeds the number of gem positions the
        -- item's link carries, so the two cannot be reconciled. The old
        -- cross-check only ever rejected a capacity that was too small, so a
        -- count above what the item's gems can account for was used as read
        -- and could publish a number above what the item justifies.
        if sockets.capacity > SOCKET_POSITIONS then
            return nil, makeBlocker("contradictory", "socket-capacity-exceeds-gem-list")
        end

        -- And every socket the capacity claims must carry the gem the link
        -- reports -- position by position, not just in aggregate. Only the
        -- positions the link HAS are compared: a position past the link's
        -- three gem fields is not a disagreement about a gem, it is the
        -- capacity exceeding the gem list, which is the branch above.
        for index = 1, math.min(sockets.capacity, SOCKET_POSITIONS) do
            if sockets.gemIDs[index] ~= parsed.gemIDs[index] then
                return nil, makeBlocker("contradictory", "socket-gem-mismatch-" .. index)
            end
        end
    end

    local filled = 0
    local emptyScoreBearing = 0
    for index = 1, sockets.capacity do
        if sockets.gemIDs[index] > 0 then
            filled = filled + 1
        elseif index <= SOCKET_POSITIONS then
            emptyScoreBearing = emptyScoreBearing + 1
        end
    end

    return {
        capacity = sockets.capacity,
        filled = filled,
        emptyScoreBearing = emptyScoreBearing,
    }, nil
end

---@param item table
---@param classToken string?
---@param classBlocker table?
---@return table
local function evaluateOccupiedItem(item, classToken, classBlocker)
    local equipLocRaw, equipLocBlocker = readCell(item.equipLoc, "equip-location",
        ---@param value TacoTipExtrasValue?
        ---@return boolean
        function(value)
            return type(value) == "string" and value ~= ""
        end)
    local equipLoc = equipLocRaw --[[@as string?]]
    local baseItem = calculateBaseItem(item, classToken, classBlocker, equipLoc, equipLocBlocker)

    local parsed, linkBlocker = readLink(item)
    local permanentEnchantID, permanentBlocker = readPermanentEnchant(item, parsed, linkBlocker)
    local gemIDs, gemBlocker = readScoreGems(item, parsed, linkBlocker)
    local currentValue, currentBlocker = calculateCurrentItem(
        baseItem,
        permanentEnchantID,
        permanentBlocker,
        gemIDs,
        gemBlocker
    )

    local eligible, eligibilityBlocker = readPotentialEnchantEligibility(item, equipLoc, equipLocBlocker)
    local enchantOpportunityBlocker = eligibilityBlocker
    local missingEnchant = false
    local enchantOpportunity = 0
    local filledEnchantOpportunity = 0

    if not eligibilityBlocker and eligible then
        enchantOpportunityBlocker = mergeBlocker(enchantOpportunityBlocker, permanentBlocker)
        if not enchantOpportunityBlocker and permanentEnchantID then
            enchantOpportunity = 1
            if permanentEnchantID > 0 then
                filledEnchantOpportunity = 1
            else
                missingEnchant = true
            end
        end
    end

    local missingEnchantDeltaBlocker = enchantOpportunityBlocker
    local missingEnchantDelta = 0
    if not missingEnchantDeltaBlocker and missingEnchant then
        missingEnchantDeltaBlocker = mergeBlocker(missingEnchantDeltaBlocker, baseItem.blocker)
        if not missingEnchantDeltaBlocker and not baseItem.earlyReturn then
            missingEnchantDelta = math.floor(baseItem.value * ENCHANT_MULTIPLIER) - baseItem.value
        end
    end

    local socketEvidence, socketBlocker = readSocketEvidence(item, parsed)
    local completionBlocker = mergeBlocker(enchantOpportunityBlocker, socketBlocker)
    local completionValue
    if not completionBlocker and socketEvidence then
        completionValue = {
            filled = filledEnchantOpportunity + socketEvidence.filled,
            opportunities = enchantOpportunity + socketEvidence.capacity,
        }
    end

    local potentialDeltaBlocker = mergeBlocker(missingEnchantDeltaBlocker, socketBlocker)
    local potentialDelta
    if not potentialDeltaBlocker and socketEvidence then
        potentialDelta = missingEnchantDelta
        if not baseItem.earlyReturn then
            potentialDelta = potentialDelta + socketEvidence.emptyScoreBearing * GEM_BONUS
        end
    end

    return {
        equipLoc = equipLoc,
        equipLocBlocker = equipLocBlocker,
        base = metricFrom(baseItem.value, baseItem.blocker),
        current = metricFrom(currentValue, currentBlocker),
        missingEnchant = metricFrom(missingEnchant, enchantOpportunityBlocker),
        missingEnchantDelta = metricFrom(missingEnchantDelta, missingEnchantDeltaBlocker),
        emptyScoreBearingSockets = metricFrom(
            socketEvidence and socketEvidence.emptyScoreBearing or nil,
            socketBlocker
        ),
        completion = metricFrom(completionValue, completionBlocker),
        potentialDelta = metricFrom(potentialDelta, potentialDeltaBlocker),
    }
end

local function completionValue(filled, opportunities)
    if opportunities == 0 then
        return {
            filled = 0,
            opportunities = 0,
            ratio = nil,
            displayPercent = nil,
            category = "neutral",
        }
    end

    local category
    if filled == opportunities then
        category = "green"
    elseif filled * 10 >= opportunities * 9 then
        category = "yellow"
    elseif filled * 10 >= opportunities * 7 then
        category = "orange"
    else
        category = "red"
    end

    return {
        filled = filled,
        opportunities = opportunities,
        ratio = filled / opportunities,
        displayPercent = math.floor(100 * filled / opportunities + 0.5),
        category = category,
    }
end

---@param slot table?
---@return table?
local function occupancyBlocker(slot)
    if type(slot) ~= "table" then
        return makeBlocker("unknown", "slot-missing")
    end
    if slot.state == "occupied" or slot.state == "confirmed-empty" then
        return nil
    end
    if slot.state == "unknown" then
        local status = slot.status or "unknown"
        if STATUS_PRIORITY[status] then
            return makeBlocker(status, slot.reason or "occupancy")
        end
        return makeBlocker("contradictory", "occupancy-status")
    end
    return makeBlocker("contradictory", "occupancy-state")
end

---@param revision table?
---@param policy table?
---@return boolean?, table?
local function enhancementPolicy(revision, policy)
    -- A MISSING policy is an explicit failure, never a silent "restricted".
    --
    -- This function used to default a nil policy to "restricted to level 70",
    -- and that default is exactly what hid the bug it now guards: no
    -- production call site passed a policy, so the level-70 gate applied to
    -- every player on every client while the Options checkbox only flipped the
    -- RENDER gate -- unchecking it made Potential GS / Delta / Completion read
    -- "Unavailable" rather than show a value.
    --
    -- A nil policy now blocks the three enhancement metrics with a named
    -- reason. That is distinguishable from the level gate's own
    -- "suppressed" / "level-policy" verdict (a policy that says "restrict"
    -- and a character that is not level 70), and it surfaces in the debug
    -- state instead of reading as a deliberate restriction.
    if policy == nil then
        return nil, makeBlocker("unknown", "enhancement-policy-missing")
    end
    if type(policy) ~= "table" then
        return nil, makeBlocker("contradictory", "enhancement-policy")
    end
    if policy.restrictEnhancementMetricsToLevel70 ~= nil
        and type(policy.restrictEnhancementMetricsToLevel70) ~= "boolean" then
        return nil, makeBlocker("contradictory", "enhancement-policy")
    end

    ---@type boolean
    local restrictLevel = true
    if policy.restrictEnhancementMetricsToLevel70 ~= nil then
        restrictLevel = policy.restrictEnhancementMetricsToLevel70 --[[@as boolean]]
    end

    if not restrictLevel then
        return false, nil
    end

    if type(revision) ~= "table" or not revision then
        return nil, makeBlocker("unknown", "revision-missing")
    end
    local levelRaw, levelBlocker = readCell(revision.level, "player-level", isNonnegativeInteger)
    if levelBlocker then
        return nil, levelBlocker
    end
    local level = levelRaw --[[@as integer]]

    if isForeverClient() then
        return level < 60, nil
    end

    return level ~= 70, nil
end

---@param metric table
---@param blocker table?
---@return table
local function blockMetricWith(metric, blocker)
    if not blocker then
        return metric
    end
    if blocker.status ~= "suppressed" and metric.status ~= "complete" then
        blocker = mergeBlocker(blocker, metric) or blocker
    end
    return blockedMetric(blocker --[[@as table]])
end

---@param result table
---@param socketBlocker table?
---@param policyBlocker table?
local function gateItemEnhancementMetrics(result, socketBlocker, policyBlocker)
    for _, slotID in ipairs(REQUIRED_SLOTS) do
        local itemResult = result.items[slotID] --[[@as table?]]
        if itemResult and itemResult.state == "occupied" then
            for _, field in ipairs(SOCKET_DERIVED_ITEM_FIELDS) do
                itemResult[field] = blockMetricWith(itemResult[field] --[[@as table]], socketBlocker)
            end
            for _, field in ipairs(LEVEL_GATED_ITEM_FIELDS) do
                itemResult[field] = blockMetricWith(itemResult[field] --[[@as table]], policyBlocker)
            end
        end
    end
end

---@param revision table?
---@param policy { restrictEnhancementMetricsToLevel70?: boolean }?
---@return TacoTipExtrasEvalResult
function Scoring.Evaluate(revision, policy)
    local result = { metrics = {}, items = {} }
    -- The policy the result was computed under, stamped onto the result.
    --
    -- The result is cached (Scanner's current state, the remote cache) and the
    -- level-70 gate is baked into it, so a cached result alone cannot say
    -- whether it still answers the user's setting. The stamp is what lets a
    -- reader tell "computed while the restriction was ON" from "computed while
    -- it was OFF" -- and it is diagnostic only: it never rides the wire (the
    -- wire carries named fields, not the result table) and it never changes a
    -- metric.
    --
    -- A nil value means "no boolean policy was applied" -- an invalid or
    -- missing policy -- which is distinct from both true and false.
    local appliedPolicy
    if type(policy) == "table" and policy
        and type(policy.restrictEnhancementMetricsToLevel70) == "boolean" then
        appliedPolicy = policy.restrictEnhancementMetricsToLevel70
    end
    result.policy = { restrictEnhancementMetricsToLevel70 = appliedPolicy }
    if not revision or type(revision) ~= "table" or type(revision.slots) ~= "table" then
        local blocker = makeBlocker("unknown", "revision")
        result.metrics.baseGS = blockedMetric(blocker)
        result.metrics.gearScore = blockedMetric(blocker)
        result.metrics.potentialGS = blockedMetric(blocker)
        result.metrics.delta = blockedMetric(blocker)
        result.metrics.completion = blockedMetric(blocker)
        result.metrics.averageItemLevel = blockedMetric(blocker)
        return result
    end

    local classTokenRaw, classBlocker = readCell(revision.classToken, "class-token",
        ---@param value TacoTipExtrasValue?
        ---@return boolean
        function(value)
            return type(value) == "string" and value ~= ""
        end)
    local classToken = classTokenRaw --[[@as string?]]
    local socketCapabilityRaw, socketCapabilityBlocker = readCell(
        revision.socketCapability,
        "socket-capability",
        ---@param value TacoTipExtrasValue?
        ---@return boolean
        function(value) return type(value) == "boolean" end
    )
    local socketCapability = socketCapabilityRaw --[[@as boolean?]]
    if clientHasSockets() then
        if not socketCapabilityBlocker and not socketCapability then
            socketCapabilityBlocker = makeBlocker("unavailable", "socket-capability")
        end
    else
        socketCapabilityBlocker = nil
    end

    local suppressed, enhancementPolicyBlocker = enhancementPolicy(revision, policy)
    local baseBlocker = classBlocker
    local currentBlocker = classBlocker
    local potentialEvidenceBlocker = socketCapabilityBlocker
    local completionBlocker = socketCapabilityBlocker
    local averageBlocker
    local baseTotal = 0
    local currentTotal = 0
    local potentialDeltaTotal = 0
    local filledOpportunities = 0
    local totalOpportunities = 0
    local averageTotal = 0

    local mainHand = revision.slots[MAIN_HAND_SLOT] --[[@as table?]]
    local offHand = revision.slots[OFF_HAND_SLOT] --[[@as table?]]
    local bothHandsOccupied = type(mainHand) == "table" and mainHand.state == "occupied"
        and type(offHand) == "table" and offHand.state == "occupied"
    local mhTitanGripScale = 1
    local ohTitanGripScale = 1
    if bothHandsOccupied then
        ---@cast mainHand table
        ---@cast offHand table
        local mhLoc, mhLocBlocker = readCell(
            mainHand.equipLoc,
            "main-hand-equip-location",
            ---@param value TacoTipExtrasValue?
            ---@return boolean
            function(value) return type(value) == "string" and value ~= "" end
        )
        if not mhLocBlocker and mhLoc == "INVTYPE_2HWEAPON" then
            mhTitanGripScale = 0.5
        end
        local ohLoc, ohLocBlocker = readCell(
            offHand.equipLoc,
            "off-hand-equip-location",
            ---@param value TacoTipExtrasValue?
            ---@return boolean
            function(value) return type(value) == "string" and value ~= "" end
        )
        if not ohLocBlocker and ohLoc == "INVTYPE_2HWEAPON" then
            ohTitanGripScale = 0.5
        end
    end

    for _, slotID in ipairs(REQUIRED_SLOTS) do
        local slot = revision.slots[slotID] --[[@as table?]]
        local slotBlocker = occupancyBlocker(slot)
        if slotBlocker then
            baseBlocker = mergeBlocker(baseBlocker, slotBlocker)
            currentBlocker = mergeBlocker(currentBlocker, slotBlocker)
            potentialEvidenceBlocker = mergeBlocker(potentialEvidenceBlocker, slotBlocker)
            completionBlocker = mergeBlocker(completionBlocker, slotBlocker)
            averageBlocker = mergeBlocker(averageBlocker, slotBlocker)
            result.items[slotID] = { state = slot and slot.state or "unknown" }
        elseif slot and slot.state == "confirmed-empty" then
            result.items[slotID] = { state = "confirmed-empty" }
        else
            ---@cast slot table
            local itemResult = evaluateOccupiedItem(slot, classToken, classBlocker)
            itemResult.state = "occupied"
            result.items[slotID] = itemResult

            local slotScale = 1
            if slotID == MAIN_HAND_SLOT then
                slotScale = mhTitanGripScale
            elseif slotID == OFF_HAND_SLOT then
                slotScale = ohTitanGripScale
            end

            if itemResult.base.status == "complete" then
                baseTotal = baseTotal + (itemResult.base.value or 0) * slotScale
            else
                baseBlocker = mergeBlocker(baseBlocker, itemResult.base)
            end

            if itemResult.current.status == "complete" then
                currentTotal = currentTotal + (itemResult.current.value or 0) * slotScale
            else
                currentBlocker = mergeBlocker(currentBlocker, itemResult.current)
            end

            if itemResult.potentialDelta.status == "complete" then
                potentialDeltaTotal = potentialDeltaTotal + (itemResult.potentialDelta.value or 0) * slotScale
            else
                potentialEvidenceBlocker = mergeBlocker(potentialEvidenceBlocker, itemResult.potentialDelta)
            end

            if itemResult.completion.status == "complete" then
                local itemCompletionValue = itemResult.completion.value --[[@as { filled?: integer, opportunities?: integer }?]]
                if type(itemCompletionValue) == "table" then
                    filledOpportunities = filledOpportunities + (itemCompletionValue.filled or 0)
                    totalOpportunities = totalOpportunities + (itemCompletionValue.opportunities or 0)
                end
            else
                completionBlocker = mergeBlocker(completionBlocker, itemResult.completion)
            end

            local effectiveItemLevelRaw, averageItemBlocker = readCell(
                slot and slot.effectiveItemLevel,
                "effective-item-level",
                ---@param value TacoTipExtrasValue?
                ---@return boolean
                function(value) return isFiniteNumber(value) and (value --[[@as number]]) >= 0 end
            )
            if averageItemBlocker then
                averageBlocker = mergeBlocker(averageBlocker, averageItemBlocker)
            else
                averageTotal = averageTotal + (effectiveItemLevelRaw --[[@as number]])
            end

            if slotID == MAIN_HAND_SLOT and itemResult.equipLocBlocker then
                averageBlocker = mergeBlocker(averageBlocker, itemResult.equipLocBlocker)
            end
        end
    end

    if type(mainHand) == "table" and mainHand.state == "occupied" then
        local mainEquipLoc, mainEquipBlocker = readCell(
            mainHand.equipLoc,
            "main-hand-equip-location",
            ---@param value TacoTipExtrasValue?
            ---@return boolean
            function(value) return type(value) == "string" and value ~= "" end
        )
        averageBlocker = mergeBlocker(averageBlocker, mainEquipBlocker)
        if not mainEquipBlocker and mainEquipLoc == "INVTYPE_2HWEAPON" then
            if type(offHand) == "table" and offHand.state == "confirmed-empty" then
                local mainEffectiveLevelRaw, mainLevelBlocker = readCell(
                    mainHand.effectiveItemLevel,
                    "main-hand-effective-item-level",
                    ---@param value TacoTipExtrasValue?
                    ---@return boolean
                    function(value) return isFiniteNumber(value) and value >= 0 end
                )
                averageBlocker = mergeBlocker(averageBlocker, mainLevelBlocker)
                if not mainLevelBlocker then
                    averageTotal = averageTotal + (mainEffectiveLevelRaw --[[@as number]])
                end
            end
        end
    end

    baseTotal = math.floor(baseTotal)

    result.metrics.baseGS = metricFrom(baseTotal, baseBlocker)
    result.metrics.gearScore = metricFrom(math.floor(currentTotal), currentBlocker)

    local potentialBlocker = mergeBlocker(currentBlocker, potentialEvidenceBlocker)
    potentialBlocker = mergeBlocker(potentialBlocker, enhancementPolicyBlocker)
    completionBlocker = mergeBlocker(completionBlocker, enhancementPolicyBlocker)

    if suppressed then
        local levelBlocker = makeBlocker("suppressed", "level-policy")
        result.metrics.potentialGS = blockedMetric(levelBlocker)
        result.metrics.delta = blockedMetric(levelBlocker)
        result.metrics.completion = blockedMetric(levelBlocker)
    else
        local potentialValue
        local deltaValue
        if not potentialBlocker then
            local roundedCurrent = math.floor(currentTotal)
            potentialValue = math.floor(currentTotal + potentialDeltaTotal)
            deltaValue = potentialValue - roundedCurrent
        end
        result.metrics.potentialGS = metricFrom(potentialValue, potentialBlocker)
        result.metrics.delta = metricFrom(deltaValue, potentialBlocker)
        result.metrics.completion = metricFrom(
            completionBlocker and nil or completionValue(filledOpportunities, totalOpportunities),
            completionBlocker
        )
    end

    local averageValue
    if not averageBlocker then
        local slotCount = isRetailClient() and 16 or #REQUIRED_SLOTS
        local raw = averageTotal / slotCount
        averageValue = { raw = raw, display = math.floor(raw + 0.5) }
    end
    result.metrics.averageItemLevel = metricFrom(averageValue, averageBlocker)

    local itemPolicyBlocker = enhancementPolicyBlocker
    if suppressed then
        itemPolicyBlocker = makeBlocker("suppressed", "level-policy")
    end
    gateItemEnhancementMetrics(result, socketCapabilityBlocker, itemPolicyBlocker)

    return result
end

-- ---------------------------------------------------------------------------
-- Quality colour
-- ---------------------------------------------------------------------------
--
-- RankBrowser has called Scoring.QualityColor(score) since it was written and
-- the function was NEVER DEFINED here. `type(scoring.QualityColor)` was
-- therefore never "function", every call fell through the guard, and every
-- GearScore and iLvl value in the leaderboard rendered WHITE. A missing
-- function that a caller guards for fails silently by construction -- the guard
-- the caller added to be safe is what hid it.
--
-- The argument is a FRACTION in 0..1, not a raw score, because a raw score has
-- no absolute meaning across item levels and expansions: 450 is excellent on
-- Classic Era and mediocre on Retail. A fraction is comparable everywhere, and
-- callers make one from either a score divided by the best score in the current
-- view, or from a rank divided by the size of the pool.
--
-- The bands follow the full 7-tier GearScore quality palette (matching
-- gearscore.lua's GS_Quality RGBs): Artifact, Legendary, Epic, Superior,
-- Uncommon, Common, Trash.
local QUALITY_BANDS = {
    { threshold = 0.99, r = 0.92, g = 0.10, b = 0.10 }, -- top 1%   Artifact
    { threshold = 0.95, r = 1.00, g = 0.63, b = 0.00 }, -- top 5%   Legendary
    { threshold = 0.85, r = 0.63, g = 0.20, b = 0.83 }, -- top 15%  Epic
    { threshold = 0.65, r = 0.12, g = 0.40, b = 0.83 }, -- top 35%  Superior
    { threshold = 0.40, r = 0.12, g = 0.81, b = 0.04 }, -- top 60%  Uncommon
    { threshold = 0.15, r = 1.00, g = 1.00, b = 1.00 }, -- top 85%  Common
    { threshold = 0.00, r = 0.50, g = 0.50, b = 0.50 }, -- bottom   Trash
}

-- Returns r, g, b. Grey when the fraction is unknown or below every band, so a
-- caller with no data gets the muted colour rather than a wrong bright one.
---@param fraction number?
---@return number r, number g, number b
function Scoring.QualityColor(fraction)
    local value = tonumber(fraction)
    if value == nil then
        return 0.62, 0.62, 0.62
    end
    if value > 1 then
        value = 1
    elseif value < 0 then
        value = 0
    end
    for index = 1, #QUALITY_BANDS do
        local band = QUALITY_BANDS[index]
        if value >= band.threshold then
            return band.r, band.g, band.b
        end
    end
    return 0.62, 0.62, 0.62
end

-- Fraction helpers, so every caller computes "how good is this" the same way.
---@param value number?
---@param best number?
---@return number?
function Scoring.ScoreFraction(value, best)
    local score, top = tonumber(value), tonumber(best)
    if not score or not top or top <= 0 or score <= 0 then
        return nil
    end
    return score / top
end

-- Rank 1 of `total` is a 1.0 fraction; the last place is just above 0.
---@param rank number?
---@param total number?
---@return number?
function Scoring.RankFraction(rank, total)
    local place, count = tonumber(rank), tonumber(total)
    if not place or not count or count <= 0 or place <= 0 then
        return nil
    end
    if place > count then
        place = count
    end
    return (count - place + 1) / count
end

-- Medal ramp for the podium, in the same shape as QUALITY_BANDS above so both
-- scales are read the same way.
local RANK_MEDALS = {
    { r = 1.00, g = 0.84, b = 0.00 }, -- gold
    { r = 0.75, g = 0.75, b = 0.78 }, -- silver
    { r = 0.80, g = 0.51, b = 0.20 }, -- bronze
}

-- The colour of a RANK. Two surfaces show a player their standing -- the
-- leaderboard's `#` column and the tooltip rank line -- and they have to read the
-- same way, so the scale lives here instead of in either caller; the two drifted
-- apart once already, and the best possible rank came out purple in the tooltip
-- while the leaderboard badged it gold.
--
-- Rank 1 of N is the top of the scale, so a standing is a PERCENTILE: 3rd of 40 is
-- a better standing than 3rd of 4000, and a fixed three-medal palette cannot say
-- that on its own. So the podium keeps gold/silver/bronze, anyone else inside the
-- top 5% of the pool also reads gold, and the rest take the quality bands.
--
-- Returns r, g, b, or nil when the standing is unknown, so each caller keeps its
-- own muted fallback.
---@param rank number?
---@param total number?
---@return number? r, number? g, number? b
function Scoring.RankColor(rank, total)
    local place, count = tonumber(rank), tonumber(total)
    if not place then
        return nil
    end
    local fraction = Scoring.RankFraction(place, count)

    -- The podium keeps its medals; beyond the podium, the full 7-band
    -- GearScore quality scale applies across all percentiles.
    if place >= 1 and place <= 3 then
        local medal = RANK_MEDALS[place]
        return medal.r, medal.g, medal.b
    end

    if fraction == nil then
        return nil
    end
    local r, g, b = Scoring.QualityColor(fraction)
    return r, g, b
end

return Scoring
