---
name: toggle-project-refs
description: Toggle .NET csproj files between NuGet package references and local project references, for testing local changes across repos. Swaps commented-out ProjectReference lines with their corresponding active PackageReference lines, or vice versa.
---

This skill swaps NuGet package references for local project references (or back again) in .NET
csproj files. The convention in these repos is to keep both forms in the file, with one commented
out:

```xml
<PackageReference Include="Sandfield.WebAPI" Version="7.*" />
<!-- <ProjectReference Include="../../../Sandfield.WebAPI/src/Sandfield.WebApi/Sandfield.WebApi.csproj" /> -->
```

## Steps

1. **Determine direction.** Check the arguments:
   - If the user said "to project refs", "use project refs", "local", or similar → direction is
     TO_PROJECT.
   - If the user said "back to packages", "to nuget", "restore packages", or similar → direction is
     TO_PACKAGE.
   - If no argument was given, ask the user which direction they want.

2. **Find target csproj files.** Look at the arguments for specific project names or paths. If none
   given, find all `.csproj` files under the current working directory. List them to the user before
   proceeding.

3. **For each csproj file, identify swappable pairs.** A swappable pair is:
   - An active `<PackageReference Include="Foo" .../>` whose package name (the `Foo` part) appears
     in a nearby commented-out `<!-- <ProjectReference ... /> -->` line in the same file (match on
     the assembly/package name appearing in the path), OR
   - An active `<ProjectReference .../>` that has a nearby commented-out
     `<!-- <PackageReference Include="Foo" .../> -->`.
   - "Nearby" means within the same `<ItemGroup>` block or within 5 lines of each other.

4. **Find candidates for unpaired package references.** For any active `<PackageReference>` that
   has no matching commented-out `<ProjectReference>` in the file, search `~/source` for a
   candidate local project:
   - Run `find ~/source -name "*.csproj"` and look for a csproj whose filename or `<PackageId>`
     property closely matches the NuGet package name (e.g. `Sandfield.WebAPI` → look for
     `Sandfield.WebApi.csproj`, checking case-insensitively and ignoring dots/hyphens).
   - If a candidate is found, compute the relative path from the csproj being edited to the
     candidate csproj.
   - Present the candidate to the user: show the package name, the found csproj path, and the
     relative path that would be used in the `<ProjectReference>`.
   - Ask the user to confirm or reject each candidate. If rejected, skip that package reference
     entirely.
   - For confirmed candidates, insert a commented-out `<ProjectReference>` line immediately after
     the `<PackageReference>` line, establishing the pair for future use. Then proceed to swap them
     as normal (step 5).
   - If no candidate is found in `~/source`, tell the user and ask them to provide the path to the
     csproj they want to pair with this package reference. If they provide one, use it to establish
     the pair as above. If they decline or leave it blank, skip that package reference.

5. **Confirm with the user.** List every file, every existing pair that will be swapped, and every
   new pair being created from step 4. Ask for confirmation before editing anything.

6. **Apply the swaps.** For each confirmed file:
   - TO_PROJECT: comment out the `<PackageReference>` line(s), uncomment the `<ProjectReference>`
     line(s).
   - TO_PACKAGE: comment out the `<ProjectReference>` line(s), uncomment the `<PackageReference>`
     line(s).
   - Preserve all indentation and surrounding whitespace exactly.
   - Do not touch any lines that are not part of a matched pair.

7. **Build and check for conflicts.** After editing, run `dotnet build` on each modified project.
   - If the build succeeds, report success.
   - If the build fails with a CS1704 "assembly already imported" error, a transitive NuGet
     dependency is still pulling in the old package. Identify which dependency is the culprit by
     running `dotnet list package --include-transitive` and grepping for the conflicting assembly
     name. Report the offending transitive package to the user and offer to walk the chain (i.e.
     find that package's own csproj and apply the same swap there too).
   - If the build fails for any other reason, report the error and revert the changes.

8. **Report outcome.** Tell the user which files were changed and in which direction. Remind them
   that the csproj now has local project references active, and to swap back before committing or
   publishing.
