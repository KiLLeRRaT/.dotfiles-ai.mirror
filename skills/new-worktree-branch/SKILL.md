---
name: new-worktree-branch
description: Create a new feature branch off the main branch as a git worktree in a sibling directory, so work happens in isolation without disturbing the current checkout. Use when asked to "spin up a worktree", "branch off master into a worktree", "new isolated workspace", or similar. Follows Albert's branch-naming convention and handles the node_modules gotcha.
---

# New worktree branch

Creates a feature branch off the repository's main branch and checks it out as
a **git worktree** in a sibling directory, leaving the current working tree (and
any in-progress uncommitted work) completely untouched.

## When to use
- Other work is already in progress in the current checkout and must not be touched.
- You want to test/build a change in parallel with the existing checkout.

## Inputs
Read from the user's request:
- **feature-name** (required): short description, e.g. "portal tile content json".
- **type** (optional): one of `feature`, `hotfix`, `release`. Default `feature`.
- **initials** (optional): default `ag`.
- **base branch** (optional): default the repo's main branch (usually `master`).

## Branch naming convention
Format: `<type>/<yyyymmdd>_<initials>_<feature-name>`
- `feature-name` is lowercased, spaces → dashes (`-`), stripped of other punctuation.
- Use today's date (`yyyymmdd`).
- Example: `feature/20260603_ag_portal-tile-content-json`

**Casing-conflict rule:** before creating, list existing branches. If a branch
directory prefix already exists with different casing (e.g. `Feature/`), reuse
that casing rather than creating a near-duplicate (`feature/`).

## Worktree path
`<parent-of-repo>/<repo-dir-name>.<feature-name-slug>`
e.g. repo at `/home/albert/source/KR.MyKr.Portal` →
`/home/albert/source/KR.MyKr.Portal.portal-tile-content-json`

## Steps
1. Confirm you're in a git repo; capture repo root and its directory name.
2. Determine the main branch (the PR target — usually `master`). Do NOT branch
   off the dirty working tree; branch off the committed base ref so the current
   checkout's uncommitted changes are never carried over.
3. Compute the branch name and worktree path per the conventions above.
4. List branches; apply the casing-conflict rule.
5. Create the worktree:
   `git worktree add -b <branch> <worktree-path> <base-branch>`
6. Report the new worktree path, branch name, and base commit.
7. **node_modules gotcha (JS/TS projects only):** worktrees do NOT inherit
   gitignored `node_modules`. If the project has a client app that needs it,
   tell the user and offer the two options — symlink the original checkout's
   `node_modules` (fast, fine for read-only build/typecheck when both branches
   share the same `package.json`), or run a clean `npm ci` in the worktree.
   Do NOT run either without asking.

## Notes / guardrails
- Never modify the original checkout.
- Don't commit, push, or install dependencies unless asked.
- If the worktree path already exists, stop and ask rather than overwriting.
- Remind the user they can remove it later with
  `git worktree remove <path>` (and `git branch -d <branch>` if discarding).
