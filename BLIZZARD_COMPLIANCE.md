# BLIZZARD_COMPLIANCE

A compliance and account-safety audit of ForeverCompanion, performed before the first alpha.

**Audit date:** 2026-12-01 · **Addon version:** 0.1.0-alpha.1 · **Commit:** see `git log -1`
**Verdict:** the addon ships only conventional addon files, uses only documented client APIs,
and fails closed when it cannot determine a restriction state. **Nothing here is a Blizzard
approval, and no addon can make a ban impossible.** The residual risks are in §6.

---

## 1. Scope

Audited: everything under `addon/ForeverCompanion/` — the only thing that is installed into the
game. The data pipeline (`pipeline/`) and the tooling (`tools/`) run on the developer's machine,
never during gameplay, and are not distributed inside the addon folder.

## 2. Sources consulted, and one that could not be retrieved

| Source | Status |
|---|---|
| Blizzard support article `000039180` (the UI Add-On Development Policy) | **NOT RETRIEVED.** `https://us.battle.net/support/en/article/000039180` returns `302` to `https://eu.battle.net/login/...`, i.e. it requires a Battle.net login. The audit deliberately did not authenticate with the user's account. Verified again with `addon-policy` as the slug: also `302`. |
| `warcraft.wiki.gg/wiki/Blizzard_Add-On_Policy` and `/wiki/Add-On_policy` | `404` |
| `wowpedia.fandom.com/wiki/Blizzard_Add-On_Policy` | `403` |
| WoW EULA | not retrieved in this session |
| Forever-specific addon restrictions | **retrieved**, from the live-client observations and Blizzard forum citations collected in `RESEARCH.md` §3 and `API_COMPATIBILITY.md` |

**This is a real limitation and it is not papered over.** The policy's clauses are therefore
**not quoted or paraphrased** anywhere in this document: doing so from memory would be exactly
the kind of fabricated sourcing this project forbids. What follows audits the addon against the
restriction set the user specified and against the Forever restrictions that *are* cited.

**Open action:** read the policy article while logged in and record, per clause, whether this
addon complies. Until that is done, this audit is incomplete in its sourcing, though complete
in its code coverage.

## 3. Findings, per requirement

| Requirement | Finding | Evidence |
|---|---|---|
| Only Blizzard-supported addon APIs | **Pass.** Every call is to a documented global or `C_*` namespace. `tools/check_addon.py` fails the build on any use of the dead Classic globals, and the API surface was checked against `Thunderz96/forever-addon-kit`'s captured dump of 6,045 globals and 269 namespaces. | `tools/check_addon.py`, `API_COMPATIBILITY.md` |
| Runs entirely in the addon sandbox | **Pass.** Plain Lua 5.1 and the client's own widget API. No `io`, `os`, `socket`, `require`, `package`, `debug`, `loadstring`, `load`, `loadfile`, `dofile`, `RunScript`, `setfenv`, `getfenv`. Enforced mechanically. | `tools/check_compliance.py` |
| Respect Forever and Midnight restrictions | **Pass.** `Core/Restrictions.lua` is the only route from client values into logic. Scanning refuses while any `Enum.AddOnRestrictionType` is active and retries on `PLAYER_REGEN_ENABLED`. | `Core/Restrictions.lua`, `Modules/Scanner.lua` |
| Never bypass secret-value restrictions | **Pass.** Secrecy is tested with `issecretvalue` / `issecrettable` **before** type, so a secret table is dropped rather than walked into. Nothing secret reaches arithmetic, a comparison, a table key or SavedVariables. No use of `scrub`, `secretwrap`, `dropsecretaccess` or any other secret-handling primitive to get at a value. The compliance check fails on a comparison shaped like a secrecy workaround and on any `C_Secrets` call that is not a `Should*`/`Get*` predicate. | `Core/Restrictions.lua`, `tests/lua/test_restrictions.lua` |
| **Fail closed** when restriction state or API compatibility is undeterminable | **Pass, and this was changed for this audit.** Previously both detectors returned "not restricted" when their API was missing, which failed *open*. Now `IsSecret` returns `true` when `issecretvalue` is absent, and `AnyActive` returns `true, "undeterminable"` when `C_RestrictedActions` or `Enum.AddOnRestrictionType` is absent — so an unknown client scans nothing rather than guessing. The addon also refuses to run at all unless `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`. CI asserts both fail-closed branches by pattern. | `Core/Restrictions.lua`, `tools/check_compliance.py` |
| No memory reading or modification | **Pass.** Impossible from the Lua sandbox, and nothing attempts it. |
| No DLL injection | **Pass.** No binaries ship. The compliance check fails on any `.exe`, `.dll`, `.so`, `.dylib`, `.bat`, `.ps1`, `.sh`, `.vbs`, `.jar`, `.py`, `.js` or `.bin` inside the addon folder. | `tools/check_compliance.py` |
| No network interception | **Pass.** No network API exists in the sandbox and none is reached for. URLs appear only as inert credit and provenance strings; the check fails on any URL outside the documented source list. |
| No automated keyboard or mouse input | **Pass.** No `SetBindingClick`, `WrapScript`, `RunAttribute` or secure-handler use. The UI's only inputs are the player's own clicks on ordinary `Button` frames. |
| No automated combat, movement, looting, farming, trading or crafting | **Pass.** 30 named action APIs (`CastSpellByName`, `UseAction`, `LootSlot`, `AcceptTrade`, `DoTradeSkill`, `BuyMerchantItem`, `PostAuction`, movement starters, quest accept/complete, and others) are on the forbidden list and the build fails on any of them. The addon reads state and draws text; it takes no gameplay action. | `tools/check_compliance.py` |
| No protected-action bypasses | **Pass.** No secure templates, no snippet machinery, no taint laundering. The addon has no "Reload UI" button, because `ReloadUI()` is protected on Forever — the user types `/reload`. |
| No exploits or anti-cheat evasion | **Pass.** Nothing probes, disables or works around a restriction. The one place the addon could have been tempted — reading auras in combat — is refused by the gate instead. |
| No external executable required during gameplay | **Pass.** The addon ships with its data already generated and is fully functional with nothing else running. The pipeline and companion tooling are developer-side and optional. | `ARCHITECTURE.md` §C |
| No live communication between Claude or any AI service and the client | **Pass.** There is no channel. The addon cannot make a network request, and no AI service is contacted at any point during gameplay. Claude's role is choosing and judging sources, which lands in the repository's prose, not in the game. |
| Web research and database generation kept separate from gameplay | **Pass.** Research happens in this repository; the pipeline emits Lua data files; the addon reads them as static tables. The two never meet at runtime. |
| Source readable and unobfuscated | **Pass.** Plain commented Lua. The compliance check fails on escaped byte sequences, and the generated `Data/*.lua` files are deterministic sorted tables regenerable from `pipeline/`. |
| Alpha distributes only conventional addon files | **Pass.** The release ZIP contains one folder, `ForeverCompanion/`, holding `.toc`, `.lua` and one `.tga`, to be extracted into `Interface/AddOns`. |

## 3a. Re-audit after the interface overhaul (2026-12-01)

The new presentation layer adds widget and item APIs. Each was checked against the captured
Forever API surface and against the rules in §3.

| API now used | Why it is fine |
|---|---|
| `C_Item.GetItemQualityColor`, `GetItemIconByID`, `GetItemInfoInstant` | read-only item display. Used *because* the old globals are absent on Forever. |
| `CreateFrame("DressUpModel"/"PlayerModel")`, `SetUnit("player")`, `SetRotation`, `SetPortraitZoom` | a read-only display of the player's own appearance, the same thing the character sheet does. Every call is wrapped in `pcall` and falls back to a grid. |
| `GetCursorPosition` | drag-to-rotate on the model. No synthetic input is generated. |
| `GameTooltip:SetItemByID` | the game's own tooltip. |
| `GetLocale` | shown in Settings. |

**`C_EquipmentSet` is deliberately not used.** It exists on this client and can change what the
player is wearing. The addon plans gear; it does not equip it. Were it ever used, that would
cross from "reference addon" into acting on the game, so it stays out.

No new global is written, no new file type ships, and the compliance check passes over 29 addon
files. The model code adds no automation: rotation and zoom respond to the player's own mouse,
and nothing moves without their input.

## 4. Changes made as a result of this audit

1. **`Core/Restrictions.lua` now fails closed.** Both detectors previously answered
   "unrestricted" when their API was missing. This was the one genuine account-safety defect
   found, and it is fixed.
2. **`issecrettable` is now checked** alongside `issecretvalue`.
3. **`tools/check_compliance.py` added** and wired into `tools/check.sh` and CI, so every push
   and pull request re-runs the mechanical half of this audit.
4. **`Restrictions.Describe()` added**, surfaced in the UI footer, `/fc debug` and
   `/fc export`, so the gate's state is visible rather than assumed.

## 5. Automated checks now in CI

`tools/check_compliance.py`, run by `tools/check.sh` and `.github/workflows/checks.yml`:

- forbidden global use, detected from **LuaJIT bytecode** (`GGET`/`GSET`), not regex, so a
  table field named `load` cannot be mistaken for the global and a real call cannot hide
- forbidden file types inside the addon folder, and an allowlist for the rest
- forbidden text patterns: unexpected URLs, credential-shaped assignments, secrecy-workaround
  comparisons, unexpected `C_Secrets` calls, `COMBAT_LOG_EVENT` registration, escaped bytes
- the two fail-closed branches in the restriction gate, asserted by pattern
- that `Scanner.lua` and `Role.lua` still route through the gate

Verified to bite: planting `loadstring("return 1")` in `Core/Util.lua` fails the check with
exit 1.

## 6. Remaining risks and limitations

State these plainly to anyone installing the alpha.

1. **The policy text was not read.** §2. The code audit is complete; the sourcing is not.
2. **No Blizzard approval exists, and none is claimed.** No addon can make a ban impossible.
   Blizzard may change what addons may do at any time, as the Midnight restrictions show.
3. **Never run in the game.** Every behavioural claim here is from reading the code and from
   offline tests. The addon could still error on load.
4. **Forever's restriction behaviour in dungeons, raids and battlegrounds is unverified.**
   `RESEARCH.md` §8. The gate is designed to refuse under any restriction, which is the safe
   direction, but it has not been observed doing so in an instance.
5. **The in-game `/fc export` diagnostic writes to SavedVariables.** It contains character
   name, level, class, GUID and item ids — nothing else, and it leaves the machine only if the
   user chooses to paste it somewhere.
6. **Third-party data licensing is unresolved**, which is a legal risk rather than an
   account-safety one. `THIRD_PARTY_NOTICES.md`.

## 7. If something looks wrong in game

Disable the addon, and report with `/fc export`. Any feature whose compliance becomes uncertain
is to be disabled rather than defended: account safety outranks features and deadlines.
