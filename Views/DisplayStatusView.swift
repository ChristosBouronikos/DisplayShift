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

/// Shared, non-color-only presentation for the connection state.
///
/// The status is always conveyed by text (and an SF Symbol); the tint is a
/// redundant cue only.
struct ConnectionStatusInfo {
    enum Severity {
        case ready
        case warning
        case error
    }

    let title: String
    let detail: String
    let symbolName: String
    let severity: Severity

    static func info(for state: ConnectionState) -> ConnectionStatusInfo {
        switch state {
        case .ready:
            return ConnectionStatusInfo(
                title: "Ready",
                detail: "Both displays are connected and can be arranged.",
                symbolName: "checkmark.circle",
                severity: .ready
            )
        case .builtInOnly:
            return ConnectionStatusInfo(
                title: "No external monitor",
                detail: "Connect an external display to enable arrangements.",
                symbolName: "display",
                severity: .warning
            )
        case .externalOnly:
            return ConnectionStatusInfo(
                title: "Built-in display unavailable",
                detail: "Only an external display is connected. Open the MacBook lid to use both displays.",
                symbolName: "laptopcomputer",
                severity: .warning
            )
        case .mirrored:
            return ConnectionStatusInfo(
                title: "Displays are mirrored",
                detail: "Mirrored displays are not supported. Turn off mirroring in System Settings › Displays.",
                symbolName: "exclamationmark.triangle",
                severity: .warning
            )
        case .unsupportedMultipleDisplays:
            return ConnectionStatusInfo(
                title: "More than two displays",
                detail: "DisplayShift supports the built-in display and one external monitor. Disconnect the extra display to arrange them.",
                symbolName: "display.2",
                severity: .warning
            )
        case .reconfiguring:
            return ConnectionStatusInfo(
                title: "Updating displays",
                detail: "macOS is reconfiguring the displays. This usually takes a moment.",
                symbolName: "arrow.triangle.2.circlepath",
                severity: .warning
            )
        case .error:
            return ConnectionStatusInfo(
                title: "Display error",
                detail: "DisplayShift could not read the display configuration. Try reconnecting the external display.",
                symbolName: "exclamationmark.triangle",
                severity: .error
            )
        }
    }

    var tint: Color {
        switch severity {
        case .ready: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }
}

/// Explains why arrangements are unavailable, with a plain-language suggestion.
struct DisplayStatusView: View {
    let state: ConnectionState

    var body: some View {
        if state != .ready {
            let info = ConnectionStatusInfo.info(for: state)
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: info.symbolName)
                    .font(.caption)
                    .foregroundStyle(info.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title)
                        .font(.caption)
                        .fontWeight(.medium)
                    Text(info.detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(info.title). \(info.detail)"))
        }
    }
}

/// Errors are rendered as text with a symbol — never as color alone.
struct InlineErrorMessage: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Error. \(text)"))
    }
}

/// Confirmation shown after a successful change when the preference is enabled.
struct InlineConfirmationMessage: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Confirmed. \(text)"))
    }
}
