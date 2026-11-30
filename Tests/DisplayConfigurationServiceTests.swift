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

final class DisplayConfigurationServiceTests: XCTestCase {
    private var service: DisplayConfigurationService!
    private var provider: MockDisplayProvider!
    private var recorder: ConfigurationRecorder!

    private let builtInSize = CGSize(width: 1470, height: 956)
    private let externalSize = CGSize(width: 2560, height: 1440)

    override func setUp() {
        super.setUp()
        provider = MockDisplayProvider()
        recorder = ConfigurationRecorder()
        service = DisplayConfigurationService(discovery: provider)

        let recorder = self.recorder!
        service.beginConfig = { recorder.begin() }
        service.configureOrigin = { displayID, x, y, _ in
            recorder.configure(displayID: displayID, x: x, y: y)
        }
        service.completeConfig = { _, option in recorder.complete(option: option) }
        service.cancelConfig = { _ in
            recorder.cancel()
            return .success
        }
    }

    // MARK: - Unsupported configurations are rejected before a transaction

    func testBuiltInOnlyIsRejectedBeforeTransaction() async {
        provider.displays = [
            TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        ]

        await assertApplyFails(with: .builtInOnly)
    }

    func testExternalOnlyIsRejectedBeforeTransaction() async {
        provider.displays = [
            TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false, isPrimary: true)
        ]

        await assertApplyFails(with: .externalOnly)
    }

    func testNoDisplaysIsRejectedBeforeTransaction() async {
        provider.displays = []

        await assertApplyFails(with: .noExternalMonitor)
    }

    func testMirroredPairIsRejectedBeforeTransaction() async {
        provider.displays = [
            TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true, isMirrored: true),
            TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false, isMirrored: true)
        ]

        await assertApplyFails(with: .mirrored)
    }

    func testThreeDisplaysAreRejectedBeforeTransaction() async {
        provider.displays = [
            TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false),
            TestDisplays.make(id: 3, size: externalSize, isBuiltIn: false)
        ]

        await assertApplyFails(with: .unsupportedMultipleDisplays)
    }

    // MARK: - Transaction failure paths

    func testBeginFailureReportsErrorWithoutCancelling() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        recorder.setBeginError(.failure)

        let error = await applyError()

        XCTAssertEqual(error, .beginFailed)
        XCTAssertEqual(recorder.beginCount, 1)
        XCTAssertTrue(recorder.origins.isEmpty, "no display may be configured when the transaction cannot begin")
        XCTAssertTrue(recorder.completeOptions.isEmpty)
        XCTAssertEqual(recorder.cancelCount, 0, "nothing was begun, so there is nothing to cancel")
        XCTAssertFalse(service.isReconfiguring)
    }

    func testConfigureOriginFailureCancelsTheTransaction() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        recorder.setConfigureError(for: pair.external.id)

        let error = await applyError()

        XCTAssertEqual(error, .configureOriginFailed(displayID: pair.external.id))
        XCTAssertEqual(recorder.beginCount, 1)
        XCTAssertEqual(recorder.origins.map { $0.displayID }, [pair.builtIn.id, pair.external.id])
        XCTAssertEqual(recorder.cancelCount, 1, "a partially configured transaction must be cancelled")
        XCTAssertTrue(recorder.completeOptions.isEmpty)
    }

    func testFirstConfigureFailureStopsFurtherConfiguration() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        recorder.setConfigureError(for: pair.builtIn.id)

        let error = await applyError()

        XCTAssertEqual(error, .configureOriginFailed(displayID: pair.builtIn.id))
        XCTAssertEqual(recorder.origins.count, 1, "the external display must not be configured after a failure")
        XCTAssertEqual(recorder.cancelCount, 1)
    }

    /// CGCompleteDisplayConfiguration consumes the config ref even on error;
    /// cancelling afterwards would pass an invalid ref to CoreGraphics.
    func testCompleteFailureDoesNotCancelConsumedConfig() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        recorder.setCompleteError(.failure)

        let error = await applyError()

        XCTAssertEqual(error, .completeFailed)
        XCTAssertEqual(recorder.beginCount, 1)
        XCTAssertEqual(recorder.origins.count, 2)
        XCTAssertEqual(recorder.cancelCount, 0, "a completed (even failed) config must never be cancelled")
        XCTAssertFalse(service.isReconfiguring)
    }

    // MARK: - Happy path

    func testHappyPathConfiguresBothDisplaysAndCommitsPermanently() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]

        try await service.apply(preset: .horizontalExternalRight, alignment: .center, permanent: true)

        XCTAssertEqual(recorder.beginCount, 1)
        XCTAssertEqual(recorder.cancelCount, 0, "a successful transaction is never cancelled")
        XCTAssertEqual(
            recorder.origins.map { $0.displayID },
            [pair.builtIn.id, pair.external.id],
            "both display origins are configured in the same transaction"
        )
        XCTAssertEqual(recorder.origins.map { $0.x }, [0, 1470])
        XCTAssertEqual(recorder.origins.map { $0.y }, [0, -242])
        XCTAssertEqual(recorder.completeOptions, [CGConfigureOption.permanently.rawValue])
        XCTAssertFalse(service.isReconfiguring)
    }

    func testSessionOnlyApplyUsesForSessionOption() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]

        try await service.apply(preset: .horizontalExternalRight, alignment: .center, permanent: false)

        XCTAssertEqual(recorder.completeOptions, [CGConfigureOption.forSession.rawValue])
    }

    func testPrimaryDisplayIsNeverMovedAwayFromOrigin() async throws {
        for primary in [PrimaryDisplay.builtIn, .external] {
            recorder.reset()
            service = DisplayConfigurationService(discovery: provider)
            let recorder = self.recorder!
            service.beginConfig = { recorder.begin() }
            service.configureOrigin = { displayID, x, y, _ in
                recorder.configure(displayID: displayID, x: x, y: y)
            }
            service.completeConfig = { _, option in recorder.complete(option: option) }
            service.cancelConfig = { _ in
                recorder.cancel()
                return .success
            }

            let pair = try readyDisplays(primary: primary)
            provider.displays = [pair.builtIn, pair.external]

            try await service.apply(preset: .horizontalExternalRight, alignment: .center, permanent: false)

            let primaryID = primary == .builtIn ? pair.builtIn.id : pair.external.id
            let primaryCall = try XCTUnwrap(
                recorder.origins.first { $0.displayID == primaryID },
                "the primary display must be part of the transaction"
            )
            XCTAssertEqual(primaryCall.x, 0, "primary display must stay at x = 0 (\(primary))")
            XCTAssertEqual(primaryCall.y, 0, "primary display must stay at y = 0 (\(primary))")

            let other = recorder.origins.filter { $0.displayID != primaryID }
            XCTAssertEqual(other.count, 1)
            XCTAssertNotEqual(
                other.first?.x, 0,
                "the non-primary display carries the offset (\(primary))"
            )
        }
    }

    // MARK: - Verification failure and rollback

    func testVerificationFailureRollsBackExactlyOnce() async throws {
        provider.displays = [
            TestDisplays.make(id: 1, size: builtInSize, origin: .zero, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 2, size: externalSize, origin: CGPoint(x: 4000, y: 4000), isBuiltIn: false)
        ]

        let error = await applyError()

        XCTAssertEqual(error, .verificationFailed)
        XCTAssertEqual(recorder.beginCount, 2, "one failed transaction plus exactly one rollback attempt")
        XCTAssertEqual(recorder.origins.count, 4)
        XCTAssertEqual(recorder.completeOptions.count, 2)
        XCTAssertEqual(recorder.cancelCount, 0)

        // The requested origins are attempted first…
        XCTAssertEqual(recorder.origins[0].displayID, 1)
        XCTAssertEqual(recorder.origins[0].x, 0)
        XCTAssertEqual(recorder.origins[0].y, 0)
        XCTAssertEqual(recorder.origins[1].displayID, 2)
        XCTAssertEqual(recorder.origins[1].x, 1470)
        XCTAssertEqual(recorder.origins[1].y, -242)

        // …then the captured pre-change origins are restored once.
        XCTAssertEqual(recorder.origins[2].displayID, 1)
        XCTAssertEqual(recorder.origins[2].x, 0)
        XCTAssertEqual(recorder.origins[2].y, 0)
        XCTAssertEqual(recorder.origins[3].displayID, 2)
        XCTAssertEqual(recorder.origins[3].x, 4000)
        XCTAssertEqual(recorder.origins[3].y, 4000)
    }

    /// The rollback complete also consumes its ref; never cancel afterwards.
    func testRollbackCompletionFailureDoesNotCancelConsumedConfig() async {
        provider.displays = [
            TestDisplays.make(id: 1, size: builtInSize, origin: .zero, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 2, size: externalSize, origin: CGPoint(x: 4000, y: 4000), isBuiltIn: false)
        ]
        // The requested change "completes" but never verifies; the rollback
        // transaction then fails to complete. Its consumed ref must not be
        // cancelled.
        recorder.setCompleteErrorsInOrder([.success, .failure])

        let error = await applyError()

        XCTAssertEqual(error, .verificationFailed)
        XCTAssertEqual(recorder.beginCount, 2)
        XCTAssertEqual(recorder.completeOptions.count, 2)
        XCTAssertEqual(recorder.cancelCount, 0, "a failed rollback complete must not be cancelled")
    }

    // MARK: - Concurrency guard

    func testSecondApplyFailsWhileFirstTransactionIsInFlight() async throws {
        let service = self.service!
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]

        let transactionStarted = expectation(description: "transaction started")
        let release = DispatchSemaphore(value: 0)
        service.beginConfig = {
            transactionStarted.fulfill()
            _ = release.wait(timeout: .now() + 10)
            return .success
        }

        let first = Task {
            try await service.apply(preset: .horizontalExternalRight, alignment: .center, permanent: false)
        }

        await fulfillment(of: [transactionStarted], timeout: 5)
        XCTAssertTrue(service.isReconfiguring)

        let error = await applyError(permanent: false)
        XCTAssertEqual(error, .reconfigurationInProgress)

        release.signal()
        _ = try await first.value

        XCTAssertFalse(service.isReconfiguring)
    }

    // MARK: - Restore

    func testCustomLayoutAppliesAndUndoesEveryDisplayIncludingRotation() async throws {
        let pair = try readyDisplays()
        let third = TestDisplays.make(id: 3, size: externalSize, origin: CGPoint(x: -2560, y: 0), isBuiltIn: false)
        let original = [pair.builtIn, pair.external, third]
        provider.displays = original
        var layout = MultiDisplayLayout(displays: original)
        layout.rotate(displayID: 3)
        layout.place(displayID: 3, beside: pair.builtIn.id, side: .above)
        let provider = self.provider!
        let recorder = self.recorder!
        var rotations: [(CGDirectDisplayID, Int)] = []
        service.canRotate = { _ in true }
        service.rotateDisplay = { id, degrees in
            rotations.append((id, degrees))
            guard let index = provider.displays.firstIndex(where: { $0.id == id }) else { return false }
            let size = provider.displays[index].logicalSize
            provider.displays[index].logicalSize = CGSize(width: size.height, height: size.width)
            provider.displays[index].rotation = Double(degrees)
            return true
        }
        service.completeConfig = { _, option in
            for target in recorder.origins.suffix(provider.displays.count) {
                if let index = provider.displays.firstIndex(where: { $0.id == target.displayID }) {
                    provider.displays[index].origin = CGPoint(x: Int(target.x), y: Int(target.y))
                }
            }
            return recorder.complete(option: option)
        }

        let before = try await service.apply(layout: layout, permanent: false)
        XCTAssertEqual(before.displays, original)
        XCTAssertEqual(provider.displays, layout.displays)
        XCTAssertEqual(recorder.origins.map(\.displayID), original.map(\.id))
        XCTAssertEqual(rotations.map { $0.1 }, [90])

        try await service.restore(snapshot: before, permanent: false)
        XCTAssertEqual(provider.displays, original)
        XCTAssertEqual(rotations.map { $0.1 }, [90, 0])
        XCTAssertEqual(recorder.completeOptions, [CGConfigureOption.forSession.rawValue, CGConfigureOption.forSession.rawValue])
    }

    func testCustomLayoutRejectsStaleDraftBeforeRotationOrConfiguration() async throws {
        let pair = try readyDisplays()
        var layout = MultiDisplayLayout(displays: [pair.builtIn, pair.external])
        layout.rotate(displayID: pair.external.id)
        provider.displays = [pair.builtIn, pair.external]
        provider.displays[1].origin.x += 100
        service.rotateDisplay = { _, _ in XCTFail("must reject stale draft before rotation"); return true }

        do {
            try await service.apply(layout: layout, permanent: false)
            XCTFail("expected snapshotStale")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .snapshotStale)
        }
        assertNoTransactionStarted()
    }

    func testUnavailableRotationDoesNotChangeAnyDisplay() async throws {
        let pair = try readyDisplays()
        var layout = MultiDisplayLayout(displays: [pair.builtIn, pair.external])
        layout.rotate(displayID: pair.external.id)
        provider.displays = [pair.builtIn, pair.external]
        service.canRotate = { _ in false }
        service.rotateDisplay = { _, _ in XCTFail("unsupported rotation must not be attempted"); return true }

        do {
            try await service.apply(layout: layout, permanent: false)
            XCTFail("expected rotationUnavailable")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .rotationUnavailable(displayID: pair.external.id))
        }
        assertNoTransactionStarted()
    }

    func testPartialRotationFailureRollsBackAllDisplaysOnce() async throws {
        let pair = try readyDisplays()
        let third = TestDisplays.make(id: 3, size: externalSize, origin: CGPoint(x: -2560, y: 0), isBuiltIn: false)
        let original = [pair.builtIn, pair.external, third]
        provider.displays = original
        var layout = MultiDisplayLayout(displays: original)
        layout.rotate(displayID: pair.external.id)
        layout.rotate(displayID: third.id)
        layout.place(displayID: third.id, beside: pair.builtIn.id, side: .left)
        let provider = self.provider!
        var rotations: [(CGDirectDisplayID, Int)] = []
        service.canRotate = { _ in true }
        service.rotateDisplay = { id, degrees in
            rotations.append((id, degrees))
            if id == third.id { return false }
            let index = provider.displays.firstIndex(where: { $0.id == id })!
            let size = provider.displays[index].logicalSize
            provider.displays[index].logicalSize = CGSize(width: size.height, height: size.width)
            provider.displays[index].rotation = Double(degrees)
            return true
        }

        do {
            try await service.apply(layout: layout, permanent: false)
            XCTFail("expected rotationFailed")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .rotationFailed(displayID: third.id))
        }
        XCTAssertEqual(rotations.map { $0.0 }, [pair.external.id, third.id, pair.external.id])
        XCTAssertEqual(rotations.map { $0.1 }, [90, 90, 0])
        XCTAssertEqual(provider.displays, original)
        XCTAssertEqual(recorder.beginCount, 1, "only the single rollback transaction should begin")
        XCTAssertEqual(recorder.origins.map(\.displayID), original.map(\.id))
    }

    func testReplacementDuringRotationPreflightIsRejectedBeforeMutation() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        var layout = MultiDisplayLayout(displays: provider.displays)
        layout.rotate(displayID: pair.external.id)
        let provider = self.provider!
        service.canRotate = { _ in
            provider.displays[1].persistentIdentifier = "replacement-monitor"
            return true
        }
        service.rotateDisplay = { _, _ in XCTFail("must not rotate a replacement monitor"); return false }

        do {
            try await service.apply(layout: layout, permanent: false)
            XCTFail("expected snapshotStale")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .snapshotStale)
        }
        assertNoTransactionStarted()
    }

    func testLayoutMovedDuringRotationPreflightIsNotOverwritten() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        var layout = MultiDisplayLayout(displays: provider.displays)
        layout.rotate(displayID: pair.external.id)
        let provider = self.provider!
        service.canRotate = { _ in provider.displays[1].origin.x += 100; return true }
        service.rotateDisplay = { _, _ in XCTFail("must reject moved baseline before rotation"); return false }

        do {
            try await service.apply(layout: layout, permanent: false)
            XCTFail("expected snapshotStale")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .snapshotStale)
        }
        XCTAssertEqual(provider.displays[1].origin.x, pair.external.origin.x + 100)
        assertNoTransactionStarted()
    }

    func testOriginFailureDoesNotReverseAnUnrequestedRotation() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        let provider = self.provider!
        let recorder = self.recorder!
        service.rotateDisplay = { _, _ in XCTFail("origin-only apply must not reverse another app's rotation"); return false }
        service.completeConfig = { _, option in
            provider.displays[1].rotation = 90
            provider.displays[1].logicalSize = CGSize(width: self.externalSize.height, height: self.externalSize.width)
            return recorder.complete(option: option)
        }

        let error = await applyError()

        XCTAssertEqual(error, .verificationFailed)
        XCTAssertEqual(provider.displays[1].rotation, 90)
        XCTAssertEqual(recorder.beginCount, 1)
    }

    func testTimedOutRotationRequestsCompensationAndReportsUnconfirmedRecovery() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]
        var layout = MultiDisplayLayout(displays: provider.displays)
        layout.rotate(displayID: pair.external.id)
        var requests: [Int] = []
        service.canRotate = { _ in true }
        // The accepted 90-degree request never becomes visible during the
        // bounded wait; observing the original angle is not proof it was cancelled.
        service.rotateDisplay = { _, degrees in requests.append(degrees); return true }

        do {
            try await service.apply(layout: layout, permanent: false)
            XCTFail("expected unconfirmed recovery")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("recovery could not be confirmed"))
        }
        XCTAssertEqual(requests, [90, 0], "compensate even when the original angle is still visible")
        XCTAssertEqual(recorder.beginCount, 1)
    }

    func testRestoreRejectsChangedPrimaryBeforeTransaction() async throws {
        let pair = try readyDisplays()
        let saved = [pair.builtIn, pair.external]
        let snapshot = DisplaySnapshot(displays: saved, primaryID: pair.builtIn.id, capturedAt: Date())
        let changed = try readyDisplays(primary: .external)
        provider.displays = [changed.builtIn, changed.external]

        do {
            try await service.restore(snapshot: snapshot, permanent: false)
            XCTFail("expected snapshotStale")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .snapshotStale)
        }
        assertNoTransactionStarted()
    }

    func testVerificationRejectsChangedDisplayIdentityGeometryAndActivity() async throws {
        let pair = try readyDisplays()
        let original = [pair.builtIn, pair.external]
        var resized = original
        resized[1].logicalSize.width += 100
        var replaced = original
        replaced[1].persistentIdentifier = "replacement-monitor"
        var inactive = original
        inactive[1].isActive = false
        var mirrored = original
        mirrored[1].isMirrored = true
        let extra = original + [TestDisplays.make(id: 3, size: externalSize, isBuiltIn: false)]

        for changed in [resized, replaced, inactive, mirrored, extra] {
            recorder.reset()
            provider.displays = original
            let provider = self.provider!
            let recorder = self.recorder!
            service.completeConfig = { _, option in
                let result = recorder.complete(option: option)
                provider.displays = changed
                return result
            }

            let error = await applyError()

            XCTAssertEqual(error, .verificationFailed)
            XCTAssertEqual(recorder.beginCount, 1, "changed displays must not be rolled back")
        }
    }

    func testRollbackSkipsChangedIdentityGeometryAndPrimary() async throws {
        let pair = try readyDisplays()
        var original = [pair.builtIn, pair.external]
        original[1].origin = CGPoint(x: 4000, y: 4000)
        var resized = original
        resized[1].logicalSize.width += 100
        var replaced = original
        replaced[1].persistentIdentifier = "replacement-monitor"
        var primaryChanged = original
        primaryChanged[0].isPrimary = false
        primaryChanged[1].isPrimary = true

        for changed in [resized, replaced, primaryChanged] {
            recorder.reset()
            provider.displays = original
            let provider = self.provider!
            let recorder = self.recorder!
            service.completeConfig = { _, option in
                let result = recorder.complete(option: option)
                provider.displays = changed
                return result
            }

            let error = await applyError()

            XCTAssertEqual(error, .verificationFailed)
            XCTAssertEqual(recorder.beginCount, 1, "rollback must not apply an obsolete snapshot")
        }
    }

    func testRestoreAppliesCapturedOrigins() async throws {
        let displays = [
            TestDisplays.make(id: 10, size: builtInSize, origin: CGPoint(x: 120, y: 60), isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 20, size: externalSize, origin: CGPoint(x: -2000, y: -100), isBuiltIn: false)
        ]
        provider.displays = displays
        let snapshot = DisplaySnapshot(displays: displays, primaryID: 10, capturedAt: Date())

        try await service.restore(snapshot: snapshot, permanent: true)

        XCTAssertEqual(recorder.beginCount, 1)
        XCTAssertEqual(recorder.cancelCount, 0)
        XCTAssertEqual(recorder.origins.map { $0.displayID }, [10, 20])
        XCTAssertEqual(recorder.origins.map { $0.x }, [120, -2000])
        XCTAssertEqual(recorder.origins.map { $0.y }, [60, -100])
        XCTAssertEqual(recorder.completeOptions, [CGConfigureOption.permanently.rawValue])
    }

    func testStaleSnapshotIsRejectedBeforeTransaction() async throws {
        let snapshotDisplays = [
            TestDisplays.make(id: 10, size: builtInSize, origin: .zero, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 20, size: externalSize, origin: .zero, isBuiltIn: false)
        ]
        let snapshot = DisplaySnapshot(displays: snapshotDisplays, primaryID: 10, capturedAt: Date())
        provider.displays = [
            TestDisplays.make(id: 10, size: builtInSize, origin: .zero, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 30, size: externalSize, origin: .zero, isBuiltIn: false)
        ]

        do {
            try await service.restore(snapshot: snapshot, permanent: true)
            XCTFail("expected snapshotStale")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .snapshotStale)
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        assertNoTransactionStarted()
    }

    func testRestoreInUnsupportedStateIsRejectedBeforeTransaction() async throws {
        let snapshotDisplays = [
            TestDisplays.make(id: 10, size: builtInSize, origin: .zero, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 20, size: externalSize, origin: .zero, isBuiltIn: false)
        ]
        let snapshot = DisplaySnapshot(displays: snapshotDisplays, primaryID: 10, capturedAt: Date())
        provider.displays = [snapshotDisplays[0]]

        do {
            try await service.restore(snapshot: snapshot, permanent: true)
            XCTFail("expected builtInOnly")
        } catch let error as DisplayConfigurationError {
            XCTAssertEqual(error, .builtInOnly)
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        assertNoTransactionStarted()
    }

    // MARK: - Invalid layouts

    func testNonPositiveDisplaySizeIsRejectedBeforeTransaction() async {
        provider.displays = [
            TestDisplays.make(id: 1, size: CGSize(width: 0, height: 956), isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)
        ]

        await assertApplyFailsWithInvalidLayout()
    }

    func testNonFiniteDisplaySizeIsRejectedBeforeTransaction() async {
        provider.displays = [
            TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 2, size: CGSize(width: CGFloat.nan, height: 1440), isBuiltIn: false)
        ]

        await assertApplyFailsWithInvalidLayout()
    }

    func testAlignmentThatDoesNotMatchOrientationIsRejectedBeforeTransaction() async throws {
        let pair = try readyDisplays()
        provider.displays = [pair.builtIn, pair.external]

        await assertApplyFailsWithInvalidLayout(
            preset: .verticalExternalAbove,
            alignment: .top
        )
    }

    // MARK: - Helpers

    /// A built-in / external pair whose current origins already equal the
    /// layout the engine computes, so post-commit verification succeeds.
    private func readyDisplays(
        preset: ArrangementPreset = .horizontalExternalRight,
        alignment: AlignmentMode = .center,
        primary: PrimaryDisplay = .builtIn
    ) throws -> (builtIn: DisplayInfo, external: DisplayInfo) {
        try TestDisplays.pair(
            builtInSize: builtInSize,
            externalSize: externalSize,
            preset: preset,
            primary: primary,
            alignment: alignment
        )
    }

    private func applyError(
        preset: ArrangementPreset = .horizontalExternalRight,
        alignment: AlignmentMode = .center,
        permanent: Bool = true,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async -> DisplayConfigurationError? {
        do {
            try await service.apply(preset: preset, alignment: alignment, permanent: permanent)
            XCTFail("expected the apply to fail", file: file, line: line)
            return nil
        } catch let error as DisplayConfigurationError {
            return error
        } catch {
            XCTFail("unexpected error type: \(error)", file: file, line: line)
            return nil
        }
    }

    private func assertApplyFails(
        with expected: DisplayConfigurationError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let error = await applyError(file: file, line: line)
        XCTAssertEqual(error, expected, file: file, line: line)
        assertNoTransactionStarted(file: file, line: line)
    }

    private func assertApplyFailsWithInvalidLayout(
        preset: ArrangementPreset = .horizontalExternalRight,
        alignment: AlignmentMode = .center,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let error = await applyError(preset: preset, alignment: alignment, file: file, line: line)
        guard let error = error, case .invalidLayout = error else {
            return XCTFail("expected invalidLayout, got \(String(describing: error))", file: file, line: line)
        }
        assertNoTransactionStarted(file: file, line: line)
    }

    private func assertNoTransactionStarted(
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(recorder.beginCount, 0, "no transaction may begin", file: file, line: line)
        XCTAssertTrue(recorder.origins.isEmpty, "no origin may be configured", file: file, line: line)
        XCTAssertTrue(recorder.completeOptions.isEmpty, file: file, line: line)
        XCTAssertEqual(recorder.cancelCount, 0, file: file, line: line)
    }
}

/// Records the CoreGraphics transaction primitives. The service performs its
/// work on a private queue, so every access is lock-protected.
private final class ConfigurationRecorder {
    private let lock = NSLock()

    private var beginCountStorage = 0
    private var cancelCountStorage = 0
    private var originsStorage: [(displayID: CGDirectDisplayID, x: Int32, y: Int32)] = []
    private var completeOptionsStorage: [UInt32] = []
    private var beginErrorStorage: CGError = .success
    private var completeErrorStorage: CGError = .success
    private var pendingCompleteErrors: [CGError] = []
    private var failingDisplays: Set<CGDirectDisplayID> = []

    var beginCount: Int { withLock { beginCountStorage } }
    var cancelCount: Int { withLock { cancelCountStorage } }
    var origins: [(displayID: CGDirectDisplayID, x: Int32, y: Int32)] { withLock { originsStorage } }
    var completeOptions: [UInt32] { withLock { completeOptionsStorage } }

    func setBeginError(_ error: CGError) {
        withLock { beginErrorStorage = error }
    }

    func setCompleteError(_ error: CGError) {
        withLock { completeErrorStorage = error }
    }

    /// Overrides the result of the next N `complete` calls, in order.
    func setCompleteErrorsInOrder(_ errors: [CGError]) {
        withLock { pendingCompleteErrors = errors }
    }

    func setConfigureError(for displayID: CGDirectDisplayID) {
        _ = withLock { failingDisplays.insert(displayID) }
    }

    func reset() {
        withLock {
            beginCountStorage = 0
            cancelCountStorage = 0
            originsStorage = []
            completeOptionsStorage = []
            beginErrorStorage = .success
            completeErrorStorage = .success
            pendingCompleteErrors = []
            failingDisplays = []
        }
    }

    func begin() -> CGError {
        withLock {
            beginCountStorage += 1
            return beginErrorStorage
        }
    }

    func configure(displayID: CGDirectDisplayID, x: Int32, y: Int32) -> CGError {
        withLock {
            originsStorage.append((displayID: displayID, x: x, y: y))
            return failingDisplays.contains(displayID) ? .failure : .success
        }
    }

    func complete(option: CGConfigureOption) -> CGError {
        withLock {
            completeOptionsStorage.append(option.rawValue)
            if !pendingCompleteErrors.isEmpty {
                return pendingCompleteErrors.removeFirst()
            }
            return completeErrorStorage
        }
    }

    func cancel() {
        withLock { cancelCountStorage += 1 }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
