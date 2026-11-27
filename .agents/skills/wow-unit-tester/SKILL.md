---
name: wow-unit-tester
description: Guides authors writing and validating TacoTip WoW harness tests, including full gate counts, canonical tooltip_test arguments, latest-anchor and global-mock semantics, non-function sentinels for absent methods such as GameTooltip:IsUnit, live-override checks for TACOTIP_MAIN_OVERRIDE, and backup/trap/byte-compare red proofs, when adding pins, diagnosing suite failures, or proving behavior changes.
whenToUse: Use when creating or modifying WoWUnit harness tests in Tests/harness, when a harness suite goes red after a code edit, when a behavior change removed code and its pins must be proven to catch a regression via temporary reintroduction, when proving a new pin against pre-fix code, when TACOTIP_MAIN_OVERRIDE is proposed for a red run, when GameTooltip:IsUnit or another client method must be simulated as absent, when running the complete gate matrix (main harness, luacheck, wowlua_ls, Extras harness, both release verifiers), when adding a tooltip_test geometry or anchor pin (power bar, health bar, appended rows), when a pin fails on all five clients, when mocking C_Map or other load-captured globals, asserting post-call records, exercising InitInspectFrame one-shot behaviour, fixing pane frame mocks, restoring unauthorized main.lua edits without git, or syncing CHANGELOG/README/desk journal after a behavior change.
---

# WoW Unit Tester Skill

Use this skill when writing or modifying WoWUnit harness tests for TacoTip in `Tests/harness/`, including `forever_tooltip_test.lua` and `tooltip_test.lua`, and whenever a code edit needs the harness gate.

## Steps

1. **Gate every TacoTip code edit with the full matrix — do not hand back a red tree.**
   ```bash
   cd /home/sam/TacoTip-Gearscore-TBC
   bash Tests/harness/run_all.sh 2>&1 | tail -4
   luacheck . 2>&1 | tail -4
   wowlua_ls check . 2>&1 | tail -3
   bash TacoTip_Extras/Tests/harness/run_all.sh 2>&1 | tail -4
   bash Tools/verify_release.sh --worktree 2>&1 | tail -2
   bash Tools/verify_release_extras.sh --worktree 2>&1 | tail -2
   ```

   | gate | command | green means |
   | :--- | :--- | :--- |
   | main harness | `bash Tests/harness/run_all.sh` | `TOTAL 75 invocations: 75 passed, 0 failed` |
   | Lua lint | `luacheck .` | `Total: 0 warnings / 0 errors` |
   | headless LSP | `wowlua_ls check .` | 0 errors and no new warnings above the README baseline; exit 1 is normal while baseline warnings exist |
   | Extras harness | `bash TacoTip_Extras/Tests/harness/run_all.sh` | `TOTAL 42 invocations: 42 passed, 0 failed` |
   | root package | `bash Tools/verify_release.sh --worktree` | `verify_release: PASS` |
   | Extras package | `bash Tools/verify_release_extras.sh --worktree` | `verify_release_extras: PASS` |

   The LSP takes the **repository root as a directory**, so the invocation is `wowlua_ls check .` from `/home/sam/TacoTip-Gearscore-TBC`. Long gates (main harness, LSP) should run as a background job so progress is visible:
   ```bash
   node "$DSH_PROGRESS_CLI" run --task main-harness -- bash Tests/harness/run_all.sh
   node "$DSH_PROGRESS_CLI" run --task wowlua -- bash -c 'wowlua_ls check . 2>&1 | tail -3'
   ```
   If any gate is red, first isolate the failing family with one canonical single-client command (step 3), diagnose from the harness source and mocks (steps 4-8), then fix the pin or production code (step 6), prove it (step 2 or step 18), and re-run the whole matrix. Report the actual counts — 75/75, luacheck 0 warnings/0 errors, 42/42, both `PASS`, and the LSP exit code — never "all gates pass" without them. The Extras harness, both verifiers, luacheck, and the LSP gate are part of the matrix; skipping them is an incomplete run.

2. **Prove updated pins catch removed behaviour — temporary reintroduction, trapped restoration, then green.**
   When the change *removed* code (for example the v1.0.7 FOREVER per-appended-row bottom-pad reserve `wideBottomPad += linesToAddCount * (fontSize + 2)`), a green pin is not enough. Back up the shipped file, reintroduce only the removed behaviour, require the intended pin to fail, restore byte-identically, and re-green before the matrix.
   ```bash
   cd /home/sam/TacoTip-Gearscore-TBC
   set -euo pipefail
   test ! -e .tmp-red
   mkdir .tmp-red
   cp -p main.lua .tmp-red/main_fixed.lua
   cleanup() {
       cp -p .tmp-red/main_fixed.lua main.lua
       rm -rf .tmp-red
   }
   trap cleanup EXIT
   # Re-insert ONLY the removed behaviour into main.lua, marked NOT SHIPPED:
   #   -- RED-PROOF TEMPORARY RESERVE (not shipped)
   set +e
   lua5.1 Tests/harness/tooltip_test.lua 1 16001 FOREVER pipeline > .tmp-red/red.log 2>&1
   red_rc=$?
   set -e
   grep -E 'FAIL v1\.0\.4 wide_style|FAILED|PASS' .tmp-red/red.log | tail -8 || true
   if [ "$red_rc" -eq 0 ] || ! grep -q 'FAIL v1\.0\.4 wide_style' .tmp-red/red.log; then
       echo 'INVALID RED PROOF: the intended geometry pin did not fail' >&2
       exit 1
   fi
   cp -p .tmp-red/main_fixed.lua main.lua
   cmp -s main.lua .tmp-red/main_fixed.lua
   printf 'main.lua restored identically\n'
   lua5.1 Tests/harness/tooltip_test.lua 1 16001 FOREVER pipeline > .tmp-red/green.log 2>&1
   tail -1 .tmp-red/green.log                 # ALL 267 PASS
   cmp -s main.lua .tmp-red/main_fixed.lua
   git diff --stat -- main.lua                 # only the intended fix; no red-proof block left
   cleanup
   trap - EXIT
   test ! -e .tmp-red
   ```
   The red run must show the concrete diagnostic of the pin guarding the behaviour, for example:
   ```
   FAIL v1.0.4 wide_style: default 12pt applies base bottom padding bottom=18
   FAIL v1.0.4 wide_style: 16pt font scales bottom padding to base bottom=24
   FAIL v1.0.4 wide_style: OnShow restores bottom padding after Blizzard ClearPadding ...
   ```
   Quote the failing values (for example `bottom=18 expectedBottom=4`) and the number of failing pins. A nonzero exit caused by an unrelated error is not a valid red proof. Only after the shipped file is restored, `cmp` confirms identical bytes, and the targeted harness is green again may the full matrix start. Never run full gates with the temporary block in the tree.

3. **Invoke `tooltip_test.lua` with the canonical arguments, never a bare family.**
   `Tests/harness/run_all.sh:153-157` invokes it as `<mockArity> <interface> <family> [pipeline]`:

   | family | invocation |
   | :--- | :--- |
   | CLASSIC_ERA | `lua5.1 Tests/harness/tooltip_test.lua 2 11509 CLASSIC_ERA` |
   | TBC_ANNIV | `lua5.1 Tests/harness/tooltip_test.lua 5 20506 TBC_ANNIV` |
   | TITANFORGE | `lua5.1 Tests/harness/tooltip_test.lua 11 38002 TITANFORGE` |
   | FOREVER | `lua5.1 Tests/harness/tooltip_test.lua 1 16001 FOREVER pipeline` |
   | RETAIL | `lua5.1 Tests/harness/tooltip_test.lua 1 120105 RETAIL pipeline` |

   Confirm the exact argv before running by grepping the driver:
   ```bash
   grep -n 'tooltip_test' Tests/harness/run_all.sh
   ```
   A bare `... tooltip_test.lua FOREVER` dies with `bad argument #2 to '?' (string expected, got nil)` — that is a wrong invocation, not a product failure.

4. **Read the harness `SetPoint`/`GetPoint` mock before trusting an anchor pin.**
   Locate both mocks and read the block:
   ```bash
   grep -n 'w.SetPoint = function\|w.GetPoint = function\|SetPoint = function' Tests/harness/tooltip_test.lua | head -5
   ```
   The harness `SetPoint` mock **appends** an anchor entry; it does not replace the previous one (the live engine replaces). Index 1 is therefore the creation-time anchor, not the current layout. Any pin that anchors a frame and then reads anchor index 1 is reading stale state.

5. **Read the most recent `TOPLEFT` anchor, not the creation-time one.**
   Scan the recorded anchors and keep the last `TOPLEFT` (adapt the exact indices/return shape to the `GetPoint` mock found in step 4 — it is index-driven):
   ```lua
   local bar = REALG.TacoTipPowerBar
   local function anchorY()
       if (not bar or type(bar.GetPoint) ~= "function") then return nil end
       -- The harness SetPoint APPENDS (the engine replaces), so the first
       -- entry is the creation-time anchor: keep the latest TOPLEFT.
       local y
       for i = 1, 8 do
           local ok, p, _rel, _rp, _ox, oy = pcall(bar.GetPoint, bar, i)
           if (not ok or p == nil) then break end
           if (p == "TOPLEFT") then y = oy end
       end
       return y
   end
   ```
   TODO: verify the mock's real return arity at the line found in step 4 before shipping the loop. For the power-bar geometry matrix, assert `y == -9` for wide+health and compact+health, and `y == -1` for wide without health, always from the latest `TOPLEFT`.

6. **Update a failing pin to the intended behaviour instead of reverting the code.**
   - When a geometry pin fails because the behaviour intentionally changed, split the pin into the cases that now exist rather than restoring old code. Example (v1.0.7 FOREVER wide pad): one check for *no power bar → base pad only* and one for *power bar on → appended Pawn/iLvl rows fit inside the border*. The base wide pad stays unconditional; the row reserve applies only while the bar is drawn.
   - Do not weaken, delete, or blindly retune an assertion to make it pass. Prove the expectation from the code path changed, and prove the split pin catches the old code (step 2).
   - If a pin fails on **all five clients at once**, suspect the pin/harness (steps 4-5 and 8) before the addon — a shared mock mechanic is the usual cause.
   - Check whether the committed code was already correct before "fixing" it: `git diff --stat -- main.lua` (empty output means the tree matches the commit).

7. **Mock and restore client-state globals around a pin.**
   Save, override, then restore every global and config field the pin touched:
   ```lua
   local CFG = REALG.TacoTipConfig
   local prevShowPower = CFG.show_power_bar
   CFG.show_power_bar = true
   local savedUnitPowerMax = REALG.UnitPowerMax
   rawset(REALG, "UnitPowerMax", function() return 100 end)
   -- ... run the checks ...
   rawset(REALG, "UnitPowerMax", savedUnitPowerMax)
   CFG.show_power_bar = prevShowPower
   ```
   Use `rawset(REALG, ...)` for globals so wowlua_ls does not report an undeclared-field diagnostic (`REALG = _G` is defined at the top of `tooltip_test.lua`). Read `CFG` freshly (`REALG.TacoTipConfig`) at the point of use rather than caching it once.

8. **Model an absent client method with a non-function sentinel, then prove the fallback branch ran.**
   A mocked frame commonly supplies methods through a metatable. Assigning `GT.IsUnit = nil` removes the raw key and lets `__index` supply the mock method again, so the test still takes the wrong branch. Use a raw non-function value such as `false` to shadow the metatable:
   ```lua
   local GT = GameTooltip
   local savedIsUnit, savedGetUnit = GT.IsUnit, GT.GetUnit
   GT.IsUnit = false -- Forever exposes no usable Lua-side GameTooltip:IsUnit
   -- Keep or install the existing pin's GetUnit answer: it must return the
   -- harness's secret unit token before the helper/fallback decision.
   -- ... invoke the real UPDATE_MOUSEOVER_UNIT path ...
   GT.IsUnit, GT.GetUnit = savedIsUnit, savedGetUnit
   ```
   For the secret-token regression:
   - Establish the secret token through the mocked `GetUnit` **before** the helper or event-branch decision; do not replace it with a normal player string.
   - Assert in the harness's existing check style that `type(GT.IsUnit) ~= "function"`, proving the sentinel survived the metatable.
   - Invoke the actual event/fallback path, not only an unrelated helper. Require its existing branch/guard counter to increase (for example `TT.ev.tooltipIsMouseoverGuarded`) and require the secret-safety diagnostic to show no direct secret comparison. A final visual result alone does not prove branch execution.
   - On pre-fix code, require the concrete intended-pin failure, such as `FAIL D1b: a secret unit token is established as secret before any decision secretChecks=0`. On fixed code, require the pin and suite to pass (the observed fixed run was `ALL 267 PASS`). Use the real pre-fix procedure in step 18.
   - Restore both methods and every touched config/global in teardown. Do not compare, stringify, or coerce the secret token directly.

9. **Clear a shadowing diagnostic by renaming, never by suppressing it.**
   A re-used local name in a copied pin raises a shadowing diagnostic naming the variable and line. Rename the new local (`basePad` → `geoBasePad`) and re-run `wowlua_ls check .` from the repository root. Never add a suppression comment or disable a diagnostic to pass the gate.

10. **Verify a new pin on all five clients, then lint and run the full suite.**
    ```bash
    for c in "2 11509 CLASSIC_ERA" "5 20506 TBC_ANNIV" "11 38002 TITANFORGE" "1 16001 FOREVER pipeline" "1 120105 RETAIL pipeline"; do
        printf '%-28s ' "$c"
        lua5.1 Tests/harness/tooltip_test.lua $c 2>&1 | grep -c 'FAIL'
    done
    luacheck .
    ```
    Every client line must print `0`, and luacheck must report 0 warnings/0 errors. Then run the gates from step 1 again (`wowlua_ls check .` → 0 errors and baseline held, `run_all.sh` → 75/75). Confirm the new checks appear on every family, not only FOREVER.

11. **Avoid static-analysis warnings when mocking globals.**
    - Never add a suppression comment for field mutations on globals.
    - Mock a method with dynamic table access, then restore it:
      ```lua
      local originalGetUnit = GameTooltip.GetUnit
      GameTooltip["GetUnit"] = function() return "TestPlayer", "mouseover" end
      -- teardown
      GameTooltip["GetUnit"] = originalGetUnit
      ```

12. **Mock top-level global functions with WoWUnit.**
    ```lua
    Replace("GetGuildInfo", function(unit)
        if (unit == "player") then return "TestGuild", "Rank 5", 5 end
        return nil
    end)
    ```
    Always call `ClearReplaces()` at the end of the test.

13. **Use the local `pc` pcall wrapper for risky UI calls.**
    ```lua
    local ok = pc(GameTooltip.SetUnit, GameTooltip, "player")
    IsTrue(ok, "SetUnit(player) did not error")
    ```

14. **Assert UI state by invoking hooks and inspecting rendered lines.**
    ```lua
    local script = GameTooltip:GetScript("OnTooltipSetUnit")
    local ok = pc(script, GameTooltip)
    ```
    Inspect global text lines such as `_G.GameTooltipTextLeft2` to verify rendered output.

15. **Mock a global that main.lua captured at load time using mutable indirection.**
    - Define the table field before `main.lua` loads so the captured function reads mutable state instead of a fixed value:
      ```lua
      REALG.C_Map = {
          GetBestMapForUnit = function(u)
              return REALG.__bestMapForUnit and REALG.__bestMapForUnit(u) or nil
          end,
          GetMapInfo = function(id)
              return REALG.__mapInfo and REALG.__mapInfo(id) or nil
          end,
      }
      ```
    - After load, change answers per unit by assigning the state functions, not by replacing the table field:
      ```lua
      local ZONE_MAP = { player = 84, party1 = 84 }
      REALG.__bestMapForUnit = function(u) return ZONE_MAP[u] end
      REALG.__mapInfo = function(mapID)
          if (mapID == 84) then return { name = "Elwynn Forest" } end
          return nil
      end
      ```
    - Simulate "client cannot answer" by setting `REALG.__bestMapForUnit = nil`.
    - Save and restore `REALG.__bestMapForUnit` and `REALG.__mapInfo` around the pin.

16. **Extract and call `TooltipDataProcessor` post-call functions by their record shape.**
    - Registered records are `{ typ = ..., fn = ... }`.
    - Assign the function itself, then call it directly:
      ```lua
      local itemPost
      for _, rec in STD.ipairs(POSTCALLS) do
          if (rec.typ == REALG.Enum.TooltipDataType.Item) then itemPost = rec.fn end
      end
      local okLoot = STD.pcall(itemPost, GT, { hyperlink = GEAR_LINK })
      ```
    - Do not write `itemPost.fn`; `rec.fn` is already the function.
    - When using a whole record, call `POSTCALLS[1].fn(GT, payload)`.

17. **Use the string helper that exists in the harness being edited.**
    - Forever harness pins use `STD.string.find` and `STD.string.gsub`.
    - Shared harness pins use `string.find` and `string.gsub` (or `STD.string.*` where `STD` is in scope).
    - `STD.gsub` is not defined in either harness.

18. **Require test-driven verification and an honest pre-fix red proof.**
    - Run the smallest relevant harness before editing behaviour; the failing pin defines the expected behaviour. Fix production code to satisfy the test. Do not weaken, bypass, or rewrite tests merely to match old code.
    - For a new pin describing behaviour the tree does not yet have, first identify the exact pre-fix source and inspect how the target harness loads `main.lua`:
      ```bash
      grep -nE 'TACOTIP_MAIN_OVERRIDE|MAIN_PATH|loadfile|dofile' Tests/harness/tooltip_test.lua Tests/harness/forever_tooltip_test.lua
      ```
    - **Prove an override is live before using it as evidence.** A variable name in a command, a grep hit, or a green summary is not proof. Read the actual load expression, then run a throwaway override containing an unmistakable load-only marker/error and require that marker to appear before test results. If the marker is absent, the harness ignores the override or resolves another path; label the run invalid and do not report it as red or green proof.
    - The observed shared `Tests/harness/tooltip_test.lua` does **not** consume `TACOTIP_MAIN_OVERRIDE`. Setting it produced the same passing summary as the fixed tree, so that run proved nothing. Override support is harness-specific; never assume it from another harness.
    - When the override is unsupported, unset it and use a backup plus `EXIT` trap. This example temporarily loads HEAD because the fix is uncommitted; use HEAD only when it is genuinely the pre-fix implementation. Replace `D1b` with the new pin's exact ID.
      ```bash
      cd /home/sam/TacoTip-Gearscore-TBC
      set -euo pipefail
      unset TACOTIP_MAIN_OVERRIDE TACOTIP_LIB_OVERRIDE
      test ! -e .tmp-red
      mkdir .tmp-red
      cp -p main.lua .tmp-red/main_fixed.lua
      cleanup() {
          cp -p .tmp-red/main_fixed.lua main.lua
          rm -rf .tmp-red
      }
      trap cleanup EXIT
      git show HEAD:main.lua > .tmp-red/main_head.lua
      cp .tmp-red/main_head.lua main.lua
      pin='D1b'
      set +e
      lua5.1 Tests/harness/tooltip_test.lua 1 16001 FOREVER pipeline > .tmp-red/pre-fix.log 2>&1
      red_rc=$?
      set -e
      grep -E "$pin|FAILED|PASS" .tmp-red/pre-fix.log | tail -8 || true
      if [ "$red_rc" -eq 0 ] || ! grep -q "FAIL $pin" .tmp-red/pre-fix.log; then
          echo 'INVALID RED PROOF: pre-fix code did not fail the intended pin' >&2
          exit 1
      fi
      cp -p .tmp-red/main_fixed.lua main.lua
      cmp -s main.lua .tmp-red/main_fixed.lua
      printf 'main.lua restored identically\n'
      lua5.1 Tests/harness/tooltip_test.lua 1 16001 FOREVER pipeline > .tmp-red/fixed.log 2>&1
      tail -6 .tmp-red/fixed.log
      cmp -s main.lua .tmp-red/main_fixed.lua
      git diff --stat -- main.lua
      cleanup
      trap - EXIT
      test ! -e .tmp-red
      ```
      The evidence-producing shape was: pre-fix `FAIL D1b ... secretChecks=0` with `2/267 FAILED`, `main.lua restored identically`, then fixed `ALL 267 PASS`. Quote the actual pin text and counts from the current run; do not reuse numbers blindly. The trap must restore even on interruption or an invalid proof, and `cmp` must pass before the fixed run and after it.
    - For behaviour that was *removed*, use the backup-and-reintroduce proof in step 2 instead; the shipped `main.lua` is the only production file that changes and is restored from the backup.
    - Only a harness whose override path and load-only probe were proven live may use an override for a red run. Unset every override and re-run the shipped tree afterward. Gates must always load the shipped tree; leave no `TACOTIP_MAIN_OVERRIDE`, `TACOTIP_LIB_OVERRIDE`, temporary override file, red-proof block, edited gate, or scratch directory.

19. **Keep `InitInspectFrame` one-shot until `pcall` succeeds.**
    - `TT:InitInspectFrame()` must not clear `TT.InitInspectFrame` before `guardBlizzardInspectGuildFrame()` or before hook installation. It installs hooks and returns `true` only after success:
      ```lua
      function TT:InitInspectFrame()
          guardBlizzardInspectGuildFrame()
          InspectPaperDollFrame:HookScript("OnShow", TT.RefreshInspectFrame)
          InspectFrame:HookScript("OnHide", function()
              InspectGearScore:Hide()
              InspectAvgItemLvl:Hide()
          end)
          return true
      end
      ```
    - Both caller arms must call it through `pcall` and clear the one-shot only when the boolean result is `true`:
      ```lua
      if (type(TT.InitInspectFrame) == "function" and InspectModelFrame and InspectPaperDollFrame) then
          local okInit, didInit = pcall(TT.InitInspectFrame, TT)
          if (okInit and didInit == true) then
              TT.InitInspectFrame = nil
          end
      end
      ```
    - `RefreshInspectFrame` may invoke the captured one-shot, but must clear it only after that call returns `true`:
      ```lua
      local initInspectFrame = TT.InitInspectFrame
      if (type(initInspectFrame) == "function") then
          if (not initInspectFrame(TT)) then
              return
          end
          TT.InitInspectFrame = nil
      end
      ```
    - Tests that exercise the install path must re-arm `TT.InitInspectFrame` with the saved one-shot before invoking the `ADDON_LOADED` handler, because a previously successful run has consumed it.
    - The pane mock must return a frame object from `CreateFrame`, and that object must expose `HookScript`:
      ```lua
      f.CreateFrame = function(_, kind, name, parent)
          local frame = newFrame(kind, name, parent)
          frame.HookScript = function(self, eventName, handler)
              self.__hooks = self.__hooks or {}
              self.__hooks[eventName] = handler
              return self
          end
          return frame
      end
      ```
    - Pane anchor-hook presence tests require data fields such as `parent.action`, `parent.spellId`, and `owner.unit` to read `nil`, not no-op functions:
      ```lua
      local absentDataFields = { action = true, spellId = true, unit = true }
      setmetatable(frame, {
          __index = function(_, key)
              if (absentDataFields[key]) then return nil end
              -- other mock fields
          end,
      })
      ```

20. **Restore unauthorized `main.lua` edits without git.**
    - Never use `git checkout`, `git reset`, `git revert`, or a broad file rewrite to undo an unauthorized change. The controlled red-proof procedures above are not a license to restore unrelated work this way.
    - Read the exact changed hunks with line ranges before editing.
    - Edit only the changed lines, preserving all unrelated code.
    - Restore the one-shot contract: no self-clear at function entry, `pcall` plus boolean check in both init arms, and clearing only after success.
    - Verify against tests, not against old files or memory.
    - Report the restored locations and their restored behavior.

21. **Sync the docs and the desk journal to the behaviour change.**
    - Grep for every doc claim that describes the removed behaviour before writing anything:
      ```bash
      grep -n "count-driven bottom pad\|count-driven pad\|rows below the border" CHANGELOG.md README.md
      ```
    - Rewrite only those claims in `CHANGELOG.md` and `README.md` so they describe the shipped behaviour; do not restyle unrelated sections.
    - Grep the code for stale comments or constants that still name the removed mechanism, and clean up only the leftovers your change orphaned:
      ```bash
      grep -n "linesToAddCount \*\|fontSize + 2" main.lua options.lua | head
      ```
    - Both verifiers only check file presence, so doc drift will not fail them — the grep is the gate.
    - Append a desk journal entry (most recently active desk under `desks/*/journal.md`) recording symptom, fix, the red-proof numbers, and the next step; note that nothing is committed (the operator commits on request).
    - Re-run `bash Tools/verify_release.sh --worktree` and `bash Tools/verify_release_extras.sh --worktree` after the doc edits, since README/CHANGELOG ship in both packages.

## Pitfalls

- A code edit handed back without the full matrix is unfinished: luacheck 0 warnings/0 errors, `wowlua_ls check .` 0 errors with the README warning baseline held, `run_all.sh` 75/75, Extras 42/42, both verifiers `PASS`, and the LSP exit code all have to be seen on the shipped tree — report the numbers, not "all green".
- `wowlua_ls check main.lua` fails with `[ERROR wowlua_ls::cli::check] Not a directory: /home/sam/TacoTip-Gearscore-TBC/main.lua`. The headless check takes a **directory**: run `wowlua_ls check .` from the repo root, and never bake the `Not a directory` failure into the report as a code diagnostic.
- `lsp_diagnostics` may fail because no language server is configured for `main.lua`; the project gate is `wowlua_ls check .` on the repository root, and that tool failure is not a code diagnostic.
- `lua5.1 Tests/harness/tooltip_test.lua FOREVER` fails with `bad argument #2 to '?' (string expected, got nil)`; the family is the third argument — use the canonical `<mockArity> <interface> <family> [pipeline]` form from step 3, read out of `run_all.sh`.
- Setting `GT.IsUnit = nil` does not simulate a missing method when the mock has an `__index` method table: nil removes the raw key and the metatable supplies `IsUnit` again. Use `false` or another non-function sentinel and assert its type.
- A missing-method pin can pass while exercising the wrong branch. Establish the secret token first, invoke the real fallback/event path, and require the guard/branch counter to increase; `secretChecks=0` means the intended branch was not exercised.
- Do not make the no-`IsUnit` test green by restoring a callable mock method, and never compare or coerce the secret token directly. An unguarded call against the non-function sentinel is a legitimate pre-fix failure.
- `TACOTIP_MAIN_OVERRIDE` is not self-validating. The observed shared `tooltip_test.lua` ignores it, so its passing output was a false proof. Inspect the loader and require an override-only load marker before treating any override run as evidence.
- A red proof without a backup and `EXIT` trap, or full gates run while a temporary old/buggy `main.lua` is loaded, invalidates acceptance. Restore from the backup, confirm byte identity with `cmp`, re-green the targeted pin, remove scratch, then start the matrix.
- A nonzero harness exit is insufficient: require the intended pin's concrete `FAIL` text. Quote values such as `bottom=18 expectedBottom=4` or `secretChecks=0` and the failure count.
- A "red proof" that edits the shipped gate, leaves an override exported, relies on an ignored override, leaves `/tmp/main_fixed.lua` as the loaded source, or leaves `.tmp-red` behind proves nothing about the shipped tree.
- The harness `SetPoint` mock appends anchors instead of replacing them, so the creation-time anchor sits at index 1. A power-bar pin that reads the first anchor reports the wrong `y` and fails on every client until it reads the latest `TOPLEFT`.
- A pin that goes red on all five clients at once is almost always a harness/mock assumption, not five simultaneous addon defects — isolate one client and inspect the mock before touching `main.lua`.
- Do not "fix" a red geometry pin by reverting the intended behaviour change; split it into the no-bar and bar-on cases. Check `git diff --stat -- main.lua` first — if it is empty, the committed code is what the pin must describe.
- `CFG.show_power_bar` and `REALG.UnitPowerMax` left overridden leak into later pins; restore both in teardown, and use `rawset(REALG, ...)`/dynamic indexing so wowlua_ls stays quiet.
- Re-using a local name in a copied pin raises a shadowing diagnostic; rename it (`basePad` → `geoBasePad`) rather than suppressing the warning.
- `REALG.C_Map` field replacement after `main.lua` has loaded does not change what the addon calls; use `REALG.__bestMapForUnit` indirection instead.
- `STD.gsub` does not exist; use `STD.string.gsub` in Forever pins or `string.gsub` in shared pins.
- `itemPost` extracted from `POSTCALLS` is already `rec.fn`; calling `itemPost.fn` fails with "attempt to index ... (a function value)".
- Leaving `CHANGELOG.md`/`README.md` describing the removed mechanism is unfinished work, and the verifiers will not catch it — they only check that the files exist.
- Restore every mocked global, method, map state function, owner, and unit in teardown to avoid cross-pin state pollution.
- Do not clear `TT.InitInspectFrame` at function entry; a failed first attempt must remain callable.
- Do not treat `pcall` success as initialization success unless the returned boolean is `true`.
- Do not mock pane data fields as no-op functions; anchor hook presence tests treat functions as truthy.
- `CreateFrame` must return an object exposing `HookScript`; otherwise init fails with "attempt to call method 'HookScript' (a nil value)".
- For unauthorized `main.lua` edits, do not use any git restore command; read exact hunks and hand-edit only the changed lines, then verify with tests.

## Verification

```bash
cd /home/sam/TacoTip-Gearscore-TBC
unset TACOTIP_MAIN_OVERRIDE TACOTIP_LIB_OVERRIDE

# 1. Targeted checks, including the missing-method pin and pane mocks
luacheck main.lua Tests/harness/tooltip_test.lua 2>&1 | tail -4
lua5.1 Tests/harness/batch8_pane_test.lua 2 11509 CLASSIC_ERA
lua5.1 Tests/harness/forever_tooltip_test.lua
lua5.1 Tests/harness/tooltip_test.lua 1 16001 FOREVER pipeline
lua5.1 Tests/harness/tooltip_test.lua 1 120105 RETAIL pipeline

# 2. Full gate matrix on the restored shipped tree
bash Tests/harness/run_all.sh                   # TOTAL 75 invocations: 75 passed, 0 failed
luacheck .                                      # Total: 0 warnings / 0 errors
timeout 240 wowlua_ls check . 2>&1 | tail -3     # no [ERROR] lines; record exit status
wowlua_ls check .                               # 0 errors, README warning baseline held
bash TacoTip_Extras/Tests/harness/run_all.sh     # TOTAL 42 invocations: 42 passed, 0 failed
bash Tools/verify_release.sh --worktree          # verify_release: PASS
bash Tools/verify_release_extras.sh --worktree   # verify_release_extras: PASS

# 3. Documentation leftovers
 grep -n "count-driven bottom pad\|count-driven pad\|rows below the border" CHANGELOG.md README.md
 grep -n "linesToAddCount \*\|fontSize + 2" main.lua options.lua | head
```

Before accepting the run, confirm all of the following:

- A new pin has a real pre-fix failure and fixed-tree pass from step 18. The old-code log names the intended pin and concrete values; the fixed run passes; `main.lua restored identically` follows successful `cmp` checks; scratch is gone. An ignored-override run is explicitly invalid, never quoted as proof.
- A removed-behaviour pin has the step 2 reintroduction proof: the shipped file was backed up first, only the removed behaviour was temporarily restored, the affected pin failed with concrete output, and the shipped file was restored and green before the matrix.
- The no-`IsUnit` pin uses a non-function sentinel, establishes the secret token before the decision, proves the guarded fallback counter increased without direct secret comparison, and restores both mocked methods.
- Every client family from step 3 is green; the power-bar pin reads the latest `TOPLEFT` and covers wide+health `-9`, compact+health `-9`, and wide-without-health `-1`.
- `wowlua_ls check .` reports 0 errors with no new warnings above the README baseline. It exits 1 while baseline warnings exist, so record the actual exit code and diagnostics; `wowlua_ls check <file>.lua` is never used because the command takes a directory.
- The main harness is 75/75, luacheck is 0 warnings/0 errors, and Extras is 42/42; both `--worktree` verifiers print `PASS`; all 9 batch8 pane checks pass; Forever pins and the shared FOREVER tooltip harness pass with no guild-guard regressions.
- CHANGELOG/README no longer describe the removed behaviour and the desk journal records the change.
- No temporary override, red-proof block, `.tmp-red`, `/tmp` backup, or edited gate remains in the shipped tree.
- `InitInspectFrame` remains callable after a failed registration attempt and is cleared only after a successful boolean result.
