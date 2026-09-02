---
name: dosbox-game-bundle
description: Create a self-contained, relocatable DOSBox launcher bundle for a single DOS game — a self-locating wrapper script, a paths-free dosbox config, the game data in content/, and a .desktop template with install/uninstall. Use when asked to "make a launcher for <DOS game>", "add a dosbox shortcut", "make <game> runnable from dmenu / the desktop menu", "bundle another dosbox game", or to clone an existing bundle for a new game.
---

# Self-contained DOSBox game bundle

Produces one directory per game that contains **everything needed except the
`dosbox` binary itself**, and that keeps working when its absolute path differs
between machines (the games tree is Resilio-synced across an Arch/i3 box and a
Debian/Cinnamon box).

The canonical reference implementations are
`~/resilio-sync/sync/lenovo-sony/standalone-games/biomenace1/` and `.../prince/`.
**Read one before writing a new bundle** — cloning it and changing the inputs is
faster and safer than authoring from scratch, and has been confirmed as such in
practice.

## Inputs

- **game data dir** (required) — source directory, e.g. `.../dosbox/Games/PRINCE`
- **DOS executable** (required) — exact case, e.g. `PRINCE.EXE`
- **bundle id** (required) — lowercase slug, used for the dir, wrapper name, conf
  name and env-var prefix, e.g. `prince` → `PRINCE_GAME_DIR`, `PRINCE_DRY_RUN`
- **display name** (required) — menu label, e.g. `Prince of Persia`
- **bundle root** (optional) — default `~/resilio-sync/sync/lenovo-sony/standalone-games/`
- **per-game DOSBox tuning** (optional) — e.g. `cycles=fixed 20000` for Prince of
  Persia. Research this per game rather than defaulting blindly; it is the main
  thing that legitimately varies between bundles.

## Architecture — three path problems, three distinct fixes

This is the core of the design. Getting any one of these wrong produces a
launcher that silently fails on another machine.

| Problem | Fix |
|---|---|
| The wrapper must find its own bundle, even when symlinked into `~/.local/bin` | `readlink -f` on `${BASH_SOURCE[0]}` **before** `dirname`. A naive `dirname "${BASH_SOURCE[0]}"` resolves to `~/.local/bin` and breaks everything. |
| A DOSBox `.conf` cannot locate itself, so it can hold no paths | Put **zero paths and no `[autoexec]`** in the conf. The wrapper injects `-c "mount c \"$GAME_DIR\""` at runtime. |
| `.desktop` `Exec=` needs an absolute path that differs per machine | Ship a **`.desktop.in` template** with an `@EXEC@` placeholder; `install.sh` renders it locally. |
| `.desktop` `Icon=` has the same problem | Same fix — an `@ICON@` placeholder resolved at install time, falling back to the theme name `dosbox` when the bundle has no `icon.png`. |

Game data lives in `content/` **inside** the bundle — no relative hop out into
the surrounding tree, so the bundle is relocatable anywhere.

## Verified DOSBox facts — rely on these, don't re-derive

Confirmed against DOSBox **0.74-3** (`man dosbox`, plus real launches):

- **`-conf <file>` replaces the default config search outright.** Per the FILES
  section: "If a configfile is specified at the commandline that one will be
  used instead." The per-user config is read only if `-userconf` is *also*
  passed. **Never pass `-userconf`** — its absence is what isolates the bundle
  from the global config. Anything omitted from the conf falls back to DOSBox's
  **built-in** defaults, not to the global config.
- **`-conf` may be given multiple times**; later files override earlier ones.
- **`-c "command"` is repeatable** and runs commands at startup. End with
  `-c 'exit'` so DOSBox closes when the game quits (more reliable here than
  `-exit`, which is documented around the `[file]` argument).
- **`.desktop` `Exec=` does not expand `~`** — the freedesktop spec does no shell
  processing. This is the most common cause of a launcher that does nothing, and
  was the real bug in an earlier hand-rolled attempt. Always resolve absolute
  paths at runtime.
- **DOSBox's `MOUNT`, by contrast, *does* expand `~`** — verified empirically on
  0.74-3 (`mount c ~/...` in the global config resolves correctly). Do not
  "fix" a working tilde in a mount line; the two behave differently and it is
  easy to over-generalise from the `.desktop` rule to this one.
- **The default config search is cwd-dependent.** With no `-conf`, DOSBox loads
  `./dosbox.conf` **if the current working directory has one**, otherwise
  `~/.dosbox/dosbox-0.74-3.conf`. It announces the choice on stderr:
  `CONFIG:Loading primary settings from config file <path>`. So a global config
  living at `~/dosbox.conf` is only picked up when DOSBox is launched from the
  home directory — which is a strong independent reason bundles always pass an
  explicit `-conf`.
- **`waitonerror` defaults to `true`** — DOSBox waits for a keypress on a
  terminal that does not exist under dmenu/`.desktop`, hanging invisibly. Always
  set `waitonerror=false` in a GUI-launched bundle.
- **`fullresolution` must be `desktop`, never an explicit resolution.** An
  explicit value such as `640x480` makes SDL 1.2 perform a real hardware video
  mode switch. On exit SDL frequently fails to restore it under compositing
  window managers — confirmed on Debian/Cinnamon with muffin — leaving the
  **desktop stranded at the game's resolution** after quitting. `desktop`
  creates a fullscreen surface at the existing desktop resolution and scales
  into it, so no mode switch happens and there is nothing to fail to restore.
  Consequence: the image is scaled to fill the screen, which stretches it on a
  widescreen panel — so **always pair it with `aspect=true`**. That is the
  settled standard for these bundles and for the global config: it yields a true
  4:3 image with black bars at the left and right only, their width varying with
  the display's width. Bars appear at top and bottom only on a panel *narrower*
  than 4:3 (e.g. a 5:4 1280x1024 monitor), which is why `aspect=true` is
  sufficient to get the desired result without any further setting.
- **Mount the game directory *directly* as `C:`.** Do not mount a parent and
  `cd` into it: DOSBox invents 8.3 short names, and e.g. `BioMenace`,
  `BioMenace2`, `BioMenace3` all collapse to `BIOMEN~1`/`~2`/`~3` in cache
  enumeration order — which episode you get is not deterministic.
- **A typo'd config key is silently ignored**, not an error. The conf can only
  really be validated by launching once. Any *new* setting a bundle introduces
  (rather than copying from a known-good conf) is therefore unproven until the
  user smoke-tests it — say so in the report rather than implying otherwise.
- Config parsing happens **before** `SDL_Init`, so even a failed launch on a
  headless host validates the conf (it then exits with "Can't init SDL No
  available video device").
- **DOSBox can be run properly headless**, which makes far more testable than it
  first appears. Export `SDL_VIDEODRIVER=dummy` and `SDL_AUDIODRIVER=dummy` and
  it boots, runs its autoexec and `-c` commands, and exits. Emulated-screen
  output does not reach stdout — but you can capture it by mounting a scratch
  directory and redirecting **inside DOS**:

  ```
  -c 'mount d /tmp/probe' -c 'dir C:\ > D:\OUT.TXT' -c 'exit'
  ```

  then reading `/tmp/probe/OUT.TXT` on the Linux side. This verifies which conf
  loaded, whether a mount resolved, and what the drive actually contains. Put
  the env exports in a throwaway script rather than inline, to keep the invoking
  Bash command free of `=` assignments.

  **Narrow the listing to what you actually need** — e.g. `dir C:\<ENTRY>.EXE`
  rather than a bare `dir C:\`. The emulated screen is 25 lines, so a full
  listing of a large game directory scrolls and you silently lose the top of it.

  What this proves: the conf parses, the mount resolves, and the entry point
  exists at the expected size. What it cannot prove: speed, aspect, scaling or
  sound. Report it as such rather than implying the bundle is fully verified.

## Files to create

```
<bundle-root>/<bundle-id>/
├── <bundle-id>              0755  self-locating wrapper — the entry point
├── content/                       cp -a of the game data
├── dosbox-<bundle-id>.conf  0644  settings only: no paths, no [autoexec]
├── <bundle-id>.desktop.in   0644  template with @EXEC@ and @ICON@
├── install.sh               0755  render .desktop → apps dir; symlink wrapper → ~/.local/bin
├── uninstall.sh             0755  idempotent reverse
├── icon.png                 0644  optional, 256x256 — see Icons below
├── capture/                       created by DOSBox on Ctrl+F5; not shipped
└── README.md                0644
```

Shared across the bundle root (not per bundle): `make-icon.sh` and an
`icon-candidates/` artwork library.

Wrapper requirements: `#!/usr/bin/env bash`, `set -euo pipefail`; a `die()`
helper giving a one-line error plus actionable hints (never a shell trace);
validation of `dosbox` on PATH, conf present, game dir present, exe present
(note the exe is **case-sensitive** on Linux); a `<ID>_GAME_DIR` env override; a
`<ID>_DRY_RUN` mode that prints resolved paths and the exact command without
launching; **quote the mount path** (some games have spaces, e.g. "Bouncing
Babies"); and `cd -- "$bundle_dir"` before `exec` so DOSBox's relative
`captures`/`mapperfile` defaults land in the bundle rather than wherever dmenu
happened to be.

Carry over the curated global settings from `~/.dotfiles/dosbox/dosbox.conf`
(read it for current values) — keep the conf **minimal**, ~30 lines, not a 12 KB
dump of commented defaults.

**Do not copy that file's `fullresolution` / `windowresolution` values.** It sets
`fullresolution=640x480`, which causes the stuck-desktop-resolution bug described
above; the global config has the bug too. A bundle must always use
`fullresolution=desktop` and `windowresolution=800x600`. This exact mistake
shipped once already — blanket "carry over the global settings" is the
instruction that caused it, so treat these two keys as bundle-specific
overrides, not inherited values.

## Icons

`install.sh` resolves `@ICON@` to the absolute path of `<bundle>/icon.png` when
that file exists, and to the literal theme name `dosbox` when it does not — so a
bundle without an icon still installs and validates exactly as before.

**`Icon=` must NOT be quoted even when the path contains spaces, unlike `Exec=`.**
Per the desktop-entry spec `Exec=` is a tokenised argument list and needs
quoting, whereas `Icon=` is a single `iconstring` taken literally — quoting it
produces a path that does not resolve. This asymmetry looks like a bug; leave a
comment next to it so nobody "fixes" it.

**Sourcing artwork.** The GitHub repo `libretro-thumbnails/DOS` has four parallel
directories — `Named_Boxarts`, `Named_Logos`, `Named_Titles`, `Named_Snaps` —
covering a large share of DOS titles, and `github.com` is on Albert's network
allowlist so it can be fetched without disabling the sandbox. Notes:

- Naming is **inconsistent between those directories** (e.g. `The Incredible
  Machine (1993).png` under Logos vs `Incredible Machine, The (1993).png` under
  Titles), so look each path up per directory rather than deriving it.
- The GitHub contents API paginates at 1000 entries and truncates silently. Get
  the full list from the git trees API with `?recursive=1` (~7 MB of JSON) and
  grep it. Put the URL in a throwaway script so the `=` stays out of the Bash
  command.
- **Prefer box art or title screens over logos.** Logos are often 3:1 to 5:1
  wordmarks that become illegible smears at real menu size (32–48px), and some
  are white-on-transparent, i.e. invisible against a light menu theme. Judge
  every candidate at 48px, not at full size.
- Keep the reviewed library at `icon-candidates/` with a `refresh-candidates.sh`
  that regenerates it, so future games can be added without redoing the research.

**Processing.** `make-icon.sh` has two modes and picking the wrong one damages
the image:

- default (crop): aspect-correct, centre-crop to square, integer `point` upscale
  then Lanczos down. Right for **full-screen 4:3 DOSBox captures**, where losing
  the edges is harmless.
- `--fit`: resize to fit inside 256x256 and centre on a transparent canvas,
  never cropping. Right for **logos, box art, or anything far from square** —
  cropping a 3:1 wordmark decapitates it.

DOSBox writes Ctrl+F5 screenshots to `capture/` inside the bundle, because the
wrapper `cd`s there and the confs deliberately leave `captures` at its default.
That makes "play the game, press Ctrl+F5, run `make-icon.sh`" a viable fallback
for any game with no usable artwork online.

## Verification matrix

Run all of these and report results. Static checks matter more than usual
because the payoff — surviving relocation — cannot be observed locally.

1. `bash -n` and `shellcheck --severity style` clean on every script
   (`npx --yes shellcheck` if not installed). **Run `bash -n` once per file.**
   `bash -n a.sh b.sh` syntax-checks only `a.sh` and silently treats the rest as
   positional parameters — it returns 0 even when a later file is badly broken.
   Verified empirically: a valid script followed by one with a syntax error
   exits 0, while that same broken file alone exits 2. `shellcheck` does accept
   multiple files in one call; `bash -n` does not.
2. `desktop-file-validate` passes on the **rendered** template, including a path
   containing spaces.
3. Conf purity: `rg -n '[/~]' dosbox-<id>.conf` returns **no matches**. Note this
   constrains comment wording too — no slashes or tildes even in prose.
4. No `[autoexec]` section. **Use the anchored pattern `rg -n '^\[autoexec\]'`** —
   an unanchored `rg autoexec` gives a false positive against the conf's own
   header comment, which contains the literal phrase "NO `[autoexec]` section".
5. `content/<EXE>` exists and is non-empty; timestamps preserved (`cp -a`).
6. `diff -r --brief` against the source shows only the intended exclusions. This
   is the authoritative check on the copy — trust it over file counts, which are
   easy to get wrong in a brief.
7. Source directory unchanged — same file count and `du -sh`.
8. `<ID>_DRY_RUN=1 ./<id>` resolves the game dir to `<bundle>/content`.
9. Same dry run **through a symlink** in a temp dir — proves the `~/.local/bin`
   install will work.
10. **Relocation test:** `cp -a` the whole bundle to a temp dir, dry-run from
    there, confirm it resolves against the *copy's* `content/` with zero
    references to the original path. This is the real proof of portability.
11. Clean up temp dirs; confirm the real `~/.local` was not touched.

## Guardrails

- **Copy, never move.** Leave the source game directory byte-identical.
- **Exclude superseded launcher files and stray junk** from `content/` (e.g. an
  older `<game>.desktop` / `dosbox-<game>.conf` left in the game dir, or a
  downloaded `.url` shortcut). **Include** savegames, high-score tables and
  `CONFIG.*` so progress carries over — check for hand-named save backups, which
  are usually deliberate and must not be dropped or renamed.
- **Never run a git write command** (`add`/`commit`/`stage`/`rm`). Albert stages
  and commits manually — hard rule.
- **The games tree IS version-controlled, and the repo root is easy to miss.**
  It sits at `.../dosbox/Games/` — *not* at `dosbox/`, `lenovo-sony/` or `sync/`.
  Because `git rev-parse` searches **upward** from wherever you point it, running
  it against any of those parents returns "not a git repository" and looks like
  proof there is no repo. That is a false negative and it has already misled one
  run into writing the opposite claim into a bundle README. Verify with
  `git -C .../dosbox/Games rev-parse --show-toplevel`, and confirm a specific
  file with `git -C .../dosbox/Games ls-files --error-unmatch <path>`.
  `standalone-games/` is genuinely *not* a repo, so a bundle's saves are the
  unversioned copy while the originals have history. Mention this when it matters.
- **Don't launch `dosbox` bare on a headless host** — it just fails. Do use the
  dummy-driver probe described above to verify conf loading and mounts. Don't
  run `install.sh` against the real `$HOME` — sandbox `HOME`/`XDG_DATA_HOME`
  under `$TMPDIR` to test.
- **Warn about save divergence.** Copying the data forks the savegames from the
  original permanently. Document it; don't symlink them (that would defeat
  relocatability). Retiring the old copy is Albert's call.
- `content/` is the mount point, so DOSBox writes there — the bundle can't live
  on read-only media without `<ID>_GAME_DIR` pointing elsewhere.
- **Keep bundles consistent with each other.** Display settings should match
  across all bundles unless there is a game-specific reason. The settled
  baseline is `fullscreen=true`, `fullresolution=desktop`,
  `windowresolution=800x600`, `aspect=true`, `output=openglnb`,
  `scaler=normal3x`, `waitonerror=false`. Per-game divergence should normally be
  limited to `cycles` and sound settings; if a display setting genuinely needs
  to change, flag that the other bundles and the global config should change too.
- The dummy-driver probe proves config loading, mounts and drive contents. It
  cannot prove how the game *looks or feels* — speed, scaling, aspect, sound.
  The user must still smoke-test those.

## Known gaps

**dmenu will not see `.desktop` files.** The `$mod+d` binding runs
`dmenu_recency`, which enumerates executables on `$PATH` (`stest -flx $PATH`).
Cinnamon reads only `.desktop`. Supporting both means shipping both, with
`Exec=` pointing at the wrapper. And `~/.local/bin` is only appended to `PATH` in
`.zshrc` — an *interactive shell* rc — whereas dmenu inherits the **X session**
`PATH`. If dmenu is the primary launcher, the durable fix is a `PATH` export in
`.profile` or the i3 startup, which is **outside any bundle's remit**. Flag it;
don't silently patch shell rc files.

## Bash hygiene

Albert's `CLAUDE.md` is authoritative. In short: one simple command per call; no
`=` inside an argument not starting with `-`; no shell variables, `$(...)` or
loops in commands you *run*; no leading `cd` combined with a redirect; use
`git -C <path>`; prefer `rg`/`fd`. Prefer a single
`rsync -a --exclude ... src/ dest/` over a loop for the filtered copy. Watch for
game filenames containing spaces and commas — quote paths properly.
