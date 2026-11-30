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
import AppKit
@testable import DisplayShift

final class SettingsWindowTests: XCTestCase {
    @MainActor
    func testSettingsOpensReusesAndReopensTheSameWindow() throws {
        let delegate = AppDelegate()

        delegate.openSettings()
        let first = try XCTUnwrap(NSApp.windows.first { $0.title == "DisplayShift Settings" && $0.isVisible })
        defer { first.close() }

        delegate.openSettings()
        let visible = NSApp.windows.filter { $0.title == "DisplayShift Settings" && $0.isVisible }
        XCTAssertEqual(visible.count, 1)
        XCTAssertTrue(visible.first === first)

        first.close()
        XCTAssertFalse(first.isVisible)
        delegate.openSettings()
        XCTAssertTrue(first.isVisible, "closing Settings must not make the next click a no-op")
    }
}
