--[[

    TacoTip — Shareable Settings Profile module (Import / Export)
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & maintenance by AcidBomb (MIT License)

    Pure Lua 5.1 deterministic data codec (!TT1!<adler32>!<base64>).
    Never uses loadstring or executable Lua, never relies on bit/bit32, and
    never touches character progression, inspect cache, or SavedVariables schema.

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

local B64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_REV = {}
for i = 1, #B64_ALPHABET do
    B64_REV[string.byte(B64_ALPHABET, i)] = i - 1
end
local BYTE_EQ = string.byte("=")

local EXCLUDED_KEYS = {
    recentCache = true,
    syncDB = true,
    progression = true,
    conf_version = true,
    minimap = true,
    locale_override = true,
}

local VALID_ANCHORS = {
    TOPLEFT = true,
    TOPRIGHT = true,
    BOTTOMLEFT = true,
    BOTTOMRIGHT = true,
    CENTER = true,
}

---@param n TacoTipValue?
---@return boolean
local function isFiniteNumber(n)
    return type(n) == "number" and not isSecretValue(n) and n == n and n ~= math.huge and n ~= -math.huge
end

---@return boolean
local function isClassicEraClient()
    return (CI and CI.IsClassic and CI:IsClassic()) and true or false
end

---@return boolean
local function isRetailClient()
    return (CI and CI.IsRetail and CI:IsRetail()) and true or false
end

---@param str string
---@return string
local function adler32Hex(str)
    local MOD = 65521
    local a = 1
    local b = 0
    for i = 1, #str do
        a = (a + string.byte(str, i)) % MOD
        b = (b + a) % MOD
    end
    return string.format("%04x%04x", b, a)
end

---@param data string
---@return string
local function base64Encode(data)
    local out = {}
    local len = #data
    local i = 1
    while (i <= len) do
        local b1 = string.byte(data, i)
        local b2 = (i + 1 <= len) and string.byte(data, i + 1) or nil
        local b3 = (i + 2 <= len) and string.byte(data, i + 2) or nil
        local n = b1 * 65536 + (b2 or 0) * 256 + (b3 or 0)

        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64

        out[#out + 1] = string.sub(B64_ALPHABET, c1 + 1, c1 + 1)
        out[#out + 1] = string.sub(B64_ALPHABET, c2 + 1, c2 + 1)
        out[#out + 1] = b2 and string.sub(B64_ALPHABET, c3 + 1, c3 + 1) or "="
        out[#out + 1] = b3 and string.sub(B64_ALPHABET, c4 + 1, c4 + 1) or "="
        i = i + 3
    end
    return table.concat(out) --[[@as string]]
end

---@param b64 string?
---@return string?, string?
local function base64Decode(b64)
    if (type(b64) ~= "string" or b64 == "") then
        return nil, "Empty payload."
    end
    local clean = string.gsub(b64, "%s+", "")
    local len = #clean
    if (len == 0 or (len % 4) ~= 0) then
        return nil, "Invalid Base64 length."
    end

    local out = {}
    local i = 1
    while (i <= len) do
        local ch1 = string.byte(clean, i)
        local ch2 = string.byte(clean, i + 1)
        local ch3 = string.byte(clean, i + 2)
        local ch4 = string.byte(clean, i + 3)

        local v1 = B64_REV[ch1]
        local v2 = B64_REV[ch2]
        local v3 = (ch3 == BYTE_EQ) and -1 or B64_REV[ch3]
        local v4 = (ch4 == BYTE_EQ) and -1 or B64_REV[ch4]

        if (v1 == nil or v2 == nil or v3 == nil or v4 == nil) then
            return nil, "Invalid Base64 character."
        end
        if ((v3 == -1 or v4 == -1) and (i + 3) ~= len) then
            return nil, "Invalid Base64 padding placement."
        end
        if (v3 == -1 and v4 ~= -1) then
            return nil, "Invalid Base64 padding sequence."
        end

        local n = v1 * 262144 + v2 * 4096 + ((v3 >= 0 and v3 or 0) * 64) + (v4 >= 0 and v4 or 0)
        local b1 = math.floor(n / 65536) % 256
        out[#out + 1] = string.char(b1)
        if (v3 >= 0) then
            local b2 = math.floor(n / 256) % 256
            out[#out + 1] = string.char(b2)
        end
        if (v4 >= 0) then
            local b3 = n % 256
            out[#out + 1] = string.char(b3)
        end
        i = i + 4
    end
    return table.concat(out) --[[@as string]]
end

---@param s string
---@return string
local function escapeStringValue(s)
    local out = string.gsub(s, "\\", "\\\\")
    out = string.gsub(out, "\r", "\\r")
    out = string.gsub(out, "\n", "\\n")
    out = string.gsub(out, "=", "\\=")
    return out
end

local UNESCAPE_MAP = {
    ["\\"] = "\\",
    ["r"] = "\r",
    ["n"] = "\n",
    ["="] = "=",
}

---@param s string
---@return string?
local function unescapeStringValue(s)
    local ok = true
    local out = string.gsub(s, "\\(.)", function(ch)
        local rep = UNESCAPE_MAP[ch]
        if (rep == nil) then
            ok = false
            return ch
        end
        return rep
    end)
    -- Catch a trailing unescaped backslash at end of string
    local tailSlashes = 0
    for i = #s, 1, -1 do
        if (string.byte(s, i) == 92) then
            tailSlashes = tailSlashes + 1
        else
            break
        end
    end
    if ((tailSlashes % 2) == 1) then
        ok = false
    end
    if (not ok) then
        return nil
    end
    return out
end

---@param pos TacoTipValue?
---@return boolean
local function isValidCustomPos(pos)
    if (type(pos) ~= "table") then
        return false
    end
    ---@cast pos table
    if (#pos ~= 4) then
        return false
    end
    return type(pos[1]) == "string" and VALID_ANCHORS[pos[1]] == true
        and type(pos[2]) == "string" and VALID_ANCHORS[pos[2]] == true
        and isFiniteNumber(pos[3]) and isFiniteNumber(pos[4])
end

---@param pos (number|string)[]?
---@return (number|string)[]?
local function copyCustomPos(pos)
    if (type(pos) ~= "table" or not isValidCustomPos(pos)) then
        return nil
    end
    return { pos[1], pos[2], pos[3], pos[4] }
end

---@param a (number|string)[]?
---@param b (number|string)[]?
---@return boolean
local function customPosEquals(a, b)
    if (a == nil and b == nil) then
        return true
    end
    if (type(a) ~= "table" or type(b) ~= "table") then
        return false
    end
    return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

---@param prevCustomPos (number|string)[]?
local function refreshAfterProfileChange(prevCustomPos)
    if (TacoTipDragButton) then
        if (TacoTipConfig.custom_pos == nil and prevCustomPos ~= nil and TacoTipDragButton._Disable) then
            TacoTipDragButton:_Disable(true)
        elseif (TacoTipConfig.custom_pos ~= nil and TacoTipDragButton.IsShown and TacoTipDragButton:IsShown()
                and TacoTipDragButton._Enable) then
            TacoTipDragButton:_Enable()
        end
    end
    if (TT.SyncTooltipMover) then
        pcall(TT.SyncTooltipMover, TT)
    end
    if (TT.SyncMouseAnchorUpdate) then
        pcall(TT.SyncMouseAnchorUpdate)
    end
    if (TT.UpdateInstantFadeState) then
        pcall(TT.UpdateInstantFadeState, TacoTipConfig.instant_fade == true)
    end
    if (TT.SetMinimapIconShown) then
        pcall(TT.SetMinimapIconShown, TT, TacoTipConfig.show_minimap ~= false)
    end
    if (TT.InvalidateResolvedMediaCache) then
        pcall(TT.InvalidateResolvedMediaCache, TT)
    end
    if (TT.ApplyTooltipScale) then
        pcall(TT.ApplyTooltipScale, TT)
    end
    if (TT.RefreshShownTooltipAppearance) then
        pcall(TT.RefreshShownTooltipAppearance)
    end
    local extrasSync = rawget(_G, "TacoTipExtrasSyncTooltipStyle") --[[@as function?]]
    if (type(extrasSync) == "function") then
        pcall(extrasSync, TacoTipConfig.tip_style)
    end
    if (TT.RefreshOptionsUI) then
        pcall(TT.RefreshOptionsUI, TT)
    end
    if (TT.RefreshOpenUnitTooltip) then
        pcall(TT.RefreshOpenUnitTooltip, TT)
    end
end

---@class TacoTipProfileExportMeta
---@field version integer
---@field keyCount integer
---@field includesPosition boolean

---@class TacoTipProfilePreview
---@field changes integer
---@field unchanged integer
---@field skipped integer
---@field skippedKeys string[]
---@field includesPosition boolean
---@field changedKeys string[]
---@field candidate table<string, any>

---@param opts { includePosition?: boolean }?
---@return string? encoded, (TacoTipProfileExportMeta|string) metaOrErr
function TT:ExportProfileString(opts)
    if (type(self.GetDefaults) ~= "function") then
        return nil, "Configuration defaults unavailable."
    end
    local defaults = self:GetDefaults() --[[@as table<string, string|number|boolean>]]
    local cfg = ((type(TacoTipConfig) == "table") and TacoTipConfig or {}) --[[@as table<string, TacoTipValue>]]
    local includePos = (type(opts) == "table" and opts.includePosition == true) and true or false

    local keys = {}
    for k, _ in pairs(defaults) do
        if (not EXCLUDED_KEYS[k]) then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)

    local lines = {}
    local keyCount = 0
    for i = 1, #keys do
        local k = keys[i]
        local defVal = defaults[k]
        local val = cfg[k]
        if (type(val) == "nil" or isSecretValue(val) or type(val) ~= type(defVal)) then
            val = defVal
        end
        if (type(val) == "boolean") then
            lines[#lines + 1] = k .. "=b:" .. (val and "1" or "0")
            keyCount = keyCount + 1
        elseif (type(val) == "number" and isFiniteNumber(val)) then
            lines[#lines + 1] = k .. "=n:" .. tostring(val)
            keyCount = keyCount + 1
        elseif (type(val) == "string") then
            lines[#lines + 1] = k .. "=s:" .. escapeStringValue(val)
            keyCount = keyCount + 1
        end
    end

    local exportedPos = false
    if (includePos and type(cfg.custom_pos) == "table" and isValidCustomPos(cfg.custom_pos)) then
        local p = cfg.custom_pos --[[@as table]]
        lines[#lines + 1] = string.format("custom_pos=pos:%s,%s,%s,%s",
            p[1], p[2], tostring(p[3]), tostring(p[4]))
        exportedPos = true
        keyCount = keyCount + 1
    end

    local payload = table.concat(lines, "\n")
    local checksum = adler32Hex(payload)
    local encoded = base64Encode(payload)
    return "!TT1!" .. checksum .. "!" .. encoded, {
        version = 1,
        keyCount = keyCount,
        includesPosition = exportedPos,
    }
end

---@param raw string?
---@return boolean ok, (table<string, any>|string) parsedOrErr, table? meta
function TT:ParseProfileString(raw)
    if (type(raw) ~= "string" or isSecretValue(raw)) then
        return false, "Profile string must be plain text."
    end
    local trimmed = string.gsub(raw, "^%s+", "")
    trimmed = string.gsub(trimmed, "%s+$", "")
    if (trimmed == "") then
        return false, "Profile string is empty."
    end

    local ver, hexSum, b64 = string.match(trimmed, "^!TT(%d+)!([0-9a-fA-F]+)!(.*)$")
    if (not ver or not hexSum or not b64) then
        return false, "Invalid TacoTip profile header (expected !TT1!<checksum>!<data>)."
    end
    if (ver ~= "1") then
        return false, "Unsupported profile format version: " .. tostring(ver)
    end
    if (#hexSum ~= 8) then
        return false, "Invalid profile checksum format."
    end

    local payload, decErr = base64Decode(b64)
    if (not payload) then
        return false, "Corrupted profile data: " .. tostring(decErr)
    end

    local actualSum = adler32Hex(payload)
    if (string.lower(hexSum) ~= actualSum) then
        return false, "Profile checksum mismatch (the string is truncated or modified)."
    end

    if (type(self.GetDefaults) ~= "function") then
        return false, "Configuration defaults unavailable."
    end
    local defaults = self:GetDefaults() --[[@as TacoTipConfig]]
    local parsed = {}
    local skippedKeys = {}
    local keyCount = 0
    local includesPosition = false

    for line in string.gmatch(payload .. "\n", "([^\n]*)\n") do
        if (line ~= "") then
            local k, tag, valStr = string.match(line, "^([A-Za-z0-9_]+)=([a-z]+):(.*)$")
            if (not k or not tag or valStr == nil) then
                return false, "Malformed profile entry."
            end
            if (EXCLUDED_KEYS[k]) then
                skippedKeys[#skippedKeys + 1] = k
            elseif (k == "custom_pos") then
                if (tag ~= "pos") then
                    skippedKeys[#skippedKeys + 1] = k
                else
                    local p1, p2, xStr, yStr = string.match(valStr, "^([^,]+),([^,]+),([^,]+),([^,]+)$")
                    local x = tonumber(xStr)
                    local y = tonumber(yStr)
                    if (p1 and p2 and VALID_ANCHORS[p1] and VALID_ANCHORS[p2]
                            and isFiniteNumber(x) and isFiniteNumber(y)) then
                        parsed.custom_pos = { p1, p2, x, y }
                        includesPosition = true
                        keyCount = keyCount + 1
                    else
                        skippedKeys[#skippedKeys + 1] = k
                    end
                end
            elseif (defaults[k] == nil) then
                skippedKeys[#skippedKeys + 1] = k
            else
                local expectedType = type(defaults[k])
                if (tag == "b" and expectedType == "boolean") then
                    if (valStr == "1") then
                        parsed[k] = true
                        keyCount = keyCount + 1
                    elseif (valStr == "0") then
                        parsed[k] = false
                        keyCount = keyCount + 1
                    else
                        skippedKeys[#skippedKeys + 1] = k
                    end
                elseif (tag == "n" and expectedType == "number") then
                    local num = tonumber(valStr)
                    if (isFiniteNumber(num)) then
                        parsed[k] = num
                        keyCount = keyCount + 1
                    else
                        skippedKeys[#skippedKeys + 1] = k
                    end
                elseif (tag == "s" and expectedType == "string") then
                    local decodedStr = unescapeStringValue(valStr)
                    if (decodedStr ~= nil) then
                        parsed[k] = decodedStr
                        keyCount = keyCount + 1
                    else
                        skippedKeys[#skippedKeys + 1] = k
                    end
                else
                    skippedKeys[#skippedKeys + 1] = k
                end
            end
        end
    end

    if (keyCount == 0) then
        return false, "Profile contained no valid TacoTip settings."
    end

    return true, parsed, {
        version = 1,
        keyCount = keyCount,
        skippedCount = #skippedKeys,
        skippedKeys = skippedKeys,
        includesPosition = includesPosition,
    }
end

---@param parsed table<string, TacoTipValue>
---@param opts { applyPosition: boolean? }?
---@return TacoTipConfig
local function buildSanitizedCandidate(parsed, opts)
    local defaults = TT:GetDefaults() --[[@as TacoTipConfig]]
    local current = (type(TacoTipConfig) == "table") and TacoTipConfig or {}
    local candidate = {}
    for k, defVal in pairs(defaults --[[@as table<string, string|number|boolean>]]) do
        if (current[k] ~= nil and not isSecretValue(current[k])) then
            candidate[k] = current[k]
        else
            candidate[k] = defVal
        end
    end
    candidate.custom_pos = copyCustomPos(current.custom_pos --[[@as (number|string)[]?]])

    local isClassic = isClassicEraClient()
    local isRetail = isRetailClient()

    for k, v in pairs(parsed) do
        if (k == "custom_pos") then
            if (not (type(opts) == "table" and opts.applyPosition == false)) then
                candidate.custom_pos = copyCustomPos(v --[[@as (number|string)[]?]])
            end
        elseif (k == "shaman_blue") then
            -- Shaman Blue toggle exists only on Classic Era; preserve the receiver's
            -- setting on all other client families so Classic Era pink never leaks.
            if (isClassic) then
                candidate.shaman_blue = v
            end
        elseif (k == "show_achievement_points") then
            if (isRetail) then
                candidate.show_achievement_points = v
            else
                candidate.show_achievement_points = false
            end
        elseif (not EXCLUDED_KEYS[k] and defaults[k] ~= nil) then
            candidate[k] = v
        end
    end

    -- Enforce mutual exclusion between custom_pos and anchor_mouse.
    -- When the imported string explicitly carries custom_pos without anchor_mouse,
    -- let the imported custom_pos win instead of letting receiver's old anchor_mouse wipe it.
    local importSetsCustomPos = (parsed.custom_pos ~= nil and not (type(opts) == "table" and opts.applyPosition == false))
    if (importSetsCustomPos and parsed.anchor_mouse ~= true) then
        candidate.anchor_mouse = false
        candidate.anchor_mouse_world = false
    elseif (candidate.anchor_mouse == true) then
        candidate.custom_pos = nil
        candidate.anchor_mouse_world = false
    end

    if (type(TT.SafeSanitizeConfig) == "function") then
        TT:SafeSanitizeConfig(candidate)
    end

    -- Re-assert client gates after sanitization
    if (not isClassic) then
        if (current.shaman_blue ~= nil and type(current.shaman_blue) == "boolean") then
            candidate.shaman_blue = current.shaman_blue
        else
            candidate.shaman_blue = defaults.shaman_blue
        end
    end
    if (not isRetail) then
        candidate.show_achievement_points = false
    end

    return candidate
end

---@param raw string?
---@param opts { applyPosition?: boolean }?
---@return boolean ok, (TacoTipProfilePreview|string) previewOrErr
function TT:PreviewProfileImport(raw, opts)
    local ok, parsedOrErr, meta = self:ParseProfileString(raw)
    if (not ok or type(parsedOrErr) ~= "table") then
        return false, tostring(parsedOrErr)
    end
    meta = meta or {}

    local defaults = self:GetDefaults() --[[@as table<string, string|number|boolean>]]
    local current = ((type(TacoTipConfig) == "table") and TacoTipConfig or {}) --[[@as table<string, TacoTipValue>]]
    local candidate = buildSanitizedCandidate(parsedOrErr, opts) --[[@as table<string, TacoTipValue>]]

    local changedKeys = {}
    local unchanged = 0
    for k, _ in pairs(defaults) do
        if (not EXCLUDED_KEYS[k]) then
            local curVal = current[k]
            local nextVal = candidate[k]
            if (curVal ~= nextVal) then
                changedKeys[#changedKeys + 1] = k
            else
                unchanged = unchanged + 1
            end
        end
    end
    if (not customPosEquals(current.custom_pos --[[@as table?]], candidate.custom_pos --[[@as table?]])) then
        changedKeys[#changedKeys + 1] = "custom_pos"
    elseif (meta.includesPosition) then
        unchanged = unchanged + 1
    end
    table.sort(changedKeys)

    return true, {
        changes = #changedKeys,
        unchanged = unchanged,
        skipped = meta.skippedCount or 0,
        skippedKeys = meta.skippedKeys or {},
        includesPosition = meta.includesPosition == true,
        changedKeys = changedKeys,
        candidate = candidate,
    }
end

---@param raw string?
---@param opts { applyPosition?: boolean }?
---@return boolean ok, (table|string) resultOrErr
function TT:ImportProfileString(raw, opts)
    local ok, previewOrErr = self:PreviewProfileImport(raw, opts)
    if (not ok) then
        return false, previewOrErr
    end

    if (type(TacoTipConfig) ~= "table") then
        TacoTipConfig = self:GetDefaults()
    end

    local defaults = self:GetDefaults() --[[@as table<string, string|number|boolean>]]
    local backup = {
        values = {},
        hadCustomPos = TacoTipConfig.custom_pos ~= nil,
        custom_pos = copyCustomPos(TacoTipConfig.custom_pos),
    }
    for k, _ in pairs(defaults) do
        if (not EXCLUDED_KEYS[k]) then
            backup.values[k] = (TacoTipConfig --[[@as table<string, TacoTipValue>]])[k]
        end
    end
    self._lastProfileBackup = backup

    local prevCustomPos = TacoTipConfig.custom_pos
    local candidate = previewOrErr.candidate --[[@as table<string, TacoTipValue>]]
    for k, _ in pairs(defaults) do
        if (not EXCLUDED_KEYS[k]) then
            (TacoTipConfig --[[@as table<string, TacoTipValue>]])[k] = candidate[k]
        end
    end
    TacoTipConfig.custom_pos = copyCustomPos(candidate.custom_pos --[[@as table?]])

    if (type(self.SafeSanitizeConfig) == "function") then
        self:SafeSanitizeConfig(TacoTipConfig)
    end
    refreshAfterProfileChange(prevCustomPos)

    return true, {
        changes = previewOrErr.changes,
        unchanged = previewOrErr.unchanged,
        skipped = previewOrErr.skipped,
        includesPosition = previewOrErr.includesPosition,
        changedKeys = previewOrErr.changedKeys,
    }
end

---@return boolean ok, (table|string) resultOrErr
function TT:UndoProfileImport()
    local backup = self._lastProfileBackup
    if (not backup or type(backup) ~= "table" or type(backup.values) ~= "table") then
        return false, "No previous profile import to undo."
    end
    if (type(TacoTipConfig) ~= "table") then
        TacoTipConfig = self:GetDefaults()
    end
    local liveCfg = TacoTipConfig --[[@as TacoTipConfig]]

    local prevCustomPos = liveCfg.custom_pos
    local defaults = self:GetDefaults() --[[@as table<string, string|number|boolean>]]
    for k, _ in pairs(defaults) do
        if (not EXCLUDED_KEYS[k]) then
            if (backup.values[k] ~= nil) then
                (liveCfg --[[@as table<string, TacoTipValue>]])[k] = backup.values[k]
            else
                (liveCfg --[[@as table<string, TacoTipValue>]])[k] = defaults[k]
            end
        end
    end
    liveCfg.custom_pos = backup.hadCustomPos and copyCustomPos(backup.custom_pos) or nil
    self._lastProfileBackup = nil

    if (type(self.SafeSanitizeConfig) == "function") then
        self:SafeSanitizeConfig(TacoTipConfig)
    end
    refreshAfterProfileChange(prevCustomPos)

    return true, { restored = true }
end
