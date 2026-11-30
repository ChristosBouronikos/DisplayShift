# DisplayShift — App-layer bug hunt

**Date:** 2026-11-30  
**Scope (read-only):** `App/AppState.swift`, `App/AppCoordinator.swift`, `App/AppDelegate.swift`, `App/StatusItemCoordinator.swift`, `App/DisplayShiftApp.swift`, `Services/GlobalHotkeyService.swift`, `Services/DisplayMonitoringService.swift`, `Services/PreferencesService.swift`, `Services/LaunchAtLoginService.swift`. No source was modified; no build/git commands were run.  
**Method:** Static tracing of the command transactions, hotkey registration, status-item clicks, monitoring lifecycle and login-item binding. Findings are limited to behaviours I could reproduce by reasoning from the code; spec-checklist nits already recorded in `services-audit.md` / `ui-audit.md` are not repeated unless they have a concrete runtime consequence.

## Findings

| # | Severity | File:line | Failure scenario | Minimal fix |
|---|---|---|---|---|
| 1 | MINOR | `App/AppState.swift:498` | `setLaunchAtLogin(_:)` guards on the cached `launchAtLogin` property rather than the live `loginItem.isEnabled`. If the user approves/disables the login item in System Settings (or an earlier attempt left the cache stale), toggling to the same value as the cache becomes a no-op and the Settings switch snaps to the wrong state. | Guard against `loginItem.isEnabled` instead of the cached property: `guard enabled != loginItem.isEnabled else { return }`. |
| 2 | MINOR | `App/AppState.swift:169-176` | `refreshDisplays(_:)` updates `displays`/`connectionState`/`detectedArrangement` but never clears `lastError`. A command that failed with “No external monitor…” keeps that banner in `ArrangementControlsView` after the external display is reconnected and the state becomes `.ready`. | Clear `lastError` in `refreshDisplays(_:)` when the new `connectionState == .ready && !isApplying`. |
| 3 | MINOR | `App/AppCoordinator.swift:174-186` | On a failed `registerHotkeys()`, `appState.present(error)` sets `lastError`, but a later *successful* registration (e.g. after the user fixes the conflicting shortcut) never clears it, so the stale hotkey error stays on screen. | Call `appState.clearError()` at the end of the `do` block in `registerHotkeys()`. |
| 4 | MINOR (latent) | `Services/DisplayMonitoringService.swift:210-223` | `deliver()` releases the lock, reads hardware, then schedules `Task { @MainActor in onDisplaysChanged?(displays) }`. `stop()` cancels the pending `DispatchWorkItem` but cannot cancel that already-enqueued main-actor task, so a late delivery can call `refreshDisplays` after teardown and mutate `AppState`. | Capture a monotonic generation/`running` check and make the main-actor task a no-op when `running == false` (or gate on a token incremented in `stop()`). |
| 5 | MINOR (latent) | `Services/GlobalHotkeyService.swift:53-54`; `App/AppCoordinator.swift:144-155` | When every shortcut is disabled, `update(shortcuts:)` removes the hot-key refs but leaves the Carbon event handler installed; `AppCoordinator.stop()` only nils `onAction` and never calls a teardown. The handler and its retained callback box live until process exit. | Add `teardown()` to `GlobalHotkeyService` (remove handler + release box) and call it from `update` when `enabled.isEmpty` and from `AppCoordinator.stop()`. (Already noted as F6 in `services-audit.md`; still unfixed.) |
| 6 | MINOR (latent) | `Services/DisplayMonitoringService.swift:192-208` | `scheduleDelivery()` cancels the previous `DispatchWorkItem` outside the lock, but a work item that has already started `deliver()` is not stopped by `cancel()`, and `deliver()` does not check cancellation. Bursts can therefore produce duplicate/out-of-order `onDisplaysChanged` calls. | Check the work item’s `isCancelled` at the top of `deliver()` (pass the item in, or use a generation counter) before reading hardware. |
| 7 | NIT | `App/StatusItemCoordinator.swift:138-143` | Popover height is `max(320, fitting.height)` with no upper bound; a large SwiftUI fitting size can push the popover past the intended band. | Clamp both axes, e.g. `min(480, max(320, fitting.height))`. |

No BLOCKER or MAJOR defect found in this layer. The transaction guard, snapshot capture ordering, and actor hops are sound (see trace sections).

## Trace — 1. AppState command paths

- `beginTransaction()` (`AppState.swift:303-311`) is non-`async`, runs on `@MainActor`, and performs check-and-set of `isApplying` in one synchronous step, so rapid hotkey presses cannot interleave between the check and the write. Every public command (`toggleArrangement`, `swapDisplays`, `apply`, `applyHorizontal`, `applyVertical`, `undoLastChange`) opens with `guard beginTransaction() else { return }` followed by `defer { endTransaction() }` (`:181-275`), so an early return (connection error, no toggle target, stale snapshot) still clears the flag. `endTransaction()` (`:313-316`) clears `isApplying` and `pendingPreset`.
- `applyTarget(_:)` (`:318-342`) captures `before = captureSnapshot()` (`:323`) *before* `await applier.apply(...)` (`:326`), and only publishes it as `lastSnapshot` after the await returns successfully (`:331-333`). A failed apply leaves the previous undo entry intact and never publishes a new one (covered by `UndoAndRememberTests.testFailedApplyRecordsNothingAndPublishesNoUndoSnapshot`).
- `recordLastUsed(_:)` (`:484-493`) is called only after a successful apply (`:334`), and only persists when `rememberLastUsed` is on, so a failed or non-recording apply cannot poison the remembered presets.
- `lastError` is cleared at transaction start (`:306`) and on success (`:335`); failures go through `present(_:)` (`:339`, `:544-550`). The remaining gap is finding 2: a display reconnection does not clear a stale error.
- `confirmationMessage`/`confirmationTask` are cancelled and cleared in `beginTransaction()` (`:307-309`), and `announceSuccess(_:)` (`:556-565`) cancels the previous task before scheduling a new one, so a confirmation from apply N cannot outlive apply N+1.
- One residual hazard: `restoreDefaultPreferences()` (`:416-421`) resets prefs and re-registers hotkeys but does not clear `lastSnapshot`/`lastError`/`confirmationMessage`. Not a crash, but stale UI state can survive a defaults reset.

## Trace — 2. Hotkey registration flow in AppCoordinator

- `registerHotkeys()` (`AppCoordinator.swift:174-186`) reads `appState.preferences.shortcuts`, calls `hotkeys.update(shortcuts:)`, and on throw presents the error. Because `update` validates duplicates *before* `unregisterAll()` (`GlobalHotkeyService.swift:70-76`), a conflict never leaves the app with no hotkeys.
- `onShortcutsChanged` (`AppState.swift:480-482`) is invoked by `setShortcut`, `setShortcutEnabled` (via `setShortcut`), `applyShortcuts`, `resetShortcuts` and `restoreDefaultPreferences`, so individual enable/disable and full-map edits all re-register (findings 3 and 5 aside).
- Hotkey delivery hops through `Task { @MainActor in await self.perform(action) }` (`AppCoordinator.swift:115-117`), so commands always run on the main actor; `GlobalHotkeyService.deliver` (`:220-228`) already guarantees main-thread invocation.
- While a transaction is in flight, the command returns immediately from `beginTransaction()`; the Carbon event has already been consumed (service returns `noErr`), so the press is dropped for that instant but the registration stays intact and the next press works. No permanent loss.
- Gap: a failed registration leaves `lastError` set even after a later success (finding 3), and disabling all shortcuts leaves the handler installed (finding 5).

## Trace — 3. StatusItemCoordinator

- `install()` (`StatusItemCoordinator.swift:65-92`) is idempotent and cleans up the item if the button is missing.
- Click handling (`:104-119`) distinguishes secondary clicks via `rightMouseUp` or `.control` (`:106-107`); `directClickMode` is re-read from `appState.preferences` on every click (`:109`), so Settings changes take effect without restart. A direct click fires `Task { await appState.toggleArrangement() }` (`:112-114`), which the `isApplying` guard drops if a transaction is running.
- Popover is `.transient` (`:45`); Reduce Motion is re-evaluated on every open (`:127-129`) and also at init (`:48`).
- `remove()` (`:94-100`) closes the popover and removes the item.
- No transaction overlap is possible from the popover: arrangement controls are disabled while `isApplying` (`ArrangementControlsView.swift:85-86`), and `canUndo` is false while applying (`AppState.swift:115`).

## Trace — 4. Monitoring lifecycle

- `start()` (`DisplayMonitoringService.swift:77-132`) registers the CG reconfiguration callback with a retained context box, adds the three observers, and is idempotent via `running`.
- `handleReconfiguration()` (`:182-188`) re-checks `running` under the lock before scheduling, so a callback arriving during teardown is a no-op at the scheduling stage.
- `scheduleDelivery()` (`:192-208`) coalesces bursts with a cancelled `DispatchWorkItem` and a 0.3 s debounce; `deliver()` (`:210-223`) re-checks `running`, clears `pendingDelivery`, reads hardware on the private queue, and hops to the main actor for `onDisplaysChanged`.
- `stop()` (`:134-168`) cancels pending delivery, unregisters the callback, releases the context box, and removes observers. `deinit` calls `stop()`.
- Residual hazards: the main-actor task scheduled by `deliver()` cannot be cancelled by `stop()` (finding 4); a work item already running when cancelled is not stopped (finding 6); and the callback pointer lifetime race noted as F5 in `services-audit.md` remains.

## Trace — 5. LaunchAtLogin

- `LaunchAtLoginService` reads `SMAppService.mainApp.status` live on every call (`:30-32`); `setEnabled` treats already-registered/unregistered as success (`:38`, `:44`, `:49`, `:55`) and maps other failures to `DisplayConfigurationError.launchAtLoginFailed` (`:46`, `:57`).
- `AppState.setLaunchAtLogin` (`:497-511`) updates the published `launchAtLogin` from `loginItem.isEnabled` after both success and failure, so the UI follows the system state after a toggle.
- Gap: the guard uses the cached value instead of the live one (finding 1), and `GeneralSettingsView` never refreshes `launchAtLogin` on appear, so external approval/disable changes are not reflected until the user toggles.

## Verified correct (this layer)

- Transaction guard is atomic on `@MainActor` and cannot leak through early returns or cancellation (`AppState.swift:181-275`, `:303-316`).
- Snapshot is captured pre-change and published only after verified success (`:323`, `:331-333`); undo validates IDs/sizes before restoring (`:362-378`).
- Hotkey duplicate detection runs before any unregistration (`GlobalHotkeyService.swift:70-76`); partial registration rolls back (`:102-105`).
- Monitoring is event-driven with debouncing and symmetric teardown (`DisplayMonitoringService.swift`).
- Preferences are persisted on every mutation via `UserDefaults` (`PreferencesService.swift:44-50`).
- Launch-at-login error mapping and already-registered/unregistered handling are correct (`LaunchAtLoginService.swift`).

## Pointer

Full findings table and traces above; top issues are findings 1, 2 and 4. Source untouched.