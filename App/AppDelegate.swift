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

/// Application delegate. Owns the coordinator (created as a stored property so
/// the SwiftUI entry point can reach `appState` for the Settings scene) and
/// manages the accessory lifecycle.
///
/// The class is `@MainActor`: all delegate callbacks and the coordinator run
/// on the main actor.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    /// Set by `applicationDidFinishLaunching` so the menu bar's gear button
    /// opens the SwiftUI `Settings` scene through AppKit.
    let coordinator = AppCoordinator()

    /// Owns the visible status window for unsupported display states.
    private var statusWindowCoordinator: StatusWindowCoordinator?

    /// Owns the main application window shown on every launch.
    private var mainWindowCoordinator: MainWindowCoordinator?

    // MARK: - NSApplicationDelegate

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        coordinator.openSettings = { [weak self] in
            self?.openSettings()
        }
        coordinator.start()

        let statusWindowCoordinator = StatusWindowCoordinator(appState: coordinator.appState)
        statusWindowCoordinator.observe()
        self.statusWindowCoordinator = statusWindowCoordinator

        let mainWindowCoordinator = MainWindowCoordinator(
            appState: coordinator.appState,
            openSettings: { [weak self] in self?.openSettings() },
            quit: { NSApp.terminate(nil) }
        )
        self.mainWindowCoordinator = mainWindowCoordinator
        mainWindowCoordinator.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        mainWindowCoordinator?.teardown()
        mainWindowCoordinator = nil
        statusWindowCoordinator?.teardown()
        statusWindowCoordinator = nil
        coordinator.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            mainWindowCoordinator?.show()
        }
        return flag
    }

    // MARK: - Settings

    /// Opens the SwiftUI `Settings` window. `showSettingsWindow:` is the
    /// AppKit action the SwiftUI `Settings` scene installs; it is a
    /// private-by-name selector, so it is spelled out here.
    func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }
}
