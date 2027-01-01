<h1 style="text-align:center;">⚡ **<span style="color:#d4a84b">TacoTip</span> <span style="color:#bcc3cc">Extras</span>** ⚡</h1>

<p style="text-align:center;">![TacoTip Extras](https://media.forgecdn.net/attachments/2065/485/2-png.png) ![language](https://media.forgecdn.net/attachments/2285/633/language-support-png.png)</p>

<p style="text-align:center;">[![Downloads](<https://img.shields.io/badge/Downloads-30,000+-brightgreen?style=for-the-badge&logo=curseforge&logoColor=white>)](https://www.curseforge.com/wow/addons/tacotip-extras) [![Version](https://img.shields.io/badge/Release-v1.6.1-d4a84b?style=for-the-badge&logo=worldofwarcraft&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-extras) [![Dependency](https://img.shields.io/badge/Requires-TacoTip-2ecc71?style=for-the-badge&logo=curseforge&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](LICENSE) [![Discord](<https://img.shields.io/badge/Discord-Join Community-5865F2?style=for-the-badge&logo=discord&logoColor=white>)](https://discord.gg/JuVJBwXqv)</p>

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

> **<span style="color:#d4a84b">Supported clients:</span>** Classic Era (`11509`), TBC Anniversary (`20506`), Titanforge (`38002`), WoW Forever (`16001` / `16002` PTR), and Retail (`120105` / `120107`) — one install covers all five. In-game verification on the Forever 1.60.2 PTR is still pending; offline gates pass (see Verification below).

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
| **<span style="color:#59f0dc">/ex sync</span>** | Trigger an immediate peer-to-peer leaderboard sync (same as **Sync Now** in the dashboard) |
| **<span style="color:#59f0dc">/ex debug</span>** | Print live diagnostic snapshot to chat (scan state, metrics, sync buckets, listener errors) |
| **<span style="color:#59f0dc">/ex help</span>** | List the Extras slash commands in chat |
| 🖱️ **<span style="color:#d4a84b">Minimap Left-Click</span>** | Toggle the **Realm GearScore Leaderboard** window |
| 🖱️ **<span style="color:#d4a84b">Minimap Right-Click</span>** | Toggle the **TacoTip Extras** Settings category |

---

## 🆕 <span style="color:#d4a84b">What's New in v1.6.1</span>

⚡ **<span style="color:#b4e634">Inspect/Tooltip Hardening, `RankSync` &amp; `RankDB` Consistency, `Cache` 3-Tier Eviction &amp; `RankBrowser` 100k Optimization:</span>**

* **Future-Schema Safety, `Cache` 3-Tier Eviction &amp; `RankDB` Consistency (`Core.lua`, `Cache.lua`, `RankDB.lua`):** Added `Core.IsFutureDatabaseSchema()` / `RankDB.IsFutureDatabaseSchema()` to gate writes/pruning/packing on future schemas, upgraded `Cache.lua` eviction to 3 tiers (`expired` → `complete` → `pending`) before `publishState`, added `StoreGear` partial non-replace merging, `O(1)` `nameIndex` eviction, 30-day `GetTopRecords` cutoff, and `foreverTrees` pack escaping.
* **`RankSync` Protocol &amp; Taint-Safe Channel Hiding (`RankSync.lua`):** Fixed `LE_PARTY_CATEGORY_INSTANCE` `INSTANCE_CHAT` routing, replaced `ChannelListMixin` mutation with a taint-safe `ChannelFrame.ChannelList:Update` post-hook, added inbound `R`/`S`/`T`/`D` `isOwnSender` + `recordIsSameRealm` + 30-day epoch cutoff, `pendingCombatQueries` `senderGUID`, `ADDON_RESTRICTION_STATE_CHANGED` restriction gating, and `QueueInspectRecord` queue-cap deferral.
* **Scanner, Tooltip &amp; 100k Leaderboard Optimizations (`Scanner.lua`, `Tooltips.lua`, `Frames.lua`, `RankBrowser.lua`):** Rejected incomplete `INVENTORY_READY` snapshots in `Scanner.lua`, added fail-closed `IsTooltipType(Unit)` &amp; `owner` forbidden checks in `Tooltips.lua`, fixed `IsAddOnLoaded` boolean handling in `Frames.lua`, unregistered `ITEM_DATA_LOAD_RESULT` on `CloseGear()`, deduped `Toggle`/`RebuildUI` `UpdateUI()` calls, and removed `tonumber()` churn in `sortEntries`. Pairs with **TacoTip v1.4.3**.

## 🆕 <span style="color:#d4a84b">What's New in v1.6.0</span>

_Historical build status at its release (2026-12-30): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors / 98.4% workspace type coverage); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.6.1 above._

⚡ **<span style="color:#b4e634">Secret-Safe `RefreshData()` Guards, UTF-8 Boundary Truncation, `1.60.2` PTR `senderGUID` &amp; `wowlua_ls` Clean Sweep:</span>**

* **Secret-Safe Tooltip Refresh (`Tooltips.lua`):** `refreshBinding` now validates `C_Secrets.ShouldUnitIdentityBeSecret`, `canaccesstable`, `getterName` (`"GetUnit"`/`"GetWorldCursor"`), `getterArgs`, and `tooltipData` (`guid` / `lines[i].unitToken`) before calling `RefreshData()`, preventing aura-tooltip and restricted-unit taint errors.
* **Clean UTF-8 Truncation &amp; `1.60.2` PTR Self-Echo Guard:** `RankDB.sanitizeString` truncates multi-byte UTF-8 names/guilds cleanly at character boundaries, and `RankSync.respondToQuery` threads `senderGUID` so `Q;` self-echoes are skipped reliably on Forever `1.60.2` PTR.
* **Zero-Warning `wowlua_ls` Sweep &amp; TacoTip v1.4.2 Compatibility:** Cleared all updated `wowlua_ls` warnings across `Core.lua`, `Minimap.lua`, and `RankBrowser.lua` (`0` errors, `0` non-`unused-function` warnings), added `RankDB.FindRecordByName` (`RankDB.lua`) so core TacoTip's `/tt guild` roster can hydrate GearScore/iLvl/Peak/Enhancements from the Extras leaderboard by name when Guild sync hasn't provided a score, and pairs with **TacoTip v1.4.2** (`SyncDB` gear persistence, arena gating, `/tt diag` SyncDB telemetry &amp; `G;`/`D;` sync with full Extras handoff).

## 🆕 <span style="color:#d4a84b">What's New in v1.5.9</span>

_Historical build status at its release (2026-12-30): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors / 98.6% workspace type coverage); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.6.0 above._

⚡ **<span style="color:#b4e634">Chunk-Packed SavedVariables (`constant table overflow` Fix) &amp; Pre-Logout 30-Day Pruning:</span>**

* **Chunk-Packed SavedVariables (`ranksPacked` / `gearPacked`):** `RankDB.PackForSave()` / `RankDB.UnpackOnLoad()` (`RankDB.lua`, wired in `Core.lua`) serialize `ranks` and `gear` into 200-row string chunks on `PLAYER_LOGOUT` and unpack on login or first access, reducing 100,000 rank rows + 15,000 gear rows to ~575 Lua string constants so high-population realms never hit Lua 5.1's 262,143 `constant table overflow` limit on reload/login.
* **Pre-Logout 30-Day Pruning:** `PLAYER_LOGOUT` now runs `RankDB.PruneAllRealms()` before packing so expired >30-day rows are purged before writing `TacoTipExtrasDB` to disk.
* **TacoTip v1.4.1 Compatibility:** Pairs with **TacoTip v1.4.1** (`diagnostics.lua` packed-format support) while remaining 100% compatible with existing `R;2` / `G` / `D` wire peers and legacy SavedVariables.
* **Packed-Payload Preservation &amp; Future-Schema Safety:** Unrecognized `ranksPacked`/`gearPacked` versions are never overwritten when live rows exist, and prune/pack/unpack are skipped entirely for a future database schema (`schema > 2`) so a downgrade cannot strip unknown fields.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.8</span>

_Historical build status at its release (2026-12-28): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors / 98.9% workspace type coverage); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.5.9 above._

⚡ **<span style="color:#b4e634">Interactive Gear Inspector, ItemID Link Resolution, Easier Gear Sync &amp; 98.9% Type Coverage:</span>**

* **Interactive Hoverable Gear Popup:** Hovering any slot in the Gear Inspector now shows the full Blizzard item tooltip (`SetHyperlink` / `SetItemByID`), displays item icons, supports **Shift-click** to link items into chat, shows a class/GS/iLvl/guild subtitle, and automatically resolves uncached `item:<id>` rows via `ITEM_DATA_LOAD_RESULT`.
* **ItemID-First Resolution &amp; Local Enchant Indicator:** Persisted gear rows now resolve full quality-colored item links, icons, and stored effective item levels whenever available, and locally scanned persisted rows retain their Enchant indicator dot (socket completeness remains session-only).
* **Easier Peer Gear Sync (`RankDB` Fallback + Sync Button):** `RankSync` now answers `G;` gear queries from your 30-day `RankDB` gear cache when a player is no longer in the 5-minute in-memory `Scanner` window, and the Gear Inspector adds a one-click **Sync Gear** button (plus automatic background refresh for >24h stale gear).
* **Broader Scanner Gear Persistence &amp; Live Refresh:** `Scanner` now persists missing `RankDB` gear across same-revision inspect skips, `TALENTS_READY`, and warm-seed restores, and refreshes an open Gear Inspector live as soon as new gear lands.
* **98.9% Static Type Coverage &amp; TacoTip v1.3.8 Compatibility:** Expanded `wowlua_ls` type coverage across all Extras modules (`0` errors, `0` non-`unused-function` warnings, `0` first-party LuaLS warnings) while staying 100% compatible with **TacoTip v1.3.8** and existing `R;2` / `G` / `D` wire peers.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.7</span>

_Historical build status at its release (2026-12-26): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors / 98.3% workspace type coverage); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.5.8 above._

⚡ **<span style="color:#b4e634">30-Day Cache, Full GearScore Color Band, Buff Tooltip Isolation &amp; Sync Opt-Out:</span>**

* **30-Day Leaderboard &amp; Gear Cache:** Standings and synced player gear now cache for **30 days** (down from 60 days), keeping your Realm Leaderboard fresher and SavedVariables leaner.
* **Full 7-Band `GS Rank:` GearScore Colors:** `GS Rank:` on tooltips and `#` standings in the leaderboard now use the complete 7-tier GearScore color scale (Artifact red, Legendary orange, Epic purple, Superior blue, Uncommon green, Common white, Trash grey) while keeping Gold, Silver, and Bronze medals for `#1–#3`.
* **Fixed Buff Tooltip Bleed-Over:** Hovering your buffs or debuffs right after hovering a player no longer causes `Current GS:` and other Extras rows to bleed onto the buff tooltip.
* **True Sync Opt-Out with Master Switch:** Unchecking **Enable addon** in Extras Options now immediately stops all background leaderboard sharing and peer sync, not just tooltips and overlays.
* **Pre-Release Stability Polish &amp; TacoTip v1.3.7 Compatibility:** Expanded pre-release type safety across all five supported WoW clients while staying 100% compatible with **TacoTip v1.3.7** and your existing saved leaderboard data.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.6</span>

_Historical build status at its release (2026-12-26): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors / 98.1% workspace type coverage); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.5.7 above._

⚡ **<span style="color:#b4e634">Reliability &amp; Stability Polish:</span>**

* **Safer Gear Caching &amp; Background Sync:** Improved how cached player gear, expiration checks, and background leaderboard sync handle partial or missing data so tooltips and the Realm Leaderboard stay responsive without errors.
* **Minimap Button &amp; Tooltip Formatting:** Hardened minimap button angle normalization and tooltip metric formatting when character values are incomplete or restricted.
* **100% Compatible with TacoTip v1.3.6:** Ships alongside **TacoTip v1.3.6** with zero changes to GearScore scoring, `R;2` sync wire format, or `TacoTipExtrasDB` SavedVariables layout.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.5</span>

_Historical build status at its release (2026-12-25): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors / 90.1% workspace type coverage); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.5.6 above._

⚡ **<span style="color:#b4e634">90.1% Static Type Coverage — What It Means for Players &amp; What Changed:</span>**

* **Why 90.1% Type Coverage Matters for You:** Static type checking verifies how TacoTip Extras reads character caches, calculates enhancement scores, syncs leaderboard data, and renders equipment panels across all supported WoW clients _before_ release—catching missing-data (`nil`) crashes and UI frame mismatches before they can cause Lua error popups in-game.
* **Equipment Windows, Tooltips &amp; Options Fixes:**
  * Hardened unit class lookups and inline metric/color text formatting when inspecting players with incomplete or restricted data.
  * Fixed gear-panel frame/backdrop setup, summary outline visibility updates, and option help tooltip owner checks so hovering or toggling overlays stays error-free.
* **Leaderboard &amp; P2P Sync (`ttgssync`) Fixes:**
  * Guarded class-ID and class-color lookups during `ttgssync` decoding and realm leaderboard rendering so unknown or partial records never break the browser.
* **Scanning, Caching &amp; Scoring Fixes:**
  * Fixed cache eviction tracking so evicted player GUIDs are returned and handled accurately.
  * Tightened character-level capture, fallback average item-level calculation, enhancement score fraction formatting, and inventory/talent scan-ready callbacks so partial scans degrade cleanly.
* **100% Compatible with TacoTip v1.3.5:** Ships alongside **TacoTip v1.3.5** with zero changes to GearScore scoring, `R;2` sync wire format, or `TacoTipExtrasDB` SavedVariables layout.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.4</span>

_Historical build status at its release (2026-12-24): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.5.5 / v1.5.6 above._

⚡ **<span style="color:#b4e634">Stability &amp; Nil-Safety Hardening:</span>**

* **Hardened Cache, Scoring &amp; Leaderboard Paths:** Added stricter nil and type guards across session cache lookups, enhancement scoring, leaderboard search/class/guild filtering, equipment compatibility handling, and gear-panel refreshes so incomplete or missing data degrades cleanly without Lua errors.
* **Synced with TacoTip v1.3.4:** ships alongside **TacoTip v1.3.4** with zero changes to GearScore scoring, `R;2` sync wire format, or SavedVariables layout.

## 🆕 <span style="color:#d4a84b">What's New in v1.5.3</span>

_Historical build status at its release (2026-12-22): offline verification gates passed (Lua 5.1 harness 14/14, `wowlua_ls` 0 errors); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.5.4–v1.5.6 above._

⚡ **<span style="color:#b4e634">WoW Forever 1.60.2 PTR Support &amp; Town Load Optimizations:</span>**

* **Forever PTR `16002` (`TacoTip_Extras.toc`):** advertises interface `16002` alongside `16001` so Extras loads cleanly on the WoW Forever `1.60.2` PTR.
* **Faster zone-in warm-up (`Core.lua`):** `SEED_SLICE_SIZE` 2 → 4 (still 0.15s per slice), so restored cache entries warm in about half the time.
* **Cheaper cache / retry / hints (`RankDB.lua`, `Scanner.lua`, `Cache.lua`, `Tooltips.lua`):** memoized the default realm key (`RankDB.ResetRealmKeyCache()` to clear), checked the 4s `RetryUnavailableRemote` cooldown before inspector reads, called `GetTime` directly in `Cache.clock()` and read it once in `expireIfNeeded`, and throttled the armed `OnUpdate` poll to 0.2s while keeping the first tick immediate. No timing constants, wire format, or SavedVariables shapes changed.

---

## 📋 <span style="color:#d4a84b">Requirements &amp; Installation</span>

* **Required Dependency:** **[TacoTip](https://www.curseforge.com/wow/addons/tacotip-gearscore)** (`>= 0.8.0`; the current v1.3.8 is recommended). `TacoTip_Extras.toc` declares `## Dependencies: TacoTip`, so TacoTip loads first and supplies base GearScore (`TT_GS`) and inspection data via `LibForeverInspector`. If TacoTip is missing or too old, Extras stays inert and reports it in Options / `/ex debug` instead of erroring.
* **Install Steps:**
  1. Ensure **TacoTip** is installed in `Interface/AddOns/TacoTip/`.
  2. Drop **TacoTip Extras** into `Interface/AddOns/TacoTip_Extras/`.
  3. Confirm the TOC filename matches the folder name (`TacoTip_Extras.toc`), otherwise the WoW client will not load the add-on.
  4. Enable both add-ons on the character-select **AddOns** screen, log in, then open **`/ex`** (or right-click the minimap button) and pick your tooltip mode — a fresh install starts in **Detailed** so every metric is visible while you decide.
  5. Open the leaderboard with **`/ex ranks`** or the minimap left-click. It populates as you and nearby players are inspected and as peer sync arrives — an empty board on first login is normal.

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
* 🧹 **30-Day Auto-Prune:** Caps realm standings at **100,000 players** (~26.4 MB SavedVariables) and synced gear at **15,000 rows per realm** with automatic 30-day stale pruning.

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

## 🆘 <span style="color:#d4a84b">Getting Help &amp; Troubleshooting</span>

1. **Leaderboard empty?** It fills from your own inspects plus peer sync. Stand near other players, hover/inspect a few, or press **Sync Now** (`/ex sync`). A solo fresh install starts near-empty — that is expected.
2. **Run the snapshot:** `/ex debug` prints scan state, metric values, sync buckets, and listener health. TacoTip's `/tt report` also includes Extras lines when Extras is loaded.
3. **Ask in Discord** ([https://discord.gg/JuVJBwXqv](https://discord.gg/JuVJBwXqv)) with your client family, `/ex debug` output, and a screenshot for visual issues. Never paste account credentials or full SavedVariables dumps publicly.
4. **Reset safely:** **Restore TacoTip settings** in Extras Options returns player tooltips to TacoTip without touching your saved leaderboard data (`TacoTipExtrasDB`). Deleting that file resets the board — back it up first if you care about history.

**FAQ**

* **Why is my rank missing on the board?** You must be captured (inspected or synced). If your own record qualifies, it appears once you inspect yourself via tooltip/character flow or sync; check `/ex debug` for scan state.
* **Why are Potential GS / Completion missing on my Classic character?** Classic-family clients below level 70 hide them while **Restrict … to level 70** is on (default), and socket-based metrics are omitted where the client has no socket API — never guessed. WoW Forever bypasses the level gate.
* **Does Extras change my GearScore?** No. Base GearScore always comes from TacoTip's `TT_GS`; Extras only adds verified enchant/gem deltas on top.
* **Can I opt out of sync?** Yes — the master **Enable add-on** switch stops all Extras output and sync. Guild-Only Sync (Options) limits sharing to guild/party/raid transports.

---

## ⚠️ <span style="color:#d4a84b">Known Limitations &amp; Technical Contracts</span>

* **Release Status:** **v1.6.1** is the current repository build (offline verification passed; in-game verification pending).
* **Partial English Status Lines:** While all core UI, columns, tooltips, class names, options controls, and 11 locales are translated, the three Options diagnostic status strings (`TacoTip integration: …`, `Remote enhancement analysis: …`, `Remote enhancement blocker: …`), `Reset summary positions`, `How these scores work`, the `Drag` handle label, and gear panel `Last synced …` notes remain English-only.
* **`GetItemStats` & Socket Contract:** Classic Era, TBC Anniversary, and Titanforge lack `GetItemStats`, so gem bonuses still score from item links while empty sockets / Potential GS / Completion stay omitted rather than guessed. On Retail & WoW Forever, `C_Item.GetItemNumSockets` is cross-checked in both directions against parsed link gems; contradictory items withhold socket-based metrics instead of guessing.
* **Capability Gating (`TacoTipAdapter`):** Enforces TacoTip `>= 0.8.0` and probes required `LibForeverInspector` capabilities rather than hardcoding inspector versions (`Adapter.GetCapabilityReport()` exposes every probe).
* **Cross-Faction Races:** Faction is never transmitted over `ttgssync`; dual-faction races (Pandaren, Dracthyr, Earthen, Haranir) remain in `All Realm` without guessing Alliance/Horde.
* **Base GearScore Authority:** `Scoring.lua` delegates base GearScore exclusively to TacoTip's `TT_GS` and applies verified enchant (`x1.05`) and gem (`+5`) deltas on top.

---

## 🧪 <span style="color:#d4a84b">Automated Verification</span>

The offline harness loads every file in `TacoTip_Extras.toc` order against mocked client profiles for all 5 client families. The release gate is **Lua 5.1 only** (`14` invocations: 12 load scenarios + 2 leaderboard-behaviour runs) because WoW ships Lua 5.1 — other interpreters may accept code the client rejects. Run other interpreters only as an exploratory check:

```bash
LUA=lua5.1 bash TacoTip_Extras/Tests/harness/run_all.sh   # the gate (default)
LUA=lua5.4 bash TacoTip_Extras/Tests/harness/run_all.sh   # exploratory, not a gate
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
* **Added & Redesigned in TacoTip Extras (`Copyright (c) 2026 AcidBomb`):** Isolated `TacoTipExtrasDB`, `TT_GS`-delegated base GearScore (fixing ilvl 120+ drift) & capability-probed `TacoTipAdapter`, the 100,000-player Class-only **Realm Leaderboard & `ttgssync` P2P Sync Engine** (`RankDB`, `RankSync`, `RankBrowser`, `/tt` dashboard tab, 17-slot Gear Inspector, website-ready SavedVariables enrichment), full 5-client support including WoW Forever (`16001`) & Retail (`120105`/`120107`) secret-value/taint hardening, 11-language localization, and the 14-invocation Lua 5.1 automated test suite.

> _TacoTip is a required external dependency; it is not bundled, modified, redistributed, or forked, and this project does not imply endorsement by TacoTip or its author._

<!--
release-metadata (verified by Tools/verify_release_extras.sh --worktree)
version: 1.6.1
-->
