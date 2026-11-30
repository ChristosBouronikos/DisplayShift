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
import CoreGraphics

struct DisplayLayoutEditorView: View {
    @ObservedObject var appState: AppState
    let workspace: DisplayWorkspace
    @State private var draft: MultiDisplayLayout?
    @State private var selectedID: CGDirectDisplayID?
    @State private var referenceID: CGDirectDisplayID?
    @State private var notice: String?
    @State private var dragID: CGDirectDisplayID?
    @State private var dragOrigin: CGPoint = .zero
    @State private var dragBounds: CGRect?

    private var selected: DisplayInfo? { draft?.displays.first { $0.id == selectedID } }
    private var references: [DisplayInfo] { draft?.displays.filter { $0.id != selectedID } ?? [] }
    private var isEditable: Bool {
        workspace == .single ? appState.isReady : appState.connectionState == .ready
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if appState.connectionState != .ready {
                DisplayStatusView(state: appState.connectionState)
                Button("Check Again") { Task { await appState.refreshDisplays() } }
            } else if !isEditable {
                Text("Use Multiple Externals to arrange all connected displays.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text("Drag displays to move them. Select an external display and rotate it, or double-click it to turn it 90°.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            preview
                .frame(minHeight: 180, idealHeight: 240)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Display layout editor")

            if let draft {
                Picker("Display", selection: $selectedID) {
                    ForEach(draft.displays) { display in
                        Text(draft.label(for: display) + (display.isPrimary ? " (Main)" : ""))
                            .tag(Optional(display.id))
                    }
                }
                if let selected {
                    HStack {
                        Text("\(Int(selected.logicalSize.width)) × \(Int(selected.logicalSize.height)) · \(Int(selected.rotation))°")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if workspace == .single {
                            Menu("Quick Presets") {
                                ForEach(ArrangementPreset.allCases) { preset in
                                    Button(PresetPresentation.fullTitle(for: preset)) {
                                        stagePreset(preset)
                                    }
                                }
                            }
                            .fixedSize()
                            .disabled(!isEditable)
                            .help("Preview a preset before applying it")
                        }
                        Button("Rotate 90°", systemImage: "rotate.right") {
                            edit { $0.rotate(displayID: selected.id) }
                        }
                        .disabled(selected.isBuiltIn || !isEditable)
                        .help(selected.isBuiltIn ? "The built-in display cannot be rotated" : "Rotate the selected external display clockwise")
                    }
                    if selected.isPrimary {
                        Text("The main display stays fixed. Move the other displays around it.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Position relative to", selection: $referenceID) {
                            ForEach(references) { display in
                                Text(draft.label(for: display)).tag(Optional(display.id))
                            }
                        }
                        HStack {
                            ForEach(MultiDisplayLayout.Side.allCases, id: \.self) { side in
                                Button(side.rawValue) {
                                    guard let referenceID else { return }
                                    edit { $0.place(displayID: selected.id, beside: referenceID, side: side) }
                                }
                                .accessibilityLabel("Place \(draft.label(for: selected)) \(side.rawValue.lowercased()) of the reference display")
                            }
                        }
                        .disabled(referenceID == nil || !isEditable)
                    }
                }
                if let error = draft.validationError ?? appState.lastError ?? notice {
                    InlineErrorMessage(text: error)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(draft.hasChanges ? "Preview only. Apply to update your displays." : "Showing your current display layout.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("Revert Preview") { reload() }
                        .disabled(!draft.hasChanges)
                    Spacer()
                    Button("Apply Layout") {
                        Task {
                            await appState.apply(layout: draft)
                            if appState.lastError == nil { reload() }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!draft.hasChanges || draft.validationError != nil || !isEditable)
                }
            }
        }
        .disabled(appState.isApplying)
        .onAppear { if draft == nil { reload() } }
        .onChange(of: selectedID) { _ in
            if !references.contains(where: { $0.id == referenceID }) {
                referenceID = references.first(where: \.isPrimary)?.id ?? references.first?.id
            }
        }
        .onChange(of: appState.displays) { _ in refreshIfNeeded() }
        .onChange(of: appState.isApplying) { applying in
            if !applying { refreshIfNeeded() }
        }
    }

    private var preview: some View {
        GeometryReader { proxy in
            let displays = draft?.displays ?? []
            let bounds = dragBounds ?? displayBounds(displays)
            let scale = min(max(1, proxy.size.width - 48) / max(bounds.width, 1), max(1, proxy.size.height - 48) / max(bounds.height, 1))
            let offset = CGPoint(
                x: (proxy.size.width - bounds.width * scale) / 2 - bounds.minX * scale,
                y: (proxy.size.height - bounds.height * scale) / 2 - bounds.minY * scale)
            ZStack(alignment: .topLeading) {
                ForEach(displays) { display in
                    let width = max(1, display.logicalSize.width * scale)
                    let height = max(1, display.logicalSize.height * scale)
                    monitor(display)
                        .frame(width: width, height: height)
                        .position(x: display.frame.midX * scale + offset.x, y: display.frame.midY * scale + offset.y)
                        .onTapGesture(count: 2) {
                            selectedID = display.id
                            guard isEditable else { return }
                            edit { $0.rotate(displayID: display.id) }
                        }
                        .onTapGesture { selectedID = display.id }
                        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named("displayEditor"))
                            .onChanged { value in
                                selectedID = display.id
                                guard !display.isPrimary, isEditable, scale > 0 else { return }
                                if dragID != display.id {
                                    dragID = display.id
                                    dragOrigin = display.origin
                                    dragBounds = bounds
                                }
                                edit {
                                    $0.move(displayID: display.id,
                                            to: CGPoint(x: dragOrigin.x + value.translation.width / scale,
                                                        y: dragOrigin.y + value.translation.height / scale),
                                            snapDistance: 12 / scale)
                                }
                            }
                            .onEnded { _ in dragID = nil; dragBounds = nil })
                        .contextMenu {
                            Button("Rotate 90°") { edit { $0.rotate(displayID: display.id) } }
                                .disabled(display.isBuiltIn || !isEditable)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(draft?.label(for: display) ?? display.name)\(display.isPrimary ? ", main display" : ""), rotation \(Int(display.rotation)) degrees, position \(Int(display.origin.x)), \(Int(display.origin.y)) points")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAddTraits(selectedID == display.id ? .isSelected : [])
                        .accessibilityAction { selectedID = display.id }
                        .accessibilityActions {
                            if display.isExternal && isEditable {
                                Button("Rotate 90 degrees") { edit { $0.rotate(displayID: display.id) } }
                            }
                        }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .coordinateSpace(name: "displayEditor")
            .clipped()
        }
    }

    private func monitor(_ display: DisplayInfo) -> some View {
        let selected = selectedID == display.id
        return ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(selected ? Color.accentColor : Color(nsColor: .windowBackgroundColor))
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selected ? 2 : 1)
            VStack(spacing: 4) {
                Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                Text(draft?.label(for: display) ?? display.name).font(.caption).lineLimit(2).multilineTextAlignment(.center)
                if display.isPrimary { Text("Main").font(.caption2).fontWeight(.semibold) }
            }
            .padding(6)
            .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .contentShape(Rectangle())
    }

    private func displayBounds(_ displays: [DisplayInfo]) -> CGRect {
        guard !displays.isEmpty else { return CGRect(x: 0, y: 0, width: 1200, height: 800) }
        return displays.reduce(CGRect.null) { $0.union($1.frame) }.standardized
    }

    private func edit(_ change: (inout MultiDisplayLayout) throws -> Void) rethrows {
        guard var draft else { return }
        try change(&draft)
        self.draft = draft
        notice = nil
    }

    private func stagePreset(_ preset: ArrangementPreset) {
        let alignment = preset.isHorizontal ? appState.preferences.horizontalAlignment : appState.preferences.verticalAlignment
        let validAlignment = alignment.isValid(forHorizontal: preset.isHorizontal) ? alignment : .center
        do {
            try edit { try $0.stage(preset: preset, alignment: validAlignment) }
        } catch {
            notice = error.localizedDescription
        }
    }

    private func reload() {
        draft = MultiDisplayLayout(displays: appState.displays)
        if !(draft?.displays.contains { $0.id == selectedID } ?? false) {
            selectedID = draft?.displays.first(where: \.isExternal)?.id ?? draft?.displays.first?.id
        }
        referenceID = references.first(where: \.isPrimary)?.id ?? references.first?.id
        dragID = nil
        dragBounds = nil
        notice = nil
    }

    private func refreshIfNeeded() {
        guard !appState.isApplying, let draft, draft.needsRefresh(for: appState.displays) else { return }
        let hadChanges = draft.hasChanges
        reload()
        if hadChanges { notice = "The connected displays changed. Review the refreshed preview before editing." }
    }
}
