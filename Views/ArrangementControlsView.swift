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

/// The four primary actions: Horizontal, Vertical, Toggle and Swap.
struct ArrangementControlsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                control(
                    title: "Horizontal",
                    systemImage: "rectangle.split.2x1",
                    shortcut: .applyHorizontal,
                    accessibilityLabel: "Apply horizontal arrangement",
                    hint: "Places the displays side by side using your preferred horizontal position."
                ) {
                    await appState.applyHorizontal()
                }
                control(
                    title: "Vertical",
                    systemImage: "rectangle.split.1x2",
                    shortcut: .applyVertical,
                    accessibilityLabel: "Apply vertical arrangement",
                    hint: "Stacks the displays using your preferred vertical position."
                ) {
                    await appState.applyVertical()
                }
            }

            HStack(spacing: 8) {
                control(
                    title: "Toggle",
                    systemImage: "arrow.triangle.2.circlepath",
                    shortcut: .toggleArrangement,
                    accessibilityLabel: "Toggle arrangement",
                    hint: "Switches between a horizontal and a vertical arrangement."
                ) {
                    await appState.toggleArrangement()
                }
                control(
                    title: "Swap",
                    systemImage: swapSymbol,
                    shortcut: .swapDisplays,
                    isEnabled: appState.isSwapAvailable,
                    accessibilityLabel: "Swap displays",
                    hint: "Keeps the orientation and exchanges the positions of the two displays."
                ) {
                    await appState.swapDisplays()
                }
            }

            if let error = appState.lastError {
                InlineErrorMessage(text: error)
            } else if let confirmation = appState.confirmationMessage {
                InlineConfirmationMessage(text: confirmation)
            }
        }
    }

    // MARK: - Helpers

    private var swapSymbol: String {
        appState.isHorizontalArrangement == false
            ? "arrow.up.arrow.down"
            : "arrow.left.arrow.right"
    }

    private var controlsDisabled: Bool {
        !appState.isReady || appState.isApplying
    }

    private func control(
        title: String,
        systemImage: String,
        shortcut: ShortcutAction,
        isEnabled: Bool = true,
        accessibilityLabel: String,
        hint: String,
        action: @escaping @MainActor () async -> Void
    ) -> some View {
        Button {
            Task { @MainActor in await action() }
        } label: {
            VStack(spacing: 2) {
                Label(title, systemImage: systemImage)
                    .labelStyle(.titleAndIcon)
                    .font(.callout)
                if let key = shortcutLabel(for: shortcut) {
                    Text(key)
                        .font(.system(size: 9, weight: .regular, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .disabled(controlsDisabled || !isEnabled)
        .help(shortcutLabel(for: shortcut).map { "\(title) (\($0))" } ?? title)
        .accessibilityLabel(Text(accessibilityText(accessibilityLabel, shortcut: shortcut)))
        .accessibilityHint(Text(hint))
    }

    /// The visible shortcut caption is decorative, so its description is folded
    /// into the button's spoken label (§10.1).
    private func accessibilityText(_ base: String, shortcut: ShortcutAction) -> String {
        guard let key = shortcutLabel(for: shortcut) else { return base }
        return "\(base), \(key)"
    }

    private func shortcutLabel(for action: ShortcutAction) -> String? {
        guard let shortcut = appState.preferences.shortcuts[action], shortcut.isEnabled else {
            return nil
        }
        return shortcut.localizedDescription
    }
}
