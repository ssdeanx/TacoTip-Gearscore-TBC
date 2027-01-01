# AGENTS.md

start here. the detail lives in the linked files — read them before your first
edit. this file is an index, not a second copy.

## what this repo is

two addons, one repo: **TacoTip** (root, v1.4.3) and **TacoTip Extras**
(`TacoTip_Extras/`, v1.6.1), for five client families (era 11509, tbc
20506, titanforge 38002, forever 16001 / 16002 (1.60.2 PTR), retail
120105 / 120107).
both READMEs carry a pending in-game verification status on WoW Forever
(`16001` / `16002` 1.60.2 PTR); the 2026-12-31 `v1.4.3` / `v1.6.1` tree hardens
`LibForeverInspector` (cross-unit inspect buffer contamination fixes, manual
`InspectFrame_Show` / `PlayerSpellsFrame:IsInspecting()` isolation, Retail
`GetSpecialization` index fix, `isSecretValue` guards), `main.lua`
(`TT.safeIsUnitTooltip`, `TT.canSafelyRefreshTooltip`, `safeCall` wrappers,
`C_Secrets.CanCompareUnitTokens`), `syncdb.lua` (`167/200` Lua 5.1 local slots,
`LE_PARTY_CATEGORY_INSTANCE` `groupChatType`, taint-safe
`ChannelFrame.ChannelList:Update` post-hook, `StoreGear` partial merge,
`isFutureSchema` yield), and `TacoTip_Extras` (`Core.IsFutureDatabaseSchema`,
`Cache` 3-tier eviction, `RankDB` partial `StoreGear` & `O(1)` `nameIndex`
eviction, `RankSync` `LE_PARTY_CATEGORY_INSTANCE` & inbound `R`/`S`/`T`/`D`
self/realm/epoch guards, `Scanner` incomplete-snapshot rejection, `Tooltips`
fail-closed `IsTooltipType(Unit)`, `RankBrowser` in-place 100k optimizations),
with `wowlua_ls check .` at 0 errors and 29 baseline `unused-function` warnings
(`98.2%` coverage, `79` classes, `2,700/3,262` annotated functions, `1,250`
hidden hints), building on `v1.4.2` / `v1.6.0` (core `syncdb.lua` bounded `2,500`-player chunk-packed gear persistence
(`gearPacked`, `StoreGear`, `GetGear`, `BuildGearFromItems`, `PruneAllRealms`
gear pruning, `G;`/`D;` wire sync + `RequestGear`, `DrainIntoExtras` gear
transfer), gates `arena` persistence off on Forever and Classic Era
(`SyncDB.ClientHasArena()`), adds enterprise zero-sink `SyncDB.GetDiagnostics()`
telemetry surfaced in `diagnostics.lua` (`/tt diag`: `syncDB transport`,
`ranks`, `gear`, `persistence`, `errors`), bridges `/tt guild` to Extras
`RankDB.FindRecordByName` + `SyncDB.FindRecordByName`, clears all `79` updated
`wowlua_ls` errors and `5` warnings with zero suppressions (`98.4%` coverage,
`79` classes, `2,640/3,204` annotated functions, `1,171` hidden hints, `29`
`unused-function` warnings), and adds cross-client `RefreshData()` / `senderGUID` /
UTF-8 / Retail `12.2.0` PTR `IsProtectedFunction` guards, building on
`v1.4.1` / `v1.5.9` (chunk-packed SavedVariables persistence eliminating Lua 5.1
`constant table overflow` errors on 65k–100k+ player realms while preserving
`100,000`-player capacity and 30-day retention, core `syncdb.lua` `10,000`-player
DB + `R;2` sync, and `diagnostics.lua` `ranksPacked`/`gearPacked` & `syncDB` row
reporting), `v1.4.0` (`C_Secrets.ShouldUnitIdentityBeSecret`,
`primaryInfo.tooltipData.guid`, and `lines[i].unitToken` guards in
`refreshUnitTooltip`, `TT:SampleUnresolvedUnit` `owner:GetName()` `pcall` +
`isSecretValue`, `progression_quiet_migrated`, `tooltip_strata`, and the
embedded Dashboard **Changelog** tab), `v1.3.9` (bundled `Media/Fonts/`
Character/Inspect frame fonts for `koKR`/`ruRU`/`zhCN`/`zhTW`, Dashboard
General sound toggle, What's New disable button, high-water `peakLevel` quiet
progression defaults, aura-tooltip `RefreshData()` guards), and `v1.3.8` /
`v1.5.8`'s upgraded interactive Gear Inspector popup, broader Scanner gear
persistence, and `RankSync` `RankDB.GetGear` peer fallback. the root doubles
as the workshop — `desks/`, `bench/`, `Tools/`, `docs/`, `Tests/` are not
shipped; `OLD/` was removed in 45ea3ca.

## client families — classic vs forever (camelot)

the five clients are two API worlds. never cross them.

- **classic era 11509, tbc 20506, titanforge 38002** use the classic talent
  API (`GetNumTalentTabs`, `GetTalentInfo`, `GetTalentTabInfo`,
  `GetActiveTalentGroup`), installed by `Blizzard_DeprecatedSpecialization`
  (`## AllowLoadGameType: classic, standard`). `LibForeverInspector`'s
  `spec_table` / `talents_table` are this data. **the old tables are classic
  clients and are not valid for forever.**
- **forever 16001 is camelot, and its project id is 18 — not MAINLINE.**
  `Interface/AddOns/Blizzard_ProjectConstants/Camelot/ProjectConstants.lua:1-2`
  is the whole file and reads `WOW_PROJECT_CAMELOT = 18; WOW_PROJECT_ID =
  WOW_PROJECT_CAMELOT;`. older notes here said `WOW_PROJECT_ID` was MAINLINE
  (1); they were wrong, and reading identity from MAINLINE alone makes
  `isMainline` false on Forever, which then only reaches the right family via
  the 16000-19999 interface-band fallback. when that slot is unreadable the
  whole add-on classifies Forever as `unknown` and every `isForever` branch
  switches off silently. `LibForeverInspector` reads `WOW_PROJECT_CAMELOT`
  FIRST and keeps the band only as a fallback. the split is still the interface
  version, and the UI lives in the
  `Camelot` folders (`Blizzard_PlayerSpells/Camelot/ClassTalents/…`,
  `Blizzard_InspectUI/Camelot/…`). In a Blizzard TOC, `[Game]` resolves to
  Camelot and `[Family]` resolves to the Mainline family.
- **a forever specialization is class-level; a class has three talent
  trees.** `C_SpecializationInfo.GetSpecializationInfo` answers the class
  spec ("Shaman"), which is why a retail-style talents line printed
  `Talents: Shaman`. The trees are trait node groups: names/icons come from
  `C_Traits.GetGroupDisplayInfoByTreeID(treeID)` (the struct carries
  `displayName` and `icon`); per-tree points come from
  `C_Traits.GetGroupCurrencyInfo(configID, groupIDs)` → `spentInTree`, and
  the inspected player's trait config is the documented constant
  `Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID = -1`
  (`TraitConstantsDocumentation.lua:352`), which Blizzard's Camelot
  `ClassTalentsFrame` loads for the inspect frame
  (`Interface/AddOns/Blizzard_PlayerSpells/ClassTalents/Blizzard_ClassTalentsFrame.lua:887`,
  `RefreshConfigID` -> `SetConfigID(..., INSPECT_TRAIT_CONFIG_ID)`). The
  `validInspect` gate is `C_Traits.HasValidInspectData()`
  (`SharedTraitsDocumentation.lua`): `true` means the client has the
  inspected player's trait config loaded. That config is
  the inspected player's ACTIVE group; the inactive group is attempted
  through `C_SpecializationInfo.GetTalentInfo` with `isInspect = true`,
  `target = <unit>`, `groupIndex = <g>` and is drawn only when the client
  answers.
  There are **primary and secondary spec groups** (dual spec at 40); the
  number of groups is `GetNumSpecGroups()` and Blizzard gates the second tab
  on `> 1` (`Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua:124`).
  The classic talent globals are not loaded on camelot.
- **if forever needs a spec icon or tree-name table, it must be a
  camelot-only table** (or read from `C_Traits`), gated on `isForever`.
  never build it from `lib.spec_table` / `lib.talents_table`.
- **forever uses two-part names (`firstName`, `surname`) gated on `RegionalUniqueNamesEnabled()`.**
  On `origin/forever` (`Blizzard_FrameXMLUtil/Camelot/NameUtil.lua:4-12`,
  `Blizzard_UnitPopup/Mainline/UnitPopupUtils.lua:128-129`,
  `SlashCommands.lua:1163`), when `RegionalUniqueNamesEnabled() == true`,
  `UnitName(unit)` returns `(firstName, surname)` — **not** `(name, realm)`.
  Join them with `Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR`
  (`" "`); whispers accept both `"FirstName Surname"` and `"FirstName-Surname"`
  (`ChatFrameEditBox.lua:85`). **Always gate two-name handling strictly on
  `RegionalUniqueNamesEnabled() == true`** (never assume from `isForever` alone
  when the global is absent/false). On Forever, `GetRealmName()` returns `""`
  and there are five ruleset servers per region (PvE, RPPvE, PvP, RPPvP, and upcoming Hardcore);
  `RankDB` separates them via `Realm-<serverID>` from `GetRealmID()`
  (`ConnectionDocumentation.lua:60-68`) or `UnitGUID("player")`
  (`^Player%-(%d+)%-`), cached per session in `lastForeverRealmKey`.
- **every forever change is gated on `isForever` / `CI:IsForever()`**; no
  classic or retail path may shift. the old retail/classic talent block
  keeps its `show_talents and not isForever` gate byte-identical; the camelot
  readout is a separate `show_talents and isForever` branch.
- **the zone row is a client-map read, not a zone scan, and it is NOT
  family-specific.** `C_Map.GetBestMapForUnit(unit)` is documented as *"Only
  works for the player and party members"* (`MapDocumentation.lua:49-60` on
  `origin/forever`/`origin/live`, `:25-32` on the three classic branches — the
  API exists on all five with the same contract), so the row is drawn only
  where the client answers; `C_Map.GetMapInfo(mapID).name` is the localized
  zone (`MapDocumentation.lua:312-325`, `UiMapDetails` at `:696-706`, and it is
  `MayReturnNothing` on the classic branches) and the label is the client's own
  `ZONE` string (`FriendsFrame.lua:1135`). scope is the owner frame's `unit`:
  player/target/party/raid only — nameplates, focus, pets and
  target-of-target are excluded even for players. a unit the client cannot
  place gets no row; never guess one. **the only suppression is combat and
  instance encounters** (`TT:ShouldHideInCombat` plus
  `C_RestrictedActions` `AddOnRestrictionType.Combat`/`.Encounter`, with
  `InCombatLockdown` as the fallback where the restriction API is absent).
  the `isForever` gate was removed on 2026-11-26 by operator direction — the
  row renders on every client family.
- **the forever loot-window tooltip is native and must stay native.** it is
  `GameTooltip:SetLootItem` through a secure tooltip-data delegate
  (`TooltipDataHandler.lua:495-517,537`), the loot element rebuilds it every
  frame from its item button's `OnUpdate` (`LootFrame.lua:464-469`), and its
  data carries secret lines. blizzard documents that taint into `ProcessInfo`
  plus secret line data/text can make the tooltip display no lines
  (`GameTooltip.lua:994-1003`), so TacoTip must not add item rows, re-font,
  cap or restyle that tooltip. normal item tooltips are unaffected.

## forever secrets — the rules that actually bite

read this before touching any `Unit*` call. each rule is from the client
source at the pin and, for the mechanism, [warcraft wiki "it's secret"](https://warcraft.wiki.gg/wiki/Secret_Values).

- **`SecretArguments` governs the ARGUMENT, not the return.** a function
  marked `SecretArguments = "AllowedWhenUntainted"` refuses a secret value
  from add-on code with an immediate Lua error, e.g.
  `bad argument #1 to 'UnitExists' (... Secret values are only allowed during
  untainted execution for this argument.)`. add-on execution is *always*
  tainted, so **never pass a possibly-secret token to such a function**.
  `UnitExists`, `UnitIsPlayer`, `UnitIsConnected`, `UnitIsDeadOrGhost`,
  `UnitInParty`, `UnitGroupRolesAssigned`, `UnitIsSameServer` and
  `UnitDistanceSquared` are all in this class — their *returns* are plain, and
  that is exactly what makes the argument hazard easy to miss.
- **`type(v)` is not a secrecy test.** `type(secret)` returns the real type,
  so a secret string reports `"string"` and a secret number reports
  `"number"`. `type(v) == "string"` therefore does NOT prove a token is safe.
  `type()` is safe to *call* on a secret, which is why nil tests use
  `type(v) == "nil"` rather than `v == nil` — an `==` on the guard's first line
  can raise before the `pcall` beneath it runs.
- **`pcall` does not make the ANSWER safe.** the classic mistake is
  `local ok, v = pcall(UnitCanAttack, ...)` then `if (ok and v == false)`: the
  pcall guarded the call, and the **comparison** is what raises. this exact
  shape lived in the power bar, where `max ~= nil` / `cur ~= nil` ran *before*
  the `isSecretValue` test; both now test `type(v) ~= "nil"` at
  `main.lua:4518` and `:4521` so the value still reaches
  `SetMinMaxValues`/`SetValue` untouched. every other site routes through a
  `safe*` helper or tests the value first. same trap for `UnitIsUnit`,
  `UnitInRaid`, `UnitIsPVP`, and for `x ~= ""` on a secret string. test the
  value (`issecretvalue`) before you compare it, or route through a `safe*`
  helper.
- **`UnitIsEnemy` is not a faction test on this client** (and TacoTip uses it
  nowhere). Forever reports `UnitIsEnemy`/`UnitCanAttack` as "attackable right
  now", false for an unflagged enemy, in a sanctuary or on another shard. a
  faction comparison is `UnitFactionGroup(unit) ~= UnitFactionGroup("player")`,
  and `UnitFactionGroup`'s argument is a cstring under `AllowedWhenUntainted`,
  so the token is tested first.
- **health is never read for display.** `UnitHealth`/`UnitHealthMax` can be
  secret numbers; the safe sink is `StatusBar:SetMinMaxValues`/`SetValue`, which
  is `AllowedWhenTainted` + `BarValue`. TacoTip does not read health at all —
  the bar is Blizzard's own `GameTooltipStatusBar` and the client drives it.
- **no `COMBAT_LOG_EVENT_UNFILTERED`.** it throws on Forever; use unit events
  (`UNIT_HEALTH`, `UNIT_POWER_UPDATE`, `UNIT_SPELLCAST_*`, `PLAYER_REGEN_*`,
  `ENCOUNTER_START`/`_END`, `ZONE_CHANGED_NEW_AREA`). neither addon registers it.
- **only secret BOOLEANS fail a boolean test.** truthiness on a secret string
  or number is allowed and always true; comparisons and arithmetic always
  raise. so `if (secretUnitName)` is legal — `if UnitIsUnit(a,b) then` is not
  (`SecretWhenUnitComparisonRestricted`), and `if (level > 0)` is not.
- **`issecretvalue` / `canaccessvalue` throw too.** both are
  `AllowedWhenUntainted`, so from tainted code a *refused* call returns
  `ok = false` from `pcall` — and a throw means **is secret**. the guard is
  `if (not okSecret or isSec == true) then return true end`; the weak form
  `okSecret and isSec` inverts the one case it exists for.
- **`pcall` does not clear a blocked protected call.** a refused protected
  call can fail with no Lua error at all — the only symptom is the instance
  action counter, which `/reload` does not reset. do not treat `pcall` success
  as proof the call was permitted.
- **`pcall` is never a substitute for secret/restriction guards on Forever.**
  Wrapping `GameTooltip:RefreshData()` or restricted `C_TooltipInfo` / `Unit*` /
  `C_*` calls in `pcall` does not prevent combat/aura taint errors (such as
  `GetUnitAuraByAuraInstanceID(): Auras cannot be accessed when secret while
  tainted by 'TacoTip'`) or `SecretArguments = "AllowedWhenUntainted"` failures
  when `primaryInfo.getterArgs` holds a secret token. Always check
  `origin/forever` (`wow-ui-source`) and pre-validate with
  `TT.tooltipDataReadable` (`canaccesstable`), `isSecretValue`, and getter
  allow-lists (`"GetUnit"` / `"GetWorldCursor"` for unit refreshes; blocking
  `GetUnitAura*`/`GetUnitBuff*`/`GetUnitDebuff*` for item refreshes) before
  invoking Blizzard refresh/tooltip APIs. **Next-session audit:** double-check
  other `pcall`-wrapped Blizzard API and tooltip call sites across core TacoTip
  and `TacoTip_Extras` against `origin/forever` to verify no other sites are
  missing explicit secret/restriction pre-checks.
- **a tooltip-data table is indexed only if `canaccesstable` says so.**
  `issecretvalue(data)` is the WRONG test for the payload handed to an
  Item/Unit post-call: once untainted code stores a secret value as a table
  key, the table is flagged secret *and* inaccessible, and the **index itself**
  raises ("attempted to index a forbidden table") before any test on the result
  could run. `canaccesstable(table)` is the documented predicate ("permissions
  to index secret tables"), is itself `AllowedWhenUntainted`, so `pcall` it and
  read a throw as "not readable". `TT.tooltipDataReadable` is the gate; every
  `data.<field>` read goes through it. this applies to item tooltips and unit
  tooltips alike.
- **`WorldFrame` is anchoring, not secrecy.** `TT:GetMouseFocus()` returns
  `WorldFrame` as the sentinel for "the cursor is over the 3D world, not a UI
  frame" (`main.lua:6627-6633`), and unit hovers in the world anchor off it
  (`main.lua:5702`, `:5735`, `:5767`). it carries no secret payload; do not
  confuse it with the tooltip-data rules above.
- **a unit tooltip for a non-group unit on a restricted map cannot be
  resolved from its own data, and the fix is evidence-gated, not
  family-gated.** `GameTooltip:GetUnit()` is `TooltipUtil.GetDisplayedUnit`
  (`Blizzard_GameTooltip/Mainline/GameTooltip.lua:1035`), which rebuilds the
  token with `UnitTokenFromGUID(tooltipData.guid)`
  (`Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua:34-40`); that function is
  `SecretWhenUnitIdentityRestricted` (`UnitDocumentation.lua:3296-3298`), so on
  an addon-restricted map every non-group unit — every enemy in a battleground
  — hands back a SECRET token that no `Unit*` call accepts, and the tooltip
  data's `guid` is itself secret. `resolveTooltipUnit` correctly refuses it;
  `TT.resolveRestrictedWorldUnit` then recovers `"mouseover"` from plain reads
  only: secret `data.guid` + no unit-frame owner + `TT:GetMouseFocus()` ==
  `WorldFrame` + `UnitExists`/`UnitIsPlayer("mouseover")` plain. that inference
  is the same structural one `isUnitHoverTarget` already relies on, and it is a
  capability test (secret guid present) rather than an `isForever` test on
  purpose: Camelot and live share the contract, and the branch is unreachable
  where secrets do not exist, so the classic family never enters it. a friendly
  player in your raid is NOT restricted (the predicate exempts
  player-controlled and party/raid units), which is why only enemies broke.
  the tooltip can then render chrome, level line and portrait, but not
  GearScore / talents / guild / class colour: `UnitClass`, `UnitGUID` and the
  guild APIs are all withheld there. the model is keyed on the readable name
  (`TT.restrictedUnitNameKey`), never on the token — `"mouseover"` is one string
  for every enemy, so a token key shows the previous opponent's face.
- **`GameTooltip:SetUnit` / `SetLootItem` / `SetLootRollItem` are
  secret-delegated on purpose** (`TooltipDataHandler.lua:582`, `:537-538`;
  `AddTooltipDataAccessorDelegate` `:488-517`). hand a secret token to the
  accessor and let the secure delegate strip taint; never try to re-derive or
  read that token yourself first.
- **test the restrictions without a group or an instance.** engine cvars
  force them on anywhere (wiki-documented; not in the Lua mirror, so
  unverifiable from source): `addonEncounterRestrictionsForced`,
  `addonCombatRestrictionsForced`, `addonMapRestrictionsForced`,
  `addonChallengeModeRestrictionsForced`, `addonPvPMatchRestrictionsForced`,
  `addonChatRestrictionsForced`. they do not persist across a restart.
- **the companion addon follows the SAME rules.** `TacoTip_Extras` has its own
  strong `isSecretValue` (`Core.lua`) and local copy (`RankBrowser.lua`), never
  overrides a `GameTooltip` method, uses no secure attributes, and makes no
  bare `Unit*` call — but it had `x ~= ""` comparisons *before* the secret test
  in `Scanner`/`Cache`/`Frames`/`RankBrowser`/`RankDB`/`RankSync`, and
  `Scanner.capturePlayerCells` stored a possibly-secret `UnitClass` token and
  `UnitLevel` into the rank record (where it was compared, then did `% 1`
  arithmetic, then became a secret cache key). all fixed 2026-11-10. Extras also
  **delegates client identity** to `inspector:IsForever()`/`IsClassic()` etc. and
  must never re-derive it from `WOW_PROJECT_ID` — a MAINLINE test is false on
  Forever. that rule is **not fully held**: `Scoring.lua:124` and `:155` still
  define local `isRetailClient`/`isForeverClient` with `GetBuildInfo` band
  fallbacks (band reads at `Scoring.lua:142,173`, `Scanner.lua:1270`), and
  `Scanner.lua:1252` keeps a local `isRetailClient` too. Core delegation runs
  first in all three, so behavior is correct; the only `WOW_PROJECT_ID` reads
  in Extras are in Core.lua. the retired `LibClassicInspector` name survives
  only in `TacoTipAdapter.lua:266`'s probe list and the inspector's own alias
  registration — the Scoring/Scanner fallbacks no longer name it (removed in
  Extras 1.3.7). verified 2026-12-12.
- **the boundary helpers are the pattern**: `safeUnitExists`,
  `safeUnitIsPlayer`, `safeUnitIsConnected`, `safeUnitIsDeadOrGhost`,
  `safeUnitGUID`, `safeUnitIsUnit` in `LibForeverInspector`, and the `TT.safe*`
  twins in `main.lua`. a new `Unit*` call goes through one of them or states in
  a comment why it cannot be secret. `detect_test` pins the nameplate
  isolation separately from the token test — a refused token is *not* a
  distance skip.
- **a TacoTip-created `BackdropTemplate` frame anchored to a tooltip inherits
  secret anchoring**: on Forever/Live `GetWidth`/`GetHeight` are
  `SecretWhenAnchoringSecret` (`SimpleScriptRegionAPIDocumentation.lua:323-337`),
  and our tainted overlay triggers arithmetic on secret `width`/`height` inside
  `BackdropTemplateMixin:SetupTextureCoordinates` (`Backdrop.lua:189-226`), so
  its `SetupTextureCoordinates` must go through
  `TT.SafeBackdropSetupTextureCoordinates`.

**`main.lua` is at Lua 5.1's 200-local chunk ceiling — watch it.** the client
compiles a chunk with at most 200 LOCAL variables (measured: 200 loads, 201
fails with "main function has more than 200 local variables"), and the 197th is
already one address from a file that will not load at all — the tooltip layer
disappears while every other file still works. the diagnostics report was split
into `diagnostics.lua` on 2026-11-27 for exactly this reason: `main.lua` went
199 → 174. `contract_pins_test` pins the budget and the TOC wiring. when it goes
red, move a self-contained block into its own TOC-loaded file (the diagnostics
split is the template), never delete a feature to make room.

## read these first

| file | holds |
| :--- | :--- |
| `CAIRN.md` | evidence labels and the precedence ladder — how a claim is judged |
| `workshop.md` | the invariants, the client facts that bite, how to run a lane, the wago.tools recipe, package verification |
| `hands-up.md` | signal types, when to escalate, the problems seen in practice |
| `bench/audits/2026-10-20-inspect-and-guild-line-history.md` | the 0.7.9–0.8.3 inspect-frame and guild-line traps, and what is load-bearing now |
| `bench/audits/2026-10-20-session-retrospective.md` | last release: what went wrong and what now prevents it |

## the short version

- **one lane, one complete task**, and use the four skills every time
  (`@desk-open`, `@desk-journal`, `@bench-read`, `@signal-write`); the desk's
  `done` signal is the hand-off — `workshop.md` → "how to run a lane".
- **client truth**: `/home/sam/wow-ui-source`, read-only and
  `origin/`-qualified; client strings the mirror cannot carry: wago.tools;
  the operator's in-game observation outranks both — `workshop.md` and
  `CAIRN.md`.
- **the invariants** — the era range gate, the gearscore formula, the retail
  bracket, the wire format, the saved-variable shapes, the one-argument
  `CanInspect`, no invented translations — are listed once, in `workshop.md`
  → "the invariants". read them before editing.

## commands

    bash Tests/harness/run_all.sh                   # main, 82 invocations (lua5.1)
    LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh    # extras, 14 invocations
    wowlua_ls check .                               # the linter gate: 0 errors, no new warnings
    bash Tools/verify_release.sh --worktree         # tacoTip package, must PASS
    bash Tools/verify_release_extras.sh --worktree  # extras package, must PASS

**`lua5.1` only.** WoW runs Lua 5.1, so `lua5.1` is the only interpreter a gate
may use; never run the suites under `lua5.4` or `luajit` — they accept code the
client would reject and hide Lua 5.1 limits such as the 60-upvalue ceiling.
`run_all.sh` honours a `LUA=` override for other work; leave it unset.

`--worktree` validates the tree you ship; the default validates a commit you
are probably not shipping.

## tooling — linter and editor

**`wowlua-ls` is the project LSP.** run it as `wowlua_ls`; the headless form is
`wowlua_ls check .` and exits 1 on any diagnostic. `.wowluarc.json` follows the
official reference
(`tradeskillmaster.github.io/wowlua-ls/reference/configuration.html`) — do not
invent keys. `flavors` takes four values, `retail` (alias `mainline`),
`classic`, `classic_era`, `forever`, and we declare all four: era 11509 →
`classic_era`, tbc 20506 → `classic` (rolling progression, MoP included),
forever 16001 → `forever`, retail 120105 → `retail`. **Titanforge 38002 has no
flavor and no alias** — the tool models four game versions — so never write
`titanforge`; it is rejected as unknown on every run. third-party code goes in
`library` (scanned for types, diagnostics suppressed), not `ignore` (skipped
entirely), so `LibStub`/`CallbackHandler`/`LibDetours` types stay available.
`ignore`, `flavors`, `diagnostics` and `globals` are **isolated** per config
file: a nested `.wowluarc.json` that omits `flavors` resets them to defaults
instead of inheriting ours.

**`wowlua_ls` is the linter, and `luacheck` is retired.** luacheck carries no
WoW API model — it cannot see `C_*`/`Enum`, frame methods, or the client's
secret-value annotations — so it is not a gate, and `.luacheckrc` is legacy
(kept only so old branches still lint). **Do not use `luac` / `luac5.1` as a
lint, syntax, or verification step** (operator directive, 2026-12-22): it only
 parses/compiles Lua — it cannot lint WoW APIs, flavors, secrets, or frame
methods, and reporting it as verification is misleading. The one exception is
the pre-existing compiler-budget pin inside
`Tests/harness/contract_pins_test.lua`, which runs as part of the lua5.1
harness and must not be copied into ad-hoc commands or summaries. the gate is
`wowlua_ls check .`:
**0 errors, 0 non-`unused-function` warnings, and 29 `unused-function` warnings
(98.4% type coverage, 79 classes, 2,640/3,204 annotated functions, 1,171 hidden hints;
recorded in `README.md`'s `linter:` line)**. the command exits 1 whenever any diagnostic exists, so
"green" means 0 errors plus the baseline held — not exit 0. update that
baseline line when the count legitimately moves; never silence a diagnostic to
move it.

**the `wowlua` compiler (wowlua.dev, 0.13.9) is rejected, not deferred.** four
independent reasons: no Titanforge flavor (E4004, and `wowlua init` writes a TOC
without 38002); `check`/`toc`/`build` all abort on E5001 over `main.lua`'s
upvalue count, and `toc` cannot be run without passing `check`; its `release`
profile bundles and minifies, while our two verifiers demand a 1:1 archive with
the five interface numbers plus one `.toc` per package; and our locale files
execute code and depend on load order, not being JSON data. re-open only with a
Titanforge flavor and a TOC-layout story.

**the LSP's silence is not evidence.** nilability and secrecy are independent
flags in the client's own API docs — `Nilable` and `NeverSecret` per value,
plus the function's `SecretWhen…` predicate — so a secret value can be nil and a
nil value can be secret. a nil test decides presence, never secrecy: ours use
`type(v) == "nil"` so the guard line never compares. the LSP treats `==`/`~=`
against `nil` as allowed, so it cannot stand in for that rule. it also cannot
see through an unannotated guard helper: mark ours
`---@secret-guard value is-secret` or every call site reads as unguarded. and
secrets only appear under the restriction conditions, which in
practice means instanced combat and encounters, so a clean run anywhere else
proves nothing — force them with `addonCombatRestrictionsForced` and
`addonEncounterRestrictionsForced`. it called the power-bar sites clean and
missed the sites now at `main.lua:4518`/`:4521`, so it supplements the rules
here; it does not replace them.

- **never mix `false` sentinel and `nil` in the same local (`lua-language-server` / `wowlua_ls`).**
  Initializing `local x = false` and later assigning `nil` raises `Cannot convert its type to nil`
  in the editor and `always falsy` hints. Use a separate `---@type boolean` resolved flag plus a
  `---@type string?` (or `---@type <T>?`) value local, and annotate `---@type <T>?` on `nil`-initialized
  locals and `---@secret-guard v is-secret` on every file-local `isSecretValue` wrapper.

## do not

- never change anything the player can see — bars, frames, anchors, colors,
  sizes, text — unless the request names it.
- a second symptom gets one line in the report, never an edit.
- under time pressure, report state instead of finishing the job: what changed,
  what didn't, and what was not run.
- no state-changing git — nothing is staged or committed by design; the two
  verifiers are the only permitted git use.
- no browsing from a lane. no hash-based verification — read the code and run
  the suites.
- no new files unless asked. no locale key without a sourced translation.
- do not edit `gearscore.lua` except to guard an existing call.
- never remove, weaken, or rework the FojjiCore `GameTooltip` row block. it is
  specific to FojjiCore, load-bearing, and an operator invariant — see
  `workshop.md` and `hands-up.md`.
- never report "done" with a red tree.
- never call `SetGuildRosterShowOffline` to read guild data (`GetNumGuildMembers()` +
  `GetGuildRosterInfo(1..numTotal)` returns all members; filter `isOnline == true` in memory).
- never read `TacoTipConfig.recentCache[guid].items` — `LibForeverInspector:ExportRecentEntry`
  stores equipped slots under `.i` (`t`, `i`, `ir`, `tp`, `ag`, `sn`, `si`, `sd`, `sx`, `sg`, `ap`, `ft`, `nm`, `rm`, `cl`, `lv`, `fa`, `gu`).
- never treat test-suite passes as a substitute for a code-level audit when asked for deep polish —
  inspect actual runtime code paths, IDE warnings, and `wow-ui-source` contracts first, then run verification once at the end.
