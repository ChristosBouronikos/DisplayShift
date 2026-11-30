# DisplayShift — adversarial Engine/Services bug hunt

**Date:** 2026-11-30
**Method:** Static code-path tracing only. No git, xcodegen, xcodebuild, test execution, or source edits. The only file created is this report.
**Scope:** Read in full: `Engine/*.swift`, `Services/*.swift`, `Models/DisplayPreferences.swift`, `Models/DisplaySnapshot.swift`, `Models/DisplayGeometry.swift`, and `Models/DisplayConfigurationError.swift`. Also traced `App/AppState.swift`, `App/AppCoordinator.swift`, the related model definitions and tests, and the installed CoreGraphics/Carbon SDK contracts.

The findings below are code-path proofs, not claims that a hardware crash was observed. In particular, the mocked transaction tests do not model CoreGraphics' ownership rules or failed callback-removal calls.

## 1. Findings table

| ID | Severity | File:line | Concrete failure scenario | Proposed minimal fix |
|---|---|---|---|---|
| F1 | **BLOCKER** | `App/AppState.swift:318-336`, `App/AppState.swift:273-285`, `App/AppState.swift:362-375` | After any real arrangement change, Undo compares the saved **pre-change** origins with the expected **post-change** live origins. They differ, so the UI clears the snapshot and reports `.snapshotStale` without calling restore. Thus Undo cannot reverse a successful move. The passing Undo test uses a fake applier that never changes the provider's origins. | Remove the saved-origin-versus-live-origin equality check from `snapshotMatchesCurrentDisplays`; validate identity/size/mirroring there and let the restorer validate the snapshot. If detecting later user rearrangement is required, track a separate post-change expected snapshot instead of comparing against the undo target. |
| F2 | **BLOCKER** | `Services/DisplayConfigurationService.swift:240-243`, `Services/DisplayConfigurationService.swift:329-336` | macOS rejects `CGCompleteDisplayConfiguration` (for example, while another app is full-screen). The SDK says the configuration ref is invalid as soon as complete returns, but both error paths pass that ref to `CGCancelDisplayConfiguration`. This is use of an invalid C API ref and can crash or invoke undefined behavior. The same mistake occurs when rollback completion fails. | Do **not** cancel after a complete attempt. On a complete error, clear the stored ref, log, and throw; on rollback complete error, clear and log. Keep cancellation for failures before complete, where the transaction is still open. Update the mocked test that currently expects cancellation after complete failure. |
| F3 | **BLOCKER** | `Services/DisplayMonitoringService.swift:153-159`, `Services/GlobalHotkeyService.swift:152-160` | Callback removal fails, but both services discard the registration state and release the retained `CallbackContext` anyway. If the callback remains registered, the next display reconfiguration or hot-key event dereferences freed `userInfo`. Repeated `stop()` cannot retry monitoring cleanup because `running` is already false. | Check the removal status. Release the context only after successful removal; on failure, retain the ref/pointer and registration state for retry and log the error. Let monitoring cleanup attempt a registered callback even when `running` is already false. |
| F4 | **MAJOR** | `Engine/GeometryValidator.swift:119-133`, `Services/DisplayConfigurationService.swift:162-167`, `App/AppState.swift:362-366` | An external monitor reconnects with a new runtime ID but the same persistent identifier and logical size. `validateSnapshot` returns true, but restore still looks it up by the old runtime ID and throws `.snapshotStale`. Even if the UI's origin check in F1 is removed, its ID-set equality check rejects the reconnect before restore, so the new fallback is unusable end to end. | Smallest safe fix: remove the persistent-identifier fallback so validation, AppState, and restore agree that changed runtime IDs are stale. If reconnect recovery is required, use one shared, role-aware, one-to-one identity resolver in all three layers and remap `snapshot.primaryID` to the live primary ID. |
| F5 | **MAJOR** | `Engine/GeometryValidator.swift:119-123`, `Services/DisplayConfigurationService.swift:165-166`, `App/AppState.swift:364-369` | A different monitor is connected and macOS reuses the disconnected monitor's runtime ID. Because the ID is present, validation returns true without checking the persistent identifier, role, or size; restore and the UI gate can then treat the replacement as the original and move it using the old snapshot. | Even when runtime IDs match, require matching role and logical size and, when both values exist, matching persistent identifiers. Reject ambiguous matches; do not let two captured displays resolve to the same live display. |
| F6 | **MAJOR** | `App/AppState.swift:211-229`, `Engine/ArrangementDetector.swift:94-109`, `Models/DisplayPreferences.swift:209-220` | A custom side-by-side layout has a slight horizontal overlap of at most 1 pt and a non-preset vertical offset. Orientation inference calls it horizontal, but the strict edge tests produce no `externalSide`. Swap falls back to the preference instead of the actual side. With the external actually left and the horizontal preference set to right, Swap targets left again and does not reverse the layout. | Once orientation is known, derive the side on that axis from frame midpoints (or use tolerance-aware edge comparisons). For horizontal layouts compare `midX`; for vertical layouts compare `midY`; leave the side nil for ambiguous orientation. |
| F7 | **MINOR** | `Models/DisplayPreferences.swift:76-86`, `Models/DisplayPreferences.swift:223-236`, `App/AppState.swift:249-270` | A decodable but semantically invalid/older preferences payload stores a vertical preset in `preferredHorizontal` or `lastUsedHorizontal`. Decode accepts it, `horizontalPreset(for:)` returns it unchanged, and **Apply Horizontal** applies a vertical arrangement. The vertical fields have the symmetric problem. | Normalize decoded preset fields against their required orientation, falling back to the factory default for invalid values. Apply the same validation to last-used presets. |

## 2. Trace 1 — Undo and persistent-identifier fallback versus restore

### F1: a real successful apply invalidates its own Undo snapshot

1. `applyTarget` captures `before` immediately before awaiting the applier (`App/AppState.swift:318-330`).
2. The real `DisplayConfigurationService` changes both origins and verifies them before returning (`Services/DisplayConfigurationService.swift:142-150`, `Services/DisplayConfigurationService.swift:249-259`).
3. AppState then publishes that **pre-change** snapshot as `lastSnapshot` (`App/AppState.swift:331-333`) and refreshes the post-change displays (`App/AppState.swift:336`).
4. Undo refreshes the live post-change displays (`App/AppState.swift:277`) and calls `snapshotMatchesCurrentDisplays` (`App/AppState.swift:282`).
5. That helper requires each saved origin to equal the current origin within 1 pt (`App/AppState.swift:367-375`). For a successful move, this is exactly the difference Undo is supposed to restore, so the helper returns false.
6. Undo clears `lastSnapshot` and reports `.snapshotStale` (`App/AppState.swift:283-285`); `restorer.restore` at `App/AppState.swift:289` is never called.

Concrete example: external starts left at `(-2560,-242)` and the user applies external-right, moving it to `(1470,-242)`. Undo saves the left origin but compares it with the live right origin; the X difference is 4030 pt, so Undo rejects itself. `Tests/UndoAndRememberTests.swift:224-246` passes because its `FakeApplier` only records calls (`Tests/UndoAndRememberTests.swift:43-51`) and never mutates the mock provider's origins.

### Validator admits a changed runtime ID

1. `GeometryValidator.validateSnapshot` first requires equal display counts, a nonempty current list, and no mirroring (`Engine/GeometryValidator.swift:113-117`).
2. It builds the set of current runtime IDs (`Engine/GeometryValidator.swift:119`).
3. For each captured display, an ID match returns true immediately (`Engine/GeometryValidator.swift:120-123`).
4. Only when the old ID is absent does it compare `persistentIdentifier` and exact `logicalSize` (`Engine/GeometryValidator.swift:124-133`).

Example: captured IDs are `{1, 2}`; current IDs are `{1, 42}`; current display 42 has the captured external monitor's persistent identifier and logical size. The built-in matches at step 3 and the external matches at step 4, so validation returns **true**.

### Restore rejects the same snapshot

1. `restore` obtains fresh displays and checks connection readiness (`Services/DisplayConfigurationService.swift:158-160`).
2. The validator succeeds (`Services/DisplayConfigurationService.swift:162`).
3. Restore then requires live displays whose **runtime IDs** equal the captured built-in and external IDs (`Services/DisplayConfigurationService.swift:163-166`).
4. No live display has ID 2 in the example, so the guard fails and `restore` throws `.snapshotStale` (`Services/DisplayConfigurationService.swift:167`) before beginning a transaction.

This is a direct validator/restore contract violation.

### The normal UI path rejects even earlier

`AppState.undoLastChange` calls `snapshotMatchesCurrentDisplays` before invoking the restorer (`App/AppState.swift:277-289`). After F1 is fixed, that helper still compares the live and saved runtime-ID sets for exact equality (`App/AppState.swift:362-366`). `{1,42}` does not equal `{1,2}`, so it clears the snapshot and reports stale (`App/AppState.swift:282-285`). The persistent-identifier fallback therefore does not enable Undo after reconnect in the shipped app. Today, F1 usually rejects a real Undo even before this ID comparison.

### ID-reuse hazard remains in the other direction

The early return at `Engine/GeometryValidator.swift:121-123` means a **reused** runtime ID is accepted without any stable-identity check. If old external display ID 2 had persistent identifier A and a replacement monitor receives ID 2 with persistent identifier B, validation returns true solely because 2 is present. Restore's role-only lookup also accepts it (`Services/DisplayConfigurationService.swift:165-166`), and AppState's ID/size/origin checks can accept it when the replacement has the same geometry (`App/AppState.swift:367-375`).

The fallback is also not role-aware or one-to-one: `Engine/GeometryValidator.swift:130-133` only compares persistent identifier and size. Two captured entries could both find the same current entry. A correct resolver must match role, require a unique live match, and verify size even on the runtime-ID path.

### Primary-ID consequence of aligning restore

Simply changing the live display lookup is insufficient when the primary display's runtime ID also changed. `restore` passes the captured `snapshot.primaryID` into commit (`Services/DisplayConfigurationService.swift:176`), and verification requires that exact ID to still be primary (`Services/DisplayConfigurationService.swift:280-283`). A persistent-identity resolver must remap the captured primary to the corresponding live ID as well.

**Decision:** F4 is a real end-to-end inconsistency. Removing the fallback is the smallest safe fix. Supporting reconnect recovery requires the shared resolver described above; a restore-only lookup change would still be blocked by AppState and could misidentify reused IDs.

## 3. Trace 2 — Swap `externalSide`

### How orientation is decided

`ArrangementDetector.inferOrientation` computes horizontal and vertical overlap (`Engine/ArrangementDetector.swift:90-97`). An overlap greater than the 1 pt tolerance counts as overlap (`Engine/ArrangementDetector.swift:99-100`):

- no substantial X overlap + substantial Y overlap → `.horizontal` (`Engine/ArrangementDetector.swift:102-104`);
- substantial X overlap + no substantial Y overlap → `.vertical` (`Engine/ArrangementDetector.swift:105-106`);
- both or neither → `nil` (`Engine/ArrangementDetector.swift:107-108`).

### How side is decided

For a custom arrangement, AppState tries four strict edge comparisons in this order (`App/AppState.swift:211-223`):

1. `external.maxX <= builtIn.minX` → left;
2. `external.minX >= builtIn.maxX` → right;
3. `external.minY >= builtIn.maxY` → above;
4. `external.maxY <= builtIn.minY` → below.

`swapTarget` reverses the reported side, but only if its orientation agrees with the inferred orientation (`Models/DisplayPreferences.swift:209-215`). If no side was reported, it reverses the preferred/last-used preset for the inferred orientation (`Models/DisplayPreferences.swift:217-220`).

### Boundary and ambiguity results

- **Exact shared edge:** the relevant `<=` or `>=` comparison succeeds. A custom external-left layout reports `.left`; a custom external-right layout reports `.right`. This is correct.
- **Diagonal layout:** a side may be assigned by the X tests, but orientation is `nil`; `swapTarget` returns nil at `Models/DisplayPreferences.swift:209`. No incorrect swap occurs.
- **Side contradicting orientation:** the guard at `Models/DisplayPreferences.swift:213` returns nil. With ordinary finite frames, AppState's left/right tests imply no X overlap and its above/below tests imply no Y overlap, so the contradiction is not normally produced, but the policy guard is correct.
- **Within the orientation tolerance:** orientation permits up to 1 pt of overlap on the non-shared axis, while side detection requires zero overlap. This mismatch produces no side.

### Concrete F6 scenario

- Built-in: origin `(0,0)`, size `1470×956`, frame X `[0,1470]`.
- External: origin `(-2559,200)`, size `2560×1440`, frame X `[-2559,1]`, Y `[200,1640]`.
- X overlap is exactly `1` pt; Y overlap is `756`. Because inference requires overlap **greater than** 1 pt, orientation is `.horizontal`.
- The 200 pt vertical offset prevents this from matching any top/center/bottom preset, so the arrangement is `.custom`.
- Neither strict X edge comparison succeeds, and neither Y comparison succeeds. `externalSide` remains nil.
- If `preferredHorizontal == .horizontalExternalRight`, the fallback returns `.horizontalExternalLeft` (`Models/DisplayPreferences.swift:217-220`). The external display was left and remains left; Swap has not reversed its side.

The symmetric failure occurs for a slight right overlap or a slight vertical overlap in a custom stacked layout. Midpoint comparison on the already-inferred axis avoids the tolerance mismatch without changing diagonal-layout behavior.

## 4. Trace 3 — configuration cancellation, rollback, and verification

### Configuration-ref ownership

The installed SDK contract for `CGCompleteDisplayConfiguration` states that the configuration is no longer valid on return (`CGDisplayConfiguration.h:150-152`). That applies to both success and failure. `CGCancelDisplayConfiguration` is for an open transaction and itself consumes the ref (`CGDisplayConfiguration.h:143-148`).

### Main transaction paths

| Path | Code | Result |
|---|---|---|
| Begin fails | `Services/DisplayConfigurationService.swift:220-224` | No transaction exists; no cancel is correct. |
| Configure fails before complete | `Services/DisplayConfigurationService.swift:227-235` | The transaction is still open; cancel is valid. |
| Complete succeeds | `Services/DisplayConfigurationService.swift:239-247` | The ref is consumed; clearing it without cancel is correct. |
| Complete fails | `Services/DisplayConfigurationService.swift:240-245` | The ref is already invalid, but `cancel(configuration, ...)` is called. **F2.** |
| Verification fails after successful complete | `Services/DisplayConfigurationService.swift:249-255` | The completed ref was cleared; rollback starts a separate transaction. This ordering is otherwise correct. |
| Rollback configure fails | `Services/DisplayConfigurationService.swift:317-325` | The rollback transaction is still open; cancel is valid. |
| Rollback complete fails | `Services/DisplayConfigurationService.swift:329-337` | Rollback complete has consumed the ref, but the error branch cancels it. **F2 again.** |

The mocked test at `Tests/DisplayConfigurationServiceTests.swift:133-145` expects a cancel after complete failure. That expectation conflicts with the real SDK ownership contract and currently preserves the defect.

### Concurrency and ref lifetime

- `beginReconfiguration` performs its check-and-set under one lock (`Services/DisplayConfigurationService.swift:343-349`); there is no check-then-act race.
- `performTransaction` claims the flag before queueing and releases it with `defer` (`Services/DisplayConfigurationService.swift:187-203`).
- All transaction bodies run on the serial `workQueue` (`Services/DisplayConfigurationService.swift:193-201`), and only one transaction can own `activeConfiguration`.
- The queued closure captures `self`, so the service cannot disappear while its transaction body is running.
- Normal configure-failure and rollback paths do not double-cancel or double-release. The defect is specifically cancellation **after** complete.

### Verification

`verify` makes at most ten live reads (`Services/DisplayConfigurationService.swift:267`), sleeping only before attempts 1–9 (`Services/DisplayConfigurationService.swift:268-270`). Every target must be present and within 1 pt of the requested origin (`Services/DisplayConfigurationService.swift:272-279`), and the designated primary ID must still be primary (`Services/DisplayConfigurationService.swift:280-283`).

No successful apply or restore returns before this check passes (`Services/DisplayConfigurationService.swift:249-259`). Rollback is attempted exactly once after verification failure (`Services/DisplayConfigurationService.swift:251-253`, `Services/DisplayConfigurationService.swift:289-339`). Rollback logs completion without its own verification pass, but the original operation still throws `.verificationFailed`; it does not produce false user-facing success.

## 5. Trace 4 — retained callback contexts

### Global hot keys

Normal ownership flow:

1. `installEventHandlerIfNeeded` retains a new context with `passRetained` (`Services/GlobalHotkeyService.swift:128`).
2. Install failure releases it immediately (`Services/GlobalHotkeyService.swift:138-145`).
3. Install success stores both the handler and pointer (`Services/GlobalHotkeyService.swift:146-147`).
4. Partial hot-key registration failure unregisters all refs and removes the handler (`Services/GlobalHotkeyService.swift:101-109`).
5. The zero-shortcut path also removes the handler (`Services/GlobalHotkeyService.swift:78-82`).
6. Deinit unregisters hot keys and then removes the handler (`Services/GlobalHotkeyService.swift:58-61`).
7. A successful removal releases the context and nils the pointer (`Services/GlobalHotkeyService.swift:152-160`).

On ordinary repeated updates, the handler/context are reused rather than reallocated. On successful teardown, the retain/release count is balanced and there is no double-release.

**F3:** `RemoveEventHandler` returns `OSStatus`, but the result is ignored. The code nils `eventHandler` and releases `callbackPointer` regardless (`Services/GlobalHotkeyService.swift:153-159`). If removal failed and the handler remains installed, its stored `userData` is freed. The callback later executes `takeUnretainedValue()` on that pointer (`Services/GlobalHotkeyService.swift:196-200`).

### Display monitoring

Normal ownership flow:

1. `start` is idempotent while running (`Services/DisplayMonitoringService.swift:77-84`).
2. It retains a context before registration (`Services/DisplayMonitoringService.swift:86`).
3. Registration failure releases it (`Services/DisplayMonitoringService.swift:96-100`).
4. Registration success stores the registration flag and pointer (`Services/DisplayMonitoringService.swift:91-95`).
5. `stop` is idempotent while not running (`Services/DisplayMonitoringService.swift:134-139`), clears state under the lock, removes the callback, and releases the context (`Services/DisplayMonitoringService.swift:140-159`).
6. Deinit calls `stop` (`Services/DisplayMonitoringService.swift:71-73`).

Again, ordinary start/stop and registration-failure paths balance ownership.

**F3:** `CGDisplayRemoveReconfigurationCallback` returns `CGError`, but its result is ignored and the context is released unconditionally (`Services/DisplayMonitoringService.swift:153-159`). If removal failed, a later callback executes `takeUnretainedValue()` on freed storage (`Services/DisplayMonitoringService.swift:172-179`). Since `running` and `registered` were already cleared, a second `stop` returns at `Services/DisplayMonitoringService.swift:136-138` and cannot retry.

### Callback during teardown

The context holds the service weakly (`Services/DisplayMonitoringService.swift:58-63`, `Services/GlobalHotkeyService.swift:50-55`), and monitoring sets `running = false` before removal (`Services/DisplayMonitoringService.swift:140-149`). A monitoring callback that reaches `handleReconfiguration` after that point returns without scheduling work (`Services/DisplayMonitoringService.swift:182-187`). These are sound protections against dereferencing a freed service.

They do not make releasing a still-registered callback's raw context safe. The deterministic defect is the ignored removal failure: the system may still own the raw pointer after the service has freed it. Actual `start()`/`stop()` calls are serialized by the `@MainActor` coordinator (`App/AppCoordinator.swift:128-145`), so I did not count a concurrent start/stop interleaving as an active app bug.

## 6. Non-origin preservation scan

- The only display-configuration setter in `Services/` is `CGConfigureDisplayOrigin`, wrapped at `Services/DisplayConfigurationService.swift:78-80` and called at `Services/DisplayConfigurationService.swift:227-237` and `Services/DisplayConfigurationService.swift:317-327`.
- There are no calls to configure display mode, scaling, refresh rate, rotation, mirroring, or primary designation. Discovery only reads those properties (`Services/DisplayDiscoveryService.swift:101-131`).
- Mirrored layouts are rejected before a transaction (`Services/DisplayConfigurationService.swift:109-111`, `Services/DisplayConfigurationService.swift:158-160`). The SDK notes that setting an origin can remove a display from a mirror set, so the preservation guarantee depends on this preflight state remaining true until commit; no stable-state violation was found.
- Layout inputs are logical sizes from `CGDisplayBounds` (`Services/DisplayDiscoveryService.swift:101-104`), and the engine computes/normalizes origins in logical points (`Engine/DisplayLayoutEngine.swift:59-100`). Pixel dimensions are diagnostic only.
- The current primary is normalized to `(0,0)` (`Engine/DisplayLayoutEngine.swift:94-100`), and verification checks that it remains primary (`Services/DisplayConfigurationService.swift:280-283`).
- Main commit and rollback select `.permanently` versus `.forSession` directly from the caller's flag (`Services/DisplayConfigurationService.swift:239`, `Services/DisplayConfigurationService.swift:329`). The option mapping is correct.

## 7. Verified-correct summary

- Read every required Engine, Services, and named model file in full, plus the AppState/AppCoordinator call paths and related tests.
- Traced all four layout formulas, alignment offsets, primary normalization, rounding, finite/positive-size checks, and Int32 range checks; no arithmetic defect found.
- Traced preset detection and custom orientation inference. Exact-edge side precedence, diagonal ambiguity, and side/orientation contradiction handling are sound; F6 is the specific tolerance-band mismatch.
- Traced transaction state claiming, serial execution, normal begin/configure/complete/cancel ordering, bounded verification, and one-shot rollback. The concurrency guard and success verification are sound; F2 is the complete-failure ownership defect.
- Traced callback allocation, install/register failure rollback, repeated updates/starts/stops, zero-shortcut cleanup, deinit, and normal release symmetry. No ordinary double-release or leak found; F3 is the unchecked-removal use-after-free path.
- Scanned all CoreGraphics calls in the app for non-origin mutation. No mode/scaling/refresh/rotation/mirroring/primary setter is used; logical-coordinate math and permanent/session option selection are correct.
- Reviewed the remaining services and preference storage. No additional serious logic defect found beyond the semantically invalid persisted-preset issue in F7.
- Existing mocked tests miss F1 because the fake applier never changes live origins, miss F2 because they expect cancellation after complete failure, do not exercise changed-ID validator-to-restore integration or failed callback removal, and test Swap policy inputs rather than AppState's frame-to-side derivation.
