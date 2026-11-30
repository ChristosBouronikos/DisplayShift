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

/// Owns the menu bar status item and its popover.
///
/// Left-click opens the popover; when "direct click" mode is enabled in
/// preferences, a plain left-click applies the toggle target immediately and
/// only a right-click (or Control-click) opens the popover. The preference is
/// re-read from `AppState` on every click, so flipping it in Settings takes
/// effect without restart.
@MainActor
final class StatusItemCoordinator: NSObject {

    private let appState: AppState
    private let openSettings: () -> Void
    private let openMainWindow: () -> Void
    private let quit: () -> Void
    private let log = Logger(subsystem: "app.displayshift", category: "menubar")

    private var statusItem: NSStatusItem?
    private let popover = NSPopover()

    // MARK: - Init

    init(appState: AppState, openMainWindow: @escaping () -> Void, openSettings: @escaping () -> Void, quit: @escaping () -> Void) {
        self.appState = appState
        self.openSettings = openSettings
        self.openMainWindow = openMainWindow
        self.quit = quit
        super.init()

        popover.behavior = .transient
        // Reduce Motion (§15.6/§16.8): suppress the popover slide animation when
        // the system asks for less motion. Re-checked on every open below.
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let hosting = NSHostingController(
            rootView: MenuBarView(
                appState: appState,
                openMainWindow: { [weak self] in
                    self?.popover.performClose(nil)
                    self?.openMainWindow()
                },
                openSettings: openSettings,
                quit: quit
            )
        )
        popover.contentViewController = hosting
        popover.contentSize = Self.contentSize(for: hosting)
    }

    // MARK: - Installation

    /// Creates the status item. Safe to call repeatedly; only the first call
    /// has an effect. `remove()` undoes it.
    func install() {
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // No autosaveName: on recent macOS versions an autosaved item becomes
        // a customizable "Menu Bar Agent" and can default to hidden in
        // Control Center. Without one, the icon is always in the menu bar.
        // (The user can still hide it with Command-drag if they want.)

        guard let button = item.button else {
            NSStatusBar.system.removeStatusItem(item)
            return
        }

        if let image = NSImage(
            systemSymbolName: "rectangle.on.rectangle",
            accessibilityDescription: "DisplayShift"
        ) {
            image.isTemplate = true
            button.image = image
        } else {
            button.title = "⇄"
        }

        button.target = self
        button.action = #selector(statusItemClicked(_:))
        // Deliver both mouse kinds so right-click can be distinguished.
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        statusItem = item
        log.notice(
            "Status item installed: length=\(item.length, privacy: .public) image=\(button.image != nil ? "yes" : "no", privacy: .public) title=\(button.title, privacy: .public)"
        )
    }

    func remove() {
        popover.performClose(nil)
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
        }
        statusItem = nil
    }

    // MARK: - Click handling

    @objc private func statusItemClicked(_ sender: Any) {
        let event = NSApp.currentEvent
        let secondary = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) ?? false)

        if appState.preferences.directClickMode && !secondary {
            // Fire-and-forget: the concurrency guard in AppState drops
            // overlapping presses, and errors surface in the popover/status.
            Task { [appState] in
                await appState.toggleArrangement()
            }
            return
        }

        togglePopover()
    }

    private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        // Re-read Reduce Motion on each open so toggling it in System Settings
        // takes effect without relaunching.
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // Content can grow (error/confirmation text) after the popover was
        // created — re-measure on every open so nothing gets clipped.
        if let hosting = popover.contentViewController as? NSHostingController<MenuBarView> {
            popover.contentSize = Self.contentSize(for: hosting)
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    // MARK: - Sizing

    /// Size the popover from the SwiftUI content's ideal size, with sane
    /// fallbacks in case AppKit has not measured it yet. The width is clamped
    /// to the spec's 320–360 pt band so localization growth cannot overflow.
    private static func contentSize(for hosting: NSHostingController<MenuBarView>) -> NSSize {
        let fitting = hosting.view.fittingSize
        return NSSize(
            width: min(360, max(320, fitting.width)),
            height: max(320, fitting.height)
        )
    }
}
