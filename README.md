<h1 style="text-align:center;">⚡ <span style="color:#F1C40F;">**__TacoTip__**</span> ⚡</h1>

<p style="text-align:center;">![tbc-ss1](https://media.forgecdn.net/attachments/2178/795/1-png.png) ![language](https://media.forgecdn.net/attachments/2285/633/language-support-png.png)</p>

<p style="text-align:center;">[![Downloads](<https://img.shields.io/badge/Downloads-1M+!-brightgreen?style=for-the-badge&logo=curseforge&logoColor=white>)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![Version](https://img.shields.io/badge/Release-v1.4.3-brightgreen?style=for-the-badge&logo=worldofwarcraft&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](LICENSE) [![Discord](<https://img.shields.io/badge/Discord-Join Community-5865F2?style=for-the-badge&logo=discord&logoColor=white>)](https://discord.gg/JuVJBwXqv)</p>

<p style="text-align:center;">![Classic Era](<https://img.shields.io/badge/Classic Era | SoD-1.15.9-f39c12?style=flat-square&logo=battledotnet&logoColor=white>) ![TBC Anniversary](<https://img.shields.io/badge/TBC Anniversary-2.05.06-2ecc71?style=flat-square&logo=battledotnet&logoColor=white>) ![Titanforge](<https://img.shields.io/badge/WotLK Titanforge-3.80.02-3498db?style=flat-square&logo=battledotnet&logoColor=white>) ![WoW Forever](<https://img.shields.io/badge/WoW Forever-16.0.01 | 16.0.02-9b59b6?style=flat-square&logo=battledotnet&logoColor=white>) ![Retail](<https://img.shields.io/badge/Retail Live-12.01.07-e74c3c?style=flat-square&logo=battledotnet&logoColor=white>) ![wowlua_ls Clean](<https://img.shields.io/badge/Quality-0 Errors-success?style=flat-square&logo=checkmarx&logoColor=white>) ![Automated harness 82/82 (offline pins, not in-game verification)](<https://img.shields.io/badge/Verification-82/82 Automated Harness-brightgreen?style=flat-square&logo=githubactions&logoColor=white>)</p>

---

<div><h2>🏆 1,000,000+ Downloads &amp; Community Celebration</h2><p>**A monumental thank you to over 1,000,000 World of Warcraft players and guild leaders worldwide!** *Your passionate feedback, bug reports, and community support have powered TacoTip from a Classic tooltip tweak into the definitive cross-engine tooltip suite.* **<a href="https://discord.gg/JuVJBwXqv" target="_blank" rel="nofollow">Join our official Discord community</a>** to share your ideas, get instant support, and shape the next generation of features!</p></div>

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

## 📥 <span style="color:#e67e23">Getting Started</span>

**Install (1 minute):**

1. Download TacoTip from [CurseForge](https://www.curseforge.com/wow/addons/tacotip-gearscore).
2. Extract it so the folder is `Interface/AddOns/TacoTip/` and contains `TacoTip.toc` (the add-on will not load if the folder name does not match the TOC).
3. In-game, enable it on the character-select **AddOns** screen, then log in. TacoTip prints a short welcome line; open settings any time with `/tt` or **Esc → Options → AddOns → TacoTip**.

**Your first 2 minutes:**

* Hover any player within inspect range (~20–30 yards, client-dependent) — GearScore, average item level, talents, guild, and portrait appear on the tooltip.
* Press **`/tt`** to open the dashboard: search-based settings, the **Raid Audit** (`/tt raid`), **Guild Roster** (`/tt guild`), diagnostics, and your **Progression** chronicle.
* Move the tooltip with **`/tt custom`** (drag the mover, click **Save**) and undo it with **`/tt default`**.
* Share your look with **`/tt profile`** — export a `!TT1!` string, preview someone else's before applying, import with one click, **Undo** if you change your mind.

**Companion (optional):** [TacoTip Extras](https://www.curseforge.com/wow/addons/tacotip-extras) adds enhancement scoring (Potential GS / Delta / Completion), the realm leaderboard (`/ex ranks`), and peer-to-peer sync. Install it beside TacoTip in `Interface/AddOns/TacoTip_Extras/` — see its README for setup and its privacy section below.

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
| <code>/tt anchor &lt;point&gt;</code> | Set custom-position anchor (`topleft` / `topright` / `bottomleft` / `bottomright` / `center`) |
| <code>/tt changelog</code> | Show the in-game **What's New** release notes |
| <code>/tt save</code> | Save the current mover position (same as clicking **Save** on the mover) |
| <code>/tt help</code> | Display full in-game command reference |

---

## <span style="color:#a8ff28">What's New in v1.4.3</span>

⚡ **<span style="color:#a8ff28">Inspect Pipeline Hardening, `syncdb.lua` Optimization &amp; Cross-Client PTR Reliability:</span>**

* **Inspect Pipeline &amp; Retail Specialization Fixes (`LibForeverInspector.lua`):** Eliminated cross-unit inspect buffer contamination (`INSPECT_READY` unconditionally updates `lastInspectGUID`, `ClearInspectPlayer` hook clears stale buffers, manual `InspectFrame_Show` / `PlayerSpellsFrame:IsInspecting()` isolation, 120s `inspectOutOfRange` TTL, shirt slot 4 excluded from `stagedCount`, cached `"player"` `ItemMixin`, reused talent-icon query table), fixed Retail `GetSpecialization()` index handling, and added `isSecretValue` guards on modern inspect/item APIs.
* **Tooltip, Secret &amp; Layout Guards (`main.lua`, `gearscore.lua`, `pawn.lua`, `diagnostics.lua`):** Added `TT.safeIsUnitTooltip` + `TT.canSafelyRefreshTooltip` (`infoList`, `pairs(getterArgs)`, `GetLoot*`/`GetUnitAura*` blocking), `safeCall` wrappers on `TooltipDataProcessor` and `GameTooltip_SetDefaultAnchor`, `C_Secrets.CanCompareUnitTokens` in `TT.safeUnitIsUnit`, `TT.setGearScoreMemo` secret-nil guard, `guardBlizzardInspectGuildFrame` on Retail + Forever, `PLAYER_SPECIALIZATION_CHANGED` tracking, and zero-closure `applyLineFont`/`isForeverLootTooltip`.
* **SyncDB Optimization &amp; Protocol Parity (`syncdb.lua`, `dashboard.lua`):** Reduced `syncdb.lua` to `167/200` Lua 5.1 local slots, fixed `LE_PARTY_CATEGORY_INSTANCE` `INSTANCE_CHAT` routing, replaced `ChannelListMixin` mutation with a taint-safe `ChannelFrame.ChannelList:Update` post-hook, added `StoreGear` partial slot merging, `O(1)` `removeSyncName` eviction, `channel.topCache`, `isFutureSchema` yield, and `isOwnSender` `senderGUID` fast-false.
* **Companion Addon:** Pairs with **TacoTip Extras v1.6.1** (future-schema guards, 3-tier `Cache` eviction, `RankSync` `LE_PARTY_CATEGORY_INSTANCE` &amp; `ChannelFrame.ChannelList:Update` parity, `Scanner`/`Tooltips`/`Frames` hardening, and in-place `RankBrowser` 100k-player optimizations).

## <span style="color:#a8ff28">What's New in v1.4.2</span>

_Historical build status at its release (2026-12-30): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 98.4% workspace type coverage across 79 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.4.3 above._

⚡ **<span style="color:#a8ff28">SyncDB Gear Persistence &amp; `G;`/`D;` Sync, Updated `wowlua_ls` Clean Sweep &amp; Cross-Client PTR Hardening:</span>**

* **Core SyncDB Gear Persistence, Arena Gating &amp; `G;`/`D;` Peer Sync (`syncdb.lua`):** `TT.SyncDB` now stores up to `2,500` player gear snapshots per realm (`7`-day retention, chunk-packed into `gearPacked` on logout with downgrade-safe unknown-version preservation), gates `arena` persistence off on WoW Forever and Classic Era (`SyncDB.ClientHasArena()`, keeping `R;2` wire compatibility), answers and sends `G;`/`D;` gear chunks (`<= 240` bytes), drains saved gear into `TacoTip_Extras` on handoff, and provides full zero-sink telemetry (`SyncDB.GetDiagnostics()`) surfaced in `/tt diag` (`diagnostics.lua`: `syncDB transport`, `ranks`, `gear`, `persistence`, `errors`).
* **Dashboard Guild Roster Extras Leaderboard Fallback (`dashboard.lua`):** When Guild sync has not yet populated a score for an online guild member, `/tt guild` now hydrates GearScore/iLvl/Peak/Enhancements from **TacoTip Extras** (`RankDB.FindRecordByName`) before falling back to `TT.SyncDB.FindRecordByName`.
* **Updated `wowlua_ls` Zero-Error Sweep:** Resolved all `79` errors and `5` warnings surfaced by the updated `wowlua_ls` analyzer across `options.lua`, `dashboard.lua`, and `TacoTip_Extras` with zero diagnostic suppressions.
* **Cross-Client &amp; Retail `12.2.0` PTR Hardening (`main.lua`):** Guarded `ClearPadding`, `SetPadding`, and `SetMinimumWidth` with `TT.CanMutateTooltipLayout` (`IsForbidden` / `IsProtected` + `InCombatLockdown` + `pcall`).
* **Companion Addon:** Pairs with **TacoTip Extras v1.6.0** (secret-safe `RefreshData()` guards in `Tooltips.lua`, UTF-8 boundary truncation in `RankDB.lua`, `senderGUID` threading in `RankSync.lua`, and zero-warning `wowlua_ls` cleanup).

## <span style="color:#a8ff28">What's New in v1.4.1</span>

_Historical build status at its release (2026-12-30): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 98.6% workspace type coverage across 72 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.4.2 above._

⚡ **<span style="color:#a8ff28">Core 10k `syncdb.lua` (`R;2` Sync + Extras Handoff), Packed Diagnostics &amp; Companion Extras v1.5.9:</span>**

* **Core 10,000-Player `syncdb.lua` &amp; `R;2` Peer Sync:** Added `syncdb.lua` (`TT.SyncDB`) storing up to `10,000` players per realm (`7`-day retention, chunk-packed on logout), broadcasting `R;2` scores over Guild/Group/`ttgssync` across all five client families with hear-and-suppress anti-flooding, hydrating Frame-1 tooltips &amp; Guild roster, and automatically draining into &amp; yielding to `TacoTip_Extras` when loaded.
* **Packed `TacoTipExtrasDB` &amp; `syncDB` Diagnostics Support (`diagnostics.lua`):** `/tt diag` now counts both plain (`ranks`/`gear`) and chunk-packed (`ranksPacked`/`gearPacked`) SavedVariables tables and reports `syncDB` status.
* **Companion Addon:** Pairs with **TacoTip Extras v1.5.9** (adds chunk-packed SavedVariables persistence eliminating Lua 5.1 `constant table overflow` errors on 65k–100k+ player realms, pre-logout 30-day pruning, retired unused fields, and `RankDB` hot-path optimizations).
* **PR Review Fixes — Live-First Scores &amp; SyncDB Preservation:** The Dashboard now prefers a live GearScore calculation over stored companion/SyncDB scores when complete inspect items are available (`dashHydrateGuidScore`, `dashboard.lua`); SyncDB truncates guild/text fields at complete UTF-8 boundaries, rechecks the response interval when a delayed query reply fires, and preserves an unrecognized `ranksPacked` payload across packing and the companion handoff.

## <span style="color:#a8ff28">What's New in v1.4.0</span>

_Historical build status at its release (2026-12-29): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 98.8% workspace type coverage across 70 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.4.1 above._

⚡ **<span style="color:#a8ff28">Forever Unit-Identity Secret Guards, Hover Trace Hardening &amp; Quiet Alert Migration:</span>**

* **Forever/Retail `RefreshData` Unit-Identity &amp; `tooltipData` Secret Guards:** `refreshUnitTooltip` (`main.lua`) now checks `C_Secrets.ShouldUnitIdentityBeSecret` on the unit token / `"GetUnit"` arg and validates `primaryInfo.tooltipData` (`guid` and `lines[i].unitToken`) via `canaccesstable` and `issecretvalue`, preventing `GameTooltip_UnitColor` → `UnitPlayerControlled` secret-argument taint errors on restricted maps/units.
* **Hardened Hover Sample Owner Lookup:** `TT:SampleUnresolvedUnit` (`main.lua`) now wraps `owner:GetName()` with `pcall` and `isSecretValue`, preventing `Blizzard_SpellBookItem:GetName()` nil-index errors during tooltip diagnostics.
* **One-Time Upgrade Migration for Quiet Progression Defaults:** Existing installs upgrading from pre-`1.4.0` SavedVariables now disable `progression_chat` and `progression_sound` once on upgrade (`progression_quiet_migrated`), while preserving any future user opt-in from Dashboard or Options.
* **Tooltip Strata Setting &amp; Topmost Action-Bar Fix:** Added a **Tooltip Strata** selector (`tooltip_strata`, defaulting to `"TOOLTIP"` at frame level `999`) in Dashboard **Positioning** and Blizzard **Settings** (`options.lua`), wired via `TT:ApplyTooltipStrata` (`main.lua`) with combat-protected, forbidden-frame, and Forever loot-tooltip guards so tooltips stay in front of action bars raised to `TOOLTIP` strata when dragging spells.
* **Embedded Dashboard Changelog Tab (No Login Popup):** Replaced the automatic What's New login/update popup with a dedicated **Changelog** tab at the bottom of the Dashboard sidebar (`/tt changelog` and the Dashboard footer button).
* **Companion Addon:** Pairs with **TacoTip Extras v1.5.8** (unchanged in this release).

## <span style="color:#a8ff28">What's New in v1.3.9</span>

_Historical build status at its release (2026-12-28): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 98.8% workspace type coverage across 70 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.4.0 above._

⚡ **<span style="color:#a8ff28">Non-Latin Frame Fonts, Dashboard Home Sound Toggle &amp; What's New Button:</span>**

* **Non-Latin Character &amp; Inspect Frame Fonts (`koKR`, `ruRU`, `zhCN`, `zhTW`):** Updated all eight `CHARACTER_FRAME_*_FONT` and `INSPECT_FRAME_*_FONT` entries to use TacoTip's bundled `Media/Fonts/` directly (`NanumGothic-Regular.ttf` in `Locale/koKR.lua`, `NotoSans-Regular.ttf` in `Locale/ruRU.lua`, `WenQuanYiMicroHei.ttf` in `Locale/zhCN.lua` and `Locale/zhTW.lua`) so non-Latin labels never render as missing-glyph squares.
* **Dashboard Home Sound &amp; What's New Controls:** Added an **Addon Sound Effects** toggle on the Dashboard **General** home page (synced with Progression fanfare) alongside **Show What's New on Updates**, and added a **Disable What's New** / **Enable What's New** button directly in the What's New popup footer.
* **Gear Level-Up High-Water Tracking &amp; Quiet Default Alerts:** Progression level-up announcements and fanfare now track your character's all-time `peakLevel` so temporary gear swaps (such as mount/Carrot sets) never re-trigger `LEVEL UP!` spam, and both chat progression alerts (`progression_chat`) and sound fanfare (`progression_sound`) are now off by default.
* **Forever/Retail Aura-Tooltip `RefreshData` Secret Guard:** `refreshUnitTooltip` and item-load `RefreshData` callbacks now validate `GetPrimaryTooltipInfo()`, `getterName`, and `getterArgs` with `canaccesstable`/`issecretvalue` before refreshing, preventing `GetUnitAuraByAuraInstanceID` combat taint errors.
* **Companion Addon:** Pairs with **TacoTip Extras v1.5.8** (unchanged in this release).

## <span style="color:#a8ff28">What's New in v1.3.8</span>

_Historical build status at its release (2026-12-28): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 98.9% workspace type coverage across 70 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.3.9 above._

⚡ **<span style="color:#a8ff28">98.9% Static Type Coverage &amp; Companion Extras v1.5.8 Gear Inspector + Sync Upgrade:</span>**

* **98.9% Static Type Coverage (`wowlua_ls` &amp; Lua Diagnostics):** Knocked out `unknown-*`, `inject-field`, `incomplete-signature-doc`, and false-`nil` hints across core TacoTip and `LibForeverInspector` (`98.3% → 98.9%`, `70` classes, `2,354/2,909` annotated functions, `0` errors, `0` non-`unused-function` warnings) while preserving all cross-client guards across Classic Era, TBC Anniversary, Titanforge, WoW Forever, and Retail.
* **Companion Update — TacoTip Extras v1.5.8:** Ships alongside **TacoTip Extras v1.5.8** featuring an interactive **Gear Inspector** popup (hover item tooltips, item icons, itemID-first link/iLvl resolution, Shift-click chat linking, **Sync Gear** button, and live async item loading), broader **Scanner** gear persistence, and **RankDB** fallback for peer gear sync.

## <span style="color:#a8ff28">What's New in v1.3.7</span>

_Historical build status at its release (2026-12-26): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 98.3% workspace type coverage across 69 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.3.8 above._

⚡ **<span style="color:#a8ff28">Preserved On-Screen Notices, Smoother Tooltip Refreshes &amp; Companion Extras v1.5.7:</span>**

* **On-Screen Notices Preserved During Inspects:** Fixed an issue where unrelated game notices could be hidden while TacoTip was inspecting nearby players.
* **Smoother, Single-Pass Tooltip Refreshes:** Stopped player tooltips from rebuilding twice when GearScore finishes loading, reducing flicker on hover.
* **Clearer Setup &amp; Bug-Report Guidance:** Updated the FAQ and bug-report steps to clarify that settings are stored account-wide and to press `Ctrl+C` after `/tt report` before pasting.
* **Tighter Pre-Release Type Safety:** Expanded static type checking (98.3% coverage across all 5 supported WoW clients with zero suppressed diagnostics) so edge cases are caught before release.
* **Companion Update — TacoTip Extras v1.5.7:** Ships alongside **TacoTip Extras v1.5.7** with a 30-day leaderboard cache, full 7-tier GearScore colors on `GS Rank:`, a fix for player stats bleeding onto buff tooltips, and a master **Enable addon** switch that stops all background sync.

## <span style="color:#a8ff28">What's New in v1.3.6</span>

_Historical build status at its release (2026-12-26): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 98.1% workspace type coverage across 69 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.3.7 above._

⚡ **<span style="color:#a8ff28">Power-Bar Live Updates &amp; Cross-Client Stability Polish:</span>**

* **Tooltip Power Bar Live Updates:** Fixed the tooltip power bar so live mana, rage, energy, and focus updates always track the unit you are hovering over.
* **Smoother Tooltip, Profile &amp; Inspect Handling:** Hardened item-level text formatting, quality-colored borders, Profile Import preview/undo checks, Dashboard sync progress updates, and inspect timeout handling across all five supported WoW clients (Classic Era, TBC Anniversary, Titanforge, WoW Forever, and Retail).
* **Companion Update:** Ships alongside **TacoTip Extras v1.5.6** with matching gear-cache, minimap button, and sync reliability improvements.

### Included from v1.3.5

## <span style="color:#a8ff28">What's New in v1.3.5</span>

_Historical build status at its release (2026-12-25): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 90.1% workspace type coverage across 55 classes); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.3.6 above._

⚡ **<span style="color:#a8ff28">90.1% Static Type Coverage — What It Means for Players &amp; What Changed:</span>**

* **Why 90.1% Type Coverage Matters for You:** Static type checking (`wowlua_ls`, `55` typed data contracts and `2,207/2,769` annotated functions) verifies how TacoTip handles unit data, tooltips, fonts, frames, and settings across all five supported WoW clients (Classic Era, TBC Anniversary, Titanforge, WoW Forever, and Retail) _before_ release. Instead of discovering missing-data (`nil`) crashes, UI frame/font mismatches, or client-specific API quirks in the middle of a dungeon or battleground, those edge cases are caught and fixed ahead of time.
* **Tooltip, Inspect &amp; Combat Secret-Value Fixes:**
  * Prevented errors when saving recent-inspect history for units without a valid GUID.
  * Guarded tooltip power-bar updates when bar values or frames are unavailable or restricted.
  * Isolated PvP-status comparisons on WoW Forever &amp; Retail so combat/instance secret values never trigger Lua errors on hover.
  * Hardened unit-tooltip refreshes, friends-list tooltip font styling, and item-tooltip data checks against missing line regions or unreadable tooltip tables.
  * Tightened GearScore/Pawn score memoization, inspect retry-cooldown tracking, and item-load queueing when item links or unit keys are incomplete.
* **Dashboard, Progression, Diagnostics &amp; Options Fixes:**
  * Hardened the What's New release viewer, leaderboard filtering/rows, and Raid/Guild audit rows against missing or partial records.
  * Tightened Progression equipped-gear snapshot matching and character identity checks so incomplete records never error or mismatch.
  * Fixed `/tt diag` status-row rendering and section notes, plus locale font-list filtering and Options UI dropdown/slider/media-picker nil guards.
* **Zero Breaking Changes:** All GearScore formulas, saved profiles (`TacoTipConfig`), and sync formats remain unchanged; ships alongside **TacoTip Extras v1.5.5** with matching reliability and safety fixes.

### Included from v1.3.4

## <span style="color:#a8ff28">What's New in v1.3.4</span>

_Historical build status at its release (2026-12-24): offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors); in-game verification on WoW Forever 1.60.2 PTR remained pending. Superseded by v1.3.5 / v1.3.6 above._

⚡ **<span style="color:#a8ff28">Stability, Nil-Safety &amp; Diagnostics Polish:</span>**

* **Safer Diagnostics &amp; Progression UI:** Fixed client-family self-check calls in `/tt diag`, guarded trophy hover-leave callbacks and `What's New` cards against missing data, and hardened item-quality border color fallbacks.
* **Hardened Inspect &amp; Talent Lookups:** Tightened nil and secret-value guards across cached unit/talent reads (`LibForeverInspector`, tooltips, dashboard, and Pawn) and legacy flat talent-point fallbacks so partial or restricted data never triggers Lua errors.
* **Companion TacoTip Extras v1.5.4:** ships alongside with matching stability and nil-safety hardening across caching, scoring, leaderboard filtering, and gear inspection.

---

* **WoW Forever / Retail restricted tooltips:** in combat, instances, battlegrounds, and other restricted content the client may withhold some unit/item data. TacoTip then draws the tooltip chrome without the missing row instead of raising a Lua error — and on a restricted map an enemy player may legitimately show without GearScore/talents/guild (the client withholds that identity there; see the FAQ). This is expected behaviour, not a bug.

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
| **<span style="color:#59f0dc">/tt anchor &lt;point&gt;</span>** | Sets the custom-position anchor (`topleft`, `topright`, `bottomleft`, `bottomright`, `center`). |
| **<span style="color:#59f0dc">/tt changelog</span>** | Shows the in-game **What's New** release notes (`whatsnew` / `notes` also work). |
| **<span style="color:#59f0dc">/tt lb</span>** | Toggles the TacoTip Extras realm leaderboard when Extras is installed (`rank` / `ranks` / `leaderboard` also work). |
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

## ✅ <span style="color:#e67e23">Supported Clients &amp; Versions</span>

| Client | Interface | Status |
| :--- | :--- | :--- |
| Classic Era / Season of Discovery | `11509` | Active |
| The Burning Crusade Classic Anniversary | `20506` | Active |
| WotLK Titanforge | `38002` | Active |
| WoW Forever (Camelot) | `16001`, `16002` (1.60.2 PTR) | Active — in-game verification on the 1.60.2 PTR still pending |
| Retail / Live | `120105`, `120107` | Active |

One installation covers all five families. Your `TacoTipConfig` settings carry over automatically when you move between clients. TacoTip Extras requires TacoTip `>= 0.8.0` (see its README).

---

## ❓ <span style="color:#e67e23">Frequently Asked Questions (FAQ)</span>

**<span style="color:#59f0dc">Q: Why doesn't a player's GearScore show immediately when I hover them?</span>** **A:** World of Warcraft limits gear inspection to players within inspect range (approx. 20–30 yards depending on client version). When a player is in range, TacoTip queries their equipment and caches the result for 5 minutes. If a player is out of range, TacoTip smoothly falls back to showing their name, guild, and level without lagging your game.

**<span style="color:#59f0dc">Q: How do I change the size of my tooltips?</span>** **A:** Open settings (`/tt`), click **Tooltips** on the left menu, and use the **Global tooltip scale** slider at the top of the page. You can adjust the scale anywhere from 50% to 200%.

**<span style="color:#59f0dc">Q: Can I move where tooltips appear?</span>** **A:** Yes! Type `/tt custom` in chat. A green anchor button will appear on your screen. Drag it to your desired location and click **Save**. To reset back to default placement, type `/tt default`.

**<span style="color:#59f0dc">Q: Something seems off with an inspection. How can I check what is happening?</span>** **A:** Target or hover the unit and type `/tt diag`. TacoTip prints real-time yardage, inspect capability flags (`CanInspect`, `CheckInteractDistance`), cache status, inspect queue depth, and any recent error history to chat. Add `ui` (`/tt diag ui`) to read the same telemetry in the dashboard's interactive Diagnostics tab.

**<span style="color:#59f0dc">Q: Why does an enemy player in a battleground show no GearScore or talents?</span>** **A:** On restricted maps (PvP matches, encounters, combat restrictions) the client withholds unit identity for non-group players, so GearScore/talents/guild/class colour cannot be read there by any add-on. TacoTip still draws the tooltip chrome, level line, and portrait. Ally/raid members are unaffected.

**<span style="color:#59f0dc">Q: My tooltip disappeared in combat. Is that a bug?</span>** **A:** By design when **Combat Suppression / hide in combat** is enabled (dashboard **General** / Root page): heavy inspection overlays hide while you are fighting, with an optional modifier-key override. Type `/tt` and check **Combat Hiding** if you want it off.

**<span style="color:#59f0dc">Q: How do I reset everything without losing my progression?</span>** **A:** `/tt reset` restores factory settings but preserves your progression history, recent-inspect cache, language override, and last-seen changelog marker. Use `/tt default` if you only want standard tooltip placement back.

**<span style="color:#59f0dc">Q: What does TacoTip Extras share, and can other players see my settings?</span>** **A:** Only leaderboard fields (guid, name, class, guild, level, GearScore/iLvl, timestamp) and — on request — equipped item IDs. No chat text, links, or settings leave your client, and realm is never sent. See Extras' **Sync Privacy** section.

**<span style="color:#59f0dc">Q: Where are my settings saved, and can I share a profile?</span>** **A:** In the account-wide `SavedVariables` file (`TacoTipConfig` for TacoTip, `TacoTipExtrasDB` for Extras). Yes — `/tt profile` exports a `!TT1!` string you can paste to a friend; preview first, import, and undo anytime.

---

## 🆘 <span style="color:#e67e23">Getting Help &amp; Reporting Bugs</span>

1. **Reproduce first:** note the client family, the exact hover/target, and whether you were in a group, instance, or combat.
2. **Run diagnostics:** `/tt diag` (chat) or `/tt diag ui` (dashboard **Diagnostics** tab). Pixel-perfect layout and secret-value handling differ by client, so the report's client-family and interface rows matter.
3. **Export the report:** `/tt report` (or **Export** in the dashboard) generates and selects a Markdown report — press `Ctrl+C` to copy it, then paste it into Discord or GitHub.
4. **Ask in Discord:** [https://discord.gg/JuVJBwXqv](https://discord.gg/JuVJBwXqv) — attach the `/tt report` output and a screenshot or short clip when the problem is visual.
5. **Check the FAQ / Troubleshooting below** — out-of-range hovers, combat hiding, and friends-list fonts are covered there.

Please never paste account credentials, authenticator codes, or full SavedVariables dumps in a public report. The `/tt report` output is designed to be safe to share.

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

## 🔒 <span style="color:#e67e23">Privacy &amp; Your Data</span>

* **Local only (TacoTip core):** settings and your personal progression live in the `TacoTipConfig` SavedVariables on your own machine. TacoTip core sends nothing over the network.
* **Inspect data:** gear/talent reads use Blizzard's own inspect APIs in-game; recent-inspect snapshots (up to 128) are cached locally in `TacoTipConfig.recentCache` so a reload does not lose them.
* **TacoTip Extras sync (optional companion):** if you install Extras, its peer-to-peer `ttgssync` channel shares leaderboard fields only (guid, name, class, guild, level, GearScore/iLvl, timestamps) and item IDs on request — never chat text, links, or settings. Extras stores its data in `TacoTipExtrasDB`. The protocol is open and lives in the shipped Lua files.
* **Diagnostics:** `/tt report` is generated locally for you to copy; nothing is auto-uploaded.

---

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
version: 1.4.3
linter: wowlua_ls check . — 0 errors, 29 unused-function warnings (0 non-unused-function warnings), 98.2% type coverage (79 classes, 2,700/3,262 functions annotated, 1,250 hidden hints)
-->
