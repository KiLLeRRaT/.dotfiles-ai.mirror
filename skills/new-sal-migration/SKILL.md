---
name: new-sal-migration
description: Create a new SAL database migration in the correct Database.Migrator directory for the current project.
---

This skill creates a new SAL database migration by locating the `Database.Migrator` project directory,
then running `dotnet new sal-migration --namespace <namespace>` inside it.

## Steps

1. **Find Database.Migrator directories.** Search under the current working directory for any directory
   whose name ends with `Database.Migrator` (e.g. `Sandfield.TIL.Orca.Database.Migrator`):
   ```
   find . -type d -name "*Database.Migrator"
   ```

2. **Select the target directory.**
   - If exactly one result is found, use it — no prompt needed.
   - If multiple results are found, list them (numbered) and ask the user to pick the correct one
     before proceeding.
   - If none are found, tell the user no `Database.Migrator` directory was found and stop.

3. **Run the migration scaffold command**, passing the target directory explicitly:
   ```
   dotnet new sal-migration --output <absolute-path-to-chosen-directory> --namespace <chosen-directory-name>
   ```
   Use an absolute path for `--output`, and write the namespace out literally (it is the
   `Database.Migrator` folder's own name). Do **not** `cd` into the directory first and do **not** use
   `$(basename $(pwd))`: working directory does not persist between Bash calls in agent threads, so
   `cd <dir> && dotnet new …` silently scaffolds into the repo root instead, and `$(…)` forces a manual
   approval prompt every time.

4. **Report the outcome.** Show the user what was created (new files listed by the dotnet template
   output). If the command fails, show the error output and stop without making any further changes.

## Authoring the migration body

Once scaffolded, follow the **"FluentMigrator: Fluent API first"** rule in the user's global
`CLAUDE.md` ("Database migrations" section). In short:

- **Fluent API in `Migration.cs`** for tables, columns, indexes, constraints, and simple
  insert/update/delete.
- **`Execute.Sql`** only for a single statement Fluent genuinely cannot express (`GRANT`/`REVOKE`,
  `DROP PROC`, `sp_rename`) that fits on one line in a plain `"..."` literal. Needing `@"` or `"""`
  means it is too long — that is the hard trigger.
- **`ScriptsUp/` + `ScriptsDown/` embedded `.sql`** for everything else: multi-statement batches,
  `SCOPE_IDENTITY()` chains, `DELETE`/`UPDATE` with a `JOIN`, control flow. Wire them with
  `UpEmbeddedScriptsUp()` and `ExecuteEmbeddedResources("ScriptsDown")`. `.sql` auto-embeds by
  glob — never edit the csproj.

Verify all four places the timestamp appears agree (folder, namespace, class name,
`[Migration(...)]`) and that it exceeds every existing timestamp in the tree, then build the migrator
csproj on its own — it is often not a member of the app solution, so a solution build will not catch
a broken `Migration.cs`. Never run the migration; hand the user the `MigrateUp.sh` command.
