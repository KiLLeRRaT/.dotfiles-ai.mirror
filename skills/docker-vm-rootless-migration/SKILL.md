---
name: docker-vm-rootless-migration
description: Move an app on a Sandfield Docker VM (SALDOCDEV1 = UAT, SALDOCPROD1 = PROD) from the shared root Docker daemon to its own rootless Docker as a per-app service user, and deploy it with an Azure Pipelines build + per-environment deployment (agent runs as that service user). Walks Albert through the server side one step at a time, waiting for pasted output, and delegates the pipeline YAML. Use when asked to "give X the rootless treatment", "move X to rootless docker", "set up a pipeline that deploys X to SALDOCDEV1/SALDOCPROD1", "migrate X off the root docker daemon", or similar.
---

# Docker VM: root → rootless + pipeline deploy

Proven on SAIR.SpecificationPortal, the Sandfield wiki (SAL.MediaWiki), SAL.Sandfield.Recall and
SALNet v3 (ECR variant: `SAL.SALNet.v3/azure-pipelines/templates/deploy-docker-vm-ecr.yml`) (Nov 2026), UAT first, then PROD. The setup guide is the wiki page
https://wiki.sandfield.co.nz/Docker#Deploying_Docker_to_a_VM — section numbers below (10.x) refer
to it. Read it (mediawiki MCP, `wiki.sandfield.co.nz`, page `Docker`) at the start.

## Ground rules
- **One step per reply.** A few commands, what to look for, then stop and wait for Albert's pasted
  output. Never post a 10-step runbook.
- **Albert runs every server command.** Don't ssh. Give literal values — no `<placeholders>` in
  pasteable commands (zsh parses `<x>` as a redirect; `$HOSTNAME` may be unset in zsh).
- **Never print secrets.** To learn which settings exist use names only:
  `sudo grep -oE '^[A-Za-z_.]+(__[A-Za-z_.]+)*=' .env`. When Albert must copy secret values, say
  "don't paste this output to me".
- **No staging/committing.** Repo edits go to a builder agent; Albert commits.
- Do UAT (SALDOCDEV1) end to end, prove it with a pipeline run, then PROD (SALDOCPROD1).
- Root daemon stays: Nginx Proxy Manager and other apps still run there. Only stop *this* app's
  stack (`sudo docker compose down` in its folder, never `-v`).

## Inputs to establish (Step 0)
App/repo, ADO project, image name, Dockerfile path + build secrets (NuGet `nuget_pat` / npm token —
both come from `$(System.AccessToken)`; the project's "<Project> Build Service (sandfield)" needs
Feed Reader on the feed), versioning (GitVersion + tag trigger, or date-sha tag), server folder per
VM (they can differ, e.g. `sal.recall` vs `sal-recall`), service user name (Albert's preference:
match the folder, e.g. `sair-specificationportal`; reuse an existing group if one exists), data
dirs + container UIDs, published ports, DB type (in-compose DB → pre-deploy backup step; external
SQL → none), env names in ADO.

## Phase A — read-only inventory (per server)
```bash
sudo docker ps -a --filter name=<app> --format '{{.Names}}  {{.Image}}  {{.Status}}  {{.Ports}}'
sudo docker inspect <container> --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}'
sudo docker inspect <container> --format '{{range .Mounts}}{{.Source}} -> {{.Destination}}{{println}}{{end}}'
sudo docker compose images          # exact image IDs, incl. UNTAGGED ones
sudo grep -nE 'image:|ports|[0-9]+:[0-9]+|env_file|/mnt/' docker-compose.yml
systemctl show -p User -p ExecStart 'vsts.agent.*'
sudo ufw status numbered
df -h /
```
(Fill in literal names before giving these to Albert.) Look for: the image line (pinned version vs
`${TAG}`), whether `.env` holds secrets and is world-readable, an untagged running image (e.g. a DB
whose tag moved on), port clashes with other apps on that VM (`sudo ss -ltnp | grep -E ':80[0-9][0-9] '`),
whether the folder is inside a git checkout (`/opt/sandfield/scripts.docker` on PROD was — removed),
and disk space (SALDOCDEV1 is a 39 GB disk; rootless images take ~2x).

## Phase B — pipeline (delegate to a builder, in parallel with Phase C)
Copy the structure of an existing one — don't invent:
- `~/source/SAL.Sandfield.Recall/azure-pipelines.yml` + `azure-pipelines/templates/deploy-docker-vm.yml`
  (no DB, no ports → "container stays running" smoke test, `VERSION` in `.env`, per-env `serverAppDir`)
- `~/source/SAIR.SpecificationPortal/azure-pipelines/...` (Postgres in compose → pg_dump backup step,
  HTTP smoke test, port per env)
- `~/source/SAL.MediaWiki/azure-pipelines.yml` (repo files rsynced to the server, secrets.env check,
  per-env port via `.env`)

Must-haves: tag trigger (or master), AgentPool parameter, BuildKit `--network host` build with the
token passed as a BuildKit secret, `docker save | zstd` artifact, deployment job **not named
`Deploy`** (ADO restricted word — use `Deploy_${{ parameters.resourceName }}`), rootless check
(`docker info --format '{{.SecurityOptions}}'` contains `rootless`), folder/permission check,
`umask 007` in steps writing to the app folder, update only the tag line in `.env` (never `cat
.env`), smoke test, prune (newest 5 + current + previous), remove tarball, rollback hint using
`sudo -u $(id -un) -H`. Keep the PROD stage **commented out** until SALDOCPROD1 is registered in the
PROD environment — ADO rejects the whole run at queue time otherwise. Have the builder run a YAML
parse and `bash -n` on extracted scripts; verify its diff yourself.

## Phase C — server, per VM (one step each)
1. **Prereqs (10.1)** once per VM: `uidmap docker-ce-rootless-extras`; if
   `sysctl kernel.apparmor_restrict_unprivileged_userns` = 1, add the rootlesskit AppArmor profile.
2. **User (10.2):** `groupadd --system` (skip if the group exists), `useradd --gid <group>
   --create-home --shell /usr/sbin/nologin <user>`, check `/etc/subuid` + `/etc/subgid`, note the uid.
   `loginctl enable-linger <user>`.
3. **Rootless Docker (10.3):** first `sudo -u <user> env XDG_RUNTIME_DIR=/run/user/<uid> systemctl
   --user is-system-running` must say `running` — right after enabling linger it may not be up yet
   and the setup tool then says "systemd not detected". Then `dockerd-rootless-setuptool.sh install`,
   `systemctl --user enable docker`, `docker context use rootless`, confirm `name=rootless`.
4. **Back up** while still on the root daemon (pg_dump / mysqldump to `~`), check the size.
5. **Copy exact images:** `sudo docker save <img:tag> ... | sudo -u <user> -H docker load`. For an
   untagged running image: `sudo docker tag <id> tmp:x`, save that, re-tag on the rootless side,
   remove both temp tags. Verify with `.Created` (IDs differ under the containerd store). Check `df`.
6. **Stop** the root stack (downtime starts). Stop/disable any old pipeline agent first.
7. **Compose + .env:** switch the image line to `${TAG}` (sed), add `TAG=<current>` to `.env`
   (`sudo sed -i -e '$a\' .env` first so it doesn't glue to the last line), `cd /` (you lose
   access), then 10.4: `chown -R <user>:<group>`, `chmod -R g+rwX,o-rwx`, setgid dirs. Files
   bind-mounted into a container whose process isn't root (e.g. `LocalSettings.php`) stay `o+r`.
8. **Data (10.5):** `sudo chown -R <user>:<group>` the data dirs (not `lost+found`), then
   `sudo -u <user> -H docker run --rm -v <dir>:/d alpine chown -R <uid>:<uid> /d` per container UID
   (MySQL/Postgres 999, www-data 33). On the host they show as subuid-start + UID − 1.
9. **Start:** `sudo -u <user> -H bash -c 'cd <folder> && docker compose up -d --no-build && docker compose ps'`,
   then logs + a real health signal (HTTP code, or the app doing its job, e.g. a sync finishing).
10. **Firewall (10.6):** rootless Docker obeys ufw. Per published port:
    `sudo ufw allow from 172.16.0.0/12 to any port <p> proto tcp comment 'npm -> <user>'`; check the
    public URL (502 = missing rule). Audit `Anywhere` rules the root daemon used to bypass (a DB on
    5432 was open to the internet this way) — test from Albert's workstation with `nc -zv -w 5 <ip> <port>`
    (needs sandbox off; the office IP is whitelisted for some ports, so "closed" is conclusive,
    "open" may be office-only).

## Phase D — pipeline agent per VM (as the service user)
1. Albert copies the registration script from **the right project + environment**, removes
   `sudo ./svc.sh install;` / `sudo ./svc.sh start;`, saves it to `/tmp/azure-agent.sh`.
2. Check before running (prints no token):
   `grep -oE -- "--(environmentname|projectname) [^ ]+|svc.sh [a-z]+" /tmp/azure-agent.sh`
3. `sudo -u <user> -H bash -c 'cd ~ && whoami && bash /tmp/azure-agent.sh'`, then `rm` it.
   **If it asks "Pool already contains an agent … Replace?", answer N** — the script is from the
   wrong environment (a Y once hijacked the wiki's agent; recovery = clear that agent's `.agent`,
   `.credentials`, `.credentials_rsaparams` and re-register it with Replace=Y).
4. `echo DOCKER_HOST=unix:///run/user/<uid>/docker.sock | sudo -u <user> tee -a /home/<user>/azagent/.env`
5. **Service-name clash:** the unit is `vsts.agent.<org>.<env>.<host>.service`; two projects with an
   environment of the same name (`UAT`/`PROD`) on one VM collide ("Failed: error: exists"). Check
   `systemctl list-units 'vsts.agent.*'` first; if needed edit line 3 of `svc.sh`
   (`SVC_NAME=... "vsts.agent.sandfield.<app>-UAT.<HOST>.service"`).
6. `sudo bash -c 'cd /home/<user>/azagent && ./svc.sh install <user> && ./svc.sh start'`;
   `systemctl show -p User -p ActiveState 'vsts.agent.*'`. Remind Albert to `exit` any
   `sudo -u <user> bash` shell (else `sudo` asks for the service user's nonexistent password).
7. ADO: resource online; add **Approval** + **Exclusive Lock** checks on the environment.

## Phase E — run and verify
Albert commits + tags/pushes; first run needs **Permit** on pool and environments. Verify with the
ADO MCP (`pipelines_build_log`): agent ran as the service user, rootless check passed, deploy
recreated the container, smoke test passed. Note that a re-run of the same tag may not recreate
the container (identical image) — the next real release proves it.

## Phase F — cleanup and docs
- Remove the app's images from the root daemon once nothing uses them
  (`sudo docker ps -a --filter ancestor=<img>` empty first).
- Uninstall + `config.sh remove` the old agent; remove orphan `/azagent*` dirs.
- Secrets committed to repos: move them to a server-only file (pattern: `secrets.env` +
  `env_file:` + `secrets.env.example`, pipeline check that fails naming missing keys; see
  SAL.MediaWiki). Mention rotation once; Albert decides when.
- Server folder must be a plain directory, not a git checkout (stash/pull there breaks live config
  and can delete untracked-in-HEAD `.env` files).
- Update wiki pages via the `wiki-page-editor` agent with a diff preview; save only after Albert
  approves. Keep `Docker` and app pages consistent with what was done.

## Traps (all hit for real)
- Containerd image store → different IDs, ~2x disk; ENOSPC on SALDOCDEV1 mid-load.
- Port already taken on the other VM (wiki: 8083 used by ai-usage-report on PROD → `WIKI_PORT=8082`
  in PROD `.env`, compose `${WIKI_PORT:-8083}:80`).
- ufw becomes effective (missing NPM rule → 502; old `Anywhere` rules → exposure).
- Wrong-environment registration script; same-name environment unit clash.
- `Deploy` job name rejected; YAML parse doesn't catch it.
- `.env` world-readable on the server; secrets in `.env` must never be printed by the pipeline.
- Build-agent leftovers: the on-prem Linux agents share ONE DinD daemon (`Servers.SALAZAGENTS01`),
  so remove only this build's own tags after the push (`condition: always()`, `continueOnError`),
  never `docker system/image prune`. `ECRPushImage@1` leaves a second local tag
  (`<acct>.dkr.ecr.<region>.amazonaws.com/<repo>:<pushTag>`) — remove it too or the image stays.
  Inspect via `sudo docker compose exec agent-1 docker image ls` (the `dind` container has no
  unix socket). Build cache is auto-GC'd at 50 GB.
- ECR-based apps (SALNet v3) keep pushing to ECR instead of a `docker save` artifact; the deploy
  template does a fresh ECR login with the `AWS` service connection, pulls, then `docker logout`.
  Afterwards remove root's old images and `sudo docker logout <registry>` on each VM.
- Published DB ports on the root daemon (`0.0.0.0:5432`) bypass ufw — check them on every VM.
