# Comitting
- NEVER add Co-authored-by: to commit messages
- If you try to commit on autopilot, and you get blocked by my 1Password auth when signing a commit,
  commit without signing by using `git commit --no-gpg-sign` for that commit.  Always try to sign it
first though, because if I'm here and approve it, it will work.  Do keep track of
    the unsigned commits so that we can amend and sign them later.

# Staging
- Never stage any files without my approval.  If you want to stage a file, ask me first.  If I
approve, stage it and then show me the staged.

# Serena and LSP
- Check if Serena MCP is available and make use of it.  If it's not yet initialised, ask me and we
can initialise it.  If it's not yet activated, do activate it and make use of it.

# Shell tool preferences
- Prefer `fd` over `find` for file searches.
- Prefer `rg` (ripgrep) over `grep` for text searches.
- Do NOT combine a leading `cd` with a write or a redirection (`>`, `>>`, `2>`, tee, etc.) in a
  single compound Bash command — it trips a "path resolution bypass" guard that forces a manual
  approval prompt, even for harmless redirects like `2>/dev/null`. Instead: use absolute paths and
  drop the `cd`, or change directory in a separate Bash call (the working directory persists between
  calls). Plain `cd …; grep …` chains with no redirect/write are fine.

# Proactive skill suggestion & creation
While working, if you identify a complex, multi-step, or highly specific task we perform that would
benefit from being formalized into a reusable skill for future work, suggest it to me at the very
end of your response.

Briefly state what the skill would do and why it is useful, then wait for my approval. If I reply
"yes" (or similar), automatically draft the skill and save it directly into the ~/.claude/skills/
directory using an appropriate and descriptive filename. Also add a WHY.md file in the same dir that
explains the rationale, and which project was being worked on when the skill was identified.

# Feature branch naming convention
Use the `branch-naming` skill whenever a new branch needs to be created or named.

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
- If a project has an ADR directory (e.g. `docs/adr/`, `docs/decisions/`), read relevant ADRs
  before proposing architectural changes, so you inherit the existing rationale.
- For significant or hard-to-reverse architectural decisions, suggest writing a new ADR and wait for
  my approval before creating it. Do this even for projects that don't use ADRs yet — we want to
  start introducing them.
- Use the MADR format (https://adr.github.io/madr/). If a project already has ADR directory, match
  its existing location and numbering; otherwise propose `docs/adr/` with sequential numbering
  (e.g. `0001-short-title.md`).

# SQL Databases
You can use sqlcmd or psql to query the databases.  Find connection strings in Migrate.sh file in
the *.Database.Migrator project dir.

IMPORTANT: Only perform read-only queries. DO NOT perform write operations, including updates,
inserts, deletes, or schema changes. If you need to make changes to the database, provide the SQL
and I will run it myself.


@RTK.md
