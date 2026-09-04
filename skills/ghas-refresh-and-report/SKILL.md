---
name: ghas-refresh-and-report
description: Refresh the flattened .ghas mirror repos from their sources, run their GHAS pipelines, verify the scans actually did work, and emit repos-results.txt with per-repo alert counts and deep links. Use when asked to "refresh the ghas repos", "re-run the GHAS scans", "update the ghas mirrors and report", or "regenerate repos-results.txt".
---

# Refresh, run and report on the GHAS mirrors

Working directory is `~/source-ghas`. `repos.txt` there is the inventory (repo, project, SSH
URLs, status, branches, pipeline definition ids, YAML paths) and the source of truth for what is
in scope. `NEXT-STEPS.md` and `BUILD-SUMMARY.md` hold prior context.

**Why these mirrors exist:** GHAS bills per unique commit *committer*. Each real repo has a
disposable history-flattened copy suffixed `.ghas` where every commit is authored *and* committed
by `Sandfield Security <security@sandfield.co.nz>`, so scanning costs one seat instead of one per
developer.

## Hard rules

- **`FS.Sandfield.FS.Exchange.Website` is out of scope.** Never refresh, run, or push it.
- **Never enable GHAS on a source repo** — only on `.ghas` mirrors. Enabling it on a real repo
  starts billing that repo's real committers, defeating the entire arrangement.
- **Pushing and committing are human gates.** Ask before the first push of a run.
- **Never force-push.** The refresh is append-only by design.
- Every git operation against `ssh.dev.azure.com` needs `dangerouslyDisableSandbox: true` — the
  1Password SSH agent socket is unreachable inside the sandbox. This cannot be delegated to a
  subagent; the classifier blocks a subagent being told to bypass the sandbox. Write a driver
  script and run it in ONE Bash call to keep approvals to one prompt.

---

## Phase 1 — refresh the mirrors

For each in-scope repo, fast-forward the source clone then replay new commits onto the mirror:

```
git -C <source> fetch --no-tags origin <branch>
git -C <source> merge --ff-only FETCH_HEAD
~/scripts/Git/sync-new-commits-to-ghas.sh --dry-run <source dir> <ghas dir>
~/scripts/Git/sync-new-commits-to-ghas.sh          <source dir> <ghas dir>
```

Use `-b <branch>` when the mirror is not on its default branch. **Always dry-run first** — the
script aborts if the mirror has *modified* or *deleted* anything relative to its source baseline
(only pure additions are allowed), and that abort means re-flatten, not sync.

### Expected, non-alarming failures

`sync-new-commits-to-ghas.sh` will report

```
WARN Expected exactly one identity, found 2:
  A[Sandfield Security ...] C[Albert Gouws <albert@gouws.org>]
```

on the **pre-existing** mirrors (Crossfire ×3, FS.Exchange, Messaging2, OnAccount, SAL.OnEvent,
Logistics). Those legacy `build: Advanced security pipeline` commits were made with
`git commit --author=` only, which leaves the human as committer. Albert decided on 2026-08-27 to
leave them — fixing needs a history rewrite and force-push. **Judge the run by the content check
instead:** `New GHAS tip tree == source tree + the N overlay file(s), nothing else`.

### Branch selection rule

If a branch needs choosing: take the branch with the **latest commit** among branches that look
like a release or master/trunk branch; ignore `feature/`, `feat/`, `hotfix/`, `fix/`, `bugfix/`
and personal branches. Traps: highest version number is *not* newest, and highest sprint number
is *not* newest. Gather evidence with:

```
git -C <repo> fetch --no-tags origin 'refs/heads/*:refs/remotes/probe/*'
git -C <repo> for-each-ref --sort=-committerdate \
    --format='%(committerdate:short) %(objectname:short) %(refname:lstrip=3)' refs/remotes/probe
```

`HWR.Sandfield.HWR.OnEvent` (currently `release/sprint68_2.64`) and `SAL.OnAccount` (currently
`master`, a month behind `staging`) both need this re-checked periodically.

### Committing and pushing

**Set the identity locally in each mirror before committing** — `--author` alone leaves the human
as committer and GHAS bills the committer:

```
git -C <ghas> config user.name  "Sandfield Security"
git -C <ghas> config user.email "security@sandfield.co.nz"
```

Push the branch only — **never `--all`, never `--tags`**. `HWR.Sandfield.HWR.OnEvent` has
annotated tags whose tagger is still the original developer (filter-branch rewrites commits, not
taggers). A push may be rejected because someone else has synced that mirror; **rebase onto
`origin/<branch>`, never force**.

---

## Phase 2 — run the pipelines

Definition ids are in `repos.txt` column 8. Prefer the ADO MCP tool:

```
mcp__ado__pipelines_run_pipeline({project, pipelineId})
```

**`az` auth expires daily** (conditional access). `az pipelines run` will fail with "you need to
run the login command" and queue nothing. The MCP server has separate auth and keeps working. If
`az` is needed, ask the user to run `az login --use-device-code` or
`az devops login`; do not try to fix it yourself.

Large builds run 25-30 minutes (`SAL.OnEvent`, `HWR.Sandfield.HWR.OnEvent`) against a 60-minute
timeout. `NZTR.OSC` runs on `sandfield-selfhosted-onprem-windows` via an `AgentPool` template
parameter, not a hosted agent.

---

## Phase 3 — verify the scans actually did work

**A green GHAS build proves nothing.** This has already bitten once: dependency scanning ran,
detected zero components, submitted zero registrations, and reported success — for months.

For every successful build, pull two numbers from the logs:

1. From `AdvancedSecurity-Dependency-Scanning@1` — the detector table and submission count:
   ```
   │ NuGet │ 2.8 seconds │ 0 │ 0 │
   Found no packages to submit.
   Submitting 0 registrations to Advanced Security for processing.
   ```
   `Found no packages to submit` means the scan is fake. A healthy run submits hundreds.
2. From `AdvancedSecurity-Codeql-Analyze@1` — files analysed and the SARIF receipt:
   ```
   CodeQL scanned 147 out of 147 C# files in this invocation.
   The submission receipt from Advanced Security is 5827
   ```

**Dependency scanning must run AFTER the restore.** Component Detection's NuGet detectors read
restore output (`project.assets.json`), not raw `<PackageReference>`. Required order:
`CodeQL-Init → restore → Dependency-Scanning → build → CodeQL-Analyze`. Init must precede the
*compilation*, not the restore. npm needs no install — lockfiles are static manifests (verified:
1298 components found in MobileApp, 1040 in CoPilot with no `npm install`).

Fetching whole build logs is large; delegate log extraction to a subagent and ask for just these
numbers, or use `pipelines_get_build_log_by_id` for the specific task log.

---

## Phase 4 — collect alert counts

**`mcp__ado__advsec_get_alerts` silently returns `[]` unless `alertType` is passed.** This has
already produced a false "no alerts anywhere" conclusion. Query each type separately:

```
mcp__ado__advsec_get_alerts({project, repository, alertType: "Code",
                             confidenceLevels: ["High","Other"], top: 200})
mcp__ado__advsec_get_alerts({project, repository, alertType: "Dependency", ...})
```

Do **not** query `alertType: "Secret"` — secret protection is not licensed on this org and
returns a plan error. Out of scope per Albert, 2026-09-04.

Severity values map `0=Low, 1=Medium, 2=High, 3=Critical`. `top` caps at 200 with no continuation
token, so a repo returning exactly 200 is a **floor, not a total** — say so in the output.

---

## Phase 5 — emit `repos-results.txt`

Get the **original source commit** each mirror tip corresponds to from the newest
`Original-Commit:` trailer (the tip itself is usually a ghas-only pipeline commit with no
trailer):

```
git -C <ghas> log --first-parent --format='%B' HEAD | rg -m1 -o 'Original-Commit: [0-9a-f]{40}'
```

Deep links (verified format — `_t` and a `branch` query param):

```
https://dev.azure.com/sandfield/<project>/_git/<repo>.ghas/alerts?_t=dependencies&branch=refs/heads/<branch>
https://dev.azure.com/sandfield/<project>/_git/<repo>.ghas/alerts?_t=codescanning&branch=refs/heads/<branch>
```

Write to `~/source-ghas/repos-results.txt`, one block per repo:

```
---------------------------
Repo: <REPO_NAME>.ghas
Branch scanned: <BRANCH>
Original commit scanned: <ORIGINAL_COMMIT>
Number of dependency alerts:
 - Critical: <N>
 - High:   <N>
 - Medium: <N>
 - Low:    <N>
<LINK_TO_DEP_ALERTS>
Number of code scanning alerts:
   - Critical: <N>
   - High:   <N>
   - Medium: <N>
   - Low:    <N>
<LINK_TO_CODE_ALERTS>
---------------------------
```

Critical is its own line even though the originally requested format had only High/Medium/Low —
folding 66 criticals into High would hide them.

**Mark stale and failed rows explicitly.** A repo whose build failed may still show alerts from an
earlier successful run; label those, and label repos that have never scanned successfully. Never
present a stale count as current.

Drive the file from a TSV + a small render script rather than hand-writing 18 blocks.

---

## Known noise, when reporting counts

High **code** counts are heavily inflated by duplication: `missing-x-frame-options`,
`missing-global-error-handler` and `debug-binary` fire repeatedly on the same `web.config` — the
source copy, each per-environment variant, and the `bin/Release/...` build-output copy. 40 of
MFT's 56 code alerts were one rule on one file. Always say this when quoting a code-alert total.

`codeqlpathstoignore` on `AdvancedSecurity-Codeql-Init@1` can exclude `bin,obj` — **but only for
interpreted languages or when `buildtype: 'None'`**. It is inert for traced C# builds
(`buildtype: Manual`), which is most of this estate.

## Coverage facts worth restating in any report

- ADO CodeQL has **no T-SQL and no VB.NET analyser**. Unanalysable file counts: SAL.OnEvent
  12,309 `.sql` + 157 `.vb`; HWR.OnEvent 8,494 + 25; FS.Exchange 1,722; Tasman 823; PTR 152. A low
  "% analysed" is expected, not a broken scan.
- ADO dependency scanning supports Cargo, CocoaPods, Go, Gradle, Maven, npm, NuGet, pip, pnpm,
  RubyGems, Yarn — **not Composer/PHP**.
- No pipeline runs `npm install` and mirrors carry no `node_modules`, so CodeQL cannot follow
  imports into dependency bodies. First-party source is fully analysed.
- `FS.Sandfield.FS.Exchange` has **no npm dependency coverage** — its JS libraries are vendored as
  committed files with no manifest.
- `package-lock.json` files missing `name`/`version` are silently dropped by Component Detection.

## Shell constraints

- One simple command per Bash call. No shell variables, `$var` expansions, or `for`/`while` loops
  typed into a Bash call — put those in a script file and run the file.
- Avoid `=` in any argument that does not start with `-`, including inside quoted strings and URL
  query strings. Alert deep links contain `=`, so write them to a file rather than echoing them
  in a command.
- Never combine a leading `cd` with a redirect or write; use `git -C <path>` and absolute paths.
- Prefer `rg` over grep and `fd` over find. Never pass `-r` to rg.
- Writes to `~/.claude/**` are denied to Bash; use the Write/Edit tools there.
