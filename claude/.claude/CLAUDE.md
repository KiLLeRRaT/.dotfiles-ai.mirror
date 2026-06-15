# Comitting
- NEVER add Co-authored-by: to commit messages
- If you try to commit on autopilot, and you get blocked by my 1Password auth when signing a commit,
  commit without signing by using `git commit --no-gpg-sign` for that commit.  Do keep track of
    those commits so that we can amend and sign them later.

# Staging
- Never stage any files without my approval.  If you want to stage a file, ask me first.  If I
approve, stage it and then show me the staged.

# Serena and LSP
- Check if Serena MCP is available and make use of it.  If it's not yet initialised, ask me and we
can initialise it.  If it's not yet activated, do activate it and make use of it.

# Shell tool preferences
- Prefer `fd` over `find` for file searches.
- Prefer `rg` (ripgrep) over `grep` for text searches.

# Proactive skill suggestion & creation
While working, if you identify a complex, multi-step, or highly specific task we perform that would
benefit from being formalized into a reusable skill for future work, suggest it to me at the very
end of your response.

Briefly state what the skill would do and why it is useful, then wait for my approval. If I reply
"yes" (or similar), automatically draft the skill and save it directly into the ~/.claude/skills/
directory using an appropriate and descriptive filename. Also add a WHY.md file in the same dir that
explains the rationale, and which project was being worked on when the skill was identified.

# Feature branch naming convention
Unless otherwise specified, use the following naming convention for feature branches.

Example:
```
feature/20220524_ag_minor-style-changes
```

Spec:
```
directory/yyyymmdd_initials_feature-name
```

`feature/` is the directory, should typically be one of: `feature/`, `hotfix/`, `release/`
`feature-name`, all lowercase, separated by using dashes (-)
Use only lower case if it's not going to conflict with an existing branch with different casing.
E.g. if `Feature/` already exist, DO NOT create `feature/`, keep using `Feature/`

# Sandfield/SAL package source lookup policy
If a NuGet or npm package name starts with `Sandfield` or `SAL`, assume the source code is available
locally. Look in `~/source/` first (matching on project/repo name). Do not decompile DLLs or search
NuGet/npm caches to understand these packages.

If the source isn't found locally, ask the user if they can provide or clone it before proceeding.
Only fall back to decompilation or cache inspection as a last resort, and always prompt the user for
permission before doing so.

# Database migrations
Never run database migrations yourself.  I run these manually after reviewing.

# Architecture Decision Records (ADRs)
- If a project has an ADR directory (e.g. `docs/adr/`, `docs/decisions/`), read the relevant ADRs
  before proposing or making architectural changes, so you inherit the existing rationale.
- For significant or hard-to-reverse architectural decisions, suggest writing a new ADR and wait for
  my approval before creating it. Do this even for projects that don't use ADRs yet — we want to
  start introducing them.
- Use the MADR format (https://adr.github.io/madr/). If a project already has an ADR directory, match
  its existing location and numbering; otherwise propose `docs/adr/` with sequential numbering
  (e.g. `0001-short-title.md`).

# SQL Databases
You can use sqlcmd or psql to query the databases.  You may find the connection strings you need in
a Migrate.sh file in the *.Database.Migrator project directory.

IMPORTANT: Only perform read-only queries. DO NOT perform any write operations, including updates,
inserts, deletes, or schema changes. If you need to make any changes to the database, please provide
me the SQL and I will run it myself.


@RTK.md
