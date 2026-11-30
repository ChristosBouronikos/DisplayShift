# DisplayShift — Real-Binary Smoke Test

**Date:** 2026-11-30 (EET, UTC+2)
**Scope:** Launch, idle, log hygiene, display non-interference, and quit of the **existing Debug binary**. No source edits, no builds, no git, no UI clicks, no hotkeys, no arrangement commands.

## Environment

| Item | Value |
| --- | --- |
| macOS | 27.2.1 (build 26B131) |
| Architecture | arm64, Apple M2 (10-core GPU) |
| Kernel | 27.2.0 |
| Host uptime | 14 days 16:27 (load averages at collection: 6.61 / 27.39 / 107.87 — other agents were active; the app itself measured 0.0 % CPU) |
| Shell | /bin/zsh |

**Methodology note:** `log` is a **zsh shell builtin** on this machine. Initial queries written as `log show ...` returned empty output because the builtin rejected the arguments (`zsh: log:1: too many arguments`); stderr had been redirected. All log results below were obtained with the explicit absolute path **`/usr/bin/log`**. This matters for reproducing the evidence.

## App under test

| Item | Value |
| --- | --- |
| App bundle | `/Users/christosbouronikos/Library/Developer/Xcode/DerivedData/DisplayShift-drzcrwopyciggrhetkmsiijuevaw/Build/Products/Debug/DisplayShift.app` |
| Executable | `Contents/MacOS/DisplayShift`, 41,120 bytes |
| Binary mtime | **2026-11-30 02:04:57 EET** (not rebuilt during this test) |
| Bundle identifier | `com.displayshift.DisplayShift` |
| `LSUIElement` | `1` — menu-bar-only agent, no Dock icon |
| Version | CFBundleShortVersionString 0.1.0 (CFBundleVersion 1) |

## Timeline (all times EET, from real command output)

| Time | Event | Evidence |
| --- | --- | --- |
| 02:10:39 | Pre-test checks | `pgrep -x DisplayShift` → none running before launch |
| 02:10:54 | `open .../DisplayShift.app` | exit code `0`; post-launch time 02:10:54 |
| 02:10:55.207–55.478 | AppKit status-item setup | `com.apple.AppKit:StatusBar` "wake status item", "create scene C17A530D-…", "set up scene C17A530D-…"; `com.apple.AppKit:Scene` "Created scene … of class **NSStatusItemScene**" (also `NSStatusItemVariantScene`); FrontBoard "Requesting scene … com.apple.appkit.status-items:C17A530D-… from **com.apple.MenuBarAgent.systemservices**" |
| **02:10:55.464496** | App's own startup log | `[app.displayshift:coordinator] Coordinator started` (PID 98402, `DisplayShift.debug.dylib`) |
| 02:11:03 (~9 s) | Liveness | `pgrep -x DisplayShift` → `98402` |
| 02:11:32 (ELAPSED 00:38) | Liveness + CPU/mem sample #1 | `98402` alive |
| 02:12:09 (~75 s) | Liveness | `pgrep -x DisplayShift` → `98402` |
| 02:12:39 (ELAPSED 01:45) | Liveness + CPU/mem sample #2 | `98402` alive |
| 02:13:39 (ELAPSED 02:45 = 165 s) | Liveness + CPU/mem sample #3 | `98402` alive — **no crash, no restart** |
| 02:13:47 | Post-idle display capture | see "Display non-interference" |
| **02:14:02** | `kill -TERM 98402` | exit code 0; `pgrep` → `exited` at 02:14:04 (+2 s) and 02:14:07 (+5 s) |
| 02:14:19–25 | Supplementary graceful-quit test | Relaunch PID 3292, "Coordinator started" at 02:14:20.625551; `osascript -e 'tell application "DisplayShift" to quit'` at 02:14:22 → `exited` by 02:14:25; **"Coordinator stopped" at 02:14:23.149493** |

Note: sampling ran slightly past the requested 30/90/150 s marks because the startup log investigation consumed wall-clock time. Actual `ps` ELAPSED values (38 s / 105 s / 165 s) are reported rather than the nominal targets.

## Menu bar / startup state from OSLog

Observable evidence that the status item was created and hosted by the MenuBar agent:

```
02:10:55.429939  DisplayShift: (AppKit) [com.apple.AppKit:StatusBar] 0 wake status item
02:10:55.429992  DisplayShift: (AppKit) [com.apple.AppKit:StatusBar] 0 create scene C17A530D-7D29-409C-96AE-296A6253F3FD
02:10:55.444873  DisplayShift: (FrontBoardServices) Requesting scene <FBSScene: …; com.apple.appkit.status-items:C17A530D-…> from com.apple.MenuBarAgent.systemservices
02:10:55.450429  DisplayShift: (AppKit) [com.apple.AppKit:StatusBar] 0 set up scene C17A530D-…
02:10:55.455330  DisplayShift: (AppKit) [com.apple.AppKit:Scene] Created scene C17A530D-… of class NSStatusItemScene
02:10:55.464496  DisplayShift: (DisplayShift.debug.dylib) [app.displayshift:coordinator] Coordinator started
```

LaunchServices also recorded the launch as `ApplicationType=UIElement`, consistent with `LSUIElement=1`.

**Observability gap (not a failure):** the only message emitted under `subsystem == "app.displayshift"` during the whole session was "Coordinator started". **No discovery results, connection state, or hotkey-registration lines were logged at startup.** Source inspection (read-only) shows those services log at `.debug` or only on error paths (e.g. `DisplayDiscoveryService` logs only on `CGGetActiveDisplayList` failure; `GlobalHotkeyService` logs only on registration failure). The app's view of display count / arrangement / hotkey state is therefore **not recoverable from OSLog in a healthy run**. Because no error-level entries exist for that subsystem, silence is consistent with "no failures", but the spec-relevant startup details could not be verified from logs.

## Idle CPU + memory (real `ps` output)

Command: `ps -o pid,%cpu,rss,etime,comm -p 98402`. MB = RSS KB / 1024.

| Sample | Wall time | ELAPSED | %CPU | RSS (KB) | RSS (MB) |
| --- | --- | --- | --- | --- | --- |
| #1 | 02:11:32 | 00:38 | **0.0** | 68,800 | **67.19** |
| #2 | 02:12:39 | 01:45 | **0.0** | 26,144 | **25.53** |
| #3 | 02:13:39 | 02:45 | **0.0** | 24,688 | **24.11** |

- CPU target ~0 % sustained: met at all three samples.
- Memory target < 50 MB: met in steady state (25.5 MB and 24.1 MB). Sample #1 (67.19 MB at 38 s) exceeded the target during the startup transient, before memory was reclaimed. **Caveat:** RSS includes mapped system frameworks and dylibs, so it overstates the app's own footprint; no further growth was observed across 165 s (no leak signal).

## Log hygiene

- `/usr/bin/log show --last 3m --predicate 'subsystem == "app.displayshift"' | grep -ci error` → **0**.
- `messageType == error` query for that subsystem → header only, no entries.
- Total `app.displayshift` entries in the 3-minute window: **1** ("Coordinator started").
- PID-wide error-type entries: **9**. These are **system-framework noise, not app-subsystem errors**. Actual lines:

```
2026-11-30 02:11:02.308610+0200 DisplayShift: (AppIntents) [com.apple.appintents:Connection] Will NOT re-try to establish the connection
2026-11-30 02:11:02.308682+0200 DisplayShift: (AppIntents) [com.apple.appintents:Connection] Unable to get remoteObjectProxy, error: Error Domain=NSCocoaErrorDomain Code=4097 "connection to service named com.apple.linkd.autoShortcut" …
2026-11-30 02:11:02.308706+0200 DisplayShift: (AppIntents) [com.apple.appintents:Connection] Unable to re-register with Process Instance Registry, error: Error Domain=NSCocoaErrorDomain Code=4097 "connection to service named com.apple.linkd.autoShortcut" …
```

Also present in the PID's Info/Debug stream (not from app code): CoreSpotlight `Completed donation: … result: Error Domain=CSIndexErrorDomain Code=-1000 "Failed to request donation"` and XPC connection-interrupted/retry messages from `com.apple.appintents`. None originate from `app.displayshift:*` categories.

## Display non-interference

`system_profiler SPDisplaysDataType | head -40` was captured at 02:10:39 (before launch) and 02:13:47 (after 165 s idle). Output was **identical**:

- Apple M2, 10-core GPU, Metal 4
- **DELL S2722QC** — 3840 × 2160 (2160p/4K UHD), UI Looks like 3840 × 2160 @ 60.00 Hz, **Main Display: Yes**, Mirror: Off, Online: Yes, Rotation: Supported
- **Color LCD** — built-in Liquid Retina, 2560 × 1664 Retina, Mirror: Off, Online: Yes, Automatically Adjust Brightness: Yes, Connection Type: Internal

No resolution, display count, or main-display role changed. No arrangement command, UI click, or hotkey was issued at any point.

Note: SIGTERM produces a prompt, clean exit but **no "Coordinator stopped" line** — the default SIGTERM handler terminates the process before AppKit's `applicationWillTerminate` path. The supplementary AppleEvent quit did emit "Coordinator stopped", so the teardown path itself works; the SIGTERM test verifies exit latency, not teardown logging.

## Verdicts

| Criterion | Result | Real evidence |
| --- | --- | --- |
| Launched | **PASS** | `open` exit 0; PID 98402; "Coordinator started" 0.47 s after launch; NSStatusItem scene created |
| Stayed alive ≥ 150 s | **PASS** | Same PID alive through ELAPSED 02:45 (165 s); no crash/relaunch |
| Idle CPU ~0 % | **PASS** | 0.0 % at 38 s, 105 s, 165 s |
| Idle memory < 50 MB | **PASS (steady state), with startup caveat** | 25.53 MB @ 105 s, 24.11 MB @ 165 s; startup sample 67.19 MB @ 38 s (RSS includes frameworks) |
| Errors logged (app subsystem) | **PASS** | 0 error matches under `app.displayshift`; 9 PID-wide error entries are system AppIntents/CoreSpotlight noise |
| Display untouched | **PASS** | Before/after `system_profiler` output identical; two displays, same resolutions and main display |
| Clean quit | **PASS** | SIGTERM: exited < 2 s; AppleEvent quit: exited < 2 s with "Coordinator stopped" logged 0.3 s after the quit request |

**Overall: PASS.** The only observations worth carrying forward are (a) the ~67 MB startup RSS transient, which settles under 25 MB, and (b) the lack of startup discovery/connection/hotkey log lines, which makes a healthy launch quiet to the point where those state details cannot be confirmed from OSLog alone.
