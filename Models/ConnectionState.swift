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

/// The state of the display subsystem as it relates to applying presets.
enum ConnectionState: String, Codable {
    /// Built-in plus one external display, ready for presets.
    case ready
    /// Only the built-in display is attached.
    case builtInOnly
    /// Only an external display is attached (clamshell or headless).
    case externalOnly
    /// The two displays are mirroring each other.
    case mirrored
    /// More than one built-in display; this is unsupported. Multiple
    /// external displays reach `.ready` and use the layout editor.
    case unsupportedMultipleDisplays
    /// A CoreGraphics reconfiguration is in flight.
    case reconfiguring
    /// The last operation failed; the app is waiting for the next change.
    case error
}
