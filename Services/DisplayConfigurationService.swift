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
/// display-configuration transaction. Presets only change origins. The editor
/// can additionally request external rotation through the isolated private
/// MonitorPanel bridge; the built-in panel and primary designation stay fixed.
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
    var canRotate: (CGDirectDisplayID) -> Bool = { DSCanRotateDisplay($0) }
    var rotateDisplay: (CGDirectDisplayID, Int) -> Bool = { DSRotateDisplay($0, Int32($1)) }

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

    // MARK: - ArrangementApplying

    @discardableResult
    func apply(preset: ArrangementPreset, alignment: AlignmentMode, permanent: Bool) async throws -> DisplaySnapshot {
        try await performTransaction { [self] in
            let displays = discovery.currentDisplays()
            let state = DisplayDiscoveryService.connectionState(for: displays)
            try Self.requireReady(state, displays: displays)

            guard displays.count == 2 else { throw DisplayConfigurationError.unsupportedMultipleDisplays }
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

            var target = current
            target.displays = displays.map { display in
                var updated = display
                updated.origin = display.isBuiltIn ? result.builtInOrigin : result.externalOrigin
                return updated
            }
            try configure(target: target, before: current, permanent: permanent)
            return current
        }
    }

    @discardableResult
    func apply(layout: MultiDisplayLayout, permanent: Bool) async throws -> DisplaySnapshot {
        try await performTransaction { [self] in
            let displays = discovery.currentDisplays()
            try Self.requireReady(DisplayDiscoveryService.connectionState(for: displays), displays: displays)
            guard GeometryValidator.validateSnapshot(layout.baseline, currentDisplays: displays, requireMatchingOrigins: true) else {
                throw DisplayConfigurationError.snapshotStale
            }
            if let reason = layout.validationError { throw DisplayConfigurationError.invalidLayout(reason) }
            guard GeometryValidator.validateSnapshot(layout.baseline, currentDisplays: layout.displays, allowingRotationChangesFor: Set(layout.displays.filter(\.isExternal).map(\.id))) else {
                throw DisplayConfigurationError.snapshotStale
            }
            let current = snapshot(from: displays)
            try configure(target: layout.snapshot, before: current, permanent: permanent)
            return current
        }
    }

    // MARK: - ArrangementRestoring

    func restore(snapshot: DisplaySnapshot, permanent: Bool) async throws {
        try await performTransaction { [self] in
            let displays = discovery.currentDisplays()
            try Self.requireReady(DisplayDiscoveryService.connectionState(for: displays), displays: displays)
            guard GeometryValidator.validateSnapshot(snapshot, currentDisplays: displays, allowingRotationChangesFor: Set(snapshot.displays.filter(\.isExternal).map(\.id))) else {
                throw DisplayConfigurationError.snapshotStale
            }
            try configure(target: snapshot, before: self.snapshot(from: displays), permanent: permanent)
        }
    }

    private func configure(target: DisplaySnapshot, before: DisplaySnapshot, permanent: Bool) throws {
        let rotations = target.displays.filter { wanted in
            before.displays.contains { $0.id == wanted.id && $0.rotation != wanted.rotation }
        }
        // Preflight every rotation before changing any display.
        for display in rotations {
            guard display.isExternal, canRotate(display.id) else {
                throw DisplayConfigurationError.rotationUnavailable(displayID: display.id)
            }
        }
        // Capability discovery may take time. Reject outside changes before
        // our first write, preserving the layout that the user just changed.
        guard GeometryValidator.validateSnapshot(before, currentDisplays: discovery.currentDisplays(), requireMatchingOrigins: true) else {
            throw DisplayConfigurationError.snapshotStale
        }
        var submitted: Set<CGDirectDisplayID> = []
        var confirmed: Set<CGDirectDisplayID> = []
        do {
            try changeRotations(rotations, matching: before, submitted: &submitted, confirmed: &confirmed)
            try commit(target: target, permanent: permanent)
        } catch {
            let unresolved = submitted.subtracting(confirmed)
            if !submitted.isEmpty || (error as? DisplayConfigurationError) == .verificationFailed {
                attemptRollback(snapshot: before, permanent: permanent, rotationIDs: submitted, unresolved: unresolved)
            }
            if !unresolved.isEmpty { throw DisplayConfigurationError.recoveryUnconfirmed }
            throw error
        }
    }

    private func changeRotations(
        _ displays: [DisplayInfo], matching snapshot: DisplaySnapshot,
        allowingRotationChangesFor allowed: Set<CGDirectDisplayID> = [],
        submitted: inout Set<CGDirectDisplayID>, confirmed: inout Set<CGDirectDisplayID>
    ) throws {
        for display in displays {
            guard GeometryValidator.validateSnapshot(snapshot, currentDisplays: discovery.currentDisplays(), allowingRotationChangesFor: allowed.union(submitted)) else {
                throw DisplayConfigurationError.snapshotStale
            }
            guard rotateDisplay(display.id, Int(display.rotation)) else {
                throw DisplayConfigurationError.rotationFailed(displayID: display.id)
            }
            submitted.insert(display.id)
            var verified = false
            // Rotation is asynchronous and can take longer than an origin change.
            for attempt in 0..<50 {
                if attempt > 0 { Thread.sleep(forTimeInterval: Self.verificationInterval) }
                if let live = discovery.currentDisplays().first(where: { $0.id == display.id }),
                   live.rotation == display.rotation, live.logicalSize == display.logicalSize {
                    verified = true
                    break
                }
            }
            guard verified else { throw DisplayConfigurationError.rotationFailed(displayID: display.id) }
            confirmed.insert(display.id)
        }
    }

    // MARK: - Transaction

    /// Serializes transactions. The flag is claimed atomically before any work
    /// is queued, so a concurrent caller fails fast rather than waiting.
    private func performTransaction<Result>(_ body: @escaping () throws -> Result) async throws -> Result {
        guard beginReconfiguration() else {
            throw DisplayConfigurationError.reconfigurationInProgress
        }
        defer { endReconfiguration() }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Result, Error>) in
            workQueue.async {
                do {
                    continuation.resume(returning: try body())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func commit(target: DisplaySnapshot, permanent: Bool) throws {
        guard GeometryValidator.validateSnapshot(target, currentDisplays: discovery.currentDisplays()) else {
            throw DisplayConfigurationError.snapshotStale
        }
        let targets = try target.displays.map { target in
            (
                displayID: target.id,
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

        guard verify(targets: targets, snapshot: target) else {
            log.error("Display configuration verification failed; the requested origins were not reached")
            throw DisplayConfigurationError.verificationFailed
        }

        log.notice(
            "Applied display arrangement: \(targets.map { $0.displayID }, privacy: .public) -> \(targets.map { "\($0.x),\($0.y)" }, privacy: .public)"
        )
    }

    /// Polls the live bounds for a short, bounded window. Never loops forever.
    private func verify(
        targets: [(displayID: CGDirectDisplayID, x: Int32, y: Int32)],
        snapshot: DisplaySnapshot
    ) -> Bool {
        for attempt in 0..<Self.verificationAttempts {
            if attempt > 0 {
                Thread.sleep(forTimeInterval: Self.verificationInterval)
            }

            let displays = discovery.currentDisplays()
            guard GeometryValidator.validateSnapshot(snapshot, currentDisplays: displays) else { return false }
            let originsMatch = targets.allSatisfy { target in
                guard let display = displays.first(where: { $0.id == target.displayID }) else {
                    return false
                }
                return abs(display.origin.x - CGFloat(target.x)) <= 1
                    && abs(display.origin.y - CGFloat(target.y)) <= 1
            }
            if originsMatch {
                return true
            }
        }
        return false
    }

    /// One best-effort rollback, only while every captured display still matches.
    private func attemptRollback(
        snapshot: DisplaySnapshot, permanent: Bool,
        rotationIDs: Set<CGDirectDisplayID>, unresolved: Set<CGDirectDisplayID>
    ) {
        let current = discovery.currentDisplays()
        guard GeometryValidator.validateSnapshot(snapshot, currentDisplays: current, allowingRotationChangesFor: rotationIDs) else {
            log.error("Skipping rollback: the displays are no longer in a restorable state")
            return
        }
        do {
            // Compensate every submitted request, including an unresolved
            // rotation whose old angle is still visible in the live inventory.
            let rotations = snapshot.displays.filter { rotationIDs.contains($0.id) }
            var submitted: Set<CGDirectDisplayID> = []
            var confirmed: Set<CGDirectDisplayID> = []
            try changeRotations(rotations, matching: snapshot, allowingRotationChangesFor: rotationIDs,
                                submitted: &submitted, confirmed: &confirmed)
            try commit(target: snapshot, permanent: permanent)
            if unresolved.isEmpty {
                log.notice("Verified rollback to the previous display arrangement")
            } else {
                // MonitorPanel has no completion/cancellation contract. An old
                // request could still arrive after the compensation appears done.
                log.error("Rollback requested; asynchronous rotation recovery remains unconfirmed")
            }
        } catch {
            log.error("Rollback failed: \(error.localizedDescription, privacy: .public)")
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
