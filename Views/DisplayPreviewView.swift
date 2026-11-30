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

import SwiftUI
import AppKit

/// Human-facing copy for the four presets, shared by the preview and settings UI.
enum PresetPresentation {
    static func compactTitle(for preset: ArrangementPreset) -> String {
        switch preset {
        case .horizontalExternalLeft: return "Ext. Left"
        case .horizontalExternalRight: return "Ext. Right"
        case .verticalExternalAbove: return "Ext. Above"
        case .verticalExternalBelow: return "Ext. Below"
        }
    }

    static func fullTitle(for preset: ArrangementPreset) -> String {
        switch preset {
        case .horizontalExternalLeft: return "External on the Left"
        case .horizontalExternalRight: return "External on the Right"
        case .verticalExternalAbove: return "External Above"
        case .verticalExternalBelow: return "External Below"
        }
    }

    static func orientationTitle(for preset: ArrangementPreset) -> String {
        preset.isHorizontal ? "Horizontal" : "Vertical"
    }
}

/// Draws a real (or synthetic) two-display layout to scale.
///
/// The view is purely presentational: it reads `DisplayInfo` values and never
/// talks to CoreGraphics. Coordinates are Quartz display coordinates (origin at
/// the top-left of the main display, y increasing downward), which match
/// SwiftUI's own coordinate system, so no flipping is required.
struct DisplayPreviewView: View {
    private let items: [PreviewItem]
    private let height: CGFloat
    private let accessibilityText: String
    private let showsLabels: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Live arrangement, drawn from the verified system state.
    init(displays: [DisplayInfo], height: CGFloat = 110, showsLabels: Bool = true) {
        self.height = height
        self.showsLabels = showsLabels
        self.items = PreviewItem.items(from: displays)
        self.accessibilityText = PreviewItem.summary(for: displays)
    }

    /// Synthetic preview for a preset, used by the preset grid and settings.
    init(
        preset: ArrangementPreset,
        alignment: AlignmentMode = .center,
        height: CGFloat = 44,
        showsLabels: Bool = false
    ) {
        let builtInSize = CGSize(width: 1470, height: 956)
        let externalSize = CGSize(width: 2560, height: 1440)
        var synthetic: [DisplayInfo] = []
        if let result = try? DisplayLayoutEngine.origins(
            builtInSize: builtInSize,
            externalSize: externalSize,
            primary: .builtIn,
            preset: preset,
            alignment: alignment
        ) {
            synthetic = [
                DisplayInfo(
                    id: 1,
                    name: "MacBook",
                    isBuiltIn: true,
                    isPrimary: true,
                    origin: result.builtInOrigin,
                    logicalSize: builtInSize
                ),
                DisplayInfo(
                    id: 2,
                    name: "External",
                    isBuiltIn: false,
                    origin: result.externalOrigin,
                    logicalSize: externalSize
                )
            ]
        }
        self.height = height
        self.showsLabels = showsLabels
        self.items = PreviewItem.items(from: synthetic)
        self.accessibilityText = preset.accessibilityDescription
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = geometry(in: proxy.size)
            ZStack(alignment: .topLeading) {
                ForEach(items) { item in
                    let rect = layout.rect(for: item)
                    displayShape(item, rect: rect)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: items.map(\.rect))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(accessibilityText))
    }

    // MARK: - Pieces

    @ViewBuilder
    private func displayShape(_ item: PreviewItem, rect: CGRect) -> some View {
        let corner = max(2, min(5, rect.height / 8))
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(item.isBuiltIn
                      ? Color(nsColor: .controlBackgroundColor)
                      : Color.accentColor.opacity(0.22))
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(item.isBuiltIn
                              ? Color(nsColor: .secondaryLabelColor).opacity(0.55)
                              : Color.accentColor.opacity(0.9),
                              lineWidth: 1)

            if showsLabels && rect.width > 54 && rect.height > 22 {
                Text(item.displayName)
                    .font(.system(size: 8, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 2)
            } else if rect.width > 12 && rect.height > 8 {
                // Compact diagram: the full name no longer fits, so a short
                // marker keeps the built-in/external distinction on a
                // non-color channel (§9.9, §15.9, §16.9). Shown in preset and
                // settings previews too, where labels are otherwise suppressed.
                Text(item.isBuiltIn ? "Mac" : "Ext")
                    .font(.system(size: 8, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)
                    .padding(.vertical, 1)
            }

            if item.isPrimary && rect.height > 16 {
                Image(systemName: "star.fill")
                    .font(.system(size: 6))
                    .foregroundStyle(.secondary)
                    .padding(3)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.accessibilityLabel))
    }

    // MARK: - Scaling

    private struct PreviewLayout {
        let scale: CGFloat
        let offset: CGPoint
        let bounds: CGRect

        func rect(for item: PreviewItem) -> CGRect {
            CGRect(
                x: offset.x + (item.rect.minX - bounds.minX) * scale,
                y: offset.y + (item.rect.minY - bounds.minY) * scale,
                width: max(2, item.rect.width * scale),
                height: max(2, item.rect.height * scale)
            )
        }
    }

    private func geometry(in size: CGSize) -> PreviewLayout {
        guard let bounds = PreviewItem.boundingRect(of: items),
              bounds.width > 0, bounds.height > 0,
              size.width > 0, size.height > 0 else {
            return PreviewLayout(scale: 0, offset: .zero, bounds: .zero)
        }
        let inset: CGFloat = 8
        let availableWidth = max(1, size.width - inset * 2)
        let availableHeight = max(1, size.height - inset * 2)
        let scale = min(availableWidth / bounds.width, availableHeight / bounds.height)
        let scaledWidth = bounds.width * scale
        let scaledHeight = bounds.height * scale
        let offset = CGPoint(
            x: (size.width - scaledWidth) / 2,
            y: (size.height - scaledHeight) / 2
        )
        return PreviewLayout(scale: scale, offset: offset, bounds: bounds)
    }
}

// MARK: - Preview model

private struct PreviewItem: Identifiable {
    let id: String
    let displayName: String
    let isBuiltIn: Bool
    let isPrimary: Bool
    let rect: CGRect
    let accessibilityLabel: String

    static func items(from displays: [DisplayInfo]) -> [PreviewItem] {
        guard !displays.isEmpty else { return [] }
        let builtIn = displays.first { $0.isBuiltIn }
        let external = displays.first { $0.isExternal }

        return displays.map { display in
            let name = display.displayLabel
            var label = "\(display.isBuiltIn ? "Built-in" : "External") display \(name)"
            if display.isPrimary { label += ", primary" }
            label += ", \(Int(display.logicalSize.width.rounded())) by \(Int(display.logicalSize.height.rounded())) points"
            if let relationship = relationshipText(for: display, builtIn: builtIn, external: external) {
                label += ", \(relationship)"
            }
            return PreviewItem(
                id: "\(display.id)",
                displayName: display.shortName,
                isBuiltIn: display.isBuiltIn,
                isPrimary: display.isPrimary,
                rect: display.frame,
                accessibilityLabel: label
            )
        }
    }

    static func boundingRect(of items: [PreviewItem]) -> CGRect? {
        items.map(\.rect).reduce(nil as CGRect?) { partial, rect in
            guard let partial else { return rect }
            return partial.union(rect)
        }
    }

    static func summary(for displays: [DisplayInfo]) -> String {
        guard !displays.isEmpty else { return "No displays connected." }
        guard let builtIn = displays.first(where: { $0.isBuiltIn }),
              let external = displays.first(where: { $0.isExternal }) else {
            let names = displays.map(\.displayLabel).joined(separator: ", ")
            return "Display layout with \(names)."
        }
        let position = relationshipText(for: external, builtIn: builtIn, external: external) ?? "next to the built-in display"
        return "Display layout. Built-in display \(builtIn.displayLabel) with external display \(external.displayLabel) \(position)."
    }

    /// Describes where `display` sits relative to its counterpart.
    private static func relationshipText(
        for display: DisplayInfo,
        builtIn: DisplayInfo?,
        external: DisplayInfo?
    ) -> String? {
        guard let builtIn, let external, builtIn.id != external.id else { return nil }
        let tolerance: CGFloat = 1

        if display.id == external.id {
            let ext = external.frame
            let bi = builtIn.frame
            if ext.minX >= bi.maxX - tolerance { return "to the right of the built-in display" }
            if ext.maxX <= bi.minX + tolerance { return "to the left of the built-in display" }
            if ext.minY >= bi.maxY - tolerance { return "below the built-in display" }
            if ext.maxY <= bi.minY + tolerance { return "above the built-in display" }
            return "overlapping the built-in display"
        }

        let ext = external.frame
        let bi = builtIn.frame
        if bi.minX >= ext.maxX - tolerance { return "to the right of the external display" }
        if bi.maxX <= ext.minX + tolerance { return "to the left of the external display" }
        if bi.minY >= ext.maxY - tolerance { return "below the external display" }
        if bi.maxY <= ext.minY + tolerance { return "above the external display" }
        return "overlapping the external display"
    }
}

private extension DisplayInfo {
    var shortName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return isBuiltIn ? "Built-in" : "External"
    }

    var displayLabel: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return "\"\(trimmed)\"" }
        return isBuiltIn ? "Built-in Display" : "External Display"
    }
}
