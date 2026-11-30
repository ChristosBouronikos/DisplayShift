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

import AppKit
import SwiftUI
import Combine

/// Owns the native status window that reports an unsupported display state.
/// Opens on non-ready settled states, closes when ready returns.
@MainActor
final class StatusWindowCoordinator: NSObject, NSWindowDelegate {

    private let appState: AppState
    private var window: NSWindow?
    private var hostingController: NSHostingController<ConnectionStatusWindowView>?
    private var cancellables: Set<AnyCancellable> = []
    private var lastShownState: ConnectionState?

    init(appState: AppState) {
        self.appState = appState
        super.init()
    }

    func observe() {
        appState.$connectionState
            .sink { [weak self] state in
                self?.handleState(state)
            }
            .store(in: &cancellables)
    }

    func teardown() {
        cancellables.removeAll()
        closeWindow()
    }

    private func handleState(_ state: ConnectionState) {
        if state == .reconfiguring { return }
        if state == .ready {
            closeWindow()
            return
        }
        // Non-ready settled state.
        if window?.isVisible == true && lastShownState == state {
            return
        }
        openWindow()
        lastShownState = state
    }

    private func openWindow() {
        if window == nil {
            let view = ConnectionStatusWindowView(appState: appState)
            let hosting = NSHostingController(rootView: view)
            self.hostingController = hosting

            hosting.view.frame = NSRect(x: 0, y: 0, width: 360, height: 100)
            hosting.view.layoutSubtreeIfNeeded()
            let fitting = hosting.view.fittingSize
            let height = fitting.height > 0 ? fitting.height : 400

            let w = NSWindow(contentViewController: hosting)
            w.title = "DisplayShift"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(NSSize(width: 360, height: height))
            w.center()
            self.window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func closeWindow() {
        window?.close()
        window = nil
        hostingController = nil
        lastShownState = nil
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        window = nil
        hostingController = nil
        lastShownState = nil
    }

    deinit {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                self.teardown()
            }
        }
    }
}