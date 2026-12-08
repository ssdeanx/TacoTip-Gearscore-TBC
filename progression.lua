--[[

    TacoTip — Progression & Gear Leveling module
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & maintenance by AcidBomb (MIT License)

    Split out of main.lua in v1.1.4 to keep main.lua cleanly below Lua 5.1's
    200-local chunk ceiling (mirroring diagnostics.lua). Load order is fixed by
    TacoTip.toc (loads after main.lua / diagnostics.lua), so TT and all shared
    helpers already exist.

--]]

local addOnName = ...
local TT = _G[addOnName]
if (type(TT) ~= "table") then
    return
end

local CI = LibStub and LibStub("LibForeverInspector", true) or nil

-- Local annotated wrapper so wowlua_ls narrows secret values at call sites.
---@secret-guard v is-secret
local function isSecretValue(v)
    return TT.isSecretValue and TT.isSecretValue(v) or false
end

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

local function getProgressionCharKey()
    local name = (type(UnitName) == "function" and UnitName("player")) or nil
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or nil
    if (name and not isSecretValue(name) and realm and not isSecretValue(realm) and name ~= "" and realm ~= "") then
        return name .. "-" .. realm
    end
    return "Default-Character"
end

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

function TT:GetTrophyDefinitions()
    return TROPHY_DEFINITIONS
end

function TT:GetPlayerProgression()
    if (not TacoTipConfig) then
        TacoTipConfig = {}
    end
    if (type(TacoTipConfig.progression) ~= "table") then
        TacoTipConfig.progression = {}
    end
    local key = getProgressionCharKey()
    local rec = TacoTipConfig.progression[key]
    if (type(rec) ~= "table") then
        rec = {
            currentScore = 0,
            peakScore = 0,
            peakDate = 0,
            currentLevel = 1,
            snapshots = {},
            history = {},
            trophies = {},
        }
        TacoTipConfig.progression[key] = rec
    end
    if (type(rec.snapshots) ~= "table") then rec.snapshots = {} end
    if (type(rec.history) ~= "table") then rec.history = {} end
    if (type(rec.timeline) ~= "table") then rec.timeline = {} end
    if (type(rec.trophies) ~= "table") then rec.trophies = {} end
    return rec, key
end

function TT:GetGearScoreProgressCap(currentScore, peakScore)
    local gs = TT_GS or rawget(_G, "GearScore")
    local bracketSize = (gs and type(gs.BRACKET_SIZE) == "number" and gs.BRACKET_SIZE > 0) and gs.BRACKET_SIZE or nil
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
        local c = candidates[i]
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

    table.sort(filtered, function(a, b)
        local ga, gb = tonumber(a.totalGS) or 0, tonumber(b.totalGS) or 0
        if (ga ~= gb) then return ga < gb end
        return (tonumber(a.time) or 0) < (tonumber(b.time) or 0)
    end)

    return filtered, cap
end

function TT:CheckTrophies(rec, currentScore, levelInfo, isSilent)
    local newlyUnlocked = {}
    local historyCount = #rec.history

    local allSlotsFilled = true
    local allSlotsEpic = true
    for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
        local snap = rec.snapshots[slotID]
        if (not snap or not snap.link or snap.link == "") then
            allSlotsFilled = false
            allSlotsEpic = false
        elseif (snap.rarity and snap.rarity < 4) then
            allSlotsEpic = false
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

function TT:EvaluatePlayerEquipment(isSilent, forceBaseline)
    if (not TT_GS or type(TT_GS.GetScore) ~= "function") then
        return
    end

    local rec, _ = TT:GetPlayerProgression()
    local currentScore, avgILvl = TT_GS:GetScore("player")
    currentScore = tonumber(currentScore) or 0
    avgILvl = tonumber(avgILvl) or 0
    if (currentScore <= 0) then
        return
    end

    local levelInfo = TT:GetGearLevelInfo(currentScore)
    local previousLevel = rec.currentLevel or 1
    local now = (type(GetServerTime) == "function" and GetServerTime()) or time()

    local getLink = _G.GetInventoryItemLink
    -- Resolve C_Item.GetItemInfo first: bare _G.GetItemInfo is only installed
    -- by Blizzard_DeprecatedItemScript (absent on Forever and Retail), which
    -- previously left itemRarity = 1 and blocked the Purple Reign trophy there.
    local cItem = rawget(_G, "C_Item")
    local rawGetItemInfo = rawget(_G, "GetItemInfo")
    local getItemInfoFn = (type(cItem) == "table" and type(cItem.GetItemInfo) == "function" and cItem.GetItemInfo)
        or (type(rawGetItemInfo) == "function" and rawGetItemInfo) or nil

    local chat = _G.DEFAULT_CHAT_FRAME
    local playSound = _G.PlaySound
    local soundKit = _G.SOUNDKIT

    local historyCountBefore = #rec.history
    local lastChangedSlotName, lastChangedLink, lastDeltaGS

    for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
        local link = nil
        if (type(getLink) == "function") then
            local okLink, rawLink = pcall(getLink, "player", slotID)
            if (okLink and not isSecretValue(rawLink)) then
                link = rawLink
            end
        end
        local oldSnap = rec.snapshots[slotID]
        local oldLink = oldSnap and oldSnap.link

        local isChange = (link and not isSecretValue(link) and not safeEquals(link, oldLink))
        local isBaseline = (not isSilent and (forceBaseline or historyCountBefore == 0) and link and not isSecretValue(link))

        if (isChange or isBaseline) then
            local slotGS, slotILvl, itemRarity = 0, 0, 1
            if (TT_GS.GetItemScore) then
                local gs, ilvl = TT_GS:GetItemScore(link)
                slotGS = tonumber(gs) or 0
                slotILvl = tonumber(ilvl) or 0
            end
            if (getItemInfoFn and type(link) == "string" and not isSecretValue(link)) then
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
                    if (TacoTipConfig.progression_chat ~= false and chat and chat.AddMessage) then
                        chat:AddMessage(string.format(
                            "|cFFFFB81C[TacoTip]|r |cFFB4E634🏆 Achievement Unlocked:|r |cFFFFD100Giant Leap|r (+%d GearScore upgrade)!",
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

    rec.currentScore = currentScore
    rec.avgItemLevel = avgILvl
    if (currentScore > (rec.peakScore or 0)) then
        rec.peakScore = currentScore
        rec.peakDate = now
    end

    local equippedCount, epicCount = 0, 0
    for _, slotID in ipairs(GEAR_SLOTS_ORDERED) do
        local snap = rec.snapshots[slotID]
        if (snap and snap.link and snap.link ~= "") then
            equippedCount = equippedCount + 1
            if (snap.rarity and snap.rarity >= 4) then
                epicCount = epicCount + 1
            end
        end
    end
    local prevTimeline = rec.timeline[#rec.timeline]
    if ((not prevTimeline) or forceBaseline or math.abs((prevTimeline.totalGS or 0) - currentScore) >= 1) then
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

    -- Level-up detection
    if (not isSilent and levelInfo.level > previousLevel and previousLevel > 0) then
        rec.currentLevel = levelInfo.level
        if (TacoTipConfig.progression_chat ~= false and chat and chat.AddMessage) then
            chat:AddMessage(string.format(
                "|cFFFFB81C[TacoTip]|r |cFFB4E634★ LEVEL UP! ★|r You reached |c%sGear Level %d: %s|r (|cFFFFD100%d GS|r)!",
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
    else
        rec.currentLevel = levelInfo.level
    end

    local newlyUnlocked = TT:CheckTrophies(rec, currentScore, levelInfo, isSilent)
    if (not isSilent and #newlyUnlocked > 0 and TacoTipConfig.progression_chat ~= false) then
        for _, trophy in ipairs(newlyUnlocked) do
            if (chat and chat.AddMessage) then
                chat:AddMessage(string.format(
                    "|cFFFFB81C[TacoTip]|r |cFFB4E634🏆 Achievement Unlocked:|r |cFFFFD100%s|r - %s",
                    trophy.name, trophy.desc))
            end
        end
    end

    if (TT.RefreshProgressionDashboard) then
        TT:RefreshProgressionDashboard()
    end
end

function TT:ClearPlayerProgression()
    local rec, _ = TT:GetPlayerProgression()
    rec.history = {}
    rec.timeline = {}
    rec.trophies = {}
    rec.peakScore = rec.currentScore or 0
    rec.peakDate = (type(GetServerTime) == "function" and GetServerTime()) or time()
    TT:EvaluatePlayerEquipment(true)
end

function TT:ExportProgressionReport()
    local rec, key = TT:GetPlayerProgression()
    local info = TT:GetGearLevelInfo(rec.currentScore or 0)
    local lines = {}
    lines[#lines + 1] = string.format("# ⚡ TacoTip Progression Report — %s", tostring(key))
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
    lines[#lines + 1] = "### 🏆 Unlocked Achievements"
    for _, def in ipairs(TROPHY_DEFINITIONS) do
        local tr = rec.trophies[def.id]
        if (tr) then
            lines[#lines + 1] = string.format("- [x] **%s** — %s", def.name, def.desc)
        else
            lines[#lines + 1] = string.format("- [ ] **%s** — %s", def.name, def.desc)
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "### 📜 Recent Equipment Upgrades"
    local count = math.min(10, #rec.history)
    if (count == 0) then
        lines[#lines + 1] = "_No upgrades recorded yet._"
    else
        for i = 1, count do
            local h = rec.history[i]
            lines[#lines + 1] = string.format("%d. **%s** (%s) ➔ +%d GS (iLvl %d ➔ %d)",
                i, h.slotName, h.newLink or "Unknown", h.deltaGS, h.oldILvl or 0, h.newILvl or 0)
        end
    end
    lines[#lines + 1] = ""
    return table.concat(lines, "\n")
end
