# Why this skill exists

Identified while working on **ios-dev-test** (`~/source-local/ios-dev-test`) — a throwaway
SwiftUI weather app built to try out iOS 26 / Liquid Glass — and written up when the same
workflow was about to be repeated for the iOS app in **Gouws.TrackIt**.

Albert develops on Arch Linux, which cannot build Apple platforms at all. Every Apple build
goes to a QEMU/dockurr macOS VM over SSH. That arrangement is entirely undocumented in any
repo, and almost nothing about it is guessable from the code.

Getting the first app built took a full day, and most of that time went on things that look
like dead ends rather than steps:

- **Three separate `sudo` gates** on the VM, each only revealing itself after the previous
  one was cleared — and the third (`-runFirstLaunch`) hides behind a `xcodebuild -showsdks`
  that *succeeds*, so the toolchain looks healthy while every real invocation fails.
- **An rsync wrapper subtlety** (`-l <user>` must be shifted off alongside the host argument)
  that silently makes the remote shell try to execute `albert` as a command.
- **Liquid Glass living in `SwiftUICore`**, so grepping `SwiftUI.swiftinterface` returns zero
  hits and looks like proof the API doesn't exist.
- **`simctl` screenshots omitting glass layers entirely**, which reads as a rendering bug and
  isn't one — and which makes screenshot-based verification worthless for that whole class of UI.
- **Synchronized folder groups** removing pbxproj edits (great for parallel agents) at the
  cost of a repo-wide unique-basename rule that generic filenames violate immediately.
- **`CODE_SIGNING_ALLOWED = NO`** in a simulator-only scaffold becoming an invisible landmine
  later, because Xcode's Signing & Capabilities pane doesn't show it.

None of that is recoverable from the code, and a fresh session would re-derive it the slow
way every time. The permission-prompt shell rules also need restating in every delegated task
spec, and builder agents trip them far more often than the orchestrator does.

Agent memory already carries the *environmental* facts (host details, the usbmuxd/udev
conflict, the free-Apple-ID constraints), but memory is user-scoped orchestrator context —
it doesn't reach the builder agents doing the work, and it isn't a procedure. This skill is
the procedure, so it can be pulled into any repo and quoted straight into a task spec.

Deliberately **one** skill rather than two: a subagent proposed a narrower
`remote-mac-unsigned-ipa`, but splitting would duplicate the SSH and wrapper-script setup
across both for no benefit.

Physical-device installation is deliberately **out of scope**. It needs a paid Apple Developer
account, and the QEMU USB-passthrough route was investigated exhaustively and abandoned —
usbmuxd and QEMU cannot both hold the phone, and even with that resolved the device
re-enumerates out from under QEMU's handle.
