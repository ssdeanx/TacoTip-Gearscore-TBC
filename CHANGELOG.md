# Changelog — TacoTip

All notable changes to TacoTip are documented in this file.

Test counts quoted inside an entry are that entry's gate state on its own date. Current tree gates are tracked in `README.md` (`run_all.sh` 82/82 on lua5.1, TacoTip Extras 14/14 with `LUA=lua5.1`, `wowlua_ls check .` 0 errors / 29 `unused-function` warnings — 0 non-`unused-function` warnings, 98.2% type coverage).

| Version | Date | Summary |
| :--- | :--- | :--- |
| `1.4.3` | `2026-12-31` | **Inspect Pipeline Hardening, `syncdb.lua` Optimization &amp; Cross-Client PTR Reliability (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `gearscore.lua`, `pawn.lua`, `diagnostics.lua`, `dashboard.lua`, `syncdb.lua`, `TacoTip.toc`, `options.lua`, `Tests/harness/*`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`).** Eliminated cross-unit inspect buffer contamination (`INSPECT_READY` unconditionally updates `lastInspectGUID`, `ClearInspectPlayer` hook clears `lastInspectGUID` + `inspectBufferHoldUntil`, manual `InspectFrame_Show` / `PlayerSpellsFrame:IsInspecting()` isolation, 120s `inspectOutOfRange` TTL when `dist == nil`, shirt slot 4 excluded from `stagedCount`, cached `"player"` `ItemMixin` per slot, reused talent-icon query table, `isSecretValue` guards on `GetActiveSpecGroup`/`HasValidInspectData`/`GetNumSpecGroups`/`IsItemDataCachedByID`/`GetSpecializationName`), and fixed Retail `GetSpecialization()` index handling in `getModernSpecData`; added `TT.safeIsUnitTooltip` + `TT.canSafelyRefreshTooltip` (`infoList[1..#infoList]`, `pairs(getterArgs)`, `GetLoot*`/`GetUnitAura*` block) and `safeCall` wrappers on `TooltipDataProcessor` / `GameTooltip_SetDefaultAnchor` in `main.lua`, plus `C_Secrets.CanCompareUnitTokens` in `TT.safeUnitIsUnit`, `TT.setGearScoreMemo` secret-nil guard, `guardBlizzardInspectGuildFrame` on Retail+Forever, `PLAYER_SPECIALIZATION_CHANGED` registration, and zero-closure `applyLineFont`/`isForeverLootTooltip`; optimized `syncdb.lua` (`167/200` Lua 5.1 local slots via `CFG`, `O(1)` `removeSyncName` eviction, `channel.topCache`, `LE_PARTY_CATEGORY_INSTANCE` `groupChatType`, `ChannelFrame.ChannelList:Update` taint-safe post-hook, `StoreGear` partial `mergeGearExtraRun`, `isFutureSchema` yield, `DrainIntoExtras` copy+cleanup, `CHANNEL` probe/deadlock fixes, `PLAYER_EQUIPMENT_CHANGED` debounce, and `isOwnSender` `senderGUID` fast-false); and hardened `gearscore.lua`/`pawn.lua`/`diagnostics.lua`/`dashboard.lua`. Ships alongside **TacoTip Extras v1.6.1**. |
| `1.4.2` | `2026-12-30` | **SyncDB Gear Persistence, Arena Gating, Full SyncDB/Gear Diagnostics, Guild Roster Extras Fallback, Updated `wowlua_ls` Zero-Error Sweep &amp; Cross-Client PTR Hardening (`syncdb.lua`, `main.lua`, `options.lua`, `dashboard.lua`, `diagnostics.lua`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`).** Extended `syncdb.lua` (`TT.SyncDB`) with bounded `2,500`-player per-realm gear persistence (`GEAR_SLOTS`, `ParseGearIDs`, `StoreGear`, `GetGear`, `BuildGearFromItems`, `RecordScore` item/self capture), chunk-packed `gearPacked` SavedVariables serialization (`PackForSave` / `UnpackOnLoad` with downgrade-safe unknown-version preservation, Forever `DefaultRealm` migration, and `PruneAllRealms` 7-day/cap pruning), `G;`/`D;` wire sync + `SyncDB.RequestGear`, `DrainIntoExtras` gear transfer (`TacoTipSyncDBDrainIntoExtras`), client-accurate `arena` gating (`SyncDB.ClientHasArena()` omits arena persistence on WoW Forever and Classic Era while keeping the 13-field `R;2` wire identical), and enterprise zero-sink diagnostics (`SyncDB.GetDiagnostics()`, `TT:RecordError("syncdb:" .. sub, msg)`) surfaced in `diagnostics.lua` (`/tt diag`: `syncDB transport`, `ranks`, `gear`, `persistence`, `errors`, plus `collectProblems` surfacing while keeping the 14-section `0.8.8` contract); wired `dashboard.lua` `dashHydrateGuidScore` / Guild Roster to fall back to `TacoTipExtrasRankDB.FindRecordByName` and `TT.SyncDB.FindRecordByName` when Guild sync has not supplied a score; resolved all `79` errors and `5` non-`unused-function` warnings surfaced by updated `wowlua_ls` (`TacoTipOptionsDropdown`/`Slider`/`ColorSwatchFrame` non-optional methods, `dashboard.lua` `TacoTipDash*` subclasses &amp; `legacyBuff` discard types, zero suppressions); and added `TT.CanMutateTooltipLayout` (`IsForbidden` / `IsProtected` + `InCombatLockdown` + `pcall`) around `ClearPadding`/`SetPadding`/`SetMinimumWidth` in `main.lua` for Retail `12.2.0` PTR `IsProtectedFunction` forward compatibility. Ships alongside **TacoTip Extras v1.6.0**. |
| `1.4.1` | `2026-12-30` | **Core 10,000-Player `syncdb.lua` (`R;2` Sync + Extras Handoff), Packed `TacoTipExtrasDB` Diagnostics Support &amp; Companion Extras v1.5.9 (`syncdb.lua`, `main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `profiles.lua`, `TacoTip.toc`, `Tests/harness/*`, `README.md`, `CHANGELOG.md`).** Added `syncdb.lua` (`TT.SyncDB`): a 10,000-player per-realm chunk-packed database (`TacoTipConfig.syncDB`, 200-row chunks, 7-day retention) with `TACO_GS_SYNC` (`R;2`) peer sync across all five client families (WoW Forever two-name/sharded-realm + Classic/TBC/Titanforge/Retail), 40×-scale hear-and-suppress anti-flooding, Frame-1 tooltip &amp; Guild dashboard hydration, and automatic drain/yield (`TacoTipSyncDBDrainIntoExtras`) when `TacoTip_Extras` is loaded; updated `diagnostics.lua` `TacoTipExtrasDB` row counting for `ranksPacked`/`gearPacked` plus a `syncDB` status row. Ships alongside **TacoTip Extras v1.5.9** (chunk-packed SavedVariables persistence fixing Lua 5.1 `constant table overflow` on 65k–100k+ player realms, retired unused `dishonorableKills`/`lastWeekStanding`/`pvpFlagged`/`achievements` fields, and `RankDB` hot-path optimizations). PR review fixes: Dashboard live GearScore now beats stored fallbacks (`dashHydrateGuidScore`), SyncDB truncates at UTF-8 boundaries, delayed query replies recheck the response interval, unrecognized core packed payloads are preserved across pack/drain, and the drain pin verifies transferred rows. |
| `1.4.0` | `2026-12-29` | **Dashboard Changelog Tab, Tooltip Strata Setting (`tooltip_strata`), Forever Unit-Identity Secret Guards, Hover Trace Hardening &amp; One-Time Quiet Progression Migration (`main.lua`, `options.lua`, `dashboard.lua`, `TacoTip.toc`, `Tests/harness/forever_tooltip_test.lua`, `Tests/harness/settings_test.lua`, `Tests/harness/options_test.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`).** Replaced the automatic What's New login/update popup with an embedded **Changelog** tab at the bottom of the Dashboard sidebar (`/tt changelog` and footer button); added a **Tooltip Strata** setting (`tooltip_strata`, defaulting to `"TOOLTIP"` at frame level `999`) in Dashboard Positioning and Blizzard Settings with `TT:ApplyTooltipStrata` (`main.lua`) guarding forbidden, combat-protected, and Forever loot tooltips so tooltips stay above raised action bars when dragging spells; added `C_Secrets.ShouldUnitIdentityBeSecret`, `primaryInfo.tooltipData.guid`, and `lines[i].unitToken` guards in `refreshUnitTooltip` (`main.lua`) so restricted units/maps never trigger `GameTooltip_UnitColor` → `UnitPlayerControlled` secret-argument taint errors during `RefreshData()`; wrapped `owner:GetName()` in `TT:SampleUnresolvedUnit` (`main.lua`) with `pcall` + `isSecretValue` to prevent `Blizzard_SpellBookItem:GetName()` nil-index errors; and added a one-time `ADDON_LOADED` upgrade migration (`progression_quiet_migrated`) so pre-`1.4.0` SavedVariables also receive `progression_chat = false` and `progression_sound = false` once on upgrade while preserving future opt-ins. (`TacoTip_Extras` remains at `v1.5.8`.) |
| `1.3.9` | `2026-12-28` | **Bundled `Media/Fonts/` for Non-Latin Frames (`koKR`/`ruRU`/`zhCN`/`zhTW`), Dashboard Home Sound Toggle, What's New Disable Button, High-Water `peakLevel` Progression Alerts &amp; Aura-Tooltip `RefreshData` Taint Fix (`Locale/koKR.lua`, `Locale/ruRU.lua`, `Locale/zhCN.lua`, `Locale/zhTW.lua`, `main.lua`, `dashboard.lua`, `options.lua`, `progression.lua`, `Tests/harness/locale_test.lua`, `Tests/harness/options_test.lua`, `Tests/harness/progression_test.lua`, `Tests/harness/forever_tooltip_test.lua`, `README.md`, `CHANGELOG.md`, `MEMORY.md`).** Updated all eight `CHARACTER_FRAME_*_FONT` and `INSPECT_FRAME_*_FONT` entries across `koKR` (`NanumGothic-Regular.ttf`), `ruRU` (`NotoSans-Regular.ttf`), and `zhCN`/`zhTW` (`WenQuanYiMicroHei.ttf`) to use TacoTip's bundled `Media/Fonts/` directly; added an **Addon Sound Effects** toggle on the Dashboard General home page (synced with `progression_sound`); replaced the What's New popup footer toggle with a **Disable What's New** / **Enable What's New** button; tracked `peakLevel` in `progression.lua` so temporary gear swaps (e.g. mount/Carrot) never re-trigger `LEVEL UP!` spam; set `progression_chat = false` and `progression_sound = false` by default; and guarded `refreshUnitTooltip` (`main.lua`) so `GetPrimaryTooltipInfo().getterName` must be `"GetUnit"` or `"GetWorldCursor"` (never aura/buff getters like `"GetUnitAuraByAuraInstanceID"`). (`TacoTip_Extras` remains at `v1.5.8`.) |
| `1.3.8` | `2026-12-28` | **98.9% Static Type Coverage, Zero First-Party LuaLS Warnings &amp; Companion Extras v1.5.8 (`main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `profiles.lua`, `progression.lua`, `gearscore.lua`, `textures.lua`, `Locale/enUS.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`).** Pushed `wowlua_ls` workspace type coverage from `98.3%` to `98.9%` (`69 → 70` classes, `2,354/2,909` annotated functions, `1,032` hidden hints, all `13` `always falsy` `nil` hints resolved, `0` `unknown-param-type`/`inject-field`/`incomplete-signature-doc` hints, `0` errors, `0` non-`unused-function` warnings, `28` `unused-function` warnings, `0` runtime `lua-language-server` warnings in first-party shipped files) while preserving all cross-client guards across Classic Era (`11509`), TBC Anniversary (`20506`), Titanforge (`38002`), WoW Forever (`16001`/`16002`), and Retail (`120105`/`120107`) and keeping `main.lua` / `LibForeverInspector.lua` within Lua 5.1's 200-local ceiling. Ships alongside **TacoTip Extras v1.5.8** (interactive hoverable Gear Inspector with itemID-first resolution, Shift-click linking, live async item loading, Sync Gear button, broader Scanner gear persistence, and RankDB peer gear sync fallback). |
| `1.3.7` | `2026-12-26` | **PR #20 Inspect-Error &amp; Single-Pass Tooltip Refresh Fixes, Diagnostic-Disable Removal &amp; 98.3% Type Precision (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `textures.lua`, `README.md`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `Tests/harness/contract_pins_test.lua`, `AGENTS.md`, `workshop.md`, `hands-up.md`).** Fixed PR #20 review findings: `LibForeverInspector.lua` `inspectErrorSink` preserves `nil` when the 5th `AddMessage` argument is omitted and requires `type(messageType) == "number"` before entering the inspect-refusal suppression branch; `main.lua` `refreshUnitTooltip` returns `nil` immediately after `GameTooltip:UpdateTooltip()` instead of falling through to `RefreshData()`/`SetUnit()` and double-refreshing; and `README.md` clarifies account-wide `SavedVariables` scope and the `Ctrl+C` step for `/tt report`. Removed the last `---@diagnostic disable: redundant-parameter` directive in `LibForeverInspector.lua` with zero resulting warnings, and knocked down `wowlua_ls` `inject-field`/`unknown-param-type`/`unknown-return-type` hints (`98.1% → 98.3%` workspace type coverage, `2,303/2,854 → 2,319/2,872` annotated functions, `1,236 → 1,202` hidden hints, `0` errors, `0` non-`unused-function` warnings, `0` runtime `lua-language-server` warnings in first-party shipped files). Ships alongside **TacoTip Extras v1.5.7**. |
| `1.3.6` | `2026-12-26` | **Power-Bar Event Fix, 98.1% Static Type Coverage, Zero Runtime LuaLS Warnings &amp; Surfaced Nil/Type Guards (`main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `profiles.lua`, `progression.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`, `Locale/enUS.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`).** Landed `TacoTipPowerBar` `OnEvent` unit payload index fix (`f6776ba`, `select(2, ...)`), raised `wowlua_ls` workspace type coverage from `90.1%` to `98.1%` (`55 → 69` classes, `2,207/2,769 → 2,303/2,854` annotated functions, `2,834 → 1,236` hidden hints, `88 → 0` `incomplete-signature-doc` hints, `0` errors, `0` non-`unused-function` warnings, `28` `unused-function` warnings) and reached `0` runtime `lua-language-server` (`Lua Diagnostics.`) warnings in first-party shipped files (warnings remain only in `Tests/` harnesses and untouched vendored `Libs/`). Added cross-file `TacoTipNamespace`, `TacoTipRGBColor`, `TacoTipProgressionSnapshot`, and `LibForeverInspectorQueueItem` contracts; initialized `TT = { ev = {} }` at all bootstrap sites; fixed surfaced guards (`main.lua` `avg_ilvl` nil concatenation, `SetTextColor` channel narrowing, `RequestItemDataThrottled`/`GetItemQualityBorderColor` nil narrowing, `unresolvedSamples` cast, `GetMouseFocus` `WorldFrame` cast, `seqMap` fallback, `recentCache` timestamp narrowing; `diagnostics.lua` `TT.ev` guard; `profiles.lua` `PreviewProfileImport`/`UndoProfileImport` narrowing; `dashboard.lua` `updateDashboardSyncProgress` nil check &amp; `shaman_blue ~= false` boolean coercion; `LibForeverInspector.lua` `Detours` nil/closure narrowing, `noteInspectTimeout` nil guard, `activeSpecID` narrowing, `requestNotifyInspect` string error return). Verified all touched Blizzard APIs against `origin/classic_anniversary` and `origin/forever` in the local `/home/sam/wow-ui-source` checkout (2026-12-26 review). Ships alongside **TacoTip Extras v1.5.6**. |
| `1.3.5` | `2026-12-25` | **90.1% Static Type Coverage, Cross-File Contracts &amp; Surfaced Nil/Secret Guards (`dashboard.lua`, `main.lua`, `options.lua`, `diagnostics.lua`, `progression.lua`, `profiles.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`).** Raised `wowlua_ls` workspace type coverage from `76.7%` to `90.1%` (`38 → 55` classes, `2,034 → 2,207` annotated functions out of `2,769`, `5,507 → 2,834` hidden hints, 0 errors / 0 main-addon warnings, 0 `lua-language-server` diagnostics on core UI/runtime files) by defining cross-file `TacoTipConfig`, `TacoTipDashUI`, `TacoTipMediaPickerFrame`, `TacoTipOptionsDropdown`, `TacoTipOptionsSlider`, `TacoTipGearScore`, `TacoTipPowerBar`, `TacoTipPortraitModel`/`TacoTipPortraitTexture`, and `TacoTipStatHoverFrame` classes, typing `rawget`/collection/callback boundaries, and widening tooltip font helpers to `(FontString | Region)?` (resolving LuaLS `param-type-mismatch` at `main.lua:7307`). Fixed surfaced nil/secret/index guards (`SaveRecentInspectEntry` empty/nil GUID guard, `TacoTipPowerBar.Update` guard, `pvpToken` local secret-comparison isolation, `applyPortrait3DUnit`/`onTooltipSetUnit`/`itemToolTipHook` nil/data guards, `retryLedgerDue`/`noteRetryLedger`/`setGearScoreMemo`/`setPawnScoreMemo`/`refreshUnitTooltip`/`applyFriendsTooltipLineFont` nil checks, `renderRelease` index narrowing, `diagRow`/`queueItemLoad`/`matchesPlayerEquippedSnapshot`/`ttFilterFontList` nil/type checks). Ships alongside **TacoTip Extras v1.5.5**. |
| `1.3.4` | `2026-12-24` | **Static Type Safety, `wowlua-ls` Annotation Pass &amp; Surfaced Nil/Method-Call Fixes (`LibForeverInspector.lua`, `main.lua`, `diagnostics.lua`, `dashboard.lua`, `options.lua`, `progression.lua`, `profiles.lua`, `pawn.lua`, `textures.lua`, `gearscore.lua`, `.wowluarc.json`).** Raised workspace `wowlua_ls` type coverage from `72.7%` to `76.8%` (`10 → 38` classes, `6,479 → 5,481` hidden hints, 0 errors / 0 main warnings) by typing `LibForeverInspector` (public + internal APIs, `@flavor-narrows` on `IsRetail`/`IsForever`/`IsClassic`/`IsTBC`) and core TacoTip state/domain classes. Fixed real defects surfaced by stricter typing: `CI:IsRetail()`/`CI:IsForever()`/`CI:IsUnknown()` method calls in `diagnostics.lua`, unguarded `self.def` in `dashboard.lua` trophy `OnLeave`, `cloneForeverTalents` secret/nil ordering and `isInspectCoolingDownImpl` nil narrowing in `LibForeverInspector`, and nil guards on `GetUnitData`/`GetForeverTalentData`/`What's New` cards. Ships alongside **TacoTip Extras v1.5.4**. |
| `1.3.3` | `2026-12-22` | **WoW Forever 1.60.2 PTR Interface `16002` & Town Load Optimizations (`TacoTip.toc`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `dashboard.lua`).** Added `16002` to `TacoTip.toc` alongside `16001` so the addon loads cleanly on the WoW Forever 1.60.2 PTR (the 1.60.2 API diff is only a predicate rename on `UnitFullName`/`UnitNameUnmodified`, unused here; retail PTR stays `120107`). Started the first proximity scan on `PLAYER_ENTERING_WORLD` instead of waiting for the 2s scan ticker. Deduplicated per-render guarded reads in `onTooltipSetUnit` (`safeUnitIsPlayer` once, the first `UnitClass` token, a per-render hostile-level colour memo). Ships alongside **TacoTip Extras v1.5.3**. |
| `1.3.2` | `2026-12-22` | **Enterprise Hardening, WoW Forever 16001/1.60.2 PTR Readiness, Lua 5.1 Budget & UI/Sync Polish (`LibForeverInspector.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`, `main.lua`, `diagnostics.lua`, `options.lua`, `dashboard.lua`, `progression.lua`, `profiles.lua`, `.gitattributes`).** Reclaimed `LibForeverInspector` local-variable budget while restoring its Forever talent aliases and suppressor/`CanInspect` rationale comments, migrated `tryScanPlate` to `C_NamePlate.GetNamePlates()` with `IsForbidden()`/`isSecretValue` guards, fixed live `"mouseover"` preemption in `doInspectInternal` (keeping Forever/Camelot and Retail spec/talent paths strictly separate), added `TT.GetFullUnitName` gated on `RegionalUniqueNamesEnabled()`, hardened secret-value tooltip/power-bar/JSON-diagnostic paths, fixed Progression 2H/Retail trophy checks and Dashboard raid role inference, limited in-game `What's New` to the newest five releases, and export-ignored `tt.tga` and unused font assets. Ships alongside **TacoTip Extras v1.5.2**. |
| `1.3.1` | `2026-12-20` | **Gear on Click, Accurate Diagnostics &amp; Safer Extras Scans (`diagnostics.lua`, `main.lua`, `Tests/harness/load_test.lua`).** Accepted `C_Item.GetItemStats` alongside bare `GetItemStats` in the socket capability probe, fixed the inverted unit-resolution-rate numerator/denominator (`resolved / all`), and counted inner gear rows per realm in the `TacoTipExtrasDB` diagnostic line. Companion **TacoTip Extras v1.5.1** shipped alongside with outbound `G;` gear queries, secret-safe item-load classification, and warm-seed capacity guards. |
| `1.3.0` | `2026-12-20` | **Deep-Audit Defect Fixes: Secret-Value Hazards, Dashboard Family Label, Negative Comma Formatting &amp; Extras Hot-Path Cost (`pawn.lua`, `options.lua`, `dashboard.lua`, `README.md`).** Fixed `pawn.lua` comparing `unitorguid == "player"` before any secrecy test; fixed the dashboard client-family label matching branch names (`classic_anniversary`/`classic_titan`) the inspector never emits (it emits `tbc`/`titanforge`), so TBC/Titanforge headers showed the raw token; fixed `dashFmtComma` mangling negative numbers (`-,123,456`). Companion TacoTip Extras `v1.5.0` ships alongside with the cache eviction order correction, the live `Cache.Count()` warm-seed guard, the dead `rankDB` peak-GS fallback repair, `Core`/`Scanner`/`Tooltips` secret-comparison fixes, the contained `RankSync` wire handler, and the `Options.Refresh` per-hover cost removed. |
| `1.2.9` | `2026-12-19` | **WoW Forever Regional Name Gate, `firstName-realm` Progression Migration, Dashboard Filtered KPI Optimization &amp; Extras CPU/Lag Fix (`dashboard.lua`, `progression.lua`, `Tests/harness/progression_test.lua`, `README.md`).** Kept `dashIsForeverRegionalNames()` strictly gated on `RegionalUniqueNamesEnabled() == true` (returning `false` when `false`, absent, or errored, while preserving surname joining across Raid Audit and Guild Roster when `true`); updated `dashboard.lua` `refreshLeaderboardData()` to use O(1) `RankDB.GetEligibleRowCount()` for filtered KPI totals instead of a second `GetLeaderboard` call; updated `TT:GetPlayerProgression()` to capture `realm` and fall through to `firstName .. "-" .. realm` (when `realm` is nonempty) and bare `firstName` whenever no earlier candidate was accepted (including when a full-name candidate fails ownership), enforcing strict `charGUID` ownership so gear-snapshot matching runs only when `charGUID == nil`; and added `progression_test.lua` regression pins. Companion TacoTip Extras `v1.4.9` ships alongside with CPU spike &amp; open-UI lag elimination. |
| `1.2.7` | `2026-12-18` | **WoW Forever Two-Name (`firstName`, `surname`) Identity, Inspect Pipeline Hardening, Per-Character Progression &amp; Sidebar Overlap Fix (`dashboard.lua`, `progression.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `gearscore.lua`, `.gitattributes`, `README.md`).** Fixed the `/tt` dashboard sidebar divider and bottom utility tabs (`Diagnostics`, `Community`, `Reset Defaults`) overlapping `Guild`/`Leaderboard` when `TacoTip_Extras` is loaded; fixed Progression per-character isolation and safe legacy migration (`Default-Character` and bare `firstName` keys migrate only when `charGUID` or live equipped gear proves ownership, transient `GUID`/`name` keys migrate to `name-realm`, and WoW Forever regional two-part names `(firstName, surname)` join with `CHARACTERNAME_SURNAME_SEPARATOR` when `RegionalUniqueNamesEnabled() == true`), added debounced/retried `TT:SchedulePlayerEquipmentEvaluation` with uncached-slot protection, and stopped `/tt` open from silencing upgrades once a baseline exists; updated `LibForeverInspector.cacheUnitData`, `dashboard.lua` `dashFormatMemberName`, and Raid Audit `UnitName` handling for Forever's two-name `(firstName, surname)` contract (preserving `surname` instead of treating it as realm); hardened `LibForeverInspector` (`onBlizzardInspectTrigger` acceptance-before-dedup ordering &amp; phantom-pending fix, `doInspectInternal` in-flight GUID deduplication, preempted scan `lastInspectGUID`/`inspectBufferHoldUntil` protection, incomplete-retry talent/callback skip, scratch query reuse in `readInspectGroupPoints`, pre-allocated `RAID_TOKENS`/`PARTY_TOKENS`, `InspectFrame:IsShown()` gate on `scanNearby`, stray `nts` comment-line typo fix); eliminated the `0.25s` hover GearScore popup delay via `lateRefreshPendingGS` + `becameComplete` immediate refresh; fixed Forever secret-value traps (`owner.unit`, `info.rank`, `lib.lastInspectGUID`, `gearscore.lua`); disarmed `TacoTipMouseAnchor` when `GameTooltip` is hidden; unified `gearscore.lua` item-load throttling; and export-ignored `logo4.jpeg`. Companion TacoTip Extras `v1.4.8` ships alongside. |
| `1.2.6` | `2026-12-17` | **Online Guild Roster (`/tt guild`), Enterprise Raid Audit Upgrade (`/tt raid`) &amp; Retry Pre-Warm Optimization (`dashboard.lua`, `main.lua`, `options.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `README.md`).** Added a lazy, online-only **Guild** dashboard tab and `/tt guild` (`/tt g`) command that scans only online members (avoiding `SetGuildRosterShowOffline` and 1,000-member rebuild hitches), keys GearScore/iLvl/Peak/Enhancement hydration by `guid` across `LibForeverInspector`, `TacoTipExtrasRankDB`, and `TacoTipConfig.recentCache` (`.i`), handles WoW Forever regional names (`RegionalUniqueNamesEnabled`), gates Officer Notes on `C_GuildInfo.CanViewOfficerNote`, surfaces `C_GuildInfo.GetMOTD()`, supports Right-Click Whisper, `Max Level` + live search with focus/clear controls, guildless empty state, `PLAYER_GUILD_UPDATE` refresh, and Discord/Markdown export; upgraded **Raid Audit** (`/tt raid`) by fixing the `avgIlvl` denominator (`ilvlCount` vs `scoredCount`), fixing `isMe` self-highlighting in raids and self Tier Set detection via `GetInventoryItemLink`, adding Classic/Forever role inference (`dashInferRaidRole`), raid subgroup tags (`G1–G8`), `[PUG]` indicators, native `C_Item.GetItemSetInfo` Tier Set piece counters, `Needs Audit` filter pill, `+Delta GS` gap, armor-type breakdown (`C/L/M/P`), Raid Utility/Buff coverage (`Fort`, `Int`, `MotW`, `Bless`, `Lust`, `Shout`, `HS`), live Pending/OOR counts, Right-Click Whisper, skipping uninspected remote `TT_GS:GetScore` calls, and locale-independent Flask/Food consumable checks (`spellId` + `icon` + localized `GetSpellInfo(19705)`); and skipped `C_Item.IsItemDataCachedByID`-cached items during incomplete `INSPECT_READY` retry pre-warming in `LibForeverInspector`. Companion TacoTip Extras `v1.4.7` ships alongside. Pending in-game verification. |
| `1.2.5` | `2026-12-16` | **700,000+ Downloads Milestone, Group/Raid Readiness Audit (`/tt raid`), Guild Filter, Peak Badges & Deep Systems Optimizations (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `dashboard.lua`, `options.lua`, `README.md`).** Added the **Raid Audit** dashboard tab and `/tt raid` slash command with Tank/Healer/DPS KPIs, average GS & iLvl, enhancement readiness, sortable roster, `Inspect Missing`, and scrollable `Copy Summary` Discord/Markdown export; added a **Guild** filter pill and **Guild-Only P2P Sync** toggle to the Leaderboard tab plus **All-Time Peak** and **Realm Percentile** badges in Progression; added Frame-1 `RankDB` GearScore/iLvl fallback on uncached hovers while live inspect runs; pre-warmed already-resolved item IDs during incomplete `INSPECT_READY` retries via `TacoTip_RequestItemDataThrottled`; widened `isScanPendingPreemptable` so active `mouseover` hovers preempt in-flight `party*`/`raid*` pre-scans; disarmed `TacoTipMouseAnchor`'s `OnUpdate` when `anchor_mouse` is disabled (`TT.SyncMouseAnchorUpdate`); pre-warmed uncached item IDs immediately on complete `INVENTORY_READY` via `TT:WarmGearItemDataPaced`; and tightened `TT.schedulePendingUnitRefresh` to wait only the remaining `REFRESH_WINDOW`. Updated download milestone text to `700,000+` across `README.md`, `dashboard.lua`, and `options.lua`. Companion TacoTip Extras `v1.4.6` ships alongside (`100,000`-player / `15,000`-gear capacity, zero-allocation 100k DB pruning, 0ms `RankDB` hover fallback, remaining-window refresh debounce, `Guild-Only Sync`, `My Guild` filter, and Gear Inspector peak badges). Pending in-game verification. |
| `1.2.4` | `2026-12-16` | **Balanced Wide Tooltip Bottom Spacing (`main.lua`).** Removed the legacy `4px+` `wideBottomPad` interior padding on `wide_style` unit tooltips now that `TT.ApplyWideContinuationAnchor` preserves the continuation anchor across `GameTooltip:Show()` and `OnShow`, eliminating the extra blank space at the bottom of wide tooltips so their bottom margin matches Compact/Normal mode cleanly. Pending in-game verification. |
| `1.2.3` | `2026-12-15` | **Crowded-City Network Burst & Inspect Pacing Hardening (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `pawn.lua`, `dashboard.lua`).** Eliminated the 3×–4× duplicate `C_Item.RequestLoadItemDataByID` network burst on first hover in crowded hubs by sharing a 2.0s per-item warm ledger (`TT.MarkGearItemsWarmed`, `TT.RequestItemDataThrottled` / `_G.TacoTip_RequestItemDataThrottled`) across `GearScore`, `Pawn`, and `TacoTip_Extras` and removing redundant `INVENTORY_READY` warm calls when `show_gs_player` is enabled. Added crowded-city ambient `nameplate*` inspect pacing in `LibForeverInspector` (`BACKGROUND_INSPECT_DELAY` 1.2s/1.8s, `HOVER_GRACE_WINDOW` 0.8s/1.0s, `bgPacedSkips`, non-destructive Priority 4 queue deferral, and `scanNearby`/`scanNearbySlice` hover grace yield) so active `mouseover`/`target`/`focus` hovers stay instant without saturating client inspect/item throttles. Fixed `TT:InitInspectFrame` returning `true` inside its `OnHide` callback instead of at function exit (and only clearing `TT.InitInspectFrame` after `pcall` success), replaced `O(128)` `pairs()` scans in `SaveRecentInspectEntry` with `O(1)` `_recentCacheCount` tracking, and published `_G.TacoTip_IsExtrasLeaderboardVisible` so Extras skips background leaderboard refresh timers when `/tt` is closed. Fixed `wide_style` continuation anchor restoration across `GameTooltip:Show()` / `OnShow` (eliminating the blank gap below the level line and tight bottom-border crowding) and snapped mid-`FadeOut` rapid re-hover alpha + trailing lines cleanly. Pending in-game verification. |
| `1.2.2` | `2026-12-14` | **Clean Hover Height & Hardened Refresh Debounce (`main.lua`).** Removed the v1.2.1 `pendingReserveRows` bottom-padding reserve so unit tooltips never display a blank bottom gap while inspect/item data is in flight (`wide_style` keeps the flat base pad only, compact/mini stay unpadded). Hardened `TT.schedulePendingUnitRefresh` / `TT.cancelPendingUnitRefresh` to reuse an active same-GUID timer instead of reallocating per item (eliminating timer churn and burst starvation), enforce GUID-isolated coalescing and timer-identity checks at fire time, fall back to immediate refresh if `NewTimer` returns nil, and clear pending refresh state on `FadeOut`, `OnHide`, `OnTooltipCleared`, and non-unit recycles without closure allocations. Pending in-game verification. |
| `1.2.1` | `2026-12-14` | **Tooltip Smoothing (`main.lua`).** Added a pending-only height reserve (later removed in `1.2.2` due to the in-game blank bottom gap while loading) and trailing-debounced (**0.25s** window) late refreshes so bursts of GearScore/Pawn/inspect completions coalesce into one trailing render while isolated completions render immediately. No GearScore formula, wire format, SavedVariable shape, or settled layout changed. Companion TacoTip Extras v1.4.4 ships alongside. |
| `1.2.0` | `2026-12-13` | **600,000+ Downloads Milestone & Diagnostics Format v4 (`diagnostics.lua`, `dashboard.lua`, `options.lua`, `README.md`, `.gitattributes`, `.wowluarc.json`).** The `/tt diag` inspect section now surfaces `hoverPreemptedScan` and `retryDisplacedRequeued` (both counted in `LibForeverInspector`, previously read by no report surface), queue-overflow drops (`queueOverflowDrops`, cap 25) raise a warn problem in `collectProblems`, and `DIAG_FORMAT_VERSION` bumps 2 → 4 per its own shape-change rule (contract pin + load pins updated; scan raises and queue-tick raises are counted separately instead of being folded into distance skips / escaping uncounted). Download milestone text updated to 600,000+ in the badge, hero, dashboard community card, and options root page; historical 500,000+ entries are left as the record of their dates. The vendored-but-unwired `Libs/RGX-Framework/` (six flavour `.toc` files, ~11 MB) and the unreferenced `logo.jpg`/`logo.jpeg` source images are export-ignored so they no longer ship in, or fail, the release package, and RGX-Framework joins the `wowlua_ls` library list. Companion TacoTip Extras v1.4.3 ships alongside (remote gear persistence, local-only `baseGs`/`inspSpecID`/`talentPoints` dataset fields; `R;2` wire unchanged). No GearScore formula, wire format, SavedVariable shape, timing constant, or player-visible layout changed. |
| `1.1.9` | `2026-12-12` | **Two-Column Dashboard Toggle Grids & Prominent Section Headers (`dashboard.lua`, `Tests/harness/options_test.lua`).** Toggle-only sections now pair half-width pill toggles two-per-row (428px cells, 43 toggles across General/Unit Content/Appearance/Portrait/Positioning/Character/Progression) via `createGridPillToggle` + grid-aware `registerRow` pairing, search reflow packs visible grid matches two-per-row and restores exact grid positions on clear, and every scroll tab's groups carry strengthened section headers (presence band + highlight type) including the previously unheaded Theme Presets and the new Mouse Cursor Anchoring group. Settings keys, callbacks, and saved-variable shapes are unchanged; sliders/pickers/choice/color rows stay full-width. |
| `1.1.8` | `2026-12-11` | **Enterprise Obsidian + Lime Neon Dashboard Overhaul, Progress-Bar Sliders, Custom Flat Scrollbars, Pinned Live Preview, `Show Player GearScore` Extras-Lease Badge, and Swatch Reset Fix (`dashboard.lua`, `options.lua`, `main.lua`, `TacoTip.toc`, `README.md`, `CHANGELOG.md`, `Tests/harness/options_test.lua`, `Tests/harness/load_test.lua`).** Upgraded `DASH_THEME` to Obsidian Slate + Electric Lime Neon (`#a8ff28`) with a 2px header glow strip, lime section headers, flat search box, and a **Neon Lime** tooltip preset; replaced `OptionsSliderTemplate` with custom flat progress-bar sliders (filled `StatusBar`, drag/wheel/`Shift`-5× step, clickable inline numeric `EditBox`, modified-from-default dot, and right-click default reset); replaced `UIPanelScrollFrameTemplate` in `dashboard.lua` with custom 6px flat scrollbars (`createDashboardScrollPage`); added `CreateAnimationGroup` knob transitions + `SetStatusBadge` on pill toggles and connected segmented choice bars; pinned the Live Tooltip Preview above the scroll area on **Appearance &amp; Bars**; added `[MANAGED BY EXTRAS]` status badge on `Show Player GearScore` when `TacoTip_Extras` holds the tooltip lease; elevated header progress stage labels above `hProgCursor` with shadows; fixed `createFlatColorRow` Reset (`refreshSwatch` forward declaration); and debounced `applySearch`. |
| `1.1.7` | `2026-12-10` | **500,000+ Downloads Milestone, dedicated `dashboard.lua` module, expanded `1120×680` Dashboard & fixed header GearScore progress bar, and pixel-perfect scaling (`main.lua`, `options.lua`, `dashboard.lua`, `TacoTip.toc`, `README.md`, `CHANGELOG.md`, `MEMORY.md`).** Extracted the standalone `/tt` dashboard into `dashboard.lua` (loaded after `profiles.lua` in `TacoTip.toc`), expanded the window to `1120×680` with a `178px` sidebar, `158×30` `GameFontHighlight` nav buttons + active gold accent bar, `864px` full-width cards (12-row Leaderboard, 8-row Progression Chronicle), and fixed `TT._ui` bindings (`CLIENT_DEFAULT_LOCALE_VALUE`, `buildLocaleDropdownChoices`, `openOptionsPanel`); fixed the header GearScore progress bar (`62px` header, `310px` fixed title anchor, `16px` track, `SetColorTexture` + pixel snap, silent `TT:EvaluatePlayerEquipment(true)` on open/refresh, and 1-frame deferred `OnShow` relayout); added physical pixel-grid helpers (`TT:GetPixelSize`, `TT:SnapToPixel`, `TT:SnapTextureToPixelGrid`, `TT:SnapBackdropToPixelGrid`) to snap tooltip borders, insets, 3:4 portrait sizing, mouse anchor, dragged `custom_pos`, and flat-box borders cleanly on `ApplyTooltipScale` (all 6 tooltip frames), `UI_SCALE_CHANGED`, and `DISPLAY_SIZE_CHANGED`; quantized scaling sliders to 2 decimal places; and registered `Tooltip-BigBorder.blp` + fixed `.gitattributes`. |
| `1.1.6` | `2026-12-09` | **Unified full tooltip backdrop, single border (`NineSlice:SetAlpha(0)`), adjustable Border/Backdrop Inset slider (`-16..+16 px`), working custom backdrop textures/colors/alphas, and live preview fixes (`main.lua`, `options.lua`, `diagnostics.lua`, `.gitattributes`, `Tools/verify_release.sh`).** Replaced the border-only NineSlice overlay with a full `BackdropTemplate` frame (`isCustom = true, isBorderOnly = false`) positioned behind tooltip text (`max(0, parentLevel - 1)`) while suppressing Blizzard's native `NineSlice` via `SetAlpha(0)` (and restoring `SetAlpha(1)` on Forever loot tooltips via `TT.RestoreNativeNineSlice`); enabled `bgFile` and `SetBackdropColor` across unit, item, and non-unit tooltips with independent border & background alpha without redundant `SetBackdrop` re-tiles; added `tooltip_border_inset` (`-16` to `+16 px`) to `DEFAULTS`, Dashboard Appearance, Legacy Options, and `/tt diag`; fixed `onSettingChanged()` cache invalidation ordering, `tooltip_border_texture` dependency refresh ordering, color Reset swatch updates, and added `TT.RefreshShownTooltipAppearance()`; and shipped/verified the 7 bundled `Media/Background/*.tga` textures in release archives and `textures_test.lua`. |
| `1.1.5` | `2026-12-09` | **WoW Forever Backdrop secret-width & `GetRight` taint guards, 3D portrait blend/keep-model stabilization, 5 bundled custom tooltip borders (`Media/Borders/*.tga` including `TacoTip - Storm Bar`), and snappier crowded-city inspect retry, backoff & hover preemption (`main.lua`, `textures.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`).** Guarded TacoTip's `SetAllPoints` NineSlice backdrop overlay (`TT.SafeBackdropSetupTextureCoordinates`) and `anchorTooltipPortrait` `GetRight()` reads against secret dimensions on secret-anchored tooltips; stabilized 3D portraits on first hover and rapid unit switches (`SetUnit(unit, false)` disabling blend jump, `SetKeepModelOnHide(true)`, `RefreshCamera()` + `_tacoTipZoom` sync in `OnModelLoaded`, and deferred restricted-unit identity in `onTooltipShow`); added 5 selectable 8-cell WoW Backdrop border TGAs (`StormBar.tga`, `NameplateAggro.tga`, `NameplateCast.tga`, `NameplateSelected.tga`, `NameplateTargeted.tga`) in `textures.lua`; accelerated `CACHE_RETRY_DELAYS`, `CACHE_FAILED_BACKOFFS`, `INSPECT_TIMEOUT_BACKOFFS`, and `GS_RETRY_FIRST`/`GS_RETRY_MAX`; and let active `mouseover` hovers preempt pending background `nameplate*` scan inspects immediately instead of stalling behind `INSPECT_PENDING_TIMEOUT`. |
| `1.1.4` | `2026-12-08` | **Shareable `!TT1!` Settings Profiles (`profiles.lua`), modular `progression.lua` split & Forever/Retail `Purple Reign` fix, upgraded `/tt` Dashboard Embedded Leaderboard (`options.lua`), `onTooltipSetUnit` upvalue decomposition (`60/60 -> 39/60`) & `TacoTip_CustomPosEnable` `self`/`tooltipFrame` cleanup (`main.lua`), live `wowlua_ls` enforcement on `LibForeverInspector.lua` (0 main-addon warnings), Retail `120107` TOC support, secret-contract residual closures (`O2`/`O3`/`O6`), and enterprise test/compiler-budget gates (`81/81`).** |
| `1.1.3` | `2026-12-08` | **WoW Forever zero-allocation talent ordering, deterministic `_lastItemsRev` LRU eviction, and disabled dropdown body-click guard.** Eliminated the per-render `ordered` table allocation in the Forever (`isForever`) Camelot dual-spec talent loop inside `onTooltipSetUnit` using two zero-allocation indexed passes; replaced the remaining arbitrary `pairs()` half-table wipe on `TT._lastItemsRev` with deterministic sequence-ordered LRU eviction (`TT._lastItemsRevSeq`); and set `dropDown.isDisabled = not enabled` in `setDropDownEnabled` (`options.lua`) so clicking the body of a disabled dropdown can no longer open the custom media picker. |
| `1.1.2` | `2026-11-27` | **Enemy players in PvP get a TacoTip tooltip on WoW Forever; the diagnostics stop calling a client restriction a failure and stop reading saved-variable keys that do not exist.** A battleground hover of an enemy produced Blizzard's bare box because the client withholds unit identity for anything outside the player/party/raid on an addon-restricted map: `GameTooltip:GetUnit()` is `TooltipUtil.GetDisplayedUnit`, which rebuilds the token with `UnitTokenFromGUID(tooltipData.guid)` (`SecretWhenUnitIdentityRestricted`), so the token is secret and no `Unit*` call accepts it. `resolveTooltipUnit` refused it correctly, then the render tore the visuals down and returned before `ApplyTooltipAppearance`. `TT.resolveRestrictedWorldUnit` now recovers `"mouseover"` from plain reads only (secret `data.guid`, no unit-frame owner, `GetMouseFocus()` == `WorldFrame`, plain `UnitExists`/`UnitIsPlayer`), which restores the configured chrome, level line and 3D portrait; GearScore/talents/guild/class colour stay impossible there because `UnitClass`/`UnitGUID`/guild are withheld. The model is keyed on the readable name, never on the token. `/tt diag` counts these separately as `identity-restricted units` instead of reporting an error. |
| `1.1.1` | `2026-11-27` | **The `Zone:` row is a unit-frame feature on every client family.** It was gated on `isForever`, so four of the five supported clients never showed it even though `C_Map.GetBestMapForUnit` exists on all five branches with the same documented contract. Operator direction (2026-11-26): it should be there for unit frames and only stop working in combat or instance encounters. The row now renders on player/target/party/raid unit frames on every family; combat and encounters remain its only suppression. |
| `1.1.0` | `2026-11-25` | **WoW Forever: instant fade no longer compares a secret unit token.** The `UPDATE_MOUSEOVER_UNIT` instant-fade path read `GameTooltip:GetUnit()`'s second return and compared it with `== "mouseover"`. On Forever that value is `UnitTokenFromGUID(guid)` — documented `SecretWhenUnitIdentityRestricted` — so for any unit outside the player/party/raid it is a secret string and the comparison raised `attempt to compare a secret string value` (the recurring BugSack report). Both probes now run through `TT.tooltipIsMouseoverUnit`: the client answers, only the answer is secrecy-tested, and an unknown identity skips the shortcut instead of comparing. The token is never coerced, cached or stored. New `lua5.1` pins (D1b) fail on the pre-fix tree and pass on this one. |
| `1.0.9` | `2026-11-18` | **Cursor-anchor tooltip position jump & stuck-tooltip fixes, active mouseover inspect priority, combat-Shift wide suppression, city async pipeline hardening, and `/tt` leaderboard Spec column fix.** Synchronously positioned `TacoTipMouseAnchor` to the current cursor inside `onGameTooltipSetDefaultAnchor` and `onTooltipShow` before layout (`updateMouseAnchorPosition`) so `anchor_mouse` tooltips no longer flash at the previous hover's coordinates for one frame. Fixed tooltips getting stuck on the cursor or unit frames after mouse-off: `refreshUnitTooltip` now uses `GameTooltip:RefreshData()` on modern data-pipeline clients (preserving `GetWorldCursor` `fadeOut` state instead of overwriting `infoList[1]` with `SetUnit`) and bails when `GetPrimaryTooltipInfo()` is `nil`; `isTooltipActiveForRefresh` + `hooksecurefunc(GameTooltip, "FadeOut", ...)` (`isFadingOut`, also cancelling `delayedTooltipTimer`) prevents `runGSCallback` and `INVENTORY_READY`/`TALENTS_READY` from resurrecting hidden or fading tooltips; and `MODIFIER_STATE_CHANGED` combat reveal uses `GameTooltip:SetWorldCursor(Enum.WorldCursorAnchorType.Default)` over the 3D world when available. Added `TT:IsShiftWideSuppressed()` so Compact+Shift (`tip_style = 2`) and Mini+Shift (`tip_style = 4`) stay Compact/Mini in combat when `hide_in_combat` is enabled with `combat_modifier = "SHIFT"`. Hardened `LibForeverInspector` city inspect throughput: prioritized active `mouseover` before `target`, party/raid, and nameplate scans (`PlayerGUIDToUnitToken`, `DoInspect`, `enqueueInspectUnit`, `inspectQueueTickImpl`, `INSPECT_READY`, and `scanNearby`/`scanNearbySlice` yield); added `inspectBufferHoldUntil` (`<= 0.35s`) so background queue ticks and `ScanNearby` no longer clobber Blizzard's inspect buffer before `0.15s` incomplete-gear retries fire while allowing new active `mouseover` hovers to preempt immediately; released vanished/recycled non-mouseover `inspectPendingUnit` slots early without timeout backoff; scheduled mouseover-pending timeout wakeups; removed duplicate `CanInspect` probes in `tryScanPlate` via `doInspectInternal`; and fixed `cloneForeverTalents` schema (`{ active, entries }`) so Camelot talent trees survive `/reload` in `recentCache`. Added `CI:GetUnitData(guid).class` fallback in `pawn.lua`, background `TT:WarmGearItemData(guid)` when `warmPawnScoreMemoForGUID` sees `pReady == false` in `main.lua`, and fixed the `/tt` embedded leaderboard Spec column in `options.lua` (`GetSpecializationInfoByID` on non-Forever clients, filtering Forever Camelot class-name values, and falling back to `"--"` instead of `entry.class`). Bumped version to `1.0.9` across `TacoTip.toc`, `main.lua`, `options.lua`, `README.md`, `CHANGELOG.md`, and `Tests/harness/load_test.lua`. |
| `1.0.8` | `2026-11-17` | **BetterBlizzFrames ("Tooltip Tweaks") compatibility guard & version bump (`1.0.7` published → `1.0.8`).** Added `suppressBBFColorTooltips` / `disableBBFColorTooltipsActive` in `main.lua` following the same source-level pattern as `blockFojjiCoreScoreRow`: hooks `BBF.ColorTooltips` via `hooksecurefunc` and disables BBF's internal `active` state on file load, `ADDON_LOADED("BetterBlizzFrames")`, `PLAYER_LOGIN`, and runtime toggles while temporarily holding `BetterBlizzFramesDB.colorTooltips` `false` and immediately restoring the SavedVariable so BBF's setting on disk stays intact (and BBF's unit frames, darkmode, and `hideTooltip` remain untouched). Added defensive unit-tooltip recovery in `onTooltipSetUnit` to re-show hidden reused `TextLeft` lines and restore `GameTooltipStatusBar:SetAlpha(1)` when `show_hp_bar` is enabled. Added regression pins in `Tests/harness/forever_tooltip_test.lua` (289/289). |
| `1.0.7` | `2026-11-17` | **Deep five-client audit, four user-reported defect fixes, Forever city-queue & render-path optimizations, and version sync.** Bumped the working version to `1.0.7` across the TOC, `main.lua`/`options.lua` fallbacks, `load_test.lua` pins and project docs, recording that `1.0.6` was published but never committed. An eight-specialist agent audit re-derived client truth from the origin-qualified client mirror, traced the 7,167-line `LibForeverInspector` cache/queue/retry/backoff state machine, and drove party1..4 unit-frame hovers. Fixed the WoW Forever self-hover GearScore blank on unit-frame tooltips (missing self-scoped memo) with a red-first pin, reworked the wide-style bottom pad (the Forever-only per-appended-row reserve drew a blank band in game on 2026-11-17 and was removed; the flat 4px base pad stays on every family), fixed an Extras remote scan that could stay `pending` forever and a specialization index stored as `specID`, and fixed six `RankSync.lua` defects led by a ~60Hz throttle busy-retry. Added a behavior-preserving optimization pass (six changes, each with characterization pins green before/after and cost pins mutation-proved red→green): a stale-cap-safe `applyTooltipMaxWidth` early-out, a single-pass font script scan, a 2 Hz remote-context prune, an O(1) cache entry count, a per-tick distance memo, and suppressor/guard-write short circuits; one item (leftover-line count caching) was declined as UNKNOWN because only a forbidden `GetText` on a secret line could invalidate the cache safely. Followed up from a live WoW Forever diagnostic log trace and full async pipeline audit: added coalesced `C_Timer.After` wake-ups (`scheduleQueueWakeup`) for queued `DoInspect`, displaced retries, and dispatched requests with pending queue items, plus progressive per-GUID timeout backoff (`inspectTimedOut`, `1.5s -> 3.0s -> 4.0s`, excluding abandoned mouseovers and clearing on `INSPECT_READY`/manual inspect/zone load) so timed-out units yield cleanly to queued hovers; added secret-guarded `_G.UnitTokenFromGUID` fallback in `PlayerGUIDToUnitToken` and `resolveUnitTokenFromGUID`; skipped `noteGearScoreRetry`/`notePawnRetry`/`WarmGearItemData` on incomplete unpopulated cache entries (`scoreData.incomplete and not scoreData.time`); pre-warmed GearScore/Pawn memos and async item-load callbacks off-hover on complete `INVENTORY_READY` (`TT.warmBackgroundScoresForGUID` / `warmPawnScoreMemoForGUID`); deduplicated `onTooltipShow` post-`Show()` font scans on Forever (`itemStyledForShow`, `unitFontsAppliedForShow`); de-noised `clearTooltipVisuals` `clear-retain` trace entries when `portrait3D` is already hidden; and memoized `TT:RestrictionSnapshot()` + reused `ev.lastItem` in place. Gates: main `run_all` 75/75, FOREVER 286/286, Extras 42/42, `luacheck` 0/0, both `--worktree` verifiers PASS. Offline verdict PASS; no in-game result claimed for unverified changes. |
| `1.0.6` | `2026-11-16` | **Enterprise large-city cache, queue, retry, backoff & async item pipeline hardening.** Eliminated queue stalls in `onBlizzardInspectTrigger` when synchronously reusing Blizzard's inspect buffer; re-enqueued valid units whose `cacheUnitData` retry timer was displaced by a newer `lastInspectGUID` (`retryDisplacedRequeued`) instead of silently dropping them; added `CI:GetCacheStatus(unitorguid)` (`"fresh" | "retrying" | "backoff" | "stale" | "incomplete" | "missing"`); moved`gearscore.lua` `ContinueOnItemLoad` calls inside the shared `queueItemLoad` dedupe guard so duplicate item IDs allocate a single closure; replaced random `pairs()` half-table wipes across `main.lua`(`_gsRetry`/`_pawnRetry`,`_gsMemo`,`_gearWarmAt`) with deterministic LRU/oldest eviction via a shared`evictScoreMemoHalf` helper; and replaced scalar `gsCallbackPending` in `TacoTip_GSCallback` with a bounded `16`-slot FIFO queue (`gsCallbackQueue`) + off-hover`WarmGearItemData` continuation in `warmGearScoreMemoForGUID`. |
| `1.0.5` | `2026-11-15` | **Non-Latin (`ru`/`cn`/`ko`/`tw`) tooltip font fix across `wide_style`, `normal` style, Who/Social tooltips, `FriendsTooltip`, and open-world World Map pins, Character Frame hover tooltips, calibrated 6-stage Forever progression bar (`Leveling`→`???`) & Progression tab UI/UX polish, plus v1.0.5 license & upstream attribution update.** Fixed missing-glyph boxes (`□□□`) on English clients across unit tooltips (`Wide` and `Normal` including `Target:` rows), non-unit tooltips (`WhoList`, Guild/Social, spells), `FriendsTooltip`, and World Map unit pins (`UnitPositionFrameMixin.UpdateUnitTooltips` + `onTooltipShow`, strictly gated out of `InCombatLockdown`, `IsInInstance`, `IsEncounterInProgress`, and active `C_RestrictedActions` restrictions); added shared `TT.ApplyFontIfNeeded` verifying live `GetFont()` and falling back to bundled fonts if `SetFont` returns `false`; expanded `textures.lua` script detection and `MORPHEUS`/`SKURRI` coverage; added detailed hover tooltips for `Item Level` and `GearScore` in the Character Frame (`TT.foreverStatsFooter` on Forever and click-through `hoverHit` regions on Classic/TBC/Titanforge/Retail); calibrated `TT.FOREVER_GS_SECTIONS` to 6 formula-accurate stages (`Leveling 0–550`, `Pre-Raid 550–800`, `Tier 1 800–1000`, `Tier 2 1000–1180`, `Tier 3 1180–1300`, `??? 1300+` dynamic cap) with segmented background bands and `OnSizeChanged` relayout; polished the `Progression` dashboard tab (fixed `xpBarFill` `654→734` width bug, added framed portrait, 3-column Milestone Summary strip, real `def.icon` trophy artwork + progress hints, chronicle empty state, proportional scrollbar thumb, and upgrade-delta item tooltips); and updated `LICENSE`, `THIRD_PARTY_NOTICES.md`, `README.md`, `TacoTip.toc`, and core Lua headers to credit `kebabstorm` (<https://www.curseforge.com/wow/addons/tacotip-gearscore-talents>). |
| `1.0.4` | `2026-11-15` | **Wide tooltip (`wide_style`) bottom padding & anchor recovery, populated-city async inspect queue/cache hardening, short backoff recovery, bounded cross-reload recent inspect cache & automatic inspect lifecycle.** Fixed the tight bottom edge and severe same-unit refresh cutoff/gap seen in `Wide` tooltip mode while leaving all line colors (including yellow/gold `Target:` and `Talents:`) untouched: added `TT:ApplyTooltipBottomPadding` (`4px` base scaling with `tooltip_font_size`), restored wide bottom padding in `onTooltipShow` after Blizzard's `GameTooltip_CalculatePadding` resets padding on show, triggered a guarded `tooltip:Show()` resize on already-shown wide renders, stopped `wide_style` from anchoring unused lines or using a mutated `n`, and verified `nextLeft:GetPoint(1)` (secret-guarded) alongside `_tacoTipWideAnchor`. Hardened crowded-city inspect throughput in `LibForeverInspector` and `main.lua`: replaced static `20s` failed-read parks and `8s` GS retry ceiling with fast progressive recovery (`1.5s -> 3.0s -> 4.0s` `CACHE_FAILED_BACKOFFS`, `2.0s` `GS_RETRY_MAX`), hooked `PLAYER_REGEN_ENABLED` (immediate post-combat queue flush), `PLAYER_ENTERING_WORLD` (portal/zone queue, range & cursor reset), and `PLAYER_FOCUS_CHANGED` (auto-inspect `"focus"`), added background pre-score memoization in `TacoTip_GSCallback` when late item loads complete off-cursor, prioritized active queued `"mouseover"` ahead of Priority 2 party/raid roster scans, piggybacked Blizzard's `InspectFrame_Show`/`InspectUnit` manual inspects (including `ADDON_LOADED` for `Blizzard_InspectUI`), eliminated silent `DoInspect` mouseover drops, replaced O(512×46) per-retry cache eviction scans with a single-pass live-GUID `<600s` LRU trim, guarded retries against overwritten inspect buffers (`lastInspectGUID`), added `PlayerGUIDToUnitToken` fallback in `INSPECT_READY`, removed hot-path closure allocations, time-sliced crowded nameplate sweeps asynchronously (`SCAN_SLICE_LIMIT = 20` via `C_Timer.After(0.05)`), stopped double-counting existing items in `TT._gearWarmCount`, and added a secret-safe bounded cross-reload inspect cache (`TacoTipConfig.recentCache`, max `128` entries, `1800s` epoch TTL) via `LibForeverInspector` (`ExportRecentEntry`, `PruneAndTrimRecentTable`, `RestoreRecentCache`) and `main.lua` (`SaveRecentInspectEntry`, `SaveRecentInspectCache`, `RestoreRecentInspectCache`, `INVENTORY_READY`, `TALENTS_READY`, `PLAYER_LOGOUT`, `ADDON_LOADED`). |
| `1.0.3` | `2026-11-14` | **WoW Forever character-frame Item Level & GearScore in stats pane, secret-safe item quality tooltip borders, combat tooltip hiding with modifier key override, and Forever 5-stage dashboard progress bar.** Added a Forever-gated stats-pane footer (`TT.foreverStatsFooter` / `TT:RefreshForeverCharacterStatsFooter`) inside `CharacterStatsPaneScrollBox` below the scroll divider without creating a second floating badge or mutating Blizzard's `ScrollBox`, `DataProvider`, `PAPERDOLL_STATINFO`, or `PAPERDOLL_STATCATEGORIES` (keeping `ScrollBoxListView:InvokeInitializers` and `ShowStatusBarText` untainted in combat/encounters); implemented secret-safe `TT:GetItemQualityBorderColor` item rarity borders (`tooltip_border_item_quality`, preserved across `OnShow`, untouched on Forever loot tooltips); added dedicated Dashboard `Combat Hiding` section + `combat_modifier` (`NONE`/`SHIFT`/`CTRL`/`ALT`) dynamic override (`TT:ShouldHideInCombat`, `MODIFIER_STATE_CHANGED`, `PLAYER_REGEN_DISABLED`) keeping `onTooltipSetUnit` within Lua 5.1 upvalue limits; segmented the `/tt` dashboard GearScore bar on Forever into `Pre-Raid`, `Tier 1`, `Tier 2`, `Tier 3`, and `???` stages without altering other clients. |
| `1.0.2` | `2026-11-12` | **Wide tooltip ellipsis fix, dashboard GS progression bar, portrait `SetUnit` lifecycle & diagnostics fix, LibDBIcon minimap launcher, inspect/queue optimization, secret-safe cache hardening, and decoupled GS/Pawn retry backoffs.** Scoped `ApplyTooltipMaxWidth` away from non-unit item/spell tooltips to eliminate clipped `...` lines under `Wide` style; added interactive `0 -> BiS` progression bar with hoverable milestone pins in the `/tt` dashboard header; extracted `applyPortrait3DUnit` so `portrait:Show()` runs before `ClearModel()`/`SetUnit()`, deferred pre-`Show()` Forever/Retail `SetUnit(false)` cleanly to `onTooltipShow`, stopped poisoning `tacoTipModelKey` with failed units while hiding blank 3D frames, and enriched/fixed portrait diagnostic rates and traces; added toggleable `LibDBIcon-1.0` / `LibDataBroker-1.1` minimap button (`show_minimap`, `/tt minimap`); replaced Priority 2 40-member upfront `CanInspect` + `table.sort` with lazy 4-role buckets (`Tank > Healer > DPS > None`), removed duplicate `CanInspect`/`CheckInteractDistance` probes per dispatch, and bounded cache/rejection ledgers while preserving WoW Forever's 40-yard either-signal inspect gate; filtered secret values across `LibForeverInspector`, `main.lua`, and `pawn.lua` caches; decoupled `_pawnRetry` from `_gsRetry`, protected backoff across incomplete `INVENTORY_READY` retries via `_itemsRev`, and replaced wholesale cap wipes with expired-entry pruning. |
| `1.0.1` | `2026-11-12` | **Static-analysis hardening pass: nil/type guards on the tooltip, overlay and options paths, plus a wider `wowlua_ls` diagnostic set.** Every site this pass touched keeps its behaviour on a healthy client and stops indexing a value the type system cannot prove. The unit-tooltip renderer no longer assumes a tooltip object or a well-formed line record; the non-wide path reads a record's colours from the slot its own shape puts them in, so a double record's right-hand text can never reach `SetTextColor`/`AddLine` as a colour, and every channel is `tonumber`'d with a white fallback. Pawn scores are coerced to a number before being compared, the power bar's `rawset`-installed `Update` is called only when it is a function, and the character/inspect overlay initialisers now answer `true`/`false` explicitly and are called through a type test plus `pcall`. `.wowluarc.json` re-enables the eight documentation diagnostics. Three harness updates follow the code (the frame mock's `mover` data field, the inspect one-shot re-armed before the `Blizzard_InspectUI` drive, and the version pins). |
| `1.0.0` | `2026-11-09` | **Major 1.0.0 Release: Personal Progression & Gear Leveling system, 3D portrait unit-frame stabilization, expanded 1000×600 enterprise dashboard with embedded leaderboard & quality range bands, group role-priority inspection, zero-allocation fontstring caching, markdown diagnostic export, Pawn dual-spec caching, Shaman Blue client restriction, and deep combat/dungeon secret-value protection.** Added gamified local character progression with live Gear Ranks (Novice to Immortal Legend), XP progress bar, 10 milestone trophy achievements, and a 500-entry equipment upgrade chronicle with slot filtering and item tooltips. Overhauled 3D character model lifecycles with `CanSetUnit` support and retry budgets to completely eliminate strobing, rebuild loops, and set-failure spikes when hovering unit frames (`PlayerFrame`, `PetFrame`, `PartyMemberFrame`, `TargetFrame`, `CompactRaidFrame`). Expanded the standalone dashboard to `1000×600` with a narrowed 155px sidebar, streamlined 30px footer, and directly embedded 760×365px Server Leaderboard with faction tabs (`All Realm`, `Alliance`, `Horde`), dynamic search, and authentic GearScore quality range bands. Restricted the Shaman Blue color toggle exclusively to Classic Era. Added group role-priority inspection in dungeons and raids (Tank > Healer > DPS) ahead of ambient scans. Implemented zero-allocation line FontString caching on Classic/TBC/Titanforge and clean buffer recycling. Introduced 1-click Markdown diagnostic export (`/tt report` & `/tt export`) in the settings dashboard, with watchdog-recovered inspect timeouts categorized accurately. Hardened item hyperlinks, Pawn (`PawnGetItemData`, `PawnGetSingleValueFromItem`), map zone caches, group unit resolution, status text, `UnitDistanceSquared`, class/spec icons, trait trees (`C_Traits`), faction badges, and group roles against WoW Forever secret-value tainting in combat and restricted dungeons. Multi-spec Pawn caching now computes and persists dual-spec scores simultaneously for instant spec switching. Full zero-regression parity across all 5 client families. |
| `0.9.9` | `2026-11-08` | **Dashboard polish, power bar smooth fade-out & default on, bottom zone row, and root options restructuring.** Overhauled TacoTip settings with an enterprise-grade standalone dashboard (`/tt`) featuring 6 specialized categories, instant search filtering, gold pill toggles, and live diagnostics. Unit power bars are now enabled by default and smoothly fade out alongside `GameTooltip` on unhover instead of snapping away. On WoW Forever, the `Zone:` row is repositioned to the bottom of the tooltip below Pawn and GearScore. The Blizzard settings root page now provides direct 1-click toggles for essential features (GearScore, Item Level, Talents, Class Colors, Guild Names, Health & Power Bars), and login welcomes players with `/tt` instructions. |
| `0.9.8` | `2026-11-07` | **Modern dark-mode settings dashboard (`/tt`), Forever zone line, and native loot-window tooltips.** Overhauled settings into a standalone draggable dashboard (`720×500`) styled to PlateSCT dark-mode standards with TacoTip brand colors (obsidian charcoal, Taco Gold `#FFB81C`, and Emerald Green `#2ECC71`), featuring a real-time search filter ("Search settings..."), 6 category tabs (`General`, `Unit Content`, `Appearance & Bars`, `Portrait & Icons`, `Positioning`, `Character & Inspect`), modern pill toggle switches with descriptive subtitles, visual style preset cards, Diagnostics tab with 1-click Ctrl+C report copy, Community hub with Discord invite, and persistent Move Tooltip & Reset Configuration footer. On WoW Forever, hovering a player, target, party or raid frame adds a `Zone:` row under `Target:`; loot-window item tooltips remain native. |
| `0.9.7` | `2026-11-07` | **Talents on WoW Forever (Camelot).** Forever's talent system is class-level: one specialization, three trait trees and up to two spec groups. The tooltip now reads the client's own data — `C_Traits.GetGroupDisplayInfoByTreeID` for tree name/icon and `C_Traits.GetGroupCurrencyInfo` (`spent`, fallback `spentInTree`) for per-tree points — and renders the TBC shape: the tree with the most points plus `[p1/p2/p3]`, active group first, inactive dimmed, `[0/0/0]` template before the first point. On the player's own tooltip both groups are read (`GetNumSpecGroups`, `C_SpecializationInfo.GetCombatConfigIDForSpecGroup`); an inspected player's active group comes from `Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID` (-1) and the inactive group is attempted through `C_SpecializationInfo.GetTalentInfo` (`isInspect`, `target`, `groupIndex`) and drawn only if the client answers. The old Retail/Classic talent block keeps its `show_talents and not isForever` gate unchanged; the Forever branch is separate, and the Classic `spec_table`/`talents_table` data is not used. Forever pins 108/108; operator in-game verified 2026-11-07. |
| `0.9.6` | `2026-11-06` | **Media picker: one menu per click and readable font rows.** The custom picker is drawn over Blizzard's dropdown frame; on WoW Forever and Retail the template arrow activates from `DropDownMenuButtonMixin:OnMouseDown`, while the Classic family uses the XML `OnClick`. The previous code replaced only `OnClick`, so one click opened the stock menu and TacoTip's picker together. The picker now replaces whichever handler the client installed and clears the other. Font values are file paths, but the row preview treated every slash-bearing value as a texture, so the client painted each font row as a solid green block; texture preview is now opt-in for the bar/border/background lists, and font rows render in their own face. A disabled dropdown's body click remains a latent, unreported issue (recorded, not edited). On Forever/Live, a restricted unit's `UnitPowerMax` is secret and the old show gate compared it, so the power bar never appeared; the gate now passes secret values through to the status bar, which accepts them, while non-secret clients keep the old `> 0` behavior. Achievement points are now Retail-only: the toggle is disabled on Classic Era, TBC Anniversary, Titanforge and Forever, and a saved true value cannot render a row there. Pinned in `options_test` and `tooltip_test`; in-game verification pending. Version 0.9.6. |
| `0.9.5` | `2026-11-06` | **Portrait stabilization on Retail / WoW Forever unit frames and non-Latin locale rendering.** The unit-frame 0.2 s re-drive (`UnitFrame_UpdateTooltip` → `SetUnit` → `ClearLines` → `OnTooltipCleared` → post-call → `Show`) can no longer tear the 3D portrait down: the clear hook proves "same unit frame, same unit" from the owner's own unit GUID, recorded before the unit token is resolved, and the OnLeave window is waived while the tooltip is on screen. The portrait side is recomputed once from the laid-out tooltip in `OnShow` (before presentation) instead of one tick later, removing the edge flip, and zoom/alpha/`Show()` are memoized. Non-Latin clients no longer render missing-glyph boxes: the roman default is treated as "client default" and resolved through the client's per-alphabet face (Cyrillic/Korean/Simplified/Traditional), the font picker only offers faces that can draw the client's script, and a refused `SetFont` is no longer cached as success. Blizzard's `UNIT_POPUP_RIGHT_CLICK` ("Right Click for Frame Settings") row is blanked on modern unit tooltips in `OnShow`; one spacer row remains because the tooltip API cannot remove lines. Version 0.9.5. |
| `0.9.4` | `2026-11-06` | **Tooltip taint root cause on WoW Forever: the `GameTooltip.AddLine`/`AddDoubleLine` override is removed.** Replacing a method on `GameTooltip` taints the frame; Blizzard's secure tooltip-data pipeline (`SetUnitAuraByAuraInstanceID` → `TooltipDataHandler:AddLineDataText`) then runs tainted and cannot test secret fields (`wrapText`, `leftColor`, `leftText`). That is the `attempt to perform boolean test on field 'wrapText'` error on buff hover, and the reason the player/pet unit tooltips stayed raw. No tooltip method override and no `_tacoTipForeignScoreBlock` marker remain; the text predicate and row block are removed with it. Three pins assert the original methods are intact. `/tt diag` also stops calling the protected `CheckInteractDistance` on Forever/Retail and gains `GearScore option` / `live self score` rows. Self scoring, Pawn persistence and hunter 1H weighting are fixed; the portrait blink and Frame Settings hover cases are documented as known issues for 0.9.5. Version 0.9.4. |
| `0.9.3` | `2026-11-05` | **Forever player-tooltip ownership and inspect-queue diagnostics.** On Forever, every row past the name/guild/level header is dropped for **player** tooltips only, so a stale foreign score row or a previous render's row cannot be re-emitted through the write-back; creature/NPC rows (titles, quest markers, trainer/repair tags) are preserved. A foreign score row is refused at the tooltip-line choke point before it can be added. `/tt diag` gains two additive counters, queue-overflow drops and queue-drain drops; observability only, no gate, throttle or timing change. Version 0.9.3 was committed without a changelog entry; recorded here. |
| `0.9.2` | `2026-11-05` | **WoW Forever unit-tooltip parity (Talents off, everything else Classic-identical).** On Forever (16001) the unit tooltip now renders name/class color, level line, Target line, guild line behavior, GearScore line, iLvl line, Pawn line, portrait, and borders exactly as the Classic reference, with the sole exception that NO Talents line, spec text, or spec icon renders (fully gated, including the overlay clear). The stale extra score row is dropped at the handler on every render, `Pawn` persists after item data when the score is positive, an empty/partial snapshot is never committed fresh, and the Tooltip Style dropdowns re-render the open tooltip so the selection actually switches the layout. The modern specialization index is read as an index (per the generated API docs), fixing Pawn scoring the wrong spec. All other client families are behavior-identical: every production edit is Forever-gated. New Forever-only harness file (71 pins, red/green proven) registered in `run_all.sh`. Version 0.9.2. The pre-existing `tooltip_test FOREVER` invocation stays red on exactly two pins that assert the banned Talents readout; operator disposition needed. |
| `0.9.1` | `2026-11-04` | **Inspect-queue visibility, regression pins, and release hygiene.** `/tacotip diag` gains two additive counters — queue-overflow drops (the cap-25 discard of the oldest queued entry) and queue-drain drops (queued entries that came off the queue without being served). Nothing reads them: no gate, throttle, timing, or queue behavior changes. The harness adds pins for the one-argument `CanInspect` contract, the inspect-queue mechanics (cap-25 sheds the oldest entry, `mouseover` keeps the tail through later requests, a re-hover bumps the current hover to the tail, an unserved queued entry is counted as a drain-shed), and the saved-variable migration/sanitize behavior for the tooltip mover position. Two in-source comments in `Libs/LibForeverInspector` now state the shipped inspect-error-suppressor coverage (Classic Era and TBC Anniversary, not the other families), and one tooltip separator rendered at two sites is hoisted to a single pre-formatted constant with byte-identical output. Version 0.9.1. |
| `0.9.0` | `2026-11-03` | **Markup and icon caching, cold-boot border reliability, TBC inspect range gate, power-bar anchor alignment, leaderboard slash forwarding, and protected API resilience.** Class icon atlas markup, pre-spaced faction/PVP badges, and group role icons are memoized and pre-formatted. Integer color hashing eliminates repetitive color code formatting, and hostility difficulty colors are cached by player/target level, reducing string allocations and garbage collection during rapid tooltip hover renders. Directly tints Blizzard's native NineSlice border and tooltip backdrop border alongside custom overlays, ensuring class-colored borders render immediately on fresh boot across all client families without requiring a UI reload. Restores distance-first inspection gating and the scoped probe-window error suppressor on TBC Anniversary, eliminating out-of-range UI error messages and vocal sounds when hovering uncached out-of-range players while keeping normal in-game error messages and manual inspections completely untouched. Corrected power bar vertical offset to dock at -9 beneath the health bar (fixing inverted +9 overlap into tooltip text). Intercepts `/tt lb`, `/tt rank`, `/tt ranks`, and `/tt leaderboard` to seamlessly toggle TacoTip Extras' server leaderboard. Guarded `SetClampRectInsets` with combat check and safe error containment against protected function taint exceptions. |
| `0.8.9` | `2026-10-31` | **GearScore & Pawn retry gate and positive-score memo, static spec-icon memo, hover queue priority, UnitFrame refresh stability, power-bar lifecycle, and release-gate checks.** The unit tooltip no longer calls the GearScore or Pawn scorer on every client refresh while item data is missing. One immediate attempt, then a 0.5 s → 1 s → 2 s → 4 s → 8 s backoff, reset by a completed load or a fresh inspection. Once GearScore or Pawn scores exist for an inspected unit they are reused until the inspection cache replaces the gear table (or active talent group changes), so a stationary hover stops rebuilding 20 item wrappers and 18 item-info / Pawn evaluations five times a second. Static talent-tree specialization icons on Classic Era and TBC Anniversary are memoized per `(class, specIndex)` instead of walking 40 talent rows per render. Active `mouseover` hovers stay ahead of background proximity-scan candidates in the inspect queue, and asynchronous tooltip refreshes on Blizzard unit frames re-drive `UnitFrame_UpdateTooltip` so Retail/Forever instruction lines do not blink off and on. The power-bar padding is cleared only on a real teardown and re-applied after it, the bar registers its unit events once per unit, and Ctrl/Alt no longer rebuild the tooltip. The release verifier now checks version/interfaces/SavedVariables/icon, and the item-request throttle test actually runs. |
| `0.8.8` | `2026-10-26` | **Inspection cache correctness, diagnostic accuracy, and release-gate hygiene.** GearScore/iLvl reads are staged so a half-loaded gear swap can never be scored as a mix of old and new gear or served as fresh; emptied slots clear, out-of-range gear changes mark the record stale, the retry budget is per inspection with backoff, and the session cache is bounded. `/tt diag` separates benign GearScore item-load misses from unit-resolution failures, reports the real portrait mode, and shows the cache record that actually exists. The bundled inspector no longer takes the `LibClassicInspector` alias from another add-on. |
| `0.8.7` | `2026-10-24` | **Deep diagnostic overhaul (`/tt diag`), live unit context reporting, error history tracking, and silent-failure detection.** Replaces the uninformative event counter dump with a comprehensive diagnostic engine working seamlessly across all five client families. Analyzes the active hovered/targeted unit in real-time (`CanInspect`, `CheckInteractDistance`, `UnitIsVisible`, `UnitDistanceSquared` yardage, cache status, age, in-flight state). Captures a 15-entry ring buffer of caught errors across all subsystems with timestamps. Surfaces inspect queue depth, duration, timeouts, and detailed refusal reasons with exact yardage. Identifies dynamic runtime issues (stalled inspect queues, unresolved unit tokens, and corrupt coordinate tables). |
| `0.8.6` | `2026-10-23` | **Fixes creature and player unit tooltips falling back to bottom-left screen corner instead of custom position.** Resolves a regression in `onGameTooltipSetDefaultAnchor` where 3D world unit hovers and targets were rejected by `isUnitHoverTarget` and failed to dock to `TacoTipDragButton` (`custom_pos`). Explicitly treats `UIParent` (and `WorldFrame`) as valid unit tooltip parents. Also ensures `TT:GetMouseFocus()` resolves to `WorldFrame` when modern `GetMouseFoci()` returns an empty table `{}` over the 3D world, while maintaining clean anchoring for bag slot tooltips. |
| `0.8.5` | `2026-10-23` | **Fixes GameMenu Exit/Logout button blocked by taint on Classic Era.** Replaced `_G.PlaySound` detour with `GetGameMessageInfo` sound kit suppression, preventing UI execution taint when clicking Exit Game or Logout while preserving the suppression of out-of-range inspect sound spam. Updated `instant_fade` to use `SecureHook` instead of `DetourHook`. |
| `0.8.4` | `2026-10-23` | **Fixes bag item tooltip vanishing and initial hover GearScore caching.** Resolves an anchor conflict in `onGameTooltipSetDefaultAnchor` where bag item hovers received conflicting anchors to both the custom mover position and the bag button, causing the tooltip to stretch off-screen. Adds detection in `LibForeverInspector` for remote player equipped items whose hyperlinks are still loading from the server upon `INSPECT_READY`, preventing partial single-item GearScore calculations from being cached for 5 minutes. |
| `0.8.3` | `2026-10-14` | **Fixes the "Not in Range" error popup, and stops treating an inspect range the game never told us about as if it were known.** `NotifyInspect` is a server request, and a refused inspect reaches the player as the client's own UI error — red text plus the spoken error. The FrameXML mirror shows that sink (`UIErrorsFrame` consuming `UI_ERROR_MESSAGE`) and does **not** show which call produces it, so the fix covers both candidates rather than guessing, and on Classic Era the refusal is swallowed inside a short window around the addon's own probes and used to learn that client's real range. Every refused hover used to put the message up — reported on Classic Era 1.15.9, TBC Anniversary and Retail as happening "every Time you drive with mouse over Players" — and on Classic Era it repeats for as long as a far unit stays targeted. The request is wrapped in `pcall`, a refused player is remembered for 10s (one mouse sweep previously cost one request per player *per mouse move*), and each range refusal tightens a per-family ceiling so the client discovers its own real inspect range at runtime instead of relying on a hardcoded radius. Also adds a **proximity scan** with a nameplate fallback for `mouseover` / `target` / `focus`, a 3s watchdog so a lost `INSPECT_READY` cannot deadlock the queue, `GetTime()` (monotonic uptime) for cache stamps instead of wall clock, and inspect telemetry in `/tacotip diag`. **Plus the follow-up that stops the repeat spam:** the range ceiling was never actually learnable, because distance was read from `UnitDistance` — which is documented on none of the five clients — so the whole discovery mechanism was unreachable code and a target that walked out of range was re-asked every 10 seconds indefinitely. `UnitDistanceSquared` is now read and a range refusal marks the unit out of range until the live distance signal says otherwise. **Classic Era was also being misclassified**, which is why the popup was Classic-only in practice: `isClassic` required `clientBuildMajor == 1`, but Classic Era's `GetBuildInfo()` slot 4 is `nil` and slot 7 carries the build, so it resolved to `6` and Classic Era was routed into the *mainline* "either signal is enough" branch. Identity now comes from `WOW_PROJECT_ID` alone. **Also fixed: the portrait was hidden and re-anchored on every Classic render where unit resolution failed, and never restored** — the Classic script hook drops its varargs, so the GUID fallback is structurally unreachable on that family. Full detail, including two wrong turns recorded rather than quietly edited away, in the sections below. |
| `0.8.2` | `2026-10-13` | **Typography, portrait sizing, and a portrait-side control.** The tooltip name line is rendered 2pt larger than body text (it was previously flattened to the body size, which is why the name read as just another row). Portrait base reduced from `72x96` to `66x88` — still an exact 3:4 ratio and still exact integers at every slider stop (`33x44`, `66x88`, `99x132`, `132x176`). New **Invert portrait side** option (default off) to pin the 3D/2D portrait to either side of the tooltip; the side cache is keyed on the flag so the change applies on the very next render. Localization extended to 263 keys across all 11 locales. **Inspect regression fixes.** Classic Era / SoD / TBC Anniversary / Titanforge again require `CheckInteractDistance(unit, 1)` in addition to `CanInspect` (CanInspect is range-agnostic there, so 0.8.1 fired `NotifyInspect` at out-of-range players and stalled the queue); Retail/Forever keep the either-signal rule unchanged. `UNIT_INVENTORY_CHANGED` now flags a cache entry `stale` instead of zeroing its timestamp, so GearScore/iLvl no longer vanish from the tooltip while a re-inspect is pending (or if it cannot run). TacoTip Extras' remote-result cache freshness raised from 10s to 300s (the library's refresh window) so Extras rows no longer disappear seconds after appearing. |
| `0.8.1` | `2026-10-12` | **Inspection engine performance, proactive pre-caching, and range responsiveness.** Pre-caches player gear/talents immediately on target selection (`PLAYER_TARGET_CHANGED`) and 3D world mouseover (`UPDATE_MOUSEOVER_UNIT`). Triggers dynamic inspection on group roster updates (`GROUP_ROSTER_UPDATE`) and gear swaps (`UNIT_INVENTORY_CHANGED`). Accelerates queue processing with a 0.5s ticker, an adaptive 0.8s throttle on Retail/Forever, and instant next-inspect dispatch upon `INSPECT_READY`. Prioritizes actively targeted players. Fixes max-range inspect dead zones by accepting either `CanInspect` or `CheckInteractDistance`. Resolves inspect frame "Scanning equipment..." deadlock by firing full `INVENTORY_READY` parameters `(guid, true, unit)`, binding `InspectFrame.unit` fallback tokens, and handling remote uncached item IDs. |
| `0D.8.0` | `2026-10-11` | **GearScore correctness — the first release whose suite asserts a GearScore *value*.** Corrects two-handed weapon weighting so standalone 2H weapons retain their full 2.0x weight (`SlotMOD = 2.0`, balancing with 1H+Shield wielders), while strictly applying the `0.5` dampening factor to Titan's Grip dual-wielding where an offhand item is equipped alongside a 2H weapon. Hardens asynchronous item loading against uncached nil returns, standardizes Hunter weapon scaling, and accurately maps item quality colour bands via `ITEM_BAND_SCALE`. |
| `0.7.9` | `2026-10-10` | **Corrects the 3D portrait on Retail and WoW Forever, and gives the tooltip border a per-client default.** The portrait strobed only on the modern pair because the modern client fires the tooltip post-calls *before* its own `Show()`, so the whole unit handler ran against a frame that had never been laid out — which turned two cosmetic defects into the visible bug. **Re-verified 2026-10-10:** stationary unit-frame hover periodic destroy/reset fixed on Retail, right-click inspect gear stripping on Retail/Forever resolved, force-inspect on hover eliminated, guildless inspect crash protected, another addon adding a tooltip line erased by line-clear fixed, redundant-parameter IDE diagnostic resolved, all 11 locales at 100% parity, and the harness passing with 51/51 tests. Also: `/tt diag` gained event counters and a silent-failure report that no Lua error handler can produce. |
| i `0.7.8` | `2026-09-29` | **First cross-engine release, and the one that replaces the Classic-only addon.** Runs unchanged on all five client families — Classic Era / SoD, TBC Anniversary, WotLK Titanforge, WoW Forever and Retail. |
| `0.7.7` | `2026-09-21` | **Initial Universal Cross-Engine Release**: Complete 1:1 architectural port across WoW Forever (`16001`), Retail Live, WotLK Classic & Titanforge, TBC Classic Anniversary, and Classic Era / SoD. |

## [1.4.3] — 2026-12-31

### Inspect Pipeline Hardening &amp; Retail Specialization Fix (`Libs/LibForeverInspector/LibForeverInspector.lua`)

- **Cross-Unit Inspect Buffer Isolation:** `INSPECT_READY` unconditionally updates `lib.lastInspectGUID`, `ClearInspectPlayer` is hooked to clear `lib.lastInspectGUID` and `inspectBufferHoldUntil`, `cacheUnitData` removes the `activeInteractiveDifferent` skip, and `errGuard.inspectPendingIsManual` + `isBlizzardInspectActive()` (checking both `InspectFrame` and `PlayerSpellsFrame:IsInspecting()`) prevent hover probes from preempting manual inspects.
- **Retail Specialization &amp; Secret-Safety:** Fixed `getModernSpecData` / `cacheUnitData` so `C_SpecializationInfo.GetSpecialization()` is treated as a 1-based specialization index on both Retail and WoW Forever; excluded shirt slot `4` from `stagedCount`; added a 120s TTL on `inspectOutOfRange` when `dist == nil`; incremented `scanTicksWithPlates` in `scanNearby`; cleared `lib.inspectRejected` on `PLAYER_ENTERING_WORLD`; cached `"player"` `ItemMixin` per slot; reused the query table in `queryTalentIcon`; and added `isSecretValue` guards on `GetActiveSpecGroup`, `HasValidInspectData`, `GetNumSpecGroups`, `IsItemDataCachedByID`, and `GetSpecializationName`.

### Tooltip, Secret-Value &amp; Client Guard Hardening (`main.lua`, `gearscore.lua`, `pawn.lua`, `diagnostics.lua`, `dashboard.lua`)

- **Safe Tooltip Refresh &amp; Callback Containment (`main.lua`):** Added `TT.safeIsUnitTooltip` and `TT.canSafelyRefreshTooltip` (validating `infoList`, `pairs(getterArgs)`, `tooltipData`, and blocking `GetLoot*`/`GetUnitAura*`/`GetUnitBuff*`/`GetUnitDebuff*`), wrapped `TooltipDataProcessor` (`AllTypes` / `UpdateUnitTooltips`) and `GameTooltip_SetDefaultAnchor` callbacks in `safeCall`, added `C_Secrets.CanCompareUnitTokens` to `TT.safeUnitIsUnit`, fixed `TT.setGearScoreMemo` secret-nil checks (`type(ilvl) ~= "nil"`), kept `guardBlizzardInspectGuildFrame` active on Retail + Forever, registered `PLAYER_SPECIALIZATION_CHANGED`, guarded `CONTAINER_OFFSET_X/Y` and `NewTicker`, and eliminated per-line closure allocations in `applyLineFont` and `isForeverLootTooltip`.
- **Scoring, Diagnostics &amp; Dashboard (`gearscore.lua`, `pawn.lua`, `diagnostics.lua`, `dashboard.lua`):** Added `pcall` + `isSecretValue` guards around item-load and diagnostic reads, routed `diagnostics.lua` `CanInspect` through `CI:CanInspect`, and skipped redundant `TT.SyncDB.GetRecord` lookups when `TT.SyncDB.IsYieldedToExtras()` is `true`.

### Core `syncdb.lua` Optimization &amp; Protocol Parity (`syncdb.lua`)

- **Lua 5.1 Budget &amp; Hot-Path Performance:** Consolidated module constants into `CFG` (`167/200` Lua 5.1 local slots, pinned `<= 175/200` in `contract_pins_test.lua`), added incremental `O(1)` `removeSyncName` eviction, and cached top-3 results in `channel.topCache`.
- **Transport, Channel UI &amp; Data Integrity:** Fixed `groupChatType()` to check `IsInGroup(LE_PARTY_CATEGORY_INSTANCE)` for `"INSTANCE_CHAT"` (keeping home raids on `"RAID"`), replaced `ChannelListMixin` mutation with a taint-safe `hooksecurefunc(ChannelFrame.ChannelList, "Update", ...)` post-hook + `ChatFrameUtil.AddMessageEventFilter`, added `StoreGear` partial non-replace `mergeGearExtraRun` slot merging, `isFutureSchema` yield, `DrainIntoExtras` copy+cleanup, `CHANNEL` probe/deadlock fixes, `PLAYER_EQUIPMENT_CHANGED` debounce, and `isOwnSender` `senderGUID` fast-false.

### Tests &amp; Docs (`TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua`, `Tests/harness/*`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`)

- Bumped Core TacoTip to `v1.4.3` (paired with **TacoTip Extras v1.6.1**), added Dashboard Changelog entry, updated `GetGroupChatType` / `syncdb.lua` slot-budget / `StoreGear` partial-merge / future-schema yield pins, and synced all project documentation.

## [1.4.2] — 2026-12-30

### Core SyncDB Gear Persistence, Arena Gating, `/tt diag` Telemetry &amp; Guild/Raid Extras Fallback (`syncdb.lua`, `main.lua`, `dashboard.lua`, `diagnostics.lua`, `Tests/harness/load_test.lua`)

- **Bounded `2,500`-Player Gear Storage (`syncdb.lua`):**
  - Added `SyncDB.GEAR_MAX_ENTRIES = 2500`, `SyncDB.GEAR_SLOTS` (matching the 17 scored equipment slots, excluding shirt `4` and tabard `19`), `SyncDB.ParseGearIDs`, `SyncDB.StoreGear`, `SyncDB.GetGear`, and `SyncDB.BuildGearFromItems` (extracting item IDs, enchant IDs, gem IDs, and cached `GetDetailedItemLevelInfo` without triggering uncached item loads).
  - Enforces the `2,500`-row cap at insert via amortized `gearState.entryCount` + lazy binary min-heap `gearState.oldestHeap` (exempting the local player's own GUID from count eviction), clamps future timestamps (`> now + 300`), rejects stale snapshots, merges equal-stamp slot gaps, and strips old `ench`/`gems`/`ils` extras on changed slots.
  - Wired `SyncDB.RecordScore` (with `main.lua` `TT.setGearScoreMemo` passing `items` to `TT.OnGearScoreComputed`) to persist gear snapshots alongside rank records.
- **Chunk-Packed `gearPacked` Persistence, Pruning &amp; Extras Drain (`syncdb.lua`, `diagnostics.lua`):**
  - Added 6-column `encodeGearRow`/`decodeGearRow` and extended `PackForSave`/`UnpackOnLoad`, `ensureUnpacked`, Forever `DefaultRealm` migration, and `PruneAllRealms` (plus `SAVED_VARIABLES_TOO_LARGE` aggressive prune) to handle both `ranks` and `gear` while preserving unrecognized-version `gearPacked` payloads untouched.
  - Updated `SyncDB.DrainIntoExtras` (`TacoTipSyncDBDrainIntoExtras`) to transfer both rank records and gear snapshots (`ench`/`gems`/`ils`) into `TacoTipExtrasRankDB`, clearing `TacoTipConfig.syncDB` only when no unrecognized packed payloads remain, and delegating `SyncDB.GetGear` to Extras when yielded.
  - Updated `SyncDB.GetStats` and `diagnostics.lua` `/tt diag` `syncDB` row to report `gearRows` and `gearPackedChunks`.
- **`G;`/`D;` Peer Gear Sync (`syncdb.lua`):**
  - Added `SyncDB.RequestGear(guid)` (`20s` per-GUID throttle, combat skip, broadcast transports only) and `G;`/`D;` payload handlers (`<= 240`-byte chunked `D;2;` replies with `20s` `(sender, guid)` cooldown and non-evicting queue admission).

- **Client-Accurate Arena Gating, Enterprise Diagnostics &amp; Guild/Raid Extras Fallback (`syncdb.lua`, `diagnostics.lua`, `dashboard.lua`):**
  - Added `SyncDB.ClientHasArena()` (`false` on WoW Forever and Classic Era, `true` on TBC Anniversary, Titanforge, and Retail) and gated `validateRecord`, `StoreRecord`, and `decodeRow` so Forever and Classic Era omit arena persistence (`0`) while keeping the 13-field `R;2` wire identical.
  - Added zero-sink `syncDiag` telemetry (`SyncDB.GetDiagnostics()`, `TT:RecordError("syncdb:" .. sub, msg)`) surfaced in `diagnostics.lua` `/tt diag` (`syncDB transport`, `ranks`, `gear`, `persistence`, `errors`, `collectProblems`, and `SyncDB module loaded` self-check) while preserving the 14-section `0.8.8` contract.
  - Added `SyncDB.FindRecordByName` (supporting Forever `"FirstName Surname"` / `"FirstName-Surname"`, `"Name-Realm"` fallback, class disambiguation, and stale-rename protection) and wired `dashboard.lua` `dashHydrateGuidScore` for both `/tt guild` and `/tt raid` alongside `TacoTipExtrasRankDB.FindRecordByName`.

### Updated `wowlua_ls` Zero-Error Sweep (`options.lua`, `dashboard.lua`, `TacoTip_Extras/*`)

- Resolved all `79` errors and `5` non-`unused-function` warnings surfaced by the updated `wowlua_ls` analyzer with zero diagnostic suppressions (`0` errors, `0` non-`unused-function` warnings, `29` `unused-function` warnings, `98.4%` type coverage across `79` classes, `2,640/3,204` annotated functions, `1,171` hidden hints; `0` first-party `lua-language-server` warnings):
  - `options.lua`: Made guaranteed methods non-optional on `TacoTipOptionsDropdown`, `TacoTipOptionsSlider`, and `TacoTipColorSwatchFrame`.
  - `dashboard.lua`: Added `TacoTipDashToggle`, `TacoTipDashSlider`, `TacoTipDashChoice`, `TacoTipDashPicker`, `TacoTipDashColorRow`, and `TacoTipDashOffsetRow` subclasses for `syncControls`, and updated `legacyBuff` discard-slot types to `any`.

### Cross-Client &amp; Retail `12.2.0` PTR Hardening (`main.lua`)

- Added `TT.CanMutateTooltipLayout(tooltip)` (`IsForbidden()` and `IsProtected() and InCombatLockdown()` checks + `pcall` wrappers) around `ClearPadding`, `SetPadding`, and `SetMinimumWidth` in `main.lua` (with zero new file-scope locals) for Retail `12.2.0` PTR (`origin/ptr2`) `IsProtectedFunction = true` forward compatibility.

### Tests &amp; Docs (`TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`)

- Bumped Core TacoTip to `v1.4.2` (alongside **TacoTip Extras v1.6.0**), added Dashboard Changelog entry, added `load_test.lua` pins for SyncDB gear storage, packing, `G;`/`D;` sync, `RequestGear`, `PruneAllRealms`, `DrainIntoExtras`, and `diagnostics.lua`, and synced all project docs.

### PR #28 Review Fixes (`main.lua`, `dashboard.lua`, `syncdb.lua`, `Tests/harness/load_test.lua`)

- **Blocked Padding Marker Preservation (`main.lua`):** `clearPowerBarPadding` now returns early without clearing `_tacoTipPaddingSet` / `_tacoTipPadding` when `TT.CanMutateTooltipLayout` blocks mutation or `pcall` fails, so out-of-combat cleanup still runs afterward.
- **Dashboard Zero-Score Fallback &amp; Raid Realm Preservation (`dashboard.lua`):** `dashHydrateGuidScore` now triggers `RankDB.FindRecordByName` / `SyncDB.FindRecordByName` even when a stored GUID row exists with `gs == 0` (preserving enrichment fields), and Raid Audit passes realm-qualified names (`whisperTarget`) for non-Forever cross-realm members.
- **SyncDB Name-Index, Realm Suffix, Gear Replacement, Self-Swap, `G;` Jitter &amp; Drain Hardening (`syncdb.lua`):** `StoreRecord` invalidates `gearState.nameIndex[realmKey]` on renames and evictions and `FindRecordByName` falls through dead buckets and verifies `-Realm` suffixes before stripping; `StoreGear` supports `replace = true` for complete captures (removing unequipped slots) and updates equal-timestamp slots/extras consistently; `captureSelfScore` includes the gear signature so same-GS/iLvl equipment swaps refresh persisted gear; inbound `G;` queries use 1–4s random jitter; and `DrainIntoExtras` retains untransferred rank/gear rows on failure.

## [1.4.1] — 2026-12-30

### Core 10,000-Player `syncdb.lua` (`R;2` Sync + Extras Handoff), Packed `TacoTipExtrasDB` Diagnostics Support &amp; Companion Extras v1.5.9 (`syncdb.lua`, `main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `profiles.lua`, `TacoTip.toc`, `Tests/harness/*`, `README.md`, `CHANGELOG.md`, `MEMORY.md`)

- **Core 10,000-Player Chunk-Packed `syncdb.lua` (`TT.SyncDB`):**
  - Added `syncdb.lua` (loaded after `dashboard.lua` in `TacoTip.toc`), providing a compact `10,000`-player per-realm store (`TacoTipConfig.syncDB`, `7`-day retention, parallel-array min-heap eviction, 200-row chunk-packed serialization on `PLAYER_LOGOUT` to prevent Lua 5.1 `constant table overflow`).
  - Wired `TT.OnGearScoreComputed` (`main.lua`) to record live scores and broadcast `TACO_GS_SYNC` `R;2` packets over `RAID`/`PARTY`/`INSTANCE_CHAT`/`GUILD`/`ttgssync` (with `isChatRestricted()`, slot `1..4` safety, `ChannelListMixin` suppression, hear-and-suppress `900s` anti-flooding, `600s` outbound dedup, and `GUILD`/`GROUP` top-2 `T` digests), while hydrating Frame-1 tooltips (`main.lua`) and Guild/Raid dashboard rosters (`dashboard.lua`).
  - Implemented full 5-client name/realm parity: WoW Forever `RegionalUniqueNamesEnabled()` two-part `(firstName, surname)` matching in `isOwnSender`, sharded `Realm-<serverID>` keys + `DefaultRealm` migration, and `recordIsSameRealm` cross-realm filtering on Era/TBC/Titanforge/Retail.
  - Automatically drains buffered rows into `TacoTip_Extras` (`TacoTipSyncDBDrainIntoExtras`) and yields (`TT.OnGearScoreComputed = nil`, `GetRecord` delegation) whenever `TacoTip_Extras` is loaded.
  - Preserved `TacoTipConfig.syncDB` across config resets (`options.lua`) and excluded it from `!TT1!` profile exports (`profiles.lua`).
- **Diagnostics &amp; Companion Sync (`diagnostics.lua`, `dashboard.lua`):**
  - Updated `diagnostics.lua` `TacoTipExtrasDB` row counting to support `ranksPacked`/`gearPacked` chunked SavedVariables alongside plain `ranks`/`gear` tables, and added a `syncDB` status row (`active` / `yielded to TacoTip_Extras`, row count, chunks, realms).
  - Ships alongside **TacoTip Extras v1.5.9** (chunk-packed SavedVariables persistence fixing Lua 5.1 `constant table overflow` on 65k–100k+ player realms, pre-logout 30-day pruning, retired unused fields, and `RankDB` hot-path optimizations).

### PR Review Fixes — Live-First Dashboard Scores &amp; SyncDB Packed-Payload Preservation (`dashboard.lua`, `syncdb.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`)

- **Dashboard Live GearScore Before Stored Fallbacks (`dashboard.lua`):**
  - Reordered `dashHydrateGuidScore` so a memo miss attempts the live `TT_GS:GetScore` calculation (self via `"player"`, otherwise when complete inspect items are available) before applying either stored score — the companion Extras record's `gs` or the `SyncDB` `sGs` fallback — and nested the SyncDB iLvl fallback inside a positive `sGs` (`main.lua:6223` parity). Companion non-score fields (peak GS, potential GS, completion, enchants, gems) still apply regardless of which score source wins. A complete Raid Audit / Guild roster inspection with an empty memo and a stored peer score now returns the live score instead of the older stored one; the stored fallbacks still answer when live calculation cannot supply a score.
- **SyncDB String Truncation at UTF-8 Boundaries (`syncdb.lua`):**
  - `sanitizeString` now truncates at a complete UTF-8 character boundary: it checks the byte after the limit, walks back over continuation bytes, and drops an incomplete leading byte, keeping complete multibyte characters whenever they fit. `RecordScore` guild names (24-byte limit) can no longer persist or broadcast a trailing incomplete character (e.g. 13×`é` now stores 12 complete characters).
- **SyncDB Delayed Reply Interval Recheck (`syncdb.lua`):**
  - The delayed `sendReply` callback in `handleInboundQuery` now rechecks the channel/group response interval (using the timestamp set by the first callback that actually replied) immediately before queuing, preserving the existing yielded-to-Extras and combat checks. Queries admitted during the same jitter window no longer queue redundant replies that could evict other messages from the 40-item send queue.
- **Core SyncDB Packed-Payload Preservation (`syncdb.lua`):**
  - `SyncDB.PackForSave` returns immediately when `ranksPacked` carries an unrecognized version, leaving the payload and live rows untouched. `SyncDB.DrainIntoExtras` clears `root.ranks` after the import loop and removes `TacoTipConfig.syncDB` only when `ranksPacked` is nil, so an undecodable packed payload survives the handoff to the companion addon. The companion's own packed-payload and future-schema preservation is documented in **TacoTip Extras v1.5.9** (`TacoTip_Extras/CHANGELOG.md`).
- **Regression Pins (`Tests/harness/load_test.lua`):**
  - Added a live-row preservation pin for unrecognized `ranksPacked`, a UTF-8 boundary truncation pin, a concurrent-query delayed-reply interval pin, and a drain pin asserting `#importedRows == drained` plus the transferred row's GUID, realm, name, PvP rank and arena before the source is accepted as deleted. The companion's live-row packed-payload pin lives in `TacoTip_Extras/Tests/harness/load_test.lua`.
- **Linter Baseline Reconciliation (`README.md`, `AGENTS.md`, `workshop.md`, `CHANGELOG.md`):**
  - Verified with `wowlua_ls check .` and reconciled every gate record to one truth: 0 errors, 28 `unused-function` warnings (0 non-`unused-function` warnings), 98.6% type coverage (72 classes, 2,543/3,106 annotated functions, 1,116 hidden hints). Historical per-release figures in older entries are left as the record of their dates.

## [1.4.0] — 2026-12-29

### Forever Unit-Identity Secret Guards, Hover Trace Hardening &amp; Quiet Progression Migration (`main.lua`, `options.lua`, `dashboard.lua`, `TacoTip.toc`, `Tests/harness/forever_tooltip_test.lua`, `Tests/harness/settings_test.lua`, `Tests/harness/options_test.lua`, `Tests/harness/load_test.lua`)

- **Forever/Retail `RefreshData()` Unit-Identity &amp; `tooltipData` Secret Guards (`main.lua`):**
  - Added `C_Secrets.ShouldUnitIdentityBeSecret` checks on `ttUnit` and `"GetUnit"` `getterArgs[1]`, plus `TT.tooltipDataReadable` (`canaccesstable`) and `isSecretValue` checks on `primaryInfo.tooltipData`, `primaryData.guid`, `primaryData.lines`, and each `line.unitToken` in `refreshUnitTooltip`, preventing `TooltipDataRules.UnitName` → `GameTooltip_UnitColor` → `UnitPlayerControlled` secret-argument errors on restricted units/maps.
  - Added regression pins in `Tests/harness/forever_tooltip_test.lua`.
- **Hardened Hover Sample Owner Lookup (`main.lua`):**
  - Wrapped `owner:GetName()` inside `TT:SampleUnresolvedUnit` with `pcall` and `isSecretValue`, preventing `Blizzard_SpellBookItem:GetName()` nil-index errors when hovering spellbook items with transient/unloaded data.
- **One-Time Upgrade Migration for Quiet Progression Defaults (`main.lua`, `options.lua`):**
  - Added `progression_quiet_migrated` migration on `ADDON_LOADED` so existing installs upgrading from pre-`1.4.0` SavedVariables disable `progression_chat` and `progression_sound` once on upgrade while preserving any subsequent user opt-in; registered `progression_quiet_migrated` in `SafeSanitizeConfig` `booleanKeys` (`options.lua`) and added migration pins in `Tests/harness/settings_test.lua`.
- **Version Bump (`TacoTip.toc`, `main.lua`, `dashboard.lua`, `Tests/harness/load_test.lua`):**
  - Bumped TacoTip `1.3.9 → 1.4.0` (`TacoTip_Extras` remains at `v1.5.8`).
- **Tooltip Strata Setting &amp; Topmost Action-Bar Fix (`main.lua`, `options.lua`, `dashboard.lua`, `Tests/harness/forever_tooltip_test.lua`):**
  - Added `tooltip_strata` (`DEFAULTS.tooltip_strata = "TOOLTIP"`, `SafeSanitizeConfig` allow-list, Dashboard Positioning picker, and Blizzard Settings dropdown) and `TT:ApplyTooltipStrata` (setting `"TOOLTIP"` + frame level `999`, with forbidden, combat-protected, and Forever loot-tooltip guards) called from `onTooltipShow`, `onGameTooltipSetDefaultAnchor`, and `ADDON_LOADED` so tooltips stay above action bars raised to `TOOLTIP` strata when dragging spells.
- **Embedded Dashboard Changelog Tab (`dashboard.lua`, `main.lua`, `options.lua`, `Tests/harness/options_test.lua`):**
  - Removed the automatic What's New login/update popup (`ADDON_LOADED` timer and `show_whats_new` auto-popup toggle) and replaced it with a dedicated **Changelog** tab at the bottom of the Dashboard sidebar (`/tt changelog` and the Dashboard footer button).

## [1.3.9] — 2026-12-28

### Non-Latin Frame Fonts (`Media/Fonts/`), Dashboard Home Sound Toggle &amp; What's New Disable Button (`Locale/koKR.lua`, `Locale/ruRU.lua`, `Locale/zhCN.lua`, `Locale/zhTW.lua`, `main.lua`, `dashboard.lua`, `Tests/harness/locale_test.lua`, `Tests/harness/options_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`)

- **Non-Latin (`koKR`, `ruRU`, `zhCN`, `zhTW`) Frame Fonts (`Media/Fonts/`):**
  - Updated all eight Character Frame and Inspect Frame font keys (`CHARACTER_FRAME_GS_TITLE_FONT`, `CHARACTER_FRAME_GS_VALUE_FONT`, `CHARACTER_FRAME_ILVL_TITLE_FONT`, `CHARACTER_FRAME_ILVL_VALUE_FONT`, `INSPECT_FRAME_GS_TITLE_FONT`, `INSPECT_FRAME_GS_VALUE_FONT`, `INSPECT_FRAME_ILVL_TITLE_FONT`, `INSPECT_FRAME_ILVL_VALUE_FONT`) in `Locale/koKR.lua` (`Media/Fonts/NanumGothic-Regular.ttf`), `Locale/ruRU.lua` (`Media/Fonts/NotoSans-Regular.ttf`), `Locale/zhCN.lua` (`Media/Fonts/WenQuanYiMicroHei.ttf`), and `Locale/zhTW.lua` (`Media/Fonts/WenQuanYiMicroHei.ttf`) so non-Latin labels use TacoTip's bundled fonts directly instead of `FRIZQT__.TTF`.
  - Added `TT.SetFrameLocaleFont` in `main.lua` as a guarded `SetFont` wrapper with `TT.bundledTooltipFonts` fallback, and wired `RefreshForeverCharacterStatsFooter`, `InitCharacterFrame`, and `InitInspectFrame` through it.
  - Extended `Tests/harness/locale_test.lua` to pin all four non-Latin locales (both native client and `enUS` + `locale_override`).
- **Dashboard Home Sound Toggle &amp; What's New Popup Button:**
  - Added an **Addon Sound Effects** toggle (`syncControls.general_sound`) to the Dashboard **General** home page under **Core Behavior**, wired to `TacoTipConfig.progression_sound` and kept in sync with the **Progression** tab toggle and `RefreshAll()`.
  - Replaced the What's New popup footer text toggle with a **Disable What's New** / **Enable What's New** flat action button (`_disableWhatsNewBtn`) that toggles `TacoTipConfig.show_whats_new` and syncs the Dashboard and Options UI.
  - Added regression pins in `Tests/harness/options_test.lua` covering both the What's New popup button and the General tab sound toggle.
- **Gear Level-Up High-Water `peakLevel` &amp; Quiet Default Alerts (`progression.lua`, `options.lua`, `dashboard.lua`, `Tests/harness/progression_test.lua`):**
  - Tracked `rec.peakLevel` (falling back to `TT:GetGearLevelInfo(rec.peakScore).level` for existing SavedVariables) in `TT:EvaluatePlayerEquipment` so `LEVEL UP!` chat alerts and fanfare only fire when reaching a strictly higher Gear Level than the character's all-time peak — stopping repeated announcements when swapping riding/Carrot gear.
  - Changed `DEFAULTS.progression_chat` and `DEFAULTS.progression_sound` in `options.lua` from `true` to `false` (and updated `progression.lua`, `options.lua`, and `dashboard.lua` checks to `== true`) so progression chat alerts and fanfare are opt-in and do not spam players by default.
  - Added regression pins in `Tests/harness/progression_test.lua` covering `progression_chat = false` and `progression_sound = false` defaults, Carrot/mount gear-swap silence, legacy `peakScore`-only migration, and genuine new-peak alerts.
- **Forever/Retail Aura-Tooltip &amp; Secret `getterArgs` `RefreshData` Guard (`main.lua`, `Tests/harness/forever_tooltip_test.lua`):**
  - Guarded `refreshUnitTooltip` (`main.lua`) against secret `ttUnit` and validated `GameTooltip:GetPrimaryTooltipInfo()` via `TT.tooltipDataReadable(primaryInfo)`, requiring a non-secret `getterName` equal to `"GetUnit"` or `"GetWorldCursor"` (blocking aura getters like `"GetUnitAuraByAuraInstanceID"`) and validating `primaryInfo.getterArgs` via `TT.tooltipDataReadable` and `isSecretValue` across every arg before any updater, `RefreshData()`, or `SetUnit()` runs.
  - Applied the same `TT.tooltipDataReadable` + `isSecretValue` guards on `primaryInfo`, `getterName` (blocking `GetUnitAura*`, `GetUnitBuff*`, `GetUnitDebuff*`), and `getterArgs` in the item-load `RefreshData` callback (`main.lua`).
  - Added regression pins in `Tests/harness/forever_tooltip_test.lua` verifying `GetUnitAuraByAuraInstanceID`, `GetUnitBuff`, secret `getterArgs`, and inaccessible `getterArgs` tables (`canaccesstable == false`) skip `RefreshData()`/`SetUnit()`, while plain `GetUnit` refreshes normally.
- **Version &amp; Docs Sync:**
  - Bumped TacoTip `1.3.8 → 1.3.9` across `TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua` (`WHATS_NEW_RELEASES`), `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, and `MEMORY.md` (`TacoTip_Extras` remains at `v1.5.8`).
- **Verification:** `wowlua_ls check .` (`0` errors, `0` non-`unused-function` warnings, `28` `unused-function` warnings, `98.8%` type coverage, `70` classes, `2,356/2,911` annotated functions, `1,039` hidden hints), `bash Tests/harness/run_all.sh` (`82/82` on `lua5.1`), and `bash Tools/verify_release.sh --worktree` PASS.

## [1.3.8] — 2026-12-28

### 98.9% Static Type Coverage, Zero First-Party LuaLS Warnings &amp; Companion Extras v1.5.8 (`main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `profiles.lua`, `progression.lua`, `gearscore.lua`, `textures.lua`, `Locale/enUS.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`)

- **Static Type Coverage &amp; Hint Knockdown (`98.3% → 98.9%`):**
  - Eliminated all `unknown-param-type` (`18 → 0`), `inject-field` (`2 → 0`), and `incomplete-signature-doc` (`1 → 0`) hints, resolved all `13` `always falsy` `nil` hints by typing `nil`-initialized locals (`inspectPendingUnit`, `inspectPendingGUID`, `ovRank`, `spName`, `itemID`, `link`, `secureCallFn`, `pGuild`) without altering runtime logic, and knocked down `unknown-local-type`/`unknown-return-type` hints (`154 → 18`) across `dashboard.lua`, `main.lua`, `diagnostics.lua`, `options.lua`, `profiles.lua`, `progression.lua`, `gearscore.lua`, `textures.lua`, `Locale/enUS.lua`, and `LibForeverInspector.lua`.
  - Cleaned up redundant `TT and` guards inside `dashboard.lua` (where `TT` is already verified non-nil at file load) while preserving every cross-client Blizzard API guard for Classic Era (`11509`), TBC Anniversary (`20506`), Titanforge (`38002`), WoW Forever (`16001`/`16002`), and Retail (`120105`/`120107`).
  - Kept `main.lua` (`178/200`) and `LibForeverInspector.lua` (`177/200`) safely below Lua 5.1's 200-local chunk ceiling.
- **Zero First-Party `lua-language-server` Warnings:**
  - Verified `lua-language-server --check . --checklevel=Warning` reports **0 errors and 0 warnings** across all first-party shipped files (root `*.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, and `TacoTip_Extras/*.lua`).
- **Companion Update — TacoTip Extras v1.5.8:**
  - Ships alongside **TacoTip Extras v1.5.8** featuring the upgraded interactive Gear Inspector popup (hover tooltips via `SetHyperlink`/`SetItemByID`, item icons, itemID-first link/iLvl resolution, Shift-click chat linking, **Sync Gear** button, and `ITEM_DATA_LOAD_RESULT` async refresh), broader `Scanner` gear persistence + live popup refresh, and `RankSync` `RankDB.GetGear` peer fallback.
- **Version &amp; Docs Sync:**
  - Bumped `1.3.7 → 1.3.8` across `TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua` (`WHATS_NEW_RELEASES`), `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`, and `MEMORY.md`.
- **Verification:** `wowlua_ls check .` (`0` errors, `0` non-`unused-function` warnings, `28` `unused-function` warnings, `98.9%` type coverage, `70` classes, `2,354/2,909` annotated functions, `1,032` hidden hints), `lua-language-server --check` (`0` warnings in first-party shipped files), `bash Tests/harness/run_all.sh` (`82/82` on `lua5.1`), and `bash Tools/verify_release.sh --worktree` PASS.

## [1.3.7] — 2026-12-26

### PR #20 Inspect-Error & Single-Pass Tooltip Refresh Fixes, Diagnostic-Disable Removal & 98.3% Type Precision (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `textures.lua`, `TacoTip.toc`, `Tests/harness/detect_test.lua`, `Tests/harness/contract_pins_test.lua`, `Tests/harness/load_test.lua`, `README.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`)

- **PR #20 fixes:**
  - `Libs/LibForeverInspector/LibForeverInspector.lua` (`inspectErrorSink`): Restored `nil` when `UIErrorsFrame:AddMessage` omits its 5th `messageType` argument (`if (argc >= 5) then messageType = select(5, ...) end`) and required `type(messageType) == "number"` before entering the inspect-refusal suppression branch (Classic Era / TBC Anniversary only), so 4-arg `SYSMSG` or addon notices pass through untouched while 5-arg `UI_ERROR_MESSAGE` inspect refusals stay suppressed.
  - `main.lua` (`refreshUnitTooltip`): Added `return nil` immediately after `GameTooltip:UpdateTooltip()` so `TacoTip_GSCallback` refreshes do not fall through into `RefreshData()` or `SetUnit()` and rebuild the tooltip twice.
  - `README.md`: Updated `SavedVariables` storage scope from per-character to account-wide, and clarified that `/tt report` generates and selects the Markdown report (press `Ctrl+C` before pasting).
- **Diagnostic-disable removal & type-precision knockdown (`98.1% → 98.3%`):**
  - Removed the last `---@diagnostic disable: redundant-parameter` / `enable` directive in `LibForeverInspector.lua` (`frame:SetScript("OnEvent", ...)`) with zero resulting warnings.
  - Knocked down `wowlua_ls` `inject-field`, `unknown-param-type`, and `unknown-return-type` hints across `main.lua` (`TacoTipNamespace` fields), `dashboard.lua`, `diagnostics.lua`, `options.lua`, `textures.lua`, and `LibForeverInspector.lua` (`69` classes, `2,310/2,863` annotated functions, `1,236 → 1,191` hidden hints, `0` errors, `0` non-`unused-function` warnings, `0` runtime `lua-language-server` warnings in first-party shipped files).
- **Tests, version & docs sync:** Added regression pins in `Tests/harness/detect_test.lua` (Classic Era 4-arg `AddMessage` under an active guard window) and `Tests/harness/contract_pins_test.lua` (`refreshUnitTooltip` `UpdateTooltip()` single-pass pin); bumped `1.3.6 → 1.3.7` across `TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua` (`WHATS_NEW_RELEASES`), `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, and `hands-up.md`.
- **Verification:** `bash Tests/harness/run_all.sh` (`82/82` on `lua5.1`), `wowlua_ls check .` (`0` errors, `28` baseline `unused-function` warnings), `lua-language-server --check` (`0` warnings in first-party shipped files), and `bash Tools/verify_release.sh --worktree` PASS. Ships alongside **TacoTip Extras v1.5.7**.

## [1.3.6] — 2026-12-26

### Power-Bar Event Fix, 98.1% Static Type Coverage, Zero Runtime LuaLS Warnings & Surfaced Nil/Type Guards (`main.lua`, `dashboard.lua`, `diagnostics.lua`, `options.lua`, `profiles.lua`, `progression.lua`, `gearscore.lua`, `textures.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`)

- **`TacoTipPowerBar` event payload fix (`f6776ba`, `main.lua`):** Corrected `TacoTipPowerBar:SetScript("OnEvent", ...)` to read `select(2, ...)` (the `unitTarget` argument of `UNIT_POWER_UPDATE` / `UNIT_DISPLAYPOWER`, verified on `origin/classic_anniversary` `UnitDocumentation.lua:2694-2699, 3008-3014`) instead of the event name.
- **Static typing & cross-LSP contracts (`90.1% → 98.1%`, `0` runtime `lua-language-server` warnings in first-party shipped files):** Added `TacoTipNamespace` (initializing `TT = { ev = {} }` across `main.lua`, `options.lua`, `gearscore.lua`, `textures.lua`), `TacoTipRGBColor`, `TacoTipProgressionSnapshot`, and `LibForeverInspectorQueueItem` classes (`55 → 69` classes across workspace), annotated `TT` across all 8 root modules, typed `tooltipLeftLineCache`/`tooltipRightLineCache`, `GetTalentInfo`, `Detours`, `inspectOutOfRange`/`inspectTimedOut`, and all remaining callbacks/comparators (`88 → 0` `incomplete-signature-doc` hints, `2,834 → 1,236` hidden hints, `2,303/2,854` annotated functions).
- **Surfaced runtime & nil/type fixes:**
  - `main.lua`: Guarded `avg_ilvl` against `nil` concatenation in wide-tooltip GearScore/iLvl line formatting (`tostring(avg_ilvl or 0)`), narrowed `r, g, b` channel fallbacks before `left:SetTextColor`, narrowed `itemID` in `TT.RequestItemDataThrottled` and `quality` in `TT:GetItemQualityBorderColor`, guarded `seqMap = TT._lastItemsRevSeq or {}` in `_lastItemsRev` eviction sort, cast `samples` in `recordUnresolvedSample`, and cast `WorldFrame` in `TT:GetMouseFocus()`.
  - `diagnostics.lua`: Guarded `TT.ev` before reading `TT.ev.resolveTooltipUnitLastCause`.
  - `profiles.lua`: Narrowed `PreviewProfileImport` (`type(parsedOrErr) ~= "table"`) and `UndoProfileImport` (`not backup`) before field access.
  - `dashboard.lua`: Guarded `updateDashboardSyncProgress` as callable before invoking on sync trigger, and coerced `TacoTipConfig.shaman_blue ~= false` to a plain boolean for `createGridPillToggle`.
  - `LibForeverInspector.lua`: Narrowed `detours` and extracted `detourHook` outside `pcall` in `installInspectErrorSuppressor`, guarded `noteInspectTimeout(timedOutGUID)` on non-nil `timedOutGUID`, guarded `inspectGameMessageInfo` in `inspectGameMessageInfoSink`, normalized `requestNotifyInspect` error returns to `boolean, string?`, and narrowed `activeSpecID` in `getModernSpecData`.
- **TBC Anniversary (`origin/classic_anniversary`) + WoW Forever (`origin/forever`) API audit:** Verified all touched Blizzard APIs (`UNIT_POWER_UPDATE` payload `(unitTarget, powerType)` / `UNIT_DISPLAYPOWER` payload `(unitTarget)` — `UnitDocumentation.lua`, `GetGameMessageInfo`, `C_Sound.PlayVocalErrorSound`, `UIErrorsFrame` error sink, `C_Item.GetItemQualityColor`/`IsItemDataCachedByID`/`RequestLoadItemDataByID`, `BackdropTemplateMixin:SetupTextureCoordinates`, `GetMouseFoci`, `C_Secrets.CanCompareUnitTokens`, `C_SpecializationInfo.GetSpecialization`) directly in the local `/home/sam/wow-ui-source` checkout on `origin/classic_anniversary` (2.5.6) and spot-checked on `origin/forever` (1.60.1)`; preserved all defensive runtime API/nil checks.
- **Version & docs sync:** Bumped TacoTip `1.3.5 → 1.3.6` across `TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua` (`WHATS_NEW_RELEASES`), `Tests/harness/load_test.lua` pins, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, and `hands-up.md`.
- **Verification:** `wowlua_ls check .` (`0` errors, `0` non-`unused-function` warnings, `28` `unused-function` warnings, `98.1%` type coverage, `69` classes, `2,303/2,854` functions annotated, `1,236` hidden hints), `lua-language-server --check` (`0` runtime warnings in first-party shipped files; warnings remain only in `Tests/` harnesses and untouched vendored `Libs/`), `bash Tests/harness/run_all.sh` (`82/82`), and `bash Tools/verify_release.sh --worktree` PASS. Ships alongside **TacoTip Extras v1.5.6**.

## [1.3.5] — 2026-12-25

### 90.1% Static Type Coverage, Cross-File Contracts & Surfaced Nil/Secret Guards (`dashboard.lua`, `main.lua`, `options.lua`, `diagnostics.lua`, `progression.lua`, `profiles.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`)

- **Cross-file contracts & structural completeness (`options.lua`, `gearscore.lua`, `main.lua`, `progression.lua`):** Added `TacoTipConfig` (covering `DEFAULTS`, `custom_pos`, `conf_version`, `recentCache`, `progression`, `minimap`), `TacoTipGearScore` (`TT_GS`), and `TacoTipPowerBar` (`StatusBar` subtype with `Update`, `updateTicker`, `_tacoTipUnit`, `_tacoTipAnchorY`); added missing `charKey` field on `TacoTipProgressionRecord`.
- **Module-wide typing pass (`dashboard.lua`, `main.lua`, `options.lua`, `diagnostics.lua`, `progression.lua`, `profiles.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`):** Annotated 180+ local helpers, widget builders, sort comparators, and callbacks without altering any GearScore formula, wire format, timing constant, or SavedVariables shape, and without adding file-scope locals to `main.lua`.
- **Surfaced nil, index & secret guards:**
  - `main.lua`: guarded `TT:SaveRecentInspectEntry` against nil/empty `guid`, guarded `TacoTipPowerBar:Update` calls, isolated `pvpToken` secret comparisons into a local variable, added nil guards in `retryLedgerDue`, `noteRetryLedger`, `setGearScoreMemo`, `setPawnScoreMemo`, `refreshUnitTooltip`, `applyFriendsTooltipLineFont`, and `dataPipelineActive` boolean normalization.
  - `dashboard.lua`, `diagnostics.lua`, `gearscore.lua`, `progression.lua`, `textures.lua`: narrowed `renderRelease(idx)`, guarded `diagRow` status and `TacoTipDiagSection.rows`/`notes`, guarded `queueItemLoad` `item`, guarded `matchesPlayerEquippedSnapshot` and `isUsableIdentityPart` in `progression.lua`, and narrowed `locale` in `ttFilterFontList`.
- **Version & docs sync:** Bumped TacoTip `1.3.4 → 1.3.5` across `TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua` (`WHATS_NEW_RELEASES`), `Tests/harness/load_test.lua` pins, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, and `hands-up.md`.
- **Verification:** `wowlua_ls check .` (`0` errors, `25` baseline warnings — `0` in main TacoTip root `*.lua`, `90.1%` type coverage, `55` classes, `2,207/2,769` functions annotated, `2,834` hidden hints), `bash Tests/harness/run_all.sh` (`82/82`), and `bash Tools/verify_release.sh --worktree` PASS. Ships alongside **TacoTip Extras v1.5.5**.

## [1.3.4] — 2026-12-24

### Static Type Safety, `wowlua-ls` Annotations & Surfaced Fixes (`LibForeverInspector.lua`, `main.lua`, `diagnostics.lua`, `dashboard.lua`, `options.lua`, `progression.lua`, `profiles.lua`, `pawn.lua`, `textures.lua`, `gearscore.lua`, `.wowluarc.json`, `TacoTip.toc`, `Tests/harness/load_test.lua`, `README.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`)

- **`LibForeverInspector` typing & safety (`Libs/LibForeverInspector/LibForeverInspector.lua`):** Added `@class` / `@field` definitions (`LibForeverInspector`, `LibForeverInspectorCaps`, `LibForeverInspectorInspectStats`, `LibForeverInspectorForeverTree`, `LibForeverInspectorForeverGroupEntry`, `LibForeverInspectorForeverTalentData`, `LibForeverInspectorCacheEntry`, `LibForeverInspectorRecentEntry`, `LibForeverInspectorNamePlate`), `@flavor-narrows` on `IsRetail`/`IsForever`/`IsClassic`/`IsTBC`/`IsAnniversary`, and `@param`/`@return` annotations across all public `lib:` methods and internal helper functions (cutting `unknown-param-type` from 121 to 31). Separated `ft` vs `ft.entries` secret/nil checks in `cloneForeverTalents`, simplified `storedDist`/`dist` nil narrowing in `isInspectCoolingDownImpl`, added `tonumber()` fallback on legacy flat `talentPoints` in `GetTalentPoints`, and added explicit `---@type string?` on `targetUnit`/`unit` locals.
- **Core TacoTip typing & nil/method-call fixes (`main.lua`, `diagnostics.lua`, `dashboard.lua`, `options.lua`, `progression.lua`, `profiles.lua`, `pawn.lua`, `textures.lua`, `gearscore.lua`):**
  - Added `@class` definitions (`TacoTipTooltipFrame`, `TacoTipLineFontString`, `TacoTipDiagRow`, `TacoTipDiagSection`, `TacoTipDiagVerdict`, `TacoTipDiagnosticReport`, `TacoTipGearLevelInfo`, `TacoTipTrophyDefinition`, `TacoTipProgressionRecord`, `TacoTipProfileExportMeta`, `TacoTipProfilePreview`) and completed missing/any fields on `tacoTipTooltipState`, `TacoTipDragButtonFrame`, `TacoTipColorSwatchFrame`, and `TacoTipFlatFrame` (`_grid`, `_gridWidth`, `_badge`, `_pill`, `_progressFill`, `_valueEditBox`, `_track`, `_tag`, `_title`, `_desc`, `_renderRelease`, `_refreshAutoToggle`, `_verBtns`, `_relIdx`, `_selectedVerIdx`).
  - Annotated public `TT.*`/`TT:*`, `TT_GS:*` (comments only, zero formula changes), `TT_PAWN:*`, `TacoTip_GSCallback`, and `TacoTip_CustomPosEnable` signatures, plus `---@type boolean` / `---@type string?` on literal-initialized locals in `dashboard.lua`.
  - Fixed `CI.IsRetail()` / `CI.IsForever()` / `CI.IsUnknown()` dot-calls to `:` method calls (`CI:IsRetail()`, `CI:IsForever()`, `CI:IsUnknown()`) in `diagnostics.lua:collectProblems`.
  - Guarded `self.def` in `dashboard.lua` trophy `OnLeave`, nil-guarded What's New card fields (`_tag`, `_title`, `_desc`), tightened `GetUnitData`/`GetForeverTalentData` nil guards in `main.lua`, `dashboard.lua`, and `pawn.lua`, and added `qg or 1, qb or 1` fallback on `cTbl` item-border assignment in `main.lua`.
- **Config, version & docs (`.wowluarc.json`, `TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `AGENTS.md`, `workshop.md`, `hands-up.md`):** Removed duplicate `"type-mismatch"` entry in `.wowluarc.json`; bumped version `1.3.3 -> 1.3.4` across TOC, runtime fallbacks, `WHATS_NEW_RELEASES`, `load_test.lua` pins, README, CHANGELOG, and workshop docs.
- **Verification:** `wowlua_ls check .` (`0` errors, `0` warnings in main TacoTip + `LibForeverInspector`, `72.7% -> 76.8%` coverage, `10 -> 38` classes, `6,479 -> 5,481` hidden hints), `LUA=lua5.1 bash Tests/harness/run_all.sh` (`82/82`), and `bash Tools/verify_release.sh --worktree` PASS. Ships alongside **TacoTip Extras v1.5.4**.

## [1.3.3] — 2026-12-22

### WoW Forever 1.60.2 PTR & Town Load (`TacoTip.toc`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `dashboard.lua`)

- **Forever PTR interface `16002` (`TacoTip.toc`):** `## Interface` now lists `16002` alongside `16001` (ascending: `11509, 20506, 38002, 16001, 16002, 120105, 120107`). The 1.60.2 PTR (`origin/forever_ptr`, version 1.60.2.71567) changed only a secret predicate on `UnitFullName`/`UnitNameUnmodified`; retail PTR is still 12.1.7 (`120107`).
- **First proximity scan on zone-in (`Libs/LibForeverInspector/LibForeverInspector.lua`):** the `PLAYER_ENTERING_WORLD` handler now calls `lib.ScanNearby()` right after the queue tick, so the first town sweep starts immediately instead of waiting up to `lib.scanInterval` (2s) for `scanTicker`. All existing guards (combat, `InspectFrame`, hover grace, queue depth, missing nameplate API) still apply.
- **Per-render dedupe (`main.lua`):** `onTooltipSetUnit` computes `safeUnitIsPlayer(tooltipUnit)` once per render and reuses it across the player branches; `TT._formatPlayerIdentityAndIcons` reuses its first `UnitClass` answer for the class icon instead of calling `UnitClass` again; and `getHostileDifficultyColor` memoizes its result per render generation so the level-colour line and the identity formatter share one `UnitCanAttack`/`UnitIsPlayer`/`UnitLevel` chain.
- **What's New entry (`dashboard.lua`):** `WHATS_NEW_RELEASES` gained a `1.3.3` head entry.

### Known issues / open decisions

- **In-game verification:** Pending on WoW Forever (`16001` / `1.60.2` PTR); all offline Lua 5.1, `wowlua_ls`, and `--worktree` release gates pass.

### Automated Verification

- Offline gates: main `run_all.sh` (`lua5.1`), Extras `run_all.sh` (`LUA=lua5.1`), `wowlua_ls check .` (`0` errors, `<= 6` baseline Extras warnings), and both `--worktree` release verifiers PASS. Ships alongside **TacoTip Extras v1.5.3**.

## [1.3.2] — 2026-12-22

### Core Inspect, GearScore, Pawn & Textures (`LibForeverInspector.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`)

- Reclaimed Lua 5.1 simultaneous local-variable headroom in `LibForeverInspector.lua` (`32/60` max upvalues; 177 slots at final verification), hoisted static token/equality helpers, folded the inspect-error suppressor state into one `errGuard` table, and cached per-slot `ItemMixin` wrappers. Restored the Forever talent accessor aliases and the suppressor/`CanInspect` rationale comments; the broad Forever-only `__index` metatable stays removed.
- Migrated `tryScanPlate` to `C_NamePlate.GetNamePlates()` with `_G.GetNamePlates` fallback and `IsForbidden()`/`isSecretValue(unit)` guards; fixed live `"mouseover"` preemption in `doInspectInternal`; guarded `GetNumTalentsByClass`/`GetTalentInfoByClass` against nil `talents_table`; and fixed Forever secret-value guard orderings (`type(v) == "nil"` / `isSecretValue`) while keeping Forever (Camelot) vs. Retail specialization/talent paths strictly separate. Clarified that bare achievement-point globals are nil on Camelot (Legacy Challenges/`C_Traits` currency instead) and Classic Era/Anniversary, so Forever achievement points remain unset rather than borrowing Retail behaviour.

- Unconditionally registered `localeLoader` in `gearscore.lua` until `TacoTipApplyLocale()` completes, guarded `RequestLoadItemDataByID`/`GetItemInfo` and `mainHandItem`/`offHandItem` methods, aligned 6-return secret arity, and guarded `ContinueOnItemLoad` synchronous re-entrancy (`cb_table.queuing` + `queuedAny`) in both `gearscore.lua` and `pawn.lua`.
- Updated `FACE_SCRIPT_COVERAGE` in `textures.lua` (`2002.ttf`/`2002b.ttf`/`k_pagetext.ttf`), tightened UTF-8 Hangul/CJK ranges, memoized `normalizedFacePaths`, and guarded `DetectScripts`/`GetScriptFontPath`.

### Tooltip Pipeline & Diagnostics (`main.lua`, `diagnostics.lua`)

- Added `TT.GetFullUnitName(unit)` (strictly gated on `RegionalUniqueNamesEnabled() == true`) and wired it across unit identity, Target-of-Target, `restrictedUnitNameKey`, and `diagnostics.lua`.
- Fixed `TacoTipPowerBar` `IsShown()` cleanup on `OnTooltipCleared`, added `TooltipDataProcessor.AllTypes` cleanup for non-unit/non-item tooltips, fixed `tooltip_delay >= 0.2s` unit-frame starvation (including comparing the periodic re-drive against `state.currentUnitToken`), restored shifted `wideAnchorLeft` on `keepModel == true` without ever anchoring a line to itself, prevented `show_pvp_icon` from mutating guild names, skipped `self.IsEmbedded == true` in `itemToolTipHook`, hooked `ItemRefShoppingTooltip1/2`, and fixed `applyLineFont` lazy fallback closure.
- Hardened secret-aspect reads (`GetMinimumWidth`, `GetScale`, `GetFrameLevel`, `GetAlpha`, `CanSetUnit`/`SetUnit`, `GetGuildInfo`, `InspectFrame.unit`, `p3:GetAlpha()`), separated `portraitSetFailedRestricted`, and fixed `TT:FormatDiagnosticJSON` (`status`/`healthy`/`severity`/`summary` + quoted `"error"`).

### Options, Dashboard, Progression, Profiles & Packaging (`options.lua`, `dashboard.lua`, `progression.lua`, `profiles.lua`, `.gitattributes`)

- Preserved `progression`, `recentCache`, `last_seen_changelog`, and `locale_override` in `resetCfg()`, wired `optionsFrame.Refresh` and clean 1-arg `OnDefault` handlers, added NaN/inf/range validation in `SafeSanitizeConfig` (including whitelisting both `custom_pos` anchor names so a corrupt/imported anchor cannot reach `SetPoint`), wrapped `buildRootPage()` in a scroll container, synced `/tt reset`/`/tt default`/`/tt anchor`/`/tt help`, and added `v1.3.2` to `WHATS_NEW_RELEASES`.
- Fixed Dashboard scrollbar/slider `OnHide` drag cleanup, empty `GetRealmName()` on Forever, debounced Leaderboard/Guild search, hardened `dashCanReadUnitAuras`, fixed `dashInferRaidRole` (`Death Knight`/`Demon Hunter`), fixed Raid Audit `SPEC/CLASS`, limited in-game `What's New` to the newest five releases (`VER_VISIBLE_COUNT = 5`), and deferred `RefreshDiagnostics()` to active tab.
- Updated `progression.lua` with `GetRealmID()` Forever realm key, fixed `first_steps` & `purple_reign` trophies for 2H (`slot 17` skip) & Retail (`slot 18` skip), guarded partial score/timeline commits when `hadUncachedSlot`, synced `profiles.lua` `refreshAfterProfileChange`, and added `export-ignore` for `/tt.tga` and unused font assets in `.gitattributes`.

### Known issues / open decisions

- **In-game verification:** Pending on WoW Forever (`16001` / `1.60.2` PTR) and Retail (`120105` / `120107`); all offline Lua 5.1, `wowlua_ls`, and `--worktree` release gates pass.

### Automated Verification

- Offline gates: main `run_all.sh` (`lua5.1`), Extras `run_all.sh` (`LUA=lua5.1`), `wowlua_ls check .` (`0` errors, `<= 6` baseline Extras warnings), and `Tools/verify_release.sh --worktree` PASS. Ships alongside **TacoTip Extras v1.5.2**.

## [1.3.1] — 2026-12-20

### Diagnostics Accuracy (`diagnostics.lua`, `main.lua`, `Tests/harness/load_test.lua`)

- **Socket capability probe (`diagnostics.lua`):** `DIAG_CAPABILITIES` listed only the bare `GetItemStats` global. On the mainline family item stats are namespaced (`C_Item.GetItemStats`; `ItemDocumentation.lua`, `Namespace = "C_Item"`, documented on `origin/forever` and `origin/live`), and absent entirely on the three classic branches, so the report flagged the mainline clients as missing an API they have. The two spellings are now one CAPABILITY (`DIAG_CAPABILITY_ALTERNATIVES`): it is reported missing only when NEITHER form exists, so a client with one form never sees the other listed absent. The `Scanner.lua` socket gates are untouched deliberately: widening them would change player-visible Retail Potential GS / Delta / Completion, which is out of scope.
- **Unit resolution rate (`main.lua`, `diagnostics.lua`):** the row is labelled "unit resolution rate" but passed `failed` as the numerator, so a perfectly healthy session read `0.0% (0 of N)`. Worse, `unitRender` counted every callback, including ones that resolved nothing (restricted identity, hidden tooltip, unresolved guid), so `renders - failed` still overstated. `unitRender` now counts only callbacks that actually resolved a unit, a new `unitUnresolved` counts the rest, and the rate is resolved ÷ all callbacks (`warn` while anything is unresolved). `resolveTooltipUnitFailed` and `unitRestricted` remain as subsets that explain why. The pin now drives `8 resolved + 2 unresolved` and expects `80.0% (8 of 10)`, plus a 100% case.
- **Gear row count:** `TacoTipExtrasDB.gear` is `[realmKey][guid] = row` (see `RankDB.GetGear`), so `diagCountKeys(extrasDB.gear)` reported realm buckets as gear rows. The row now sums the inner rows per realm and names both figures: `schema=2, N rank rows, M gear rows across K realm(s)`. A pin sets up two realms with 2 + 3 rows and expects `5 gear rows across 2 realm(s)`.
- **Sibling sweep:** the other `diagRate` call sites (gs-callback miss rate, portrait pipeline) and the remaining `diagCountKeys` uses were checked for the same numerator/denominator inversion or bucket-vs-row mistake; none found.

### Automated Verification

- Offline gates: main `82/82` (`lua5.1`), Extras `14/14` (`LUA=lua5.1`), `wowlua_ls check .` `0` errors / `6` warnings (baseline held), both `--worktree` verifiers PASS. In-game verification pending. Companion **TacoTip Extras v1.5.1** ships alongside.

## [1.3.0] — 2026-12-20

### Deep-Audit Defect Fixes (`pawn.lua`, `options.lua`, `dashboard.lua`)

- **Pawn secret-value guard (`pawn.lua`):** `TT_PAWN:GetScore` tested `unitorguid == "player"` on the raw argument before any secrecy check. The comparison now tests `type(unitorguid) == "string" and not isSecretValue(unitorguid)` first, exactly like the `safeUnitIsUnit` branch that follows it.
- **Dashboard family label tokens (`options.lua`):** `getClientFamilyDisplayLabel()` compared `CI.family` against branch names (`classic_era`/`classic_anniversary`/`classic_titan`/`live`) that `LibForeverInspector` never emits (it emits `classicEra`/`tbc`/`titanforge`/`forever`/`retail`), so TBC Anniversary and Titanforge headers showed the raw token. The label now matches the inspector's real tokens (branch names kept as harmless fallbacks).
- **Negative comma formatting (`dashboard.lua`):** `dashFmtComma` counted the minus sign in `#s`, shifting the first thousands group (`-123456` → `-,123,456`). Digits are now grouped unsigned with the sign re-attached.

### Automated Verification

- Offline gates: main `82/82` (`lua5.1`), Extras `14/14` (`LUA=lua5.1`), `wowlua_ls check .` `0` errors / `6` warnings (baseline held), both `--worktree` verifiers PASS. In-game verification pending. Companion **TacoTip Extras v1.5.0** ships alongside.

## [1.2.9] — 2026-12-19

### WoW Forever Regional Name Gate, Progression Migration & Dashboard KPI Optimization (`dashboard.lua`, `progression.lua`)

- **Strict `dashIsForeverRegionalNames()` Gate (`dashboard.lua`):** Kept two-name handling strictly gated on `RegionalUniqueNamesEnabled() == true` (returning `false` when `RegionalUniqueNamesEnabled()` returns `false`, is absent, errors, or returns a secret value, with no `CI:IsForever()` fallback), while preserving surname joining for Raid Audit (`collectUnitEntry`) and Guild Roster (`dashFormatMemberName`) whenever the helper returns `true`.
- **Dashboard Filtered KPI Optimization (`dashboard.lua`):** `refreshLeaderboardData()` now reads `rankDB.GetEligibleRowCount()` for the filtered total KPI instead of issuing a second `GetLeaderboard` call.
- **Nonempty-Realm `firstName-realm` Migration & Strict `charGUID` Ownership (`progression.lua`):** `TT:GetPlayerProgression()` now captures `realm` from `getProgressionCharKey()` and falls through to `firstName .. "-" .. realm` (when `realm` is nonempty and distinct from `key`/`playerName`) and bare `firstName` whenever no earlier candidate was accepted (including when a full-name candidate fails its ownership check), applying the same GUID/gear ownership checks and allowing equipped-gear fallback matching only when `charGUID == nil` so a conflicting `charGUID` never migrates.
- **Automated Verification (`Tests/harness/progression_test.lua`, `Tests/harness/load_test.lua`):** Added nonempty-realm (`"ForeverPvP"`) `firstName-realm` migration, conflicting-`charGUID` rejection, and rejected-full-name fall-through pins; updated `load_test.lua` version pins to `1.2.9`. Companion **TacoTip Extras v1.4.9** ships alongside with CPU spike &amp; open-UI lag elimination.

## [1.2.7] — 2026-12-18

### Dashboard Sidebar & Per-Character Progression (`dashboard.lua`, `progression.lua`, `main.lua`)

- **Fixed Dashboard Sidebar Button Overlap (`dashboard.lua`):** Computed `sideDivY` and `bottomStartY` from the actual top tab count (`10` when `TacoTip_Extras` is loaded, `9` otherwise) so `Diagnostics`, `Community`, and `Reset Defaults` never overlap `Guild` or `Leaderboard`.
- **Fixed Per-Character Progression Isolation & Safe Legacy Migration (`progression.lua`):** Guarded `UnitName("player")`, `GetRealmName()`, `GetNormalizedRealmName()`, and `UnitGUID("player")` with `pcall` + secrecy checks; early nil-identity loads return a transient record instead of writing `"Default-Character"` into `TacoTipConfig.progression`; transient fallback keys (`GUID` / `name` / bare `firstName`) and legacy `"Default-Character"` migrate only when `charGUID` matches or (when `charGUID == nil`) when at least `2` **distinct** equipped item links matching at least half of snapped slots prove ownership (never overriding a known non-matching `charGUID` and rejecting duplicate ring links); and empty placeholder records created before `UnitGUID("player")` resolved can still recover legacy progression once the GUID matches.
- **Debounced & Retried Gear Snapshotting (`progression.lua`, `main.lua`, `dashboard.lua`):** Added `TT:SchedulePlayerEquipmentEvaluation(isSilent)` to debounce rapid slot swaps, preserve non-silent upgrade logging, pre-warm uncached player items, and retry on `{ 0.5, 1.0, 2.0 }s` when `GetScore("player")` initially returns `0`; `EvaluatePlayerEquipment` skips overwriting slots with `0` while items are uncached; and opening `/tt` no longer passes `isSilent = true` when a character already has a baseline snapshot.

### WoW Forever Two-Name (`firstName`, `surname`) Contract (`progression.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `dashboard.lua`)

- **Verified `RegionalUniqueNamesEnabled()` Gating:** Per `origin/forever` `Blizzard_FrameXMLUtil/Camelot/NameUtil.lua:4-12` and `UnitPopupUtils.lua:128-129`, `UnitName(unit)` returns `(firstName, surname)` (not `(name, realm)`) strictly when `RegionalUniqueNamesEnabled() == true` (no `CI:IsForever()` fallback in `dashIsForeverRegionalNames()`), joined with `Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR` (`" "`). Classic Era, TBC Anniversary, Titanforge, and Retail keep `(name, realm)` unchanged.
- **Full Name Preservation:** Updated `getProgressionCharKey()` (`progression.lua`), `cacheUnitData` (`LibForeverInspector.lua`, keeping `data.realm` clean instead of storing `surname`), `dashFormatMemberName` (preserving surnames on `"FirstName-Surname"` while still stripping realm from `"FirstName Surname-RealmName"`), and Raid Audit `UnitName` display/whisper targets (`dashboard.lua`).

### Inspect Pipeline, Latency & Performance (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `gearscore.lua`)

- **Eliminated Manual Inspect Double-Fire & Phantom Pending (`LibForeverInspector.lua`):** Deduplicated back-to-back `InspectFrame_Show` + `InspectUnit` triggers (`0.15s` window), verified `InspectFrame` acceptance (`shown` / `unitMatch`) **before** recording `lastBlizzInspectTriggerGUID`/`lastBlizzInspectTriggerAt` (so a rejected/hidden `InspectUnit` call never suppresses a valid follow-up trigger), and stopped re-arming pending state when `isCacheFresh(cached)` is already true.
- **In-Flight Inspect Deduplication & Preemption Isolation (`LibForeverInspector.lua`):** `doInspectInternal` returns `true` immediately when `inspectPendingGUID` is already in flight for the same unit; late `INSPECT_READY` events from preempted background scans no longer overwrite `lib.lastInspectGUID` or arm `inspectBufferHoldUntil` over an active interactive inspect.
- **Incomplete Retry Optimization & Zero-Delay Hover Popups (`LibForeverInspector.lua`, `main.lua`):** Incomplete `cacheUnitData` retries skip redundant Classic/Forever talent/achievement reads and `TALENTS_READY` broadcasts until completion; `readInspectGroupPoints` reuses a single query table; `PlayerGUIDToUnitToken` uses pre-allocated `RAID_TOKENS`/`PARTY_TOKENS`; `scanNearby`/`scanNearbySlice` yield while `InspectFrame:IsShown()`; `TacoTip_GSCallback` (`lateRefreshPendingGS`) and `INVENTORY_READY` (`becameComplete`) bypass the `0.25s` `REFRESH_WINDOW` deferral so GearScore pops up immediately while preserving burst coalescing; `SaveRecentInspectEntry` and `WarmGearItemDataPaced` skip duplicate same-tick work; `TacoTipMouseAnchor` disarms `OnUpdate` when `GameTooltip` is hidden; and `gearscore.lua` delegates item-load throttling to `TacoTip_RequestItemDataThrottled` with a bounded 256-entry fallback table.

### WoW Forever Secret-Value Safety, Syntax & Packaging (`LibForeverInspector.lua`, `main.lua`, `gearscore.lua`, `.gitattributes`)

- **Secret-Value Guards:** Replaced raw `==` on `rawget(owner, "unit")` (`main.lua`) and `lib.lastInspectGUID` (`LibForeverInspector.lua`) with `safeEquals`, nested `isSecretValue(uName)` narrowing in `cacheUnitData` for `wowlua_ls`, guarded `info.rank` before `tonumber` in `readInspectGroupPoints`, and `pcall`/secret-guarded `GUIDIsPlayer`, `UnitIsPlayer`, and `PlayerEnglishClass` in `gearscore.lua`.
- **Syntax & Release Packaging:** Removed a stray `nts` typo on a comment line in `LibForeverInspector.lua:5358` (`luac5.1 -p` `SYNTAX OK`), and added `/logo4.jpeg export-ignore` to `.gitattributes` so `Tools/verify_release.sh --worktree` passes cleanly.

### Automated Verification (`Tests/harness/progression_test.lua`, `Tests/harness/load_test.lua`)

- Added regression pins for Forever empty-realm character isolation, nil-identity transient records, `SchedulePlayerEquipmentEvaluation` retry after `0` score, `name` → `name-realm` migration, `Default-Character` ownership-gated migration (rejecting single shared items, duplicate ring links, and known non-matching `charGUID`; recovering empty placeholders once GUID arrives), unowned name-only rejection, Forever two-name `(firstName, surname)` isolation, and bare `firstName` ownership-gated migration. Offline gates: main `82/82` (`lua5.1`), `wowlua_ls check .` `0` errors / `6` warnings (`0` in main TacoTip + `LibForeverInspector`), `verify_release.sh --worktree` PASS.

## [1.2.5] — 2026-12-16

### Group & Raid Readiness Audit (`/tt raid`) (`dashboard.lua`, `options.lua`, `main.lua`)

- **New Raid Audit Dashboard Tab:** Added a dedicated **Raid Audit** tab (`id = "raid"`) to `/tt` along with `/tt raid` (aliases `/tt group`, `/tt audit`) slash-command forwarding in `options.lua`.
- **Role & Readiness KPIs:** Displays 4 summary cards (**Roster Size**, **Average GearScore** + **Average iLvl**, **Role Breakdown** for Tank/Healer/DPS, and **Readiness / Missing Enhancement** count).
- **Sortable & Filterable 40-Man Roster:** Provides `All`, `Tank`, `Healer`, and `DPS` role filter pills, clickable column sort headers, a 12-row scrollable roster with `(You)` lime highlight, secret-safe `TT.getGearScoreMemo` fast-path lookups (memoizing positive remote results without re-scanning all 18 slots per member), and WoW Forever Camelot talent-tree formatting (`CI:GetForeverTalentData`).
- **One-Click Actions & Export:** Added combat-guarded **`Inspect Missing`** to enqueue uninspected party/raid members into `LibForeverInspector`, **`Copy Summary`** opening a scrollable multi-line Discord/Markdown export modal (`eb:SetHeight(math.max(260, #lines * 15))`), and live `0.25s`-throttled refresh hooks on `INVENTORY_READY`, `TALENTS_READY`, `GROUP_ROSTER_UPDATE`, and talent/spec change events (`TT.RefreshRaidAuditDashboard`).

### Inspect Pipeline, 0ms Hover Fallback & Forever Event Invalidation (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`)

- **Active Hover Preemption over Group Pre-Scans:** Widened `isScanPendingPreemptable` in `LibForeverInspector.lua` so an active `mouseover` hover preempts in-flight `party%d+` and `raid%d+` background pre-scans (in addition to `nameplate%d+`) once `INSPECT_DELAY` has elapsed.
- **Early Item Pre-Warming on Incomplete `INSPECT_READY`:** Inside `cacheUnitData`, already-resolved staged item IDs (skipping slot 4) are warmed immediately via `_G.TacoTip_RequestItemDataThrottled` during incomplete `INSPECT_READY` retries, and `INVENTORY_READY` calls `TT:WarmGearItemDataPaced(guid)` when `show_gs_player` is enabled so item data loads in parallel before the next tooltip render.
- **0ms Frame-1 `RankDB` Hover Fallback (`main.lua`):** When `gearscore == 0` on a non-self hover and `TacoTipExtrasRankDB.GetRecord(guid)` already holds a cached score, TacoTip renders the stored GearScore and rounded integer iLvl (`math.floor(recIlvl + 0.5)`) on Frame 1 while live inspection runs in the background (without poisoning `TT.setGearScoreMemo`).
- **Remaining-Window Trailing Refresh:** Tightened `TT.schedulePendingUnitRefresh` to wait only `math.max(0.05, REFRESH_WINDOW - (now - (state.lateRefreshAt or now)))`, eliminating unnecessary tail latency after staggered item arrivals.
- **WoW Forever Spec & Talent Cache Invalidation:** Registered `TRAIT_CONFIG_UPDATED`, `ACTIVE_TALENT_GROUP_CHANGED`, and `PLAYER_TALENT_UPDATE` (via `pcall(f.RegisterEvent, ...)` across all 5 client families) to clear `TT._selfPawnMemo` and `CI.foreverPlayerTalentMemo` immediately on Forever dual-spec swaps or trait point changes.

### Guild Leaderboard Filter, Guild-Only P2P Sync & Progression Peak Badges (`dashboard.lua`)

- **Embedded Leaderboard Guild Filter & Guild-Only Sync:** Added a **`Guild`** filter pill (with empty-state messaging when unguilded or no guildmates are synced) and a **`Guild-Only P2P Sync`** toggle card wired to `TacoTip_Extras` (`RankSync.IsGuildOnly` / `RankSync.SetGuildOnly`).
- **Progression Peak & Realm Percentile Badges:** Enhanced `RefreshProgression` with `[ALL-TIME PEAK]` / `(-X from Peak)` badges and live `Realm: #X (Top Y%)` standing readouts.

### Mouse Anchor Idle Optimization & 700,000+ Downloads Milestone (`main.lua`, `options.lua`, `dashboard.lua`, `README.md`)

- **Zero-Overhead Disarmed Mouse Anchor:** Added `TT.SyncMouseAnchorUpdate()` to disarm `TacoTipMouseAnchor`'s `OnUpdate` handler whenever `anchor_mouse` is disabled, wired into `PLAYER_LOGIN`, options toggles, `resetCfg()`, and `onSettingChanged()` (covering Profile Import/Undo and Reset Defaults).
- **700,000+ Downloads Milestone:** Updated milestone badges, hero copy, dashboard community card, What's New (`WHATS_NEW_RELEASES`), and options root page text from `600,000+` to `700,000+` downloads.

## [1.2.4] — 2026-12-16

### Wide Tooltip Bottom Margin (`main.lua`)

- **Removed redundant `wideBottomPad` (`4px+`):** With `TT.ApplyWideContinuationAnchor` keeping `TextLeft4..N` anchored directly below the last visible header line across `GameTooltip:Show()` and `OnShow`, Blizzard's native bottom tooltip margin is already balanced; setting `wideBottomPad = 0` eliminates the extra empty space at the bottom of `wide_style` tooltips while keeping `TT:ApplyTooltipBottomPadding` clearing any stale padding.

## [1.2.3] — 2026-12-15

### Crowded-City Network Burst & Inspect Pacing (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `pawn.lua`)

- **Eliminated 3×–4× duplicate `RequestLoadItemDataByID` bursts:** `main.lua` exposes `TT.MarkGearItemsWarmed`, `TT.RequestItemDataThrottled`, `_G.TacoTip_RequestItemDataThrottled`, `TT.AreGearItemsCached`, and `TT:WarmGearItemDataPaced` inside a `do ... end` block (0 new chunk-level locals). `warmGearScoreMemoForGUID` marks items warmed when `GearScore:GetScore(guid, true)` runs `ContinueOnItemLoad`, `INVENTORY_READY` skips redundant `WarmGearItemData` sweeps when `show_gs_player` is enabled, and `pawn.lua` routes its `RequestLoadItemDataByID` fallback through `_G.TacoTip_RequestItemDataThrottled`.
- **Crowded-city ambient inspect pacing & adaptive nameplate slices:** `LibForeverInspector` separates interactive hovers (`mouseover`, `target`, `focus`, `partyN`, `raidN`) from ambient `nameplateN` scans via `isBackgroundScanUnit`, giving active hovers a `0.8s` (`1.0s` Classic) `HOVER_GRACE_WINDOW`, pacing consecutive `nameplate*` dispatches at `1.2s` (`1.8s` Classic) `BACKGROUND_INSPECT_DELAY`, and scaling `scanNearby`/`scanNearbySlice` when `>25` / `>40` nameplates are visible (`cityAdaptiveSlices`).
- **Off-hover `TacoTip_GSCallback` burst coalescing (`main.lua`):** Coalesces rapid repeated off-hover item-load callbacks within `0.08s` (`gsOffHoverCoalesced`) into a single trailing background warm.
- Reuses an already-armed `lateRefreshTimer` for the same GUID (updating `lateRefreshUseUpdater` if needed) instead of cancelling and reallocating a new timer on every arriving item, bounding burst latency to `0.25s` and eliminating per-item timer/closure churn.
- Isolates `busy` and `recent` checks to the same non-secret GUID (`safeEquals`), validates timer handle identity (`expectedTimer`) at fire time so stale mock/cancelled timers are harmless no-ops, and falls back to an immediate refresh if `NewTimer` returns `nil`.
- `cancelTooltipTimer` clears the state reference before `pcall(timer.Cancel, timer)` with zero closure allocation, and `clearTooltipVisuals` (`not keepModel`) + `GameTooltip:FadeOut` call `TT.cancelPendingUnitRefresh(true)` so stale pending timers and stamps never survive tooltip teardown or hide.

### Inspect Frame, Cache & Dashboard Visual Polish (`main.lua`, `dashboard.lua`)

- **Fixed `TT:InitInspectFrame` return & clear contract:** Removed premature `TT.InitInspectFrame = nil` at entry and moved `return true` out of the `OnHide` hook to the end of `InitInspectFrame()`, updating all callers (`RefreshInspectFrame`, `ADDON_LOADED`, `INVENTORY_READY`/`TALENTS_READY`) to clear `TT.InitInspectFrame` only when `pcall` returns `true`.
- **`O(1)` `SaveRecentInspectEntry` cap tracking:** Replaced `pairs()` full-table counts on every save with `TT._recentCacheCount`.
- **Leaderboard tab rename, incremental row diffing & visual polish (`dashboard.lua`):** Renamed the `Extras` sidebar tab to **Leaderboard** (`Realm Leaderboard`, keeping `SelectTab("leaderboard")` / `"extras"` backwards-compatible), modernized the leaderboard search box to flat obsidian with lime focus border, added KPI strip lime top accent + clickable `YOUR STANDING` hover feedback, crisp panel separation hairlines, a live footer engine status pill (`Cache: N players · Leaderboard Active`), `_renderSig` visible-row diffing, `HasFocus()` live-sync typing deferral, and published `_G.TacoTip_IsExtrasLeaderboardVisible` so Extras skips background leaderboard refresh timers when `/tt` is closed.
- **`wide_style` continuation anchor & rapid re-hover flash fix (`main.lua`):** Persisted `wideAnchorLeft` / `wideAnchorTarget` on `tacoTipTooltipState` and restored the continuation anchor via `TT.ApplyWideContinuationAnchor` in `onTooltipShow`, after `tooltip:Show()`, and in a `hooksecurefunc(GameTooltip, "Show", ...)` post-hook so Blizzard's C++ layout reset never opens a blank gap below the level line or pushes the bottom row into the border; cleared stray trailing lines on taller→shorter wide re-renders and snapped mid-`FadeOut` rapid re-hover `GameTooltip` / `TacoTipPowerBar` alpha back to `1`.

## [1.2.1] — 2026-12-14

### Tooltip Smoothing (`main.lua`)

- **Pending-only height reserve:** while GearScore, Pawn, or talent rows are absent but expected (item loads warming, an inspect in flight, or retry-pending incomplete data), the unit tooltip reserves bottom padding for the expected rows so the border does not jump when they land. The reserve is keyed to the rendered GUID with a 4-second TTL (classic inspect timeout is 3s, plus item loads), after which the pad returns to base even if data is still pending. Complete data scoring zero, and exhausted retries parked in backoff, reserve nothing. Present rows are never double-counted: the v1.0.7 lesson stands and rows-present renders keep the base pad exactly.
- **Trailing debounce for late refreshes:** GearScore item-load completions and library inspect events now go through one scheduler. An isolated completion renders immediately as before; completions landing inside a 0.25s window of the last late refresh coalesce into a single trailing render. Each caller's original refresh path (UpdateTooltip vs RefreshData/SetUnit) is preserved; only the timing changes. The pre-existing inspect-pair coalesce gate is unchanged.
- **Companion:** TacoTip Extras v1.4.4 ships alongside (see its changelog). Pending in-game verification, as with every entry in this file.

## [1.2.0] — 2026-12-13

### Diagnostics Format v4 (`diagnostics.lua`)

- **Inspect contention surfaced:** `collectInspectSection` gains `hover preemptions of scan inspects` (`hoverPreemptedScan`) and `retry-displaced requeues` (`retryDisplacedRequeued`) rows — both incremented in `LibForeverInspector` but previously read by no report surface, so hover contention and displaced-retry churn were invisible in `/tt diag` output.
- **Queue-overflow drops warn:** `collectProblems` raises a warn problem when `queueOverflowDrops > 0`, naming the count and the cap-25 oldest-dropped policy (`enqueueInspectUnit`).
- **Format version bump:** `DIAG_FORMAT_VERSION` 2 → 4 per the file's own bump rule (shape changes: two new inspect rows, scan-error count in the proximity-scan row, tick-error row). Pins updated in `Tests/harness/contract_pins_test.lua` (`"formatVersion":4`) and `Tests/harness/load_test.lua` (live-stat row comparison). The one remaining `= 2` mention is the historical 0.7.x-era entry, left as record.
- **Scan/tick error accounting (`LibForeverInspector.lua`):** a raise inside `tryScanPlate` now increments `scanErrors` (with `lastScanError`) instead of `scanSkippedDistance`; queue-tick raises are counted in `tickErrors`/`lastTickError` and contained instead of re-raising out of frame handlers; `cacheUnitData` raises are contained at all three call sites (`inspectReadyErrors`), the `PLAYER_REGEN_ENABLED` expiry now counts timeouts and applies backoff like the tick watchdog, and `ready` counts committed complete snapshots only. `scheduleQueueWakeup` timers are generation-tokened so a superseded wakeup cannot tick again.

### Pre-Release Trace Fixes (`main.lua`, `dashboard.lua`, `LibForeverInspector.lua`)

- **Secret NPC line no longer aborts a render:** the tooltip write-back loop compared `text[i] ~= ""` on client lines that can arrive secret (an NPC's level line); the comparison raised and the rest of the render never ran. Secret lines now count for alignment and are left untouched.
- **Dashboard leaderboard stops mutating RankDB:** `refreshLeaderboardData` copied RankDB's live GS-ordered list before sorting and no longer stamps `_gsRank` onto saved records (ranks are computed via `GetPlayerRank` at render; the KPI total is correct under tab/class/search filters, where the second `GetLeaderboard` return is the filtered count).
- **Inspector error containment:** `cacheUnitData` raises are contained and counted (`inspectReadyErrors`) at all three call sites instead of stranding the pending slot; the `PLAYER_REGEN_ENABLED` expiry counts timeouts and applies backoff like the tick watchdog; `ready` counts committed complete snapshots only; scan raises count as `scanErrors` (not distance skips) and queue-tick raises as `tickErrors`; `scheduleQueueWakeup` timers are generation-tokened; secret guards added at the talent-rank/icon/config read sites the file's own discipline already required elsewhere.

### Milestone & Packaging

- **600,000+ downloads:** badge, hero milestone, dashboard community card, and options root page text updated; the v1.1.7 "Included from" record keeps its historical 500,000+ figure.
- **Release archive hygiene:** `/Libs/RGX-Framework/**`, `/logo.jpg`, and `/logo.jpeg` are export-ignored (`.gitattributes`). RGX-Framework remains vendored but unwired (not loaded by `TacoTip.toc`, no integration decision taken) and is listed under `library:` in `.wowluarc.json` so `wowlua_ls check .` returns to the known baseline (5 warnings / 0 errors). `verify_release.sh --worktree` passes with a 60-file archive.
- **Version bump:** `TacoTip.toc`, `main.lua`/`options.lua` fallbacks, `dashboard.lua` What's New entry (new `1.2.0` head entry; popup renders entry 1), READMEs, and `load_test.lua` version pins moved 1.1.9 → 1.2.0 in one pass. Pending in-game verification, as with every entry in this file.

## [1.1.9] — 2026-12-12

### Two-Column Toggle Grids (`dashboard.lua`)

- **Grid geometry & builder (`createDashboard` locals, `createPillToggle`, `createGridPillToggle`):** Added `GRID_GAP`/`GRID_W` (428)/`GRID_X2` (436)/`GRID_H` (54). `createPillToggle` takes an optional `cardWidth`; below full width the card is a 54px grid cell whose description wraps (`SetWordWrap`) to a second line, and `createGridPillToggle` is the half-width wrapper. Card callbacks, badge/disabled behavior, and `searchText` are identical — only the layout differs.
- **Pairing layout engine (`registerRow`, `flushGridRow`, `gridColByTab`):** `registerRow` detects `card._grid` and pairs cells two-per-row (left cell returns the cursor unchanged, right cell advances it); every full-width row, static row, and section header flushes a half-finished pair first, so a grid section can never bleed into the next full-width row. Layout entries carry `defaultX`/`grid` for exact restoration.
- **43 toggles converted:** General Core Behavior (4) and Language & Client Tooltips (2); all of Unit Content (11); Appearance Status Bars pair and Borders/Backdrop trio (5); Portrait Unit Portrait trio and Badges pair (5); Positioning mouse trio (3); Character & Inspect toggle groups (11 of 11); Progression settings pair (2). Sliders, pickers, choice rows, color rows, preset/profile/offset/notice cards, and long-description singles (`Hide Tooltips in Combat`, `Custom Tooltip Position`) stay full-width. No setting key, callback, or saved-variable shape changed.

### Section Headers (`dashboard.lua`)

- **Stronger header presence (`addSectionHeader`):** Added a full-width lime-tinted presence band behind the header row, widened the accent pill to 4×16, and upgraded the label to `GameFontHighlight` — same 22px row geometry and 26px advance, so no offsets moved.
- **Missing groups headed:** Appearance & Bars' Theme Presets row was the first scroll row with no header above it; Positioning's mouse toggles sat inside "Anchor Modes" beside the custom-anchor corner picker. Both now have their own headers (`Theme Presets`, `Mouse Cursor Anchoring`), bringing scroll-tab headers to 26. Diagnostics/Community/Reset already carry page titles and are unchanged.

### LibAnimate Motion Polish (`dashboard.lua`)

- **Animated close everywhere (`animateHideFrame`):** The header X and `/tt` toggle-off now share the What's New popup's exit treatment — `fadeOutDown` 0.16s, then hide with alpha reset — instead of instant disappearance on one path and animation on the other. Falls back to instant hide when LibAnimate cannot run.
- **Tab transition (`selectTab`):** Switching tabs crossfades the incoming page with the alpha-only `fadeIn` keyframes (0.15s). Alpha-only is deliberate: `fadeIn` carries no translate/scale keyframes, so LibAnimate never re-anchors the `SetAllPoints` tab page mid-flight.
- **Drag/hide takeover safety (`animateFrameStop`):** Starting a window drag or hiding the dashboard stops any in-flight tween, restoring the frame's original alpha/anchor (`lib:Stop` semantics), so a drag can never fight an entrance animation or strand the frame at a mid-animation offset. Rapid toggle spam is safe because `lib:Animate` stops the previous tween on the same frame first.
- Deliberately not animated: slider fills (drag fidelity would lag), pill knob slides (already native `CreateAnimationGroup`), and search reflow (60ms-debounced typing would retrigger constantly). The toggle-off/reopen path is pinned clean in `options_test.lua` (the mock LibAnimate driver never ticks, so async close completion itself remains in-game-verified only).

### Search Reflow (`dashboard.lua`, `Tests/harness/options_test.lua`)

- **Grid-aware reflow:** Empty-query restore positions entries at `defaultX` (436 for right-column cells). Active-query packing places visible grid matches two-per-row in match order (hidden matches consume no cell) and flushes pending half-rows at headers, full-width rows, statics, and end of tab.
- **Revived dead search pin:** The pre-existing "search 'profile'" pin never executed — the harness mock does not register named frames as globals (lookup fell through silently) and its no-op `C_Timer.After` meant the 0.06s debounce could never apply a query, so the checks passed vacuously. The pin now finds the search box via the `created` list and runs the debounce synchronously; it passes against current reflow (110 checks on FOREVER/CLASSIC_ERA variants, was 102 with 3 vacuous).
- **New v1.1.9 pins:** ≥40 built 428×54 grid cells, ≥26 section-header rows, search "guild" packs 2–5 shown grid cells on Unit Content, and clearing the search restores ≥40 grid cells.

### Verification & Release Metadata (`TacoTip.toc`, `main.lua`, `options.lua`, `dashboard.lua`, `README.md`, `CHANGELOG.md`, `MEMORY.md`, `AGENTS.md`, `workshop.md`, `Tests/harness/load_test.lua`)

- **Version bump & tests:** Updated version strings to `1.1.9` across `TacoTip.toc`, `main.lua`/`options.lua` fallbacks, `README.md`, `CHANGELOG.md`, `Tests/harness/load_test.lua` pins, and added the `1.1.9` What's New popup entry (`dashboard.lua` `WHATS_NEW_RELEASES`). Gates: `bash Tests/harness/run_all.sh` 81/81 PASS (lua5.1); `wowlua_ls check .` 5 warnings / 0 errors (unchanged pre-existing Extras unused-function baseline); both `--worktree` verifiers PASS. In-game visual check of grid description wrapping pending.

## [1.1.8] — 2026-12-11

### Dashboard Visual Overhaul & Lime Neon Theme (`options.lua`, `dashboard.lua`)

- **Obsidian + Electric Lime Neon Palette (`DASH_THEME`):** Unified the dashboard palette around deep obsidian surfaces (`windowBg`, `headerBg`, `sidebarBg`, `cardBg`) and Electric Lime Neon (`borderAccent` / `lime` `#a8ff28`), adding a 2px lime top header glow strip, active lime sidebar accent bars, lime section header pill bars + hairline rules, and a flat lime-focus search input replacing `InputBoxTemplate`.
- **Neon Lime Tooltip Preset (`dashboard.lua`):** Added a **Neon Lime** one-click theme preset (`WHITE8X8` 2px electric-lime border over dark obsidian backdrop) to **Appearance & Bars**.
- **Pinned Live Tooltip Preview (`dashboard.lua`):** Pinned `previewCard` above the scroll viewport on **Appearance & Bars** (`frame._appearancePreviewCard`) so users see live border, backdrop, opacity, and font updates while scrolling.

### Cutting-Edge Widgets & Controls (`dashboard.lua`)

- **Progress-Bar Sliders (`createDashboardSlider`):** Replaced Blizzard's `OptionsSliderTemplate` across all 11 dashboard sliders with custom flat progress-bar sliders featuring a filled lime `StatusBar` track, top sheen + vertical handle cap, click/drag tracking, mouse-wheel stepping (`Shift` for 5× step), clickable inline numeric `EditBox` input (`Enter` commits, `Escape` cancels), modified-from-default indicator dot, and right-click reset to `DEFAULTS`.
- **Custom Thin Flat Scrollbars (`createDashboardScrollPage`):** Replaced `UIPanelScrollFrameTemplate` in dashboard category pages, profile import/export box, and diagnostics viewer with a custom 6px flat scrollbar with an electric-lime hover/drag thumb that auto-hides when content does not overflow.
- **`LibAnimate` Hardening & Integration (`Libs/LibAnimate/LibAnimate.lua`, `Libs/LibAnimate/Animations.lua`, `TacoTip.toc`, `dashboard.lua`):** Added nil-frame guards to `Animate`, `Stop`, `UpdateAnchor`, `IsAnimating`, and `ApplyToFrame` (plus `[0, 1]` alpha clamping and nil-safe `LibStub` lookup in `Animations.lua`), wired `LibAnimate` into `TacoTip.toc` / `.gitattributes` / `.wowluarc.json`, and added smooth entrance/exit transitions on `/tt` and the What's New modal.
- **Modern First-Login What's New Dialog (`TT:ShowWhatsNewPopup`, `main.lua`, `options.lua`, `dashboard.lua`):** Added a `660×540` Obsidian + Lime Neon release notes popup (`TacoTipWhatsNewFrame`) with version history tabs (`v1.1.8`, `v1.1.7`, `v1.1.6`), scrollable categorized cards, `"Show on version updates"` toggle (`show_whats_new`), automatic first-login trigger on version updates (`last_seen_changelog`), footer `"What's New"` button, and `/tt changelog` command.
- **Animated Pill Toggles & Connected Segmented Controls:** Upgraded `createPillToggle` with `CreateAnimationGroup` `Translation` transitions (0.12s ease-out) and `SetStatusBadge`, and upgraded `createFlatChoiceRow` into a unified connected segmented pill container.
- **Fine Offset Nudging (`createOffsetNudgeRow`):** Added `Shift`-click `1px` fine-nudging alongside standard `5px` nudging on Character/Inspect GS & iLvl offset rows.

### UX, Bug Fixes & Performance (`dashboard.lua`)

- **`Show Player GearScore` Extras Lease Badge (`isExtrasManagingPlayerGS`):** When `TacoTip_Extras` holds the player tooltip lease (`TacoTipExtrasDB.tacoTipRecovery.entries.show_gs_player` present and `TacoTipConfig.show_gs_player == false`), `RefreshAll()` displays `[MANAGED BY EXTRAS]` and an explanatory description/tooltip on the **Show Player GearScore** row instead of leaving it looking unexpectedly disabled.
- **Header GearScore Progress Bar Readability:** Elevated `_foreverLabels` onto a dedicated overlay child frame above `hProgCursor` with drop shadows so the progress cursor never cuts across stage labels.
- **Color Row Reset Bug Fix (`createFlatColorRow`):** Forward-declared `local refreshSwatch` before `resetColorBtn` so clicking **Reset** on Border/Background Color updates the swatch cleanly without throwing a nil global error.
- **Search Reflow Optimization (`applySearch`):** Added trimmed-query deduplication and `0.06s` keystroke debouncing via `C_Timer.After`.

### Verification & Release Metadata (`TacoTip.toc`, `main.lua`, `options.lua`, `README.md`, `CHANGELOG.md`, `Tests/harness/options_test.lua`, `Tests/harness/load_test.lua`)

- **Version Bump & Tests:** Updated version strings to `1.1.8` across `TacoTip.toc`, `main.lua`, `options.lua`, `README.md`, `CHANGELOG.md`, and `Tests/harness/load_test.lua`, and added v1.1.8 regression pins in `Tests/harness/options_test.lua` covering `DASH_THEME.borderAccent`/`lime`, progress-bar sliders, `createFlatColorRow` Reset, Extras-managed badge, and pinned preview.

## [1.1.7] — 2026-12-10

### 500,000+ Downloads Milestone, Modular `dashboard.lua` & Layout Expansion (`dashboard.lua`, `options.lua`, `TacoTip.toc`, `README.md`)

- **500,000+ Downloads Milestone:** Updated curseforge downloads badge, README milestone banner, Blizzard Options hero card, and Dashboard Community hub to celebrate `500,000+` downloads.
- **Dedicated `dashboard.lua` Module:** Extracted the `/tt` standalone dashboard (`buildDiagnosticsReport`, `TT:GetForeverProgressSection`, `buildDashboardProfileCard`, `buildDashboardLeaderboard`, `createDashboard`, `TT:ShowStandaloneDashboard`, `TT:ToggleStandaloneDashboard`) out of `options.lua` into `dashboard.lua` (loaded after `profiles.lua` in `TacoTip.toc`), exporting shared UI helpers via `TT._ui` (including `CLIENT_DEFAULT_LOCALE_VALUE`, `buildLocaleDropdownChoices`, and `openOptionsPanel`) and `TT:GetDashboardFrame()`.
- **Expanded `1120×680` Window & Full-Width/Height Pages:** Widened `TacoTipDashboard` to `1120×680` (`178px` sidebar with `158×30` `GameFontHighlight` nav buttons and active 3px gold accent bar; `864px` `DASH_CARD_W` content cards with clean scrollbar gutters), expanded the embedded Leaderboard to `12` visible rows (`466px` height, `824px` row width) and Progression Chronicle to `8` visible rows (`330px` height), and scaled `styleGrid`, `milestoneCard`, `trophyCard`, `diagBox`, and Community link cards proportionally.
- **Fixed Header GearScore Progress Bar:** Raised header height to `62px` (`16px` track), anchored `headerProg` against a fixed `310px` `titleBox` for deterministic initial width, switched fills/ticks to `SetColorTexture` + pixel-grid snapping, added re-entrancy-guarded `TT:EvaluatePlayerEquipment(true)` live evaluation when `currentScore <= 0` or stale, and scheduled a 1-frame deferred `RefreshHeaderProgress()` on `OnShow`.

### Pixel-Perfect Scaling & Release Hygiene (`main.lua`, `options.lua`, `dashboard.lua`, `.gitattributes`, `Tools/verify_release.sh`)

- **Physical Pixel-Grid Helpers (`main.lua`):** Added `TT:GetPixelSize`, `TT:SnapToPixel`, `TT:SnapTextureToPixelGrid` (`SetSnapToPixelGrid(true)` + `SetTexelSnappingBias(0)`), and `TT:SnapBackdropToPixelGrid` (falling back cleanly to `1` in headless harnesses without `GetPhysicalScreenSize`).
- **Scaling & Display-Change Hardening (`main.lua`, `options.lua`, `dashboard.lua`):** Snapped `edgeSize`, `borderInset`, `bgInset`, 3:4 portrait dimensions (`unitStep*3 × unitStep*4`), portrait gap, `TacoTipMouseAnchor` cursor coords, dragged `TacoTipDragButton` `custom_pos`, dragged `TacoTipDashboard` coordinates, and `paintFlatBox` 1px borders; quantized `tooltip_scale` / `tooltip_portrait_scale` slider writes to 2 decimal places; refreshed backdrops on all 6 scaled tooltips and shown portraits inside `TT:ApplyTooltipScale()`; and hooked `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED`.
- **Packaging, Default Border & Texture Allow-List:** Fixed the stray `aw#` typo on line 1 of `.gitattributes`, registered `Media/Borders/Tooltip-BigBorder.blp` (`BigBorder`) in `Tests/harness/textures.txt` and `Tools/verify_release.sh`, and set `BigBorder` (`Tooltip-BigBorder.blp`) at `12px` as the default tooltip border (`DEFAULTS`, `TT:GetDefaultTooltipBorder`, `main.lua`, `dashboard.lua`, `Locale/enUS.lua`).

## [1.1.6] — 2026-12-09

### Unified Tooltip Backdrop, Single Border, Inset Slider & Live Preview Fixes

- **Full Backdrop Frame & Single Border (`main.lua`, `getOrCreateBackdropFrame`, `TT.SuppressNativeNineSlice`, `TT.RestoreNativeNineSlice`, `applyTooltipBackdrop`).** Replaced the `isBorderOnly = true` NineSlice overlay with a full `BackdropTemplate` frame (`isCustom = true`, `isBorderOnly = false`) at `frameLevel = math.max(0, parentLevel - 1)` behind tooltip text, and suppressed Blizzard's native `NineSlice` via `SetAlpha(0)` (never `Hide()`, which `SharedTooltip_SetBackdropStyle` undoes) so only one border and the user's chosen backdrop render. `TT.RestoreNativeNineSlice` restores `NineSlice:SetAlpha(1)` and hides the custom frame on Forever loot-window tooltips (`isForeverLootTooltip`).
- **Working Custom Backdrops, Colors, Class-Colored Background & Independent Alphas (`main.lua`, `TT.ApplyTooltipBackgroundColor`, `applyTooltipBackdrop`, `resetTooltipBorderToDefault`, `TT:ApplyTooltipAppearance`, `itemToolTipHook`, `onTooltipShow`).** Passed `bgFile` and dynamic `insets` in `SetBackdrop` (allocating a fresh `backdropInfo` table only on signature change so `BackdropTemplateMixin:HasBackdropInfo` never skips re-tiling), wired `TT.ApplyTooltipBackgroundColor` across unit, item, and non-unit tooltips, and kept border/background RGB + alpha updates off the re-tile signature.
- **Adjustable Border / Backdrop Inset (`-16` to `+16 px`), Borderless Mode & Background Fill Mode (`main.lua`, `options.lua`, `diagnostics.lua`).** Added `tooltip_border_inset = 0` (`-16` to `+16` clamped and validated in `ApplyConfigDefaults`), anchoring `TacoTipBackdropFrame` outward (negative) or inward (positive) from `tooltip`'s `TOPLEFT`/`BOTTOMRIGHT` corners; added `None (Borderless)` (`""`) to `TT:GetTooltipBorderChoices()` with dependency-disabled thickness/opacity sliders; and added `tooltip_background_tile_size` (`0` = Stretch, `16`/`32`/`64`/`128 px` tile) in both `applyTooltipBackdrop` and `/tt` → **Appearance & Bars**.
- **Live Interactive Tooltip Preview Card & One-Click Theme Presets (`options.lua`).** Added a real `BackdropTemplate` + `StatusBar` live preview card at the top of `/tt` → **Appearance & Bars** that updates instantaneously on every slider, picker, color pick, or toggle change, plus 5 one-click theme presets (**Classic**, **Minimal**, **Glass**, **Storm Gold**, **Class Glow**) and an appearance-only **Reset** button.
- **Live Preview & Bundled Background Asset Wiring (`options.lua`, `main.lua`, `.gitattributes`, `Tools/verify_release.sh`, `Tests/harness/textures.txt`, `Tests/harness/textures_test.lua`).** Invalidated `TT:InvalidateResolvedTooltipValues()` before `RefreshOpenUnitTooltip()` and `RefreshDependencyStates()`, added `TT.RefreshShownTooltipAppearance()` for instant hover preview, fixed `createFlatColorRow` Reset swatch refresh, and ensured all 7 bundled `Media/Background/*.tga` textures ship and pass disk checks.

## [1.1.5] — 2026-12-09

### WoW Forever Backdrop Secret-Width Fix, 3D Portrait Stabilization & Crowded-City Inspect Responsiveness

- **Forever Backdrop & Portrait Anchor Secret-Geometry Guards (`main.lua`, `TT.SafeBackdropSetupTextureCoordinates`, `getOrCreateBackdropFrame`, `anchorTooltipPortrait`).** On WoW Forever and Retail, `GetWidth`/`GetHeight`/`GetRight` carry `SecretWhenAnchoringSecret` (`SimpleScriptRegionAPIDocumentation.lua:211-214,323-337`). TacoTip's `SetAllPoints()` NineSlice border overlay (`getOrCreateBackdropFrame`) inherits secret anchoring whenever the tooltip carries secret content (combat, encounters, or restricted maps such as battlegrounds), and because the overlay frame is addon-created/tainted, Blizzard's `BackdropTemplateMixin:SetupTextureCoordinates` (`Blizzard_SharedXML/Backdrop.lua:189-226`) raised `attempt to perform arithmetic on local 'width' (a secret number value, while execution tainted by 'TacoTip')` on every `OnBackdropSizeChanged` / `ApplyBackdrop`. Added `TT.SafeBackdropSetupTextureCoordinates` (as a `TT.*` field so `main.lua`'s local budget stays unchanged) and installed it on the NineSlice overlay instance: when `self` is nil or `GetWidth()`/`GetHeight()` fails, returns a non-number, or returns a secret value, re-tiling is skipped (preserving existing texture coordinates until the next readable resize) instead of erroring. Also guarded `tooltip:GetRight()` and `UIParent:GetRight()` inside `anchorTooltipPortrait` with `pcall` + numeric/secrecy checks so secret-anchored tooltips preserve the cached portrait side instead of raising on width comparisons.
- **3D Portrait Stabilization (`main.lua`, `ensureTooltipPortrait`, `applyPortrait3DUnit`, `onTooltipShow`).** Eliminated the first-hover and rapid-switch model jump across all five client families:
  - Passed `blend = false` to `portrait:SetUnit(unit, false)` (`FrameAPICharacterModelBaseDocumentation.lua` defaults `blend = true`, which animates/jumps the model into frame on first hover and fast unit switches).
  - Enabled `SetKeepModelOnHide(true)` on `TacoTipPortrait3D` creation so brief hides (`A -> hide -> A` retained hovers) do not discard the loaded mesh and camera while explicit `ClearModel()` still clears on unit swaps or real teardowns.
  - Updated `OnModelLoaded` to call `self:RefreshCamera()` before applying `SetPortraitZoom` and syncing `self._tacoTipZoom = zoom`.
  - Wired deferred `onTooltipShow` `SetUnit` calls (`_tacoTipPendingSetUnit`) to pass `state.restrictedUnit` identity (`TT.safeUnitGUID(unit) or TT.restrictedUnitNameKey(unit)`) and clear cleanly if no readable identity exists, matching `ApplyTooltipAppearance`.
- **Hover preemption over background nameplate scans (`Libs/LibForeverInspector/LibForeverInspector.lua`).** Added `isScanPendingPreemptable(newGUID)` so an active `mouseover` hover immediately preempts an in-flight `nameplate*` scan inspect in both `doInspectInternal` (including wakeup scheduling without waiting on `INSPECT_PENDING_TIMEOUT`) and `inspectQueueTickImpl`, recording `lib.inspectStats.hoverPreemptedScan` without falsely penalizing the displaced scan unit with a timeout. Non-scan pending inspects (`target`, `mouseover`, group units) are never preempted.
- **Faster retry, failed-read, timeout & GearScore item-load ladders (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`).** Kept `INSPECT_DELAY` (`0.4s` modern / `1.0s` classic) and `INSPECT_PENDING_TIMEOUT` (`1.2s` / `3.0s`) unchanged while tuning recovery timing for dense cities:
  - `CACHE_RETRY_DELAYS`: `{0.15, 0.25, 0.40, 0.65, 1.00, 1.50}` (`3.95s` total) → `{0.10, 0.20, 0.30, 0.45, 0.65, 0.90}` (`2.60s` total).
  - `CACHE_FAILED_BACKOFFS`: `{1.5, 3.0, 4.0}` → `{0.5, 1.0, 2.0}`.
  - Added dedicated `INSPECT_TIMEOUT_BACKOFFS` `{0.75, 1.5, 2.5}` for `noteInspectTimeout` (previously shared `CACHE_FAILED_BACKOFFS`).
  - `GS_RETRY_FIRST` / `GS_RETRY_MAX` (`main.lua`): `0.5s` / `2.0s` → `0.25s` / `1.0s`.
- **Bundled Custom Tooltip Borders (`Media/Borders/*.tga`, `textures.lua`, `.gitattributes`, `Tools/verify_release.sh`, `Tests/harness/textures.txt`, `Tests/harness/textures_test.lua`).** Compiled the five 6-slice border kits under `Media/Borders/` into five `256x32` 8-cell WoW `BackdropTemplate` 32-bit RGBA TGAs (`StormBar.tga`, `NameplateAggro.tga`, `NameplateCast.tga`, `NameplateSelected.tga`, `NameplateTargeted.tga`) with premultiplied-alpha LANCZOS resampling and 2px bleed margins, registered them in `TT.builtinTooltipBorders` (`TacoTip - Storm Bar`, `TacoTip - Nameplate Aggro`, `TacoTip - Nameplate Cast`, `TacoTip - Nameplate Selected`, `TacoTip - Nameplate Targeted`) so they appear in `/tt` → **Appearance & Bars** → **Border Texture**, updated `Tests/harness/textures.txt` + `textures_test.lua` (on-disk `.tga` existence guard), and added `-export-ignore` / release allowlist rules while keeping raw 6-slice source files excluded.
- **Tests, Docs & Gates (`Tests/harness/`, `AGENTS.md`, `workshop.md`, `hands-up.md`, `MEMORY.md`, `README.md`, `TacoTip.toc`).** Added `TT.SafeBackdropSetupTextureCoordinates`, `anchorTooltipPortrait` secret-`GetRight`, `SetKeepModelOnHide(true)`, `SetUnit(unit, false)` (red-proven), and `OnModelLoaded` `RefreshCamera`/`_tacoTipZoom` pins in `Tests/harness/tooltip_test.lua`; added nameplate-scan preemption and non-preemption pins (red-proven) plus `untilTime == timedOutAt + 0.75` timeout assertion in `Tests/harness/detect_test.lua`; updated backoff/version pins in `tooltip_test.lua` and `load_test.lua`; and bumped version to `1.1.5`. Pending in-game verification on WoW Forever.

## [1.1.4] — 2026-12-08

### Modular Profiles & Progression, Upgraded `/tt` Leaderboard, Lua 5.1 Headroom & Static Quality

- **Shareable `!TT1!` Settings Profiles (`profiles.lua`, `options.lua`, `TacoTip.toc`).** Added a pure Lua 5.1 checksummed import/export codec (`ExportProfileString`, `ParseProfileString`, `PreviewProfileImport`, `ImportProfileString`, `UndoProfileImport`) with strict `DEFAULTS` allowlist validation, opt-in `custom_pos` with `anchor_mouse` mutual exclusion, client-family gates (`shaman_blue` stays Classic Era-only; `show_achievement_points` stays Retail-only), a **General → Profiles (Import / Export)** card (`Export`, `Preview`, `Import`, `Undo`, `Clear`) inside `/tt`, and `/tt profile` / `/tt profiles` slash commands.
- **Modular Progression Extraction & Forever/Retail `Purple Reign` Fix (`progression.lua`, `main.lua`).** Extracted Personal Progression, Trophies, and the 500-entry Upgrade Chronicle (~575 lines) into `progression.lua`; fixed `TT:EvaluatePlayerEquipment` to resolve `C_Item.GetItemInfo` before `_G.GetItemInfo` (fixing `itemRarity = 1` / locked `Purple Reign` on WoW Forever and Retail); and fixed baseline chronicle entries setting `oldLink = (not isBaseline) and oldLink or nil`.
- **Upgraded `/tt` Dashboard Embedded Leaderboard (`options.lua`).** Extracted `buildDashboardLeaderboard` outside `createDashboard()`, adding a 3-column KPI summary strip (`Realm Population`, `Top Realm Leader`, clickable `Your Standing`), taint-free `Class` filter picker via `openFlatPickerMenu`, sortable `Lvl` / `iLvl` / `GearScore` column headers preserving canonical `#` ranks, Class-only column display with `GetClassAtlas` icons, podium/self row highlights, proportional GearScore micro-bars, click-to-inspect gear via `TacoTipExtrasShowGear`, and $O(1)$ scroll updates tuned for 12,000+ player realms (paired with **TacoTip Extras v1.3.8**).
- **Lua 5.1 Upvalue Decomposition & Mover `self`/`tooltipFrame` Cleanup (`main.lua`).** Extracted `TT._formatPlayerIdentityAndIcons`, `TT._appendUnitTalentLines`, `TT._appendUnitZoneRow`, and `TT._renderTooltipPowerBar` inside scoped `do ... end` blocks, cutting `onTooltipSetUnit` from `60/60` to `39/60` Lua 5.1 upvalues with zero new file-scope locals; updated `syncTooltipMoverPosition` and `TacoTip_CustomPosEnable` callbacks/methods to use typed `self` (`TacoTipDragButtonFrame`) and `tooltipFrame` cleanly.
- **Retail `120107` Interface & Nov 10 Secret-Contract Residual Closures (`TacoTip.toc`, `Tools/verify_release.sh`, `main.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `gearscore.lua`, `pawn.lua`).** Added `120107` alongside `120105` in `TacoTip.toc` and `Tools/verify_release.sh`; added `not isSecretValue(text[i])` before guild-line `string.match` in `main.lua` (`O6`); guarded `type(link) ~= "string" or isSecretValue(link)` at the top of `createItemWrapper` in `LibForeverInspector.lua` (`O2`); and aligned `type(...) ~= "nil"` checks around `UnitGUID` in `gearscore.lua` and `pawn.lua` (`O3`).
- **Live `wowlua_ls` Coverage on `LibForeverInspector.lua` & Zero Main-Addon Warnings (`.wowluarc.json`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `gearscore.lua`, `main.lua`, `options.lua`, `diagnostics.lua`).** Removed `Libs/LibForeverInspector/` from `.wowluarc.json`'s `"library"` list and removed duplicate rule entries; annotated `isSecretValue` (`---@secret-guard`), `safeUnitGUID` / `getPlayerGUID` (`---@return string?`), `GetBuildInfo()` `select(4/7, ...)`, and secret narrowing in `LibForeverInspector.lua`; added EmmyLua `---@class` subtypes (`TacoTipDragButtonFrame`, `TacoTipFlatFrame`, `TacoTipFlatButton`, `TacoTipColorSwatchFrame`, `TacoTipDashLbRow`) in `main.lua` and `options.lua`; and renamed shadowed `level` in `diagnostics.lua`. Main TacoTip + `LibForeverInspector` now report **0 errors / 0 warnings** under `wowlua_ls check .` (only the 5 public test-harness exports in `TacoTip_Extras/` remain).
- **Enterprise Tests & Compiler-Budget Gates (`Tests/harness/`).** Added `Tests/harness/progression_test.lua` (16/16, with red-proof against pre-fix `main.lua` for Forever `C_Item.GetItemInfo` `Purple Reign`), `Tests/harness/profiles_test.lua` (18/18 × 5 clients), `luac5.1` compiler-budget + TOC-wiring pins in `contract_pins_test.lua` (78/78, red-proven against 60/60 pre-refactor `main.lua`), and expanded `options_test.lua` (91+ assertions covering all 11 dashboard tabs, search reflow, `/tt profile`, leaderboard `My Rank` under secret `UnitGUID`, and class filter/column sort). Offline gates: `run_all.sh` 81/81 (`lua5.1`), `TacoTip_Extras` 42/42, `wowlua_ls check .` 5 warnings / 0 errors, both `--worktree` release verifiers PASS; pending in-game verification.

## [1.1.3] — 2026-12-08

### Optimizations & Bug Fixes (WoW Forever & Options)

- **Zero-allocation Forever Camelot talent ordering (`main.lua`).** Inside `onTooltipSetUnit`'s `show_talents and isForever` branch, replaced the per-render `ordered = {}` table allocation and three `ipairs` loops with two indexed passes (`for j = 1, #entries`) emitting active-group entries first and inactive-group entries second. Tooltip text, colors, and ordering remain identical with zero GC churn on the 0.2 s unit-frame re-drive.
- **Deterministic `_lastItemsRev` LRU eviction (`main.lua`).** Replaced the remaining `pairs()` half-table wipe on `TT._lastItemsRev` inside `INVENTORY_READY` with deterministic oldest-first eviction backed by `TT._lastItemsRevSeq` / `TT._lastItemsRevClock` (matching `evictScoreMemoHalf`).
- **Disabled dropdown body-click guard (`options.lua`).** Set `dropDown.isDisabled = not enabled` in `setDropDownEnabled` so `toggleMediaPicker` rejects body `OnMouseDown` clicks on disabled Blizzard Options dropdowns, closing the latent issue documented in `0.9.6`.
- **Tests & Docs (`Tests/harness/options_test.lua`, `Tests/harness/forever_tooltip_test.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `TacoTip.toc`, `AGENTS.md`, `workshop.md`, `MEMORY.md`).** Added pins for disabled dropdown body clicks and Forever `active = 2` dual-spec ordering without allocation; synced version `1.1.3` and `wowlua_ls` `69 warnings / 0 errors` baseline across docs. Pinned in the offline harness; pending in-game verification.

## [1.1.2] — 2026-11-27

### Code

- **Identity-restricted world hover recovered (`main.lua`, `TT.resolveRestrictedWorldUnit`, `onTooltipSetUnit`).** Reported symptom: in a battleground, friendly-player tooltips were enhanced and enemy-player tooltips showed Blizzard's plain box. Cause, traced through the client at the pin: `GameTooltip:GetUnit()` is `TooltipUtil.GetDisplayedUnit` (`Blizzard_GameTooltip/Mainline/GameTooltip.lua:1035`), which rebuilds the unit token as `UnitTokenFromGUID(tooltipData.guid)` (`Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua:34-40`). `UnitTokenFromGUID` is `SecretWhenUnitIdentityRestricted` (`UnitDocumentation.lua:3296-3298`), whose contract is *"Guarded APIs and events produce secret values when the unit isn't player-controlled or in the party/raid"* (`SecretPredicatesDocumentation.lua:130-132`). In a battleground the player is in the raid, so self/party/raid/pet tokens stay plain and every enemy token comes back secret; `UnitGUID` carries the same predicate (`UnitDocumentation.lua:1241-1244`). No `Unit*` API accepts a secret token from tainted code (`SecretArguments = "AllowedWhenUntainted"`), and the two remaining proofs in `resolveTooltipUnit` could not fire: a world-hover tooltip has no unit-frame owner, and `GameTooltip:IsUnit` does not exist on Camelot at all (absent from the generated docs and from the UI code). Resolution therefore returned `nil` with cause `unresolved-guid`, and the render took `clearTooltipVisuals(..., "unresolved-unit", ...)` and `return`ed before `TT:ApplyTooltipAppearance` — no border, background, font, portrait or rows.
  - `TT.resolveRestrictedWorldUnit(tooltip, data)` is the recovery, built from plain reads only: readable tooltip data whose `guid` is **secret**, a unit tooltip type, no unit-frame owner, `TT:GetMouseFocus() == WorldFrame`, and plain `UnitExists("mouseover")` + `UnitIsPlayer("mouseover")`. It returns `"mouseover"`, the only unit a unit tooltip can describe while the cursor is over the 3D world, which is the same structural inference `isUnitHoverTarget` already relies on (`main.lua`, `focus == WorldFrame and safeUnitExists("mouseover")`). It is gated on the **capability** (a secret guid) rather than on `isForever`: Camelot and live share the contract and the branch is unreachable where secrets do not exist, so no classic path enters it.
  - Restricted to **players** on purpose. An enemy pet or NPC also has a secret identity there, but no report asks to re-attribute those and a wrong guess would paint one unit's data onto another.
  - The recovered render flows through the existing pipeline unchanged, so every row that needs withheld data degrades on its own through the `safe*` helpers: the tooltip gains the configured border/background/alpha/font/scale/position, the level line and the 3D portrait, and shows no GearScore, talents, guild or class colour because `UnitClass`, `UnitGUID` and the guild APIs are withheld for that unit.
  - `onTooltipSetUnit` classifies the state: a secret `data.guid` with no recovery increments `TT.ev.unitRestricted` and **not** `TT.ev.resolveTooltipUnitFailed`, with cause `restricted-unit`. The header-guard early returns now call `TT:ApplyTooltipAppearance` for a restricted render, so a header the client withheld cannot leave the frame bare.
- **Portrait identity for a restricted unit (`main.lua`, `TT.restrictedUnitNameKey`, `applyPortrait3DUnit`, `TT:ApplyTooltipAppearance`).** `applyPortrait3DUnit` keys the mesh on `UnitGUID`, and falls back to the unit **token** when there is no GUID. For a restricted unit that fallback is wrong: `"mouseover"` is one string for every enemy, so the second opponent hovered would keep the first one's face. `applyPortrait3DUnit` takes an optional identity argument and the restricted render supplies the readable **name** (`UnitName` is `SecretArguments = "AllowedWhenTainted"` and carries `SecretWhenUnitNameIdentityRestricted`, whose contract keeps a player's name readable in PvP — `SecretPredicatesDocumentation.lua:135-137`). With no readable identity at all the model is cleared and counted as `portraitNoIdentity`; a hidden portrait is correct, a stale one is not.
  - The same-token re-render is treated as `keepModel` when both sides have no GUID and the token is unchanged, so a 0.2s tooltip re-drive does not `ClearModel` + `SetUnit` five times a second. A genuinely different hover still reloads, because the model key is the name.
  - `clearTooltipVisuals` drops `state.restrictedUnit` on a genuine recycle so the flag cannot leak onto a later non-unit tooltip.

### Diagnostics

- **`identity-restricted units` row (`diagnostics.lua`).** Reports `recovered=` and `unresolved=` counts with the note *"client withheld unit identity in a restricted map"*, at `info` severity, and only when either count is non-zero. The failure rate, the problems list and the verdict no longer treat these hovers as addon defects — a battleground report that previously read *"1 problem, highest: error — Unit resolution failed 21 time(s)"* now reads healthy plus the restriction line.
- **Three saved-variable rows read keys nothing writes (`diagnostics.lua`, saved-variables section).** Every report from a real session claimed `inspect cache: absent` **and** warned, and `progression history: absent`, regardless of what the session had collected. The rows read `TacoTipConfig.recent` and `TacoTipConfig.progression_history`; the addon writes `TacoTipConfig.recentCache` (`SaveRecentInspectEntry`, `main.lua`) and `TacoTipConfig.progression[<character key>].history` (`main.lua`, progression record), and the history cap is `progression_history_cap` with a `500` default. The rows now read the real shapes and report `N players` / `N record(s), M entr(ies), cap 500`. A key audit of all 15 `cfg.*` reads in `diagnostics.lua` against every write in `main.lua`/`options.lua` found exactly these and no others.
- **`zone row` no longer warns when no tooltip is on screen (`diagnostics.lua`).** A report is normally taken with no tooltip shown, so `owner unit=none` produced `zone=The Barrens` (the player's own map, from the `activeUnit` fallback) and a `warn` — which reads as a failure in every report ever filed. With no owner the row is now informational and evaluates nothing; `warn` is reserved for the only real defect, an eligible owner that produced no zone. The `activeUnit` fallback was also dropped from the zone read: the row is a property of the owner frame, so reporting the player's own zone beside `owner unit=none` was misleading.
- **Unresolved renders are sampled (`main.lua`, `TT:SampleUnresolvedUnit`; `diagnostics.lua`, `unresolved sample #N`).** A normal-play log reported `2 of 429` unresolved with only the cause code, which is not diagnosable. The last four unresolved shown renders now keep the facts that were available at that instant — cause, line count, owner frame name, whether the owner yielded a unit, mouse-focus frame, `UnitExists("mouseover")`, whether `UnitGUID("mouseover")` answered plainly, whether `UnitTokenFromGUID` exists, and `type()` of the token `GetUnit` returned. No secret is read or stored: every field is a boolean, a count, a frame name, or the `type()` of a value (safe on a secret), and the only `Unit*` calls use the literal `"mouseover"` token.
- **Proximity-scan liveness (`Libs/LibForeverInspector/LibForeverInspector.lua`, `diagnostics.lua`).** `enqueued=0` could mean three very different things and the row could not tell them apart. `scanTicks`, `scanTicksWithPlates` and `scanGuarded` are now counted and reported, so "the ticker never ran", "it ran with no nameplates" and "it ran but every tick was suppressed" are distinguishable.
- **Item post-call attribution (`main.lua`, `diagnostics.lua`).** The item hook fired 18,005 times in 43 minutes (about 7 per second of play) and the report named neither a rate nor a source. The row now prints `rate=N/min` and `last owner=<frame>`, so the next log attributes the count instead of leaving it unexplained. Nothing in this addon drives item tooltips: the only `SetHyperlink` call is the progression-history hover in `options.lua`, so the source is outside TacoTip.
- **`portrait suppressed` row (`diagnostics.lua`).** Printed only when a restricted render had no readable identity to key the 3D mesh on, so a report explains a missing portrait instead of leaving it looking like a failure.
- **Trace log parity (`diagnostics.lua`, `TT.GetDiagnosticTraceLog`).** The exported trace carries `Identity-Restricted Hovers: N recovered | M unresolved (client withheld identity)` next to the existing unit-render/failure line.
- **`ClearDiagnosticLogs` resets both counters.**

### Tests

- **Eight `lua5.1` pins in `Tests/harness/forever_tooltip_test.lua` (`v1.1.2 restricted hover:` prefix; FOREVER pins 295 → 303).** A secret guid over the world resolves to `mouseover`; that recovery is not counted as a resolution failure; the 3D model keys on the readable name rather than the token; a second identical render keeps the model (no per-render strobe); a non-player `mouseover` is not re-attributed; the unrecoverable case is counted as restricted *and not* as failed; a non-world cursor is not re-attributed; and no readable name means no model at all.
- **Nine pins total for the restricted path** (the ninth, `v1.1.2 restricted hover: the unresolved render is sampled for the next report`, asserts the sample carries `cause=restricted-unit`, a frame name for the focus, and the plain `mouseover` answer), so FOREVER pins are 304/304.
- **Two `load_test` pins for the saved-variables rows** (`v1.1.2: inspect cache row reads TacoTipConfig.recentCache`, `v1.1.2: progression history row reads TacoTipConfig.progression`): with `recentCache` and `progression` populated the report must show `1 players` / `3 entr(ies), cap 500` and no warning. Red proof: the same invocation against `git show HEAD:diagnostics.lua` in a scratch copy of the tracked tree fails both pins and nothing else.
- **Red proof** (`TACOTIP_MAIN_OVERRIDE` with `git show HEAD:main.lua`): five of the eight fail on the pre-fix tree — `recovered=nil`, `fails=0 -> 1`, `key=nil`, `restricted=0 -> nil`, `noIdentity=0 -> nil` — and the two refusals pass there by construction (pre-fix code never resolved anything, so it could not mis-attribute). Scratch copy removed after the run.

### Docs-Config

- **Version `1.1.2`** across `TacoTip.toc`, `main.lua` (2 fallbacks), `options.lua`, `README.md` (header, badge, status, gates), `CHANGELOG.md` and `Tests/harness/load_test.lua` (TOC pin and the printed-report pin).
- **`README.md`** gains a *What's New in v1.1.2* section written for users: what now appears on an enemy tooltip, what cannot and why, and the new `/tt diag` line.
- **`AGENTS.md`** records the client contract and the recovery as a rule in *forever secrets*, including why the gate is evidence-based rather than `isForever`-based and why the model is name-keyed.
- **`workshop.md`** baseline line moved to `v1.1.2` with Forever pins `303/303`.

### Verification

- `bash Tests/harness/run_all.sh` → **TOTAL 75 invocations: 75 passed, 0 failed**.
- `lua5.1 Tests/harness/forever_tooltip_test.lua` → **FOREVER pins: 304/304 passed**.
- `wowlua_ls check .` → **70 warnings / 0 errors**, identical to the recorded baseline (no suppression added).
- `bash Tools/verify_release.sh --worktree` → **PASS**, including *version 1.1.2 is consistent (TOC, main.lua, options.lua, README)*.
- `luac5.1 -p main.lua diagnostics.lua` → clean. The first build of this change hit Lua 5.1's 60-upvalue ceiling in `onTooltipSetUnit`; both new helpers were moved onto `TT` (the documented remedy) rather than by trimming the function.
- Not verified in game: no client was available for this session. The hover that fires the recovery needs a restricted map with an enemy player present — a battleground, or the engine's forced-restriction cvars (`addonPvPMatchRestrictionsForced` / `addonMapRestrictionsForced`).

## [1.1.1] — 2026-11-27

### Code

- **`Zone:` row is a unit-frame feature on every client family (`main.lua`, `isZoneRowEligibleUnit`, `getUnitZoneName`, `collectActiveUnitSection`).** The row was gated on `isForever and isForeverWatchedFrameUnit(ownerUnit)`, so it could only ever appear on WoW Forever. `C_Map.GetBestMapForUnit` is present on **all five** origin branches with the same documented contract — `"Only works for the player and party members."` — at `MapDocumentation.lua:49-60` on `origin/forever`/`origin/live` and `:25-32` on `origin/classic_era`/`origin/classic_anniversary`/`origin/classic_titan`, so the restriction was a choice, not a client limit. Operator direction (2026-11-26): *"it should be there for unitframes. it should only not work for combat/encounters."* The helper is renamed `isZoneRowEligibleUnit` (the old name claimed a family scope it no longer has) and the `isForever` conjunct is gone, leaving the owner-frame unit token as the gate. Family scope is unchanged — player, target, party`N`, raid`N`; nameplates, focus, pets and target-of-target stay excluded. Suppression is unchanged and remains the only one: `TT:ShouldHideInCombat()` skips the whole unit block, and `isUnitZoneRowRestricted()` skips the map read while the client's own `C_RestrictedActions` reports `AddOnRestrictionType.Combat` or `.Encounter` active (falling back to `InCombatLockdown` where the restriction API does not exist). A unit the client cannot place still produces no row — never a guessed zone. The `/tt diag` `zone row` diagnostic now reports on every family and labels the membership test `eligible=`.
- **`/tt diag` `zone row` diagnostic widened (`main.lua`, `collectActiveUnitSection`).** The row was `isForever`-only, so a missing Zone row on any other family had no diagnostic to attribute it. It now collects on every client and prints `owner unit`, `eligible` and the resolved zone, marked `ok` only when an eligible unit produced a zone.

- **Diagnostics Phase 1 — the report now answers "what is this client, what is installed, how is it configured, is my data intact" (`diagnostics.lua`).** Five new sections, all pure reads:
  - **`session`** — a per-load session id, uptime, character-realm (secret-tested), client build/version/toc, client locale, and the report-format version; the identity is kept in `TT.diagIdentity` so exports can redact it.
  - **`capabilities`** — 24 client APIs probed by dotted path (`C_Map.GetBestMapForUnit`/`GetMapInfo`, `TooltipDataProcessor.AddTooltipPostCall`, `Enum.TooltipDataType.Unit`, `C_RestrictedActions.IsAddOnRestrictionActive`, `Enum.AddOnRestrictionType.Chat`, `C_Secrets.CanCompareUnitTokens`, `C_Traits.*`, `C_SpecializationInfo.*`, `C_Item.*`, `C_AddOns.*`, `C_ChatInfo.SendAddonMessage`, `GameTooltip.FadeOut`, `GetMouseFoci`, `GetItemStats`, `canaccesstable`, `issecretvalue`, `canaccessvalue`, `debugprofilestop`), reported as `present/absent (of N)` plus the sorted absent list. This is the first question on a five-client bug and it had no answer in the report.
  - **`integrations`** — Pawn (API table vs merely loaded), TacoTip Extras (loaded, version, whether it publishes the diagnostics report API), FojjiCore and BetterBlizzFrames presence, BetterBlizzFrames suppression state, the six LibStub libraries as present/absent, and the inspector's family/interface.
  - **`configuration`** — the **effective** configuration, grouped and deterministic: layout, border, background, portrait, behavior-and-row toggles, plus `custom_pos`. Texture/font paths are reduced to their basename, numbers to three decimals, so a report reproduces the player's rendering without leaking absolute paths or locale-specific junk.
  - **`saved-variables`** — `TacoTipConfig` top-level key count and `conf_version`, the inspect cache size, progression history length against its cap, and `TacoTipExtrasDB` schema/rank-row/gear-row counts when Extras is loaded. A report can now distinguish "settings reset" from "settings never persisted".
- **Self-checks with findings that count (`diagnostics.lua`, `collectSelfCheckSection`).** Six invariants evaluated at report time — GearScore module loaded, `BRACKET_SIZE` sane, config version matches the addon (a fresh profile is reported as informational, not a failure), the tooltip unit hook installed, `TT.ev` present, identity captured — and every failure is appended to `problems`, so the verdict degrades instead of the report lying. This is what keeps the diagnostics honest when a future refactor breaks an assumption the harness does not cover.
- **Machine-readable and redactable exports (`diagnostics.lua`).** `TT.DIAG_FORMAT_VERSION = 2` is stamped on every report. `TT:FormatDiagnosticJSON({redact = true})` emits a schema-versioned object (`formatVersion`, `sessionId`, `verdict`, `sections[]` with `label/value/status`, `problems[]`); `TT:FormatDiagnosticExport({redact = true})` keeps the existing markdown contract and gains the same option. Redaction scrubs the character name, the realm and any `Player-<n>-<hex>` GUID, which is what makes a pasted report safe to share. The export function only accepts `opts` as an optional argument, so every existing caller is unchanged. The dashboard's **Export Markdown** card now exports JSON on **Shift-click** (same card, same layout — the button row had no room for a fifth control), with the card's tooltip stating it.
- **Section ordering made structural (`diagnostics.lua`, `DIAG_SECTION_BUILDERS`).** Sections were previously two parallel arrays (`DIAG_SECTION_ORDER` indexed by builder position), so inserting one section silently mislabelled every later section's failure. Ids and builders are now one paired list and `DIAG_SECTION_ORDER` is gone; the linter caught the leftover unused local.
- **Diagnostics split out of `main.lua` into `diagnostics.lua` (`diagnostics.lua` new, `TacoTip.toc`, `main.lua`, 9 harness files).** `main.lua` had reached **199 of Lua 5.1's 200 chunk-level local variables** — one declaration from the file failing to compile, which would have taken the entire tooltip layer down on the client while every other file still loaded. The `/tt diag` report was 21 functions and 5 constants that only the diagnostic command needs, so it now lives in its own TOC-loaded file (`diagnostics.lua`, immediately after `main.lua` `## Version`-order-wise). `main.lua` drops to **174** locals (26 slots of headroom) and the new file starts at 45. Nothing on the tooltip path moved: `recordPortraitTrace`, `getPortraitTraceEntries` and `safeDiagValue` stay in `main.lua` because hot-path renders call them; the split's entire interface is five members published by `main.lua` (`TT.addOnVersion`, `TT.isZoneRowEligibleUnit`, `TT.getUnitZoneName`, `TT.safeDiagValue`, `TT.getPortraitTraceEntries`), with everything else re-derived in the new file (`LibStub`, `CI:IsForever()`, `_G.UnitClass`/`UnitLevel`/`UnitRace`/`UnitCanAttack`/`TT_GS`). `TT.ev` stays initialised in `main.lua`, where the hot-path counters write it. The `/tt diag` handler already guarded on `TT and TT.PrintDiagnostics` and wrapped the call in `pcall`, so a diagnostics failure cannot take the slash command down.
- **Local-budget and split-wiring pins (`Tests/harness/contract_pins_test.lua`).** Three new pins: `main.lua` stays under the 200-local chunk ceiling (counting column-0 declarations plus the three chunk-level locals inside top-level `do` blocks, measured not assumed); `TacoTip.toc` lists `diagnostics.lua` immediately after `main.lua`; and all four diagnostic entry points exist after a full load. Red-proven: 23 padded locals make the budget pin fail while the file still loads (194 column-0 / 197 real), and an empty `TACOTIP_DIAG_OVERRIDE` makes the entry-point pin fail with `collect=nil print=nil traces=nil export=nil`.

### Tooling

- **`wowlua_ls` 0.36 → 0.39: 80 `need-check-nil` errors closed by guarding, not suppressing (`main.lua`, `TacoTip_Extras/Core.lua`, `TacoTip_Extras/RankBrowser.lua`).** The newer analyzer is stricter about values it can prove may be nil. Each finding was fixed at the point of use, with no diagnostic suppression added:
  - `applyPortrait3DUnit` returns early when `portrait` is not a table (the "no model frame on this tooltip" case the analyzer could not rule out).
  - `onGameTooltipSetDefaultAnchor` guards `tooltip`, checks `parent.GetParent` before calling it, and requires `tooltip.SetOwner` to be a function before use.
  - Lazily-created globals (`TacoTipMouseAnchor`, `TacoTipDragButton`) are snapshotted into typed locals before the nil test, so the checks are real branches instead of dead comparisons the analyzer flags.
  - `---@field itemBorderColor`, `---@param memo table` / `---@param count any` / `---@return any` annotations document the shapes the analyzer inferred as `table?`.
  - TacoTip Extras: the debug snapshot's `cellValue(slot and slot.itemID)` plus an early return when `slot` is nil, and a `row` guard in `renderRankRow` with the redundant `and level` dropped from `level > 0`.
- **New baseline: 70 warnings / 0 errors** (was 59/0 under 0.36). The count moved because the newer analyzer reports more warnings on the same code, not because suppression was added; the README `linter:` line records the new number.

### Verification

- **Harness load lists (`Tests/harness/*`).** Seven harnesses carry a hardcoded load order and now load `diagnostics.lua` after `main.lua` (`load_test`, `options_test`, `settings_test`, `taint_test`, `tooltip_test`, `batch4_clock_test`, `batch8_pane_test`); `forever_tooltip_test` and `contract_pins_test` gained a `TACOTIP_DIAG_OVERRIDE` slot in their `order` tables for future red/green proofs, and `settings_test`'s orphan-setting scan now reads `diagnostics.lua` too so a setting only read by the report cannot be reported as dead.
- **Regression pins (`Tests/harness/tooltip_test.lua`).** The old assertion (`zone row is Forever-only (not rendered on this family)`) is superseded by two: the row **renders on every client family** when the client answers the map query, and it is **suppressed by an active combat restriction**. Red-proven by re-adding the `isForever` conjunct: `FAIL zone row renders on this client family` on `TBC_ANNIV` (and every non-Forever family), green on the shipped tree.
- **Gates:** main harness 75/75 (`lua5.1`), `tooltip_test` CLASSIC_ERA/TBC_ANNIV/TITANFORGE `ALL 261 PASS`, FOREVER `ALL 268 PASS`, RETAIL `ALL 267 PASS`, `forever_tooltip_test` 295/295, contract pins 72/72, TacoTip Extras 14/14, font/locale PASS, `wowlua_ls check .` (0.39) **70 warnings / 0 errors**, both `--worktree` verifiers PASS. In-game verification pending.

## [1.1.0] — 2026-11-25

### Code

- **WoW Forever: `UPDATE_MOUSEOVER_UNIT` instant fade no longer compares a secret unit token (`main.lua`, `TT.tooltipIsMouseoverUnit`, `onEvent`).** The event branch asked `GameTooltip:GetUnit()` for the tooltip's unit and compared it with `== "mouseover"` (twice: the event entry and the zero-delay callback). On Forever `GetUnit()` forwards to `TooltipUtil.GetDisplayedUnit` (`Blizzard_GameTooltip/Mainline/GameTooltip.lua:1035`), whose second return is `UnitTokenFromGUID(guid)` (`Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua:34-38`); that API is `SecretWhenUnitIdentityRestricted` (`UnitDocumentation.lua:3296`), so for any unit outside the player/party/raid the token is a secret string and the comparison raised `attempt to compare a secret string value`. Both sites now call one helper that (a) uses `tooltip:IsUnit("mouseover")` when the client exposes it and secrecy-tests the boolean answer, (b) otherwise uses `tooltip:GetUnit()`'s token **only** when it is not secret, comparing through the existing `safeEquals`, and (c) treats a secret or refused answer as "unknown", skipping the shortcut and leaving the tooltip to Blizzard's own fade. Nothing in the path accepts a secret token as an argument (`UnitIsUnit` and `C_Secrets.CanCompareUnitTokens` are both `SecretArguments = "AllowedWhenUntainted"`), and the token is never compared, coerced, cached or stored.

### Verification

- **Regression pins (`Tests/harness/tooltip_test.lua`, block D1b).** Drives the real `OnEvent` for `UPDATE_MOUSEOVER_UNIT` with `instant_fade` on, no Lua-side `IsUnit`, and a `GetUnit()` token marked secret: asserts the secrecy predicate is consulted before any decision, that no error reaches the pipeline sink, and that no fade timer is armed; then asserts a readable `"mouseover"` token still arms the fade. Red-proven against `HEAD`'s `main.lua` (`secretChecks=0`, `2/267 FAILED`) and green on this tree (`ALL 267 PASS`).
- **Gates:** main harness 75/75 (`lua5.1`), `forever_tooltip_test` 295/295, `tooltip_test FOREVER` 267/267, `luacheck main.lua Tests/harness/tooltip_test.lua` 0/0, `Tools/verify_release.sh --worktree` PASS. In-game verification pending.

## [1.0.9] — 2026-11-18

### Code

- **Cursor-anchor position jump fix (`main.lua`, `onGameTooltipSetDefaultAnchor`, `onTooltipShow`, `updateMouseAnchorPosition`).** Synchronously moves `TacoTipMouseAnchor` to the live cursor coordinates inside `onGameTooltipSetDefaultAnchor` and `onTooltipShow` before layout so `anchor_mouse` tooltips no longer flash for one frame at the previous hover's coordinates before jumping to the cursor.
- **Stuck-tooltip & fade-out resurrection fix (`main.lua`, `refreshUnitTooltip`, `isTooltipActiveForRefresh`, `FadeOut` hook, `MODIFIER_STATE_CHANGED`).** On modern data-pipeline clients (`GameTooltip:RefreshData`), `refreshUnitTooltip` now calls `GameTooltip:RefreshData()` instead of `GameTooltip:SetUnit()` (preserving Blizzard's `GetWorldCursor` `fadeOut` state instead of overwriting `infoList[1]`) and bails without mutating the tooltip when `GetPrimaryTooltipInfo()` returns `nil`. Hooked `GameTooltip.FadeOut` (`isFadingOut`, cancelling `delayedTooltipTimer`) and gated async `runGSCallback`, `INVENTORY_READY`, and `TALENTS_READY` refreshes on `isTooltipActiveForRefresh` so fading or hidden tooltips cannot be resurrected after mouse-off. `MODIFIER_STATE_CHANGED` combat reveal uses `GameTooltip:SetWorldCursor(Enum.WorldCursorAnchorType.Default)` over the 3D world when available.
- **Combat Shift-to-Wide suppression (`main.lua`, `TT:IsShiftWideSuppressed`).** When `hide_in_combat` is enabled with `combat_modifier = "SHIFT"`, holding Shift to reveal tooltips in combat no longer forces Compact+Shift (`tip_style = 2`) or Mini+Shift (`tip_style = 4`) tooltips to expand into Wide style.
- **Active mouseover inspect priority & city async pipeline hardening (`Libs/LibForeverInspector/LibForeverInspector.lua`).**
  - Prioritized active `"mouseover"` ahead of `"target"`, party/raid pre-scans, and nameplate sweeps across `PlayerGUIDToUnitToken`, `DoInspect`, `enqueueInspectUnit`, `inspectQueueTickImpl`, `INSPECT_READY`, and `scanNearby`/`scanNearbySlice`.
  - Added a short retry buffer hold (`inspectBufferHoldUntil`, `<= 0.35s`) when an incomplete gear read schedules a `0.15s` `C_Timer.After` retry so background queue ticks and `ScanNearby` no longer clobber Blizzard's single inspect buffer mid-retry, while still letting a brand-new active `"mouseover"` for a different player preempt immediately.
  - Added `isPendingUnitDead()` to release vanished or recycled non-mouseover `inspectPendingUnit` slots early (without triggering timeout backoff) when `PlayerGUIDToUnitToken` is `nil`, scheduled mouseover-pending timeout wakeups when `#queue > 0`, and factored `doInspectInternal` to remove duplicate `CanInspect` probes in `tryScanPlate`.
  - Fixed `cloneForeverTalents` to match the live WoW Forever (Camelot) `{ active, entries = { { index, name, icon, p1, p2, p3 } } }` schema so inspected Camelot talent trees survive `/reload` in `recentCache`.
- **Pawn class fallback, background warm & embedded `/tt` leaderboard Spec column fix (`pawn.lua`, `main.lua`, `options.lua`).** Added `CI:GetUnitData(guid).class` fallback in `pawn.lua` when `GetPlayerInfoByGUID` returns `nil`; added `TT:WarmGearItemData(guid)` when `warmPawnScoreMemoForGUID` sees `pReady == false` in `main.lua`; updated the `/tt` embedded leaderboard Spec column in `options.lua` (`formatEntrySpecText`) to resolve `specID` via `GetSpecializationInfoByID` on non-Forever clients, filter out Forever (Camelot) class-name values, and display `"--"` instead of falling back to `entry.class`.
- **Extras tooltip style sync & Dashboard Diagnostics (`options.lua`).** Changing `tip_style` in TacoTip now notifies TacoTip Extras via `TacoTipExtrasSyncTooltipStyle` to keep tooltip density and Wide two-column layout in sync, and the `/tt` Diagnostics tab now includes an **Extras Diagnostics** button (greyed out when TacoTip Extras is not enabled) that displays Extras' live compatibility, equipment surfaces, P2P sync, and counter snapshot inside the dashboard.
- **Version sync (`TacoTip.toc`, `main.lua`, `options.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`).** Bumped TacoTip from `1.0.8` to `1.0.9`.

### Verification

- **Regression pins (`Tests/harness/tooltip_test.lua`, `Tests/harness/forever_tooltip_test.lua`, `Tests/harness/detect_test.lua`).** Pinned cursor-anchor synchronous placement, `RefreshData()` preference and `GetPrimaryTooltipInfo() == nil` bailout, `FadeOut` async-refresh suppression, `TT:IsShiftWideSuppressed()`, active mouseover inspect priority, `inspectBufferHoldUntil` deferral + mouseover preemption, vanished non-mouseover pending release, and `cloneForeverTalents` persistence round-trip.
- **Gates:** Main harness 75/75 (`lua5.1` and `luajit`), `TacoTip_Extras` 42/42 (`lua5.1`/`lua5.4`/`luajit`), `wowlua_ls check .` 0 errors, and `Tools/verify_release.sh --worktree` PASS. In-game verification pending.

## [1.0.8] — 2026-11-17

### Code

- **BetterBlizzFrames ("Tooltip Tweaks") source guard (`main.lua`, `suppressBBFColorTooltips` / `disableBBFColorTooltipsActive`, `ADDON_LOADED`, `PLAYER_LOGIN`).** `BetterBlizzFrames` (`shared/colorTooltips.lua`) injects a faction atlas badge onto Line 1 alongside TacoTip's class icon, calls `line:SetText(nil); line:Hide()` without reducing `NumLines()`, sets `GameTooltipStatusBar:SetAlpha(0)`, and calls `tooltip:Show()` prematurely inside `AddTooltipPostCall`. Following the `blockFojjiCoreScoreRow` pattern (no `GameTooltip.AddLine`/`AddDoubleLine` overrides), TacoTip now hooks `BBF.ColorTooltips` with `hooksecurefunc` and turns BBF's internal `active` state off at file load, `ADDON_LOADED("BetterBlizzFrames")`, `PLAYER_LOGIN`, and runtime `/bbf` toggles while temporarily holding `BetterBlizzFramesDB.colorTooltips` `false` and restoring it immediately so BBF's SavedVariable stays intact on disk.
- **Defensive tooltip line & HP bar recovery (`main.lua`, `onTooltipSetUnit`).** Ensured reused `TextLeft1..n` FontStrings are re-shown (`line:Show()`) if hidden and `GameTooltipStatusBar:SetAlpha(1)` is restored (secret-guarded) when `TacoTipConfig.show_hp_bar` is enabled.
- **Unit-frame bottom blank-line stretch fix (`main.lua`, `blankUnitFrameInstruction` / `UnitFrame_UpdateTooltip`).** `UnitFrame_UpdateTooltip` appends a blank spacer (`GameTooltip_AddBlankLineToTooltip`, `" "`) plus `UNIT_POPUP_RIGHT_CLICK` (`"Right Click for Frame Settings"`) after `SetUnit` returns and calls `GameTooltip:Show()`. `blankUnitFrameInstruction` previously only set the instruction text to `""` without hiding it, leaving both the `" "` spacer and the blanked row stretching the bottom of unit-frame tooltips across all styles. It now clears and hides both lines, preserves `wideBottomPadding`, and calls `tooltip:Show()` under `inTooltipRefreshShow` to shrink the frame height immediately.
- **Version sync (`TacoTip.toc:2`, `main.lua:11`, `main.lua:9085`, `options.lua:11`, `Tests/harness/load_test.lua:1169,1630`, `README.md`, `CHANGELOG.md`).** Updated `1.0.7` → `1.0.8` after `1.0.7` release.

### Verification

- **Regression pins (`Tests/harness/forever_tooltip_test.lua`).** Pinned `ADDON_LOADED("BetterBlizzFrames")` and runtime `BBF.ColorTooltips()` suppression (verifying `active == false`, zero recursion, and `BetterBlizzFramesDB.colorTooltips == true` preserved) plus `onTooltipSetUnit` recovery of hidden reused `TextLeft2` and faded `GameTooltipStatusBar`.

## [1.0.7] — 2026-11-17

### Code

- **Version tokens (`TacoTip.toc:2`, `main.lua:11`, `main.lua:8782`, `options.lua:11`, `Tests/harness/load_test.lua:1169,1629`).** 1.0.6 → 1.0.7 across the TOC, both `addOnVersion` fallbacks, the `/tt` version line and both load-test version pins; TOC and pins kept consistent.
- **Self GearScore memo (`main.lua:2513-2570, :4252, :8500`).** Added Forever-gated `TT._selfGSMemo` mirroring `_selfPawnMemo`: `getGearScoreMemo` answers for self without inspect items; `setGearScoreMemo` writes a scalar `{score, ilvl}`; the live populator writes it; `PLAYER_EQUIPMENT_CHANGED` invalidates it. Identity via `safeEquals(guid, safeUnitGUID("player"))`; character-frame and non-Forever paths byte-identical; `gearscore.lua` untouched. Root cause: self had no memo, so the `0.2s` re-drive live `GetScore` returned `0,0` on in-flight item data and `:4229` dropped the row.
- **Wide-style bottom pad (`main.lua:4706-4724`).** Kept the flat 4px base pad and removed the initial Forever-only `linesToAddCount * (fontSize + 2)` reserve after the operator's in-game check on 2026-11-17: the reserve drew a blank band exactly as tall as the appended rows, because on Forever those rows are already in the client-measured box by layout time (`ProcessLines -> post-calls -> Show`, `TooltipDataHandler.lua:292-300`, plus the guarded `Show()` refit). Pins now require the exact base pad on every family, row count irrelevant; colors, fonts, FojjiCore row, loot tooltip and other clients unchanged.
- **Extras scanner (`TacoTip_Extras/Scanner.lua`).** `scheduleRemoteItemRetry` calls `failRemote(context, "item-data-timeout")` on retry exhaustion instead of leaving a remote `pending` forever; `captureSpecID` converts `GetSpecialization`'s 1-based index via `GetSpecializationInfo`'s first return. Cache contracts (`MAX_ENTRIES` 128, pending-row eviction order, O(1) `asyncQueueHead`) and scan-disable unchanged.
- **RankSync (`TacoTip_Extras/RankSync.lua`).** Six fixes: throttled queue head `retryAfter` backoff; `lastRespondAt` advanced only after an answer; probes/gear excluded from session `sent`; gear D chunks out of `recordSessionReceive`; stale `joinThenQuery` callbacks token/active guarded; `DeserializeRecord` requires exactly 13 fields. R;2 stride, 240-byte door, `GEAR_MAX_CHUNKS`, `safeNumber`/`safeString`, GUID keys and scan-disable intact.
- **Optimization — width (`main.lua:167-207`).** O(1) stale-cap sentinel: when `maxWidth==0`, one read of line 1's `_tacoTipMaxWidth` skips the ~20-line walk; a stale cap still runs the full clear.
- **Optimization — fonts (`main.lua:1580-1615`).** `lineTooltipFont` returns `(face, readableMask)` threaded into `bundledFallbackForLine`; `normalizeFontPath` made lazy. Left/right detected independently; rememberedMasks path reads no text.
- **Optimization — Extras prune (`TacoTip_Extras/Scanner.lua:201-239`).** `REMOTE_PRUNE_INTERVAL=0.5` and `maybePruneStaleRemoteContexts()` throttle only the `drainAsyncCaptureQueue` call site; event-driven callers (`HandleInventoryReady`, `SeedFromInspectorCache`) stay direct; `pruneStaleRemoteContexts` body byte-unchanged.
- **Optimization — inspector (`Libs/LibForeverInspector/LibForeverInspector.lua`).** Weak-keyed cached entry count maintained at all mutation sites (removes the ~512-entry `pairs()` walk per fresh inspect); per-tick `tickedDistanceSquared` memo shared by range/proximity/`CanInspect`, cleared by a `pcall`-wrapped tick wrapper; one-way `suppressorFamilyUnsupported` latch; `armGuardWindow` gated on `inspectSuppressorInstalled`. Queue-drain hint reuse was already present in the baseline and got a regression pin instead of a redundant edit. Follow-up from Forever city-queue trace & pipeline audit: added coalesced `scheduleQueueWakeup` `C_Timer.After` wake-ups across `DoInspect`, displaced retries, dispatched requests with queued items, `INSPECT_READY`, `PLAYER_REGEN_ENABLED`, and blocked ticks so queued hovers dispatch immediately when `INSPECT_DELAY` or `INSPECT_PENDING_TIMEOUT` opens instead of waiting up to `0.5s` on `queueTicker`; added progressive per-GUID timeout backoff (`noteInspectTimeout` / `lib.inspectTimedOut`, `1.5s -> 3.0s -> 4.0s`, excluding abandoned mouseovers and clearing on `INSPECT_READY`, manual inspect, and zone load) so stalled units yield to queued hovers; and added secret-guarded `_G.UnitTokenFromGUID` fallback in `PlayerGUIDToUnitToken`.
- **Optimization — Forever render/item/diag follow-up (`main.lua`).** Added secret-guarded `_G.UnitTokenFromGUID` fallback to `resolveUnitTokenFromGUID`; skipped redundant `noteGearScoreRetry`/`notePawnRetry`/`WarmGearItemData` on incomplete unpopulated cache records (`scoreData.incomplete and not scoreData.time`); pre-warmed GearScore/Pawn memos and async item-load callbacks off-hover on complete `INVENTORY_READY` (`TT.warmBackgroundScoresForGUID` / `warmPawnScoreMemoForGUID`); added `itemStyledForShow` and `unitFontsAppliedForShow` so `onTooltipShow` skips the duplicate 40-FontString scan (and item border reset) immediately after `itemToolTipHook` / pre-`Show()` `onTooltipSetUnit` on Forever; suppressed duplicate `clear-retain` trace writes when `portrait3D` was already hidden (`not wasShown`); memoized `TT:RestrictionSnapshot()` by 5-flag state code and reused `TT.ev.lastItem` in place on item hovers.
- **Declined (UNKNOWN).** Leftover-line count caching (`main.lua:4420-4432`): pooled lines are rebuilt with fresh client text every `0.2s` re-drive; the only reliable invalidator is `GetText`, forbidden on secret lines. No change.

### Tests

- **Defect pins (`Tests/harness/forever_tooltip_test.lua`, `Tests/harness/tooltip_test.lua`, `TacoTip_Extras/Tests/harness/load_test.lua`).** `VEX-1` self-GearScore (222/223 on HEAD override → 223/223 fixed); wide-style geometry (`boxH=60` vs `contentBottom=70`); Extras specID (2→71) and pending→timeout; RankSync probe-count and throttle; FOREVER pin total 223→265 (42 party pins) →279 with 26 OPT pins →286 with 7 follow-up Forever pins.
- **Forever city-queue & render-dedup pins (`Tests/harness/detect_test.lua`, `Tests/harness/forever_tooltip_test.lua`).** Added 7 `detect_test` pins (`scheduleQueueWakeup` coalesced wakeup + immediate dispatch + `INSPECT_DELAY` wakeup on displaced mouseover, `PlayerGUIDToUnitToken` `UnitTokenFromGUID` nameplate resolution + secret-token rejection, `noteInspectTimeout` 1.5s backoff yielding stalled targets to queued mouseovers + `INSPECT_READY` reset, and abandoned mouseover clean re-inspect) and 7 `forever_tooltip_test` pins (item & unit `OnShow` font-scan dedup, `TT.ev.lastItem` table reuse, `clear-retain` trace suppression on already-hidden portrait, `resolveUnitTokenFromGUID` `UnitTokenFromGUID` fallback, `RestrictionSnapshot` memo consistency, and off-hover complete `INVENTORY_READY` score warmup).
- **Party-frame coverage (`Tests/harness/forever_tooltip_test.lua`).** 42 pins driving party1..4 faithful hovers (owner == resolved == `partyN`), cold-cache, cross-bleed and mouseover variants; mutation-proved (zone→mouseover fails 5, talent→mouseover fails 3, GS memo write disabled fails 4). Four suspected defects ruled out.
- **OPT guard pins (`Tests/harness/forever_tooltip_test.lua:1800+`, `TacoTip_Extras/Tests/harness/load_test.lua`, `Tests/harness/detect_test.lua`).** 26 characterization/cost pins written on baseline `67efbb8` before any edit: dual-face fonts, no-text mask path, stale-cap clear, leftover-line clear, prune TTL/generation. All pass before and after. Cost reductions reproduced on throwaway reverted copies: `DetectScripts` 6→3; `pairs(cache)` 1→0; `distSq` 83→42; probe pcall 1→0; `GetTime` 2→1; width scan-loop 2180→20; prune 20 Hz→2 Hz.
- **Audit and safety gates.** Shape-first secret/return review PASS at pin `origin/forever` build 1.60.1.70888 (`4cd0ab7`); no new production `GetText`, bare `Unit*`, weak predicate, `---@diagnostic disable` or identity re-derivation. `LibForeverInspector` 7,167-line trace: no reproduced defect; red probe on displaced retry disproved as mock state; UNKNOWNs: forced-CVar behavior, `CheckInteractDistance` index-1 semantics, UI-error producer, data-table lines :590-3212 structural-only.

### Docs/Config

- **Version and history (`README.md`, `AGENTS.md`, `MEMORY.md`, `workshop.md`, `hands-up.md`, `CHANGELOG.md`).** 1.0.7 state recorded; 1.0.6 noted as published-but-uncommitted; stale "uncommitted/pending" language replaced; this entry and the README user-facing section updated.
- **`.wowluarc.json`.** Checked against the installed schema (`wowlua-ls/editors/vscode/wowluarc.schema.json`): `flavors` `retail`/`mainline`/`classic`/`classic_era`/`forever` valid (`mainline` an alias), `addonRoot: true` valid, `library` holds `Libs/` subfolders. No edit; `plugins` empty. `wowlua_ls check .` still 69 warnings / 0 errors (47 `undefined-field`, 22 `unused-function`), build `0.0.0`, unsuppressed.

### Verification

- main `run_all.sh` 75/75 on lua5.1/lua5.4/luajit; FOREVER 285/285; Extras 42/42 (14×3); `luacheck .` 0 warnings/0 errors in 70 files; both `verify_release*.sh --worktree` PASS; font and locale suites ALL PASS.
- Offline verdict PASS. No in-game observation: self-hover GearScore, party1..4 rows and Forever wide-style layout require operator confirmation; no in-game performance measured.

## [1.0.6] — 2026-11-16

### Enterprise Large-City Queue, Cache, Retry & Async Callback Hardening

- **Queue & Displaced Retry Recovery (`Libs/LibForeverInspector/LibForeverInspector.lua`).** Fixed `onBlizzardInspectTrigger` synchronously reusing Blizzard's `lastInspectGUID` buffer while leaving `inspectPendingUnit` armed until watchdog expiry; displaced `cacheUnitData` retries whose `lastInspectGUID` moved to another player now reset `retryCount` and re-enqueue the live resolved unit (`retryDisplacedRequeued`) rather than silently abandoning it; added `lib:GetCacheStatus(unitorguid)` (`"fresh"|"retrying"|"backoff"|"stale"|"incomplete"|"missing"`).
- **Duplicate Item Closure Dedupe (`gearscore.lua`).** Extracted `queueItemLoad` and moved `ContinueOnItemLoad` inside `if (not alreadyPending)` across mainhand, offhand, and the 18-slot loop so duplicate item IDs never allocate duplicate callback closures.
- **Deterministic LRU Eviction, Coalesce Fix & Frame-Time Polish (`main.lua`).** Replaced arbitrary `pairs()` half-table wipes in `pruneRetryLedger`, `setGearScoreMemo`/`setPawnScoreMemo` (unified into `evictScoreMemoHalf` with `_seq` LRU stamps), `TT._lastItemsRev`, and `TT:WarmGearItemData` with deterministic oldest/LRU or half-entry eviction; fixed `INSPECT_RENDER_COALESCE` in `INVENTORY_READY`/`TALENTS_READY` so an `incomplete -> complete` transition or changed `_itemsRev` within `0.1s` is never dropped as a duplicate; upgraded `TacoTip_GSCallback`'s scalar `gsCallbackPending` to a bounded `16`-slot FIFO queue (`gsCallbackQueue`) and kept off-hover `WarmGearItemData` warming active when late callbacks finish with uncached slots; memoized cursor coordinates in `TacoTipMouseAnchor` so stationary `anchor_mouse` hovers skip `ClearAllPoints`/`SetPoint`; and hoisted `WORLDMAP_RESTRICTION_KEYS`.
- **Regression Tests & Version Bump (`Tests/harness/tooltip_test.lua`, `Tests/harness/load_test.lua`, `TacoTip.toc`, `main.lua`, `options.lua`, `README.md`).** Pinned `CI:GetCacheStatus`, concurrent multi-GUID FIFO `TacoTip_GSCallback`, and LRU score-memo eviction; bumped version to `1.0.6`.

## [1.0.5] — 2026-11-15

### Non-Latin (`ru`/`cn`/`ko`/`tw`) tooltip font fix, license update, upstream attribution & v1.0.5 version sync

- **Non-Latin Script Font Resolution (`main.lua`, `textures.lua`).** Fixed missing-glyph boxes (`□□□`) on English clients for Russian, Simplified/Traditional Chinese, and Korean names/guilds in `Wide` style, normal styles, and non-unit tooltips (such as the Who List and Social/Guild hovers):
  - `applyLineFont` in `main.lua` now verifies live `line:GetFont()` (normalized path & size) alongside `_tacoTipFont` so Blizzard's C++ `SetText`, `AddLine`, `AddDoubleLine`, `ClearLines`, and `SetFontObject` resets back to `Fonts\FRIZQT__.TTF` never leave a stale `_tacoTipFont` cache skipping `SetFont`.
  - `onTooltipShow` now calls `applyTooltipFonts(tooltip)` for non-unit tooltips (Who List, Guild/Friends/Chat hovers, hyperlinks, spells, excluding Forever loot tooltips) with a guarded `Show()` resize when a font updates, and also re-verifies fonts on shown unit tooltips before presentation; `OnTooltipSetSpell` calls `applyTooltipFonts(tooltip)` after clearing visuals; and `onTooltipSetUnit` falls back to `TT.ApplyTooltipFonts(tooltip)` when `ApplyRememberedLineFonts` finds no cached masks.
  - `textures.lua` adds `Fonts\MORPHEUS.TTF` and `Fonts\SKURRI.TTF` to `FACE_SCRIPT_COVERAGE`, normalizes forward/backslashes in `TT.PickScriptFont`, and expands `detectScripts` for Cyrillic Supplement (`U+0500–U+052F`), Hangul Jamo (`U+1100–U+11FF`), and CJK Radicals/Compatibility/Fullwidth/Ext-B ranges.
- **License & Attribution (`LICENSE`, `THIRD_PARTY_NOTICES.md`, `README.md`, `TacoTip.toc`, core Lua headers).** Updated `LICENSE` and `THIRD_PARTY_NOTICES.md` to explicitly include upstream copyright and attribution for **kebabstorm**'s original **[TacoTip (GearScore & Talents & Item Level)](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)** alongside **AcidBomb**'s cross-engine maintenance; added attribution headers across `main.lua`, `options.lua`, `gearscore.lua`, `pawn.lua`, and `Libs/LibForeverInspector/LibForeverInspector.lua`; added `## X-Credits` and upstream credit in `TacoTip.toc` and `README.md`.
- **Character Frame Hover Tooltips, 6-Stage Forever Progress Bar & Progression Tab Polish (`main.lua`, `options.lua`).** Added detailed `OnEnter`/`OnLeave` tooltips to Character Frame `Item Level` and `GearScore` readouts (`TT.foreverStatsFooter` on Forever and click-through `hoverHit` frames on Classic/TBC/Titanforge/Retail); calibrated `TT.FOREVER_GS_SECTIONS` to 6 formula-accurate stages (`Leveling 0–550`, `Pre-Raid 550–800`, `Tier 1 800–1000`, `Tier 2 1000–1180`, `Tier 3 1180–1300`, `??? 1300+` dynamic cap) with segmented background tint bands, zero-GS fill hiding, and `OnSizeChanged` relayout; and enhanced the `Progression` tab (fixed `xpBarFill` `654→734` width bug, added portrait border, 3-column Milestone Summary strip, distinct `def.icon` trophy artwork + progress hints, explicit `chronicleOffset = 0` filter reset, empty-state message, proportional scrollbar thumb, and upgrade-delta tooltips).
- **World Map Player Pin Script Fonts (`main.lua`).** Added `TT.IsWorldMapPinTooltip`, `TT.CanStyleWorldMapTooltip`, and `UnitPositionFrameMixin.UpdateUnitTooltips` / `Blizzard_WorldMap` hooks so open-world map player pins render `ru`/`cn`/`ko`/`tw` scripts cleanly while strictly skipping any map-pin styling during `InCombatLockdown`, `IsInInstance`, `IsEncounterInProgress`, or active `C_RestrictedActions` restrictions.
- **Version Sync (`TacoTip.toc`, `main.lua`, `options.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`).** Bumped `TacoTip` version to `1.0.5` and added regression tests in `Tests/harness/font_test.lua` and `Tests/harness/forever_tooltip_test.lua`.

## [1.0.4] — 2026-11-15

### Wide tooltip (`wide_style`) bottom padding, continuation-line anchor recovery & layout resize

- **Bottom Padding & Resize Fit (`main.lua`).** Added `TT:ApplyTooltipBottomPadding(tooltip, bottomPad)` to apply interior bottom padding for `wide_style` tooltips (`4px` base scaling gently above 12pt tooltip font sizes), preserved it across Blizzard's `GameTooltip_CalculatePadding` `<OnShow>` reset in `onTooltipShow`, gated `clearPowerBarPadding` off while `wide_style` is active when no power bar is shown, cleared `state.wideBottomPadding` on `clearTooltipVisuals`, and triggered a guarded `pcall(tooltip.Show, tooltip)` (`state.inTooltipRefreshShow`) when already shown after `applyTooltipFonts` and `applyTooltipMaxWidth` so the tooltip frame fits its final fonts, continuation anchors, and bottom padding cleanly while leaving non-wide tooltips (`tip_style = 3`), Forever loot tooltips, and all line colors (yellow/gold `Target:` and `Talents:`) unchanged.
- **Wide Continuation-Line Anchor & Reset Hygiene (`main.lua`).** Fixed `wide_style` continuation-line anchoring to stop reading mutated loop variable `n`, skip anchoring unused lines when `linesToAddCount == 0`, widen `clearTooltipVisuals` line cleanup from a fixed `20`-line cap to `math.max(NumLines, 20)`, and pair `_tacoTipWideAnchor` with a secret-safe `pcall(nextLeft.GetPoint, nextLeft, 1)` verification (`isSecretValue` guards on `pt`, `relTo`, `relPt`, `offX`, `offY`) so C++ `ClearLines()` resetting `nextLeft` back to a hidden line during `keepModel` / same-unit refreshes is caught and re-anchored below `anchorLine` without leaving a phantom gap above `Target:` or clipping the bottom `GearScore` row.
- **Populated-City Queue, Cache Eviction & Async Nameplate Slicing (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`).**
  - Fixed `lib:DoInspect` silently dropping new hovers when `now >= nextInspectTime` and `inspectPendingUnit` was held by another unit: expired pending slots now clear immediately and busy slots fall through to `enqueueInspectUnit` instead of returning `nil`.
  - Replaced O(N×46) per-retry `evictCacheEntries` walks with a single O(45) `buildLiveGUIDSet` lookup run only on non-retry writes when over `CACHE_MAX_ENTRIES` (`512`), adding `<600s` LRU candidate trimming so crowded cities stay bounded without frame hitches.
  - Added `lib.lastInspectGUID` validation inside `cacheUnitData`'s `CACHE_RETRY_DELAYS` callback (stopping stale retries once another inspect overwrites the client buffer) and `PlayerGUIDToUnitToken` fallback in `INSPECT_READY`.
  - Eliminated per-call `pcall` closure allocations in `inspectDistance`, `inspectDistanceSquared`, and `scanNearby`, reused Priority 2 role buckets in `inspectQueueTick`, time-sliced `scanNearby` across 20-plate slices with async `C_Timer.After(0.05)` continuation when `> 20` plates exist, suppressed background nameplate sweeps while `mouseover` is pending or queue depth is high (`>= 15`), and stopped `TT:WarmGearItemData` from double-counting existing `itemID`s in `_gearWarmCount`.
  - Replaced static `20s` failed-read parking with a short progressive ladder (`CACHE_FAILED_BACKOFFS = { 1.5, 3.0, 4.0 }`) and capped GearScore retry backoff at `GS_RETRY_MAX = 2.0s` (`main.lua`) so missed city hovers recover quickly; added automatic `PLAYER_REGEN_ENABLED` combat-drop queue flushing, `PLAYER_ENTERING_WORLD` portal/zone state reset, and `PLAYER_FOCUS_CHANGED` focus auto-inspect; promoted active queued `mouseover` entries ahead of Priority 2 raid/party pre-scans in `inspectQueueTick`; added background GearScore pre-scoring (`warmGearScoreMemoForGUID`) in `TacoTip_GSCallback` when late item loads land after the cursor moves away; and hooked `InspectFrame_Show`/`InspectUnit` (and `ADDON_LOADED` for `Blizzard_InspectUI`) via `hooksecurefunc` to clear failure parks and capture manual Blizzard inspect snapshots without redundant `NotifyInspect` calls.
- **Bounded Cross-Reload Recent Inspect Cache (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `options.lua`).**
  - Added `RECENT_CACHE_MAX_ENTRIES = 128` and `RECENT_CACHE_TTL = 1800` (30-minute epoch TTL via `GetServerTime`/`time`), `lib:ExportRecentEntry(guid)`, `lib:PruneAndTrimRecentTable(recentTable, maxEntries, maxAgeSeconds)`, and `lib:RestoreRecentCache(recentTable, maxAgeSeconds)` in `LibForeverInspector`, stripping secrets and self-entries, preserving fresher live records, remapping epoch ages onto `GetTime` (`never 0`, even across full client restarts) so `<300s` snapshots skip redundant re-inspects across `/reload` while `300s–1800s` snapshots remain scorable on hover/companion seeding and eligible for background refresh, and updated `evictCacheEntries` + `/tt diag` age formatting (`cached.time ~= 0`).
  - Added `TT:SaveRecentInspectEntry(guid)`, `TT:SaveRecentInspectCache()`, and `TT:RestoreRecentInspectCache()` in `main.lua` backed by `TacoTipConfig.recentCache` (with `options.lua` `SafeSanitizeConfig` type-guarding): restores on `ADDON_LOADED`, saves incrementally when complete `INVENTORY_READY` and `TALENTS_READY` snapshots commit, and prunes/flushes cleanly on `PLAYER_LOGOUT`. Paired with `TacoTip_Extras` `v1.3.0` (`Scanner.SeedFromInspectorCache`), which asynchronously seeds these restored entries into Extras' cache and `RankDB` leaderboard after reloads.
- **Version Sync & Regression Tests (`TacoTip.toc`, `main.lua`, `options.lua`, `Tests/`, `README.md`, `CHANGELOG.md`).** Bumped `TacoTip` version to `1.0.4` across `TacoTip.toc`, `main.lua`, `options.lua`, `Tests/harness/load_test.lua`, `README.md`, and `CHANGELOG.md`, and added regression tests in `Tests/harness/tooltip_test.lua` and `Tests/harness/detect_test.lua` covering `wide_style` anchor recovery, bottom padding scaling/`OnShow` preservation, busy-slot `DoInspect` enqueueing, async nameplate slicing, `<600s` city cache bounding, overwritten inspect buffer retry cancellation, `1.5s -> 3.0s -> 4.0s` progressive backoff, `2.0s` GS retry cap, off-cursor `TacoTip_GSCallback` memo warming, active `mouseover` priority over Priority 2 raid scans, lifecycle event hooks (`PLAYER_FOCUS_CHANGED`, `PLAYER_REGEN_ENABLED`, `PLAYER_ENTERING_WORLD`), Blizzard `InspectFrame_Show` buffering, and bounded cross-reload `recentCache` persistence/expiry/restoration.

## [1.0.3] — 2026-11-14

### WoW Forever character-frame GearScore, secret-safe item quality tooltip borders, combat hiding with modifier key override & Forever dashboard progression stages

- **WoW Forever (`16001` / Camelot) Character Frame Item Level & GearScore (`main.lua`).** Gated strictly on `isForever`, added a dedicated stats-pane footer (`TT.foreverStatsFooter` / `TT:RefreshForeverCharacterStatsFooter`) anchored in the 30px bottom strip of `CharacterStatsPaneScrollBox` below Blizzard's scroll divider (`UI-Character-Info-ScrollLine`), showing Item Level and GearScore without creating a second floating badge or touching `ScrollBox`, `DataProvider`, `PAPERDOLL_STATINFO`, or `PAPERDOLL_STATCATEGORIES` so `ScrollBoxListView:InvokeInitializers` and `ShowStatusBarText` remain untainted in combat/encounters while preserving Classic Era, TBC Anniversary, Titanforge, and Retail layouts untouched.
- **Secret-Safe Item Tooltip Quality Borders (`main.lua`, `options.lua`).** Added `tooltip_border_item_quality` (default `true`), `TT:GetItemQualityBorderColor(quality)`, and `itemToolTipHook` / `onTooltipShow` border color resolution across `GameTooltip`, `ItemRefTooltip`, and `ShoppingTooltip1/2`. Checks `TT.tooltipDataReadable`, `type(v) ~= "nil"`, and `not isSecretValue(v)` before every `GetItemInfo` / `GetItemQualityByID` / `GetItemQualityColor` call and before storing or comparing returns, schedules async item-load refresh for uncached items, resets cleanly on `clearTooltipVisuals`, and leaves Forever loot-window tooltips (`isForeverLootTooltip`) untouched.
- **Combat Tooltip Hiding with Modifier Key Override (`main.lua`, `options.lua`).** Added `combat_modifier` (`"NONE"` default, `"SHIFT"`, `"CTRL"`, `"ALT"`) alongside `hide_in_combat` (`false` default). Added a dedicated **`Combat Hiding`** section in the `/tt` dashboard (`General`) and matching controls in Blizzard Options (`buildRootPage`) where enabling combat hiding unlocks the modifier selector; holding the configured modifier key during combat dynamically reveals mouseover unit tooltips via `MODIFIER_STATE_CHANGED`, and releasing it or entering combat without the modifier hides them (`TT:ShouldHideInCombat`, `PLAYER_REGEN_DISABLED`), using `TT` methods to keep `onTooltipSetUnit` under Lua 5.1's 60-upvalue limit.
- **WoW Forever Dashboard Header GS Progress Bar Sections (`options.lua`).** Added `TT.FOREVER_GS_SECTIONS` and `TT:GetForeverProgressSection(score)` gated strictly on `CI:IsForever()` to divide the dashboard progression bar into labeled **Pre-Raid**, **Tier 1**, **Tier 2**, **Tier 3**, and **`???`** milestones with stage dividers and hover breakdown tooltips, keeping Classic Era, TBC Anniversary, Titanforge, and Retail progression scaling unchanged.
- **Packaging, Tests & Release Sync (`.gitattributes`, `TacoTip.toc`, `Tests/`).** Excluded unreferenced `/Media/Background/**` and `/Media/Borders/**` asset folders from release archives in `.gitattributes`; bumped `TacoTip` version to `1.0.3` across `TacoTip.toc`, `main.lua`, `options.lua`, `README.md`, `CHANGELOG.md`, and `Tests/harness/load_test.lua`; added regression assertions in `Tests/harness/forever_tooltip_test.lua` and `Tests/harness/tooltip_test.lua`.

## [1.0.2] — 2026-11-12

### Wide tooltip fix, dashboard GS progression bar, portrait diagnostics, inspect/cache/queue optimization & secret-safe retry isolation

- **Wide Tooltip Right-Edge Ellipsis (`...`) Fix (`main.lua`).** In `Wide` mode, `ApplyTooltipMaxWidth` was constraining non-unit tooltips (item, spell, and comparison tooltips with right-justified sub-lines like `Two-Hand` / speed), causing Blizzard's right-column text to truncate with `...`. Non-unit tooltips now bypass TacoTip's width lock while preserving configured width bounds on unit tooltips.
- **Dashboard Header GearScore Progression Bar (`options.lua`, `main.lua`).** Added an interactive `0 GS -> Client Max BiS Cap` progression bar (`GetGearScoreProgressCap`, `GetProgressionBarSnapshots`) to the `/tt` dashboard header beside the TacoTip branding. Features live fill %, cursor marker, and up to 18 chronological hoverable milestone pins showing recorded timestamp, GS, Gear Rank/title, average iLvl, and equipped upgrade link.
- **3D Portrait Lifecycle Stabilization & Deep Diagnostics (`main.lua`, `options.lua`).** Extracted `applyPortrait3DUnit` so `portrait:Show()` runs **before** `ClearModel()`/`SetUnit(unit)` (matching Blizzard `InspectPaperDollFrame`, preventing `SetUnit` failures after `clear-retain` hides the model frame); deferred pre-`Show()` `TooltipDataProcessor` `SetUnit(false)` outcomes on Forever/Retail cleanly to `onTooltipShow` without counting spurious failures; stopped caching failed units into `tacoTipModelKey` (`_tacoTipFailedKey` caps retries cleanly while hiding empty 3D frames on `CanSetUnit=false` or shown `SetUnit=false`); ensured `OnHide` tears down stale portraits when the tooltip is hidden; added `p3v` (`IsVisible`) and `uvis` (`UnitIsVisible`) telemetry to structured portrait traces; and fixed the duplicate denominator in `/tt diag`'s `portrait pipeline` failure-rate formatting.
- **WoW Forever 40-Yard Inspect Verification (`Libs/LibForeverInspector/LibForeverInspector.lua`).** Confirmed WoW Forever (`isForever`, Project 18 Camelot, interface `16001`) retains `NEARBY_ASK_YARDS = 40` and the `(isRetail or isForever)` either-signal inspect gate (`CanInspect` OR `CheckInteractDistance`) alongside fast `INSPECT_DELAY = 0.4` and `INSPECT_PENDING_TIMEOUT = 1.2`, while keeping Classic Era / TBC / Titanforge invariants intact.
- **Inspect Queue & Cache Engine Optimization (`Libs/LibForeverInspector/LibForeverInspector.lua`).**
  - Replaced `inspectQueueTick` Priority 2's upfront 40-member `CanInspect` scan + `table.sort` + candidate table allocations with 4 role-priority buckets (`Tank > Healer > DPS > None`) evaluated lazily in priority/index order, probing `CanInspect` only until the next inspect dispatches.
  - Added `gateAlreadyChecked` fast path on `requestInspectImpl` when called immediately after `lib:CanInspect` on the same stack (`DoInspect`, Priority 1/2/3), cutting synchronous `CanInspect`/`CheckInteractDistance` probe overhead in half.
  - Combined `evictCacheEntries` into a single pass over `lib.cache` and added bounded `pruneRejectLedger` pruning (`REJECT_LEDGER_CAP = 512`) for `inspectRejected` and `inspectOutOfRange`.
- **Minimap Launcher Icon (`main.lua`, `options.lua`, `TacoTip.toc`, `Libs/LibDataBroker-1.1`, `Libs/LibDBIcon-1.0`).** Added a toggleable `LibDBIcon-1.0` minimap button (`show_minimap` default `true`, `/tt minimap` or `/tt icon`, Blizzard Settings + Dashboard `General` toggle) using `logo.tga`, opening the `/tt` Dashboard on left-click, Diagnostics on right-click, and the tooltip mover anchor on Shift-left-click.
- **Secret-Safe Caches & Decoupled Retry/Fallback Architecture (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `pawn.lua`).**
  - Guarded `inventoryItemLink`, `GetComparisonAchievementPoints`/`GetTotalAchievementPoints`, `getPlayerGUID` (`pcall` `GUIDIsPlayer` + `safeUnitIsPlayer`), `getModernSpecInfo`, `getModernSpecData`, and `GetModernSpecializationIcon` against secret values before reading, comparing, or writing to `lib.cache` or `specializationIconCache`.
  - Guarded `pawn.lua` caches and metadata reads (`GetLastCacheTime`, `GetSpecialization`, `GetActiveTalentGroup`, `GetPlayerInfoByGUID`, `PawnGetScaleColor`, `GetSpecializationName`, `RequestLoadItemDataByID`), deduped `ContinueOnItemLoad` closures for identical equipped item IDs, and skipped uncached item warmup requests when `pawnLoadedScaleName` finds no matching scale.
  - Filtered secret `specName`/`specColor`/`pawnScore`/`ilvl` inside `TT.setGearScoreMemo` and `TT.setPawnScoreMemo`.
  - Decoupled Pawn retries (`_pawnRetry`, `clearPawnRetry`, `pawnRetryDue`, `notePawnRetry`) from GearScore retries (`_gsRetry`) so missing Pawn scales/items never re-arm or clear GearScore's exponential backoff (and vice versa), and deduplicated `WarmGearItemData` within a render.
  - Added monotonic `_itemsRev` tracking on committed `data.items` snapshots so intermediate incomplete `INVENTORY_READY` retries preserve `_gsRetry`/`_pawnRetry` backoff instead of resetting to `0.5s`.
  - Replaced wholesale 512-entry wipes in retry/warm/memo ledgers with expired-entry pruning and half-table trimming.
- **Version & Gates (`2026-11-12`).** Bumped version to `1.0.2` in `TacoTip.toc`, `main.lua`, `options.lua`, `README.md`, `CHANGELOG.md`, and `Tests/harness/load_test.lua`; added regression pins across `secretguard_test.lua`, `detect_test.lua`, and `tooltip_test.lua`.

## [1.0.1] — 2026-11-12

### Hardening pass: nil/type guards on the tooltip, overlay and options paths, and a wider static-analysis gate

Every edit below keeps the shipped behaviour on a healthy client. What changes is the failure mode: a site that could index a value the analyzer cannot prove is now guarded, coerced, or answered explicitly.

- **Unit-tooltip render path (`main.lua`).** `onTooltipSetUnit` no longer assumes a tooltip object or a well-formed `linesToAdd` record. `NumLines()` is called only when `tooltip.NumLines` is a function; the guild/level line bookkeeping (`TacoTipGuildLineIndex`, `TacoTipLevelColorLineIndex`, `TacoTipGuildLineText`, `TacoTipLevelColorLineText`) is written only when a tooltip is present; `AddLine`/`AddDoubleLine` are guarded the same way; and a nil record ends the loop with `break` instead of raising on `v[1]`.
- **Non-wide tooltip line colours are taken from the record's own shape.** `addLineDouble` keeps the right-hand text in `[2]` and its colours in `[3]..[8]`, while `addLineSingle` keeps colours in `[2]..[4]`. Reading a double record as a single one handed the right-hand **text** to a colour parameter, which the C API refuses. The path now concatenates a double record's right-hand text onto one line (non-wide tooltips have no right column), reads each channel with `tonumber`, and falls back to white `(1, 1, 1)` for a record that matches neither shape, so a string can never reach `SetTextColor`/`AddLine`.
- **Pawn score.** A `pScore` that is not a number is coerced to `0` on the success branch, and the `> 0` test runs only for a number.
- **Power bar.** `TacoTipPowerBar.Update` is installed with `rawset` a few lines above its call site, so the analyzer sees a bare `StatusBar`. The call is now `local powerBar = TacoTipPowerBar --[[@as any]]` plus a `type(powerBar.Update) == "function"` test — the same runtime object, one fewer unprovable method call.
- **Refresh, equipment walk and diagnostics.** `RefreshOpenUnitTooltip` refuses a non-string unit and records `tostring(err)`; `EvaluatePlayerEquipment` calls `GetItemInfo` only when a link exists; `CollectDiagnostics` names the pcall result `rawProblems` so the "collection failed" table and the collected table can never share a name.
- **Character pane.** `InitCharacterFrame` returns `true` after creating the four font strings, and `RefreshCharacterFrame` captures `TT.InitCharacterFrame` once and calls it as a function (`initCharacterFrame(TT)`), so the early-return contract is readable at the call site.
- **Inspect pane.** `InitInspectFrame` marks itself done on entry (`TT.InitInspectFrame = nil`) and `RefreshInspectFrame` captures the method, stops when it answers `false`, and no longer clears the field itself. The three event arms — `ADDON_LOADED` for TacoTip, `ADDON_LOADED` for `Blizzard_InspectUI`, and `INVENTORY_READY`/`TALENTS_READY` — call it through `type(TT.InitInspectFrame) == "function"` plus `pcall` and then clear the field. This is the same one-shot shape as `InitCharacterFrame`. Note the consequence, recorded rather than hidden: because the initialiser clears the one-shot on entry, the `Blizzard_InspectUI` pass only installs `guardBlizzardInspectGuildFrame` when the overlay is still pending at that point; if the overlay was already initialised before Blizzard's guild-update global existed, the guard is not installed afterwards.
- **Options (`options.lua`).** `createOptionsDropdown` parents its label and description on `parent or _G.UIParent`, and the dashboard's trophy unlock date is `tostring`'d before being concatenated into the tooltip text.
- **Tooling (`.wowluarc.json`).** The ignore list no longer suppresses `doc-field-no-class`, `doc-func-no-function`, `duplicate-doc-alias`, `duplicate-doc-field`, `duplicate-doc-param`, `undefined-doc-class`, `undefined-doc-name` and `undefined-doc-param`, so `wowlua_ls` reports documentation drift again. Measured on this tree: 0 errors, 136 warnings — 70 `need-check-nil`, 56 `undefined-field`, 5 `redundant-parameter`, 3 `invalid-op`, 2 `type-mismatch`. Recorded, not suppressed; this pass did not chase them.
- **Harness updated to match the code, not the other way round.**
  - `batch8_pane_test`'s frame mock returns a no-op function for every unknown key; `mover` is a **data field** there (nil until the add-on assigns a drag handle), so it joins `action`/`spellId`/`unit` in the nil list. With a function there, the character overlay skipped `CreateMover` and then called `Foo.mover:Hide()` on that function.
  - `tooltip_test` keeps a reference to `TT.InitInspectFrame` at load and re-arms it before the `Blizzard_InspectUI` drive, because the initialiser is a one-shot that earlier blocks in the same file consume against stub inspect frames.
  - `load_test` follows the TOC: the `## Version` pin and the diagnostics `version:` line both read `1.0.1`.
- **Version.** `TacoTip.toc` `## Version: 1.0.1`; the `GetAddOnMetadata` fallback string in `main.lua` and `options.lua` follows it; the README's `version:` and release badge follow the TOC (the release verifier cross-checks all three).
- **Gates (2026-11-12).** `run_all.sh` 75/75 on lua5.1 and 75/75 on luajit; TacoTip Extras 42/42 across lua5.1/lua5.4/luajit; `verify_release.sh --worktree` PASS; `verify_release_extras.sh --worktree` PASS; `luacheck` 2 warnings / 0 errors in 91 files (both warnings are in the Extras package — see its changelog); `wowlua_ls check .` 0 errors.
- **Not claimed.** No in-game verification of this build; the guards were written against the generated client documentation and the static analyzer, not against an observed failure on a live client.

### 2026-11-12 — one bundled face per non-roman language, picked per tooltip line

- **The reported defect.** A player's name and guild name are the *other*
  player's data, so they can be in a script the client's own face has no glyphs
  for. `applyTooltipFonts` applied **one** face — `TT:GetResolvedTooltipFont()`,
  resolved from the client/addon locale — to every line, including Blizzard's
  own header rows. On an English client that face is the roman
  `Fonts\FRIZQT__.TTF`, so a Russian guild name drew one missing-glyph box per
  character on line 2 while every other line read normally. The face was keyed
  off the wrong thing: a guild name is not a locale string, and it never appears
  in `TACOTIP_LOCALE`, so no locale — client or addon — can describe it.
- **The pick is per line now.** `textures.lua` owns a face→script coverage table
  and `TT.GetScriptFontPath(basePath, text)`; `main.lua`'s `applyTooltipFonts`
  asks it per line and caches the answer on the existing `_tacoTipFont` field, so
  a re-render is still zero work. The detector keys on UTF-8 lead bytes —
  Cyrillic `D0-D3`, Hangul syllables `EA-ED`, CJK/kana `E3-E9` — with an ASCII
  fast path that bails on one byte-class scan. CJK outranks Hangul outranks
  Cyrillic for a mixed line, because one bundled face draws CJK with Hangul
  while none draws Cyrillic with CJK.
- **TacoTip carries its own faces** under `Media/Fonts/`, one per non-roman
  language: **Noto Sans Regular** (569 KB; Latin-1 + Latin-Ext-A + Cyrillic
  256/256), **NanumGothic Regular** (2.05 MB; Latin + Hangul 11172/11172) and
  **WenQuanYi Micro Hei** (4.63 MB; Latin + accents + CJK unified 20932/20992 +
  Hangul + kana, which is why it serves zhCN and zhTW from one file). Sizes are
  the decision, measured not guessed: Noto Sans SC/TC/KR are 17.7 / 11.9 /
  10.4 MB. Droid Sans Fallback (3.45 MB) was measured and rejected — it has
  **no basic Latin at all** (`A-Za-z` 0/52), so a mixed `<中文> name` line would
  be boxes on the Latin half.
- **A roman client is not given a font.** The bundled entries are claimed per
  language in `SCRIPT_FONTS` and dropped from the picker when the display locale
  is roman: they exist to fix a line, not to restyle the player's interface.
  A SharedMedia face the player picked is never overridden — it is not in the
  coverage table, and an unknown face keeps the player's choice.
- **A secret text is never read.** The line's text can be secret on Forever (an
  item tooltip's client rows carry secret line data) and `find` on a secret
  raises; the secrecy test runs first, and a text that may not be read keeps the
  resolved face rather than aborting the rest of the appearance pass.
- **A restricted tooltip still gets its glyphs.** In instanced combat and
  encounters the client's own tooltip lines are secret: the addon may not read
  them, but the client still draws them. The mask a line carried while it *was*
  readable is now remembered per unit GUID and line index (`TT._unitLineScript`,
  capped at 256 units), and the unreadable-header path re-fonts the tooltip from
  that mask through `TT.ApplyRememberedLineFonts`. A mask is a whole number
  derived from text the addon was allowed to read — no secret value is read,
  compared, formatted or stored on that pass, so a Russian guild name keeps the
  Cyrillic face in a boss fight instead of falling back to box-per-character.
  A unit that was never readable records nothing and is drawn by the client as
  before. `textures.lua` splits the decision into `TT.PickScriptFont(basePath,
  mask)` (the restricted path) and `TT.GetScriptFontPath(basePath, text)` (the
  readable one). The pin drives a sentinel whose `__tostring`, `__eq` and
  `__concat` all raise, so any accidental touch is a hard failure.
- **Licenses travel with the files** (`OFL-NotoSans.txt`,
  `OFL-NanumGothic.txt`, `LICENSE-WenQuanYiMicroHei.txt`), the package
  allowlist admits `Media/Fonts/*`, and the font rows are in
  `THIRD_PARTY_NOTICES.md`.
- **Pins.** `font_test` grades the detector and every pick case (roman /
  Cyrillic / Korean / Chinese base × four scripts, SharedMedia untouched, nil
  text, bundled Chinese already covering Hangul). `forever_tooltip_test` P12b
  renders a Cyrillic guild line and asserts both that line's face and its Latin
  neighbour's — red on a pre-fix `main.lua` copy, green now. Gates: **75/75
  `run_all.sh` invocations**, `font_test` / `locale_test` / `textures_test` ALL
  PASS, `verify_release --worktree` PASS.

### 2026-11-10 — power-bar secret guard and static secret-value analysis (folded into 1.0.0)

Recorded here rather than as a new version: the token stays `1.0.0`.

- **The power bar no longer compares a possibly-secret value.** `main.lua` read `UnitPowerMax`/`UnitPower` through `pcall` and then tested `max ~= nil` / `cur ~= nil` *before* the `isSecretValue` check at `:3669`. `pcall` guards the call, not the answer: the `~=` is the operation that raises, so on Forever a restricted unit's secret power value would throw on the guard line and take the bar update with it. Both now use `type(v) ~= "nil"`, which decides presence without comparing, and the values still reach `SetMinMaxValues`/`SetValue` untouched — the sink Blizzard marks `AllowedWhenTainted` + `BarValue`.
- **`TT.isSecretValue` is declared as a secret guard.** It was a local alias of the function, which static analysis does not follow; it is now an annotated local wrapper with identical behaviour, so `if (isSecretValue(v)) then return end` narrows for every consumer.
- **Every guard in the root addon is declared.** `gearscore.lua` and `pawn.lua` carry `---@secret-guard` on their local `isSecretValue` and `---@return string?` on `getPlayerGUID`. The two comparisons that shared a boolean expression with their own guard — `pvpName` in the honor-rank row and `cls` in the hunter check — were **restructured, not suppressed**: the secrecy test now runs as its own `if`, so the `~=`/`==` is only reached once the value is known plain. No `---@diagnostic disable` was added anywhere in either addon.
- **Return shapes were read from the generated client documentation, not assumed.** `UnitPVPName` returns one non-nil `string` that may be secret (`SecretWhenUnitIdentityRestricted`); `UnitClass` is `MayReturnNothing` with `className` `ConditionalSecret` but `classFilename` plain, so the third pcall result (`cls`) is the class filename; `UnitGUID` returns a nilable `WOWGUID` that may be secret. Each restructure follows from those, not from what the call "usually" looks like.
- **Three stale `inject-field` suppressions removed.** The portrait-anchor path carried `---@diagnostic disable-next-line: inject-field` on `state.portraitSide`, `state.portraitAnchored` and `portrait._tacoTipInvert`. One of them pointed at a comment line rather than a statement, and the identical writes at `main.lua:1647`, `:1658` and `:1661` had no suppression at all. Deleting all three produces **zero** diagnostics, so the shipped code now contains no `---@diagnostic disable` anywhere.
- **Tooling:** `wowlua_ls check .` is now the project's static gate (`.wowluarc.json`; four flavors; third-party libraries scanned as `library` so their types stay available). It reported 23 secret-value findings on this tree and now reports **0**.
- **Full Unit/Item return-contract audit — 119 call sites.** Every `Unit*`, `C_Item.*` and `ItemLocation`
  method call in `main.lua`, `options.lua`, `gearscore.lua`, `pawn.lua` and
  `Libs/LibForeverInspector/LibForeverInspector.lua` was checked against its generated client
  documentation — `Nilable`, `MayReturnNothing`, `SecretWhen*`, `ConditionalSecret` and
  `SecretArguments` — not against how the call is usually shaped. 97 sites were already correct;
  22 were corrected. Session record: `bench/audits/2026-11-10-secret-contract-audit-session.md`.
- **`GetItemInfo` was called bare where the global does not exist.** `LibForeverInspector`'s fallback
  item shim called `GetItemInfo` as a global. That global is only installed by
  `Blizzard_DeprecatedItemScript`, which does not load on Forever or Retail, so the call raised
  `attempt to call global 'GetItemInfo' (a nil value)`. It is now namespace-first
  (`C_Item.GetItemInfo` with a bare fallback), function-guarded, with the pcall `ok` flag read as the
  "may return nothing" answer and `type(itemName) ~= "nil"` as the cached check.
- **Bare `UnitExists` calls replaced with the safe helper.** `PlayerGUIDToUnitToken` and the inspect-queue
  drain called `UnitExists` directly; a still-secret `InspectFrame.unit` or queued token is refused by
  `SecretArguments = "AllowedWhenUntainted"` with an immediate Lua error. Both now go through
  `safeUnitExists`.
- **The leaderboard compared a possibly-secret `UnitGUID` with `==`.** `options.lua` highlighted the
  player's row by comparing `UnitGUID("player")` directly. It shipped because no harness ever builds the
  `/tt` dashboard. A file-local `playerGUID()` now routes through `main.lua`'s `TT.safeUnitGUID`, so a
  refused read drops the highlight instead of raising.
- **`gearscore.lua` indexed Item receivers before the secrecy test.** The weapon-slot path called
  `IsItemDataCached`/`GetItemLink`/`GetItemID` on receivers that the slot loop below already guards; the
  same test is now applied before the receiver is indexed.
- **`main.lua`: 14 rows corrected at 10 sites.** Token tests before `UnitCanAttack`/`UnitIsPlayer`/
  `UnitLevel` (difficulty colour and level line) and before `UnitPowerType`/`UnitPowerMax`/`UnitPower`
  (power bar); `safeUnitGUID` nilable type test; `GetItemLinkByGUID` nilable test; `GetItemInfo` link
  secrecy tests in the warm-cache and `/tt diag` probes; `UnitDistanceSquared` secrecy-before-nil
  reorder.
- **Regression pins.** `Tests/harness/contract_pins_test.lua` adds 62 pins driven by an
  `issecretvalue` that **throws**, with refusal counters at `SecretArguments` boundaries — the previous
  never-raising sentinel could not tell the strong predicate from the weak one. 13 of the defects above
  are red on `HEAD` under these pins. Harness goes from 74 to 75 invocations.
- **Independent review: PASS.** 60 contracts re-derived from the client mirror at `origin/forever`
  (1.60.1), all 37 diff hunks read, both reported surfaces proven: an item tooltip while item data is
  unloaded, and the unit-tooltip GearScore row under forced combat/encounter restrictions. Six residual
  observations recorded, none requiring a fix.
- **Two latent secret hazards closed after review.** `main.lua` used the `UnitClass` second return as a
  table key without a secrecy test (`classFilename` is documented without a secrecy flag, so this was
  defence in depth), and `LibForeverInspector`'s fallback wrapper pattern-matched a link before testing it —
  `string.match` on a secret is a read of the value. Both now test secrecy first; the wrapper is still
  returned so callers keep their shape.
- **Not claimed:** this is not "100% secret safe". Disposition-driven secrets
  (`SecretWhenUnitIdentityRestricted`, `...HealthMaxRestricted`, `...PowerMaxRestricted`) are documented
  with no combat clause, so they are handled rather than eliminated; the audit is static; and
  `LibForeverInspector` remains in the linter's `library` set, so its evidence is a manual row audit.
- **Gates:** `run_all.sh` 75/75 on lua5.1 and luajit; `luacheck` 0 warnings / 0 errors in 91 files;
  `verify_release.sh --worktree` and `verify_release_extras.sh --worktree` PASS; `wowlua_ls check .`
  0 errors / 0 secret-value findings; no `---@diagnostic disable` added.

## [1.0.0] — 2026-11-09

### Milestone 1.0.0 Enterprise Release: 3D Portrait Stabilization, Expanded 1000×600 Dashboard with Embedded Leaderboard, Authentic Quality Range Bands, and Deep Secret-Value Protection

- **PERSONAL PROGRESSION & GEAR RANK LEVELING MINI-GAME**:
  - Added dedicated **Progression** tab (Tab 7) to the `/tt` standalone dashboard tracking character gear advancement over time.
  - Gamified gear progression with client-scaled Gear Levels (Levels 1 to 60+) and earned titles: *Novice*, *Apprentice*, *Scout*, *Adventurer*, *Veteran*, *Gladiator*, *Champion*, *Hero of the Realm*, *Conqueror*, *Warlord*, *Grand Champion*, and *Immortal Legend*.
  - Client-adaptive leveling steps: 25 GS/lvl (Classic Era & WoW Forever), 60 GS/lvl (TBC Anniversary), 100 GS/lvl (WotLK Titanforge), and 150 GS/lvl (Retail).
  - Live XP Progress Bar displaying current GearScore, points into level, points needed to rank up, and percentage with animated emerald fill.
  - **Milestone Trophy Shelf**: 10 collectible achievements (*First Steps*, *Apprentice*, *Adventurer*, *Gladiator*, *Hero of the Realm*, *Warlord*, *Giant Leap*, *Purple Reign*, *Upgrade Hunter*, *Century Club*) with completion timestamps, GearScore at unlock, and interactive hover tooltips.
  - **Equipment Upgrade Chronicle**: Records a comprehensive history of up to 500 lifetime equipment upgrades. Includes 4 slot filter modes (*All Slots*, *Weapons*, *Armor*, *Accessories*), interactive item hover tooltips (`GameTooltip:SetHyperlink`), delta badges (`+X GS`), and Shift-click chat linking.
  - Private user-only chat notifications and celebratory fanfare sounds upon level-up and trophy unlocks (never broadcast to party, raid, or public channels).
  - 1-click actions: **Snapshot Current Gear**, **Export Progress Log** (generates formatted markdown in Diagnostics tab with instant Ctrl+C copy), and 2-step confirmation **Clear History**.

- **SHAMAN BLUE TOGGLE CLIENT RESTRICTION**:
  - Gated the "Shaman Blue" toggle across the Blizzard Settings panel, the standalone dashboard, and TacoTip Extras so it is strictly visible and configurable on **Classic Era** (`11509`) only.
  - Cleanly hidden on TBC Anniversary, WotLK Titanforge, WoW Forever, and Retail where Shaman is natively colored blue by Blizzard.

- **LUA DIAGNOSTICS & TYPE SAFETY PURITY**:
  - Eliminated all Lua Language Server `cast-local-type` warnings in unit attribute reads and diagnostic inspectable status reporting.

- **EXPANDED 1000×600 DASHBOARD & 48×48 LOGO**:
  - Resized the standalone settings dashboard to `1000×600` (+80px width, +10px height) providing generous layout breathing room across all settings pages.
  - Upgraded the dashboard brand logo from 32×32 to `48×48` and adjusted the header bar height to 54px for comfortable, polished vertical framing.
  - Narrowed the left sidebar from 165px to 155px and trimmed sidebar category action buttons from 145px to 135px (search box to 131px), maximizing available configuration real estate.
  - Expanded content cards, notice boxes, trophy shelves, upgrade chronicles, action bars, and embedded server leaderboard from 680px to `760px` width.
  - Adjusted milestone trophy grid buttons to 140×52px with 8px horizontal gutters, accommodating longer achievement titles without clipping.

- **PORTRAIT STABILITY & ZERO-JUMP RAPID RE-HOVER**:
  - Streamlined portrait side determination: once a user sets a custom tooltip position (`custom_pos`), the portrait is anchored strictly on the right (or left if inverted) without checking if it would be off-screen.
  - Unconfigured default positioning (docked to bottom-right corner) retains the off-screen check so the portrait automatically docks on the left.
  - Avoid calling `ClearAllPoints()` when the 3D model is already anchored to the target side with valid points, preserving the camera projection viewport and completely eliminating portrait jumping when rapidly hovering and re-hovering over players or unit frames.

- **INSTANCE COMBAT LOCKDOWN & DEEP SECRET-VALUE IMMUNITY**:
  - Hardened against Blizzard's combat/instance lockdown on WoW Forever (`origin/forever`, Interface 16001 / Camelot engine) where player and item queries become restricted.
  - Created centralized safe wrappers: `TT.safeUnitExists`, `TT.safeUnitIsPlayer`, `TT.safeUnitIsUnit`, `TT.safeUnitInParty`, `TT.safeUnitInRaid`, `TT.safeUnitGUID`, and `TT.safeEquals`.
  - Inverted `isSecretValue` checks (`not okSecret or isSec == true`) to protect against Blizzard's `issecretvalue` global itself throwing `bad argument #1 ... AllowedWhenUntainted` when invoked from tainted execution.
  - Fully wrapped `IsEquippableItem`, `GetItemInfo`, `GetItemInfoInstant`, `IsItemDataCached`, and `UnitDistanceSquared` with `pcall` and secret-value guards to prevent instance-combat crashes.
  - Broadened `isForeverLootTooltip` to recognize all group roll frames (`GroupLootFrame1..4`, `BonusRollFrame`, `LootHistoryFrame`, `MasterLooterFrame`), preserving 100% native client tooltip rendering without added lines or taint.
  - Added comprehensive API documentation reference in `docs/SECRET_VALUES_11_10_26.md`.

- **ENTERPRISE SETTINGS DASHBOARD OVERHAUL (`/tt`)**:
  - Delivered the dashboard at `options.lua:3423` `SetSize(1000, 600)` — one size, stated once: the 155px sidebar (`options.lua:3463`), the 135px sidebar action buttons and 131px search box (`options.lua:3732`, `options.lua:3496`), and the 760px content cards (`options.lua:3508` onward).
  - Extended main settings canvas down to a sleek 30px footer bar (`y = 36`), granting 20px additional vertical scroll room for options and diagnostics.
  - Refined color scheme to a dark charcoal slate background accented with vibrant lime (`#B4E634`) and Taco Gold (`#FFD100`).
  - Implemented client-aware setting restrictions with informative tooltips (e.g. cleanly restricting Retail-only achievement point comparisons on Classic and WoW Forever).

- **DIRECTLY EMBEDDED SERVER LEADERBOARD & GEARSCORE QUALITY RANGE BANDS**:
  - Embedded a complete 760×365px Server Leaderboard directly into the dashboard's "Extras" tab when `TacoTip_Extras` is installed (`options.lua:4806`).
  - Integrated 3-way faction filtering tabs (`[All Realm]`, `[Alliance]`, `[Horde]`), real-time player name/guild search filter, mouse-wheel scrolling, and 1-click `[My Rank]` jump button.
  - Replaced hardcoded score cutoffs with authentic GearScore quality range bands (`TT_GS:GetQuality(score)`) using client-accurate bracket scaling (`BRACKET_SIZE`: 200 on Classic Era/Forever, 400 on TBC, 1000 on Retail).
  - Dynamic rank standing colors: #1 Gold (`#FFD100`), #2 Silver (`#E6E6E6`), #3 Bronze (`#CD7F32`), Top 5% Gold (`#FFD100`), followed by percentile Epic (`#A335EE`), Rare (`#0070DD`), and Uncommon (`#1EFF00`) quality bands.

- **DEEP COMBAT & DUNGEON SECRET-VALUE IMMUNITY**:
  - Immunized `UnitDistanceSquared` calculations in live diagnostics against restricted secret yardage values during combat encounters and boss fights (`issecretvalue(d2)` and `pcall` guards).
  - Hardened class icon atlas markup (`getClassIconMarkup`), class tokens (`UnitClass`), and class atlas retrieval (`GetClassAtlas`) against secret strings in combat.
  - Protected specialization formatting (`formatSpecializationText`) and spec icon overlays (`applySpecializationIcon`) against secret class names, engine icons, and spec identifiers.
  - Guarded faction badges (`UnitFactionGroup`), class icons (`UnitClass`), and group roles (`UnitGroupRolesAssigned`) in tooltip header lines against secret value comparisons.
  - Hardened `LibForeverInspector` (`inspectDistance`, `inspectDistanceSquared`, `probeCanInspect`, `probeInteractDistance`, `requestNotifyInspect`, and `readForeverConfig`) against secret `unit`, `dist`, `checked`, and `spent` returns.

- **3D PORTRAIT UNIT FRAME STABILIZATION**:
  - Completely resolved severe strobing and repeated teardown/rebuild of 3D character models when hovering unit frames (`PlayerFrame`, `PetFrame`, `PartyMemberFrame`, `TargetFrame`, `CompactRaidFrame`).
  - Added anchor state tracking so 0.2s periodic unit-frame refresh ticks (`UnitFrame_UpdateTooltip` -> `Show`) do not redundantly invoke `ClearAllPoints()` on active 3D models.
  - Hardened unit token and GUID resolution (`displayedUnit`, attributes, `party1..4`, `raid1..40`) across unit frame tooltip events.
  - Preserved active 3D models across periodic refreshes while ensuring seamless reconstruction when transitioning to genuinely different target units.

- **INTERACTIVE DIAGNOSTICS & TRACE READOUT**:
  - Embedded live diagnostics into the standalone dashboard with four action controls: 1-click select/copy (`Ctrl+C`), live refresh, toggle between summary report and detailed error/warning stack traces (`debugstack`), and log clearing.
  - Added warning logging ring buffer alongside caught error logging.
  - Added health status indicator badges: `[HEALTHY]` (lime), `[WARNINGS LOGGED]` (gold), and `[FAILURES DETECTED]` (red).

- **POWER BAR STABILITY & STATUS TEXT IMMUNITY**:
  - Fixed power bar dropping prematurely when moving the cursor away from a target unit while `GameTooltip` remains displayed.
  - Immunized power bar and health bar status text against WoW Forever secret-value manipulation.

- **INTELLIGENT ROLE-PRIORITY INSPECT ENGINE**:
  - In dungeons and raids, `LibForeverInspector` now prioritizes inspection queue entries by party/raid role: **Tank (1) > Healer (2) > DPS (3)** before ambient open-world queued units.
  - Ensures critical tank and healer GearScore and specialization data are captured immediately upon entering groups.

- **ZERO-ALLOCATION FONTSTRING LINE BUFFER POOLING**:
  - Implemented high-performance line FontString recycling pools (`tooltipLeftLineCache` and `tooltipRightLineCache`) in `main.lua`.
  - Replaced repetitive string concatenations on Classic/TBC/Titanforge with pooled fontstrings and table recycling (`safeWipe`), dramatically minimizing Lua garbage collection pauses during rapid raid hovers.

- **1-CLICK MARKDOWN DIAGNOSTIC EXPORT (`/tt report` & `/tt export`)**:
  - Introduced `TT:FormatDiagnosticExport()` producing a clean, formatted Markdown document of the user's client build, hardware status, inspect queue telemetry, and caught warnings/errors.
  - Wired to `/tt report` and `/tt export` slash commands and an "Export Markdown" button in the diagnostics dashboard with instant select and `Ctrl+C` copy instructions.

- **PAWN DUAL-SPEC SIMULTANEOUS CACHING**:
  - Upgraded Pawn evaluation (`TT_PAWN:GetScore`) and tooltip caching (`getPawnScoreMemo`/`setPawnScoreMemo`) to pre-calculate and memoize both primary (spec group 1) and secondary (spec group 2) spec scores simultaneously.
  - Spec switching immediately displays the pre-calculated score with zero re-evaluation lag or tooltip stutter.

- **WOW FOREVER DEEP TAINT PROTECTION & ZONE ROW HARDENING**:
  - Fixed zone line evaluation order defect (`name == ""` before `isSecretValue(name)`).
  - Protected `resolveGroupTokenFor` with `pcall` guards around `UnitInParty`, `UnitInRaid`, and `UnitIsUnit`.
  - Immunized `safeUnitGUID` and `safeEquals` comparisons against secret strings in combat.
  - Protected trait inspect pipeline and inspect queue against secret-value key lookups.

- **RAPID HOVER & TARGET SWITCHING OPTIMIZATION**:
  - In `LibForeverInspector`, added `inspectPendingGUID` tracking alongside `inspectPendingUnit` and implemented fast-release preemption for abandoned `mouseover` inspects, completely eliminating the 3.0-second queue freeze when sweeping the cursor between targets.
  - Reduced `INSPECT_PENDING_TIMEOUT` on modern clients (WoW Forever and Retail) from 3.0s to 1.2s so dropped or stalled server inspect requests recover in 1.2s instead of 3.0s.

- **PAWN ZERO-SCORE & CACHE READINESS REFINEMENT**:
  - Upgraded `TT_PAWN:GetScore` to return its cache readiness state (`IsReady`) alongside the score. If all items are cached locally but Pawn produces 0 (e.g. classes or specs without an active Pawn scale), TacoTip now memoizes `pawnScore = 0` instead of continuously triggering retry backoffs and re-evaluating 18 inventory slots on every frame tick.

- **BACKGROUND ITEM PRE-WARMING**:
  - When `INVENTORY_READY` fires for any inspected unit (group members, target, or hovered player), TacoTip immediately begins asynchronous item data pre-warming via `C_Item.RequestLoadItemDataByID` so subsequent hovers render GearScore and Pawn instantaneously without delay.

- **COMPANION ADDON INSTANCED COMBAT TAINT-PROOFING**:
  - Completely hardened `TacoTip_Extras` (`Frames.lua`, `RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`) against WoW Forever / Camelot instanced combat lockdown, protecting all unit checks, boolean tests, and GUID lookups against uncatchable secret value errors.

- **MULTI-CLIENT ENGINE PARITY**:
  - Universal compatibility verified across Classic Era (`11509`), TBC Anniversary (`20506`), WotLK Titanforge (`38002`), WoW Forever (`16001`), and Retail (`120105`).
  - 100% test pass rate across all 74 test harness invocations on lua5.1 and luajit, the Forever acceptance suite at 140/140 pins, and zero luacheck warnings.

### 2026-11-10 follow-up hardening (unpublished, folded into 1.0.0)

Recorded here rather than in a new version section: this work is not a new release and the version token stays `1.0.0`.

- **SECRET-VALUE PREDICATES — all six copies in the shipped code now use the strong throw-as-secret form** (`if (not okSecret or isSec == true) then return true end`): `main.lua:249` (`TT.isSecretValue`), `gearscore.lua:220`, `pawn.lua:84`, `Libs/LibForeverInspector/LibForeverInspector.lua:82`, `TacoTip_Extras/Core.lua:65` (`Core.IsSecretValue`) and `TacoTip_Extras/RankBrowser.lua:22`. `issecretvalue`/`canaccessvalue` are `SecretArguments = "AllowedWhenUntainted"` (`FrameScriptDocumentation.lua:287-291`, `:65-69`), so from tainted add-on code a refused call *throws*; `pcall` then returns `ok = false`, and that throw is read as "is secret". The weak form `okSecret and isSec` treated the refusal as "not secret" and is gone.
- **`safeUnitIsUnit` added in `gearscore.lua:240`, `pawn.lua:104` and `Libs/LibForeverInspector/LibForeverInspector.lua:117`.** `UnitIsUnit` is `RequiresComparableUnitTokens = true` and `SecretWhenUnitComparisonRestricted = true` (`UnitDocumentation.lua:2410-2414`), so its boolean can itself be a secret. Each helper feature-detects `C_Secrets.CanCompareUnitTokens` and refuses the comparison when it answers false, when it throws, or when the token is already secret; an unverifiable comparison reads as `false` and never boolean-tests the `UnitIsUnit` answer. The GUID-equality fallbacks behind them stay authoritative. `main.lua`'s existing `TT.safeUnitIsUnit` (`main.lua:306`) is unchanged.
- **`custom_pos` WRITER — corrected from a five-element table to the four-element contract** (`options.lua:4146`). The old value was `{ "BOTTOMRIGHT", "UIParent", "BOTTOMRIGHT", x, y }`; every consumer reads it as `{ point, relPoint, x, y }` against `UIParent` (`main.lua:6363-6367`), so the second element reached `SetPoint`'s `relPoint` slot and raised `Unknown anchor type: UIParent`, and the reload validator then discarded the saved table as corrupt because slot 3 was a string, not a number (`main.lua:6219-6224`). The writer now stores `{ "BOTTOMRIGHT", "BOTTOMRIGHT", x, y }`.
- **`UnitInRaid` routed through `safeUnitInRaid`** (`main.lua:2903`). `UnitInRaid` carries `SecretWhenUnitIdentityRestricted = true` (`UnitDocumentation.lua:1683-1686`); the group check no longer calls the bare global, so a secret return cannot reach the `inGroup` boolean.
- **Two new harness pins, both red-proven.** `Tests/harness/secretguard_test.lua` drives the real guard code with a *throwing* secret mock — the case every pre-existing sentinel missed — and `Tests/harness/custompos_test.lua` pins the writer's arity and element order. Both were shown red against `git show HEAD:`-derived copies of the pre-fix files and green on this tree; `run_all.sh` now runs both.
- **INSPECT/QUEUE UNIT-QUERY BOUNDARY (`LibForeverInspector`) — the `bad argument #1 to 'UnitExists'` crash in dungeons.** `UnitExists`, `UnitIsPlayer`, `UnitIsConnected` and `UnitIsDeadOrGhost` all declare `SecretArguments = "AllowedWhenUntainted"` (`UnitDocumentation.lua`, one entry each). Add-on execution is always tainted, so handing any of them a **secret unit token** is refused outright with `Secret values are only allowed during untainted execution for this argument` — and in an instance encounter a tooltip's own unit token *is* secret (`SecretWhenUnitIdentityRestricted`). Eleven call sites in the library passed a caller-supplied token straight to those globals, and `lib:CanInspect` — the gate for the entire inspect queue, reached directly from the tooltip render path — had no token test at all. Measured on the pre-fix tree, `CanInspect(secretToken)` invoked all four globals. `safeUnitExists`, `safeUnitIsPlayer`, `safeUnitIsConnected` and `safeUnitIsDeadOrGhost` are added beside the existing `safeUnitGUID`/`safeUnitIsUnit`, every site now routes through them, and `CanInspect` rejects a secret token **before** its cooldown/range probes. A token the client will not let us query answers `false`, so a restricted unit yields no row instead of a raise. Verified red-then-green: the pin shows `UnitExists=1 UnitIsPlayer=1 UnitIsConnected=1 UnitIsDeadOrGhost=1` on HEAD and `0 0 0 0` on this tree.
- **`type(v) == "string"` is not a secrecy test.** A secret string reports `"string"` to `type()`, so the nameplate scanner's `type(unit) == "string"` guard let a restricted plate token reach `UnitExists`. The plate handler now tests the token (`safeUnitExists`) *and* keeps its per-plate `pcall` as last-resort isolation for unrelated faults; `detect_test` was updated to pin both behaviours separately (`skip=0` for a refused token, `skip=1` for a raising distance probe) rather than folding them into one counter.
- **Guard nil tests use `type(v) == "nil"`, not `v == nil`** (`pawn.lua:81`, `gearscore.lua:217`, `LibForeverInspector.lua:79`, `TacoTip_Extras/Core.lua:76`, `RankBrowser.lua:19`, plus both `SafeEquals` helpers). `type()` is safe on a secret and returns a plain string; an `==` on the guard's own first line could raise before the `pcall` below it ever ran.
- **TOOLTIP-DATA READABILITY — `canaccesstable`, not `issecretvalue`, for the item (and unit) payload.** The `Item`/`Unit` post-call hands the add-on the payload the client just processed, and on Forever that payload can be a **secret table**: once untainted code stores a secret value as a table key the table is flagged secret *and* inaccessible, and "any attempt to index, assign, measure, or iterate over such a table will trigger an immediate Lua error". `issecretvalue(data)` does **not** answer that — the raise happens on the **index itself**, before any test on the result could run. The documented predicate is `canaccesstable` ("Returns true if the immediate calling function has appropriate permissions to index secret tables…"). `TT.tooltipDataReadable` now gates every `data.<field>` read — `data.guid` in the unit path (`main.lua:2689`, `:2711`, `:2768`, `:2791`) and `data.hyperlink`/`data.guid` in the item path (`main.lua:3845`). It pcalls `canaccesstable` (itself `AllowedWhenUntainted`), treats a throw as "not readable", and reads plain tables normally on clients that lack the API. A payload that cannot be read yields no row instead of raising.
- **CLIENT IDENTITY — WoW Forever reports project id 18 (`WOW_PROJECT_CAMELOT`), not MAINLINE.** `Interface/AddOns/Blizzard_ProjectConstants/Camelot/ProjectConstants.lua:1-2` is the whole file on `origin/forever` and reads `WOW_PROJECT_CAMELOT = 18; WOW_PROJECT_ID = WOW_PROJECT_CAMELOT;`. The library previously derived `isMainline` from `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE`, which is **false** on Forever, so `isForever` was only ever reached through the 16000-19999 interface-band fallback. When `GetBuildInfo`'s interface slot is unreadable that fallback cannot fire either, and Forever fell through to family `"unknown"` — every `isForever` gate (Camelot talents, the zone row, the loot-tooltip guard, the secret-value paths) silently switching off. `isForever` now reads the named `WOW_PROJECT_CAMELOT` constant first and keeps the band as the fallback. `detect_test` gains the real-Camelot scenarios, including project 18 with an unreadable interface slot.
- **`UnitCanAttack`/`UnitIsPlayer` results secret-tested before comparison** (`main.lua:946-957`). The pcall there protected the CALL, not the answer: `canAtk == false` is a comparison, and a comparison on a secret boolean raises. `UnitFactionGroup`'s argument (`AllowedWhenUntainted`, a **cstring**) is likewise token-tested first (`main.lua:3166`), so a restricted unit reports "no faction icon" once instead of being re-refused on every render.
- **Audited against the Forever "units and secrets" traps; these were already correct.** No `COMBAT_LOG_EVENT_UNFILTERED` registration anywhere in either addon (it throws on Forever) — all state comes from unit events. `UnitHealth`/`UnitHealthMax` are never read for display: the health bar is Blizzard's own `GameTooltipStatusBar`, driven by the client with secret-safe `SetValue`. `UnitIsEnemy` is not used at all, so the "attackable now vs other faction" trap does not apply. `TacoTipConfig` / `TacoTipExtrasDB` are never assigned at file scope — both initialise inside load handlers with per-key default merging.
- **Extra unit-queries guarded on the tooltip path** (`UnitClass`, `UnitSex`, `UnitIsOtherPlayersPet`, `UnitIsSameServer`). `UnitClass`/`UnitSex`/`UnitIsOtherPlayersPet` return secret values under `SecretWhenUnitIdentityRestricted`; `UnitIsSameServer`'s *argument* is `AllowedWhenUntainted`. The realm row is also gated off on WoW Forever — Camelot has one realm per type (PvE / PvP / RP-PvP) and no connected realms, so a "from another server" row cannot be true there.
- **Current gate state:** `bash Tests/harness/run_all.sh` = 74 invocations, 74 passed on lua5.1 and luajit; `forever_tooltip_test` = 140/140; `secretguard_test` = 69/69; `forever_tooltip_test` = 147/147; `luacheck .` = 0 warnings / 0 errors in 90 files.

## [0.9.9] — 2026-11-08

### Enterprise Dashboard, Power Bar Smooth Fade & Zone Repositioning

- **STANDALONE SETTINGS DASHBOARD (`/tt`)**:
  - Full 6-category navigation (`General`, `Unit Content`, `Appearance & Bars`, `Portrait & Icons`, `Positioning`, `Character & Inspect`) plus utility hubs for Diagnostics, Community Discord, and Reset.
  - Dynamically registers a dedicated **Extras** category tab when the companion addon `TacoTip_Extras` is installed, featuring 1-click launchers for the Server Leaderboard (`/ex ranks`), Peer-to-Peer Sync Now (`/ttgssync`), and Extras configuration.
  - Real-time search filter with category auto-jumping and real-time query feedback.
  - Obsidian dark theme with Taco Gold (`#FFB81C`) and Emerald Green (`#2ECC71`) accents matching addon branding.
  - Modern gold pill switches with active track glow and visual style preset cards.
  - Persistent footer bar with instant **Move Tooltip** and **Reset Configuration** actions accessible from any category.

- **DUNGEON & COMBAT SECRET-VALUE CRASH IMMUNITY (WoW Forever / Retail)**:
  - Added comprehensive `isSecretValue` protection to `pawn.lua` (`TT_PAWN:GetItemScore`, `PawnGetItemData`, `PawnGetSingleValueFromItem`, `item:GetItemLink()`), `gearscore.lua` (`scoreFromItemValues`, `scoreFromItemInfo`, `TT_GS:GetItemScore`, `TT_GS:GetItemHunterScore`), and `main.lua` (`resolveTooltipItem`, `itemToolTipHook`, `scheduleItemTooltipRefresh`), guaranteeing zero secret-value or taint errors when hovering or inspecting items and players during dungeon and combat encounters.
  - Fixed `attempted to index a table that cannot be indexed with secret keys` in `LibForeverInspector.lua` (`inspectQueueTick`): sanitized target, queue, and party/raid unit tokens with `safeUnitGUID` so secret values are never used as hash table keys in dungeon and combat encounters.
  - Fixed `attempt to compare local 'unitGUID' (a secret string value, while execution tainted by 'TacoTip')` in `main.lua` (`isUnitFramePeriodicUpdate`): sanitized `owner.unit` GUID and added token-based identity fallback (`UnitIsUnit(owner.unit, state.ownerUnitToken)`) to preserve periodic tooltip refresh without comparing restricted strings.
  - Fixed `attempt to compare a secret string value (execution tainted by 'TacoTip')` in `main.lua` (`blankUnitFrameInstruction`): added `not isSecretValue(text)` check before inspecting right-click instruction text.
  - Guarded `GearScore` and `Pawn` scoring, callbacks, item warming, and caching against secret string comparisons across all five client families.

- **3D PORTRAIT STABILITY & DIAGNOSTIC REFINEMENTS**:
  - Added 3D portrait model retry limiting and `portrait:CanSetUnit` pre-flight checks in `main.lua`, stopping rapid-fire `SetUnit` rebuild loops on unsupported units and preventing `portraitSetFailed` counter spikes.
  - Accurately categorized watchdog-recovered inspect timeouts with positive `ready` counts as `warn` in `/tt report` and diagnostics, preventing healthy MMO play sessions with departing targets from falsely displaying `highest: error`.
  - Clarified unit resolution failure rate metric accounting in diagnostic reports.

- **DIAGNOSTIC & TYPE SAFETY HARDENING**:
  - Resolved Lua Language Server diagnostic warnings (`ownerUnitGUID` annotated in `@class tacoTipTooltipState`, `interactDist` type preservation).

- **POWER BAR ENHANCEMENTS**:
  - `show_power_bar` enabled by default in configuration presets.
  - Fixed unhover lifecycle: the power bar now smoothly fades out with `GameTooltip` instead of instantly disappearing. Background polling tickers cleanly stop upon cursor unhover while preserving fade presentation.

- **NATURAL ZONE ROW POSITIONING (WoW Forever)**:
  - Repositioned the `Zone:` row on group and raid unit frames from below `Target:` to the bottom of the tooltip below Pawn and GearScore, matching natural tooltip visual hierarchy.

- **BLIZZARD OPTIONS ROOT PANEL CLEANUP**:
  - Reorganized the root options panel with a dedicated "Core Tooltip Features" section providing instant 1-click toggles for Player GearScore, Average Item Level, Talents & Spec, Class Colors, Guild Names, Health Bars, and Power Bars.
  - Spacing, alignment, and typography polished for enterprise-grade presentation.

- **LOGIN WELCOME MESSAGE**:
  - Updated login notification to guide players to type `/tt` to access the settings dashboard.

## [0.9.8] — 2026-11-07

### Modern Settings Dashboard (`/tt`, `/tacotip`)

- **DARK-MODE STANDALONE DASHBOARD (PlateSCT Standard)**:
  - Added standalone draggable settings window (`840×540`, ESC to close) themed to TacoTip brand colors (Obsidian charcoal `#16191f`, Taco Gold `#FFB81C`, and Emerald Green `#2ECC71`).
  - Real-time search filter bar ("Search settings...") in the sidebar that matches settings and auto-navigates across categories.
  - Complete 6-category navigation: `General`, `Unit Content`, `Appearance & Bars`, `Portrait & Icons`, `Positioning`, and `Character & Inspect`.
  - Modern pill toggle switch rows (`[●──]` / `[──●]`) with bold setting titles and descriptive subtitles replacing classic checkboxes.
  - Interactive visual radio preset cards for Tooltip Styles (`Wide`, `Compact + Shift`, `Compact`, `Mini + Shift`, `Mini`) with live config sync.
  - Dedicated **Diagnostics** tab with live health status verdict, scrollable multi-line report, and "Select Report (Ctrl+C)" button for Discord bug reporting.
  - **Community Hub** featuring our 200,000+ downloads milestone, Discord invite link (`https://discord.gg/JuVJBwXqv`), CurseForge, and TacoTip Extras.
  - Persistent footer bar with `/tt · ESC to close` and prominent **Move Tooltip** (Emerald Green) & **Reset Configuration** (Danger Amber) actions accessible on every tab.
  - 100% two-way synchronized with the standard Blizzard AddOns panel (`Esc > Options > AddOns > TacoTip`).

### Foreword

This release is reported from the Forever (Camelot) client and touches only
Forever code paths. Classic Era, TBC Anniversary, WotLK Titanforge and Retail
keep their previous behaviour; every new branch is gated on `isForever`
(`CI:IsForever()`), and the two release verifiers pass on the working tree.

### Zone row on Forever player frames

- **CONTEXT — the client owns the location data, and its scope is narrow.**
  `C_Map.GetBestMapForUnit(unit)` is documented on `origin/forever`
  (`MapDocumentation.lua:49-60`) as *"Only works for the player and party
  members"*; `C_Map.GetMapInfo(mapID)` returns a `UiMapDetails` structure
  (`MapDocumentation.lua:312-325`, struct at `:696-706`) whose `name` is the
  localized zone. The label is the client's own `ZONE` global, which Blizzard's
  FriendsFrame reads on the same branch (`FriendsFrame.lua:1135`), so no
  locale key is invented and every client locale localizes it itself.
- **SCOPE — the four frame families the operator named: player, target,
  party, raid.** The owner frame's own `unit` token is what identifies them
  (`UnitFrame_Initialize` stores it at `UnitFrame.lua:30`; party and raid
  frames at `PartyMemberFrame.lua:148` and `CompactUnitFrame.lua:243`).
  Nameplates, focus, pets and target-of-target hovers are deliberately
  excluded even when their unit is a player. The row is players-only
  (`UnitIsPlayer`), so a creature target never gets a `Zone:` row.
- **THE TARGET FRAME — a group target resolves through its group token.** The
  target frame's token is `target`, which `C_Map.GetBestMapForUnit` does not
  answer. When the target is a group member, the row translates it to its own
  `partyN`/`raidN` token first; a player target outside the group is not
  placeable by the client at all, so that frame gets no row. Pinned: a target
  frame for a party member renders the row, and the pre-fix copy that asked the
  bare `target` token was shown red.
- **WHICH UNIT TOKEN IS ASKED — the owner frame's, not the tooltip's.** The
  unit tooltip's resolved token is frequently `mouseover`, and
  `C_Map.GetBestMapForUnit` does not answer for it. The row therefore asks the
  owner frame's own token (`player` / `target` / `partyN` / `raidN`) and only
  falls back to the resolved token. This is pinned in both directions: the
  owner-token shape renders the row, and the pre-fix copy that asked the
  resolved token was shown red.
- **PLACEMENT — directly under `Target:`.** The row is added immediately
  after the target block, so when a Target row exists the two are adjacent
  (pinned); on the player's own frame, or when the Target row is hidden, it
  follows the level line at the same insertion point. Wide style uses the
  existing double-line form, narrow style the single line.
- **SILENT WHEN THE CLIENT CANNOT ANSWER.** An out-of-group target, a unit
  the client cannot place, or an invalid map id produces **no row** rather
  than a guessed zone. `C_Map.GetMapInfo` is `pcall`'d, and a map name the
  client marks secret is dropped instead of being concatenated into a row.
- **FOREVER ONLY.** The shared `tooltip_test` gains a pin that drives a
  watched player frame with a client that would answer the map query: the row
  renders on Forever and must not render on the other four families. The pin
  was shown red on Classic Era by removing the `isForever` gate, then restored
  (`cmp` verified).

### Loot-window tooltip left native on Forever

- **CONTEXT — the loot bag's item tooltip is a different construction.** The
  loot frame calls `GameTooltip:SetLootItem(slot)`
  (`origin/forever LootFrame.lua:620-630`), which is a secure tooltip-data
  accessor delegate around `C_TooltipInfo.GetLootItem`
  (`TooltipDataHandler.lua:495-517`, `SetLootItem = "GetLootItem"` at `:537`).
  The loot element installs an `OnUpdate` on its item button that re-calls
  `OnEnter` every frame while the tooltip is owned (`LootFrame.lua:464-469`),
  so the tooltip is rebuilt every frame from the client's data.
- **THE GAME'S OWN WARNING.** `GameTooltip.lua:994-1003` documents that taint
  reaching `ProcessInfo` plus secret line data/text can make the tooltip
  display **no lines**; Blizzard reads `GetPrimaryTooltipInfo` through
  `securecallfunction` in `SetWorldCursor` for exactly that reason. The
  reported symptom — the client's `Cloth` / `Mail` / `Plate` row missing only
  from loot-bag tooltips — is consistent with modifying that secret tooltip.
- **FIX — do not touch it, and do not read it.** `itemToolTipHook` now returns
  before `clearTooltipVisuals` when the tooltip's owner is the loot element
  (identified by the two slot mixin methods, not by reading the tooltip's
  tooltip-data table), so no Item Level / GearScore row, font pass, width cap
  or backdrop work is applied there. `onTooltipShow` skips **both** tooltip-info
  reads for that tooltip (`GetItem` and `resolveTooltipUnit` →
  `GetDisplayedUnit` → `GetPrimaryTooltipData`), which are the reads Blizzard
  guards in `SetWorldCursor`, and still performs the normal visual recycle. Normal item tooltips (bags, character frame, chat links, shopping
  and item-ref tooltips) are unchanged.
- **TRADE-OFF, stated plainly.** The loot bag now shows the client's own
  tooltip without TacoTip's extra rows or appearance pass. That is deliberate:
  the client's secret row is the one the player needs while looting, and there
  is no public API to re-apply a secret line's aspects after an addon appends
  a raw line. A normal item tooltip keeps the Item Level and GearScore rows.
- **PINS.** `forever_tooltip_test` gains loot checks: the loot-window tooltip
  keeps its exact client line count and gains no TacoTip row; a normal item
  tooltip with the same link still gets the rows; and `OnShow` performs zero
  tooltip-data reads for the loot tooltip while still resolving a normal one.
  The line-count pin was shown red on the pre-fix `main.lua` (2 lines became 4
  and a `GearScore` row appeared); the read pin was shown red by re-enabling
  the `resolveTooltipUnit` read (reads=1).

### Tests, tooling and documentation

- `Tests/harness/forever_tooltip_test.lua`: 108 → **134** pins. New: zone
  pins (self/party/raid render; a resolved `mouseover` token still asks the
  owner frame's unit; nameplate, focus and NPC hovers do not; no map answer
  means no row; the row is directly under Target; the label follows the
  client's `ZONE` string; per-unit answers are read after load), three loot
  pins, and two inspected-talent pins (the active tree line renders when
  `GetNumSpecGroups(true)` answers nothing). The `C_Map` mock in both harnesses
  reads a state indirection, because `main.lua` captures the function at load
  and replacing the table field after load would be invisible to the addon.
- **`/tt diag` talent attribution.** The active-unit section gains a Forever-only `forever talents` row: it reports the tooltip's own data source (`yes (N group(s), active G)`, a cached record with no trait data, or no cache record), so a missing Talents line can be attributed without guessing. A second Forever-only row, `zone row`, reports the tooltip owner's unit token, whether it is in the player/target/party/raid set, and the map answer, so a missing Zone row is attributable the same way. Pinned in the Forever harness.
- **Inspected-talent regression guard.** The inspected readout must not depend
  on `GetNumSpecGroups(true)`: 0.9.7 used that query only to decide whether to
  attempt the optional inactive-group line, and making it a precondition would
  hide the active line on every inspected player when the client does not
  answer. The pin was shown red against a lib copy carrying that precondition
  and green on the shipped lib.
- `Tests/harness/tooltip_test.lua`: one cross-client pin — the zone row renders
  on Forever and is absent on the other four families.
- `Tests/harness/load_test.lua`: version pins moved to 0.9.8.
- `Tests/harness/run_all.sh`: the Forever acceptance label now names
  `talents / zone 0.9.8`.
- `.luacheckrc`: `ZONE` declared as a read-only client global with the
  `FriendsFrame.lua:1135` citation (bare use, no `_G.ZONE`).
- `README.md`: `version: 0.9.8`, `status: pending in-game verification`,
  and a user-facing "What's New in v0.9.8" section.
- `AGENTS.md`: root version 0.9.8 and the two new Forever client facts (the
  zone API's player/party scope and the native loot-window rule).

### Verification

- `luacheck .` — 0 warnings / 0 errors in 88 files.
- `bash Tests/harness/run_all.sh` — **72/72** invocations (lua5.1; this was the 0.9.8 gate state).
- `lua5.4` / `luajit` re-runs of `run_all.sh` — 72/72.
- `lua5.1 Tests/harness/forever_tooltip_test.lua` — **134/134**.
- `bash Tools/verify_release.sh --worktree` — PASS (version 0.9.8 consistent,
  five interfaces, SavedVariables, icon).
- `bash Tools/verify_release_extras.sh --worktree` — PASS (Extras untouched).
- In-game verification of the zone row and the loot-window tooltip is
  **pending**; the release notes deliberately do not claim it.

## [0.9.7] — 2026-11-07

### WoW Forever talents (`Libs/LibForeverInspector`, `main.lua`)

- **CONTEXT — Forever is the Camelot client, and its talents are not Retail's.** `origin/forever` is version 1.60.1 (interface 16001) and its UI lives in the `Camelot` folders; `WOW_PROJECT_ID` is MAINLINE (1) like Retail, so the family is split on the interface version. Camelot's talent model is one class-level specialization, three talent trees (trait node groups) and up to two spec groups (Primary/Secondary). Since 0.9.2 the unit tooltip had deliberately rendered no Talents line on Forever; a retail-shaped readout had produced `Talents: Shaman` because `C_SpecializationInfo.GetSpecializationInfo` answers the class-level spec, not a tree.
- **NEW — the tooltip reads the client's own Camelot data.** `LibForeverInspector` gains `GetForeverTalentData(unit)`, gated on `isForever`, pcall'd and presence-checked at every step. Tree names and icons come from `C_Traits.GetGroupDisplayInfoByTreeID(treeID)` (`TraitGroupDisplayInfo.displayName` / `.icon`), ordered by `orderIndex`; per-tree points come from `C_Traits.GetGroupCurrencyInfo(configID, groupIDs)` → `currencyInfos[1].spent` (fallback `spentInTree`), the value Blizzard's own tree header renders (`Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua:337-340`). No static icon/name table is used, and `lib.spec_table`/`lib.talents_table` are never read for Forever — those are Classic-client data.
- **NEW — the player's two spec groups.** For the player, `GetNumSpecGroups()` decides how many groups exist (1 or 2) and `C_SpecializationInfo.GetActiveSpecGroup()` picks the active one; each group's config is `C_SpecializationInfo.GetCombatConfigIDForSpecGroup(g)` (`Blizzard_ClassTalentsFrame.lua:112-124`). A missing config is simply absent — the tooltip never prints a second group the client did not report. The self read is memoized for 2 seconds and keyed on the active group.
- **NEW — the inspected player's active group.** The inspected trait config is the documented `Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID` (`-1`; `TraitConstantsDocumentation.lua`), which Blizzard itself loads for the inspect talent frame (`Blizzard_ClassTalentsFrame.lua:887`). It carries the inspected player's active group; the readout is built at `INSPECT_READY` and stored on that GUID's cache record, so a later hover on someone else can never inherit it.
- **NEW — the inactive group is attempted, and only drawn if the client answers.** The attempt is gated on `GetNumSpecGroups(true) > 1`, so a single-spec player is never offered a second line. The inactive group is not in the single inspect config, so the reader probes `C_SpecializationInfo.GetTalentInfo` with `isInspect = true`, `target = <unit>`, `groupIndex = <g>` — the linear per-tab form first (`specializationIndex` + `talentIndex`), then the tier/column grid form — and sums `rank` per tree. It is tied to the inspected unit and group; if the client is silent the function returns nil and no second line is drawn. This is the operator's rule: if the group is not in use it must not show, and a silent client must never produce a fabricated line.
- **NEW — a GUID-matched retry for late inspect data.** If the trait config is not yet valid at `INSPECT_READY`, the next render for the same GUID retries the read (never a different unit's config); a fresh inspection rebuilds the record, while item-data retries reuse it so the probe does not run once per retry step.
- **NEW — the TBC-shaped readout.** `main.lua` gains a separate `show_talents and isForever` branch; the old block keeps its `show_talents and not isForever` gate byte-identical. The renderer picks the tree with the most points (ties resolve to the first tree), prints the class-colored tree name plus an inlined `|T` icon and `[p1/p2/p3]`, active group first and the inactive group dimmed (wide style uses the existing double-line form; narrow style prefixes the inactive line with the grey `Talents:` marker). The new `forcePoints` argument to `formatSpecializationText` keeps the `[0/0/0]` template visible before the first point instead of hiding the bracket.
- **SAFE FALLBACK —** a missing `C_Traits`, missing `GetNumSpecGroups`, absent config, or a silent query renders no Talents line and never throws; the rest of the tooltip is unchanged.
- **Unchanged:** every Classic and Retail code path, the old gate, the overlay clear, `custom_pos`/anchors, saved-variable shapes, and the wire format; `TacoTip_Extras` was not touched.

### Tests, tooling, and docs

- **NEW — `Tests/harness/forever_tooltip_test.lua` now 108/108.** New pins: one Talents line for an inspected player (active group only, `Fury [0/21/0]`, inlined icon); the player's own readout with one group (one line) and two groups (two lines, active first, inactive `Arms [33/28/0]`); the `[0/0/0]` template; a missing `C_Traits` namespace renders no line and does not throw; late inspect data is retried on a later render; a non-matching inspect GUID never reads another unit's config; a dual-spec inspect renders two lines; a silent inactive-group query renders one line only.
- **CHANGED — `Tests/harness/tooltip_test.lua`.** The shared Forever invocation does not model `C_Traits`, so its readout stays absent and the existing pins now assert the nil-data fallback; comments were corrected to point at `forever_tooltip_test.lua` for the Forever talent pins.
- **NEW — in-game accessor smoke test.** `Tests/TacoTip_Forever_Tests.lua` adds `Stats:ForeverTalentDataSafe`: `CI:GetForeverTalentData("player")` must not throw, and when it returns data it must be `{ active = <number>, entries = { { index, name, icon, p1, p2, p3 } } }`.
- **NEW — `.luacheckrc`** declares `C_Traits`, `Constants` and `GetNumSpecGroups` as `read_globals` with the client-source citations; the reader uses the bare globals, not `_G.<name>`.
- **NEW — `AGENTS.md`** gains a "client families — classic vs forever (camelot)" section: Classic talent globals vs Camelot's `C_SpecializationInfo`/`C_Traits`, the class-level spec vs the three trait trees, the Primary/Secondary groups, the rule that the old tables are Classic-only, and the separate gate for the new branch.
- **Version 0.9.7** in `TacoTip.toc`, the `main.lua`/`options.lua` fallbacks, README frontmatter, this changelog, AGENTS.md, and both `load_test.lua` version pins; the README gains a v0.9.7 section and the Forever suite label moves with it.

### Verification

- **Gates:** `bash Tests/harness/run_all.sh` 72/72 on lua5.1, lua5.4 and luajit; `luacheck .` 0 warnings / 0 errors in 88 files; `forever_tooltip_test` 108/108; `verify_release.sh --worktree` PASS; `verify_release_extras.sh --worktree` PASS.
- **In-game verified 2026-11-07.** The operator confirmed the Forever readout renders the tree with the most points and `[p1/p2/p3]`. The one-line (no dual spec) and two-line (dual spec) forms and the inspected active/inactive behavior are pinned in `forever_tooltip_test`; the dual-spec inspected case is covered by the mock and will render in game only if the client answers the inactive-group query.

---

## [0.9.6] — 2026-11-06

### Media picker (`options.lua`)

- **FIX — one click opened two lists on WoW Forever / Retail.** TacoTip never used the stock menu: it draws its own scrollable picker and kept Blizzard's `UIDropDownMenuTemplate` only for the frame, text and arrow. On `origin/forever` and `origin/live` the template arrow is a `DropDownToggleButton` inheriting `UIDropDownMenuButtonScriptTemplate`, so its activation is `DropDownMenuButtonMixin:OnMouseDown` (`Blizzard_SharedXML/Mainline/UIDropDownMenuTemplates.xml:138-145,190`; `UIDropDownMenuTemplates.lua:17-22`); the template declares no `OnClick`. On `classic_era` / `classic_anniversary` / `classic_titan` the arrow is a plain `Button` with an XML `OnClick` (`Blizzard_SharedXML/Classic/UIDropDownMenuTemplates.xml:220+`). The previous code replaced only `OnClick`, so on the modern pair the stock menu still opened on mouse-down while the custom picker opened on click. The picker now replaces whichever handler the client installed and clears the other; one click opens one list. The template, its 16px inset, the dropdown width and every anchor/layout value are unchanged.
- **FIX — every font row was a solid green block.** Font choices are file paths (`Fonts\FRIZQT__.TTF`). `toggleMediaPicker` treated any value containing `\` or `/` as a texture and passed the font file to `Texture:SetTexture`; the client draws an unloadable texture as solid green. Texture preview is now opt-in per dropdown: only the status bar, border and background lists set `isTexturePicker`. The border-vs-fill heuristic inside that branch is unchanged.
- **NEW — font rows preview their own face.** The font list marks itself `isFontPicker`; each row calls `SetFont(value, 12, "")` under `pcall` and falls back to `GameFontHighlightSmall` when the path is refused (`SetFont` returns false) or raises. The row buttons are shared across all four pickers, so non-font pickers reset the font object explicitly; a font preview cannot leak into the next list.
- **OBSERVED, NOT EDITED — a disabled dropdown can still be opened by the frame's body click.** `UIDropDownMenu_DisableDropDown` disables the template arrow, but the frame's own `OnMouseDown` is the add-on's handler and does not consult the disabled state. This is a separate, unreported symptom; per the lane rule it is recorded here and left for a follow-up rather than folded into a release that only needs the two reported symptoms.
- **Deliberately not adopted — the third-party flat-button rewrite.** The user-supplied patch replaced the whole template with a flat button, a custom popup and new layout offsets. That restyles every dropdown on every client and changes the options layout, while the two reported symptoms are fully addressed at the activation and preview layers. The minimal root-cause fix keeps the player-visible frame, width, anchors, spacing and the existing `SetValues` / `SetValue` / `SetDisabled` contract.
- **Unchanged:** the saved-variable shape, option values, every other options page, `TacoTip_Extras` (separate add-on; not edited), and the tooltip pipeline.

### Power bar (`main.lua`)

- **FIX — a restricted unit's power bar never appeared on Forever/Live.** `UnitPowerMax` is documented `SecretWhenUnitPowerMaxRestricted = true` and `UnitPower` `SecretWhenUnitPowerRestricted = true` on `origin/forever` and `origin/live`; the show gate compared the max with `> 0`, which a secret value cannot survive. The gate now treats a secret max as "show" and the bar passes `UnitPowerMax`/`UnitPower` untouched to `SetMinMaxValues`/`SetValue`; those APIs carry `SecretArguments = "AllowedWhenTainted"` and `SecretArgumentsAddAspect = { Enum.SecretAspect.BarValue }` on both branches. Non-secret clients keep the original `max > 0` gate, and a zero max still hides.
- **Unchanged:** `UnitPowerType`/`PowerBarColor` color selection, the event/ticker updates, the anchors, the padding lifecycle and the health bar. `issecretvalue` is a read-only client global and is declared in `.luacheckrc`; the add-on does not define or replace it.

### Achievements (`main.lua`, `options.lua`)

- **CHANGE — achievement points are Retail-only for now.** The root options page previously enabled the toggle on WotLK Titanforge, Retail and Forever; it is now enabled only when `CI:IsRetail()`. The unit render is also gated with `isRetail`, so a saved `show_achievement_points = true` cannot add an achievement row on Classic Era, TBC Anniversary, Titanforge or Forever. Retail is unchanged.
- **Unchanged:** the saved-variable key, the disabled-state presentation on clients without the feature, and the inspector's achievement read.

### Verification

- **Pins — twelve new checks in `Tests/harness/options_test.lua`.** The mock now models the real `UIDropDownMenuTemplate` arrow child and the client-family activation: `OnMouseDown` on project 1 (Forever/Retail), `OnClick` on 2/5/11 (Classic Era/TBC/Titanforge). The checks assert: the font and status-bar dropdowns declare their preview kind; the arrow exposes exactly one activation handler; one click opens no stock menu and opens the custom picker; a font row is not painted with its file path and previews its own face; a known status-bar texture still paints its row.
- **Pins — four more in `Tests/harness/tooltip_test.lua`.** A secret `UnitPowerMax` sentinel makes the power bar show and records the secret max/value on the status bar; a non-secret zero max still hides it; the achievement row is present when `iface == 120105` (Retail) and absent on the other four. The `settings_test` achievement toggle now asserts Retail only (Forever, Titanforge, Classic and TBC disabled).
- **Red proof:** the pre-fix `options.lua` fails **6/79** on Forever (`handlers=2`, `stockOpened=1`, `texture=Fonts\2002.TTF`, font preview nil) and **4/79** on Classic Era (green font texture, font preview nil; the classic arrow already had one handler). A mutant that drops the status-bar texture flag fails **2/79** (`texture=Interface\Buttons\WHITE8X8`). The fixed tree passes **79/79**.
- **Red proof — power bar and achievements:** the pre-fix show gate fails **3/204** on Forever (`shown=false`, `max=nil`, and `main.lua:2947: attempt to compare number with table`); an always-show mutant fails the zero-max preservation pin **1/204**; the pre-fix achievement render fails **1/204** on Forever (row present) while Retail stays **204/204**; the old achievement gate in `options.lua` fails `settings_test` **1/65** on Forever and Titanforge, with Retail **65/65**.
- **Gates:** `bash Tests/harness/run_all.sh` 72/72 on lua5.1, lua5.4 and luajit; `luacheck .` 0 warnings / 0 errors in 88 files; both `verify_release* --worktree` scripts PASS.
- **In-game verification is pending.** The operator's Forever pass is the acceptance rung: open the font dropdown and the three texture dropdowns (one list, readable font rows, working previews); turn the power bar on and confirm it appears for a restricted unit; confirm achievement points are absent on Forever and remain available on Retail.
- **Version 0.9.6** in `TacoTip.toc`, the `main.lua`/`options.lua` fallbacks, README frontmatter, this changelog, AGENTS.md, and both `load_test.lua` version pins.

---

## [0.9.5] — 2026-11-06

### Portrait stability — Retail / WoW Forever (`main.lua`)

- **FIX — the unit-frame guard could not prove the same unit on the first tick.** `UnitFrame_UpdateTooltip` re-drives `GameTooltip:SetUnit` every `TOOLTIP_UPDATE_TIME` = 0.2 s (`Blizzard_UnitFrame/Mainline/UnitFrame.lua:396-407`); `SetUnit` calls `ClearLines()` before the addon's post-call (`TooltipDataHandler.lua:272-300`), so `OnTooltipCleared` runs while `currentUnitGUID` may not have been written yet. On Retail/Forever the pre-`Show()` post-call is exactly where the unit reads are weakest. The state now records the owner frame's unit GUID at the top of `onTooltipSetUnit` (before resolution), and the guard accepts it as an identity proof alongside `currentUnitGUID`. The guard also waives the missing `owner.UpdateTooltip` while the tooltip is shown — `UnitFrame_OnLeave` nils it before `FadeOut()`, and `UnitFrame_UpdateTooltip` re-arms it only after `SetUnit` returns. Classic clients keep the old guard; the new branches are gated to `isForever or isRetail`.
- **FIX — the portrait side was corrected one tick late.** On the modern pair the post-call runs before `Show()`, so `GetRight()` is 0 on the first render and its side is a guess; the next render re-anchored and produced the visible edge flip when the tooltip sat at the screen edge. The side decision is now a helper, and `onTooltipShow` calls it with a force flag: `OnShow` is laid out and still runs before the frame is presented, so the first visible frame already uses the correct side. The side cache, scale/invert keys and `ClearAllPoints`/`SetPoint` math are unchanged; `ApplyTooltipAppearance` still uses the cache-gated path.
- **HYGIENE —** `SetPortraitZoom`, `SetAlpha(1)` and `Show()` were three C calls on every render; they now run only when the value changed (zoom is re-applied after a model reload).
- **Unchanged invariants:** same-GUID `keepModel` is still a complete no-op; a proven different unit still hides, clears the model and drops the loaded-unit key; non-unit tooltips still tear down; no portrait `OnUpdate`; `custom_pos`, `custom_anchor`, the dot, `syncTooltipMoverPosition` and the `GameTooltip_SetDefaultAnchor` hook are untouched.

### Locale rendering and fonts (`options.lua`, `textures.lua`, `main.lua`)

- **FIX — non-Latin tooltips rendered missing-glyph boxes.** The client ships one font file per alphabet (`Fonts\FRIZQT__.TTF` roman, `FRIZQT___CYR.TTF` Cyrillic, `2002.TTF` Korean, `ARKai_T.ttf` zhCN, `blei00d.TTF` zhTW — verified in `Blizzard_Fonts_Shared/Mainline/GameFonts.xml` and `Shared/Fonts.xml`). TacoTip's shipped default was the roman path and `applyTooltipFonts` applies one path to every line, including Blizzard's own name/race/level/guild rows. `TT:GetLocaleFontPath()` now returns the client alphabet's face (client first, then a non-roman addon-language override), and `GetResolvedTooltipFont()` treats the historical `Fonts\FRIZQT__.TTF` default as "client default". An explicitly chosen non-default font is still honoured.
- **FIX — the built-in font picker offered faces that cannot draw the displayed script**, and the choice persists in SavedVariables. The list is now filtered at runtime on `TT:GetDisplayLocale()` (client alphabet first, then a non-roman override), not at file-load on `GetLocale()` before SavedVariables exist. `ttFilterFontList` keeps the ruRU/koKR/zhCN/zhTW script faces (plus the faces the bundled LibSharedMedia coverage table marks for that language), drops the Cyrillic and Traditional-Chinese faces on accented-Latin clients (neither carries é/ï/ö), and drops unverified `FRIZQT_.TTF`, `K_Damage.TTF` and the six unreferenced `ZY*.TTF` faces. SharedMedia entries are appended unchanged: they are the player's own additions and cannot be classified here. CJK matching is case-insensitive; the duplicate uppercase `BLEI00D.TTF` is gone.
- **FIX — a refused `SetFont` was cached as success.** `callLabeled` returns `SetFont`'s boolean; the line now caches the font only when the call did not return `false`, so a missing file is retried instead of staying wrong forever.
- **CLEANUP —** three bare English strings in `Locale/enUS.lua` that had no key (array entries 1-3) are removed; no code read them.

### Unit-frame instruction row (`main.lua`)

- **FIX — "Right Click for Frame Settings" sat under TacoTip's rows.** The line is Blizzard's own `UNIT_POPUP_RIGHT_CLICK`, added by `UnitFrame_UpdateTooltip` after the addon's post-call and immediately before `Show()`. A secure post-hook on `UnitFrame_UpdateTooltip` blanks the matching trailing line after every refresh: the client adds it after `SetUnit` returns, so `OnShow` fires before it exists and the later `Show()` is a no-op on an already-shown frame. The client adds a blank spacer with it and the tooltip API has no line-removal call, so one empty row remains at the bottom.

### Verification

- **New pins:** Forever harness `P15` — 16 checks: five 0.2 s re-drives do not hide or destroy the 3D model; the first re-drive after OnLeave does not hide it; the owner GUID is the sole proof when currentUnitGUID is missing and a changed owner unit still hides; a non-throwing SetUnit(false) is not cached as success; a proven different unit still tears it down; NPC portraits render on the 3D model and the 2D fallback; `OnShow` re-anchors and chooses the left edge at the right screen edge; the instruction row is blanked after the 0.2 s refresh — 92/92. `tooltip_test` gains eight locale-font checks (ruRU → CYR, zhCN → ARKai, enUS → FRIZQT, a non-roman client beating a different-script override, the runtime picker on a roman client, and accented-Latin clients keeping their face under ruRU/zhTW overrides) plus a cross-client portrait-gate pin (Classic still runs the teardown path, modern skips it); `locale_test` gains a structural-parity pin (keyed set and format placeholders for all 11 tables); and the `font_test` list is now a renderability pin on all six locales. Each fix pin was shown red on the pre-change code.
- **Gate state:** `bash Tests/harness/run_all.sh` 72/72 on lua5.1, lua5.4 and luajit; `luacheck .` 0 warnings / 0 errors in 88 files; `verify_release.sh --worktree` PASS; `verify_release_extras.sh --worktree` PASS. In-game verification is the final word and is pending.
- **Removed from the tree:** the accidentally tracked `mnemon-mirror/runtime/MEMORY.md` (agent memory mirror, not addon runtime); `mnemon-mirror/` is now ignored.

### Known issue / diagnosis only

- **Tooltip flashes at its previous position, and a world mouseover that runs away can leave the tooltip on the cursor.** Both reports (`pryll_`) come from the client's tooltip lifecycle: the modern post-call runs before `Show()`, `UnitFrame_OnLeave` calls `GameTooltip:FadeOut()` (an engine method with no Lua body on any branch), and the world-cursor hide path is client-owned. TacoTip's render did not cause them, and no behavior was added for them in this release. A `UPDATE_MOUSEOVER_UNIT` safety-net was prototyped and deliberately not shipped: it is a second symptom, outside this build's scope.
- **One blank row remains** where the Frame Settings line was, because `GameTooltip` exposes no line-removal API.
- **Roman client + non-roman addon-language override:** on enUS/enGB the override's face is used; on an accented-Latin client (deDE/frFR/esES/esMX/itIT/ptBR) the client face is kept because `FRIZQT___CYR`/`bLEI00D` do not carry é/ï/ö, so the override's non-Latin addon rows can be unrenderable until a matching font is chosen. SharedMedia fonts are not script-classified.
- **Non-roman client + a different-script override:** the client's face wins, so the client's own rows stay correct but the override-language labels can be unrenderable (e.g., ruRU client + zhCN language).

---

## [0.9.4] — 2026-11-06

### Tooltip taint (`main.lua`)

- **FIX — removed the Forever-only `GameTooltip.AddLine`/`AddDoubleLine` override.** Replacing a method on `GameTooltip` taints the frame. Blizzard's secure tooltip-data pipeline (`TooltipDataHandler:ProcessLines` → `AddLineDataText`, reached from `SetUnitAuraByAuraInstanceID` via `securecallfunction`) then executes tainted and cannot perform the boolean/string tests it makes on secret fields (`wrapText`, `leftColor`, `leftText`). That is the `attempt to perform boolean test on field 'wrapText'` error on buff hover, and it is the same taint that leaves the player/pet unit tooltips as raw client text.
- **REMOVED — the text predicate and row block.** There is no tooltip method override and no `_tacoTipForeignScoreBlock` marker. The earlier `issecretvalue`/`canaccessvalue` guard addressed only the comparison; the override itself was the taint source.
- **NEW — the row is blocked at the source instead.** `FojjiCoreNS.Tooltips.Set("bisGearScore", false)` runs on Forever at load and again on `ADDON_LOADED` for `FojjiCore`/`FojjiCore_BiS`. This is FojjiCore's own published option; TacoTip never touches `GameTooltip`, and no other addon's lines are filtered.
- **NEW — mover example no longer replaces a live unit-frame tooltip.** `ShowExample` returns while the tooltip's owner declares `owner.unit`; the client keeps ownership and its 0.2 s re-drive, so the player/pet/target frame shows its own text instead of the cached player example. `custom_pos`, `custom_anchor`, the dot and `syncTooltipMoverPosition` are untouched.
- **FIX — self tooltip lost every TacoTip row.** `CI:GetUnitData("player")` is always nil (self is live, never inspected), so the items-keyed score memo can never answer for the player. The first render registered the item-load callbacks and `TacoTip_GSCallback` then cleared the retry gate; the re-render skipped `GetScore` and the player tooltip stayed header-only. Self now always takes the live path.
- **FIX — Pawn blinked on self.** Pawn is now memoized separately for the player (not through the nil inspect `items` key), the memo is cleared on `PLAYER_EQUIPMENT_CHANGED`, and the external `TT_PAWN:GetScore` call is `pcall`-isolated so a Pawn throw cannot abort the render and erase the already-queued GearScore/iLvl lines.
- **NEW — pins.** `GameTooltip.AddLine`/`AddDoubleLine` must be the original functions, the marker must be absent, and the FojjiCore option must be the only row path.

### Scoring (`gearscore.lua`)

- **FIX — hunter 1H read 2 on the item but 0 on the character.** The character total applied the max-level hunter melee weight (×0.3164) unconditionally: a green 1H with raw score 2 became 0.63 and floored to 0. The weight now applies only while a ranged weapon is equipped; without one the melee weapon counts at full value.
- **FIX — a positive total can no longer disappear.** A total that still floors to 0 is clamped to 1 instead of hiding the line. The test mock's `GetPlayerInfoByGUID` was also returning an extra leading `true`, which shifted the class to `"Tester"` and left every hunter branch unexercised; fixed, with pins for the no-ranged and ranged cases.

### Diagnostics (`main.lua`)

- **FIX — `/tt diag` no longer calls the protected `CheckInteractDistance` directly on Forever/Retail.** The slash-command path is tainted, so the call raised `ADDON_ACTION_BLOCKED` (`UNKNOWN()`); the inspect path is the only sanctioned caller, through the library probe. The diagnostic reports `InteractDist(1)=n/a (protected)` on the mainline clients.
- **NEW — `GearScore option` and `live self score` rows.** A missing self line can now be attributed to the option, the score, or the render instead of guessing.

### Release gate

- **Version 0.9.4** in `TacoTip.toc`, the `main.lua`/`options.lua` fallbacks, README frontmatter, this changelog, AGENTS.md, and both `load_test.lua` version pins. This is the 0.9.4 release build; no tag yet.
- **Verification (2026-11-06):** `luacheck .` 0 warnings / 0 errors in 88 files; `bash Tests/harness/run_all.sh` 72/72 on lua5.1, lua5.4 and luajit; `bash Tools/verify_release.sh --worktree` PASS; `bash Tools/verify_release_extras.sh --worktree` PASS; Forever 76/76.
- **In-game confirmation (WoW Forever, 2026-11-06):** the FojjiCore row is blocked; hovering player buffs in combat no longer raises the `TooltipDataHandler` secret-value error; the self Pawn line persists; the hunter 1H now totals correctly (operator-confirmed).
- **Correction:** the 0.9.2 release note's "71 pins", "71/72", "only tooltip_test FOREVER red" and "both verifiers PASS" wording was stale. The counts at that time were 76 Forever pins and 72/72 root invocations, both verifiers PASS; the two Forever pins were re-scoped to the Talents-off contract in 0.9.3.

### Known issues (deferred to 0.9.5)

- **3D portrait blink on unit-frame hover.** The client's 0.2 s unit-frame re-drive can re-anchor the portrait on first hover. It is a portrait side-cache lifecycle issue, separate from the mover text fix, and is deferred.
- **`Right click for Frame Settings` on unit-frame hover.** The client's `UNIT_POPUP_RIGHT_CLICK` row on player/target/pet/party frames and its interaction with TacoTip's unit-frame render are still under investigation; deferred.

---

## [0.9.3] — 2026-11-05

### Forever unit tooltip (`main.lua`)

- **NEW — player-tooltip row ownership.** After the name/guild/level header is captured, every row past the header is dropped on Forever for **player** tooltips only. A stale foreign score row, or a row from a previous render, cannot be re-emitted through the write-back. Creature tooltips keep the client's own rows (titles, quest markers, trainer/repair tags), which nothing in this addon re-emits.
- **NEW — foreign score row refused at the line choke point.** A row carrying both of the foreign score literals is refused before it is added, so it cannot reach the preserved set. This is a Forever-gated method wrapper; the secret-value guard in 0.9.4 makes it safe on combat aura text.
- **NEW — inspect-queue drop counters.** `/tt diag` renders queue-overflow drops (the cap-25 discard of the oldest queued entry) and queue-drain drops (a queued entry that came off the drain loop without being served). Nothing reads them; no gate, throttle, timing or queue behavior changes.

---

## [0.9.2] — 2026-11-05

### Forever unit tooltip (`main.lua`, `options.lua`)

- **NEW — Talents are fully gated off on WoW Forever.** The Talents block now requires `TacoTipConfig.show_talents and not isForever`, and the render clears any spec overlay icon a previous build may have left behind. No Talents line, no spec text, no spec icon renders on Forever (16001) even with the option on. Classic Era, TBC Anniversary, Titanforge, and Retail render Talents exactly as before.
- **NEW — stale rows are dropped at the handler on Forever.** After the name/guild/level header is captured, every row past the header is dropped before the addon rebuilds the tooltip, so a foreign score row or a previous render's own rows can never be re-emitted through the write-back.
- **NEW — the Tooltip Style dropdowns re-render the open tooltip.** `TT:RefreshOpenUnitTooltip()` rebuilds the visible unit tooltip so a FULL/COMPACT/COMPACT-MINI/MINI selection applies immediately instead of on the next hover. Forever-only: other families keep their existing behavior (the option is persisted and applied on the next render, exactly as before). Both style dropdowns (root page and tooltips page) call it.
- **Target line, coloring, portrait, borders preserved.** The Target line (including the Target: None state), class-colored name, difficulty-colored level line, green guild tag, 3D portrait lifecycle, and class-colored borders are untouched and render as the Classic reference.

### Forever inspect data (`Libs/LibForeverInspector`)

- **FIX — the modern specialization answer is read as an index.** `C_SpecializationInfo.GetSpecialization` returns a 1-based specialization INDEX on Forever (generated `SpecializationInfoDocumentation.lua`: `GetSpecialization -> specializationIndex`; Blizzard passes it straight to `GetSpecializationInfo`, e.g. `Blizzard_HeirloomCollection.lua:29-33`). The old code read it as a specID, so every unit parked on spec 1 and Pawn scored the wrong spec (no scale, no Pawn line after item data). The loop now matches the index and resolves the real specID/name/icon from `GetSpecializationInfo`; `GetInspectSpecialization` (a true specID) stays a fallback, and `UnitClass` supplies the classID when the ID route yields nothing. Non-Forever paths are byte-identical in behavior.
- **FIX — Forever talent points come from the modern data.** `specIndexByGroup`/`talentPoints` were built with the Classic tab helper, which returns 0/0/0 on Forever and left the group index at 1. The cache now stores the modern points and the resolved spec index. Retail and the Classic family paths are unchanged.
- **FIX — an all-empty Forever read is never committed fresh.** When `INSPECT_READY` answers before any link (or icon) is populated, the empty table used to be committed with a fresh `.time`, so both scorers read 0 for the whole cache window. Empty now stays `incomplete`, takes the same retry ladder as a texture-without-link slot, and stamps nothing.

### Regression pins (`Tests/harness`)

- **NEW — `Tests/harness/forever_tooltip_test.lua` (71 pins), registered in `run_all.sh`.** All new coverage lives here; no classic test file was modified. Pins: Talents line/spec text/spec icon absent on Forever with `show_talents` on; Target line, TacoTip-owned color-coded iLvl line; FULL vs MINI vs COMPACT layouts; open-tooltip rebuild on selection (and not when hidden); stale foreign/previous-render rows removed; Pawn present after item data, persistent across completions, with miss/wrong-unit safety; empty snapshot never fresh with empty-to-full recovery; modern spec index correct (2, not 1); guildless players (no guild line, scores intact); NPC rows + targetless target line preserved; own-tooltip (no Target, live scores); Target: You, iLvl-inline, Realm, portrait, separators, refresh stability, doubled-color purity with a self-proving detector. Every defect pin was shown RED on a `git show HEAD:`-derived throwaway copy (old main: 4 red including all Talents pins; old lib: 10 red across Pawn/empty-guard/spec/recovery) and GREEN on the tree, on lua5.1, lua5.4, and luajit.
- **Version literals `0.9.1` → `0.9.2`** in the `TacoTip.toc` version pin and the diagnostics version pin (`Tests/harness/load_test.lua`) as part of the version bump. No behavior pins touched.

### Release gate

- **Version bump to 0.9.2** in `TacoTip.toc`, the `main.lua`/`options.lua` fallbacks, the harness version pins, and the README frontmatter.
- **Verification:** `run_all.sh` is 71/72 on lua5.1, lua5.4 and luajit (71 pre-existing + the new Forever file green; the single red invocation is `tooltip_test FOREVER`); `luacheck .` 0 warnings / 0 errors in 88 files; both release verifiers PASS. The two pre-existing `tooltip_test FOREVER` pins that assert the old Talents-on-Forever readout (`21/0/0`) fail by operator order (Talents are banned on Forever); all other families pass unchanged. Those two pins need operator disposition.

---

## [0.9.1] — 2026-11-04

### Inspect-queue diagnostics (`Libs/LibForeverInspector`, `main.lua`)

- **NEW — two additive queue counters.** `queueOverflowDrops` increments when the 25-entry cap discards the oldest queued request, and `queueDrainedDrops` increments for a queued entry that comes off the drain loop without being served. `/tacotip diag` renders them as `queue overflow drops` and `queue drain drops`. Observability only: no gate, throttle, timing, or queue behavior reads them, and no behavior changes.

### Regression pins (`Tests/harness`)

- **`CanInspect` is pinned to the one-argument contract.** A strict mock raises if more than one argument is passed; the pin asserts the observable result, so a two-argument (`showError`) call cannot ship green.
- **Queue mechanics are pinned.** The 25-entry cap drops the oldest queued request and counts it once; `mouseover` keeps the tail through later requests; a re-hover bumps the current hover to the tail; a queued entry that departs unserved is counted as a drain-shed. The observations are public-surface only (the sequence received by `NotifyInspect`, `GetInspectStats().queueLength`, and the two drop counters).
- **Saved-variable migration and sanitize are pinned.** A version upgrade clears the exact legacy `{TOPLEFT,TOPLEFT,0,0}` dot, keeps a real dragged position, and bumps `conf_version`; a same-version load does not re-clear the legacy dot; per-load sanitize clears nil-offset and non-table `custom_pos` shapes while a valid position survives. The pins drive the live `ADDON_LOADED` handler.

### Comment corrections (`Libs/LibForeverInspector`)

- **The suppressor comments now match the shipped gate.** Both the mechanism note and the installer note said "Classic Era only"; the shipped and pinned coverage is Classic Era **and** TBC Anniversary. WotLK Titanforge, WoW Forever and Retail do not install it. Comment-only: zero code change.

### Tooltip render (`main.lua`)

- **One separator literal hoisted.** The `"|cFF444444" .. string.rep("-", 30) .. "|r"` line used at two render sites is now a single module-level `SEPARATOR_LINE` constant next to the other pre-formatted constants. Byte-identical output.

### Release gate

- **Version bump to 0.9.1** in `TacoTip.toc`, the `main.lua`/`options.lua` fallbacks, the harness version pins, and the README frontmatter.
- **Verification:** full gates are 71/71 on lua5.1, lua5.4 and luajit; `luacheck .` 0 warnings / 0 errors in 87 files; both release verifiers PASS. The new pins were proven red on throwaway copies before acceptance.

---

## [0.9.0] — 2026-11-03

### Tooltip Render Optimization & Markup Caching (`main.lua`)

- **Class icon atlas markup memoization:** Class icon atlas strings are now cached per class and configured size in `classIconMarkupCache[size][class]` instead of rebuilding string format specifications on every tooltip render tick.
- **Pre-spaced faction, PVP, and role icons:** Static inline texture strings (`HORDE_ICON_SPACED`, `ALLIANCE_ICON_SPACED`, `PVP_FLAG_ICON_SPACED`, `ROLE_ICONS`) are pre-formatted once at load time, eliminating per-frame string concatenations for badges.
- **Color code integer hashing:** Color codes in `makeColorCode` are keyed by integer hash `ir * 65536 + ig * 256 + ib` with boundary clamping `[0, 255]`, preventing repetitive hex formatting across renders.
- **Difficulty color caching:** Hostile and unit quest difficulty colors are memoized by target level in `questDifficultyColorCache`, automatically invalidated when the player levels up.

### Power-Bar Anchor Alignment (`main.lua`)

- **FIX — power bar renders beneath the health bar instead of inside tooltip text.** When `TacoTipConfig.show_hp_bar` was active, the power bar was anchored at vertical offset `+9`, drawing 9 pixels *inside* the tooltip body across text lines. The anchor is now corrected to `-9` when stacked beneath the health bar, and `-1` when displayed standalone.

### Leaderboard Slash Command Forwarding (`options.lua`)

- **Slash forwarding to TacoTip Extras:** Intercepts `/tt lb`, `/tt rank`, `/tt ranks`, and `/tt leaderboard` in TacoTip's primary slash handler and delegates to `_G.TacoTipExtrasToggleLeaderboard()` if available, allowing quick access without opening the full TacoTip configuration menu.

### Protected API Resilience (`main.lua`)

- **Protected API containment:** `SetClampRectInsets` is guarded with `pcall` and bypassed during `InCombatLockdown()` across all clients, preventing execution taint during combat state transitions.

### Tooltip Border Cold-Boot Reliability (`main.lua`)

- **Direct native NineSlice and tooltip border tinting:** `applyTooltipBorderOverlay` and `resetTooltipBorderToDefault` now directly tint Blizzard's native `NineSlice` (`NineSlice:SetBorderColor`) and `tooltip:SetBackdropBorderColor` alongside the overlay frame. This ensures class-colored borders apply immediately on initial game boot across all clients without requiring a `/reload`.

---

## [0.8.9] — 2026-10-31

### GearScore item-data retry gate (`main.lua`)

- **FIX — a stationary hover no longer re-registers the same item loads five times a second.** `GetScore` registers `ContinueOnItemLoad` callbacks for every uncached slot. The unit tooltip called it on every render, and the client re-drives a unit-frame tooltip every 0.2 s. On the Classic family the client's `AddCallback` requests the item on every registration, so one hovered player with an unresolved item could repeat the same request for as long as the tooltip stayed up; on every client the callback list and the completion repaint grew with the hover duration.
- **How it behaves now:** the first render attempts immediately. If the score is still 0, the next attempt is due after 0.5 s, then 1 s, 2 s, 4 s and 8 s (capped). A completed item load (`TacoTip_GSCallback`) or a fresh inspection (`INVENTORY_READY` / `TALENTS_READY`) clears the ladder. No timer is scheduled between attempts; the due time is checked on the next render.

### GearScore & Pawn positive-path memo (`main.lua`)

- **A rendered score is reused until the inspected gear changes.** Once every item is cached, `GetScore` still rebuilt 20 `Item` wrappers, checked 20 item caches and read 18 item infos on every call, and `TT_PAWN:GetScore` walked all 18 slots and evaluated Pawn scales on every call — while the unit tooltip calls both five times a second. The memo is keyed on the inspection cache's `items` table identity (`LibForeverInspector.lua:3782` replaces that table on every complete inspection) plus the active talent group for Pawn, so the same table means the same gear and the score cannot have changed. A new table, a completion callback or a fresh inspection invalidates it; the player's own live inventory is never memoised. Uncached Pawn player-score evaluations also share the exponential retry gate (`_gsRetry`).

### Specialization icon memo & hover queue priority (`Libs/LibForeverInspector`)

- **Static specialization icons are memoised per `(class, specIndex)`.** On Classic Era and TBC Anniversary (where `_G.GetSpecializationInfoForClassID` is absent), `lib:GetSpecializationIcon` previously walked up to 40 talent rows via `pcall(lib.GetTalentInfoByClass, ...)` on every 0.2 s tooltip refresh for both primary and secondary specializations. Resolved static icons are now cached in `specIconByClassTab[class][specIndex]` for `O(1)` lookup on subsequent renders.
- **Hovered units stay ahead of background proximity-scan candidates.** Because the inspect queue drains newest-first (LIFO), a background `ScanNearby` tick that enqueued a nameplate unit after a `mouseover` hover while an inspect was in flight previously placed the nameplate candidate ahead of the unit under the cursor. `lib:DoInspect` now keeps `"mouseover"` at the head of the LIFO queue so the next available inspect slot serves the hovered unit first.

### Unit-frame tooltip refresh stability (`main.lua`)

- **FIX — asynchronous inspect and item-load completions preserve `UnitFrame_UpdateTooltip` lines on Retail and WoW Forever.** On Retail and WoW Forever, `UnitFrame_UpdateTooltip` (`Blizzard_UnitFrame/Mainline/UnitFrame.lua:389-401`) appends a blank line and `UNIT_POPUP_RIGHT_CLICK` (`"Right-click for frame options"`) after `GameTooltip:SetUnit`. Refreshing an active unit-frame tooltip via raw `GameTooltip:SetUnit` on `INVENTORY_READY`, `TALENTS_READY`, `TacoTip_GSCallback`, `MODIFIER_STATE_CHANGED`, or `UNIT_TARGET` previously dropped those two lines until the next 0.2 s `GameTooltip_OnUpdate` tick restored them. When `GameTooltip:GetOwner()` is a Blizzard unit frame whose `UpdateTooltip` is `UnitFrame_UpdateTooltip` for the displayed unit, refreshes now re-drive `UnitFrame_UpdateTooltip(owner)` directly so tooltip height remains steady.

### Power-bar lifecycle (`main.lua`)

- **FIX — the padding survives a re-render and is re-applied after a teardown.** `clearTooltipVisuals` cleared the tooltip padding on every render, while the power-bar block re-applied it only when its `_tacoTipPadding` memo was not already 10 — and that memo was never reset. The padding therefore existed for one render and was lost. The clear now lives in the real teardown branch (`not keepModel`), resets the memo, and the next render puts the padding back.
- **FIX — hiding the bar drops its padding.** Turning the power bar off, or a unit with no power, used to hide the bar while leaving the tooltip padded. Both hide paths now clear it.
- **FIX — unit events are registered once per unit.** The bar registered its three `UNIT_*` events on every render (`pcall(RegisterUnitEvent, ...)` ×3). It now registers once per unit token and re-registers when the unit changes; `stopPowerBarTicker` clears the marker because it already unregisters everything.

### Modifier keys (`main.lua`)

- **FIX — Ctrl and Alt no longer rebuild the unit tooltip.** The wide/mini style only reads the Shift key, but the event handler rebuilt the whole tooltip on any modifier press and release. It now filters on the event's `key` payload (`LSHIFT` / `RSHIFT`), so Ctrl/Alt no longer cost a full `SetUnit` for no visual change.

### Release gate and test suite

- **The release verifier now checks more than the file list.** It asserts that the TOC version matches the `main.lua`/`options.lua` fallbacks and the README frontmatter, that all five supported interfaces are advertised, that `## SavedVariables` declares `TacoTipConfig`, and that the `## IconTexture` target exists in the package.
- **The item-request throttle test now runs.** Its whole block was guarded on `type(GS.RequestLoadItemDataByID)`, but that helper is file-local, so the block had never executed. It now drives the public `GetItemScore` path and counts the raw `C_Item.RequestLoadItemDataByID` calls (first passes, rapid second is throttled, different id gets its own slot, window expiry re-requests).
- **Verification:** full gates are 71/71 on lua5.1, lua5.4 and luajit; `luacheck .` 0/0 in 87 files; release verifier PASS. New pins were proven red on the pre-fix code: the power-bar/backoff/memo/modifier block fails 12 checks against the old `main.lua`, the revived throttle test fails 3 checks when the throttle is removed, and the verifier fails on a deliberate README version drift.

---

## [0.8.8] — 2026-10-26

### Inspection cache correctness (`Libs/LibForeverInspector`)

- **FIX — partial gear swaps are never scored or cached as fresh.** `cacheUnitData` stages the slot read and commits it only when every equipped slot's hyperlink has resolved. An incomplete read leaves the last complete snapshot in place; a retry owns it while pending, and the last complete GearScore/iLvl stays visible instead of blinking.
- **FIX — freshness is gated on completeness.** `isCacheFresh` no longer reports an incomplete record as fresh; an incomplete record with no retry pending (the retry could not resolve the unit, or there is no timer) is re-asked on the next hover.
- **FIX — retry budget per inspection.** Six retries with 200 ms → 1.5 s backoff, reset by a fresh `INSPECT_READY`. The old budget was per record, so a new inspect could start already exhausted.
- **FIX — emptied slots clear.** A slot with neither a link nor an icon now removes the cached link instead of keeping the unequipped item's score.
- **FIX — out-of-range gear changes mark stale.** `UNIT_INVENTORY_CHANGED` sets `.stale` for any cached group member; only the immediate re-inspect stays distance-gated.
- **NEW — bounded cache and public queries.** 512-entry session ceiling; eviction only for complete, ten-minute-old records with no live unit and no retry in flight. New `lib:IsCacheFresh`, `lib:IsCacheStale`, `lib:GetUnitData`.
- **FIX — a read that exhausts its retries no longer claims freshness.** The exhaustion branch used to stamp `data.time = now` and clear `incomplete`, which made a FIRST inspect that never resolved look complete and fresh for the whole 300 s window: no GearScore line and no re-inspect for five minutes. The record now keeps its last complete stamp (or none), stays `incomplete`, and parks for a 20 s `GetTime` backoff (`failedUntil`) so it is asked again without hammering `NotifyInspect` on every hover.
- **FIX — failed reads are reclaimable, so the session ceiling holds.** Eviction ages incomplete records by their `lastAttempt` instead of refusing them forever; an entry whose retry is in flight is still never removed.

### GearScore item data

- **FIX — item data for inspected gear is requested, not merely awaited.** `GetScore` registers `ContinueOnItemLoad` callbacks for every slot whose item data is not cached, but the client only fires those on `ITEM_DATA_LOAD_RESULT`; the method never requests the data itself (verified in the FrameXML mirror: `ItemMixin:ContinueOnItemLoad` is an `ItemEventListener` registration on all five client families). An item the client had never seen could therefore leave the GearScore line unresolved indefinitely. `TT:WarmGearItemData` now issues `C_Item.RequestLoadItemDataByID` for the missing links, throttled per item id at the same 2 s interval the scoring path uses, and skips links the client already holds. Nothing is displayed from this path: it only makes the existing callbacks reachable, so the line appears with the real numbers.

### Diagnostics (`/tt diag`)

- **FIX — benign item-load completions are not unit-resolution failures.** A GearScore item-load completion that lands after the tooltip stopped showing that unit is counted as `gsCallbackNoUnit`, not `resolveTooltipUnitFailed`; the problems list also gains a "since load" window.
- **FIX — the cache section works.** It now reads `CI:GetUnitData` (new) and recomputes GS/iLvl/spec instead of reading `gearScore`/`avgItemLevel`/`specialization` fields the library never wrote.
- **FIX — the portrait line is truthful.** It reads `tooltip_portrait` / `tooltip_portrait_3d` (was `show_avatar` / `avatar_3d`) and reports the real 2D/3D mode and zoom.
- **NEW — the report is a structured, fault-isolated artifact.** `TT:CollectDiagnostics()` returns a plain table (verdict, ordered sections, rows with `ok/info/warn/error` status, problems) and `TT:PrintDiagnostics()` only renders it, so the harness asserts the table instead of chat text. A verdict line leads; sections are environment, active unit, tooltip/anchoring, inspect queue, event counters, inspect frame, error history and problems. Every section is `pcall`-guarded in both collection and rendering, and a collection failure still prints version, load state, client family and interface. Session uptime and failure rates make the cumulative counters readable; `portraitSetFailed`, anchor spell/non-unit bypasses and GearScore callback misses are now visible; teardown reasons are sorted; a HIDDEN `InspectFrame` reports `false` instead of `unknown`; error history is capped at 10 rows and problems at 12 with an explicit "...and N more".

### Library and release hygiene

- **FIX — the `LibClassicInspector` alias is no longer taken by force.** A real library already registered by another add-on keeps its table and minor; the alias is published only when the name is free (or already points at this library).
- **PACKAGING — unloaded vendored libraries are no longer shipped or linted.** `LibDBIcon-1.0`, `LibRangeCheck-2.0` and `LibSharedMedia-3.0` stay in the repository for future wiring but are export-ignored and excluded from `luacheck .`; the authored tree is 0 warnings / 0 errors.
- **Test pins:** staged-read/freshness/retry/eviction/stale pins in `Tests/harness/tooltip_test.lua`; the diag pins now prove the callback miss is not a failure and that a shown unresolved render still is; the in-game portrait pins are back in sync with the shipped 66×88 size.

---

## [0.8.7] — 2026-10-24

### Diagnostics & In-Game Telemetry (`/tt diag`)

- **FEATURE — Live Active Unit Context:** `/tt diag` now inspects whatever unit is currently active (`mouseover`, `target`, or `player`) in real-time:
  - Prints Name, GUID, level, race, class, and player/NPC status.
  - Verifies exact inspect capability flags: `CanInspect`, `CheckInteractDistance(1)`, `UnitIsVisible`, `UnitIsConnected`, and `UnitCanAttack`.
  - Calculates true live distance via `_G.UnitDistanceSquared` where supported by the client.
  - Displays cached inspection data state (cache age, `stale`, and `incomplete` flags, cached GearScore, iLvl, Spec) or notes whether an inspection is currently in-flight.
- **FEATURE — Bounded Error History Buffer:** Swallowed `pcall` failures across `DoInspect`, `portrait.SetUnit`, `portrait.ClearModel`, and `TacoTip_GSCallback` are now recorded into a 15-entry ring buffer with relative timestamps, subsystem names, and error messages, ensuring hidden failures are immediately visible in `/tt diag`.
- **FEATURE — Inspect Queue & Refusal Telemetry:** Surfaces inspect queue depth, current in-flight unit, pending duration, cache counts, timeouts, and the exact unit, distance, and reason for the most recent inspect refusal.
- **FEATURE — Dynamic Silent Failure Detection:** Replaced static checks with dynamic runtime health checks flagging stalled inspect queues (>3s), failed unit resolutions, and corrupted configuration state.
- **FEATURE — Load Failure Fallback:** If `main.lua` fails to load, `/tacotip diag` from `options.lua` prints the last `TT.LOAD_STAGE` reached along with the detected client family and interface version.

### Mover & Tooltip State Robustness

- **FIX — Tooltip Mover & Drag Button Input Safety:**
  - `TacoTipDragButton` click handling now checks the `down` state (`if (down) then return end`), preventing anchor cycle confirmation popups from double-triggering or firing prematurely on mouse button press instead of release.
  - `CreateMover` (`OnUpdate`) now validates `updateFrame` (`if (not updateFrame or not updateFrame:IsShown()) then return end`) and guards cursor/frame scale calculations, preventing invalid reposition callbacks if frames are hidden or detached during a drag.
  - Coordinate extraction in `TacoTip_CustomPosEnable` and `syncTooltipMoverPosition` explicitly casts coordinate tuples before calling `SetPoint`, eliminating type ambiguities and defending against malformed position arrays.
- **IMPROVEMENT — EmmyLua Typing & Annotation Parity:**
  - Added explicit field annotations to `---@class tacoTipTooltipState` (`portraitSide`, `portraitAnchored`, `inspectRenderGUID`, `inspectRenderTime`), ensuring static analysis tools and language servers recognize tooltip lifecycle properties without warning.

### Settings & Tooltips Configuration Layout

- **FEATURE — Global Tooltip Scaling (`tooltip_scale`):**
  - Added dedicated global scaling support (50% to 200%, default 100%) dynamically resizing `GameTooltip`, comparison shopping tooltips, and item tooltips.
- **IMPROVEMENT — Tooltip Settings Page Reorganization (`/tt` → Tooltips):**
  - Positioned the **Global tooltip scale** slider and **Portrait scale** slider directly at the very top of the Tooltips settings page for instant access.
  - Redesigned the configuration page into structured, clearly delineated sections:
    1. *Scaling, Presets & General Layout*: Global tooltip scaler (50%–200%), Portrait scaler (50%–200%), quick style presets, font selector, side-by-side text size & max width sliders, and section separator toggle.
    2. *Player & Unit Content*: Symmetrical two-column grid organizing titles, guild info, realm, talents, target, GearScore, inline iLvl, Pawn, faction/PvP indicators, and class icon with dedicated size slider.
    3. *Tooltip Status & Power Bars*: Unified health and power bar display toggles alongside status bar fill texture picker.
    4. *Character Portrait (2D / 3D)*: Master unit portrait toggle, 3D model mode, invert portrait side, and dedicated portrait 3D zoom slider.
    5. *Item Tooltip Data*: Item level, item GearScore, and HunterScore toggles.
    6. *Backdrop & Border Styling*: Class-colored border and background tint toggles, color swatch pickers, border thickness slider, border & background alpha sliders, and border/background texture dropdowns.
  - **Live Control Dependency Updates:** Toggling parent controls (such as Guild Name, Item GearScore, Unit Portrait, 3D Portrait, or Class Icon) dynamically enables or disables their child controls in real time, preventing confusing interactions with inactive sub-options.

---

## [0.8.6] — 2026-10-23

### Tooltips & Anchoring

- **FIX — Creature, player, and target tooltips falling back to screen corner instead of custom position.** When hovering or targeting units in the 3D world, Blizzard calls `GameTooltip_SetDefaultAnchor(tooltip, UIParent)`. In 0.8.4/0.8.5, `onGameTooltipSetDefaultAnchor` gated custom positioning behind `isUnitHoverTarget(tooltip, parent)`. Because `UIParent` lacks a `.unit` property and `tooltip:GetUnit()` is not yet populated during the initial default anchor setup pass, world units failed this check and dropped to the default bottom-left screen anchor instead of docking to `TacoTipDragButton` (`custom_pos`). Added an explicit check for `parent == UIParent or parent == nil or parent == WorldFrame` so all world unit tooltips dock to the user's custom position immediately.
- **FIX — `TT:GetMouseFocus()` over 3D world on modern/TBC clients.** On TBC Anniversary and modern client versions, `GetMouseFoci()` returns an empty table (`{}`) when the mouse cursor is over the 3D world rather than a UI frame. `TT:GetMouseFocus()` now falls back to returning `WorldFrame` instead of `nil` when the table is empty, matching classic `GetMouseFocus()` behavior and ensuring world target detection passes reliably.
- **Preserved bag slot item tooltip anchoring.** Container frame item buttons (`ContainerFrameItemButton*`) pass through cleanly without colliding with `custom_pos`, keeping bag slot tooltips docked to their respective inventory slots without stretching or disappearing.

---

## [0.8.5] — 2026-10-23

### Game Menu & Taint Prevention

- **FIX — Exit Game / Logout button blocked on Classic Era.** Detouring Blizzard's global `PlaySound` caused execution taint when the Game Menu's Quit/Logout button called `PlaySound(...)` immediately before the protected `Quit()` or `Logout()` functions, resulting in `[ADDON_ACTION_FORBIDDEN]`. The out-of-range inspect sound is now suppressed at `GetGameMessageInfo` by muting the refusal's returned `soundKitID`, leaving `_G.PlaySound` completely untainted so the exit button works without interference.
- **FIX — Secure tooltip fade.** Switched `instant_fade` from `DetourHook` to `SecureHook` to preserve function identity on `GameTooltip.FadeOut`.

---

## [0.8.4] — 2026-10-23

### Tooltips & Anchoring

- **FIX — Bag item tooltips vanishing due to anchor point conflict.** In `onGameTooltipSetDefaultAnchor`, an unconditional anchor to `TacoTipDragButton` was conflicting with Blizzard's `ContainerFrameItemButton_CalculateItemTooltipAnchors`, which attaches `BOTTOMLEFT`/`BOTTOMRIGHT` to the container item button without clearing points. This multi-anchor collision stretched the tooltip across the screen or pushed it off-screen. Added `isUnitHoverTarget(tooltip, parent)` so non-unit hovers (bag slots) bypass TacoTip's default anchor hook cleanly.

### Inspection & GearScore

- **FIX — Incomplete inspect data on initial hover cached for 5 minutes.** When `INSPECT_READY` returns for remote players, `GetInventoryItemLink` can return `nil` for equipped items if the client item cache has not loaded the links yet. `cacheUnitData` previously stamped `data.time = now` immediately, freezing partial 1-item GearScore calculations (e.g. GS 104, iLvl 94) in the cache for 300s. Now checks `GetInventoryItemTexture` to detect missing equipped item links, delays `data.time` stamping, and schedules a retry so the complete GearScore displays once links arrive.

---

## [0.8.3] — 2026-10-14

### Localization

- **FIX — the unit `Level` label was hardcoded English on every client.** `main.lua` built the line as `"|cFFFFFFFFLevel|r %s"` while `["Level"]` is translated in all 11 locale files. Every *other* unit-tooltip label (`Target`, `Guild`, `Rank`, `Talents`, `Pet`, `Realm`, `Item Level`…) already resolved through `TACOTIP_LOCALE`, so this was the single label bypassing the locale system — it read `Level` in Korean, Russian and Chinese too. Now resolves via `L["Level"]` with an `or "Level"` fallback so the line stays safe even if a future locale omits the key before the merge can backfill it. Revert-to-fail proven on **all five clients**; the test had to be moved out of the modern post-call block first, because that block is `if (usePipeline and POSTCALLS and #POSTCALLS >= 2)` and Classic never enters it — the test as first written covered only 2 of 5 clients and the mutation exposed it immediately.
- **Removed 24 unreferenced keys from all 11 locale files (263 → 239).** Every one was verified dead first: absent from every `L["..."]` lookup in the addon, absent from `TacoTip_Extras`, and absent from the stale root addon copy (which carries its own self-contained `Locale/` and is unaffected). They were superseded pre-`OPTIONS_*` option labels (`Show GearScore in character frame`, `Unit Tooltips`, `Lock Position`, `Mover`…), plus `Undead`, `Extra`, `RANK_TITLE`, `REALM` and a malformed `" the Kingslayer"` with a leading space. **One was deliberately kept:** `"enUS"` is not a display string at all — it is `_G.TACOTIP_LOCALES["enUS"] = defaults`, the registry entry that locale selection depends on, and deleting it would break every locale. `Average iLvl` was also removable here because `TacoTip_Extras/Frames.lua:449` passes it as a *literal* to `metricRow()` rather than reading TacoTip's locale table; it becomes a proper key in Extras' own locale work.
- **`load_test` now asserts every `L["Key"]` lookup actually resolves**, replacing `nlocale >= 251`. That magic number was only ever a proxy for "the locale table is wired": it went red when the 24 dead keys were pruned even though nothing was broken, and it would have stayed green if a *referenced* key were deleted as long as enough others remained. Scanning the addon sources and requiring every lookup to be non-`nil` in `_G.TACOTIP_LOCALE` tracks the real invariant and needs no updating when keys are added or removed. Two traps it has to handle, both found by making it wrong first: keys containing `\n` are a two-character escape in source but a **real newline** once loaded (24 correctly-defined keys reported as missing until the scan unescaped before comparing), and several keys are legitimately **numeric** — `["CHARACTER_FRAME_GS_TITLE_FONT_SIZE"] = 10`, the `*_XPOS` / `*_YPOS` frame offsets — so the check must test for `nil`, not `type(...) ~= "string"`. A shell-quoted `grep` was tried first and silently returned zero matches, which would have made the assertion a no-op that passes for the wrong reason; it reads the files in plain Lua instead. Verified: 239 lookups / 239 defined / 0 unresolved.
- **Documentation corrected:** `.omg/memory/localization_system.md` described the fallback as a `setmetatable` `__index`, but the real implementation in `_G.TacoTipApplyLocale()` is a **copy-merge** that fills `_G.TACOTIP_LOCALE` in place. That distinction has two consequences now written down: main.lua's file-scope `local L = _G.TACOTIP_LOCALE` stays valid across a locale switch, and — because it is a copy, not a metatable — a key added to a locale file *after* a switch has already run will not retroactively update the merged table.

### Inspect

- **FIX — the "walk out of range and it errors over and over" report** (Classic Era; the same code path covers all five clients, which is why it was chased rather than patched locally). Target a player, walk out of range, and the addon kept re-asking the server for that player until you untargeted them. Four independent causes, each individually sufficient to keep the noise going:
  1. **The library measured distance with an API that does not exist on any supported client.** `inspectDistance()` read `_G.UnitDistance`, which appears in the generated API documentation of **none** of `classic_era`, `classic_anniversary`, `classic_titan`, `forever` or `live` (verified in the wow-ui-source checkout; the documented function is `UnitDistanceSquared(unit) -> distance, checkedDistance`). The helper therefore returned `nil` forever, which made `exceedsLearnedRange()` permanently false and `lib.inspectRangeLimit` permanently empty — **the runtime range-discovery described in the entry below was unreachable code**, and everything it was meant to prevent still happened, just 10 seconds later instead of immediately. `UnitDistanceSquared` is now read first, `UnitDistance` kept as a fallback, its `checkedDistance` flag honoured (a `false` there means the number is not trustworthy and is treated as absent, not as "very close"), and comparisons done on **squares** — the learned limit is the squared distance the client refused at, so `sqrt`-then-compare would round and could accept a unit the client just rejected.
  2. **The rejection memory was a timer, not a state.** `isInspectCoolingDown()` released a refused unit after `INSPECT_REJECT_COOLDOWN` (10s) whether or not it had come back. A target that stayed out of range therefore cost one server error every 10 seconds, forever — the "over and over" in the report. A range refusal now also sets `lib.inspectOutOfRange[guid]`, which is **not** cleared by the clock: it is lifted only when the live distance signal says the unit is reachable again (measurably closer than it was at the refusal, *and* `CheckInteractDistance` agreeing). Walking back in range still inspects on the very next tick, so there is no lasting penalty for having been far away. Only a rejection whose message says *range* sets this — "Cannot Inspect", dead, ghosted or shielded are different problems and keep the plain 10s cooldown.
  3. **Blizzard's own range gate was not being used.** All five branches of `Blizzard_InspectUI` gate this exact call with `if (CanInspect(unit, true)) then NotifyInspect(unit) end` — vanilla, TBC, wrath, camelot and mainline are line-for-line identical — and the second argument is the range flag. `requestInspect()` now calls `CanInspect(unit, true)` and refuses before the request when it answers false. It is applied **at the single point `NotifyInspect` is actually called** rather than inside `lib:CanInspect`, because the harness pins `lib:CanInspect`'s mainline "either signal is enough" contract on all five clients and tightening that method would break real coverage. The gate is strictly additional: a client that ignores the second argument is unaffected, because passing it can only make the decision stricter, never looser.
     > ⚠️ **This item is WRONG and is superseded below, in the same release.** The second argument is `showError`, not a range flag — passing it makes the engine *display* a message, so this item made the very popup it was written to prevent, and `CanInspect` never tested distance. It is not corrected in place here so the wrong turn stays readable in the history rather than being quietly edited away. See *"`CanInspect`'s second argument is `showError`, not a range gate"* below for the evidence, the reversal, and the three tests that had to be inverted because they asserted this item's contract.
  4. **The hot paths now refuse far units before doing any work.** `isCloseEnoughToAsk()` (~28 yards, matching the range class of interaction index 1) short-circuits the inspect queue tick (target, queue, party, up to 40 raid members) and the proximity scan, so a far-away target costs one `UnitDistanceSquared` call instead of the whole `CanInspect` chain — the tick runs twice a second, and a selected out-of-range target sits in it until it is untargeted. An unmeasurable unit returns "near", so this can only ever remove work; it can never approve a request `lib:CanInspect` would have refused.
- **Telemetry** gained `scanSkippedDistance` on the pre-filter path, alongside the existing refusal / learned-range counters, so "is it still asking?" is answerable from `/tacotip diag`.

### `CanInspect`'s second argument is `showError`, not a range gate — WRONG TURN, and not yet proven to be the cause

- **The wrong turn, recorded because the code that made it is still in the tree above and in the comment that justified it.** Item 3 under *Inspect* adds `CanInspect(unit, true)` to `requestInspect()` on the belief — stated in the old comment as settled fact — that the second argument is a range flag. It is not. Its documented meaning is *"Flag — If true, the function will display an error message ('You can't inspect that unit') if you cannot inspect the specified unit. **This function doesn't check whether you're close enough to the unit to inspect it; use `CheckInteractDistance` for that.**"* That is two independent statements in one entry, and they invert the change: passing `true` makes the **engine display an error**, and `CanInspect` never tested distance in the first place. So the call site added to suppress an "out of range" popup was itself a source of one — when the gate refused, the popup had already been raised, and the code then went on to read that refusal as distance evidence, which the same documentation says it is not.
- **Where the meaning comes from, stated precisely because the first draft of this entry got it wrong.** The `showError` meaning is documented in **two external API references** — [warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/API_CanInspect) and [the WowWiki archive](https://wowwiki-archive.fandom.com/wiki/API_CanInspect) — in identical wording. It is **not** in the local FrameXML mirror: the generated API documentation lists `CanInspect` with a **single** argument on every branch and says nothing about a second, so it cannot be cited as the source. What the mirror *does* supply is weaker, structural corroboration: Blizzard's own call sites use **two different forms for two different purposes** — `Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins.lua` calls the **one**-argument form (`CanInspect(contextData.unit)`) to decide whether to enable a popup button, while `Blizzard_InspectUI/*/Blizzard_InspectUI.lua` calls the **two**-argument form (`CanInspect(unit, true)`) from `InspectFrame_Show`. A range flag would have one form and be passed everywhere; two forms differing exactly on the "tell the player" axis is `showError`. `InspectFrame_Show` is reached only from explicit user action (`/inspect`, right-click → Inspect), where a message is the intended outcome. A library asking on the player's behalf, in response to a cursor sweep, must not request one. That structure is what makes `showError` the better reading; it is not what establishes it, and this entry should not pretend otherwise.
- **What the old reasoning actually rested on.** The comment read the generated docs' single-argument `CanInspect(unit)` listing as evidence, and concluded *"the published Classic Era CanInspect signature takes the unit only … so the range flag above cannot be the whole gate there"*. That is not a deduction. The docs list one argument while Blizzard's own code passes two, so the listing is an arity gap in the `FunctionParameters` block, not evidence the flag is absent. A grep of the local FrameXML mirror showed Blizzard *calling* the two-argument form, and a call site proves a name is used — it says nothing about what an argument means. The meaning had to come from the API entry, and reading it invalidates the change. Per `AGENTS.md`: *do not infer an API surface from a loose grep*; this one was inferred from a grep and shipped.
- **What changed.** `requestInspect()` now calls `CanInspect(unit)` — the unit token alone. `CanInspect` remains the unit-validity check it actually is (`lib:CanInspect` already used the one-argument form and needed no change). The distance gate on this family is `CheckInteractDistance(unit, 1)` — index 1 is the inspect interaction range — which is applied at the single point `NotifyInspect` is called and again in `lib:CanInspect`. The old comment block, which asserted the opposite in five places, is replaced with the reasoning above.
- **NOT CONFIRMED to be the cause of the player's popup.** This removes a call that was demonstrably asking the engine to display a message; it does not establish that the popup a player reported came from this call. Attribution is still open, and the counters cannot answer it: `notifies` / `rejected` / `lastError` are cumulative since `/reload`, so a player who loads and stands away from everyone reports them all as zero — which reads identically whether no inspect was attempted or whether one was attempted and something else raised the message. Those two have opposite fixes, so a bounded capture is added to separate them (below) and the diag print is to be written once the numbers come back.
- **Three of this suite's own tests asserted the wrong contract and had to be inverted**, which is the same failure one release later and one layer down:
  1. `<client> range: CanInspect(unit,true) false blocks the request` asserted that a `showError` refusal **suppresses** the request. It now asserts the opposite and is **stronger**: when the engine would refuse-and-display, the request must still go out, because the library must never ask the question that displays anything. Its mock was also corrected — it was `function(unit, dist) if (dist ~= nil) then return rangeAllowed end return true end`, branching on arity, which is a mock of the wrong contract rather than of the API.
  2. `<client> range: back in range, the unit is inspected again` moved its unit from 3yd to **2yd**. Step 3 no longer blocks the request, so it now issues a real one, and a real refusal at 3yd teaches the learned ceiling 3. Asserting recovery at 3yd would have been asserting that the out-of-range memory never engages.
  3. The event-path mock `CanInspect = function(u, rangeFlag) if (rangeFlag ~= nil) then return not far end return true end` has a now-dead second branch. Left in place; it is harmless and keeping it avoids churn, but it is dead.
- **Every new assertion is revert-to-fail proven**, on all five clients. The stub is arity-sensitive (`select("#", ...)` recorded per call), which no earlier `CanInspect` mock in this file was — they are all `function() return true end`, which answers identically to one argument and to two. That is precisely why the two-argument call shipped with a green suite.
  1. *Re-introducing `CanInspect(unit, true)`* → `CanInspect is called with EXACTLY one argument` fails on all five clients (`calls=3 maxArity=2`) **and** `CanInspect's showError refusal does NOT block the request` fails on all five (`requests=0`). The second is the corrected pre-existing test biting for the same reason, which is the point of keeping it.
  2. *Disabling `installNotifyCapture`* → `a notify entry is recorded` fails on all five (`entries=0`).
  3. *Disabling `installUIErrorFilter`* → five assertions fail on all five clients: the filter is not installed (`event=nil`), the return-nothing check has no filter to call (`n=-1`), no error entry (`type=nil msg=nil`), the ring buffer is not bounded by the 60 driven messages (`entries=1`), and the filter is not removable (`removed=nil`).
  - `luacheck` stayed clean. The new block initially introduced two warnings (`clock` shadowing the preceding inspect block, and a `filters` table mutated but never read). The local is renamed and the dead table dropped; `LibForeverInspector.lua` is at 0 warnings and `detect_test.lua` is back to its one pre-existing `table.unpack` warning.

### Temporary attribution capture — REMOVED in the same unreleased release

> ⚠️ **The scaffolding described in this section no longer exists in the code, and it is kept here only as the record of what was tried.** The origin is **not** settled — see *Classic Era: the out-of-range message* below for exactly what the mirror does and does not show — so `lib.errorLog`, the `NotifyInspect` wrapper, the `ChatFrame_AddMessageEventFilter` install, the `UIErrorsFrame` capture frame, `lib.inspectLastNotified*` and the `/tacotip diag` attribution section were all deleted. The reason it never answered the question on its own is worth keeping: it could only *observe* the popup. The one hook it installed that could have suppressed anything was a `hooksecurefunc`, which by construction cannot change a call — which is why the operator saw "nothing changes" while the counters climbed.

- **`lib.errorLog`** — a 50-entry ring buffer of plain tables, overwritten oldest-out-first, so it cannot grow without bound across a long session. Two entry kinds:
  - `kind = "notify"` — `_G.NotifyInspect` was actually invoked, recording the unit token, its GUID, `GetTime()`, the measured distance from the existing `inspectDistance()`, and the live answers of `CheckInteractDistance(unit, 1)` and `CanInspect(unit)` (one argument, deliberately). Captured by installing a transparent pass-through wrapper over `_G.NotifyInspect` at library load, so it records invocations from **every** caller and not only this library's own. The original is kept on `lib.originalNotifyInspect`.
  - `kind = "error"` — a `UI_ERROR_MESSAGE` filter fired, recording the `messageType`, the string resolved through `GetGameMessageInfo` when it exists, and `GetTime()`.
- **The filter returns nothing.** A `ChatFrame_AddMessageEventFilter` that returned `false` would suppress the message — which destroys the evidence it was installed to collect, and would look like a fix.
- **Accessors:** `lib:GetErrorLog()` (oldest-first; returns a copy once the ring has wrapped, so a caller printing it cannot reorder the live buffer), `lib:ClearErrorLog()`, and `lib:RemoveErrorFilter()` to detach the filter in a live session.
- **`/tacotip diag` now prints it** — a `-- inspect error attribution (temporary) --` section showing the last 15 entries, one per line, with a clock delta relative to the previous entry so "did an error follow a request?" is answerable at a glance. Read-only and guarded on both `CI.GetErrorLog` existing and the call itself being `pcall`'d. A `notify` line prints its unit token, measured distance, `interactDistance` and `canInspect`; an `error` line prints its `messageType` and the message resolved through `GetGameMessageInfo`. The reading that answers the open question is a `notify` with `distance` in the 20–28yd band while `interactDistance` is `true` — that proves the `NEARBY_ASK_YARDS` pre-filter sits below the server's real refusal point and can be raised.
- **This scaffolding is temporary and is named as such in both the code and the diag output.** It exists to attribute a popup that is *not yet attributed*; it is not a feature and should be removed once the origin is settled.
- **Guarded to the same standard as everything else on this path:** both installs are `type(...) == "function"` checked and `pcall`'d, because neither `NotifyInspect` nor `ChatFrame_AddMessageEventFilter` is guaranteed to exist, and an unguarded raise at file scope takes the whole library down — the failure `TT.LOAD_STAGE` exists to name. Entry construction is inside one `pcall` each, so a hostile return from a distance API cannot take the inspect call down with it.

### "Out of Range" is a real engine error, throttled on Retail and deliberately NOT throttled on the Classic clients

- **`LE_GAME_ERR_OUT_OF_RANGE` is a genuine engine error constant**, delivered on `UI_ERROR_MESSAGE` and resolved through `GetGameMessageInfo` for the sound. The red-text-plus-sound popup is that path. ⚠️ **The rest of this bullet was wrong; it is kept here and corrected in full under *Classic Era: the out-of-range message, its mechanism, and the fix* below.** It read: *"It is a **server** response: `LE_GAME_ERR_*` is a C-side enum an addon cannot fabricate, so the popup is proof that something sent a request the server refused — which is why the fix is about *not sending the request*, not about suppressing the message."* A C-side enum being unfabricatable does **not** make it server-driven: the client's own C code raises these too. Which of the two inspect calls produces it on Classic Era is still **ASSUMED**, not proven — see the corrected section below — but gating only the *request* demonstrably changed nothing, which is what five releases of failed fixes looked like from the operator's side.

- **The per-client asymmetry that explains "it only happens on Classic Era":**

  | branch | `Blizzard_UIErrorsFrame/…/UIErrorsFrame.lua` | throttled? |
  | :--- | :--- | :--- |
  | `classic_era` | line 90 | **no** — `--[LE_GAME_ERR_OUT_OF_RANGE] = true,` |
  | `classic_anniversary` | line 90 | **no** — same, commented |
  | `classic_titan` | line 90 | **no** — same, commented |
  | `live` (Retail) | line 92 | **yes** — live entry |

  On all three Classic clients the throttle entry is **commented out**, so every occurrence fires a full popup with no de-duplication. On Retail it is active and repeats collapse. Same server behaviour, different noise — so "it works on Retail" is **not** evidence the code path differs. This is the concrete reason the report is Classic-only; it is not a different inspect rule.

- **`pcall` never suppressed this class of popup.** `UI_ERROR_MESSAGE` travels into `UIErrorsFrame`, a different frame from the call stack, so wrapping `NotifyInspect` cannot stop it. Blizzard's own suppression is an **event registration** (`Blizzard_ChatFrameBase/Shared/SlashCommands.lua` unregisters and re-registers `UI_ERROR_MESSAGE`), not an error handler. Any earlier wording in this file that credits `pcall`, or a per-unit cooldown, with stopping *the error* is overstating it: those reduce request **volume**, which is a real and separate win, not popup suppression.

- **No inspect-specific `LE_GAME_ERR_*` exists in FrameXML** — the enumerable names are all spell / resource / ability errors. Do **not** read that as proof none exists: only constants FrameXML references appear in a grep, and this enum is C-side. Absence in the mirror is not evidence of absence, and repeating that mistake in the other direction would be its own kind of wrong.

### Classic Era: the out-of-range message — what is known, what is not, and what changed

**Read this section as evidence-labelled, not as a claim that the popup's origin is proven.** Four independent mirror-only audits were run against this change before it was trusted; what follows is the corrected record, including the parts the earlier draft of this section asserted without evidence.

**What the mirror shows (all quotes branch-qualified; the three classic branches are byte-identical for these files).**

- **The sink.** `Blizzard_UIErrorsFrame/Classic/UIErrorsFrame.xml:3` declares the global frame `UIErrorsFrame` with `mixin="UIErrorsMixin"`, loaded on all three classic branches by `Blizzard_UIErrorsFrame_Classic.toc`. `Classic/UIErrorsFrame.lua:140` displays a UI error with `self:AddMessage(message, r, g, b, 1.0, messageType)` — the id is the last argument, formally `messageID` (`SimpleMessageFrameAPIDocumentation.lua:9-24`) — and `:142-146` resolves it with `GetGameMessageInfo(messageType)` and plays `C_Sound.PlayVocalErrorSound(voiceID)` or `PlaySound(soundKitID)`. The same file's other two `AddMessage` calls pass only five arguments (`:14` SYSMSG, `:154` external/system), which is what makes the two paths distinguishable.
- **The name convention.** `GetGameMessageInfo` returns `errorName` (cstring, non-nilable), `soundKitID`, `voiceID` (`GameErrorDocumentation.lua:10-29`), and Blizzard's own code proves the first return is a *global-string name*: `Blizzard_Channels/VoiceUtils.lua:82-84` does `local stringId = GetGameMessageInfo(gameError); … _G[stringId]`.
- **Blizzard's own inspect procedure, on every branch: `CanInspect(unit, true)` then `NotifyInspect(unit)`, with no range check anywhere** (`Blizzard_InspectUI/Vanilla/…:3-10` and `TBC/…:8-17` on the classic branches; `Camelot/…:41-49`; `Mainline/…:8-17`). `CanInspect` is documented with a single argument on all five branches; the second argument's meaning is not documented anywhere in the mirror. `CheckInteractDistance` is called at exactly one site per branch (`UnitPopupSharedUtils.lua:194`), only for buttons that declare a distance, and never with a literal index — the values in use are `0,1,2,3,4,5`, where **index 1 is the achievement-comparison button** (`Wrath/UnitPopupButtons.lua:265-266`, `Standard/…:5-7`), not an inspect range. The inspect button inherits `nil` and is exempt.
- **No inspect yardage exists in the mirror at all.** The only yardage constant in FrameXML is `DISTANCE_THRESHOLD_SQUARED = 250*250` for compact unit frames; `CheckInteractDistance` is documented with names and types only. The one distance pattern Blizzard itself uses is `local distance, checkedDistance = UnitDistanceSquared(unit); if checkedDistance then … end` (`CompactUnitFrame.lua:1069-1074`) — the shape this library already had.

**What the repo shows.** The pre-port library this project replaced gated distance first and asked the query second (`OLD/Libs/LibClassicInspector/LibClassicInspector.lua:3422-3423`), and armed its suppression on the one-argument query form (`:3329-3337`), swallowing `ERR_UNIT_NOT_FOUND` / `ERR_INVALID_INSPECT_TARGET` / `ERR_OUT_OF_RANGE` and `PlayVocalErrorSoundID(10)` (`:3339-3365`). It also did **not** auto-inspect on `PLAYER_TARGET_CHANGED` or `UPDATE_MOUSEOVER_UNIT`; those triggers are new in the port.

**What is NOT known — and this is why the fix is built the way it is.**

- **No producer for an inspect refusal appears anywhere in the mirror.** Nothing in any Lua on any branch says that a refused `CanInspect` or a refused `NotifyInspect` raises `UI_ERROR_MESSAGE`; the mirror shows the sink, not who writes to it. The earlier draft of this section asserted the query as the cause; that remains **ASSUMED**, not verified.
- **Whether the refusal is delivered synchronously inside the call or by event dispatch afterwards is also not in the mirror.** The evidence leans to event dispatch — `UIErrorsFrame` consumes `UI_ERROR_MESSAGE` through `OnEvent`, and Blizzard's own suppression of these messages is event-level (`Blizzard_ChatFrameBase/Shared/SlashCommands.lua:1305-1310` unregisters the event), which is only coherent if the event is the path — but it is not proven for this message.
- **The three `ERR_*` globals appear nowhere in the mirror, and no GlobalStrings file exists on any branch.** Any design that matched on `_G.ERR_*` or required `_G[name] == message` would therefore be relying on something unverifiable. The guard does not: it matches the `errorName` that `GetGameMessageInfo` returns.

**The fix, as it now stands.**

1. **Order, on Classic Era, in both paths.** `lib:CanInspect` and `requestInspectImpl` now read the distance signal before the query, so a unit the cheap gate rejects is never asked about. This restores the pre-port order on that family. The other four clients keep the order they shipped with.
2. **A window-based probe guard (Classic Era only).** Every engine call to the inspect surface goes through one of three probes, each of which arms a short attribution window (0.5s) when it returns; an outstanding request keeps its own window. The sink — a `LibDetours` detour on `UIErrorsFrame:AddMessage` and on the sound APIs — swallows an inspect refusal that arrives **either** synchronously inside our call **or** by event dispatch inside a window, so the fix does not depend on the unanswered sync-vs-async question. It never swallows a message that lacks a `messageID` (a SYSMSG), never swallows while `InspectFrame` is shown (the player's own `/inspect`), and treats "this client resolved no name" as attributable *because the window is only open around our own call*.
3. **Classification before learning.** Only `ERR_OUT_OF_RANGE` tightens the learned ceiling and marks the unit out of range. The other two names — and any unresolved name — get the per-unit cooldown and teach **nothing**; passing the unit's distance there would have set a ceiling at wherever the unit happened to stand, so a non-range refusal at 5yd would have blocked every unit at 5yd and beyond for the rest of the session.
4. **The comments that the mirror contradicts are corrected**, including the two worst: "index 1 is used by NO button on any branch" (it is the achievement button's gate on Wrath and Retail) and "`CheckInteractDistance(unit, 1)` is what Blizzard's own unit-popup buttons and its inspect flow consult" (the popup consults it only for buttons that declare a distance; the inspect flow consults `CanInspect` alone). The "~28 yard" figure and the claim that `NotifyInspect` answers as a Lua error raised inside the call are also gone — neither is in the mirror.

**Per client — one changes, and the other four change in exactly one respect.**

| client | project constant | guard installed | gate order | behaviour change |
| :--- | :--- | :--- | :--- | :--- |
| Classic Era | `WOW_PROJECT_CLASSIC` (2) | yes | distance-first | the refusal is swallowed, recorded, and (if it is a range refusal) learned from |
| TBC Anniversary | `WOW_PROJECT_BURNING_CRUSADE_CLASSIC` (5) | no | query-first (unchanged) | none beyond raise-safety |
| WotLK Titanforge | `WOW_PROJECT_WRATH_CLASSIC` (11) | no | query-first (unchanged) | none beyond raise-safety |
| WoW Forever | `WOW_PROJECT_MAINLINE` (1), interface 16000–19999 | no | either-signal (unchanged) | none beyond raise-safety |
| Retail | `WOW_PROJECT_MAINLINE` (1), interface ≥ 20000 | no | either-signal (unchanged) | none beyond raise-safety |

**"None beyond raise-safety" is precise, and the earlier draft's "none" was not.** Every engine call on this path is now wrapped in a `pcall` by the probe helpers, so a call that *raises* reads as "no answer" instead of aborting the handler it ran inside. Same calls, same arguments, same order, same accept/reject rule on those four clients — but a raising client is handled differently, and that difference is real.

**Verification.** `bash Tests/harness/run_all.sh` — read the counts from its output. `detect_test` runs under lua5.1, lua5.4 and luajit. The guard's tests drive a mock client that refuses the way the report describes and, critically, emit the message **after** the call has returned (the async shape the mirror suggests), plus: the refusal is swallowed and recorded; a non-range refusal is swallowed but teaches no range; the ceiling still tightens for a range refusal; only the sound the client actually plays is armed, and a message carrying both ids arms only the voice; an unrelated sound and an unrelated error still play and display; the install retries when `UIErrorsFrame` appears late; the player's own inspect message displays while the frame is up; and a message this client cannot name is still swallowed inside the window. **Six mutations, each reverted:** window not armed → the async assertion fails; non-range refusals allowed to teach → the classification assertion fails; both sound latches armed → the both-ids assertion fails; install retry removed → the retry assertion fails; the `InspectFrame` guard removed → the player assertion fails; requiring a name → the unnamed assertion fails.

### Performance / range thresholds

- **Client-family range thresholds:** Classic Era uses `20` yards for out-of-range recheck and nearby-ask cutoff; larger-variant clients use `40` yards.
- ⚠️ **Those two numbers do not match the range they were introduced to match, and the mismatch was documented as if it did.** The `NEARBY_ASK_YARDS` comment claimed it "matches the ~28 yard inspect range"; `20 ≠ 28` and `40 ≠ 28`, so neither branch did. What it actually is: a conservative pre-filter, **stricter** than the `CheckInteractDistance(unit, 1)` gate it protects on Classic and looser on the others. The Classic strictness has a real cost — a player at 20–28yd is inspectable and will **not** be inspected, because the pre-filter refuses before `lib:CanInspect` is consulted. That is a missed-inspect cost, not an error cost: it cannot produce an out-of-range popup, only absent data. **The value is not changed in this release**; it should be set from observed client behaviour, and the client now measures itself: every refused probe tightens `lib.inspectRangeLimit[family]`, which `/tacotip diag` prints as `learned max range`. That number — not an assumption — is what this pre-filter should be set from next: raised where the client allows more, never lowered below the learned limit.
- **`INSPECT_INTERACT_DISTANCE_INDEX = 1` is an inference, not a verification**, and the comment claiming otherwise has been corrected. Read off the real call sites the enum is 0 = guild/team ops, 2 = trade, 3 = duel, 4 = follow, 5 = pet-battle duel, with the base mixin and the inspect button both returning `nil` (which is why `UnitPopupSharedUtil.IsEnabled` skips the distance check for inspect entirely). Index 1 is used by **no** button on **any** branch, so "1 = inspect" is by elimination. Reasonable, externally corroborated, and still unproven — the runtime value is what `CheckInteractDistance` actually returns.
- **The `UnitDistance` fallback in `inspectDistance` is unreachable on all five clients.** That name appears in the generated API documentation of none of `classic_era`, `classic_anniversary`, `classic_titan`, `forever`, `live`; only `UnitDistanceSquared` does. Every apparent hit for the plain form is a substring of `UnitDistanceSquared` or `UnitDistanceCheckUpdate`. Retained defensively only; do not reason about behaviour as though it can execute.
- **GearScore item-data collects:** `RequestLoadItemDataByID` calls are now globally throttled to once per item ID per `2.0s`, preventing repeated item-data collect spam during rapid tooltip refreshes.

### Inspect engine — what 0.8.3 actually delivered

These are the product fixes, not test corrections. (They were misfiled under a "green for the wrong reason" heading for a while; the split is cosmetic and the content is unchanged.)

- **The request is wrapped in `pcall`.** ⚠️ **This bullet originally said "This is the fix that ends the popup". That was wrong.** `pcall` never saw this class of popup — `UI_ERROR_MESSAGE` travels into `UIErrorsFrame`, a different frame from the call stack — and the branch it guards never ran on the client that reported the symptom, because the refusal is not a Lua error there. The wrapper is kept because a raise from `NotifyInspect` must never abort the inspect path, and because it is now where the request is attributed to its unit; it is not what silences anything.
- **A refused unit is remembered for 10s.** One rejection is enough evidence. Previously a single mouse sweep issued one request per player *per mouse move*, which is exactly how the report reads: "every Time you drive with mouse over Players".
- **The refusal teaches the client its real range.** The tightest distance the client has refused becomes this client's ceiling and is never exceeded again. This is deliberately *runtime discovery* rather than a hardcoded radius: the API docs on disk (Classic Era 1.15.9) document `CanInspect` as a bool that says nothing about distance, and `NotifyInspect` documents no error behaviour at all — so there is no documented way to ask "is this unit in inspect range". Reporting showed two users disagreeing on the trigger distance (5 metres vs 40 yards), which is consistent with a gate that does not mean what it was assumed to mean.
- **Removed the range-bypassing hysteresis added earlier in this release.** It let a recently-inspected unit through a *failed* distance check — so a player who walked out of range was still requested, and raised the exact error it was meant to prevent. Boundary flicker now costs a skipped inspect instead of an error popup. The test that covered it asserted the wrong contract and is now inverted.
- **Nameplate fallback.** The proximity scan falls back to `mouseover` / `target` / `focus` when no nameplate resolves to a player, so the feature still works with friendly nameplates off (the default, and the case where the nameplate pass alone does nothing). It is keyed on *no plate resolved*, not on *nothing was enqueued* — a plate that resolved but was cached or out of range means nameplates are working, and falling through on top of that would add a server request to every tick.
- **Proximity world scan:** `LibForeverInspector` enumerates visible nameplates on a throttled ticker, distance-gates each unit via `CheckInteractDistance` (per-family rule), and enqueues in-range players so GearScore is collected without hovering each player. Budget + backoff guard hitching; disabled in combat. Per-plate fault isolation prevents a single bad nameplate from aborting the tick.
- **Range robustness:** centralized `INSPECT_INTERACT_DISTANCE_INDEX`; 3-second watchdog releases stalled inspect slots so the queue cannot deadlock.
- **Cache timestamps now come from `GetTime()` (uptime), not `time()` (wall clock).** `time` was used as a bare global and was only ever supplied by the test harness, never by production code. Uptime is monotonic, so an NTP correction or timezone change can no longer make the 300s freshness window read as expired or not-yet-valid, and it resets exactly when the in-memory cache does. The clock read is guarded, because it sits on the inspect pipeline: an unguarded raise in `isCacheFresh` or in `cacheUnitData` would abort `INSPECT_READY` *before* the callbacks fire — a tooltip that silently never populates, with nothing logged anywhere.
- **Telemetry:** `GetInspectStats()` (notify / ready / timeout / refusals recorded / probe errors suppressed / error speech suppressed / error sound suppressed / learned max range / scan-enqueued / scan-via-fallback / scan-skipped) plus `SetScanEnabled()`, surfaced in `/tacotip diag`. The refusal counters are how a player reports whether they are still hitting this: a rising count while sweeping means the client enforces a tighter range than the gate APIs advertise. `lastError` is labelled **last inspect-call error** because it is only set when the engine *call* raises — it is not the refusal, and the old label read as "no refusals" while `probe errors suppressed` climbed beside it.

### Classic Era was misclassified — and fixing that broke the event path it was protecting

- **`isClassic` never matched the real Classic Era client.** It required `clientBuildMajor == 1`, but Classic Era's `GetBuildInfo()` puts `nil` in slot 4 and the build number in slot 7, so `clientBuildMajor` resolved to `6`. Classic Era was therefore routed into the **mainline** "either signal is enough" `CanInspect` branch, which is the one policy that lets an out-of-range unit reach `NotifyInspect`. This is the mechanical reason the reported popup was Classic-only. Fixed by identifying Classic Era from `WOW_PROJECT_ID` alone — the signal that is actually distinct per Classic client (`LibForeverInspector.lua:140`).
- **The event paths bypassed the ask range.** `PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`, `UNIT_INVENTORY_CHANGED` and the tooltip-show path in `main.lua` now all pass through `isCloseEnoughToAsk`, so they cannot reach `NotifyInspect` around the per-client ask gate.
- **`inspectOutOfRange` no longer lifts on "still inside 20yd".** It stores the distance at refusal time and lifts only when the unit has measurably moved **closer** than it was at the refusal — or was unmeasurable and became measurable — while still lifting instantly when `CheckInteractDistance` flips false→true. The old rule lifted a refused unit sitting at 15yd immediately, so it re-asked and re-errored once per cooldown: the reported spam.
- **⚠️ And that edit broke the event path it was protecting.** `isCloseEnoughToAsk` was referenced from the `OnEvent` handler while being declared further down the file. A Lua local is only in scope **from its declaration onward**, so every player target and every player hover raised `attempt to call global 'isCloseEnoughToAsk' (a nil value)` — red text at the top of the screen, on exactly the two triggers in the report — and the handler aborted before it could inspect anything. It is now forward-declared at `:3714` and assigned at `:4419`. This is the release's second wrong turn and it is recorded here rather than edited away, because a fix that introduces a louder bug than the one it removes is worth reading twice.
- **`NotifyInspect` re-checks `CheckInteractDistance(unit, 1)` for the Classic family at the single point it is actually called.** That call, *not* `CanInspect`, is the range gate on those clients. (The earlier reasoning for also adding a second `CanInspect` argument was itself wrong — see the `showError` section above.)
- **The dead fixed-yardage recheck constant is removed.** It referenced the same never-learned ceiling the `UnitDistance` bug had already made unreachable.
- **`detect_test` now fires the real `PLAYER_TARGET_CHANGED` / `UPDATE_MOUSEOVER_UNIT` handler.** The suite had always *claimed* to drive these paths and never did — which is how a nil-global raise on every player hover shipped green.
- **`/tacotip diag` no longer raises a false alarm on the Classic family.** The unknown-client check flagged anything that was "neither Retail nor WoW Forever", which is true *by design* for Classic Era, TBC Anniversary and Titanforge — so a perfectly healthy Classic Era client opened a red **PROBLEMS** section. It now flags only `CI:IsUnknown()`, a family that resolved to nothing. `load_test` asserts the false alarm stays gone, revert-to-fail proven.

### Portrait lifecycle — the Classic destroy/hide/re-anchor

- **The portrait was hidden, re-anchored, and never restored on the Classic family.** `onTooltipSetUnit` resolves its unit in three steps: `tooltip:GetUnit()`, then `resolveTooltipUnit`, then — only if both fail — `resolveUnitTokenFromGUID(data.guid)`. That third step is the safety net for exactly the case where `GetUnit()` fails. It is **structurally unreachable on Classic**, because the `OnTooltipSetUnit` script hook is registered as `function(tooltip, ...) handleTooltipSetUnit(tooltip) end` and drops its varargs, so `data` is `nil` on every Classic render. Retail and WoW Forever get a real `data` from `TooltipDataProcessor.AddTooltipPostCall` and never hit the branch at all.
- **Consequences, all Classic-only:** `incomingGUID` was always `nil`, so `keepModel` was always `false`; that made the unresolved branch hide the portrait *and* reset `portraitSide` / `portraitAnchored` (the re-anchor) *every* render; and the branch then `return`ed, skipping `ApplyTooltipAppearance`, which holds the only `portrait:Show()` in the file. **Nothing re-showed it.** Worst case a portrait that stayed gone for the rest of that tooltip show.
- **The fix passes `keepModel = not changeUnproven`** (`main.lua:1586-1597`), where `changeUnproven` means *there is no guid, or it matches what is already rendered* — i.e. nothing has been shown to have changed. On Classic that is now always true, so the hide and the anchor-epoch reset are both skipped entirely. A guid that is present **and different** is a real unit change and still tears down correctly. A guarded `portrait:Show()` restore sits behind it as a belt-and-braces for a portrait hidden by some other route.
- **Classic-specificity is proven, not asserted.** Removing the fix turns the new assertion *an unresolvable render does NOT leave the 3D portrait hidden* red on **Classic Era, TBC Anniversary and Titanforge only** — Forever and Retail stay green, because they take the guid-compare keep path and never reach the defect.
- **`Hide()` had no counter that could see it, and the two tests named for this bug were therefore blind to it.** `TT.ev.portraitHide` sits *inside* `if (not retainModel)`, so it counts **teardowns, not `Hide()` calls**. Lifting `Hide()` out of its guard — exactly the shape of this bug — left both pre-existing tests green on all five clients. That gap is now closed by `TT.ev.portraitModelHidden`, incremented on **every** hide, and the reproduction is recorded in the revert-to-fail table below.
- **`/tacotip diag` counters were relabelled to match what they count.** `portrait hide` counted teardowns and said otherwise; it is now `portrait teardowns (hide + ClearModel)`, with a separate `portrait Hide() calls (on clear)` and `portrait destroys (ClearModel)`. The trailing guidance — "portrait destroy should be ~1 for a character and 0 for a re-hover of the same one" — was wrong for anything but the first unit after a `/reload`, and now says so.
- **13 new assertions, running on all five clients through each client's real delivery path** (Classic script hook / modern post-call), covering: a same-unit re-render does not hide the portrait, a real recycle (`OnTooltipCleared` / `OnHide`) does, and the unresolved render leaves it visible. One precondition was written, found to **pass for the wrong reason** (non-wide `tip_style` rewrites lines via `SetText` instead of appending, so a resolved render also adds zero lines), and corrected in the *test* rather than the code — with the reason left in the comment.
- **⚠️ Still outstanding, on every client:** `getTooltipState(tooltip).currentUnitGUID` is **never cleared**. The guid-change teardown therefore fires on the first render of any unit after a `/reload` regardless of who it is, and again on every A→B→A sequence. On Retail that means re-hovering a character already seen this session still destroys and rebuilds the mesh. Diagnosable from the new counters; **not fixed in this release.**

### Harness corrections — the range gate and `CanInspect`

- **A test asserted the old broken contract and had to be inverted.** `a refused player is asked exactly once while sweeping` expected `mouseover` (at 40yd) to be requested **once** and refused. It was only ever true because the library never measured distance, so a player 40 yards away — outside inspect range — was asked anyway. With distance actually measured the correct assertion is **zero** requests for a unit outside inspect range, which is stronger than "one request and a refusal". The neighbouring `after the cooldown, a unit beyond the learned limit is still refused` was inverted the same way (`mouseoverAfter == 1` → `== 0`), and its "both refusals happened — 40yd and 6yd" comment corrected: only one refusal can happen now, because only one unit is ever asked.
- **Three revert-to-fail probes, each of which initially passed for the wrong reason** — which is the entire reason the probes exist:
  1. *The `CanInspect(unit, true)` probe passed with the gate deleted*, because the test's mock returned `false` for **both** `CanInspect(unit)` and `CanInspect(unit, true)`, and `lib:CanInspect`'s pre-existing `CanInspect(unit)` call was already rejecting it. The mock now returns `true` without the flag and only `rangeAllowed` with it — the real Classic-era contract — and deleting the gate now turns `CanInspect(unit,true) false blocks the request` red on all five clients.
  2. *The pre-filter probe passed with `UnitDistanceSquared` unreadable*, because the out-of-range scenario was simultaneously protected by the learned-range limit, so removing either defence alone changed nothing observable. The tests are now split by what can save them: the distance-measurable block exercises the pre-filter and the range flag, and a separate **no-distance block** (no `UnitDistance` and no `UnitDistanceSquared` at all — what every client actually shipped before this fix) exercises the state-based memory alone. Deleting the state memory in that block reproduces the reported bug exactly: **60 requests against the same out-of-range target over 600 seconds**.
  3. *The in-range test asserted two requests for two entry points*, which failed once the request throttle worked as intended. The hover render and the proximity scan run inside the same inspect window, so the second is deliberately coalesced; the assertion now expects the single request that is the real contract.
- **New coverage, all five clients, both entry points** (the tooltip hook that calls `DoInspect`, and the proximity scan fallback that owns `target` in `SCAN_FALLBACK_UNITS`): in-range target is inspected exactly once; out-of-range hover makes no request; out-of-range scan makes no request; a clock 600 seconds past every cooldown does not revive the request; `CanInspect(unit, true)` false blocks the request; back in range, the unit is inspected again. Plus the no-distance block above, and the recovery case asserted *outside* `INSPECT_REJECT_COOLDOWN` — asserting inside it would be asserting that a cooldown does not work.
- **One fault-isolation guard that is NOT revert-proven, recorded as such.** A distance API raising under comparison is documented as a *concern* rather than a demonstrated failure: on `forever` and `live`, `UnitDistanceSquared` is marked `SecretArguments` only — its returns are plain numbers — while `UnitInRange` on those two branches *is* `SecretReturns`. One client build is all it takes for that to change, so both measurement helpers run their comparisons inside their `pcall` and report "unmeasurable" (which the pre-filter treats as *near*). The test pinning it passes with the fault isolation removed, because `type(dist) ~= "number"` short-circuits before any comparison on a hostile value — so it documents intended behaviour, it does not prove the guard is needed. Listed because a revert-proven claim it could not make is the same class of lie the rest of this file exists to stop.
- **One real defect found by the tests rather than by reading:** the `CanInspect(unit, true)` gate originally called `noteInspectRejected(unit, yards)` on refusal, which tightened the learned-range ceiling to wherever the unit happened to be standing. Wrong twice over — the gate says nothing about distance, and the side effect then blocked a unit that was plainly *close* from ever being inspected. It now records the rejection with no distance attached, so the ceiling is only ever taught by a real refusal.
- **`luacheck` stayed clean.** The two new blocks initially introduced 7 shadowing warnings (`clock`, `requested`, `thrown`, `ci` shadowing the surrounding inspect block) while the file was previously at 0; the new locals are renamed, and the totals before and after this change are identical at 129 warnings / 0 errors in 43 files, all pre-existing.

### Tests that were green for the wrong reason — inspect pipeline

Six in total. Two from the earlier inspect work, four from the "Not in Range" work (listed above as wrong turns 1, 2 and 4).

- The `GetTime`-absent check originally passed because `isCacheFresh` short-circuits on a nil cache entry before ever reaching the clock, and `GetLastCacheTime` returns the *stored* stamp without reading a clock at all. It now drives the real `INSPECT_READY` handler, which forces the read.
- That handler was being invoked as `handler("INSPECT_READY", guid)`, but a frame script's signature is `function(self, event, ...)`. The event name landed in the `self` slot, the whole branch was skipped, and the test was green because **nothing ran at all**.

### Tests that were green for the wrong reason — out-of-range work

Four more, from the "walk out of range" work: the three revert-to-fail probes listed above, plus a first draft of the out-of-range test that counted requests from **every** fallback unit rather than `target`. `SCAN_FALLBACK_UNITS` contains `mouseover` and `focus` too, each of which is legitimately asked once before its own mark is set, so the aggregate assertion was measuring something no one claimed. It passes only when the counter is narrowed to the unit actually under test.

### Harness corrections — delivery, events and the scan

- **`xpcall` varargs shim.** WoW's Lua accepts extra arguments on `xpcall`; stock 5.1 accepts exactly two. Blizzard's own FrameXML relies on this (`xpcall(handlerInfo.handler, CallErrorHandler, self, button, cursorX, cursorY)` on classic_era) and so does the bundled `CallbackHandler-1.0` v7 `Dispatch`, which passes the event name and payload through it. Under stock `lua5.1` every handler received **zero** arguments, so any assertion on callback arguments would have failed for a reason that does not exist in game. The harness now reproduces the client's behaviour.
- **`next` / `xpcall` were missing from the mocked environment.** `run()` wipes the entire `_G` and restores a fixed list that never included them, so `CallbackHandler` captured `local next = nil` at load and **every `callbacks:Fire()` in the suite raised inside `Dispatch`**. No test ever fired a callback, so nothing noticed. This is the first test that does, and it asserts the real `INVENTORY_READY` → `(guid, true, unit)` contract end-to-end.
- **New coverage, all five clients:** scan enqueues an in-range player; skips a fresh cache entry; respects the one-per-tick budget; survives a plate whose unit query raises (and counts it); rejects out-of-range with the *correct per-family* policy (Classic = `CanInspect` true + distance false, mainline = both false); is blocked in combat; and obeys `SetScanEnabled(false)`. Plus the classic range gate (cold reject / recency-is-not-an-exemption / stale entry), ticker registration, watchdog release, the `GetTime`-absent path, and the full rejected-inspect path (escape / count / per-unit single ask / learned ceiling / cooldown expiry / fallback with no nameplates).
- **Roster auto-scan regression guard.** The pre-existing party/raid inspection was already running on the queue ticker before the nameplate scan existed, and the nameplate ticker was *added alongside* it rather than in front of it. Nothing asserted that, which is exactly how a refactor of the pending/watchdog block could have deleted the roster arm silently. It is now asserted on all five clients **with `GetNamePlates` forced absent**, and deleting the roster arm turns it red.
- **Four wrong turns in the "Not in Range" tests, all recorded because each one hid the very bug being fixed.** These are the failures that made a green suite mean nothing, and every fix below was re-verified by reverting it and watching the suite turn red:
  1. **The first version of the escape test could never fail.** It drove the scan with a nameplate present, and the plate walk wraps every plate body in its own `pcall` for fault isolation — so the refusal was swallowed by that guard and the assertion passed with the fix removed. The unprotected path is the fallback; the test now drives that, with `GetNamePlates` returning nothing.
  2. **The first mutation was malformed.** `local ok, err = _G.NotifyInspect, unit` *assigns* rather than calls, so nothing was invoked and the suite stayed green for a reason unrelated to the product.
  3. **Removing the rejection guard did not bite** — because it is enforced at three independent points (`CanInspect`, `requestInspect`, `scanCandidate`), defence in depth. It only turned red once all three were disabled, at which point the request count went from 2 to 9. The same thing happened to the fallback, which has two call sites, and to the hysteresis test, which asserted the behaviour that caused the bug.
  4. **Two assertions were wrong about correct behaviour**, not the reverse: the scan legitimately tries a second distinct candidate after the first is refused, and the learned ceiling legitimately tightens from 40 to 6 once a closer unit is also refused. Both were corrected to assert the real contract rather than the convenient one.
- **Every new assertion was revert-to-fail proven** — twelve mutations, each turned the suite red and was then restored: scan budget, per-plate fault isolation, watchdog release, scan-ticker registration, wall-clock-vs-uptime stamps, the `GetTime` guard, and the roster arm; then, for the "Not in Range" work, the `pcall` around `NotifyInspect`, the per-unit rejection blacklist (all three of its call sites — see wrong turn 3), the learned-range ceiling, the nameplate fallback (both of its call sites), and finally the **hysteresis removal itself**, which is proven by re-introducing the bypass and watching `classic range: recency does NOT exempt a unit that walked out of range` turn red.

### Efficiency and robustness pass — what two audits found that the suite could not

Two read-only audits were run over the whole pipeline before this release was trusted: one tracing every thread between `LibForeverInspector` and the rest of the repo, one on the scan pipeline itself (per-client support, redundant work, wasted calls, state growth). Both were mirror-only for Blizzard claims. What they found, and what changed:

- **The tick walked a cached raid through the entire gate chain.** `inspectQueueTick` checked `UnitExists → isCloseEnoughToAsk → lib:CanInspect` for all 40 raid members *before* asking whether their data was already fresh — so a 40-man raid where everyone was cached cost ~40 distance probes plus ~80 classic-family probes **per 0.5s tick**, roughly 880 engine calls a second, to discover nothing needed doing. Freshness now comes first in all three priorities (target, queue, roster). Measured: `can=0 dist=0 distSq=0` for a cached 40-man raid, against `can=40 dist=40 distSq=40` when the order is reverted.
- **The tooltip was rebuilt twice for every completed inspect.** The library fires `INVENTORY_READY` and `TALENTS_READY` back to back from one `cacheUnitData`, and `main.lua` handled both identically with `GameTooltip:SetUnit` — two full renders (gate chain, text path, and `GetScore` walking 18 item slots) for identical data. The second of an immediate pair is now dropped, keyed on GUID with a short window so a genuine later update still rebuilds.
- **`DoInspect` ran the whole gate chain on every settled render.** It is the addon's hottest path — the tooltip handler calls it on every unit render — and for a unit whose data is already fresh the answer is known from memory. The freshness lookup now comes first.
- **The watchdog's documented 3s window never ran.** A second, earlier release branch (`now > nextInspectTime + 0.8`) always fired first in real time, because the ticker runs every 0.5s — so the branch that increments `timeouts` was unreachable outside a loading screen, `/tacotip diag` under-reported stalled inspects, and a unit that never answered was re-requested at nearly twice the intended rate, forever, while it stayed targeted. One window now, named `INSPECT_PENDING_TIMEOUT`, and it is counted.
- **`INSPECT_READY` released the pending slot for *any* GUID.** A late answer to an earlier request therefore dropped a request that was still in flight: the second unit's own answer could no longer be resolved (a queued or nameplate unit is neither target nor mouseover), so its data was discarded and requested again. The slot is now released only by its own answer — or by a unit that is gone, or a GUID-less event.
- **An uninspected player was shown a specialization anyway.** `GetSpecialization` returned `1` for an uncached unit, which means "the first spec of its class" — so every player not yet inspected read "Arms [0/0/0]" on the classic family or "Arms" on the modern pair until `INSPECT_READY` re-rendered. It returns nil now, as `GetLocalizedSpecName` beside it already did; the callers already gate on nil.
- **The unresolved-unit portrait branch had both halves of its contract inverted.** An *unproven* change (no GUID — every Classic render — or the same GUID) was hidden, re-anchored and re-shown: a `Hide()`+`Show()` on a 3D model frame on every render, for a portrait that had not changed. A *proven different* GUID — the case the comment above the call says must not leave the stale mesh up — passed `keepModel = true`, which means "do nothing at all", so the previous character's face stayed visible while the tooltip described someone else. Now: unproven is a complete no-op, proven-different is a full teardown, and neither re-shows.
- **Dead state removed.** `lib.inspectSuccessTime` was written on every successful inspect and read by nothing in production (only by two test lines); its comment still described a hysteresis that had been deliberately deleted. Gone, along with the two assertions that seeded it — they passed whether or not any hysteresis existed, because the gate never read the field.
- **Diag truthfulness.** The sound-kit half of the guard's work had no counter at all, so a client whose refusals are sound-only showed `probe errors suppressed` climbing with `error speech suppressed` at 0 and nothing to explain it — `error sound suppressed` now exists. `lastError` is labelled "last inspect-call error" because it is set only when the engine *call* raises, never by a refusal delivered as a UI error. And `noteSuppressedRefusal`'s unused `message` parameter is gone.
- **The hover contract, asserted on all five clients.** `tooltip_test`'s "hovering a player NEVER auto-inspects" assertion was **green for the wrong reason**: the mock creates every frame shown, nothing hides `InspectFrame`, and `lib:CanInspect` refuses while the inspect frame is up — so the library issued zero requests for the whole run and the check could not tell "hover never asks" from "the library never asks at all". It would have passed with the entire request path deleted, and it only ran on the two pipeline clients. It now asserts the real contract — hovering **does** inspect, the request is for the hovered unit, and a burst of five renders costs at most one request — on every client, through that client's own delivery. The mock also gained a controllable clock, because with no `GetTime` at all the library reads 0 for every timestamp and its pacing gate can never open twice in one run.
- **The orphan-GUID portrait assertion asserted the wrong contract too.** It drove a proven-different GUID through the unresolved branch and asserted the portrait stayed *shown* — pinning the stale-mesh bug. It now asserts both contracts where each applies: hidden for a proven change, untouched (and not even `Hide()`d) when nothing is proven.
- **Stale comments corrected** in the library (`GetModernSpecializationIcon`'s "the other one is a stub" — it is a full implementation; a line-number reference that had drifted), in the harness (the `CanInspect(unit, TRUE)` claim that contradicted the corrected block in the same file), and in `README.md` (the "raises from inside the call" mechanism, the deleted attribution section, the 28-yard figure, the either-signal range rule, and an `INSPECT_DELAY` of 0.8 that the code sets to 0.4).

**Verification.** `bash Tests/harness/run_all.sh` — 54/54. `TacoTip_Extras/Tests/harness/run_all.sh` — 42/42. `detect_test` passes under lua5.1, lua5.4 and luajit. Every new assertion was mutation-tested — the fix reverted, the assertion red, the fix restored: raid walk gates-first (`can=40 dist=40 distSq=40`); the early watchdog branch restored (never released, `timeouts=0`); the pending slot cleared unconditionally (`ready 0 -> 0`); the tooltip coalesce removed (`SetUnit calls=2`); `GetSpecialization` inventing spec 1 (`spec=1`); the old portrait shape (`shown=true` for a proven change, `Hide() calls=1` for an unproven one); the hover path disabled (3 red on Classic, 5 on the modern pair); pacing removed (`NotifyInspect calls=5` across five renders).

**Deliberately not done in this release**, each recorded in `bench/OPEN-ITEMS.md` with its evidence: memoizing `GetScore` per `(guid, cache time)`; event-driven discovery (`NAME_PLATE_UNIT_ADDED`) instead of the 2s enumeration; bounding `lib.cache`; and wiring `SetScanEnabled` to an options toggle.

### Still outstanding

Read this before trusting any "fixed" claim above.

- **The popup's origin is still NOT attributed — the earlier claim that it is was withdrawn.** What is verified: the sink (`UIErrorsFrame` consuming `UI_ERROR_MESSAGE` and speaking it), Blizzard's own inspect procedure on every branch (`CanInspect(unit, true)` → `NotifyInspect(unit)`, no range check), and the repo's pre-port library gating distance *first* and suppressing the one-argument query's refusal. What is **not** shown anywhere in the mirror: which call produces the refusal, and whether it is delivered synchronously or by event dispatch. The fix therefore covers both candidates rather than naming one — a short attribution window around the addon's own probes, matching the `errorName` `GetGameMessageInfo` returns. **The fix itself is offline-verified only**: the harness reproduces the refusal-and-display behaviour on all five clients, every new assertion was reverted to confirm it fails, and nobody has yet watched it run in a live client. That in-game pass is the one thing this section still owes.
- **`NEARBY_ASK_YARDS` (20 / 40) is still not set from measurement.** The mirror defines **no inspect yardage at all** — `CheckInteractDistance` is documented with names and types only, and the only yardage constant anywhere in FrameXML is the compact-unit-frame 250-yard threshold — so these are deliberately conservative pre-filters, and the number to replace them with is the one the client measures itself: `/tacotip diag` prints `learned max range`, the tightest distance this client has refused at.
- **`INSPECT_INTERACT_DISTANCE_INDEX = 1` is an inference inherited from the pre-port library**, not a verification, and is labelled as such in the code. Index 1 is the **achievement-comparison** button's gate on Wrath and Retail; on Classic Era's loaded unit-popup file no button returns 1 at all; Blizzard's own inspect button declares no distance and is exempt from the gate entirely.
- **The `load_test` mock is still wrong** — it mocks Classic as having no `NineSlice`, which FrameXML contradicts. **The suite therefore cannot catch a border regression on Classic Era**, and "54/54" does not mean the border works there.
- **`currentUnitGUID` is never cleared.** A→B→A therefore tears the portrait down twice, which is by design (two different characters must not share a mesh) but costs a model reload each way; the first render after a `/reload` has no previous guid, so there is nothing to destroy there. Whether the reload is visible is unmeasured.
- **`GetScore` is recomputed from scratch on every render** — ~20 item tables and ~40 `GetItemInfo` calls for data already in memory. Memoizing per `(guid, cache time, stale)` is the largest remaining per-render saving and was deliberately deferred out of this release because it touches the score path. Evidence and the proposed key are in `bench/OPEN-ITEMS.md`.
- **Discovery still enumerates nameplates every 2s** instead of listening for `NAME_PLATE_UNIT_ADDED`, which exists on all five clients. Deferred as a behaviour change, not a defect.
- **`lib.cache` has no eviction.** It grows with every unique GUID inspected and is only cleared by `/reload`. Bounded in practice by session length; recorded rather than capped.
- **`SetScanEnabled` has no UI.** The proximity scan runs unconditionally and cannot be turned off from the options panel — there is no checkbox wired to the setter.
- **None of the portrait work has been confirmed in a live client.** The code is right and the Classic-only defect is revert-to-fail proven, but nobody has watched it run.
- ~~**The error-capture scaffolding is still in.**~~ **Removed in this release**, together with the `hooksecurefunc` capture added while diagnosing: `lib.errorLog`, the `NotifyInspect` wrapper, the `ChatFrame_AddMessageEventFilter` install, the `UIErrorsFrame` capture frame, `lib.inspectLastNotified*` and the `/tacotip diag` attribution section are all gone. What replaces them permanently is two counters — `suppressed` and `suppressedVoice` — beside the existing `learnedRange`, printed by `/tacotip diag`.

### Documentation corrections

Several files in this repository asserted things about the code that were false, and false prose here has shipped wrong fixes four times in this release. The claims below were each checked against the code rather than accepted.

- **`AGENTS.md` carried four false portrait claims**, each corrected with the line that disproves it: the modern overlay still duplicating the inline icon (it is cleared — `main.lua:1906`, `:1992`); `hasDualSpec` claiming dual spec on single-spec modern clients (it is a family test, false on modern by construction); portrait alpha slaved to the tooltip's (the portrait is `SetAlpha(1)`; the only `GetAlpha()` left is inside a comment); and the portrait re-anchored every render (the anchor is gated and runs once per anchor epoch).
- **`AGENTS.md` also recommended the reverted `CanInspect(unit, true)` "range gate" as the fix** — the very call this release backs out. Corrected, and cross-referenced to the `showError` section.
- **`LibForeverInspector`'s `INSPECT_INTERACT_DISTANCE_INDEX` comment claimed "Verified on every supported branch."** It was not. The real enum, read off Blizzard's own call sites, is 0 = guild/team ops, 2 = trade, 3 = duel, 4 = follow, 5 = pet-battle duel, with the base mixin and the inspect button both returning `nil` — index 1 is used by no button on any branch.
- **`NEARBY_ASK_YARDS` was documented as "matching the ~28 yard inspect range" while being 20 or 40.** Neither branch matched. The comment now states the real relationship, the cost of the Classic strictness, and a `TODO(measure)` pointing at the error log.
- **The `UnitDistance` fallback in `inspectDistance` is unreachable on all five clients** and is now labelled as defensive-only, so nobody reasons about behaviour as though it can execute.
- **README described `hasDualSpec` as a four-term predicate** it no longer is, and advertised a 5-second boundary hysteresis the code explicitly refuses to have ("boundary flicker now costs a skipped inspect, not an error popup"). Both corrected.

---

## [0.8.2] — 2026-10-13

> Typography, portrait sizing, a portrait-side control, and the inspect
> regression fixes that closed out the 0.8.1 queue behaviour.

### Changed

- **The tooltip name is 2pt larger than body text.** `applyTooltipFonts` applied
  a single size to every line, so line 1 — the player's name on a unit tooltip,
  the item's name on an item tooltip — was flattened to body size and read as
  just another row. Line 1 now renders at `tooltip_font_size + 2`; body lines
  are unchanged, so the relationship holds at any size the user picks. The
  per-line `SetFont` guard is unchanged, so a settled re-render still issues
  **zero** `SetFont` calls.
- **Portrait base is now `66 x 88`** (was `72 x 96`). Still an exact 3:4 ratio,
  and still an exact integer at every slider stop — `33x44`, `66x88`, `99x132`,
  `132x176`. Both base numbers are even on purpose: the slider runs 50–200 in
  steps of 5, so a half-stop and a 1.5-stop are both reachable, and an odd base
  would round and drift off ratio at those stops.

### Added

- **TacoTip is now licensed under the MIT License**, matching TacoTip Extras.
  The full text ships in `LICENSE`. `THIRD_PARTY_NOTICES.md` credits the four
  bundled libraries, which keep their own terms and are explicitly **not**
  covered by TacoTip's MIT grant: LibStub (Public Domain), CallbackHandler-1.0
  (MIT, Icedragon), LibDetours-1.0 (MIT, kebabstorm) and LibForeverInspector
  (MIT, part of this project).
- **`Invert portrait side`** option, default **off**, next to `Show 3D portrait`.
  Pins the portrait to the opposite side of the tooltip for anyone whose
  tooltips anchor somewhere the automatic rule picks wrong.
  - The resolved side is cached per tooltip, so the flag is part of that cache
    key — without it the checkbox would appear dead until the next scale change.
  - Applies to both the 3D `PlayerModel` and the 2D texture, which share one
    anchor path.

### Fixed

- **Inspect regression fixes.** Classic Era / SoD / TBC Anniversary / Titanforge again require `CheckInteractDistance(unit, 1)` in addition to `CanInspect` (CanInspect is range-agnostic there, so 0.8.1 fired `NotifyInspect` at out-of-range players and stalled the queue); Retail/Forever keep the either-signal rule unchanged. `UNIT_INVENTORY_CHANGED` now flags a cache entry `stale` instead of zeroing its timestamp, so GearScore/iLvl no longer vanish from the tooltip while a re-inspect is pending (or if it cannot run). TacoTip Extras' remote-result cache freshness raised from 10s to 300s (the library's refresh window) so Extras rows no longer disappear seconds after appearing.

### Verification

16 new assertions in `tooltip_test.lua`, covering portrait dimensions at all
four slider stops, an exact `4w == 3h` ratio check per stop, the name/body font
split, and invert off → on → off including the immediate re-anchor.

---

## [0.8.1] — 2026-10-12

> Inspection engine performance, proactive pre-caching, and range responsiveness.
> Eliminates latency by pre-caching player data on target and mouseover events,
> speeds up the background queue ticker from 1.5s to 0.5s with instant `INSPECT_READY`
> chained dispatch, prioritizes actively targeted players, and resolves remote
> inspection deadlocks.

### Added

- **Proactive Target Pre-caching (`PLAYER_TARGET_CHANGED`):**
  Targeting any inspectable player instantly triggers inspection in the background. GearScore, average item level, specialization, and talents are cached before hovering their unit frame or opening manual inspect.
- **Eager World Mouseover (`UPDATE_MOUSEOVER_UNIT`):**
  Sweeping over player characters in the 3D world triggers immediate background inspection queries rather than waiting for tooltip rendering passes.
- **Group Roster Inspection Scanning (`GROUP_ROSTER_UPDATE`):**
  Automatically runs inspection passes over party and raid members as group members join or update.
- **Equipment Swap Invalidation (`UNIT_INVENTORY_CHANGED`):**
  When an inspected player swaps items, their cached profile is immediately invalidated and re-inspected.

### Fixed

- **Remote Inspect "Scanning Equipment..." Deadlock:**
  Corrected `LibForeverInspector` callback firing to include `isInspect` (`true`) and `unit` with `INVENTORY_READY` (`lib.callbacks:Fire("INVENTORY_READY", guid, true, unit)`), matching consumer contracts and preventing `TacoTip_Extras` from rejecting the callback.
- **Non-Targeted Inspect Resolution via `InspectFrame.unit`:**
  When players are inspected via right-click contextual menus (guild roster, chat, `/who`, friends list), they are frequently not current target, focus, or mouseover. `lib:PlayerGUIDToUnitToken` now matches `InspectFrame.unit`, ensuring remote inspects resolve their unit token cleanly.
- **Uncached Item ID Resolution on Remote Inspect:**
  Handled remote inspection situations where `GetInventoryItemID` returns `nil` while `GetInventoryItemLink` returns a valid item string link, extracting the item ID directly from the native link to prevent false contradiction failures.
- **Max-Range Inspect Failure & Terrain Dead Zones:**
  `lib:CanInspect(unit)` now succeeds if either `_G.CanInspect(unit)` or `_G.CheckInteractDistance(unit, 1)` confirms inspect eligibility, resolving false-negative rejections caused by tall mounts, elevation changes, or 28-yard border thresholds.
- **Inspection Queue Throttle & Idle Latency:**
  Tightened `INSPECT_DELAY` from 1.5s to 0.8s on modern clients (1.0s on Classic). Replaced the static 1.5s background ticker with a 0.5s ticker, and chained next-queue dispatch immediately upon `INSPECT_READY` arrival, completely eliminating idle delays between sequential player scans.
- **Specialization Lookup & Unused Variable Resolution in `LibForeverInspector`:**
  - Resolved unused `localized` parameter in `lib:GetSpecializationName(class, specIndex, localized)`: queries modern `GetSpecializationInfoForClassID` on Retail/Forever and `lib.spec_table_localized` across localized clients (`deDE`, `esES`, `koKR`, `ruRU`, `zhCN`), falling back gracefully to English defaults.
  - Resolved unused `class` and `specIndex` parameters in `lib:GetSpecializationIcon(class, specIndex)`: dynamically extracts the specialization icon via `GetSpecializationInfoForClassID` on Retail/Forever and via `lib:GetTalentInfoByClass` on Classic.
  - Added `lib:IsAnniversary()` and `lib:IsTitanforge()` convenience aliases.
  - Hardened TBC Anniversary client detection via `clientBuildMajor == 2` (`20506`) alongside Blizzard's native `WOW_PROJECT_BURNING_CRUSADE_CLASSIC` constant.
- **Target Prioritization:**
  The background inspect loop now checks and inspects your actively selected target ahead of queued or group roster background iterations.
- **Pending Inspect Timeout:**
  Reduced the pending inspect timeout from 3.5s (`nextInspectTime + 2.0`) to ~1.6s (`nextInspectTime + 0.8`), recovering gracefully if a target moves out of range or disconnects.

---

## [0.8.0] — 2026-10-11

> GearScore correctness. This release introduces value-level numerical assertions
> across all equipment combinations, client families, and inventory configurations.
> It fixes two-handed weapon weighting, isolates Titan's Grip dual-wielding, hardens
> asynchronous item loading, synchronizes Hunter weapon calculations, and aligns
> quality colour bands.

### Fixed

#### Two-handed weapon math & Titan's Grip dual-wielding

In standard GearScore architecture:

- Standalone two-handed weapons (`INVTYPE_2HWEAPON`) occupy slot 16 with slot 17 empty. Because they fulfill both weapon hand budgets, they possess a `SlotMOD` of `2.0` so that a solo 2H weapon contributes equivalent GearScore (`621`) to a 1H weapon (`310`) plus Shield/Offhand (`310`).
- **Titan's Grip** is the WotLK Fury Warrior talent allowing players to equip 2-handed weapons in one hand alongside another weapon or shield in the offhand.
- Only when an offhand item is equipped alongside a 2H weapon (`mainHandLink and offHandLink`) does dual-wielding occur. In this case, `TitanGrip = 0.5` scales each 2H weapon down to 1.0x so dual 2H wielders total `310 + 310 = 620` weapon GearScore, preserving exact parity.
- Standalone 2H wielders (Ret Paladins, Arms Warriors, Casters with staves, Hunters) retain their full 2.0x weight (`1241` total with head + legs).

#### Asynchronous item loading resilience & nil safety

- Guarded `GetItemInfo` against nil parameters and unhandled multi-returns.
- Hardened `scoreFromItemInfo` to ensure uncached items cleanly return zeroed scalar scores (`0, 0, 0.1, 0.1, 0.1, 0`) while triggering `C_Item.RequestLoadItemDataByID` without arithmetic errors.

#### Hunter weapon scaling parity

- Unified Hunter melee weapon (`0.3164x` for mainhand and offhand) and ranged weapon (`5.3224x` for bows, crossbows, guns, thrown) multipliers across character aggregate scoring (`TT_GS:GetScore`) and tooltip item queries (`TT_GS:GetItemHunterScore`).

#### Item colour band no longer described the score shown

In `scoreFromItemValues` the colour band was computed from the **slot-mod-free**
base, with a hardcoded `* 1` standing in for `SlotMOD`:

```lua
local Red, Green, Blue = TT_GS:GetQuality((floor(((ItemLevel - Table[ItemRarity].A) / Table[ItemRarity].B) * 1 * Scale)) * 11.25)
GearScore = floor(((ItemLevel - Table[ItemRarity].A) / Table[ItemRarity].B) * GS_ItemTypes[ItemEquipLoc].SlotMOD * Scale * QualityScale)
```

The number printed to the user includes `SlotMOD`; the colour does not. Two
items of identical item level and rarity therefore wore the same colour while
displaying different scores:

| Item (ilvl 200) | Score shown | Band before |
| :--- | ---: | :--- |
| head (`SlotMOD` 1.0) | 310 | Artifact |
| 2H (`SlotMOD` 2.0) | 621 | **Common** — a 621 GS weapon painted as junk |
| ranged (`SlotMOD` 0.3164) | 43 | Superior |

Upstream GearScore 3.1.20 decouples the band the same way, using `12.25` on the
same slot-mod-free base, so the decoupling is **also inherited**. The
`12.25 -> 11.25` constant change, however, is **ours**.

The band is now applied to the computed `GearScore` through a named constant,
`ITEM_BAND_SCALE = 11.25`, so the colour is a pure function of the number
printed beside it. The ~11x rescale is deliberately **kept**: applied to a raw
score, every small item would flatten into the "Trash" band.

### Which items change tooltip colour

**This is the only user-visible colour change in 0.8.0.** Every item whose
`SlotMOD` is below 1.0 shifts band, because those are the items whose displayed
score was most decoupled from their colour. They now colour like the slot they
occupy rather than like a head:

| Slots | `SlotMOD` |
| :--- | ---: |
| ranged, thrown, ranged-right, relic | 0.3164 |
| trinket, neck, finger, wrist, cloak | 0.5625 |
| shoulder, waist, feet, hands | 0.7500 |

`SlotMOD` 1.0 items (head, chest, legs, 1H weapons, shield) keep their existing
band, and the 2H at 2.0 moves up from the far too low "Common" to its true band.

Character **totals** are unaffected: `main.lua` passes `TT_GS:GetQuality(total)`
unrescaled, and that stays. Item scores and character totals are different
domains — the bands are sized for a total — and the two are deliberately **not**
unified.

### Tests

`Tests/harness/gearscore_test.lua` is new and is the first harness in the project
to assert a GearScore **value**. It drives the real `gearscore.lua` against a
mocked inventory and asserts:

- per-item score literals derived by hand from the formula (`310`, `621`, `98`, …);
- the Titan Grip half-weight, and an exhaustive enumeration of **reachable**
  weapon states;
- item colour-band consistency across every slot at several item levels and
  rarities, including the ones that land on a clamp;
- the low-slot guard — a ranged item must wear *its own* score's band, never a
  head's;
- two known full sets of known items producing known totals (3624 for 1H+shield,
  3314 for 2H-no-offhand), the first such assertions in the suite.

Every fix was reverted to confirm the test **fails**, then restored:

- reverting the Titan Grip fix → **6 assertions fail** (`1241` vs `930`, delta
  `621` instead of `310`, SET B `3625` vs `3314`);
- reverting the colour-band fix → **2 assertions fail** (a ranged item comes back
  wearing the head's `0.92/0.10/0.10` while its own score's band is
  `0.12/0.81/0.04`).

The one-handed set stays green under both reverts — it is the control proving
the Titan Grip fix does not disturb a legitimate 1H loadout.

### Wrong turns

- **Reading the Titan Grip guard was not enough.** It reads as a perfectly
  reasonable sanity check — "only halve the main hand if there is also an
  offhand". It took enumerating all 49 realistic inventory combinations to
  prove `TitanGrip` was always `1.0`. The dead assignment is invisible to the
  eye and obvious to a table.
- **A mock bug presented as a product bug.** Every `GetScore` assertion first
  returned `0` while every `GetItemScore` assertion passed. The product was
  fine; the harness mock was not: `function CI:GetInventoryItemMixin(_, guid, slot)`
  declares `self` *implicitly* in a colon definition, so the extra `_` shifted
  every argument one place left and `slot` was always `nil`. It cost real time
  and pointed squarely at the wrong file. The same lesson as the seven green
  lies already recorded: **never accept a green test you have not seen fail**,
  and when everything returns zero, suspect the mock before the product.
- **The first enumeration asserted a state WoW cannot produce.** `2H + offhand`
  is impossible, and asserting it froze upstream behaviour that only the
  fictional state can reach (`gearscore.lua` applies `TitanGrip` to the offhand
  too, so that state scored 1085 against an expected 1240). The same mistake
  made the first "known full set" literal wrong: it contained a 2H *and* a
  shield and scored 3469, i.e. `3624.5 - 155`, the shield counted at half.
  Neither number was pasted in — both were re-derived by hand from the formula.

---

## [0.7.9] — 2026-10-10

> Portrait and border correctness. **Verified in a live client 2026-10-10** on
> Classic Era, TBC Anniversary and WotLK Titanforge. Retail and WoW Forever are
> under active test; see *Known limitations* for what is still open on them.

### Fixed (2026-10-10 re-verification pass)

- **Right-click inspect stripped all gear from the paperdoll on Retail and WoW Forever.**
  `LibForeverInspector.lua` was calling `ClearInspectPlayer()` inside its `INSPECT_READY`
  handler immediately after caching the inventory links. Because `ClearInspectPlayer()`
  purges the inspected unit from the WoW client engine, Blizzard's native
  `InspectPaperDollItemSlotButton_Update` found `GetInventoryItemTexture` returning nil
  for all 18 equipment slots, resetting all buttons to their empty background texture.
  Removed the premature `ClearInspectPlayer()` call from `INSPECT_READY` (Blizzard only calls
  it on `InspectFrame_OnHide`), added `InspectFrame.unit` fallback matching in
  `LibForeverInspector` for non-targeted party/raid inspects, and ensured `ADDON_LOADED`
  registers inspect hooks and `InspectGuildFrame_Update` protection when `Blizzard_InspectUI` loads.

- **IDE Lua Diagnostics `redundant-parameter` warning in `LibForeverInspector.lua`.**
  `lib:GetInventoryItemMixin` called `C_Item.GetInventoryItemLink("player", slot)` when `C_Item`
  was present. In standard Blizzard FrameXML (`PaperDollFrame.lua` and `InspectPaperDollFrame.lua`),
  the engine exposes and uses the global `GetInventoryItemLink("player", slot)` across all
  client versions (Classic Era through modern Retail). EmmyLua / WoW API IDE stubs do not define
  a 2-argument signature on `C_Item`, raising a `redundant-parameter` diagnostic error.
  Standardized to direct global `GetInventoryItemLink("player", slot)` without warnings or overrides.

- **Localization audit & formatting token parity across all 11 locales.**
  Audited all 11 locale files (`deDE`, `enUS`, `esES`, `esMX`, `frFR`, `itIT`, `koKR`, `ptBR`,
  `ruRU`, `zhCN`, `zhTW`), verifying 100% key completeness (261/261 keys per locale) and
  exact `%s`/`%d` format specifier parity with zero syntax errors or format mismatches.

- **The 3D portrait blinked continuously on every unit-frame hover.** The 0.7.9
  fix below removes the per-render strobe but does not remove the cause. When
  `tooltipUnit` fails to resolve, `onTooltipSetUnit` called
  `clearTooltipVisuals(tooltip)` with **no `keepModel` argument**, so it
  defaulted to false and destroyed the PlayerModel on every such render. And the
  `data.guid` fallback immediately above only ever tries **`mouseover`** and
  **`target`** — so hovering a *unit frame*, which passes that frame's own unit
  (`player`, `target`) rather than the mouseover, missed both and failed to
  resolve. On Retail and WoW Forever the post-call runs before the client's own
  `Show()`, which is when those reads are least reliable, so it failed on
  nearly every frame-hover render. Live counters read **`portrait hide: 69`
  against `unit renders: 70`**.

  The tooltip still *looked* right throughout, because that path does not clear
  the already-rendered lines: only the portrait was obviously wrong.

  Fixed by comparing guids rather than guessing a unit token from one — the
  portrait survives when the incoming guid matches the unit already rendered,
  and still tears down when it differs or is absent. `OnTooltipCleared` /
  `OnHide` remain the real recycle boundary and are unaffected.

- **Stationary hover on PlayerFrame / TargetFrame constantly destroyed and reset tooltip visuals on Retail.**
  In modern Blizzard FrameXML (`UnitFrame.lua:389` & `GameTooltip.lua:457`), `GameTooltip_OnUpdate`
  runs every 0.2s (`TOOLTIP_UPDATE_TIME`) and calls `owner:UpdateTooltip()` (`UnitFrame_UpdateTooltip`).
  Every 200ms, `UnitFrame_UpdateTooltip` calls `GameTooltip_SetDefaultAnchor` -> `tooltip:SetOwner(parent, "ANCHOR_NONE")`.
  In the C++ client, `SetOwner` resets ownership and hides the tooltip, firing `OnHide`.
  Next, `GameTooltip:SetUnit` calls `TooltipDataHandlerMixin:InternalProcessInfo` -> `self:ClearLines()`,
  firing `OnTooltipCleared`. Finally, Blizzard calls `GameTooltip:Show()`.
  Because TacoTip's `OnHide` and `OnTooltipCleared` hooks treated these transient 200ms internal refreshes
  as genuine tooltip dismissals, they ran `clearTooltipVisuals` 5 times per second: resetting the border
  to default, un-anchoring and hiding the 3D portrait, and hiding `TacoTipPowerBar`.
  Fixed by implementing `isUnitFramePeriodicUpdate(tooltip)`, which checks whether `owner.UpdateTooltip`
  and `owner.unit` match the currently rendered unit GUID. If true, the transient `OnHide` and
  `OnTooltipCleared` skips visual destruction, preserving the 3D model, power bar, and border overlay rock-solid
  with zero flicker. When the mouse genuinely leaves (`UnitFrame_OnLeave` sets `UpdateTooltip = nil`),
  full teardown executes as intended.
  Also corrected `applyTooltipBorderOverlay`'s texture guard from `~= "Interface\\Tooltips\\UI-Tooltip-Border"`
  to non-empty border check, ensuring border alpha and tinting apply correctly to default tooltips.

- **Auto-inspection restored with range, throttle, and cache safeguards.**
  Automatic inspect queries on player mouseover and nearby party/raid members are restored
  so GearScore, iLvl, and talents populate without requiring manual inspect. The previous
  out-of-range "Cannot Inspect" sound/error and render spam are fully resolved:
  - Range check via `CheckInteractDistance(unit, 1)` prevents inspecting targets beyond ~28 yards.
  - 5-minute cache TTL (`CACHE_REFRESH_DELAY`) eliminates redundant inspections for cached players.
  - 1.5s rate-limit throttling and queue ticker prevent server request spam.
  - Active Blizzard `InspectFrame` is respected so manual inspects are never interrupted.

- **A guildless inspected player rendered blank.** Verified on `origin/live`,
  `Blizzard_InspectUI/Mainline/InspectGuildFrame.lua:22`:

  ```lua
  InspectGuildFrame.guildRealmName:SetFormattedText(INSPECT_GUILD_REALM, guildRealmName)
  if (guildFactionName and guildNumMembers) then   -- these two ARE guarded
  ```

  `guildRealmName` is nil for any player with no guild and `SetFormattedText`
  raises on nil, so the frame dies mid-update. **This is a Blizzard defect, not
  ours — vanilla Retail does it too** — but auto-inspecting on hover made it a
  constant occurrence. Wrapped so it cannot kill the frame. Only the modern
  global form is wrapped; the Cata branch guards every value it formats.

- **Another addon adding a tooltip line had that line erased.** This addon
  remembers the line **index** of the guild and level lines it wrote
  (`TacoTipGuildLineIndex = 2`, `TacoTipLevelColorLineIndex = 3`) and blanks
  those indices on the next clear. Any addon that adds a line — Baganator's
  tracked item amount, Details' item level — shifts every index after it, so the
  remembered index then points at *their* line and the blank destroys it.
  Reported as "item amounts break on the second mouseover". Fixed by remembering
  the text written and blanking a line only while it still holds it.

- **The harness could grade a tree other than the one under test.** All eight
  harnesses pinned the literal `/home/sam/TacoTip-Gearscore-TBC/TacoTip_Forever/`.
  Relocating the addon, corrupting every Lua file in the copy and running the
  copy's own harness reported **"50 passed, 1 failed"** — 50 of 51 invocations
  green with every production file a syntax error, because they loaded the
  pristine original at that literal path. Only `textures_test` failed, because it
  was the sole harness deriving its own location. All eight now derive the root
  from `arg[0]` through `Tests/harness/root.lua`, which errors loudly if the root
  has no `textures.lua` in it. The same corrupted copy now reports **5 passed, 46
  failed**.

### Fixed

- **The 3D portrait strobed on Retail and WoW Forever only.** Root cause, read
  out of the client's own FrameXML rather than inferred: `TooltipDataHandler.lua`
  runs `ProcessLines()`, then `tooltipPostCall`, then `ProcessTooltipPostCalls`,
  and only *then* `self:Show()`. Our entire unit post-call handler therefore
  executes against a tooltip that has never been laid out or presented. Classic
  has no such ordering — `OnTooltipSetUnit` is an engine-fired script with
  nothing wrapped around it — which is exactly why this never appeared on any
  Classic client. Two cosmetic defects became the visible bug:
  - The portrait set its alpha from `tooltip:GetAlpha()` on every render, and a
    permanent `OnUpdate` polled the same value every 0.05s. On the modern pair
    that read sampled a frame Blizzard had not shown yet, so the portrait was
    assigned an unusable value and then walked back up by the poll — the drop,
    and the slide back into frame. **The alpha slave and the `OnUpdate` are both
    gone.** The portrait keeps its own alpha of 1.
  - The anchor chose its left/right side from `tooltip:GetRight()` against the
    screen width, then `ClearAllPoints()` and re-anchored on *every* render. Off
    an unlaid-out frame `GetRight()` is 0, so the side-flip decided from garbage
    each time. **The side is now cached** and recomputed only when the portrait
    scale changes or the tooltip is genuinely shown. An unshown frame resolves
    to the correct default side, so the first anchor is still right.

- **28 fabricated texture paths removed from the border and background lists.**
  This is a correction of a mistake shipped in `0.7.9` mid-session, recorded here
  rather than quietly reverted.

  An earlier pass in this same release added `Interface\BackdropTextures\*` paths
  and made `UI-Backdrop-Edge` the modern default, on the claim that the Classic
  family is built around `UI-Tooltip-Border` while Retail and WoW Forever are
  built around the `BackdropTextures` set. **The mechanism was real; the art
  paths were invented.** There is no `BackdropTextures` directory on Retail at
  all.

  Verified against `Gethe/wow-ui-textures`, the art mirror that sits beside
  `wow-ui-source`: the path returns **404 on live**, while `Tooltips/` holds 35
  files there and 23 on `classic`, so the absence is real rather than an
  incomplete mirror. `BackdropTextures` also appears in zero commits across the
  whole `wow-ui-source` history, on all seven branches. Nine fabricated border
  entries and nineteen fabricated background entries have been removed.

  **Why this mattered enough to catch:** a wrong texture path does not raise. It
  renders a missing-texture placeholder, so the defect would have looked broken
  while reporting nothing — the worst failure mode available.

- **Three real Retail tooltip borders added.** Verified present in the `Tooltips/`
  art mirror on live but **absent on classic**: `UI-Tooltip-Border-Azerite`,
  `-Corrupted` and `-Maw`. These are the texture-path equivalents of Blizzard's own
  modern `TooltipAzeriteLayout` / `TooltipCorruptedLayout` / `TooltipMawLayout`
  NineSlice layouts. All three are 256×32, so each now declares its own
- **Expanded verified Blizzard native borders and removed `None`.** Added official FrameXML borders from `Blizzard_SharedXML/Backdrop.lua`:
  `UI-Arena-Border` (edgeSize = 32), `UI-SliderBar-Border` (edgeSize = 8), `UI-Toast-Border` (edgeSize = 12),
  `TextPanel-Border` (edgeSize = 16), and `UI-TutorialFrame-CalloutGlow` (edgeSize = 16). Removed the non-texture placeholder `None`
  from border selections and resolution paths.

- **The default border is now resolved in one place** rather than from a literal
  repeated across three files that had to be kept in step by hand.
  `TT:GetDefaultTooltipBorder()` in `textures.lua` is the single source and
  `GetResolvedTooltipBorder` calls it. The value is
  `Interface\Tooltips\UI-Tooltip-Border`, confirmed present on both the retail
  and classic art mirrors and byte-identical between them (128×16) — one path
  serving all five clients. It is a **fallback**, not a stored preference: a
  player who has chosen a border keeps it on every client.

  It also repairs a defect earlier releases described as a shipped default: the
  configured value `"Tooltip enlarged"` matches **no entry** in
  `TT.builtinTooltipBorders`, so it has always fallen through to this fallback
  rather than naming anything.

- **The default border edge size moves from 14 to 16.** The verified tooltip
  border is 128×16, so it slices cleanly at 16. The edge-file spec requires the
  slice size to be a multiple of 8, and 14 is not — which is what produced a
  slightly ragged edge. `TT:GetResolvedTooltipBorderEdgeSize()` now resolves it,
  preferring a choice's own declared size over the player's global setting. A
  hand-edited fractional saved value is now floored: `SafeSanitizeConfig` range-
  checks `tooltip_border_edge_size` but never rounded it, so a saved `16.5` passed
  both checks and reached `SetBackdrop`, whose edge sizes must be whole pixels.

  > **Verification limits, stated rather than glossed.** The art mirror's `live`
  > branch was last committed 2022-08-20 (9.2.7), while the FrameXML mirror is
  > current. The existence proofs are therefore directly verified as of 9.2.7,
  > with current-day support being that retail addons pushed in September 2026
  > still reference `UI-Tooltip-Border`. **WoW Forever has no art mirror at all**
  > (the mirror carries only `live`/`ptr`/`beta`/`classic`), so its art is
  > inferred from shared code, not observed. Every *other* directory named in the
  > border and background lists — DialogFrame, CharacterFrame, Covenant, and so
  > on — is **also unverified**; only the `Interface\Tooltips\` family above was
  > actually checked. Treat the rest as candidates, not confirmed paths.

- **The portrait side was frozen for the life of the `GameTooltip` frame.** The
  0.7.9 fix above caches the left/right decision in tooltip state and recomputes
  it only when the cache is absent, the scale changed, or the frame is shown and
  not yet anchored — and it latches `portraitAnchored` to true. Those two fields
  were written in exactly one place and read in exactly one place, and *nothing
  ever cleared them*: `clearTooltipVisuals` tore down timers, class colour, border,
  guild and level lines, portrait, spec icon, power bar and padding, and not the
  side cache. So the very first hover decided the side until `/reload`. With
  `anchor_mouse` on, hovering a unit on the far side of the screen left the
  portrait hanging off the wrong edge.

  Fixed by resetting the cache on the tooltip **recycle** boundary. That word is
  load-bearing and the first attempt got it wrong — see *Wrong turns* below.

- **`tooltip_max_width` never applied to item tooltips.** `applyTooltipMaxWidth`
  had exactly one call site, inside `onTooltipSetUnit`. `itemToolTipHook` applied
  the font, the backdrop and the border overlay but not the width cap, so the one
  tooltip type that reliably carries a long line was the one type the option did
  nothing for. The item path now caps too.

- **Per-render change guards.** Five writes happened on every render whose result
  was already on the frame. Each now compares what it last applied and skips an
  unchanged write, mirroring the idiom `applyTooltipMaxWidth` already used for
  the line width cap and the one `SetMinimumWidth` already used for the tooltip's
  minimum width:
  - `applyTooltipFonts` called `SetFont` on all twenty pooled lines every render,
    through `callLabeled` — a widget lookup, a `type()` and a `pcall` per call —
    and on the item path once more per hover. It also runs *after* the `SetText`
    loop, so each call invalidated the text measurement that loop had just
    produced. Now guarded on `line._tacoTipFont` / `_tacoTipFontSize`; a line the
    pool has just handed out carries nil and is picked up on the next render with
    no invalidation hook.
  - `applyTooltipBackdrop` rebuilt a backdrop info table *and* a nested insets
    table on every render, and `SetBackdrop` reassigns the backdrop, re-applies
    both colours and re-tiles the edge texture. The insets table is now a module
    constant, and a signature of exactly what the active branch draws
    (`edgeFile` + `edgeSize`, plus `bgFile` only on the legacy branch that
    actually draws a background) skips the call. `tooltip_border_alpha` is
    deliberately *not* in the signature: it is applied by `SetBackdropBorderColor`
    in `applyTooltipBorderOverlay`, a different call on a different path, so an
    alpha change must not drag a re-tile along with it.
  - The power bar re-asserted both of its anchors every render; the tooltip's
    padding was re-set every render (`SetPadding` re-lays out the tooltip); the
    clamp insets were set with no guard at all, not even a capability check; and
    the wide-style continuation line was re-anchored every wide render. All four
    now compare.
  - `PowerBarColor[power] or {}` allocated a five-field table on every power-bar
    update — on `UNIT_POWER_UPDATE`, `UNIT_MAXPOWER`, `UNIT_DISPLAYPOWER` and
    once per render — and dropped it on the next line. It was the last bare table
    literal in a pipeline otherwise built on pooled buffers. Replaced by a shared
    module-local constant; the fallback colour is unchanged, including the `or 1`
    on blue that makes an unkeyed power type render blue rather than black.

### Wrong turns

Recorded because each of these cost real time and each would have looked like a
passing test.

- **The portrait fix was declared done on a test that could not see the bug.**
  The suite reported "anchored once across 5 re-renders" as green while the
  portrait blinked on every unit-frame hover, because
  `tooltip_test.lua:2256` pins `GT.__shown = true` for the modern block — the one
  value the modern client does *not* have at post-call time. The portrait was
  still destroyed on ~99% of renders; the test simply never drove the render
  that destroys it. Re-measuring in a live client is what caught it.

- **The existing test suite explicitly dismissed the case that broke.** The
  data-gated resolution test asserted *"the realistic case is a hover, where
  `data.guid` is the mouseover"* — so every modern test drove `GetUnit` and
  `TooltipUtil.GetDisplayedUnit` to nil and asserted nothing about the teardown
  that follows. A unit frame passes its *own* unit, not the mouseover. The
  assumption was reasonable and wrong, and it is the reason the path had no
  coverage.

- **`lastInspectGUID` was declared inside the function it was meant to persist
  across.** A dedupe variable declared in `onTooltipSetUnit` is reset to nil on
  every call, so it deduplicated nothing — the change looked right and was
  inert. `luacheck` caught it as *"value assigned to variable is unused"*, which
  is the only reason it was caught before shipping. The dedupe was then made
  moot by removing auto-inspect entirely.

- **A first draft of the inspect guard referenced an undefined global and
  wrapped the wrong function.** It guarded both the modern global and the
  Classic mixin but called the global from the mixin branch. Rewritten to wrap
  only what exists — and only the modern form, since the Cata branch already
  guards every value it formats.

- **A side-by-side simulation of the two anchor implementations produced
  identical numbers for both, which was the tell that it was wrong.** The state
  was being reset per *render* instead of per *hover*, destroying the very cache
  under test. Discarded and rewritten. The portrait diagnosis does not rest on
  that simulation — it rests on `TooltipDataHandler`'s own source, and on live
  counters.

- **A control assertion was written for the Baganator fix and then removed.**
  The companion check — that our *own* line still gets cleared — is not
  observable in the current mock: the line's `__text` reads back as a table for
  every line regardless of how it was set. Shipping it would have been the
  eighth instance of a green assertion that cannot fail for the right reason, so
  it was deleted and the gap documented instead. That half of the fix is verified
  by reading and by in-game test, not by the harness.

- **A revert experiment silently tested the wrong tree.** Because the harnesses
  hardcoded an absolute path, a relocated copy graded the original and reported
  the *same* failures as the fixed run — which read initially as "these
  assertions have no teeth". They did have teeth; the experiment was measuring a
  different checkout. This is the same root cause as the harness fix above, and
  it was found twice before it was understood.

- **A revert script that asserted on a stale copy produced a green revert that
  never reverted anything.** The bite-check for the edge-size memo was run by
  rewriting `options.lua` through a scripted set of substitutions. Three
  consecutive attempts failed on an `AssertionError` *after* some substitutions
  had already been applied in memory, and because the write is the last statement
  the file on disk was untouched — so the "reverted" run reported the same eight
  failures as the fixed run, and for the wrong reason. The first honest signal was
  `luacheck` reporting the memo slots as `never accessed`, which is what a real
  revert looks like. **A revert is only evidence once the static analyser agrees
  the code is gone**, so the check now runs `luacheck` before trusting the
  output.

- **The portrait side cache was first reset unconditionally inside
  `clearTooltipVisuals`, and that put back the bug 0.7.9 had just fixed.**
  `clearTooltipVisuals` is not the recycle boundary it looks like:
  `onTooltipSetUnit` calls it at `:1392` on *every* successful unit render, not
  only on a recycle. So an unconditional reset cleared the latch on every
  re-render as well, and since a GearScore item load re-drives the render many
  times for one character, the portrait went back to re-anchoring per render.
  The existing `portrait is anchored once across 5 re-renders` assertion caught it
  on the modern pair — `anchored 3 times across 5 renders` — which is the fifth
  time in this project that a green suite measured nothing. The reset is now
  keyed on `keepModel`, which the addon already computes for exactly this
  distinction: true means "same character, re-rendered" (a completing item load,
  a border refresh) and is the one case where the layout has not changed; false
  means a genuine recycle or a genuine unit change, and both are a new layout.

- **The mock's `ClearLines` destroyed the line pool, which made FIX 2's guard
  untestable rather than merely untested.** It was modelled as `w.__lines = {}`,
  so every line the addon saw on every render was a brand-new `FontString` with
  nothing remembered. A per-line change guard could then never skip anything — it
  was always looking at a first render — and the mock made "apply it every
  render" look like the only possible behaviour. The real client creates the line
  `FontString`s once and reuses them, which the addon's own comment at
  `main.lua:101` states outright ("the pooled lines are reused across hovers").
  The mock now keeps the pool. This also means a render that stops early now
  leaves its state on the frame, which exposed a self-sustaining failure: clearing
  a tooltip blanks lines 2 and 3 on entry, an early return leaves them blank, and
  the *next* render then trips the "player with no level line" guard at `:1429`
  and stops early too. The new tests therefore re-seed the tooltip when they hand
  it back.

- **Five mock methods the new tests count were `function() end`.** `SetFont`,
  `SetBackdrop`, `SetPadding`, `SetClampRectInsets` and `SetStatusBarColor` all
  discarded their arguments and returned nothing observable, so an addon that
  re-applied the same font forty times a render and one that set it once looked
  identical. This is the same class of defect as the hardcoded `GetAlpha` above,
  and it is why none of the five had a test. All five now count, and the four that
  matter record their arguments as well, so a guard can be shown to have *applied*
  something rather than skipped everything.

- **A fixed KB threshold for the power-bar allocation check passed on two
  interpreters and failed on the third.** Identical code measured 3.44 KB on
  `lua5.1`, 2.19 KB on `lua5.4` and 2.30 KB on `luajit` over 20 updates, and the
  `luajit` figure is mostly one-off JIT compilation rather than per-update cost —
  so the assertion was a coin flip there. Subtracting a hand-written control loop
  fixed most of it but not all: ~0.10 KB per update of interpreter overhead
  survived, because the control does not make the same calls and so is not
  equivalent work.

  What works is measuring the **same closure twice and changing only the power
  token**. Token `0` is a key of the mock's `PowerBarColor`, so the lookup
  succeeds and the old `or {}` never runs; the probe token is not a key, so it
  runs once per update. Every other call is identical, on the same interpreter, in
  the same run, so the difference between the two is the fallback expression and
  nothing else.

  **With the `or {}` restored, that check fails 4/4 on `lua5.1` and 4/4 on
  `lua5.4`, and passes 4/4 on `luajit`.** LuaJIT's JIT removes the table before it
  is allocated — constructed, read three times and dropped inside one basic block,
  so it never escapes — and no assertion can see a defect the interpreter has
  already optimised away. `lua5.1` is what WoW ships, so that is the measurement
  that counts. The check is honest about this rather than silently weak: its
  detail string names the interpreter when the reference allocation is itself
  invisible, and the behavioural half of the pair (an unkeyed power token still
  resolves to the fallback colour) runs everywhere.

- **The `unpack` fix from earlier in this release, and what it cost to find.**
  Recorded in full under *Testing* below.

- **`next()` is nil in the offline harness, and a diagnostic reached for it.**
  A debug print added while diagnosing why the Pawn control assertion would not
  pass used `next(REALG.PawnCommon.Scales)` to echo the registered scale name, and
  took the whole harness down with `attempt to call global 'next' (a nil value)`.
  The same rule that forbids `next()` in addon diagnostics applies to the harness:
  it is a nil in the sandbox, and a diagnostic must never be the thing that fails.
  `rawget` on the known key is the correct accessor here.

### Testing

- **The harness resolved its own root, and until 2026-10-10 it did not.** All
  eight harnesses pinned the literal path `/home/sam/TacoTip-Gearscore-TBC/…`, so
  a relocated copy, worktree, CI runner or second machine graded the *original*
  checkout. The corrupted-copy proof is in *Fixed* above: 50 of 51 invocations
  green with every production file a syntax error, and 5 of 51 after the fix.
  All eight now share `Tests/harness/root.lua`, which derives the root from
  `arg[0]` and raises if that root has no `textures.lua` in it — a bad path must
  fail loudly, never silently grade a neighbour. Re-running the suite from the
  addon directory still resolves to `.` and still passes.

- **Three new assertions, each reverted to confirm it fails before being
  restored.** A frame hover whose unit cannot resolve must not tear the portrait
  down (red at `portrait hide went 10 -> 11` on FOREVER and RETAIL); hovering a
  player must never call `NotifyInspect` (red at *"called 10 time(s) across 10
  renders of 2 different players"*); and a line at a remembered index that is no
  longer ours must not be touched by the clear. The inspect one required
  instrumenting `NotifyInspect` with a counter, because the mock discarded it —
  an addon that inspected every player was indistinguishable from one that
  inspected none.

- **The suite now runs under three interpreters, and the third one found a real
  test defect.** `bash Tests/harness/run_all.sh` defaults to `lua5.1`, which is
  what WoW ships and what the addon targets. It also passes under `lua5.4` and
  under `luajit`; `LUA=<interp>` selects one. The 25 `lua5.4` failures that
  prompted this were one cause: `unpack` is a global in 5.1 and moved to
  `table.unpack` in 5.2, so the bare global is nil on 5.4. Nine call sites across
  five harness files, all of them the `xpcall` trampolines that replay saved
  varargs and the two mock colour getters that return a triple. It is not an
  addon bug — `unpack` appears nowhere in the shipped files. The signature is the
  dangerous part: a nil `unpack` there throws inside the trampoline, `safeCall`
  swallows the error, and the pipeline simply emits no lines, so a dozen
  assertions fail on an empty tooltip instead of naming the cause.

  `luajit` then earned its place by refusing a GC-delta threshold that `lua5.1`
  and `lua5.4` both accepted; that is recorded under *Wrong turns*.

- **The border-thickness slider silently did nothing for three of the borders.**
  `GetResolvedTooltipBorderEdgeSize` returns a choice's own `edgeSize` *before* it
  ever reads `tooltip_border_edge_size`, and the three themed 256×32 borders
  declare 32. The slider stayed enabled and still showed the player's stored
  value, so a drag did nothing and nothing said why. It now disables itself for a
  border that carries its own geometry, and shows the declared size instead of the
  ignored setting.

- **The border-thickness help still claimed a 14px default.** 0.7.9 moved the
  default 14 → 16 (14 is not a multiple of 8, and the default border is 128×16),
  but both the hardcoded fallback in `options.lua` and the shipped enUS string kept
  saying 14px, so the slider tooltip lied to every user. Only the two strings that
  actually state a default needed changing — the other nine locales describe the
  slider without naming one.

- **Pawn made two guaranteed-to-fail calls per item when no scale was
  available.** `pawnLoadedScaleName` returns nil precisely when neither provider
  library has a scale for that class/spec, and that is exactly the state in which
  `GetItemScore` then built a guessed `"MrRobot":CLASSN`, called Pawn, failed, and
  built `"Classic":CLASSN` to call again: ~36 `pcall`ed calls per hover, all
  returning 0. It re-introduced the guessed-name pattern the helper exists to
  eliminate, and re-opened the `VgerCore.Fail` chat-spam path its own comment
  describes. `GetScore` now skips the call when there is no proven scale name.
  Behaviour-identical — both attempts already returned 0, and the tooltip gates on
  `pawnScore > 0`.

### Performance

Three allocation leaks on the tooltip hot path and one in the settings panel, all
of which the zero-allocation rule in `AGENTS.md` already forbids. Costs below are
measured in the offline harness, where the per-hover numbers are exact rather than
inferred.

- **`GetResolvedTooltipBorderEdgeSize` rebuilt and re-sorted the whole border list
  on every mouseover.** Its four sibling resolvers are memoised; this fifth one
  was not. It called `GetTooltipBorderChoices()` inside a `pcall` closure each
  time — allocating a `seen` table, 55 choice tables, 55 `string.format` preview
  strings, then sorting 55 entries. ~70 µs and ~110 allocations per hover, plus
  the closure. It also fired on every widget hover in the settings panel, because
  `showHoverTooltip` drives the real `GameTooltip`. The declared edge size is a
  property of the border *choice*, so it is now memoised against the resolved
  border path. The *config* fallback is deliberately never cached, which is what
  keeps the thickness slider live.

- **Every options interaction rebuilt and re-sorted all four media lists.**
  `panel.Refresh` on the Tooltips page called all four choice builders
  unconditionally; only the resolved *values* were memoised, never the lists.
  ~207 table allocations plus ~191 `string.format` per Refresh, fired by ~16
  different controls — a click or drag-release hitch. The lists are now memoised
  behind their own invalidation point, which meant splitting
  `InvalidateResolvedMediaCache` in two: an options interaction clears only the
  resolved values, while a SharedMedia registration still clears the lists.
  Handing out one shared instance is safe — `dropDown:SetValues` only replaces its
  reference, and `SetValue` and `toggleMediaPicker` only read.

- **One options refresh repositioned the overlays eight times.** The
  Character/Inspect page `Refresh` calls `setOffsetValue` eight times and each
  call ended in `refreshOverlayPositions()`, so one refresh cost 8 × (8
  `RefreshPosition` + a GearScore recompute). `TT:RefreshOptionsUI()` is what
  `CreateMover`'s `OnDragStop` calls, and those movers are parented to
  `PaperDollFrame`/`InspectFrame` — so the `IsShown()` guards passed exactly when
  the paper doll was open. **Releasing an overlay drag ran 8 full inventory walks
  (≈144 `GetItemInfo` calls) and 64 `SetPoint` calls** on the frame the player was
  waiting for. `setOffsetValue` takes a `silent` flag and the bulk refresh
  repositions once.

- **`TT:GetDefaults()` allocated a 60-key table per Tooltips-page refresh**, purely
  to read one field. The defaults are now a file-local `DEFAULTS` table shared by
  `SafeSanitizeConfig` and the Refresh. `GetDefaults()` hands out a **shallow
  copy**, because `resetCfg` assigns its result straight to `TacoTipConfig` and
  then writes `conf_version` into it — a shared table would let a reset mutate the
  defaults themselves. A regression assertion pins that.

- **The media texture lists are being pruned in a separate change**, not here. The
  audit of all 191 border and background entries (31 confirmed, 92 refuted, 68
  unverifiable) and the removal of the remaining fabricated paths land on their own
  so this performance work can be read, reverted and re-measured independently.

### Added

- **`/tt diag` now reports what an error handler structurally cannot.** BugSack
  and BugGrabger only ever see *raised* errors. The failures that cost the most
  time in this project were the opposite kind — no error, a plausible tooltip,
  and a feature quietly absent or pointed at the wrong thing. The diagnostic now
  prints a **PROBLEMS** section listing states where the addon is internally
  inconsistent: client detected as *both* Retail and WoW Forever or as *neither*
  (they share `WOW_PROJECT_MAINLINE`, so only the interface band separates them);
  a border setting that matches no entry, printing what it is being replaced by; a
  feature enabled while its backing API is absent; no unit delivery path hooked;
  and `GameTooltip.SetBackdrop` unexpectedly existing, which would silently
  activate the legacy full-backdrop branch. Read-only — it creates no widget and
  calls no setter.

- **`/tt diag` event counters**, cumulative since load: unit renders, GearScore
  callbacks split into re-entrant and wrong-unit, portrait hide, portrait
  destroy, portrait re-anchor. These exist because the portrait flicker was a
  question about how *often* code runs, and no amount of reading settles call
  frequency. Incremented inline on hot paths; cheap enough to leave in.

### Changed

- **`/tacotip reset` now resets appearance.** `resetCfg` replaced the whole config
  table and invalidated one dependent, but not the four memoised resolved media
  values, so the two reset paths disagreed: the reset **button** went on to call
  `RefreshOptionsUI` → `modernGetConfig` (which invalidated), while
  **`/tacotip reset`** only refreshed the root page. A player who picked a custom
  font, border, background or bar texture and typed `/tacotip reset` kept all four
  applied for the rest of the session. The invalidation now sits in `resetCfg`
  itself, at the choke point, rather than depending on which caller followed.

- **A test defect that made the portrait fix unprovable.** The harness's mock
  widget hardcoded `GetAlpha` to return 1, so the "portrait alpha is not slaved"
  assertion passed *unconditionally* — the slave copied 1, and 1 was the expected
  value. The first bite-check of that fix therefore failed to bite. `GetAlpha`
  now returns the widget's own `__alpha` and `SetAlpha` writes it, and both
  portrait bite-checks now fail correctly when reverted (Retail fails; Classic
  Era stays green through both).
- Three new modern-only assertions cover the portrait: alpha is 1 while the
  tooltip is at 0.25, anchored at most once across 5 re-renders, and no
  `OnUpdate` registered during re-renders. The last is asserted by instrumenting
  `SetScript` rather than reading `GetScript("OnUpdate")` back, because the mock
  `PlayerModel` carries the parent tooltip's whole script table and so reports
  Blizzard's template scripts rather than what the addon installed.

- **Nine assertions across `options_test` and `settings_test`**, all reverted to
  confirm they fail before being restored: the edge-size lookup builds the border
  list once instead of 52 times over 51 calls; the resolved value is still 32 for
  a themed border (so the count assertion cannot be satisfied by returning a
  constant); a fractional saved edge size floors to 16; `/tacotip reset`
  invalidates the media cache; one refresh repositions the overlays once instead
  of eight times; 50 refreshes rebuild none of the four media lists; the
  thickness slider disables itself for a border that carries its own size; no
  locale describes the thickness default as 14px; and `GetDefaults` still returns
  a fresh table.

  Three of these needed the harness corrected, and in all three cases the harness
  was wrong rather than the code:

  - **Counting calls cannot test a memo.** The first draft wrapped
    `GetTooltipBorderChoices` and incremented a counter — which reports 51 whether
    or not the memo works, because the call still happens either way. It now counts
    *distinct tables returned*, which is the rebuild count.
  - **A control assertion that could not fail.** The Pawn check needs to prove two
    things: that no Pawn call happens when no scale is available, and that the
    inventory *is* walked when one is. The second half failed for two wrong
    reasons before it meant anything. The registered scale was named
    `"MrRobot":WARRIOR1` while the mocked client resolves class `Warrior` and spec
    `3`, so nothing matched; and the `PawnGetSingleValueFromItem` stub returned
    three values where `pawn.lua` reads the **second** return, so every score read
    0 even once the name matched. Both were harness bugs — the stub had the wrong
    arity, and the control ignored the client's own resolution.
  - `settings_test` read the declared-settings list out of the `GetDefaults`
    source body. That body is now a six-line copy loop, so the sweep found no
    keys at all and reported `locale_override` as undeclared. It now reads the
    `DEFAULTS` literal instead. The intent of the block is unchanged.

### Known limitations

- **Retail and WoW Forever are under active in-game test as of 2026-10-10.**
  Classic Era, TBC Anniversary and WotLK Titanforge are confirmed working in a
  live client. The three fixes above are verified by reading, by the harness and
  by bite-check, but the Retail/Forever half of each still wants a live pass:
  the portrait holding still on a unit-frame hover, guild lines clearing on the
  next hover (the control the mock could not observe), and Baganator's tracked
  item amount surviving a hover.
- **`tooltip_background_texture`, its colour and its alpha are dead on all five
  clients.** `isBorderOnly` is set on every client that has a `NineSlice` child,
  which is all of them, and `SetBackdropColor` is gated on `not isBorderOnly`.
  The background dropdown still ships. This is a shipping decision — wire it to
  the NineSlice path or remove the controls — not a code defect to patch.
- **The Baganator line-ownership fix has no harness control.** The mock's tooltip
  lines read their text back as a table rather than a string, so ownership cannot
  be observed from the value. The "does not touch a line we no longer own" half
  is asserted; the "still clears our own line" half is not, and is carried as an
  in-game check.
- **`load_test.lua` still models the Classic family as having no `NineSlice`**,
  which the FrameXML contradicts, and pins that `Classic` keeps a legacy
  `SetBackdrop` fallback, which no client has. So the suite still cannot catch a
  Classic *border* regression, and every one of the 68 tooltip assertions runs
  the legacy branch no real client takes. **Downgraded from a release blocker**:
  the Classic family is confirmed working in a live client, so this is a test
  integrity note rather than a shipping risk. The `isBorderOnly` path still has
  no coverage on any client.
- Three advertised border choices are owned by **Details!** and so are unavailable
  to players who do not have that addon installed.

---

## [0.7.8] — 2026-09-29

> **This is the release that takes over the previous Classic-only TacoTip.** One
> addon, one version number, all five client families. `0.7.7` was never
> published.

### Fixed

- **The 3D portrait blinked while hovering a unit frame, on an unchanged
  character.** Reported in game as the portrait dropping and sliding back into
  frame roughly every half second, which is not how a genuine unit change
  behaves — and the same character blinking repeatedly is what identified it as
  a bug rather than the inherent cost of `PlayerModel`.

  **The model was never being reloaded.** `PlayerModel:SetUnit` loads a mesh
  asynchronously, so a genuine teardown-and-reload *would* be the obvious
  suspect, and the first fix went after it. That was wrong, and it is recorded
  here because the reasoning is the trap: the GUID-keyed cache on the portrait
  frame was working, `currentUnitGUID` was written once and never cleared, and
  for a same-character render nothing about the mesh needed to change.

  **What actually happened:** `Hide()` sat **outside** the destroy guard.

  ```lua
  if (tooltip.TacoTipPortrait3D) then
      tooltip.TacoTipPortrait3D:Hide()   -- ran for EVERY caller
      if (destroyModel) then ... end
  end
  ```

  A GearScore item load completes asynchronously and re-enters the whole tooltip
  pipeline through `TacoTip_GSCallback` → `GameTooltip:SetUnit` for the **same**
  character. `onTooltipSetUnit` correctly detected the unchanged GUID and asked
  to keep the model — but the frame was hidden regardless, and then re-shown by
  the next `ApplyTooltipAppearance`. The mesh never changed; the *frame* vanished
  and came back once per item that finished loading. With a `tooltip_delay` or
  the 0.05s border deferral in flight, the re-show lands after the hide, which is
  why it read as a drop and a slide rather than a flicker.

  **The fix:** `Hide()` moved inside the guard, and the third parameter was
  renamed `destroyModel` → `keepModel` so the default is the safe one — teardown.
  `onTooltipSetUnit` passes `(previousGUID ~= nil and previousGUID == guid)`,
  the same expression it already used, now meaning "keep" rather than "destroy".
  A same-unit re-render is now a complete no-op for the portrait.

  **A resident-model leak closed in the same pass.** Five call sites reach
  `clearTooltipVisuals` and only one passes the third argument, because only
  `onTooltipSetUnit` can compare GUIDs. The other four — `itemToolTipHook`, both
  non-unit branches of `onTooltipShow`, and a unit tooltip with no unit resolved
  — were hiding the frame while **keeping the model loaded**. Those are item,
  spell, quest and map-POI tooltips: there is no unit behind any of them, so a
  character model is meaningless and is now destroyed rather than left resident
  and merely invisible. A hidden frame still carries a loaded `PlayerModel`, and
  retained state is how this addon has bled one tooltip's visuals onto another.

  A genuine change of character still performs one asynchronous load. That brief
  blank on the first swap is inherent to `PlayerModel` and is **not** fixed here.

  **Two separate portrait defects are knowingly left in place**, since they are
  not the reported symptom and were not in scope: the portrait's alpha is still
  slaved to the tooltip's alpha in two places (once per render in
  `ApplyTooltipAppearance`, and continuously by the permanent 0.05s
  `onPortraitModelUpdate` poll), and the portrait is still re-anchored on every
  render via `ClearAllPoints()` + `SetPoint()` with its left/right side chosen by
  re-reading `tooltip:GetRight()` against screen width.

- **A stray specialization icon appeared on the wrong character** — the hovering
  player's own spec icon showing to the left of the tooltip on other people.
  Retail / WoW Forever only; the Classic family never used the overlay.

  Two independent causes, both fixed:

  1. **The library's icon lookup answered for the local player.** When the
     talent grid pass found nothing, `GetModernSpecializationIcon` fell back to
     `C_SpecializationInfo.GetSpecializationInfo(specIndex)` — called with **no
     unit argument**, so it always describes the *local* player. For anyone you
     have not inspected the grid pass always finds nothing, so the fallback
     always fired, which is why the stray icon showed up on other characters
     and looked reliable rather than intermittent. The fallback is now gated on
     `not isInspect`. An un-inspected unit correctly shows **no** icon rather
     than confidently showing the wrong player's.
  2. **The overlay was only cleared in one branch.** The clear sat in the `else`
     of the talent block, so a unit with no talent data never cleared it and
     the previous character's icon simply stayed on screen. The clear now runs
     first, unconditionally, in the talent block.

  A third, related defect: a miss for an inspect target was being written to the
  icon cache, which would have pinned "no icon" for the rest of the session and
  stopped the icon ever appearing, even after the target's talents streamed in.
  Misses for inspect targets are no longer cached, so the next hover re-queries.

  **Classic is provably unaffected.** `GetModernSpecializationIcon` opens with
  `if (not (isRetail or isForever)) then return nil end`, the Classic family
  never sets `useIconOverlay` so no overlay frame is ever created, and the
  Classic icon is inlined by `formatSpecializationText` from
  `GetLocalizedSpecIcon` — a different function this change never touches. A
  test now asserts the overlay frame is never created on a Classic client, which
  turns "should be safe" into "verified safe".

### Testing

A note on the earlier tests, because it is the general lesson: the pre-existing
portrait test drove the unit hook, which early-returns when the tooltip has no
text lines. That is true in the mock after the first render and never true in
game, so the hook path silently never reached the reload and the test passed
for the wrong reason. The tests here drive `ApplyTooltipAppearance` and
`clearTooltipVisuals` directly, which is what actually runs in a live client.

**The standing warning on this section.** A green harness did not mean the
portrait worked. The suite reported 50/50 while the portrait was visibly
blinking in game, twice, and the first fix was verified green while the blink
survived it. Nothing in a mocked environment can observe frame timing,
asynchronous model loads, or alpha interpolation. Treat the suite as necessary
and not sufficient: every portrait change is confirmed in a live client before
release.

Portrait tests, each verified to **fail** with the fix reverted rather than
merely passing:

- same-unit re-render through `ApplyTooltipAppearance` does not reload
- the same character via a *different* unit token does not reload (GUID-keyed)
- a real unit change *does* still reload
- **a non-unit tooltip tears the portrait down** — `ClearModel` runs and the
  frame is hidden, pinning the fix against a resident-model regression
- **`keepModel` does not destroy *or* hide** — the assertion that covers the
  actual defect. Reverting the fix fails it with `shown=false` on all five
  clients, which is the drop in isolation

The previous recycle test asserted the opposite contract — that a non-unit
recycle *preserves* the model — and had to be replaced rather than kept. It was
encoding the design mistake, so it passed while the portrait was still blinking.
That is the same failure mode this addon has hit before, and it is the reason
every one of these is reverted-to-fail before being accepted.

One test-harness bug worth recording: the new `keepModel` test initially failed
for the wrong reason. It zeroed its counter *before* calling
`ApplyTooltipAppearance`, which legitimately clears once after a teardown has
dropped the loaded-unit cache — so it was measuring the reload rather than the
recycle. The test was fixed, not the code.

A note on the earlier tests, because it is the general lesson: the pre-existing
portrait test drove the unit hook, which early-returns when the tooltip has no
text lines. That is true in the mock after the first render and never true in
game, so the hook path silently never reached the reload and the test passed
for the wrong reason. The tests here drive `ApplyTooltipAppearance` and
`clearTooltipVisuals` directly, which is what actually runs in a live client.

**The standing warning on this section.** A green harness did not mean the
portrait worked. The suite reported 50/50 while the portrait was visibly
blinking in game, twice, and the first fix was verified green while the blink
survived it. Nothing in a mocked environment can see frame timing, async model
loads, or alpha interpolation. Treat the suite as necessary and not sufficient:
every portrait change is confirmed in a live client before release.

Four specialization-icon assertions were added with the same discipline:

- an un-inspected target does **not** receive the local player's spec icon — the
  exact stray-icon defect, verified to fail with the fix reverted
- the local player's own icon still resolves, so the overlay still works for you
- a spec icon *does* appear once the target's talents are available, pinning the
  no-cache-on-miss behaviour
- the Classic family never creates the overlay frame at all

**This fix is incomplete and is not the whole stray-icon story.** The overlay
code was never reverted, so on Retail / WoW Forever the tooltip still draws
**two** icons for one specialization: the inline `|T` escape emitted by
`formatSpecializationText`, plus the overlay texture outside the tooltip's left
edge. The overlay was intended to *replace* the inline icon on modern — its own
comment says the Classic family keeps the icon inlined and modern does not — but
nothing ever suppressed the inline path, so modern draws both. Separately,
`hasDualSpec` is derived as `isWotlk or isTBC or (C_SpecializationInfo ~= nil)
or (GetNumTalentGroups ~= nil)`, and `C_SpecializationInfo` is not nil on
modern, so **a second spec line is rendered on clients that have one spec per
character**, each with its own inline icon. Both are still open and are the
likely cause of the "arms icon plus a second icon outside the edge" report.
Removing the overlay and correcting `hasDualSpec` for modern were scoped out of
this pass and have not been done.

### Corrected documentation

- **"Classic Era has no `NineSlice`" was false.** Classic Era *does* have a
  `NineSlice` child, reached by a different template chain rather than by its
  absence: `GameTooltip` inherits `GameTooltipTemplate`
  (`Blizzard_GameTooltip/Classic/GameTooltip.xml:13`), which inherits
  `GameTooltipCommonTemplate, TooltipBackdropTemplate`
  (`Blizzard_SharedXML/Classic/GameTooltipTemplate.xml:22`), and
  `TooltipBackdropTemplate` declares
  `<Frame parentKey="NineSlice" inherits="NineSlicePanelTemplate" useParentLevel="true"/>`
  at `Blizzard_SharedXML/SharedTooltipTemplates.xml:104-110`. WoW Forever and
  Retail reach the same child via `SharedTooltipTemplate` →
  `SharedTooltipArtTemplate` at `SharedTooltipTemplates.xml:19`. Only the
  `SetBackdrop` half of the original claim was correct: no supported client
  mixes `BackdropTemplateMixin` into the tooltip, so `GameTooltip.SetBackdrop`
  is nil on all five.
- **The two chains differ in a way that matters.** `GameTooltipTemplate` carries
  `mixin="GameTooltipMixin"` on the three Classic branches but
  `mixin="GameTooltipDataMixin"` on Forever and Retail, and only the Classic
  chain inherits `TooltipBackdropTemplate`. So the *tooltip itself* exposes
  `SetBackdropColor` / `SetBackdropBorderColor` on the Classic family but not
  on Forever or Retail. Border code must therefore never call those on the
  tooltip, and always writes to the `TacoTipBackdropFrame` overlay it creates
  from the `BackdropTemplate` template (`Blizzard_SharedXML/Backdrop.xml`,
  loaded by all five).

### Still outstanding

- **The stray specialization icon is only partly fixed — two causes remain**, as
  detailed above: the modern overlay was never removed, so it duplicates the
  inline icon, and `hasDualSpec` still claims dual spec on single-spec modern
  clients, adding a second spec line and a second icon.
- **The portrait's alpha is still slaved to the tooltip's alpha**, per render and
  via a permanent 0.05s `OnUpdate` poll, and the portrait is still re-anchored
  on every render. Both are separate defects, not the reported symptom, and were
  deliberately left alone.
- **`Tests/harness/load_test.lua` still models the Classic family as having no
  `NineSlice`** (lines 228, 248, 470), which the FrameXML contradicts — the
  Classic family reaches the same child through
  `GameTooltipTemplate` → `TooltipBackdropTemplate`, not by its absence. The
  suite therefore asserts a per-client contract that does not exist and **cannot
  catch a border regression on Classic**. This is the highest-priority follow-up
  before release.
- **The 3D portrait fix is unverified in a live client.** The static reasoning
  is solid and the tests bite, but frame timing, async model loads and alpha
  interpolation cannot be observed from a mocked environment — which is exactly
  how a green suite coexisted with a visible blink twice in this release.

### Critical

- **`GameTooltip:HookScript("OnTooltipSetUnit", ...)` was unguarded, and that
  raised at file scope on Retail.** `HookScript` errors with *bad argument #2 to
  'HookScript'* when the frame does not already declare that script. The Classic
  tooltip template declares `OnTooltipSetUnit`, `OnTooltipSetItem` and
  `OnTooltipSetSpell`; **Retail's does not** -- `SharedTooltipTemplate` on the
  live branch declares only `OnShow`, `OnHide`, `OnLoad`,
  `OnTooltipSetDefaultAnchor` and `OnTooltipCleared`. The old code hooked all three
  unconditionally, describing them as "registered as insurance ... the duplicate
  registration is inert". On Retail the insurance was not inert: it raised, and
  because `main.lua` is the **last** file in the toc, everything defined after that
  line never ran -- the item hooks, the visual clearing, the anchor hook, the
  overlays, and `TacoTip_CustomPosEnable`. That is the whole reported failure in
  one statement: the tooltip pipeline was dead, and the mover button said
  "not ready" because that function genuinely did not exist.
  Verified against `SharedTooltipTemplates.xml` on `live` and on all three Classic
  branches of `wow-ui-source`. All three hooks are now behind a `HasScript` guard,
  and `TT.HookedTooltipScripts` records which path each client ended up with
  (`postcall` on modern, the script hook on Classic).
- **`CreateFrame("Texture", nil, tooltip)` is not valid.** `Texture` is a *widget*
  type, created with `frame:CreateTexture()`; the real `CreateFrame` rejects it with
  *CreateFrame: Unknown frame type 'Texture'*. The specialisation-icon overlay used
  it, and that overlay is Retail/Forever-only (`useIconOverlay`), so the error fired
  on **every** unit tooltip on exactly the two clients that use it -- and because it
  happened inside the tooltip hook, it aborted the rest of the enhancement, so
  nothing at all was added. Classic never reached the line. Now
  `tooltip:CreateTexture(nil, "ARTWORK")`.
- **A `Texture` is a `Region`, not a `Frame`, on Retail and WoW Forever — so
  `SetFrameLevel` does not exist on it.** With the two defects above fixed the
  overlay got as far as its third line and then raised *attempt to call a nil
  value*, again on every unit tooltip and again aborting the rest of the
  enhancement. `SetSize` and `SetPoint`, on the two lines above it, are `Region`
  methods and worked; `SetFrameLevel` is a `Frame` method and the call is simply
  absent. On the Classic family a `Texture` does inherit `Frame`, so the call is
  valid there — which is why nothing in the codebase ever exercised the modern
  branch. Only `Texture` is affected: `Frame`, `Button` and `PlayerModel` are
  `Frame`s on every client, so the addon's other frame-level calls
  (`TacoTipPortrait3D`, `TacoTipBackdropFrame`, the mover and the drag button) are
  sound. The call is now guarded; on modern clients the texture keeps the
  `ARTWORK` draw layer `CreateTexture` already gave it, which is the Region-side
  equivalent. Swept every other texture and `FontString` in the addon for the
  same assumption — all of them use Region-level methods only.
- **`CharacterModelFrame` does not exist on Retail, and the character-pane
  GearScore / iLvl overlay indexed it unguarded.** The Classic family nests a
  `PlayerModel` named `CharacterModelFrame` inside `PaperDollFrame`
  (`Blizzard_CharacterFrame/{Vanilla,TBC,Wrath}/PaperDollFrame.xml`); Retail
  removed that model frame and keeps only `PaperDollFrame`
  (`Blizzard_UIPanels_Game/Mainline/PaperDollFrame.xml`) — there is no
  definition of `CharacterModelFrame` anywhere in the live FrameXML. Every
  character-pane refresh therefore raised *attempt to index global
  'CharacterModelFrame' (a nil value)*, and because `refreshOverlayPositions`
  calls `TT:RefreshCharacterFrame()` whenever `PaperDollFrame` is shown, **opening
  the options frame threw**. The font strings are now parented to
  `_G.CharacterModelFrame or _G.PaperDollFrame`, and both init and refresh return
  cleanly when neither exists. This makes the overlay *work* on Retail instead of
  only avoiding the crash; the startup guard was widened from
  `CharacterModelFrame and PaperDollFrame` to the resolved host, so the initial
  paint also runs there. Classic is unchanged — `CharacterModelFrame` exists and
  is still preferred. A sweep of every other Blizzard frame the addon touches
  (`PaperDollFrame`, `InspectFrame`, `InspectPaperDollFrame`, `InspectModelFrame`,
  `GameTooltipStatusBar`, `CharacterFrame`, `MerchantFrame`) found no further
  gaps: `GameTooltipStatusBar` is declared as `$parentStatusBar` in
  `GameTooltip.xml` and is already nil-guarded, and `RefreshInspectFrame` already
  guarded its own frames.
- **The 3D portrait was torn down and rebuilt on every asynchronous GearScore
  completion, so it visibly strobed.** This is the "something is not being reset
  and bleeding through" symptom, and it was neither re-entrancy nor a stale value.
  `itemcacheCB` fires `TacoTip_GSCallback` each time an item load *completes* —
  asynchronously, long after the drive that registered it returned, so no
  re-entrancy guard can see it. Each completion re-drove the tooltip for the
  **same** unit, and `clearTooltipVisuals` called `ClearModel()` on the
  `PlayerModel` every time, reloading it. A tooltip whose items are still
  streaming in therefore flickered for as long as loads kept arriving.
  `clearTooltipVisuals` now takes a `preserveModel` flag; `onTooltipSetUnit`
  resolves the unit's GUID *before* clearing so it can tell "the unit changed"
  from "the same unit is being re-rendered", and only the former tears the model
  down. Every other overlay still clears on every path. `tooltip_test` drives the
  same unit three times and asserts the model survives, then changes the unit and
  asserts it is cleared; reverting the guard reports `ClearModel calls=3`.
- **`TacoTip_GSCallback` could re-enter itself without bound, rebuilding the
  tooltip many times a second on a unit-frame hover.** `itemcacheCB` (and its
  Pawn twin) fire the callback once an item load completes; the callback re-drives
  the tooltip, which re-runs the whole pipeline — our unit post-call recomputes
  GearScore, which registers further item loads, which complete and call straight
  back in. Nothing bounded that nesting, so holding the mouse on a unit frame
  rebuilt the content endlessly: the tooltip appeared to reset over and over in
  the same spot, because the anchor never changed and only the content was being
  rebuilt. Re-entrancy is now guarded: a nested call for the guid already being
  serviced is satisfied by the call in progress and dropped, a nested call for a
  different guid is deferred and run once after unwinding, and the guard is
  cleared unconditionally through a `pcall` so a throw cannot leave it latched
  and silently kill every later callback. The non-nested case is unchanged.
  `tooltip_test` reproduces the loop by re-entering the callback from inside the
  drive: without the guard the pipeline is driven until the test's safety cap,
  with it exactly once.
- **A regression introduced while fixing the above: three Classic item tooltips
  stopped being hooked.** The first guarded version recorded the item hooks with a
  short-circuiting `or` chain over `GameTooltip`, `ShoppingTooltip1`,
  `ShoppingTooltip2` and `ItemRefTooltip`. On the Classic family `GameTooltip` is
  first *and* declares `OnTooltipSetItem`, so the chain stopped there and the
  other three were never hooked — a regression on the three clients that already
  worked, traded for a fix on the two that did not, and one that no diagnostic
  would have surfaced. `hookTooltipScripts` now attempts **every** frame in the
  list and records all successes, and `load_test` asserts each of the four by
  name on every Classic client; reintroducing the short-circuit now fails the
  harness on all three.
- **The harness used to invent `CharacterModelFrame` on every client**, including
  Retail, which is why an unguarded index of a frame that does not exist there
  passed. All four harnesses now blank it when the client is modern, matching the
  source; reverting the addon fix then fails Retail and WoW Forever and still
  passes TBC Anniversary.
- **`SetScript("OnRefresh"/"OnCommit"/"OnDefault", ...)` was wrong, and the game
  rejected it.** (Introduced earlier in this same pass, and caught before release —
  recorded here because the changelog should show what actually happened.) The Retail Settings panel invokes those three as **methods** --
  `frame:OnRefresh()`, `frame:OnDefault()`, `frame:OnCommit()` in
  `Blizzard_SettingsPanel.lua:8, :2, :557` -- and never `SetScript`s them; they are
  reserved canvas handler names, not script slots, so `SetScript` raises *bad
  argument #2 to 'SetScript'*. They are now assigned as function fields. The
  `OnShow` script is kept for the classic `InterfaceOptions_AddCategory` path, which
  has no such handlers.
- **Talent line was broken on the Classic family, confirmed in game.** On TBC Anniversary the tooltip rendered `Talents: Marksmanship [132164/132222/132215]` — those numbers are talent *icon* fileIDs, not points — with no talent icon, and only one specialization instead of two. Three separate causes, all in the library: the port introduced a `getTalentTabPoints` helper that read the wrong `pcall` return slots and captured `icon` as `pointsSpent`; the `|T` escape required a `string` and so dropped every numeric fileID; and the `hasDualSpec` gate was never ported. Because the points were garbage, both groups resolved to the same tab and the `spec2 ~= spec1` guard hid the second line entirely. All three are fixed and the Classic path now uses the known-good algorithm from the root addon — see [Talents and specializations](#talents-and-specializations).
- **Removed the duplicate `.toc`.** A second, byte-identical toc file shipped alongside the real one. WoW loads *every* `.toc` in an addon folder, so all 16 files executed twice on every client: tooltip hooks double-registered, lines duplicated, and `local addOnName = ...` split the `_G.TT` namespace in two. There is now exactly one toc, and it is named to match the folder it ships in.
- **Corrected `## Interface:` for Titanforge.** Titanforge is `3.80.2` → interface `38002`; the toc listed `38001` (3.80.1), so the addon did not load there at all. Also dropped the dead `110005` / `110007` entries and the README's deprecated `30405`.
- **Fixed tooltip hooks that registered but never fired on TBC Anniversary and Titanforge.** Both clients define `TooltipDataProcessor` and `Enum.TooltipDataType`, so the old presence-only test took the modern branch — but their `GameTooltip` mixes in `GameTooltipMixin` alone, never `TooltipDataHandlerMixin`, so `ProcessTooltipPostCalls` was never reached. Both clients showed stock Blizzard tooltips: no GearScore, spec lines, guild reformat, class colours, 3D portrait, power bar, or item iLvl / HunterScore. Hook selection now probes `IsTooltipType` / `GetPrimaryTooltipData` (which come from the mixin itself), and both paths are registered as insurance.
- **Locale: German was dead, and the language override never applied.** Nine locale files had a `GetLocale()` guard and bound `_G.TACOTIP_LOCALE`; `deDE` alone had been converted to the `TACOTIP_LOCALES` registry, which nothing reads, so German clients silently got English. All eleven now register into `TACOTIP_LOCALES` and `enUS.lua` is the single selector, re-applied on `ADDON_LOADED` — addon files run before WoW populates `SavedVariables`, so `locale_override` was unreadable at file scope. `TacoTipApplyLocale` mutates the table in place so the `local L` bindings in `main.lua` / `gearscore.lua` / `options.lua` observe the change. `enGB` maps onto `enUS`.

### Tooltip rendering

- **`BackdropTemplateMixin` was grafted onto the live `GameTooltip` on exactly the two clients that must not have had it.** The early fallback tested `not GameTooltip.SetBackdrop` to decide whether the tooltip needed the legacy backdrop mixin. That is the wrong signal. Retail and WoW Forever use `SharedTooltipArtTemplate`, which attaches a `NineSlice` child and does **not** mix in `BackdropTemplateMixin` — so `GameTooltip.SetBackdrop` is nil there even though the tooltip renders perfectly. The test therefore fired on Retail and Forever and installed 16 unused `backdropInfo`-based methods (`SetBackdrop`, `SetBackdropColor`, `SetBackdropBorderColor`, `ApplyBackdrop`, `ClearBackdrop`, …) onto the real tooltip, overriding the `NineSlice`-driven rendering the appearance code depends on. The condition now requires the **absence of `NineSlice`**, which is what the surrounding comment always said it meant, and which leaves the Classic family byte-identical: **Correction — Classic Era does have a `NineSlice` child.** It is reached by a different template chain than Retail's, not by its absence: `GameTooltip` inherits `GameTooltipTemplate` (`Blizzard_GameTooltip/Classic/GameTooltip.xml:13`), which inherits `GameTooltipCommonTemplate, TooltipBackdropTemplate` (`Blizzard_SharedXML/Classic/GameTooltipTemplate.xml:22`), and `TooltipBackdropTemplate` declares `<Frame parentKey="NineSlice" inherits="NineSlicePanelTemplate" useParentLevel="true"/>` at `Blizzard_SharedXML/SharedTooltipTemplates.xml:104-110`. WoW Forever and Retail reach the same child through `SharedTooltipTemplate` → `SharedTooltipArtTemplate` at `SharedTooltipTemplates.xml:19`. So the `not NineSlice` guard does not fire on Classic either, and the Classic family was **not** left relying on a legacy `SetBackdrop` fallback. Only the `SetBackdrop` half of the original claim was right: no supported client mixes `BackdropTemplateMixin` into the tooltip, so `GameTooltip.SetBackdrop` is nil on all five. The two chains differ in one further way worth recording — `GameTooltipTemplate` carries `mixin="GameTooltipMixin"` on the three Classic branches but `mixin="GameTooltipDataMixin"` on Forever and Retail, and only the Classic chain inherits `TooltipBackdropTemplate`, so the tooltip itself exposes `SetBackdropColor` / `SetBackdropBorderColor` on the Classic family but not on Forever or Retail. That asymmetry is why the border code must never call those methods on the tooltip and instead always writes to the `TacoTipBackdropFrame` overlay it creates itself with the `BackdropTemplate` template (`Blizzard_SharedXML/Backdrop.xml`, loaded by all five).
  - Verified against `Blizzard_SharedXML/SharedTooltipTemplates.xml` and `Backdrop.lua` on the `live` branch and the `classic_era` branch of `wow-ui-source`.
  - The offline harness could not see this at all: its mock hands **every** widget **every** method, so `GameTooltip.SetBackdrop` was always a function and the guard was never taken on any client.
  - **Correction — `load_test` does not model the real Classic template, and its "pins the contract both ways" claim is wrong.** It still asserts the Classic family has no `NineSlice` (`Tests/harness/load_test.lua:228`, `:248`, `:470`), which the FrameXML above contradicts. The guard therefore cannot fire on the Classic family in the harness either, but for a reason the mock gets wrong rather than right. The assertions are documented here as unverified against the real Classic template; correcting the mock is outstanding and is **not** done in this entry.

- **`CreateFrame("Texture", ...)` is not a valid call.** `Texture` is a *widget*
  type, created with `frame:CreateTexture()`; the real `CreateFrame` rejects the
  frame-type form with *CreateFrame: Unknown frame type 'Texture'*. Now
  `tooltip:CreateTexture(nil, "ARTWORK")`. See
  [Critical](#critical) for why this alone took out the whole Retail tooltip.

### Talents and specializations

- **Talent points on the Classic family were reading the wrong return value, and printed icon fileIDs as numbers.** The tooltip showed `[132164/132222/132215]` — those are talent *icon* fileIDs. The cause was a `getTalentTabPoints` helper introduced by this port that read the wrong slots out of `pcall`'s results: `pcall` prepends a boolean, so every position is shifted by one and the `icon` field landed in `pointsSpent`. That helper is **removed**. `LibForeverInspector` now computes Classic talent points the way the working `LibClassicInspector` does, by summing each talent's `rank`:
  `talents[tab] += select(5, GetTalentInfo(tab, talent, isInspect, isPet, group))`
  which is the same total `pointsSpent` reports, but is stable whether or not the `loadDeprecationFallbacks` CVar is set.
- **The specialization icon on the Classic family never rendered.** `main.lua` resolves it with `CI:GetTalentInfoByClass` — unchanged working code — but `LibForeverInspector` is a rewrite of `LibClassicInspector` and the rewrite dropped both `GetTalentInfoByClass` and the ~1840-entry static `talents_table` it reads. With the callee nil, `pcall` always failed and the lookup returned nil. The icon is **not** read from a live API on Classic; it comes from that static table. The table, `GetTalentInfoByClass`, `GetNumTalentsByClass` and the WotLK glyph data are ported verbatim. Per expansion: Classic Era 18 talents in Warrior tab 1 (Vanilla), TBC Anniversary 23 (TBC), Titanforge 31 (WotLK, Death Knight included) — each resolving real icon textures.
- **The `|T` icon escape dropped every fileID.** `formatSpecializationText` required `type(icon) == "string"` before inlining the icon, but the static table returns a *number*, so no icon ever appeared. The working addon formats it with `tostring()`, because a `|T` escape accepts a fileID as well as a texture path. Restored.
- **Dual specialization is now available on Classic Era, TBC Anniversary and Titanforge.** The `hasDualSpec` gate from the working library was never ported, so group 2 was attempted on every client without support. It is now defined identically (`isWotlk or isTBC or (C_SpecializationInfo ~= nil) or (_G.GetNumTalentGroups ~= nil)`, read through `_G` so it is nil-safe) and `GetSpecialization` / `GetTalentPoints` refuse group 2 where it is false. The wrong point values had also been making both groups resolve to the same tab, so the `spec2 ~= spec1` guard suppressed the second line entirely.
- **The inspect cache only ever held group 1.** `cacheUnitData` hardcoded group 1 (`getTalentTabPoints(t, true, false, 1)`), so inspecting a dual-spec'd player returned group 1's data for group 2 as well. It now builds `talentPoints[group][tab]` and `specIndexByGroup[group]` for every supported group.
- **`GetActiveTalentGroup` returned 1 for every inspected unit**, so the tooltip always coloured group 1 and greyed group 2 regardless of which group the inspected player was actually on. It now reads `GetActiveSpecGroupFor(true)` into `data.activeGroup` and returns that, so the greyed specialization is genuinely the inactive one.
- **Retail and WoW Forever now show talent points.** Neither has `GetNumTalentTabs`, so the talent-tab path cannot run there and `GetTalentPoints` returned `0/0/0`. `C_SpecializationInfo.GetSpecializationInfo` has the same 7-argument signature and 10-value return on all five clients, with `pointsSpent` at 7 and `previewPointsSpent` at 9, so per-specialization points are read from it.
- **The modern path is now group-aware.** It used `GetSpecialization()` for self and `GetInspectSpecialization(unit)` for others; the latter takes only a unit and so cannot distinguish group 1 from group 2. It now calls `GetSpecialization(isInspect, isPet, groupIndex, 1)`, the only group-aware form, with both old calls kept as fallbacks.
- **`GetSpecialization` returned a specID where callers expected a spec index** — an ID such as `72` where every consumer indexes `lib.spec_table[class][specIndex]`, so `spec_table.WARRIOR[72]` was nil and the whole specialization line silently disappeared on Retail and WoW Forever. It now returns the 1-based index.
- **Specialization icons on Retail and WoW Forever** come from `CI:GetModernSpecializationIcon` via `C_SpecializationInfo.GetTalentInfo`. The **query form** differs by FrameXML toc: Classic Era / TBC / Titanforge load `Vanilla\TalentFrameBase.lua` and query by `specializationIndex` + `talentIndex`, while Retail and WoW Forever load `[Family]\TalentFrameBase.lua` and query by `tier` + `column`. The modern resolver uses tier/column, falls back to linear, and is gated to Retail/Forever so Classic is untouched. `TalentInfoResult.icon` is a fileID, which `|T` cannot render, so it is drawn with a `Texture` overlay that is only created when there is an icon to draw.
- **Specialization names follow the client's language on Retail and WoW Forever** via `CI:GetLocalizedSpecName` / `CI:GetLocalizedSpecIcon`, resolved per spec group so the two dual-spec lines do not both wear group 1's name. The Classic family still uses the built-in table.
- `GetModernSpecializationIcon` is deliberately *not* named `GetSpecializationIcon`: the latter is a pre-existing stub in this library that always returns nil, and the two definitions silently overwrote each other.

### GearScore

- **WoW Forever now uses the 200 bracket.** It is a Classic-like client (level cap 60, no level scaling) but had no branch and inherited the 1000 default, inflating every score 5x and collapsing the whole colour ramp into the "Common" white band. No formula or colour change — the bracket is a pure mapping, so the Classic ramp and the iLvl average are preserved.
- Test no longer asserts against a hardcoded `GetQuality(7000)`; it uses `GS.MAX_SCORE`, and now also asserts the bracket agrees with the detected family.

### Client detection

- Rebuilt around `WOW_PROJECT_ID` (distinct per Classic client: 2 / 5 / 11) with the interface version used only to separate WoW Forever from Retail, which both report `WOW_PROJECT_MAINLINE`. The previous code derived everything from `select(4, GetBuildInfo())`, whose return layout is documented only for Retail and Forever.
- The interface number is now read from whichever `GetBuildInfo()` return slot is numeric, so detection does not depend on the unverified Classic layout. Covered by tests under both layouts.
- Added `CI.family`, `CI.IsUnknown()` and a `CI.caps` capability snapshot. An unrecognised client now resolves to `family == "unknown"` instead of silently inheriting a default — Cata and Mists previously matched no flag at all.
- `GetTalentTabInfo` / `GetNumTalentTabs` are no longer captured into file-scope locals. `GetTalentTabInfo` is a `loadDeprecationFallbacks`-gated deprecation shim, so a local latched to `nil` could never recover.
- Talent points now sum `pointsSpent + previewPointsSpent`, matching Blizzard's own `TalentFrameBase_Shared.lua`; reading only the former under-reported after a respec and could select the wrong specialisation tab.
- `pcall` added around `C_SpecializationInfo.GetInspectSpecialization` (Retail flags it secret-restricted) and `GetSpecializationInfoByID`; a throw previously aborted `cacheUnitData` before it fired `INVENTORY_READY` / `TALENTS_READY`.
- Removed the dead `_G.TACOTIP_SPEC_NAMES` / `_G.TACOTIP_SPEC_ICONS` lookups from `main.lua` and `LibForeverInspector`. Nothing ever wrote those globals, so they were always nil and specialization names always came from the library's built-in table — while the surrounding comments claimed they followed the language override. `GetSpecializationIcon` is kept as a stub that honestly reports it has no override to return.
- `NotifyInspect` is now guarded, matching its `CanInspect` / `ClearInspectPlayer` siblings.
- The `LibClassicInspector` alias is registered unconditionally and now carries a minor version, so a version bump re-points it instead of leaving callers on a stale table.

### Localization

- **English is now the explicit default, with WotLK Titanforge pinned to Simplified Chinese.** Resolution order is: `TacoTipConfig.locale_override` (always wins) → Titanforge → `zhCN` → the client language when a table is shipped for it → English. Titanforge is the Chinese build of WotLK, so its default is no longer whatever `GetLocale()` happens to report; English is both the default and the per-key fallback every other language is layered over. The other four clients still follow the client language as before.

### Tooltip mover handle

- **The green drag handle now starts on the tooltip's top-left corner, with the
  tooltip still in the bottom-left of the screen.** The handle's default screen
  position was the **bottom-right** corner, so on a fresh profile the handle
  rendered at the far end of the tooltip from the name — level with the
  "Drag to Move" instruction line — which is the opposite end from where you
  naturally grab it. The default is now `BOTTOMLEFT` of the screen, and it pairs
  with the existing `custom_anchor` default of `TOPLEFT`: the tooltip's TOPLEFT is
  pinned to the handle's TOPLEFT, so with the handle's BOTTOMLEFT on the screen's
  BOTTOMLEFT the tooltip occupies the strip directly above it. Both halves are
  pinned by `load_test` — through `TacoTip_CustomPosEnable` and
  `TT:SyncTooltipMover`, the real path rather than the local default function —
  and the test also proves a **saved** `custom_pos` is still honoured, which would
  otherwise be silently broken by changing the default. Reverting the default
  reports `got BOTTOMRIGHT/0/0`. Existing installs keep their saved position;
  *Reset* on the mover clears `custom_pos` and picks up the new default.

### Chat spam from the tooltip pipeline

- **Root cause of the repeated `ScaleName must be the name of an existing scale,
  and is case-sensitive.` — the Pawn scale library name does not follow the client,
  and the fix that looked safe could not work.**
  Pawn ships exactly two scale providers and `Pawn.toc` gates them by game type, so
  exactly one exists on any given client:

  | Provider file | `AllowLoadGameType` | Clients | Library name |
  | :--- | :--- | :--- | :--- |
  | `AskMrRobot.lua` | `mainline` | Retail, WoW Forever | `"MrRobot"` |
  | `ClassicHawsJon.lua` | `classic` | Vanilla, TBC, Wrath | `"Classic"` |

  The shipped code preferred `"MrRobot":CLASS..SPEC` and then asked
  `_G.PawnIsScaleVisible` whether that scale existed, falling back to `"Classic"`.
  On the **Classic family** that probe asked about a library Pawn does not have
  (`AskMrRobot.lua` is not loaded there), and on **Retail / WoW Forever** the
  fallback was never needed. That is the original report.

  Two facts about Pawn make this unfixable by probing, and both were verified in
  the installed `Pawn/` sources rather than assumed:

  1. `PawnIsScaleVisible` and `PawnGetScaleColor` report an unknown name through
     `VgerCore.Fail`, and **`VgerCore.Fail` does not raise a Lua error** —
     `VgerCore/VgerCore.lua:160` calls `VgerCore.Message`, which writes straight to
     `DEFAULT_CHAT_FRAME:AddMessage`. **`pcall` cannot suppress it.** So the old
     "probe, then fall back" logic printed one chat line per player tooltip render
     and per unit frame refresh *no matter how it was guarded*, which is why an
     earlier attempt that only wrapped the probe in `pcall` did not fix it.
  2. The scale name is `<CLASSNAME><specIndex>` — `Pawn.lua:5784` builds
     `ScaleInternalName = UnlocalizedClassName .. (SpecID or "")` — and
     `PawnGetScaleColor` looks the whole name up in the global `PawnCommon.Scales`.

  `PawnScaleProviders` and `PawnCommon` are both plain globals, so the same
  question is answered by **reading Pawn's own registries**, which is completely
  silent. `pawn.lua` now resolves the library from the provider Pawn actually
  registered *and* the scale actually present in `PawnCommon.Scales`, and calls
  `PawnGetScaleColor` only with a name proven to exist there — so the
  `VgerCore.Fail` branch is unreachable by construction. When nothing matches
  (Pawn still initialising, or no scale for that class/spec) the colour is simply
  skipped, which is cosmetic. `PawnIsScaleVisible` is no longer called at all.
- **The deferred Pawn readiness probe was itself a source of the spam and is
  gone.** It called `PawnGetScaleColor("\"Classic\":ROGUE1", true)` blindly, which
  on Retail — where Pawn has no `"Classic"` library at all — printed the ScaleName
  error to chat by itself, once at 3s and again at 8s. A prior revision of this
  fix "restored" a 3s/5s version of that probe from the Classic build, which
  carried the defect over with it; the silent registry lookup subsumes it
  entirely, so there is now no timer, no `_TacoTipPawnReady` flag, and no call to
  Pawn before its scales are known to exist. `PawnGetSingleValueFromItem` — which
  *never* calls `VgerCore.Fail`, it just answers `0` for an unknown name — is
  still free to try both libraries, so the score itself works on every client.
- **`safeCall` was printing every pipeline error to the chat frame.** It used
  `xpcall(fn, geterrorhandler(), ...)`, and `geterrorhandler()` *is* the chat
  reporter. A single C API argument error carries no Lua stack, so BugSack showed
  it with no trace — and because the pipeline runs many times a second on a unit
  frame, the same message was reprinted endlessly and buried the chat. The
  default handler still runs, but only **once per distinct message per session**,
  so a real defect stays visible and a per-frame repeat does not. The most recent
  message is recorded on `TT.lastTooltipError` and reported by `/tacotip diag`,
  which is the only way to identify an error that has no stack.
- **Every string-taking C call in the render path now names itself.** A C API
  argument error arrives with nothing identifying which call produced it, which
  forces a bisect through the whole pipeline. `callLabeled` re-raises with the
  call site attached, and is used for `SetFont` on tooltip lines, `SetBackdrop`
  on the backdrop frame, and `SetStatusBarTexture` on the health and power bars —
  so the single reported message now names the exact call instead of leaving a
  guess. This instrumentation is defence in depth, not the fix: an exhaustive
  sweep of every file including the bundled libraries confirms the addon calls
  `SetScale` nowhere, which is what first ruled out a widget scale and pointed at
  Pawn's own scale-name API above.

### Settings and options

- **Every one of the 66 settings is now verified reachable, bound, persistent and
  resettable** — see [Testing](#testing). The Classic options UI is otherwise
  unchanged.
- **The Retail Settings canvas handlers are methods, not scripts.** The panel calls
  `frame:OnRefresh()`, `frame:OnDefault()` and `frame:OnCommit()` directly
  (`Blizzard_SettingsPanel.lua:8, :2, :557`) and never `SetScript`s them; they are
  reserved canvas-handler names, not script slots, so `SetScript` on them raises
  *bad argument #2 to 'SetScript'*. They are assigned as function fields, with
  `OnShow` retained for the classic `InterfaceOptions_AddCategory` path, which has
  no such handlers.

### Crash and correctness fixes

- `main.lua` `onTooltipSetUnit` called `tooltip:GetUnit()` unguarded on its first line; on clients where that method is a shim over a namespace that may not be loaded, the throw was swallowed by the surrounding `safeCall` and silently dropped the entire unit tooltip. Now `pcall`ed. Same fix in `options.lua`'s Power Bar handler.
- `GetQuestDifficultyColor` was cached at file scope. On the Classic family it is a Lua global from a `LoadFirst` Blizzard addon, and TacoTip declares no `LoadFirst`, so it could latch `nil` for the session and permanently disable hostile level colouring. Now resolved per call.
- `IsEquippableItem` was called as a bare global. It is created by `Blizzard_DeprecatedItemScript`, which early-returns unless the `loadDeprecationFallbacks` CVar is set — with it off, every item hover raised and lost its iLvl / GearScore lines. Now prefers `C_Item.IsEquippableItem`.
- `resolveTooltipUnit` returned `"mouseover"` unconditionally as a last resort. On the four clients without `TooltipUtil` that is the only fallback, so a stale `GetUnit()` painted the wrong unit's colour, portrait and GearScore onto e.g. the target tooltip. Now only accepted when the tooltip genuinely is the mouseover tooltip. The `data.guid` fallback is likewise limited to `mouseover` / `target`: mapping an arbitrary GUID onto a unit token would be a guess, and declining leaves the tooltip untouched rather than mis-attributed.
- `tooltip_max_width` was a silent no-op on every client: `GameTooltip` has no `SetMaximumWidth` anywhere (on all five branches it belongs only to `BaseMenuDescriptionMixin` and Calendar). Reimplemented by capping the line `FontString` widths, which wraps long content while leaving short lines untouched.
- `registerTooltipVisualClearing` iterated with `ipairs` over a table containing guaranteed `nil`s, so every frame after the first hole silently lost its hooks. Now `pairs`.
- `UnitIsSameServer` is guarded, matching its neighbours.
- `wipe(...)` → `table.wipe(...)` (confirmed present on all five clients); the bare global is protected on 10.0+.
- Options: slider `Text` / `Low` / `High` lookups now fall back to `CreateFontString`, matching the checkbox builder — a miss previously aborted the whole page build into a silently blank options page. ColorPicker legacy fallback sets `swatchFunc` (what `ColorPickerFrame.xml` actually reads) instead of `func`. `LoadAddOn` list includes the real Classic addon names. Removed a duplicated `InterfaceOptionsFrame_OpenToCategory` call.
- `textures.lua`: CJK fonts are hidden on non-CJK clients (they silently fell back to the default font) and third-party Details fonts are dropped from the "Blizzard -" list. Media lists are filtered per client.
- `scheduleItemTooltipRefresh`'s no-object-API fallback called `RequestLoadItemDataByID` as a **bare global**. There is no such global on any of the five clients — the only real form is `C_Item.RequestLoadItemDataByID` (confirmed against `Blizzard_ObjectAPI` on every branch) — so the branch silently did nothing. It now uses the file-scope local that already resolves the namespaced form.
- Removed the `C_Item.GetItemLinkByID(data.id)` arm from `resolveTooltipItem`. It has **zero** call sites on any client, and there is no replacement: `C_Item.GetItemLink` takes an `ItemLocation`, not a bare itemID. The `data.hyperlink` arm above it is what the post-call actually supplies, so item resolution is unaffected.
- The item-wrapper fallback in `LibForeverInspector.createItemWrapper` implemented only `ContinueOnItemLoad`, but `main.lua` calls `ContinueWithCancelOnItemLoad`. A safety-net object that does not honour the interface of the object it stands in for is worse than none, so the wrapper now implements the cancelable form. The call site additionally falls back to the non-cancelable variant rather than dropping the repaint entirely. (The real `ItemMixin` provides `ContinueWithCancelOnItemLoad` on all five branches, so this only affected the fallback path.)
- `main.lua`'s `itemLoadCancel` field doc named `C_Item.ContinueWithCancelOnItemLoad`, which is not a `C_Item` function at all — it is an `ItemMixin` method. Corrected.

### Retail / Forever file-scope robustness

A Lua error at file scope in `main.lua` does not just disable one feature: it
disables everything defined after that line, because the rest of the chunk never
runs. Two file-scope operations depended on a global existing, and neither was
guarded.

- **`hooksecurefunc("GameTooltip_SetDefaultAnchor", ...)` was unguarded.**
  `hooksecurefunc` raises "attempt to hook a non-existent function" when its
  target is absent, and this call sits at file scope, so the whole addon would
  abort. The target *is* present on all five clients -- it is defined by
  `Blizzard_SharedXML/SharedTooltipTemplates.lua`, and that addon is not
  LoadOnDemand -- so this is hardening, not a fix. The hook is now a named
  function installed behind a `type(...) == "function"` test, and records
  `TT.HookedDefaultAnchor` so the diagnostic can report it. When the target is
  missing, only the spell-tooltip anchor side selection is lost; every other
  anchoring path is untouched.

- **Retail's Settings panel contract is now honoured in full.** The panel drives
  canvas pages through three optional frame handlers: `OnRefresh` when the panel
  is shown, `OnDefault` on restore-defaults, `OnCommit` on Apply. The addon only
  used `OnShow`, which fires when the canvas frame becomes visible -- but the
  panel owns that visibility and reuses an already-shown frame, so a page can be
  re-selected without `OnShow` ever firing and the controls keep showing stale
  values. All three are now implemented; see
  [Settings and options](#settings-and-options) for the method-vs-script detail,
  which cost one iteration to get right.

### Retail / Forever API audit

Every Blizzard global, frame method, event name and frame template the addon
touches was cross-checked against the `live` (12.1.0.69814) and `classic_era`
branches of `wow-ui-source`:

- **Event names** — all 10 (`ADDON_LOADED`, `INSPECT_READY`, `MODIFIER_STATE_CHANGED`,
  `PLAYER_EQUIPMENT_CHANGED`, `PLAYER_LOGIN`, `UNIT_DISPLAYPOWER`, `UNIT_MAXPOWER`,
  `UNIT_POWER_UPDATE`, `UNIT_TARGET`, `UPDATE_MOUSEOVER_UNIT`) are documented on
  live. An unknown event raises at `RegisterEvent`, so this mattered.
- **Frame templates** — all 8 (`InputBoxTemplate`, `InterfaceOptionsCheckButtonTemplate`,
  `OptionsSliderTemplate`, `UIDropDownMenuTemplate`, `UIPanelButtonTemplate`,
  `UIPanelCloseButton`, `UIPanelScrollFrameTemplate`, `BackdropTemplate`) are
  defined in live XML. An unknown template is a hard error in `CreateFrame`.
- **Namespaced-away APIs** — `GetActiveTalentGroup`, `GetSpecializationName` and
  `CUSTOM_CLASS_COLORS` are no longer called bare by Blizzard on live, and the
  library does not call them bare either: `GetActiveSpecGroupFor` prefers
  `C_SpecializationInfo.GetActiveSpecGroup` with a `_G.GetActiveTalentGroup`
  fallback, `lib:GetSpecializationName` reads only the built-in table, and the
  class-colour lookup is nil-guarded. All safe.
- **Secret-argument-gated APIs** — `SetTexture`, `SetAtlas`, `SetColorTexture`,
  `SetVertexColor`, `SetText`, `SetFormattedText`, `GetItemInfo`,
  `GetItemInfoInstant` and `SetClampedToScreen` are `AllowedWhenUntainted` on
  live. Every call site passes either a literal or a value from the addon's own
  tables, except the talent-icon `SetTexture`, which was already `pcall`-wrapped.
- **One correction to an earlier claim.** An intermediate sweep reported
  `main.lua`'s bare `GetItemInfo(itemLink)` as a Retail failure, on the grounds
  that Blizzard never calls it bare. That reasoning was wrong: the generated
  `ItemDocumentation.lua` documents `GetItemInfo`, `GetItemInfoInstant` and
  `IsEquippableItem` as **globals** with no enclosing namespace, and FrameXML
  cannot witness engine globals at all -- only FrameXML-defined ones. The bare
  global does exist. The call site is now resolved namespace-first and
  nil-guarded like the one in `gearscore.lua`, so a client exposing neither form
  degrades instead of aborting the hook, but this is hardening, not a fix.

### Load diagnostics

- **A single error in `main.lua` silently disabled the mover, the tooltip pipeline and the overlays, and the UI blamed `/reload`.** `main.lua` is the last file in the toc and ~2900 lines long, and it defines `TacoTip_CustomPosEnable` at the very end. `options.lua`, `gearscore.lua` and `main.lua` itself all call that global. If anything raised at file scope, every one of those call sites took its fallback branch — and the mover's message was *"Tooltip mover is not ready yet. Try /reload."* That advice cannot help, because the cause is a load-time error, not a timing one. This is the signature of the reported Retail failure, and it is now diagnosable instead of guessable:
  - `main.lua` records `TT.LOAD_STAGE` at nine points through its own load and sets `TT.LOAD_OK` at the end.
  - **`/tacotip diag`** prints the version, whether the load completed, the last stage reached, the detected family and interface, and the type of each key global (`TacoTip_CustomPosEnable`, `TT.ApplyTooltipAppearance`, `TT.OpenOptionsPanel`, `TT.RefreshOptionsUI`, `TT.SyncTooltipMover`) plus the GearScore bracket and active locale.
  - The mover's own message now names the stage reached instead of advising a reload that cannot help.
  - `/tacotip diag` also reports which widget surface the client presents — `NineSlice`, `SetBackdrop` and `HasScript("OnTooltipSetUnit")` — because those three facts select the tooltip code paths. Reporting them makes "looks wrong on client X" answerable without guesswork, and the reporting is read-only: running the diagnostic creates no widgets.
  - New in-game `Client:LoadCompleted` and `Client:BackdropTemplateContract` tests, and matching `load_test` assertions for all five clients, so a partial load can never again be invisible offline.

### Testing

- Test suite moved to `Tests/` with its own toc and removed from the shipping toc. A second toc in the addon root would have re-created the double-load.
- New `TacoTip-Client` in-game suite covering detection, flag exclusivity, the legacy alias, the locale registry, override handling and font filtering.
- New `Tests/harness/` — plain-Lua harnesses that load the real addon against a mocked environment, needing no game client: `detect_test.lua`, `locale_test.lua`, `font_test.lua`, `load_test.lua`, `options_test.lua`, `settings_test.lua`, `tooltip_test.lua`.
- New `Tests/harness/run_all.sh` runs the entire matrix in one command — **50 invocations** across all five clients, both `GetBuildInfo` slot layouts, both settings-registration paths, both Pawn states, and two permutations that blank a Blizzard global to prove the file-scope hooks are guarded rather than fatal. It prints the failing invocation names and exits non-zero, so "all harnesses pass" is a single command rather than a list to remember.
- `options_test.lua` builds all four options pages and exercises `RefreshOptionsUI` / `OpenOptionsPanel` on every client **and** every capability permutation: with and without the `Settings` namespace (modern vs legacy `InterfaceOptions_AddCategory` path), without `ColorPickerFrame`, and without LibSharedMedia — including the worst case with all three absent.
- `tooltip_test.lua` asserts the enhancement pipeline actually produces output — GearScore, iLvl and specialization lines for self, other player, hostile NPC and items — across both delivery paths: the `OnTooltipSetUnit` / `OnTooltipSetItem` script hooks used on the Classic family, and the `TooltipDataProcessor` post-calls used on Retail and WoW Forever, including the `data.guid` resolution branch.
- The in-game suite previously drove only the legacy `OnTooltipSetUnit` script path; the `TooltipDataProcessor` branch that Retail actually takes was never exercised, which is how the dead registration shipped.
- The harness now models the **Frame / Region split**: `Texture` and `FontString` widgets do not carry the frame-level methods, because on Retail and WoW Forever a `Texture` is a `Region` and `SetFrameLevel` / `GetFrameLevel` / `SetFrameStrata` / `GetFrameStrata` do not exist on it. Only that verified split is removed — a wider speculative removal would be unverified and would only manufacture false failures. The mock previously handed every widget every method, which is precisely why the `SetFrameLevel` call shipped. With the mock corrected, reverting the guard fails Retail and WoW Forever and still passes TBC Anniversary, matching the reported asymmetry exactly; the same property is asserted for the `HookScript` and `CreateFrame` guards.
- New in-game tests: `Client:TooltipDeliveryPath`, `Client:WidgetTypesAreNotFrameTypes`, `Client:TextureIsARegion` and `Client:CharacterFrameHostExists`. The last two pin the Region/Frame split and the Classic-only frame set per client, so those assumptions cannot be reintroduced silently.
- `Stats:PawnCrossEngineScales` asserted nothing. It passed scale-*looking* strings (`"Classic:WarriorArms"`, `"MrRobot:WarriorArms"`) as `GetScore`'s **guid** argument; `getPlayerGUID` rejected them, so `GetScore` returned at its early-out and the entire scale-name path — the code that shipped the defect — was never run. It asserted only that a nil-guarded early return does not throw, and its name claimed coverage of a "MrRobot" scale that was never actually exercised. Replaced by `Stats:PawnScaleNameContract`, which drives a real player GUID, wraps `PawnGetScaleColor` and `PawnIsScaleVisible` to observe them, and asserts `GetScore` does not raise, visibility is never probed, **every name handed to `PawnGetScaleColor` already exists in `PawnCommon.Scales`**, and that at least one call was actually made so the rest cannot pass vacuously. The existence check — not a hardcoded library name — is the invariant, because the correct name differs by client. Pawn's real behaviour cannot be mocked, so this one has to be asserted in game.
- The tooltip harness models the two talent surfaces **separately**: the Classic family gets `GetNumTalentTabs` and reads the icon from the library's **static** talent table (`CI:GetTalentInfoByClass`), with no `GetInspectSpecialization`; the modern clients get `GetSpecialization` / `GetInspectSpecialization` / `GetClassIDFromSpecID` / `GetNumSpecializationsForClassID`, a `Texture` overlay instead of a `|T` escape, and **no** `GetNumTalentTabs` at all. A single shared mock had been giving the modern clients talent tabs, so the modern talent path was never exercised and its zero output went unnoticed.
- The harness now models **real per-talent ranks** for a two-spec character (group 1 → tab 1 with 21 points, group 2 → tab 2 with 31 points) and asserts the rendered result per group on every client: `[21/0/0]` active and `[0/31/0]` inactive, each carrying an inline `|T` icon. Icon values in the model are deliberately 6-digit fileIDs while ranks are small integers, so the assertion "talent points are small integers, not fileIDs" is what catches a regression of the bug this release fixes.
- It also asserts the active group resolves to 1, that group 1 maps to tab 1 and group 2 to tab 2, and that the Classic family creates no `Texture` overlay, so its rendering path is provably unchanged.
- Two harness defects were found and fixed while doing this, both of which had been masking real gaps: it gave the modern clients talent tabs, so the modern talent path was never exercised; and it wrongly nil'd `GetTalentInfo` / `GetNumTalents` for Titanforge, which zeroed its talent points. Both APIs **do** exist on Titanforge — `GetTalentInfo` plus `TalentInfoQuery`/`TalentInfoResult` are in the generated `C_SpecializationInfo` docs for `classic_titan`, and `GetNumTalents` has 3 real call sites on every Classic branch.
- **`pawn.lua` was never actually executed by four of the five harnesses.** Its
  file-scope `isPawnLoaded` gate returns early unless a Pawn version global or the
  Pawn API exists, and only `settings_test.lua` mocked any of them — so
  `load_test.lua`, `options_test.lua` and `tooltip_test.lua` each loaded the file
  and immediately fell out of it. `load_test.lua` now mocks Pawn on every family.
- **`load_test.lua` now models Pawn's two gated providers per client** and records
  anything written to the chat frame, so the assertion is literally *"the chat frame
  stayed clean"*. Both wrong answers were reintroduced to prove the test bites, and
  each fails on exactly the clients it should: the original `"MrRobot"`-first probe
  fails on the **Classic** family, and a hardcoded `"Classic"` prefix — the fix that
  was shipped first and did not work — passes Classic and fails on **Retail and WoW
  Forever**. A companion check asserts the names actually reached
  `PawnGetScaleColor`, so the chat assertion cannot pass vacuously by never running.
- **The Pawn mock reproduces the *channel*, not an exception.** The real failure
  mode is a chat write, so the mock writes to chat rather than raising; an
  exception-throwing mock would let a bug pass by being swallowed by `pcall`.
- `load_test.lua`'s `C_Timer.After` change was reverted: with the Pawn probe
  removed no test needs to flush a deferred callback, and an unused queue would be
  dead code.
- **The Pawn mock reproduces the API's rejection, not just its returns.** The real
  scale APIs raise for an unknown name; a mock that returned `false` is precisely
  what let a shipped chat-spam defect pass a green suite. `C_Timer.After` in
  `load_test.lua` also had to start recording callbacks instead of discarding
  them, or `_TacoTipPawnReady` would stay `false`, the colour call would be
  skipped, and the scale-name assertion would pass vacuously. This is the fourth
  instance this release of a mock that modelled a return value where the real API
  rejects — after all-methods widgets hid the `Region`/`Frame` split, a no-op
  `hooksecurefunc` hid the unguarded `HookScript`, and mock-inventing
  `CharacterModelFrame` hid the missing frame on Retail.
- `locale_test.lua` covers the Titanforge pin: Titanforge resolves to `zhCN` whatever `GetLocale()` reports, an explicit override still wins on Titanforge, and the other four families continue to follow the client language. `load_test.lua`'s active-locale assertion is family-aware for the same reason.
- `Tests/harness/README.md` documents the mocking invariants that the assertions depend on, so a future mock change cannot silently make a whole file pass for the wrong reason.

#### Settings frame

`options_test.lua` only proved the pages *build*. It never asked whether the
controls were *bound*, so a control wired to the wrong key, a typo'd setting name,
or a setting with no control at all would pass. `settings_test.lua` closes that
gap without hand-maintaining a control-to-key mapping: it drives every control the
build created, diffs `TacoTipConfig` before and after, and asserts that the set of
settings the controls can reach is exactly the set `GetDefaults()` declares. It
runs 20 ways (5 clients × 2 registration paths × 2 Pawn states) and asserts:

- all **66** settings are reachable from a real control, and no control writes a
  key that is not a declared setting;
- every setting is read by at least one runtime file, so nothing is dead weight;
- values survive a save/load round-trip, a missing saved key is backfilled from
  the default, and an out-of-range saved value is clamped rather than accepted;
- **Reset configuration** restores every default (it is located by *behaviour*,
  because labels are localised and Titanforge runs in Chinese — an English string
  match finds nothing there);
- each client uses the right registration API: `Settings.RegisterCanvasLayoutCategory`
  - `RegisterAddOnCategory` + 3 subcategories + `OpenToCategory` on Retail and
  Forever, `InterfaceOptions_AddCategory` (root + 3 children) +
  `InterfaceOptionsFrame_OpenToCategory` on the Classic family, with the two paths
  also cross-checked in the opposite configuration;
- the achievement-points toggle is enabled on Titanforge / Retail / Forever and
  disabled on Classic Era / TBC, and the Pawn toggle is gated on Pawn being
  installed — both asserted from the **default** state, so the gating is verified
  where the user actually meets it;
- no control handler raises an error, and no control reaches the runtime error
  handler.

The options UI turns out to **cascade**: a control is disabled while the setting it
depends on is off, so a single sweep only reaches what is reachable from the
default state. The harness therefore walks the dependency tree in rounds, re-opening
the cascade before each control, with no parent/child table hardcoded. The settings
found gated in the default state are exactly the expected ones — the eight overlay
offsets, `show_gs_items_hs`, `show_guild_rank`, `tooltip_portrait_3d`, the portrait
scale and zoom, and `unlock_info_position`.

Writing it surfaced four defects in the harness itself, each of which had been
masking real coverage: the sweep only looked at *named* widgets, so the nameless
"Reset configuration" button was never clicked (`createOptionsButton` is the one
builder that does not default a global name, matching the Classic reference); the
enable-state test used the `a and b or true` trap, which is always true when the
middle term is false and so marked every disabled widget enabled; `onValueChanged`
was invoked as a method though it is declared `function(value)`, writing the
control itself into the config; and the mock `ColorPickerFrame` took positional
arguments where the real API takes one info table and calls back through
`swatchFunc`, so the colour swatches appeared to bind to nothing. Two further mock
gaps were needed for the buttons to work at all: named frames must become globals
(as they do in WoW) and `xpcall` must exist and route to its handler.

No addon source change was required.

### API audit

A usage-based sweep (not a doc-table lookup) of every UI, unit, item, timer and
namespace API the addon calls, counted against real call sites in each
Blizzard branch, found three genuine cross-client gaps and confirmed the rest:

- `GetNumTalentTabs` **does not exist on WoW Forever or Retail** (3 call-site
  files on each Classic branch, 0 on Forever/Retail). `cacheUnitData` and
  `GetSpecializationIndex` / `GetTalentPoints` all test it before calling, and
  the `elseif` is preceded by the `C_SpecializationInfo.GetInspectSpecialization`
  arm — which exists only on Forever/Retail (0 on the Classic branches). The
  two families therefore dispatch to complementary branches, and neither path
  can reach a missing function.
- `C_SpecializationInfo.GetInspectSpecialization` is modern-only; already
  `pcall`-guarded, because Retail marks it secret-restricted.
- `InterfaceOptions_AddCategory`, `InterfaceOptionsFrame_OpenToCategory` and
  `InterfaceOptionsFrame_Show` have **no** occurrences anywhere in the
  FrameXML source on any branch — they are engine-exposed, not shipped as
  FrameXML, so their presence cannot be confirmed from source either way. The
  legacy options path is therefore covered by the offline harness (which
  exercises it with the namespace absent) rather than by a source check.

---

## [0.7.7] — 2026-09-21

### Universal Cross-Engine Architecture

- **Multi-Engine Client Family Detection (`LibForeverInspector`):**
  - Added runtime engine detection routines: `IsRetail()`, `IsForever()`, `IsWotlk()`, `IsTBC()`, and `IsClassic()`.
  - Registered backward-compatible `LibClassicInspector` alias inside `LibStub` to preserve complete transparency for legacy modules.
  - Client Build Major detection distinguishes Classic Era (1), TBC (2), WotLK (3), WoW Forever (`interfaceVersion >= 16000`), and Retail (`clientBuildMajor >= 10` or `WOW_PROJECT_MAINLINE`).

- **Dynamic Tooltip Hooking Pipeline:**
  - Modern engines (Retail / Forever): Uses `TooltipDataProcessor.AddTooltipPostCall` for unit (`Enum.TooltipDataType.Unit`) and item (`Enum.TooltipDataType.Item`) processing.
  - Classic engines (Classic Era / TBC / WotLK): Uses secure script hooks `GameTooltip:HookScript("OnTooltipSetUnit")` and `OnTooltipSetItem`.
  - Unified unit resolution (`resolveTooltipUnit`) seamlessly handles `TooltipUtil.GetDisplayedUnit(tooltip)`, `tooltip:GetUnit()`, and GUID fallback matching.

- **Adaptive GearScore & Item Level Engine:**
  - Dynamic bracket sizing: 200 for Classic Era, 400 for TBC Anniversary, and 1000 for WotLK, WoW Forever, and Retail.
  - Safe `C_Item.GetItemInfo` / `GetItemInfo` dual-bridge resolution.
  - Uncached equippable item handling with `C_Item.ContinueWithCancelOnItemLoad` and `C_Item.RequestLoadItemDataByID`.

- **Pawn Universal Compatibility:**
  - Dynamic Pawn scale detection supporting modern `"MrRobot:"` scales and legacy `"Classic:"` scales.
  - Dual version gating accepting `PawnLastUpdatedVersion` (Retail/Forever), `PawnClassicLastUpdatedVersion` (Classic), and direct public function signatures.
  - Safe-guarded all score lookups against missing globals or unexpected return values.

- **Cross-Engine Talent Points Resolution:**
  - Audited Blizzard FrameXML UI source (`wow-ui-source`) across all client branches.
  - Implemented `getTalentTabPoints` in `LibForeverInspector` to automatically handle 3-return (1.12 legacy), 5-return (Classic Era / TBC Anniversary / WotLK), and 7-return (`C_SpecializationInfo.GetSpecializationInfo`) layouts without data truncation.
  - Implemented gender-correct specialization names via `UnitSex` and `GetSpecializationInfoByID`.

- **Universal Settings & ColorPicker UI:**
  - Dual settings registration supporting modern `Settings.RegisterCanvasLayoutCategory` / `Settings.RegisterCanvasLayoutSubcategory` and legacy `InterfaceOptions_AddCategory`.
  - Universal color picker bridging modern `ColorPickerFrame:SetupColorPickerAndShow(info)` and legacy `ColorPickerFrame:SetColorRGB(...)` / callback properties.

- **Zero-Allocation Tooltip Pipeline:**
  - Static record pooling via `addLineDouble(...)` and `addLineSingle(...)` with `wipe(pooledTooltipText)` and `wipe(pooledLinesToAdd)` eliminating memory pressure and GC spikes on high-frequency mouseovers.
  - Synchronous visual isolation (`clearTooltipVisuals`) resetting borders, portraits, models, and power bars on every non-unit transition.
  - Integer-floored color codes (`makeColorCode`) preventing float precision formatting issues in modern Lua.

- **Automated In-Game Testing (`/tttest`):**
  - Full 10-suite WoWUnit automated test suite verifying Core, Config, Borders, Portrait, Guild, Stats, Mover, Modules, MinimapAndAnchor, and Lifecycle invariants (162 tests passing).
