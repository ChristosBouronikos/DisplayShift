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

/// Root content of the main application window.
struct MainWindowView: View {
    @ObservedObject var appState: AppState
    var openSettings: () -> Void = {}
    var quit: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var workspace: DisplayWorkspace = .single

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            TabView(selection: $workspace) {
                DisplayLayoutEditorView(appState: appState, workspace: .single)
                    .padding(14)
                    .tabItem { Text("Single External") }
                    .tag(DisplayWorkspace.single)

                DisplayLayoutEditorView(appState: appState, workspace: .multiple)
                    .padding(14)
                    .tabItem { Text("Multiple Externals") }
                    .tag(DisplayWorkspace.multiple)

                AboutView()
                    .tabItem { Text("About") }
                    .tag(DisplayWorkspace.about)
            }

            Divider()

            bottomRow
        }
        .padding(16)
        .frame(minWidth: 568, minHeight: 568)
        .onAppear { workspace = DisplayWorkspace.defaultTab(for: appState.displays) }
        .onChange(of: appState.displays.filter { $0.isActive && $0.isExternal }.count) { _ in
            if workspace != .about { workspace = DisplayWorkspace.defaultTab(for: appState.displays) }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: appState.displays)
    }

    // MARK: - Header

    private var header: some View {
        let info = ConnectionStatusInfo.info(for: appState.connectionState)
        return HStack(spacing: 10) {
            AppIconView(size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("DisplayShift by Bouronikos Christos")
                    .font(.title3)
                    .fontWeight(.semibold)
                HStack(spacing: 4) {
                    Circle()
                        .fill(info.tint)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text(info.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Status: \(info.title)"))
            }
            Spacer(minLength: 0)
            Text(appState.displayCountText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text(appState.displayCountText))
        }
    }

    // MARK: - Bottom row

    private var bottomRow: some View {
        HStack(spacing: 8) {
            Toggle(isOn: launchAtLoginBinding) {
                Text("Launch at Login")
                    .font(.caption)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .help("Open DisplayShift automatically when you log in")
            .accessibilityLabel(Text("Launch at Login"))

            Spacer(minLength: 4)

            Button {
                Task { @MainActor in await appState.undoLastChange() }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.uturn.backward")
                    if let key = undoShortcutLabel {
                        Text(key)
                            .font(.system(size: 9, weight: .regular, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
            }
            .disabled(!appState.canUndo)
            .help(undoHelp)
            .accessibilityLabel(Text(undoAccessibilityLabel))

            Button(action: openSettings) {
                Image(systemName: "gearshape")
            }
            .help("Open DisplayShift settings")
            .accessibilityLabel(Text("Settings"))

            Button {
                workspace = .about
            } label: {
                Image(systemName: "info.circle")
            }
            .help("About DisplayShift")
            .accessibilityLabel(Text("About DisplayShift"))

            Button(action: quit) {
                Image(systemName: "power")
            }
            .help("Quit DisplayShift")
            .accessibilityLabel(Text("Quit DisplayShift"))
        }
        .buttonStyle(.borderless)
    }

    // MARK: - Bindings and copy

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { appState.launchAtLogin },
            set: { appState.setLaunchAtLogin($0) }
        )
    }

    private var undoHelp: String {
        appState.lastSnapshot == nil
            ? "Nothing to undo yet"
            : "Restore the previous display arrangement"
    }

    private var undoShortcutLabel: String? {
        guard let shortcut = appState.preferences.shortcuts[.undoLast], shortcut.isEnabled else {
            return nil
        }
        return shortcut.localizedDescription
    }

    private var undoAccessibilityLabel: String {
        guard let key = undoShortcutLabel else {
            return "Undo last arrangement change"
        }
        return "Undo last arrangement change, \(key)"
    }
}

// init with defaults handled by memberwise? Need explicit init for defaults.
extension MainWindowView {
    // none
}
