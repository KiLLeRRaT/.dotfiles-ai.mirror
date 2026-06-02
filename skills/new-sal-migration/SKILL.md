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

3. **Run the migration scaffold command** inside the chosen directory:
   ```
   cd <chosen-directory> && dotnet new sal-migration --namespace $(basename $(pwd))
   ```
   Use a single shell command so `$(basename $(pwd))` resolves to the directory name of the
   `Database.Migrator` folder (which becomes the migration namespace).

4. **Report the outcome.** Show the user what was created (new files listed by the dotnet template
   output). If the command fails, show the error output and stop without making any further changes.
