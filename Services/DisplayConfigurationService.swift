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

import Foundation
import CoreGraphics
import os

/// Applies and restores display arrangements through a single CoreGraphics
/// display-configuration transaction.
///
/// Public APIs used: `CGBeginDisplayConfiguration`,
/// `CGConfigureDisplayOrigin`, `CGCompleteDisplayConfiguration` and
/// `CGCancelDisplayConfiguration`. Only display *origins* are ever changed —
/// resolution, scaling, refresh rate, rotation, mirroring and the primary
/// display designation are left untouched.
///
/// The four CoreGraphics primitives are injected as closures so the whole
/// transaction (including rollback) can be exercised with fakes. The real
/// defaults are installed by `init`.
final class DisplayConfigurationService: ArrangementApplying, ArrangementRestoring {
    typealias BeginConfiguration = () -> CGError
    typealias ConfigureOrigin = (CGDirectDisplayID, Int32, Int32, CGDisplayConfigRef?) -> CGError
    typealias CompleteConfiguration = (CGDisplayConfigRef?, CGConfigureOption) -> CGError
    typealias CancelConfiguration = (CGDisplayConfigRef?) -> CGError

    // MARK: - Injected dependencies

    var beginConfig: BeginConfiguration
    var configureOrigin: ConfigureOrigin
    var completeConfig: CompleteConfiguration
    var cancelConfig: CancelConfiguration
    var discovery: DisplayProviding

    // MARK: - State

    private let log = Logger(subsystem: "app.displayshift", category: "configuration")
    private let workQueue = DispatchQueue(label: "app.displayshift.configuration", qos: .userInitiated)
    private let stateLock = NSLock()
    private var reconfiguring = false
    private var activeConfiguration: CGDisplayConfigRef?

    /// Bounded verification: at most 10 checks, 100 ms apart.
    private static let verificationAttempts = 10
    private static let verificationInterval: TimeInterval = 0.1

    // MARK: - Init

    init(discovery: DisplayProviding = DisplayDiscoveryService()) {
        self.discovery = discovery

        // Placeholders; replaced below with closures that can capture `self`.
        self.beginConfig = { .success }
        self.configureOrigin = { _, _, _, _ in .success }
        self.completeConfig = { _, _ in .success }
        self.cancelConfig = { _ in .success }

        self.beginConfig = { [weak self] in
            var configuration: CGDisplayConfigRef?
            let error = CGBeginDisplayConfiguration(&configuration)
            if error == .success {
                self?.storeConfiguration(configuration)
            }
            return error
        }
        self.configureOrigin = { displayID, x, y, configuration in
            CGConfigureDisplayOrigin(configuration, displayID, x, y)
        }
        self.completeConfig = { configuration, option in
            CGCompleteDisplayConfiguration(configuration, option)
        }
        self.cancelConfig = { configuration in
            CGCancelDisplayConfiguration(configuration)
        }
    }

    // MARK: - Public state

    /// `true` while a transaction is in flight. A second call throws
    /// `reconfigurationInProgress` instead of queueing.
    var isReconfiguring: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return reconfiguring
    }

    /// Captures the current layout synchronously on the caller's thread. Useful
    /// for building an undo entry before calling `apply(preset:alignment:permanent:)`.
    func captureSnapshot() -> DisplaySnapshot {
        snapshot(from: discovery.currentDisplays())
    }

    // MARK: - ArrangementApplying

    func apply(preset: ArrangementPreset, alignment: AlignmentMode, permanent: Bool) async throws {
        try await performTransaction { [self] in
            let displays = discovery.currentDisplays()
            let state = DisplayDiscoveryService.connectionState(for: displays)
            try Self.requireReady(state, displays: displays)

            guard let builtIn = displays.first(where: { $0.isBuiltIn && $0.isActive }),
                  let external = displays.first(where: { $0.isExternal && $0.isActive }) else {
                throw state == .externalOnly
                    ? DisplayConfigurationError.externalOnly
                    : DisplayConfigurationError.builtInOnly
            }

            let current = snapshot(from: displays)
            let primary = primaryDisplay(in: displays, snapshot: current)

            let result = try DisplayLayoutEngine.origins(
                builtInSize: builtIn.logicalSize,
                externalSize: external.logicalSize,
                primary: primary,
                preset: preset,
                alignment: alignment
            )

            if let validationError = GeometryValidator.validate(
                result: result,
                builtInSize: builtIn.logicalSize,
                externalSize: external.logicalSize,
                primary: primary,
                preset: preset,
                alignment: alignment
            ) {
                throw DisplayConfigurationError.invalidLayout(String(describing: validationError))
            }

            try commit(
                origins: [
                    (displayID: builtIn.id, origin: result.builtInOrigin),
                    (displayID: external.id, origin: result.externalOrigin)
                ],
                primaryID: current.primaryID,
                permanent: permanent,
                rollbackSnapshot: current
            )
        }
    }

    // MARK: - ArrangementRestoring

    func restore(snapshot: DisplaySnapshot, permanent: Bool) async throws {
        try await performTransaction { [self] in
            let displays = discovery.currentDisplays()
            let state = DisplayDiscoveryService.connectionState(for: displays)
            try Self.requireReady(state, displays: displays)

            guard GeometryValidator.validateSnapshot(snapshot, currentDisplays: displays),
                  let capturedBuiltIn = snapshot.builtIn,
                  let capturedExternal = snapshot.external,
                  let liveBuiltIn = displays.first(where: { $0.id == capturedBuiltIn.id && $0.isBuiltIn }),
                  let liveExternal = displays.first(where: { $0.id == capturedExternal.id && $0.isExternal }) else {
                throw DisplayConfigurationError.snapshotStale
            }

            let current = self.snapshot(from: displays)
            try commit(
                origins: [
                    (displayID: liveBuiltIn.id, origin: capturedBuiltIn.origin),
                    (displayID: liveExternal.id, origin: capturedExternal.origin)
                ],
                primaryID: snapshot.primaryID,
                permanent: permanent,
                rollbackSnapshot: current
            )
        }
    }

    // MARK: - Transaction

    /// Serializes transactions. The flag is claimed atomically before any work
    /// is queued, so a concurrent caller fails fast rather than waiting.
    private func performTransaction(_ body: @escaping () throws -> Void) async throws {
        guard beginReconfiguration() else {
            throw DisplayConfigurationError.reconfigurationInProgress
        }
        defer { endReconfiguration() }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            workQueue.async { [self] in
                do {
                    try body()
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func commit(
        origins: [(displayID: CGDirectDisplayID, origin: CGPoint)],
        primaryID: CGDirectDisplayID,
        permanent: Bool,
        rollbackSnapshot: DisplaySnapshot?
    ) throws {
        let targets = try origins.map { target in
            (
                displayID: target.displayID,
                x: try Self.int32Coordinate(target.origin.x),
                y: try Self.int32Coordinate(target.origin.y)
            )
        }
        guard !targets.isEmpty else { return }

        let beginError = beginConfig()
        guard beginError == .success else {
            log.error("CGBeginDisplayConfiguration failed with CGError \(beginError.rawValue, privacy: .public)")
            throw DisplayConfigurationError.beginFailed
        }
        let configuration = currentConfiguration()

        for target in targets {
            let error = configureOrigin(target.displayID, target.x, target.y, configuration)
            guard error == .success else {
                cancel(configuration, reason: "configureOriginFailed")
                clearConfiguration()
                log.error(
                    "CGConfigureDisplayOrigin failed for display \(target.displayID, privacy: .public) with CGError \(error.rawValue, privacy: .public)"
                )
                throw DisplayConfigurationError.configureOriginFailed(displayID: target.displayID)
            }
        }

        let option: CGConfigureOption = permanent ? .permanently : .forSession
        let completeError = completeConfig(configuration, option)
        guard completeError == .success else {
            // CGCompleteDisplayConfiguration consumes the ref even on failure;
            // cancelling with it would pass an invalid ref to CoreGraphics.
            clearConfiguration()
            log.error("CGCompleteDisplayConfiguration failed with CGError \(completeError.rawValue, privacy: .public)")
            throw DisplayConfigurationError.completeFailed
        }
        clearConfiguration()

        guard verify(targets: targets, primaryID: primaryID) else {
            log.error("Display configuration verification failed; the requested origins were not reached")
            if let rollbackSnapshot {
                attemptRollback(snapshot: rollbackSnapshot, permanent: permanent)
            }
            throw DisplayConfigurationError.verificationFailed
        }

        log.notice(
            "Applied display arrangement: \(targets.map { $0.displayID }, privacy: .public) -> \(targets.map { "\($0.x),\($0.y)" }, privacy: .public)"
        )
    }

    /// Polls the live bounds for a short, bounded window. Never loops forever.
    private func verify(
        targets: [(displayID: CGDirectDisplayID, x: Int32, y: Int32)],
        primaryID: CGDirectDisplayID
    ) -> Bool {
        for attempt in 0..<Self.verificationAttempts {
            if attempt > 0 {
                Thread.sleep(forTimeInterval: Self.verificationInterval)
            }

            let displays = discovery.currentDisplays()
            let originsMatch = targets.allSatisfy { target in
                guard let display = displays.first(where: { $0.id == target.displayID }) else {
                    return false
                }
                return abs(display.origin.x - CGFloat(target.x)) <= 1
                    && abs(display.origin.y - CGFloat(target.y)) <= 1
            }
            let primaryUnchanged = displays.contains { $0.id == primaryID && $0.isPrimary }

            if originsMatch && primaryUnchanged {
                return true
            }
        }
        return false
    }

    /// Exactly one rollback attempt, only while both displays are still usable.
    /// Failures are logged and never retried.
    private func attemptRollback(snapshot: DisplaySnapshot, permanent: Bool) {
        let current = discovery.currentDisplays()
        guard DisplayDiscoveryService.connectionState(for: current) == .ready,
              let builtIn = snapshot.builtIn,
              let external = snapshot.external,
              current.contains(where: { $0.id == builtIn.id }),
              current.contains(where: { $0.id == external.id }),
              let builtInX = try? Self.int32Coordinate(builtIn.origin.x),
              let builtInY = try? Self.int32Coordinate(builtIn.origin.y),
              let externalX = try? Self.int32Coordinate(external.origin.x),
              let externalY = try? Self.int32Coordinate(external.origin.y) else {
            log.error("Skipping rollback: the displays are no longer in a restorable state")
            return
        }

        let beginError = beginConfig()
        guard beginError == .success else {
            log.error("Rollback could not begin: CGError \(beginError.rawValue, privacy: .public)")
            return
        }
        let configuration = currentConfiguration()

        let targets: [(CGDirectDisplayID, Int32, Int32)] = [
            (builtIn.id, builtInX, builtInY),
            (external.id, externalX, externalY)
        ]
        for (displayID, x, y) in targets {
            let error = configureOrigin(displayID, x, y, configuration)
            guard error == .success else {
                cancel(configuration, reason: "rollbackConfigureOriginFailed")
                clearConfiguration()
                log.error(
                    "Rollback aborted: CGConfigureDisplayOrigin failed for display \(displayID, privacy: .public) with CGError \(error.rawValue, privacy: .public)"
                )
                return
            }
        }

        let option: CGConfigureOption = permanent ? .permanently : .forSession
        let completeError = completeConfig(configuration, option)
        if completeError == .success {
            clearConfiguration()
            log.notice("Rolled back to the previous display arrangement")
        } else {
            // Complete consumed the rollback config ref; never cancel it.
            clearConfiguration()
            log.error("Rollback failed: CGCompleteDisplayConfiguration returned CGError \(completeError.rawValue, privacy: .public)")
        }
    }

    // MARK: - Helpers

    private func beginReconfiguration() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard !reconfiguring else { return false }
        reconfiguring = true
        return true
    }

    private func endReconfiguration() {
        stateLock.lock()
        reconfiguring = false
        stateLock.unlock()
    }

    private func currentConfiguration() -> CGDisplayConfigRef? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return activeConfiguration
    }

    private func storeConfiguration(_ configuration: CGDisplayConfigRef?) {
        stateLock.lock()
        activeConfiguration = configuration
        stateLock.unlock()
    }

    private func clearConfiguration() {
        storeConfiguration(nil)
    }

    /// Cancels `configuration`, logging a warning when CoreGraphics refuses.
    /// A cancellation failure is never fatal: the transaction is already being
    /// abandoned, and there is no further recovery step.
    private func cancel(_ configuration: CGDisplayConfigRef?, reason: String) {
        let error = cancelConfig(configuration)
        guard error != .success else { return }
        log.warning(
            "CGCancelDisplayConfiguration failed with CGError \(error.rawValue, privacy: .public) during \(reason, privacy: .public)"
        )
    }

    private func snapshot(from displays: [DisplayInfo]) -> DisplaySnapshot {
        let primaryID = displays.first(where: \.isPrimary)?.id ?? CGMainDisplayID()
        return DisplaySnapshot(displays: displays, primaryID: primaryID, capturedAt: Date())
    }

    private func primaryDisplay(in displays: [DisplayInfo], snapshot: DisplaySnapshot) -> PrimaryDisplay {
        if let primary = displays.first(where: { $0.id == snapshot.primaryID }) {
            return primary.isBuiltIn ? .builtIn : .external
        }
        return displays.contains(where: \.isBuiltIn) ? .builtIn : .external
    }

    private static func requireReady(_ state: ConnectionState, displays: [DisplayInfo]) throws {
        switch state {
        case .ready:
            return
        case .builtInOnly:
            throw DisplayConfigurationError.builtInOnly
        case .externalOnly:
            throw DisplayConfigurationError.externalOnly
        case .mirrored:
            throw DisplayConfigurationError.mirrored
        case .unsupportedMultipleDisplays:
            throw DisplayConfigurationError.unsupportedMultipleDisplays
        case .reconfiguring:
            throw DisplayConfigurationError.reconfigurationInProgress
        case .error:
            if !displays.contains(where: { $0.isExternal && $0.isActive }) {
                throw DisplayConfigurationError.noExternalMonitor
            }
            throw DisplayConfigurationError.invalidLayout("Unsupported display configuration")
        }
    }

    private static func int32Coordinate(_ value: CGFloat) throws -> Int32 {
        guard value.isFinite,
              value >= CGFloat(Int32.min),
              value <= CGFloat(Int32.max) else {
            throw DisplayConfigurationError.invalidLayout(
                "Display origin is outside the supported coordinate range"
            )
        }
        return Int32(value.rounded())
    }
}
