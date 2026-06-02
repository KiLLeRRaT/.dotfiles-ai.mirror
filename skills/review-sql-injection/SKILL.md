---
name: review-sql-injection
description: Audit a C#/.NET codebase (controllers, RemoteScripts, downstream helpers) for SQL injection risks. Produce a per-file CLEAN / SUSPICIOUS / VULNERABLE verdict with grep evidence and severity. Use when asked to "review for SQL injection", "AppSec audit", "look for SQLi", or similar on a SAL/Sandfield/Orca-style codebase.
---

## Overview

Perform a focused SQL-injection audit of a .NET codebase. The audit walks every HTTP-reachable entry point — WebAPI controllers, MVC controllers, ASMX web services, and WebForms `RemoteScripts` `*.aspx.cs` — plus the downstream helpers reached from them, looking for raw SQL, dynamic query construction, and user input that reaches a query without parameterisation.

The output is a structured report: per file → `CLEAN | SUSPICIOUS | VULNERABLE` with line numbers, evidence, and remediation pointers. Verification gaps (binary-only NuGet dependencies, missing source) are surfaced explicitly rather than glossed over.

## Workflow

### 1. Discover the attack surface

Run these in parallel to enumerate entry points:

```bash
# Controller directories (exclude packages/bin/obj)
fd -t d -E 'packages' -E 'bin' -E 'obj' 'Controllers$' Source/

# RemoteScripts / ASMX directories
fd -t d -E 'packages' -E 'bin' -E 'obj' 'RemoteScripts$' Source/

# Loose code-behind in Booking/Default/Admin pages — sometimes hosts ajax-style entry points
fd -t f -e cs -E 'packages' -E 'bin' -E 'obj' '\.(aspx|asmx)\.cs$' Source/
```

Build the full file list. Note the count — if > ~30, plan to delegate the deep read to an Explore subagent in parallel rather than reading every file yourself.

### 2. Curated greps for SQLi-prone patterns

Run these greps across the entire `Source/` tree (not just controllers — downstream helpers matter too). Always exclude `packages/`, `bin/`, `obj/`, `Service References`, `Connected Services`, and `*.aspx.designer.cs`.

**Hard-evidence patterns (direct raw-SQL APIs):**

```bash
rg -n --type cs -E '(ExecuteSqlCommand|ExecuteSqlCommandAsync|ExecuteSqlRaw|FromSql|FromSqlRaw|FromSqlInterpolated|ExecuteStoreCommand|ExecuteStoreQuery|Database\.SqlQuery|System\.Linq\.Dynamic)' Source/
```

**String construction into SQL:**

```bash
# CommandText assignments that aren't a quoted constant
rg -n --type cs 'CommandText\s*=' Source/ | grep -vE 'CommandText\s*=\s*"[A-Za-z_\[\]\. ]+"\s*;'

# SqlCommand constructors with non-literal first arg
rg -n --type cs -E 'new SqlCommand\s*\(\s*(\$"|[a-zA-Z_][a-zA-Z_0-9]*\s*[,+)]|string\.Format)' Source/

# Inline SQL keyword strings
rg -n -i --type cs '"\s*(SELECT|INSERT|UPDATE|DELETE|EXEC|EXECUTE|MERGE|UNION)\b' Source/
```

**Dynamic LINQ / EF patterns:**

```bash
rg -n --type cs -E '\.Where\s*\(\s*"|\.OrderBy\s*\(\s*"|\.Select\s*\(\s*"' Source/
```

**Stored-proc names built from input:**

```bash
# Variables flowing into CommandText where CommandType is StoredProcedure — still SQLi if the proc name is user-controlled
rg -n --type cs -B 2 -A 2 'CommandText\s*=\s*[a-z][a-zA-Z_0-9]*\s*;' Source/
```

Catalogue every hit. A hit is only "real" once you've read the surrounding lines.

### 3. Verify the safe patterns

The audited codebases typically use one of three patterns. Verify each:

| Pattern | What to verify |
|---|---|
| `new SqlCommand("stp_Name", cn)` + `CommandType = StoredProcedure` + `Parameters.Add(name, SqlDbType.X, len).Value = …` | All parameters typed (not `AddWithValue`), correct lengths, `CommandType` actually set |
| Controller → business-layer call (`OrcaAPI.Manager.Method(...)`) | Trace into the BL method; confirm it ultimately uses the SP-with-typed-parameters pattern |
| `DB.Query("[dbo].[stp]", new SqlParams(new { … }))` (Sandfield.Data.Dynamic) | Verify `SqlParams` actually produces `SqlParameter` objects — see "Caveats" below |

For each entry-point file, classify:

- **CLEAN** — all data access via SPs with typed parameters OR via business-layer abstraction confirmed safe downstream.
- **SUSPICIOUS** — uses a pattern that is *probably* safe but couldn't be fully verified (e.g. binary-only dependency, deeply indirect downstream, missing source).
- **VULNERABLE** — string concatenation/interpolation in SQL, `FromSql*` with interpolated user data, user-controlled stored-proc name, `.Where("string")` with user input, etc.

### 4. Trace downstream helpers

For every controller that delegates to a manager (e.g. `OrcaAPI.BookingManager.Foo(userInput)`), grep for the manager class and read the method. Repeat one level deeper if the manager itself delegates. Flag any helper that:

- Builds a SQL string from its arguments
- Sets `CommandText` from a variable (even if `CommandType.StoredProcedure` — user-controllable proc names are still SQLi)
- Uses `AddWithValue` with unbounded user input (not SQLi but a type-coercion footgun worth noting)

### 5. Caveats — surface verification gaps explicitly

Some `Sandfield`/`SAL`-prefixed packages are referenced as compiled NuGet binaries. Per the global CLAUDE.md, **do not decompile DLLs without permission** — instead:

1. Look in `~/source/` for a matching repo (e.g. `Sandfield.Data.Dynamic` → check `~/source/SAL.SALCore*`, `~/source/SAL.Portal*`).
2. If the source isn't found locally, **list the missing dependency in the report as a verification gap** — e.g. "Widgets/Archive/PaymentGateway controllers depend on `Sandfield.Data.Dynamic.SqlParams` for parameterisation; source not located, library implementation assumed correct based on usage pattern."
3. Ask the user before falling back to decompilation. Do not silently treat unverified code as safe.

### 6. Out-of-scope side findings

While walking the files, note (but do not deeply investigate) other AppSec issues. Surface them in a separate "Out of scope" section so they're not lost:

- Echoing `ex.Message` to clients (information disclosure)
- Unencoded user input in outbound URLs / headers (SSRF, header injection, URL path injection)
- Missing `[Authorize]` / authorisation attributes on actions
- Mass assignment / over-posting on action parameters
- Lack of length/format validation (defence-in-depth even when SPs parameterise)

Be clear that these are *not* SQLi findings.

### 7. Produce the report

Structure the final report like this:

```
# AppSec Audit Report — SQL Injection Review

## Scope
- N files across <dir-list>
- Tree-wide sweep for raw-SQL patterns: <yes/no>

## Verdict: <CLEAN | ISSUES FOUND>

## Findings table (only if non-CLEAN)
| File | Lines | Severity | Issue | Recommendation |
| ...  | ...   | ...      | ...   | ...            |

## Safe patterns observed
<the 1–3 patterns the codebase uses, with file examples>

## Negative findings (patterns absent)
<what you grepped for and did NOT find — gives confidence>

## Caveats / verification gaps
<binary deps not verified, indirect call chains not fully traced, etc.>

## Out-of-scope side findings (non-SQLi)
<information disclosure, SSRF, missing authz, validation gaps>

## Suggested follow-ups
<concrete next steps>
```

## Guidelines

- **Trust but verify subagent output.** If you delegate the file-by-file walk to an Explore subagent, spot-check at least 2–3 of its "CLEAN" verdicts by reading the file yourself — particularly for any unusual data-access pattern.
- **Don't over-claim.** Use "CLEAN given the verified safe pattern" rather than "no vulnerabilities" when binary dependencies are in play.
- **Cite line numbers.** Every finding (or absence-of-finding evidence) should reference `file_path:line`.
- **Parallelise greps.** All the curated greps in step 2 can run in parallel in a single message.
- **Don't run grep on a vast tree without exclusions.** Always exclude `packages/`, `bin/`, `obj/`, `Service References`, `Connected Services`, and `*.designer.cs` — false positives drown the signal otherwise.
- **Migrator/seed scripts:** `*.Database.Migrator/*/Migration.cs` files frequently contain raw SQL with `Execute.Sql(...)` and string concatenation against app settings. These are deploy-time only, not request-time, and use values from `appsettings`/secrets — flag them in passing but do not classify as SQLi unless an attacker can influence the input.
- **Be terse about CLEAN files.** A one-line note per CLEAN file (or per directory if uniform) is enough — the value of the report is in the SUSPICIOUS/VULNERABLE findings and the verified-pattern evidence.
