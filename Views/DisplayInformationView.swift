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

struct DisplayInformationView: View {
    @ObservedObject var appState: AppState
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if appState.displays.isEmpty {
                        Text("No displays detected.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.top, 12)
                    } else {
                        ForEach(appState.displays) { display in
                            card(for: display)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack(spacing: 10) {
                Button {
                    Task { @MainActor in await appState.refreshDisplays() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .accessibilityLabel(Text("Refresh display information"))

                Spacer(minLength: 0)

                Button {
                    appState.copyDiagnosticReport()
                    showCopiedFeedback()
                } label: {
                    Label(copied ? "Copied" : "Copy Diagnostic Report",
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .accessibilityLabel(Text("Copy diagnostic report to the clipboard"))
            }
            .padding(12)
        }
    }

    // MARK: - Card

    private func card(for display: DisplayInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(display.name.isEmpty
                     ? (display.isBuiltIn ? "Built-in Display" : "External Display")
                     : display.name)
                    .font(.headline)
                Spacer(minLength: 0)
                badge(display.isBuiltIn ? "Built-in" : "External")
                badge(display.isPrimary ? "Primary" : "Secondary")
                if display.isMirrored {
                    badge("Mirrored")
                }
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                infoRow("Logical resolution", resolutionText(display.logicalSize, unit: "points"))
                infoRow("Pixel resolution", display.pixelSize.map { resolutionText($0, unit: "pixels") } ?? "Unknown")
                infoRow("Refresh rate", display.refreshRate.map { String(format: "%.0f Hz", $0) } ?? "Unknown")
                infoRow("Position", "x \(Int(display.origin.x.rounded())), y \(Int(display.origin.y.rounded()))")
                infoRow("Scaling", display.scalingDescription ?? "Unknown")
                infoRow("Rotation", String(format: "%.0f°", display.rotation))
                infoRow("Display ID", "\(display.id)")
            }
            .font(.caption)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(accessibilitySummary(for: display)))
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.leading)
            Text(value)
                .textSelection(.enabled)
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                Capsule().fill(Color(nsColor: .windowBackgroundColor))
            )
            .overlay(
                Capsule().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )
    }

    private func resolutionText(_ size: CGSize, unit: String) -> String {
        "\(Int(size.width.rounded())) × \(Int(size.height.rounded())) \(unit)"
    }

    private func accessibilitySummary(for display: DisplayInfo) -> String {
        var parts: [String] = []
        parts.append(display.isBuiltIn ? "Built-in display" : "External display")
        if !display.name.isEmpty { parts.append(display.name) }
        parts.append(display.isPrimary ? "primary" : "secondary")
        parts.append(resolutionText(display.logicalSize, unit: "points"))
        if let pixels = display.pixelSize {
            parts.append(resolutionText(pixels, unit: "pixels"))
        }
        if let rate = display.refreshRate {
            parts.append(String(format: "%.0f hertz", rate))
        }
        return parts.joined(separator: ", ")
    }

    private func showCopiedFeedback() {
        copied = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copied = false
        }
    }
}
