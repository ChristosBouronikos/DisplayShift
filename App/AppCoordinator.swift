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
import Combine
import os

/// The composition root: builds the concrete service graph and wires it into
/// `AppState`, the global hotkeys, the display monitor and the menu bar item.
///
/// Concrete service types are created only here; everything downstream sees
/// protocols. `start()` activates the runtime (monitoring, hotkeys, status
/// item, first display read) and `stop()` tears it down again — both are
/// idempotent-safe for a single application lifecycle.
@MainActor
final class AppCoordinator: ObservableObject {

    // MARK: - Exposed state

    let appState: AppState

    // MARK: - Services

    private let discovery: DisplayDiscoveryService
    private let configuration: DisplayConfigurationService
    private let monitoring: DisplayMonitoringService
    private let hotkeys: GlobalHotkeyService
    private let preferences: PreferencesService
    private let loginItem: LaunchAtLoginService
    private let diagnostics: DiagnosticsService

    // MARK: - Wiring

    private var statusItem: StatusItemCoordinator?
    private var cancellables: Set<AnyCancellable> = []

    /// Opens the SwiftUI Settings window. Installed by the app delegate
    /// because the `Settings` scene lives in the app entry point.
    var openSettings: (() -> Void)?
    var openMainWindow: (() -> Void)?

    // MARK: - Init

    init() {
        let discovery = DisplayDiscoveryService()
        let configuration = DisplayConfigurationService(discovery: discovery)
        let monitoring = DisplayMonitoringService(discovery: discovery)
        let hotkeys = GlobalHotkeyService()
        let preferences = PreferencesService()
        let loginItem = LaunchAtLoginService()

        // `DiagnosticsService` is built before `AppState`, so its state text
        // goes through a late-bound bridge filled in once the state exists.
        let bridge = DiagnosticStateBridge()
        let diagnostics = DiagnosticsService(
            discovery: { [weak discovery] in discovery?.currentDisplays() ?? [] },
            preferences: { [weak preferences] in preferences?.preferences ?? .restoreDefaults },
            stateText: { bridge.stateText() }
        )

        let appState = AppState(
            discovery: discovery,
            applier: configuration,
            restorer: configuration,
            prefs: preferences,
            loginItem: loginItem,
            diagnostics: diagnostics,
            connectionStateResolver: DisplayDiscoveryService.connectionState
        )
        bridge.stateText = { [weak appState] in
            guard let appState else { return "unavailable" }
            // DiagnosticsService only reports on the main thread (it is driven
            // from the UI), so trusting the main actor here is correct.
            return MainActor.assumeIsolated {
                appState.diagnosticStateSummary
            }
        }

        self.discovery = discovery
        self.configuration = configuration
        self.monitoring = monitoring
        self.hotkeys = hotkeys
        self.preferences = preferences
        self.loginItem = loginItem
        self.diagnostics = diagnostics
        self.appState = appState

        wiring()
    }

    /// All observable wiring, kept in one place.
    private func wiring() {
        // Display changes: the monitor already delivers on the main actor.
        monitoring.onDisplaysChanged = { [weak self] displays in
            self?.appState.refreshDisplays(displays)
        }

        // Global hotkeys: the service guarantees main-thread delivery; hop
        // through a main-actor task so the async commands can run.
        hotkeys.onAction = { [weak self] action in
            guard let self else { return }
            Task { @MainActor in
                await self.perform(action)
            }
        }

        // Re-register shortcuts whenever preferences' shortcuts change.
        appState.onShortcutsChanged = { [weak self] in
            self?.registerHotkeys()
        }
    }

    // MARK: - Lifecycle

    func start() {
        monitoring.start()
        registerHotkeys()
        installStatusItem()
        Task { [weak self] in
            guard let self else { return }
            await self.appState.refreshDisplays()
            let state = self.appState
            let names = state.displays.map(\.name).joined(separator: ", ")
            log.info(
                "Displays: \(state.displays.count, privacy: .public) — \(names, privacy: .public), arrangement: \(state.detectedArrangement.rawValue, privacy: .public), state: \(state.connectionState.rawValue, privacy: .public)"
            )
        }
        log.notice("Coordinator started")
    }

    func stop() {
        monitoring.stop()
        hotkeys.onAction = nil
        // GlobalHotkeyService unregisters its Carbon hot keys and event
        // handler in deinit; the coordinator lives for the app's lifetime, so
        // this is the last stop before process exit.
        statusItem?.remove()
        statusItem = nil
        // Preferences persist on every mutation (PreferencesService), so there
        // is no separate save step left to run here.
        log.notice("Coordinator stopped")
    }

    // MARK: - Hotkeys

    private func perform(_ action: ShortcutAction) async {
        switch action {
        case .toggleArrangement:
            await appState.toggleArrangement()
        case .swapDisplays:
            await appState.swapDisplays()
        case .applyHorizontal:
            await appState.applyHorizontal()
        case .applyVertical:
            await appState.applyVertical()
        case .undoLast:
            await appState.undoLastChange()
        }
    }

    private func registerHotkeys() {
        do {
            let shortcuts = appState.preferences.shortcuts
            try hotkeys.update(shortcuts: shortcuts)
            let registered = shortcuts.values.filter(\.isEnabled).count
            log.info("Registered \(registered, privacy: .public) shortcut(s)")
        } catch {
            // `hotkeyConflict` / `hotkeyRegistrationFailed` surface as a
            // user-presentable message; arrangements keep working from the UI.
            appState.present(error)
            log.info("Hotkey registration failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Menu bar

    private func installStatusItem() {
        guard statusItem == nil else { return }
        let item = StatusItemCoordinator(
            appState: appState,
            openMainWindow: { [weak self] in self?.openMainWindow?() },
            openSettings: { [weak self] in
                if let open = self?.openSettings { open() }
            },
            quit: { NSApp.terminate(nil) }
        )
        item.install()
        statusItem = item
    }

    private let log = Logger(subsystem: "app.displayshift", category: "coordinator")
}

/// Bridges `DiagnosticsService` (created before `AppState`) to the state
/// summary that only exists after the state is built.
private final class DiagnosticStateBridge {
    var stateText: () -> String = { "unavailable" }
}
