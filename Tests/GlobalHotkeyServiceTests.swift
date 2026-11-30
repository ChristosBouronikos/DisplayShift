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
import Carbon.HIToolbox
@testable import DisplayShift

final class GlobalHotkeyServiceTests: XCTestCase {
    private var service: GlobalHotkeyService!

    /// Carbon virtual key codes for the default bindings.
    private let keyD: UInt32 = 0x02
    private let keyS: UInt32 = 0x01
    private let keyH: UInt32 = 0x04
    private let keyV: UInt32 = 0x09
    private let keyZ: UInt32 = 0x06

    override func setUp() {
        super.setUp()
        service = GlobalHotkeyService()
    }

    // MARK: - Default shortcut map

    func testDefaultShortcutsMatchSpec() throws {
        let defaults = ShortcutAction.defaults

        XCTAssertEqual(defaults.count, ShortcutAction.allCases.count)

        let expected: [(action: ShortcutAction, keyCode: UInt32, label: String)] = [
            (.toggleArrangement, keyD, "⌃⌥D"),
            (.swapDisplays, keyS, "⌃⌥S"),
            (.applyHorizontal, keyH, "⌃⌥H"),
            (.applyVertical, keyV, "⌃⌥V"),
            (.undoLast, keyZ, "⌃⌥Z")
        ]

        for entry in expected {
            let shortcut = try XCTUnwrap(defaults[entry.action], "\(entry.action) has no default shortcut")
            XCTAssertEqual(shortcut.keyCode, entry.keyCode, "\(entry.action) key code")
            XCTAssertEqual(
                shortcut.modifiers,
                KeyboardShortcut.controlKey | KeyboardShortcut.optionKey,
                "\(entry.action) must use ⌃⌥"
            )
            XCTAssertTrue(shortcut.isEnabled, "\(entry.action) is enabled by default")
            XCTAssertEqual(shortcut.localizedDescription, entry.label)
        }
    }

    // MARK: - Carbon modifier mapping

    func testDefaultModifiersMapOntoCarbonMask() {
        let expected = UInt32(controlKey | optionKey)

        for action in ShortcutAction.allCases {
            guard let shortcut = ShortcutAction.defaults[action] else {
                return XCTFail("\(action) has no default shortcut")
            }
            XCTAssertEqual(
                GlobalHotkeyService.carbonModifiers(for: shortcut.modifiers),
                expected,
                "\(action) must map ⌃⌥ onto the Carbon control+option mask"
            )
        }

        // The model duplicates the Carbon values so it can stay dependency free.
        XCTAssertEqual(expected, KeyboardShortcut.controlKey | KeyboardShortcut.optionKey)
    }

    func testCarbonModifierMappingCoversEveryModifier() {
        let all = KeyboardShortcut.commandKey
            | KeyboardShortcut.shiftKey
            | KeyboardShortcut.optionKey
            | KeyboardShortcut.controlKey

        XCTAssertEqual(
            GlobalHotkeyService.carbonModifiers(for: all),
            UInt32(cmdKey | shiftKey | optionKey | controlKey)
        )
        XCTAssertEqual(GlobalHotkeyService.carbonModifiers(for: 0), 0)
        XCTAssertEqual(GlobalHotkeyService.carbonModifiers(for: 0x8000_0000), 0)
    }

    func testCarbonModifierMappingDropsUnknownBits() {
        let noisy = KeyboardShortcut.controlKey | KeyboardShortcut.optionKey | 0x8000_0000

        XCTAssertEqual(
            GlobalHotkeyService.carbonModifiers(for: noisy),
            GlobalHotkeyService.carbonModifiers(for: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey)
        )
    }

    // MARK: - Duplicate detection

    func testDistinctDefaultShortcutsAreNotFlaggedAsDuplicates() {
        XCTAssertTrue(
            GlobalHotkeyService.findDuplicates(in: ShortcutAction.defaults).isEmpty,
            "the factory shortcut set contains no duplicates"
        )
    }

    func testTwoShortcutsWithTheSameCombinationAreBothFlagged() {
        var shortcuts = ShortcutAction.defaults
        shortcuts[.swapDisplays] = KeyboardShortcut(
            keyCode: keyD,
            modifiers: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey
        )

        let duplicates = GlobalHotkeyService.findDuplicates(in: shortcuts)

        XCTAssertEqual(Set(duplicates), [.toggleArrangement, .swapDisplays])
        XCTAssertEqual(
            duplicates,
            [.toggleArrangement, .swapDisplays],
            "duplicates are reported in ShortcutAction.allCases order"
        )
    }

    func testDifferentKeyCodeOrModifiersIsNotADuplicate() {
        var shortcuts = ShortcutAction.defaults
        shortcuts[.swapDisplays] = KeyboardShortcut(
            keyCode: keyD,
            modifiers: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey | KeyboardShortcut.shiftKey
        )

        XCTAssertTrue(
            GlobalHotkeyService.findDuplicates(in: shortcuts).isEmpty,
            "the same key with an extra modifier is a different combination"
        )
    }

    func testDuplicateDetectionIgnoresDisabledShortcuts() {
        var shortcuts = ShortcutAction.defaults
        shortcuts[.swapDisplays] = KeyboardShortcut(
            keyCode: keyD,
            modifiers: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey,
            isEnabled: false
        )

        XCTAssertTrue(
            GlobalHotkeyService.findDuplicates(in: shortcuts).isEmpty,
            "a disabled shortcut is never registered, so it cannot conflict"
        )
    }

    func testAllDisabledShortcutsAreNotDuplicates() {
        var shortcuts: [ShortcutAction: KeyboardShortcut] = [:]
        for action in ShortcutAction.allCases {
            shortcuts[action] = KeyboardShortcut(keyCode: keyD, modifiers: 0, isEnabled: false)
        }

        XCTAssertTrue(GlobalHotkeyService.findDuplicates(in: shortcuts).isEmpty)
    }

    // MARK: - update(shortcuts:) validation (no Carbon registration happens)

    func testUpdateRejectsDuplicatesBeforeRegisteringAnything() {
        var shortcuts = ShortcutAction.defaults
        shortcuts[.swapDisplays] = KeyboardShortcut(
            keyCode: keyD,
            modifiers: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey
        )

        XCTAssertThrowsError(try service.update(shortcuts: shortcuts)) { error in
            guard case DisplayConfigurationError.hotkeyConflict(let description) = error else {
                return XCTFail("expected hotkeyConflict, got \(error)")
            }
            XCTAssertEqual(description, "⌃⌥D")
        }
    }

    func testUpdateWithOnlyDisabledShortcutsDoesNothing() {
        var shortcuts: [ShortcutAction: KeyboardShortcut] = [:]
        for action in ShortcutAction.allCases {
            shortcuts[action] = KeyboardShortcut(
                keyCode: keyD,
                modifiers: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey,
                isEnabled: false
            )
        }

        XCTAssertNoThrow(try service.update(shortcuts: shortcuts))
        XCTAssertNoThrow(try service.update(shortcuts: [:]))
        XCTAssertNoThrow(try service.update(shortcuts: shortcuts))
    }

    // MARK: - Descriptions

    func testLocalizedDescriptionShowsModifiersAndKey() {
        let shortcut = KeyboardShortcut(
            keyCode: keyV,
            modifiers: KeyboardShortcut.controlKey | KeyboardShortcut.optionKey
        )

        XCTAssertEqual(shortcut.localizedDescription, "⌃⌥V")
        XCTAssertTrue(shortcut.localizedDescription.contains("⌃"))
        XCTAssertTrue(shortcut.localizedDescription.contains("⌥"))
        XCTAssertTrue(shortcut.localizedDescription.contains("V"))
    }

    func testKeyLabelsForDefaultKeyCodes() {
        let expected: [(UInt32, String)] = [
            (keyD, "D"),
            (keyS, "S"),
            (keyH, "H"),
            (keyV, "V"),
            (keyZ, "Z")
        ]

        for (code, label) in expected {
            XCTAssertEqual(KeyboardShortcut.keyLabel(for: code), label)
        }
    }
}
