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

/// Pure validation of computed layouts and captured snapshots.
enum GeometryValidator {
    enum ValidationError: Error, Equatable {
        case overlap
        case gap
        case notAdjacent
        case misaligned
        case primaryMoved
        case outOfRange
    }

    /// Tolerance for adjacency and alignment checks, in logical points.
    private static let tolerance: CGFloat = 1

    /// Checks a computed layout against the geometry rules.
    ///
    /// Returns `nil` when the layout is valid, otherwise the first failing
    /// rule in this order: range, primary position, overlap, adjacency,
    /// alignment.
    static func validate(
        result: DisplayLayoutResult,
        builtInSize: CGSize,
        externalSize: CGSize,
        primary: PrimaryDisplay,
        preset: ArrangementPreset,
        alignment: AlignmentMode
    ) -> ValidationError? {
        guard isValid(size: builtInSize), isValid(size: externalSize) else {
            return .outOfRange
        }

        let builtIn = CGRect(origin: result.builtInOrigin, size: builtInSize)
        let external = CGRect(origin: result.externalOrigin, size: externalSize)

        guard isInRange(builtIn), isInRange(external) else {
            return .outOfRange
        }

        let primaryFrame = primary == .builtIn ? builtIn : external
        guard abs(primaryFrame.minX) <= tolerance, abs(primaryFrame.minY) <= tolerance else {
            return .primaryMoved
        }

        let intersection = builtIn.intersection(external)
        if !intersection.isNull, intersection.width > tolerance, intersection.height > tolerance {
            return .overlap
        }

        let flushX = abs(builtIn.maxX - external.minX) <= tolerance
            || abs(external.maxX - builtIn.minX) <= tolerance
        let flushY = abs(builtIn.maxY - external.minY) <= tolerance
            || abs(external.maxY - builtIn.minY) <= tolerance

        let separatedX = builtIn.maxX < external.minX - tolerance
            || external.maxX < builtIn.minX - tolerance
        let separatedY = builtIn.maxY < external.minY - tolerance
            || external.maxY < builtIn.minY - tolerance

        if separatedX && separatedY {
            return .notAdjacent
        }
        if separatedX || separatedY {
            return .gap
        }
        guard flushX || flushY else {
            return .notAdjacent
        }

        guard let expected = try? DisplayLayoutEngine.origins(
            builtInSize: builtInSize,
            externalSize: externalSize,
            primary: primary,
            preset: preset,
            alignment: alignment
        ) else {
            return .misaligned
        }

        guard abs(builtIn.origin.x - expected.builtInOrigin.x) <= tolerance,
              abs(builtIn.origin.y - expected.builtInOrigin.y) <= tolerance,
              abs(external.origin.x - expected.externalOrigin.x) <= tolerance,
              abs(external.origin.y - expected.externalOrigin.y) <= tolerance else {
            return .misaligned
        }

        return nil
    }

    /// Returns `true` when `snapshot` still applies to the connected displays:
    /// same display count, every captured display still present with the same
    /// role, logical size and (where known) stable persistent identifier, and
    /// nothing mirrored. Runtime IDs are the sole identity key here: a changed
    /// ID means the display is treated as stale, which keeps validation,
    /// AppState's undo gate and the configuration service's restore in sync.
    static func validateSnapshot(
        _ snapshot: DisplaySnapshot,
        currentDisplays: [DisplayInfo],
        allowingRotationChangesFor rotationIDs: Set<CGDirectDisplayID> = [],
        requireMatchingOrigins: Bool = false
    ) -> Bool {
        guard snapshot.displays.count == currentDisplays.count else { return false }
        guard !currentDisplays.isEmpty else { return false }
        guard !currentDisplays.contains(where: { $0.isMirrored }) else { return false }
        guard !snapshot.displays.contains(where: { $0.isMirrored }) else { return false }
        guard snapshot.displays.allSatisfy(\.isActive),
              currentDisplays.allSatisfy(\.isActive) else { return false }
        guard snapshot.displays.filter(\.isPrimary).map(\.id) == [snapshot.primaryID],
              currentDisplays.filter(\.isPrimary).map(\.id) == [snapshot.primaryID] else { return false }
        // One live display must not satisfy two captured entries.
        guard Set(snapshot.displays.map(\.id)).count == snapshot.displays.count else { return false }
        guard Set(currentDisplays.map(\.id)).count == currentDisplays.count else { return false }

        let currentByID = Dictionary(
            currentDisplays.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return snapshot.displays.allSatisfy { captured in
            guard let live = currentByID[captured.id] else { return false }
            guard live.isBuiltIn == captured.isBuiltIn else { return false }
            let rotationChanged = live.rotation != captured.rotation
            guard !rotationChanged || (rotationIDs.contains(captured.id) && captured.isExternal) else { return false }
            guard [0.0, 90, 180, 270].contains(live.rotation),
                  [0.0, 90, 180, 270].contains(captured.rotation) else { return false }
            let axesSwapped = abs(live.rotation - captured.rotation).truncatingRemainder(dividingBy: 180) == 90
            let expectedSize = axesSwapped
                ? CGSize(width: captured.logicalSize.height, height: captured.logicalSize.width)
                : captured.logicalSize
            guard live.logicalSize == expectedSize else { return false }
            if requireMatchingOrigins,
               (abs(live.origin.x - captured.origin.x) > 1 || abs(live.origin.y - captured.origin.y) > 1) {
                return false
            }
            if let savedID = captured.persistentIdentifier,
               savedID != live.persistentIdentifier {
                return false
            }
            return true
        }
    }

    // MARK: - Helpers

    private static func isValid(size: CGSize) -> Bool {
        size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0
    }

    private static func isInRange(_ rect: CGRect) -> Bool {
        let values = [rect.minX, rect.minY, rect.maxX, rect.maxY]
        let minimum = CGFloat(Int32.min)
        let maximum = CGFloat(Int32.max)
        return values.allSatisfy { $0.isFinite && $0 >= minimum && $0 <= maximum }
    }
}
