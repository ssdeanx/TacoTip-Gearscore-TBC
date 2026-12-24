<h1 style="text-align:center;">⚡ **<span style="color:#d4a84b">TacoTip</span> <span style="color:#bcc3cc">Extras</span>** ⚡</h1>

<p style="text-align:center;">![TacoTip Extras](https://media.forgecdn.net/attachments/2065/485/2-png.png) ![language](https://media.forgecdn.net/attachments/2285/633/language-support-png.png)</p>

<p style="text-align:center;">[![Downloads](<https://img.shields.io/badge/Downloads-30,000+-brightgreen?style=for-the-badge&logo=curseforge&logoColor=white>)](https://www.curseforge.com/wow/addons/tacotip-extras) [![Version](https://img.shields.io/badge/Release-v1.5.4-d4a84b?style=for-the-badge&logo=worldofwarcraft&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-extras) [![Dependency](https://img.shields.io/badge/Requires-TacoTip-2ecc71?style=for-the-badge&logo=curseforge&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](LICENSE) [![Discord](<https://img.shields.io/badge/Discord-Join Community-5865F2?style=for-the-badge&logo=discord&logoColor=white>)](https://discord.gg/JuVJBwXqv)</p>

<p style="text-align:center;">![Classic Era](<https://img.shields.io/badge/Classic Era | SoD-1.15.9-f39c12?style=flat-square&logo=battledotnet&logoColor=white>) ![TBC Anniversary](<https://img.shields.io/badge/TBC Anniversary-2.05.06-2ecc71?style=flat-square&logo=battledotnet&logoColor=white>) ![Titanforge](<https://img.shields.io/badge/WotLK Titanforge-3.80.02-3498db?style=flat-square&logo=battledotnet&logoColor=white>) ![WoW Forever](<https://img.shields.io/badge/WoW Forever-16.0.01 | 16.0.02-9b59b6?style=flat-square&logo=battledotnet&logoColor=white>) ![Retail](<https://img.shields.io/badge/Retail Live-12.01.07-e74c3c?style=flat-square&logo=battledotnet&logoColor=white>) ![Harness 14/14 Lua 5.1](<https://img.shields.io/badge/Verification-14/14 Lua-5.1 Harness-brightgreen?style=flat-square&logo=githubactions&logoColor=white>)</p>

---

<div><h2>🏆 Built for 100,000-Player Realms &amp; Full Enhancement Transparency</h2><p>**TacoTip Extras** extends **TacoTip** with enhancement-aware GearScore breakdowns (<code>Current GS</code>, <code>Potential GS</code>, <code>Delta</code>, <code>Completion</code>, <code>Average iLvl</code>), Character &amp; Inspect equipment summaries, and a decentralized **100,000-player Realm Leaderboard** with silent peer-to-peer sync. **<a href="https://discord.gg/JuVJBwXqv" target="_blank" rel="nofollow">Join our official Discord community</a>** for support, feedback, and updates!</p></div>

---

**TacoTip Extras** is an optional companion add-on for **[TacoTip](https://www.curseforge.com/wow/addons/tacotip-gearscore)**. TacoTip stays separately installed and owns tooltip borders, backgrounds, portraits, and base GearScore scoring (`TT_GS`), while **TacoTip Extras** layers enhancement intelligence and realm-wide rankings cleanly on top:

📦 **<span style="color:#2ecc71"><span style="text-decoration:underline">Required Dependency — TacoTip</span></span>** — [https://www.curseforge.com/wow/addons/tacotip-gearscore](https://www.curseforge.com/wow/addons/tacotip-gearscore)

🌟 **<span style="color:#d4a84b"><span style="text-decoration:underline">Companion Add-On — TacoTip Extras</span></span>** — [https://www.curseforge.com/wow/addons/tacotip-extras](https://www.curseforge.com/wow/addons/tacotip-extras) _(this project)_

💬 **<span style="color:#5865f2"><span style="text-decoration:underline">Official Discord Community</span></span>** — [https://discord.gg/JuVJBwXqv](https://discord.gg/JuVJBwXqv)

🙏 **<span style="color:#b4e634"><span style="text-decoration:underline">Upstream Reference Credit</span></span>** — Derived from **[TacoTip GearScore Enhancer](https://www.curseforge.com/wow/addons/tacotip-gearscore-enhancer)** by **NS** _(MIT License, `Copyright (c) 2026 NS`)_

| Client Family | Supported Interface | Client Status | Extras Architecture |
| :--- | :--- | :--- | :--- |
| **<span style="color:#f39c12">Classic Era / Season of Discovery (SoD)</span>** | <code>11509</code> | <span style="color:#2ecc71">**Active**</span> | Classic <code>OnTooltipSetUnit</code> driver + Degraded Socket Path |
| **<span style="color:#2ecc71">The Burning Crusade Classic Anniversary</span>** | <code>20506</code> | <span style="color:#2ecc71">**Active**</span> | Classic <code>OnTooltipSetUnit</code> driver + Degraded Socket Path |
| **<span style="color:#3498db">WotLK Titanforge</span>** | <code>38002</code> | <span style="color:#2ecc71">**Active**</span> | Classic <code>OnTooltipSetUnit</code> driver + Degraded Socket Path |
| **<span style="color:#9b59b6">WoW Forever (Camelot)</span>** | <code>16001, 16002</code> | <span style="color:#2ecc71">**Active**</span> | Mainline <code>OnUpdate</code> Poll + Enchant Analysis (No Sockets) + All-Level Completion |
| **<span style="color:#e74c3c">Retail / Live (Midnight)</span>** | <code>120105, 120107</code> | <span style="color:#2ecc71">**Active**</span> | Mainline <code>OnUpdate</code> Poll + Full Socket &amp; Enchant Analysis |

> **<span style="color:#d4a84b">Separate Add-On Package:</span>** `TacoTip_Extras` is its own CurseForge project with its own TOC (`TacoTip_Extras.toc`), SavedVariables (`TacoTipExtrasDB`), and release verification. Drop the `TacoTip_Extras` folder into `Interface/AddOns/` alongside `TacoTip` — the folder name must match `TacoTip_Extras.toc`.

---

## ⚡ <span style="color:#d4a84b">Key Feature Matrix</span>

| Feature | Classic Era / TBC / Titanforge | WoW Forever (Camelot) | Retail Live |
| :--- | :--- | :--- | :--- |
| **Current GS &amp; Average iLvl** | ✅ Base GS + Enchants + iLvl | ✅ Full Enchant &amp; Gem Scoring | ✅ Full Enchant &amp; Gem Scoring |
| **Potential GS, Delta &amp; Completion** | ⚠️ Gems counted; sockets omitted (no <code>GetItemStats</code>) | ✅ All-Level Tracking (no Lv70 gate) | ✅ Full Socket &amp; Enchant Audit |
| **100,000-Player Realm Leaderboard** | ✅ Class-Only + P2P Sync | ✅ Class-Only (12k+ tuned) + P2P Sync | ✅ Class-Only + P2P Sync |
| **TacoTip <code>/tt</code> Dashboard Tab** | ✅ KPI Strip, Class Filter, Sorts &amp; Bars | ✅ KPI Strip, Class Filter, Sorts &amp; Bars | ✅ KPI Strip, Class Filter, Sorts &amp; Bars |
| **17-Slot Gear Inspector Panel** | ✅ Click Any Row to Inspect | ✅ Click Any Row to Inspect | ✅ Click Any Row to Inspect |
| **Tooltip Rank Line (<code>GS Rank: #14 [#2 Warrior]</code>)** | ✅ Percentile-Colored + <code>RankDB</code> Fallback | ✅ Percentile-Colored + <code>RankDB</code> Fallback | ✅ Percentile-Colored + <code>RankDB</code> Fallback |
| **Character &amp; Inspect Summaries** | ✅ Basic / Detailed + Drag Handles | ✅ Native Char Footer + Extras Inspect | ✅ Basic / Detailed + Drag Handles |
| **Stealth P2P Sync (<code>ttgssync</code>)** | ✅ Passworded &amp; Rate-Limited | ✅ Chat-Restriction Aware | ✅ Chat-Restriction Aware |
| **11-Language Localization** | ✅ All 11 WoW Locales | ✅ All 11 WoW Locales | ✅ All 11 WoW Locales |

---

## 🚀 <span style="color:#d4a84b">Quick Slash Commands &amp; Minimap Controls</span>

| Command / Control | Action |
| :--- | :--- |
| **<span style="color:#59f0dc">/ex</span>**, **<span style="color:#59f0dc">/extras</span>**, or **<span style="color:#59f0dc">/tte</span>** | Open **TacoTip Extras** Settings (nested cleanly under TacoTip in Esc → Options → AddOns) |
| **<span style="color:#59f0dc">/ex ranks</span>**, **<span style="color:#59f0dc">/ex lb</span>**, **<span style="color:#59f0dc">/ex rank</span>**, or **<span style="color:#59f0dc">/ex leaderboard</span>** | Open the interactive **Realm GearScore Leaderboard** centered on your own rank |
| **<span style="color:#59f0dc">/ex debug</span>** | Print live diagnostic snapshot to chat (scan state, metrics, sync buckets, listener errors) |
| 🖱️ **<span style="color:#d4a84b">Minimap Left-Click</span>** | Toggle the **Realm GearScore Leaderboard** window |
| 🖱️ **<span style="color:#d4a84b">Minimap Right-Click</span>** | Toggle the **TacoTip Extras** Settings category |

---

## 🆕 <span style="color:#d4a84b">What's New in v1.5.4</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending on WoW Forever 1.60.2 PTR._

⚡ **<span style="color:#b4e634">Stability &amp; Nil-Safety Hardening:</span>**

* **Hardened Cache, Scoring &amp; Leaderboard Paths:** Added stricter nil and type guards across session cache lookups, enhancement scoring, leaderboard search/class/guild filtering, equipment compatibility handling, and gear-panel refreshes so incomplete or missing data degrades cleanly without Lua errors.
* **Synced with TacoTip v1.3.4:** ships alongside **TacoTip v1.3.4** with zero changes to GearScore scoring, `R;2` sync wire format, or SavedVariables layout.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.3</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending on WoW Forever 1.60.2 PTR._

⚡ **<span style="color:#b4e634">WoW Forever 1.60.2 PTR Support &amp; Town Load Optimizations:</span>**

* **Forever PTR `16002` (`TacoTip_Extras.toc`):** advertises interface `16002` alongside `16001` so Extras loads cleanly on the WoW Forever `1.60.2` PTR.
* **Faster zone-in warm-up (`Core.lua`):** `SEED_SLICE_SIZE` 2 → 4 (still 0.15s per slice), so restored cache entries warm in about half the time.
* **Cheaper cache / retry / hints (`RankDB.lua`, `Scanner.lua`, `Cache.lua`, `Tooltips.lua`):** memoized the default realm key (`RankDB.ResetRealmKeyCache()` to clear), checked the 4s `RetryUnavailableRemote` cooldown before inspector reads, called `GetTime` directly in `Cache.clock()` and read it once in `expireIfNeeded`, and throttled the armed `OnUpdate` poll to 0.2s while keeping the first tick immediate. No timing constants, wire format, or SavedVariables shapes changed.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.2</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

⚡ **<span style="color:#b4e634">WoW Forever 16001 / 1.60.2 PTR Readiness, Lua 5.1 Upvalue Reduction &amp; Sync/Scoring Hardening:</span>**

* **Zero-Spin Seeding &amp; Forever Self-Profile (`Core.lua`, `Scanner.lua`):** Stopped the `6.67 Hz` cache-saturation seed spin in `Core.scheduleSeedFromInspector`, updated Forever `selfProfile` derived-stat reads (`GetSpellBonusDamage` schools `2..7`, `UnitResistance` 3rd return, `UnitAttackPower` `negBuff`, `GetUnitSpeed` 1st return `currentSpeed`, combat dirty flush), and added `C_Item.GetItemStats` / `C_Item.GetWeaponEnchantInfo` fallbacks.
* **Titan's Grip Scoring &amp; RankDB/RankSync (`Scoring.lua`, `Cache.lua`, `RankDB.lua`, `RankSync.lua`):** Applied Titan's Grip `0.5` scaling across `baseGS`, `gearScore`, and `delta`; invalidated stale per-slot extras in `StoreGear`; restarted cache expiry on re-evaluation; skipped `G;` self-echoes via `1.60.2` 10th-arg `senderGUID`; purged the sync channel from chat-tab channel lists; and handled `Enum.SendAddonMessageResult.AddOnMessageLockdown` (`11`).
* **RankBrowser Upvalues &amp; 1.60.2 PTR Inspect Hook (`RankBrowser.lua`, `Frames.lua`, `Options.lua`, `Tooltips.lua`, `Minimap.lua`, `TacoTipAdapter.lua`):** Reduced `RankBrowser.CreateUI()` from `60/60` to `41/60` upvalues, fixed the `My Guild` undeclared `Core` crash, hooked `InspectFrame:UnitChanged` (`1.60.2` PTR / Retail) with a harness test that fires the captured hook, fixed `Options` `GuildOnlySync`/`reset` overlap, and added `/ex sync`. Ships alongside **TacoTip v1.3.2**.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.1</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

⚡ **<span style="color:#b4e634">Gear on Click, Secret-Safe Item Loads &amp; Warm-Seed Capacity (`RankSync.lua`, `RankBrowser.lua`, `Scanner.lua`):</span>**

* **Gear on click (`RankSync.lua`, `RankBrowser.lua`):** the addon already answered inbound `G;` queries with `D;` gear chunks, but nothing ever SENT a `G;` -- so a leaderboard row for a peer showed "not scanned" forever. New `RankSync.RequestGear(guid)` sends `G;<ver>;<id>;<guid>` over the normal broadcast transports (never a whisper), throttled per guid for 20 s and skipped in combat. The throttle is released when a queued copy is dropped, so a failed query never blocks the retry. `RankBrowser.ShowGear` asks when nothing cached or renderable is persisted (never for yourself, secret-safe), and a stored `D;` answer now refreshes the open panel via `RankBrowser.RefreshGearForGUID`.
* **Secret item-load results (`Scanner.lua`):** `ITEM_DATA_LOAD_RESULT` / `GET_ITEM_INFO_RECEIVED` can deliver `succeeded` as a SECRET boolean. Both handlers compared it raw, which raised inside the boundary pcall and left the item pending for the session. New `classifyLoadOutcome` treats a secret/unknown value as unknown: pending is cleared and the capture re-checks (or the remote retry runs), never a false "unavailable".
* **Warm-seed capacity (`Scanner.lua`):** `SeedFromInspectorCache` now sizes warm candidates by FREE cache slots and re-checks capacity before each `Cache.Begin`, rewinding the cursor instead of evicting a live cached row (a guid already in the cache still seeds -- it replaces in place). Ships alongside **TacoTip v1.3.1**.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.0</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

⚡ **<span style="color:#b4e634">Deep-Audit Defect Fixes &amp; Hot-Path Optimization (`Cache.lua`, `RankBrowser.lua`, `Core.lua`, `Scanner.lua`, `Tooltips.lua`, `RankSync.lua`, `Options.lua`):</span>**

* **Cache eviction &amp; saturation guard:** `Cache` eviction now skips active `"pending"` inspections first (the documented never-evict-pending-first rule), and a new `Cache.Count()` over the maintained entry counter makes `Scanner`'s warm-seed saturation guard live instead of checking a function that never existed.
* **Dead peak-GS fallback repaired:** `RankBrowser.ShowGear` read an undeclared global `rankDB`, so the persisted All-Time Peak GS/iLvl fallback never fired; it now reads `namespace.RankDB` through a pcall.
* **Secret-comparison guards:** `Core` no longer compares `unit == nil` before a secrecy test or the item-load `succeeded` boolean untested (and `HandleItemDataLoad` runs through the counted consumer-error boundary); `Scanner.capturePvPFields` and `Tooltips.tooltipUnit` test secrecy/type before comparing.
* **Wire containment &amp; tooltip hot path:** `RankSync`'s `CHAT_MSG_ADDON` dispatch is pcall-contained and counted as `payloadError` (success path unchanged); `Tooltips` skips the per-hover `Options.Refresh()` publish while no settings panel is shown (both panels still refresh on show). Ships alongside **TacoTip v1.3.0**.

### Included from v1.4.9

## 🆕 <span style="color:#d4a84b">What's New in v1.4.9</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

⚡ **<span style="color:#b4e634">Normal-Gameplay CPU Spike &amp; Open-UI Lag Elimination (`RankBrowser.lua`, `RankDB.lua`, `RankSync.lua`, `Tooltips.lua`, `Scanner.lua`, `Core.lua`):</span>**

* **60-day-eligible counts &amp; O(16) scrolling:** Added `RankDB.GetEligibleRowCount()` (O(1) when `cachedIndices` is clean, O(N) non-sorting 60-day-eligible count otherwise) for `RankBrowser.AnnounceSyncReceived`, `announceScanComplete`, and filtered `/tt` Leaderboard totals while keeping `IsScanAvailable() == false`; `RankBrowser` `OnVerticalScroll` now renders only the 16 visible rows from `lastView` without re-calling `GetLeaderboard`.
* **Mega-realm pacing &amp; background CPU fixes:** Raised `RankSync` live-refresh coalescing to `8.0s` (`>500` rows) / `20.0s` (`>10,000` rows) with `syncSession.active` callback guarding; `RankDB.GetTopRecords` uses an O(N) top-K pass on cold realms (`30.0s` / `1000` idle rebuild); `Tooltips` disarms `OnUpdate` polling on non-unit tooltips when `AddTooltipPostCall` is hooked; `Scanner` caches `GetAchievementInfo` stat names (`180s` interval); and `Core` throttles `PLAYER_REGEN_ENABLED` `RequestInspectorSeed` to `15s` with trailing coalescing. Ships alongside **TacoTip v1.2.9**.

### Included from v1.4.8

## 🆕 <span style="color:#d4a84b">What's New in v1.4.8</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

🛡️ **<span style="color:#b4e634">WoW Forever Two-Name &amp; Ruleset Realm Support, Cache/Retry/Sync Hardening &amp; Secret-Safety (`Scanner.lua`, `RankSync.lua`, `Core.lua`, `RankDB.lua`, `TacoTipAdapter.lua`, `Tooltips.lua`, `Frames.lua`):</span>**

* **Forever two-name &amp; multi-ruleset realm support:** When `GetRealmName()` returns `""`, `RankDB` separates PvE/RPPvE/PvP/RPPvP via `Realm-<serverID>` (`GetRealmID()` / `UnitGUID("player")`, cached per session in `lastForeverRealmKey`) with GUID-gated `DefaultRealm` migration; gated on `RegionalUniqueNamesEnabled() == true`, `Scanner` and `RankSync` preserve `"FirstName Surname"` across captures, `isOwnSender`, and `recordIsSameRealm`.
* **Zero combat-exit cache thrashing &amp; reliable retries:** `SeedFromInspectorCache` tracks `seededItemRevs` for same-second updates, avoids truncating `dbNeedsSeed` rows above 128, and sorts oldest-first when `> 128` so newest rows stay hot in `Cache`; `REMOTE_ITEM_RETRY_DELAYS` (`{ 0.25, 0.75, 2.05 }`) clears the `2.0s` warm cooldown; local `"player"` pending states use a single-chain 3-step fallback timer; `specID == 0` re-queue churn is fixed; and `captureSelfProfile("derived")` preserves existing 600-stat tables via session-validated `preserveExistingStats`.
* **Sync backoff, deferred combat replies &amp; performance:** `RankSync` tracks probe throttle strikes, retries throttles with exponential backoff (`1.5s–12.0s`, evicting on attempt 6), defers combat `Q`/`G` replies to `PLAYER_REGEN_ENABLED`, memoizes `TacoTipAdapter` capability audits (`1.0s`), reuses static `Core`/`Tooltips` tables, deduplicates same-tick item-load events, and adds `Core.GetClientFamily()`.
* **Forever secret-value hardening:** Closed comparison-before-guard traps across `Scanner`, `RankSync`, `Frames`, and `Core`. Ships alongside **TacoTip v1.2.7**.

### Included from v1.4.7

## 🆕 <span style="color:#d4a84b">What's New in v1.4.7</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

⚡ **<span style="color:#b4e634">Per-Transport Non-Blocking Sync, Timer-Driven Backoff &amp; 100k Index Reuse (`RankSync.lua`, `RankDB.lua`, `Core.lua`):</span>**

* **Zero cross-transport HOL blocking:** `RankSync` now schedules sends per transport (`GUILD`/`PARTY`/`RAID`/`INSTANCE_CHAT` vs `CHANNEL`) with independent `retryAfter` deadlines, so a throttled custom channel never stalls guild or group sync traffic.
* **Timer-driven backoff &amp; exact token bucket:** Replaced the 60 Hz `OnUpdate` busy-wait during send backoff with exact `C_Timer.After` wakeups (`OnUpdate` kept only as a fallback when `C_Timer` is absent) and fixed fractional token-bucket refill drift.
* **Priority-aware eviction &amp; prefix diagnostics:** Queue-cap eviction now sheds lowest-priority ambient `CHANNEL` / gear detail payloads before dropping probes, `Q` queries, or `GUILD`/`GROUP` traffic, and `RankSync.GetPrefixStatus()` + `/ex debug` report `Enum.RegisterAddonMessagePrefixResult` (`ok`, `duplicate`, `invalid`, `max_prefixes`).
* **100k-scale `RankDB` array reuse &amp; adaptive rebuilds:** `RankDB.BuildSortedIndices` now reuses per-realm `all`/`alliance`/`horde`/`byClass` tables via `wipeList`, while `scheduleIdleRebuild` scales dirty-batch thresholds up to 250 writes (`12.0s` idle delay >10k rows) and skips rebuilding while `GameTooltip` is shown.

### Included from v1.4.6

## 🆕 <span style="color:#d4a84b">What's New in v1.4.6</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

📈 **<span style="color:#b4e634">100,000-Player Realm Capacity, 15,000-Gear Storage &amp; Proportional Gear Prune (`RankDB.lua`):</span>**

* **Cap raised to 100,000 players / 15,000 gear rows:** WoW Forever realms reached ~42,000 tracked players against the previous 50,000 ceiling, so `MAX_CAPACITY` is now `100000` (~26.4 MB SavedVariables at full cap) and `GEAR_MAX_ENTRIES` is `15000` (~2.25 MiB).
* **Proportional gear pruning:** `pruneAllGear` now scales from `RankDB.GEAR_MAX_ENTRIES` instead of `MAX_CAPACITY / 10`, preserving all 15,000 gear rows on normal login prunes while halving cleanly to 7,500 under `SAVED_VARIABLES_TOO_LARGE` (`PruneAggressive`).
* **0ms Hover Score Fallback, Zero-Alloc 100k Pruning &amp; Debounce (`Tooltips.lua`, `RankDB.lua`, `Scanner.lua`):** Pending hovers render cached `RankDB` GearScore/iLvl on Frame 1 while live inspect completes; `PruneStaleRecords` &amp; `pruneGearRealm` allocate zero wrapper tables on normal prunes; `scheduleBindingRefresh` waits only the remaining `0.25s` window; and `Scanner.isInteractiveGUID` hoists its unit-token array.
* **Guild-Only Sync, `My Guild` Filter &amp; Peak Badges (`RankSync.lua`, `Options.lua`, `RankBrowser.lua`, `Core.lua`):** Added `Guild-Only Sync` (`sync.guildOnly`) to skip joining the public `ttgssync` channel while keeping `GUILD`/`PARTY`/`RAID` sync active, a **`My Guild`** quick-filter button in `/ex ranks`, and **All-Time Peak** GS/iLvl display in the 17-slot Gear Inspector. Ships alongside TacoTip `v1.2.5`.

### Included from v1.4.5

## 🆕 <span style="color:#d4a84b">What's New in v1.4.5</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

🚀 **<span style="color:#b4e634">Crowded-City Burst Reduction, Debounce Hardening &amp; Closed-Dashboard Gating (`Scanner.lua`, `Core.lua`, `Tooltips.lua`, `RankSync.lua`, `RankDB.lua`):</span>**

* **Non-blocking hover ranks & paced P2P sync:** `RankDB.GetPlayerRank` and `RankDB.GetTopRecords` resolve via `O(1)`/`O(log N)` binary search on dirty `>500`-player realms (deferring full rebuilds to idle `5.0s` timers), while `RankSync.QueueInspectRecord` paces non-self broadcasts off the hover frame (`2.0s` ring, `300s` dedup, combat skip, `#sendQueue >= 12` cap) and debounces channel cleanup (`1.0s`).
* **Shared 2s item-load throttle & O(1) idle item-load path:** `Scanner.lua` routes `requestItemData` and `scheduleRemoteItemRetry` through `_G.TacoTip_RequestItemDataThrottled` (with a 2.0s local fallback) and returns immediately on idle `ITEM_DATA_LOAD_RESULT` events.
* **Paced startup &amp; Forever self-profile capture:** Startup seeding paces at `2` entries every `0.15s`, and Forever self-profile capture skips `InCombatLockdown()` while separating `60s` 600-stat enumeration from `10s` derived refreshes.
* **Debounce &amp; closed-dashboard fixes:** `scheduleBindingRefresh` reuses pending same-GUID timers, refreshes immediately on GUID switch, and cancels on `FadeOut`; `RankSync` gates live leaderboard timers on `_G.TacoTip_IsExtrasLeaderboardVisible`, caps inspect-broadcast bursts at `#sendQueue >= 12`, guards `CHAT_MSG_ADDON`/channel filters against secret payloads, and `RankDB.BuildSortedIndices` uses `_G.wipe`. Ships alongside TacoTip `v1.2.3`.

### Included from v1.4.4

## 🆕 <span style="color:#d4a84b">What's New in v1.4.4</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

⏱️ **<span style="color:#b4e634">Tooltip Refresh Debounce (`Tooltips.lua`):</span>**

* **Bursts collapse to one trailing refresh:** Arrival-driven binding refreshes (local/remote publishes, inbound sync records, `RefreshIfBound`/`RefreshVisible`, Shift changes) now funnel through a self-contained 0.25s trailing debounce inside Extras instead of forcing a `RefreshData()` per arrival. An isolated refresh after a quiet window still renders immediately; first-show tooltips are untouched. The trailing fire revalidates through the existing binding checks (shown state, GUID match, fade-out), so a tooltip that hid or changed unit during the window is never refreshed stale.
* **Richer local dataset (Tier 1):** Each scanned character now also stores lifetime achievement points, the inactive talent group's points with the active group, a Forever tree summary, and per-slot effective item levels locally in `TacoTipExtrasDB` for future features and external tools — never sent over the sync wire, never shown in the leaderboard, and preserved across peer updates.
* **Forever self profile (Tier 1, local-only):** On WoW Forever, Extras also snapshots your own lifetime statistics (gold earned, enemies killed, raid bosses and dungeons completed, by stat ID with names) and derived character stats (attributes, attack power, resistances, combat ratings) into `TacoTipExtrasDB.selfProfile`, refreshed under a 10-second throttle — never sent over the sync wire and never rendered.

### Included from v1.4.3

## 🆕 <span style="color:#d4a84b">What's New in v1.4.3</span>

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

🎒 **<span style="color:#b4e634">Inspected Players' Gear Now Persists Locally (`Scanner.lua`, `RankDB.lua`):</span>**

* **Remote gear survives `/reload`:** Background and hovered inspects of other players now write their gear row (item IDs plus enchant/gem extras) into the bounded local gear table — previously only your own character's gear persisted, and inspected players' gear lived only for the session unless a peer broadcast it. Restore-seeded entries are not re-stamped as freshly seen.
* **Richer local dataset, same wire:** Records now also carry `baseGs` (unenhanced GearScore), the inspected unit's `inspSpecID`, and active-group talent points as local-only SavedVariables fields for external tooling. They are never sent over the `R;2` sync wire, never change ranking, and are preserved across minimal peer updates. The guild-enrichment path in `HandleTalentsReady` now also fires when a record's guild arrives after the initial capture.
* **Diagnostics:** `/ex debug` now reports async hover promotions (`async-hover-promotions=`), so hover-driven capture contention is visible alongside queue depth.

### Included from v1.4.2

_Current build status: offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification pending._

📈 **<span style="color:#b4e634">50,000-Player Realm Capacity (`RankDB.lua`):</span>**

* **Cap raised to 50,000 players / 5,000 gear rows:** Live realms reached ~28,000 tracked players against the old 30,000 ceiling, so `MAX_CAPACITY` is now `50000` and `GEAR_MAX_ENTRIES` is `5000`. The login prune and the `SAVED_VARIABLES_TOO_LARGE` emergency prune scale with the new caps automatically.

⚔️ **<span style="color:#b4e634">Local-Only PvP Dataset Collection (`Scanner.lua`, `RankDB.lua`):</span>**

* **More player stats, collected silently:** When a player is scanned, Extras now also records lifetime honorable/dishonorable kills and last-week honor standing (Classic clients), honor level (WoW Forever/Retail), and the PvP-flag state — stored only in your local `TacoTipExtrasDB`, never sent over the sync wire and never shown on the leaderboard. They exist so the dataset behind the leaderboard keeps getting richer for future features and external tools.

### Included from v1.4.1

_Current build status: offline verification gates passed (Lua 5.1/5.4/LuaJIT harness 42/42, `wowlua_ls` 0 errors); in-game verification pending._

📈 **<span style="color:#b4e634">30,000-Player Capacity &amp; Website-Ready SavedVariables Schema (`RankDB.lua`, `Scanner.lua`):</span>**

* **30,000-Player / 3,000-Gear Cap:** Raised `RankDB.MAX_CAPACITY` from `20,000` to `30,000` (~7.9 MB SavedVariables) and `RankDB.GEAR_MAX_ENTRIES` from `2,000` to `3,000` to accommodate mega-realms without premature eviction.
* **Website-Ready Realm &amp; Player Enrichment (`TacoTipExtrasDB.meta`, `ranks`, `gear`):** Added `RankDB.TouchRealmMeta()` (`schemaVersion = 2`, `addonVersion`, `clientFamily`, `interfaceVersion`, `region`, `regionName`, `lastUpdated`, and per-realm metadata) plus optional additive player fields (`race`, `sex`, `guildRank`, `potGs`, `comp`, `ench`, `gems`, `firstSeen`, `peakGs`, `peakIlvl`) and per-slot `ench`/`gems` blobs on `TacoTipExtrasDB.gear`. Absent fields are omitted (`nil`) so minimal `R;2` wire packets stay 100% compatible and 0 extra bytes, while existing website enrichment and monotonic peaks are preserved across minimal sync merges.

### Included from v1.4.0

_Current build status: offline verification gates passed (Lua 5.1/5.4/LuaJIT harness 42/42, `wowlua_ls` 0 errors); in-game verification pending._

🚀 **<span style="color:#b4e634">Major Memory &amp; Garbage-Churn Reduction (`RankDB.lua`, `Cache.lua`, `Tooltips.lua`, `Frames.lua`, `Scanner.lua`):</span>**

* **Zero-Sub-Table `RankDB` Index Rebuilds:** Replaced the 20,000 per-entry `{ overallRank, factionRank, classRank }` hash tables allocated on every `BuildSortedIndices` rebuild (~4.5 MB garbage per rebuild) with three reused flat per-realm maps (`overall`, `faction`, `class`), and capped derived index caches to 2 active realms (`MAX_CACHED_INDEX_REALMS = 2`) while preserving all persisted `TacoTipExtrasDB` rows.
* **Parallel-Array Min-Heaps (`RankDB.lua`):** Converted `oldestHeap` and `gearOldestHeap` from `{ ts, guid }` wrapper tables to parallel arrays (`{ ts = {}, guid = {}, n = 0 }`), eliminating up to 22,000 heap wrapper allocations at capacity.
* **Zero-Clone `Cache.Peek` &amp; Read-Only Subscribers (`Cache.lua`, `Tooltips.lua`, `Frames.lua`, `Scanner.lua`):** Added `Cache.Peek` / `Cache.PeekFresh` and `Cache.Subscribe(fn, true)` read-only fan-out so internal tooltip, paper-doll/inspect frame, and scanner readers reuse immutable `PublishComplete` snapshots without deep-cloning 17-slot gear/metric trees on every hover or background scan, while `Cache.Get` / `Cache.GetFresh` keep full deep-clone isolation for external callers.
* **Bounded `seededRecordGUIDs` Ledger (`Scanner.lua`):** Cleared `seededRecordGUIDs` alongside `Cache` evictions and enforced a 256-entry cap.
* **Compact AddOn Icon &amp; Memory Telemetry (`tt-2.tga`, `Core.lua`, `RankDB.lua`, `Cache.lua`):** Downscaled `TacoTip_Extras/tt-2.tga` from `2048×2048` (`12.58 MB`) to `256×256` (`196 KB`, `-98.4%`) and added live `memory-and-caches` telemetry (`lua-mem`, `cache`, `rankdb-index-realms`, `rankdb-rows`) to `/ex debug`.

### Included from v1.3.9

🛡️ **<span style="color:#b4e634">Synced Secret-Geometry &amp; Backdrop Hardening (`TacoTip v1.1.5`):</span>** Added `Core.SafeBackdropSetupTextureCoordinates` and installed it on `RankBrowser` backdrop frames (`TacoTipRankFrame` and the 17-slot gear inspector) to prevent `BackdropTemplateMixin:SetupTextureCoordinates` arithmetic errors on secret or non-numeric frame dimensions; guarded secret numbers ahead of `NaN` (`value == value`) and numeric comparisons across `Frames.lua`, `Minimap.lua`, and `Options.lua`.

⚡ **<span style="color:#b4e634">Faster Remote Item Retry Alignment (<code>Scanner.lua</code>):</span>** Tightened `REMOTE_ITEM_RETRY_DELAYS` from `{0.25, 0.75, 2.0}` to `{0.15, 0.45, 1.20}` to match TacoTip `v1.1.5`'s snappier city inspect and GearScore retry ladders while preserving the `4.0s` cooldown and `128`-entry cache invariants.

---

## 🆕 <span style="color:#d4a84b">What's New in v1.3.8</span>

_Release notes from v1.3.8:_

🏛️ **<span style="color:#b4e634">Class-Only Leaderboard Built for 12,000+ Player Realms (<code>Scanner</code>, <code>RankDB</code>, <code>RankSync</code>, <code>RankBrowser</code>):</span>** As WoW Forever realm databases grew past 12,000 tracked characters, collecting specialization metadata created inconsistent rows and wasted storage across class-level specs and spec swaps. Starting in `v1.3.8`, the leaderboard collects and displays **Class** only (`class` / `classID`, localized class names and class colors across `RankBrowser`, row tooltips, and the `/tt` dashboard). Canonical `class` <-> `classID` normalization keeps synced and local rows uniform while keeping the 13-field `R;2` wire format 100% compatible with existing peers, and fresh scans self-heal legacy polluted spec fields cleanly.

📊 **<span style="color:#b4e634">Guaranteed Average iLvl &amp; New-Player Capture (<code>Scoring</code>, <code>Scanner</code>, <code>RankDB</code>, <code>Tooltips</code>):</span>**

* ⚔️ Fixed **Titan's Grip** (`INVTYPE_2HWEAPON` main-hand + occupied off-hand) blocking `averageItemLevel` to unavailable — both equipped weapons now score cleanly into Average iLvl.
* 🌱 Lowered `RankDB.ValidateRecord`'s minimum iLvl threshold (`1.0` -> `0.1`), added slot-level `computeFallbackAverageItemLevel`, and added dual `(fallbackGS, fallbackILvl)` recovery from `TT_GS:GetScore` so **brand-new / low-level characters** wearing grey/white starter gear always record both GearScore and Average iLvl on first hover/login.
* 🔄 `RankDB.StoreRecord` now preserves existing positive `ilvl` / `classID` on partial updates (and backfills missing `ilvl`/`classID` from equal-GS packets even on older-timestamp arrivals).
* 🛡️ Tooltip **`GS Rank:`** rows (`#14 [#2 Warrior]`) now fall back to `RankDB.GetRecord(guid)` when `UnitClass` is temporarily unreadable, so new or restricted-map players display their class standing reliably.

✨ **<span style="color:#b4e634">Synced Upgraded Dashboard Leaderboard (<code>TacoTip v1.1.4</code>):</span>** Exposed `TacoTipExtrasShowGear` so the redesigned leaderboard inside TacoTip's `/tt` → **Extras** tab (3-card KPI strip, taint-free Class filter picker, sortable `Lvl`/`iLvl`/`GearScore` columns, Class column, podium/self highlights, proportional GS bars, and $O(1)$ scroll updates for 12k+ players) opens any player's 17-slot gear inspector on click.

🎨 **<span style="color:#b4e634">Included from v1.3.7 — Tooltip Preset Layout Sync:</span>** Main TacoTip's `Compact/Wide` (`tip_style = 2`) and `Compact` (`tip_style = 3`) presets sync smoothly to Extras' stacked single-column Detailed layout while `Wide` and Shift-held `Compact/Wide` render 2-column Wide rows; retired `LibClassicInspector` probe fallbacks are removed.

---

## 📋 <span style="color:#d4a84b">Requirements &amp; Installation</span>

* **Required Dependency:** **[TacoTip](https://www.curseforge.com/wow/addons/tacotip-gearscore)** (`v0.8.0+`, recommended **`v1.1.5`**). `TacoTip_Extras.toc` declares `## Dependencies: TacoTip`, so TacoTip loads first and supplies base GearScore (`TT_GS`) and inspection data via `LibForeverInspector`.
* **Install Steps:**
  1. Ensure **TacoTip** is installed in `Interface/AddOns/TacoTip/`.
  2. Drop **TacoTip Extras** into `Interface/AddOns/TacoTip_Extras/`.
  3. Confirm the TOC filename matches the folder name (`TacoTip_Extras.toc`), otherwise the WoW client will not load the add-on.

---

## 📊 <span style="color:#d4a84b">Enhancement Metrics &amp; Player-Tooltip Modes</span>

### The 6 Metrics

| Metric | What It Measures |
| :--- | :--- |
| **<span style="color:#59f0dc">Current GS</span>** | Present primary GearScore: equipped-item base GearScore (`TT_GS`) plus supported permanent enchant (`x1.05`) and gem (`+5` per socket) bonuses. Temporary weapon buffs do not count. |
| **<span style="color:#59f0dc">Potential GS</span>** | Current GS plus confirmed missing eligible permanent enchants and confirmed empty sockets. Not a BiS simulator — measures only confirmed unenhanced slots. |
| **<span style="color:#59f0dc">Delta</span>** | `Potential GS - Current GS` — exact confirmed GearScore gain available from enchanting/gemming current gear. |
| **<span style="color:#59f0dc">Completion</span>** | Percentage of confirmed eligible enchant and socket opportunities currently filled. |
| **<span style="color:#59f0dc">Average iLvl</span>** | Average item level across the fixed equipment-slot model (unaffected by enchants/gems). |
| **<span style="color:#59f0dc">Unenhanced GS</span>** | Optional baseline comparison showing the equipped items with installed enchant/gem bonuses removed. |

> **<span style="color:#e67e23">The Level-70 Rule:</span>** On Classic clients, Potential GS, Delta, and Completion are hidden below level 70 while **Restrict Potential, Completion, and warnings to level 70** is enabled (default). Turn it off to show them at any level. On **WoW Forever (Camelot)**, this gate is bypassed automatically so enhancement completion tracks across all character levels.

### Player-Tooltip Display Modes

A fresh install starts in **Detailed** mode so every enabled metric is immediately visible:

* **Disabled:** Shows no Extras rows and releases TacoTip's native player GearScore lines cleanly.
* **Minimal:** Shortest summary prioritizing `Current GS` and `Average iLvl` (omits `Unenhanced GS`).
* **Compact:** Up to two concise rows (`GS`, optional `Average iLvl`, positive `Delta`, `Completion`); omits `Potential GS`, `Unenhanced GS`, and raw fraction.
* **Detailed:** Separate labelled rows in order: `Current GS`, `Potential GS`, `Delta`, `Completion`, `Average iLvl`, and optional `Unenhanced GS`.

---

## 🏆 <span style="color:#d4a84b">Server-Wide GearScore Leaderboard &amp; P2P Sync</span>

TacoTip Extras runs a decentralized, HonorSpy-style peer-to-peer sync engine that continuously builds a realm-wide leaderboard of up to **100,000 players**:

### Interactive Leaderboard Window (`/ex ranks`)

* 🏛️ **Whole-Realm Standings:** Ranks the entire realm (`All Realm`, `Alliance`, `Horde`) with Class-only display (`Warrior`, `Mage`, `Shaman`, etc.), class-color bars, and class-colored names.
* 🎯 **Opens Centered on You:** Automatically scrolls and centers on your own rank every time you open it (honouring active filters/search). Use **`▲ Top`** or **`▼ My Rank`** anytime, or navigate with `Up`/`Down` + `Enter` (`Esc` closes cleanly on every client).
* 🔍 **Live Filtering & Multi-Column Sorting:** Filter by **Class** dropdown, **Guild** substring, or **Name** search. Sort by `GEARSCORE`, `iLVL`, `LEVEL`, or `LAST SEEN` — the `#` column always preserves canonical GearScore rank so sorting never distorts standings.
* 👕 **Click-to-Inspect 17-Slot Gear Panel:** Clicking any row opens a themed dark 17-slot equipment panel with real hoverable item links (live links for fresh session scans; dimmed item-ID links with a last-synced timestamp for historical records) and localized `INVTYPE_*` slot labels.
* 🎨 **Percentile Colors, `YOU` Badge & Density Toggle:** Top ranks and tooltip `GS Rank: #14 [#2 Warrior]` lines are percentile-colored; your own row shows a `YOU` marker; **Comfortable rows** switches between 26px and 32px row spacing.
* 🖥️ **Embedded Inside Main TacoTip (`/tt` → Extras):** View KPI cards (**Realm Population**, **Top Realm Leader**, clickable **Your Standing**), filter by faction or **Class**, sort columns, click rows to inspect gear, and trigger **Sync Now** directly inside TacoTip's dashboard.

### Silent Background Sync (`ttgssync`)

* 🤫 **Zero Chat Clutter:** Exchanges compact 13-field `R;2` records over a passworded private channel (`ttgssync`, hidden from chat frames and numbered channel lists) with automatic `GUILD`, `PARTY`, `RAID`, and `INSTANCE_CHAT` fallbacks.
* ⚡ **Active Querying & Token-Bucket Protection:** Sends a jittered `Q` query on login/zone transitions so fresh installs populate quickly (`S` own record + `T` top-record digest), while enforcing 20s query cooldowns, 240-byte packet bounds, and a 1 msg / 1.5s (burst 3) token bucket to prevent disconnects.
* 🛡️ **PvP / Restricted-Chat Safe:** Automatically pauses channel joins during addon chat restrictions (`chat_restricted`) without tripping protected-function alarms, and resumes automatically once restrictions lift.
* 🧹 **60-Day Auto-Prune:** Caps realm standings at **100,000 players** (~26.4 MB SavedVariables) and synced gear at **15,000 rows per realm** with automatic 60-day stale pruning.

### 🔒 What Other Players Can See (Sync Privacy)

The P2P sync is transparent and sends **only** leaderboard data — never chat messages or addon settings:

* **Unique Character GUID** (so records update cleanly without duplicates).
* **Name, Class (`classID`), Guild, Level, PvP Rating, GearScore, Average iLvl, and Timestamp** (`specID = 0`, `specName = ""` on fresh captures; realm is never sent — inbound records always file under the receiver's realm).
* **Inspected Players:** Inspecting someone shares their updated record over the sync channel too.
* **Gear on Request Only:** Clicking a row requests equipped **item IDs only** (`G` / `D` chunks) — no item links, enchant names, or gem names leave your client.
* **Open Protocol:** The channel name and wire format are unencrypted and part of the shipped Lua files.

---

## 🛡️ <span style="color:#d4a84b">Character &amp; Inspect Summaries</span>

Character and Inspect windows share one summary mode (`Disabled`, `Basic`, `Detailed`):

* **WoW Forever (Camelot):** Keeps TacoTip's native `foreverStatsFooter` on the Character stats pane untouched; Extras renders on the **Inspect** window.
* **Classic Era / TBC / Titanforge / Retail:** Extras manages both Character and Inspect summaries via an in-memory visibility lease while `Basic` or `Detailed` is active, cleanly restoring TacoTip's native overlays when disabled.
* **Locked Drag Handles:** Positions are locked by default. **Unlock summary positions** reveals compact drag handles (mouse-disabled text) that save Character and Inspect offsets independently.

---

## ⚙️ <span style="color:#d4a84b">Settings, Minimap &amp; Integration</span>

* **Native Nested Options:** Open via `/ex`, right-clicking the minimap button, or **Esc → Options → AddOns → TacoTip → TacoTip Extras**, with an **Equipment Windows** child page.
* **Master Switch & Safe Restore:** **Enable add-on** toggles all Extras output and releases TacoTip leases cleanly; **Restore TacoTip settings** returns player tooltips to TacoTip without altering your equipment summary preferences.
* **Shaman Blue Sync:** Defaults to Blue Shamans across tooltips, equipment summaries, and the leaderboard, and automatically stays in sync with main TacoTip's Shaman Blue setting.
* **Shared Debug Snapshot:** `/ex debug` (also exposed via `_G.TacoTipExtrasPrintDebugSnapshot` for TacoTip `/tt diag`) prints live scan state, metric values, sync buckets, and listener health.

---

## 💾 <span style="color:#d4a84b">Saved Variables &amp; Storage</span>

* All preferences, realm standings (`TacoTipExtrasDB.ranks[<realm>]`), synced gear (`TacoTipExtrasDB.gear`), and export/realm metadata (`TacoTipExtrasDB.meta`) live in **`TacoTipExtrasDB`**.
* Website-ready enrichment fields (`race`, `sex`, `guildRank`, `potGs`, `baseGs`, `inspSpecID`, `talentPoints`, `comp`, `ench`, `gems`, `firstSeen`, `peakGs`, `peakIlvl` on `ranks`, plus `ench`/`gems` on `gear`) are stored additively when captured and preserved across minimal P2P sync updates.
* Legacy pre-1.0.0 `TacoTipGearScoreEnhancerDB` tables are ignored cleanly without errors or migration.
* Each compact record averages ~276 bytes; at the 100,000-player cap SavedVariables remains ~26.4 MB.

---

## ⚠️ <span style="color:#d4a84b">Known Limitations &amp; Technical Contracts</span>

* **Release Status:** **v1.5.2** is the current repository build (offline verification passed; in-game verification pending).
* **Partial English Status Lines:** While all core UI, columns, tooltips, class names, options controls, and 11 locales are translated, the three Options diagnostic status strings (`TacoTip integration: …`, `Remote enhancement analysis: …`, `Remote enhancement blocker: …`), `Reset summary positions`, `How these scores work`, the `Drag` handle label, and gear panel `Last synced …` notes remain English-only.
* **`GetItemStats` & Socket Contract:** Classic Era, TBC Anniversary, and Titanforge lack `GetItemStats`, so gem bonuses still score from item links while empty sockets / Potential GS / Completion stay omitted rather than guessed. On Retail & WoW Forever, `C_Item.GetItemNumSockets` is cross-checked in both directions against parsed link gems; contradictory items withhold socket-based metrics instead of guessing.
* **Capability Gating (`TacoTipAdapter`):** Enforces TacoTip `>= 0.8.0` and probes required `LibForeverInspector` capabilities rather than hardcoding inspector versions (`Adapter.GetCapabilityReport()` exposes every probe).
* **Cross-Faction Races:** Faction is never transmitted over `ttgssync`; dual-faction races (Pandaren, Dracthyr, Earthen, Haranir) remain in `All Realm` without guessing Alliance/Horde.
* **Base GearScore Authority:** `Scoring.lua` delegates base GearScore exclusively to TacoTip's `TT_GS` and applies verified enchant (`x1.05`) and gem (`+5`) deltas on top.

---

## 🧪 <span style="color:#d4a84b">Automated Verification</span>

The offline harness loads every file in `TacoTip_Extras.toc` order against mocked client profiles for all 5 client families and runs across **Lua 5.1, Lua 5.4, and LuaJIT** (`42` invocations total: `14` scenarios × `3` interpreters):

```bash
bash TacoTip_Extras/Tests/harness/run_all.sh
```

| Client | `WOW_PROJECT_*` Constants | `GameTooltip` `OnTooltipSetUnit` | Tooltip Driver | `GetItemStats` Gate |
| :--- | :--- | :--- | :--- | :--- |
| Classic Era `11509` | All 6 (`WOW_PROJECT_ID = 2`) | Yes | `unit-hook` | Absent (degraded sockets) |
| TBC Anniversary `20506` | All 6 (`WOW_PROJECT_ID = 5`) | Yes | `unit-hook` | Absent (degraded sockets) |
| WotLK Titanforge `38002` | All 6 (`WOW_PROJECT_ID = 11`) | Yes | `unit-hook` | Absent (degraded sockets) |
| WoW Forever `16001` | `MAINLINE` + `CLASSIC` only | No | `poll` (`OnUpdate`) | **Present** |
| Retail `120105` / `120107` | `MAINLINE` + `CLASSIC` only | No | `poll` (`OnUpdate`) | **Present** |

Every driver scenario drives the real `Scanner`, `Cache`, `GameTooltip`, and driver scripts end-to-end across `ok`, `devname`, `older`, `nocaps`, `nostats`, and `nosettings` variants plus live leaderboard behavior assertions.

---

## 🌍 <span style="color:#d4a84b">Localization</span>

TacoTip Extras ships with complete translations across all 11 official World of Warcraft locales (automatically following TacoTip's language selector):

* **English** (`enUS` / `enGB`) • **German** (`deDE`) • **Spanish** (`esES` & `esMX`) • **French** (`frFR`) • **Italian** (`itIT`) • **Korean** (`koKR`) • **Brazilian Portuguese** (`ptBR`) • **Russian** (`ruRU`) • **Simplified Chinese** (`zhCN`) • **Traditional Chinese** (`zhTW`)

---

## 📜 <span style="color:#d4a84b">Attribution, Provenance &amp; License</span>

TacoTip Extras is released under the **MIT License** — see [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

* **Current Author & Maintainer:** **AcidBomb (Pilsung)** (`Copyright (c) 2026 AcidBomb`)
* **Upstream Reference Author:** **NS** — **[TacoTip GearScore Enhancer](https://www.curseforge.com/wow/addons/tacotip-gearscore-enhancer)** (`Copyright (c) 2026 NS`, MIT License)

### Provenance Summary

* **From TacoTip GearScore Enhancer (`Copyright (c) 2026 NS`):** Companion add-on dependency architecture, enhancement scoring model (`Current GS`, `Potential GS`, `Delta`, `Completion`, `Average iLvl`, `Unenhanced GS`, `x1.05` enchant / `+5` gem rules, slot policies, level-70 gate), session inspect cache & async item-load scanning, tooltip display modes, Character/Inspect overlays, Options layout, and minimap toggle concept.
* **Added & Redesigned in TacoTip Extras (`Copyright (c) 2026 AcidBomb`):** Isolated `TacoTipExtrasDB`, `TT_GS`-delegated base GearScore (fixing ilvl 120+ drift) & capability-probed `TacoTipAdapter`, the 100,000-player Class-only **Realm Leaderboard & `ttgssync` P2P Sync Engine** (`RankDB`, `RankSync`, `RankBrowser`, `/tt` dashboard tab, 17-slot Gear Inspector, website-ready SavedVariables enrichment), full 5-client support including WoW Forever (`16001`) & Retail (`120105`/`120107`) secret-value/taint hardening, 11-language localization, and the 42-invocation multi-Lua automated test suite.

> _TacoTip is a required external dependency; it is not bundled, modified, redistributed, or forked, and this project does not imply endorsement by TacoTip or its author._

<!--
release-metadata (verified by Tools/verify_release_extras.sh --worktree)
version: 1.5.4
-->
