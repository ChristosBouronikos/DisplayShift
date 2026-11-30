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

/// Compact native window shown when the display configuration is not ready
/// for arrangements. Reflects `AppState` live; auto-closes when ready.
struct ConnectionStatusWindowView: View {
    @ObservedObject var appState: AppState

    private var state: ConnectionState { appState.connectionState }

    private var status: (symbol: String, title: String, body: String) {
        switch state {
        case .builtInOnly:
            return (
                "display.trianglebadge.exclamationmark",
                "No external display connected",
                "Only the built-in display is active. Connect your external monitor to enable display arrangements."
            )
        case .externalOnly:
            return (
                "laptopcomputer",
                "Only an external display is active",
                "Open the MacBook lid to use both displays."
            )
        case .mirrored:
            return (
                "exclamationmark.triangle",
                "Mirrored displays are not supported",
                "Turn mirroring off in System Settings to use DisplayShift."
            )
        case .unsupportedMultipleDisplays:
            return (
                "display.2",
                "More than two displays connected",
                "DisplayShift supports one built-in plus one external display. Disconnect the extra display to enable arrangements."
            )
        case .error:
            return (
                "exclamationmark.triangle",
                "Display configuration error",
                "Check your displays and try again."
            )
        case .ready, .reconfiguring:
            return (
                "checkmark.circle",
                "Ready",
                "Both displays are connected and can be arranged."
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            statusBlock
                .accessibilityElement(children: .combine)

            Text("DisplayShift normally lives in the menu bar (two-monitor icon at the top right). Arrangement controls are disabled while this state persists.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button("Check Again") {
                    Task { await appState.refreshDisplays() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Check display connection again")

                Button("Quit DisplayShift") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Quit DisplayShift")
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private var header: some View {
        HStack(spacing: 10) {
            AppIconView(size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("DisplayShift")
                    .font(.headline)
                Text("Display arrangement for two monitors")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var statusBlock: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: status.symbol)
                .font(.title2)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(status.title)
                    .font(.body)
                    .fontWeight(.semibold)
                Text(status.body)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .accessibilityLabel("\(status.title). \(status.body)")
    }
}