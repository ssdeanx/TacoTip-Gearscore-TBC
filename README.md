<h1 style="text-align:center;">⚡ <span style="color:#b4e634"><strong><em></em></strong><em>TacoTip<strong></strong></em></span> ⚡</h1>

<p style="text-align:center;">![tbc-ss1](https://media.forgecdn.net/attachments/2178/795/1-png.png) ![language](https://media.forgecdn.net/attachments/2285/633/language-support-png.png)</p>

<p style="text-align:center;">[![Downloads](<https://img.shields.io/badge/Downloads-450,000+-brightgreen?style=for-the-badge&logo=curseforge&logoColor=white>)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![Version](https://img.shields.io/badge/Release-v1.1.5-gold?style=for-the-badge&logo=worldofwarcraft&logoColor=white)](https://www.curseforge.com/wow/addons/tacotip-gearscore) [![License](https://img.shields.io/badge/License-MIT-blue?style=for-the-badge)](LICENSE) [![Discord](<https://img.shields.io/badge/Discord-Join Community-5865F2?style=for-the-badge&logo=discord&logoColor=white>)](https://discord.gg/JuVJBwXqv)</p>

<p style="text-align:center;">![Classic Era](<https://img.shields.io/badge/Classic Era | SoD-1.15.9-f39c12?style=flat-square&logo=battledotnet&logoColor=white>) ![TBC Anniversary](<https://img.shields.io/badge/TBC Anniversary-2.05.06-2ecc71?style=flat-square&logo=battledotnet&logoColor=white>) ![Titanforge](<https://img.shields.io/badge/WotLK Titanforge-3.80.02-3498db?style=flat-square&logo=battledotnet&logoColor=white>) ![WoW Forever](<https://img.shields.io/badge/WoW Forever-16.0.01-9b59b6?style=flat-square&logo=battledotnet&logoColor=white>) ![Retail](<https://img.shields.io/badge/Retail Live-12.01.07-e74c3c?style=flat-square&logo=battledotnet&logoColor=white>) ![wowlua_ls Clean](<https://img.shields.io/badge/Quality-0 Warnings-success?style=flat-square&logo=checkmarx&logoColor=white>) ![Automated harness 81/81 (offline pins, not in-game verification)](<https://img.shields.io/badge/Verification-81/81 Automated Harness-brightgreen?style=flat-square&logo=githubactions&logoColor=white>)</p>

***

<div><h2>🏆 450,000+ Downloads Milestone &amp; Community Celebration</h2><p><strong>A monumental thank you to over 450,000 World of Warcraft players and guild leaders worldwide!</strong> <em>Your passionate feedback, bug reports, and community support have powered TacoTip from a Classic tooltip tweak into the definitive cross-engine tooltip suite.</em> <strong><a href="https://discord.gg/JuVJBwXqv" target="_blank" rel="nofollow">Join our official Discord community</a></strong> to share your ideas, get instant support, and shape the next generation of features!</p></div>

***

**TacoTip** is the premier, all-in-one tooltip enhancement suite for World of Warcraft. Built with a unified dual-engine architecture, a single installation runs seamlessly across **every** World of Warcraft client family — from Classic Era and Season of Discovery to The Burning Crusade Anniversary, WotLK Titanforge, WoW Forever, and Retail Live:

💬 **<span style="color:#5865f2"><span style="text-decoration:underline">Official Discord Community</span></span>** — [https://discord.gg/JuVJBwXqv](https://discord.gg/JuVJBwXqv)

📦 **<span style="color:#f39c12"><span style="text-decoration:underline">CurseForge Page</span></span>** — [https://www.curseforge.com/wow/addons/tacotip-gearscore](https://www.curseforge.com/wow/addons/tacotip-gearscore)

🙏 **<span style="color:#b4e634"><span style="text-decoration:underline">Original TacoTip Credit</span></span>** — Based on **[TacoTip (GearScore & Talents & Item Level)](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)** by **kebabstorm**

🌟 **<span style="color:#b4e634"><span style="text-decoration:underline">Companion Addon (TacoTip Extras)</span></span>** — [TacoTip Extras on CurseForge](https://www.curseforge.com/wow/addons/tacotip-extras) _(Server leaderboard, guild rank browser & peer-to-peer gear sync)_

![TacoTip Extras](https://media.forgecdn.net/attachments/2065/485/2-png.png)

| Client Family                                                                               | Supported Interface | Client Status                                              | Architectural World                                                            |
| ------------------------------------------------------------------------------------------- | ------------------- | ---------------------------------------------------------- | ------------------------------------------------------------------------------ |
| <strong><span style="color:#f39c12">Classic Era / Season of Discovery (SoD)</span></strong> | <code>11509</code>  | <span style="color:#2ecc71"><strong>Active</strong></span> | Classic Talent API (<code>GetTalentTabInfo</code>)                             |
| <strong><span style="color:#2ecc71">The Burning Crusade Classic Anniversary</span></strong> | <code>20506</code>  | <span style="color:#2ecc71"><strong>Active</strong></span> | Classic Talent API (<code>GetTalentTabInfo</code>)                             |
| <strong><span style="color:#3498db">WotLK Titanforge</span></strong>                        | <code>38002</code>  | <span style="color:#2ecc71"><strong>Active</strong></span> | Classic Talent API (<code>GetTalentTabInfo</code>)                             |
| <strong><span style="color:#9b59b6">WoW Forever (Camelot)</span></strong>                   | <code>16001</code>  | <span style="color:#2ecc71"><strong>Active</strong></span> | Mainline Trait API (<code>C_Traits</code> + <code>C_SpecializationInfo</code>) |
| <strong><span style="color:#e74c3c">Retail / Live (Midnight)</span></strong>                | <code>120105, 120107</code> | <span style="color:#2ecc71"><strong>Active</strong></span> | Mainline Family (<code>C_SpecializationInfo</code>)                            |

> **<span style="color:#e67e23">Interface tokens:</span>** both `TacoTip.toc` and `TacoTip_Extras.toc` declare all six supported interfaces (`11509`, `20506`, `38002`, `16001`, `120105`, `120107`). **<span style="color:#e67e23">Seamless 1:1 Migration:</span>** This universal release replaces all previous single-client TacoTip builds. Your configuration carries over automatically, and Classic Era / TBC GearScore numbers remain byte-identical.

***

## ⚡ <span style="color:#e67e23">Key Feature Matrix</span>

| Feature                                                   | Classic Era / TBC / Titanforge           | WoW Forever (Camelot)                    | Retail Live                              |
| --------------------------------------------------------- | ---------------------------------------- | ---------------------------------------- | ---------------------------------------- |
| <strong>Classic GearScore &amp; Average iLvl</strong>     | ✅ Fully Supported                        | ✅ Fully Supported                        | ✅ Fully Supported                        |
| <strong>Personal Progression &amp; Gear Leveling</strong> | ✅ Level 1-60+ &amp; Trophies             | ✅ Level 1-60+ &amp; Trophies             | ✅ Level 1-60+ &amp; Trophies             |
| <strong>Equipment Upgrade Chronicle</strong>              | ✅ 500-Item History                       | ✅ 500-Item History                       | ✅ 500-Item History                       |
| <strong>Pawn Dual-Spec Pre-Calculation</strong>           | ✅ Instant Spec Switching                 | ✅ Instant Spec Switching                 | ✅ Instant Spec Switching                 |
| <strong>Specialization &amp; Talents Breakdown</strong>   | ✅ <code>[p1/p2/p3]</code> Trees + Icons  | ✅ Dual-Spec Trait Trees                  | ✅ Modern Spec &amp; Icon                 |
| <strong>3D Character Model Portraits</strong>             | ✅ Fully Stabilized                       | ✅ Fully Stabilized                       | ✅ Fully Stabilized                       |
| <strong>Smooth Unit Power &amp; Health Bars</strong>      | ✅ Smooth Fade-Out                        | ✅ Untainted Secret Values                | ✅ AllowedWhenTainted                     |
| <strong>Group Role-Priority Inspects</strong>             | ✅ Tank &gt; Healer &gt; DPS              | ✅ Tank &gt; Healer &gt; DPS              | ✅ Tank &gt; Healer &gt; DPS              |
| <strong>Dynamic Zone Tracking</strong>                    | ✅ Native <code>C_Map</code> Readout      | ✅ Native <code>C_Map</code> Readout      | ✅ Native <code>C_Map</code> Readout      |
| <strong>Enterprise Dashboard (<code>/tt</code>)</strong>  | ✅ <code>1000×600</code> Slate &amp; Lime | ✅ <code>1000×600</code> Slate &amp; Lime | ✅ <code>1000×600</code> Slate &amp; Lime |
| <strong>Shareable Settings Profiles (<code>!TT1!</code>)</strong> | ✅ Checksummed Import/Export + Undo | ✅ Checksummed Import/Export + Undo | ✅ Checksummed Import/Export + Undo |
| <strong>Directly Embedded Leaderboard</strong>            | ✅ KPI Strip, Class Filter, Sorts &amp; 12k+ Scroll | ✅ KPI Strip, Class Filter, Sorts &amp; 12k+ Scroll | ✅ KPI Strip, Class Filter, Sorts &amp; 12k+ Scroll |
| <strong>1-Click Markdown Diagnostic Export</strong>       | ✅ <code>/tt report</code>                | ✅ <code>/tt report</code>                | ✅ <code>/tt report</code>                |

***

## 🚀 <span style="color:#e67e23">Quick Slash Commands</span>

| Command                                             | Action                                                                                                                             |
| --------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| <code>/tt</code> or <code>/tacotip</code>           | Toggle the modern <strong>1000×600 Enterprise Settings Dashboard</strong>                                                          |
| <code>/tt profile</code> or <code>/tt profiles</code>  | Jump straight to the dashboard's <strong>Shareable Profile String (<code>!TT1!</code>)</strong> card (Export / Preview / Import / Undo) |
| <code>/tt report</code> or <code>/tt export</code>  | Generate a 1-click <strong>Markdown Diagnostic Report</strong> ready to paste into Discord or GitHub                               |
| <code>/tt diag</code>                               | Print the real-time <strong>Diagnostic Report to chat</strong> (yardage, cache status, inspect queue depth)                        |
| <code>/tt diag ui</code> or <code>/tt diagui</code> | Open the dashboard's <strong>Diagnostics tab</strong> — the interactive panel (copy button, live refresh, trace toggle, log clear) |
| <code>/tt custom</code>                             | Show the draggable green anchor button to set custom tooltip position                                                              |
| <code>/tt minimap</code> or <code>/tt icon</code>   | Toggle the <strong>LibDBIcon minimap launcher button</strong>                                                                      |
| <code>/tt default</code>                            | Reset tooltip placement back to stock game default                                                                                 |
| <code>/tt help</code>                               | Display full in-game command reference                                                                                             |

***

## <span style="color:#e67e23">What's New in v1.1.5</span>

_Current build status: offline verification gates passed (81/81 Lua 5.1 harness invocations, 0 warnings across main TacoTip + `LibForeverInspector.lua`); in-game verification pending._

🛡️ **<span style="color:#b4e634">WoW Forever Secret-Geometry &amp; 3D Portrait Stabilization (<code>main.lua</code>):</span>** Guarded TacoTip's NineSlice border overlay (`TT.SafeBackdropSetupTextureCoordinates`) and `anchorTooltipPortrait` `GetRight()` reads against secret dimensions inherited from tooltips displaying secret content (combat, encounters, and restricted battleground/instance maps). Stabilized 3D portraits on first hover and fast unit switches by disabling `SetUnit` blend animations (`SetUnit(unit, false)`), enabling `SetKeepModelOnHide(true)`, refreshing the model camera in `OnModelLoaded`, and forwarding restricted-unit identity on deferred `OnShow` loads.

⚡ **<span style="color:#b4e634">Snappier City Inspect Queue, Hover Preemption &amp; Faster Backoff Recovery (<code>LibForeverInspector</code>, <code>main.lua</code>):</span>** Active `mouseover` hovers now immediately preempt in-flight background `nameplate*` scan inspects instead of waiting up to `1.2 s`–`3.0 s` behind a background scan, while shortening retry/backoff ladders (`CACHE_RETRY_DELAYS` `0.10–0.90 s`, `CACHE_FAILED_BACKOFFS` `0.5s → 1.0s → 2.0s`, dedicated `INSPECT_TIMEOUT_BACKOFFS` `0.75s → 1.5s → 2.5s`, and GearScore item-load retries `0.25s → 1.0s`) for near-instant tooltips in crowded capitals.

🎨 **<span style="color:#b4e634">5 Bundled Custom Tooltip Borders (<code>Media/Borders/*.tga</code>, <code>textures.lua</code>):</span>** Added five custom `256x32` WoW backdrop borders selectable directly in `/tt` → **Appearance &amp; Bars** → **Border Texture**: **TacoTip - Storm Bar** (`StormBar.tga`), **TacoTip - Nameplate Aggro** (`NameplateAggro.tga`), **TacoTip - Nameplate Cast** (`NameplateCast.tga`), **TacoTip - Nameplate Selected** (`NameplateSelected.tga`), and **TacoTip - Nameplate Targeted** (`NameplateTargeted.tga`).

***

## <span style="color:#e67e23">What's New in v1.1.4</span>

_Release notes from v1.1.4:_

📦 **<span style="color:#b4e634">Shareable Settings Profiles (<code>!TT1!</code>) (<code>profiles.lua</code>, <code>options.lua</code>):</span>** Export, preview, import, and undo your TacoTip configuration cleanly across characters and accounts from **General → Profiles (Import / Export)** or `/tt profile`. Profile strings use an Adler-32 checksummed pure-Lua codec (`!TT1!`), validate strictly against default types without touching your personal progression chronicle or inspect cache, offer an opt-in **`Include custom position`** toggle, keep one-click **Undo**, and enforce client-family safety gates automatically (Classic Era pink Shamans never leak onto WoW Forever/TBC/Titanforge/Retail; achievement points remain Retail-only).

🏆 **<span style="color:#b4e634">Upgraded Embedded Leaderboard in <code>/tt</code> → Extras (<code>options.lua</code>):</span>** Redesigned the dashboard's embedded server leaderboard for 12,000+ player realms (paired with **TacoTip Extras v1.3.8**). Features a live 3-card KPI header strip (**Realm Population**, **Top Realm Leader**, and clickable **Your Standing**), a taint-free **Class Filter** menu (`All Classes` + all 13 classes), clickable sortable **GearScore**, **iLvl**, and **Lvl** headers that keep canonical `#` ranks intact, Class-only display with class icons, subtle podium/self highlights, proportional GS micro-bars, click-to-inspect gear, and $O(1)$ scroll rendering.

🎖️ **<span style="color:#b4e634">Modular Progression &amp; WoW Forever <code>Purple Reign</code> Fix (<code>progression.lua</code>):</span>** Split the Personal Progression, Trophy, and Upgrade Chronicle engine out of `main.lua` into [progression.lua](progression.lua), fixed `TT:EvaluatePlayerEquipment` to query `C_Item.GetItemInfo` ahead of the global (unlocking **Purple Reign** and epic rarity tracking properly on WoW Forever and Retail), and fixed baseline chronicle entries recording an incorrect prior link.

⚙️ **<span style="color:#b4e634">Lua 5.1 Headroom, Secret-Contract Hardening &amp; Retail <code>120107</code> (<code>main.lua</code>, <code>TacoTip.toc</code>, <code>Libs/LibForeverInspector/</code>):</span>** Decomposed `onTooltipSetUnit` out of Lua 5.1's `60/60` upvalue ceiling down to `39/60` with an automated `luac5.1` compiler-budget gate, wired `self` and `tooltipFrame` cleanly inside `TacoTip_CustomPosEnable` and `syncTooltipMoverPosition`, added Retail `120107` alongside `120105`, closed remaining secret-value audit items (`O2`, `O3`, `O6`), and brought `LibForeverInspector.lua` (7,457 lines) under live `wowlua_ls` analysis with **0 warnings and 0 errors** across the entire main addon.

***

## <span style="color:#e67e23">What's New in v1.1.3</span>

⚡ **<span style="color:#b4e634">Forever Talent Zero-Allocation Pass, Deterministic Cache LRU &amp; Disabled Dropdown Guard (<code>main.lua</code>, <code>options.lua</code>):</span>** Eliminated per-render table allocations in WoW Forever's Camelot dual-spec loop on `0.2 s` unit-frame refreshes, replaced the remaining `pairs()` half-table wipe on `TT._lastItemsRev` with deterministic sequence-ordered LRU eviction, and blocked body clicks on disabled Blizzard Options dropdowns.

***

## <span style="color:#e67e23">What's New in v1.1.2</span>

🛡️ **<span style="color:#b4e634">Enemy players in PvP now get a TacoTip tooltip on WoW Forever (<code>main.lua</code>):</span>** Bumped TacoTip to `1.1.2`. Hovering an enemy player in a battleground used to give you the bare Blizzard box: no border, no background, no font, no portrait. That was not a bug in the addon's data path — **the client hides the identity of everyone outside your party or raid while you are on a restricted PvP map**, and TacoTip was reading identity only from the tooltip's GUID, which comes back as a secret value for an enemy. The addon now recognises that state instead of giving up on it, and rebuilds the unit from the one plain signal the client still exposes: when the cursor is over the world, the unit a unit-tooltip describes **is** the unit under your cursor. Enemy tooltips now carry your configured **border, background, alpha, font, scale and position**, the **level line colour**, the **3D portrait**, and the **name** whenever the client leaves it readable — which in PvP it does for players.

What you will _not_ see on such a tooltip, and cannot: **GearScore, talents, guild and class colour**. Those need `UnitGUID`, `UnitClass` or the guild APIs, and the client withholds all three for a non-group unit in PvP — no addon can read them there. Blizzard's own nameplates show the enemy; the numbers behind them stay hidden by design. Friendly players are unaffected (they are in your raid, so nothing is restricted), and so is every hover outside a restricted map.

🩺 **<span style="color:#b4e634">The report stops crying wolf, and a failure now explains itself (<code>diagnostics.lua</code>):</span>** Three saved-variable rows were reading keys the addon never writes, so every report claimed `inspect cache: absent`, `progression history: absent` and warned about it — even on a session with a full cache and recorded upgrades. They now read the real cache and progression records and say what is actually there. The `zone row` line no longer warns when the report is taken with no tooltip on screen (it was showing your own zone next to `owner unit=none`). And when a unit cannot be resolved, the report keeps a sample of what the client _did_ answer — owner frame, cursor focus, whether the unit existed, what kind of token came back — so a handful of failures in a long session can be identified instead of guessed at. The ambient proximity scan now reports whether it ran, saw nameplates or was suppressed, and the item tooltip counter reports a per-minute rate plus the frame that drove it.

🩺 **<span style="color:#b4e634"><code>/tt diag</code> stops calling a client restriction a failure (<code>diagnostics.lua</code>):</span>** The report used to raise **"Unit resolution failed N times"** as an _error_ for these hovers — 21 of 42 renders in a battleground report, which reads like a broken addon. It is now counted on its own line, **`identity-restricted units`**, with `recovered=` and `unresolved=` counts, and it never inflates the failure rate, the problems list or the verdict. The exported trace log carries the same two counters. If you ever paste a report from PvP, it now says what actually happened instead of blaming the tooltip pipeline.

***

## <span style="color:#e67e23">What's New in v1.1.1</span>

🌍 **<span style="color:#b4e634">The <code>Zone:</code> row now works on every client, not just WoW Forever (<code>main.lua</code>):</span>** Bumped TacoTip to `1.1.1`. Hover a **player, target, party or raid** unit frame and the tooltip gains a `Zone:` line showing where that character stands — Elwynn Forest, Orgrimmar, wherever the client can place them. Until now the row was switched on for **WoW Forever only**, so Classic Era, TBC Anniversary, WotLK Titanforge and Retail never showed it, even though the client has exposed the same map API on all five. It is now drawn everywhere, and the **only** things that take it away are **combat and instance encounters** — exactly as it should be. The label is the game's own localized `ZONE` string, so it is already translated in every language TacoTip supports. If the client cannot say where a unit is (for example a target who is not in your group), the row is simply left out rather than guessed. Hover in game with `/tt diag` open and the new `zone row` line tells you the owner unit, whether it is eligible, and the zone it resolved.

🩺 **<span style="color:#b4e634">Enterprise diagnostics — <code>/tt diag</code> now tells you everything needed to explain a bug (<code>diagnostics.lua</code>):</span>** The report grew five new sections, and every one of them is read-only:

* **Session & identity** — a session id, uptime, character-realm, client build/version/toc and client locale, so a pasted report can be matched to a specific load.
* **Client capabilities** — which of 24 client APIs this client actually exposes, with the missing ones listed by name. On a five-client addon, that is the first question every bug report starts with.
* **Integrations** — Pawn, TacoTip Extras (version and whether its report API is present), FojjiCore, BetterBlizzFrames and its suppression state, and the six libraries, each present or absent.
* **Effective configuration** — the settings that actually drive what you see (layout, border, background, portrait, row toggles), grouped and de-duplicated, so a report reproduces your rendering.
* **Saved variables** — config key count and version, inspect-cache size, progression history against its cap, and the Extras database row counts when Extras is loaded. That separates "my settings reset" from "my settings never saved". On top of that, six **self-checks** run at report time (GearScore module, bracket sanity, config version, tooltip hook, counters, identity) and any failure becomes a real problem in the verdict rather than a silent pass. The report is also available as **JSON** with a schema version, and both the JSON and the markdown export can be **redacted** — your character name, realm and GUIDs are scrubbed, so a report can be shared without leaking identity. In the `/tt` dashboard, **Export Markdown** copies the human-readable report — **Shift-click** the same button for the JSON form.

***

* **Item tooltips too.** The post-call payload can itself be a secret table, and indexing one raises — so `issecretvalue` is the wrong test for it. Every `data.<field>` read (item hyperlink/guid, unit guid) is now gated on the documented `canaccesstable`, which answers exactly "may this function index this table?". A payload that cannot be read draws no row instead of erroring.
* **Verify it yourself, solo, with no group and no instance** — the client can force the restrictions anywhere:

    ```
    /console addonEncounterRestrictionsForced 1
    /console addonCombatRestrictionsForced 1
    ```

    Hover players in a city and watch for errors; set them back to `0` afterwards (they do not persist across a restart).

🌐 **<span style="color:#b4e634">Universal Engine Integrity:</span>** Complete zero-regression parity across Classic Era (`11509`), TBC Anniversary (`20506`), WotLK Titanforge (`38002`), WoW Forever (`16001`), and Retail (`120105`, `120107`).

***

## ⌨️ <span style="color:#e67e23">Slash Commands</span>

Configure TacoTip quickly from your chat bar using `/tt`, `/tacotip`, `/tip`, or `/gearscore`:

| Command                                                                                                                              | Action                                                                                                                     |
| ------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------- |
| <strong><span style="color:#59f0dc">/tt</span></strong> or <strong><span style="color:#59f0dc">/tacotip</span></strong>              | Opens the modern standalone dark-mode dashboard (with real-time search, pill toggles, and live presets).                   |
| <strong><span style="color:#59f0dc">/tt profile</span></strong> or <strong><span style="color:#59f0dc">/tt profiles</span></strong> | Opens the General tab's <strong>Shareable Profile String (<code>!TT1!</code>)</strong> card for export, preview, import, and undo. |
| <strong><span style="color:#59f0dc">/tt discord</span></strong> or <strong><span style="color:#59f0dc">/tt community</span></strong> | Opens the Community hub with our direct Discord invite link.                                                               |
| <strong><span style="color:#59f0dc">/tt custom</span></strong>                                                                       | Shows the draggable visual mover to place your tooltips anywhere on screen.                                                |
| <strong><span style="color:#59f0dc">/tt save</span></strong>                                                                         | Saves the current position of the tooltip mover.                                                                           |
| <strong><span style="color:#59f0dc">/tt default</span></strong>                                                                      | Disables custom positioning and restores Blizzard's default tooltip anchor.                                                |
| <strong><span style="color:#59f0dc">/tt anchor &lt;point&gt;</span></strong>                                                         | Sets custom anchor point (<code>topleft</code>, <code>topright</code>, <code>bottomleft</code>, <code>bottomright</code>). |
| <strong><span style="color:#59f0dc">/tt reset</span></strong>                                                                        | Restores all configuration settings to their factory defaults.                                                             |
| <strong><span style="color:#59f0dc">/tt diag</span></strong>                                                                         | Prints the live diagnostic telemetry to chat: target range, inspect flags, queue depth, and addon health.                  |
| <strong><span style="color:#59f0dc">/tt diag ui</span></strong>                                                                      | Opens the dashboard's interactive Diagnostics tab (copy button, live refresh, error/warning trace toggle).                 |

***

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

***

## ❓ <span style="color:#e67e23">Frequently Asked Questions (FAQ)</span>

**<span style="color:#59f0dc">Q: Why doesn't a player's GearScore show immediately when I hover them?</span>** **A:** World of Warcraft limits gear inspection to players within inspect range (approx. 20–30 yards depending on client version). When a player is in range, TacoTip queries their equipment and caches the result for 5 minutes. If a player is out of range, TacoTip smoothly falls back to showing their name, guild, and level without lagging your game.

**<span style="color:#59f0dc">Q: How do I change the size of my tooltips?</span>** **A:** Open settings (`/tt`), click **Tooltips** on the left menu, and use the **Global tooltip scale** slider at the top of the page. You can adjust the scale anywhere from 50% to 200%.

**<span style="color:#59f0dc">Q: Can I move where tooltips appear?</span>** **A:** Yes! Type `/tt custom` in chat. A green anchor button will appear on your screen. Drag it to your desired location and click **Save**. To reset back to default placement, type `/tt default`.

**<span style="color:#59f0dc">Q: Something seems off with an inspection. How can I check what is happening?</span>** **A:** Target or hover the unit and type `/tt diag`. TacoTip prints real-time yardage, inspect capability flags (`CanInspect`, `CheckInteractDistance`), cache status, inspect queue depth, and any recent error history to chat. Add `ui` (`/tt diag ui`) to read the same telemetry in the dashboard's interactive Diagnostics tab.

***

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

***

## 📜 <span style="color:#e67e23">Credits &amp; License</span>

TacoTip is distributed under the **MIT License**. The full text ships in [LICENSE](LICENSE).

### Upstream & Original Author Credit

TacoTip is based on and derived from the original **[TacoTip (GearScore & Talents & Item Level)](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents)** by **kebabstorm** (`anzz1`). Full credit goes to **kebabstorm** for the original addon architecture, GearScore module (`gearscore.lua`, originally based on `GearScoreLite` by Mirrikat45 & others), Pawn integration (`pawn.lua`), `LibDetours-1.0`, and `LibClassicInspector` (from which `LibForeverInspector` is derived).

* **Original TacoTip Project:** [https://www.curseforge.com/wow/addons/tacotip-gearscore-talents](https://www.curseforge.com/wow/addons/tacotip-gearscore-talents) (**kebabstorm**)
* **Current Author & Cross-Engine Maintainer:** **AcidBomb (Pilsung)**

Bundled third-party libraries under `Libs/` keep their **own** licenses and are **not** covered by TacoTip's MIT terms:

| Library                          | License       | Author                                                                            |
| -------------------------------- | ------------- | --------------------------------------------------------------------------------- |
| <code>LibStub</code>             | Public Domain | Kaelten, Cladhaire, ckknight, Mikk, Ammo, Nevcairiel, joshborke                   |
| <code>CallbackHandler-1.0</code> | MIT           | Icedragon and contributors                                                        |
| <code>LibDetours-1.0</code>      | MIT           | kebabstorm                                                                        |
| <code>LibDataBroker-1.1</code>   | Public Domain | Tekkub and contributors                                                           |
| <code>LibDBIcon-1.0</code>       | Public Domain | Rabbit, funkehdude and contributors                                               |
| <code>LibForeverInspector</code> | MIT           | Derived from <code>LibClassicInspector</code> by kebabstorm; extended by AcidBomb |

The three bundled fonts under `Media/Fonts/` keep their **own** licenses, shipped beside each file: **Noto Sans** (SIL OFL 1.1), **NanumGothic** (SIL OFL 1.1) and **WenQuanYi Micro Hei** (Apache 2.0). They are used for player names and guild names in another script, never as a replacement for the client's own UI face.

Full attribution and license notices are available in [THIRD\_PARTY\_NOTICES.md](THIRD_PARTY_NOTICES.md). GearScore calculation behavior derives from GearScoreLite (Mirrikat45 & others) and GearScoreTBCClassic; see [THIRD\_PARTY\_NOTICES.md](THIRD_PARTY_NOTICES.md) and [LICENSE](LICENSE).

![dashboard](https://media.forgecdn.net/attachments/2285/630/dashboard-png.png)

<!--
release-metadata (verified by Tools/verify_release.sh --worktree)
version: 1.1.5
linter: wowlua_ls check . — 0 errors, 5 warnings (0 in main TacoTip + LibForeverInspector; 5 test-harness exports in TacoTip_Extras)
-->
