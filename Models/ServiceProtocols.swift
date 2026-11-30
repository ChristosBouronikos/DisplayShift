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

/// Supplies the current set of displays. Implementations re-read the hardware
/// on every call; the result must never be cached by the caller across a
/// display reconfiguration.
protocol DisplayProviding: AnyObject {
    func currentDisplays() -> [DisplayInfo]
}

/// Applies an arrangement to the live display configuration.
///
/// Implementations perform the whole change inside a single CoreGraphics
/// transaction, verify the result, and return the layout captured inside that
/// transaction for Undo. Failures throw `DisplayConfigurationError`.
protocol ArrangementApplying: AnyObject {
    @discardableResult
    func apply(preset: ArrangementPreset, alignment: AlignmentMode, permanent: Bool) async throws -> DisplaySnapshot
    @discardableResult
    func apply(layout: MultiDisplayLayout, permanent: Bool) async throws -> DisplaySnapshot
}

/// Persistent preference storage. Implementations write to `UserDefaults` as
/// soon as `preferences` is set.
protocol PreferencesStoring: AnyObject {
    var preferences: DisplayPreferences { get set }
}
