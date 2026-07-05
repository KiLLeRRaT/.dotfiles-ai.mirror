---
name: branch-naming
description: Generate a git branch name following Albert's naming convention (type/yyyymmdd_initials_feature-name), including the casing-conflict rule against existing branches. Use whenever a new branch needs to be created or named — "name a branch", "what should this branch be called", "create a feature/hotfix/release branch" — including as a step inside other skills that create branches (e.g. new-worktree-branch).
---

# Branch naming

## Format
`<type>/<yyyymmdd>_<initials>_<feature-name>`

- `type`: the directory prefix — one of `feature`, `hotfix`, `release`.
- `yyyymmdd`: today's date.
- `initials`: lowercase, default `ag` unless told otherwise.
- `feature-name`: lowercased, spaces → dashes (`-`), stripped of other punctuation.

Example: `feature/20220524_ag_minor-style-changes`

## Casing-conflict rule
Use lowercase for the directory prefix, unless a branch with that same prefix
already exists using different casing (e.g. `Feature/`) — then match the
existing casing rather than creating a near-duplicate (`feature/`). Check
`git branch -a` before creating.
