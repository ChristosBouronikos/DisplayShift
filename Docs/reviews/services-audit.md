# DisplayShift — Services audit

**Date:** 2026-11-30
**Scope (read-only):** `Services/*.swift` (8 files), `Models/ServiceProtocols.swift`, `Models/DisplayInfo.swift`; cross-checked against `Engine/DisplayLayoutEngine.swift`, `Engine/GeometryValidator.swift`, `App/AppCoordinator.swift`, `App/AppState.swift`, `Models/DisplayPreferences.swift`, `Models/KeyboardShortcut.swift`, `Models/DisplayConfigurationError.swift`, `Tests/*`, `project.yml`.
**Method:** Static reading only. No code was modified; no build/git commands were run. One standalone `swiftc -typecheck` probe was used solely to confirm the `GetEventParameter` buffer-size argument type against the installed SDK.
**Verdict:** No BLOCKER or MAJOR defect found. The implementation follows the specified workflow closely; the deviations are narrow (one spec-named API not called, two unchecked return codes, one dead callback hook, callback-teardown lifetime races). Details below.

---

## 1. Spec compliance checklist

Line references are to the file named in the requirement unless stated otherwise.

### Discovery (§5)

| Requirement | Status | Evidence |
|---|---|---|
| `CGGetActiveDisplayList` | ✅ | `DisplayDiscoveryService.swift:51,57` (count probe + filled array, both `.success` checked) |
| `CGGetOnlineDisplayList` (fallback) | ✅ | `DisplayDiscoveryService.swift:67,73` |
| `CGDisplayIsBuiltin` | ✅ | `DisplayDiscoveryService.swift:106` |
| `CGDisplayIsMain` | ⚠️ | Not called anywhere. Primary is derived from `CGMainDisplayID()` plus ID equality at `DisplayDiscoveryService.swift:35,107` — functionally equivalent, but the spec-named API is absent. |
| `CGMainDisplayID` | ✅ | `DisplayDiscoveryService.swift:35`; also `DisplayConfigurationService.swift:365` |
| `CGDisplayBounds` | ✅ | `DisplayDiscoveryService.swift:86` |
| `CGDisplayCopyDisplayMode` | ✅ | `DisplayDiscoveryService.swift:88`; pixel size / refresh rate read at `:92-100` |
| `CGDisplayIsInMirrorSet` | ✅ | `DisplayDiscoveryService.swift:114` |
| `NSScreen.localizedName` matched to CG IDs | ✅ | `DisplayDiscoveryService.swift:130-133` via `NSScreenNumber` device-description key; main-thread only (`:122`) |
| Persistent identifier where available | ✅ | `DisplayDiscoveryService.swift:104,152-159` — stable vendor/model/serial composite; comments explain why runtime IDs are unusable |
| Runtime IDs not assumed stable; re-identify before EVERY configuration | ✅ | `DisplayDiscoveryService.swift:15-16` (no caching); fresh reads at `DisplayConfigurationService.swift:98` (apply), `:149` (restore), `:265` (verify), `:285` (rollback) |
| Exactly 2 active independent displays (1 built-in + 1 external) required | ✅ | `DisplayDiscoveryService.swift:187-210`; `DisplayConfigurationService.swift:99-100,383-403` |
| Clear unsupported-configuration message; never silent rearranging | ✅ | `DisplayConfigurationService.swift:383-403` throws distinct errors; user text at `DisplayConfigurationError.swift:26-37,55-57` |
| No hardcoded manufacturers / resolutions / IDs | ✅ | No such constants in `Services/`; only the default macOS virtual key codes for hotkeys (`DisplayPreferences.swift:15-21`), which are input bindings, not display IDs |

### Configuration workflow (§7)

| Step | Status | Evidence |
|---|---|---|
| 1. Refresh display list | ✅ | `DisplayConfigurationService.swift:98` |
| 2. Validate configuration supported | ✅ | `DisplayConfigurationService.swift:99-100,383-403` |
| 3. Capture existing state | ✅ | `DisplayConfigurationService.swift:109-110` (also `AppState.swift:285`) |
| 4. Identify primary | ✅ | `DisplayConfigurationService.swift:112,376-381` |
| 5. Calculate origins | ✅ | `DisplayConfigurationService.swift:114-120`; engine `DisplayLayoutEngine.swift:27-90` |
| 6. Validate resulting geometry | ✅ | `DisplayConfigurationService.swift:122-131`; `GeometryValidator.swift:23-90` |
| 7. `CGBeginDisplayConfiguration` | ✅ | `DisplayConfigurationService.swift:59-66,213` |
| 8. Both origins in SAME transaction | ✅ | `DisplayConfigurationService.swift:220-230` (single `configuration` ref for both targets) |
| 9. Check return code of EVERY operation | ⚠️ | Begin/configure/complete checked at `:214,222,234`; **`CGCancelDisplayConfiguration` return ignored at `:223,235,313`** (see F1) |
| 10. `CGCompleteDisplayConfiguration` | ✅ | `DisplayConfigurationService.swift:233` |
| 11. Wait for reconfig event OR bounded verification | ✅ | `DisplayConfigurationService.swift:44-46,256-280` (max 10 × 100 ms) |
| 12. Re-read actual arrangement | ✅ | `DisplayConfigurationService.swift:265` |
| 13. Verify origins + primary | ✅ | `DisplayConfigurationService.swift:266-275` (tolerance ±1 pt, primary still primary) |
| 14. Update state from verified configuration | ✅ | `AppState.swift:298,257` refreshes only after `apply`/`restore` returns successfully; the service's rollback snapshot is captured pre-change at `DisplayConfigurationService.swift:109` |
| 15. Report success or meaningful error | ✅ | `DisplayConfigurationService.swift:247` throws; `DisplayConfigurationError.swift:24-60` messages; `AppState.swift:495-501` surfaces |
| Cancel unfinished transaction on any failure | ⚠️ | Configure/complete failures cancel at `:223,235`; **rollback completion failure does not cancel at `:322-329`** (see F2) |
| Permanent by default | ✅ | `DisplayConfigurationService.swift:232`; `DisplayPreferences.swift:38` (`true`); `AppState.swift:291` passes the preference |
| Optional session-only mode | ✅ | `DisplayConfigurationService.swift:232` (`.forSession`); `DisplayPreferences.swift:37,67`; toggle in `GeneralSettingsView.swift:30` |
| Prevent concurrent transactions | ✅ | `DisplayConfigurationService.swift:180-196,334-346` (atomic flag under `stateLock`); second layer at `AppState.swift:266-277`. Tested at `DisplayConfigurationServiceTests.swift:233-260` |
| Never report success merely because request submitted | ✅ | `DisplayConfigurationService.swift:242-248` — success logged only after `verify()` |
| One controlled restoration attempt, no infinite retry | ✅ | `DisplayConfigurationService.swift:244-246,284-330`; guard at `:286-297`. Tested at `DisplayConfigurationServiceTests.swift:200-229` |

### Preservation (§8)

| Requirement | Status | Evidence |
|---|---|---|
| Only origins may change | ✅ | `DisplayConfigurationService.swift:67-69` is the only configuration setter; no mode/rotation/HDR/color/brightness/mirroring/primary calls anywhere in `Services/` |
| Resolution, HiDPI, refresh rate untouched | ✅ | Read-only at `DisplayDiscoveryService.swift:88-100`; never written |
| Primary designation untouched | ✅ | `DisplayLayoutEngine.swift:78-84` normalizes primary to `(0,0)`; `DisplayConfigurationService.swift:273` verifies it is unchanged; no main-display setter is called |
| Mirroring untouched | ✅ | `DisplayDiscoveryService.swift:114` only reads; mirrored layouts rejected at `:193` |
| Night Shift / wallpaper / Dock untouched | ✅ | No related APIs referenced |
| No intentional window move/resize | ✅ | No window APIs in `Services/` or `Engine/` |

### Lifecycle (§13)

| Requirement | Status | Evidence |
|---|---|---|
| `CGDisplayRegisterReconfigurationCallback` + `CGDisplayRemoveReconfigurationCallback` | ✅ | Register `DisplayMonitoringService.swift:54-64`; remove `:115-120`; reached via `stop()` and `deinit` (`:39-41`) |
| AppKit / NSWorkspace notifications supplement CG | ✅ | `DisplayMonitoringService.swift:66-91` (`didChangeScreenParameters`, `willSleep`, `didWake`) |
| Debounce bursts | ✅ | `DisplayMonitoringService.swift:27,34-37,152-168` (0.3 s, coalesced `DispatchWorkItem`) |
| No continuous polling | ✅ | Only the bounded §7 verification loop (`DisplayConfigurationService.swift:255-280`); monitoring is event-driven |
| UI updates on main actor | ✅ | `DisplayMonitoringService.swift:180-182`; `AppCoordinator.swift:91-102`; `AppState` is `@MainActor` (`AppState.swift:10`) |
| No automatic reapply after reconnection unless enabled | ✅ | `DisplayMonitoringService.swift:170-183` only calls `refreshDisplays` (`AppCoordinator.swift:91-93`); no apply path in the monitor. ⚠️ Note: no user-facing opt-in exists, so the "unless enabled" branch is simply absent — still compliant with "do not reapply automatically". |
| All callbacks/observers removed on teardown | ✅ | `DisplayMonitoringService.swift:98-128,39-41`; hotkeys `GlobalHotkeyService.swift:30-36,116-126` (see F6 for handler retained on update) |

### Hotkeys (§10)

| Requirement | Status | Evidence |
|---|---|---|
| Carbon `RegisterEventHotKey` (permission-minimal) | ✅ | `GlobalHotkeyService.swift:63-70`; no event tap / accessibility usage |
| No general-purpose keyboard listener / input recording | ✅ | Only `kEventHotKeyPressed` installed (`GlobalHotkeyService.swift:93-105,130-151`) |
| Detect duplicates within app before registration | ✅ | `GlobalHotkeyService.swift:46-49,184-194`; throws before `unregisterAll()` at `:51` |
| Handle registration errors / conflicts | ✅ | `GlobalHotkeyService.swift:72-80,107-112`; messages at `DisplayConfigurationError.swift:48-51` |
| Defaults ^⌥D / ^⌥S / ^⌥H / ^⌥V / ^⌥Z | ✅ | `DisplayPreferences.swift:14-25` (key codes 0x02/0x01/0x04/0x09/0x06); `Tests/GlobalHotkeyServiceTests.swift:22-46` |
| Rapid repeated presses cannot overlap transactions | ✅ | `AppState.swift:268-273` (`isApplying` guard, main-actor serialized); service backstop `DisplayConfigurationService.swift:180-184` |
| Proper unregister / cleanup | ⚠️ | `unregisterAll()` on every update and in `deinit` (`GlobalHotkeyService.swift:51,30-36,116-126`); event handler stays installed when all shortcuts are disabled (`:53-54`) and `AppCoordinator.stop()` (`:122-133`) only nils `onAction` (see F6) |

### Preferences

| Requirement | Status | Evidence |
|---|---|---|
| `UserDefaults` + `Codable` | ✅ | `PreferencesService.swift:17-26`; `DisplayPreferences.swift:29-30,92-122` |
| Injectable suite for tests | ✅ | `PreferencesService.swift:24`; `DisplayPreferences.swift:99` |
| Corrupt data → defaults | ✅ | `DisplayPreferences.swift:102-107` (`try?` decode, fallback `DisplayPreferences()`); partial payloads handled at `DisplayPreferences.swift:56-71` |
| Tests never touch real standard defaults | ✅ | `PreferencesTests.swift:11-12` uses `UserDefaults(suiteName:)`; `:17` removes the domain |

### Launch at login

| Requirement | Status | Evidence |
|---|---|---|
| `SMAppService` (macOS 13+) | ✅ | `LaunchAtLoginService.swift:2,11-44`; deployment target 13.0 at `project.yml:6-7,13` — no availability annotation needed |
| Error mapping | ✅ | `LaunchAtLoginService.swift:29-30,40-41` → `DisplayConfigurationError.launchAtLoginFailed` (`:52-53`) |
| Already-registered / unregistered treated as success | ✅ | `LaunchAtLoginService.swift:22,28` and `:33,39`; live status read each call (`:14-16`) |

### Diagnostics

| Requirement | Status | Evidence |
|---|---|---|
| On-demand local text report | ✅ | `DiagnosticsService.swift:30-54`; invoked from `AppState.swift:470-472` |
| Copy to pasteboard only | ✅ | `DiagnosticsService.swift:56-65` (`NSPasteboard.general`) |
| No disk logging / no network | ✅ | No file or URL APIs in `Services/`; only `os.Logger` and `NSPasteboard` |

### Concurrency / logging

| Requirement | Status | Evidence |
|---|---|---|
| OSLog for errors | ✅ | `Logger` declared in all six logging services (e.g. `DisplayConfigurationService.swift:38`, `DisplayMonitoringService.swift:22`, `GlobalHotkeyService.swift:20`) |
| No persistent diagnostic logging unless enabled | ✅ | Only `os.Logger`; `.notice`/`.debug` levels used but still unified logging, no files written |

---

## 2. Findings table

| # | Severity | File:line | Issue | Spec ref | Suggested one-line fix |
|---|---|---|---|---|---|
| F1 | MINOR | `DisplayConfigurationService.swift:223,235,313` | `CGCancelDisplayConfiguration` return value discarded with `_ =`; spec requires checking every operation's return code. | §7 "check the return code of EVERY operation" | Capture the `CGError` and log it (and surface it if it is the only failure) instead of `_ = cancelConfig(...)`. |
| F2 | MINOR | `DisplayConfigurationService.swift:322-329` | In `attemptRollback`, a failed `CGCompleteDisplayConfiguration` is logged but the transaction is not cancelled, unlike the main commit path. | §7 "Cancel unfinished transaction on any failure" | On `completeError != .success`, call `_ = cancelConfig(configuration); clearConfiguration()` before logging. |
| F3 | MINOR | `DisplayDiscoveryService.swift:35,107` | `CGDisplayIsMain` — explicitly named in the spec — is never called; primary is inferred via `CGMainDisplayID()` equality. | §5 must-use list | Use `CGDisplayIsMain(id) != 0` for `isPrimary` (keep `CGMainDisplayID()` for the snapshot fallback). |
| F4 | MINOR (latent) | `DisplayConfigurationService.swift:34,110,369-374` | `onSnapshotCaptured` is never assigned anywhere in the app (grep confirms only declaration + `guard let`); the pre-change snapshot is published before verification, which would contradict "undo always restores the last verified layout" if wired. | §7 "update state from verified configuration" | Remove the unused callback, or move `publishSnapshot` after `verify()` succeeds. |
| F5 | MINOR | `DisplayMonitoringService.swift:56,103,116-119,138`; `GlobalHotkeyService.swift:103,149,30-36` | `Unmanaged.passUnretained(self)` userData with removal in `stop()`/`deinit`: an in-flight CG reconfiguration or Carbon hot-key callback on another thread can dereference `self` after teardown begins. | §13 "All callbacks/observers removed on teardown"; "thread-safety assumptions" | Retain a dedicated token object for the callback userData (or `passRetained` and balance on removal) so in-flight callbacks hold a strong reference. |
| F6 | MINOR | `GlobalHotkeyService.swift:53-54`; `AppCoordinator.swift:122-133` | When every shortcut is disabled, `unregisterAll()` runs but `InstallEventHandler`'s handler stays installed; `stop()` only nils `onAction` and never explicitly tears the service down. | §10 "Proper unregister/cleanup" | Add a `teardown()` that removes the event handler, call it from `update` when `enabled.isEmpty` and from `AppCoordinator.stop()`. |
| F7 | NIT | `DisplayConfigurationError.swift:48-50` | `.hotkeyConflict` and `.hotkeyRegistrationFailed` both say "already used by another app", but conflicts detected at `GlobalHotkeyService.swift:46-49` are *within* the app. | §10 "Detect duplicate shortcuts WITHIN the app" | Add a distinct `.duplicateShortcut` case with accurate wording. |
| F8 | NIT | `DisplayMonitoringService.swift:116-119` | `CGDisplayRemoveReconfigurationCallback` return code ignored. | §7 "check the return code of EVERY operation" (by analogy) | Log the `CGError` when removal fails. |
| F9 | NIT | `AppState.swift:145-158` | No user setting exists to opt into automatic reapply after reconnection (behaviour is safe — it never reapplies — but the spec's conditional feature is unimplemented). | §13 "unless the user enables it" | Optionally add an opt-in preference and apply the verified preset on `.ready` transitions. |

**No BLOCKER or MAJOR findings.** F1–F6 are narrow and mostly affect rare failure/teardown paths; none causes an incorrect arrangement or silent success.

---

## 3. API-usage correctness review

### CoreGraphics — discovery

| Call site | Function / argument order | Return checked | Notes |
|---|---|---|---|
| `DisplayDiscoveryService.swift:51,57` | `CGGetActiveDisplayList(count, ids, &actual)` — `(maxCount, outArray, outCount)` ✅ | ✅ both | Count probe with `0, nil` then filled call; correct `UInt32` counts. |
| `DisplayDiscoveryService.swift:67,73` | `CGGetOnlineDisplayList(count, ids, &actual)` ✅ | ✅ both | Same pattern. |
| `DisplayDiscoveryService.swift:35` | `CGMainDisplayID()` ✅ | n/a | Thread-safe query. |
| `DisplayDiscoveryService.swift:86` | `CGDisplayBounds(id)` ✅ | n/a | Global logical points, as documented at `:85`. |
| `DisplayDiscoveryService.swift:88` | `CGDisplayCopyDisplayMode(id)` ✅ | n/a (`if let`) | Swift ARC-managed `CGDisplayMode`; no explicit release needed. |
| `DisplayDiscoveryService.swift:106,108,114,115` | `CGDisplayIsBuiltin`, `CGDisplayIsActive`, `CGDisplayIsInMirrorSet`, `CGDisplayRotation(id)` ✅ | n/a (Bool/Double) | Matches spec list except `CGDisplayIsMain` (F3). |
| `DisplayDiscoveryService.swift:155-157` | `CGDisplayVendorNumber/ModelNumber/SerialNumber(id)` passed to `%04x` ✅ | n/a | `UInt32` is a valid `CVarArg` for `%x`. |

### CoreGraphics — configuration

| Call site | Function / argument order | Return checked | Option flags / thread |
|---|---|---|---|
| `DisplayConfigurationService.swift:61` (`beginConfig`) | `CGBeginDisplayConfiguration(&configuration)` ✅ | ✅ at `:214` | Config ref stored under `stateLock` (`:354-358`); called on `workQueue` (`:39,187`). |
| `DisplayConfigurationService.swift:68` (`configureOrigin`) | `CGConfigureDisplayOrigin(config, displayID, x:Int32, y:Int32)` ✅ | ✅ at `:222`, `:311` | Both displays use the single ref from `currentConfiguration()` (`:218`); coordinates range-checked at `:405-413`. |
| `DisplayConfigurationService.swift:71` (`completeConfig`) | `CGCompleteDisplayConfiguration(config, option)` ✅ | ✅ at `:234`, `:325` | `option` is `.permanently` (default) or `.forSession` (`:232,322`) — correct `kCGConfigure*` equivalents. |
| `DisplayConfigurationService.swift:74` (`cancelConfig`) | `CGCancelDisplayConfiguration(config)` ✅ | ❌ ignored at `:223,235,313` | F1. Called on the same background queue; no concurrent transaction can invalidate the ref. |
| `DisplayConfigurationService.swift:54-57` | `CGDisplayRegisterReconfigurationCallback(callback, userInfo)` ✅ | ✅ at `:58` | Callback skips `.beginConfigurationFlag` (`:136`); `userInfo` pointer is stable but unretained (F5). |
| `DisplayConfigurationService.swift:116-119` | `CGDisplayRemoveReconfigurationCallback(callback, userInfo)` ✅ — **same function pointer and same `toOpaque()` pointer as registration** | ❌ ignored (F8) | Removal symmetry via `stop()`/`deinit` ✅; guarded by `registered` flag (`:109-110`). |

### Carbon — hotkeys

| Call site | Function / argument order | Return checked | Notes |
|---|---|---|---|
| `GlobalHotkeyService.swift:63-70` | `RegisterEventHotKey(keyCode, modifiers, EventHotKeyID, GetApplicationEventTarget(), 0, &reference)` ✅ | ✅ `status == noErr` **and** `reference != nil` at `:72` | Modifier mask matches Carbon constants (`KeyboardShortcut.swift:16-19`; cross-checked with SDK via test `GlobalHotkeyServiceTests.swift:68-80`). Rollback on failure at `:75`. |
| `GlobalHotkeyService.swift:98-105` | `InstallEventHandler(GetApplicationEventTarget(), UPP, 1, &eventType, userData, &handler)` ✅ | ✅ at `:107` | Only `kEventHotKeyPressed` received; no general listener. |
| `GlobalHotkeyService.swift:136-144` | `GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)` ✅ | ✅ at `:145` | Argument order and optional `outActualType`/`outActualSize` correct; the `ByteCount` buffer-size argument type-checks against the installed SDK. |
| `GlobalHotkeyService.swift:124` | `UnregisterEventHotKey(reference)` ✅ | n/a (OSStatus ignored) | All refs cleared under `lock` (`:116-126`); called from `update` and `deinit`. |
| `GlobalHotkeyService.swift:33` | `RemoveEventHandler(eventHandler)` ✅ | n/a | Deinit only (F6). |

### Other platform APIs

- `SMAppService.mainApp.status/register()/unregister()` — `LaunchAtLoginService.swift:14-43`: correct property/method names, no `async` misuse, failure re-checks live status. ✅
- `UserDefaults.data/set` with JSON `Codable` — `DisplayPreferences.swift:99-121`: injectable, corrupt-data fallback. ✅
- `NSScreen.screens` / `NSDeviceDescriptionKey("NSScreenNumber")` — `DisplayDiscoveryService.swift:121-140`: main-thread gate and lock-protected cache. ✅
- `NSPasteboard.general.clearContents()/setString` — `DiagnosticsService.swift:56-65`: on-demand only. ✅

### Observer/callback removal symmetry

| Register | Remove | Symmetric? |
|---|---|---|
| CG reconfigure callback `DisplayMonitoringService.swift:54` | `DisplayMonitoringService.swift:116` via `stop()`/`:40` deinit | ✅ (F5 lifetime caveat) |
| `didChangeScreenParameters` `DisplayMonitoringService.swift:70-76` | `center.removeObserver` `:125` | ✅ |
| `willSleep` `:77-83` | `workspaceCenter.removeObserver` `:126` | ✅ |
| `didWake` `:84-90` | `workspaceCenter.removeObserver` `:126` | ✅ |
| `InstallEventHandler` `GlobalHotkeyService.swift:98` | `RemoveEventHandler` `:33` (deinit only) | ⚠️ F6 |
| Each `RegisterEventHotKey` `:63` | `UnregisterEventHotKey` `:124` via `unregisterAll()` `:51,31` | ✅ |

---

## 4. Concurrency hazards

**The "prevent concurrent transactions" guard is sound.** `DisplayConfigurationService.beginReconfiguration()` (`:334-340`) performs check-and-set under `stateLock`; there is no window between the check and the flag write. `performTransaction`'s `defer { endReconfiguration() }` (`:184`) runs after the continuation returns with no intervening suspension point, so a new transaction cannot slip in. The second layer, `AppState.beginTransaction()` (`:268-273`), is non-`await` and executes on the `@MainActor`, so it is also atomic. Verified by `DisplayConfigurationServiceTests.swift:233-260`.

**CG config ref access is sound.** `activeConfiguration` is only written under `stateLock` (`:354-358`) and read under it (`:348-352`). Because `reconfiguring` permits exactly one transaction, no two callers can use or clear the same `CGDisplayConfigRef` concurrently. CG configuration primitives run on the private serial `workQueue` (`:39,187`), not the main thread, which is safe for CoreGraphics.

**Name cache is sound.** `NSScreen` is touched only on the main thread; background callers read a lock-protected snapshot (`DisplayDiscoveryService.swift:122-139`).

**Monitoring state is sound.** All mutable flags and the pending work item are lock-protected (`DisplayMonitoringService.swift:98-128,142-193`). `deliver()` re-checks `running` under the lock, so a work item racing with `stop()` is a no-op.

Residual hazards:

1. **F5 — unretained callback userData.** Both `CGDisplayRegisterReconfigurationCallback` (`DisplayMonitoringService.swift:56`) and `InstallEventHandler` (`GlobalHotkeyService.swift:103`) pass `Unmanaged.passUnretained(self).toOpaque()`. Removal (`DisplayMonitoringService.swift:116`, `GlobalHotkeyService.swift:33`) does not guarantee an already-dispatched callback has finished dereferencing the pointer. In-flight callbacks call `takeUnretainedValue()` (`:138`, `:149`) before any `running`/action check, so a teardown concurrent with a callback is a potential use-after-free. Low probability in the current single-coordinator lifecycle, but real.
2. **`start()`/`stop()` interleaving (theoretical).** `DisplayMonitoringService.stop()` performs callback/observer removal outside the lock (`:111-127`) after capturing state. A concurrent `start()` could register a new callback with the same function/userInfo pointer and have it removed by the old `stop()`. Callers are main-actor only today (`AppCoordinator.swift:112-133`), so this is latent, not active.
3. **`onDisplaysChanged` delivery vs. configuration refresh.** A monitoring delivery can land while an apply is in flight and temporarily overwrite `AppState.displays` with pre-change data; `AppState.applyTarget` re-reads after the await (`AppState.swift:298`), so the final state is correct. No data race (all on main actor).
4. **`nextHotKeyID` (`:86`)** is mutated outside `lock`, but `update(shortcuts:)` is documented and used on the main thread only; `&+=` wraparound after 2³² registrations is negligible.

---

## 5. What's solid

- The §7 workflow is implemented literally in `apply()` (`DisplayConfigurationService.swift:96-143`): fresh hardware read, support validation, snapshot, primary identification, layout math, geometry validation, then a single CG transaction with per-call error checks, bounded re-read verification, and a single guarded rollback.
- Both origins are set in **one** transaction with the **same** config ref (`:218,220-230`), and permanent/session-only flags are correct (`:232`).
- Concurrent transactions are genuinely prevented at two layers with correct locking (`:334-340`; `AppState.swift:268-273`).
- Discovery re-reads hardware on every call and never caches display IDs; names are main-thread-safe with a lock-protected cache (`DisplayDiscoveryService.swift:15-16,121-140`).
- Unsupported configurations always produce specific user-facing errors rather than silent no-ops (`DisplayConfigurationError.swift:26-37`).
- Mirroring, resolution, scaling, refresh rate, rotation, primary designation and window placement are strictly read-only across the codebase; only origins are written.
- Lifecycle observers/callbacks are registered once and removed symmetrically in `stop()` and `deinit`, with 0.3 s debouncing and no continuous polling (`DisplayMonitoringService.swift`).
- Carbon hot keys are permission-minimal, locally duplicate-checked before registration, rolled back on partial failure, and have correct default bindings (`GlobalHotkeyService.swift`, `DisplayPreferences.swift:14-25`).
- Preferences are injectable, Codable, corrupt-tolerant, and tests use isolated suites; diagnostics are memory-only and pasteboard-explicit; launch-at-login maps errors and treats already-registered/unregistered as success.
- Good test coverage of the transaction failure matrix (`DisplayConfigurationServiceTests.swift:74-129,198-260,282-323`) and the pure helpers.
