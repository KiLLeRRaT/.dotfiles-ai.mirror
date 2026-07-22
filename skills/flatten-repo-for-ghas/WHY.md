# Why skill exists

Identified while working in **~/.dotfiles-ai/skills** (this skills repo
itself), at Albert's request to formalize a workflow he already runs
manually against repos like `FS.Sandfield.FS.Exchange`.

GHAS Advanced Security is billed per unique committer over a trailing
90-day window. Scanning a repo's real history would attribute every past
author as an active committer. The workaround is to scan a disposable copy
of the repo whose entire history has been rewritten to a single
`Sandfield Security` identity (via `~/scripts/Git/rewrite-authors-to-sal-security.sh`,
which already existed before this skill), then add a CodeQL +
dependency-scanning Azure Pipelines file to that copy and commit it under
the same identity.

Formalizing this avoids re-deriving, each time:
- how to find existing `*-ghas.yml` pipelines to use as prior art (via
  `ls ~/source | rg ghas | xargs fd yml | rg 'ghas\.yml'`),
- what to check in the target repo before choosing a build approach
  (SDK-style vs classic `.csproj`, an existing `nuget.config`, an existing
  non-GHAS pipeline, multiple `.sln` files) — deliberately *not* baking in a
  fixed task mapping or feed ID, since that genuinely varies per repo
  (classic .NET Framework vs SDK-style .NET, `VSBuild@1` vs `dotnet build`)
  and has to be worked out live against the repo being flattened,
- and the exact commit identity/message the flattened repo's pipeline
  commit should carry.
