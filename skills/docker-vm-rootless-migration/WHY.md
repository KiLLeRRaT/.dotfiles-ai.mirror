# Why this skill exists

Identified on 2026-11-10 after moving three apps — SAIR.SpecificationPortal, the Sandfield wiki
(now SAL.MediaWiki, previously the mediawiki-sandfield folder of Servers.SALDOCPROD1) and
SAL.Sandfield.Recall — from the shared root Docker daemon on SALDOCDEV1/SALDOCPROD1 to per-app
rootless Docker with Azure Pipelines deployments. Albert has 3–4 more apps to give the same
treatment.

The wiki guide (Docker#Deploying_Docker_to_a_VM) covers the happy path, but each migration hit
traps that cost time: disk space under the containerd image store, untagged running images,
rootless Docker suddenly obeying ufw (502s and an exposed database), the systemd user manager not
being up right after enabling linger, a registration script from the wrong ADO environment that
hijacked another app's agent, systemd unit-name clashes between projects with the same
environment name, ADO's reserved `Deploy` job name, port clashes between VMs, secrets in `.env`
and committed config, and a git checkout on the server that made `git pull` dangerous.

It also captures how Albert wants to be walked through server work: one step per message, waiting
for his pasted output, literal commands, never printing secrets, and him doing all commits.
