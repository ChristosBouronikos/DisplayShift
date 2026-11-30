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

/// Final origins for a two-display arrangement, with the primary display
/// normalized to `(0, 0)`.
struct DisplayLayoutResult: Equatable {
    var builtInOrigin: CGPoint
    var externalOrigin: CGPoint
}

/// Pure layout math. No UI, no hardware, no AppKit.
///
/// All sizes are *logical* points. Origins are computed relative to one
/// another first and then normalized so that the primary display sits exactly
/// at `(0, 0)`. A display above or to the left of the primary therefore gets
/// negative coordinates.
struct DisplayLayoutEngine {
    /// Maximum representable coordinate magnitude.
    private static let coordinateLimit = Double(Int32.max)
    private static let coordinateMinimum = Double(Int32.min)

    /// Computes the final origins for `preset`.
    ///
    /// - Throws: `DisplayConfigurationError.invalidLayout` for non-positive or
    ///   non-finite sizes, an alignment that does not apply to the preset's
    ///   orientation, or coordinates outside the `Int32` range.
    static func origins(
        builtInSize: CGSize,
        externalSize: CGSize,
        primary: PrimaryDisplay,
        preset: ArrangementPreset,
        alignment: AlignmentMode = .center
    ) throws -> DisplayLayoutResult {
        try requireValid(size: builtInSize, label: "built-in")
        try requireValid(size: externalSize, label: "external")

        guard alignment.isValid(forHorizontal: preset.isHorizontal) else {
            throw DisplayConfigurationError.invalidLayout(
                "\(alignment.rawValue) alignment does not apply to \(preset.isHorizontal ? "horizontal" : "vertical") arrangements"
            )
        }

        let builtInWidth = Double(builtInSize.width)
        let builtInHeight = Double(builtInSize.height)
        let externalWidth = Double(externalSize.width)
        let externalHeight = Double(externalSize.height)

        var builtIn = CGPoint.zero
        var external = CGPoint.zero

        switch preset {
        case .horizontalExternalLeft:
            external = CGPoint(x: 0, y: 0)
            builtIn = CGPoint(
                x: externalWidth,
                y: verticalOffset(alignment, containerHeight: externalHeight, otherHeight: builtInHeight)
            )
        case .horizontalExternalRight:
            builtIn = CGPoint(x: 0, y: 0)
            external = CGPoint(
                x: builtInWidth,
                y: verticalOffset(alignment, containerHeight: builtInHeight, otherHeight: externalHeight)
            )
        case .verticalExternalAbove:
            external = CGPoint(x: 0, y: 0)
            builtIn = CGPoint(
                x: horizontalOffset(alignment, containerWidth: externalWidth, otherWidth: builtInWidth),
                y: externalHeight
            )
        case .verticalExternalBelow:
            builtIn = CGPoint(x: 0, y: 0)
            external = CGPoint(
                x: horizontalOffset(alignment, containerWidth: builtInWidth, otherWidth: externalWidth),
                y: builtInHeight
            )
        }

        // Normalize so the primary display is exactly at (0, 0). Positioning
        // must never change which display is primary.
        let primaryOrigin = primary == .builtIn ? builtIn : external
        let result = DisplayLayoutResult(
            builtInOrigin: rounded(builtIn, minus: primaryOrigin),
            externalOrigin: rounded(external, minus: primaryOrigin)
        )

        try requireInRange(result.builtInOrigin, size: builtInSize, label: "built-in")
        try requireInRange(result.externalOrigin, size: externalSize, label: "external")

        return result
    }

    // MARK: - Offsets

    private static func verticalOffset(_ alignment: AlignmentMode, containerHeight: Double, otherHeight: Double) -> Double {
        switch alignment {
        case .top: return 0
        case .center: return (containerHeight - otherHeight) / 2
        case .bottom: return containerHeight - otherHeight
        case .left, .right:
            // Rejected by the orientation check above; kept exhaustive.
            return (containerHeight - otherHeight) / 2
        }
    }

    private static func horizontalOffset(_ alignment: AlignmentMode, containerWidth: Double, otherWidth: Double) -> Double {
        switch alignment {
        case .left: return 0
        case .center: return (containerWidth - otherWidth) / 2
        case .right: return containerWidth - otherWidth
        case .top, .bottom:
            // Rejected by the orientation check above; kept exhaustive.
            return (containerWidth - otherWidth) / 2
        }
    }

    // MARK: - Normalization

    private static func rounded(_ point: CGPoint, minus origin: CGPoint) -> CGPoint {
        CGPoint(
            x: (point.x - origin.x).rounded(),
            y: (point.y - origin.y).rounded()
        )
    }

    // MARK: - Input validation

    private static func requireValid(size: CGSize, label: String) throws {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0 else {
            throw DisplayConfigurationError.invalidLayout(
                "\(label) display size must be positive and finite"
            )
        }
    }

    private static func requireInRange(_ origin: CGPoint, size: CGSize, label: String) throws {
        let minX = Double(origin.x)
        let minY = Double(origin.y)
        let maxX = minX + Double(size.width)
        let maxY = minY + Double(size.height)

        let values = [minX, minY, maxX, maxY]
        guard values.allSatisfy({ $0.isFinite }),
              values.allSatisfy({ $0 >= coordinateMinimum && $0 <= coordinateLimit }) else {
            throw DisplayConfigurationError.invalidLayout(
                "\(label) display coordinates exceed the supported Int32 range"
            )
        }
    }
}
