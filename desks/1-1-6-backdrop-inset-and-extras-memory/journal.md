# 1.1.6 / 1.4.0 — Unified Tooltip Backdrop, Inset Slider, Live Preview & Extras Memory Optimization — Journal

## 2026-12-09 — Desk opened and completed: TacoTip v1.1.6 & TacoTip Extras v1.4.0

- **TacoTip v1.1.6 (`main.lua`, `options.lua`, `diagnostics.lua`, `.gitattributes`, `Tools/verify_release.sh`, `Tests/harness/`):**
  - Fixed double border and non-functional custom backdrop/color/background-alpha by turning `getOrCreateBackdropFrame`'s NineSlice child from `isBorderOnly = true` (at frame level 2) into a full `BackdropTemplate` frame (`isCustom = true`, `isBorderOnly = false`) at `frameLevel = max(0, parentLevel - 1)` behind tooltip text, while suppressing Blizzard's `NineSlice` via `SetAlpha(0)` (`TT.SuppressNativeNineSlice`) and restoring `SetAlpha(1)` + hiding the custom frame on Forever loot-window tooltips (`TT.RestoreNativeNineSlice`).
  - Added `tooltip_border_inset` (`-16` to `+16` px, default `0`) across `DEFAULTS`, `ApplyConfigDefaults`, Dashboard Appearance tab, Legacy Options panel, `diagnostics.lua`, and `applyTooltipBackdrop` (`TOPLEFT` `(inset, -inset)` / `BOTTOMRIGHT` `(-inset, inset)`).
  - Updated `applyTooltipBackdrop` to pass `bgFile`, `edgeFile`, `edgeSize`, `tile`/`tileSize`, and dynamic `insets` (passing a fresh `backdropInfo` table on signature change so `BackdropTemplateMixin:HasBackdropInfo` never skips re-tiling), while keeping RGB/alpha updates off the re-tile signature via `TT.ApplyTooltipBackgroundColor` and `applyTooltipBorderOverlay`.
  - Added `None (Borderless)` (`""`) border choice (with dependency-disabled thickness/opacity sliders), `Background Fill Mode` (`tooltip_background_tile_size` = Stretch `0` / `16` / `32` / `64` / `128 px`) in both Dashboard Appearance and Blizzard Options, a live interactive `BackdropTemplate` + `StatusBar` Tooltip Preview card in `/tt` → **Appearance & Bars**, and 5 one-click Theme Presets (**Classic**, **Minimal**, **Glass**, **Storm Gold**, **Class Glow**) + appearance **Reset**.
  - Fixed `onSettingChanged()` cache invalidation ordering (`modernGetConfig()` before `RefreshOpenUnitTooltip()`), border texture `RefreshDependencyStates()` ordering, `createFlatColorRow` Reset swatch refresh, and added `TT.RefreshShownTooltipAppearance()`.
  - Wired the 7 bundled `Media/Background/*.tga` textures into `.gitattributes` (`-export-ignore`), `Tools/verify_release.sh`, `Tests/harness/textures.txt`, and `Tests/harness/textures_test.lua`.
  - Added v1.1.6 regression pins in `Tests/harness/tooltip_test.lua` and bumped version to `1.1.6`.
- **TacoTip Extras v1.4.0 (`TacoTip_Extras/RankDB.lua`, `Cache.lua`, `Tooltips.lua`, `Frames.lua`, `Scanner.lua`, `Core.lua`, `tt-2.tga`):**
  - Replaced `RankDB.BuildSortedIndices`'s 20,000 per-entry `{ overallRank, factionRank, classRank }` sub-tables with reused flat per-realm maps (`lookups.overall`, `lookups.faction`, `lookups.class`), capped derived realm index caches at `MAX_CACHED_INDEX_REALMS = 2`, and converted `oldestHeap`/`gearOldestHeap` to parallel arrays (`{ ts = {}, guid = {}, n = 0 }`).
  - Added zero-clone `Cache.Peek` / `Cache.PeekFresh` and `Cache.Subscribe(listener, true)` read-only fan-out, and switched `Tooltips.lua`, `Frames.lua`, and `Scanner.lua` read-only consumers to use them while preserving deep-clone isolation on `Cache.Get` / `Cache.GetFresh` / default `Cache.Subscribe`.
  - Bounded `Scanner.lua`'s `seededRecordGUIDs` at `256` entries and cleared evicted GUIDs on `Cache.Begin` eviction.
  - Downscaled `TacoTip_Extras/tt-2.tga` (`2048x2048` 12.58 MB → `256x256` 196 KB) and added `memory-and-caches` telemetry (`RankDB.GetMemoryStats()`, `Cache.GetDebugState().entryCount`) to `/ex debug`.
  - Added v1.4.0 regression pins and allocation check in `TacoTip_Extras/Tests/harness/load_test.lua` and bumped version to `1.4.0`.
- **Gates verified (`lua5.1` + `wowlua_ls` + release verifiers):**
  - `bash Tests/harness/run_all.sh`: 81/81 PASS (`lua5.1`)
  - `bash TacoTip_Extras/Tests/harness/run_all.sh`: 42/42 PASS (`lua5.1`, `lua5.4`, `luajit`)
  - `wowlua_ls check .`: 0 errors, 5 warnings (0 across main TacoTip + `LibForeverInspector`, 5 pre-existing unused-function warnings in `TacoTip_Extras/`)
  - `bash Tools/verify_release.sh --worktree`: PASS (57 runtime files)
  - `bash Tools/verify_release_extras.sh --worktree`: PASS (29 runtime files)
- **Current state:** Working tree green for TacoTip `v1.1.6` and TacoTip Extras `v1.4.0`; in-game verification pending.
