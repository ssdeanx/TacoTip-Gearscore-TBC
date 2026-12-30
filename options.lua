--[[

    TacoTip — Options & Dashboard UI module
    Based on original TacoTip by kebabstorm (https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)
    Multi-engine extensions & dashboard by AcidBomb (MIT License)

--]]

local addOnName = ...
local addOnVersion = (GetAddOnMetadata and GetAddOnMetadata(addOnName, "Version")) or
    (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addOnName, "Version")) or "1.4.1"
local addOnTitle = (GetAddOnMetadata and GetAddOnMetadata(addOnName, "Title")) or
    (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addOnName, "Title")) or addOnName
local LoadAddOn = _G.LoadAddOn
local tinsert = tinsert or table.insert



local pawnApiPresent = type(_G.PawnGetItemData) == "function" and type(_G.PawnGetSingleValueFromItem) == "function" and
    type(_G.PawnGetScaleColor) == "function"
local pawnClassicVer = rawget(_G, "PawnClassicLastUpdatedVersion") --[[@as number?]]
local pawnRetailVer = rawget(_G, "PawnLastUpdatedVersion") --[[@as number?]]
local isPawnLoaded = (pawnClassicVer and pawnClassicVer >= 2.0538) or (pawnRetailVer and pawnRetailVer >= 2.0) or
    pawnApiPresent

local Detours = LibStub("LibDetours-1.0")
local CI = LibStub("LibForeverInspector") ---@type LibForeverInspector

local L = _G.TACOTIP_LOCALE --[[@as table<string, string>]]
local TT = _G[addOnName] --[[@as TacoTipNamespace]]

if (not TT) then
    TT = { ev = {} } --[[@as TacoTipNamespace]]
    rawset(_G, addOnName, TT)
end

-- Safe-call wrapper. Routes errors through Blizzard's geterrorhandler()
-- global so they are captured by error display addons (BugSack, !Swatter,
-- BugGrabber, etc.) instead of silently breaking the options panel.
---@param fn function
---@param ... TacoTipValue?
---@return boolean, TacoTipValue?
local function safeCall(fn, ...)
    return xpcall(fn, geterrorhandler(), ...) --[[@as boolean, TacoTipValue?]]
end

-- The player's GUID, as a value a comparison is allowed to consume.
--
-- UnitGUID is documented Nilable and SecretWhenUnitIdentityRestricted
-- (Blizzard_APIDocumentationGenerated/UnitDocumentation.lua at the pin), so the
-- result can arrive secret, and a secret value RAISES on `==` -- which is what
-- every reader here does with it. main.lua's TT.safeUnitGUID is the boundary.
--
-- Clamp a frame level to the documented WoW range [0, 100]. 0 is the
-- lowest visible level within a strata, 100 is comfortably above the
-- deepest Blizzard panel we ever sit under.
---@param level number?
---@return integer
local function clampFrameLevel(level)
    level = tonumber(level) or 0
    if (level < 0) then
        return 0
    end
    if (level > 100) then
        return 100
    end
    return math.floor(level + 0.5)
end

-- File-local so SafeSanitizeConfig and the options Refresh can read single
-- fields without allocating a 60-key table per call. GetDefaults hands out a
-- shallow COPY: resetCfg assigns its result straight to TacoTipConfig and then
-- writes conf_version into it, so a shared table would let a reset mutate the
-- defaults themselves.
---@class TacoTipConfig
---@field custom_pos (number|string)[]?
---@field conf_version string?
---@field recentCache table<string, any>?
---@field syncDB table<string, any>?
---@field progression table<string, any>?
---@field minimap table<string, any>?
---@field [string] any
local DEFAULTS = {
    color_class = true,
    show_titles = true,
    show_guild_name = true,
    show_guild_rank = true,
    show_talents = true,
    show_gs_player = true,
    show_gs_character = true,
    show_gs_items = true,
    show_gs_items_hs = false,
    show_avg_ilvl = true,
    hide_in_combat = false,
    combat_modifier = "NONE",
    show_item_level = true,
    tip_style = 2,
    show_target = true,
    show_pawn_player = true,
    show_team = true,
    show_class_icon = true,
    class_icon_size = 20,
    show_pvp_icon = false,
    guild_rank_alt_style = true,
    show_hp_bar = true,
    show_power_bar = true,
    shaman_blue = true,
    tooltip_border_use_class = true,
    tooltip_border_item_quality = true,
    tooltip_background_use_class = false,
    tooltip_border_color_r = 1,
    tooltip_border_color_g = 1,
    tooltip_border_color_b = 1,
    tooltip_border_alpha = 0.9,
    tooltip_background_color_r = 0,
    tooltip_background_color_g = 0,
    tooltip_background_color_b = 0,
    tooltip_background_alpha = 0.85,
    tooltip_background_texture = "Interface\\Tooltips\\UI-Tooltip-Background",
    tooltip_background_tile_size = 16,
    tooltip_border_texture = "Interface\\AddOns\\TacoTip\\Media\\Borders\\Tooltip-BigBorder.blp",
    tooltip_border_edge_size = 12,
    tooltip_border_inset = 0,
    tooltip_scale = 1,
    tooltip_portrait = true,
    tooltip_portrait_scale = 1,
    tooltip_portrait_3d = true,
    tooltip_portrait_invert_side = false,
    tooltip_portrait_zoom = 0.75,
    tooltip_font = "Fonts\\FRIZQT__.TTF",
    tooltip_font_size = 12,
    tooltip_bar_texture = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill",
    instant_fade = false,
    anchor_mouse = false,
    anchor_mouse_world = false,
    anchor_mouse_spells = true,
    inspect_gs_offset_x = 0,
    inspect_gs_offset_y = 0,
    inspect_ilvl_offset_x = 0,
    inspect_ilvl_offset_y = 0,
    character_gs_offset_x = 0,
    character_gs_offset_y = 0,
    character_ilvl_offset_x = 0,
    character_ilvl_offset_y = 0,
    locale_override = nil,
    unlock_info_position = false,
    show_achievement_points = false,
    show_honor_rank = false,
    show_ilvl_inline = false,
    show_realm = false,
    show_role_icon = true,
    show_separators = false,
    tooltip_delay = 0,
    tooltip_max_width = 0,
    custom_anchor = "TOPLEFT",
    tooltip_strata = "TOOLTIP",
    progression_chat = false,
    progression_sound = false,
    show_minimap = true,
}

---@return TacoTipConfig
function TT:GetDefaults()
    local copy = {}
    for k, v in pairs(DEFAULTS --[[@as table<string, string|number|boolean>]]) do
        copy[k] = v
    end
    return copy
end

---@param config table?
function TT:ApplyConfigDefaults(config)
    if (not config or type(config) ~= "table") then
        return
    end
    for k, v in pairs(self:GetDefaults() --[[@as table<string, string|number|boolean>]]) do
        if (config[k] == nil) then
            config[k] = v
        end
    end
    self:SafeSanitizeConfig(config)
    if (self.InvalidateResolvedMediaCache) then
        self:InvalidateResolvedMediaCache()
    end
end

-- Validates and repairs common saved-variable corruption patterns that can
-- cause the tooltip to break silently (wrong types, out-of-range values).
-- Called after defaults are applied every load, so even partially-corrupt
-- configs are repaired without requiring the user to delete SavedVariables.
---@param config table?
function TT:SafeSanitizeConfig(config)
    if (not config or type(config) ~= "table") then
        return
    end

    local defaults = DEFAULTS

    -- Type-check known boolean keys and reset to default if they are not
    -- actually a boolean.  WoW's saved-variable system sometimes serialises
    -- "true"/"false" strings instead of real booleans.
    local booleanKeys = {
        "color_class", "show_titles", "show_guild_name", "show_guild_rank",
        "show_talents", "show_gs_player", "show_gs_character", "show_gs_items",
        "show_gs_items_hs", "show_avg_ilvl", "hide_in_combat", "show_item_level",
        "show_target", "show_pawn_player", "show_team",
        "show_class_icon", "show_pvp_icon", "guild_rank_alt_style",
        "show_hp_bar", "show_power_bar", "shaman_blue", "tooltip_border_use_class",
        "tooltip_border_item_quality",
        "tooltip_background_use_class", "tooltip_portrait", "tooltip_portrait_3d",
        "tooltip_portrait_invert_side",
        "instant_fade", "anchor_mouse", "anchor_mouse_world",
        "anchor_mouse_spells", "unlock_info_position", "show_achievement_points",
        "show_honor_rank", "show_ilvl_inline", "show_realm",
        "show_role_icon", "show_separators",
        "progression_chat", "progression_sound", "progression_quiet_migrated", "show_minimap"
    }
    for _, key in ipairs(booleanKeys) do
        local val = config[key] --[[@as TacoTipValue?]]
        if (val ~= nil and type(val) ~= "boolean") then
            config[key] = defaults[key]
        end
    end

    if (config.combat_modifier ~= "NONE" and config.combat_modifier ~= "SHIFT"
            and config.combat_modifier ~= "CTRL" and config.combat_modifier ~= "ALT") then
        config.combat_modifier = defaults.combat_modifier
    end
    if (config.tooltip_strata ~= "DEFAULT" and config.tooltip_strata ~= "HIGH"
            and config.tooltip_strata ~= "DIALOG" and config.tooltip_strata ~= "FULLSCREEN"
            and config.tooltip_strata ~= "FULLSCREEN_DIALOG" and config.tooltip_strata ~= "TOOLTIP") then
        config.tooltip_strata = defaults.tooltip_strata
    end
    if (config.recentCache ~= nil and type(config.recentCache) ~= "table") then
        config.recentCache = nil
    end
    if (config.syncDB ~= nil and type(config.syncDB) ~= "table") then
        config.syncDB = nil
    end

    -- Sanitise numeric slider/range keys so out-of-bounds or NaN values from
    -- corruption or old versions do not cause layout or logic issues.
    ---@param v TacoTipValue?
    ---@param lo number
    ---@param hi number
    ---@return boolean
    local function badNum(v, lo, hi)
        if type(v) ~= "number" then return true end
        ---@cast v number
        return v ~= v or v == math.huge or v == -math.huge or v < lo or v > hi
    end
    if (badNum(config.class_icon_size, 8, 32)) then
        config.class_icon_size = defaults.class_icon_size
    end
    if (badNum(config.tooltip_portrait_scale, 0.5, 2)) then
        config.tooltip_portrait_scale = defaults.tooltip_portrait_scale
    end
    if (badNum(config.tooltip_scale, 0.5, 2)) then
        config.tooltip_scale = defaults.tooltip_scale
    end
    if (badNum(config.tooltip_portrait_zoom, 0.3, 1)) then
        config.tooltip_portrait_zoom = defaults.tooltip_portrait_zoom
    end
    if (badNum(config.tooltip_font_size, 8, 20)) then
        config.tooltip_font_size = defaults.tooltip_font_size
    end
    if (badNum(config.tooltip_border_edge_size, 4, 48)) then
        config.tooltip_border_edge_size = defaults.tooltip_border_edge_size
    end
    if (badNum(config.tooltip_border_inset, -16, 16)) then
        config.tooltip_border_inset = defaults.tooltip_border_inset
    end
    do
        local ts = config.tooltip_background_tile_size --[[@as TacoTipValue?]]
        if (ts ~= 0 and ts ~= 16 and ts ~= 32 and ts ~= 64 and ts ~= 128) then
            config.tooltip_background_tile_size = defaults.tooltip_background_tile_size
        end
    end
    if (badNum(config.tooltip_border_alpha, 0, 1)) then
        config.tooltip_border_alpha = defaults.tooltip_border_alpha
    end
    if (badNum(config.tooltip_background_alpha, 0, 1)) then
        config.tooltip_background_alpha = defaults.tooltip_background_alpha
    end
    if (badNum(config.tip_style, 1, 5)) then
        config.tip_style = defaults.tip_style
    end
    if (badNum(config.tooltip_delay, 0, 5)) then
        config.tooltip_delay = defaults.tooltip_delay
    end
    if (badNum(config.tooltip_max_width, 0, 500)) then
        config.tooltip_max_width = defaults.tooltip_max_width
    end
    if (config.custom_anchor ~= "TOPLEFT" and config.custom_anchor ~= "TOPRIGHT"
            and config.custom_anchor ~= "BOTTOMLEFT" and config.custom_anchor ~= "BOTTOMRIGHT"
            and config.custom_anchor ~= "CENTER") then
        config.custom_anchor = defaults.custom_anchor
    end
    if (config.custom_pos ~= nil) then
        local cp = config.custom_pos --[[@as TacoTipValue?]]
        -- custom_pos[1]/[2] are SetPoint anchor names fed straight to the
        -- mover; a type check alone lets a corrupted or imported string like
        -- "X" through to SetPoint, which raises on an unknown anchor. Apply
        -- the same whitelist custom_anchor gets above.
        ---@param v TacoTipValue?
        ---@return boolean
        local function validAnchor(v)
            return v == "TOPLEFT" or v == "TOPRIGHT" or v == "BOTTOMLEFT"
                or v == "BOTTOMRIGHT" or v == "CENTER"
        end
        if (type(cp) ~= "table") then
            config.custom_pos = nil
        else
            ---@cast cp table
            if (not validAnchor(cp[1]) or not validAnchor(cp[2])
                    or badNum(cp[3], -10000, 10000) or badNum(cp[4], -10000, 10000)) then
                config.custom_pos = nil
            end
        end
    end
    for _, strKey in ipairs {
        "locale_override", "tooltip_font", "tooltip_bar_texture",
        "tooltip_background_texture", "tooltip_border_texture",
    } do
        if (config[strKey] ~= nil and type(config[strKey]) ~= "string") then
            config[strKey] = defaults[strKey]
        end
    end
    if (config.tooltip_border_texture == "Tooltip enlarged" or config.tooltip_border_texture == nil) then
        config.tooltip_border_texture = defaults.tooltip_border_texture
    end
    -- Character/inspect overlay offsets: typed edit boxes historically wrote
    -- unclamped integers; repair out-of-range or corrupt saved values to the
    -- same bounds the offset sliders enforce (options.lua MODERN_OPTION_SLIDER_*).
    for _, key in ipairs {
        "character_gs_offset_x", "character_gs_offset_y",
        "character_ilvl_offset_x", "character_ilvl_offset_y",
        "inspect_gs_offset_x", "inspect_gs_offset_y",
        "inspect_ilvl_offset_x", "inspect_ilvl_offset_y",
    } do
        local val = config[key] --[[@as TacoTipValue?]] --[[@as TacoTipValue?]]
        if (badNum(val, -300, 300)) then
            config[key] = defaults[key] or 0
        end
    end
    -- NOTE: guild_rank_style was removed in v0.6.x — migrated to guild_rank_alt_style.
    -- Old saved-values are silently ignored by the memoized default merge above.
    -- Color channel bounds (0-1 floats)
    for _, key in ipairs {
        "tooltip_border_color_r", "tooltip_border_color_g", "tooltip_border_color_b",
        "tooltip_background_color_r", "tooltip_background_color_g", "tooltip_background_color_b",
    } do
        local val = config[key] --[[@as TacoTipValue?]] --[[@as TacoTipValue?]]
        if (badNum(val, 0, 1)) then
            config[key] = defaults[key]
        end
    end
end

---@param enabled boolean?
local function updateInstantFadeState(enabled)
    if (TT.frame) then
        if (enabled) then
            TT.frame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
        else
            TT.frame:UnregisterEvent("UPDATE_MOUSEOVER_UNIT")
        end
    end
    if (enabled) then
        if (GameTooltip and type(GameTooltip.FadeOut) == "function") then
            Detours:SecureHook(TT, GameTooltip, "FadeOut", function(tooltipFrame)
                if (tooltipFrame and type(tooltipFrame.Hide) == "function") then
                    tooltipFrame:Hide()
                end
            end)
        end
    else
        Detours:SecureUnhook(TT, GameTooltip, "FadeOut")
    end
end

TT.UpdateInstantFadeState = updateInstantFadeState

---@param button Button?
---@param enabled boolean?
local function setButtonEnabled(button, enabled)
    if (not button) then
        return
    end
    if (enabled) then
        button:Enable()
    else
        button:Disable()
    end
end

local function resetCfg()
    local hadConfig = TacoTipConfig and true or false
    local savedProgression = TacoTipConfig and TacoTipConfig.progression or nil
    local savedRecentCache = TacoTipConfig and TacoTipConfig.recentCache or nil
    local savedSyncDB = TacoTipConfig and TacoTipConfig.syncDB or nil
    local savedChangelog = (TacoTipConfig and TacoTipConfig.last_seen_changelog or nil) --[[@as string?]]
    local savedLocale = (TacoTipConfig and TacoTipConfig.locale_override or nil) --[[@as string?]]
    local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
    if (dragBtn) then
        dragBtn:_Disable()
    end
    if (TacoTipConfig and TacoTipConfig.instant_fade) then
        updateInstantFadeState(false)
    end
    if (TacoTipPowerBar and TacoTipPowerBar.updateTicker) then
        TacoTipPowerBar.updateTicker:Cancel()
        TacoTipPowerBar.updateTicker = nil
    end
    if (TacoTipPowerBar) then
        TacoTipPowerBar:Hide()
    end
    TacoTipConfig = TT:GetDefaults()
    TacoTipConfig.progression_quiet_migrated = true
    if (hadConfig) then
        TacoTipConfig.conf_version = addOnVersion
    end
    if (savedProgression ~= nil) then TacoTipConfig.progression = savedProgression end
    if (savedRecentCache ~= nil) then TacoTipConfig.recentCache = savedRecentCache end
    if (savedSyncDB ~= nil) then TacoTipConfig.syncDB = savedSyncDB end
    if (savedChangelog ~= nil) then TacoTipConfig.last_seen_changelog = savedChangelog end
    if (savedLocale ~= nil) then TacoTipConfig.locale_override = savedLocale end
    -- Invalidated here, at the choke point, because the two reset routes do NOT
    -- agree: the reset button goes on to call RefreshOptionsUI -> modernGetConfig
    -- (which invalidates), while /tacotip reset only refreshes the root page. So
    -- the memoised font/bar/background/border stayed applied for the rest of the
    -- session after a slash-command reset.
    if (TT.InvalidateResolvedMediaCache) then
        TT:InvalidateResolvedMediaCache()
    end
    if (TT.ApplyTooltipScale) then
        TT:ApplyTooltipScale()
    end
    if (TT.SyncMouseAnchorUpdate) then
        TT.SyncMouseAnchorUpdate()
    end
    local extrasSync = rawget(_G, "TacoTipExtrasSyncTooltipStyle") --[[@as function?]]
    if (type(extrasSync) == "function") then
        pcall(extrasSync, TacoTipConfig.tip_style)
    end
    if (TT.RefreshProgressionDashboard) then
        pcall(TT.RefreshProgressionDashboard, TT)
    end
    if (TT.SetMinimapIconShown) then
        TacoTipConfig.minimap = { hide = false }
        TT:SetMinimapIconShown(true)
    end

    if (PersonalGearScore and PersonalGearScore.RefreshPosition) then
        PersonalGearScore:RefreshPosition()
    end
    if (PersonalGearScoreText and PersonalGearScoreText.RefreshPosition) then
        PersonalGearScoreText:RefreshPosition()
    end
    if (PersonalAvgItemLvl and PersonalAvgItemLvl.RefreshPosition) then
        PersonalAvgItemLvl:RefreshPosition()
    end
    if (PersonalAvgItemLvlText and PersonalAvgItemLvlText.RefreshPosition) then
        PersonalAvgItemLvlText:RefreshPosition()
    end
    if (InspectGearScore and InspectGearScore.RefreshPosition) then
        InspectGearScore:RefreshPosition()
    end
    if (InspectGearScoreText and InspectGearScoreText.RefreshPosition) then
        InspectGearScoreText:RefreshPosition()
    end
    if (InspectAvgItemLvl and InspectAvgItemLvl.RefreshPosition) then
        InspectAvgItemLvl:RefreshPosition()
    end
    if (InspectAvgItemLvlText and InspectAvgItemLvlText.RefreshPosition) then
        InspectAvgItemLvlText:RefreshPosition()
    end
    if (TT.RefreshCharacterFrame and PaperDollFrame and PaperDollFrame:IsShown()) then
        TT:RefreshCharacterFrame()
    end
    if (TT.RefreshInspectFrame and InspectFrame and InspectFrame:IsShown()) then
        TT:RefreshInspectFrame()
    end
    --SetCVar("showItemLevel", "1")
end

if not TacoTipConfig or type(TacoTipConfig) ~= "table" then
    resetCfg()
else
    TT:ApplyConfigDefaults(TacoTipConfig)
end

local optionsFrame
local openOptionsPanel

local function showTooltipMover()
    if (TacoTip_CustomPosEnable) then
        TacoTip_CustomPosEnable(true)
    else
        -- This is not a timing problem. TacoTip_CustomPosEnable is defined at the
        -- very end of main.lua, the last file in the toc, so it can only be
        -- missing because loading raised an error before reaching it. Telling the
        -- user to /reload would be advice that cannot possibly help, so name the
        -- actual stage that was reached instead.
        print("|cff59f0dcTacoTip:|r Tooltip mover unavailable: main.lua stopped loading.")
        if (TT and TT.LOAD_STAGE) then
            print("|cff59f0dcTacoTip:|r Last stage reached: " .. tostring(TT.LOAD_STAGE))
        end
        print("|cff59f0dcTacoTip:|r Run /tacotip diag for the full report.")
    end
end

local function registerSlashCommands()
    local slashCmdList = rawget(_G, "SlashCmdList") --[[@as table<string, function>?]]
    if (not slashCmdList) then
        slashCmdList = {}
        rawset(_G, "SlashCmdList", slashCmdList)
    end

    SLASH_TACOTIP1 = "/tacotip"
    SLASH_TACOTIP2 = "/tooltip"
    SLASH_TACOTIP3 = "/tip"
    SLASH_TACOTIP4 = "/tt"
    SLASH_TACOTIP5 = "/gs"
    SLASH_TACOTIP6 = "/gearscore"
    SLASH_TACOTIP7 = "/taco"

    -- The options module owns the final slash handler and intentionally
    -- replaces the early bootstrap command registered by GearScore.
    ---@param msg string?
    rawset(slashCmdList, "TACOTIP", function(msg)
        local cmd = strlower((msg or "")):gsub("^%s+", ""):gsub("%s+$", "")

        if (cmd == "custom" or cmd == "unlock" or cmd == "move" or cmd == "mover") then
            showTooltipMover()
        elseif (cmd == "default") then
            if (not TacoTipConfig.custom_pos) then
                print("|cff59f0dcTacoTip:|r " .. L["Custom tooltip position disabled."])
            end
            local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
            if (dragBtn) then
                dragBtn:_Disable(true)
            end
            TacoTipConfig.custom_pos = nil
            if (TT.SyncTooltipMover) then
                pcall(TT.SyncTooltipMover, TT)
            end
            if (TT.RefreshOptionsUI) then
                pcall(TT.RefreshOptionsUI, TT)
            end
        elseif (cmd == "reset") then
            resetCfg()
            if (TT.RefreshOptionsUI) then
                pcall(TT.RefreshOptionsUI, TT)
            end
            print("|cff59f0dcTacoTip:|r " .. L["Configuration has been reset to default."])
        elseif (cmd == "save") then
            local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
            if (dragBtn and dragBtn:IsShown()) then
                dragBtn:_Save()
            end
        elseif (cmd == "help") then
            print("|cff59f0dcTacoTip:|r /tacotip - open TacoTip options")
            print("|cff59f0dcTacoTip:|r /tacotip raid - open Group/Raid Readiness & Gear Audit")
            print("|cff59f0dcTacoTip:|r /tacotip guild - open Online Guild Roster")
            print("|cff59f0dcTacoTip:|r /tacotip profile - open Profile Import/Export")
            print("|cff59f0dcTacoTip:|r /tacotip lb - toggle Extras Server Leaderboard")
            print("|cff59f0dcTacoTip:|r /tacotip diag | diagui | report - diagnostics & export")
            print("|cff59f0dcTacoTip:|r /tacotip changelog - open the Changelog tab in the dashboard")
            print("|cff59f0dcTacoTip:|r /tacotip minimap - toggle TacoTip minimap icon")
            print("|cff59f0dcTacoTip:|r /tacotip custom | default - show mover or reset to default")
            print("|cff59f0dcTacoTip:|r /tacotip reset - reset TacoTip settings (preserves progression)")
            print("|cff59f0dcTacoTip:|r " .. L["TEXT_HELP_ANCHOR"])
        elseif (cmd == "minimap" or cmd == "icon") then
            local nextState = (TacoTipConfig.show_minimap == false)
            TacoTipConfig.show_minimap = nextState
            if (TT and TT.SetMinimapIconShown) then
                TT:SetMinimapIconShown(nextState)
            end
            if (optionsFrame and optionsFrame:IsShown() and optionsFrame.Refresh) then
                optionsFrame:Refresh()
            end
            local dash = (TT and TT.GetDashboardFrame and TT:GetDashboardFrame() or nil) --[[@as Frame?]]
            if (dash and dash:IsShown() and dash.RefreshAll) then
                dash:RefreshAll()
            end
            print("|cff59f0dcTacoTip:|r Minimap button " .. (nextState and "shown." or "hidden."))
        elseif (strfind(cmd, "anchor")) then
            local setA = nil
            if (strfind(cmd, "topleft")) then
                setA = "TOPLEFT"
            elseif (strfind(cmd, "topright")) then
                setA = "TOPRIGHT"
            elseif (strfind(cmd, "bottomleft")) then
                setA = "BOTTOMLEFT"
            elseif (strfind(cmd, "bottomright")) then
                setA = "BOTTOMRIGHT"
            elseif (strfind(cmd, "center")) then
                setA = "CENTER"
            end
            if (setA) then
                TacoTipConfig.custom_anchor = setA
                print("|cff59f0dcTacoTip:|r " .. L["Custom position anchor set"] .. ": '" .. setA .. "'")
                if (TT.SyncTooltipMover) then
                    pcall(TT.SyncTooltipMover, TT)
                end
                if (TT.RefreshOptionsUI) then
                    pcall(TT.RefreshOptionsUI, TT)
                end
            else
                print("|cff59f0dcTacoTip:|r " .. L["TEXT_HELP_ANCHOR"])
            end
        elseif (cmd == "raid" or cmd == "group" or cmd == "audit") then
            if (TT and TT.ShowStandaloneDashboard) then
                pcall(TT.ShowStandaloneDashboard, TT, "raid")
            end
        elseif (cmd == "guild" or cmd == "g") then
            if (TT and TT.ShowStandaloneDashboard) then
                pcall(TT.ShowStandaloneDashboard, TT, "guild")
            end
        elseif (cmd == "lb" or cmd == "rank" or cmd == "ranks" or cmd == "leaderboard") then
            if (type(_G.TacoTipExtrasToggleLeaderboard) == "function") then
                _G.TacoTipExtrasToggleLeaderboard()
            else
                print("|cff59f0dcTacoTip:|r TacoTip Extras leaderboard is not available.")
            end
        elseif (cmd == "diag" or cmd == "diagnostics") then
            -- Load report. Exists because the mover and the tooltip pipeline are
            -- both defined at the very end of main.lua, so a single load-time
            -- error disables them while leaving the options frame fully
            -- functional -- a state that is otherwise impossible to explain from
            -- the UI. See TT:PrintDiagnostics in main.lua.
            if (TT and TT.PrintDiagnostics) then
                -- Last-resort containment: the collector and renderer each guard
                -- their own sections, but a broken diagnostics module must never
                -- take the slash command down with it.
                local ok, err = pcall(TT.PrintDiagnostics, TT)
                if (not ok) then
                    print("|cff59f0dcTacoTip:|r diagnostics failed: " .. tostring(err))
                    if (TT and TT.LOAD_STAGE) then
                        print("|cff59f0dcTacoTip:|r Last stage reached: " .. tostring(TT.LOAD_STAGE))
                    end
                    if (CI) then
                        print(string.format("|cff59f0dcTacoTip:|r Client family: %s, Interface: %s",
                            tostring(CI.family), tostring(CI.interfaceVersion)))
                    end
                end
            else
                print("|cff59f0dcTacoTip:|r main.lua did not finish loading, so diagnostics are unavailable.")
                if (TT and TT.LOAD_STAGE) then
                    print("|cff59f0dcTacoTip:|r Last stage reached: " .. tostring(TT.LOAD_STAGE))
                end
                if (CI) then
                    print(string.format("|cff59f0dcTacoTip:|r Client family: %s, Interface: %s", tostring(CI.family),
                        tostring(CI.interfaceVersion)))
                end
                print("|cff59f0dcTacoTip:|r Enable a Lua error handler (BugSack/Swatter) and /reload.")
            end
        elseif (cmd == "report" or cmd == "export") then
            if (TT and TT.ShowStandaloneDashboard) then
                pcall(TT.ShowStandaloneDashboard, TT, "diagnostics")
            end
            local dash = (TT and TT.GetDashboardFrame and TT:GetDashboardFrame() or nil) --[[@as Frame?]]
            if (dash and dash.ExportDiagnostics) then
                pcall(dash.ExportDiagnostics, dash)
            end
        elseif (cmd == "discord" or cmd == "community") then
            print("|cff59f0dcTacoTip:|r Join the TacoTip Discord community: |cffffb81chttps://discord.gg/JuVJBwXqv|r")
            if (TT and TT.ShowStandaloneDashboard) then
                pcall(TT.ShowStandaloneDashboard, TT, "community")
            end
        elseif (cmd == "diag ui" or cmd == "diagui") then
            if (TT and TT.ShowStandaloneDashboard) then
                pcall(TT.ShowStandaloneDashboard, TT, "diagnostics")
            end
        elseif (cmd == "changelog" or cmd == "whatsnew" or cmd == "notes") then
            if (TT and TT.ShowWhatsNewPopup) then
                pcall(TT.ShowWhatsNewPopup, TT, true)
            end
        elseif (cmd == "profile" or cmd == "profiles") then
            if (TT and TT.ShowStandaloneDashboard) then
                pcall(TT.ShowStandaloneDashboard, TT, "general")
                local dash = (TT and TT.GetDashboardFrame and TT:GetDashboardFrame() or nil) --[[@as Frame?]]
                if (dash and dash._focusProfileBox) then
                    pcall(dash._focusProfileBox)
                end
            end
        else
            if (TT and TT.ToggleStandaloneDashboard) then
                pcall(TT.ToggleStandaloneDashboard, TT)
            elseif (openOptionsPanel) then
                openOptionsPanel()
            else
                print("|cff59f0dcTacoTip:|r /tacotip custom - show the tooltip mover")
            end
        end
    end)
end

registerSlashCommands()

-- main frame
optionsFrame = CreateFrame("Frame", "TacoTipOptions")
optionsFrame.name = addOnTitle or "TacoTip"
optionsFrame:SetSize(640, 400)
local optionsPages = {
    root = optionsFrame,
    tooltips = CreateFrame("Frame", "TacoTipOptionsTooltips"),
    positioning = CreateFrame("Frame", "TacoTipOptionsPositioning"),
    characterInspect = CreateFrame("Frame", "TacoTipOptionsCharacterInspect")
}

optionsPages.tooltips.name = L["OPTIONS_PAGE_TOOLTIPS"] or "Tooltips"
optionsPages.positioning.name = L["OPTIONS_PAGE_POSITIONING"] or "Positioning"
optionsPages.characterInspect.name = L["OPTIONS_PAGE_CHARACTER_INSPECT"] or "Character & Inspect"

optionsPages.tooltips.parent = optionsFrame.name
optionsPages.positioning.parent = optionsFrame.name
optionsPages.characterInspect.parent = optionsFrame.name

---@type table?
local addOnOptionsCategory
local modernSubcategories = {}
local legacyCategoryRegistered = false
local legacyChildCategoriesRegistered = false
local settingsCategoryRegistered = false
---@type boolean
local settingsSubcategoriesRegistered = false

local function ensureSettingsUI()
    if (_G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory) then
        return true
    end
    if (LoadAddOn) then
        -- "Blizzard_Settings" / "Blizzard_SettingsDefinitions" only exist on
        -- Retail. The Classic clients (and Forever) ship Blizzard_Settings_Shared
        -- and Blizzard_SettingsDefinitions_Shared instead, and all of these are
        -- already non-LoadOnDemand, so this is belt-and-braces rather than a
        -- hard requirement.
        pcall(LoadAddOn, "Blizzard_Settings")
        pcall(LoadAddOn, "Blizzard_Settings_Shared")
        pcall(LoadAddOn, "Blizzard_SettingsDefinitions")
        pcall(LoadAddOn, "Blizzard_SettingsDefinitions_Shared")
    end
    return _G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory
end

local function registerSettingsSubcategories()
    if (settingsSubcategoriesRegistered or not addOnOptionsCategory or not _G.Settings or not _G.Settings.RegisterCanvasLayoutSubcategory) then
        return settingsSubcategoriesRegistered
    end

    local ok = pcall(function()
        modernSubcategories.tooltips = modernSubcategories.tooltips or
            _G.Settings.RegisterCanvasLayoutSubcategory(addOnOptionsCategory, optionsPages.tooltips,
                optionsPages.tooltips.name)
        modernSubcategories.positioning = modernSubcategories.positioning or
            _G.Settings.RegisterCanvasLayoutSubcategory(addOnOptionsCategory, optionsPages.positioning,
                optionsPages.positioning.name)
        modernSubcategories.characterInspect = modernSubcategories.characterInspect or
            _G.Settings.RegisterCanvasLayoutSubcategory(addOnOptionsCategory, optionsPages.characterInspect,
                optionsPages.characterInspect.name)
    end)

    settingsSubcategoriesRegistered = (ok and modernSubcategories.tooltips ~= nil and modernSubcategories.positioning ~= nil and
        modernSubcategories.characterInspect ~= nil and true or settingsSubcategoriesRegistered) and true or false
    return settingsSubcategoriesRegistered
end

---@return boolean
local function registerLegacyChildCategories()
    if (legacyChildCategoriesRegistered or not InterfaceOptions_AddCategory) then
        return legacyChildCategoriesRegistered
    end

    local ok = pcall(function()
        InterfaceOptions_AddCategory(optionsPages.tooltips)
        InterfaceOptions_AddCategory(optionsPages.positioning)
        InterfaceOptions_AddCategory(optionsPages.characterInspect)
    end)

    legacyChildCategoriesRegistered = ok and true or legacyChildCategoriesRegistered
    return legacyChildCategoriesRegistered
end

local function registerOptionsCategory()
    local registeredAny = false

    local ok = pcall(function()
        if (not settingsCategoryRegistered and ensureSettingsUI()) then
            addOnOptionsCategory = (addOnOptionsCategory or
                _G.Settings.RegisterCanvasLayoutCategory(optionsFrame, optionsFrame.name)) --[[@as table?]]
            if (addOnOptionsCategory) then
                _G.Settings.RegisterAddOnCategory(addOnOptionsCategory)
                settingsCategoryRegistered = true
                registeredAny = true
            end
        end

        if (settingsCategoryRegistered) then
            registerSettingsSubcategories()
        end

        if (not settingsCategoryRegistered) then
            if (not InterfaceOptions_AddCategory and LoadAddOn) then
                pcall(LoadAddOn, "Blizzard_OptionsUI")
                pcall(LoadAddOn, "Blizzard_InterfaceOptions")
            end

            if (not legacyCategoryRegistered and InterfaceOptions_AddCategory) then
                InterfaceOptions_AddCategory(optionsFrame)
                legacyCategoryRegistered = true
                registeredAny = true
            end

            if (legacyCategoryRegistered) then
                registerLegacyChildCategories()
            end
        end
    end)

    return ok and (registeredAny or settingsCategoryRegistered or legacyCategoryRegistered) or false
end

local optionsBootstrapFrame = CreateFrame("Frame")
optionsBootstrapFrame:RegisterEvent("PLAYER_LOGIN")
optionsBootstrapFrame:RegisterEvent("ADDON_LOADED")
---@param self Frame
---@param event string
local function onOptionsBootstrap(self, event)
    registerOptionsCategory()

    if (event == "PLAYER_LOGIN") then
        self:UnregisterEvent("PLAYER_LOGIN")
    end

    if (settingsCategoryRegistered) then
        self:UnregisterEvent("ADDON_LOADED")
        self:SetScript("OnEvent", nil)
    end
end
---@param self Frame
---@param event string
---@param ... TacoTipValue?
optionsBootstrapFrame:SetScript("OnEvent", function(self, event, ...)
    safeCall(onOptionsBootstrap, self, event, ...)
end)

registerOptionsCategory()

optionsFrame:Hide()

openOptionsPanel = function()
    registerOptionsCategory()
    if (settingsCategoryRegistered and _G.Settings and _G.Settings.OpenToCategory and addOnOptionsCategory) then
        local cat = addOnOptionsCategory --[[@as table]]
        local categoryID = (cat.GetID and cat:GetID() or cat.ID) --[[@as integer|string?]]
        if (categoryID) then
            local opened = pcall(_G.Settings.OpenToCategory, categoryID)
            if (opened) then
                return
            end
        end
        pcall(_G.Settings.OpenToCategory, optionsFrame.name)
        return
    end
    if (legacyCategoryRegistered and InterfaceOptionsFrame_OpenToCategory) then
        if (_G.InterfaceOptionsFrame_Show) then
            pcall(_G.InterfaceOptionsFrame_Show)
        end
        pcall(InterfaceOptionsFrame_OpenToCategory, optionsFrame)
        return
    end
    print("|cff59f0dcTacoTip:|r Options panel is unavailable on this client. Use /tacotip custom to move the tooltip.")
end

TT.OpenOptionsPanel = openOptionsPanel

local MODERN_OPTION_SLIDER_MIN = -300
local MODERN_OPTION_SLIDER_MAX = 300
local MODERN_OPTION_SLIDER_STEP = 1

local modernOptionsState = {
    built = false,
    controls = {},
    pages = {},
    rootSummary = nil,
    offsetEditors = {},
    offsetSliders = {}
}

local modernGetConfig
local modernRefreshLockPositionToggle
local modernWidgetId = 0
local CLIENT_DEFAULT_LOCALE_VALUE = "__client__"

local supportedLocaleEntries = {
    { code = "enUS", text = "English" },
    { code = "deDE", text = "Deutsch" },
    { code = "esES", text = "Español (España)" },
    { code = "esMX", text = "Español (Latinoamérica)" },
    { code = "frFR", text = "Français" },
    { code = "itIT", text = "Italiano" },
    { code = "koKR", text = "한국어" },
    { code = "ptBR", text = "Português (Brasil)" },
    { code = "ruRU", text = "Русский" },
    { code = "zhCN", text = "简体中文" },
    { code = "zhTW", text = "繁體中文" }
}

---@param prefix string
---@return string
local function nextModernWidgetName(prefix)
    modernWidgetId = modernWidgetId + 1
    return string.format("TacoTipModern%s%d", prefix, modernWidgetId)
end

---@return string?
local function getSavedLocaleOverride()
    if (TacoTipConfig and TacoTipConfig.locale_override and TacoTipConfig.locale_override ~= "") then
        return TacoTipConfig.locale_override --[[@as string]]
    end
    return nil
end

---@param localeCode string?
---@return string
local function getLocaleDisplayName(localeCode)
    for _, entry in ipairs(supportedLocaleEntries) do
        if (entry.code == localeCode) then
            return entry.text
        end
    end
    if (localeCode == "enGB") then
        return "English"
    end
    return localeCode or "English"
end

---@return table[]
local function buildLocaleDropdownChoices()
    local clientLocaleName = getLocaleDisplayName(GetLocale() or "enUS")
    local choices = {
        {
            value = CLIENT_DEFAULT_LOCALE_VALUE,
            text = string.format(L["OPTIONS_LANGUAGE_CLIENT_DEFAULT"] or "Client default (%s)", clientLocaleName),
            selectedText = string.format(L["OPTIONS_LANGUAGE_CLIENT_DEFAULT"] or "Client default (%s)", clientLocaleName)
        }
    }

    for _, entry in ipairs(supportedLocaleEntries) do
        table.insert(choices, {
            value = entry.code,
            text = entry.text,
            selectedText = entry.text
        })
    end

    return choices
end

---@return table?
local function getSharedMediaLibrary()
    if (LibStub) then
        return LibStub("LibSharedMedia-3.0", true)
    end
    return nil
end

---@param choices table[]
---@return table[]
local function sortMediaChoices(choices)
    ---@param a table
    ---@param b table
    ---@return boolean
    table.sort(choices, function(a, b)
        return tostring(a.text) < tostring(b.text)
    end)
    return choices
end

---@param texturePath string?
---@param label string
---@return string
local function buildTexturePreviewText(texturePath, label)
    if (not texturePath or texturePath == "") then
        return label
    end
    return string.format("|T%s:132:14:0:0|t %s", texturePath, label)
end

-- Choice lists are memoised alongside the resolved values. Only the resolved
-- values used to be, so every options-panel Refresh -- fired by ~16 different
-- controls, and by every hover in the Tooltips page -- reallocated ~207 tables
-- and re-sorted four lists. Safe to hand out the SAME instance: the consumers
-- (dropDown:SetValues, SetValue, toggleMediaPicker) only replace or read the
-- reference, and a SharedMedia registration invalidates through the same call.
local cachedFontChoices, cachedBarChoices, cachedBackgroundChoices, cachedBorderChoices

local function invalidateCachedChoiceLists()
    cachedFontChoices = nil
    cachedBarChoices = nil
    cachedBackgroundChoices = nil
    cachedBorderChoices = nil
end

---@return { value: string, text: string, menuText: string? }[]
function TT:GetTooltipFontChoices()
    if (cachedFontChoices) then
        return cachedFontChoices
    end
    local media = getSharedMediaLibrary()
    local seen = {}
    local choices = {}

    local displayLocale = (self.GetDisplayLocale and self:GetDisplayLocale())
        or ((type(GetLocale) == "function") and GetLocale() or "enUS")
    local builtins = TT.builtinTooltipFonts --[[@as table[] ]]
    if (TT.filterBuiltinTooltipFonts) then
        builtins = TT.filterBuiltinTooltipFonts(builtins, displayLocale) --[[@as table[] ]]
    end
    for _, entry in ipairs(builtins) do
        seen[entry.value] = true
        table.insert(choices, { value = entry.value, text = entry.text })
    end

    if (media and media.HashTable) then
        ---@type table<string, string>
        local fontTable = media:HashTable("font") or {}
        for name, path in pairs(fontTable) do
            if (path and not seen[path]) then
                seen[path] = true
                table.insert(choices, { value = path, text = name })
            end
        end
    elseif (media and media.List and media.Fetch) then
        ---@type string[]
        local fontList = media:List("font") or {}
        for _, handle in ipairs(fontList) do
            local path = media:Fetch("font", handle, true) --[[@as string?]]
            if (path and not seen[path]) then
                seen[path] = true
                table.insert(choices, { value = path, text = handle })
            end
        end
    end

    cachedFontChoices = sortMediaChoices(choices)
    return cachedFontChoices
end

---@return { value: string, text: string, menuText: string? }[]
function TT:GetTooltipStatusBarTextureChoices()
    if (cachedBarChoices) then
        return cachedBarChoices
    end
    local media = getSharedMediaLibrary()
    local seen = {}
    local choices = {}

    for _, entry in ipairs((TT.builtinStatusBarTextures) --[[@as table[] ]]) do
        seen[entry.value] = true
        table.insert(choices,
            { value = entry.value, text = entry.text, menuText = buildTexturePreviewText(entry.value, entry.text) })
    end

    if (media and media.HashTable) then
        local textureTable = (media:HashTable("statusbar") or {}) --[[@as table<string, string>]]
        for name, path in pairs(textureTable) do
            if (path and not seen[path]) then
                seen[path] = true
                table.insert(choices, { value = path, text = name, menuText = buildTexturePreviewText(path, name) })
            end
        end
    end

    cachedBarChoices = sortMediaChoices(choices)
    return cachedBarChoices
end

---@return { value: string, text: string, menuText: string? }[]
function TT:GetTooltipBackgroundChoices()
    if (cachedBackgroundChoices) then
        return cachedBackgroundChoices
    end
    local media = getSharedMediaLibrary()
    local seen = {}
    local choices = {}

    for _, entry in ipairs((TT.builtinTooltipBackgrounds) --[[@as table[] ]]) do
        seen[entry.value] = true
        table.insert(choices,
            { value = entry.value, text = entry.text, menuText = buildTexturePreviewText(entry.value, entry.text) })
    end

    if (media and media.HashTable) then
        local backgroundTable = (media:HashTable("background") or {}) --[[@as table<string, string>]]
        for name, path in pairs(backgroundTable) do
            if (path and not seen[path]) then
                seen[path] = true
                table.insert(choices, { value = path, text = name, menuText = buildTexturePreviewText(path, name) })
            end
        end
    end

    cachedBackgroundChoices = sortMediaChoices(choices)
    return cachedBackgroundChoices
end

---@return { value: string, text: string, menuText: string? }[]
function TT:GetTooltipBorderChoices()
    if (cachedBorderChoices) then
        return cachedBorderChoices
    end
    local media = getSharedMediaLibrary()
    local seen = {}
    local choices = {}

    for _, entry in ipairs((TT.builtinTooltipBorders) --[[@as table[] ]]) do
        seen[entry.value] = true
        -- edgeSize is carried per entry. Verified tooltip borders are not all the
        -- same size -- UI-Tooltip-Border is 128x16 (slices at 16) while the themed
        -- Azerite / Corrupted / Maw borders are 256x32 (slices at 32) -- so one
        -- global edge size cannot draw all of them correctly.
        table.insert(choices,
            {
                value = entry.value,
                text = entry.text,
                edgeSize = entry.edgeSize,
                menuText = buildTexturePreviewText(entry.value, entry.text)
            })
    end

    if (media and media.HashTable) then
        local borderTable = (media:HashTable("border") or {}) --[[@as table<string, string>]]
        for name, path in pairs(borderTable) do
            if (path and not seen[path]) then
                seen[path] = true
                table.insert(choices, { value = path, text = name, menuText = buildTexturePreviewText(path, name) })
            end
        end
    end

    cachedBorderChoices = sortMediaChoices(choices)
    table.insert(cachedBorderChoices, 1, {
        value = "",
        text = "None (Borderless)",
        menuText = "|cff9ca3afNone (Borderless)|r",
    })
    return cachedBorderChoices
end

---@param choices table[]
---@param configuredValue string?
---@param fallbackValue string?
---@return string?
local function resolveConfiguredMediaValue(choices, configuredValue, fallbackValue)
    if (configuredValue ~= nil) then
        for _, entry in ipairs(choices) do
            if (entry.value == configuredValue or entry.text == configuredValue) then
                return entry.value --[[@as string?]]
            end
        end
    end
    return fallbackValue
end

local cachedResolvedFont = nil ---@type string?
local cachedResolvedBar = nil ---@type string?
local cachedResolvedBackground = nil ---@type string?
local cachedResolvedBorder = nil ---@type string?

-- The declared edge size is a property of the border CHOICE, not of the player's
-- config, so it is cached against the resolved border path. It has to be: the
-- resolver is called from the backdrop signature check on every mouseover, and
-- an uncached lookup rebuilt and re-sorted the whole border list each time --
-- ~110 allocations per hover, on the frame the player is waiting for.
---@type integer?, string?
local cachedDeclaredEdgeSize, cachedDeclaredEdgeSizeFor = nil, nil

-- The resolved values depend on TacoTipConfig, so they are cleared by every
-- options interaction.
function TT:InvalidateResolvedTooltipValues()
    cachedResolvedFont = nil
    cachedResolvedBar = nil
    cachedResolvedBackground = nil
    cachedResolvedBorder = nil
    cachedDeclaredEdgeSize = nil
    cachedDeclaredEdgeSizeFor = nil
end

-- The FULL clear, for the one thing the choice lists actually depend on: a new
-- SharedMedia registration, which main.lua's RegisterCallback routes here. An
-- options interaction must NOT reach this -- the lists are derived from the
-- builtin tables and the media registry, neither of which changes when the
-- player moves a slider, so clearing them per interaction would rebuild and
-- re-sort all four lists on every click for nothing.
function TT:InvalidateResolvedMediaCache()
    TT:InvalidateResolvedTooltipValues()
    invalidateCachedChoiceLists()
end

-- The client swaps the FONT FILE per alphabet: FRIZQT__.TTF is the roman face,
-- FRIZQT___CYR.TTF carries Cyrillic, 2002.TTF Korean, ARKai_T.ttf Simplified
-- Chinese and blei00d.TTF Traditional Chinese (verified in the client source:
-- Blizzard_Fonts_Shared/Mainline/GameFonts.xml and Shared/Fonts.xml, every
-- FontFamily declares one <Member alphabet="..."> per file). Forcing the roman
-- file on a translated client is exactly what renders a missing-glyph box per
-- character -- the "I see squares sometime" report -- because SetFont with a
-- raw path bypasses the client's alphabet fallback.
local LOCALE_FONT_PATHS = {
    ruRU = "Fonts\\FRIZQT___CYR.TTF",
    koKR = "Fonts\\2002.TTF",
    zhCN = "Fonts\\ARKai_T.ttf",
    zhTW = "Fonts\\blei00d.TTF",
}

-- Font for the language actually being displayed.
--
-- applyTooltipFonts re-fonts the CLIENT's own lines too (name / race / level /
-- guild), and those are in the client language. So the client's alphabet wins
-- whenever it is non-roman: a zhCN client must keep its Chinese face even when
-- the addon language is overridden to Russian. Only a roman client (which loses
-- nothing, because the CYR/CJK faces also carry Latin) may follow a non-roman
-- addon language.
-- Accented Latin clients must not follow a Russian override onto the Cyrillic
-- face: FRIZQT___CYR has no é/ï/ö (LibSharedMedia's coverage table), so every
-- accented client line would be a box. FRIZQT is the safer face there; a
-- player who wants the override can still pick a font explicitly.
local ACCENTED_ROMAN_LOCALES = {
    deDE = true, frFR = true, esES = true, esMX = true, itIT = true, ptBR = true,
}
-- Override faces that cannot carry accented Latin. FRIZQT___CYR has partial
-- Latin (no é/ï/ö); bLEI00D does not cover the accented de/en/es/fr/it/pt set
-- (the Latin column of LibSharedMedia's coverage table) though it has basic
-- ASCII. 2002 (koKR) and ARKai (zhCN) do carry accented Latin, so those
-- overrides are safe.
local ACCENTED_UNSAFE_OVERRIDES = {
    ruRU = true,
    zhTW = true,
}

-- The locale whose script the picker and the default face must serve. The
-- client wins when it has a non-roman alphabet; otherwise an addon-language
-- override decides, except when the override face cannot carry accented Latin
-- (ruRU/zhTW): the accented-Latin client keeps its own face.
function TT:GetDisplayLocale()
    local client = (type(GetLocale) == "function") and GetLocale() or "enUS"
    if (LOCALE_FONT_PATHS[client]) then
        return client
    end
    local active = _G.TACOTIP_ACTIVE_LOCALE
    if (type(active) == "string" and LOCALE_FONT_PATHS[active]) then
        if (ACCENTED_ROMAN_LOCALES[client] and ACCENTED_UNSAFE_OVERRIDES[active]) then
            return client
        end
        return active
    end
    return client
end

function TT:GetLocaleFontPath()
    local displayLocale = self:GetDisplayLocale()
    return LOCALE_FONT_PATHS[displayLocale] or "Fonts\\FRIZQT__.TTF"
end

---@return string?
function TT:GetResolvedTooltipFont()
    if (not cachedResolvedFont) then
        local localeFont = self:GetLocaleFontPath()
        local configured = TacoTipConfig and TacoTipConfig.tooltip_font
        -- The shipped default is the roman face. Treat it as "client default"
        -- rather than as an explicit choice: on a Russian/Korean/Chinese
        -- client every character outside Latin would otherwise be a box. Any
        -- other saved selection is the player's explicit pick and is honoured.
        if (configured == nil or configured == "" or configured == "Fonts\\FRIZQT__.TTF") then
            configured = localeFont
        end
        cachedResolvedFont = resolveConfiguredMediaValue(self:GetTooltipFontChoices(),
            configured, localeFont)
    end
    return cachedResolvedFont
end

---@return string?
function TT:GetResolvedTooltipStatusBarTexture()
    if (not cachedResolvedBar) then
        cachedResolvedBar = resolveConfiguredMediaValue(self:GetTooltipStatusBarTextureChoices(),
            TacoTipConfig and TacoTipConfig.tooltip_bar_texture,
            "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
    end
    return cachedResolvedBar
end

---@return string?
function TT:GetResolvedTooltipBackground()
    if (not cachedResolvedBackground) then
        cachedResolvedBackground = resolveConfiguredMediaValue(self:GetTooltipBackgroundChoices(),
            TacoTipConfig and TacoTipConfig.tooltip_background_texture,
            "Interface\\Tooltips\\UI-Tooltip-Background")
    end
    return cachedResolvedBackground
end

---@return string?
function TT:GetResolvedTooltipBorder()
    if (cachedResolvedBorder == nil) then
        cachedResolvedBorder = resolveConfiguredMediaValue(self:GetTooltipBorderChoices(),
            TacoTipConfig and TacoTipConfig.tooltip_border_texture,
            (TT.GetDefaultTooltipBorder and TT:GetDefaultTooltipBorder())
            or "Interface\\Tooltips\\UI-Tooltip-Border")
    end
    return cachedResolvedBorder
end

-- The edge size to actually draw with. A choice may declare its own (the themed
-- tooltip borders are 256x32 and need 32); otherwise the player's own setting is
-- used. Resolution lives here rather than at the draw site so the backdrop code
-- never has to know that a border can carry its own geometry.
---@return integer
function TT:GetResolvedTooltipBorderEdgeSize()
    local borderTexture = TT.GetResolvedTooltipBorder and TT:GetResolvedTooltipBorder()
    if (borderTexture) then
        if (borderTexture == cachedDeclaredEdgeSizeFor) then
            -- Same choice as last time, so the answer cannot have changed.
            -- Only a border that DECLARES a size is memoised; the config fallback
            -- below must stay live so the thickness slider keeps working.
            if (cachedDeclaredEdgeSize) then
                return cachedDeclaredEdgeSize
            end
        else
            ---@type boolean, { value: string, edgeSize?: integer }[]?
            local ok, choices = pcall(function() return TT:GetTooltipBorderChoices() end)
            if (ok and choices) then
                for _, entry in ipairs(choices) do
                    if (entry.value == borderTexture and entry.edgeSize) then
                        cachedDeclaredEdgeSize = entry.edgeSize
                        cachedDeclaredEdgeSizeFor = borderTexture
                        return entry.edgeSize
                    end
                end
            end
            cachedDeclaredEdgeSize, cachedDeclaredEdgeSizeFor = nil, borderTexture
        end
    end
    local configured = TacoTipConfig and TacoTipConfig.tooltip_border_edge_size
    if (type(configured) == "number" and configured >= 4 and configured <= 48) then
        -- The slider is integer-stepped, but a hand-edited SavedVariables value
        -- can carry a fraction and SetBackdrop edge sizes must be whole pixels.
        -- A per-entry edgeSize literal is already integral, so flooring here
        -- cannot change a declared size.
        return math.floor(configured)
    end
    return 12
end

-- The edge size a border choice declares for itself, or nil when it defers to
-- the player's setting. The options UI asks this so the thickness slider can
-- disable itself for the themed 256x32 borders, which slice at 32 and ignore it
-- entirely -- otherwise the control advertises authority it does not have.
---@return integer?
function TT:GetDeclaredTooltipBorderEdgeSize()
    -- Prime the cache rather than duplicating the lookup: this is called from the
    -- options Refresh, which the resolver result is what we actually want to
    -- report on.
    TT:GetResolvedTooltipBorderEdgeSize()
    return cachedDeclaredEdgeSize --[[@as integer?]]
end

---@param fontString FontString?
---@param enabled boolean?
---@param enabledFont string?
local function setFontState(fontString, enabled, enabledFont)
    if (not fontString) then
        return
    end
    fontString:SetFontObject(enabled and (enabledFont or "GameFontHighlight") or "GameFontDisable")
end

---@param dropDown table?
---@param enabled boolean?
local function setDropDownEnabled(dropDown, enabled)
    if (not dropDown) then
        return
    end
    dropDown.isDisabled = not enabled
    if (enabled) then
        _G.UIDropDownMenu_EnableDropDown(dropDown)
    else
        _G.UIDropDownMenu_DisableDropDown(dropDown)
    end
    setFontState(dropDown.label, enabled, "GameFontNormal")
    setFontState(dropDown.description, enabled, "GameFontHighlightSmall")
end

---@param frame Region?
---@param title string?
---@param text string?
local function showHoverTooltip(frame, title, text)
    if (not frame or not text or text == "") then
        return
    end
    GameTooltip:SetOwner(frame --[[@as Frame]], "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    if (title and title ~= "") then
        GameTooltip:SetText(title, 1, 0.82, 0)
        GameTooltip:AddLine(text, 1, 1, 1, true)
    else
        GameTooltip:SetText(text, 1, 1, 1, 1)
    end
    GameTooltip:Show()
end

---@param frame Region?
---@param title string?
---@param text string?
local function attachHoverTooltip(frame, title, text)
    if (not frame or not text or text == "") then
        return
    end
    if (frame.EnableMouse) then
        frame:EnableMouse(true)
    end
    if (frame.SetScript) then
        ---@param self Frame
        frame:SetScript("OnEnter", function(self)
            showHoverTooltip(self, title, text)
        end)
        frame:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end
end

---@param parent Frame
---@param fontObject string
---@param width number
---@param text string
---@return FontString
local function createWrappedText(parent, fontObject, width, text)
    local label = parent:CreateFontString(nil, "ARTWORK", fontObject)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    label:SetWidth(width)
    label:SetText(text)
    return label
end

---@param parent Frame
---@param text string
---@param description string?
---@param width number
---@return FontString, FontString?
local function createSectionHeader(parent, text, description, width)
    local header = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    header:SetJustifyH("LEFT")
    header:SetText(text)

    local desc
    if (description and description ~= "") then
        desc = createWrappedText(parent, "GameFontHighlightSmall", width, description)
    end

    return header, desc
end

---@param parent Frame
---@param globalName string?
---@param label string
---@param tooltipDescription string?
---@param onClick fun(self: CheckButton, checked: boolean)
---@return CheckButton
local function createOptionsCheckbox(parent, globalName, label, tooltipDescription, onClick)
    globalName = globalName or nextModernWidgetName("Check")
    local check = CreateFrame("CheckButton", globalName, parent, "InterfaceOptionsCheckButtonTemplate")
    check.label = _G[check:GetName() .. "Text"] or check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    if (check.label and check.label.SetText) then
        check.label:SetText(label)
    end
    if (tooltipDescription and tooltipDescription ~= "") then
        check.tooltipText = label
        check.tooltipRequirement = tooltipDescription
    end
    check:SetScript("OnClick", ---@param self CheckButton
        function(self)
        onClick(self, self:GetChecked() and true or false)
    end)
    ---@param self CheckButton
    ---@param disabled boolean
    check.SetDisabled = function(self, disabled)
        if (disabled) then
            self:Disable()
        else
            self:Enable()
        end
        setFontState(self.label, not disabled)
    end
    return check
end

---@param parent Frame
---@param globalName string?
---@param text string
---@param width number
---@param height number
---@param onClick fun(self: Button, button: string, down: boolean)
---@param tooltipDescription string?
---@return Button
local function createOptionsButton(parent, globalName, text, width, height, onClick, tooltipDescription)
    local button = CreateFrame("Button", globalName, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    attachHoverTooltip(button, text, tooltipDescription)
    return button
end

---@class TacoTipMediaPickerButton : Button, BackdropTemplate
---@field bg Texture
---@field txt FontString
---@field check Texture
---@field option? table

---@class TacoTipMediaPickerFrame : Frame, BackdropTemplate
---@field title FontString
---@field scrollFrame ScrollFrame
---@field content Frame
---@field buttons TacoTipMediaPickerButton[]
---@field activeDropDown? TacoTipOptionsDropdown

---@type TacoTipMediaPickerFrame?
local pickerFrame

---@return TacoTipMediaPickerFrame
local function getOrCreateMediaPickerFrame()
    if (pickerFrame) then
        return pickerFrame
    end

    local backdropTemplate = _G.BackdropTemplateMixin and "BackdropTemplate" or nil
    local frame = CreateFrame("Frame", "TacoTipMediaPickerFrame", UIParent, backdropTemplate) --[[@as TacoTipMediaPickerFrame]]
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetFrameLevel(100)
    frame:SetSize(310, 300)
    if (frame.SetBackdrop) then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        frame:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
        frame:SetBackdropBorderColor(0.35, 0.35, 0.4, 1)
    end
    frame:EnableMouse(true)
    frame:Hide()

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -8)
    title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -28, -8)
    title:SetJustifyH("LEFT")
    title:SetHeight(16)
    frame.title = title

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    closeBtn:SetSize(22, 22)
    closeBtn:SetScript("OnClick", function() frame:Hide() end)

    local scrollFrame = CreateFrame("ScrollFrame", "TacoTipMediaPickerScrollFrame", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -28)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -28, 8)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(256, 100)
    scrollFrame:SetScrollChild(content)
    frame.scrollFrame = scrollFrame
    frame.content = content

    frame.buttons = {}

    local function onMouseWheel(...)
        ---@type number
local delta = select(2, ...)
        local current = scrollFrame:GetVerticalScroll()
        local maxScroll = scrollFrame:GetVerticalScrollRange()
        local step = 44
        if (delta > 0) then
            scrollFrame:SetVerticalScroll(math.max(0, current - step))
        else
            scrollFrame:SetVerticalScroll(math.min(maxScroll, current + step))
        end
    end
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", onMouseWheel)
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", onMouseWheel)
    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", onMouseWheel)

    if (_G.UISpecialFrames) then
        tinsert(_G.UISpecialFrames, "TacoTipMediaPickerFrame")
    end

    frame:SetScript("OnUpdate", function(self)
        if (not self.activeDropDown or not self.activeDropDown:IsVisible()) then
            self:Hide()
        end
    end)
    frame:SetScript("OnHide", ---@param self Frame
        function(self)
        self.activeDropDown = nil
    end)

    pickerFrame = frame
    return pickerFrame
end

---@param dropDown TacoTipOptionsDropdown?
local function toggleMediaPicker(dropDown)
    if (not dropDown or dropDown.isDisabled or (dropDown.IsEnabled and not dropDown:IsEnabled())) then
        return
    end
    if (_G.CloseDropDownMenus) then
        _G.CloseDropDownMenus()
    end

    local frame = getOrCreateMediaPickerFrame()
    if (frame:IsShown() and frame.activeDropDown == dropDown) then
        frame:Hide()
        return
    end

    frame.activeDropDown = dropDown
    local labelText = dropDown.label and dropDown.label:GetText()
    frame.title:SetText((labelText and labelText ~= "") and labelText or "Select Option")

    local values = dropDown.values or {}
    local rowHeight = 22
    local totalHeight = #values * (rowHeight + 2)

    frame.content:SetHeight(math.max(totalHeight, 10))
    frame.scrollFrame:SetVerticalScroll(0)

    frame:ClearAllPoints()
    local _, y = dropDown:GetCenter()
    local screenHeight = (UIParent and UIParent:GetHeight()) or 768
    if (y and y < (screenHeight / 2)) then
        frame:SetPoint("BOTTOMLEFT", dropDown, "TOPLEFT", 16, 0)
    else
        frame:SetPoint("TOPLEFT", dropDown, "BOTTOMLEFT", 16, 0)
    end

    local backdropTemplate = _G.BackdropTemplateMixin and "BackdropTemplate" or nil
    local controls = modernOptionsState and modernOptionsState.controls

    for i, option in ipairs(values) do
        local btn = frame.buttons[i]
        if (not btn) then
            btn = CreateFrame("Button", nil, frame.content, backdropTemplate) --[[@as TacoTipMediaPickerButton]]
            btn:SetHeight(rowHeight)
            btn:SetPoint("LEFT", frame.content, "LEFT", 0, 0)
            btn:SetPoint("RIGHT", frame.content, "RIGHT", 0, 0)

            local bg = btn:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(btn)
            btn.bg = bg

            local txt = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            txt:SetPoint("LEFT", btn, "LEFT", 8, 0)
            txt:SetPoint("RIGHT", btn, "RIGHT", -24, 0)
            txt:SetJustifyH("LEFT")
            txt:SetShadowOffset(1, -1)
            txt:SetShadowColor(0, 0, 0, 1)
            btn.txt = txt

            local check = btn:CreateTexture(nil, "OVERLAY")
            check:SetSize(14, 14)
            check:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
            check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            btn.check = check

            btn:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")

            btn:EnableMouseWheel(true)
            btn:SetScript("OnMouseWheel", function(...)
                ---@type number
local delta = select(2, ...)
                local current = frame.scrollFrame:GetVerticalScroll()
                local maxScroll = frame.scrollFrame:GetVerticalScrollRange()
                local step = 44
                if (delta > 0) then
                    frame.scrollFrame:SetVerticalScroll(math.max(0, current - step))
                else
                    frame.scrollFrame:SetVerticalScroll(math.min(maxScroll, current + step))
                end
            end)

            frame.buttons[i] = btn
        end

        btn:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, -((i - 1) * (rowHeight + 2)))
        btn:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", 0, -((i - 1) * (rowHeight + 2)))
        btn.option = option

        local val = option.value --[[@as TacoTipValue?]]
        local isSelected = (val == dropDown.selectedValue)
        btn.check:SetShown(isSelected)

        local textureSet = false
        -- Texture preview is opt-in per dropdown. Font values are file paths
        -- too; feeding one to Texture:SetTexture makes the client draw an
        -- unloadable texture as a solid green block.
        if (dropDown.isTexturePicker and type(val) == "string" and val:len() > 0) then
            if (val:find("\\") or val:find("/")) then
                local isBorderChoice = ((controls and dropDown == controls.tooltipBorderTextureChoice) or
                    (val:find("Border") or val:find("border") or val:find("Edge") or val:find("edge"))) and true or false
                if (isBorderChoice and btn.SetBackdrop) then
                    btn.bg:SetTexture(nil)
                    btn:SetBackdrop({
                        edgeFile = val,
                        edgeSize = 10,
                        insets = { left = 2, right = 2, top = 2, bottom = 2 },
                    })
                    if (isSelected) then
                        btn:SetBackdropBorderColor(0.9, 0.75, 0.2, 1)
                    else
                        btn:SetBackdropBorderColor(0.7, 0.7, 0.75, 0.9)
                    end
                    textureSet = true
                else
                    if (btn.SetBackdrop) then btn:SetBackdrop(nil) end
                    btn.bg:SetTexture(val)
                    btn.bg:SetTexCoord(0, 1, 0, 1)
                    btn.bg:SetVertexColor(0.85, 0.85, 0.85, 0.8)
                    textureSet = true
                end
            end
        end

        if (not textureSet) then
            if (btn.SetBackdrop) then btn:SetBackdrop(nil) end
            btn.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
            if (isSelected) then
                btn.bg:SetVertexColor(0.2, 0.35, 0.55, 0.7)
            elseif (i % 2 == 0) then
                btn.bg:SetVertexColor(0.12, 0.12, 0.15, 0.6)
            else
                btn.bg:SetVertexColor(0.08, 0.08, 0.1, 0.6)
            end
        end

        if (dropDown.isFontPicker and type(val) == "string" and val ~= "") then
            -- Preview each font in its own face. A refused path falls back to
            -- the default row font instead of breaking the list.
            local okCall, applied = pcall(btn.txt.SetFont, btn.txt, val, 12, "")
            if (not okCall or applied == false) then
                btn.txt:SetFontObject("GameFontHighlightSmall")
            end
        else
            -- The row buttons are shared by every dropdown, so a font preview
            -- must not leak into the next picker.
            btn.txt:SetFontObject("GameFontHighlightSmall")
        end

        btn.txt:SetText(option.menuText or option.text or tostring(val or ""))

        btn:SetScript("OnClick", function()
            dropDown:SetValue(option.value)
            if (dropDown.onValueChanged) then
                safeCall(dropDown.onValueChanged, option.value)
            end
            frame:Hide()
        end)

        btn:Show()
    end

    for i = #values + 1, #frame.buttons do
        frame.buttons[i]:Hide()
    end

    frame:Show()
end

---@class TacoTipOptionsDropdown : Frame
---@field values? table[]
---@field selectedValue? string|number|boolean
---@field onValueChanged? fun(value: any)
---@field label FontString
---@field description? FontString
---@field isDisabled? boolean
---@field isFontPicker? boolean
---@field isTexturePicker? boolean
---@field SetValues? fun(self: TacoTipOptionsDropdown, newValues?: table[])
---@field SetValue? fun(self: TacoTipOptionsDropdown, value: string|number|boolean|nil)
---@field SetDisabled? fun(self: TacoTipOptionsDropdown, disabled: boolean)

---@param parent Frame?
---@param globalName string?
---@param label string?
---@param description string?
---@param values table[]?
---@param onValueChanged fun(value: any)?
---@return TacoTipOptionsDropdown
local function createOptionsDropdown(parent, globalName, label, description, values, onValueChanged)
    globalName = globalName or nextModernWidgetName("Dropdown")
    local dropDown = CreateFrame("Frame", globalName, parent, "UIDropDownMenuTemplate") --[[@as TacoTipOptionsDropdown]]
    local parentStrata = (parent and parent.GetFrameStrata and parent:GetFrameStrata()) or "MEDIUM"
    dropDown:SetFrameStrata(parentStrata)
    dropDown:SetFrameLevel(clampFrameLevel((parent and parent.GetFrameLevel and parent:GetFrameLevel() or 0) + 8))
    if (dropDown.EnableMouse) then
        dropDown:EnableMouse(true)
    end
    dropDown.values = values or {}
    dropDown.onValueChanged = onValueChanged
    local contentParent = parent or _G.UIParent
    dropDown.label = contentParent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    dropDown.label:SetJustifyH("LEFT")
    dropDown.label:SetText(label or "")
    dropDown.description = description and createWrappedText(contentParent, "GameFontHighlightSmall", 280, description) or
        nil

    _G.UIDropDownMenu_SetWidth(dropDown, 240)
    ---@param frame TacoTipOptionsDropdown
    _G.UIDropDownMenu_Initialize(dropDown, function(frame)
        local function buildItems()
            for _, option in ipairs(frame.values or values or {}) do
                local info = _G.UIDropDownMenu_CreateInfo()
                info.text = option.menuText or option.text or ""
                info.value = option.value
                info.checked = (frame.selectedValue == option.value)
                ---@param button table
                info.func = function(button)
                    local function applyChoice()
                        frame:SetValue(button.value)
                        if (onValueChanged) then
                            onValueChanged(button.value)
                        end
                    end
                    safeCall(applyChoice)
                end
                if (option.tooltip) then
                    info.tooltipTitle = option.text
                    info.tooltipText = option.tooltip
                    info.tooltipOnButton = 1
                end
                _G.UIDropDownMenu_AddButton(info)
            end
        end
        safeCall(buildItems)
    end)

    local btnName = globalName .. "Button"
    local arrowButton = _G[btnName] --[[@as Button?]]
    if (arrowButton) then
        local function openPicker()
            toggleMediaPicker(dropDown)
        end
        -- The modern pair (Forever/Retail) activates the template arrow from
        -- DropDownMenuButtonMixin:OnMouseDown; the classic family uses the XML
        -- OnClick. Replace exactly the handler this client installed and clear
        -- the other, or one click opens the stock menu and the custom picker.
        local stockMouseDown = (arrowButton.GetScript and arrowButton:GetScript("OnMouseDown")) --[[@as function?]]
        if (stockMouseDown) then
            arrowButton:SetScript("OnMouseDown", openPicker)
            arrowButton:SetScript("OnClick", nil)
        else
            arrowButton:SetScript("OnClick", openPicker)
            arrowButton:SetScript("OnMouseDown", nil)
        end
    end
    dropDown:SetScript("OnMouseDown", function()
        toggleMediaPicker(dropDown)
    end)

    ---@param self TacoTipOptionsDropdown
    ---@param newValues table[]?
    dropDown.SetValues = function(self, newValues)
        self.values = newValues or {}
    end

    ---@param self TacoTipOptionsDropdown
    ---@param value string|number|boolean|nil
    dropDown.SetValue = function(self, value)
        self.selectedValue = value
        _G.UIDropDownMenu_SetSelectedValue(self, value)
        for _, option in ipairs(self.values or values or {}) do
            if (option.value == value or option.text == value) then
                _G.UIDropDownMenu_SetText(self, option.selectedText or option.text or option.menuText or "")
                return
            end
        end
        local firstValue = (self.values or values or {})[1]
        _G.UIDropDownMenu_SetText(self,
            firstValue and (firstValue.selectedText or firstValue.text or firstValue.menuText) or "")
    end

    ---@param self TacoTipOptionsDropdown
    ---@param disabled boolean
    dropDown.SetDisabled = function(self, disabled)
        setDropDownEnabled(self, not disabled)
    end

    attachHoverTooltip(dropDown, label, description)
    attachHoverTooltip(dropDown.label, label, description)
    attachHoverTooltip(dropDown.description, label, description)

    return dropDown
end

---@param parent Frame
---@param globalName string?
---@param width number
---@param onCommit fun(value: number)
---@param tooltipTitle string?
---@param tooltipDescription string?
---@return EditBox
local function createOptionsEditBox(parent, globalName, width, onCommit, tooltipTitle, tooltipDescription)
    local editBox = CreateFrame("EditBox", globalName, parent, "InputBoxTemplate")
    editBox:SetAutoFocus(false)
    editBox:SetSize(width, 24)
    editBox:SetMaxLetters(8)
    ---@param self EditBox
    editBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        if (self.lastValue ~= nil) then
            self:SetText(tostring(self.lastValue))
        end
    end)
    ---@param self EditBox
    editBox:SetScript("OnEnterPressed", function(self)
        local value = tonumber(self:GetText())
        if (value ~= nil) then
            value = math.floor(value + (value < 0 and -0.5 or 0.5))
            self.lastValue = value
            onCommit(value)
        else
            self:SetText(tostring(self.lastValue or 0))
        end
        self:ClearFocus()
    end)
    ---@param self EditBox
    editBox:SetScript("OnEditFocusLost", function(self)
        local value = tonumber(self:GetText())
        if (value ~= nil) then
            value = math.floor(value + (value < 0 and -0.5 or 0.5))
            self.lastValue = value
            onCommit(value)
        else
            self:SetText(tostring(self.lastValue or 0))
        end
    end)
    ---@param self EditBox
    ---@param disabled boolean
    editBox.SetDisabled = function(self, disabled)
        if (disabled) then
            self:Disable()
        else
            self:Enable()
        end
    end
    attachHoverTooltip(editBox, tooltipTitle, tooltipDescription)
    return editBox
end

---@class TacoTipOptionsSlider : Slider
---@field _refreshing? boolean
---@field label FontString
---@field description? FontString
---@field valueText FontString
---@field low? FontString
---@field high? FontString
---@field SetDisabled? fun(self: TacoTipOptionsSlider, disabled: boolean)
---@field SetValueSilently? fun(self: TacoTipOptionsSlider, value: number)

---@param parent Frame
---@param globalName string?
---@param label string
---@param tooltipDescription string?
---@param onValueChanged fun(value: number)
---@param minValue number?
---@param maxValue number?
---@param step number?
---@return TacoTipOptionsSlider
local function createOptionsSlider(parent, globalName, label, tooltipDescription, onValueChanged, minValue, maxValue,
                                   step)
    globalName = globalName or nextModernWidgetName("Slider")

    local slider = CreateFrame("Slider", globalName, parent, "OptionsSliderTemplate") --[[@as TacoTipOptionsSlider]]
    minValue = minValue or MODERN_OPTION_SLIDER_MIN
    maxValue = maxValue or MODERN_OPTION_SLIDER_MAX
    step = step or MODERN_OPTION_SLIDER_STEP
    slider:SetMinMaxValues(minValue, maxValue)
    slider:SetValueStep(step)
    if (slider.SetObeyStepOnDrag) then
        slider:SetObeyStepOnDrag(true)
    end
    slider:SetWidth(180)
    slider:EnableMouseWheel(true)
    -- OptionsSliderTemplate provides Text/Low/High on every client we ship to,
    -- but a missing one would abort the whole page build (the caller is
    -- safeCall-wrapped, so the symptom is a silently blank options page that
    -- re-fails on every OnShow). Create fallbacks instead, matching what the
    -- checkbox builder at createOptionsCheckbox already does.
    local sname = slider:GetName()
    slider.label = _G[sname .. "Text"]
        or slider:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    slider.low = _G[sname .. "Low"]
        or slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    slider.high = _G[sname .. "High"]
        or slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    slider.label:SetText(label)
    slider.low:SetText(tostring(minValue))
    slider.high:SetText(tostring(maxValue))
    slider.valueText = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ---@param self TacoTipOptionsSlider
    ---@param value number
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + (value < 0 and -0.5 or 0.5))
        self.valueText:SetText(tostring(value))
        if (not self._refreshing) then
            onValueChanged(value)
        end
    end)
    ---@param self TacoTipOptionsSlider
    ---@param delta number
    slider:SetScript("OnMouseWheel", function(self, delta)
        if (not self:IsEnabled()) then
            return
        end
        local currentValue = self:GetValue()
        local stepValue = self:GetValueStep() or step or 1
        local nextValue = currentValue + (delta * stepValue)
        local minSliderValue, maxSliderValue = self:GetMinMaxValues()
        if (nextValue < minSliderValue) then
            nextValue = minSliderValue
        elseif (nextValue > maxSliderValue) then
            nextValue = maxSliderValue
        end
        self:SetValue(nextValue)
    end)
    ---@param self TacoTipOptionsSlider
    ---@param disabled boolean
    slider.SetDisabled = function(self, disabled)
        if (disabled) then
            self:Disable()
        else
            self:Enable()
        end
        setFontState(self.label, not disabled, "GameFontNormal")
        setFontState(self.valueText, not disabled, "GameFontHighlightSmall")
    end
    ---@param self TacoTipOptionsSlider
    ---@param value number
    slider.SetValueSilently = function(self, value)
        self._refreshing = true
        self:SetValue(value)
        self._refreshing = false
        self.valueText:SetText(tostring(value))
    end
    attachHoverTooltip(slider, label, tooltipDescription)
    attachHoverTooltip(slider.label, label, tooltipDescription)
    attachHoverTooltip(slider.valueText, label, tooltipDescription)
    return slider
end

---@param initialR number?
---@param initialG number?
---@param initialB number?
---@param onChanged fun(r: number, g: number, b: number)
local function openColorPicker(initialR, initialG, initialB, onChanged)
    local colorPickerFrame = _G.ColorPickerFrame
    if (not colorPickerFrame) then
        return
    end

    local originalR, originalG, originalB = initialR or 1, initialG or 1, initialB or 1
    local function applyCurrentColor()
        ---@type number, number, number
        local r, g, b = colorPickerFrame:GetColorRGB()
        onChanged(r, g, b)
    end

    local function cancelColor()
        onChanged(originalR, originalG, originalB)
    end

    if (colorPickerFrame.SetupColorPickerAndShow) then
        colorPickerFrame:SetupColorPickerAndShow({
            r = originalR,
            g = originalG,
            b = originalB,
            hasOpacity = false,
            swatchFunc = applyCurrentColor,
            cancelFunc = cancelColor
        })
        return
    end

    pcall(rawset, colorPickerFrame, "hasOpacity", false)
    pcall(rawset, colorPickerFrame, "opacity", 1)
    -- The Classic ColorPickerFrame.xml reads "swatchFunc", not "func"
    -- (Blizzard_FrameXML/Classic/ColorPickerFrame.xml:81-83). The previous
    -- rawsets used "func", so this fallback would have done nothing if it were
    -- ever reached. It is currently unreachable -- SetupColorPickerAndShow
    -- exists on all five clients, so the modern branch above always wins -- but
    -- it should be correct in case that changes.
    pcall(rawset, colorPickerFrame, "swatchFunc", applyCurrentColor)
    pcall(rawset, colorPickerFrame, "opacityFunc", nil)
    pcall(rawset, colorPickerFrame, "cancelFunc", cancelColor)
    colorPickerFrame:SetColorRGB(originalR, originalG, originalB)
    colorPickerFrame:Hide()
    colorPickerFrame:Show()
end

---@class TacoTipColorSwatchFrame : Frame
---@field description FontString
---@field swatch Texture
---@field swatchBorder Texture
---@field button Button & UIPanelButtonTemplate
---@field label FontString
---@field r number?
---@field g number?
---@field b number?
---@field SetColor? fun(self: TacoTipColorSwatchFrame, r?: number, g?: number, b?: number)
---@field SetDisabled? fun(self: TacoTipColorSwatchFrame, disabled: boolean)

---@param parent Frame
---@param globalName string?
---@param label string
---@param description string?
---@param onColorChanged fun(r: number, g: number, b: number)?
---@return TacoTipColorSwatchFrame
local function createColorSwatchControl(parent, globalName, label, description, onColorChanged)
    globalName = globalName or nextModernWidgetName("Color")

    local control = CreateFrame("Frame", globalName, parent) --[[@as TacoTipColorSwatchFrame]]
    control:SetSize(196, 72)

    control.label = control:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    control.label:SetPoint("TOPLEFT", control, "TOPLEFT", 0, 0)
    control.label:SetJustifyH("LEFT")
    control.label:SetText(label)

    control.button = CreateFrame("Button", nil, control, "UIPanelButtonTemplate")
    control.button:SetSize(102, 22)
    control.button:SetPoint("TOPLEFT", control.label, "BOTTOMLEFT", 0, -4)
    control.button:SetText(L["OPTIONS_PICK_COLOR"] or "Choose color")

    control.swatchBorder = control:CreateTexture(nil, "BORDER")
    control.swatchBorder:SetTexture("Interface\\Buttons\\WHITE8X8")
    control.swatchBorder:SetVertexColor(0, 0, 0, 1)
    control.swatchBorder:SetSize(26, 26)
    control.swatchBorder:SetPoint("LEFT", control.button, "RIGHT", 8, 0)

    control.swatch = control:CreateTexture(nil, "ARTWORK")
    control.swatch:SetTexture("Interface\\Buttons\\WHITE8X8")
    control.swatch:SetSize(20, 20)
    control.swatch:SetPoint("CENTER", control.swatchBorder, "CENTER", 0, 0)

    control.description = createWrappedText(control, "GameFontHighlightSmall", 196, description or "")
    control.description:SetPoint("TOPLEFT", control.button, "BOTTOMLEFT", 0, -4)

    ---@param self TacoTipColorSwatchFrame
    ---@param r number?
    ---@param g number?
    ---@param b number?
    control.SetColor = function(self, r, g, b)
        self.r, self.g, self.b = r or 1, g or 1, b or 1
        if (self.swatch.SetColorTexture) then
            self.swatch:SetColorTexture(self.r, self.g, self.b, 1)
        else
            self.swatch:SetVertexColor(self.r, self.g, self.b, 1)
        end
    end

    ---@param self TacoTipColorSwatchFrame
    ---@param disabled boolean
    control.SetDisabled = function(self, disabled)
        if (disabled) then
            self.button:Disable()
        else
            self.button:Enable()
        end
        setFontState(self.label, not disabled, "GameFontNormal")
        setFontState(self.description, not disabled, "GameFontHighlightSmall")
    end

    control.button:SetScript("OnClick", function()
        openColorPicker(control.r, control.g, control.b, function(r, g, b)
            control:SetColor(r, g, b)
            if (onColorChanged) then
                onColorChanged(r, g, b)
            end
        end)
    end)

    attachHoverTooltip(control.button, label, description)
    attachHoverTooltip(control.label, label, description)
    attachHoverTooltip(control.description, label, description)

    return control
end

---@param frame Frame
---@return ScrollFrame, Frame
local function createScrollPage(frame)
    local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -12)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 12)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetPoint("TOPLEFT")
    content:SetSize(1, 1)
    scrollFrame:SetScrollChild(content)
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnSizeChanged",
        ---@param self ScrollFrame
        ---@param width number
        function(self, width)
        content:SetWidth((width or self:GetWidth()) - 24)
    end)
    ---@param self ScrollFrame
    ---@param delta number
    local function onMouseWheel(self, delta)
        local stepValue = 32
        local nextOffset = self:GetVerticalScroll() - (delta * stepValue)
        local maxOffset = self:GetVerticalScrollRange() or 0
        if (nextOffset < 0) then
            nextOffset = 0
        elseif (nextOffset > maxOffset) then
            nextOffset = maxOffset
        end
        self:SetVerticalScroll(nextOffset)
    end
    scrollFrame:SetScript("OnMouseWheel", onMouseWheel)

    local function proxyWheel(...)
        ---@type number
local delta = select(2, ...)
        scrollFrame:GetScript("OnMouseWheel")(scrollFrame, delta)
    end

    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", proxyWheel)
    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", proxyWheel)

    return scrollFrame, content
end

---@param parent Frame
---@param startX number?
---@param startY number?
---@return table
local function createPageBuilder(parent, startX, startY)
    local builder = {
        parent = parent,
        x = startX or 16,
        y = startY or -16,
        maxBottom = 0
    }

    function builder:AddSpacing(amount)
        self.y = self.y - amount
    end

    ---@param frame Region
    ---@param height number
    ---@param offsetX number?
    function builder:AddAnchor(frame, height, offsetX)
        frame:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x + (offsetX or 0), self.y)
        self.y = self.y - height
        if (-self.y > self.maxBottom) then
            self.maxBottom = -self.y
        end
    end

    ---@param padding number?
    function builder:Finalize(padding)
        local usedBottom = math.max(self.maxBottom, -self.y)
        self.parent:SetHeight(usedBottom + (padding or 48))
    end

    return builder
end

---@param parent Frame
---@param control table
---@param topY number
---@param widthPadding number?
---@return number
local function layoutDropdownControl(parent, control, topY, widthPadding)
    control.label:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, topY)
    control:SetPoint("TOPLEFT", control.label, "BOTTOMLEFT", -16, -2)

    local consumedHeight = 46
    if (control.description) then
        control.description:SetPoint("TOPLEFT", control, "BOTTOMLEFT", 20, -2)
        consumedHeight = consumedHeight + control.description:GetStringHeight() + 8
    end

    return consumedHeight + (widthPadding or 8)
end

local modernAnchorOptions = {
    { value = "TOPLEFT",     text = L["OPTIONS_ANCHOR_TOPLEFT"] or "Top Left",         tooltip = L["OPTIONS_ANCHOR_TOPLEFT_DESC"] },
    { value = "TOPRIGHT",    text = L["OPTIONS_ANCHOR_TOPRIGHT"] or "Top Right",       tooltip = L["OPTIONS_ANCHOR_TOPRIGHT_DESC"] },
    { value = "BOTTOMLEFT",  text = L["OPTIONS_ANCHOR_BOTTOMLEFT"] or "Bottom Left",   tooltip = L["OPTIONS_ANCHOR_BOTTOMLEFT_DESC"] },
    { value = "BOTTOMRIGHT", text = L["OPTIONS_ANCHOR_BOTTOMRIGHT"] or "Bottom Right", tooltip = L["OPTIONS_ANCHOR_BOTTOMRIGHT_DESC"] },
    { value = "CENTER",      text = L["OPTIONS_ANCHOR_CENTER"] or "Center",            tooltip = L["OPTIONS_ANCHOR_CENTER_DESC"] }
}

local modernStyleOptions = {
    { value = 1, text = L["FULL"],         tooltip = L["Always FULL"] },
    { value = 2, text = L["COMPACT/FULL"], tooltip = L["Default COMPACT, hold SHIFT for FULL"] },
    { value = 3, text = L["COMPACT"],      tooltip = L["Always COMPACT"] },
    { value = 4, text = L["MINI/FULL"],    tooltip = L["Default MINI, hold SHIFT for FULL"] },
    { value = 5, text = L["MINI"],         tooltip = L["Always MINI"] }
}



local function refreshOverlayPositions()
    if (PersonalGearScore and PersonalGearScore.RefreshPosition) then PersonalGearScore:RefreshPosition() end
    if (PersonalGearScoreText and PersonalGearScoreText.RefreshPosition) then PersonalGearScoreText:RefreshPosition() end
    if (PersonalAvgItemLvl and PersonalAvgItemLvl.RefreshPosition) then PersonalAvgItemLvl:RefreshPosition() end
    if (PersonalAvgItemLvlText and PersonalAvgItemLvlText.RefreshPosition) then PersonalAvgItemLvlText:RefreshPosition() end
    if (InspectGearScore and InspectGearScore.RefreshPosition) then InspectGearScore:RefreshPosition() end
    if (InspectGearScoreText and InspectGearScoreText.RefreshPosition) then InspectGearScoreText:RefreshPosition() end
    if (InspectAvgItemLvl and InspectAvgItemLvl.RefreshPosition) then InspectAvgItemLvl:RefreshPosition() end
    if (InspectAvgItemLvlText and InspectAvgItemLvlText.RefreshPosition) then InspectAvgItemLvlText:RefreshPosition() end
    if (TT.RefreshCharacterFrame and PaperDollFrame and PaperDollFrame:IsShown()) then TT:RefreshCharacterFrame() end
    if (TT.RefreshInspectFrame and InspectFrame and InspectFrame:IsShown()) then TT:RefreshInspectFrame() end
end

local DISCORD_INVITE_URL = "https://discord.gg/JuVJBwXqv"
local CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/tacotip-gearscore"
local EXTRAS_URL = "https://www.curseforge.com/wow/addons/tacotip-extras"
local WHITE8X8 = "Interface\\Buttons\\WHITE8X8"
local LOGO_TEXTURE_PATH = "Interface\\AddOns\\" .. tostring(addOnName or "TacoTip") .. "\\logo.tga"

-- Enterprise dark theme palette (Obsidian Slate + Electric Lime Neon Green)
local DASH_THEME = {
    windowBg = { 0.082, 0.086, 0.094, 0.98 },
    headerBg = { 0.060, 0.064, 0.072, 1.00 },
    sidebarBg = { 0.068, 0.072, 0.080, 1.00 },
    cardBg = { 0.106, 0.112, 0.122, 0.96 },
    cardHoverBg = { 0.132, 0.150, 0.126, 0.98 },
    cardActiveBg = { 0.116, 0.168, 0.082, 0.98 },
    inputBg = { 0.052, 0.056, 0.062, 1.00 },
    borderSubtle = { 0.185, 0.196, 0.212, 1.00 },
    borderAccent = { 0.659, 1.000, 0.157, 1.00 },
    borderAccentDim = { 0.480, 0.780, 0.120, 0.85 },
    borderGold = { 1.000, 0.780, 0.120, 1.00 },
    borderEmerald = { 0.659, 1.000, 0.157, 1.00 },
    borderDiscord = { 0.380, 0.420, 0.460, 1.00 },
    borderAmber = { 0.920, 0.700, 0.140, 1.00 },
    borderCoral = { 0.906, 0.320, 0.240, 1.00 },
    gold = { 1.000, 0.780, 0.120 },
    emerald = { 0.659, 1.000, 0.157 },
    lime = { 0.659, 1.000, 0.157 },
    limeGlow = { 0.780, 1.000, 0.340, 1.00 },
    limeTrack = { 0.110, 0.165, 0.055, 0.95 },
    greenYellow = { 0.780, 0.900, 0.220 },
    cyan = { 0.750, 0.880, 0.250 },
    amber = { 0.920, 0.700, 0.140 },
    coral = { 0.906, 0.320, 0.240 },
    textPrimary = { 0.96, 0.97, 0.98 },
    textMuted = { 0.62, 0.65, 0.68 },
    textDisabled = { 0.40, 0.42, 0.44 },
}

---@class TacoTipFlatFrame : Frame
---@field _accentBar? Texture
---@field _flatBg? Texture
---@field _flatBorders? Texture[]
---@field status FontString
---@field def table?
---@field icon Texture
---@field SetFlatColors fun(self: TacoTipFlatFrame, nextBg?: table, nextBorder?: table)
---@field text FontString
---@field txt FontString
---@field _val TacoTipValue?
---@field _label string
---@field name FontString
---@field searchText? string
---@field SetChecked? fun(self: TacoTipFlatFrame, checked: boolean)
---@field GetChecked? fun(self: TacoTipFlatFrame): boolean
---@field SetDisabled? fun(self: TacoTipFlatFrame, disabled: boolean, reason?: string)
---@field SetStatusBadge? fun(self: TacoTipFlatFrame, badgeText?: string, descOverride?: string, tooltipOverride?: string)
---@field GetValue? fun(self: TacoTipFlatFrame): any
---@field SetValueSilently? fun(self: TacoTipFlatFrame, val: any)
---@field SetValue? fun(self: TacoTipFlatFrame, val: any)
---@field _grid? boolean
---@field _gridWidth? number
---@field _badge? FontString
---@field _pill? TacoTipFlatFrame
---@field _progressFill? StatusBar
---@field _valueEditBox? EditBox
---@field _track? Frame
---@field _tag? FontString
---@field _title? FontString
---@field _desc? FontString
---@field _renderRelease? fun(idx: integer)
---@field _refreshAutoToggle? fun()
---@field _verBtns? TacoTipFlatFrame[]
---@field _relIdx? integer
---@field _selectedVerIdx? fun(): integer
---@field tabId? string
---@field defaultY? number
---@field _layoutHeight? number
---@field _layoutGap? number
---@field _scrollChild? Frame
---@field _sectionHeader? Frame

---@class TacoTipFlatButton : Button
---@field SetFlatColors fun(self: TacoTipFlatButton, nextBg?: table, nextBorder?: table)
---@field txt FontString
---@field _choice table?

---@param frame Frame?
---@param bg number[]?
---@param border number[]?
local function paintFlatBox(frame, bg, border)
    if (not frame) then
        return
    end
    ---@cast frame TacoTipFlatFrame
    local px = (TT and TT.GetPixelSize) and TT:GetPixelSize(frame) or 1
    if (not frame._flatBg) then
        local tex = frame:CreateTexture(nil, "BACKGROUND")
        tex:SetTexture(WHITE8X8)
        tex:SetAllPoints(frame)
        if (TT and TT.SnapTextureToPixelGrid) then
            TT:SnapTextureToPixelGrid(tex)
        end
        frame._flatBg = tex
    end
    if (bg) then
        frame._flatBg:SetVertexColor(bg[1] or 0, bg[2] or 0, bg[3] or 0, bg[4] or 1)
    end
    if (border) then
        if (not frame._flatBorders) then
            local bTop = frame:CreateTexture(nil, "BORDER")
            bTop:SetTexture(WHITE8X8)
            bTop:SetHeight(px)
            bTop:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            bTop:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

            local bBot = frame:CreateTexture(nil, "BORDER")
            bBot:SetTexture(WHITE8X8)
            bBot:SetHeight(px)
            bBot:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
            bBot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

            local bLeft = frame:CreateTexture(nil, "BORDER")
            bLeft:SetTexture(WHITE8X8)
            bLeft:SetWidth(px)
            bLeft:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            bLeft:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)

            local bRight = frame:CreateTexture(nil, "BORDER")
            bRight:SetTexture(WHITE8X8)
            bRight:SetWidth(px)
            bRight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
            bRight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

            if (TT and TT.SnapTextureToPixelGrid) then
                TT:SnapTextureToPixelGrid(bTop)
                TT:SnapTextureToPixelGrid(bBot)
                TT:SnapTextureToPixelGrid(bLeft)
                TT:SnapTextureToPixelGrid(bRight)
            end

            frame._flatBorders = { bTop, bBot, bLeft, bRight }
        end
        local br, bgC, bb, ba = border[1] or 0.2, border[2] or 0.2, border[3] or 0.25, border[4] or 1
        for _, bTex in ipairs(frame._flatBorders) do
            bTex:SetVertexColor(br, bgC, bb, ba)
        end
    end
    ---@param self TacoTipFlatFrame
    ---@param nextBg number[]?
    ---@param nextBorder number[]?
    frame.SetFlatColors = function(self, nextBg, nextBorder)
        if (nextBg and self._flatBg) then
            self._flatBg:SetVertexColor(nextBg[1] or 0, nextBg[2] or 0, nextBg[3] or 0, nextBg[4] or 1)
        end
        if (nextBorder and self._flatBorders) then
            local r, g, b, a = nextBorder[1] or 0.2, nextBorder[2] or 0.2, nextBorder[3] or 0.25, nextBorder[4] or 1
            for _, bTex in ipairs(self._flatBorders) do
                bTex:SetVertexColor(r, g, b, a)
            end
        end
    end
end

-- Interactive Frame-based flat button. Using a Frame with OnMouseDown rather
-- than a Button on the Blizzard root canvas keeps the harness button-probe
-- walk untouched while providing crisp modern hover/click states in-game.
---@param styleValue integer?
local function syncExtrasTooltipStyle(styleValue)
    local syncFn = rawget(_G, "TacoTipExtrasSyncTooltipStyle") --[[@as function?]]
    if (type(syncFn) == "function") then
        pcall(syncFn, styleValue)
    end
end

---@param parent Frame
---@param width number
---@param height number
---@param labelText string
---@param variant string?
---@param onClick fun(self: TacoTipFlatFrame, button?: string)?
---@param tooltipTitle string?
---@param tooltipDesc string?
---@return TacoTipFlatFrame
local function createFlatActionCard(parent, width, height, labelText, variant, onClick, tooltipTitle, tooltipDesc)
    local card = CreateFrame("Frame", nil, parent) --[[@as TacoTipFlatFrame]]
    card:SetSize(width, height)
    card:EnableMouse(true)

    local normalBg, hoverBg, normalBorder, hoverBorder
    if (variant == "emerald" or variant == "lime") then
        normalBg = { 0.13, 0.24, 0.07, 0.96 }
        hoverBg = { 0.19, 0.34, 0.10, 1.00 }
        normalBorder = DASH_THEME.borderAccent
        hoverBorder = DASH_THEME.limeGlow
    elseif (variant == "gold") then
        normalBg = { 0.26, 0.20, 0.06, 0.96 }
        hoverBg = { 0.36, 0.28, 0.08, 1.00 }
        normalBorder = DASH_THEME.borderGold
        hoverBorder = { 1.00, 0.84, 0.32, 1.00 }
    elseif (variant == "discord") then
        normalBg = { 0.15, 0.17, 0.21, 0.96 }
        hoverBg = { 0.20, 0.23, 0.28, 1.00 }
        normalBorder = DASH_THEME.borderDiscord
        hoverBorder = { 0.60, 0.68, 0.78, 1.00 }
    elseif (variant == "danger") then
        normalBg = { 0.16, 0.11, 0.11, 0.96 }
        hoverBg = { 0.26, 0.14, 0.12, 1.00 }
        normalBorder = DASH_THEME.borderSubtle
        hoverBorder = DASH_THEME.borderAmber
    else
        normalBg = DASH_THEME.cardBg
        hoverBg = DASH_THEME.cardHoverBg
        normalBorder = DASH_THEME.borderSubtle
        hoverBorder = DASH_THEME.borderAccent
    end

    paintFlatBox(card, normalBg, normalBorder)

    local txt = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", card, "LEFT", 8, 0)
    txt:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    txt:SetJustifyH("CENTER")
    txt:SetText(labelText or "")
    card.text = txt

    card:SetScript("OnEnter", function(self)
        self:SetFlatColors(hoverBg, hoverBorder)
        if (tooltipDesc and tooltipDesc ~= "") then
            showHoverTooltip(self, tooltipTitle or labelText, tooltipDesc)
        end
    end)
    card:SetScript("OnLeave", function(self)
        self:SetFlatColors(normalBg, normalBorder)
        if (tooltipDesc and tooltipDesc ~= "") then
            GameTooltip:Hide()
        end
    end)
    card:SetScript("OnMouseDown", function(self)
        if (onClick) then
            safeCall(onClick, self)
        end
    end)

    return card
end

local function getClientFamilyDisplayLabel()
    if (not CI) then
        return "WoW"
    end
    local fam = tostring(CI.family or "")
    -- The inspector's own tokens (LibForeverInspector: classicEra / tbc /
    -- titanforge / forever / retail). The branch names (classic_era and
    -- friends) are never emitted, so matching them left TBC and Titanforge
    -- showing the raw token in the dashboard header.
    if (fam == "classicEra" or fam == "classic_era") then
        return "Classic Era (11509)"
    elseif (fam == "tbc" or fam == "classic_anniversary") then
        return "TBC Anniversary (20506)"
    elseif (fam == "titanforge" or fam == "classic_titan") then
        return "WotLK Titanforge (38002)"
    elseif (fam == "forever") then
        return "WoW Forever (16001)"
    elseif (fam == "retail" or fam == "live") then
        local iv = tonumber(CI.interfaceVersion) or 120105
        return string.format("Retail (%d)", iv)
    end
    return fam ~= "" and fam or "WoW"
end

local function buildRootPage()
    if (modernOptionsState.pages.rootBuilt) then
        return
    end

    paintFlatBox(optionsFrame, DASH_THEME.windowBg, DASH_THEME.borderSubtle)
    local _, panel = createScrollPage(optionsFrame)
    panel:SetHeight(720)
    local controls = modernOptionsState.controls

    -- Hero Banner Card (Logo + Version + 850k Milestone + Dashboard / Discord / Diag Launchers)
    local heroCard = CreateFrame("Frame", nil, panel)
    heroCard:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, 0)
    heroCard:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, 0)
    heroCard:SetHeight(92)
    paintFlatBox(heroCard, DASH_THEME.headerBg, DASH_THEME.borderGold)

    local logoIcon = heroCard:CreateTexture(nil, "ARTWORK")
    logoIcon:SetSize(36, 36)
    logoIcon:SetPoint("TOPLEFT", heroCard, "TOPLEFT", 12, -12)
    logoIcon:SetTexture(LOGO_TEXTURE_PATH)

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", heroCard, "TOPLEFT", 56, -12)
    title:SetText("|cffffffffTACO|cffffb81cT|cff7be046I|cff2ecc71P|r  |cffb4e634" ..
        addOnTitle .. " v" .. addOnVersion .. "|r")

    local description = createWrappedText(panel, "GameFontHighlightSmall", 520,
        "|cffffd1001,000,000+ Downloads Milestone!|r Thank you to our community! " ..
        (L["OPTIONS_ROOT_DESCRIPTION"] or L["TEXT_OPT_DESC"] or ""))
    description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

    local openDashCard = createFlatActionCard(heroCard, 195, 24,
        "|cffffd100Open TacoTip Dashboard (/tt)|r", "gold",
        function()
            if (TT and TT.ShowStandaloneDashboard) then
                TT:ShowStandaloneDashboard("general")
            end
        end,
        "TacoTip Settings Dashboard",
        "Open the full standalone TacoTip Settings window with instant search, visual presets, Raid Audit, Guild Roster, and live diagnostics.")
    openDashCard:SetPoint("BOTTOMLEFT", heroCard, "BOTTOMLEFT", 12, 10)

    local openDiscordCard = createFlatActionCard(heroCard, 210, 24,
        "|cffb4e634Discord:|r |cffffffffdiscord.gg/JuVJBwXqv|r", "discord",
        function()
            print("|cffb4e634TacoTip:|r Join the TacoTip Discord community: |cffffd100" .. DISCORD_INVITE_URL .. "|r")
            if (TT and TT.ShowStandaloneDashboard) then
                TT:ShowStandaloneDashboard("community")
            end
        end,
        "Join TacoTip Discord Community",
        "Click to open the copyable Discord invite link (" .. DISCORD_INVITE_URL .. ") and community hub.")
    openDiscordCard:SetPoint("LEFT", openDashCard, "RIGHT", 8, 0)

    local openDiagCard = createFlatActionCard(heroCard, 155, 24,
        "|cffb4e634Live Diagnostics|r", "emerald",
        function()
            if (TT and TT.ShowStandaloneDashboard) then
                TT:ShowStandaloneDashboard("diagnostics")
            elseif (TT and TT.PrintDiagnostics) then
                TT:PrintDiagnostics()
            end
        end,
        "System Diagnostics & Bug Report",
        "Inspect live addon health, unit range status, inspect cache metrics, and copy a diagnostic report.")
    openDiagCard:SetPoint("LEFT", openDiscordCard, "RIGHT", 8, 0)

    local quickActions = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    quickActions:SetPoint("TOPLEFT", heroCard, "BOTTOMLEFT", 2, -12)
    quickActions:SetText(L["OPTIONS_ROOT_QUICK_ACTIONS"] or "Quick Actions")

    local openMoverButton = createOptionsButton(panel, nil, L["OPTIONS_OPEN_TOOLTIP_MOVER"] or L["Mover"], 180, 24,
        function()
            showTooltipMover()
        end,
        L["OPTIONS_OPEN_TOOLTIP_MOVER_DESC"] or
        "Show the live tooltip mover so you can drag and save a custom tooltip position.")
    openMoverButton:SetPoint("TOPLEFT", quickActions, "BOTTOMLEFT", 0, -6)

    local resetButton = createOptionsButton(panel, nil, L["Reset configuration"], 180, 24, function()
            resetCfg()
            if (TT.RefreshOptionsUI) then
                TT:RefreshOptionsUI()
            end
        end,
        L["OPTIONS_RESET_CONFIGURATION_DESC"] or
        "Restore TacoTip settings to their defaults, including tooltip appearance and overlay positions.")
    resetButton:SetPoint("LEFT", openMoverButton, "RIGHT", 12, 0)

    local function getRootSummaryText()
        local tooltipMode = TacoTipConfig.anchor_mouse and
            (L["OPTIONS_STATUS_MOUSE_ANCHOR"] or "Tooltips are anchored to the mouse cursor.") or
            (TacoTipConfig.custom_pos and (L["OPTIONS_STATUS_CUSTOM_POSITION"] or "Tooltips use your saved custom position.") or (L["OPTIONS_STATUS_DEFAULT_POSITION"] or "Tooltips use Blizzard's default placement."))
        local localeSummary = getSavedLocaleOverride() and getLocaleDisplayName(getSavedLocaleOverride()) or
            string.format(L["OPTIONS_LANGUAGE_CLIENT_DEFAULT"] or "Client default (%s)",
                getLocaleDisplayName(GetLocale() or "enUS"))
        local lines = {
            "|cffb4e634TacoTip Dashboard:|r Type |cffffd100/tt|r or click the button above for the full standalone dashboard.",
            "|cffb4e634•|r " .. string.format(L["OPTIONS_STATUS_LANGUAGE"] or "Addon language: %s.", localeSummary) ..
            "  |cffb4e634•|r " .. tooltipMode,
            "|cffb4e634•|r Discord: |cffffd100" .. DISCORD_INVITE_URL .. "|r"
        }
        return table.concat(lines, "\n")
    end

    controls.rootStyleChoice = createOptionsDropdown(panel, nil, L["Tooltip Style"],
        L["OPTIONS_TOOLTIP_STYLE_DESC"] or
        "Choose how much detail TacoTip shows by default.",
        modernStyleOptions,
        ---@param value integer
        function(value)
            TacoTipConfig.tip_style = value
            syncExtrasTooltipStyle(value)
            if (TT and TT.RefreshOpenUnitTooltip) then
                TT:RefreshOpenUnitTooltip()
            end
            if (TT and TT.RefreshOptionsUI) then
                TT:RefreshOptionsUI()
            end
        end)
    controls.rootStyleChoice.label:SetPoint("TOPLEFT", openMoverButton, "BOTTOMLEFT", 0, -14)
    controls.rootStyleChoice:SetPoint("TOPLEFT", controls.rootStyleChoice.label, "BOTTOMLEFT", -16, -2)
    if (controls.rootStyleChoice.description) then
        controls.rootStyleChoice.description:ClearAllPoints()
        controls.rootStyleChoice.description:SetPoint("TOPLEFT", controls.rootStyleChoice, "BOTTOMLEFT", 20, -2)
    end

    local styleBottom = controls.rootStyleChoice.description or controls.rootStyleChoice

    -- Core Tooltip Settings Section
    local coreHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    coreHeader:SetPoint("TOPLEFT", styleBottom, "BOTTOMLEFT", controls.rootStyleChoice.description and -20 or 0, -12)
    coreHeader:SetText(L["OPTIONS_SECTION_UNIT_TOOLTIPS"] or "Unit tooltip content")

    controls.rootShowGsPlayer = createOptionsCheckbox(panel, nil,
        L["OPTIONS_SHOW_PLAYER_GS"] or "Show Player GearScore",
        L["OPTIONS_SHOW_PLAYER_GS_DESC"] or "Adds GearScore to player tooltips.",
        function(_, value)
            TacoTipConfig.show_gs_player = value
            modernGetConfig()
        end)
    controls.rootShowGsPlayer:SetPoint("TOPLEFT", coreHeader, "BOTTOMLEFT", -2, -6)

    controls.rootShowAvgIlvl = createOptionsCheckbox(panel, nil,
        L["OPTIONS_CHARACTER_ILVL_LABEL"] or "Show Average Item Level",
        L["OPTIONS_CHARACTER_ILVL_DESC"] or "Show average item level on tooltips and frames.",
        function(_, value)
            TacoTipConfig.show_avg_ilvl = value
            refreshOverlayPositions()
            modernGetConfig()
        end)
    controls.rootShowAvgIlvl:SetPoint("TOPLEFT", controls.rootShowGsPlayer, "BOTTOMLEFT", 0, -6)

    controls.rootShowTalents = createOptionsCheckbox(panel, nil,
        L["Talents"] or "Show Talents & Spec",
        L["Show talents and specialization in tooltips"],
        function(_, value)
            TacoTipConfig.show_talents = value
            modernGetConfig()
        end)
    controls.rootShowTalents:SetPoint("TOPLEFT", controls.rootShowAvgIlvl, "BOTTOMLEFT", 0, -6)

    controls.rootColorClass = createOptionsCheckbox(panel, nil,
        L["Class Color"] or "Class Color Names",
        L["Color class names in tooltips"],
        function(_, value)
            TacoTipConfig.color_class = value
            modernGetConfig()
        end)
    controls.rootColorClass:SetPoint("TOPLEFT", controls.rootShowTalents, "BOTTOMLEFT", 0, -6)

    controls.rootShowGuildName = createOptionsCheckbox(panel, nil,
        L["Guild Name"] or "Show Guild Name",
        L["Show guild name in tooltips"],
        function(_, value)
            TacoTipConfig.show_guild_name = value
            modernGetConfig()
        end)
    controls.rootShowGuildName:SetPoint("TOPLEFT", coreHeader, "BOTTOMLEFT", 310, -6)

    controls.rootShowHpBar = createOptionsCheckbox(panel, nil,
        L["Health Bar"] or "Show Health Bar",
        L["Show unit's health bar under tooltip"],
        function(_, value)
            TacoTipConfig.show_hp_bar = value
            modernGetConfig()
        end)
    controls.rootShowHpBar:SetPoint("TOPLEFT", controls.rootShowGuildName, "BOTTOMLEFT", 0, -6)

    controls.rootShowPowerBar = createOptionsCheckbox(panel, nil,
        L["Power Bar"] or "Show Power Bar",
        L["Show unit's power bar under tooltip"],
        function(_, value)
            TacoTipConfig.show_power_bar = value
            if (GameTooltip and GameTooltip:IsShown() and TT.ApplyTooltipAppearance
                    and type(GameTooltip.GetUnit) == "function") then
                local ok, _, unit = pcall(GameTooltip.GetUnit, GameTooltip)
                if (ok and unit) then
                    TT:ApplyTooltipAppearance(GameTooltip, unit)
                end
            end
            modernGetConfig()
        end)
    controls.rootShowPowerBar:SetPoint("TOPLEFT", controls.rootShowHpBar, "BOTTOMLEFT", 0, -6)

    controls.rootLanguage = createOptionsDropdown(panel, nil, L["OPTIONS_LANGUAGE_LABEL"] or "Addon language",
        L["OPTIONS_LANGUAGE_DESC"] or
        "Use your game client's locale by default, or choose another supported TacoTip locale. Reload the UI after changing this setting.",
        buildLocaleDropdownChoices(),
        ---@param value string
        function(value)
            if (value == CLIENT_DEFAULT_LOCALE_VALUE) then
                TacoTipConfig.locale_override = nil
            else
                TacoTipConfig.locale_override = value
            end
            print("|cff59f0dcTacoTip:|r " ..
                (L["OPTIONS_LANGUAGE_RELOAD_HINT"] or "Language preference saved. Reload the UI to apply it."))
            if (TT.RefreshOptionsUI) then
                TT:RefreshOptionsUI()
            end
        end)
    controls.rootLanguage.label:SetPoint("TOPLEFT", controls.rootColorClass, "BOTTOMLEFT", 2, -12)
    controls.rootLanguage:SetPoint("TOPLEFT", controls.rootLanguage.label, "BOTTOMLEFT", -16, -2)
    if (controls.rootLanguage.description) then
        controls.rootLanguage.description:ClearAllPoints()
        controls.rootLanguage.description:SetPoint("TOPLEFT", controls.rootLanguage, "BOTTOMLEFT", 20, -2)
    end

    local behaviorHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    local langBottom = controls.rootLanguage.description or controls.rootLanguage
    behaviorHeader:SetPoint("TOPLEFT", langBottom, "BOTTOMLEFT", controls.rootLanguage.description and -20 or 0, -12)
    behaviorHeader:SetText(L["OPTIONS_ROOT_BEHAVIOR_HEADER"] or "Behavior & client settings")

    controls.rootHideInCombat = createOptionsCheckbox(panel, nil,
        L["OPTIONS_HIDE_IN_COMBAT_LABEL"] or "Hide tooltips in combat",
        L["OPTIONS_HIDE_IN_COMBAT_DESC"] or
        "Hide unit tooltips while you are engaged in combat. Optionally hold a modifier key below to still show them.",
        function(_, value)
            TacoTipConfig.hide_in_combat = value
            if (controls.rootCombatModifier and controls.rootCombatModifier.SetDisabled) then
                controls.rootCombatModifier:SetDisabled(not value)
            end
            modernGetConfig()
        end)
    controls.rootHideInCombat:SetPoint("TOPLEFT", behaviorHeader, "BOTTOMLEFT", -2, -6)

    controls.rootUberTips = createOptionsCheckbox(panel, nil, L["Enhanced Tooltips"], L["TEXT_OPT_UBERTIPS"],
        function(_, value)
            SetCVar("UberTooltips", value and "1" or "0")
            modernGetConfig()
        end)
    controls.rootUberTips:SetPoint("TOPLEFT", behaviorHeader, "BOTTOMLEFT", 310, -6)

    controls.rootChatClassColors = createOptionsCheckbox(panel, nil, L["Chat Class Colors"],
        L["Color names by class in chat windows"], function(_, value)
            SetCVar("chatClassColorOverride", value and "0" or "1")
            modernGetConfig()
        end)
    controls.rootChatClassColors:SetPoint("TOPLEFT", controls.rootHideInCombat, "BOTTOMLEFT", 0, -6)

    controls.rootShowAchievementPoints = createOptionsCheckbox(panel, nil, L["Show Achievement Points"],
        L["OPTIONS_ACHIEVEMENT_DESC"] or "Display player's total achievement points.",
        function(_, value)
            TacoTipConfig.show_achievement_points = value
            modernGetConfig()
        end)
    controls.rootShowAchievementPoints:SetPoint("TOPLEFT", controls.rootUberTips, "BOTTOMLEFT", 0, -6)

    controls.rootCombatModifier = createOptionsDropdown(panel, nil,
        "Still Show Hidden Tips with Modifier",
        "Choose a modifier key (Shift, Ctrl, or Alt) to temporarily show unit tooltips while in combat.",
        {
            { value = "NONE",  text = "None" },
            { value = "SHIFT", text = "Shift" },
            { value = "CTRL",  text = "Ctrl" },
            { value = "ALT",   text = "Alt" },
        },
        ---@param value string
        function(value)
            TacoTipConfig.combat_modifier = value
            modernGetConfig()
        end)
    controls.rootCombatModifier.label:SetPoint("TOPLEFT", controls.rootChatClassColors, "BOTTOMLEFT", 2, -10)
    controls.rootCombatModifier:SetPoint("TOPLEFT", controls.rootCombatModifier.label, "BOTTOMLEFT", -16, -2)
    if (controls.rootCombatModifier.description) then
        controls.rootCombatModifier.description:ClearAllPoints()
        controls.rootCombatModifier.description:SetPoint("TOPLEFT", controls.rootCombatModifier, "BOTTOMLEFT", 20, -2)
    end

    modernOptionsState.rootSummary = createWrappedText(panel, "GameFontHighlightSmall", 620, getRootSummaryText())
    modernOptionsState.rootSummary:SetPoint("TOPLEFT",
        controls.rootCombatModifier.description or controls.rootCombatModifier, "BOTTOMLEFT", -2, -10)

    optionsFrame.Refresh = function()
        modernOptionsState.rootSummary:SetText(getRootSummaryText())
        controls.rootLanguage:SetValues(buildLocaleDropdownChoices())
        controls.rootLanguage:SetValue(getSavedLocaleOverride() or CLIENT_DEFAULT_LOCALE_VALUE)
        controls.rootStyleChoice:SetValue(TacoTipConfig.tip_style or 2)
        if (controls.rootShowGsPlayer) then controls.rootShowGsPlayer:SetChecked(TacoTipConfig.show_gs_player) end
        if (controls.rootShowAvgIlvl) then controls.rootShowAvgIlvl:SetChecked(TacoTipConfig.show_avg_ilvl) end
        if (controls.rootShowTalents) then controls.rootShowTalents:SetChecked(TacoTipConfig.show_talents) end
        if (controls.rootColorClass) then controls.rootColorClass:SetChecked(TacoTipConfig.color_class) end
        if (controls.rootShowGuildName) then controls.rootShowGuildName:SetChecked(TacoTipConfig.show_guild_name) end
        if (controls.rootShowHpBar) then controls.rootShowHpBar:SetChecked(TacoTipConfig.show_hp_bar) end
        if (controls.rootShowPowerBar) then controls.rootShowPowerBar:SetChecked(TacoTipConfig.show_power_bar) end
        controls.rootHideInCombat:SetChecked(TacoTipConfig.hide_in_combat)
        if (controls.rootCombatModifier) then
            controls.rootCombatModifier:SetValue(TacoTipConfig.combat_modifier or "NONE")
            if (controls.rootCombatModifier.SetDisabled) then
                controls.rootCombatModifier:SetDisabled(not TacoTipConfig.hide_in_combat)
            end
        end
        controls.rootUberTips:SetChecked(GetCVar("UberTooltips") == "1")
        controls.rootChatClassColors:SetChecked(GetCVar("chatClassColorOverride") == "0")
        -- Achievements are Retail-only for now. WotLK Titanforge and WoW
        -- Forever also expose the APIs, but the operator wants the row there
        -- kept off until that is settled.
        local hasAchievements = CI and CI.IsRetail and CI:IsRetail() and true or false
        if (hasAchievements) then
            controls.rootShowAchievementPoints:SetChecked(TacoTipConfig.show_achievement_points)
            controls.rootShowAchievementPoints:SetDisabled(false)
        else
            controls.rootShowAchievementPoints:SetChecked(false)
            controls.rootShowAchievementPoints:SetDisabled(true)
        end
    end

    modernOptionsState.pages.rootBuilt = true
end

local function buildTooltipsPage()
    if (modernOptionsState.pages.tooltipsBuilt) then
        return
    end

    local panel = optionsPages.tooltips
    local scrollFrame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -12)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -30, 12)
    scrollFrame:EnableMouseWheel(true)
    ---@param self ScrollFrame
    ---@param delta number
    local function onMouseWheel(self, delta)
        local stepValue = 32
        local nextOffset = self:GetVerticalScroll() - (delta * stepValue)
        local maxOffset = self:GetVerticalScrollRange() or 0
        if (nextOffset < 0) then
            nextOffset = 0
        elseif (nextOffset > maxOffset) then
            nextOffset = maxOffset
        end
        self:SetVerticalScroll(nextOffset)
    end
    scrollFrame:SetScript("OnMouseWheel", onMouseWheel)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetPoint("TOPLEFT")
    content:SetSize(1, 1)
    scrollFrame:SetScrollChild(content)
    scrollFrame:SetScript("OnSizeChanged", function(self, width)
        content:SetWidth((width or self:GetWidth()) - 24)
    end)

    local function proxyTooltipsWheel(...)
        ---@type number
local delta = select(2, ...)
        scrollFrame:GetScript("OnMouseWheel")(scrollFrame, delta)
    end

    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", proxyTooltipsWheel)
    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", proxyTooltipsWheel)

    local builder = createPageBuilder(content, 16, -16)
    local header, headerDesc = createSectionHeader(content, L["OPTIONS_PAGE_TOOLTIPS"] or "Tooltips",
        L["OPTIONS_TOOLTIPS_PAGE_DESC"] or "Tune the information TacoTip adds to player and item tooltips.", 560)
    builder:AddAnchor(header, 24)
    if (headerDesc) then
        builder:AddAnchor(headerDesc, headerDesc:GetStringHeight() + 10)
    end

    local controls = modernOptionsState.controls

    local function updateControlDependencies()
        local hasGuildName = TacoTipConfig.show_guild_name
        if (controls.showGuildRanks) then
            controls.showGuildRanks:SetDisabled(not hasGuildName)
        end
        if (controls.guildRankStyleChoice) then
            controls.guildRankStyleChoice:SetDisabled(not (hasGuildName and TacoTipConfig.show_guild_rank))
        end

        local hasGSItems = TacoTipConfig.show_gs_items
        if (controls.hunterScoreItems) then
            controls.hunterScoreItems:SetDisabled(not hasGSItems)
        end

        local hasPortrait = TacoTipConfig.tooltip_portrait
        if (controls.tooltipPortraitScale) then
            controls.tooltipPortraitScale:SetDisabled(not hasPortrait)
        end
        if (controls.tooltipPortrait3D) then
            controls.tooltipPortrait3D:SetDisabled(not hasPortrait)
        end
        if (controls.tooltipPortraitInvertSide) then
            controls.tooltipPortraitInvertSide:SetDisabled(not hasPortrait)
        end
        if (controls.tooltipPortraitZoom) then
            controls.tooltipPortraitZoom:SetDisabled(not (hasPortrait and TacoTipConfig.tooltip_portrait_3d))
        end

        local hasClassIcon = TacoTipConfig.show_class_icon
        if (controls.classIconSize) then
            controls.classIconSize:SetDisabled(not hasClassIcon)
        end
    end

    -- ========================================================================
    -- Section 1: Scaling, Presets & General Layout
    -- ========================================================================
    controls.tooltipScale = createOptionsSlider(content, nil,
        "Global tooltip scale",
        "Scale the entire tooltip (GameTooltip, compare tooltips, and item tooltips). Default is 100%.",
        function(value)
            TacoTipConfig.tooltip_scale = math.floor(value + 0.5) / 100
            if (TT.ApplyTooltipScale) then
                TT:ApplyTooltipScale()
            end
        end, 50, 200, 5)
    controls.tooltipScale:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.tooltipScale.valueText:SetPoint("LEFT", controls.tooltipScale, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    controls.tooltipPortraitScale = createOptionsSlider(content, nil,
        L["OPTIONS_TOOLTIP_PORTRAIT_SCALE"] or "Portrait scale",
        L["OPTIONS_TOOLTIP_PORTRAIT_SCALE_DESC"] or
        "Scale the portrait shown next to unit tooltips. Default is 100%.",
        function(value)
            TacoTipConfig.tooltip_portrait_scale = math.floor(value + 0.5) / 100
            if (TT.ApplyTooltipScale) then
                TT:ApplyTooltipScale()
            end
        end, 50, 200, 5)
    controls.tooltipPortraitScale:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.tooltipPortraitScale.valueText:SetPoint("LEFT", controls.tooltipPortraitScale, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    controls.styleChoice = createOptionsDropdown(content, nil, L["Tooltip Style"],
        L["OPTIONS_TOOLTIP_STYLE_DESC"] or "Choose how much detail TacoTip shows by default.",
        modernStyleOptions,
        ---@param value integer
        function(value)
            TacoTipConfig.tip_style = value
            syncExtrasTooltipStyle(value)
            if (TT and TT.RefreshOpenUnitTooltip) then
                TT:RefreshOpenUnitTooltip()
            end
        end)
    builder.y = builder.y - layoutDropdownControl(content, controls.styleChoice, builder.y, 12)

    controls.tooltipFontChoice = createOptionsDropdown(content, nil, L["OPTIONS_TOOLTIP_FONT"] or "Tooltip font",
        L["OPTIONS_TOOLTIP_FONT_DESC"] or
        "Choose the font used by tooltip text. SharedMedia fonts are included automatically when available.",
        TT:GetTooltipFontChoices(),
        ---@param value string
        function(value)
            TacoTipConfig.tooltip_font = value
            modernGetConfig()
        end)
    controls.tooltipFontChoice.isFontPicker = true
    builder.y = builder.y - layoutDropdownControl(content, controls.tooltipFontChoice, builder.y, 12)

    controls.tooltipFontSize = createOptionsSlider(content, nil, L["OPTIONS_TOOLTIP_FONT_SIZE"] or "Tooltip text size",
        L["OPTIONS_TOOLTIP_FONT_SIZE_DESC"] or
        "Change the size of the tooltip text without affecting the rest of the UI.",
        function(value)
            TacoTipConfig.tooltip_font_size = value
        end, 8, 20, 1)
    controls.tooltipFontSize:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.tooltipFontSize.valueText:SetPoint("LEFT", controls.tooltipFontSize, "RIGHT", 8, 0)

    controls.tooltipMaxWidth = createOptionsSlider(content, nil, L["OPTIONS_TOOLTIP_MAX_WIDTH"] or "Tooltip max width",
        L["OPTIONS_TOOLTIP_MAX_WIDTH_DESC"] or
        "Set a maximum width for the tooltip to prevent it from becoming too wide with long names. Set to 0 for no limit.",
        function(value)
            TacoTipConfig.tooltip_max_width = value
        end, 0, 500, 10)
    controls.tooltipMaxWidth:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    controls.tooltipMaxWidth.valueText:SetPoint("LEFT", controls.tooltipMaxWidth, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    controls.showSeparators = createOptionsCheckbox(content, nil,
        L["OPTIONS_SHOW_SEPARATORS"] or "Show section separators",
        L["OPTIONS_SHOW_SEPARATORS_DESC"] or
        "Add thin horizontal lines between logical sections of the tooltip for visual clarity.",
        function(_, value)
            TacoTipConfig.show_separators = value
        end)
    controls.showSeparators:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showMinimap = createOptionsCheckbox(content, nil,
        "Show minimap button",
        "Display a TacoTip minimap button via LibDBIcon for quick access to settings and diagnostics.",
        function(_, value)
            TacoTipConfig.show_minimap = value
            if (TT and TT.SetMinimapIconShown) then
                TT:SetMinimapIconShown(value)
            end
        end)
    controls.showMinimap:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 36

    -- ========================================================================
    -- Section 2: Player & Unit Content
    -- ========================================================================
    local unitHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    unitHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    unitHeader:SetText(L["OPTIONS_SECTION_UNIT_TOOLTIPS"] or "Unit tooltip content")
    builder.y = builder.y - 24

    controls.useClassColors = createOptionsCheckbox(content, nil, L["Class Color"], L["Color class names in tooltips"],
        function(_, value)
            TacoTipConfig.color_class = value
        end)
    controls.useClassColors:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.shamanBlue = createOptionsCheckbox(content, nil, L["OPTIONS_SHAMAN_BLUE"] or "Shaman Blue",
        L["OPTIONS_SHAMAN_BLUE_DESC"] or "Use blue instead of pink for Shaman class color.",
        function(_, value)
            TacoTipConfig.shaman_blue = value
        end)
    controls.shamanBlue:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    if (not (CI and CI.IsClassic and CI:IsClassic())) then
        controls.shamanBlue:Hide()
    end
    builder.y = builder.y - 30

    controls.showTitles = createOptionsCheckbox(content, nil, L["Title"], L["Show player's title in tooltips"],
        function(_, value)
            TacoTipConfig.show_titles = value
        end)
    controls.showTitles:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showGuildNames = createOptionsCheckbox(content, nil, L["Guild Name"], L["Show guild name in tooltips"],
        function(_, value)
            TacoTipConfig.show_guild_name = value
            updateControlDependencies()
            modernGetConfig()
        end)
    controls.showGuildNames:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.showGuildRanks = createOptionsCheckbox(content, nil, L["Guild Rank"], L["Show guild rank in tooltips"],
        function(_, value)
            TacoTipConfig.show_guild_rank = value
            updateControlDependencies()
            modernGetConfig()
        end)
    controls.showGuildRanks:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showRealm = createOptionsCheckbox(content, nil, L["OPTIONS_SHOW_REALM"] or "Show realm",
        L["OPTIONS_SHOW_REALM_DESC"] or "Show the realm name for players from other servers (cross-realm).",
        function(_, value)
            TacoTipConfig.show_realm = value
        end)
    controls.showRealm:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.guildRankStyleChoice = createOptionsDropdown(content, nil, L["Style"],
        L["OPTIONS_GUILD_STYLE_DESC"] or
        "Choose how TacoTip formats guild rank when both guild name and guild rank are shown.", {
            { value = 1, text = string.format(L["OPTIONS_GUILD_STYLE_ONE"] or L["FORMAT_GUILD_RANK_1"], L["Guild"], L["Rank"]) },
            { value = 2, text = L["OPTIONS_GUILD_STYLE_TWO"] or string.format("<%s> (%s)", L["Guild"], L["Rank"]) }
        },
        ---@param value integer
        function(value)
            TacoTipConfig.guild_rank_alt_style = (value == 2)
        end)
    builder.y = builder.y - layoutDropdownControl(content, controls.guildRankStyleChoice, builder.y, 8)

    controls.showTalents = createOptionsCheckbox(content, nil, L["Talents"],
        L["Show talents and specialization in tooltips"],
        function(_, value)
            TacoTipConfig.show_talents = value
        end)
    controls.showTalents:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showTarget = createOptionsCheckbox(content, nil, L["Target"], L["Show unit's target in tooltips"],
        function(_, value)
            TacoTipConfig.show_target = value
        end)
    controls.showTarget:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.gearScorePlayer = createOptionsCheckbox(content, nil, L["OPTIONS_SHOW_PLAYER_GS"] or "Show player GearScore",
        L["OPTIONS_SHOW_PLAYER_GS_DESC"] or
        "Adds GearScore to player tooltips. Wide and mini layouts also show average item level on that line.",
        function(_, value)
            TacoTipConfig.show_gs_player = value
        end)
    controls.gearScorePlayer:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showIlvlInline = createOptionsCheckbox(content, nil, L["OPTIONS_SHOW_ILVL_INLINE"] or "iLvl on name line",
        L["OPTIONS_SHOW_ILVL_INLINE_DESC"] or
        "Show average item level next to the player's name instead of on a separate line.",
        function(_, value)
            TacoTipConfig.show_ilvl_inline = value
        end)
    controls.showIlvlInline:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.pawnScorePlayer = createOptionsCheckbox(content, nil, L["OPTIONS_SHOW_PLAYER_PAWN"] or "Show Pawn scores",
        L["OPTIONS_SHOW_PLAYER_PAWN_DESC"] or
        "Adds Pawn scores for inspected players when Pawn is installed. This may add extra item-cache work.",
        function(_, value)
            TacoTipConfig.show_pawn_player = value
        end)
    controls.pawnScorePlayer:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showRoleIcon = createOptionsCheckbox(content, nil, L["OPTIONS_SHOW_ROLE_ICON"] or "Show group role icon",
        L["OPTIONS_SHOW_ROLE_ICON_DESC"] or
        "Show Tank/Healer/DPS role icons on the name line for party and raid members.",
        function(_, value)
            TacoTipConfig.show_role_icon = value
        end)
    controls.showRoleIcon:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.showTeam = createOptionsCheckbox(content, nil, L["Faction Icon"],
        L["Show player's faction icon (Horde/Alliance) in tooltips"],
        function(_, value)
            TacoTipConfig.show_team = value
        end)
    controls.showTeam:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showPVPIcon = createOptionsCheckbox(content, nil, L["PVP Icon"],
        L["Show player's pvp flag status as icon instead of text"],
        function(_, value)
            TacoTipConfig.show_pvp_icon = value
        end)
    controls.showPVPIcon:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.showHonorRank = createOptionsCheckbox(content, nil, L["OPTIONS_SHOW_HONOR_RANK"] or "Show honor rank",
        L["OPTIONS_SHOW_HONOR_RANK_DESC"] or "Show the player's PvP rank title (Knight, Centurion, etc.) on the tooltip.",
        function(_, value)
            TacoTipConfig.show_honor_rank = value
        end)
    controls.showHonorRank:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showClassIcon = createOptionsCheckbox(content, nil, L["Class Icon"] or "Class Icon",
        "Show class icon badge at the top-right corner of player tooltips.",
        function(_, value)
            TacoTipConfig.show_class_icon = value
            updateControlDependencies()
        end)
    controls.showClassIcon:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.classIconSize = createOptionsSlider(content, nil, "Class icon size",
        "Size of the class icon badge shown at the top-right corner of player tooltips.",
        function(value)
            TacoTipConfig.class_icon_size = value
        end, 8, 32, 1)
    controls.classIconSize:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    controls.classIconSize.valueText:SetPoint("LEFT", controls.classIconSize, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    -- ========================================================================
    -- Section 3: Tooltip Status & Power Bars
    -- ========================================================================
    local barHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    barHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    barHeader:SetText(L["OPTIONS_SECTION_BAR_MEDIA"] or "Tooltip bars")
    builder.y = builder.y - 24

    controls.showHealthBar = createOptionsCheckbox(content, nil, L["Health Bar"],
        L["Show unit's health bar under tooltip"],
        function(_, value)
            TacoTipConfig.show_hp_bar = value
        end)
    controls.showHealthBar:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.showPowerBar = createOptionsCheckbox(content, nil, L["Power Bar"],
        L["Show unit's power bar under tooltip"],
        function(_, value)
            TacoTipConfig.show_power_bar = value
            if (GameTooltip and GameTooltip:IsShown() and TT.ApplyTooltipAppearance
                    and type(GameTooltip.GetUnit) == "function") then
                local ok, _, unit = pcall(GameTooltip.GetUnit, GameTooltip)
                if (ok and unit) then
                    TT:ApplyTooltipAppearance(GameTooltip, unit)
                end
            end
        end)
    controls.showPowerBar:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 32

    controls.tooltipBarTextureChoice = createOptionsDropdown(content, nil,
        L["OPTIONS_STATUSBAR_TEXTURE"] or "Health & power bar texture",
        L["OPTIONS_STATUSBAR_TEXTURE_DESC"] or
        "Use one texture for both the health bar and the power bar. The dropdown previews each texture as a bar instead of an icon.",
        TT:GetTooltipStatusBarTextureChoices(),
        ---@param value string
        function(value)
            TacoTipConfig.tooltip_bar_texture = value
            modernGetConfig()
        end)
    controls.tooltipBarTextureChoice.isTexturePicker = true
    builder.y = builder.y - layoutDropdownControl(content, controls.tooltipBarTextureChoice, builder.y, 14)

    -- ========================================================================
    -- Section 4: Unit Portrait (2D / 3D)
    -- ========================================================================
    local portraitTextHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    portraitTextHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    portraitTextHeader:SetText(L["OPTIONS_SECTION_TEXT_AND_PORTRAIT"] or "Character portrait")
    builder.y = builder.y - 24

    controls.tooltipPortrait = createOptionsCheckbox(content, nil, L["OPTIONS_TOOLTIP_PORTRAIT"] or "Show unit portrait",
        L["OPTIONS_TOOLTIP_PORTRAIT_DESC"] or "Show a small portrait texture next to player and NPC unit tooltips.",
        function(_, value)
            TacoTipConfig.tooltip_portrait = value
            updateControlDependencies()
            modernGetConfig()
        end)
    controls.tooltipPortrait:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    builder.y = builder.y - 30

    controls.tooltipPortrait3D = createOptionsCheckbox(content, nil,
        L["OPTIONS_TOOLTIP_PORTRAIT_3D"] or "Show 3D portrait",
        L["OPTIONS_TOOLTIP_PORTRAIT_3D_DESC"] or "Use a live 3D model instead of a 2D portrait texture.",
        function(_, value)
            TacoTipConfig.tooltip_portrait_3d = value
            updateControlDependencies()
            modernGetConfig()
        end)
    controls.tooltipPortrait3D:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.tooltipPortraitInvertSide = createOptionsCheckbox(content, nil,
        L["OPTIONS_TOOLTIP_PORTRAIT_INVERT_SIDE"] or "Invert portrait side",
        L["OPTIONS_TOOLTIP_PORTRAIT_INVERT_SIDE_DESC"] or "Swap the portrait to the opposite side of the tooltip.",
        function(_, value)
            TacoTipConfig.tooltip_portrait_invert_side = value
            modernGetConfig()
        end)
    controls.tooltipPortraitInvertSide:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 34

    controls.tooltipPortraitZoom = createOptionsSlider(content, nil, L["OPTIONS_PORTRAIT_ZOOM"] or "Portrait zoom",
        L["OPTIONS_PORTRAIT_ZOOM_DESC"] or
        "Controls how close the 3D portrait model appears. Higher values zoom in on the character's face.",
        function(value)
            TacoTipConfig.tooltip_portrait_zoom = value / 100
        end, 30, 100, 5)
    controls.tooltipPortraitZoom:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.tooltipPortraitZoom.valueText:SetPoint("LEFT", controls.tooltipPortraitZoom, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    -- ========================================================================
    -- Section 5: Item Tooltip Data
    -- ========================================================================
    local itemHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    itemHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    itemHeader:SetText(L["OPTIONS_SECTION_ITEM_TOOLTIPS"] or "Item tooltip data")
    builder.y = builder.y - 24

    controls.showItemLevel = createOptionsCheckbox(content, nil, L["Show Item Level"],
        L["Display item level in the tooltip for certain items."],
        function(_, value) TacoTipConfig.show_item_level = value end)
    controls.showItemLevel:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.gearScoreItems = createOptionsCheckbox(content, nil, L["Show Item GearScore"],
        L["Show GearScore in item tooltips"],
        function(_, value)
            TacoTipConfig.show_gs_items = value
            updateControlDependencies()
            modernGetConfig()
        end)
    controls.gearScoreItems:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 30

    controls.hunterScoreItems = createOptionsCheckbox(content, nil, L["HunterScore"],
        L["OPTIONS_HUNTERSCORE_DESC"] or
        "Always show HunterScore when item GearScore is enabled. Without this, TacoTip still shows it for Hunters, when inspecting a Hunter, or while a modifier key is held.",
        function(_, value) TacoTipConfig.show_gs_items_hs = value end)
    controls.hunterScoreItems:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 36

    -- ========================================================================
    -- Section 6: Backdrop & Border Styling
    -- ========================================================================
    local visualHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    visualHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    visualHeader:SetText(L["OPTIONS_SECTION_VISUAL_STYLE"] or "Backdrop & border styling")
    builder.y = builder.y - 24

    controls.classColoredBorderToggle = createOptionsCheckbox(content, nil,
        L["OPTIONS_BORDER_CLASS_COLOR"] or "Use class-colored border",
        L["OPTIONS_BORDER_CLASS_COLOR_DESC"] or
        "Tint the tooltip border with the player's class color when the tooltip is showing a player unit.",
        function(_, value)
            TacoTipConfig.tooltip_border_use_class = value
        end)
    controls.classColoredBorderToggle:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.tooltipBackgroundUseClass = createOptionsCheckbox(content, nil,
        L["OPTIONS_BACKGROUND_CLASS_COLOR"] or "Use class-colored background tint",
        L["OPTIONS_BACKGROUND_CLASS_COLOR_DESC"] or
        "Adds a subtle class-colored tint behind player tooltips. Use the alpha slider to keep it understated.",
        function(_, value)
            TacoTipConfig.tooltip_background_use_class = value
        end)
    controls.tooltipBackgroundUseClass:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 34

    controls.itemQualityBorderToggle = createOptionsCheckbox(content, nil,
        "Item Quality Border Color",
        "Color item tooltip borders by item rarity (green, blue, purple, etc.).",
        function(_, value)
            TacoTipConfig.tooltip_border_item_quality = value
        end)
    controls.itemQualityBorderToggle:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    builder.y = builder.y - 34

    controls.tooltipBorderColor = createColorSwatchControl(content, nil,
        L["OPTIONS_TOOLTIP_BORDER_COLOR"] or "Border color",
        L["OPTIONS_TOOLTIP_BORDER_COLOR_DESC"] or
        "Pick the base tooltip border color. If class-colored borders are enabled, that class tint overrides this on player tooltips.",
        function(r, g, b)
            TacoTipConfig.tooltip_border_color_r = r
            TacoTipConfig.tooltip_border_color_g = g
            TacoTipConfig.tooltip_border_color_b = b
        end)
    controls.tooltipBorderColor:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)

    controls.tooltipBackgroundColor = createColorSwatchControl(content, nil,
        L["OPTIONS_TOOLTIP_BACKGROUND_COLOR"] or "Background color",
        L["OPTIONS_TOOLTIP_BACKGROUND_COLOR_DESC"] or
        "Pick the base tooltip background color. If class-colored backgrounds are enabled, that class tint overrides this on player tooltips.",
        function(r, g, b)
            TacoTipConfig.tooltip_background_color_r = r
            TacoTipConfig.tooltip_background_color_g = g
            TacoTipConfig.tooltip_background_color_b = b
        end)
    controls.tooltipBackgroundColor:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    builder.y = builder.y - 116

    controls.tooltipBorderEdgeSize = createOptionsSlider(content, nil,
        L["OPTIONS_TOOLTIP_BORDER_THICKNESS"] or "Border thickness",
        L["OPTIONS_TOOLTIP_BORDER_THICKNESS_DESC"] or
        "Control how thick the tooltip border appears. Higher values create a wider, more prominent border edge. Default is 12px.",
        function(value)
            TacoTipConfig.tooltip_border_edge_size = value
        end, 4, 48, 1)
    controls.tooltipBorderEdgeSize:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.tooltipBorderEdgeSize.valueText:SetPoint("LEFT", controls.tooltipBorderEdgeSize, "RIGHT", 8, 0)

    controls.tooltipBorderAlpha = createOptionsSlider(content, nil, L["OPTIONS_BORDER_ALPHA"] or "Border alpha",
        L["OPTIONS_BORDER_ALPHA_DESC"] or
        "Adjust how strong the tooltip border tint appears. Lower values keep class coloring subtle.",
        function(value)
            TacoTipConfig.tooltip_border_alpha = value / 100
        end, 0, 100, 1)
    controls.tooltipBorderAlpha:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    controls.tooltipBorderAlpha.valueText:SetPoint("LEFT", controls.tooltipBorderAlpha, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    controls.tooltipBackgroundAlpha = createOptionsSlider(content, nil,
        L["OPTIONS_BACKGROUND_ALPHA"] or "Background alpha",
        L["OPTIONS_BACKGROUND_ALPHA_DESC"] or
        "Adjust how strong the tooltip background tint appears. Lower values keep the tooltip readable.",
        function(value)
            TacoTipConfig.tooltip_background_alpha = value / 100
        end, 0, 100, 1)
    controls.tooltipBackgroundAlpha:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.tooltipBackgroundAlpha.valueText:SetPoint("LEFT", controls.tooltipBackgroundAlpha, "RIGHT", 8, 0)

    controls.tooltipBorderInset = createOptionsSlider(content, nil,
        "Border / Backdrop inset",
        "Shift the tooltip border and backdrop outward (negative) or inward (positive) relative to tooltip text (-16 to +16 px; default 0 px).",
        function(value)
            TacoTipConfig.tooltip_border_inset = value
        end, -16, 16, 1)
    controls.tooltipBorderInset:SetPoint("TOPLEFT", content, "TOPLEFT", 260, builder.y)
    controls.tooltipBorderInset.valueText:SetPoint("LEFT", controls.tooltipBorderInset, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    controls.tooltipBorderTextureChoice = createOptionsDropdown(content, nil,
        L["OPTIONS_TOOLTIP_BORDER_TEXTURE"] or "Tooltip border texture",
        L["OPTIONS_TOOLTIP_BORDER_TEXTURE_DESC"] or
        "Choose the tooltip border texture. SharedMedia border packs are picked up automatically and Blizzard tooltip border remains the fallback.",
        TT:GetTooltipBorderChoices(),
        ---@param value string
        function(value)
            TacoTipConfig.tooltip_border_texture = value
            modernGetConfig()
        end)
    controls.tooltipBorderTextureChoice.isTexturePicker = true
    builder.y = builder.y - layoutDropdownControl(content, controls.tooltipBorderTextureChoice, builder.y, 10)

    controls.tooltipBackgroundTextureChoice = createOptionsDropdown(content, nil,
        L["OPTIONS_TOOLTIP_BACKGROUND_TEXTURE"] or "Tooltip background texture",
        L["OPTIONS_TOOLTIP_BACKGROUND_TEXTURE_DESC"] or
        "Choose the tooltip background texture. SharedMedia background packs are picked up automatically and Blizzard tooltip texture remains the fallback.",
        TT:GetTooltipBackgroundChoices(),
        ---@param value string
        function(value)
            TacoTipConfig.tooltip_background_texture = value
            modernGetConfig()
        end)
    controls.tooltipBackgroundTextureChoice.isTexturePicker = true
    builder.y = builder.y - layoutDropdownControl(content, controls.tooltipBackgroundTextureChoice, builder.y, 10)

    controls.tooltipBackgroundTileSizeChoice = createOptionsDropdown(content, nil,
        "Background fill mode",
        "Stretch smooth textures or tile repeating patterns at a chosen pixel size.",
        {
            { value = 0,   text = "Stretch" },
            { value = 16,  text = "Tile (16 px)" },
            { value = 32,  text = "Tile (32 px)" },
            { value = 64,  text = "Tile (64 px)" },
            { value = 128, text = "Tile (128 px)" },
        },
        ---@param value integer
        function(value)
            TacoTipConfig.tooltip_background_tile_size = value
            modernGetConfig()
        end)
    builder.y = builder.y - layoutDropdownControl(content, controls.tooltipBackgroundTileSizeChoice, builder.y, 14)

    builder:Finalize(64)

    panel:SetScript("OnHide", function()
        if (pickerFrame) then
            pickerFrame:Hide()
        end
    end)

    panel.Refresh = function()
        controls.tooltipFontChoice:SetValues(TT:GetTooltipFontChoices())
        controls.tooltipBarTextureChoice:SetValues(TT:GetTooltipStatusBarTextureChoices())
        controls.tooltipBackgroundTextureChoice:SetValues(TT:GetTooltipBackgroundChoices())
        controls.tooltipBorderTextureChoice:SetValues(TT:GetTooltipBorderChoices())
        controls.styleChoice:SetValue(TacoTipConfig.tip_style)
        controls.useClassColors:SetChecked(TacoTipConfig.color_class)
        if (controls.shamanBlue) then
            controls.shamanBlue:SetChecked(TacoTipConfig.shaman_blue ~= false)
        end
        controls.showTitles:SetChecked(TacoTipConfig.show_titles)
        controls.showGuildNames:SetChecked(TacoTipConfig.show_guild_name)
        controls.showGuildRanks:SetChecked(TacoTipConfig.show_guild_rank)
        controls.guildRankStyleChoice:SetValue(TacoTipConfig.guild_rank_alt_style and 2 or 1)
        controls.showTalents:SetChecked(TacoTipConfig.show_talents)
        controls.showTarget:SetChecked(TacoTipConfig.show_target)
        controls.gearScorePlayer:SetChecked(TacoTipConfig.show_gs_player)
        controls.pawnScorePlayer:SetChecked(TacoTipConfig.show_pawn_player)
        controls.pawnScorePlayer:SetDisabled(not isPawnLoaded)
        controls.pawnScorePlayer.label:SetText(isPawnLoaded and (L["OPTIONS_SHOW_PLAYER_PAWN"] or "Show Pawn scores") or
            ((L["OPTIONS_SHOW_PLAYER_PAWN"] or "Show Pawn scores") .. " (" .. L["requires Pawn"] .. ")"))
        controls.showTeam:SetChecked(TacoTipConfig.show_team)
        controls.showClassIcon:SetChecked(TacoTipConfig.show_class_icon)
        controls.classColoredBorderToggle:SetChecked(TacoTipConfig.tooltip_border_use_class)
        if (controls.itemQualityBorderToggle) then
            controls.itemQualityBorderToggle:SetChecked(TacoTipConfig.tooltip_border_item_quality ~= false)
        end
        controls.showPVPIcon:SetChecked(TacoTipConfig.show_pvp_icon)
        controls.showHealthBar:SetChecked(TacoTipConfig.show_hp_bar)
        controls.showPowerBar:SetChecked(TacoTipConfig.show_power_bar)
        controls.showItemLevel:SetChecked(TacoTipConfig.show_item_level)
        controls.gearScoreItems:SetChecked(TacoTipConfig.show_gs_items)
        controls.hunterScoreItems:SetChecked(TacoTipConfig.show_gs_items_hs)
        controls.tooltipBackgroundUseClass:SetChecked(TacoTipConfig.tooltip_background_use_class)
        controls.tooltipBorderColor:SetColor(TacoTipConfig.tooltip_border_color_r or 1,
            TacoTipConfig.tooltip_border_color_g or 1, TacoTipConfig.tooltip_border_color_b or 1)
        controls.tooltipBackgroundColor:SetColor(TacoTipConfig.tooltip_background_color_r or 0,
            TacoTipConfig.tooltip_background_color_g or 0, TacoTipConfig.tooltip_background_color_b or 0)
        controls.tooltipBorderAlpha:SetValueSilently(math.floor((TacoTipConfig.tooltip_border_alpha or 1) * 100 + 0.5))

        local resolvedBorder = TT.GetResolvedTooltipBorder and TT:GetResolvedTooltipBorder()
        local isBorderless = (resolvedBorder == "")
        local declaredEdgeSize = TT.GetDeclaredTooltipBorderEdgeSize
            and TT:GetDeclaredTooltipBorderEdgeSize()
        controls.tooltipBorderEdgeSize:SetValueSilently(
            declaredEdgeSize or TacoTipConfig.tooltip_border_edge_size
            or DEFAULTS.tooltip_border_edge_size)
        if (controls.tooltipBorderEdgeSize.SetDisabled) then
            controls.tooltipBorderEdgeSize:SetDisabled(isBorderless or declaredEdgeSize ~= nil)
        end
        if (controls.tooltipBorderAlpha.SetDisabled) then
            controls.tooltipBorderAlpha:SetDisabled(isBorderless)
        end
        controls.tooltipBackgroundAlpha:SetValueSilently(math.floor((TacoTipConfig.tooltip_background_alpha or 0.85) *
            100 + 0.5))
        controls.tooltipBorderInset:SetValueSilently(TacoTipConfig.tooltip_border_inset or
            DEFAULTS.tooltip_border_inset or 0)
        controls.tooltipBackgroundTextureChoice:SetValue(TT:GetResolvedTooltipBackground())
        controls.tooltipBackgroundTileSizeChoice:SetValue(
            TacoTipConfig.tooltip_background_tile_size ~= nil and TacoTipConfig.tooltip_background_tile_size or 16)
        controls.tooltipBorderTextureChoice:SetValue(resolvedBorder)
        controls.tooltipScale:SetValueSilently(math.floor((TacoTipConfig.tooltip_scale or 1) * 100 + 0.5))
        controls.tooltipPortrait:SetChecked(TacoTipConfig.tooltip_portrait)
        controls.tooltipPortraitScale:SetValueSilently(math.floor((TacoTipConfig.tooltip_portrait_scale or 1) * 100 + 0.5))
        controls.tooltipPortrait3D:SetChecked(TacoTipConfig.tooltip_portrait_3d)
        controls.tooltipPortraitInvertSide:SetChecked(TacoTipConfig.tooltip_portrait_invert_side)
        controls.tooltipPortraitZoom:SetValueSilently(math.floor((TacoTipConfig.tooltip_portrait_zoom or 0.7) * 100 + 0.5))
        controls.classIconSize:SetValueSilently(TacoTipConfig.class_icon_size or 20)
        controls.tooltipFontChoice:SetValue(TT:GetResolvedTooltipFont())
        controls.tooltipFontSize:SetValueSilently(TacoTipConfig.tooltip_font_size or 12)
        controls.tooltipBarTextureChoice:SetValue(TT:GetResolvedTooltipStatusBarTexture())
        controls.showHonorRank:SetChecked(TacoTipConfig.show_honor_rank)
        controls.showRoleIcon:SetChecked(TacoTipConfig.show_role_icon)
        controls.showRealm:SetChecked(TacoTipConfig.show_realm)
        controls.showIlvlInline:SetChecked(TacoTipConfig.show_ilvl_inline)
        controls.showSeparators:SetChecked(TacoTipConfig.show_separators)
        controls.showMinimap:SetChecked(TacoTipConfig.show_minimap ~= false)
        controls.tooltipMaxWidth:SetValueSilently(TacoTipConfig.tooltip_max_width or 0)

        updateControlDependencies()
    end

    modernOptionsState.pages.tooltipsBuilt = true
end

---@param key string
---@param value number
---@param silent boolean?
local function setOffsetValue(key, value, silent)
    -- Clamp keyboard-entered offsets so a typo cannot push an overlay
    -- permanently offscreen (sliders are bounded by their range; these
    -- edit boxes previously stored any integer verbatim).
    value = math.floor(value + (value < 0 and -0.5 or 0.5))
    if (value < MODERN_OPTION_SLIDER_MIN) then
        value = MODERN_OPTION_SLIDER_MIN
    elseif (value > MODERN_OPTION_SLIDER_MAX) then
        value = MODERN_OPTION_SLIDER_MAX
    end
    TacoTipConfig[key] = value

    local editBox = modernOptionsState.offsetEditors[key]
    if (editBox) then
        editBox.lastValue = value
        editBox:SetText(tostring(value))
    end

    local slider = modernOptionsState.offsetSliders[key]
    if (slider) then
        slider:SetValueSilently(value)
    end

    -- `silent` is for the bulk refresh in the Character/Inspect page Refresh,
    -- which writes all eight offsets. Repositioning inside each of those made one
    -- refresh cost 8 x (8 RefreshPosition + a GearScore recompute), and the
    -- movers that call RefreshOptionsUI are parented to the paper doll -- so the
    -- IsShown guards passed exactly when the player was dragging one.
    -- `silent` is for the bulk refresh in the Character/Inspect page Refresh,
    -- which writes all eight offsets. Repositioning inside each of those made one
    -- refresh cost 8 x (8 RefreshPosition + a GearScore recompute), and the
    -- movers that call RefreshOptionsUI are parented to the paper doll -- so the
    -- IsShown guards passed exactly when the player was dragging one.
    if (not silent) then
        refreshOverlayPositions()
    end
end

---@param key string
---@param enabled boolean
local function setOffsetControlEnabled(key, enabled)
    local editBox = modernOptionsState.offsetEditors[key]
    local slider = modernOptionsState.offsetSliders[key]
    if (editBox and editBox.SetDisabled) then editBox:SetDisabled(not enabled) end
    if (slider and slider.SetDisabled) then slider:SetDisabled(not enabled) end
end

local function buildPositioningPage()
    if (modernOptionsState.pages.positioningBuilt) then
        return
    end

    local panel = optionsPages.positioning
    local _, content = createScrollPage(panel)
    local builder = createPageBuilder(content, 16, -16)
    local controls = modernOptionsState.controls

    local header, headerDesc = createSectionHeader(content, L["OPTIONS_PAGE_POSITIONING"] or "Positioning",
        L["OPTIONS_POSITIONING_PAGE_DESC"] or
        "Choose how TacoTip places the main tooltip and how its mover workflow behaves.", 520)
    builder:AddAnchor(header, 24)
    if (headerDesc) then builder:AddAnchor(headerDesc, headerDesc:GetStringHeight() + 8) end

    local modeHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    modeHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    modeHeader:SetText(L["OPTIONS_SECTION_TOOLTIP_POSITION"] or "Tooltip position mode")
    builder.y = builder.y - 24

    controls.customPosition = createOptionsCheckbox(content, "TacoTipOptCheckBoxCustomPosition",
        L["Custom Tooltip Position"],
        L["OPTIONS_CUSTOM_POSITION_DESC"] or "Save and reuse a custom on-screen tooltip location.", function(_, value)
            local anchor = TacoTipConfig.custom_anchor or "TOPLEFT"
            TacoTipConfig.custom_pos = value and (TacoTipConfig.custom_pos or { anchor, anchor, 0, 0 }) or nil
            if (value) then
                TacoTipConfig.anchor_mouse = false
                if (TT and TT.SyncMouseAnchorUpdate) then TT.SyncMouseAnchorUpdate() end
                if (TacoTip_CustomPosEnable) then TacoTip_CustomPosEnable(false) end
            else
                local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
                if (dragBtn) then dragBtn:_Disable(true) end
            end
            if (TT.SyncTooltipMover) then TT:SyncTooltipMover() end
            modernGetConfig()
        end)
    controls.customPosition:SetPoint("TOPLEFT", content, "TOPLEFT", 14, builder.y)

    controls.anchorMouse = createOptionsCheckbox(content, "TacoTipOptCheckBoxAnchorMouse", L["Anchor to Mouse"],
        L["Anchor tooltips to mouse cursor"], function(_, value)
            TacoTipConfig.anchor_mouse = value
            if (value) then
                TacoTipConfig.custom_pos = nil
                TacoTipConfig.anchor_mouse_world = false
                local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
                if (dragBtn) then dragBtn:_Disable(true) end
            else
                TacoTipConfig.anchor_mouse_world = false
            end
            if (TT and TT.SyncMouseAnchorUpdate) then TT.SyncMouseAnchorUpdate() end
            modernGetConfig()
        end)
    controls.anchorMouse:SetPoint("TOPLEFT", content, "TOPLEFT", 274, builder.y)
    builder.y = builder.y - 30

    controls.anchorMouseWorld = createOptionsCheckbox(content, "TacoTipOptCheckBoxAnchorMouseWorld",
        L["Only in WorldFrame"], L["Anchor to mouse only in WorldFrame\nSkips raid / party frames"], function(_, value)
            TacoTipConfig.anchor_mouse_world = value
        end)
    controls.anchorMouseWorld:SetPoint("TOPLEFT", content, "TOPLEFT", 14, builder.y)

    controls.anchorMouseSpells = createOptionsCheckbox(content, nil, L["Anchor Spells to Mouse"],
        L["OPTIONS_ANCHOR_MOUSE_SPELLS_DESC"] or
        "Anchor spell and action-button tooltips to the mouse cursor instead of the saved tooltip position.",
        function(_, value)
            TacoTipConfig.anchor_mouse_spells = value
        end)
    controls.anchorMouseSpells:SetPoint("TOPLEFT", content, "TOPLEFT", 274, builder.y)
    builder.y = builder.y - 38

    controls.customAnchor = createOptionsDropdown(content, nil,
        L["OPTIONS_CUSTOM_ANCHOR_LABEL"] or "Custom tooltip anchor",
        L["OPTIONS_CUSTOM_ANCHOR_DESC"] or
        "Choose which point of the saved tooltip position acts as the attachment anchor.", modernAnchorOptions,
        ---@param value string
        function(value)
            TacoTipConfig.custom_anchor = value
            if (TT.SyncTooltipMover) then TT:SyncTooltipMover() end
            local dragBtn = TacoTipDragButton --[[@as TacoTipDragButtonFrame?]]
            if (dragBtn and dragBtn.IsShown and dragBtn:IsShown()) then
                dragBtn:ShowExample()
            end
        end)
    controls.customAnchor.label:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.customAnchor:SetPoint("TOPLEFT", controls.customAnchor.label, "BOTTOMLEFT", -16, -2)
    if (controls.customAnchor.description) then
        controls.customAnchor.description:SetPoint("TOPLEFT", controls.customAnchor, "BOTTOMLEFT", 20, -2)
    end

    controls.moverBtn = createOptionsButton(content, "TacoTipOptButtonMover",
        L["OPTIONS_OPEN_TOOLTIP_MOVER"] or L["Mover"], 180, 22, function()
            showTooltipMover()
        end,
        L["OPTIONS_OPEN_TOOLTIP_MOVER_DESC"] or
        "Show the live tooltip mover so you can drag and save a custom tooltip position.")
    controls.moverBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 274, builder.y - 4)
    builder.y = builder.y - 78

    controls.tooltipStrata = createOptionsDropdown(content, nil,
        "Tooltip strata",
        "Keep tooltips above raised action bars when dragging spells (Tooltip = topmost).",
        {
            { value = "TOOLTIP", text = "Tooltip (Topmost - Default)" },
            { value = "FULLSCREEN_DIALOG", text = "Fullscreen Dialog" },
            { value = "FULLSCREEN", text = "Fullscreen" },
            { value = "DIALOG", text = "Dialog" },
            { value = "HIGH", text = "High" },
            { value = "DEFAULT", text = "Blizzard Default (No Override)" },
        },
        ---@param value string
        function(value)
            TacoTipConfig.tooltip_strata = value
            if (TT.ApplyTooltipStrata) then TT:ApplyTooltipStrata(GameTooltip) end
        end)
    controls.tooltipStrata.label:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    controls.tooltipStrata:SetPoint("TOPLEFT", controls.tooltipStrata.label, "BOTTOMLEFT", -16, -2)
    if (controls.tooltipStrata.description) then
        controls.tooltipStrata.description:SetPoint("TOPLEFT", controls.tooltipStrata, "BOTTOMLEFT", 20, -2)
    end
    builder.y = builder.y - 72

    local behaviorHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    behaviorHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 16, builder.y)
    behaviorHeader:SetText(L["OPTIONS_SECTION_TOOLTIP_BEHAVIOR"] or "Tooltip behavior")
    builder.y = builder.y - 24

    controls.instantFade = createOptionsCheckbox(content, nil, L["Instant Fade"], L["Fade out unit tooltips instantly"],
        function(_, value)
            TacoTipConfig.instant_fade = value
            updateInstantFadeState(value)
        end)
    controls.instantFade:SetPoint("TOPLEFT", content, "TOPLEFT", 14, builder.y)
    builder.y = builder.y - 38

    controls.tooltipDelay = createOptionsSlider(content, nil, L["OPTIONS_TOOLTIP_DELAY"] or "Tooltip delay (ms)",
        L["OPTIONS_TOOLTIP_DELAY_DESC"] or
        "Add a short delay before the tooltip appears to prevent flicker when quickly moving the mouse. 0 = no delay.",
        function(value)
            TacoTipConfig.tooltip_delay = value / 1000
        end, 0, 1000, 50)
    controls.tooltipDelay:SetPoint("TOPLEFT", content, "TOPLEFT", 4, builder.y)
    controls.tooltipDelay.valueText:SetPoint("LEFT", controls.tooltipDelay, "RIGHT", 8, 0)
    builder.y = builder.y - 56

    builder:Finalize(64)

    panel.Refresh = function()
        local hasCustomPos = TacoTipConfig.custom_pos and true or false
        controls.customPosition:SetChecked(hasCustomPos)
        controls.anchorMouse:SetChecked(TacoTipConfig.anchor_mouse)
        controls.anchorMouseWorld:SetChecked(TacoTipConfig.anchor_mouse_world)
        controls.anchorMouseSpells:SetChecked(TacoTipConfig.anchor_mouse_spells)
        controls.instantFade:SetChecked(TacoTipConfig.instant_fade)
        controls.customAnchor:SetValue(TacoTipConfig.custom_anchor or "TOPLEFT")
        if (controls.tooltipStrata) then
            controls.tooltipStrata:SetValue(TacoTipConfig.tooltip_strata or "TOOLTIP")
        end
        controls.customPosition:SetDisabled(TacoTipConfig.anchor_mouse)
        controls.anchorMouse:SetDisabled(hasCustomPos)
        controls.anchorMouseWorld:SetDisabled(not TacoTipConfig.anchor_mouse)
        controls.customAnchor:SetDisabled(not hasCustomPos)
        setButtonEnabled(controls.moverBtn, true)
        controls.tooltipDelay:SetValueSilently(math.floor((TacoTipConfig.tooltip_delay or 0) * 1000 + 0.5))
    end

    -- NOTE: no panel:SetScript("OnShow") here — the load-tail safeCall
    -- wrappers own the OnShow slot and already call panel:Refresh().
    -- Assigning here would replace them after first build (F6 fix).

    modernOptionsState.pages.positioningBuilt = true
end

---@param parent Frame
---@param builder table
---@param titleText string
---@param keyX string
---@param keyY string
---@return table
local function createOffsetControlRow(parent, builder, titleText, keyX, keyY)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, builder.y)
    label:SetText(titleText)

    local xLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    xLabel:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -8)
    xLabel:SetText("X")

    local xEdit = createOptionsEditBox(parent, nil, 52, function(value) setOffsetValue(keyX, value) end,
        tostring(titleText) .. " X", L["OPTIONS_OFFSET_EDIT_DESC"] or "Type a precise pixel offset and press Enter to apply it.")
    xEdit:SetPoint("LEFT", xLabel, "RIGHT", 10, 0)
    modernOptionsState.offsetEditors[keyX] = xEdit

    local xSlider = createOptionsSlider(parent, nil, titleText .. " X",
        L["OPTIONS_OFFSET_SLIDER_DESC"] or "Drag to fine-tune this offset. The numeric field stays synchronized.",
        function(value) setOffsetValue(keyX, value) end)
    xSlider.label:SetText("")
    xSlider:SetPoint("TOPLEFT", xEdit, "TOPRIGHT", 18, 0)
    xSlider.valueText:SetPoint("LEFT", xSlider, "RIGHT", 8, 0)
    modernOptionsState.offsetSliders[keyX] = xSlider

    local yLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    yLabel:SetPoint("TOPLEFT", xLabel, "BOTTOMLEFT", 0, -30)
    yLabel:SetText("Y")

    local yEdit = createOptionsEditBox(parent, nil, 52, function(value) setOffsetValue(keyY, value) end,
        titleText .. " Y", L["OPTIONS_OFFSET_EDIT_DESC"] or "Type a precise pixel offset and press Enter to apply it.")
    yEdit:SetPoint("LEFT", yLabel, "RIGHT", 10, 0)
    modernOptionsState.offsetEditors[keyY] = yEdit

    local ySlider = createOptionsSlider(parent, nil, titleText .. " Y",
        L["OPTIONS_OFFSET_SLIDER_DESC"] or "Drag to fine-tune this offset. The numeric field stays synchronized.",
        function(value) setOffsetValue(keyY, value) end)
    ySlider.label:SetText("")
    ySlider:SetPoint("TOPLEFT", yEdit, "TOPRIGHT", 18, 0)
    ySlider.valueText:SetPoint("LEFT", ySlider, "RIGHT", 8, 0)
    modernOptionsState.offsetSliders[keyY] = ySlider

    builder.y = builder.y - 118

    return {
        label = label,
        xLabel = xLabel,
        yLabel = yLabel,
        xEdit = xEdit,
        yEdit = yEdit,
        xSlider = xSlider,
        ySlider = ySlider,
        keys = { keyX, keyY }
    }
end

local function buildCharacterInspectPage()
    if (modernOptionsState.pages.characterInspectBuilt) then
        return
    end

    local panel = optionsPages.characterInspect
    local _, content = createScrollPage(panel)
    local builder = createPageBuilder(content, 16, -16)
    local controls = modernOptionsState.controls

    local header, headerDesc = createSectionHeader(content, L["OPTIONS_PAGE_CHARACTER_INSPECT"] or "Character & Inspect",
        L["OPTIONS_CHARACTER_PAGE_DESC"] or
        "Control the character-frame and inspect-frame overlay labels, plus their precise offsets.", 520)
    builder:AddAnchor(header, 24)
    if (headerDesc) then builder:AddAnchor(headerDesc, headerDesc:GetStringHeight() + 8) end

    controls.gearScoreCharacter = createOptionsCheckbox(content, nil,
        L["OPTIONS_CHARACTER_GS_LABEL"] or "Show GearScore overlays",
        L["OPTIONS_CHARACTER_GS_DESC"] or "Show GearScore on both the character frame and inspect frame.",
        function(_, value)
            TacoTipConfig.show_gs_character = value
            refreshOverlayPositions()
            modernGetConfig()
        end)
    controls.gearScoreCharacter:SetPoint("TOPLEFT", content, "TOPLEFT", 14, builder.y)

    controls.averageItemLevel = createOptionsCheckbox(content, nil,
        L["OPTIONS_CHARACTER_ILVL_LABEL"] or "Show average item level overlays",
        L["OPTIONS_CHARACTER_ILVL_DESC"] or "Show average item level on both the character frame and inspect frame.",
        function(_, value)
            TacoTipConfig.show_avg_ilvl = value
            refreshOverlayPositions()
            modernGetConfig()
        end)
    controls.averageItemLevel:SetPoint("TOPLEFT", content, "TOPLEFT", 274, builder.y)
    builder.y = builder.y - 30

    controls.unlockInfoPosition = createOptionsCheckbox(content, nil,
        L["OPTIONS_UNLOCK_OVERLAYS_LABEL"] or "Enable manual overlay movers",
        L["OPTIONS_UNLOCK_OVERLAYS_DESC"] or
        "Show drag handles on the frame overlays so you can position them manually in addition to using the numeric offsets below.",
        function(_, value)
            TacoTipConfig.unlock_info_position = value
            refreshOverlayPositions()
            modernGetConfig()
        end)
    controls.unlockInfoPosition:SetPoint("TOPLEFT", content, "TOPLEFT", 14, builder.y)
    builder.y = builder.y - 30

    controls.progressionChat = createOptionsCheckbox(content, nil,
        "Progression chat alerts",
        "Print a private chat notification when gaining a gear level or unlocking a trophy.",
        function(_, value)
            TacoTipConfig.progression_chat = value
            modernGetConfig()
        end)
    controls.progressionChat:SetPoint("TOPLEFT", content, "TOPLEFT", 14, builder.y)

    controls.progressionSound = createOptionsCheckbox(content, nil,
        "Progression level-up fanfare",
        "Play a triumphant fanfare sound effect upon gaining a gear level.",
        function(_, value)
            TacoTipConfig.progression_sound = value
            modernGetConfig()
        end)
    controls.progressionSound:SetPoint("TOPLEFT", content, "TOPLEFT", 274, builder.y)
    builder.y = builder.y - 42

    modernOptionsState.characterGsRow = createOffsetControlRow(content, builder,
        L["OPTIONS_CHARACTER_GS_OFFSETS"] or "Character GearScore offsets", "character_gs_offset_x",
        "character_gs_offset_y")
    modernOptionsState.characterIlvlRow = createOffsetControlRow(content, builder,
        L["OPTIONS_CHARACTER_ILVL_OFFSETS"] or "Character iLvl offsets", "character_ilvl_offset_x",
        "character_ilvl_offset_y")
    modernOptionsState.inspectGsRow = createOffsetControlRow(content, builder,
        L["OPTIONS_INSPECT_GS_OFFSETS"] or "Inspect GearScore offsets", "inspect_gs_offset_x", "inspect_gs_offset_y")
    modernOptionsState.inspectIlvlRow = createOffsetControlRow(content, builder,
        L["OPTIONS_INSPECT_ILVL_OFFSETS"] or "Inspect iLvl offsets", "inspect_ilvl_offset_x", "inspect_ilvl_offset_y")

    builder:Finalize(80)

    modernRefreshLockPositionToggle = function()
        if (controls.unlockInfoPosition) then
            controls.unlockInfoPosition:SetDisabled(not (TacoTipConfig.show_gs_character or TacoTipConfig.show_avg_ilvl))
        end

        setOffsetControlEnabled("character_gs_offset_x", TacoTipConfig.show_gs_character)
        setOffsetControlEnabled("character_gs_offset_y", TacoTipConfig.show_gs_character)
        setOffsetControlEnabled("inspect_gs_offset_x", TacoTipConfig.show_gs_character)
        setOffsetControlEnabled("inspect_gs_offset_y", TacoTipConfig.show_gs_character)
        setOffsetControlEnabled("character_ilvl_offset_x", TacoTipConfig.show_avg_ilvl)
        setOffsetControlEnabled("character_ilvl_offset_y", TacoTipConfig.show_avg_ilvl)
        setOffsetControlEnabled("inspect_ilvl_offset_x", TacoTipConfig.show_avg_ilvl)
        setOffsetControlEnabled("inspect_ilvl_offset_y", TacoTipConfig.show_avg_ilvl)
    end

    panel.Refresh = function()
        controls.gearScoreCharacter:SetChecked(TacoTipConfig.show_gs_character)
        controls.averageItemLevel:SetChecked(TacoTipConfig.show_avg_ilvl)
        controls.unlockInfoPosition:SetChecked(TacoTipConfig.unlock_info_position)
        if (controls.progressionChat) then controls.progressionChat:SetChecked(TacoTipConfig.progression_chat == true) end
        if (controls.progressionSound) then controls.progressionSound:SetChecked(TacoTipConfig.progression_sound == true) end

        setOffsetValue("character_gs_offset_x", TacoTipConfig.character_gs_offset_x or 0, true)
        setOffsetValue("character_gs_offset_y", TacoTipConfig.character_gs_offset_y or 0, true)
        setOffsetValue("character_ilvl_offset_x", TacoTipConfig.character_ilvl_offset_x or 0, true)
        setOffsetValue("character_ilvl_offset_y", TacoTipConfig.character_ilvl_offset_y or 0, true)
        setOffsetValue("inspect_gs_offset_x", TacoTipConfig.inspect_gs_offset_x or 0, true)
        setOffsetValue("inspect_gs_offset_y", TacoTipConfig.inspect_gs_offset_y or 0, true)
        setOffsetValue("inspect_ilvl_offset_x", TacoTipConfig.inspect_ilvl_offset_x or 0, true)
        setOffsetValue("inspect_ilvl_offset_y", TacoTipConfig.inspect_ilvl_offset_y or 0, true)
        -- Once for all eight, not eight times.
        refreshOverlayPositions()

        modernRefreshLockPositionToggle()
    end

    -- NOTE: no panel:SetScript("OnShow") here — the load-tail safeCall
    -- wrappers own the OnShow slot and already call panel:Refresh().
    -- Assigning here would replace them after first build (F6 fix).

    modernOptionsState.pages.characterInspectBuilt = true
end

modernGetConfig = function()
    -- Only the resolved VALUES: this runs on every options interaction, and the
    -- choice lists do not depend on the config, so rebuilding them here would
    -- undo their memoisation.
    if (TT.InvalidateResolvedTooltipValues) then
        TT:InvalidateResolvedTooltipValues()
    end
    if (modernOptionsState.pages.rootBuilt and optionsFrame.Refresh) then
        optionsFrame:Refresh()
    end
    if (modernOptionsState.pages.tooltipsBuilt and optionsPages.tooltips.Refresh) then
        optionsPages.tooltips:Refresh()
    end
    if (modernOptionsState.pages.positioningBuilt and optionsPages.positioning.Refresh) then
        optionsPages.positioning:Refresh()
    end
    if (modernOptionsState.pages.characterInspectBuilt and optionsPages.characterInspect.Refresh) then
        optionsPages.characterInspect:Refresh()
    end
end

-- ============================================================================
---@class TacoTipDashUI
---@field DASH_THEME table<string, number[]>
---@field WHITE8X8 string
---@field LOGO_TEXTURE_PATH string
---@field DISCORD_INVITE_URL string
---@field CURSEFORGE_URL string
---@field EXTRAS_URL string
---@field addOnVersion string
---@field DEFAULTS TacoTipConfig
---@field isPawnLoaded boolean
---@field paintFlatBox fun(frame: Frame?, bg?: number[], border?: number[])
---@field createFlatActionCard fun(parent: Frame, width: number, height: number, labelText: string, variant?: string, onClick?: fun(self: TacoTipFlatFrame, button?: string), tooltipTitle?: string, tooltipDesc?: string): TacoTipFlatFrame
---@field createWrappedText fun(parent: Frame, fontObject: string, width: number, text: string): FontString
---@field createScrollPage fun(frame: Frame): ScrollFrame, Frame
---@field openColorPicker fun(initialR?: number, initialG?: number, initialB?: number, onChanged: fun(r: number, g: number, b: number))
---@field showHoverTooltip fun(frame: Region?, title?: string, text?: string)
---@field showTooltipMover fun()
---@field syncExtrasTooltipStyle fun(styleValue?: integer)
---@field getClientFamilyDisplayLabel fun(): string
---@field resetCfg fun()
---@field refreshOverlayPositions fun()
---@field modernGetConfig fun(key?: string): any
---@field updateInstantFadeState fun(enabled?: boolean)
---@field clampFrameLevel fun(level: number): number
---@field safeCall fun(fn: function, ...: any): boolean, ...any
---@field getSavedLocaleOverride fun(): string?
---@field setOffsetValue fun(key: string, value: number, silent?: boolean)
---@field CLIENT_DEFAULT_LOCALE_VALUE string
---@field buildLocaleDropdownChoices fun(): table[]
---@field openOptionsPanel fun()
TT._ui = {
    DASH_THEME = DASH_THEME,
    WHITE8X8 = WHITE8X8,
    LOGO_TEXTURE_PATH = LOGO_TEXTURE_PATH,
    DISCORD_INVITE_URL = DISCORD_INVITE_URL,
    CURSEFORGE_URL = CURSEFORGE_URL,
    EXTRAS_URL = EXTRAS_URL,
    addOnVersion = addOnVersion,
    DEFAULTS = DEFAULTS,
    isPawnLoaded = isPawnLoaded,
    paintFlatBox = paintFlatBox,
    createFlatActionCard = createFlatActionCard,
    createWrappedText = createWrappedText,
    createScrollPage = createScrollPage,
    openColorPicker = openColorPicker,
    showHoverTooltip = showHoverTooltip,
    showTooltipMover = showTooltipMover,
    syncExtrasTooltipStyle = syncExtrasTooltipStyle,
    getClientFamilyDisplayLabel = getClientFamilyDisplayLabel,
    resetCfg = resetCfg,
    refreshOverlayPositions = refreshOverlayPositions,
    modernGetConfig = modernGetConfig,
    updateInstantFadeState = updateInstantFadeState,
    clampFrameLevel = clampFrameLevel,
    safeCall = safeCall,
    getSavedLocaleOverride = getSavedLocaleOverride,
    setOffsetValue = setOffsetValue,
    CLIENT_DEFAULT_LOCALE_VALUE = CLIENT_DEFAULT_LOCALE_VALUE,
    buildLocaleDropdownChoices = buildLocaleDropdownChoices,
    openOptionsPanel = openOptionsPanel,
}

local function ensureModernOptionsBuilt()
    if (modernOptionsState.built) then
        return
    end
    -- Set a minimum content size for child pages so they display
    -- correctly even in narrow Blizzard Settings canvases.
    optionsPages.tooltips:SetSize(640, 400)
    optionsPages.positioning:SetSize(640, 400)
    optionsPages.characterInspect:SetSize(640, 400)

    buildRootPage()
    buildTooltipsPage()
    buildPositioningPage()
    buildCharacterInspectPage()
    modernOptionsState.built = true
end

TT.RefreshOptionsUI = function()
    ensureModernOptionsBuilt()
    modernGetConfig()
    local dash = (TT and TT.GetDashboardFrame and TT:GetDashboardFrame() or nil) --[[@as Frame?]]
    if (dash and dash:IsShown() and dash.RefreshAll) then
        dash:RefreshAll()
    end
end

---@param panel Frame?
local function onPageShow(panel)
    ensureModernOptionsBuilt()
    if (panel and panel.Refresh) then panel:Refresh() end
end
---@param _ Frame?
local function onOptionsFrameShow(_)
    ensureModernOptionsBuilt()
    modernGetConfig()
end

-- Retail / WoW Forever drive the canvas pages through three OPTIONAL frame
-- handlers, documented in Blizzard_Settings_Shared/Blizzard_ImplementationReadme.lua:
--
--   OnRefresh  called when the settings panel is shown
--   OnDefault  called when the panel's "restore defaults" is used
--   OnCommit   called when the panel's Apply is used
--
-- The addon previously relied on OnShow alone. OnShow fires when the canvas
-- frame becomes visible, but the Settings panel controls that visibility and
-- reuses an already-shown frame, so a page can be re-selected without OnShow
-- ever firing -- which leaves the controls showing stale values.
--
-- These are METHODS, not scripts. Blizzard calls `frame:OnRefresh()`,
-- `frame:OnDefault()` and `frame:OnCommit()` directly
-- (Blizzard_SettingsPanel.lua:8, :2, :557) and never SetScripts them, so they
-- must be assigned as function fields. SetScript("OnRefresh", ...) is rejected
-- by the C API with "bad argument #2 to 'SetScript'" -- these three names are
-- reserved canvas handlers, not script slots. OnShow is kept because the classic
-- InterfaceOptions_AddCategory path has no such handlers and relies on it.
---@param panel Frame?
local function onPanelDefault(panel)
    resetCfg()
    if (TT.RefreshOptionsUI) then
        pcall(TT.RefreshOptionsUI, TT)
    end
    onPageShow(panel)
end

local PAGES_WITH_REFRESH = { optionsPages.tooltips, optionsPages.positioning, optionsPages.characterInspect }
for _, page in ipairs(PAGES_WITH_REFRESH) do
    page:SetScript("OnShow",
        ---@param panel Frame
        ---@param ... TacoTipValue?
        ---@return boolean, TacoTipValue?
        function(panel, ...)
        return safeCall(onPageShow, panel, ...)
    end)
    rawset(page, "OnRefresh", onPageShow)
    rawset(page, "OnDefault", onPanelDefault)
    rawset(page, "OnCommit", onPageShow)
end

---@param panel Frame
---@param ... TacoTipValue?
---@return boolean, TacoTipValue?
optionsFrame:SetScript("OnShow", function(panel, ...)
    return safeCall(onOptionsFrameShow, panel, ...)
end)
rawset(optionsFrame, "OnRefresh", onOptionsFrameShow)
---@param panel Frame?
rawset(optionsFrame, "OnDefault", function(panel)
    resetCfg()
    if (TT.RefreshOptionsUI) then
        pcall(TT.RefreshOptionsUI, TT)
    end
    onOptionsFrameShow(panel)
end)
rawset(optionsFrame, "OnCommit", onOptionsFrameShow)
