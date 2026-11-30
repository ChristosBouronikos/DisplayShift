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

final class PreferencesTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "DisplayShiftTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        XCTAssertNotNil(defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    // MARK: - Defaults

    func testFactoryDefaultsMatchSpec() {
        let prefs = DisplayPreferences()

        XCTAssertEqual(prefs.preferredHorizontal, .horizontalExternalLeft)
        XCTAssertEqual(prefs.preferredVertical, .verticalExternalAbove)
        XCTAssertEqual(prefs.horizontalAlignment, .center)
        XCTAssertEqual(prefs.verticalAlignment, .center)
        XCTAssertFalse(prefs.rememberLastUsed)
        XCTAssertNil(prefs.lastUsedHorizontal)
        XCTAssertNil(prefs.lastUsedVertical)
        XCTAssertTrue(prefs.permanentConfiguration)
        XCTAssertFalse(prefs.directClickMode)
        XCTAssertFalse(prefs.showConfirmation)
        XCTAssertEqual(prefs.shortcuts.count, ShortcutAction.allCases.count)
        XCTAssertFalse(prefs.isCustomized)
    }

    func testRestoreDefaultsEqualsFactoryDefaults() {
        XCTAssertEqual(DisplayPreferences.restoreDefaults, DisplayPreferences())
        XCTAssertFalse(DisplayPreferences.restoreDefaults.isCustomized)
    }

    func testDefaultShortcuts() {
        let shortcuts = DisplayPreferences().shortcuts
        let expectedModifiers = KeyboardShortcut.controlKey | KeyboardShortcut.optionKey

        let expected: [(ShortcutAction, UInt32, String)] = [
            (.toggleArrangement, 0x02, "⌃⌥D"),
            (.swapDisplays, 0x01, "⌃⌥S"),
            (.applyHorizontal, 0x04, "⌃⌥H"),
            (.applyVertical, 0x09, "⌃⌥V"),
            (.undoLast, 0x06, "⌃⌥Z")
        ]

        for (action, keyCode, description) in expected {
            let shortcut = shortcuts[action]
            XCTAssertNotNil(shortcut, action.rawValue)
            XCTAssertEqual(shortcut?.keyCode, keyCode, action.rawValue)
            XCTAssertEqual(shortcut?.modifiers, expectedModifiers, action.rawValue)
            XCTAssertEqual(shortcut?.isEnabled, true, action.rawValue)
            XCTAssertEqual(shortcut?.localizedDescription, description, action.rawValue)
        }
    }

    func testShortcutLocalizedDescriptionFormatting() {
        XCTAssertEqual(
            KeyboardShortcut(keyCode: 0x02, modifiers: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey)
                .localizedDescription,
            "⌃⌥D"
        )
        XCTAssertEqual(
            KeyboardShortcut(keyCode: 0x00, modifiers: KeyboardShortcut.commandKey | KeyboardShortcut.shiftKey)
                .localizedDescription,
            "⇧⌘A"
        )
        XCTAssertEqual(
            KeyboardShortcut(keyCode: 0x31, modifiers: 0).localizedDescription,
            "Space"
        )
        XCTAssertEqual(
            KeyboardShortcut(keyCode: 0x7E, modifiers: KeyboardShortcut.optionKey).localizedDescription,
            "⌥↑"
        )
        XCTAssertEqual(
            KeyboardShortcut(keyCode: 0xFE, modifiers: 0).localizedDescription,
            "Key 254"
        )
    }

    // MARK: - Customization

    func testIsCustomizedDetectsChanges() {
        var prefs = DisplayPreferences()
        prefs.showConfirmation = true
        XCTAssertTrue(prefs.isCustomized)

        prefs.showConfirmation = false
        XCTAssertFalse(prefs.isCustomized)

        prefs.shortcuts[.undoLast] = KeyboardShortcut(keyCode: 0x00, modifiers: KeyboardShortcut.commandKey)
        XCTAssertTrue(prefs.isCustomized)

        prefs = DisplayPreferences.restoreDefaults
        XCTAssertFalse(prefs.isCustomized)
    }

    // MARK: - Persistence

    func testFreshStoreUsesFactoryDefaults() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertEqual(store.preferences, DisplayPreferences())
    }

    func testRoundTripThroughInjectedUserDefaults() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)

        var prefs = store.preferences
        prefs.preferredHorizontal = .horizontalExternalRight
        prefs.preferredVertical = .verticalExternalBelow
        prefs.horizontalAlignment = .top
        prefs.verticalAlignment = .left
        prefs.rememberLastUsed = true
        prefs.lastUsedHorizontal = .horizontalExternalLeft
        prefs.lastUsedVertical = .verticalExternalAbove
        prefs.permanentConfiguration = false
        prefs.directClickMode = true
        prefs.showConfirmation = true
        prefs.shortcuts[.undoLast] = KeyboardShortcut(
            keyCode: 0x00,
            modifiers: KeyboardShortcut.commandKey,
            isEnabled: false
        )
        store.preferences = prefs

        XCTAssertNotNil(defaults.data(forKey: UserDefaultsPreferencesStore.defaultKey))

        let reloaded = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertEqual(reloaded.preferences, prefs)
        XCTAssertEqual(reloaded.preferences.lastUsedHorizontal, .horizontalExternalLeft)
        XCTAssertEqual(reloaded.preferences.lastUsedVertical, .verticalExternalAbove)
        XCTAssertEqual(reloaded.preferences.shortcuts[.undoLast]?.isEnabled, false)
        XCTAssertEqual(reloaded.preferences.shortcuts[.toggleArrangement]?.keyCode, 0x02)
    }

    func testCorruptPayloadFallsBackToDefaults() {
        defaults.set(Data("not json".utf8), forKey: UserDefaultsPreferencesStore.defaultKey)

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertEqual(store.preferences, DisplayPreferences())
    }

    func testPartialPayloadUsesDefaultsForMissingKeys() throws {
        let partial = Data(#"{"rememberLastUsed":true,"preferredVertical":"verticalExternalBelow"}"#.utf8)
        let decoded = try JSONDecoder().decode(DisplayPreferences.self, from: partial)

        XCTAssertTrue(decoded.rememberLastUsed)
        XCTAssertEqual(decoded.preferredVertical, .verticalExternalBelow)
        XCTAssertEqual(decoded.preferredHorizontal, .horizontalExternalLeft)
        XCTAssertEqual(decoded.horizontalAlignment, .center)
        XCTAssertEqual(decoded.shortcuts, ShortcutAction.defaults)
    }

    func testStoreWritesImmediatelyOnChange() {
        let store = UserDefaultsPreferencesStore(defaults: defaults)
        var prefs = store.preferences
        prefs.rememberLastUsed = true
        store.preferences = prefs

        let firstReload = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertTrue(firstReload.preferences.rememberLastUsed)

        prefs.rememberLastUsed = false
        store.preferences = prefs

        let secondReload = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertFalse(secondReload.preferences.rememberLastUsed)
    }

    // MARK: - Arrangement policy

    func testToggleFromHorizontalTargetsVertical() {
        let prefs = DisplayPreferences()
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .horizontalExternalLeft, orientation: nil, prefs: prefs),
            .verticalExternalAbove
        )
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .horizontalExternalRight, orientation: nil, prefs: prefs),
            .verticalExternalAbove
        )
    }

    func testToggleFromVerticalTargetsHorizontal() {
        let prefs = DisplayPreferences()
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .verticalExternalAbove, orientation: nil, prefs: prefs),
            .horizontalExternalLeft
        )
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .verticalExternalBelow, orientation: nil, prefs: prefs),
            .horizontalExternalLeft
        )
    }

    func testToggleUsesLastUsedWhenRemembering() {
        var prefs = DisplayPreferences()
        prefs.rememberLastUsed = true
        prefs.lastUsedVertical = .verticalExternalBelow
        prefs.lastUsedHorizontal = .horizontalExternalRight

        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .horizontalExternalLeft, orientation: nil, prefs: prefs),
            .verticalExternalBelow
        )
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .verticalExternalAbove, orientation: nil, prefs: prefs),
            .horizontalExternalRight
        )
    }

    func testToggleIgnoresLastUsedWhenNotRemembering() {
        var prefs = DisplayPreferences()
        prefs.rememberLastUsed = false
        prefs.lastUsedVertical = .verticalExternalBelow
        prefs.lastUsedHorizontal = .horizontalExternalRight

        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .horizontalExternalLeft, orientation: nil, prefs: prefs),
            .verticalExternalAbove
        )
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .verticalExternalAbove, orientation: nil, prefs: prefs),
            .horizontalExternalLeft
        )
    }

    func testToggleFallsBackToPreferredWhenNoLastUsedRecorded() {
        var prefs = DisplayPreferences()
        prefs.rememberLastUsed = true
        prefs.preferredVertical = .verticalExternalBelow

        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .horizontalExternalRight, orientation: nil, prefs: prefs),
            .verticalExternalBelow
        )
    }

    func testToggleFromCustomUsesInferredOrientation() {
        let prefs = DisplayPreferences()

        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .custom, orientation: .horizontal, prefs: prefs),
            .verticalExternalAbove
        )
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .custom, orientation: .vertical, prefs: prefs),
            .horizontalExternalLeft
        )
    }

    func testToggleFromCustomWithoutOrientationDefaultsToHorizontal() {
        let prefs = DisplayPreferences()
        XCTAssertEqual(
            ArrangementPolicy.toggleTarget(current: .custom, orientation: nil, prefs: prefs),
            .verticalExternalAbove
        )
    }

    func testToggleFromUnavailableReturnsNil() {
        XCTAssertNil(
            ArrangementPolicy.toggleTarget(current: .unavailable, orientation: .horizontal, prefs: DisplayPreferences())
        )
    }

    func testSwapReturnsReversedVariant() {
        let prefs = DisplayPreferences()

        XCTAssertEqual(
            ArrangementPolicy.swapTarget(current: .horizontalExternalLeft, orientation: nil, prefs: prefs),
            .horizontalExternalRight
        )
        XCTAssertEqual(
            ArrangementPolicy.swapTarget(current: .verticalExternalBelow, orientation: nil, prefs: prefs),
            .verticalExternalAbove
        )
    }

    func testSwapTwiceReturnsToInitialPreset() throws {
        let prefs = DisplayPreferences()
        let initial = ArrangementPreset.horizontalExternalLeft

        let first = try XCTUnwrap(ArrangementPolicy.swapTarget(
            current: DisplayArrangement(preset: initial),
            orientation: nil,
            prefs: prefs
        ))
        let second = ArrangementPolicy.swapTarget(
            current: DisplayArrangement(preset: first),
            orientation: nil,
            prefs: prefs
        )

        XCTAssertEqual(second, initial)
    }

    func testSwapFromCustomUsesInferredOrientation() {
        let prefs = DisplayPreferences()

        XCTAssertEqual(
            ArrangementPolicy.swapTarget(current: .custom, orientation: .horizontal, prefs: prefs),
            .horizontalExternalRight
        )
        XCTAssertEqual(
            ArrangementPolicy.swapTarget(current: .custom, orientation: .vertical, prefs: prefs),
            .verticalExternalBelow
        )
    }

    func testSwapFromCustomReversesActualSideNotPreferredPreset() {
        // The preferences deliberately point the wrong way: Swap must reverse
        // where the external display actually sits, not the preferred preset.
        var prefs = DisplayPreferences()
        prefs.preferredHorizontal = .horizontalExternalLeft
        prefs.preferredVertical = .verticalExternalAbove

        XCTAssertEqual(
            ArrangementPolicy.swapTarget(
                current: .custom,
                orientation: .horizontal,
                prefs: prefs,
                externalSide: .left
            ),
            .horizontalExternalRight
        )
        XCTAssertEqual(
            ArrangementPolicy.swapTarget(
                current: .custom,
                orientation: .horizontal,
                prefs: prefs,
                externalSide: .right
            ),
            .horizontalExternalLeft
        )
        XCTAssertEqual(
            ArrangementPolicy.swapTarget(
                current: .custom,
                orientation: .vertical,
                prefs: prefs,
                externalSide: .above
            ),
            .verticalExternalBelow
        )
        XCTAssertEqual(
            ArrangementPolicy.swapTarget(
                current: .custom,
                orientation: .vertical,
                prefs: prefs,
                externalSide: .below
            ),
            .verticalExternalAbove
        )
    }

    func testSwapFromCustomIgnoresSideThatContradictsOrientation() {
        XCTAssertNil(
            ArrangementPolicy.swapTarget(
                current: .custom,
                orientation: .horizontal,
                prefs: DisplayPreferences(),
                externalSide: .above
            )
        )
    }

    func testSwapFromCustomWithoutOrientationIsDisabled() {
        XCTAssertNil(
            ArrangementPolicy.swapTarget(current: .custom, orientation: nil, prefs: DisplayPreferences())
        )
        XCTAssertNil(
            ArrangementPolicy.swapTarget(current: .unavailable, orientation: .horizontal, prefs: DisplayPreferences())
        )
    }

    // MARK: - Protocol doubles

    func testMockProviderCountsReads() {
        let provider = MockDisplayProvider(displays: [
            TestDisplays.make(id: 1, size: CGSize(width: 1470, height: 956), isBuiltIn: true)
        ])
        XCTAssertEqual(provider.currentDisplays().count, 1)
        XCTAssertEqual(provider.currentDisplaysCallCount, 1)
    }

    func testInMemoryStoreRoundTrips() {
        let store = InMemoryPreferencesStore()
        var prefs = store.preferences
        prefs.showConfirmation = true
        store.preferences = prefs

        XCTAssertTrue(store.preferences.showConfirmation)
    }

    /// Older/corrupt payloads with an orientation-invalid preset must not make
    /// "Apply Horizontal" execute a vertical arrangement.
    func testDecodedPresetsAreNormalizedByOrientation() throws {
        let json = Data("""
        {"preferredHorizontal":"verticalExternalAbove",
         "preferredVertical":"horizontalExternalLeft",
         "lastUsedHorizontal":"verticalExternalBelow",
         "lastUsedVertical":"horizontalExternalRight"}
        """.utf8)

        let prefs = try JSONDecoder().decode(DisplayPreferences.self, from: json)

        XCTAssertEqual(prefs.preferredHorizontal, .horizontalExternalLeft, "default for invalid horizontal preset")
        XCTAssertEqual(prefs.preferredVertical, .verticalExternalAbove, "default for invalid vertical preset")
        XCTAssertNil(prefs.lastUsedHorizontal, "last-used horizontal must be horizontal")
        XCTAssertNil(prefs.lastUsedVertical, "last-used vertical must be vertical")
    }
}
