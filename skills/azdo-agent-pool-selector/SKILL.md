---
name: azdo-agent-pool-selector
description: Add (or update) a selectable "Agent Pool" parameter to an Azure DevOps pipeline YAML, matching the pattern already used in SAL.Portal and KR.Orca.CommercialVehicles2. Use whenever asked to add a build-agent-pool picker to a pipeline, or to make a pipeline's pool selectable at queue time instead of hardcoded.
---

# Azure DevOps agent pool selector

Adds a `parameters` entry that lets a user pick the agent pool when manually
queuing a pipeline run, defaulting to a self-hosted on-prem pool instead of
Microsoft-hosted agents.

> **Required, not optional:** `pool.name` must reference the parameter via a
> `variables:` indirection (`$(AgentPool)`), never a direct template
> expression (`${{ parameters.AgentPool }}`). The direct form breaks the
> pipeline outright — see "Wiring it into `pool:`" below. This was confirmed
> the hard way on `SAL.SALCore.MFA`: the direct form was tried first, the
> pipeline failed to run with `A template expression is not allowed in this
> context`, and it had to be fixed to the indirection form. Always start with
> the indirection form.

## The standard parameter block

Insert this after `trigger:` and before `pool:` (or before `stages:`/`jobs:`
if there's no root-level pool):

```yaml
parameters:
- name: AgentPool
  displayName: 'Agent Pool'
  type: string
  default: 'sandfield-selfhosted-onprem-windows'
  values:
  - 'Azure Pipelines'
  - 'Albert Only'
  - 'sandfield-selfhosted-onprem-linux'
  - 'sandfield-selfhosted-onprem-windows'
```

The four `values` are fixed — they're the actual pool names configured in the
Azure DevOps org. Don't add, remove, or rename them unless the user says the
org's pools have changed.

### Picking the `default`

- If the user names a pool explicitly, use it.
- Otherwise infer from the pipeline's existing `vmImage`: `windows-latest` →
  `sandfield-selfhosted-onprem-windows`, `ubuntu-latest`/`linux` →
  `sandfield-selfhosted-onprem-linux`.
- If genuinely ambiguous (e.g. no vmImage, or a mixed multi-stage pipeline),
  ask the user rather than guessing.

## Wiring it into `pool:`

A direct template expression in `pool.name` (`name: '${{ parameters.AgentPool }}'`)
fails on some pipelines with `A template expression is not allowed in this
context`. Always use the variable-indirection form instead: copy the
parameter into a `variables:` entry, then reference it as a runtime
expression (`$(AgentPool)`) in `pool.name`.

**Single-stage pipelines** (root-level `pool:` + `steps:`, no `stages:`):

```yaml
pool:
  name: $(AgentPool)
  vmImage: 'windows-latest'

variables:
  AgentPool: ${{ parameters.AgentPool }}
  # ...other existing variables
```

**Multi-stage pipelines**: every job that currently declares its own `pool:`
gets the same treatment — don't add a single root-level pool that jobs then
silently inherit, match the existing per-job structure. The `variables:`
entry only needs to be declared once (root-level), and every job's `pool:`
can reference the same `$(AgentPool)`:

```yaml
variables:
  - name: AgentPool
    value: ${{ parameters.AgentPool }}

stages:
- stage: Build
  jobs:
  - job:
    pool:
      name: $(AgentPool)
      vmImage: 'ubuntu-latest'
    steps: ...
```

Reference: `KR.Orca.CommercialVehicles2/azure-pipelines/KR.Orca.CV2.Web.yml`
uses this exact pattern (parameter name `BuildAgent` there instead of
`AgentPool`).

## Steps

1. Find the pipeline YAML (repo root `*.yml`/`*.yaml`, or an
   `azure-pipelines/` directory).
2. Read it fully first — note every existing `pool:` block and whether the
   file uses `stages:` or is a flat `steps:` pipeline.
3. Add the `parameters` block once, near the top (after `trigger:`).
4. Add (or extend) a root-level `variables:` block with
   `AgentPool: ${{ parameters.AgentPool }}`.
5. Update each `pool:` block to use `name: $(AgentPool)`, preserving the
   existing `vmImage:` line underneath.
6. Leave `trigger:` and other existing variables untouched.
7. Don't stage or commit the change — that's the user's call.

## Notes

- Don't put the template expression directly in `pool.name` — even quoted
  (`name: '${{ parameters.AgentPool }}'`), some pipelines reject it with `A
  template expression is not allowed in this context`. The variable
  indirection above avoids this reliably, so use it every time rather than
  trying the direct form first.
