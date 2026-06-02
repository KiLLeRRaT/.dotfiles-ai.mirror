# Why this skill exists

Created on 2026-06-02 while doing an AppSec / SQL-injection audit of the **TIL.Orca** codebase (`~/source/TIL.Orca`).

## The repeating shape

TIL.Orca, like the rest of the SAL / Sandfield / Orca family of codebases, has the same structural fingerprint:

- A flat directory of WebAPI / MVC `Controllers/` per project.
- One or more `RemoteScripts/` directories containing WebForms `*.aspx.cs` / `*.asmx.cs` that act as ad-hoc AJAX entry points.
- A business-layer assembly (`*.BusinessLayer`, `*.Common`, etc.) where the real data access lives.
- Stored procedures invoked via `SqlCommand`/`SqlDbType`-typed `Parameters` or via the binary `Sandfield.Data.Dynamic` library (`DB.Query("[dbo].[stp]", new SqlParams(new { … }))`).

The recipe for a thorough SQLi audit is identical each time:

1. Enumerate every entry-point file under `Controllers/` and `RemoteScripts/`.
2. Run a curated set of greps for raw SQL, dynamic LINQ, and string-built `CommandText`.
3. Read each flagged file plus a sample of "clean-looking" files to confirm the safe pattern.
4. Trace one or two indirect call chains into the business layer to make sure delegation doesn't hide a vulnerable helper.
5. Surface binary-only dependencies (`Sandfield.Data.Dynamic`, etc.) as verification gaps rather than silently treating them as safe.
6. Emit a structured per-file verdict report.

Without a skill, each audit means re-deriving the grep set, re-discussing exclusion paths, and re-explaining the difference between SQLi and adjacent issues (SSRF, info-disclosure via `ex.Message`, missing input validation). With the skill, the recipe is fixed and the output is consistent across audits — making it easy to compare a before/after audit on the same codebase, or to standardise the deliverable across the SAL/Orca family.

## What the audit revealed (sanity check on the skill's value)

The TIL.Orca audit produced **0 SQLi findings** but ~5 non-SQLi side findings that the audited team likely cares about — exactly the kind of payoff the skill is designed to surface in its "Out of scope" section. The verification gap around `Sandfield.Data.Dynamic` (binary-only, no source under `~/source/`) is the kind of caveat that needs to be stated explicitly every time, and the skill enforces that.
