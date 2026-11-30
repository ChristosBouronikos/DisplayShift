// DisplayShift — instant display arrangement for macOS.
// Copyright (C) 2026 Christos Bouronikos
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.

import XCTest
import CoreGraphics
@testable import DisplayShift

/// Closes the partial-coverage gaps from `Docs/reviews/test-coverage-audit.md`
/// for spec items #17 (remember-last-used recording) and #21 (undo stack
/// semantics), driving the real `AppState` state machine with injected
/// doubles — no UI, no hardware, no real CoreGraphics calls.
///
/// Semantics encoded here (read from `App/AppState.swift`):
/// - The undo "stack" is a *single slot*: `lastSnapshot` holds the pre-change
///   layout of the most recent successful apply and is overwritten, never
///   stacked.
/// - A successful undo consumes the slot; a failed restore keeps it for a
///   retry; a stale snapshot is cleared with an error instead of being
///   restored.
@MainActor
final class UndoStackSemanticsTests: XCTestCase {

    // MARK: - Test doubles (this file only; TestDoubles.swift is untouched)

    /// `ArrangementApplying` double that records what it was asked to apply.
    private final class RecordingArrangementApplier: ArrangementApplying {
        private(set) var appliedPresets: [ArrangementPreset] = []
        private(set) var appliedAlignments: [AlignmentMode] = []
        private(set) var appliedPermanent: [Bool] = []
        var errorToThrow: Error?

        func apply(preset: ArrangementPreset, alignment: AlignmentMode, permanent: Bool) async throws {
            appliedPresets.append(preset)
            appliedAlignments.append(alignment)
            appliedPermanent.append(permanent)
            if let errorToThrow {
                throw errorToThrow
            }
        }
    }

    /// `ArrangementRestoring` double that records every restore request.
    private final class RecordingArrangementRestorer: ArrangementRestoring {
        private(set) var restoredSnapshots: [DisplaySnapshot] = []
        private(set) var restoredPermanent: [Bool] = []
        var errorToThrow: Error?

        func restore(snapshot: DisplaySnapshot, permanent: Bool) async throws {
            restoredSnapshots.append(snapshot)
            restoredPermanent.append(permanent)
            if let errorToThrow {
                throw errorToThrow
            }
        }
    }

    private final class StubLoginItemManager: LoginItemManaging {
        private(set) var isEnabled = false

        func setEnabled(_ enabled: Bool) throws {
            isEnabled = enabled
        }
    }

    private final class StubDiagnosticsProvider: DiagnosticsProviding {
        func reportText() -> String { "" }
        func copyToPasteboard() {}
    }

    /// Returns the first layout for the first `firstCount` reads, then every
    /// layout after that, so a test can observe the pre-change snapshot
    /// without reaching into `AppState` internals.
    private final class SequencedDisplayProvider: DisplayProviding {
        private var layouts: [[DisplayInfo]]
        private var index = 0

        init(layouts: [[DisplayInfo]]) {
            self.layouts = layouts
        }

        func currentDisplays() -> [DisplayInfo] {
            defer { index += 1 }
            return layouts[min(index, layouts.count - 1)]
        }
    }

    // MARK: - Fixtures

    private func makeReadyPair(externalY: CGFloat = 0, externalID: CGDirectDisplayID = 2) -> [DisplayInfo] {
        [
            TestDisplays.make(
                id: 1, size: CGSize(width: 1470, height: 956),
                origin: .zero, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(
                id: externalID, size: CGSize(width: 1920, height: 1080),
                origin: CGPoint(x: 1470, y: externalY), isBuiltIn: false)
        ]
    }

    @MainActor
    private func makeAppState(
        provider: DisplayProviding,
        applier: ArrangementApplying,
        restorer: ArrangementRestoring,
        prefs: PreferencesStoring
    ) -> AppState {
        AppState(
            discovery: provider,
            applier: applier,
            restorer: restorer,
            prefs: prefs,
            loginItem: StubLoginItemManager(),
            diagnostics: StubDiagnosticsProvider())
    }

    // MARK: - Spec #21: snapshot-before-change ordering

    func testSnapshotCapturedBeforeChangeIsTheOneRestored() async throws {
        let layoutA = makeReadyPair(externalY: 0)
        let layoutB = makeReadyPair(externalY: 400)
        let provider = SequencedDisplayProvider(
            layouts: [layoutA, layoutA, layoutB, layoutB, layoutB, layoutB])
        let applier = RecordingArrangementApplier()
        let restorer = RecordingArrangementRestorer()
        let appState = makeAppState(
            provider: provider, applier: applier, restorer: restorer,
            prefs: InMemoryPreferencesStore())

        await appState.apply(preset: .horizontalExternalRight)

        // The live state moved on to layout B…
        XCTAssertEqual(appState.displays.map(\.origin), layoutB.map(\.origin))
        // …but the undoable snapshot is the PRE-change layout A.
        let snapshot = try XCTUnwrap(appState.lastSnapshot)
        XCTAssertEqual(snapshot.displays.map(\.origin), layoutA.map(\.origin))
        XCTAssertTrue(appState.canUndo)

        await appState.undoLastChange()

        XCTAssertEqual(restorer.restoredSnapshots.count, 1)
        let restored = try XCTUnwrap(restorer.restoredSnapshots.first)
        XCTAssertEqual(
            restored.displays.map(\.origin), layoutA.map(\.origin),
            "undo must hand the restorer the pre-change layout, not the post-change one")
        XCTAssertEqual(
            restorer.restoredPermanent, [appState.preferences.permanentConfiguration],
            "undo must forward the permanent-configuration preference")
    }

    // MARK: - Spec #21: single most-recent snapshot semantics

    func testSuccessfulUndoConsumesTheSingleUndoEntry() async throws {
        let provider = MockDisplayProvider(displays: makeReadyPair())
        let applier = RecordingArrangementApplier()
        let restorer = RecordingArrangementRestorer()
        let appState = makeAppState(
            provider: provider, applier: applier, restorer: restorer,
            prefs: InMemoryPreferencesStore())

        await appState.apply(preset: .horizontalExternalRight)
        XCTAssertTrue(appState.canUndo)

        await appState.undoLastChange()

        XCTAssertEqual(restorer.restoredSnapshots.count, 1)
        XCTAssertEqual(restorer.restoredPermanent, [true])
        XCTAssertNil(appState.lastSnapshot, "a successful undo must consume the snapshot")
        XCTAssertFalse(appState.canUndo)
        XCTAssertNil(appState.lastError)

        // A second undo must not fabricate a second restore.
        await appState.undoLastChange()
        XCTAssertEqual(
            restorer.restoredSnapshots.count, 1,
            "the second undo must not restore anything")
        XCTAssertEqual(
            appState.lastError, DisplayConfigurationError.noUndoAvailable.errorDescription,
            "the second undo must report that nothing is left to undo")
    }

    func testRepeatedAppliesOverwriteTheSingleUndoEntry() async throws {
        let layoutA = makeReadyPair(externalY: 0)
        let layoutB = makeReadyPair(externalY: 400)
        let layoutC = makeReadyPair(externalY: 800)
        let provider = SequencedDisplayProvider(
            layouts: [layoutA, layoutA, layoutB, layoutB, layoutC, layoutC, layoutC, layoutC])
        let applier = RecordingArrangementApplier()
        let restorer = RecordingArrangementRestorer()
        let appState = makeAppState(
            provider: provider, applier: applier, restorer: restorer,
            prefs: InMemoryPreferencesStore())

        await appState.apply(preset: .horizontalExternalRight)   // snapshot = A
        await appState.apply(preset: .verticalExternalAbove)     // snapshot = B (overwrites A)

        let snapshot = try XCTUnwrap(appState.lastSnapshot)
        XCTAssertEqual(
            snapshot.displays.map(\.origin), layoutB.map(\.origin),
            "the undo slot must hold the most recent pre-change state, not the first one")

        await appState.undoLastChange()

        XCTAssertEqual(restorer.restoredSnapshots.count, 1)
        XCTAssertEqual(
            restorer.restoredSnapshots.first?.displays.map(\.origin), layoutB.map(\.origin),
            "undo must restore the state from before the latest apply")

        await appState.undoLastChange()
        XCTAssertEqual(
            restorer.restoredSnapshots.count, 1,
            "with a single undo slot, the second undo has nothing left")
        XCTAssertEqual(appState.lastError, DisplayConfigurationError.noUndoAvailable.errorDescription)
    }

    func testUndoWithoutSnapshotReportsNoUndoAvailable() async throws {
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: RecordingArrangementApplier(),
            restorer: RecordingArrangementRestorer(),
            prefs: InMemoryPreferencesStore())

        await appState.undoLastChange()

        XCTAssertEqual(appState.lastError, DisplayConfigurationError.noUndoAvailable.errorDescription)
        XCTAssertNil(appState.lastSnapshot)
        XCTAssertFalse(appState.canUndo)
    }

    // MARK: - Spec #21 / #22: stale snapshots

    func testStaleSnapshotIsRejectedClearedAndNotRestored() async throws {
        let provider = MockDisplayProvider(displays: makeReadyPair())
        let restorer = RecordingArrangementRestorer()
        let appState = makeAppState(
            provider: provider,
            applier: RecordingArrangementApplier(),
            restorer: restorer,
            prefs: InMemoryPreferencesStore())

        await appState.apply(preset: .horizontalExternalRight)
        XCTAssertTrue(appState.canUndo)

        // The external display vanishes and a different one appears: the
        // captured snapshot no longer matches the connected displays.
        provider.displays = makeReadyPair(externalID: 3)

        await appState.undoLastChange()

        XCTAssertEqual(
            restorer.restoredSnapshots.count, 0,
            "a stale snapshot must never reach the restorer")
        XCTAssertNil(appState.lastSnapshot, "the stale snapshot must be discarded")
        XCTAssertFalse(appState.canUndo)
        XCTAssertEqual(appState.lastError, DisplayConfigurationError.snapshotStale.errorDescription)
    }

    // MARK: - Spec #21: failed restore keeps the slot for a retry

    func testFailedRestoreKeepsTheSnapshotForRetry() async throws {
        let provider = MockDisplayProvider(displays: makeReadyPair())
        let restorer = RecordingArrangementRestorer()
        let appState = makeAppState(
            provider: provider,
            applier: RecordingArrangementApplier(),
            restorer: restorer,
            prefs: InMemoryPreferencesStore())

        await appState.apply(preset: .horizontalExternalRight)
        restorer.errorToThrow = DisplayConfigurationError.beginFailed

        await appState.undoLastChange()

        XCTAssertEqual(restorer.restoredSnapshots.count, 1)
        XCTAssertEqual(appState.lastError, DisplayConfigurationError.beginFailed.errorDescription)
        XCTAssertNotNil(
            appState.lastSnapshot,
            "a failed restore must keep the snapshot so the user can retry")
        XCTAssertTrue(appState.canUndo)

        restorer.errorToThrow = nil
        await appState.undoLastChange()

        XCTAssertEqual(restorer.restoredSnapshots.count, 2)
        XCTAssertNil(appState.lastSnapshot)
        XCTAssertNil(appState.lastError)
    }

    func testUndoForwardsPermanentConfigurationPreference() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.permanentConfiguration = false
        let restorer = RecordingArrangementRestorer()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: RecordingArrangementApplier(),
            restorer: restorer,
            prefs: prefs)

        await appState.apply(preset: .horizontalExternalRight)
        await appState.undoLastChange()

        XCTAssertEqual(
            restorer.restoredPermanent, [false],
            "undo must forward preferences.permanentConfiguration to the restorer")
    }
}

/// Spec item #17: remember-last-used *recording* (the audit found only its
/// consumption and persistence covered). `AppState.recordLastUsed` is
/// private, so these tests drive it through the public commands with an
/// in-memory preference store and a recording applier.
/// RememberLastUsedTests drives AppState's public commands on the main actor.
@MainActor
final class RememberLastUsedTests: XCTestCase {

    private final class RecordingArrangementApplier: ArrangementApplying {
        private(set) var appliedPresets: [ArrangementPreset] = []
        var errorToThrow: Error?

        func apply(preset: ArrangementPreset, alignment: AlignmentMode, permanent: Bool) async throws {
            appliedPresets.append(preset)
            if let errorToThrow {
                throw errorToThrow
            }
        }
    }

    private final class StubLoginItemManager: LoginItemManaging {
        private(set) var isEnabled = false

        func setEnabled(_ enabled: Bool) throws {
            isEnabled = enabled
        }
    }

    private final class StubDiagnosticsProvider: DiagnosticsProviding {
        func reportText() -> String { "" }
        func copyToPasteboard() {}
    }

    private func makeReadyPair() -> [DisplayInfo] {
        [
            TestDisplays.make(
                id: 1, size: CGSize(width: 1470, height: 956),
                origin: .zero, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(
                id: 2, size: CGSize(width: 1920, height: 1080),
                origin: CGPoint(x: 1470, y: 0), isBuiltIn: false)
        ]
    }

    @MainActor
    private func makeAppState(
        provider: DisplayProviding,
        applier: ArrangementApplying,
        prefs: PreferencesStoring
    ) -> AppState {
        AppState(
            discovery: provider,
            applier: applier,
            restorer: RecordingArrangementRestorer(),
            prefs: prefs,
            loginItem: StubLoginItemManager(),
            diagnostics: StubDiagnosticsProvider())
    }

    private final class RecordingArrangementRestorer: ArrangementRestoring {
        func restore(snapshot: DisplaySnapshot, permanent: Bool) async throws {}
    }

    // MARK: - Recording

    func testApplyHorizontalRecordsLastUsedHorizontalWhenRemembering() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = true
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: applier,
            prefs: prefs)

        await appState.apply(preset: .horizontalExternalRight)

        XCTAssertEqual(
            prefs.preferences.lastUsedHorizontal, .horizontalExternalRight,
            "a successful horizontal apply must record lastUsedHorizontal")
        XCTAssertNil(
            prefs.preferences.lastUsedVertical,
            "a horizontal apply must not touch lastUsedVertical")
        XCTAssertEqual(
            appState.preferences.lastUsedHorizontal, .horizontalExternalRight,
            "the published preference mirror must see the recording")
    }

    func testApplyVerticalRecordsLastUsedVerticalWhenRemembering() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = true
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: applier,
            prefs: prefs)

        await appState.apply(preset: .verticalExternalBelow)

        XCTAssertEqual(
            prefs.preferences.lastUsedVertical, .verticalExternalBelow,
            "a successful vertical apply must record lastUsedVertical")
        XCTAssertNil(
            prefs.preferences.lastUsedHorizontal,
            "a vertical apply must not touch lastUsedHorizontal")
    }

    func testApplyWithRememberingDisabledLeavesLastUsedNil() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = false
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: applier,
            prefs: prefs)

        await appState.apply(preset: .horizontalExternalRight)
        await appState.apply(preset: .verticalExternalAbove)

        XCTAssertNil(prefs.preferences.lastUsedHorizontal)
        XCTAssertNil(prefs.preferences.lastUsedVertical)
    }

    func testApplyWhenRememberingDisabledLeavesPreviouslyRecordedValuesUntouched() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = true
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: applier,
            prefs: prefs)

        // Record one horizontal preset…
        await appState.apply(preset: .horizontalExternalRight)
        XCTAssertEqual(prefs.preferences.lastUsedHorizontal, .horizontalExternalRight)

        // …then disable remembering and apply a vertical preset.
        appState.setRememberLastUsed(false)
        await appState.apply(preset: .verticalExternalAbove)

        XCTAssertEqual(
            prefs.preferences.lastUsedHorizontal, .horizontalExternalRight,
            "applying with remembering disabled must not overwrite a recorded value")
        XCTAssertNil(
            prefs.preferences.lastUsedVertical,
            "applying with remembering disabled must not record anything new")
    }

    func testFailedApplyRecordsNothing() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = true
        let applier = RecordingArrangementApplier()
        applier.errorToThrow = DisplayConfigurationError.beginFailed
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: applier,
            prefs: prefs)

        await appState.apply(preset: .horizontalExternalRight)
        await appState.apply(preset: .verticalExternalBelow)

        XCTAssertNil(prefs.preferences.lastUsedHorizontal, "a failed apply must not record")
        XCTAssertNil(prefs.preferences.lastUsedVertical, "a failed apply must not record")
        XCTAssertEqual(appState.lastError, DisplayConfigurationError.beginFailed.errorDescription)
    }

    // MARK: - Consumption: commands use the remembered preset

    func testHorizontalCommandAppliesRememberedPresetInsteadOfPreferred() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = true
        prefs.preferences.lastUsedHorizontal = .horizontalExternalRight
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: applier,
            prefs: prefs)

        await appState.applyHorizontal()

        XCTAssertEqual(
            applier.appliedPresets, [.horizontalExternalRight],
            "applyHorizontal must use the remembered preset, not the preferred one")
    }

    func testHorizontalCommandAppliesPreferredPresetWhenNotRemembering() async throws {
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = false
        prefs.preferences.lastUsedHorizontal = .horizontalExternalRight
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: makeReadyPair()),
            applier: applier,
            prefs: prefs)

        await appState.applyHorizontal()

        XCTAssertEqual(
            applier.appliedPresets, [.horizontalExternalLeft],
            "with remembering disabled the preferred preset wins even though a last-used value exists")
    }

    /// Toggle from a detected horizontal preset targets the *remembered*
    /// vertical preset when remembering is on.
    func testToggleTargetsRememberedVerticalPresetWhenRemembering() async throws {
        let pair = try TestDisplays.pair(
            builtInSize: CGSize(width: 1470, height: 956),
            externalSize: CGSize(width: 1920, height: 1080),
            preset: .horizontalExternalRight,
            primary: .builtIn)
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = true
        prefs.preferences.lastUsedVertical = .verticalExternalBelow
        prefs.preferences.lastUsedHorizontal = .horizontalExternalRight
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: [pair.builtIn, pair.external]),
            applier: applier,
            prefs: prefs)

        await appState.toggleArrangement()

        XCTAssertEqual(
            applier.appliedPresets, [.verticalExternalBelow],
            "toggle must target the remembered vertical preset, not the preferred one")
    }

    func testToggleTargetsPreferredVerticalPresetWhenNotRemembering() async throws {
        let pair = try TestDisplays.pair(
            builtInSize: CGSize(width: 1470, height: 956),
            externalSize: CGSize(width: 1920, height: 1080),
            preset: .horizontalExternalRight,
            primary: .builtIn)
        let prefs = InMemoryPreferencesStore()
        prefs.preferences.rememberLastUsed = false
        prefs.preferences.lastUsedVertical = .verticalExternalBelow
        let applier = RecordingArrangementApplier()
        let appState = makeAppState(
            provider: MockDisplayProvider(displays: [pair.builtIn, pair.external]),
            applier: applier,
            prefs: prefs)

        await appState.toggleArrangement()

        XCTAssertEqual(
            applier.appliedPresets, [.verticalExternalAbove],
            "with remembering disabled the toggle must fall back to the preferred vertical preset")
    }
}
