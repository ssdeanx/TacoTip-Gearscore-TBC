<h1 style="text-align:center;">⚡ <span style="color:#F1C40F;">**__TacoTip__**</span> ⚡</h1>

<p style="text-align:center;">![tbc-ss1](https://media.forgecdn.net/attachments/2178/795/1-png.png) ![language](https://media.forgecdn.net/attachments/2285/633/language-support-png.png)</p>

<p style="text-align:center;">[![Downloads](<https://img.shields.io/badge/Downloads-Almost 1M!-brightgreen?style=for-the-badge&logo=curseforge&logoColor=white>)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![Version](https://img.shields.io/badge/Release-v1.3.4-brightgreen?style=for-the-badge&logo=worldofwarcraft&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](LICENSE) [![Discord](<https://img.shields.io/badge/Discord-Join Community-5865F2?style=for-the-badge&logo=discord&logoColor=white>)](https://discord.gg/JuVJBwXqv)</p>

<p style="text-align:center;">![Classic Era](<https://img.shields.io/badge/Classic Era | SoD-1.15.9-f39c12?style=flat-square&logo=battledotnet&logoColor=white>) ![TBC Anniversary](<https://img.shields.io/badge/TBC Anniversary-2.05.06-2ecc71?style=flat-square&logo=battledotnet&logoColor=white>) ![Titanforge](<https://img.shields.io/badge/WotLK Titanforge-3.80.02-3498db?style=flat-square&logo=battledotnet&logoColor=white>) ![WoW Forever](<https://img.shields.io/badge/WoW Forever-16.0.01 | 16.0.02-9b59b6?style=flat-square&logo=battledotnet&logoColor=white>) ![Retail](<https://img.shields.io/badge/Retail Live-12.01.07-e74c3c?style=flat-square&logo=battledotnet&logoColor=white>) ![wowlua_ls Clean](<https://img.shields.io/badge/Quality-0 Errors-success?style=flat-square&logo=checkmarx&logoColor=white>) ![Automated harness 82/82 (offline pins, not in-game verification)](<https://img.shields.io/badge/Verification-82/82 Automated Harness-brightgreen?style=flat-square&logo=githubactions&logoColor=white>)</p>

---

<div><h2>🏆 Approaching 1,000,000 Downloads &amp; Community Celebration</h2><p>**A monumental thank you to nearly 1,000,000 World of Warcraft players and guild leaders worldwide!** *Your passionate feedback, bug reports, and community support have powered TacoTip from a Classic tooltip tweak into the definitive cross-engine tooltip suite.* **<a href="https://discord.gg/JuVJBwXqv" target="_blank" rel="nofollow">Join our official Discord community</a>** to share your ideas, get instant support, and shape the next generation of features!</p></div>

---

**TacoTip** is the premier, all-in-one tooltip enhancement suite for World of Warcraft. Built with a unified dual-engine architecture, a single installation runs seamlessly across **every** World of Warcraft client family — from Classic Era and Season of Discovery to The Burning Crusade Anniversary, WotLK Titanforge, WoW Forever, and Retail Live:

💬 **<span style="color:#5865f2"><span style="text-decoration:underline">Official Discord Community</span></span>** — [https://discord.gg/JuVJBwXqv](https://discord.gg/JuVJBwXqv)

📦 **<span style="color:#f39c12"><span style="text-decoration:underline">CurseForge Page</span></span>** — [https://www.curseforge.com/wow/addons/tacotip-gearscore](https://www.curseforge.com/wow/addons/tacotip-gearscore)

🙏 **<span style="color:#b4e634"><span style="text-decoration:underline">Original TacoTip Credit</span></span>** — Based on **[TacoTip (GearScore & Talents & Item Level)](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)** by **kebabstorm**

🌟 **<span style="color:#b4e634"><span style="text-decoration:underline">Companion Addon (TacoTip Extras)</span></span>** — [TacoTip Extras on CurseForge](https://www.curseforge.com/wow/addons/tacotip-extras) _(Server leaderboard, guild rank browser & peer-to-peer gear sync)_

![TacoTip Extras](https://media.forgecdn.net/attachments/2065/485/2-png.png)

| Client Family | Supported Interface | Client Status | Architectural World |
| :--- | :--- | :--- | :--- |
| **<span style="color:#f39c12">Classic Era / Season of Discovery (SoD)</span>** | <code>11509</code> | <span style="color:#2ecc71">**Active**</span> | Classic Talent API (<code>GetTalentTabInfo</code>) |
| **<span style="color:#2ecc71">The Burning Crusade Classic Anniversary</span>** | <code>20506</code> | <span style="color:#2ecc71">**Active**</span> | Classic Talent API (<code>GetTalentTabInfo</code>) |
| **<span style="color:#3498db">WotLK Titanforge</span>** | <code>38002</code> | <span style="color:#2ecc71">**Active**</span> | Classic Talent API (<code>GetTalentTabInfo</code>) |
| **<span style="color:#9b59b6">WoW Forever (Camelot)</span>** | <code>16001, 16002</code> | <span style="color:#2ecc71">**Active**</span> | Mainline Trait API (<code>C_Traits</code> + <code>C_SpecializationInfo</code>) |
| **<span style="color:#e74c3c">Retail / Live (Midnight)</span>** | <code>120105, 120107</code> | <span style="color:#2ecc71">**Active**</span> | Mainline Family (<code>C_SpecializationInfo</code>) |

> **<span style="color:#e67e23">Interface tokens:</span>** both `TacoTip.toc` and `TacoTip_Extras.toc` declare all seven supported interfaces (`11509`, `20506`, `38002`, `16001`, `16002`, `120105`, `120107`). **<span style="color:#e67e23">Seamless 1:1 Migration:</span>** This universal release replaces all previous single-client TacoTip builds. Your configuration carries over automatically, and Classic Era / TBC GearScore numbers remain byte-identical.

---

## ⚡ <span style="color:#e67e23">Key Feature Matrix</span>

| Feature | Classic Era / TBC / Titanforge | WoW Forever (Camelot) | Retail Live |
| :--- | :--- | :--- | :--- |
| **Classic GearScore &amp; Average iLvl** | ✅ Fully Supported | ✅ Fully Supported | ✅ Fully Supported |
| **Personal Progression &amp; Gear Leveling** | ✅ Level 1-60+ &amp; Trophies | ✅ Level 1-60+ &amp; Trophies | ✅ Level 1-60+ &amp; Trophies |
| **Equipment Upgrade Chronicle** | ✅ 500-Item History | ✅ 500-Item History | ✅ 500-Item History |
| **Pawn Dual-Spec Pre-Calculation** | ✅ Instant Spec Switching | ✅ Instant Spec Switching | ✅ Instant Spec Switching |
| **Specialization &amp; Talents Breakdown** | ✅ <code>[p1/p2/p3]</code> Trees + Icons | ✅ Dual-Spec Trait Trees | ✅ Modern Spec &amp; Icon |
| **3D Character Model Portraits** | ✅ Fully Stabilized | ✅ Fully Stabilized | ✅ Fully Stabilized |
| **Smooth Unit Power &amp; Health Bars** | ✅ Smooth Fade-Out | ✅ Untainted Secret Values | ✅ AllowedWhenTainted |
| **Group Role-Priority Inspects** | ✅ Tank &gt; Healer &gt; DPS | ✅ Tank &gt; Healer &gt; DPS | ✅ Tank &gt; Healer &gt; DPS |
| **Dynamic Zone Tracking** | ✅ Native <code>C_Map</code> Readout | ✅ Native <code>C_Map</code> Readout | ✅ Native <code>C_Map</code> Readout |
| **Enterprise Dashboard (<code>/tt</code>)** | ✅ <code>1120×680</code> Slate &amp; Lime | ✅ <code>1120×680</code> Slate &amp; Lime | ✅ <code>1120×680</code> Slate &amp; Lime |
| **Shareable Settings Profiles (<code>!TT1!</code>)** | ✅ Checksummed Import/Export + Undo | ✅ Checksummed Import/Export + Undo | ✅ Checksummed Import/Export + Undo |
| **Directly Embedded Leaderboard** | ✅ KPI Strip, Class Filter, Sorts &amp; 12k+ Scroll | ✅ KPI Strip, Class Filter, Sorts &amp; 12k+ Scroll | ✅ KPI Strip, Class Filter, Sorts &amp; 12k+ Scroll |
| **1-Click Markdown Diagnostic Export** | ✅ <code>/tt report</code> | ✅ <code>/tt report</code> | ✅ <code>/tt report</code> |

---

## 🚀 <span style="color:#e67e23">Quick Slash Commands</span>

| Command | Action |
| :--- | :--- |
| <code>/tt</code> or <code>/tacotip</code> | Toggle the modern **1120×680 Enterprise Settings Dashboard** |
| <code>/tt raid</code> or <code>/tt audit</code> | Open the **Group &amp; Raid Readiness Audit** tab |
| <code>/tt guild</code> or <code>/tt g</code> | Open the **Online Guild Roster** tab |
| <code>/tt profile</code> or <code>/tt profiles</code> | Jump straight to the dashboard's **Shareable Profile String (<code>!TT1!</code>)** card (Export / Preview / Import / Undo) |
| <code>/tt report</code> or <code>/tt export</code> | Generate a 1-click **Markdown Diagnostic Report** ready to paste into Discord or GitHub |
| <code>/tt diag</code> | Print the real-time **Diagnostic Report to chat** (yardage, cache status, inspect queue depth) |
| <code>/tt diag ui</code> or <code>/tt diagui</code> | Open the dashboard's **Diagnostics tab** — the interactive panel (copy button, live refresh, trace toggle, log clear) |
| <code>/tt custom</code> | Show the draggable green anchor button to set custom tooltip position |
| <code>/tt minimap</code> or <code>/tt icon</code> | Toggle the **LibDBIcon minimap launcher button** |
| <code>/tt default</code> | Reset tooltip placement back to stock game default |
| <code>/tt help</code> | Display full in-game command reference |

---

## <span style="color:#a8ff28">What's New in v1.3.4</span>

_Current build status: offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 0 warnings in main TacoTip root `*.lua`); in-game verification pending on WoW Forever 1.60.2 PTR._

⚡ **<span style="color:#a8ff28">Stability, Nil-Safety &amp; Diagnostics Polish:</span>**
* **Safer Diagnostics &amp; Progression UI:** Fixed client-family self-check calls in `/tt diag`, guarded trophy hover-leave callbacks and `What's New` cards against missing data, and hardened item-quality border color fallbacks.
* **Hardened Inspect &amp; Talent Lookups:** Tightened nil and secret-value guards across cached unit/talent reads (`LibForeverInspector`, tooltips, dashboard, and Pawn) and legacy flat talent-point fallbacks so partial or restricted data never triggers Lua errors.
* **Companion TacoTip Extras v1.5.4:** ships alongside with matching stability and nil-safety hardening across caching, scoring, leaderboard filtering, and gear inspection.

### Included from v1.3.3

## <span style="color:#a8ff28">What's New in v1.3.3</span>

_Current build status: offline verification gates passed (`lua5.1` harness, `wowlua_ls` 0 warnings across main TacoTip + `LibForeverInspector`); in-game verification pending on WoW Forever 1.60.2 PTR._

⚡ **<span style="color:#a8ff28">WoW Forever 1.60.2 PTR Support & Town Load Optimizations (`TacoTip.toc`, `TacoTip_Extras.toc`, `LibForeverInspector.lua`, `main.lua`, `TacoTip_Extras/Core.lua`, `TacoTip_Extras/RankDB.lua`, `TacoTip_Extras/Scanner.lua`, `TacoTip_Extras/Cache.lua`, `TacoTip_Extras/Tooltips.lua`):</span>**
* **Forever PTR `16002` (`TacoTip.toc`, `TacoTip_Extras.toc`):** both TOCs now advertise `16002` alongside `16001`, so the add-ons load cleanly on the WoW Forever `1.60.2` PTR (the 1.60.2 API diff is only a predicate rename on `UnitFullName`/`UnitNameUnmodified`, unused here; retail PTR is unchanged at `120107`).
* **Faster town scanning & seeding (`LibForeverInspector.lua`, `TacoTip_Extras/Core.lua`):** the inspector starts its first proximity scan on `PLAYER_ENTERING_WORLD` instead of waiting for the 2 s scan ticker, and Extras warms restored cache entries at 4 per 0.15 s slice instead of 2.
* **Cheaper cache / retry / render paths (`TacoTip_Extras/RankDB.lua`, `Scanner.lua`, `Cache.lua`, `Tooltips.lua`, `main.lua`):** memoized the default realm key in RankDB, checked the 4 s `RetryUnavailableRemote` cooldown before inspector reads, called `GetTime` directly in `Cache.clock()` and read it once in `expireIfNeeded`, throttled the armed Extras `OnUpdate` poll to 0.2 s, and removed duplicate per-render `UnitIsPlayer` / `UnitClass` / hostile-color reads in `onTooltipSetUnit`. No timing constants, GearScore formula, wire format, or SavedVariables shapes changed.
* **Companion TacoTip Extras v1.5.3:** participates in the same `16002` TOC update and the Extras-side town optimizations above.

### Included from v1.3.2

## <span style="color:#a8ff28">What's New in v1.3.2</span>

_Current build status: offline verification gates passed (`lua5.1` harness, `wowlua_ls` 0 warnings across main TacoTip + `LibForeverInspector`); in-game verification pending._

⚡ **<span style="color:#a8ff28">WoW Forever 16001 / 1.60.2 PTR Hardening, Lua 5.1 Budget & UI/Sync Polish (`LibForeverInspector.lua`, `main.lua`, `dashboard.lua`, `progression.lua`, `diagnostics.lua`):</span>**
* **Lua 5.1 Budget & Inspect Engine (`LibForeverInspector.lua`, `gearscore.lua`, `pawn.lua`, `textures.lua`):** Reclaimed `LibForeverInspector` local-variable budget while restoring its Forever talent aliases and suppressor/`CanInspect` rationale comments, migrated `tryScanPlate` to `C_NamePlate.GetNamePlates()` with `IsForbidden()`/`isSecretValue` guards, fixed live `"mouseover"` preemption, and guarded synchronous `ContinueOnItemLoad` re-entrancy (keeping Forever/Camelot and Retail spec/talent paths strictly separate; bare achievement-point globals stay nil on Camelot, where Legacy Challenges/`C_Traits` currency replaces them).
* **Forever Two-Name, Tooltip & Diagnostics Hardening (`main.lua`, `diagnostics.lua`):** Added `TT.GetFullUnitName` gated on `RegionalUniqueNamesEnabled()`, guarded secret tooltip/power-bar/JSON-diagnostic paths, fixed `tooltip_delay >= 0.2s` starvation and wide-anchor restoration, and fixed `show_pvp_icon` guild mutation.
* **Dashboard, Progression & Packaging (`options.lua`, `dashboard.lua`, `progression.lua`, `profiles.lua`, `.gitattributes`):** Fixed 2H/Retail progression trophies, whitelisted `custom_pos` anchors in config sanitization, fixed Dashboard raid role inference, limited in-game `What's New` to the newest five releases, and export-ignored `tt.tga` and unused font assets.
* **Companion TacoTip Extras v1.5.2:** Eliminated the `6.67 Hz` cache-saturation seed spin, updated Forever `selfProfile` derived-stat reads, applied Titan's Grip `0.5` scaling across `Scoring.Evaluate`, fixed `RankSync` `G;` self-echo skipping via `senderGUID` (`1.60.2` PTR), hooked `InspectFrame:UnitChanged`, reduced `RankBrowser.CreateUI()` upvalues (`60/60 -> 41/60`), and fixed the `My Guild` crash.

### Included from v1.3.1

## <span style="color:#a8ff28">What's New in v1.3.1</span>

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector`); in-game verification pending._

⚡ **<span style="color:#a8ff28">Gear-on-Click Queries, Socket Capability Probe & Diagnostics Accuracy (`diagnostics.lua`, `Tests/harness`):</span>**
* **Socket capability probe (`diagnostics.lua`):** item stats are `C_Item.GetItemStats` on the mainline family (`Forever` and live) and a bare global only on older classic branches. The two spellings are now one capability, reported missing only when neither exists, so a client that HAS the API is never reported absent.
* **Unit resolution rate (`main.lua`, `diagnostics.lua`):** the row now reads resolved ÷ all callbacks instead of failed/renders. `unitRender` counts only callbacks that resolved a unit and a new `unitUnresolved` counts the rest (restricted identity included), so a healthy session reports `100.0% (N of N)` rather than `0.0% (0 of N)`, and nothing unresolved is counted as resolved.
* **Gear row count:** `TacoTipExtrasDB` now counts gear rows inside each realm bucket and names the realm count (`N gear rows across M realm(s)`) instead of reporting realm buckets as rows.
* **Companion TacoTip Extras v1.5.1:** Gear-on-click now actually asks peers: a new `G;` query (`RankSync.RequestGear`, throttled per guid, combat-skipped, never whispered) is sent when the gear panel opens with nothing cached, and inbound `D;` answers refresh the open panel. Secret item-load results no longer stall scans, and warm seeding no longer evicts live cache rows.

### Included from v1.3.0

## <span style="color:#a8ff28">What's New in v1.3.0</span>

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector`); in-game verification pending._

⚡ **<span style="color:#a8ff28">Deep-Audit Defect Fixes: Secret-Value Hazards, Dashboard Labels & Extras Hot-Path Cost (`pawn.lua`, `options.lua`, `dashboard.lua`):</span>**
* **Pawn secret guard (`pawn.lua`):** `TT_PAWN:GetScore` now tests secrecy before comparing `unitorguid == "player"` on the raw argument.
* **Dashboard family label (`options.lua`):** `getClientFamilyDisplayLabel()` now matches the inspector's real tokens (`classicEra`/`tbc`/`titanforge`), so TBC Anniversary and Titanforge headers no longer show the raw token.
* **Negative comma formatting (`dashboard.lua`):** `dashFmtComma` groups digits unsigned with the sign re-attached (`-123456` → `-123,456`).
* **Companion TacoTip Extras v1.5.0:** Cache eviction now skips pending in-flight entries first, `Cache.Count()` makes the warm-seed saturation guard live, the dead peak-GS RankDB fallback works, `Core`/`Scanner`/`Tooltips` secret-comparison fixes land, the `RankSync` wire handler is pcall-contained and counted, and the per-hover `Options.Refresh()` cost is removed.

### Included from v1.2.9

## <span style="color:#a8ff28">What's New in v1.2.9</span>

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector`); in-game verification pending._

⚡ **<span style="color:#a8ff28">WoW Forever Regional Name Gate, `firstName-realm` Progression Migration &amp; Extras CPU Fix (`dashboard.lua`, `progression.lua`):</span>**
* **Regional Name Gate (`dashboard.lua`):** `dashIsForeverRegionalNames()` strictly gates two-name handling on `RegionalUniqueNamesEnabled() == true` (returning `false` when `false`, absent, or errored).
* **Nonempty-Realm `firstName-realm` Migration (`progression.lua`):** `TT:GetPlayerProgression()` falls through to `firstName .. "-" .. realm` and bare `firstName` whenever no earlier candidate was accepted (including after a rejected full-name candidate), and enforces strict `charGUID` ownership (gear-snapshot matching allowed only when `charGUID == nil`).
* **Companion TacoTip Extras v1.4.9:** Eliminates 10%+ normal-gameplay CPU spikes and open-dashboard/leaderboard lag via 60-day-eligible `RankDB.GetEligibleRowCount()`, O(16) `RankBrowser` scrolling, `8.0s`/`20.0s` mega-realm live-refresh pacing, O(N) cold `RankDB.GetTopRecords`, non-unit `Tooltips` poll disarm, cached `Scanner` achievement stat names, `15s` combat-exit seed cooldown, and `RankSync` `syncSession.active` idle-refresh guarding.

### Included from v1.2.7

### What's New in v1.2.7

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector`); in-game verification pending._

⚡ **<span style="color:#a8ff28">WoW Forever Two-Name Identity, Inspect Pipeline Hardening, Per-Character Progression &amp; Dashboard Sidebar Fix (`dashboard.lua`, `progression.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`, `gearscore.lua`):</span>**
* **Dashboard Sidebar &amp; Per-Character Progression:** Fixed bottom utility tabs (`Diagnostics`, `Community`, `Reset Defaults`) overlapping `Guild`/`Leaderboard` when `TacoTip_Extras` is enabled; isolated Progression records per character with safe `Default-Character` / `name` / bare-`firstName` migration (only when `charGUID` or equipped gear proves ownership); added debounced/retried `TT:SchedulePlayerEquipmentEvaluation` with uncached-slot protection; and stopped `/tt` open from silencing upgrades once a baseline exists.
* **WoW Forever Two-Name (`firstName`, `surname`) Contract:** Gated strictly on `RegionalUniqueNamesEnabled() == true` (verified against `origin/forever` `Camelot/NameUtil.lua`), `progression.lua`, `LibForeverInspector.cacheUnitData`, `dashFormatMemberName`, and Raid Audit preserve full `"FirstName Surname"` names instead of treating `surname` as a realm or stripping it.
* **Inspect Pipeline &amp; Zero-Delay Hover Popups:** Deduplicated manual `InspectFrame_Show`/`InspectUnit` triggers (checking `InspectFrame` acceptance before stamping dedup) and in-flight `doInspectInternal` GUIDs; protected `lib.lastInspectGUID`/`inspectBufferHoldUntil` from late preempted background scans; skipped redundant talent/achievement reads on incomplete retries; reused scratch query tables and pre-allocated `RAID_TOKENS`/`PARTY_TOKENS`; gated `scanNearby` on `InspectFrame:IsShown()`; and bypassed the `0.25s` debounce on first GearScore completion (`lateRefreshPendingGS` / `becameComplete`).
* **Forever Secret-Value Safety &amp; Performance:** Guarded `rawget(owner, "unit")`, `readInspectGroupPoints` `info.rank`, `lib.lastInspectGUID`, `cacheUnitData` `uName`, and `gearscore.lua` unit/class checks; disarmed `TacoTipMouseAnchor` when `GameTooltip` is hidden; unified shared item-load throttling; removed a stray comment-line typo in `LibForeverInspector.lua`; and export-ignored `logo4.jpeg`. Companion **TacoTip Extras v1.4.8** ships alongside.

### Included from v1.2.6

## <span style="color:#a8ff28">What's New in v1.2.6</span>

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

🛡️ **<span style="color:#a8ff28">Online Guild Roster (`/tt guild`), Enterprise Raid Audit (`/tt raid`) &amp; Retry Pre-Warm Skip (`dashboard.lua`, `main.lua`, `options.lua`, `Libs/LibForeverInspector/LibForeverInspector.lua`):</span>**
* **Online-Only Guild Roster (`/tt guild`):** Added a lazy, online-only **Guild** tab that skips offline rows on 1,000-member rosters without mutating Blizzard's Guild UI settings, hydrates GearScore/iLvl/Peaks/Enhancements by `guid` across `LibForeverInspector`, `RankDB`, and `recentCache` (`.i`), supports WoW Forever regional names (`RegionalUniqueNamesEnabled`), `C_GuildInfo.GetMOTD()`, Right-Click Whisper, `Max Level` &amp; live search with clear button, permission-gated Officer Notes (`C_GuildInfo.CanViewOfficerNote`), live `GUILD_ROSTER_UPDATE`/`PLAYER_GUILD_UPDATE` refreshes, and 1-click Discord/Markdown export.
* **Enterprise Raid Audit (`/tt raid`):** Fixed the `avgIlvl` denominator (`ilvlCount` vs `scoredCount`), `isMe` self-detection in raids, and self Tier Set reads (`GetInventoryItemLink`); added Classic/Forever role inference (`dashInferRaidRole`), raid subgroup (`G1–G8`), `[PUG]` tags, native `C_Item.GetItemSetInfo` Tier Set piece counters (`2pc`/`4pc`), `Needs Audit` filter pill, `+Delta GS` enhancement gap, armor-type distribution (`Cloth`/`Leather`/`Mail`/`Plate`), Raid Utility/Buff coverage (`Fort`/`Int`/`MotW`/`Bless`/`Lust`/`Shout`/`HS`), Right-Click Whisper, live Pending/OOR inspect counts, and locale-independent out-of-combat Flask/Food consumable checks (`spellId` + `icon` + localized Well Fed).
* **Inspect Retry Item Pre-Warm Optimization:** `LibForeverInspector.cacheUnitData` skips already-cached items (`C_Item.IsItemDataCachedByID`) during incomplete retry pre-warming. Companion **TacoTip Extras v1.4.7** ships alongside.

### Included from v1.2.5

## <span style="color:#a8ff28">What's New in v1.2.5</span>

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

🎉 **<span style="color:#a8ff28">700,000+ Downloads Milestone, Group/Raid Readiness Audit, Guild Filter &amp; Peak Badges (`LibForeverInspector.lua`, `main.lua`, `dashboard.lua`, `options.lua`):</span>**
* **Group &amp; Raid Readiness Audit (`/tt raid`):** Added a new **Raid Audit** dashboard tab with 4 KPI cards (Roster Composition, Average GearScore, Average iLvl, Inspect &amp; Audit Readiness), role filter pills (`All`/`Tank`/`Healer`/`DPS`), sortable columns, `Inspect Missing`, `Copy Summary` (Discord/Markdown), and live `INVENTORY_READY`/`GROUP_ROSTER_UPDATE` refreshes.
* **Guild Leaderboard Filter &amp; All-Time Peak Badges:** Added a **Guild** filter pill and **Guild-Only P2P Sync** toggle to the embedded Leaderboard, plus **All-Time Peak** delta and **Realm Percentile** (`Realm: #X (Top Y%)`) badges in Progression.
* **0ms Hover Score Fallback &amp; Early Item Pre-Warming:** Hovering a previously seen player renders cached `RankDB` GearScore/iLvl immediately on Frame 1 while live inspect refreshes in the background, and incomplete `INSPECT_READY` retries pre-warm already-resolved item IDs immediately via `TacoTip_RequestItemDataThrottled`.
* **Raid/party scan preemption &amp; idle MouseAnchor disarm:** Active `mouseover` hovers preempt background `party*`/`raid*` pre-scans immediately (`isScanPendingPreemptable`), and `TT.SyncMouseAnchorUpdate` disarms `TacoTipMouseAnchor`'s `OnUpdate` whenever `anchor_mouse` is disabled.
* **Overlapped item pre-warming &amp; remaining-window debounce:** Complete `INVENTORY_READY` snapshots pre-warm uncached item IDs immediately via `TT:WarmGearItemDataPaced`, and `TT.schedulePendingUnitRefresh` waits only the remaining `REFRESH_WINDOW` (`max(0.05, REFRESH_WINDOW - elapsed)`) instead of restarting a full `0.25s` timer.
* **700,000+ Downloads:** Updated milestone celebration across `README.md`, `dashboard.lua`, and `options.lua`, alongside companion **TacoTip Extras v1.4.6** (`100,000`-player / `15,000`-gear capacity).

### Included from v1.2.4

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

✨ **<span style="color:#a8ff28">Balanced Wide Tooltip Bottom Spacing (`main.lua`):</span>**
* **Removed extra wide-style bottom gap:** Removed the legacy `4px` `wideBottomPad` reserve in `wide_style` now that `TT.ApplyWideContinuationAnchor` keeps appended rows anchored directly below the last visible header line across `Show()` and `OnShow`, matching Compact/Normal bottom margins cleanly.

### Included from v1.2.3

🚀 **<span style="color:#a8ff28">Crowded-City Network Burst &amp; Inspect Pacing Hardening (`LibForeverInspector.lua`, `main.lua`, `pawn.lua`, `dashboard.lua`):</span>**
* **Eliminated duplicate item-load bursts:** `GearScore`, `Pawn`, and companion `TacoTip Extras` now share a single 2.0s per-item warm ledger (`_G.TacoTip_RequestItemDataThrottled` / `TT.MarkGearItemsWarmed`), and `INVENTORY_READY` skips redundant `WarmGearItemData` sweeps when `show_gs_player` is enabled.
* **Crowded-city ambient inspect pacing & off-hover coalescing:** `LibForeverInspector` gives active `mouseover`/`target`/`focus` hovers a `0.8s` grace window (`HOVER_GRACE_WINDOW`), paces ambient `nameplate*` scans at `1.2s` on Forever/Retail (`BACKGROUND_INSPECT_DELAY`), adapts nameplate scan slices when `>25`/`>40` plates are visible, and `main.lua` coalesces rapid off-hover `TacoTip_GSCallback` bursts (`0.08s`).
* **Leaderboard tab & dashboard visual polish:** Renamed the `Extras` sidebar tab to **Leaderboard** (`Realm Leaderboard`), modernized the leaderboard search box to flat obsidian with lime focus glow, added KPI/hover polish, panel hairlines, a live footer engine status pill, visible-row diffing, and published `TacoTip_IsExtrasLeaderboardVisible` so Extras skips closed-dashboard refresh timers.
* **Inspect-frame &amp; cache fixes:** `TT:InitInspectFrame` now returns `true` at function exit (instead of inside `OnHide`) and clears only on `pcall` success, and `SaveRecentInspectEntry` tracks `recentCache` size in `O(1)` instead of scanning all 128 entries.

### Included from v1.2.2

✨ **<span style="color:#a8ff28">Clean Hover Height &amp; Hardened Refresh Debounce (`main.lua`):</span>**
* **Removed blank pending padding:** dropped the `pendingReserveRows` bottom-padding reserve added in `v1.2.1` so hovering a player no longer displays an empty gap inside the bottom tooltip border while inspect or item data is in flight.
* **Hardened coalesced late refreshes:** `TT.schedulePendingUnitRefresh` now reuses an already-armed `0.25s` burst timer for the same player (eliminating per-item timer reallocation and burst starvation), isolates timers by GUID, validates timer identity at fire time, and cancels/clears pending refresh state cleanly on tooltip fade-out, hide, or recycle.

### Included from v1.2.1

✨ **<span style="color:#a8ff28">Tooltip Smoothing (`main.lua`):</span>**
* **Coalesced late refreshes:** item-load and inspect completions landing in a burst render once after a short trailing pause instead of rebuilding the tooltip on every arrival; an isolated completion still renders immediately.
* **Companion update:** TacoTip Extras v1.4.4 ships alongside. See the Extras changelog.

## <span style="color:#a8ff28">What's New in v1.2.0</span>

_Current build status: offline verification gates passed (82/82 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

🎉 **<span style="color:#a8ff28">600,000+ Downloads &amp; Diagnostics Format v4 (`diagnostics.lua`):</span>**
* **Inspect contention is visible in `/tt diag`:** The inspect section now surfaces **hover preemptions of scan inspects** and **retry-displaced requeues** (both counted by `LibForeverInspector` but previously read by no report surface), and queue-overflow drops now raise a warning problem naming the 25-request cap. The diagnostics report format bumps to **v4** so older pasted reports are never parsed with new assumptions.
* **Leaner release package:** The vendored-but-unwired `Libs/RGX-Framework/` and source logo images are excluded from the release archive (`.gitattributes` export-ignore) and modelled as third-party library code for `wowlua_ls`, so the shipped addon stays lean while the framework is evaluated for a future integration.
* **Companion update:** TacoTip Extras v1.4.3 persists inspected players' gear rows locally and captures additional local-only dataset fields (`baseGs`, `inspSpecID`, talent points) — the `R;2` sync wire and leaderboard are unchanged. See the Extras changelog.

### Included from v1.1.9

_Current build status: offline verification gates passed (81/81 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

⚡ **<span style="color:#a8ff28">Two-Column Dashboard Toggle Grids &amp; Clearer Section Headers (`dashboard.lua`):</span>**
* **Toggle sections in two columns:** Unit Content, Character &amp; Inspect, and the toggle groups in General, Appearance &amp; Bars, Portrait &amp; Icons, Positioning, and Progression now pair switches side-by-side instead of stacking one full-width card per row — every tab is noticeably shorter to scan. Sliders, pickers, and color rows stay full-width where they have room to breathe.
* **Section headers you can spot while scrolling:** Every settings group now sits under a prominent lime section header, including the new **Theme Presets** header on Appearance &amp; Bars and **Mouse Cursor Anchoring** on Positioning.
* **Search understands the grid:** Dashboard search packs matching toggles two-per-row and restores exact positions when cleared. No settings were renamed or reset — your configuration carries over untouched.
* **Smoother motion:** Tab switches now crossfade, closing the dashboard (header X or `/tt`) animates out like the What's New dialog, and dragging a window mid-animation hands over cleanly instead of fighting the entrance tween.

### Included from v1.1.8

_Current build status: offline verification gates passed (81/81 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

⚡ **<span style="color:#a8ff28">Enterprise Obsidian &amp; Lime Neon Dashboard Overhaul (`dashboard.lua`, `options.lua`):</span>**
* **Unified Lime Neon Design System:** Upgraded `DASH_THEME` to a cohesive Obsidian Slate (`#151618` / `#1b1c1f`) + Electric Lime Neon (`#a8ff28`) palette with a 2px top header glow strip, active lime sidebar indicator bars, lime-accented section headers with hairline rules, and a new **Neon Lime** one-click tooltip preset.
* **Custom Progress-Bar Sliders with Inline Numeric Editing:** Replaced legacy Blizzard `OptionsSliderTemplate` controls with custom flat lime progress-bar sliders featuring filled `StatusBar` tracks, top sheen + handle cap, drag + wheel stepping (`Shift` for 5× step), clickable inline numeric `EditBox` input, lime modified-from-default indicator dots, and right-click reset to default.
* **Custom Thin Flat Scrollbars &amp; Animated Widgets:** Replaced `UIPanelScrollFrameTemplate` across dashboard tabs and diagnostics with a custom 6px flat scrollbar with lime hover/drag thumb; added `CreateAnimationGroup` smooth knob transitions on pill toggles; unified segmented choice rows into connected pill bars; and replaced `InputBoxTemplate` on the sidebar search with a flat lime-focus input.
* **Pinned Live Tooltip Preview &amp; Fine Offset Nudging:** Pinned the Live Tooltip Preview card above the scroll area on **Appearance &amp; Bars** so slider/color/font changes stay visible while scrolling, and added `Shift`-click `1px` fine-nudging on Character/Inspect offset rows.
* **First-Login What's New Popup &amp; `LibAnimate` Integration (`Libs/LibAnimate`, `dashboard.lua`, `main.lua`):** Hardened `LibAnimate` with nil-frame/alpha guards and wired smooth entrance/exit transitions into `/tt` and a new version-aware **What's New** dialog (`/tt changelog`) that opens automatically on first login after an update.

🛡️ **<span style="color:#a8ff28">UX, Bug Fixes &amp; Performance (`dashboard.lua`):</span>**
* **`Show Player GearScore` Extras Lease Indicator:** When **TacoTip Extras** is holding the player tooltip lease (`show_gs_player == false` with an active `TacoTipExtrasDB.tacoTipRecovery.entries.show_gs_player` journal), the **Show Player GearScore** row now displays a `[MANAGED BY EXTRAS]` status badge and explanatory description/tooltip instead of looking silently disabled.
* **Header GearScore Progress Bar Readability:** Elevated `_foreverLabels` onto an overlay layer with crisp drop shadows so the fill cursor no longer cuts across stage text.
* **Color Swatch Reset Fix &amp; Search Debounce:** Fixed `createFlatColorRow`'s **Reset** button (`refreshSwatch` forward-declaration bug) and added query deduplication + `0.06s` keystroke debouncing to `applySearch`.

### Included from v1.1.7

_Current build status: offline verification gates passed (81/81 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

🎉 **<span style="color:#b4e634">500,000+ Downloads Milestone &amp; Modular Standalone Dashboard (`dashboard.lua`, `options.lua`, `TacoTip.toc`):</span>**
* **Dedicated `dashboard.lua` Module:** Extracted the `/tt` standalone dashboard out of `options.lua` into its own TOC-loaded module (`dashboard.lua`), keeping `options.lua` clean and modular.
* **Expanded `1120×680` Full-Width Layout &amp; Readable Sidebar:** Widened the dashboard from `1000×600` to `1120×680` with a `178px` sidebar, larger `GameFontHighlight` (`158×30`) navigation buttons with an active gold accent bar, `864px` full-width content cards with clean scrollbar gutters across every tab, `12`-row embedded Leaderboard, and `8`-row Progression Chronicle.
* **Fixed Header GearScore Progress Bar:** Resolved the header progress bar layout/refresh race by giving the title container a fixed anchor width, increasing header height to `62px` (`16px` track), using pixel-snapped `SetColorTexture` fills, evaluating live player gear silently on open/refresh, and scheduling a 1-frame deferred post-show relayout.

📐 **<span style="color:#b4e634">Pixel-Perfect Scaling &amp; Display-Change Snapping (`main.lua`, `options.lua`, `dashboard.lua`):</span>**
* **Physical Pixel Grid Alignment (`TT:GetPixelSize`, `TT:SnapToPixel`, `TT:SnapTextureToPixelGrid`, `TT:SnapBackdropToPixelGrid`):** Snaps tooltip border `edgeSize`, `borderInset`, `bgInset`, 3:4 portrait dimensions (`unitStep*3 × unitStep*4`), portrait gap, mouse anchor coordinates, and dashboard flat-box borders to exact physical screen pixels with `SetSnapToPixelGrid(true)` and `SetTexelSnappingBias(0)`.
* **Live Scale &amp; Resolution Refresh:** Quantizes `tooltip_scale` and `tooltip_portrait_scale` slider values to 2 decimal places, immediately re-snaps backdrops and shown portraits inside `TT:ApplyTooltipScale()`, and hooks `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED` so changing UI scale or window resolution never leaves blurry or torn edges.

### Included from v1.1.6

_Current build status: offline verification gates passed (81/81 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

🎨 **<span style="color:#b4e634">Unified Tooltip Backdrop, Single Border &amp; Adjustable Inset (`main.lua`, `options.lua`, `diagnostics.lua`):</span>**
* **Single Clean Border (No Double Border):** Replaced the `isBorderOnly` NineSlice overlay with a full `BackdropTemplate` frame (`isCustom = true`, `isBorderOnly = false`) layered cleanly behind tooltip text (`frameLevel = max(0, parentLevel - 1)`), while suppressing Blizzard's native `NineSlice` via `SetAlpha(0)` (and restoring `SetAlpha(1)` on Forever loot-window tooltips so they remain 100% native).
* **Working Custom Backdrops, Colors &amp; Independent Alphas:** Custom backdrop textures (including the 7 bundled `Media/Background/*.tga` textures now verified and shipped in release archives), base/class-colored background tints, and both **Border Opacity** and **Background Opacity** sliders now render cleanly across unit, item, and non-unit tooltips without triggering unnecessary `SetBackdrop` re-tiles.
* **Adjustable Border / Backdrop Inset (`-16` to `+16 px`) &amp; Borderless Mode:** Added `tooltip_border_inset` sliders in both `/tt` → **Appearance &amp; Bars** and Blizzard Options so you can shift borders outward or inward relative to tooltip text, plus a **None (Borderless)** border option and **Background Fill Mode** (`Stretch` vs `16px`/`32px`/`64px`/`128px` tiling).
* **Live Interactive Preview &amp; One-Click Theme Presets (`/tt` → Appearance &amp; Bars):** Added a live rendered tooltip preview card (updating borders, custom backdrops, inset, fill mode, colors, alphas, fonts, and health/power bars in real time) alongside 5 one-click theme presets (**Classic**, **Minimal**, **Glass**, **Storm Gold**, **Class Glow**) and a dedicated **Reset** button.
* **Instant Live Preview &amp; Swatch Reset:** Fixed `onSettingChanged()` cache invalidation ordering, dependency state sync on border changes, color-row Reset swatch refresh, and `TT.RefreshShownTooltipAppearance()`.

### Included from v1.1.5

🛡️ **<span style="color:#b4e634">WoW Forever Secret-Geometry &amp; 3D Portrait Stabilization (`main.lua`):</span>** Guarded TacoTip's NineSlice border overlay (`TT.SafeBackdropSetupTextureCoordinates`) and `anchorTooltipPortrait` `GetRight()` reads against secret dimensions inherited from tooltips displaying secret content (combat, encounters, and restricted battleground/instance maps). Stabilized 3D portraits on first hover and fast unit switches by disabling `SetUnit` blend animations (`SetUnit(unit, false)`), enabling `SetKeepModelOnHide(true)`, refreshing the model camera in `OnModelLoaded`, and forwarding restricted-unit identity on deferred `OnShow` loads.

⚡ **<span style="color:#b4e634">Snappier City Inspect Queue, Hover Preemption &amp; Faster Backoff Recovery (<code>LibForeverInspector</code>, <code>main.lua</code>):</span>** Active `mouseover` hovers now immediately preempt in-flight background `nameplate*` scan inspects instead of waiting up to `1.2 s`–`3.0 s` behind a background scan, while shortening retry/backoff ladders (`CACHE_RETRY_DELAYS` `0.10–0.90 s`, `CACHE_FAILED_BACKOFFS` `0.5s → 1.0s → 2.0s`, dedicated `INSPECT_TIMEOUT_BACKOFFS` `0.75s → 1.5s → 2.5s`, and GearScore item-load retries `0.25s → 1.0s`) for near-instant tooltips in crowded capitals.

🎨 **<span style="color:#b4e634">5 Bundled Custom Tooltip Borders (<code>Media/Borders/*.tga</code>, <code>textures.lua</code>):</span>** Added five custom `256x32` WoW backdrop borders selectable directly in `/tt` → **Appearance &amp; Bars** → **Border Texture**: **TacoTip - Storm Bar** (`StormBar.tga`), **TacoTip - Nameplate Aggro** (`NameplateAggro.tga`), **TacoTip - Nameplate Cast** (`NameplateCast.tga`), **TacoTip - Nameplate Selected** (`NameplateSelected.tga`), and **TacoTip - Nameplate Targeted** (`NameplateTargeted.tga`).

---

* **Item tooltips too.** The post-call payload can itself be a secret table, and indexing one raises — so `issecretvalue` is the wrong test for it. Every `data.<field>` read (item hyperlink/guid, unit guid) is now gated on the documented `canaccesstable`, which answers exactly "may this function index this table?". A payload that cannot be read draws no row instead of erroring.
* **Verify it yourself, solo, with no group and no instance** — the client can force the restrictions anywhere:

    ```
    /console addonEncounterRestrictionsForced 1
    /console addonCombatRestrictionsForced 1
    ```

    Hover players in a city and watch for errors; set them back to `0` afterwards (they do not persist across a restart).

🌐 **<span style="color:#b4e634">Universal Engine Integrity:</span>** Complete zero-regression parity across Classic Era (`11509`), TBC Anniversary (`20506`), WotLK Titanforge (`38002`), WoW Forever (`16001`), and Retail (`120105`, `120107`).

---

## ⌨️ <span style="color:#e67e23">Slash Commands</span>

Configure TacoTip quickly from your chat bar using `/tt`, `/tacotip`, `/tip`, or `/gearscore`:

| Command | Action |
| :--- | :--- |
| **<span style="color:#59f0dc">/tt</span>** or **<span style="color:#59f0dc">/tacotip</span>** | Opens the modern standalone dark-mode dashboard (with real-time search, pill toggles, and live presets). |
| **<span style="color:#59f0dc">/tt profile</span>** or **<span style="color:#59f0dc">/tt profiles</span>** | Opens the General tab's **Shareable Profile String (<code>!TT1!</code>)** card for export, preview, import, and undo. |
| **<span style="color:#59f0dc">/tt discord</span>** or **<span style="color:#59f0dc">/tt community</span>** | Opens the Community hub with our direct Discord invite link. |
| **<span style="color:#59f0dc">/tt custom</span>** | Shows the draggable visual mover to place your tooltips anywhere on screen. |
| **<span style="color:#59f0dc">/tt save</span>** | Saves the current position of the tooltip mover. |
| **<span style="color:#59f0dc">/tt default</span>** | Disables custom positioning and restores Blizzard's default tooltip anchor. |
| **<span style="color:#59f0dc">/tt anchor &lt;point&gt;</span>** | Sets custom anchor point (<code>topleft</code>, <code>topright</code>, <code>bottomleft</code>, <code>bottomright</code>). |
| **<span style="color:#59f0dc">/tt reset</span>** | Restores all configuration settings to their factory defaults. |
| **<span style="color:#59f0dc">/tt diag</span>** | Prints the live diagnostic telemetry to chat: target range, inspect flags, queue depth, and addon health. |
| **<span style="color:#59f0dc">/tt diag ui</span>** | Opens the dashboard's interactive Diagnostics tab (copy button, live refresh, error/warning trace toggle). |

---

## ⚙️ <span style="color:#e67e23">Configuration Guide</span>

Access settings at any time by pressing **Esc → Options → AddOns → TacoTip** or by typing `/tt`.

* **<span style="color:#59f0dc">Root Page (TacoTip):</span>**
  * **Quick Actions:** Open the visual tooltip mover or restore factory settings.
  * **Language Selector:** Override the addon language to any of the 11 supported locales.
  * **Combat Suppression:** Automatically hides heavy inspection overlays while engaged in combat.
  * **Status Summary:** Live overview of your current tooltip anchor mode, active language, and overlay states.
* **<span style="color:#59f0dc">Tooltips Page (/tt → Tooltips):</span>**
  * **Scaling & Presets:** Global tooltip scale (50%–200%), Portrait scale (50%–200%), style presets, font selection, and max width limiter.
  * **Player & Unit Content:** Toggle player titles, guild names, guild ranks, realm, talents, targets, role icons, and faction/PvP badges.
  * **Character Portrait:** Enable 3D or 2D portraits, adjust portrait zoom, and flip portrait docking side.
  * **Bars & Visual Styling:** Health and power bars, class-colored borders, custom background tints, border thickness, and SharedMedia textures.
* **<span style="color:#59f0dc">Positioning Page (/tt → Positioning):</span>**
  * Fine-tune exact X/Y coordinate sliders for tooltips and character frame overlays.
  * Enable or disable mouse cursor anchoring for world units and action spells.
* **<span style="color:#59f0dc">Character &amp; Inspect Page (/tt → Character / Inspect):</span>**
  * Toggle GearScore and average item level text badges on your character paperdoll and inspection window.
  * Unlock info positions to drag overlays to custom locations on character frames.

---

## ❓ <span style="color:#e67e23">Frequently Asked Questions (FAQ)</span>

**<span style="color:#59f0dc">Q: Why doesn't a player's GearScore show immediately when I hover them?</span>** **A:** World of Warcraft limits gear inspection to players within inspect range (approx. 20–30 yards depending on client version). When a player is in range, TacoTip queries their equipment and caches the result for 5 minutes. If a player is out of range, TacoTip smoothly falls back to showing their name, guild, and level without lagging your game.

**<span style="color:#59f0dc">Q: How do I change the size of my tooltips?</span>** **A:** Open settings (`/tt`), click **Tooltips** on the left menu, and use the **Global tooltip scale** slider at the top of the page. You can adjust the scale anywhere from 50% to 200%.

**<span style="color:#59f0dc">Q: Can I move where tooltips appear?</span>** **A:** Yes! Type `/tt custom` in chat. A green anchor button will appear on your screen. Drag it to your desired location and click **Save**. To reset back to default placement, type `/tt default`.

**<span style="color:#59f0dc">Q: Something seems off with an inspection. How can I check what is happening?</span>** **A:** Target or hover the unit and type `/tt diag`. TacoTip prints real-time yardage, inspect capability flags (`CanInspect`, `CheckInteractDistance`), cache status, inspect queue depth, and any recent error history to chat. Add `ui` (`/tt diag ui`) to read the same telemetry in the dashboard's interactive Diagnostics tab.

---

## 🩺 <span style="color:#e67e23">Troubleshooting &amp; Diagnostics</span>

If something looks inert or an inspection fails to appear, run this command first:

```
/tacotip diag
```

It prints TacoTip's comprehensive live telemetry to the chat frame (use `/tt diag ui` for the interactive Diagnostics tab):

* **Active Unit Context:** Real-time inspect flags (`CanInspect`, `CheckInteractDistance`), live yardage, cache status, and in-flight queue state for your target or mouseover unit.
* **Error History Ring Buffer:** Records the last 15 caught errors across all subsystems with relative timestamps.
* **Inspect Engine Health:** Displays queue depth, pending duration, cache size, timeouts, and recent refusal reasons.
* **Load Status:** Verifies that all modules loaded cleanly without raising Lua errors.

***

## 🌍 <span style="color:#e67e23">Localization</span>

TacoTip ships with localized translations for all 11 official World of Warcraft languages:

* **English** (`enUS` / `enGB`)
* **German** (`deDE`)
* **Spanish** (`esES` & `esMX`)
* **French** (`frFR`)
* **Italian** (`itIT`)
* **Korean** (`koKR`)
* **Brazilian Portuguese** (`ptBR`)
* **Russian** (`ruRU`)
* **Simplified Chinese** (`zhCN`)
* **Traditional Chinese** (`zhTW`)

---

## 📜 <span style="color:#e67e23">Credits &amp; License</span>

TacoTip is distributed under the **MIT License**. The full text ships in [LICENSE](LICENSE).

### Upstream & Original Author Credit

TacoTip is based on and derived from the original **[TacoTip (GearScore & Talents & Item Level)](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)** by **kebabstorm** (`anzz1`). Full credit goes to **kebabstorm** for the original addon architecture, GearScore module (`gearscore.lua`, originally based on `GearScoreLite` by Mirrikat45 & others), Pawn integration (`pawn.lua`), `LibDetours-1.0`, and `LibClassicInspector` (from which `LibForeverInspector` is derived).

* **Original TacoTip Project:** [https://www.curseforge.com/wow/addons/tacotip-gearscore-talents](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents) (**kebabstorm**)
* **Current Author & Cross-Engine Maintainer:** **AcidBomb (Pilsung)**

Bundled third-party libraries under `Libs/` keep their **own** licenses and are **not** covered by TacoTip's MIT terms:

| Library | License | Author |
| :--- | :--- | :--- |
| <code>LibStub</code> | Public Domain | Kaelten, Cladhaire, ckknight, Mikk, Ammo, Nevcairiel, joshborke |
| <code>CallbackHandler-1.0</code> | MIT | Icedragon and contributors |
| <code>LibDetours-1.0</code> | MIT | kebabstorm |
| <code>LibDataBroker-1.1</code> | Public Domain | Tekkub and contributors |
| <code>LibDBIcon-1.0</code> | Public Domain | Rabbit, funkehdude and contributors |
| <code>LibForeverInspector</code> | MIT | Derived from <code>LibClassicInspector</code> by kebabstorm; extended by AcidBomb |

The three bundled fonts under `Media/Fonts/` keep their **own** licenses, shipped beside each file: **Noto Sans** (SIL OFL 1.1), **NanumGothic** (SIL OFL 1.1) and **WenQuanYi Micro Hei** (Apache 2.0). They are used for player names and guild names in another script, never as a replacement for the client's own UI face.

Full attribution and license notices are available in [THIRD\_PARTY\_NOTICES.md](THIRD_PARTY_NOTICES.md). GearScore calculation behavior derives from GearScoreLite (Mirrikat45 & others) and GearScoreTBCClassic; see [THIRD\_PARTY\_NOTICES.md](THIRD_PARTY_NOTICES.md) and [LICENSE](LICENSE).

![dashboard](https://media.forgecdn.net/attachments/2285/630/dashboard-png.png)

<!--
release-metadata (verified by Tools/verify_release.sh --worktree)
version: 1.3.4
linter: wowlua_ls check . — 0 errors, 25 warnings (0 in main TacoTip root *.lua; 19 public LibStub APIs/aliases in LibForeverInspector.lua; 6 unused-function warnings in TacoTip_Extras runtime files)
-->
