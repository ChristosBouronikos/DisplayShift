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

enum DisplayWorkspace: Hashable {
    case single, multiple, about

    static func defaultTab(for displays: [DisplayInfo]) -> DisplayWorkspace {
        displays.filter { $0.isActive && $0.isExternal }.count > 1 ? .multiple : .single
    }
}

/// A local draft. Editing never changes the connected displays until Apply.
struct MultiDisplayLayout: Equatable {
    enum Side: String, CaseIterable {
        case left = "Left", right = "Right", above = "Above", below = "Below"
    }

    let baseline: DisplaySnapshot
    private(set) var displays: [DisplayInfo]

    init(displays: [DisplayInfo]) {
        self.displays = displays.filter(\.isActive)
        baseline = DisplaySnapshot(
            displays: self.displays, primaryID: self.displays.first(where: \.isPrimary)?.id ?? 0,
            capturedAt: Date())
    }

    var snapshot: DisplaySnapshot {
        DisplaySnapshot(displays: displays, primaryID: baseline.primaryID, capturedAt: baseline.capturedAt)
    }

    var hasChanges: Bool { displays != baseline.displays }

    func needsRefresh(for live: [DisplayInfo]) -> Bool {
        !GeometryValidator.validateSnapshot(baseline, currentDisplays: live.filter(\.isActive), requireMatchingOrigins: true)
    }

    func label(for display: DisplayInfo) -> String {
        let matching = displays.filter { $0.name == display.name }.sorted { $0.id < $1.id }
        guard matching.count > 1, let index = matching.firstIndex(where: { $0.id == display.id }) else { return display.name }
        return "\(display.name) (\(index + 1))"
    }

    mutating func stage(preset: ArrangementPreset, alignment: AlignmentMode) throws {
        guard displays.count == 2,
              let builtIn = displays.firstIndex(where: \.isBuiltIn),
              let external = displays.firstIndex(where: \.isExternal) else {
            throw DisplayConfigurationError.unsupportedMultipleDisplays
        }
        let result = try DisplayLayoutEngine.origins(
            builtInSize: displays[builtIn].logicalSize,
            externalSize: displays[external].logicalSize,
            primary: displays[builtIn].isPrimary ? .builtIn : .external,
            preset: preset, alignment: alignment)
        displays[builtIn].origin = result.builtInOrigin
        displays[external].origin = result.externalOrigin
    }

    mutating func rotate(displayID: CGDirectDisplayID) {
        guard let index = displays.firstIndex(where: { $0.id == displayID && $0.isExternal }) else { return }
        displays[index].rotation = (displays[index].rotation + 90).truncatingRemainder(dividingBy: 360)
        let size = displays[index].logicalSize
        displays[index].logicalSize = CGSize(width: size.height, height: size.width)
    }

    mutating func move(displayID: CGDirectDisplayID, to origin: CGPoint, snapDistance: CGFloat) {
        guard let index = displays.firstIndex(where: { $0.id == displayID && !$0.isPrimary }) else { return }
        let size = displays[index].logicalSize
        let others = displays.filter { $0.id != displayID }
        let xTargets = others.flatMap { [$0.frame.minX - size.width, $0.frame.maxX, $0.frame.minX, $0.frame.maxX - size.width, $0.frame.midX - size.width / 2] }
        let yTargets = others.flatMap { [$0.frame.minY - size.height, $0.frame.maxY, $0.frame.minY, $0.frame.maxY - size.height, $0.frame.midY - size.height / 2] }
        func snapped(_ value: CGFloat, to targets: [CGFloat]) -> CGFloat {
            guard let nearest = targets.min(by: { abs($0 - value) < abs($1 - value) }),
                  abs(nearest - value) <= snapDistance else { return value.rounded() }
            return nearest.rounded()
        }
        displays[index].origin = CGPoint(x: snapped(origin.x, to: xTargets), y: snapped(origin.y, to: yTargets))
    }

    mutating func place(displayID: CGDirectDisplayID, beside otherID: CGDirectDisplayID, side: Side) {
        guard let display = displays.first(where: { $0.id == displayID && !$0.isPrimary }),
              let other = displays.first(where: { $0.id == otherID && $0.id != displayID }) else { return }
        let origin: CGPoint
        switch side {
        case .left:
            origin = CGPoint(x: other.frame.minX - display.logicalSize.width, y: other.frame.midY - display.logicalSize.height / 2)
        case .right:
            origin = CGPoint(x: other.frame.maxX, y: other.frame.midY - display.logicalSize.height / 2)
        case .above:
            origin = CGPoint(x: other.frame.midX - display.logicalSize.width / 2, y: other.frame.minY - display.logicalSize.height)
        case .below:
            origin = CGPoint(x: other.frame.midX - display.logicalSize.width / 2, y: other.frame.maxY)
        }
        move(displayID: displayID, to: origin, snapDistance: 0)
    }

    var validationError: String? { Self.validationError(for: displays) }

    static func validationError(for displays: [DisplayInfo]) -> String? {
        guard displays.count >= 2 else { return "Connect at least two displays to edit their layout." }
        guard Set(displays.map(\.id)).count == displays.count,
              displays.allSatisfy({ $0.isActive && !$0.isMirrored }) else {
            return "Use active, separate displays. Turn off mirroring to arrange them."
        }
        guard displays.filter(\.isPrimary).count == 1,
              displays.first(where: \.isPrimary)?.origin == .zero else {
            return "The main display must stay at the origin."
        }
        for display in displays {
            let frame = display.frame
            let values = [frame.minX, frame.minY, frame.maxX, frame.maxY]
            guard display.logicalSize.width > 0, display.logicalSize.height > 0,
                  values.allSatisfy({ $0.isFinite && $0 >= CGFloat(Int32.min) && $0 <= CGFloat(Int32.max) }),
                  [0.0, 90, 180, 270].contains(display.rotation) else {
                return "A display has an invalid size, position or rotation."
            }
        }
        for (index, display) in displays.enumerated() {
            for other in displays.dropFirst(index + 1) {
                let overlap = display.frame.intersection(other.frame)
                if !overlap.isNull && overlap.width > 1 && overlap.height > 1 {
                    return "Displays overlap. Move them until their edges meet."
                }
            }
        }
        var connected: Set<CGDirectDisplayID> = [displays[0].id]
        while true {
            let next = displays.filter { candidate in
                !connected.contains(candidate.id) && displays.contains {
                    connected.contains($0.id) && areAdjacent(candidate.frame, $0.frame)
                }
            }
            if next.isEmpty { break }
            connected.formUnion(next.map(\.id))
        }
        return connected.count == displays.count ? nil : "Move displays together so every display shares an edge with another."
    }

    private static func areAdjacent(_ a: CGRect, _ b: CGRect) -> Bool {
        let sharedX = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        let sharedY = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return (sharedY > 1 && (abs(a.maxX - b.minX) <= 1 || abs(b.maxX - a.minX) <= 1))
            || (sharedX > 1 && (abs(a.maxY - b.minY) <= 1 || abs(b.maxY - a.minY) <= 1))
    }
}
