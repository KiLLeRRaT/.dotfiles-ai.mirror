---
name: flatten-repo-for-ghas
description: Create a disposable, history-flattened copy of a repo (suffixed .ghas) with every commit attributed to a single "Sandfield Security" committer, add a GHAS Azure Pipelines file (dependency scanning + CodeQL), and commit it. Use when asked to "flatten a repo for GHAS", "prep a repo for Advanced Security", "run GHAS/CodeQL on X", or similar.
---

# Flatten a repo for GitHub Advanced Security (GHAS)

GHAS committer-based billing counts unique commit authors over the trailing
90 days. Flattening rewrites every commit's author/committer to a single
`Sandfield Security <security@sandfield.co.nz>` identity in a throwaway copy
of the repo, so scanning it doesn't attribute activity to real developers.
The original repo is never touched.

## Inputs

- Source repo path, e.g. `~/source/FS.Sandfield.FS.Exchange`.

## Steps

1. **Run the flattening script** from inside the source repo:
   ```
   cd ~/source/FS.Sandfield.FS.Exchange && ~/scripts/Git/flatten-repo-for-ghas.sh
   ```
   This does the copy + detach + rewrite in one step:
   - Full filesystem copy (`cp -a`, preserves working tree, gitignored
     files, and `.git` history) to a sibling directory with a `.ghas`
     suffix.
   - Removes the `origin` remote from the copy — this is the disposable
     copy, so there's no risk of accidentally pushing flattened history
     anywhere.
   - Runs `~/scripts/Git/rewrite-authors-to-sal-security.sh`, which
     rewrites all refs (`--all`) via `git filter-branch`, prepending the
     original commit hash/author to each message and setting
     author+committer to `Sandfield Security <security@sandfield.co.nz>`.

   The script's own `cd` only affects its subprocess, so once it finishes,
   `cd` into the `.ghas` copy yourself (e.g.
   `cd ~/source/FS.Sandfield.FS.Exchange.ghas`) before continuing — every
   remaining step operates there.

2. **Add a GHAS pipeline file.** See "Building the pipeline file" below.

3. **Stage only the new pipeline file**, show the user `git status`/diff,
   and get approval before committing (per global staging policy) — then
   commit with exactly:
   ```
   git commit --author="Sandfield Security <security@sandfield.co.nz>" -m "build: Advanced security pipeline"
   ```

## Building the pipeline file

Find existing GHAS pipelines to use as reference patterns:
```
cd ~/source && ls | rg ghas | xargs fd yml | rg 'ghas\.yml'
```
Read a few of them, not just one — they genuinely differ, and the right
pattern depends on what the target repo actually contains, not on whichever
example you happen to open first.

### Naming and location

- File name must end in `-ghas.yml` (e.g. `azure-pipelines-ghas.yml`) so it's
  discoverable by the same `rg 'ghas\.yml'` pattern later.
- Put it in whatever pipeline directory convention the repo *itself* already
  uses for its normal pipeline (e.g. `azure-pipelines/`, `AzurePipelines/`).
  If the repo has no existing pipeline directory, default to
  `azure-pipelines/azure-pipelines-ghas.yml`.

### Investigate before writing

Every repo is built differently — classic .NET Framework vs SDK-style .NET,
`VSBuild@1` vs `dotnet build`, its own NuGet feed vs a shared one. There is no
single fixed skeleton to reuse; work out the right shape from the target repo
itself each time, using the reference pipelines only as prior art for what a
working solution looks like:

- **Inspect the target repo's own `.csproj`/`.sln` files** to decide the
  build style: SDK-style (`<Project Sdk="Microsoft.NET.Sdk">`, a
  `TargetFramework(s)` element) vs classic (`packages.config`, no `Sdk`
  attribute). A solution can mix both — check whether a single build task
  can cover everything before assuming you need to split it.
- **Check whether the repo already has a `nuget.config`.** If it does, that's
  the feed to authenticate against — don't reuse a feed ID from an unrelated
  example pipeline. If it doesn't, ask the user which feed to use rather than
  guessing.
- **Look at the repo's own existing (non-GHAS) pipeline first, if it has
  one.** It's usually a more reliable source for the correct restore/build
  task and arguments for this specific project than any `*-ghas.yml`
  example from a different repo.
- **If the repo has more than one `.sln`**, check whether one is a superset
  that covers the whole codebase — CodeQL needs the build to actually trace
  the code you want scanned.
- Once you've settled on the restore/build steps, keep the GHAS-specific
  ordering constraint that every existing example follows regardless of
  build style: `AdvancedSecurity-Codeql-Init@1` before the restore/build
  steps (CodeQL needs to trace compilation), `AdvancedSecurity-Codeql-Analyze@1`
  last, and `AdvancedSecurity-Dependency-Scanning@1` right after checkout
  (it doesn't need a prior build). `trigger: none` is consistent across every
  existing example — these pipelines are run manually, not on every push.
- If the right combination of tasks is genuinely ambiguous after checking
  the above, ask the user rather than guessing.

## Guardrails

- Never run any of this against the original (non-`.ghas`) repo.
- Never push the `.ghas` copy anywhere or add a new remote unless asked.
- Don't guess the NuGet feed ID silently when the repo has its own
  `nuget.config` — prefer the repo's own config.
