# [Supplier] / [Tool] Evaluation - [d MMM yyyy]

**Draft prepared with Claude Code on [d MMM yyyy] for human review.** Every factual statement
carries a numbered citation to the Sources section. Markers:

- 🟨 **VERIFY** — evidence is partial, conflicting, vendor-claimed only, or inferred.
- 🟦 **INPUT NEEDED** — only the requestor/approver can answer this.
- 🟪 **MANUAL CHECK** — a check the agent could not perform (login, CAPTCHA, blocked site).

## Review checklist

<!-- One task item per marker in the body, in document order:
     "- [ ] 🟨 Section — what to check" (keep the colour tile after the checkbox). -->

|  |  |
| :- | :- |
| **Requestor** | 🟦 **INPUT NEEDED** |
| **When requested** | 🟦 **INPUT NEEDED** |
| **Approver** |  |
| **Approved on** |  |

**Evaluation type:** [SaaS / Self-hosted / Local application / Library or framework] — [one line on why]

## Who is [Supplier]

<!-- Legal entity, HQ country, founded, ownership/funding, size — only what a source states.
     For OSS with no company: say so, name the maintainer(s)/org, licence, created date.
     Template prompts: Will Supplier stay in business? Keep supporting/developing Tool? -->

## What is [Tool]

<!-- What it does, deployment model, editions (free/paid/self-hosted).
     Template prompt: Lock-in — can we get our data out and change suppliers easily? -->

## How do we want to use [Tool]

<!-- Requestor's stated use only. Never invent a use case. -->

## [Supplier] Information Security Management

<!-- Certifications/attestations (SOC 2 type, ISO 27001 + scope, GDPR posture, HIPAA/BAA)
     exactly as the vendor states them, phrased "[Supplier] states that ...".
     GDPR is not a certification — record DPA/SCCs instead.
     Absent evidence = "No public evidence of X was found at [places searched]". -->

## What classification of Sandfield data do we expect to be stored with [Tool]?

See [A.5.12 Classification of information](https://docs.google.com/document/d/1WxO5a9falyFOP1E9xvoJKxG0RCSXebKIGaCEm7-yS_M/edit) for more info on confidentiality levels.

*Public, Internal, Restricted - Internal or Restricted - External*

|  |  |
| :- | :- |
| **Data** | **Classification** |
|  |  |

## [Supplier] Data Protection

<!-- If no data is stored with this provider: "Not applicable — [reason]." -->

## [Supplier] Network & System Management

#### Infrastructure Security

<!-- If not a cloud service (local app / library / self-hosted): "Not applicable — [reason]." -->

#### Product and Service Security

#### Software Security

#### Vulnerability Management

## [Supplier] Incident Response

## [Supplier] Legal

<!-- Licence (SPDX id + link) or EULA/Terms link. Commercial use permitted? Governing law if stated. -->

## Privacy Policy

  - **What happens to our data?**
  - **Do we retain ownership of our content?**
  - **Where is our data and who can access it?**

## Alternatives

<!-- Only alternatives a source names or that the requestor supplied. No ranking unless sourced. -->

## Security Check

<!-- VirusTotal URL check. Usually 🟪 MANUAL CHECK: https://www.virustotal.com/ -->

## Vendor Reviews

<!-- Sitejabber: https://www.sitejabber.com/search?q=[Tool]
     Trustpilot: https://nz.trustpilot.com/search?query=[Tool] -->

## Vulnerability Check

<!-- OSV.dev / GitHub advisories / NVD results with IDs, severities, fixed versions.
     VulDB (https://vuldb.com/) usually 🟪 MANUAL CHECK. -->

## Security Implications

<!-- Libraries/frameworks and anything that executes on our machines. Facts only:
     what it can read/write/execute/send over the network, per its docs/code. -->

## Maintenance and upkeep

  - **How often does [Tool] get published?**
  - **How many active contributors are there?**
  - **When was the last release version published?**

## External Dependencies

## Code

  - GitHub repo:
  - NPM link:
  - NuGet link:

## Summary of findings

<!-- Factual bullets only, each cited. No recommendation — that is the approver's call.
     If useful, list "Questions to put to the supplier" for gaps found. -->

## Sources

<!-- Numbered list matching the inline [[n]](url) citations:
     n. Page title — URL — retrieved d MMM yyyy
        > "short verbatim quote that supports the claim(s) citing it" -->
