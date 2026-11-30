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

final class DisplayLayoutEngineTests: XCTestCase {
    private let equalSize = CGSize(width: 1920, height: 1080)
    private let builtInSize = CGSize(width: 1470, height: 956)
    private let externalSize = CGSize(width: 2560, height: 1440)
    private let alternateBuiltInSize = CGSize(width: 1512, height: 982)
    private let alternateExternalSize = CGSize(width: 1920, height: 1080)
    private let portraitExternalSize = CGSize(width: 1440, height: 2560)

    // MARK: - Equal-sized displays

    func testEqualSizedDisplaysWithBuiltInPrimary() throws {
        let expected: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: -1920, y: 0),
            .horizontalExternalRight: CGPoint(x: 1920, y: 0),
            .verticalExternalAbove: CGPoint(x: 0, y: -1080),
            .verticalExternalBelow: CGPoint(x: 0, y: 1080)
        ]

        for preset in ArrangementPreset.allCases {
            let result = try DisplayLayoutEngine.origins(
                builtInSize: equalSize,
                externalSize: equalSize,
                primary: .builtIn,
                preset: preset
            )
            let externalOrigin = try XCTUnwrap(expected[preset])
            XCTAssertEqual(result.builtInOrigin, .zero, "built-in must be at origin for \(preset.rawValue)")
            assertOrigin(result.externalOrigin, externalOrigin, preset.rawValue)
        }
    }

    func testEqualSizedDisplaysWithExternalPrimary() throws {
        let expectedBuiltIn: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: 1920, y: 0),
            .horizontalExternalRight: CGPoint(x: -1920, y: 0),
            .verticalExternalAbove: CGPoint(x: 0, y: 1080),
            .verticalExternalBelow: CGPoint(x: 0, y: -1080)
        ]

        for preset in ArrangementPreset.allCases {
            let result = try DisplayLayoutEngine.origins(
                builtInSize: equalSize,
                externalSize: equalSize,
                primary: .external,
                preset: preset
            )
            let builtInOrigin = try XCTUnwrap(expectedBuiltIn[preset])
            XCTAssertEqual(result.externalOrigin, .zero, "external must be at origin for \(preset.rawValue)")
            assertOrigin(result.builtInOrigin, builtInOrigin, preset.rawValue)
        }
    }

    // MARK: - Differently sized displays

    func testDifferentlySizedDisplaysWithBuiltInPrimary() throws {
        let expected: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: -2560, y: -242),
            .horizontalExternalRight: CGPoint(x: 1470, y: -242),
            .verticalExternalAbove: CGPoint(x: -545, y: -1440),
            .verticalExternalBelow: CGPoint(x: -545, y: 956)
        ]

        for preset in ArrangementPreset.allCases {
            let result = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .builtIn,
                preset: preset
            )
            XCTAssertEqual(result.builtInOrigin, .zero, preset.rawValue)
            assertOrigin(result.externalOrigin, try XCTUnwrap(expected[preset]), preset.rawValue)
        }
    }

    func testDifferentlySizedDisplaysWithExternalPrimary() throws {
        let expectedBuiltIn: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: 2560, y: 242),
            .horizontalExternalRight: CGPoint(x: -1470, y: 242),
            .verticalExternalAbove: CGPoint(x: 545, y: 1440),
            .verticalExternalBelow: CGPoint(x: 545, y: -956)
        ]

        for preset in ArrangementPreset.allCases {
            let result = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .external,
                preset: preset
            )
            XCTAssertEqual(result.externalOrigin, .zero, preset.rawValue)
            assertOrigin(result.builtInOrigin, try XCTUnwrap(expectedBuiltIn[preset]), preset.rawValue)
        }
    }

    func testAlternateDisplaySizesWithExternalPrimary() throws {
        let expectedBuiltIn: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: 1920, y: 49),
            .horizontalExternalRight: CGPoint(x: -1512, y: 49),
            .verticalExternalAbove: CGPoint(x: 204, y: 1080),
            .verticalExternalBelow: CGPoint(x: 204, y: -982)
        ]

        for preset in ArrangementPreset.allCases {
            let result = try DisplayLayoutEngine.origins(
                builtInSize: alternateBuiltInSize,
                externalSize: alternateExternalSize,
                primary: .external,
                preset: preset
            )
            XCTAssertEqual(result.externalOrigin, .zero, preset.rawValue)
            assertOrigin(result.builtInOrigin, try XCTUnwrap(expectedBuiltIn[preset]), preset.rawValue)
        }
    }

    // MARK: - Retina / HiDPI

    func testRetinaDisplayUsesLogicalSizeOnly() throws {
        let retinaBuiltIn = TestDisplays.make(
            id: 1,
            size: CGSize(width: 1470, height: 956),
            isBuiltIn: true,
            isPrimary: true,
            pixelSize: CGSize(width: 2940, height: 1912)
        )

        let result = try DisplayLayoutEngine.origins(
            builtInSize: retinaBuiltIn.logicalSize,
            externalSize: externalSize,
            primary: .builtIn,
            preset: .horizontalExternalLeft
        )

        assertOrigin(result.externalOrigin, CGPoint(x: -2560, y: -242), "logical points, not pixels")
        // The pixel width (2940) must not influence the result.
        XCTAssertNotEqual(result.externalOrigin.x, -2940)
        XCTAssertNotEqual(result.externalOrigin.x, -1470)
    }

    // MARK: - Portrait external display

    func testPortraitExternalDisplayVerticalAbove() throws {
        let builtInPrimary = try DisplayLayoutEngine.origins(
            builtInSize: builtInSize,
            externalSize: portraitExternalSize,
            primary: .builtIn,
            preset: .verticalExternalAbove
        )
        XCTAssertEqual(builtInPrimary.builtInOrigin, .zero)
        assertOrigin(builtInPrimary.externalOrigin, CGPoint(x: 15, y: -2560))

        let externalPrimary = try DisplayLayoutEngine.origins(
            builtInSize: builtInSize,
            externalSize: portraitExternalSize,
            primary: .external,
            preset: .verticalExternalAbove
        )
        XCTAssertEqual(externalPrimary.externalOrigin, .zero)
        assertOrigin(externalPrimary.builtInOrigin, CGPoint(x: -15, y: 2560))
    }

    func testPortraitExternalDisplayVerticalBelow() throws {
        let builtInPrimary = try DisplayLayoutEngine.origins(
            builtInSize: builtInSize,
            externalSize: portraitExternalSize,
            primary: .builtIn,
            preset: .verticalExternalBelow
        )
        XCTAssertEqual(builtInPrimary.builtInOrigin, .zero)
        assertOrigin(builtInPrimary.externalOrigin, CGPoint(x: 15, y: 956))

        let externalPrimary = try DisplayLayoutEngine.origins(
            builtInSize: builtInSize,
            externalSize: portraitExternalSize,
            primary: .external,
            preset: .verticalExternalBelow
        )
        XCTAssertEqual(externalPrimary.externalOrigin, .zero)
        assertOrigin(externalPrimary.builtInOrigin, CGPoint(x: -15, y: -956))
    }

    // MARK: - Alignments

    func testHorizontalAlignments() throws {
        let expectedLeft: [AlignmentMode: CGPoint] = [
            .top: CGPoint(x: -2560, y: 0),
            .center: CGPoint(x: -2560, y: -242),
            .bottom: CGPoint(x: -2560, y: -484)
        ]
        let expectedRight: [AlignmentMode: CGPoint] = [
            .top: CGPoint(x: 1470, y: 0),
            .center: CGPoint(x: 1470, y: -242),
            .bottom: CGPoint(x: 1470, y: -484)
        ]

        for alignment in [AlignmentMode.top, .center, .bottom] {
            let left = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .builtIn,
                preset: .horizontalExternalLeft,
                alignment: alignment
            )
            assertOrigin(left.externalOrigin, try XCTUnwrap(expectedLeft[alignment]), "left/\(alignment.rawValue)")

            let right = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .builtIn,
                preset: .horizontalExternalRight,
                alignment: alignment
            )
            assertOrigin(right.externalOrigin, try XCTUnwrap(expectedRight[alignment]), "right/\(alignment.rawValue)")
        }
    }

    func testVerticalAlignments() throws {
        let expectedAbove: [AlignmentMode: CGPoint] = [
            .left: CGPoint(x: 0, y: -1440),
            .center: CGPoint(x: -545, y: -1440),
            .right: CGPoint(x: -1090, y: -1440)
        ]
        let expectedBelow: [AlignmentMode: CGPoint] = [
            .left: CGPoint(x: 0, y: 956),
            .center: CGPoint(x: -545, y: 956),
            .right: CGPoint(x: -1090, y: 956)
        ]

        for alignment in [AlignmentMode.left, .center, .right] {
            let above = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .builtIn,
                preset: .verticalExternalAbove,
                alignment: alignment
            )
            assertOrigin(above.externalOrigin, try XCTUnwrap(expectedAbove[alignment]), "above/\(alignment.rawValue)")

            let below = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .builtIn,
                preset: .verticalExternalBelow,
                alignment: alignment
            )
            assertOrigin(below.externalOrigin, try XCTUnwrap(expectedBelow[alignment]), "below/\(alignment.rawValue)")
        }
    }

    func testInvalidAlignmentForVerticalPresetThrows() {
        for preset in [ArrangementPreset.verticalExternalAbove, .verticalExternalBelow] {
            for alignment in [AlignmentMode.top, .bottom] {
                XCTAssertThrowsError(
                    try DisplayLayoutEngine.origins(
                        builtInSize: builtInSize,
                        externalSize: externalSize,
                        primary: .builtIn,
                        preset: preset,
                        alignment: alignment
                    ),
                    "\(alignment.rawValue) must be rejected for \(preset.rawValue)"
                ) { error in
                    guard case DisplayConfigurationError.invalidLayout = error else {
                        return XCTFail("expected invalidLayout, got \(error)")
                    }
                }
            }
        }
    }

    func testInvalidAlignmentForHorizontalPresetThrows() {
        for preset in [ArrangementPreset.horizontalExternalLeft, .horizontalExternalRight] {
            for alignment in [AlignmentMode.left, .right] {
                XCTAssertThrowsError(
                    try DisplayLayoutEngine.origins(
                        builtInSize: builtInSize,
                        externalSize: externalSize,
                        primary: .builtIn,
                        preset: preset,
                        alignment: alignment
                    ),
                    "\(alignment.rawValue) must be rejected for \(preset.rawValue)"
                ) { error in
                    guard case DisplayConfigurationError.invalidLayout = error else {
                        return XCTFail("expected invalidLayout, got \(error)")
                    }
                }
            }
        }
    }

    // MARK: - Odd dimensions

    func testOddDimensionsRoundWithinOnePoint() throws {
        let oddBuiltIn = CGSize(width: 1921, height: 956)
        let oddExternal = CGSize(width: 1921, height: 957)

        let left = try DisplayLayoutEngine.origins(
            builtInSize: oddBuiltIn,
            externalSize: oddExternal,
            primary: .builtIn,
            preset: .horizontalExternalLeft
        )
        // Perfect centring would put the external display at y = -0.5.
        XCTAssertLessThanOrEqual(abs(Double(left.externalOrigin.y) - (-0.5)), 1)
        XCTAssertEqual(left.externalOrigin.x, -1921)

        let right = try DisplayLayoutEngine.origins(
            builtInSize: oddBuiltIn,
            externalSize: oddExternal,
            primary: .builtIn,
            preset: .horizontalExternalRight
        )
        XCTAssertLessThanOrEqual(abs(Double(right.externalOrigin.y) - (-0.5)), 1)
        XCTAssertEqual(right.externalOrigin.x, 1921)

        // Every emitted coordinate is integer-valued.
        for origin in [left.externalOrigin, right.externalOrigin] {
            XCTAssertEqual(origin.x, origin.x.rounded())
            XCTAssertEqual(origin.y, origin.y.rounded())
        }
    }

    // MARK: - Adjacency

    func testSharedEdgeIsFlushForEveryCombination() throws {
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
                    let builtIn = CGRect(origin: result.builtInOrigin, size: builtInSize)
                    let external = CGRect(origin: result.externalOrigin, size: externalSize)
                    let context = "\(preset.rawValue)/\(alignment.rawValue)"

                    let intersection = builtIn.intersection(external)
                    XCTAssertTrue(
                        intersection.isNull || intersection.width <= 0 || intersection.height <= 0,
                        "displays overlap for \(context)"
                    )

                    if preset.isHorizontal {
                        let horizontalGap = max(builtIn.minX, external.minX) - min(builtIn.maxX, external.maxX)
                        XCTAssertEqual(horizontalGap, 0, accuracy: 0.0001, "gap for \(context)")
                    } else {
                        let verticalGap = max(builtIn.minY, external.minY) - min(builtIn.maxY, external.maxY)
                        XCTAssertEqual(verticalGap, 0, accuracy: 0.0001, "gap for \(context)")
                    }
                }
            }
        }
    }

    // MARK: - Primary normalization

    func testPrimaryIsAlwaysExactlyAtOrigin() throws {
        for preset in ArrangementPreset.allCases {
            for primary in [PrimaryDisplay.builtIn, .external] {
                let result = try DisplayLayoutEngine.origins(
                    builtInSize: builtInSize,
                    externalSize: externalSize,
                    primary: primary,
                    preset: preset
                )
                let primaryOrigin = primary == .builtIn ? result.builtInOrigin : result.externalOrigin
                XCTAssertEqual(primaryOrigin, .zero, "\(preset.rawValue) / \(primary)")
            }
        }
    }

    func testNegativeCoordinatesForDisplaysAboveAndLeftOfPrimary() throws {
        let above = try DisplayLayoutEngine.origins(
            builtInSize: equalSize,
            externalSize: equalSize,
            primary: .builtIn,
            preset: .verticalExternalAbove
        )
        XCTAssertLessThan(above.externalOrigin.y, 0, "a display above the primary must have negative y")

        let left = try DisplayLayoutEngine.origins(
            builtInSize: equalSize,
            externalSize: equalSize,
            primary: .builtIn,
            preset: .horizontalExternalLeft
        )
        XCTAssertLessThan(left.externalOrigin.x, 0, "a display left of the primary must have negative x")
    }

    func testDefaultAlignmentIsCenter() throws {
        for preset in ArrangementPreset.allCases {
            let implicit = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .builtIn,
                preset: preset
            )
            let explicit = try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: externalSize,
                primary: .builtIn,
                preset: preset,
                alignment: .center
            )
            XCTAssertEqual(implicit, explicit, preset.rawValue)
        }
    }

    // MARK: - Invalid input

    func testNonPositiveOrNonFiniteSizesThrow() {
        let invalidSizes: [CGSize] = [
            CGSize(width: 0, height: 1080),
            CGSize(width: 1920, height: 0),
            CGSize(width: -1920, height: 1080),
            CGSize(width: 1920, height: -1080),
            CGSize(width: CGFloat.infinity, height: 1080),
            CGSize(width: 1920, height: CGFloat.nan)
        ]

        for size in invalidSizes {
            XCTAssertThrowsError(
                try DisplayLayoutEngine.origins(
                    builtInSize: size,
                    externalSize: externalSize,
                    primary: .builtIn,
                    preset: .horizontalExternalLeft
                )
            ) { error in
                guard case DisplayConfigurationError.invalidLayout = error else {
                    return XCTFail("expected invalidLayout for \(size), got \(error)")
                }
            }
        }
    }

    func testHugeSizesAreRejected() {
        let huge = CGSize(width: 2_000_000_000, height: 1080)
        XCTAssertThrowsError(
            try DisplayLayoutEngine.origins(
                builtInSize: huge,
                externalSize: huge,
                primary: .builtIn,
                preset: .horizontalExternalRight
            )
        ) { error in
            guard case DisplayConfigurationError.invalidLayout = error else {
                return XCTFail("expected invalidLayout, got \(error)")
            }
        }

        let beyondInt32 = CGSize(width: 3_000_000_000, height: 1080)
        XCTAssertThrowsError(
            try DisplayLayoutEngine.origins(
                builtInSize: builtInSize,
                externalSize: beyondInt32,
                primary: .builtIn,
                preset: .horizontalExternalLeft
            )
        )
    }

    // MARK: - Helpers

    private func assertOrigin(
        _ point: CGPoint,
        _ expected: CGPoint,
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(point.x, expected.x, accuracy: 0.0001, "x — \(message)", file: file, line: line)
        XCTAssertEqual(point.y, expected.y, accuracy: 0.0001, "y — \(message)", file: file, line: line)
    }
}
