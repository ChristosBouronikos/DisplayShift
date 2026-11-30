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
import os

/// `UserDefaults`-backed preference storage for the running app.
///
/// Public API used: `UserDefaults`. The suite is injectable so tests never
/// touch the real preferences of the user; the app passes `.standard`.
///
/// Values are encoded as JSON under a single key. The payload is loaded once at
/// init, cached, and written on every mutation. Corrupt or missing data falls
/// back to `DisplayPreferences()` (the factory defaults) rather than throwing.
///
/// The storage key and the encode/decode rules live in
/// `UserDefaultsPreferencesStore` (Wave 1), which is also what the persistence
/// tests exercise; this service is the app-facing wrapper around it so there is
/// exactly one on-disk representation.
final class PreferencesService: PreferencesStoring {
    /// Same key as the Wave 1 store so both entry points read one payload.
    static let storageKey = UserDefaultsPreferencesStore.defaultKey

    private let store: UserDefaultsPreferencesStore
    private let log = Logger(subsystem: "app.displayshift", category: "preferences")

    init(defaults: UserDefaults = .standard, key: String = PreferencesService.storageKey) {
        self.store = UserDefaultsPreferencesStore(defaults: defaults, key: key)
    }

    var preferences: DisplayPreferences {
        get { store.preferences }
        set {
            store.preferences = newValue
            log.debug("Preferences updated (customized: \(newValue.isCustomized, privacy: .public))")
        }
    }
}
