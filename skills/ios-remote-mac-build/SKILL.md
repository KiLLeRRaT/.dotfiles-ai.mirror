---
name: ios-remote-mac-build
description: Develop iOS/Apple apps on the Linux workstation and build, test, run and package them on the remote macOS VM over SSH. Use whenever an Xcode project needs compiling, a simulator run, an unsigned .ipa, a new iOS project scaffolded, or an Apple API verified — i.e. any time "build this on the Mac" is the answer. Covers the SSH/rsync wrapper setup, xcodebuild invocations, the host's one-time sudo gates, and the traps that silently produce wrong conclusions.
---

# Remote macOS builds from Linux

Albert's workstation is Arch Linux and **cannot build Apple platforms**. All compilation
happens on a QEMU/dockurr macOS VM reached over SSH. This skill is the procedure.

**The cardinal rule: the Linux tree is authoritative.** Edit on Linux, rsync to the Mac,
build there. Never edit on the Mac — the mirror is `rsync --delete` and your edits will
vanish without warning.

## 1. Connection

Always this exact form, and **always with `dangerouslyDisableSandbox: true`**:

```
ssh -i /home/albert/resilio-sync/sync/GBox/Applications/Tools/Scripts/Docker/agouws.gouws.org/dockurr-macos/id_ed25519 \
    -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -p 2200 albert@localhost
```

- Inside the sandbox it fails `ssh: connect to host localhost port 2200: Connection refused`.
  That is the sandbox, **not** a host problem — don't diagnose it, just disable the sandbox.
- That key has no passphrase and deliberately bypasses Albert's 1Password SSH agent.
  `IdentitiesOnly=yes` stops the agent offering every identity first (which yields
  `sign_and_send_pubkey: signing failed … agent refused operation`); `IdentityAgent=none`
  silences it entirely.

### Build the wrappers first

Write two scripts into the scratchpad and use them for everything. This is not optional
tidiness — it keeps `=` characters out of your Bash command lines, which is what stops the
permission analyser prompting on every call.

```sh
# macssh
#!/bin/sh
exec ssh -i /home/albert/resilio-sync/.../id_ed25519 \
  -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -p 2200 albert@localhost "$@"
```

```sh
# macssh-rsync  — used as: rsync -e /path/to/macssh-rsync ...
#!/bin/sh
# rsync invokes this as: macssh-rsync [-l USER] HOST COMMAND...
# Drop the -l pair AND the host, because the ssh line hard-codes albert@localhost.
[ "$1" = "-l" ] && shift 2
shift                      # drop the host argument
exec ssh -i /home/albert/resilio-sync/.../id_ed25519 \
  -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -p 2200 albert@localhost "$@"
```

**The `-l` shift is load-bearing.** Without it rsync passes `-l albert localhost …` straight
through and the remote shell tries to execute `albert` as a command. This has cost a full
debugging round more than once.

### Mirror the tree

```sh
rsync -a --delete --exclude .git --exclude .claude -e <macssh-rsync> \
  /home/albert/source-.../<repo>/src/  albert@localhost:<same relative path>/src/
```

Mirror only the app subtree when the repo is mostly non-Apple code.

## 2. Host prerequisites — three sudo gates

`sudo` on the VM needs a password Claude does not have, so these are **human gates**. They
surface one at a time; ask for all three at once:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -license accept
sudo xcodebuild -runFirstLaunch
```

**The third is the trap.** After the first two, `xcode-select -p` and `xcodebuild -showsdks`
both look healthy — but every *real* invocation dies:

> `xcodebuild failed to load a required plug-in … try running 'xcodebuild -runFirstLaunch'`

because `/Library/Developer/PrivateFrameworks/CoreSimulator.framework` was never installed.
That one absence kills `xcodebuild -list`, `xcodebuild build`, `xcrun simctl` **and**
`xcrun actool` identically. Unprivileged `-runFirstLaunch` fails with `Install Failed:
Authorization is required` even though the user is in the `admin` group — over SSH there is
no GUI auth prompt, and SIP blocks DYLD workarounds. There is no non-root path.

> **`-showsdks` succeeding is not evidence the toolchain works.** Verify with
> `xcodebuild -list`, which actually loads the plug-ins.

## 3. Building

```sh
xcodebuild -project <path>/<Name>.xcodeproj -scheme <Name> \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -configuration Debug build CODE_SIGNING_ALLOWED=NO
```

Confirm the device name exists first via `xcrun simctl list devicetypes`; fall back to
`-destination 'generic/platform=iOS Simulator'`. Green is `** BUILD SUCCEEDED **`.

### Typecheck fallback when the Xcode driver is unusable

Raw toolchain compilation is unaffected by the missing plug-in, so Swift/SwiftUI API errors
can still be caught while a sudo gate is pending. Put it in a script file — it needs `$( )`:

```sh
xcrun --sdk iphonesimulator swiftc -typecheck \
  -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  -target arm64-apple-ios26.0-simulator -swift-version 6 -strict-concurrency=complete \
  $(find <app dir> -name '*.swift')
```

It will not validate the asset catalog or Info.plist generation.

### Running in the simulator

```sh
xcrun simctl boot "iPhone 17 Pro"
open -a Simulator
xcrun simctl install booted <DerivedData>/Build/Products/Debug-iphonesimulator/<Name>.app
xcrun simctl launch booted <bundle id>
```

The user views it at **http://localhost:8007** (the VM's web viewer) or VNC `localhost:5901`.

> **`simctl` screenshots silently omit `.glassEffect` layers.** Glass panels and the glass
> tab bar are simply absent from captures while everything else renders. This is a capture
> limitation, not an app bug — never verify glass from a screenshot, and never accept a
> subagent's "the glass isn't rendering" when the only evidence is one. `simctl` also has no
> tap command, so multi-screen apps can only be runtime-verified on the first screen.

### Unsigned `.ipa` for sideloading

```sh
xcodebuild -project … -scheme … -sdk iphoneos -configuration Release \
  -derivedDataPath ~/build/<name> clean build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS=""
```

Then wrap: an `.ipa` is a zip with the app under a top-level `Payload/` directory. Verify
`unzip -l` shows `Payload/<Name>.app/…` first, and `file Payload/<Name>.app/<Name>` reports
**arm64** (not simulator x86_64). Copy back into a git-ignored `publish/`.

## 4. Scaffolding a new Xcode project

Hand-author `project.pbxproj` with `objectVersion = 77` and a
**`PBXFileSystemSynchronizedRootGroup`** for the source folder. This is the Xcode 16+/26
default: files are discovered from disk, so adding one never edits the project file. That
removes the usual merge-conflict hotspot and lets independent work proceed in parallel.

**The constraint it imposes — state this in every delegated task spec:**

> No two `.swift` files anywhere under the synchronized folder may share a basename, even in
> different subfolders. It is one module and the compiler rejects duplicates with
> `filename "X.swift" used twice`.

Generic names (`Row.swift`, `Card.swift`, `ViewModel.swift`) are exactly what independent
agents converge on. Use type-prefixed names (`ForecastDayRow.swift`).

Standard layout: `.xcodeproj` and the source folder as siblings, so moving them together
(e.g. into `src/`) keeps every relative path valid. Ship a **shared** scheme under
`xcshareddata/xcschemes/` so `-scheme` works and it is committable.

### `.gitkeep` collides with synchronized groups

Empty folders need a `.gitkeep` to survive commit — but a synchronized root group treats every
non-source file as a **resource** and copies it to the bundle root, so two or more `.gitkeep`
files collide:

```
error: Multiple commands produce '.../TrackIt.app/.gitkeep'
```

The failure names a build-system conflict rather than the placeholder files, so it reads as a
project-file bug. Fix it with a build setting on **both** target configurations:

```
EXCLUDED_SOURCE_FILE_NAMES = ".gitkeep";
```

Scaffolds with empty `Models/`, `Features/`, `Components/` folders hit this on the very first
build. Set it pre-emptively whenever placeholders and a synchronized group coexist.

**Never set `CODE_SIGNING_ALLOWED`/`CODE_SIGNING_REQUIRED`/`CODE_SIGN_IDENTITY` to disable
signing in the pbxproj.** Xcode's *Signing & Capabilities* pane does not expose them, so they
become invisible landmines that silently yield an unsigned app that cannot install on a
device. Pass them on the `xcodebuild` command line for simulator builds instead.

## 5. Verifying Apple APIs

Never trust recall for recent SDK APIs — grep the SDK's own interface:

```
/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/\
iPhoneSimulator.sdk/System/Library/Frameworks/SwiftUI.framework/Modules/SwiftUI.swiftmodule/\
arm64-apple-ios-simulator.swiftinterface
```

> **Liquid Glass lives in `SwiftUICore`, not `SwiftUI`.** `glassEffect(_:in:)`,
> `glassEffectID(_:in:)`, `GlassEffectContainer` and `Glass` return **zero hits** in
> `SwiftUI.swiftinterface` — which reads exactly like "this API doesn't exist" and invites a
> wrong conclusion. Always grep `SwiftUICore.swiftinterface` too before declaring an API absent.

Also: `glassEffectID` only pairs reliably when applied to the **same view** as `.glassEffect`.
On an ancestor it compiles and then silently fails to morph — centralise both in one reusable
glass-panel wrapper so every call site is correct by construction.

## 6. Shell rules to carry into delegated task specs

Builder agents hit these more than you do, and each violation is a permission prompt that
interrupts Albert mid-run. Restate them verbatim in every spec:

- One simple command per Bash call.
- No `=` in any argument not starting with `-`, including inside quoted strings. Use
  `--- section ---`, never `=== section ===`. (`-destination 'platform=…'` therefore must go
  through a wrapper or script file.)
- No shell variables, `$…`/`${…}` expansions, or `for`/`while` loops — an unresolvable
  expansion can never be auto-approved and prompts *every* time, with no "don't ask again".
- No leading `cd` combined with a redirect or write; prefer `git -C <path>`.
- `rg`/`fd` locally — but **neither exists on the macOS host**, so use `grep`/`find` in
  remote commands. A `… | rg foo || echo "not found"` remote check reports a false negative
  because `rg` itself is missing, not because the thing is absent.

## 7. Human gates

- **Never** stage, commit, push, checkout, restore, stash or clean. Read-only git only.
- **Never** run docker commands — give Albert the command to run.
- Anything needing `sudo` on either host is his to run.

## Related

- `branch-naming` — for naming any branch this work needs.
- Physical-device installation is **not** covered here: it needs a paid Apple Developer
  account, and the QEMU USB passthrough route was investigated at length and abandoned. See
  the agent-memory notes on the Apple account constraints and the usbmuxd/udev conflict.
