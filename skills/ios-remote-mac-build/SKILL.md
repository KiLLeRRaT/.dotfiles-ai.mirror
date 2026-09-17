---
name: ios-remote-mac-build
description: Develop iOS/Apple apps on the Linux workstation and build, test, run and package them on the remote macOS VM over SSH. Use whenever an Xcode project needs compiling, a simulator run, a build onto a physical iPhone, an unsigned .ipa, a new iOS project scaffolded, or an Apple API verified — i.e. any time "build this on the Mac" is the answer. Covers the SSH/rsync wrapper setup, xcodebuild invocations, the host's one-time sudo gates, physical-device deployment over USB passthrough, and the traps that silently produce wrong conclusions.
---

# Remote macOS builds from Linux

Albert's workstation is Arch Linux and **cannot build Apple platforms**. All compilation
happens on a QEMU/dockurr macOS VM reached over SSH. This skill is the procedure.

**The cardinal rule: the Linux tree is authoritative.** Edit on Linux, rsync to the Mac,
build there. Never edit on the Mac — the mirror is `rsync --delete` and your edits will
vanish without warning.

## 1. Connection

The VM is a **first-class LAN host** at `192.168.111.125` (DHCP reservation for MAC
`00:16:CB:4F:62:43`), on the same `192.168.111.0/24` subnet as everything else. Always this
exact form, and **always with `dangerouslyDisableSandbox: true`**:

```
ssh -i /home/albert/resilio-sync/sync/GBox/Applications/Tools/Scripts/Docker/agouws.gouws.org/dockurr-macos/id_ed25519 \
    -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes albert@192.168.111.125
```

| What | Where |
|---|---|
| macOS (ssh, Bonjour, Xcode) | `192.168.111.125` — the **VM's** DHCP lease, port 22 |
| Container web viewer | `192.168.111.246:8006` |
| Container VNC | `192.168.111.246:5900` |

- **`localhost:2200` / `localhost:8007` / `localhost:5901` are dead.** The compose `ports:`
  block is commented out: on a macvlan network the container exposes its ports on its own IP.
- Inside the sandbox it fails `ssh: connect … Connection refused`. That is the sandbox, **not**
  a host problem — don't diagnose it, just disable the sandbox.
- That key has no passphrase and deliberately bypasses Albert's 1Password SSH agent.
  `IdentitiesOnly=yes` stops the agent offering every identity first (which yields
  `sign_and_send_pubkey: signing failed … agent refused operation`); `IdentityAgent=none`
  silences it entirely.

**Macvlan isolates the Docker host from its own macvlan children**, so the workstation reaches
neither address by default. A persistent NetworkManager shim provides the path:

```
nmcli connection add type macvlan ifname macvlan-shim con-name macvlan-shim dev br0 \
  mode bridge ipv4.method manual ipv4.addresses 192.168.111.247/32
nmcli connection modify macvlan-shim ipv4.routes "192.168.111.246/32, 192.168.111.125/32"
```

**Those routes must be on-link (`dev macvlan-shim`), never `via 192.168.111.247`.** A `via` its
own address can't resolve: the route installs, `ip route get` looks right, and every packet
still dies with no ARP entry at all. If either address goes unreachable, check
`ip route show dev macvlan-shim` for a stray `via` before suspecting anything else.

`macvlan`/`macvtap` are kernel modules — after an Arch kernel upgrade without a reboot they
cannot load, and `docker compose up` fails with **`failed to create the macvlan port: operation
not supported`**. Diagnose with `modinfo -n macvlan`: "Module not found" while `uname -r`
disagrees with `ls /lib/modules/` means reboot, not a Docker problem.

### Use the committed wrappers if the project has them

As of task 0104, TrackIt (`/home/albert/source-g/Gouws.TrackIt.20260914_ag_ios-app/scripts/`)
commits a parameterised `scripts/` directory instead of scratchpad-authored wrappers: `macssh`,
`macssh-rsync`, `macsync`, `macbuild`, `macbuildtest`, `mactest`, `mackit`, `mactcintent`, a
committed `mac.env.example`, and a gitignored `mac.env` holding the real SSH key/host/remote-dir/
simulator values. Every wrapper derives its own repo root and reads `mac.env` from its own
location — no scratchpad step needed, and it works from any working directory.

**Check for `scripts/mac.env.example` at the repo root before writing anything into the
scratchpad:**

- If it exists: copy `scripts/mac.env.example` to `scripts/mac.env` (once — it's gitignored and
  persists) with this VM's real values, then call `scripts/macssh`, `scripts/macsync`,
  `scripts/macbuild`, etc. directly. If `mac.env` is missing, every wrapper fails with a clear
  "copy mac.env.example" error rather than doing something silent — that's by design, not a bug
  to work around.
- If it doesn't exist: this project hasn't adopted the pattern yet. Albert has said he's happy
  to duplicate the wrappers into new projects, so propose modelling a `scripts/` directory on
  TrackIt's rather than leaving one-off wrappers in the scratchpad — but ask first, since it adds
  files he'll commit. Until then, fall back to the scratchpad wrappers below.

### Scratchpad fallback (projects without a committed `scripts/`)

Write two scripts into the scratchpad and use them for everything. This is not optional
tidiness — it keeps `=` characters out of your Bash command lines, which is what stops the
permission analyser prompting on every call.

```sh
# macssh
#!/bin/sh
exec ssh -i /home/albert/resilio-sync/.../id_ed25519 \
  -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes albert@192.168.111.125 "$@"
```

```sh
# macssh-rsync  — used as: rsync -e /path/to/macssh-rsync ...
#!/bin/sh
# rsync invokes this as: macssh-rsync [-l USER] HOST COMMAND...
# Drop the -l pair AND the host, because the ssh line hard-codes the target.
[ "$1" = "-l" ] && shift 2
shift                      # drop the host argument
exec ssh -i /home/albert/resilio-sync/.../id_ed25519 \
  -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes albert@192.168.111.125 "$@"
```

**The `-l` shift is load-bearing.** Without it rsync passes `-l albert localhost …` straight
through and the remote shell tries to execute `albert` as a command. This has cost a full
debugging round more than once.

### Mirror the tree

A project with a committed `scripts/` uses `scripts/macsync` for this — its rsync line is the
one to reproduce exactly if you ever need to hand-run it. Otherwise, with the scratchpad
fallback:

```sh
rsync -a --delete --exclude .git --exclude .claude -e <macssh-rsync> \
  /home/albert/source-.../<repo>/src/  albert@192.168.111.125:<same relative path>/src/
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

The user views it at **http://192.168.111.246:8006** (the container's web viewer) or VNC
`192.168.111.246:5900`.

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

## 3a. Deploying to the physical iPhone

This **works** (proven 2026-09-14/15: iPhone 16 Pro `05ac:12a8`, iOS 26.6.2, macOS 26.6). The
full USB-passthrough derivation lives in agent memory under
`iphone-usb-passthrough-usbmuxd` — read it before changing any QEMU USB flag. The essentials:

**Only `usb-ehci` works.** On every xHCI model (dockurr's `nec-usb-xhci` with MSI on or off,
and `qemu-xhci`) the guest enumerates the phone fully — all 7 interfaces, drivers bound — but
**bulk IN transfers never complete**, so usbmuxd's handshake and the NCM link hang with no
error. The tell is `ptpcamerad: readBulkData: (timedout)`. Compose:

```yaml
      ARGUMENTS: >-
        -device usb-ehci,id=ehci
        -device usb-host,bus=ehci.0,vendorid=0x05ac,productid=0x12a8,id=iphone,guest-reset=false
        -monitor unix:/tmp/monitor.sock,server,nowait
```

Three host prerequisites, all required:

1. **Mask the Linux usbmuxd udev rule**, not just the service — it parks Apple devices at
   `bConfigurationValue=0` and claims the mux interface, giving QEMU
   `libusb_set_configuration: -6 [BUSY]`:
   `ln -sf /dev/null /etc/udev/rules.d/39-usbmuxd.rules`, `udevadm control --reload-rules`,
   `systemctl mask usbmuxd.service`, then replug.
2. **`/dev/bus/usb` as a bind mount plus `device_cgroup_rules: ['c *:* rwm']`** — never a
   `devices:` entry, which Docker resolves once at container creation while the phone
   re-enumerates constantly (`libusb_release_interface: -4 [NO_DEVICE]`).
3. **Settle, and pre-set configuration 6, before `compose up`.** `vendorid`/`productid`
   resolves once at QEMU start; mid-re-enumeration the identical file fails. Read
   `/sys/bus/usb/devices/<port>/devnum` twice a few seconds apart, then
   `echo 6 | sudo tee /sys/bus/usb/devices/<port>/bConfigurationValue`. Attaching while the
   phone sits at config 1 makes QEMU's config switch soft-disconnect it.

Success signature: devnum unchanged across `up`, config → 6, all 7 interfaces `Driver=usbfs`,
and a **Trust prompt on the phone**. Then, in the guest:

```sh
xcrun devicectl list devices
xcrun devicectl device info details --device <uuid>   # pairingState, developerModeStatus, ddiServices
```

**Enabling Developer Mode reboots the phone**, which drops USB — expect a down/settle/up cycle
after it. `connected (no DDI)` is normal until Xcode mounts the developer disk image.

**Signing needs the GUI once.** `xcodebuild -allowProvisioningUpdates` over SSH dies with
`User interaction is not allowed` — minting the development certificate needs the login
keychain. Do the first device build in Xcode over VNC (target → Signing & Capabilities →
Team), after which CLI builds work. Free Personal Team certs expire in 7 days; the first
launch of each app needs **Settings → General → VPN & Device Management → Trust** on the phone.

**Wireless deploy** removes the USB fragility entirely: pair once over USB, then Xcode →
Window → Devices and Simulators (⇧⌘2) → select the device → tick **Connect via network**. It
depends on Bonjour reaching the phone, which is why the VM is on the LAN subnet rather than
NAT'd. Confirm with `transportType: wireless` in `devicectl device info details`.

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
- Physical-device installation **is** covered — see §3a. It does *not* need a paid Apple
  Developer account: a free Personal Team signs and installs fine, with 7-day certificate
  expiry. The agent-memory note `iphone-usb-passthrough-usbmuxd` holds the full derivation,
  the attach-mode matrix (which controllers fail and how), and the diagnosis traps — read it
  before touching any QEMU USB flag rather than re-deriving them.
