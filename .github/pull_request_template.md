## What changed

<!-- One paragraph. What a reviewer needs to know before reading the diff. -->

## Verified

Say which layers were run. Delete the ones that were not.

- [ ] `./tools/check.sh` green (addon check, Lua syntax, pipeline tests, data validation, engine tests)
- [ ] new behaviour has a test that would fail without this change
- [ ] **in game** — say which client build, and what was observed

## Data and sources

- [ ] no new data row without a provenance envelope
- [ ] any new stat ordering carries `source_url`, `retrieved`, `client_build`, `scope` and the source's caveat
- [ ] nothing Classic-derived is presented as Forever truth
- [ ] no credential, API key or token in the diff

## Documents

- [ ] `AUDIT_HANDOFF.md` updated if this is a milestone
- [ ] `CHANGELOG.md` updated
- [ ] `REVIEW_FINDINGS.md` updated if this resolves a finding

## Still unverified after this change

<!-- Be explicit. This is what the independent reviewer will go after. -->
