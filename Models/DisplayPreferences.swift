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
import CoreGraphics

/// Actions that can be bound to a global keyboard shortcut.
enum ShortcutAction: String, CaseIterable, Codable, Hashable, Identifiable {
    case toggleArrangement
    case swapDisplays
    case applyHorizontal
    case applyVertical
    case undoLast

    var id: String { rawValue }

    /// Spec defaults: ⌃⌥D, ⌃⌥S, ⌃⌥H, ⌃⌥V, ⌃⌥Z.
    static let defaults: [ShortcutAction: KeyboardShortcut] = [
        .toggleArrangement: KeyboardShortcut(keyCode: 0x02, modifiers: shortcutModifiers), // D
        .swapDisplays: KeyboardShortcut(keyCode: 0x01, modifiers: shortcutModifiers),      // S
        .applyHorizontal: KeyboardShortcut(keyCode: 0x04, modifiers: shortcutModifiers),   // H
        .applyVertical: KeyboardShortcut(keyCode: 0x09, modifiers: shortcutModifiers),     // V
        .undoLast: KeyboardShortcut(keyCode: 0x06, modifiers: shortcutModifiers)           // Z
    ]

    /// ⌃⌥
    private static let shortcutModifiers =
        KeyboardShortcut.controlKey | KeyboardShortcut.optionKey
}

/// User-visible settings, persisted as JSON in a dedicated `UserDefaults` key.
struct DisplayPreferences: Codable, Equatable {
    var preferredHorizontal: ArrangementPreset = .horizontalExternalLeft
    var preferredVertical: ArrangementPreset = .verticalExternalAbove
    var horizontalAlignment: AlignmentMode = .center
    var verticalAlignment: AlignmentMode = .center
    var rememberLastUsed: Bool = false
    var lastUsedHorizontal: ArrangementPreset?
    var lastUsedVertical: ArrangementPreset?
    /// `false` makes CoreGraphics changes session-only.
    var permanentConfiguration: Bool = true
    /// A plain menu-bar click applies the toggle target immediately.
    var directClickMode: Bool = false
    var showConfirmation: Bool = false
    var shortcuts: [ShortcutAction: KeyboardShortcut] = ShortcutAction.defaults

    /// `true` when any value differs from the factory defaults.
    var isCustomized: Bool {
        self != DisplayPreferences.restoreDefaults
    }

    /// The factory defaults, also used as the "Restore Defaults" target.
    static let restoreDefaults = DisplayPreferences()

    init() {}

    // Tolerate older or partially written payloads: every key is optional on
    // decode and falls back to the factory default.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = DisplayPreferences.restoreDefaults

        // Normalize persisted presets: an older/corrupt payload must never
        // make "Apply Horizontal" execute a vertical arrangement (or vice
        // versa). Invalid values fall back to the factory default.
        let decodedHorizontal = try container.decodeIfPresent(ArrangementPreset.self, forKey: .preferredHorizontal)
        preferredHorizontal = decodedHorizontal?.isHorizontal == true ? decodedHorizontal! : defaults.preferredHorizontal
        let decodedVertical = try container.decodeIfPresent(ArrangementPreset.self, forKey: .preferredVertical)
        preferredVertical = decodedVertical?.isHorizontal == false ? decodedVertical! : defaults.preferredVertical
        horizontalAlignment = try container.decodeIfPresent(AlignmentMode.self, forKey: .horizontalAlignment) ?? defaults.horizontalAlignment
        verticalAlignment = try container.decodeIfPresent(AlignmentMode.self, forKey: .verticalAlignment) ?? defaults.verticalAlignment
        rememberLastUsed = try container.decodeIfPresent(Bool.self, forKey: .rememberLastUsed) ?? defaults.rememberLastUsed
        let decodedLastHorizontal = try container.decodeIfPresent(ArrangementPreset.self, forKey: .lastUsedHorizontal)
        lastUsedHorizontal = decodedLastHorizontal?.isHorizontal == true ? decodedLastHorizontal : nil
        let decodedLastVertical = try container.decodeIfPresent(ArrangementPreset.self, forKey: .lastUsedVertical)
        lastUsedVertical = decodedLastVertical?.isHorizontal == false ? decodedLastVertical : nil
        permanentConfiguration = try container.decodeIfPresent(Bool.self, forKey: .permanentConfiguration) ?? defaults.permanentConfiguration
        directClickMode = try container.decodeIfPresent(Bool.self, forKey: .directClickMode) ?? defaults.directClickMode
        showConfirmation = try container.decodeIfPresent(Bool.self, forKey: .showConfirmation) ?? defaults.showConfirmation
        shortcuts = try container.decodeIfPresent([ShortcutAction: KeyboardShortcut].self, forKey: .shortcuts) ?? defaults.shortcuts
    }

    private enum CodingKeys: String, CodingKey {
        case preferredHorizontal
        case preferredVertical
        case horizontalAlignment
        case verticalAlignment
        case rememberLastUsed
        case lastUsedHorizontal
        case lastUsedVertical
        case permanentConfiguration
        case directClickMode
        case showConfirmation
        case shortcuts
    }
}

/// `UserDefaults`-backed preference storage.
///
/// The `UserDefaults` instance is injected so tests can use a throwaway suite
/// and the app can use `.standard`.
final class UserDefaultsPreferencesStore: PreferencesStoring {
    static let defaultKey = "com.displayshift.preferences"

    private let defaults: UserDefaults
    private let key: String
    private var cached: DisplayPreferences

    init(defaults: UserDefaults = .standard, key: String = UserDefaultsPreferencesStore.defaultKey) {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode(DisplayPreferences.self, from: data) {
            cached = decoded
        } else {
            cached = DisplayPreferences()
        }
    }

    var preferences: DisplayPreferences {
        get { cached }
        set {
            cached = newValue
            persist()
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(cached) else { return }
        defaults.set(data, forKey: key)
    }
}

/// Pure decision logic behind the Toggle and Swap commands.
///
/// Keeping this separate from app state makes the spec rules testable without
/// any hardware or UI.
enum ArrangementPolicy {
    /// Target preset for Toggle: horizontal ↔ vertical.
    ///
    /// From `custom`, the inferred orientation is used when available;
    /// otherwise the command falls back to the horizontal preference (and
    /// therefore targets the vertical preset). `unavailable` yields `nil`.
    static func toggleTarget(
        current: DisplayArrangement,
        orientation: ArrangementDetector.Orientation?,
        prefs: DisplayPreferences
    ) -> ArrangementPreset? {
        guard current != .unavailable else { return nil }

        let currentIsHorizontal: Bool
        if let preset = current.preset {
            currentIsHorizontal = preset.isHorizontal
        } else {
            currentIsHorizontal = (orientation ?? .horizontal) == .horizontal
        }

        return currentIsHorizontal
            ? verticalPreset(for: prefs)
            : horizontalPreset(for: prefs)
    }

    /// Side of the built-in display that the external display occupies.
    ///
    /// Swap needs this for a `custom` layout, where the position cannot be read
    /// from a preset; the caller derives it from the live display frames.
    enum ExternalSide {
        case left
        case right
        case above
        case below

        /// The preset that places the external display on this side.
        var preset: ArrangementPreset {
            switch self {
            case .left: return .horizontalExternalLeft
            case .right: return .horizontalExternalRight
            case .above: return .verticalExternalAbove
            case .below: return .verticalExternalBelow
            }
        }
    }

    /// Target preset for Swap: same orientation, positions reversed.
    ///
    /// From `custom` the orientation must be inferable. When `externalSide`
    /// reports the side the external display actually occupies, that side is
    /// reversed (so a custom layout on the "wrong" side is swapped correctly).
    /// Callers that cannot report the side fall back to reversing the preferred
    /// (or last-used) preset for the orientation.
    static func swapTarget(
        current: DisplayArrangement,
        orientation: ArrangementDetector.Orientation?,
        prefs: DisplayPreferences,
        externalSide: ExternalSide? = nil
    ) -> ArrangementPreset? {
        guard current != .unavailable else { return nil }

        if let preset = current.preset {
            return preset.reversedVariant
        }

        guard let orientation = orientation else { return nil }

        if let externalSide {
            let occupied = externalSide.preset
            guard occupied.isHorizontal == (orientation == .horizontal) else { return nil }
            return occupied.reversedVariant
        }

        let base = orientation == .horizontal
            ? horizontalPreset(for: prefs)
            : verticalPreset(for: prefs)
        return base.reversedVariant
    }

    /// Preferred horizontal preset, or the last used one when remembering.
    static func horizontalPreset(for prefs: DisplayPreferences) -> ArrangementPreset {
        guard prefs.rememberLastUsed, let last = prefs.lastUsedHorizontal else {
            return prefs.preferredHorizontal
        }
        return last
    }

    /// Preferred vertical preset, or the last used one when remembering.
    static func verticalPreset(for prefs: DisplayPreferences) -> ArrangementPreset {
        guard prefs.rememberLastUsed, let last = prefs.lastUsedVertical else {
            return prefs.preferredVertical
        }
        return last
    }
}
