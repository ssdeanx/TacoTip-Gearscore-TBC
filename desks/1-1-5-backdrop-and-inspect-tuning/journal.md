# 1.1.5 — Forever Backdrop Secret-Width Fix & Inspect Tuning — Journal

## 2026-12-09 — Desk opened and completed: v1.1.5

- **Purpose:** Trace and fix the WoW Forever `Backdrop.lua:226: attempt to perform arithmetic on local 'width' (a secret number value, while execution tainted by 'TacoTip')` error for v1.1.5, tune inspect retry/backoff/hover preemption for faster tooltip responsiveness in crowded cities, harden remaining secret geometry reads, and stabilize 3D portraits on first hover and fast unit switches.
- **Root cause traced (`wow-ui-source` `origin/forever` + `main.lua`):**
  - `getOrCreateBackdropFrame` (`main.lua`) creates a TacoTip-owned `BackdropTemplate` overlay with `bf:SetAllPoints()` on NineSlice tooltips.
  - On Forever/Live, `GetWidth`/`GetHeight`/`GetRight` are `SecretWhenAnchoringSecret` (`SimpleScriptRegionAPIDocumentation.lua:211-214,323-337`). Tooltips showing secret content (combat, encounters, restricted maps, including PvP enemy tooltips added in v1.1.2) pass secret anchoring to our `SetAllPoints` overlay.
  - Because the overlay is addon-created/tainted, Blizzard's `BackdropTemplateMixin:SetupTextureCoordinates` (`Blizzard_SharedXML/Backdrop.lua:189-226`) raises on `width / edgeSize` during `OnBackdropSizeChanged` and `ApplyBackdrop`.
- **Fixes & 3D portrait stabilization implemented (`main.lua`):**
  - Added `TT.SafeBackdropSetupTextureCoordinates(self)` (no new chunk-level `local`s) and assigned `bf.SetupTextureCoordinates = TT.SafeBackdropSetupTextureCoordinates` on the NineSlice overlay instance. Skips re-tiling when `self` is nil or `GetWidth`/`GetHeight` errors, returns a non-number, or returns a secret value (preserving existing tex coords until the next readable resize).
  - Guarded `tooltip:GetRight()` and `UIParent:GetRight()` inside `anchorTooltipPortrait` with `pcall` + numeric/secrecy checks (`local okRight, rawRight = pcall(...)`, avoiding multi-return truncation across `and`).
  - Audited `main.lua` and `options.lua` for other tooltip-anchored frames with size arithmetic: none found.
  - Stabilized 3D portrait (`ensureTooltipPortrait`, `applyPortrait3DUnit`, `onTooltipShow`):
    - `portrait:SetUnit(unit, false)` disables default `blend = true` model jump animation across all 5 clients (`FrameAPICharacterModelBaseDocumentation.lua`).
    - `SetKeepModelOnHide(true)` keeps the loaded mesh/camera across brief hides while explicit `ClearModel()` still clears on unit swaps or teardowns.
    - `OnModelLoaded` calls `self:RefreshCamera()` before `SetPortraitZoom` and syncs `self._tacoTipZoom = zoom`.
    - Deferred `onTooltipShow` `SetUnit` calls (`_tacoTipPendingSetUnit`) forward `state.restrictedUnit` identity (`TT.safeUnitGUID(unit) or TT.restrictedUnitNameKey(unit)`) and clear cleanly when identity is withheld.
  - Added rule to `AGENTS.md` ("forever secrets").
- **Inspect cache, queue, retry & backoff tuning (`Libs/LibForeverInspector/LibForeverInspector.lua`, `main.lua`):**
  - `CACHE_RETRY_DELAYS`: `{0.15, 0.25, 0.40, 0.65, 1.00, 1.50}` (3.95s) → `{0.10, 0.20, 0.30, 0.45, 0.65, 0.90}` (2.60s).
  - `CACHE_FAILED_BACKOFFS`: `{1.5, 3.0, 4.0}` → `{0.5, 1.0, 2.0}`.
  - Added `INSPECT_TIMEOUT_BACKOFFS = {0.75, 1.5, 2.5}` for `noteInspectTimeout`.
  - Added `isScanPendingPreemptable` so active `mouseover` hovers immediately preempt in-flight `nameplate*` scan inspects in `doInspectInternal` and `inspectQueueTickImpl` (tracking `lib.inspectStats.hoverPreemptedScan`) without waiting on `INSPECT_PENDING_TIMEOUT` (1.2s Forever/Retail, 3.0s Classic) or falsely penalizing the scan unit. Non-scan pending inspects (`target`, `mouseover`, group) are not preempted.
  - `GS_RETRY_FIRST` / `GS_RETRY_MAX` (`main.lua`): `0.5s` / `2.0s` → `0.25s` / `1.0s`.
- **Pins & red proofs:**
  - `Tests/harness/tooltip_test.lua`: added `TT.SafeBackdropSetupTextureCoordinates` pins (red-proven: 3/272 fail when `bf.SetupTextureCoordinates` assignment is removed), `SetKeepModelOnHide(true)`, `SetUnit(unit, false)` (red-proven: 1/279 fail when `blend=false` is omitted), `OnModelLoaded` `RefreshCamera`/`_tacoTipZoom`, and `anchorTooltipPortrait` secret-`GetRight()` pins; updated `CACHE_FAILED_BACKOFFS` and `GS_RETRY` window pins.
  - `Tests/harness/detect_test.lua`: updated timeout backoff check to `0.75s` with `untilTime == timedOutAt + 0.75`, added `nameplate3` hover preemption pin + `target` non-preemption pin (red-proven: `v1.1.5 hover preempts pending nameplate scan without timeout` fails when preemption branch is removed).
- **Version & docs:** Bumped to `1.1.5` in `TacoTip.toc`, `main.lua`, `options.lua`, `Tests/harness/load_test.lua`, `README.md`, `CHANGELOG.md`, `MEMORY.md`, and updated backoff documentation in `workshop.md` and `hands-up.md`.
- **Gates verified (lua5.1 + wowlua_ls only):**
  - `bash Tests/harness/run_all.sh`: 81/81 PASS (`lua5.1`, including `contract_pins_test` 78/78 and `forever_tooltip_test` 306/306)
  - `wowlua_ls check .`: 0 errors, 5 warnings (0 across main TacoTip + `LibForeverInspector`)
  - `bash Tools/verify_release.sh --worktree`: PASS
- **Current state:** Working tree green for v1.1.5; in-game verification on WoW Forever pending.

## 2026-12-09 — [signal:done] v1.1.5 finalized (secret geometry, 3D portrait stability, inspect tuning)
- Root cause fixed and red-proven; 3D portrait stabilized and red-proven; inspect queue/retry/backoff tuned and pinned; all main lua5.1 gates, wowlua_ls, and release verifier green.

## 2026-12-09 — TacoTip Extras v1.3.9 sync & hardening

- **Synced with TacoTip v1.1.5 (`TacoTip_Extras/`):**
  - `Core.lua`: added `Core.SafeBackdropSetupTextureCoordinates(self)` guarding `BackdropTemplateMixin:SetupTextureCoordinates` against nil, non-numeric, or secret `GetWidth()`/`GetHeight()`.
  - `RankBrowser.lua`: installed `Core.SafeBackdropSetupTextureCoordinates` on `createBackdropFrame` and `TacoTipRankFrame`.
  - `Frames.lua`, `Minimap.lua`, `Options.lua`: guarded `Core.IsSecretValue` before `value == value` / `> 0` comparisons and wrapped `Minimap:GetWidth()`/`GetHeight()` in `pcall`.
  - `Scanner.lua`: tightened `REMOTE_ITEM_RETRY_DELAYS` from `{0.25, 0.75, 2.0}` to `{0.15, 0.45, 1.20}` while keeping `RETRY_UNAVAILABLE_COOLDOWN = 4.0`, `RETRY_COOLDOWN_CAP = 128`, `Cache.MAX_ENTRIES = 128`, `R;2` wire format, and disabled scan unchanged.
  - `TacoTip_Extras/Tests/harness/load_test.lua`: updated TOC version pin to `1.3.9` and added v1.3.9 regression pins (red-proven with numeric secret sentinel `9876.54321`).
  - Bumped version to `1.3.9` in `TacoTip_Extras.toc`, `README.md`, and `CHANGELOG.md`.

## 2026-12-09 — Bundled Media/Borders/*.tga borders added to textures.lua

- **Generated 5 compiled 256x32 8-cell WoW Backdrop TGAs (`Media/Borders/`):** `StormBar.tga`, `NameplateAggro.tga`, `NameplateCast.tga`, `NameplateSelected.tga`, and `NameplateTargeted.tga` (uncompressed 32-bit RGBA, premultiplied-alpha LANCZOS resampling, 2px edge-clamp bleed, visually verified in `scratch/borders_preview.png`).
- **Registered & gated:**
  - `textures.lua`: added all 5 under `TT.builtinTooltipBorders` (`TacoTip - Storm Bar`, `TacoTip - Nameplate Aggro`, `TacoTip - Nameplate Cast`, `TacoTip - Nameplate Selected`, `TacoTip - Nameplate Targeted`).
  - `Tests/harness/textures.txt` + `Tests/harness/textures_test.lua`: added all 5 under `VERIFIED-PRESENT` and added disk existence verification for bundled `Media/Borders/*.tga` entries.
  - `.gitattributes` + `Tools/verify_release.sh`: added `-export-ignore` overrides and runtime allowlist entries for the 5 compiled TGAs while keeping raw 6-slice source files excluded.
