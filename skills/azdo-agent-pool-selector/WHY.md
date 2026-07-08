# Why this skill exists

Identified while working on **SAL.SALCore.MFA** (`Sandfield.SALCore.MFA
azure-pipelines.yml`).

The user already had an agent-pool picker (parameter + values list, default
to a self-hosted on-prem pool) on `SAL.Portal` and
`KR.Orca.CommercialVehicles2`, and wanted the same selector added to the MFA
pipeline, defaulting to the on-prem Windows agent. Since this is something
the user does across multiple repos as new pipelines are created or old ones
are brought up to the same standard, it's worth a skill instead of
re-deriving the parameter block and pool-wiring pattern from scratch (or by
re-reading sibling repos) each time.
