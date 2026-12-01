# API_COMPATIBILITY — WoW Forever, interface 16001

Target: `## Interface: 16001`, client family `mainline`, game type `camelot` (alias `forever`),
build line 1.60.x. Verified build at writing: `1.60.1.71139`.

Status labels: **[SRC]** read from `wow-ui-source` or a captured API dump · **[OBS]** observed in
the live client by a third party, with date and build · **[OPEN]** unverified by anyone we found.

## Detect the client

```lua
local IS_FOREVER = WOW_PROJECT_ID == WOW_PROJECT_CAMELOT   -- 18  [OBS 2026-11-25 / 71091]
```

Never `select(4, GetBuildInfo()) >= 100000`. Forever answers `16001` and that test sends retail
addons down their Classic path. If a numeric range is needed: `16000..19999`.

## TOC

```
## Interface: 16001
## SavedVariables: ForeverCompanionDB
## SavedVariablesPerCharacter: ForeverCompanionCharDB
```

Confirmed directives for Forever: `IconTexture`, `IconAtlas`, `Category`, `Group`,
`AddonCompartmentFunc`(`OnEnter`/`OnLeave`), `LoadSavedVariablesFirst`, `AllowAddOnTableAccess`,
`SavedVariables`, `SavedVariablesPerCharacter`, `LoadOnDemand`, `Dependencies`, `OptionalDeps`,
`LoadWith`, `DefaultState`. **[SRC]**
`Name_Mainline.toc` loads on Forever; `Name_Classic.toc` does not. **[SRC]**

## Replacement table — what ForeverCompanion actually calls

| Need | Dead global | Use |
|---|---|---|
| item name/stats/icon | `GetItemInfo` | `C_Item.GetItemInfo` (returns a table) |
| item count in bags | `GetItemCount` | `C_Item.GetItemCount` |
| bag slot contents | `GetContainerItemInfo` | `C_Container.GetContainerItemInfo` (table) |
| equipped item | `GetInventoryItemLink` | `C_Item.GetItemLinkByLocation` / `GetInventoryItemID` |
| spell info | `GetSpellInfo` | `C_Spell.GetSpellInfo` (table) |
| auras | `UnitAura`/`UnitBuff` | `C_UnitAuras.*` — **secret in combat** |
| talents | `GetTalentInfo` | `C_Traits` (`Enum.TraitConfigType.CamelotCombat = 4`) |
| spec / dual spec | `GetSpecialization` | **absent**; `C_SpecializationInfo.GetActiveSpecGroup` / `SetActiveSpecGroup` |
| Legacy perks | — | `C_Traits` trees `1187`/`1188`/`1189` + `C_MajorFactions` faction `2802`; panel `ToggleLegacySystemUI`, unlocks level 25 |
| professions / skills | `GetNumSkillLines` | `C_SkillInfo`, `C_TradeSkillUI` |
| quest log | `GetQuestLogTitle` | `C_QuestLog.*` |
| addon loaded | `IsAddOnLoaded` | `C_AddOns.IsAddOnLoaded` |
| addon metadata | `GetAddOnMetadata` | `C_AddOns.GetAddOnMetadata` |
| menus | `EasyMenu` | `MenuUtil` |
| options panel | `InterfaceOptions_AddCategory` | `Settings.*` |
| chat | `SendChatMessage` | `C_ChatInfo.SendChatMessage` |
| addon comms | `SendAddonMessage` | `C_ChatInfo.SendAddonMessage` (check `Enum.SendAddonMessageResult`) |
| mouse focus | `GetMouseFocus` | `GetMouseFoci` |
| combat log | `CombatLogGetCurrentEventInfo` | **nothing.** `C_CombatLog.IsCombatLogRestricted()` is always true |

`Blizzard_Deprecated*` shims exist behind the `loadDeprecationFallbacks` CVar. **Do not use them.**

## Closed to addons — do not design around these

| Closed | Evidence |
|---|---|
| combat log of any kind | `C_CombatLog.IsCombatLogRestricted()` true in and out of combat **[OBS 2026-11-25]** |
| reading current health or power, ever | `UnitHealth`/`UnitPower` secret even in town **[OBS 2026-11-25]** |
| reading auras or cooldowns in combat | `Combat` restriction fires on every open-world fight **[OBS]** |
| Encounter Journal | system absent (namespace non-nil, does nothing) **[SRC]** |
| Mythic+, Great Vault, Delves, Housing, Trading Post, War Mode, Garrison | absent **[SRC]** |
| realm names | `GetRealmName()` returns `""` **[OBS]** |
| auction house data API from Blizzard | no Forever endpoint; prices require in-game scans **[HIGH_CONFIDENCE, Everloot]** |

## Secret-value discipline (mandatory in every module)

```lua
local v = SomeAPI()
if issecretvalue(v) then
  -- display only: StatusBar:SetValue, FontString:SetFormattedText, SetAlphaFromBoolean,
  -- Cooldown:SetCooldownFromDurationObject
else
  -- logic allowed
end
```

Rules: never key a table by a possibly-secret value; never infer secrecy from
`InCombatLockdown()` — ask `C_Secrets.Should*BeSecret(...)` or
`C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)`;
`type(secret)` is safe, `tostring(secret)` returns a secret string. Secrets written to
SavedVariables become `nil`.

ForeverCompanion's policy: **all scanning happens out of combat.** The scanner refuses to run
while any restriction is active and re-runs on `PLAYER_REGEN_ENABLED`.

## Identity and keying

`UnitName(unit)` → `name, surname` (space separator,
`Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR`). `GetRealmName()` is
`""`. **Key every character record by `UnitGUID("player")`** (`Player-<id>-<hex>`, readable).
Never build `name .. "-" .. GetRealmName()`.

## Lua environment

Lua 5.1. No `goto`, no integer division, no `bit32` (use `bit`).

## Session events — probed at runtime, not assumed

No event list for interface 16001 is published anywhere we could cite, and an unknown event name
raises an error from `RegisterEvent`. So `Modules/Ledger.lua` registers each of these through
`pcall` and records the outcome; `/fc debug` prints which the client accepted, which it refused
and which have actually fired. None of them is **[OBS]** yet.

| Event | Used for | Status |
|---|---|---|
| `PLAYER_MONEY` | the wallet delta | **[OPEN]** |
| `BAG_UPDATE_DELAYED` | loot and inventory, by diffing bag contents | **[OPEN]** |
| `MERCHANT_SHOW` / `MERCHANT_CLOSED` | money at a vendor; items bought there are not loot | **[OPEN]** |
| `LOOT_OPENED` / `LOOT_CLOSED` | coin and items taken from a corpse | **[OPEN]** |
| `MAIL_SHOW` / `MAIL_CLOSED` | auction payouts: cash movement, not farming revenue | **[OPEN]** |
| `TRADE_SHOW` / `TRADE_CLOSED` | likewise | **[OPEN]** |
| `AUCTION_HOUSE_SHOW` / `AUCTION_HOUSE_CLOSED` | likewise | **[OPEN]** |
| `TAXIMAP_OPENED` / `TAXIMAP_CLOSED` | travel cost | **[OPEN]** |

A movement with no window open lands in `unclassified` and is reported as such. **No event
distinguishes a repair from a vendor purchase**, so the tracker reports "spent at a vendor" and
never a repair figure.

`CHAT_MSG_LOOT` is deliberately **not** used: it would mean parsing a localised string, which is
the F012/F023 trap in a third form.

## Open items for us to verify in game

- [OPEN] `C_Traits` shape for a Forever Druid: config IDs, tree IDs, node→talent mapping, and
  whether points spent identify the role unambiguously.
- [OPEN] Whether `C_Item.GetItemInfo` needs `C_Item.RequestLoadItemDataByID` warming for bank and
  bag items after a cold login.
- [OPEN] Bank readability with the bank frame closed.
- [OPEN] Whether `C_TradeSkillUI` enumerates unlearned recipes.
- [OPEN] Talent-config import from an addon.
- [OPEN] `RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")` behaviour (error vs popup vs silence).
- [OPEN] Whether `C_Item.GetItemInfo` answers with a table or the classic tuple, and whether it
  carries `sellPrice`. `Modules/Prices.lua` probes both shapes once and reports the winner in
  `/fc debug`; until a live run says which, every vendor price is a maybe.
- [OPEN] Which of the session events in the table above this client accepts.
