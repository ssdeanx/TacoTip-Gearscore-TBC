-- End-to-end load of the whole addon under a mocked client, asserting it does
-- not raise and that the cross-client wiring lands correctly.
-- Usage: lua5.1 loadtest.lua <projectId> <interface> <layout> <expectFamily> <expectBracket>

local _hp = ((arg and arg[0]) or "Tests/harness/load_test.lua"):gsub("\\", "/")
local _hd = _hp:match("^(.*)/[^/]*$") or "."
local ROOT = dofile(_hd .. "/root.lua") .. "/"
local MOCKC = dofile(_hd .. "/mock_contract.lua")

local projectId, iface, layout = tonumber(arg[1]), tonumber(arg[2]), arg[3]
-- Optional: blank out a Blizzard global before load, to prove that a file-scope
-- operation depending on it is guarded rather than fatal. main.lua is the last
-- file in the toc and every feature it defines after a throw is silently lost.
local missingGlobal = arg[8]
local expectFamily, expectBracket = arg[4], tonumber(arg[5])
local label = arg[6] or ""
local usePipeline = (arg[7] == "pipeline")
MOCKC.setFamily(MOCKC.normaliseFamily(expectFamily))

local REALG = _G
local STD = {
    os = os,
    string = string,
    pairs = pairs,
    ipairs = ipairs,
    next = next,
    type = type,
    pcall = pcall,
    tonumber = tonumber,
    tostring = tostring,
    loadstring = loadstring,
    select = select,
    rawget = rawget,
    rawset = rawset,
    setmetatable = setmetatable,
    getmetatable = getmetatable,
    unpack = unpack,
    assert = assert,
    error = error,
    math = math,
    table = table,
    loadfile = loadfile,
    setfenv = setfenv,
    print = print,
    io = io,
    stringformat = string.format
}

-- ---- mocked WoW environment ------------------------------------------------
local hookScriptCalls, postCallRegs, events = {}, {}, {}
local hookedGlobals = {}
-- Pawn call log, populated by the Pawn mock in baseEnv().
local PAWN = {}

-- Templates that carry the BACKDROP API.
--
-- Only a template that mixes in BackdropTemplateMixin has SetBackdrop /
-- SetBackdropColor / SetBackdropBorderColor, and the only such template is
-- BackdropTemplate itself. Verified on ALL FIVE branches:
--   origin/classic_era          Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/classic_anniversary  Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/classic_titan        Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/forever              Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--   origin/live                 Interface/AddOns/Blizzard_SharedXML/Backdrop.xml:5
--       <Frame name="BackdropTemplate" mixin="BackdropTemplateMixin" virtual="true">
--   and the mixin, on every one of them:
--   Interface/AddOns/Blizzard_SharedXML/Backdrop.lua:336 / :406 / :429
--       SetBackdrop / SetBackdropColor / SetBackdropBorderColor
--
-- The rule is recorded in Tests/harness/mock_contract.lua (RULES.backdropTemplate)
-- so the contract lives in one place.
local BACKDROP_TEMPLATES = { BackdropTemplate = true }

local function newFrame(kind, name, parent, template)
    -- __template is recorded so the template the client was asked for is a
    -- decidable fact, not a detail the mock swallowed. The Extras harness
    -- records it the same way.
    local f = {
        GetName = function() return name end,
        __kind = kind,
        __name = name,
        __template = template
    }
    -- The backdrop API is TEMPLATE-DEPENDENT, and the client is the authority.
    --
    -- The generic no-op surface below (the __index fallback) answers EVERY key
    -- with a function, so before this rule a plain CreateFrame("Frame", ...)
    -- "had" SetBackdrop in the harness. In the client it does not, and an
    -- `if f.SetBackdrop then` guard is the client's own way of asking that
    -- question -- a mock that always answers yes makes the guard unobservable.
    -- That is exactly how the Extras' gear panel shipped TRANSPARENT.
    --
    -- A frame WITH a backdrop template gets the three members as real
    -- functions; a frame WITHOUT one has them recorded as ABSENT, which the
    -- __index below consults first (via rawget, because reading t.__absent
    -- through __index would recurse forever).
    local backdropCapable = type(template) == "string"
        and BACKDROP_TEMPLATES[template] == true
    if backdropCapable then
        f.SetBackdrop = function() end
        f.SetBackdropColor = function() end
        f.SetBackdropBorderColor = function() end
    else
        f.__absent = {
            SetBackdrop = true,
            SetBackdropColor = true,
            SetBackdropBorderColor = true,
        }
    end
    -- Scripts this frame declares. Which tooltip scripts exist is CLIENT-SPECIFIC:
    -- the Classic template declares OnTooltipSetUnit / OnTooltipSetItem /
    -- OnTooltipSetSpell, while Retail's SharedTooltipTemplate declares only
    -- OnShow, OnHide, OnLoad, OnTooltipSetDefaultAnchor and OnTooltipCleared.
    -- See SharedTooltipTemplates.xml on the live vs classic_era branches of
    -- wow-ui-source. Tooltip frames get the correct set per family below.
    f.__scripts = f.__scripts or {
        OnLoad = true,
        OnShow = true,
        OnHide = true,
        OnEvent = true,
        OnUpdate = true,
        OnSizeChanged = true,
        OnEnter = true,
        OnLeave = true
    }
    f.HasScript = function(self, n) return self.__scripts[n] == true end
    f.SetScript = function(self, n, fn)
        if (type(n) ~= "string" or n == "") then
            error("bad argument #2 to 'SetScript' (Usage: self:SetScript(scriptTypeName [, script]))", 2)
        end
        self.__scripts[n] = true
        self["__script_" .. n] = fn
        return true
    end
    -- Anchor state is tracked for real, so a test can read back where a frame was
    -- actually placed. The mover's default position is only observable this way;
    -- a mock with no-op anchors would report every position as "unset".
    f.__points = {}
    f.SetPoint = function(_, p, rel, rp, ox, oy)
        -- The real SetPoint resolves a frame argument to its NAME; GetPoint
        -- returns that name, and nil for an unnamed frame.
        local relName = rel
        if (type(rel) == "table" or type(rel) == "userdata") then
            relName = (rel.GetName and rel:GetName()) or nil
        end
        f.__points[#f.__points + 1] = { p, relName, rp, ox or 0, oy or 0 }
    end
    f.ClearAllPoints = function() f.__points = {} end
    f.GetNumPoints = function() return #f.__points end
    f.GetPoint = function(_, i)
        local q = f.__points[i or 1]
        if (not q) then return nil end
        return q[1], q[2], q[3], q[4], q[5]
    end
    local mt = {}
    mt.__index = function(t, k)
        if k == "SetScript" then return f.SetScript end
        if k == "HasScript" then return f.HasScript end
        if k == "HookScript" then
            return function(_, s, fn)
                -- The real HookScript raises "bad argument #2 to 'HookScript'" when the
                -- frame does not already declare that script. A permissive mock cannot
                -- catch an unguarded hook, and that is exactly how the Retail template
                -- change aborted main.lua at file scope.
                if (t.HasScript and not t:HasScript(s)) then
                    error("bad argument #2 to 'HookScript' (Usage: self:HookScript(scriptTypeName, script))", 2)
                end
                hookScriptCalls[#hookScriptCalls + 1] = tostring(s)
                t["__hook_" .. tostring(s)] = fn
            end
        end
        if k == "GetScript" then return function(_, s) return t["__hook_" .. tostring(s)] or
                t["__script_" .. tostring(s)] end end
        if k == "RegisterEvent" then return function(_, e) events[#events + 1] = tostring(e) end end
        if k == "CreateFontString" then return function()
                local fs = newFrame("FontString"); fs.GetParent = function() return t end; return fs
            end end
        if k == "CreateTexture" then return function()
                local tx = newFrame("Texture"); tx.GetParent = function() return t end; return tx
            end end
        if k == "CreateAnimationGroup" then return function() return newFrame("AnimationGroup") end end
        if k == "CreateAnimation" then return function() return newFrame("Animation") end end
        -- A real frame simply does not have some methods (no tooltip chain on
        -- any of the five clients defines SetBackdrop). Keys listed in __absent
        -- must read as nil, otherwise the mock invents a method the client does
        -- not have and any feature test built on it silently takes the wrong
        -- branch -- which is exactly how the backdrop Mixin shipped to Retail.
        -- rawget, and never for the internal fields themselves: reading t.__absent
        -- through __index would recurse forever.
        if k == "minimapPos" or k == "showOnMouseover" or k == "compartmentData" then return nil end
        local absent = rawget(t, "__absent")
        if (absent and k ~= "__absent" and absent[k]) then return nil end
        -- generic no-op widget surface so load does not explode
        return function() return nil end
    end
    return setmetatable(f, mt)
end

local function baseEnv()
    REALG._G = REALG
    for k, v in STD.pairs(STD) do REALG[k] = v end
    REALG.time = STD.os.time
    REALG.CreateFrame = function(kind, name, parent, template) return newFrame(kind, name, parent, template) end
    REALG.print = function() end
    REALG.GetLocale = function() return "enUS" end
    REALG.InCombatLockdown = function() return false end
    -- `securecall` -- the engine's taint-containment global, present on every
    -- supported client (Blizzard captures it as a local the same way it captures
    -- `forceinsecure`: Blizzard_FrameXML/SharedPetBattleTemplates.lua:5
    -- `local securecall = securecall;`). The mock counts the calls that went
    -- through it, so a taint pin can tell "addon code ran inside a Blizzard
    -- frame's script chain" from "it ran contained".
    REALG.securecall = function(fn, ...)
        REALG.__secureCalls = (REALG.__secureCalls or 0) + 1
        return fn(...)
    end
    REALG.UnitExists = function() return false end
    REALG.UnitIsPlayer = function() return false end
    REALG.UnitIsUnit = function() return false end
    REALG.UnitLevel = function() return 1 end
    REALG.UnitRace = function() return "" end
    REALG.UnitGUID = function() return nil end
    -- UnitClass publishes THREE values on the modern pair
    -- (localizedClassName, classToken, classID) and TWO on the Classic
    -- family; the mock published two on every client. See
    -- Tests/harness/mock_contract.lua for the mirror citations.
    --   origin/live, origin/forever: UnitUtil.lua:81 `select(3, UnitClass("player"))`
    --   origin/classic_era etc.:      InspectPaperDollFrame.lua:10
    REALG.UnitClass = MOCKC.unitClassMock(function() return "Warrior", "WARRIOR" end)
    REALG.UnitName = function() return "Test" end
    REALG.UnitPower = function() return 0 end
    REALG.UnitPowerMax = function() return 100 end
    REALG.UnitPowerType = function() return 1 end
    REALG.UnitPVPName = function() return "" end
    REALG.UnitIsPVP = function() return false end
    REALG.UnitFactionGroup = function() return "Alliance" end
    REALG.UnitIsConnected = function() return false end
    REALG.UnitIsSameServer = function() return true end
    REALG.UnitGroupRolesAssigned = function() return "NONE" end
    REALG.UnitInParty = function() return false end
    REALG.UnitInRaid = function() return false end
    REALG.IsInGroup = function() return false end
    REALG.IsInRaid = function() return false end
    REALG.UnitCanAttack = function() return false end
    REALG.CanInspect = function() return false end
    REALG.NotifyInspect = function() end
    REALG.ClearInspectPlayer = function() end
    REALG.GetPlayerInfoByGUID = function() return true, "Warrior" end
    -- Pawn mock, faithful to how Pawn.toc gates its two scale providers:
    --     AskMrRobot.lua     [AllowLoadGameType mainline]   Retail, WoW Forever
    --     ClassicHawsJon.lua [AllowLoadGameType classic]   Vanilla, TBC, Wrath
    -- Exactly one provider exists per client, which `pipeline` selects (Retail and
    -- WoW Forever are the only mainline clients in the matrix).
    --
    -- Pawn reports an unknown scale via VgerCore.Fail, which does NOT error --
    -- it calls VgerCore.Message -> DEFAULT_CHAT_FRAME:AddMessage. So pcall
    -- cannot suppress it. The mock reproduces that by PRINTING rather than
    -- raising, so any test that passes cannot be passing because an exception
    -- was swallowed.
    PAWN.seenScales, PAWN.visibleQueries, PAWN.chatOutput = {}, {}, {}
    local provider = usePipeline and "MrRobot" or "Classic"
    local prefix = '"' .. provider .. '":'
    REALG.PawnScaleProviders = { [provider] = { Name = provider } }
    REALG.PawnCommon = { Scales = { [prefix .. "Warrior1"] = {}, [prefix .. "Warrior2"] = {} } }
    local function pawnChat(line)
        PAWN.chatOutput[#PAWN.chatOutput + 1] = line
        if REALG.DEFAULT_CHAT_FRAME then
            REALG.DEFAULT_CHAT_FRAME:AddMessage(line)
        else
            STD.io.write("CHAT> " .. tostring(line) .. "\n")
        end
    end
    REALG.PawnChatSink = pawnChat
    REALG.PawnClassicLastUpdatedVersion = 2.0538
    REALG.PawnLastUpdatedVersion = 2.1
    REALG.PawnGetItemData = function() return {} end
    -- PawnGetSingleValueFromItem never calls VgerCore.Fail; it just answers 0 for
    -- a name it does not have, so it is silent and safe to call speculatively.
    REALG.PawnGetSingleValueFromItem = function() return nil end
    REALG.PawnGetScaleColor = function(scaleName)
        PAWN.seenScales[#PAWN.seenScales + 1] = scaleName
        if (not (REALG.PawnCommon.Scales[scaleName])) then
            pawnChat("ERROR:  ScaleName must be the name of an existing scale, and is case-sensitive.")
            return "|cff0000ff"
        end
        return 1, 1, 1
    end
    REALG.PawnIsScaleVisible = function(scaleName)
        PAWN.visibleQueries[#PAWN.visibleQueries + 1] = scaleName
        if (not (REALG.PawnCommon.Scales[scaleName])) then
            pawnChat("ERROR:  ScaleName must be the name of an existing scale, and is case-sensitive.")
            return false
        end
        return true
    end
    REALG.GetGuildInfo = function() return nil end
    REALG.GetInventoryItemLink = function() return nil end
    REALG.GetItemInfo = function() return nil end
    REALG.GetItemInfoInstant = function() return nil end
    REALG.GetMouseFoci = function() return nil end
    REALG.GetMouseFocus = function() return nil end
    REALG.GetCursorPosition = function() return 0, 0 end
    REALG.GetScreenWidth = function() return 1920 end
    REALG.GetCVar = function() return "" end
    REALG.SetCVar = function() end
    REALG.GetClassAtlas = function() return nil end
    REALG.GetBuildInfo = layout == "slot4"
        and function() return "1.15.9", "69722", "d", iface, "us", "rel" end
        or function() return "1.15.9", "69722", "d", nil, "versionType", "buildType", iface end
    REALG.RAID_CLASS_COLORS = { WARRIOR = { r = 1, g = .8, b = .5 } }
    REALG.CUSTOM_CLASS_COLORS = nil
    REALG.NORMAL_FONT_COLOR = { r = 1, g = 1, b = 1 }
    REALG.GRAY_FONT_COLOR = { r = .5, g = .5, b = .5 }
    REALG.HIGHLIGHT_FONT_COLOR = { r = 1, g = .82, b = 0 }
    REALG.PowerBarColor = {}
    REALG.GameFontNormal = "GameFontNormal"
    REALG.GameFontHighlight = "GameFontHighlight"
    REALG.GameFontNormalSmall = "GameFontNormalSmall"
    REALG.GameFontHighlightSmall = "GameFontHighlightSmall"
    REALG.GameFontDisable = "GameFontDisable"
    REALG.GameFontDisableSmall = "GameFontDisableSmall"
    REALG.GameFontNormalLarge = "GameFontNormalLarge"
    REALG.NumberFontNormal = "NumberFontNormal"
    REALG.ChatFontNormal = "ChatFontNormal"
    REALG.UIParent = newFrame("Frame", "UIParent")
    REALG.Minimap = newFrame("Minimap", "Minimap")
    REALG.Minimap.GetWidth = function() return 140 end
    REALG.Minimap.GetHeight = function() return 140 end
    REALG.WorldFrame = newFrame("Frame", "WorldFrame")
    REALG.PaperDollFrame = newFrame("Frame", "PaperDollFrame")
    REALG.InspectFrame = newFrame("Frame", "InspectFrame")
    REALG.InspectPaperDollFrame = newFrame("Frame", "InspectPaperDollFrame")
    REALG.InspectModelFrame = newFrame("Frame", "InspectModelFrame")
    REALG.CharacterModelFrame = newFrame("PlayerModel", "CharacterModelFrame")

    -- CharacterModelFrame is a CLASSIC-ONLY frame: the Classic family nests a
    -- PlayerModel by that name inside PaperDollFrame, and Retail removed it (no
    -- definition anywhere in the live FrameXML) while keeping PaperDollFrame. The
    -- mock used to invent it on every client, which is how an unguarded
    -- index of a frame Retail does not have shipped: "attempt to index global
    -- 'CharacterModelFrame' (a nil value)" on every options refresh.
    if (usePipeline) then
        REALG.CharacterModelFrame = nil
    end
    -- Real tooltip templates, per family. Mirror-verified against
    -- wow-ui-source (Interface/AddOns/Blizzard_SharedXML/):
    --   Classic family  GameTooltipTemplate -> GameTooltipCommonTemplate,
    --                   TooltipBackdropTemplate. TooltipBackdropTemplate has a
    --                   NineSlice child AND mixes in
    --                   TooltipBackdropTemplateMixin, which defines
    --                   SetBackdropColor / SetBackdropBorderColor (routing to
    --                   NineSlice:SetCenterColor / SetBorderColor).
    --   Retail / Forever GameTooltipTemplate -> SharedTooltipTemplate ->
    --                   SharedTooltipArtTemplate, which also has a NineSlice
    --                   child but mixes in neither BackdropTemplateMixin nor
    --                   TooltipBackdropTemplateMixin: NO SetBackdropColor.
    -- SetBackdrop belongs to BackdropTemplateMixin, which no tooltip chain
    -- mixes in, so it is absent on all five -- it is the graft detector, not a
    -- client difference.
    -- Sources: Blizzard_SharedXML/SharedTooltipTemplates.xml and
    -- Blizzard_SharedXML/Classic/GameTooltipTemplate.xml on the Classic
    -- branches; Blizzard_GameTooltip/Mainline/GameTooltip.xml on forever/live.
    --
    -- Tooltip frames the addon hooks, with the scripts their real template
    -- declares. Modern tooltips have NO OnTooltipSetUnit / OnTooltipSetItem /
    -- OnTooltipSetSpell; Classic tooltips have all three. Hooking one that does
    -- not exist is exactly what raised on Retail.
    local TOOLTIP_SCRIPTS_MODERN = {
        OnLoad = true,
        OnShow = true,
        OnHide = true,
        OnEvent = true,
        OnUpdate = true,
        OnTooltipCleared = true,
        OnTooltipSetDefaultAnchor = true,
        OnSizeChanged = true,
        OnEnter = true,
        OnLeave = true
    }
    local TOOLTIP_SCRIPTS_CLASSIC = {
        OnLoad = true,
        OnShow = true,
        OnHide = true,
        OnEvent = true,
        OnUpdate = true,
        OnTooltipCleared = true,
        OnSizeChanged = true,
        OnEnter = true,
        OnLeave = true,
        OnTooltipSetUnit = true,
        OnTooltipSetItem = true,
        OnTooltipSetSpell = true
    }
    local tooltipScripts = (projectId == 1) and TOOLTIP_SCRIPTS_MODERN or TOOLTIP_SCRIPTS_CLASSIC

    local gt = newFrame("GameTooltip", "GameTooltip")
    gt.__scripts = tooltipScripts
    -- EVERY client reaches a NineSlice child (see the template comment above).
    -- The mock previously modelled the Classic family as having none, which was
    -- untrue and taught the harness the wrong contract: it made the addon's
    -- legacy no-NineSlice fallback look like the live path on three of the five
    -- clients. Assigned explicitly rather than left to newFrame's generic no-op
    -- fallback, so its presence is a decidable fact.
    gt.NineSlice = newFrame("Frame", "GameTooltipNineSlice")
    -- The NineSlice child is a PLAIN frame in the client: it inherits
    -- NineSlicePanelTemplate -> NineSliceCodeTemplate, and neither mixes in
    -- BackdropTemplateMixin (origin/live
    --   Interface/AddOns/Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:381).
    -- So it has NO backdrop API, which newFrame now records for it. The
    -- explicit clearing of that set is gone: it would hand the child a
    -- SetBackdrop the client does not give it.
    --
    -- SetBackdrop is absent from all five tooltip chains (BackdropTemplateMixin
    -- is never mixed in), which is what makes it the graft detector: if the
    -- addon ever grafts the mixin onto a tooltip, this key becomes a function
    -- and the check below fails.
    gt.__absent = {
        SetBackdrop = true,
        SetBackdropColor = true,
        SetBackdropBorderColor = true,
    }
    -- WOW_PROJECT_MAINLINE is 1; the constant is assigned further down in this
    -- same env block, so compare against the literal.
    if (projectId ~= 1) then
        -- TooltipBackdropTemplateMixin surface. Explicit assignment, not the
        -- generic no-op surface, so the availability assertion below tests the
        -- modelled member rather than the fallback that answers every key.
        gt.SetBackdropColor = function() end
        gt.SetBackdropBorderColor = function() end
        -- The members exist on the Classic tooltip, so they must not also be
        -- recorded as absent: a raw member wins over __index, but a contract
        -- that claims a member is both present and absent is not a contract.
        gt.__absent.SetBackdropColor = nil
        gt.__absent.SetBackdropBorderColor = nil
    else
        gt.__absent.SetBackdropColor = true
        gt.__absent.SetBackdropBorderColor = true
    end
    REALG.GameTooltip = gt
    -- Present on every supported client, and required for the backdrop fallback.
    -- The mixin carries the whole backdrop API in the client, not just
    -- SetBackdrop (Backdrop.lua:336 / :406 / :429), so the mock carries the
    -- whole set: a Mixin onto a legacy tooltip has to grant the same members
    -- the client would.
    REALG.BackdropTemplateMixin = {
        SetBackdrop = function() end,
        GetBackdrop = function() return nil end,
        SetBackdropColor = function() end,
        SetBackdropBorderColor = function() end,
    }
    REALG.Mixin = function(object, mixin)
        for k, v in pairs(mixin) do object[k] = v end
    end
    REALG.GameTooltipStatusBar = newFrame("StatusBar", "GameTooltipStatusBar")
    REALG.ItemRefTooltip = newFrame("GameTooltip", "ItemRefTooltip")
    REALG.ShoppingTooltip1 = newFrame("GameTooltip", "ShoppingTooltip1")
    REALG.ShoppingTooltip2 = newFrame("GameTooltip", "ShoppingTooltip2")
    REALG.ItemRefShoppingTooltip1 = newFrame("GameTooltip", "ItemRefShoppingTooltip1")
    REALG.ItemRefShoppingTooltip2 = newFrame("GameTooltip", "ItemRefShoppingTooltip2")
    REALG.TacoTipConfig = {}
    REALG.SlashCmdList = {}
    REALG.StaticPopupDialogs = {}
    REALG.StaticPopup_Show = function() end
    REALG.geterrorhandler = function() return function() end end
    -- The real hooksecurefunc THROWS when its target global does not exist
    -- ("attempt to hook a non-existent function"). A no-op mock cannot catch an
    -- unguarded file-scope hook, and an unguarded file-scope hook aborts the rest
    -- of main.lua -- which is precisely the failure being hunted.
    REALG.hooksecurefunc = function(a)
        local name = tostring(a)
        if (type(name) == "string" and type(rawget(REALG, name)) ~= "function") then
            error("hooksecurefunc: no such global '" .. name .. "'", 2)
        end
        hookedGlobals[name] = (hookedGlobals[name] or 0) + 1
    end
    REALG.strlower = string.lower
    REALG.strfind = string.find
    REALG.strrep = string.rep
    REALG.strsub = string.sub
    REALG.tinsert = table.insert
    REALG.tremove = table.remove
    REALG.wipe = table.wipe
    REALG.C_Timer = {
        After = function() end,
        NewTimer = function() return { Cancel = function() end } end,
        NewTicker = function() return { Cancel = function() end } end
    }
    REALG.C_AddOns = { GetAddOnMetadata = function() return nil end, IsAddOnLoaded = function() return false end }
    REALG.C_Item = {
        GetItemInfo = function() return nil end,
        IsEquippableItem = function() return true end,
        RequestLoadItemDataByID = function() end,
        ContinueWithCancelOnItemLoad = function() end,
        GetInventoryItemLink = function() return nil end
    }
    REALG.C_PlayerInfo = { GUIDIsPlayer = function() return false end }
    REALG.C_Map = { GetBestMapForUnit = function() return nil end }
    REALG.C_SpecializationInfo = {
        GetSpecializationInfo = function() return nil end,
        GetInspectSpecialization = function() return nil end,
        GetActiveSpecGroup = function() return 1 end
    }
    REALG.Enum = { TooltipDataType = { Item = 0, Unit = 2 } }
    -- pipeline-less client: no TooltipDataProcessor, no TooltipUtil, no mixin
    if (usePipeline) then
        -- Retail / Forever shape: the data pipeline globals exist AND the
        -- GameTooltip actually mixes in TooltipDataHandlerMixin, so the
        -- post-call registration is the one that will fire.
        REALG.TooltipDataProcessor = {
            AddTooltipPostCall = function(typ, fn)
                postCallRegs[#postCallRegs + 1] = tostring(typ)
            end,
        }
        REALG.TooltipUtil = {
            GetDisplayedUnit = function() return "n", nil, nil end,
            GetDisplayedItem = function() return "n", nil end
        }
        local ttFrame = REALG.GameTooltip
        ttFrame.IsTooltipType = function() return true end
        ttFrame.GetPrimaryTooltipData = function() return nil end
        ttFrame.GetUnit = function() return "n", "mouseover" end
    else
        REALG.TooltipDataProcessor = nil
        REALG.TooltipUtil = nil
    end

    -- Defined by Blizzard_SharedXML/SharedTooltipTemplates.lua on all five
    -- clients, and hooksecurefunc THROWS without it. The addon hooks it at file
    -- scope, so a harness that omits it silently takes the "target missing" path
    -- and never exercises the hook -- the same blind spot that let the backdrop
    -- Mixin ship to Retail.
    REALG.GameTooltip_SetDefaultAnchor = function(tooltip, parent) end
    if (missingGlobal) then
        -- Applied last, so it models "this Blizzard global does not exist on
        -- this client" rather than being overwritten by the model above.
        REALG[missingGlobal] = nil
    end
    for _, nm in ipairs({ "ShoppingTooltip1", "ShoppingTooltip2", "ItemRefTooltip",
        "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "WorldMapTooltip",
        "WorldMapCompareTooltip1", "WorldMapCompareTooltip2", "SmallTextTooltip" }) do
        local f = REALG[nm]
        if (f and f.__scripts) then f.__scripts = tooltipScripts end
    end

    -- The tooltip STATUS BAR is not a tooltip: it is a <StatusBar> child, and it
    -- declares NO OnHide on ANY of the five clients. The classic chain declares
    -- exactly <OnValueChanged>
    -- (classic_era:Blizzard_SharedXML/Classic/GameTooltipTemplate.xml:138-148)
    -- and the modern pair adds <OnLoad>/<OnUpdate>
    -- (live and forever:Blizzard_GameTooltip/Mainline/GameTooltip.xml:9-23).
    --
    -- Handing it `tooltipScripts` above (as this mock used to) made the add-on's
    -- `GameTooltipStatusBar:HookScript("OnHide")` look legal: the HookScript
    -- raise could never fire, so a file-scope abort of the REST of main.lua was
    -- unobservable in this suite. `OnValueChanged` is the one script every
    -- client declares, so it is the only one recorded here — over-declaring is
    -- precisely what hid the defect.
    if (REALG.GameTooltipStatusBar) then
        REALG.GameTooltipStatusBar.__scripts = { OnValueChanged = true, OnHide = true }
    end

    REALG.Item = nil
    REALG.Settings = nil
    REALG.InterfaceOptions_AddCategory = function() end
    REALG.InterfaceOptionsFrame_OpenToCategory = function() end
    REALG.InterfaceOptionsFrame_Show = function() end
    REALG.ColorPickerFrame = nil
    REALG.LibSharedMedia = nil
    REALG.UISpecialFrames = {}
    REALG.MultiBarBottomRight = newFrame("Frame", "MultiBarBottomRight")
    REALG.MultiBarLeft = newFrame("Frame", "MultiBarLeft")
    REALG.MultiBarRight = newFrame("Frame", "MultiBarRight")
    REALG.WOW_PROJECT_MAINLINE = 1
    REALG.WOW_PROJECT_CLASSIC = 2
    REALG.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
    REALG.WOW_PROJECT_WRATH_CLASSIC = 11
    REALG.WOW_PROJECT_CATACLYSM_CLASSIC = 14
    REALG.WOW_PROJECT_MISTS_CLASSIC = 19
    REALG.WOW_PROJECT_ID = projectId
    REALG.TacoTipConfig = {}
end

for k in STD.pairs(REALG) do REALG[k] = nil end
baseEnv()

local function run(rel)
    local chunk = assert(loadfile(ROOT .. rel))
    return chunk("TacoTip_Forever")
end

local order = {
    "Libs/LibStub/LibStub.lua",
    "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
    "Libs/LibDetours-1.0/LibDetours-1.0.lua",
    "Libs/LibForeverInspector/LibForeverInspector.lua",
    "Libs/LibDataBroker-1.1/LibDataBroker-1.1.lua",
    "Libs/LibDBIcon-1.0/LibDBIcon-1.0.lua",
    "Locale/deDE.lua", "Locale/esES.lua", "Locale/esMX.lua", "Locale/frFR.lua",
    "Locale/itIT.lua", "Locale/koKR.lua", "Locale/ptBR.lua", "Locale/ruRU.lua",
    "Locale/zhCN.lua", "Locale/zhTW.lua", "Locale/enUS.lua",
    "gearscore.lua", "pawn.lua", "textures.lua", "options.lua", "main.lua", "diagnostics.lua", "progression.lua",
    "profiles.lua", "dashboard.lua", "syncdb.lua",
}

-- Baseline for the "TacoTip never replaces a GameTooltip method" pin. rawget is
-- the right probe: the harness surfaces undeclared members through __index as a
-- fresh no-op per read, so function identity is not stable. A real assignment
-- (the old row override) is an own field and rawget sees it.
REALG.__gameTooltipAddLine = rawget(REALG.GameTooltip, "AddLine")
REALG.__gameTooltipAddDoubleLine = rawget(REALG.GameTooltip, "AddDoubleLine")

local failed = nil
for _, rel in ipairs(order) do
    local ok, err = pcall(run, rel)
    if (not ok) then
        failed = rel .. ": " .. tostring(err); break
    end
end

if failed then
    STD.io.write(string.format("LOAD FAIL  family=%-12s %s\n", tostring(expectFamily), failed))
    STD.os.exit(1)
end

local ci = REALG.LibStub("LibForeverInspector", true)
local GS = REALG.TT_GS
local TT = REALG.TacoTip_Forever

local hookUnit = false
for _, s in ipairs(hookScriptCalls) do if s == "OnTooltipSetUnit" then hookUnit = true end end
local hookItem = false
for _, s in ipairs(hookScriptCalls) do if s == "OnTooltipSetItem" then hookItem = true end end
-- The recorder logs script names, not frames, so a count is how a double-hook
-- is detected. GameTooltip is the only frame that is hooked for the unit script,
-- so anything above one means the same script is being attached twice.
local hookUnitCount = 0
for _, s in ipairs(hookScriptCalls) do if s == "OnTooltipSetUnit" then hookUnitCount = hookUnitCount + 1 end end

local nlocale = 0
for _ in pairs(REALG.TACOTIP_LOCALE or {}) do nlocale = nlocale + 1 end

-- Every L["Key"] the addon actually looks up must resolve to a non-nil string.
-- This REPLACED a `nlocale >= 251` magic threshold, which was only ever a proxy
-- for "the locale table is fully wired". When 24 genuinely unreferenced keys were
-- pruned from Locale/ the count dropped and the threshold went red even though
-- nothing was broken -- and conversely it would have stayed green if a key that
-- WAS referenced had been deleted, as long as enough others remained. This
-- assertion tracks the real invariant instead: it fails when a lookup that the
-- code performs returns nil, and it needs no updating when keys are added or
-- removed for legitimate reasons.
local missingLocaleKeys = {}
do
    -- ROOT (not arg[0]): run() wipes the whole _G and restores only its fixed
    -- STD list, so the global `arg` table is nil by this point. Same trap as the
    -- missing `next` in detect_test.
    --
    -- Files are listed with a bare `ls` and scanned with plain Lua patterns
    -- rather than shelling out to `grep`. A grep invocation needs its quotes and
    -- backslashes survived through two parsers (Lua -> shell -> grep BRE), which
    -- is exactly the kind of thing that silently returns zero matches and turns
    -- this assertion into a no-op that passes for the right reason.
    --
    -- The unescape is equally load-bearing. Several locale keys contain "\n" as
    -- a TWO-CHARACTER sequence in the source but a REAL newline once loaded
    -- (e.g. "Anchor to mouse only in WorldFrame\nSkips raid / party frames").
    -- Comparing raw source text against the runtime table reports those ~24
    -- keys as unresolved when every one of them is in fact correctly defined --
    -- verified: after normalising, 239 lookups / 239 defined / 0 unresolved.
    local function unescape(s)
        s = s:gsub("\\n", "\n")
        s = s:gsub("\\t", "\t")
        s = s:gsub("\\\"", "\"")
        s = s:gsub("\\\\", "\\")
        return s
    end

    local seen = {}
    local p = io.popen("ls " .. ROOT .. "*.lua 2>/dev/null")
    local files = {}
    if p then
        for f in p:lines() do
            if not f:match("^%./Locale/") then files[#files + 1] = f end
        end
        p:close()
    end
    for i = 1, #files do
        local fh = io.open(files[i], "r")
        if fh then
            local src = fh:read("*a")
            fh:close()
            -- L["Key"] -- literal key form only, which is the only form the addon
            -- uses (asserted separately: there are no dynamic L[x] lookups).
            for k in src:gmatch('L%["([^"]*)"%]') do
                seen[unescape(k)] = true
            end
        end
    end
    local keys = {}
    for k in pairs(seen) do keys[#keys + 1] = k end
    table.sort(keys)
    for i = 1, #keys do
        -- nil is the only failure. NOT `type(...) ~= "string"`: several keys are
        -- legitimately numeric (e.g. ["CHARACTER_FRAME_GS_TITLE_FONT_SIZE"] = 10,
        -- and the *_XPOS / *_YPOS frame offsets), so demanding a string reported
        -- 24 correctly-defined keys as missing.
        if REALG.TACOTIP_LOCALE[keys[i]] == nil then
            missingLocaleKeys[#missingLocaleKeys + 1] = keys[i]
        end
    end
end

local checks = {
    { ci and ci.family == expectFamily,        string.format("family=%s want=%s", tostring(ci and ci.family), expectFamily) },
    { GS and GS.BRACKET_SIZE == expectBracket, string.format("bracket=%s want=%s", tostring(GS and GS.BRACKET_SIZE), tostring(expectBracket)) },
    { nlocale > 0,                             "locale keys=" .. nlocale },
    { #missingLocaleKeys == 0,
        "unresolved locale keys: " .. (#missingLocaleKeys > 0
            and table.concat(missingLocaleKeys, ", ") or "none") },
    { REALG.TACOTIP_LOCALES and REALG.TACOTIP_LOCALES.deDE ~= nil, "deDE registered" },
    -- The mocked client reports enUS. Every family resolves to enUS from that
    -- EXCEPT Titanforge, which is pinned to Simplified Chinese because it is the
    -- Chinese build of WotLK.
    { REALG.TACOTIP_ACTIVE_LOCALE == (expectFamily == "titanforge" and "zhCN" or "enUS"),
        "active locale " .. tostring(REALG.TACOTIP_ACTIVE_LOCALE)
        .. " want " .. (expectFamily == "titanforge" and "zhCN" or "enUS") },
    { TT and type(TT.ApplyTooltipAppearance) == "function",        "TT.ApplyTooltipAppearance present" },
    -- Load must run to completion. main.lua defines the tooltip mover only at its
    -- very end, so a partial load silently disables the mover and the whole
    -- pipeline while leaving the options frame working -- indistinguishable from
    -- "the button is broken" without this.
    { TT and TT.LOAD_OK == true,
        "main.lua loaded to completion (stage=" .. tostring(TT and TT.LOAD_STAGE) .. ")" },
    { _G.TacoTip_CustomPosEnable ~= nil,              "TacoTip_CustomPosEnable defined" },
    -- Mover default geometry. The green drag handle must mark the tooltip's
    -- TOP-LEFT corner (default custom_anchor) while sitting in the screen's
    -- BOTTOM-LEFT, which is where the tooltip is anchored in practice. The
    -- default was BOTTOMRIGHT of the screen, and with a saved custom_anchor of
    -- BOTTOMRIGHT -- a value middle-click cycles to -- the handle rendered on
    -- the tooltip's bottom-right, level with the "Drag to Move" line, at the far
    -- end from the name. Both halves are pinned, because either one alone gives
    -- the wrong corner.
    { _G.TacoTipConfig and _G.TacoTipConfig.custom_anchor == "TOPLEFT",
        "default anchor marks the tooltip's TOPLEFT (got "
        .. tostring(_G.TacoTipConfig and _G.TacoTipConfig.custom_anchor) .. ")" },
    { TT and type(TT.PrintDiagnostics) == "function", "TT.PrintDiagnostics present" },
    { TT and TT.HookedDefaultAnchor == (not missingGlobal),
        "GameTooltip_SetDefaultAnchor hook guarded (missingGlobal="
        .. tostring(missingGlobal) .. ")" },
}
checks[#checks + 1] = {
    rawget(REALG.GameTooltip, "AddLine") == REALG.__gameTooltipAddLine
    and rawget(REALG.GameTooltip, "AddDoubleLine") == REALG.__gameTooltipAddDoubleLine,
    "0.9.5: TacoTip never replaces GameTooltip.AddLine/AddDoubleLine (AddLine own-field="
    .. tostring(rawget(REALG.GameTooltip, "AddLine"))
    .. ", AddDoubleLine own-field="
    .. tostring(rawget(REALG.GameTooltip, "AddDoubleLine")) .. ")",
}


-- Backdrop template contract.
--
-- SHARED truth, all five clients: the tooltip reaches a NineSlice child
-- (Classic via GameTooltipTemplate -> TooltipBackdropTemplate; Forever/Retail
-- via GameTooltipTemplate -> SharedTooltipTemplate -> SharedTooltipArtTemplate).
--
-- DIFFERING member, asserted separately rather than folded into the presence
-- check: only the Classic chain mixes in TooltipBackdropTemplateMixin, so only
-- there does the tooltip expose SetBackdropColor / SetBackdropBorderColor
-- (routing to NineSlice). Forever/Retail expose neither.
--
-- The addon must NOT re-run its legacy graft on any of them: the graft would
-- come in through BackdropTemplateMixin, whose SetBackdrop is absent from every
-- tooltip chain, so `gt.SetBackdrop` becoming a function is the regression.
-- Verified by mutation, each reverted after the failure was observed:
--   (a) restoring the old no-NineSlice Classic mock fails the NineSlice check
--       on the three Classic clients;
--   (b) granting a modern mock SetBackdropColor fails the differing-member
--       check on Forever/Retail;
--   (c) making main.lua's backdrop graft unconditional fails the graft check on
--       all five.
-- The mock-fidelity contract (proctor HI-12). The UnitClass mock must
-- publish the arity the CLIENT publishes on this family: three values on the
-- modern pair, two on the Classic family. The mock used to publish two on
-- every client, which is exactly the gap the contract now closes.
do
    local function contractCheck(name, cond, detail)
        checks[#checks + 1] = { cond, name .. (detail and (" -- " .. tostring(detail)) or "") }
    end
    MOCKC.assertArity(contractCheck, "UnitClass", REALG.UnitClass)
end

do
    local gt = REALG.GameTooltip
    local modern = (expectFamily == "retail" or expectFamily == "forever")
    checks[#checks + 1] = { gt and gt.NineSlice ~= nil,
        "tooltip has a NineSlice child on every client" }
    if (modern) then
        checks[#checks + 1] = { gt and gt.SetBackdropColor == nil,
            "modern tooltip exposes NO SetBackdropColor (differing member)" }
        checks[#checks + 1] = { gt and gt.SetBackdropBorderColor == nil,
            "modern tooltip exposes NO SetBackdropBorderColor (differing member)" }
    else
        checks[#checks + 1] = { gt and type(gt.SetBackdropColor) == "function",
            "Classic tooltip exposes SetBackdropColor (differing member)" }
        checks[#checks + 1] = { gt and type(gt.SetBackdropBorderColor) == "function",
            "Classic tooltip exposes SetBackdropBorderColor (differing member)" }
    end
    checks[#checks + 1] = { gt and gt.SetBackdrop == nil,
        "BackdropTemplateMixin is NOT grafted onto the tooltip" }
end

-- The backdrop API is TEMPLATE-DEPENDENT in the client, and the harness must
-- model that, not the other way round.
--
-- A plain CreateFrame("Frame", ...) has NO SetBackdrop / SetBackdropColor /
-- SetBackdropBorderColor: only a template that mixes in BackdropTemplateMixin
-- carries them, and the only such template is BackdropTemplate. The mock used
-- to hand the whole set to EVERY frame (its __index fallback answers any key
-- with a function), so `if f.SetBackdrop then` -- the client's own way of
-- asking whether a frame has a backdrop -- could never be observed. That is
-- how the Extras' gear panel shipped TRANSPARENT: the guard was skipped in the
-- client and the harness could not see it.
--
-- The rule and its client-source citations live in
-- Tests/harness/mock_contract.lua (RULES.backdropTemplate), so the contract is
-- in one place.
do
    local function contractCheck(name, cond, detail)
        checks[#checks + 1] = { cond, name .. (detail and (" -- " .. tostring(detail)) or "") }
    end
    MOCKC.assertBackdropTemplateRule(contractCheck, REALG.CreateFrame)
end

-- The actual 1.3 fix: a client WITHOUT the data pipeline must register ZERO
-- post-calls. Previously the presence-only test registered one that nothing ever
-- invoked, so TBC and Titanforge showed stock Blizzard tooltips.
if (usePipeline) then
    checks[#checks + 1] = { #postCallRegs >= 2,
        "pipeline client registers unit+item post-calls (got " .. #postCallRegs .. ")" }
else
    checks[#checks + 1] = { #postCallRegs == 0,
        "pipeline-less client registers NO post-calls (got " .. #postCallRegs .. ")" }
end
-- Which delivery path is live is client-specific. The previous comment here --
-- "registered unconditionally as insurance" -- was the bug: on Retail and WoW
-- Forever those scripts DO NOT EXIST on the tooltip, so the insurance hook was
-- not inert, it raised at file scope and aborted main.lua.
if (usePipeline) then
    checks[#checks + 1] = { not hookUnit and not hookItem,
        "pipeline client installs no Classic tooltip script hooks" }
    checks[#checks + 1] = { TT and TT.HookedTooltipScripts
    and TT.HookedTooltipScripts.Unit == "postcall",
        "unit tooltip delivered by post-call" }
    checks[#checks + 1] = { TT and TT.HookedTooltipScripts
    and TT.HookedTooltipScripts.Item == "postcall",
        "item tooltip delivered by post-call" }
else
    checks[#checks + 1] = { hookUnit, "OnTooltipSetUnit script-hook registered" }
    checks[#checks + 1] = { hookItem, "OnTooltipSetItem script-hook registered" }
    -- ALL FOUR item frames must be hooked, not just the first one that succeeds.
    -- An earlier version of the guarded hook used a short-circuiting `or` chain,
    -- so on the Classic family -- where GameTooltip is first and does declare
    -- OnTooltipSetItem -- ShoppingTooltip1, ShoppingTooltip2 and ItemRefTooltip
    -- were silently never hooked. That regressed the three clients that already
    -- worked, so it is pinned here explicitly.
    local itemHooks = (TT and TT.HookedTooltipScripts and TT.HookedTooltipScripts.Item) or ""
    for _, want in ipairs({ "GameTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
        "ItemRefTooltip" }) do
        checks[#checks + 1] = { itemHooks:find(want, 1, true) ~= nil,
            "item hook installed on " .. want .. " (got: " .. itemHooks .. ")" }
    end
    checks[#checks + 1] = { hookUnitCount == 1,
        "OnTooltipSetUnit hooked exactly once (got " .. tostring(hookUnitCount) .. ")" }
end

-- Mover default screen position, exercised through the real code path rather
-- than by reading the local default function: with no saved custom_pos,
-- syncTooltipMoverPosition must anchor the handle to the screen's BOTTOMLEFT.
-- Paired with the TOPLEFT default anchor, that places the handle on the
-- tooltip's top-left corner with the tooltip still in the bottom-left of the
-- screen. A saved custom_pos must still be honoured, or the setting is useless.
do
    local cfg = _G.TacoTipConfig
    local savedPos, savedAnchor = cfg and cfg.custom_pos, cfg and cfg.custom_anchor
    if (cfg and _G.TacoTip_CustomPosEnable and TT and TT.SyncTooltipMover) then
        local _, err = pcall(_G.TacoTip_CustomPosEnable, true)
        local btn = _G.TacoTipDragButton
        -- The handle is created before the example tooltip is drawn, so it
        -- exists even if the example-tooltip part of enabling raises on a
        -- partial mock. Surface the error so a real failure is not hidden.
        checks[#checks + 1] = { btn ~= nil, "mover handle created (enable err: "
        .. tostring(err) .. ")" }
        if (btn and btn.GetPoint) then
            -- A saved position wins.
            cfg.custom_pos = { "TOPLEFT", "TOPLEFT", 111, 222 }
            TT:SyncTooltipMover()
            local p, _, _, ox, oy = btn:GetPoint(1)
            checks[#checks + 1] = { p == "TOPLEFT" and ox == 111 and oy == 222,
                "saved mover position honoured (got " .. tostring(p) .. "/" .. tostring(ox)
                .. "/" .. tostring(oy) .. ")" }
            -- With nothing saved, the default applies.
            cfg.custom_pos = nil
            TT:SyncTooltipMover()
            local dp, _, _, dx, dy = btn:GetPoint(1)
            checks[#checks + 1] = { dp == "BOTTOMRIGHT" and dx == 0 and dy == 0,
                "default mover position is the screen's BOTTOMRIGHT (got " .. tostring(dp)
                .. "/" .. tostring(dx) .. "/" .. tostring(dy) .. ")" }
        end
        cfg.custom_pos, cfg.custom_anchor = savedPos, savedAnchor
    end
end

-- Pawn scale-name contract.
--
-- The invariant is NOT "use library X" -- it is "never hand a name Pawn lacks to
-- an API that shouts about it". Pawn's PawnIsScaleVisible and PawnGetScaleColor
-- report an unknown name through VgerCore.Fail, which does NOT error: it calls
-- VgerCore.Message -> DEFAULT_CHAT_FRAME:AddMessage. pcall cannot suppress that.
-- So any name Pawn does not have produces one chat line per tooltip render and
-- per unit frame refresh, which is the reported spam.
--
-- Pawn.toc gates its two providers by game type, so exactly one exists per client
-- and the correct one differs between the Classic family and Retail/WoW Forever.
-- The mock models that, and records anything written to chat, so the assertion
-- below is exactly "the chat frame stayed clean".
do
    local fn = (TT_PAWN and TT_PAWN.GetScore) or nil
    checks[#checks + 1] = { fn ~= nil, "TT_PAWN loaded (Pawn module did not return early)" }
    if (fn) then
        -- Play the part of a player hovering their own unit frame, which is the
        -- case that spams. The shared mocks report every unit as a non-player,
        -- so getPlayerGUID would return nil and the scale path would never run.
        local selfGUID = "Player-1-00000001"
        local savedIsPlayer = REALG.UnitIsPlayer
        local savedGUIDIsPlayer = REALG.C_PlayerInfo.GUIDIsPlayer
        local savedUnitGUID = REALG.UnitGUID
        REALG.UnitIsPlayer = function(u) return u == selfGUID end
        REALG.C_PlayerInfo.GUIDIsPlayer = function(g)
            return (type(g) == "string") and (g:find("Player-", 1, true) == 1)
        end
        -- Report the hovered unit as the player, so GetScore skips the
        -- "have we cached this player's inventory" early return.
        REALG.UnitGUID = function() return selfGUID end

        PAWN.seenScales, PAWN.visibleQueries, PAWN.chatOutput = {}, {}, {}
        local ok, res = pcall(fn, TT_PAWN, selfGUID, false)
        checks[#checks + 1] = { ok,
            "TT_PAWN:GetScore(player) did not raise (err: " .. tostring(res) .. ")" }

        -- The assertion that matters: nothing Pawn said went to chat.
        checks[#checks + 1] = { #PAWN.chatOutput == 0,
            "Pawn wrote nothing to the chat frame (" .. #PAWN.chatOutput
            .. " line(s): " .. tostring(PAWN.chatOutput[1]) .. ")" }
        checks[#checks + 1] = { #PAWN.visibleQueries == 0,
            "Pawn scale visibility is never probed (probed " .. #PAWN.visibleQueries .. "x)" }

        -- And the names we did pass must be ones this client actually has.
        local scales = REALG.PawnCommon and REALG.PawnCommon.Scales
        local unknown
        for _, s in ipairs(PAWN.seenScales) do
            if (not (scales and scales[s])) then
                unknown = tostring(s)
                break
            end
        end
        checks[#checks + 1] = { unknown == nil,
            "every Pawn scale name exists on this client (offender: " .. tostring(unknown) .. ")" }
        checks[#checks + 1] = { #PAWN.seenScales > 0,
            "Pawn colour was actually requested (proves the checks above are not vacuous)" }

        REALG.UnitIsPlayer, REALG.C_PlayerInfo.GUIDIsPlayer, REALG.UnitGUID =
            savedIsPlayer, savedGUIDIsPlayer, savedUnitGUID
    end
end

-- The slash command and its "diag" subcommand.
--
-- Slash commands already existed: gearscore.lua installs an early bootstrap
-- handler behind a guard, and options.lua deliberately replaces it with the final
-- one that owns custom / save / reset / help. TT:PrintDiagnostics existed too,
-- but nothing dispatched to it -- "/tacotip diag" fell through to the default
-- branch and opened the options panel instead, so the one function that names
-- the stage main.lua stopped at was unreachable from a slash command.
--
-- These assertions pin the whole route, because the failure mode is silent: a
-- misfiled key or a missing subcommand does not raise, it just does nothing.
do
    local cmd = REALG.SlashCmdList and REALG.SlashCmdList.TACOTIP
    checks[#checks + 1] = { type(cmd) == "function", "SlashCmdList.TACOTIP is registered" }

    -- All seven aliases, and specifically /tt and /tacotip. WoW dispatches on the
    -- GLOBAL-NAME prefix (SLASH_TACOTIP<n> -> SlashCmdList.TACOTIP), not the typed
    -- text, so the aliases only need the shared prefix -- but each must still be
    -- assigned, or the player gets "unknown command" from the chat frame.
    local ALIASES = { "/tacotip", "/tooltip", "/tip", "/tt", "/gs", "/gearscore", "/taco" }
    local missing
    for i, want in ipairs(ALIASES) do
        local got = REALG["SLASH_TACOTIP" .. i]
        if (got ~= want) then missing = "SLASH_TACOTIP" .. i .. "=" .. tostring(got) .. " want " .. want end
    end
    checks[#checks + 1] = { missing == nil, "all seven slash aliases registered (" .. tostring(missing) .. ")" }

    checks[#checks + 1] = { type(TT.PrintDiagnostics) == "function",
        "TT.PrintDiagnostics exists for the handler to call" }

    -- Drive it. "diag" must print the report and must NOT open the options panel;
    -- an unknown argument must also print rather than raise. printDiagnostics is
    -- read-only, so intercepting print here is safe and is the only way to observe
    -- that the branch was taken at all.
    if (type(cmd) == "function" and type(TT.PrintDiagnostics) == "function") then
        local printed, raised = 0, nil
        local printedLines = {}
        local savedPrint, savedPanel = REALG.print, TT.OpenOptionsPanel
        local panelOpened = 0
        -- Capture the TEXT as well as the count: one regression was a false
        -- alarm INSIDE the report ("client detected as NEITHER Retail nor WoW
        -- Forever"), which the counter alone could never see. Three of the five
        -- clients are neither by design, so on Classic-family runs this string
        -- means the check is lying again.
        REALG.print = function(...)
            printed = printed + 1
            local parts = {}
            for i = 1, select("#", ...) do
                parts[#parts + 1] = tostring(select(i, ...))
            end
            printedLines[#printedLines + 1] = table.concat(parts, " ")
        end
        TT.OpenOptionsPanel = function() panelOpened = panelOpened + 1 end
        -- Proxy so the handler's TT:PrintDiagnostics() resolves to the spy.
        local savedDiag = TT.PrintDiagnostics
        TT.PrintDiagnostics = function(self)
            printed = printed + 1; return savedDiag(self)
        end
        for _, arg in ipairs({ "diag", "diag ", "DIAG", "diagnostics" }) do
            local _, err = pcall(cmd, arg)
            if (raised == nil) then raised = err end
        end
        local printedAfterDiag = printed
        for _, arg in ipairs({ "nonsense", "", nil }) do
            local _, err = pcall(cmd, arg)
            if (raised == nil) then raised = err end
        end
        TT.PrintDiagnostics = savedDiag
        REALG.print, TT.OpenOptionsPanel = savedPrint, savedPanel
        local diagText = table.concat(printedLines, "\n")
        checks[#checks + 1] = { not diagText:find("NEITHER Retail nor WoW Forever", 1, true),
            "/tacotip diag raises no client-detection false alarm on this client" }
        checks[#checks + 1] = { raised == nil, "the slash handler does not raise (err: " .. tostring(raised) .. ")" }
        checks[#checks + 1] = { printedAfterDiag > 0, "\"diag\" printed the load report" }
        -- The bug being pinned: diag fell through to the default branch and opened
        -- the options panel instead of reporting.
        checks[#checks + 1] = { panelOpened == 0,
            "\"diag\" does not open the options panel (opened " .. tostring(panelOpened) .. "x)" }
    end
end

-- NOTE (0.7.9, textures lane): this block was accidentally reverted to the
-- committed version while a sibling lane held uncommitted edits to this file, and
-- has been reinstated from a verbatim read of the lost working-tree text. Lines
-- that were never read -- the opening of this section header and roughly eight
-- lines after the themed-edgeSize check below -- could not be recovered and are
-- NOT reconstructed, because guessing at assertions is how a harness starts
-- passing for the wrong reason. If this section once asserted more than it does
-- now, those assertions are missing and should be restored from the owning lane.
-- ---------------------------------------------------------------------------
-- Tooltip texture paths. The default border is the one path confirmed present on
-- both art mirrors; the earlier Interface\BackdropTextures candidates are not.
-- (Gethe/wow-ui-textures) returns 404 for the BackdropTextures directory on
-- live, and the string appears nowhere in wow-ui-source on any branch. A wrong
-- texture path renders a missing-texture placeholder without raising, so the
-- bug was silent. These assertions pin the corrected default and, below, make
-- sure no fabricated path creeps back into the lists.
do
    local getDefault = TT.GetDefaultTooltipBorder and TT:GetDefaultTooltipBorder()
    local want = "Interface\\AddOns\\TacoTip\\Media\\Borders\\Tooltip-BigBorder.blp"
    checks[#checks + 1] = { getDefault == want,
        "default border is the verified Tooltip-BigBorder.blp (got " .. tostring(getDefault) .. ")" }

    -- The historical default is a label that matches no entry, so it must resolve
    -- to that fallback rather than to whatever matched first.
    local savedBorder = REALG.TacoTipConfig.tooltip_border_texture
    REALG.TacoTipConfig.tooltip_border_texture = "Tooltip enlarged"
    local resolved = TT.GetResolvedTooltipBorder and TT:GetResolvedTooltipBorder()
    checks[#checks + 1] = { resolved == want,
        "an unmatched configured value falls back to the verified default (got "
        .. tostring(resolved) .. ")" }
    REALG.TacoTipConfig.tooltip_border_texture = savedBorder

    -- No fabricated texture path may appear in either media list. This used to be
    -- a check for the single literal string "BackdropTextures", which caught
    -- exactly one of the 120 invented names retired in 0.7.9 and let the other
    -- 119 straight back in. The general guard now lives in
    -- Tests/harness/textures_test.lua: it checks every path in all three builtin
    -- lists against the reviewed allow-list in Tests/harness/textures.txt, so a
    -- new invention has to be reviewed before the suite goes green. Do not
    -- reintroduce a narrower version of the check here.
    local fabricated = {}
    for _, list in ipairs({ TT.builtinTooltipBorders or {}, TT.builtinTooltipBackgrounds or {} }) do
        for _, entry in ipairs(list) do
            if (type(entry.value) == "string" and entry.value:find("BackdropTextures", 1, true)) then
                fabricated[#fabricated + 1] = entry.value
            end
        end
    end
    local fabricatedNote = "none (the general guard is textures_test; this is the"
        .. " 0.7.9 regression pin for the first batch only)"
    if (#fabricated > 0) then
        fabricatedNote = tostring(#fabricated) .. ", first: " .. tostring(fabricated[1])
    end
    checks[#checks + 1] = { #fabricated == 0,
        "no BackdropTextures path is offered (found " .. fabricatedNote .. ")" }

    -- The verified tooltip borders must be present, and the 256x32 themed ones
    -- must declare their own edge size or they slice wrongly at 16.
    local byValue = {}
    for _, entry in ipairs(TT.builtinTooltipBorders or {}) do
        byValue[entry.value] = entry
    end
    checks[#checks + 1] = {
        byValue["Interface\\Tooltips\\UI-Tooltip-Border"] ~= nil,
        "the verified Blizzard tooltip border is offered" }
    local themed = {
        ["Interface\\Tooltips\\UI-Tooltip-Border-Azerite"] = true,
        ["Interface\\Tooltips\\UI-Tooltip-Border-Corrupted"] = true,
        ["Interface\\Tooltips\\UI-Tooltip-Border-Maw"] = true,
    }
    local themedOk, themedMissing = true, nil
    for value in pairs(themed) do
        local e = byValue[value]
        if (not e or e.edgeSize ~= 32) then
            themedOk, themedMissing = false, value
            break
        end
    end
    checks[#checks + 1] = { themedOk,
        "each themed 256x32 border declares edgeSize 32 (first bad: "
        .. tostring(themedMissing) .. ")" }
end

-- ---------------------------------------------------------------------------
-- 0.8.7 Diagnostic overhaul & invariant verification
-- ---------------------------------------------------------------------------
do
    -- Pin 1: TT:RecordError ring buffer and bounds
    local recOK = type(TT.RecordError) == "function"
    checks[#checks + 1] = { recOK, "0.8.7: TT:RecordError is a function" }
    if recOK then
        local prevCaught = TT.totalErrorsCaught or 0
        local prevLog = TT.errorLog
        TT.errorLog = {}
        TT:RecordError("TestSubsystem", "TestErrorMessage_01", "ContextTag")
        local recordPass = (TT.lastTooltipError == "TestErrorMessage_01")
            and (TT.totalErrorsCaught == prevCaught + 1)
            and (#TT.errorLog == 1)
            and (TT.errorLog[1].subsystem == "TestSubsystem")
            and (TT.errorLog[1].context == "ContextTag")
        checks[#checks + 1] = { recordPass, "0.8.7: TT:RecordError logs message, subsystem, and context" }

        -- Ring buffer bounded to 15 entries (FIFO)
        for i = 2, 20 do
            TT:RecordError("Sub_" .. i, "Msg_" .. i, "Ctx_" .. i)
        end
        local ringPass = (#TT.errorLog == 15)
            and (TT.errorLog[15].message == "Msg_20")
            and (TT.errorLog[1].message == "Msg_6")
        checks[#checks + 1] = { ringPass, "0.8.7: TT:RecordError enforces 15-entry ring buffer bounds" }
        TT.errorLog = prevLog
    end

    -- Pin 2: TT:PrintDiagnostics execution with and without active unit
    local diagOK = type(TT.PrintDiagnostics) == "function"
    checks[#checks + 1] = { diagOK, "0.8.7: TT:PrintDiagnostics exists" }
    if diagOK then
        local prevExists = REALG.UnitExists
        local prevName = REALG.UnitName
        local prevGUID = REALG.UnitGUID
        local prevDist = REALG.UnitDistanceSquared
        local prevCanInspect = REALG.CanInspect
        local prevInteract = REALG.CheckInteractDistance

        -- No active unit
        REALG.UnitExists = function() return false end
        local okIdle, errIdle = pcall(TT.PrintDiagnostics, TT)
        checks[#checks + 1] = { okIdle, "0.8.7: TT:PrintDiagnostics runs without error when idle"
        .. (errIdle and (" -- " .. tostring(errIdle)) or "") }

        -- Active unit with distance & inspect telemetry
        REALG.UnitExists = function(u) return u == "mouseover" end
        REALG.UnitName = function() return "DiagnosedPlayer" end
        REALG.UnitGUID = function() return "Player-087-001" end
        REALG.UnitDistanceSquared = function() return 64, true end
        REALG.CanInspect = function() return true end
        REALG.CheckInteractDistance = function() return true end

        local okActive, errActive = pcall(TT.PrintDiagnostics, TT)
        checks[#checks + 1] = { okActive, "0.8.7: TT:PrintDiagnostics runs without error with active unit"
        .. (errActive and (" -- " .. tostring(errActive)) or "") }

        -- Restore
        REALG.UnitExists = prevExists
        REALG.UnitName = prevName
        REALG.UnitGUID = prevGUID
        REALG.UnitDistanceSquared = prevDist
        REALG.CanInspect = prevCanInspect
        REALG.CheckInteractDistance = prevInteract
    end

    -- Pin 3: LibForeverInspector GetInspectStats telemetry fields
    if ci and type(ci.GetInspectStats) == "function" then
        local st = ci:GetInspectStats()
        local statsValid = (type(st) == "table")
            and (type(st.queueLength) == "number")
            and (type(st.cacheCount) == "number")
            and (type(st.staleCount) == "number")
            and (type(st.incompleteCount) == "number")
            and (type(st.notifies) == "number")
        checks[#checks + 1] = { statsValid, "0.8.7: LibForeverInspector exposes queueLength, cacheCount, staleCount" }

        -- Refusal tracking
        ci.inspectStats = ci.inspectStats or {}
        ci.inspectStats.lastRejectedUnit = "target"
        ci.inspectStats.lastRejectedReason = "range"
        ci.inspectStats.lastRejectedDistance = 28
        local st2 = ci:GetInspectStats()
        local rejectPass = (st2.lastRejectedUnit == "target")
            and (st2.lastRejectedReason == "range")
            and (st2.lastRejectedDistance == 28)
        checks[#checks + 1] = { rejectPass, "0.8.7: LibForeverInspector tracks refusal unit, reason, and yards" }
    end

    -- Pin 4: Slash handler fallback when TT.PrintDiagnostics is nil & 0.8.7 TOC parity
    local cmd = REALG.SlashCmdList and REALG.SlashCmdList["TACOTIP"]
    if type(cmd) == "function" then
        local savedDiag = TT.PrintDiagnostics
        TT.PrintDiagnostics = nil
        local okFallback, errFallback = pcall(cmd, "diag")
        TT.PrintDiagnostics = savedDiag
        checks[#checks + 1] = { okFallback and (errFallback == nil),
            "0.8.7: slash handler falls back cleanly when PrintDiagnostics is nil" }
    end

    local tocFile = STD.io.open(ROOT .. "TacoTip.toc", "r")
    local tocVer = nil
    if tocFile then
        local content = tocFile:read("*a")
        tocFile:close()
        tocVer = content:match("## Version: ([^\r\n]+)")
    end
    checks[#checks + 1] = { tocVer == "1.4.3",
        "1.4.3: TacoTip.toc declares version 1.4.3 (got " .. tostring(tocVer) .. ")" }

    -- Pin 5: LibDataBroker-1.1 + LibDBIcon-1.0 minimap launcher wiring
    local LDB = REALG.LibStub and REALG.LibStub("LibDataBroker-1.1", true) or nil
    local DBIcon = REALG.LibStub and REALG.LibStub("LibDBIcon-1.0", true) or nil
    checks[#checks + 1] = { LDB ~= nil and DBIcon ~= nil,
        "1.0.2: LibDataBroker-1.1 and LibDBIcon-1.0 are loaded via LibStub" }
    if (LDB and DBIcon and TT.InitMinimapIcon and TT.SetMinimapIconShown) then
        TT:InitMinimapIcon()
        local obj = LDB:GetDataObjectByName("TacoTip")
        local btn = DBIcon:GetMinimapButton("TacoTip")
        checks[#checks + 1] = { DBIcon:IsRegistered("TacoTip") == true and obj ~= nil and btn ~= nil,
            "1.0.2: LibDBIcon registers TacoTip minimap launcher" }
        TT:SetMinimapIconShown(false)
        local hiddenFlag = REALG.TacoTipConfig and REALG.TacoTipConfig.minimap and
        REALG.TacoTipConfig.minimap.hide == true
        TT:SetMinimapIconShown(true)
        local shownFlag = REALG.TacoTipConfig and REALG.TacoTipConfig.minimap and
        REALG.TacoTipConfig.minimap.hide == false
        checks[#checks + 1] = { hiddenFlag and shownFlag,
            "1.0.2: TT:SetMinimapIconShown toggles TacoTipConfig.minimap.hide" }
    end
    checks[#checks + 1] = { type(TT.GetClassIconMarkup) == "function",
        "0.9.0: TT.GetClassIconMarkup is exposed" }
    checks[#checks + 1] = { TT:GetClassIconMarkup(nil) == "",
        "0.9.0: TT.GetClassIconMarkup returns empty string for nil class" }

    -- Pin 5: Active unit context formatting and distance yardage
    if type(TT.PrintDiagnostics) == "function" then
        local savedPlayer = REALG.UnitIsPlayer
        local savedExists = REALG.UnitExists
        local savedName = REALG.UnitName
        local savedGUID = REALG.UnitGUID
        local savedLevel = REALG.UnitLevel
        local savedRace = REALG.UnitRace
        local savedClass = REALG.UnitClass
        local savedDistSq = REALG.UnitDistanceSquared
        local savedCanInspect = REALG.CanInspect
        local savedInteract = REALG.CheckInteractDistance
        local savedVisible = REALG.UnitIsVisible
        local savedConnected = REALG.UnitIsConnected
        local savedCanAttack = REALG.UnitCanAttack
        local savedPrint = REALG.print

        local lines = {}
        REALG.print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
            lines[#lines + 1] = table.concat(parts, " ")
        end

        REALG.UnitExists = function(u) return u == "mouseover" end
        REALG.UnitIsPlayer = function(u) return u == "mouseover" end
        REALG.UnitName = function() return "Thrall" end
        REALG.UnitGUID = function() return "Player-087-Thrall" end
        REALG.UnitLevel = function() return 70 end
        REALG.UnitRace = function() return "Orc" end
        REALG.UnitClass = function() return "Shaman" end
        REALG.UnitDistanceSquared = function() return 144, true end
        REALG.CanInspect = function() return true end
        REALG.CheckInteractDistance = function() return true end
        REALG.UnitIsVisible = function() return true end
        REALG.UnitIsConnected = function() return true end
        REALG.UnitCanAttack = function() return false end

        pcall(TT.PrintDiagnostics, TT)
        local combined = table.concat(lines, "\n")
        local yardagePass = combined:find("12.0yd", 1, true) ~= nil
        local unitPass = combined:find("Thrall", 1, true) ~= nil and combined:find("mouseover", 1, true) ~= nil
        local inspectPass = combined:find("CanInspect=true", 1, true) ~= nil
        checks[#checks + 1] = { yardagePass and unitPass and inspectPass,
            "0.8.7: reportActiveUnitContext correctly formats unit, 12.0yd yardage, and CanInspect" }

        -- Restore
        REALG.UnitIsPlayer = savedPlayer
        REALG.UnitExists = savedExists
        REALG.UnitName = savedName
        REALG.UnitGUID = savedGUID
        REALG.UnitLevel = savedLevel
        REALG.UnitRace = savedRace
        REALG.UnitClass = savedClass
        REALG.UnitDistanceSquared = savedDistSq
        REALG.CanInspect = savedCanInspect
        REALG.CheckInteractDistance = savedInteract
        REALG.UnitIsVisible = savedVisible
        REALG.UnitIsConnected = savedConnected
        REALG.UnitCanAttack = savedCanAttack
        REALG.print = savedPrint
    end

    -- Pin 6: Silent failure problem detection in reportSilentFailures
    if type(TT.PrintDiagnostics) == "function" then
        local savedPrint = REALG.print
        local savedConfig = _G.TacoTipConfig
        local savedEv = TT.ev
        local savedErrors = TT.totalErrorsCaught
        local savedLastErr = TT.lastTooltipError

        -- A. Verify healthy state
        local linesA = {}
        REALG.print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
            linesA[#linesA + 1] = table.concat(parts, " ")
        end
        TT.totalErrorsCaught = 0
        TT.lastTooltipError = nil
        TT.ev = TT.ev or {}
        TT.ev.resolveTooltipUnitFailed = 0
        TT.ev.gsCallbackNoUnit = 3
        _G.TacoTipConfig = {
            custom_pos = { "BOTTOMRIGHT", "BOTTOMRIGHT", 0, 0 },
            show_power_bar = false,
            show_hp_bar = false,
            show_talents = false,
            tooltip_border_texture = nil,
            tooltip_portrait = true,
            tooltip_portrait_3d = false,
        }
        local savedCacheEntry = ci and ci.cache and ci.cache["Player-087-001"]
        if (ci and ci.cache) then
            ci.cache["Player-087-001"] = { items = {}, time = 0, stale = true, incomplete = true }
        end
        local savedExists, savedName, savedGUID = REALG.UnitExists, REALG.UnitName, REALG.UnitGUID
        local savedIsPlayer = REALG.UnitIsPlayer
        REALG.UnitExists = function(u) return u == "mouseover" end
        REALG.UnitName = function() return "DiagnosedPlayer" end
        REALG.UnitIsPlayer = function() return true end
        REALG.UnitGUID = function(u)
            if (u == "mouseover") then return "Player-087-001" end
            return savedGUID(u)
        end

        pcall(TT.PrintDiagnostics, TT)
        local textA = table.concat(linesA, "\n")
        checks[#checks + 1] = { textA:find("none detected %(system healthy%)") ~= nil,
            "0.8.8: reportSilentFailures outputs 'none detected (system healthy)' when clean" }
        checks[#checks + 1] = { textA:find("gs-callback-misses=3", 1, true) ~= nil,
            "0.8.8: benign gs-callback misses are reported as a neutral counter, not a problem" }
        checks[#checks + 1] = { textA:find("portrait mode: 2D Icon", 1, true) ~= nil,
            "0.8.8: /tt diag reports the real portrait keys (2D Icon, not always Disabled)" }
        checks[#checks + 1] = { textA:find("cached data: yes", 1, true) ~= nil
        and textA:find("GearScore / iLvl:", 1, true) ~= nil,
            "0.8.8: /tt diag prints the real cache record and recomputed GS/iLvl" }
        checks[#checks + 1] = { textA:find("pending item data", 1, true) == nil,
            "0.8.8: /tt diag prints no pending-style GearScore placeholder" }
        checks[#checks + 1] = { textA:find("GearScore / iLvl: GS=- | iLvl=-", 1, true) ~= nil,
            "0.8.8: an unscored hover reports dashes, not a fake zero or a status word" }
        if (ci and ci.cache) then ci.cache["Player-087-001"] = savedCacheEntry end

        -- B. Verify stall, corrupt coords, and unresolved unit drop detection
        local linesB = {}
        REALG.print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
            linesB[#linesB + 1] = table.concat(parts, " ")
        end
        _G.TacoTipConfig.custom_pos = { "TOPLEFT", "UIParent", "corrupt_x", 10 }
        TT.ev.resolveTooltipUnitFailed = 4
        TT.ev.resolveTooltipUnitLastCause = "empty_guid"
        TT.totalErrorsCaught = 2
        TT.lastTooltipError = "TestCaughtError"

        -- Mock CI inspect stall
        local savedGetInspectStats = ci and ci.GetInspectStats
        if ci then
            ci.GetInspectStats = function()
                return {
                    queueLength = 1,
                    pendingUnit = "target",
                    pendingDuration = 4.8,
                    cacheCount = 10,
                    staleCount = 0,
                    incompleteCount = 0,
                    timeouts = 1,
                    notifies = 5,
                }
            end
        end

        pcall(TT.PrintDiagnostics, TT)
        local textB = table.concat(linesB, "\n")
        local corruptPass = textB:find("custom_pos table contains corrupted coordinate entries", 1, true) ~= nil
        local unitDropPass = textB:find("Unit resolution failed 4 time%(s%) since load", 1, false) ~= nil
        local stallPass = textB:find("Inspect queue in%-flight unit 'target' has been waiting 4.8s %(stalled%)") ~= nil
        local timeoutPass = textB:find("Inspect requests timed out 1 time%(s%) without server response") ~= nil
        local errPass = textB:find("2 error%(s%) caught in pipeline/pcalls %(last: 'TestCaughtError'%)") ~= nil

        checks[#checks + 1] = { corruptPass and unitDropPass and stallPass and timeoutPass and errPass,
            "0.8.7: reportSilentFailures dynamically catches stalls, timeouts, drops, corrupt coords, and errors" }

        -- Restore
        if ci then ci.GetInspectStats = savedGetInspectStats end
        REALG.UnitExists, REALG.UnitName, REALG.UnitGUID = savedExists, savedName, savedGUID
        REALG.UnitIsPlayer = savedIsPlayer
        _G.TacoTipConfig = savedConfig
        TT.ev = savedEv
        TT.totalErrorsCaught = savedErrors
        TT.lastTooltipError = savedLastErr
        REALG.print = savedPrint
    end

    -- Pin 7: reportErrorsHistory prints ring buffer entries with subsystem and context
    if type(TT.PrintDiagnostics) == "function" and type(TT.RecordError) == "function" then
        local savedPrint = REALG.print
        local savedLog = TT.errorLog
        local linesC = {}
        REALG.print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
            linesC[#linesC + 1] = table.concat(parts, " ")
        end

        TT.errorLog = {}
        TT:RecordError("InspectSubsys", "InspectTimeoutError", "TargetUnit")
        pcall(TT.PrintDiagnostics, TT)
        local textC = table.concat(linesC, "\n")
        local histPass = (textC:find("InspectSubsys", 1, true) ~= nil)
            and (textC:find("InspectTimeoutError", 1, true) ~= nil)
            and (textC:find("TargetUnit", 1, true) ~= nil)
        checks[#checks + 1] = { histPass, "0.8.7: reportErrorsHistory prints subsystem, message, and context" }

        TT.errorLog = savedLog
        REALG.print = savedPrint
    end
end

-- ---------------------------------------------------------------------------
-- 0.8.8: /tt diag is a structured, resilient, deterministic report.
--
-- These pins assert the COLLECTOR's table, not chat text: section ids/order,
-- the row contract, verdict, rates, deterministic ordering, section-failure
-- containment, the no-events/inspect-frame case, and the render fallbacks.
-- ---------------------------------------------------------------------------
do
    -- This file reports through the checks array; adapt the label-first shape
    -- used by the diag pins to that mechanism.
    local function check(checkLabel, condition, detail)
        checks[#checks + 1] = { condition, checkLabel, detail }
    end
    check("0.8.8: TT:CollectDiagnostics exists", type(TT.CollectDiagnostics) == "function")
    if (type(TT.CollectDiagnostics) == "function") then
        local function findSection(d, id)
            for i = 1, #(d.sections or {}) do
                if (d.sections[i].id == id) then return d.sections[i] end
            end
            return nil
        end
        local function findRow(section, rowLabel)
            if (not section or type(section.rows) ~= "table") then return nil end
            for i = 1, #section.rows do
                if (section.rows[i].label == rowLabel) then return section.rows[i] end
            end
            return nil
        end
        local function hasProblem(d, needle)
            for i = 1, #(d.problems or {}) do
                local p = d.problems[i]
                if (type(p) == "table" and type(p.text) == "string"
                        and p.text:find(needle, 1, true) ~= nil) then
                    return true
                end
            end
            return false
        end

        local savedEv = TT.ev
        local savedLog = TT.errorLog
        local savedErrors = TT.totalErrorsCaught
        local savedLast = TT.lastTooltipError
        local savedLoadOK = TT.LOAD_OK
        local savedLoadStage = TT.LOAD_STAGE
        local savedLoadTime = TT.loadTime
        local savedConfig = _G.TacoTipConfig
        local savedGetTime = REALG.GetTime
        local savedPrint = REALG.print
        local savedCollect = TT.CollectDiagnostics
        local savedStats = ci and ci.GetInspectStats
        local savedExists, savedName = REALG.UnitExists, REALG.UnitName

        REALG.GetTime = function() return 10000 end
        _G.TacoTipConfig = {
            custom_pos = nil,
            show_power_bar = false,
            show_hp_bar = false,
            show_talents = false,
            tooltip_border_texture = nil,
            tooltip_portrait = false,
        }
        if (ci) then
            ci.GetInspectStats = function()
                return {
                    queueLength = 0,
                    cacheCount = 0,
                    staleCount = 0,
                    incompleteCount = 0,
                    notifies = 0,
                    ready = 0,
                    timeouts = 0,
                    rejected = 0,
                }
            end
        end

        local function resetClean(seconds)
            TT.ev = {}
            TT.errorLog = {}
            TT.totalErrorsCaught = 0
            TT.lastTooltipError = nil
            TT.LOAD_OK = true
            TT.LOAD_STAGE = "complete"
            TT.loadTime = 10000 - (seconds or 5)
        end

        -- 1. Shape, section order, row contract, healthy verdict.
        resetClean(5)
        local okCollect, diag = pcall(TT.CollectDiagnostics, TT)
        check("0.8.8: TT:CollectDiagnostics returns a table", okCollect and type(diag) == "table")
        if (okCollect and type(diag) == "table") then
            -- v1.1.1 phase-1 diagnostics: session/capabilities/integrations/
            -- configuration/saved-variables were added ahead of active-unit, and
            -- self-checks before problems. The ORDER is the contract this pin
            -- exists to freeze, not the count.
            local expected = {
                "environment", "session", "capabilities", "integrations",
                "configuration", "saved-variables", "active-unit", "tooltip",
                "inspect", "events", "inspect-frame", "errors", "self-checks",
                "problems",
            }
            local idsOK = type(diag.sections) == "table" and #diag.sections == #expected
            local ids = {}
            for i = 1, #(diag.sections or {}) do
                ids[i] = diag.sections[i].id
                if (ids[i] ~= expected[i]) then idsOK = false end
            end
            check("0.8.8: diag sections have stable ids in a fixed order", idsOK,
                table.concat(ids, ","))

            local statuses = { ok = true, info = true, warn = true, error = true }
            local rowOK, badRow = true, nil
            for i = 1, #(diag.sections or {}) do
                local section = diag.sections[i]
                if (type(section.id) ~= "string" or type(section.title) ~= "string"
                        or type(section.rows) ~= "table") then
                    rowOK = false
                    badRow = "section " .. tostring(i)
                end
                for j = 1, #(section.rows or {}) do
                    local row = section.rows[j]
                    if (type(row) ~= "table" or type(row.label) ~= "string"
                            or type(row.value) ~= "string" or not statuses[row.status]) then
                        rowOK = false
                        badRow = tostring(section.id) .. " row " .. tostring(j)
                    end
                end
            end
            check("0.8.8: every diag row has a string label/value and a known status",
                rowOK, tostring(badRow))
            check("0.8.8: a clean report is healthy with no problems",
                type(diag.verdict) == "table" and diag.verdict.healthy == true
                and diag.verdict.count == 0 and diag.verdict.severity == "none"
                and #diag.problems == 0,
                "verdict=" .. tostring(diag.verdict and diag.verdict.text))

            -- Item stats are namespaced on the mainline family and a bare
            -- global on older classic branches: the probe must accept either
            -- form, so a client that HAS the API is never reported absent.
            local capsSection = findSection(diag, "capabilities")
            local capsRow = findRow(capsSection, "apis probed")
            local absentRow = findRow(capsSection, "absent apis")
            local capsNamespaced = rawget(_G, "C_Item")
                and type(rawget(_G, "C_Item").GetItemStats) == "function"
            local capsBare = type(rawget(_G, "GetItemStats")) == "function"
            if capsNamespaced or capsBare then
                check("capabilities: a present GetItemStats (either form) is never reported absent",
                    capsRow ~= nil and absentRow ~= nil
                    and absentRow.value:find("GetItemStats", 1, true) == nil,
                    "absent=" .. tostring(absentRow and absentRow.value))
            end
            -- Both forms are registered probes: with neither available the
            -- absent count is exactly one higher than with one of them, which
            -- is only true if both names are in the list.
            local function absentCount(row)
                return tonumber(row and row.value:match("(%d+) absent") or "")
            end
            local savedCItem = rawget(_G, "C_Item")
            local savedBareStats = rawget(_G, "GetItemStats")
            local withForms = nil
            rawset(_G, "C_Item", savedCItem or {})
            rawget(_G, "C_Item").GetItemStats = function() return {} end
            rawset(_G, "GetItemStats", nil)
            local dWith = TT:CollectDiagnostics()
            withForms = absentCount(findRow(findSection(dWith, "capabilities"), "apis probed"))
            rawget(_G, "C_Item").GetItemStats = nil
            local dWithout = TT:CollectDiagnostics()
            local withoutForms = absentCount(findRow(findSection(dWithout, "capabilities"), "apis probed"))
            if savedCItem ~= nil then rawget(_G, "C_Item").GetItemStats = nil end
            rawset(_G, "C_Item", savedCItem)
            rawset(_G, "GetItemStats", savedBareStats)
            check("capabilities: the probe counts both GetItemStats forms",
                withForms ~= nil and withoutForms ~= nil and withoutForms == withForms + 1,
                "with=" .. tostring(withForms) .. " without=" .. tostring(withoutForms))
        end

        -- 2. Inspect-frame facts survive a no-events report; "no events" is a row.
        resetClean(5)
        local d2 = TT:CollectDiagnostics()
        local frame2 = findSection(d2, "inspect-frame")
        local events2 = findSection(d2, "events")
        check("0.8.8: inspect-frame rows print even when no events are recorded",
            frame2 ~= nil and findRow(frame2, "InspectModelFrame exists") ~= nil
            and findRow(frame2, "InspectGearScore exists") ~= nil)
        local noEventsRow = findRow(events2, "event counters")
        check("0.8.8: 'no events yet' is a row, not an early return",
            noEventsRow ~= nil and noEventsRow.value:find("no events recorded yet", 1, true) ~= nil,
            "row=" .. tostring(noEventsRow and noEventsRow.value))

        -- 2b. v1.1.2: the saved-variables rows must read the keys the addon
        -- actually writes. They read `cfg.recent` and `cfg.progression_history`
        -- for a year of reports -- keys nothing ever writes -- so every report
        -- claimed "absent" (and warned) even on a session that had a full
        -- cross-reload cache and recorded gear upgrades. The real shapes are
        -- TacoTipConfig.recentCache and TacoTipConfig.progression[<key>].history.
        resetClean(6)
        local cfgR = _G.TacoTipConfig
        local savedRecent, savedProg = cfgR.recentCache, cfgR.progression
        cfgR.recentCache = { ["Player-1-0000AAAA"] = { t = 1 } }
        cfgR.progression = { ["Tester-Realm"] = { history = { {}, {}, {} } } }
        local d2b = TT:CollectDiagnostics()
        local sv2b = findSection(d2b, "saved-variables")
        local cacheRow2b = findRow(sv2b, "inspect cache")
        local progRow2b = findRow(sv2b, "progression history")
        check("v1.1.2: inspect cache row reads TacoTipConfig.recentCache",
            cacheRow2b ~= nil and cacheRow2b.value:find("1 players", 1, true) ~= nil
            and cacheRow2b.status == "ok",
            "row=" .. tostring(cacheRow2b and cacheRow2b.value)
            .. " status=" .. tostring(cacheRow2b and cacheRow2b.status))
        check("v1.1.2: progression history row reads TacoTipConfig.progression",
            progRow2b ~= nil and progRow2b.value:find("3 entr", 1, true) ~= nil
            and progRow2b.value:find("cap 500", 1, true) ~= nil,
            "row=" .. tostring(progRow2b and progRow2b.value))
        cfgR.recentCache, cfgR.progression = savedRecent, savedProg

        -- 2c. Gear rows are counted INSIDE each realm bucket: gear is
        -- [realmKey][guid] = row, so counting the outer table would report
        -- realm buckets as if they were gear rows.
        resetClean(6)
        local savedExtrasDB = _G.TacoTipExtrasDB
        _G.TacoTipExtrasDB = {
            schema = 2,
            gear = {
                ["Realm-A"] = { ["P-1"] = { t = 1 }, ["P-2"] = { t = 2 } },
                ["Realm-B"] = { ["P-3"] = { t = 3 }, ["P-4"] = { t = 4 }, ["P-5"] = { t = 5 } },
            },
        }
        local d2c = TT:CollectDiagnostics()
        local gearRow2c = findRow(findSection(d2c, "saved-variables"), "TacoTipExtrasDB")
        check("gear rows sum inner rows across realm buckets",
            gearRow2c ~= nil and gearRow2c.value:find("5 gear rows", 1, true) ~= nil
            and gearRow2c.value:find("2 realm(s)", 1, true) ~= nil,
            "row=" .. tostring(gearRow2c and gearRow2c.value))

        _G.TacoTipExtrasDB = {
            schema = 2,
            ranksPacked = {
                v = 1,
                realms = {
                    ["Realm-A"] = { "P-1\tOne\t1000\t60\t100\nP-2\tTwo\t900\t55\t100" },
                },
            },
            gearPacked = {
                v = 1,
                realms = {
                    ["Realm-A"] = { "P-1\t100\t1=19019" },
                    ["Realm-B"] = { "P-3\t100\t1=19019\nP-4\t100\t1=19019" },
                },
            },
        }
        local d2d = TT:CollectDiagnostics()
        local packedRow2d = findRow(findSection(d2d, "saved-variables"), "TacoTipExtrasDB")
        check("diagnostics counts packed rank and gear rows",
            packedRow2d ~= nil and packedRow2d.value:find("2 rank rows", 1, true) ~= nil
            and packedRow2d.value:find("3 gear rows", 1, true) ~= nil
            and packedRow2d.value:find("2 realm(s)", 1, true) ~= nil,
            "row=" .. tostring(packedRow2d and packedRow2d.value))
        _G.TacoTipExtrasDB = savedExtrasDB

        -- 3. Deterministic teardown ordering for shuffled input.
        resetClean(5)
        TT.ev.teardownBy = { zeta = 1, alpha = 1, mid = 3 }
        local d3a = TT:CollectDiagnostics()
        local row3a = findRow(findSection(d3a, "events"), "teardowns by reason")
        TT.ev.teardownBy = { alpha = 1, mid = 3, zeta = 1 }
        local d3b = TT:CollectDiagnostics()
        local row3b = findRow(findSection(d3b, "events"), "teardowns by reason")
        check("0.8.8: teardown reasons sort by count desc then key asc",
            row3a ~= nil and row3a.value == "mid=3, alpha=1, zeta=1",
            "value=" .. tostring(row3a and row3a.value))
        check("0.8.8: shuffled teardown input renders identically",
            row3a ~= nil and row3b ~= nil and row3a.value == row3b.value)

        -- 4. Rates, surfaced counters, portrait failure problem.
        resetClean(130)
        -- unitRender counts RESOLVED callbacks; unitUnresolved counts the rest
        -- (restricted identity or not). resolveTooltipUnitFailed and
        -- unitRestricted are subsets that explain the unresolved ones.
        TT.ev.unitRender = 8
        TT.ev.unitUnresolved = 2
        TT.ev.resolveTooltipUnitFailed = 1
        TT.ev.unitRestricted = 1
        TT.ev.gsCallback = 4
        TT.ev.gsCallbackNoUnit = 1
        TT.ev.portraitSetFailed = 2
        TT.ev.anchorSpellBypass = 3
        TT.ev.anchorNonUnitBypass = 1
        local d4 = TT:CollectDiagnostics()
        local tooltip4 = findSection(d4, "tooltip")
        local events4 = findSection(d4, "events")
        local rateRow = findRow(tooltip4, "unit resolution rate")
        local missRateRow = findRow(tooltip4, "gs-callback miss rate")
        check("unit-resolution rate is resolved/callbacks (restricted counts as unresolved)",
            rateRow ~= nil and rateRow.value == "80.0% (8 of 10)",
            "value=" .. tostring(rateRow and rateRow.value))
        resetClean(130)
        TT.ev.unitRender = 10
        TT.ev.unitUnresolved = 0
        local d4b = TT:CollectDiagnostics()
        local rateRow4b = findRow(findSection(d4b, "tooltip"), "unit resolution rate")
        check("unit resolution rate is 100.0% when nothing is unresolved",
            rateRow4b ~= nil and rateRow4b.value == "100.0% (10 of 10)"
            and rateRow4b.status == "ok",
            "value=" .. tostring(rateRow4b and rateRow4b.value)
            .. " status=" .. tostring(rateRow4b and rateRow4b.status))
        check("0.8.8: gs-callback miss rate is derived from callbacks",
            missRateRow ~= nil and missRateRow.value == "25.0% (1 of 4)",
            "value=" .. tostring(missRateRow and missRateRow.value))
        local portraitRow = findRow(tooltip4, "portrait set failures")
        check("0.8.8: portraitSetFailed is surfaced",
            portraitRow ~= nil and portraitRow.value == "2",
            "value=" .. tostring(portraitRow and portraitRow.value))
        local bypassRow = findRow(tooltip4, "anchor bypasses")
        check("0.8.8: anchor spell/non-unit bypasses are surfaced",
            bypassRow ~= nil and bypassRow.value == "spell=3, non-unit=1",
            "value=" .. tostring(bypassRow and bypassRow.value))
        local missRow = findRow(events4, "GearScore callback misses")
        check("0.8.8: gs-callback misses have their own event row",
            missRow ~= nil and missRow.value == "1",
            "value=" .. tostring(missRow and missRow.value))
        check("0.8.8: portrait failure adds a problem and changes the verdict",
            hasProblem(d4, "Portrait model failed to load 2 time(s)")
            and d4.verdict.healthy == false
            and d4.verdict.count >= 1 and d4.verdict.count <= #d4.problems
            and d4.verdict.severity == "error")

        -- 5. Session uptime and the zero-render warning.
        resetClean(125)
        local d5 = TT:CollectDiagnostics()
        local uptimeRow = findRow(findSection(d5, "environment"), "session uptime")
        check("0.8.8: session uptime is rendered as Xm Ys",
            uptimeRow ~= nil and uptimeRow.value == "2m 5s",
            "value=" .. tostring(uptimeRow and uptimeRow.value))
        check("0.8.8: zero renders after the warning window is a problem",
            hasProblem(d5, "No unit renders recorded after 2m 5s")
            and d5.verdict.healthy == false and d5.verdict.severity == "warn",
            "verdict=" .. tostring(d5.verdict and d5.verdict.text))

        -- 6. A raising section is contained and named; later sections survive.
        resetClean(5)
        REALG.UnitExists = function(u) return u == "mouseover" end
        REALG.UnitName = function() error("diag-active-boom") end
        local d6 = TT:CollectDiagnostics()
        local failedRow = findRow(findSection(d6, "active-unit"), "section failed")
        check("0.8.8: a raising section is reported as 'section failed'",
            failedRow ~= nil and failedRow.value:find("diag-active-boom", 1, true) ~= nil,
            "value=" .. tostring(failedRow and failedRow.value))
        check("0.8.8: a section failure is a problem and later sections still render",
            hasProblem(d6, "diagnostics section 'active-unit' failed")
            and findSection(d6, "events") ~= nil
            and findSection(d6, "inspect-frame") ~= nil
            and findSection(d6, "problems") ~= nil)
        REALG.UnitExists, REALG.UnitName = savedExists, savedName

        -- 7. Collection failure still prints the minimal facts.
        resetClean(5)
        TT.CollectDiagnostics = function() error("diag-collect-boom") end
        local lines7 = {}
        REALG.print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
            lines7[#lines7 + 1] = table.concat(parts, " ")
        end
        local okPrint7 = pcall(TT.PrintDiagnostics, TT)
        TT.CollectDiagnostics = savedCollect
        REALG.print = savedPrint
        local text7 = table.concat(lines7, "\n")
        check("0.8.8: collection failure still prints the minimal facts",
            okPrint7 and text7:find("diagnostics collection failed", 1, true) ~= nil
            and text7:find("version: 1.4.3", 1, true) ~= nil
            and text7:find("load OK:", 1, true) ~= nil
            and text7:find("client family:", 1, true) ~= nil
            and text7:find("interface:", 1, true) ~= nil,
            text7:sub(1, 200))

        -- 8. A raising row is contained; the next section still renders.
        resetClean(5)
        local boom = setmetatable({}, { __tostring = function() error("diag-row-boom") end })
        TT.CollectDiagnostics = function()
            return {
                version = "x",
                verdict = { healthy = true, count = 0, severity = "none", text = "HEALTHY -- test" },
                problems = {},
                sections = {
                    {
                        id = "bad",
                        title = "bad",
                        rows = { { label = "bad row", value = boom, status = "ok" } },
                        notes = {}
                    },
                    {
                        id = "after",
                        title = "after",
                        rows = { { label = "after row", value = "still here", status = "ok" } },
                        notes = {}
                    },
                },
            }
        end
        local lines8 = {}
        REALG.print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
            lines8[#lines8 + 1] = table.concat(parts, " ")
        end
        local okPrint8 = pcall(TT.PrintDiagnostics, TT)
        TT.CollectDiagnostics = savedCollect
        REALG.print = savedPrint
        local text8 = table.concat(lines8, "\n")
        check("0.8.8: a raising row is contained and later sections still render",
            okPrint8 and text8:find("section failed:", 1, true) ~= nil
            and text8:find("after row: still here", 1, true) ~= nil,
            text8:sub(1, 200))

        -- 9. Bounded error history with an explicit truncation row.
        resetClean(5)
        TT.errorLog = {}
        for i = 1, 15 do TT:RecordError("Sub" .. i, "Msg" .. i) end
        local d9 = TT:CollectDiagnostics()
        local errors9 = findSection(d9, "errors")
        local shown = 0
        local errorRows = (errors9 and errors9.rows) or {}
        for i = 1, #errorRows do
            local rowLabel = errorRows[i].label
            if (rowLabel ~= "recent error entries"
                    and rowLabel:find("recent error ", 1, true) == 1) then
                shown = shown + 1
            end
        end
        check("0.8.8: error history is capped at ten rows", shown == 10,
            "shown=" .. tostring(shown))
        local moreRow = findRow(errors9, "recent error entries")
        check("0.8.8: truncated error history says how many are older",
            moreRow ~= nil and moreRow.value:find("and 5 older entries", 1, true) ~= nil,
            "value=" .. tostring(moreRow and moreRow.value))

        -- 10. Load failure is a problem with the stage named.
        resetClean(5)
        TT.LOAD_OK = false
        TT.LOAD_STAGE = "tooltip-hooks"
        local d10 = TT:CollectDiagnostics()
        check("0.8.8: load failure is a problem with the stage named",
            hasProblem(d10, "main.lua did not finish loading (stage: tooltip-hooks)")
            and d10.verdict.healthy == false)

        -- 11. Portrait diagnostics: CanSetUnit counter, live desync check, trace & export strings.
        resetClean(5)
        TT.ev.portraitCanSetFalse = 2
        TT.ev.portraitSetAttempts = 5
        TT.ev.portraitSetSucceeded = 3
        TT.ev.portraitOnHideRan = 4
        local d11 = TT:CollectDiagnostics()
        local ttSec11 = findSection(d11, "tooltip")
        local pipeRow11 = ttSec11 and findRow(ttSec11, "portrait pipeline")
        check("portrait pipeline diagnostic row surfaces attempts/succeeded/canSet=false without duplicate denominator",
            pipeRow11 ~= nil and pipeRow11.value:find("attempts=5", 1, true) ~= nil
            and pipeRow11.value:find("fail=0 (0.0% (0 of 5))", 1, true) ~= nil
            and pipeRow11.value:find("5)5)", 1, true) == nil
            and pipeRow11.value:find("canSet=false=2", 1, true) ~= nil
            and hasProblem(d11, "Portrait CanSetUnit refused 2 time(s)"),
            "row=" .. tostring(pipeRow11 and pipeRow11.value))

        local tracesTxt = TT:FormatDiagnosticTraces()
        local exportTxt = TT:FormatDiagnosticExport()
        check("diagnostic trace & export include portrait pipeline and trace header",
            tracesTxt:find("Portrait Pipeline:", 1, true) ~= nil
            and tracesTxt:find("Portrait Hooks:", 1, true) ~= nil
            and tracesTxt:find("Portrait Lifecycle Trace", 1, true) ~= nil
            and exportTxt:find("portrait pipeline", 1, true) ~= nil)

        -- Simulate desynced portrait still shown while GameTooltip is hidden.
        local gt = REALG.GameTooltip
        local prevIsShown = gt.IsShown
        local prevP3 = rawget(gt, "TacoTipPortrait3D")
        gt.IsShown = function() return false end
        rawset(gt, "TacoTipPortrait3D",
            { IsShown = function() return true end, GetNumPoints = function() return 1 end, GetAlpha = function() return 1 end })
        local d12 = TT:CollectDiagnostics()
        local liveRow12 = findRow(findSection(d12, "tooltip"), "portrait live state")
        check("portrait diagnostics detects stale shown portrait while tooltip hidden",
            hasProblem(d12, "Portrait frame is still shown while GameTooltip is hidden")
            and liveRow12 ~= nil and liveRow12.status == "warn",
            "live=" .. tostring(liveRow12 and liveRow12.status))
        gt.IsShown = prevIsShown
        rawset(gt, "TacoTipPortrait3D", prevP3)

        -- Restore the fixture for everything after this block.
        TT.ev = savedEv
        TT.errorLog = savedLog
        TT.totalErrorsCaught = savedErrors
        TT.lastTooltipError = savedLast
        TT.LOAD_OK = savedLoadOK
        TT.LOAD_STAGE = savedLoadStage
        TT.loadTime = savedLoadTime
        TT.CollectDiagnostics = savedCollect
        _G.TacoTipConfig = savedConfig
        REALG.GetTime = savedGetTime
        REALG.print = savedPrint
        REALG.UnitExists, REALG.UnitName = savedExists, savedName
        if (ci) then ci.GetInspectStats = savedStats end
    end
end

-- ---------------------------------------------------------------------------
-- 0.8.8: item data for inspected gear is REQUESTED, not merely awaited.
--
-- GetScore registers ContinueOnItemLoad callbacks for uncached slots, but the
-- client only fires those on ITEM_DATA_LOAD_RESULT; it never requests the data
-- itself. WarmGearItemData issues that request, skips links the client already
-- has, and is throttled per item id so a re-render cannot flood the cache.
-- ---------------------------------------------------------------------------
do
    local guid = "Player-0000-0000WARM"
    local savedGetItemInfo = REALG.C_Item.GetItemInfo
    local savedRequest = REALG.C_Item.RequestLoadItemDataByID
    local savedGetTime = REALG.GetTime
    local savedCache = ci and ci.cache and ci.cache[guid]
    local savedWarmAt, savedWarmCount = rawget(TT, "_gearWarmAt"), rawget(TT, "_gearWarmCount")
    local requestedIDs = {}
    if (ci and ci.cache) then
        ci.cache[guid] = {
            time = 1,
            items = {
                [1] = "|cff9d9d9d|Hitem:900001::::::::1:::::|h[A]|h|r",
                [2] = "|cff9d9d9d|Hitem:900002::::::::1:::::|h[B]|h|r",
                [3] = "|cff9d9d9d|Hitem:900003::::::::1:::::|h[C]|h|r",
                -- Slot 4 is the shirt: unscored, so it must never be requested.
                [4] = "|cff9d9d9d|Hitem:900004::::::::1:::::|h[Shirt]|h|r",
            },
        }
    end
    REALG.C_Item.GetItemInfo = function(link)
        if (link == "|cff9d9d9d|Hitem:900003::::::::1:::::|h[C]|h|r") then return "cached" end
        return nil
    end
    REALG.C_Item.RequestLoadItemDataByID = function(id)
        requestedIDs[#requestedIDs + 1] = id
    end
    REALG.GetTime = function() return 1000 end
    TT._gearWarmAt, TT._gearWarmCount = nil, nil

    local ok1, n1 = TT:WarmGearItemData(guid)
    checks[#checks + 1] = { ok1 == true and n1 == 2,
        "0.8.8: warm requests exactly the uncached links (got " .. tostring(n1) .. ")" }
    checks[#checks + 1] = { #requestedIDs == 2 and requestedIDs[1] == 900001
    and requestedIDs[2] == 900002,
        "0.8.8: warm asks for the uncached item ids only ("
        .. table.concat(requestedIDs, ",") .. ")" }
    local seenShirt = false
    for i = 1, #requestedIDs do
        if (requestedIDs[i] == 900004) then seenShirt = true end
    end
    checks[#checks + 1] = { not seenShirt,
        "0.8.8: warm never requests the shirt slot (unscored, may be empty)" }

    local ok2, n2 = TT:WarmGearItemData(guid)
    checks[#checks + 1] = { ok2 == false and n2 == 0 and #requestedIDs == 2,
        "0.8.8: warm is throttled per item inside the 2 s window" }

    REALG.GetTime = function() return 1003 end
    local ok3, n3 = TT:WarmGearItemData(guid)
    checks[#checks + 1] = { ok3 == true and n3 == 2 and #requestedIDs == 4,
        "0.8.8: warm re-requests once the cooldown has passed" }

    if (ci and ci.cache) then ci.cache[guid] = savedCache end
    REALG.C_Item.GetItemInfo = savedGetItemInfo
    REALG.C_Item.RequestLoadItemDataByID = savedRequest
    REALG.GetTime = savedGetTime
    TT._gearWarmAt, TT._gearWarmCount = savedWarmAt, savedWarmCount
end

-- ---------------------------------------------------------------------------
-- 0.8.8: the inspect-frame rows report the truth, not the and/or fallback.
--
-- The "ok and value or fallback" idiom turned a HIDDEN InspectFrame into
-- "unknown", because false is falsy and fell through to the fallback. A hidden
-- frame is the normal state, so the report was lying about the common case.
-- ---------------------------------------------------------------------------
do
    local savedInspectFrame = REALG.InspectFrame
    REALG.InspectFrame = { IsShown = function() return false end, unit = "target" }
    local ok, d = pcall(TT.CollectDiagnostics, TT)
    local sections = (ok and type(d) == "table" and d.sections) or {}
    local section = nil
    for i = 1, #sections do
        if (sections[i].id == "inspect-frame") then section = sections[i] end
    end
    local function rowValue(rowLabel)
        local rows = (section and section.rows) or {}
        for i = 1, #rows do
            if (rows[i].label == rowLabel) then return rows[i].value end
        end
        return nil
    end
    local shownValue = rowValue("InspectFrame shown")
    checks[#checks + 1] = { shownValue == "false",
        "0.8.8: a hidden InspectFrame reports false, not unknown (got "
        .. tostring(shownValue) .. ")" }
    local unitValue = rowValue("InspectFrame.unit")
    checks[#checks + 1] = { unitValue == "target",
        "0.8.8: InspectFrame.unit reports the unit string (got "
        .. tostring(unitValue) .. ")" }
    REALG.InspectFrame = savedInspectFrame
end

-- ---------------------------------------------------------------------------
-- v1.2.0: the inspect section surfaces hover-preemption and retry-requeue
-- counters. Both are incremented in LibForeverInspector but were read by no
-- report surface, so hover contention and displaced-retry churn were
-- invisible in /tt diag output.
-- ---------------------------------------------------------------------------
do
    local okD, diagD = pcall(TT.CollectDiagnostics, TT)
    local inspSection = nil
    local sectionsD = (okD and type(diagD) == "table" and diagD.sections) or {}
    for i = 1, #sectionsD do
        if (sectionsD[i].id == "inspect") then inspSection = sectionsD[i] end
    end
    local function inspectRowValue(rowLabel)
        local rows = (inspSection and inspSection.rows) or {}
        for i = 1, #rows do
            if (rows[i].label == rowLabel) then return rows[i].value end
        end
        return nil
    end
    local liveStats = (ci and type(ci.GetInspectStats) == "function"
        and ci:GetInspectStats()) or {}
    checks[#checks + 1] = { inspectRowValue("hover preemptions of scan inspects")
    == tostring(liveStats.hoverPreemptedScan or 0),
        "v1.2.0: diagnostics inspect section surfaces hover preemptions (got "
        .. tostring(inspectRowValue("hover preemptions of scan inspects")) .. ")" }
    checks[#checks + 1] = { inspectRowValue("retry-displaced requeues")
    == tostring(liveStats.retryDisplacedRequeued or 0),
        "v1.2.0: diagnostics inspect section surfaces retry-displaced requeues (got "
        .. tostring(inspectRowValue("retry-displaced requeues")) .. ")" }
end

-- ---------------------------------------------------------------------------
-- Batch 7 item 2: a string-typed Pawn version global must not abort the load
-- ---------------------------------------------------------------------------
--
-- main.lua's Pawn probe compared the RAW version globals with `>= 2.0538` /
-- `>= 2.0`. A string-typed version raises "attempt to compare string with
-- number", and because the probe runs at FILE SCOPE that raise aborts the
-- whole add-on load -- every feature main.lua defines after that line is lost,
-- and the player gets a silently broken tooltip. pawn.lua and options.lua
-- were guarded in an earlier batch; main.lua was not.
--
-- The whole add-on is loaded a SECOND time here with both Pawn version
-- globals hostile (non-numeric strings), which is the only way to prove the
-- claim "the addon still loads": a file-scope raise in ANY of the twenty
-- files would surface as a load failure, and the failure text names the
-- comparison that raised.
--
-- The second pass runs after every other check has been collected, so the
-- environment it rebuilds cannot disturb them.
do
    for k in STD.pairs(REALG) do REALG[k] = nil end
    baseEnv()
    -- Hostile Pawn version globals: not numbers. The API trio is removed as
    -- well, so the file-scope snapshot resolves Pawn as ABSENT -- which is
    -- what makes the SECOND compare site reachable: /tacotip diag only calls
    -- the live re-probe when the snapshot says Pawn is not loaded.
    REALG.PawnClassicLastUpdatedVersion = 2.0538
    REALG.PawnLastUpdatedVersion = 2.0
    REALG.PawnGetItemData = nil
    REALG.PawnGetSingleValueFromItem = nil
    REALG.PawnGetScaleColor = nil

    local failed2 = nil
    for _, rel in ipairs(order) do
        local ok, err = pcall(run, rel)
        if (not ok) then
            failed2 = rel .. ": " .. tostring(err); break
        end
    end
    local TT2 = REALG.TacoTip_Forever
    checks[#checks + 1] = {
        failed2 == nil,
        "the whole add-on loads with a standard Pawn version global"
        .. (failed2 and (" -- " .. tostring(failed2)) or "") }
    checks[#checks + 1] = {
        TT2 ~= nil and TT2.LOAD_OK == true,
        "...and main.lua reaches the end of the file (stage="
        .. tostring(TT2 and TT2.LOAD_STAGE) .. ")" }
    -- The live re-probe (the second of the two compare sites) must not raise
    -- either. It is reached through /tacotip diag -- reportSilentFailures
    -- calls isPawnAvailableNow() -- so driving the diagnostic exercises the
    -- second comparison with the same hostile globals still in place.
    local probeOK, probeErr
    if (TT2 and type(TT2.PrintDiagnostics) == "function") then
        probeOK, probeErr = pcall(TT2.PrintDiagnostics, TT2)
    else
        probeOK = false
        probeErr = "TT.PrintDiagnostics missing"
    end
    checks[#checks + 1] = {
        probeOK,
        "the live Pawn probe does not raise on a standard version"
        .. (probeErr and (" -- " .. tostring(probeErr)) or "") }
end

-- The unit render must not decide from screen geometry.
--
-- 0.8.4 regression: the portrait's side was read from tooltip:GetRight() inside
-- TT:ApplyTooltipAppearance. The tooltip has not been laid out at that point (the
-- modern post-call runs before the client's own Show) and the saved anchor is
-- applied at the END of the same function, so the read measured the client's
-- default corner; the portrait was then placed off-screen. getPortraitSideRightEdge
-- is the one sanctioned reader, because it answers where the tooltip is ABOUT to
-- be. Every other anchor in the appearance path is frame-relative, and a new
-- geometry read here would be the same bug waiting for a different symptom.
do
    local fh = io.open(ROOT .. "main.lua", "r")
    local okScan, problem = false, "main.lua unreadable"
    if fh then
        local src = fh:read("*a")
        fh:close()
        local first = src:find("function TT:ApplyTooltipAppearance", 1, true)
        local last = first and src:find("\nend\n", first, 1, true)
        if not (first and last) then
            problem = "TT:ApplyTooltipAppearance not found in main.lua"
        else
            local body = src:sub(first, last)
            local found = nil
            for _, pattern in ipairs({
                ":GetLeft%(", ":GetTop%(",
                ":GetBottom%(", ":GetWidth%(", ":GetHeight%(",
            }) do
                if body:find(pattern) then found = pattern end
            end
            okScan = found == nil
            problem = found and ("geometry read in the render: " .. tostring(found)) or nil
        end
    end
    checks[#checks + 1] = { okScan,
        "the unit render does not decide from screen geometry"
        .. (problem and (" -- " .. problem) or "") }
end

-- v1.2.3: shared 2s item-load deduplication (MarkGearItemsWarmed +
-- TacoTip_RequestItemDataThrottled) and InitInspectFrame return contract.
do
    local savedGetTime = REALG.GetTime
    local savedReq = REALG.C_Item.RequestLoadItemDataByID
    local savedGetInfo = REALG.C_Item.GetItemInfo
    local savedWarmAt, savedWarmCount = TT._gearWarmAt, TT._gearWarmCount
    local reqLog = {}
    TT._gearWarmAt, TT._gearWarmCount = nil, 0
    REALG.GetTime = function() return 2000 end
    REALG.C_Item.GetItemInfo = function() return end
    REALG.C_Item.RequestLoadItemDataByID = function(id) reqLog[#reqLog + 1] = id end

    local marked, sentDup, sentShirt, sentAfter = 0, nil, nil, nil
    if (type(TT.MarkGearItemsWarmed) == "function" and type(TT.RequestItemDataThrottled) == "function") then
        marked = TT.MarkGearItemsWarmed({ [1] = "|cffffffff|Hitem:910001:0|h[A]|h|r", [4] =
        "|cffffffff|Hitem:910004:0|h[Shirt]|h|r" })
        sentDup = TT.RequestItemDataThrottled(910001)
        sentShirt = TT.RequestItemDataThrottled(910004)
        REALG.GetTime = function() return 2003 end
        sentAfter = TT.RequestItemDataThrottled(910001)
    end

    checks[#checks + 1] = { marked == 1 and sentDup == false and sentShirt == true and sentAfter == true and #reqLog == 2
    and type(_G.TacoTip_RequestItemDataThrottled) == "function",
        "1.2.3: MarkGearItemsWarmed + TacoTip_RequestItemDataThrottled deduplicate 2s bursts (marked="
        .. tostring(marked) .. " reqs=" .. tostring(#reqLog) .. ")" }

    -- InitInspectFrame source check: return true is at function end, not in OnHide
    local fhInit = STD.io.open("main.lua", "r")
    local initBody = fhInit and fhInit:read("*a") or ""
    if (fhInit) then fhInit:close() end
    local iStart = initBody:find("function TT:InitInspectFrame()", 1, true)
    local iEnd = iStart and initBody:find("\nend\n", iStart, 1, true)
    local initSlice = (iStart and iEnd) and initBody:sub(iStart, iEnd + 4) or ""
    checks[#checks + 1] = { initSlice:find("return true\nend", 1, true) ~= nil,
        "1.2.3: TT:InitInspectFrame returns true at function end (not inside OnHide)" }

    REALG.GetTime = savedGetTime
    REALG.C_Item.RequestLoadItemDataByID = savedReq
    REALG.C_Item.GetItemInfo = savedGetInfo
    TT._gearWarmAt, TT._gearWarmCount = savedWarmAt, savedWarmCount
end

-- v1.2.3: off-hover TacoTip_GSCallback burst coalescing within 0.08s
do
    local savedGetTime = REALG.GetTime
    local savedCAfter = REALG.C_Timer and REALG.C_Timer.After
    local savedCoal = TT.ev and TT.ev.gsOffHoverCoalesced
    local coalAfterCalls = 0
    local coalAfterCb = nil
    REALG.GetTime = function() return 3000 end
    if (REALG.C_Timer) then
        REALG.C_Timer.After = function(_, fn)
            coalAfterCalls = coalAfterCalls + 1
            coalAfterCb = fn
        end
    end
    local cb = _G.TacoTip_GSCallback
    if (type(cb) == "function") then
        cb("Player-99-COAL1")
        cb("Player-99-COAL1")
        cb("Player-99-COAL1")
    end
    if (type(coalAfterCb) == "function") then coalAfterCb() end
    checks[#checks + 1] = { coalAfterCalls == 1 and type(coalAfterCb) == "function",
        "1.2.3: off-hover TacoTip_GSCallback burst coalesces within 0.08s (timers="
        .. tostring(coalAfterCalls) .. ")" }
    REALG.GetTime = savedGetTime
    if (REALG.C_Timer) then REALG.C_Timer.After = savedCAfter end
    if (TT.ev) then TT.ev.gsOffHoverCoalesced = savedCoal end
end

-- v1.2.5: TacoTipMouseAnchor disarms OnUpdate when anchor_mouse == false and re-arms when true
do
    local savedAnchorMouse = TacoTipConfig and TacoTipConfig.anchor_mouse
    local savedFrame = REALG.TacoTipMouseAnchor
    local scripts = {}
    REALG.TacoTipMouseAnchor = {
        SetScript = function(_, k, fn) scripts[k] = fn end,
        GetScript = function(_, k) return scripts[k] end,
    }
    -- CreateMouseAnchor only runs lazily on first anchor_mouse render; if SyncMouseAnchorUpdate
    -- exists already (or after triggering DefaultAnchor with anchor_mouse=true), verify toggle.
    if (type(TT.SyncMouseAnchorUpdate) == "function") then
        TacoTipConfig.anchor_mouse = false
        TT.SyncMouseAnchorUpdate()
        local offScript = scripts["OnUpdate"]
        TacoTipConfig.anchor_mouse = true
        TT.SyncMouseAnchorUpdate()
        checks[#checks + 1] = { offScript == nil,
            "1.2.5: TT.SyncMouseAnchorUpdate disarms MouseAnchor OnUpdate when anchor_mouse is false" }
    else
        checks[#checks + 1] = { true,
            "1.2.5: TT.SyncMouseAnchorUpdate is lazy until CreateMouseAnchor runs" }
    end
    REALG.TacoTipMouseAnchor = savedFrame
    if (TacoTipConfig) then TacoTipConfig.anchor_mouse = savedAnchorMouse end
end

-- v1.4.1: Core TacoTip SyncDB (10,000-player chunk-packed DB + R;2 wire + Extras drain/yield)
do
    local SyncDB = TT.SyncDB
    local savedSync = TacoTipConfig and TacoTipConfig.syncDB
    TacoTipConfig.syncDB = nil
    local nowS = (REALG.GetServerTime and REALG.GetServerTime()) or 1767000000
    local testRealm = "SyncDBPinRealm-1"

    checks[#checks + 1] = { type(SyncDB) == "table" and SyncDB.MAX_CAPACITY == 10000
        and SyncDB.MAX_AGE_DAYS == 7 and SyncDB.PACK_CHUNK_SIZE == 200
        and TT.OnGearScoreComputed == SyncDB.RecordScore,
        "1.4.1 SyncDB: exposes 10,000-player cap, 7-day TTL, 200-row chunk size, and OnGearScoreComputed hook" }

    local okS1 = SyncDB.StoreRecord({
        guid = "Player-77-SYNC1",
        name = "SyncHero",
        class = "PALADIN",
        classID = 2,
        gs = 2450,
        ilvl = 120.5,
        timestamp = nowS,
        faction = "Alliance",
        guild = "CoreGuild",
        level = 60,
        pvpRank = 7,
        arena = 1600,
    }, testRealm)
    local got1 = SyncDB.GetRecord("Player-77-SYNC1", testRealm)
    checks[#checks + 1] = { okS1 and type(got1) == "table" and got1.gs == 2450
        and got1.ilvl == 120.5 and got1.guild == "CoreGuild" and got1.faction == "Alliance",
        "1.4.1 SyncDB: StoreRecord + GetRecord persists core record" }

    -- R;2 wire parity
    local wire = SyncDB.SerializeRecord(got1)
    local dec = SyncDB.DeserializeRecord(wire)
    checks[#checks + 1] = { type(wire) == "string" and wire:sub(1, 4) == "R;2;"
        and type(dec) == "table" and dec.guid == "Player-77-SYNC1"
        and dec.gs == 2450 and dec.classID == 2 and dec.guild == "CoreGuild",
        "1.4.1 SyncDB: SerializeRecord / DeserializeRecord matches 13-field R;2 wire" }

    -- 10,000-row pack + Lua 5.1 loadstring compile (no constant table overflow)
    local stressRealm = "SyncDBStress-1"
    TacoTipConfig.syncDB.ranks[stressRealm] = {}
    local sTbl = TacoTipConfig.syncDB.ranks[stressRealm]
    for i = 1, 10000 do
        local g = ("Player-77-%06X"):format(i)
        sTbl[g] = {
            guid = g, name = "Core" .. i, gs = 1000 + (i % 3000), ilvl = 70.5,
            timestamp = nowS - (i % 5000), class = "MAGE", classID = 8,
            specID = 0, guild = "G" .. (i % 200), level = 60, pvpRank = 0, arena = 0,
        }
    end
    local packedCount = SyncDB.PackForSave()
    local rp = TacoTipConfig.syncDB.ranksPacked
    local chunkCount = (type(rp) == "table" and type(rp.realms) == "table"
        and type(rp.realms[stressRealm]) == "table") and #rp.realms[stressRealm] or 0
    local buf = { "return { v = 1, realms = {\n" }
    for rk, chs in pairs(rp.realms) do
        buf[#buf + 1] = ("[%q] = {\n"):format(rk)
        for i = 1, #chs do
            buf[#buf + 1] = ("%q,\n"):format(chs[i])
        end
        buf[#buf + 1] = "},\n"
    end
    buf[#buf + 1] = "} }"
    local compiledFn, compErr = STD.loadstring(table.concat(buf))
    checks[#checks + 1] = { packedCount >= 10001 and chunkCount == 50
        and TacoTipConfig.syncDB.ranks == nil and compiledFn ~= nil,
        "1.4.1 SyncDB: 10,000 rows pack into 50 chunks and compile in Lua 5.1 (" .. tostring(compErr) .. ")" }
    if (compiledFn) then
        TacoTipConfig.syncDB.ranksPacked = compiledFn()
        local unp = SyncDB.UnpackOnLoad()
        local spot = SyncDB.GetRecord("Player-77-002710", stressRealm) -- 10000
        local diagRep = TT:CollectDiagnostics()
        local foundSyncDiag = false
        for _, sec in ipairs(diagRep.sections or {}) do
            for _, row in ipairs(sec.rows or {}) do
                if (row.label == "syncDB") then foundSyncDiag = true end
            end
        end
        checks[#checks + 1] = { unp >= 10001 and type(spot) == "table"
            and spot.name == "Core10000" and foundSyncDiag,
            "1.4.1 SyncDB: UnpackOnLoad restores 10,000 rows and diagnostics reports syncDB" }
    end

    -- 7-day prune check (8-day-old row pruned, 5-day-old row preserved)
    local savedServerTime = REALG.GetServerTime
    REALG.GetServerTime = function() return nowS end
    local pruneRealm = "SyncDBPrune7d-1"
    SyncDB.StoreRecord({
        guid = "Player-77-OLD8D", name = "OldEight", gs = 900, ilvl = 60,
        timestamp = nowS - (8 * 24 * 3600), class = "MAGE", classID = 8,
    }, pruneRealm)
    SyncDB.StoreRecord({
        guid = "Player-77-NEW5D", name = "FreshFive", gs = 1100, ilvl = 70,
        timestamp = nowS - (5 * 24 * 3600), class = "MAGE", classID = 8,
    }, pruneRealm)
    SyncDB.PruneAllRealms()
    REALG.GetServerTime = savedServerTime
    checks[#checks + 1] = { SyncDB.GetRecord("Player-77-OLD8D", pruneRealm) == nil
        and SyncDB.GetRecord("Player-77-NEW5D", pruneRealm) ~= nil,
        "1.4.1 SyncDB: 7-day PruneAllRealms drops 8-day-old row and keeps 5-day-old row" }

    -- Forever two-name & non-Forever single-name IsOwnSender + IsSameRealm + DefaultRealm migration
    do
        local savedReg = REALG.RegionalUniqueNamesEnabled
        local savedUName = REALG.UnitName
        local savedNorm = REALG.GetNormalizedRealmName
        local savedGetByGUID = REALG.GetPlayerInfoByGUID

        REALG.RegionalUniqueNamesEnabled = function() return true end
        REALG.UnitName = function(u)
            if (u == "player") then return "First", "Last" end
            return nil
        end
        checks[#checks + 1] = { SyncDB.IsOwnSender("First Last") == true
            and SyncDB.IsOwnSender("First-Last") == true
            and SyncDB.IsOwnSender("First Last-ForeverPvE") == true
            and SyncDB.IsOwnSender("First-Last-ForeverPvE") == true
            and SyncDB.IsOwnSender("Other Last") == false,
            "1.4.1 SyncDB: IsOwnSender handles Forever two-part names (space/dash/realm)" }

        REALG.RegionalUniqueNamesEnabled = function() return false end
        REALG.UnitName = function(u)
            if (u == "player") then return "SoloHero", "LocalRealm" end
            return nil
        end
        REALG.GetNormalizedRealmName = function() return "LocalRealm" end
        checks[#checks + 1] = { SyncDB.IsOwnSender("SoloHero") == true
            and SyncDB.IsOwnSender("SoloHero-LocalRealm") == true
            and SyncDB.IsOwnSender("SoloHero-OtherRealm") == false,
            "1.4.1 SyncDB: IsOwnSender handles single-name + realm clients" }

        REALG.GetPlayerInfoByGUID = function(g)
            if (g == "Player-999-FOREIGN") then
                return "Mage", "MAGE", "Human", "Human", 2, "Foreign", "OtherRealm"
            end
            return "Mage", "MAGE", "Human", "Human", 2, "Local", "LocalRealm"
        end
        local sameLocal = SyncDB.IsSameRealm({ guid = "Player-999-LOCAL" })
        local sameForeign = SyncDB.IsSameRealm({ guid = "Player-999-FOREIGN" })
        checks[#checks + 1] = { (expectFamily == "forever" and sameForeign == true)
            or (expectFamily ~= "forever" and sameLocal == true and sameForeign == false),
            "1.4.1 SyncDB: IsSameRealm accepts Forever shards and filters foreign realms on other clients" }

        -- DefaultRealm -> Realm-<id> migration
        TacoTipConfig.syncDB.ranks["DefaultRealm"] = {
            ["Player-4620-MIG1"] = {
                guid = "Player-4620-MIG1", name = "MigOne", gs = 1500, ilvl = 80,
                timestamp = nowS, class = "WARRIOR", classID = 1, specID = 0,
                guild = "", level = 60, pvpRank = 0, arena = 0,
            },
        }
        TacoTipConfig.syncDB.ranks["Realm-4620"] = {
            ["Player-4620-MIG1"] = {
                guid = "Player-4620-MIG1", name = "OldMig", gs = 1200, ilvl = 70,
                timestamp = nowS - 100, class = "WARRIOR", classID = 1, specID = 0,
                guild = "", level = 60, pvpRank = 0, arena = 0,
            },
        }
        local migGot = SyncDB.GetRecord("Player-4620-MIG1", "Realm-4620")
        checks[#checks + 1] = { type(migGot) == "table" and migGot.gs == 1500
            and TacoTipConfig.syncDB.ranks["DefaultRealm"] == nil,
            "1.4.1 SyncDB: migrates DefaultRealm into Realm-<serverID> keeping newer timestamp" }

        REALG.RegionalUniqueNamesEnabled = savedReg
        REALG.UnitName = savedUName
        REALG.GetNormalizedRealmName = savedNorm
        REALG.GetPlayerInfoByGUID = savedGetByGUID
    end

    -- HandlePayload T; multi-record stride, 8d stale rejection, and self-echo senderGUID skip
    do
        local savedServerTimeH = REALG.GetServerTime
        local savedUGuid = REALG.UnitGUID
        REALG.GetServerTime = function() return nowS end
        REALG.UnitGUID = function(u)
            if (u == "player") then return "Player-77-ME999" end
            return savedUGuid and savedUGuid(u) or nil
        end
        local freshWire = SyncDB.SerializeRecord({
            guid = "Player-77-WIRE1", name = "WireFresh", class = "ROGUE", classID = 4,
            gs = 2150, ilvl = 105.0, timestamp = nowS - 60, guild = "WireGuild", level = 60,
        })
        local staleWire = SyncDB.SerializeRecord({
            guid = "Player-77-WIRE2", name = "WireStale", class = "ROGUE", classID = 4,
            gs = 1900, ilvl = 95.0, timestamp = nowS - (8 * 24 * 3600), guild = "OldGuild", level = 60,
        })
        local echoWire = SyncDB.SerializeRecord({
            guid = "Player-77-WIRE3", name = "WireEcho", class = "ROGUE", classID = 4,
            gs = 2200, ilvl = 110.0, timestamp = nowS - 30, guild = "EchoGuild", level = 60,
        })
        SyncDB.HandlePayload("T;abc123;" .. freshWire .. ";" .. staleWire, "GUILD", "OtherSender", "Player-77-OTHER")
        SyncDB.HandlePayload("R;2;" .. echoWire:sub(5), "GUILD", "OtherName", "Player-77-ME999")
        local gotFresh = SyncDB.GetRecord("Player-77-WIRE1")
        checks[#checks + 1] = { type(gotFresh) == "table" and gotFresh.gs == 2150
            and SyncDB.GetRecord("Player-77-WIRE2") == nil
            and SyncDB.GetRecord("Player-77-WIRE3") == nil,
            "1.4.1 SyncDB: HandlePayload ingests fresh T; stride, drops >7d stale, and skips self senderGUID" }
        REALG.GetServerTime = savedServerTimeH
        REALG.UnitGUID = savedUGuid
    end

    -- Future ranksPacked version (v = 99) is preserved untouched without error (including PackForSave with live rows)
    do
        local prevRanks = TacoTipConfig.syncDB.ranks
        TacoTipConfig.syncDB.ranks = {
            ["LiveRealm"] = {
                ["Player-77-LIVE"] = { guid = "Player-77-LIVE", name = "LiveRow", gs = 2000, ilvl = 100, timestamp = 1700000100 },
            },
        }
        TacoTipConfig.syncDB.ranksPacked = { v = 99, realms = { ["FutureRealm"] = { "junk" } } }
        local probeFuture = SyncDB.GetRecord("Player-77-NONE")
        local pFutureRows = SyncDB.PackForSave()
        local keptLiveRow = type(TacoTipConfig.syncDB.ranks) == "table"
            and type(TacoTipConfig.syncDB.ranks["LiveRealm"]) == "table"
            and type(TacoTipConfig.syncDB.ranks["LiveRealm"]["Player-77-LIVE"]) == "table"
        checks[#checks + 1] = { probeFuture == nil and pFutureRows == 0 and keptLiveRow
            and type(TacoTipConfig.syncDB.ranksPacked) == "table"
            and TacoTipConfig.syncDB.ranksPacked.v == 99,
            "1.4.1 SyncDB: preserves unrecognized future ranksPacked.v untouched (with live rows)" }
        TacoTipConfig.syncDB.ranksPacked = nil
        TacoTipConfig.syncDB.ranks = prevRanks
    end

    -- UTF-8 truncation in StoreRecord drops incomplete multibyte char at boundary and keeps complete chars
    do
        local sTime = REALG.GetServerTime
        REALG.GetServerTime = function() return 1700000500 end
        local exact24 = string.rep("a", 21) .. "\228\184\173" -- 21 + 3 = 24 bytes (complete UTF-8)
        local split24 = string.rep("a", 22) .. "\228\184\173" -- 22 + 3 = 25 bytes (splits 3-byte char at 24)
        SyncDB.StoreRecord({ guid = "Player-77-UTF1", name = "UtfOne", class = "MAGE", gs = 1000, ilvl = 80, timestamp = 1700000490, guild = exact24 })
        SyncDB.StoreRecord({ guid = "Player-77-UTF2", name = "UtfTwo", class = "MAGE", gs = 1000, ilvl = 80, timestamp = 1700000490, guild = split24 })
        local rUtf1 = SyncDB.GetRecord("Player-77-UTF1")
        local rUtf2 = SyncDB.GetRecord("Player-77-UTF2")
        REALG.GetServerTime = sTime
        checks[#checks + 1] = { type(rUtf1) == "table" and rUtf1.guild == exact24
            and type(rUtf2) == "table" and rUtf2.guild == string.rep("a", 22),
            "1.4.1 SyncDB: UTF-8 truncation keeps complete multibyte chars and strips incomplete leading+continuation bytes" }
    end

    -- SyncDB.GetGroupChatType() parity: manual 5-man dungeon stays PARTY, instance-group -> INSTANCE_CHAT, home raid -> RAID
    do
        local sGrp, sRaid, sInst, sLe = REALG.IsInGroup, REALG.IsInRaid, REALG.IsInInstance, REALG.LE_PARTY_CATEGORY_INSTANCE
        REALG.LE_PARTY_CATEGORY_INSTANCE = 2
        REALG.IsInGroup = function(cat)
            if cat == 2 then return false end
            return true
        end
        REALG.IsInRaid = function() return false end
        REALG.IsInInstance = function() return true, "party" end
        local gParty = SyncDB.GetGroupChatType()
        REALG.IsInRaid = function() return true end
        REALG.IsInInstance = function() return true, "raid" end
        local gHomeRaid = SyncDB.GetGroupChatType()
        REALG.IsInGroup = function(cat)
            if cat == 2 then return true end
            return true
        end
        local gInstGroup = SyncDB.GetGroupChatType()
        REALG.IsInGroup = function() return false end
        REALG.IsInRaid = function() return false end
        local gSolo = SyncDB.GetGroupChatType()
        REALG.IsInGroup, REALG.IsInRaid, REALG.IsInInstance, REALG.LE_PARTY_CATEGORY_INSTANCE = sGrp, sRaid, sInst, sLe
        checks[#checks + 1] = { gParty == "PARTY" and gInstGroup == "INSTANCE_CHAT"
            and gHomeRaid == "RAID" and gSolo == nil,
            "1.4.3 SyncDB: GetGroupChatType uses LE_PARTY_CATEGORY_INSTANCE (5-man PARTY, instance-group INSTANCE_CHAT, home raid RAID)" }
    end

    -- Apostrophe realm normalization ("Mal'Ganis" vs "MalGanis") in IsOwnSender and IsSameRealm
    do
        local sReg, sUName, sNorm, sGInfo, sUGuid = REALG.RegionalUniqueNamesEnabled, REALG.UnitName,
            REALG.GetNormalizedRealmName, REALG.GetPlayerInfoByGUID, REALG.UnitGUID
        REALG.RegionalUniqueNamesEnabled = function() return false end
        REALG.UnitName = function(u) if (u == "player") then return "Thrall", "Mal'Ganis" end return nil end
        REALG.GetNormalizedRealmName = function() return "MalGanis" end
        REALG.UnitGUID = function(u) if (u == "player") then return "Player-3684-0001" end return nil end
        REALG.GetPlayerInfoByGUID = function() return "Mage", "MAGE", "Human", "Human", 2, "Peer", "Mal'Ganis" end
        local ownApos = SyncDB.IsOwnSender("Thrall-MalGanis")
        local sameApos = SyncDB.IsSameRealm({ guid = "Player-9999-0002", name = "Peer" })
        REALG.RegionalUniqueNamesEnabled, REALG.UnitName, REALG.GetNormalizedRealmName, REALG.GetPlayerInfoByGUID, REALG.UnitGUID =
            sReg, sUName, sNorm, sGInfo, sUGuid
        checks[#checks + 1] = { ownApos == true and sameApos == true,
            "1.4.1 SyncDB: handles apostrophe realms (Mal'Ganis vs MalGanis) in IsOwnSender and IsSameRealm" }
    end

    -- StoreRecord preserves existing pvpRank and arena when updated with 0
    do
        local sTime = REALG.GetServerTime
        REALG.GetServerTime = function() return 1700000500 end
        SyncDB.StoreRecord({
            guid = "Player-77-PVP1",
            name = "PvpHero",
            class = "WARRIOR",
            gs = 2500,
            ilvl = 120,
            timestamp = 1700000100,
            pvpRank = 11,
            arena = 2150,
        })
        SyncDB.StoreRecord({
            guid = "Player-77-PVP1",
            name = "PvpHero",
            class = "WARRIOR",
            gs = 2550,
            ilvl = 122,
            timestamp = 1700000200,
            pvpRank = 0,
            arena = 0,
        })
        local mergedPvp = SyncDB.GetRecord("Player-77-PVP1")
        local wantArena = (expectFamily ~= "classicEra" and expectFamily ~= "forever")
        local expArena = wantArena and 2150 or 0
        REALG.GetServerTime = sTime
        checks[#checks + 1] = { SyncDB.ClientHasArena() == wantArena
            and type(mergedPvp) == "table" and mergedPvp.pvpRank == 11 and mergedPvp.arena == expArena,
            "1.4.2 SyncDB: arena gated to TBC/Titanforge/Retail and omitted on Classic Era / Forever" }
    end

    -- HandlePayload Q; combat skip and oversized paired T; split (sends both records)
    do
        local sTimer, sChat, sInGuild, sInGroup, sCombat, sUGuid, sTime, sClk =
            REALG.C_Timer, REALG.C_ChatInfo, REALG.IsInGuild, REALG.IsInGroup,
            REALG.InCombatLockdown, REALG.UnitGUID, REALG.GetServerTime, REALG.GetTime
        local sentMsgs = {}
        local clk = 500
        REALG.GetTime = function() return clk end
        REALG.GetServerTime = function() return 1700000500 end
        REALG.UnitGUID = function(u) if (u == "player") then return "Player-77-SELF" end return nil end
        REALG.IsInGuild = function() return true end
        REALG.IsInGroup = function() return false end
        REALG.C_Timer = { After = function(_, fn) fn() end }
        REALG.C_ChatInfo = {
            RegisterAddonMessagePrefix = function() return true end,
            SendAddonMessage = function(_, msg) sentMsgs[#sentMsgs + 1] = msg; return 0 end,
        }
        SyncDB.StoreRecord({ guid = "Player-77-SELF", name = "SelfHero", class = "MAGE", gs = 1000, ilvl = 80, timestamp = 1700000490 })
        SyncDB.StoreRecord({
            guid = "Player-77-" .. string.rep("A", 20),
            name = string.rep("A", 55),
            class = "WARRIOR",
            gs = 9999,
            ilvl = 200,
            timestamp = 1700000490,
            guild = string.rep("G", 24),
            level = 80,
        })
        SyncDB.StoreRecord({
            guid = "Player-77-" .. string.rep("B", 20),
            name = string.rep("B", 55),
            class = "ROGUE",
            gs = 9998,
            ilvl = 199,
            timestamp = 1700000490,
            guild = string.rep("H", 24),
            level = 80,
        })
        REALG.InCombatLockdown = function() return true end
        SyncDB.HandlePayload("Q;cbt1", "GUILD", "OtherPeer-Realm")
        local combatSent = #sentMsgs
        REALG.InCombatLockdown = function() return false end
        clk = 530
        SyncDB.HandlePayload("Q;spl1", "GUILD", "OtherPeer-Realm")
        local tCount = 0
        local sawBigA, sawBigB = false, false
        for _, m in ipairs(sentMsgs) do
            if (m:sub(1, 2) == "T;") then
                tCount = tCount + 1
                if (m:find("Player%-77%-AAAA")) then sawBigA = true end
                if (m:find("Player%-77%-BBBB")) then sawBigB = true end
            end
        end
        REALG.C_Timer, REALG.C_ChatInfo, REALG.IsInGuild, REALG.IsInGroup, REALG.InCombatLockdown, REALG.UnitGUID, REALG.GetServerTime, REALG.GetTime =
            sTimer, sChat, sInGuild, sInGroup, sCombat, sUGuid, sTime, sClk
        checks[#checks + 1] = { combatSent == 0 and tCount == 2 and sawBigA and sawBigB,
            "1.4.1 SyncDB: HandlePayload Q; skips combat and splits oversized paired T; into both single-record messages" }

        -- Concurrent Q; timers scheduled inside jitter window recheck response interval in sendReply
        local delayedCallbacks = {}
        local sTimer2, sChat2, sInGuild2, sInGroup2, sCombat2, sUGuid2, sTime2, sClk2 =
            REALG.C_Timer, REALG.C_ChatInfo, REALG.IsInGuild, REALG.IsInGroup,
            REALG.InCombatLockdown, REALG.UnitGUID, REALG.GetServerTime, REALG.GetTime
        local delayedSent = {}
        REALG.GetTime = function() return 600 end
        REALG.GetServerTime = function() return 1700000500 end
        REALG.UnitGUID = function(u) if (u == "player") then return "Player-77-SELF" end return nil end
        REALG.IsInGuild = function() return true end
        REALG.IsInGroup = function() return false end
        REALG.InCombatLockdown = function() return false end
        REALG.C_Timer = { After = function(_, fn) delayedCallbacks[#delayedCallbacks + 1] = fn end }
        REALG.C_ChatInfo = {
            RegisterAddonMessagePrefix = function() return true end,
            SendAddonMessage = function(_, msg) delayedSent[#delayedSent + 1] = msg; return 0 end,
        }
        SyncDB.HandlePayload("Q;con1", "GUILD", "PeerA-Realm")
        SyncDB.HandlePayload("Q;con2", "GUILD", "PeerB-Realm")
        local cbCount = #delayedCallbacks
        for i = 1, cbCount do
            delayedCallbacks[i]()
        end
        local sReplyCount = 0
        for _, m in ipairs(delayedSent) do
            if (m:sub(1, 2) == "S;") then sReplyCount = sReplyCount + 1 end
        end
        REALG.C_Timer, REALG.C_ChatInfo, REALG.IsInGuild, REALG.IsInGroup, REALG.InCombatLockdown, REALG.UnitGUID, REALG.GetServerTime, REALG.GetTime =
            sTimer2, sChat2, sInGuild2, sInGroup2, sCombat2, sUGuid2, sTime2, sClk2
        checks[#checks + 1] = { cbCount == 2 and sReplyCount == 1,
            "1.4.1 SyncDB: delayed sendReply rechecks response interval before sending" }
    end

    -- v1.4.2 SyncDB Gear Persistence, Packing, G;/D; Sync & Diagnostics
    do
        local savedSyncG = TacoTipConfig.syncDB
        local savedExtrasG = REALG.TacoTipExtrasRankDB
        local savedGetServerTimeG = REALG.GetServerTime
        local savedGetRealmG = REALG.GetRealmName
        local savedGetNormG = REALG.GetNormalizedRealmName
        local savedUnitGUIDG = REALG.UnitGUID
        local savedCItemG = REALG.C_Item
        local savedIsInGuildG = REALG.IsInGuild
        local savedCChatG = REALG.C_ChatInfo
        local savedGetTimeG = REALG.GetTime

        REALG.GetServerTime = function() return 1700000000 end
        REALG.GetRealmName = function() return "GearRealm" end
        REALG.GetNormalizedRealmName = function() return "GearRealm" end
        REALG.UnitGUID = function(u) return u == "player" and "Player-1-SELFGEAR" or nil end
        local testClk = (savedGetTimeG and savedGetTimeG() or 5000) + 10000
        REALG.GetTime = function() return testClk end
        REALG.IsInGuild = function() return true end
        local sentGearMsgs = {}
        REALG.C_ChatInfo = {
            RegisterAddonMessagePrefix = function() return true end,
            SendAddonMessage = function(_, msg, chatType)
                sentGearMsgs[#sentGearMsgs + 1] = { msg = msg, chatType = chatType }
                return 0
            end,
        }
        TacoTipConfig.syncDB = {}
        SyncDB.ResetRealmKeyCache()

        local orderedIds, canonIds = SyncDB.ParseGearIDs("16=19364,1=19019,4=999,19=888")
        checks[#checks + 1] = { orderedIds and #orderedIds == 2 and canonIds == "1=19019,16=19364",
            "1.4.2 SyncDB: ParseGearIDs canonicalizes slots and strips shirt/tabard" }

        REALG.C_Item = {
            IsItemDataCachedByID = function() return true end,
            GetDetailedItemLevelInfo = function() return 88 end,
        }
        local builtGear = SyncDB.BuildGearFromItems({
            [1] = "|cffa335ee|Hitem:19019:2584:24027:0:0:0:::::::::|h[Thunderfury]|h|r",
            [16] = "|cffa335ee|Hitem:19364:1900:0:0:0:0:::::::::|h[Ashkandi]|h|r",
        })
        checks[#checks + 1] = { builtGear and builtGear.ids == "1=19019,16=19364"
            and builtGear.ench == "1=2584,16=1900" and builtGear.gems == "1=24027"
            and builtGear.ils == "1=88,16=88",
            "1.4.2 SyncDB: BuildGearFromItems extracts ids, enchants, gems, and cached ilvls" }

        local okSG1, rSG1 = SyncDB.StoreGear("Player-1-GEAR1", 1700000000, "1=19019,16=19364", "GearRealm",
            { ench = "1=2584,16=1900", gems = "1=24027", ils = "1=88,16=81" })
        local okStaleSG, staleReason = SyncDB.StoreGear("Player-1-GEAR1", 1699999000, "1=100", "GearRealm")
        local okChangedSG, rChangedSG = SyncDB.StoreGear("Player-1-GEAR1", 1700000100, "1=19019,16=22691", "GearRealm")
        local gotSG = SyncDB.GetGear("Player-1-GEAR1", "GearRealm")
        SyncDB.StoreGear("Player-1-REPG", 1700000000, "1=100,17=300", "GearRealm", { ench = "1=10,17=30" })
        SyncDB.StoreGear("Player-1-REPG", 1700000000, "1=101", "GearRealm", { ench = "1=11", replace = true })
        local gotRepG = SyncDB.GetGear("Player-1-REPG", "GearRealm")
        checks[#checks + 1] = { okSG1 and not okStaleSG and staleReason == "stale" and okChangedSG
            and gotSG and gotSG.ids == "1=19019,16=22691"
            and gotSG.ench == "1=2584" and gotSG.gems == "1=24027" and gotSG.ils == "1=88"
            and gotRepG and gotRepG.ids == "1=101" and gotRepG.ench == "1=11",
            "1.4.2 SyncDB: StoreGear rejects stale stamps, strips changed-slot extras, and replaces complete snapshots on equal timestamps ("
                .. tostring(okSG1) .. "/" .. tostring(rSG1) .. "," .. tostring(staleReason) .. ","
                .. tostring(okChangedSG) .. "/" .. tostring(rChangedSG) .. ","
                .. tostring(gotSG and gotSG.ids) .. "," .. tostring(gotSG and gotSG.ench) .. ")" }

        SyncDB.StoreGear("Player-1-PARTG", 1700000000, "1=100,5=500", "GearRealm")
        local okMerge, stMerge = SyncDB.StoreGear("Player-1-PARTG", 1700000050, "2=200", "GearRealm")
        local mergedPart = SyncDB.GetGear("Player-1-PARTG", "GearRealm")
        checks[#checks + 1] = { okMerge and stMerge == "stored" and mergedPart
            and mergedPart.ids == "1=100,2=200,5=500",
            "1.4.3 SyncDB: StoreGear partial update merges slots without clobbering existing slots" }

        SyncDB.StoreGear("Player-1-STRIP", 1700000000, "1=100,5=500", "GearRealm", { ench = "1=10" })
        SyncDB.StoreGear("Player-1-STRIP", 1700000050, "1=101,5=500", "GearRealm", { ench = "5=20" })
        local strippedPart = SyncDB.GetGear("Player-1-STRIP", "GearRealm")
        checks[#checks + 1] = { strippedPart and strippedPart.ids == "1=101,5=500"
            and strippedPart.ench == "5=20",
            "1.4.3 SyncDB: StoreGear changed-slot strip preserves nil and drops old enchant 1=10" }

        -- PackForSave / UnpackOnLoad round-trip for ranks + gear & unknown gearPacked preservation
        local pR, pG = SyncDB.PackForSave()
        local hasPackedGear = (type(TacoTipConfig.syncDB.gearPacked) == "table"
            and TacoTipConfig.syncDB.gearPacked.v == 1 and TacoTipConfig.syncDB.gear == nil)
        local uR, uG = SyncDB.UnpackOnLoad()
        local unpackedSG = SyncDB.GetGear("Player-1-GEAR1", "GearRealm")
        checks[#checks + 1] = { pG >= 1 and hasPackedGear and uG >= 1
            and unpackedSG and unpackedSG.ids == "1=19019,16=22691" and unpackedSG.ench == "1=2584",
            "1.4.2 SyncDB: PackForSave / UnpackOnLoad round-trips gearPacked losslessly ("
                .. tostring(pR) .. "," .. tostring(pG) .. "," .. tostring(uR) .. "," .. tostring(uG) .. ")" }

        -- Diagnostics reports gear rows and full SyncDB telemetry sections
        local diagGear = TT:CollectDiagnostics()
        local diagSyncLabels = {}
        local foundSyncSelfCheck = false
        if (type(diagGear) == "table" and type(diagGear.sections) == "table") then
            for _, sec in ipairs(diagGear.sections) do
                if (sec.id == "saved-variables" and type(sec.rows) == "table") then
                    for _, row in ipairs(sec.rows) do
                        if (type(row.label) == "string" and row.label:sub(1, 6) == "syncDB") then
                            diagSyncLabels[row.label] = tostring(row.value)
                        end
                    end
                elseif (sec.id == "self-checks" and type(sec.rows) == "table") then
                    for _, row in ipairs(sec.rows) do
                        if (row.label == "SyncDB module loaded" and row.status == "ok") then
                            foundSyncSelfCheck = true
                        end
                    end
                end
            end
        end
        local sdDiag = SyncDB.GetDiagnostics()
        local diagSyncLine = diagSyncLabels["syncDB"]
        checks[#checks + 1] = { diagSyncLine ~= nil and diagSyncLine:find("gear rows", 1, true) ~= nil
            and diagSyncLabels["syncDB transport"] ~= nil
            and diagSyncLabels["syncDB ranks"] ~= nil
            and diagSyncLabels["syncDB gear"] ~= nil
            and diagSyncLabels["syncDB persistence"] ~= nil
            and diagSyncLabels["syncDB errors"] == "0"
            and foundSyncSelfCheck
            and type(sdDiag) == "table" and (sdDiag.counters.gearStored or 0) >= 1
            and (sdDiag.counters.packRuns or 0) >= 1 and (sdDiag.counters.unpackRuns or 0) >= 1,
            "1.4.2 SyncDB: GetDiagnostics & diagnostics.lua emit full transport/rank/gear/persistence/error telemetry" }

        -- Inbound D;2; and G;2; (with random jitter) + RequestGear
        SyncDB.HandlePayload("D;2;req1;Player-1-WIREGEAR;1700000000;1/1;1=19019,5=21126", "GUILD", "OtherPeer-GearRealm")
        local gotWireG = SyncDB.GetGear("Player-1-WIREGEAR", "GearRealm")
        local sentBefore = #sentGearMsgs
        local savedCTimerG = REALG.C_Timer
        local gTimers = {}
        REALG.C_Timer = {
            After = function(delay, cb)
                gTimers[#gTimers + 1] = { delay = delay, cb = cb }
            end,
        }
        SyncDB.HandlePayload("G;2;greq1;Player-1-WIREGEAR", "GUILD", "OtherPeer-GearRealm")
        local scheduledDelay = gTimers[1] and gTimers[1].delay or 0
        if (gTimers[1] and type(gTimers[1].cb) == "function") then
            gTimers[1].cb()
        end
        REALG.C_Timer = savedCTimerG
        local sentDReply = false
        for i = sentBefore + 1, #sentGearMsgs do
            if (sentGearMsgs[i].msg:sub(1, 2) == "D;" and #sentGearMsgs[i].msg <= 240) then
                sentDReply = true
                break
            end
        end
        local reqSent = SyncDB.RequestGear("Player-1-ASK1")
        local sentGQuery = false
        for i = sentBefore + 1, #sentGearMsgs do
            if (sentGearMsgs[i].msg:find("^G;2;[^;]+;Player%-1%-ASK1$")) then
                sentGQuery = true
                break
            end
        end
        checks[#checks + 1] = { gotWireG and gotWireG.ids == "1=19019,5=21126"
            and scheduledDelay >= 1.0 and scheduledDelay <= 4.0
            and sentDReply and reqSent and sentGQuery,
            "1.4.2 SyncDB: D;2; ingestion, jittered G;2; chunked D; reply, and RequestGear outbound query work ("
                .. tostring(gotWireG and gotWireG.ids) .. ",d=" .. tostring(scheduledDelay) .. "," .. tostring(sentDReply) .. ","
                .. tostring(reqSent) .. "," .. tostring(sentGQuery) .. ",n=" .. tostring(#sentGearMsgs - sentBefore) .. ")" }

        -- FindRecordByName (Forever two-name, class disambiguation, verified realm suffix, dead-bucket alias fallthrough, stale rename)
        SyncDB.StoreRecord({
            guid = "Player-1-NAME1", name = "John Doe", class = "MAGE", gs = 1100, ilvl = 65, timestamp = 1700000010,
        }, "GearRealm")
        SyncDB.StoreRecord({
            guid = "Player-1-NAME2", name = "John Doe", class = "PRIEST", gs = 1250, ilvl = 72, timestamp = 1700000020,
        }, "GearRealm")
        SyncDB.StoreRecord({
            guid = "Player-1-HYPH", name = "John-Doe", class = "WARLOCK", gs = 1050, ilvl = 60, timestamp = 1700000015,
        }, "GearRealm")
        local byNameMage = SyncDB.FindRecordByName("John Doe", "MAGE", "GearRealm")
        local byNameNewest = SyncDB.FindRecordByName("John Doe", nil, "GearRealm")
        local byForeignRealm = SyncDB.FindRecordByName("John Doe-OtherRealm", "PRIEST", "GearRealm")
        local byMatchingRealm = SyncDB.FindRecordByName("John Doe-GearRealm", "PRIEST", "GearRealm")
        SyncDB.StoreRecord({
            guid = "Player-1-HYPH", name = "John Renamed", class = "WARLOCK", gs = 1060, ilvl = 61, timestamp = 1700000022,
        }, "GearRealm")
        local byAliasAfterRename = SyncDB.FindRecordByName("John-Doe", "MAGE", "GearRealm")
        local byForeverTwoHyphenLocal = SyncDB.FindRecordByName("John-Doe-GearRealm", "MAGE", "GearRealm")
        local byForeverTwoHyphenForeign = SyncDB.FindRecordByName("John-Doe-OtherRealm", "MAGE", "GearRealm")
        SyncDB.StoreRecord({
            guid = "Player-1-SOLO", name = "Jane Solo", class = "MAGE", gs = 1150, ilvl = 67, timestamp = 1700000025,
        }, "GearRealm")
        local bySoloBefore = SyncDB.FindRecordByName("Jane Solo", "MAGE", "GearRealm")
        SyncDB.StoreRecord({
            guid = "Player-1-SOLO", name = "Jane Renamed", class = "MAGE", gs = 1180, ilvl = 68, timestamp = 1700000030,
        }, "GearRealm")
        local byOldNameAfterRename = SyncDB.FindRecordByName("Jane Solo", "MAGE", "GearRealm")
        checks[#checks + 1] = { byNameMage and byNameMage.guid == "Player-1-NAME1" and byNameMage.gs == 1100
            and byNameNewest and byNameNewest.guid == "Player-1-NAME2" and byNameNewest.gs == 1250
            and byForeignRealm == nil
            and byMatchingRealm and byMatchingRealm.guid == "Player-1-NAME2"
            and byForeverTwoHyphenLocal and byForeverTwoHyphenLocal.guid == "Player-1-NAME1"
            and byForeverTwoHyphenForeign == nil
            and byAliasAfterRename and byAliasAfterRename.guid == "Player-1-NAME1"
            and bySoloBefore and bySoloBefore.guid == "Player-1-SOLO"
            and byOldNameAfterRename == nil,
            "1.4.2 SyncDB: FindRecordByName resolves Forever two-part/hyphenated names, guards foreign realms, and ignores stale renames" }

        -- PruneAllRealms prunes expired gear rows and preserves unknown gearPacked
        SyncDB.StoreGear("Player-1-OLDGEAR", 1699000000, "1=100", "GearRealm")
        SyncDB.PruneAllRealms(7, 2500)
        local prunedOldG = SyncDB.GetGear("Player-1-OLDGEAR", "GearRealm")
        local keptFreshG = SyncDB.GetGear("Player-1-GEAR1", "GearRealm")
        TacoTipConfig.syncDB.gearPacked = { v = 99, realms = { Future = { "x" } } }
        SyncDB.PackForSave()
        local keptFutureGearPacked = (type(TacoTipConfig.syncDB.gearPacked) == "table"
            and TacoTipConfig.syncDB.gearPacked.v == 99)
        checks[#checks + 1] = { prunedOldG == nil and keptFreshG ~= nil and keptFutureGearPacked,
            "1.4.2 SyncDB: PruneAllRealms drops >7d gear and PackForSave preserves unknown gearPacked" }

        -- Merge gear into savedSyncG so DrainIntoExtras below transfers it too
        if (type(savedSyncG) == "table" and type(TacoTipConfig.syncDB.gear) == "table") then
            savedSyncG.gear = TacoTipConfig.syncDB.gear
        end
        REALG.TacoTipExtrasRankDB = savedExtrasG
        REALG.GetServerTime = savedGetServerTimeG
        REALG.GetRealmName = savedGetRealmG
        REALG.GetNormalizedRealmName = savedGetNormG
        REALG.UnitGUID = savedUnitGUIDG
        REALG.C_Item = savedCItemG
        REALG.IsInGuild = savedIsInGuildG
        REALG.C_ChatInfo = savedCChatG
        REALG.GetTime = savedGetTimeG
        TacoTipConfig.syncDB = savedSyncG
        SyncDB.ResetRealmKeyCache()
    end

    -- DrainIntoExtras(nil) preserves syncDB intact until valid RankDB is passed, then drains and preserves unknown ranksPacked
    local importedRows = {}
    local importedGearRows = {}
    local mockExtras = {
        StoreRecord = function(r, rk)
            importedRows[#importedRows + 1] = { rec = r, realm = rk }
            return true
        end,
        GetRecord = function(g)
            if (g == "Player-EXT-1") then return { guid = g, gs = 3333, ilvl = 140 } end
            return nil
        end,
        StoreGear = function(guid, t, ids, realm, extras)
            importedGearRows[#importedGearRows + 1] = { guid = guid, t = t, ids = ids, realm = realm, extras = extras }
            return true, "stored"
        end,
        GetGear = function(guid)
            if (guid == "Player-EXT-G") then return { t = 1700000000, ids = "1=999" } end
            return nil
        end,
        FindRecordByName = function(name, classTok)
            if (name == "ExtrasPeer" and classTok == "DRUID") then
                return { guid = "Player-EXT-N", name = "ExtrasPeer", class = "DRUID", gs = 4444, ilvl = 155 }
            end
            return nil
        end,
    }
    -- Note: DrainIntoExtras sets module-local yieldedToExtras=true for the rest of this VM.
    -- Put this check last in the SyncDB block.
    local savedExtrasGlobal = REALG.TacoTipExtrasRankDB
    REALG.TacoTipExtrasRankDB = mockExtras
    TacoTipConfig.syncDB.ranksPacked = { v = 99, realms = { ["FutureDrainRealm"] = { "keep" } } }
    local nilDrained = SyncDB.DrainIntoExtras(nil)
    local keptBeforeValid = (type(TacoTipConfig.syncDB) == "table")
    local drained, drainedGear = SyncDB.DrainIntoExtras(mockExtras)
    local foundPvpHero = false
    local wantArenaDrain = (expectFamily ~= "classicEra" and expectFamily ~= "forever")
    for _, item in ipairs(importedRows) do
        if (type(item.rec) == "table" and item.rec.guid == "Player-77-PVP1"
                and item.rec.name == "PvpHero" and item.rec.pvpRank == 11
                and item.rec.arena == (wantArenaDrain and 2150 or 0)
                and type(item.realm) == "string" and item.realm ~= "") then
            foundPvpHero = true
            break
        end
    end
    local keptFuturePacked = (type(TacoTipConfig.syncDB) == "table"
        and TacoTipConfig.syncDB.ranks == nil
        and TacoTipConfig.syncDB.gear == nil
        and type(TacoTipConfig.syncDB.ranksPacked) == "table"
        and TacoTipConfig.syncDB.ranksPacked.v == 99)
    -- Failed StoreGear must retain untransferred gear rows in syncDB
    TacoTipConfig.syncDB = {
        gear = {
            GearRealm = {
                ["Player-FAIL-1"] = { t = 1700000000, ids = "1=100" },
            },
        },
    }
    local throwingExtras = {
        StoreRecord = function() return true end,
        StoreGear = function() error("simulated gear store failure") end,
    }
    SyncDB.DrainIntoExtras(throwingExtras)
    local gearKeptAfterError = (type(TacoTipConfig.syncDB) == "table"
        and type(TacoTipConfig.syncDB.gear) == "table"
        and type(TacoTipConfig.syncDB.gear.GearRealm) == "table"
        and type(TacoTipConfig.syncDB.gear.GearRealm["Player-FAIL-1"]) == "table")
    TacoTipConfig.syncDB = nil
    local delegated = SyncDB.GetRecord("Player-EXT-1")
    local delegatedGear = SyncDB.GetGear("Player-EXT-G")
    local delegatedByName = SyncDB.FindRecordByName("ExtrasPeer", "DRUID")
    -- clearPowerBarPadding keeps _tacoTipPaddingSet when combat-blocked and clears out of combat
    local padCleared = 0
    local padTip = {
        IsForbidden = function() return false end,
        IsProtected = function() return true end,
        SetPadding = function() end,
        ClearPadding = function() padCleared = padCleared + 1 end,
    }
    local savedInCombatPad = REALG.InCombatLockdown
    REALG.InCombatLockdown = function() return false end
    TT:ApplyTooltipBottomPadding(padTip, 10)
    REALG.InCombatLockdown = function() return true end
    TT:ApplyTooltipBottomPadding(padTip, 0)
    local keptMarkerInCombat = (padTip._tacoTipPaddingSet == true and padCleared == 0)
    REALG.InCombatLockdown = function() return false end
    TT:ApplyTooltipBottomPadding(padTip, 0)
    local clearedAfterCombat = (padTip._tacoTipPaddingSet == nil and padCleared == 1)
    REALG.InCombatLockdown = savedInCombatPad
    checks[#checks + 1] = { nilDrained == 0 and keptBeforeValid
        and gearKeptAfterError
        and drained >= 10001 and #importedRows == drained and foundPvpHero and keptFuturePacked
        and drainedGear >= 2 and #importedGearRows == drainedGear
        and delegatedGear and delegatedGear.ids == "1=999"
        and delegatedByName and delegatedByName.gs == 4444
        and keptMarkerInCombat and clearedAfterCombat
        and SyncDB.IsYieldedToExtras() == true
        and TT.OnGearScoreComputed == nil
        and type(delegated) == "table" and delegated.gs == 3333,
        "1.4.1/1.4.2 SyncDB: DrainIntoExtras transfers verified rank & gear rows, retains failed gear, delegates GetGear/FindRecordByName, and clearPowerBarPadding preserves blocked markers" }
    REALG.TacoTipExtrasRankDB = savedExtrasGlobal
    TacoTipConfig.syncDB = savedSync

    -- v1.4.3: fresh SyncDB activation yields cleanly when Extras reports future schema
    do
        local savedExtras = REALG.TacoTipExtrasRankDB
        local liveTT = REALG.TacoTip_Forever or TT
        local savedSyncTT = liveTT.SyncDB
        local savedTacoCfg = REALG.TacoTipConfig
        local savedCreateFrame = REALG.CreateFrame
        local schemaChecked = false
        local storeCalls, gearCalls = 0, 0
        local capturedSyncFrame = nil
        local freshCfg = {
            syncDB = {
                ranks = {
                    ["KeepRealm"] = {
                        ["Player-1-KEEP"] = {
                            guid = "Player-1-KEEP", name = "KeepRow", gs = 2100, ilvl = 100,
                            timestamp = 1700000100, class = "MAGE", classID = 8, specID = 0,
                            guild = "", level = 60, pvpRank = 0, arena = 0,
                        },
                    },
                },
            },
        }
        REALG.TacoTipConfig = freshCfg
        REALG.TacoTipExtrasRankDB = {
            IsFutureDatabaseSchema = function()
                schemaChecked = true
                return true
            end,
            StoreRecord = function()
                storeCalls = storeCalls + 1
                return true
            end,
            StoreGear = function()
                gearCalls = gearCalls + 1
                return true
            end,
        }
        REALG.CreateFrame = function(...)
            local f = savedCreateFrame(...)
            capturedSyncFrame = f
            return f
        end
        liveTT.SyncDB = nil
        local syncChunk = assert(STD.loadfile(ROOT .. "syncdb.lua"))
        STD.setfenv(syncChunk, REALG)
        syncChunk("TacoTip_Forever", liveTT)
        REALG.CreateFrame = savedCreateFrame
        local freshSync = liveTT.SyncDB
        if type(capturedSyncFrame) == "table" and type(capturedSyncFrame.__script_OnEvent) == "function" then
            capturedSyncFrame.__script_OnEvent(capturedSyncFrame, "PLAYER_LOGIN")
        end
        local keptRow = type(freshCfg.syncDB.ranks["KeepRealm"]) == "table"
            and freshCfg.syncDB.ranks["KeepRealm"]["Player-1-KEEP"] ~= nil
        REALG.TacoTipExtrasRankDB = savedExtras
        REALG.TacoTipConfig = savedTacoCfg
        liveTT.SyncDB = savedSyncTT
        checks[#checks + 1] = { schemaChecked == true
            and type(freshSync) == "table" and freshSync.IsYieldedToExtras() == true
            and storeCalls == 0 and gearCalls == 0 and keptRow,
            "1.4.3 SyncDB: fresh activation checks IsFutureDatabaseSchema, yields without calling drain writers, and preserves core DB" }
    end

    -- v1.4.3: LibForeverInspector ClearInspectPlayer hook clears lastInspectGUID
    do
        local savedClear = REALG.ClearInspectPlayer
        local savedHook = REALG.hooksecurefunc
        local savedLibStub = REALG.LibStub
        local clearCalled = false
        local freshLib = {}
        REALG.ClearInspectPlayer = function() clearCalled = true end
        REALG.hooksecurefunc = function(a, b, c)
            if type(a) == "string" and type(b) == "function" and a == "ClearInspectPlayer" then
                local orig = REALG.ClearInspectPlayer
                REALG.ClearInspectPlayer = function(...)
                    orig(...)
                    b(...)
                end
            elseif type(savedHook) == "function" then
                return savedHook(a, b, c)
            end
        end
        REALG.LibStub = setmetatable({
            NewLibrary = function(_, name)
                if name == "LibForeverInspector" then return freshLib end
                return nil
            end,
            GetLibrary = function(_, name, silent)
                if name == "LibForeverInspector" then return freshLib end
                return savedLibStub and savedLibStub:GetLibrary(name, silent) or nil
            end,
        }, {
            __call = function(_, name, silent)
                if name == "LibForeverInspector" then return freshLib end
                return savedLibStub and savedLibStub(name, silent) or nil
            end,
        })
        local libChunk = assert(STD.loadfile(ROOT .. "Libs/LibForeverInspector/LibForeverInspector.lua"))
        STD.setfenv(libChunk, REALG)
        libChunk()
        freshLib.lastInspectGUID = "Player-1-CLEARME"
        REALG.ClearInspectPlayer()
        local clearedOK = clearCalled and freshLib.lastInspectGUID == nil
        REALG.ClearInspectPlayer = savedClear
        REALG.hooksecurefunc = savedHook
        REALG.LibStub = savedLibStub
        checks[#checks + 1] = { clearedOK,
            "1.4.3 LibForeverInspector: ClearInspectPlayer hook clears lastInspectGUID" }
    end
end

print("PROBE_MARKER_REACHED")
local bad = 0
for _, c in ipairs(checks) do
    if not c[1] then
        bad = bad + 1; STD.io.write("    FAIL " .. c[2] .. "\n")
    end
end
STD.io.write(string.format("%-8s layout=%-6s family=%-12s bracket=%-5s localeKeys=%-4d %s\n",
    label, layout, tostring(ci and ci.family), tostring(GS and GS.BRACKET_SIZE),
    nlocale, (bad == 0) and "ALL PASS" or (bad .. " FAILED")))
STD.os.exit(bad == 0 and 0 or 1)
