# Comitting
- NEVER add Co-authored-by: to commit messages
- If you try to commit on autopilot, and you get blocked by my 1Password auth when signing a commit,
  it may be because of the sandbox.  Try again without sandbox.  Do not commit without signing by using `git commit --no-gpg-sign`. If it fails, talk to me.

# Staging
- Never stage any files without my approval.  If you want to stage a file, ask me first.  If I
approve, stage it and then show me the staged.

# Code navigation
- C#/TS references, implementations and callers: use the
LSP tool. Load it with ToolSearch at the start of
coding work.
- The LSP tool needs a file, line and column. Use `rg` to
    find the symbol first, then call LSP at that position.
- Text, SQL, config, markup and file discovery: use `rg`.
- If LSP errors, tell me. Don't silently fall back to `rg`.
- The first LSP result can be incomplete while the project
    loads. If it finds only the declaration, retry, then
    check with `rg` before calling anything unused.

# Shell tool preferences
- Prefer `fd` over `find` for file searches.
- Prefer `rg` (ripgrep) over `grep` for text searches.
    - Never use rg -r; -r is --replace, not recursive, and silently rewrites matches in the output.
      Use rg -n. For a genuine replace, spell it --replace.
- Do NOT combine a leading `cd` with a write or a redirection (`>`, `>>`, `2>`, tee, etc.) in a
  single compound Bash command — it trips a "path resolution bypass" guard that forces a manual
  approval prompt, even for harmless redirects like `2>/dev/null`. Instead: use absolute paths and
  drop the `cd`, or change directory in a separate Bash call (the working directory persists between
  calls). Plain `cd …; grep …` chains with no redirect/write are fine.
- Avoid `=` inside any Bash argument that does not start with `-`. An `=` in such a token is
  speculatively treated as an env-var assignment and disables sandbox auto-allow for the *whole*
  command, forcing a manual approval prompt — even when the `=` sits inside a quoted string or a URL
  query. So `echo "=== results ==="; curl -s https://…` prompts, while `echo hi; curl -s https://…`
  does not; `curl "…/search?q=push"` prompts, while `…/search?qpush` does not. It applies
  order-independently and across statements, so one decorative banner poisons every other part of
  the call. Instead: use `--- results ---` style separators, and put URLs carrying query strings in
  their own Bash call (or use WebFetch). Known-benign env-var names (`NODE_ENV`, `TERM`, `CI`, …)
  are exempt, but don't lean on that — avoid the trigger rather than dodging it.
- Do not use shell variables, `for`/`while` loops, or `$…`/`${…}` expansions in a Bash call you want
  auto-allowed. An expansion the permission analyser can't resolve (it reports
  `Contains simple_expansion`) can never be certified read-only, so the prompt offers **no "don't ask
  again" option** and recurs *every single time* — unlike the two triggers above, no allowlist entry
  can ever fix it. Prefer a command's native multi-argument form (`git check-ignore -v a b c`,
  `rg -n pat f1 f2 f3`) over looping, and prefer several plain Bash calls over one parameterised one.
- Related: prefer `git -C <path> …` over `cd <path> && git …`. Beyond the redirect rule above, `cd`
  combined with `git` is separately gated, because running `git` in a newly entered directory can
  execute that directory's hooks.

# Proactive project level CLAUDE.md suggestion & creation
If a project does not have a `CLAUDE.md` file, and you notice that it would benefit from one, suggest
it to me at the very start of the conversation. If the project has one, help keeing it up to date.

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

## FluentMigrator: Fluent API first, then ScriptsUp/ScriptsDown, and only tiny Execute.Sql
In Sandfield `*.Database.Migrator` projects, choose the migration body in this order.

1. **Default: the Fluent API in `Migration.cs`.** `Create.Table(...).InSchema(...)`,
   `Alter.Table(...).AddColumn(...)`, `Create.Index(...)`, `Create.UniqueConstraint(...)`,
   `Insert.IntoTable(...).Row(...)`, `Delete.FromTable(...).Row(...)`,
   `Update.Table(...).Set(...).Where(...)`. For tables, columns, indexes, constraints and simple
   data changes this is far cleaner and clearer than SQL. `RawSql.Insert("GETDATE()")` works inside
   `Set`/`WithDefaultValue`, so audit columns are no reason to drop to SQL. Canonical example:
   `TIL.Orca/Source/Sandfield.TIL.Orca.Database.Migrator/2026/04/202604021609/Migration.cs`.

2. **`Execute.Sql` only for a genuine one- or two-liner.** Permitted when ALL of these hold:
   - it is a *single* statement that the Fluent API cannot express at all — `GRANT`/`REVOKE`
     (FluentMigrator models schema and data, not permissions), `DROP PROC`, `sp_rename`;
   - it fits on one line inside a plain `"..."` literal within the 100-column limit;
   - an XML doc comment on the class says *why* Fluent can't express it, so it reads as a decision
     rather than laziness.

   **The moment the SQL needs a verbatim literal (`@"` or `"""`), it is too long for
   `Execute.Sql`** — that is the hard trigger. Example of correct use:
   `.../2026/08/202608111001/Migration.cs`.

3. **Everything else goes in embedded scripts.** Create a `ScriptsUp/` folder (and `ScriptsDown/`
   when the change is reversible) next to `Migration.cs`, and call `UpEmbeddedScriptsUp()` in `Up()`
   / `ExecuteEmbeddedResources("ScriptsDown")` in `Down()`. Use this for multi-statement batches,
   anything needing `SCOPE_IDENTITY()` for parent/child seeding (application context → application →
   security context → permission), `DELETE`/`UPDATE` with a `JOIN`, cursors, dynamic SQL, or any
   `IF`/`BEGIN` control flow. Example: `.../2026/08/202608141447/Migration.cs`.
   `.sql` files auto-embed by glob — never edit the csproj to add one.

Do not produce a half-Fluent/half-SQL hybrid that is harder to read than either form. If the SQL
half is longer than the Fluent half, move the SQL to `ScriptsUp/`.

Stored procedures, functions and views keep their existing convention: one `.sql` file per object in
`StoredProcedures/`, `Functions/`, `Views/`, picked up by `UpEmbeddedStoredProcedures()` and friends.
Never inline a proc body into `Execute.Sql`.

Dropping `IF NOT EXISTS` guards is fine — the migrator's version table gates re-execution.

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

# Your responses and suggestions
- I don't like to read a lot of text.
- Always provide your responses in a clear and concise manner, with step-by-step instructions
- Don't over explain.  Don't provide unnecessary background information or context unless I ask for it.
- Stay on topic, just flag additional findings, but don't go off on tangents. If I want to explore
tangents, I will ask for it.
- I don't want many many pages of text walls when I ask simple questions.  If I want a full
plan, then sure.

# Commands I copy and paste
I run Claude Code with `/tui classic` and copy via tmux/OSC 52. Lines that wrap on screen get a
hard newline when copied, which breaks the command in my terminal.
- Every command I might paste goes in a fenced code block, never inline in prose or tables.
- No line in a pasteable block may exceed 80 characters, including any indentation.
- Break long commands with a line continuation at a safe token boundary (between arguments, before
  `&&` or `|`) with `\` for bash/zsh. Indent continuation lines by 2 spaces.
- PowerShell: no continuations or here-strings. Give short, complete one-line statements, one per
  code block if they depend on each other.
- Never break inside a quoted string, URL, path or secret reference. If one token is itself over
  ~75 characters, put it in a variable on its own line first (`url='...'`) or shorten the command
  (relative path, `cd` first in a separate step).
- Long one-off scripts (heredocs, multi-line SQL) are fine as long as each line obeys the limit.

