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
@testable import DisplayShift

/// `DisplayProviding` double that returns a fixed list and counts reads.
final class MockDisplayProvider: DisplayProviding {
    var displays: [DisplayInfo]
    private(set) var currentDisplaysCallCount = 0

    init(displays: [DisplayInfo] = []) {
        self.displays = displays
    }

    func currentDisplays() -> [DisplayInfo] {
        currentDisplaysCallCount += 1
        return displays
    }
}

/// In-memory `PreferencesStoring` double.
final class InMemoryPreferencesStore: PreferencesStoring {
    var preferences: DisplayPreferences

    init(preferences: DisplayPreferences = DisplayPreferences()) {
        self.preferences = preferences
    }
}

/// Helpers for building display values and preset-accurate frame pairs.
enum TestDisplays {
    static func make(
        id: CGDirectDisplayID,
        size: CGSize,
        origin: CGPoint = .zero,
        isBuiltIn: Bool,
        isPrimary: Bool = false,
        isActive: Bool = true,
        isMirrored: Bool = false,
        pixelSize: CGSize? = nil
    ) -> DisplayInfo {
        DisplayInfo(
            id: id,
            persistentIdentifier: "test-\(id)",
            name: isBuiltIn ? "Built-in Retina Display" : "External Display",
            isBuiltIn: isBuiltIn,
            isPrimary: isPrimary,
            isActive: isActive,
            origin: origin,
            logicalSize: size,
            pixelSize: pixelSize,
            refreshRate: 60,
            scalingDescription: nil,
            isMirrored: isMirrored,
            rotation: 0
        )
    }

    /// Builds a built-in / external pair whose frames are exactly the engine
    /// output for `preset`, `primary` and `alignment`.
    static func pair(
        builtInSize: CGSize,
        externalSize: CGSize,
        preset: ArrangementPreset,
        primary: PrimaryDisplay,
        alignment: AlignmentMode = .center,
        builtInID: CGDirectDisplayID = 1,
        externalID: CGDirectDisplayID = 2
    ) throws -> (builtIn: DisplayInfo, external: DisplayInfo) {
        let result = try DisplayLayoutEngine.origins(
            builtInSize: builtInSize,
            externalSize: externalSize,
            primary: primary,
            preset: preset,
            alignment: alignment
        )
        let builtIn = make(
            id: builtInID,
            size: builtInSize,
            origin: result.builtInOrigin,
            isBuiltIn: true,
            isPrimary: primary == .builtIn
        )
        let external = make(
            id: externalID,
            size: externalSize,
            origin: result.externalOrigin,
            isBuiltIn: false,
            isPrimary: primary == .external
        )
        return (builtIn, external)
    }
}
