---
name: wow-api-auditor
description: Verifies Blizzard WoW API signatures, generated-documentation entries, presence, return shapes, argument taint classifications, secret-value annotations and cross-client gating across Classic Era, Anniversary, Titan, Forever and Live using read-only origin/<branch> reads of the local FrameXML checkout, including a blocking return-shape-first gate that establishes every Unit*/item call's nilable, MayReturnNothing, scalar or multi-return shape and ConditionalSecret fields at its documentation pin before the value is used, treats nilability and secrecy as independent, and trusts the pin over any hand-written allow-list (UnitName is AllowedWhenTainted with a secret-string return, UnitNameUnmodified is the untainted variant), plus secret-value power-bar handling, combat-restricted aura tooltip passthrough, awk Name-to-close range reads for nested generated docs, and Forever ClassTalentsFrame/PlayerSpells inspect paths.
whenToUse: Use when you need to confirm an API's signature, return shape, generated-documentation entry, availability, secret annotation, or aura tooltip passthrough behavior differs across WoW client families; to trace Forever inspect/trait-config paths (ClassTalentsFrame RefreshConfigID, PlayerSpells inspectUnit, INSPECT_TRAIT_CONFIG_ID/TraitConsts, TraitConfigInfo); when grep -A truncates or returns no output for nested documentation blocks and an awk Name-to-close range read is needed; to audit addon code for unsafe secret/combat handling and direct protected-function calls (CanInspect, CheckInteractDistance); to fix or audit the tooltip power bar that shows when UnitPowerMax/UnitPower are secret values on Forever/Live; to verify that issecretvalue, canaccessvalue, and canaccesstable are present and ungated on all five client families before using them without client guards; when harness and release-gate evidence is required before allowing unconditional use; when auditing or reviewing addon diffs for secret-value return-shape correctness and a blocking pass/fail verdict is required; when a Unit*/item call's argument taint class or return shape must be established at the documentation pin before use, including UnitName versus UnitNameUnmodified; when a WoW tooltip/backdrop/visual change is proposed and the lifecycle (reset event, existing handler, its installer, target-frame coverage, ordering, content exclusions) must be traced read-only before any edit, because API evidence alone never authorizes a new script hook or repaint machinery; or when luacheck reports W113 for issecretvalue, without mutating the checkout.
---

# WoW API Auditor Skill

Use this skill whenever you need to verify how a Blizzard API function works, what its signature and return shape are, whether it is present or behaves differently across the five supported client families (Classic Era, Anniversary, Titan, Forever, Live), whether it carries secret-value or combat-restriction annotations, whether addon code safely handles secret/combat aura tooltip text and protected Blizzard functions, or whether a power-bar gate is secret-safe when UnitPowerMax/UnitPower are secret values on Forever/Live. Every `Unit*`/item read is additionally gated on its documented return shape and argument taint class at the pin (step 5b) before the value is used or reviewed.

An API verdict is evidence about a signature, not permission to change addon architecture. When the work touches tooltip painting, backdrop colour, or any client-repainted visual, step 5c's lifecycle trace is mandatory and blocking **before** the first edit.

## Steps

1. **Locate the source repo (read-only).** The official Blizzard FrameXML checkout is at `/home/sam/wow-ui-source`. Never modify its working tree; all reads below use remote refs. Confirm cleanliness first:
   ```bash
   git -C /home/sam/wow-ui-source status --short
   ```

2. **Fix the branch set (five branches only).** Use these exact refs; do not substitute `origin/classic` or `origin/mainline`:
   - Classic Era: `origin/classic_era`
   - Anniversary: `origin/classic_anniversary`
   - Titan: `origin/classic_titan`
   - Forever: `origin/forever`
   - Live: `origin/live`

3. **Verify presence/absence across all five branches.** For an API name `API_NAME` (for example `NotifyInspect`), run a presence check against generated documentation on every branch:
   ```bash
   cd /home/sam/wow-ui-source
   for b in origin/classic_era origin/classic_anniversary origin/classic_titan origin/forever origin/live; do
     printf "%-28s " "$b"
     if git grep -q 'Name = "API_NAME"' "$b" -- '*Documentation.lua'; then echo PRESENT; else echo ABSENT; fi
   done
   ```

4. **Capture the exact documentation file path per branch.** For each branch where the API is present, record the path reported by `git grep -l` (strip the leading `<ref>:`):
   ```bash
   cd /home/sam/wow-ui-source
   for b in origin/classic_era origin/classic_anniversary origin/classic_titan origin/forever origin/live; do
     echo "== $b"
     git grep -l 'Name = "API_NAME"' "$b" -- '*Documentation.lua' | sed "s#^$b:##" || echo ABSENT
   done
   ```
   Cite these paths verbatim in the final report (e.g. `Interface/AddOns/Blizzard_APIDocumentationGenerated/PlayerScriptDocumentation.lua`).

5. **Read the signature block without checkout.** Use `git show <ref>:<path>` piped to `grep -A` (the block usually spans 20-30 lines):
   ```bash
   cd /home/sam/wow-ui-source
   git show origin/<branch>:Interface/AddOns/Blizzard_APIDocumentationGenerated/<DocFile>.lua \
     | grep -A24 'Name = "API_NAME"'
   ```
   Repeat for each branch; note argument/return differences (Nilable, Type, etc.).

5a. **Nested generated-doc extraction with awk range reads.** `grep -A` often truncates or returns no output for nested structures in `SpecializationInfoDocumentation.lua`, `SharedTraitsDocumentation.lua`, and `TraitConstantsDocumentation.lua`. Use `git show ... | awk` from the `Name = "..."` line to the matching close brace. Pick the close pattern that matches the nesting level (`/^\t\t},$/` for a function/structure entry, `/^ },$/` for the trailing block):
   ```bash
   cd /home/sam/wow-ui-source
   # Generic fallback when grep -A returns no output or truncates:
   git show origin/<branch>:Interface/AddOns/Blizzard_APIDocumentationGenerated/<DocFile>.lua \
     | awk '/Name = "API_NAME"/,/^\t\t},$/ {print}'

   # SpecializationInfo (Forever): full GetSpecialization, TalentInfoQuery, TalentInfoResult
   git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SpecializationInfoDocumentation.lua \
     | awk '/Name = "GetSpecialization"/,/^\t\t},$/ {print}'
   git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SpecializationInfoDocumentation.lua \
     | awk '/Name = "TalentInfoQuery"/,/^\t\t},$/ {print}'
   git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SpecializationInfoDocumentation.lua \
     | awk '/Name = "TalentInfoResult"/,/^\t\t},$/ {print}'

   # SharedTraits (Forever): config list and nested TraitConfigInfo
   git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua \
     | awk '/Name = "GetConfigsByType"/,/^\t\t},$/ {print}'
   git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua \
     | awk '/Name = "TraitConfigInfo"/,/^ },$/ {print}'
   # Call sites excluding generated documentation
   git grep -n 'GetConfigsByType\|GetConfigIDsBySpecID' origin/forever -- '*.lua' | grep -v Documentation
   ```
   GetConfigsByType records SecretArguments AllowedWhenUntainted, and the call-site grep names Blizzard_ClassTalentsFrame.lua:802 calling GetConfigIDsBySpecID. Report the full argument/return/field list from the awk output, not a truncated `grep -A` excerpt. `GetConfigsByType` takes `configType` and returns `configIDs`; `TraitConfigInfo` includes `ID`, `type`, `name`, `treeIDs`, and `usesSharedActionBars`. The Forever `GetSpecialization` block lists both `isInspect` and `isPet` among its arguments; report every argument Name verbatim (including those two) and the full return shape, and never present a reconstructed block — if the awk output is incomplete, re-run the range read and report what it actually shows. Copy every field Name verbatim and never normalize or rename fields: TalentInfoQuery lists groupIndex, isInspect, and tier. If you think you see talentGroup in the query, you are misreading the block, so re-extract with the awk range above and report what the output actually shows.

5b. **Return-shape-first gate (blocking, before any value is used).** For every `Unit*` or item call whose return reaches addon code, establish the return shape and argument classification at the exact documentation pin *before* the value is used or reviewed. Read the block as in steps 5/5a and record:

   - **Argument classification** — `SecretArguments = "AllowedWhenUntainted"` (a secret argument from addon code is refused immediately, because addon execution is tainted) vs `"AllowedWhenTainted"` (secret arguments accepted) vs no annotation.
   - **Return shape** — scalar (`bool`/`string`/`number`), `Nilable = true`, `MayReturnNothing = true` (the call may return fewer values than documented), multi-return order, and every per-value `ConditionalSecret`/`SecretWhen…`/`NeverSecret` flag.
   - **Secrecy is per value, not per call** — a `SecretWhen…` predicate on the function can coexist with plain returns, and a return can be secret conditionally; record which field is secret instead of labeling the whole call.

   Guard by shape, not by guess:
   ```lua
   -- Presence only: a nil test, never `v == nil` on the guard line.
   local value = UnitSomeCall(unit)
   if (type(value) == "nil") then
       return
   end
   ```
   ```lua
   -- MayReturnNothing / multi-return: ok-first. `ok == false` is a refused or
   -- erroring call; `ok == true` with a nil value is a documented absent return.
   local ok, className, classFile, classID = pcall(UnitClass, unit)
   if (not ok) then
       return
   end
   if (type(className) == "nil") then
       return
   end
   ```
   ```lua
   -- UnitInRaid returns a nilable raid index, not a bool.
   local raidIndex = UnitInRaid(unit)
   if (type(raidIndex) ~= "number") then
       return
   end
   ```
   - `type(v) == "string"` is not a secrecy test (a secret string still reports `"string"`); test `issecretvalue`/`canaccessvalue` separately after establishing presence.
   - `UnitClass` is the ok-first pattern above (`MayReturnNothing`); never destructure its returns without reading the `ok` flag first. `UnitInRaid` is a nilable index; never treat it as a boolean.

   **Verdicts are pass/fail.** A call whose shape and argument class are not established at the pin is a blocking failure, not a style note. Record one line per call: `file:line — call — pin path:line — SecretArguments — return shape — guard — PASS/FAIL`. A note such as "use exact names", "be careful", or "run before sign-off" is not a verdict.

   **The pin outranks every hand-written list.** If a governance note, an allow-list, or memory of the API disagrees with the generated documentation at the pin, re-read the pin and correct the list before the review continues; cite the pin `path:line` for the corrected claim. Worked example: `UnitName` is `AllowedWhenTainted` with a secret-string return at `UnitDocumentation.lua:2489` (under `Interface/AddOns/Blizzard_APIDocumentationGenerated/`); `UnitNameUnmodified` is the untainted variant (read its own block in the same file and cite the line before relying on it). A list that marks `UnitName` as `AllowedWhenUntainted` is wrong at the pin, and a review built on it misjudges both the argument rule and the secret-string return handling.

5c. **Before-edit lifecycle trace (blocking, read-only, for every tooltip/visual change).** Before touching addon code that paints, recolours, resizes, or otherwise styles a tooltip (backdrop/NineSlice centre colour, texture, font, scale), prove the mechanism end to end **read-only** and report it as a table. Nothing in steps 3-5 authorizes the edit: a documented `AllowedWhenTainted` signature or a working `SetVertexColor` call says the API is *legal*, not that a hook, repaint path, or architecture change is *approved*. Required trace, each row tied to `file:line` evidence from your own reads:

   a. **The reset event** — find the client code path that overwrites the visual, and the exact call that does it. Locate it in `wow-ui-source` with `git show`/`git grep` on the actual ref; never assert it from memory:
      ```bash
      cd /home/sam/wow-ui-source
      git grep -n 'SharedTooltip_SetBackdropStyle' origin/<branch> -- '*.lua'
      git show origin/<branch>:Interface/AddOns/Blizzard_SharedXML/Tooltips/SharedTooltipTemplates.lua | sed -n '40,70p'
      git grep -n 'GameTooltip_OnHide\|SetCenterColor' origin/<branch> -- '*.lua'
      ```
      Record which event fires the repaint (`OnHide` vs `OnShow` vs `OnTooltipCleared`) and the literal colour it writes.
   b. **The existing handler in the addon** — prove the handler you intend to use already exists and is called, rather than assuming it: `grep -n 'onTooltipShow\|OnShow' main.lua`, then read the body (`sed -n '<start>,<end>p' main.lua`).
   c. **Its installer and target-frame coverage** — trace the function that registers the hook, its call sites, and the actual frame list it loops over, and confirm the frame you care about (`GameTooltip`, plus any other tooltip frames) is in that list:
      ```bash
      grep -n 'registerTooltipVisualClearing\|tooltipFrame\|installTooltipHooks' main.lua
      sed -n '<frame-list-start>,<frame-list-end>p' main.lua
      ```
      "The addon already hooks OnShow" is only proven when the installer, its call site, and the frame table all show up in your own output.
   d. **Ordering** — establish that your write lands after the client's reset and before the frame is presented, naming the events in order. If the reset is on `OnHide` and the write on `OnShow`, say so and cite both.
   e. **Content exclusions** — for every exclusion you claim (item tooltips, non-unit tooltips, fading state), prove where the marker is **set** and where it is **cleared**, and that the set site covers all the content you are excluding:
      ```bash
      grep -n 'itemTooltip' main.lua
      sed -n '<set-site>p;<clear-site>p' main.lua
      ```
   f. **Placement** — show the inserted call sits above every early `return` in the handler (re-read the handler after insertion and check).

   Report the trace as a table of `Fact | Evidence (file:line)` rows **before** editing, then state plainly whether the change needs a new hook or can ride an existing one. If a row cannot be evidenced, do not edit — report the missing evidence and ask. A new script hook (`GameTooltip:HookScript("OnShow", ...)` or any other) is a separate architectural decision that needs explicit user approval; see step 8.

6. **Read implementation or call sites via `git show` / `git grep` on the ref.** Determine the client-specific source path first (paths differ by family), then read a section:
   ```bash
   cd /home/sam/wow-ui-source
   # Example: Item.lua differs by family
   git show origin/classic_era:Interface/AddOns/Blizzard_ObjectAPI/Classic/Item.lua | sed -n '260,285p'
   git show origin/forever:Interface/AddOns/Blizzard_ObjectAPI/Mainline/Item.lua | sed -n '1,60p'
   ```
   For unknown paths, locate them without checkout:
   ```bash
   git ls-tree -r --name-only origin/<branch> | grep -i '<FileName>'
   ```
   For cross-branch call-site searches:
   ```bash
   git grep -n 'API_NAME' origin/<branch> -- '*.lua'
   ```

6a. **Forever inspect/trait-config read chain.** Use read-only `git show`/`git grep` on `origin/forever` only (never Classic/Retail refs) to trace the inspect talent path:
   ```bash
   cd /home/sam/wow-ui-source

   # ClassTalentsFrame RefreshConfigID / inspect load path
   echo "=== ClassTalentsFrame RefreshConfigID ==="
   git show origin/forever:Interface/AddOns/Blizzard_PlayerSpells/ClassTalents/Blizzard_ClassTalentsFrame.lua | sed -n '875,905p'

   # PlayerSpells inspect setup
   echo "=== PlayerSpells inspect setup ==="
   git show origin/forever:Interface/AddOns/Blizzard_PlayerSpells/Blizzard_PlayerSpellsFrame.lua | grep -n -B6 -A25 "inspectUnit ="

   # INSPECT_TRAIT_CONFIG_ID definition and usages
   echo "=== INSPECT_TRAIT_CONFIG_ID occurrences ==="
   git grep -n "INSPECT_TRAIT_CONFIG_ID\|VIEW_TRAIT_CONFIG_ID" origin/forever -- '*.lua' | head -20

   # TraitConsts filtering (constants surface; excludes Constants.TraitConsts call sites)
   echo "=== TraitConsts in Constants ==="
   git grep -rn "TraitConsts" origin/forever -- '*.lua' | grep -v "Constants.TraitConsts" | head -10

   # TraitConsts documentation block
   echo "=== TraitConstantsDocumentation TraitConsts ==="
   git grep -n -A30 'Name = "TraitConsts"' origin/forever -- '*Documentation.lua'

   # TraitConfigInfo structure
   echo "=== TraitConfigInfo ==="
   git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua \
     | awk '/Name = "TraitConfigInfo"/,/^ },$/ {print}'
   ```
   Expected findings: `INSPECT_TRAIT_CONFIG_ID = -1` in `TraitConstantsDocumentation.lua` at line 352; `Blizzard_ClassTalentsFrame.lua:887` calls `self:SetConfigID(Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID, forceUpdate)` inside `RefreshConfigID`; `PlayerSpellsFrame.lua` sets `self.inspectUnit` and drives `GetInspectSpecialization`. Cite these paths/lines verbatim.

7. **Parallel branch comparison.** Run the same `git show ... | sed` / `grep -A` extraction for all five branches and compare outputs side by side; record behavioural deltas (e.g. an API absent on some branches, extra parameters, different return shapes). Do not rely on one branch as representative of the others.

8. **Apply findings.** Use only exact signatures, argument classifications and return shapes verified above (step 5b must have passed for every call before its value is used, and step 5c must be complete before any tooltip/visual edit) in codebase modifications. Do not guess parameters from wikis, which are often outdated. Report a table: branch -> PRESENT/ABSENT, documentation file path, signature/notes.

   **Scope discipline.** Touch only the files the user asked about. An audit never authorizes a second change surface: if you were asked about tooltip backdrop colour, item paths, aura paths, hooks you were not asked for, and unrelated files stay untouched. If a fix seems to need an item-path write or a new hook, stop and ask instead of adding it.

9. **Audit secret-value annotations.** For any API whose combat or restriction behavior matters, read the same generated documentation block and capture every annotation line, not only arguments and returns:
   ```bash
   cd /home/sam/wow-ui-source
   git show origin/<branch>:Interface/AddOns/Blizzard_APIDocumentationGenerated/<DocFile>.lua \
     | grep -A30 'Name = "API_NAME"' \
     | grep -E 'Secret|Requires|Protected|NeverSecret|MayReturnNothing|SecureHooksAllowed'
   ```
   Record at least these annotations when present: `SecretWhenUnitAuraRestricted`, `SecretArguments`, `RequiresUnitAuraAccess`, `NeverSecret`, `SecureHooksAllowed`, and any other `Secret...` key. Treat these annotations as part of the API contract and cite the exact branch/path where each was found. Keep each annotation tied to the return shape from step 5b: a `SecretWhen…` predicate and a `Nilable`/`MayReturnNothing` return are independent claims, and one neither implies nor excludes the other.

10. **Audit combat-restricted aura tooltip data.** Verify `C_TooltipInfo.GetUnitAura` on Forever and Live (it is absent on Classic Era, Anniversary, and Titan in this checkout):
    ```bash
    cd /home/sam/wow-ui-source
    for b in origin/forever origin/live; do
      echo "== $b"
      git show "$b":Interface/AddOns/Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua \
        | grep -A18 'Name = "GetUnitAura"'
    done
    ```
    The documentation reports `SecretWhenUnitAuraRestricted = true` and `SecretArguments = "AllowedWhenUntainted"`. Therefore, in combat the returned `TooltipData` text is a secret value. Audit rule: forward that text untouched; never compare it, lowercase it, search it, concatenate it for diagnostics, use it as a table key, cache/serialize it, or otherwise string-process it. Presence/absence must still be reported per branch (ABSENT on the Classic families).

11. **Audit direct protected-function calls.** Search addon Lua for direct calls to Blizzard protected/restricted functions such as `CanInspect` and `CheckInteractDistance`:
    ```bash
    grep -RInE 'CanInspect|CheckInteractDistance' --include='*.lua' .
    ```
    Run the grep from the addon repo root and paste each grep line verbatim into the report table (file:line, function, call form, client-family guard or skip). Never use placeholder text such as grep hits recorded verbatim in audit and never submit a table with no file:line entries; if grep returns no hits, state explicitly no hits with the command and working directory, and if the output is unavailable, re-run this step before reporting. A generic guard description without a tied call does not count as verified. A call is acceptable only when it is either guarded by a client-aware predicate (for example Forever/Retail skip or library guard) or intentionally limited to Classic clients. Do not leave an unguarded direct call on Forever or Retail.

12. **Audit unsafe tooltip predicates.** Search addon tooltip code for string operations on aura tooltip text:
    ```bash
    grep -RInE 'string\.(lower|upper|find|match|gsub|format)|text ==|== ""' --include='*.lua' .
    ```
    Any comparison or string processing of secret aura tooltip text is unsafe in combat. The required pattern is: validate type, test the secret/access state, and only then run the original detection logic inside a protected call:
    ```lua
    if (type(text) ~= "string") then
        return false
    end
    if (issecretvalue(text) or not canaccessvalue(text)) then
        -- Combat-restricted/secret: forward untouched; do not compare or process.
        return false
    end
    local ok, lowered = pcall(string.lower, text)
    if (not ok or type(lowered) ~= "string") then
        return false
    end
    -- Existing foreign-row detection runs here, unchanged, for ordinary text.
    ```
    This preserves the existing foreign-row detection behavior for ordinary non-secret text because the guard only short-circuits secret or inaccessible values; all other values follow the original path.

13. **Audit `/tt diag` distance reporting.** Locate the diagnostic implementation (search for `collectActiveUnitSection` or `CheckInteractDistance`). On Forever and Retail, do not invoke `CheckInteractDistance` directly; report it as protected/not applicable for that client. On Classic Era, Anniversary, and Titan, call it and report the resulting distance. Required shape:
    ```lua
    if (isForever or isRetail) then
        diagRow(s, "distance", "n/a (protected on this client)", "info")
    else
        local interactDist = fnCheckInteractDistance(activeUnit, 1)
        diagRow(s, "distance", tostring(interactDist), "info")
    end
    ```
    Verify that no `ADDON_ACTION_BLOCKED` error occurs during `/tt diag` on any client.

14. **Audit the secret-value power bar (UnitPowerMax/UnitPower) and gate on issecretvalue — Forever/Live pattern.** Use this when the tooltip power bar must show on Forever/Retail while UnitPowerMax/UnitPower are secret values, without breaking Classic Era.

    a. **Trace power APIs across all five branches.** List which power APIs exist per branch:
       ```bash
       cd /home/sam/wow-ui-source
       for b in origin/classic_era origin/classic_anniversary origin/classic_titan origin/forever origin/live; do
         echo "== $b"
         git grep -l 'Name = "UnitPowerMax"' "$b" -- '*Documentation.lua'
       done
       ```
       Also trace `UnitPower`, `UnitPowerType`, `UnitHealth`, and `UnitHealthMax` the same way. Record the exact documentation path per branch (for UnitPower* this is `Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua`).

    b. **Verify SecretWhen annotations across branches.** Read the full block for each power API on Forever and Live, and on Classic families for contrast:
       ```bash
       cd /home/sam/wow-ui-source
       git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua | grep -A24 'Name = "UnitPowerMax"'
       git show origin/live:Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua | grep -A24 'Name = "UnitPowerMax"'
       git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua | grep -A24 'Name = "UnitPower"'
       ```
       Expect `SecretWhenUnitPowerRestricted = true` and `SecretArguments = "AllowedWhenUntainted"` on Forever/Live. Check the StatusBar contract the same way so you know whether secret values may be passed through:
       ```bash
       git show origin/forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleStatusBarAPIDocumentation.lua | grep -A24 'Name = "SetValue"'
       git show origin/live:Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleStatusBarAPIDocumentation.lua | grep -A24 'Name = "SetMinMaxValues"'
       ```
       Report the annotations with branch and path; these are the root cause of any comparison crash/taint on Forever/Live.

    c. **Audit addon code for unsafe power comparisons.** Search for direct comparisons or arithmetic on power values before any secret check:
       ```bash
       grep -RInE 'UnitPowerMax|UnitPower\(' --include='*.lua' .
       grep -RInE 'maxPower *[><]=?|UnitPowerMax\(unit\) *>' --include='*.lua' .
       ```
       Flag any `UnitPowerMax(unit) > 0`, arithmetic, string conversion, logging, or table-key use on the value. Root cause pattern from evidence: the show gate compared a secret `UnitPowerMax` with `> 0`, which is unsafe on Forever/Live.

    d. **Implement the secret-safe helper, declare the global, and pass values uncompared to StatusBar.**
       Declare the Blizzard client global in the luacheck config that holds globals — never via `_G.issecretvalue` and never by defining your own global `issecretvalue`:
       ```lua
       read_globals = {
           -- existing entries...
           "issecretvalue",
       }
       ```
       In `.luacheckrc` add `"issecretvalue",` to the existing `read_globals` table (inspect with `grep -n 'read_globals.*issecretvalue' .luacheckrc` first). Then use `issecretvalue` directly. Short-circuit on secret before any comparison; the non-secret path keeps the existing `> 0` check and Classic behavior:
       ```lua
       local function tooltipUnitHasVisiblePower(unit)
           local maxPower = UnitPowerMax(unit)
           if (type(issecretvalue) == "function" and issecretvalue(maxPower)) then
               return true
           end
           return maxPower ~= nil and maxPower > 0
       end
       ```
       Pass secret values through to StatusBar without comparing, converting, or logging them. The StatusBar setters accept secret arguments (see step 14b); do not drop a secret value because it cannot be compared:
       ```lua
       bar:SetMinMaxValues(0, maxPower)
       bar:SetValue(curPower)
       ```
       Here `maxPower`/`curPower` are the raw values returned by `UnitPowerMax`/`UnitPower`, forwarded uncompared.

    e. **Pin with secret mocks and mutant red proof, then run the gates.** In `Tests/harness/tooltip_test.lua`, pin secret behavior: mock `issecretvalue` so secret sentinel values return true, assert the show gate returns true for secret `UnitPowerMax` and that the secret values reach the StatusBar setters without comparison. Then prove the pins bite with a mutant: temporarily replace the helper with `return UnitPowerMax(unit) > 0` and re-run — the FOREVER/RETAIL secret pins must fail (red). Restore the helper and re-run green. Record both runs. Run and expect exit 0:
       ```bash
       lua5.1 Tests/harness/tooltip_test.lua 1 16001 FOREVER pipeline
       lua5.1 Tests/harness/tooltip_test.lua 1 120105 RETAIL pipeline
       lua5.1 Tests/harness/tooltip_test.lua 2 11509 CLASSIC_ERA
       luacheck . -- expect Total: 0 warnings / 0 errors
       ```
       A bare `luacheck main.lua Tests/harness/tooltip_test.lua --codes` must not show `W113 accessing undefined variable 'issecretvalue'`; if it does, the `read_globals` declaration is missing — fix the declaration, do not reach for `_G.`.

15. **Cross-client verification of secret helpers before unconditional use.** Verify that `issecretvalue`, `canaccessvalue`, and `canaccesstable` are documented and callable on all five supported branches, and that the Classic families do not gate them with `SecretArguments` or `SecretWhen` annotations:
    ```bash
    cd /home/sam/wow-ui-source
    for b in origin/classic_era origin/classic_anniversary origin/classic_titan origin/forever origin/live; do
      doc="$b:Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameScriptDocumentation.lua"
      printf "%-24s " "$b"
      for fn in issecretvalue canaccessvalue canaccesstable; do
        printf "%s=%s " "$fn" "$(git show "$doc" | grep -c "Name = \"$fn\"")"
      done
      printf "SecretArguments=%s SecretWhen=%s\n" \
        "$(git show "$doc" | grep -c 'SecretArguments')" \
        "$(git show "$doc" | grep -c 'SecretWhen')"
    done
    ```
    Expected: each helper has count `1` on every branch. Classic Era, Anniversary, and Titan report `SecretArguments=0` and `SecretWhen=0`. Forever and Live report helper blocks with `AllowedWhenUntainted` gating and `SecretWhen` annotations. Then tie the gating to the helper itself rather than the whole documentation file:
    ```bash
    cd /home/sam/wow-ui-source
    for b in origin/classic_era origin/classic_anniversary origin/classic_titan origin/forever origin/live; do
      echo "== $b"
      doc="$b:Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameScriptDocumentation.lua"
      git show "$doc" | awk '/Name = "issecretvalue"/,/^\t\t},$/ {print}' | grep -E 'Name = |Secret|Arguments|Returns'
    done
    ```
    Do not declare the helpers usable without family gating from source presence alone; complete step 16 first.

16. **No family gating on secret helpers.** After confirming availability, inspect the addon helper definitions and their immediate guards:
    ```bash
    grep -n -B6 -A16 'function TT\.isSecretValue\|function TT\.tooltipDataReadable' main.lua
    ```
    The definitions must not be guarded by `isForever`, `isRetail`, `isClassic`, `isTitan`, or similar client-family predicates. A helper-definition excerpt containing such a guard is a failure. Then run focused gates and release verification; do not claim completion if any gate fails:
    ```bash
    cd /home/sam/TacoTip-Gearscore-TBC
    for fam in "2 11509 CLASSIC_ERA" "5 20506 TBC_ANNIV" "11 38002 TITANFORGE" "1 16001 FOREVER pipeline" "1 120105 RETAIL pipeline"; do
      lua5.1 Tests/harness/tooltip_test.lua $fam
    done
    lua5.1 Tests/harness/forever_tooltip_test.lua
    lua5.1 Tests/harness/font_test.lua
    LUA=lua5.1 bash Tests/harness/run_all.sh
    LUA=luajit bash Tests/harness/run_all.sh
    LUA=lua5.4 bash Tests/harness/run_all.sh
    luacheck .
    bash Tools/verify_release.sh --worktree
    ```
    Report exact pass/fail counts and any failing gate. Only state that `issecretvalue`, `canaccessvalue`, and `canaccesstable` may be used unconditionally after all of the above pass.

## Pitfalls

- **Never run `git checkout`.** It mutates the working tree and invalidates parallel branch reads. Always use `origin/<branch>:path` or `git grep <ref>`.
- **Branch-name drift.** This playbook uses `origin/live`, not `origin/mainline`, and the five named branches only. `origin/classic` is not part of this playbook.
- **Path drift by family.** `Item.lua` lives under `.../Classic/Item.lua` on classic_era/anniversary/titan but `.../Mainline/Item.lua` on forever/live. Verify with `git ls-tree` when unsure; do not assume a single path.
- **`git grep <ref>` syntax.** The ref must precede the `--` pathspec: `git grep -n 'PAT' origin/<branch> -- '*Documentation.lua'`. Reversing them fails or searches the working tree.
- **Generated docs are branch-specific.** A documentation file present on one branch may be absent or differently named on another; cite the path actually returned for that branch.
- **Absence is a result.** Report ABSENT explicitly per branch; never infer presence from another branch. `C_TooltipInfo.GetUnitAura` is absent on the Classic families.
- **Signature blocks are multi-line.** Use `-A20` or more; truncating hides Returns/Arguments and annotation differences.
- **A local `grep`/`cat` is not the pin.** A working-tree grep of `Blizzard_APIDocumentationGenerated` locates a file but does not satisfy steps 3-5: the evidence must be `git grep`/`git show` on the five remote refs, per branch, with the exact path. Reading the local checkout is a shortcut that flips results when the working tree sits on another branch.
- **`grep -A` can return no output or truncate nested docs.** For nested `SpecializationInfoDocumentation`, `SharedTraitsDocumentation`, and `TraitConstantsDocumentation` blocks, use the awk Name-to-close range reads in step 5a and cite the full block. The Forever `GetSpecialization` block includes both `isInspect` and `isPet`; if either is missing from your output, the extraction was truncated — re-run the awk range, never reconstruct the block from memory.
- **A hand-written allow-list is not a pin.** A short list once marked `UnitName` as `AllowedWhenUntainted`; at the pin it is `AllowedWhenTainted` with a secret-string return (`UnitDocumentation.lua:2489`), and `UnitNameUnmodified` is the untainted variant. Re-read the pin, cite `path:line`, and correct the list before review continues — never let a hand-written classification override the generated documentation.
- **Nilability and secrecy are independent.** `Nilable`/`MayReturnNothing` answer whether a value can be absent; `SecretWhen…`/`ConditionalSecret`/`NeverSecret` answer whether it can be secret. A secret value can be nil and a nil value can be secret, so each needs its own guard and one flag never proves the other.
- **Do not treat shape violations as style notes.** A review that says "use exact names" or defers to "run before sign-off" has issued no verdict. Each call needs a blocking PASS/FAIL tied to its pin path:line, its `SecretArguments`, its return shape and its shape-specific guard.
- **Do not guess multi-return shapes.** `UnitInRaid` returns a nilable index, not a bool; `UnitClass` may return nothing (`MayReturnNothing`), so read the `pcall` ok flag before any return and never destructure without it.
- **API legality is not edit authorization.** A documented `AllowedWhenTainted` signature (for example `SetVertexColor`) proves the call is permitted, nothing more. It does not authorize a new `HookScript`, a repaint path, or a change to where the addon paints. That is an architecture decision that needs explicit user approval.
- **Never edit a tooltip/visual before the step 5c trace is complete.** Editing first and tracing after is the failure mode this skill exists to prevent: an unproven hook was added to `main.lua` and reverted by the user. Trace `onTooltipShow`/its installer/frame list/order/content markers read-only, present the table, then edit.
- **"The addon already hooks OnShow" is a claim, not evidence.** Prove the installer function, its call site and the loop's frame table (`GameTooltip` in it) from your own `sed`/`grep` output. An enclosing-function name alone does not establish which frames receive the hook.
- **Do not assume an exclusion marker exists.** `state.itemTooltip` only excludes item tooltips if you have shown both where it is set (covering every item path) and where it is cleared on recycle. Otherwise the write can bleed into item content you were told not to touch.
- **Do not let a fix expand scope.** If the request is a tooltip visual and your change starts adding guards, hooks, or item-path writes, stop: you are no longer implementing the requested change. Revert the extra surface and ask.
- **Green gates are not acceptance.** A full harness (75/75), linter and package verifiers passing did not stop the user from restoring the published build. Complete evidence without approval does not ship either; state the gates as evidence, present the open decision, and let the user call it.
- **Do not combine the final gate matrix into one truncating command.** A single chained `run_all.sh; wowlua_ls check; verify_release.sh` invocation aborted twice with no result. Run each gate so its own exit status and tail are visible.
- **No placeholder audit tables.** A protected-call audit with placeholder text and no file:line entries, or a generic guard claim untied to any call, is a failed audit even when the prose sounds correct. If grep output is unavailable, re-run step 11 until every hit has a concrete file:line and a tied guard or skip.
- **Never paraphrase documentation field names.** Report groupIndex, tier, and all other field Names exactly as the awk output spells them; normalizing them to talentGroup or moving tier out of the query corrupts the contract.
- **Forever inspect paths are client-specific.** Use `Blizzard_PlayerSpells/ClassTalents/Blizzard_ClassTalentsFrame.lua` and `Blizzard_PlayerSpells/Blizzard_PlayerSpellsFrame.lua` on `origin/forever`; do not substitute Classic or Retail paths or refs.
- **Working tree may sit on classic_era.** Local files reflect only that branch; never treat them as evidence for other branches.
- **Secret text is not comparable.** Expressions such as `text == ""`, `text == nil` only after a type check, `string.lower(text)`, `string.find`, concatenation, logging, or table-key use can crash or taint in combat. Guard with `issecretvalue`/`canaccessvalue` before any operation.
- **pcall is not a substitute for a secret guard.** Use the guard first; use `pcall` as defense in depth around the original string operation.
- **Do not forward transformed secret text.** If a value is secret or inaccessible, pass the original value through unchanged; do not normalize, trim, or annotate it.
- **Protected calls are client-specific.** `CanInspect` and `CheckInteractDistance` restrictions differ between Classic families and Forever/Retail. Do not assume a function safe on one client is safe on another.
- **Do not call protected functions from diagnostics on restricted clients.** On Forever/Retail, report them as protected/not applicable instead of invoking them.
- **Do not weaken foreign-row detection.** The secret guard must short-circuit only secret or inaccessible values; ordinary text must still run the existing detection logic.
- **Do not dodge luacheck W113 with `_G.issecretvalue`.** W113 means `issecretvalue` is missing from `.luacheckrc` `read_globals`. Declare it there and call it directly; `_G.` indirection hides the missing declaration and draws user corrections.
- **Do not define a global `issecretvalue` yourself.** It is a Blizzard client global, not something the add-on creates. Declaring it in `read_globals` is the only correct fix.
- **Do not compare `UnitPowerMax` with `> 0` before checking secrecy.** On Forever/Live the value is secret when the unit's power is restricted (`SecretWhenUnitPowerRestricted`); the comparison itself is unsafe. Check `issecretvalue` first and return true for secret values.
- **Do not drop secret power values before StatusBar.** `SetMinMaxValues`/`SetValue` accept secret arguments. Pass the raw values through uncompared — comparing, converting to a number/string, or logging them first breaks the Forever/Live path.
- **Do not ship a power-bar gate without a secret-mock pin and mutant proof.** If a `UnitPowerMax > 0` mutant does not fail the pins, the pins do not cover the secret path.
- **Do not family-gate secret helpers.** Classic Era, Anniversary, and Titan expose `issecretvalue`, `canaccessvalue`, and `canaccesstable` too. Guarding their use with `isForever` or `isRetail` incorrectly implies Classic clients lack support.
- **Presence count is not gating count.** A nonzero `SecretArguments` count on Forever/Live can come from other APIs. Tie gating to the `issecretvalue` helper block and report the Classic families as zero.
- **Do not claim unconditional use from source presence alone.** Availability in `wow-ui-source` does not prove addon behavior. Complete the harness, luacheck, and release-gate evidence in step 16 first.
- **Classic era is not the only Classic client.** The branch set includes `classic_era`, `classic_anniversary`, and `classic_titan`; do not treat `classic_era` alone as representative of all Classic families.

## Verification

- `git -C /home/sam/wow-ui-source status --short` is empty (working tree untouched).
- The report covers all five branches with an explicit PRESENT/ABSENT value each.
- Every PRESENT branch cites the exact `Interface/AddOns/...Documentation.lua` path returned by `git grep -l`, from `git show`/`git grep` on the ref — never from a working-tree `cat`/`grep`.
- No `git checkout` (or other state-changing git) command was executed.
- Signatures and annotations applied to code match the generated documentation blocks read from `origin/<branch>:path`.
- Every audited `Unit*`/item call has its return shape and argument classification established at the pin (`path:line`) before the value is used, with per-value secrecy; `UnitName` is reported as `AllowedWhenTainted` with a secret-string return at `UnitDocumentation.lua:2489` and `UnitNameUnmodified` as the untainted variant, and the pin overrides any hand-written list.
- Shape violations are reported as blocking pass/fail per call, not as style advice. Presence uses `type(v) == "nil"`; `MayReturnNothing`/multi-return reads the `pcall` ok flag before any return; `UnitInRaid` is treated as a nilable index and `UnitClass` as ok-first.
- Where an API owns a method (for example `GetColorAlpha` on `SimpleColorSelect` / `ColorPickerFrame.Content.ColorPicker`), the owning object is reported as the pin documents it, not as assumed on the frame.
- The Forever `GetSpecialization` block is read with the awk range and reports `isInspect` and `isPet` plus the full return shape; no block is reported from memory or reconstructed.
- `C_TooltipInfo.GetUnitAura` is reported with `SecretWhenUnitAuraRestricted = true` where present, and ABSENT on Classic Era, Anniversary, and Titan.
- Secret aura tooltip text is documented as forward-only: untouched, never compared or string-processed.
- Every direct `CanInspect`/`CheckInteractDistance` call is listed with a concrete file:line from the step 11 grep and a client-aware guard or skip tied to that call, with no placeholder text and no table lacking file:line entries.
- `/tt diag` reports distance on Classic clients and does not invoke `CheckInteractDistance` directly on Forever or Retail.
- No `ADDON_ACTION_BLOCKED` error occurs during `/tt diag`.
- Unsafe tooltip predicates are identified and corrected with an `issecretvalue`/`canaccessvalue` guard plus `pcall` before any string operation, while preserving ordinary-text foreign-row detection.
- `issecretvalue` is declared in `.luacheckrc` `read_globals` and used directly (not via `_G.issecretvalue`, not self-defined); `luacheck` reports 0 warnings / 0 errors and no W113 for `issecretvalue`.
- The power-bar show gate returns true for secret `UnitPowerMax` without arithmetic/comparison on the secret value, and the secret values are passed uncompared to StatusBar `SetMinMaxValues`/`SetValue`.
- Tooltip harness passes for FOREVER and RETAIL with secret-value pins, a `UnitPowerMax > 0` mutant fails those pins (red), and the restored helper returns to green.
- Nested `SpecializationInfoDocumentation` and `SharedTraitsDocumentation` blocks are extracted with awk Name-to-close ranges and report full fields verbatim, including TalentInfoQuery groupIndex, isInspect, and tier and TalentInfoResult fields.
- The Forever inspect chain cites `TraitConstantsDocumentation.lua:352` (`INSPECT_TRAIT_CONFIG_ID = -1`) and `Blizzard_ClassTalentsFrame.lua:887` (`SetConfigID(...INSPECT_TRAIT_CONFIG_ID...)`).
- Cross-client secret helper verification lists all five branches with presence counts `1` for `issecretvalue`, `canaccessvalue`, and `canaccesstable`, reports zero `SecretArguments` and zero `SecretWhen` on Classic Era, Anniversary, and Titan, and reports `AllowedWhenUntainted` gating plus `SecretWhen` annotations on Forever and Live.
- Secret helper definitions in `main.lua` have no `isForever`, `isRetail`, `isClassic`, or `isTitan` guards.
- Focused harness, full suite on three interpreters, `luacheck`, and `Tools/verify_release.sh --worktree` all pass before claiming that the secret helpers may be used unconditionally.
- **Before-edit lifecycle trace:** for any tooltip/visual change, step 5c produced a table with `file:line` evidence for (a) the reset event and the literal it writes, (b) the existing handler, (c) its installer, its call site and the frame list containing `GameTooltip`, (d) the order of reset versus write, (e) where the content marker is set and cleared, and (f) the inserted call's placement above all early returns — all read before the first edit.
- **No unapproved hook:** if the change needed a new script hook, the report says so and asks, and no `HookScript` line exists in the diff without explicit user approval; API findings are reported as evidence, never as permission.
- **Scope unchanged:** the diff touches only the files the user named, with no item-path, aura-path or unrelated writes added to make the fix “safer”.
