---
name: review-idor
description: Audit a C#/.NET codebase for Insecure Direct Object Reference (IDOR) vulnerabilities. Examines GET/PUT/DELETE/PATCH controllers that accept object IDs and checks whether the authenticated user's identity is actually bound to the resource before it is returned or mutated. Produces a per-endpoint CLEAN / SUSPICIOUS / VULNERABLE verdict. Use when asked to "review for IDOR", "check ownership validation", "authorization audit", or similar on a SAL/Sandfield/Orca-style codebase.
---

## Overview

Perform a focused IDOR audit of a .NET codebase. The audit walks every HTTP-reachable entry point — WebAPI controllers and MVC controllers — that accepts an object identifier (route param, query param, or body field) on a GET, PUT, DELETE, or PATCH method, then asks: *does the code actually verify the authenticated user is allowed to access that specific record?*

"Is the request authenticated?" and "does this user own this record?" are two separate questions. Many auth attributes answer only the first. This audit looks for the second.

The output is a structured report: per endpoint → `CLEAN | SUSPICIOUS | VULNERABLE` with file paths, line numbers, evidence, and fix pointers.

---

## Workflow

### 1. Discover the attack surface

Run these in parallel to enumerate controllers:

```bash
# All controller files (exclude packages/bin/obj)
fd -t f -e cs -E packages -E bin -E obj 'Controller\.cs$' Source/

# Also catch ASMX / WebForms AJAX entry points
fd -t f -e cs -E packages -E bin -E obj '\.(aspx|asmx)\.cs$' Source/
```

Note the count. If > ~25 files, delegate the per-file read to an Explore subagent rather than reading every file sequentially.

### 2. Identify ID-accepting action methods

For each controller, look for HTTP action methods that accept an identifier. The most reliable grep:

```bash
# Route/query ID parameters on mutating or retrieval actions
rg -n --type cs -A 3 '\[(HttpGet|HttpPut|HttpDelete|HttpPatch|HttpPost)\]' Source/ \
  | rg -i '(id|ID|Id|bookingid|bookingID|userid|userid|orderid|ssoid|accountid|number)\b'

# Also catch route-template IDs like {bookingID} or {id}
rg -n --type cs '\[Route\(".*\{[a-zA-Z]*[Ii][Dd][a-zA-Z]*\}' Source/
rg -n --type cs '\[Route\(".*\{[a-zA-Z]*[Nn]umber\}' Source/
```

Build a list of every `(file, method, HTTP verb, ID param name)` tuple.

### 3. Grep for ownership / claims-binding patterns

Run these across the full `Source/` tree (excluding `packages/`, `bin/`, `obj/`):

**Claim extraction — a necessary precondition for ownership validation:**

```bash
rg -n --type cs '(User\.FindFirst|User\.Claims|ClaimsPrincipal|HttpContext\.User|\.FindFirstValue|GetUserId\(\)|NameIdentifier)' Source/
```

**Session-scoped identity used as ownership proof:**

```bash
# Sandfield/Orca pattern — OrcaContextState binds the session to an agency/sales channel
rg -n --type cs '(OrcaContextState|AgencyID|SalesChannelID|OnlineCustomerID)' Source/

# Generic ownership assertions
rg -n --type cs -E '(\.UserId\s*!=|\.OwnerId\s*!=|\.AgencyId\s*!=|Forbid\(\)|403|StatusCode\(403\))' Source/
```

**B2C JWT token decoded and sub extracted (correct):**

```bash
rg -n --type cs '(token\.Subject|\.Claims\[|JwtSecurityToken|ValidateAndDecode)' Source/
```

**Body-supplied identity fields that bypass JWT claims (IDOR-prone):**

```bash
rg -n --type cs -E '\.(SsoId|AccountId|UserId|CustomerID|ContactId)\b' Source/
rg -n --type cs 'CreateOrcaBLSession' Source/
```

**Auth attributes — catalogue what each one actually checks:**

```bash
rg -n --type cs '\[(Authorize|APIAuthorise|AuthorisedSession|AuthorizedSession|OrcaAuthorise)\b' Source/
```

### 4. Classify each auth attribute

Before classifying individual endpoints, read the implementation of each auth attribute used in the codebase. Categorise each as one of:

| Category | What it proves |
|---|---|
| **Authentication-only** | Token/session is valid — proves "logged in", nothing about resource ownership |
| **Role/permission gated** | Token is valid AND caller has a named role or policy — still proves nothing about owning the specific record |
| **Identity-binding** | Token is validated AND a claim (e.g. `sub`) is extracted and made available for ownership checks downstream |

In Sandfield/Orca codebases the typical attributes are:

- `[APIAuthorise]` — validates a session token header. **Authentication-only.** Does not bind any claim to `HttpContext` for downstream use.
- `[AuthorisedSession("role", Mule)]` — calls a Mule token service. **Role-gated.** Does not extract a user identity.
- `[AuthorisedSession("role", B2C)]` — validates JWT signature, audience, and issuer via `B2CTokens.ValidateAndDecodeAsync`. **Authentication-only** unless the decoded token's `sub` claim is explicitly extracted and compared to the request's ID parameter. Check whether the controller action reads `token.Subject` and asserts it matches the requested resource.

### 5. Classify each ID-accepting endpoint

For each `(file, method, HTTP verb, ID param)` tuple from step 2, ask these questions in order:

1. **Is there any auth attribute?** If no — `VULNERABLE (no auth)`.
2. **Does the auth attribute only prove "logged in" or "has role"?** If yes, continue to 3.
3. **After loading the resource, is there an ownership assertion?** Look for: comparing a session/claim value against the loaded record's owner field (e.g. `if (booking.AgencyID != _session.AgencyID) return Forbid()`). If yes — `CLEAN`.
4. **Are user-identity fields (SsoId, AccountId, etc.) taken from the request body or URL rather than the validated token?** If yes and there is no assertion that these match the token's claims — `VULNERABLE (identity bypass)`.
5. **Is the resource loaded and returned/mutated without any ownership check?** — `VULNERABLE (missing ownership check)`.
6. **Is the ownership check present but relies on an unverified chain** (e.g. session object whose initialization can't be fully traced)? — `SUSPICIOUS`.

### 6. Trace the ownership-check chain

For endpoints where ownership appears to rely on a session or context object (e.g. `_orcaSession.OrcaContextState`), confirm:

- Where is the session object constructed/injected?
- Is its identity sourced from the validated token, or from a request parameter the caller controls?
- Can the caller influence the session identity independently of their token?

Flag any case where the session identity can diverge from the token identity as `SUSPICIOUS` or `VULNERABLE` depending on severity.

### 7. Caveats — surface verification gaps

If auth attribute implementations or business-layer ownership checks live in binary-only `Sandfield.*` / `SAL.*` NuGet packages, follow the global CLAUDE.md policy:

1. Look in `~/source/` for the matching repo first.
2. If not found locally, list it as a verification gap in the report — do not silently treat unverified code as safe.
3. Ask the user before falling back to decompilation.

### 8. Produce the report

```
# AppSec Audit Report — IDOR Review

## Scope
- N controllers across <project-list>
- Endpoints with ID parameters examined: N

## Auth attributes in this codebase
<one-line per attribute: name, what it actually proves, whether it extracts identity for downstream use>

## Verdict: <CLEAN | ISSUES FOUND>

## Findings

### VULNERABLE
| File:Line | Verb + Route | ID Param | Auth Attribute | Missing Check | Fix |
| ...       | ...          | ...      | ...            | ...           | ... |

### SUSPICIOUS
| File:Line | Verb + Route | ID Param | Concern | Recommendation |
| ...       | ...          | ...      | ...     | ...            |

## CLEAN endpoints
<one line per endpoint, or grouped by pattern>

## Verified ownership patterns observed
<the 1–3 patterns the codebase uses correctly, with file examples and line numbers>

## Caveats / verification gaps
<binary deps not verified, indirect session chains not fully traced>

## Suggested fixes
<concrete per-finding remediation — what claim to extract, where to assert it>
```

---

## Guidelines

- **The core question is always:** does the validated token's identity constrain which record can be accessed? Auth middleware that doesn't extract a claim usable downstream is authentication, not authorization.
- **Cite line numbers** for every finding and for every "clean" pattern used as evidence.
- **Don't conflate HTTP 401 vs 403.** A 401 means "not authenticated". A 403 means "authenticated but not allowed to access this record." IDOR vulnerabilities return 200 when they should return 403.
- **Body-supplied identity fields are a red flag.** In Orca/CRM APIs, request models often carry `SsoId`/`AccountId`. If these are used to construct a session without asserting they match the token's `sub`, any authenticated user can impersonate any other.
- **Parallelise all greps from step 2 and 3.** They are independent and can run in a single message.
- **Spot-check CLEAN verdicts.** Read at least 2–3 "CLEAN" files fully, especially any that use `_orcaSession` — confirm the session is initialized from token claims, not from a request parameter.
- **Do not over-claim.** Use "CLEAN given the verified ownership pattern" rather than "no vulnerabilities" when the ownership chain passes through a binary-only dependency.
- **Be terse about CLEAN files.** One line per CLEAN endpoint is enough; the value is in VULNERABLE/SUSPICIOUS findings and the verified pattern evidence.
- **Flag adjacent issues in a separate section.** While walking controllers you will spot missing `[Authorize]` on unrelated endpoints, CSRF exposure on state-changing GETs, `ex.Message` leaked to clients, etc. Record them briefly under "Out of scope side findings" — don't drop them, but don't let them inflate the IDOR finding count.
