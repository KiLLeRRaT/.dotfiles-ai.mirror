---
name: isms-software-evaluation
description: Draft a Sandfield ISMS software/supplier evaluation as a Markdown file from URLs the user supplies (vendor site, GitHub repo, npm/NuGet/PyPI package, trust centre). Fills the "~[Supplier] / [Tool] Evaluation - [Date]" template with cited, verifiable facts only, and flags anything uncertain for human review. Use when asked to "do an ISMS evaluation", "evaluate this software/tool/library/supplier", "write a software evaluation for X", or similar.
---

# ISMS software evaluation

Produce a draft evaluation in the Sandfield template, as Markdown, for Albert to review and import
into the Google Drive folder "Software Evaluations"
(https://drive.google.com/drive/u/0/folders/1OzNl1mTC8Q7Js4abtx2h5VrtBvjKslWa).

## The one rule: no fabrication

This document is audit evidence for ISO 27001 (A.5.19–A.5.23). A wrong "fact" is worse than a gap.

1. **Every factual sentence carries a citation** `[[n]](url)` to a page fetched *in this session*.
   Never fill anything from training memory — not founding year, not certifications, not licence,
   not "widely used". If you know it but did not fetch it, it does not go in.
2. **Record a short verbatim quote** for every source in the Sources section. If you cannot quote
   it, you cannot cite it.
3. **Vendor claims stay vendor claims.** Write "[Supplier] states that …", not "[Supplier] is …".
4. **Absence of evidence is reported as such**: "No public evidence of ISO 27001 certification was
   found on the trust centre [[n]] or security page [[m]]." Never "does not have".
5. **Numbers are dated**: "29.6k GitHub stars as of 18 Nov 2026 [[n]]".
6. **No recommendation, no risk rating, no approval conditions** — the template has none. Give a
   factual "Summary of findings" and leave the decision to the approver.
7. **Mark, don't guess.** Use the markers below inline, at the exact sentence concerned:
   - 🟨 **VERIFY:** evidence partial, conflicting, only vendor-claimed for a key control, older
     than ~12 months, or a reasonable inference you had to make.
   - 🟦 **INPUT NEEDED:** only the requestor/approver knows (requestor, date, intended use, data
     classification, alternatives already ruled out).
   - 🟪 **MANUAL CHECK:** a check you could not perform (VirusTotal, VulDB, a blocked review site,
     a trust-centre document behind NDA/login).
   Then list every marker in the **Review checklist** at the top, as Markdown task items with
   the colour tile kept: `- [ ] 🟨 Section — what to check`.
8. **Not applicable beats a made-up answer.** A section that does not apply to this tool gets
   one line, "Not applicable — [reason]", and nothing else (see step 1).

## Inputs

Ask once, with `AskUserQuestion`, for anything not given (do not invent defaults):

- URLs (any of: product site, trust/security page, privacy policy, terms/EULA, GitHub repo,
  npm/NuGet/PyPI page). At least one is required.
- Requestor name and when requested.
- How Sandfield intends to use it (one or two sentences) and what data it will touch.

If the user says "just go", proceed and mark those fields 🟦 **INPUT NEEDED**.

## Workflow

### 1. Classify the evaluation type

From the URLs, decide one of: **SaaS**, **Self-hosted** (we run the vendor's software),
**Local application**, **Library / framework**. This decides which template sections are
"Not applicable — [reason]" (see existing evaluations: Gitleaks = local app, ExcelDataReader =
library, Cursor = SaaS, LiteLLM = self-hosted). Library/framework sections (Security
Implications → Code) are filled for libraries and for anything with a public repo.

A section, sub-heading or question prompt is **not applicable** when it asks about something
this tool or supplier does not have: a vendor organisation, a hosted service, Sandfield data
held by the supplier, a published package, a public repo. Write
`Not applicable — [one-line reason]` and stop:

- **No substitute answer.** Do not add the nearest equivalent, an "except for…", or facts
  about something else, e.g. GitHub stars under Vendor Reviews, network behaviour under Data
  Protection, document update dates under "How often does [Tool] get published?". If a related
  fact matters, put it in a section where it does apply.
- **No citation or marker needed**, and no Review checklist entry.
- When a whole section is not applicable, the one line replaces its table or question bullets.
  When only one bullet is, that bullet gets it.
- Do not research a section you have already ruled not applicable.

Not applicable is not a way out of a section that does apply. If you are unsure, it applies:
nothing found is absence of evidence (rule 4), and unknown or unchecked gets a marker (rule 7).

### 2. Gather evidence (parallel where independent)

Fetch with `WebFetch` if you have it; otherwise the `web-fetch` agent. Load `WebSearch` via
`ToolSearch` to discover pages the user did not supply (trust centre, security, privacy, DPA,
subprocessors, status page, SECURITY.md, licence). For each fetch, ask for **verbatim quotes with
the exact URL**, not a summary. Launch independent fetches in one message.

Vendor / SaaS pages to look for: about/company, trust centre, security page, privacy policy,
DPA, subprocessor list, terms/EULA, status page, incident/advisory page, data residency/hosting.

Structured sources (use Bash; one simple command per call, no `=` in non-flag tokens, no shell
variables or loops — see the user's CLAUDE.md):

Traps found in trial runs:
- `gh` may be unauthenticated. REST calls via `gh api` still work, but `gh release list`
  (GraphQL) returns 401. Use `gh api repos/OWNER/REPO/releases` instead.
- Never put `?ref=` in a `gh api` path, because zsh globs the `?`. Use
  `-X GET … --raw-field=ref=TAG` instead.
- The community profile does not report `SECURITY.md`. List the repo root and `.github/`
  instead.
- `curl` to registries and OSV needs `allowed_domains` (e.g. `api.osv.dev`, `crates.io`).
- **Check the shipped release, not just `master`.** Read the lockfile (`Cargo.lock`,
  `package-lock.json`, `packages.lock.json`, `uv.lock`…) at the latest release tag. Query OSV for
  any dependency with a known advisory. A fix on `master` that is not yet released still leaves
  the release vulnerable.
- Cite code by permalink at a commit SHA (`/blob/<sha>/path`), not `/blob/master/`.
- For a tool that downloads or installs things, read the downloader/installer code and check
  whether it verifies checksums or signatures. Search issues and PRs for "checksum" and
  "signature".

- GitHub repo metadata: `gh api repos/OWNER/REPO --jq '{created_at,pushed_at,stargazers_count,forks_count,open_issues_count,archived,license:.license.spdx_id,default_branch}'`
- Releases: `gh release list -R OWNER/REPO -L 15`
- Contributors (all-time top): `gh api repos/OWNER/REPO/contributors --jq '.[0:15][] | [.login,.contributions] | @tsv'`
- Commit authors in the last 12 months:
  `gh api -X GET repos/OWNER/REPO/commits --raw-field=since=YYYY-MM-DDT00:00:00Z --raw-field=per_page=100 --paginate --jq '.[].author.login'`
  then count distinct (exclude bots, say so).
- Security policy / community files: `gh api repos/OWNER/REPO/community/profile --jq '.files'`
  and `gh api repos/OWNER/REPO/contents/SECURITY.md --jq '.html_url'`
- Repo security advisories: `gh api repos/OWNER/REPO/security-advisories --jq '.[] | [.ghsa_id,.cve_id,.severity,.published_at,.summary] | @tsv'`
- npm: `curl -s https://registry.npmjs.org/PKG/latest` (deps, licence) and
  `curl -s https://registry.npmjs.org/PKG --compressed | jq '.time.modified, (.versions|keys|length)'`
- NuGet versions: `curl -s https://api.nuget.org/v3-flatcontainer/PKG-LOWERCASE/index.json`;
  download counts and dependencies from the nuget.org package page via fetch.
- PyPI: `curl -s https://pypi.org/pypi/PKG/json | jq '.info.license, .info.version, .info.requires_dist'`
- Vulnerabilities (OSV.dev — covers GHSA, NVD-linked, PyPI, npm, NuGet, Go, etc.):
  `curl -s -X POST https://api.osv.dev/v1/query -d '{"package":{"name":"PKG","ecosystem":"npm"}}' | jq '.vulns[] | {id,aliases,summary,published}'`
  Ecosystems: `npm`, `NuGet`, `PyPI`, `Go`, `Maven`, `crates.io`. For a CVE's fixed versions,
  cite the OSV/GHSA/NVD page for that ID.
- For SaaS with no package, search NVD/vendor advisories by product name with `WebSearch`.

Write raw outputs worth keeping into the session scratchpad, not the repo.

Checks that are normally 🟪 **MANUAL CHECK** (try once, don't fight them): VirusTotal URL scan
(needs the web UI), VulDB search (login), Trustpilot/Sitejabber (often bot-blocked). If a fetch
succeeds, record what it showed and the date.

### 3. Sandfield context

Read the relevant policies from the ISMS repo at `~/sandfield.isms/` when they bear on the tool:
`A.5.12 Classification of information` (always — for the data table), `A.5.19 Information
security in supplier relationships`, `A.5.23 Information security for use of cloud services`
(SaaS), `B.1.1 Artificial Intelligence (AI) Policy` (any AI tool). Do not quote policy into the
evaluation; use it to know what questions matter.

The data-classification table is a **proposal** derived from the stated use: mark each row
🟨 **VERIFY** unless the requestor stated the classification.

For comparable past evaluations, the Drive folder is searchable with the Google Drive MCP
(`parentId = '1OzNl1mTC8Q7Js4abtx2h5VrtBvjKslWa'`). Read one of the same type if unsure of tone.

### 4. Write the document

- Copy `template.md` (next to this file). Keep every template heading, in order, replacing
  `[Supplier]`, `[Tool]` and the date. For OSS with no company, Supplier = the GitHub org or
  project name (e.g. "Gitleaks / Gitleaks").
- Inapplicable sections stay, with "Not applicable — [one-line reason]" as their only content
  (step 1). Never delete a heading.
- Remove the `<!-- guidance -->` comments.
- Plain, short sentences. NZ/UK spelling. No marketing language copied as fact.
- All dates (title, body, Sources) use `d MMM yyyy`, e.g. `18 Nov 2026`. Title date is today.
- Filename in the current directory: `[Supplier] - [Tool] Evaluation - d MMM yyyy.md`
  (a `/` cannot go in a filename; keep the `/` in the H1 title).

### 5. Self-audit before handing over

Go through the draft sentence by sentence:

- Has a citation? Does the cited quote actually support *this* sentence (not just the topic)?
- Any number, date, certification, licence, CVE or version not traceable to a quote → cite it,
  mark it 🟨, or delete it.
- Recount every count you derived yourself (releases per year, contributors, gaps) from the raw
  output. Trial runs got these wrong.
- Sources are numbered contiguously. Every source is cited, and no citation points to a missing
  source.
- Every marker appears in the Review checklist; checklist count matches the body.
- No recommendation or risk rating slipped in.
- Each "Not applicable" is one line with nothing after it. A section answered with a stand-in
  for what its heading asks becomes "Not applicable".

### 6. Report back

Keep it short: file path, evaluation type, counts of 🟨/🟦/🟪 markers, and the 3–5 items most
worth the reviewer's attention. Do not paste the document into chat.

## Optional: Sandfield wiki page (only when asked)

Albert sometimes asks for a wiki.sandfield.co.nz page for the tool once the evaluation is
imported into Drive. Model it on an existing tool page (e.g. `Fnm`, `Nvm`, `Pnpm`):
- Owner: `{{Owner|First.last@sandfield.co.nz}}` (the user-page name). Never hard-code
  `[[Category:Owner:…]]`, which creates a stray category.
- Categories: Tools, plus Command-line applications for CLI tools.
- **Retired tools** (one we've replaced): put `{{Retired|<Replacement>}}` at the top, add
  `|retired=1` to the `ToolInformationTable` (it stays, but drops out of the to-do categories), and
  leave out `[[Category:Tools]]` and `[[Category:Command-line applications]]`. Example: `Postman`.
- A `{{ToolInformationTable}}` with `link`, `ismsEvalLink` (the Google Doc URL; ask for it),
  `owner` and `lastReviewed`.
- Sections: Installation, Usage, Security notes, See also.

- **The `ismsEvalLink` in the infobox is the only link to the evaluation.** Do not add a body
  sentence such as "See the ISMS evaluation of X for the security review."
- **Windows: always prefer WinGet.** Before writing the Windows install steps, check for a
  WinGet package. Look in `microsoft/winget-pkgs` under `manifests/<first letter>/<Publisher>/<App>/`,
  or on winstall.app. If one exists, make `winget install -e --id <Publisher.App>` the first and
  recommended Windows method. Only then list the alternatives (npm, Scoop, Chocolatey, a release
  binary). If no WinGet package exists, say so on the page. Read the installer manifest to note
  where WinGet downloads from (e.g. the vendor's GitHub releases).
- **Linux: always prefer apt.** Make apt the first and recommended Linux method: the distro
  package (`sudo apt install <pkg>`) if Debian/Ubuntu ship a current enough one, otherwise the
  vendor's official apt repository with its key and source lines. List Flatpak, Snap, AppImage,
  rpm or a release binary only after it. If there is no apt package or repo, say so on the page.
- The wiki's firewall returns HTTP 403 on save or preview when the text contains `<script>`, or a
  `curl … install.sh` together with `sh install.sh`. Use placeholders such as `<name>`, and link
  install scripts instead of showing a download command.
- An `=` inside a template argument turns it into a named parameter and breaks the template
  (`{{ic|--flag=value}}` renders "Template:META Error"). Write `{{ic|1=--flag=value}}`. Before
  saving, preview with `parse-wikitext` and check the output for "META Error".

## Optional: source-code sweep (only when asked)

For an OSS tool where the user wants assurance against malicious code (as in the LiteLLM
evaluation), shallow-clone into the scratchpad (its own empty directory), and do a read-only
pattern sweep: dynamic execution, encoded blobs, install hooks, outbound hosts, disabled TLS
verification, committed binaries, CI workflow hygiene. Report commit SHA, method, and limits.
Never execute anything from the clone. Put results in an appendix with file:line citations.
