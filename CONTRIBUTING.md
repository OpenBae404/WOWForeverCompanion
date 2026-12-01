# CONTRIBUTING

Also the development workflow. Short on purpose.

## Branches

| Branch | Rule |
|---|---|
| `main` | stable milestones only. Every commit on `main` passes `./tools/check.sh`. |
| `phase/<n>-<slug>` | ongoing phase work, e.g. `phase/3-progression-planner` |
| `fix/<slug>` | a bug fix, usually from a review finding |
| `data/<date>` | a dataset rebuild with no code change |

Anything more than a typo goes through a pull request, even solo. The PR body is where the
decision is written down, and it is what a reviewer reads.

## Before every commit

```bash
./tools/check.sh
```

It runs: the addon static check, the Lua syntax gate over every file, the pipeline tests, data
validation, and the engine tests under LuaJIT. CI runs the same script, so a green local run is
a green PR.

## Commit messages

State what changed and what it was verified against. Say plainly when something is **not**
verified in game — that distinction is the whole point of `AUDIT_HANDOFF.md`.

## Documents that must stay current

| File | Update when |
|---|---|
| `AUDIT_HANDOFF.md` | **every milestone.** It is the reviewer's entry point; a stale one is worse than none. |
| `CHANGELOG.md` | every merged PR |
| `REVIEW_FINDINGS.md` | every review finding, with the evaluation |
| `RESEARCH.md` | any new source, or any claim settled in game |
| `THEORYCRAFTING.md` | any new stat ordering, with URL, date, build and scope |
| `PROJECT_PLAN.md` | any decision taken or reversed |

## Review checkpoints

A checkpoint is a tag on `main` plus a review request:

```bash
git tag -a checkpoint/c3-mvp -m "Checkpoint C3: initial functional MVP, offline-verified"
git push origin checkpoint/c3-mvp
```

The eight checkpoints and their state are tracked in `REVIEW_FINDINGS.md`.

## Rules that are not negotiable

1. **Never commit a credential.** API keys live in the environment (`FOREVERDB_API_KEY`) and
   never in the repository, the addon, or SavedVariables. ForeverDB says this explicitly.
2. **Never invent game data.** No item ID, drop rate, stat weight, talent ID or gold-per-hour
   figure without a citation. Absent is `UNAVAILABLE`, rendered `[?]`.
3. **Never hand-edit `addon/ForeverCompanion/Data/*.lua`.** Change the pipeline.
4. **Never present a weighted score as measured performance.** Forever gives addons no combat
   log; nobody can measure DPS or HPS.
5. **Say which test layer you ran:** offline, mocked, or live in game. They are three different
   claims.
