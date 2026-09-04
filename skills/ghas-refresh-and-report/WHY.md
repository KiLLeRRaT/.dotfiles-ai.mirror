# Why this skill exists

Identified while rolling out GHAS committer-billing mirrors across the Sandfield estate
(`~/source-ghas`), 2026-08-25 to 2026-09-04. 18 repos: 11 newly flattened and pushed, 7
pre-existing mirrors refreshed, 1 (`FS.Sandfield.FS.Exchange.Website`) deliberately excluded.

## The core reason: in this workflow, success signals lie

Almost every check that *looks* like confirmation turned out to be worthless on its own, and each
one cost real time to discover:

1. **A green GHAS build can scan nothing.** `AdvancedSecurity-Dependency-Scanning@1` placed after
   checkout but *before* the NuGet restore reports `Dependency Scanning has completed
   successfully` while detecting **zero** components. Component Detection reads restore output
   (`project.assets.json`), not `<PackageReference>`. A known-vulnerable `AutoMapper 13.0.1` —
   which NuGet's own audit flagged twice in the same build — never reached GHAS. Every one of the
   19 pipelines in the org had this ordering, so the estate's dependency scanning had been
   decorative for months.
2. **`advsec_get_alerts` returns `[]` unless `alertType` is passed.** This produced a confident,
   wrong "no alerts exist anywhere" conclusion, including a "control test" against two
   long-running mirrors that appeared to confirm it. The canary actually had 4 CodeQL alerts.
3. **`git commit --author=` leaves the human as committer**, and GHAS bills the *committer*. Every
   pre-existing mirror had this defect — the exact thing the mirrors exist to prevent.
4. **A pipeline definition resolves its YAML path against its default branch.** Two definitions
   pointed at a `azure-pipelines-ghas.yml` that existed only on a *different* branch, so they had
   never produced a scan and nobody noticed.
5. **An ADO repo's default branch can be years dead.** One mirror had been scanning a `master`
   whose tip was from 2019, while the live trunk had moved on.
6. **`az` auth expires daily**, and `az pipelines run` fails having queued nothing — while the MCP
   server, with separate auth, works fine.

Every one of those is silent. None produces a red build. A person re-running this next quarter
would rediscover them one at a time, which is precisely what this skill is for.

## What it saves

- The verification discipline: for each build, pull the dependency-scan **component count** and
  the CodeQL **files-analysed count**, because those are the only two numbers that prove a scan
  happened.
- The correct task order, with the reason, so nobody "tidies" dependency scanning back to the top.
- The alert-query gotchas: explicit `alertType`, the `0/1/2/3` severity mapping, and the 200-row
  cap that makes several totals floors rather than facts.
- The verified alert deep-link format (`?_t=dependencies` / `?_t=codescanning` plus `branch=`),
  which is not documented anywhere obvious and had to be supplied by hand.
- The `Original-Commit:` trailer lookup, which is how a flattened mirror commit maps back to the
  real source commit that was scanned.
- The judgement calls already made and signed off: leave the legacy committer defect alone; keep
  FS Website out of scope; the branch-selection rule and its two counter-intuitive traps (highest
  version number and highest sprint number are both *not* newest).
- The coverage caveats worth restating every time, so a low "% analysed" or an inflated
  `web.config` High count isn't mistaken for either a broken scan or a real risk spike.

## Project context

Built for `~/source-ghas` against `dev.azure.com/sandfield`, using
`~/scripts/Git/sync-new-commits-to-ghas.sh` (append-only replay),
`~/scripts/Git/flatten-repo-for-ghas.sh` (first-time flatten) and
`~/scripts/Git/rewrite-authors-to-sal-security.sh`. Complements the existing
`flatten-repo-for-ghas` skill, which covers creating a mirror but not refreshing, running, or
verifying one.
