# workshop

where things live, and which skill to load before touching them. detail lives
in the linked files, not here.

## map

| path | role |
| --- | --- |
| `CAIRN.md` | disposition, evidence vocabulary, precedence ladder |
| `hands-up.md` | escalation procedure — when each signal fires |
| `desks/` | one desk per workstream; each owns a `journal.md`, its memory. start at `desks/README.md` |
| `bench/` | shared workspace: findings, verdicts, drafts, reports. start at `bench/README.md` |
| repo root | the shipped addon itself — `TacoTip.toc`, `main.lua`, `diagnostics.lua`, `progression.lua`, `profiles.lua`, `dashboard.lua`, `syncdb.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`, `options.lua`, `Locale/`, `Libs/` |

blizzard truth lives outside the repo at `/home/sam/wow-ui-source`, one
`origin/`-qualified branch per client. it is the only acceptable source for
api claims.

current version state lives in `README.md`, `CHANGELOG.md`, both TOCs, the
`main.lua`/`options.lua` fallbacks and the `load_test.lua` pins (`v1.4.3` /
Extras `v1.6.1`, uncommitted working tree, in-game verification pending on
WoW Forever `16001` / `16002` 1.60.2 PTR).
offline gates last run 2026-12-31: main 82/82
(`lua5.1`), Extras 14/14 (`LUA=lua5.1`), `wowlua_ls check .` 0 errors /
0 non-`unused-function` warnings (29 `unused-function` warnings;
98.2% type coverage, 79 classes, 2,700/3,262 annotated functions, 1,250 hidden hints), both `--worktree`
verifiers PASS. Slot readout:
`LibForeverInspector.lua` 177/200, `main.lua` 182/200, `syncdb.lua` 167/200,
`RankDB.lua` 133/200, `RankSync.lua` 173/200, `RankBrowser.lua` 177/200.

**Planned next version — WoW Forever LFG Integration (`origin/forever` verified):**
- Forever loads `Blizzard_GroupFinder_VanillaStyle` (`## AllowLoadGameType: classic, camelot`, not `Blizzard_GroupFinder`); tooltip hook is `LFGBrowseSearchEntryTooltip_UpdateAndShow(self, resultID)` on custom `LFGBrowseSearchEntryTooltip` (not `GameTooltip`) and row hook is `LFGBrowseSearchEntry_Update(self)`.
- `C_LFGList.GetSearchResultInfo` / `GetSearchResultLeaderInfo` / `GetSearchResultPlayerInfo` / `GetApplicantInfo` carry `SecretInChatMessagingLockdown = true` and `SecretArguments = "AllowedWhenUntainted"` with no per-member GUID; guard lockdown + `isSecretValue(name)` first and resolve via `TT.SyncDB.FindRecordByName(name, classFilename)` (delegating to `TacoTipExtrasRankDB.FindRecordByName`), with optional Phase 2 `N;2;<reqId>;<name>` (`<= 240` bytes) or lockdown-guarded whisper probes for uncached leaders.

**2026-12-24 v1.3.4 / v1.5.4 static type-safety pass (completed; in-game checks remain):**
- Raised `wowlua_ls` type coverage `72.7% -> 76.8%` (`10 -> 38` classes,
  `6,479 -> 5,481` hidden hints, 0 errors / 0 main warnings) across
  `LibForeverInspector.lua`, core TacoTip modules, and `TacoTip_Extras`.
- Surfaced fixes: `CI:IsRetail()`/`CI:IsForever()`/`CI:IsUnknown()` method
  calls in `diagnostics.lua`, `self.def` guard in `dashboard.lua` trophy
  `OnLeave`, `cloneForeverTalents` secret/nil ordering and
  `isInspectCoolingDownImpl` nil narrowing in `LibForeverInspector.lua`,
  nil guards on `GetUnitData`/`GetForeverTalentData`/`What's New` cards, and
  Extras nil guards (`Cache`, `Scoring`, `RankDB`, `Frames`, `RankBrowser`).
- Config hygiene: removed duplicate `"type-mismatch"` in `.wowluarc.json` and
  duplicate `"Tests/"` in `TacoTip_Extras/.wowluarc.json`.

**2026-12-22 v1.3.3 / v1.5.3 prep audit (completed; in-game checks remain):**
- Added WoW Forever 1.60.2 PTR interface `16002` to both TOCs and the release
  verifier (`origin/forever_ptr` = 1.60.2.71567). Forever 1.60.2 API diff is
  only a predicate rename on `UnitFullName`/`UnitNameUnmodified` (unused);
  retail PTR is unchanged at 12.1.7 (`120107`).
- Town load optimizations: `scanNearby()` on `PLAYER_ENTERING_WORLD`,
  Extras `SEED_SLICE_SIZE` 2 → 4, `RankDB` default realm-key memo
  (+ `ResetRealmKeyCache()`), `RetryUnavailableRemote` cooldown check first,
  `Cache.clock()` without `pcall`, Extras armed poll throttled to 0.2s,
  per-render `UnitIsPlayer`/`UnitClass`/hostile-color dedupe in
  `onTooltipSetUnit`.
- Full evidence in `bench/audits/2026-12-22-v1.3.3-prep-audit.md`; desk
  `desks/v1-3-3-16002-and-town-tuning/`.
- Still required before release: in-game verification on WoW Forever
  (`16001` / `16002` 1.60.2 PTR) — especially the 1.60.2 PTR load, Forever
  nameplate scanning, and the `_itemMixins` cache under retry refresh.

## the invariants — do not touch

not style choices. each one has a release behind it.

- **the classic era inspect range gate** — `NEARBY_ASK_YARDS` 20/40,
  `INSPECT_INTERACT_DISTANCE_INDEX` 1, distance-first ordering, the probe
  guard, the learned ceiling, every timing constant. 0.8.3 exists because a
  range regression popped "not in range" at 10k players.
- **the gearscore formula** — the A/B/C tables, `Scale`, `QualityScale`,
  `ITEM_BAND_SCALE`, every `SlotMOD`, the hunter factors, titan grip. the
  numbers are the product.
- **the retail bracket** — held at the shared 1000 by operator decision.
- **the wire format** — `R;2` plus `G`/`D`, 13 fields, the 240-byte door.
- **the saved-variables shapes** — `TacoTipConfig`, `TacoTipExtrasDB`.
- **`CanInspect` is called with ONE argument.** the second argument is
  `showError`: it makes the engine display a message. that is the popup 0.8.3
  removed.
- **no invented translations.** a name you cannot source is left alone and
  reported.
- **`_G.PlaySound` is NEVER replaced or detoured.** Detouring `PlaySound`
  taints `GameMenuFrame` and triggers `ADDON_ACTION_FORBIDDEN` calling `UNKNOWN()`
  when the player clicks "Exit Game" or "Logout" on Classic Era. Out-of-range
  inspect sounds are suppressed at `GetGameMessageInfo` inside
  `UIErrorsMixin:TryDisplayMessage`.
- **container item buttons are strictly excluded from default tooltip re-anchoring.**
  Blizzard's `ContainerFrameItemButton_CalculateItemTooltipAnchors` does NOT
  call `ClearAllPoints()`. If `onGameTooltipSetDefaultAnchor` pins `GameTooltip`
  to `TacoTipDragButton`, bag items get dual anchors, causing the tooltip to
  stretch across the display or collapse off-screen.
- **do not cache incomplete inspect gear.** When `GetInventoryItemTexture` is
  non-nil but `GetInventoryItemLink` is nil, item data is still in-flight from
  the server. Never commit the staged table, never stamp `data.time`, and never
  finalize GearScore: keep the last complete snapshot and retry on the
  `{0.10, 0.20, 0.30, 0.45, 0.65, 0.90}` ladder (`CACHE_RETRY_DELAYS`, six
  attempts, reset per inspection). If the read exhausts, leave the record
  `incomplete` with a progressive `{0.5, 1.0, 2.0}` s `GetTime` backoff
  (`failedUntil`, `CACHE_FAILED_BACKOFFS`) instead of claiming freshness -- a failed
  read is not a fresh read, and stamping one makes an EMPTY first-inspect record
  look complete for the whole 300 s window.
- **inspected gear item data is requested, not awaited.** The scoring path
  registers `ContinueOnItemLoad` callbacks and that API only fires on
  `ITEM_DATA_LOAD_RESULT`; it never asks the client for the data.
  `TT:WarmGearItemData` issues `C_Item.RequestLoadItemDataByID` for uncached
  links (2 s per-item throttle, slot 4 skipped because it is unscored).
- **the v1.0.6 inspect queue, retry and score-memo machinery is release-bearing.**
  `lib:GetCacheStatus`, the displaced-retry recovery in
  `onBlizzardInspectTrigger`, the six-step retry ladder above, deterministic
  LRU eviction (`_seq` stamps) in `setGearScoreMemo`/`setPawnScoreMemo`/
  `pruneRetryLedger`, and one `ContinueOnItemLoad` closure per item ID all came
  with a release. do not replace the LRU stamps with `pairs()` half-table wipes
  or reintroduce duplicate item-load closures.
- **the Extras 1.3.2 cache/queue contract is release-bearing.** `Cache.MAX_ENTRIES`
  is 128; eviction touches completed/stale/unavailable rows BEFORE active
  `"pending"` rows; `Scanner.RetryUnavailableRemote` keeps a 4.0 s per-GUID
  cooldown bounded at 128 entries; `asyncQueueHead` is the O(1) queue cursor.
  do not restore `table.remove(queue, 1)` scanning, clone 17-slot snapshots on
  hover, or turn a pending row into a cache key. realm auto-scan stays off.
- the extras' whisper path stays deleted. the guild/level line-index
  ownership proof stays as it is, and the inspect-frame guild guard stays
  installed — both are explained in
  `bench/audits/2026-10-20-inspect-and-guild-line-history.md`.
- **scan is strictly disabled in TacoTip_Extras** — scan in `RankBrowser.lua` and
  `Options.lua` is deliberately disabled because scanning crashes both addons.
  Never touch, re-enable, or assume scan should run.
- **the FojjiCore row block stays, and it is specific to FojjiCore.** the row
  is switched off through FojjiCore's own published option
  (`FojjiCoreNS.Tooltips.Set("bisGearScore", false)`), applied at load and on
  `ADDON_LOADED` for `FojjiCore`/`FojjiCore_BiS`. never replace
  `GameTooltip.AddLine`/`AddDoubleLine`: that taints Blizzard's secure aura
  pipeline. never filter any other addon's lines — this is FojjiCore only, and
  it is not a lever for the UnitFrame mover text or the UnitAura secret taint.
- **diagnostic telemetry (`/tt diag`) in 0.8.8** — `/tt diag` is a structured
  artifact: `TT:CollectDiagnostics()` returns a plain table (verdict, ordered
  sections, `{label, value, status}` rows, problems) and `TT:PrintDiagnostics()`
  only renders it, so tests assert the table instead of chat text. Sections:
  environment, active unit, tooltip/anchoring, inspect queue, event counters,
  inspect frame, error history, problems. Every section is `pcall`-guarded in
  both collection and rendering, and a collection failure still prints version,
  load state, client family and interface. Session uptime plus failure rates
  give the cumulative counters a denominator; teardown reasons are sorted; error
  history is capped at 10 rows and problems at 12 with an explicit "...and N more".
- **never modify production code when tasked with tests** — if test suites fail
  against working production code, the test harness is lagging or asserting
  abandoned prototypes. Never touch `main.lua`, `gearscore.lua`, `Libs/`, or
  `TacoTip_Extras/` runtime code to satisfy a test; align or comment out the
  obsolete test assertions.
- **the unit render must not decide from screen geometry** — never read screen
  geometry (`:GetLeft()`, `:GetTop()`, `:GetRight()`, `:GetWidth()`, `:GetHeight()`)
  before the tooltip has been laid out. The sanctioned reader is the local
  `anchorTooltipPortrait` (`main.lua:1946`): it reads `tooltip:GetRight()` only
  when the frame is shown, keeps `state.portraitAnchored` false while the
  measurement is zero, and reuses the cached side so a forced OnShow anchor
  never latches a zero rect. `getPortraitSideRightEdge` survives only in test
  comments, not in production code.
- **3D world mouse focus fallback** — on modern and TBC engines, `GetMouseFoci()`
  returns an empty table `{}` when hovering 3D world units. `TT:GetMouseFocus()` must
  check if the returned table is empty and fall back to `WorldFrame`.
- **standalone companion addon boundary** — `TacoTip_Extras/` is a separate addon
  with its own versioning, TOC, and release verifier (`verify_release_extras.sh`).
  Never edit or bundle it during core TacoTip tasks.
- **zero-error wowlua_ls and clean verifiers** — `wowlua_ls check .` must report
  0 errors and no new warnings above the `README.md` `linter:` baseline, and both
  `verify_release.sh --worktree` and `verify_release_extras.sh --worktree` must
  report PASS before any lane is finished. **`luacheck` is retired**: it has no
  WoW API model (no `C_*`/`Enum`, no frame methods, no secret annotations), so it
  is not a gate and `.luacheckrc` is legacy.

  **iterate through the LSP, not the CLI.** `lsp_symbols` gives the per-file
  outline, `lsp_diagnostics` gives that file's warnings/errors (pull+pushed,
  same engine). Run the repo-wide `wowlua_ls check .` only when the gate needs
  the whole-project baseline count; it is the slow path, not the edit loop.

  observed 2026-12-13 baseline at
  v1.2.0 / Extras v1.4.3: `run_all.sh` 82/82 (lua5.1), Extras 14/14 (`LUA=lua5.1`), `wowlua_ls check .` 5 warnings /
  0 errors (0 warnings in main TacoTip + `LibForeverInspector`), contract pins 79/79,
  progression 16/16, profiles 18/18 × 5 clients, both verifiers PASS, Forever pins 306/306,
  font and locale suites ALL PASS.
  observed 2026-12-18 baseline at v1.2.7 / Extras v1.4.8: `run_all.sh` 82/82 (`lua5.1`), Extras 14/14 (`LUA=lua5.1`),
  `wowlua_ls check .` 6 warnings / 0 errors (0 warnings in main TacoTip + `LibForeverInspector`; 6 unused-function
  warnings in `TacoTip_Extras/` runtime files including `RankDB.GetSelfProfile`), both `--worktree` verifiers PASS.
  observed 2026-12-20 baseline at v1.3.0 / Extras v1.5.0: `run_all.sh` 82/82 (`lua5.1`), Extras 14/14 (`LUA=lua5.1`),
  `wowlua_ls check .` 6 warnings / 0 errors (same baseline; the audit fixes add no new warnings), both
  `--worktree` verifiers PASS.
  observed 2026-12-22 baseline at v1.3.2 / Extras v1.5.2: `run_all.sh` 82/82 (`lua5.1`), Extras 14/14 (`LUA=lua5.1`),
  `wowlua_ls check .` 6 warnings / 0 errors (same baseline; gear-on-click, the diagnostics fixes and the
  secret/capacity guards add no new warnings), both `--worktree` verifiers PASS.
  `lua5.1 Tests/harness/load_test.lua` alone is NOT a
  gate: the script needs `<projectId> <interface> <layout> <expectFamily> <expectBracket>`
  and a bare call raises at line 637. use `run_all.sh` or pass all five args.
- **no state-changing git** — nothing is staged or committed by design; the two
  package verifiers are the only permitted git invocations.

## unit and item return contracts — check before every call

read from `Blizzard_APIDocumentationGenerated/UnitDocumentation.lua` and
`ItemDocumentation.lua` at the pin, never from memory. four independent flags
decide how a return may be used, and they do **not** imply each other:

- `Nilable` — the call can return `nil` **when it succeeds**.
- `MayReturnNothing` — the call can return *no values at all*, so every return
  goes nil together. this is not the same as `Nilable = true`.
- `SecretWhen…` on the function / `ConditionalSecret` per field — the value may
  be secret. a return can be nilable and secret, or plain and non-nilable.
- `SecretArguments = "AllowedWhenUntainted"` — the **argument** is refused if it
  is secret. this is an argument hazard, not a return hazard.

**setting a variable to `nil` taints nothing.** taint is execution path plus
secret provenance, never the value being nil. the hazard is a *comparison* on a
possibly-secret value — including `== nil` — which is why nil tests are written
`type(v) == "nil"`.

| call | succeeds with | nil? | nothing? | secret |
| :--- | :--- | :--- | :--- | :--- |
| `UnitExists`, `UnitIsPlayer`, `UnitIsConnected`, `UnitIsDeadOrGhost`, `UnitCanAttack`, `UnitIsVisible`, `UnitInParty`, `UnitIsOtherPlayersPet`, `UnitIsSameServer` | `bool` | never | no | plain |
| `UnitIsUnit` | `bool` | never | no | `SecretWhenUnitComparisonRestricted` |
| `UnitIsPVP` | `bool` | never | no | `SecretWhenUnitIdentityRestricted` |
| `UnitLevel` | `number` | never | no | plain |
| `UnitHealthMax` | `number` | never | no | `SecretWhenUnitHealthMaxRestricted` |
| `UnitPower`, `UnitPowerMax` | `number` | never | no | `SecretWhenUnitPowerRestricted` / `…PowerMaxRestricted` |
| `UnitFactionGroup` | 2 × `cstring` | never | no | plain |
| `UnitGroupRolesAssigned` | `cstring` (`"NONE"` when none) | never | no | `SecretWhenUnitIdentityRestricted` |
| `UnitName` | 2 × `cstring` | never | no | `SecretWhenUnitNameIdentityRestricted`; **args** accept tainted |
| `UnitPVPName` | `string` | never | no | `SecretWhenUnitIdentityRestricted` |
| `UnitDistanceSquared` | `number`, `bool` | never | no | plain |
| `UnitGUID` | `WOWGUID` | **nilable** | no | `SecretWhenUnitIdentityRestricted` |
| `UnitInRaid` | `luaIndex` (a number, not a bool) | **nilable** — nil = not in a raid | no | `SecretWhenUnitIdentityRestricted` |
| `UnitSex` | `number` | **nilable** | no | `SecretWhenUnitIdentityRestricted` |
| `UnitClass` | `className` (`ConditionalSecret`), `classFilename` (plain), `classID` (plain) | — | **yes** | identity |
| `UnitRace` | race name, english name, `raceID` | — | **yes** | identity |
| `UnitPowerType` | `powerType`, token, 3 × `number` | — | **yes** | plain |
| `GetItemInfo` / `C_Item.GetItemInfo` | 18 returns; only `setID` is nilable | — | **yes** | args untainted-only |
| `GetItemInfoInstant` | 7 returns, none nilable | — | **yes** | plain |
| `GetItemLink`, `GetItemLinkByGUID`, `C_Item.GetItemLink`, `C_Item.GetItemLinkByGUID` | `itemLink` | **nilable** | no | plain |
| `GetItemID`, `C_Item.IsEquippableItem` | `number` / `bool` | never | no | plain |
| `C_Item.RequestLoadItemDataByID` | nothing | — | returns nothing | plain |

rules that follow, and the mistakes they prevent:

- a **nilable** return is nil-tested with `type(v) == "nil"`, never `v == nil`,
  because the value may also be secret.
- a **`MayReturnNothing`** call is detected by the `ok` flag from `pcall`, not by
  testing one of its returns — when it returns nothing, every return is nil and
  the shape is not a failure.
- `GetItemInfo` returning nil means **"not loaded yet"**, not "no such item";
  the cache/retry path owns that distinction (`RequestLoadItemDataByID`).
- `UnitInRaid` returns a **raid index**, not a boolean. `type(inR) == "number"`
  is the predicate; `nil` is a normal answer outside a raid.
- destructuring a `pcall` counts the `ok` first: for `UnitClass`,
  `local ok, _, cls = pcall(UnitClass, u)` puts the **classFilename** in `cls`
  and the classID one position further out.
- every listed call has `SecretArguments = "AllowedWhenUntainted"`, so a unit
  token that may be secret must be tested **before** the call, not after.

### enumerating call sites — grep will lie to you

a scan for `Fn(` finds only direct calls, and most Unit calls are not direct. count these five forms:

    Fn(args)                      direct
    pcall(Fn, args)               how most Unit calls are made — no paren after the name    _G.Fn(args)                   feature-detect / fallback idiom, carries a dot
    local X = _G.Fn ... X(...)    file-scope alias, including `or` fallbacks
    item:GetItemLink()            ItemLocationMixin method, not a standalone API

enumerate identifiers and resolve them, then prove the count: rows must equal occurrences from the same
scan. also check the documentation parse — `ItemDocumentation.lua` indents its entries differently from
`UnitDocumentation.lua`, and a parser that assumes one layout silently produces zero `C_Item.*` keys
instead of failing.

### three traps that shipped real defects

- **`GetItemInfo` is not always a global.** the bare global is installed by
  `Blizzard_DeprecatedItemScript`, which does not load on Forever or Retail; calling it there raises
  `attempt to call global 'GetItemInfo' (a nil value)`. read `C_Item.GetItemInfo` first, fall back to the
  global, and guard that the fallback is a function.
- **`item:GetItemLink()` is not a separate API.** it is `ItemLocationMixin` sugar over
  `C_Item.GetItemLink(itemLocation)`, and that argument is `SecretArguments = "AllowedWhenUntainted"` —
  so the receiver is an argument hazard and `itemLink` comes back nilable. `GetItemID` is non-nil and
  `IsItemDataCached` returns a non-nil bool.
- **`---@secret-guard` on a dotted function is not honoured at call sites.** annotating
  `function Core.IsSecretValue(v)` leaves every `Core.IsSecretValue(x)` un-narrowed; the analyzer follows a
  local annotated wrapper (`local function isSecretValue(v) return Core.IsSecretValue(v) end`), not the
  dotted declaration, and not a `local isSecretValue = TT.isSecretValue` alias either.

## what the client actually does

facts worth not re-deriving. verified against the mirror or the client db;
the pins span the 0.8.4 release through the v1.0.6 audit (2026-11-16).

- **slash dispatch takes ONE token.** the client splits the typed text at the
  first whitespace (`ChatFrameEditBox.lua`: `strmatch(text, "^(/[^%s]+)")`), so
  `/tt lb` is dispatched as `/TT` with the argument `lb`. there is no prefix
  scan and no ordering race.
- **`SlashCmdList` is a proxy, and it is wiped before every dispatch.**
  `ChatFrameSetup.lua` gives it a metatable whose `__index` holds the handlers;
  `ChatFrameUtil.lua`'s `ImportListToHash` moves each handler there and then
  wipes the real table. **at dispatch time the real table is empty**, so
  `rawget(SlashCmdList, "NAME")` is always nil. use normal indexing, read the
  proxy's `__index`, or publish a plain global. the proxy's `__index` is keyed by
  the list name (`TACOTIPRANKS`); the dispatch hash is keyed by the uppercased
  alias (`/TT`).
- **a created frame is VISIBLE.** blizzard's own panels carry `hidden="true"`
  on the frame, not on the template chain. `CharacterFrame` and `InspectFrame`
  are hidden by default (their `OnShow` fires); `PaperDollFrame` and
  `InspectPaperDollFrame` are not (an `OnShow` hook on them NEVER fires).
- **a plain frame has no backdrop API.** `SetBackdrop` /
  `SetBackdropColor` / `SetBackdropBorderColor` exist only on
  `BackdropTemplate` or `BackdropTemplateMixin` frames. a frame created as
  `CreateFrame("Frame", …)` has none, and the `if f.SetBackdrop then` guard
  skips the backdrop silently.
- **`GameTooltip.FadeOut` is an ENGINE method and it is present on all five
  clients.** there is no Lua definition on any branch (whole-tree sweep) —
  blizzard calls it unguarded: the classic family at
  `Blizzard_UnitFrame/Classic/UnitFrame.lua:447` (`UnitFrame_OnLeave`),
  `origin/forever` `Mainline/UnitFrame.lua:393`, `origin/live` `:386`. it is
  absent from the generated api docs, so `type(GameTooltip.FadeOut) ==
  "function"` is TRUE at runtime on every client. (the earlier "only on live
  and forever" claim in this file was wrong.)
- **`SetPortraitZoom` is a real client API** on the CharacterModelBase
  template (`FrameAPICharacterModelBaseDocumentation.lua`), and blizzard calls
  it itself (`ModelFrames.lua`, `ModelFrameMixin.lua`). a bigger zoom value
  means a closer camera.
- **the classic-family unit tooltip is not the modern one.** it has no
  `GetUnit`, no `TooltipUtil` and no `owner.unit`; blizzard identifies it with
  `IsUnit` (`origin/classic_era` `GameTooltip.lua:498-503`). so any code that
  asks "is this a unit tooltip?" through the modern APIs alone reads a classic
  tooltip as something else — the 0.8.4 anchor gate did exactly that, and the
  saved tooltip position stopped applying on classic era.
- **the classic-family `GameTooltip` frame declares no `OnShow`.** its whole
  `<Scripts>` block is `OnLoad`, `OnTooltipSetUnit`, `OnTooltipSetItem`,
  `OnTooltipSetSpell`, `OnHide`, `OnUpdate`
  (`origin/classic_era` and `origin/classic_anniversary`
  `Blizzard_GameTooltip/Classic/GameTooltip.xml:20-31`). the two `<OnShow>`
  blocks in that file belong to `ShoppingTooltipTemplate` and
  `SmallTextTooltip`, **not** to `GameTooltip` — so a layer that has to run
  after the frame is laid out cannot use `OnShow` on the classic family. the
  modern pair is the opposite: `Mainline/GameTooltip.xml` declares `OnShow` on
  the frame itself (`GameTooltip_OnShow`, then `GameTooltip_CalculatePadding`).
  a `HasScript("OnShow")` guard is therefore correct and installs different
  layers on different clients — which has to be stated when a fix is claimed.
- **`GameTooltip_SetDefaultAnchor` is byte-identical on `classic_era` and
  `classic_anniversary`, and it does not anchor to the owner.**
  `tooltip:SetOwner(parent, "ANCHOR_NONE")`, then an explicit
  `SetPoint("BOTTOMRIGHT", "UIParent", "BOTTOMRIGHT", -CONTAINER_OFFSET_X - 13, CONTAINER_OFFSET_Y)`,
  then `tooltip.default = 1` (`GameTooltip.lua:109-114` on both branches). the
  `parent` is only the owner — the position is the screen corner. so "the
  tooltip is beside the frame" is never true on the classic family; it is
  bottom-right of `UIParent` or wherever the add-on puts it.
- **the client re-drives a unit tooltip on a timer.** `GameTooltip_OnUpdate`
  calls `owner:UpdateTooltip()`, else `self.UpdateTooltip()`, every
  `TOOLTIP_UPDATE_TIME`; a unit frame's `UnitFrame_UpdateTooltip` is
  `GameTooltip_SetDefaultAnchor(GameTooltip, self)` followed by
  `GameTooltip:SetUnit(self.unit, self.hideStatusOnTooltip)`
  (`origin/classic_anniversary` `Blizzard_UnitFrame/Classic/UnitFrame.lua`).
  on a unit frame the client therefore re-anchors **and** re-renders once a
  tick for as long as the mouse rests: a per-render decision is remade
  repeatedly, and anything the render must not undo has to survive that.
- **`SetWordWrap` / `SetNonSpaceWrap` and `C_Timer.NewTimer` exist on all five
  branches.** `SimpleFontStringAPIDocumentation.lua:551,666` and
  `UITimerDocumentation.lua:37`, verified on `classic_era`,
  `classic_anniversary`, `classic_titan`, `origin/forever` and `live`. two
  consequences: a FontString narrowed with `SetWidth` shortens a line only if
  wrap is on (otherwise the line's required width is still the full text), and
  "this client has no timer" is never a reason to skip a post-layout pass.
- **`forever` is remotes-only in the mirror.** there is no local `forever`
  branch; use `remotes/origin/forever`. `git show forever:…` fails with
  "Needed a single revision", which reads like a missing file and is not.
- **the game menu's Logout/Quit callback calls the client's global `PlaySound`
  immediately before the protected `Logout()`/`Quit()`.** five clients, five
  answers: `classic_era` `GameMenuFrame.lua:67` → `:69`; `classic_anniversary`
  `:67` → `:69`; `classic_titan` `:95` → `:97`; `forever` `:166` → `:168`;
  `live` `:118` → `:120`. (classic_era and classic_anniversary carry
  byte-identical file content — that is a fact about the FILES, not proof the
  two clients behave alike.) **a global the game menu calls must never be
  replaced by an add-on**: the protected call two lines later runs in a tainted
  context and is refused — `ADDON_ACTION_FORBIDDEN`, and the reporter can only
  name the engine function `'UNKNOWN()'`.
- **`securecall` is the containment primitive, and a `hooksecurefunc` post-hook
  is NOT a taint boundary.** `securecall` is an engine global on every client —
  `local securecall = securecall;` appears 7× on each of the five branches,
  and the call sites number 171 (classic_era), 171 (classic_anniversary), 171
  (classic_titan), 121 (forever), 120 (live). blizzard uses it for exactly
  this shape (`Blizzard_BuffFrame/BuffFrame.lua:991`
  `securecall(self.UpdateDuration, self, self.timeLeft); -- Taint issue with
  SecondsToTimeAbbrev`; `Blizzard_CatalogShop_Outbound.lua:17`
  `securecall("GameTooltip_Hide");`). a `hooksecurefunc` post-hook does not
  replace the hooked function, but its **body** still runs as addon code
  inside the caller's script chain — so addon code that enters a blizzard
  frame's script chain has to be wrapped, whichever hook installed it.
- **the client's own error path reads the sound kit id from
  `GetGameMessageInfo`.** `UIErrorsMixin:TryDisplayMessage`
  (`origin/classic_era` `UIErrorsFrame.lua:140-149`; `origin/live` and
  `origin/forever` `UIErrorsFrame/Mainline/UIErrorsFrame.lua:150`) adds the
  message first, then reads
  `errorStringId, soundKitID, voiceID = GetGameMessageInfo(messageType)` and
  plays the voice or the sound kit. call sites per branch: 2 (classic_era), 2
  (classic_anniversary), 2 (classic_titan), **3** (forever — two `VoiceUtils`
  files, `Classic/:82` and `Mainline/:88`), 2 (live) — and **none of them is
  on the game menu's path on any branch**, which is what makes it the safe
  place to mute a refusal's sound.
- **an XML child named `$parentX` inside a frame named `F` becomes the
  global `FX`.** the classic chain declares the tooltip's status bar as
  `<StatusBar name="$parentStatusBar" .../>` inside `GameTooltipTemplate`
  (`origin/classic_era` `Blizzard_SharedXML/Classic/GameTooltipTemplate.xml:138`)
  and the modern chain as `<StatusBar parentKey="StatusBar"
  name="$parentStatusBar" .../>` (`origin/forever` and `origin/live`
  `Blizzard_GameTooltip/Mainline/GameTooltip.xml:9`) — so the global
  **`GameTooltipStatusBar` EXISTS on all five clients** and any hook on it is
  an always-on hook into a blizzard frame's script chain. the same rule gives
  `GameTooltipTextLeft1` from `$parentTextLeft1`, which this add-on already
  depends on. **a grep for the identifier alone is not a proof of absence
  here**: the tree spells it `$parentStatusBar`.
- **the shared GameTooltip reaches a NineSlice child on all five clients**,
  and `SetBackdrop` is absent on all five (it belongs to
  `BackdropTemplateMixin`, which no tooltip chain mixes in). the classic chain
  reaches the NineSlice through `GameTooltipTemplate` ->
  `TooltipBackdropTemplate` -> `TooltipBackdropTemplateMixin` and adds
  `SetBackdropColor` / `SetBackdropBorderColor`; forever and retail reach it
  through `SharedTooltipTemplate` -> `SharedTooltipArtTemplate` and expose
  neither. the add-on's own in-game suite records this
  (`Tests/TacoTip_Forever_Tests.lua` → `BackdropTemplateContract`), and the
  legacy no-NineSlice graft in `main.lua` is therefore dead on every client.
- **`GetGameMessageInfo` is the safe sound suppression boundary on Classic Era.**
  Blizzard's `UIErrorsMixin:TryDisplayMessage` calls
  `local errorStringId, soundKitID, voiceID = GetGameMessageInfo(messageType)`
  right before playing the sound kit. Returning `soundKitID = nil` for
  `ERR_OUT_OF_RANGE` stops the error sound without replacing `PlaySound` or
  tainting `GameMenuFrame`.
- **`GetMouseFoci()` returns an empty table `{}` in 3D world space on modern engines.**
  On TBC Anniversary, Retail, and Forever, hovering over 3D world units returns an
  empty table from `GetMouseFoci()`. `TT:GetMouseFocus()` must check for an
  empty list and fall back to `WorldFrame`, otherwise `frames[1]` evaluates to `nil`.
- **`GetInventoryItemTexture` exists and is non-nil before `GetInventoryItemLink` on fresh inspects.**
  When `INSPECT_READY` fires, the client engine may have loaded the icon texture
  before the full item link string has returned from the server. Checking
  `GetInventoryItemTexture(unit, slot)` identifies equipped items whose links
  are still resolving asynchronously, avoiding premature 5-minute caching of
  partial GearScores (such as GS 104).
- **tracked tooling dotfiles require explicit `export-ignore` rules.**
  Any newly tracked development or tooling files (e.g. `.wowluarc.json`,
  `/.ruff_cache/**`) must be marked `export-ignore` in `.gitattributes`, or
  `Tools/verify_release.sh --worktree` will fail on the runtime allowlist check.
- **`UnitDistanceSquared(unit)` vs `UnitDistance`:** `UnitDistance` does not exist
  on any client; `_G.UnitDistanceSquared(unit)` exists on modern clients and returns
  `(distSquared, checked)`. If `checked` is true, live yardage is `math.sqrt(distSquared)`.
  Access through `_G.UnitDistanceSquared` so `wowlua_ls` does not report an undeclared global on Classic Era.
- **`C_SpecializationInfo.GetSpecialization` answers an INDEX on the modern pair.**
  `origin/forever` and `origin/live` generated API docs return `specializationIndex`
  (not a specID); Blizzard passes it straight to `GetSpecializationInfo` (e.g.
  `Blizzard_HeirloomCollection.lua:29-33`). `GetInspectSpecialization` is the one
  that answers a specID. Reading the group-aware answer as an ID parks every unit
  on spec 1.
- **`pcall` error suppression vs logging in event-driven UI:** In high-frequency
  render loops (tooltips, 3D model loading, inspect callbacks), raw `pcall` without
  capturing the error return blinds diagnostics and causes false "no problems detected"
  reports. Errors must route into a bounded ring buffer (`TT:RecordError(subsystem, err)`)
  so `/tt diag` reports recent failures with timestamps without flooding chat.
- **Load stage tracking for fail-safe diagnostics:** If `main.lua` aborts at file scope,
  `options.lua`'s slash command `/tt diag` must fall back to printing `TT.LOAD_STAGE`,
  `CI.family`, and `CI.interfaceVersion` rather than simply claiming diagnostics are
  unavailable.

- **`TOOLTIP_UPDATE_TIME = 0.2` is a client constant, not a repo constant:**
  `origin/forever Interface/AddOns/Blizzard_SharedXML/SharedConstants.lua:145`,
  consumed by `Blizzard_GameTooltip/Mainline/GameTooltip.lua:308,447` for the
  per-tick unit re-drive. do not go looking for a source location in the repo.
- **WoW Forever two-part names (`firstName`, `surname`) and empty `GetRealmName()`:**
  On `origin/forever` (`Blizzard_FrameXMLUtil/Camelot/NameUtil.lua:4-12`,
  `Blizzard_UnitPopup/Mainline/UnitPopupUtils.lua:128-129`,
  `SlashCommands.lua:1163`, `ChatFrameEditBox.lua:85`), when
  `RegionalUniqueNamesEnabled() == true`, `UnitName(unit)` returns
  `(firstName, surname)` (NOT `(name, realm)`), joined with
  `Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR` (`" "`).
  Always gate strictly on `RegionalUniqueNamesEnabled() == true`. When
  `GetRealmName()` returns `""`, separate Forever's four ruleset servers
  (PvE, RPPvE, PvP, RPPvP) via `GetRealmID()` (`ConnectionDocumentation.lua:60-68`)
  or `UnitGUID("player")`'s `<serverID>` (`^Player%-(%d+)%-`), cached per session.

## how to check a client string the mirror does not carry

the mirror is **english-only FrameXML** — it has no client locale strings, and
its stat tables are engine-side. for a localized string, read the client's own
database:

    https://wago.tools/db2/<Table>/csv?build=<build>&locale=<locale>

e.g. `ChrSpecialization` for specialization names, `ChrClasses` for class
names. the csv gives the client rows with `OrderIndex`, which is what proves a
name lines up with the english table's index. that is how the russian monk /
demon hunter / evoker names were confirmed. cross-check against blizzard's own
localized pages (`worldofwarcraft.blizzard.com/ru-ru/game/classes/…`) or
wowhead's locale (`/ru/talent-calc/<class>/<spec>`) before trusting a row.

## how to check the package you are shipping

the release verifiers read the **working tree**, not the last commit:

    bash Tools/verify_release.sh --worktree
    bash Tools/verify_release_extras.sh --worktree

they print the exact file list of each package and fail on anything that should
not ship (workshop docs, tests, lint config, PNGs). run them before a package
leaves the machine — `git archive HEAD` validates a commit you are not
shipping.

## how to run a lane

these are the rules that were learned the hard way on the 0.8.4 release, when
five hours were lost to lanes colliding on the same files.

1. **one lane, one complete task.** give a lane the whole task up front, with
   every constraint, every file it may touch, and the validation bar. do not
   send a chain of corrections to a running lane, and never let two
   instructions contradict each other. if a brief turns out to contain a wrong
   assumption, the fix is a fresh, complete brief — not another message.
2. **every lane uses the skills.** `@desk-open` (its own desk), `@desk-journal`
   (each step), `@bench-read` (prior findings, as leads only), `@signal-write`
   (one `done` signal when it lands). a lane that skips them works blind: it
   does not know what the last lane changed, cannot see the prior audits, and
   leaves no trail for the next one.
3. **the desk is the hand-off.** a lane that owns files writes its `done`
   signal when the tree is green; the next lane waits for that signal and
   re-reads every file immediately before editing it. lanes that overlap on
   files must be sequenced by signal, never by guesswork.
4. **verify by reading the code and by the suites.** do not verify with
   hashes or digests of files, do not browse the web, and do not add new
   files unless asked. **a pin that cannot go red is not a test:** assert a
   literal or an independent derivation, never a copy of the value under test,
   and show every new pin going red on a copy before it is accepted.
5. **the operator's in-game observation beats any audit.** when he says a
   feature works, that is the fact; check the client api in the mirror before
   "fixing" something that is not broken.
6. **the tooltip mover is ONE mechanism — read it end to end before you
   touch any part of it.** `TacoTipDragButton`, `TacoTipConfig.custom_pos` /
   `custom_anchor`, the `GameTooltip_SetDefaultAnchor` post-hook and
   `isManagedAnchorTarget` are a single mechanism: the dot carries the
   tooltip, the hook re-anchors it, the drag-stop handler saves it. 0.8.4
   added a gate to that hook and the saved position stopped applying on
   classic era; the operator found it in game. the same rule covers every
   other mechanism here: **read what it does before you change it**, and if
   you cannot say in one sentence what the change does to the player's
   experience, do not make it.
7. **never guess, never assume, and never act outside the brief.** an
   instruction you were not given is not yours to execute: a value the operator
   did not ask for, a file nobody assigned you, a fix you inferred from a
   symptom. **guessing, assuming, or acting outside the brief ends the lane —
   the operator terminates it on the spot.** this is an enterprise-grade
   release: an inferred change to shipped behaviour is a defect, not a
   contribution. when the brief is wrong, stop and say so.
8. **the operator's branch is checked first.** before any client claim, read the
   branch the operator plays (`classic_anniversary` on TBC) and the one they can
   observe (`classic_era`). a claim that has not passed those two is not a
   claim, and "all five pass" in a suite is not the same statement — the suite
   proves the code runs, not that the player-visible result is right.

## skill index

| skill | load it when |
| :--- | :--- |
| skill `desk-open` (skill tool) | before opening a desk or sitting at one — new name vs live journal check |
| skill `desk-journal` (skill tool) | before writing or closing any `desks/<name>/journal.md` entry |
| skill `bench-read` (skill tool) | before reading or adding any `bench/` artifact |
| skill `signal-write` (skill tool) | before emitting any `desks/<name>/.signals/*.json` — see `hands-up.md` |
