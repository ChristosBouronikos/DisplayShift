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

final class ArrangementDetectorTests: XCTestCase {
    private let builtInSize = CGSize(width: 1470, height: 956)
    private let externalSize = CGSize(width: 2560, height: 1440)

    // MARK: - Preset detection

    func testDetectsAllPresetsWithBuiltInPrimary() throws {
        for preset in ArrangementPreset.allCases {
            let pair = try TestDisplays.pair(
                builtInSize: builtInSize,
                externalSize: externalSize,
                preset: preset,
                primary: .builtIn
            )
            XCTAssertEqual(
                ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external),
                DisplayArrangement(preset: preset),
                preset.rawValue
            )
        }
    }

    func testDetectsAllPresetsWithExternalPrimary() throws {
        for preset in ArrangementPreset.allCases {
            let pair = try TestDisplays.pair(
                builtInSize: builtInSize,
                externalSize: externalSize,
                preset: preset,
                primary: .external
            )
            XCTAssertEqual(
                ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external),
                DisplayArrangement(preset: preset),
                preset.rawValue
            )
        }
    }

    func testDetectsNegativeCoordinatePresets() throws {
        // Built-in primary, external above: the external display legitimately
        // sits at negative y.
        let pair = try TestDisplays.pair(
            builtInSize: builtInSize,
            externalSize: externalSize,
            preset: .verticalExternalAbove,
            primary: .builtIn
        )
        XCTAssertLessThan(pair.external.origin.y, 0)
        XCTAssertEqual(
            ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external),
            .verticalExternalAbove
        )
    }

    func testDetectsAlignmentVariantsOfPresets() throws {
        for alignment in [AlignmentMode.top, .center, .bottom] {
            let pair = try TestDisplays.pair(
                builtInSize: builtInSize,
                externalSize: externalSize,
                preset: .horizontalExternalRight,
                primary: .builtIn,
                alignment: alignment
            )
            XCTAssertEqual(
                ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external),
                .horizontalExternalRight,
                alignment.rawValue
            )
        }

        for alignment in [AlignmentMode.left, .center, .right] {
            let pair = try TestDisplays.pair(
                builtInSize: builtInSize,
                externalSize: externalSize,
                preset: .verticalExternalAbove,
                primary: .builtIn,
                alignment: alignment
            )
            XCTAssertEqual(
                ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external),
                .verticalExternalAbove,
                alignment.rawValue
            )
        }
    }

    // MARK: - Custom arrangements

    func testGapYieldsCustom() throws {
        var pair = try TestDisplays.pair(
            builtInSize: builtInSize,
            externalSize: externalSize,
            preset: .horizontalExternalLeft,
            primary: .builtIn
        )
        pair.external.origin.x -= 200

        XCTAssertEqual(ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external), .custom)
    }

    func testDiagonalPlacementYieldsCustom() throws {
        let builtIn = TestDisplays.make(
            id: 1,
            size: builtInSize,
            origin: .zero,
            isBuiltIn: true,
            isPrimary: true
        )
        let external = TestDisplays.make(
            id: 2,
            size: externalSize,
            origin: CGPoint(x: 2000, y: 1200),
            isBuiltIn: false
        )

        XCTAssertEqual(ArrangementDetector.detect(builtIn: builtIn, external: external), .custom)
    }

    func testUnalignedPlacementYieldsCustom() throws {
        var pair = try TestDisplays.pair(
            builtInSize: builtInSize,
            externalSize: externalSize,
            preset: .horizontalExternalLeft,
            primary: .builtIn
        )
        pair.external.origin.y += 100

        XCTAssertEqual(ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external), .custom)
    }

    func testUnalignedVerticalPlacementYieldsCustom() throws {
        var pair = try TestDisplays.pair(
            builtInSize: builtInSize,
            externalSize: externalSize,
            preset: .verticalExternalBelow,
            primary: .external
        )
        pair.external.origin.x += 120

        XCTAssertEqual(ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external), .custom)
    }

    // MARK: - Unavailable

    func testMirroredYieldsUnavailable() throws {
        var pair = try TestDisplays.pair(
            builtInSize: builtInSize,
            externalSize: externalSize,
            preset: .horizontalExternalRight,
            primary: .builtIn
        )
        pair.external.isMirrored = true

        XCTAssertEqual(ArrangementDetector.detect(builtIn: pair.builtIn, external: pair.external), .unavailable)
    }

    func testMissingDisplayYieldsUnavailable() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false)

        XCTAssertEqual(ArrangementDetector.detect(builtIn: builtIn, external: nil), .unavailable)
        XCTAssertEqual(ArrangementDetector.detect(builtIn: nil, external: external), .unavailable)
        XCTAssertEqual(ArrangementDetector.detect(builtIn: nil, external: nil), .unavailable)
    }

    func testInactiveDisplayYieldsUnavailable() {
        var builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(id: 2, size: externalSize, isBuiltIn: false, isPrimary: false)
        builtIn.isActive = false

        XCTAssertEqual(ArrangementDetector.detect(builtIn: builtIn, external: external), .unavailable)
    }

    // MARK: - Orientation inference

    func testInferOrientationForSideBySideDisplays() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(
            id: 2,
            size: externalSize,
            origin: CGPoint(x: 1470, y: 0),
            isBuiltIn: false
        )

        XCTAssertEqual(ArrangementDetector.inferOrientation(builtIn: builtIn, external: external), .horizontal)
    }

    func testInferOrientationForSideBySideWithOffset() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(
            id: 2,
            size: externalSize,
            origin: CGPoint(x: 1470, y: 200),
            isBuiltIn: false
        )

        XCTAssertEqual(ArrangementDetector.inferOrientation(builtIn: builtIn, external: external), .horizontal)
    }

    func testInferOrientationForStackedDisplays() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(
            id: 2,
            size: externalSize,
            origin: CGPoint(x: 0, y: -1440),
            isBuiltIn: false
        )

        XCTAssertEqual(ArrangementDetector.inferOrientation(builtIn: builtIn, external: external), .vertical)
    }

    func testInferOrientationForDiagonalDisplaysIsNil() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(
            id: 2,
            size: externalSize,
            origin: CGPoint(x: 1470, y: 956),
            isBuiltIn: false
        )

        XCTAssertNil(ArrangementDetector.inferOrientation(builtIn: builtIn, external: external))
    }

    func testInferOrientationForOverlappingDisplaysIsNil() {
        let builtIn = TestDisplays.make(id: 1, size: builtInSize, isBuiltIn: true, isPrimary: true)
        let external = TestDisplays.make(
            id: 2,
            size: externalSize,
            origin: CGPoint(x: 500, y: 500),
            isBuiltIn: false
        )

        XCTAssertNil(ArrangementDetector.inferOrientation(builtIn: builtIn, external: external))
    }

    // MARK: - Arrangement model mapping

    func testPresetMappingRoundTrips() {
        for preset in ArrangementPreset.allCases {
            let arrangement = DisplayArrangement(preset: preset)
            XCTAssertEqual(arrangement.preset, preset, preset.rawValue)
            XCTAssertEqual(arrangement.rawValue, preset.rawValue)
        }
        XCTAssertNil(DisplayArrangement.custom.preset)
        XCTAssertNil(DisplayArrangement.unavailable.preset)
    }

    func testReversedVariantIsInvolutive() {
        for preset in ArrangementPreset.allCases {
            XCTAssertEqual(preset.reversedVariant.reversedVariant, preset, preset.rawValue)
            XCTAssertNotEqual(preset.reversedVariant, preset, preset.rawValue)
            XCTAssertEqual(preset.reversedVariant.isHorizontal, preset.isHorizontal, preset.rawValue)
        }
    }
}
