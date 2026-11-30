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

/// A global keyboard shortcut expressed with Carbon virtual key codes and
/// modifier masks.
///
/// The Carbon constants are duplicated here (rather than importing Carbon) so
/// that the model layer stays dependency-free and testable.
struct KeyboardShortcut: Codable, Equatable {
    /// Carbon virtual key code, e.g. `kVK_ANSI_D == 0x02`.
    var keyCode: UInt32
    /// Carbon modifier mask.
    var modifiers: UInt32
    var isEnabled: Bool

    // Carbon modifier masks.
    static let commandKey: UInt32 = 0x0100
    static let shiftKey: UInt32 = 0x0200
    static let optionKey: UInt32 = 0x0800
    static let controlKey: UInt32 = 0x1000

    init(keyCode: UInt32, modifiers: UInt32, isEnabled: Bool = true) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.isEnabled = isEnabled
    }

    /// A menu-style description such as "⌃⌥D".
    var localizedDescription: String {
        var text = ""
        if modifiers & KeyboardShortcut.controlKey != 0 { text += "⌃" }
        if modifiers & KeyboardShortcut.optionKey != 0 { text += "⌥" }
        if modifiers & KeyboardShortcut.shiftKey != 0 { text += "⇧" }
        if modifiers & KeyboardShortcut.commandKey != 0 { text += "⌘" }
        text += KeyboardShortcut.keyLabel(for: keyCode)
        return text
    }

    /// Human-readable label for a Carbon virtual key code.
    static func keyLabel(for keyCode: UInt32) -> String {
        if let label = keyLabels[keyCode] { return label }
        return "Key \(keyCode)"
    }

    private static let keyLabels: [UInt32: String] = [
        // Letters
        0x00: "A", 0x0B: "B", 0x08: "C", 0x02: "D", 0x0E: "E", 0x03: "F",
        0x05: "G", 0x04: "H", 0x22: "I", 0x26: "J", 0x28: "K", 0x25: "L",
        0x2E: "M", 0x2D: "N", 0x1F: "O", 0x23: "P", 0x0C: "Q", 0x0F: "R",
        0x01: "S", 0x11: "T", 0x20: "U", 0x09: "V", 0x0D: "W", 0x07: "X",
        0x10: "Y", 0x06: "Z",
        // Digits
        0x1D: "0", 0x12: "1", 0x13: "2", 0x14: "3", 0x15: "4",
        0x17: "5", 0x16: "6", 0x1A: "7", 0x1C: "8", 0x19: "9",
        // Punctuation
        0x1B: "-", 0x18: "=", 0x21: "]", 0x1E: "[", 0x27: "'", 0x29: ";",
        0x2B: ",", 0x2F: ".", 0x2C: "/", 0x32: "`", 0x0A: "§",
        // Whitespace and control
        0x24: "↩", 0x30: "⇥", 0x31: "Space", 0x33: "⌫", 0x35: "⎋",
        0x75: "⌦", 0x73: "Home", 0x77: "End", 0x74: "PgUp", 0x79: "PgDn",
        // Arrows
        0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
        // Function keys
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5",
        0x61: "F6", 0x62: "F7", 0x64: "F8", 0x65: "F9", 0x6D: "F10",
        0x67: "F11", 0x6F: "F12", 0x69: "F13", 0x6B: "F14", 0x71: "F15",
        0x6A: "F16", 0x40: "F17", 0x4F: "F18", 0x50: "F19", 0x5A: "F20"
    ]
}
