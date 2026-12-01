# THEORYCRAFTING

What the gear engine scores with, where each number comes from, and what it is not.

## The honest position

No public source publishes **stat weights** for WoW Forever. ForeverDB publishes **stat
priorities** — an ordering — per class and role, and labels its own gear and rotation advice as
*speculation, provisional at launch*. There is no combat log on Forever and no simulator we can
run against it (`RESEARCH.md` §3.2), so nobody, including us, can derive weights by measurement.

So ForeverCompanion does not claim weights. It scores with a method whose every input is either
**quoted** or **measured**, and one declared judgement that the user can edit.

## The method

```
score(item, profile, level) = Σ  rankFactor[stat] × value[stat] / statScale[band(level)][stat]
                             stat
```

| Input | Where it comes from | Kind |
|---|---|---|
| the stat ordering | quoted verbatim from a cited guide page, with its URL, retrieval date and client build | **quoted** |
| `statScale[band][stat]` | the median magnitude of that stat among equippable items in that 10-level band, computed from the dataset | **measured** |
| `rankFactor` | `[1.0, 0.8, 0.65, 0.5, 0.4, 0.3, 0.22]` by position in the ordering | **declared judgement** |

Dividing by the observed magnitude is what makes "1 hit" comparable with "50 healing power"
without anyone inventing an exchange rate: a stat is worth its rank factor per *typical item's
worth* of that stat at that level. The rank factors are the only chosen numbers in the chain,
they live in one place (`pipeline/data/statpriorities.json`), they are shown in the UI, and the
user can change them.

### What this method is not
- It is **not** a simulation and not a DPS or HPS figure. The UI never labels a score as either.
- It has **no stat caps and no diminishing returns.** Hit caps, defence caps and the crit
  soft-caps are real and the brief asks for them; they need numbers nobody has published for
  Forever yet. Until then the engine scores linearly and the UI says so.
- It does not know **Forever-specific conversions** beyond the two recorded below.
- A profile with no sourced ordering scores **nothing** and reports `UNAVAILABLE`. It never
  borrows another role's ordering.

## Sourced orderings

All from `https://foreverdb.net/class/Druid/pve`, retrieved 2026-12-01, client build
`1.60.1.71139`, confidence `COMMUNITY_ESTIMATE`.

**Scope caveat that matters:** the guide's own framing is low-level dungeon content — it discusses
level 20 and 30 builds, says hit "is rare on gear this low", and dates talents by the level they
unlock. These orderings are **dungeon/levelling scoped, not level-60 raid scoped**, and are
recorded that way.

### Balance (ranged DPS)
`hit > spell_power > crit > intellect > spirit`
- Hit first: a miss wastes a whole Starfire against bosses a level or two above you; hit is rare
  on gear at this level and Nature's Reach covers part of it.
- Starfire's spell power coefficient is 1.0.
- Crit gains value with Nature's Majesty, and with Nature's Grace from level 30.

### Feral (bear tank)
`stamina > armor > agility > defense > strength > hit > dodge`
- **Bear Form raises the armor from your items by 180%.** Forever-specific; the engine applies
  this multiplier to item armour when scoring the bear profile, and only that profile.
- Defence counts twice: it reduces hits, and Thick Hide adds base armour per point of defence
  skill above five times your level.
- Agility helps both forms.

### Restoration (dungeon healer)
`healing > spirit > intellect > mp5 > crit > stamina`
- Healing Touch rank 4 has a healing coefficient of 0.857.
- Mana is what runs out first, so Spirit, Intellect and mp5 follow healing power.
- Reflection keeps 17% of mana regeneration while casting at level 20, 50% at level 30.
- Crit matters now that Rejuvenation can crit.

## Declared `UNAVAILABLE`

| Profile | Why |
|---|---|
| **Feral (cat DPS)** | The Feral Combat guide gives one ordering and it is tank-leaning, so it is recorded as the tank profile only. The single cat-specific mechanic the guide states — *in Cat Form, Agility adds straight to attack power* — is recorded as a note, not turned into an ordering. |
| **Restoration (raid healer)** | Raids open 2026-12-09, after this research. No raid-scoped ordering exists to quote, and the dungeon ordering is not reused: raid healing shifts the mana-versus-throughput balance and the guide does not say how. |

## Open questions

| Question | Why it matters |
|---|---|
| Level-60 pre-raid and raid orderings for all four Druid roles | the guide's orderings are levelling-scoped |
| A cat-DPS ordering | one of the user's two main roles is Feral |
| Hit cap, defence cap and crit behaviour on Forever | the brief requires caps; the engine is linear without them |
| The Feral attack-power conversion in Forever | changes weapon ranking entirely for cat and bear |
| Whether Legacy perks change stat value | Forever-only system, no Classic analogue |
| Buff and consumable stacking rules on Forever | needed for §9; must not be assumed from Classic |
| Whether ForeverDB's `/bis/...` pages are reachable through the API | they are richer than anything in the keyless dataset and already carry the new 2xxxxx-range Forever items |

## Rule for anyone adding to this file

A profile gets an ordering only with `source_url`, `retrieved`, `client_build`, `scope` and the
source's own caveat. Never interpolate between scopes, never reuse Classic Era or Season of
Discovery weights, and never fill a gap to make the UI look complete. `pipeline/validate.py`
rejects a scored profile without a source URL and a caveat.
