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

/// Which physical display is the primary (the one that owns the global origin).
enum PrimaryDisplay {
    case builtIn
    case external
}

/// Cross-axis alignment for an arrangement.
///
/// `center` is valid for both orientations. `top` / `bottom` are meaningful only
/// for horizontal (side-by-side) arrangements; `left` / `right` only for
/// vertical (stacked) arrangements.
enum AlignmentMode: String, CaseIterable, Codable, Identifiable {
    case top
    case center
    case bottom
    case left
    case right

    var id: String { rawValue }

    func isValid(forHorizontal: Bool) -> Bool {
        switch self {
        case .center:
            return true
        case .top, .bottom:
            return forHorizontal
        case .left, .right:
            return !forHorizontal
        }
    }
}
