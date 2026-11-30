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

import XCTest
import CoreGraphics
@testable import DisplayShift

final class GeometryValidatorTests: XCTestCase {
    private let builtInSize = CGSize(width: 1470, height: 956)
    private let externalSize = CGSize(width: 2560, height: 1440)

    private var canonicalResult: DisplayLayoutResult {
        DisplayLayoutResult(
            builtInOrigin: .zero,
            externalOrigin: CGPoint(x: -2560, y: -242)
        )
    }

    // MARK: - Valid layouts

    func testValidLayoutsPassForAllPresetsAndPrimaries() throws {
        for preset in ArrangementPreset.allCases {
            for primary in [PrimaryDisplay.builtIn, .external] {
                for alignment in AlignmentMode.allCases where alignment.isValid(forHorizontal: preset.isHorizontal) {
                    let result = try DisplayLayoutEngine.origins(
                        builtInSize: builtInSize,
                        externalSize: externalSize,
                        primary: primary,
                        preset: preset,
                        alignment: alignment
                    )
                    XCTAssertNil(
                        GeometryValidator.validate(
                            result: result,
                            builtInSize: builtInSize,
                            externalSize: externalSize,
                            primary: primary,
                            preset: preset,
                            alignment: alignment
                        ),
                        "\(preset.rawValue)/\(alignment.rawValue)"
                    )
                }
            }
        }
    }

    // MARK: - Rejections

    func testOverlapIsRejected() {
        let result = DisplayLayoutResult(
            builtInOrigin: .zero,
            externalOrigin: CGPoint(x: -2460, y: -242)
        )
        XCTAssertEqual(validate(result), .overlap)
    }

    func testGapIsRejected() {
        let result = DisplayLayoutResult(
            builtInOrigin: .zero,
            externalOrigin: CGPoint(x: -2660, y: -242)
        )
        XCTAssertEqual(validate(result), .gap)
    }

    func testDiagonalSeparationIsRejected() {
        let result = DisplayLayoutResult(
            builtInOrigin: .zero,
            externalOrigin: CGPoint(x: -2660, y: 1200)
        )
        XCTAssertEqual(validate(result), .notAdjacent)
    }

    func testMisalignmentBeyondOnePointIsRejected() {
        let result = DisplayLayoutResult(
            builtInOrigin: CGPoint(x: 2560, y: 252),
            externalOrigin: .zero
        )
        XCTAssertEqual(
            GeometryValidator.validate(
                result: result,
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .external,
                preset: .horizontalExternalLeft,
                alignment: .center
            ),
            .misaligned
        )
    }

    func testSmallMisalignmentWithinTolerancePasses() {
        let result = DisplayLayoutResult(
            builtInOrigin: CGPoint(x: 0, y: 1),
            externalOrigin: CGPoint(x: -2560, y: -242)
        )
        XCTAssertNil(validate(result))
    }

    func testMovedPrimaryIsRejected() {
        let result = DisplayLayoutResult(
            builtInOrigin: CGPoint(x: 100, y: 100),
            externalOrigin: CGPoint(x: -2460, y: -142)
        )
        XCTAssertEqual(validate(result), .primaryMoved)
    }

    func testOutOfRangeCoordinatesAreRejected() {
        let result = DisplayLayoutResult(
            builtInOrigin: .zero,
            externalOrigin: CGPoint(x: 3_000_000_000, y: 0)
        )
        XCTAssertEqual(validate(result), .outOfRange)
    }

    func testInvalidSizesAreRejectedAsOutOfRange() {
        let result = DisplayLayoutResult(builtInOrigin: .zero, externalOrigin: CGPoint(x: -2560, y: -242))
        XCTAssertEqual(
            GeometryValidator.validate(
                result: result,
                builtInSize: CGSize(width: 0, height: 956),
                externalSize: externalSize,
                primary: .builtIn,
                preset: .horizontalExternalLeft,
                alignment: .center
            ),
            .outOfRange
        )
    }

    // MARK: - Snapshots

    func testSnapshotMatchesSameDisplays() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())

        XCTAssertTrue(GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn, external]))
    }

    func testSnapshotWithMissingDisplayIsInvalid() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())

        XCTAssertFalse(GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn]))
    }

    func testSnapshotWithChangedDisplayIDIsInvalid() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)
        let replacement = TestDisplays.make(id: 99, size: externalSize, isBuiltIn: false)
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())

        XCTAssertFalse(GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn, replacement]))
    }

    /// A runtime-ID fallback would disagree with AppState's undo gate and the
    /// configuration service's restore lookup, so a changed ID is stale even
    /// when the persistent identifier matches.
    func testSnapshotWithRecycledDisplayIDIsInvalid() {
        let builtIn = DisplayInfo(
            id: 1,
            persistentIdentifier: "built-in-uuid",
            isBuiltIn: true,
            isPrimary: true,
            logicalSize: builtInSize
        )
        let external = DisplayInfo(
            id: 2,
            persistentIdentifier: "external-uuid",
            isBuiltIn: false,
            logicalSize: externalSize
        )
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())
        let reconnectedExternal = DisplayInfo(
            id: 42,
            persistentIdentifier: "external-uuid",
            isBuiltIn: false,
            logicalSize: externalSize
        )

        XCTAssertFalse(
            GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn, reconnectedExternal]),
            "a changed runtime ID is stale end-to-end, even when the persistent identifier matches"
        )
    }

    /// A reused runtime ID with a different stable identity must be rejected —
    /// ID presence alone is not enough (a replacement monitor may inherit it).
    func testSnapshotWithReusedIDAndDifferentPersistentIdentifierIsInvalid() {
        let builtIn = DisplayInfo(
            id: 1,
            persistentIdentifier: "built-in-uuid",
            isBuiltIn: true,
            isPrimary: true,
            logicalSize: builtInSize
        )
        let external = DisplayInfo(
            id: 2,
            persistentIdentifier: "old-external-uuid",
            isBuiltIn: false,
            logicalSize: externalSize
        )
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())
        let replacement = DisplayInfo(
            id: 2,
            persistentIdentifier: "new-external-uuid",
            isBuiltIn: false,
            logicalSize: externalSize
        )

        XCTAssertFalse(GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn, replacement]))
    }

    func testSnapshotWithMatchingPersistentIdentifierButDifferentSizeIsInvalid() {
        let builtIn = DisplayInfo(
            id: 1,
            persistentIdentifier: "built-in-uuid",
            isBuiltIn: true,
            isPrimary: true,
            logicalSize: builtInSize
        )
        let external = DisplayInfo(
            id: 2,
            persistentIdentifier: "external-uuid",
            isBuiltIn: false,
            logicalSize: externalSize
        )
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())
        let resizedExternal = DisplayInfo(
            id: 42,
            persistentIdentifier: "external-uuid",
            isBuiltIn: false,
            logicalSize: CGSize(width: 1920, height: 1080)
        )

        XCTAssertFalse(
            GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn, resizedExternal])
        )
    }

    func testSnapshotWithDifferentDisplayCountIsInvalid() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)
        let third = TestDisplays.make(id: 3, size: externalSize, isBuiltIn: false)
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())

        XCTAssertFalse(GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn, external, third]))
    }

    func testSnapshotWithMirroredDisplayIsInvalid() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        var external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())
        external.isMirrored = true

        XCTAssertFalse(GeometryValidator.validateSnapshot(snapshot, currentDisplays: [builtIn, external]))
    }

    func testSnapshotModelAccessors() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)
        let snapshot = DisplaySnapshot(displays: [builtIn, external], primaryID: 1, capturedAt: Date())

        XCTAssertEqual(snapshot.primaryDisplay?.id, 1)
        XCTAssertEqual(snapshot.builtIn?.id, 1)
        XCTAssertEqual(snapshot.external?.id, 2)
    }

    // MARK: - Helpers

    private func validate(_ result: DisplayLayoutResult) -> GeometryValidator.ValidationError? {
        GeometryValidator.validate(
            result: result,
            builtInSize: builtInSize,
            externalSize: externalSize,
            primary: .builtIn,
            preset: .horizontalExternalLeft,
            alignment: .center
        )
    }
}
