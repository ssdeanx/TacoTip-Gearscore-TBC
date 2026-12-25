<h1 style="text-align:center;">⚡ <span style="color:#F1C40F;">**__TacoTip__**</span> ⚡</h1>

<p style="text-align:center;">![tbc-ss1](https://media.forgecdn.net/attachments/2178/795/1-png.png) ![language](https://media.forgecdn.net/attachments/2285/633/language-support-png.png)</p>

<p style="text-align:center;">[![Downloads](<https://img.shields.io/badge/Downloads-Almost 1M!-brightgreen?style=for-the-badge&logo=curseforge&logoColor=white>)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![Version](https://img.shields.io/badge/Release-v1.3.5-brightgreen?style=for-the-badge&logo=worldofwarcraft&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](LICENSE) [![Discord](<https://img.shields.io/badge/Discord-Join Community-5865F2?style=for-the-badge&logo=discord&logoColor=white>)](https://discord.gg/JuVJBwXqv)</p>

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

## <span style="color:#a8ff28">What's New in v1.3.5</span>

_Current build status: offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 0 warnings in main TacoTip root `*.lua`, 90.1% workspace type coverage across 55 classes); in-game verification pending on WoW Forever 1.60.2 PTR._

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

_Current build status: offline verification gates passed (`lua5.1` harness 82/82, `wowlua_ls` 0 errors / 0 warnings in main TacoTip root `*.lua`); in-game verification pending on WoW Forever 1.60.2 PTR._

⚡ **<span style="color:#a8ff28">Stability, Nil-Safety &amp; Diagnostics Polish:</span>**

* **Safer Diagnostics &amp; Progression UI:** Fixed client-family self-check calls in `/tt diag`, guarded trophy hover-leave callbacks and `What's New` cards against missing data, and hardened item-quality border color fallbacks.
* **Hardened Inspect &amp; Talent Lookups:** Tightened nil and secret-value guards across cached unit/talent reads (`LibForeverInspector`, tooltips, dashboard, and Pawn) and legacy flat talent-point fallbacks so partial or restricted data never triggers Lua errors.
* **Companion TacoTip Extras v1.5.4:** ships alongside with matching stability and nil-safety hardening across caching, scoring, leaderboard filtering, and gear inspection.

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
 p
The three bundled fonts under `Media/Fonts/` keep their **own** licenses, shipped beside each file: **Noto Sans** (SIL OFL 1.1), **NanumGothic** (SIL OFL 1.1) and **WenQuanYi Micro Hei** (Apache 2.0). They are used for player names and guild names in another script, never as a replacement for the client's own UI face.

Full attribution and license notices are available in [THIRD\_PARTY\_NOTICES.md](THIRD_PARTY_NOTICES.md). GearScore calculation behavior derives from GearScoreLite (Mirrikat45 & others) and GearScoreTBCClassic; see [THIRD\_PARTY\_NOTICES.md](THIRD_PARTY_NOTICES.md) and [LICENSE](LICENSE).

![dashboard](https://media.forgecdn.net/attachments/2285/630/dashboard-png.png)

<!--
release-metadata (verified by Tools/verify_release.sh --worktree)
version: 1.3.5
linter: wowlua_ls check . — 0 errors, 25 warnings (0 in main TacoTip root *.lua; 19 public LibStub APIs/aliases in LibForeverInspector.lua; 6 unused-function warnings in TacoTip_Extras runtime files), 90.1% type coverage (55 classes, 2,207/2,769 functions annotated)
-->
