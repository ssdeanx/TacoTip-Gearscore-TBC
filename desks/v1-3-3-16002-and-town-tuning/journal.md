# v1-3-3-16002-and-town-tuning — Journal

## 2026-12-22 — Desk opened
- **Purpose:** Prep lane for TacoTip v1.3.3 / Extras v1.5.3: add Forever PTR interface 16002 to both TOCs, address the "takes awhile to load in town" report, and re-verify the API surface against wow-ui-source PTR branches.
- **Scope (proposed, pending operator sign-off):** `TacoTip.toc`, `TacoTip_Extras/TacoTip_Extras.toc`, `Tools/verify_release.sh`, `Libs/LibForeverInspector/LibForeverInspector.lua` (scanNearby on PLAYER_ENTERING_WORLD), `TacoTip_Extras/Core.lua` (SEED_SLICE_SIZE 2→4), version tokens across README/CHANGELOG/dashboard/load_test. No timing-constant, formula, wire-format, or SavedVariable changes.
- **Evidence:** `bench/audits/2026-12-22-v1.3.3-prep-audit.md` — TOC gap VERIFIED (forever_ptr = 1.60.2.71567, interface 16002 missing), town delay traced to three paced pipelines (inspect queue serialization, 2s scan ticker with budget-1 slices, Extras 2-per-0.15s seeding ≈9.6s for 128 entries), Forever PTR API diff = 2-line predicate rename on two unused functions, retail PTR diff empty.
- **Gate state at open:** main 82/82, Extras 14/14, wowlua_ls 0 errors / 6 warnings (baseline), both --worktree verifiers PASS.
- **Next step:** Operator approves scope → atomic bump lane; then in-game verification on Forever 1.60.2 PTR (Forever nameplate scan, `_itemMixins` cache under retry refresh).

## 2026-12-22 — [signal:checkpoint] deep optimization pass (cache / queue / retry / fallback)
- **Worked on:** Traced every repeating timer, event handler, cache lookup, queue tick, retry ladder and fallback path in both addons; ran a `lua5.1` micro-benchmark of the guard helpers.
- **Findings (all in `bench/audits/2026-12-22-v1.3.3-prep-audit.md` §7):**
  - **N**: no `OnUpdate` leaks found; power-bar ticker stops when hidden; Extras Mainline poll disarms via `TooltipDataProcessor.AddTooltipPostCall` when available.
  - **A**: per-render repetition in `main.lua onTooltipSetUnit` — `safeUnitIsPlayer(tooltipUnit)` 4× (`:5299/:5339/:5359/:5491`) + helpers; `UnitClass` 2× (`:4647/:4813`); `UnitLevel` 3–4×; `getHostileDifficultyColor` 2× (`:4696`, `:1351`).
  - **B**: `RankDB.GetRecord` → `getDB` → `getRealmKey` does 3–5 `pcall`s + a string allocation per call (fresh `"Realm-"..id`); `GetRecord` runs per Extras render-gate tick (`Tooltips.lua:1767`), per 0ms hover fallback (`main.lua:5569`) and per seed entry.
  - **D**: `Core.RequestInspectorSeed` wipes an in-progress seed sweep (`InvalidateSeedQueue`) on every `PLAYER_ENTERING_WORLD` and combat exit (15s throttle), rebuilding the full 512-entry worklist.
  - **E**: `Scanner.RetryUnavailableRemote` runs a full synchronous 17-slot capture on hover fallback and walks/sorts its 128-entry cooldown table on every miss.
  - **F**: `Cache.lua clock()` `pcall(GetTime)` on every cache lookup; `expireIfNeeded` calls `clock()` twice.
  - **H** (was G): Extras `onTooltipUpdatePoll` runs per frame (`Tooltips.lua:2229`) with full change-gate chain; proposal: 0.2s throttle.
  - **I**: `scanNearby` walks up to 20 plates × ~10 guarded calls per slice every 2s even when all fresh (`LibForeverInspector.lua:6795-6994`).
  - **Measured:** `isSecretValue` 0.19 µs/call, `safeEquals` 0.55 µs/call (`lua5.1`). Cost is call count, not per-call overhead.
- **Not touched at that time:** no production code edited. Recommended ordered list is §7.17 (10 items, TOC 16002 first, then low-risk tunings, then medium-risk render dedupe).
- **Next step:** operator picks the subset to implement; then atomic bump + gates.

## 2026-12-22 — [signal:done] v1.3.3 / v1.5.3 implemented
- **Plan approved:** `~/.commandcode/plans/v1.3.3-16002-and-town-optimizations.md`.
- **Implemented (items 1–8 of §7.17):** TOCs + verifier `16002`; `scanNearby()` on `PLAYER_ENTERING_WORLD`; `SEED_SLICE_SIZE` 2→4; `RankDB` default realm-key memo + `ResetRealmKeyCache()` (called on `PLAYER_ENTERING_WORLD` and in the v1.4.8 harness block); `RetryUnavailableRemote` cooldown check first; `Cache.clock()` without `pcall` + single clock read; Extras poll throttled to 0.2s (first tick immediate); per-render `isPlayerUnit`, `UnitClass` token reuse, and hostile-color memo in `main.lua`.
- **Version bump:** TOCs, `main.lua`/`options.lua` fallbacks, Extras `Core.lua` fallback, `dashboard.lua` What's New, both READMEs, both CHANGELOGs, both MEMORYs, `AGENTS.md`, `workshop.md`, `hands-up.md`, and both harness version/interface pins.
- **Gates on final tree:** main 82/82 (`lua5.1`), Extras 14/14 (`LUA=lua5.1`), `wowlua_ls check .` 0 errors / 6 baseline warnings, `verify_release.sh --worktree` PASS (seven interfaces), `verify_release_extras.sh --worktree` PASS.
- **Remaining:** in-game verification on WoW Forever (`16001` / `16002` 1.60.2 PTR) only.
- **Artifacts:** `bench/audits/2026-12-22-v1.3.3-prep-audit.md` §8; plan file in `~/.commandcode/plans/`.
