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

import SwiftUI
import AppKit

/// Human-facing copy for shortcut actions.
enum ShortcutPresentation {
    static func title(for action: ShortcutAction) -> String {
        switch action {
        case .toggleArrangement: return "Toggle Arrangement"
        case .swapDisplays: return "Swap Displays"
        case .applyHorizontal: return "Apply Horizontal"
        case .applyVertical: return "Apply Vertical"
        case .undoLast: return "Undo Last Change"
        }
    }

    static func subtitle(for action: ShortcutAction) -> String {
        switch action {
        case .toggleArrangement: return "Switches between horizontal and vertical."
        case .swapDisplays: return "Reverses the two displays' positions."
        case .applyHorizontal: return "Applies the preferred horizontal preset."
        case .applyVertical: return "Applies the preferred vertical preset."
        case .undoLast: return "Restores the previous arrangement."
        }
    }
}

/// Shortcut editor with a local event monitor that only captures keys while
/// this window is focused.
struct ShortcutSettingsView: View {
    @ObservedObject var appState: AppState

    @State private var draft: [ShortcutAction: KeyboardShortcut] = [:]
    @State private var recordingAction: ShortcutAction?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(ShortcutAction.allCases) { action in
                        row(for: action)
                        Divider()
                    }

                    if !conflictingActions.isEmpty {
                        InlineErrorMessage(text: conflictMessage)
                            .padding(.vertical, 8)
                    } else if let error = appState.lastError {
                        InlineErrorMessage(text: error)
                            .padding(.vertical, 8)
                    }

                    Text("Shortcuts work system-wide while DisplayShift is running. Recording captures keys only while this window is focused.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 8)
                }
                .padding(.horizontal, 16)
            }

            Divider()
            footer
        }
        .onAppear {
            draft = appState.preferences.shortcuts
        }
        .onChange(of: appState.preferences.shortcuts) { newValue in
            if recordingAction == nil {
                draft = newValue
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    // MARK: - Row

    private func row(for action: ShortcutAction) -> some View {
        let shortcut = draft[action] ?? ShortcutAction.defaults[action]
        let hasConflict = conflictingActions.contains(action)
        let isRecording = recordingAction == action

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ShortcutPresentation.title(for: action))
                        .font(.callout)
                    Text(ShortcutPresentation.subtitle(for: action))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 176, alignment: .leading)

                Text(recordingAction == action
                     ? "Press keys…"
                     : (shortcut?.localizedDescription ?? "Not set"))
                    .font(.system(.body, design: .monospaced))
                    .frame(minWidth: 82, alignment: .leading)
                    .accessibilityLabel(Text(recordingAction == action
                                             ? "Recording, press a key combination"
                                             : "Current shortcut \(shortcut?.localizedDescription ?? "none")"))

                Toggle("Enabled", isOn: enabledBinding(for: action))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .accessibilityLabel(Text("Enable shortcut for \(ShortcutPresentation.title(for: action))"))

                Button(recordingAction == action ? "Cancel" : "Record") {
                    if recordingAction == action {
                        stopRecording()
                    } else {
                        startRecording(action)
                    }
                }
                .controlSize(.small)
                .help(isRecording
                      ? "Cancel shortcut recording for \(ShortcutPresentation.title(for: action))"
                      : "Record a new shortcut for \(ShortcutPresentation.title(for: action))")
                .accessibilityLabel(Text(isRecording
                                         ? "Cancel shortcut recording for \(ShortcutPresentation.title(for: action))"
                                         : "Record a new shortcut for \(ShortcutPresentation.title(for: action))"))

                Button {
                    resetRow(action)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .controlSize(.small)
                .help("Reset \(ShortcutPresentation.title(for: action)) to its default shortcut")
                .accessibilityLabel(Text("Reset \(ShortcutPresentation.title(for: action)) to its default shortcut"))

                Spacer(minLength: 0)
            }

            if hasConflict {
                InlineErrorMessage(text: conflictText(for: action))
            }
        }
        .padding(.vertical, 7)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Text(statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            Button("Restore Defaults") {
                draft = ShortcutAction.defaults
            }
            .disabled(draft == ShortcutAction.defaults)
            .accessibilityLabel(Text("Restore default shortcuts"))

            Button("Apply") {
                appState.applyShortcuts(draft)
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canApply)
            .accessibilityLabel(Text("Apply shortcut changes"))
            .accessibilityHint(Text(canApply ? "" : applyDisabledReason))
        }
        .padding(12)
    }

    private var statusText: String {
        if recordingAction != nil {
            return "Press the key combination now. Press Escape to cancel."
        }
        if !conflictingActions.isEmpty {
            return "Resolve duplicate shortcuts before applying."
        }
        return "Shortcuts appear next to their commands in the menu bar popover."
    }

    private var canApply: Bool {
        conflictingActions.isEmpty && !draft.isEmpty && draft != appState.preferences.shortcuts
    }

    private var applyDisabledReason: String {
        if !conflictingActions.isEmpty { return "Duplicate shortcuts must be resolved first." }
        return "No changes to apply."
    }

    // MARK: - Bindings

    private func enabledBinding(for action: ShortcutAction) -> Binding<Bool> {
        Binding(
            get: { draft[action]?.isEnabled ?? ShortcutAction.defaults[action]?.isEnabled ?? true },
            set: { newValue in
                guard var shortcut = draft[action] ?? ShortcutAction.defaults[action] else { return }
                shortcut.isEnabled = newValue
                draft[action] = shortcut
            }
        )
    }

    // MARK: - Editing

    private func resetRow(_ action: ShortcutAction) {
        draft[action] = ShortcutAction.defaults[action]
    }

    private var conflictingActions: Set<ShortcutAction> {
        var groups: [String: [ShortcutAction]] = [:]
        for action in ShortcutAction.allCases {
            guard let shortcut = draft[action], shortcut.isEnabled else { continue }
            groups["\(shortcut.keyCode)-\(shortcut.modifiers)", default: []].append(action)
        }
        var result = Set<ShortcutAction>()
        for actions in groups.values where actions.count > 1 {
            result.formUnion(actions)
        }
        return result
    }

    private var conflictMessage: String {
        let descriptions = conflictingActions
            .compactMap { draft[$0]?.localizedDescription }
            .sorted()
        let joined = descriptions.joined(separator: ", ")
        return DisplayConfigurationError.hotkeyConflict(joined).errorDescription
            ?? "Two actions use the same shortcut."
    }

    private func conflictText(for action: ShortcutAction) -> String {
        let others = conflictingActions
            .filter { $0 != action }
            .map { ShortcutPresentation.title(for: $0) }
            .sorted()
        guard !others.isEmpty, let shortcut = draft[action]?.localizedDescription else {
            return "This shortcut is used more than once."
        }
        return "\(shortcut) is also assigned to \(others.joined(separator: ", "))."
    }

    // MARK: - Recording

    private func startRecording(_ action: ShortcutAction) {
        stopRecording()
        recordingAction = action
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            if event.keyCode == 53 { // Escape
                stopRecording()
                return nil
            }

            let modifiers = carbonModifiers(from: event.modifierFlags)
            // Require at least one of Command, Option or Control; Shift alone is
            // not a usable global shortcut.
            guard modifiers & ~KeyboardShortcut.shiftKey != 0 else {
                NSSound.beep()
                return nil
            }

            draft[action] = KeyboardShortcut(
                keyCode: UInt32(event.keyCode),
                modifiers: modifiers,
                isEnabled: true
            )
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        recordingAction = nil
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let flags = flags.intersection(.deviceIndependentFlagsMask)
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= KeyboardShortcut.controlKey }
        if flags.contains(.option) { modifiers |= KeyboardShortcut.optionKey }
        if flags.contains(.shift) { modifiers |= KeyboardShortcut.shiftKey }
        if flags.contains(.command) { modifiers |= KeyboardShortcut.commandKey }
        return modifiers
    }
}
