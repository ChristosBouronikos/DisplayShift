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
import os

/// Owns the main application window that shows DisplayShift's controls and
/// current status. Created on launch and reopened when the Dock icon is
/// clicked while no windows are visible.
@MainActor
final class MainWindowCoordinator {

    private let appState: AppState
    private let openSettings: () -> Void
    private let quit: () -> Void

    private var window: NSWindow?
    private var hostingController: NSHostingController<MainWindowView>?

    private let log = Logger(subsystem: "app.displayshift", category: "mainwindow")

    init(
        appState: AppState,
        openSettings: @escaping () -> Void = {},
        quit: @escaping () -> Void = {}
    ) {
        self.appState = appState
        self.openSettings = openSettings
        self.quit = quit
    }

    func show() {
        if window == nil {
            let view = MainWindowView(
                appState: appState,
                openSettings: openSettings,
                quit: quit
            )
            let hosting = NSHostingController(rootView: view)
            self.hostingController = hosting

            let w = NSWindow(contentViewController: hosting)
            w.title = "DisplayShift by Bouronikos Christos"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.isReleasedWhenClosed = false
            w.delegate = nil
            w.setContentSize(NSSize(width: 660, height: 660))
            w.contentMinSize = NSSize(width: 600, height: 600)
            w.center()
            self.window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        log.info("Main window shown")
    }

    func close() {
        window?.close()
    }

    func teardown() {
        close()
        window = nil
        hostingController = nil
    }

    deinit {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                self.teardown()
            }
        }
    }
}
