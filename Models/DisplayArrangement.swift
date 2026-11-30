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

import Foundation

/// The four selectable preset arrangements.
///
/// The name always describes the *external* monitor's position relative to the
/// built-in MacBook display. "Horizontal" means the two displays sit side by
/// side; "vertical" means they are stacked.
enum ArrangementPreset: String, CaseIterable, Codable, Identifiable {
    case horizontalExternalLeft
    case horizontalExternalRight
    case verticalExternalAbove
    case verticalExternalBelow

    var id: String { rawValue }

    /// `true` for side-by-side presets, `false` for stacked presets.
    var isHorizontal: Bool {
        switch self {
        case .horizontalExternalLeft, .horizontalExternalRight:
            return true
        case .verticalExternalAbove, .verticalExternalBelow:
            return false
        }
    }

    /// The counterpart preset with the two displays' positions swapped.
    var reversedVariant: ArrangementPreset {
        switch self {
        case .horizontalExternalLeft: return .horizontalExternalRight
        case .horizontalExternalRight: return .horizontalExternalLeft
        case .verticalExternalAbove: return .verticalExternalBelow
        case .verticalExternalBelow: return .verticalExternalAbove
        }
    }

    /// Spoken description used by accessibility tooling and menu help text.
    var accessibilityDescription: String {
        switch self {
        case .horizontalExternalLeft:
            return "Horizontal arrangement. External monitor to the left. Built-in MacBook display to the right. Vertically centered."
        case .horizontalExternalRight:
            return "Horizontal arrangement. External monitor to the right. Built-in MacBook display to the left. Vertically centered."
        case .verticalExternalAbove:
            return "Vertical arrangement. External monitor above. Built-in MacBook display below. Horizontally centered."
        case .verticalExternalBelow:
            return "Vertical arrangement. External monitor below. Built-in MacBook display above. Horizontally centered."
        }
    }
}

/// The arrangement currently in effect on the system.
///
/// Unlike `ArrangementPreset`, this can describe states that are not one of the
/// four presets (`custom`) or states in which the presets cannot be applied
/// (`unavailable`, e.g. only one display or mirroring).
enum DisplayArrangement: String, Codable {
    case horizontalExternalLeft
    case horizontalExternalRight
    case verticalExternalAbove
    case verticalExternalBelow
    case custom
    case unavailable

    init(preset: ArrangementPreset) {
        switch preset {
        case .horizontalExternalLeft: self = .horizontalExternalLeft
        case .horizontalExternalRight: self = .horizontalExternalRight
        case .verticalExternalAbove: self = .verticalExternalAbove
        case .verticalExternalBelow: self = .verticalExternalBelow
        }
    }

    /// The matching preset, or `nil` for `custom` / `unavailable`.
    var preset: ArrangementPreset? {
        switch self {
        case .horizontalExternalLeft: return .horizontalExternalLeft
        case .horizontalExternalRight: return .horizontalExternalRight
        case .verticalExternalAbove: return .verticalExternalAbove
        case .verticalExternalBelow: return .verticalExternalBelow
        case .custom, .unavailable: return nil
        }
    }
}
