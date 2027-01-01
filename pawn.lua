--[[

    TacoTip Pawn Score module
    Originally by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions for WoW Forever, Retail, Classic Era, TBC Anniversary & Titanforge by AcidBomb (MIT License)

--]]

local pawnApiPresent = type(PawnGetItemData) == "function" and type(PawnGetSingleValueFromItem) == "function" and
    type(PawnGetScaleColor) == "function"
local pawnClassicVer = rawget(_G, "PawnClassicLastUpdatedVersion") --[[@as number?]]
local pawnRetailVer = rawget(_G, "PawnLastUpdatedVersion") --[[@as number?]]
local isPawnLoaded = (type(pawnClassicVer) == "number" and pawnClassicVer >= 2.0538)
    or (type(pawnRetailVer) == "number" and pawnRetailVer >= 2.0)
    or pawnApiPresent

if (not isPawnLoaded) then
    return
end

assert(LibStub, "TacoTip requires LibStub")
assert(LibStub:GetLibrary("LibForeverInspector", true), "TacoTip requires LibForeverInspector")
assert(LibStub:GetLibrary("LibDetours-1.0", true), "TacoTip requires LibDetours-1.0")

local CI = LibStub("LibForeverInspector") ---@type LibForeverInspector

---@param guid TacoTipValue?
---@return boolean
local function fallbackGUIDIsPlayer(guid)
    return type(guid) == "string" and string.find(guid, "Player-", 1, true) == 1
end

local GUIDIsPlayer = (_G.C_PlayerInfo and _G.C_PlayerInfo.GUIDIsPlayer) or fallbackGUIDIsPlayer
local RequestLoadItemDataByID = _G.C_Item and _G.C_Item.RequestLoadItemDataByID

-- Pawn scale libraries.
--
-- Pawn ships exactly two scale providers and Pawn.toc gates them by game type, so
-- exactly one of them exists on any given client:
--     AskMrRobot.lua     [AllowLoadGameType mainline]   Retail, WoW Forever
--     ClassicHawsJon.lua [AllowLoadGameType classic]   Vanilla, TBC, Wrath
-- The prefix must therefore follow the client. Hardcoding either one is wrong on
-- the other half of the supported set.
--
-- The obvious implementation -- build a name, ask Pawn whether it exists, fall
-- back to the other -- cannot work here, and that is the whole bug:
-- PawnIsScaleVisible and PawnGetScaleColor report an unknown name through
-- VgerCore.Fail, and Fail does NOT raise a Lua error. It calls VgerCore.Message,
-- which writes straight to DEFAULT_CHAT_FRAME. pcall cannot suppress that, so a
-- "guarded" probe still printed "ScaleName must be the name of an existing scale,
-- and is case-sensitive." to chat on every single tooltip render.
--
-- PawnScaleProviders and PawnCommon are plain globals, so the same question is
-- answered by reading Pawn's own registries, which is completely silent.
-- PawnCommon.Scales is the exact table PawnGetScaleColor consults, so a name that
-- is present in it is guaranteed not to hit the Fail path.
local SCALE_LIBRARIES = {
    { provider = "MrRobot", prefix = "\"MrRobot\":" },
    { provider = "Classic", prefix = "\"Classic\":" },
}

-- Returns a scale name proven to exist in PawnCommon.Scales, or nil.
-- Returns nil (rather than a guessed name) while Pawn is still initialising, and
-- on a client whose provider has no scale for this class/spec -- in both cases
-- the caller simply skips the colour, which is cosmetic. It must never return a
-- name Pawn does not have.
---@param class string?
---@param spec (string|integer)?
---@return string?
local function pawnLoadedScaleName(class, spec)
    local scales = (PawnCommon and PawnCommon.Scales) --[[@as table<string, table>?]]
    if ((not scales) or (not class) or (not spec)) then
        return nil
    end
    local suffix = class .. tostring(spec)
    for _, library in ipairs(SCALE_LIBRARIES) do
        local name = library.prefix .. suffix
        if ((PawnScaleProviders and PawnScaleProviders[library.provider]) and scales[name]) then
            return name
        end
    end
    return nil
end

TT_PAWN = {}
local TT_PAWN = TT_PAWN

---@param v TacoTipValue?
---@secret-guard v is-secret
---@return boolean
local function isSecretValue(v)
    if (type(v) == "nil") then return false end
    if (type(issecretvalue) == "function") then
        local okSecret, isSec = pcall(issecretvalue, v)
        if (not okSecret or isSec == true) then return true end
    end
    local canaccess = rawget(_G, "canaccessvalue") --[[@as function?]]
    if (type(canaccess) == "function") then
        local okAccess, canAcc = pcall(canaccess, v)
        if (not okAccess or canAcc == false) then return true end
    end
    return false
end

-- UnitIsUnit is RequiresComparableUnitTokens / SecretWhenUnitComparisonRestricted:
-- in restricted combat its boolean is itself a secret, so `isUnit == true` on the
-- pcall result is a boolean test on a secret value and throws -- the pcall guards
-- the call, not the answer. The sanctioned pre-check is
-- C_Secrets.CanCompareUnitTokens, which answers without returning a secret. That
-- namespace is a client capability this add-on must not assume -- it never
-- defines or replaces it, so it is feature-detected -- and when it is absent the
-- pcall and the strong secret predicate above carry the guard. A comparison that
-- cannot be verified reads as false -- this only skips the UnitIsUnit shortcut,
-- and the GUID equality check inside GetScore stays authoritative.
---@param unit1 TacoTipValue?
---@param unit2 TacoTipValue?
---@return boolean
local function safeUnitIsUnit(unit1, unit2)
    if (type(unit1) == "nil" or type(unit2) == "nil" or type(UnitIsUnit) ~= "function") then
        return false
    end
    if (isSecretValue(unit1) or isSecretValue(unit2)) then
        return false
    end
    local secretsApi = rawget(_G, "C_Secrets") --[[@as table?]]
    local canCompareUnitTokens = (type(secretsApi) == "table" and secretsApi.CanCompareUnitTokens) --[[@as function?]]
    if (type(canCompareUnitTokens) == "function") then
        local compareOk, permitted = pcall(canCompareUnitTokens, unit1, unit2)
        if (not compareOk or isSecretValue(permitted) or permitted == false) then
            return false
        end
    end
    ---@cast unit1 string
    ---@cast unit2 string
    local ok, isUnit = pcall(UnitIsUnit, unit1, unit2)
    if (not ok or isSecretValue(isUnit)) then
        return false
    end
    return isUnit == true
end

---@param arg TacoTipValue?
---@return string?
local function getPlayerGUID(arg)
    -- type()-based, not `arg and ...`: a truthiness test is itself a boolean
    -- operation, so a secret value would be tested before the secret predicate
    -- that exists to reject it ever runs. Unit tokens and GUIDs are strings, so
    -- the type test is also the tighter contract.
    if (type(arg) == "string" and not isSecretValue(arg)) then
        local okGIP, isPG = pcall(GUIDIsPlayer, arg)
        if (okGIP and isPG == true) then
            return arg
        elseif (type(UnitIsPlayer) == "function") then
            local okUIP, isPl = pcall(UnitIsPlayer, arg)
            if (okUIP and isPl == true) then
                local okUG, ug = pcall(UnitGUID, arg)
                if (okUG and type(ug) ~= "nil" and not isSecretValue(ug)) then
                    return ug
                end
            end
        end
    end
    return nil
end

---@param itemLink string?
---@param class string?
---@param specIndex integer?
---@param scaleName string?
---@return number
function TT_PAWN:GetItemScore(itemLink, class, specIndex, scaleName)
    if (isSecretValue(itemLink) or isSecretValue(class) or isSecretValue(specIndex) or isSecretValue(scaleName)) then
        return 0
    end
    if (itemLink and class and specIndex) then
        if (type(PawnGetItemData) == "function") then
            local ok, item = pcall(PawnGetItemData, itemLink)
            if (ok and item and not isSecretValue(item) and type(PawnGetSingleValueFromItem) == "function") then
                if (not scaleName) then
                    scaleName = pawnLoadedScaleName(class, specIndex)
                    if (not scaleName) then
                        return 0
                    end
                end
                ---@type boolean, TacoTipValue?, number|string?
                local okScore, _, score = pcall(PawnGetSingleValueFromItem, item, scaleName)
                if (okScore and score and not isSecretValue(score)) then
                    local num = tonumber(score)
                    if (num) then return num end
                end
            end
        end
    end
    return 0
end

---@param tbl table?
---@param id (integer|string)?
local function itemcacheCB(tbl, id)
    if (not tbl or not tbl.items or tbl.completed) then
        return
    end
    -- Iterate backward: table.remove shifts later elements left, so a
    -- forward sweep would skip the element right after a removed match.
    for i = #tbl.items, 1, -1 do
        if (id == tbl.items[i]) then
            table.remove(tbl.items, i)
        end
    end
    -- Latch so a duplicate-slot registration for an already-drained list
    -- cannot fire TacoTip_GSCallback twice (two identical rings = two
    -- ContinueOnItemLoad closures for one pending id).
    if (#tbl.items == 0 and not tbl.completed and not tbl.queuing and tbl.queuedAny) then
        tbl.completed = true
        if (TacoTip_GSCallback) then
            TacoTip_GSCallback(tbl.guid)
        end
    end
end


---@param unitorguid string?
---@param useCallback boolean?
---@param specGroup integer?
---@return number score, string? specName, string? colorHex, boolean? isReady
function TT_PAWN:GetScore(unitorguid, useCallback, specGroup)
    local guid = getPlayerGUID(unitorguid)
    if (guid) then
        local isSelf = false
        -- Secrecy test before the comparison: unitorguid reaches here raw, and
        -- == on a secret token raises. safeUnitIsUnit (next branch) already
        -- carries the same guard for the token form.
        if (type(unitorguid) == "string" and not isSecretValue(unitorguid) and unitorguid == "player") then
            isSelf = true
        elseif (safeUnitIsUnit(unitorguid, "player")) then
            isSelf = true
        end
        if (not isSelf) then
            local okP, playerGUID = pcall(UnitGUID, "player")
            if (okP and type(playerGUID) ~= "nil" and not isSecretValue(playerGUID) and not isSecretValue(guid)) then
                isSelf = (guid == playerGUID)
            end
        end
        if (not isSelf) then
            local okCT, _, invTime = pcall(CI.GetLastCacheTime, CI, guid)
            if (not okCT or isSecretValue(invTime) or type(invTime) ~= "number" or invTime == 0) then
                return 0, "", "|cffffffff", false
            end
        end

        local activeGroup = specGroup or (CI and CI.GetActiveTalentGroup and CI:GetActiveTalentGroup(guid)) or 1
        if (isSecretValue(activeGroup) or type(activeGroup) ~= "number") then
            activeGroup = 1
        end
        local spec = CI:GetSpecialization(guid, activeGroup) or 1
        if (isSecretValue(spec) or type(spec) ~= "number") then
            spec = 1
        end
        local ppOk, _, PlayerEnglishClass = pcall(GetPlayerInfoByGUID, guid)
        local class = (ppOk and not isSecretValue(PlayerEnglishClass) and type(PlayerEnglishClass) == "string"
            and PlayerEnglishClass ~= "") and PlayerEnglishClass or nil
        if (not class and CI and type(CI.GetUnitData) == "function") then
            local okU, uData = pcall(CI.GetUnitData, CI, guid)
            if (okU and uData and type(uData) == "table" and not isSecretValue(uData.class)
                    and type(uData.class) == "string" and uData.class ~= "") then
                class = uData.class
            end
        end
        local pawnScore = 0
        local IsReady = true

        if (spec and class) then
            -- nil when Pawn has not finished loading, or has no scale for this
            -- class/spec. Both are silent, and both simply mean "no Pawn colour"
            -- rather than an error.
            --
            -- A nil scaleName means Pawn has no scale for this class/spec. GetScore then
            -- skips the score entirely: pawnScore stays 0, which is what both
            -- attempts already returned, and the tooltip gates on pawnScore > 0.
            -- Calling anyway cost two guaranteed-to-fail PawnGetSingleValueFromItem
            -- calls per item -- and re-introduced the guessed-name pattern this
            -- helper exists to eliminate, including the VgerCore.Fail chat path.
            local scaleName = pawnLoadedScaleName(class, spec)
            if (not scaleName) then
                return 0, "", "|cffffffff", true
            end
            local cb_table
            if (useCallback) then
                cb_table = { ["guid"] = guid, ["items"] = {}, ["queuing"] = true }
            end
            for i = 1, 18 do
                if (i ~= 4) then
                    local item = CI:GetInventoryItemMixin(guid, i)
                    if (item and not isSecretValue(item)) then
                        local okCached, isCached = false, false
                        if (type(item.IsItemDataCached) == "function") then
                            okCached, isCached = pcall(item.IsItemDataCached, item)
                        end
                        if (okCached and isCached == true) then
                            if (type(item.GetItemLink) == "function") then
                                local okLink, link = pcall(item.GetItemLink, item)
                                if (okLink and link and not isSecretValue(link)) then
                                    local tempScore = TT_PAWN:GetItemScore(link, class, spec, scaleName)
                                    if (tempScore and not isSecretValue(tempScore)) then
                                        pawnScore = pawnScore + tempScore
                                    end
                                end
                            end
                        else
                            IsReady = false
                            local okID, itemID = false, nil
                            if (type(item.GetItemID) == "function") then
                                okID, itemID = pcall(item.GetItemID, item)
                            end
                            if (okID and itemID and not isSecretValue(itemID)) then
                                if (useCallback and cb_table and cb_table.items) then
                                    -- Dedupe identical item ids before
                                    -- registering; see gearscore.lua for the
                                    -- duplicate-slot rationale.
                                    if (type(item.ContinueOnItemLoad) == "function") then
                                        local alreadyPending = false
                                        for _, pendingID in ipairs(cb_table.items --[[@as integer[] ]]) do
                                            if (pendingID == itemID) then
                                                alreadyPending = true
                                                break
                                            end
                                        end
                                        if (not alreadyPending) then
                                            cb_table.queuedAny = true
                                            table.insert(cb_table.items, itemID)
                                            pcall(item.ContinueOnItemLoad, item, function()
                                                itemcacheCB(cb_table, itemID)
                                            end)
                                        end
                                    end
                                elseif (type(rawget(_G, "TacoTip_RequestItemDataThrottled")) == "function") then
                                    pcall(rawget(_G, "TacoTip_RequestItemDataThrottled"), itemID)
                                elseif (RequestLoadItemDataByID) then
                                    pcall(RequestLoadItemDataByID, itemID)
                                end
                            end
                        end
                    end
                end
            end
            if (cb_table) then
                cb_table.queuing = false
                if (cb_table.queuedAny and #cb_table.items == 0 and not cb_table.completed) then
                    cb_table.completed = true
                    if (TacoTip_GSCallback) then
                        TacoTip_GSCallback(cb_table.guid)
                    end
                end
            end
            if (not IsReady) then
                pawnScore = 0
            end
            ---@type string?
            local pawnColor
            -- Only ever called with a name pawnLoadedScaleName proved is in
            -- PawnCommon.Scales, so this cannot reach the VgerCore.Fail branch.
            -- This replaces a deferred readiness probe that called
            -- PawnGetScaleColor("Classic":ROGUE1) blindly: on Retail, where Pawn
            -- has no "Classic" library at all, that probe printed the ScaleName
            -- error to chat by itself.
            if (scaleName and type(PawnGetScaleColor) == "function") then
                ---@type boolean, string?
                local pcOk, pcResult = pcall(PawnGetScaleColor, scaleName, true)
                pawnColor = ((pcOk and not isSecretValue(pcResult) and type(pcResult) == "string") and pcResult or nil) --[[@as string?]]
            else
                pawnColor = nil
            end
            local okSpecName, specName = pcall(CI.GetSpecializationName, CI, class, spec, true)
            if (not okSpecName or isSecretValue(specName) or type(specName) ~= "string") then
                specName = ""
            end
            return pawnScore, specName, pawnColor or "|cffffffff", IsReady
        end
    end
    return 0, "", "|cffffffff", false
end
