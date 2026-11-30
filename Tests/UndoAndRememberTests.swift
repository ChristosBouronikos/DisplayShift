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

/// Spec §19 items #17 (remember-last-used behaviour) and #21 (undo
/// functionality) — the two partial-coverage gaps from
/// `Docs/reviews/test-coverage-audit.md`.
///
/// The preferred-vs-remembered decision rules are tested against the pure
/// `ArrangementPolicy`. The *recording* side (which preset was actually
/// used) and the *undo stack* (pre-change snapshot, single-shot restore,
/// staleness) are driven through the real `AppState` with protocol fakes —
/// no UI, no hardware, no Carbon.
///
/// Note on one deliberate interpretation: for Toggle from a `.custom`
/// arrangement whose orientation cannot be inferred, the implementation
/// assumes the current orientation is horizontal and therefore targets
/// the vertical preset (pinned by
/// `PreferencesTests.testToggleFromCustomWithoutOrientationDefaultsToHorizontal`).
/// The spec's literal wording ("otherwise apply the preferred horizontal
/// configuration") reads slightly differently; this is a documented,
/// tested implementation choice, not an accident.
final class UndoAndRememberTests: XCTestCase {

    // MARK: - Fakes

    /// `ArrangementApplying` double; records calls, can be told to fail.
    private final class FakeApplier: ArrangementApplying {
        private(set) var applied: [(preset: ArrangementPreset, alignment: AlignmentMode, permanent: Bool)] = []
        var error: Error?
        var snapshot: DisplaySnapshot!

        func apply(preset: ArrangementPreset, alignment: AlignmentMode, permanent: Bool) async throws -> DisplaySnapshot {
            if let error { throw error }
            applied.append((preset, alignment, permanent))
            return snapshot
        }

        func apply(layout: MultiDisplayLayout, permanent: Bool) async throws -> DisplaySnapshot {
            if let error { throw error }
            return layout.baseline
        }
    }

    /// `ArrangementRestoring` double; records every snapshot it is asked to
    /// restore, so tests can assert exactly how many undo restores happen.
    private final class FakeRestorer: ArrangementRestoring {
        private(set) var restored: [(snapshot: DisplaySnapshot, permanent: Bool)] = []

        func restore(snapshot: DisplaySnapshot, permanent: Bool) async throws {
            restored.append((snapshot, permanent))
        }
    }

    private final class FakeLoginItem: LoginItemManaging {
        var isEnabled = false
        func setEnabled(_ enabled: Bool) throws {}
    }

    private final class FakeDiagnostics: DiagnosticsProviding {
        func reportText() -> String { "" }
        func copyToPasteboard() {}
    }

    // MARK: - Fixtures

    private let builtInSize = CGSize(width: 1470, height: 956)
    private let externalSize = CGSize(width: 1921, height: 1081)

    /// An engine-exact built-in + external pair for a preset/primary.
    private func makePair(preset: ArrangementPreset, primary: PrimaryDisplay) throws -> [DisplayInfo] {
        let pair = try TestDisplays.pair(
            builtInSize: builtInSize,
            externalSize: externalSize,
            preset: preset,
            primary: primary)
        return [pair.builtIn, pair.external]
    }

    @MainActor
    private func makeState(
        displays: [DisplayInfo],
        prefs: DisplayPreferences = DisplayPreferences()
    ) -> (state: AppState, discovery: MockDisplayProvider, applier: FakeApplier, restorer: FakeRestorer, store: InMemoryPreferencesStore) {
        let discovery = MockDisplayProvider(displays: displays)
        let applier = FakeApplier()
        applier.snapshot = DisplaySnapshot(displays: displays, primaryID: displays.first(where: \.isPrimary)?.id ?? 0, capturedAt: Date())
        let restorer = FakeRestorer()
        let store = InMemoryPreferencesStore(preferences: prefs)
        let state = AppState(
            discovery: discovery,
            applier: applier,
            restorer: restorer,
            prefs: store,
            loginItem: FakeLoginItem(),
            diagnostics: FakeDiagnostics())
        return (state, discovery, applier, restorer, store)
    }

    // MARK: - Policy: preferred vs remembered (#17, pure)

    func testPreferredPresetUsedWhenRememberingDisabled() {
        var prefs = DisplayPreferences()
        prefs.preferredHorizontal = .horizontalExternalRight
        prefs.preferredVertical = .verticalExternalBelow
        prefs.rememberLastUsed = false
        // Stale last-used values must be ignored when remembering is off.
        prefs.lastUsedHorizontal = .horizontalExternalLeft
        prefs.lastUsedVertical = .verticalExternalAbove

        XCTAssertEqual(ArrangementPolicy.horizontalPreset(for: prefs), .horizontalExternalRight)
        XCTAssertEqual(ArrangementPolicy.verticalPreset(for: prefs), .verticalExternalBelow)
    }

    func testLastUsedPresetUsedWhenRememberingEnabled() {
        var prefs = DisplayPreferences()
        prefs.preferredHorizontal = .horizontalExternalLeft
        prefs.preferredVertical = .verticalExternalAbove
        prefs.rememberLastUsed = true
        prefs.lastUsedHorizontal = .horizontalExternalRight
        prefs.lastUsedVertical = .verticalExternalBelow

        XCTAssertEqual(ArrangementPolicy.horizontalPreset(for: prefs), .horizontalExternalRight)
        XCTAssertEqual(ArrangementPolicy.verticalPreset(for: prefs), .verticalExternalBelow)
    }

    func testRememberingWithoutHistoryFallsBackToPreferred() {
        var prefs = DisplayPreferences()
        prefs.rememberLastUsed = true
        prefs.lastUsedHorizontal = nil
        prefs.lastUsedVertical = nil

        XCTAssertEqual(ArrangementPolicy.horizontalPreset(for: prefs), prefs.preferredHorizontal)
        XCTAssertEqual(ArrangementPolicy.verticalPreset(for: prefs), prefs.preferredVertical)
    }

    /// Toggle must target the *remembered* preset for the destination
    /// orientation, not merely the preferred one.
    func testToggleTargetsRememberedPresetForDestinationOrientation() {
        var prefs = DisplayPreferences()
        prefs.rememberLastUsed = true
        prefs.lastUsedVertical = .verticalExternalBelow
        prefs.lastUsedHorizontal = .horizontalExternalRight

        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .horizontalExternalLeft, orientation: nil, prefs: prefs),
            .verticalExternalBelow)
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .verticalExternalAbove, orientation: nil, prefs: prefs),
            .horizontalExternalRight)
    }

    /// Swap from a custom arrangement without a reported external side
    /// reverses the *remembered* preset for the inferred orientation.
    func testSwapFromCustomWithoutSideReversesRememberedPreset() {
        var prefs = DisplayPreferences()
        prefs.preferredHorizontal = .horizontalExternalLeft
        prefs.rememberLastUsed = true
        prefs.lastUsedHorizontal = .horizontalExternalRight

        // Reversing the remembered right-hand placement lands on external-left;
        // reversing the *preferred* preset would have produced external-right.
        XCTAssertEqual(
            ArrangementPolicy.swapTarget(current: .custom, orientation: .horizontal, prefs: prefs),
            .horizontalExternalLeft)
    }

    // MARK: - Recording through the real AppState (#17)

    @MainActor
    func testSuccessfulApplyRecordsLastUsedPerOrientation() async throws {
        var prefs = DisplayPreferences()
        prefs.rememberLastUsed = true
        let displays = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        let (state, _, _, _, store) = await makeState(displays: displays, prefs: prefs)

        await state.apply(preset:.horizontalExternalRight)
        XCTAssertEqual(store.preferences.lastUsedHorizontal, .horizontalExternalRight, "a horizontal apply must update lastUsedHorizontal")
        XCTAssertNil(store.preferences.lastUsedVertical, "a horizontal apply must not touch lastUsedVertical")

        await state.apply(preset:.verticalExternalAbove)
        XCTAssertEqual(store.preferences.lastUsedVertical, .verticalExternalAbove, "a vertical apply must update lastUsedVertical")
        XCTAssertEqual(store.preferences.lastUsedHorizontal, .horizontalExternalRight, "the horizontal history must survive a vertical apply")
    }

    @MainActor
    func testApplyDoesNotRecordLastUsedWhenRememberingDisabled() async throws {
        let displays = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        let (state, _, _, _, store) = await makeState(displays: displays)

        await state.apply(preset:.verticalExternalBelow)
        XCTAssertNil(store.preferences.lastUsedHorizontal)
        XCTAssertNil(store.preferences.lastUsedVertical)
    }

    @MainActor
    func testEditorPresetApplyKeepsRememberLastUsedBehavior() async throws {
        let displays = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        for remember in [true, false] {
            var prefs = DisplayPreferences()
            prefs.rememberLastUsed = remember
            let (state, _, _, _, store) = makeState(displays: displays, prefs: prefs)
            var draft = MultiDisplayLayout(displays: displays)
            try draft.stage(preset: .verticalExternalBelow, alignment: .center)

            await state.apply(layout: draft)

            XCTAssertNil(state.lastError)
            XCTAssertNotNil(state.lastSnapshot)
            let expected: ArrangementPreset? = remember ? .verticalExternalBelow : nil
            XCTAssertEqual(store.preferences.lastUsedVertical, expected)
            XCTAssertEqual(state.preferences.lastUsedVertical, expected)
        }
    }

    @MainActor
    func testFailedApplyRecordsNothingAndPublishesNoUndoSnapshot() async throws {
        var prefs = DisplayPreferences()
        prefs.rememberLastUsed = true
        let displays = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        let (state, _, applier, restorer, store) = await makeState(displays: displays, prefs: prefs)
        applier.error = DisplayConfigurationError.completeFailed

        await state.apply(preset:.horizontalExternalRight)

        XCTAssertTrue(applier.applied.isEmpty, "the fake applier must have been attempted (and failed)")
        XCTAssertNil(store.preferences.lastUsedHorizontal, "a failed apply must not be recorded as used")
        XCTAssertNil(state.lastSnapshot, "a failed apply must not publish an undo snapshot")
        XCTAssertEqual(restorer.restored.count, 0)
        XCTAssertNotNil(state.lastError, "the failure must be surfaced to the user")
    }

    // MARK: - Undo stack through the real AppState (#21)

    @MainActor
    func testUndoAfterEditorRotationRestoresOriginalRotation() async throws {
        let displays = try makePair(preset: .horizontalExternalRight, primary: .builtIn)
        let (state, discovery, _, restorer, _) = makeState(displays: displays)
        var layout = MultiDisplayLayout(displays: displays)
        layout.rotate(displayID: displays[1].id)

        await state.apply(layout: layout)
        discovery.displays = layout.displays
        await state.undoLastChange()

        XCTAssertNil(state.lastError)
        XCTAssertNil(state.lastSnapshot)
        XCTAssertEqual(restorer.restored.first?.snapshot.displays, displays)
    }

    @MainActor
    func testUndoUsesSnapshotCapturedInsideConfigurationTransaction() async throws {
        let earlier = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        let transactionDisplays = try makePair(preset: .horizontalExternalRight, primary: .builtIn)
        let discovery = TransactionDisplayProvider(earlier: earlier, transactionDisplays: transactionDisplays)
        let service = DisplayConfigurationService(discovery: discovery)
        service.beginConfig = { .success }
        service.configureOrigin = { _, _, _, _ in .success }
        service.completeConfig = { _, _ in .success }
        let restorer = FakeRestorer()
        let state = AppState(
            discovery: discovery, applier: service, restorer: restorer,
            prefs: InMemoryPreferencesStore(), loginItem: FakeLoginItem(), diagnostics: FakeDiagnostics())

        await state.apply(preset: .horizontalExternalRight)

        XCTAssertNil(state.lastError)
        XCTAssertEqual(state.lastSnapshot?.displays, transactionDisplays,
                       "Undo must use the service's transaction snapshot, not an earlier UI read")
        await state.undoLastChange()
        XCTAssertEqual(restorer.restored.first?.snapshot.displays, transactionDisplays)
    }

    private final class TransactionDisplayProvider: DisplayProviding {
        let earlier: [DisplayInfo]
        let transactionDisplays: [DisplayInfo]

        init(earlier: [DisplayInfo], transactionDisplays: [DisplayInfo]) {
            self.earlier = earlier
            self.transactionDisplays = transactionDisplays
        }

        func currentDisplays() -> [DisplayInfo] {
            Thread.isMainThread ? earlier : transactionDisplays
        }
    }

    @MainActor
    func testUndoRestoresPreChangeSnapshotExactlyOnce() async throws {
        let initialDisplays = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        let initialExternalFrame = try XCTUnwrap(initialDisplays.first(where: { $0.isExternal })?.frame)
        let (state, _, applier, restorer, _) = await makeState(displays: initialDisplays)

        await state.apply(preset:.horizontalExternalRight)
        XCTAssertEqual(applier.applied.count, 1)
        XCTAssertEqual(restorer.restored.count, 0, "applying must record, not restore")

        await state.undoLastChange()
        XCTAssertEqual(restorer.restored.count, 1, "undo must restore exactly once")
        let restoredSnapshot = try XCTUnwrap(restorer.restored.first?.snapshot)
        let restoredExternal = try XCTUnwrap(restoredSnapshot.external)
        XCTAssertEqual(
            restoredExternal.frame, initialExternalFrame,
            "undo must restore the PRE-change layout, not the newly applied one")
        XCTAssertNil(state.lastSnapshot, "undo must consume the snapshot")

        // Second undo: nothing left on the stack — no second restore.
        await state.undoLastChange()
        XCTAssertEqual(restorer.restored.count, 1, "a second undo must not restore again")
        XCTAssertNotNil(state.lastError, "the second undo must surface that nothing is left to undo")
    }

    @MainActor
    func testUndoRefusesStaleSnapshotWhenExternalDisconnected() async throws {
        let displays = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        let builtInOnly = [displays.first(where: { $0.isBuiltIn })!]
        let (state, discovery, _, restorer, _) = await makeState(displays: displays)

        await state.apply(preset:.verticalExternalAbove)
        XCTAssertNotNil(state.lastSnapshot)

        // The external monitor is unplugged before the user hits Undo.
        discovery.displays = builtInOnly

        await state.undoLastChange()
        XCTAssertEqual(restorer.restored.count, 0, "undo must refuse a snapshot whose displays are gone")
        XCTAssertNotNil(state.lastError, "the staleness must be reported")
        XCTAssertNil(state.lastSnapshot, "the stale snapshot must be discarded, not left armed")

        await state.undoLastChange()
        XCTAssertEqual(restorer.restored.count, 0)
    }

    /// A layout the user rearranged after our apply must still be undoable:
    /// undo restores the PRE-change arrangement, not the live one. The fake
    /// applier does not move displays, so we replace the discovery data with
    /// the post-change arrangement to simulate what really happens on macOS.
    @MainActor
    func testUndoStillWorksAfterDisplayOriginsChange() async throws {
        let displays = try makePair(preset: .horizontalExternalLeft, primary: .builtIn)
        let appliedDisplays = try makePair(preset: .horizontalExternalRight, primary: .builtIn)
        let (state, discovery, _, restorer, _) = await makeState(displays: displays)

        await state.apply(preset:.horizontalExternalRight)
        XCTAssertNotNil(state.lastSnapshot)

        // Same connected displays, but the live layout now differs from both
        // the snapshot and the original pair.
        discovery.displays = appliedDisplays

        await state.undoLastChange()
        XCTAssertEqual(restorer.restored.count, 1, "a moved layout with the same displays must NOT be treated as stale")
        let restored = try XCTUnwrap(restorer.restored.first?.snapshot)
        XCTAssertEqual(restored.external?.frame, displays.first(where: { $0.isExternal })?.frame,
                       "undo must still restore the pre-change origins")
    }

    /// A custom side-by-side layout with 1 pt of overlap still infers as
    /// horizontal. Strict edge tests found no side and Swap silently repeated
    /// the preferred side; midpoint detection must reverse the ACTUAL side.
    @MainActor
    func testSwapFromCustomWithTinyOverlapUsesActualSide() async throws {
        var prefs = DisplayPreferences()
        prefs.preferredHorizontal = .horizontalExternalRight // opposite of actual
        let builtIn = DisplayInfo(
            id: 1, persistentIdentifier: "built-in-uuid", name: "Built-in",
            isBuiltIn: true, isPrimary: true, isActive: true,
            origin: .zero, logicalSize: CGSize(width: 1470, height: 956),
            pixelSize: nil, refreshRate: nil, scalingDescription: nil,
            isMirrored: false, rotation: 0)
        let external = DisplayInfo(
            id: 2, persistentIdentifier: "external-uuid", name: "External",
            isBuiltIn: false, isPrimary: false, isActive: true,
            // X range [-2559, 1] overlaps the built-in by exactly 1 pt;
            // vertical offset 200 makes the arrangement custom.
            origin: CGPoint(x: -2559, y: 200),
            logicalSize: CGSize(width: 2560, height: 1440),
            pixelSize: nil, refreshRate: nil, scalingDescription: nil,
            isMirrored: false, rotation: 0)
        let (state, _, applier, _, _) = await makeState(displays: [builtIn, external], prefs: prefs)

        await state.swapDisplays()

        XCTAssertEqual(applier.applied.count, 1)
        XCTAssertEqual(applier.applied.first?.preset, .horizontalExternalRight,
                       "external is actually on the left; Swap must place it on the right")
    }

    // MARK: - Snapshot value semantics

    func testSnapshotAccessorsResolvePrimaryBuiltInAndExternal() throws {
        let displays = try makePair(preset: .verticalExternalAbove, primary: .external)
        let primaryID = try XCTUnwrap(displays.first(where: { $0.isPrimary })?.id)
        let snapshot = DisplaySnapshot(displays: displays, primaryID: primaryID, capturedAt: Date())

        XCTAssertEqual(snapshot.primaryDisplay?.id, primaryID)
        XCTAssertEqual(snapshot.builtIn?.isBuiltIn, true)
        XCTAssertEqual(snapshot.external?.isExternal, true)
        XCTAssertTrue(GeometryValidator.validateSnapshot(snapshot, currentDisplays: displays))
    }
}
