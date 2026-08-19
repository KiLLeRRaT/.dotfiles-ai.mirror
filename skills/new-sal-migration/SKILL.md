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
