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
import CoreGraphics
import os

/// Reads the live display hardware and turns it into value-type `DisplayInfo`
/// records.
///
/// Public APIs used: `CGGetActiveDisplayList` / `CGGetOnlineDisplayList`,
/// `CGDisplayBounds`, `CGDisplayIsBuiltin`, `CGDisplayIsActive`,
/// `CGDisplayIsInMirrorSet`, `CGDisplayRotation`, `CGDisplayCopyDisplayMode`,
/// the `CGDisplayVendorNumber` / `CGDisplayModelNumber` / `CGDisplaySerialNumber`
/// hardware keys, and `NSScreen` for localized names.
///
/// Nothing is cached: runtime display IDs are not stable across sleep,
/// reconnect, lid close or reboot, so every call re-reads the hardware.
final class DisplayDiscoveryService: DisplayProviding {
    private let log = Logger(subsystem: "app.displayshift", category: "discovery")

    /// Localized names are read from `NSScreen` on the main thread because
    /// AppKit is main-thread-only. Background callers (the configuration
    /// service performs its transaction off the main thread) reuse the most
    /// recent main-thread snapshot and fall back to "Display <n>" if there is
    /// none yet.
    private let nameLock = NSLock()
    private var cachedNames: [CGDirectDisplayID: String] = [:]

    // MARK: - DisplayProviding

    func currentDisplays() -> [DisplayInfo] {
        let ids = activeDisplayIDs()
        guard !ids.isEmpty else { return [] }

        let names = screenNames()
        let primaryID = CGMainDisplayID()

        var displays: [DisplayInfo] = []
        displays.reserveCapacity(ids.count)
        for (index, id) in ids.enumerated() {
            displays.append(makeInfo(for: id, primaryID: primaryID, names: names, index: index + 1))
        }
        return displays
    }

    // MARK: - Hardware queries

    /// Active displays, falling back to the online list when CoreGraphics
    /// reports none (for example during a brief clamshell transition).
    private func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return onlineDisplayIDs()
        }

        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        var actual: UInt32 = 0
        let error = CGGetActiveDisplayList(count, &ids, &actual)
        guard error == .success else {
            log.error("CGGetActiveDisplayList failed with CGError \(error.rawValue, privacy: .public)")
            return onlineDisplayIDs()
        }
        return Array(ids.prefix(Int(actual)))
    }

    private func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else {
            return []
        }

        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        var actual: UInt32 = 0
        guard CGGetOnlineDisplayList(count, &ids, &actual) == .success else {
            return []
        }
        return Array(ids.prefix(Int(actual)))
    }

    private func makeInfo(
        for id: CGDirectDisplayID,
        primaryID: CGDirectDisplayID,
        names: [CGDirectDisplayID: String],
        index: Int
    ) -> DisplayInfo {
        // CGDisplayBounds is already in the global logical (points) space.
        let bounds = CGDisplayBounds(id)
        let logicalSize = bounds.size
        let mode = CGDisplayCopyDisplayMode(id)

        var pixelSize: CGSize?
        var refreshRate: Double?
        if let mode {
            let pixelWidth = mode.pixelWidth
            let pixelHeight = mode.pixelHeight
            if pixelWidth > 0, pixelHeight > 0 {
                pixelSize = CGSize(width: pixelWidth, height: pixelHeight)
            }
            let rate = mode.refreshRate
            refreshRate = rate > 0 ? rate : nil
        }

        return DisplayInfo(
            id: id,
            persistentIdentifier: Self.persistentIdentifier(for: id),
            name: names[id] ?? "Display \(index)",
            isBuiltIn: CGDisplayIsBuiltin(id) != 0,
            isPrimary: id == primaryID,
            isActive: CGDisplayIsActive(id) != 0,
            origin: bounds.origin,
            logicalSize: logicalSize,
            pixelSize: pixelSize,
            refreshRate: refreshRate,
            scalingDescription: Self.scalingDescription(pixelSize: pixelSize, logicalSize: logicalSize),
            isMirrored: CGDisplayIsInMirrorSet(id) != 0,
            rotation: CGDisplayRotation(id)
        )
    }

    // MARK: - Names

    private func screenNames() -> [CGDirectDisplayID: String] {
        guard Thread.isMainThread else {
            nameLock.lock()
            let names = cachedNames
            nameLock.unlock()
            return names
        }

        var names: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? NSNumber else { continue }
            names[number.uint32Value] = screen.localizedName
        }

        nameLock.lock()
        cachedNames = names
        nameLock.unlock()
        return names
    }

    // MARK: - Derived values

    /// Composite hardware key: vendor, model and serial number.
    ///
    /// Runtime display IDs (`CGDirectDisplayID`) are reassigned across sleep,
    /// reconnect and reboot, so they cannot identify a monitor in persisted
    /// data. The vendor/model/serial triple is reported by the display itself
    /// and stays stable, which makes it suitable for diagnostics and any
    /// future per-monitor preferences. Some built-in panels report a serial of
    /// zero; the key is still stable for them.
    static func persistentIdentifier(for id: CGDirectDisplayID) -> String {
        String(
            format: "0x%04x-0x%04x-0x%04x",
            CGDisplayVendorNumber(id),
            CGDisplayModelNumber(id),
            CGDisplaySerialNumber(id)
        )
    }

    /// "HiDPI (2x)", "HiDPI" or "Standard", or `nil` when the pixel size is
    /// unknown. Rotation swaps the axes, so the larger of the horizontal and
    /// vertical ratios is used.
    static func scalingDescription(pixelSize: CGSize?, logicalSize: CGSize) -> String? {
        guard let pixelSize,
              pixelSize.width > 0, pixelSize.height > 0,
              logicalSize.width > 0, logicalSize.height > 0 else {
            return nil
        }

        let horizontalRatio = pixelSize.width / logicalSize.width
        let verticalRatio = pixelSize.height / logicalSize.height
        let ratio = max(horizontalRatio, verticalRatio)
        guard ratio.isFinite, ratio > 0 else { return nil }

        if abs(ratio - 2) < 0.2 {
            return "HiDPI (2x)"
        }
        if ratio > 1.05 {
            return "HiDPI"
        }
        return "Standard"
    }

    /// Pure classification of the connected displays. No hardware calls, so it
    /// is unit-testable with synthetic `DisplayInfo` values.
    static func connectionState(for displays: [DisplayInfo]) -> ConnectionState {
        let active = displays.filter(\.isActive)
        guard !active.isEmpty else { return .error }

        // Mirroring is checked first: a mirrored pair is not a usable
        // two-display layout even though both displays are active.
        guard !active.contains(where: \.isMirrored) else { return .mirrored }

        let builtInCount = active.filter(\.isBuiltIn).count
        let externalCount = active.filter(\.isExternal).count

        switch (builtInCount, externalCount) {
        case (0...1, let externals) where externals > 0 && active.count >= 2:
            return .ready
        case (1, 0):
            return .builtInOnly
        case (0, 1):
            return .externalOnly
        case (_, let externals) where externals > 1:
            return .unsupportedMultipleDisplays
        default:
            return .error
        }
    }
}
