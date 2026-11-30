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

final class MultiDisplayLayoutTests: XCTestCase {
    private func displays() -> [DisplayInfo] {
        [
            TestDisplays.make(id: 1, size: CGSize(width: 1200, height: 800), isBuiltIn: true, isPrimary: true),
            TestDisplays.make(id: 2, size: CGSize(width: 1600, height: 900), origin: CGPoint(x: 1200, y: 0), isBuiltIn: false),
            TestDisplays.make(id: 3, size: CGSize(width: 900, height: 1600), origin: CGPoint(x: -900, y: 0), isBuiltIn: false)
        ]
    }

    func testDefaultTabUsesActiveExternalCount() {
        XCTAssertEqual(DisplayWorkspace.defaultTab(for: Array(displays().prefix(2))), .single)
        XCTAssertEqual(DisplayWorkspace.defaultTab(for: displays()), .multiple)
        var inactive = displays()
        inactive[2].isActive = false
        XCTAssertEqual(DisplayWorkspace.defaultTab(for: inactive), .single)
        XCTAssertEqual(DisplayWorkspace.defaultTab(for: []), .single)
    }

    func testConnectedMixedSizesAndNegativeOriginsAreValid() {
        let draft = MultiDisplayLayout(displays: displays())
        XCTAssertNil(draft.validationError)
        XCTAssertFalse(draft.hasChanges)
    }

    func testMoveSnapsToSharedEdgeAndKeepsPrimaryAnchored() {
        var draft = MultiDisplayLayout(displays: displays())
        draft.move(displayID: 2, to: CGPoint(x: 1208, y: 12), snapDistance: 20)
        XCTAssertEqual(draft.displays[1].origin, CGPoint(x: 1200, y: 0))
        draft.move(displayID: 1, to: CGPoint(x: 500, y: 500), snapDistance: 20)
        XCTAssertEqual(draft.displays[0].origin, .zero)
        XCTAssertNil(draft.validationError)
    }

    func testRotationSwapsExternalDimensionsAndLeavesBuiltInAlone() {
        var draft = MultiDisplayLayout(displays: displays())
        draft.rotate(displayID: 2)
        XCTAssertEqual(draft.displays[1].rotation, 90)
        XCTAssertEqual(draft.displays[1].logicalSize, CGSize(width: 900, height: 1600))
        XCTAssertTrue(draft.hasChanges)
        draft.rotate(displayID: 1)
        XCTAssertEqual(draft.displays[0], displays()[0])
        for _ in 0..<3 { draft.rotate(displayID: 2) }
        XCTAssertEqual(draft.displays[1], displays()[1])
        XCTAssertFalse(draft.hasChanges)
    }

    func testOverlapAndDisconnectedLayoutsCannotBeApplied() {
        var draft = MultiDisplayLayout(displays: displays())
        draft.move(displayID: 2, to: CGPoint(x: 500, y: 0), snapDistance: 0)
        XCTAssertNotNil(draft.validationError)
        draft.move(displayID: 2, to: CGPoint(x: 8000, y: 8000), snapDistance: 0)
        XCTAssertNotNil(draft.validationError)
    }

    func testPlacementButtonsBuildAConnectedStack() {
        var draft = MultiDisplayLayout(displays: displays())
        draft.place(displayID: 2, beside: 1, side: .above)
        draft.place(displayID: 3, beside: 2, side: .above)
        XCTAssertEqual(draft.displays[1].origin, CGPoint(x: -200, y: -900))
        XCTAssertEqual(draft.displays[2].origin, CGPoint(x: 150, y: -2500))
        XCTAssertNil(draft.validationError)
    }

    func testInvalidGeometryAndDuplicateIDsAreRejected() {
        var invalid = displays()
        invalid[1].origin.x = .infinity
        XCTAssertNotNil(MultiDisplayLayout(displays: invalid).validationError)
        invalid = displays()
        invalid[1].id = invalid[0].id
        XCTAssertNotNil(MultiDisplayLayout(displays: invalid).validationError)
    }

    func testTwoExternalDisplaysWorkWithoutBuiltIn() {
        var external = Array(displays().suffix(2))
        external[0].isPrimary = true
        external[0].origin = .zero
        external[1].origin = CGPoint(x: -900, y: 0)
        XCTAssertNil(MultiDisplayLayout(displays: external).validationError)
    }

    func testFailedApplyWithUnchangedBaselineKeepsEditedPreviewCurrent() {
        let live = displays()
        var draft = MultiDisplayLayout(displays: live)
        draft.rotate(displayID: 2)
        draft.place(displayID: 2, beside: 1, side: .above)

        XCTAssertFalse(draft.needsRefresh(for: live))
        XCTAssertTrue(draft.hasChanges)
        XCTAssertEqual(draft.displays[1].rotation, 90)
        var changed = live
        changed[1].origin.y += 100
        XCTAssertTrue(draft.needsRefresh(for: changed))
    }

    func testMatchingMonitorNamesHaveDistinctConsistentLabels() {
        var live = displays()
        live[1].name = "Same Monitor"
        live[2].name = "Same Monitor"
        let draft = MultiDisplayLayout(displays: live)
        XCTAssertEqual(draft.label(for: live[0]), live[0].name)
        XCTAssertEqual(draft.label(for: live[1]), "Same Monitor (1)")
        XCTAssertEqual(draft.label(for: live[2]), "Same Monitor (2)")
    }

    func testSingleExternalPresetsStagePositionsUsingCurrentDraftRotation() throws {
        for primary in [PrimaryDisplay.builtIn, .external] {
            let pair = try TestDisplays.pair(
                builtInSize: CGSize(width: 1200, height: 800),
                externalSize: CGSize(width: 1600, height: 900),
                preset: .horizontalExternalRight, primary: primary)
            let live = [pair.builtIn, pair.external]
            for preset in ArrangementPreset.allCases {
                var draft = MultiDisplayLayout(displays: live)
                draft.rotate(displayID: pair.external.id)
                try draft.stage(preset: preset, alignment: .center)

                let expected = try DisplayLayoutEngine.origins(
                    builtInSize: pair.builtIn.logicalSize,
                    externalSize: CGSize(width: 900, height: 1600),
                    primary: primary, preset: preset)
                XCTAssertEqual(draft.displays[0].origin, expected.builtInOrigin)
                XCTAssertEqual(draft.displays[1].origin, expected.externalOrigin)
                XCTAssertEqual(draft.displays[1].rotation, 90)
                XCTAssertEqual(draft.baseline.displays, live, "preset staging must preserve Undo's original baseline")
                XCTAssertNil(draft.validationError)
            }
        }
    }

    func testSingleExternalPresetRefusesToMoveSubsetOfMultipleDisplays() {
        var draft = MultiDisplayLayout(displays: displays())
        let original = draft

        XCTAssertThrowsError(try draft.stage(preset: .horizontalExternalRight, alignment: .center))
        XCTAssertEqual(draft, original)
    }
}
