-- Simulate WoW's load environment for the locale layer.
local _hp = ((arg and arg[0]) or "Tests/harness/locale_test.lua"):gsub("\\", "/")
local _hd = _hp:match("^(.*)/[^/]*$") or "."
local D = dofile(_hd .. "/root.lua") .. "/Locale/"
local results = {}
-- family, when given, stands in for LibForeverInspector. The locale selector
-- pins WotLK Titanforge to Simplified Chinese, and that branch is unreachable
-- without a stub, so it needs one.
local function scenario(clientLocale, override, family)
  -- fresh env
  _G.TACOTIP_LOCALES, _G.TACOTIP_LOCALE, _G.TACOTIP_ACTIVE_LOCALE = nil, nil, nil
  _G.GetLocale = function() return clientLocale end
  _G.TacoTipConfig = override and { locale_override = override } or {}
  if (family) then
    _G.LibStub = function(name)
      if (name == "LibForeverInspector") then
        return { IsWotlk = function(self) return family == "titanforge" end }
      end
    end
  else
    _G.LibStub = nil
  end
  for _, f in ipairs { "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW", "enUS" } do
    local chunk = assert(loadfile(D .. f .. ".lua"))
    chunk()
  end
  return _G.TACOTIP_LOCALE, _G.TACOTIP_ACTIVE_LOCALE
end
local function probe(name, clientLocale, override, expectKey, expectVal, family)
  local L, active = scenario(clientLocale, override, family)
  local n = 0; for _ in pairs(L) do n = n + 1 end
  local got = L[expectKey]
  local ok = (got == expectVal)
  results[#results + 1] = string.format("%-34s active=%-6s keys=%-4d %s=%-22s %s",
    name, tostring(active), n, expectKey, tostring(got), ok and "PASS" or ("FAIL exp=" .. tostring(expectVal)))
  return ok
end
local allok = true
allok = probe("deDE client", "deDE", nil, "Player", "Spieler") and allok
allok = probe("esES client", "esES", nil, "Player", "Jugador") and allok
allok = probe("frFR client", "frFR", nil, "Player", "Joueur") and allok
allok = probe("ruRU client", "ruRU", nil, "Player", "Игрок") and allok
allok = probe("zhCN client", "zhCN", nil, "Player", "玩家") and allok
allok = probe("zhTW client", "zhTW", nil, "Player", "玩家") and allok
allok = probe("enUS client", "enUS", nil, "Player", "Player") and allok
allok = probe("enGB -> enUS", "enGB", nil, "Player", "Player") and allok
allok = probe("ptBR client", "ptBR", nil, "Player", "Jogador") and allok
allok = probe("itIT client", "itIT", nil, "Player", "Giocatore") and allok
allok = probe("koKR client", "koKR", nil, "Player", "플레이어") and allok
allok = probe("esMX client", "esMX", nil, "Player", "Jugador") and allok
-- override wins over client locale
allok = probe("deDE client, enUS override", "deDE", "enUS", "Player", "Player") and allok
allok = probe("enUS client, deDE override", "enUS", "deDE", "Player", "Spieler") and allok
allok = probe("enUS client, zhCN override", "enUS", "zhCN", "Player", "玩家") and allok
-- unknown locale falls back to English
allok = probe("unknown locale", "xxXX", nil, "Player", "Player") and allok
-- Titanforge is pinned to Simplified Chinese regardless of what GetLocale()
-- reports, because it is the Chinese build of WotLK.
allok = probe("titanforge, enUS client", "enUS", nil, "Player", "玩家", "titanforge") and allok
allok = probe("titanforge, deDE client", "deDE", nil, "Player", "玩家", "titanforge") and allok
allok = probe("titanforge, zhTW client", "zhTW", nil, "Player", "玩家", "titanforge") and allok
-- ...but an explicit override still wins on Titanforge.
allok = probe("titanforge, enUS override", "enUS", "enUS", "Player", "Player", "titanforge") and allok
allok = probe("titanforge, deDE override", "enUS", "deDE", "Player", "Spieler", "titanforge") and allok
-- The other four clients are NOT pinned: they follow the client language.
allok = probe("classicEra, deDE client", "deDE", nil, "Player", "Spieler", "classicEra") and allok
allok = probe("tbc, enUS client", "enUS", nil, "Player", "Player", "tbc") and allok
allok = probe("retail, ruRU client", "ruRU", nil, "Player", "Игрок", "retail") and allok
allok = probe("forever, frFR client", "frFR", nil, "Player", "Joueur", "forever") and allok
-- all 11 registered
local _, _ = scenario("enUS", nil)
local cnt = 0; for _ in pairs(_G.TACOTIP_LOCALES) do cnt = cnt + 1 end
results[#results + 1] = string.format("%-34s registered_locales=%d %s", "registry", cnt, cnt == 11 and "PASS" or "FAIL")
if cnt ~= 11 then allok = false end
-- Non-Latin Character/Inspect frame fonts must use each script's client font
-- (FRIZQT__.TTF lacks Cyrillic, Hangul, and CJK glyphs).
local frameFontKeys = {
  "CHARACTER_FRAME_GS_TITLE_FONT",
  "CHARACTER_FRAME_GS_VALUE_FONT",
  "CHARACTER_FRAME_ILVL_TITLE_FONT",
  "CHARACTER_FRAME_ILVL_VALUE_FONT",
  "INSPECT_FRAME_GS_TITLE_FONT",
  "INSPECT_FRAME_GS_VALUE_FONT",
  "INSPECT_FRAME_ILVL_TITLE_FONT",
  "INSPECT_FRAME_ILVL_VALUE_FONT",
}
for _, case in ipairs({
  { name = "koKR client frame fonts",    client = "koKR", override = nil,    expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\NanumGothic-Regular.ttf" },
  { name = "enUS + koKR override fonts", client = "enUS", override = "koKR", expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\NanumGothic-Regular.ttf" },
  { name = "ruRU client frame fonts",    client = "ruRU", override = nil,    expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\NotoSans-Regular.ttf" },
  { name = "enUS + ruRU override fonts", client = "enUS", override = "ruRU", expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\NotoSans-Regular.ttf" },
  { name = "zhCN client frame fonts",    client = "zhCN", override = nil,    expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\WenQuanYiMicroHei.ttf" },
  { name = "enUS + zhCN override fonts", client = "enUS", override = "zhCN", expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\WenQuanYiMicroHei.ttf" },
  { name = "zhTW client frame fonts",    client = "zhTW", override = nil,    expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\WenQuanYiMicroHei.ttf" },
  { name = "enUS + zhTW override fonts", client = "enUS", override = "zhTW", expect = "Interface\\AddOns\\TacoTip\\Media\\Fonts\\WenQuanYiMicroHei.ttf" },
}) do
  local L = scenario(case.client, case.override)
  local badFonts = {}
  for _, k in ipairs(frameFontKeys) do
    if L[k] ~= case.expect then
      badFonts[#badFonts + 1] = k .. "=" .. tostring(L[k])
    end
  end
  local ok = (#badFonts == 0)
  if not ok then allok = false end
  results[#results + 1] = string.format("%-34s count=%d %s", case.name, #frameFontKeys,
    ok and "PASS" or ("FAIL " .. table.concat(badFonts, ",")))
end
-- Structural parity. TacoTipApplyLocale backfills a missing key from English,
-- so the runtime probe above cannot see a translation that silently lost one.
-- Compare the keyed sets and the format placeholders of every table against
-- enUS directly.
local base = _G.TACOTIP_LOCALES and _G.TACOTIP_LOCALES.enUS
local missing, extra, placeholder = 0, 0, 0
if (type(base) == "table") then
  local function keyed(t)
    local out = {}
    for k, v in pairs(t) do if type(k) == "string" then out[k] = v end end
    return out
  end
  local function signature(v)
    local out = {}
    for token in tostring(v):gmatch("%%%a") do out[#out + 1] = token end
    return table.concat(out, ",")
  end
  local b = keyed(base)
  for code, t in pairs(_G.TACOTIP_LOCALES) do
    if (code ~= "enUS" and type(t) == "table") then
      for k, v in pairs(b) do
        if (t[k] == nil) then
          missing = missing + 1
        elseif (type(v) == "string" and type(t[k]) == "string"
              and signature(v) ~= signature(t[k])) then
          placeholder = placeholder + 1
        end
      end
      for k in pairs(t) do
        if (type(k) == "string" and b[k] == nil) then extra = extra + 1 end
      end
    end
  end
end
results[#results + 1] = string.format("%-34s missing=%d extra=%d placeholder=%d  %s",
  "structural parity", missing, extra, placeholder,
  (missing == 0 and extra == 0 and placeholder == 0) and "PASS" or "FAIL")
if (missing + extra + placeholder) > 0 then allok = false end
print(table.concat(results, "\n"))
print("\n" .. (allok and "ALL PASS" or "FAILURES PRESENT"))
if not allok then os.exit(1) end
