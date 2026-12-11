# Verification Gates & Testing Protocol

## 1. Static Analysis (`wowlua_ls`)

- `wowlua_ls check .` — Must report **0 errors** and no new warnings above the `README.md` baseline (**5 warnings / 0 errors** — 0 across main TacoTip + `LibForeverInspector`, 5 test-harness exports in `TacoTip_Extras/`). `.wowluarc.json` declares `classic_era`, `classic`, `forever`, `retail`; never add `"titanforge"`, which `wowlua-ls` rejects. `luacheck` is retired.

---

## 2. Offline Harness Suites (`Tests/harness/run_all.sh` & `TacoTip_Extras/Tests/harness/run_all.sh`)

Run under Lua 5.1 (`lua5.1` only for main TacoTip; `lua5.1`, `lua5.4`, `luajit` for Extras):

- `bash Tests/harness/run_all.sh` → **81 / 81 invocations passed, 0 failed**
- `bash TacoTip_Extras/Tests/harness/run_all.sh` → **42 / 42 invocations passed, 0 failed**

Covers `detect_test`, `locale_test`, `font_test`, `specname_test`, `textures_test`, `load_test` (5 clients × `slot4`/`slot7` + missing `GameTooltip_SetDefaultAnchor`), `options_test` (5 clients + `legacy`/`nocolor`/`nofadeout` + dashboard & progression assertions), `settings_test` (5 clients × 4 modes), `fileguard_test`, `batch2_pawn_test`, `batch4_clock_test`, `batch8_pane_test`, `gearscore_test`, `tooltip_test`, `forever_tooltip_test` (217 Forever pins), `secretguard_test`, `custompos_test` (12 pins), `contract_pins_test`, `taint_test`, and `talent_check`.

### Harness Fidelity Lessons (0.8.3+)
1. Shim `xpcall` varargs (`xpcallWithArgs`) for stock Lua 5.1 so `CallbackHandler-1.0` delivers callback payloads.
2. Preserve `next` and all Lua stdlib symbols inside sandboxed `_G` wipes.
3. Always pass `(frame, event, ...)` when invoking frame script handlers directly.

---

## 3. Package Release Verifiers (Worktree Mode)

- `bash Tools/verify_release.sh --worktree` — **PASS** (core TacoTip `v1.1.7`, single `.toc`, consistent versions across `TacoTip.toc`/`main.lua`/`options.lua`/`README.md`, 6 interfaces, `logo.tga`).
- `bash Tools/verify_release_extras.sh --worktree` — Standalone verifier for `TacoTip_Extras/` (`v1.4.1`).
- Never stage or commit via git manually; only the verifiers invoke read-only git when run.
