---
name: review-security
description: Master security-audit orchestrator. Runs every registered security review skill (IDOR, SQL injection, and any future review-* audit skills) against a target codebase and synthesizes their per-skill reports into one consolidated, severity-ranked security report. Use when asked to "review for security", "run a security audit", "full AppSec review", "run all security checks", or similar. Adding a new vulnerability class is as simple as creating a new review-* skill and adding one row to the registry below.
---

## Overview

`review-security` is an **orchestrator**, not an analyzer. It owns no detection logic of its own. Its job is to:

1. Resolve the target (which repo / which scope).
2. Discover the set of registered security-audit member skills.
3. Invoke each member skill against the target, capturing its structured report.
4. Synthesize every member report into one consolidated, severity-ranked **Security Review Report**.

Each member skill is a self-contained audit for one vulnerability class (e.g. `review-idor`, `review-sql-injection`). They already share a common output contract — per-finding `CLEAN | SUSPICIOUS | VULNERABLE` verdicts with line-cited evidence, caveats, and out-of-scope side findings — which is what makes them composable here.

To add a new vulnerability class to the suite: create a new `review-<class>` skill that follows the **Member skill contract** below, then add one row to the **Registry**. No other changes needed.

---

## Registry — the canonical member set

These are the security-audit skills this orchestrator runs. **This table is the source of truth.** To enroll a new audit, append a row.

| Member skill | Vulnerability class | Invoke via |
|---|---|---|
| `review-idor` | Insecure Direct Object Reference / broken object-level authorization | `Skill: review-idor` |
| `review-sql-injection` | SQL injection | `Skill: review-sql-injection` |

> Auto-discovery (sanity check, not a replacement for the registry): the available skills are listed in the session context. Any skill whose name matches `review-*`, whose description reads as a security/vulnerability audit (mentions "audit", "vulnerability", "AppSec", or the `CLEAN/SUSPICIOUS/VULNERABLE` verdict scheme), and which is **not** already in the registry, **not** `review-pr` (general code review), and **not** `review-security` itself, should be surfaced to the user as a candidate addition — offer to add it to the registry — but do not silently run an unregistered skill.

---

## Member skill contract

For a skill to participate cleanly in synthesis it must emit a report containing at least:

- **Scope** — what was examined (files/dirs, counts).
- **Verdict** — `CLEAN` or `ISSUES FOUND`.
- **Findings** — per item, a `CLEAN | SUSPICIOUS | VULNERABLE` classification with `file:line` evidence and a severity.
- **Caveats / verification gaps** — anything unverified (binary-only deps, untraced chains).
- **Out-of-scope side findings** — issues spotted that fall outside this skill's class.

`review-idor` and `review-sql-injection` already satisfy this. Hold new member skills to the same shape.

---

## Workflow

### 1. Resolve the target and scope

- **Target repo:** default to the current working directory. If the user named a project (e.g. "audit TIL.Orca"), resolve it under `~/source/` per the global Sandfield/SAL source policy.
- **Scope:** full repo by default. If the user scoped it ("just the Crm.WebApi project", "only the controllers changed in this PR"), carry that scope through to every member skill so they all audit the same surface.
- Confirm the resolved target back to the user in one line before launching the audits.

### 2. Select the member skills to run

- Default: every skill in the **Registry**.
- If the user asked for a subset ("just SQLi and IDOR", "skip the SQL injection pass"), honour it and record which were skipped.
- Run the auto-discovery sanity check (see Registry note). If a candidate is found, mention it and ask whether to include it — don't block the run waiting.

### 3. Run each member audit

Invoke each selected member skill **via the Skill tool**, one at a time, passing the resolved target/scope. Each member skill manages its own context (they delegate heavy per-file reads to Explore subagents internally), so sequential invocation in the main session is correct and keeps each report intact.

For each member skill:

- Invoke it scoped to the target from step 1.
- Capture its full structured report verbatim — you'll fold it into the consolidated report and also append it.
- If a member skill errors or its source/deps can't be verified, record that as a **run gap** rather than dropping it silently. A skill that couldn't complete is not a `CLEAN` result.

Do **not** re-derive or second-guess a member skill's grep recipe here — that logic lives in the member skill. The orchestrator's job is to run it and aggregate.

### 4. Normalise and merge findings

Pull every finding from every member report into one list, tagged with its source skill and vulnerability class. Normalise severity to a common scale (`Critical | High | Medium | Low | Info`):

- `VULNERABLE` → Critical/High depending on the member skill's stated severity and exploitability.
- `SUSPICIOUS` → Medium/Low (unverified or conditional).
- Out-of-scope side findings → keep their reported severity, but flag the class.

De-duplicate where two skills flag the same `file:line` from different angles — keep both lenses but note they're the same locus.

### 5. Produce the consolidated report

```
# Security Review Report — <target>

## Scope
- Target: <repo / path>
- Scope: <full repo | named projects | PR diff>
- Member audits run: <list> (skipped: <list, with reason>)
- Date: <today>

## Overall verdict: <CLEAN | ISSUES FOUND>
<one-paragraph executive summary: worst severity present, count by class>

## Consolidated findings (severity-ranked)
| Severity | Class | File:Line | Verdict | Issue | Fix pointer | Source skill |
| Critical | SQLi  | ...       | VULN    | ...   | ...         | review-sql-injection |
| High     | IDOR  | ...       | VULN    | ...   | ...         | review-idor |
| ...      | ...   | ...       | ...     | ...   | ...         | ... |

## By vulnerability class
### IDOR — <CLEAN | ISSUES FOUND>
<one-line summary + counts>
### SQL injection — <CLEAN | ISSUES FOUND>
<one-line summary + counts>
<...one subsection per member skill that ran...>

## Verified-safe patterns observed
<the correct patterns each member skill confirmed, with file examples — gives the report credibility>

## Caveats / verification gaps (aggregated)
<union of every member skill's caveats: binary-only deps, untraced chains, source not located>

## Run gaps
<any member skill that errored or could not complete, and why — these are NOT clean>

## Out-of-scope side findings (aggregated)
<non-targeted issues spotted across all passes: info disclosure, SSRF, missing authz, validation gaps>

## Suggested remediation order
<concrete next steps, highest-risk first>

---

## Appendix — full member reports
<each member skill's complete report verbatim, under its own heading>
```

### 6. Notify on completion (optional)

For long audits on large repos, consider sending a Google Chat notification when the consolidated report is ready (the `google-chat-alberts-copilot` skill), so the user doesn't have to babysit the run.

---

## Guidelines

- **Orchestrate, don't re-implement.** Never copy a member skill's greps or detection logic into this file. If a detection needs improving, fix it in the member skill — every project that runs `review-security` then benefits.
- **One target, one scope, all skills.** Every member audit must examine the same surface, or the consolidated verdict is meaningless. Resolve scope once, pass it through.
- **A skill that couldn't run is not CLEAN.** Distinguish "audited and clean" from "didn't complete". Put the latter under **Run gaps**, and never let it inflate the clean count or soften the overall verdict.
- **Preserve member caveats — don't launder them.** If `review-sql-injection` says "library implementation assumed correct, source not located", that caveat must survive into the aggregated caveats. The overall verdict is only as strong as its weakest verified link.
- **Severity is cross-class.** A `SUSPICIOUS` SQLi can outrank a `VULNERABLE` low-impact IDOR. Rank the consolidated table by real risk, not by the order skills ran.
- **Keep CLEAN classes terse.** A class with no findings gets one line in "By vulnerability class". The value of the report is the cross-class severity ranking and the aggregated caveats.
- **Extensibility is the point.** When you notice a recurring vuln class that isn't covered (CSRF, SSRF, auth bypass, secrets handling, deserialization), suggest creating a dedicated `review-<class>` skill and enrolling it here — that's how this suite grows.
- **Adding a member is a two-step, zero-logic change:** (1) create the `review-<class>` skill following the Member skill contract; (2) add one row to the Registry. If both are done, this orchestrator picks it up with no further edits.
