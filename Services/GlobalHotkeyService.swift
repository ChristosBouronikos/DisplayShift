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
import Carbon.HIToolbox
import os

/// Global keyboard shortcuts built on Carbon hot keys.
///
/// Public APIs used: `RegisterEventHotKey`, `UnregisterEventHotKey`,
/// `InstallEventHandler`, `RemoveEventHandler`, `GetApplicationEventTarget` and
/// `GetEventParameter`. No event taps, no accessibility permissions and no
/// keyboard listeners: Carbon delivers the hot-key event only when the
/// combination is pressed, regardless of the frontmost app.
///
/// `onAction` is always invoked on the main thread. `update(shortcuts:)` is
/// intended to be called from the main thread as well; registrations and the
/// event handler are torn down on update and in `deinit`.
final class GlobalHotkeyService: HotkeyManaging {
    /// Four-character signature ('DSHT') identifying this app's hot keys.
    private static let signature: OSType = 0x4453_4854

    private let log = Logger(subsystem: "app.displayshift", category: "hotkeys")
    private let lock = NSLock()

    var onAction: ((ShortcutAction) -> Void)?

    private var hotKeyRefs: [EventHotKeyRef] = []
    private var actionsByID: [UInt32: ShortcutAction] = [:]
    private var eventHandler: EventHandlerRef?
    private var callbackPointer: UnsafeMutableRawPointer?
    private var nextHotKeyID: UInt32 = 1

    /// `userData` for the installed event handler. Carbon only stores the raw
    /// pointer, so the service retains the box and releases the extra retain it
    /// handed to Carbon when the handler is removed.
    private final class CallbackContext {
        weak var service: GlobalHotkeyService?

        init(service: GlobalHotkeyService) {
            self.service = service
        }
    }

    deinit {
        unregisterAll()
        removeEventHandler()
    }

    // MARK: - Registration

    /// Replaces every registered shortcut. Disabled shortcuts are ignored.
    ///
    /// - Throws: `hotkeyConflict` before touching the system when two enabled
    ///   shortcuts share a key code and modifier mask;
    ///   `hotkeyRegistrationFailed` when macOS refuses a registration.
    func update(shortcuts: [ShortcutAction: KeyboardShortcut]) throws {
        if let conflict = Self.findDuplicates(in: shortcuts).first {
            let description = shortcuts[conflict]?.localizedDescription ?? conflict.rawValue
            throw DisplayConfigurationError.hotkeyConflict(description)
        }

        unregisterAll()

        let enabled = shortcuts.filter { $0.value.isEnabled }
        guard !enabled.isEmpty else {
            // No shortcut needs the handler; leave nothing installed.
            removeEventHandler()
            return
        }

        try installEventHandlerIfNeeded()

        for action in ShortcutAction.allCases {
            guard let shortcut = enabled[action] else { continue }

            let hotKeyID = EventHotKeyID(signature: Self.signature, id: nextHotKeyID)
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.keyCode,
                Self.carbonModifiers(for: shortcut.modifiers),
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &reference
            )

            guard status == noErr, let reference else {
                // Roll back every registration made in this pass so the app is
                // never left with a partially applied shortcut set.
                unregisterAll()
                removeEventHandler()
                log.error(
                    "RegisterEventHotKey failed for \(shortcut.localizedDescription, privacy: .public) with OSStatus \(status, privacy: .public)"
                )
                throw DisplayConfigurationError.hotkeyRegistrationFailed(shortcut.localizedDescription)
            }

            lock.lock()
            hotKeyRefs.append(reference)
            actionsByID[nextHotKeyID] = action
            lock.unlock()
            nextHotKeyID &+= 1
        }
    }

    private func installEventHandlerIfNeeded() throws {
        guard eventHandler == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var handler: EventHandlerRef?
        let pointer = Unmanaged.passRetained(CallbackContext(service: self)).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.eventHandlerCallback,
            1,
            &eventType,
            pointer,
            &handler
        )

        guard status == noErr, let handler else {
            // Nothing is installed, so the box has no reader.
            Unmanaged<CallbackContext>.fromOpaque(pointer).release()
            log.error("InstallEventHandler failed with OSStatus \(status, privacy: .public)")
            throw DisplayConfigurationError.hotkeyRegistrationFailed(
                "Could not install the global shortcut handler (OSStatus \(status))"
            )
        }
        eventHandler = handler
        callbackPointer = pointer
    }

    /// Removes the installed Carbon handler, if any, and releases the callback
    /// context it was holding.
    private func removeEventHandler() {
        if let eventHandler {
            let status = RemoveEventHandler(eventHandler)
            guard status == noErr else {
                // Carbon may still own the userData pointer; releasing it now
                // would leave a live callback pointing at freed memory.
                log.error("RemoveEventHandler failed with OSStatus \(status, privacy: .public)")
                return
            }
            self.eventHandler = nil
        }
        if let pointer = callbackPointer {
            Unmanaged<CallbackContext>.fromOpaque(pointer).release()
            callbackPointer = nil
        }
    }

    private func unregisterAll() {
        lock.lock()
        let references = hotKeyRefs
        hotKeyRefs = []
        actionsByID = [:]
        lock.unlock()

        for reference in references {
            UnregisterEventHotKey(reference)
        }
    }

    // MARK: - Event handling

    private static let eventHandlerCallback: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else {
            return OSStatus(eventNotHandledErr)
        }

        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr else {
            return OSStatus(eventNotHandledErr)
        }

        let context = Unmanaged<CallbackContext>.fromOpaque(userData).takeUnretainedValue()
        guard let service = context.service else {
            return OSStatus(eventNotHandledErr)
        }
        return service.handleHotKey(hotKeyID)
    }

    private func handleHotKey(_ hotKeyID: EventHotKeyID) -> OSStatus {
        guard hotKeyID.signature == Self.signature else {
            return OSStatus(eventNotHandledErr)
        }

        lock.lock()
        let action = actionsByID[hotKeyID.id]
        lock.unlock()

        guard let action else {
            return OSStatus(eventNotHandledErr)
        }

        deliver(action)
        return noErr
    }

    private func deliver(_ action: ShortcutAction) {
        if Thread.isMainThread {
            onAction?(action)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.onAction?(action)
            }
        }
    }

    // MARK: - Pure helpers

    /// Enabled shortcuts that share a key code and modifier mask with another
    /// enabled shortcut. Returned in `ShortcutAction.allCases` order.
    static func findDuplicates(in shortcuts: [ShortcutAction: KeyboardShortcut]) -> [ShortcutAction] {
        var counts: [UInt64: Int] = [:]
        for shortcut in shortcuts.values where shortcut.isEnabled {
            counts[Self.combinationKey(for: shortcut), default: 0] += 1
        }

        return ShortcutAction.allCases.filter { action in
            guard let shortcut = shortcuts[action], shortcut.isEnabled else { return false }
            return (counts[Self.combinationKey(for: shortcut)] ?? 0) > 1
        }
    }

    /// Maps the app's modifier mask onto the Carbon mask understood by
    /// `RegisterEventHotKey`, dropping unknown bits.
    static func carbonModifiers(for modifiers: UInt32) -> UInt32 {
        let supported = KeyboardShortcut.commandKey
            | KeyboardShortcut.shiftKey
            | KeyboardShortcut.optionKey
            | KeyboardShortcut.controlKey
        return modifiers & supported
    }

    private static func combinationKey(for shortcut: KeyboardShortcut) -> UInt64 {
        (UInt64(shortcut.keyCode) << 32) | UInt64(carbonModifiers(for: shortcut.modifiers))
    }
}
