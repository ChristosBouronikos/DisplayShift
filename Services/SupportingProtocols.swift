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

/// Restores a previously captured display layout.
///
/// This is the undo counterpart to `ArrangementApplying`: the service returns a
/// `DisplaySnapshot` after a verified change and the caller hands it back to
/// undo. Implementations must reject snapshots that no longer match the
/// connected displays instead of moving windows onto a vanished monitor.
protocol ArrangementRestoring: AnyObject {
    func restore(snapshot: DisplaySnapshot, permanent: Bool) async throws
}

/// Owns the app's global keyboard shortcuts.
///
/// The action callback is always delivered on the main thread. Registration
/// lives in `update(shortcuts:)` on the concrete Carbon-backed implementation;
/// this protocol only describes what the rest of the app needs.
protocol HotkeyManaging: AnyObject {
    var onAction: ((ShortcutAction) -> Void)? { get set }
}

/// Registers or unregisters the app as a login item.
///
/// `isEnabled` reflects the live system status rather than the last requested
/// value, because the user can toggle the login item in System Settings at any
/// time.
protocol LoginItemManaging: AnyObject {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool) throws
}

/// Produces a local, human-readable diagnostic report.
///
/// Reports never leave the machine: they are assembled in memory and only
/// written to the pasteboard when the user explicitly asks for a copy.
protocol DiagnosticsProviding: AnyObject {
    func reportText() -> String
    func copyToPasteboard()
}
