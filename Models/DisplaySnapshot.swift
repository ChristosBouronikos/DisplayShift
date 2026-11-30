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

/// A captured layout of all connected displays, used by the undo stack.
struct DisplaySnapshot: Codable, Equatable {
    var displays: [DisplayInfo]
    var primaryID: CGDirectDisplayID
    var capturedAt: Date

    var primaryDisplay: DisplayInfo? {
        displays.first { $0.id == primaryID }
    }

    var builtIn: DisplayInfo? {
        displays.first { $0.isBuiltIn }
    }

    var external: DisplayInfo? {
        displays.first { $0.isExternal }
    }
}
