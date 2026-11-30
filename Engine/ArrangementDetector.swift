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

/// Pure detection of the arrangement currently in effect.
///
/// The detector works only from the displays' logical frames; it never calls
/// CoreGraphics itself.
enum ArrangementDetector {
    /// Orientation of a two-display layout, used by Toggle and Swap.
    enum Orientation {
        case horizontal
        case vertical
    }

    /// Frames are compared with this tolerance, in logical points.
    private static let tolerance: CGFloat = 1

    /// Detects the arrangement described by the two displays.
    ///
    /// - Returns: `.unavailable` when either display is missing, inactive or
    ///   mirrored; a preset when the frames match one exactly (adjacency and
    ///   alignment within 1 pt); otherwise `.custom`.
    static func detect(builtIn: DisplayInfo?, external: DisplayInfo?) -> DisplayArrangement {
        guard let builtIn = builtIn, let external = external else {
            return .unavailable
        }
        guard builtIn.isActive, external.isActive else {
            return .unavailable
        }
        guard !builtIn.isMirrored, !external.isMirrored else {
            return .unavailable
        }
        guard builtIn.logicalSize.width > 0, builtIn.logicalSize.height > 0,
              external.logicalSize.width > 0, external.logicalSize.height > 0 else {
            return .unavailable
        }

        for preset in ArrangementPreset.allCases {
            for primary in [PrimaryDisplay.builtIn, .external] {
                let primaryOrigin = primary == .builtIn ? builtIn.origin : external.origin
                let builtInFrame = builtIn.frame.offsetBy(dx: -primaryOrigin.x, dy: -primaryOrigin.y)
                let externalFrame = external.frame.offsetBy(dx: -primaryOrigin.x, dy: -primaryOrigin.y)

                for alignment in AlignmentMode.allCases where alignment.isValid(forHorizontal: preset.isHorizontal) {
                    guard let expected = try? DisplayLayoutEngine.origins(
                        builtInSize: builtIn.logicalSize,
                        externalSize: external.logicalSize,
                        primary: primary,
                        preset: preset,
                        alignment: alignment
                    ) else {
                        continue
                    }

                    let expectedBuiltIn = CGRect(origin: expected.builtInOrigin, size: builtIn.logicalSize)
                    let expectedExternal = CGRect(origin: expected.externalOrigin, size: external.logicalSize)

                    if framesMatch(builtInFrame, expectedBuiltIn) && framesMatch(externalFrame, expectedExternal) {
                        return DisplayArrangement(preset: preset)
                    }
                }
            }
        }

        return .custom
    }

    /// Infers the orientation of an arbitrary two-display layout.
    ///
    /// Displays placed side by side overlap in their horizontal ranges by at
    /// most a point, while their vertical ranges overlap substantially (and
    /// vice versa for stacked displays). A diagonal placement — or any layout
    /// that overlaps on both axes — is ambiguous and returns `nil`.
    static func inferOrientation(builtIn: DisplayInfo, external: DisplayInfo) -> Orientation? {
        let builtInFrame = builtIn.frame
        let externalFrame = external.frame

        let horizontalOverlap = min(builtInFrame.maxX, externalFrame.maxX)
            - max(builtInFrame.minX, externalFrame.minX)
        let verticalOverlap = min(builtInFrame.maxY, externalFrame.maxY)
            - max(builtInFrame.minY, externalFrame.minY)

        let overlapsHorizontally = horizontalOverlap > tolerance
        let overlapsVertically = verticalOverlap > tolerance

        switch (overlapsHorizontally, overlapsVertically) {
        case (false, true):
            return .horizontal
        case (true, false):
            return .vertical
        default:
            return nil
        }
    }

    // MARK: - Helpers

    private static func framesMatch(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.origin.x - rhs.origin.x) <= tolerance
            && abs(lhs.origin.y - rhs.origin.y) <= tolerance
            && abs(lhs.size.width - rhs.size.width) <= tolerance
            && abs(lhs.size.height - rhs.size.height) <= tolerance
    }
}
