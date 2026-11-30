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

/// The 2×2 preset grid. Each cell shows a scaled diagram of the preset, its
/// name, and whether it is the current or preferred arrangement.
struct PresetGridView: View {
    @ObservedObject var appState: AppState

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Presets")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(ArrangementPreset.allCases) { preset in
                    cell(for: preset)
                }
            }
        }
    }

    // MARK: - Cell

    private func cell(for preset: ArrangementPreset) -> some View {
        let isActive = appState.detectedArrangement == DisplayArrangement(preset: preset)
        let isPreferred = preset == preferredPreset(for: preset)

        return Button {
            Task { @MainActor in await appState.apply(preset: preset) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                DisplayPreviewView(preset: preset, height: 40)
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(nsColor: .windowBackgroundColor))
                    )

                HStack(spacing: 3) {
                    Text(PresetPresentation.compactTitle(for: preset))
                        .font(.caption2)
                        .lineLimit(1)
                    if isPreferred {
                        preferredBadge(for: preset)
                    }
                    Spacer(minLength: 0)
                    if isActive {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isActive
                          ? Color.accentColor.opacity(0.12)
                          : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        isActive ? Color.accentColor : Color(nsColor: .separatorColor),
                        lineWidth: isActive ? 1.5 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!appState.isReady || appState.isApplying)
        .help(preset.accessibilityDescription)
        .accessibilityLabel(Text(preset.accessibilityDescription))
        .accessibilityValue(Text(valueText(isActive: isActive, isPreferred: isPreferred, preset: preset)))
        .accessibilityHint(Text("Applies this arrangement"))
    }

    private func preferredBadge(for preset: ArrangementPreset) -> some View {
        HStack(spacing: 1) {
            Image(systemName: "star.fill")
                .font(.system(size: 6))
            Text(preset.isHorizontal ? "H" : "V")
                .font(.system(size: 8, weight: .semibold))
        }
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    // MARK: - State

    private func preferredPreset(for preset: ArrangementPreset) -> ArrangementPreset {
        preset.isHorizontal
            ? appState.preferences.preferredHorizontal
            : appState.preferences.preferredVertical
    }

    private func valueText(
        isActive: Bool,
        isPreferred: Bool,
        preset: ArrangementPreset
    ) -> String {
        var parts: [String] = []
        if isActive { parts.append("Current arrangement") }
        if isPreferred {
            parts.append(preset.isHorizontal
                         ? "Preferred horizontal arrangement"
                         : "Preferred vertical arrangement")
        }
        if parts.isEmpty {
            parts.append("Not applied")
        }
        return parts.joined(separator: ", ")
    }
}
