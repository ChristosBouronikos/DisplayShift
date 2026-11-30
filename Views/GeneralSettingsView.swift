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

struct GeneralSettingsView: View {
    @ObservedObject var appState: AppState
    @State private var confirmingRestore = false

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: launchAtLoginBinding)
                    .accessibilityLabel(Text("Launch DisplayShift at login"))
                Text("DisplayShift starts in the menu bar when you log in.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Behavior") {
                Toggle("Show arrangement-change confirmation", isOn: showConfirmationBinding)
                Toggle("Menu bar icon click toggles arrangement", isOn: directClickBinding)
                Text("When on, a left-click applies the toggle arrangement immediately. Right-click or Control-click opens this menu.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Remember last used display positions", isOn: rememberLastUsedBinding)
                Text("The Toggle and Horizontal/Vertical commands reuse the last arrangement you applied in each orientation.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Keep changes for this session only", isOn: sessionOnlyBinding)
                Text("When on, arrangements are applied without saving a permanent display configuration. macOS may restore its own layout after the displays reconnect.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Restore Defaults…") {
                    confirmingRestore = true
                }
                .accessibilityLabel(Text("Restore all settings to their defaults"))
            } footer: {
                Text("Restoring defaults resets preferences and shortcuts. It does not change the current display arrangement.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let error = appState.lastError {
                Section {
                    InlineErrorMessage(text: error)
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            "Restore all settings to their defaults?",
            isPresented: $confirmingRestore
        ) {
            Button("Restore Defaults", role: .destructive) {
                appState.restoreDefaultPreferences()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Preferences and keyboard shortcuts return to their factory values. Your current display arrangement is not changed.")
        }
    }

    // MARK: - Bindings

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { appState.launchAtLogin },
            set: { appState.setLaunchAtLogin($0) }
        )
    }

    private var showConfirmationBinding: Binding<Bool> {
        Binding(
            get: { appState.preferences.showConfirmation },
            set: { appState.setShowConfirmation($0) }
        )
    }

    private var directClickBinding: Binding<Bool> {
        Binding(
            get: { appState.preferences.directClickMode },
            set: { appState.setDirectClickMode($0) }
        )
    }

    private var rememberLastUsedBinding: Binding<Bool> {
        Binding(
            get: { appState.preferences.rememberLastUsed },
            set: { appState.setRememberLastUsed($0) }
        )
    }

    private var sessionOnlyBinding: Binding<Bool> {
        Binding(
            get: { !appState.preferences.permanentConfiguration },
            set: { appState.setPermanentConfiguration(!$0) }
        )
    }
}
