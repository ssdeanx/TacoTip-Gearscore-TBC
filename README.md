
```ascii
__              _____ _____
  |_   _|            |_   _|__  / __|
    | | |__   __ _  __  | |  / /|  _\
    | | '_ \ / _` |/ _` | | / / | |  \
    | | | | | (_| | (_| | |/ /__| |_) |
    |_|_| |_|\__, |\__,_|_/_____|____/
             __/ |
            |___/
```

```yaml
name: TacoTip
version: 1.1.4
author: AcidBomb
maintainer: AcidBomb (Pilsung)
upstream: TacoTip (GearScore & Talents & Item Level) by kebabstorm
upstream_url: https://www.curseforge.com/wow/addons/tacotip-gearscore-talents
license: MIT
curseforge_id: 1555962
project_url: https://www.curseforge.com/wow/addons/tacotip-gearscore
clients: [Classic Era / SoD, TBC Anniversary, WotLK Titanforge, WoW Forever, Retail]
interfaces: ["11509", "20506", "38002", "16001", "120105", "120107"]
tags: [tooltip, gearscore, gear-score, 3d-portrait, class-colors, talents, pawn, inspect, enhancement, cross-engine]
requires: [LibStub, CallbackHandler-1.0, LibDetours-1.0, LibDataBroker-1.1, LibDBIcon-1.0, Pawn, LibSharedMedia-3.0, SharedMedia]
status: 1.1.4 Shareable !TT1! settings profiles (Export/Preview/Import/Undo), modular progression.lua + Forever/Retail C_Item Purple Reign fix, onTooltipSetUnit upvalue headroom (39/60), LibForeverInspector live wowlua_ls enforcement (0 main-addon warnings), and Retail 120107 TOC support, pending in-game verification
linter: wowlua_ls check — 8 warnings / 0 errors (0 errors and 0 warnings across all of main TacoTip + LibForeverInspector; all 8 warnings are in untouched TacoTip_Extras); luacheck retired, it has no WoW API model (2026-12-08)
contract audit: 119 Unit/Item call sites audited, 22 corrected, independent review PASS (2026-11-10); shape-first return-shape review PASS on 1.0.7 diffs (2026-11-17); Nov 10 O2/O3/O6 residuals closed in 1.1.4 (2026-12-08)
gates: main run_all 81/81 (lua5.1), forever_tooltip 306/306, contract pins 78/78, progression 16/16, profiles 18/18 x 5 clients, tooltip CLASSIC_ERA/TBC_ANNIV/TITANFORGE 261/261, FOREVER 268/268, RETAIL 267/267, verify_release --worktree PASS (2026-12-08)
updated: 2026-12-08
```

# ⚡ <span style="color:#b4e634">**_**TacoTip**_**</span> ⚡

![tbc-ss1](https://media.forgecdn.net/attachments/2178/795/1-png.png)
![language](https://media.forgecdn.net/attachments/2285/633/language-support-png.png)

<p align="center">
  <a href="https://www.curseforge.com/wow/addons/tacotip-gearscore"><img src="https://img.shields.io/badge/Downloads-350%2C000%2B-brightgreen?style=for-the-badge&logo=curseforge&logoColor=white" alt="Downloads" /></a>
  <a href="https://www.curseforge.com/wow/addons/tacotip-gearscore"><img src="https://img.shields.io/badge/Release-v1.1.4-gold?style=for-the-badge&logo=worldofwarcraft&logoColor=white" alt="Version" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue?style=for-the-badge" alt="License" /></a>
  <a href="https://discord.gg/JuVJBwXqv"><img src="https://img.shields.io/badge/Discord-Join%20Community-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Discord" /></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Classic%20Era%20%7C%20SoD-1.15.9-f39c12?style=flat-square&logo=battledotnet&logoColor=white" alt="Classic Era" />
  <img src="https://img.shields.io/badge/TBC%20Anniversary-2.05.06-2ecc71?style=flat-square&logo=battledotnet&logoColor=white" alt="TBC Anniversary" />
  <img src="https://img.shields.io/badge/WotLK%20Titanforge-3.80.02-3498db?style=flat-square&logo=battledotnet&logoColor=white" alt="Titanforge" />
  <img src="https://img.shields.io/badge/WoW%20Forever-16.0.01-9b59b6?style=flat-square&logo=battledotnet&logoColor=white" alt="WoW Forever" />
  <img src="https://img.shields.io/badge/Retail%20Live-12.01.07-e74c3c?style=flat-square&logo=battledotnet&logoColor=white" alt="Retail" />
  <img src="https://img.shields.io/badge/wowlua__ls-0%20Errors-success?style=flat-square&logo=checkmarx&logoColor=white" alt="wowlua_ls 0 Errors" />
  <img src="https://img.shields.io/badge/Verification-81%2F81%20Automated%20Harness-brightgreen?style=flat-square&logo=githubactions&logoColor=white" alt="Automated harness 81/81 (offline pins, not in-game verification)" />
</p>

---

<div align="center">

## 🏆 350,000+ Downloads Milestone & Community Celebration

**A monumental thank you to over 350,000 World of Warcraft players and guild leaders worldwide!**
_Your passionate feedback, bug reports, and community support have powered TacoTip from a Classic tooltip tweak into the definitive cross-engine tooltip suite._
**[Join our official Discord community](https://discord.gg/JuVJBwXqv)** to share your ideas, get instant support, and shape the next generation of features!

</div>

---

**TacoTip** is the premier, all-in-one tooltip enhancement suite for World of Warcraft. Built with a unified dual-engine architecture, a single installation runs seamlessly across **every** World of Warcraft client family — from Classic Era and Season of Discovery to The Burning Crusade Anniversary, WotLK Titanforge, WoW Forever, and Retail Live:

💬 **<span style="color:#5865F2"><span style="text-decoration:underline">Official Discord Community</span></span>** — <https://discord.gg/JuVJBwXqv>

📦 **<span style="color:#f39c12"><span style="text-decoration:underline">CurseForge Page</span></span>** — <https://www.curseforge.com/wow/addons/tacotip-gearscore>

🙏 **<span style="color:#b4e634"><span style="text-decoration:underline">Original TacoTip Credit</span></span>** — Based on **[TacoTip (GearScore & Talents & Item Level)](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)** by **kebabstorm**

🌟 **<span style="color:#b4e634"><span style="text-decoration:underline">Companion Addon (TacoTip Extras)</span></span>** — [TacoTip Extras on CurseForge](https://www.curseforge.com/wow/addons/tacotip-extras) _(Server leaderboard, guild rank browser & peer-to-peer gear sync)_

![TacoTip Extras](https://media.forgecdn.net/attachments/2065/485/2-png.png)

| Client Family | Supported Interface | Client Status | Architectural World |
| :--- | :--- | :--- | :--- |
| **<span style="color:#f39c12">Classic Era / Season of Discovery (SoD)</span>** | `11509` | <span style="color:#2ecc71">**Active**</span> | Classic Talent API (`GetTalentTabInfo`) |
| **<span style="color:#2ecc71">The Burning Crusade Classic Anniversary</span>** | `20506` | <span style="color:#2ecc71">**Active**</span> | Classic Talent API (`GetTalentTabInfo`) |
| **<span style="color:#3498db">WotLK Titanforge</span>** | `38002` | <span style="color:#2ecc71">**Active**</span> | Classic Talent API (`GetTalentTabInfo`) |
| **<span style="color:#9b59b6">WoW Forever (Camelot)</span>** | `16001` | <span style="color:#2ecc71">**Active**</span> | Mainline Trait API (`C_Traits` + `C_SpecializationInfo`) |
| **<span style="color:#e74c3c">Retail / Live (Midnight)</span>** | `120105`, `120107` | <span style="color:#2ecc71">**Active**</span> | Mainline Family (`C_SpecializationInfo`) |

> **<span style="color:#e67e23">Interface tokens:</span>** the root `TacoTip.toc` declares `11509`, `20506`, `38002`, `16001`, `120105`, `120107` across all five client families (matching Retail `12.1.7` alongside `TacoTip_Extras.toc`).
> **<span style="color:#e67e23">Seamless 1:1 Migration:</span>** This universal release replaces all previous single-client TacoTip builds. Your configuration carries over automatically, and Classic Era / TBC GearScore numbers remain byte-identical.

---

## ⚡ <span style="color:#e67e23">Key Feature Matrix</span>

| Feature | Classic Era / TBC / Titanforge | WoW Forever (Camelot) | Retail Live |
| :--- | :---: | :---: | :---: |
| **Classic GearScore & Average iLvl** | ✅ Fully Supported | ✅ Fully Supported | ✅ Fully Supported |
| **Personal Progression & Gear Leveling** | ✅ Level 1-60+ & Trophies | ✅ Level 1-60+ & Trophies | ✅ Level 1-60+ & Trophies |
| **Equipment Upgrade Chronicle** | ✅ 500-Item History | ✅ 500-Item History | ✅ 500-Item History |
| **Pawn Dual-Spec Pre-Calculation** | ✅ Instant Spec Switching | ✅ Instant Spec Switching | ✅ Instant Spec Switching |
| **Specialization & Talents Breakdown** | ✅ `[p1/p2/p3]` Trees + Icons | ✅ Dual-Spec Trait Trees | ✅ Modern Spec & Icon |
| **3D Character Model Portraits** | ✅ Fully Stabilized | ✅ Fully Stabilized | ✅ Fully Stabilized |
| **Smooth Unit Power & Health Bars** | ✅ Smooth Fade-Out | ✅ Untainted Secret Values | ✅ AllowedWhenTainted |
| **Group Role-Priority Inspects** | ✅ Tank > Healer > DPS | ✅ Tank > Healer > DPS | ✅ Tank > Healer > DPS |
| **Dynamic Zone Tracking** | ✅ Native `C_Map` Readout | ✅ Native `C_Map` Readout | ✅ Native `C_Map` Readout |
| **Enterprise Dashboard (`/tt`)** | ✅ `1000×600` Slate & Lime | ✅ `1000×600` Slate & Lime | ✅ `1000×600` Slate & Lime |
| **Directly Embedded Leaderboard** | ✅ Realm Rankings from peer sync | ✅ Realm Rankings from peer sync | ✅ Realm Rankings from peer sync |
| **1-Click Markdown Diagnostic Export** | ✅ `/tt report` | ✅ `/tt report` | ✅ `/tt report` |

---

## 🚀 <span style="color:#e67e23">Quick Slash Commands</span>

| Command | Action |
| :--- | :--- |
| `/tt` or `/tacotip` | Toggle the modern **1000×600 Enterprise Settings Dashboard** |
| `/tt profile` or `/tt profiles` | Open the **Shareable Profile (Import / Export)** card on the General tab |
| `/tt report` or `/tt export` | Generate a 1-click **Markdown Diagnostic Report** ready to paste into Discord or GitHub |
| `/tt diag` | Print the real-time **Diagnostic Report to chat** (yardage, cache status, inspect queue depth) |
| `/tt diag ui` or `/tt diagui` | Open the dashboard's **Diagnostics tab** — the interactive panel (copy button, live refresh, trace toggle, log clear) |
| `/tt custom` | Show the draggable green anchor button to set custom tooltip position |
| `/tt minimap` or `/tt icon` | Toggle the **LibDBIcon minimap launcher button** |
| `/tt default` | Reset tooltip placement back to stock game default |
| `/tt help` | Display full in-game command reference |

---
ow m---

## <span style="color:#e67e23">What's New in v1.1.3</span>

⚡ **<span style="color:#b4e634">WoW Forever zero-allocation talent ordering (`main.lua`):</span>** Bumped TacoTip to `1.1.3`. On WoW Forever (`isForever`), the 0.2 s unit-frame tooltip refresh loop previously allocated a new `ordered` table and ran three `ipairs` loops on every render to sort active/inactive Camelot spec groups. The Forever talent block now iterates `foreverTalents.entries` in two allocation-free indexed passes (active group first, inactive second) with identical tooltip output.

🧹 **<span style="color:#b4e634">Deterministic `_lastItemsRev` LRU eviction (`main.lua`):</span>** Closed the last remaining arbitrary `pairs()` half-table wipe missed in the `1.0.6` LRU pass. `TT._lastItemsRev` now records a monotonic sequence number per GUID in `TT._lastItemsRevSeq` and evicts the oldest half deterministically when `GS_SCORE_MEMO_CAP` is exceeded, avoiding re-clearing active hover revisions in crowded cities.

🎛️ **<span style="color:#b4e634">Disabled dropdown body-click guard (`options.lua`):</span>** Fixed the latent issue noted since `0.9.6` where clicking the body of a disabled Blizzard Options dropdown still opened the custom media picker. `setDropDownEnabled` now sets `dropDown.isDisabled = not enabled`, so `toggleMediaPicker` ignores clicks while disabled.

---

## <span style="color:#e67e23">What's New in v1.1.2</span>

🛡️ **<span style="color:#b4e634">Enemy players in PvP now get a TacoTip tooltip on WoW Forever (`main.lua`):</span>** Bumped TacoTip to `1.1.2`. Hovering an enemy player in a battleground used to give you the bare Blizzard box: no border, no background, no font, no portrait. That was not a bug in the addon's data path — **the client hides the identity of everyone outside your party or raid while you are on a restricted PvP map**, and TacoTip was reading identity only from the tooltip's GUID, which comes back as a secret value for an enemy. The addon now recognises that state instead of giving up on it, and rebuilds the unit from the one plain signal the client still exposes: when the cursor is over the world, the unit a unit-tooltip describes **is** the unit under your cursor. Enemy tooltips now carry your configured **border, background, alpha, font, scale and position**, the **level line colour**, the **3D portrait**, and the **name** whenever the client leaves it readable — which in PvP it does for players.

What you will _not_ see on such a tooltip, and cannot: **GearScore, talents, guild and class colour**. Those need `UnitGUID`, `UnitClass` or the guild APIs, and the client withholds all three for a non-group unit in PvP — no addon can read them there. Blizzard's own nameplates show the enemy; the numbers behind them stay hidden by design. Friendly players are unaffected (they are in your raid, so nothing is restricted), and so is every hover outside a restricted map.

🩺 **<span style="color:#b4e634">The report stops crying wolf, and a failure now explains itself (`diagnostics.lua`):</span>** Three saved-variable rows were reading keys the addon never writes, so every report claimed `inspect cache: absent`, `progression history: absent` and warned about it — even on a session with a full cache and recorded upgrades. They now read the real cache and progression records and say what is actually there. The `zone row` line no longer warns when the report is taken with no tooltip on screen (it was showing your own zone next to `owner unit=none`). And when a unit cannot be resolved, the report keeps a sample of what the client _did_ answer — owner frame, cursor focus, whether the unit existed, what kind of token came back — so a handful of failures in a long session can be identified instead of guessed at. The ambient proximity scan now reports whether it ran, saw nameplates or was suppressed, and the item tooltip counter reports a per-minute rate plus the frame that drove it.

🩺 **<span style="color:#b4e634">`/tt diag` stops calling a client restriction a failure (`diagnostics.lua`):</span>** The report used to raise **"Unit resolution failed N times"** as an _error_ for these hovers — 21 of 42 renders in a battleground report, which reads like a broken addon. It is now counted on its own line, **`identity-restricted units`**, with `recovered=` and `unresolved=` counts, and it never inflates the failure rate, the problems list or the verdict. The exported trace log carries the same two counters. If you ever paste a report from PvP, it now says what actually happened instead of blaming the tooltip pipeline.

## <span style="color:#e67e23">What's New in v1.1.1</span>

🌍 **<span style="color:#b4e634">The `Zone:` row now works on every client, not just WoW Forever (`main.lua`):</span>** Bumped TacoTip to `1.1.1`. Hover a **player, target, party or raid** unit frame and the tooltip gains a `Zone:` line showing where that character stands — Elwynn Forest, Orgrimmar, wherever the client can place them. Until now the row was switched on for **WoW Forever only**, so Classic Era, TBC Anniversary, WotLK Titanforge and Retail never showed it, even though the client has exposed the same map API on all five. It is now drawn everywhere, and the **only** things that take it away are **combat and instance encounters** — exactly as it should be. The label is the game's own localized `ZONE` string, so it is already translated in every language TacoTip supports. If the client cannot say where a unit is (for example a target who is not in your group), the row is simply left out rather than guessed. Hover in game with `/tt diag` open and the new `zone row` line tells you the owner unit, whether it is eligible, and the zone it resolved.

🩺 **<span style="color:#b4e634">Enterprise diagnostics — `/tt diag` now tells you everything needed to explain a bug (`diagnostics.lua`):</span>** The report grew five new sections, and every one of them is read-only:

- **Session & identity** — a session id, uptime, character-realm, client build/version/toc and client locale, so a pasted report can be matched to a specific load.
- **Client capabilities** — which of 24 client APIs this client actually exposes, with the missing ones listed by name. On a five-client addon, that is the first question every bug report starts with.
- **Integrations** — Pawn, TacoTip Extras (version and whether its report API is present), FojjiCore, BetterBlizzFrames and its suppression state, and the six libraries, each present or absent.
- **Effective configuration** — the settings that actually drive what you see (layout, border, background, portrait, row toggles), grouped and de-duplicated, so a report reproduces your rendering.
- **Saved variables** — config key count and version, inspect-cache size, progression history against its cap, and the Extras database row counts when Extras is loaded. That separates "my settings reset" from "my settings never saved".
On top of that, six **self-checks** run at report time (GearScore module, bracket sanity, config version, tooltip hook, counters, identity) and any failure becomes a real problem in the verdict rather than a silent pass. The report is also available as **JSON** with a schema version, and both the JSON and the markdown export can be **redacted** — your character name, realm and GUIDs are scrubbed, so a report can be shared without leaking identity. In the `/tt` dashboard, **Export Markdown** copies the human-readable report — **Shift-click** the same button for the JSON form.

---

## <span style="color:#e67e23">What's New in v1.1.0</span>

🛡️ **<span style="color:#b4e634">WoW Forever: Instant Fade no longer compares a secret unit token (`main.lua`, `TT.tooltipIsMouseoverUnit`):</span>** Bumped TacoTip to `1.1.0`. The `UPDATE_MOUSEOVER_UNIT` instant-fade path asked `GameTooltip:GetUnit()` for the tooltip's unit and compared it with `== "mouseover"`. On WoW Forever that second return is `UnitTokenFromGUID(guid)`, which the client documents as `SecretWhenUnitIdentityRestricted`: for any unit outside the player/party/raid it is a **secret string**, and comparing it raises `attempt to compare a secret string value` — the TacoTip error BugSack kept reporting. Both probes are now answered by the client and only the **answer** is tested (`issecretvalue`); a secret or refused answer counts as "unknown" and the shortcut is skipped, leaving the tooltip to Blizzard's own fade. The token itself is never compared, coerced, cached or stored, and no client API that accepts a secret token from tainted code is involved.

---

## <span style="color:#e67e23">What's New in v1.0.9</span>

🎯 **<span style="color:#b4e634">Cursor-Anchor Teleport & Stuck Tooltip Fix, Mouseover Inspect Priority, and Combat Shift Suppression (`main.lua`, `LibForeverInspector.lua`):</span>** Bumped TacoTip to `1.0.9`. Fixed two cursor-anchor tooltip issues reported on WoW Forever and Retail: (1) `TacoTipMouseAnchor` now updates synchronously to `GetCursorPosition()` inside `onGameTooltipSetDefaultAnchor` (and on `onTooltipShow`) instead of staying parked at the previous hover's coordinates until the next frame's `OnUpdate`, eliminating the one-frame jump from the old screen position; (2) asynchronous tooltip refreshes (`refreshUnitTooltip`, `runGSCallback`, `INVENTORY_READY`/`TALENTS_READY`, and combat reveal) now preserve `GetWorldCursor` via `GameTooltip:RefreshData()` when active and refuse to refresh hidden or fading-out (`FadeOut`) tooltips so tooltips no longer get stuck on the cursor after mousing off players or unit frames. Also elevated active `mouseover` units to top priority in `LibForeverInspector` (ahead of `target`, `party`/`raid`, and `nameplate` background scans, and preventing nameplate scans from overwriting or stalling active hovers) and disabled Shift-to-Wide expansion in Compact/Mini+Shift styles during combat when `Hide Tooltips in Combat` uses `Shift` as the reveal modifier (`TT:IsShiftWideSuppressed()`).

---

## <span style="color:#e67e23">What's New in v1.0.8</span>

🛡️ **<span style="color:#b4e634">BetterBlizzFrames ("Tooltip Tweaks") Compatibility Guard & Unit-Frame Blank-Line Fix (`main.lua`):</span>** Bumped TacoTip to `1.0.8` (`1.0.7` published) and added a FojjiCore-style source-level compatibility guard (`suppressBBFColorTooltips` / `disableBBFColorTooltipsActive`) so **BetterBlizzFrames**' _Tooltip Tweaks_ module (`shared/colorTooltips.lua`) no longer injects a duplicate Horde/Alliance atlas badge next to TacoTip's class icon on Line 1, hides tooltip lines (`SetText(nil); Hide()`), fades out `GameTooltipStatusBar`, or calls `tooltip:Show()` prematurely inside `AddTooltipPostCall`. TacoTip hooks `BBF.ColorTooltips` cleanly via `hooksecurefunc`, switches BBF's internal `active` flag off at load, `ADDON_LOADED("BetterBlizzFrames")`, `PLAYER_LOGIN`, and any runtime `/bbf` toggle without tainting `GameTooltip` and without erasing `BetterBlizzFramesDB.colorTooltips` on disk. Added belt-and-suspenders recovery in `onTooltipSetUnit` to restore hidden reused lines (`line:Show()`) and `GameTooltipStatusBar:SetAlpha(1)` when `show_hp_bar` is enabled, and updated `blankUnitFrameInstruction` (`UnitFrame_UpdateTooltip`) to clear, hide, and refit (`GameTooltip:Show()`) both the `UNIT_POPUP_RIGHT_CLICK` line and its preceding `" "` spacer line so unit-frame tooltips no longer stretch by two blank lines at the bottom in any style.

---

## <span style="color:#e67e23">What's New in v1.0.7</span>

🔎 **<span style="color:#b4e634">Deep five-client audit, user-reported fixes, and behavior-preserving performance work:</span>** Bumped the working version to `1.0.7` (1.0.6 was published but never committed) across the TOC, Lua metadata fallbacks, version pins and project docs. An eight-specialist audit re-derived client truth from the origin-qualified client mirror, traced the 7,167-line `LibForeverInspector` cache/queue/retry state machine end to end, and drove party1..4 unit-frame hovers (four suspected defects ruled out, 42 coverage pins). Fixes: **hovering yourself on WoW Forever unit frames no longer blanks GearScore** — GearScore now has a self-scoped memo like Pawn, so a transient in-flight item read cannot drop the row (red-first pin reproduced the bug and now passes); the **wide-style "text below the box"** work was an in-game re-check: the count-driven bottom pad gated to Forever drew a blank band the height of the appended rows, so it was removed on 2026-11-17 and the flat 4px base pad kept on every family (pins updated); Extras remote scans that could stay `pending` forever now fail with `item-data-timeout`, and the leaderboard stores a real specID instead of a 1–3 index; six `RankSync.lua` defects including a ~60Hz throttle busy-retry are fixed. Performance: six behavior-preserving optimizations each proved by characterization pins green before/after and cost pins red→green — a stale-cap-safe width early-out, a single-pass font script scan, a 2 Hz remote prune, an O(1) cache entry count, a per-tick distance memo, and suppressor/guard-write short circuits — plus a Forever live-trace follow-up adding coalesced `C_Timer.After` inspect-queue wake-ups (`scheduleQueueWakeup`), secret-safe `UnitTokenFromGUID` resolution fallbacks, `OnShow` post-`Show()` font-scan deduplication, `clear-retain` trace de-noising, unpopulated-cache retry-guard skips, and `RestrictionSnapshot` / `lastItem` allocation elimination. One proposed optimization (leftover-line count caching) was declined as UNKNOWN because only a `GetText` on a secret line could invalidate the cache safely. Offline verdict PASS: main `run_all` 75/75 across three interpreters, FOREVER 285/285, Extras 42/42, `luacheck` 0/0, both `--worktree` verifiers PASS; `wowlua_ls` reports 69 warnings / 0 errors (build `0.0.0`, unsuppressed). Self-hover GearScore, party1..4 rows, and the Forever city-queue / `OnShow` optimizations still need your in-game check; the Forever wide-style bottom pad was checked in game on 2026-11-17 and its row reserve removed.

---

- **Item tooltips too.** The post-call payload can itself be a secret table, and indexing one raises — so `issecretvalue` is the wrong test for it. Every `data.<field>` read (item hyperlink/guid, unit guid) is now gated on the documented `canaccesstable`, which answers exactly "may this function index this table?". A payload that cannot be read draws no row instead of erroring.
- **Verify it yourself, solo, with no group and no instance** — the client can force the restrictions anywhere:

    ```lua
    /console addonEncounterRestrictionsForced 1
    /console addonCombatRestrictionsForced 1
    ```

    Hover players in a city and watch for errors; set them back to `0` afterwards (they do not persist across a restart).

🌐 **<span style="color:#b4e634">Universal Engine Integrity:</span>** Complete zero-regression parity across Classic Era (`11509`), TBC Anniversary (`20506`), WotLK Titanforge (`38002`), WoW Forever (`16001`), and Retail (`120105` / `120107`).

---

## ⌨️ <span style="color:#e67e23">Slash Commands</span>

Configure TacoTip quickly from your chat bar using `/tt`, `/tacotip`, `/tip`, or `/gearscore`:

| Command | Action |
| :--- | :--- |
| **<span style="color:#59f0dc">/tt</span>** or **<span style="color:#59f0dc">/tacotip</span>** | Opens the modern standalone dark-mode dashboard (with real-time search, pill toggles, and live presets). |
| **<span style="color:#59f0dc">/tt profile</span>** | Opens the dashboard General tab focused on the Shareable Profile (`!TT1!`) Import / Export card. |
| **<span style="color:#59f0dc">/tt discord</span>** or **<span style="color:#59f0dc">/tt community</span>** | Opens the Community hub with our direct Discord invite link. |
| **<span style="color:#59f0dc">/tt custom</span>** | Shows the draggable visual mover to place your tooltips anywhere on screen. |
| **<span style="color:#59f0dc">/tt save</span>** | Saves the current position of the tooltip mover. |
| **<span style="color:#59f0dc">/tt default</span>** | Disables custom positioning and restores Blizzard's default tooltip anchor. |
| **<span style="color:#59f0dc">/tt anchor &lt;point&gt;</span>** | Sets custom anchor point (`topleft`, `topright`, `bottomleft`, `bottomright`). |
| **<span style="color:#59f0dc">/tt reset</span>** | Restores all configuration settings to their factory defaults. |
| **<span style="color:#59f0dc">/tt diag</span>** | Prints the live diagnostic telemetry to chat: target range, inspect flags, queue depth, and addon health. |
| **<span style="color:#59f0dc">/tt diag ui</span>** | Opens the dashboard's interactive Diagnostics tab (copy button, live refresh, error/warning trace toggle). |

---

## ⚙️ <span style="color:#e67e23">Configuration Guide</span>

Access settings at any time by pressing **Esc → Options → AddOns → TacoTip** or by typing `/tt`.

- **<span style="color:#59f0dc">Root Page (TacoTip):</span>**
  - **Quick Actions:** Open the visual tooltip mover or restore factory settings.
  - **Language Selector:** Override the addon language to any of the 11 supported locales.
  - **Combat Suppression:** Automatically hides heavy inspection overlays while engaged in combat.
  - **Status Summary:** Live overview of your current tooltip anchor mode, active language, and overlay states.

- **<span style="color:#59f0dc">Tooltips Page (/tt → Tooltips):</span>**
  - **Scaling & Presets:** Global tooltip scale (50%–200%), Portrait scale (50%–200%), style presets, font selection, and max width limiter.
  - **Player & Unit Content:** Toggle player titles, guild names, guild ranks, realm, talents, targets, role icons, and faction/PvP badges.
  - **Character Portrait:** Enable 3D or 2D portraits, adjust portrait zoom, and flip portrait docking side.
  - **Bars & Visual Styling:** Health and power bars, class-colored borders, custom background tints, border thickness, and SharedMedia textures.

- **<span style="color:#59f0dc">Positioning Page (/tt → Positioning):</span>**
  - Fine-tune exact X/Y coordinate sliders for tooltips and character frame overlays.
  - Enable or disable mouse cursor anchoring for world units and action spells.

- **<span style="color:#59f0dc">Character & Inspect Page (/tt → Character / Inspect):</span>**
  - Toggle GearScore and average item level text badges on your character paperdoll and inspection window.
  - Unlock info positions to drag overlays to custom locations on character frames.

---

## ❓ <span style="color:#e67e23">Frequently Asked Questions (FAQ)</span>

**<span style="color:#59f0dc">Q: Why doesn't a player's GearScore show immediately when I hover them?</span>**
**A:** World of Warcraft limits gear inspection to players within inspect range (approx. 20–30 yards depending on client version). When a player is in range, TacoTip queries their equipment and caches the result for 5 minutes. If a player is out of range, TacoTip smoothly falls back to showing their name, guild, and level without lagging your game.

**<span style="color:#59f0dc">Q: How do I change the size of my tooltips?</span>**
**A:** Open settings (`/tt`), click **Tooltips** on the left menu, and use the **Global tooltip scale** slider at the top of the page. You can adjust the scale anywhere from 50% to 200%.

**<span style="color:#59f0dc">Q: Can I move where tooltips appear?</span>**
**A:** Yes! Type `/tt custom` in chat. A green anchor button will appear on your screen. Drag it to your desired location and click **Save**. To reset back to default placement, type `/tt default`.

**<span style="color:#59f0dc">Q: Something seems off with an inspection. How can I check what is happening?</span>**
**A:** Target or hover the unit and type `/tt diag`. TacoTip prints real-time yardage, inspect capability flags (`CanInspect`, `CheckInteractDistance`), cache status, inspect queue depth, and any recent error history to chat. Add `ui` (`/tt diag ui`) to read the same telemetry in the dashboard's interactive Diagnostics tab.

---

## 🩺 <span style="color:#e67e23">Troubleshooting & Diagnostics</span>

If something looks inert or an inspection fails to appear, run this command first:

```bash
/tacotip diag
```

It prints TacoTip's comprehensive live telemetry to the chat frame (use `/tt diag ui` for the interactive Diagnostics tab):

- **Active Unit Context:** Real-time inspect flags (`CanInspect`, `CheckInteractDistance`), live yardage, cache status, and in-flight queue state for your target or mouseover unit.
- **Error History Ring Buffer:** Records the last 15 caught errors across all subsystems with relative timestamps.
- **Inspect Engine Health:** Displays queue depth, pending duration, cache size, timeouts, and recent refusal reasons.
- **Load Status:** Verifies that all modules loaded cleanly without raising Lua errors.

---

## 🌍 <span style="color:#e67e23">Localization</span>

TacoTip ships with localized translations for all 11 official World of Warcraft languages:

- **English** (`enUS` / `enGB`)
- **German** (`deDE`)
- **Spanish** (`esES` & `esMX`)
- **French** (`frFR`)
- **Italian** (`itIT`)
- **Korean** (`koKR`)
- **Brazilian Portuguese** (`ptBR`)
- **Russian** (`ruRU`)
- **Simplified Chinese** (`zhCN`)
- **Traditional Chinese** (`zhTW`)

---

## 📜 <span style="color:#e67e23">Credits & License</span>

TacoTip is distributed under the **MIT License**. The full text ships in [LICENSE](LICENSE).

### Upstream & Original Author Credit

TacoTip is based on and derived from the original **[TacoTip (GearScore & Talents & Item Level)](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)** by **kebabstorm** (`anzz1`). Full credit goes to **kebabstorm** for the original addon architecture, GearScore module (`gearscore.lua`, originally based on `GearScoreLite` by Mirrikat45 & others), Pawn integration (`pawn.lua`), `LibDetours-1.0`, and `LibClassicInspector` (from which `LibForeverInspector` is derived).

- **Original TacoTip Project:** <https://www.curseforge.com/wow/addons/tacotip-gearscore-talents> (**kebabstorm**)
- **Current Author & Cross-Engine Maintainer:** **AcidBomb (Pilsung)**

Bundled third-party libraries under `Libs/` keep their **own** licenses and are **not** covered by TacoTip's MIT terms:

| Library | License | Author |
| :--- | :--- | :--- |
| `LibStub` | Public Domain | Kaelten, Cladhaire, ckknight, Mikk, Ammo, Nevcairiel, joshborke |
| `CallbackHandler-1.0` | MIT | Icedragon and contributors |
| `LibDetours-1.0` | MIT | kebabstorm |
| `LibDataBroker-1.1` | Public Domain | Tekkub and contributors |
| `LibDBIcon-1.0` | Public Domain | Rabbit, funkehdude and contributors |
| `LibForeverInspector` | MIT | Derived from `LibClassicInspector` by kebabstorm; extended by AcidBomb |

The three bundled fonts under `Media/Fonts/` keep their **own** licenses, shipped beside each file: **Noto Sans** (SIL OFL 1.1), **NanumGothic** (SIL OFL 1.1) and **WenQuanYi Micro Hei** (Apache 2.0). They are used for player names and guild names in another script, never as a replacement for the client's own UI face.

Full attribution and license notices are available in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
GearScore calculation behavior derives from GearScoreLite (Mirrikat45 & others) and GearScoreTBCClassic; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [LICENSE](LICENSE).
