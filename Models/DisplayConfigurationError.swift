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

/// Every failure the app can surface, with a user-presentable description.
enum DisplayConfigurationError: LocalizedError, Equatable {
    case builtInOnly
    case externalOnly
    case noExternalMonitor
    case mirrored
    case unsupportedMultipleDisplays
    case clamshellMode
    case beginFailed
    case configureOriginFailed(displayID: CGDirectDisplayID)
    case completeFailed
    case verificationFailed
    case reconfigurationInProgress
    case hotkeyConflict(String)
    case hotkeyRegistrationFailed(String)
    case launchAtLoginFailed(String)
    case invalidLayout(String)
    case snapshotStale
    case noUndoAvailable
    case rotationUnavailable(displayID: CGDirectDisplayID)
    case rotationFailed(displayID: CGDirectDisplayID)
    case recoveryUnconfirmed

    var errorDescription: String? {
        switch self {
        case .builtInOnly:
            return "Only the built-in display is connected. Connect an external monitor to use DisplayShift."
        case .externalOnly:
            return "Only an external display is connected. Open the MacBook lid to use both displays."
        case .noExternalMonitor:
            return "No external monitor was found. Connect one and try again."
        case .mirrored:
            return "The displays are mirroring each other. Turn off mirroring to arrange them separately."
        case .unsupportedMultipleDisplays:
            return "Use the Multiple Externals tab to arrange more than one external monitor."
        case .clamshellMode:
            return "The MacBook lid is closed, so the built-in display is unavailable. Open the lid to use display arrangements."
        case .beginFailed:
            return "macOS refused to start the display configuration. Try again."
        case .configureOriginFailed(let displayID):
            return "macOS could not position display \(displayID). The arrangement was not applied."
        case .completeFailed:
            return "macOS could not commit the display configuration. Check the current arrangement before trying again."
        case .verificationFailed:
            return "The displays did not end up in the requested arrangement. They may have snapped back."
        case .reconfigurationInProgress:
            return "Another display configuration is already in progress. Wait a moment and try again."
        case .hotkeyConflict(let shortcut):
            return "The shortcut \(shortcut) is already used by another app. Choose a different one."
        case .hotkeyRegistrationFailed(let shortcut):
            return "The shortcut \(shortcut) could not be registered. Try a different key combination."
        case .launchAtLoginFailed(let reason):
            return "Launch at login could not be updated: \(reason)"
        case .invalidLayout(let reason):
            return "The requested arrangement is not valid: \(reason)"
        case .snapshotStale:
            return "The saved arrangement no longer matches the connected displays."
        case .noUndoAvailable:
            return "There is no previous arrangement to restore."
        case .rotationUnavailable(let displayID):
            return "Rotation is unavailable for display \(displayID) on this Mac. You can still move it, or change its rotation in System Settings."
        case .rotationFailed(let displayID):
            return "macOS did not confirm the rotation of display \(displayID). Check the connected displays and try again."
        case .recoveryUnconfirmed:
            return "Rotation did not settle and recovery could not be confirmed. Check your displays in System Settings before trying again."
        }
    }
}
