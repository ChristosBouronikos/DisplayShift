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

/// Closes the partial-coverage gaps from `Docs/reviews/test-coverage-audit.md`
/// for spec items #4 (odd logical dimensions), #5 (HiDPI/Retina classifier)
/// and #6 (portrait external monitor).
///
/// The rounding contract pinned here: `DisplayLayoutEngine` rounds the
/// centring offset with `FloatingPoint.rounded()`, i.e. **half away from
/// zero** (`−0.5 → −1`, `+0.5 → +1`, `−225.5 → −226`). If the engine ever
/// switches to `.toNearestOrEven` or truncation, `testHalfPointOffsetsRoundAwayFromZero`
/// and the exact tables below fail loudly instead of silently shifting.
final class EngineEdgeCaseTests: XCTestCase {

    // MARK: - Fixtures

    /// Even built-in panel paired with an external whose width *and* height
    /// are odd. Both axis half-differences land exactly on `.5`.
    private let evenBuiltIn = CGSize(width: 1470, height: 956)
    private let oddExternal = CGSize(width: 1921, height: 1081)

    /// Built-in and external both fully odd (audit example): every half
    /// difference is a whole number, so rounding must be a no-op.
    private let bothOddBuiltIn = CGSize(width: 1471, height: 957)
    private let bothOddExternal = CGSize(width: 1921, height: 1081)

    /// Height difference of exactly one point: the offset is exactly `±0.5`,
    /// which pins the rounding *direction*.
    private let halfPointExternal = CGSize(width: 1921, height: 957)

    /// Rotated external monitor (landscape panel used in portrait).
    private let portraitExternal = CGSize(width: 1440, height: 2560)

    // MARK: - Helpers

    private func assertIntegral(
        _ result: DisplayLayoutResult,
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for (name, point) in [("built-in", result.builtInOrigin), ("external", result.externalOrigin)] {
            XCTAssertEqual(point.x, point.x.rounded(), accuracy: 0, "\(label): \(name) origin x must be an exact integer")
            XCTAssertEqual(point.y, point.y.rounded(), accuracy: 0, "\(label): \(name) origin y must be an exact integer")
        }
    }

    private func assertPrimaryAtOrigin(
        _ result: DisplayLayoutResult,
        primary: PrimaryDisplay,
        preset: ArrangementPreset,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let primaryOrigin = primary == .builtIn ? result.builtInOrigin : result.externalOrigin
        XCTAssertEqual(
            primaryOrigin, .zero,
            "\(preset.rawValue) with \(primary == .builtIn ? "built-in" : "external") primary must normalize the primary to (0, 0)",
            file: file, line: line
        )
    }

    /// Asserts the non-primary display's cross-axis coordinate equals the
    /// engine's raw centring half-difference `(container − other) / 2` within
    /// 1 pt (exactly `±rawHalf` modulo the ≤ 0.5 rounding), matching the
    /// audit's "|centring offset − (He − Hm)/2| ≤ 1" requirement.
    private func assertCentringWithinOnePoint(
        _ result: DisplayLayoutResult,
        builtInSize: CGSize,
        externalSize: CGSize,
        preset: ArrangementPreset,
        primary: PrimaryDisplay,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // Which display owns the shared edge (the centring container).
        let container: PrimaryDisplay
        let rawHalf: Double
        switch preset {
        case .horizontalExternalRight:
            container = .builtIn
            rawHalf = (Double(builtInSize.height) - Double(externalSize.height)) / 2
        case .horizontalExternalLeft:
            container = .external
            rawHalf = (Double(externalSize.height) - Double(builtInSize.height)) / 2
        case .verticalExternalAbove:
            container = .external
            rawHalf = (Double(externalSize.width) - Double(builtInSize.width)) / 2
        case .verticalExternalBelow:
            container = .builtIn
            rawHalf = (Double(builtInSize.width) - Double(externalSize.width)) / 2
        }

        // The primary is normalized to the origin, so the other display
        // carries the centring offset: +rawHalf when the other display is the
        // offset one, −rawHalf when the primary itself was the offset one.
        let otherIsOffset = primary == container
        let expected = otherIsOffset ? rawHalf : -rawHalf
        let actual = primary == .builtIn ? result.externalOrigin : result.builtInOrigin
        let actualCross = preset.isHorizontal ? actual.y : actual.x
        let axis = preset.isHorizontal ? "y" : "x"
        XCTAssertEqual(
            Double(actualCross), expected, accuracy: 1,
            "\(preset.rawValue)/\(primary == .builtIn ? "builtIn" : "external"): centring \(axis) offset must equal (±)the raw half-difference \(expected) within 1 pt",
            file: file, line: line
        )
    }

    private func assertOrigin(
        _ actual: CGPoint,
        _ expected: CGPoint,
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(actual, expected, label, file: file, line: line)
    }

    // MARK: - Spec #4: exact origins for odd dimensions (all presets × primaries)

    func testOddDimensionsProduceExactIntegersForHorizontalPresets() throws {
        // built-in 1470×956 (even), external 1921×1081 (both odd):
        // height half-difference = (956 − 1081)/2 = −62.5 → −63 away from zero.
        let expectedWithBuiltInPrimary: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: -1921, y: -63),
            .horizontalExternalRight: CGPoint(x: 1470, y: -63)
        ]
        let expectedWithExternalPrimary: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: 1921, y: 63),
            .horizontalExternalRight: CGPoint(x: -1470, y: 63)
        ]

        for preset in [ArrangementPreset.horizontalExternalLeft, ArrangementPreset.horizontalExternalRight] {
            let withBuiltInPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: oddExternal,
                primary: .builtIn, preset: preset)
            assertPrimaryAtOrigin(withBuiltInPrimary, primary: .builtIn, preset: preset)
            assertOrigin(
                withBuiltInPrimary.externalOrigin, try XCTUnwrap(expectedWithBuiltInPrimary[preset]),
                "\(preset.rawValue), built-in primary: exact rounded offset")
            assertIntegral(withBuiltInPrimary, "\(preset.rawValue)/builtIn")

            let withExternalPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: oddExternal,
                primary: .external, preset: preset)
            assertPrimaryAtOrigin(withExternalPrimary, primary: .external, preset: preset)
            assertOrigin(
                withExternalPrimary.builtInOrigin, try XCTUnwrap(expectedWithExternalPrimary[preset]),
                "\(preset.rawValue), external primary: exact rounded offset")
            assertIntegral(withExternalPrimary, "\(preset.rawValue)/external")
        }
    }

    func testOddDimensionsProduceExactIntegersForVerticalPresets() throws {
        // Width half-difference = (1921 − 1470)/2 = 225.5 → 226 away from zero.
        let expectedWithBuiltInPrimary: [ArrangementPreset: CGPoint] = [
            .verticalExternalAbove: CGPoint(x: -226, y: -1081),
            .verticalExternalBelow: CGPoint(x: -226, y: 956)
        ]
        let expectedWithExternalPrimary: [ArrangementPreset: CGPoint] = [
            .verticalExternalAbove: CGPoint(x: 226, y: 1081),
            .verticalExternalBelow: CGPoint(x: 226, y: -956)
        ]

        for preset in [ArrangementPreset.verticalExternalAbove, ArrangementPreset.verticalExternalBelow] {
            let withBuiltInPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: oddExternal,
                primary: .builtIn, preset: preset)
            assertPrimaryAtOrigin(withBuiltInPrimary, primary: .builtIn, preset: preset)
            assertOrigin(
                withBuiltInPrimary.externalOrigin, try XCTUnwrap(expectedWithBuiltInPrimary[preset]),
                "\(preset.rawValue), built-in primary: exact rounded offset")
            assertIntegral(withBuiltInPrimary, "\(preset.rawValue)/builtIn")

            let withExternalPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: oddExternal,
                primary: .external, preset: preset)
            assertPrimaryAtOrigin(withExternalPrimary, primary: .external, preset: preset)
            assertOrigin(
                withExternalPrimary.builtInOrigin, try XCTUnwrap(expectedWithExternalPrimary[preset]),
                "\(preset.rawValue), external primary: exact rounded offset")
            assertIntegral(withExternalPrimary, "\(preset.rawValue)/external")
        }
    }

    /// Pins the rounding *direction*: a raw offset of exactly `±0.5` must
    /// round away from zero (`−0.5 → −1`, `+0.5 → +1`), not to even, not to
    /// zero, and not truncate.
    func testHalfPointOffsetsRoundAwayFromZero() throws {
        // Height difference of exactly one point → raw offset ±0.5.
        let expectedWithBuiltInPrimary: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: -1921, y: -1),
            .horizontalExternalRight: CGPoint(x: 1470, y: -1),
            .verticalExternalAbove: CGPoint(x: -226, y: -957),
            .verticalExternalBelow: CGPoint(x: -226, y: 956)
        ]
        let expectedWithExternalPrimary: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: 1921, y: 1),
            .horizontalExternalRight: CGPoint(x: -1470, y: 1),
            .verticalExternalAbove: CGPoint(x: 226, y: 957),
            .verticalExternalBelow: CGPoint(x: 226, y: -956)
        ]

        for preset in ArrangementPreset.allCases {
            let withBuiltInPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: halfPointExternal,
                primary: .builtIn, preset: preset)
            assertOrigin(
                withBuiltInPrimary.externalOrigin, try XCTUnwrap(expectedWithBuiltInPrimary[preset]),
                "\(preset.rawValue), built-in primary: ±0.5 must round away from zero")
            assertIntegral(withBuiltInPrimary, "\(preset.rawValue)/builtIn")

            let withExternalPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: halfPointExternal,
                primary: .external, preset: preset)
            assertOrigin(
                withExternalPrimary.builtInOrigin, try XCTUnwrap(expectedWithExternalPrimary[preset]),
                "\(preset.rawValue), external primary: ±0.5 must round away from zero")
            assertIntegral(withExternalPrimary, "\(preset.rawValue)/external")
        }
    }

    /// Both dimensions odd on *both* displays: every half difference is a
    /// whole number, so all eight combinations must be exact integers, keep
    /// the primary at the origin, and pass the geometry validator.
    func testBothOddDimensionsProduceExactIntegersWithValidatorPassing() throws {
        for preset in ArrangementPreset.allCases {
            for primary in [PrimaryDisplay.builtIn, .external] {
                let result = try DisplayLayoutEngine.origins(
                    builtInSize: bothOddBuiltIn, externalSize: bothOddExternal,
                    primary: primary, preset: preset)
                assertPrimaryAtOrigin(result, primary: primary, preset: preset)
                assertIntegral(result, "\(preset.rawValue)/\(primary == .builtIn ? "builtIn" : "external")")

                let validationError = GeometryValidator.validate(
                    result: result,
                    builtInSize: bothOddBuiltIn,
                    externalSize: bothOddExternal,
                    primary: primary,
                    preset: preset,
                    alignment: .center)
                XCTAssertNil(
                    validationError,
                    "\(preset.rawValue)/\(primary == .builtIn ? "builtIn" : "external"): both-odd layout must validate")
            }
        }
    }

    /// Generic invariant demanded by the audit: for every preset × primary on
    /// both odd-dimension pairs, the produced centring offset stays within
    /// 1 pt of the raw half-difference.
    func testOddDimensionCentringOffsetMatchesHalfDifferenceWithinOnePoint() throws {
        let pairs: [(builtInSize: CGSize, externalSize: CGSize)] = [
            (evenBuiltIn, oddExternal),
            (evenBuiltIn, halfPointExternal)
        ]

        for pair in pairs {
            for preset in ArrangementPreset.allCases {
                for primary in [PrimaryDisplay.builtIn, .external] {
                    let result = try DisplayLayoutEngine.origins(
                        builtInSize: pair.builtInSize, externalSize: pair.externalSize,
                        primary: primary, preset: preset)
                    assertCentringWithinOnePoint(
                        result,
                        builtInSize: pair.builtInSize,
                        externalSize: pair.externalSize,
                        preset: preset,
                        primary: primary)
                }
            }
        }
    }

    // MARK: - Spec #5: HiDPI/Retina classifier

    /// The implementation's exact contract
    /// (`DisplayDiscoveryService.scalingDescription(pixelSize:logicalSize:)`):
    /// max(horizontalRatio, verticalRatio); within 0.2 of 2 → "HiDPI (2x)";
    /// above 1.05 → "HiDPI"; otherwise "Standard"; unusable input → nil.
    private func assertScalingDescription(
        _ expected: String?,
        pixelSize: CGSize?,
        logicalSize: CGSize,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let actual = DisplayDiscoveryService.scalingDescription(pixelSize: pixelSize, logicalSize: logicalSize)
        XCTAssertEqual(
            actual, expected,
            "scalingDescription(pixelSize: \(String(describing: pixelSize)), logicalSize: \(logicalSize))",
            file: file, line: line
        )
    }

    private let retinaLogical = CGSize(width: 1920, height: 1080)

    func testExactTwoTimesScalingReportsHiDPI2x() {
        assertScalingDescription(
            "HiDPI (2x)",
            pixelSize: CGSize(width: 3840, height: 2160),
            logicalSize: retinaLogical)
    }

    /// The "2x" band is ±0.2 around 2.0, so 1.9 and 2.1 still count as 2x.
    func testScalingRatioInsideTwoTimesBandReportsHiDPI2x() {
        assertScalingDescription(
            "HiDPI (2x)",
            pixelSize: CGSize(width: 3648, height: 2052),   // exactly 1.9×
            logicalSize: retinaLogical)
        assertScalingDescription(
            "HiDPI (2x)",
            pixelSize: CGSize(width: 4032, height: 2268),   // exactly 2.1×
            logicalSize: retinaLogical)
    }

    func testFractionalScalingReportsPlainHiDPI() {
        assertScalingDescription(
            "HiDPI",
            pixelSize: CGSize(width: 2880, height: 1620),   // exactly 1.5×
            logicalSize: retinaLogical)
        assertScalingDescription(
            "HiDPI",
            pixelSize: CGSize(width: 1100, height: 1100),   // 1.1×
            logicalSize: CGSize(width: 1000, height: 1000))
    }

    /// A rotated panel swaps the pixel and logical axes. The classifier uses
    /// the *larger* axis ratio; 2560/1440 ≈ 1.78 is outside the ±0.2 "2x"
    /// band, so the result is "HiDPI" — not "HiDPI (2x)" as the audit
    /// assumed (see Docs/reviews/test-coverage-audit.md M5).
    func testRotatedDisplayClassificationUsesLargerAxisRatio() {
        assertScalingDescription(
            "HiDPI",
            pixelSize: CGSize(width: 2560, height: 1440),
            logicalSize: CGSize(width: 1440, height: 2560))
        // A rotated panel that *is* 2x on both axes (pixel axes swap together
        // with the logical axes) still reports 2x.
        assertScalingDescription(
            "HiDPI (2x)",
            pixelSize: CGSize(width: 2880, height: 5120),
            logicalSize: CGSize(width: 1440, height: 2560))
    }

    func testOneToOneScalingReportsStandard() {
        assertScalingDescription(
            "Standard",
            pixelSize: CGSize(width: 1920, height: 1080),
            logicalSize: retinaLogical)
    }

    /// Exactly 1.05 is *not* "above 1.05": the boundary reports Standard.
    func testUpscaleBoundaryRatioReportsStandard() {
        assertScalingDescription(
            "Standard",
            pixelSize: CGSize(width: 2016, height: 1134),   // exactly 1.05×
            logicalSize: retinaLogical)
    }

    func testDownscaledPixelRatioReportsStandard() {
        assertScalingDescription(
            "Standard",
            pixelSize: CGSize(width: 960, height: 540),     // 0.5×
            logicalSize: retinaLogical)
    }

    func testNilPixelSizeReportsNilDescription() {
        assertScalingDescription(nil, pixelSize: nil, logicalSize: retinaLogical)
    }

    func testNonPositivePixelDimensionsReportNilDescription() {
        assertScalingDescription(
            nil,
            pixelSize: CGSize(width: 0, height: 2160),
            logicalSize: retinaLogical)
        assertScalingDescription(
            nil,
            pixelSize: CGSize(width: 3840, height: 0),
            logicalSize: retinaLogical)
        assertScalingDescription(
            nil,
            pixelSize: CGSize(width: -3840, height: 2160),
            logicalSize: retinaLogical)
    }

    func testNonPositiveLogicalDimensionsReportNilDescription() {
        assertScalingDescription(
            nil,
            pixelSize: CGSize(width: 3840, height: 2160),
            logicalSize: CGSize(width: 0, height: 1080))
        assertScalingDescription(
            nil,
            pixelSize: CGSize(width: 3840, height: 2160),
            logicalSize: CGSize(width: -1920, height: 1080))
    }

    // MARK: - Spec #6: portrait external monitor (1440×2560)

    func testPortraitExternalExactOriginsForHorizontalPresets() throws {
        // Cross axis is y: the portrait display is centred on the long axis.
        let expectedWithBuiltInPrimary: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: -1440, y: -802),   // (956 − 2560)/2 = −802 exactly
            .horizontalExternalRight: CGPoint(x: 1470, y: -802)
        ]
        let expectedWithExternalPrimary: [ArrangementPreset: CGPoint] = [
            .horizontalExternalLeft: CGPoint(x: 1440, y: 802),
            .horizontalExternalRight: CGPoint(x: -1470, y: 802)
        ]

        for preset in [ArrangementPreset.horizontalExternalLeft, ArrangementPreset.horizontalExternalRight] {
            let withBuiltInPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: portraitExternal,
                primary: .builtIn, preset: preset)
            assertPrimaryAtOrigin(withBuiltInPrimary, primary: .builtIn, preset: preset)
            assertOrigin(
                withBuiltInPrimary.externalOrigin, try XCTUnwrap(expectedWithBuiltInPrimary[preset]),
                "\(preset.rawValue), built-in primary: exact portrait offset")
            assertIntegral(withBuiltInPrimary, "\(preset.rawValue)/builtIn")

            let withExternalPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: portraitExternal,
                primary: .external, preset: preset)
            assertPrimaryAtOrigin(withExternalPrimary, primary: .external, preset: preset)
            assertOrigin(
                withExternalPrimary.builtInOrigin, try XCTUnwrap(expectedWithExternalPrimary[preset]),
                "\(preset.rawValue), external primary: exact portrait offset")
            assertIntegral(withExternalPrimary, "\(preset.rawValue)/external")
        }
    }

    func testPortraitExternalExactOriginsForVerticalPresets() throws {
        // Cross axis is x: (1440 − 1470)/2 = −15 exactly for "above",
        // (1470 − 1440)/2 = +15 exactly for "below"; no rounding needed.
        let expectedWithBuiltInPrimary: [ArrangementPreset: CGPoint] = [
            .verticalExternalAbove: CGPoint(x: 15, y: -2560),
            .verticalExternalBelow: CGPoint(x: 15, y: 956)
        ]
        let expectedWithExternalPrimary: [ArrangementPreset: CGPoint] = [
            .verticalExternalAbove: CGPoint(x: -15, y: 2560),
            .verticalExternalBelow: CGPoint(x: -15, y: -956)
        ]

        for preset in [ArrangementPreset.verticalExternalAbove, ArrangementPreset.verticalExternalBelow] {
            let withBuiltInPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: portraitExternal,
                primary: .builtIn, preset: preset)
            assertPrimaryAtOrigin(withBuiltInPrimary, primary: .builtIn, preset: preset)
            assertOrigin(
                withBuiltInPrimary.externalOrigin, try XCTUnwrap(expectedWithBuiltInPrimary[preset]),
                "\(preset.rawValue), built-in primary: exact portrait offset")
            assertIntegral(withBuiltInPrimary, "\(preset.rawValue)/builtIn")

            let withExternalPrimary = try DisplayLayoutEngine.origins(
                builtInSize: evenBuiltIn, externalSize: portraitExternal,
                primary: .external, preset: preset)
            assertPrimaryAtOrigin(withExternalPrimary, primary: .external, preset: preset)
            assertOrigin(
                withExternalPrimary.builtInOrigin, try XCTUnwrap(expectedWithExternalPrimary[preset]),
                "\(preset.rawValue), external primary: exact portrait offset")
            assertIntegral(withExternalPrimary, "\(preset.rawValue)/external")
        }
    }

    /// Every portrait arrangement must produce geometry the validator accepts
    /// (adjacent, non-overlapping, primary unmoved, in range) for both
    /// primaries — including the horizontal presets the existing suite skips.
    func testPortraitExternalLayoutsPassGeometryValidatorForAllPresetsAndPrimaries() throws {
        for preset in ArrangementPreset.allCases {
            for primary in [PrimaryDisplay.builtIn, .external] {
                let result = try DisplayLayoutEngine.origins(
                    builtInSize: evenBuiltIn, externalSize: portraitExternal,
                    primary: primary, preset: preset)

                let validationError = GeometryValidator.validate(
                    result: result,
                    builtInSize: evenBuiltIn,
                    externalSize: portraitExternal,
                    primary: primary,
                    preset: preset,
                    alignment: .center)
                XCTAssertNil(
                    validationError,
                    "\(preset.rawValue)/\(primary == .builtIn ? "builtIn" : "external"): portrait layout must validate")

                // The tall portrait frame stays inside the Int32 range.
                let frames = [
                    CGRect(origin: result.builtInOrigin, size: evenBuiltIn),
                    CGRect(origin: result.externalOrigin, size: portraitExternal)
                ]
                for frame in frames {
                    XCTAssertLessThanOrEqual(frame.maxY, CGFloat(Int32.max))
                    XCTAssertGreaterThanOrEqual(frame.minY, CGFloat(Int32.min))
                }
            }
        }
    }

    func testPortraitExternalCentringOffsetMatchesHalfDifferenceWithinOnePoint() throws {
        for preset in ArrangementPreset.allCases {
            for primary in [PrimaryDisplay.builtIn, .external] {
                let result = try DisplayLayoutEngine.origins(
                    builtInSize: evenBuiltIn, externalSize: portraitExternal,
                    primary: primary, preset: preset)
                assertCentringWithinOnePoint(
                    result,
                    builtInSize: evenBuiltIn,
                    externalSize: portraitExternal,
                    preset: preset,
                    primary: primary)
            }
        }
    }
}
