# Live verification 2 — talent dump, 2026-12-01

The first `/fc talents dump` from a live client. Build `1.60.1.71139`, interface `16001`,
locale `deDE`, level 60 Druid.

## What the client actually returned

| | |
|---|---|
| Config id | `7675390`, type `4` (`Enum.TraitConfigType.CamelotCombat`) |
| Trees | **one**, id `1089` |
| Nodes | 52 |
| Currency | `3820`, 51 of 51 spent |
| `incomplete` | empty — nothing was unreadable |

**Forever puts all three specs in a single Traits tree.** This settles an open design
question and kills an assumption: `Role.TREE_ROLES` mapped *tree names* to roles and expected
three trees. With one tree the name tells you nothing, and the name is localised besides. Node
id and spell id are now the identifiers.

## Spec grouping, read from the data

The 52 nodes fall into three bands by `posX`:

| Band | posX | Nodes | Published tree size |
|---|---|---|---|
| Balance | 1020-2820 | **16** | 16 |
| Feral | 5020-6820 | **20** | 20 |
| Restoration | 9080-10880 | **16** | 16 |

An exact match against the tree sizes published on `foreverdb.net/class/Druid/talents`
(retrieved 2026-12-01, build 1.60.1.71139). `posY` runs 2130 to 5730 in steps of 600 — seven
tiers, as published. Every one of the 52 nodes mapped to a named talent through the German
name the client returned; the German name is stored beside the English one so each pairing
stays checkable.

## The dump's label is wrong, and that is useful

It was labelled `feral-cat`. The allocation is:

```
Restoration 40   Balance 11   Feral 0
```

That is a **Restoration** build — Wild Growth (tier 7), Swiftmend, Nature's Swiftness,
Improved Regrowth 5/5, Gift of Nature 5/5, with Genesis 5/5 in Balance. Either the spec group
active at dump time was the healing one, or the label named the intended spec rather than the
live one.

Forever has dual spec (`C_SpecializationInfo.GetActiveSpecGroup`), so a dump captures **the
active spec group only**. The label is operator-supplied; the data is measured. `Talents.Describe`
therefore reports the spec it measures, and `Talents.LabelMatches` exists specifically to flag
this mismatch. The fixture keeps the original label so the mismatch stays under test.

## Comparison against the published Restoration build

`foreverdb.net/class/Druid/builds`, "Dungeon healer with Heart of the Wild", retrieved
2026-12-01.

| Talent | Published | Yours |
|---|---|---|
| Nature's Focus | 5/5 | 5/5 |
| Heart of the Wild | 5/5 | 5/5 |
| Naturalist | 5/5 | 5/5 |
| Reflection | 3/3 | 3/3 |
| Gift of Nature | 5/5 | 5/5 |
| Bloom | 1/1 | 1/1 |
| Improved Rejuvenation | 3/3 | 3/3 |
| Swiftmend | 1/1 | 1/1 |
| Nature's Swiftness | 1/1 | 1/1 |
| Living Spirit | 3/3 | 3/3 |
| Improved Regrowth | 5/5 | 5/5 |
| Wild Growth | 1/1 | 1/1 |
| **Subtlety** | **3/3** | **0/3** |
| **Tranquil Spirit** | **5/5** | **1/5** |
| **Improved Tranquility** | 2/2 | 1/2 |
| **Genesis** (Balance) | 3/5 | **5/5** |
| Moonglow (Balance) | not taken | 3/3 |
| Nature's Majesty (Balance) | not taken | 2/2 |
| Nature's Splendor (Balance) | not taken | 1/1 |

The healing core is identical. The difference is where the spare points went: the published
build spends them on Subtlety and Tranquil Spirit inside Restoration, yours spends 11 in
Balance on Genesis, Moonglow, Nature's Majesty and Nature's Splendor.

**This is a difference, not a mistake.** The published build is ForeverDB's, carries its own
caveat ("level 60 has never been playable in the beta, which stopped at 30"), and no source
measures either allocation. The addon reports the difference and does not rank them.

## Feral cat versus bear — still not settled

No Feral layout has been dumped, so the split is implemented from the **published builds**, at
`COMMUNITY_ESTIMATE` confidence, never from observation:

- cat keystones: Shifting Power, Predatory Discipline
- bear keystones: Natural Reaction, Lacerate, Feral Charge

`Talents.FeralSide` returns `UNAVAILABLE` when neither set is present rather than picking a
side. A Feral dump would raise this to verified.

## What is now verified, and what is not

| | |
|---|---|
| **Verified** | one tree, 52 nodes, tree id, config type, currency and cap; the 16/20/16 spec split; node id ↔ spell id ↔ English name for all 52 Druid nodes; that the dump refuses nothing on a healthy client |
| **Community estimate** | the cat/bear keystones |
| **Unavailable** | every other class — only Druid has been observed, and nothing is guessed for the rest; whether a second spec group dumps differently |

## Privacy

The dump carries no character name, no GUID and no account id by design. The fixture committed
to the repository is `tests/fixtures/talent-dump-druid-restoration.json`, with the timestamp
reduced to a date. The SavedVariables file itself was read without modification and is not in
the repository. The account directory name is not recorded anywhere in the repo.
