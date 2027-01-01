--[[

    TacoTip — Standalone Dashboard (/tt) module
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & maintenance by AcidBomb (MIT License)

    Split out of options.lua in v1.1.7 for modularity and clean maintenance.
    Load order is fixed by TacoTip.toc (loads after options.lua, main.lua,
    diagnostics.lua, progression.lua, and profiles.lua).

--]]

local addOnName = ... ---@type string
local TT = _G[addOnName] --[[@as TacoTipNamespace]]
if (type(TT) ~= "table") then
    return
end

local L = (TT.L or _G["TACOTIP_LOCALE"] or {}) --[[@as table<string, string>]]
local CI = LibStub and LibStub("LibForeverInspector", true) or nil ---@type LibForeverInspector?
local LibAnimate = LibStub and LibStub("LibAnimate", true) or nil ---@type LibAnimate?

---@param target Frame?
---@param animName string
---@param opts table?
---@return boolean
local function animateFrame(target, animName, opts)
    local animateFn = LibAnimate and rawget(LibAnimate, "Animate") --[[@as function?]]
    if (type(animateFn) ~= "function" or not target or type(target.GetPoint) ~= "function") then
        return false
    end
    local ok, res = pcall(animateFn, LibAnimate, target, animName, opts)
    return (ok and res) and true or false
end

-- v1.1.9: stop any running LibAnimate tween, restoring the frame's original
-- alpha/anchor/scale (lib:Stop semantics). Used when a drag or hide must
-- take over from an in-flight entrance/exit animation so the frame can
-- never strand at a mid-animation offset or alpha.
---@param target Frame?
local function animateFrameStop(target)
    local stopFn = LibAnimate and rawget(LibAnimate, "Stop") --[[@as function?]]
    if (type(stopFn) == "function" and target) then
        pcall(stopFn, LibAnimate, target)
    end
end

-- Shared animated close for the dashboard (header X and /tt toggle-off):
-- fade/slide down 0.16s, then hide and reset alpha for the next open.
-- Falls back to an instant hide when LibAnimate cannot run.
---@param target Frame?
local function animateHideFrame(target)
    if (not target or not target.IsShown or not target:IsShown()) then
        return
    end
    local started = animateFrame(target, "fadeOutDown", {
        duration = 0.16,
        distance = 12,
        ---@param frm Frame
        onFinished = function(frm)
            frm:Hide()
            frm:SetAlpha(1)
        end,
    })
    if (not started) then
        target:Hide()
    end
end

local UI = (TT._ui or {}) --[[@as TacoTipDashUI]]
local DASH_THEME = UI.DASH_THEME
local WHITE8X8 = UI.WHITE8X8
local LOGO_TEXTURE_PATH = UI.LOGO_TEXTURE_PATH
local DISCORD_INVITE_URL = UI.DISCORD_INVITE_URL
local CURSEFORGE_URL = UI.CURSEFORGE_URL
local EXTRAS_URL = UI.EXTRAS_URL
local addOnVersion = UI.addOnVersion
local DEFAULTS = UI.DEFAULTS
local isPawnLoaded = UI.isPawnLoaded
local paintFlatBox = UI.paintFlatBox
local createFlatActionCard = UI.createFlatActionCard
local createWrappedText = UI.createWrappedText
local openColorPicker = UI.openColorPicker
local showHoverTooltip = UI.showHoverTooltip
local showTooltipMover = UI.showTooltipMover
local syncExtrasTooltipStyle = UI.syncExtrasTooltipStyle
local getClientFamilyDisplayLabel = UI.getClientFamilyDisplayLabel
local resetCfg = UI.resetCfg
local refreshOverlayPositions = UI.refreshOverlayPositions
local modernGetConfig = UI.modernGetConfig
local updateInstantFadeState = UI.updateInstantFadeState
local clampFrameLevel = UI.clampFrameLevel
local safeCall = UI.safeCall
local getSavedLocaleOverride = UI.getSavedLocaleOverride
local setOffsetValue = UI.setOffsetValue
local CLIENT_DEFAULT_LOCALE_VALUE = UI.CLIENT_DEFAULT_LOCALE_VALUE
local buildLocaleDropdownChoices = UI.buildLocaleDropdownChoices
local openOptionsPanel = UI.openOptionsPanel
local tinsert = _G.tinsert or table.insert

local dashboard

---@param v TacoTipValue?
---@secret-guard v is-secret
---@return boolean
local function isSecretValue(v)
    return TT and TT.isSecretValue and TT.isSecretValue(v) == true or false
end

---@return string?
local function playerGUID()
    local safeGUID = TT and TT.safeUnitGUID
    if (type(safeGUID) ~= "function") then
        return nil
    end
    return safeGUID("player")
end

---@return boolean
local function isExtrasManagingPlayerGS()
    if (TacoTipConfig and TacoTipConfig.show_gs_player) then
        return false
    end
    local db = rawget(_G, "TacoTipExtrasDB") --[[@as table?]]
    if (type(db) ~= "table") then
        return false
    end
    local recovery = db.tacoTipRecovery --[[@as table?]]
    if (type(recovery) ~= "table") then
        return false
    end
    local entries = recovery.entries --[[@as table?]]
    if (type(entries) ~= "table") then
        return false
    end
    return type(entries.show_gs_player) == "table"
end

---@param parent Frame
---@param scrollName string?
---@return ScrollFrame, Frame, Frame
local function createDashboardScrollPage(parent, scrollName)
    local scrollFrame = CreateFrame("ScrollFrame", scrollName, parent)
    scrollFrame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 0)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetPoint("TOPLEFT")
    content:SetSize(1, 1)
    scrollFrame:SetScrollChild(content)
    scrollFrame:EnableMouseWheel(true)

    local track = CreateFrame("Frame", nil, parent) --[[@as TacoTipFlatFrame]]
    track:SetWidth(6)
    track:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -2)
    track:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 2)
    paintFlatBox(track, { 0.050, 0.054, 0.062, 0.92 }, DASH_THEME.borderSubtle)
    track:EnableMouse(true)

    local thumb = CreateFrame("Frame", nil, track) --[[@as TacoTipFlatFrame]]
    thumb:SetWidth(6)
    thumb:SetHeight(36)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    paintFlatBox(thumb, { 0.30, 0.40, 0.22, 0.90 }, DASH_THEME.borderAccentDim)
    thumb:EnableMouse(true)

    local isDragging = false
    local dragStartY = 0
    local dragStartScroll = 0

    local function updateThumb()
        local maxScroll = (scrollFrame.GetVerticalScrollRange and scrollFrame:GetVerticalScrollRange()) or 0
        if (maxScroll <= 1) then
            track:Hide()
            return
        end
        track:Show()
        local trackH = (track.GetHeight and track:GetHeight()) or 0
        local viewH = (scrollFrame.GetHeight and scrollFrame:GetHeight()) or 0
        if (trackH <= 0 or viewH <= 0) then
            return
        end
        local contentH = viewH + maxScroll
        local thumbH = math.max(24, math.min(trackH, math.floor(trackH * (viewH / contentH) + 0.5)))
        thumb:SetHeight(thumbH)
        local curScroll = (scrollFrame.GetVerticalScroll and scrollFrame:GetVerticalScroll()) or 0
        local ratio = math.max(0, math.min(1, curScroll / maxScroll))
        local offsetY = math.floor((trackH - thumbH) * ratio + 0.5)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -offsetY)
    end

    local function setScrollClamped(nextOffset)
        local maxOffset = (scrollFrame.GetVerticalScrollRange and scrollFrame:GetVerticalScrollRange()) or 0
        if (nextOffset < 0) then
            nextOffset = 0
        elseif (nextOffset > maxOffset) then
            nextOffset = maxOffset
        end
        scrollFrame:SetVerticalScroll(nextOffset)
        updateThumb()
    end

    scrollFrame:SetScript("OnSizeChanged", function(self, width)
        local w = width or (self.GetWidth and self:GetWidth()) or 0
        if (w > 20) then
            content:SetWidth(w - 6)
        end
        updateThumb()
    end)
    scrollFrame:SetScript("OnVerticalScroll", function()
        updateThumb()
    end)
    scrollFrame:SetScript("OnScrollRangeChanged", function()
        updateThumb()
    end)
    ---@param self ScrollFrame
    ---@param delta number
    local function onScrollWheel(self, delta)
        local stepValue = 36
        local cur = (self.GetVerticalScroll and self:GetVerticalScroll()) or 0
        setScrollClamped(cur - (delta * stepValue))
    end
    scrollFrame:SetScript("OnMouseWheel", onScrollWheel)

    ---@param self TacoTipFlatFrame
    thumb:SetScript("OnEnter", function(self)
        self:SetFlatColors(DASH_THEME.lime, DASH_THEME.limeGlow)
    end)
    ---@param self TacoTipFlatFrame
    thumb:SetScript("OnLeave", function(self)
        if (not isDragging) then
            self:SetFlatColors({ 0.30, 0.40, 0.22, 0.90 }, DASH_THEME.borderAccentDim)
        end
    end)
    ---@param self TacoTipFlatFrame
    ---@param button string
    thumb:SetScript("OnMouseDown", function(self, button)
        if (button ~= "LeftButton") then return end
        local getCursor = _G.GetCursorPosition
        if (type(getCursor) ~= "function") then return end
        local _, cy = getCursor()
        local scale = (self.GetEffectiveScale and self:GetEffectiveScale()) or 1
        isDragging = true
        dragStartY = cy / scale
        dragStartScroll = (scrollFrame.GetVerticalScroll and scrollFrame:GetVerticalScroll()) or 0
        self:SetFlatColors(DASH_THEME.lime, DASH_THEME.limeGlow)
        self:SetScript("OnUpdate", function()
            if (not isDragging) then
                self:SetScript("OnUpdate", nil)
                return
            end
            local _, curY = getCursor()
            local curScale = (self.GetEffectiveScale and self:GetEffectiveScale()) or 1
            local dy = dragStartY - (curY / curScale)
            local trackH = (track.GetHeight and track:GetHeight()) or 1
            local thumbH = (self.GetHeight and self:GetHeight()) or 24
            local maxScroll = (scrollFrame.GetVerticalScrollRange and scrollFrame:GetVerticalScrollRange()) or 0
            local usable = math.max(1, trackH - thumbH)
            setScrollClamped(dragStartScroll + (dy / usable) * maxScroll)
        end)
    end)
    ---@param self TacoTipFlatFrame
    thumb:SetScript("OnMouseUp", function(self)
        if (isDragging) then
            isDragging = false
            self:SetScript("OnUpdate", nil)
            self:SetFlatColors({ 0.30, 0.40, 0.22, 0.90 }, DASH_THEME.borderAccentDim)
        end
    end)
    ---@param self TacoTipFlatFrame
    thumb:SetScript("OnHide", function(self)
        if (isDragging) then
            isDragging = false
            self:SetScript("OnUpdate", nil)
            self:SetFlatColors({ 0.30, 0.40, 0.22, 0.90 }, DASH_THEME.borderAccentDim)
        end
    end)

    ---@param self Frame
    ---@param button string
    track:SetScript("OnMouseDown", function(self, button)
        if (button ~= "LeftButton") then return end
        local getCursor = _G.GetCursorPosition
        if (type(getCursor) ~= "function") then return end
        local _, cy = getCursor()
        local scale = (self.GetEffectiveScale and self:GetEffectiveScale()) or 1
        local top = self.GetTop and self:GetTop()
        local height = (self.GetHeight and self:GetHeight()) or 0
        if (type(top) == "number" and height > 0) then
            local ratio = math.max(0, math.min(1, (top - (cy / scale)) / height))
            local maxScroll = (scrollFrame.GetVerticalScrollRange and scrollFrame:GetVerticalScrollRange()) or 0
            setScrollClamped(ratio * maxScroll)
        end
    end)

    ---@param ... any
    local function proxyWheel(...)
        local delta = (select(2, ...)) --[[@as number]] --[[@as number]]
        local fn = scrollFrame:GetScript("OnMouseWheel")
        if (fn) then fn(scrollFrame, delta) end
    end
    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", proxyWheel)

    scrollFrame._track = track
    scrollFrame._thumb = thumb
    scrollFrame._updateThumb = updateThumb
    return scrollFrame, content, track
end

---@return Frame?
function TT:GetDashboardFrame()
    return dashboard
end

-- Standalone dashboard (/tt): General / Diagnostics / Community tabs.
-- Built lazily on first show, so nothing here exists until the player asks.
-- Every setting stays on the Blizzard pages; "All Settings" opens them.
-- ============================================================================

---@return string, TacoTipDiagVerdict?
local function buildDiagnosticsReport()
    local lines = { "TacoTip " .. tostring(addOnVersion) .. " | " .. getClientFamilyDisplayLabel() }
    if (not (TT and TT.CollectDiagnostics)) then
        lines[#lines + 1] = "Diagnostics unavailable: main.lua did not finish loading."
        if (TT and TT.LOAD_STAGE) then
            lines[#lines + 1] = "Last stage reached: " .. tostring(TT.LOAD_STAGE)
        end
        return table.concat(lines, "\n"), nil
    end
    ---@type boolean, TacoTipDiagnosticReport?
    local ok, diag = pcall(TT.CollectDiagnostics, TT)
    if (not ok or type(diag) ~= "table") then
        lines[#lines + 1] = "Diagnostics failed: " .. tostring(diag)
        return table.concat(lines, "\n"), nil
    end
    local verdict = diag.verdict
    lines[#lines + 1] = "Verdict: " .. tostring(verdict and verdict.text or "UNKNOWN")
    for _, section in ipairs(diag.sections or {}) do
        lines[#lines + 1] = ""
        lines[#lines + 1] = "-- " .. tostring(section.title or section.id or "section") .. " --"
        for _, row in ipairs(section.rows or {}) do
            local suffix = (row.status == "warn" and " [warn]") or (row.status == "error" and " [error]") or ""
            lines[#lines + 1] = tostring(row.label or "?") .. ": " .. tostring(row.value) .. suffix
        end
        for _, note in ipairs(section.notes or {}) do
            lines[#lines + 1] = "note: " .. tostring(note)
        end
    end
    return table.concat(lines, "\n"), verdict
end

TT.FOREVER_GS_SECTIONS = {
    { label = "Leveling", minPct = 0.00, maxPct = 0.16, minGS = 0,    maxGS = 550,  r = 0.82, g = 0.84, b = 0.88, hex = "FFD1D5DB" },
    { label = "Pre-Raid", minPct = 0.16, maxPct = 0.34, minGS = 550,  maxGS = 800,  r = 0.12, g = 1.00, b = 0.00, hex = "FF1EFF00" },
    { label = "Tier 1",   minPct = 0.34, maxPct = 0.52, minGS = 800,  maxGS = 1000, r = 0.00, g = 0.44, b = 0.87, hex = "FF0070DD" },
    { label = "Tier 2",   minPct = 0.52, maxPct = 0.70, minGS = 1000, maxGS = 1180, r = 0.64, g = 0.21, b = 0.93, hex = "FFA335EE" },
    { label = "Tier 3",   minPct = 0.70, maxPct = 0.86, minGS = 1180, maxGS = 1300, r = 1.00, g = 0.50, b = 0.00, hex = "FFFF8000" },
    { label = "???",      minPct = 0.86, maxPct = 1.00, minGS = 1300, maxGS = 1500, r = 0.90, g = 0.80, b = 0.50, hex = "FFE6CC80" },
}

---@param score number?
---@param dynamicCap number?
---@return table section, number ratio, integer index
function TT:GetForeverProgressSection(score, dynamicCap)
    local s = tonumber(score) or 0
    local list = self
    .FOREVER_GS_SECTIONS --[[@as table<integer, { minGS: number, maxGS: number, minPct: number, maxPct: number }>]]
    for i = 1, #list do
        local sec = list[i]
        local topGS = (i == #list) and math.max(sec.maxGS, tonumber(dynamicCap) or sec.maxGS) or sec.maxGS
        if (s < topGS or i == #list) then
            local spanGS = math.max(1, topGS - sec.minGS)
            local frac = math.min(1, math.max(0, (s - sec.minGS) / spanGS))
            local ratio = sec.minPct + frac * (sec.maxPct - sec.minPct)
            return sec, ratio, i
        end
    end
    return list[1], 0, 1
end

---@param parent Frame
---@param frame Frame
---@param onSettingChanged fun()?
---@param cardWidth number?
---@return Frame
local function buildDashboardProfileCard(parent, frame, onSettingChanged, cardWidth)
    local w = cardWidth or 732
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(w, 160)
    paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
    card.searchText = "profile import export share backup undo custom position settings string"

    local title = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
    title:SetText("Shareable Profile String (!TT1!)")

    local includePos = false
    local posOpt = CreateFrame("Frame", nil, card)
    posOpt:SetSize(190, 20)
    posOpt:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -8)
    posOpt:EnableMouse(true)
    local posOptText = posOpt:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    posOptText:SetPoint("RIGHT", posOpt, "RIGHT", 0, 0)
    posOptText:SetText("|cff9ba3ae[ ] Include custom position|r")
    posOpt:SetScript("OnMouseDown", function()
        includePos = not includePos
        if (includePos) then
            posOptText:SetText("|cffb4e634[X] Include custom position|r")
        else
            posOptText:SetText("|cff9ba3ae[ ] Include custom position|r")
        end
    end)

    local sub = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    sub:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    sub:SetJustifyH("LEFT")
    sub:SetText("Export, preview, or import validated settings without touching character progression or cache.")

    local boxFrame = CreateFrame("Frame", nil, card)
    boxFrame:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -6)
    boxFrame:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -40)
    boxFrame:SetHeight(56)
    paintFlatBox(boxFrame, DASH_THEME.inputBg, DASH_THEME.borderSubtle)

    local scroll = CreateFrame("ScrollFrame", "TacoTipDashboardProfileScroll", boxFrame)
    scroll:SetPoint("TOPLEFT", boxFrame, "TOPLEFT", 6, -5)
    scroll:SetPoint("BOTTOMRIGHT", boxFrame, "BOTTOMRIGHT", -8, 5)
    scroll:EnableMouseWheel(true)
    ---@param self ScrollFrame
    ---@param delta number
    local function onProfileScrollWheel(self, delta)
        local cur = self:GetVerticalScroll() or 0
        local maxV = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(maxV, cur - delta * 24)))
    end
    scroll:SetScript("OnMouseWheel", onProfileScrollWheel)

    local editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject("GameFontHighlightSmall")
    editBox:SetWidth(w - 58)
    ---@param self EditBox
    local function onProfileEditEscape(self) self:ClearFocus() end
    editBox:SetScript("OnEscapePressed", onProfileEditEscape)
    scroll:SetScrollChild(editBox)

    local statusText = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 10)
    statusText:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    statusText:SetJustifyH("LEFT")
    statusText:SetText("|cff9ba3aeReady — click Export to copy or paste a !TT1! string to Preview/Import.|r")

    local exportBtn = createFlatActionCard(card, 90, 24, "Export", "emerald", function()
        if (not (TT and TT.ExportProfileString)) then
            statusText:SetText("|cffff4d4dProfile module unavailable.|r")
            return
        end
        local str, meta = TT:ExportProfileString({ includePosition = includePos }) ---@type string?, table?
        if (type(str) == "string") then
            editBox:SetText(str)
            editBox:SetFocus()
            editBox:HighlightText()
            local posNote = (meta and meta.includesPosition) and " + position" or ""
            statusText:SetText(string.format("|cffb4e634Exported %d settings%s (Ctrl+C to copy).|r",
                (meta and meta.keyCount) or 0, posNote))
        else
            statusText:SetText("|cffff4d4dExport failed: " .. tostring(meta) .. "|r")
        end
    end, "Export Profile", "Generate a checksummed !TT1! profile string and select it for copying.")
    exportBtn:SetPoint("TOPLEFT", boxFrame, "BOTTOMLEFT", 0, -6)

    local previewBtn = createFlatActionCard(card, 90, 24, "Preview", "plain", function()
        if (not (TT and TT.PreviewProfileImport)) then
            statusText:SetText("|cffff4d4dProfile module unavailable.|r")
            return
        end
        local ok, res = TT:PreviewProfileImport(editBox:GetText() or "", { applyPosition = includePos }) ---@type boolean, table|string?
        if (ok and type(res) == "table") then
            statusText:SetText(string.format("|cffffd100Preview:|r %d change(s), %d unchanged, %d skipped.",
                res.changes or 0, res.unchanged or 0, res.skipped or 0))
        else
            statusText:SetText("|cffff4d4d" .. tostring(res) .. "|r")
        end
    end, "Preview Import", "Validate checksum and inspect how many settings would change without modifying config.")
    previewBtn:SetPoint("LEFT", exportBtn, "RIGHT", 8, 0)

    local importBtn = createFlatActionCard(card, 90, 24, "Import", "gold", function()
        if (not (TT and TT.ImportProfileString)) then
            statusText:SetText("|cffff4d4dProfile module unavailable.|r")
            return
        end
        local ok, res = TT:ImportProfileString(editBox:GetText() or "", { applyPosition = includePos }) ---@type boolean, table|string?
        if (ok and type(res) == "table") then
            if (frame and frame.RefreshAll) then
                frame:RefreshAll()
            end
            if (onSettingChanged) then
                onSettingChanged()
            end
            statusText:SetText(string.format("|cffb4e634Imported %d change(s). Undo available.|r", res.changes or 0))
        else
            statusText:SetText("|cffff4d4d" .. tostring(res) .. "|r")
        end
    end, "Import Profile", "Apply validated settings from the profile string above (stores an in-memory undo snapshot).")
    importBtn:SetPoint("LEFT", previewBtn, "RIGHT", 8, 0)

    local undoBtn = createFlatActionCard(card, 90, 24, "Undo", "danger", function()
        if (not (TT and TT.UndoProfileImport)) then
            statusText:SetText("|cffff4d4dProfile module unavailable.|r")
            return
        end
        local ok, res = TT:UndoProfileImport() ---@type boolean, string?
        if (ok) then
            if (frame and frame.RefreshAll) then
                frame:RefreshAll()
            end
            if (onSettingChanged) then
                onSettingChanged()
            end
            statusText:SetText("|cffb4e634Restored previous configuration.|r")
        else
            statusText:SetText("|cffffd100" .. tostring(res) .. "|r")
        end
    end, "Undo Last Import", "Restore the configuration snapshot from before the last profile import.")
    undoBtn:SetPoint("LEFT", importBtn, "RIGHT", 8, 0)

    local clearBtn = createFlatActionCard(card, 74, 24, "Clear", "plain", function()
        editBox:SetText("")
        editBox:ClearFocus()
        statusText:SetText("|cff9ba3aeCleared — click Export to copy or paste a !TT1! string.|r")
    end, "Clear Box", "Clear the profile string input box and reset status.")
    clearBtn:SetPoint("LEFT", undoBtn, "RIGHT", 8, 0)

    if (frame) then
        ---@class TacoTipDashboardFrame : Frame
        ---@field _profileCard? Frame
        ---@field _profileEditBox? EditBox
        ---@field _focusProfileBox? fun()
        ---@field SelectTab? fun(self: Frame, id: string)
        ---@cast frame TacoTipDashboardFrame
        frame._profileCard = card
        frame._profileEditBox = editBox
        frame._focusProfileBox = function()
            if (frame.SelectTab) then
                frame:SelectTab("general")
            end
            local scroller = parent and parent.GetParent and parent:GetParent()
            if (scroller and scroller.SetVerticalScroll) then
                local maxV = scroller.GetVerticalScrollRange and scroller:GetVerticalScrollRange() or 0
                if (type(maxV) == "number" and maxV > 0) then
                    scroller:SetVerticalScroll(maxV)
                end
            end
            if (editBox and editBox.SetFocus) then
                editBox:SetFocus()
            end
        end
    end
    return card
end

---@class TacoTipDashLbRow : Button
---@field _renderSig? string
---@field entry table?
---@field _gsRank number?
---@field _isPlayer boolean?
---@field _baseBg number[]
---@field bg Texture
---@field podiumBg Texture
---@field classBar Texture
---@field gsBar Texture
---@field classIcon Texture?
---@field rankTxt FontString
---@field nameTxt FontString
---@field guildTxt FontString
---@field lvlTxt FontString
---@field classTxt FontString
---@field ilvlTxt FontString
---@field gsTxt FontString

local DASH_LB_CLASSES = {
    { token = "WARRIOR",     label = "Warrior" },
    { token = "PALADIN",     label = "Paladin" },
    { token = "HUNTER",      label = "Hunter" },
    { token = "ROGUE",       label = "Rogue" },
    { token = "PRIEST",      label = "Priest" },
    { token = "DEATHKNIGHT", label = "Death Knight" },
    { token = "SHAMAN",      label = "Shaman" },
    { token = "MAGE",        label = "Mage" },
    { token = "WARLOCK",     label = "Warlock" },
    { token = "MONK",        label = "Monk" },
    { token = "DRUID",       label = "Druid" },
    { token = "DEMONHUNTER", label = "Demon Hunter" },
    { token = "EVOKER",      label = "Evoker" },
}

local DASH_LB_CLASS_BY_ID = {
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

---@param n number?
---@return string
local function lbFormatComma(n)
    local num = math.floor((tonumber(n) or 0) + 0.5)
    local s = tostring(num)
    local formatted = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2")
    while formatted ~= s do
        s = formatted
        formatted = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2")
    end
    return formatted
end

---@param ts number?
---@return string
local function lbFormatRelativeTime(ts)
    local t = tonumber(ts)
    if (not t or t <= 0) then
        return "Unknown"
    end
    local nowFn = _G.GetServerTime or _G.time
    local now = (type(nowFn) == "function") and nowFn() or 0
    if (type(now) ~= "number" or now <= 0) then
        return "Recorded"
    end
    local diff = math.max(0, math.floor(now - t))
    if (diff < 60) then
        return "Just now"
    elseif (diff < 3600) then
        return string.format("%dm ago", math.floor(diff / 60))
    elseif (diff < 86400) then
        return string.format("%dh ago", math.floor(diff / 3600))
    end
    return string.format("%dd ago", math.floor(diff / 86400))
end

---@param r number?
---@param g number?
---@param b number?
---@return string
local function lbHexColor(r, g, b)
    local ri = math.min(255, math.max(0, math.floor((r or 1) * 255 + 0.5)))
    local gi = math.min(255, math.max(0, math.floor((g or 1) * 255 + 0.5)))
    local bi = math.min(255, math.max(0, math.floor((b or 1) * 255 + 0.5)))
    return string.format("%02x%02x%02x", ri, gi, bi)
end

---@param entry table?
---@return string
local function lbClassTokenOf(entry)
    if (type(entry) ~= "table") then
        return "UNKNOWN"
    end
    local id = tonumber(entry.classID)
    if (id and DASH_LB_CLASS_BY_ID[id]) then
        return DASH_LB_CLASS_BY_ID[id]
    end
    if (type(entry.class) == "string" and entry.class ~= "" and entry.class ~= "UNKNOWN") then
        return entry.class --[[@as string]]
    end
    return "UNKNOWN"
end

---@param classToken string?
---@return number, number, number
local function lbClassColor(classToken)
    if (classToken == "SHAMAN" and (not TacoTipConfig or TacoTipConfig.shaman_blue ~= false)) then
        return 0.0, 0.44, 0.87
    end
    local colors = _G.CUSTOM_CLASS_COLORS or _G.RAID_CLASS_COLORS
    local c = (colors and classToken and colors[classToken]) --[[@as TacoTipRGBColor?]]
    if (c) then
        return c.r, c.g, c.b
    end
    return 0.82, 0.82, 0.82
end

---@param classToken string?
---@return string
local function lbClassDisplay(classToken)
    if (not classToken or classToken == "" or classToken == "UNKNOWN") then
        return "Unknown"
    end
    local exLoc = rawget(_G, "TACOEXTRAS_LOCALE") --[[@as table<string, string>?]]
    if (type(exLoc) == "table" and type(exLoc["CLASS_" .. classToken]) == "string" and exLoc["CLASS_" .. classToken] ~= "") then
        return exLoc["CLASS_" .. classToken] --[[@as string]]
    end
    local male = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE") --[[@as table<string, string>?]]
    if (type(male) == "table" and type(male[classToken]) == "string" and male[classToken] ~= "") then
        return male[classToken] --[[@as string]]
    end
    local female = rawget(_G, "LOCALIZED_CLASS_NAMES_FEMALE") --[[@as table<string, string>?]]
    if (type(female) == "table" and type(female[classToken]) == "string" and female[classToken] ~= "") then
        return female[classToken] --[[@as string]]
    end
    for _, def in ipairs(DASH_LB_CLASSES) do
        if (def.token == classToken) then
            return def.label --[[@as string]]
        end
    end
    return classToken
end

---@param parent Frame
---@param frame table
---@param cardWidth number?
---@param helpers table?
---@return Frame, fun()?
local function buildDashboardLeaderboard(parent, frame, cardWidth, helpers)
    local w = cardWidth or 732
    local openFlatPickerMenu = (helpers and helpers.openFlatPickerMenu) --[[@as function?]]
    local setSyncStatusText = (helpers and helpers.setSyncStatusText) --[[@as function?]]

    local lbContainer = CreateFrame("Frame", nil, parent)
    lbContainer:SetSize(w, 466)
    paintFlatBox(lbContainer, DASH_THEME.cardBg, DASH_THEME.borderGold)
    lbContainer.searchText = "server leaderboard rankings gearscore ranks class ilvl sync ex"

    local currentTab = "all"
    local currentClassFilter = "ALL"
    local currentSort = "gs"
    local searchQuery = ""
    local currentOffset = 0
    local visibleRowsCount = 12
    local cachedLeaderboardList = {}
    local viewBestGS = 1
    local myListIndex = nil

    -- 3-Column KPI Summary Strip (y = -8, height 40)
    local kpiW = w - 20
    local kCol1W = math.floor(kpiW / 3)
    local kCol2X = kCol1W
    local kCol3X = math.floor(kpiW * 2 / 3)

    local kpiStrip = CreateFrame("Frame", nil, lbContainer)
    kpiStrip:SetPoint("TOPLEFT", lbContainer, "TOPLEFT", 10, -8)
    kpiStrip:SetSize(kpiW, 40)
    paintFlatBox(kpiStrip, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

    local kpiTopAccent = kpiStrip:CreateTexture(nil, "OVERLAY")
    kpiTopAccent:SetHeight(2)
    kpiTopAccent:SetPoint("TOPLEFT", kpiStrip, "TOPLEFT", 1, -1)
    kpiTopAccent:SetPoint("TOPRIGHT", kpiStrip, "TOPRIGHT", -1, -1)
    if (type(kpiTopAccent.SetColorTexture) == "function") then
        kpiTopAccent:SetColorTexture(DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 0.55)
    else
        kpiTopAccent:SetTexture(WHITE8X8)
        kpiTopAccent:SetVertexColor(DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 0.55)
    end

    local kSep1 = kpiStrip:CreateTexture(nil, "ARTWORK")
    kSep1:SetTexture(WHITE8X8)
    kSep1:SetSize(1, 26)
    kSep1:SetPoint("LEFT", kpiStrip, "LEFT", kCol2X, 0)
    kSep1:SetVertexColor(0.24, 0.28, 0.34, 0.85)

    local kSep2 = kpiStrip:CreateTexture(nil, "ARTWORK")
    kSep2:SetTexture(WHITE8X8)
    kSep2:SetSize(1, 26)
    kSep2:SetPoint("LEFT", kpiStrip, "LEFT", kCol3X, 0)
    kSep2:SetVertexColor(0.24, 0.28, 0.34, 0.85)

    local kpiCountTitle = kpiStrip:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    kpiCountTitle:SetPoint("TOPLEFT", kpiStrip, "TOPLEFT", 10, -5)
    kpiCountTitle:SetText("REALM POPULATION")

    local kpiCountVal = kpiStrip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    kpiCountVal:SetPoint("TOPLEFT", kpiCountTitle, "BOTTOMLEFT", 0, -2)
    kpiCountVal:SetText("|cffffd1000|r players tracked")

    local kpiLeaderTitle = kpiStrip:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    kpiLeaderTitle:SetPoint("TOPLEFT", kpiStrip, "TOPLEFT", kCol2X + 12, -5)
    kpiLeaderTitle:SetText("TOP REALM LEADER")

    local kpiLeaderVal = kpiStrip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    kpiLeaderVal:SetPoint("TOPLEFT", kpiLeaderTitle, "BOTTOMLEFT", 0, -2)
    kpiLeaderVal:SetWidth(kCol1W - 22)
    kpiLeaderVal:SetJustifyH("LEFT")
    kpiLeaderVal:SetText("|cff888888No leader recorded|r")

    local kpiSelfBtn = CreateFrame("Frame", nil, kpiStrip)
    kpiSelfBtn:SetPoint("TOPLEFT", kpiStrip, "TOPLEFT", kCol3X + 10, -2)
    kpiSelfBtn:SetPoint("BOTTOMRIGHT", kpiStrip, "BOTTOMRIGHT", -6, 2)
    kpiSelfBtn:EnableMouse(true)

    local kpiSelfTitle = kpiSelfBtn:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    kpiSelfTitle:SetPoint("TOPLEFT", kpiSelfBtn, "TOPLEFT", 4, -3)
    kpiSelfTitle:SetText("YOUR STANDING (CLICK TO JUMP)")

    local kpiSelfVal = kpiSelfBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    kpiSelfVal:SetPoint("TOPLEFT", kpiSelfTitle, "BOTTOMLEFT", 0, -2)
    kpiSelfVal:SetWidth(kCol1W - 20)
    kpiSelfVal:SetJustifyH("LEFT")
    kpiSelfVal:SetText("|cff888888Not ranked yet|r")

    -- Toolbar (y = -54)
    local allBtn = createFlatActionCard(lbContainer, 54, 24, "All", "gold")
    allBtn:SetPoint("TOPLEFT", lbContainer, "TOPLEFT", 10, -54)

    local allyBtn = createFlatActionCard(lbContainer, 64, 24, "Alliance", "plain")
    allyBtn:SetPoint("LEFT", allBtn, "RIGHT", 4, 0)

    local hordeBtn = createFlatActionCard(lbContainer, 56, 24, "Horde", "plain")
    hordeBtn:SetPoint("LEFT", allyBtn, "RIGHT", 4, 0)

    local guildBtn = createFlatActionCard(lbContainer, 54, 24, "Guild", "plain", nil,
        "Filter by Your Guild", "Show only members of your current guild.")
    guildBtn:SetPoint("LEFT", hordeBtn, "RIGHT", 4, 0)

    local classFilterBtn = createFlatActionCard(lbContainer, 114, 24, "Class: All", "plain", nil,
        "Filter by Class", "Filter leaderboard entries by player class.")
    classFilterBtn:SetPoint("LEFT", guildBtn, "RIGHT", 5, 0)

    local lbSearchWrap = CreateFrame("Frame", nil, lbContainer) --[[@as TacoTipFlatFrame]]
    lbSearchWrap:SetSize(124, 24)
    lbSearchWrap:SetPoint("LEFT", classFilterBtn, "RIGHT", 6, 0)
    paintFlatBox(lbSearchWrap, DASH_THEME.inputBg, DASH_THEME.borderSubtle)

    local lbSearch = CreateFrame("EditBox", nil, lbSearchWrap)
    lbSearch:SetPoint("TOPLEFT", lbSearchWrap, "TOPLEFT", 7, -1)
    lbSearch:SetPoint("BOTTOMRIGHT", lbSearchWrap, "BOTTOMRIGHT", -20, 1)
    lbSearch:SetAutoFocus(false)
    lbSearch:SetFontObject("GameFontHighlightSmall")

    local lbSearchPlaceholder = lbSearch:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    lbSearchPlaceholder:SetPoint("LEFT", lbSearch, "LEFT", 0, 0)
    lbSearchPlaceholder:SetText("Filter player/guild...")

    local lbSearchClearBtn = createFlatActionCard(lbSearchWrap, 16, 16, "x", "plain", function()
        lbSearch:SetText("")
        lbSearch:ClearFocus()
    end, "Clear Filter", "Reset player/guild search filter.")
    lbSearchClearBtn:SetPoint("RIGHT", lbSearchWrap, "RIGHT", -3, 0)
    lbSearchClearBtn:Hide()

    if (lbSearch.SetScript) then
        lbSearch:SetScript("OnEditFocusGained", function()
            lbSearchPlaceholder:Hide()
            if (lbSearchWrap.SetFlatColors) then
                lbSearchWrap:SetFlatColors(DASH_THEME.inputBg, DASH_THEME.borderAccent)
            end
        end)
        ---@param self EditBox
        local function onLbSearchFocusLost(self)
            if (lbSearchWrap.SetFlatColors) then
                lbSearchWrap:SetFlatColors(DASH_THEME.inputBg, DASH_THEME.borderSubtle)
            end
            if ((self:GetText() or "") == "") then
                lbSearchPlaceholder:Show()
            end
        end
        lbSearch:SetScript("OnEditFocusLost", onLbSearchFocusLost)
        ---@param self EditBox
        local function onLbSearchEscape(self)
            self:SetText("")
            self:ClearFocus()
        end
        lbSearch:SetScript("OnEscapePressed", onLbSearchEscape)
    end

    local syncQuickBtn = createFlatActionCard(lbContainer, 80, 24, "Sync Now", "emerald")
    syncQuickBtn:SetPoint("TOPRIGHT", lbContainer, "TOPRIGHT", -10, -54)

    local popupBtn = createFlatActionCard(lbContainer, 90, 24, "Open Popup", "plain")
    popupBtn:SetPoint("RIGHT", syncQuickBtn, "LEFT", -6, 0)

    -- Column Header Bar (y = -84, height 22)
    local tableHeader = CreateFrame("Frame", nil, lbContainer)
    tableHeader:SetPoint("TOPLEFT", lbContainer, "TOPLEFT", 10, -84)
    tableHeader:SetSize(w - 20, 22)
    paintFlatBox(tableHeader, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

    local colRank = tableHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    colRank:SetPoint("LEFT", tableHeader, "LEFT", 8, 0)
    colRank:SetText("|cffffd100#|r")

    local colPlayer = tableHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    colPlayer:SetPoint("LEFT", tableHeader, "LEFT", 46, 0)
    colPlayer:SetText("|cffffd100Player|r")

    local colGuild = tableHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    colGuild:SetPoint("LEFT", tableHeader, "LEFT", 256, 0)
    colGuild:SetText("|cffffd100Guild|r")

    local colClass = tableHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    colClass:SetPoint("LEFT", tableHeader, "LEFT", 432, 0)
    colClass:SetText("|cffffd100Class|r")

    local sortLvlBtn = CreateFrame("Button", nil, tableHeader)
    sortLvlBtn:SetSize(50, 20)
    sortLvlBtn:SetPoint("LEFT", tableHeader, "LEFT", 550, 0)
    local colLvl = sortLvlBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    colLvl:SetAllPoints()
    colLvl:SetJustifyH("CENTER")

    local sortIlvlBtn = CreateFrame("Button", nil, tableHeader)
    sortIlvlBtn:SetSize(74, 20)
    sortIlvlBtn:SetPoint("LEFT", tableHeader, "LEFT", 608, 0)
    local colILvl = sortIlvlBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    colILvl:SetAllPoints()
    colILvl:SetJustifyH("RIGHT")

    local sortGsBtn = CreateFrame("Button", nil, tableHeader)
    sortGsBtn:SetSize(124, 20)
    sortGsBtn:SetPoint("LEFT", tableHeader, "LEFT", 690, 0)
    local colGS = sortGsBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    colGS:SetAllPoints()
    colGS:SetJustifyH("RIGHT")

    local function refreshSortColumnLabels()
        colLvl:SetText(currentSort == "level" and "|cffffd100Lvl ▼|r" or "|cffb0b8c4Lvl|r")
        colILvl:SetText(currentSort == "ilvl" and "|cffffd100iLvl ▼|r" or "|cffb0b8c4iLvl|r")
        colGS:SetText(currentSort == "gs" and "|cffffd100GearScore ▼|r" or "|cffb0b8c4GearScore|r")
    end
    refreshSortColumnLabels()

    local lbEmptyText = lbContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    lbEmptyText:SetPoint("CENTER", lbContainer, "CENTER", -8, -32)
    lbEmptyText:SetWidth(520)
    lbEmptyText:SetJustifyH("CENTER")
    lbEmptyText:SetText("No ranked players recorded yet.\nInspect players in-world or trigger a peer sync.")
    lbEmptyText:Hide()

    ---@param score number?
    ---@return number, number, number
    local function getGsQualityColor(score)
        local s = tonumber(score)
        if (not s or s <= 0) then
            return 0.50, 0.50, 0.50
        end
        local gsModule = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
        if (gsModule and type(gsModule.GetQuality) == "function") then
            local ok, r, g, b = pcall(gsModule.GetQuality, gsModule, s)
            if (ok and type(r) == "number" and type(g) == "number" and type(b) == "number") then
                return r, g, b
            end
        end
        local bSize = 1000
        if (CI and ((CI.IsClassic and CI:IsClassic()) or (CI.IsForever and CI:IsForever()))) then
            bSize = 200
        elseif (CI and CI.IsTBC and CI:IsTBC()) then
            bSize = 400
        end
        if (s > bSize * 6) then
            return 0.92, 0.10, 0.10
        elseif (s > bSize * 5) then
            return 1.00, 0.63, 0.00
        elseif (s > bSize * 4) then
            return 0.63, 0.20, 0.83
        elseif (s > bSize * 3) then
            return 0.12, 0.40, 0.83
        elseif (s > bSize * 2) then
            return 0.12, 0.81, 0.04
        elseif (s > bSize) then
            return 1.00, 1.00, 1.00
        end
        return 0.50, 0.50, 0.50
    end

    ---@param rank number?
    ---@param total number?
    ---@return number, number, number
    local function getRankRangeColor(rank, total)
        local rNum = tonumber(rank)
        if (not rNum) then return 0.62, 0.62, 0.62 end
        if (rNum == 1) then return 1.00, 0.84, 0.00 end
        if (rNum == 2) then return 0.82, 0.84, 0.88 end
        if (rNum == 3) then return 0.85, 0.55, 0.24 end

        local tot = tonumber(total)
        if (tot and tot > 0) then
            local fraction = (tot - rNum + 1) / tot
            if (fraction >= 0.95) then
                return 1.00, 0.84, 0.00
            elseif (fraction >= 0.75) then
                return 0.63, 0.20, 0.83
            elseif (fraction >= 0.50) then
                return 0.12, 0.40, 0.83
            elseif (fraction >= 0.25) then
                return 0.12, 0.81, 0.04
            else
                return 1.00, 1.00, 1.00
            end
        end
        return 0.62, 0.62, 0.62
    end

    -- 12 Rows (y = -108 .. -395)
    local lbRowW = w - 40
    ---@type TacoTipDashLbRow[]
    local rows = {}
    for r = 1, visibleRowsCount do
        local row = CreateFrame("Button", nil, lbContainer) --[[@as TacoTipDashLbRow]]
        row:SetSize(lbRowW, 23)
        row:SetPoint("TOPLEFT", lbContainer, "TOPLEFT", 10, -108 - (r - 1) * 24)

        local rbg = row:CreateTexture(nil, "BACKGROUND")
        rbg:SetAllPoints()
        if (r % 2 == 0) then
            row._baseBg = { 1, 1, 1, 0.03 }
        else
            row._baseBg = { 0, 0, 0, 0.20 }
        end
        rbg:SetColorTexture(row._baseBg[1], row._baseBg[2], row._baseBg[3], row._baseBg[4])
        row.bg = rbg

        local podiumBg = row:CreateTexture(nil, "BACKGROUND")
        podiumBg:SetAllPoints()
        podiumBg:SetColorTexture(1, 0.84, 0.0, 0)
        podiumBg:Hide()
        row.podiumBg = podiumBg

        local gsBar = row:CreateTexture(nil, "BORDER")
        gsBar:SetPoint("LEFT", row, "LEFT", 690, 0)
        gsBar:SetSize(1, 17)
        gsBar:SetTexture(WHITE8X8)
        gsBar:SetVertexColor(0.25, 0.75, 0.50, 0.18)
        gsBar:Hide()
        row.gsBar = gsBar

        local classBar = row:CreateTexture(nil, "ARTWORK")
        classBar:SetPoint("LEFT", row, "LEFT", 0, 0)
        classBar:SetSize(3, 23)
        classBar:SetColorTexture(0.7, 0.7, 0.7, 1)
        row.classBar = classBar

        local rankTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rankTxt:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.rankTxt = rankTxt

        local classIcon = row:CreateTexture(nil, "ARTWORK")
        classIcon:SetPoint("LEFT", row, "LEFT", 44, 0)
        classIcon:SetSize(14, 14)
        classIcon:Hide()
        row.classIcon = classIcon

        local nameTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        nameTxt:SetPoint("LEFT", row, "LEFT", 62, 0)
        nameTxt:SetWidth(186)
        nameTxt:SetJustifyH("LEFT")
        row.nameTxt = nameTxt

        local guildTxt = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        guildTxt:SetPoint("LEFT", row, "LEFT", 256, 0)
        guildTxt:SetWidth(168)
        guildTxt:SetJustifyH("LEFT")
        row.guildTxt = guildTxt

        local classTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        classTxt:SetPoint("LEFT", row, "LEFT", 432, 0)
        classTxt:SetWidth(110)
        classTxt:SetJustifyH("LEFT")
        row.classTxt = classTxt

        local lvlTxt = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        lvlTxt:SetPoint("LEFT", row, "LEFT", 550, 0)
        lvlTxt:SetWidth(50)
        lvlTxt:SetJustifyH("CENTER")
        row.lvlTxt = lvlTxt

        local ilvlTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        ilvlTxt:SetPoint("LEFT", row, "LEFT", 608, 0)
        ilvlTxt:SetWidth(74)
        ilvlTxt:SetJustifyH("RIGHT")
        row.ilvlTxt = ilvlTxt

        local gsTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        gsTxt:SetPoint("LEFT", row, "LEFT", 690, 0)
        gsTxt:SetWidth(124)
        gsTxt:SetJustifyH("RIGHT")
        row.gsTxt = gsTxt

        row:SetScript("OnEnter", ---@param self TacoTipDashLbRow
            function(self)
                self.bg:SetColorTexture(1.0, 0.78, 0.12, 0.16)
                if (self.entry and GameTooltip) then
                    local tok = lbClassTokenOf(self.entry)
                    local cr, cg, cb = lbClassColor(tok)
                    local gr, gg, gb = getGsQualityColor(self.entry.gs)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:ClearLines()
                    GameTooltip:AddLine(tostring(self.entry.name or "Unknown"), cr, cg, cb)
                    GameTooltip:AddLine(lbClassDisplay(tok), cr, cg, cb)
                    if (self.entry.guild and self.entry.guild ~= "") then
                        GameTooltip:AddLine("<" .. tostring(self.entry.guild) .. ">", 0.65, 0.80, 1.0)
                    end
                    if ((tonumber(self.entry.level) or 0) > 0) then
                        GameTooltip:AddDoubleLine("Level:", tostring(self.entry.level), 0.65, 0.70, 0.78, 1, 1, 1)
                    end
                    local pctTop = (viewBestGS > 0 and (tonumber(self.entry.gs) or 0) > 0)
                        and string.format(" (%d%% of #1)",
                            math.floor(((tonumber(self.entry.gs) or 0) / viewBestGS) * 100 + 0.5))
                        or ""
                    GameTooltip:AddDoubleLine("GearScore:",
                        lbFormatComma(self.entry.gs or 0) .. pctTop, 0.65, 0.70, 0.78, gr, gg, gb)
                    local ilvlV = tonumber(self.entry.ilvl) or 0
                    GameTooltip:AddDoubleLine("Average iLvl:",
                        ilvlV > 0 and string.format("%.1f", ilvlV) or "--",
                        0.65, 0.70, 0.78, gr, gg, gb)
                    if (self._gsRank) then
                        GameTooltip:AddDoubleLine("GS Rank:", "#" .. tostring(self._gsRank), 0.65, 0.70, 0.78, 1, 0.84,
                            0.15)
                    end
                    GameTooltip:AddDoubleLine("Last Seen:", lbFormatRelativeTime(self.entry.timestamp),
                        0.65, 0.70, 0.78, 0.8, 0.84, 0.88)
                    if (type(rawget(_G, "TacoTipExtrasShowGear")) == "function") then
                        GameTooltip:AddLine("Click to inspect gear", 0.55, 0.88, 0.65)
                    end
                    GameTooltip:Show()
                end
            end)
        row:SetScript("OnLeave", ---@param self TacoTipDashLbRow
            function(self)
                self.bg:SetColorTexture(self._baseBg[1], self._baseBg[2], self._baseBg[3], self._baseBg[4])
                if (GameTooltip) then GameTooltip:Hide() end
            end)
        row:SetScript("OnClick", ---@param self TacoTipDashLbRow
            function(self)
                local showGear = rawget(_G, "TacoTipExtrasShowGear") --[[@as function?]]
                if (self.entry and type(showGear) == "function") then
                    pcall(showGear, self.entry)
                end
            end)

        rows[r] = row
    end

    -- Scroll slider on right
    local scrollBar = CreateFrame("Slider", nil, lbContainer)
    scrollBar:SetPoint("TOPRIGHT", lbContainer, "TOPRIGHT", -10, -108)
    scrollBar:SetPoint("BOTTOMRIGHT", lbContainer, "BOTTOMRIGHT", -10, 62)
    scrollBar:SetWidth(12)
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValue(0)
    scrollBar:SetValueStep(1)
    if (scrollBar.SetObeyStepOnDrag) then scrollBar:SetObeyStepOnDrag(true) end
    paintFlatBox(scrollBar, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

    local sbThumb = scrollBar:CreateTexture(nil, "OVERLAY")
    sbThumb:SetTexture(WHITE8X8)
    sbThumb:SetSize(10, 28)
    sbThumb:SetVertexColor(0.87, 0.72, 0.20, 0.90)
    scrollBar:SetThumbTexture(sbThumb)

    -- Sync Progress Bar above status strip
    local lbSyncBar = CreateFrame("StatusBar", nil, lbContainer)
    lbSyncBar:SetPoint("BOTTOMLEFT", lbContainer, "BOTTOMLEFT", 12, 33)
    lbSyncBar:SetPoint("BOTTOMRIGHT", lbContainer, "BOTTOMRIGHT", -12, 33)
    lbSyncBar:SetHeight(16)
    paintFlatBox(lbSyncBar, DASH_THEME.headerBg, DASH_THEME.borderSubtle)
    if (lbSyncBar.SetStatusBarTexture) then
        lbSyncBar:SetStatusBarTexture(WHITE8X8)
    end
    if (lbSyncBar.SetStatusBarColor) then
        lbSyncBar:SetStatusBarColor(0.66, 0.48, 0.86, 0.85)
    end
    lbSyncBar:SetMinMaxValues(0, 1)
    lbSyncBar:SetValue(0)
    lbSyncBar:Hide()

    local lbSyncText = lbSyncBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbSyncText:SetPoint("LEFT", lbSyncBar, "LEFT", 6, 0)
    lbSyncText:SetText("")

    -- Bottom Status Strip
    local statusStrip = lbContainer:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusStrip:SetPoint("BOTTOMLEFT", lbContainer, "BOTTOMLEFT", 12, 10)
    statusStrip:SetText("Rankings loading...")

    local topBtn = createFlatActionCard(lbContainer, 50, 20, "Top", "plain", function()
        scrollBar:SetValue(0)
    end)
    topBtn:SetPoint("BOTTOMRIGHT", lbContainer, "BOTTOMRIGHT", -10, 8)

    local function jumpToMyRank()
        if (myListIndex) then
            local targetOffset = math.max(0, myListIndex - math.floor(visibleRowsCount / 2))
            scrollBar:SetValue(targetOffset)
            return
        end
        local myGUID = playerGUID()
        if (myGUID) then
            for idx, entry in ipairs(cachedLeaderboardList) do
                if (entry.guid == myGUID) then
                    local targetOffset = math.max(0, idx - math.floor(visibleRowsCount / 2))
                    scrollBar:SetValue(targetOffset)
                    return
                end
            end
            if (currentTab ~= "all" or currentClassFilter ~= "ALL" or searchQuery ~= "") then
                currentTab = "all"
                allBtn:SetFlatColors(DASH_THEME.cardActiveBg, DASH_THEME.borderGold)
                allyBtn:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                hordeBtn:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                guildBtn:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                currentClassFilter = "ALL"
                classFilterBtn.text:SetText("Class: All")
                classFilterBtn:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                if (searchQuery ~= "") then
                    searchQuery = ""
                    lbSearch:SetText("")
                    lbSearchPlaceholder:Show()
                    lbSearchClearBtn:Hide()
                end
                if (frame and frame.RefreshEmbeddedLeaderboard) then
                    frame.RefreshEmbeddedLeaderboard()
                end
                if (myListIndex) then
                    local targetOffset = math.max(0, myListIndex - math.floor(visibleRowsCount / 2))
                    scrollBar:SetValue(targetOffset)
                end
            end
        end
    end

    local myRankBtn = createFlatActionCard(lbContainer, 70, 20, "My Rank", "gold", jumpToMyRank)
    myRankBtn:SetPoint("RIGHT", topBtn, "LEFT", -6, 0)
    kpiSelfBtn:SetScript("OnMouseDown", jumpToMyRank)
    if (kpiSelfBtn.SetScript) then
        kpiSelfBtn:SetScript("OnEnter", function(self)
            if (kpiSelfTitle and kpiSelfTitle.SetTextColor) then
                kpiSelfTitle:SetTextColor(DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3])
            end
            showHoverTooltip(self, "Jump to Your Rank",
                "Click to scroll the Realm Leaderboard directly to your character's current standing.")
        end)
        kpiSelfBtn:SetScript("OnLeave", function()
            if (kpiSelfTitle and kpiSelfTitle.SetTextColor) then
                kpiSelfTitle:SetTextColor(0.55, 0.58, 0.62)
            end
            if (GameTooltip) then GameTooltip:Hide() end
        end)
    end

    if (frame) then
        frame._lbMyRankBtn = myRankBtn
        frame._lbClassFilterBtn = classFilterBtn
        frame._lbSortButtons = { gs = sortGsBtn, ilvl = sortIlvlBtn, level = sortLvlBtn }
    end

    local function updateRows()
        -- Overall GS rank comes from RankDB's lookups (never stamped onto
        -- the live records, which are SavedVariables tables).
        local rankDBForRows = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
        ---@param guid string?
        ---@return integer?
        local function overallRankOf(guid)
            if (guid and rankDBForRows and type(rankDBForRows.GetPlayerRank) == "function") then
                local okR, ov = pcall(rankDBForRows.GetPlayerRank, guid)
                if (okR and type(ov) == "number" and ov > 0) then return ov end
            end
            return nil
        end
        local total = #cachedLeaderboardList
        local maxScroll = math.max(0, total - visibleRowsCount)
        if (currentOffset > maxScroll) then currentOffset = maxScroll end
        if (currentOffset < 0) then currentOffset = 0 end
        scrollBar:SetMinMaxValues(0, maxScroll)
        if (sbThumb) then
            if (sbThumb.SetSize) then
                local thumbH = total > visibleRowsCount
                    and math.max(22, math.min(120, math.floor(240 * (visibleRowsCount / total))))
                    or 28
                sbThumb:SetSize(10, thumbH)
            end
            if (sbThumb.SetAlpha) then
                sbThumb:SetAlpha(maxScroll > 0 and 0.95 or 0.25)
            end
        end

        local myGUID = playerGUID()
        local getAtlas = rawget(_G, "GetClassAtlas") --[[@as function?]]
        for r = 1, visibleRowsCount do
            local entryIdx = currentOffset + r
            local entry = cachedLeaderboardList[entryIdx]
            local row = rows[r]
            if (entry) then
                local rank = overallRankOf(entry.guid) or entryIdx
                local tok = lbClassTokenOf(entry)
                local isMe = (myGUID ~= nil and entry.guid == myGUID)
                local gsVal = tonumber(entry.gs) or 0
                local ilvlVal = tonumber(entry.ilvl) or 0
                local lvl = tonumber(entry.level) or 0
                local rowSig = tostring(entry.guid or "") .. ":" .. tostring(rank)
                    .. ":" .. tostring(gsVal) .. ":" .. tostring(ilvlVal)
                    .. ":" .. tostring(lvl) .. ":" .. tostring(entry.guild or "")
                    .. ":" .. tostring(viewBestGS) .. ":" .. tostring(total)
                    .. ":" .. tostring(isMe)
                local alreadyShown = type(row.IsShown) == "function" and row:IsShown() == true
                if (not (alreadyShown and row._renderSig == rowSig and row.entry == entry)) then
                    row._renderSig = rowSig
                    row.entry = entry
                    row._gsRank = rank
                    local rr, rg, rb = getRankRangeColor(rank, total)
                    row.rankTxt:SetText("#" .. tostring(rank))
                    row.rankTxt:SetTextColor(rr, rg, rb)

                    local cr, cg, cb = lbClassColor(tok)
                    row.classBar:SetColorTexture(cr, cg, cb, 0.9)

                    row._isPlayer = isMe
                    if (isMe) then
                        row.podiumBg:SetColorTexture(0.70, 0.86, 0.20, 0.14)
                        row.podiumBg:Show()
                    elseif (rank == 1) then
                        row.podiumBg:SetColorTexture(1.00, 0.84, 0.00, 0.10)
                        row.podiumBg:Show()
                    elseif (rank == 2) then
                        row.podiumBg:SetColorTexture(0.82, 0.84, 0.88, 0.07)
                        row.podiumBg:Show()
                    elseif (rank == 3) then
                        row.podiumBg:SetColorTexture(0.85, 0.55, 0.24, 0.07)
                        row.podiumBg:Show()
                    else
                        row.podiumBg:Hide()
                    end

                    local iconShown = false
                    if (row.classIcon and type(getAtlas) == "function" and tok ~= "UNKNOWN") then
                        local okAtlas, atlas = pcall(getAtlas, tok)
                        local setAtlas = row.classIcon.SetAtlas
                        if (okAtlas and type(atlas) == "string" and atlas ~= "" and type(setAtlas) == "function") then
                            local okSet = pcall(setAtlas, row.classIcon, atlas)
                            if (okSet) then
                                row.classIcon:Show()
                                iconShown = true
                            end
                        end
                    end
                    if (row.classIcon and not iconShown) then
                        row.classIcon:Hide()
                    end
                    row.nameTxt:ClearAllPoints()
                    row.nameTxt:SetPoint("LEFT", row, "LEFT", iconShown and 62 or 44, 0)
                    row.nameTxt:SetWidth(iconShown and 186 or 204)

                    local pName = entry.name or "Unknown"
                    if (isMe) then
                        pName = "|cffffd100► |r" .. pName
                    end
                    row.nameTxt:SetText(pName)
                    row.nameTxt:SetTextColor(cr, cg, cb)

                    row.guildTxt:SetText(entry.guild and entry.guild ~= "" and ("<" .. entry.guild .. ">") or "")
                    row.classTxt:SetText(lbClassDisplay(tok))
                    row.classTxt:SetTextColor(cr, cg, cb)

                    row.lvlTxt:SetText(lvl > 0 and tostring(lvl) or "")

                    local gr, gg, gb = getGsQualityColor(gsVal)
                    row.gsTxt:SetText(lbFormatComma(gsVal))
                    row.gsTxt:SetTextColor(gr, gg, gb)

                    if (viewBestGS > 0 and gsVal > 0) then
                        local ratio = math.min(1, math.max(0.03, gsVal / viewBestGS))
                        row.gsBar:SetWidth(math.max(2, math.floor(120 * ratio + 0.5)))
                        row.gsBar:SetVertexColor(gr, gg, gb, 0.16)
                        row.gsBar:Show()
                    else
                        row.gsBar:Hide()
                    end

                    if (ilvlVal > 0) then
                        row.ilvlTxt:SetText(string.format("%.1f", ilvlVal))
                        row.ilvlTxt:SetTextColor(gr, gg, gb)
                    else
                        row.ilvlTxt:SetText("--")
                        row.ilvlTxt:SetTextColor(0.55, 0.58, 0.62)
                    end

                    row:Show()
                end
            else
                row._renderSig = nil
                row.entry = nil
                row:Hide()
            end
        end

        local realmName = "Realm"
        if (type(_G.GetRealmName) == "function") then
            local okRN, rawRN = pcall(_G.GetRealmName)
            if (okRN and type(rawRN) == "string" and not isSecretValue(rawRN) and rawRN ~= "") then
                realmName = rawRN
            end
        end
        if (total == 0) then
            if (currentTab == "guild" and searchQuery == "" and currentClassFilter == "ALL") then
                local apiGuild = rawget(_G, "GetGuildInfo") --[[@as function?]]
                local inGuild = false
                if (type(apiGuild) == "function") then
                    local okG, gn = pcall(apiGuild, "player")
                    if (okG and type(gn) == "string" and not isSecretValue(gn) and gn ~= "") then
                        inGuild = true
                    end
                end
                if (inGuild) then
                    lbEmptyText:SetText("No guild members recorded yet.\nInspect guildmates or click Sync Now.")
                    statusStrip:SetText("|cff888888No guild members recorded yet — click Sync Now.|r")
                else
                    lbEmptyText:SetText(
                        "You are not currently in a guild.\nJoin a guild or switch back to All / Alliance / Horde.")
                    statusStrip:SetText("|cff888888You are not currently in a guild.|r")
                end
            else
                if (searchQuery ~= "" or currentClassFilter ~= "ALL") then
                    lbEmptyText:SetText(
                        "No players match the current filters.\nClear the search box or reset Class filter to All.")
                else
                    lbEmptyText:SetText("No ranked players recorded yet on " ..
                        realmName .. ".\nInspect players in-world or trigger a peer sync.")
                end
                statusStrip:SetText("|cff888888No matching players recorded on " .. realmName .. ".|r")
            end
            lbEmptyText:Show()
        elseif (myListIndex) then
            lbEmptyText:Hide()
            statusStrip:SetText(string.format("|cffb4e634Standing:|r View #%s · GS #%s on %s",
                lbFormatComma(myListIndex),
                lbFormatComma(overallRankOf(cachedLeaderboardList[myListIndex]
                    and cachedLeaderboardList[myListIndex].guid) or myListIndex),
                realmName))
        else
            lbEmptyText:Hide()
            statusStrip:SetText(string.format("|cff9ba3aeLeaderboard:|r %s player(s) tracked on %s",
                lbFormatComma(total), realmName))
        end
    end

    scrollBar:SetScript("OnValueChanged", function(...)
        local val = select(2, ...) --[[@as number]]
        currentOffset = math.floor(val + 0.5)
        updateRows()
    end)

    lbContainer:EnableMouseWheel(true)
    lbContainer:SetScript("OnMouseWheel", function(...)
        local delta = (select(2, ...)) --[[@as number]] --[[@as number]]
        local minV, maxV = scrollBar:GetMinMaxValues()
        local curV = scrollBar:GetValue()
        local nextV = math.max(minV, math.min(maxV, curV - delta * 2))
        scrollBar:SetValue(nextV)
    end)

    local function updateDashboardSyncProgress()
        local getProg = rawget(_G, "TacoTipExtrasGetSyncProgress") --[[@as function?]]
        local prog = (type(getProg) == "function" and getProg() or nil) --[[@as table?]]
        if (type(prog) ~= "table") then
            lbSyncBar:Hide()
            return
        end
        ---@cast prog table
        if (not prog.status or prog.status == "idle") then
            lbSyncBar:Hide()
            return
        end
        local pct = tonumber(prog.percent) or 0
        if (pct < 0) then pct = 0 elseif (pct > 1) then pct = 1 end
        if (prog.status == "syncing" and pct <= 0) then
            pct = 0.08
        elseif (prog.status == "complete" or prog.status == "failed") then
            pct = 1
        end

        local msg = tostring(prog.message or "")
        local label
        if (prog.status == "complete") then
            if (lbSyncBar.SetStatusBarColor) then lbSyncBar:SetStatusBarColor(0.24, 0.78, 0.34, 0.85) end
            label = "Complete (100%)" .. (msg ~= "" and (" - " .. msg) or "")
            if (setSyncStatusText) then setSyncStatusText("|cff40e060✓ " .. label .. "|r") end
        elseif (prog.status == "failed") then
            if (lbSyncBar.SetStatusBarColor) then lbSyncBar:SetStatusBarColor(0.86, 0.24, 0.24, 0.85) end
            label = "Failed" .. (msg ~= "" and (" - " .. msg) or "")
            if (setSyncStatusText) then setSyncStatusText("|cfff55555✗ " .. label .. "|r") end
        else
            if (lbSyncBar.SetStatusBarColor) then lbSyncBar:SetStatusBarColor(0.66, 0.48, 0.86, 0.85) end
            label = string.format("Syncing (%d%%)%s", math.floor(pct * 100 + 0.5),
                msg ~= "" and (" - " .. msg) or "")
            if (setSyncStatusText) then setSyncStatusText("|cffcfa8ff" .. label .. "|r") end
        end

        lbSyncBar:SetValue(pct)
        lbSyncText:SetText(label)
        lbSyncBar:Show()
    end

    ---@param fromLiveSync boolean?
    local function refreshLeaderboardData(fromLiveSync)
        if (frame and type(frame.IsShown) == "function" and not frame:IsShown()) then
            return
        end
        if (lbContainer and type(lbContainer.IsShown) == "function" and not lbContainer:IsShown()) then
            return
        end
        if (fromLiveSync == true and lbSearch and type(lbSearch.HasFocus) == "function") then
            local okFoc, focused = pcall(lbSearch.HasFocus, lbSearch)
            if (okFoc and focused == true) then
                return
            end
        end
        local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
        if (not rankDB or type(rankDB.GetLeaderboard) ~= "function") then
            cachedLeaderboardList = {}
            viewBestGS = 1
            myListIndex = nil
            kpiCountVal:SetText("|cff8888880|r players tracked")
            kpiLeaderVal:SetText("|cff888888Database unavailable|r")
            kpiSelfVal:SetText("|cff888888Not ranked yet|r")
            updateRows()
            updateDashboardSyncProgress()
            return
        end

        local dbTab = (currentTab == "guild") and "all" or currentTab
        local rawList = rankDB.GetLeaderboard(nil, dbTab, currentClassFilter, "", nil) --[[@as table[]?]]
        -- GetLeaderboard returns RankDB's live cached GS-ordered list which
        -- BuildSortedIndices wipes in place; copy into a dashboard-owned
        -- array (reusing cachedLeaderboardList to avoid 42k-entry allocations).
        local prevLen = #cachedLeaderboardList
        local writeCount = 0
        local qLower = (type(searchQuery) == "string" and searchQuery ~= "") and string.lower(searchQuery) or nil
        if (type(rawList) == "table") then
            local pGuild = nil
            if (currentTab == "guild") then
                local apiGuild = rawget(_G, "GetGuildInfo") --[[@as function?]]
                if (type(apiGuild) == "function") then
                    local okG, gn = pcall(apiGuild, "player")
                    if (okG and type(gn) == "string" and not isSecretValue(gn) and gn ~= "") then
                        pGuild = string.lower(gn)
                    end
                end
            end
            if (currentTab ~= "guild" or pGuild) then
                for i = 1, #rawList do
                    local r = rawList[i]
                    if (type(r) == "table") then
                        local okGuild = (currentTab ~= "guild")
                            or (type(r.guild) == "string" and string.lower(r.guild) == pGuild)
                        if (okGuild) then
                            local okQuery = true
                            if (qLower) then
                                local rName = (type(r.name) == "string") and string.lower(r.name) or ""
                                local rGuild = (type(r.guild) == "string") and string.lower(r.guild) or ""
                                okQuery = (rName:find(qLower, 1, true) ~= nil)
                                    or (rGuild ~= "" and rGuild:find(qLower, 1, true) ~= nil)
                            end
                            if (okQuery) then
                                writeCount = writeCount + 1
                                cachedLeaderboardList[writeCount] = r
                            end
                        end
                    end
                end
            end
        end
        for i = writeCount + 1, prevLen do
            cachedLeaderboardList[i] = nil
        end
        local viewTotal = #cachedLeaderboardList
        -- GetLeaderboard's second return is the FILTERED count on filtered
        -- paths, so the KPI total needs an unfiltered call when filtered.
        local totalAll = viewTotal
        if (currentTab ~= "all" or currentClassFilter ~= "ALL" or searchQuery ~= "") then
            if (type(rankDB.GetEligibleRowCount) == "function") then
                local okCnt, eligCnt = pcall(rankDB.GetEligibleRowCount)
                if (okCnt and type(eligCnt) == "number") then
                    totalAll = eligCnt
                end
            else
                ---@type TacoTipValue?, integer?
                local _, unfilteredTotal = rankDB.GetLeaderboard(nil, "all", "ALL", "", nil)
                totalAll = tonumber(unfilteredTotal) or viewTotal
            end
        end

        viewBestGS = 1
        ---@type table?
        local topEntry = nil
        local myGUID = playerGUID()
        if (viewTotal > 0 and currentSort == "gs") then
            -- RankDB.GetLeaderboard returns entries sorted descending by GS:
            -- O(1) top lookup instead of scanning 42,000 entries.
            topEntry = cachedLeaderboardList[1]
            local topGS = tonumber(topEntry and topEntry.gs) or 0
            if (topGS > viewBestGS) then
                viewBestGS = topGS
            end
        else
            for idx = 1, viewTotal do
                local entry = cachedLeaderboardList[idx] --[[@as table]]
                local gsV = tonumber(entry.gs) or 0
                if (gsV > viewBestGS) then
                    viewBestGS = gsV
                end
                if (not topEntry or gsV > (tonumber(topEntry.gs) or 0)) then
                    topEntry = entry
                end
            end
        end

        if (currentSort ~= "gs" and viewTotal > 1) then
            ---@param a table
            ---@param b table
            ---@return boolean
            table.sort(cachedLeaderboardList, function(a, b)
                if (currentSort == "ilvl") then
                    local ai = tonumber(a.ilvl) or 0
                    local bi = tonumber(b.ilvl) or 0
                    if (ai ~= bi) then return ai > bi end
                elseif (currentSort == "level") then
                    local al = tonumber(a.level) or 0
                    local bl = tonumber(b.level) or 0
                    if (al ~= bl) then return al > bl end
                end
                return (tonumber(a.gs) or 0) > (tonumber(b.gs) or 0)
            end)
        end

        myListIndex = nil
        if (myGUID and viewTotal > 0) then
            -- O(1) fast-path via RankDB's cached rank lookup for unfiltered GS views.
            if (currentSort == "gs" and currentTab ~= "guild" and searchQuery == ""
                    and type(rankDB.GetPlayerRank) == "function") then
                ---@type boolean, integer?, integer?, integer?
                local okR, ov, fac, cls = pcall(rankDB.GetPlayerRank, myGUID)
                if (okR) then
                    ---@type number?
                    local cand = nil
                    if (currentClassFilter ~= "ALL") then
                        if (currentTab == "all") then cand = cls end
                    elseif (currentTab == "all") then
                        cand = ov
                    elseif (currentTab == "alliance" or currentTab == "horde") then
                        cand = fac
                    end
                    if (type(cand) == "number" and cachedLeaderboardList[cand]
                            and cachedLeaderboardList[cand].guid == myGUID) then
                        myListIndex = cand
                    end
                end
            end
            if (not myListIndex) then
                for idx = 1, viewTotal do
                    if (cachedLeaderboardList[idx].guid == myGUID) then
                        myListIndex = idx
                        break
                    end
                end
            end
        end

        -- Update KPI Strip
        if (viewTotal ~= totalAll) then
            kpiCountVal:SetText(string.format("|cffffd100%s|r shown · |cff9ba3ae%s total|r",
                lbFormatComma(viewTotal), lbFormatComma(totalAll)))
        else
            kpiCountVal:SetText(string.format("|cffffd100%s|r player(s) tracked", lbFormatComma(viewTotal)))
        end

        if (topEntry) then
            local tTok = lbClassTokenOf(topEntry)
            local tCr, tCg, tCb = lbClassColor(tTok)
            local tHex = lbHexColor(tCr, tCg, tCb)
            local tIlvl = tonumber(topEntry.ilvl) or 0
            local ilvlPart = tIlvl > 0 and string.format(" · %.1f", tIlvl) or ""
            kpiLeaderVal:SetText(string.format("|cff%s%s|r · |cffffd100%s|r GS%s",
                tHex, tostring(topEntry.name or "Unknown"), lbFormatComma(topEntry.gs or 0), ilvlPart))
        else
            kpiLeaderVal:SetText("|cff888888No leader recorded|r")
        end

        ---@type integer?, integer?, integer
        local ovRank, classRank, classRankTotal = nil, nil, totalAll
        if (myGUID and type(rankDB.GetPlayerRank) == "function") then
            ---@type boolean, integer?, integer?, integer?, integer?
            local okR, ov, _, cR, totR = pcall(rankDB.GetPlayerRank, myGUID)
            if (okR and type(ov) == "number" and ov > 0) then
                ovRank = ov
                classRank = tonumber(cR)
                classRankTotal = tonumber(totR) or totalAll
            end
        end
        if (ovRank) then
            local pct = math.max(1, math.floor((ovRank / math.max(1, classRankTotal)) * 100 + 0.5))
            local cPart = (classRank and classRank > 0) and (" · #" .. tostring(classRank) .. " Class") or ""
            kpiSelfVal:SetText(string.format("|cffb4e634#%s Overall|r%s |cff9ba3ae(Top %d%%)|r",
                lbFormatComma(ovRank), cPart, pct))
        elseif (myListIndex) then
            kpiSelfVal:SetText(string.format("|cffb4e634#%s in view|r", lbFormatComma(myListIndex)))
        else
            kpiSelfVal:SetText("|cff888888Not ranked yet|r")
        end

        updateRows()
        updateDashboardSyncProgress()
    end

    ---@param tabName string
    local function setTab(tabName)
        currentTab = tabName
        allBtn:SetFlatColors(tabName == "all" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            tabName == "all" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        allyBtn:SetFlatColors(tabName == "alliance" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            tabName == "alliance" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        hordeBtn:SetFlatColors(tabName == "horde" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            tabName == "horde" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        guildBtn:SetFlatColors(tabName == "guild" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            tabName == "guild" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        currentOffset = 0
        scrollBar:SetValue(0)
        refreshLeaderboardData()
    end

    ---@param sortKey string
    local function setSort(sortKey)
        currentSort = sortKey
        refreshSortColumnLabels()
        currentOffset = 0
        scrollBar:SetValue(0)
        refreshLeaderboardData()
    end

    sortGsBtn:SetScript("OnClick", function() setSort("gs") end)
    sortIlvlBtn:SetScript("OnClick", function() setSort("ilvl") end)
    sortLvlBtn:SetScript("OnClick", function() setSort("level") end)

    ---@param tok string?
    local function setClassFilter(tok)
        currentClassFilter = tok or "ALL"
        if (currentClassFilter == "ALL") then
            classFilterBtn.text:SetText("Class: All")
            classFilterBtn:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        else
            local cr, cg, cb = lbClassColor(currentClassFilter)
            classFilterBtn.text:SetText("|cff" .. lbHexColor(cr, cg, cb) .. lbClassDisplay(currentClassFilter) .. "|r")
            classFilterBtn:SetFlatColors(DASH_THEME.cardActiveBg, DASH_THEME.borderGold)
        end
        currentOffset = 0
        scrollBar:SetValue(0)
        refreshLeaderboardData()
    end

    classFilterBtn:SetScript("OnMouseDown", ---@param self Button
        function(self)
            if (type(openFlatPickerMenu) ~= "function") then
                setClassFilter("ALL")
                return
            end
            local choices = {
                { value = "ALL", text = "All Classes" },
            }
            for _, def in ipairs(DASH_LB_CLASSES) do
                local cr, cg, cb = lbClassColor(def.token)
                choices[#choices + 1] = {
                    value = def.token,
                    text = "|cff" .. lbHexColor(cr, cg, cb) .. lbClassDisplay(def.token) .. "|r",
                }
            end
            ---@param val TacoTipValue?
            local function onClassFilterSelect(val)
                setClassFilter(val --[[@as string?]])
            end
            openFlatPickerMenu(self, choices, currentClassFilter, onClassFilterSelect)
        end)

    allBtn:SetScript("OnMouseDown", function() setTab("all") end)
    allyBtn:SetScript("OnMouseDown", function() setTab("alliance") end)
    hordeBtn:SetScript("OnMouseDown", function() setTab("horde") end)
    guildBtn:SetScript("OnMouseDown", function() setTab("guild") end)

    do
        local lbSearchSeq = 0
        ---@param self EditBox
        local function onLbSearchChanged(self)
            local q = self:GetText() or ""
            if (q == "") then
                lbSearchPlaceholder:Show()
                lbSearchClearBtn:Hide()
            else
                lbSearchPlaceholder:Hide()
                lbSearchClearBtn:Show()
            end
            searchQuery = q
            currentOffset = 0
            scrollBar:SetValue(0)
            lbSearchSeq = lbSearchSeq + 1
            local seq = lbSearchSeq
            local timerAfter = _G.C_Timer and _G.C_Timer.After
            if (q == "" or type(timerAfter) ~= "function") then
                refreshLeaderboardData()
            else
                pcall(timerAfter, 0.12, function()
                    if (seq == lbSearchSeq) then
                        refreshLeaderboardData()
                    end
                end)
            end
        end
        lbSearch:SetScript("OnTextChanged", onLbSearchChanged)
    end

    syncQuickBtn:SetScript("OnMouseDown", function()
        local syncNow = rawget(_G, "TacoTipExtrasSyncNow") --[[@as function?]]
        if (type(syncNow) == "function") then
            pcall(syncNow, true)
        elseif (type(_G.SlashCmdList) == "table" and type(_G.SlashCmdList.TTGSSYNC) == "function") then
            pcall(_G.SlashCmdList.TTGSSYNC, "")
        end
        updateDashboardSyncProgress()
    end)

    popupBtn:SetScript("OnMouseDown", function()
        local toggle = rawget(_G, "TacoTipExtrasToggleLeaderboard") --[[@as function?]]
        if (type(toggle) == "function") then
            pcall(toggle)
        elseif (type(_G.SlashCmdList) == "table" and type(_G.SlashCmdList.TACOTIPEXTRAS) == "function") then
            pcall(_G.SlashCmdList.TACOTIPEXTRAS, "ranks")
        end
    end)

    if (frame) then
        frame.RefreshEmbeddedLeaderboard = refreshLeaderboardData
    end
    rawset(_G, "TacoTip_RefreshExtrasSyncProgress", function()
        updateDashboardSyncProgress()
    end)
    rawset(_G, "TacoTip_RefreshExtrasLeaderboardUI", function()
        refreshLeaderboardData(true)
    end)
    rawset(_G, "TacoTip_IsExtrasLeaderboardVisible", function()
        return frame and type(frame.IsShown) == "function" and frame:IsShown() == true
            and lbContainer and type(lbContainer.IsShown) == "function" and lbContainer:IsShown() == true
    end)

    return lbContainer, updateDashboardSyncProgress
end

---@param n number?
---@return string
local function dashFmtComma(n)
    local num = math.floor((tonumber(n) or 0) + 0.5)
    local s = tostring(num)
    -- The sign counts toward #s, so a negative shifted the first group by
    -- one (-123456 became -,123,456). Group the digits unsigned, then
    -- re-attach the sign.
    local prefix = ""
    if (s:sub(1, 1) == "-") then
        prefix = "-"
        s = s:sub(2)
    end
    local pos = #s % 3
    if (pos == 0) then pos = 3 end
    local parts = { s:sub(1, pos) }
    for i = pos + 1, #s, 3 do
        parts[#parts + 1] = s:sub(i, i + 2)
    end
    return prefix .. table.concat(parts, ",")
end

---@param tok string?
---@return number, number, number
local function dashClassColor(tok)
    local r, g, b = 0.78, 0.80, 0.85
    if (tok and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[tok]) then
        local c = _G.RAID_CLASS_COLORS[tok] --[[@as { r: number?, g: number?, b: number? }]]
        r, g, b = c.r or r, c.g or g, c.b or b
    end
    return r, g, b
end

---@param r number?
---@param g number?
---@param b number?
---@return string
local function dashHexColor(r, g, b)
    return string.format("%02x%02x%02x",
        math.floor((r or 1) * 255 + 0.5),
        math.floor((g or 1) * 255 + 0.5),
        math.floor((b or 1) * 255 + 0.5))
end

---@param gs number?
---@return number, number, number
local function dashGsColor(gs)
    local gsGlobal = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
    local gsNum = tonumber(gs) or 0
    if (gsGlobal and type(gsGlobal.GetQuality) == "function" and gsNum > 0) then
        local ok, r, g, b = pcall(gsGlobal.GetQuality, gsGlobal, gsNum)
        if (ok and type(r) == "number" and type(g) == "number" and type(b) == "number") then
            return r, g, b
        end
    end
    return 0.65, 0.68, 0.74
end

---@param fn (fun(unit: string): TacoTipValue?)?
---@param unit string?
---@return string?
local function dashSafeUnitString(fn, unit)
    if (type(fn) ~= "function" or type(unit) ~= "string" or isSecretValue(unit)) then return nil end
    local ok, val = pcall(fn, unit) ---@type boolean, TacoTipValue?
    if (ok and type(val) == "string" and not isSecretValue(val) and val ~= "") then
        return val
    end
    return nil
end

---@param fn (fun(unit: string): TacoTipValue?)?
---@param unit string?
---@return boolean?
local function dashSafeUnitBool(fn, unit)
    if (type(fn) ~= "function" or type(unit) ~= "string" or isSecretValue(unit)) then return nil end
    local ok, val = pcall(fn, unit) ---@type boolean, TacoTipValue?
    if (ok and type(val) == "boolean" and not isSecretValue(val)) then
        return val
    end
    return nil
end

---@param unit string?
---@return string?
local function dashSafeGuildName(unit)
    local getGuild = rawget(_G, "GetGuildInfo") --[[@as function?]]
    if (type(getGuild) ~= "function" or type(unit) ~= "string" or isSecretValue(unit)) then
        return nil
    end
    local ok, gName = pcall(getGuild, unit)
    if (ok and type(gName) == "string" and not isSecretValue(gName) and gName ~= "") then
        return gName
    end
    return nil
end

local DASH_ARMOR_BY_CLASS = {
    MAGE = "Cloth",
    PRIEST = "Cloth",
    WARLOCK = "Cloth",
    ROGUE = "Leather",
    DRUID = "Leather",
    MONK = "Leather",
    DEMONHUNTER = "Leather",
    HUNTER = "Mail",
    SHAMAN = "Mail",
    EVOKER = "Mail",
    WARRIOR = "Plate",
    PALADIN = "Plate",
    DEATHKNIGHT = "Plate",
}

---@param items table<integer, string?>?
---@return string?, string?
local function dashSummarizeTierSets(items)
    if (type(items) ~= "table") then
        return nil, nil
    end
    local cItem = rawget(_G, "C_Item") --[[@as table?]]
    local getInfo = ((type(cItem) == "table" and type(cItem.GetItemInfo) == "function" and cItem.GetItemInfo)
        or rawget(_G, "GetItemInfo")) --[[@as function?]]
    local getSetInfo = ((type(cItem) == "table" and type(cItem.GetItemSetInfo) == "function" and cItem.GetItemSetInfo)
        or rawget(_G, "GetItemSetInfo")) --[[@as function?]]
    if (type(getInfo) ~= "function") then
        return nil, nil
    end
    ---@type table<integer, integer>
    local counts = {}
    for slot = 1, 18 do
        if (slot ~= 4) then
            local link = items[slot]
            if (type(link) == "string" and not isSecretValue(link) and link ~= "") then
                ---@type boolean, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, integer?
                local okI, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, setID = pcall(getInfo, link)
                local setNum = (okI and type(setID) == "number" and not isSecretValue(setID)) and tonumber(setID) or nil
                if (setNum and setNum > 0) then
                    counts[setNum] = (counts[setNum] or 0) + 1
                end
            end
        end
    end
    local shortParts, tipParts = {}, {}
    for setID, count in pairs(counts) do
        if (count >= 2) then
            shortParts[#shortParts + 1] = string.format("%dpc", count)
            ---@type string?
            local setName = nil
            if (type(getSetInfo) == "function") then
                local okS, sName = pcall(getSetInfo, setID)
                if (okS and type(sName) == "string" and not isSecretValue(sName) and sName ~= "") then
                    setName = sName
                end
            end
            tipParts[#tipParts + 1] = setName and string.format("%dpc %s", count, setName) or
                string.format("%dpc Set #%d", count, setID)
        end
    end
    if (#shortParts == 0) then
        return nil, nil
    end
    table.sort(shortParts)
    table.sort(tipParts)
    return table.concat(shortParts, "+"), table.concat(tipParts, ", ")
end

---@return boolean
local function dashCanReadUnitAuras()
    if (type(_G.InCombatLockdown) == "function") then
        local okC, combat = pcall(_G.InCombatLockdown)
        if (okC and combat == true) then return false end
    end
    local cRA = rawget(_G, "C_RestrictedActions") --[[@as table?]]
    local enumRA = rawget(_G, "Enum") --[[@as table?]]
    local rType = (type(enumRA) == "table" and enumRA.AddOnRestrictionType or nil) --[[@as table?]]
    if (type(cRA) == "table" and type(cRA.IsAddOnRestrictionActive) == "function" and type(rType) == "table") then
        for _, kind in ipairs({ rType.Combat, rType.Encounter, rType.ChallengeMode, rType.PvPMatch, rType.Map } --[[@as integer[] ]]) do
            if (kind ~= nil) then
                local okR, active = pcall(cRA.IsAddOnRestrictionActive, kind)
                if (okR and active == true) then return false end
            end
        end
    end
    return true
end

local DASH_FLASK_SPELL_IDS = {
    -- Classic Era / Forever
    [17624] = true,
    [17626] = true,
    [17627] = true,
    [17628] = true,
    [17629] = true,
    -- TBC
    [28518] = true,
    [28519] = true,
    [28520] = true,
    [28521] = true,
    [28540] = true,
    [42735] = true,
    -- WotLK
    [53755] = true,
    [53758] = true,
    [53760] = true,
    [54212] = true,
    [62380] = true,
    -- Retail / Modern
    [370652] = true,
    [371339] = true,
    [373257] = true,
    [374000] = true,
    [432021] = true,
    [431971] = true,
    [431972] = true,
    [431973] = true,
    [431974] = true,
}

local DASH_FOOD_ICON_IDS = {
    [136000] = true, [134062] = true, [133943] = true, [133971] = true, [134029] = true,
}

---@type boolean
local cachedWellFedResolved = false
---@type string?
local cachedWellFedName = nil
---@return string?
local function dashGetLocalizedWellFedName()
    if (cachedWellFedResolved) then
        return cachedWellFedName
    end
    ---@type string?
    local name = nil ---@type string?
    local cSpell = rawget(_G, "C_Spell") --[[@as table?]]
    local getSpell = rawget(_G, "GetSpellInfo") --[[@as function?]]
    if (type(cSpell) == "table" and type(cSpell.GetSpellInfo) == "function") then
        local okS, info = pcall(cSpell.GetSpellInfo, 19705)
        if (okS and type(info) == "table" and not isSecretValue(info.name) and type(info.name) == "string") then
            name = info.name --[[@as string]]
        end
    elseif (type(getSpell) == "function") then
        local okS, sName = pcall(getSpell, 19705)
        if (okS and not isSecretValue(sName) and type(sName) == "string") then
            name = sName --[[@as string]]
        end
    end
    if (name ~= nil and name ~= "") then
        cachedWellFedName = name:lower()
        cachedWellFedResolved = true
    end
    return cachedWellFedName
end

---@param unit string?
---@return boolean?, boolean?
local function dashScanUnitConsumables(unit)
    if (type(unit) ~= "string" or isSecretValue(unit) or not dashCanReadUnitAuras()) then
        return nil, nil
    end
    local hasFood, hasFlask = false, false
    local wellFedLocal = dashGetLocalizedWellFedName()
    local cAuras = rawget(_G, "C_UnitAuras") --[[@as table?]]
    local getBuff = (type(cAuras) == "table" and type(cAuras.GetBuffDataByIndex) == "function" and cAuras.GetBuffDataByIndex) --[[@as function?]]
    local legacyBuff = rawget(_G, "UnitBuff") --[[@as function?]]
    local canAccess = rawget(_G, "canaccesstable") --[[@as function?]]
    for idx = 1, 40 do
        ---@type string?
        local auraName = nil
        ---@type number?
        local auraIcon = nil
        ---@type number?
        local auraSpellId = nil
        if (getBuff) then
            local okB, aura = pcall(getBuff, unit, idx)
            if (not okB or type(aura) ~= "table") then
                break
            end
            local readable = true
            if (type(canAccess) == "function") then
                local okAcc, canAcc = pcall(canAccess, aura)
                if (not okAcc or canAcc ~= true) then
                    readable = false
                end
            end
            if (readable) then
                if (not isSecretValue(aura.name) and type(aura.name) == "string") then
                    auraName = aura.name --[[@as string]]
                end
                if (not isSecretValue(aura.icon) and type(aura.icon) == "number") then
                    auraIcon = aura.icon --[[@as number]]
                end
                if (not isSecretValue(aura.spellId) and type(aura.spellId) == "number") then
                    auraSpellId = aura.spellId --[[@as number]]
                end
            end
        elseif (type(legacyBuff) == "function") then
            ---@type boolean, string?, number|string?, any, any, any, any, any, any, any, integer?
            local okB, name, icon, _, _, _, _, _, _, _, spellId = pcall(legacyBuff, unit, idx)
            if (not okB or type(name) ~= "string") then
                break
            end
            if (not isSecretValue(name)) then auraName = name end
            if (not isSecretValue(icon) and type(icon) == "number") then auraIcon = icon end
            if (not isSecretValue(spellId) and type(spellId) == "number") then auraSpellId = spellId end
        else
            break
        end
        if (auraSpellId and DASH_FLASK_SPELL_IDS[auraSpellId]) then
            hasFlask = true
        end
        if (auraIcon and DASH_FOOD_ICON_IDS[auraIcon]) then
            hasFood = true
        end
        if (auraName) then
            local low = auraName:lower()
            if (not hasFood and (low:find("well fed", 1, true) or low:find("food", 1, true)
                    or (wellFedLocal and low:find(wellFedLocal, 1, true)))) then
                hasFood = true
            end
            if (not hasFlask and (low:find("flask", 1, true) or low:find("elixir", 1, true))) then
                hasFlask = true
            end
        end
        if (hasFood and hasFlask) then
            break
        end
    end
    return hasFood, hasFlask
end

local DASH_PURE_DPS_CLASSES = {
    MAGE = true, ROGUE = true, HUNTER = true, WARLOCK = true,
}

---@param assignedRole string?
---@param raidRole string?
---@param classToken string?
---@param specText string?
---@return string, boolean
local function dashInferRaidRole(assignedRole, raidRole, classToken, specText)
    if (assignedRole == "TANK" or assignedRole == "HEALER" or assignedRole == "DAMAGER") then
        return assignedRole, false
    end
    if (raidRole == "MAINTANK") then
        return "TANK", true
    end
    if (classToken and DASH_PURE_DPS_CLASSES[classToken]) then
        return "DAMAGER", true
    end
    if (type(specText) == "string" and specText ~= "") then
        local low = specText:lower()
        if (low:find("prot", 1, true) or low:find("blood", 1, true)
                or low:find("guardian", 1, true) or low:find("brewmaster", 1, true)
                or low:find("vengeance", 1, true) or low:find("tank", 1, true)
                or low:find("feral combat", 1, true)) then
            return "TANK", true
        end
        if (low:find("holy", 1, true) or low:find("resto", 1, true)
                or low:find("disc", 1, true) or low:find("mistweaver", 1, true)
                or low:find("preservation", 1, true) or low:find("heal", 1, true)) then
            return "HEALER", true
        end
        if (low:find("[", 1, true)) then
            return "DAMAGER", true
        end
    end
    return "NONE", false
end

---@param members table[]
---@return string, string
local function dashComputeRaidUtilitySummary(members)
    local has = {}
    for i = 1, #members do
        local tok = (members[i] and members[i].classToken) --[[@as string?]]
        if (tok) then has[tok] = true end
    end
    local tags = {
        { label = "Fort",  ok = has.PRIEST == true },
        { label = "Int",   ok = has.MAGE == true },
        { label = "MotW",  ok = has.DRUID == true },
        { label = "Bless", ok = has.PALADIN == true },
        { label = "Lust",  ok = (has.SHAMAN == true or has.MAGE == true or has.EVOKER == true) },
        { label = "Shout", ok = has.WARRIOR == true },
        { label = "HS",    ok = has.WARLOCK == true },
    }
    local colored, plainMissing = {}, {}
    for i = 1, #tags do
        local t = tags[i]
        if (t.ok) then
            colored[#colored + 1] = "|cffb4e634" .. t.label .. "|r"
        else
            colored[#colored + 1] = "|cff666c78" .. t.label .. "|r"
            plainMissing[#plainMissing + 1] = t.label
        end
    end
    return table.concat(colored, " "), #plainMissing > 0 and table.concat(plainMissing, ", ") or "None"
end

---@param targetName string?
---@return boolean
local function dashOpenWhisper(targetName)
    if (type(targetName) ~= "string" or isSecretValue(targetName) or targetName == "") then
        return false
    end
    if (type(_G.InCombatLockdown) == "function") then
        local okC, combat = pcall(_G.InCombatLockdown)
        if (okC and combat == true) then
            return false
        end
    end
    local cfu = rawget(_G, "ChatFrameUtil") --[[@as table?]]
    if (type(cfu) == "table" and type(cfu.SendTell) == "function") then
        return pcall(cfu.SendTell, targetName)
    end
    local sendTell = rawget(_G, "ChatFrame_SendTell") --[[@as function?]]
    if (type(sendTell) == "function") then
        return pcall(sendTell, targetName)
    end
    return false
end

---@param guid string?
---@param items table?
---@param memberName string?
---@param memberClass string?
---@return number gs, number ilvl, number peakGs, number? comp, string? ench, string? gems, number? potGs
local function dashHydrateGuidScore(guid, items, memberName, memberClass)
    local gs, ilvl, peakGs = 0, 0, 0 ---@type number, number, number
    local comp, ench, gems, potGs = nil, nil, nil, nil ---@type number?, string?, string?, number?
    local hasGuid = (type(guid) == "string" and not isSecretValue(guid) and guid ~= "")
    local cleanName = (type(memberName) == "string" and not isSecretValue(memberName) and memberName ~= "")
        and memberName or nil
    local cleanClass = (type(memberClass) == "string" and not isSecretValue(memberClass) and memberClass ~= "")
        and memberClass or nil
    if (not hasGuid and not cleanName) then
        return gs, ilvl, peakGs, comp, ench, gems, potGs
    end
    local effectiveItems = items
    if (hasGuid and type(effectiveItems) ~= "table"
            and type(TacoTipConfig) == "table" and type(TacoTipConfig.recentCache) == "table") then
        local rc = TacoTipConfig.recentCache[guid --[[@as string]]] --[[@as table?]]
        if (type(rc) == "table") then
            if (type(rc.i) == "table") then
                effectiveItems = rc.i --[[@as table]]
            elseif (type(rc.items) == "table") then
                effectiveItems = rc.items --[[@as table]]
            end
        end
    end
    if (hasGuid and TT.getGearScoreMemo) then
        local mGs, mIlvl = TT.getGearScoreMemo(guid, effectiveItems)
        if (type(mGs) == "number" and not isSecretValue(mGs) and mGs > 0) then
            gs = math.floor(mGs + 0.5)
            local mIlvlNum = (not isSecretValue(mIlvl)) and tonumber(mIlvl) or nil
            if (mIlvlNum and mIlvlNum > 0) then
                ilvl = mIlvlNum
            end
        end
    end
    local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
    local extrasRec = nil ---@type table?
    if (hasGuid and type(rankDB) == "table" and type(rankDB.GetRecord) == "function") then
        local okR, rec = pcall(rankDB.GetRecord, guid)
        if (okR and type(rec) == "table") then
            extrasRec = rec --[[@as table]]
        end
    end
    local extrasHasScore = (type(extrasRec) == "table" and (tonumber(extrasRec.gs) or 0) > 0)
    local extrasNameChecked = false
    local extrasNameRec = nil ---@type table?
    if (not extrasHasScore and cleanName and type(rankDB) == "table" and type(rankDB.FindRecordByName) == "function") then
        extrasNameChecked = true
        local okN, recN = pcall(rankDB.FindRecordByName, cleanName, cleanClass)
        if (okN and type(recN) == "table") then
            extrasNameRec = recN --[[@as table]]
        end
    end
    if (hasGuid and gs == 0) then
        local myGuid = playerGUID()
        local isSelfGuid = (myGuid ~= nil and guid == myGuid)
        if (isSelfGuid or type(effectiveItems) == "table") then
            local gsEngine = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
            if (gsEngine and type(gsEngine.GetScore) == "function") then
                local liveArg = (isSelfGuid and "player" or guid) --[[@as string]]
                local okS, sVal, iVal = pcall(gsEngine.GetScore, gsEngine, liveArg)
                if (okS and type(sVal) == "number" and not isSecretValue(sVal) and sVal > 0) then
                    gs = math.floor(sVal + 0.5)
                    local iNum = (not isSecretValue(iVal)) and tonumber(iVal) or nil
                    if (ilvl == 0 and iNum and iNum > 0) then
                        ilvl = iNum
                    end
                    if (type(effectiveItems) == "table" and TT.setGearScoreMemo) then
                        TT.setGearScoreMemo(guid, effectiveItems, sVal, iNum or 0)
                    end
                end
            end
        end
    end
    if (extrasRec) then
        local rPeaks = extrasRec --[[@as table]]
        if (gs == 0) then
            local rGs = tonumber(rPeaks.gs)
            if (rGs and rGs > 0) then gs = math.floor(rGs + 0.5) end
        end
        local rIlvl = tonumber(rPeaks.ilvl)
        if (ilvl == 0 and rIlvl and rIlvl > 0) then ilvl = rIlvl end
        local rPeak = tonumber(rPeaks.peakGs)
        if (rPeak and rPeak > 0) then peakGs = math.floor(rPeak + 0.5) end
        local rPot = tonumber(rPeaks.potGs)
        if (rPot and rPot > 0) then potGs = math.floor(rPot + 0.5) end
        local rComp = tonumber(rPeaks.comp)
        if (rComp) then comp = math.floor(rComp + 0.5) end
        if (type(rPeaks.ench) == "string") then ench = rPeaks.ench --[[@as string]] end
        if (type(rPeaks.gems) == "string") then gems = rPeaks.gems --[[@as string]] end
    end
    if (extrasNameRec) then
        local rPeaks = extrasNameRec --[[@as table]]
        if (gs == 0) then
            local rGs = tonumber(rPeaks.gs)
            if (rGs and rGs > 0) then gs = math.floor(rGs + 0.5) end
        end
        local rIlvl = tonumber(rPeaks.ilvl)
        if (ilvl == 0 and rIlvl and rIlvl > 0) then ilvl = rIlvl end
        if (peakGs == 0) then
            local rPeak = tonumber(rPeaks.peakGs)
            if (rPeak and rPeak > 0) then peakGs = math.floor(rPeak + 0.5) end
        end
        if (not potGs) then
            local rPot = tonumber(rPeaks.potGs)
            if (rPot and rPot > 0) then potGs = math.floor(rPot + 0.5) end
        end
        if (not comp) then
            local rComp = tonumber(rPeaks.comp)
            if (rComp) then comp = math.floor(rComp + 0.5) end
        end
        if (not ench and type(rPeaks.ench) == "string") then ench = rPeaks.ench --[[@as string]] end
        if (not gems and type(rPeaks.gems) == "string") then gems = rPeaks.gems --[[@as string]] end
    end
    local syncYielded = (type(TT.SyncDB) == "table"
        and type(TT.SyncDB.IsYieldedToExtras) == "function"
        and TT.SyncDB.IsYieldedToExtras() == true)
    if (hasGuid and gs == 0 and not syncYielded
            and type(TT.SyncDB) == "table" and type(TT.SyncDB.GetRecord) == "function") then
        local okS, sRec = pcall(TT.SyncDB.GetRecord, guid)
        if (okS and type(sRec) == "table") then
            local sGs = tonumber(sRec.gs)
            if (sGs and sGs > 0) then
                gs = math.floor(sGs + 0.5)
                local sIlvl = tonumber(sRec.ilvl)
                if (ilvl == 0 and sIlvl and sIlvl > 0) then ilvl = sIlvl end
            end
        end
    end
    if (gs == 0 and cleanName and not (extrasNameChecked and syncYielded)
            and type(TT.SyncDB) == "table" and type(TT.SyncDB.FindRecordByName) == "function") then
        local okSN, sRecN = pcall(TT.SyncDB.FindRecordByName, cleanName, cleanClass)
        if (okSN and type(sRecN) == "table") then
            local sGs = tonumber(sRecN.gs)
            if (sGs and sGs > 0) then
                gs = math.floor(sGs + 0.5)
                local sIlvl = tonumber(sRecN.ilvl)
                if (ilvl == 0 and sIlvl and sIlvl > 0) then ilvl = sIlvl end
            end
        end
    end
    return gs, ilvl, peakGs, comp, ench, gems, potGs
end

---@return boolean
local function dashIsForeverRegionalNames()
    local regFn = rawget(_G, "RegionalUniqueNamesEnabled") --[[@as function?]]
    if (type(regFn) == "function") then
        local okR, res = pcall(regFn)
        if (okR and not isSecretValue(res)) then
            return res == true
        end
    end
    return false
end

---@param rawName string?
---@param localRealm string?
---@param isForeverNames boolean?
---@return string, string?, string?
local function dashFormatMemberName(rawName, localRealm, isForeverNames)
    if (type(rawName) ~= "string" or isSecretValue(rawName) or rawName == "") then
        return "Unknown", nil, nil
    end
    local cleaned = rawName:gsub("%s*%-%s*", "-")
    local left, right = cleaned:match("^(.-)%-(.-)$")
    if (left and left ~= "") then
        if (isForeverNames) then
            -- WoW Forever (Camelot): characters have 2 names then optional realm:
            -- "FirstName Surname", "FirstName-Surname", "FirstName Surname-RealmName",
            -- or "FirstName-Surname-RealmName". Never strip a surname after "-".
            local consts = rawget(_G, "Constants") --[[@as table?]]
            local sepTbl = (type(consts) == "table" and consts.CharacterNameSeparatorConsts or nil) --[[@as table?]]
            local sep = (type(sepTbl) == "table" and type(sepTbl.CHARACTERNAME_SURNAME_SEPARATOR) == "string"
                and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR ~= "") and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR or " "
            local f1, f2, fRealm = cleaned:match("^([^%-]+)%-([^%-]+)%-(.+)$")
            if (f1 and f2 and fRealm and fRealm ~= "") then
                local full = f1 .. sep .. f2
                return full, fRealm, full
            end
            if (left:find("%s")) then
                return left, right, left
            end
            if (right and right ~= "") then
                if (localRealm and localRealm ~= ""
                        and right:gsub("%s+", ""):lower() == localRealm:gsub("%s+", ""):lower()) then
                    return left, right, left
                end
                local full = left .. sep .. right
                return full, nil, full
            end
            return left, nil, left
        end
        if (right and right ~= "" and localRealm and localRealm ~= ""
                and right:gsub("%s+", ""):lower() == localRealm:gsub("%s+", ""):lower()) then
            return left, right, cleaned
        end
        return cleaned, right, cleaned
    end
    return cleaned, nil, cleaned
end

---@param frame Frame?
---@param popupRef { frame: Frame? }
---@param titleText string?
---@param summaryLines string[]
local function dashShowCopySummaryModal(frame, popupRef, titleText, summaryLines)
    local summaryText = table.concat(summaryLines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local p = popupRef.frame
    if (not p) then
        p = CreateFrame("Frame", nil, frame)
        p:SetSize(540, 340)
        p:SetPoint("CENTER", frame, "CENTER", 0, 0)
        p:SetFrameStrata("DIALOG")
        p:SetFrameLevel(((frame and frame.GetFrameLevel and frame:GetFrameLevel()) or 10) + 20)
        paintFlatBox(p, DASH_THEME.windowBg, DASH_THEME.borderAccent)
        p:EnableMouse(true)
        local pt = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        pt:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -12)
        p.title = pt
        local closeP = createFlatActionCard(p, 56, 22, "Close", "plain", function() p:Hide() end)
        closeP:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -10)
        local sf = CreateFrame("ScrollFrame", nil, p)
        sf:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -40)
        sf:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -14, 14)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(true)
        eb:SetWidth(496)
        if (eb.SetMaxLetters) then eb:SetMaxLetters(0) end
        eb:SetFontObject("GameFontHighlightSmall")
        eb:SetScript("OnEscapePressed", function() p:Hide() end)
        sf:SetScrollChild(eb)
        sf:EnableMouseWheel(true)
        ---@param self ScrollFrame
        ---@param delta number
        local function onCopyModalWheel(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxV = self:GetVerticalScrollRange() or 0
            self:SetVerticalScroll(math.max(0, math.min(maxV, cur - delta * 24)))
        end
        sf:SetScript("OnMouseWheel", onCopyModalWheel)
        if (frame and type(frame.HookScript) == "function") then
            pcall(frame.HookScript, frame, "OnHide", function()
                if (p and p.Hide) then p:Hide() end
            end)
        end
        p.eb = eb
        p.sf = sf
        popupRef.frame = p
    end
    p.title:SetText(titleText or "|cffa8ff28Summary (Press Ctrl+C to Copy)|r")
    if (p.eb and p.eb.SetHeight) then
        p.eb:SetHeight(math.max(280, #summaryLines * 15))
    end
    p.eb:SetText(summaryText)
    if (p.sf and p.sf.SetVerticalScroll) then
        p.sf:SetVerticalScroll(0)
    end
    p:Show()
    p.eb:HighlightText()
    p.eb:SetFocus()
end

---@class TacoTipSortHeaderBtn : Button
---@field fs FontString
---@field baseLabel string
---@field sortKey string

---@param parent Frame
---@param frame Frame?
---@param cardWidth number
---@return Frame
local function buildRaidAuditPanel(parent, frame, cardWidth)
    local auditContainer = CreateFrame("Frame", nil, parent)
    auditContainer:SetSize(cardWidth, 492)
    auditContainer:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    paintFlatBox(auditContainer, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3, NONE = 4 }
    local ROLE_LABELS = {
        TANK = "|cff59f0dcTANK|r",
        HEALER = "|cff2ecc71HEAL|r",
        DAMAGER = "|cffff6b6bDPS|r",
        NONE = "|cff888888-- |r",
    }
    local ROLE_PLAIN = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS", NONE = "None" }

    local st = {
        filter = "ALL",
        sort = "role",
        asc = true,
        offset = 0,
        visible = 12,
        roster = {},
        popup = {},
        armorSummary = "",
    }

    -- 4-Card KPI Summary Strip (y = -8)
    local kpiW = math.floor((cardWidth - 38) / 4)
    local kpiH = 42
    ---@param idx integer
    ---@param titleStr string
    ---@param accentCol number[]?
    ---@return FontString
    local function makeKpiCard(idx, titleStr, accentCol)
        local c = CreateFrame("Frame", nil, auditContainer)
        c:SetSize(kpiW, kpiH)
        c:SetPoint("TOPLEFT", auditContainer, "TOPLEFT", 10 + (idx - 1) * (kpiW + 6), -8)
        paintFlatBox(c, DASH_THEME.cardBg, accentCol or DASH_THEME.borderSubtle)
        local t = c:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        t:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -5)
        t:SetText(titleStr)
        local v = c:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        v:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
        v:SetPoint("RIGHT", c, "RIGHT", -6, 0)
        v:SetJustifyH("LEFT")
        v:SetText("|cff888888--|r")
        return v
    end

    local kpiRosterVal = makeKpiCard(1, "ROSTER COMPOSITION", DASH_THEME.borderSubtle)
    local kpiAvgGsVal = makeKpiCard(2, "AVERAGE GEARSCORE", DASH_THEME.borderGold)
    local kpiAvgIlvlVal = makeKpiCard(3, "AVERAGE ITEM LEVEL", DASH_THEME.borderSubtle)
    local kpiReadyVal = makeKpiCard(4, "INSPECT & AUDIT", DASH_THEME.borderEmerald)

    -- Toolbar (y = -58)
    local roleAllBtn = createFlatActionCard(auditContainer, 44, 24, "All", "gold")
    roleAllBtn:SetPoint("TOPLEFT", auditContainer, "TOPLEFT", 10, -58)

    local roleTankBtn = createFlatActionCard(auditContainer, 50, 24, "Tank", "plain")
    roleTankBtn:SetPoint("LEFT", roleAllBtn, "RIGHT", 4, 0)

    local roleHealBtn = createFlatActionCard(auditContainer, 56, 24, "Healer", "plain")
    roleHealBtn:SetPoint("LEFT", roleTankBtn, "RIGHT", 4, 0)

    local roleDpsBtn = createFlatActionCard(auditContainer, 44, 24, "DPS", "plain")
    roleDpsBtn:SetPoint("LEFT", roleHealBtn, "RIGHT", 4, 0)

    local roleAuditBtn = createFlatActionCard(auditContainer, 82, 24, "Needs Audit", "plain", nil,
        "Filter Needs Audit", "Show members missing GearScore, missing enhancements, or below 100% completion.")
    roleAuditBtn:SetPoint("LEFT", roleDpsBtn, "RIGHT", 4, 0)

    local refreshBtn = createFlatActionCard(auditContainer, 68, 24, "Refresh", "plain", nil,
        "Refresh Raid Audit", "Re-scan group roster and cached inspect scores.")
    refreshBtn:SetPoint("TOPRIGHT", auditContainer, "TOPRIGHT", -10, -58)

    local copyBtn = createFlatActionCard(auditContainer, 108, 24, "Copy Summary", "gold", nil,
        "Copy Discord / Markdown Summary", "Generate a formatted raid readiness report ready to paste into Discord.")
    copyBtn:SetPoint("RIGHT", refreshBtn, "LEFT", -6, 0)

    local inspectMissingBtn = createFlatActionCard(auditContainer, 118, 24, "Inspect Missing", "emerald", nil,
        "Inspect Uncached Members", "Queue safe paced inspects for in-range group members missing GearScore data.")
    inspectMissingBtn:SetPoint("RIGHT", copyBtn, "LEFT", -6, 0)

    -- Solo notice banner (shown when not in party/raid)
    local soloHint = auditContainer:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    soloHint:SetPoint("LEFT", roleAuditBtn, "RIGHT", 10, 0)
    soloHint:SetPoint("RIGHT", inspectMissingBtn, "LEFT", -8, 0)
    soloHint:SetJustifyH("LEFT")
    if (soloHint.SetWordWrap) then soloHint:SetWordWrap(false) end
    soloHint:SetText("")

    local emptyMsg = auditContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    emptyMsg:SetPoint("CENTER", auditContainer, "CENTER", -8, -44)
    emptyMsg:SetText("")
    emptyMsg:Hide()

    -- Column Headers (y = -90)
    local hdrBar = CreateFrame("Frame", nil, auditContainer)
    hdrBar:SetSize(cardWidth - 20, 22)
    hdrBar:SetPoint("TOPLEFT", auditContainer, "TOPLEFT", 10, -90)
    paintFlatBox(hdrBar, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

    ---@param x number
    ---@param w number
    ---@param justify string
    ---@param labelText string
    ---@param sortKey string
    ---@return TacoTipSortHeaderBtn
    local function makeSortHeader(x, w, justify, labelText, sortKey)
        local btn = CreateFrame("Button", nil, hdrBar) --[[@as TacoTipSortHeaderBtn]]
        btn:SetSize(w, 20)
        btn:SetPoint("LEFT", hdrBar, "LEFT", x, 0)
        local fs = btn:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        fs:SetAllPoints()
        fs:SetJustifyH(justify)
        fs:SetText(labelText)
        btn.fs = fs
        btn.baseLabel = labelText
        btn.sortKey = sortKey
        return btn
    end

    local hdrRole = makeSortHeader(8, 56, "LEFT", "ROLE", "role")
    local hdrName = makeSortHeader(70, 180, "LEFT", "PLAYER", "name")
    local hdrSpec = makeSortHeader(258, 174, "LEFT", "SPEC / CLASS", "spec")
    local hdrIlvl = makeSortHeader(440, 74, "RIGHT", "iLVL", "ilvl")
    local hdrGs = makeSortHeader(524, 114, "RIGHT", "GEARSCORE", "gs")
    local hdrStatus = makeSortHeader(650, 166, "LEFT", "AUDIT / STATUS", "status")

    local sortHeaders = { hdrRole, hdrName, hdrSpec, hdrIlvl, hdrGs, hdrStatus }
    local function updateSortHeaderLabels()
        for _, h in ipairs(sortHeaders) do
            if (h.sortKey == st.sort) then
                local arrow = st.asc and " ^" or " v"
                h.fs:SetText("|cffa8ff28" .. h.baseLabel .. arrow .. "|r")
            else
                h.fs:SetText(h.baseLabel)
            end
        end
    end

    -- Roster Rows (y = -114 .. -414, 12 rows x 25px = 300px + 24px gap)
    local rowHeight = 25
    local listFrame = CreateFrame("Frame", nil, auditContainer)
    listFrame:SetSize(cardWidth - 36, st.visible * rowHeight)
    listFrame:SetPoint("TOPLEFT", auditContainer, "TOPLEFT", 10, -116)

    local scrollBar = CreateFrame("Slider", nil, auditContainer)
    scrollBar:SetPoint("TOPRIGHT", auditContainer, "TOPRIGHT", -12, -116)
    scrollBar:SetPoint("BOTTOMRIGHT", auditContainer, "BOTTOMRIGHT", -12, 50)
    scrollBar:SetWidth(10)
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValueStep(1)
    scrollBar:SetValue(0)
    local sbTrack = scrollBar:CreateTexture(nil, "BACKGROUND")
    sbTrack:SetAllPoints()
    sbTrack:SetColorTexture(0.08, 0.09, 0.12, 0.9)
    local sbThumb = scrollBar:CreateTexture(nil, "ARTWORK")
    sbThumb:SetSize(10, 28)
    sbThumb:SetColorTexture(0.45, 0.55, 0.30, 0.85)
    scrollBar:SetThumbTexture(sbThumb)

    local rows = {}
    for r = 1, st.visible do
        ---@class TacoTipRaidAuditRow : Button
        ---@field data table?
        local row = CreateFrame("Button", nil, listFrame) --[[@as TacoTipRaidAuditRow]]
        row:SetSize(cardWidth - 40, rowHeight - 2)
        row:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, -((r - 1) * rowHeight))

        local rbg = row:CreateTexture(nil, "BACKGROUND")
        rbg:SetAllPoints()
        row._baseBg = (r % 2 == 1) and { 1, 1, 1, 0.03 } or { 0, 0, 0, 0.18 }
        rbg:SetColorTexture(row._baseBg[1], row._baseBg[2], row._baseBg[3], row._baseBg[4])
        row.bg = rbg

        local classBar = row:CreateTexture(nil, "ARTWORK")
        classBar:SetPoint("LEFT", row, "LEFT", 0, 0)
        classBar:SetSize(3, rowHeight - 4)
        classBar:SetColorTexture(0.6, 0.6, 0.6, 1)
        row.classBar = classBar

        local roleTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        roleTxt:SetPoint("LEFT", row, "LEFT", 8, 0)
        roleTxt:SetWidth(54)
        roleTxt:SetJustifyH("LEFT")
        row.roleTxt = roleTxt

        local nameTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        nameTxt:SetPoint("LEFT", row, "LEFT", 68, 0)
        nameTxt:SetWidth(180)
        nameTxt:SetJustifyH("LEFT")
        row.nameTxt = nameTxt

        local specTxt = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        specTxt:SetPoint("LEFT", row, "LEFT", 256, 0)
        specTxt:SetWidth(174)
        specTxt:SetJustifyH("LEFT")
        row.specTxt = specTxt

        local ilvlTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        ilvlTxt:SetPoint("LEFT", row, "LEFT", 438, 0)
        ilvlTxt:SetWidth(74)
        ilvlTxt:SetJustifyH("RIGHT")
        row.ilvlTxt = ilvlTxt

        local gsTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        gsTxt:SetPoint("LEFT", row, "LEFT", 522, 0)
        gsTxt:SetWidth(114)
        gsTxt:SetJustifyH("RIGHT")
        row.gsTxt = gsTxt

        local statusTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        statusTxt:SetPoint("LEFT", row, "LEFT", 648, 0)
        statusTxt:SetWidth(174)
        statusTxt:SetJustifyH("LEFT")
        row.statusTxt = statusTxt

        row:SetScript("OnEnter", ---@param self TacoTipRaidAuditRow
            function(self)
                self.bg:SetColorTexture(0.66, 1.00, 0.16, 0.14)
                local d = self.data
                if (d and GameTooltip) then
                    local cr, cg, cb = dashClassColor(d.classToken)
                    local gr, gg, gb = dashGsColor(d.gs)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:ClearLines()
                    local titleSuffix = d.subgroup and string.format(" (Group %d)", d.subgroup) or ""
                    GameTooltip:AddLine((d.name or "Unknown") .. titleSuffix, cr, cg, cb)
                    GameTooltip:AddDoubleLine("Role / Armor:",
                        string.format("%s · %s", ROLE_PLAIN[d.role] or "None", d.armor or "-"),
                        0.65, 0.70, 0.78, 1, 1, 1)
                    if (d.specText and d.specText ~= "") then
                        GameTooltip:AddDoubleLine("Spec / Class:", d.specText, 0.65, 0.70, 0.78, cr, cg, cb)
                    end
                    if (d.guildName) then
                        GameTooltip:AddDoubleLine("Guild:",
                            d.isPug and (d.guildName .. " (PUG)") or d.guildName,
                            0.65, 0.70, 0.78, d.isPug and 1 or 0.71, d.isPug and 0.82 or 0.90, d.isPug and 0.25 or 0.20)
                    elseif (d.isPug) then
                        GameTooltip:AddDoubleLine("Guild:", "Unguilded (PUG)", 0.65, 0.70, 0.78, 1, 0.82, 0.25)
                    end
                    if (d.zone) then
                        GameTooltip:AddDoubleLine("Zone:", d.zone, 0.65, 0.70, 0.78, 0.9, 0.9, 0.9)
                    end
                    if ((d.gs or 0) > 0) then
                        local gsValStr = d.deltaGs > 0
                            and string.format("%s (+%d pot)", dashFmtComma(d.gs), d.deltaGs)
                            or dashFmtComma(d.gs)
                        GameTooltip:AddDoubleLine("GearScore:", gsValStr, 0.65, 0.70, 0.78, gr, gg, gb)
                    end
                    if ((d.ilvl or 0) > 0) then
                        GameTooltip:AddDoubleLine("Average iLvl:", string.format("%.1f", d.ilvl), 0.65, 0.70, 0.78, 1, 1,
                            1)
                    end
                    if (d.tierTooltip) then
                        GameTooltip:AddDoubleLine("Tier Sets:", d.tierTooltip, 0.65, 0.70, 0.78, 0.64, 0.21, 0.93)
                    end
                    if (d.comp and d.comp > 0) then
                        GameTooltip:AddDoubleLine("Enhancements:", string.format("%d%% (Ench %s · Gems %s)",
                                d.comp, tostring(d.ench or "-"), tostring(d.gems or "-")),
                            0.65, 0.70, 0.78, 0.71, 0.90, 0.20)
                    end
                    if (d.hasFood ~= nil or d.hasFlask ~= nil) then
                        local consText = string.format("Flask: %s · Food: %s",
                            d.hasFlask and "Yes" or "No", d.hasFood and "Yes" or "No")
                        GameTooltip:AddDoubleLine("Consumables:", consText, 0.65, 0.70, 0.78, 0.9, 0.9, 0.9)
                    end
                    GameTooltip:AddDoubleLine("Status:", d.statusPlain or "Unknown", 0.65, 0.70, 0.78, 1, 0.82, 0)
                    if (d.guid and type(rawget(_G, "TacoTipExtrasShowGear")) == "function") then
                        GameTooltip:AddLine("Left-click: Inspect gear · Right-click: Whisper", 0.55, 0.94, 0.86)
                    elseif (not d.isMe) then
                        GameTooltip:AddLine("Right-click to whisper", 0.55, 0.94, 0.86)
                    end
                    GameTooltip:Show()
                end
            end)
        row:SetScript("OnLeave", function(self)
            self.bg:SetColorTexture(self._baseBg[1], self._baseBg[2], self._baseBg[3], self._baseBg[4])
            if (GameTooltip) then GameTooltip:Hide() end
        end)
        if (type(row.RegisterForClicks) == "function") then
            pcall(row.RegisterForClicks, row, "LeftButtonUp", "RightButtonUp")
        end
        row:SetScript("OnClick", ---@param self TacoTipRaidAuditRow
            function(self, button)
                local d = self.data
                if (not d) then return end
                if (button == "RightButton") then
                    if (not d.isMe) then
                        dashOpenWhisper(d.whisperTarget or d.name)
                    end
                    return
                end
                local showGear = rawget(_G, "TacoTipExtrasShowGear") --[[@as function?]]
                if (d.guid and type(showGear) == "function") then
                    pcall(showGear, {
                        guid = d.guid,
                        name = d.name,
                        class = d.classToken,
                        gs = d.gs,
                        ilvl = d.ilvl,
                    })
                end
            end)

        row:Hide()
        rows[r] = row
    end

    -- Bottom Status Bar
    local statusFooter = auditContainer:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusFooter:SetPoint("BOTTOMLEFT", auditContainer, "BOTTOMLEFT", 12, 12)
    statusFooter:SetText("Group readiness ready.")

    ---@param unit string
    ---@param raidIndex integer?
    ---@param playerGuild string?
    ---@return table?
    local function collectUnitEntry(unit, raidIndex, playerGuild)
        if (not TT.safeUnitExists or not TT.safeUnitExists(unit)) then return nil end
        if (TT.safeUnitIsPlayer and not TT.safeUnitIsPlayer(unit)) then return nil end
        local guid = TT.safeUnitGUID and TT.safeUnitGUID(unit) or nil
        if (not guid or isSecretValue(guid)) then return nil end

        ---@type string?
        local name = nil ---@type string?
        ---@type string?
        local realmPart = nil
        local isForeverNames = dashIsForeverRegionalNames()
        if (type(_G.UnitName) == "function") then
            local okN, uN, uR = pcall(_G.UnitName, unit)
            if (okN) then
                if (not isSecretValue(uN) and type(uN) == "string" and uN ~= "") then name = uN end
                if (not isSecretValue(uR) and type(uR) == "string" and uR ~= "") then realmPart = uR end
            end
        end
        name = name or "Unknown"
        local whisperTarget = name
        if (realmPart) then
            if (isForeverNames) then
                local consts = rawget(_G, "Constants") --[[@as table?]]
                local sepTbl = (type(consts) == "table" and consts.CharacterNameSeparatorConsts or nil) --[[@as table?]]
                local sep = (type(sepTbl) == "table" and type(sepTbl.CHARACTERNAME_SURNAME_SEPARATOR) == "string"
                    and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR ~= "") and sepTbl.CHARACTERNAME_SURNAME_SEPARATOR or " "
                if (not name:find(sep, 1, true) and not name:find("-", 1, true)) then
                    name = name .. sep .. realmPart
                end
                whisperTarget = name
            else
                whisperTarget = name .. "-" .. realmPart
            end
        end
        ---@type string?
        local classDisplay = nil
        ---@type string?
        local classToken = nil
        if (type(_G.UnitClass) == "function") then
            local okC, cDisp, cTok = pcall(_G.UnitClass, unit)
            if (okC) then
                if (type(cDisp) == "string" and not isSecretValue(cDisp)) then classDisplay = cDisp end
                if (type(cTok) == "string" and not isSecretValue(cTok)) then classToken = cTok end
            end
        end
        local assignedRole = dashSafeUnitString(_G.UnitGroupRolesAssigned, unit) or "NONE"
        if (not ROLE_ORDER[assignedRole]) then assignedRole = "NONE" end

        local connected = dashSafeUnitBool(_G.UnitIsConnected, unit)
        local dead = dashSafeUnitBool(_G.UnitIsDeadOrGhost, unit)

        ---@type number?
        local subgroup = nil
        local raidRank, isML = 0, false
        ---@type string?
        local zone = nil
        ---@type string?
        local raidRole = nil
        if (raidIndex and type(_G.GetRaidRosterInfo) == "function") then
            local okR, _, rRank, rSub, _, _, _, rZone, _, _, rRaidRole, rML = pcall(_G.GetRaidRosterInfo, raidIndex)
            if (okR) then
                if (type(rSub) == "number" and not isSecretValue(rSub)) then subgroup = rSub end
                if (type(rRank) == "number" and not isSecretValue(rRank)) then raidRank = rRank end
                if (type(rZone) == "string" and not isSecretValue(rZone) and rZone ~= "") then zone = rZone end
                if (type(rRaidRole) == "string" and not isSecretValue(rRaidRole)) then raidRole = rRaidRole end
                if (not isSecretValue(rML) and rML == true) then isML = true end
            end
        end

        local guildName = dashSafeGuildName(unit)
        local isPug = (playerGuild ~= nil and guildName ~= playerGuild)
        local myGuid = playerGUID()
        local isMe = (unit == "player") or (myGuid ~= nil and guid == myGuid)

        ---@type table?
        local items = nil --[[@as table?]]
        if (CI and type(CI.GetUnitData) == "function") then
            local okD, uData = pcall(CI.GetUnitData, CI, guid)
            if (okD and uData and type(uData) == "table" and not uData.incomplete) then
                items = uData.items --[[@as table?]]
            end
        end
        if (type(items) ~= "table" and type(TacoTipConfig) == "table" and type(TacoTipConfig.recentCache) == "table") then
            local rc = TacoTipConfig.recentCache[guid] --[[@as table?]]
            if (type(rc) == "table") then
                if (type(rc.i) == "table") then
                    items = rc.i --[[@as table?]]
                elseif (type(rc.items) == "table") then
                    items = rc.items --[[@as table?]]
                end
            end
        end
        if (isMe and type(items) ~= "table") then
            local getInvLink = rawget(_G, "GetInventoryItemLink") --[[@as function?]]
            if (type(getInvLink) == "function") then
                local selfItems = {}
                for slot = 1, 18 do
                    if (slot ~= 4) then
                        local okL, lnk = pcall(getInvLink, "player", slot)
                        if (okL and type(lnk) == "string" and not isSecretValue(lnk) and lnk ~= "") then
                            selfItems[slot] = lnk
                        end
                    end
                end
                if (next(selfItems) ~= nil) then
                    items = selfItems
                end
            end
        end
        local lookupName = (name ~= "Unknown")
            and ((not isForeverNames and realmPart and realmPart ~= "") and whisperTarget or name) or nil
        local gs, ilvl, _, comp, ench, gems, potGs = dashHydrateGuidScore(guid, items, lookupName, classToken)
        if (gs == 0 and (isMe or type(items) == "table")) then
            local gsEngine = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
            if (gsEngine and type(gsEngine.GetScore) == "function") then
                local okS, sVal, iVal = pcall(gsEngine.GetScore, gsEngine, unit)
                if (okS and type(sVal) == "number" and not isSecretValue(sVal) and sVal > 0) then
                    gs = math.floor(sVal + 0.5)
                    local iNum = (not isSecretValue(iVal)) and tonumber(iVal) or nil
                    if (iNum and iNum > 0) then
                        ilvl = iNum
                    end
                    if (items and TT.setGearScoreMemo) then
                        TT.setGearScoreMemo(guid, items, sVal, iNum or 0)
                    end
                end
            end
        end
        local deltaGs = (potGs and gs > 0 and potGs > gs) and math.floor(potGs - gs + 0.5) or 0
        local tierSummary, tierTooltip = dashSummarizeTierSets(items)
        local hasFood, hasFlask = dashScanUnitConsumables(unit)

        local specText = classDisplay or classToken or "Unknown"
        if (CI and type(CI.IsForever) == "function" and CI:IsForever()
                and type(CI.GetForeverTalentData) == "function") then
            local okF, fData = pcall(CI.GetForeverTalentData, CI, unit)
            if (okF and fData and type(fData) == "table" and type(fData.entries) == "table" and #fData.entries > 0) then
                local activeGroup = fData.active or 1
                local chosen = fData.entries[1]
                for i = 1, #fData.entries do
                    local entry = fData.entries[i]
                    if (type(entry) == "table" and entry.index == activeGroup) then
                        chosen = entry
                        break
                    end
                end
                if (type(chosen) == "table") then
                    local tName = (type(chosen.name) == "string" and not isSecretValue(chosen.name)
                        and chosen.name ~= "") and chosen.name or nil
                    local p1 = tonumber(chosen.p1) or 0
                    local p2 = tonumber(chosen.p2) or 0
                    local p3 = tonumber(chosen.p3) or 0
                    if (tName) then
                        specText = string.format("%s [%d/%d/%d]", tName, p1, p2, p3)
                    elseif ((p1 + p2 + p3) > 0) then
                        specText = string.format("%s [%d/%d/%d]", classDisplay or classToken or "Unknown", p1, p2, p3)
                    end
                end
            end
        elseif (CI) then
            local spName = nil ---@type string?
            if (type(CI.GetLocalizedSpecName) == "function") then
                local okLoc, locName = pcall(CI.GetLocalizedSpecName, CI, unit)
                if (okLoc and type(locName) == "string" and not isSecretValue(locName) and locName ~= "") then
                    spName = locName
                end
            end
            if (not spName and type(CI.GetSpecialization) == "function"
                    and type(CI.GetSpecializationName) == "function" and classToken) then
                local okIdx, spVal = pcall(CI.GetSpecialization, CI, unit)
                if (okIdx and not isSecretValue(spVal)) then
                    if (type(spVal) == "string" and spVal ~= "") then
                        spName = spVal
                    elseif (type(spVal) == "number" and spVal > 0) then
                        local okNm, nm = pcall(CI.GetSpecializationName, CI, classToken, spVal, true)
                        if (okNm and type(nm) == "string" and not isSecretValue(nm) and nm ~= "") then
                            spName = nm
                        end
                    end
                end
            end
            if (spName and spName ~= classDisplay) then
                specText = spName .. " " .. (classDisplay or classToken or "")
            end
        end
        local role = dashInferRaidRole(assignedRole, raidRole, classToken, specText)

        local statusColored, statusPlain
        local statusRank = 1
        local isPending, isOOR = false, false
        if (connected == false) then
            statusColored = "|cff888888Offline|r"
            statusPlain = "Offline"
            statusRank = 5
        elseif (dead == true) then
            statusColored = "|cffff4d4dDead|r"
            statusPlain = "Dead"
            statusRank = 4
        elseif (gs > 0) then
            local tierTag = tierSummary and (" |cffa335ee[" .. tierSummary .. "]|r") or ""
            local tierPlain = tierSummary and (" [" .. tierSummary .. "]") or ""
            if (comp and comp < 100) then
                statusColored = string.format("|cffb4e634Ready|r |cffffd100(%d%% · E:%s)|r%s",
                    comp, tostring(ench or "-"), tierTag)
                statusPlain = string.format("Ready (%d%% · E:%s)%s", comp, tostring(ench or "-"), tierPlain)
            elseif (comp) then
                statusColored = "|cffb4e634Ready (100%)|r" .. tierTag
                statusPlain = "Ready (100%)" .. tierPlain
            else
                statusColored = "|cffb4e634Ready|r" .. tierTag
                statusPlain = "Ready" .. tierPlain
            end
            statusRank = 1
        else
            local canAsk = (CI and type(CI.CanInspect) == "function") and CI:CanInspect(unit)
            if (unit == "player") then
                statusColored = "|cffffd100Calculating|r"
                statusPlain = "Calculating"
                statusRank = 2
                isPending = true
            elseif (canAsk) then
                statusColored = "|cffffd100Pending Inspect|r"
                statusPlain = "Pending Inspect"
                statusRank = 2
                isPending = true
            else
                statusColored = "|cff9ba3aeOut of Range|r"
                statusPlain = "Out of Range"
                statusRank = 3
                isOOR = true
            end
        end

        return {
            unit = unit,
            guid = guid,
            name = name,
            whisperTarget = whisperTarget,
            classToken = classToken,
            armor = DASH_ARMOR_BY_CLASS[classToken or ""] or "Other",
            role = role,
            subgroup = subgroup,
            raidRank = raidRank,
            isML = isML,
            zone = zone,
            guildName = guildName,
            isPug = isPug,
            specText = specText,
            gs = gs,
            ilvl = ilvl,
            deltaGs = deltaGs,
            comp = comp,
            ench = ench,
            gems = gems,
            tierSummary = tierSummary,
            tierTooltip = tierTooltip,
            hasFood = hasFood,
            hasFlask = hasFlask,
            isMe = isMe,
            isPending = isPending,
            isOOR = isOOR,
            statusColored = statusColored,
            statusPlain = statusPlain,
            statusRank = statusRank,
        }
    end

    local function renderRows()
        local total = #st.roster
        local maxScroll = math.max(0, total - st.visible)
        if (st.offset > maxScroll) then st.offset = maxScroll end
        if (st.offset < 0) then st.offset = 0 end
        scrollBar:SetMinMaxValues(0, maxScroll)
        if (sbThumb.SetSize) then
            local thumbH = total > st.visible
                and math.max(22, math.min(120, math.floor(240 * (st.visible / total))))
                or 28
            sbThumb:SetSize(10, thumbH)
        end
        sbThumb:SetAlpha(maxScroll > 0 and 0.95 or 0.25)

        for r = 1, st.visible do
            local d = st.roster[st.offset + r]
            local row = rows[r]
            if (d) then
                row.data = d
                local isMe = (d.isMe == true)
                row._baseBg = isMe
                    and { 0.70, 0.86, 0.20, 0.12 }
                    or ((r % 2 == 1) and { 1, 1, 1, 0.03 } or { 0, 0, 0, 0.18 })
                row.bg:SetColorTexture(row._baseBg[1], row._baseBg[2], row._baseBg[3], row._baseBg[4])
                local cr, cg, cb = dashClassColor(d.classToken)
                row.classBar:SetColorTexture(cr, cg, cb, 0.9)
                local grpPrefix = d.subgroup and string.format("|cff8a93a2G%d|r ", d.subgroup) or ""
                row.roleTxt:SetText(grpPrefix .. (ROLE_LABELS[d.role] or ROLE_LABELS.NONE))
                local meSuffix = isMe and " |cffb4e634(You)|r" or (d.isPug and " |cffffb81c[PUG]|r" or "")
                row.nameTxt:SetText("|cff" .. dashHexColor(cr, cg, cb) .. tostring(d.name) .. "|r" .. meSuffix)
                row.specTxt:SetText(tostring(d.specText or ""))
                row.ilvlTxt:SetText(d.ilvl > 0 and string.format("%.1f", d.ilvl) or "|cff666666--|r")
                local rowGs = tonumber(d.gs) or 0
                if (rowGs > 0) then
                    local gr, gg, gb = dashGsColor(rowGs)
                    row.gsTxt:SetText(dashFmtComma(rowGs))
                    row.gsTxt:SetTextColor(gr, gg, gb)
                else
                    row.gsTxt:SetText("|cff666666--|r")
                end
                row.statusTxt:SetText(d.statusColored)
                row:Show()
            else
                row.data = nil
                row:Hide()
            end
        end
        if (total == 0) then
            if (st.filter == "AUDIT") then
                emptyMsg:SetText("All group members pass audit checks.")
            elseif (st.filter == "ALL") then
                emptyMsg:SetText("No group members found.")
            else
                emptyMsg:SetText(string.format("No %s members in current roster.", ROLE_PLAIN[st.filter] or st.filter))
            end
            emptyMsg:Show()
        else
            emptyMsg:Hide()
        end
    end

    local function refreshRaidAudit()
        local allMembers = {}
        local inGroup = type(_G.IsInGroup) == "function" and _G.IsInGroup()
        local inRaid = type(_G.IsInRaid) == "function" and _G.IsInRaid()
        local playerGuild = dashSafeGuildName("player")

        if (inRaid) then
            for i = 1, 40 do
                local e = collectUnitEntry("raid" .. i, i, playerGuild)
                if (e) then allMembers[#allMembers + 1] = e end
            end
            soloHint:SetText("")
        elseif (inGroup) then
            local selfE = collectUnitEntry("player", nil, playerGuild)
            if (selfE) then allMembers[#allMembers + 1] = selfE end
            for i = 1, 4 do
                local e = collectUnitEntry("party" .. i, nil, playerGuild)
                if (e) then allMembers[#allMembers + 1] = e end
            end
            soloHint:SetText("")
        else
            local selfE = collectUnitEntry("player", nil, playerGuild)
            if (selfE) then allMembers[#allMembers + 1] = selfE end
            soloHint:SetText("|cff9ba3aeSolo — join a party or raid for group audit|r")
        end

        local tanks, heals, dps = 0, 0, 0
        local sumGs, sumIlvl, scoredCount, ilvlCount, minGs, maxGs = 0, 0, 0, 0, nil, 0
        local compSum, compCount, pendingCount, oorCount = 0, 0, 0, 0
        local armorCounts = { Cloth = 0, Leather = 0, Mail = 0, Plate = 0 }
        st.roster = {}

        for i = 1, #allMembers do
            local m = allMembers[i]
            if (m.role == "TANK") then
                tanks = tanks + 1
            elseif (m.role == "HEALER") then
                heals = heals + 1
            elseif (m.role == "DAMAGER") then
                dps = dps + 1
            end
            if (armorCounts[m.armor] ~= nil) then
                armorCounts[m.armor] = armorCounts[m.armor] + 1
            end

            if (m.gs > 0) then
                scoredCount = scoredCount + 1
                sumGs = sumGs + m.gs
                if (not minGs or m.gs < (minGs --[[@as number]])) then minGs = m.gs --[[@as number]] end
                if (m.gs > maxGs) then maxGs = m.gs --[[@as number]] end
            end
            if (m.ilvl > 0) then
                ilvlCount = ilvlCount + 1
                sumIlvl = sumIlvl + m.ilvl
            end
            local mComp = tonumber(m.comp)
            if (mComp and mComp > 0) then
                compSum = compSum + mComp
                compCount = compCount + 1
            end
            if (m.isPending) then pendingCount = pendingCount + 1 end
            if (m.isOOR) then oorCount = oorCount + 1 end

            local include = (st.filter == "ALL")
                or (st.filter == "AUDIT" and (m.gs == 0 or (mComp and mComp < 100) or (m.deltaGs or 0) > 0))
                or (m.role == st.filter)
            if (include) then
                st.roster[#st.roster + 1] = m
            end
        end

        ---@param a { role: string, subgroup?: integer, name: string, specText: string, ilvl?: number, gs?: number, statusRank?: number }
        ---@param b { role: string, subgroup?: integer, name: string, specText: string, ilvl?: number, gs?: number, statusRank?: number }
        ---@return boolean
        table.sort(st.roster, function(a, b)
            local cmp = 0 ---@type number
            if (st.sort == "role") then
                cmp = ((ROLE_ORDER[a.role] or 4) - (ROLE_ORDER[b.role] or 4)) --[[@as number]]
                if (cmp == 0 and a.subgroup and b.subgroup and a.subgroup ~= b.subgroup) then
                    cmp = a.subgroup - b.subgroup
                end
            elseif (st.sort == "name") then
                cmp = (a.name < b.name) and -1 or ((a.name > b.name) and 1 or 0)
            elseif (st.sort == "spec") then
                cmp = (a.specText < b.specText) and -1 or ((a.specText > b.specText) and 1 or 0)
            elseif (st.sort == "ilvl") then
                cmp = (a.ilvl or 0) - (b.ilvl or 0)
            elseif (st.sort == "gs") then
                cmp = (a.gs or 0) - (b.gs or 0)
            elseif (st.sort == "status") then
                cmp = (a.statusRank or 9) - (b.statusRank or 9)
            end
            if (cmp == 0) then
                if ((a.gs or 0) ~= (b.gs or 0)) then
                    return (a.gs or 0) > (b.gs or 0)
                end
                return a.name < b.name
            end
            if (st.asc) then
                return cmp < 0
            end
            return cmp > 0
        end)

        local totalMembers = #allMembers
        local avgGs = scoredCount > 0 and math.floor((sumGs / scoredCount) + 0.5) or 0
        local avgIlvl = ilvlCount > 0 and (sumIlvl / ilvlCount) or 0
        local pctReady = totalMembers > 0 and math.floor((scoredCount / totalMembers) * 100 + 0.5) or 0
        st.armorSummary = string.format("C:%d L:%d M:%d P:%d",
            armorCounts.Cloth, armorCounts.Leather, armorCounts.Mail, armorCounts.Plate)

        kpiRosterVal:SetText(string.format("|cffffd100%d|r · |cff59f0dc%dT|r / |cff2ecc71%dH|r / |cffff6b6b%dD|r",
            totalMembers, tanks, heals, dps))
        if (avgGs > 0) then
            local agr, agg, agb = dashGsColor(avgGs)
            kpiAvgGsVal:SetText(string.format("|cff%s%s|r |cff9ba3ae(%s–%s)|r",
                dashHexColor(agr, agg, agb), dashFmtComma(avgGs), dashFmtComma(minGs or 0), dashFmtComma(maxGs)))
        else
            kpiAvgGsVal:SetText("|cff888888Pending|r")
        end
        kpiAvgIlvlVal:SetText(avgIlvl > 0 and string.format("|cffffffff%.1f|r iLvl", avgIlvl) or "|cff888888Pending|r")
        if (compCount > 0) then
            kpiReadyVal:SetText(string.format("|cffb4e634%d/%d|r (%d%%) · Avg %d%% Comp",
                scoredCount, totalMembers, pctReady, math.floor((compSum / compCount) + 0.5)))
        else
            kpiReadyVal:SetText(string.format("|cffb4e634%d/%d|r · %d Pend · %d OOR",
                scoredCount, totalMembers, pendingCount, oorCount))
        end

        if (not inRaid and not inGroup) then
            statusFooter:SetText("Solo mode · Showing your character (join a party or raid for full audit)")
        else
            local utilColored = dashComputeRaidUtilitySummary(allMembers)
            statusFooter:SetText(string.format("%d/%d · %s · Buffs: %s",
                #st.roster, totalMembers, st.armorSummary, utilColored))
        end
        updateSortHeaderLabels()
        renderRows()
    end

    ---@param roleKey string
    local function setRoleFilter(roleKey)
        st.filter = roleKey
        roleAllBtn:SetFlatColors(roleKey == "ALL" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            roleKey == "ALL" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        roleTankBtn:SetFlatColors(roleKey == "TANK" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            roleKey == "TANK" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        roleHealBtn:SetFlatColors(roleKey == "HEALER" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            roleKey == "HEALER" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        roleDpsBtn:SetFlatColors(roleKey == "DAMAGER" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            roleKey == "DAMAGER" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        roleAuditBtn:SetFlatColors(roleKey == "AUDIT" and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            roleKey == "AUDIT" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        st.offset = 0
        scrollBar:SetValue(0)
        refreshRaidAudit()
    end

    roleAllBtn:SetScript("OnMouseDown", function() setRoleFilter("ALL") end)
    roleTankBtn:SetScript("OnMouseDown", function() setRoleFilter("TANK") end)
    roleHealBtn:SetScript("OnMouseDown", function() setRoleFilter("HEALER") end)
    roleDpsBtn:SetScript("OnMouseDown", function() setRoleFilter("DAMAGER") end)
    roleAuditBtn:SetScript("OnMouseDown", function() setRoleFilter("AUDIT") end)

    for _, h in ipairs(sortHeaders) do
        h:SetScript("OnClick", function(self)
            if (st.sort == self.sortKey) then
                st.asc = not st.asc
            else
                st.sort = self.sortKey
                st.asc = (self.sortKey == "role" or self.sortKey == "name" or self.sortKey == "spec" or self.sortKey == "status")
            end
            st.offset = 0
            scrollBar:SetValue(0)
            refreshRaidAudit()
        end)
    end

    refreshBtn:SetScript("OnMouseDown", function()
        refreshRaidAudit()
    end)

    inspectMissingBtn:SetScript("OnMouseDown", function()
        local inGroup = type(_G.IsInGroup) == "function" and _G.IsInGroup()
        local inRaid = type(_G.IsInRaid) == "function" and _G.IsInRaid()
        if (not inGroup and not inRaid) then
            statusFooter:SetText("|cff9ba3aeSolo mode — join a party or raid to inspect group members.|r")
            return
        end
        if (not dashCanReadUnitAuras()) then
            statusFooter:SetText("|cffffd100Cannot inspect during combat or restricted encounter.|r")
            return
        end
        if (not CI or type(CI.DoInspect) ~= "function") then return end
        local queued = 0
        local maxBatch = 10
        for i = 1, #st.roster do
            if (queued >= maxBatch) then break end
            local d = st.roster[i]
            if (d.unit and not d.isMe and d.gs == 0) then
                local okI, res = pcall(CI.DoInspect, CI, d.unit)
                if (okI and res) then queued = queued + 1 end
            end
        end
        statusFooter:SetText(queued > 0
            and string.format("|cffb4e634Queued %d inspect(s) cleanly.|r", queued)
            or "|cffffd100All in-range members already cached or out of range.|r")
    end)

    copyBtn:SetScript("OnMouseDown", function()
        if (#st.roster == 0) then
            statusFooter:SetText("|cff9ba3aeNo members in current view to copy.|r")
            return
        end
        local inGroup = type(_G.IsInGroup) == "function" and _G.IsInGroup()
        local inRaid = type(_G.IsInRaid) == "function" and _G.IsInRaid()
        local scopeLabel = inRaid and "Raid" or (inGroup and "Party" or "Solo")
        local lines = {
            string.format("**TacoTip %s Readiness Summary**", scopeLabel),
            string.format("- Roster: %d | Avg GS: %s | Avg iLvl: %s | Armor: %s",
                #st.roster, kpiAvgGsVal:GetText() or "--", kpiAvgIlvlVal:GetText() or "--", st.armorSummary or "-"),
        }
        for i = 1, #st.roster do
            local d = st.roster[i]
            local grpTag = d.subgroup and string.format("G%d ", d.subgroup) or ""
            local pugTag = d.isPug and " [PUG]" or ""
            local potTag = (d.deltaGs and d.deltaGs > 0) and string.format(" (+%d pot)", d.deltaGs) or ""
            lines[#lines + 1] = string.format("- [%s%s] %s%s (%s) — GS: %s%s | iLvl: %.1f | %s",
                grpTag, ROLE_PLAIN[d.role] or "-", d.name, pugTag, d.specText or "-",
                d.gs > 0 and dashFmtComma(d.gs) or "--", potTag, d.ilvl or 0, d.statusPlain or "-")
        end
        dashShowCopySummaryModal(frame, st.popup, "|cffa8ff28Raid Audit Summary (Press Ctrl+C to Copy)|r", lines)
    end)

    scrollBar:SetScript("OnValueChanged", function(...)
        local value = select(2, ...) --[[@as number]]
        st.offset = math.floor(value + 0.5)
        renderRows()
    end)
    listFrame:EnableMouseWheel(true)
    listFrame:SetScript("OnMouseWheel", function(...)
        local delta = (select(2, ...)) --[[@as number]] --[[@as number]]
        local maxScroll = math.max(0, #st.roster - st.visible)
        st.offset = math.max(0, math.min(maxScroll, st.offset - delta))
        scrollBar:SetValue(st.offset)
    end)

    auditContainer.Refresh = refreshRaidAudit
    return auditContainer
end

---@param parent Frame
---@param frame Frame
---@param cardWidth number
---@return Frame
local function buildGuildRosterPanel(parent, frame, cardWidth)
    local guildContainer = CreateFrame("Frame", nil, parent)
    guildContainer:SetSize(cardWidth, 492)
    guildContainer:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    paintFlatBox(guildContainer, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local st = {
        maxLevelOnly = false,
        search = "",
        sort = "gs",
        asc = false,
        offset = 0,
        visible = 12,
        roster = {},
        lastRosterAsk = 0,
        popup = {},
        guildName = nil,
        numTotal = 0,
    }

    local kpiW = math.floor((cardWidth - 38) / 4)
    local kpiH = 42
    ---@param idx integer
    ---@param titleStr string
    ---@param accentCol number[]?
    ---@return FontString
    local function makeKpiCard(idx, titleStr, accentCol)
        local c = CreateFrame("Frame", nil, guildContainer)
        c:SetSize(kpiW, kpiH)
        c:SetPoint("TOPLEFT", guildContainer, "TOPLEFT", 10 + (idx - 1) * (kpiW + 6), -8)
        paintFlatBox(c, DASH_THEME.cardBg, accentCol or DASH_THEME.borderSubtle)
        local t = c:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        t:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -5)
        t:SetText(titleStr)
        local v = c:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        v:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
        v:SetPoint("RIGHT", c, "RIGHT", -6, 0)
        v:SetJustifyH("LEFT")
        v:SetText("|cff888888--|r")
        return v
    end

    local kpiOnlineVal = makeKpiCard(1, "ONLINE ROSTER", DASH_THEME.borderSubtle)
    local kpiAvgGsVal = makeKpiCard(2, "ONLINE AVG GEARSCORE", DASH_THEME.borderGold)
    local kpiAvgIlvlVal = makeKpiCard(3, "ONLINE AVG ITEM LEVEL", DASH_THEME.borderSubtle)
    local kpiScoredVal = makeKpiCard(4, "SCORED COVERAGE", DASH_THEME.borderEmerald)

    local allOnlineBtn = createFlatActionCard(guildContainer, 78, 24, "All Online", "gold")
    allOnlineBtn:SetPoint("TOPLEFT", guildContainer, "TOPLEFT", 10, -58)

    local maxLvlBtn = createFlatActionCard(guildContainer, 78, 24, "Max Level", "plain")
    maxLvlBtn:SetPoint("LEFT", allOnlineBtn, "RIGHT", 4, 0)

    local searchWrap = CreateFrame("Frame", nil, guildContainer) --[[@as TacoTipFlatFrame]]
    searchWrap:SetSize(190, 24)
    searchWrap:SetPoint("LEFT", maxLvlBtn, "RIGHT", 8, 0)
    paintFlatBox(searchWrap, DASH_THEME.inputBg or { 0.05, 0.06, 0.08, 0.98 }, DASH_THEME.borderSubtle)

    local searchBox = CreateFrame("EditBox", nil, searchWrap)
    searchBox:SetPoint("TOPLEFT", searchWrap, "TOPLEFT", 8, -2)
    searchBox:SetPoint("BOTTOMRIGHT", searchWrap, "BOTTOMRIGHT", -22, 2)
    searchBox:SetAutoFocus(false)
    searchBox:SetFontObject("GameFontHighlightSmall")
    if (searchBox.SetTextColor) then searchBox:SetTextColor(0.95, 0.97, 1.0) end
    local searchHint = searchBox:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    searchHint:SetPoint("LEFT", searchBox, "LEFT", 0, 0)
    searchHint:SetText("Filter name / rank / zone...")

    local searchClearBtn = createFlatActionCard(searchWrap, 18, 18, "x", "plain", function()
        searchBox:SetText("")
        searchBox:ClearFocus()
    end, "Clear Filter", "Reset guild roster search filter.")
    searchClearBtn:SetPoint("RIGHT", searchWrap, "RIGHT", -3, 0)
    searchClearBtn:Hide()

    local refreshBtn = createFlatActionCard(guildContainer, 68, 24, "Refresh", "plain", nil,
        "Refresh Guild Roster", "Request latest online guild member data (15s throttled).")
    refreshBtn:SetPoint("TOPRIGHT", guildContainer, "TOPRIGHT", -10, -58)

    local copyBtn = createFlatActionCard(guildContainer, 108, 24, "Copy Summary", "gold", nil,
        "Copy Online Guild Summary", "Generate a formatted online guild GearScore summary ready for Discord.")
    copyBtn:SetPoint("RIGHT", refreshBtn, "LEFT", -6, 0)

    local guildHint = guildContainer:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    guildHint:SetPoint("LEFT", searchWrap, "RIGHT", 10, 0)
    guildHint:SetPoint("RIGHT", copyBtn, "LEFT", -8, 0)
    guildHint:SetJustifyH("LEFT")
    if (guildHint.SetWordWrap) then guildHint:SetWordWrap(false) end
    guildHint:SetText("|cff9ba3aeOnline members only|r")

    local emptyMsg = guildContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    emptyMsg:SetPoint("CENTER", guildContainer, "CENTER", -8, -44)
    emptyMsg:SetText("")
    emptyMsg:Hide()

    local hdrBar = CreateFrame("Frame", nil, guildContainer)
    hdrBar:SetSize(cardWidth - 20, 22)
    hdrBar:SetPoint("TOPLEFT", guildContainer, "TOPLEFT", 10, -90)
    paintFlatBox(hdrBar, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

    ---@param x number
    ---@param w number
    ---@param justify string
    ---@param labelText string
    ---@param sortKey string
    ---@return TacoTipSortHeaderBtn
    local function makeSortHeader(x, w, justify, labelText, sortKey)
        local btn = CreateFrame("Button", nil, hdrBar) --[[@as TacoTipSortHeaderBtn]]
        btn:SetSize(w, 20)
        btn:SetPoint("LEFT", hdrBar, "LEFT", x, 0)
        local fs = btn:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        fs:SetAllPoints()
        fs:SetJustifyH(justify)
        fs:SetText(labelText)
        btn.fs = fs
        btn.baseLabel = labelText
        btn.sortKey = sortKey
        return btn
    end

    local hdrLvl = makeSortHeader(8, 36, "LEFT", "LVL", "level")
    local hdrName = makeSortHeader(50, 178, "LEFT", "PLAYER", "name")
    local hdrRank = makeSortHeader(236, 122, "LEFT", "RANK", "rank")
    local hdrZone = makeSortHeader(366, 194, "LEFT", "ZONE", "zone")
    local hdrIlvl = makeSortHeader(568, 68, "RIGHT", "iLVL", "ilvl")
    local hdrGs = makeSortHeader(644, 104, "RIGHT", "GEARSCORE", "gs")
    local hdrStatus = makeSortHeader(756, 66, "LEFT", "STATUS", "status")

    local sortHeaders = { hdrLvl, hdrName, hdrRank, hdrZone, hdrIlvl, hdrGs, hdrStatus }
    local function updateSortHeaderLabels()
        for _, h in ipairs(sortHeaders) do
            if (h.sortKey == st.sort) then
                local arrow = st.asc and " ^" or " v"
                h.fs:SetText("|cffa8ff28" .. h.baseLabel .. arrow .. "|r")
            else
                h.fs:SetText(h.baseLabel)
            end
        end
    end

    local rowHeight = 25
    local listFrame = CreateFrame("Frame", nil, guildContainer)
    listFrame:SetSize(cardWidth - 36, st.visible * rowHeight)
    listFrame:SetPoint("TOPLEFT", guildContainer, "TOPLEFT", 10, -116)

    local scrollBar = CreateFrame("Slider", nil, guildContainer)
    scrollBar:SetPoint("TOPRIGHT", guildContainer, "TOPRIGHT", -12, -116)
    scrollBar:SetPoint("BOTTOMRIGHT", guildContainer, "BOTTOMRIGHT", -12, 50)
    scrollBar:SetWidth(10)
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValueStep(1)
    scrollBar:SetValue(0)
    local sbTrack = scrollBar:CreateTexture(nil, "BACKGROUND")
    sbTrack:SetAllPoints()
    sbTrack:SetColorTexture(0.08, 0.09, 0.12, 0.9)
    local sbThumb = scrollBar:CreateTexture(nil, "ARTWORK")
    sbThumb:SetSize(10, 28)
    sbThumb:SetColorTexture(0.45, 0.55, 0.30, 0.85)
    scrollBar:SetThumbTexture(sbThumb)

    local rows = {}
    for r = 1, st.visible do
        ---@class TacoTipGuildRow : Button
        ---@field data table?
        local row = CreateFrame("Button", nil, listFrame) --[[@as TacoTipGuildRow]]
        row:SetSize(cardWidth - 40, rowHeight - 2)
        row:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, -((r - 1) * rowHeight))

        local rbg = row:CreateTexture(nil, "BACKGROUND")
        rbg:SetAllPoints()
        row._baseBg = (r % 2 == 1) and { 1, 1, 1, 0.03 } or { 0, 0, 0, 0.18 }
        rbg:SetColorTexture(row._baseBg[1], row._baseBg[2], row._baseBg[3], row._baseBg[4])
        row.bg = rbg

        local classBar = row:CreateTexture(nil, "ARTWORK")
        classBar:SetPoint("LEFT", row, "LEFT", 0, 0)
        classBar:SetSize(3, rowHeight - 4)
        classBar:SetColorTexture(0.6, 0.6, 0.6, 1)
        row.classBar = classBar

        local lvlTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        lvlTxt:SetPoint("LEFT", row, "LEFT", 8, 0)
        lvlTxt:SetWidth(36)
        lvlTxt:SetJustifyH("LEFT")
        row.lvlTxt = lvlTxt

        local nameTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        nameTxt:SetPoint("LEFT", row, "LEFT", 50, 0)
        nameTxt:SetWidth(178)
        nameTxt:SetJustifyH("LEFT")
        row.nameTxt = nameTxt

        local rankTxt = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        rankTxt:SetPoint("LEFT", row, "LEFT", 236, 0)
        rankTxt:SetWidth(122)
        rankTxt:SetJustifyH("LEFT")
        row.rankTxt = rankTxt

        local zoneTxt = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        zoneTxt:SetPoint("LEFT", row, "LEFT", 366, 0)
        zoneTxt:SetWidth(194)
        zoneTxt:SetJustifyH("LEFT")
        row.zoneTxt = zoneTxt

        local ilvlTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        ilvlTxt:SetPoint("LEFT", row, "LEFT", 568, 0)
        ilvlTxt:SetWidth(68)
        ilvlTxt:SetJustifyH("RIGHT")
        row.ilvlTxt = ilvlTxt

        local gsTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        gsTxt:SetPoint("LEFT", row, "LEFT", 644, 0)
        gsTxt:SetWidth(104)
        gsTxt:SetJustifyH("RIGHT")
        row.gsTxt = gsTxt

        local statusTxt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        statusTxt:SetPoint("LEFT", row, "LEFT", 756, 0)
        statusTxt:SetWidth(66)
        statusTxt:SetJustifyH("LEFT")
        row.statusTxt = statusTxt

        row:SetScript("OnEnter", ---@param self TacoTipGuildRow
            function(self)
                self.bg:SetColorTexture(0.66, 1.00, 0.16, 0.14)
                local d = self.data
                if (d and GameTooltip) then
                    local cr, cg, cb = dashClassColor(d.classToken)
                    local gr, gg, gb = dashGsColor(d.gs)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:ClearLines()
                    GameTooltip:AddLine(string.format("%s (Lv.%d)", d.name or "Unknown", d.level or 0), cr, cg, cb)
                    GameTooltip:AddDoubleLine("Guild Rank:", d.rankName or "-", 0.65, 0.70, 0.78, 1, 1, 1)
                    if (d.zone and d.zone ~= "") then
                        GameTooltip:AddDoubleLine("Zone:", d.zone, 0.65, 0.70, 0.78, 0.9, 0.9, 0.9)
                    end
                    if ((d.gs or 0) > 0) then
                        GameTooltip:AddDoubleLine("GearScore:", dashFmtComma(d.gs), 0.65, 0.70, 0.78, gr, gg, gb)
                    end
                    if ((d.peakGs or 0) > (d.gs or 0)) then
                        GameTooltip:AddDoubleLine("All-Time Peak GS:", dashFmtComma(d.peakGs), 0.65, 0.70, 0.78, 1, 0.82,
                            0.15)
                    end
                    if ((d.ilvl or 0) > 0) then
                        GameTooltip:AddDoubleLine("Average iLvl:", string.format("%.1f", d.ilvl), 0.65, 0.70, 0.78, 1, 1,
                            1)
                    end
                    if (d.comp and d.comp > 0) then
                        GameTooltip:AddDoubleLine("Enhancements:", string.format("%d%% (Ench %s · Gems %s)",
                                d.comp, tostring(d.ench or "-"), tostring(d.gems or "-")),
                            0.65, 0.70, 0.78, 0.71, 0.90, 0.20)
                    end
                    if (d.publicNote and d.publicNote ~= "") then
                        GameTooltip:AddDoubleLine("Public Note:", d.publicNote, 0.65, 0.70, 0.78, 0.85, 0.88, 0.92)
                    end
                    if (d.officerNote and d.officerNote ~= "") then
                        GameTooltip:AddDoubleLine("Officer Note:", d.officerNote, 0.65, 0.70, 0.78, 0.55, 0.94, 0.86)
                    end
                    if (d.guid and type(rawget(_G, "TacoTipExtrasShowGear")) == "function") then
                        GameTooltip:AddLine("Left-click: Inspect gear · Right-click: Whisper", 0.55, 0.94, 0.86)
                    elseif (not d.isMe) then
                        GameTooltip:AddLine("Hover or group to inspect · Right-click to whisper", 0.55, 0.94, 0.86)
                    else
                        GameTooltip:AddLine("Click to refresh · Hover players to cache scores", 0.55, 0.94, 0.86)
                    end
                    GameTooltip:Show()
                end
            end)
        row:SetScript("OnLeave", function(self)
            self.bg:SetColorTexture(self._baseBg[1], self._baseBg[2], self._baseBg[3], self._baseBg[4])
            if (GameTooltip) then GameTooltip:Hide() end
        end)
        if (type(row.RegisterForClicks) == "function") then
            pcall(row.RegisterForClicks, row, "LeftButtonUp", "RightButtonUp")
        end
        row:SetScript("OnClick", ---@param self TacoTipGuildRow
            function(self, button)
                local d = self.data
                if (not d) then return end
                if (button == "RightButton") then
                    if (not d.isMe) then
                        dashOpenWhisper(d.whisperTarget or d.name)
                    end
                    return
                end
                local showGear = rawget(_G, "TacoTipExtrasShowGear") --[[@as function?]]
                if (d.guid and type(showGear) == "function") then
                    pcall(showGear, {
                        guid = d.guid,
                        name = d.name,
                        class = d.classToken,
                        gs = d.gs,
                        ilvl = d.ilvl,
                        peakGs = d.peakGs,
                    })
                end
            end)

        row:Hide()
        rows[r] = row
    end

    local statusFooter = guildContainer:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusFooter:SetPoint("BOTTOMLEFT", guildContainer, "BOTTOMLEFT", 12, 12)
    statusFooter:SetText("Guild roster ready.")

    ---@param force boolean?
    local function requestRosterRefresh(force)
        if (type(_G.IsInGuild) == "function") then
            local okG, inG = pcall(_G.IsInGuild)
            if (not okG or inG ~= true) then return end
        else
            return
        end
        if (type(_G.InCombatLockdown) == "function") then
            local okC, combat = pcall(_G.InCombatLockdown)
            if (okC and combat == true) then return end
        end
        local now = (type(_G.GetTime) == "function" and _G.GetTime()) or 0
        if (not force and st.lastRosterAsk > 0 and now > 0 and (now - st.lastRosterAsk) < 15) then
            return
        end
        st.lastRosterAsk = now
        local cGuild = rawget(_G, "C_GuildInfo") --[[@as table?]]
        if (type(cGuild) == "table" and type(cGuild.GuildRoster) == "function") then
            pcall(cGuild.GuildRoster)
        elseif (type(_G.GuildRoster) == "function") then
            pcall(_G.GuildRoster)
        end
    end

    local function renderRows()
        local total = #st.roster
        local maxScroll = math.max(0, total - st.visible)
        if (st.offset > maxScroll) then st.offset = maxScroll end
        if (st.offset < 0) then st.offset = 0 end
        scrollBar:SetMinMaxValues(0, maxScroll)
        if (sbThumb.SetSize) then
            local thumbH = total > st.visible
                and math.max(22, math.min(120, math.floor(240 * (st.visible / total))))
                or 28
            sbThumb:SetSize(10, thumbH)
        end
        sbThumb:SetAlpha(maxScroll > 0 and 0.95 or 0.25)

        for r = 1, st.visible do
            local d = st.roster[st.offset + r]
            local row = rows[r]
            if (d) then
                row.data = d
                row._baseBg = d.isMe
                    and { 0.70, 0.86, 0.20, 0.12 }
                    or ((r % 2 == 1) and { 1, 1, 1, 0.03 } or { 0, 0, 0, 0.18 })
                row.bg:SetColorTexture(row._baseBg[1], row._baseBg[2], row._baseBg[3], row._baseBg[4])
                local cr, cg, cb = dashClassColor(d.classToken)
                row.classBar:SetColorTexture(cr, cg, cb, 0.9)
                row.lvlTxt:SetText(tostring(d.level or 0))
                local meSuffix = d.isMe and " |cffb4e634(You)|r" or ""
                row.nameTxt:SetText("|cff" .. dashHexColor(cr, cg, cb) .. tostring(d.name) .. "|r" .. meSuffix)
                row.rankTxt:SetText(tostring(d.rankName or "-"))
                row.zoneTxt:SetText(tostring(d.zone or "-"))
                row.ilvlTxt:SetText(d.ilvl > 0 and string.format("%.1f", d.ilvl) or "|cff666666--|r")
                local rowGs = tonumber(d.gs) or 0
                if (rowGs > 0) then
                    local gr, gg, gb = dashGsColor(rowGs)
                    row.gsTxt:SetText(dashFmtComma(rowGs))
                    row.gsTxt:SetTextColor(gr, gg, gb)
                else
                    row.gsTxt:SetText("|cff666666--|r")
                end
                row.statusTxt:SetText(d.statusColored)
                row:Show()
            else
                row.data = nil
                row:Hide()
            end
        end

        if (total == 0) then
            if (not st.guildName) then
                emptyMsg:SetText(
                    "You are not currently in a guild.\nJoin a guild to track online members, GearScore, ranks, and zones.")
            elseif (st.numTotal == 0) then
                emptyMsg:SetText("Loading guild roster from server...")
            elseif (st.search ~= "" or st.maxLevelOnly) then
                emptyMsg:SetText("No online guild members match your current filters.")
            else
                emptyMsg:SetText("No online guild members found.")
            end
            emptyMsg:Show()
        else
            emptyMsg:Hide()
        end
    end

    local function refreshGuildRoster()
        local inGuild = false
        if (type(_G.IsInGuild) == "function") then
            local okG, gFlag = pcall(_G.IsInGuild)
            inGuild = (okG and gFlag == true)
        end
        if (not inGuild) then
            st.guildName = nil
            st.numTotal = 0
            st.roster = {}
            kpiOnlineVal:SetText("|cff888888Not in Guild|r")
            kpiAvgGsVal:SetText("|cff888888--|r")
            kpiAvgIlvlVal:SetText("|cff888888--|r")
            kpiScoredVal:SetText("|cff8888880 / 0|r")
            guildHint:SetText("|cff9ba3aeJoin a guild to track online members|r")
            statusFooter:SetText("Not currently in a guild.")
            updateSortHeaderLabels()
            renderRows()
            return
        end

        requestRosterRefresh(false)
        st.guildName = dashSafeGuildName("player") or "Guild"

        local numTotal, numOnline = 0, 0
        if (type(_G.GetNumGuildMembers) == "function") then
            local okN, tot, onl = pcall(_G.GetNumGuildMembers)
            if (okN) then
                numTotal = tonumber(tot) or 0
                numOnline = tonumber(onl) or 0
            end
        end
        st.numTotal = numTotal

        local canViewOfficer = false
        local cGuild = rawget(_G, "C_GuildInfo") --[[@as table?]]
        if (type(cGuild) == "table" and type(cGuild.CanViewOfficerNote) == "function") then
            local okO, canO = pcall(cGuild.CanViewOfficerNote)
            canViewOfficer = (okO and canO == true)
        elseif (type(_G.CanViewOfficerNote) == "function") then
            local okO, canO = pcall(_G.CanViewOfficerNote)
            canViewOfficer = (okO and canO == true)
        end

        ---@type string?
        local localRealm = nil
        if (type(_G.GetNormalizedRealmName) == "function") then
            local okR, rName = pcall(_G.GetNormalizedRealmName)
            if (okR and type(rName) == "string" and not isSecretValue(rName) and rName ~= "") then
                localRealm = rName
            end
        end
        if (not localRealm and type(_G.GetRealmName) == "function") then
            local okR, rName = pcall(_G.GetRealmName)
            if (okR and type(rName) == "string" and not isSecretValue(rName) and rName ~= "") then
                localRealm = rName
            end
        end
        local isForeverNames = dashIsForeverRegionalNames()
        local myGuid = playerGUID()
        local getMaxLvl = rawget(_G, "GetMaxPlayerLevel") --[[@as function?]]
        local capLevel = 0
        if (type(getMaxLvl) == "function") then
            local okMax, maxVal = pcall(getMaxLvl)
            if (okMax and not isSecretValue(maxVal)) then
                capLevel = tonumber(maxVal) or 0
            end
        end

        local onlineMembers = {}
        local highestLevel = 0
        local getInfo = rawget(_G, "GetGuildRosterInfo") --[[@as function?]]
        if (type(getInfo) == "function" and numTotal > 0) then
            for i = 1, numTotal do
                ---@type boolean, string?, string?, integer?, integer?, TacoTipValue?, string?, string?, string?, boolean?, TacoTipValue?, string?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, TacoTipValue?, string?
                local okI, rawName, rankName, rankIndex, level, _, zone, publicNote, officerNote,
                isOnline, status, classFileName, _, _, _, _, _, guid = pcall(getInfo, i)
                if (okI and not isSecretValue(isOnline) and isOnline == true) then
                    local lvlNum = (not isSecretValue(level)) and (tonumber(level) or 0) or 0
                    if (lvlNum > highestLevel) then highestLevel = lvlNum end
                    local cleanGuid = (type(guid) == "string" and not isSecretValue(guid) and guid ~= "") and guid or nil
                    local cleanName, _, whisperTarget = dashFormatMemberName(rawName, localRealm, isForeverNames)
                    local cleanRank = (type(rankName) == "string" and not isSecretValue(rankName) and rankName ~= "") and
                        rankName or "-"
                    local cleanZone = (type(zone) == "string" and not isSecretValue(zone) and zone ~= "") and zone or "-"
                    local cleanClass = (type(classFileName) == "string" and not isSecretValue(classFileName)) and
                        classFileName or nil
                    local cleanPub = (type(publicNote) == "string" and not isSecretValue(publicNote)) and publicNote or
                        ""
                    local cleanOff = (canViewOfficer and type(officerNote) == "string" and not isSecretValue(officerNote)) and
                        officerNote or ""
                    local rIdx = (not isSecretValue(rankIndex)) and (tonumber(rankIndex) or 99) or 99
                    local statusCode = (not isSecretValue(status)) and (tonumber(status) or 0) or 0

                    ---@type table?
                    local items = nil
                    if (cleanGuid and CI and type(CI.GetUnitData) == "function") then
                        local okD, uData = pcall(CI.GetUnitData, CI, cleanGuid)
                        if (okD and uData and type(uData) == "table" and not uData.incomplete) then
                            items = uData.items
                        end
                    end
                    local gs, ilvl, peakGs, comp, ench, gems = dashHydrateGuidScore(cleanGuid, items, cleanName, cleanClass)
                    local isMe = (cleanGuid ~= nil and myGuid ~= nil and cleanGuid == myGuid)
                    if (isMe and gs == 0) then
                        local gsEngine = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
                        if (gsEngine and type(gsEngine.GetScore) == "function") then
                            local okS, sVal, iVal = pcall(gsEngine.GetScore, gsEngine, "player")
                            if (okS and type(sVal) == "number" and not isSecretValue(sVal) and sVal > 0) then
                                gs = math.floor(sVal + 0.5)
                                local iNum = (not isSecretValue(iVal)) and tonumber(iVal) or nil
                                if (iNum and iNum > 0) then ilvl = iNum end
                            end
                        end
                    end

                    local statusColored, statusPlain
                    if (statusCode == 1) then
                        statusColored = "|cffffd100AFK|r"
                        statusPlain = "AFK"
                    elseif (statusCode == 2) then
                        statusColored = "|cffff6b6bDND|r"
                        statusPlain = "DND"
                    elseif (gs > 0) then
                        statusColored = "|cffb4e634Scored|r"
                        statusPlain = "Scored"
                    else
                        statusColored = "|cff9ba3aeOnline|r"
                        statusPlain = "Online"
                    end

                    onlineMembers[#onlineMembers + 1] = {
                        guid = cleanGuid,
                        name = cleanName,
                        whisperTarget = whisperTarget,
                        level = lvlNum,
                        rankName = cleanRank,
                        rankIndex = rIdx,
                        zone = cleanZone,
                        classToken = cleanClass,
                        publicNote = cleanPub,
                        officerNote = cleanOff,
                        gs = gs,
                        ilvl = ilvl,
                        peakGs = peakGs,
                        comp = comp,
                        ench = ench,
                        gems = gems,
                        isMe = isMe,
                        statusColored = statusColored,
                        statusPlain = statusPlain,
                    }
                end
            end
        end

        local effectiveMaxLvl = capLevel > 0 and capLevel or highestLevel
        local q = (st.search or ""):lower()
        local hasQ = q:match("%S") ~= nil
        local sumGs, sumIlvl, scoredCount, ilvlCount, minGs, maxGs = 0, 0, 0, 0, nil, 0
        st.roster = {}

        for i = 1, #onlineMembers do
            local m = onlineMembers[i]
            local matchMax = (not st.maxLevelOnly) or (effectiveMaxLvl <= 0) or (m.level >= effectiveMaxLvl)
            local matchQ = (not hasQ)
                or m.name:lower():find(q, 1, true) ~= nil
                or m.rankName:lower():find(q, 1, true) ~= nil
                or m.zone:lower():find(q, 1, true) ~= nil
                or (m.publicNote ~= "" and m.publicNote:lower():find(q, 1, true) ~= nil)
            if (matchMax and matchQ) then
                st.roster[#st.roster + 1] = m
                if (m.gs > 0) then
                    scoredCount = scoredCount + 1
                    sumGs = sumGs + m.gs
                    if (not minGs or m.gs < (minGs --[[@as number]])) then minGs = m.gs end
                    if (m.gs > maxGs) then maxGs = m.gs end
                end
                if (m.ilvl > 0) then
                    ilvlCount = ilvlCount + 1
                    sumIlvl = sumIlvl + m.ilvl
                end
            end
        end

        ---@param a TacoTipGuildRow|table
        ---@param b TacoTipGuildRow|table
        ---@return boolean
        table.sort(st.roster, function(a, b)
            local cmp = 0 ---@type number
            if (st.sort == "level") then
                cmp = (a.level or 0) - (b.level or 0)
            elseif (st.sort == "name") then
                cmp = (a.name < b.name) and -1 or ((a.name > b.name) and 1 or 0)
            elseif (st.sort == "rank") then
                cmp = (a.rankIndex or 99) - (b.rankIndex or 99)
            elseif (st.sort == "zone") then
                cmp = (a.zone < b.zone) and -1 or ((a.zone > b.zone) and 1 or 0)
            elseif (st.sort == "ilvl") then
                cmp = (a.ilvl or 0) - (b.ilvl or 0)
            elseif (st.sort == "gs") then
                cmp = (a.gs or 0) - (b.gs or 0)
            elseif (st.sort == "status") then
                cmp = (a.statusPlain < b.statusPlain) and -1 or ((a.statusPlain > b.statusPlain) and 1 or 0)
            end
            if (cmp == 0) then
                if ((a.gs or 0) ~= (b.gs or 0)) then
                    return (a.gs or 0) > (b.gs or 0)
                end
                return a.name < b.name
            end
            if (st.asc) then
                return cmp < 0
            end
            return cmp > 0
        end)

        local shownOnline = #st.roster
        local avgGs = scoredCount > 0 and math.floor((sumGs / scoredCount) + 0.5) or 0
        local avgIlvl = ilvlCount > 0 and (sumIlvl / ilvlCount) or 0
        local pctScored = shownOnline > 0 and math.floor((scoredCount / shownOnline) * 100 + 0.5) or 0

        kpiOnlineVal:SetText(string.format("|cffb4e634%d|r / %d online",
            #onlineMembers > 0 and #onlineMembers or numOnline, numTotal))
        if (avgGs > 0) then
            local agr, agg, agb = dashGsColor(avgGs)
            kpiAvgGsVal:SetText(string.format("|cff%s%s|r |cff9ba3ae(%s–%s)|r",
                dashHexColor(agr, agg, agb), dashFmtComma(avgGs), dashFmtComma(minGs or 0), dashFmtComma(maxGs)))
        else
            kpiAvgGsVal:SetText("|cff888888No Scores Yet|r")
        end
        kpiAvgIlvlVal:SetText(avgIlvl > 0 and string.format("|cffffffff%.1f|r iLvl", avgIlvl) or "|cff888888--|r")
        kpiScoredVal:SetText(string.format("|cffb4e634%d/%d|r (%d%%)", scoredCount, shownOnline, pctScored))
        ---@type string?
        local motd = nil
        if (type(cGuild) == "table" and type(cGuild.GetMOTD) == "function") then
            local okM, mStr = pcall(cGuild.GetMOTD)
            if (okM and type(mStr) == "string" and not isSecretValue(mStr) and mStr ~= "") then
                motd = mStr
            end
        elseif (type(_G.GetGuildRosterMOTD) == "function") then
            local okM, mStr = pcall(_G.GetGuildRosterMOTD)
            if (okM and type(mStr) == "string" and not isSecretValue(mStr) and mStr ~= "") then
                motd = mStr
            end
        end
        guildHint:SetText(string.format("|cffffd100<%s>|r · Online only", st.guildName))
        if (motd) then
            local shortMotd = #motd > 48 and (motd:sub(1, 45) .. "...") or motd
            statusFooter:SetText(string.format("%d/%d online · MOTD: %s", shownOnline, numTotal, shortMotd))
        else
            statusFooter:SetText(string.format("Showing %d online member(s) of %d total · Right-click to whisper",
                shownOnline, numTotal))
        end
        updateSortHeaderLabels()
        renderRows()
    end

    ---@param onlyMax boolean
    local function setMaxLevelMode(onlyMax)
        st.maxLevelOnly = onlyMax
        allOnlineBtn:SetFlatColors((not onlyMax) and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            (not onlyMax) and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        maxLvlBtn:SetFlatColors(onlyMax and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
            onlyMax and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        st.offset = 0
        scrollBar:SetValue(0)
        refreshGuildRoster()
    end

    allOnlineBtn:SetScript("OnMouseDown", function() setMaxLevelMode(false) end)
    maxLvlBtn:SetScript("OnMouseDown", function() setMaxLevelMode(true) end)

    do
        local guildSearchSeq = 0
        ---@param self EditBox
        local function onGuildSearchChanged(self)
            local txt = self:GetText() or ""
            searchHint:SetShown(txt == "")
            searchClearBtn:SetShown(txt ~= "")
            if (txt ~= st.search) then
                st.search = txt
                st.offset = 0
                scrollBar:SetValue(0)
                guildSearchSeq = guildSearchSeq + 1
                local seq = guildSearchSeq
                local timerAfter = _G.C_Timer and _G.C_Timer.After
                if (txt == "" or type(timerAfter) ~= "function") then
                    refreshGuildRoster()
                else
                    pcall(timerAfter, 0.10, function()
                        if (seq == guildSearchSeq) then
                            refreshGuildRoster()
                        end
                    end)
                end
            end
        end
        searchBox:SetScript("OnTextChanged", onGuildSearchChanged)
    end
    searchBox:SetScript("OnEditFocusGained", function()
        searchHint:Hide()
        searchWrap:SetFlatColors(DASH_THEME.inputBg or { 0.05, 0.06, 0.08, 0.98 }, DASH_THEME.borderAccent)
    end)
    ---@param self EditBox
    local function onGuildSearchFocusLost(self)
        searchWrap:SetFlatColors(DASH_THEME.inputBg or { 0.05, 0.06, 0.08, 0.98 }, DASH_THEME.borderSubtle)
        if ((self:GetText() or "") == "") then searchHint:Show() end
    end
    searchBox:SetScript("OnEditFocusLost", onGuildSearchFocusLost)
    ---@param self EditBox
    local function onGuildSearchEnter(self)
        self:ClearFocus()
    end
    searchBox:SetScript("OnEnterPressed", onGuildSearchEnter)
    ---@param self EditBox
    local function onGuildSearchEscape(self)
        self:SetText("")
        self:ClearFocus()
    end
    searchBox:SetScript("OnEscapePressed", onGuildSearchEscape)

    for _, h in ipairs(sortHeaders) do
        h:SetScript("OnClick", ---@param self Frame|{ sortKey: string }
            function(self)
                if (st.sort == self.sortKey) then
                    st.asc = not st.asc
                else
                    st.sort = self.sortKey
                    st.asc = (self.sortKey == "name" or self.sortKey == "rank" or self.sortKey == "zone" or self.sortKey == "status")
                end
                st.offset = 0
                scrollBar:SetValue(0)
                refreshGuildRoster()
            end)
    end

    refreshBtn:SetScript("OnMouseDown", function()
        requestRosterRefresh(true)
        refreshGuildRoster()
    end)

    copyBtn:SetScript("OnMouseDown", function()
        if (not st.guildName) then
            statusFooter:SetText("|cff9ba3aeJoin a guild to export a guild summary.|r")
            return
        end
        if (#st.roster == 0) then
            statusFooter:SetText("|cff9ba3aeNo online members in current view to copy.|r")
            return
        end
        local lines = {
            string.format("**TacoTip <%s> Online Guild Summary**", st.guildName or "Guild"),
            string.format("- Online Shown: %d | Avg GS: %s | Avg iLvl: %s",
                #st.roster, kpiAvgGsVal:GetText() or "--", kpiAvgIlvlVal:GetText() or "--"),
        }
        for i = 1, #st.roster do
            local d = st.roster[i]
            lines[#lines + 1] = string.format("- [Lv.%d %s] %s (%s) — GS: %s | iLvl: %.1f | %s",
                d.level or 0, d.rankName or "-", d.name or "Unknown", d.zone or "-",
                d.gs > 0 and dashFmtComma(d.gs) or "--", d.ilvl or 0, d.statusPlain or "Online")
        end
        dashShowCopySummaryModal(frame, st.popup, "|cffa8ff28Online Guild Summary (Press Ctrl+C to Copy)|r", lines)
    end)

    scrollBar:SetScript("OnValueChanged", function(...)
        local value = select(2, ...) --[[@as number]]
        st.offset = math.floor(value + 0.5)
        renderRows()
    end)
    listFrame:EnableMouseWheel(true)
    listFrame:SetScript("OnMouseWheel", function(...)
        local delta = (select(2, ...)) --[[@as number]] --[[@as number]]
        local maxScroll = math.max(0, #st.roster - st.visible)
        st.offset = math.max(0, math.min(maxScroll, st.offset - delta))
        scrollBar:SetValue(st.offset)
    end)

    guildContainer.Refresh = refreshGuildRoster
    return guildContainer
end

local WHATS_NEW_RELEASES

local function createDashboard()
    local DASH_WIN_W = 1120
    local DASH_WIN_H = 680
    local SIDEBAR_W = 178
    local DASH_CARD_W = 864
    -- v1.1.9 two-column grid for toggle-only sections: two half-width pill
    -- cards per row (428px cells, 8px gutter), descriptions wrap to a second
    -- line inside the taller 54px grid card.
    local GRID_GAP = 8
    local GRID_W = math.floor((DASH_CARD_W - GRID_GAP) / 2)
    local GRID_X2 = GRID_W + GRID_GAP
    local GRID_H = 54

    local frame = CreateFrame("Frame", "TacoTipDashboard", UIParent)
    frame:SetSize(DASH_WIN_W, DASH_WIN_H)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", ---@param self Frame
        function(self)
            animateFrameStop(self)
            self:StartMoving()
        end)
    frame:SetScript("OnDragStop", ---@param self Frame
        function(self)
            self:StopMovingOrSizing()
            if (TT and TT.SnapToPixel and self.GetLeft and self.GetBottom and self.ClearAllPoints and self.SetPoint) then
                local left, bottom = self:GetLeft(), self:GetBottom()
                if (type(left) == "number" and type(bottom) == "number") then
                    self:ClearAllPoints()
                    self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
                        TT:SnapToPixel(left, UIParent), TT:SnapToPixel(bottom, UIParent))
                end
            end
        end)
    paintFlatBox(frame, DASH_THEME.windowBg, DASH_THEME.borderAccent)
    frame:Hide()
    if (_G.UISpecialFrames) then
        tinsert(_G.UISpecialFrames, "TacoTipDashboard")
    end

    -- Top Header Bar (Height 62 for clean GearScore progress bar breathing room)
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(62)
    paintFlatBox(header, DASH_THEME.headerBg)

    local headerTopGlow = header:CreateTexture(nil, "OVERLAY")
    headerTopGlow:SetHeight(2)
    headerTopGlow:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
    headerTopGlow:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
    if (type(headerTopGlow.SetColorTexture) == "function") then
        headerTopGlow:SetColorTexture(DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 0.92)
    else
        headerTopGlow:SetTexture(WHITE8X8)
        headerTopGlow:SetVertexColor(DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 0.92)
    end

    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetSize(48, 48)
    logo:SetPoint("LEFT", header, "LEFT", 10, 0)
    logo:SetTexture(LOGO_TEXTURE_PATH)

    local titleBox = CreateFrame("Frame", nil, header)
    titleBox:SetSize(310, 48)
    titleBox:SetPoint("LEFT", logo, "RIGHT", 10, 0)

    local title = titleBox:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("LEFT", titleBox, "LEFT", 0, 0)
    title:SetPoint("RIGHT", titleBox, "RIGHT", 0, 0)
    title:SetJustifyH("LEFT")
    title:SetText("|cffffffffTACO|cffffb81cT|cff7be046I|cff2ecc71P|r  |cffb4e634" ..
        addOnVersion .. "|r · |cff9ba3ae" .. getClientFamilyDisplayLabel() .. "|r")

    local close = createFlatActionCard(header, 28, 24, "X", "danger", function() animateHideFrame(frame) end,
        "Close", "Close the dashboard (ESC also works).")
    close:SetPoint("RIGHT", header, "RIGHT", -10, 0)

    ---@param tex Texture
    ---@param r number
    ---@param g number
    ---@param b number
    ---@param a number?
    local function setSolidColor(tex, r, g, b, a)
        if (not tex) then return end
        if (type(tex.SetColorTexture) == "function") then
            tex:SetColorTexture(r, g, b, a or 1)
        else
            tex:SetTexture(WHITE8X8)
            tex:SetVertexColor(r, g, b, a or 1)
        end
        if (TT and TT.SnapTextureToPixelGrid) then
            TT:SnapTextureToPixelGrid(tex)
        end
    end

    -- Header Overall GearScore Progression Tracking Bar (0 GS -> Client Max BiS Cap)
    local HEADER_PROG_MAX_PINS = 18
    local headerProg = CreateFrame("Button", nil, header)
    headerProg:SetPoint("LEFT", titleBox, "RIGHT", 12, 0)
    headerProg:SetPoint("RIGHT", close, "LEFT", -16, 0)
    headerProg:SetHeight(48)
    headerProg:EnableMouse(true)

    local hProgLeft = headerProg:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hProgLeft:SetPoint("TOPLEFT", headerProg, "TOPLEFT", 2, -1)
    hProgLeft:SetJustifyH("LEFT")
    hProgLeft:SetText("|cffffd100GS Progress|r")

    local hProgRight = headerProg:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hProgRight:SetPoint("TOPRIGHT", headerProg, "TOPRIGHT", -2, -1)
    hProgRight:SetJustifyH("RIGHT")
    hProgRight:SetText("0 / 1400 GS (0%)")

    local hProgTrack = CreateFrame("Frame", nil, headerProg)
    hProgTrack:SetPoint("TOPLEFT", headerProg, "TOPLEFT", 0, -16)
    hProgTrack:SetPoint("TOPRIGHT", headerProg, "TOPRIGHT", 0, -16)
    hProgTrack:SetHeight(16)
    paintFlatBox(hProgTrack, { 0.05, 0.06, 0.08, 0.98 }, DASH_THEME.borderSubtle)

    local hProgStageBands = {}
    for b = 1, #TT.FOREVER_GS_SECTIONS do
        local band = hProgTrack:CreateTexture(nil, "BORDER")
        setSolidColor(band, 0.2, 0.2, 0.2, 0.08)
        band:Hide()
        hProgStageBands[b] = band
    end

    local hProgFill = hProgTrack:CreateTexture(nil, "ARTWORK")
    hProgFill:SetPoint("TOPLEFT", hProgTrack, "TOPLEFT", 1, -1)
    hProgFill:SetPoint("BOTTOMLEFT", hProgTrack, "BOTTOMLEFT", 1, 1)
    hProgFill:SetWidth(1)
    setSolidColor(hProgFill, 0.18, 0.72, 0.40, 0.92)
    hProgFill:Hide()

    local hProgSheen = hProgTrack:CreateTexture(nil, "ARTWORK", nil, 1)
    hProgSheen:SetPoint("TOPLEFT", hProgFill, "TOPLEFT", 0, 0)
    hProgSheen:SetPoint("TOPRIGHT", hProgFill, "TOPRIGHT", 0, 0)
    hProgSheen:SetHeight(2)
    setSolidColor(hProgSheen, 1.0, 1.0, 1.0, 0.24)
    hProgSheen:Hide()

    local hProgCursor = hProgTrack:CreateTexture(nil, "OVERLAY")
    hProgCursor:SetSize(2, 16)
    hProgCursor:SetPoint("RIGHT", hProgFill, "RIGHT", 0, 0)
    setSolidColor(hProgCursor, DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 0.98)
    hProgCursor:Hide()

    local hProgPeak = hProgTrack:CreateTexture(nil, "OVERLAY")
    hProgPeak:SetSize(2, 16)
    setSolidColor(hProgPeak, 1.0, 0.78, 0.12, 0.65)
    hProgPeak:Hide()

    local hProgBracketTicks = {}
    for b = 1, 6 do
        local div = hProgTrack:CreateTexture(nil, "OVERLAY")
        div:SetSize(1, 14)
        setSolidColor(div, 1, 1, 1, 0.18)
        hProgBracketTicks[b] = div
    end

    local hProgLabelLayer = CreateFrame("Frame", nil, hProgTrack)
    hProgLabelLayer:SetAllPoints(hProgTrack)
    hProgLabelLayer:SetFrameLevel(clampFrameLevel(hProgTrack:GetFrameLevel() + 2))

    hProgTrack._foreverLabels = {}
    for b = 1, #TT.FOREVER_GS_SECTIONS do
        local fl = hProgLabelLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fl:SetJustifyH("CENTER")
        if (fl.SetShadowOffset) then fl:SetShadowOffset(1, -1) end
        if (fl.SetShadowColor) then fl:SetShadowColor(0, 0, 0, 0.95) end
        fl:SetText(TT.FOREVER_GS_SECTIONS[b].label)
        fl:Hide()
        hProgTrack._foreverLabels[b] = fl
    end

    local hProgMinLabel = headerProg:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hProgMinLabel:SetPoint("BOTTOMLEFT", headerProg, "BOTTOMLEFT", 2, 1)
    hProgMinLabel:SetText("0 GS")

    local hProgHintLabel = headerProg:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hProgHintLabel:SetPoint("BOTTOM", headerProg, "BOTTOM", 0, 1)
    hProgHintLabel:SetText("Hover ticks for snapshots · Click to view")

    local hProgMaxLabel = headerProg:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hProgMaxLabel:SetPoint("BOTTOMRIGHT", headerProg, "BOTTOMRIGHT", -2, 1)
    hProgMaxLabel:SetText("1400 GS Max")

    local hProgSnapTicks = {}
    for idx = 1, HEADER_PROG_MAX_PINS do
        local pin = CreateFrame("Button", nil, hProgTrack)
        pin:SetSize(9, 16)
        pin:SetFrameLevel(hProgTrack:GetFrameLevel() + 3)
        pin:EnableMouse(true)
        pin:Hide()

        local line = pin:CreateTexture(nil, "OVERLAY")
        line:SetSize(2, 14)
        line:SetPoint("CENTER", pin, "CENTER", 0, 0)
        line:SetTexture(WHITE8X8)
        line:SetVertexColor(0.35, 0.94, 0.86, 0.90)
        pin._line = line

        pin:SetScript("OnEnter", function(self)
            self._line:SetSize(3, 16)
            self._line:SetVertexColor(1.0, 0.84, 0.15, 1.0)
            local snap = self._snapData --[[@as TacoTipProgressionSnapshot?]]
            if (snap and GameTooltip) then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
                GameTooltip:ClearLines()
                local tierHex = (snap.tierColorHex or "FFFFD100") --[[@as string]]
                GameTooltip:AddLine(string.format("Snapshot #%d · |c%sLv.%d %s|r",
                    self._snapIndex or 1, tierHex, snap.level or 1, snap.title or "Gear"), 1, 0.82, 0.1)
                local dateFn = _G.date
                if (snap.time and snap.time > 0) then
                    local dtStr = (type(dateFn) == "function")
                        and tostring(dateFn("%Y-%m-%d %H:%M", snap.time))
                        or tostring(snap.time)
                    GameTooltip:AddDoubleLine("Recorded:", dtStr, 0.65, 0.70, 0.78, 0.9, 0.9, 0.9)
                end
                local capVal = self._barCap or 1400
                local sGS = tonumber(snap.totalGS) or 0
                local pct = (capVal > 0) and math.floor((sGS / capVal) * 100 + 0.5) or 0
                GameTooltip:AddDoubleLine("GearScore:",
                    string.format("|cffffd100%d|r / %d GS (%d%%)", sGS, capVal, pct),
                    0.65, 0.70, 0.78, 1, 1, 1)
                if ((tonumber(snap.avgILvl) or 0) > 0) then
                    GameTooltip:AddDoubleLine("Avg Item Level:",
                        string.format("%d", math.floor(snap.avgILvl or 0)),
                        0.65, 0.70, 0.78, 1, 1, 1)
                end
                if (snap.equippedCount and snap.totalSlots) then
                    GameTooltip:AddDoubleLine("Equipped Slots:",
                        string.format("%d / %d", snap.equippedCount, snap.totalSlots),
                        0.65, 0.70, 0.78, 1, 1, 1)
                end
                if (snap.slotName or snap.newLink) then
                    local itemPart = (snap.newLink or "Update") --[[@as string]]
                    local deltaTxt = (snap.deltaGS and snap.deltaGS ~= 0)
                        and string.format(" (%+d GS)", snap.deltaGS) or ""
                    GameTooltip:AddLine("Milestone: |cffffd100" .. tostring(snap.slotName or "Gear")
                        .. "|r " .. tostring(itemPart) .. "|cffb4e634" .. deltaTxt .. "|r", 1, 1, 1, true)
                end
                local curGS = self._currentScore or 0
                local diffNow = curGS - sGS
                local diffColor = (diffNow > 0) and "|cffb4e634" or (diffNow < 0 and "|cffff6b6b" or "|cff9ba3ae")
                GameTooltip:AddLine(string.format("Compared to Now: %s%+d GS|r", diffColor, diffNow), 0.85, 0.85, 0.85)
                GameTooltip:Show()
            end
        end)
        pin:SetScript("OnLeave", function(self)
            self._line:SetSize(2, 14)
            if (self._isPeak) then
                self._line:SetVertexColor(1.0, 0.82, 0.15, 0.95)
            else
                self._line:SetVertexColor(0.35, 0.94, 0.86, 0.90)
            end
            if (GameTooltip) then
                GameTooltip:Hide()
            end
        end)
        pin:SetScript("OnClick", function()
            if (frame.SelectTab) then
                frame:SelectTab("progression")
            end
        end)

        hProgSnapTicks[idx] = pin
    end

    headerProg:SetScript("OnEnter", function(self)
        if (hProgTrack.SetFlatColors) then
            hProgTrack:SetFlatColors(nil, DASH_THEME.borderAccent)
        end
        if (GameTooltip) then
            local rec = (TT and TT.GetPlayerProgression and TT:GetPlayerProgression() or {}) --[[@as TacoTipProgressionRecord]]
            local curGS = rec.currentScore or 0
            local peakGS = math.max(curGS, rec.peakScore or 0)
            ---@type number, number
            local cap, bracketSize = 1400, 200
            if (TT.GetGearScoreProgressCap) then
                cap, bracketSize = TT:GetGearScoreProgressCap(curGS, peakGS)
            end
            local lvl = (TT.GetGearLevelInfo and TT:GetGearLevelInfo(curGS) or { level = 1, title = "Novice" }) --[[@as table]]
            local pct = (cap > 0) and math.min(100, math.floor((curGS / cap) * 100 + 0.5)) or 0
            local gsGlobal = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
            local tierLabel = "Starter"
            local r, g, b = 1, 1, 1
            if (gsGlobal and gsGlobal.GetQuality) then
                local qr, qg, qb, qDesc = gsGlobal:GetQuality(curGS)
                r, g, b = qr or 1, qg or 1, qb or 1
                if (qDesc and qDesc ~= "") then
                    tierLabel = qDesc
                end
            end
            local remaining = math.max(0, cap - curGS)
            local snaps = self._snapCount or 0
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("Overall GearScore Progression", 1, 0.82, 0.1)
            GameTooltip:AddDoubleLine("Current / Best-in-Game Cap:",
                string.format("%d / %d GS (%d%%)", curGS, cap, pct), 0.7, 0.75, 0.82, r, g, b)
            GameTooltip:AddDoubleLine("Remaining to Max Cap:",
                string.format("%d GS", remaining), 0.7, 0.75, 0.82, 1, 1, 1)
            GameTooltip:AddDoubleLine("Quality Tier:",
                string.format("%s (%d GS/tier)", tierLabel, bracketSize), 0.7, 0.75, 0.82, r, g, b)
            GameTooltip:AddDoubleLine("Gear Level / Avg iLvl:",
                string.format("Lv.%d %s · iLvl %d", lvl.level or 1, lvl.title or "Novice",
                    math.floor(rec.avgItemLevel or 0)), 0.7, 0.75, 0.82, 1, 1, 1)
            if (CI and CI.IsForever and CI:IsForever() and TT and TT.GetForeverProgressSection) then
                local foreverCap = math.max(1500, peakGS)
                if (foreverCap > 1500) then
                    foreverCap = math.ceil(foreverCap / 200) * 200
                end
                local fSec, _, fIdx = TT:GetForeverProgressSection(curGS, foreverCap)
                local list = TT.FOREVER_GS_SECTIONS
                local rangeTxt = (list and fIdx == #list)
                    and string.format("%d+ GS", fSec.minGS)
                    or string.format("%d–%d GS", fSec.minGS, fSec.maxGS)
                GameTooltip:AddDoubleLine("Forever Progression Stage:",
                    string.format("|c%s%s|r (%s)", fSec.hex, fSec.label, rangeTxt),
                    0.7, 0.75, 0.82, 1, 1, 1)
                local nextSec = (list and type(fIdx) == "number") and list[fIdx + 1] or nil
                if (nextSec) then
                    GameTooltip:AddDoubleLine("Next Stage:",
                        string.format("+%d GS to |c%s%s|r (%d GS)",
                            math.max(0, nextSec.minGS - curGS), nextSec.hex, nextSec.label, nextSec.minGS),
                        0.7, 0.75, 0.82, 0.9, 0.9, 0.9)
                end
                GameTooltip:AddLine(
                    "Forever Stages: Leveling (0–550) · Pre-Raid (550–800) · Tier 1 (800–1000) · Tier 2 (1000–1180) · Tier 3 (1180–1300) · ??? (1300+)",
                    0.68, 0.76, 0.88, true)
            end
            GameTooltip:AddDoubleLine("All-Time Peak / Snapshots:",
                string.format("%d GS · %d pin(s)", peakGS, snaps), 0.7, 0.75, 0.82, 0.35, 0.94, 0.86)
            GameTooltip:AddLine(
                "Hover any vertical cyan/gold line on the bar to inspect past snapshot stats. Click bar to open Progression.",
                0.65, 0.7, 0.78, true)
            GameTooltip:Show()
        end
    end)
    headerProg:SetScript("OnLeave", function()
        if (hProgTrack.SetFlatColors) then
            hProgTrack:SetFlatColors(nil, DASH_THEME.borderSubtle)
        end
        if (GameTooltip) then
            GameTooltip:Hide()
        end
    end)
    headerProg:SetScript("OnClick", function()
        if (frame.SelectTab) then
            frame:SelectTab("progression")
        end
    end)

    local refreshingHeaderProgress = false
    frame.RefreshHeaderProgress = function()
        if (refreshingHeaderProgress) then
            return
        end
        if (not (TT.GetPlayerProgression and TT.GetGearLevelInfo)) then
            return
        end
        refreshingHeaderProgress = true
        local rec = TT:GetPlayerProgression() --[[@as TacoTipProgressionRecord]]
        local curGS = tonumber(rec.currentScore) or 0
        if (TT.EvaluatePlayerEquipment) then
            local gsMod = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
            local liveGS = nil
            if (type(gsMod) == "table" and type(gsMod.GetScore) == "function") then
                local okLive, rawLive = pcall(gsMod.GetScore, gsMod, "player")
                if (okLive and type(rawLive) == "number" and rawLive > 0) then
                    liveGS = math.floor(rawLive + 0.5)
                end
            end
            if (curGS <= 0 or (liveGS and liveGS ~= curGS)) then
                local hasBaseline = (type(rec.snapshots) == "table" and next(rec.snapshots) ~= nil)
                pcall(TT.EvaluatePlayerEquipment, TT, not hasBaseline)
                rec = TT:GetPlayerProgression() --[[@as TacoTipProgressionRecord]]
                curGS = tonumber(rec.currentScore) or 0
            end
        end
        refreshingHeaderProgress = false
        local peakGS = math.max(curGS, tonumber(rec.peakScore) or 0)
        ---@type number, number
        local cap, bracketSize = 1400, 200
        if (TT.GetGearScoreProgressCap) then
            cap, bracketSize = TT:GetGearScoreProgressCap(curGS, peakGS)
        end
        local lvl = TT:GetGearLevelInfo(curGS) --[[@as table]]
        local isForeverBar = (CI and CI.IsForever and CI:IsForever() and TT.GetForeverProgressSection ~= nil) or false
        local fSec, fRatio, fIdx
        if (isForeverBar) then
            cap = math.max(1500, peakGS)
            if (cap > 1500) then
                cap = math.ceil(cap / 200) * 200
            end
            fSec, fRatio, fIdx = TT:GetForeverProgressSection(curGS, cap)
        end
        local tierHex = lvl.tierColorHex or "FFFFD100"
        local pct = (cap > 0) and math.min(100, math.max(0, math.floor((curGS / cap) * 100 + 0.5))) or 0

        if (isForeverBar and fSec) then
            hProgLeft:SetText(string.format("|cffffd100Overall Gear|r · |c%s%s|r · |c%sLv.%d %s|r",
                fSec.hex, fSec.label, tierHex, lvl.level or 1, lvl.title or "Novice"))
            hProgMaxLabel:SetText("Lvl · Pre · T1 · T2 · T3 · ???")
        else
            hProgLeft:SetText(string.format("|cffffd100Overall Gear|r · |c%sLv.%d %s|r",
                tierHex, lvl.level or 1, lvl.title or "Novice"))
            hProgMaxLabel:SetText(string.format("%d GS BiS Cap", cap))
        end
        hProgRight:SetText(string.format("|c%s%d|r / %d GS (|cffffd100%d%%|r)",
            tierHex, curGS, cap, pct))
        hProgMinLabel:SetText("0 GS")

        local trackW = (hProgTrack.GetWidth and hProgTrack:GetWidth()) or 0
        if (trackW < 100) then
            trackW = 680
        end
        local innerW = math.max(10, trackW - 2)
        local ratio = (isForeverBar and fRatio or ((cap > 0) and math.min(1, math.max(0, curGS / cap)) or 0)) --[[@as number]]
        if (curGS > 0) then
            local fillW = math.min(innerW, math.max(2, math.floor(innerW * ratio + 0.5)))
            hProgFill:SetWidth(fillW)
            hProgFill:Show()
            hProgSheen:Show()
            hProgCursor:Show()
        else
            hProgFill:SetWidth(1)
            hProgFill:Hide()
            hProgSheen:Hide()
            hProgCursor:Hide()
        end

        local gsGlobal = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
        local r, g, b = 0.18, 0.72, 0.40
        if (curGS > 0 and gsGlobal and gsGlobal.GetQuality) then
            local qr, qg, qb = gsGlobal:GetQuality(curGS)
            if (qr and qg and qb) then
                r, g, b = qr, qg, qb
            end
        elseif (curGS == 0) then
            r, g, b = 0.35, 0.38, 0.44
        end
        hProgFill:SetVertexColor(r, g, b, 0.88)

        if (peakGS > curGS and cap > 0) then
            local peakRatio = isForeverBar and select(2, TT:GetForeverProgressSection(peakGS, cap)) or
                math.min(1, peakGS / cap)
            local peakX = math.min(innerW - 1, math.max(1, math.floor(innerW * peakRatio + 0.5)))
            hProgPeak:ClearAllPoints()
            hProgPeak:SetPoint("LEFT", hProgTrack, "LEFT", peakX, 0)
            hProgPeak:Show()
        else
            hProgPeak:Hide()
        end

        local sections = TT.FOREVER_GS_SECTIONS
        if (isForeverBar and sections) then
            for idx = 1, #sections - 1 do
                local tick = hProgBracketTicks[idx]
                local sec = sections[idx]
                if (tick and sec) then
                    local divX = math.floor(innerW * sec.maxPct + 0.5)
                    tick:ClearAllPoints()
                    tick:SetPoint("LEFT", hProgTrack, "LEFT", divX, 0)
                    tick:SetVertexColor(0.95, 0.82, 0.32, 0.48)
                    tick:Show()
                elseif (tick) then
                    tick:Hide()
                end
            end
            for idx = #sections, #hProgBracketTicks do
                if (hProgBracketTicks[idx]) then
                    hProgBracketTicks[idx]:Hide()
                end
            end
            for idx = 1, #sections do
                local sec = sections[idx]
                local band = hProgStageBands[idx]
                if (band and sec) then
                    local x1 = 1 + math.floor(innerW * sec.minPct + 0.5)
                    local x2 = 1 + math.floor(innerW * sec.maxPct + 0.5)
                    band:ClearAllPoints()
                    band:SetPoint("TOPLEFT", hProgTrack, "TOPLEFT", x1, -1)
                    band:SetPoint("BOTTOMLEFT", hProgTrack, "BOTTOMLEFT", x1, 1)
                    band:SetWidth(math.max(1, x2 - x1))
                    band:SetVertexColor(sec.r or 0.5, sec.g or 0.5, sec.b or 0.5, (idx == fIdx) and 0.18 or 0.06)
                    band:Show()
                end
                local fl = (hProgTrack._foreverLabels and hProgTrack._foreverLabels[idx]) --[[@as FontString?]]
                if (fl and sec) then
                    local midX = math.floor(innerW * ((sec.minPct + sec.maxPct) * 0.5) + 0.5)
                    fl:ClearAllPoints()
                    fl:SetPoint("CENTER", hProgTrack, "LEFT", midX, 0)
                    if (idx == fIdx) then
                        fl:SetText("|c" .. sec.hex .. sec.label .. "|r")
                    else
                        fl:SetText("|cff9aa3b2" .. sec.label .. "|r")
                    end
                    fl:Show()
                end
            end
        else
            for idx = 1, #hProgStageBands do
                if (hProgStageBands[idx]) then
                    hProgStageBands[idx]:Hide()
                end
            end
            for idx = 1, #(hProgTrack._foreverLabels or {}) do
                if (hProgTrack._foreverLabels[idx]) then
                    hProgTrack._foreverLabels[idx]:Hide()
                end
            end
            for bracketIdx = 1, 6 do
                local threshold = bracketIdx * bracketSize
                local tick = hProgBracketTicks[bracketIdx]
                if (tick and cap > 0 and threshold < cap) then
                    local divX = math.floor(innerW * (threshold / cap) + 0.5)
                    tick:ClearAllPoints()
                    tick:SetPoint("LEFT", hProgTrack, "LEFT", divX, 0)
                    tick:SetVertexColor(1, 1, 1, 0.14)
                    tick:Show()
                elseif (tick) then
                    tick:Hide()
                end
            end
        end

        local snaps = (TT.GetProgressionBarSnapshots and TT:GetProgressionBarSnapshots(HEADER_PROG_MAX_PINS)) or {}
        headerProg._snapCount = #snaps
        hProgHintLabel:SetText(#snaps > 0
            and string.format("%d snapshot(s) · Hover ticks for stats", #snaps)
            or "Hover bar for stats · Click to open Progression")
        for idx = 1, HEADER_PROG_MAX_PINS do
            local pin = hProgSnapTicks[idx]
            local snap = snaps[idx] --[[@as TacoTipProgressionSnapshot?]]
            if (pin and snap and cap > 0) then
                local sGS = tonumber(snap.totalGS) or 0
                local sRatio = isForeverBar and select(2, TT:GetForeverProgressSection(sGS, cap)) or
                    math.min(1, math.max(0, sGS / cap))
                local pinX = math.min(innerW, math.max(1, math.floor(innerW * sRatio + 0.5)))
                pin._snapData = snap
                pin._snapIndex = idx
                pin._barCap = cap
                pin._currentScore = curGS
                pin._isPeak = (sGS >= peakGS and peakGS > 0)
                if (pin._isPeak) then
                    pin._line:SetVertexColor(1.0, 0.82, 0.15, 0.95)
                else
                    pin._line:SetVertexColor(0.35, 0.94, 0.86, 0.90)
                end
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", hProgTrack, "LEFT", pinX, 0)
                pin:Show()
            elseif (pin) then
                pin._snapData = nil
                pin:Hide()
            end
        end
    end

    frame._headerProg = headerProg
    frame._headerProgTicks = hProgSnapTicks
    if (hProgTrack.SetScript) then
        hProgTrack:SetScript("OnSizeChanged", function()
            if (frame.IsShown and frame:IsShown() and frame.RefreshHeaderProgress) then
                frame:RefreshHeaderProgress()
            end
        end)
    end
    frame._headerProgFill = hProgFill
    frame._headerProgRightText = hProgRight

    -- Left Sidebar (178px wide, larger readable tab buttons)
    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 31)
    sidebar:SetWidth(SIDEBAR_W)
    paintFlatBox(sidebar, DASH_THEME.sidebarBg)

    local headerBorderLine = header:CreateTexture(nil, "BORDER")
    headerBorderLine:SetHeight(1)
    headerBorderLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerBorderLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    setSolidColor(headerBorderLine, DASH_THEME.borderSubtle[1], DASH_THEME.borderSubtle[2],
        DASH_THEME.borderSubtle[3], DASH_THEME.borderSubtle[4] or 0.9)

    local sidebarBorderLine = sidebar:CreateTexture(nil, "BORDER")
    sidebarBorderLine:SetWidth(1)
    sidebarBorderLine:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, 0)
    sidebarBorderLine:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)
    setSolidColor(sidebarBorderLine, DASH_THEME.borderSubtle[1], DASH_THEME.borderSubtle[2],
        DASH_THEME.borderSubtle[3], DASH_THEME.borderSubtle[4] or 0.9)

    -- Right Content Area (Fills full remaining width & height down to footer)
    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 12, -10)
    content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 34)

    -- Bottom Persistent Footer (Sleek: 30px height)
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    footer:SetHeight(30)
    paintFlatBox(footer, DASH_THEME.headerBg)

    local footerBorderLine = footer:CreateTexture(nil, "BORDER")
    footerBorderLine:SetHeight(1)
    footerBorderLine:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
    footerBorderLine:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 0)
    setSolidColor(footerBorderLine, DASH_THEME.borderSubtle[1], DASH_THEME.borderSubtle[2],
        DASH_THEME.borderSubtle[3], DASH_THEME.borderSubtle[4] or 0.9)

    local hint = footer:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("LEFT", footer, "LEFT", 14, 0)
    hint:SetText("/tt · ESC to close")

    local footerStatusText = footer:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footerStatusText:SetPoint("LEFT", hint, "RIGHT", 14, 0)
    footerStatusText:SetJustifyH("LEFT")
    footerStatusText:SetText("|cff7be046●|r Engine Ready")
    frame._footerStatusText = footerStatusText

    local moveCard = createFlatActionCard(footer, 125, 22, "Move Tooltip", "emerald", function()
        showTooltipMover()
    end, "Move Tooltip", "Show the live tooltip mover so you can drag and save a custom tooltip position.")
    moveCard:SetPoint("RIGHT", footer, "RIGHT", -12, 0)

    local resetArmed = false
    local resetCard
    resetCard = createFlatActionCard(footer, 145, 22, "Reset Configuration", "danger", ---@param self TacoTipFlatButton
        function(self)
            if (not resetArmed) then
                resetArmed = true
                self.text:SetText("|cffffd100Confirm Reset?|r")
                self:SetFlatColors({ 0.35, 0.12, 0.10, 1.0 }, DASH_THEME.borderAmber)
                if (type(_G.C_Timer) == "table" and type(_G.C_Timer.After) == "function") then
                    pcall(_G.C_Timer.After, 4, function()
                        if (resetArmed and self and self.text) then
                            resetArmed = false
                            self.text:SetText("Reset Configuration")
                            self:SetFlatColors({ 0.16, 0.11, 0.11, 0.96 }, DASH_THEME.borderSubtle)
                        end
                    end)
                end
                return
            end
            resetArmed = false
            self.text:SetText("Reset Configuration")
            self:SetFlatColors({ 0.16, 0.11, 0.11, 0.96 }, DASH_THEME.borderSubtle)
            resetCfg()
            if (TT.RefreshOptionsUI) then TT:RefreshOptionsUI() end
            if (frame.RefreshAll) then frame:RefreshAll() end
            print("|cff59f0dcTacoTip:|r Configuration restored to defaults.")
        end, "Reset Configuration",
        "Click once to arm, then click again to restore every TacoTip setting to its default.")
    resetCard:SetPoint("RIGHT", moveCard, "LEFT", -8, 0)
    resetCard:HookScript("OnLeave", function(self)
        ---@cast self TacoTipFlatFrame
        if (resetArmed) then
            self:SetFlatColors({ 0.35, 0.12, 0.10, 1.0 }, DASH_THEME.borderAmber)
        end
    end)

    local changelogFooterBtn = createFlatActionCard(footer, 98, 22, "Changelog", "plain", function()
        if (frame.SelectTab) then
            frame:SelectTab("changelog")
        end
    end, "Changelog", "View the latest TacoTip release notes and changelog (/tt changelog).")
    changelogFooterBtn:SetPoint("RIGHT", resetCard, "LEFT", -8, 0)

    -- Sidebar Search Box (Flat obsidian input with lime focus border)
    local searchWrap = CreateFrame("Frame", nil, sidebar) --[[@as TacoTipFlatFrame]]
    searchWrap:SetSize(158, 24)
    searchWrap:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, -10)
    paintFlatBox(searchWrap, DASH_THEME.inputBg, DASH_THEME.borderSubtle)

    local searchBox = CreateFrame("EditBox", "TacoTipDashboardSearch", searchWrap)
    searchBox:SetPoint("TOPLEFT", searchWrap, "TOPLEFT", 7, -1)
    searchBox:SetPoint("BOTTOMRIGHT", searchWrap, "BOTTOMRIGHT", -22, 1)
    searchBox:SetAutoFocus(false)
    searchBox:SetFontObject("GameFontHighlightSmall")

    local searchPlaceholder = searchBox:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    searchPlaceholder:SetPoint("LEFT", searchBox, "LEFT", 1, 0)
    searchPlaceholder:SetText("Search settings...")

    local searchClearBtn = createFlatActionCard(searchWrap, 18, 18, "x", "plain", function()
        searchBox:SetText("")
        searchBox:ClearFocus()
    end, "Clear Search", "Reset the settings search filter.")
    searchClearBtn:SetPoint("RIGHT", searchWrap, "RIGHT", -3, 0)
    searchClearBtn:Hide()

    -- Shared floating picker menu for flat dropdown rows (avoids UIDropDownMenu taint)
    local pickerPopup = CreateFrame("Frame", nil, frame)
    pickerPopup:SetFrameStrata("FULLSCREEN_DIALOG")
    pickerPopup:SetFrameLevel(clampFrameLevel(frame:GetFrameLevel() + 20))
    pickerPopup:EnableMouse(true)
    pickerPopup:EnableMouseWheel(true)
    paintFlatBox(pickerPopup, DASH_THEME.headerBg, DASH_THEME.borderAccent)
    pickerPopup:Hide()
    local pickerPopupRows = {}
    local pickerPopupChoices = {}
    local pickerPopupOffset = 0
    local pickerPopupMaxRows = 9
    local pickerPopupOnSelect = nil
    local pickerPopupSelected = nil

    local function renderPickerPopup()
        local total = #pickerPopupChoices
        local maxOffset = math.max(0, total - pickerPopupMaxRows)
        if (pickerPopupOffset > maxOffset) then pickerPopupOffset = maxOffset end
        if (pickerPopupOffset < 0) then pickerPopupOffset = 0 end
        local visible = math.min(total, pickerPopupMaxRows)
        local h = math.max(28, visible * 22 + 8)
        pickerPopup:SetSize(250, h)
        for i = 1, pickerPopupMaxRows do
            local row = pickerPopupRows[i]
            if (not row) then
                row = CreateFrame("Button", nil, pickerPopup) --[[@as TacoTipFlatButton]]
                row:SetSize(238, 20)
                row:SetPoint("TOPLEFT", pickerPopup, "TOPLEFT", 6, -4 - (i - 1) * 22)
                paintFlatBox(row, DASH_THEME.cardBg, DASH_THEME.headerBg)
                local txt = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                txt:SetPoint("LEFT", row, "LEFT", 8, 0)
                txt:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                txt:SetJustifyH("LEFT")
                row.txt = txt
                row:SetScript("OnEnter", function(self)
                    ---@cast self TacoTipFlatButton
                    self:SetFlatColors(DASH_THEME.cardHoverBg, DASH_THEME.borderAccent)
                end)
                row:SetScript("OnLeave", function(self)
                    ---@cast self TacoTipFlatButton
                    local sel = (self._choice and self._choice.value == pickerPopupSelected)
                    self:SetFlatColors(sel and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
                        sel and DASH_THEME.borderAccent or DASH_THEME.headerBg)
                end)
                row:SetScript("OnClick", function(self)
                    local ch = self._choice
                    pickerPopup:Hide()
                    if (ch and pickerPopupOnSelect) then
                        safeCall(pickerPopupOnSelect, ch.value, ch)
                    end
                end)
                pickerPopupRows[i] = row
            end
            local ch = pickerPopupChoices[pickerPopupOffset + i]
            if (ch) then
                row._choice = ch
                local sel = (ch.value == pickerPopupSelected)
                row.txt:SetText((sel and "|cffa8ff28► " or "") ..
                    tostring(ch.text or ch.value or "") .. (sel and "|r" or ""))
                row:SetFlatColors(sel and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
                    sel and DASH_THEME.borderAccent or DASH_THEME.headerBg)
                row:Show()
            else
                row._choice = nil
                row:Hide()
            end
        end
    end
    pickerPopup:SetScript("OnMouseWheel", function(...)
        local delta = (select(2, ...)) --[[@as number]]
        pickerPopupOffset = pickerPopupOffset - delta * 2
        renderPickerPopup()
    end)

    ---@param anchorFrame Frame
    ---@param choices table[]?
    ---@param selectedVal TacoTipValue?
    ---@param onSelect fun(val: TacoTipValue?, choice: table)?
    local function openFlatPickerMenu(anchorFrame, choices, selectedVal, onSelect)
        if (pickerPopup:IsShown() and pickerPopup._anchor == anchorFrame) then
            pickerPopup:Hide()
            return
        end
        pickerPopup._anchor = anchorFrame
        pickerPopupChoices = choices or {}
        pickerPopupSelected = selectedVal
        pickerPopupOnSelect = onSelect
        pickerPopupOffset = 0
        for idx, ch in ipairs(pickerPopupChoices) do
            if (ch.value == selectedVal) then
                pickerPopupOffset = math.max(0, idx - 4)
                break
            end
        end
        pickerPopup:ClearAllPoints()
        pickerPopup:SetPoint("TOPRIGHT", anchorFrame, "BOTTOMRIGHT", 0, -2)
        renderPickerPopup()
        pickerPopup:Show()
    end

    ---@class TacoTipDashToggle : TacoTipFlatFrame
    ---@field SetChecked fun(self: TacoTipDashToggle, checked: boolean)
    ---@field GetChecked fun(self: TacoTipDashToggle): boolean
    ---@field SetDisabled fun(self: TacoTipDashToggle, disabled: boolean, reason?: string)
    ---@field SetStatusBadge fun(self: TacoTipDashToggle, badgeText?: string, descOverride?: string, tooltipOverride?: string)

    ---@class TacoTipDashSlider : TacoTipFlatFrame
    ---@field SetValueSilently fun(self: TacoTipDashSlider, val: number)
    ---@field SetValue fun(self: TacoTipDashSlider, val: number)
    ---@field GetValue fun(self: TacoTipDashSlider): number
    ---@field SetDisabled fun(self: TacoTipDashSlider, disabled: boolean, reason?: string)

    ---@class TacoTipDashChoice : TacoTipFlatFrame
    ---@field SetValue fun(self: TacoTipDashChoice, val: TacoTipValue?)
    ---@field SetDisabled fun(self: TacoTipDashChoice, disabled: boolean, reason?: string)

    ---@class TacoTipDashPicker : TacoTipFlatFrame
    ---@field RefreshValue fun(self: TacoTipDashPicker)
    ---@field SetDisabled fun(self: TacoTipDashPicker, disabled: boolean, reason?: string)

    ---@class TacoTipDashColorRow : TacoTipFlatFrame
    ---@field _resetBtn TacoTipFlatFrame
    ---@field RefreshColor fun(self: TacoTipDashColorRow)

    ---@class TacoTipDashOffsetRow : TacoTipFlatFrame
    ---@field RefreshOffsets fun(self: TacoTipDashOffsetRow)
    ---@field SetDisabled fun(self: TacoTipDashOffsetRow, disabled: boolean, reason?: string)

    -- Helper: Animated Pill Toggle Switch Card (with optional status badge)
    ---@param parent Frame
    ---@param titleText string?
    ---@param descText string?
    ---@param initialVal boolean?
    ---@param onToggle fun(val: boolean)?
    ---@param cardWidth number?
    ---@return TacoTipDashToggle
    local function createPillToggle(parent, titleText, descText, initialVal, onToggle, cardWidth)
        local cardW = cardWidth or DASH_CARD_W
        local isGridCard = cardW < DASH_CARD_W
        local card = CreateFrame("Frame", nil, parent) --[[@as TacoTipDashToggle]]
        card:SetSize(cardW, isGridCard and GRID_H or 42)
        card._grid = isGridCard or nil
        card._gridWidth = isGridCard and cardW or nil
        card:EnableMouse(true)
        paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local t = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -6)
        t:SetText(titleText or "")

        local badge = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        badge:SetPoint("LEFT", t, "RIGHT", 8, 0)
        badge:SetText("")
        badge:Hide()

        local d = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
        d:SetPoint("RIGHT", card, "RIGHT", -68, 0)
        d:SetJustifyH("LEFT")
        if (isGridCard and type(d.SetWordWrap) == "function") then
            d:SetWordWrap(true)
        end
        d:SetText(descText or "")

        local pill = CreateFrame("Frame", nil, card) --[[@as TacoTipFlatFrame]]
        pill:SetSize(42, 20)
        pill:SetPoint("RIGHT", card, "RIGHT", -14, 0)
        paintFlatBox(pill, { 0.14, 0.16, 0.18, 1 }, { 0.24, 0.26, 0.29, 1 })

        local knob = pill:CreateTexture(nil, "ARTWORK")
        knob:SetTexture(WHITE8X8)
        knob:SetSize(14, 14)

        local slideGroup, slideTrans
        if (type(knob.CreateAnimationGroup) == "function") then
            local okAnim, ag = pcall(knob.CreateAnimationGroup, knob)
            if (okAnim and ag and type(ag.CreateAnimation) == "function") then
                local okTr, tr = pcall(ag.CreateAnimation, ag, "Translation")
                if (okTr and tr) then
                    tr:SetDuration(0.12)
                    if (tr.SetSmoothing) then tr:SetSmoothing("OUT") end
                    slideGroup = ag
                    slideTrans = tr
                end
            end
        end

        local isChecked = initialVal and true or false
        ---@type boolean
        local isDisabled = false
        ---@type string?
        local disabledReason = nil
        ---@type string?
        local statusTooltip = nil
        local baseDesc = descText or ""

        ---@param animate boolean?
        local function updatePill(animate)
            if (isDisabled) then return end
            if (isChecked) then
                pill:SetFlatColors({ 0.62, 0.96, 0.16, 0.95 }, DASH_THEME.borderAccent)
                knob:ClearAllPoints()
                knob:SetPoint("RIGHT", pill, "RIGHT", -3, 0)
                knob:SetVertexColor(0.06, 0.08, 0.05, 1)
            else
                pill:SetFlatColors({ 0.14, 0.16, 0.18, 1 }, { 0.24, 0.26, 0.29, 1 })
                knob:ClearAllPoints()
                knob:SetPoint("LEFT", pill, "LEFT", 3, 0)
                knob:SetVertexColor(0.58, 0.62, 0.66, 1)
            end
            if (animate and slideGroup and slideTrans and slideTrans.SetOffset) then
                slideTrans:SetOffset(isChecked and -14 or 14, 0)
                slideGroup:Stop()
                slideGroup:Play()
            end
        end
        updatePill(false)

        card:SetScript("OnEnter", ---@param self Frame
            function(self)
                if (isDisabled) then
                    if (disabledReason) then
                        showHoverTooltip(self, titleText, "|cffff8080" .. disabledReason .. "|r")
                    end
                    return
                end
                self:SetFlatColors(DASH_THEME.cardHoverBg, DASH_THEME.borderAccent)
                if (statusTooltip) then
                    showHoverTooltip(self, titleText, statusTooltip)
                end
            end)
        card:SetScript("OnLeave", function(self)
            if (isDisabled) then
                if (disabledReason and GameTooltip) then GameTooltip:Hide() end
                return
            end
            if (statusTooltip and GameTooltip) then GameTooltip:Hide() end
            self:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        end)
        card:SetScript("OnMouseDown", function()
            if (isDisabled) then return end
            isChecked = not isChecked
            updatePill(true)
            if (onToggle) then
                safeCall(onToggle, isChecked)
            end
        end)

        ---@param _ TacoTipFlatFrame
        ---@param val boolean?
        card.SetChecked = function(_, val)
            isChecked = val and true or false
            updatePill(false)
        end
        card.GetChecked = function() return isChecked end
        ---@param _ TacoTipFlatFrame
        ---@param badgeText string?
        ---@param descOverride string?
        ---@param tooltipOverride string?
        card.SetStatusBadge = function(_, badgeText, descOverride, tooltipOverride)
            if (badgeText and badgeText ~= "") then
                badge:SetText("|cffa8ff28[" .. badgeText .. "]|r")
                badge:Show()
                d:SetText(descOverride or baseDesc)
                statusTooltip = tooltipOverride
            else
                badge:SetText("")
                badge:Hide()
                d:SetText(baseDesc)
                statusTooltip = nil
            end
        end
        ---@param _ TacoTipFlatFrame
        ---@param disabled boolean
        ---@param reason string?
        card.SetDisabled = function(_, disabled, reason)
            isDisabled = disabled and true or false
            disabledReason = reason
            if (isDisabled) then
                t:SetTextColor(DASH_THEME.textDisabled[1], DASH_THEME.textDisabled[2], DASH_THEME.textDisabled[3])
                d:SetTextColor(DASH_THEME.textDisabled[1], DASH_THEME.textDisabled[2], DASH_THEME.textDisabled[3])
                pill:SetFlatColors({ 0.11, 0.12, 0.13, 0.8 }, { 0.19, 0.21, 0.23, 0.8 })
                knob:SetVertexColor(0.35, 0.38, 0.40, 0.8)
            else
                t:SetTextColor(DASH_THEME.textPrimary[1], DASH_THEME.textPrimary[2], DASH_THEME.textPrimary[3])
                d:SetTextColor(DASH_THEME.textMuted[1], DASH_THEME.textMuted[2], DASH_THEME.textMuted[3])
                updatePill(false)
            end
        end
        card._badge = badge
        card._pill = pill
        card.searchText = strlower((titleText or "") .. " " .. (descText or ""))
        return card
    end

    -- v1.1.9: half-width pill toggle for two-column toggle grids. Same
    -- card, callbacks, and search text as createPillToggle; registerRow
    -- pairs grid cards two per row inside their section.
    ---@param parent Frame
    ---@param titleText string?
    ---@param descText string?
    ---@param initialVal boolean?
    ---@param onToggle fun(val: boolean)?
    ---@return TacoTipDashToggle
    local function createGridPillToggle(parent, titleText, descText, initialVal, onToggle)
        return createPillToggle(parent, titleText, descText, initialVal, onToggle, GRID_W)
    end

    -- Helper: Flat Progress-Bar Slider Card (click/drag track, wheel step, inline numeric edit, right-click default reset)
    ---@param parent Frame
    ---@param titleText string?
    ---@param descText string?
    ---@param minVal number
    ---@param maxVal number
    ---@param step number
    ---@param initialVal number?
    ---@param onValueChange fun(val: number)?
    ---@param formatVal (fun(val: number): string)?
    ---@param defaultVal number?
    ---@return TacoTipDashSlider
    local function createDashboardSlider(parent, titleText, descText, minVal, maxVal, step, initialVal, onValueChange,
                                         formatVal, defaultVal)
        local card = CreateFrame("Frame", nil, parent) --[[@as TacoTipDashSlider]]
        card:SetSize(DASH_CARD_W, 48)
        card:EnableMouse(true)
        paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local modDot = card:CreateTexture(nil, "ARTWORK")
        modDot:SetTexture(WHITE8X8)
        modDot:SetSize(4, 14)
        modDot:SetPoint("TOPLEFT", card, "TOPLEFT", 5, -7)
        modDot:SetVertexColor(DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 0.95)
        modDot:Hide()

        local t = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -6)
        t:SetText(titleText or "")

        local d = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
        d:SetPoint("RIGHT", card, "RIGHT", -250, 0)
        d:SetJustifyH("LEFT")
        d:SetText(descText or "")

        local valBox = CreateFrame("Frame", nil, card) --[[@as TacoTipFlatFrame]]
        valBox:SetSize(62, 22)
        valBox:SetPoint("RIGHT", card, "RIGHT", -12, 0)
        paintFlatBox(valBox, DASH_THEME.inputBg, DASH_THEME.borderSubtle)

        local valEdit = CreateFrame("EditBox", nil, valBox)
        valEdit:SetPoint("TOPLEFT", valBox, "TOPLEFT", 4, -1)
        valEdit:SetPoint("BOTTOMRIGHT", valBox, "BOTTOMRIGHT", -4, 1)
        valEdit:SetAutoFocus(false)
        valEdit:SetFontObject("GameFontHighlightSmall")
        valEdit:SetJustifyH("CENTER")

        local track = CreateFrame("Frame", nil, card) --[[@as TacoTipFlatFrame]]
        track:SetSize(166, 14)
        track:SetPoint("RIGHT", valBox, "LEFT", -10, 0)
        track:EnableMouse(true)
        track:EnableMouseWheel(true)
        paintFlatBox(track, { 0.048, 0.052, 0.060, 1.0 }, DASH_THEME.borderSubtle)

        local fillBar = CreateFrame("StatusBar", nil, track)
        fillBar:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1)
        fillBar:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", -1, 1)
        fillBar:SetStatusBarTexture(WHITE8X8)
        fillBar:SetStatusBarColor(0.62, 0.96, 0.16, 0.92)
        fillBar:SetMinMaxValues(minVal, maxVal)

        local gloss = fillBar:CreateTexture(nil, "OVERLAY")
        gloss:SetHeight(2)
        gloss:SetPoint("TOPLEFT", fillBar, "TOPLEFT", 0, 0)
        gloss:SetPoint("TOPRIGHT", fillBar, "TOPRIGHT", 0, 0)
        gloss:SetTexture(WHITE8X8)
        gloss:SetVertexColor(0.88, 1.0, 0.62, 0.34)

        local cap = track:CreateTexture(nil, "OVERLAY")
        cap:SetSize(3, 16)
        cap:SetTexture(WHITE8X8)
        cap:SetVertexColor(0.92, 1.0, 0.72, 1.0)

        local stepSize = step or 1
        local currentVal = (initialVal or minVal) --[[@as number]]
        local isDisabled = false
        local isDragging = false
        local disabledReason = nil

        ---@param v number?
        ---@return number
        local function snapValue(v)
            local clamped = math.max(minVal, math.min(maxVal, tonumber(v) or minVal))
            local snapped = minVal + math.floor(((clamped - minVal) / stepSize) + 0.5) * stepSize
            snapped = math.max(minVal, math.min(maxVal, snapped))
            if (stepSize < 1) then
                snapped = math.floor(snapped * 1000 + 0.5) / 1000
            end
            return snapped
        end

        ---@param v number
        ---@return string
        local function formatDisplay(v)
            if (formatVal) then
                return tostring(formatVal(v))
            end
            return tostring(v)
        end

        ---@param v number
        local function updateVisuals(v)
            currentVal = snapValue(v)
            fillBar:SetValue(currentVal)
            local span = math.max(0.0001, maxVal - minVal)
            local ratio = math.max(0, math.min(1, (currentVal - minVal) / span))
            local trackW = (track.GetWidth and track:GetWidth()) or 166
            local innerW = math.max(2, trackW - 2)
            local capX = math.max(1, math.min(innerW, math.floor(innerW * ratio + 0.5)))
            cap:ClearAllPoints()
            cap:SetPoint("CENTER", track, "LEFT", capX + 1, 0)
            if (not (valEdit.HasFocus and valEdit:HasFocus())) then
                valEdit:SetText(formatDisplay(currentVal))
            end
            if (defaultVal ~= nil) then
                if (math.abs(currentVal - snapValue(defaultVal)) > 0.0001) then
                    modDot:Show()
                else
                    modDot:Hide()
                end
            end
        end

        ---@param nextV number
        ---@param fireCallback boolean?
        local function commitValue(nextV, fireCallback)
            local snapped = snapValue(nextV)
            local changed = math.abs(snapped - currentVal) > 0.0001
            updateVisuals(snapped)
            if (fireCallback and changed and not isDisabled and onValueChange) then
                safeCall(onValueChange, snapped)
            end
        end

        local function valueFromCursor()
            local getCursor = _G.GetCursorPosition
            if (type(getCursor) ~= "function") then return currentVal end
            local cx = getCursor()
            local scale = (track.GetEffectiveScale and track:GetEffectiveScale()) or 1
            local left = track.GetLeft and track:GetLeft()
            local width = (track.GetWidth and track:GetWidth()) or 0
            if (type(left) ~= "number" or width <= 0) then return currentVal end
            local ratio = math.max(0, math.min(1, ((cx / scale) - left) / width))
            return minVal + ratio * (maxVal - minVal)
        end

        updateVisuals(currentVal)

        track:SetScript("OnEnter", function()
            if (isDisabled) then return end
            track:SetFlatColors({ 0.060, 0.070, 0.068, 1.0 }, DASH_THEME.borderAccent)
            cap:SetVertexColor(1, 1, 1, 1)
            if (defaultVal ~= nil) then
                showHoverTooltip(track, titleText,
                    "Drag bar, scroll wheel, or click value to type.\n|cffa8ff28Right-click|r bar to reset to default (" ..
                    formatDisplay(defaultVal) .. ").")
            end
        end)
        track:SetScript("OnLeave", function()
            if (not isDragging) then
                track:SetFlatColors({ 0.048, 0.052, 0.060, 1.0 }, DASH_THEME.borderSubtle)
                cap:SetVertexColor(0.92, 1.0, 0.72, 1.0)
            end
            if (GameTooltip) then GameTooltip:Hide() end
        end)
        track:SetScript("OnMouseDown", function(self, button)
            if (isDisabled) then return end
            if (button == "RightButton" and defaultVal ~= nil) then
                commitValue(defaultVal, true)
                return
            end
            if (button ~= "LeftButton") then return end
            isDragging = true
            commitValue(valueFromCursor(), true)
            self:SetScript("OnUpdate", function()
                if (not isDragging) then
                    self:SetScript("OnUpdate", nil)
                    return
                end
                commitValue(valueFromCursor(), true)
            end)
        end)
        track:SetScript("OnMouseUp",
            ---@param self TacoTipFlatFrame
            function(self)
                if (isDragging) then
                    isDragging = false
                    self:SetScript("OnUpdate", nil)
                    track:SetFlatColors({ 0.048, 0.052, 0.060, 1.0 }, DASH_THEME.borderSubtle)
                end
            end)
        track:SetScript("OnHide",
            ---@param self TacoTipFlatFrame
            function(self)
                if (isDragging) then
                    isDragging = false
                    self:SetScript("OnUpdate", nil)
                    track:SetFlatColors({ 0.048, 0.052, 0.060, 1.0 }, DASH_THEME.borderSubtle)
                end
            end)
        track:SetScript("OnMouseWheel", function(...)
            local delta = (select(2, ...)) --[[@as number]]
            if (isDisabled) then return end
            local mult = (type(_G.IsShiftKeyDown) == "function" and _G.IsShiftKeyDown()) and 5 or 1
            commitValue(currentVal + delta * stepSize * mult, true)
        end)

        ---@param self EditBox
        valEdit:SetScript("OnEditFocusGained", function(self)
            if (isDisabled) then
                self:ClearFocus()
                return
            end
            valBox:SetFlatColors(DASH_THEME.inputBg, DASH_THEME.borderAccent)
            self:SetText(tostring(currentVal))
            if (self.HighlightText) then self:HighlightText() end
        end)
        ---@param self EditBox
        valEdit:SetScript("OnEditFocusLost", function(self)
            valBox:SetFlatColors(DASH_THEME.inputBg, DASH_THEME.borderSubtle)
            self:SetText(formatDisplay(currentVal))
        end)
        ---@param self EditBox
        valEdit:SetScript("OnEnterPressed", function(self)
            local raw = self:GetText() or ""
            local num = tonumber((raw:gsub("[^%d%.%-]", "")))
            if (num ~= nil) then
                commitValue(num, true)
            end
            self:ClearFocus()
            self:SetText(formatDisplay(currentVal))
        end)
        ---@param self EditBox
        valEdit:SetScript("OnEscapePressed", function(self)
            self:SetText(formatDisplay(currentVal))
            self:ClearFocus()
        end)

        card:SetScript("OnEnter", ---@param self Frame
            function(self)
                if (isDisabled) then
                    if (disabledReason) then
                        showHoverTooltip(self, titleText, "|cffff8080" .. disabledReason .. "|r")
                    end
                    return
                end
                self:SetFlatColors(DASH_THEME.cardHoverBg, DASH_THEME.borderAccent)
            end)
        card:SetScript("OnLeave", function(self)
            if (isDisabled and disabledReason and GameTooltip) then
                GameTooltip:Hide()
            end
            self:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        end)

        ---@param _ TacoTipFlatFrame
        ---@param v number
        card.SetValueSilently = function(_, v)
            updateVisuals(v)
        end
        ---@param _ TacoTipFlatFrame
        ---@param v number
        card.SetValue = function(_, v)
            updateVisuals(v)
        end
        card.GetValue = function() return currentVal end
        ---@param _ TacoTipFlatFrame
        ---@param disabled boolean
        ---@param reason string?
        card.SetDisabled = function(_, disabled, reason)
            isDisabled = disabled and true or false
            disabledReason = reason
            if (isDisabled) then
                isDragging = false
                track:SetScript("OnUpdate", nil)
                t:SetTextColor(DASH_THEME.textDisabled[1], DASH_THEME.textDisabled[2], DASH_THEME.textDisabled[3])
                d:SetTextColor(DASH_THEME.textDisabled[1], DASH_THEME.textDisabled[2], DASH_THEME.textDisabled[3])
                valEdit:SetTextColor(DASH_THEME.textDisabled[1], DASH_THEME.textDisabled[2], DASH_THEME.textDisabled[3])
                fillBar:SetStatusBarColor(0.32, 0.36, 0.34, 0.7)
                card:SetAlpha(0.55)
            else
                t:SetTextColor(DASH_THEME.textPrimary[1], DASH_THEME.textPrimary[2], DASH_THEME.textPrimary[3])
                d:SetTextColor(DASH_THEME.textMuted[1], DASH_THEME.textMuted[2], DASH_THEME.textMuted[3])
                valEdit:SetTextColor(DASH_THEME.textPrimary[1], DASH_THEME.textPrimary[2], DASH_THEME.textPrimary[3])
                fillBar:SetStatusBarColor(0.62, 0.96, 0.16, 0.92)
                card:SetAlpha(1.0)
            end
        end
        card._progressFill = fillBar
        card._valueEditBox = valEdit
        card._track = track
        card.searchText = strlower((titleText or "") .. " " .. (descText or ""))
        return card
    end

    -- Helper: Connected Segmented Pill Choice Row
    ---@param parent Frame
    ---@param titleText string?
    ---@param descText string?
    ---@param choices table[]
    ---@param initialVal TacoTipValue?
    ---@param onSelect fun(val: TacoTipValue?)?
    ---@param btnWidth number?
    ---@return TacoTipDashChoice
    local function createFlatChoiceRow(parent, titleText, descText, choices, initialVal, onSelect, btnWidth)
        local card = CreateFrame("Frame", nil, parent) --[[@as TacoTipDashChoice]]
        card:SetSize(DASH_CARD_W, 48)
        card:EnableMouse(true)
        paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local bw = btnWidth or 54
        local segW = #choices * bw + 4
        local rightPad = segW + 22

        local t = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -7)
        t:SetText(titleText or "")

        local d = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
        d:SetPoint("RIGHT", card, "RIGHT", -rightPad, 0)
        d:SetJustifyH("LEFT")
        d:SetText(descText or "")

        local segWrap = CreateFrame("Frame", nil, card) --[[@as TacoTipFlatFrame]]
        segWrap:SetSize(segW, 26)
        segWrap:SetPoint("RIGHT", card, "RIGHT", -12, 0)
        paintFlatBox(segWrap, DASH_THEME.inputBg, DASH_THEME.borderSubtle)

        ---@type TacoTipFlatFrame[]
        local choiceBtns = {}
        local isDisabled = false
        local disabledReason = nil
        local currentVal = initialVal --[[@as TacoTipValue?]]

        local function refreshBtns()
            card:SetAlpha(isDisabled and 0.48 or 1.0)
            for _, btn in ipairs(choiceBtns) do
                local active = (currentVal == btn._val)
                if (active) then
                    btn:SetFlatColors(DASH_THEME.cardActiveBg, DASH_THEME.borderAccent)
                    btn.txt:SetText("|cffa8ff28" .. btn._label .. "|r")
                else
                    btn:SetFlatColors({ 0.08, 0.085, 0.095, 0.9 }, { 0.14, 0.15, 0.17, 0.8 })
                    btn.txt:SetText("|cffb0b8c4" .. btn._label .. "|r")
                end
            end
        end

        for idx = #choices, 1, -1 do
            local ch = choices[idx]
            local btn = CreateFrame("Frame", nil, segWrap) --[[@as TacoTipFlatFrame]]
            btn:SetSize(bw, 22)
            btn:EnableMouse(true)
            paintFlatBox(btn, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
            if (idx == #choices) then
                btn:SetPoint("RIGHT", segWrap, "RIGHT", -2, 0)
            else
                btn:SetPoint("RIGHT", choiceBtns[1], "LEFT", 0, 0)
            end
            local txt = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
            btn.txt = txt
            btn._val = ch.value --[[@as TacoTipValue?]]
            btn._label = ch.label --[[@as string]]
            btn:SetScript("OnEnter",
                ---@param self TacoTipFlatFrame
                function(self)
                    if (isDisabled) then return end
                    self:SetFlatColors(DASH_THEME.cardHoverBg, DASH_THEME.borderAccent)
                end)
            btn:SetScript("OnLeave", function() refreshBtns() end)
            btn:SetScript("OnMouseDown", function()
                if (isDisabled) then return end
                currentVal = ch.value
                refreshBtns()
                if (onSelect) then safeCall(onSelect, ch.value) end
            end)
            table.insert(choiceBtns, 1, btn)
        end

        card:SetScript("OnEnter", ---@param self Frame
            function(self)
                if (isDisabled and disabledReason) then
                    showHoverTooltip(self, titleText, "|cffff8080" .. disabledReason .. "|r")
                end
            end)
        card:SetScript("OnLeave", function()
            if (isDisabled and disabledReason and GameTooltip) then GameTooltip:Hide() end
        end)

        ---@param _ TacoTipFlatFrame
        ---@param val TacoTipValue?
        card.SetValue = function(_, val)
            currentVal = val
            refreshBtns()
        end
        ---@param _ TacoTipFlatFrame
        ---@param disabled boolean
        ---@param reason string?
        card.SetDisabled = function(_, disabled, reason)
            isDisabled = disabled and true or false
            disabledReason = reason
            refreshBtns()
        end
        refreshBtns()
        card.searchText = strlower((titleText or "") .. " " .. (descText or ""))
        return card
    end

    -- Helper: Flat Dropdown / Cycle Picker Row
    ---@param parent Frame
    ---@param titleText string?
    ---@param descText string?
    ---@param getChoicesFn (fun(): table[])?
    ---@param getValFn (fun(): any)?
    ---@param onSelect fun(val: any, choice: table)?
    ---@return TacoTipDashPicker
    local function createFlatPickerRow(parent, titleText, descText, getChoicesFn, getValFn, onSelect)
        local card = CreateFrame("Frame", nil, parent) --[[@as TacoTipDashPicker]]
        card:SetSize(DASH_CARD_W, 46)
        card:EnableMouse(true)
        paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local t = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -7)
        t:SetText(titleText or "")

        local d = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
        d:SetPoint("RIGHT", card, "RIGHT", -270, 0)
        d:SetJustifyH("LEFT")
        d:SetText(descText or "")

        local nextBtn = createFlatActionCard(card, 22, 24, ">", "plain")
        nextBtn:SetPoint("RIGHT", card, "RIGHT", -12, 0)

        local pickBtn = createFlatActionCard(card, 194, 24, "Default", "plain")
        pickBtn:SetPoint("RIGHT", nextBtn, "LEFT", -4, 0)

        local prevBtn = createFlatActionCard(card, 22, 24, "<", "plain")
        prevBtn:SetPoint("RIGHT", pickBtn, "LEFT", -4, 0)

        local isDisabled = false
        local function refreshValue()
            local choices = (getChoicesFn and getChoicesFn()) or {}
            local cur = (getValFn and getValFn()) --[[@as TacoTipValue?]]
            local label = tostring(cur or "Default")
            for _, ch in ipairs(choices) do
                if (ch.value == cur) then
                    label = ch.text or ch.label or tostring(cur)
                    break
                end
            end
            pickBtn.text:SetText("|cffa8ff28" .. label .. "|r")
            card:SetAlpha(isDisabled and 0.48 or 1.0)
        end

        ---@param dir integer
        local function stepChoice(dir)
            if (isDisabled) then return end
            local choices = (getChoicesFn and getChoicesFn()) or {}
            if (#choices == 0) then return end
            local cur = (getValFn and getValFn()) --[[@as TacoTipValue?]]
            local curIdx = 1
            for idx, ch in ipairs(choices) do
                if (ch.value == cur) then
                    curIdx = idx; break
                end
            end
            local nextIdx = ((curIdx - 1 + dir) % #choices) + 1
            local chosen = choices[nextIdx]
            if (chosen and onSelect) then
                safeCall(onSelect, chosen.value, chosen)
                refreshValue()
            end
        end

        prevBtn:SetScript("OnMouseDown", function() stepChoice(-1) end)
        nextBtn:SetScript("OnMouseDown", function() stepChoice(1) end)
        pickBtn:SetScript("OnMouseDown", function(self)
            if (isDisabled) then return end
            local choices = (getChoicesFn and getChoicesFn()) or {}
            openFlatPickerMenu(self, choices, getValFn and getValFn(), function(val, ch)
                if (onSelect) then safeCall(onSelect, val, ch) end
                refreshValue()
            end)
        end)

        card.RefreshValue = function() refreshValue() end
        ---@param _ TacoTipFlatFrame
        ---@param disabled boolean
        card.SetDisabled = function(_, disabled)
            isDisabled = disabled and true or false
            refreshValue()
        end
        refreshValue()
        card.searchText = strlower((titleText or "") .. " " .. (descText or ""))
        return card
    end

    -- Helper: Flat Color Swatch Row
    ---@param parent Frame
    ---@param titleText string?
    ---@param descText string?
    ---@param getRGB (fun(): number, number, number)?
    ---@param onColorChanged fun(r: number, g: number, b: number)?
    ---@param defaultRGB number[]?
    ---@return TacoTipDashColorRow
    local function createFlatColorRow(parent, titleText, descText, getRGB, onColorChanged, defaultRGB)
        local card = CreateFrame("Frame", nil, parent) --[[@as TacoTipDashColorRow]]
        card:SetSize(DASH_CARD_W, 46)
        paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local t = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -7)
        t:SetText(titleText or "")

        local d = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
        d:SetPoint("RIGHT", card, "RIGHT", -200, 0)
        d:SetJustifyH("LEFT")
        d:SetText(descText or "")

        local swatchBox = CreateFrame("Frame", nil, card) --[[@as TacoTipFlatFrame]]
        swatchBox:SetSize(24, 24)

        local function refreshSwatch()
            local r, g, b = 1, 1, 1
            if (getRGB) then r, g, b = getRGB() end
            swatchBox:SetFlatColors({ r or 1, g or 1, b or 1, 1 }, DASH_THEME.borderAccent)
        end

        local resetColorBtn = createFlatActionCard(card, 54, 24, "Reset", "plain", function()
            if (defaultRGB and onColorChanged) then
                safeCall(onColorChanged, defaultRGB[1], defaultRGB[2], defaultRGB[3])
                refreshSwatch()
            end
        end)
        resetColorBtn:SetPoint("RIGHT", card, "RIGHT", -12, 0)

        local pickColorBtn = createFlatActionCard(card, 86, 24, "Pick Color", "emerald")
        pickColorBtn:SetPoint("RIGHT", resetColorBtn, "LEFT", -6, 0)

        swatchBox:SetPoint("RIGHT", pickColorBtn, "LEFT", -8, 0)
        paintFlatBox(swatchBox, { 1, 1, 1, 1 }, DASH_THEME.borderAccent)
        card._resetBtn = resetColorBtn

        pickColorBtn:SetScript("OnMouseDown", function()
            local r, g, b = 1, 1, 1
            if (getRGB) then r, g, b = getRGB() end
            openColorPicker(r, g, b, function(nr, ng, nb)
                if (onColorChanged) then
                    safeCall(onColorChanged, nr, ng, nb)
                end
                refreshSwatch()
            end)
        end)

        card.RefreshColor = function() refreshSwatch() end
        refreshSwatch()
        card.searchText = strlower((titleText or "") .. " " .. (descText or ""))
        return card
    end

    -- Helper: Callout Notice Box
    ---@param parent Frame
    ---@param iconLabel string?
    ---@param noticeText string?
    ---@param isEmerald boolean?
    ---@param customHeight number?
    ---@return Frame
    local function createNoticeBox(parent, iconLabel, noticeText, isEmerald, customHeight)
        local box = CreateFrame("Frame", nil, parent)
        box:SetSize(DASH_CARD_W, customHeight or 34)
        local borderCol = isEmerald and DASH_THEME.borderEmerald or DASH_THEME.borderGold
        local bgCol = isEmerald and { 0.08, 0.22, 0.14, 0.95 } or { 0.22, 0.17, 0.06, 0.95 }
        paintFlatBox(box, bgCol, borderCol)

        local ic = box:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        ic:SetPoint("LEFT", box, "LEFT", 10, 0)
        ic:SetText(iconLabel or "|cffffd100[TIP]|r")

        local txt = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", ic, "RIGHT", 8, 0)
        txt:SetPoint("RIGHT", box, "RIGHT", -12, 0)
        txt:SetJustifyH("LEFT")
        txt:SetText(noticeText or "")
        return box
    end

    -- Navigation Structure
    local hasExtras = false
    if (type(rawget(_G, "TacoTipExtrasToggleLeaderboard")) == "function")
        or (type(rawget(_G, "TacoTipExtrasDB")) == "table") then
        hasExtras = true
    elseif (type(rawget(_G, "C_AddOns")) == "table" and type(_G.C_AddOns.IsAddOnLoaded) == "function") then
        local ok, loaded = pcall(_G.C_AddOns.IsAddOnLoaded, "TacoTip_Extras")
        if (ok and loaded) then hasExtras = true end
    elseif (type(rawget(_G, "IsAddOnLoaded")) == "function") then
        local ok, loaded = pcall(_G.IsAddOnLoaded, "TacoTip_Extras")
        if (ok and loaded) then hasExtras = true end
    end

    local tabs, tabButtons, tabLabels, tabScrollChildren, tabDefaultHeights = {}, {}, {}, {}, {}
    local tabLayoutEntries = {}
    local activeSectionByTab = {}
    local gridColByTab = {}
    -- v1.1.9: close a half-finished grid row (one cell placed, partner
    -- pending) by advancing the cursor past it. Called before every
    -- full-width row, static row, and section header so a grid section
    -- never bleeds into the next full-width row.
    ---@param tabId string?
    ---@param curY number
    ---@return number
    local function flushGridRow(tabId, curY)
        if (tabId and gridColByTab[tabId] == 1) then
            gridColByTab[tabId] = 0
            return curY - GRID_H - GRID_GAP
        end
        return curY
    end
    local allSearchItems = {}
    local syncControls = {}
    local orderedCategoryIds = {
        "general", "units", "appearance", "portrait", "positioning", "character", "progression", "raid", "guild",
        "diagnostics", "community", "reset"
    }
    if (hasExtras) then
        tinsert(orderedCategoryIds, 10, "extras")
    end

    local applySearch
    local inSearchUpdate = false

    ---@param id string
    local function selectTab(id)
        if (pickerPopup and pickerPopup:IsShown()) then pickerPopup:Hide() end
        for tabId, tab in pairs(tabs) do
            tab:SetShown(tabId == id)
            local btn = tabButtons[tabId]
            if (btn) then
                local isActive = (tabId == id)
                btn:SetFlatColors(isActive and DASH_THEME.cardActiveBg or DASH_THEME.sidebarBg,
                    isActive and DASH_THEME.borderAccent or DASH_THEME.sidebarBg)
                if (btn._accentBar) then
                    btn._accentBar:SetShown(isActive)
                end
                if (btn.text and btn.text.SetTextColor) then
                    if (isActive) then
                        btn.text:SetTextColor(0.96, 1.00, 0.88)
                    else
                        btn.text:SetTextColor(0.76, 0.80, 0.86)
                    end
                end
            end
        end
        -- v1.1.9: alpha-only tab transition (fadeIn keyframes carry no
        -- translate/scale, so LibAnimate never re-anchors the
        -- SetAllPoints page mid-flight). Skipped while the dashboard is
        -- hidden (initial build select) and restored by lib:Stop on hide.
        if (frame:IsShown() and tabs[id]) then
            animateFrame(tabs[id], "fadeIn", { duration = 0.15 })
        end
        frame.activeTab = id
        if (applySearch and not inSearchUpdate) then
            applySearch(true)
        end
        if (id == "diagnostics" and frame.RefreshDiagnostics) then frame:RefreshDiagnostics() end
        if (id == "extras" and frame.RefreshEmbeddedLeaderboard) then frame:RefreshEmbeddedLeaderboard() end
        if (id == "progression" and frame.RefreshProgression) then frame:RefreshProgression() end
        if (id == "raid" and frame.RefreshRaidAudit) then frame:RefreshRaidAudit() end
        if (id == "guild" and frame.RefreshGuildRoster) then frame:RefreshGuildRoster() end
        if (id == "changelog" and frame.RefreshChangelog) then frame:RefreshChangelog() end
    end
    ---@param _ Frame
    ---@param id string
    frame.SelectTab = function(_, id)
        if (id == "leaderboard" and tabs.extras) then
            id = "extras"
        end
        if (tabs[id]) then selectTab(id) end
    end

    local topTabCount = hasExtras and 10 or 9
    local lastTopBottom = -42 - (topTabCount - 1) * 34 - 30
    local sideDivY = lastTopBottom - 8
    local bottomStartY = lastTopBottom - 16

    ---@param id string
    ---@param label string
    ---@param order integer
    ---@param isBottom boolean?
    ---@return Frame
    local function addTab(id, label, order, isBottom)
        local page = CreateFrame("Frame", nil, content)
        page:SetAllPoints(content)
        page:Hide()
        tabs[id] = page
        tabLabels[id] = label

        local yPos
        if (isBottom) then
            yPos = bottomStartY - (order - 1) * 34
        else
            yPos = -42 - (order - 1) * 34
        end
        local btn = createFlatActionCard(sidebar, 158, 30, label, "plain", function() selectTab(id) end)
        btn:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, yPos)
        if (btn.text) then
            btn.text:SetFontObject("GameFontHighlight")
            btn.text:ClearAllPoints()
            btn.text:SetPoint("LEFT", btn, "LEFT", 14, 0)
            btn.text:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
            btn.text:SetJustifyH("LEFT")
        end
        local accentBar = btn:CreateTexture(nil, "OVERLAY")
        setSolidColor(accentBar, DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 1)
        accentBar:SetSize(3, 22)
        accentBar:SetPoint("LEFT", btn, "LEFT", 2, 0)
        accentBar:Hide()
        btn._accentBar = accentBar
        tabButtons[id] = btn
        return page
    end

    -- Subtle sidebar divider line between category tabs and utility tabs
    local sideDiv = sidebar:CreateTexture(nil, "BORDER")
    setSolidColor(sideDiv, 0.24, 0.28, 0.34, 0.8)
    sideDiv:SetSize(156, 1)
    sideDiv:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 11, sideDivY)

    ---@param id string
    ---@param label string
    ---@param titleText string
    ---@param descText string
    ---@param order integer
    ---@param isBottom boolean?
    ---@return TacoTipDashPageFrame, Frame
    local function createScrollCategory(id, label, titleText, descText, order, isBottom)
        ---@class TacoTipDashPageFrame : Frame
        ---@field _scrollHolder? Frame
        ---@field _scrollFrame? ScrollFrame
        ---@field _descText? FontString
        local page = addTab(id, label, order, isBottom) --[[@as TacoTipDashPageFrame]]
        local ph = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        ph:SetPoint("TOPLEFT", page, "TOPLEFT", 4, 0)
        ph:SetText("|cffa8ff28" .. titleText .. "|r")

        local pd = createWrappedText(page, "GameFontHighlightSmall", DASH_CARD_W, descText)
        pd:SetPoint("TOPLEFT", ph, "BOTTOMLEFT", 0, -4)

        local scrollHolder = CreateFrame("Frame", nil, page)
        scrollHolder:SetPoint("TOPLEFT", pd, "BOTTOMLEFT", 0, -8)
        scrollHolder:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -4, 4)

        local scroll, scrollChild = createDashboardScrollPage(scrollHolder)
        tabScrollChildren[id] = scrollChild
        tabLayoutEntries[id] = {}
        page._scrollHolder = scrollHolder
        page._scrollFrame = scroll
        page._descText = pd
        return page, scrollChild
    end

    ---@param scrollChild Frame
    ---@param card TacoTipFlatFrame|Frame
    ---@param tabId string
    ---@param rowY number
    ---@param height number?
    ---@param gap number?
    ---@return number
    local function registerRow(scrollChild, card, tabId, rowY, height, gap)
        local isGrid = card._grid == true
        if (not isGrid) then
            rowY = flushGridRow(tabId, rowY)
        end
        local h = height or (isGrid and GRID_H or 42)
        local g = gap or 8
        local col = 0
        local xOff = 0
        if (isGrid) then
            col = gridColByTab[tabId] or 0
            xOff = (col == 1) and GRID_X2 or 0
        end
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", xOff, rowY)
        card.tabId = tabId
        card.defaultY = rowY
        card._layoutHeight = h
        card._layoutGap = g
        card._scrollChild = scrollChild
        card._sectionHeader = activeSectionByTab[tabId]
        allSearchItems[#allSearchItems + 1] = card
        local list = tabLayoutEntries[tabId]
        if (list) then
            list[#list + 1] = {
                kind = "card",
                frame = card,
                defaultY = rowY,
                defaultX = xOff,
                grid = isGrid or nil,
                height = h,
                gap = g,
                section =
                    activeSectionByTab[tabId]
            }
        end
        if (isGrid) then
            if (col == 1) then
                gridColByTab[tabId] = 0
                return rowY - h - g
            end
            gridColByTab[tabId] = 1
            return rowY
        end
        return rowY - h - g
    end

    ---@param scrollChild Frame
    ---@param card Frame
    ---@param tabId string
    ---@param rowY number
    ---@param height number?
    ---@param gap number?
    ---@return number
    local function registerStaticRow(scrollChild, card, tabId, rowY, height, gap)
        rowY = flushGridRow(tabId, rowY)
        local h = height or 34
        local g = gap or 8
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, rowY)
        ---@cast card TacoTipFlatFrame
        card.defaultY = rowY
        local list = tabLayoutEntries[tabId]
        if (list) then
            list[#list + 1] = { kind = "static", frame = card, defaultY = rowY, height = h, gap = g }
        end
        return rowY - h - g
    end

    ---@param scrollChild Frame
    ---@param headerText string
    ---@param curY number
    ---@param tabId string?
    ---@return number
    local function addSectionHeader(scrollChild, headerText, curY, tabId)
        curY = flushGridRow(tabId, curY)
        local row = CreateFrame("Frame", nil, scrollChild)
        row:SetSize(DASH_CARD_W, 22)
        row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, curY - 4)

        -- v1.1.9: fuller-width presence band so section breaks read at a
        -- glance while scrolling (same 22px row geometry as before).
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(row)
        setSolidColor(bg, 0.10, 0.15, 0.10, 0.55)

        local pill = row:CreateTexture(nil, "ARTWORK")
        pill:SetSize(4, 16)
        pill:SetPoint("LEFT", row, "LEFT", 2, 0)
        setSolidColor(pill, DASH_THEME.lime[1], DASH_THEME.lime[2], DASH_THEME.lime[3], 0.95)

        local h = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        h:SetPoint("LEFT", pill, "RIGHT", 7, 0)
        h:SetText("|cffa8ff28" .. headerText .. "|r")

        local rule = row:CreateTexture(nil, "BORDER")
        rule:SetHeight(1)
        rule:SetPoint("LEFT", h, "RIGHT", 10, 0)
        rule:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        setSolidColor(rule, 0.22, 0.26, 0.22, 0.70)

        row._defaultY = curY - 4
        if (tabId) then
            activeSectionByTab[tabId] = row
            local list = tabLayoutEntries[tabId]
            if (list) then
                list[#list + 1] = { kind = "header", frame = row, defaultY = curY - 4, height = 22, gap = 4 }
            end
        end
        return curY - 26
    end

    local refreshAppearancePreview = nil
    local function onSettingChanged()
        if (modernGetConfig) then modernGetConfig() end
        if (TT.SyncMouseAnchorUpdate) then TT.SyncMouseAnchorUpdate() end
        if (refreshOverlayPositions) then refreshOverlayPositions() end
        if (TT.RefreshOpenUnitTooltip) then TT:RefreshOpenUnitTooltip() end
        if (TT.RefreshShownTooltipAppearance) then TT.RefreshShownTooltipAppearance() end
        if (refreshAppearancePreview) then refreshAppearancePreview() end
    end

    -- ========================================================================
    -- Tab 1: General
    -- ========================================================================
    do
        local _, generalChild = createScrollCategory("general", "General", "General",
            "Choose your tooltip style, language, and core preferences.", 1)
        local gy = 0
        gy = addSectionHeader(generalChild, "Tooltip Style Presets", gy, "general")

        local styleGrid = CreateFrame("Frame", nil, generalChild)
        styleGrid:SetSize(DASH_CARD_W, 112)
        styleGrid.searchText = "tooltip style preset wide compact mini shift detail layout preview"

        local styleCards = {}
        local presets = {
            { value = 1, text = "Wide",            sub = "Always full detail" },
            { value = 2, text = "Compact + Shift", sub = "Compact, SHIFT for full" },
            { value = 3, text = "Compact",         sub = "Always compact" },
            { value = 4, text = "Mini + Shift",    sub = "Mini, SHIFT for full" },
            { value = 5, text = "Mini",            sub = "Always mini" },
        }

        local styleColW = math.floor((DASH_CARD_W - 16) / 3)
        local styleStride = styleColW + 8

        local previewCard = CreateFrame("Frame", nil, styleGrid)
        previewCard:SetSize(styleColW, 50)
        previewCard:SetPoint("TOPLEFT", styleGrid, "TOPLEFT", 2 * styleStride, -56)
        paintFlatBox(previewCard, DASH_THEME.headerBg, DASH_THEME.borderEmerald)

        local previewTitle = previewCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        previewTitle:SetPoint("TOPLEFT", previewCard, "TOPLEFT", 10, -7)
        previewTitle:SetText("|cffb4e634Active Layout Summary|r")

        local previewDesc = previewCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        previewDesc:SetPoint("TOPLEFT", previewTitle, "BOTTOMLEFT", 0, -3)
        previewDesc:SetPoint("RIGHT", previewCard, "RIGHT", -8, 0)
        previewDesc:SetJustifyH("LEFT")

        local function refreshStyleCards()
            local styleVal = TacoTipConfig.tip_style or 2
            for _, c in ipairs(styleCards) do
                local active = (styleVal == c.value)
                c.card:SetFlatColors(active and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
                    active and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
                c.radio:SetText(active and "|cffffd100[X]|r" or "|cff5c6370[ ]|r")
            end
            local modeNames = { [1] = "Wide", [2] = "Compact+Shift", [3] = "Compact", [4] = "Mini+Shift", [5] = "Mini" }
            local parts = { "|cffffd100" .. (modeNames[styleVal] or "Custom") .. "|r" }
            if (TacoTipConfig.show_gs_player) then parts[#parts + 1] = "GS" end
            if (TacoTipConfig.show_talents) then parts[#parts + 1] = "Talents" end
            if (TacoTipConfig.show_guild_name) then parts[#parts + 1] = "Guild" end
            previewDesc:SetText(table.concat(parts, " · "))
        end
        frame._refreshStyleCards = refreshStyleCards

        for i, preset in ipairs(presets) do
            local card = CreateFrame("Frame", nil, styleGrid) --[[@as TacoTipFlatFrame]]
            card:SetSize(styleColW, 50)
            card:EnableMouse(true)
            paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

            local rad = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            rad:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -8)
            rad:SetText("|cff5c6370[ ]|r")

            local lbl = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            lbl:SetPoint("LEFT", rad, "RIGHT", 6, 0)
            lbl:SetText(preset.text)

            local sub = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
            sub:SetPoint("TOPLEFT", rad, "BOTTOMLEFT", 0, -4)
            sub:SetPoint("RIGHT", card, "RIGHT", -8, 0)
            sub:SetJustifyH("LEFT")
            sub:SetText(preset.sub)

            card:SetScript("OnEnter", ---@param self Frame
                function(self)
                    if (TacoTipConfig.tip_style ~= preset.value) then
                        self:SetFlatColors(DASH_THEME.cardHoverBg, DASH_THEME.borderGold)
                    end
                end)
            card:SetScript("OnLeave", function(self)
                local active = (TacoTipConfig.tip_style == preset.value)
                self:SetFlatColors(active and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
                    active and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
            end)
            card:SetScript("OnMouseDown", function()
                TacoTipConfig.tip_style = preset.value
                syncExtrasTooltipStyle(preset.value)
                onSettingChanged()
                refreshStyleCards()
            end)

            local col = (i - 1) % 3
            local row = math.floor((i - 1) / 3)
            card:SetPoint("TOPLEFT", styleGrid, "TOPLEFT", col * styleStride, -row * 56)
            styleCards[i] = { value = preset.value, card = card, radio = rad }
        end
        gy = registerRow(generalChild, styleGrid, "general", gy, 112, 8)

        local noticeShift = createNoticeBox(generalChild, "|cffffd100[TIP]|r",
            "Holding SHIFT dynamically expands Compact and Mini tooltips to full Wide detail.")
        gy = registerStaticRow(generalChild, noticeShift, "general", gy, 34, 8)

        gy = addSectionHeader(generalChild, "Combat Hiding", gy, "general")

        syncControls.hide_in_combat = createPillToggle(generalChild, "Hide Tooltips in Combat",
            "Hide unit tooltips while you are engaged in combat. Enable to unlock the combat modifier key below.",
            TacoTipConfig.hide_in_combat, function(v)
                TacoTipConfig.hide_in_combat = v
                if (syncControls.combat_modifier and syncControls.combat_modifier.SetDisabled) then
                    syncControls.combat_modifier:SetDisabled(not v,
                        "Enable 'Hide Tooltips in Combat' above to use a modifier reveal key.")
                end
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.hide_in_combat, "general", gy)

        syncControls.combat_modifier = createFlatChoiceRow(generalChild,
            "Still Show Hidden Tips when Holding Modifier Key",
            "Hold this key in combat to temporarily reveal unit tooltips.",
            {
                { value = "NONE",  label = "None" },
                { value = "SHIFT", label = "Shift" },
                { value = "CTRL",  label = "Ctrl" },
                { value = "ALT",   label = "Alt" },
            },
            TacoTipConfig.combat_modifier or "NONE",
            function(val)
                TacoTipConfig.combat_modifier = val --[[@as string]]
                onSettingChanged()
            end, 52)
        gy = registerRow(generalChild, syncControls.combat_modifier, "general", gy, 48)

        gy = addSectionHeader(generalChild, "Core Behavior", gy, "general")

        syncControls.show_separators = createGridPillToggle(generalChild, "Section Separators",
            "Draw thin divider lines between logical sections of the tooltip.", TacoTipConfig.show_separators,
            function(v)
                TacoTipConfig.show_separators = v
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.show_separators, "general", gy)

        syncControls.instant_fade = createGridPillToggle(generalChild, "Instant Fade",
            "Fade out unit tooltips immediately when cursor leaves a unit.", TacoTipConfig.instant_fade, ---@param v boolean
            function(v)
                TacoTipConfig.instant_fade = v
                if (updateInstantFadeState) then updateInstantFadeState(v) end
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.instant_fade, "general", gy)

        syncControls.show_minimap = createGridPillToggle(generalChild, "Show Minimap Button",
            "Display the LibDBIcon TacoTip button on your minimap for one-click settings and diagnostics.",
            TacoTipConfig.show_minimap ~= false, ---@param v boolean
            function(v)
                TacoTipConfig.show_minimap = v
                if (TT and TT.SetMinimapIconShown) then
                    TT:SetMinimapIconShown(v)
                end
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.show_minimap, "general", gy)

        syncControls.general_sound = createGridPillToggle(generalChild, "Addon Sound Effects",
            "Play sound effects for TacoTip notifications (such as Gear Level-Up fanfare). Turn off to mute all addon sounds.",
            TacoTipConfig.progression_sound == true, ---@param v boolean
            function(v)
                TacoTipConfig.progression_sound = v
                if (syncControls.progression_sound and syncControls.progression_sound.SetChecked) then
                    syncControls.progression_sound:SetChecked(v)
                end
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.general_sound, "general", gy)

        syncControls.tooltip_scale = createDashboardSlider(generalChild, "Tooltip Scale",
            "Adjust the overall scale of tooltips (50% to 200%).", 0.5, 2.0, 0.05,
            TacoTipConfig.tooltip_scale or 1.0,
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_scale = math.floor(v * 100 + 0.5) / 100
                if (TT.ApplyTooltipScale) then TT:ApplyTooltipScale() end
                onSettingChanged()
            end,
            ---@param v number
            function(v) return math.floor(v * 100 + 0.5) .. "%" end, DEFAULTS.tooltip_scale or 1.0)
        gy = registerRow(generalChild, syncControls.tooltip_scale, "general", gy, 48)

        syncControls.tooltip_delay = createDashboardSlider(generalChild, "Tooltip Delay",
            "Delay in milliseconds before showing unit tooltips.", 0, 1000, 50,
            math.floor((TacoTipConfig.tooltip_delay or 0) * 1000 + 0.5),
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_delay = v / 1000
                onSettingChanged()
            end,
            ---@param v number
            function(v) return tostring(v) .. " ms" end, math.floor((DEFAULTS.tooltip_delay or 0) * 1000 + 0.5))
        gy = registerRow(generalChild, syncControls.tooltip_delay, "general", gy, 48)

        gy = addSectionHeader(generalChild, "Language & Client Tooltips", gy, "general")

        syncControls.locale_override = createFlatPickerRow(generalChild, "Addon Language",
            "Use client default or pick another supported TacoTip locale (/reload required).",
            buildLocaleDropdownChoices,
            ---@return string
            function() return getSavedLocaleOverride() or CLIENT_DEFAULT_LOCALE_VALUE end,
            ---@param val string
            function(val)
                if (val == CLIENT_DEFAULT_LOCALE_VALUE) then
                    TacoTipConfig.locale_override = nil
                else
                    TacoTipConfig.locale_override = val
                end
                print("|cff59f0dcTacoTip:|r " ..
                    (L["OPTIONS_LANGUAGE_RELOAD_HINT"] or "Language preference saved. Reload the UI to apply it."))
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.locale_override, "general", gy, 46)

        syncControls.uber_tooltips = createGridPillToggle(generalChild, "Enhanced Spell & Item Tooltips",
            "Toggle Blizzard's UberTooltips CVar for detailed spell and ability descriptions.",
            (GetCVar and GetCVar("UberTooltips") == "1") or false, function(v)
                if (SetCVar) then SetCVar("UberTooltips", v and "1" or "0") end
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.uber_tooltips, "general", gy)

        syncControls.chat_class_colors = createGridPillToggle(generalChild, "Chat Class Colors",
            "Color player names by class inside Blizzard chat windows (chatClassColorOverride).",
            (GetCVar and GetCVar("chatClassColorOverride") == "0") or false, function(v)
                if (SetCVar) then SetCVar("chatClassColorOverride", v and "0" or "1") end
                onSettingChanged()
            end)
        gy = registerRow(generalChild, syncControls.chat_class_colors, "general", gy)

        gy = addSectionHeader(generalChild, "Profiles (Import / Export)", gy, "general")
        local profileCard = buildDashboardProfileCard(generalChild, frame, onSettingChanged, DASH_CARD_W)
        gy = registerRow(generalChild, profileCard, "general", gy, 160, 8)

        local allCard = createFlatActionCard(generalChild, 240, 28, "All Settings (Blizzard panel)", "gold", function()
            frame:Hide()
            openOptionsPanel()
        end, "All Settings", "Open every TacoTip option in Esc > Options > AddOns.")
        gy = registerStaticRow(generalChild, allCard, "general", gy - 4, 32, 8)
        tabDefaultHeights.general = math.abs(gy) + 20
        generalChild:SetHeight(tabDefaultHeights.general)
    end

    -- ========================================================================
    -- Tab 2: Unit Content
    -- ========================================================================
    do
        local _, unitsChild = createScrollCategory("units", "Unit Content", "Unit Content",
            "Customize player, NPC, and pet details displayed on tooltips.", 2)
        local uy = 0
        uy = addSectionHeader(unitsChild, "Player & Guild Information", uy, "units")

        syncControls.show_guild_name = createGridPillToggle(unitsChild, "Show Guild Name",
            "Display guild name on player tooltips.", TacoTipConfig.show_guild_name, function(v)
                TacoTipConfig.show_guild_name = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_guild_name, "units", uy)

        syncControls.show_guild_rank = createGridPillToggle(unitsChild, "Show Guild Rank",
            "Display guild rank title alongside the guild name.", TacoTipConfig.show_guild_rank, function(v)
                TacoTipConfig.show_guild_rank = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_guild_rank, "units", uy)

        syncControls.guild_rank_alt_style = createGridPillToggle(unitsChild, "Detailed Guild Rank Format",
            "Display rank format as '<Guild> (<Rank>)' instead of '<Rank> of <Guild>'.",
            TacoTipConfig.guild_rank_alt_style, function(v)
                TacoTipConfig.guild_rank_alt_style = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.guild_rank_alt_style, "units", uy)

        syncControls.show_titles = createGridPillToggle(unitsChild, "Show Player Titles",
            "Display earned player titles in the name line.", TacoTipConfig.show_titles, function(v)
                TacoTipConfig.show_titles = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_titles, "units", uy)

        syncControls.show_realm = createGridPillToggle(unitsChild, "Show Realm Name",
            "Display server realm name for players from other connected servers.", TacoTipConfig.show_realm, function(v)
                TacoTipConfig.show_realm = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_realm, "units", uy)

        uy = addSectionHeader(unitsChild, "Targeting & Alignment", uy, "units")

        syncControls.show_target = createGridPillToggle(unitsChild, "Show Target",
            "Display who the inspected player or creature is currently targeting.", TacoTipConfig.show_target,
            function(v)
                TacoTipConfig.show_target = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_target, "units", uy)

        syncControls.show_team = createGridPillToggle(unitsChild, "Show Faction Name & Crest",
            "Display Horde or Alliance faction name and crest icon.", TacoTipConfig.show_team, function(v)
                TacoTipConfig.show_team = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_team, "units", uy)

        syncControls.show_pvp_icon = createGridPillToggle(unitsChild, "Show PvP Badge",
            "Display PvP rank or faction badge when flagged for PvP.", TacoTipConfig.show_pvp_icon, function(v)
                TacoTipConfig.show_pvp_icon = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_pvp_icon, "units", uy)

        syncControls.show_honor_rank = createGridPillToggle(unitsChild, "Show Classic Honor Rank",
            "Display Classic PvP rank title (e.g. Private, Grand Marshal).", TacoTipConfig.show_honor_rank, function(v)
                TacoTipConfig.show_honor_rank = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.show_honor_rank, "units", uy)

        uy = addSectionHeader(unitsChild, "Class Colors", uy, "units")

        syncControls.color_class = createGridPillToggle(unitsChild, "Class Colors",
            "Color player names, class names, and power bars by class color.", TacoTipConfig.color_class, function(v)
                TacoTipConfig.color_class = v
                onSettingChanged()
            end)
        uy = registerRow(unitsChild, syncControls.color_class, "units", uy)

        local isClassicEra = CI and CI.IsClassic and CI:IsClassic()
        if (isClassicEra) then
            syncControls.shaman_blue = createGridPillToggle(unitsChild, "Shaman Blue",
                "Use Shaman blue instead of pink for Shaman class colors.", TacoTipConfig.shaman_blue ~= false,
                function(v)
                    TacoTipConfig.shaman_blue = v
                    onSettingChanged()
                end)
            uy = registerRow(unitsChild, syncControls.shaman_blue, "units", uy)
        end
        tabDefaultHeights.units = math.abs(uy) + 20
        unitsChild:SetHeight(tabDefaultHeights.units)
    end

    -- ========================================================================
    -- Tab 3: Appearance & Bars
    -- ========================================================================
    do
        local appPage, appChild = createScrollCategory("appearance", "Appearance & Bars", "Appearance & Bars",
            "Customize health and power bars, textures, borders, colors, and typography.", 3)
        local ay = 0

        -- Live Interactive Tooltip Preview Card (pinned above scroll area)
        local previewCard = CreateFrame("Frame", nil, appPage)
        previewCard:SetSize(DASH_CARD_W, 148)
        previewCard:SetPoint("TOPLEFT", appPage._descText, "BOTTOMLEFT", 0, -8)
        paintFlatBox(previewCard, DASH_THEME.headerBg, DASH_THEME.borderSubtle)
        previewCard.searchText = "live tooltip preview border backdrop inset alpha color"
        frame._appearancePreviewCard = previewCard

        if (appPage._scrollHolder) then
            appPage._scrollHolder:ClearAllPoints()
            appPage._scrollHolder:SetPoint("TOPLEFT", previewCard, "BOTTOMLEFT", 0, -8)
            appPage._scrollHolder:SetPoint("BOTTOMRIGHT", appPage, "BOTTOMRIGHT", -4, 4)
        end

        local previewHeader = previewCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        previewHeader:SetPoint("TOPLEFT", previewCard, "TOPLEFT", 12, -8)
        previewHeader:SetText("|cffa8ff28Live Tooltip Preview|r")

        local previewMeta = previewCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        previewMeta:SetPoint("TOPRIGHT", previewCard, "TOPRIGHT", -12, -8)
        previewMeta:SetJustifyH("RIGHT")

        local previewAnchor = CreateFrame("Frame", nil, previewCard)
        previewAnchor:SetSize(336, 86)
        previewAnchor:SetPoint("CENTER", previewCard, "CENTER", 0, -6)

        local previewTpl = (BackdropTemplateMixin and "BackdropTemplate") or nil
        local previewBox = CreateFrame("Frame", nil, previewAnchor, previewTpl) --[[@as Frame|{ SetupTextureCoordinates: function?, SetBackdrop: function, SetBackdropColor: function, SetBackdropBorderColor: function }]]
        previewBox.SetupTextureCoordinates = TT.SafeBackdropSetupTextureCoordinates
        previewBox:SetAllPoints()

        local pL1 = previewAnchor:CreateFontString(nil, "ARTWORK", "GameTooltipHeaderText")
        pL1:SetPoint("TOPLEFT", previewAnchor, "TOPLEFT", 12, -10)
        pL1:SetText("|cffc79c6eArthas|r")

        local pL2 = previewAnchor:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        pL2:SetPoint("TOPLEFT", pL1, "BOTTOMLEFT", 0, -3)
        pL2:SetText("|cff40ff40<Knights of the Silver Hand>|r")

        local pL3 = previewAnchor:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        pL3:SetPoint("TOPLEFT", pL2, "BOTTOMLEFT", 0, -2)
        pL3:SetText("|cffffffffLevel 70 Human Paladin|r")

        local pL4 = previewAnchor:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        pL4:SetPoint("TOPLEFT", pL3, "BOTTOMLEFT", 0, -3)
        pL4:SetText("|cffffd100GearScore:|r |cffb4e6342,450|r   |cff9ca3af(iLvl 141)|r")

        local pHpBar = CreateFrame("StatusBar", nil, previewAnchor)
        pHpBar:SetSize(324, 5)
        pHpBar:SetPoint("TOPLEFT", previewAnchor, "BOTTOMLEFT", 6, -3)
        pHpBar:SetMinMaxValues(0, 100)
        pHpBar:SetValue(100)
        pHpBar:SetStatusBarColor(0.10, 0.85, 0.25)

        local pManaBar = CreateFrame("StatusBar", nil, previewAnchor)
        pManaBar:SetSize(324, 5)
        pManaBar:SetPoint("TOPLEFT", pHpBar, "BOTTOMLEFT", 0, -2)
        pManaBar:SetMinMaxValues(0, 100)
        pManaBar:SetValue(82)
        pManaBar:SetStatusBarColor(0.10, 0.48, 0.96)

        local lastPreviewSig = nil
        local lastPreviewInset = nil
        refreshAppearancePreview = function()
            local bgTex = (TT.GetResolvedTooltipBackground and TT:GetResolvedTooltipBackground())
                or TacoTipConfig.tooltip_background_texture or "Interface\\Tooltips\\UI-Tooltip-Background"
            local borderTex = (TT.GetResolvedTooltipBorder and TT:GetResolvedTooltipBorder()) --[[@as string?]]
            if (borderTex == nil) then
                borderTex = TacoTipConfig.tooltip_border_texture or
                    "Interface\\AddOns\\TacoTip\\Media\\Borders\\Tooltip-BigBorder.blp"
            end
            local hasBorder = (borderTex ~= nil and borderTex ~= "")
            local edgeFile = hasBorder and borderTex or nil
            local edgeSize = hasBorder and
                ((TT.GetResolvedTooltipBorderEdgeSize and TT:GetResolvedTooltipBorderEdgeSize())
                    or TacoTipConfig.tooltip_border_edge_size or 12) or 0
            local rawInset = tonumber(TacoTipConfig and TacoTipConfig.tooltip_border_inset) or 0
            local clampedInset = math.max(-16, math.min(16, math.floor(rawInset + 0.5)))
            local previewInset = math.max(-10, math.min(10, clampedInset))
            local rawTile = tonumber(TacoTipConfig and TacoTipConfig.tooltip_background_tile_size)
            local tileSize = (rawTile == 0 or rawTile == 16 or rawTile == 32 or rawTile == 64 or rawTile == 128) and
                rawTile or 16
            local useTile = (tileSize > 0)
            local bgInset = hasBorder and math.max(0, math.min(math.floor(edgeSize * 0.25), 8)) or 0

            if (lastPreviewInset ~= previewInset) then
                lastPreviewInset = previewInset
                previewBox:ClearAllPoints()
                previewBox:SetPoint("TOPLEFT", previewAnchor, "TOPLEFT", previewInset, -previewInset)
                previewBox:SetPoint("BOTTOMRIGHT", previewAnchor, "BOTTOMRIGHT", -previewInset, previewInset)
            end

            local sig = tostring(bgTex) ..
                "|" ..
                tostring(edgeFile) .. "|" .. tostring(edgeSize) .. "|" .. tostring(bgInset) .. "|" .. tostring(tileSize)
            if (lastPreviewSig ~= sig and type(previewBox.SetBackdrop) == "function") then
                lastPreviewSig = sig
                pcall(previewBox.SetBackdrop, previewBox, {
                    bgFile = bgTex,
                    edgeFile = edgeFile,
                    tile = useTile,
                    tileSize = tileSize,
                    edgeSize = edgeSize,
                    insets = { left = bgInset, right = bgInset, top = bgInset, bottom = bgInset },
                })
            end

            local bgR = TacoTipConfig.tooltip_background_color_r or 0
            local bgG = TacoTipConfig.tooltip_background_color_g or 0
            local bgB = TacoTipConfig.tooltip_background_color_b or 0
            local bgA = TacoTipConfig.tooltip_background_alpha or 0.85
            if (TacoTipConfig.tooltip_background_use_class) then
                bgR, bgG, bgB = 0.78, 0.61, 0.43
            end
            if (type(previewBox.SetBackdropColor) == "function") then
                pcall(previewBox.SetBackdropColor, previewBox, bgR, bgG, bgB, bgA)
            end

            if (hasBorder and type(previewBox.SetBackdropBorderColor) == "function") then
                local bR = TacoTipConfig.tooltip_border_color_r or 1
                local bG = TacoTipConfig.tooltip_border_color_g or 1
                local bB = TacoTipConfig.tooltip_border_color_b or 1
                if (TacoTipConfig.tooltip_border_use_class or TacoTipConfig.color_class) then
                    bR, bG, bB = 0.78, 0.61, 0.43
                end
                local bA = TacoTipConfig.tooltip_border_alpha or 0.9
                pcall(previewBox.SetBackdropBorderColor, previewBox, bR, bG, bB, bA)
            end

            local fontPath = (TT.GetResolvedTooltipFont and TT:GetResolvedTooltipFont()) or "Fonts\\FRIZQT__.TTF"
            local bodyPt = math.max(8, math.min(14, TacoTipConfig.tooltip_font_size or 12))
            if (type(pL1.SetFont) == "function") then
                pcall(pL1.SetFont, pL1, fontPath, bodyPt + 2, "")
                pcall(pL2.SetFont, pL2, fontPath, math.max(8, bodyPt - 1), "")
                pcall(pL3.SetFont, pL3, fontPath, math.max(8, bodyPt - 1), "")
                pcall(pL4.SetFont, pL4, fontPath, math.max(8, bodyPt - 1), "")
            end

            local barTex = (TT.GetResolvedTooltipStatusBarTexture and TT:GetResolvedTooltipStatusBarTexture())
                or "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill"
            if (type(pHpBar.SetStatusBarTexture) == "function") then
                pcall(pHpBar.SetStatusBarTexture, pHpBar, barTex)
                pcall(pManaBar.SetStatusBarTexture, pManaBar, barTex)
            end
            local showHP = TacoTipConfig.show_hp_bar ~= false
            local showPow = TacoTipConfig.show_power_bar ~= false
            if (showHP) then pHpBar:Show() else pHpBar:Hide() end
            if (showPow) then
                pManaBar:ClearAllPoints()
                if (showHP) then
                    pManaBar:SetPoint("TOPLEFT", pHpBar, "BOTTOMLEFT", 0, -2)
                else
                    pManaBar:SetPoint("TOPLEFT", previewAnchor, "BOTTOMLEFT", 6, -3)
                end
                pManaBar:Show()
            else
                pManaBar:Hide()
            end

            local edgeStr = hasBorder and ("Edge: " .. tostring(edgeSize) .. "px") or "Borderless"
            local insetStr = "Inset: " ..
                (clampedInset > 0 and ("+" .. tostring(clampedInset)) or tostring(clampedInset)) .. "px"
            local fillStr = useTile and ("Tile " .. tostring(tileSize) .. "px") or "Stretch"
            previewMeta:SetText(edgeStr .. "  |  " .. insetStr .. "  |  " .. fillStr)
        end

        -- One-Click Theme Presets & Reset
        local presetRow = CreateFrame("Frame", nil, appChild)
        presetRow:SetSize(DASH_CARD_W, 52)
        paintFlatBox(presetRow, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        presetRow.searchText = "theme preset classic minimal glass storm gold class glow reset appearance"

        local presetTitle = presetRow:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        presetTitle:SetPoint("TOPLEFT", presetRow, "TOPLEFT", 12, -8)
        presetTitle:SetText("Theme Presets")

        local presetDesc = presetRow:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        presetDesc:SetPoint("TOPLEFT", presetTitle, "BOTTOMLEFT", 0, -2)
        presetDesc:SetText("One-click styles")

        ---@param cfgPatch table<string, TacoTipValue>
        local function applyAppearancePreset(cfgPatch)
            for k, v in pairs(cfgPatch) do
                TacoTipConfig[k] = v
            end
            onSettingChanged()
            if (frame.RefreshAll) then frame:RefreshAll() end
        end

        local presetSpecs = {
            {
                label = "Classic",
                w = 72,
                style = "plain",
                patch = {
                    tooltip_border_texture = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tooltip_background_texture = "Interface\\Tooltips\\UI-Tooltip-Background",
                    tooltip_border_edge_size = 16,
                    tooltip_border_inset = 0,
                    tooltip_background_tile_size = 16,
                    tooltip_border_alpha = 0.9,
                    tooltip_background_alpha = 0.85,
                    tooltip_border_color_r = 1,
                    tooltip_border_color_g = 1,
                    tooltip_border_color_b = 1,
                    tooltip_background_color_r = 0,
                    tooltip_background_color_g = 0,
                    tooltip_background_color_b = 0,
                    tooltip_border_use_class = false,
                    tooltip_background_use_class = false,
                },
            },
            {
                label = "Minimal",
                w = 72,
                style = "plain",
                patch = {
                    tooltip_border_texture = "",
                    tooltip_background_texture = "Interface\\Buttons\\WHITE8X8",
                    tooltip_border_inset = -2,
                    tooltip_background_tile_size = 0,
                    tooltip_background_alpha = 0.92,
                    tooltip_background_color_r = 0.05,
                    tooltip_background_color_g = 0.06,
                    tooltip_background_color_b = 0.08,
                    tooltip_background_use_class = false,
                },
            },
            {
                label = "Glass",
                w = 68,
                style = "plain",
                patch = {
                    tooltip_border_texture = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tooltip_background_texture = "Interface\\Buttons\\WHITE8X8",
                    tooltip_border_edge_size = 12,
                    tooltip_border_inset = -2,
                    tooltip_background_tile_size = 0,
                    tooltip_border_alpha = 0.75,
                    tooltip_background_alpha = 0.72,
                    tooltip_border_color_r = 0.45,
                    tooltip_border_color_g = 0.70,
                    tooltip_border_color_b = 0.95,
                    tooltip_background_color_r = 0.05,
                    tooltip_background_color_g = 0.08,
                    tooltip_background_color_b = 0.13,
                    tooltip_border_use_class = false,
                    tooltip_background_use_class = false,
                },
            },
            {
                label = "Storm Gold",
                w = 88,
                style = "gold",
                patch = {
                    tooltip_border_texture = "Interface\\AddOns\\TacoTip\\Media\\Borders\\StormBar.tga",
                    tooltip_background_texture = "Interface\\AddOns\\TacoTip\\Media\\Background\\smoke.tga",
                    tooltip_border_edge_size = 20,
                    tooltip_border_inset = -4,
                    tooltip_background_tile_size = 0,
                    tooltip_border_alpha = 0.95,
                    tooltip_background_alpha = 0.90,
                    tooltip_border_color_r = 1.0,
                    tooltip_border_color_g = 0.82,
                    tooltip_border_color_b = 0.25,
                    tooltip_background_color_r = 0.08,
                    tooltip_background_color_g = 0.07,
                    tooltip_background_color_b = 0.06,
                    tooltip_border_use_class = false,
                    tooltip_background_use_class = false,
                },
            },
            {
                label = "Class Glow",
                w = 86,
                style = "emerald",
                patch = {
                    tooltip_border_texture = "Interface\\AddOns\\TacoTip\\Media\\Borders\\NameplateSelected.tga",
                    tooltip_background_texture = "Interface\\AddOns\\TacoTip\\Media\\Background\\brushedmetal.tga",
                    tooltip_border_edge_size = 16,
                    tooltip_border_inset = -3,
                    tooltip_background_tile_size = 0,
                    tooltip_border_alpha = 0.95,
                    tooltip_background_alpha = 0.80,
                    tooltip_border_use_class = true,
                    tooltip_background_use_class = true,
                },
            },
            {
                label = "Neon Lime",
                w = 86,
                style = "emerald",
                patch = {
                    tooltip_border_texture = "Interface\\AddOns\\TacoTip\\Media\\Borders\\Tooltip-BigBorder.blp",
                    tooltip_background_texture = "Interface\\Buttons\\WHITE8X8",
                    tooltip_border_edge_size = 4,
                    tooltip_border_inset = -2,
                    tooltip_background_tile_size = 0,
                    tooltip_border_alpha = 0.95,
                    tooltip_background_alpha = 0.92,
                    tooltip_border_color_r = 0.659,
                    tooltip_border_color_g = 1.000,
                    tooltip_border_color_b = 0.157,
                    tooltip_background_color_r = 0.06,
                    tooltip_background_color_g = 0.07,
                    tooltip_background_color_b = 0.08,
                    tooltip_border_use_class = false,
                    tooltip_background_use_class = false,
                },
            },
            {
                label = "Reset",
                w = 60,
                style = "danger",
                patch = {
                    show_hp_bar = DEFAULTS.show_hp_bar,
                    show_power_bar = DEFAULTS.show_power_bar,
                    tooltip_bar_texture = DEFAULTS.tooltip_bar_texture,
                    tooltip_border_use_class = DEFAULTS.tooltip_border_use_class,
                    tooltip_border_item_quality = DEFAULTS.tooltip_border_item_quality,
                    tooltip_background_use_class = DEFAULTS.tooltip_background_use_class,
                    tooltip_border_texture = DEFAULTS.tooltip_border_texture,
                    tooltip_background_texture = DEFAULTS.tooltip_background_texture,
                    tooltip_background_tile_size = DEFAULTS.tooltip_background_tile_size,
                    tooltip_border_color_r = DEFAULTS.tooltip_border_color_r,
                    tooltip_border_color_g = DEFAULTS.tooltip_border_color_g,
                    tooltip_border_color_b = DEFAULTS.tooltip_border_color_b,
                    tooltip_background_color_r = DEFAULTS.tooltip_background_color_r,
                    tooltip_background_color_g = DEFAULTS.tooltip_background_color_g,
                    tooltip_background_color_b = DEFAULTS.tooltip_background_color_b,
                    tooltip_border_edge_size = DEFAULTS.tooltip_border_edge_size,
                    tooltip_border_inset = DEFAULTS.tooltip_border_inset,
                    tooltip_border_alpha = DEFAULTS.tooltip_border_alpha,
                    tooltip_background_alpha = DEFAULTS.tooltip_background_alpha,
                    tooltip_font = DEFAULTS.tooltip_font,
                    tooltip_font_size = DEFAULTS.tooltip_font_size,
                    tooltip_max_width = DEFAULTS.tooltip_max_width,
                },
            },
        }
        local prevPresetBtn = nil
        for idx = #presetSpecs, 1, -1 do
            local spec = presetSpecs[idx]
            local btn = createFlatActionCard(presetRow, spec.w, 26, spec.label, spec.style, function()
                applyAppearancePreset(spec.patch)
            end)
            if (not prevPresetBtn) then
                btn:SetPoint("RIGHT", presetRow, "RIGHT", -12, 0)
            else
                btn:SetPoint("RIGHT", prevPresetBtn, "LEFT", -6, 0)
            end
            prevPresetBtn = btn
        end
        ay = addSectionHeader(appChild, "Theme Presets", ay, "appearance")
        ay = registerRow(appChild, presetRow, "appearance", ay, 52)

        ay = addSectionHeader(appChild, "Status Bars & Texture", ay, "appearance")

        syncControls.show_hp_bar = createGridPillToggle(appChild, "Show Health Bar",
            "Display unit health status bar under the tooltip.", TacoTipConfig.show_hp_bar, function(v)
                TacoTipConfig.show_hp_bar = v
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.show_hp_bar, "appearance", ay)

        syncControls.show_power_bar = createGridPillToggle(appChild, "Show Power Bar",
            "Display mana, rage, energy, or focus bar under the health bar.", TacoTipConfig.show_power_bar, function(v)
                TacoTipConfig.show_power_bar = v
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.show_power_bar, "appearance", ay)

        syncControls.tooltip_bar_texture = createFlatPickerRow(appChild, "Health & Power Bar Texture",
            "Choose the bar fill texture (includes SharedMedia packs when available).",
            ---@return table
            function() return TT:GetTooltipStatusBarTextureChoices() --[[@as table]] end,
            ---@return string
            function() return TT:GetResolvedTooltipStatusBarTexture() --[[@as string]] end,
            ---@param val TacoTipValue?
            function(val)
                TacoTipConfig.tooltip_bar_texture = val --[[@as string]]
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.tooltip_bar_texture, "appearance", ay, 46)

        ay = addSectionHeader(appChild, "Borders, Backdrop & Colors", ay, "appearance")

        syncControls.tooltip_border_use_class = createGridPillToggle(appChild, "Class-Colored Border",
            "Color the tooltip border according to the unit's class or NPC reaction.",
            TacoTipConfig.tooltip_border_use_class, function(v)
                TacoTipConfig.tooltip_border_use_class = v
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.tooltip_border_use_class, "appearance", ay)

        syncControls.tooltip_border_item_quality = createGridPillToggle(appChild, "Item Quality Border Color",
            "Color item tooltip borders by rarity (Uncommon green, Rare blue, Epic purple, etc.).",
            TacoTipConfig.tooltip_border_item_quality ~= false, function(v)
                TacoTipConfig.tooltip_border_item_quality = v
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.tooltip_border_item_quality, "appearance", ay)

        syncControls.tooltip_background_use_class = createGridPillToggle(appChild, "Class-Colored Background",
            "Tint the tooltip background according to the unit's class or NPC reaction.",
            TacoTipConfig.tooltip_background_use_class, function(v)
                TacoTipConfig.tooltip_background_use_class = v
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.tooltip_background_use_class, "appearance", ay)

        syncControls.tooltip_border_texture = createFlatPickerRow(appChild, "Tooltip Border Texture",
            "Pick the border artwork used around unit and item tooltips.",
            ---@return table
            function() return TT:GetTooltipBorderChoices() --[[@as table]] end,
            ---@return string
            function() return TT:GetResolvedTooltipBorder() --[[@as string]] end,
            ---@param val TacoTipValue?
            function(val)
                TacoTipConfig.tooltip_border_texture = val --[[@as string]]
                onSettingChanged()
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
            end)
        ay = registerRow(appChild, syncControls.tooltip_border_texture, "appearance", ay, 46)

        syncControls.tooltip_background_texture = createFlatPickerRow(appChild, "Tooltip Background Texture",
            "Pick the backdrop texture rendered behind tooltips.",
            ---@return table
            function() return TT:GetTooltipBackgroundChoices() --[[@as table]] end,
            ---@return string
            function() return TT:GetResolvedTooltipBackground() --[[@as string]] end,
            ---@param val TacoTipValue?
            function(val)
                TacoTipConfig.tooltip_background_texture = val --[[@as string]]
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.tooltip_background_texture, "appearance", ay, 46)

        syncControls.tooltip_background_tile_size = createFlatChoiceRow(appChild, "Background Fill Mode",
            "Stretch smooth textures or tile repeating patterns at a chosen pixel size.",
            {
                { value = 0,   label = "Stretch" },
                { value = 16,  label = "16px" },
                { value = 32,  label = "32px" },
                { value = 64,  label = "64px" },
                { value = 128, label = "128px" },
            },
            TacoTipConfig.tooltip_background_tile_size ~= nil and TacoTipConfig.tooltip_background_tile_size or 16,
            function(val)
                TacoTipConfig.tooltip_background_tile_size = val --[[@as integer]]
                onSettingChanged()
            end, 54)
        ay = registerRow(appChild, syncControls.tooltip_background_tile_size, "appearance", ay, 48)

        syncControls.tooltip_border_color = createFlatColorRow(appChild, "Base Border Color",
            "Default border tint when class or item quality border coloring is not overriding it.",
            ---@return number, number, number
            function()
                return TacoTipConfig.tooltip_border_color_r or 1,
                    TacoTipConfig.tooltip_border_color_g or 1,
                    TacoTipConfig.tooltip_border_color_b or 1
            end,
            ---@param r number
            ---@param g number
            ---@param b number
            function(r, g, b)
                TacoTipConfig.tooltip_border_color_r = r
                TacoTipConfig.tooltip_border_color_g = g
                TacoTipConfig.tooltip_border_color_b = b
                onSettingChanged()
            end, { 1, 1, 1 })
        ay = registerRow(appChild, syncControls.tooltip_border_color, "appearance", ay, 46)

        syncControls.tooltip_background_color = createFlatColorRow(appChild, "Base Background Color",
            "Default backdrop color when class-colored background tinting is disabled.",
            ---@return number, number, number
            function()
                return TacoTipConfig.tooltip_background_color_r or 0,
                    TacoTipConfig.tooltip_background_color_g or 0,
                    TacoTipConfig.tooltip_background_color_b or 0
            end,
            ---@param r number
            ---@param g number
            ---@param b number
            function(r, g, b)
                TacoTipConfig.tooltip_background_color_r = r
                TacoTipConfig.tooltip_background_color_g = g
                TacoTipConfig.tooltip_background_color_b = b
                onSettingChanged()
            end, { 0, 0, 0 })
        ay = registerRow(appChild, syncControls.tooltip_background_color, "appearance", ay, 46)

        syncControls.tooltip_border_edge_size = createDashboardSlider(appChild, "Border Thickness",
            "Pixel thickness of the tooltip border edge (4 to 48 px; default 12 px).", 4, 48, 1,
            TacoTipConfig.tooltip_border_edge_size or DEFAULTS.tooltip_border_edge_size or 12,
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_border_edge_size = v
                onSettingChanged()
            end,
            ---@param v number
            function(v) return tostring(v) .. " px" end, DEFAULTS.tooltip_border_edge_size or 12)
        ay = registerRow(appChild, syncControls.tooltip_border_edge_size, "appearance", ay, 48)

        syncControls.tooltip_border_inset = createDashboardSlider(appChild, "Border / Backdrop Inset",
            "Shift the tooltip border and backdrop outward (negative) or inward (positive) relative to tooltip text (-16 to +16 px; default 0 px).",
            -16, 16, 1,
            TacoTipConfig.tooltip_border_inset or DEFAULTS.tooltip_border_inset or 0,
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_border_inset = v
                onSettingChanged()
            end,
            ---@param v number
            function(v)
                return (v > 0 and ("+" .. tostring(v)) or tostring(v)) .. " px"
            end, DEFAULTS.tooltip_border_inset or 0)
        ay = registerRow(appChild, syncControls.tooltip_border_inset, "appearance", ay, 48)

        syncControls.tooltip_border_alpha = createDashboardSlider(appChild, "Border Opacity",
            "Adjust how strong the tooltip border and tint appear (0% to 100%).", 0, 100, 1,
            math.floor((TacoTipConfig.tooltip_border_alpha or 0.9) * 100 + 0.5),
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_border_alpha = v / 100
                onSettingChanged()
            end,
            ---@param v number
            function(v) return tostring(v) .. "%" end,
            math.floor((DEFAULTS.tooltip_border_alpha or 0.9) * 100 + 0.5))
        ay = registerRow(appChild, syncControls.tooltip_border_alpha, "appearance", ay, 48)

        syncControls.tooltip_background_alpha = createDashboardSlider(appChild, "Background Opacity",
            "Adjust custom backdrop opacity behind tooltips (0% to 100%).", 0, 100, 1,
            math.floor((TacoTipConfig.tooltip_background_alpha or 0.85) * 100 + 0.5),
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_background_alpha = v / 100
                onSettingChanged()
            end,
            ---@param v number
            function(v) return tostring(v) .. "%" end,
            math.floor((DEFAULTS.tooltip_background_alpha or 0.85) * 100 + 0.5))
        ay = registerRow(appChild, syncControls.tooltip_background_alpha, "appearance", ay, 48)

        ay = addSectionHeader(appChild, "Typography & Dimensions", ay, "appearance")

        syncControls.tooltip_font = createFlatPickerRow(appChild, "Tooltip Font",
            "Choose the primary tooltip font face (automatic script fallback stays active).",
            ---@return table
            function() return TT:GetTooltipFontChoices() --[[@as table]] end,
            ---@return string
            function() return TT:GetResolvedTooltipFont() --[[@as string]] end,
            ---@param val string
            function(val)
                TacoTipConfig.tooltip_font = val
                onSettingChanged()
            end)
        ay = registerRow(appChild, syncControls.tooltip_font, "appearance", ay, 46)

        syncControls.tooltip_font_size = createDashboardSlider(appChild, "Tooltip Text Size",
            "Change text size across all tooltip lines (8 to 20 pt).", 8, 20, 1,
            TacoTipConfig.tooltip_font_size or 12,
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_font_size = v
                onSettingChanged()
            end,
            ---@param v number
            function(v) return tostring(v) .. " pt" end, DEFAULTS.tooltip_font_size or 12)
        ay = registerRow(appChild, syncControls.tooltip_font_size, "appearance", ay, 48)

        syncControls.tooltip_max_width = createDashboardSlider(appChild, "Tooltip Maximum Width",
            "Cap tooltip width to prevent excessively wide text (0 = uncapped).", 0, 500, 10,
            TacoTipConfig.tooltip_max_width or 0,
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_max_width = v
                onSettingChanged()
            end,
            ---@param v number
            function(v) return (v == 0 and "Uncapped") or (tostring(v) .. " px") end,
            DEFAULTS.tooltip_max_width or 0)
        ay = registerRow(appChild, syncControls.tooltip_max_width, "appearance", ay, 48)
        tabDefaultHeights.appearance = math.abs(ay) + 20
        appChild:SetHeight(tabDefaultHeights.appearance)
    end

    -- ========================================================================
    -- Tab 4: Portrait & Icons
    -- ========================================================================
    do
        local _, portChild = createScrollCategory("portrait", "Portrait & Icons", "Portrait & Icons",
            "Configure 3D character portraits, class badges, and specialization icons.", 4)
        local py = 0
        py = addSectionHeader(portChild, "Unit Portrait", py, "portrait")

        syncControls.tooltip_portrait = createGridPillToggle(portChild, "Show Unit Portrait",
            "Display a portrait frame attached to the tooltip for players and NPCs.", TacoTipConfig.tooltip_portrait,
            function(v)
                TacoTipConfig.tooltip_portrait = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        py = registerRow(portChild, syncControls.tooltip_portrait, "portrait", py)

        syncControls.tooltip_portrait_3d = createGridPillToggle(portChild, "3D Animated Model",
            "Display an animated 3D character model instead of a flat 2D icon.", TacoTipConfig.tooltip_portrait_3d,
            function(v)
                TacoTipConfig.tooltip_portrait_3d = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        py = registerRow(portChild, syncControls.tooltip_portrait_3d, "portrait", py)

        syncControls.tooltip_portrait_invert_side = createGridPillToggle(portChild, "Flip Portrait Side",
            "Position the portrait frame on the left side instead of the right.",
            TacoTipConfig.tooltip_portrait_invert_side, function(v)
                TacoTipConfig.tooltip_portrait_invert_side = v
                onSettingChanged()
            end)
        py = registerRow(portChild, syncControls.tooltip_portrait_invert_side, "portrait", py)

        py = addSectionHeader(portChild, "Portrait Sizing & Camera", py, "portrait")

        syncControls.tooltip_portrait_scale = createDashboardSlider(portChild, "Portrait Scale",
            "Scale the portrait frame size relative to the tooltip (50% to 200%).", 0.5, 2.0, 0.05,
            TacoTipConfig.tooltip_portrait_scale or 1.0,
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_portrait_scale = math.floor(v * 100 + 0.5) / 100
                if (TT.ApplyTooltipScale) then TT:ApplyTooltipScale() end
                onSettingChanged()
            end,
            ---@param v number
            function(v) return math.floor(v * 100 + 0.5) .. "%" end, DEFAULTS.tooltip_portrait_scale or 1.0)
        py = registerRow(portChild, syncControls.tooltip_portrait_scale, "portrait", py, 48)

        syncControls.tooltip_portrait_zoom = createDashboardSlider(portChild, "3D Camera Zoom",
            "Adjust the camera zoom level for 3D character models (30% to 100%).", 0.3, 1.0, 0.05,
            TacoTipConfig.tooltip_portrait_zoom or 0.7,
            ---@param v number
            function(v)
                TacoTipConfig.tooltip_portrait_zoom = v
                onSettingChanged()
            end,
            ---@param v number
            function(v) return math.floor(v * 100 + 0.5) .. "%" end, DEFAULTS.tooltip_portrait_zoom or 0.75)
        py = registerRow(portChild, syncControls.tooltip_portrait_zoom, "portrait", py, 48)

        py = addSectionHeader(portChild, "Badges & Icons", py, "portrait")

        syncControls.show_class_icon = createGridPillToggle(portChild, "Show Class Icon",
            "Display class badge next to player name.", TacoTipConfig.show_class_icon, function(v)
                TacoTipConfig.show_class_icon = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        py = registerRow(portChild, syncControls.show_class_icon, "portrait", py)

        syncControls.show_role_icon = createGridPillToggle(portChild, "Show Dungeon Role Icon",
            "Display Tank, Healer, or Damage dungeon role badge.", TacoTipConfig.show_role_icon, function(v)
                TacoTipConfig.show_role_icon = v
                onSettingChanged()
            end)
        py = registerRow(portChild, syncControls.show_role_icon, "portrait", py)

        syncControls.class_icon_size = createDashboardSlider(portChild, "Class Icon Size",
            "Pixel size of class badges in tooltip headers (8 to 32 px).", 8, 32, 1,
            TacoTipConfig.class_icon_size or 20,
            ---@param v number
            function(v)
                TacoTipConfig.class_icon_size = v
                onSettingChanged()
            end,
            ---@param v number
            function(v) return tostring(v) .. " px" end, DEFAULTS.class_icon_size or 20)
        py = registerRow(portChild, syncControls.class_icon_size, "portrait", py, 48)
        tabDefaultHeights.portrait = math.abs(py) + 20
        portChild:SetHeight(tabDefaultHeights.portrait)
    end

    -- ========================================================================
    -- Tab 5: Positioning & Anchors
    -- ========================================================================
    do
        local _, posChild = createScrollCategory("positioning", "Positioning", "Positioning & Anchors",
            "Control where tooltips appear and configure custom anchors.", 5)
        local posy = 0

        local noticePos = createNoticeBox(posChild, "|cffffb81c[TIP]|r",
            "Click 'Launch Tooltip Mover' below or 'Move Tooltip' in the footer to drag and lock the tooltip anywhere.")
        posy = registerStaticRow(posChild, noticePos, "positioning", posy, 34, 8)

        local posStatusCard = CreateFrame("Frame", nil, posChild)
        posStatusCard:SetSize(DASH_CARD_W, 44)
        paintFlatBox(posStatusCard, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

        local posCoordText = posStatusCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        posCoordText:SetPoint("LEFT", posStatusCard, "LEFT", 12, 0)
        posCoordText:SetPoint("RIGHT", posStatusCard, "RIGHT", -290, 0)
        posCoordText:SetJustifyH("LEFT")

        local launchMover = createFlatActionCard(posStatusCard, 155, 26, "Launch Tooltip Mover", "emerald", function()
            showTooltipMover()
        end, "Move Tooltip", "Show the live drag handle to position your tooltip on screen.")
        launchMover:SetPoint("RIGHT", posStatusCard, "RIGHT", -12, 0)

        local clearPosBtn = createFlatActionCard(posStatusCard, 110, 26, "Reset Position", "plain", function()
            TacoTipConfig.custom_pos = nil
            local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
            if (dragBtn) then dragBtn:_Disable(true) end
            if (TT.SyncTooltipMover) then TT:SyncTooltipMover() end
            onSettingChanged()
            if (frame.RefreshAll) then frame:RefreshAll() end
        end, "Reset Saved Position", "Clear saved custom tooltip coordinates and return to Blizzard default placement.")
        clearPosBtn:SetPoint("RIGHT", launchMover, "LEFT", -8, 0)

        frame._refreshPositionSummary = function()
            if (TacoTipConfig.anchor_mouse) then
                posCoordText:SetText("Active Mode: |cffffd100Mouse Cursor|r" ..
                    (TacoTipConfig.anchor_mouse_world and " (WorldFrame only)" or ""))
            elseif (type(TacoTipConfig.custom_pos) == "table") then
                local pt = tostring(TacoTipConfig.custom_pos[1] or TacoTipConfig.custom_anchor or "TOPLEFT")
                local ox = math.floor((tonumber(TacoTipConfig.custom_pos[3]) or 0) + 0.5)
                local oy = math.floor((tonumber(TacoTipConfig.custom_pos[4]) or 0) + 0.5)
                posCoordText:SetText(string.format("Active Mode: |cffb4e634Custom|r · Anchor %s (%d, %d)", pt, ox, oy))
            else
                posCoordText:SetText("Active Mode: |cff9ba3aeBlizzard Default Placement|r")
            end
        end
        frame._refreshPositionSummary()

        posy = registerStaticRow(posChild, posStatusCard, "positioning", posy, 44, 10)

        posy = addSectionHeader(posChild, "Anchor Modes", posy, "positioning")

        syncControls.custom_position = createPillToggle(posChild, "Custom Tooltip Position",
            "Unlock and place the tooltip at your saved custom coordinates (clears mouse anchor).",
            TacoTipConfig.custom_pos ~= nil, function(v)
                if (not v) then
                    TacoTipConfig.custom_pos = nil
                    local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
                    if (dragBtn) then dragBtn:_Disable(true) end
                else
                    TacoTipConfig.anchor_mouse = false
                    if (TT and TT.SyncMouseAnchorUpdate) then TT.SyncMouseAnchorUpdate() end
                    if (not TacoTipConfig.custom_pos) then
                        TacoTipConfig.custom_pos = { "BOTTOMRIGHT", "BOTTOMRIGHT", -CONTAINER_OFFSET_X - 13, CONTAINER_OFFSET_Y }
                    end
                    if (TacoTip_CustomPosEnable) then TacoTip_CustomPosEnable(false) end
                end
                if (TT.SyncTooltipMover) then TT:SyncTooltipMover() end
                onSettingChanged()
                if (frame.RefreshAll) then frame:RefreshAll() end
            end)
        posy = registerRow(posChild, syncControls.custom_position, "positioning", posy)

        syncControls.custom_anchor = createFlatChoiceRow(posChild, "Custom Tooltip Anchor Corner",
            "Corner or center point used when anchoring a custom tooltip position.",
            {
                { value = "TOPLEFT",     label = "Top-L" },
                { value = "TOPRIGHT",    label = "Top-R" },
                { value = "BOTTOMLEFT",  label = "Bot-L" },
                { value = "BOTTOMRIGHT", label = "Bot-R" },
                { value = "CENTER",      label = "Center" },
            },
            TacoTipConfig.custom_anchor or "TOPLEFT",
            function(val)
                TacoTipConfig.custom_anchor = val --[[@as string]]
                if (TT.SyncTooltipMover) then TT:SyncTooltipMover() end
                local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
                if (dragBtn and dragBtn.IsShown and dragBtn:IsShown()) then
                    dragBtn:ShowExample()
                end
                onSettingChanged()
                if (frame._refreshPositionSummary) then frame._refreshPositionSummary() end
            end, 52)
        posy = registerRow(posChild, syncControls.custom_anchor, "positioning", posy, 48)

        posy = addSectionHeader(posChild, "Mouse Cursor Anchoring", posy, "positioning")

        syncControls.anchor_mouse = createGridPillToggle(posChild, "Anchor to Mouse Cursor",
            "Attach unit tooltips directly to your mouse pointer (clears custom position).",
            TacoTipConfig.anchor_mouse, function(v)
                TacoTipConfig.anchor_mouse = v
                if (v) then
                    TacoTipConfig.custom_pos = nil
                    TacoTipConfig.anchor_mouse_world = false
                    local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
                    if (dragBtn) then dragBtn:_Disable(true) end
                else
                    TacoTipConfig.anchor_mouse_world = false
                end
                if (TT and TT.SyncMouseAnchorUpdate) then TT.SyncMouseAnchorUpdate() end
                onSettingChanged()
                if (frame.RefreshAll) then frame:RefreshAll() end
            end)
        posy = registerRow(posChild, syncControls.anchor_mouse, "positioning", posy)

        syncControls.anchor_mouse_world = createGridPillToggle(posChild, "Mouse Anchor World Units Only",
            "Anchor mouse only for units in the 3D world (keeps default anchor for frames).",
            TacoTipConfig.anchor_mouse_world, function(v)
                TacoTipConfig.anchor_mouse_world = v
                onSettingChanged()
                if (frame._refreshPositionSummary) then frame._refreshPositionSummary() end
            end)
        posy = registerRow(posChild, syncControls.anchor_mouse_world, "positioning", posy)

        syncControls.anchor_mouse_spells = createGridPillToggle(posChild, "Anchor Spells to Mouse",
            "Anchor action bar and spell tooltips to mouse cursor.", TacoTipConfig.anchor_mouse_spells, function(v)
                TacoTipConfig.anchor_mouse_spells = v
                onSettingChanged()
            end)
        posy = registerRow(posChild, syncControls.anchor_mouse_spells, "positioning", posy)
        posy = flushGridRow("positioning", posy)

        syncControls.tooltip_strata = createFlatPickerRow(posChild, "Tooltip Strata",
            "Keep tooltips above raised action bars when dragging spells (Tooltip = topmost).",
            ---@return table
            function()
                return {
                    { value = "TOOLTIP",           text = "Tooltip (Topmost - Default)" },
                    { value = "FULLSCREEN_DIALOG", text = "Fullscreen Dialog" },
                    { value = "FULLSCREEN",        text = "Fullscreen" },
                    { value = "DIALOG",            text = "Dialog" },
                    { value = "HIGH",              text = "High" },
                    { value = "DEFAULT",           text = "Blizzard Default (No Override)" },
                }
            end,
            ---@return string
            function() return (TacoTipConfig and TacoTipConfig.tooltip_strata) or "TOOLTIP" end,
            ---@param val string
            function(val)
                TacoTipConfig.tooltip_strata = val
                if (TT and TT.ApplyTooltipStrata) then
                    TT:ApplyTooltipStrata(GameTooltip)
                end
                onSettingChanged()
            end)
        posy = registerRow(posChild, syncControls.tooltip_strata, "positioning", posy, 46)
        tabDefaultHeights.positioning = math.abs(posy) + 20
        posChild:SetHeight(tabDefaultHeights.positioning)
    end

    -- ========================================================================
    -- Tab 6: Character & Inspect
    -- ========================================================================
    do
        local _, charChild = createScrollCategory("character", "Character & Inspect", "Character & Inspect",
            "Configure GearScore, Item Level, Talents, Pawn, and PaperDoll/Inspect overlays.", 6)
        local cy = 0

        local noticeChar = createNoticeBox(charChild, "|cffb4e634[READY]|r",
            "Real-time GearScore and talent inspection active with automatic throttling and caching.", true)
        cy = registerStaticRow(charChild, noticeChar, "character", cy, 34, 8)

        cy = addSectionHeader(charChild, "Unit Tooltip Gear & Talents", cy, "character")

        syncControls.show_gs_player = createGridPillToggle(charChild, "Show Player GearScore",
            "Display GearScore on player tooltips (Wide/Mini layouts include average iLvl).",
            TacoTipConfig.show_gs_player, function(v)
                TacoTipConfig.show_gs_player = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_gs_player, "character", cy)

        syncControls.show_ilvl_inline = createGridPillToggle(charChild, "Inline iLvl with GearScore",
            "Display player average iLvl next to the name line instead of on a separate line.",
            TacoTipConfig.show_ilvl_inline, function(v)
                TacoTipConfig.show_ilvl_inline = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_ilvl_inline, "character", cy)

        syncControls.show_talents = createGridPillToggle(charChild, "Show Talents & Specialization",
            "Display talent point distribution and active specialization.", TacoTipConfig.show_talents, function(v)
                TacoTipConfig.show_talents = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_talents, "character", cy)

        syncControls.show_pawn_player = createGridPillToggle(charChild, "Show Pawn Stat Weights",
            "Display Pawn scale scores on player tooltips (requires Pawn addon).", TacoTipConfig.show_pawn_player,
            function(v)
                TacoTipConfig.show_pawn_player = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_pawn_player, "character", cy)

        syncControls.show_achievement_points = createGridPillToggle(charChild, "Show Achievement Points",
            "Display total player achievement points (Retail clients only).", TacoTipConfig.show_achievement_points,
            function(v)
                TacoTipConfig.show_achievement_points = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_achievement_points, "character", cy)

        cy = addSectionHeader(charChild, "Item Tooltip Scores", cy, "character")

        syncControls.show_item_level = createGridPillToggle(charChild, "Show Item Level on Gear Tooltips",
            "Display individual item level (iLvl) on equipment item tooltips.", TacoTipConfig.show_item_level,
            function(v)
                TacoTipConfig.show_item_level = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_item_level, "character", cy)

        syncControls.show_gs_items = createGridPillToggle(charChild, "Show Item GearScore",
            "Display calculated GearScore on item tooltips.", TacoTipConfig.show_gs_items, function(v)
                TacoTipConfig.show_gs_items = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_gs_items, "character", cy)

        syncControls.show_gs_items_hs = createGridPillToggle(charChild, "HunterScore on Ranged Weapons",
            "Always display HunterScore formula weighting on ranged weapon tooltips.", TacoTipConfig.show_gs_items_hs,
            function(v)
                TacoTipConfig.show_gs_items_hs = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_gs_items_hs, "character", cy)

        cy = addSectionHeader(charChild, "PaperDoll & Inspect Frame Overlays", cy, "character")

        syncControls.show_gs_character = createGridPillToggle(charChild, "Show PaperDoll GearScore Overlays",
            "Display GearScore overlay text directly on Character and Inspect windows.", TacoTipConfig.show_gs_character,
            function(v)
                TacoTipConfig.show_gs_character = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_gs_character, "character", cy)

        syncControls.show_avg_ilvl = createGridPillToggle(charChild, "Show PaperDoll Average iLvl Overlays",
            "Display average item level overlay on Character and Inspect windows.", TacoTipConfig.show_avg_ilvl,
            function(v)
                TacoTipConfig.show_avg_ilvl = v
                if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.show_avg_ilvl, "character", cy)

        syncControls.unlock_info_position = createGridPillToggle(charChild, "Enable Manual Overlay Movers",
            "Show drag handles on Character/Inspect frame overlays to position them manually.",
            TacoTipConfig.unlock_info_position, function(v)
                TacoTipConfig.unlock_info_position = v
                onSettingChanged()
            end)
        cy = registerRow(charChild, syncControls.unlock_info_position, "character", cy)

        ---@param titleText string
        ---@param keyX string
        ---@param keyY string
        ---@return TacoTipDashOffsetRow
        local function createOffsetNudgeRow(titleText, keyX, keyY)
            local card = CreateFrame("Frame", nil, charChild) --[[@as TacoTipDashOffsetRow]]
            card:SetSize(DASH_CARD_W, 44)
            paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

            local t = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            t:SetPoint("LEFT", card, "LEFT", 12, 0)
            t:SetText(titleText)

            local valTxt = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            valTxt:SetPoint("LEFT", card, "LEFT", 230, 0)
            valTxt:SetWidth(120)
            valTxt:SetJustifyH("LEFT")

            local isDisabled = false
            local function refreshVal()
                local x = tonumber(TacoTipConfig[keyX]) or 0
                local y = tonumber(TacoTipConfig[keyY]) or 0
                valTxt:SetText(string.format("X: |cffa8ff28%d|r  Y: |cffa8ff28%d|r", x, y))
                card:SetAlpha(isDisabled and 0.45 or 1.0)
            end

            ---@param k string
            ---@param delta number
            local function nudge(k, delta)
                if (isDisabled) then return end
                local stepMult = (delta ~= nil and type(_G.IsShiftKeyDown) == "function" and _G.IsShiftKeyDown()) and 1 or
                    5
                local signed = (delta == nil) and 0 or (delta > 0 and stepMult or -stepMult)
                local nextVal = (delta == nil) and 0 or ((tonumber(TacoTipConfig[k]) or 0) + signed)
                setOffsetValue(k, nextVal, false)
                refreshVal()
            end

            local resetO = createFlatActionCard(card, 46, 22, "Zero", "plain", function()
                if (isDisabled) then return end
                setOffsetValue(keyX, 0, true)
                setOffsetValue(keyY, 0, false)
                refreshVal()
            end)
            resetO:SetPoint("RIGHT", card, "RIGHT", -10, 0)

            local yPlus = createFlatActionCard(card, 32, 22, "Y+", "plain", function() nudge(keyY, 5) end)
            yPlus:SetPoint("RIGHT", resetO, "LEFT", -6, 0)
            local yMinus = createFlatActionCard(card, 32, 22, "Y-", "plain", function() nudge(keyY, -5) end)
            yMinus:SetPoint("RIGHT", yPlus, "LEFT", -4, 0)

            local xPlus = createFlatActionCard(card, 32, 22, "X+", "plain", function() nudge(keyX, 5) end)
            xPlus:SetPoint("RIGHT", yMinus, "LEFT", -8, 0)
            local xMinus = createFlatActionCard(card, 32, 22, "X-", "plain", function() nudge(keyX, -5) end)
            xMinus:SetPoint("RIGHT", xPlus, "LEFT", -4, 0)

            card.RefreshOffsets = refreshVal
            card.SetDisabled = function(...)
                local dis = select(2, ...) --[[@as boolean?]]
                isDisabled = dis and true or false
                refreshVal()
            end
            refreshVal()
            card.searchText = strlower(titleText .. " offset x y position overlay")
            return card
        end

        syncControls.char_gs_offsets = createOffsetNudgeRow("Character GearScore Offset", "character_gs_offset_x",
            "character_gs_offset_y")
        cy = registerRow(charChild, syncControls.char_gs_offsets, "character", cy, 44)
        syncControls.char_ilvl_offsets = createOffsetNudgeRow("Character iLvl Offset", "character_ilvl_offset_x",
            "character_ilvl_offset_y")
        cy = registerRow(charChild, syncControls.char_ilvl_offsets, "character", cy, 44)
        syncControls.inspect_gs_offsets = createOffsetNudgeRow("Inspect GearScore Offset", "inspect_gs_offset_x",
            "inspect_gs_offset_y")
        cy = registerRow(charChild, syncControls.inspect_gs_offsets, "character", cy, 44)
        syncControls.inspect_ilvl_offsets = createOffsetNudgeRow("Inspect iLvl Offset", "inspect_ilvl_offset_x",
            "inspect_ilvl_offset_y")
        cy = registerRow(charChild, syncControls.inspect_ilvl_offsets, "character", cy, 44)

        tabDefaultHeights.character = math.abs(cy) + 20
        charChild:SetHeight(tabDefaultHeights.character)
    end

    -- ========================================================================
    -- Tab 7: Progression & Leveling
    -- ========================================================================
    local _, progChild = createScrollCategory("progression", "Progression", "Progression & Leveling",
        "Track your character's gear rank, milestone achievements, and equipment upgrade chronicle.", 7)
    local progy = 0

    -- Hero Progression Card
    local heroCard = CreateFrame("Frame", nil, progChild)
    heroCard:SetSize(DASH_CARD_W, 102)
    paintFlatBox(heroCard, DASH_THEME.cardBg, DASH_THEME.borderGold)
    heroCard.searchText = "progression level rank gearscore xp trophies chronicle mini game"

    local heroPortraitFrame = CreateFrame("Frame", nil, heroCard)
    heroPortraitFrame:SetSize(50, 50)
    heroPortraitFrame:SetPoint("TOPLEFT", heroCard, "TOPLEFT", 12, -10)
    paintFlatBox(heroPortraitFrame, DASH_THEME.headerBg, DASH_THEME.borderGold)

    local heroPortrait = heroPortraitFrame:CreateTexture(nil, "ARTWORK")
    heroPortrait:SetPoint("TOPLEFT", heroPortraitFrame, "TOPLEFT", 2, -2)
    heroPortrait:SetPoint("BOTTOMRIGHT", heroPortraitFrame, "BOTTOMRIGHT", -2, 2)
    if (heroPortrait.SetTexCoord) then
        heroPortrait:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    if (_G.SetPortraitTexture) then
        pcall(_G.SetPortraitTexture, heroPortrait, "player")
    end
    if (not heroPortrait:GetTexture()) then
        heroPortrait:SetTexture(LOGO_TEXTURE_PATH)
    end

    local heroLevelText = heroCard:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    heroLevelText:SetPoint("TOPLEFT", heroPortraitFrame, "TOPRIGHT", 12, -1)
    heroLevelText:SetText("|cffffd100[LEVEL 1]|r Novice")

    local heroGSText = heroCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    heroGSText:SetPoint("TOPRIGHT", heroCard, "TOPRIGHT", -14, -11)
    heroGSText:SetText("GearScore: |cffffffff0|r")

    local heroStatsText = heroCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    heroStatsText:SetPoint("TOPLEFT", heroLevelText, "BOTTOMLEFT", 0, -5)
    heroStatsText:SetText(
        "Peak: |cffffd1000|r  •  Average iLvl: |cffffffff0|r  •  Upgrades: |cff59f0dc0|r  •  Trophies: |cffb4e6340/10|r")

    local heroNextText = heroCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    heroNextText:SetPoint("TOPRIGHT", heroGSText, "BOTTOMRIGHT", 0, -4)
    heroNextText:SetText("")

    local xpBarBg = CreateFrame("Frame", nil, heroCard)
    xpBarBg:SetPoint("BOTTOMLEFT", heroCard, "BOTTOMLEFT", 12, 10)
    xpBarBg:SetSize(DASH_CARD_W - 24, 20)
    paintFlatBox(xpBarBg, { 0.06, 0.07, 0.09, 0.96 }, DASH_THEME.borderSubtle)

    local xpBarFill = xpBarBg:CreateTexture(nil, "ARTWORK")
    xpBarFill:SetPoint("TOPLEFT", xpBarBg, "TOPLEFT", 1, -1)
    xpBarFill:SetPoint("BOTTOMLEFT", xpBarBg, "BOTTOMLEFT", 1, 1)
    xpBarFill:SetWidth(1)
    xpBarFill:SetTexture(WHITE8X8)
    xpBarFill:SetVertexColor(0.18, 0.72, 0.40, 0.92)
    xpBarFill:Hide()

    local xpBarCursor = xpBarBg:CreateTexture(nil, "OVERLAY")
    xpBarCursor:SetSize(2, 18)
    xpBarCursor:SetPoint("RIGHT", xpBarFill, "RIGHT", 0, 0)
    xpBarCursor:SetTexture(WHITE8X8)
    xpBarCursor:SetVertexColor(1.0, 0.92, 0.45, 0.95)
    xpBarCursor:Hide()

    local xpBarText = xpBarBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    xpBarText:SetPoint("CENTER", xpBarBg, "CENTER", 0, 0)
    xpBarText:SetText("0 / 25 GS to Next Level (0%)")

    progy = registerRow(progChild, heroCard, "progression", progy, 102)

    -- Compact 3-Column Progression Summary Strip
    local milestoneCard = CreateFrame("Frame", nil, progChild)
    milestoneCard:SetSize(DASH_CARD_W, 44)
    paintFlatBox(milestoneCard, DASH_THEME.headerBg, DASH_THEME.borderSubtle)
    milestoneCard.searchText = "milestone stage tier next rank best upgrade equipped slots"

    local mColW = math.floor(DASH_CARD_W / 3)
    local mSep1 = milestoneCard:CreateTexture(nil, "ARTWORK")
    mSep1:SetSize(1, 28)
    mSep1:SetPoint("LEFT", milestoneCard, "LEFT", mColW, 0)
    mSep1:SetTexture(WHITE8X8)
    mSep1:SetVertexColor(0.24, 0.25, 0.28, 0.9)

    local mSep2 = milestoneCard:CreateTexture(nil, "ARTWORK")
    mSep2:SetSize(1, 28)
    mSep2:SetPoint("LEFT", milestoneCard, "LEFT", mColW * 2, 0)
    mSep2:SetTexture(WHITE8X8)
    mSep2:SetVertexColor(0.24, 0.25, 0.28, 0.9)

    local mCol1Label = milestoneCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    mCol1Label:SetPoint("TOPLEFT", milestoneCard, "TOPLEFT", 12, -7)
    mCol1Label:SetText("NEXT GEAR RANK")

    local mCol1Val = milestoneCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mCol1Val:SetPoint("BOTTOMLEFT", milestoneCard, "BOTTOMLEFT", 12, 7)
    mCol1Val:SetWidth(mColW - 22)
    mCol1Val:SetJustifyH("LEFT")
    mCol1Val:SetText("Lv.2 (+25 GS)")

    local mCol2Label = milestoneCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    mCol2Label:SetPoint("TOPLEFT", milestoneCard, "TOPLEFT", mColW + 12, -7)
    mCol2Label:SetText("PROGRESSION STAGE")

    local mCol2Val = milestoneCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mCol2Val:SetPoint("BOTTOMLEFT", milestoneCard, "BOTTOMLEFT", mColW + 12, 7)
    mCol2Val:SetWidth(mColW - 22)
    mCol2Val:SetJustifyH("LEFT")
    mCol2Val:SetText("Leveling")

    local mCol3Label = milestoneCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    mCol3Label:SetPoint("TOPLEFT", milestoneCard, "TOPLEFT", mColW * 2 + 12, -7)
    mCol3Label:SetText("BEST RECORDED GAIN")

    local mCol3Val = milestoneCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mCol3Val:SetPoint("BOTTOMLEFT", milestoneCard, "BOTTOMLEFT", mColW * 2 + 12, 7)
    mCol3Val:SetWidth(mColW - 22)
    mCol3Val:SetJustifyH("LEFT")
    mCol3Val:SetText("No upgrades logged yet")

    progy = registerRow(progChild, milestoneCard, "progression", progy, 44)

    -- Milestone Trophies Section
    progy = addSectionHeader(progChild, "Milestone Trophies & Achievements", progy, "progression")

    local trophyCard = CreateFrame("Frame", nil, progChild)
    trophyCard:SetSize(DASH_CARD_W, 126)
    paintFlatBox(trophyCard, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
    trophyCard.searchText = "trophies achievements milestones rewards badges"

    local trophyButtons = {}
    local trophyDefs = (TT and TT.GetTrophyDefinitions and TT:GetTrophyDefinitions()) or {}

    ---@param defId string
    ---@param rec TacoTipProgressionRecord?
    ---@param lvl TacoTipGearLevelInfo?
    ---@return string?
    local function getTrophyProgressHint(defId, rec, lvl)
        local curLvl = (lvl and lvl.level) or 1
        local histCount = (rec and rec.history and #rec.history) or 0
        if (defId == "level_10") then return string.format("Progress: Gear Level %d / 10", curLvl) end
        if (defId == "level_20") then return string.format("Progress: Gear Level %d / 20", curLvl) end
        if (defId == "level_30") then return string.format("Progress: Gear Level %d / 30", curLvl) end
        if (defId == "level_40") then return string.format("Progress: Gear Level %d / 40", curLvl) end
        if (defId == "level_50") then return string.format("Progress: Gear Level %d / 50", curLvl) end
        if (defId == "upgrade_hunter") then return string.format("Progress: %d / 25 upgrades recorded", histCount) end
        if (defId == "century_club") then return string.format("Progress: %d / 100 upgrades recorded", histCount) end
        return nil
    end

    local trophyBtnW = math.floor((DASH_CARD_W - 24 - 4 * 8) / 5)
    for i, def in ipairs(trophyDefs --[[@as TacoTipTrophyDefinition[] ]]) do
        local col = ((i - 1) % 5)
        local row = math.floor((i - 1) / 5)
        local x = 12 + col * (trophyBtnW + 8)
        local y = -8 - row * (52 + 6)

        local tBtn = CreateFrame("Frame", nil, trophyCard) --[[@as TacoTipFlatFrame]]
        tBtn:SetSize(trophyBtnW, 52)
        tBtn:SetPoint("TOPLEFT", trophyCard, "TOPLEFT", x, y)
        paintFlatBox(tBtn, DASH_THEME.headerBg, DASH_THEME.borderSubtle)
        tBtn:EnableMouse(true)
        tBtn.def = def

        local tIcon = tBtn:CreateTexture(nil, "ARTWORK")
        tIcon:SetSize(24, 24)
        tIcon:SetPoint("TOPLEFT", tBtn, "TOPLEFT", 6, -6)
        tIcon:SetTexture(def.icon or "Interface\\Icons\\achievement_general")
        if (not tIcon:GetTexture()) then
            tIcon:SetTexture("Interface\\Icons\\achievement_general")
        end
        if (tIcon.SetTexCoord) then tIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        if (tIcon.SetDesaturated) then tIcon:SetDesaturated(true) end
        if (tIcon.SetAlpha) then tIcon:SetAlpha(0.35) end
        tBtn.icon = tIcon

        local tName = tBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        tName:SetPoint("TOPLEFT", tIcon, "TOPRIGHT", 6, 1)
        tName:SetPoint("RIGHT", tBtn, "RIGHT", -4, 0)
        tName:SetJustifyH("LEFT")
        tName:SetText(def.name)
        tBtn.name = tName

        local tStatus = tBtn:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        tStatus:SetPoint("TOPLEFT", tName, "BOTTOMLEFT", 0, -2)
        tStatus:SetPoint("RIGHT", tBtn, "RIGHT", -4, 0)
        tStatus:SetJustifyH("LEFT")
        tStatus:SetText("Locked")
        tBtn.status = tStatus

        tBtn:SetScript("OnEnter", ---@param self TacoTipFlatFrame
            function(self)
                self:SetFlatColors(DASH_THEME.cardActiveBg, DASH_THEME.borderGold)
                if (self.def) then
                    local rec = (TT and TT.GetPlayerProgression and TT:GetPlayerProgression()) --[[@as TacoTipProgressionRecord?]]
                    local tr = (rec and rec.trophies and rec.trophies[self.def.id]) --[[@as table?]]
                    local desc = self.def.desc or ""
                    if (tr and tr.unlockedAt) then
                        local dateFn = _G.date
                        local dateStr = (type(dateFn) == "function") and
                            tostring(dateFn("%Y-%m-%d %H:%M", tr.unlockedAt)) or
                            tostring(tr.unlockedAt)
                        desc = desc .. "\n\n|cffb4e634✓ Unlocked: " .. dateStr .. "|r"
                        if (tr.score) then
                            desc = desc .. string.format("\n|cffffd100GearScore at unlock: %d|r", tr.score)
                        end
                    else
                        local curLvl = ((TT and TT.GetGearLevelInfo and rec) and TT:GetGearLevelInfo(rec.currentScore or 0) or
                            nil) --[[@as table?]]
                        local progressHint = getTrophyProgressHint(self.def.id, rec, curLvl)
                        if (progressHint) then
                            desc = desc .. "\n\n|cff59f0dc" .. progressHint .. "|r"
                        end
                        desc = desc .. "\n|cff888888Status: Locked|r"
                    end
                    showHoverTooltip(self, self.def.name, desc)
                end
            end)
        tBtn:SetScript("OnLeave", ---@param self TacoTipFlatFrame
            function(self)
                local rec = (TT and TT.GetPlayerProgression and TT:GetPlayerProgression()) --[[@as TacoTipProgressionRecord?]]
                local tr = (rec and rec.trophies and self.def and rec.trophies[self.def.id]) --[[@as table?]]
                if (tr) then
                    self:SetFlatColors(DASH_THEME.headerBg, DASH_THEME.borderEmerald)
                else
                    self:SetFlatColors(DASH_THEME.headerBg, DASH_THEME.borderSubtle)
                end
                if (GameTooltip) then
                    GameTooltip:Hide()
                end
            end)

        trophyButtons[i] = tBtn
    end

    progy = registerRow(progChild, trophyCard, "progression", progy, 126)

    -- Equipment Upgrade Chronicle Section
    progy = addSectionHeader(progChild, "Equipment Upgrade Chronicle", progy, "progression")

    local chronicleContainer = CreateFrame("Frame", nil, progChild)
    chronicleContainer:SetSize(DASH_CARD_W, 330)
    paintFlatBox(chronicleContainer, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
    chronicleContainer.searchText = "chronicle upgrade history equipment gear log items"

    local currentFilter = "all"
    local chronicleOffset = 0
    local visibleChronicleRows = 8
    local cachedHistoryList = {}

    local filterAllBtn = createFlatActionCard(chronicleContainer, 72, 22, "All Slots", "gold")
    filterAllBtn:SetPoint("TOPLEFT", chronicleContainer, "TOPLEFT", 10, -8)

    local filterWeaponsBtn = createFlatActionCard(chronicleContainer, 76, 22, "Weapons", "plain")
    filterWeaponsBtn:SetPoint("LEFT", filterAllBtn, "RIGHT", 6, 0)

    local filterArmorBtn = createFlatActionCard(chronicleContainer, 66, 22, "Armor", "plain")
    filterArmorBtn:SetPoint("LEFT", filterWeaponsBtn, "RIGHT", 6, 0)

    local filterAccBtn = createFlatActionCard(chronicleContainer, 88, 22, "Accessories", "plain")
    filterAccBtn:SetPoint("LEFT", filterArmorBtn, "RIGHT", 6, 0)

    local chronicleCountText = chronicleContainer:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    chronicleCountText:SetPoint("TOPRIGHT", chronicleContainer, "TOPRIGHT", -12, -13)
    chronicleCountText:SetText("|cff9ba3ae0 upgrades recorded|r")

    -- Column Header Bar
    local colBar = CreateFrame("Frame", nil, chronicleContainer)
    colBar:SetSize(DASH_CARD_W - 20, 20)
    colBar:SetPoint("TOPLEFT", chronicleContainer, "TOPLEFT", 10, -36)
    paintFlatBox(colBar, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

    local cHeadTime = colBar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cHeadTime:SetPoint("LEFT", colBar, "LEFT", 8, 0)
    cHeadTime:SetText("|cffffd100Date/Time|r")

    local cHeadSlot = colBar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cHeadSlot:SetPoint("LEFT", colBar, "LEFT", 110, 0)
    cHeadSlot:SetText("|cffffd100Slot|r")

    local cHeadPath = colBar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cHeadPath:SetPoint("LEFT", colBar, "LEFT", 210, 0)
    cHeadPath:SetText("|cffffd100Equipment Upgrade Path|r")

    local cHeadDelta = colBar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cHeadDelta:SetPoint("RIGHT", colBar, "RIGHT", -20, 0)
    cHeadDelta:SetText("|cffffd100Delta|r")

    local chronicleEmptyText = chronicleContainer:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    chronicleEmptyText:SetPoint("CENTER", chronicleContainer, "CENTER", -6, -24)
    chronicleEmptyText:SetWidth(520)
    chronicleEmptyText:SetJustifyH("CENTER")
    chronicleEmptyText:SetText(
        "No equipment upgrades recorded for this filter yet.\nEquip new gear or click 'Snapshot Current Gear' below.")
    chronicleEmptyText:Hide()

    -- 8 Rows
    local chronicleRows = {}
    for r = 1, visibleChronicleRows do
        local row = CreateFrame("Button", nil, chronicleContainer)
        row:SetSize(DASH_CARD_W - 40, 26)
        row:SetPoint("TOPLEFT", chronicleContainer, "TOPLEFT", 10, -58 - (r - 1) * 28)

        local rbg = row:CreateTexture(nil, "BACKGROUND")
        rbg:SetAllPoints()
        if (r % 2 == 0) then
            rbg:SetColorTexture(1, 1, 1, 0.03)
        else
            rbg:SetColorTexture(0, 0, 0, 0.20)
        end
        row.bg = rbg

        local rTime = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        rTime:SetPoint("LEFT", row, "LEFT", 8, 0)
        rTime:SetWidth(96)
        rTime:SetJustifyH("LEFT")
        row.timeTxt = rTime

        local rSlot = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rSlot:SetPoint("LEFT", row, "LEFT", 110, 0)
        rSlot:SetWidth(90)
        rSlot:SetJustifyH("LEFT")
        row.slotTxt = rSlot

        local rPath = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rPath:SetPoint("LEFT", row, "LEFT", 210, 0)
        rPath:SetPoint("RIGHT", row, "RIGHT", -90, 0)
        rPath:SetJustifyH("LEFT")
        row.pathTxt = rPath

        local rDelta = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rDelta:SetPoint("RIGHT", row, "RIGHT", -16, 0)
        rDelta:SetWidth(70)
        rDelta:SetJustifyH("RIGHT")
        row.deltaTxt = rDelta

        row:SetScript("OnEnter", function(self)
            self.bg:SetColorTexture(1.0, 0.78, 0.12, 0.15)
            if (self.entry and GameTooltip) then
                if (self.entry.newLink and type(GameTooltip.SetHyperlink) == "function") then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:ClearLines()
                    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, self.entry.newLink)
                    if (ok) then
                        if (type(GameTooltip.AddLine) == "function") then
                            GameTooltip:AddLine(" ")
                            local dVal = self.entry.deltaGS or 0
                            local dStr = (dVal > 0) and string.format("|cffb4e634+%d GS|r", dVal)
                                or (dVal < 0 and string.format("|cffff4d4d%d GS|r", dVal) or "|cffffff00NEW|r")
                            GameTooltip:AddDoubleLine("TacoTip Upgrade Delta:", dStr, 0.7, 0.75, 0.82, 1, 1, 1)
                            if (self.entry.oldLink) then
                                GameTooltip:AddLine("Replaced: " .. tostring(self.entry.oldLink), 0.75, 0.78, 0.84, true)
                            end
                            GameTooltip:AddLine("Shift-Click row to link item in chat.", 0.55, 0.60, 0.68, true)
                        end
                        GameTooltip:Show()
                        return
                    end
                end
                showHoverTooltip(self, self.entry.slotName or "Equipment Upgrade",
                    string.format("Item: %s\nGearScore: %d (%+d GS)\niLvl: %d\n\nShift-Click row to link item in chat.",
                        self.entry.newLink or "Unknown",
                        self.entry.newGS or 0,
                        self.entry.deltaGS or 0,
                        self.entry.newILvl or 0))
            end
        end)
        row:SetScript("OnLeave", function(self)
            if (r % 2 == 0) then
                self.bg:SetColorTexture(1, 1, 1, 0.03)
            else
                self.bg:SetColorTexture(0, 0, 0, 0.20)
            end
            if (GameTooltip) then
                GameTooltip:Hide()
            end
        end)
        row:SetScript("OnClick", function(self)
            if (IsShiftKeyDown() and self.entry and self.entry.newLink) then
                local insertFn = _G.ChatEdit_InsertLink
                if (type(insertFn) == "function") then
                    pcall(insertFn, self.entry.newLink)
                end
            end
        end)

        chronicleRows[r] = row
    end

    -- Scrollbar for Chronicle
    local cScrollBar = CreateFrame("Slider", nil, chronicleContainer)
    cScrollBar:SetPoint("TOPRIGHT", chronicleContainer, "TOPRIGHT", -8, -58)
    cScrollBar:SetPoint("BOTTOMRIGHT", chronicleContainer, "BOTTOMRIGHT", -8, 12)
    cScrollBar:SetWidth(12)
    cScrollBar:SetOrientation("VERTICAL")
    cScrollBar:SetMinMaxValues(0, 0)
    cScrollBar:SetValue(0)
    cScrollBar:SetValueStep(1)
    paintFlatBox(cScrollBar, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

    local cThumb = cScrollBar:CreateTexture(nil, "OVERLAY")
    cThumb:SetTexture(WHITE8X8)
    cThumb:SetSize(10, 24)
    cThumb:SetVertexColor(0.85, 0.65, 0.15, 0.8)
    cScrollBar:SetThumbTexture(cThumb)

    cScrollBar:SetScript("OnValueChanged", function(...)
        local val = select(2, ...) --[[@as number]]
        chronicleOffset = math.floor(val)
        if (frame.RefreshChronicleList) then
            frame:RefreshChronicleList()
        end
    end)

    chronicleContainer:EnableMouseWheel(true)
    chronicleContainer:SetScript("OnMouseWheel", function(...)
        local delta = (select(2, ...)) --[[@as number]] --[[@as number]]
        local cur = cScrollBar:GetValue()
        local minVal, maxVal = cScrollBar:GetMinMaxValues()
        if (delta > 0) then
            cScrollBar:SetValue(math.max(minVal, cur - 1))
        else
            cScrollBar:SetValue(math.min(maxVal, cur + 1))
        end
    end)

    progy = registerRow(progChild, chronicleContainer, "progression", progy, 330)

    -- Progression Preferences & Actions
    progy = addSectionHeader(progChild, "Progression Settings & Actions", progy, "progression")

    syncControls.progression_chat = createGridPillToggle(progChild, "Chat Level-Up & Trophy Alerts",
        "Print a private notification to your chat window whenever your gear rank levels up or you unlock a trophy.",
        TacoTipConfig.progression_chat == true, function(v)
            TacoTipConfig.progression_chat = v
            onSettingChanged()
        end)
    progy = registerRow(progChild, syncControls.progression_chat, "progression", progy)

    syncControls.progression_sound = createGridPillToggle(progChild, "Level-Up Sound Fanfare",
        "Play a triumphant fanfare sound effect upon gaining a gear level.",
        TacoTipConfig.progression_sound == true, function(v)
            TacoTipConfig.progression_sound = v
            if (syncControls.general_sound and syncControls.general_sound.SetChecked) then
                syncControls.general_sound:SetChecked(v)
            end
            onSettingChanged()
        end)
    progy = registerRow(progChild, syncControls.progression_sound, "progression", progy)

    -- Action bar with 3 buttons
    local progActionCard = CreateFrame("Frame", nil, progChild)
    progActionCard:SetSize(DASH_CARD_W, 48)
    paintFlatBox(progActionCard, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
    progActionCard.searchText = "snapshot export reset clear progression gear history"

    local snapBtn = createFlatActionCard(progActionCard, 150, 26, "Snapshot Current Gear", "emerald", function()
        if (TT.EvaluatePlayerEquipment) then
            TT:EvaluatePlayerEquipment(false, true)
            if (frame.RefreshProgression) then frame:RefreshProgression() end
            local rec = (TT.GetPlayerProgression and TT:GetPlayerProgression()) --[[@as TacoTipProgressionRecord?]]
            local count = rec and rec.history and #rec.history or 0
            print(string.format(
                "|cFFFFB81C[TacoTip]|r |cFFB4E634Equipment snapshot evaluated! (%d item(s) in chronicle)|r", count))
        end
    end, "Snapshot Gear", "Immediately scan your currently equipped gear and log any upgrades.")
    snapBtn:SetPoint("LEFT", progActionCard, "LEFT", 12, 0)

    local exportProgBtn = createFlatActionCard(progActionCard, 140, 26, "Export Progress Log", "gold", function()
        if (TT and TT.ExportProgressionReport) then
            local rep = TT:ExportProgressionReport() --[[@as string]]
            if (frame.SelectTab) then
                frame:SelectTab("diagnostics")
            end
            local diagB = _G.TacoTipDashboardDiagScroll and
                _G.TacoTipDashboardDiagScroll:GetScrollChild() --[[@as EditBox?]]
            if (diagB and diagB.SetText) then
                diagB:SetText(rep)
                diagB:SetFocus()
                diagB:HighlightText()
                print(
                    "|cFFFFB81C[TacoTip]|r Progression log generated in Diagnostics tab. Press |cFFFFD100Ctrl+C|r to copy!")
            end
        end
    end, "Export Log", "Generate a markdown summary of your gear progression, trophies, and upgrades.")
    exportProgBtn:SetPoint("LEFT", snapBtn, "RIGHT", 10, 0)

    local resetConfirm = false
    local clearProgBtn = createFlatActionCard(progActionCard, 130, 26, "Clear History", "danger", function(self)
        if (not resetConfirm) then
            resetConfirm = true
            self.text:SetText("Confirm Reset?")
            self:SetFlatColors({ 0.35, 0.10, 0.10, 1.0 }, DASH_THEME.borderAmber)
        else
            resetConfirm = false
            self.text:SetText("Clear History")
            self:SetFlatColors(DASH_THEME.cardBg, DASH_THEME.borderSubtle)
            if (TT and TT.ClearPlayerProgression) then
                TT:ClearPlayerProgression()
                if (frame.RefreshProgression) then frame:RefreshProgression() end
                print("|cFFFFB81C[TacoTip]|r Progression chronicle cleared for this character.")
            end
        end
    end, "Reset History", "Clear the upgrade chronicle and trophy progress for this character.")
    clearProgBtn:SetPoint("LEFT", exportProgBtn, "RIGHT", 10, 0)

    progy = registerRow(progChild, progActionCard, "progression", progy, 48)
    tabDefaultHeights.progression = math.abs(progy) + 20
    progChild:SetHeight(tabDefaultHeights.progression)

    -- Filter and refresh helpers
    ---@param list table[]
    ---@param filter string
    ---@return table[]
    local function filterChronicle(list, filter)
        local out = {}
        for _, entry in ipairs(list) do
            local sID = entry.slotID --[[@as integer?]]
            local match = true
            if (filter == "weapons") then
                match = (sID == 16 or sID == 17 or sID == 18)
            elseif (filter == "armor") then
                match = (sID == 1 or sID == 3 or sID == 5 or sID == 6 or sID == 7 or sID == 8 or sID == 9 or sID == 10)
            elseif (filter == "acc") then
                match = (sID == 2 or sID == 11 or sID == 12 or sID == 13 or sID == 14 or sID == 15)
            end
            if (match) then
                out[#out + 1] = entry
            end
        end
        return out
    end

    ---@param active string
    local function updateFilterButtons(active)
        currentFilter = active
        chronicleOffset = 0
        local activeBg = DASH_THEME.cardActiveBg
        local idleBg = DASH_THEME.cardBg
        filterAllBtn:SetFlatColors(active == "all" and activeBg or idleBg,
            active == "all" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        filterWeaponsBtn:SetFlatColors(active == "weapons" and activeBg or idleBg,
            active == "weapons" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        filterArmorBtn:SetFlatColors(active == "armor" and activeBg or idleBg,
            active == "armor" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        filterAccBtn:SetFlatColors(active == "acc" and activeBg or idleBg,
            active == "acc" and DASH_THEME.borderGold or DASH_THEME.borderSubtle)
        cScrollBar:SetValue(0)
        if (frame.RefreshProgression) then frame:RefreshProgression() end
    end

    filterAllBtn:SetScript("OnMouseDown", function() updateFilterButtons("all") end)
    filterWeaponsBtn:SetScript("OnMouseDown", function() updateFilterButtons("weapons") end)
    filterArmorBtn:SetScript("OnMouseDown", function() updateFilterButtons("armor") end)
    filterAccBtn:SetScript("OnMouseDown", function() updateFilterButtons("acc") end)

    frame.RefreshChronicleList = function()
        local total = #cachedHistoryList
        local maxOffset = math.max(0, total - visibleChronicleRows)
        if (chronicleOffset > maxOffset) then
            chronicleOffset = maxOffset
        end
        cScrollBar:SetMinMaxValues(0, maxOffset)
        if (maxOffset > 0) then
            local thumbH = math.max(20, math.min(120, math.floor(170 * (visibleChronicleRows / total))))
            cThumb:SetSize(10, thumbH)
            cThumb:SetVertexColor(0.85, 0.65, 0.15, 0.85)
        else
            cThumb:SetSize(10, 48)
            cThumb:SetVertexColor(0.45, 0.48, 0.54, 0.35)
        end
        if (total == 0) then
            chronicleEmptyText:Show()
        else
            chronicleEmptyText:Hide()
        end

        for r = 1, visibleChronicleRows do
            local idx = chronicleOffset + r
            local row = chronicleRows[r]
            local entry = cachedHistoryList[idx]
            if (entry and row) then
                row.entry = entry
                row:Show()
                local dateFn = _G.date
                local tStr = entry.time and
                    ((type(dateFn) == "function") and dateFn("%m/%d %H:%M", entry.time) or tostring(entry.time)) or "--"
                row.timeTxt:SetText(tStr)
                row.slotTxt:SetText(string.format("|cffffd100%s|r", entry.slotName or "Slot"))

                local oldTxt = entry.oldLink or
                    (entry.oldGS and entry.oldGS > 0 and ("GS " .. tostring(entry.oldGS)) or "None")
                local newTxt = entry.newLink or ("GS " .. tostring(entry.newGS or 0))
                row.pathTxt:SetText(string.format("%s |cff888888→|r %s", oldTxt, newTxt))

                local dGS = entry.deltaGS or 0
                if (dGS > 0) then
                    row.deltaTxt:SetText(string.format("|cffb4e634+%d GS|r", dGS))
                elseif (dGS < 0) then
                    row.deltaTxt:SetText(string.format("|cffff4d4d%d GS|r", dGS))
                else
                    row.deltaTxt:SetText("|cffffff00NEW|r")
                end
            elseif (row) then
                row.entry = nil
                row:Hide()
            end
        end
    end

    frame.RefreshProgression = function()
        if (not TT or not TT.GetPlayerProgression) then return end
        local rec = TT:GetPlayerProgression() --[[@as TacoTipProgressionRecord]]
        local currentScore = rec.currentScore or 0
        local peakScore = math.max(currentScore, rec.peakScore or 0)
        local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
        local myGUID = TT.safeUnitGUID and TT.safeUnitGUID("player") or nil
        local realmRankPart = ""
        if (type(rankDB) == "table" and myGUID) then
            if (type(rankDB.GetRecord) == "function") then
                local okRec, dbRec = pcall(rankDB.GetRecord, myGUID)
                local recPeakGs = (okRec and type(dbRec) == "table") and tonumber(dbRec.peakGs) or nil
                if (recPeakGs) then
                    peakScore = math.max(peakScore, math.floor(recPeakGs + 0.5))
                end
            end
            if (type(rankDB.GetPlayerRank) == "function") then
                ---@type boolean, number?, number?, number?, number?
                local okRank, ov, _, _, tot = pcall(rankDB.GetPlayerRank, myGUID)
                local ovNum, totNum = tonumber(ov), tonumber(tot)
                if (okRank and ovNum and ovNum > 0 and totNum and totNum > 0) then
                    local topPct = math.max(0.1, (ovNum / totNum) * 100)
                    realmRankPart = string.format("  •  Realm: |cffb4e634#%d|r (Top %.1f%%)", ovNum, topPct)
                end
            end
        end
        local levelInfo = TT:GetGearLevelInfo(currentScore) --[[@as table]]

        -- Update Hero Card
        local tierHex = levelInfo.tierColorHex or "FFFFD100"
        local peakBadge = ""
        if (currentScore > 0 and currentScore >= peakScore) then
            peakBadge = "  |cffffd100[ALL-TIME PEAK]|r"
        elseif (peakScore > currentScore) then
            peakBadge = string.format("  |cff9ba3ae(-%d from Peak)|r", peakScore - currentScore)
        end
        heroLevelText:SetText(string.format("|c%s[LEVEL %d]|r %s", tierHex, levelInfo.level, levelInfo.title))
        heroGSText:SetText(string.format("GearScore: |c%s%s|r%s", tierHex, tostring(currentScore), peakBadge))
        heroNextText:SetText(string.format("|cff9ba3aeNext Rank:|r |cffb4e634+%d GS|r", levelInfo.remaining or 0))

        local unlockedCount = 0
        for _ in pairs(rec.trophies) do unlockedCount = unlockedCount + 1 end
        heroStatsText:SetText(string.format(
            "Peak: |cffffd100%d|r  •  Average iLvl: |cffffffff%d|r  •  Upgrades: |cff59f0dc%d|r  •  Trophies: |cffb4e634%d/%d|r%s",
            peakScore,
            math.floor(rec.avgItemLevel or 0),
            #rec.history,
            unlockedCount,
            #trophyDefs,
            realmRankPart))

        -- Update XP bar using live track width (fallback 734 = 736 - 2)
        local pct = math.min(100, math.max(0, levelInfo.percent or 0))
        local xpTrackW = (xpBarBg.GetWidth and xpBarBg:GetWidth()) or 736
        if (xpTrackW < 100) then xpTrackW = 736 end
        local xpInnerW = math.max(10, xpTrackW - 2)
        if (pct > 0) then
            local fillW = math.min(xpInnerW, math.max(2, math.floor(xpInnerW * (pct / 100) + 0.5)))
            xpBarFill:SetWidth(fillW)
            xpBarFill:Show()
            xpBarCursor:Show()
        else
            xpBarFill:SetWidth(1)
            xpBarFill:Hide()
            xpBarCursor:Hide()
        end
        local gsGlobal = rawget(_G, "TT_GS") --[[@as TacoTipGearScore?]]
        if (currentScore > 0 and gsGlobal and gsGlobal.GetQuality) then
            local qr, qg, qb = gsGlobal:GetQuality(currentScore)
            if (qr and qg and qb) then
                xpBarFill:SetVertexColor(qr, qg, qb, 0.86)
            end
        else
            xpBarFill:SetVertexColor(0.18, 0.72, 0.40, 0.90)
        end
        xpBarText:SetText(string.format("%d / %d GS to Level %d (%d%%)",
            levelInfo.progress, levelInfo.step, levelInfo.level + 1, pct))

        -- Update 3-Column Milestone Strip
        mCol1Val:SetText(string.format("|c%sLv.%d|r  |cff9ba3ae(%d GS left)|r",
            tierHex, (levelInfo.level or 1) + 1, levelInfo.remaining or 0))
        if (CI and CI.IsForever and CI:IsForever() and TT.GetForeverProgressSection) then
            local foreverCap = math.max(1500, peakScore)
            local fSec, _, fIdx = TT:GetForeverProgressSection(currentScore, foreverCap)
            local list = TT.FOREVER_GS_SECTIONS
            local nextSec = (list and type(fIdx) == "number") and list[fIdx + 1] or nil
            if (nextSec) then
                mCol2Val:SetText(string.format("|c%s%s|r → |c%s%s|r (+%d)",
                    fSec.hex, fSec.label, nextSec.hex, nextSec.label, math.max(0, nextSec.minGS - currentScore)))
            else
                mCol2Val:SetText(string.format("|c%s%s|r (%d+ GS)", fSec.hex, fSec.label, fSec.minGS))
            end
        else
            local tierLabel = "Starter"
            local qr, qg, qb = 1, 1, 1
            if (gsGlobal and gsGlobal.GetQuality) then
                local cr, cg, cb, qDesc = gsGlobal:GetQuality(currentScore)
                qr, qg, qb = cr or 1, cg or 1, cb or 1
                if (qDesc and qDesc ~= "") then tierLabel = qDesc end
            end
            ---@type number?, number?
            local capVal, bSize = nil, nil
            if (TT.GetGearScoreProgressCap) then
                capVal, bSize = TT:GetGearScoreProgressCap(currentScore, peakScore)
            end
            capVal = capVal or 1400
            bSize = bSize or 200
            local nextBracket = math.min(capVal, (math.floor(currentScore / bSize) + 1) * bSize)
            mCol2Val:SetText(string.format("|cff%02x%02x%02x%s|r · Next: %d GS",
                math.floor(qr * 255), math.floor(qg * 255), math.floor(qb * 255), tierLabel, nextBracket))
        end
        local bestEntry = nil --[[@as table?]]
        for _, h in ipairs(rec.history or {}) do
            ---@cast h table
            if ((tonumber(h.deltaGS) or 0) > (bestEntry and (tonumber(bestEntry.deltaGS) or 0) or 0)) then
                bestEntry = h
            end
        end
        if (bestEntry) then
            mCol3Val:SetText(string.format("|cffb4e634+%d GS|r · %s",
                tonumber(bestEntry.deltaGS) or 0, tostring(bestEntry.slotName or "Upgrade")))
        elseif ((tonumber(rec.equippedCount) or 0) > 0) then
            mCol3Val:SetText(string.format("|cff59f0dc%d / %d|r scored slots",
                tonumber(rec.equippedCount) or 0, tonumber(rec.totalSlots) or 17))
        else
            mCol3Val:SetText("|cff888888No upgrades logged yet|r")
        end

        if (heroPortrait and _G.SetPortraitTexture) then
            pcall(_G.SetPortraitTexture, heroPortrait, "player")
        end

        -- Update Trophies
        for _, tBtn in ipairs(trophyButtons) do
            local def = tBtn.def --[[@as table?]]
            if (def) then
                local tr = rec.trophies[def.id] --[[@as table?]]
                if (tr) then
                    if (tBtn.icon and tBtn.icon.SetDesaturated) then tBtn.icon:SetDesaturated(false) end
                    if (tBtn.icon and tBtn.icon.SetAlpha) then tBtn.icon:SetAlpha(1.0) end
                    tBtn.name:SetText(string.format("|cffffd100%s|r", def.name))
                    tBtn.status:SetText("|cffb4e634UNLOCKED|r")
                    tBtn:SetFlatColors(DASH_THEME.headerBg, DASH_THEME.borderEmerald)
                else
                    if (tBtn.icon and tBtn.icon.SetDesaturated) then tBtn.icon:SetDesaturated(true) end
                    if (tBtn.icon and tBtn.icon.SetAlpha) then tBtn.icon:SetAlpha(0.35) end
                    tBtn.name:SetText(string.format("|cff888888%s|r", def.name))
                    tBtn.status:SetText("|cff666666Locked|r")
                    tBtn:SetFlatColors(DASH_THEME.headerBg, DASH_THEME.borderSubtle)
                end
            end
        end

        -- Update Chronicle
        cachedHistoryList = filterChronicle(rec.history or {}, currentFilter)
        chronicleCountText:SetText(string.format("|cff9ba3aeShowing %d of %d upgrades|r", #cachedHistoryList,
            #(rec.history or {})))
        frame:RefreshChronicleList()
    end

    TT.RefreshProgressionDashboard = function()
        if (frame:IsShown()) then
            if (frame.RefreshHeaderProgress) then
                frame:RefreshHeaderProgress()
            end
            if (frame.activeTab == "progression" and frame.RefreshProgression) then
                frame:RefreshProgression()
            end
        end
    end

    -- ========================================================================
    -- Tab 8: Group / Raid Readiness & Gear Audit
    -- ========================================================================
    do
        local _, raidChild = createScrollCategory("raid", "Raid Audit", "Group & Raid Readiness Audit",
            "Live party and raid GearScore, average item level, role breakdown, and missing-inspect audit.", 8)
        ---@class TacoTipDashPanelFrame : TacoTipFlatFrame
        ---@field Refresh? fun()

        local raidPanel = buildRaidAuditPanel(raidChild, frame, DASH_CARD_W) --[[@as TacoTipDashPanelFrame]]
        raidPanel.searchText = "raid audit party group readiness inspect buffs tier consumables role"
        frame.RefreshRaidAudit = function()
            if (raidPanel and raidPanel.Refresh) then
                raidPanel.Refresh()
            end
        end
        local ry = registerRow(raidChild, raidPanel, "raid", 0, 492)
        tabDefaultHeights.raid = math.abs(ry) + 20
        raidChild:SetHeight(tabDefaultHeights.raid)
    end

    do
        local raidRefreshPending = false
        TT.RefreshRaidAuditDashboard = function()
            if (not frame:IsShown() or frame.activeTab ~= "raid" or not frame.RefreshRaidAudit) then
                return
            end
            if (raidRefreshPending) then return end
            local timerAfter = _G.C_Timer and _G.C_Timer.After
            if (type(timerAfter) == "function") then
                raidRefreshPending = true
                pcall(timerAfter, 0.25, function()
                    raidRefreshPending = false
                    if (frame:IsShown() and frame.activeTab == "raid" and frame.RefreshRaidAudit) then
                        frame:RefreshRaidAudit()
                    end
                end)
            else
                frame:RefreshRaidAudit()
            end
        end
    end

    -- ========================================================================
    -- Tab 9: Online Guild Roster (/tt guild)
    -- ========================================================================
    do
        local _, guildChild = createScrollCategory("guild", "Guild", "Guild Roster (Online)",
            "Live online guild GearScore, item level, rank, zone, and readiness overview.", 9)
        local guildPanel = buildGuildRosterPanel(guildChild, frame, DASH_CARD_W) --[[@as TacoTipDashPanelFrame]]
        guildPanel.searchText = "guild roster online members officer note motd rank whisper"
        frame.RefreshGuildRoster = function()
            if (guildPanel and guildPanel.Refresh) then
                guildPanel.Refresh()
            end
        end
        local gy = registerRow(guildChild, guildPanel, "guild", 0, 492)
        tabDefaultHeights.guild = math.abs(gy) + 20
        guildChild:SetHeight(tabDefaultHeights.guild)
    end

    do
        local guildRefreshPending = false
        TT.RefreshGuildDashboard = function()
            if (not frame:IsShown() or frame.activeTab ~= "guild" or not frame.RefreshGuildRoster) then
                return
            end
            if (guildRefreshPending) then return end
            local timerAfter = _G.C_Timer and _G.C_Timer.After
            if (type(timerAfter) == "function") then
                guildRefreshPending = true
                pcall(timerAfter, 0.35, function()
                    guildRefreshPending = false
                    if (frame:IsShown() and frame.activeTab == "guild" and frame.RefreshGuildRoster) then
                        frame:RefreshGuildRoster()
                    end
                end)
            else
                frame:RefreshGuildRoster()
            end
        end
    end

    -- ========================================================================
    -- Tab 10: Realm Leaderboard (Only when TacoTip_Extras is installed and loaded)
    -- ========================================================================
    if (hasExtras) then
        local _, extrasChild = createScrollCategory("extras", "Leaderboard", "Realm Leaderboard",
            "Server-wide GearScore rankings, peer-to-peer sync, and TacoTip Extras auditing.", 10)
        local ey = 0

        local noticeExtras = createNoticeBox(extrasChild, "|cffb4e634[CONNECTED]|r",
            "TacoTip Extras is connected. Live realm leaderboard rankings and peer-to-peer sync are active.", true)
        ey = registerStaticRow(extrasChild, noticeExtras, "extras", ey, 34, 8)

        ey = addSectionHeader(extrasChild, "Leaderboard & Server Rankings", ey, "extras")

        local syncStatusText
        local lbContainer, updateDashboardSyncProgress = buildDashboardLeaderboard(extrasChild, frame, DASH_CARD_W, {
            openFlatPickerMenu = openFlatPickerMenu,
            ---@param txt string
            setSyncStatusText = function(txt)
                if (syncStatusText) then
                    syncStatusText:SetText(txt)
                end
            end,
        })

        ey = registerRow(extrasChild, lbContainer, "extras", ey, 466)

        ey = addSectionHeader(extrasChild, "Peer-to-Peer Database Synchronization", ey, "extras")

        -- Action Card: Sync Now
        local syncCard = CreateFrame("Frame", nil, extrasChild)
        syncCard:SetSize(DASH_CARD_W, 56)
        paintFlatBox(syncCard, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        syncCard.searchText = "leaderboard sync now database peer p2p ttgssync broadcast extras"

        local syncIcon = syncCard:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        syncIcon:SetPoint("LEFT", syncCard, "LEFT", 14, 0)
        syncIcon:SetText("|cffb4e634[P2P]|r")

        local syncTitle = syncCard:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        syncTitle:SetPoint("TOPLEFT", syncIcon, "TOPRIGHT", 10, 4)
        syncTitle:SetText("Sync Database Now (/ttgssync)")

        local syncDesc = syncCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        syncDesc:SetPoint("TOPLEFT", syncTitle, "BOTTOMLEFT", 0, -2)
        syncDesc:SetPoint("RIGHT", syncCard, "RIGHT", -120, 0)
        syncDesc:SetJustifyH("LEFT")
        syncDesc:SetText("Broadcast sync queries to guild, party, and background sync channel.")

        syncStatusText = extrasChild:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")

        local syncBtn = createFlatActionCard(syncCard, 100, 26, "Sync Now", "emerald", function()
            local syncNow = rawget(_G, "TacoTipExtrasSyncNow") --[[@as function?]]
            if (type(syncNow) == "function") then
                pcall(syncNow, true)
            elseif (type(_G.SlashCmdList) == "table" and type(_G.SlashCmdList.TTGSSYNC) == "function") then
                pcall(_G.SlashCmdList.TTGSSYNC, "")
            end
            if (type(rawget(_G, "TacoTipExtrasGetSyncProgress")) == "function"
                    and type(updateDashboardSyncProgress) == "function") then
                updateDashboardSyncProgress()
            else
                syncStatusText:SetText("|cffb4e634✓ Sync request broadcast to peers!|r")
            end
            if (frame.RefreshEmbeddedLeaderboard) then frame:RefreshEmbeddedLeaderboard() end
        end, "Sync Now", "Trigger an immediate peer-to-peer sync with guild, party, and sync channel.")
        syncBtn:SetPoint("RIGHT", syncCard, "RIGHT", -12, 0)

        ey = registerRow(extrasChild, syncCard, "extras", ey, 56)

        syncStatusText:SetPoint("TOPLEFT", syncCard, "BOTTOMLEFT", 6, -3)
        ey = ey - 18

        if (type(rawget(_G, "TacoTipExtrasSetGuildOnlySync")) == "function") then
            local isGuildOnlyFn = rawget(_G, "TacoTipExtrasIsGuildOnlySync") --[[@as function?]]
            local guildOnlyInit = (type(isGuildOnlyFn) == "function") and isGuildOnlyFn() == true or false
            local guildSyncToggle = createPillToggle(extrasChild, "Guild-Only P2P Sync",
                "Sync only over Guild and Party/Raid channels without joining the public ttgssync channel.",
                guildOnlyInit, function(v)
                    local setter = rawget(_G, "TacoTipExtrasSetGuildOnlySync") --[[@as function?]]
                    if (type(setter) == "function") then
                        pcall(setter, v == true)
                    end
                end)
            ey = registerRow(extrasChild, guildSyncToggle, "extras", ey)
        end

        -- Action Card: Open Extras Settings
        local optCard = CreateFrame("Frame", nil, extrasChild)
        optCard:SetSize(DASH_CARD_W, 52)
        paintFlatBox(optCard, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        optCard.searchText = "leaderboard extras settings options configuration ex tte"

        local optIcon = optCard:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        optIcon:SetPoint("LEFT", optCard, "LEFT", 14, 0)
        optIcon:SetText("|cff9ba3ae[CFG]|r")

        local optTitle = optCard:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        optTitle:SetPoint("TOPLEFT", optIcon, "TOPRIGHT", 10, 4)
        optTitle:SetText("Extras Settings Panel (/ex)")

        local optDesc = optCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        optDesc:SetPoint("TOPLEFT", optTitle, "BOTTOMLEFT", 0, -2)
        optDesc:SetPoint("RIGHT", optCard, "RIGHT", -120, 0)
        optDesc:SetJustifyH("LEFT")
        optDesc:SetText("Configure advanced tooltip formatting, minimap icon, and equipment auditing.")

        local optBtn = createFlatActionCard(optCard, 100, 26, "Open Config", "plain", function()
            local openOpt = rawget(_G, "TacoTipExtrasOpenOptions") --[[@as function?]]
            if (type(openOpt) == "function") then
                pcall(openOpt)
            elseif (type(_G.SlashCmdList) == "table" and type(_G.SlashCmdList.TACOTIPEXTRAS) == "function") then
                pcall(_G.SlashCmdList.TACOTIPEXTRAS, "")
            end
        end, "Open Settings", "Open TacoTip Extras configuration panel.")
        optBtn:SetPoint("RIGHT", optCard, "RIGHT", -12, 0)

        ey = registerRow(extrasChild, optCard, "extras", ey, 52)

        ey = addSectionHeader(extrasChild, "Architecture & Privacy Notice", ey, "extras")

        local infoBox = createNoticeBox(extrasChild, "|cffffd100[INFO]|r",
            "No remote server or external database is used. All leaderboard rankings and gear records are synced peer-to-peer (P2P) in-game via WoW addon messages and saved directly to your local SavedVariables.",
            false, 50)
        ey = registerStaticRow(extrasChild, infoBox, "extras", ey, 50, 8)

        tabDefaultHeights.extras = math.abs(ey) + 20
        extrasChild:SetHeight(tabDefaultHeights.extras)
    end

    -- ========================================================================
    -- Tab 9: Diagnostics
    -- ========================================================================
    do
        local diag = addTab("diagnostics", "Diagnostics", 1, true)
        local dh = diag:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        dh:SetPoint("TOPLEFT", diag, "TOPLEFT", 0, 0)
        dh:SetText("|cffffd100System Diagnostics & Health Monitor|r")

        local verdictText = diag:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        verdictText:SetPoint("TOPLEFT", dh, "BOTTOMLEFT", 0, -6)

        local diagBoxFrame = CreateFrame("Frame", nil, diag)
        diagBoxFrame:SetPoint("TOPLEFT", verdictText, "BOTTOMLEFT", 0, -8)
        diagBoxFrame:SetPoint("BOTTOMRIGHT", diag, "BOTTOMRIGHT", -4, 38)
        paintFlatBox(diagBoxFrame, DASH_THEME.inputBg, DASH_THEME.borderSubtle)

        local diagScrollHolder = CreateFrame("Frame", nil, diagBoxFrame)
        diagScrollHolder:SetPoint("TOPLEFT", diagBoxFrame, "TOPLEFT", 8, -8)
        diagScrollHolder:SetPoint("BOTTOMRIGHT", diagBoxFrame, "BOTTOMRIGHT", -6, 8)
        local diagScroll = createDashboardScrollPage(diagScrollHolder, "TacoTipDashboardDiagScroll")

        local diagBox = CreateFrame("EditBox", nil, diagScroll)
        diagBox:SetMultiLine(true)
        diagBox:SetAutoFocus(false)
        diagBox:SetFontObject("GameFontHighlightSmall")
        diagBox:SetWidth(DASH_CARD_W - 38)
        diagBox:EnableMouseWheel(true)
        diagBox:SetScript("OnMouseWheel", function(...)
            local delta = (select(2, ...)) --[[@as number]] --[[@as number]]
            local fn = diagScroll:GetScript("OnMouseWheel")
            if (fn) then fn(diagScroll, delta) end
        end)
        ---@param self EditBox
        local function onDiagBoxEscape(self) self:ClearFocus() end
        diagBox:SetScript("OnEscapePressed", onDiagBoxEscape)
        diagScroll:SetScrollChild(diagBox)

        local diagView = "summary" -- "summary" | "traces" | "extras"
        local diagActionStatus = diag:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        diagActionStatus:SetPoint("TOPRIGHT", diag, "TOPRIGHT", -6, -4)
        diagActionStatus:SetJustifyH("RIGHT")
        diagActionStatus:SetText("")

        local function isExtrasDiagnosticsAvailable()
            if (type(rawget(_G, "TacoTipExtrasGetDiagnosticsReport")) == "function") then
                return true
            end
            return hasExtras == true
        end

        local traceToggleCard
        local extrasDiagCard

        local function updateDiagButtonVisuals()
            local extrasEnabled = isExtrasDiagnosticsAvailable()
            if (traceToggleCard and traceToggleCard.text) then
                if (diagView == "traces") then
                    traceToggleCard.text:SetText("View Summary Report")
                else
                    traceToggleCard.text:SetText("Error & Warning Traces")
                end
            end
            if (extrasDiagCard) then
                if (not extrasEnabled) then
                    extrasDiagCard:SetAlpha(0.55)
                    if (extrasDiagCard.SetFlatColors) then
                        extrasDiagCard:SetFlatColors({ 0.10, 0.10, 0.11, 0.65 }, { 0.24, 0.24, 0.26, 0.70 })
                    end
                    if (extrasDiagCard.text) then
                        extrasDiagCard.text:SetText("|cff6b7280Extras Diagnostics|r")
                    end
                else
                    extrasDiagCard:SetAlpha(1.0)
                    if (extrasDiagCard.SetFlatColors) then
                        if (diagView == "extras") then
                            extrasDiagCard:SetFlatColors(DASH_THEME.cardActiveBg, DASH_THEME.borderGold)
                        else
                            extrasDiagCard:SetFlatColors({ 0.15, 0.17, 0.21, 0.96 }, DASH_THEME.borderDiscord)
                        end
                    end
                    if (extrasDiagCard.text) then
                        extrasDiagCard.text:SetText(diagView == "extras" and "View Main Report" or "Extras Diagnostics")
                    end
                end
            end
        end

        frame.RefreshDiagnostics = function()
            if (diagView == "extras" and not isExtrasDiagnosticsAvailable()) then
                diagView = "summary"
            end
            updateDiagButtonVisuals()

            if (diagView == "extras") then
                verdictText:SetText("Status: |cff9a78d1[TACOTIP EXTRAS]|r Companion addon diagnostics snapshot")
                local getExtrasDiag = rawget(_G, "TacoTipExtrasGetDiagnosticsReport") --[[@as function?]]
                if (type(getExtrasDiag) == "function") then
                    local okEx, exReport = pcall(getExtrasDiag)
                    if (okEx and type(exReport) == "string" and exReport ~= "") then
                        diagBox:SetText(exReport)
                    else
                        diagBox:SetText("TacoTip Extras diagnostics failed: " .. tostring(exReport))
                    end
                else
                    diagBox:SetText("TacoTip Extras is loaded, but its diagnostics snapshot API is unavailable.")
                end
                return
            end

            local report, verdict = buildDiagnosticsReport()
            local statusLabel
            if (not verdict) then
                statusLabel = "|cffff4d4d[UNAVAILABLE]|r Diagnostics engine failed"
            elseif (not verdict.healthy) then
                if (verdict.severity == "error") then
                    statusLabel = "|cffff4d4d[FAILURES DETECTED]|r " .. tostring(verdict.text or "Errors logged")
                else
                    statusLabel = "|cffffd100[WARNINGS LOGGED]|r " .. tostring(verdict.text or "Warnings detected")
                end
            else
                statusLabel = "|cffb4e634[HEALTHY]|r " .. tostring(verdict.text or "All systems nominal")
            end
            verdictText:SetText("Status: " .. statusLabel)

            if (diagView == "traces") then
                local traces = TT.FormatDiagnosticTraces and TT:FormatDiagnosticTraces() or
                    "No detailed traces available."
                diagBox:SetText(traces)
            else
                diagBox:SetText(report)
            end
        end

        frame.ExportDiagnostics = function()
            -- Shift-click exports the machine-readable form. Same card, same
            -- layout: a fifth button did not fit the row and a hidden modifier
            -- costs nothing for the people who never press it.
            local wantsJSON = (type(IsShiftKeyDown) == "function") and IsShiftKeyDown() == true
            if (wantsJSON and TT.FormatDiagnosticJSON) then
                local okJSON, json = pcall(TT.FormatDiagnosticJSON, TT)
                if (okJSON and type(json) == "string") then
                    diagBox:SetText(json)
                    diagBox:SetFocus()
                    diagBox:HighlightText()
                    diagActionStatus:SetText("|cffb4e634JSON selected (Ctrl+C)|r")
                    print(
                        "|cff59f0dcTacoTip:|r JSON diagnostic report generated & selected! Press |cffffd100Ctrl+C|r to copy.")
                    return
                end
                print("|cff59f0dcTacoTip:|r JSON export failed: " .. tostring(json))
            end
            if (TT.FormatDiagnosticExport) then
                local exp = TT:FormatDiagnosticExport() --[[@as string]]
                diagBox:SetText(exp)
                diagBox:SetFocus()
                diagBox:HighlightText()
                diagActionStatus:SetText("|cffb4e634Markdown selected (Ctrl+C)|r")
                print(
                    "|cff59f0dcTacoTip:|r Markdown diagnostic report generated & selected! Press |cffffd100Ctrl+C|r to copy.")
            end
        end

        local copyCard = createFlatActionCard(diag, 96, 26, "Select (Ctrl+C)", "emerald", function()
            diagBox:SetFocus()
            diagBox:HighlightText()
            diagActionStatus:SetText("|cffb4e634Text selected (Ctrl+C)|r")
        end, "Copy report", "Selects the whole report. Press Ctrl+C, then paste it into Discord or a bug report.")
        copyCard:SetPoint("BOTTOMLEFT", diag, "BOTTOMLEFT", 0, 4)

        local exportCard = createFlatActionCard(diag, 108, 26, "Export Markdown", "emerald", function()
                if (frame.ExportDiagnostics) then
                    frame:ExportDiagnostics()
                end
            end, "Export Markdown",
            "Generate a clean Markdown diagnostic bundle ready for Discord or GitHub. Shift-click exports schema-versioned JSON for a triage pipeline.")
        exportCard:SetPoint("LEFT", copyCard, "RIGHT", 6, 0)

        local refreshCard = createFlatActionCard(diag, 64, 26, "Refresh", "plain", function()
            frame:RefreshDiagnostics()
            diagActionStatus:SetText("|cff9ba3aeDiagnostics refreshed|r")
        end, "Refresh", "Re-run system diagnostics collection.")
        refreshCard:SetPoint("LEFT", exportCard, "RIGHT", 6, 0)

        traceToggleCard = createFlatActionCard(diag, 140, 26, "Error & Warning Traces", "gold", function()
            if (diagView == "traces") then
                diagView = "summary"
            else
                diagView = "traces"
            end
            diagActionStatus:SetText("")
            frame:RefreshDiagnostics()
        end, "Toggle Traces", "Switch between the full diagnostic summary and detailed error/warning stack traces.")
        traceToggleCard:SetPoint("LEFT", refreshCard, "RIGHT", 6, 0)

        extrasDiagCard = createFlatActionCard(diag, 128, 26, "Extras Diagnostics", "discord", function()
                if (not isExtrasDiagnosticsAvailable()) then
                    return
                end
                if (diagView == "extras") then
                    diagView = "summary"
                else
                    diagView = "extras"
                end
                diagActionStatus:SetText("")
                frame:RefreshDiagnostics()
            end, "TacoTip Extras Diagnostics",
            "Inspect TacoTip Extras compatibility, surfaces, sync telemetry, and counters.")
        extrasDiagCard:SetPoint("LEFT", traceToggleCard, "RIGHT", 6, 0)
        extrasDiagCard:SetScript("OnEnter", function(self)
            if (not isExtrasDiagnosticsAvailable()) then
                showHoverTooltip(self, "TacoTip Extras Diagnostics (Disabled)",
                    "Enable the TacoTip Extras companion addon to view Extras diagnostics here.")
                return
            end
            if (self.SetFlatColors) then
                self:SetFlatColors({ 0.20, 0.23, 0.28, 1.00 }, { 0.60, 0.68, 0.78, 1.00 })
            end
            showHoverTooltip(self, "TacoTip Extras Diagnostics",
                "View TacoTip Extras compatibility, equipment surfaces, P2P sync telemetry, and live diagnostic counters.")
        end)
        extrasDiagCard:SetScript("OnLeave", function()
            updateDiagButtonVisuals()
            GameTooltip:Hide()
        end)

        local clearCard = createFlatActionCard(diag, 74, 26, "Clear Logs", "danger", function()
            if (TT.ClearDiagnosticLogs) then
                TT:ClearDiagnosticLogs()
            end
            frame:RefreshDiagnostics()
            diagActionStatus:SetText("|cffffd100Trace logs cleared|r")
        end, "Clear Logs", "Clear the in-memory error and warning trace logs.")
        clearCard:SetPoint("LEFT", extrasDiagCard, "RIGHT", 6, 0)

        updateDiagButtonVisuals()
    end

    -- ========================================================================
    -- Tab 10: Community Hub
    -- ========================================================================
    do
        local community = addTab("community", "Community", 2, true)
        local ch = community:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        ch:SetPoint("TOPLEFT", community, "TOPLEFT", 0, 0)
        ch:SetText("|cffffd100Community Hub & Credits|r")

        local cd = createWrappedText(community, "GameFontHighlightSmall", DASH_CARD_W,
            "|cffffd1001,000,000+ downloads|r - thank you for helping TacoTip grow! Click |cffffd100Select|r beside any link and press |cffffd100Ctrl+C|r to copy.")
        cd:SetPoint("TOPLEFT", ch, "BOTTOMLEFT", 0, -6)

        ---@param anchor Region
        ---@param offsetY number
        ---@param badgeText string
        ---@param titleText string
        ---@param url string
        ---@return Frame
        local function createCommunityLinkCard(anchor, offsetY, badgeText, titleText, url)
            local card = CreateFrame("Frame", nil, community)
            card:SetSize(DASH_CARD_W, 54)
            card:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, offsetY)
            paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

            local lbl = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            lbl:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -8)
            lbl:SetText(badgeText .. " " .. titleText)

            local edit = CreateFrame("EditBox", nil, card, "InputBoxTemplate")
            edit:SetAutoFocus(false)
            edit:SetSize(DASH_CARD_W - 142, 22)
            edit:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 4, -4)
            edit:SetText(url)
            edit:SetFontObject("GameFontHighlightSmall")
            ---@param self EditBox
            local function onCommFocusGained(self) self:HighlightText() end
            edit:SetScript("OnEditFocusGained", onCommFocusGained)
            ---@param self EditBox
            local function onCommTextChanged(self) if (self:GetText() ~= url) then self:SetText(url) end end
            edit:SetScript("OnTextChanged", onCommTextChanged)
            ---@param self EditBox
            local function onCommEscape(self) self:ClearFocus() end
            edit:SetScript("OnEscapePressed", onCommEscape)

            local selBtn = createFlatActionCard(card, 90, 22, "Select (Ctrl+C)", "gold", function()
                edit:SetFocus()
                edit:HighlightText()
            end)
            selBtn:SetPoint("RIGHT", card, "RIGHT", -12, -7)
            return card
        end

        local c1 = createCommunityLinkCard(cd, -12, "|cffffd100[DISCORD]|r", "Discord Community & Support",
            DISCORD_INVITE_URL)
        local c2 = createCommunityLinkCard(c1, -8, "|cffb4e634[CURSE]|r", "TacoTip on CurseForge", CURSEFORGE_URL)
        local c3 = createCommunityLinkCard(c2, -8, "|cff59f0dc[EXTRAS]|r", "TacoTip Extras Companion Addon", EXTRAS_URL)

        local cmdCard = CreateFrame("Frame", nil, community)
        cmdCard:SetSize(DASH_CARD_W, 74)
        cmdCard:SetPoint("TOPLEFT", c3, "BOTTOMLEFT", 0, -10)
        paintFlatBox(cmdCard, DASH_THEME.headerBg, DASH_THEME.borderSubtle)

        local cmdHead = cmdCard:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        cmdHead:SetPoint("TOPLEFT", cmdCard, "TOPLEFT", 12, -8)
        cmdHead:SetText("|cffffd100Slash Commands & Attribution|r")

        local cmdBody = createWrappedText(cmdCard, "GameFontHighlightSmall", DASH_CARD_W - 24,
            "|cffffd100/tt|r Dashboard  ·  |cffffd100/tt move|r Mover  ·  |cffffd100/tt diag|r Diagnostics  ·  |cffffd100/tacotip|r Options" ..
            (hasExtras and "  ·  |cffffd100/ex|r Extras" or "") ..
            "\n|cff9ba3aeTacoTip v" ..
            tostring(addOnVersion) .. " by AcidBomb — Original TacoTip lineage by kebabstorm (MIT License).|r")
        cmdBody:SetPoint("TOPLEFT", cmdHead, "BOTTOMLEFT", 0, -5)
    end

    -- ========================================================================
    -- Tab 11: Reset Defaults
    -- ========================================================================
    do
        local resetPage = addTab("reset", "Reset Defaults", 3, true)
        local rh = resetPage:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        rh:SetPoint("TOPLEFT", resetPage, "TOPLEFT", 0, 0)
        rh:SetText("|cffffd100Reset Configuration|r")

        local rd = createWrappedText(resetPage, "GameFontHighlightSmall", DASH_CARD_W,
            "Restore all TacoTip settings back to their default recommended values.")
        rd:SetPoint("TOPLEFT", rh, "BOTTOMLEFT", 0, -6)

        local rNotice = createNoticeBox(resetPage, "|cffff4d4d[RESET]|r",
            "Warning: This will restore all tooltip styles, colors, positioning offsets, and toggles back to defaults.")
        rNotice:SetPoint("TOPLEFT", rd, "BOTTOMLEFT", 0, -14)

        local rConfirm = resetPage:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        rConfirm:SetPoint("TOPLEFT", rNotice, "BOTTOMLEFT", 0, -16)
        rConfirm:SetText("Are you sure you want to reset all settings to defaults?")

        local rStatus = resetPage:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        rStatus:SetPoint("TOPLEFT", rConfirm, "BOTTOMLEFT", 0, -12)
        rStatus:SetText("")

        local rDoBtn = createFlatActionCard(resetPage, 220, 28, "Restore Defaults Now", "danger", function()
            resetCfg()
            if (TT.RefreshOptionsUI) then TT:RefreshOptionsUI() end
            if (frame.RefreshAll) then frame:RefreshAll() end
            rStatus:SetText("|cffb4e634✓ Configuration restored to defaults.|r")
        end, "Reset", "Restore all settings to default.")
        rDoBtn:SetPoint("TOPLEFT", rStatus, "BOTTOMLEFT", 0, -8)
    end

    -- ========================================================================
    -- Tab 12: Changelog (bottom sidebar utility tab)
    -- ========================================================================
    do
        local changelogPage = addTab("changelog", "Changelog", 4, true) --[[@as TacoTipFlatFrame]]
        local chTitle = changelogPage:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        chTitle:SetPoint("TOPLEFT", changelogPage, "TOPLEFT", 4, 0)
        chTitle:SetText("|cffa8ff28TacoTip Changelog|r")

        local chSub = createWrappedText(changelogPage, "GameFontHighlightSmall", DASH_CARD_W,
            "Release notes and version history for TacoTip v" .. tostring(addOnVersion) .. " (/tt changelog).")
        chSub:SetPoint("TOPLEFT", chTitle, "BOTTOMLEFT", 0, -4)

        local verBar = CreateFrame("Frame", nil, changelogPage)
        verBar:SetPoint("TOPLEFT", chSub, "BOTTOMLEFT", 0, -10)
        verBar:SetSize(DASH_CARD_W, 28)

        local verBtns = {}
        local selectedVerIdx = 1
        local releases = WHATS_NEW_RELEASES or {}
        local VER_VISIBLE_COUNT = math.min(5, #releases)

        local hero = CreateFrame("Frame", nil, changelogPage) --[[@as TacoTipFlatFrame]]
        hero:SetPoint("TOPLEFT", verBar, "BOTTOMLEFT", 0, -8)
        hero:SetSize(DASH_CARD_W, 76)
        paintFlatBox(hero, DASH_THEME.cardActiveBg, DASH_THEME.borderAccentDim)

        local heroVer = hero:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        heroVer:SetPoint("TOPLEFT", hero, "TOPLEFT", 12, -10)

        local heroDate = hero:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        heroDate:SetPoint("TOPRIGHT", hero, "TOPRIGHT", -12, -11)

        local heroSummary = createWrappedText(hero, "GameFontHighlightSmall", DASH_CARD_W - 24, "")
        heroSummary:SetPoint("TOPLEFT", heroVer, "BOTTOMLEFT", 0, -5)

        local scrollHolder = CreateFrame("Frame", nil, changelogPage)
        scrollHolder:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -10)
        scrollHolder:SetPoint("BOTTOMRIGHT", changelogPage, "BOTTOMRIGHT", -4, 4)

        local scrollFrame, scrollChild = createDashboardScrollPage(scrollHolder, "TacoTipDashboardChangelogScroll")

        local itemCards = {}
        local tagColors = {
            ["NEW"] = "|cffa8ff28[NEW]|r",
            ["FEAT"] = "|cffa8ff28[FEAT]|r",
            ["UI/UX"] = "|cff59f0dc[UI/UX]|r",
            ["UI"] = "|cff59f0dc[UI]|r",
            ["FIX"] = "|cffffd100[FIX]|r",
            ["PERF"] = "|cff7be046[PERF]|r",
            ["OPT"] = "|cff7be046[OPT]|r",
            ["MILESTONE"] = "|cffffb81c[MILESTONE]|r",
        }

        local function updateVerButtons()
            if (selectedVerIdx < 1 or selectedVerIdx > VER_VISIBLE_COUNT) then
                selectedVerIdx = 1
            end
            for slot = 1, VER_VISIBLE_COUNT do
                local btn = verBtns[slot]
                if (btn) then
                    local rel = releases[slot]
                    if (rel) then
                        local active = (slot == selectedVerIdx)
                        btn._relIdx = slot
                        btn:SetFlatColors(active and DASH_THEME.cardActiveBg or DASH_THEME.cardBg,
                            active and DASH_THEME.borderAccent or DASH_THEME.borderSubtle)
                        if (btn.text) then
                            btn.text:SetText((active and "|cffa8ff28" or "|cffb0b8c4") .. "v" .. rel.version .. "|r")
                        end
                        btn:Show()
                    else
                        btn._relIdx = nil
                        btn:Hide()
                    end
                end
            end
        end

        ---@param idx integer?
        local function renderRelease(idx)
            ---@type integer
            local rIdx = 1
            if (type(idx) == "number" and idx == idx and idx >= 1 and idx <= VER_VISIBLE_COUNT) then
                rIdx = idx
            end
            selectedVerIdx = rIdx
            local rel = releases[rIdx] or releases[1]
            updateVerButtons()
            if (not rel) then return end

            heroVer:SetText("|cffa8ff28v" .. rel.version .. "|r · |cffffffff" .. rel.headline .. "|r")
            heroDate:SetText("Released " .. tostring(rel.date))
            heroSummary:SetText(rel.summary)
            local sumH = (heroSummary.GetStringHeight and heroSummary:GetStringHeight()) or 32
            hero:SetHeight(math.max(76, math.ceil(sumH) + 38))

            for _, c in ipairs(itemCards) do
                c:Hide()
            end

            local curY = 0
            for i, item in ipairs(rel.items or {}) do
                local card = itemCards[i]
                if (not card) then
                    card = CreateFrame("Frame", nil, scrollChild) --[[@as TacoTipFlatFrame]]
                    card:SetWidth(DASH_CARD_W - 22)
                    paintFlatBox(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                    local tagFs = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                    tagFs:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -9)
                    card._tag = tagFs
                    local titleFs = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
                    titleFs:SetPoint("LEFT", tagFs, "RIGHT", 6, 0)
                    titleFs:SetPoint("RIGHT", card, "RIGHT", -12, 0)
                    titleFs:SetJustifyH("LEFT")
                    card._title = titleFs
                    local descFs = createWrappedText(card, "GameFontDisableSmall", DASH_CARD_W - 46, "")
                    descFs:SetPoint("TOPLEFT", tagFs, "BOTTOMLEFT", 0, -5)
                    card._desc = descFs
                    itemCards[i] = card
                end
                if (card._tag) then card._tag:SetText(tagColors[item.tag] or "|cffa8ff28[INFO]|r") end
                if (card._title) then card._title:SetText(item.title or "") end
                if (card._desc) then card._desc:SetText(item.desc or "") end
                local descH = (card._desc and card._desc.GetStringHeight and card._desc:GetStringHeight()) or 28
                local cardH = math.max(58, math.ceil(descH) + 34)
                card:SetSize(DASH_CARD_W - 22, cardH)
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, curY)
                card:Show()
                curY = curY - cardH - 8
            end
            scrollChild:SetHeight(math.max(120, math.abs(curY) + 8))
            if (scrollFrame.SetVerticalScroll) then
                scrollFrame:SetVerticalScroll(0)
            end
        end

        for slot = 1, VER_VISIBLE_COUNT do
            local vBtn = createFlatActionCard(verBar, 96, 24, "", "plain", function(self)
                if (self._relIdx) then
                    renderRelease(self._relIdx)
                end
            end)
            if (slot == 1) then
                vBtn:SetPoint("LEFT", verBar, "LEFT", 0, 0)
            else
                vBtn:SetPoint("LEFT", verBtns[slot - 1], "RIGHT", 6, 0)
            end
            verBtns[slot] = vBtn
        end

        changelogPage._renderRelease = renderRelease
        frame._changelogPage = changelogPage
        frame.RefreshChangelog = function()
            renderRelease(selectedVerIdx)
        end
        renderRelease(1)
    end

    -- Update dependency gating across toggles, sliders, pickers, and offset nudgers
    frame.RefreshDependencyStates = function()
        local hasGuild = TacoTipConfig.show_guild_name and true or false
        if (syncControls.show_guild_rank) then
            syncControls.show_guild_rank:SetDisabled(not hasGuild, "Enable 'Show Guild Name' above first.")
        end
        if (syncControls.guild_rank_alt_style) then
            syncControls.guild_rank_alt_style:SetDisabled(not (hasGuild and TacoTipConfig.show_guild_rank),
                "Requires both 'Show Guild Name' and 'Show Guild Rank'.")
        end

        local hasPortrait = TacoTipConfig.tooltip_portrait and true or false
        if (syncControls.tooltip_portrait_3d) then
            syncControls.tooltip_portrait_3d:SetDisabled(not hasPortrait, "Enable 'Show Unit Portrait' above first.")
        end
        if (syncControls.tooltip_portrait_invert_side) then
            syncControls.tooltip_portrait_invert_side:SetDisabled(not hasPortrait,
                "Enable 'Show Unit Portrait' above first.")
        end
        if (syncControls.tooltip_portrait_scale) then
            syncControls.tooltip_portrait_scale:SetDisabled(not hasPortrait, "Enable 'Show Unit Portrait' above first.")
        end
        if (syncControls.tooltip_portrait_zoom) then
            syncControls.tooltip_portrait_zoom:SetDisabled(not (hasPortrait and TacoTipConfig.tooltip_portrait_3d),
                "Requires both 'Show Unit Portrait' and '3D Animated Model'.")
        end

        if (syncControls.class_icon_size) then
            syncControls.class_icon_size:SetDisabled(not TacoTipConfig.show_class_icon,
                "Enable 'Show Class Icon' above first.")
        end

        if (syncControls.show_gs_items_hs) then
            syncControls.show_gs_items_hs:SetDisabled(not TacoTipConfig.show_gs_items,
                "Enable 'Show Item GearScore' above first.")
        end

        local hasCustomPos = TacoTipConfig.custom_pos ~= nil
        local anchorMouse = TacoTipConfig.anchor_mouse and true or false
        if (syncControls.custom_position) then
            syncControls.custom_position:SetDisabled(anchorMouse,
                "Disable 'Anchor to Mouse Cursor' first to use Custom Position.")
        end
        if (syncControls.custom_anchor) then
            syncControls.custom_anchor:SetDisabled(not hasCustomPos, "Enable 'Custom Tooltip Position' above first.")
        end
        if (syncControls.anchor_mouse) then
            syncControls.anchor_mouse:SetDisabled(hasCustomPos,
                "Disable 'Custom Tooltip Position' first to anchor to cursor.")
        end
        if (syncControls.anchor_mouse_world) then
            syncControls.anchor_mouse_world:SetDisabled(not anchorMouse, "Enable 'Anchor to Mouse Cursor' above first.")
        end

        local resolvedBorder = (TT and TT.GetResolvedTooltipBorder and TT:GetResolvedTooltipBorder()) --[[@as string?]]
        local isBorderless = (resolvedBorder == "")
        local declaredEdge = (TT and TT.GetDeclaredTooltipBorderEdgeSize and TT:GetDeclaredTooltipBorderEdgeSize()) --[[@as number?]]
        if (syncControls.tooltip_border_edge_size) then
            syncControls.tooltip_border_edge_size:SetDisabled(isBorderless or declaredEdge ~= nil,
                isBorderless and "Select a border texture to adjust border thickness."
                or "Selected border texture specifies its own fixed edge size.")
        end
        if (syncControls.tooltip_border_alpha) then
            syncControls.tooltip_border_alpha:SetDisabled(isBorderless,
                "Select a border texture to adjust border opacity.")
        end

        local hasCharGS = TacoTipConfig.show_gs_character and true or false
        local hasCharIlvl = TacoTipConfig.show_avg_ilvl and true or false
        if (syncControls.unlock_info_position) then
            syncControls.unlock_info_position:SetDisabled(not (hasCharGS or hasCharIlvl),
                "Enable Character GearScore or Average iLvl overlays above first.")
        end
        if (syncControls.char_gs_offsets) then syncControls.char_gs_offsets:SetDisabled(not hasCharGS) end
        if (syncControls.inspect_gs_offsets) then syncControls.inspect_gs_offsets:SetDisabled(not hasCharGS) end
        if (syncControls.char_ilvl_offsets) then syncControls.char_ilvl_offsets:SetDisabled(not hasCharIlvl) end
        if (syncControls.inspect_ilvl_offsets) then syncControls.inspect_ilvl_offsets:SetDisabled(not hasCharIlvl) end
    end

    -- Refresh all dashboard controls from TacoTipConfig
    frame.RefreshAll = function()
        if (frame._refreshStyleCards) then frame._refreshStyleCards() end
        for k, ctl in pairs(syncControls) do
            if (ctl.SetChecked and TacoTipConfig[k] ~= nil) then
                ctl:SetChecked(TacoTipConfig[k])
            end
        end
        if (syncControls.general_sound and syncControls.general_sound.SetChecked) then
            syncControls.general_sound:SetChecked(TacoTipConfig.progression_sound == true)
        end
        if (syncControls.show_gs_player and syncControls.show_gs_player.SetStatusBadge) then
            if (isExtrasManagingPlayerGS()) then
                syncControls.show_gs_player:SetStatusBadge("MANAGED BY EXTRAS",
                    "TacoTip Extras is rendering the enhanced player GearScore line (this toggle is set OFF automatically to prevent duplicate lines).",
                    "TacoTip Extras currently holds the player tooltip lease. Leave this OFF while using Extras tooltips, or toggle ON to switch back to TacoTip's native line.")
            else
                syncControls.show_gs_player:SetStatusBadge(nil)
            end
        end
        if (syncControls.uber_tooltips and GetCVar) then
            syncControls.uber_tooltips:SetChecked(GetCVar("UberTooltips") == "1")
        end
        if (syncControls.chat_class_colors and GetCVar) then
            syncControls.chat_class_colors:SetChecked(GetCVar("chatClassColorOverride") == "0")
        end
        local hasAchievements = CI and CI.IsRetail and CI:IsRetail() and true or false
        if (syncControls.show_achievement_points) then
            if (hasAchievements) then
                syncControls.show_achievement_points:SetDisabled(false)
                syncControls.show_achievement_points:SetChecked(TacoTipConfig.show_achievement_points)
            else
                syncControls.show_achievement_points:SetDisabled(true,
                    "Achievement point comparison is restricted to Retail clients.")
                syncControls.show_achievement_points:SetChecked(false)
            end
        end
        if (syncControls.show_pawn_player) then
            if (isPawnLoaded) then
                syncControls.show_pawn_player:SetDisabled(false)
                syncControls.show_pawn_player:SetChecked(TacoTipConfig.show_pawn_player)
            else
                syncControls.show_pawn_player:SetDisabled(true, "Pawn addon is not loaded or missing.")
                syncControls.show_pawn_player:SetChecked(false)
            end
        end
        if (syncControls.custom_position) then
            syncControls.custom_position:SetChecked(TacoTipConfig.custom_pos ~= nil)
        end
        if (syncControls.custom_anchor) then
            syncControls.custom_anchor:SetValue(TacoTipConfig.custom_anchor or "TOPLEFT")
        end
        if (syncControls.tooltip_strata) then
            syncControls.tooltip_strata:RefreshValue()
        end
        if (syncControls.combat_modifier) then
            syncControls.combat_modifier:SetValue(TacoTipConfig.combat_modifier or "NONE")
            syncControls.combat_modifier:SetDisabled(not TacoTipConfig.hide_in_combat,
                "Enable 'Hide Tooltips in Combat' above to use a modifier reveal key.")
        end
        if (syncControls.tooltip_scale) then
            syncControls.tooltip_scale:SetValueSilently(TacoTipConfig.tooltip_scale or 1.0)
        end
        if (syncControls.tooltip_delay) then
            syncControls.tooltip_delay:SetValueSilently(math.floor((TacoTipConfig.tooltip_delay or 0) * 1000 + 0.5))
        end
        if (syncControls.tooltip_background_tile_size) then
            syncControls.tooltip_background_tile_size:SetValue(
                TacoTipConfig.tooltip_background_tile_size ~= nil and TacoTipConfig.tooltip_background_tile_size or 16)
        end
        if (syncControls.tooltip_border_edge_size) then
            local declaredEdge = (TT and TT.GetDeclaredTooltipBorderEdgeSize and TT:GetDeclaredTooltipBorderEdgeSize()) --[[@as number?]]
            syncControls.tooltip_border_edge_size:SetValueSilently(
                declaredEdge or TacoTipConfig.tooltip_border_edge_size or DEFAULTS.tooltip_border_edge_size or 12)
        end
        if (syncControls.tooltip_border_inset) then
            syncControls.tooltip_border_inset:SetValueSilently(
                TacoTipConfig.tooltip_border_inset or DEFAULTS.tooltip_border_inset or 0)
        end
        if (syncControls.tooltip_border_alpha) then
            syncControls.tooltip_border_alpha:SetValueSilently(math.floor((TacoTipConfig.tooltip_border_alpha or 0.9) *
                100 + 0.5))
        end
        if (syncControls.tooltip_background_alpha) then
            syncControls.tooltip_background_alpha:SetValueSilently(math.floor((TacoTipConfig.tooltip_background_alpha or 0.85) *
                100 + 0.5))
        end
        if (syncControls.tooltip_font_size) then
            syncControls.tooltip_font_size:SetValueSilently(TacoTipConfig.tooltip_font_size or 12)
        end
        if (syncControls.tooltip_max_width) then
            syncControls.tooltip_max_width:SetValueSilently(TacoTipConfig.tooltip_max_width or 0)
        end
        if (syncControls.tooltip_portrait_scale) then
            syncControls.tooltip_portrait_scale:SetValueSilently(TacoTipConfig.tooltip_portrait_scale or 1.0)
        end
        if (syncControls.tooltip_portrait_zoom) then
            syncControls.tooltip_portrait_zoom:SetValueSilently(TacoTipConfig.tooltip_portrait_zoom or 0.75)
        end
        if (syncControls.class_icon_size) then
            syncControls.class_icon_size:SetValueSilently(TacoTipConfig.class_icon_size or 20)
        end
        if (syncControls.locale_override) then syncControls.locale_override:RefreshValue() end
        if (syncControls.tooltip_bar_texture) then syncControls.tooltip_bar_texture:RefreshValue() end
        if (syncControls.tooltip_border_texture) then syncControls.tooltip_border_texture:RefreshValue() end
        if (syncControls.tooltip_background_texture) then syncControls.tooltip_background_texture:RefreshValue() end
        if (syncControls.tooltip_font) then syncControls.tooltip_font:RefreshValue() end
        if (syncControls.tooltip_border_color) then syncControls.tooltip_border_color:RefreshColor() end
        if (syncControls.tooltip_background_color) then syncControls.tooltip_background_color:RefreshColor() end
        if (syncControls.char_gs_offsets) then syncControls.char_gs_offsets:RefreshOffsets() end
        if (syncControls.char_ilvl_offsets) then syncControls.char_ilvl_offsets:RefreshOffsets() end
        if (syncControls.inspect_gs_offsets) then syncControls.inspect_gs_offsets:RefreshOffsets() end
        if (syncControls.inspect_ilvl_offsets) then syncControls.inspect_ilvl_offsets:RefreshOffsets() end
        if (frame._refreshPositionSummary) then frame._refreshPositionSummary() end
        if (frame.RefreshDependencyStates) then frame:RefreshDependencyStates() end
        if (refreshAppearancePreview) then refreshAppearancePreview() end
        if (frame.RefreshDiagnostics and frame.activeTab == "diagnostics") then frame:RefreshDiagnostics() end
        if (frame.RefreshHeaderProgress) then frame:RefreshHeaderProgress() end
        if (frame.RefreshProgression and frame.activeTab == "progression") then frame:RefreshProgression() end
        if (frame._footerStatusText) then
            local cacheCount = 0
            if (CI and type(CI.cache) == "table") then
                for _ in pairs(CI.cache) do
                    cacheCount = cacheCount + 1
                end
            end
            local rankDB = rawget(_G, "TacoTipExtrasRankDB") --[[@as table?]]
            if (type(rankDB) == "table" and type(rankDB.GetLeaderboard) == "function") then
                frame._footerStatusText:SetText(string.format(
                    "|cff7be046●|r Cache: %d players · Leaderboard Active", cacheCount))
            else
                frame._footerStatusText:SetText(string.format("|cff7be046●|r Cache: %d players", cacheCount))
            end
        end
    end

    -- Real-time Search Filter Engine (with clean Y-reflow, query dedup & section header folding)
    local lastSearchQuery = nil
    local searchSeq = 0
    ---@param force boolean?
    applySearch = function(force)
        inSearchUpdate = true
        if (pickerPopup and pickerPopup:IsShown()) then pickerPopup:Hide() end
        local query = strlower(searchBox:GetText() or "")
        query = query:match("^%s*(.-)%s*$") or ""
        if (not force and query == lastSearchQuery and query ~= "") then
            inSearchUpdate = false
            return
        end
        lastSearchQuery = query
        if (query == "") then
            searchPlaceholder:Show()
            searchClearBtn:Hide()
            for tabId, entries in pairs(tabLayoutEntries) do
                local child = tabScrollChildren[tabId]
                for _, entry in ipairs(entries) do
                    if (entry.frame) then
                        entry.frame:Show()
                        if (child and entry.defaultY) then
                            entry.frame:ClearAllPoints()
                            entry.frame:SetPoint("TOPLEFT", child, "TOPLEFT",
                                entry.defaultX ~= nil and entry.defaultX or 0,
                                entry.defaultY)
                        end
                    end
                end
                if (child and tabDefaultHeights[tabId]) then
                    child:SetHeight(tabDefaultHeights[tabId])
                end
            end
            for tabId, btn in pairs(tabButtons) do
                btn.text:SetText(tabLabels[tabId] or tabId)
            end
        else
            searchPlaceholder:Hide()
            searchClearBtn:Show()
            local tabCounts = {}
            local matchSet = {}
            for _, item in ipairs(allSearchItems) do
                local matches = strfind(item.searchText or "", query, 1, true) ~= nil
                if (matches and item.tabId) then
                    matchSet[item] = true
                    tabCounts[item.tabId] = (tabCounts[item.tabId] or 0) + 1
                end
            end
            if (frame.activeTab ~= "changelog" and (tabCounts[frame.activeTab] or 0) == 0) then
                for _, tabId in ipairs(orderedCategoryIds) do
                    if ((tabCounts[tabId] or 0) > 0) then
                        selectTab(tabId)
                        break
                    end
                end
            end
            for tabId, entries in pairs(tabLayoutEntries) do
                local child = tabScrollChildren[tabId]
                local activeTab = (tabId == frame.activeTab)
                if (activeTab) then
                    local visibleHeaders = {}
                    for _, entry in ipairs(entries) do
                        if (entry.kind == "card" and entry.frame and matchSet[entry.frame] and entry.section) then
                            visibleHeaders[entry.section] = true
                        end
                    end
                    local curY = 0
                    local gridCol = 0
                    for _, entry in ipairs(entries) do
                        local f = entry.frame
                        if (f) then
                            if (entry.kind == "header") then
                                if (gridCol == 1) then
                                    curY = curY - GRID_H - GRID_GAP
                                    gridCol = 0
                                end
                                if (visibleHeaders[f]) then
                                    f:ClearAllPoints()
                                    f:SetPoint("TOPLEFT", child, "TOPLEFT", 6, curY - 4)
                                    f:Show()
                                    curY = curY - 26
                                else
                                    f:Hide()
                                end
                            elseif (entry.kind == "card" and entry.grid) then
                                -- v1.1.9: visible grid cards pack two per row
                                -- in match order; hidden matches take no cell.
                                if (matchSet[f]) then
                                    f:ClearAllPoints()
                                    f:SetPoint("TOPLEFT", child, "TOPLEFT",
                                        gridCol == 1 and GRID_X2 or 0, curY)
                                    f:Show()
                                    gridCol = gridCol + 1
                                    if (gridCol == 2) then
                                        gridCol = 0
                                        curY = curY - (entry.height or GRID_H) - (entry.gap or GRID_GAP)
                                    end
                                else
                                    f:Hide()
                                end
                            elseif (entry.kind == "card") then
                                if (gridCol == 1) then
                                    curY = curY - GRID_H - GRID_GAP
                                    gridCol = 0
                                end
                                if (matchSet[f]) then
                                    f:ClearAllPoints()
                                    f:SetPoint("TOPLEFT", child, "TOPLEFT", 0, curY)
                                    f:Show()
                                    curY = curY - (entry.height or 42) - (entry.gap or 8)
                                else
                                    f:Hide()
                                end
                            else
                                if (gridCol == 1) then
                                    curY = curY - GRID_H - GRID_GAP
                                    gridCol = 0
                                end
                                f:Hide()
                            end
                        end
                    end
                    if (gridCol == 1) then
                        curY = curY - GRID_H - GRID_GAP
                    end
                    if (child) then
                        child:SetHeight(math.max(120, math.abs(curY) + 20))
                    end
                else
                    for _, entry in ipairs(entries) do
                        if (entry.frame) then entry.frame:Hide() end
                    end
                end
            end
            for tabId, btn in pairs(tabButtons) do
                local count = tabCounts[tabId] or 0
                local base = tabLabels[tabId] or tabId
                if (count > 0) then
                    btn.text:SetText(base .. " |cffa8ff28(" .. count .. ")|r")
                else
                    btn.text:SetText(base)
                end
            end
        end
        inSearchUpdate = false
    end

    searchBox:SetScript("OnTextChanged", function()
        searchSeq = searchSeq + 1
        local seq = searchSeq
        local q = (searchBox:GetText() or ""):match("^%s*(.-)%s*$") or ""
        if (q == "" or type(_G.C_Timer) ~= "table" or type(_G.C_Timer.After) ~= "function") then
            applySearch(true)
            return
        end
        pcall(_G.C_Timer.After, 0.06, function()
            if (seq == searchSeq) then
                applySearch(true)
            end
        end)
    end)
    searchBox:SetScript("OnEditFocusGained", function()
        searchPlaceholder:Hide()
        searchWrap:SetFlatColors(DASH_THEME.inputBg, DASH_THEME.borderAccent)
    end)
    ---@param self EditBox
    searchBox:SetScript("OnEditFocusLost", function(self)
        searchWrap:SetFlatColors(DASH_THEME.inputBg, DASH_THEME.borderSubtle)
        if ((self:GetText() or "") == "") then searchPlaceholder:Show() end
    end)
    ---@param self EditBox
    searchBox:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        applySearch(true)
    end)

    ---@param self Frame
    frame:SetScript("OnShow", function(self)
        if (TT.EvaluatePlayerEquipment) then
            local rec = (TT.GetPlayerProgression and TT:GetPlayerProgression()) --[[@as TacoTipProgressionRecord?]]
            local hasBaseline = (type(rec) == "table" and type(rec.snapshots) == "table" and next(rec.snapshots) ~= nil)
            pcall(TT.EvaluatePlayerEquipment, TT, not hasBaseline)
        end
        if (self.RefreshAll) then self:RefreshAll() end
        if (type(_G.C_Timer) == "table" and type(_G.C_Timer.After) == "function") then
            pcall(_G.C_Timer.After, 0, function()
                if (self.IsShown and self:IsShown() and self.RefreshHeaderProgress) then
                    self:RefreshHeaderProgress()
                end
            end)
        end
    end)
    frame:SetScript("OnHide", function()
        if (pickerPopup and pickerPopup:IsShown()) then pickerPopup:Hide() end
        animateFrameStop(frame)
    end)

    frame._syncControls = syncControls
    selectTab("general")
    return frame
end

WHATS_NEW_RELEASES = {
    {
        version = "1.4.3",
        date = "2026-12-31",
        headline = "Inspect Pipeline Hardening, SyncDB Optimization & Forever Reliability",
        summary =
        "Eliminated cross-unit inspect buffer contamination, fixed Retail specialization detection, and added comprehensive secret-value/restriction guards in LibForeverInspector and main.lua; optimized syncdb.lua (167/200 Lua 5.1 local slots), fixed LE_PARTY_CATEGORY_INSTANCE chat routing, added taint-safe ChannelFrame.ChannelList hiding, and hardened RankDB/RankSync/Scanner/Tooltips/RankBrowser alongside TacoTip Extras v1.6.1.",
        items = {
            {
                tag = "INSPECT",
                title = "Inspect Pipeline Isolation & Retail Specialization Fix",
                desc =
                "Clears stale inspect GUIDs on ClearInspectPlayer, isolates manual InspectFrame_Show and PlayerSpellsFrame:IsInspecting() sessions from hover probes, fixes Retail GetSpecialization() index handling, and guards modern inspect/item APIs.",
            },
            {
                tag = "HARDENING",
                title = "Safe Tooltip Refresh, Secret Guards & Extras Consumer Hardening",
                desc =
                "Adds TT.safeIsUnitTooltip and TT.canSafelyRefreshTooltip guards across main.lua and Tooltips.lua, wraps TooltipDataProcessor callbacks in safeCall, and hardens Scanner/Cache/Frames/RankBrowser.",
            },
            {
                tag = "SYNC",
                title = "SyncDB Optimization (167/200 Slots), INSTANCE_CHAT & Extras v1.6.1",
                desc =
                "Fixes LE_PARTY_CATEGORY_INSTANCE chat routing, replaces ChannelListMixin mutation with a taint-safe ChannelFrame.ChannelList:Update post-hook, adds StoreGear partial slot merging and future-schema yield guards, and pairs with TacoTip Extras v1.6.1.",
            },
        },
    },
    {
        version = "1.4.2",
        date = "2026-12-30",
        headline = "SyncDB Gear Persistence & G;/D; Sync, Static-Analysis Zero & Cross-Client Hardening",
        summary =
        "Extended core syncdb.lua with bounded 2,500-player chunk-packed gear storage, G;/D; peer gear sync, Forever/Classic Era arena gating, zero-sink /tt diag telemetry, Extras gear drain, and Guild Roster Extras-leaderboard name fallback; resolved all 79 updated wowlua_ls errors and 5 warnings across core and Extras; and hardened RefreshData/layout mutation guards for Forever, 1.60.2 PTR, and Retail 12.2.0 PTR alongside TacoTip Extras v1.6.0.",
        items = {
            {
                tag = "SYNC",
                title = "Core SyncDB Gear Storage, Arena Gating & /tt diag Telemetry (syncdb.lua)",
                desc =
                "SyncDB now captures, chunk-packs (gearPacked), prunes, and syncs (G;/D; wire) up to 2,500 player gear snapshots per realm, omits arena persistence on Forever/Classic Era, reports full transport/rank/gear/persistence/error telemetry in /tt diag, drains into Extras, and feeds /tt guild via FindRecordByName.",
            },
            {
                tag = "QUALITY",
                title = "Updated wowlua_ls Clean Sweep (0 Errors / 0 Non-Unused Warnings)",
                desc =
                "Tightened widget subclass contracts in options.lua and dashboard.lua plus Extras Core/Minimap/RankBrowser annotations to clear all 79 errors and 5 warnings with zero suppressions.",
            },
            {
                tag = "COMPANION",
                title = "TacoTip Extras v1.6.0: Secret-Safe RefreshData, UTF-8 & 1.60.2 PTR",
                desc =
                "Added C_Secrets/canaccesstable/getterName RefreshData() guards in Tooltips.lua, UTF-8 boundary truncation in RankDB.lua, and senderGUID threading for Q; queries in RankSync.lua.",
            },
        },
    },
    {
        version = "1.4.1",
        date = "2026-12-30",
        headline = "Core 10k SyncDB, Packed Diagnostics & Companion Extras v1.5.9",
        summary =
        "Added syncdb.lua (10,000-player chunk-packed DB + R;2 P2P sync that feeds TacoTip_Extras and hydrates tooltips/Guild roster, yielding automatically when Extras is installed), updated /tt diag for packed SavedVariables + syncDB status, and paired with TacoTip Extras v1.5.9 (chunk-packed SavedVariables eliminating Lua 5.1 constant table overflow + 30-day logout pruning + retired unused fields).",
        items = {
            {
                tag = "SYNC",
                title = "Core 10,000-Player SyncDB & R;2 Peer Sync (syncdb.lua)",
                desc =
                "Core TacoTip now stores up to 10,000 players per realm (7-day retention, chunk-packed on logout), shares R;2 scores over Guild/Group/ttgssync with hear-and-suppress anti-flooding, and automatically drains into and yields to TacoTip_Extras when loaded.",
            },
            {
                tag = "SYNC",
                title = "Packed TacoTipExtrasDB & SyncDB Diagnostics Support",
                desc =
                "diagnostics.lua now counts both plain (ranks/gear) and chunk-packed (ranksPacked/gearPacked) SavedVariables tables in /tt diag and reports SyncDB active/yielded status.",
            },
            {
                tag = "COMPANION",
                title = "TacoTip Extras v1.5.9: Chunk-Packed SavedVariables & Logout Prune",
                desc =
                "Serializes ranks and gear into 200-row string chunks on PLAYER_LOGOUT (after 30-day pruning) and unpacks on login, keeping 100,000-player capacity without hitting Lua 5.1's 262,143 constant table limit.",
            },
            {
                tag = "FIX",
                title = "PR Review Fixes: Live-First Dashboard Scores & SyncDB Hardening",
                desc =
                "The Dashboard now prefers a live GearScore over stored fallbacks when inspect data is available, SyncDB truncates at UTF-8 boundaries, delayed query replies recheck the response interval, and unrecognized packed payloads survive packing and the companion handoff.",
            },
        },
    },
    {
        version = "1.4.0",
        date = "2026-12-29",
        headline = "Dashboard Changelog Tab, Tooltip Strata & Forever Secret Guards",
        summary =
        "Moved What's New into an embedded Changelog tab at the bottom of the Dashboard sidebar (no more login popups), added a Tooltip Strata setting (default TOOLTIP at level 999) so tooltips stay above raised action bars, guarded Forever/Retail RefreshData() against restricted unit-identity tokens, hardened TT:SampleUnresolvedUnit owner:GetName(), and migrated pre-1.4.0 installs to quiet progression defaults.",
        items = {
            {
                tag = "UI/UX",
                title = "Embedded Dashboard Changelog Tab (No Login Popup)",
                desc =
                "Replaced the automatic What's New popup with a dedicated Changelog tab at the bottom of the Dashboard sidebar (/tt changelog).",
            },
            {
                tag = "NEW",
                title = "Tooltip Strata Setting & Topmost Action-Bar Fix",
                desc =
                "Added a Tooltip Strata selector in Positioning (default Tooltip, frame level 999) so tooltips stay in front of action bars raised to TOOLTIP strata when dragging spells.",
            },
            {
                tag = "FIX",
                title = "Forever/Retail RefreshData Unit-Identity & TooltipData Secret Guards",
                desc =
                "Added C_Secrets.ShouldUnitIdentityBeSecret, primaryInfo.tooltipData.guid, and lines[i].unitToken guards in refreshUnitTooltip so restricted units/maps never trigger UnitPlayerControlled secret-argument errors.",
            },
            {
                tag = "FIX",
                title = "Hardened Hover Sample Owner Name Lookup",
                desc =
                "Wrapped owner:GetName() in TT:SampleUnresolvedUnit with pcall and secret-value checks, preventing Blizzard_SpellBookItem:GetName() nil-index errors during tooltip diagnostics.",
            },
            {
                tag = "FIX",
                title = "One-Time Upgrade Migration for Quiet Progression Defaults",
                desc =
                "Existing installs upgrading from pre-1.4.0 SavedVariables now disable progression_chat and progression_sound once on upgrade while preserving any future opt-in from Dashboard or Options.",
            },
        },
    },
    {
        version = "1.3.9",
        date = "2026-12-28",
        headline = "Non-Latin Frame Fonts, Dashboard Sound Toggle & What's New Button",
        summary =
        "Pointed Character and Inspect frame GearScore/iLvl overlay fonts directly to TacoTip's bundled Media/Fonts/ (NanumGothic-Regular.ttf for koKR, NotoSans-Regular.ttf for ruRU, WenQuanYiMicroHei.ttf for zhCN/zhTW), added an Addon Sound Effects toggle to the Dashboard General page, replaced the What's New popup footer toggle with a Disable/Enable What's New button, tracked all-time peakLevel for quiet default progression alerts, and guarded Forever/Retail RefreshData() against aura tooltips and secret getterArgs.",
        items = {
            {
                tag = "FIX",
                title = "Bundled Media/Fonts for Non-Latin Character & Inspect Frames",
                desc =
                "Updated all eight CHARACTER_FRAME_*_FONT and INSPECT_FRAME_*_FONT keys across koKR, ruRU, zhCN, and zhTW to use TacoTip's bundled Media/Fonts/ faces directly so non-Latin labels never render as boxes.",
            },
            {
                tag = "NEW",
                title = "Dashboard Home Sound Toggle & What's New Disable Button",
                desc =
                "Added an Addon Sound Effects toggle to the General tab (synced with Progression fanfare) and a Disable What's New button directly in the What's New popup footer.",
            },
            {
                tag = "FIX",
                title = "Gear Level-Up High-Water Tracking & Default Quiet Alerts",
                desc =
                "Gear Level-Up alerts now track your all-time peak level so temporary gear swaps (such as mount/Carrot sets) never re-trigger LEVEL UP! spam, and both chat progression alerts and sound fanfare are off by default.",
            },
            {
                tag = "FIX",
                title = "Forever/Retail Aura-Tooltip RefreshData Secret Guard",
                desc =
                "Guarded refreshUnitTooltip and item-load RefreshData callbacks with canaccesstable/issecretvalue checks on GetPrimaryTooltipInfo(), getterName, and getterArgs, eliminating GetUnitAuraByAuraInstanceID combat taint errors.",
            },
        },
    },
    {
        version = "1.3.8",
        date = "2026-12-28",
        headline = "98.9% Static Type Safety & Companion Extras v1.5.8 Gear Inspector",
        summary =
        "Pushed wowlua_ls workspace type coverage to 98.9% with zero first-party LuaLS warnings across all 5 WoW client families, and shipped TacoTip Extras v1.5.8 with an interactive hoverable Gear Inspector popup, itemID-first link resolution, broader Scanner gear persistence, and RankDB peer gear sync fallback.",
        items = {
            {
                tag = "NEW",
                title = "TacoTip Extras v1.5.8 Interactive Gear Inspector",
                desc =
                "Hover gear slots for full item tooltips, view item icons and itemID-resolved links, Shift-click items into chat, click Sync Gear to pull from peers, and enjoy live ITEM_DATA_LOAD_RESULT updates.",
            },
            {
                tag = "OPT",
                title = "98.9% Type Coverage & Zero First-Party LuaLS Warnings",
                desc =
                "Resolved remaining unknown-type, inject-field, and false-nil hints across core TacoTip and LibForeverInspector while preserving every cross-client guard.",
            },
        },
    },
    {
        version = "1.3.7",
        date = "2026-12-26",
        headline = "Preserved Notices, Smoother Tooltips & Extras v1.5.7",
        summary =
        "Kept unrelated on-screen notices visible during nearby inspects, stopped player tooltips from rebuilding twice on GearScore load, expanded pre-release type safety, and shipped TacoTip Extras v1.5.7 (30-day leaderboard cache, full 7-tier GS Rank colors, buff tooltip isolation, and true sync opt-out).",
        items = {
            {
                tag = "FIX",
                title = "On-Screen Notices & Single-Pass Tooltip Refresh",
                desc =
                "Preserved unrelated game notices during active inspect guards and prevented player tooltips from rebuilding twice when GearScore finishes loading.",
            },
            {
                tag = "NEW",
                title = "TacoTip Extras v1.5.7",
                desc =
                "Set leaderboard and gear cache retention to 30 days, restored the full 7-tier GearScore color scale on GS Rank:, stopped player stats from bleeding onto buff tooltips, and made the Enable addon switch stop all background sync.",
            },
        },
    },
    {
        version = "1.3.6",
        date = "2026-12-26",
        headline = "Power-Bar Refresh Fix & Stability Polish + Extras v1.5.6",
        summary =
        "Fixed the tooltip power bar not always matching the hovered unit and improved nil-safety and stability across tooltips, profile imports, and TacoTip Extras v1.5.6. GearScore formulas and saved profiles are unchanged.",
        items = {
            {
                tag = "FIX",
                title = "Tooltip Power Bar & Stability Polish",
                desc =
                "Fixed tooltip power-bar unit updates, added safer item-level formatting on wide tooltips, smoothed tooltip line text-color fallbacks, and tightened profile import preview/undo checks.",
            },
            {
                tag = "FIX",
                title = "TacoTip Extras v1.5.6 Reliability",
                desc =
                "Hardened enhancement metric formatting, cache expiration, minimap button angle handling, and leaderboard/sync reliability across all supported WoW clients.",
            },
        },
    },
    {
        version = "1.3.5",
        date = "2026-12-25",
        headline = "90.1% Static Type Safety, Tooltip & Combat Hardening + Extras v1.5.5",
        summary =
        "Raised static type coverage to 90.1% across all 5 supported WoW clients so missing-data (nil) bugs, UI/font mismatches, and restricted combat secret-value errors are caught before release. Fixed real tooltip, power-bar, inspect, dashboard, progression, diagnostics, options, and Extras v1.5.5 cache/sync/leaderboard edge cases with zero changes to GearScore formulas or saved profiles.",
        items = {
            {
                tag = "PERF",
                title = "Why 90.1% Type Coverage Matters",
                desc =
                "Static type checking (55 typed contracts, 2,207+ annotated functions) verifies how TacoTip handles unit data, tooltips, fonts, frames, and settings across Classic Era, TBC Anniversary, Titanforge, WoW Forever, and Retail before release—catching nil crashes and client API quirks before they ever cause a Lua error popup.",
            },
            {
                tag = "FIX",
                title = "Tooltip, Inspect & Power Bar Fixes",
                desc =
                "Guarded recent-inspect saves without a valid GUID, guarded tooltip power-bar updates when restricted, isolated PvP secret-value comparisons on Forever & Retail, and hardened tooltip refreshes, friends-list font styling, and GearScore/Pawn memo, retry-cooldown, and item-load queueing.",
            },
            {
                tag = "FIX",
                title = "Dashboard, Progression, Diag & Options",
                desc =
                "Hardened What's New release cards, leaderboard/audit rows, Progression equipped-gear & identity checks, /tt diag status rows, locale font filtering, and Options dropdown/slider/media-picker nil checks.",
            },
            {
                tag = "FIX",
                title = "TacoTip Extras v1.5.5 Reliability Fixes",
                desc =
                "Fixed cache eviction GUID returns, guarded ttgssync/leaderboard class-ID and color lookups, hardened equipment-panel backdrops, summary outlines, option help tooltips, level/ilvl fallbacks, and scan callbacks.",
            },
        },
    },
    {
        version = "1.3.4",
        date = "2026-12-24",
        headline = "Static Type Safety, wowlua-ls Annotations & Nil-Safety Hardening + Extras v1.5.4",
        summary =
        "Comprehensive static type-safety pass across TacoTip, LibForeverInspector, and TacoTip Extras (72.7% -> 76.1% wowlua_ls type coverage, 10 -> 37 classes, 0 errors / 0 main warnings), fixing surfaced nil-safety and method-call issues without changing any GearScore formula, wire format, timing constant, or SavedVariables shape. Ships alongside TacoTip Extras v1.5.4.",
        items = {
            {
                tag = "PERF",
                title = "Type Safety & Flavor Narrowing (76.1% Coverage)",
                desc =
                "Added domain classes, public/internal signatures, and flavor-narrowing annotations across LibForeverInspector, core TacoTip modules, and TacoTip Extras.",
            },
            {
                tag = "FIX",
                title = "Surfaced Nil & Method-Call Fixes",
                desc =
                "Fixed CI:IsRetail()/IsForever()/IsUnknown() method calls in diagnostics.lua, guarded self.def in dashboard trophy OnLeave, tightened secret/nil checks in cloneForeverTalents and GetUnitData/GetForeverTalentData callers, and hardened Extras Cache/Scoring/RankDB/Frames/RankBrowser nil guards.",
            },
        },
    },
    {
        version = "1.3.3",
        date = "2026-12-22",
        headline = "WoW Forever 1.60.2 PTR Support & Town Load Optimizations + Extras v1.5.3",
        summary =
        "Both add-ons now advertise interface 16002 for the WoW Forever 1.60.2 PTR. Town hover and zone-in latency is reduced by starting the first proximity scan on zone-in, doubling the Extras warm-seed slice, memoizing the RankDB default realm key, checking the remote-retry cooldown before inspector reads, dropping the pcall around Cache's GetTime clock, throttling the Extras OnUpdate poll to 0.2s, and removing duplicate per-render UnitIsPlayer/UnitClass/hostile-color reads. No timing constants, GearScore formula, wire format, or SavedVariables shapes changed. Ships alongside TacoTip Extras v1.5.3.",
        items = {
            {
                tag = "FIX",
                title = "WoW Forever 1.60.2 PTR (interface 16002)",
                desc =
                "TacoTip.toc and TacoTip_Extras.toc advertise 16002 alongside 16001, so both add-ons load cleanly on the 1.60.2 PTR. The 1.60.2 API diff is limited to a predicate rename on UnitFullName/UnitNameUnmodified (unused by either addon); retail PTR needs nothing new (12.1.7 = 120107).",
            },
            {
                tag = "PERF",
                title = "Town Load Optimizations",
                desc =
                "LibForeverInspector triggers the first proximity scan on PLAYER_ENTERING_WORLD instead of waiting for the 2s scan ticker. Extras warms restored cache entries at 4 per 0.15s slice, memoizes the default realm key in RankDB, checks the 4s RetryUnavailableRemote cooldown before inspector reads, calls GetTime directly in Cache.clock(), and throttles the armed OnUpdate poll to 0.2s. main.lua computes UnitIsPlayer once per render, reuses its UnitClass token, and memoizes the hostile-level color across the render.",
            },
        },
    },
    {
        version = "1.3.2",
        date = "2026-12-22",
        headline = "Forever 16001/1.60.2 PTR Hardening, Lua 5.1 Budget & Sync Polish + Extras v1.5.2",
        summary =
        "Enterprise hardening release across all five client families: LibForeverInspector local-variable budget reclaimed (177/200 slots at final verification; Forever talent aliases and suppressor rationale restored), Forever two-name & C_NamePlate fixes with Camelot/Retail paths kept separate, tooltip/diagnostics/options/dashboard/progression polish, RankBrowser CreateUI upvalue reduction (60 -> 41/60) and My Guild crash fix, Titan's Grip 0.5 scaling in Extras Scoring, RankSync G; self-echo & 1.60.2 senderGUID guards, and InspectFrame:UnitChanged method hook. Ships alongside TacoTip Extras v1.5.2.",
        items = {
            {
                tag = "FIX",
                title = "WoW Forever & 1.60.2 PTR Readiness",
                desc =
                "Added TT.GetFullUnitName gated on RegionalUniqueNamesEnabled(), guarded secret-value power-bar/tooltip/UI aspects, fixed RankSync G; self-echo skipping via senderGUID, hooked InspectFrame:UnitChanged for 1.60.2 PTR/Retail, and updated Forever selfProfile derived stat reads.",
            },
            {
                tag = "PERF",
                title = "Lua 5.1 Budget & Zero-Spin Seeding",
                desc =
                "Reclaimed Lua 5.1 local budget in LibForeverInspector (177/200 slots at final verification, with Forever talent aliases restored) and upvalue budget in RankBrowser.CreateUI (60 -> 41/60), eliminated the 6.67 Hz cache-saturation seed spin in Extras Core, and excluded 12.58 MB dev/unused assets from release zips.",
            },
            {
                tag = "FIX",
                title = "Dashboard, Progression & Extras UI Polish",
                desc =
                "Fixed Progression 2H/Retail trophy checks, Dashboard raid role inference, paginated What's New, RankBrowser My Guild crash and keyboard propagation, Options GuildOnlySync overlap, and Extras Scoring Titan's Grip 0.5x scaling.",
            },
        },
    },
    {
        version = "1.3.1",
        date = "2026-12-20",
        headline = "Gear on Click, Accurate Diagnostics & Safer Extras Scans + Extras v1.5.1",
        summary =
        "The Extras gear panel now actually asks peers for their gear instead of showing 'not scanned' forever: clicking a leaderboard row sends the G; query the addon already knew how to answer, throttled per player and skipped in combat, and an incoming D; answer fills the open panel immediately. Diagnostics got honest: the socket capability probe accepts the namespaced C_Item.GetItemStats that Forever and Retail actually expose, the unit resolution rate reads resolved/renders instead of failed/renders, and the saved-variables row counts real gear rows inside each realm instead of counting realms. Extras also treats a secret item-load result as unknown (never as failure), and warm seeding stops at the cache cap instead of evicting live entries. Ships alongside TacoTip Extras v1.5.1.",
        items = {
            {
                tag = "FEAT",
                title = "Gear on Click: the missing G; Query (Extras v1.5.1)",
                desc =
                "Extras could already answer a gear query (G; -> D; chunks) but never sent one. RankSync.RequestGear(guid) now sends G;<ver>;<id>;<guid> over the normal group/guild/channel transports (never a whisper), with a per-player 20 s throttle, a combat skip, and gearRequested/gearQueryCoalesced/gearQueryCombatSkipped counters. RankBrowser.ShowGear asks once when nothing is cached or persisted (never for yourself), and RankBrowser.RefreshGearForGUID re-renders the panel when the answer arrives.",
            },
            {
                tag = "FIX",
                title = "Honest Diagnostics Numbers",
                desc =
                "The capabilities row probes both C_Item.GetItemStats (mainline family: Forever and live) and the legacy GetItemStats global (older classic branches), so a present API is never reported absent. The unit resolution rate reports unitRender / (unitRender + unitUnresolved), so unresolved callbacks stay in the denominator instead of the inverted failed/renders. The TacoTipExtrasDB row sums gear rows inside each realm bucket and names the realm count. The sibling diagRate/diagCountKeys call sites were swept for the same mistakes.",
            },
            {
                tag = "FIX",
                title = "Secret Item-Load Results & Warm-Seed Capacity (Extras v1.5.1)",
                desc =
                "ITEM_DATA_LOAD_RESULT/GET_ITEM_INFO_RECEIVED can deliver a secret 'succeeded' boolean; comparing it raw raised inside the boundary pcall and left the item pending for the session. classifyLoadOutcome treats a secret/unknown value as unknown: clear pending and re-capture (or run the remote retry), never a false 'unavailable'. SeedFromInspectorCache now sizes warm candidates by free cache slots and re-checks capacity before each Cache.Begin, rewinding the cursor instead of evicting a live cached row.",
            },
        },
    },
    {
        version = "1.3.0",
        date = "2026-12-20",
        headline = "Deep Audit Fixes: Secret-Value Hazards, Cache Eviction, Family Labels + Extras v1.5.0",
        summary =
        "Fixed secret-value comparison hazards in pawn/core/scan paths, corrected the Extras cache eviction order and the missing Cache.Count(), repaired the dead peak-GS RankDB fallback, fixed the dashboard family label and negative comma formatting, and contained the RankSync wire handler — with the Options.Refresh hot-path cost removed. Ships alongside TacoTip Extras v1.5.0.",
        items = {
            {
                tag = "FIX",
                title = "Forever Secret-Value Safety",
                desc =
                "pawn.lua tests secrecy before comparing unitorguid == \"player\"; Extras Core.lua uses type(unit) == \"nil\" for the specialization payload and proves the item-load boolean plain before dedupe comparison (HandleItemDataLoad now runs through the counted consumer-error boundary); Scanner.capturePvPFields and Tooltips tooltipUnit test secrecy/type before comparing.",
            },
            {
                tag = "FIX",
                title = "Extras Cache, Peak GS & Wire Safety (v1.5.0)",
                desc =
                "Cache eviction now skips pending in-flight entries first (pending-only fallback reachable only when every entry is pending); Cache.Count() exposes the live entry count so the warm-seed saturation guard works; RankBrowser peak GS reads namespace.RankDB instead of an undeclared global; RankSync CHAT_MSG_ADDON handling is pcall-contained and counted as payloadError.",
            },
            {
                tag = "PERF",
                title = "Tooltip Hot Path & Dashboard Labels",
                desc =
                "Extras skips Options.Refresh() on tooltip render/clear while no settings panel is shown (both panels still refresh on OnShow; a direct Refresh always syncs). The dashboard family label now matches the inspector's real tokens (classicEra/tbc/titanforge), and dashFmtComma formats negative numbers correctly.",
            },
        },
    },
    {
        version = "1.2.9",
        date = "2026-12-19",
        headline = "WoW Forever Regional Name Gate, Progression & Dashboard Lag Fix + Extras v1.4.9",
        summary =
        "Kept dashIsForeverRegionalNames() strictly gated on RegionalUniqueNamesEnabled() == true, hardened nonempty-realm firstName-realm progression migration (including fall-through after a rejected full-name candidate), eliminated duplicate filtered GetLeaderboard calls in dashboard Leaderboard KPIs, and shipped alongside TacoTip Extras v1.4.9's CPU & open-UI lag elimination.",
        items = {
            {
                tag = "FIX",
                title = "WoW Forever Regional Names & Progression Migration",
                desc =
                "dashIsForeverRegionalNames() strictly gates two-name handling on RegionalUniqueNamesEnabled() == true (returning false when false, absent, or errored); progression.lua migrates nonempty-realm firstName-realm records even when a full-name candidate fails ownership, only when charGUID matches or charGUID is nil with matching equipped gear.",
            },
            {
                tag = "PERF",
                title = "TacoTip Extras v1.4.9 CPU & Open-UI Lag Elimination",
                desc =
                "Eliminated 10%+ CPU spikes and open-dashboard/leaderboard lag via 60-day-eligible O(1) RankDB.GetEligibleRowCount(), O(16) RankBrowser scrolling, O(N) cold GetTopRecords top-K scans, non-unit OnUpdate poll disarm, cached SelfProfile stat names, 15s combat-exit seed cooldown, and 20s mega-realm live-refresh pacing.",
            },
        },
    },
    {
        version = "1.2.7",
        date = "2026-12-18",
        headline = "WoW Forever Inspect Pipeline Hardening, Progression Fix & Sidebar Polish",
        summary =
        "Fixed dashboard sidebar overlap with TacoTip Extras enabled, fixed per-character Progression isolation & debounced gear snapshotting, eliminated hover GearScore popup delay, and hardened Forever inspect/secret-value safety.",
        items = {
            {
                tag = "FIX",
                title = "Dashboard Sidebar, Progression & Forever Two-Name Identity",
                desc =
                "Fixed bottom utility tabs overlapping Guild/Leaderboard when Extras is loaded, isolated Progression per character with safe legacy migration, preserved Forever FirstName Surname names via RegionalUniqueNamesEnabled(), and added debounced/retried gear snapshotting.",
            },
            {
                tag = "PERF",
                title = "Inspect Pipeline & Zero-Delay Hover Popups",
                desc =
                "Fixed manual inspect trigger dedup ordering, deduplicated in-flight inspects, protected active inspects from preempted background scans, and bypassed the 0.25s debounce on first GearScore completion.",
            },
            {
                tag = "FIX",
                title = "Forever Secret-Value & Performance Hardening",
                desc =
                "Guarded owner.unit, Forever trait rank reads, lastInspectGUID, cacheUnitData uName, and gearscore.lua unit/class checks against secret values; disarmed MouseAnchor OnUpdate when hidden; and unified shared item-load throttling.",
            },
        },
    },
    {
        version = "1.2.6",
        date = "2026-12-17",
        headline = "Online Guild Roster (/tt guild) & Enterprise Raid Audit",
        summary =
        "Added a lazy, online-only Guild Roster dashboard tab (/tt guild) and upgraded Raid Audit (/tt raid) with subgroup tags, Tier Set counters, armor-type distribution, and consumables checks.",
        items = {
            {
                tag = "FEAT",
                title = "Online-Only Guild Roster Tab (/tt guild)",
                desc =
                "Scans only online guild members without touching Guild UI offline settings, with Forever regional-name safety, Max Level & search filters, Officer Note gating, and Discord export.",
            },
            {
                tag = "FEAT",
                title = "Raid Audit: Tier Sets, Subgroups, Armor & Consumables",
                desc =
                "Added raid subgroup badges, PUG tags, native C_Item.GetItemSetInfo Tier Set counters, Needs Audit filter, armor distribution, out-of-combat Flask/Food checks, and accurate avg iLvl.",
            },
            {
                tag = "OPT",
                title = "Cached-Item Skip During Inspect Retries",
                desc =
                "LibForeverInspector skips already-cached items via C_Item.IsItemDataCachedByID during incomplete retry pre-warming.",
            },
        },
    },
    {
        version = "1.2.5",
        date = "2026-12-16",
        headline = "700,000+ Downloads & Faster Hover Inspect Pipeline",
        summary =
        "Active mouseover hovers now preempt background party/raid pre-scans, complete inspect snapshots pre-warm uncached item IDs immediately, and trailing tooltip refreshes wait only the remaining burst window.",
        items = {
            {
                tag = "FEAT",
                title = "Group & Raid Readiness Audit (/tt raid)",
                desc =
                "Added a dedicated Raid Audit dashboard tab with Tank/Healer/DPS KPIs, average GS & iLvl, enhancement readiness, sortable roster, Inspect Missing, and 1-click Discord/Markdown summary export.",
            },
            {
                tag = "FEAT",
                title = "Guild Filter, Guild-Only Sync & All-Time Peak Badges",
                desc =
                "Added a Guild filter pill and Guild-Only P2P sync toggle to the Leaderboard tab, plus All-Time Peak and Realm Percentile badges in Progression.",
            },
            {
                tag = "OPT",
                title = "0ms Hover Score Fallback, Early Item Pre-Warming & Idle Disarm",
                desc =
                "Instant Frame-1 GearScore/iLvl fallback from RankDB while inspects are in flight, early item pre-warming during incomplete retries, raid/party scan preemption, and idle MouseAnchor OnUpdate disarm.",
            },
            {
                tag = "OPT",
                title = "INVENTORY_READY Item Pre-Warming & Remaining-Window Debounce",
                desc =
                "Complete inspect snapshots pre-warm uncached item IDs immediately via WarmGearItemDataPaced, and schedulePendingUnitRefresh waits only the remaining burst window.",
            },
            {
                tag = "MILESTONE",
                title = "700,000+ Downloads Milestone",
                desc = "Updated community milestone celebration across the dashboard, options, and README.",
            },
        },
    },
    {
        version = "1.2.4",
        date = "2026-12-16",
        headline = "Balanced Wide Tooltip Bottom Spacing",
        summary =
        "Removed the redundant 4px wide_style bottom padding now that the continuation anchor stays aligned across Show() and OnShow.",
        items = {
            {
                tag = "FIX",
                title = "Removed Extra Wide-Style Bottom Space",
                desc =
                "Cleared wideBottomPad in wide_style so the bottom border matches Blizzard's native margin and Compact mode without leaving an extra blank gap.",
            },
        },
    },
    {
        version = "1.2.3",
        date = "2026-12-15",
        headline = "Crowded-City Network Burst & Inspect Pacing Hardening",
        summary =
        "Eliminated duplicate item-load bursts across GearScore, Pawn, and Extras, paced ambient city nameplate scans behind active hovers, and fixed InitInspectFrame and recentCache overhead.",
        items = {
            {
                tag = "OPT",
                title = "Zero-Duplicate 2s Item-Load Cooldown",
                desc =
                "Shared a 2.0s per-item warm ledger across GearScore, Pawn, and TacoTip Extras (TacoTip_RequestItemDataThrottled / MarkGearItemsWarmed) and removed redundant INVENTORY_READY warm bursts.",
            },
            {
                tag = "OPT",
                title = "Crowded-City Inspect Pacing",
                desc =
                "LibForeverInspector now gives active hovers/targets a 0.8s grace window and paces ambient nameplate scans at 1.2s (Forever/Retail) without slowing interactive tooltips.",
            },
            {
                tag = "OPT",
                title = "Adaptive City Scan & Off-Hover Coalescing",
                desc =
                "Scales nameplate scan slices in crowded cities (>25/>40 plates), coalesces rapid off-hover GSCallback completions, and skips unchanged leaderboard row redraws.",
            },
            {
                tag = "UI",
                title = "Leaderboard Tab Rename & Visual Polish",
                desc =
                "Renamed the Extras sidebar tab to Leaderboard, modernized the leaderboard search box, added KPI/hover polish, panel hairlines, and a live footer engine status pill.",
            },
            {
                tag = "FIX",
                title = "Wide Tooltip Layout & Rapid Re-Hover Fix",
                desc =
                "Restored the wide_style continuation anchor across Show()/OnShow to remove the blank gap below the level line and keep bottom padding balanced, and snapped mid-FadeOut re-hovers back to full opacity.",
            },
            {
                tag = "FIX",
                title = "InitInspectFrame & Recent-Cache Fixes",
                desc =
                "Fixed TT:InitInspectFrame returning true from the OnHide hook instead of function exit, and replaced O(N) recentCache table scans with O(1) entry tracking.",
            },
        },
    },
    {
        version = "1.2.2",
        date = "2026-12-14",
        headline = "Clean Hover Height & Hardened Refresh Debounce",
        summary =
        "Removed the blank bottom-padding reserve introduced in v1.2.1 so tooltips fit tightly from the first frame while keeping late item/inspect coalescing smooth and race-free.",
        items = {
            {
                tag = "FIX",
                title = "No Blank Bottom Gap While Loading",
                desc =
                "Dropped the pending-row bottom padding reserve so hovering a player no longer shows an empty gap inside the tooltip border while inspect or item data is in flight.",
            },
            {
                tag = "OPT",
                title = "Hardened Coalesced Late Refreshes",
                desc =
                "Active burst timers are reused for the same player instead of cancelled and reallocated per item, cross-GUID timers stay isolated, and hide/fadeout/recycle clears pending refresh state immediately.",
            },
        },
    },
    {
        version = "1.2.1",
        date = "2026-12-14",
        headline = "Tooltip Smoothing: Coalesced Late Refreshes",
        summary =
        "Bursts of late item-load and inspect completions rebuild once instead of on every arrival (the experimental pending height reserve from this build was removed in v1.2.2).",
        items = {
            {
                tag = "FIX",
                title = "Coalesced Late Refreshes",
                desc =
                "Item-load and inspect completions landing in a burst rebuild the tooltip once after a short trailing pause instead of once per arrival. A single completion still renders immediately, exactly as before.",
            },
        },
    },
    {
        version = "1.2.0",
        date = "2026-12-13",
        headline = "600,000+ Downloads & Diagnostics Format v4",
        summary =
        "Diagnostics now surface hover preemptions, retry-displaced requeues, and queue-overflow drops, and the release package is trimmed of vendored-but-unwired libraries.",
        items = {
            {
                tag = "NEW",
                title = "Diagnostics Surface Inspect Contention",
                desc =
                "The /tt diag inspect section now reports hover preemptions of scan inspects and retry-displaced requeues, and queue-overflow drops raise a warning problem (cap 25). Report format bumped to v4; no settings or saved data changed.",
            },
            {
                tag = "UI/UX",
                title = "600,000+ Downloads Milestone",
                desc =
                "Thank you to over 600,000 players — the milestone is now reflected across the dashboard, options, and project pages.",
            },
            {
                tag = "FIX",
                title = "Leaner Release Package",
                desc =
                "The vendored RGX-Framework library and source logo images are excluded from the release archive until they are wired in, keeping the shipped package lean and the linter model accurate.",
            },
        },
    },
    {
        version = "1.1.9",
        date = "2026-12-12",
        headline = "Two-Column Dashboard Toggle Grids & Clearer Section Headers",
        summary =
        "Toggle-only sections now lay out in two columns so tabs are far shorter to scan, every scroll tab's sections carry prominent lime headers, and search packs grid matches two-per-row while filtering.",
        items = {
            {
                tag = "UI/UX",
                title = "Two-Column Toggle Grids",
                desc =
                "Unit Content, Character & Inspect, and the toggle groups in General, Appearance & Bars, Portrait & Icons, Positioning, and Progression now use paired half-width pill toggles (43 toggles) instead of one full-width card per row. Settings, callbacks, and search behavior are unchanged.",
            },
            {
                tag = "UI/UX",
                title = "Prominent Section Headers Everywhere",
                desc =
                "Section headers gained a full-width lime presence band and stronger type, plus the missing Theme Presets (Appearance & Bars) and Mouse Cursor Anchoring (Positioning) group headers, so each tab's groups read at a glance.",
            },
            {
                tag = "FIX",
                title = "Search Reflow Knows the Grid",
                desc =
                "Dashboard search now packs matching grid toggles two per row and restores exact grid positions when the query clears; fixed a harness blind spot where the search pin never actually executed.",
            },
        },
    },
    {
        version = "1.1.8",
        date = "2026-12-11",
        headline = "Enterprise Obsidian & Lime Neon Dashboard + Interactive Widgets",
        summary =
        "Complete visual and UX overhaul of the /tt Dashboard with electric lime neon accents, custom progress-bar sliders, flat scrollbars, LibAnimate transitions, and this first-login What's New dialog.",
        items = {
            {
                tag = "UI/UX",
                title = "Obsidian & Electric Lime Neon Theme",
                desc =
                "Unified DASH_THEME around deep obsidian surfaces and #a8ff28 electric lime accents with a 2px header glow strip, active lime sidebar bars, lime section rules, flat search input, and a new Neon Lime tooltip preset.",
            },
            {
                tag = "NEW",
                title = "Progress-Bar Sliders with Inline Editing",
                desc =
                "Replaced Blizzard OptionsSliderTemplate with custom lime StatusBar sliders featuring drag + wheel stepping (Shift for 5x), clickable numeric EditBox input, modified-from-default dots, and right-click reset.",
            },
            {
                tag = "UI/UX",
                title = "Custom Flat Scrollbars, Animated Toggles & Pinned Preview",
                desc =
                "Added a custom 6px flat scrollbar with lime drag thumb, CreateAnimationGroup pill toggle slides, connected segmented controls, Shift-click 1px offset nudging, and a pinned Live Tooltip Preview on Appearance & Bars.",
            },
            {
                tag = "NEW",
                title = "LibAnimate Engine & First-Login What's New Dialog",
                desc =
                "Hardened and integrated LibAnimate for smooth dashboard/modal transitions, plus this version-aware changelog popup (/tt changelog) with version history tabs.",
            },
            {
                tag = "FIX",
                title = "Extras Lease Badge, Header Bar & Color Reset Fixes",
                desc =
                "Added [MANAGED BY EXTRAS] badge on Show Player GearScore when TacoTip Extras owns the tooltip line, elevated header progress stage labels above the fill cursor, fixed createFlatColorRow Reset, and debounced search.",
            },
        },
    },
    {
        version = "1.1.7",
        date = "2026-12-10",
        headline = "500,000+ Downloads, Modular dashboard.lua & Pixel-Perfect Scaling",
        summary =
        "Extracted the standalone /tt dashboard into dashboard.lua, expanded the window to 1120x680, fixed the header GearScore progress bar, and added physical pixel-grid snapping.",
        items = {
            {
                tag = "NEW",
                title = "Expanded 1120x680 Dashboard & Modular Architecture",
                desc =
                "Separated dashboard.lua from options.lua, widened cards to 864px with 12-row Leaderboard and 8-row Progression Chronicle.",
            },
            {
                tag = "UI/UX",
                title = "Physical Pixel-Grid Snapping",
                desc =
                "Added TT:GetPixelSize / TT:SnapToPixel / TT:SnapBackdropToPixelGrid across borders, 3:4 portraits, mouse anchor, and scale/display events.",
            },
            {
                tag = "FIX",
                title = "Header GearScore Progress Bar & BigBorder Default",
                desc =
                "Fixed header progress bar layout/refresh timing and set Tooltip-BigBorder.blp (12px) as the default tooltip border.",
            },
        },
    },
    {
        version = "1.1.6",
        date = "2026-12-09",
        headline = "Unified Tooltip Backdrop, Adjustable Inset & Live Preview",
        summary =
        "Replaced the NineSlice border overlay with a single BackdropTemplate frame behind tooltip text, enabling custom backgrounds, independent alphas, and theme presets.",
        items = {
            {
                tag = "UI/UX",
                title = "Single Clean Border & Custom Backdrops",
                desc =
                "Suppressed native NineSlice cleanly while preserving native Forever loot tooltips, and shipped 7 bundled Media/Background/*.tga textures.",
            },
            {
                tag = "NEW",
                title = "Border/Backdrop Inset & Theme Presets",
                desc =
                "Added -16 to +16 px border inset slider, borderless mode, and Classic/Minimal/Glass/Storm Gold/Class Glow presets.",
            },
        },
    },
}

---@return TacoTipFlatFrame?
function TT:GetWhatsNewFrame()
    return (dashboard and dashboard._changelogPage) --[[@as TacoTipFlatFrame?]]
end

---@param force boolean?
---@return boolean
function TT:ShowWhatsNewPopup(force)
    if (not force) then
        return false
    end
    if (TacoTipConfig) then
        TacoTipConfig.last_seen_changelog = addOnVersion
    end
    TT:ShowStandaloneDashboard("changelog")
    return true
end

---@param tab string?
function TT:ShowStandaloneDashboard(tab)
    if (not dashboard) then
        dashboard = createDashboard()
    end
    local wasShown = dashboard.IsShown and dashboard:IsShown()
    dashboard:SetAlpha(1)
    dashboard:Show()
    dashboard:SelectTab(tab or dashboard.activeTab or "general")
    if (not wasShown) then
        animateFrame(dashboard, "fadeInUp", { duration = 0.20, distance = 12 })
    end
end

function TT:ToggleStandaloneDashboard()
    if (dashboard and dashboard:IsShown()) then
        animateHideFrame(dashboard)
    else
        TT:ShowStandaloneDashboard()
    end
end
