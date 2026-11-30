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
import AppKit
import os

/// Builds the plain-text diagnostic report offered from the menu.
///
/// Public APIs used: `Bundle.main` for app identity,
/// `ProcessInfo.operatingSystemVersionString`, `JSONEncoder` for preferences and
/// `NSPasteboard.general` for the explicit "Copy Diagnostics" action.
///
/// Everything is assembled in memory. Nothing is written to disk and nothing is
/// sent over the network; the report leaves the app only when the user copies
/// it to the pasteboard.
final class DiagnosticsService: DiagnosticsProviding {
    private let discovery: () -> [DisplayInfo]
    private let preferences: () -> DisplayPreferences
    private let stateText: () -> String
    private let log = Logger(subsystem: "app.displayshift", category: "diagnostics")

    init(
        discovery: @escaping () -> [DisplayInfo],
        preferences: @escaping () -> DisplayPreferences,
        stateText: @escaping () -> String
    ) {
        self.discovery = discovery
        self.preferences = preferences
        self.stateText = stateText
    }

    func reportText() -> String {
        var lines: [String] = []

        lines.append("\(appName) \(appVersion) (build \(buildVersion))")
        lines.append("Generated: \(Self.timestamp())")
        lines.append("macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("State: \(stateText())")
        lines.append("")

        let displays = discovery()
        lines.append("Displays (\(displays.count)):")
        if displays.isEmpty {
            lines.append("  (none reported by CoreGraphics)")
        } else {
            for display in displays {
                lines.append(contentsOf: describe(display))
            }
        }

        lines.append("")
        lines.append("Preferences:")
        lines.append(contentsOf: describe(preferences()))

        return lines.joined(separator: "\n")
    }

    func copyToPasteboard() {
        let report = reportText()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if pasteboard.setString(report, forType: .string) {
            log.notice("Diagnostic report copied to the pasteboard (\(report.count, privacy: .public) characters)")
        } else {
            log.error("Could not write the diagnostic report to the pasteboard")
        }
    }

    // MARK: - Formatting

    private func describe(_ display: DisplayInfo) -> [String] {
        var roles: [String] = [display.isBuiltIn ? "built-in" : "external"]
        if display.isPrimary { roles.append("primary") }
        if display.isMirrored { roles.append("mirrored") }
        if !display.isActive { roles.append("inactive") }

        var lines: [String] = []
        lines.append("  - \(display.name) (id \(display.id), \(roles.joined(separator: ", ")))")
        lines.append("      persistent id: \(display.persistentIdentifier ?? "unavailable")")
        lines.append(
            "      logical: \(Self.format(display.logicalSize.width)) × \(Self.format(display.logicalSize.height)) pt"
        )
        if let pixelSize = display.pixelSize {
            lines.append("      pixels: \(Self.format(pixelSize.width)) × \(Self.format(pixelSize.height)) px")
        } else {
            lines.append("      pixels: unavailable")
        }
        if let refreshRate = display.refreshRate {
            lines.append("      refresh: \(Self.format(refreshRate)) Hz")
        } else {
            lines.append("      refresh: unavailable")
        }
        lines.append("      scaling: \(display.scalingDescription ?? "unavailable")")
        lines.append("      rotation: \(Self.format(display.rotation))°")
        lines.append(
            "      origin: (\(Self.format(display.origin.x)), \(Self.format(display.origin.y)))"
        )
        return lines
    }

    private func describe(_ preferences: DisplayPreferences) -> [String] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(preferences),
              let json = String(data: data, encoding: .utf8) else {
            return ["  (preferences could not be encoded)"]
        }
        return json.split(separator: "\n", omittingEmptySubsequences: false).map { "  " + $0 }
    }

    private var appName: String {
        let bundle = Bundle.main
        return bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "DisplayShift"
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    private var buildVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
    }

    private static func timestamp() -> String {
        ISO8601DateFormatter().string(from: Date())
    }

    private static func format(_ value: CGFloat) -> String {
        String(format: "%.1f", Double(value))
    }

    private static func format(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
