# Changelog — TacoTip Extras

All notable changes to TacoTip Extras are documented in this file.

| Version | Date | Summary |
| :--- | :--- | :--- |
| `1.6.1` | `2026-12-31` | **Inspect/Tooltip Hardening, `RankSync` &amp; `RankDB` Consistency, `Cache` 3-Tier Eviction &amp; `RankBrowser` 100k Optimization (`Core.lua`, `Cache.lua`, `RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `Scoring.lua`, `Tooltips.lua`, `Frames.lua`, `RankBrowser.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `MEMORY.md`).** Added `Core.IsFutureDatabaseSchema()` (mirrored to `RankDB.IsFutureDatabaseSchema`, gating `RankDB` writes/pruning/packing on future schemas), fixed `Core.ApplySettings()` calling `RankSync.ApplySettings()`, and stopped `ResolveFactionForGUID` from memoizing transient `MayReturnNothing` misses; upgraded `Cache.lua` to 3-tier eviction (`expired` → `complete` → `pending`) before `publishState` and snapshotted `ReevaluateAll`/`notify`; fixed `RankDB.lua` `StoreGear` partial non-replace `mergeExtraRun`/`mergeExtraRun2`, `Forever` `DefaultRealm` migration, `O(1)` `nameIndex` eviction, 30-day `GetTopRecords` cutoff, and `foreverTrees` pack escaping; hardened `RankSync.lua` (`LE_PARTY_CATEGORY_INSTANCE` `groupChatType`, taint-safe `ChannelFrame.ChannelList:Update` post-hook, inbound `R`/`S`/`T`/`D` `isOwnSender` + `recordIsSameRealm` + 30-day epoch cutoff, `processQueue` dead/restricted drop, `armChannelProbe` dedup, `QueueInspectRecord` deferral on `#sendQueue >= 12`, `pendingCombatQueries` `senderGUID`, `ADDON_RESTRICTION_STATE_CHANGED` restriction gate, and `isOwnSender` `senderGUID` fast-false); hardened `Scanner.lua` (`incomplete == true` rejection, `effectiveItemID` link match, `C_PaperDollInfo.GetTemporaryEnchantmentInfo` fallback, `foreverTreesPending`), `Scoring.lua` (`isFiniteNumber` secret guard), `Tooltips.lua` (fail-closed `IsTooltipType(Unit)`, `onAllTypesPostCall` reset, `canSafelyRefreshUnitTooltip` before `UnitFrame_UpdateTooltip`/`SetUnit` + `pairs(getterArgs)` + `owner` forbidden guard), `Frames.lua` (`IsAddOnLoaded` boolean check), and `RankBrowser.lua` (`CloseGear` `ITEM_DATA_LOAD_RESULT` unregister + `pendingGearItemIDs` clear, `ScrollToTop` / `Toggle` / `RebuildUI` double-`UpdateUI` dedup, `sortEntries` optimization, secret guards). Ships alongside **TacoTip v1.4.3**. |
| `1.6.0` | `2026-12-30` | **Updated `wowlua_ls` Clean Sweep, Secret-Safe `RefreshData()` Guard, UTF-8 Boundary Truncation, Forever `1.60.2` PTR `senderGUID` Hardening &amp; `FindRecordByName` Guild Roster Bridge (`Core.lua`, `Minimap.lua`, `RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Tooltips.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `MEMORY.md`).** Resolved all updated `wowlua_ls` warnings across Extras (`Core.lua` typed `HandleItemDataLoad` / `HandleModifierStateChanged` dispatch, `Minimap.lua` `rawset` namespace assignment avoiding global `Minimap` collision, and `RankBrowser.lua` `GetItemInfo` discard-slot annotation); added `canSafelyRefreshUnitTooltip` in `Tooltips.lua` mirroring core TacoTip's `C_Secrets.ShouldUnitIdentityBeSecret`, `canaccesstable`, `getterName` (`"GetUnit"`/`"GetWorldCursor"`), `getterArgs`, and `tooltipData` (`guid` / `lines[i].unitToken`) guards before `RefreshData()`; updated `RankDB.sanitizeString` to truncate multi-byte UTF-8 strings cleanly at character boundaries without leaving a dangling leading byte; added `RankDB.FindRecordByName` (`nameIndex`, supporting Forever `"FirstName Surname"`, `"Name-Realm"` fallback, and class disambiguation) so core TacoTip's `/tt guild` roster hydrates missing scores from the Extras leaderboard; and threaded `senderGUID` through `RankSync.respondToQuery` so Forever `1.60.2` PTR self-echoed `Q;` queries are skipped even when sender formatting differs. Ships alongside **TacoTip v1.4.2**. |
| `1.5.9` | `2026-12-30` | **Chunk-Packed SavedVariables (`constant table overflow` Fix), Pre-Logout 30-Day Pruning &amp; `RankDB`/`Scanner` Optimization (`RankDB.lua`, `Scanner.lua`, `Core.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`).** Added lossless chunk-packed SavedVariables serialization (`RankDB.PackForSave()` / `RankDB.UnpackOnLoad()` storing 200-row tab/newline-delimited string chunks in `ranksPacked` / `gearPacked` on `PLAYER_LOGOUT`, unpacking on login or lazy first access with timestamp-preserving legacy merge) to prevent Lua 5.1's 262,143 `constant table overflow` error on 65k–100k+ player realms while preserving full 100,000-player capacity and 30-day retention; wired `RankDB.PruneAllRealms()` before packing on `PLAYER_LOGOUT`; removed unused `dishonorableKills`, `lastWeekStanding`, `pvpFlagged`, and `achievements` from `RankDB` and `Scanner` (32-column compact layout with `=` sentinels, omitted redundant `class`/zero defaults, chunk escape fast path, `entryCount` pre-seeding, `BuildSortedIndices` counter pass, and `GetLeaderboard` class-index fast path for faction+class queries). Ships alongside **TacoTip v1.4.1**. |
| `1.5.8` | `2026-12-28` | **Interactive Gear Inspector Popup, ItemID-First Resolution, `RankDB` Peer Gear Sync Fallback, Broader Scanner Persistence &amp; 98.9% Type Coverage (`RankBrowser.lua`, `RankSync.lua`, `Scanner.lua`, `Options.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Scoring.lua`, `Core.lua`, `Cache.lua`, `Frames.lua`, `RankDB.lua`, `Locale/enUS.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `Tests/harness/rankbrowser_test.lua`, `README.md`, `MEMORY.md`, `CHANGELOG.md`).** Upgraded `TacoTipGearPanel` in `RankBrowser.lua` with interactive `rowButtons` (`OnEnter`/`OnLeave` `GameTooltip:SetHyperlink` / `SetItemByID` hover tooltips, Shift-click `ChatEdit_InsertLink`, item icons, alternating row stripes, hover highlights), itemID-first `C_Item.GetItemInfo` / `GetItemInfoInstant` resolution with `ITEM_DATA_LOAD_RESULT` live async refresh, class/GS/iLvl/guild subtitle, Enchant/Gems legend, local persisted `ench`/`gems`/`ils` dot support, a **Sync Gear** button, and 24h stale auto-refresh while preserving the `400x470` geometry and uncolored title pins. Updated `RankSync.respondToGear` to fall back to persisted `RankDB.GetGear` (preserving original `row.t` timestamps and `R;2` / `G` / `D` wire format) when `Scanner.GetFreshRemote` has no live entry. Updated `Scanner.lua` to persist missing `RankDB` gear on same-rev inspect skips, `HandleTalentsReady`, and `seedFromRecent`, and to refresh any open gear popup live via `RankBrowser.RefreshGearForGUID`. Raised `wowlua_ls` workspace type coverage to `98.9%` (`0` errors, `0` non-`unused-function` warnings, `0` first-party LuaLS warnings). Ships alongside **TacoTip v1.3.8**. |
| `1.5.7` | `2026-12-26` | **30-Day Leaderboard Cache, Full 7-Band GearScore Color Scale, Buff Tooltip Isolation, `RankSync` Master Switch Guard &amp; 98.3% Type Precision (`Core.lua`, `Frames.lua`, `Options.lua`, `RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `Scoring.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Locale/enUS.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `Tests/harness/rankbrowser_test.lua`, `README.md`).** Updated `RankDB` leaderboard &amp; gear cache retention from 60 days to **30 days** (`MAX_AGE_DAYS = 30`, `MAX_AGE_SECONDS = 30 * 24 * 3600`); expanded `Scoring.QualityColor` / `Scoring.RankColor` to the full 7-band GearScore palette (Artifact, Legendary, Epic, Superior, Uncommon, Common, Trash) so `GS Rank:` and leaderboard `#` ranks > 3 render across all 7 tiers; fixed buff/aura tooltip bleed-over in `Tooltips.lua` (rejecting non-`Unit` `data.type` and `IsTooltipType(Unit) ~= true`, tightening `GetOwner()` unit fallback against buff buttons with `owner.unit = "player"`, and clearing bindings on `OnTooltipSetSpell` / `TooltipDataProcessor.AllTypes`); made `RankSync` honor the master **Enable addon** switch (`settings.enabled == false` blocks sends, replies, and sync events, and `RankSync.ApplySettings()` clears queued work); and knocked down `wowlua_ls` `inject-field`/`unknown-param-type`/`unknown-return-type` hints (`98.3%` workspace type coverage, `0` errors, `0` non-`unused-function` warnings, `0` runtime `lua-language-server` warnings in first-party shipped files). Ships alongside **TacoTip v1.3.7**. |
| `1.5.6` | `2026-12-26` | **98.1% Workspace Type Coverage, Zero Runtime LuaLS Warnings, Root Contracts &amp; Surfaced Nil/Bounds Guards (`Cache.lua`, `Core.lua`, `Frames.lua`, `Minimap.lua`, `Options.lua`, `RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `Scoring.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Locale/enUS.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`).** Added `TacoTipExtrasSettings`, `TacoTipExtrasTooltipSettings`, `TacoTipExtrasSavedDB`, `TacoTipExtrasRemoteContext`, `TacoTipExtrasSyncSession`, and `TacoTipExtrasValue` contracts, typed `Cache.lua` (`entries`, `listeners` incl. `"clone"`, `accessOrder`, `findOldestEvictionCandidate`, `evictIfNeeded`, `expireIfNeeded`), `Minimap.lua` helpers, `Scanner.lua` remote contexts/`seedQueue`, `RankSync.lua` `deferredInspectMap` (`table<string, { guid: string?, record: table }>`), and eliminated all `incomplete-signature-doc` hints across all Extras modules (`0` `wowlua_ls` errors, `0` non-`unused-function` warnings, `0` runtime `lua-language-server` warnings in first-party shipped files). Fixed surfaced guards in `Core.lua` (`completionText`/`averageText` `metric` nil guard before `.value`, `normalizeSettings` return type), `Cache.lua` (`evictedGUID`, `entry.accessOrder`, `entry.generation`, and `entry.expiresAt` nil/bounds checks), `Minimap.lua` (`normalizeAngle` numeric guard), and `RankSync.lua` (`ingestRecords` return arity). Ships alongside **TacoTip v1.3.6**. |
| `1.5.5` | `2026-12-25` | **Expanded `wowlua_ls` Type Coverage &amp; Surfaced Nil/Return Guards (`Cache.lua`, `Core.lua`, `Frames.lua`, `Minimap.lua`, `Options.lua`, `RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `Scoring.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`).** Added `TacoTipExtrasMinHeap`, completed all missing `@field`/`@param`/`@return` declarations across all 12 runtime modules, corrected `Cache.Begin`'s evicted-GUID return type (`string?`), and fixed surfaced nil/index/type guards across `Frames.lua`, `Tooltips.lua`, `RankSync.lua`, `RankBrowser.lua`, `Scanner.lua`, `TacoTipAdapter.lua`, and `Core.lua`. Ships alongside **TacoTip v1.3.5**. |
| `1.5.4` | `2026-12-24` | **Static Type Safety, `wowlua-ls` Annotations &amp; Nil-Safety Hardening (`Core.lua`, `Cache.lua`, `Scoring.lua`, `RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Frames.lua`, `RankBrowser.lua`, `Options.lua`, `.wowluarc.json`).** Added `@class` definitions (`TacoTipExtrasCacheEntry`, `TacoTipExtrasParsedItem`, `TacoTipExtrasEvalResult`, `TacoTipExtrasRankRecord`, `TacoTipExtrasGearSnapshot`, `TacoTipExtrasSyncProgress`, `TacoTipExtrasOptionCheckButton`, `TacoTipExtrasOptionsPanel`), `@flavor-narrows` on `Core.IsClassicEraClient`/`IsForeverClient`/`IsRetailClient`, and public API `@param`/`@return` annotations across all Extras runtime modules. Hardened nil guards in `Cache`, `Frames.HandleCompatibilityChanged`, `Scoring.Evaluate`, `RankDB.StoreRecord`/`GetLeaderboard`, `RankSync`, `TacoTipAdapter`, `Tooltips`, `Scanner`, `Options`, and `RankBrowser.RefreshGearForGUID`, and cleaned duplicate `"Tests/"` in `TacoTip_Extras/.wowluarc.json`. Ships alongside **TacoTip v1.3.4**. |
| `1.5.3` | `2026-12-22` | **WoW Forever 1.60.2 PTR Interface `16002` & Town Load Optimizations (`TacoTip_Extras.toc`, `Core.lua`, `RankDB.lua`, `Scanner.lua`, `Cache.lua`, `Tooltips.lua`).** Added `16002` to `TacoTip_Extras.toc` alongside `16001` for the WoW Forever 1.60.2 PTR. Raised the zone-in warm-seed slice from 2 to 4 entries per 0.15s (`Core.lua`), memoized the default realm key in `RankDB.getRealmKey` (with `RankDB.ResetRealmKeyCache()`), moved the 4s `RetryUnavailableRemote` cooldown check ahead of inspector reads, replaced `pcall(GetTime)` in `Cache.clock()` with a direct call, and throttled the armed `OnUpdate` tooltip poll to 0.2s. Ships alongside **TacoTip v1.3.3**. |
| `1.5.2` | `2026-12-22` | **WoW Forever 16001/1.60.2 PTR Readiness, Lua 5.1 Upvalue Reduction & Sync/Scoring Hardening (`Core.lua`, `Scanner.lua`, `Scoring.lua`, `Cache.lua`, `RankDB.lua`, `RankSync.lua`, `RankBrowser.lua`, `Options.lua`, `Minimap.lua`, `Tooltips.lua`, `TacoTipAdapter.lua`, `Frames.lua`).** Eliminated the `6.67 Hz` cache-saturation seed spin in `Core.scheduleSeedFromInspector`, updated Forever `selfProfile` derived-stat reads (`GetSpellBonusDamage` schools `2..7`, `UnitResistance` 3rd return, `UnitAttackPower` `negBuff`, `GetUnitSpeed` 1st return `currentSpeed`, combat dirty flush), applied Titan's Grip `0.5` scaling consistently across `Scoring.Evaluate`, fixed `RankSync` `G;` self-echo skipping via `1.60.2` `senderGUID` and combat gear cooldown keys, reduced `RankBrowser.CreateUI()` upvalues (`60/60 -> 41/60`) and fixed the `My Guild` undeclared `Core` crash, hooked and regression-tested `InspectFrame:UnitChanged` (`1.60.2` PTR / Retail), and resolved `Options` `GuildOnlySync`/`reset` overlap plus `/ex sync`. Ships alongside **TacoTip v1.3.2**. |
| `1.5.1` | `2026-12-20` | **Gear on Click, Secret-Safe Item Loads &amp; Warm-Seed Capacity (`RankSync.lua`, `RankBrowser.lua`, `Scanner.lua`, `Tests/harness/load_test.lua`, `Tests/harness/rankbrowser_test.lua`).** Added outbound `RankSync.RequestGear(guid)` (`G;` queries from `RankBrowser.ShowGear`, throttled 20 s per guid and skipped in combat) with live `RankBrowser.RefreshGearForGUID` updates on `D;` receipt, added secret-safe `classifyLoadOutcome` handling for item-load events, and gated `SeedFromInspectorCache` on free cache slots without evicting live rows. Ships alongside **TacoTip v1.3.1**. |
| `1.5.0` | `2026-12-20` | **Deep-Audit Defect Fixes: Cache Eviction Order, `Cache.Count()` Guard, Dead Peak-GS Fallback, Secret-Comparison Guards, Wire Containment &amp; `Options.Refresh` Hot Path (`Cache.lua`, `RankBrowser.lua`, `Core.lua`, `Scanner.lua`, `Tooltips.lua`, `RankSync.lua`, `Options.lua`).** Fixed `Cache.findOldestEvictionCandidate` so the first pass skips active `"pending"` inspections (the documented never-evict-pending-first rule) with the pending-only fallback reachable only when every entry is pending; added `Cache.Count()` over the maintained `entryCount` so `Scanner.SeedFromInspectorCache`'s saturation guard is live instead of checking a nonexistent function; repaired the dead "All-Time Peak" fallback in `RankBrowser.ShowGear`, which read an undeclared global `rankDB` (now `namespace.RankDB`, pcall'd); guarded `Core` (`type(unit) == "nil"` instead of `unit == nil` on `PLAYER_SPECIALIZATION_CHANGED`, plain-boolean proof before the item-load dedupe comparison, `HandleItemDataLoad` through the counted `recordConsumerError` boundary), `Scanner.capturePvPFields` (secrecy test before `unit == ""`), and `Tooltips.tooltipUnit` (`type(data) ~= "nil"` on the tooltip payload); contained the `RankSync` `CHAT_MSG_ADDON` wire handler in a pcall counted as `payloadError`; and removed the per-hover `Options.Refresh()` cost by gating `setEnhancementStatus` on `Options.IsPanelVisible()` (both panels still refresh on `OnShow`; a direct `Refresh()` always syncs). Ships alongside TacoTip `v1.3.0`. |
| `1.4.9` | `2026-12-19` | **Normal-Gameplay CPU Spike &amp; Open-UI Lag Elimination, 60-Day-Eligible Row Counts &amp; `RankSync` Guard (`RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Tooltips.lua`, `Scanner.lua`, `Core.lua`, `README.md`).** Eliminated 10%+ CPU spikes and open-dashboard/leaderboard lag on 42k-row Forever realms: added `RankDB.GetEligibleRowCount()` (O(1) when `cachedIndices` is clean, O(N) non-sorting 60-day-eligible count otherwise) and wired `RankBrowser.AnnounceSyncReceived` (with `IsShown()` gate), `announceScanComplete`, and filtered `dashboard.lua` KPI totals through it instead of full `GetLeaderboard` sorts while keeping `IsScanAvailable() == false`; extracted `renderVisibleRows()` in `RankBrowser.lua` so `OnVerticalScroll` renders 16 rows in O(16) without re-querying `GetLeaderboard`; replaced cold `RankDB.GetTopRecords` `GetLeaderboard` fallback with an O(N) top-K pass (`scheduleIdleRebuild` `30.0s` >10k rows, `lazyRebuildThreshold` up to `1000`); disarmed `Tooltips.onTooltipUpdatePoll` on non-unit tooltips after 1 tick; cached `Scanner` `GetAchievementInfo` stat names (`cachedSelfStatNames`, `180s` interval); throttled `Core` `PLAYER_REGEN_ENABLED` `RequestInspectorSeed` to `15s`; and updated `RankSync.scheduleLiveLeaderboardRefresh` (`8.0s` >500, `20.0s` >10,000, clearing `liveRefreshPending` and returning if `syncSession.active` became true while preserving `notifySyncProgress(true)`). Ships alongside TacoTip `v1.2.9`. |
| `1.4.8` | `2026-12-18` | **WoW Forever Two-Name &amp; Ruleset Realm-ID Support, Cache/Retry/Sync Hardening &amp; Secret-Safety (`Scanner.lua`, `RankSync.lua`, `Core.lua`, `RankDB.lua`, `Frames.lua`, `Tooltips.lua`, `TacoTipAdapter.lua`, `README.md`).** Fixed `SeedFromInspectorCache` post-combat LRU thrashing, same-second `_itemsRev` updates (`seededItemRevs`), and >128 seeding (oldest-first sort so older rows persist and newest 128 stay hot in `Cache`); fixed `REMOTE_ITEM_RETRY_DELAYS` (`{ 0.25, 0.75, 2.05 }`) and added single-chain local `"player"` pending fallback retries (`_fallbackActive`/`_fallbackAttempt`); fixed `specID == 0` re-queue churn and `captureSelfProfile("derived")` double 600-stat sorts with session-validated `preserveExistingStats` (`validatedSelfProfileGUIDs`); added WoW Forever `Realm-<serverID>` fallback keys (`GetRealmID()` / `UnitGUID("player")`, cached in `lastForeverRealmKey`) with GUID-proven `DefaultRealm` migration to separate PvE/RPPvE/PvP/RPPvP ruleset servers when `GetRealmName()` returns `""`; updated `RankSync` (`isOwnSender`, `recordIsSameRealm`) and `Scanner` (`readFormattedUnitName`) for `RegionalUniqueNamesEnabled()` two-name `(firstName, surname)` contracts; wired `RankSync` probe throttle strike-out, exponential backoff (`retries >= 6` eviction), and `PLAYER_REGEN_ENABLED` deferred replay for combat `Q`/`G` requests; memoized `TacoTipAdapter` `runtimeCapabilitiesPresent()` (`1.0s`), hoisted `Core`/`Tooltips` static tables, deduplicated same-tick `ITEM_DATA_LOAD_RESULT` + `GET_ITEM_INFO_RECEIVED`, and added `Core.GetClientFamily()`; closed Forever secret-value comparison-before-guard traps across `Scanner`, `RankSync`, `Frames`, and `Core`; and capped `announcedConsumerErrors` + cleared `dirtyCount`/`dirtyRebuildScheduled` in `forgetRealm`. Ships alongside TacoTip `v1.2.7`. |
| `1.4.7` | `2026-12-17` | **Per-Transport Non-Blocking Sync Queue, Timer-Driven Backoff, Prefix Diagnostics &amp; 100k Index Array Reuse (`RankSync.lua`, `RankDB.lua`, `Core.lua`, `README.md`).** Eliminated cross-transport head-of-line blocking in `RankSync.processQueue` via independent per-transport `retryAfter` deadlines so throttled `CHANNEL` traffic never stalls `GUILD`/`PARTY`/`RAID` sync; replaced the 60 Hz `OnUpdate` backoff busy-wait with `C_Timer.After` wakeups (with `OnUpdate` fallback when `C_Timer` is absent) and fixed fractional token-bucket refill drift; added priority-aware queue eviction at cap 50 (shedding ambient `CHANNEL` / gear payloads before probes, `Q` queries, or `GUILD`/`GROUP` traffic); added `RankSync.GetPrefixStatus()` and `/ex debug` `sync-prefix-registered`/`sync-prefix-result` reporting (`Enum.RegisterAddonMessagePrefixResult`); and updated `RankDB.BuildSortedIndices` to reuse `all`/`alliance`/`horde`/`byClass` arrays via `wipeList` alongside adaptive mega-realm idle rebuild thresholds (`lazyRebuildThreshold`, `12.0s` >10k rows, tooltip-shown defer). Pending in-game verification. |
| `1.4.6` | `2026-12-16` | **100,000-Player Realm Capacity, 15,000-Gear Storage, Zero-Alloc Pruning, 0ms Hover Fallback, Guild-Only Sync & Peak Badges (`RankDB.lua`, `Tooltips.lua`, `Scanner.lua`, `RankSync.lua`, `Options.lua`, `RankBrowser.lua`, `Core.lua`, `README.md`).** Raised `RankDB.MAX_CAPACITY` from `50,000` to `100,000` (~26.4 MB SavedVariables at full cap) and `RankDB.GEAR_MAX_ENTRIES` from `5,000` to `15,000` (~2.25 MiB) after WoW Forever realms reached ~42,000 tracked players; fixed `pruneAllGear` to scale from `RankDB.GEAR_MAX_ENTRIES` instead of `MAX_CAPACITY / 10` (`15,000` on `PruneAllRealms()`, `7,500` on `PruneAggressive()`); eliminated per-row wrapper table allocations in `PruneStaleRecords` and `pruneGearRealm`; added Frame-1 `RankDB` GearScore/iLvl fallback in `Tooltips` while live inspects are in flight; tightened `scheduleBindingRefresh` to wait only the remaining `0.25s` window; hoisted `INTERACTIVE_UNITS` in `Scanner.lua`; added **Guild-Only Sync** (`sync.guildOnly` / `RankSync.SetGuildOnly`) to skip `ttgssync` channel joins and `"CHANNEL"` sends while syncing over `GUILD`/`PARTY`/`RAID`; added a **`My Guild`** quick-filter button in `/ex ranks`; and surfaced **All-Time Peak** GS/iLvl in `RankBrowser.ShowGear`. Ships alongside TacoTip `v1.2.5`. Pending in-game verification. |
| `1.4.5` | `2026-12-15` | **Hover-Frame Sort Elimination, Deferred P2P Inspect Broadcasts, Burst Reduction & Secret-Value Guards (`RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `Core.lua`, `Tooltips.lua`).** Eliminated synchronous `table.sort` freezes on hover (`GetPlayerRank`) and background `Q;` responses (`GetTopRecords`) for realms with `>500` entries using `O(1)`/`O(log N)` binary-search lookups over cached sorted indices with lazy `5.0s` idle rebuilds; deferred non-self `QueueInspectRecord` broadcasts off the hover frame (`2.0s` paced flush, `300s` dedup, combat skip, `#sendQueue >= 12` backpressure) and debounced channel-notice suppression (`1.0s`); added `O(1)` idle early-out in `Scanner.HandleItemDataLoad`, shared `_G.TacoTip_RequestItemDataThrottled` 2.0s item-load deduplication, slower startup seeding (`2` / `0.15s`), and Forever self-profile combat skip + `60s`/`10s` split; hardened `scheduleBindingRefresh` (same-GUID timer reuse, cross-GUID immediate refresh, `FadeOut` cancel); gated `hasVisibleLeaderboardUI()` on `_G.TacoTip_IsExtrasLeaderboardVisible` and coalesced inbound `R`/`S`/`T` UI updates; added `Core.IsSecretValue` guards on `CHAT_MSG_ADDON`/channel filters; used `_G.wipe` in `BuildSortedIndices`; and fixed `RankBrowser` nil-global `Core` fallback, `RankSync` `lastSyncAt` upvalue scope, and `RankDB`/`Scanner` static-analysis warnings. Ships alongside TacoTip `v1.2.3`. Pending in-game verification. |
| `1.4.4` | `2026-12-14` | **Tooltip-refresh trailing debounce (`Tooltips.lua`).** Arrival-driven binding refreshes (local/remote publishes, inbound sync `R` records via `RefreshIfBound`, `RefreshVisible`, Shift-change) funnel through a self-contained 0.25s trailing scheduler in Extras: bursts collapse to one `RefreshData()` 0.25s after the last arrival, an isolated call after a quiet window still refreshes immediately, and the poll driver defers staged generations while a refresh is pending instead of rendering them per tick. The timer fire routes through `refreshBinding`'s existing shown/GUID/fade-out revalidation (no parallel checks), pending timers cancel on binding teardown, and `C_Timer`/`GetTime` absence falls back to immediate refresh. First-show renders stay immediate; no root capability contract added. Ships alongside TacoTip v1.2.1 (root pending-height reserve + debounce). Also adds Tier-1 local-only per-character storage for future/external sources (`Scanner.lua`, `RankDB.lua`): lifetime achievement points (monotonic max), the inactive talent group's triple with its active group, a sanitized Forever tree summary, and a per-slot effective item-level (`ils`) gear run — all SavedVariables-only, never on the `R;2`/`D` wire, never ranked or rendered, and preserved across minimal peer updates. Also adds a Forever-gated self-profile snapshot (`Scanner.lua`, `RankDB.lua`, `Core.lua`): lifetime Statistics by stat ID (names kept for text-valued stats) plus derived attributes, resistances and ratings for your own character, refreshed on achievement, money, stats and equipment events under a 10-second throttle and stored SavedVariables-only under `selfProfile` — never on the wire. |
| `1.4.3` | `2026-12-13` | **Remote gear persistence and local-only dataset enrichment (`Scanner.lua`, `RankDB.lua`, `Core.lua`).** Inspected players' gear rows (item IDs + enchant/gem extras via the shared `buildGearExtras`) now persist into the bounded `RankDB` gear table from `captureRemoteBody` (recent-restore seeds skip the write so restored gear is not re-stamped); `queueRankSync` captures local-only `baseGs`, `inspSpecID`, and active-group `talentPoints` from the inspector cache by record GUID, carried through `RankDB.ValidateRecord` and all three preservation sites — never on the `R;2` wire, never ranked or rendered. `HandleTalentsReady` also enriches when a guild arrives after the initial capture, and `/ex debug` surfaces `async-hover-promotions`. Ships with TacoTip v1.2.0. |
| `1.4.2` | `2026-12-12` | **50,000-player realm capacity and local-only PvP dataset collection (`RankDB.lua`, `Scanner.lua`).** Raised `MAX_CAPACITY` 30,000→50,000 and `GEAR_MAX_ENTRIES` 3,000→5,000 after live realms reached ~28,000 tracked players against the old cap; captures `honorKills`/`dishonorableKills`/`lastWeekStanding` (Classic `GetInspectHonorData` lifetime returns), `honorLevel` (Forever/Retail `UnitHonorLevel`), and `pvpFlagged` (`UnitIsPVP`) as secret-guarded, nil-omitted SavedVariables-only fields — never on the `R;2` wire and never rendered by the leaderboard — with monotonic counter merges so older packets cannot roll them back. |
| `1.4.1` | `2026-12-10` | **30,000-player realm capacity (`MAX_CAPACITY = 30000`, `GEAR_MAX_ENTRIES = 3000`) and backward-compatible website-ready SavedVariables enrichment (`RankDB.lua`, `Scanner.lua`).** Raised the per-realm leaderboard cap to `30,000` and gear cap to `3,000`; added `RankDB.TouchRealmMeta()` (`TacoTipExtrasDB.meta` with `schemaVersion = 2`, `region`, `regionName`, `clientFamily`, `interfaceVersion`, `lastUpdated`); and added optional additive fields on `ranks` (`race`, `sex`, `guildRank`, `potGs`, `comp`, `ench`, `gems`, `firstSeen`, `peakGs`, `peakIlvl`) and `gear` (`ench`, `gems`) while keeping the 13-field `R;2` wire format and leaderboard UI unchanged and preserving enriched fields across minimal sync merges. |
| `1.4.0` | `2026-12-09` | **Major Lua memory & GC optimization pass (`RankDB.lua`, `Cache.lua`, `Tooltips.lua`, `Frames.lua`, `Scanner.lua`).** Eliminated up to ~4.5 MB per `RankDB.BuildSortedIndices` rebuild by replacing 20,000 per-entry lookup sub-tables with reused flat per-realm maps (`overall`, `faction`, `class`), bounded inactive realm derived index caches to 2 realms (`MAX_CACHED_INDEX_REALMS = 2`), and converted `oldestHeap`/`gearOldestHeap` to parallel arrays (`{ ts = {}, guid = {}, n = 0 }`); added zero-clone `Cache.Peek` / `Cache.PeekFresh` and `Cache.Subscribe(fn, true)` read-only fan-out across `Tooltips.lua`, `Frames.lua`, and `Scanner.lua` (preserving deep-clone `Cache.Get` / `Cache.GetFresh` isolation for external callers); and cleared/capped `Scanner.lua`'s `seededRecordGUIDs` at 256 entries on cache eviction. |
| `1.3.9` | `2026-12-09` | **Synced secret-geometry & backdrop hardening (`Core.lua`, `RankBrowser.lua`, `Frames.lua`, `Minimap.lua`, `Options.lua`) and faster remote item retry ladder (`Scanner.lua`) matching TacoTip `v1.1.5`.** Added `Core.SafeBackdropSetupTextureCoordinates` and wired it on `RankBrowser` backdrop frames (`TacoTipRankFrame` and `createBackdropFrame`); guarded secret numbers ahead of `NaN` (`value == value`) and size comparisons in `Frames.isFiniteNumber`, `Minimap.isFinite`/`minimapRadius`, and `Options.measuredTextDimension`/`applyCheckboxHitRect`; and tightened `REMOTE_ITEM_RETRY_DELAYS` to `{0.15, 0.45, 1.20}` while keeping `RETRY_UNAVAILABLE_COOLDOWN = 4.0`, `Cache.MAX_ENTRIES = 128`, and `R;2` wire compatibility unchanged. |
| `1.3.8` | `2026-12-08` | **Class-only Leaderboard at 12k+ realm scale, guaranteed Average iLvl & new-player recording, `RankDB` tooltip class fallback, main `/tt` dashboard leaderboard sync (`TacoTipExtrasShowGear`), and zero field/secret warnings (`Scoring.lua`, `RankDB.lua`, `Scanner.lua`, `RankSync.lua`, `Tooltips.lua`, `RankBrowser.lua`).** Switched leaderboard capture and UI from Spec to Class across all 5 clients while preserving `R;2` wire compatibility; fixed Titan's Grip 2H+OH blocking `averageItemLevel`; lowered `ValidateRecord` minimum iLvl to `0.1` and added `computeFallbackAverageItemLevel` + `TT_GS:GetScore` dual `(gs, ilvl)` fallback so starter-geared/new players always record GS and iLvl cleanly; added iLvl/class preservation & equal-GS backfill in `RankDB.StoreRecord`; added `RankDB.GetRecord(guid)` class fallback in `Tooltips.getRankRow`; and exposed `_G.TacoTipExtrasShowGear` for main TacoTip `v1.1.4`'s upgraded `/tt` dashboard leaderboard. |
| `1.3.7` | `2026-12-08` | **Compact / Compact+Wide tooltip style sync fix (`Core.lua`) and stale `LibClassicInspector` fallback cleanup (`Core.lua`, `Scoring.lua`, `Scanner.lua`, `Tooltips.lua`).** Updated `TacoTipExtrasSyncTooltipStyle` (`syncTooltipStyleFromMain`) so main TacoTip's `Compact/Wide` (`tip_style = 2`) and `Compact` (`tip_style = 3`) presets set `tooltip.mode = "Detailed"` (with `shiftToDetailed = true` and `false` respectively). Unshifted Compact tooltips now render the stacked single-column Detailed layout (`Current GS`, `Potential GS`, `Delta`, `Completion`, `Average iLvl`, `GS Rank: #X [#Y Class]`), while `Wide` (`tip_style = 1`) and Shift-held `Compact/Wide` continue to render 2-column `AddDoubleLine` Wide rows. Removed the retired `LibClassicInspector` fallback library probe from `Core.lua`, `Scoring.lua`, `Scanner.lua`, and `Tooltips.lua`. |
| `1.3.6` | `2026-11-26` | **PvP `ADDON_ACTION_BLOCKED` on the protected channel join, faction-correct leaderboard views for synced players, and a pinned guarantee that Extras never restyles TacoTip's tooltip border (`RankSync.lua`, `Core.lua`, `RankDB.lua`, `Tests/harness/load_test.lua`).** Entering a PvP match triggered `[ADDON_ACTION_BLOCKED] AddOn 'TacoTip_Extras' tried to call the protected function 'UNKNOWN()'` from the `pcall(JoinChannelByName)` in `joinSyncChannel` (`RankSync.lua:324`, called through `joinThenQuery` at `:2229`/`:2328`). `JoinChannelByName` and `LeaveChannelByName` are protected channel operations and an active addon **Chat** restriction (`Enum.AddOnRestrictionType.Chat`) blocks them; a blocked protected call is not a Lua error, so `pcall` cannot contain it. `RankSync` now queries `C_RestrictedActions.IsAddOnRestrictionActive` before either call, skips the join entirely while restricted, ends the session with `reason = "chat_restricted"` and a readable "Sync paused" message, clears the re-sync throttle, and re-drives the sync once `ADDON_RESTRICTION_STATE_CHANGED` reports the restriction lifted (read through a zero-delay timer, because the client documents the predicate as always false during that dispatch). Peer-synced rows now carry a faction: the `R;2` wire has no faction field, so every synced player previously stored `faction = nil` and could never appear in the Alliance or Horde view. `Core.ResolveFactionForGUID` resolves it from `GetPlayerInfoByGUID`'s language-independent English race token with a 4,096-entry memo, `RankDB.ValidateRecord` uses it when the record carries none, and races playable on both factions (Pandaren and friends) stay unranked rather than being guessed into the wrong list. The Extras also pins that it appends tooltip rows without ever calling `SetBackdrop`/`SetBackdropColor`/`SetBackdropBorderColor`/`NineSlice:SetBorderColor` on the shared `GameTooltip`, so TacoTip keeps ownership of the tooltip border. |
| `1.3.5` | `2026-11-25` | **WoW Forever character-window layout fix (`Frames.lua`).** On WoW Forever TacoTip draws GearScore/iLvl in its own stats-pane `foreverStatsFooter`; the Extras character summary is a Classic/Retail paper-doll overlay. Enabling it leased and hid TacoTip's native footer and replaced it with the paper-doll summary, so the Forever character screen lost its native header and looked like the Classic layout. Extras now leaves the Forever character window entirely to TacoTip: no paper-doll block, no view lease, no footer hide. The inspect window and the Classic/Retail character summary are unchanged, and the harness pins that the native footer stays shown with no character lease on Forever. |
| `1.3.4` | `2026-11-18` | **`GS Rank:` delivery hardening, TacoTip `1.0.9` sync, city queue/sort optimizations, and WoW Forever (Camelot) Guild & Spec column fixes (`RankSync`, `Tooltips`, `Scanner`, `RankDB`, `TacoTipAdapter`, `RankBrowser`).** Fixed `RankSync.recordIsSameRealm` with a same-serverID fast-path (`Player-<serverID>-...`), live unit-token precedence, and removed GUID-only `PlayerLocation:CreateFromGUID` false rejections (`Nilable=false`) that dropped bystander and `recent-restore` rows; notified bound tooltips (`Tooltips.RefreshIfBound`) on `RankDB.StoreRecord` writes across `QueueInspectRecord` and inbound `"R"`/`"S"`/`"T"` sync. Synced `Tooltips.lua` with `TacoTip 1.0.9`: added `hooksecurefunc(GameTooltip, "FadeOut", ...)` resurrection guard, switched `refreshBinding` to `RefreshData()` (bailing when `GetPrimaryTooltipInfo()` is `nil`), fixed `RefreshData()` line-count collision (`lastAddedText` check + O(1) `rankRenderState`), forwarded `data.guid` and group tokens in `resolveUnitFromGUID`, and synced combat Shift-to-Detailed suppression. Hardened `Scanner.lua` (Camelot `GetForeverTalentData` talent trees with `specID=0` and polluted class-name healing, `scoringItemLevel` fallback, nil-hole-free `readMetadata`, displaced `slotCache` rescue, multi-item coalescing, transient failure tolerance, cached `PromotePendingRemote`, `RankDB` class fallback), kept `TacoTipAdapter` active on TacoTip `>= 1.0.0` with `show_talents = false`, optimized `RankDB.BuildSortedIndices` to a single sort pass + fixed expired-row lookup dirty flags, and separated `GUILD` and `SPEC` columns cleanly in `RankBrowser.lua`. |
| `1.3.3` | `2026-11-18` | **First-hover `GS Rank:` delivery, cache/queue/retry hardening, realm-gate fix, `slotID` stamping & `"Q"` self-echo suppression (`Scanner`, `RankSync`, `Tooltips`).** Ordered `queueRankSync` before `Cache.PublishComplete`/`transition` and added immediate `RankDB` tooltip fallback + `Tooltips.RefreshIfBound`; fixed `recordIsSameRealm` to call `UnitIsSameServer(unit)` first; wired `sender` into `respondToQuery`/`handlePayload` to skip self-echoed `"Q"` queries (`querySelfSkipped`) and deduplicate multi-transport repeats; implemented `slotID` validation, `temporaryWeaponEffect` masking, and `slotID` stamping in `buildOccupiedSlot`; guarded `captureSlot` against displaced `inspector.lastInspectGUID` buffers; skipped exhausted empty `incomplete` snapshots; kept multi-unit `enqueueAsyncCapture` slices queued with `Scanner.PromotePendingRemote`; deduplicated same-`_itemsRev` active pending captures; tightened `REMOTE_ITEM_RETRY_DELAYS` (`{ 0.25, 0.75, 2.0 }`); and widened `Tooltips.readSourceMeta` recovery across `nil`, `fresh`-backed `stale`, and non-blocked `unavailable` entries. |
| `1.3.2` | `2026-11-17` | **Zero-allocation hover/seed pipeline, live automatic leaderboard updates, 300s timeout recovery, O(1) city-queue hardening, and TacoTip `1.0.7` sync (`Cache`, `Scanner`, `RankSync`, `RankBrowser`, `Frames`, `Core`, `Tooltips`, `TacoTipAdapter`).** Eliminated high-CPU per-frame deep cloning (~330 tables/frame on Forever/Retail hover) and per-slice `SeedFromInspectorCache` clones via scalar `Cache.GetMeta`, zero-closure `xpcall`, `rankLineTimestamp`, and final-listener `Cache.notify` reuse; disarmed `RankSync` `OnUpdate` when `sendQueue` is empty; automated live leaderboard refreshes (`RankBrowser.UpdateUI` + visibility-gated `TacoTip_RefreshExtrasLeaderboardUI`), `TALENTS_READY`/spec-swap/level-up tracking, seeded `"recent-restore"` promotion on live inspect, and throttled group/guild auto-sync; protected active `"pending"` cache entries from eviction; broke the 300s `"item-data-timeout"` deadlock via cooled-down `Scanner.RetryUnavailableRemote` + hover recovery in `Tooltips.lua`; moved `asyncCaptureQueue` and `SeedFromInspectorCache` to O(1) cursors with execution-anchored TTLs and `0.75s -> 2.0s` async item retries; registered `GET_ITEM_INFO_RECEIVED`; aligned `Frames.lua` UI pending expiry (`6s`/`8s`); fixed Mainline/Forever unit-frame re-hover split-second double stats (`Tooltips.lua` `postCallRenderedThisShow` stops `OnShow` from arming `OnUpdate` after `AddTooltipPostCall` + `UnitFrame_UpdateTooltip` trailing lines); and synced `1.0.7` interop (`TacoTipAdapter` recognizes `foreverStatsFooter` on `CharacterStatsPaneScrollBox` alongside `foreverCharStatsBadge`, `Scanner.HandleInventoryReady` skips transient empty `incomplete`+`retryPending` fires until populated, and `Tooltips.lua` resolves non-group player GUIDs via secret-guarded `UnitTokenFromGUID` fallback). |
| `1.3.1` | `2026-11-15` | **MIT License Compliance, Upstream Reference Attribution & v1.3.1 Version Bump.** Added `"Copyright (c) 2026 NS"` alongside `"Copyright (c) 2026 AcidBomb"` under the full MIT License text in `TacoTip_Extras/LICENSE`; credited **[TacoTip GearScore Enhancer](https://www.curseforge.com/wow/addons/tacotip-gearscore-enhancer)** by **NS** in `TacoTip_Extras.toc` (`## Notes`), `README.md`, and `THIRD_PARTY_NOTICES.md`; documented the exact components originating from Enhancer alongside what TacoTip Extras changed and added (delegating base GearScore to `TT_GS`, capability probing for `LibForeverInspector`, Server-Wide Leaderboard + `ttgssync` P2P sync, `/ex` commands, 5-client support, taint/secret hardening, 11 locales, 128-entry cache, and WoW Forever async city pipeline); bumped version to `1.3.1`. |
| `1.3.0` | `2026-11-15` | **TacoTip v1.0.4 Parity & WoW Forever Async City Pipeline: 128-entry cross-reload & combat-recovery leaderboard seeding, Forever background async capture slices, aligned short timeouts, and dense-city Scanner optimization.** Added asynchronous `Scanner.SeedFromInspectorCache(maxSlice)` (driven in `4`-entry `C_Timer.After(0.05)` slices via `Core.RequestInspectorSeed` on `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_ENABLED`, and `RankBrowser.Toggle`, with a single final `UpdateUI()` pass) to evaluate restored/cached `LibForeverInspector` snapshots (including `128` entries in `TacoTipConfig.recentCache` surviving `/reload`), hydrating Extras' tooltip `Cache` and saving missing/older records into `RankDB` with original `savedAt` timestamps and `skipBroadcast = true` so reloads never flood `RankSync` or overwrite newer synced leaderboard entries; added WoW Forever asynchronous background `INVENTORY_READY` capture slices (`2` units per `0.05s` for non-interactive `nameplate*`/`raid*`/`party*` tokens while keeping `mouseover`/`target`/`focus`/`InspectFrame` immediate); raised `Cache.MAX_ENTRIES` from `32` to `128`; lowered `Frames.lua` inspect pending expiry from `8s` to `3s` Forever/Retail (`4s` Classic) and `Scanner.lua` `REMOTE_CONTEXT_TTL` from `30s` to `5s` Forever/Retail (`8s` Classic) with explicit `Cache.PublishUnavailable` cleanup; eliminated idle `handleRemoteItemDataLoad` table allocations/sorts when no remote contexts match during city `ITEM_DATA_LOAD_RESULT` bursts, and surfaced `remote-seeded`, `stale-contexts-pruned`, `async-queue`, and `async-processed` counters in `Scanner.GetDebugState()` and `/ex debug`. |
| `1.2.9` | `2026-11-14` | **Leaderboard save pipeline hardening for hovered & low-level characters, visual Sync Progress Bar (Complete / Failed states), WoW Forever character badge compatibility, and Base Dashboard scrollbar fix.** `Scanner.lua` preserves remote player identity/guild/faction and per-slot item snapshots across async `ITEM_DATA_LOAD_RESULT` reloads if the unit unhovered, falls back to `C_PlayerInfo`/`GetPlayerInfoByGUID` and `LibForeverInspector.GetUnitData`, enforces a minimum positive GearScore floor (`>= 1` when `ilvl > 0`) for low-level players whose formula rounded to `0`, and still queues to `RankDB` when `_itemsRev` matches a fresh cache entry missing from `RankDB`; `LibForeverInspector` caches secret-safe metadata in `cacheUnitData`; `RankDB.StoreRecord` preserves existing `name` (when incoming is `"Unknown"`), `faction`, `specName`, `specID`, `guild`, and `level` on partial sync updates; `RankSync` guards `removeSyncChannelIfMade` to slots `1..4` and adds `RankSync.GetSyncProgress()` / `TacoTipExtrasGetSyncProgress` driving a visual progress bar with green **Complete** and red **Failed** verdicts in `RankBrowser` and the Base TacoTip Dashboard (`options.lua`); `TacoTipAdapter.lua` recognizes `foreverCharStatsBadge` cleanly; fixed the Base TacoTip Dashboard leaderboard scrollbar (`OptionsSliderTemplate` replaced with vertical flat slider matching `cScrollBar`). |
| `1.2.8` | `2026-11-12` | **Inspect `_itemsRev` cache reuse, secret-safe DB & capture hardening, in-place unchanged DB refreshes, complete realm purge, P2P inspect dedup, and proper WoW Forever (`Camelot`) client-identity delegation.** `Scanner.HandleInventoryReady` now reuses fresh `Cache.GetFresh` snapshots when `LibForeverInspector`'s `_itemsRev` and player identity match without re-scanning items (`remoteCacheSkips`); `RankDB.StoreRecord` and `RankDB.StoreGear` refresh timestamps in place when display/sort state or serialized gear IDs are unchanged (preserving `BuildSortedIndices` caches), and `RankDB.PurgeDatabase` now clears both `ranks` and `gear` per realm; `RankSync.QueueInspectRecord` skips re-broadcasting `"up-to-date"` records and deduplicates identical peer broadcasts over 30 seconds; `Core.IsForeverClient()`/`Core.IsRetailClient()` delegate to `LibForeverInspector` (and interface-band fallback) without touching `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE`, fixing Forever vs Retail detection across `Scoring.lua`, `Scanner.lua`, and `Tooltips.lua`; cleared the pre-existing `luacheck` warnings in `Scoring.lua` and `TacoTipAdapter.lua`. |
| `1.2.7` | `2026-11-12` | **Nil-firewall pass across the equipment lifecycle, scoring, tooltips and rank database, and `GetBuildInfo` read at its documented arity.** The equipment lease state is now created on demand and every reader answers instead of indexing a missing context, spec or state: `installEquipmentHook`/`installEquipmentHooks` report `<context>-tacoTip-missing` when TacoTip has not published its table, `captureEquipmentParents`/`captureEquipmentSnapshot` return `inspect-not-loaded` or `character-not-ready`, `validateLeasedObjects` distinguishes `state-missing` from `spec-missing`, `processEquipmentDeferred` skips a context with no state, and `deferEquipmentAction`/`releaseEquipmentLease`/`invalidateEquipmentContext` create the state table rather than assuming one. `Scoring` short-circuits a nil `equipLoc`, a nil `slot` and a non-table completion value, and totals add `(value or 0)`; `Tooltips`, `Frames` and `RankBrowser` split combined nil tests into early returns, gate the secret comparison on `sessionItemLevel` behind `pcall`, drop a stray boolean from `SetText`, and resolve the sort label into a local; `RankDB` rejects an empty sanitized string and guards both `tonumber` conversions in `StoreGear`; `Core` tolerates a nil metadata value; Extras' Options resolves TacoTip's add-on index through `GetNumAddOns`/`GetAddOnInfo` before asking for its `Title`. `GetBuildInfo` is read as the four documented returns in `Core`, `Scanner` and `Scoring` (the phantom seventh-value fallback is gone) and as the sixth in `Tooltips`. No player-visible behaviour change is intended. |
| `1.2.6` | `2026-11-09` | **Client-accurate socket gating, WoW Forever enhancement analysis fix, inspect queue synchronization, ambient scan capture resilience, robust multi-transport sync, real-time leaderboard update feedback, Shaman Blue client restriction, and secret-value immunity.** Sockets are now properly gated to TBC (Classic Anniversary), WotLK (Titanforge), and Retail (`Core.ClientHasSockets()`), recognizing that WoW Forever (Camelot) and Classic Era have no gem sockets in the game world. Fixed the bug where WoW Forever and Classic Era displayed `Enhancement analysis: Unavailable` on player tooltips due to an assumed socket-capability requirement; on socket-free clients, enhancement metrics (Potential GS, Delta, Completion) now evaluate purely based on equipment enchants and scopes. Enabled native `C_Item.GetItemNumSockets` socket detection on TBC and WotLK instead of requiring `GetItemStats` (which is absent in Classic FrameXML), fixing empty-socket potential and completion scoring across TBC Anniversary and Titanforge. `Scanner.lua` now seamlessly falls back to `LibForeverInspector` cached data (`GetUnitData` and `GetInventoryItemMixin`) when unit tokens become unhovered, fixing the bug where stationary or unhovered inspects failed with `remote-identity-changed` and rarely entered the database. `RankSync.lua` now guarantees sync requests broadcast immediately across Group (`PARTY`, `RAID`, `INSTANCE_CHAT`) and `GUILD` without waiting on custom channels, and immediately shares the player's own record. Added real-time visual receipt confirmation (`Sync received: X records`). Restricted the Shaman Blue option exclusively to Classic Era (`Core.IsClassicEraClient()`), hiding it on clients with native blue Shamans. Unlocked equipment enhancement completion tracking for WoW Forever across all character levels (`isForeverClient()`). Hardened `UnitClass`, `GetClassAtlas`, and class/spec icons across `Tooltips.lua` and `RankBrowser.lua` against secret-value comparisons in restricted combat/dungeon contexts. |
| `1.2.5` | `2026-11-08` | **Chat channel stealth & private password security, active Sync Now button, and secret-value resilience.** Hidden sync channel `ttgssync` is now private with a password, completely filtered from all chat frames, suppressed from the Channels window (`ChannelListMixin`) and Chat Settings (`CHAT_CONFIG_CHANNEL_LIST`), and barred from hijacking slots 1-4 via deferred join and `C_ChatInfo.SwapChatChannelsByChannelIndex`. The previously disabled "Scan disabled" button is converted into an active, responsive **Sync Now** button that exchanges peer records across Group, Guild, and Channel without touching the inspect engine. Added comprehensive `issecretvalue` protection on Retail and WoW Forever (Camelot) preventing combat/restricted taint errors. |
| `1.2.4` | `2026-10-30` | **The Extras stops borrowing TacoTip's slash prefix, and the realm scan control is switched off.** `/ex`, `/extras` and `/tte` now belong to the Extras: `/ex` and its two aliases open the add-on's settings, `/ex ranks` (also `/ex lb`, `/ex rank`, `/ex leaderboard`) toggles the leaderboard, `/ex debug` prints the diagnostic snapshot and `/ex help` lists the commands. The old `/ttgs`, `/ttrank`, `/ttranks`, `/ttleaderboard` and `/ttgsdebug` registrations are retired, so the add-on no longer answers on TacoTip's own `/tt` prefix — the multi-word forms never dispatched anyway, because the client looks at only the first whitespace-delimited token. The rank **Scan now** control on the leaderboard footer and the Options page is blocked: it crashed the shared inspect engine, so it now reads **Scan disabled**, is greyed out and disabled, and explains itself on hover, while both progress rails stay hidden. Gear inspection, the Character/Inspect equipment summaries and tooltip scores are unaffected. The locale help text now points at `/ex ranks`, the diagnostic headers read `/ex debug`, and the harness pins the new command family, the retired aliases and the blocked scan control. |
| `1.2.3` | `2026-10-18` | **A shorter label, the class icon where space is tight, and a leaderboard rebuilt from the window up.** The tooltip rank line's label is now `GS Rank:` in every tooltip mode and in all eleven locale files, replacing the long `Gearscore Rank:` and its translations. Detailed and Minimal are otherwise unchanged: the class name inside the brackets still keeps its class colour, between white brackets, with the class-rank number in its ranking colour. Compact replaces that class name with the player's normal class icon — a fixed 14x14 ` | A:<atlas>:14:14 | a` resolved through `GetClassAtlas`, with no class-colour tint — and degrades to the class name if the client cannot resolve the atlas, so the bracket never loses its content. The tooltip now starts in **Detailed** mode on a fresh install (an existing install keeps the mode it saved), and the Extras gains its own **Shaman Blue** option, on by default, so the Shaman class name reads blue in the tooltip, in the character and inspect summary and in the leaderboard row instead of Classic Era's pink — with TacoTip's own Shaman Blue setting still governing it whenever TacoTip is installed. The leaderboard window is **rebuilt as a 900-pixel-wide stack of bands** — title, filter row, summary strip, sort readout, column headers, table, progress rail, footer — showing sixteen players at once, so the "Sorted by" readout no longer sits on the column headers and no two bands can be given the same space; and the **gear panel** that opens on a row click is **opaque again**, because it was created as a plain frame with no template and therefore had no backdrop at all. Retail's interface target advances to 12.1.5 (`120105`). Record timestamps, age cutoffs and last-seen labels now read server time (`GetServerTime`) instead of the local system clock, while the 30-second re-sync throttle stays on monotonic client uptime. The harness now asserts the compact icon markup, the Detailed class colour, and the degraded path. The rank-sync wire path now answers on the transport a query arrived on, never confuses a refused send with delivery, and the leaderboard explains its empty, sorted and unranked states. A final silent-failure audit closes nine more paths where the add-on looked like it was working and was not: the gear panel is closed with the browser and re-rendered after a rebuild instead of showing stale gear, a raising scorer is counted and reported rather than leaving the old verdict in place, the footer's two buttons no longer overlap, the mode dropdown and two leaderboard strings are localized, the options hit rects are re-measured on every refresh, two buttons say which module is missing, a missing rank database says so, and unticking every tooltip field no longer loses the tooltip mode. |
| `1.2.2` | `2026-10-14` | **The rank line reads the way the leaderboard reads.** The tooltip rank line drew its numbers from the raw percentile quality bands, so the best rank in the game rendered purple — purple is the top of the *quality* scale, not the top of a *standing* — while the leaderboard's `#` column badged the same standing gold. The scale now lives in one place, `Scoring.RankColor(rank, total)`, and both surfaces resolve through it: the podium keeps gold/silver/bronze, anyone else inside the top 5% of the pool reads gold, and the rest take the quality bands. The `[` `]` around the class rank are drawn white instead of borrowing the number's colour, so they read as punctuation. `Scoring.RankColor` also corrects an inverted top-5% test inherited from the leaderboard's original `getRankColor` — it compared `place / total >= 0.95`, which painted the *bottom* 5% of a pool gold and the top 5% by percentile; the podium cases happened to hide it, because `#1` matched the separate rank-1 branch first. |
| `1.2.1` | `2026-10-13` | **Sync now asks.** Until this release a client only received what other clients happened to broadcast — which is when their own gear changed — so a fresh install stayed empty until enough people re-geared near it. There is now a query/response protocol (`Q` asks, `S` returns the sender's own record, `T` a short digest of their best), flood-controlled by a 20-second per-client respond interval and a 1–4s random jitter, and sized against the 255-byte addon-message limit. **Click a leaderboard row to open a gear panel** for that player, rendering the cached per-slot items as real item links so the client supplies quality colour and hover tooltips. Slot labels use Blizzard's own `INVTYPE_*` strings, so the panel is translated into languages this add-on has never been translated into. Sync no longer discards records with an empty field: the deserializer used `gmatch("([^;]+)")`, which skips empty fields and therefore rejected every record whose `specName` or `faction` was blank — a routine case, and a silent one. Eleven-language localization (deDE, esES, esMX, frFR, itIT, koKR, ptBR, ruRU, zhCN, zhTW over an enUS source of truth) wired through every user-facing string, following TacoTip's own language setting. Minimap button now opens the leaderboard on left-click and settings on right-click. Options' "Open Server Leaderboard" moved off the description text to the top-right. Rank numbers are coloured by percentile through `Scoring.QualityColor` — a function the leaderboard had always called and that did not exist, so every GearScore and iLvl value had rendered white. Tooltip rank line reads `[#2 Warrior]` with the ranking number coloured by standing and the class name in its class colour. A scan button on both the leaderboard header and the Options page drives one shared scan, with a progress rail fed by the new `Scanner.GetProgress()`. Per-realm capacity raised to 20000 records, measured at ~5.3 MB of SavedVariables. Sync re-driven on login, reload, instance transitions and open-world zoning, throttled to once per 30 seconds. Cross-client hardening folded into this release: legacy `GetAddOnMetadata` fallback in `Core.GetVersion`, guarded `BackdropTemplate`/`KEY_ESCAPE` browser setup, UTF-8-safe truncation and capacity enforcement in `RankDB`, explicit `gs` sorting, lowercase/uppercase equip-location normalization, nil-safe metric-row inserts, guarded adapter color access, and tooltip `AddLine` wrap flag. |
| `1.2.0` | `2026-10-13` | Authorship unified on AcidBomb across LICENSE, TOC metadata, and both in-game credit strings. The login banner now prints "TacoTip Extras" rather than the retired "TacoTip GS Enhancer". | Leaderboard browser upgraded: click-to-sort columns, per-row hover tooltips, specialization icons, Escape-to-close fixed for the Classic family, `/tt lb`, and a labelling pass. |
| `1.1.0` | `2026-10-13` | Leaderboard browser rebuilt: whole-realm ranking with no faction split, opens centred on your own rank, `▲ Top` / `▼ My Rank` navigation, class filter and live search, and a modernized row treatment (class colour bar, podium rank badges, hover highlight, `YOU` marker). Adds a focused offline harness that drives the browser and asserts what it rendered. |
| `1.0.2` | `2026-10-13` | Polish release: renamed the player-tooltip rank label to `Gearscore Rank:`, restyled it to match the add-on's brand palette, recolored Average iLvl values from class colors to GearScore quality colors across tooltips, equipment windows and the server browser, and fixed the leaderboard window not opening from the Options button / slash commands on all clients. |
| `1.0.1` | `2026-10-12` | Server-wide GearScore Rank Browser & P2P Sync Engine (HonorSpy style) in background channel `ttgssync` + GUILD/PARTY/RAID fallbacks, interactive Leaderboard UI (`/tt ranks`, `/ttrank`, `/ttleaderboard`), player tooltip rank line (`Rank: #X (#Y Class)`), and remote inspect equipment scanning deadlock fix across Retail and WoW Forever. |
| `1.0.0` | `2026-10-11` | Initial release of TacoTip Extras companion addon. Full equipment and enhancement auditing, modern retail engine compatibility (variable-length bonus ID item links, 16-slot average item level, CharacterModelScene support), Detailed display mode default, and 100% zero-warning static analysis. |

## [1.6.1] — 2026-12-31

### Future-Schema Safety, `Cache` 3-Tier Eviction &amp; `RankDB` Consistency (`Core.lua`, `Cache.lua`, `RankDB.lua`)

- **Core &amp; Schema Guards (`Core.lua`):** Added `Core.IsFutureDatabaseSchema()` (mirrored to `RankDB.IsFutureDatabaseSchema`), wired `Core.ApplySettings()` to invoke `RankSync.ApplySettings()`, stopped `ResolveFactionForGUID` from memoizing transient `MayReturnNothing` misses, unified `IsClassicFamilyClient`/`ClientHasSockets` via `safeBuildInterface()`, and added primitive fast-paths in `Core.SafeEquals`.
- **3-Tier Cache Eviction (`Cache.lua`):** Upgraded `evictIfNeeded()` to evict `"expired"` (`stale`/`unavailable`) before `"complete"` before `"pending"` entries, prevented `expireIfNeeded` from refreshing LRU access order, evicted before `publishState` in `Cache.Begin`, snapshotted `ReevaluateAll`/`notify`, and added `Core.IsSecretValue` guards in `isPositiveInteger`.
- **`RankDB` Consistency (`RankDB.lua`):** Gated writes, pruning, and packing on `isFutureSchema()`, added `StoreGear` partial non-replace `mergeExtraRun`/`mergeExtraRun2` merging, `Forever` `DefaultRealm` migration, `O(1)` `nameIndex` eviction, 30-day `GetTopRecords` cutoff, `safeServerTime()` clamps, and `foreverTrees` pack escaping.

### `RankSync` Protocol, Channel Hiding &amp; Consumer Hardening (`RankSync.lua`, `Scanner.lua`, `Scoring.lua`, `Tooltips.lua`, `Frames.lua`, `RankBrowser.lua`)

- **`RankSync` Protocol &amp; Taint-Safe UI (`RankSync.lua`):** Fixed `LE_PARTY_CATEGORY_INSTANCE` `INSTANCE_CHAT` routing, replaced `ChannelListMixin` mutation with a taint-safe `hooksecurefunc(ChannelFrame.ChannelList, "Update", ...)` post-hook + `ChatFrameUtil.AddMessageEventFilter`, added inbound `R`/`S`/`T`/`D` `isOwnSender` + `recordIsSameRealm` + 30-day epoch cutoff, `processQueue` dead/restricted drop, `armChannelProbe` dedup, `pendingCombatQueries` `senderGUID` forwarding, `QueueInspectRecord` deferral on `#sendQueue >= 12`, `ADDON_RESTRICTION_STATE_CHANGED` restriction gating, and `isOwnSender` `senderGUID` fast-false.
- **Scanner, Scoring, Tooltips &amp; Frames (`Scanner.lua`, `Scoring.lua`, `Tooltips.lua`, `Frames.lua`):** Rejected `incomplete == true` `INVENTORY_READY` snapshots, verified `effectiveItemID` against `nativeLink`, added `C_PaperDollInfo.GetTemporaryEnchantmentInfo` fallback and `foreverTreesPending` upgrade checks, guarded `Scoring.lua` `isFiniteNumber` with `Core.IsSecretValue`, added fail-closed `IsTooltipType(Unit)` + `onAllTypesPostCall` reset + `canSafelyRefreshUnitTooltip` before `UnitFrame_UpdateTooltip`/`SetUnit` + `pairs(getterArgs)` + `owner` forbidden checks in `Tooltips.lua`, and fixed `Frames.lua` `IsAddOnLoaded` boolean handling.
- **100k Leaderboard Optimizations (`RankBrowser.lua`):** Unregistered `ITEM_DATA_LOAD_RESULT` and cleared `pendingGearItemIDs` on `CloseGear()`, deduped `Toggle`/`RebuildUI` `UpdateUI()` calls via `_onShowUpdated`, removed `tonumber()` churn in `sortEntries`, bumped `scanStatusToken` on status timers, and added secret/token guards (`177/200` Lua 5.1 local slots).

### Tests &amp; Docs (`TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `MEMORY.md`)

- Bumped TacoTip Extras to `v1.6.1` (paired with **TacoTip v1.4.3**), updated `INSTANCE_CHAT` raid broadcast test for `LE_PARTY_CATEGORY_INSTANCE`, added `v1.6.1` regression pins, and synced all documentation.

## [1.6.0] — 2026-12-30

### Secret-Safe `RefreshData()` Guards (`Tooltips.lua`)

- Added hoisted `canSafelyRefreshUnitTooltip(tooltip, unit)` in `Tooltips.lua` mirroring core TacoTip's `refreshUnitTooltip` guards before calling `GameTooltip:RefreshData()`: checks `C_Secrets.ShouldUnitIdentityBeSecret`, `tooltipDataReadable` (`canaccesstable`), `getterName` (`"GetUnit"` or `"GetWorldCursor"`, blocking aura/buff getters), `getterArgs`, and `tooltipData` (`guid` and `lines[i].unitToken`).

### UTF-8 Boundary Truncation &amp; Forever `1.60.2` PTR `senderGUID` (`RankDB.lua`, `RankSync.lua`)

- **Clean UTF-8 Truncation (`RankDB.lua`):** Updated `sanitizeString` to inspect the byte after `maxLen` and walk back past continuation bytes (`0x80..0xBF`) AND the incomplete leading byte (`>= 0xC0`), preventing dangling leading UTF-8 bytes in truncated 24-byte guild names.
- **Forever `1.60.2` PTR `senderGUID` (`RankSync.lua`):** Threaded `senderGUID` through `respondToQuery` into `isOwnSender(sender, senderGUID)` so self-echoed `Q;` queries are skipped reliably even when sender name formatting differs.
- **Guild &amp; Raid Roster Leaderboard Bridge (`RankDB.lua`):** Added `RankDB.FindRecordByName` (`nameIndex`, supporting Forever `"FirstName Surname"` / `"FirstName-Surname"`, `"Name-Realm"` fallback, class disambiguation, and stale-rename protection) so core TacoTip's `/tt guild` and `/tt raid` rosters hydrate missing scores from the Extras leaderboard.

### Updated `wowlua_ls` Clean Sweep (`Core.lua`, `Minimap.lua`, `RankBrowser.lua`)

- Resolved all updated `wowlua_ls` warnings with zero suppressions:
  - `Core.lua`: Typed `itemID, succeeded` and `modKey` before `pcall` dispatch to `Scanner.HandleItemDataLoad` and `Tooltips.HandleModifierStateChanged`.
  - `Minimap.lua`: Used `rawset(namespace, "Minimap", MinimapButton)` to avoid colliding with Blizzard's global `Minimap` frame class.
  - `RankBrowser.lua`: Typed discarded `GetItemInfo` return slots as `any`.

### Tests &amp; Docs (`TacoTip_Extras.toc`, `Core.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `MEMORY.md`)

- Bumped TacoTip Extras to `v1.6.0` (paired with **TacoTip v1.4.2**), added `load_test.lua` regression pins for UTF-8 truncation, `Q;` `senderGUID` self-echo skipping, and `Tooltips.refreshBinding` aura/secret guards, and synced docs.

### PR #28 Review Fixes (`RankDB.lua`, `Tests/harness/load_test.lua`)

- **`RankDB.FindRecordByName` &amp; `StoreGear` Hardening (`RankDB.lua`):** Cleared `nameIndex[realmKey]` on player renames and capacity evictions, continued through alias fallbacks when an exact bucket has no live match, verified `-Realm` suffixes against the selected/local realm before stripping, and added `replace = true` support + equal-timestamp slot/extra consistency in `RankDB.StoreGear` (keeping `RankSync` chunk merges intact).
- **Real-Hook Tooltip Pin (`Tests/harness/load_test.lua`):** Updated the `v1.6.0 Tooltips` test to drive the real `OnTooltipSetUnit` / `OnUpdate` hook and fail explicitly if required APIs are absent.

## [1.5.9] — 2026-12-30

### Chunk-Packed SavedVariables (`constant table overflow` Fix) &amp; Pre-Logout 30-Day Pruning (`RankDB.lua`, `Core.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`, `MEMORY.md`, `CHANGELOG.md`)

- **Chunk-Packed SavedVariables Persistence (`RankDB.lua`):**
  - Fixed Lua 5.1's `constant table overflow` error on login/reload when `TacoTipExtrasDB` exceeded Lua 5.1's 262,143 unique-constant chunk ceiling (~65k–75k+ players stored as nested Lua tables).
  - Added `PACK_FORMAT_VERSION = 1`, `PACK_CHUNK_SIZE = 200`, zero-alloc fast-path string escaping (`escapePackStr`/`unescapePackStr` for `\`, `\t`, `\n`, `\r`, and `escapeSubStr`/`unescapeSubStr` for `foreverTrees`), and lossless 32-field rank and 6-field gear tab/newline encoders &amp; decoders (`encodeRankRow`/`decodeRankRow`, `encodeGearRow`/`decodeGearRow`) with `=` sentinels for `firstSeen`/`peakGs`/`peakIlvl` when equal to `timestamp`/`gs`/`ilvl`, omitted redundant `class` string when derivable from `classID`, omitted zero defaults, chunk-level escape fast path, and `entryCount`/`gearEntryCount` pre-seeding on unpack.
  - Added atomic `RankDB.PackForSave()` (serializing `ranks`/`gear` into 200-row string chunks in `ranksPacked`/`gearPacked` and clearing plain tables) and `RankDB.UnpackOnLoad()` (restoring live tables on login with timestamp-preserving merge when both legacy and packed rows exist for a GUID), plus O(1) lazy `ensureUnpacked()` across `getDB`, `getGearDB`, `GetGear`, `PruneAllRealms`, and `GetMemoryStats`. Reduces 100,000 rank rows + 15,000 gear rows to ~575 Lua string constants while keeping full `100,000`-player capacity.
- **Retired Fields &amp; Hot-Path Optimizations (`RankDB.lua`, `Scanner.lua`):**
  - Removed unused `dishonorableKills`, `lastWeekStanding`, `pvpFlagged`, and `achievements` from `RankDB` and `Scanner` (reducing max live record keys 36→32, trimming Lua 5.1 hash-array buckets on enriched records, and dropping per-scan `UnitIsPVP` calls while preserving `honorLevel` and `honorKills`).
  - Optimized `RankDB.BuildSortedIndices` (counter-based index population instead of `#list` / `ipairs`), `RankDB.GetLeaderboard` (class-index fast path for faction+class queries), localized stdlib hot references, and fixed `pruneGearRealm`'s stale 60-day fallback to `MAX_AGE_DAYS` (`30`).
- **Pre-Logout 30-Day Pruning &amp; Lifecycle Wiring (`Core.lua`):**
  - Wired `RankDB.UnpackOnLoad()` and `TacoTipSyncDBDrainIntoExtras(namespace.RankDB)` in `initialize()` immediately after `initializeDatabase()`, and wired `RankDB.PruneAllRealms()` followed by `RankDB.PackForSave()` in `PLAYER_LOGOUT` so expired >30-day rows are purged before packing to disk.
  - Preserved `TacoTipExtrasDB.schema = 2` and full backward compatibility with legacy plain-table SavedVariables.
- **Tests &amp; Version Sync (`TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`, `MEMORY.md`, `CHANGELOG.md`):**
  - Added lossless 32-field rank + 6-field gear round-trip, `=` sentinel &amp; `classID` reconstruction, `entryCount` pre-seeding, `GetLeaderboard` faction+class fast path, legacy+packed GUID collision merge, `PLAYER_LOGOUT` prune+pack, and 75,000-rank + 15,000-gear Lua 5.1 `loadstring` stress tests in `Tests/harness/load_test.lua` (also updated v1.4.2 PvP &amp; v1.4.4 Tier-1 pins for retired fields, fixed a pre-existing `REALG.C_Timer = of {` typo at line 1214, and removed stray `"of"` in `.luarc.json`).
  - Bumped `TacoTip_Extras` `1.5.8 → 1.5.9` across `TacoTip_Extras.toc`, `Core.lua`, `README.md`, `MEMORY.md`, `CHANGELOG.md`, and `Tests/harness/load_test.lua`.
- **Verification:** `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` (`14/14`), `wowlua_ls check .` (`0` errors, `28` baseline `unused-function` warnings), and `bash Tools/verify_release_extras.sh --worktree` PASS. Ships alongside **TacoTip v1.4.1**.

### PR Review Fixes — Packed-Payload Preservation &amp; Future-Schema Gating (`Core.lua`, `RankDB.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`)

- **Unrecognized Packed Payload Preservation (`RankDB.lua`):** `RankDB.PackForSave()` now leaves an unrecognized-version `ranksPacked`/`gearPacked` payload unchanged even when live rows exist; those rows stay in the plain `ranks`/`gear` tables for a compatible build to merge instead of overwriting the newer payload with only this build's rows. Added live-row preservation coverage for both packed fields alongside the existing empty-live-table test.
- **Future Database Schema Gating (`Core.lua`):** When `futureDatabaseSchema` is true (`TacoTipExtrasDB.schema > 2`), the login prune, init-time `RankDB.UnpackOnLoad()` / SyncDB drain, `SAVED_VARIABLES_TOO_LARGE` aggressive prune, and `PLAYER_LOGOUT` `RankDB.PruneAllRealms()` + `RankDB.PackForSave()` are consistently skipped, preserving unknown fields across a downgrade from a newer-schema release. Supported schemas keep their existing behavior.

## [1.5.8] — 2026-12-28

### Interactive Gear Inspector Popup, ItemID-First Resolution, `RankDB` Peer Gear Sync Fallback, Broader Scanner Persistence &amp; 98.9% Type Coverage (`RankBrowser.lua`, `RankSync.lua`, `Scanner.lua`, `Options.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Scoring.lua`, `Core.lua`, `Cache.lua`, `Frames.lua`, `RankDB.lua`, `Locale/enUS.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `Tests/harness/rankbrowser_test.lua`, `README.md`, `MEMORY.md`, `CHANGELOG.md`)

- **Interactive Gear Inspector Popup (`RankBrowser.lua`):**
  - Added interactive `rowButtons` to `TacoTipGearPanel` with alternating subtle row stripes, hover highlights, 16×16 item icons (`C_Item.GetItemInfoInstant` / `GetItemInfo`), **OnEnter/OnLeave item tooltips** (`GameTooltip:SetHyperlink` for full item links, falling back to `GameTooltip:SetItemByID` across all 5 client families), and **Shift-click chat linking** (`ChatEdit_InsertLink`).
  - Added **ItemID-first resolution** (`resolveGearItemDisplay`, `queryItemInfoByID`, `resolveItemIcon`) so persisted gear rows resolve quality-colored item links, icons, and item levels whenever the client has item data cached, while uncached IDs fall back cleanly to `item:<id>` and trigger `C_Item.RequestLoadItemDataByID` + `ITEM_DATA_LOAD_RESULT` live async panel refresh.
  - Added a **class/GS/iLvl/guild subtitle**, an **Enchant / Gems legend**, local persisted `ench`/`gems`/`ils` dot support (while keeping pure `D;` peer-synced rows dot-free), a **Sync Gear** button (`RankSync.RequestGear`), and automatic background refresh for persisted gear older than 24 hours — while preserving the exact `400×470` geometry and uncolored title pins.
- **Easier Peer Gear Sync (`RankSync.lua`):**
  - Updated `respondToGear` to fall back to persisted `RankDB.GetGear(cleanGuid)` (canonicalized via `RankDB.ParseGearIDs`, preserving the original `row.t` server timestamp on the wire) when `Scanner.GetCurrent()` / `Scanner.GetFreshRemote()` has no live in-memory entry, keeping the `R;2` + `G`/`D` wire format 100% backward-compatible.
- **Broader Scanner Gear Persistence &amp; Live Popup Refresh (`Scanner.lua`):**
  - Added missing `RankDB.GetGear(guid) == nil` persistence in `HandleInventoryReady`'s same-revision cache-skip path, `HandleTalentsReady`, and `seedFromRecent`'s same-revision skip branch.
  - Wired `persistRemoteGear` and self-scan `StoreGear` to call `RankBrowser.RefreshGearForGUID` when a gear row is stored so an open Gear Inspector updates live.
  - Added missing `itemsRev` field to `@class TacoTipExtrasRemoteContext`.
- **Static Type Coverage &amp; Tests (`Tests/harness/rankbrowser_test.lua`, `Tests/harness/load_test.lua`):**
  - Eliminated remaining `unknown-param-type`, `inject-field`, `incomplete-signature-doc`, and `always falsy` `nil` hints across Extras (`98.9%` workspace type coverage, `0` errors, `0` non-`unused-function` warnings, `0` first-party `lua-language-server` warnings).
  - Added regression and feature tests for `rowButtons` hover tooltips, `SetItemByID` fallback, persisted local `ench`/`gems` dots, `syncButton`, and `respondToGear` `RankDB.GetGear` fallback.
- **Verification:** `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` (`14/14`), `wowlua_ls check .` (`0` errors, `28` baseline `unused-function` warnings), `lua-language-server --check` (`0` warnings in first-party shipped files), and `bash Tools/verify_release_extras.sh --worktree` PASS. Ships alongside **TacoTip v1.3.8**.

## [1.5.7] — 2026-12-26

### 30-Day Leaderboard Cache, Full 7-Band GearScore Color Scale, Buff Tooltip Isolation, `RankSync` Master Switch Guard & 98.3% Type Precision (`RankDB.lua`, `Scoring.lua`, `Tooltips.lua`, `RankSync.lua`, `Options.lua`, `Core.lua`, `Frames.lua`, `RankBrowser.lua`, `Scanner.lua`, `TacoTipAdapter.lua`, `Locale/enUS.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `Tests/harness/rankbrowser_test.lua`, `README.md`)

- **30-day leaderboard & gear cache (`RankDB.lua`, `Core.lua`, `README.md`):** Reduced default leaderboard and synced gear cache retention from 60 days to **30 days** (`MAX_AGE_DAYS = 30`, `MAX_AGE_SECONDS = 30 * 24 * 3600`, `RankDB.PruneStaleRecords`, `pruneAllGear`), keeping the 7-day `AGGRESSIVE_MAX_AGE_DAYS` emergency prune for `SAVED_VARIABLES_TOO_LARGE`.
- **Full 7-band GearScore color scale (`Scoring.lua`):** Expanded `QUALITY_BANDS` to the full 7-tier GearScore palette matching `gearscore.lua` (`Artifact`, `Legendary`, `Epic`, `Superior`, `Uncommon`, `Common`, `Trash`) and removed the `fraction >= 0.95` gold override in `Scoring.RankColor` so `#1–#3` keep Gold/Silver/Bronze medals while all ranks `> 3` render across the full 7-band scale in both `GS Rank:` tooltips and the leaderboard `#` column.
- **Buff tooltip bleed-over fix (`Tooltips.lua`):** Updated `tooltipUnit` to reject non-`Unit` `data.type` values and `IsTooltipType(Enum.TooltipDataType.Unit) ~= true`, and required confirmed `Unit` or `IsUnit(ownerUnit)` before using the `GetOwner()` fallback (blocking buff buttons with `owner.unit = "player"`). Hooked `OnTooltipSetSpell` and `TooltipDataProcessor.AllTypes` to call `clearBinding()` immediately when a non-unit tooltip is shown.
- **`RankSync` master switch opt-out (`RankSync.lua`, `Options.lua`):** Added `isAddonEnabled()` (`settings.enabled ~= false`) to gate `rawSend`, `Enqueue`, `BroadcastRecord`, `QueueInspectRecord`, `RequestSync`, `RequestGear`, `respondToQuery`, `respondToGear`, `syncNow`, and `onEvent`. Added `RankSync.ApplySettings()` (wired into `Options.lua`'s `applyAllSettings()`) to release pending `gearQueryGuid` tracking via `releaseGearQuery(guid, false)`, clear `deferredInspectMap` alongside `deferredInspectBroadcasts`, empty all queues, disarm the queue driver, invalidate `syncSession`, and guard `joinThenQuery` on active enabled sessions.
- **Type-precision knockdown (`98.1% → 98.3%`):** Eliminated `inject-field`, `unknown-param-type`, and `unknown-return-type` hints across `Core.lua`, `Scanner.lua` (`capturedSlots`), `Options.lua`, `RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Scoring.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Frames.lua`, and `Locale/enUS.lua`.
- **Tests, version & docs sync:** Updated 30-day and 7-band color pins and added buff-bleed + `RankSync` disabled-mode regression pins in `Tests/harness/load_test.lua` and `Tests/harness/rankbrowser_test.lua`; bumped `1.5.6 → 1.5.7` across `TacoTip_Extras.toc`, `Core.lua`, `Tests/harness/load_test.lua`, `README.md`, and `CHANGELOG.md`.
- **Verification:** `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` (`14/14`), `wowlua_ls check .` (`0` errors, `28` baseline `unused-function` warnings), `lua-language-server --check` (`0` warnings in first-party shipped files), and `bash Tools/verify_release_extras.sh --worktree` PASS. Ships alongside **TacoTip v1.3.7**.

## [1.5.6] — 2026-12-26

### 98.1% Workspace Type Coverage, Root Contracts & Surfaced Nil/Bounds Guards (`Cache.lua`, `Core.lua`, `Frames.lua`, `Minimap.lua`, `RankBrowser.lua`, `RankSync.lua`, `Scanner.lua`, `Scoring.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`)

- **Root `@class` contracts & signature typing:** Defined `TacoTipExtrasSettings` and `TacoTipExtrasSavedDB` (`Core.lua`), `TacoTipExtrasRemoteContext` (`Scanner.lua`), and `TacoTipExtrasSyncSession` (`RankSync.lua`); typed `Cache.lua` internal tables and helpers (`entries`, `listeners`, `clone`, `makeSnapshot`, `makeReadOnlyView`, `findOldestEvictionCandidate`, `evictIfNeeded`, `expireIfNeeded`), `Minimap.lua` geometry/event helpers, and eliminated all `incomplete-signature-doc` hints across all Extras modules.
- **Surfaced runtime & nil/bounds fixes:**
  - `Core.lua`: Guarded `metric` before indexing `metric.value` in `completionText` and `averageText`, and corrected `normalizeSettings` return annotation (`table`).
  - `Cache.lua`: Guarded `evictedGUID`, `entry.accessOrder` (`or 0`), `entry.generation` (`or 0`), and `entry.expiresAt` in `findOldestEvictionCandidate`, `Cache.Begin`, and `expireIfNeeded`, and added `"clone"` to `listeners` mode typing.
  - `Minimap.lua`: Added `type(value) ~= "number"` guard in `normalizeAngle` before `% 360`.
  - `RankSync.lua`: Corrected `ingestRecords` return annotation to `integer, integer` and typed `deferredInspectMap` as `table<string, { guid: string?, record: table }>`.
- **Version & docs sync:** Bumped TacoTip Extras `1.5.5 → 1.5.6` across `TacoTip_Extras.toc`, `Core.lua` diagnostic banner fallback, `Tests/harness/load_test.lua`, `README.md`, and `CHANGELOG.md`.
- **Verification:** `wowlua_ls check .` (`0` errors, `0` non-`unused-function` warnings, `28` `unused-function` warnings, `98.1%` workspace type coverage, `69` classes, `2,303/2,854` functions annotated, `1,236` hidden hints), `lua-language-server --check` (`0` runtime warnings in first-party shipped files), `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` (`14/14`), and `bash Tools/verify_release_extras.sh --worktree` PASS. Ships alongside **TacoTip v1.3.6**.

## [1.5.5] — 2026-12-25

### Expanded `wowlua_ls` Type Coverage & Surfaced Nil/Return Guards (`Cache.lua`, `Core.lua`, `Frames.lua`, `Minimap.lua`, `Options.lua`, `RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `Scoring.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`)

- **Structural & local typing pass:** Added `TacoTipExtrasMinHeap` (`RankDB.lua`), completed missing `@field` declarations on `TacoTipExtrasRankRecord`, `TacoTipExtrasGearSnapshot`, and `TacoTipExtrasOptionsPanel`, completed all `missing-param-annotation` / `missing-return-annotation` / `incomplete-signature-doc` blocks across `Core.lua`, `Frames.lua`, `Minimap.lua`, `RankBrowser.lua`, `RankDB.lua`, and `RankSync.lua`, and annotated local helpers across all 12 runtime modules.
- **Surfaced nil, return-type & index fixes:**
  - `Cache.lua`: corrected `Cache.Begin` return annotation from `integer?` to `string?` (evicted GUID).
  - `Frames.lua` & `Tooltips.lua`: guarded `UnitClass` token checks (`type(unit) == "string"`) and `colorText` / `inlineMetric` nil-safe string handling.
  - `RankSync.lua` & `RankBrowser.lua`: guarded `CLASS_TOKEN_BY_ID[classID]` (`if not classID`) and `CLASS_COLORS[class]` (`class and CLASS_COLORS[class]`), and corrected `RankBrowser.RebuildUI` return type (`Frame?`).
  - `Scanner.lua`, `TacoTipAdapter.lua`, `Core.lua`: tightened nil guards in `captureLevelNumber`, `computeFallbackAverageItemLevel`, `joinCapabilities`, `metricText`, and added explicit `return false` exits in `onInventoryReady`/`onTalentsReady`.
- **Version & docs sync:** Bumped TacoTip Extras `1.5.4 → 1.5.5` across `TacoTip_Extras.toc`, `Core.lua` diagnostic banner fallback, `Tests/harness/load_test.lua`, `README.md`, and `CHANGELOG.md`.
- **Verification:** `wowlua_ls check .` (`0` errors, `6` baseline `unused-function` warnings in Extras, `90.1%` workspace type coverage), `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` (`14/14`), and `bash Tools/verify_release_extras.sh --worktree` PASS. Ships alongside **TacoTip v1.3.5**.

## [1.5.4] — 2026-12-24

### Static Type Safety, `wowlua-ls` Annotations & Nil-Safety Hardening (`Core.lua`, `Cache.lua`, `Scoring.lua`, `RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Frames.lua`, `RankBrowser.lua`, `Options.lua`, `.wowluarc.json`, `TacoTip_Extras.toc`, `Tests/harness/load_test.lua`, `README.md`)

- **Domain classes & flavor narrowing (`Core.lua`, `Cache.lua`, `Scoring.lua`, `RankDB.lua`, `RankSync.lua`, `Options.lua`):** Added `@class` / `@field` definitions (`TacoTipExtrasCacheEntry`, `TacoTipExtrasParsedItem`, `TacoTipExtrasEvalResult`, `TacoTipExtrasRankRecord`, `TacoTipExtrasGearSnapshot`, `TacoTipExtrasSyncProgress`, `TacoTipExtrasOptionCheckButton`, `TacoTipExtrasOptionsPanel`), `@flavor-narrows` on `Core.IsClassicEraClient`/`Core.IsForeverClient`/`Core.IsRetailClient`, and `@param`/`@return` annotations across all exported module functions in `Core.lua`, `Cache.lua`, `Scoring.lua`, `RankDB.lua`, `RankSync.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Scanner.lua`, `Frames.lua`, `RankBrowser.lua`, and `Options.lua`.
- **Surfaced nil-safety fixes (`Cache.lua`, `Frames.lua`, `Scoring.lua`, `RankDB.lua`, `RankSync.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Scanner.lua`, `Options.lua`, `RankBrowser.lua`, `Core.lua`):** Added explicit `not guid` nil guards ahead of `validGUID(guid)` in `Cache`, guarded `contextKey` in `Frames.HandleCompatibilityChanged` and `TacoTipAdapter` equipment surface helpers, guarded `database` in `TacoTipAdapter.acquireLease`, guarded `policy` and `revision` in `Scoring.Evaluate`, guarded `record`, `classFilter`, `searchQuery`, and `guildFilter` in `RankDB.StoreRecord`/`GetLeaderboard`, guarded `reason`/`slotID` in `Options`, guarded `settings.tooltip` in `Tooltips`, tightened `guid`/`itemID`/`cached`/`mixin`/`eName`/`cached.level` nil checks in `Scanner`, guarded `gearEntry` in `RankBrowser.RefreshGearForGUID`, and typed `---@type boolean` / `---@type number?` locals in `Core`, `Scoring`, and `RankSync`.
- **Config, version & docs (`TacoTip_Extras/.wowluarc.json`, `TacoTip_Extras.toc`, `Core.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`):** Removed duplicate `"Tests/"` entry in `TacoTip_Extras/.wowluarc.json`; bumped version `1.5.3 -> 1.5.4` across TOC, `Core.lua` diagnostic banner fallback, `load_test.lua` version pin, README, and CHANGELOG.
- **Verification:** `wowlua_ls check .` (`0` errors, `6` baseline `unused-function` warnings), `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` (`14/14`), and `bash Tools/verify_release_extras.sh --worktree` PASS. Ships alongside **TacoTip v1.3.4**.

## [1.5.3] — 2026-12-22

### WoW Forever 1.60.2 PTR & Town Load (`TacoTip_Extras.toc`, `Core.lua`, `RankDB.lua`, `Scanner.lua`, `Cache.lua`, `Tooltips.lua`)

- **Forever PTR interface `16002` (`TacoTip_Extras.toc`):** `## Interface` now lists `16002` alongside `16001` (`11509, 20506, 38002, 16001, 16002, 120105, 120107`).
- **Zone-in warm-up (`Core.lua`):** `SEED_SLICE_SIZE` 2 → 4 (0.15s per slice unchanged), halving the warm time for restored cache entries (128 entries ≈ 4.8s).
- **RankDB realm-key memo (`RankDB.lua`):** `getRealmKey` caches the default realm key for the session (the unfinished `"DefaultRealm"` placeholder is never cached); `RankDB.ResetRealmKeyCache()` clears the memo and `lastForeverRealmKey`.
- **Retry cooldown ordering (`Scanner.lua`):** `Scanner.RetryUnavailableRemote` checks `retryCooldownAt[guid]` right after the cheap guard and before `inspector.GetUnitData` / `GetCacheStatus`, so a hover inside its 4s cooldown skips both the reads and the cooldown-table prune.
- **Cache clock (`Cache.lua`):** `clock()` calls `GetTime()` directly (all five client families define it) instead of `pcall(GetTime)`; `expireIfNeeded` reads the clock once and reuses it for `updatedAt`.
- **Poll throttle (`Tooltips.lua`):** `onTooltipUpdatePoll` accumulates `elapsed` and runs the change-gate chain at most every 0.2s after the first tick (the client's `TOOLTIP_UPDATE_TIME`), keeping the first tick immediate.
- **Harness:** `TacoTip_Extras/Tests/harness/load_test.lua` resets the realm-key memo around its v1.4.8 realm-swap block and pins the new `16002` TOC interface.

### Known issues / open decisions

- **In-game verification:** Pending on WoW Forever (`16001` / `1.60.2` PTR).

### Automated Verification

- Offline gates: Extras `run_all.sh` (`LUA=lua5.1`), main `run_all.sh` (`lua5.1`), `wowlua_ls check .` (`0` errors, `6` baseline unused-function warnings), and both `--worktree` release verifiers PASS. Ships alongside **TacoTip v1.3.3**.

## [1.5.2] — 2026-12-22

### Scanner, Self-Profile & Core Lifecycle (`Scanner.lua`, `Core.lua`)

- Fixed `Core.scheduleSeedFromInspector` spinning at `6.67 Hz` when `SeedFromInspectorCache` returns `0` seeded entries on a saturated cache.
- Updated `Scanner.captureSelfDerived()` for WoW Forever (`16001`): `GetSpellBonusDamage` loops schools `2..7` (documented single-return shape; the old 2-return mock path is inert), `UnitResistance` prefers the 3rd return (`effectiveResistance`), `GetUnitSpeed` uses the 1st return (`currentSpeed`) for `moveSpeed` (`runSpeed` is a different quantity), and `UnitAttackPower`/`UnitRangedAttackPower` include `negBuff` clamped at `0`.
- Added combat-deferred `selfProfile` dirty tracking (`RequestSelfProfileCapture` + `FlushDirtySelfProfile` on `PLAYER_REGEN_ENABLED`), `HandleTalentsReady` `foreverTrees`/`achievements` enrichment checks, `Scanner.Reevaluate()` generation bump, `C_Item.GetWeaponEnchantInfo` fallback, and `C_Item.GetItemStats` socket capability fallback.
- Checked `WOW_PROJECT_CAMELOT` in `Core.IsForeverClient()`, avoided bulk `rankDB` deep-copy in `schema > 2`, synced `RankSync`/`RankBrowser` in `ResetSettings()`, and wrapped `PLAYER_LOGOUT`/`MODIFIER_STATE_CHANGED` handlers in `pcall`.

### Scoring, Cache, RankDB & RankSync (`Scoring.lua`, `Cache.lua`, `RankDB.lua`, `RankSync.lua`)

- Applied Titan's Grip `0.5` scaling consistently across `baseGS`, `gearScore`, and `delta` in `Scoring.Evaluate` when both hands are occupied and either holds `INVTYPE_2HWEAPON`.
- Added `validGUID` guards across `Cache` getters/setters and bumped `revisionID`/`updatedAt`/`expiresAt` inside `Cache.ReevaluateAll`, so a re-scored entry restarts its freshness window instead of immediately reading stale.
- Invalidated stale per-slot extras (`ench`/`gems`/`ils`) on item change in `RankDB.StoreGear`, added 0-evict break guards to rank/gear heap eviction loops, applied the 60-day cutoff to `GetPlayerRank`'s dirty fast-path, token-guarded `scheduleIdleRebuild`, and cleaned empty `root.meta` entries in `PruneAllRealms`.
- Passed Forever `1.60.2` PTR 10th-arg `senderGUID` from `CHAT_MSG_ADDON` to `RankSync.HandlePayload` and `isOwnSender` (`Q;` and `G;`), keyed combat gear cooldowns by `senderKey .. "\0" .. guid`, stopped counting `"up-to-date"` records as `stored`, deferred `QueueInspectRecord` before stamping dedup, handled `Enum.SendAddonMessageResult.AddOnMessageLockdown` (`11`), released `gearQuery` on `"CHANNEL"` purge, and restored the `channelList`/`zoneChannelList` purge in `suppressChannelFromChat` so the sync channel does not linger in chat tabs.

### UI, Adapter & Frames (`RankBrowser.lua`, `Options.lua`, `Minimap.lua`, `Tooltips.lua`, `TacoTipAdapter.lua`, `Frames.lua`)

- Extracted `buildBrowserFilters`, `buildBrowserHeaders`, `buildBrowserFooterAndProgress`, and `wireBrowserScripts` to reduce `RankBrowser.CreateUI()` from `60/60` to `41/60` Lua 5.1 upvalues; fixed `Core.IsSecretValue` -> `isSecretValue` and guarded `ClearLines`/`Show` in `My Guild`; fixed `OnKeyDown` (`"UP"`/`"DOWN"`/`"ENTER"` + combat-guarded `SetPropagateKeyboardInput` with direct function narrowing), hooked `OnHide` -> `CloseGear()`, matched row tooltip iLvl colors, debounced `guildSearch`, and `pcall`-guarded `GetServerTime`.
- Resolved `Options.lua` `GuildOnlySync`/`reset` overlap, removed the dead 4 Hz `OnUpdate`, and added `/ex sync`.
- Raised `Minimap.lua` `MAX_RADIUS = 140`, guarded `GetFrameLevel`/`GetCenter`, and added `OnHide` drag cleanup; hardened `Tooltips.refreshBinding` (`pcall`/`IsForbidden`/guaranteed `refreshing = false`) and fixed `GS Rank` `"unknown"` class fallback; added 1.0 s `GetEquipmentScoreColor` memo and `objectIsShown` secret guard in `TacoTipAdapter.lua`; and hooked `InspectFrame:UnitChanged` alongside `InspectFrame_UnitChanged` (`1.60.2` PTR / Retail) plus `CharacterModelScene` `frameLevel` in `Frames.lua`; the harness now fires the captured secure hook and asserts the new inspected unit binds (no longer a presence-only check).

### Known issues / open decisions

- **`restrictEnhancementMetricsToLevel70`:** `Scoring.lua` (`enhancementPolicy`) continues to suppress enhancement metrics below level 60 on Forever and outside level 70 on non-Forever clients when `restrictEnhancementMetricsToLevel70` is enabled, matching `TacoTip_Extras/Tests/harness/load_test.lua` Classic Era level-60 pins.
- **In-game verification:** Pending on WoW Forever (`16001` / `1.60.2` PTR) and Retail (`120105` / `120107`).

### Automated Verification

- Offline gates: Extras `run_all.sh` (`LUA=lua5.1`), main `run_all.sh` (`lua5.1`), `wowlua_ls check .` (`0` errors, `6` baseline unused-function warnings), and `Tools/verify_release_extras.sh --worktree` PASS. Ships alongside **TacoTip v1.3.2**.

## [1.5.1] — 2026-12-20

### Gear on Click, Secret-Safe Item Loads & Warm-Seed Capacity (`RankSync.lua`, `RankBrowser.lua`, `Scanner.lua`, `Tests/harness/load_test.lua`, `Tests/harness/rankbrowser_test.lua`)

- **Gear on click (`RankSync.lua`, `RankBrowser.lua`):** the inbound `G;` query was fully implemented (`respondToGear`, the `D;` parser, `ingestGearMessage`, `BuildGearBlob`) but nothing in the addon ever SENT one, so a peer's gear panel stayed "not scanned" forever unless their gear happened to arrive another way.
  - New `RankSync.RequestGear(guid)`: sends `G;<ver>;<id>;<guid>` (the exact shape the inbound parser clamps) through `broadcastToAll` (group/guild/hidden channel, never a whisper) on the normal query-priority `Enqueue` path -- deliberately not the lower-priority `isGear` detail path used by `D` chunks.
  - It validates the guid secret-first (`Core.IsSecretValue` before `type`), rejects empty/over-long guids as `gearBadGuid`, skips in combat as `gearQueryCombatSkipped` (no queueing: a click is not a promise), skips a dead transport as `answerNoTransport`, and coalesces repeats per guid inside a 20 s bounded ring (`gearQueryCoalesced`); each send counts `gearRequested`.
  - The throttle is only held while a query can still go out: each queued transport copy is tracked, and if every copy is dropped (priority eviction, throttle retries exhausted, refused send) the throttle is cleared so the next click retries instead of being coalesced against a query that never left.
  - `RankBrowser.ShowGear` calls it when the panel has neither session slots nor a renderable persisted row -- a parsed-but-empty stored row no longer suppresses the ask -- and never for the local player (secret tests run before the nil test, so a secret GUID cannot raise).
  - `ingestGearMessage` now calls `scheduleLiveLeaderboardRefresh()` plus the new `RankBrowser.RefreshGearForGUID(guid)` after a stored/merged/filled `D;` row, so an open panel fills without being closed and reopened.
  - The answer-side 20 s coalescing is keyed on sender AND guid: one answer no longer suppresses a different peer's answer to the same requester.
  - Harness: new pins for the outbound shape, per-guid coalescing, combat skip, dead transport, bad-guid rejection and the no-whisper rule; the rank-browser outcome-bucket allowlist gained the three new counters.
- **Secret item-load outcome (`Scanner.lua`):** `ITEM_DATA_LOAD_RESULT` / `GET_ITEM_INFO_RECEIVED` can deliver `succeeded` as a secret boolean. Both `Scanner.HandleItemDataLoad` and `handleRemoteItemDataLoad` compared it with `succeeded == false`, which raises on a secret value; the boundary pcall swallowed the error and left the item pending for the session.
  - New `classifyLoadOutcome(v)` returns plain `true`/`false`, or `nil` for secret/non-boolean/unknown, using the existing strong `Core.IsSecretValue` guard (nil checked by `type`, `issecretvalue` pcall'd, a throw read as secret).
  - `nil` is treated as unknown, never as failure: the local path clears the pending item and re-captures so the next capture re-checks; the remote path runs the existing `C_Item.IsItemDataCachedByID` readiness check, and otherwise schedules the normal retry (which fails explicitly when the schedule is exhausted) so a context can never stick.
  - Harness: a pin feeds a secret-marked `succeeded`, asserts no raise and no false `unavailable`, then restores the item cache and clears the context it opened.
- **Warm-seed capacity (`Scanner.lua`):** the seed worklist capped warm candidates at `cacheMax` once per sweep without subtracting entries already in `Cache`, and later slices never re-checked free slots, so `Cache.Begin` (which inserts then evicts) could evict live cached rows.
  - Warm entries are now gated on `cacheMax - Cache.Count()`; `dbNeedsSeed` entries stay eligible but go through the per-slice guard.
  - The slice loop stops before `Cache.Begin` when `Cache.Count() >= Cache.MAX_ENTRIES`, rewinding the cursor so the entry is preserved for the next slice -- EXCEPT for a guid the cache already holds, which `Begin` replaces in place without evicting anyone, so blocking it would stall that row forever.
  - Harness: a pin simulates capacity lost mid-slice (one free slot at worklist build, none at `Cache.Begin`) and asserts zero seeds with remaining work, then that the preserved entry is retried on the next slice.

### Automated Verification

- Offline gates: Extras `14/14` (`LUA=lua5.1`), main `82/82` (`lua5.1`), `wowlua_ls check .` `0` errors / `6` warnings (baseline held), both `--worktree` verifiers PASS. In-game verification pending. Ships alongside **TacoTip v1.3.1**.

## [1.5.0] — 2026-12-20

### Deep-Audit Defect Fixes & Hot-Path Optimization (`Cache.lua`, `RankBrowser.lua`, `Core.lua`, `Scanner.lua`, `Tooltips.lua`, `RankSync.lua`, `Options.lua`)

- **Cache eviction order (`Cache.lua`):** `findOldestEvictionCandidate(false)` treated every entry as eligible, so an active `"pending"` inspection could be evicted ahead of idle rows and the pending-only second pass was unreachable. The first pass now skips `"pending"` entries (the documented never-evict-pending-first rule); the fallback runs only when every entry is pending, so eviction stays bounded at `MAX_ENTRIES = 128`.
- **Live saturation guard (`Cache.lua`, `Scanner.lua`):** `Scanner.SeedFromInspectorCache` tested `Cache.Count()`, which did not exist, so `cacheSaturated` was always false and warm seeding could queue into an already-full cache. `Cache.Count()` now returns the maintained `entryCount` (read-only; cannot drift).
- **Dead peak-GS fallback (`RankBrowser.lua`):** `ShowGear` read `rankDB.GetRecord(...)` where `rankDB` was never declared — always nil, so the persisted `peakGs`/`peakIlvl` fallback never fired. It now reads `namespace.RankDB` (this file's established pattern) through a pcall.
- **Secret-comparison guards (`Core.lua`, `Scanner.lua`, `Tooltips.lua`):** `PLAYER_SPECIALIZATION_CHANGED` used `unit == nil` before any secrecy test (now `type(unit) == "nil"`); the item-load dedupe compared the `succeeded` boolean untested (now proven `type == "boolean"` and plain first, with `HandleItemDataLoad` running through the counted `recordConsumerError` boundary instead of bare); `capturePvPFields` compared `unit == ""` without a secrecy test (now tested first, like its siblings); `tooltipUnit`'s owner branch used `data ~= nil` on the tooltip payload (now `type(data) ~= "nil"`).
- **Wire containment (`RankSync.lua`):** `CHAT_MSG_ADDON` dispatched `handlePayload` bare inside the client's frame script, so one raise in the store/sanitizer/clock path aborted the payload silently. The call is now pcall-contained through the published `RankSync.HandlePayload` and counted as `payloadError` (message kept in `lastRecordRejectedReason`); the success path is unchanged.
- **Tooltip hot path (`Tooltips.lua`, `Options.lua`):** `setEnhancementStatus`/`resetEnhancementStatus` published `Options.Refresh()` on every tooltip render and clear — a dozen checkbox label re-measures per hover with the panel closed. Publishing now gates on the new `Options.IsPanelVisible()`; both panels still refresh on `OnShow`, and a direct `Refresh()` always syncs. No player-visible change.

### Automated Verification

- Offline gates: Extras `14/14` (`LUA=lua5.1`), main `82/82` (`lua5.1`), `wowlua_ls check .` `0` errors / `6` warnings (baseline held). In-game verification pending. Ships alongside **TacoTip v1.3.0**.

## [1.4.9] — 2026-12-19

### Normal-Gameplay CPU Spike & Open-UI Lag Elimination (`RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Tooltips.lua`, `Scanner.lua`, `Core.lua`)

- **60-Day-Eligible Row Counts (`RankDB.lua`, `RankBrowser.lua`):** Added `RankDB.GetEligibleRowCount(realm)` (O(1) when `cachedIndices` is clean, O(N) non-sorting 60-day-eligible count otherwise) and updated `RankBrowser.AnnounceSyncReceived` (with early `rankFrame:IsShown()` gate) and `announceScanComplete` to use it instead of triggering full `GetLeaderboard` sorts on `CHAT_MSG_ADDON` bursts while keeping `IsScanAvailable() == false`.
- **O(16) Leaderboard Scrolling & Mega-Realm Refresh Pacing (`RankBrowser.lua`, `RankSync.lua`):** Extracted `renderVisibleRows()` in `RankBrowser.lua` so `OnVerticalScroll` renders only the 16 visible rows from `lastView`/`lastGsRanks` without re-calling `RankDB.GetLeaderboard`; raised `RankSync.scheduleLiveLeaderboardRefresh` coalescing to `8.0s` (`>500` rows) and `20.0s` (`>10,000` rows), clearing `liveRefreshPending` and returning if `syncSession.active` became true while preserving `notifySyncProgress(true)` at session end.
- **O(N) Cold `GetTopRecords`, Non-Unit Poll Disarm, Cached Stat Names & Combat-Exit Cooldown (`RankDB.lua`, `Tooltips.lua`, `Scanner.lua`, `Core.lua`):** `RankDB.GetTopRecords` uses a single O(N) top-K pass (`sortComparator` + `MAX_AGE_SECONDS` cutoff) on cold/unindexed realms (`lazyRebuildThreshold` up to `1000`, `scheduleIdleRebuild` `30.0s` >10k rows); `onTooltipUpdatePoll` disarms `pollArmed = false` on non-unit tooltips only when `TooltipDataProcessor.AddTooltipPostCall` is hooked (`postCallHooked`); `captureSelfStatistics` caches `GetAchievementInfo` stat names per session (`cachedSelfStatNames`, `180s` interval); and `Core` throttles `PLAYER_REGEN_ENABLED` `RequestInspectorSeed` to `15s` with trailing one-shot coalescing for suppressed combat exits. Ships alongside **TacoTip v1.2.9**.

## [1.4.8] — 2026-12-18

### WoW Forever Two-Name (`firstName`, `surname`) & Multi-Ruleset Realm IDs (`RankDB.lua`, `RankSync.lua`, `Scanner.lua`)

- **Ruleset Realm Separation (`RankDB.lua`):** On WoW Forever when `GetNormalizedRealmName()` and `GetRealmName()` both return `""`, `getRealmKey()` resolves `"Realm-<serverID>"` from `GetRealmID()` (preferred) or `safeUnitGUID("player")` (`^Player%-(%d+)%-`), cached per session in `lastForeverRealmKey` so transient `nil` GUID reads never flip back to `"DefaultRealm"`, separating PvE, RPPvE, PvP, and RPPvP servers. Legacy `"DefaultRealm"` entries migrate cleanly across `ranks`, `gear`, and `selfProfile` (via `getDB`, `getGearDB`, `GetGear`, `getSelfProfileDB`, and `GetSelfProfile`), including all Forever sharded `Player-<shardID>-...` GUID prefixes, merging newer/richer fields (monotonic `peakGs`/`peakIlvl`/PvP/`achievements`, earliest `firstSeen`, slot-level gear merging, and nested `selfProfile` tables) to heal any previously split `DefaultRealm` + `Realm-<id>` SavedVariables and deleting `"DefaultRealm"` so zero legacy rescans ever occur.
- **Zero-Hitch Sync Progress Updates (`RankSync.lua`):** Non-terminal `notifySyncProgress(false)` ticks now invoke lightweight `TacoTip_RefreshExtrasSyncProgress` instead of triggering full `TacoTip_RefreshExtrasLeaderboardUI` rebuilds on every sync stage/received record.
- **Two-Name Contract (`RankSync.lua`, `Scanner.lua`):** Gated strictly on `RegionalUniqueNamesEnabled() == true` (matching `origin/forever` FrameXML), `Scanner.readFormattedUnitName` preserves `"FirstName Surname"`, `RankSync.isOwnSender` matches `"FirstName Surname"`, `"FirstName-Surname"`, and `"FirstName Surname-Realm"` instead of comparing realms against `surname`, and `RankSync.recordIsSameRealm` avoids treating `surname` as `targetRealm` and ignores empty `""` from `GetNormalizedRealmName()`. Classic Era, TBC Anniversary, Titanforge, and Retail keep `(name, realm)` unchanged.

### Cache, Retry & Inspect Pipeline Hardening (`Scanner.lua`, `RankDB.lua`, `Core.lua`, `Frames.lua`)

- **Fixed Post-Combat LRU Cache Thrashing, Same-Second Revisions & >128 Seeding (`Scanner.lua`):** `SeedFromInspectorCache` skips non-`dbMissingOrOlder` warm entries when `Cache` is saturated, tracks `seededItemRevs` in a fixed 512-slot FIFO ring buffer (`seededItemRevOrder`) so same-second `_itemsRev` updates remain eligible without wholesale wipes, keeps all `dbNeedsSeed` entries without truncation, and sorts `eligible` oldest-first when `> 128` so older entries persist into `RankDB` first while the newest 128 remain hot in `Cache`.
- **Fixed Remote & Local Item-Load Retries (`Scanner.lua`):** Extended `REMOTE_ITEM_RETRY_DELAYS` to `{ 0.25, 0.75, 2.05 }` so retry #3 clears the `2.0s` warm cooldown; added a single-chain bounded 3-step fallback timer for `"player"` `"pending"` states tracked outside the replaceable `pendingItems` table (`localFallbackActive`/`localFallbackAttempt`/`localFallbackGeneration`, eliminating multiplying and non-terminating retry chains); fixed `specID == 0` re-queue churn; and eliminated double 600-stat sorts in `captureSelfProfile("derived")` via session-validated `preserveExistingStats` (`validatedSelfProfileGUIDs` in `RankDB.StoreSelfProfile`).
- **Client Family & Cleanup (`Core.lua`, `RankDB.lua`, `Frames.lua`):** Added `Core.GetClientFamily()` so `RankDB.TouchRealmMeta()` populates `meta.clientFamily` on all 5 clients; cleared `dirtyCount`/`dirtyRebuildScheduled` in `RankDB`'s `forgetRealm`; capped `announcedConsumerErrors` at 50 entries; and unregistered `eventFrame` events in `Frames.Shutdown()`.

### P2P Sync, Hot-Path Performance & Forever Secret-Safety (`RankSync.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Core.lua`, `Scanner.lua`, `Frames.lua`)

- **Exponential Backoff Throttle Eviction & Combat-Deferred Replies (`RankSync.lua`):** Wired `noteProbeOutcome` on `"sendThrottle"` / `"sendChannelThrottle"` so `PROBE_MAX_THROTTLE_STRIKES = 3` works, applied exponential backoff (`1.5s`, `3.0s`, `6.0s`, `12.0s`, `12.0s`) with eviction on `retries >= 6`, queued combat `respondToQuery`/`respondToGear` in bounded deduplicated FIFO arrays (`PENDING_COMBAT_REQUEST_CAP = 16`, `PENDING_COMBAT_MAX_AGE = 120s`) replayed on `PLAYER_REGEN_ENABLED` with cooldown-rejected requests retained on a single coalesced `C_Timer.After` retry timer, and slowed combat `scheduleDeferredInspectFlush` polling to `5.0s`.
- **Hot-Path Allocation & CPU Reduction (`TacoTipAdapter.lua`, `Tooltips.lua`, `Core.lua`):** Memoized `runtimeCapabilitiesPresent()` in `auditLease()` for `1.0s` (invalidated on `Initialize`/lease release), reused static policy/unit/class-color option tables, hoisted `isClassColorUsable`, and deduplicated same-tick `ITEM_DATA_LOAD_RESULT` / `GET_ITEM_INFO_RECEIVED` dispatches.
- **Forever Secret-Value Guards (`Scanner.lua`, `RankSync.lua`, `Frames.lua`, `Core.lua`):** Moved `IsSecretValue` checks ahead of string/nil comparisons across `captureHonorLevel`, `capturePvPFlagged`, `unitMatchesRemoteGUID`, `isInteractiveGUID`, `isOwnSender`, `recordIsSameRealm` (`type(verdict) == "nil"`), `respondToGear`, `CHAT_MSG_ADDON`, `validateUnit`, `inspectUnit`, `UNIT_INVENTORY_CHANGED`, and `PLAYER_SPECIALIZATION_CHANGED`.

### Automated Verification (`TacoTip_Extras/Tests/harness/load_test.lua`)

- Added pins for exact `Core.GetClientFamily() == CLIENT`, `RankSync` 5-requeue / 6th-attempt throttle eviction, and Forever `DefaultRealm` → `Realm-<serverID>` per-GUID migration (other servers left untouched, delayed GUID recovery, direct `GetGear`/`GetSelfProfile` migration, newer/richer field merging). Offline gates: Extras `14/14` (`lua5.1`), `verify_release_extras.sh --worktree` PASS.

## [1.4.7] — 2026-12-17

### Per-Transport Non-Blocking Sync & Timer-Driven Backoff (`RankSync.lua`, `Core.lua`)

- **Eliminated Cross-Transport HOL Blocking:** `RankSync.processQueue()` now tracks `transportRetryAfter[chatType]` independently per transport (`GUILD`/`PARTY`/`RAID`/`INSTANCE_CHAT` vs `CHANNEL`) and scans past blocked transports while keeping strict FIFO order within each transport.
- **Timer-Driven Backoff & Exact Token Refill:** Replaced the 60 Hz `OnUpdate` busy-wait during send backoff with exact `C_Timer.After` wakeups (falling back to `OnUpdate` only when `C_Timer` is absent) and eliminated fractional token-bucket refill drift.
- **Priority-Aware Queue Eviction & Prefix Diagnostics:** Cap-50 eviction now drops the oldest lowest-priority message (ambient `CHANNEL` / gear detail) before probes, `Q` queries, or `GUILD`/`GROUP` traffic, and `RankSync.GetPrefixStatus()` + `/ex debug` surface `RegisterAddonMessagePrefix` status without changing `RankSync.GetDebugState()`'s key set.

### 100k-Scale Index Array Reuse & Adaptive Rebuild Coalescing (`RankDB.lua`)

- **Zero-Realloc Sorted Index Arrays:** `RankDB.BuildSortedIndices` now reuses per-realm `all`, `alliance`, `horde`, and `byClass` arrays via `wipeList` instead of allocating fresh 100k-element arrays on every rebuild.
- **Adaptive Mega-Realm Idle Rebuild:** `scheduleIdleRebuild` scales the dirty-batch trigger up to 250 writes (`12.0s` idle delay above 10k rows) and defers rebuilding while `GameTooltip` is visible.

## [1.4.6] — 2026-12-16

### 100,000-Player Capacity, 15,000-Gear Storage & Zero-Alloc Pruning (`RankDB.lua`)

- **Raised Per-Realm Storage Caps:** Increased `RankDB.MAX_CAPACITY` from `50,000` to `100,000` (~26.4 MB SavedVariables at full cap) and `RankDB.GEAR_MAX_ENTRIES` from `5,000` to `15,000` (~2.25 MiB) to accommodate high-population WoW Forever realms already past 42,000 tracked characters.
- **Aligned Gear Prune Cap & Zero-Alloc Pruning:** Fixed `pruneAllGear()` to scale directly from `RankDB.GEAR_MAX_ENTRIES` (`15,000` on `PruneAllRealms()`, `7,500` on `PruneAggressive()`) rather than `MAX_CAPACITY / 10`. Rewrote `PruneStaleRecords()` and `pruneGearRealm()` to avoid allocating per-row wrapper tables on normal prunes (`survivingCount <= cap`) and use flat `guid` array sorting only when over cap.

### 0ms Hover Fallback, Remaining-Window Debounce & Scanner Optimization (`Tooltips.lua`, `Scanner.lua`)

- **0ms Frame-1 `RankDB` Hover Fallback (`Tooltips.lua`):** When `source.state ~= "complete"`, renders cached `RankDB.GetRecord(guid)` GearScore and Average iLvl immediately on Frame 1 (matching `Detailed` + `wide` 2-column pairing, `Detailed` stacked rows, and `Compact` layout) while live inspection completes.
- **Remaining-Window Trailing Debounce (`Tooltips.lua`):** Tightened `scheduleBindingRefresh()` to wait only the remaining portion of the `0.25s` coalesce window (`math.max(0.05, ...)`).
- **Hoisted Lookup Table (`Scanner.lua`):** Hoisted `INTERACTIVE_UNITS` above `isInteractiveGUID` to eliminate per-call table allocation on hover/scanner paths.

### Guild-Only P2P Sync, `My Guild` Filter & Peak Badges (`Core.lua`, `RankSync.lua`, `Options.lua`, `RankBrowser.lua`)

- **Guild-Only Sync Mode:** Added `settings.sync.guildOnly` (default `false`), `RankSync.IsGuildOnly()`, `RankSync.SetGuildOnly(enabled)`, `_G.TacoTipExtrasIsGuildOnlySync`, and an Options checkbox. When enabled, `RankSync` purges queued `"CHANNEL"` sends and skips `JoinChannelByName` / `"CHANNEL"` broadcasts while continuing to sync over `GUILD`, `PARTY`, `RAID`, and `INSTANCE_CHAT`.
- **Leaderboard `My Guild` Filter & Peak Inspector Badge (`RankBrowser.lua`):** Added a `My Guild` quick-filter button with explanatory hover tooltip in `/ex ranks` and surfaced `All-Time Peak` GearScore and Average iLvl inside `RankBrowser.ShowGear`.

## [1.4.5] — 2026-12-15

### Hover-Frame Sort Elimination, Deferred P2P Inspect Broadcasts, Burst Reduction & Secret-Value Guards (`RankDB.lua`, `RankSync.lua`, `Scanner.lua`, `Core.lua`, `Tooltips.lua`)

- **O(1) idle item-load fast path (`Scanner.lua`):** `HandleItemDataLoad` returns `false` immediately when both `pendingItems` and `remoteContexts` are empty.

### Tooltip Debounce, Closed-Dashboard Gating, Secret Guards & GC (`Tooltips.lua`, `RankSync.lua`, `RankDB.lua`)

- **Same-GUID timer reuse & cross-GUID immediate refresh:** `scheduleBindingRefresh()` reuses an already-armed pending timer for the same GUID instead of reallocating closures on bursts, fires immediately when `lastBindingRefreshGUID` changes to a new player, and cancels pending timers in `FadeOut`.
- **Closed-dashboard leaderboard refresh gating:** `hasVisibleLeaderboardUI()` now queries `_G.TacoTip_IsExtrasLeaderboardVisible`, and inbound `R`/`S`/`T` sync handlers route UI updates through `scheduleLiveLeaderboardRefresh()`, preventing 0.20s timers and sync UI rebuilds while `/tt` is closed.
- **Secret-value & table-wipe hardening:** Added `Core.IsSecretValue` guards on `CHAT_MSG_ADDON`, `filterChannelNotice`, `filterChannelChat`, and `ChannelListMixin.AddChatSystemButton`; replaced `pairs()` map-wipe loops in `RankDB.BuildSortedIndices` with `_G.wipe`.
- **Static-analysis & bug fixes (`RankBrowser.lua`, `RankSync.lua`, `RankDB.lua`, `Scanner.lua`):** Replaced `Core.SafeEquals` in `RankBrowser` with `namespace.Core`, moved `lastSyncAt` above `joinThenQuery` in `RankSync` so chat-restricted resets update the local upvalue instead of `_G.lastSyncAt`, and resolved `RankDB` `cast-local-type` and `Scanner` uninitialized/shadowed/`GUIDIsPlayer` warnings.

## [1.4.4] — 2026-12-14

### Tooltip Refresh Debounce (`Tooltips.lua`)

- **Trailing scheduler:** `scheduleBindingRefresh()` owns the debounce. A pending timer cancels and reschedules (trailing edge, 0.25s); a call inside 0.25s of the last refresh schedules trailing; an idle call refreshes immediately and stamps the monotonic `GetTime()` clock. `C_Timer.After` absence or failure falls back to immediate `refreshBinding()`. Superseded callbacks invalidate by generation token, with handle `Cancel()` as best-effort cleanup. The scheduled path returns `true` (accepted); every in-repo caller ignores the return (Scanner/RankSync `pcall` it, Options/Core discard theirs), so no caller behaviour changes.
- **Funnelled drivers:** `localPublished`, `remotePublished`, `Tooltips.RefreshIfBound`, `Tooltips.RefreshVisible` and the Shift-change return now schedule instead of refreshing directly. `ApplySettings` keeps its immediate refresh (user-initiated settings change, not an arrival burst) and first-show renders (`onTooltipSetUnit`, tooltip-data post-call) are untouched and immediate.
- **Poll gate:** while a trailing refresh is pending and a binding exists, `onTooltipUpdatePoll` skips that tick's `renderPlayerTooltip`, so staged generations render once at the trailing fire instead of per poll tick. First-show polls (no binding yet) are never gated.
- **Revalidation, not duplication:** the timer fire calls `refreshBinding()` unchanged — its shown-state, GUID-match and fade-out checks are the stale-fire guard. Pending timers cancel in `clearBinding()` (hide/cleared/fade teardown and `Shutdown` all land there).
- **Secret safety unchanged:** the scheduler compares only plain `GetTime()` numbers (type-tested, NaN-refused) and routes Guid/binding validation through the existing `refreshBinding`/`Core.SafeEquals` path; no new secret comparisons, no `GameTooltip` overrides, no secure attributes.
- **Ships with TacoTip v1.2.1:** root carries its own pending-height reserve + debounce; Extras adds no new root capability or adapter contract. Gates: Extras `load_test` debounce pins (idle-immediate, burst-collapse, nil-info bail, GUID-change bail, poll gate) under lua5.1. Pending in-game verification.

### Tier-1 Local-Only Character Storage (`Scanner.lua`, `RankDB.lua`)

- **Local enrichment fields:** Captures lifetime achievement points (monotonic max), inactive talent-group triple with `activeGroup`, sanitized Forever tree summary (`foreverTrees`), and per-slot effective item-level runs (`ils`) in `TacoTipExtrasDB` — never serialized onto the `R;2`/`D` wire, never ranked or rendered, and preserved across minimal peer merges.

### Forever Self-Profile Snapshot (`Scanner.lua`, `RankDB.lua`, `Core.lua`)

- **Additive `selfProfile` table:** On WoW Forever (`16001`), snapshots lifetime Statistics (by stat ID with sanitized names) and derived character attributes/resistances/combat ratings into `TacoTipExtrasDB.selfProfile` under a 10-second throttle — SavedVariables-only, never on the wire.

## [1.4.3] — 2026-12-13

### Remote Gear Persistence (`Scanner.lua`)

- **Inspected gear now persists:** `captureRemoteBody` writes the inspected player's gear blob (item IDs) plus enchant/gem extras into `RankDB.gear` via `StoreGear` before `PublishComplete`, mirroring the self-scan path. Enchant/gem extraction is factored into one shared `buildGearExtras(revision)` used by both paths, so self and remote rows encode identically. Guardrails match the self path: `pcall`-swallowed, `StoreGear` enforces the per-realm cap, the stale-stamp refusal, and the future-t clamp. `recent-restore` seeds skip the write. Previously remote gear lived only in the session `Cache` and was lost on `/reload` unless a peer broadcast it.
- **Guild enrichment after capture:** `Scanner.HandleTalentsReady` now also re-queues the record when the talent-ready meta carries a guild the stored record lacks (previously a guild learned only via `TALENTS_READY` never landed if the record's other fields were already complete); the same guild clause exists in the `HandleInventoryReady` cache-skip upgrade check.

### Local-Only Dataset Fields (`Scanner.lua`, `RankDB.lua`)

- **`baseGs`:** the unenhanced GearScore (`metrics.baseGS`, complete-only, secret-guarded) captured in `queueRankSync` like `potGs`; sanitized in `ValidateRecord`, preserved across minimal sync updates at all three merge sites.
- **`inspSpecID`:** the inspected unit's spec ID from the inspector cache, keyed by the record GUID. Deliberately separate from the wire/class-only `specID` (1.3.8 invariant): records stay class-only (`specName = ""`, `specID = 0`) and the inspected spec lives only in this local-only field. Zero/absent normalizes to nil.
- **`talentPoints`:** a strict 3-entry non-negative integer triple (active group) from the inspector cache; nil when unknown so minimal peer rows stay byte-cheap. Validated by `nonNegativeTriple` (rejects non-numbers, NaN, infinities, negatives; floors positives).
- **Wire contract unchanged:** `RankSync`'s `R;2` builder selects its 13 fields only — `baseGs`, `inspSpecID`, and `talentPoints` never serialize (pinned: `potGs`/`baseGs` absent from `RankSync.lua`), and no ranking, dedup, or render path reads them.

### Trace Fixes (`Scanner.lua`, `RankDB.lua`, `Core.lua`, `TacoTipAdapter.lua`, `Frames.lua`)

- **Talent/spec enrichment lands:** both upgrade gates (`HandleTalentsReady`, same-rev skip) now re-queue when the inspector cache supplies `talentPoints`/`inspSpecID` the stored row lacks (supply-checked, so Classic — whose cache never carries `inspSpecID` — does not re-queue forever).
- **slotCache pair coherence:** a fresh item ID is no longer cached with the previous attempt's link (that mismatch was fatal instead of pending).
- **Equal-stamp gear extras:** `StoreGear` applies sanitized `ench`/`gems` on the equal-timestamp branch too, where they were previously dropped.
- **Secret ordering in PvP capture:** `present`/`lifetimeRank`/arena-rating reads route through `plainCountNumber` and boolean secret tests before any comparison.
- **Equipment lease failure releases instead of abandoning:** a failed visibility refresh now goes through the normal release/restore path (abandoning left TacoTip's leased objects hidden for the session); rollback success is propagated from `hideRecordsAtomic` and the acquire path makes a full-restore attempt before abandoning.
- **Frames bind retries:** `bound` latches only once the live `OnShow` hook is installed (per-hook flags, failed hooks retry on re-bind), and frame creation is contained (a failed create hides and clears the partial block instead of leaving it visible).
- **Diagnostics completeness:** `/ex debug` now emits `remote-cache-skips`, `async-queued`, and the whole gear-sync outcome family (`gearStored/Stale/Refused/BadGuid/NoData/Coalesced`, `querySelfSkipped`); the talents-ready registration failure is recorded via `guarded()` like the inventory one. Frames' Forever identity check fails closed on a raising probe.

### Diagnostics & Tests

- **Hover promotions counted:** `asyncHoverPromotions` increments at both promotion sites (interactive inventory-ready bypass and `PromotePendingRemote`), surfaced in `Scanner.GetDebugState()` and the `/ex debug` emit (`async-hover-promotions=`).
- **Seed queue stays a proper sequence:** `SeedFromInspectorCache` no longer nils processed slots — the remaining-count and cursor guards read `#queue`, which is undefined with nil holes and could report 0 with live entries still queued, discarding the rest of the sweep.
- **Async drain queue stays a proper sequence:** `drainAsyncCaptureQueue` no longer nils processed slots either — with holes, `#asyncCaptureQueue` can report short of the head and the reset branch discards still-queued background captures (their cache entries sat `pending` forever, unprocessed and uncounted). Found by the repaired v1.3.0 slice pin below, which now runs for real.
- **Dead test gate repaired:** the v1.3.0 Forever background-slice block (remote-gear persistence, talent-field pins, hover promotion) gated on `CLIENT_PROFILE.isForever`, a field that does not exist — it had never executed in any variant. It now gates on `CLIENT == "forever"`, the harness timer mock records dropped callbacks so the block can flush the stale drain the way the real client would, and the block's pins use the namespace `RankDB` handle instead of an undefined global. Secret-ordering hardening rides along: secrecy is tested before comparison/index in the new extraction and in `nonNegativeTriple` (with a 9999 cell cap), the Forever group-1 talent fallback is honored, and remote gear persistence stamps recent-restores at their original `savedAt` instead of skipping the write (an unstamped `t=0` write is now refused).
- **Harness repairs (test-side, production-verified):** the v1.3.2 timeout-recovery block now mocks the full documented `C_Item.GetItemInfo` tuple (`Scanner.readMetadata` indexes equipLoc at return 9 — a 5-value mock read as permanently pending item data) and supplies a positive `GetTime` clock so the production cooldown (which intentionally fails open at `now <= 0`) is genuinely exercised; `HandleTalentsReady` pin updated to the class-only record shape with `inspSpecID == 71`. A production defect the repaired pin exposed — `queueRankSync` sampled `GetUnitData` with an undefined `lookupUnit` variable, so `inspSpecID`/`talentPoints` never populated — is fixed by keying on the record GUID.
- Gates: `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` 14/14 PASS, `wowlua_ls check .` 5 warnings / 0 errors, `verify_release_extras.sh --worktree` PASS. Pending in-game verification.

## [1.4.2] — 2026-12-12

### 50,000-Player Realm Capacity (`RankDB.lua`)

- **Cap raise (`RankDB.lua:38,59`):** `MAX_CAPACITY` 30,000 → 50,000 and `GEAR_MAX_ENTRIES` 3,000 → 5,000. Live realms reached ~28,000 tracked players against the old ceiling, so the cap itself had become the eviction pressure. The login prune follows `MAX_CAPACITY` and the gear prune its tenth, so both scale together; the `SAVED_VARIABLES_TOO_LARGE` aggressive prune (7-day age, half-cap) is unchanged as the safety valve if a client ever refuses the ~13.2 MB file.

### Local-Only PvP Dataset Collection (`Scanner.lua`, `RankDB.lua`)

- **Classic lifetime honor stats (`Scanner.capturePvPFields`, third return):** `GetInspectHonorData`'s documented returns (Blizzard `InspectHonorFrame.lua`) give `lastweekStanding` (9th), `lifetimeHK` (10th), and `lifetimeDK` (11th) alongside the already-captured lifetime rank. Stored as `lastWeekStanding`, `honorKills`, and `dishonorableKills`.
- **Modern honor level (`Scanner.captureHonorLevel`):** `UnitHonorLevel` (Forever/Retail documented returns; absent on Classic) stored as `honorLevel`.
- **PvP flag snapshot (`Scanner.capturePvPFlagged`):** `UnitIsPVP` stored as `pvpFlagged` (1/0) on every family.
- **Secret safety:** every new read is `pcall`-wrapped with the token secrecy-tested before the call (`SecretArguments = "AllowedWhenUntainted"` on Forever/Retail) and the answer secrecy-tested before any comparison or arithmetic (`plainCountNumber`); a secret answer captures nothing.
- **Storage-only contract:** `RankDB.ValidateRecord` sanitizes all five fields (nil when absent/zero for counters; `pvpFlagged` keeps an explicit 0), `RankSync` never serializes them (the 13-field `R;2` wire and 240-byte door are unchanged), and no leaderboard/RankBrowser surface renders them. Lifetime counters and `honorLevel` merge as a monotonic max in all three `StoreRecord` paths, so an older peer packet cannot roll them back; `lastWeekStanding` and `pvpFlagged` take the newest reading. External tooling reads them straight from `TacoTipExtrasDB.ranks`.

### Tests, Docs & Gates

- **Harness pins (`TacoTip_Extras/Tests/harness/load_test.lua`):** v1.4.2 cap pin (50,000/5,000), dataset persistence, minimal-update preservation, older-packet monotonic protection, newer-packet growth/latest-snapshot, and secret-value rejection (sentinel `issecretvalue` swap). Gates: `LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` 14/14 PASS, `wowlua_ls check .` 5 warnings / 0 errors (the same five pre-existing Extras unused-function warnings), `verify_release_extras.sh --worktree` PASS. Pending in-game verification.

## [1.4.1] — 2026-12-10

### 30,000-Player Capacity & Website-Ready SavedVariables Enrichment (`RankDB.lua`, `Scanner.lua`)

- **30,000-Player / 3,000-Gear Cap (`RankDB.lua`):** Raised `MAX_CAPACITY` from `20000` to `30000` (~7.9 MB SavedVariables) and `RankDB.GEAR_MAX_ENTRIES` from `2000` to `3000` (with `AGGRESSIVE_MAX_CAPACITY = 15000`), and updated `TacoTip_Extras/Tests/harness/load_test.lua` gear-cap/aggressive-prune pins to derive dynamically from `RankDB.GEAR_MAX_ENTRIES`.
- **Realm & Export Metadata (`RankDB.TouchRealmMeta`):** Lazily populates `TacoTipExtrasDB.meta` (`schemaVersion = 2`, `addonVersion`, `clientFamily`, `interfaceVersion`, `region`, `regionName`, `lastUpdated`) and `TacoTipExtrasDB.meta.realms[realmKey]` using `pcall`- and secret-guarded client APIs.
- **Additive Player & Gear Enrichment (`RankDB.lua`, `Scanner.lua`):** Added optional additive fields on `TacoTipExtrasDB.ranks` (`race`, `sex`, `guildRank`, `potGs`, `comp`, `ench`, `gems`, `firstSeen`, `peakGs`, `peakIlvl`) and `TacoTipExtrasDB.gear` (`ench`, `gems` via 5th parameter `extras` to `RankDB.StoreGear`). Minimal `R;2` wire records omit all absent fields (0 extra bytes, 100% wire-compatible) and `StoreRecord` preserves existing website enrichment and monotonic `firstSeen`/`peakGs`/`peakIlvl` across minimal peer-sync updates without altering leaderboard UI.

## [1.4.0] — 2026-12-09

### Memory & Garbage-Collection Optimization (`RankDB.lua`, `Cache.lua`, `Tooltips.lua`, `Frames.lua`, `Scanner.lua`)

- **Flat Reused Rank Lookups & Multi-Realm Index Cap (`RankDB.lua`).** Replaced per-entry `{ overallRank, factionRank, classRank }` table allocations inside `BuildSortedIndices` with reused flat per-realm maps (`lookups.overall`, `lookups.faction`, `lookups.class`), removing up to 20,000 table allocations (~4.5 MB garbage) per rebuild; added `MAX_CACHED_INDEX_REALMS = 2` LRU eviction for derived `cachedIndices`/`cachedLookups` while keeping persisted `TacoTipExtrasDB` rows untouched.
- **Parallel-Array Min-Heaps (`RankDB.lua`).** Converted `oldestHeap` and `gearOldestHeap` to parallel arrays (`{ ts = {}, guid = {}, n = 0 }`) with `heapLess`/`heapSwap`/`heapPush`/`heapDown`/`heapPop`, removing up to 22,000 `{ ts, guid }` wrapper table allocations.
- **Zero-Clone `Cache.Peek` & Read-Only Subscribers (`Cache.lua`, `Tooltips.lua`, `Frames.lua`, `Scanner.lua`).** Added `Cache.Peek(guid)`, `Cache.PeekFresh(guid)`, and `Cache.Subscribe(listener, true)` read-only mode so internal readers (`Tooltips`, `Frames`, `Scanner`) share the already-immutable `PublishComplete` `revision` and `result` tables with zero recursive deep-clones during hover polling, paper-doll updates, or background scans; `Cache.Get`, `Cache.GetFresh`, and default `Cache.Subscribe(listener)` retain full deep-clone isolation.
- **Bounded `seededRecordGUIDs` (`Scanner.lua`).** Cleared `seededRecordGUIDs` on `Cache.Begin` eviction and enforced `SEEDED_GUID_CAP = 256`.
- **Icon Size Optimization &amp; `/ex debug` Memory Telemetry (`tt-2.tga`, `Core.lua`, `RankDB.lua`, `Cache.lua`).** Downscaled `TacoTip_Extras/tt-2.tga` from `2048×2048` (`12.58 MB`) to `256×256` (`196 KB`) and surfaced `memory-and-caches` (`lua-mem`, `cache=entryCount/maxEntries`, `rankdb-index-realms`, `rankdb-rows`) in `/ex debug` via `RankDB.GetMemoryStats()` and `Cache.GetDebugState()`.
- **Tests, Docs & Gates (`TacoTip_Extras/Tests/harness/load_test.lua`, `TacoTip_Extras.toc`, `README.md`, `CHANGELOG.md`, `MEMORY.md`).** Added v1.4.0 pins for flat rank lookups, multi-realm index eviction, `Cache.PeekFresh` vs `Cache.GetFresh` isolation, `Cache.Subscribe(fn, true)`, and `collectgarbage("count")` allocation reduction; bumped version to `1.4.0`.

## [1.3.9] — 2026-12-09

### Synced Secret-Geometry & Backdrop Hardening (`TacoTip v1.1.5`)

- **Shared `SafeBackdropSetupTextureCoordinates` (`Core.lua`, `RankBrowser.lua`).** Added `Core.SafeBackdropSetupTextureCoordinates(self)` mirroring TacoTip `v1.1.5`'s `TT.SafeBackdropSetupTextureCoordinates` guard and installed it on both `createBackdropFrame` and `TacoTipRankFrame` so any `BackdropTemplate` frame encountering secret (`SecretWhenAnchoringSecret`) or non-numeric `GetWidth()`/`GetHeight()` values skips re-tiling cleanly instead of raising arithmetic errors.
- **Secret-number ordering across geometry helpers (`Frames.lua`, `Minimap.lua`, `Options.lua`).** Guarded `Core.IsSecretValue(...)` ahead of `value == value` (`NaN` checks) and numeric comparisons (`width > 0`) in `Frames.isFiniteNumber`, `Minimap.isFinite` / `Minimap.minimapRadius` (plus `pcall`-wrapped `Minimap:GetWidth()`/`GetHeight()`), `Options.measuredTextDimension`, and `Options.applyCheckboxHitRect`.

### Remote Item Retry Alignment & Verification

- **Faster remote item-load retry ladder (`Scanner.lua`).** Tightened `REMOTE_ITEM_RETRY_DELAYS` from `{0.25, 0.75, 2.0}` to `{0.15, 0.45, 1.20}` to align with main TacoTip `v1.1.5`'s faster inspect/GearScore retry cadence while preserving `RETRY_UNAVAILABLE_COOLDOWN = 4.0`, `RETRY_COOLDOWN_CAP = 128`, `Cache.MAX_ENTRIES = 128`, `R;2` wire format, and disabled `StartScan`.
- **Tests, Docs & Gates (`TacoTip_Extras/Tests/harness/load_test.lua`, `TacoTip_Extras.toc`, `README.md`, `CHANGELOG.md`).** Added v1.3.9 regression pins for `Core.SafeBackdropSetupTextureCoordinates` (red-proven using a numeric secret sentinel), `TacoTipRankFrame`, `Minimap.RefreshPosition`, and `Frames.ApplySettings` under secret dimensions; bumped version to `1.3.9`; verified with `LUA=lua5.1` (`14/14`), main `run_all.sh` (`81/81`), `wowlua_ls check .` (`0` errors, `5` pre-existing test-harness export warnings), and `verify_release_extras.sh --worktree` (`PASS`). Pending in-game verification.

## [1.3.8] — 2026-12-08

### Class-Only Leaderboard Architecture (12k+ Realms)

- **Class-only data collection & wire parity (`Scanner.lua`, `RankDB.lua`, `RankSync.lua`).** Replaced per-spec inspection capture (`captureForeverSpec`, `captureSpecID`, `GetLocalizedSpecName`, `GetLocalizedSpecIcon`) in `Scanner.lua` with canonical class resolution (`classToken` cell -> `UnitClass` -> `meta.classToken` -> `inspector:GetUnitData(guid).class` -> `GetPlayerInfoByGUID` -> existing `RankDB` row), writing `specName = ""`, `specID = 0`, `specIcon = nil`, and `clearSpec = true` so fresh captures self-heal legacy polluted spec fields without breaking existing sparse `"sync"` metadata merging (`record.clearSpec ~= true` preserves older sync tests). Added bidirectional `class` <-> `classID` (`1..13`) normalization in `RankDB.ValidateRecord`, `RankSync.SerializeRecord`, and `RankSync.QueueInspectRecord` while keeping the 13-field `R;2` wire stride 100% intact for backward peer compatibility.
- **Standalone browser displays `CLASS` cleanly (`RankBrowser.lua`).** Renamed column 4's displayed header to `CLASS`, added `classDisplayOf(entry)` resolving localized class names (`L["CLASS_" .. token]` / `LOCALIZED_CLASS_NAMES_MALE` / `LOCALIZED_CLASS_NAMES_FEMALE`), painted the column in each row's class color, hid the legacy specialization icon texture (`row.hasSpecIcon = false`), kept `GetClassAtlas` class icons beside the player name, and updated row tooltips to show the player's localized Class line and `"Average iLvl: --"` when 0.

### Guaranteed Average iLvl & New-Player Capture / Display

- **Titan's Grip 2H + Off-Hand `averageItemLevel` fix (`Scoring.lua`).** Removed the spurious `two-hand-with-offhand` contradiction blocker in `Scoring.Evaluate` when a character wields an `INVTYPE_2HWEAPON` in slot 16 alongside an occupied slot 17 — both equipped weapons are already summed in the `REQUIRED_SLOTS` pass, so Fury Warriors dual-wielding two-handers now receive a complete `averageItemLevel` score instead of `unavailable` (`ilvl = 0`).
- **Low-level fractional iLvl & dual `(gs, ilvl)` fallback (`RankDB.lua`, `Scanner.lua`).** Lowered `RankDB.ValidateRecord`'s minimum `ilvl` from `1` to `0.1` so new/low-level characters carrying empty slots keep their fractional average iLvl instead of resetting to `0`; added `computeFallbackAverageItemLevel(revision)` in `Scanner.lua` and queried both `(fallbackGS, fallbackILvl)` returns from `TT_GS:GetScore(unit, false)` whenever `gs <= 0` or `ilvl <= 0`; and triggered `needsUpgrade` in `HandleInventoryReady` / `HandleTalentsReady` when an existing row lacks `ilvl` or `classID`.
- **DB iLvl/Class preservation, backfill & tooltip fallback (`RankDB.lua`, `Tooltips.lua`).** Updated `RankDB.StoreRecord` to preserve existing `ilvl` (when incoming `ilvl == 0` with identical `gs`) and `class`/`classID` across updates, and to backfill missing `ilvl`/`classID` from equal-GS packets on the `up-to-date` path; updated `Tooltips.lua` `getRankRow` to fall back to `RankDB.GetRecord(targetGUID)` for localized class display and `Core.GetClassColor` tinting when `UnitClass(unit)` is unavailable or secret.

### Dashboard Sync, Static Diagnostics & Verification

- **Main TacoTip `/tt` Dashboard Integration & `wowlua_ls` Hygiene (`RankBrowser.lua`, `Tooltips.lua`, `TacoTip_Extras.toc`, `Tests/harness/`).** Exposed `_G.TacoTipExtrasShowGear` so Main TacoTip `v1.1.4`'s redesigned `/tt` → Extras embedded leaderboard (KPI summary strip, Class filter, sortable columns, podium highlights, proportional GS bars, O(1) 12k scrolling) opens the 17-slot gear panel on click; resolved all `wowlua_ls` field/secret warnings (`TacoTipExtrasRankRow`, `rawget(owner, "unit")`, `Core.SafeEquals`); bumped TOC to `1.3.8`; updated `load_test.lua` and `rankbrowser_test.lua` with Class-only pins, retired-key tracking (`LB_COL_SPECCLASS`, `LB_TIP_UNKNOWNSPEC`), and v1.3.8 regression coverage. Offline verification gates: `TacoTip_Extras/Tests/harness/run_all.sh` 42/42 PASS (`lua5.1`, `lua5.4`, `luajit`), main `Tests/harness/run_all.sh` 81/81 PASS (`lua5.1`), `wowlua_ls check .` 5 warnings / 0 errors (all 5 are documented test-harness public exports), `verify_release_extras.sh --worktree` PASS; pending in-game verification.

## [1.3.7] — 2026-12-08

### Compact / Wide Tooltip Style Sync, Retail `120107` & Client Probe Hygiene

- **Compact / Compact+Wide tooltip style sync (`Core.lua`).** Updated `syncTooltipStyleFromMain` (`TacoTipExtrasSyncTooltipStyle`) so main TacoTip's `Compact/Wide` (`tip_style = 2`) and `Compact` (`tip_style = 3`) presets map to `tooltip.mode = "Detailed"` (with `shiftToDetailed = true` for `2` and `false` for `3`). Unshifted Compact tooltips now render the stacked single-column Detailed rows (`Current GS`, `Potential GS`, `Delta`, `Completion`, `Average iLvl`, `GS Rank`), while `Wide` (`tip_style = 1`) and Shift-expanded `Compact/Wide` render 2-column `AddDoubleLine` Wide rows. Explicit user selection of `"Compact"` in `/ex` Options and `Mini` (`4`, `5`) syncs are unchanged.
- **Retail `120107` interface & retired `LibClassicInspector` fallback cleanup (`TacoTip_Extras.toc`, `Core.lua`, `Scoring.lua`, `Scanner.lua`, `Tooltips.lua`).** Added Retail interface `120107` alongside `120105` in `TacoTip_Extras.toc`, and removed the deprecated `"LibClassicInspector"` fallback string from the `LibStub` lookup loops, keeping `"LibForeverInspector"` directly (closing the open hygiene item in `hands-up.md`). `TacoTipAdapter.lua`'s alias handling remains untouched.
- **Verification pins & doc sync (`TacoTip_Extras.toc`, `TacoTip_Extras/Tests/harness/load_test.lua`, `TacoTip_Extras/README.md`, `TacoTip_Extras/CHANGELOG.md`, `TacoTip_Extras/MEMORY.md`).** Added offline harness pins covering `TacoTipExtrasSyncTooltipStyle(1..5)` with and without Shift; bumped version to `1.3.7`. Gates: `TacoTip_Extras/Tests/harness/run_all.sh` 42/42 PASS (`lua5.1`, `lua5.4`, `luajit`), `verify_release_extras.sh --worktree` PASS. Pinned in the offline harness; pending in-game verification.

## [1.3.6] — 2026-11-26

### PvP Chat Restriction, Faction-Correct Views, Tooltip Border Ownership & Analyzer Nil-Safety

- **`wowlua_ls` 0.36 → 0.39: nil-safety findings fixed at the point of use (`Core.lua`, `RankBrowser.lua`).** The newer analyzer proves more values may be nil; both findings were closed by guarding rather than suppressing, and no `diagnostic disable` was added:
  - `buildExtrasDiagnosticsReport` reads `cellValue(slot and slot.itemID)` and returns the line early when `slot` is nil, so a slot that vanished between the revision snapshot and the report cannot raise inside the diagnostic itself.
  - `renderRankRow` returns early on a nil `row`, and the level cell test is `level > 0` (the redundant `and level` is gone now that the analyzer narrows the value).
- **Repo-wide analyzer baseline is now 70 warnings / 0 errors** (was 59/0 under 0.36); the count moved because the newer analyzer reports more warnings, not because anything was silenced.

- **Protected channel join under an active addon chat restriction (`RankSync.lua`, `Tests/harness/load_test.lua`).** Reported in game entering a PvP match:

  ```
  [ADDON_ACTION_BLOCKED] AddOn 'TacoTip_Extras' tried to call the protected function 'UNKNOWN()'.
  [TacoTip_Extras/RankSync.lua]:324: in function <TacoTip_Extras/RankSync.lua:310>
  [TacoTip_Extras/RankSync.lua]:2229: in function <TacoTip_Extras/RankSync.lua:2201>
  [TacoTip_Extras/RankSync.lua]:2328: in function <TacoTip_Extras/RankSync.lua:2327>
  ```

  `JoinChannelByName` and `LeaveChannelByName` are **protected** channel operations. While `C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Chat)` is true the engine refuses the call and raises `ADDON_ACTION_BLOCKED` against the calling add-on — *before the Lua call returns* — so the existing `pcall` never contained it. `RankSync` now tests the restriction first and does not make the call at all: `joinSyncChannel` returns `false`, the session ends with `status = "failed"`, `reason = "chat_restricted"` and the message "Sync paused: the client restricts addon chat right now.", and `lastSyncAt` is cleared so the ordinary 30 s throttle cannot delay recovery. `removeSyncChannelIfMade` skips its protected leave for the same reason. `ADDON_RESTRICTION_STATE_CHANGED` is registered (guarded, optional on the classic family) and re-drives the sync through a zero-delay timer once the restriction lifts, because the client documents `IsAddOnRestrictionActive` as always returning false during that event's dispatch. The harness injects an active restriction and pins that `JoinChannelByName` is never called, that the reason is reported, and that the join is issued again once the restriction clears.
- **Faction for peer-synced leaderboard rows (`Core.lua`, `RankDB.lua`, `Tests/harness/load_test.lua`).** The `R;2` wire format carries thirteen fields and no faction, so every row received from another client stored `faction = nil`; `RankDB.BuildSortedIndices` only files `"Alliance"` and `"Horde"` rows into the faction lists, which left the Alliance and Horde views nearly empty while the whole-realm board looked correct. `Core.ResolveFactionForGUID(guid)` now derives the faction from `GetPlayerInfoByGUID`'s fourth return — the **English** race token, so the result never depends on the player's locale — through a bounded 4,096-entry memo that also records "asked, unknown" so a 5,000-row sync does not re-ask. `RankDB.ValidateRecord` uses it only when the record carries no positive faction, so a local scan's `UnitFactionGroup` verdict still wins. A row already on disk with no faction is backfilled in place on its next touch (`RankDB.StoreRecord`'s `up-to-date` branch still returns the same verdict and still writes nothing else), so an existing leaderboard fills its faction views over normal sync traffic instead of waiting 60 days for the row to age out. Races playable on both factions (`Pandaren`, `Dracthyr`, `Earthen`, `Haranir`) resolve to `nil` rather than being guessed into the wrong list; the row then renders without a faction line, exactly as before. Pins cover the Alliance and Horde derivations, the both-factions ambiguity, and that the two faction views never mix factions.
- **Tooltip border ownership pinned (`Tests/harness/load_test.lua`).** TacoTip owns the shared `GameTooltip`'s border and backdrop — class/faction colours, `NineSlice:SetBorderColor` on the modern clients, and the `TacoTipBackdropFrame` overlay on the legacy one. The Extras only appends text rows. The harness now counts every `SetBackdrop`, `SetBackdropColor`, `SetBackdropBorderColor` and `NineSlice` colour call made on the shared tooltip across a full render section and requires zero, so a future "fix a row by repainting the tooltip" change goes red instead of silently taking TacoTip's border away.
- **Verification.** `env LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh` 14/14 PASS; `bash Tests/harness/run_all.sh` 75/75 PASS; `wowlua_ls check .` 59 warnings / 0 errors (documented baseline); `bash Tools/verify_release_extras.sh --worktree` PASS; `bash Tools/verify_release.sh --worktree` PASS; Forever pins 295/295. Per-client loads after the change: forever 788 checks, retail 802, tbc 758, titanforge 758, classic era 740 — all 0 failed.

## [1.3.5] — 2026-11-25

### WoW Forever Character Window Keeps TacoTip's Native Layout

- **The Forever character window is TacoTip's stats-pane footer, not the Extras paper-doll overlay (`Frames.lua`, `Tests/harness/load_test.lua`).** On WoW Forever (Camelot) TacoTip renders GearScore/iLvl through `TT:RefreshForeverCharacterStatsFooter`, a `foreverStatsFooter` parented to `CharacterStatsPaneScrollBox` at the top of the stats pane. The Extras character summary is a paper-doll block — the Classic/Retail overlay — and enabling it leased and hid TacoTip's native footer, replacing the Forever header with that overlay. The character screen therefore lost the native layout and read as the Classic style. Extras now leaves the Forever character window entirely to TacoTip: `Frames.onCharacterShow`, `Frames.renderLocal` and `Frames.acquireEquipmentContext` short-circuit on Forever through the delegated `Core.IsForeverClient()` identity, so no block is shown, no view lease is acquired and the footer is never hidden. `hideContext` still releases a stale lease and refreshes the native display. The inspect window keeps the Extras summary (TacoTip's inspect display is the same overlay on every client), and Classic/Retail character behavior is untouched. The harness sets up a native footer and the TacoTip font strings, drives the character pane's `OnShow`, and pins that the footer remains shown, no character lease is active and the paper-doll block stays hidden on Forever.

## [1.3.4] — 2026-11-18

### Automatic `GS Rank:` Delivery, `TacoTip 1.0.9` Sync & WoW Forever (Camelot) Leaderboard Fixes

- **`GS Rank:` Realm Gate, Async Pipeline, Tooltip & Leaderboard Sync (`RankSync.lua`, `Tooltips.lua`, `Scanner.lua`, `RankDB.lua`, `TacoTipAdapter.lua`, `RankBrowser.lua`).** Added same-serverID fast-path and live unit-token precedence in `recordIsSameRealm` while removing GUID-only `PlayerLocation:CreateFromGUID` false rejections; wired `Tooltips.RefreshIfBound` on `RankDB` writes; added `FadeOut` hook, `RefreshData()` refresh path, `lastAddedText` line-count collision check, O(1) `rankRenderState`, `data.guid`/group unit resolution, and combat Shift suppression in `Tooltips.lua`; captured Camelot `GetForeverTalentData` talent trees (`specID=0`, self-healing polluted class names) and added `scoringItemLevel` fallback, multi-item `HandleItemDataLoad` coalescing, displaced `slotCache` rescue, and cached `PromotePendingRemote` in `Scanner.lua`; switched `RankDB.BuildSortedIndices` to a single sort pass (~3x faster in cities) and fixed stale lookup invalidation for returning expired rows; separated `GUILD` (blank when unguilded) and `SPEC` columns cleanly in `RankBrowser.lua`; and kept `TacoTipAdapter.hasSourceInspectionPath` active on TacoTip `>= 1.0.0` with `show_talents = false`.
- **Main TacoTip Style & Wide-Column Sync + Dashboard Diagnostics (`Tooltips.lua`, `Core.lua`, `Frames.lua`, `TacoTipAdapter.lua`).** Synced Extras tooltip layout with Main TacoTip's `tip_style` via `TacoTipExtrasSyncTooltipStyle`: Wide mode (and Shift-expanded `Compact/Wide` or `Mini/Wide`) now renders two-column `AddDoubleLine` rows with `GS Rank: #<overall>` on the left and `[#<classRank> <Class>]` on the right, while Compact/Mini remain single-column. Exported `TacoTipExtrasGetDiagnosticsReport` (including `Adapter.GetCapabilityReport()`, `Adapter.GetEquipmentSurfaceDiagnostics()`, and `/ex debug` surfaces) for Main TacoTip's `/tt` Diagnostics tab, removed 5 uncalled dead functions, and tightened `tooltipUnit` `owner.unit` resolution against non-unit/forbidden frames.

## [1.3.3] — 2026-11-18

### First-Hover `GS Rank:`, Queue/Retry & Realm-Gate Hardening

- **First-Hover `GS Rank:`, Queue/Retry, and Realm-Gate Hardening (`Scanner.lua`, `RankSync.lua`, `Tooltips.lua`).** Ordered `queueRankSync` ahead of `Cache.PublishComplete` and `transition` so `RankDB.GetPlayerRank` resolves synchronously on first hover, and added immediate `RankDB` fallback rendering in `Tooltips.lua` when `RankDB` already knows the hovered player while inspect/item loads settle; fixed `recordIsSameRealm` in `RankSync.lua` to pass the unit token to `UnitIsSameServer(unit)` first (supporting connected realms before character-name/realm fallbacks); wired `sender` into `respondToQuery` and `HandlePayload` (`"Q"`) to ignore self-echoed queries (`querySelfSkipped`) without consuming `RESPOND_INTERVAL` and deduplicate multi-transport repeat queries; implemented `slotID` validation, slot-scoped `temporaryWeaponEffect` masking, and `slotID` stamping in `buildOccupiedSlot`; prevented `Scanner.HandleInventoryReady`, `resolveRemoteUnit`, `SeedFromInspectorCache`, and `RetryUnavailableRemote` from scoring exhausted empty `incomplete` snapshots into 0-GS cache entries; guarded `captureSlot` against reading Blizzard's shared live inspect buffer when `inspector.lastInspectGUID` has moved to a different player; fixed `enqueueAsyncCapture` returning `false` while `asyncCaptureScheduled` was already active so multi-unit background slices stay queued; added `Scanner.PromotePendingRemote` and `Tooltips.RefreshIfBound` alongside unit-alias/UnitFrame-aware `refreshBinding`, duplicate-`_itemsRev` active-pending deduplication, `{ 0.25, 0.75, 2.0 }` remote item retry backoff, and `RetryUnavailableRemote` recovery on evicted (`nil`), `fresh`-backed `stale`, and non-blocked `unavailable` hover states.

## [1.3.2] — 2026-11-17

### Enterprise Async Queue, Timeout Recovery, Cache Eviction Hardening & TacoTip 1.0.7 Interop Sync

- **Pending Cache Protection (`Cache.lua`).** Updated `evictIfNeeded()` via `findOldestEvictionCandidate` to evict completed, stale, or unavailable rows before touching active `"pending"` inspections when dense cities churn past `128` entries.
- **Zero-Allocation Hover Gate, Idle `OnUpdate` Disarm & Clone Elimination (`Cache.lua`, `Tooltips.lua`, `Scanner.lua`, `RankSync.lua`).** Added `Cache.GetMeta(guid)` returning scalar `(state, generation, revisionID, reason)` without deep-cloning 17-slot snapshots (`clone(revision)` + `clone(result)`); updated `Tooltips.lua` (`readSourceMeta` + `rankLineTimestamp` + pre-allocated `invokeRenderPlayerTooltipBody` `xpcall` runner) to run `renderInputsUnchanged` with zero table/closure allocations per frame before calling `Cache.Get(guid)`; disarmed `RankSync`'s `syncFrame` `OnUpdate` driver whenever `sendQueue` is empty; updated `SeedFromInspectorCache` candidate collection to check `Cache.GetMeta(guid)` instead of cloning every entry; and skipped redundant `Cache.notify` re-cloning on the final listener.
- **Live Automatic Leaderboard Pipeline (`Scanner.lua`, `Core.lua`, `TacoTipAdapter.lua`, `RankSync.lua`, `RankBrowser.lua`, `options.lua`).** Added `TacoTipAdapter.RegisterTalentsReady` + `Scanner.HandleTalentsReady` and registered `PLAYER_LEVEL_UP` / `ACTIVE_TALENT_GROUP_CHANGED` / `PLAYER_TALENT_UPDATE` / `PLAYER_SPECIALIZATION_CHANGED` so player spec switches, level-ups, and late remote talent resolves update `RankDB` + P2P sync automatically; updated `HandleInventoryReady`'s `remoteCacheSkips` fast path so `"recent-restore"` seeded or incomplete rows are promoted and broadcast on live inspect; added coalesced `0.20s` live refreshes (`RankBrowser.UpdateUI()` + visibility-gated `TacoTip_RefreshExtrasLeaderboardUI()`) on every `QueueInspectRecord` store/update and inbound P2P sync; added throttled `GROUP_ROSTER_UPDATE` and `PLAYER_GUILD_UPDATE` auto-sync; and extended `QueueInspectRecord`'s `30s` dedup signature with `name`, `faction`, and `specName` plus expired/oldest pruning.
- **300s Timeout Deadlock Fix & Bounded Item Retries (`Scanner.lua`, `Tooltips.lua`).** Added `Scanner.RetryUnavailableRemote(guid, unit)` with a `4.0s` per-GUID cooldown (bounded at `128` entries) and wired `Tooltips.lua` `readSource(guid, unit)` to re-trigger capture automatically on hover when an earlier `"item-data-timeout"`, `"item-data-load-failed"`, `"capture-failed"`, `"remote-identity-changed"`, or `"cache-entry-evicted"` entry still has valid items in `LibForeverInspector`; added `scheduleRemoteItemRetry` (`0.75s -> 2.0s`, max 2 retries per context) when slot item data is still pending.
- **O(1) Queue & Cursor Seeding + Execution-Anchored TTLs (`Scanner.lua`, `Core.lua`).** Switched `asyncCaptureQueue` draining from O(N) `table.remove(..., 1)` to an O(1) `asyncQueueHead` cursor; refactored `SeedFromInspectorCache(maxSlice)` to build & sort `seedQueue` once per sweep (`Scanner.InvalidateSeedQueue` called by `Core.RequestInspectorSeed`) and slice in O(1); anchored `pruneStaleRemoteContexts` TTL checks to `context.startedAt` (`2x` grace window while queued in `asyncCaptureQueue`); registered `GET_ITEM_INFO_RECEIVED` alongside `ITEM_DATA_LOAD_RESULT` in `Core.lua`.
- **Aligned UI Pending Expiry (`Frames.lua`), `TacoTip 1.0.7` Sync & Mainline Unit-Frame Double-Stats Fix (`TacoTipAdapter.lua`, `Scanner.lua`, `Tooltips.lua`, `TacoTip_Extras/Tests/harness/load_test.lua`).** Aligned `INSPECT_PENDING_TIMEOUT_MODERN` (`6s`) and `INSPECT_PENDING_TIMEOUT_CLASSIC` (`8s`) with `Scanner` TTLs; fixed the Mainline/Forever unit-frame re-hover split-second double-stats bug in `Tooltips.lua` by tracking `postCallRenderedThisShow` so `onTooltipShow` does not arm `OnUpdate` polling when `TooltipDataProcessor.AddTooltipPostCall` already rendered the build right before `UnitFrame_UpdateTooltip` appends its two trailing instruction lines; updated `TacoTipAdapter` to lease, hide, and restore Core TacoTip's WoW Forever `foreverStatsFooter` on `CharacterStatsPaneScrollBox` alongside `foreverCharStatsBadge`; updated `Scanner.HandleInventoryReady` to skip transient empty `incomplete` + `retryPending` fires while `LibForeverInspector`'s `0.15s` retry timer is in flight; added secret-guarded `_G.UnitTokenFromGUID` fallback in `Tooltips.lua` (`resolveUnitFromGUID`) matching Core TacoTip `1.0.7`; pinned `Cache` pending protection, `RetryUnavailableRemote`, `HandleInventoryReady` retry-skip, `Tooltips` `UnitTokenFromGUID`, `foreverStatsFooter` lease recovery, and Mainline `UnitFrame` non-doubling; bumped version to `1.3.2`.

## [1.3.1] — 2026-11-15

### MIT License Compliance, Enhancer Attribution & Version Bump

- **MIT License & Copyright Attribution (`LICENSE`, `THIRD_PARTY_NOTICES.md`).** Added `"Copyright (c) 2026 NS"` alongside `"Copyright (c) 2026 AcidBomb"` in `TacoTip_Extras/LICENSE` under the full MIT License text, and added a dedicated `TacoTip GearScore Enhancer` notice section in `THIRD_PARTY_NOTICES.md` with the full MIT notice and CurseForge upstream URL.
- **Provenance & Change Documentation (`TacoTip_Extras.toc`, `README.md`, `CHANGELOG.md`).** Credited **[TacoTip GearScore Enhancer](https://www.curseforge.com/wow/addons/tacotip-gearscore-enhancer)** (by NS, MIT) in the TOC `## Notes` description and `README.md`, explicitly documenting which parts come from Enhancer (companion addon structure, enhancement metric rules, session cache/scanner/tooltip/summary modes, options/minimap layout concepts) and what TacoTip Extras changed and added (rebrand & `TacoTipExtrasDB` separation, `TT_GS` base-score delegation removing ilvl > 120 drift, `LibForeverInspector` capability probing, Server-Wide Leaderboard + `ttgssync` P2P sync, `/tt` dashboard integration, `/ex` commands, 5-client support, `securecall` & `issecretvalue` protection, 11 locales, 128-entry async seeding & WoW Forever async city capture, and test suites).
- **Version Sync (`TacoTip_Extras.toc`, `TacoTip_Extras/Tests/harness/load_test.lua`, `README.md`).** Bumped `TacoTip_Extras` version to `1.3.1`.

## [1.3.0] — 2026-11-15

### TacoTip v1.0.4 Parity & WoW Forever Async Pipeline: 128-entry enhancement cache, short timeouts & dense-city Scanner optimization

- **Async Leaderboard & Tooltip Seeding Across `/reload` (`Scanner.lua`, `Core.lua`, `RankSync.lua`, `RankBrowser.lua`).** Added `Scanner.SeedFromInspectorCache(maxSlice)` and `Core.RequestInspectorSeed(delay)`, scheduled asynchronously in `4`-entry slices (`C_Timer.After(0.05)`) on `PLAYER_ENTERING_WORLD` (`0.25s`), `PLAYER_REGEN_ENABLED` (`0.15s`), and opening the leaderboard (`RankBrowser.Toggle`), calling `RankBrowser.UpdateUI()` once when seeding finishes instead of once per slice. Reads completed snapshots from `LibForeverInspector.cache` (including up to `128` entries restored from Core TacoTip's `TacoTipConfig.recentCache` across `/reload`), evaluates enhancement-aware metrics into `Cache`, and files missing or stale players into `RankDB` using `cached.savedAt` timestamps while setting `skipBroadcast = true` so reloads never flood `RankSync` or clobber newer P2P leaderboard records.
- **WoW Forever Async Background Capture & Aligned Short Timeouts (`Cache.lua`, `Scanner.lua`, `Frames.lua`, `Core.lua`).** Raised `Cache.MAX_ENTRIES` from `32` to `128` to hold Core's 128-entry persistent recent cache and dense city traffic without evicting entries mid-session; added WoW Forever asynchronous background `INVENTORY_READY` capture slices (`2` units per `0.05s` via `C_Timer.After`) for non-interactive `nameplate*`/`raid*`/`party*` tokens while keeping interactive `mouseover`/`target`/`focus`/`InspectFrame` inspects immediate; lowered `Frames.lua` inspect pending timeout from `8s` to `3s` Forever/Retail (`4s` Classic) and `Scanner.lua` `REMOTE_CONTEXT_TTL` from `30s` to `5s` Forever/Retail (`8s` Classic) with explicit `Cache.PublishUnavailable` cleanup so stalled item lookups never block leaderboard saves or linger in `remoteContexts`; skipped allocating/sorting `matchingGUIDs` in `handleRemoteItemDataLoad` when `remoteContexts` is empty or unmatched during high-volume city `ITEM_DATA_LOAD_RESULT` bursts; exposed `remoteSeededCount`, `staleContextsPruned`, `asyncQueueDepth`, `asyncQueuedCount`, and `asyncProcessedCount` in `Scanner.GetDebugState()` and `/ex debug`.
- **Version Sync & Regression Tests (`TacoTip_Extras.toc`, `TacoTip_Extras/Tests/harness/load_test.lua`, `TacoTip_Extras/README.md`, `TacoTip_Extras/CHANGELOG.md`).** Bumped version to `1.3.0` and added `v1.3.0` pins asserting `Cache.MAX_ENTRIES == 128`, bounded async `Scanner.SeedFromInspectorCache` slicing, `Cache` + `RankDB` population, newer `RankDB` timestamp preservation, zero `RankSync` broadcast flood (`skipBroadcast`), and WoW Forever 2-unit async `nameplate*` background slices vs immediate `mouseover` capture.

## [1.2.9] — 2026-11-14

### Leaderboard save pipeline hardening, Sync Progress UI, WoW Forever badge support & Dashboard scrollbar fix

- **Remote Capture Snapshot & Low-Level Leaderboard Save Pipeline (`Scanner.lua`, `LibForeverInspector.lua`, `RankDB.lua`).**
  - Fixed hovered/inspected players silently failing to enter `RankDB` when `"mouseover"` cleared before asynchronous `ITEM_DATA_LOAD_RESULT` completion: `Scanner.snapshotRemoteMeta` and `Scanner.captureSlot` capture metadata and already-resolved item IDs/links while the unit token is live, restoring them on delayed completion, and `LibForeverInspector.cacheUnitData` stores secret-safe player metadata (`name`, `realm`, `class`, `level`, `faction`, `guild`) for inspect fallback alongside `C_PlayerInfo` / `GetPlayerInfoByGUID`.
  - Fixed low-level characters (e.g. starter whites where `TT_GS:GetScore` returns `0` despite positive equipped item level) dropping at `RankDB.ValidateRecord` (`gs <= 0`): `queueRankSync` computes an equipped-item fallback score and enforces a minimum positive GearScore (`>= 1`) when `status == "complete"`, `gs <= 0`, and `ilvl > 0`.
  - Fixed `Scanner.HandleInventoryReady`'s `_itemsRev` fast-skip path so a cached snapshot is still queued to `RankDB` if `RankDB.GetRecord(guid)` is missing.
  - Updated `RankDB.StoreRecord` so incoming sync records preserve non-empty `name` (when incoming is `"Unknown"`), `faction`, `specName`, `specID`, `guild`, and `level` already stored locally instead of clearing them.
- **Improved Sync Engine & Visual Progress Bar (`RankSync.lua`, `RankBrowser.lua`, `options.lua`).**
  - Added `syncSession` tracking and `RankSync.GetSyncProgress()` (published globally as `TacoTipExtrasGetSyncProgress` with `TacoTip_RefreshExtrasLeaderboardUI` dashboard callbacks) across connection, query dispatch, peer collection, and terminal states (`complete` / `failed` with reason & transport/record counts).
  - Updated `removeSyncChannelIfMade()` to only leave `ttgssync` immediately if it occupied protected chat slots `1..4`, preserving custom sync slots `5+`.
  - Wired `RankBrowser.RefreshProgress()` and `StyleScanButton` (plus `lbSyncBar` / `syncStatusText` in Base TacoTip `options.lua`) to render a live progress bar with dark track, percentage/status text, green **Complete (100%)**, and red **Failed** feedback.
- **WoW Forever Badge & Base Dashboard Scrollbar (`TacoTipAdapter.lua`, `options.lua`).**
  - Added `tacoTip.foreverCharStatsBadge` support in `TacoTipAdapter.lua` so Personal GearScore lease measurement and cleanup handle WoW Forever's v1.0.3 badge cleanly.
  - Replaced `OptionsSliderTemplate` on the Base TacoTip Dashboard Extras leaderboard (`options.lua`) with a vertical flat `Slider` (`SetOrientation("VERTICAL")`, `paintFlatBox`, dynamic gold thumb height & alpha, clamped scroll offsets) matching the Chronicle scrollbar.

## [1.2.8] — 2026-11-12

### Scan cache reuse, DB write optimization, P2P broadcast dedup & WoW Forever client-identity alignment

- **Incremental Inspect Cache Reuse (`Scanner.lua`).** `Scanner.HandleInventoryReady` checks `LibForeverInspector.GetUnitData(guid)._itemsRev` against `remoteItemRevs[guid]`. When the revision matches an active `complete` entry in `Cache.GetFresh(guid)` with unchanged class/level, the scan completes immediately (`remoteCacheSkips` exposed in `Scanner.GetDebugState()`) without allocating a new generation or re-scoring slots. Local gear persistence also deduplicates identical `StoreGear` writes in memory before touching `RankDB`.
- **In-Place Unchanged DB Refreshes & Complete Purge (`RankDB.lua`).** `RankDB.StoreRecord` uses `recordsHaveSameRankingState` to update `existing.timestamp` in place when display and sort fields already match, keeping `BuildSortedIndices` / lookup caches hot. `RankDB.StoreGear` refreshes `existing.t` in place when sanitized `ids` are identical. `RankDB.PurgeDatabase(realm)` now wipes `TacoTipExtrasDB.gear[realmKey]` and resets gear bookkeeping alongside `ranks[realmKey]`.
- **Inspect Broadcast Deduplication (`RankSync.lua`).** `RankSync.QueueInspectRecord` no longer enqueues a P2P wire broadcast when `RankDB.StoreRecord` reports `"up-to-date"`, and maintains a bounded 30-second (`500`-entry cap) signature cache to drop duplicate repeat-hover broadcasts.
- **Secret-Safe Guards & Client Identity Delegation (`Core.lua`, `Scanner.lua`, `Scoring.lua`, `Tooltips.lua`, `RankDB.lua`).** Added `Core.IsForeverClient()` and `Core.IsRetailClient()` delegating to `LibForeverInspector` first and `GetBuildInfo()` interface bands second, removing direct `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE` checks that misclassified WoW Forever (`WOW_PROJECT_CAMELOT = 18`). Added `Core.IsSecretValue` guards on `Scanner` guild/spec/faction/slot captures, `isRemotePlayerGUID`, and `RankDB` realm/ID/gear lookups. Resolved the pre-existing `luacheck` warnings in `Scoring.lua` and `TacoTipAdapter.lua`.
- **Version & Tests (`TacoTip_Extras.toc`, `Tests/harness/load_test.lua`).** Bumped version to `1.2.8` and added unit pins for client-identity delegation, `_itemsRev` cache hits/invalidations, secret GUID handling, `RankDB` in-place refreshes + gear purge, and `QueueInspectRecord` deduplication.

## [1.2.7] — 2026-11-12

### Nil-firewall pass: the equipment lifecycle, scoring and rank surfaces answer instead of indexing

The add-on is a companion: it reads TacoTip's published table and Blizzard frames that may not exist yet. Every edit below makes a missing table, a missing context or a missing state read as a reason string or a `false` answer rather than a raise. No tooltip, row, colour, anchor or text changed.

#### Equipment lifecycle (`TacoTipAdapter.lua`)

- **Missing contexts, specs and states are answered, not indexed.** `equipmentRuntimeValid` returns `<context>-context-unknown` for an unknown context and splits the capability check so a nil table is reported as `-refresh-capability-changed` before any field is read. `captureEquipmentParents` and `captureEquipmentSnapshot` return `inspect-not-loaded` / `character-not-ready` when the context has no spec. `validateLeasedObjects` distinguishes `-state-missing` from `-spec-missing`.
- **State tables are created on demand.** `deferEquipmentAction`, `releaseEquipmentLease` and `invalidateEquipmentContext` build the `{ requested = false, active = false }` state when the key is absent instead of indexing nil; `processEquipmentDeferred` skips a context with no state; `handleEquipmentLifecycle` returns on a nil state and `invokeEquipmentRefresh` tests `not state or not state.requested`.
- **TacoTip's table is checked once per hook install.** `installEquipmentHook` reports `<context>-tacoTip-missing` and marks the capture unsupported when `captured.tacoTip` is nil; `installEquipmentHooks` requires a spec and repeats the check before reading the refresh method.
- **Smaller reads.** `inspectorVersion` splits its type test; `captureEquipmentCompatibility` requires a table spec before reading `refreshMethod`/`initMethod` and computes `existingFonts` only for a table; `hasSourceInspectionPath` compares `(tonumber(...) or 0) >= 2.0538`; `RegisterInventoryReady` guards the legacy-owner loop, resolves `inspector.RegisterCallback` into a local and carries a `---@param callback function` annotation; `SetEquipmentSurfaceEnabled`, `IsEquipmentSurfaceActive` and `ReleaseEquipmentContext` answer `false` with no state; `GetEquipmentSurfaceReason` tests `state and state.reason`; `GetEquipmentSurfaceDiagnostics` reads `equipmentStates[contextKey] or {}`.

#### Scoring and tooltips

- **`Scoring.lua`:** a nil `equipLoc` short-circuits `calculateBaseItem` instead of indexing `SLOT_POLICIES[nil]`; `readPotentialEnchantEligibility` answers `false` for a nil `equipLoc`; `Evaluate` tests `slot and slot.state` for the confirmed-empty branch, adds `(itemResult.base.value or 0)` (and the current/potential equivalents), reads the completion counters only when the value is a table, and passes `slot and slot.effectiveItemLevel`.
- **`Tooltips.lua`:** `validPlayerGUID` splits into three early returns; `completionParts` splits its table test from its field test; `refreshBinding` answers `false` with no binding.
- **`Frames.lua`:** `currentMode` requires a string before indexing `MODES`; `completionRow` splits its table test; `readRect` compares `(width or 0) <= 0` / `(height or 0) <= 0`; `renderRemote` returns `false` for a missing context or a non-table snapshot.

#### Rank database, sync and options

- **`RankDB.lua`:** `sanitizeString` rejects `not s or s == ""`; `StoreGear` validates both `tonumber` results before writing `slotMap`.
- **`RankBrowser.lua`:** `sessionItemLevel` tests secrecy before comparing, wraps the `> 0` comparison and `math.floor` in `pcall`, and returns only a number; the persisted gear row concatenates `(persistedMap[spec.slot] or "")`; `refreshSortHeaders` resolves the sort label into a local; the scan-button `SetText` call no longer passes a fifth boolean argument.
- **`RankSync.lua`:** `splitFields` carries `---@param payload string` / `---@return string[]`.
- **`Core.lua`:** `GetVersion` matches `value or ""`; `IsClassicEraClient` tests the inspector for truth before its type.
- **`Options.lua`:** `tacoTipCategoryName` resolves TacoTip's add-on index through `GetNumAddOns` / `GetAddOnInfo` and asks `GetAddOnMetadata(index, "Title")`, falling back to the literal `TacoTip`.

#### Client identity

- **`GetBuildInfo` is read at its documented arity.** `Core`, `Scanner` and `Scoring` take the four values and index slot 4; the previous code also destructured a seventh value and used it as a fallback. `Tooltips.isForeverClient` reads the sixth value in the same role. Client classification continues to be delegated to `LibForeverInspector` for the add-on's own gating.

#### Release

- **Version 1.2.7.** `TacoTip_Extras.toc` `## Version: 1.2.7`, and the Extras harness's TOC pin follows it.
- **Gates (2026-11-12).** Extras suite 42/42 across lua5.1, lua5.4 and luajit; `verify_release_extras.sh --worktree` PASS. `luacheck` reports 2 warnings, both from this pass and both recorded rather than suppressed: `Scoring.lua:965` shadows the `completionValue` upvalue declared at `:750`, and `TacoTipAdapter.lua:1663` has an empty `if` branch that only carries a comment.
- **Not claimed.** No in-game verification of this build.

## [1.2.6] — 2026-11-09

> Inspection queue synchronization, ambient scan capture resilience, robust multi-transport sync, and real-time leaderboard update feedback.

### Fixed & Enhanced

- **Accurate socket gating & WoW Forever enhancement analysis fix (`Core.lua`, `Scanner.lua`, `Scoring.lua`):**
  - Gated gem socket evaluation exclusively to TBC Anniversary (`20506`), WotLK Titanforge (`38002`), and Retail (`120105`) via `Core.ClientHasSockets()`.
  - Recognized that WoW Forever (Camelot 16001) and Classic Era (11509) have no gem sockets in the game world; items on these clients are scanned with 0 sockets and do not require or expect socket data.
  - Eliminated the false `Enhancement analysis: Unavailable` tooltip state on WoW Forever and Classic Era caused by expecting the missing `GetItemStats` API. Enhancement metrics (Potential GS, Delta, Completion) now evaluate purely on permanent equipment enchants (and ranged scopes) with complete, valid numbers.
  - Replaced the global `GetItemStats` prerequisite on TBC Anniversary and Titanforge with native `C_Item.GetItemNumSockets`, allowing items with gem sockets to be accurately scored on TBC and WotLK without degradation.

- **Classic Era client restriction for Shaman Blue (`Options.lua`, `Core.lua`):**
  - Gated the "Shaman Blue" toggle in Extras options with `Core.IsClassicEraClient()` (`inspector:IsClassic()`).
  - The toggle now only appears on Classic Era (where Blizzard's default class color was pink), and is cleanly hidden on TBC, Titanforge, WoW Forever, and Retail where Shaman is natively blue.
- **Inspect queue synchronization & cached inspect recovery (`Scanner.lua`):**
  - Resolved root cause of scanned players rarely entering `RankDB`: `Scanner.lua` previously required a live unit token matching the GUID at the end of every scan, causing unhovered or ambient inspections to fail with `remote-identity-changed` and discard the scored player.
  - Added robust fallback to `LibForeverInspector` cached data (`inspector:GetUnitData(guid)` and `inspector:GetInventoryItemMixin(guid, slotID)`) in `resolveRemoteUnit` and `captureSlot`. When mouse moves away from a target or mouseover unit, the inspection data is safely salvaged from cache, evaluated, scored, and filed into `RankDB`.
  - Updated `unitMatchesRemoteGUID` to recognize cached GUID records as valid identities, ensuring ambient proximity scans and group members consistently enter the database.
- **Active multi-transport sync now button (`RankSync.lua`):**
  - Fixed issue where clicking "Sync Now" failed to update the leaderboard when custom channel `ttgssync` was unavailable: `RankSync.RequestSync()` is now called unconditionally across Group (`PARTY`, `RAID`, `INSTANCE_CHAT`) and `GUILD`.
  - Clicking "Sync Now" immediately broadcasts the local player's own record to all peers so other players' leaderboards receive fresh standing data without delay.
  - Automatically triggers a local player scan via `Core.RequestLocalScan` if the player has not yet been scored this session.
  - Removed top-level load-time channel eviction that prematurely disabled channel re-joining.
- **Real-time visual sync confirmation (`RankBrowser.lua`):**
  - Added `RankBrowser.AnnounceSyncReceived(count)` providing clear, dynamic feedback on `f.scanStatus` (`Sync received: X record(s) (Y total)`) when peer records are ingested over the wire.
  - Automatically updates the leaderboard view in real time when sync packets arrive.
- **WoW Forever all-level completion tracking (`Tooltips.lua`):**
  - Unlocked enhancement completion tracking (Potential GS, Delta, and Completion) on WoW Forever (`isForeverClient()`) across all character levels, removing the restrictive level-70 gate on Camelot while preserving Classic/TBC level gates.
- **WoW Forever & Retail secret-value immunity:**
  - Hardened leaderboard row rendering (`renderRow`) with explicit `isSecretValue` guards for player names, GearScore, iLvl, and level numbers to prevent concatenation/arithmetic errors in restricted and combat contexts on WoW Forever (Camelot 16001).
  - Hardened class resolution and icons in `Tooltips.lua` (`UnitClass`, `classFile`, `GetClassAtlas`) against secret strings in combat.
  - Protected `RankBrowser.lua` helpers (`classTokenOf`, `classAtlasOf`, `specDisplayOf`, `applySpecIcon`, `applyClassIcon`) against secret-value comparisons.

### 2026-11-10 — static secret-value analysis (folded into 1.2.6)

Recorded here rather than as a new version: the token stays `1.2.6`.

- **Every secret guard in Extras is declared, so static analysis can see it.** `Core.IsSecretValue` and `RankBrowser`'s local `isSecretValue` now carry `---@secret-guard`, and `validateUnit`, `inspectUnit`, `getPlayerGUID` and `capturePlayerIdentity` carry `---@return string?`. All four already rejected secrets at the source, but the analyzer could not see through them and reported 23 phantom `secret-comparison`/`secret-table-key` findings across the package. Annotations are comments: no runtime change.
- **The three comparisons that shared a boolean expression with their guard were restructured, not suppressed.** `RankBrowser.lua` and `Scanner.lua` (player GUID) now reject a secret with an early `return` before the emptiness test runs, and `Scanner.lua`'s `classToken` retests secrecy in its own `if` instead of relying on the earlier assignment guards. `Scanner.lua` also gained a local `---@secret-guard` wrapper over `Core.IsSecretValue`, because an annotation on the dotted `Core.IsSecretValue` declaration was not honoured at its call sites. No `---@diagnostic disable` was added anywhere in the package.
- **Gates:** `wowlua_ls check .` reports 0 secret-value findings; Extras suite 42/42; `luacheck` clean.

### 2026-11-10 — unpublished hardening (folded into 1.2.6)

Recorded here rather than as a new version: the token stays `1.2.6`.

- **Client identity is delegated, never re-derived.** Extras reads `IsClassic`/`IsTBC`/`IsWotlk`/`IsForever`/`IsRetail` from `LibForeverInspector` rather than rebuilding them from `WOW_PROJECT_ID`. That matters because Forever's project id is `WOW_PROJECT_CAMELOT` (**18**), not `WOW_PROJECT_MAINLINE` (1) — a MAINLINE comparison is false on Forever. The library now reads the named constant first, so every Extras client check inherits the fix. The comment above `Core.IsClassicFamilyClient` that repeated the old MAINLINE claim is corrected.
- **Secret-value comparisons reordered across the package.** `x ~= ""` / `x == ""` is a *comparison*, and a comparison on a secret string raises — yet several guards ran it **before** the secret test, and `type(v) == "string"` cannot tell a secret string from a plain one. Fixed in `Scanner.lua` (player GUID), `Cache.lua` (`validGUID`), `Frames.lua` (`validPlayerGUID`), `RankBrowser.lua`, `RankDB.lua` and `RankSync.lua`: the secret test now runs first everywhere.
- **`Scanner.capturePlayerCells` rejects secret identity at the source.** `UnitClass`'s class token is `ConditionalSecret` under `SecretWhenUnitIdentityRestricted` and `UnitLevel` is `SecretWhenUnitNameIdentityRestricted`, and both are read for an *arbitrary* inspected unit. They were captured unguarded, so a restricted unit could put a secret into the record — where it was compared (`classToken ~= ""`), would hit `value % 1` arithmetic in `Cache.lua`, and would finally be written into the rank cache as a secret key/value, marking that table inaccessible to tainted code. Both are now rejected at capture, and the `GetUnitData` fallback is guarded the same way.
- **`Cache.validGUID` never lets a secret become a cache key** — a secret key marks the whole table inaccessible, which would take the entire result cache down rather than one entry.
- Unchanged and verified clean: no `GameTooltip` method overrides, no `SetAttribute`/state drivers, no bare `Unit*` calls (every unit query is `pcall`'d and secret-tested), and the two `isSecretValue` helpers (`Core.lua`, `RankBrowser.lua`) both use the strong throw-as-secret form.

## [1.2.5] — 2026-11-08

> Non-intrusive private sync channel security, active Sync Now button, and secret-value resilience.

### Fixed & Enhanced

- **Sync channel security, stealth & demotion (`/ttgssync`):**
  - Made the `ttgssync` channel private with a dedicated password (`tt_sync_pass_tbc`) preventing unauthorized joins or spam from non-addon users.
  - Resolved issue where `ttgssync` joined during early login and hijacked chat slot #1. Added login deferral until standard zone channels (General, Trade) are established, and automatically demotes `ttgssync` to high channel indices (slot 10) via `C_ChatInfo.SwapChatChannelsByChannelIndex` if assigned a low index.
  - Complete chat suppression: removes the channel across all chat frames (1-10) using `ChatFrame_RemoveChannel`, `cf:RemoveChannel`, and `RemoveChatWindowChannel`, and wipes `cf.channelList`.
  - Filtered all channel notices (`CHAT_MSG_CHANNEL_NOTICE`, `CHAT_MSG_CHANNEL_NOTICE_USER`) and text (`CHAT_MSG_CHANNEL`) so join/leave and chat text never print.
  - Hidden from the Social Channels window by hooking `ChannelListMixin.AddChatSystemButton`.
  - Registered `/ttgssync` in `SlashCmdList` so typing `/ttgssync` triggers a leaderboard sync instead of switching chat editbox to the channel.
- **Active "Sync Now" Button:**
  - Replaced the disabled "Scan disabled" button on both the Leaderboard and Options page with an active, responsive **Sync Now** button.
  - Safely triggers peer synchronization across Group, Guild, and Channel (`RankSync.SyncNow(true)`), immediately updating the leaderboard without touching the inspect engine.
  - Features full fallback safety and temporary status feedback ("Syncing...", "Sync is on cooldown.", "Sync requested.").
- **Retail & WoW Forever Secret-Value Protection:**
  - Added strict `issecretvalue` guards to `SerializeRecord`, `DeserializeRecord`, `recordFromParts`, and `queueRankSync` ensuring tainted/secret values in combat or restricted contexts on Retail and WoW Forever (Camelot 16001) never cause arithmetic/concatenation errors.
- **Remote inspection fallback & cached item support:**
  - `Scanner.lua` now gracefully falls back to `inspector:GetInventoryItemMixin(guid, slotID):GetItemLink()` and `inspector:GetUnitData(guid)` when a live unit token is lost (e.g. player unhovered during inspection). Prevents `"remote-unit-unavailable"` scan aborts.
- **Cross-Addon API Bridges & Diagnostic Clean-Up:**
  - Exported global API bridges `TacoTipExtrasSyncNow` and `TacoTipExtrasOpenOptions` alongside `TacoTipExtrasToggleLeaderboard` for seamless integration into TacoTip's standalone dashboard (`/tt`).
  - Resolved Lua Language Server diagnostic warnings: guarded nil slot indexing in `RankDB.lua:mapGearRun` rebuilds, nil-checked `providedTitle` in `RankBrowser.lua`, and removed duplicate `AddChatSystemButton` definition in `RankSync.lua`.

## [1.2.4] — 2026-10-30

> One prefix for the Extras, and a scan control that cannot take the inspect
> engine down with it.

### Changed

- **The Extras owns its own slash command family.** `/ex`, `/extras` and `/tte`
  open the add-on's settings; `/ex ranks` (`/ex lb`, `/ex rank`,
  `/ex leaderboard`) toggles the leaderboard; `/ex debug` prints the diagnostic
  snapshot; `/ex help` lists the commands. The command dispatch lives in one
  place (`Options.lua`), and the old `/ttgs`, `/ttrank`, `/ttranks`,
  `/ttleaderboard` and `/ttgsdebug` registrations are gone, so the Extras no
  longer competes with TacoTip's `/tt` family. The multi-word `/tt` aliases were
  never dispatched: the client splits typed text at the first whitespace.
- **The rank scan control is blocked and greyed out.** It is disabled on both
  the leaderboard footer and the Options page through one shared styling path,
  carries the reason on hover, and both progress rails stay hidden while it is
  off. The crash it caused in the shared inspect engine is the reason for the
  block. Gear inspection — the item scanner, its pending-item handling, the
  Character and Inspect summaries and the tooltip scores — is not affected.
- **Diagnostics and documentation follow the rename.** The debug snapshot's
  section headers read `/ex debug …`, the Options help text points at
  `/ex ranks` in all eleven locale files, and the README documents the new
  command family instead of the retired `/tt` aliases.

### Compatibility

- No SavedVariables shape change: `TacoTipExtrasDB` keeps its schema and keys.
- No wire-format change: `R;2`, the field set and the 240-byte payload door are
  unchanged.
- No scanner change: gear capture and item persistence are untouched by this
  release.

## [1.2.3] — 2026-10-18

> The rank line says the same thing in less space — and in Compact, it says
> "warrior" without spending eight characters on the word. Alongside it: the
> sync wire answers on the transport a query arrived on instead of a channel
> Classic clients cannot carry, and the leaderboard starts explaining its
> empty, sorted and unranked states out loud.

### Changed

- **The tooltip rank label is `GS Rank:` in every mode and every locale.** The
  long `Gearscore Rank:` label (and its translated equivalents) is gone from
  Minimal, Compact and Detailed alike. The locale files carry the shortened
  label: `GS-Rang:` (deDE), `Rango GS:` (esES / esMX), `Rang GS :` (frFR),
  `Posizione GS:` (itIT), `Posição GS:` (ptBR), `Ранг GS:` (ruRU), `GS 순위:`
  (koKR) and `GS 排名：` (zhCN / zhTW).
- **Detailed and Minimal are otherwise untouched.** The class name inside the
  brackets still renders in its class colour, between white brackets, with the
  class-rank number in its ranking colour. No icon was added to either mode.
- **Compact replaces the class name with the player's class icon.** The compact
  line shows the player's normal class icon: a fixed 14x14 `|A:<atlas>:14:14|a`
  built from `GetClassAtlas(classFile)`, drawn with no class-colour tint,
  where `classFile` is the second return of `UnitClass(unit)`; it deliberately
  does not reuse the player-name line's configurable icon size. If the client
  does not expose `GetClassAtlas`, the call raises, or the atlas or class token
  comes back empty, the line degrades to the class name exactly as before —
  never to an empty bracket and never to a raised error.

### Two operator requests: Detailed by default, and a Shaman Blue option

- **The tooltip now starts in Detailed mode instead of Compact.** A fresh
  install opens on Detailed, so the enhancement rows the Extras exists to show
  — Current GS, Unenhanced GS, Potential GS, Delta, Completion and Average
  iLvl, each on its own labelled row — are visible straight away. Compact
  still shows up to two summary rows and is still one dropdown click away.
  **An existing install keeps whatever mode it saved.** The saved mode is a
  plain value with no record of whether the player ever chose it, so "Compact"
  cannot be told apart from an old default that was written once and never
  touched; overwriting it would throw away a deliberate choice. To move an
  existing install onto Detailed, open the Extras options page and either pick
  Detailed in the "Tooltip mode" dropdown, or press "Reset enhancer settings",
  which puts every setting back to its default.
- **"Shaman Blue" now applies to the Extras as well as to TacoTip.** Classic
  Era paints the Shaman class colour pink, so the class name in the tooltip,
  in the character and inspect windows, and in the leaderboard read pink while
  TacoTip's own class name read blue. The Extras now has its own "Shaman Blue"
  option, on by default, and all three of those places use the same blue and
  the same rule. When TacoTip is installed its own "Shaman Blue" setting
  applies too: turning it off there turns the blue off in the Extras as well,
  so the class colour is the same in both add-ons. A TacoTip that is not
  installed, or whose value cannot be read, leaves the Extras' own setting in
  charge.

### The gear panel is opaque again, and the leaderboard window has room

- **The gear panel is no longer transparent.** Clicking a leaderboard row
  opened the player's gear panel with no background at all, so its text was
  unreadable over whatever was behind it. The panel was created as a plain
  frame with no template, and a plain frame in the real client has no
  `SetBackdrop` at all — so the `if f.SetBackdrop then` guard around the
  backdrop quietly skipped it. The panel is now created with the
  `BackdropTemplate`, which is the template that actually carries the
  backdrop API, with the mixin applied by hand as a fallback. **The gear panel
  is therefore the one surface that carries the 0.9-dark
  `UI-DialogBox-Background-Dark` backdrop and its border.** The leaderboard
  *window* does not: it is created with `ButtonFrameTemplate`, whose
  inheritance chain carries no `BackdropTemplateMixin` and therefore no
  `SetBackdrop`/`SetBackdropColor` at all — `PortraitFrameTemplate` →
  `PortraitFrameTemplateNoCloseButton` → `PortraitFrameBaseTemplate`, whose
  mixins are `PortraitFrameMixin` / `PortraitFrameTemplateMixin`
  (`SharedUIPanelTemplates.xml:387`, `:440`, `:545`, `:708` on the Classic
  family; the same file carries no `BackdropTemplateMixin` anywhere on live
  and forever either), so the window paints its own background texture
  instead. The gear panel is thus a dark dialog of its own, not a
  continuation of the window's frame.
  The gear panel keeps its own 400x470 size; enlarging the window does not
  stretch it.
- **The leaderboard window is bigger, and the sort readout no longer sits on
  the column headers.** The window is now 900 wide and considerably taller
  than it was, and it shows sixteen players at once instead of twelve, so the
  list no longer has to be scrolled to reach the players who matter. The
  player-name and spec/class columns are wider with it.
- **The window's content is a clean vertical stack, and every part of it has
  its own space.** The "Sorted by GEARSCORE" readout had been anchored at the
  same height as the sortable column headers — the two were drawn on top of
  each other — and the readout also crowded the summary strip above it, while
  the filter row ran into the headers and the footer crowded the progress
  rail. The window is now laid out as a stack of bands — title, filter row,
  summary strip, sort readout, column headers, table, progress rail, footer —
  and the window's height is the sum of those bands, so no two of them can
  ever be given the same space. The column headers sit on their own row and
  line up with the columns below them, and the last row of the table stops
  short of the progress rail.
- **The spec icon no longer covers the spec name.** The small spec icon in
  each row was anchored to a fixed offset that put it on top of the first
  characters of the spec text. It is now anchored to the spec column itself,
  the same way the class icon is anchored to the name column, so the two
  cannot overlap however the columns are sized.

### The options page lays out in two clean columns

- **A long option label no longer runs into the next column.** The tooltip
  options page is two columns of checkboxes, and the long "Restrict Potential,
  Completion, and warnings to level 70" label had no width limit, so it ran
  straight through the "Show server leaderboard rank" control beside it. Every
  label is now capped to the width of its own column and wraps inside it, so
  the two columns of labels line up and neither reaches the other.
- **No option can steal another's click.** Each checkbox's clickable area used
  to be stretched a flat 240 or 500 pixels to the right, which reached across
  the gap between the columns — so a left-hand option's clickable region, and
  the highlight the client draws over it, landed on the right-hand column's
  control. The clickable area is now the option's own label and nothing
  beyond it, which is what it was always meant to cover.
- **"Comfortable rows" now shows whether it is on.** It was the one checkbox
  the page never refreshed, so a profile that had the setting on came up with
  the box looking off.

### The first click on the leaderboard now opens it

- **The leaderboard window is hidden when it is created, so the first click
  opens it.** The game leaves a newly created frame on screen — the window
  templates do not hide it, which is why Blizzard's own panels carry
  `hidden="true"` on the frame itself — so the leaderboard was appearing the
  moment it was built, and the first click then *closed* it instead of
  opening it. The window is now hidden as soon as it is created, and the
  first click opens it as it should.
- **The gear panel is hidden the same way**, so it is never on screen between
  being created and being filled in.
- **The offline harness now models the client.** It used to create every frame
  hidden, which the game does not do — and because the leaderboard's open and
  close both branch on whether the window is showing, the harness and the game
  disagreed about what the very first click did, and a "the first click does
  nothing" bug could not be caught. The harness now creates frames the way the
  game does, and asserts that the first click opens the leaderboard and the
  second closes it.

### Fixed

- **The Character and Inspect equipment summaries are back.** They are a
  documented feature of this add-on — the README says so — and on every client
  they had been dead since they were written, silently. The cause was an
  unguarded `HookScript` on the paper-doll frame for a script that frame does
  not declare: `Frame:HookScript` raises "bad argument #2 to 'HookScript'"
  when the frame does not declare the script (the same failure that aborted
  the **main** add-on's whole Retail load in 0.7.8), the raise unwound the
  whole bind, and the equipment module never finished initializing. Nothing
  told the player: the leaderboard, the tooltips and the options all kept
  working, and the only trace was one line in the `/ttgsdebug` ledger. The
  hooks are now installed **only on frames that declare the script**, and every
  skip and every failure is counted and named in the debug surface.
  The summaries also had a **second** fault: they were refreshed from the
  paper doll, which carries no `hidden` attribute and is therefore shown from
  the moment the client creates it — its `OnShow` fired long before this
  add-on loaded, so a hook on it could never fire again. They are refreshed
  from the **character pane** and the **inspect pane** now, which are hidden at
  creation and fire their `OnShow` once per open. The main add-on made the
  same correction in 0.8.4; the Extras had not.
- **The harness now models the client's own frame script sets** instead of
  giving every frame every script. The blanket model could not see an
  unguarded hook on a frame that declares no such script — the exact class of
  defect the house's first lesson is about ("a mock must reproduce what the
  client LACKS"). The four frames the Extras hooks (the paper doll, the
  inspect paper doll, the character pane, the inspect pane) now carry the
  script sets the client actually gives them, and the pins go red on the old
  code: restoring the unguarded `OnSizeChanged` hook fails the initialization
  check, and moving the refresh back onto the paper doll fails the
  live-trigger check.
- **Every callback this add-on registers on a Blizzard frame now runs inside
  `securecall`**, the engine's containment primitive. Addon code inside a
  Blizzard frame's script chain taints that frame, and the taint reaches the
  game menu, where the Logout/Quit button is refused and the player cannot
  log out. `securecall` is present on every supported client (Blizzard
  captures it as a local: `Blizzard_FrameXML/SharedPetBattleTemplates.lua:5`
  `local securecall = securecall;`) and is probed once at load, so a client
  that ever refused addon code to call it degrades to the direct call instead
  of raising on every tooltip event.
- **Record timestamps now come from the server clock, not the local system
  clock.** Every age comparison, last-seen label and incoming-record bound used
  Lua's `time()`, which reads the player's machine clock — a clock that can be
  unset, skewed or simply wrong. A client whose clock ran behind could stamp
  records in the past and have them pruned immediately; one whose clock ran
  ahead could stamp them in the future, where last-write-wins would then reject
  every honest record that arrived later. The six call sites this change
  converted, and what each one actually measures:

  - `RankDB.lua:233` (`ValidateRecord`) bounds an incoming timestamp to
    `now + 300` and otherwise stamps the record with the current time.
  - `RankDB.lua:454` (`BuildSortedIndices`) computes the `MAX_AGE_SECONDS`
    cutoff that decides which records enter the sorted leaderboard.
  - `RankDB.lua:648` (`PruneStaleRecords`) computes the age cutoff used by
    pruning.
  - `RankBrowser.lua:379` (`formatRelativeTime`) computes the `LAST SEEN`
    difference behind "2 hr ago".
  - `Scanner.lua:266` (`queueRankSync`) stamps a record captured by an
    inspection with the moment it was scanned.
  - `RankSync.lua:1344` (`syncNow`) is deliberately different. It is the
    30-second re-sync throttle: a purely in-session elapsed-time comparison
    (`now - lastSyncAt`) whose value is never persisted. That site now uses the
    existing `getClock()` helper — `GetTime()`, client uptime — rather than
    epoch time, because a throttle has no calendar meaning and uptime cannot be
    moved by a server-time correction. The other five use the guarded
    `GetServerTime and GetServerTime() or 0` (Scanner reads the global through
    `rawget` first), matching the add-on's existing nil-guard style.

- **Stored timestamps remain valid; no migration is needed.** Records already
  in SavedVariables were written as Unix epoch seconds, and `GetServerTime()`
  returns the same epoch scale. Old and new timestamps are therefore directly
  comparable, so age pruning, last-write-wins and last-seen ordering keep their
  existing meaning.

- **`GetServerTime` is available on all five supported clients.** Verified
  against `wow-ui-source`: the three Classic branches call it in
  `Interface/AddOns/Blizzard_Communities/Classic/CommunitiesTicketManagerDialog.lua:67`
  (`origin/classic_era`, `origin/classic_anniversary`, `origin/classic_titan`),
  and `origin/forever` and `origin/live` document it in
  `Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemTimeDocumentation.lua:30`.
  The guarded form keeps a client without the global (or a harness that has not
  mocked it) from raising.

### Client support

- **Retail interface target advanced to 12.1.5 (`120105`).** The TOC
  `## Interface:` list and the harness client model now agree. No other client
  target changed.

### Verified

The harness asserts the compact icon markup (`|A:classicon-WARRIOR:14:14|a`),
that the icon is not colour-wrapped and closes directly into the white bracket,
that the bare word `Warrior` is absent from the compact line, that a Detailed
render keeps `Warrior` in `RAID_CLASS_COLORS.WARRIOR` and contains no icon, and
that a render with `GetClassAtlas` removed falls back to the class name. The
harness now provides `GetServerTime` from `os.time`, the same source as its
existing `time` mock, in both `load_test.lua` (the five-client load matrix) and
`rankbrowser_test.lua` (the browser driver), so the pre-existing time-based
expectations still exercise the new call instead of falling through its nil
guard. Every application-level harness invocation passes on Lua 5.1, Lua 5.4 and
LuaJIT: 42 invocations, 42 passed.

### Sync delivery correctness (Stage 1)

The rank-sync wire path was rebuilt to match the storage-expansion audit's
Stage 1 list (§6.2): eight ways a send could vanish while looking identical to
a delivery. The whole protocol now threads `CHAT_MSG_ADDON`'s real context
(arg3 channel/chat type, arg4 sender — argument order per Blizzard's generated
docs, `ChatInfoDocumentation.lua:617-628`) instead of reading only the payload.

- **Answers travel the query's own transport.** A GUILD query is answered on
  GUILD, a PARTY/RAID/INSTANCE_CHAT query on the same, and a CHANNEL query on
  the channel only while the state machine says it carries. The pre-Stage-1
  code answered every query on CHANNEL, so guild- and party-askers were heard
  only by whoever was also in the sync channel.
- **A refused send is counted and retried, never confused with delivery.**
  `rawSend` reads the `SendAddonMessageResult` value — verified identical on
  all five supported client branches
  (`ChatConstantsDocumentation.lua:151-163` classic_era, `:154-166` forever:
  Success=0, AddonMessageThrottle=3, InvalidChannel=7, ChannelThrottle=8, among
  others) — and the classic-family legacy global's nil return, which counts as
  `sendNoInfo` rather than an error. A throttle refusal leaves the item queued
  with no token spent, so the message goes out on the next window; the
  pre-Stage-1 code popped the item and the message was lost forever.
- **The hidden channel has a proof state machine.** A joined channel id is no
  longer treated as "carries": a one-line probe (`P;<n>`, ignored by peers)
  is sent before the channel is trusted, `InvalidChannel` or sustained
  throttle strikes mark it dead and every send site stops aiming at it
  (including a digest or broadcast mid-flight), and a dead channel re-probes
  on its own after 120 seconds. More transports ride the same bucket: group
  broadcasts pick INSTANCE_CHAT inside a raid/pvp/arena instance instead of
  RAID, where the raid channel is partitioned.
- **A dead-transport query is a counted silent skip.** When a query's own
  transport cannot carry an answer (a dead or unjoined channel, or a query
  naming a group the client is no longer in), nothing is sent on any
  transport and the `answerNoTransport` outcome bucket counts it for
  `/ttgsdebug`. There is no whisper path anywhere: a background sync must
  never print user-visible chat noise, so dead-transport queries stay
  observable without sending anything — not even an answer to a WHISPER
  query, which would itself be a user-visible whisper event.
- **A 240-byte enqueue door.** An addon message dies at 255 bytes engine-side
  and the audit measured 319-byte digests against Stage-2 field plans
  (§3.2), so enqueue refuses anything over 240 instead of queueing an
  unsendable item ahead of real traffic. An over-long two-record digest pair
  splits into two single-record messages — the split initially dropped the
  second member entirely, which the harness check caught, so both halves
  travel. Inbound request ids are clamped to eight characters at the door;
  outgoing ids are fixed-width six, so no id rides a response whole.
- **Send-outcome counters are visible in `/ttgsdebug`** — send buckets
  (success/no-info/throttle/channel-throttle/invalid-channel/error/other),
  requeued count, probe count, the one-per-session self re-broadcast, the
  counted silent skips (dead-transport answers, version rejects,
  foreign-realm scan skips), and the channel state/id/strike counters as a
  snapshot.
- **The first-login hole is closed.** A broadcast that runs while the channel
  cannot carry arms a once-per-session memory; the moment the probe proves
  the channel carries, the local record goes out on it exactly once — peers
  who log in later finally learn about players who never re-geared.

The offline harness pins every one of these: same-transport answers, refused-send
counting and re-queue, probe/dead/re-probe timings, the once-per-session
re-broadcast, counted silent skips on dead-transport and WHISPER queries with
zero sends asserted on every transport, the 240-byte door and the two-single
split, and the eight-character inbound id cap — each failing against the
pre-Stage-1 behavior it exists to guard. Suite total unchanged in invocations,
green on Lua 5.1, Lua 5.4 and LuaJIT: 42 invocations, 42 passed;
`LINT=1` luacheck reports 0 warnings / 0 errors.

### Leaderboard feedback (browser Tier A)

- **The empty window says why it is empty.** The single empty-state line now
  distinguishes the situations it ran together. No records in the database
  reads `LB_EMPTY` ("No records yet. Scores sync while you play."); filters
  matching nobody keep the no-match message; a realm database holding only
  your own character reads `LB_ONLY_YOU`. All ten non-English locales
  translated these keys long ago — `LB_EMPTY`, `LB_ONLY_YOU` and
  `LB_NOT_ESTABLISHED` were simply never read until now.
- **Clicking the active sort header flips its direction.** Every column still
  opens descending — the order it always shipped with — and a repeat click on
  the same header reverses it; switching columns resets to descending. The
  "Sorted by" hint reports the direction the list actually faces, and the `#`
  column stays the GearScore rank in either direction, never a row position.
- **Row tooltips end with "Click to view gear"** — the `LB_TIP_CLICK_GEAR`
  key, translated in all eleven locales — so opening the gear panel is
  stated rather than discovered by accident.
- **"My Rank" tells you when there is nothing to jump to.** It used to land
  silently on row 1 for a character with no record, which read as a broken
  button. The footer now shows the previously dead `LB_NOT_ESTABLISHED` key
  ("Not ranked yet") in the brand colour, restored after a couple of seconds
  where timers exist (with a stale-token guard so a late timer cannot wipe a
  newer notice); a successful jump clears it, and a client without `C_Timer`
  simply keeps the note until the next repaint instead of erroring.
- **Class names are localized** in the class-filter dropdown and in the Spec
  column (`L["CLASS_"..token] or token`): "Mage", not "MAGE". Every locale
  now also carries `CLASS_EVOKER` — deDE "Rufer", frFR "Évocateur", esES/esMX
  "Evocador", itIT "Evocatore", koKR "기원사", ptBR "Evocador", ruRU
  "Пробудитель", zhCN "唤魔师", zhTW "喚能師" — so no class falls back to its
  raw token. Dropdown entries also carry the canonical
  UIDropDownMenu `value` field, so a selection is trackable apart from its
  displayed language.
- **A finished scan says so.** When the scanner's progress edge goes
  active→inactive, the browser shows "Scan complete - N players tracked"
  above the progress bar — N is the pool size the footer reports, so the two
  lines cannot disagree — through the `LB_SCAN_COMPLETE` key, translated in
  all eleven locales, and plays `SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON`
  behind `PlaySound`/`SOUNDKIT` guards: a client without the sound system
  degrades to the text alone, never an error. The line hides itself after a
  few seconds where timers exist, and the next scan clears it.
- **The sort arrows are arrows.** The sort-hint triangles shipped as
  `\226\152\148` / `\226\152\145` — codepoints U+2614 ☔ and U+2611 ☑, a byte
  slip of the intended triangles that said "UTF-8 triangles" in the comment
  above them and escaped every surviving review because the sort assertions
  are byte-agnostic. They now carry `\226\150\188` / `\226\150\178` (`▼` / `▲`),
  matching `LB_TOP` / `LB_MY_RANK_ARROW` in `enUS` — the ten translated locale
  files still carry a third byte sequence (`\226\152\160`) for `LB_TOP`, which
  is a separate defect from the sort hint and is not fixed here.

The focused leaderboard harness grew from 80 to 136 checks at the time, and the
later Stage-3/4 display pins and the Batch-7 label pins grew it further. It loads
`Locale/enUS.lua` before the browser, mirroring TOC order, so it pins resolved
strings rather than tokens: the three empty-state texts; the direction flip
and its hint arrow with the `#`-column invariant re-checked in both
directions; the tooltip hint; My-Rank-with-no-record with and without
`C_Timer`; the localized dropdown and Spec-column names with the localized
EVOKER name; and the scan-complete edge — status text, pool count, exactly one
sound per edge, and the guarded no-sound and no-timer degradations. The
engine-resolved spec name/icon/colour from numeric ids, the stored fallbacks,
the silent engine-absence path, and the faction-line omission are pinned
alongside, and the main harness pins the locale layer: TOC ships 11 locale
files, no locale defines a key enUS does not, translations preserve `%d`/`%s`
counts, and each translation differs from English on the probe keys.

### Storage hygiene (Stage 2)

- **A once-per-session login sweep walks every realm key.** The first
  `PLAYER_ENTERING_WORLD` handler that actually runs schedules
  `RankDB.PruneAllRealms` through `C_Timer.After(0)` — deferred out of the
  loading screen — with the once-arm set by the first callback that
  executes, and a client whose `C_Timer` callback never executes retries on
  the next rise instead of burning the once (audit §6.2 Stage 2 item 1). The
  pass prunes stale rows under the existing 60-day / `MAX_CAPACITY` rules,
  then deletes realm keys it emptied and any non-table junk key it finds.
- **Capping is amortized bookkeeping, not a full-table scan per insert** (the
  audit measured 21.5 ms/insert at the cap — item 2). A per-realm row
  counter, seeded lazily once per session with a single `pairs()` walk,
  decides when the cap bites, and a lazily built smallest-first heap of
  `{timestamp, guid}` candidates picks the evictee: oldest timestamp first,
  guid as the tiebreak, and the popped candidate is validated against the
  live row before it leaves — a forward-replaced row re-files with its live
  timestamp instead of evicting newer data, and a row that already left
  through a prune or purge is skipped. The visible contract is untouched:
  exactly `MAX_CAPACITY` rows at the cap, evictions strictly
  oldest-timestamp-first, and the reported count always equals the visible
  set.
- **New rows write the render keys and stop writing the dead weight (item 3).**
  `classID` and `specID` are stored as floored non-negative numbers (0 when
  unknown; `specID` capped at 9999, so the validator-max row has a true
  maximum) — they are what the browser derives the class token, colours and
  spec identity from at render — while `source` and `specIcon` stay unwritten
  (audit §2.2 dead weight). Reads stay tolerant: pre-hygiene rows keep every
  field they carry, keep ranking, and fall back to their stored class and
  spec-name strings where the ids are absent; inbound records carrying the
  dead fields are still accepted, the values simply ignored.
- **Records know no realm; everything files locally (item 4).** The wire
  carries no realm (Classic/Forever traffic is single-realm; only Retail is
  multi-realm, and realm-on-the-wire churned the tests for nothing), and
  inbound sync records file under the receiver's own realm table through the
  default routing — no wire realm is parsed, no record arrives with one, and
  no explicit-realm routing redirects anything. Per-realm DB keying is
  unchanged (the tables, the login prune and the cap all still work
  per-realm), and `StoreRecord`'s explicit realm argument still names a table
  for direct callers. The scan-time gate is unchanged too: a scanned player
  the client positively identifies as foreign (`UnitIsSameServer` == false
  through a `UnitTokenFromGUID` unit) skips the store, counted as
  `scanForeignRealm` for `/ttgsdebug`; anything undecidable still files,
  keeping the existing behaviour. Faction is storage-only and optional
  alongside it: only a positive Alliance/Horde verdict from the local scan
  (`UnitFactionGroup`) is kept, anything else stores as nil, and the row
  tooltip renders the faction line only when present.
- **`SAVED_VARIABLES_TOO_LARGE` finally gets a reaction (item 5; event
  payload per AddOnsDocumentation.lua:389 classic / :412 live).** For our
  own add-on name only, an aggressive prune runs — 7 days / `MAX_CAPACITY
  /2` (`PruneAggressive`) — deleting realm keys it empties, and it re-arms
  on every occurrence, because the failing write must stop being too large
  before the NEXT logout.

The load harness pins all five items with 39 named checks — the login
prune's window, key deletion (emptied realms and non-table junk keys) and
once-per-session arm; the cap's oldest-first eviction (timestamp ties break
by guid), forward-replace re-file and the count identity
through replacements, re-crossings and a wholesale prune; the versioned
wire stride with its old-format refusals and counted version rejects, the
local filing of every inbound record and the counted foreign-realm skips;
the render-key writes with legacy-row tolerance; and the `TOO_LARGE`
window, foreign-add-on refusal and re-armability — each failing against the
pre-Stage-2 behavior it exists to guard. Suite green on
Lua 5.1, Lua 5.4 and LuaJIT: 42 invocations, 42 passed, 403 checks on the
flagship era profile (414 on retail/forever); `LINT=1` luacheck reports
0 warnings / 0 errors.

### Wire diet (versioned stride)

Pre-release, once: the stride is versioned and the wire is on a diet.

- **One versioned stride: `R;1;guid;name;classID;gs;ilvl;timestamp;specID`.**
  Nine fields under an explicit `1` token. A record that does not carry this
  client's version — the ten-field pre-Stage-2 stride, the eleven-field
  Stage-2 stride, or any unknown future token — is refused cleanly, never
  raised, and counted as `versionReject` for `/ttgsdebug`. There are no
  compat shims: the wire is pre-release, so old payloads simply do not parse.
- **Off the wire: faction, realm, the class-name string, the spec-name
  string, and the whisper path.** Faction is storage-only and optional
  (a positive Alliance/Horde verdict from the local scan, nil otherwise);
  the realm never leaves the sender because inbound records always file
  under the receiver's own realm; the class token derives from `classID` at
  ingest through a static id→token map, so the string would be redundant
  bytes in every record. And the whisper fallback the Stage-1 work shipped
  is deleted end to end — send path, sender resolver, request ring, call
  site, debug counters, harness pins and this changelog's old subsection —
  replaced by the counted silent skip above.
- **Spec rides as a numeric id, empty when unknown.** The icon and the
  localized name derive at render through the engine's
  `GetSpecializationInfoByID` (a global on all five branches, verified in
  `SharedXML/UnitUtil.lua` on each), feature-detected with a pcall so a
  client without it degrades silently to the stored spec name, then the
  localized class name. No German client ever publishes "Elementar" to an
  English leaderboard again.
- **Measured savings (real serializer, standalone):** a typical record
  drops from 75 to 48 bytes (-36%), an S frame from 84 to 57; a
  validator-max record drops from 400 to 227 bytes, so even the largest
  sanitized row now fits the 240-byte door as a 236-byte S instead of being
  refused at enqueue. A two-record digest pair lands near 109 bytes —
  comfortably inside the door that used to need the split.
- **Storage reads stay tolerant of legacy rows.** Pre-hygiene rows keep
  every field they carry and rank through the same bookkeeping; the browser
  prefers the ids and falls back to the stored strings line by line — the
  faction line renders only when present, the spec column resolves
  engine → stored → localized class, and a missing icon hides the texture
  instead of drawing a broken box.

The harness pins the diet directly: the exact nine-field layout asserted
byte-for-byte, class-token derivation from `classID`, numeric `specID`
round-trips, faction/realm/spec-name absence on the wire, old-stride and
unknown-version refusals with their counted bucket, local filing of every
inbound record, and the render fallbacks (engine-resolved name/icon/colour,
stored fallbacks, silent engine absence, faction-line omission) in the
focused browser suite — each failing against the pre-diet behavior it
exists to guard.

### Cheap expanded fields (Stage 3)

Pre-release, once: the versioned stride grows from 9 to 13 fields.

- **One versioned stride: `R;2;guid;name;classID;gs;ilvl;timestamp;specID;guild;level;pvpRank;arena`.**
  Four fields appended and the version bumped from diet `"1"` — the
  version-gate refusal both ends already enforce (`versionReject`) makes this
  a clean break, never a dual-stride negotiation. Any diet-`"1"` payload is
  now refused and counted exactly like the older strides before it.
- **Guild is the expensive field, so it is capped, not just carried.**
  Sanitized like every other string field (a `";"` would shift the stride),
  hard-truncated to 24 chars, `""` when unknown — never `"Unknown"`-filled,
  which would be 7 bytes of noise a filter then has to special-case. Empty
  guild is data (unguilded), not absence: the positional parser keeps empty
  fields. Typical record ≈85 bytes (diet ≈70); a two-record digest pair lands
  near 180, inside the 240-byte door that needed the split. Validator-max
  rows (64-char name, 24-char guild, 128-char guid) still exceed the door even
  singly — handled, not prevented: the Stage-1 split degrades a fat pair into
  singles and the enqueue door refuses anything still over 240, counted as
  `enqueueOversize`. No new size path was added around either one.
- **Spec rides the existing numeric `specID` — no new wire field for it.**
  Stage 3 fills it honestly at capture (the engine's group-aware
  `C_SpecializationInfo.GetSpecialization` form, then
  `GetInspectSpecialization` for inspect targets, both pcall-guarded) and
  keeps localizing it at render through `GetSpecializationInfoByID`.
  Classic-family clients resolve nothing useful here, so the positive-number
  value test stores `0` rather than inventing an encoding (open question Q3
  stays open). Never derived by string-matching the localized name.
- **PvP is a per-client snapshot with the record's own timestamp.**
  Classic Era fills `pvpRank` with the honor rank number when honor data is
  already present at scan-complete time (never stalls the scan); TBC/Wrath
  fills `arena` with the best inspectable rating across brackets (max of team
  and teamless paths) under the same presence gate. Retail/Forever wire both
  fields `0`, always, detected by the modern rated-inspect surface
  (`C_PaperDollInfo.GetInspectRatedBGData`) rather than by client identity —
  and the browser never renders synced PvP there. No separate PvP timestamp:
  the 60-day prune bounds its worst age, and it rides the record on change
  only, never in the digest preference.
- **Storage stays inside the §6.3 budget.** Per-record growth over the diet
  shape is ≈75–105 bytes file-side (field names plus values) against the
  ≈6 MiB `ranks` target; no new machinery (count cap, age prune, aggressive
  prune all unchanged). Old rows default additively (`""`/`0`), render
  blanks, and converge on refresh-or-prune — never a rewrite pass.
- **Browser: guild text filter, level column + sort, advisory PvP lines.**
  A second text input beside the search box narrows on guild substring
  (case-insensitive plain find); no level filter control, only the column
  (narrow, blank when unknown) with flips through the existing sortable-column
  machinery while `#` stays the GearScore rank both ways. The row tooltip
  gains the guild line and the PvP lines (Era/TBC/Wrath: engine-localized
  rank name or raw number, raw arena best — muted, never styled as
  authoritative as GS). No guild column: the control row is already full, and
  the filter plus the tooltip carry the visibility.

The harness pins all of it with twenty-eight named checks — the R2 thirteen-field
round-trip, the diet-`"1"` refusal with its counted bucket against R2
acceptance, the typical-pair-inside-240 and the validator-max
split-or-refuse (both failing pre-Stage-3 on the missing guild, not the
size), guild truncation with empty-stays-empty, the R2-fed specID-0
fallback and nonzero localization through the real wire, persistence plus
60-day pruning of the new fields, old-row blank defaults, the guild filter
narrowing beside the surviving unguilded rows, the level column with its
sort flip and `#` invariant, the modern-surface suppression of synced
arena beside the classic-surface render, and the `/ttgsdebug` snapshot
still enumerating after the stride change — each failing against the
pre-Stage-3 behavior it exists to guard. Suite green on
Lua 5.1, Lua 5.4 and LuaJIT; `LINT=1` luacheck reports 0 warnings / 0 errors.

### Gear on demand (Stage 4)

Pre-release, additive: gear travels only when asked for, never in the record.

- **One query, one-or-more answers: `G;<ver>;<reqID>;<guid>` asks,
  `D;<ver>;<reqID>;<guid>;<t>;<seq>/<of>;<blob>` answers.** The version sits
  in field 2 like every other type, so the diet's `versionReject` gate
  covers gear with no new version bucket; the request id echoes at eight
  characters like every other response. `<t>` is the sender's server-time
  stamp for the gear — the dedup clock (older `D` never overwrites, equal-`t`
  fills only missing slots, a missing `t` stamps 0, which never overwrites an
  existing row but still files when nothing is stored yet).
  The blob packs `slot=itemID` pairs in `REQUIRED_SLOTS` order, empty slots
  omitted, IDs only: a typical full set rides one `D` near 150–195 bytes
  (~45–90 bytes of door headroom past the ~49-byte head), and a
  validator-long answer chunks at pair boundaries, greediest-first, each
  chunk with full framing inside 240.
  `of` caps at 4 (a full set needs at most two); anything past it is refused
  and counted, never truncated. No links, enchants, gems, names or stats ever
  ride; no compression (measured 57% on the blob alone — not worth a new
  dependency against a door plus chunking that already bounds the worst
  case).
- **Same transport, counted silence, no whisper anywhere.** A `D` answers
  only through the existing `answerForQuery` (GUILD→GUILD, PARTY→PARTY,
  CHANNEL only while the probe says it carries); a dead transport reuses the
  counted `answerNoTransport` skip — the failure the dead-channel check pins
  with zero sends asserted on every transport. Old clients ignore `G`/`D`
  by first byte, like the probe before them; no compat shim, the wire is
  pre-release.
- **Session truth answers; persistence is a bounded fallback.**
  The owner answers from the live `Scanner` revision, a peer only from a
  fresh remote entry — missing, pending, unavailable or expired sends
  nothing and counts `gearNoData`, never a guess. The receiver files every
  chunk into `TacoTipExtrasDB.gear` (`[realm][guid] = {t, ids}`), created
  lazily, capped at 2,000 rows per realm plus the same 60-day age prune as
  ranks (~0.3 MiB, inside the 0.5 MiB gear budget; the aggressive
  `SAVED_VARIABLES_TOO_LARGE` pass arrives as 7 days / 1,000 rows, so gear
  halves before ranks do). Count eviction is a plain pairs-count at prune
  time — no heap, no coupling to the rank bookkeeping — and the owner's own
  guid is exempt from it (re-persisted on every own scan) but never from the
  age prune. Emptied realm keys are deleted, never orphaned.
- **One G storm cannot starve rank sync.** Gear shares the bucket, the queue
  and the token spend — no second bucket, no direct enqueue from the query
  path. Flood control is per sender (a 64-entry ring, same 20-second value
  as the query gate: a repeat from the same sender inside the window
  coalesces and counts `gearCoalesced`, a different sender is never
  suppressed by another's); the shared query gate is deliberately not armed
  by gear answers, so rank `S`/`T` keeps its FIFO priority. When one `G`
  triggers both, the own-record `S` enqueues before any `D` chunk. A full
  queue drops the gear answer's `S` and every `D` chunk (counted at the door
  bucket), never the probe and never by evicting older traffic.
- **The panel renders fresh, then persisted, then honest.**
  A fresh session entry renders exactly as before; otherwise persisted IDs
  render dimmed (`|cff808080`) as `item:<id>` literals with a "Last synced
  … (item IDs only)" note — English with the existing relative-time
  fallback, zero new locale keys — and only when neither exists does the
  `GEAR_NOT_SCANNED` note appear. The session leg resolves names at display
  through the existing async item path where the client offers it; the
  persisted leg renders `item:<id>` literals only, never names from storage;
  no GS is ever recomputed from synced IDs.

The harness pins all of it with thirty-nine named checks — the owned-guid
single-`D` on GUILD with its byte shape and `S`-before-`D` order, the PARTY
same-transport answer, the dead-channel counted skip with no whisper on any
transport, the unknown-version refusal on both types, the unknown-guid
`gearNoData` and empty-guid `gearBadGuid` silences, the validator-long
`1/2 + 2/2` split with disjoint ordered halves under the door, the
four-chunk-cap refusal, the stale-`D` preservation beside the newer-`D`
merge, the storm sequence (the query's `S` first, every `D` emitted, the
digest surviving, nothing refused, distinct senders uncoalesced) with the
same-sender triple yielding one `D`, the eight-character `G`-id echo, the
cap/local-exempt/realm-scoping prune, the age prune with orphan-key
deletion, the aggressive halving beside surviving ranks, the same-`t`
chunk-merge reassembly, the five gear buckets beside the surviving old ones
in `/ttgsdebug`, and the panel's three precedence legs with the
`D`-ingest-without-rescan render — each failing against the pre-Stage-4
behavior it exists to guard. Suite green on
Lua 5.1, Lua 5.4 and LuaJIT; `LINT=1` luacheck reports 0 warnings / 0 errors.

### Browser widgets and visuals (Stage 5)

Pre-release, display-only: zero wire bytes — no stride field, no `G`/`D`
grammar change, no version bump, no `RECORD_FIELDS`/`WIRE_VERSION` touch —
and zero persisted bytes per row.

- **Search becomes standard and debounced.** The filter box builds on the
  `SearchBoxTemplate` affordance (magnifier, clear button, instruction text)
  with the current `InputBoxTemplate` construction as the fallback, and
  keystrokes flush through one 0.2 s `C_Timer` debounce instead of a full
  re-sort per keystroke; without `C_Timer` the search renders synchronously,
  exactly as before.
- **Icons and colour resolve at render.** The class dropdown carries a class
  icon per entry and each row name gains a 14px class atlas beside it (the
  existing 14px spec-icon pattern), both through a guarded `GetClassAtlas`
  that hides on failure; the class-colour bar and name colour are untouched.
  The hard-coded colour table is now the last fallback behind
  `CUSTOM_CLASS_COLORS` (type-guarded community convention, never a
  dependency) and the live `RAID_CLASS_COLORS`. Rows highlight with the
  standard `UI-QuestTitleHighlight` texture behind the brand overlay.
- **The browser explains itself.** A muted strip under the control row
  reports pool size, top GearScore and realm-average GearScore from rows
  already in hand (hidden while loading and on an empty pool); rows stamped
  at or after the browser opened carry a 2px brand tick, so sync progress
  reads without re-reading the scan bar.
- **Chrome, density, tooltip line.** The window builds on
  `ButtonFrameTemplate` with the hand-rolled DialogFrame backdrop as the
  pixel-identical fallback (no template child ever assumed); a "Comfortable
  rows" checkbox rebuilds the list at 32px rows (default stays 26px, one
  boolean in the existing settings table). The gear panel appends the slot's
  item level plus enchant/socket dots when rendering from a live session
  revision — resolved at display through `C_Item.GetItemInfo`, never
  persisted, never synced; persisted gear keeps its dimmed ID literals with
  the last-synced note. The unit tooltip gains one trailing muted line, "Rank
  synced: \<relative\>" (only for rows older than the session), covered by
  the render change gate. The earlier "Gear: N/17 slots" count line is gone:
  removed from the tooltip, the locale table, and the harness pins, which now
  assert its absence. `Up`/`Down` moves an entry-anchored focus ring, `Enter` opens that
  row's gear; empty lists no-op.
- **Browser layering, gear empty-state, Era grading.** The leaderboard opens above the Settings canvas (`FULLSCREEN_DIALOG` + top-level, re-applied on rebuild/reopen, still below hover tooltips); the gear panel is a child of the browser at a higher level with a matched opaque backdrop, so it can never slip behind the rows. A panel with no usable gear now says so (`Gear data is unavailable for this player right now. Press Scan now in the leaderboard, then try again.`) instead of rendering blank or `item:0`. Browser grade colors route through the adapter's per-client bracket first (Era 1400 reads Artifact red in the 200 domain, TBC 1400 Superior blue in the 400 domain), falling back to the old relative scale with no adapter.
- **Not shipped.** Virtualized scrolling (`HybridScrollFrame`) stays out by
  default: no measurement shows the fixed-12 list dropping frames, and sort
  cost dominates either way. It ships only on measured realm need.

The harness pins it with seventeen named checks — the search template and
its fallback, class icons with atlas degradation, hover texture with the
player overlay intact, the colour chain with a non-table `CUSTOM` guard,
debounce flush-vs-keystroke with the no-timer sync path, the strip's
empty/pool/top/average states with the `#` invariant, fresh ticks for
session-new rows only, the Stage-3 level/guild `#` invariant across the
direction flip, ButtonFrame construction with fallback rows, the density
rebuild at both heights, session iLvl suffix beside persisted literals with
uncached and unscanned states, session-only dots, the `D`-ingest panel
refresh, tooltip freshness line in every data state, keyboard focus
with entry-anchored re-sort survival, and the `GetDebugState` shape identity
proving display-only stayed display-only — the virtualized-list check
recorded NOT-APPLICABLE with the realm-evidence link. Suite green on
Lua 5.1, Lua 5.4 and LuaJIT; `LINT=1` luacheck reports 0 warnings / 0 errors.

### Batch 7 — the gear panel's hand row named a client global that does not exist

- **The hand slot's label was English in every client and every language.**
  The gear panel labels each row with the CLIENT's own `INVTYPE_*` string, so
  the panel reads in the player's language without this add-on being
  translated. The hand row named `INVTYPE_HANDS` — a name that exists in
  **NONE** of the five supported clients, so that one row always fell back to
  the English literal, in every language, while every other row was localized.

  Verified in the FrameXML mirror (`wow-ui-source`) on all five branches:
  `INVTYPE_HANDS` matches nowhere on `origin/classic_era`,
  `origin/classic_anniversary`, `origin/classic_titan`, `origin/forever` or
  `origin/live`, while `INVTYPE_HAND` is present on every one of them —
  `Interface/AddOns/Blizzard_EncounterJournal/Cata/Blizzard_EncounterJournal.lua:126`
  on classic_era / classic_anniversary / classic_titan / live, and
  `Interface/AddOns/Blizzard_EncounterJournal/Mainline/Blizzard_EncounterJournal.lua:176`
  on forever. The row now names `INVTYPE_HAND` and falls back to `"Hand"`. The
  back slot keeps `INVTYPE_CLOAK`, which exists on all five branches (English
  string "Back"). The comment above the table now cites the five branch names
  and the file:line, replacing the old "classic_era anniversary / titanforge"
  wording.

- **The label path is now pinned.** `RankBrowser.GetSlotRows()` exposes the
  17 slot rows read-only (debug only — no display or behaviour change), and
  the harness defines the client's 15 distinct `INVTYPE_*` globals with
  marker values that are deliberately not a real language: this harness must
  never invent a translation. Three things are asserted — the client's global
  is used when it is present, the English fallback is used when it is absent,
  and every one of the 17 rows names a global the client actually publishes,
  so a typo in one name fails the suite instead of degrading that one row to
  English with nothing to show for it. Revert-to-fail proven on Lua 5.1, Lua
  5.4 and LuaJIT (5 checks red with `INVTYPE_HANDS` restored).

### Mirror citations are now branch-qualified (comments only)

- The strata comment above the browser's placement constants cited two
  branches. `GameMenuFrame` is `toplevel="true" frameStrata="DIALOG"` on
  **all five** branches
  (`Interface/AddOns/Blizzard_GameMenu/Shared/GameMenuFrame.xml:4`, and
  `:7` on `origin/forever`, whose file carries an extra button template), and
  `SettingsPanel` is `toplevel="true" frameStrata="HIGH"` on **all five**
  (`Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml:4` in
  every branch). The ordering chain the comment derives from them is
  unchanged. Comments only — no behaviour change.

### The harness could pass a call it should have rejected (harness-only)

- The MAIN harnesses call `check(name, cond, detail)`; these harnesses call
  `check(cond, label, detail)`. The call shape is identical, so a MAIN-style
  call copied in here is read the other way round — the string name lands in
  the condition slot, where it is truthy, and the call passes **silently**.
  Both `check()` implementations now detect the swapped order (first argument
  a string AND second argument a boolean — a shape no legitimate call has) and
  fail loudly, naming the swap and the shape this harness uses. Pinned by a
  deliberately swapped call that must be rejected and must never count as a
  pass; revert-to-fail proven on Lua 5.1, Lua 5.4 and LuaJIT in both
  harnesses.

### Release packaging and licence notes

- **`THIRD_PARTY_NOTICES.md` described a product that no longer exists.** It
  named "TacoTip GearScore Enhancer", credited the TacoTip dependency to
  `kebabstorm` at version 0.1.4 targeting TacoTip 0.5.1, and linked the slug
  `tacotip-gearscore-talents` rather than the `tacotip-gearscore` the READMEs
  use. The file now names the product **TacoTip Extras** at **1.2.3**, states
  the enforced minimum TacoTip version — **0.8.0**, from
  `MINIMUM_TACOTIP_VERSION` at `TacoTip_Extras/TacoTipAdapter.lua:44` — uses
  the project URL the READMEs use, and carries the same GearScoreTBCClassic
  attribution as the main add-on's notices, with the full required MIT text
  kept verbatim. `LibForeverInspector`, which this add-on reaches through
  TacoTip and does not bundle, is recorded as **UNKNOWN** for both license and
  author — the repository's established posture for a bundled file that states
  neither, not a new claim.
- **The package had no packaging rules and no verification path.** The
  repository root's `.gitattributes` keeps `/TacoTip_Extras/**` out of the
  TacoTip archive — a TacoTip package must never carry a second `.toc` — but
  the Extras subtree itself had none, so a naive package would have shipped
  `Tests/`, the luacheck config and the marketing PNGs. `TacoTip_Extras/.gitattributes`
  now excludes `/Tests/**`, `/.luacheckrc` and the PNGs and keeps `tt-2.tga`,
  which the TOC's `## IconTexture` points at. `Tools/verify_release_extras.sh`
  builds the Extras archive and asserts exactly one `.toc`, the 23 runtime
  `.lua` the TOC lists, all 11 `Locale/*.lua`, the icon, and
  README/CHANGELOG/LICENSE/THIRD_PARTY_NOTICES — and nothing else.
- **Verified:** `bash Tools/verify_release_extras.sh` → **PASS** — 29 files
  from HEAD, one `.toc`, 23 TOC-listed runtime files, 11 locales, the icon, the
  four documents, nothing else. `bash TacoTip_Extras/Tests/harness/run_all.sh`
  → **42 invocations: 42 passed, 0 failed**.

### Publish-readiness fixes (companion review)

Six defects the final review raised on the companion, all fixed in this
section. Each is pinned in the offline harness and each pin was reverted to
confirm it fails, then restored.

- **The level-70 rule is now the user's setting, not a hard-wired default.**
  `Scoring.Evaluate(revision, policy)` takes a policy, and **no production call
  site passed one**, so the scorer's own internal default — "restricted to
  level 70" — applied to every player on every client
  (`Scoring.lua:687-737`). The Options checkbox only flipped the *render*
  gate, so unchecking it made Potential GS / Delta / Completion read
  "Unavailable" instead of showing a value; on Classic Era and WoW Forever
  (level cap 60) the three metrics never appeared for anybody at all.
  `Core.GetEnhancementPolicy()` (`Core.lua:377-406`) is now the single place
  that reads the setting and hands it to the scorer, both scan call sites pass
  it (`Scanner.lua:801`, `Scanner.lua:994`), a **nil** policy is an explicit
  failure with a named reason instead of a silent restriction
  (`Scoring.lua:687-706`), and the result records the policy it was computed
  under (`Scoring.lua:772`). Changing the setting re-evaluates the cached
  *revision* — no rescan, no re-inspection — through `Scanner.Reevaluate()`
  (`Scanner.lua:1150-1192`, `Cache.lua:299-337`), driven by the checkbox
  handler (`Options.lua:1199-1225`). The shipped default (on) still restricts
  to level 70.
- **A TacoTip upgrade no longer locks the tooltip takeover forever.** The
  recovery journal's identity *was* the capability fingerprint, and the
  fingerprint contains the TacoTip version (`TacoTipAdapter.lua:573-593` in
  the pre-fix file), so upgrading TacoTip changed the fingerprint, the journal
  left on disk stopped matching, and the adapter latched a conflict that was
  never cleared — `conflictLocked` was set in five places and reset in none.
  Because `/reload` does not fire `PLAYER_LOGOUT`, the journal stayed on disk
  and the Extras tooltip surface stayed dead across every reload, while the
  main add-on's `show_gs_player` (which Extras had forced to `false`) was
  never restored. The journal's identity is now stable — surface, managed
  key and a schema number (`TacoTipAdapter.lua:97`, `:1679-1712`) — with the
  fingerprint kept as a diagnostic only. The recovery is **restorative**: if
  the setting still holds the value Extras forced, the original value is
  restored, the journal is cleared and the takeover resumes
  (`TacoTipAdapter.lua:1726-1795`); a setting the user changed themselves is
  left alone and the takeover is refused. A conflict is re-evaluated whenever
  the configuration is re-read (`TacoTipAdapter.lua:1844-1866`), and the
  reason is stated in chat exactly once per session
  (`TacoTipAdapter.lua:1647-1672`) so the state is never silent.
- **The persisted gear table is capped at insert, not only at the next
  prune.** `TacoTipExtrasDB.gear` had a documented 2,000-row-per-realm cap
  that only the prune pass enforced (login, or the
  `SAVED_VARIABLES_TOO_LARGE` response), so between two prunes the table grew
  without bound — every inbound answer added a row — in the very file the
  client writes synchronously at logout. The cap is now enforced at insert,
  with the same amortized count and lazy oldest-first heap the rank table
  uses (`RankDB.lua:766-802`, `:985-1060`).
- **Inbound queries are rate limited.** A query is a broadcast: every client
  on the channel heard it and answered it through a jittered timer, one timer
  per inbound payload, with nothing downstream but the send queue's own
  50-message cap — which bounds the *messages*, not the *timers*. A fixed
  window now admits 64 queries per 10 seconds and refuses the rest before any
  timer is scheduled (`RankSync.lua:755-790`, `:1292`, `:1335`), counting each
  refusal in the debug state (`/ttgsdebug`).
- **A remote name can no longer repaint the leaderboard.** The wire carried
  names and guilds with their WoW markup intact, so a remote name containing
  `|cff00ff00` could repaint another player's row, their row tooltip and
  their gear-panel title. The stored text is now sanitised
  (`RankDB.lua:254-272`): the markup and the escape character are removed, so
  what is rendered is the name's own text. The wire format is unchanged.
- **The bundled inspector no longer takes a shared library name by force.**
  It published an alias under the name the original library used, which
  displaced a real `LibClassicInspector` another add-on had already registered
  and downgraded the minor recorded for it
  (`Libs/LibForeverInspector/LibForeverInspector.lua:18-48`). The alias is now
  claimed only when the name is free, or when the entry already there is the
  same library. TacoTip resolves the inspector under its own name, so nothing
  else changed.

**Verified:** `bash TacoTip_Extras/Tests/harness/run_all.sh` → **42
invocations: 42 passed, 0 failed** on Lua 5.1, Lua 5.4 and LuaJIT (14
invocations each: the five-client load matrix, seven variants, and the two
focused leaderboard runs). `cd TacoTip_Extras && luacheck .` → **0 warnings /
0 errors in 26 files**. Every pin above was reverted to fail and restored to
pass; the main add-on's own harness (which loads the bundled inspector) still
reports **70 invocations: 70 passed, 0 failed**.

### The last three HIGHs, the socket capacity, and the release status

The final pre-publish hunt (`bench/audits/2026-10-19-final-hunter.md`) raised
three HIGHs, one socket defect and a handful of cheap ones. All are closed
here. Every pin below was reverted to fail and restored to pass.

- **The ten non-English locales had their format specifiers stripped.** The
  `%` byte was missing from every conversion specifier in `LB_SORTED_BY`,
  `LB_FOOTER_NO_RANK` and `LB_FOOTER_STANDING` in
  `Locale/{deDE,esES,esMX,frFR,itIT,koKR,ptBR,ruRU,zhCN,zhTW}.lua:14,15,20`
  — so `string.format` returned the format string unchanged and the
  leaderboard footer rendered the player's own standing as a literal `#d`,
  with the sort readout as `s s`. The specifiers are restored to enUS's shape
  (`Locale/enUS.lua:211,255-257`), each language keeping its own wording
  around them. The harness now compares the **ordered sequence** of conversion
  specifiers in every locale against enUS's sequence for the same key
  (`Tests/harness/load_test.lua:1683`) and renders the ruRU footer with real
  numbers (`:1698`) — the old check compared the translation against itself
  (`count()` closed over `value`), which is why it stayed green through the
  whole defect. `SORT_LEVEL_DESC` is now present in every locale too
  (`:229`), so the non-English sort readout names its own column.

- **The tooltip driver's `rendering` latch can no longer be stranded.** It was
  set on entry to the render and cleared only on four *normal* returns, so any
  raise in between left it true for the rest of the session and the Extras
  tooltip surface stopped rendering — with no error, no counter and no way
  back short of `/reload`. The latch now lives in a wrapper that xpcalls the
  render body and releases it on every path, including the raising one
  (`Tooltips.lua:1398`; the body is `:1333`). The failure is counted, the
  message is recorded, and the repeat count and the last few suppressed
  messages are kept in a bounded ring — the same shape as the main add-on's
  `handlePipelineError`, mirrored rather than copied (`Tooltips.lua:92-158`).
  The counters ride on `Tooltips.GetDriverState()` (`:1557`).

- **`/ttgsdebug` now prints every diagnostic counter.** They were all
  reachable only from the test harness — the code comments said "surfaced in
  GetDebugState below", and `GetDebugState` was read by nothing outside the
  harness. A counter no user can see is a counter that cannot be acted on: the
  render-latch wedge, a swallowed rank-record raise, a row-tooltip
  truncation, a score-colour fallback and a module that never started were
  all invisible. `/ttgsdebug` now prints a **surfaces** block
  (`Core.lua:730-784`): driver mode, renders, rows and poll ticks; the render
  errors; the rank-record errors; the row-tooltip errors; the score-colour
  fallbacks with their last reason; the cache and scanner listener errors; the
  refused records and the queue evictions; and the initialize-failure list.
  The harness asserts on the **printed text**, against each counter's own
  accessor value (`Tests/harness/load_test.lua:4779`, `:4815`, `:4838`), so
  the surface cannot rot again.

- **The socket capacity comes from the documented API, and the cross-check now
  runs both ways.** The capacity used to be the SUM of the stat table's
  `EMPTY_SOCKET*` values, read out of `GetItemStats`. Those key names are
  ENGINE-side — the FrameXML mirror carries the UI source and the generated
  API documentation, not the engine's stat table — so the mirror could
  neither confirm the names nor say whether the values count socket **slots**
  or socket **empties**. The only evidence for them was the harness's own
  client mock, and that mock wrote a **fixed** `EMPTY_SOCKET1`,
  `EMPTY_SOCKET2`, `EMPTY_SOCKET3` triple for **every** link. A fixed triple
  is not a socket count: it is the same three slots for every item, so a
  one-socket item published **two** empty sockets where the truth is zero, a
  sockless item published **three** where the truth is zero, and the published
  Potential GS, Delta and Completion came out **above what the item
  justified**.

  **Where the number comes from now.** `C_Item.GetItemNumSockets(itemInfo)`,
  in the call shape Blizzard itself uses.
  `Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua:854`
  on `origin/live` (`:876` on `origin/forever`, `:586` on `origin/classic_era`
  and on the same line of `origin/classic_anniversary` and
  `origin/classic_titan`) documents one `itemInfo` argument and one
  `socketCount` return. The generated docs name the argument `itemInfo` — an
  opaque item handle — and do not say how to build one from a link;
  **Blizzard's own code settles that**:
  `Interface/AddOns/Blizzard_UIPanels_Game/Mainline/PaperDollFrame.lua:1728`
  feeds `GetInventoryItemLink("player", ...)` into `SetItem`, and `:2775`
  passes that link **straight** into `C_Item.GetItemNumSockets(item)`. The
  link **is** the `itemInfo` argument, and the add-on already holds it
  (`Scanner.lua:514-552`, `readSocketCapacity`). The sibling API
  `C_Item.GetItemGemID(itemInfo, index)` (`ItemDocumentation.lua:512` on
  `origin/live`, `:534` on `origin/forever`, `:321` on `origin/classic_era`)
  is indexed from **one** over the socket positions — `PaperDollFrame.lua:2777-2780`
  loops `for index, slot in ipairs(self.Slots)` and reads
  `C_Item.GetItemGemID(item, index)` — and it is deliberately **not** used to
  publish a number here, because it answers for the item *template* while the
  add-on's gems come from the **equipped** item's link.

  **The cross-check is bidirectional.** The item's own gem list — parsed from
  the equipped item's link — is still the cross-check, and `Scoring`'s
  `readSocketEvidence` (`Scoring.lua:538-600`) now rejects a capacity that
  contradicts it in **either** direction: **too small** (the capacity cannot
  hold a gem the link reports — the *contradictory*
  `socket-gem-mismatch-N`) and **too large** (the capacity exceeds the three
  gem positions an item link carries — the *contradictory*
  `socket-capacity-exceeds-gem-list`). The old cross-check only ever
  rejected the first, so a count above what the item's gems could account for
  was used as read and could publish a number above what the item justifies.
  A capacity that contradicts the item's gems in either direction now renders
  the socket-based metrics **unavailable, never a number**.

  **The Classic clients are untouched.** The scope gate is still
  `GetItemStats` — a MAINLINE-FAMILY API, documented on `origin/live` and
  `origin/forever` and absent from the whole `Interface` tree of
  `classic_era`, `classic_anniversary` and `classic_titan` — so **Classic
  Era, TBC Anniversary and Titanforge keep their shipped degradation**: the
  empty-socket count, the completion percentage and the potential total are
  omitted rather than guessed. `C_Item.GetItemNumSockets` is documented on
  the Classic branches too, and the gate deliberately **does not** widen to
  it: the Classic clients' behaviour is a published, documented contract, and
  widening it would change published numbers on clients that cannot be
  tested before publish. The harness models that API on **every** client, so
  the Classic degradation is proved to be the **gate's** doing and not an
  accident of the model (`Tests/harness/load_test.lua:2753`, `:2762`).

  **What the numbers are now.** On **Retail and WoW Forever** the capacity is
  the item's own socket count rather than a fixed three, so the empty-socket
  count, Completion and Potential GS change **again** for any item whose
  socket count is not three: a one-socket item with one gem publishes
  **zero** empty sockets where the fixed triple published two, and a
  sockless item publishes **zero** where the fixed triple published three.
  The metrics remain subject to the level-70 display rule, which hides them
  below level 70 while it is on. On the three Classic clients nothing
  changes: the socket path stays absent.

  **What is still unconfirmed.** The mirror confirms the API's *presence*,
  its *argument shape* and its *return shape*; it does not say what a live
  client returns for an item whose template data is not loaded, so the read
  is `pcall`-guarded and a failed or non-integer answer is withheld
  (`socket-capacity-unavailable` / `socket-capacity-invalid`) rather than
  guessed. The `GetItemGemID` per-socket semantics for an equipped link are
  **not** confirmed from the mirror either, which is exactly why they are
  not used to publish a number.

- **The Options panel no longer shows the raw socket-mismatch code.** The
  *too small* branch of the cross-check reports a DYNAMIC reason code — the
  socket position that contradicts the capacity is part of the code itself
  (`socket-gem-mismatch-2`) — so no exact-key label table can hold it, and
  the panel rendered the raw code to the player. The label lookup is now a
  small resolver (`Options.lua:320`): an exact key in `ENHANCEMENT_REASONS`
  still wins, and a code matching the family pattern
  (`Options.lua:314`) resolves to the family sentence, so a new index needs
  no new map entry. The panel reads **"the item's socket count and its gem
  list disagree"**. The index is an internal socket position and is not
  something a player can act on, so the family carries **no digit** and
  **no raw code** in the player-facing line (`Options.lua:1102`); the raw code
  stays exactly where it was — the diagnostic-slot blocker line, which shows it
  for every reason, mapped or not. No other reason changes shape: the
  harness pins a reason outside the family to the exact line it rendered
  before (`Tests/harness/load_test.lua:3272`).

- **The silent counters now count, and the silent failures now speak.**
  A raising listener in the cache or the scanner's fan-out is counted with
  its message (`Cache.lua:111`, `Scanner.lua:165`; accessors at `Cache.lua:346`
  and `Scanner.lua:1309`) — the entry or the state had already been mutated
  when the listener raised, so the update was being lost with nothing said.
  A record the validator refuses is counted with the reason, on both the
  digest and the single-record arm (`RankSync.lua:1278`, `:1307`), where the
  version mismatch on the very same path was already counted. The 50-message
  send-queue cap now counts the eviction and names the kind of message it
  dropped (`RankSync.lua:496`). An incompatible TacoTip is recorded as an
  initialization failure with one chat line naming the adapter's internal
  reason — it refuses by *returning* `false`, which no `pcall` can see
  (`Core.lua:856`, `:907`, `:931`) — and a module that is present but not
  callable is recorded the same way (`Core.lua:880`).

- **The release status in the README was wrong.** The CurseForge listing
  exists and serves **1.2.2**; the front matter said `status: unreleased`,
  pointed `project_url` at the stale `/preview` form, and claimed the add-on
  was "not maintained by the TacoTip author" — stale since 1.2.0 unified the
  authorship on AcidBomb. `README.md:19`, `:25`, `:33`, `:35` and `:190` now
  say `status: released`, point at the live listing, drop that claim, and
  record that the listing exists and serves 1.2.2 while **1.2.3 ships
  alongside TacoTip 0.8.4**. No publication date is claimed for 1.2.3.

**Verified:** `bash TacoTip_Extras/Tests/harness/run_all.sh` → **42
invocations: 42 passed, 0 failed** on Lua 5.1, Lua 5.4 and LuaJIT; the
five-client load matrix and the seven variants run on each interpreter, plus
the two focused leaderboard runs (496 checks on Classic Era, 528 on Retail).
`cd TacoTip_Extras && luacheck .` → **0 warnings / 0 errors in 26 files**.
`bash Tools/verify_release_extras.sh` → **PASS**. Every pin above was
reverted to fail and restored to pass — the locale pin on a stripped `%`, the
latch pin on a stranded latch, and the socket pins on five separate
mutations: the capacity source put back on the stat-table sum (five pins red,
and the Classic clients unchanged), the cross-check's too-large branch
removed, the cross-check's too-small branch removed, the socket accounting
counting every socket as filled, and the `GetItemStats` scope gate removed
(the Classic degradation pin goes red, which is the proof that the gate is
the gate).

---

### Silent-failure audit: nine findings, all fixed

The final silent-failure audit of the 1.2.3 tree returned two findings rated
MEDIUM and seven rated LOW. Every one of them was a path where the add-on
*looked* like it was working and was not. All nine are fixed below, and each
fix is pinned by the offline harness.

#### The gear panel is closed with the browser, and a rebuild cannot leave it

#### showing stale gear

- **Closing the leaderboard now closes the gear panel with it.**
  `RankBrowser.CloseGear` existed and had **no callers at all**. The panel is
  a `SetToplevel(true)` child of the browser, so its visibility rested on an
  engine rule this add-on did not depend on. The browser's hide branch, the
  rebuild and the Escape handler now all go through the one close function,
  so the panel's fate is decided by the add-on and not by frame ordering.
- **A rebuild re-renders the panel from live data.** `RebuildUI` discards the
  browser frame; a panel left open across that swap kept showing the rows it
  had drawn for the frame that no longer existed. The panel is now closed
  before the frame swap and re-rendered after the re-parenting, so what it
  shows afterwards is read again from the Scanner cache and the RankDB gear
  table.

#### A raising scorer is counted and surfaced

- **The level-70 toggle can no longer silently do nothing.** The gate is part
  of the *scored* result, so changing it has to re-run the scorer over the
  cached revision. A scorer that raised left the cached verdict — computed
  under the **old** policy — exactly where it was, and the caller discarded
  even the `pcall`'s boolean: the checkbox flipped, the setting was written,
  the metrics kept the old verdict, and nothing said so. `Scanner.Reevaluate`
  now captures the failure, **counts** it, prints **one line naming it**, and
  returns how many evaluations failed, so the caller stops discarding the
  outcome. The counter is in the `/ttgsdebug` surfaces block
  (`scanner-reevaluate-errors=`).

#### The rest

- **The footer's two buttons no longer overlap.** "Top" (80 wide, anchored
  122 px from the right edge) and "My Rank" (90 wide, anchored 34 px) shared
  2 px of pixels, so which of them a click at that strip reached was a
  matter of frame order. "Top" now sits at 126 px, which leaves a 2 px
  gutter.
- **The tooltip-mode dropdown reads in the player's language.** It was the
  one control the player reads the mode from, and it carried the English
  literals — "Disabled", "Minimal", "Compact", "Detailed" — in every locale.
  The labels now come from the `MODE_*` keys every locale already carries.
  The Character & Inspect summary dropdown, which shares the same words, was
  localized the same way.
- **`LB_COL_LEVEL` and `LB_STAT_STRIP` are translated.** The leaderboard's
  LEVEL column header and its summary strip are read by the live UI in every
  locale, and ten of the eleven locale files did not define them, so those
  two surfaces read English everywhere except enUS. They are now translated
  in all ten, with no English copied into any of them. A new key,
  `LB_DB_UNAVAILABLE`, carries the "the rank database is unavailable" message
  the browser shows when the database is missing.
- **The checkbox hit rect is re-measured on every refresh.** It was measured
  once, at creation: a FontString measured before its font is loaded
  measures zero, so the label stopped being clickable, and a language change
  rewrote the label's text without the measurement being redone. The label
  is now re-read from the locale and re-measured on each refresh, and the
  label's own width is the floor, so an unmeasurable label keeps a clickable
  region instead of losing one.
- **Two Options buttons now say which surface is missing.** "Open Server
  Leaderboard" and "Scan now" guarded their calls and returned in silence, so
  a click did nothing at all with no word anywhere. Both now print one line
  naming the missing module.
- **A missing rank database shows the empty state.** The browser's
  `UpdateUI` returned early when the database was absent, so the window had
  headers, an empty table and no explanation at all. The empty state is now
  published before that return, and it names the missing database.
- **Unticking every tooltip field no longer loses the mode.** The mode was
  forced to "Disabled" on every normalise and nothing remembered what it
  had been, so re-ticking one field left the mode "Disabled" and the tooltip
  showed nothing until the player picked a mode by hand. The rule now lives
  in **one** place (`Core.ApplyTooltipFieldModeRule`, used by the Options
  page and by the settings normalise) and is **recoverable**: the mode the
  player had is remembered and restored as soon as a field comes back. An
  *explicit* "Disabled" the player chose is never mistaken for a forced one.
  The alternative — leaving the mode alone and letting the render gate cope
  with an empty field set — was rejected: the render gate would draw no rows,
  but the add-on would keep holding the player's GearScore, which is the
  half of "Disabled" that matters.

**Verified:** every one of the nine pins was reverted to fail on a copy and
restored to pass. The reds are recorded in the desk journal for the
`fix-extras-final-review` desk.

### Extras maintenance pass

A maintainability audit of both add-ons produced a ranked list of findings.
The Extras side of it is landed here. The items a player can SEE come first;
the rest are internal and change nothing on screen.

- **The "Top" button shows the right triangle in every language.** Ten of the
  eleven locale files spelled the button's ▲ as the wrong bytes, so it read
  "☐ Top" in German, Spanish (both), French, Italian, Korean, Brazilian
  Portuguese, Russian and both Chinese files. The button now shows ▲
  everywhere, and "▼ My Rank" — its sibling on the same row, which was
  already correct — is pinned too, so neither can drift again. The
  triangles are spelled as bytes because Lua 5.1 has no `\u{}` escape, and a
  byte typo does not raise: it renders the wrong character, and every other
  locale check (key present, non-empty, right script, different from
  English) passed with the wrong glyph in place.
- **The localization claim is now honest.** The README said "eleven-locale
  UI", and the Extras does ship eleven locales — but the Options page's
  integration and enhancement status lines, the forty-seven reason sentences
  they expand into, the "Reset summary positions" button label, the "How
  these scores work" heading, the equipment windows' "Drag" handle and the
  gear panel's "Last synced …" note are still written in English in the
  source. The README now names exactly what IS translated and lists those
  strings as a known limitation. Localizing them is a separate translation
  pass, not a code change.
- **Thirty-eight locale keys that nothing ever read are gone.** The `OPT_*`
  and `SECTION_*` families, the `INTEGRATION_*` and `REMOTE_*` status
  strings, the Options page's tab labels and the old `BLANK`, `LB_MY_RANK`
  and `LB_TIP_CLASSRANK` keys were translated into all eleven languages and
  then never read by a single code path — the text they were written for is
  hardcoded English in the sources. They have been removed from all eleven
  files. The harness now proves two things that were previously invisible:
  every locale file defines the *identical* key set (so a locale can no
  longer quietly lose a translation and read English instead), and every
  remaining key is read somewhere in the add-on.
- **Five keys enUS defined and the other ten locales did not are now
  translated.** The guild column label, the PvP rank and arena lines in a
  row's hover tooltip, the "rank synced" line and the "gear data is
  unavailable" note had been added to the English file alone, so they read
  English in every other language. They are now translated in all ten.
- **Escape closes the gear panel and leaves the leaderboard up, and the
  source now says so.** The gear panel used to call the escape registration
  as if it had "the same three-route registration the browser uses", while
  the registration had already been taken by the browser and the call did
  nothing. The call is gone and the comment now describes the real
  mechanism: the browser owns the escape routes, and its handler closes the
  gear panel first and the browser second. The panel is also no longer put
  into the engine's special-frames list, where the engine could have hidden
  it and taken the browser down with it. The behaviour a player sees is
  unchanged, and is now pinned.
- **The class colour is resolved in one place.** The tooltip, the
  character/inspect summary and the leaderboard row each ran their own copy
  of the colour chain, and the copies had already drifted: the leaderboard
  took any numeric colour a community add-on published, while the other two
  refused one outside 0..1. The chain now lives in `Core.GetClassColor`;
  each surface keeps its own acceptance rule and its own fallback, so **no
  colour changes on screen** — a class the client does not know still reads
  the leaderboard's own colour in the row and neutral grey in the tooltip,
  exactly as before.
- **The gear panel's row geometry is named instead of repeated.** The row
  positions and the two enhancement dots on each row used the same
  arithmetic written out twice, twelve lines apart, with the panel's own
  sizes as loose numbers in the middle of the construction. Every value is
  now a named constant and both the rows and the dots are computed from the
  same one. **Every pixel is unchanged.**
- **Two identical functions became one.** The "fresh profile" and "migrated
  profile" equipment-summary defaults were byte-identical under two names
  that promised a distinction the bodies did not make. There is one
  function and one set of defaults: Detailed, Unenhanced GS off, positions
  locked.
- **The harness models the client's template title.** The client publishes
  the ButtonFrame template's own title as `TacoTipRankFrameTitleText`, and
  the add-on reuses it and draws no title of its own — which collapses the
  window's 34-pixel title band to zero. The harness never modelled that
  global, so it graded a window one title band taller than the real client
  ever produces. The mock now publishes it, and the collapsed band is
  pinned. The mirror citations for all five client branches are in the
  harness.

**Verified:** the Extras harness passes 42/42 invocations across lua5.1,
lua5.4 and luajit, `luacheck` reports 0 warnings and 0 errors across 26
files, and `Tools/verify_release_extras.sh` passes. The new pins — the
triangle bytes, the identical key sets, the every-key-is-read rule, the
shared colour chain, the collapsed title band and the Escape behaviour —
were each reverted to fail and restored to pass.

### The debug snapshot is reachable from the main add-on

- **The `/ttgsdebug` snapshot is published on a plain global.**
  `_G.TacoTipExtrasPrintDebugSnapshot` is the same function object the
  `/ttgsdebug` command invokes — identity, not a copy — so the two can never
  drift apart. The client's slash-command table is a proxy that is emptied
  immediately before a command is dispatched (`ChatFrameSetup.lua:3-11` proxies
  it, `ChatFrameUtil.lua`'s `ImportListToHash` moves every handler into the
  proxy and wipes the real table, and `ChatFrameEditBox.lua:245, 257` imports
  and dispatches in that order), so another add-on cannot read this handler
  back out of `SlashCmdList`; the main add-on's `/tt` calls this global
  instead. **What the snapshot prints is unchanged**, and `/ttgsdebug` still
  works on its own.

---

### Final hardening pass — the bounded callbacks and the counted options actions

Defensive only. No feature, no refactor, no rename, and **no behaviour change
for a valid state**: every change below fires only where the add-on previously
did something silently.

- **Every callback the Extras registers on a Blizzard frame or on a Blizzard
  function is now bounded.** Eleven callbacks were registered raw: the
  character pane's `OnShow` / `OnHide` / `OnSizeChanged`
  (`TacoTip_Extras/Frames.lua:1335`), the inspect pane's four frame hooks
  (`Frames.lua:1384`) and the three `hooksecurefunc` post-hooks on
  `InspectFrame_Show` / `InspectFrame_UnitChanged` / `InspectSwitchTabs`
  (`Frames.lua:1401`). A raise inside a `HookScript` handler or a
  `hooksecurefunc` post-hook does **not** stay inside this add-on: it
  unwinds through the **client's own** frame script, so the rest of
  Blizzard's handler for that frame never runs — the character or inspect
  pane is left half drawn, with nothing in the add-on's own diagnostics.
  Each callback is now wrapped, the raise is caught at the boundary, counted
  (`TT.ev` → `Frames.GetDebugState().hookCallbackErrors`) and named
  (`lastHookCallbackError`).
- **The Options page no longer has silent no-ops.** "Comfortable rows" and
  "Shaman Blue" wrote their setting and then **discarded the result** of
  `RankBrowser.RebuildUI`, so a raising rebuild left the player with a ticked
  box, an unchanged window, and no message and no count. The result is
  captured now; a failure is counted
  (`Options.GetDebugState().actionFailures`), the reason is kept, and the
  player is told in one plain chat line. The same boundary now covers the
  "Open Server Leaderboard" and "Scan now" buttons, the "Reset enhancer
  settings", "Restore TacoTip settings" and "Reset summary positions"
  buttons — every one of them used to be able to do nothing at all, or to
  abort with a raise that was never counted.
- **`/ttgsdebug` prints the new counters** in the surfaces block:
  `frame-hook-errors=` with `last-frame-hook-error=`, and
  `options-action-failures=` with `last-options-action-failure=`. A counter
  no user can see is a counter that cannot be acted on.
- **Pins** (all revert-to-fail proven on copies; the working tree was never
  reverted): `TacoTip_Extras/Tests/harness/load_test.lua` — an injected
  raise inside the character pane's `OnSizeChanged` hook reaches the hooked
  callback, does **not** escape into the client, is counted, and has its
  error named; a raising `RankBrowser.RebuildUI` does not escape the
  checkbox, is counted, is named, and produces the one chat line the player
  reads; the `/ttgsdebug surfaces` block prints both new counters with
  their live values and both new "last reason" companions.

## [1.2.0] — 2026-10-13

> Column sorting, hover detail, and a genuine Classic-family Escape key.

### Changed

- **Authorship made consistent.** `LICENSE`, the credits section, the TOC
  metadata and both in-game credit strings now name **AcidBomb (Pilsung)**.
  There were two independent credit sites -- the login banner in `Core.lua` and
  the Options panel footer in `Options.lua` -- and correcting only the first
  left the two disagreeing on screen.
- The login banner prints **TacoTip Extras**. It previously printed the retired
  name "TacoTip GS Enhancer", which disagreed with the TOC title, the saved
  variables and this documentation.

### Added

- **Click-to-sort.** `GEARSCORE`, `iLVL` and `LAST SEEN` headers are buttons. The
  active column carries a brand underline, and a readout line states the current
  order so it is never guesswork.
- **Per-row hover tooltips.** Name, spec, GearScore, Average iLvl, realm rank and
  last-seen, with the score values in their quality colours. Rows stay terse
  because the detail lives on hover instead of crowding six columns.
- **Specialization icons** beside the spec text, from the record the sync engine
  already carries. Rendered defensively — a client that cannot resolve the icon
  loses a 14px gap and nothing else.
- **`/tt lb`** added to the slash aliases.

### Changed

- The `SEEN` column is now `LAST SEEN`, widened to fit.

### Fixed

- **Escape now closes the browser on Classic Era, TBC Anniversary and Titanforge.**
  It previously registered `KEY_ESCAPE`, which appears **zero times** in Classic
  Era's FrameXML: the call compiles, does not raise, and never fires. Classic
  dispatches Escape through the `OnEscapePressed` frame script and the
  engine-recognised `UISpecialFrames` list, and both are now the primary route.
  `KEY_ESCAPE` is kept only as an extra for Retail and WoW Forever.

---

## [1.1.0] — 2026-10-13

> Leaderboard browser rebuilt around one idea: you open it to see **where you
> are**, so it should put you there, and give you a way to find anyone else.

### Added

- **Opens on your own rank.** The window scrolls to your position and centres
  you on the middle visible row, on every open — from the Options button, any
  slash command, or a reopen after closing. It honours the active class filter
  and search, so the jump targets your row *within the current view*.
- **`▼ My Rank`** button re-centres you at any time, and **`▲ Top`** jumps back
  to `#1`.
- **Class filter** dropdown (`All Classes` plus all thirteen classes), sitting
  beside the search box. Selection is reflected in the dropdown label.
- **`YOU` marker** and a brand-purple highlight on your own row, so you can see
  at a glance which row is you.
- **Modernized row treatment:** a thin class-colour bar down the left edge,
  gold/silver/bronze podium badges for `#1`–`#3`, zebra striping, hover
  highlight, muted spec and last-seen columns, and right-aligned numerics.
- **Empty state** message when the current filters match nobody.
- **`Tests/harness/rankbrowser_test.lua`**, a focused offline suite that drives
  the browser and asserts the rendered result — which ranks, which names, which
  colours, and which scroll offset. Wired into `run_all.sh` on all three
  interpreters.

### Changed

- **Ranking is whole-server.** The Alliance / Horde / All Realm tabs are gone;
  the leaderboard always ranks the entire realm. A faction filter only ever hid
  the players you wanted to compare yourself against.
- The browser window is larger (720x520) and shows 12 rows instead of 10.

### Fixed

- The scrollbar thumb and the row offset are now moved together. Previously the
  rows jumped while the scrollbar stayed at the top, because
  `FauxScrollFrame_SetOffset` only assigns `frame.offset` while
  `FauxScrollFrame_Update` reads the *thumb*. Both are now driven through
  `FauxScrollFrame_OnVerticalScroll`, the only documented path that writes both.

### Verified

Classic Era, TBC Anniversary, Titanforge, Retail and WoW Forever. Every template
and API used by the browser (`BackdropTemplate`, `UIPanelButtonTemplate`,
`UIPanelCloseButton`, `InputBoxTemplate`, `FauxScrollFrameTemplate`,
`UIDropDownMenuTemplate`) was confirmed present on each branch, and the
Classic and Mainline `UIDropDownMenu_Initialize` / `UIDropDownMenu_AddButton`
signatures were compared directly.

---

## [1.0.2] — 2026-10-13

> Polish and publication-readiness release focused on tooltip readability, consistent
> GearScore coloring, and a reliable leaderboard window.

### Changed

- The player-tooltip server-rank label is now `Gearscore Rank:` (was `Rank:`) and
  is drawn in the add-on's brand purple instead of plain white, so it matches the
  other labeled rows.
- Average iLvl values no longer inherit the hovered player's class color; they
  now use the same GearScore quality color as the Current GS value. Applies to
  the Minimal, Compact and Detailed tooltip modes, both Character and Inspect
  equipment windows, and the server leaderboard's iLvl column.
- The server leaderboard window is raised to the `DIALOG` strata and re-anchored
  on show so it reliably appears above the Options panel when opened from either
  the Options button or a slash command.

### Fixed

- The Options `Open Server Leaderboard` button and the `/tt ranks`, `/ttrank`,
  `/ttleaderboard`, `/tt rank` and `/tt leaderboard` slash commands now open the
  window on every supported client.

---

## [1.0.1] — 2026-10-12

> Major feature and maintenance release introducing the Server-Wide GearScore Rank Browser & P2P Sync Engine
> alongside remote inspection deadlock fixes across Retail and WoW Forever.

### Added

- **Server-Wide GearScore Rank Browser & P2P Sync Engine (HonorSpy Style):**
  - **`RankDB.lua` Database & Indexing Subsystem:**
    - High-performance, dirty-flag-cached ranking engine for player GearScores.
    - Caches separate sorted lists for `all`, `alliance`, `horde`, and per-class tables (`byClass`).
    - $O(1)$ player lookup table (`rankIndexByGUID`) providing instantaneous overall rank, faction rank, class rank, and total tracked count.
    - Automatic 60-day stale record pruning (`PruneStaleRecords`) and strict 5,000 player capacity cap with lowest-GS eviction.
    - Strict validation rejecting empty GUIDs, invalid names, negative or out-of-bounds GearScores (> 15,000), with last-write-wins timestamp arbitration.
  - **`RankSync.lua` Peer-to-Peer Synchronization Engine:**
    - Dedicated hidden background chat channel `ttgssync` with automatic `ChatFrame_RemoveChannelGroup` silencing to ensure zero chat frame clutter.
    - Fallback broadcasts over `GUILD`, `PARTY`, and `RAID` addon channels (`TTGS_SYNC` prefix).
    - Compact semicolon-delimited wire protocol: `R;<guid>;<name>;<faction>;<classID>;<specName>;<gs>;<ilvl>;<timestamp>`.
    - Token-bucket rate limiter (1 packet per 1.5s, burst capacity of 3) to prevent chat disconnects and combat frame drops.
  - **`RankBrowser.lua` Interactive Leaderboard Window:**
    - 580×440 standalone UI frame (`TacoTipRankFrame`) accessible via `/tt ranks`, `/ttrank`, `/ttleaderboard`, or the Options panel button.
    - 3 faction tabs: `[All Realm]`, `[Alliance]`, `[Horde]`.
    - Live substring search editbox for instant player filtering.
    - Smooth scrolling with Blizzard `FauxScrollFrame` and 10 reusable row frames.
    - Visual polish: Gold (#1), Silver (#2), and Bronze (#3) medal coloring, class-colored player names, formatted GearScore quality colors, and relative timestamps ("2h ago", "3d ago").
    - Personal standing footer banner summarizing player's own Overall, Faction, and Class ranks.
  - **Tooltip Rank Display & Toggle:**
    - Appends clean rank standing line `|cFFFFFFFFRank: |r#X (#Y Class)` (e.g. `Rank: #14 (#2 Warrior)`) to player tooltips across Minimal, Compact, and Detailed modes.
    - Fully configurable via Options checkbox `Show server leaderboard rank` (`tooltip.show_server_rank`).

### Fixed

- **Remote Inspection "Scanning Equipment..." Deadlock:**
  - Resolved issue where right-clicking and inspecting another player left the inspect frame permanently showing `"Scanning equipment..."`.
  - Relaxed the guard in `Scanner.HandleInventoryReady` to `(isInspect ~= nil and isInspect ~= true)` so callbacks with omitted `isInspect` parameters (e.g. from `LibForeverInspector`) are processed instead of dropped.
  - Added `_G.InspectFrame.unit` resolution in `resolveRemoteUnit` so players inspected from chat, guild roster, or friends list (who are not currently targeted or under mouseover) cleanly resolve their unit token.
  - In `Scanner.captureSlot`, added fallback item ID extraction from the native item link (`"item:(%d+)"`) when `GetInventoryItemID` returns `nil` on remote units, preventing false contradiction errors during remote scans.
- **Offline Test Matrix:**
  - Added comprehensive test suites in `Tests/harness/load_test.lua` asserting RankDB validation, storage, sorting, class filtering, pruning, RankSync wire serialization/deserialization, tooltip rank rendering/toggling, and UI creation across all 36 client matrix runs.

---

## [1.0.0] — 2026-10-11

> Initial standalone release of TacoTip Extras, providing non-invasive equipment audit and enhancement
> display directly integrated with TacoTip and LibForeverInspector.

### Added

- **Detailed Equipment Summaries:**
  Inspect and Character frame displays showing per-slot item level, gem sockets, enchantments, and missing enhancement alerts.
- **Universal Multi-Client Architecture:**
  Full support for Classic Era / SoD (`11509`), TBC Anniversary (`20506`), WotLK Titanforge (`38002`), WoW Forever (`16001`), and Retail (`120100`).
- **Retail & Forever Modern Hardening:**
  Modern unit resolution with `TooltipUtil.GetDisplayedUnit` and `TooltipDataProcessor.AddTooltipPostCall`, modern paperdoll layout support (`CharacterModelScene`), variable-length bonus ID item link parsing, and retail 16-slot average item level divisor.
- **Detailed Mode Default:**
  Fresh installations and unconfigured profiles default to **Detailed** mode for both player tooltips and equipment displays.
- **Quality Gates:**
  100% zero-warning compliance across all 11 files under `luacheck`.
