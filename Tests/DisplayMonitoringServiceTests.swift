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
import AppKit
@testable import DisplayShift

final class DisplayMonitoringServiceTests: XCTestCase {
    @MainActor
    func testNewEventDiscardsAnAlreadyRunningRead() async {
        let started = expectation(description: "first read started")
        let latest = expectation(description: "latest display inventory delivered")
        let stale = expectation(description: "obsolete inventory must not be delivered")
        stale.isInverted = true
        let provider = BlockingProvider(started: started)
        let monitor = DisplayMonitoringService(discovery: provider, debounce: 0)
        monitor.onDisplaysChanged = { displays in
            if displays.first?.id == 2 { latest.fulfill() } else { stale.fulfill() }
        }
        monitor.start()
        defer { monitor.stop(); provider.release.signal() }
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        await fulfillment(of: [started], timeout: 2)
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        provider.release.signal()

        await fulfillment(of: [latest], timeout: 2)
        await fulfillment(of: [stale], timeout: 0.1)
    }

    @MainActor
    func testSleepDiscardsAnAlreadyRunningRead() async {
        let started = expectation(description: "read started")
        let delivery = expectation(description: "no inventory delivered after sleep")
        delivery.isInverted = true
        let provider = BlockingProvider(started: started)
        let monitor = DisplayMonitoringService(discovery: provider, debounce: 0)
        monitor.onDisplaysChanged = { _ in delivery.fulfill() }
        monitor.start()
        defer { monitor.stop(); provider.release.signal() }
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        await fulfillment(of: [started], timeout: 2)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        provider.release.signal()

        await fulfillment(of: [delivery], timeout: 0.2)
    }

    @MainActor
    func testScreenEventsAreIgnoredUntilWake() async {
        let sleepingDelivery = expectation(description: "no inventory while asleep")
        sleepingDelivery.isInverted = true
        let awakeDelivery = expectation(description: "wake refreshes inventory")
        let provider = MockDisplayProvider(displays: [])
        let monitor = DisplayMonitoringService(discovery: provider, debounce: 0)
        monitor.onDisplaysChanged = { _ in sleepingDelivery.fulfill() }
        monitor.start()
        defer { monitor.stop() }
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        await fulfillment(of: [sleepingDelivery], timeout: 0.2)
        XCTAssertEqual(provider.currentDisplaysCallCount, 0)

        monitor.onDisplaysChanged = { _ in awakeDelivery.fulfill() }
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        await fulfillment(of: [awakeDelivery], timeout: 2)
        XCTAssertGreaterThan(provider.currentDisplaysCallCount, 0)
    }

    private final class BlockingProvider: DisplayProviding {
        let release = DispatchSemaphore(value: 0)
        private let started: XCTestExpectation
        private let lock = NSLock()
        private var reads = 0

        init(started: XCTestExpectation) { self.started = started }

        func currentDisplays() -> [DisplayInfo] {
            lock.lock()
            reads += 1
            let read = reads
            lock.unlock()
            if read == 1 {
                started.fulfill()
                _ = release.wait(timeout: .now() + 5)
            }
            return [TestDisplays.make(id: read == 1 ? 1 : 2, size: CGSize(width: 800, height: 600), isBuiltIn: false)]
        }
    }
}
