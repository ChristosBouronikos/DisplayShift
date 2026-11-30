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

/// Root content of the menu bar popover.
struct MenuBarView: View {
    @ObservedObject var appState: AppState
    var openMainWindow: () -> Void
    var openSettings: () -> Void
    var quit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingAbout = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if appState.connectionState != .ready {
                DisplayStatusView(state: appState.connectionState)
            }

            previewSection

            Button("Open Display Layout Editor…", action: openMainWindow)

            ArrangementControlsView(appState: appState)

            PresetGridView(appState: appState)

            Divider()

            bottomRow
        }
        .padding(14)
        .frame(width: 320)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: appState.displays)
        .sheet(isPresented: $showingAbout) {
            AboutView()
                .frame(width: 420, height: 440)
                .padding(24)
        }
    }

    // MARK: - Header

    private var header: some View {
        let info = ConnectionStatusInfo.info(for: appState.connectionState)
        return HStack(spacing: 8) {
            AppIconView(size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text("DisplayShift by Bouronikos Christos")
                    .font(.headline)
                HStack(spacing: 4) {
                    Circle()
                        .fill(info.tint)
                        .frame(width: 6, height: 6)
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

    // MARK: - Preview

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Current arrangement")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if appState.isApplying || appState.pendingPreset != nil {
                    HStack(spacing: 4) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Applying…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Applying arrangement"))
                }
            }

            DisplayPreviewView(displays: appState.displays, height: 96)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .windowBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                // The preview exposes its own detailed summary label; keeping it
                // as an accessibility container lets that description through
                // instead of masking it with a generic one (§16.4).
                .accessibilityElement(children: .contain)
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
                showingAbout = true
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

    /// The configured Undo shortcut, matching how the other command buttons
    /// render theirs. `nil` when the shortcut is disabled or unset.
    private var undoShortcutLabel: String? {
        guard let shortcut = appState.preferences.shortcuts[.undoLast], shortcut.isEnabled else {
            return nil
        }
        return shortcut.localizedDescription
    }

    /// The visible key is hidden from VoiceOver, so its description is folded
    /// into the spoken label instead.
    private var undoAccessibilityLabel: String {
        guard let key = undoShortcutLabel else {
            return "Undo last arrangement change"
        }
        return "Undo last arrangement change, \(key)"
    }
}

/// App icon when the asset exists, otherwise the menu bar symbol.
struct AppIconView: View {
    var size: CGFloat = 26

    var body: some View {
        Group {
            if let icon = NSImage(named: "AppIcon") {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "rectangle.on.rectangle")
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.12)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
