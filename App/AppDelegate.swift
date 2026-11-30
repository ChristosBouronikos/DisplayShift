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

/// Application delegate. Owns the coordinator (created as a stored property so
/// the SwiftUI entry point can reach `appState` for the Settings scene) and
/// manages the main window and menu bar lifecycle.
///
/// The class is `@MainActor`: all delegate callbacks and the coordinator run
/// on the main actor.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    /// Shared state for the main window, Settings and menu bar.
    let coordinator = AppCoordinator()

    /// Owns the main application window shown on every launch.
    private var mainWindowCoordinator: MainWindowCoordinator?
    private var settingsWindowController: NSWindowController?

    // MARK: - NSApplicationDelegate

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        coordinator.openSettings = { [weak self] in
            self?.openSettings()
        }
        coordinator.openMainWindow = { [weak self] in self?.mainWindowCoordinator?.show() }
        coordinator.start()

        let mainWindowCoordinator = MainWindowCoordinator(
            appState: coordinator.appState,
            openSettings: { [weak self] in self?.openSettings() },
            quit: { NSApp.terminate(nil) }
        )
        self.mainWindowCoordinator = mainWindowCoordinator
        mainWindowCoordinator.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        settingsWindowController?.close()
        settingsWindowController = nil
        mainWindowCoordinator?.teardown()
        mainWindowCoordinator = nil
        coordinator.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            mainWindowCoordinator?.show()
        }
        return flag
    }

    // MARK: - Settings

    /// Own the Settings window explicitly: the legacy SwiftUI selector is a
    /// no-op on newer macOS releases for these manually hosted windows.
    func openSettings() {
        if settingsWindowController == nil {
            let hosting = NSHostingController(rootView: SettingsView(appState: coordinator.appState))
            let window = NSWindow(contentViewController: hosting)
            window.title = "DisplayShift Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 560, height: 480))
            window.center()
            settingsWindowController = NSWindowController(window: window)
        }
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
