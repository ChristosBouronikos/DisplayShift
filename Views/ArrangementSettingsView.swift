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

/// Human-facing copy for alignment modes.
enum AlignmentPresentation {
    static func title(for mode: AlignmentMode) -> String {
        switch mode {
        case .top: return "Top"
        case .center: return "Center"
        case .bottom: return "Bottom"
        case .left: return "Left"
        case .right: return "Right"
        }
    }

    static func horizontalChoices() -> [AlignmentMode] {
        [.top, .center, .bottom]
    }

    static func verticalChoices() -> [AlignmentMode] {
        [.left, .center, .right]
    }
}

struct ArrangementSettingsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        Form {
            Section("Horizontal") {
                ForEach([ArrangementPreset.horizontalExternalLeft, .horizontalExternalRight]) { preset in
                    presetRow(preset)
                }
                Picker("Alignment", selection: horizontalAlignmentBinding) {
                    ForEach(AlignmentPresentation.horizontalChoices()) { mode in
                        Text(AlignmentPresentation.title(for: mode)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel(Text("Horizontal alignment"))
            }

            Section("Vertical") {
                ForEach([ArrangementPreset.verticalExternalAbove, .verticalExternalBelow]) { preset in
                    presetRow(preset)
                }
                Picker("Alignment", selection: verticalAlignmentBinding) {
                    ForEach(AlignmentPresentation.verticalChoices()) { mode in
                        Text(AlignmentPresentation.title(for: mode)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel(Text("Vertical alignment"))
            }

            Section("Preview") {
                HStack(alignment: .top, spacing: 14) {
                    previewBlock(
                        title: "Preferred horizontal",
                        preset: appState.preferences.preferredHorizontal,
                        alignment: horizontalAlignment
                    )
                    previewBlock(
                        title: "Preferred vertical",
                        preset: appState.preferences.preferredVertical,
                        alignment: verticalAlignment
                    )
                }
            }

            if let error = appState.lastError {
                Section {
                    InlineErrorMessage(text: error)
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Rows

    private func presetRow(_ preset: ArrangementPreset) -> some View {
        let isSelected = selectedPreset(for: preset) == preset

        return HStack(spacing: 10) {
            Button {
                select(preset)
            } label: {
                HStack(spacing: 8) {
                    DisplayPreviewView(preset: preset, height: 34)
                        .frame(width: 104)
                        .padding(3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(nsColor: .windowBackgroundColor))
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(PresetPresentation.fullTitle(for: preset))
                            .font(.callout)
                        Text(preset.isHorizontal ? "Side by side" : "Stacked")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Use \(PresetPresentation.fullTitle(for: preset)) as the preferred \(PresetPresentation.orientationTitle(for: preset).lowercased()) arrangement"))
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])

            Button("Apply") {
                Task { @MainActor in await appState.apply(preset: preset) }
            }
            .controlSize(.small)
            .disabled(!appState.isReady || appState.isApplying)
            .accessibilityLabel(Text("Apply \(PresetPresentation.fullTitle(for: preset)) now"))
        }
    }

    private func previewBlock(
        title: String,
        preset: ArrangementPreset,
        alignment: AlignmentMode
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            DisplayPreviewView(preset: preset, alignment: alignment, height: 58)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .windowBackgroundColor))
                )
            Text(preset.accessibilityDescription)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Selection

    private func selectedPreset(for preset: ArrangementPreset) -> ArrangementPreset {
        preset.isHorizontal
            ? appState.preferences.preferredHorizontal
            : appState.preferences.preferredVertical
    }

    private func select(_ preset: ArrangementPreset) {
        if preset.isHorizontal {
            appState.setPreferredHorizontal(preset)
        } else {
            appState.setPreferredVertical(preset)
        }
    }

    // MARK: - Alignments

    private var horizontalAlignment: AlignmentMode {
        let stored = appState.preferences.horizontalAlignment
        return stored.isValid(forHorizontal: true) ? stored : .center
    }

    private var verticalAlignment: AlignmentMode {
        let stored = appState.preferences.verticalAlignment
        return stored.isValid(forHorizontal: false) ? stored : .center
    }

    private var horizontalAlignmentBinding: Binding<AlignmentMode> {
        Binding(
            get: { horizontalAlignment },
            set: { appState.setHorizontalAlignment($0) }
        )
    }

    private var verticalAlignmentBinding: Binding<AlignmentMode> {
        Binding(
            get: { verticalAlignment },
            set: { appState.setVerticalAlignment($0) }
        )
    }
}
