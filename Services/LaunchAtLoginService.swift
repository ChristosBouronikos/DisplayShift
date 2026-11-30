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
import ServiceManagement
import os

/// Registers or unregisters the app as a login item.
///
/// Public API used: `SMAppService.mainApp` (`status`, `register()`,
/// `unregister()`), available on macOS 13 and later. The live status is read
/// from the system on every call, so changes made in System Settings are
/// reflected immediately.
final class LaunchAtLoginService: LoginItemManaging {
    private let log = Logger(subsystem: "app.displayshift", category: "login")

    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setEnabled(_ enabled: Bool) throws {
        let service = SMAppService.mainApp

        if enabled {
            guard service.status != .enabled else { return }
            do {
                try service.register()
                log.notice("Registered as a login item")
            } catch {
                // Already registered (or approved in the meantime) is success.
                if service.status == .enabled { return }
                log.error("SMAppService.register failed: \(error.localizedDescription, privacy: .public)")
                throw DisplayConfigurationError.launchAtLoginFailed(error.localizedDescription)
            }
        } else {
            guard service.status == .enabled || service.status == .requiresApproval else { return }
            do {
                try service.unregister()
                log.notice("Unregistered as a login item")
            } catch {
                // Already unregistered is success.
                if service.status != .enabled { return }
                log.error("SMAppService.unregister failed: \(error.localizedDescription, privacy: .public)")
                throw DisplayConfigurationError.launchAtLoginFailed(error.localizedDescription)
            }
        }
    }
}
