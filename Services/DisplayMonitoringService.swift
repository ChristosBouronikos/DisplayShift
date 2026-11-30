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
import AppKit
import CoreGraphics
import os

/// Event-driven display monitoring. No polling: CoreGraphics reconfiguration
/// callbacks plus sleep/wake and screen-parameter notifications drive a
/// debounced refresh.
///
/// Public APIs used: `CGDisplayRegisterReconfigurationCallback` /
/// `CGDisplayRemoveReconfigurationCallback`, `NSWorkspace.willSleepNotification`,
/// `NSWorkspace.didWakeNotification` and
/// `NSApplication.didChangeScreenParametersNotification`.
///
/// A reconfiguration generates a burst of callbacks, so events are coalesced
/// for `debounce` seconds and then delivered once on the main actor with
/// freshly discovered displays. `start()` and `stop()` are idempotent and all
/// callbacks and observers are removed on `stop()` or `deinit`.
final class DisplayMonitoringService {
    private let discovery: DisplayProviding
    private let debounce: TimeInterval
    private let log = Logger(subsystem: "app.displayshift", category: "monitoring")

    /// Always invoked on the main actor.
    var onDisplaysChanged: (@MainActor ([DisplayInfo]) -> Void)?

    private let queue = DispatchQueue(label: "app.displayshift.monitoring")
    private let lock = NSLock()
    private var pendingDelivery: DispatchWorkItem?
    /// Identifies the newest event, including sleep and stop invalidation.
    private var deliveryGeneration: UInt64 = 0
    private var observerTokens: [NSObjectProtocol] = []
    private var running = false
    private var sleeping = false
    private var registered = false

    /// Keeps the CoreGraphics callback's `userInfo` alive for exactly as long as
    /// the callback is registered. CoreGraphics only stores the raw pointer, so
    /// the box is handed over with `passRetained` and released when the callback
    /// is removed.
    private var callbackPointer: UnsafeMutableRawPointer?

    /// Owned by `callbackPointer`; holds the service weakly so a callback that
    /// arrives during teardown never dereferences a freed service.
    private final class CallbackContext {
        weak var service: DisplayMonitoringService?

        init(service: DisplayMonitoringService) {
            self.service = service
        }
    }

    init(discovery: DisplayProviding, debounce: TimeInterval = 0.3) {
        self.discovery = discovery
        self.debounce = max(0, debounce)
    }

    deinit {
        stop()
    }

    // MARK: - Lifecycle

    func start() {
        lock.lock()
        guard !running else {
            lock.unlock()
            return
        }
        running = true
        sleeping = false
        lock.unlock()

        let pointer = Unmanaged.passRetained(CallbackContext(service: self)).toOpaque()
        let callbackError = CGDisplayRegisterReconfigurationCallback(
            Self.reconfigurationCallback,
            pointer
        )
        if callbackError == .success {
            lock.lock()
            registered = true
            callbackPointer = pointer
            lock.unlock()
        } else {
            // The registration failed, so no callback can be holding the box.
            Unmanaged<CallbackContext>.fromOpaque(pointer).release()
            log.error("CGDisplayRegisterReconfigurationCallback failed with CGError \(callbackError.rawValue, privacy: .public)")
        }

        let center = NotificationCenter.default
        let workspaceCenter = NSWorkspace.shared.notificationCenter

        let tokens = [
            center.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleDelivery()
            },
            workspaceCenter.addObserver(
                forName: NSWorkspace.willSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.handleWillSleep()
            },
            workspaceCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.handleDidWake()
            }
        ]

        lock.lock()
        observerTokens = tokens
        lock.unlock()
    }

    func stop() {
        lock.lock()
        // A previously failed callback removal must remain retryable even
        // when monitoring is no longer "running".
        guard running || registered else {
            lock.unlock()
            return
        }
        running = false
        deliveryGeneration &+= 1
        let tokens = observerTokens
        observerTokens = []
        let pending = pendingDelivery
        pendingDelivery = nil
        let shouldUnregister = registered
        let pointer = callbackPointer
        lock.unlock()

        pending?.cancel()

        if shouldUnregister, let pointer {
            let status = CGDisplayRemoveReconfigurationCallback(
                Self.reconfigurationCallback,
                pointer
            )
            if status == .success {
                lock.lock()
                if callbackPointer == pointer {
                    callbackPointer = nil
                    registered = false
                }
                lock.unlock()
                // Balances the `passRetained` made when the callback was registered.
                Unmanaged<CallbackContext>.fromOpaque(pointer).release()
            } else {
                // Keep the retained context and registration so a later
                // stop() can retry; freeing it now risks a use-after-free.
                log.error("CGDisplayRemoveReconfigurationCallback failed with CGError \(status.rawValue, privacy: .public)")
            }
        } else {
            lock.lock()
            registered = false
            lock.unlock()
        }

        let center = NotificationCenter.default
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for token in tokens {
            center.removeObserver(token)
            workspaceCenter.removeObserver(token)
        }
    }

    // MARK: - CoreGraphics callback

    private static let reconfigurationCallback: CGDisplayReconfigurationCallBack = { _, flags, userInfo in
        guard let userInfo else { return }
        // The display list is in flux at the beginning of a reconfiguration;
        // only react once CoreGraphics is done.
        guard !flags.contains(.beginConfigurationFlag) else { return }

        let context = Unmanaged<CallbackContext>.fromOpaque(userInfo).takeUnretainedValue()
        context.service?.handleReconfiguration()
    }

    private func handleReconfiguration() {
        lock.lock()
        let isRunning = running
        lock.unlock()
        guard isRunning else { return }
        scheduleDelivery()
    }

    // MARK: - Debouncing

    private func scheduleDelivery() {
        lock.lock()
        guard running && !sleeping else {
            lock.unlock()
            return
        }
        deliveryGeneration &+= 1
        let generation = deliveryGeneration
        let work = DispatchWorkItem { [weak self] in
            self?.deliver(generation: generation)
        }
        let previous = pendingDelivery
        pendingDelivery = work
        lock.unlock()

        previous?.cancel()
        queue.asyncAfter(deadline: .now() + debounce, execute: work)
    }

    private func deliver(generation: UInt64) {
        lock.lock()
        guard running && !sleeping && generation == deliveryGeneration else {
            lock.unlock()
            return
        }
        pendingDelivery = nil
        lock.unlock()

        let displays = discovery.currentDisplays()
        Task { @MainActor [weak self] in
            // A newer event, sleep or stop invalidates this hardware read.
            guard let self, self.isCurrentDelivery(generation) else { return }
            self.onDisplaysChanged?(displays)
        }
    }

    private func isCurrentDelivery(_ generation: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return running && !sleeping && generation == deliveryGeneration
    }

    private func handleWillSleep() {
        // Drop queued work: waking up always produces its own events.
        lock.lock()
        sleeping = true
        deliveryGeneration &+= 1
        let pending = pendingDelivery
        pendingDelivery = nil
        lock.unlock()
        pending?.cancel()
        log.notice("System is going to sleep; pausing display delivery")
    }

    private func handleDidWake() {
        lock.lock()
        sleeping = false
        lock.unlock()
        scheduleDelivery()
    }
}
