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

/// A value-type description of a single connected display.
///
/// This type is intentionally free of hardware references: it carries no
/// `NSScreen` or `CGDisplay` handles and performs no CoreGraphics calls.
/// A later wave's `DisplayDiscoveryService` populates instances from live
/// system data.
///
/// All geometric values are in the CoreGraphics *global* coordinate space and
/// use *logical* points (never backing-store pixels).
struct DisplayInfo: Identifiable, Codable, Equatable {
    /// Runtime display identifier. May change across reconnects.
    var id: CGDirectDisplayID
    /// Stable identifier where the system provides one (e.g. a UUID string).
    var persistentIdentifier: String?
    /// Human-readable name, e.g. `NSScreen.localizedName`.
    var name: String
    var isBuiltIn: Bool
    var isPrimary: Bool
    var isActive: Bool
    /// Origin in the global coordinate space, in logical points.
    var origin: CGPoint
    /// Logical width/height in points.
    var logicalSize: CGSize
    /// Backing-store size in pixels, when known.
    var pixelSize: CGSize?
    /// Refresh rate in Hz, when known.
    var refreshRate: Double?
    /// Short summary such as "2560 × 1440 (HiDPI)".
    var scalingDescription: String?
    var isMirrored: Bool
    /// Rotation in degrees.
    var rotation: Double

    var isExternal: Bool { !isBuiltIn }

    var frame: CGRect { CGRect(origin: origin, size: logicalSize) }

    init(
        id: CGDirectDisplayID,
        persistentIdentifier: String? = nil,
        name: String = "",
        isBuiltIn: Bool,
        isPrimary: Bool = false,
        isActive: Bool = true,
        origin: CGPoint = .zero,
        logicalSize: CGSize,
        pixelSize: CGSize? = nil,
        refreshRate: Double? = nil,
        scalingDescription: String? = nil,
        isMirrored: Bool = false,
        rotation: Double = 0
    ) {
        self.id = id
        self.persistentIdentifier = persistentIdentifier
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.isPrimary = isPrimary
        self.isActive = isActive
        self.origin = origin
        self.logicalSize = logicalSize
        self.pixelSize = pixelSize
        self.refreshRate = refreshRate
        self.scalingDescription = scalingDescription
        self.isMirrored = isMirrored
        self.rotation = rotation
    }
}
