# Why this skill exists

Created 2026-09-18 after adding HTTP security headers to four repos in one session:
`KR.Orca.CommercialVehicles2`, `KR.MyKr.Portal`, `SAL.Portal.ProjectTemplate.DotNet` and
`SAIR.SpecificationPortal`. Started from a securityheaders.com **F** on the CV2 portal.

## The repeating shape

Every SAL.Portal-family app in the estate has the same fingerprint:

- No security response headers at all, and `X-Powered-By: ASP.NET` leaking.
- A CSP delivered only as `<meta http-equiv="Content-Security-Policy">`, injected by a
  **copy-pasted** `RewriteIndexHtmlMiddleware` (identical file in CV2, MyKR, NZTR.OSC and the
  project template). Header scanners cannot see it, and a meta CSP silently ignores
  `frame-ancestors` — so none of these portals had working clickjacking protection.
- `app.UseSpa(...)` near the bottom of `Program.cs` — it is terminal, so any **request-time
  middleware** registered after it never runs. `UseHttpsRedirection()` sits there and is genuinely
  dead; `UseSalPortal()` also sits there but works, because it is an `app.UseEndpoints(...)` call
  whose route registration is a startup-time side effect. The trap is for anything *new* appended
  there.
- No estate-wide pattern to reuse: the OnEvent lineage has a `BaseSecurityHeadersMiddleware`, but
  SAL.Portal itself provides nothing and no hook to extend. `NetEscapades.AspNetCore.SecurityHeaders`
  is referenced by zero projects.

NZTR.OSC, SALHR and TGE still have the identical gap, so this will be run again.

## What the work actually cost

The middleware is ~60 lines and was right the first time. Everything expensive was elsewhere:

1. **A production regression I caused.** Promoting the CSP from a `<meta>` tag to a response header
   changed it from governing *one document* to governing *every response*. MyKR's
   `SsoHandoffController` renders an OIDC Form-Post page with
   `<body onload="document.forms[0].submit()">` and previously had no CSP at all. The header reached
   it and blocked sign-in. I had reasoned about API responses and static assets but not about other
   server-rendered HTML — and a nonce cannot authorise an inline event handler, so there is no
   cheap fix. Section 1.5 of the skill exists so that scan happens *before* shipping.

2. **A near-miss on SAIR.** Its product images are absolute `res.cloudinary.com` URLs in seed data.
   A default `img-src 'self'` would have broken every image in the portal. Caught only because the
   MyKR breakage had already taught me to enumerate what the policy newly covers.

3. **A hostname mapping I got backwards** by inferring from a `BaseUrl`-looking config key that was
   actually the downstream portal's callback. The whole opening investigation ran against MyKR while
   I believed it was CV2, and I overrode a correct memory to do it.

4. **Two classes of silently-green tests.** `DefaultHttpContext`'s `OnStarting` is a no-op that
   discards callbacks, so every "header is absent" assertion passes vacuously unless a recording
   response feature is substituted. And SAIR's `.slnx` excludes the test project from the Debug
   build, so `dotnet test` ran **zero tests and exited 0** — my stated acceptance check would have
   reported a pass. Both are now explicit checks.

5. **An unverified mechanism propagated into four repos' docs.** I claimed everything registered
   after the terminal `app.UseSpa(...)` was dead code, including `UseSalPortal()`. Wrong:
   `UseSalPortal()` is an `app.UseEndpoints(...)` call, and its route registration is a *startup-time*
   side effect into the shared `EndpointDataSource` — only its duplicate `EndpointMiddleware` is
   unreachable. Albert caught it with the obvious question I never asked myself: "then how do the SAL
   Portal routes work?" Before claiming a `Use…` call does nothing, establish whether it is
   request-time middleware or a startup-time registration.

## Why a skill is worth it

Without it, each repo means re-deriving: which headers, whether `web.config` can help (it depends
entirely on IIS vs Linux hosting), whether a nonce is needed at all, whether HSTS can even fire
behind a TLS-terminating proxy, and which external origins the CSP must allow. Those answers differ
per repo — SAIR needed no `web.config`, no nonce and no HSTS — and getting any of them wrong ships
either a dead feature or a broken app.

The four repos now differ only where they must, and the skill records *why* each divergence exists so
the next person does not "fix" SAIR by porting the nonce machinery back in.

The traps section is the real payload. Every entry cost time in this session, and most of them fail
silently: a middleware registered after `UseSpa` does nothing, a mis-nested config override binds to
nothing, a nonce mismatch breaks only in deployed environments, and `dotnet test` can print a green
line having run nothing at all.
