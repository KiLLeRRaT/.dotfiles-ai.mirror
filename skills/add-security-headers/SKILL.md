---
name: add-security-headers
description: Add HTTP security response headers (CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy, HSTS) to a Sandfield/SAL ASP.NET Core portal, and remove X-Powered-By/Server. Covers the mandatory pre-flight audit that stops a CSP from breaking the app, the web.config-vs-middleware decision, per-host variations, the falsifiable test suite, and the traps that make a green build ship a dead or broken feature. Use when asked to "add security headers", "fix the securityheaders.com grade", "add a CSP", "harden the response headers", or when a security scan reports missing headers.
---

## Overview

Sandfield's SAL.Portal-family apps ship with **no security headers at all** and leak
`X-Powered-By: ASP.NET`. Most deliver a CSP only as a `<meta http-equiv>` tag, which header scanners
cannot see and which silently ignores `frame-ancestors` — so these portals have no working
clickjacking protection either.

This skill adds the headers from application middleware, promotes the CSP to a real response header
with a per-request nonce, and removes the server-identifying headers.

**The hard part is not the middleware — it is the pre-flight audit.** Moving a CSP from one `<meta>`
tag to a response header changes it from governing *one document* to governing *every response*.
Everything that response now newly covers can break. Section 1 is not optional.

---

## 1. Pre-flight audit — do all of this BEFORE writing code

Every item here has caused a real bug. Record the answers; they drive Section 2.

### 1.1 Identify the deployed host by page title, never by config

Grepping a `BaseUrl`-looking key is unreliable — in SSO handoff config those values are the
*downstream* portal's URL, not the repo's own. Fetch and read `<title>`:

```bash
curl -sS -H 'Accept: text/html' https://<host>/ | rg -o '<title>[^<]*</title>|src="[^"]*\.js"'
```

Cross-check against the candidate repos' committed `ClientApp/public/index.html` titles.

Known KR mapping (counter-intuitive — verify anyway):

| Host | App | Title |
|---|---|---|
| `customer.` / `uatcustomer.kiwirailfreight.co.nz` | **MyKR** | `KiwiRail Booking Portal` |
| `cv.` / `uatcv.kiwirailfreight.co.nz` | **CV2** | `CV Portal` |
| `railfreight.` / `railfreight-uat.` | Dynamics 365, **not Sandfield** | — |

### 1.2 Probe the live headers — with the right Accept header

```bash
curl -sS -o /dev/null -D - -H 'Accept: text/html' https://<host>/
```

**`Accept: text/html` is mandatory.** `RewriteIndexHtmlMiddleware` only fires on it; a bare curl
returns the raw unsubstituted template with literal `[NONCE_REPLACE]` / `[CSP_CONTENT_REPLACE]`
tokens, which looks exactly like a broken deployment and is not.

securityheaders.com blocks automated fetches (403) — probe directly instead.

### 1.3 Determine the hosting model — this decides `web.config`

```bash
rg -n -i 'appType|AzureRmWebAppDeployment' azure-pipelines/
fd -H -t f Dockerfile
```

- **`appType: 'webApp'`** → Windows App Service, in-process ANCM behind IIS → `web.config` applies.
- **Dockerfile / `mcr.microsoft.com/dotnet/aspnet`** → Linux container, Kestrel direct → **no IIS**,
  so a `web.config` does nothing and `X-Powered-By` is never set in the first place.

### 1.4 Does it need a nonce?

```bash
cat src/*.Web/ClientApp/public/index.html
fd -H -t f RewriteIndexHtmlMiddleware.cs
rg -n -i 'InlineChunk|inlineRuntime' src/*.Web/ClientApp/webpack.config.js
```

A nonce is needed **only if** `index.html` contains inline `<script>` blocks. If `HtmlWebpackPlugin`
injects `<script src=…>` with no inline-runtime plugin and there is no `RewriteIndexHtmlMiddleware`,
`script-src 'self'` is sufficient — **do not add nonce plumbing for its own sake.**

### 1.5 ⚠ Scan for inline event handlers in server-rendered HTML — THE critical check

This is the check whose omission broke MyKR's sign-in.

```bash
rg -n -i 'onload=|onclick=|onsubmit=|javascript:' src --glob '*.cs' --glob '*.cshtml' --glob '*.html'
rg -n 'text/html' src --glob '*.cs'      # ContentResult HTML responses
rg -n -c 'Content\(' src --glob '*.cs'   # then check each hit is not NoContent()
```

Also check for Razor views, `UseStatusCodePages`, `UseExceptionHandler`,
`UseDeveloperExceptionPage`, and `wwwroot/*.html`.

**A nonce cannot authorise an inline event handler** — nonces do not apply to them, and hashes only
do with `'unsafe-hashes'`. The fix is always to change the page, never to weaken the policy:

```csharp
// BEFORE — blocked by CSP
"</head><body onload=\"document.forms[0].submit()\">"

// AFTER — nonced script as the last element in body
"</head><body>"
…form…
$"<script nonce=\"{encoder.Encode(nonce)}\">document.forms[0].submit();</script>"
```

**Known estate instances** of the OIDC Form-Post auto-submit page:
- `KR.MyKr.Portal/src/…/Controllers/SsoHandoffController.cs` (fixed)
- `SAL.Portal/src/Sandfield.Portal.Web/Areas/SalLogin/Controllers/AuthController.cs` — **vendored**
- `SAL.Login/src/Sandfield.Login/Areas/SalLogin/Controllers/AuthController.cs` — **vendored**

The SAL.Portal one is reachable from any host that calls `AddSalPortal` + `MapControllers` **and**
configures `Sandfield.Portal.Web.Settings:SalLoginOptions:Handoff:Targets`. Check for that config —
if present, the break is live, not latent. Fixing the vendored repos needs the host to publish a
nonce the framework can read: raise it, do not patch unprompted.

### 1.6 Enumerate every external origin the browser needs

A default `img-src 'self'` will break any app whose images are absolute external URLs.

```bash
rg -n -o -i 'https?://[a-z0-9.-]+' src --glob '*.cs' | rg -o -i 'https?://[a-z0-9.-]+' | sort -u
rg -n -o -i 'https://[a-z0-9._/-]+' src/*.Web/ClientApp/src | sort -u
rg -n -i 'fonts.googleapis|fonts.gstatic|cdn\.|unpkg|jsdelivr' src/*.Web/ClientApp
rg -n -i 'WebSocket|wss://|EventSource|signalR' src/*.Web/ClientApp/src
rg -n -i '<iframe|<embed|createObjectURL' src/*.Web/ClientApp/src
```

Separate **browser-facing** from **server-side** origins — a SendGrid or Gemini API key in config is
server-side and needs no CSP entry. Check seed data and DB-stored URLs too: SAIR's product images are
absolute `res.cloudinary.com` URLs in `Data/ProductSeedData.cs`, and `img-src 'self'` would have
broken every image in the portal.

Confirm each candidate is actually *reachable* — an `@import` in a stylesheet nothing imports does
not justify a `font-src` entry.

### 1.7 Can the app see HTTPS? (decides HSTS)

```bash
rg -n -i 'ASPNETCORE_URLS|EXPOSE' Dockerfile docker-compose.yml
rg -n -i 'UseForwardedHeaders' src
```

If TLS terminates upstream (`http://+:80` in a container) and the app does **not** call
`UseForwardedHeaders`, then `Request.IsHttps` is always false and an HSTS gate will silently never
fire. Options: add `UseForwardedHeaders` (needs the proxy topology), or **omit HSTS entirely** —
and omit its option properties too, so there is no dead flag. Ask; do not guess.

### 1.8 Does the test suite actually run?

```bash
rg -n 'Tests' src/*.slnx
```

A `<Build Solution="Debug|*" Project="false" />` on the test project means `dotnet test` **runs zero
tests and exits 0** — a green no-op. Establish the *before* count, not just the after.

---

## 2. Implementation

Reference implementations, in increasing order of divergence:
`KR.Orca.CommercialVehicles2` → `KR.MyKr.Portal` → `SAL.Portal.ProjectTemplate.DotNet` → `SAIR.SpecificationPortal`.
Read `docs/architecture/security-headers.md` in CV2 first. **Keep implementations byte-identical
modulo names** — divergence between them is itself a defect.

### Files

| File | Purpose |
|---|---|
| `Models/SecurityHeadersOptions.cs` | options + `CSPHeaderItem { Header, Values }` |
| `Services/ContentSecurityPolicyBuilder.cs` | builds the policy; appends `frame-ancestors 'none'` |
| `Middlewares/SecurityHeadersMiddleware.cs` | emits the headers |
| `web.config` | **IIS hosts only** — see below |

Config section: alongside the existing `RewriteIndexHtmlSettings` under the app's root settings
section, or a standalone top-level section if the repo already uses that shape (SAIR).

### Defaults

```
X-Content-Type-Options: nosniff
X-Frame-Options: DENY
Referrer-Policy: strict-origin-when-cross-origin
Permissions-Policy: accelerometer=(), camera=(), geolocation=(), gyroscope=(),
                    magnetometer=(), microphone=(), payment=(), usb=()
Strict-Transport-Security: max-age=31536000; includeSubDomains     ← no preload, ever
```

Do **not** set `X-XSS-Protection` — deprecated, ignored, and its legacy filter introduced
vulnerabilities. Do not add it back because a scanner asks for it.

`preload` is effectively irreversible and applies to the registrable domain — an infrastructure
decision, not an application one.

### Non-negotiable invariants

1. **Register near the TOP of the pipeline**, immediately after `UseSerilogRequestLogging` and before
   `UseExceptionMiddleware`. See trap #1.
2. **Publish the nonce unconditionally, before the `Enabled` early-return**, and read it in
   `RewriteIndexHtmlMiddleware` with **no `??` fallback**. See trap #2.
3. **Set headers inside `Response.OnStarting`**, assigning (`headers[x] = v`) not appending.
4. **`Build()` returns `string.Empty`** when `CSPHeaderList` is null/empty; the middleware then omits
   only the CSP header and still emits the others. This runs on every response — throwing here takes
   out every API call and static asset.
5. **`frame-ancestors 'none'` is appended in code**, not read from config, so an edit cannot drop it.

### web.config — IIS hosts only

The *only* thing it does, and the only thing middleware cannot:

```xml
<httpProtocol><customHeaders><remove name="X-Powered-By" /></customHeaders></httpProtocol>
<security><requestFiltering removeServerHeader="true" /></security>
```

**No `<handlers>` or `<aspNetCore>` element** — the SDK publish transform injects those and
hand-writing them breaks the deploy. Verify with `dotnet publish` that the generated file contains
both your block and the SDK's `aspNetCore` element.

Always add `builder.WebHost.ConfigureKestrel(o => o.AddServerHeader = false);` — belt-and-braces on
IIS, load-bearing on Linux.

### Per-repo variation

| | IIS host | Linux container |
|---|---|---|
| `web.config` | yes | **no** — does nothing |
| `X-Powered-By` | via web.config only | never set |
| `Server` | web.config + Kestrel | Kestrel only |
| HSTS | yes | only if `UseForwardedHeaders` is configured |

### Rollout: report-only first when no CSP existed

If the app had **no CSP at all**, add a `ReportOnly` bool defaulting to **true**, emitting
`Content-Security-Policy-Report-Only`. Violations land in the console instead of breaking the page.
Tests must assert both directions so the mode cannot drift. Tell the user explicitly that until they
flip it, the CSP protects nothing — and name flipping it as a follow-up task.

---

## 3. Tests — and how they go vacuously green

Put them in the existing test project; create one only if the repo has none (a real decision — ask).

Cover: full header set; all three HSTS gate conditions (Production+HTTPS emits, Development omits,
plain HTTP omits); `frame-ancestors 'none'`; CSP nonce equals the published `HttpContext.Items` value;
nonce differs across two requests; `Enabled=false` writes no headers **but still publishes the nonce**;
null and empty `CSPHeaderList` each omit only the CSP; headers assigned not appended; and the
end-to-end nonce-parity test composing `SecurityHeadersMiddleware` + `RewriteIndexHtmlMiddleware`.

### The harness trap

`DefaultHttpContext`'s `HttpResponseFeature.OnStarting` is an **empty no-op that silently discards
callbacks**. A naive test sees zero headers and every "header is absent" assertion passes
**vacuously**. Substitute a `RecordingResponseFeature : HttpResponseFeature` that captures and fires
the callbacks, with an explicit `FeatureCollection` (`IHttpRequestFeature`, the recording feature,
`StreamResponseBodyFeature`). Copy MyKR's.

For the nonce-parity test construct `RewriteIndexHtmlMiddleware` with `isDevelopment: true` so it
reads the buffered response body and needs no `ClientApp/build/index.html` on disk.

### Falsification is mandatory

For every assertion: break the production behaviour, confirm the test fails, restore, confirm green.
Report the observed failure message for each. Mutate and restore with `Edit` only — **never**
`git checkout`/`restore`/`stash`; new production files are untracked, so `git diff` will not reveal a
bad restore. Re-read each mutated file to confirm.

---

## 4. Traps

1. **`app.UseSpa(...)` is terminal.** It rewrites the path, runs SPA static files, and throws if
   missing — it never calls `next`. Any **request-time middleware** after it is dead code. Register
   yours near the top; do not copy the bottom-of-file placement.
   Be precise about what is actually dead there, because the two existing calls differ:
   `UseHttpsRedirection()` genuinely never executes, but **`UseSalPortal()` works** — it is not
   middleware, it is an `app.UseEndpoints(...)` call whose route registration is a *startup-time*
   side effect into the shared `EndpointDataSource`, matched by the early `UseRouting()` and executed
   by the earlier `UseEndpoints(… MapControllers())`. Only its duplicate `EndpointMiddleware` is
   unreachable. Do not "fix" either line as part of this work.
2. **Nonce divergence fails only in deployed environments.** If the header's nonce and the HTML's
   nonce disagree, every script is blocked — with a green build and passing unit tests.
3. **Nothing tests registration position.** Move the middleware below `UseSpa` and every test still
   passes while the feature is completely dead.
4. **Config arrays merge by index.** A positional override is coupled to the base array's ordering.
   Re-declare the whole array in an environment override. `KR.MyKr.Portal`'s dev CSP override is both
   positional *and* mis-nested at the file root, so it binds to nothing and never has — do not copy
   that shape, and verify any override actually binds rather than trusting the JSON.
5. **`connect-src 'self'` blocks the webpack dev-server HMR websocket** — it is a different port, so
   a different origin. Needs a Development-only override.
6. **`dotnet test` may run zero tests and exit 0** (see 1.8). Demand before/after counts.
7. **MSBuild multi-node fails in the Claude sandbox** with `SocketException (13): Permission denied`
   on named pipes — looks like a build error but names no source file. Use `-m:1`.
8. **`X-Powered-By` removal is unverifiable locally** — IIS is not in the loop under Kestrel. Only a
   deployed slot confirms it.
9. **Chrome's `unload` deprecation reports as "Permissions policy violation"** even when your header
   never mentions `unload`. In dev it comes from webpack's bundled sockjs-client. Not yours.

---

## 5. Documentation to write

- `docs/architecture/security-headers.md` — full and self-contained for the first repo and for the
  project template (generated projects have no sibling repo to reference); for subsequent repos a
  short pointer doc listing only that repo's divergences.
- `docs/todo/` entries for anything found but deliberately not fixed (unreachable calls after `UseSpa`,
  mis-nested dev overrides, test suites that do not run).

## 6. Report to the user

State plainly: what is verified locally, what can only be verified on a deployed slot
(`X-Powered-By`), and what needs a browser (report-only console). Never stage or commit. If the CSP
was promoted from a `<meta>` tag, say so prominently — the first click through a server-rendered page
is the real acceptance test.
